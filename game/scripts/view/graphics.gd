class_name Gfx
extends RefCounted
## Persistent display / graphics options. Applied live from Settings.

const SAVE := "user://graphics.cfg"
const BASE := Vector2i(1920, 1080)
const PRESETS := ["LOW", "MEDIUM", "HIGH", "ULTRA", "CUSTOM"]
const MODES := ["WINDOWED", "BORDERLESS", "FULLSCREEN"]
const VSYNCS := ["OFF", "ON", "ADAPTIVE", "MAILBOX"]
const FPS_CAPS := [30, 60, 120, 144, 240, 0]
const AA_NAMES := ["OFF", "FXAA", "MSAA 2X", "MSAA 4X", "MSAA 8X"]
const ASPECTS := ["FIT", "FILL", "STRETCH"]
const GLOW_NAMES := ["OFF", "LOW", "HIGH"]
const AMOUNT := ["OFF", "LOW", "FULL"]

const R_PRESET := 0
const R_MODE := 1
const R_RES := 2
const R_MONITOR := 3
const R_VSYNC := 4
const R_FPSCAP := 5
const R_ASPECT := 6
const R_INTEGER := 7
const R_AA := 8
const R_FILTER := 9
const R_HDR := 10
const R_GLOW := 11
const R_SHAKE := 12
const R_FX := 13
const R_SHADOWS := 14
const R_BLOOD := 15
const R_BRIGHT := 16
const R_CONTRAST := 17
const R_SAT := 18
const R_FPS := 19
const R_RESET := 20
const SETTING_ROWS := 21

static var loaded := false
static var preset := 3
static var mode := 0
static var width := 1920
static var height := 1080
static var monitor := 0
static var vsync := 1
static var fps_i := 1
static var aspect := 0
static var integer_scale := false
static var aa := 1
static var filter_linear := true
static var hdr := true
static var glow := 2
static var shake := 2
static var fx := 2
static var shadows := true
static var brightness := 1.0
static var contrast := 1.0
static var saturation := 1.0
static var show_fps := false
static var _overlay: CanvasLayer


static func ensure() -> void:
	if loaded:
		_boot_overlay()
		return
	loaded = true
	if FileAccess.file_exists(SAVE):
		_read()
		apply()
	else:
		_sync_from_window()
	_boot_overlay()


static func menu_len() -> int:
	return SETTING_ROWS + 1


static func clamp_scroll(cursor: int, scroll: int, vis: int) -> int:
	var max_s := maxi(0, menu_len() - vis)
	var s := clampi(scroll, 0, max_s)
	if cursor < s:
		return cursor
	if cursor >= s + vis:
		return cursor - vis + 1
	return s


static func row_label(i: int) -> String:
	ensure()
	match i:
		R_PRESET:
			return "PRESET    " + String(PRESETS[clampi(preset, 0, PRESETS.size() - 1)])
		R_MODE:
			return "DISPLAY MODE    " + String(MODES[clampi(mode, 0, MODES.size() - 1)])
		R_RES:
			return "RESOLUTION    %d x %d" % [width, height]
		R_MONITOR:
			var n := maxi(1, DisplayServer.get_screen_count())
			return "MONITOR    %d / %d" % [clampi(monitor, 0, n - 1) + 1, n]
		R_VSYNC:
			return "VSYNC    " + String(VSYNCS[clampi(vsync, 0, VSYNCS.size() - 1)])
		R_FPSCAP:
			var cap := int(FPS_CAPS[clampi(fps_i, 0, FPS_CAPS.size() - 1)])
			return "FRAME LIMIT    " + ("UNLIMITED" if cap == 0 else str(cap))
		R_ASPECT:
			return "ASPECT    " + String(ASPECTS[clampi(aspect, 0, ASPECTS.size() - 1)])
		R_INTEGER:
			return "INTEGER SCALE    " + ("ON" if integer_scale else "OFF")
		R_AA:
			return "ANTI-ALIASING    " + String(AA_NAMES[clampi(aa, 0, AA_NAMES.size() - 1)])
		R_FILTER:
			return "TEXTURES    " + ("SMOOTH" if filter_linear else "SHARP")
		R_HDR:
			return "HDR    " + ("ON" if hdr else "OFF")
		R_GLOW:
			return "GLOW    " + String(GLOW_NAMES[clampi(glow, 0, GLOW_NAMES.size() - 1)])
		R_SHAKE:
			return "SCREEN SHAKE    " + String(AMOUNT[clampi(shake, 0, AMOUNT.size() - 1)])
		R_FX:
			return "EFFECTS    " + String(AMOUNT[clampi(fx, 0, AMOUNT.size() - 1)])
		R_SHADOWS:
			return "SHADOWS    " + ("ON" if shadows else "OFF")
		R_BLOOD:
			BloodFx.ensure_loaded()
			return "BLOOD    " + BloodFx.level_name()
		R_BRIGHT:
			return "BRIGHTNESS    %d%%" % int(round(brightness * 100.0))
		R_CONTRAST:
			return "CONTRAST    %d%%" % int(round(contrast * 100.0))
		R_SAT:
			return "SATURATION    %d%%" % int(round(saturation * 100.0))
		R_FPS:
			return "FPS COUNTER    " + ("ON" if show_fps else "OFF")
		R_RESET:
			return "RESET DEFAULTS"
		_:
			return "BACK"


