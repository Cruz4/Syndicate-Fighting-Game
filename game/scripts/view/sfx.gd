class_name Sfx
extends Node
## Procedurally synthesised SFX plus Commodious Beats tracks for menu / select / fight.
const Mix := preload("res://scripts/view/audio_mix.gd")

const RATE := 22050
const MENU_TRACK := "res://assets/music/silk_trigger.ogg"
const SELECT_TRACK := "res://assets/music/riot_pulse.ogg"
const BATTLE_TRACKS := [
	"res://assets/music/dark_fog.ogg",
	"res://assets/music/cross_fade.ogg",
	"res://assets/music/iron_mic.ogg",
	"res://assets/music/dubai.ogg",
	"res://assets/music/money_echo.ogg",
	"res://assets/music/control.ogg",
	"res://assets/music/code_red.ogg",
	"res://assets/music/fully.ogg",
	"res://assets/music/spark_plug.ogg",
	"res://assets/music/right_place.ogg",
	"res://assets/music/right_place_static.ogg",
	"res://assets/music/immortal_death.ogg",
]

var streams := {}
var file_streams := {}
var pool: Array = []
var music_player: AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var music_kind := ""
var battle_i := -1
## 0..1, smoothed off the music bus. Stages read these so lights hit with the track.
var music_low := 0.0
var music_mid := 0.0
var music_high := 0.0
var music_beat := 0.0
var _music_peak := 0.12
var _music_avg := 0.25
var _beat_cd := 0.0
var _spec_bus := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Mix.ensure()
	rng.seed = 99
	for i in range(14):
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		pool.append(p)
	_build()
	music_player = AudioStreamPlayer.new()
	music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	music_player.volume_db = Mix.music_db(-7.0)
	music_player.finished.connect(_on_music_finished)
	add_child(music_player)
	_arm_music_bus()
	add_to_group("music_tap")

func _process(delta: float) -> void:
	_tap_music(delta)

func _arm_music_bus() -> void:
	var idx := AudioServer.get_bus_index("Music")
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")
	var has := false
	for i in range(AudioServer.get_bus_effect_count(idx)):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectSpectrumAnalyzer:
			has = true
			break
	if not has:
		var spec := AudioEffectSpectrumAnalyzer.new()
		spec.buffer_length = 0.12
		spec.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_512
		AudioServer.add_bus_effect(idx, spec)
	_spec_bus = idx
	if music_player != null:
		music_player.bus = "Music"

func _spectrum() -> AudioEffectSpectrumAnalyzerInstance:
	if _spec_bus < 0:
		return null
	for i in range(AudioServer.get_bus_effect_count(_spec_bus)):
		var inst: Object = AudioServer.get_bus_effect_instance(_spec_bus, i)
		if inst is AudioEffectSpectrumAnalyzerInstance:
			return inst
	return null

func _band_energy(inst: AudioEffectSpectrumAnalyzerInstance, lo: float, hi: float) -> float:
	var v := inst.get_magnitude_for_frequency_range(lo, hi, AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_MAX)
	var m := maxf((v.x + v.y) * 0.5, 0.0000001)
	return clampf((linear_to_db(m) + 48.0) / 34.0, 0.0, 1.0)

func _follow(cur: float, target: float, delta: float) -> float:
	var rate := 24.0 if target > cur else 5.5
	return lerpf(cur, target, 1.0 - exp(-rate * delta))

