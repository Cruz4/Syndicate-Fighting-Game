extends Control
## Flashy title backdrop: canvas shader + GPUParticles2D (no roster sprites on the title).

const W := 1920.0
const H := 1080.0

var t := 0.0
var pulse := 0.0
var flash := 0.0
var board: ColorRect
var flash_rect: ColorRect
var mat: ShaderMaterial

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	z_index = 0
	position = Vector2.ZERO
	size = Vector2(W, H)
	_build()

func bump() -> void:
	pulse = 1.0
	flash = 0.42

func _build() -> void:
	board = ColorRect.new()
	board.position = Vector2.ZERO
	board.size = Vector2(W, H)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	var sh: Shader = load("res://shaders/title_bg.gdshader")
	if sh != null:
		mat.shader = sh
		mat.set_shader_parameter("view", Vector2(W, H))
		board.material = mat
	else:
		board.color = Color(0.02, 0.03, 0.07)
	add_child(board)

	flash_rect = ColorRect.new()
	flash_rect.position = Vector2.ZERO
	flash_rect.size = Vector2(W, H)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(1.0, 0.92, 0.65, 0.0)
	flash_rect.z_index = 2
	var fm := CanvasItemMaterial.new()
	fm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flash_rect.material = fm
	add_child(flash_rect)

func _particles(n: int, tex: Texture2D, col: Color, pos: Vector2, dir: Vector3, spread: float,
		speed: Vector2, scale_r: Vector2, life: float, box: Vector3) -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.amount = n
	p.lifetime = life
	p.preprocess = life
	p.texture = tex
	p.position = pos
	p.z_index = 1
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.set("emission_shape_scale", box)
	pm.set("emission_box_extents", box)
	pm.direction = dir
	pm.spread = spread
	pm.gravity = Vector3(0, -18, 0)
	pm.initial_velocity_min = speed.x
	pm.initial_velocity_max = speed.y
	pm.angular_velocity_min = -55.0
	pm.angular_velocity_max = 55.0
	pm.scale_min = scale_r.x
	pm.scale_max = scale_r.y
	pm.color = col
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.2, 0.55, 1.0])
	grad.colors = PackedColorArray([
		Color(col.r, col.g, col.b, 0.0),
		Color(col.r, col.g, col.b, col.a * 0.85),
		Color(col.r, col.g, col.b, col.a),
		Color(col.r, col.g, col.b, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	p.process_material = pm
	var addm := CanvasItemMaterial.new()
	addm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = addm
	return p

func _process(delta: float) -> void:
	t += delta
	pulse = maxf(0.0, pulse - delta * 2.1)
	flash = maxf(0.0, flash - delta * 1.35)
	if mat != null:
		mat.set_shader_parameter("t", t)
		mat.set_shader_parameter("pulse", pulse)
		mat.set_shader_parameter("view", Vector2(W, H))
	if flash_rect != null:
		flash_rect.color = Color(1.0, 0.9, 0.55, flash * 0.11)

func _tex(name: String, fallback: Texture2D) -> Texture2D:
	var path := "res://assets/vfx/kenney_particles/%s" % name
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img != null:
		return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(path):
		var loaded: Texture2D = load(path)
		if loaded != null:
			return loaded
	return fallback

func _flare_tex() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var mid := 31.5
	for y in range(64):
		for x in range(64):
			var d := Vector2(float(x) - mid, float(y) - mid).length() / 31.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)

func _spark_tex() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var mid := 15.5
	for y in range(32):
		for x in range(32):
			var p := Vector2(float(x) - mid, float(y) - mid)
			var star := 1.0 - minf(abs(p.x), abs(p.y)) / 15.5
			var disc := 1.0 - p.length() / 15.5
			var a := clampf(maxf(star * star, disc * disc * disc), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)
