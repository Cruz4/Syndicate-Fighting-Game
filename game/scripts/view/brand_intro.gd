class_name BrandIntro
extends Control
## Commodious Works logo, played from frames because the game build cannot decode the movie.
## No prompt is drawn on the logo. A button after a short beat skips it.

signal finished

const FRAME_DIR := "res://assets/brand/frames"
const AUDIO := "res://assets/brand/logo.ogg"
const FPS := 24.0
const W := 1920.0
const H := 1080.0

var clock := 0.0
var shown := -1
var count := 0
var done := false
var music_on := false
var gate := -1
var tex: ImageTexture
var voice: AudioStreamPlayer
var sfx: Sfx
var held_at_start := {}

func setup(sound: Sfx = null) -> void:
	sfx = sound
	# Parent is a plain Node, so anchors do not stretch this control. Size it to the view.
	position = Vector2.ZERO
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 40
	var dir := DirAccess.open(ProjectSettings.globalize_path(FRAME_DIR))
	if dir != null:
		dir.list_dir_begin()
		var name := dir.get_next()
		while name != "":
			if not dir.current_is_dir() and name.ends_with(".jpg"):
				count += 1
			name = dir.get_next()
	for d in Input.get_connected_joypads():
		for b in range(32):
			if Input.is_joy_button_pressed(d, b):
				held_at_start["%s:%s" % [d, b]] = true
	if count <= 0:
		_finish()
		return
	_play_audio()
	_show_frame(0)

func handle_menu(_act: String) -> void:
	if clock < 1.2:
		return
	_finish()

func _unhandled_input(ev: InputEvent) -> void:
	if clock < 1.2 or done:
		return
	var hit := false
	if ev is InputEventKey and ev.pressed and not ev.echo:
		hit = true
	elif ev is InputEventJoypadButton and ev.pressed:
		var key := "%s:%s" % [ev.device, ev.button_index]
		if held_at_start.has(key):
			return
		hit = true
	elif ev is InputEventMouseButton and ev.pressed:
		hit = true
	elif ev is InputEventScreenTouch and ev.pressed:
		hit = true
	if not hit:
		return
	_finish()
	get_viewport().set_input_as_handled()

func _play_audio() -> void:
	if not FileAccess.file_exists(AUDIO):
		return
	var bytes := FileAccess.get_file_as_bytes(AUDIO)
	if bytes.is_empty():
		return
	var stream := AudioStreamOggVorbis.load_from_buffer(bytes)
	if stream == null:
		return
	voice = AudioStreamPlayer.new()
	voice.stream = stream
	voice.volume_db = -2.0
	add_child(voice)
	voice.play()

func _show_frame(index: int) -> void:
	var n := clampi(index, 0, count - 1)
	if n == shown and tex != null:
		return
	shown = n
	var path := "%s/%04d.jpg" % [ProjectSettings.globalize_path(FRAME_DIR), n + 1]
	var img := Image.load_from_file(path)
	if img == null:
		return
	if tex == null:
		tex = ImageTexture.create_from_image(img)
	else:
		tex.set_image(img)
	queue_redraw()

func _process(delta: float) -> void:
	if done:
		return
	clock += delta
	var length := float(count) / FPS
	if clock >= length - 0.5:
		_cue_music()
	var frame := int(floor(clock * FPS))
	if frame >= count:
		_finish()
		return
	_show_frame(frame)

func _finish() -> void:
	var frame := Engine.get_process_frames()
	if done or frame == gate:
		return
	gate = frame
	done = true
	_cue_music()
	finished.emit()

func _cue_music() -> void:
	if music_on:
		return
	music_on = true
	if voice != null:
		voice.stop()
	if sfx != null:
		sfx.play_music("menu")

func _draw() -> void:
	var rect := Rect2(0, 0, W, H)
	draw_rect(rect, Color(0, 0, 0, 1))
	if tex == null:
		return
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	if tw < 1.0 or th < 1.0:
		return
	var fit := minf(W / tw, H / th)
	var dw := tw * fit
	var dh := th * fit
	var pos := (Vector2(W, H) - Vector2(dw, dh)) * 0.5
	draw_texture_rect(tex, Rect2(pos, Vector2(dw, dh)), false)
