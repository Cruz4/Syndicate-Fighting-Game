class_name NetPlay
extends Node
## Delay-based 1v1. LAN IP uses ENet. Join links / web use the play-server WebSocket.

signal linked
signal dropped(why: String)
signal fight_go(id0: String, id1: String, alts: Array)
signal pick_rx(side: int, fid: String, alt: int)
signal ready_link(url: String, room: String)
signal chat_rx(text: String)
signal voice_rx(b64: String)

const PlayAccess := preload("res://scripts/play_access.gd")
const PORT := 7777
const DELAY := 3
const WS_HIST := 8

var hosting := false
var live := false
var peer: ENetMultiplayerPeer
var ws: WebSocketPeer
var room := ""
var join_url := ""
var note := ""
var local_in: Dictionary = {}
var remote_in: Dictionary = {}
var last_local := 0
var last_remote := 0
var pending_local: Dictionary = {}  # side -> [id, alt]
var pending_remote: Dictionary = {}
var _closing := false
var _ws_hello := false
var _ws_target := ""


func _process(_delta: float) -> void:
	if ws == null:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_hello:
			_ws_hello = true
			_send_ws({"t": "hello", "role": "host" if hosting else "guest", "room": room})
		while ws.get_available_packet_count() > 0:
			_on_ws_packet(ws.get_packet().get_string_from_utf8())
	elif st == WebSocketPeer.STATE_CLOSED:
		var why := "Connection failed" if not live else "Opponent disconnected"
		_drop_ws(why)


func host_game(want_public: bool = true) -> String:
	close()
	note = ""
	if OS.has_feature("web") or PlayAccess.using_remote() or PlayAccess.available():
		var err := PlayAccess.ensure(want_public)
		if err == "" and (OS.has_feature("web") or PlayAccess.running() or PlayAccess.using_remote()):
			return _host_ws()
		note = err
	return _host_enet()


func join_game(raw: String) -> bool:
	close()
	note = ""
	var target := PlayAccess.parse(raw)
	if String(target.get("kind", "enet")) == "ws":
		return _join_ws(target)
	return _join_enet(String(target.get("host", "127.0.0.1")), int(target.get("port", PORT)))


func close() -> void:
	_closing = true
	live = false
	room = ""
	join_url = ""
	local_in.clear()
	remote_in.clear()
	pending_local.clear()
	pending_remote.clear()
	_disconnect_mp()
	if peer != null:
		peer.close()
		peer = null
	multiplayer.multiplayer_peer = null
	if ws != null:
		ws.close()
		ws = null
	_ws_hello = false
	_ws_target = ""
	_closing = false


func status_line() -> String:
	if join_url != "":
		if room != "":
			return "ROOM  %s  ·  link copied  ·  waiting" % room
		return "SHARE  " + join_url
	if room != "":
		return "JOINING  ROOM  " + room
	if note != "":
		return note
	return "CONNECTING"


func _host_enet() -> String:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 1)
	if err != OK:
		note = "Could not host on port %d" % PORT
		return ""
	multiplayer.multiplayer_peer = peer
	hosting = true
	live = false
	multiplayer.peer_connected.connect(_on_peer)
	multiplayer.peer_disconnected.connect(_on_lost)
	var ip := _local_ip()
	join_url = "%s:%d" % [ip, PORT]
	PlayAccess.remember_link(join_url, "")
	ready_link.emit(join_url, "")
	return ip


func _join_enet(ip: String, port: int) -> bool:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		note = "Could not reach " + ip
		return false
	multiplayer.multiplayer_peer = peer
	hosting = false
	live = false
	join_url = "%s:%d" % [ip, port]
	multiplayer.connected_to_server.connect(_on_joined)
	multiplayer.server_disconnected.connect(_on_server_lost)
	multiplayer.connection_failed.connect(_on_fail)
	return true


func _host_ws() -> String:
	hosting = true
	live = false
	room = ""
	if not _open_ws(PlayAccess.ws_url(), ""):
		note = "Could not reach play server"
		return ""
	return "link"