static func labels() -> PackedStringArray:
	var out := PackedStringArray()
	for i in range(menu_len()):
		out.append(row_label(i))
	return out


static func cycle(i: int, dir: int) -> void:
	ensure()
	if i < 0 or i >= SETTING_ROWS or i == R_RESET:
		return
	var d := 1 if dir >= 0 else -1
	match i:
		R_PRESET:
			preset = posmod(preset + d, 4)
			_apply_preset(preset)
		R_MODE:
			mode = posmod(mode + d, MODES.size())
			_mark_custom()
		R_RES:
			_cycle_res(d)
			_mark_custom()
		R_MONITOR:
			var n := maxi(1, DisplayServer.get_screen_count())
			monitor = posmod(monitor + d, n)
			_mark_custom()
		R_VSYNC:
			vsync = posmod(vsync + d, VSYNCS.size())
			_mark_custom()
		R_FPSCAP:
			fps_i = posmod(fps_i + d, FPS_CAPS.size())
			_mark_custom()
		R_ASPECT:
			aspect = posmod(aspect + d, ASPECTS.size())
			_mark_custom()
		R_INTEGER:
			integer_scale = not integer_scale
			_mark_custom()
		R_AA:
			aa = posmod(aa + d, AA_NAMES.size())
			_mark_custom()
		R_FILTER:
			filter_linear = not filter_linear
			_mark_custom()
		R_HDR:
			hdr = not hdr
			_mark_custom()
		R_GLOW:
			glow = posmod(glow + d, GLOW_NAMES.size())
			_mark_custom()
		R_SHAKE:
			shake = posmod(shake + d, AMOUNT.size())
			_mark_custom()
		R_FX:
			fx = posmod(fx + d, AMOUNT.size())
			_mark_custom()
		R_SHADOWS:
			shadows = not shadows
			_mark_custom()
		R_BLOOD:
			BloodFx.ensure_loaded()
			BloodFx.set_level(posmod(BloodFx.level + d, 3))
		R_BRIGHT:
			brightness = clampf(brightness + 0.05 * float(d), 0.5, 1.5)
			_mark_custom()
		R_CONTRAST:
			contrast = clampf(contrast + 0.05 * float(d), 0.5, 1.5)
			_mark_custom()
		R_SAT:
			saturation = clampf(saturation + 0.05 * float(d), 0.0, 1.5)
			_mark_custom()
		R_FPS:
			show_fps = not show_fps
	apply()


static func reset() -> void:
	ensure()
	preset = 3
	mode = 0
	width = 1920
	height = 1080
	monitor = 0
	vsync = 1
	fps_i = 1
	aspect = 0
	integer_scale = false
	aa = 1
	filter_linear = true
	hdr = true
	glow = 2
	shake = 2
	fx = 2
	shadows = true
	brightness = 1.0
	contrast = 1.0
	saturation = 1.0
	show_fps = false
	_apply_preset(3)
	BloodFx.set_level(2)
	apply()


static func shake_amount() -> float:
	ensure()
	match clampi(shake, 0, 2):
		0:
			return 0.0
		1:
			return 0.4
		_:
			return 1.0


static func fx_amount() -> float:
	ensure()
	match clampi(fx, 0, 2):
		0:
			return 0.0
		1:
			return 0.45
		_:
			return 1.0


