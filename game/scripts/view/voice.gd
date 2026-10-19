class_name Voice
extends Node
## Mostly punch grunts. Spoken lines are rare and rotated. Silent Verse lights are airbox whooshes.

const Mix := preload("res://scripts/view/audio_mix.gd")

const HIT_CD := 16
const CALL_CD := 48
const GRUNT_CD := 8
const SPEAK_CHANCE := 0.16
const LIGHT_GRUNT := 0.62
const HEAVY_GRUNT := 0.88
const HIT_YELL := 0.28
const HEAVY_YELL := 0.55

var bank := {}
var streams := {}
var pool: Array = []
var rng := RandomNumberGenerator.new()
var hit_cd := [0, 0]
var call_cd := [0, 0]
var grunt_cd := [0, 0]
var last_key := {}
var sfx: Sfx
var _sim: MatchSim = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	Mix.ensure()
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		pool.append(p)
	_load_bank()

func tick() -> void:
	for i in range(2):
		if hit_cd[i] > 0:
			hit_cd[i] -= 1
		if call_cd[i] > 0:
			call_cd[i] -= 1
		if grunt_cd[i] > 0:
			grunt_cd[i] -= 1

func on_event(sim: MatchSim, e: Dictionary) -> void:
	_sim = sim
	var t := String(e.get("type", ""))
	match t:
		"hit":
			_on_hit(sim, e)
		"ko_hit":
			_play_pick(int(e.get("idx", 0)), ["ko0", "ko_grunt", "heavy0"], 0.5, 0.92)
		"ko":
			if bool(e.get("time_out", false)):
				_play_pick(1 - int(e.get("winner", 0)), ["ko0", "ko_grunt"], 0.4, 0.90)
		"vo_attack":
			_on_throw(sim, e)
		"super", "style":
			_on_spoken(sim, e, true)
		"chase", "exchange", "surge":
			_on_spoken(sim, e, false)
		"reflect":
			_play_pick(int(e.get("idx", 0)), ["effort0", "hit0"], -4.0, 1.05)
		"vo_intro":
			if String(e.get("sound", "")) != "":
				return
			_play_idx(int(e.get("idx", 0)), "taunt0", -1.0, 1.0)

func _on_throw(sim: MatchSim, e: Dictionary) -> void:
	_sim = sim
	var idx := int(e.get("idx", 0))
	var fid := _id_of(idx)
	var tier := String(e.get("tier", "normal"))
	var slot := String(e.get("slot", "")).to_lower()
	var nm := String(e.get("name", "")).to_lower()
	var kind := String(e.get("kind", ""))
	var quick := _is_quick(tier, slot, nm, kind)
	if fid == "silent_verse" and quick:
		_airbox(quick)
		return
	if grunt_cd[idx] > 0:
		if fid == "silent_verse":
			_airbox(quick)
		return
	if tier == "super" or tier == "finisher":
		_on_spoken(sim, e, true)
		return
	var chance := HEAVY_GRUNT if (tier != "normal" or _is_heavy(slot, nm)) else LIGHT_GRUNT
	if rng.randf() > chance:
		if fid == "silent_verse" and quick:
			_airbox(true)
		return
	if fid == "silent_verse" and not _is_heavy(slot, nm) and tier == "normal":
		_airbox(true)
		grunt_cd[idx] = GRUNT_CD
		return
	var keys: Array = ["effort0", "hit0", "hit1"] if quick else ["effort0", "heavy0", "hit1", "hit0"]
	var pit := 1.06 if quick else 0.94
	_play_pick(idx, keys, -3.0 if quick else -1.5, pit)
	grunt_cd[idx] = GRUNT_CD if quick else GRUNT_CD + 4

func _on_spoken(sim: MatchSim, e: Dictionary, force: bool) -> void:
	_sim = sim
	var idx := int(e.get("idx", 0))
	var fid := _id_of(idx)
	if fid == "silent_verse" and not force:
		_airbox(false)
		return
	if call_cd[idx] > 0 and not force:
		_play_pick(idx, ["effort0", "heavy0"], -3.0, 1.0)
		return
	if not force and rng.randf() > SPEAK_CHANCE:
		_play_pick(idx, ["effort0", "heavy0", "hit1"], -2.5, 1.0)
		return
	_play_pick(idx, ["call0", "call1", "taunt0"], -1.2, 1.0)
	call_cd[idx] = CALL_CD

