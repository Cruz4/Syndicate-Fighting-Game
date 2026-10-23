extends SubViewportContainer
## Kenney GLB with walk/idle when available (imports on first Godot open).

@onready var _viewport: SubViewport = $SubViewport
@onready var _root: Node3D = $SubViewport/Root
@onready var _cam: Camera3D = $SubViewport/Camera3D

var _anim: AnimationPlayer
var _walking := false

func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(72, 96)
	if _cam:
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = 1.35
		_cam.position = Vector3(1.2, 1.1, 1.2)
		_cam.look_at(Vector3(0, 0.5, 0))
	var path := "res://assets/characters/character-male-a.glb"
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			_root.add_child(inst)
			_anim = _find_anim(inst)
			_play_idle()

func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var a := _find_anim(c)
		if a:
			return a
	return null

func set_walking(on: bool) -> void:
	if _walking == on:
		return
	_walking = on
	if on:
		_play_walk()
	else:
		_play_idle()

func _play_idle() -> void:
	if _anim == null:
		return
	for name in ["idle", "Idle", "character_idle"]:
		if _anim.has_animation(name):
			_anim.play(name)
			return

func _play_walk() -> void:
	if _anim == null:
		return
	for name in ["walk", "Walk", "character_walk", "run"]:
		if _anim.has_animation(name):
			_anim.play(name)
			return
