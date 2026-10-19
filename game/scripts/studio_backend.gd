extends Node
## Watches Sprite Studio's live stamp and reloads fighter files while the game is running.

signal pushed(fighters: PackedStringArray)

const LIVE := "res://data/studio_live.json"

var _gen := -1
var _wait := 0.0

func _ready() -> void:
	_poll(true)

func _process(delta: float) -> void:
	_wait += delta
	if _wait < 0.4:
		return
	_wait = 0.0
	_poll(false)

func _poll(first: bool) -> void:
	if not FileAccess.file_exists(LIVE):
		return
	var file := FileAccess.open(LIVE, FileAccess.READ)
	if file == null:
		return
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		return
	var gen := int(data.get("gen", 0))
	if gen == _gen:
		return
	_gen = gen
	if first:
		return
	var ids: Array = data.get("fighters", [])
	FighterDef.apply_studio_push(ids)
	var packed := PackedStringArray()
	for fid in ids:
		packed.append(String(fid))
	pushed.emit(packed)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("studio_refresh"):
		scene.studio_refresh(packed)
