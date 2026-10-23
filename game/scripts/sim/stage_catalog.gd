class_name StageCatalog
extends RefCounted
## Arena definitions. Every stage is painted in Stage (parallax layers); the reference photos in
## assets/stages are art references only and are never drawn in game.

const DEFAULT_ID := "civic_plaza"

static var _list: Array = [
	{
		"id": "civic_plaza",
		"name": "Civic Plaza",
		"tag": "Day  ·  open court",
		"ambient": Color(0.88, 0.86, 0.84),
		"key": Color(1.18, 1.10, 0.96),
		"rim": Color(1.12, 1.05, 0.88),
		"night": false,
		"crowd": true,
	},
	{
		"id": "campus_court",
		"name": "Campus Court",
		"tag": "Golden hour  ·  glass lobby",
		"ambient": Color(0.78, 0.70, 0.60),
		"key": Color(1.28, 1.08, 0.78),
		"rim": Color(1.05, 0.78, 0.95),
		"night": false,
		"crowd": true,
	},
	{
		"id": "waffle_night",
		"name": "Waffle House",
		"tag": "Rain  ·  neon lot",
		"ambient": Color(0.52, 0.54, 0.64),
		"key": Color(1.22, 1.08, 0.72),
		"rim": Color(0.72, 0.88, 1.18),
		"night": true,
		"crowd": true,
	},
	{
		"id": "warehouse",
		"name": "Syndicate Warehouse",
		"tag": "Classic  ·  neon club",
		"ambient": Color(0.50, 0.42, 0.58),
		"key": Color(0.95, 1.22, 1.38),
		"rim": Color(1.28, 0.72, 1.12),
		"night": true,
		"crowd": true,
	},
]

static func all() -> Array:
	return _list

static func ids() -> Array:
	var out: Array = []
	for row in _list:
		out.append(String(row["id"]))
	return out

static func get_def(stage_id: String) -> Dictionary:
	for row in _list:
		if String(row["id"]) == stage_id:
			return row
	return _list[0]

static func index_of(stage_id: String) -> int:
	for i in range(_list.size()):
		if String(_list[i]["id"]) == stage_id:
			return i
	return 0