static func apply() -> void:
	_apply_window()
	_apply_viewport()
	_apply_world()
	_boot_overlay()
	if _overlay != null and _overlay.has_method("sync"):
		_overlay.call("sync")
	_write()


static func tune_environment(e: Environment) -> void:
	if e == null:
		return
	ensure()
	match clampi(glow, 0, 2):
		0:
			e.glow_enabled = false
		1:
			e.glow_enabled = true
			e.glow_intensity = 0.28
			e.glow_strength = 0.7
			e.glow_bloom = 0.012
			e.glow_hdr_threshold = 1.05
			e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		_:
			e.glow_enabled = true
			e.glow_intensity = 0.55
			e.glow_strength = 0.8
			e.glow_bloom = 0.03
			e.glow_hdr_threshold = 0.95
			e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN


static func _mark_custom() -> void:
	preset = 4


static func _apply_preset(p: int) -> void:
	preset = clampi(p, 0, 3)
	match preset:
		0:
			vsync = 1
			fps_i = 1
			aa = 0
			filter_linear = false
			hdr = false
			glow = 0
			shake = 0
			fx = 0
			shadows = false
			integer_scale = true
			BloodFx.set_level(1)
		1:
			vsync = 1
			fps_i = 1
			aa = 1
			filter_linear = true
			hdr = true
			glow = 1
			shake = 1
			fx = 1
			shadows = true
			integer_scale = false
			BloodFx.set_level(1)
		2:
			vsync = 1
			fps_i = 2
			aa = 2
			filter_linear = true
			hdr = true
			glow = 2
			shake = 2
			fx = 2
			shadows = true
			integer_scale = false
			BloodFx.set_level(2)
		_:
			vsync = 3
			fps_i = 5
			aa = 3
			filter_linear = true
			hdr = true
			glow = 2
			shake = 2
			fx = 2
			shadows = true
			integer_scale = false
			BloodFx.set_level(2)


static func _cycle_res(dir: int) -> void:
	var list := _res_list()
	var cur := Vector2i(width, height)
	var at := 0
	for i in range(list.size()):
		if list[i] == cur:
			at = i
			break
	var nxt: Vector2i = list[posmod(at + dir, list.size())]
	width = nxt.x
	height = nxt.y


static func _res_list() -> Array[Vector2i]:
	var native := _native()
	var cand: Array[Vector2i] = [
		Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900),
		Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), native,
		Vector2i(width, height),
	]
	var out: Array[Vector2i] = []
	var seen := {}
	for r in cand:
		if r.x < 640 or r.y < 360:
			continue
		if r.x > native.x or r.y > native.y:
			continue
		var k := "%dx%d" % [r.x, r.y]
		if seen.has(k):
			continue
		seen[k] = true
		out.append(r)
	if out.is_empty():
		out.append(native)
	return out


static func _native() -> Vector2i:
	var i := clampi(monitor, 0, maxi(0, DisplayServer.get_screen_count() - 1))
	var s := DisplayServer.screen_get_size(i)
	if s.x < 640 or s.y < 360:
		return BASE
	return s


static func _win() -> Window:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root
	return null


static func _apply_window() -> void:
	if OS.has_feature("web"):
		return
	var win := _win()
	if win == null:
		return
	monitor = clampi(monitor, 0, maxi(0, DisplayServer.get_screen_count() - 1))
	DisplayServer.window_set_current_screen(monitor)
	var vs := [
		DisplayServer.VSYNC_DISABLED,
		DisplayServer.VSYNC_ENABLED,
		DisplayServer.VSYNC_ADAPTIVE,
		DisplayServer.VSYNC_MAILBOX,
	]
	DisplayServer.window_set_vsync_mode(vs[clampi(vsync, 0, vs.size() - 1)])
	Engine.max_fps = int(FPS_CAPS[clampi(fps_i, 0, FPS_CAPS.size() - 1)])
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_size = BASE
	match clampi(aspect, 0, 2):
		1:
			win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		2:
			win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		_:
			win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	win.content_scale_stretch = (
		Window.CONTENT_SCALE_STRETCH_INTEGER if integer_scale else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	)
	var native := _native()
	match clampi(mode, 0, 2):
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		2:
			var sz := Vector2i(clampi(width, 640, native.x), clampi(height, 360, native.y))
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(sz)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			var wsz := Vector2i(clampi(width, 640, native.x), clampi(height, 360, native.y))
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_size(wsz)
			var origin := DisplayServer.screen_get_position(monitor)
			var area := DisplayServer.screen_get_usable_rect(monitor)
			var pos := origin + Vector2i(
				maxi(0, int(area.size.x - wsz.x) / 2),
				maxi(0, int(area.size.y - wsz.y) / 2)
			)
			DisplayServer.window_set_position(pos)