func _join_ws(target: Dictionary) -> bool:
	hosting = false
	live = false
	room = String(target.get("room", "")).to_upper()
	var url := String(target.get("ws", ""))
	if url == "":
		url = PlayAccess.ws_url(target)
	join_url = String(target.get("http", ""))
	if room != "" and join_url != "":
		join_url = join_url.rstrip("/") + "/?room=" + room
	if not _open_ws(url, room):
		note = "Could not reach play server"
		return false
	return true


func _open_ws(url: String, want_room: String) -> bool:
	ws = WebSocketPeer.new()
	_ws_hello = false
	_ws_target = url
	room = want_room
	var sep := "&" if url.contains("?") else "?"
	var full := url
	if want_room != "" and url.find("room=") < 0:
		full += sep + "room=" + want_room
		sep = "&"
	if hosting and url.find("role=") < 0:
		full += sep + "role=host"
	var err := ws.connect_to_url(full)
	if err != OK:
		ws = null
		return false
	return true


func _send_ws(msg: Dictionary) -> void:
	if ws == null or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	ws.send_text(JSON.stringify(msg))


func _on_ws_packet(text: String) -> void:
	var data = JSON.parse_string(text)
	if not data is Dictionary:
		return
	var kind := String(data.get("t", ""))
	match kind:
		"hello":
			room = String(data.get("room", room)).to_upper()
			hosting = bool(data.get("hosting", hosting))
			join_url = _best_join(data)
			if join_url != "":
				PlayAccess.remember_link(join_url, room)
			ready_link.emit(join_url, room)
		"peer":
			if not live:
				live = true
				linked.emit()
				flush_pick()
		"left":
			_drop_ws("Opponent disconnected")
		"err":
			dropped.emit(String(data.get("why", "Room unavailable")))
		"pick":
			rx_pick(int(data.get("side", 0)), String(data.get("fid", "")), int(data.get("alt", 0)))
		"go":
			rx_go(String(data.get("id0", "")), String(data.get("id1", "")), data.get("alts", [0, 0]))
		"in":
			_rx_ws_input(data)
		"say":
			chat_rx.emit(String(data.get("text", "")))
		"mic":
			voice_rx.emit(String(data.get("d", "")))


func _best_join(msg: Dictionary) -> String:
	if OS.has_feature("web") and room != "":
		var origin := PlayAccess.http_base()
		if origin != "":
			return origin.rstrip("/") + "/?room=" + room
	for k in ["public_url", "lan_url", "url", "local_url"]:
		var u := String(msg.get(k, "")).strip_edges()
		if u != "":
			return u
	if room != "":
		return PlayAccess.http_base().rstrip("/") + "/?room=" + room
	return ""


func _rx_ws_input(msg: Dictionary) -> void:
	var hist = msg.get("h", [])
	if hist is Array:
		for pair in hist:
			if pair is Array and pair.size() >= 2:
				remote_in[int(pair[0])] = int(pair[1])
				last_remote = int(pair[1])
	if msg.has("k"):
		last_remote = int(msg.get("m", 0))
		remote_in[int(msg["k"])] = last_remote


func _drop_ws(why: String) -> void:
	if _closing:
		return
	ws = null
	_ws_hello = false
	if live or hosting or room != "" or _ws_target != "":
		live = false
		dropped.emit(why)


func _on_peer(_id: int) -> void:
	live = true
	linked.emit()
	flush_pick()


func _on_joined() -> void:
	live = true
	linked.emit()
	flush_pick()


func flush_pick() -> void:
	var side := 0 if hosting else 1
	if pending_local.has(side):
		var p = pending_local[side]
		_send_pick(side, String(p[0]), int(p[1]))
	_try_start()


func _on_lost(_id: int = 1) -> void:
	live = false
	dropped.emit("Opponent disconnected")


func _on_server_lost() -> void:
	_on_lost(1)


func _on_fail() -> void:
	live = false
	dropped.emit("Connection failed")


func send_pick(fid: String, alt: int) -> void:
	pending_local[0 if hosting else 1] = [fid, alt]
	_try_start()
	if live:
		_send_pick(0 if hosting else 1, fid, alt)