func _tap_music(delta: float) -> void:
	var raw_l := 0.0
	var raw_m := 0.0
	var raw_h := 0.0
	var inst := _spectrum()
	if inst != null and music_player != null and music_player.playing:
		raw_l = _band_energy(inst, 40.0, 140.0)
		raw_m = _band_energy(inst, 180.0, 1400.0)
		raw_h = _band_energy(inst, 1800.0, 7000.0)
	var raw := maxf(raw_l, maxf(raw_m, raw_h))
	_music_peak = maxf(raw, maxf(0.05, _music_peak * exp(-delta * 0.35)))
	var n := 1.0 / _music_peak
	music_low = _follow(music_low, clampf(raw_l * n, 0.0, 1.0), delta)
	music_mid = _follow(music_mid, clampf(raw_m * n, 0.0, 1.0), delta)
	music_high = _follow(music_high, clampf(raw_h * n, 0.0, 1.0), delta)
	var nb := clampf(raw_l * n, 0.0, 1.0)
	_music_avg = lerpf(_music_avg, nb, 1.0 - exp(-2.2 * delta))
	_beat_cd = maxf(0.0, _beat_cd - delta)
	if nb > _music_avg + 0.14 and nb > 0.42 and _beat_cd <= 0.0:
		music_beat = 1.0
		_beat_cd = 0.2
	else:
		music_beat = maxf(0.0, music_beat - delta * 3.6)

func apply_music_mix() -> void:
	if music_player:
		music_player.volume_db = Mix.music_db(-7.0)

func play(n: String, vol: float = 0.0, pitch: float = 1.0) -> void:
	if not streams.has(n):
		return
	for p in pool:
		if not p.playing:
			p.stream = streams[n]
			p.volume_db = Mix.fx_db(vol)
			p.pitch_scale = pitch * rng.randf_range(0.96, 1.04)
			p.play()
			return
	var p0: AudioStreamPlayer = pool[0]
	p0.stream = streams[n]
	p0.volume_db = Mix.fx_db(vol)
	p0.pitch_scale = pitch
	p0.play()

func play_file(path: String, vol: float = 0.0, pitch: float = 1.0) -> void:
	if path == "":
		return
	var st: AudioStream = _file_stream(path)
	if st == null:
		return
	for p in pool:
		if not p.playing:
			p.stream = st
			p.volume_db = Mix.fx_db(vol)
			p.pitch_scale = pitch
			p.play()
			return
	var p1: AudioStreamPlayer = pool[0]
	p1.stream = st
	p1.volume_db = Mix.fx_db(vol)
	p1.pitch_scale = pitch
	p1.play()

func play_music(kind: String = "battle", force: bool = false) -> void:
	if not force and kind == music_kind and music_player != null and music_player.playing:
		return
	music_kind = kind
	var path := MENU_TRACK
	match kind:
		"menu":
			path = MENU_TRACK
		"select":
			path = SELECT_TRACK
		_:
			if BATTLE_TRACKS.is_empty():
				return
			battle_i = _next_battle_i()
			path = String(BATTLE_TRACKS[battle_i])
	_play_path(path)


func _next_battle_i() -> int:
	var n := BATTLE_TRACKS.size()
	if n <= 1:
		return 0
	if battle_i < 0:
		return rng.randi_range(0, n - 1)
	var nxt := rng.randi_range(0, n - 2)
	if nxt >= battle_i:
		nxt += 1
	return nxt

func _play_path(path: String) -> void:
	if music_player == null:
		return
	var st: AudioStream = load(path)
	if st == null and streams.has("music"):
		st = streams["music"]
	if st == null:
		return
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = kind_loops()
	music_player.stream = st
	music_player.volume_db = Mix.music_db(-7.0)
	music_player.play()

func kind_loops() -> bool:
	return music_kind != "battle"

func _on_music_finished() -> void:
	if music_kind == "battle" and BATTLE_TRACKS.size() > 0:
		battle_i = (battle_i + 1) % BATTLE_TRACKS.size()
		_play_path(String(BATTLE_TRACKS[battle_i]))
	elif music_player != null:
		music_player.play()

func stop_music() -> void:
	music_kind = ""
	if music_player != null:
		music_player.stop()