static func _apply_viewport() -> void:
	var win := _win()
	if win == null:
		return
	win.use_hdr_2d = hdr
	win.canvas_item_default_texture_filter = (
		Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR if filter_linear
		else Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	)
	win.msaa_2d = Viewport.MSAA_DISABLED
	win.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	match clampi(aa, 0, 4):
		1:
			win.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		2:
			win.msaa_2d = Viewport.MSAA_2X
		3:
			win.msaa_2d = Viewport.MSAA_4X
		4:
			win.msaa_2d = Viewport.MSAA_8X


static func _apply_world() -> void:
	var win := _win()
	if win == null:
		return
	_tune_tree(win)
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for n in tree.get_nodes_in_group("gfx_shadows"):
		if n is CanvasItem:
			(n as CanvasItem).visible = shadows


static func _tune_tree(n: Node) -> void:
	if n is WorldEnvironment:
		var env := (n as WorldEnvironment).environment
		if env != null:
			tune_environment(env)
	for c in n.get_children():
		_tune_tree(c)


static func _sync_from_window() -> void:
	var win := _win()
	if win == null:
		return
	monitor = DisplayServer.window_get_current_screen()
	var sz := DisplayServer.window_get_size()
	if sz.x >= 640 and sz.y >= 360:
		width = sz.x
		height = sz.y
	var wm := DisplayServer.window_get_mode()
	if wm == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		mode = 2
	elif wm == DisplayServer.WINDOW_MODE_FULLSCREEN:
		mode = 1
	else:
		mode = 0
	var vsm := DisplayServer.window_get_vsync_mode()
	match vsm:
		DisplayServer.VSYNC_DISABLED:
			vsync = 0
		DisplayServer.VSYNC_ADAPTIVE:
			vsync = 2
		DisplayServer.VSYNC_MAILBOX:
			vsync = 3
		_:
			vsync = 1
	var cap := Engine.max_fps
	fps_i = 1
	for i in range(FPS_CAPS.size()):
		if int(FPS_CAPS[i]) == cap:
			fps_i = i
			break
	hdr = win.use_hdr_2d


static func _boot_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		return
	var win := _win()
	if win == null:
		return
	var existing := win.get_node_or_null("GfxOverlay")
	if existing is CanvasLayer:
		_overlay = existing
		return
	var overlay := GfxOverlay.new()
	overlay.name = "GfxOverlay"
	_overlay = overlay
	win.add_child.call_deferred(overlay)


static func _read() -> void:
	var c := ConfigFile.new()
	if c.load(SAVE) != OK:
		return
	preset = clampi(int(c.get_value("gfx", "preset", 3)), 0, 4)
	mode = clampi(int(c.get_value("gfx", "mode", 0)), 0, 2)
	width = maxi(640, int(c.get_value("gfx", "width", 1920)))
	height = maxi(360, int(c.get_value("gfx", "height", 1080)))
	monitor = maxi(0, int(c.get_value("gfx", "monitor", 0)))
	vsync = clampi(int(c.get_value("gfx", "vsync", 1)), 0, 3)
	fps_i = clampi(int(c.get_value("gfx", "fps_i", 1)), 0, FPS_CAPS.size() - 1)
	aspect = clampi(int(c.get_value("gfx", "aspect", 0)), 0, 2)
	integer_scale = bool(c.get_value("gfx", "integer", false))
	aa = clampi(int(c.get_value("gfx", "aa", 1)), 0, 4)
	filter_linear = bool(c.get_value("gfx", "filter", true))
	hdr = bool(c.get_value("gfx", "hdr", true))
	glow = clampi(int(c.get_value("gfx", "glow", 2)), 0, 2)
	shake = clampi(int(c.get_value("gfx", "shake", 2)), 0, 2)
	fx = clampi(int(c.get_value("gfx", "fx", 2)), 0, 2)
	shadows = bool(c.get_value("gfx", "shadows", true))
	brightness = clampf(float(c.get_value("gfx", "brightness", 1.0)), 0.5, 1.5)
	contrast = clampf(float(c.get_value("gfx", "contrast", 1.0)), 0.5, 1.5)
	saturation = clampf(float(c.get_value("gfx", "saturation", 1.0)), 0.0, 1.5)
	show_fps = bool(c.get_value("gfx", "show_fps", false))


