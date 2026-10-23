extends Control

const StageCat := preload("res://scripts/sim/stage_catalog.gd")
const StageScript := preload("res://scripts/view/stage.gd")
## Pick arena after fighters are locked in. Each card shows a live render of the real stage.

signal picked(stage_id: String)
signal cancelled()

const W := 1920.0
const H := 1080.0
const PREVIEW_W := 500
const PREVIEW_H := 400
const PREVIEW_WORLD_W := 1500.0   # world units across the card: tight enough to read the set

var cursor := 0
var t := 0.0
var sfx: Sfx
var banner := ""
var ids: Array = []
var play_mode := "versus"
var _previews: Dictionary = {}     # id -> SubViewport
var _preview_stages: Dictionary = {}

func setup(sound: Sfx, start_id: String = "", mode: String = "versus") -> void:
	sfx = sound
	play_mode = mode
	ids = StageCat.ids()
	var want := start_id if start_id != "" else StageCat.DEFAULT_ID
	cursor = 0
	for i in range(ids.size()):
		if String(ids[i]) == want:
			cursor = i
			break
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	banner = "CHOOSE YOUR STAGE"
	for sid in ids:
		_make_preview(String(sid))

func _make_preview(sid: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(PREVIEW_W, PREVIEW_H)
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.handle_input_locally = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS
	e.glow_enabled = true
	e.glow_intensity = 0.5
	e.glow_strength = 0.8
	e.glow_bloom = 0.03
	e.glow_hdr_threshold = 0.95
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	Gfx.tune_environment(e)
	env.environment = e
	vp.add_child(env)
	var st = StageScript.new()
	st.stage_id = sid
	vp.add_child(st)
	var cam := Camera2D.new()
	var zoom := float(PREVIEW_W) / PREVIEW_WORLD_W
	cam.position = StageScript.REST
	cam.zoom = Vector2(zoom, zoom)
	vp.add_child(cam)
	cam.make_current()
	st.update_camera(cam.position, zoom)
	_previews[sid] = vp
	_preview_stages[sid] = st

func handle_menu(act: String, _player: int) -> void:
	var cols := 4 if ids.size() > 4 else maxi(ids.size(), 1)
	if act == "left":
		cursor = posmod(cursor - 1, ids.size())
		_blip()
	elif act == "right":
		cursor = posmod(cursor + 1, ids.size())
		_blip()
	elif act == "up":
		cursor = posmod(cursor - cols, ids.size())
		_blip()
	elif act == "down":
		cursor = posmod(cursor + cols, ids.size())
		_blip()
	elif act == "confirm" or act == "start":
		_confirm()
	elif act == "back":
		cancelled.emit()
	queue_redraw()

func _confirm() -> void:
	if sfx:
		sfx.play("confirm")
	picked.emit(String(ids[cursor]))

func _blip() -> void:
	if sfx:
		sfx.play("blip", -8.0)

func _process(delta: float) -> void:
	t += delta
	var zoom := float(PREVIEW_W) / PREVIEW_WORLD_W
	for sid in _preview_stages:
		var st = _preview_stages[sid]
		if st != null:
			st.update_camera(StageScript.REST, zoom)
	queue_redraw()

func _draw() -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.03, 0.06, 0.92))
	var title := banner
	UiKit.text(self, F, Vector2(W * 0.5, 92), title, 48, UiKit.GOLD, 1, 6)
	UiKit.text(self, B, Vector2(W * 0.5, 138), "ARROWS  move     ENTER  fight here     B  back", 20, Color(1, 1, 1, 0.42), 1, 3)
	var n := ids.size()
	var cols := 4 if n > 4 else maxi(n, 1)
	var card_w := 400.0 if n <= 4 else 420.0
	var card_h := 520.0 if n <= 4 else 390.0
	var gap := 28.0
	var total_w := float(mini(n, cols)) * card_w + float(mini(n, cols) - 1) * gap
	var x0 := W * 0.5 - total_w * 0.5
	var y0 := 190.0 if n > 4 else 250.0
	for i in range(n):
		var sid := String(ids[i])
		var def: Dictionary = StageCat.get_def(sid)
		var hot := i == cursor
		var col := i % cols
		var row := i / cols
		var r := Rect2(x0 + float(col) * (card_w + gap), y0 + float(row) * (card_h + 22.0), card_w, card_h)
		if hot:
			UiKit.hline_glow(self, r.position.x, r.end.x, r.position.y - 6.0, UiKit.GOLD, 2.5)
		UiKit.glass(self, UiKit.cut_plate(r, 14.0), Color(0.06, 0.07, 0.12) if hot else Color(0.03, 0.04, 0.08),
			0.96 if hot else 0.78, UiKit.GOLD if hot else Color(1, 1, 1, 0.15), 3.0 if hot else 1.4)
		var prev_h := 210.0 if n > 4 else 300.0
		var prev := Rect2(r.position.x + 12.0, r.position.y + 12.0, r.size.x - 24.0, prev_h)
		draw_rect(prev, Color(0.05, 0.06, 0.1))
		_paint_preview(prev, sid, hot)
		UiKit.text(self, F, r.get_center() + Vector2(0, 118 if n > 4 else 148), String(def.get("name", sid)), 26 if hot else 22, Color(1, 1, 1) if hot else Color(1, 1, 1, 0.7), 1, 5)
		UiKit.text(self, B, r.get_center() + Vector2(0, 150 if n > 4 else 188), String(def.get("tag", "")), 16, Color(1, 1, 1, 0.45), 1, 3)

func _paint_preview(rect: Rect2, sid: String, hot: bool) -> void:
	var vp: SubViewport = _previews.get(sid)
	if vp == null:
		return
	var tex := vp.get_texture()
	if tex == null:
		return
	# the preview viewport is 4:3 and the card is wider; crop to fit
	var tw := float(PREVIEW_W)
	var th := float(PREVIEW_H)
	var sc := maxf(rect.size.x / tw, rect.size.y / th)
	var dw := tw * sc
	var dh := th * sc
	var src := Rect2((dw - rect.size.x) * 0.5 / sc, (dh - rect.size.y) * 0.5 / sc, rect.size.x / sc, rect.size.y / sc)
	draw_texture_rect_region(tex, rect, src, Color(1, 1, 1) if hot else Color(0.72, 0.74, 0.8))
	draw_rect(rect, Color(0, 0, 0, 0.25), false, 2.0)
