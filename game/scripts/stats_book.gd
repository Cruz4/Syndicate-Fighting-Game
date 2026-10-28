class_name StatsBook
extends RefCounted
## Local records. Versus, arcade, training, online, challenge, and survival.
## each keep their own line. The file is user://syndicate_stats.json.

const PATH := "user://syndicate_stats.json"

static func load_all() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {"modes": {}}
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return {"modes": {}}
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {"modes": {}}

static func save_all(data: Dictionary) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))

static func _mode(data: Dictionary, mode: String) -> Dictionary:
	var modes: Dictionary = data.get("modes", {})
	if not modes.has(mode):
		modes[mode] = {
			"played": 0, "wins": 0, "losses": 0,
			"dealt": 0, "taken": 0, "best_combo": 0, "supers": 0, "parries": 0,
			"time": 0, "best_wave": 0, "best_time": 0, "best_stocks": 0,
		}
	data["modes"] = modes
	return modes[mode]

static func note_fight(mode: String, won: bool, dealt: int, taken: int, combo: int, supers: int, parries: int, ticks: int, wave: int = 0, clear_time: int = 0, stocks: int = 0) -> void:
	var data := load_all()
	var row := _mode(data, mode)
	row["played"] = int(row["played"]) + 1
	if won:
		row["wins"] = int(row["wins"]) + 1
	else:
		row["losses"] = int(row["losses"]) + 1
	row["dealt"] = int(row["dealt"]) + dealt
	row["taken"] = int(row["taken"]) + taken
	row["best_combo"] = maxi(int(row["best_combo"]), combo)
	row["supers"] = int(row["supers"]) + supers
	row["parries"] = int(row["parries"]) + parries
	row["time"] = int(row["time"]) + ticks
	row["best_wave"] = maxi(int(row["best_wave"]), wave)
	if clear_time > 0 and (int(row["best_time"]) == 0 or clear_time < int(row["best_time"])):
		row["best_time"] = clear_time
	row["best_stocks"] = maxi(int(row["best_stocks"]), stocks)
	save_all(data)

static func line(mode: String) -> String:
	var row: Dictionary = _mode(load_all(), mode)
	if int(row["played"]) <= 0 and mode != "all":
		return "No record yet"
	var bits := ["%dW-%dL" % [int(row["wins"]), int(row["losses"])]]
	if int(row["best_wave"]) > 0:
		bits.append("wave %d" % int(row["best_wave"]))
	if int(row["best_time"]) > 0:
		bits.append("best %0.1fs" % (float(row["best_time"]) / 60.0))
	if int(row["best_stocks"]) > 0:
		bits.append("stocks %d" % int(row["best_stocks"]))
	bits.append("combo %d" % int(row["best_combo"]))
	return "  ".join(bits)

static func page_lines() -> PackedStringArray:
	var out := PackedStringArray()
	var modes := ["versus", "arcade", "training", "online", "survival", "time", "damage", "super"]
	var data := load_all()
	var dealt := 0
	var taken := 0
	var supers := 0
	var parries := 0
	var time := 0
	var combo := 0
	for mode in modes:
		var row: Dictionary = (data.get("modes", {}) as Dictionary).get(mode, {})
		dealt += int(row.get("dealt", 0))
		taken += int(row.get("taken", 0))
		supers += int(row.get("supers", 0))
		parries += int(row.get("parries", 0))
		time += int(row.get("time", 0))
		combo = maxi(combo, int(row.get("best_combo", 0)))
		out.append("%s    %s" % [mode.to_upper(), line(mode)])
	out.append("ALL    dealt %d    taken %d    supers %d    parries %d    combo %d    time %0.1f min" % [
		dealt, taken, supers, parries, combo, float(time) / 3600.0,
	])
	return out
