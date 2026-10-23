extends Node
## Localhost WebSocket to Game Bridge (see studio-world/bridge).

signal bridge_status(text: String)
signal bridge_connected(connected: bool)
signal studio_meter(state: Dictionary)

var _ws: WebSocketPeer = WebSocketPeer.new()
var _poll := 0.0
var _want_connect := false

func _ready() -> void:
	set_process(true)
	# Host: keep Bridge connection warm for studio meter (Phase 3).
	call_deferred("ensure_connected")

func ensure_connected() -> void:
	_want_connect = true
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		return
	if _ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		return
	var err := _ws.connect_to_url(GameConfig.BRIDGE_WS)
	if err != OK:
		bridge_status.emit("Bridge offline (start studio-world/bridge)")
		bridge_connected.emit(false)

func _process(delta: float) -> void:
	if not _want_connect:
		return
	_poll += delta
	if _poll < 0.05:
		return
	_poll = 0.0
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		bridge_connected.emit(true)
		while _ws.get_available_packet_count() > 0:
			_handle_raw(_ws.get_packet().get_string_from_utf8())
	elif st == WebSocketPeer.STATE_CLOSED:
		bridge_connected.emit(false)

func _handle_raw(raw: String) -> void:
	var data = JSON.parse_string(raw)
	if data is Dictionary and data.has("event"):
		if data.event == "meter" or data.event == "status":
			studio_meter.emit({
				"playing": bool(data.get("playing", false)),
				"recording": bool(data.get("recording", false)),
				"rms": float(data.get("rms", 0.0)),
			})
		if data.get("message"):
			bridge_status.emit(String(data.message))
		elif data.get("error"):
			bridge_status.emit(String(data.error))
		return
	bridge_status.emit(raw)

func set_sim_playback(is_playing: bool, is_recording: bool = false) -> void:
	ensure_connected()
	_send({"op": "set_sim_playback", "playing": is_playing, "recording": is_recording})

func focus_studio_4000() -> void:
	ensure_connected()
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		_fallback_launch()
		return
	_send({"op": "focus_studio4000", "raise": true})

func _send(obj: Dictionary) -> void:
	var err := _ws.send_text(JSON.stringify(obj))
	if err != OK:
		bridge_status.emit("Bridge send failed")
		_fallback_launch()

func _fallback_launch() -> void:
	if OS.get_name() == "Windows":
		var local := OS.get_environment("LOCALAPPDATA")
		var exe := local.path_join("Programs").path_join("Studio 4000").path_join("Studio 4000.exe")
		if FileAccess.file_exists(exe):
			OS.create_process(exe, [])
			bridge_status.emit("Launched Studio 4000")
			return
	bridge_status.emit("Install Studio 4000 or run: npm start in studio-world/bridge")
