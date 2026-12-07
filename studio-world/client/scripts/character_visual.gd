extends SubViewportContainer
## Kenney GLB with walk/idle when available (imports on first Godot open).

@onready var _viewport: SubViewport = $SubViewport
@onready var _root: Node3D = $SubViewport/Root
@onready var _cam: Camera3D = $SubViewport/Camera3D

var _anim: AnimationPlayer
var _walking := false

func _ready() -> void:
	# stretch=true owns SubViewport size — do not set size manually.
	stretch = true
	custom_minimum_size = Vector2(88, 112)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if _viewport:
		_viewport.transparent_bg = true
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if _cam:
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = 1.15
		_cam.position = Vector3(1.35, 1.25, 1.35)
		_cam.look_at(Vector3(0, 0.55, 0))
	_setup_lighting()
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
	for anim_name in ["idle", "Idle", "character_idle"]:
		if _anim.has_animation(anim_name):
			_anim.play(anim_name)
			return

func _play_walk() -> void:
	if _anim == null:
		return
	for anim_name in ["walk", "Walk", "character_walk", "run"]:
		if _anim.has_animation(anim_name):
			_anim.play(anim_name)
			return

func _setup_lighting() -> void:
	if _root == null:
		return
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.45, 0.42, 0.55)
	e.ambient_light_energy = 0.85
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_root.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, 35, 0)
	key.light_color = Color(1.0, 0.92, 0.82)
	key.light_energy = 1.15
	key.shadow_enabled = true
	_root.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-0.8, 1.2, 0.6)
	fill.light_color = Color(0.55, 0.65, 1.0)
	fill.light_energy = 0.35
	_root.add_child(fill)