func _on_hit(sim: MatchSim, e: Dictionary) -> void:
	_sim = sim
	var victim := int(e.get("idx", 0))
	var feel := String(e.get("feel", "light"))
	var big := bool(e.get("big", false))
	var heavy := big or feel in ["heavy", "special", "super", "finisher", "kick"]
	if hit_cd[victim] > 0:
		return
	var chance := HEAVY_YELL if heavy else HIT_YELL
	if rng.randf() > chance:
		return
	var keys: Array = ["heavy0", "hit1", "ko_grunt"] if heavy else ["hit0", "hit1", "effort0"]
	_play_pick(victim, keys, -1.0 if heavy else -3.0, 0.90 if heavy else 1.02)
	hit_cd[victim] = HIT_CD if heavy else HIT_CD + 8

func _is_quick(tier: String, slot: String, nm: String, kind: String) -> bool:
	if tier != "normal" and kind != "":
		return false
	if slot in ["5l", "5l2", "5l3", "2l", "jl", "j.l", "5m", "2m"]:
		return true
	if nm.find("jab") >= 0 or nm.find("quick") >= 0 or nm.find("light") >= 0:
		return true
	return slot.ends_with("l") and slot.length() <= 3

func _is_heavy(slot: String, nm: String) -> bool:
	if slot in ["5h", "2h", "jh", "5k", "2k"] or slot.find("heavy") >= 0:
		return true
	return nm.find("heavy") >= 0 or nm.find("kick") >= 0 or nm.find("slam") >= 0

func _airbox(quick: bool) -> void:
	if sfx == null:
		return
	var pit := rng.randf_range(1.12, 1.38) if quick else rng.randf_range(0.92, 1.08)
	sfx.play("airbox", -6.0 if quick else -4.0, pit)

func _id_of(idx: int) -> String:
	if _sim == null or idx < 0 or idx >= _sim.fighters.size():
		return ""
	return String(_sim.fighters[idx].def.id)

func _play_pick(idx: int, keys: Array, vol: float, pitch: float) -> void:
	var fid := _id_of(idx)
	if fid == "":
		return
	var opts: Array = []
	for k in keys:
		opts.append(String(k))
	var prev := String(last_key.get(fid, ""))
	if opts.size() > 1 and opts.has(prev):
		opts.erase(prev)
	var key: String = String(opts[rng.randi() % opts.size()])
	last_key[fid] = key
	_play_fid(fid, key, vol, pitch)

func _play_idx(idx: int, key: String, vol: float, pitch: float) -> void:
	_play_fid(_id_of(idx), key, vol, pitch)

func _play_fid(fid: String, key: String, vol: float, pitch: float) -> void:
	if fid == "":
		return
	var st: AudioStream = _stream(fid, key)
	if st == null and key == "ko0":
		st = _stream(fid, "ko_grunt")
	if st == null:
		st = _stream(fid, "_fallback_" + key)
	if st == null:
		return
	for p in pool:
		if not p.playing:
			p.stream = st
			p.volume_db = Mix.voice_db(vol)
			p.pitch_scale = pitch * rng.randf_range(0.94, 1.08)
			p.play()
			return
	var p0: AudioStreamPlayer = pool[0]
	p0.stream = st
	p0.volume_db = Mix.voice_db(vol)
	p0.pitch_scale = pitch
	p0.play()

func _stream(fid: String, key: String) -> AudioStream:
	var cache_key := fid + "/" + key
	if streams.has(cache_key):
		return streams[cache_key]
	var st: AudioStream = null
	if not key.begins_with("_fallback_"):
		var path := "res://assets/voice/%s/%s.wav" % [fid, key]
		if ResourceLoader.exists(path):
			st = load(path)
		if st == null:
			st = _load_pcm_wav(path)
	if st == null:
		st = _fallback_grunt(key)
	streams[cache_key] = st
	return st

func _load_bank() -> void:
	var f := FileAccess.open("res://data/voice_bank.json", FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		bank = parsed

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

func _fallback_grunt(key: String) -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.18
	var f0 := 150.0
	var f1 := 100.0
	if key.contains("ko"):
		dur = 0.50
		f0 = 110.0
		f1 = 48.0
	elif key.contains("heavy"):
		dur = 0.28
		f0 = 120.0
		f1 = 70.0
	elif key.contains("call") or key.contains("taunt"):
		dur = 0.26
		f0 = 180.0
		f1 = 140.0
	var n := int(dur * rate)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var ph := 0.0
	var ph2 := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = key.hash()
	for i in range(n):
		var u := float(i) / float(n)
		var f := lerpf(f0, f1, u)
		ph += TAU * f / rate
		ph2 += TAU * (f * 2.05) / rate
		var env := sin(PI * u) * (1.0 if u < 0.7 else pow(1.0 - (u - 0.7) / 0.3, 1.6))
		var nz := r.randf_range(-1.0, 1.0) * 0.22
		var s := (sin(ph) * 0.72 + sin(ph2) * 0.22 + nz) * env
		var v := clampi(int(s * 28000.0), -32768, 32767)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	return w