func _send_pick(side: int, fid: String, alt: int) -> void:
	if ws != null:
		_send_ws({"t": "pick", "side": side, "fid": fid, "alt": alt})
	else:
		rpc("rx_pick", side, fid, alt)


@rpc("any_peer", "reliable")
func rx_pick(side: int, fid: String, alt: int) -> void:
	pending_remote[side] = [fid, alt]
	pick_rx.emit(side, fid, alt)
	_try_start()


func _try_start() -> void:
	var a = pending_local.get(0, pending_remote.get(0, null))
	var b = pending_local.get(1, pending_remote.get(1, null))
	if a == null or b == null:
		return
	if hosting:
		_send_go(String(a[0]), String(b[0]), [int(a[1]), int(b[1])])
		rx_go(String(a[0]), String(b[0]), [int(a[1]), int(b[1])])


func _send_go(id0: String, id1: String, alts: Array) -> void:
	if ws != null:
		_send_ws({"t": "go", "id0": id0, "id1": id1, "alts": alts})
	else:
		rpc("rx_go", id0, id1, alts)


@rpc("authority", "reliable")
func rx_go(id0: String, id1: String, alts: Array) -> void:
	pending_local.clear()
	pending_remote.clear()
	var clean: Array = []
	for v in alts:
		clean.append(int(v))
	if clean.size() < 2:
		clean = [0, 0]
	fight_go.emit(id0, id1, clean)


func push_input(tick: int, mask: int) -> void:
	last_local = mask
	local_in[tick + DELAY] = mask
	if not live:
		return
	if ws != null:
		var hist: Array = []
		for i in range(WS_HIST):
			var k := tick + DELAY - i
			if local_in.has(k):
				hist.append([k, int(local_in[k])])
		_send_ws({"t": "in", "k": tick + DELAY, "m": mask, "h": hist})
	else:
		rpc("rx_input", tick + DELAY, mask)


@rpc("any_peer", "unreliable")
func rx_input(tick: int, mask: int) -> void:
	last_remote = mask
	remote_in[tick] = mask


func send_say(text: String) -> void:
	var body := text.strip_edges().substr(0, 140)
	if body == "" or not live:
		return
	if ws != null:
		_send_ws({"t": "say", "text": body})
	else:
		rpc("rx_say", body)


@rpc("any_peer", "reliable")
func rx_say(text: String) -> void:
	chat_rx.emit(text)


func send_mic(b64: String) -> void:
	if b64 == "" or not live:
		return
	if ws != null:
		_send_ws({"t": "mic", "d": b64})
	else:
		rpc("rx_mic", b64)


@rpc("any_peer", "unreliable")
func rx_mic(b64: String) -> void:
	voice_rx.emit(b64)


func pair(tick: int) -> Array:
	if tick < DELAY:
		return [0, 0]
	var mine: int = int(local_in.get(tick, last_local))
	var theirs: int = int(remote_in.get(tick, last_remote))
	if hosting:
		return [mine, theirs]
	return [theirs, mine]


func _disconnect_mp() -> void:
	if multiplayer.peer_connected.is_connected(_on_peer):
		multiplayer.peer_connected.disconnect(_on_peer)
	if multiplayer.peer_disconnected.is_connected(_on_lost):
		multiplayer.peer_disconnected.disconnect(_on_lost)
	if multiplayer.connected_to_server.is_connected(_on_joined):
		multiplayer.connected_to_server.disconnect(_on_joined)
	if multiplayer.server_disconnected.is_connected(_on_server_lost):
		multiplayer.server_disconnected.disconnect(_on_server_lost)
	if multiplayer.connection_failed.is_connected(_on_fail):
		multiplayer.connection_failed.disconnect(_on_fail)


func _local_ip() -> String:
	for a in IP.get_local_addresses():
		var s := String(a)
		if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
			return s
	for a in IP.get_local_addresses():
		var s2 := String(a)
		if s2.find(":") < 0 and s2 != "127.0.0.1":
			return s2
	return "127.0.0.1"
