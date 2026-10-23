class_name PlayAccess
extends RefCounted
## Local / hosted play-link server. Arcade and Versus do not use this.

const PORT := 8787
const CFG := "res://play.cfg"
const USER_CFG := "user://play.cfg"


static func exe_dir() -> String:
	return OS.get_executable_path().get_base_dir().replace("\\", "/")


static func repo_root() -> String:
	var exe := exe_dir()
	if FileAccess.file_exists(exe.path_join("play/serve.py")) or FileAccess.file_exists(exe.path_join("tools/netplay/serve.py")):
		return exe
	var game := ProjectSettings.globalize_path("res://").replace("\\", "/").rstrip("/")
	return game.get_base_dir()


static func server_script() -> String:
	for p in PackedStringArray([
		exe_dir().path_join("play/serve.py"),
		repo_root().path_join("play/serve.py"),
		repo_root().path_join("tools/netplay/serve.py"),
	]):
		if FileAccess.file_exists(p):
			return p
	return repo_root().path_join("tools/netplay/serve.py")


static func available() -> bool:
	return FileAccess.file_exists(server_script())


static func python_exe() -> String:
	for p in PackedStringArray([
		repo_root().path_join("tools/.venv/Scripts/python.exe"),
		exe_dir().path_join("../tools/.venv/Scripts/python.exe"),
		exe_dir().path_join("play/python.exe"),
	]):
		var n := p.replace("\\", "/")
		if FileAccess.file_exists(n):
			return n
	return "python"


static func open_stream_host() -> String:
	var cands := PackedStringArray([
		"C:/Program Files/Parsec/parsecd.exe",
		OS.get_environment("LOCALAPPDATA").replace("\\", "/").path_join("Programs/Parsec/parsecd.exe"),
		"C:/Program Files (x86)/Parsec/parsecd.exe",
	])
	for p in cands:
		if FileAccess.file_exists(p):
			OS.create_process(p, PackedStringArray(), false)
			return "Parsec opened  ·  invite them to this PC  ·  they play as P2"
	return "Install Parsec (parsec.app), share THIS PC, they play as P2 on a pad or arrows"


static func using_remote() -> bool:
	var relay := _cfg_value("relay")
	if relay == "":
		relay = _cfg_value("http")
	if relay == "":
		return false
	var low := relay.to_lower()
	return not ("127.0.0.1" in low or "localhost" in low)


static var last_url := ""
static var last_room := ""
static var cached_status := "OFF"
static var _status_http: HTTPClient
static var _status_step := ""
static var _status_t := 0
static var _status_buf := PackedByteArray()

static func status_label() -> String:
	if OS.has_feature("web"):
		return "WEB"
	if using_remote():
		return "HOSTED"
	return cached_status

## Start a status check that does not freeze the menu. Draw only reads cached_status.
static func kick_status() -> void:
	if OS.has_feature("web") or using_remote():
		return
	if _status_step != "":
		return
	var host := "127.0.0.1"
	var port := PORT
	var http := _cfg_value("http")
	if http != "":
		var parsed := parse(http)
		host = String(parsed.get("host", host))
		port = int(parsed.get("http_port", port))
	_status_http = HTTPClient.new()
	_status_buf = PackedByteArray()
	if _status_http.connect_to_host(host, port) != OK:
		cached_status = "OFF"
		_status_step = ""
		return
	_status_step = "connect"
	_status_t = Time.get_ticks_msec()

static func pump_status() -> void:
	if _status_step == "" or _status_http == null:
		return
	_status_http.poll()
	if Time.get_ticks_msec() - _status_t > 350:
		cached_status = "OFF"
		_status_step = ""
		return
	var st := _status_http.get_status()
	if _status_step == "connect":
		if st == HTTPClient.STATUS_RESOLVING or st == HTTPClient.STATUS_CONNECTING:
			return
		if st != HTTPClient.STATUS_CONNECTED:
			cached_status = "OFF"
			_status_step = ""
			return
		_status_http.request(HTTPClient.METHOD_GET, "/api/status", PackedStringArray(["Accept: application/json"]))
		_status_step = "body"
		return
	if st == HTTPClient.STATUS_REQUESTING:
		return
	if st == HTTPClient.STATUS_BODY:
		var chunk := _status_http.read_response_body_chunk()
		if chunk.size():
			_status_buf.append_array(chunk)
			return
	var parsed = JSON.parse_string(_status_buf.get_string_from_utf8())
	if parsed is Dictionary and bool((parsed as Dictionary).get("ok", false)):
		cached_status = "PUBLIC" if String((parsed as Dictionary).get("public_url", "")).strip_edges() != "" else "LAN"
	else:
		cached_status = "OFF"
	_status_step = ""


