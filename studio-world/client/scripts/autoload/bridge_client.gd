extends Node
## Localhost WebSocket to Game Bridge (see studio-world/bridge).

signal bridge_status(text: String)
signal bridge_connected(connected: bool)

var _ws: WebSocketPeer = WebSocketPeer.new()
var _poll := 0.0
var _want_connect := false

func _ready() -> void:
	set_process(true)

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
			var raw := _ws.get_packet().get_string_from_utf8()
			bridge_status.emit(raw)
	elif st == WebSocketPeer.STATE_CLOSED:
		bridge_connected.emit(false)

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
