class_name FighterDef
extends RefCounted
## Static per-fighter data loaded from data/fighters/<id>.json (written by tools/import_packs.py).
## Pure data: no node/scene access, so the sim can run headless.

const ClassKit := preload("res://scripts/sim/class_kit.gd")

static var _defs := {}
static var _tex_cache := {}
static var _tex_mtime := {}
static var _tex_checked_ms := {}
const TEX_RECHECK_MS := 1500

# Moves whose clip hits low (must be blocked crouching).
const LOW_MOVES := ["web_dash", "platter_slide", "slide_deck", "low_stance", "club_sweep", "grid_sweep",
	"cleaver_sweep", "low_spikes", "gold_pins", "anchor_kick", "shadow_step", "cache_dash", "gator_crawl", "low_caliber",
	"guitar_sweep", "cane_sweep", "low_engine", "tip_tap", "grind_slide", "bass_sweep",
	"ankle_cracker", "heel_sweep", "bass_slide", "sort_sweep", "drip_trip", "sole_check", "wick_whip", "ream_sweep"]
const AIR_ALWAYS := ["vamp_kick", "pin_dive", "mist_displace", "page_fault", "stage_dive", "bike_hop", "flip_trick",
	"party_hop", "paste_up_pounce"]
const LOCKED_HEIGHT := 320.0
const SLOT_CLIP := {
	"5L": "light_quick", "5L2": "light_b", "5L3": "light_c",
	"5K": "heavy_b", "5H": "heavy_normal", "5M": "elbow",
	"2L": "crouch_light", "2K": "low_sweep", "2H": "crouch_heavy", "2M": "uppercut",
	"jL": "air_l", "jM": "air_m", "jH": "air_h", "jK": "air_k",
}

var id := ""
var display := ""
var stats := {}
var clips := {}
var fx := {}
var normals := {}            # slot -> move dict
var specials := []           # move dicts (regular, super, finisher)
var blink_move = null
var parry_move = null
var air_parry_move = null
var throw_move = null
var idle_top := 316.0
var scale := 1.0             # sprite scale (sizes fighters to a common height)
var style_move = null        # Y-button signature chain
var push := 90.0
var max_hp := 1000
var dmg_mult := 1.0
var walk_speed := 400        # subpx per tick
var raw := {}
var _chase_fit: Dictionary = {}
var _chase_fit_ready := false

static func load_by_id(fid: String) -> FighterDef:
	if _defs.has(fid):
		return _defs[fid]
	var d := FighterDef.new()
	d._load(fid)
	_defs[fid] = d
	return d

func reload_from_disk() -> void:
	_theme = Color(0, 0, 0, 0)
	_load(id)

static func drop_textures(fid: String = "") -> void:
	if fid == "":
		_tex_cache.clear()
		_tex_mtime.clear()
		_tex_checked_ms.clear()
		return
	var needle := "/fighters/%s/" % fid
	var drop: Array = []
	for key in _tex_cache.keys():
		if needle in String(key):
			drop.append(key)
	for key in drop:
		_tex_cache.erase(key)
		_tex_mtime.erase(key)
		_tex_checked_ms.erase(key)

static func apply_studio_push(ids: Array = []) -> void:
	if ids.is_empty():
		drop_textures()
		for fid in _defs.keys():
			_defs[fid].reload_from_disk()
		return
	for raw_id in ids:
		var fid := String(raw_id)
		drop_textures(fid)
		if _defs.has(fid):
			_defs[fid].reload_from_disk()

static func roster_ids() -> Array:
	var f := FileAccess.open("res://data/roster.json", FileAccess.READ)
	if f == null:
		return []
	var arr = JSON.parse_string(f.get_as_text())
	var out := []
	for r in arr:
		if bool(r.get("hidden", false)):
			continue
		if r.has("selectable") and not bool(r["selectable"]):
			continue
		out.append(String(r["id"]))
	return out

static func studio_ids() -> Array:
	var f := FileAccess.open("res://data/roster.json", FileAccess.READ)
	if f == null:
		return []
	var arr = JSON.parse_string(f.get_as_text())
	var out := []
	for r in arr:
		out.append(String(r["id"]))
	return out