static func running() -> bool:
	if OS.has_feature("web") or using_remote():
		return true
	return bool(probe().get("ok", false))


static func probe() -> Dictionary:
	if OS.has_feature("web"):
		return {"ok": true, "web": true}
	var host := "127.0.0.1"
	var port := PORT
	var http := _cfg_value("http")
	if http != "":
		var parsed := parse(http)
		host = String(parsed.get("host", host))
		port = int(parsed.get("http_port", port))
	var httpc := HTTPClient.new()
	if httpc.connect_to_host(host, port) != OK:
		return {}
	var t0 := Time.get_ticks_msec()
	while httpc.get_status() == HTTPClient.STATUS_RESOLVING or httpc.get_status() == HTTPClient.STATUS_CONNECTING:
		httpc.poll()
		if Time.get_ticks_msec() - t0 > 700:
			return {}
		OS.delay_msec(15)
	if httpc.get_status() != HTTPClient.STATUS_CONNECTED:
		return {}
	httpc.request(HTTPClient.METHOD_GET, "/api/status", PackedStringArray(["Accept: application/json"]))
	t0 = Time.get_ticks_msec()
	while httpc.get_status() == HTTPClient.STATUS_REQUESTING:
		httpc.poll()
		if Time.get_ticks_msec() - t0 > 1200:
			return {}
		OS.delay_msec(15)
	if not httpc.has_response():
		return {}
	var buf := PackedByteArray()
	while httpc.get_status() == HTTPClient.STATUS_BODY:
		httpc.poll()
		var chunk := httpc.read_response_body_chunk()
		if chunk.size():
			buf.append_array(chunk)
		else:
			OS.delay_msec(8)
	var parsed = JSON.parse_string(buf.get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


static func ensure(want_public: bool = false) -> String:
	if OS.has_feature("web") or using_remote():
		return ""
	if running():
		if want_public:
			return start_public()
		return ""
	if not available():
		return "Play-link files are missing from this folder."
	var py := python_exe()
	var server := server_script()
	if py != "python" and not FileAccess.file_exists(py):
		return "Python for the play server is missing."
	var args: PackedStringArray = [server, "--port", str(PORT)]
	if want_public:
		args.append("--tunnel")
	var pid := OS.create_process(py, args, false)
	if pid == -1:
		return "Could not start the play server."
	var tries := 60 if want_public else 35
	for i in range(tries):
		OS.delay_msec(200)
		if running():
			if want_public:
				return start_public()
			return ""
	return "Play server is starting. Wait a second and try Host again."


static func start_public() -> String:
	if using_remote() or OS.has_feature("web"):
		return ""
	var st := probe()
	if String(st.get("public_url", "")).strip_edges() != "":
		return ""
	if not bool(st.get("ok", false)):
		var boot := ensure(false)
		if boot != "":
			return boot
	var err := _local_api(HTTPClient.METHOD_POST, "/api/tunnel")
	if err != "":
		return err
	st = probe()
	if String(st.get("public_url", "")).strip_edges() == "":
		return "No public URL. Install ngrok, then ONLINE -> HOST PUBLIC MATCH"
	return ""


static func stop_server() -> String:
	if OS.has_feature("web"):
		return "Stop the host that is serving this page."
	if using_remote():
		return "This build points at a hosted play server. Stop that host to go offline."
	if not running():
		return ""
	return _local_api(HTTPClient.METHOD_POST, "/api/stop")


static func cycle_mode() -> String:
	if OS.has_feature("web") or using_remote():
		return status_label()
	var st := probe()
	var on := bool(st.get("ok", false))
	var pub := String(st.get("public_url", "")).strip_edges() != ""
	if not on:
		var err := ensure(false)
		return err if err != "" else "LAN"
	if on and not pub:
		var err2 := start_public()
		return err2 if err2 != "" else "PUBLIC"
	stop_server()
	return "OFF"


static func ws_url(for_room_url: Dictionary = {}) -> String:
	if OS.has_feature("web"):
		return _web_same_origin_ws()
	var override := String(for_room_url.get("ws", "")).strip_edges()
	if override != "":
		return override
	var relay := _cfg_value("relay")
	if relay != "":
		return relay
	var http := _cfg_value("http")
	if http != "":
		var p := parse(http)
		return String(p.get("ws", "ws://127.0.0.1:%d/ws" % PORT))
	return "ws://127.0.0.1:%d/ws" % PORT


static func http_base() -> String:
	if OS.has_feature("web"):
		return _web_origin()
	var http := _cfg_value("http")
	if http != "":
		return http.rstrip("/")
	var st := probe()
	var pub := String(st.get("public_url", "")).strip_edges().rstrip("/")
	if pub != "":
		return pub
	var lan := String(st.get("lan_url", "")).strip_edges().rstrip("/")
	if lan != "":
		return lan
	return "http://127.0.0.1:%d" % PORT


static func remember_link(url: String, room: String = "") -> void:
	last_url = url.strip_edges()
	if room.strip_edges() != "":
		last_room = room.strip_edges()
	if last_url != "":
		copy_text(last_url)


static func copy_join_link() -> String:
	if last_url != "":
		copy_text(last_url)
		return "Copied  " + last_url
	var st := probe()
	var pub := String(st.get("public_url", "")).strip_edges().rstrip("/")
	if pub != "":
		copy_text(pub)
		return "Server is up. Host a match to mint a room. Copied  " + pub
	return "No link yet. Choose HOST PUBLIC MATCH."


static func copy_text(text: String) -> void:
	DisplayServer.clipboard_set(text)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("navigator.clipboard.writeText(%s)" % JSON.stringify(text), true)


static func web_query(key: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var safe := key.strip_edges()
	if safe != "room" and safe != "join" and safe != "host":
		return ""
	var v = JavaScriptBridge.eval("String(new URLSearchParams(window.location.search).get('%s')||'')" % safe, true)
	return str(v).strip_edges()


static func web_has(key: String) -> bool:
	if not OS.has_feature("web"):
		return false
	var safe := key.strip_edges()
	if safe != "room" and safe != "join" and safe != "host":
		return false
	var v = JavaScriptBridge.eval("new URLSearchParams(window.location.search).has('%s')" % safe, true)
	return bool(v)


static func parse(raw: String) -> Dictionary:
	var s := raw.strip_edges()
	var out := {
		"kind": "enet",
		"host": "127.0.0.1",
		"port": 7777,
		"http_port": PORT,
		"room": "",
		"ws": "",
		"http": "",
	}
	if s == "":
		return out
	var lower := s.to_lower()
	if lower.begins_with("http://") or lower.begins_with("https://") or lower.begins_with("ws://") or lower.begins_with("wss://"):
		return _parse_url(s)
	if _is_room(s):
		out["kind"] = "ws"
		out["room"] = s.to_upper()
		out["ws"] = ws_url()
		out["http"] = http_base()
		return out
	out["kind"] = "enet"
	var host := s
	var port := 7777
	if s.contains(":") and not s.begins_with("["):
		var parts := s.rsplit(":", true, 1)
		if parts.size() == 2 and parts[1].is_valid_int():
			host = parts[0]
			port = int(parts[1])
	out["host"] = host
	out["port"] = port
	return out


static func _is_room(s: String) -> bool:
	if s.length() < 4 or s.length() > 8:
		return false
	if s.find(".") >= 0 or s.find(":") >= 0 or s.find("/") >= 0:
		return false
	for i in range(s.length()):
		var ch := s.substr(i, 1)
		if not (ch.is_valid_int() or ch.to_upper() != ch.to_lower()):
			return false
	return true


static func _parse_url(s: String) -> Dictionary:
	var scheme := ""
	var rest := s
	var cut := s.find("://")
	if cut >= 0:
		scheme = s.substr(0, cut).to_lower()
		rest = s.substr(cut + 3)
	var pathq := "/"
	var slash := rest.find("/")
	var hostport := rest
	if slash >= 0:
		hostport = rest.substr(0, slash)
		pathq = rest.substr(slash)
	var query := ""
	var qi := pathq.find("?")
	if qi >= 0:
		query = pathq.substr(qi + 1)
		pathq = pathq.substr(0, qi)
	var room := _query_get(query, "room")
	if room == "":
		room = _query_get(query, "join")
	var tls := scheme == "https" or scheme == "wss"
	var ws_scheme := "wss" if tls else "ws"
	var http_scheme := "https" if tls else "http"
	var ws := "%s://%s/ws" % [ws_scheme, hostport]
	if pathq.begins_with("/ws"):
		ws = "%s://%s%s" % [ws_scheme, hostport, pathq]
		if query != "" and not ws.contains("?"):
			ws += "?" + query
	var http_port := PORT
	if hostport.contains(":"):
		var hp := hostport.rsplit(":", true, 1)
		if hp.size() == 2 and hp[1].is_valid_int():
			http_port = int(hp[1])
	return {
		"kind": "ws",
		"host": hostport,
		"port": http_port,
		"http_port": http_port,
		"room": room.to_upper(),
		"ws": ws,
		"http": "%s://%s" % [http_scheme, hostport],
	}


static func _query_get(query: String, key: String) -> String:
	for part in query.split("&"):
		var kv := part.split("=", true, 1)
		if kv.size() >= 1 and kv[0] == key:
			return kv[1] if kv.size() > 1 else ""
	return ""


static func _web_origin() -> String:
	if not OS.has_feature("web"):
		return ""
	return str(JavaScriptBridge.eval("String(location.origin||'')", true)).rstrip("/")


static func _web_same_origin_ws() -> String:
	if not OS.has_feature("web"):
		return "ws://127.0.0.1:%d/ws" % PORT
	var proto := str(JavaScriptBridge.eval("(location.protocol==='https:')?'wss:':'ws:'", true))
	var host := str(JavaScriptBridge.eval("String(location.host||'')", true))
	return "%s//%s/ws" % [proto, host]


static func _cfg_value(key: String) -> String:
	var env := OS.get_environment("SYNDICATE_PLAY_" + key.to_upper())
	if env.strip_edges() != "":
		return env.strip_edges()
	var c := ConfigFile.new()
	if c.load(USER_CFG) != OK:
		c.load(CFG)
	return str(c.get_value("play", key, "")).strip_edges()


static func _local_api(method: int, path: String) -> String:
	var httpc := HTTPClient.new()
	if httpc.connect_to_host("127.0.0.1", PORT) != OK:
		return "Play server is not running."
	var t0 := Time.get_ticks_msec()
	while httpc.get_status() == HTTPClient.STATUS_RESOLVING or httpc.get_status() == HTTPClient.STATUS_CONNECTING:
		httpc.poll()
		if Time.get_ticks_msec() - t0 > 800:
			return "Play server is not running."
		OS.delay_msec(15)
	if httpc.get_status() != HTTPClient.STATUS_CONNECTED:
		return "Play server is not running."
	httpc.request(method, path, PackedStringArray(["Accept: application/json"]), "")
	t0 = Time.get_ticks_msec()
	var limit := 15000 if path.ends_with("/tunnel") else 8000
	while httpc.get_status() == HTTPClient.STATUS_REQUESTING:
		httpc.poll()
		if Time.get_ticks_msec() - t0 > limit:
			return "Play server did not answer."
		OS.delay_msec(20)
	if not httpc.has_response():
		return "Play server did not answer."
	var buf := PackedByteArray()
	while httpc.get_status() == HTTPClient.STATUS_BODY:
		httpc.poll()
		var chunk := httpc.read_response_body_chunk()
		if chunk.size():
			buf.append_array(chunk)
		else:
			OS.delay_msec(8)
	var parsed = JSON.parse_string(buf.get_string_from_utf8())
	if parsed is Dictionary and String(parsed.get("error", "")) != "":
		return String(parsed["error"])
	return ""
