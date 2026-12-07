extends Node
## WebSocket client for Studio World server (Phase 2).

signal connected_changed(online: bool)
signal welcome(you: Dictionary, room: Dictionary, peers: Array)
signal peer_join(peer: Dictionary)
signal peer_leave(id: String)
signal peer_move(id: String, x: int, y: int)
signal chat_line(from_name: String, text: String)
signal system_line(text: String)
signal knock_request(knock_id: String, from_name: String)
signal admitted(x: int, y: int)
signal denied()
signal door_changed(mode: String)
signal studio_audio(state: Dictionary)
signal server_error(message: String)

var online := false
var you: Dictionary = {}
var room: Dictionary = {}
var peers: Dictionary = {}

var _ws: WebSocketPeer = WebSocketPeer.new()
var _poll := 0.0
var _pending_join: Dictionary = {}
var _last_sent_grid := Vector2i(-999, -999)
var _last_audio_sent_ms := 0

func _ready() -> void:
	set_process(true)

func configure_join(room_id: String, player_name: String, as_owner: bool) -> void:
	_pending_join = {"roomId": room_id, "name": player_name, "asOwner": as_owner}
	GameConfig.display_name = player_name
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN or st == WebSocketPeer.STATE_CONNECTING:
		_ws.close()
		_set_online(false)
		_last_sent_grid = Vector2i(-999, -999)
	connect_to_server()

func connect_to_server() -> void:
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		return
	if _ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		return
	var err := _ws.connect_to_url(GameConfig.GAME_WS)
	if err != OK:
		server_error.emit("Could not reach game server (npm start in studio-world/server)")

func disconnect_from_server() -> void:
	_ws.close()
	_set_online(false)

func _process(delta: float) -> void:
	_poll += delta
	if _poll < 0.03:
		return
	_poll = 0.0
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not online:
			_set_online(true)
			if not _pending_join.is_empty():
				var join_msg := _pending_join.duplicate()
				join_msg["type"] = "join"
				_send(join_msg)
				_pending_join.clear()
		while _ws.get_available_packet_count() > 0:
			_handle_packet(_ws.get_packet().get_string_from_utf8())
	elif st == WebSocketPeer.STATE_CLOSED:
		if online:
			_set_online(false)

func _set_online(v: bool) -> void:
	online = v
	connected_changed.emit(v)

func _send(obj: Dictionary) -> void:
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_ws.send_text(JSON.stringify(obj))

func send_move(x: int, y: int) -> void:
	if not you.get("admitted", true) and you.get("role") == "visitor":
		return
	if Vector2i(x, y) == _last_sent_grid:
		return
	_last_sent_grid = Vector2i(x, y)
	_send({"type": "move", "x": x, "y": y})

func send_chat(text: String) -> void:
	_send({"type": "chat", "text": text})

func send_door(mode: String) -> void:
	_send({"type": "door", "mode": mode})

func send_knock() -> void:
	_send({"type": "knock"})

func respond_knock(knock_id: String, accept: bool) -> void:
	_send({"type": "respond_knock", "knockId": knock_id, "accept": accept})

func send_studio_audio(is_playing: bool, level_rms: float, is_recording: bool) -> void:
	if not is_owner():
		return
	var now := Time.get_ticks_msec()
	if now - _last_audio_sent_ms < 180:
		return
	_last_audio_sent_ms = now
	_send({
		"type": "studio_audio",
		"playing": is_playing,
		"rms": snapped(level_rms, 0.001),
		"recording": is_recording,
	})

func is_owner() -> bool:
	return you.get("id", "") == room.get("ownerId", "") or you.get("role") == "owner"

func is_admitted() -> bool:
	return bool(you.get("admitted", false))

func _handle_packet(raw: String) -> void:
	var data = JSON.parse_string(raw)
	if not data is Dictionary:
		return
	match String(data.get("type", "")):
		"welcome":
			you = data.get("you", {})
			room = data.get("room", {})
			peers.clear()
			for p in data.get("peers", []):
				if p is Dictionary:
					peers[p.id] = p
			if room.get("studioAudio") is Dictionary:
				studio_audio.emit(room.studioAudio)
			welcome.emit(you, room, data.get("peers", []))
		"peer_join":
			var peer: Dictionary = data.get("peer", {})
			if peer.has("id"):
				peers[peer.id] = peer
				peer_join.emit(peer)
		"peer_leave":
			var id := String(data.get("id", ""))
			peers.erase(id)
			peer_leave.emit(id)
		"peer_move":
			var id := String(data.get("id", ""))
			if peers.has(id):
				peers[id].x = int(data.get("x", 0))
				peers[id].y = int(data.get("y", 0))
			peer_move.emit(id, int(data.get("x", 0)), int(data.get("y", 0)))
		"chat":
			var from: Dictionary = data.get("from", {})
			chat_line.emit(String(from.get("name", "?")), String(data.get("text", "")))
		"system":
			system_line.emit(String(data.get("text", "")))
		"knock":
			knock_request.emit(String(data.get("knockId", "")), String(data.get("from", {}).get("name", "Someone")))
		"admitted":
			you.admitted = true
			admitted.emit(int(data.get("x", 5)), int(data.get("y", 4)))
		"denied":
			denied.emit()
		"door":
			room.doorMode = String(data.get("mode", room.get("doorMode", "open")))
			door_changed.emit(room.doorMode)
		"studio_audio":
			studio_audio.emit({
				"playing": bool(data.get("playing", false)),
				"rms": float(data.get("rms", 0.0)),
				"recording": bool(data.get("recording", false)),
			})
		"error":
			server_error.emit(String(data.get("message", "Server error")))
