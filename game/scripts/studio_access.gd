extends Node
## Finds the copied project folder, starts Sprite Studio, and stores the admin password.

const PORT := 8765
const HASH_PREFIX := "syndicate-studio|"

var last_status := {}

func repo_root() -> String:
	var game := ProjectSettings.globalize_path("res://").replace("\\", "/").rstrip("/")
	return game.get_base_dir()

func available() -> bool:
	return FileAccess.file_exists(repo_root().path_join("tools/sprite_studio/server.py"))

func auth_path() -> String:
	return repo_root().path_join("tools/sprite_studio/workspace/auth.json")

func _hash(password: String) -> String:
	return (HASH_PREFIX + password).sha256_text()

func _load_auth() -> Dictionary:
	var path := auth_path()
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}

func _save_auth(data: Dictionary) -> void:
	var path := auth_path()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, " "))

func has_password() -> bool:
	return String(_load_auth().get("password_hash", "")).strip_edges() != ""

func password_ok(password: String) -> bool:
	var stored := String(_load_auth().get("password_hash", "")).strip_edges()
	if stored == "" or password.strip_edges() == "":
		return false
	return stored == _hash(password.strip_edges())

func set_password(password: String) -> String:
	var pw := password.strip_edges()
	if pw.length() < 4:
		return "Password must be at least 4 characters."
	var data := _load_auth()
	if String(data.get("token", "")).strip_edges() == "":
		data["token"] = _new_token()
	data["password_hash"] = _hash(pw)
	_save_auth(data)
	return ""

func _new_token() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var chars := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"
	var out := ""
	for i in range(24):
		out += chars[rng.randi_range(0, chars.length() - 1)]
	return out

func lan_ip() -> String:
	for ip in IP.get_local_addresses():
		var s := String(ip)
		if s.find(".") < 0:
			continue
		if s.begins_with("127.") or s.begins_with("169.254.") or s.begins_with("0."):
			continue
		return s
	return ""

func local_url() -> String:
	return "http://127.0.0.1:%d/" % PORT

func phone_url() -> String:
	var ip := lan_ip()
	if ip == "":
		return local_url()
	return "http://%s:%d/" % [ip, PORT]

func running() -> bool:
	return not probe().is_empty()

func probe() -> Dictionary:
	var http := HTTPClient.new()
	if http.connect_to_host("127.0.0.1", PORT) != OK:
		last_status = {}
		return {}
	var t0 := Time.get_ticks_msec()
	while http.get_status() == HTTPClient.STATUS_RESOLVING or http.get_status() == HTTPClient.STATUS_CONNECTING:
		http.poll()
		if Time.get_ticks_msec() - t0 > 800:
			last_status = {}
			return {}
		OS.delay_msec(20)
	if http.get_status() != HTTPClient.STATUS_CONNECTED:
		last_status = {}
		return {}
	http.request(HTTPClient.METHOD_GET, "/api/status", PackedStringArray(["Accept: application/json"]))
	t0 = Time.get_ticks_msec()
	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		http.poll()
		if Time.get_ticks_msec() - t0 > 1200:
			last_status = {}
			return {}
		OS.delay_msec(20)
	if not http.has_response():
		last_status = {}
		return {}
	var buf := PackedByteArray()
	while http.get_status() == HTTPClient.STATUS_BODY:
		http.poll()
		var chunk := http.read_response_body_chunk()
		if chunk.size():
			buf.append_array(chunk)
		else:
			OS.delay_msec(10)
	var parsed = JSON.parse_string(buf.get_string_from_utf8())
	if parsed is Dictionary:
		last_status = parsed
		return parsed
	last_status = {}
	return {}

func start_server() -> String:
	if not available():
		return "Sprite Studio files are missing from this folder."
	if running():
		return ""
	var root := repo_root()
	var py := root.path_join("tools/.venv/Scripts/python.exe")
	var server := root.path_join("tools/sprite_studio/server.py")
	var bat := root.path_join("tools/start_sprite_studio.bat")
	var pid := -1
	if FileAccess.file_exists(py) and FileAccess.file_exists(server):
		pid = OS.create_process(py, PackedStringArray([server]), false)
	elif FileAccess.file_exists(bat):
		pid = OS.create_process(bat, PackedStringArray(), true)
	else:
		return "Could not find Sprite Studio launcher."
	if pid == -1:
		return "Could not start Sprite Studio."
	for i in range(25):
		OS.delay_msec(200)
		if running():
			return ""
	return "Studio is starting. Wait a few seconds, then Open."

func open_browser(which: String = "local") -> void:
	var url := local_url() if which == "local" else phone_url()
	OS.shell_open(url)

func copy_phone_url() -> void:
	DisplayServer.clipboard_set(phone_url())
