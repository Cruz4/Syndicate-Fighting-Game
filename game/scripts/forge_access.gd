class_name ForgeAccess
extends RefCounted
## Starts the local forge. The API key stays in tools/forge/secrets.env.

const PORT := 8766


static func repo_root() -> String:
	var game := ProjectSettings.globalize_path("res://").replace("\\", "/").rstrip("/")
	return game.get_base_dir()


static func running() -> bool:
	var http := HTTPClient.new()
	if http.connect_to_host("127.0.0.1", PORT) != OK:
		return false
	var t0 := Time.get_ticks_msec()
	while http.get_status() == HTTPClient.STATUS_RESOLVING or http.get_status() == HTTPClient.STATUS_CONNECTING:
		http.poll()
		if Time.get_ticks_msec() - t0 > 600:
			return false
		OS.delay_msec(15)
	return http.get_status() == HTTPClient.STATUS_CONNECTED


static func key_file() -> String:
	return repo_root().path_join("tools/forge/secrets.env")


static func key_state() -> String:
	var main := _key_in_file(key_file())
	if main == "set":
		return "set"
	var sample := _key_in_file(repo_root().path_join("tools/forge/secrets.env.example"))
	if sample == "set":
		return "example"
	if main == "empty":
		return "empty"
	return "missing"


static func _key_in_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "missing"
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "missing"
	for line in f.get_as_text().split("\n"):
		var raw := line.strip_edges()
		if not raw.begins_with("IMAGE_API_KEY"):
			continue
		var cut := raw.split("=", true, 1)
		if cut.size() < 2:
			return "empty"
		var value := cut[1].strip_edges().trim_prefix("\"").trim_suffix("\"").trim_prefix("'").trim_suffix("'")
		return "set" if value != "" else "empty"
	return "empty"


static func ensure() -> String:
	if running():
		return ""
	var root := repo_root()
	var py := root.path_join("tools/.venv/Scripts/python.exe")
	var server := root.path_join("tools/forge/server.py")
	if not FileAccess.file_exists(server):
		return "Forge files are missing."
	if not FileAccess.file_exists(py):
		return "Python for the forge is missing."
	var storage := OS.get_user_data_dir()
	var pid := OS.create_process(py, PackedStringArray([server, "--storage", storage, "--port", str(PORT)]), false)
	if pid == -1:
		return "Could not start the forge."
	for i in range(30):
		OS.delay_msec(200)
		if running():
			return ""
	return "Forge is starting. Wait a second and try again."


static func write_stop_flag() -> void:
	var path := repo_root().path_join("tools/forge/STOP_GENS")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string("stopped\n")


static func pause_config() -> void:
	var path := repo_root().path_join("tools/forge/config.local.json")
	var data: Dictionary = {}
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				data = parsed
	var preset := String(data.get("preset", ""))
	if preset != "" and preset != "paused" and preset != "off" and preset != "stop" and String(data.get("preset_before_pause", "")) == "":
		data["preset_before_pause"] = preset
	data["preset"] = "paused"
	var w := FileAccess.open(path, FileAccess.WRITE)
	if w:
		w.store_string(JSON.stringify(data, "\t"))


static func kill_draw_helpers() -> void:
	var ps := (
		"Get-CimInstance Win32_Process | "
		+ "Where-Object { $_.Name -match 'python' -and $_.CommandLine -match 'redraw\\.py|_wait_sd\\.py' } | "
		+ "ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
	)
	OS.execute("powershell", PackedStringArray(["-NoProfile", "-Command", ps]), [], true, false)


static func stop_gens() -> void:
	write_stop_flag()
	pause_config()
	kill_draw_helpers()
	var root := repo_root()
	var py := root.path_join("tools/.venv/Scripts/python.exe")
	var script := root.path_join("tools/forge/stop_gens.py")
	if not FileAccess.file_exists(script):
		return
	var args := PackedStringArray([script, "--storage", OS.get_user_data_dir()])
	if FileAccess.file_exists(py):
		OS.execute(py, args, [], true, false)
	else:
		OS.execute("python", args, [], true, false)
