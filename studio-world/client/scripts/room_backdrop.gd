extends CanvasLayer
## Full-screen studio mood behind the isometric room (not walkable art).

func _ready() -> void:
	layer = -10
	var rect := TextureRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	var grad := Gradient.new()
	grad.set_color(0, Color(0.06, 0.05, 0.12))
	grad.set_color(1, Color(0.14, 0.08, 0.22))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.35)
	tex.fill_to = Vector2(0.85, 0.95)
	tex.width = 256
	tex.height = 256
	rect.texture = tex
	add_child(rect)
	# Soft vignette bars
	var top := ColorRect.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 120.0
	top.color = Color(0.02, 0.02, 0.05, 0.55)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