static func _write() -> void:
	var c := ConfigFile.new()
	c.set_value("gfx", "preset", preset)
	c.set_value("gfx", "mode", mode)
	c.set_value("gfx", "width", width)
	c.set_value("gfx", "height", height)
	c.set_value("gfx", "monitor", monitor)
	c.set_value("gfx", "vsync", vsync)
	c.set_value("gfx", "fps_i", fps_i)
	c.set_value("gfx", "aspect", aspect)
	c.set_value("gfx", "integer", integer_scale)
	c.set_value("gfx", "aa", aa)
	c.set_value("gfx", "filter", filter_linear)
	c.set_value("gfx", "hdr", hdr)
	c.set_value("gfx", "glow", glow)
	c.set_value("gfx", "shake", shake)
	c.set_value("gfx", "fx", fx)
	c.set_value("gfx", "shadows", shadows)
	c.set_value("gfx", "brightness", brightness)
	c.set_value("gfx", "contrast", contrast)
	c.set_value("gfx", "saturation", saturation)
	c.set_value("gfx", "show_fps", show_fps)
	c.save(SAVE)


class GfxOverlay extends CanvasLayer:
	var grade: ColorRect
	var fps_lab: Label
	var mat: ShaderMaterial
	var _acc := 0.0
	var _shown := 0.0

	func _ready() -> void:
		layer = 128
		process_mode = Node.PROCESS_MODE_ALWAYS
		follow_viewport_enabled = false
		grade = ColorRect.new()
		grade.set_anchors_preset(Control.PRESET_FULL_RECT)
		grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grade.color = Color.WHITE
		mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float brightness : hint_range(0.5, 1.5) = 1.0;
uniform float contrast : hint_range(0.5, 1.5) = 1.0;
uniform float saturation : hint_range(0.0, 1.5) = 1.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	c *= brightness;
	c = mix(vec3(0.5), c, contrast);
	float g = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(g), c, saturation);
	COLOR = vec4(c, 1.0);
}
"""
		mat.shader = sh
		grade.material = mat
		add_child(grade)
		fps_lab = Label.new()
		fps_lab.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		fps_lab.offset_left = -340.0
		fps_lab.offset_top = 16.0
		fps_lab.offset_right = -24.0
		fps_lab.offset_bottom = 92.0
		fps_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		fps_lab.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		fps_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fps_lab.add_theme_font_override("font", UiKit.display())
		fps_lab.add_theme_font_size_override("font_size", 28)
		fps_lab.add_theme_color_override("font_color", UiKit.GOLD_HI)
		fps_lab.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.04, 0.92))
		fps_lab.add_theme_constant_override("outline_size", 10)
		add_child(fps_lab)
		sync()

	func sync() -> void:
		if mat != null:
			mat.set_shader_parameter("brightness", Gfx.brightness)
			mat.set_shader_parameter("contrast", Gfx.contrast)
			mat.set_shader_parameter("saturation", Gfx.saturation)
		if grade != null:
			grade.visible = (
				not is_equal_approx(Gfx.brightness, 1.0)
				or not is_equal_approx(Gfx.contrast, 1.0)
				or not is_equal_approx(Gfx.saturation, 1.0)
			)
		if fps_lab != null:
			fps_lab.visible = Gfx.show_fps

	func _process(delta: float) -> void:
		if fps_lab == null or not Gfx.show_fps:
			if fps_lab != null:
				fps_lab.visible = false
			return
		fps_lab.visible = true
		var fps := Engine.get_frames_per_second()
		_acc += delta
		if _shown <= 0.1 or _acc >= 0.12:
			_shown = fps
			_acc = 0.0
			var ms := 0.0 if _shown <= 0.1 else 1000.0 / _shown
			fps_lab.text = "%d FPS\n%.1f ms" % [int(round(_shown)), ms]
