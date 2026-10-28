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
	{
		"id": "rooftop_antenna",
		"name": "Antenna Farm",
		"tag": "Night  ·  skyline roof",
		"ambient": Color(0.44, 0.46, 0.66),
		"key": Color(0.78, 0.96, 1.40),
		"rim": Color(1.06, 0.58, 1.36),
		"night": true,
		"crowd": false,
	},
	{
		"id": "subway_platform",
		"name": "Subway Platform",
		"tag": "Underground  ·  yellow line",
		"ambient": Color(0.58, 0.64, 0.56),
		"key": Color(1.10, 1.22, 1.04),
		"rim": Color(1.24, 1.04, 0.40),
		"night": true,
		"crowd": true,
	},
	{
		"id": "beach_boardwalk",
		"name": "Boardwalk Pier",
		"tag": "Sun  ·  pier & wheel",
		"ambient": Color(0.94, 0.86, 0.78),
		"key": Color(1.34, 1.02, 0.86),
		"rim": Color(0.70, 1.08, 1.22),
		"night": false,
		"crowd": true,
	},
	{
		"id": "neon_alley",
		"name": "Neon Chop Shop",
		"tag": "Wet asphalt  ·  red & cyan",
		"ambient": Color(0.38, 0.34, 0.44),
		"key": Color(1.38, 0.60, 0.64),
		"rim": Color(0.40, 1.24, 1.36),
		"night": true,
		"crowd": true,
	},
	{
		"id": "broadcast_studio",
		"name": "Broadcast Studio",
		"tag": "On air  ·  LED wall",
		"ambient": Color(0.70, 0.74, 0.84),
		"key": Color(1.16, 1.20, 1.32),
		"rim": Color(0.66, 1.32, 0.82),
		"night": true,
		"crowd": true,
	},
	{
		"id": "park_court",
		"name": "Park Court",
		"tag": "Day  ·  asphalt & chain",
		"ambient": Color(0.92, 0.90, 0.86),
		"key": Color(1.26, 1.14, 0.94),
		"rim": Color(0.88, 1.00, 1.16),
		"night": false,
		"crowd": true,
	},
	{
		"id": "bus_terminal",
		"name": "Route 9 Terminal",
		"tag": "Rain  ·  bus bays",
		"ambient": Color(0.46, 0.52, 0.62),
		"key": Color(0.94, 1.10, 1.30),
		"rim": Color(1.24, 0.92, 0.46),
		"night": true,
		"crowd": true,
	},
	{
		"id": "corner_mart",
		"name": "Kwik-Stop Lot",
		"tag": "Midnight  ·  fluorescent",
		"ambient": Color(0.50, 0.58, 0.54),
		"key": Color(1.08, 1.30, 1.16),
		"rim": Color(1.30, 0.50, 0.86),
		"night": true,
		"crowd": true,
	},
	{
		"id": "school_gym",
		"name": "Eastside Gym",
		"tag": "Pep rally  ·  bleachers",
		"ambient": Color(0.90, 0.84, 0.74),
		"key": Color(1.24, 1.16, 0.98),
		"rim": Color(1.20, 0.86, 0.50),
		"night": false,
		"crowd": true,
	},
	{
		"id": "marina_docks",
		"name": "Pier 9 Marina",
		"tag": "Dusk  ·  docks & cranes",
		"ambient": Color(0.74, 0.58, 0.64),
		"key": Color(1.40, 0.92, 0.64),
		"rim": Color(0.64, 0.74, 1.30),
		"night": false,
		"crowd": true,
	},
	{
		"id": "speakeasy",
		"name": "Blue Note Room",
		"tag": "Smoke  ·  jazz & brass",
		"ambient": Color(0.54, 0.40, 0.36),
		"key": Color(1.34, 1.02, 0.64),
		"rim": Color(0.60, 0.74, 1.30),
		"night": true,
		"crowd": true,
	},
	{
		"id": "construction_site",
		"name": "Steelworks Site",
		"tag": "Day  ·  scaffold & crane",
		"ambient": Color(0.92, 0.88, 0.80),
		"key": Color(1.28, 1.14, 0.90),
		"rim": Color(1.10, 0.84, 0.50),
		"night": false,
		"crowd": true,
	},
	{
		"id": "night_market",
		"name": "Lantern Market",
		"tag": "Festival  ·  lanterns",
		"ambient": Color(0.56, 0.42, 0.52),
		"key": Color(1.40, 0.86, 0.60),
		"rim": Color(0.56, 0.96, 1.36),
		"night": true,
		"crowd": true,
	},
	{
		"id": "mall_atrium",
		"name": "Galleria Court",
		"tag": "Skylight  ·  food court",
		"ambient": Color(0.92, 0.92, 0.90),
		"key": Color(1.20, 1.18, 1.10),
		"rim": Color(0.92, 1.06, 1.24),
		"night": false,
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