# ---------------------------------------------------------------------------------------------
func _wav(data: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in range(data.size()):
		var v := clampi(int(data[i] * 32000.0), -32768, 32767)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = data.size()
	return w

func _noise(n: int, seed_value: int = 1) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var a := PackedFloat32Array()
	a.resize(n)
	for i in range(n):
		a[i] = r.randf_range(-1.0, 1.0)
	return a

func _lowpass(a: PackedFloat32Array, k: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(a.size())
	var y := 0.0
	for i in range(a.size()):
		y += (a[i] - y) * k
		o[i] = y
	return o

func _highpass(a: PackedFloat32Array, k: float) -> PackedFloat32Array:
	var lp := _lowpass(a, k)
	var o := PackedFloat32Array()
	o.resize(a.size())
	for i in range(a.size()):
		o[i] = a[i] - lp[i]
	return o

func _env(i: int, n: int, power: float) -> float:
	return pow(1.0 - float(i) / float(n), power)

func _mix(dst: PackedFloat32Array, src: PackedFloat32Array, gain: float, offset: int = 0) -> void:
	for i in range(src.size()):
		var j := i + offset
		if j >= dst.size():
			break
		dst[j] += src[i] * gain

func _sine_drop(dur: float, f0: float, f1: float, decay_pow: float = 2.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	var ph := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var f := lerpf(f0, f1, t)
		ph += TAU * f / RATE
		a[i] = sin(ph) * _env(i, n, decay_pow)
	return a

func _blank(dur: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(dur * RATE))
	return a

func _build() -> void:
	# light: short high slap
	var n := int(0.09 * RATE)
	var a := _blank(0.09)
	var nz := _highpass(_noise(n, 3), 0.45)
	for i in range(n):
		nz[i] *= _env(i, n, 4.5)
	_mix(a, nz, 0.85)
	_mix(a, _sine_drop(0.05, 2100.0, 900.0, 3.4), 0.55)
	streams["hit_light"] = _wav(a)

	# medium: mid thud
	n = int(0.16 * RATE)
	a = _blank(0.16)
	nz = _lowpass(_noise(n, 7), 0.38)
	for i in range(n):
		nz[i] *= _env(i, n, 2.8)
	_mix(a, nz, 0.9)
	_mix(a, _sine_drop(0.12, 420.0, 140.0, 2.2), 0.8)
	streams["hit_medium"] = _wav(a)

	# kick: low leather thump
	n = int(0.22 * RATE)
	a = _blank(0.22)
	nz = _lowpass(_noise(n, 9), 0.18)
	for i in range(n):
		nz[i] *= _env(i, n, 2.0)
	_mix(a, nz, 1.05)
	_mix(a, _sine_drop(0.2, 95.0, 36.0, 1.5), 1.15)
	streams["hit_kick"] = _wav(a)

	# special: whoosh into impact
	n = int(0.28 * RATE)
	a = _blank(0.28)
	_mix(a, _sine_drop(0.14, 1400.0, 280.0, 1.3), 0.45)
	nz = _highpass(_noise(n, 17), 0.18)
	for i in range(n):
		nz[i] *= _env(i, n, 1.6)
	_mix(a, nz, 0.75)
	_mix(a, _sine_drop(0.16, 260.0, 70.0, 1.8), 0.7, int(0.08 * RATE))
	streams["hit_special"] = _wav(a)

	# super
	n = int(0.48 * RATE)
	a = _blank(0.48)
	_mix(a, _sine_drop(0.46, 110.0, 28.0, 1.5), 1.15)
	nz = _lowpass(_noise(n, 13), 0.22)
	for i in range(n):
		nz[i] *= _env(i, n, 1.7)
	_mix(a, nz, 0.95)
	_mix(a, _sine_drop(0.2, 1760.0, 880.0, 2.0), 0.35)
	streams["hit_super"] = _wav(a)

	# heavy: deep boom + crack
	n = int(0.38 * RATE)
	a = _blank(0.38)
	nz = _lowpass(_noise(n, 5), 0.22)
	for i in range(n):
		nz[i] *= _env(i, n, 1.8)
	_mix(a, nz, 1.05)
	_mix(a, _sine_drop(0.34, 78.0, 22.0, 1.35), 1.25)
	var crack := _highpass(_noise(int(0.04 * RATE), 8), 0.35)
	for i in range(crack.size()):
		crack[i] *= _env(i, crack.size(), 2.2)
	_mix(a, crack, 1.1)
	streams["hit_heavy"] = _wav(a)

	# block (metallic clang)
	n = int(0.28 * RATE)
	a = _blank(0.28)
	for fq in [830.0, 1260.0, 1910.0, 2740.0]:
		var s := _sine_drop(0.28, fq, fq * 0.985, 3.0)
		_mix(a, s, 0.28)
	var clk := _highpass(_noise(int(0.03 * RATE), 11), 0.3)
	_mix(a, clk, 0.8)
	streams["block"] = _wav(a)
	streams["block_light"] = _wav(a)
	n = int(0.34 * RATE)
	a = _blank(0.34)
	for fq in [620.0, 980.0, 1480.0, 2100.0]:
		_mix(a, _sine_drop(0.34, fq, fq * 0.97, 2.4), 0.32)
	_mix(a, _highpass(_noise(int(0.05 * RATE), 13), 0.25), 0.85)
	streams["block_heavy"] = _wav(a)

	# airbox: tight glove / jab cut — Silent Verse lights, and a dry punch swish
	n = int(0.09 * RATE)
	a = _blank(0.09)
	nz = _highpass(_noise(n, 29), 0.55)
	for i in range(n):
		nz[i] *= _env(i, n, 5.2)
	_mix(a, nz, 1.05)
	_mix(a, _sine_drop(0.05, 1680.0, 620.0, 3.8), 0.42)
	_mix(a, _sine_drop(0.035, 420.0, 180.0, 2.6), 0.22)
	streams["airbox"] = _wav(a)

	# whoosh
	n = int(0.3 * RATE)
	a = _blank(0.3)
	nz = _noise(n, 21)
	var sweep := PackedFloat32Array()
	sweep.resize(n)
	var y := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var k := lerpf(0.05, 0.5, sin(t * PI))
		y += (nz[i] - y) * k
		sweep[i] = y * sin(t * PI)
	_mix(a, sweep, 1.8)
	streams["whoosh"] = _wav(a)

	# land thud
	a = _sine_drop(0.14, 90.0, 45.0, 2.5)
	streams["land"] = _wav(a)

	# knockdown slam
	a = _blank(0.5)
	_mix(a, _sine_drop(0.5, 80.0, 30.0, 1.8), 1.1)
	nz = _lowpass(_noise(int(0.2 * RATE), 31), 0.3)
	for i in range(nz.size()):
		nz[i] *= _env(i, nz.size(), 2.0)
	_mix(a, nz, 0.9)
	streams["slam"] = _wav(a)

	# KO boom
	a = _blank(1.4)
	_mix(a, _sine_drop(1.4, 70.0, 22.0, 1.4), 1.2)
	nz = _lowpass(_noise(int(1.0 * RATE), 41), 0.18)
	for i in range(nz.size()):
		nz[i] *= _env(i, nz.size(), 1.5)
	_mix(a, nz, 1.0)
	_mix(a, _sine_drop(0.9, 1200.0, 1190.0, 3.0), 0.12, int(0.05 * RATE))
	streams["ko"] = _wav(a)

	# super charge: rising sweep + shimmer
	a = _blank(0.7)
	var ph := 0.0
	var ph2 := 0.0
	for i in range(a.size()):
		var t := float(i) / float(a.size())
		ph += TAU * lerpf(180.0, 1500.0, t * t) / RATE
		ph2 += TAU * lerpf(360.0, 3000.0, t * t) / RATE
		a[i] = (sin(ph) * 0.5 + sin(ph2) * 0.25) * (0.3 + 0.7 * t) * (1.0 - pow(t, 8.0) * 0.6)
	streams["super"] = _wav(a)

	# parry ping
	a = _blank(0.5)
	for fq in [1760.0, 2640.0, 3520.0]:
		_mix(a, _sine_drop(0.5, fq, fq, 2.4), 0.3)
	streams["parry"] = _wav(a)

	# teleport zap
	a = _blank(0.28)
	_mix(a, _sine_drop(0.28, 2400.0, 300.0, 1.5), 0.6)
	nz = _highpass(_noise(int(0.28 * RATE), 51), 0.2)
	for i in range(nz.size()):
		nz[i] *= _env(i, nz.size(), 2.0)
	_mix(a, nz, 0.5)
	streams["teleport"] = _wav(a)

	# projectile launch
	a = _blank(0.35)
	_mix(a, _sine_drop(0.35, 300.0, 700.0, 2.0), 0.5)
	nz = _lowpass(_noise(int(0.35 * RATE), 61), 0.25)
	for i in range(nz.size()):
		nz[i] *= _env(i, nz.size(), 1.5)
	_mix(a, nz, 0.8)
	streams["proj"] = _wav(a)

	# power-up charge hum (short, retriggered while charging)
	a = _blank(0.32)
	var phc := 0.0
	for i in range(a.size()):
		var tt := float(i) / float(a.size())
		phc += TAU * (140.0 + 220.0 * tt + 8.0 * sin(float(i) * 0.02)) / RATE
		a[i] = (sin(phc) * 0.5 + sin(phc * 2.0) * 0.25 + sin(phc * 3.01) * 0.12) * sin(PI * tt) * 0.8
	streams["charge"] = _wav(a)

	# bar filled chime
	a = _blank(0.7)
	for k in range(3):
		_mix(a, _sine_drop(0.5, 880.0 * pow(1.5, k), 880.0 * pow(1.5, k), 2.2), 0.35, int(k * 0.07 * RATE))
	_mix(a, _sine_drop(0.5, 300.0, 1800.0, 1.2), 0.25)
	streams["charge_bar"] = _wav(a)

	# denied (no meter)
	a = _blank(0.2)
	_mix(a, _sine_drop(0.2, 150.0, 110.0, 1.2), 0.7)
	_mix(a, _sine_drop(0.2, 158.0, 115.0, 1.2), 0.5)
	streams["denied"] = _wav(a)

	# signature (Y) move
	a = _blank(0.55)
	_mix(a, _sine_drop(0.5, 200.0, 2000.0, 1.0), 0.35)
	nz = _highpass(_noise(int(0.5 * RATE), 77), 0.2)
	for i in range(nz.size()):
		nz[i] *= sin(PI * float(i) / float(nz.size())) * 0.8
	_mix(a, nz, 0.5)
	_mix(a, _sine_drop(0.4, 1320.0, 1320.0, 2.5), 0.3, int(0.12 * RATE))
	streams["style"] = _wav(a)

	# chain link tick
	a = _blank(0.1)
	_mix(a, _sine_drop(0.1, 700.0, 1400.0, 2.0), 0.5)
	streams["chain"] = _wav(a)

	# ui
	streams["blip"] = _wav(_sine_drop(0.06, 880.0, 880.0, 1.5))
	streams["confirm"] = _wav(_mix_notes([660.0, 990.0], 0.08))
	streams["round"] = _wav(_mix_notes([392.0, 523.0], 0.18))
	streams["fight"] = _wav(_mix_notes([523.0, 659.0, 784.0], 0.1))

func _mix_notes(freqs: Array, each: float) -> PackedFloat32Array:
	var a := _blank(each * freqs.size() + 0.25)
	var off := 0
	for fq in freqs:
		_mix(a, _sine_drop(each + 0.2, fq, fq, 2.0), 0.6, off)
		off += int(each * RATE)
	return a

func _make_music() -> PackedFloat32Array:
	var bpm := 92.0
	var beat := 60.0 / bpm
	var bars := 4
	var total := int(beat * 4.0 * bars * RATE)
	var a := PackedFloat32Array()
	a.resize(total)
	var kick := _sine_drop(0.28, 130.0, 42.0, 2.0)
	var snare := _highpass(_noise(int(0.2 * RATE), 71), 0.15)
	for i in range(snare.size()):
		snare[i] *= _env(i, snare.size(), 2.5)
	var tone := _sine_drop(0.14, 220.0, 170.0, 2.0)
	_mix(snare, tone, 0.5)
	var hat := _highpass(_noise(int(0.05 * RATE), 73), 0.4)
	for i in range(hat.size()):
		hat[i] *= _env(i, hat.size(), 3.0)
	# kick pattern (16th steps)
	var kick_steps := [0, 6, 8, 11, 16, 22, 24, 27, 32, 38, 40, 43, 48, 54, 56, 59, 60]
	var snare_steps := [4, 12, 20, 28, 36, 44, 52, 60]
	var step_len := beat / 4.0
	for s in kick_steps:
		_mix(a, kick, 0.9, int(s * step_len * RATE))
	for s in snare_steps:
		_mix(a, snare, 0.55, int(s * step_len * RATE))
	for s in range(0, 64, 2):
		var g := 0.18 if s % 4 == 0 else 0.1
		_mix(a, hat, g, int(s * step_len * RATE))
	# bass line (one note per half bar)
	var notes := [55.0, 55.0, 65.4, 49.0, 55.0, 82.4, 73.4, 49.0]
	for i in range(notes.size()):
		var f := float(notes[i])
		var dur := beat * 2.0
		var n := int(dur * RATE)
		var ph := 0.0
		var b := PackedFloat32Array()
		b.resize(n)
		for k in range(n):
			ph += TAU * f / RATE
			var env := minf(float(k) / 600.0, 1.0) * pow(1.0 - float(k) / float(n), 0.8)
			b[k] = (sin(ph) + 0.35 * sin(2.0 * ph)) * env
		_mix(a, b, 0.5, int(i * dur * RATE))
	# minor chord stab on the "and" of 2 each bar
	var chord := [220.0, 261.6, 329.6]
	for bar in range(bars):
		var off := int((bar * 16 + 7) * step_len * RATE)
		for fq in chord:
			var s := _sine_drop(0.35, fq * (1.0 if bar % 2 == 0 else 0.89), fq * 0.99, 2.5)
			_mix(a, s, 0.1, off)
	# soft limiter
	for i in range(total):
		a[i] = tanh(a[i] * 0.9)
	return a

func _file_stream(path: String) -> AudioStream:
	if file_streams.has(path):
		return file_streams[path]
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = load(path)
	if st == null:
		st = _load_pcm_wav(path)
	file_streams[path] = st
	return st

func _load_pcm_wav(res_path: String) -> AudioStreamWAV:
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return null
	var raw := f.get_buffer(int(f.get_length()))
	if raw.size() < 44:
		return null
	if raw.decode_u32(0) != 0x46464952:
		return null
	var i := 12
	var mix_rate := 22050
	var ch := 1
	var bits := 16
	var data := PackedByteArray()
	while i + 8 <= raw.size():
		var cid := raw.slice(i, i + 4).get_string_from_ascii()
		var sz := raw.decode_u32(i + 4)
		i += 8
		if i + sz > raw.size():
			break
		if cid == "fmt " and sz >= 16:
			ch = raw.decode_u16(i + 2)
			mix_rate = raw.decode_u32(i + 4)
			bits = raw.decode_u16(i + 14)
		elif cid == "data":
			data = raw.slice(i, i + sz)
		i += sz + (sz & 1)
	if data.is_empty():
		return null
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_8_BITS if bits == 8 else AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = mix_rate
	w.stereo = ch > 1
	w.data = data
	return w
