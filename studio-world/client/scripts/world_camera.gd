extends Camera2D
## Stardew-like follow camera (see docs/STARDEW-RENDER-MODEL.md).

@export var map_size_pixels: Vector2 = Vector2(1280, 960)
@export var follow_speed: float = 480.0

var _target: Node2D

func bind_target(node: Node2D) -> void:
	_target = node
	make_current()

func _ready() -> void:
	position_smoothing_enabled = true
	position_smoothing_speed = 8.0

func _process(delta: float) -> void:
	if _target == null:
		return
	var want := _target.global_position
	# Soft follow (Stardew moves viewport at movement speed when lagging)
	global_position = global_position.lerp(want, clampf(follow_speed * delta / max(1.0, global_position.distance_to(want)), 0.0, 1.0))
	if GameConfig.PIXEL_SNAP:
		global_position = TopDown.snap_world(global_position)
	_clamp_to_map()

func _clamp_to_map() -> void:
	var vp := get_viewport_rect().size / zoom
	var half := vp * 0.5
	var pos := global_position
	pos.x = clampf(pos.x, half.x, max(half.x, map_size_pixels.x - half.x))
	pos.y = clampf(pos.y, half.y, max(half.y, map_size_pixels.y - half.y))
	global_position = pos
