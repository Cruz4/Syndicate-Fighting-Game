class_name ForgeSlots
extends RefCounted
## Creation ledger. A slot is reserved when a job starts and consumed once when a
## playable version is published. Admin skips the cap. The count still records.

const BASE := 2


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


static func _write(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))


static func profile() -> Dictionary:
	var data := _read("user://forge_profile.json")
	if not data.has("reserved") or not data["reserved"] is Array:
		data["reserved"] = []
	if not data.has("consumed") or not data["consumed"] is Array:
		data["consumed"] = []
	data["arcade_clears"] = int(data.get("arcade_clears", 0))
	data["versus_wins"] = int(data.get("versus_wins", 0))
	return data


static func extra_slots() -> int:
	return maxi(0, int(_read("user://forge_entitlements.json").get("extra_slots", 0)))


static func cap(admin: bool) -> int:
	if admin:
		return 100000
	var data := profile()
	var bonus := 0
	if int(data["arcade_clears"]) > 0:
		bonus += 1
	if int(data["versus_wins"]) >= 10:
		bonus += 1
	return BASE + bonus + extra_slots()


static func used(data: Dictionary) -> int:
	return (data["reserved"] as Array).size() + (data["consumed"] as Array).size()


static func remaining(admin: bool) -> int:
	return maxi(0, cap(admin) - used(profile()))


static func try_reserve(admin: bool, job_id: String) -> bool:
	var data := profile()
	if (data["reserved"] as Array).has(job_id) or (data["consumed"] as Array).has(job_id):
		return true
	if used(data) >= cap(admin):
		return false
	(data["reserved"] as Array).append(job_id)
	_write("user://forge_profile.json", data)
	return true


static func consume(job_id: String) -> void:
	var data := profile()
	(data["reserved"] as Array).erase(job_id)
	if not (data["consumed"] as Array).has(job_id):
		(data["consumed"] as Array).append(job_id)
	_write("user://forge_profile.json", data)


static func release(job_id: String) -> void:
	var data := profile()
	if (data["consumed"] as Array).has(job_id):
		return
	(data["reserved"] as Array).erase(job_id)
	_write("user://forge_profile.json", data)


static func note_arcade_clear() -> void:
	var data := profile()
	data["arcade_clears"] = int(data["arcade_clears"]) + 1
	_write("user://forge_profile.json", data)


static func note_versus_win() -> void:
	var data := profile()
	data["versus_wins"] = int(data["versus_wins"]) + 1
	_write("user://forge_profile.json", data)