static func _forge_idle_frame_count(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var data = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		return 0
	var idle = data.get("clips", {}).get("idle", {})
	if idle is Dictionary:
		return int((idle.get("frames", []) as Array).size())
	return 0


static func forge_fighter_json_path(fid: String) -> String:
	var pub := "user://forge/fighters/%s/fighter.json" % fid
	var work := "user://forge/jobs/%s/fighter.json" % fid
	var work_n := _forge_idle_frame_count(work)
	var pub_n := _forge_idle_frame_count(pub)
	if work_n > 0 and pub_n <= 0:
		return work
	if pub_n > 0:
		return pub
	if FileAccess.file_exists(work):
		return work
	return pub


const FORGE_SHOW_PATH := "user://show_forged.cfg"
static var show_forged := false
static var _forge_show_loaded := false


static func load_forge_show() -> void:
	if _forge_show_loaded:
		return
	_forge_show_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(FORGE_SHOW_PATH) != OK:
		return
	show_forged = bool(cfg.get_value("show", "forged", false))


static func toggle_show_forged() -> bool:
	load_forge_show()
	show_forged = not show_forged
	var cfg := ConfigFile.new()
	cfg.set_value("show", "forged", show_forged)
	cfg.save(FORGE_SHOW_PATH)
	return show_forged


static func forge_is_playable(fid: String) -> bool:
	for path in ["user://forge/fighters/%s/fighter.json" % fid, "user://forge/jobs/%s/fighter.json" % fid]:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var data = JSON.parse_string(f.get_as_text())
		if data is Dictionary and bool(data.get("playable", false)) and _forge_idle_frame_count(path) > 0:
			return true
	return false


static func playable_ids(include_custom: bool = true) -> Array:
	var out := roster_ids()
	if not include_custom:
		return out
	var f := FileAccess.open("user://forge/fighters/index.json", FileAccess.READ)
	if f != null:
		var data = JSON.parse_string(f.get_as_text())
		if data is Dictionary:
			for fid in data.get("ids", []):
				var s := String(fid)
				if s != "" and not out.has(s) and forge_is_playable(s):
					out.append(s)
	var jobs := DirAccess.open("user://forge/jobs")
	if jobs != null:
		jobs.list_dir_begin()
		var name := jobs.get_next()
		while name != "":
			if not jobs.current_is_dir() or name.begins_with("."):
				name = jobs.get_next()
				continue
			var fid := String(name)
			if out.has(fid):
				name = jobs.get_next()
				continue
			var jf := FileAccess.open("user://forge/jobs/%s/job.json" % fid, FileAccess.READ)
			if jf != null:
				var jd = JSON.parse_string(jf.get_as_text())
				if jd is Dictionary and String(jd.get("state", "")) == "cancelled":
					name = jobs.get_next()
					continue
			if forge_is_playable(fid):
				out.append(fid)
			name = jobs.get_next()
		jobs.list_dir_end()
	return out

static var _class_map := {}

static func class_of(fid: String) -> String:
	if _class_map.is_empty():
		var f := FileAccess.open("res://data/play_class_map.json", FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_class_map = parsed
	return String(_class_map.get(fid, ""))

static func class_of_def(d: FighterDef) -> String:
	if d == null:
		return ""
	var named := String(d.raw.get("play_class", "")).strip_edges()
	if named != "":
		return named
	return class_of(d.id)

func _load(fid: String) -> void:
	var path := "res://data/fighters/%s.json" % fid
	if not FileAccess.file_exists(path):
		path = forge_fighter_json_path(fid)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("missing fighter data " + fid)
		return
	raw = JSON.parse_string(f.get_as_text())
	id = fid
	display = String(raw["name"])
	stats = raw.get("stats", {})
	idle_top = float(raw.get("idle_top", LOCKED_HEIGHT))
	scale = float(raw.get("scale", 1.0))
	if bool(raw.get("size_locked", false)) or bool(raw.get("forge", false)) or bool(raw.get("generated", false)):
		# Art is already standing on the 512 canvas. scale was the fit used to get it there.
		# Using it again made every custom fighter a different size, and the boxes followed.
		idle_top = LOCKED_HEIGHT
		scale = 1.0
	push = 90.0 * maxf(scale, 0.9)
	clips = raw["clips"]
	fx = raw.get("fx", {})
	var st := int(stats.get("STR", 3))
	var sp := int(stats.get("SPD", 3))
	var df := int(stats.get("DEF", 3))
	var cls := String(raw.get("play_class", "")).strip_edges()
	if cls == "":
		cls = class_of(id)
	var kit := ClassKit.of(cls)
	max_hp = int(float(1000 + df * 70) * float(kit.get("hp", 1.0)))
	dmg_mult = 1.0 + (st - 3) * 0.08
	walk_speed = int((3.0 + 0.5 * sp) * 100)
	for cn in clips.keys():
		var c: Dictionary = clips[cn]
		var tk := []
		for t in c.get("ticks", []):
			tk.append(int(t))
		if tk.is_empty():
			tk = [8]
		c["ticks"] = tk
		var tot := 0
		for t2 in tk:
			tot += int(t2)
		c["total"] = int(c.get("total", tot))
		if int(c["total"]) <= 0:
			c["total"] = tot
	# Keep every drawn cel. Fade / _ib cels are stripped — they look like a hazy dissolve.
	if not bool(raw.get("generated_cels", false)) and not bool(raw.get("generated", false)):
		_use_pack_art()
	_strip_fade_cels()
	_drop_foreign_forge_art()
	_ensure_identity_idle()
	_ensure_guard_and_walk()
	_alias_forge_standins()
	_slow_idle()
	_build_moves()
	_bind_family_clips()

func _drop_foreign_forge_art() -> void:
	if not bool(raw.get("forge", false)):
		return
	var mine := "forge/fighters/%s/" % id
	for cn in clips.keys():
		var c: Dictionary = clips[cn]
		var frames: Array = c.get("frames", [])
		var foreign := false
		for fr in frames:
			if not String(fr).contains(mine):
				foreign = true
				break
		if foreign:
			c["frames"] = []
			c["boxes"] = []
	if raw.has("portrait") and raw["portrait"] is Dictionary:
		if not String((raw["portrait"] as Dictionary).get("file", "")).contains(mine):
			raw.erase("portrait")

func _ensure_identity_idle() -> void:
	if not bool(raw.get("forge", false)):
		return
	if has_clip("idle"):
		return
	var paths := [
		"user://forge/fighters/%s/v1/idle/00.png" % id,
		"user://forge/jobs/%s/identity.png" % id,
	]
	var ident := ""
	for p in paths:
		if FileAccess.file_exists(p):
			ident = p
			break
	if ident == "":
		return
	if not clips.has("idle") or not clips["idle"] is Dictionary:
		clips["idle"] = {}
	var idle: Dictionary = clips["idle"]
	idle["frames"] = [ident]
	idle["ticks"] = [12]
	idle["loop"] = true
	idle["total"] = 12
	idle["stand_in"] = ident.contains("/jobs/")
	# Do not point portrait.file at the full identity cel. That makes the
	# select tile the whole body. A snapped portrait.png is the only shot.


func _alias_forge_standins() -> void:
	if not bool(raw.get("forge", false)):
		return
	var donor := ""
	for key in ["idle", "crouch", "jump"]:
		if has_clip(key):
			donor = key
			break
	if donor == "":
		return
	var src: Dictionary = clips[donor]
	for cn in clips.keys():
		var c: Dictionary = clips[cn]
		if (c.get("frames", []) as Array).size() > 0:
			continue
		clips[cn] = {
			"frames": (src["frames"] as Array).duplicate(),
			"ticks": (src["ticks"] as Array).duplicate(),
			"boxes": (src.get("boxes", []) as Array).duplicate(),
			"loop": bool(src.get("loop", false)),
			"reverse": false,
			"total": int(src.get("total", 8)),
			"stand_in": true,
		}


func clip_stand_in(clip: String) -> bool:
	if not clips.has(clip):
		return false
	return bool((clips[clip] as Dictionary).get("stand_in", false))


func clip_has_art(clip: String) -> bool:
	if not clips.has(clip):
		return false
	return ((clips[clip] as Dictionary).get("frames", []) as Array).size() > 0


## Forge moves may point at undrawn clips filled with idle. Use a real attack clip for display + boxes.
func resolve_attack_clip(m: Dictionary) -> String:
	var clip := String(m.get("clip", ""))
	if clip != "" and clip_has_art(clip) and not clip_stand_in(clip):
		return clip
	var slot := String(m.get("slot", ""))
	if SLOT_CLIP.has(slot):
		var fam := String(SLOT_CLIP[slot])
		if clip_has_art(fam) and not clip_stand_in(fam):
			return fam
	if slot.ends_with("f") and slot.length() > 1:
		var base := slot.substr(0, slot.length() - 1)
		if SLOT_CLIP.has(base):
			var fam2 := String(SLOT_CLIP[base])
			if clip_has_art(fam2) and not clip_stand_in(fam2):
				return fam2
	for key in ["light_quick", "light_b", "heavy_b", "heavy_normal", "elbow", "crouch_light", "low_sweep"]:
		if clip_has_art(key) and not clip_stand_in(key):
			return key
	return clip


func follow_slot_has_art(slot: String) -> bool:
	if slot == "" or not normals.has(slot):
		return false
	var nm: Dictionary = normals[slot]
	return clip_has_art(String(nm.get("clip", ""))) and not clip_stand_in(String(nm.get("clip", "")))

func _strip_fade_cels() -> void:
	for cn in clips.keys():
		var c: Dictionary = clips[cn]
		var fr: Array = c.get("frames", [])
		var tk: Array = c.get("ticks", [])
		var bx: Array = c.get("boxes", [])
		var nfr: Array = []
		var ntk: Array = []
		var nbx: Array = []
		for i in range(fr.size()):
			var path := String(fr[i])
			if path.contains("_ib"):
				continue
			nfr.append(fr[i])
			ntk.append(int(tk[i]) if i < tk.size() else 4)
			if i < bx.size():
				nbx.append(bx[i])
		if nfr.is_empty():
			continue
		c["frames"] = nfr
		c["ticks"] = ntk
		if nbx.size() == nfr.size():
			c["boxes"] = nbx
		var tot := 0
		for t2 in ntk:
			tot += int(t2)
		c["total"] = tot

func _bind_family_clips() -> void:
	for slot in SLOT_CLIP.keys():
		if not normals.has(slot):
			continue
		var want := String(SLOT_CLIP[slot])
		if has_clip(want):
			normals[slot]["clip"] = want

## Optical-flow in-betweens are a blend of two poses: pale fringe, holes, a second silhouette.
## Odd cels are those blends. Keep the pack drawings (even cels) and give them the pair's duration.
func _drop_ghost_cels() -> void:
	for cn in clips.keys():
		var c: Dictionary = clips[cn]
		var fr: Array = c["frames"]
		var tk: Array = c["ticks"]
		var bx: Array = c.get("boxes", [])
		var n := fr.size()
		if n < 10:
			continue
		var small := 0
		for t in tk:
			if int(t) <= 4:
				small += 1
		if small < n / 2:
			continue
		var nfr: Array = []
		var ntk: Array = []
		var nbx: Array = []
		var i := 0
		while i < n:
			nfr.append(fr[i])
			var dur := int(tk[i])
			if i + 1 < n:
				dur += int(tk[i + 1])
			ntk.append(maxi(dur, 1))
			if i < bx.size():
				nbx.append(bx[i])
			i += 2
		c["frames"] = nfr
		c["ticks"] = ntk
		if nbx.size() == nfr.size():
			c["boxes"] = nbx
		var tot := 0
		for t2 in ntk:
			tot += int(t2)
		c["total"] = tot

## Only fill a missing clip. Never overwrite a clip that already has its own frames —
## that was why every button played the same punch.
func _use_pack_art() -> void:
	# Attacks are never aliased. Walk is the only locomotion fallback.
	if not has_clip("walk_forward") and has_clip("dash"):
		_copy_clip("dash", "walk_forward")
	if not has_clip("walk_backward"):
		if has_clip("walk_forward"):
			_copy_clip("walk_forward", "walk_backward")
		elif has_clip("dash"):
			_copy_clip("dash", "walk_backward")

## Idle was ~1s per loop (feels like a heart attack at this game speed). Stretch to ~2.6s.
func _slow_idle() -> void:
	if not clips.has("idle"):
		return
	var c: Dictionary = clips["idle"]
	var tot := 0
	for t in c["ticks"]:
		tot += int(t)
	if tot <= 0:
		return
	var want := 160
	if tot >= want:
		c["total"] = tot
		return
	var mul := (want + tot - 1) / tot
	var tk: Array = []
	var ntot := 0
	for t in c["ticks"]:
		var v := int(t) * mul
		tk.append(v)
		ntot += v
	c["ticks"] = tk
	c["total"] = ntot

# ------------------------------------------------------------------------------------------
func _clip_sig(n: String) -> String:
	if not clips.has(n):
		return ""
	var fr: Array = clips[n].get("frames", [])
	if fr.is_empty():
		return ""
	var ntake := mini(3, fr.size())
	var parts: PackedStringArray = PackedStringArray()
	for i in range(ntake):
		parts.append(String(fr[i]))
	return "%s:%d" % [":".join(parts), fr.size()]

func _copy_clip(src: String, dst: String, cel: int = -1) -> void:
	var s: Dictionary = clips[src]
	if cel < 0:
		clips[dst] = {
			"frames": s["frames"], "ticks": s["ticks"], "boxes": s.get("boxes", []),
			"total": s["total"], "loop": bool(s.get("loop", false)),
			"reverse": bool(s.get("reverse", false)),
		}
		return
	var i := clampi(cel, 0, (s["frames"] as Array).size() - 1)
	var bx: Array = s.get("boxes", [])
	clips[dst] = {
		"frames": [s["frames"][i]],
		"ticks": [16],
		"boxes": [bx[i] if i < bx.size() else null],
		"total": 16,
		"loop": true,
	}

func _ensure_guard_and_walk() -> void:
	if not has_clip("stand_block"):
		if has_clip("counter_parry"):
			_copy_clip("counter_parry", "stand_block", 0)
		elif has_clip("idle"):
			_copy_clip("idle", "stand_block", 0)
	if not has_clip("crouch_block"):
		if has_clip("crouch"):
			_copy_clip("crouch", "crouch_block", clip_cels("crouch") - 1)
		elif has_clip("stand_block"):
			_copy_clip("stand_block", "crouch_block")
	if not has_clip("walk_forward") and has_clip("dash"):
		_copy_clip("dash", "walk_forward")
	if not has_clip("walk_backward"):
		if has_clip("walk_forward"):
			_copy_clip("walk_forward", "walk_backward")
		elif has_clip("dash"):
			_copy_clip("dash", "walk_backward")
	if not has_clip("grabbed"):
		if has_clip("thrown"):
			_copy_clip("thrown", "grabbed")
		elif has_clip("light_hit_reaction"):
			_copy_clip("light_hit_reaction", "grabbed")
		elif has_clip("idle"):
			_copy_clip("idle", "grabbed", 0)

func cel_height(n: String, cel: int) -> float:
	var b = cel_box(n, cel, "bbox")
	if b == null:
		return idle_top
	return maxf(float(b[3]) - float(b[1]), 80.0)

func has_clip(n: String) -> bool:
	if not clips.has(n):
		return false
	return (clips[n].get("frames", []) as Array).size() > 0

## Where the chase ball sits, matched to how the fixed ball wraps Ill Mask.
## x follows facing. y is pixels above the feet. radius is the glow.
func chase_fit() -> Dictionary:
	if _chase_fit_ready:
		return _chase_fit
	_chase_fit_ready = true
	var sc := 1.0 if limb_hits() else scale
	var bx := 0.0
	var by := 110.0
	var br := 96.0
	if has_clip("chase"):
		var n := clip_cels("chase")
		var sw := 0.0
		var sh := 0.0
		var sx := 0.0
		var sy := 0.0
		var count := 0
		for c in range(n):
			var b = cel_box("chase", c, "bbox")
			if b == null or not (b is Array) or (b as Array).size() < 4:
				continue
			var w := float(b[2]) - float(b[0])
			var h := float(b[3]) - float(b[1])
			if w < 8.0 or h < 8.0:
				continue
			sw += w
			sh += h
			sx += (float(b[0]) + float(b[2])) * 0.5
			sy += (float(b[1]) + float(b[3])) * 0.5
			count += 1
		if count > 0:
			var w := sw / float(count) * sc
			var h := sh / float(count) * sc
			var cx := sx / float(count) * sc
			var cy := sy / float(count) * sc
			bx = cx - 0.142 * w
			by = cy + 0.212 * h
			br = maxf(w, h) * 0.525
	_chase_fit = {"x": bx, "y": by, "radius": br}
	return _chase_fit

func clip_total(n: String) -> int:
	return int(clips[n]["total"]) if clips.has(n) else 1

func clip_cels(n: String) -> int:
	return (clips[n]["ticks"] as Array).size() if clips.has(n) else 1

func clip_reversed(n: String) -> bool:
	return clips.has(n) and bool(clips[n].get("reverse", false))

## Playback rate saved from Sprite Studio Watch. 1× is the normal fight clock.
func clip_speed(n: String) -> float:
	if not clips.has(n):
		return 1.0
	var c: Dictionary = clips[n]
	var sp := 1.0
	var studio = c.get("studio", null)
	if studio is Dictionary and (studio as Dictionary).has("speed"):
		sp = float((studio as Dictionary).get("speed", 1.0))
	elif c.has("speed"):
		sp = float(c.get("speed", 1.0))
	if sp < 0.25:
		return 0.25
	if sp > 4.0:
		return 4.0
	return sp

func play_tick(n: String, t: int, rate: float = 1.0) -> int:
	var scaled := float(t) * rate * clip_speed(n)
	if scaled <= 0.0:
		return 0
	return int(floor(scaled))

func _rev_cel(n: String, i: int) -> int:
	var last := clip_cels(n) - 1
	if last < 0:
		return 0
	if clip_reversed(n):
		return last - i
	return i

## Cel index of clip at absolute tick t (looping or clamped to last).
func cel_at(n: String, t: int, loop: bool = true) -> int:
	if not clips.has(n):
		return 0
	var tk: Array = clips[n]["ticks"]
	var total := int(clips[n]["total"])
	if loop:
		t = t % total
	elif t >= total:
		return _rev_cel(n, tk.size() - 1)
	var acc := 0
	for i in range(tk.size()):
		acc += int(tk[i])
		if t < acc:
			return _rev_cel(n, i)
	return _rev_cel(n, tk.size() - 1)

## Cel index when the whole clip is stretched over `span` ticks.
func cel_scaled(n: String, t: int, span: int) -> int:
	if not clips.has(n):
		return 0
	var tk: Array = clips[n]["ticks"]
	var total := int(clips[n]["total"])
	if span <= 0:
		return tk.size() - 1
	var tt := float(t) * float(total) / float(span)
	var acc := 0.0
	for i in range(tk.size()):
		acc += float(tk[i])
		if tt < acc:
			return _rev_cel(n, i)
	return _rev_cel(n, tk.size() - 1)

func cel_box(n: String, cel: int, key: String):
	if not clips.has(n):
		return null
	var bx: Array = clips[n]["boxes"]
	if cel < 0 or cel >= bx.size() or bx[cel] == null:
		return null
	return bx[cel].get(key)


func cel_reach(clip: String, cel: int) -> float:
	var hb = cel_box(clip, cel, "front")
	if hb == null:
		hb = cel_box(clip, cel, "bbox")
	if hb == null:
		return -1.0
	return float(hb[2])


func peak_reach_cel(clip: String, lo: int, hi: int) -> int:
	var n := clip_cels(clip)
	if n <= 0:
		return 0
	lo = clampi(lo, 0, n - 1)
	hi = clampi(hi, lo, n - 1)
	var best := lo
	var reach := -1.0
	for c in range(lo, hi + 1):
		var r := cel_reach(clip, c)
		if r > reach:
			reach = r
			best = c
	return best


## The drawing where the limb is actually out. Skips the chamber at the start and the
## pull-back at the end. A saved window is trusted when it really extends; a window that
## only covers the wind-up is not.
func contact_index(clip: String, window = null) -> int:
	var n := clip_cels(clip)
	if n <= 0:
		return 0
	var band_lo := int(float(n) * 0.22)
	var band_hi := mini(n - 1, int(float(n) * 0.82))
	if band_hi < band_lo:
		band_lo = 0
		band_hi = n - 1
	var band := peak_reach_cel(clip, band_lo, band_hi)
	var band_r := cel_reach(clip, band)
	if window is Array and (window as Array).size() >= 2:
		var w := peak_reach_cel(clip, int(window[0]), int(window[1]))
		var w_r := cel_reach(clip, w)
		if w_r < 0.0:
			return band
		if w_r + 24.0 < band_r:
			return band
		return w
	return band


## Best contact cel(s) for a strike clip — peak forward reach, not wind-up frames.
func contact_cel_range(clip: String, window = null) -> Array:
	var n := clip_cels(clip)
	if n <= 0:
		return [0, 0]
	var best := 0
	var reach := -1.0
	# `window` is the move's own active cels. Generated art has boxes but they are not flagged
	# "authored", so without it a chained normal fell back to cels 0-1 (hand still at the body)
	# while the hit effect and damage were already happening.
	var c_lo := 0
	var c_hi := n - 1
	var use_window := false
	if window is Array and (window as Array).size() >= 2:
		c_lo = clampi(int(window[0]), 0, n - 1)
		c_hi = clampi(int(window[1]), c_lo, n - 1)
		use_window = true
	for c in range(c_lo, c_hi + 1):
		if not use_window and not cel_authored(clip, c):
			continue
		var hb = cel_box(clip, c, "front")
		if hb == null:
			hb = cel_box(clip, c, "bbox")
		if hb == null:
			continue
		var r := float(hb[2])
		if r > reach:
			reach = r
			best = c
	if reach < 0.0:
		if use_window:
			return [c_lo, c_hi]
		return [0, mini(1, n - 1)]
	var lo := maxi(best - 1, c_lo if use_window else 0)
	return [lo, best]


func chain_tuned_move(m: Dictionary) -> Dictionary:
	var out := m.duplicate(true)
	if String(out.get("tier", "")) != "normal":
		return out
	var su := int(out["startup"])
	var keep := 1
	var skip := mini(maxi(su - keep, 0), 5)
	if skip > 0:
		out["startup"] = su - skip
		out["total"] = maxi(int(out["total"]) - skip, int(out["startup"]) + int(out["active"]) + 1)
	var clip := String(out.get("clip", ""))
	var peak := contact_index(clip, m.get("cels", null))
	var lo := maxi(peak - 1, 0)
	var hi := peak
	out["cels"] = [lo, hi]
	out["piece"] = true
	out["chain_visual"] = true
	var kind := String(out.get("kind", "strike"))
	out["hitbox"] = _hitbox_for(clip, lo, hi, kind)
	return out

func cel_authored(n: String, cel: int) -> bool:
	if not clips.has(n):
		return false
	var bx: Array = clips[n]["boxes"]
	if cel < 0 or cel >= bx.size() or bx[cel] == null:
		return false
	var row = bx[cel]
	if row is Dictionary:
		return bool((row as Dictionary).get("authored", false))
	return false

func texture(n: String, cel: int) -> Texture2D:
	if not clips.has(n):
		return null
	var fr: Array = clips[n]["frames"]
	if fr.is_empty():
		return null
	cel = clampi(cel, 0, fr.size() - 1)
	return load_tex(String(fr[cel]))

func fx_plate_texture(clip_name: String, body_cel: int) -> Texture2D:
	return fx_overlay_texture(clip_name, "_plate", body_cel)

func fx_overlay_texture(clip_name: String, suffix: String, body_cel: int) -> Texture2D:
	var key := clip_name + suffix
	if not fx.has(key):
		return null
	var fr: Array = (fx[key] as Dictionary).get("frames", [])
	if fr.is_empty():
		return null
	var body_n := 1
	if clips.has(clip_name):
		body_n = maxi(1, (clips[clip_name].get("frames", []) as Array).size())
	var idx := int(float(body_cel) * float(fr.size()) / float(body_n))
	idx = clampi(idx, 0, fr.size() - 1)
	# Plates and signatures stay translucent. Solidifying them walks millions of
	# pixels on the fight thread and turns a soft blast into a solid card.
	return load_tex(String(fr[idx]), false)

func fx_plate_origin(clip_name: String) -> Vector2:
	var row: Dictionary = fx.get(clip_name + "_plate", {})
	var org = row.get("origin", [])
	if org is Array and org.size() >= 2:
		return Vector2(float(org[0]), float(org[1]))
	return Vector2(1200, 880)

func texture_normal(n: String, cel: int) -> Texture2D:
	if not clips.has(n):
		return null
	var fr: Array = clips[n]["frames"]
	cel = clampi(cel, 0, fr.size() - 1)
	return load_normal_tex(normal_path(String(fr[cel])))

static func normal_path(color_path: String) -> String:
	if color_path.ends_with(".png"):
		return color_path.substr(0, color_path.length() - 4) + "_n.png"
	return color_path + "_n.png"

func portrait_paths() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if raw.has("portrait") and raw["portrait"] is Dictionary:
		var listed := String((raw["portrait"] as Dictionary).get("file", "")).strip_edges()
		if listed != "":
			out.append(listed)
	out.append("res://assets/fighters/%s/portrait.png" % id)
	out.append("user://forge/fighters/%s/v1/portrait.png" % id)
	return out

func portrait_texture() -> Texture2D:
	for p in portrait_paths():
		if not FileAccess.file_exists(p) and not ResourceLoader.exists(p):
			continue
		var shot := load_tex(p, false)
		if shot != null:
			return shot
	return null

func portrait_clip() -> String:
	if raw.has("portrait") and raw["portrait"] is Dictionary:
		var clip := String((raw["portrait"] as Dictionary).get("clip", "idle"))
		if has_clip(clip):
			return clip
	if has_clip("idle"):
		return "idle"
	return ""

func portrait_cel() -> int:
	if raw.has("portrait") and raw["portrait"] is Dictionary:
		return int((raw["portrait"] as Dictionary).get("cel", 0))
	return 0

static func tex_cached(path: String) -> bool:
	return _tex_cache.has(path)

static func load_tex(path: String, solidify: bool = true) -> Texture2D:
	if _tex_cache.has(path):
		# Cached: only stat the file every TEX_RECHECK_MS. Studio pushes call
		# drop_textures() anyway; a per-frame disk stat for every visible cel is
		# pure overhead on the fight thread.
		var now := Time.get_ticks_msec()
		if now - int(_tex_checked_ms.get(path, -TEX_RECHECK_MS)) < TEX_RECHECK_MS:
			return _tex_cache[path]
		_tex_checked_ms[path] = now
		var mt := FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else -1
		if int(_tex_mtime.get(path, -2)) == mt:
			return _tex_cache[path]
	var mtime := FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else -1
	return store_decoded(path, decode_tex_image(path, solidify), mtime)

## Decode (and optionally solidify) one cel. Touches no shared state, so it is
## safe to run on a WorkerThreadPool thread while the loading screen animates.
static func decode_tex_image(path: String, solidify: bool = true) -> Image:
	# Prefer the PNG on disk so stale .import caches cannot keep ghost alpha.
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null and ResourceLoader.exists(path):
		var loaded: Texture2D = load(path)
		if loaded != null:
			img = loaded.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	if solidify:
		_solidify_image(img)
	return img

## Main thread: upload a decoded cel and remember it.
static func store_decoded(path: String, img: Image, mtime: int = -2) -> Texture2D:
	if mtime == -2:
		mtime = FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else -1
	var t: Texture2D = null
	if img != null:
		t = ImageTexture.create_from_image(img)
	_tex_cache[path] = t
	_tex_mtime[path] = mtime
	_tex_checked_ms[path] = Time.get_ticks_msec()
	return t

static func load_normal_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	# Prefer the real PNG. Orphaned .import files make ResourceLoader.exists true
	# after the _n.png was deleted, and Image.load_from_file then spams Error 7.
	var abs := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(abs):
		_tex_cache[path] = null
		return null
	var img: Image = Image.load_from_file(abs)
	if img == null:
		_tex_cache[path] = null
		return null
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var t := ImageTexture.create_from_image(img)
	_tex_cache[path] = t
	return t

static func _solidify_image(img: Image) -> void:
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	# Only walk the opaque bounding box (native get_used_rect); everything
	# outside it is alpha 0 and becomes (0,0,0,0) exactly as before. Cels are
	# mostly empty canvas, so this is several times faster with identical output.
	var w := img.get_width()
	var h := img.get_height()
	var used := img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		img.fill(Color(0, 0, 0, 0))
		return
	if used.size.x < w or used.size.y < h:
		var sub := img.get_region(used)
		_solidify_rgba8(sub)
		var out := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
		out.blit_rect(sub, Rect2i(Vector2i.ZERO, used.size), used.position)
		img.copy_from(out)
		return
	_solidify_rgba8(img)

static func _solidify_rgba8(img: Image) -> void:
	var data := img.get_data()
	var n := data.size()
	var i := 3
	while i < n:
		var a: int = data[i]
		if a < 26:
			data[i] = 0
			data[i - 1] = 0
			data[i - 2] = 0
			data[i - 3] = 0
		else:
			data[i] = 255
		i += 4
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, data)

var _theme: Color = Color(0, 0, 0, 0)

## Dominant saturated colour of the idle pose (used for trails, auras, orbs).
func theme_color() -> Color:
	if _theme.a > 0.0:
		return _theme
	var t := texture("idle", 0)
	var res := Color(1.0, 0.8, 0.3, 1.0)
	if t != null:
		var img := t.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			var sr := 0.0
			var sg := 0.0
			var sb := 0.0
			var sw := 0.0
			for yy in range(0, img.get_height(), 3):
				for xx in range(0, img.get_width(), 3):
					var p := img.get_pixel(xx, yy)
					if p.a < 0.5:
						continue
					var mx := maxf(p.r, maxf(p.g, p.b))
					var mn := minf(p.r, minf(p.g, p.b))
					var sat := (mx - mn) / maxf(mx, 0.001)
					var w := sat * sat * mx
					sr += p.r * w
					sg += p.g * w
					sb += p.b * w
					sw += w
			if sw > 0.0:
				var c := Color(sr / sw, sg / sw, sb / sw, 1.0)
				var m := maxf(c.r, maxf(c.g, c.b))
				if m > 0.01:
					c = Color(c.r / m, c.g / m, c.b / m, 1.0)
				res = c
	_theme = res
	return res

func preload_all() -> void:
	for it in warm_list():
		load_tex(String(it[0]), bool(it[1]))

## Every picture this fighter can put on screen in a match, with the solidify
## flag the draw code uses for it: body cels (solid), move FX overlays
## (_sig / _plate, translucent) and projectile / effect sheets (solid).
## FX used to load lazily on the first frame a move showed them, which decoded
## and solidified 512x512 PNGs on the fight thread (the Mass / ill Mask hitch).
func warm_list() -> Array:
	var out := []
	for p in tex_paths():
		out.append([String(p), true])
	for k in fx.keys():
		var row = fx[k]
		if not row is Dictionary:
			continue
		var key := String(k)
		var solid := not (key.ends_with("_plate") or key.ends_with("_sig"))
		for p in (row as Dictionary).get("frames", []):
			out.append([String(p), solid])
	return out

## Forms this fighter can switch into mid-match (transform / revert). Loading
## them on the transform tick parsed JSON and decoded a whole second roster
## entry on the fight thread.
func related_defs() -> Array:
	var ids := []
	var base := String(raw.get("form_base", "")).strip_edges()
	if base != "" and base != id:
		ids.append(base)
	for m in specials:
		if m is Dictionary:
			var t := String((m as Dictionary).get("transform", "")).strip_edges()
			if t != "" and t != id and not ids.has(t):
				ids.append(t)
	var out := []
	for fid in ids:
		var fs := String(fid)
		if not FileAccess.file_exists("res://data/fighters/%s.json" % fs) and not FileAccess.file_exists(forge_fighter_json_path(fs)):
			continue
		var d := load_by_id(fs)
		if d != null and d.id != "":
			out.append(d)
	return out

func tex_paths() -> Array:
	var out := []
	for cn in clips.keys():
		for p in clips[cn].get("frames", []):
			out.append(String(p))
	return out

# ------------------------------------------------------------------------------------------
# Move construction
# ------------------------------------------------------------------------------------------
## rank decides what a normal may chain into: a normal can cancel into a higher rank, or into the next
## light variant (5L > 5L2 > 5L3), or into the same rank from the other stance.
const NORMAL_PROPS := {
	"5L": {"dmg": 26, "hs": 6, "adv_h": 5, "adv_b": 2, "push": 3, "rank": 1},
	"5L2": {"dmg": 28, "hs": 6, "adv_h": 5, "adv_b": 2, "push": 3, "rank": 1},
	"5L3": {"dmg": 36, "hs": 8, "adv_h": 3, "adv_b": 0, "push": 6, "rank": 2},
	"2L": {"dmg": 24, "hs": 6, "adv_h": 5, "adv_b": 2, "push": 3, "rank": 1},
	"5M": {"dmg": 38, "hs": 7, "adv_h": 4, "adv_b": 0, "push": 5, "rank": 2},
	"5Mf": {"dmg": 42, "hs": 8, "adv_h": 4, "adv_b": 0, "push": 5, "rank": 2},
	"2M": {"dmg": 52, "hs": 10, "adv_h": 2, "adv_b": -4, "push": 4, "launch": 2360, "heavy": true, "kind": "rising", "rank": 2},
	"2Mf": {"dmg": 36, "hs": 7, "adv_h": 3, "adv_b": -1, "push": 4, "rank": 2},
	"5K": {"dmg": 40, "hs": 8, "adv_h": 2, "adv_b": -1, "push": 6, "rank": 2},
	"5Kf": {"dmg": 46, "hs": 8, "adv_h": 2, "adv_b": -1, "push": 6, "rank": 2},
	"2K": {"dmg": 44, "hs": 9, "adv_h": 0, "adv_b": -4, "push": 6, "kd": true, "rank": 2},
	"5H": {"dmg": 66, "hs": 11, "adv_h": 2, "adv_b": -3, "push": 8, "heavy": true, "rank": 3},
	"5Hf": {"dmg": 72, "hs": 11, "adv_h": 1, "adv_b": -3, "push": 8, "heavy": true, "rank": 3},
	"2H": {"dmg": 60, "hs": 11, "adv_h": 0, "adv_b": -5, "push": 5, "launch": 2140, "heavy": true, "rank": 3},
	"6L": {"dmg": 30, "hs": 6, "adv_h": 4, "adv_b": 1, "push": 5, "rank": 1},
	"6M": {"dmg": 44, "hs": 8, "adv_h": 3, "adv_b": -1, "push": 6, "rank": 2},
	"6H": {"dmg": 70, "hs": 11, "adv_h": 1, "adv_b": -4, "push": 9, "heavy": true, "rank": 3},
	"6K": {"dmg": 48, "hs": 8, "adv_h": 2, "adv_b": -2, "push": 7, "rank": 2},
	"4L": {"dmg": 24, "hs": 6, "adv_h": 6, "adv_b": 2, "push": 2, "rank": 1},
	"4H": {"dmg": 58, "hs": 10, "adv_h": 3, "adv_b": -2, "push": 4, "heavy": true, "rank": 3},
	"4K": {"dmg": 36, "hs": 8, "adv_h": 3, "adv_b": 0, "push": 3, "rank": 2},
	"jL": {"dmg": 28, "hs": 6, "adv_h": 7, "adv_b": 4, "push": 3, "rank": 1},
	"jM": {"dmg": 42, "hs": 8, "adv_h": 5, "adv_b": 2, "push": 4, "rank": 2},
	"jK": {"dmg": 36, "hs": 7, "adv_h": 5, "adv_b": 2, "push": 4, "rank": 2},
	"jH": {"dmg": 58, "hs": 11, "adv_h": 7, "adv_b": 2, "push": 5, "heavy": true, "rank": 3},
}

func limb_hits() -> bool:
	return bool(raw.get("limb_hits", false))

## Painted tip of the active cels. Boxes are already in world pixels.
func _limb_hitbox(clip: String, lo: int, hi: int) -> Array:
	var x2 := 0.0
	var y1 := 400.0
	var y2 := 0.0
	var any := false
	for c in range(lo, hi + 1):
		var b = cel_box(clip, c, "front")
		if b == null:
			b = cel_box(clip, c, "bbox")
		if b == null:
			continue
		any = true
		x2 = maxf(x2, float(b[2]))
		y1 = minf(y1, float(b[1]))
		y2 = maxf(y2, float(b[3]))
	if not any:
		return [8.0, 16.0, 120.0, 200.0]
	# Chest through the painted tip, plus a short pad so a touch still meets the other body.
	return [6.0, y1, maxf(x2 + 14.0, 36.0), maxf(y2, y1 + 24.0)]

func _hitbox_for(clip: String, lo: int, hi: int, kind: String) -> Array:
	var ax1 := 9999.0
	var ay1 := 9999.0
	var ax2 := -9999.0
	var ay2 := -9999.0
	var authored := false
	for c in range(lo, hi + 1):
		if not cel_authored(clip, c):
			continue
		var hb = cel_box(clip, c, "front")
		if hb == null:
			continue
		authored = true
		ax1 = minf(ax1, float(hb[0]))
		ay1 = minf(ay1, float(hb[1]))
		ax2 = maxf(ax2, float(hb[2]))
		ay2 = maxf(ay2, float(hb[3]))
	if authored and ax2 > ax1:
		return [ax1, ay1, ax2, ay2]
	# Body-to-fist, not fist-only. Using only "front" started the box at the glove
	# and missed anyone standing in the space between the two fighters.
	var reach := _body_reach(180.0)
	var y1 := 16.0
	var y2 := 210.0
	for c in range(lo, hi + 1):
		for k in ["front", "bbox", "top"]:
			var b = cel_box(clip, c, k)
			if b == null:
				continue
			reach = maxf(reach, float(b[2]))
			y1 = minf(y1, maxf(float(b[1]), 0.0))
			y2 = maxf(y2, float(b[3]))
	var sc := maxf(scale, 0.85)
	var x1 := 6.0 * sc
	if kind == "divekick" or kind == "dash":
		x1 = -24.0 * sc
	var x2 := maxf(reach + 18.0, _body_reach(200.0)) * sc
	y2 = maxf(y2, 170.0)
	return [x1, y1, x2, y2]

## Roster fighters keep their tuned floors. A generated fighter's floor comes from its own body,
## so a small or slim figure does not hit from a character-sized distance away.
func _body_reach(roster_floor: float) -> float:
	if not bool(raw.get("forge", false)):
		return roster_floor
	var half := 70.0
	var body = cel_box("idle", 0, "bbox")
	if body != null:
		half = maxf(float(body[2]), 40.0)
	return minf(roster_floor, half + (40.0 if roster_floor < 190.0 else 70.0))

func _make_move(clip: String, name: String, startup: int, active: int, recovery: int, props: Dictionary,
		cels = null) -> Dictionary:
	var total := startup + active + recovery
	var kind: String = props.get("kind", "strike")
	var lo := 0
	var hi := 0
	if cels != null:
		lo = int(cels[0])
		hi = int(cels[1])
	else:
		lo = cel_scaled(clip, startup, total)
		hi = cel_scaled(clip, startup + maxi(active - 1, 0), total)
	var hb := [0.0, 0.0, 0.0, 0.0]
	if active > 0:
		hb = _limb_hitbox(clip, lo, hi) if limb_hits() else _hitbox_for(clip, lo, hi, kind)
	var any_authored := false
	if active > 0:
		for c in range(lo, hi + 1):
			if cel_authored(clip, c):
				any_authored = true
				break
	if limb_hits():
		any_authored = true
	if props.get("tier", "normal") == "normal" and active > 0 and not any_authored:
		if props.get("air", false):
			hb[0] = minf(float(hb[0]), -20.0)
			hb[1] = minf(float(hb[1]), -90.0)
			hb[3] = maxf(float(hb[3]), 160.0)
		# keep a cape from becoming a fullscreen poke, but never open a hole next to the body
		hb[2] = minf(maxf(float(hb[2]), _body_reach(200.0)), 340.0)
		hb[0] = minf(float(hb[0]), 12.0)
	if props.get("tier", "normal") != "normal" and active > 0 and not any_authored and kind in ["strike", "rising", "grab", "dash", "divekick", "chase"]:
		# specials / supers / finishers must reach well past touching range (they also home in, see fighter.gd)
		var mins := {"regular": 270.0, "style": 280.0, "super": 340.0, "finisher": 420.0, "screen": 420.0}
		var need: float = float(mins.get(String(props.get("tier", "regular")), 270.0))
		hb[2] = maxf(float(hb[2]), need)
		hb[0] = minf(float(hb[0]), 30.0)
		if String(props.get("tier", "")) == "finisher" or String(props.get("tier", "")) == "screen":
			hb[2] = maxf(float(hb[2]), 560.0)
			hb[1] = minf(float(hb[1]), -20.0)
			hb[3] = maxf(float(hb[3]), 380.0)
		elif int(props.get("strikes", 1)) > 1:
			hb[2] = maxf(float(hb[2]), 420.0)
			hb[3] = maxf(float(hb[3]), 300.0)
	if String(props.get("tier", "")) == "screen" and active > 0:
		hb[2] = maxf(float(hb[2]), 560.0)
		hb[1] = minf(float(hb[1]), -20.0)
		hb[3] = maxf(float(hb[3]), 300.0)
	var m := {
		"name": name, "clip": clip, "startup": startup, "active": active, "recovery": recovery, "total": total,
		"kind": kind, "tier": props.get("tier", "normal"), "level": props.get("level", "mid"),
		"air": props.get("air", false), "air_only": props.get("air_only", false),
		"dmg": props.get("dmg", 50), "hs": props.get("hs", 8), "adv_h": props.get("adv_h", 0),
		"adv_b": props.get("adv_b", -2), "push": props.get("push", 6), "kd": props.get("kd", false),
		"launch": props.get("launch", 0), "heavy": props.get("heavy", false), "cost": props.get("cost", 0),
		"command": props.get("command", ""), "slot": props.get("slot", ""), "meter": props.get("meter", 1.0),
		"cels": [lo, hi], "unblockable": props.get("unblockable", false),
		"wall_bounce": props.get("wall_bounce", false),
		"hitbox": hb,
		"rank": props.get("rank", 0), "piece": cels != null, "tele_at": props.get("tele_at", startup),
		"toss_at": int(props.get("toss_at", 0)),
		"rise_vy": int(props.get("rise_vy", 0)),
		"rise_vx": int(props.get("rise_vx", 150)),
		"next": null, "req_hit": false, "style": false,
		"sound": clip_sound(clip),
		"strikes": maxi(int(props.get("strikes", 1)), 1),
		"strike_gap": maxi(int(props.get("strike_gap", 8)), 3),
	}
	return m

func clip_sound(n: String) -> String:
	if not clips.has(n):
		return ""
	return String(clips[n].get("sound", ""))

## Cel shown at `t` for a move.  Normals use a piecewise map so the striking cels play exactly while
## the hitbox is active; everything else stretches the clip across the move.
func move_cel(m: Dictionary, t: int) -> int:
	var clip := String(m["clip"])
	var n := clip_cels(clip)
	var kind := String(m.get("kind", "strike"))
	var su := int(m.get("startup", 1))
	var ac := maxi(int(m.get("active", 0)), 0)
	# Strikes hold the extended picture for the whole active window, so a mash
	# freezes on the touch and the next press repeats that pose instead of the chamber.
	if kind in ["strike", "rising", "dash", "divekick", "chase"] and n >= 2 and ac > 0:
		var contact := contact_index(clip, m.get("cels") if bool(m.get("piece", false)) else null)
		var immediate := bool(m.get("chain_visual", false)) or bool(m.get("contact_now", false))
		if t < su:
			if immediate or contact <= 0:
				return _rev_cel(clip, contact)
			var wind := clampi(int(float(t) * float(contact) / float(maxi(su, 1))), 0, contact - 1)
			return _rev_cel(clip, wind)
		if t < su + ac:
			return _rev_cel(clip, contact)
		var rc := maxi(int(m.get("total", su + ac)) - su - ac, 1)
		var rest := n - 1 - contact
		if rest <= 0:
			return _rev_cel(clip, n - 1)
		var tail := clampi(contact + 1 + int(float(t - su - ac) * float(rest) / float(rc)), contact + 1, n - 1)
		return _rev_cel(clip, tail)
	if not bool(m["piece"]) or n < 3:
		return cel_scaled(clip, t, int(m["total"]))
	var lo: int = int(m["cels"][0])
	var hi: int = int(m["cels"][1])
	su = int(m["startup"])
	ac = maxi(int(m["active"]), 1)
	var idx := 0
	if t < su:
		if bool(m.get("chain_visual", false)):
			idx = hi
		else:
			idx = clampi(int(float(t) * float(lo) / float(maxi(su, 1))), 0, maxi(lo - 1, 0)) if lo > 0 else 0
	elif t < su + ac:
		var frac := float(t - su) / float(ac)
		if bool(m.get("chain_visual", false)):
			# Gatling links: show the contact pose immediately, not wind-up frames.
			if t == su or frac < 0.45:
				idx = hi
			else:
				idx = clampi(lo + int(frac * float(hi - lo + 1)), lo, hi)
		else:
			idx = clampi(lo + int(frac * float(hi - lo + 1)), lo, hi)
	else:
		var rc := maxi(int(m["total"]) - su - ac, 1)
		var rest := n - 1 - hi
		if rest <= 0:
			idx = n - 1
		else:
			idx = clampi(hi + 1 + int(float(t - su - ac) * float(rest) / float(rc)), hi + 1, n - 1)
	return _rev_cel(clip, idx)

func _build_moves() -> void:
	normals.clear()
	specials.clear()
	style_move = null
	var nrm: Dictionary = raw.get("normals", {})
	for slot in nrm.keys():
		var n: Dictionary = nrm[slot]
		if not NORMAL_PROPS.has(slot):
			continue
		var p: Dictionary = NORMAL_PROPS[slot].duplicate()
		p["slot"] = slot
		p["level"] = String(n.get("level", "mid" if not String(slot).begins_with("2") else "low"))
		p["air"] = bool(n.get("air", String(slot).begins_with("j")))
		if n.has("rise_vy"):
			p["rise_vy"] = int(n["rise_vy"])
		if n.has("rise_vx"):
			p["rise_vx"] = int(n["rise_vx"])
		var m := _make_move(String(n.get("clip", "")), slot, int(n.get("startup", 5)), int(n.get("active", 3)),
			int(n.get("recovery", 10)), p, n.get("cels", [0, 1]))
		normals[slot] = m
	_fill_missing_normals()
	# blink (back + M): the pack's generic teleport clip
	if clips.has("teleport"):
		var tc := clip_total("teleport")
		blink_move = _make_move("teleport", "Blink", 8, 0, maxi(tc - 8, 14), {"kind": "teleport", "tier": "blink",
			"cost": 250, "tele_at": 8})
	if clips.has("counter_parry"):
		parry_move = _make_move("counter_parry", "Parry", 1, 12, 20, {"kind": "parry", "tier": "parry"})
	if clips.has("air_parry"):
		air_parry_move = _make_move("air_parry", "Air Parry", 1, 10, 18, {"kind": "parry", "tier": "parry", "air": true})
	elif parry_move != null:
		air_parry_move = parry_move
	var throw_clip := "throw"
	if not clips.has(throw_clip):
		if clips.has("crash"):
			throw_clip = "crash"
		elif clips.has("heavy_normal"):
			throw_clip = "heavy_normal"
		else:
			throw_clip = "idle"
	throw_move = _make_move(throw_clip, "Throw", 8, 12, 28, {
		"kind": "grab", "tier": "regular", "dmg": 130, "hs": 12, "push": 10,
		"launch": 1400, "level": "mid", "slot": "throw", "unblockable": true, "kd": true,
		"toss_at": 40
	})
	for s in raw.get("specials", []):
		specials.append(_build_special(s))
	# longest motions first so 236236 wins over 236
	specials.sort_custom(func(a, b): return String(a["command"]).length() > String(b["command"]).length())
	_build_style()

func _used_clip_sigs() -> Dictionary:
	var used := {}
	for slot in normals.keys():
		used[_clip_sig(String(normals[slot]["clip"]))] = true
	return used

func _pick_free_clip(cands: Array, used: Dictionary) -> String:
	for c in cands:
		var n := String(c)
		if not has_clip(n):
			continue
		var sig := _clip_sig(n)
		if sig == "" or used.has(sig):
			continue
		used[sig] = true
		return n
	for c in cands:
		if has_clip(String(c)):
			return String(c)
	return ""

func _fill_normal(slot: String, cands: Array, used: Dictionary, su: int, ac: int, rc: int, air: bool, level: String) -> void:
	if normals.has(slot) or not NORMAL_PROPS.has(slot):
		return
	var clip := _pick_free_clip(cands, used)
	if clip == "":
		return
	var p: Dictionary = NORMAL_PROPS[slot].duplicate()
	p["slot"] = slot
	p["level"] = level
	p["air"] = air
	var peak := contact_index(clip, null)
	normals[slot] = _make_move(clip, slot, su, ac, rc, p, [maxi(peak - 1, 0), peak])

func _fill_missing_normals() -> void:
	var used := _used_clip_sigs()
	# Family clip first — never steal another button's punch.
	for slot in SLOT_CLIP.keys():
		var family := String(SLOT_CLIP[slot])
		var air := String(slot).begins_with("j")
		var level := "low" if String(slot).begins_with("2") else ("high" if air else "mid")
		_fill_normal(slot, [family], used, 5, 4, 10, air, level)
	var lights := ["light_quick", "light_b", "light_c", "elbow", "crouch_light"]
	var heavies := ["heavy_normal", "heavy_b", "crouch_heavy"]
	var kicks := ["heavy_b", "low_sweep"]
	var spec: Array = []
	for s in raw.get("specials", []):
		spec.append(String(s["clip"]))
	_fill_normal("2M", ["uppercut"], used, 7, 4, 18, false, "mid")
	_fill_normal("2Mf", ["elbow", "crouch_light", "light_b"], used, 6, 4, 12, false, "low")
	_fill_normal("5Mf", ["light_c", "elbow"], used, 5, 4, 10, false, "mid")
	_fill_normal("5Hf", heavies, used, 8, 5, 14, false, "mid")
	_fill_normal("5Kf", kicks, used, 6, 4, 12, false, "mid")
	_fill_normal("6L", ["dash", "light_quick"], used, 4, 4, 9, false, "mid")
	_fill_normal("6M", spec + heavies, used, 6, 4, 11, false, "mid")
	_fill_normal("6H", spec + heavies, used, 9, 5, 14, false, "mid")
	_fill_normal("6K", spec + kicks, used, 7, 4, 12, false, "mid")
	_fill_normal("4L", lights, used, 4, 3, 10, false, "mid")
	_fill_normal("4H", heavies, used, 8, 4, 14, false, "mid")
	_fill_normal("4K", kicks, used, 6, 4, 12, false, "mid")

func _build_special(s: Dictionary) -> Dictionary:
	var tier := String(s["tier"])
	var kind := String(s["kind"])
	var clip := String(s["clip"])
	var p := {"kind": kind, "tier": tier, "command": String(s["command"]), "air_only": bool(s["air_only"]) or
		AIR_ALWAYS.has(clip), "tele_at": int(s.get("tele_at", s["startup"]))}
	if s.has("rise_vy"):
		p["rise_vy"] = int(s["rise_vy"])
	if s.has("rise_vx"):
		p["rise_vx"] = int(s["rise_vx"])
	if s.has("level") and String(s["level"]) != "":
		p["level"] = String(s["level"])
	else:
		p["level"] = "low" if LOW_MOVES.has(clip) else "mid"
	match tier:
		"regular":
			p["dmg"] = 80
			p["hs"] = 10
			p["kd"] = true
			p["push"] = 7
			p["adv_b"] = -6
			if kind == "rising":
				p["dmg"] = 90
				p["launch"] = 2500
				p["heavy"] = true
			elif kind == "projectile":
				p["dmg"] = 70
				p["kd"] = false
				p["hs"] = 14
				p["adv_h"] = 10
			elif kind == "grab":
				p["dmg"] = 120
			elif kind == "dash":
				p["dmg"] = 65
				p["adv_b"] = -4
				p["kd"] = false
				p["adv_h"] = 8
			elif kind == "teleport":
				p["dmg"] = 58
				p["kd"] = false
				p["adv_h"] = 6
		"super":
			p["dmg"] = 230
			p["hs"] = 18
			p["kd"] = true
			p["cost"] = 1000
			p["heavy"] = true
			p["push"] = 10
			p["adv_b"] = -8
			if kind == "grab":
				p["dmg"] = 260
		"finisher", "screen":
			p["dmg"] = 420
			p["hs"] = 26
			p["kd"] = true
			p["cost"] = 3000
			p["heavy"] = true
			p["push"] = 14
			p["adv_b"] = -10
	if kind == "grab":
		p["unblockable"] = true
	if kind == "buff" or kind == "parry" or kind == "transform" or kind == "revert" or kind == "movement" or kind == "copy":
		p["dmg"] = 0
	if s.has("cost"):
		p["cost"] = int(s["cost"])
	if s.has("dmg"):
		p["dmg"] = int(s["dmg"])
	var strikes := maxi(int(s.get("strikes", 1)), 1)
	var strike_gap := maxi(int(s.get("strike_gap", 8)), 3)
	if strikes > 1:
		p["strikes"] = strikes
		p["strike_gap"] = strike_gap
		p["dmg"] = maxi(1, int(int(p["dmg"]) / strikes))
		p["hs"] = mini(int(p.get("hs", 10)), 10)
	var m := _make_move(clip, String(s["name"]), int(s["startup"]), int(s["active"]), int(s["recovery"]), p)
	m["fx"] = _pick_fx(clip, kind)
	m["transform"] = String(s.get("transform", ""))
	m["cashout"] = bool(s.get("cashout", false))
	m["revert"] = bool(s.get("revert", false))
	m["travel"] = int(s.get("travel", 0))
	var pc: Array = Inp.parse_command(String(s["command"]))
	m["mot"] = pc[0]
	m["btn"] = {"L": 4, "M": 5, "H": 6, "K": 7}.get(String(pc[1]), 4)
	return m

## Y-button signature: a chain of the fighter's own moves, each step needing the previous to connect.
func _build_style() -> void:
	if not raw.has("style"):
		return
	var st: Dictionary = raw["style"]
	var steps: Array = st.get("steps", [])
	var segs := []
	for i in range(steps.size()):
		var step := String(steps[i])
		var seg = null
		for s in raw.get("specials", []):
			if String(s["clip"]) == step:
				seg = _build_special(s)
				break
		if seg == null and has_clip(step):
			seg = _make_move(step, String(st["name"]), 5, 4, 12, {"kind": "strike", "tier": "style"})
		if seg == null:
			continue
		var kind := String(seg["kind"])
		# Style needs every named step on screen. Teleports / parries / projectiles become strikes
		# so Many Faces (and other Y strings) actually chain instead of dropping the opener.
		if kind == "teleport" or kind == "parry" or kind == "projectile" or kind == "grab":
			seg["kind"] = "strike"
		seg["tier"] = "style"
		seg["style"] = true
		seg["cost"] = int(st.get("cost", 500)) if segs.is_empty() else 0
		seg["air_only"] = false
		seg["unblockable"] = false
		seg["dmg"] = [46, 54, 96][mini(segs.size(), 2)]
		seg["hs"] = 8 if i < steps.size() - 1 else 16
		seg["adv_h"] = -2 if i < steps.size() - 1 else 4
		seg["style_step"] = i
		seg["adv_b"] = -2
		seg["heavy"] = i == steps.size() - 1
		seg["kd"] = i == steps.size() - 1
		seg["launch"] = int(seg["launch"]) if i == steps.size() - 1 else 0
		seg["req_hit"] = not segs.is_empty()
		seg["name"] = String(st["name"])
		segs.append(seg)
	if segs.is_empty():
		return
	for i in range(segs.size() - 1):
		segs[i]["next"] = segs[i + 1]
	style_move = segs[0]

func _pick_fx(clip: String, kind: String) -> String:
	# Prefer an effect pack whose name mentions the move, else any 'projectile' effect.
	for k in fx.keys():
		if String(k).ends_with("_plate") or String(k).ends_with("_sig"):
			continue
		if clip.find(k) >= 0 or k.find(clip) >= 0:
			return k
	if kind == "projectile":
		for k in fx.keys():
			if String(k).ends_with("_plate") or String(k).ends_with("_sig"):
				continue
			if k.find("projectile") >= 0:
				return k
	return ""
