extends Control
## Text and push-to-talk for an online match. Stays up on select, in the fight, and after it ends.

const W := 1920.0
const H := 1080.0
const RATE := 16000

var net: NetPlay
var lines: Array = []
var composing := false
var buf := ""
var talk := false
var them_talk := 0.0
var mic: AudioStreamPlayer
var cap: AudioEffectCapture
var speaker: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var queued: PackedVector2Array = PackedVector2Array()

func setup(link: NetPlay) -> void:
	net = link
	position = Vector2.ZERO
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 80
	if net != null:
		net.chat_rx.connect(_on_chat)
		net.voice_rx.connect(_on_voice)
	_arm_mic()
	_arm_speaker()

func _arm_mic() -> void:
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, "ChatMic")
	AudioServer.set_bus_mute(idx, true)
	cap = AudioEffectCapture.new()
	cap.buffer_length = 0.25
	AudioServer.add_bus_effect(idx, cap)
	mic = AudioStreamPlayer.new()
	mic.stream = AudioStreamMicrophone.new()
	mic.bus = "ChatMic"
	add_child(mic)

func _arm_speaker() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.3
	speaker = AudioStreamPlayer.new()
	speaker.stream = gen
	add_child(speaker)
	speaker.play()
	playback = speaker.get_stream_playback() as AudioStreamGeneratorPlayback

func _online() -> bool:
	return net != null and net.live

func _on_chat(text: String) -> void:
	_push("THEM", text)
	queue_redraw()

func _push(who: String, text: String) -> void:
	lines.append(who + "   " + text)
	if lines.size() > 6:
		lines.pop_front()

func _on_voice(b64: String) -> void:
	them_talk = 0.25
	var raw := Marshalls.base64_to_raw(b64)
	var i := 0
	while i + 1 < raw.size():
		var v := raw[i] | (raw[i + 1] << 8)
		if v >= 32768:
			v -= 65536
		queued.append(Vector2(float(v) / 32000.0, float(v) / 32000.0))
		i += 2
	queue_redraw()

func _input(ev: InputEvent) -> void:
	if not _online():
		composing = false
		talk = false
		return
	if ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_MISC1:
		talk = ev.pressed
		if talk and mic != null and not mic.playing:
			mic.play()
		get_viewport().set_input_as_handled()
		return
	if not ev is InputEventKey or ev.echo:
		return
	var key := ev as InputEventKey
	if composing:
		if not key.pressed:
			return
		if key.keycode == KEY_ESCAPE:
			composing = false
			buf = ""
		elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
			_send()
		elif key.keycode == KEY_BACKSPACE:
			buf = buf.substr(0, maxi(buf.length() - 1, 0))
		elif key.unicode >= 32 and key.unicode < 127 and buf.length() < 140:
			buf += char(key.unicode)
		get_viewport().set_input_as_handled()
		queue_redraw()
		return
	if not key.pressed:
		if key.keycode == KEY_V:
			talk = false
		return
	if key.keycode == KEY_T:
		composing = true
		buf = ""
		get_viewport().set_input_as_handled()
		queue_redraw()
	elif key.keycode == KEY_V:
		talk = true
		if mic != null and not mic.playing:
			mic.play()
		get_viewport().set_input_as_handled()

func _send() -> void:
	var text := buf.strip_edges()
	composing = false
	buf = ""
	if text == "" or net == null:
		return
	_push("YOU", text)
	net.send_say(text)
	queue_redraw()

func _process(delta: float) -> void:
	var on := _online()
	visible = on
	if not on:
		talk = false
		composing = false
		return
	them_talk = maxf(0.0, them_talk - delta)
	if talk and cap != null:
		_ship_mic()
	_play_queued()
	if talk or them_talk > 0.0:
		queue_redraw()

func _ship_mic() -> void:
	var have := cap.get_frames_available()
	if have < 64:
		return
	var frames := cap.get_buffer(mini(have, 2048))
	var step := maxi(int(AudioServer.get_mix_rate() / float(RATE)), 1)
	var pcm := PackedByteArray()
	var i := 0
	while i < frames.size():
		var s := clampf(frames[i].x, -1.0, 1.0)
		var v := int(s * 32000.0)
		if v < 0:
			v += 65536
		pcm.append(v & 255)
		pcm.append((v >> 8) & 255)
		i += step
	if pcm.size() < 4 or pcm.size() > 8000:
		return
	net.send_mic(Marshalls.raw_to_base64(pcm))

func _play_queued() -> void:
	if playback == null:
		return
	var room := playback.get_frames_available()
	var n := mini(room, queued.size())
	for i in n:
		playback.push_frame(queued[i])
	if n <= 0:
		return
	var rest := PackedVector2Array()
	for i in range(n, queued.size()):
		rest.append(queued[i])
	queued = rest

func _draw() -> void:
	if not _online():
		return
	var B := UiKit.body()
	var y := 860.0
	for i in range(lines.size()):
		UiKit.text(self, B, Vector2(36, y + float(i) * 22.0), String(lines[i]), 18, Color(1, 1, 1, 0.9), 0, 3)
	var foot := ""
	if composing:
		var caret := "▌" if int(Time.get_ticks_msec() / 400) % 2 == 0 else ""
		foot = ">  " + buf + caret
	elif talk:
		foot = "YOU  TALKING"
	elif them_talk > 0.0:
		foot = "THEM  TALKING"
	else:
		foot = "T  type     V or Share  hold to talk"
	UiKit.text(self, B, Vector2(36, 1004), foot, 16, Color(0.85, 0.9, 1.0, 0.75), 0, 2)
