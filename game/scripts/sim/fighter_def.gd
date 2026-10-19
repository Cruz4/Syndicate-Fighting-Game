class_name FighterDef
extends RefCounted
## Static per-fighter data loaded from data/fighters/<id>.json (written by tools/import_packs.py).
## Pure data: no node/scene access, so the sim can run headless.

static var _defs := {}
static var _tex_cache := {}

# Moves whose clip hits low (must be blocked crouching).
const LOW_MOVES := ["web_dash", "platter_slide", "slide_deck", "low_stance", "club_sweep", "grid_sweep",
	"cleaver_sweep", "low_spikes", "anchor_kick", "shadow_step", "gator_crawl", "low_caliber",
	"guitar_sweep", "cane_sweep", "low_engine", "tip_tap", "grind_slide", "bass_sweep",
	"ankle_cracker", "heel_sweep", "bass_slide", "sort_sweep", "drip_trip"]
const AIR_ALWAYS := ["vamp_kick", "mist_displace", "stage_dive", "bike_hop", "flip_trick",
	"party_hop", "paste_up_pounce"]
const LOCKED_HEIGHT := 320.0
const SLOT_CLIP := {
	"5L": "light_quick", "5L2": "light_b", "5L3": "light_c",
	"5K": "heavy_b", "5H": "heavy_normal", "5M": "elbow",
	"2L": "crouch_light", "2K": "low_sweep", "2H": "crouch_heavy",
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
var idle_top := 316.0
var scale := 1.0             # sprite scale (sizes fighters to a common height)
var style_move = null        # Y-button signature chain
var push := 54.0
var max_hp := 1000
var dmg_mult := 1.0
var walk_speed := 400        # subpx per tick
var raw := {}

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
		return
	var needle := "/fighters/%s/" % fid
	var drop: Array = []
	for key in _tex_cache.keys():
		if needle in String(key):
			drop.append(key)
	for key in drop:
		_tex_cache.erase(key)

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
		out.append(String(r["id"]))
	return out

func _load(fid: String) -> void:
	var f := FileAccess.open("res://data/fighters/%s.json" % fid, FileAccess.READ)
	if f == null:
		push_error("missing fighter data " + fid)
		return
	raw = JSON.parse_string(f.get_as_text())
	id = fid
	display = String(raw["name"])
	stats = raw.get("stats", {})
	idle_top = float(raw.get("idle_top", LOCKED_HEIGHT))
	scale = float(raw.get("scale", 1.0))
	if bool(raw.get("size_locked", false)):
		idle_top = LOCKED_HEIGHT
	push = 54.0 + maxf(scale - 1.0, 0.0) * 50.0
	clips = raw["clips"]
	fx = raw.get("fx", {})
	var st := int(stats.get("STR", 3))
	var sp := int(stats.get("SPD", 3))
	var df := int(stats.get("DEF", 3))
	max_hp = 1000 + df * 40
	dmg_mult = 1.0 + (st - 3) * 0.06
	walk_speed = int((3.0 + 0.5 * sp) * 100)
	for cn in clips.keys():
		var c: Dictionary = clips[cn]
		var tk := []
		for t in c["ticks"]:
			tk.append(int(t))
		c["ticks"] = tk
		c["total"] = int(c["total"])
	# Keep every drawn cel. Fade / _ib cels are stripped — they look like a hazy dissolve.
	if not bool(raw.get("generated_cels", false)) and not bool(raw.get("generated", false)):
		_use_pack_art()
	_strip_fade_cels()
	_ensure_guard_and_walk()
	_slow_idle()
	_build_moves()
	_bind_family_clips()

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

func cel_height(n: String, cel: int) -> float:
	var b = cel_box(n, cel, "bbox")
	if b == null:
		return idle_top
	return maxf(float(b[3]) - float(b[1]), 80.0)

func has_clip(n: String) -> bool:
	return clips.has(n)

func clip_total(n: String) -> int:
	return int(clips[n]["total"]) if clips.has(n) else 1

func clip_cels(n: String) -> int:
	return (clips[n]["ticks"] as Array).size() if clips.has(n) else 1

## Cel index of clip at absolute tick t (looping or clamped to last).
func cel_at(n: String, t: int, loop: bool = true) -> int:
	if not clips.has(n):
		return 0
	var tk: Array = clips[n]["ticks"]
	var total := int(clips[n]["total"])
	if loop:
		t = t % total
	elif t >= total:
		return tk.size() - 1
	var acc := 0
	for i in range(tk.size()):
		acc += int(tk[i])
		if t < acc:
			return i
	return tk.size() - 1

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
			return i
	return tk.size() - 1

func cel_box(n: String, cel: int, key: String):
	if not clips.has(n):
		return null
	var bx: Array = clips[n]["boxes"]
	if cel < 0 or cel >= bx.size() or bx[cel] == null:
		return null
	return bx[cel].get(key)

func texture(n: String, cel: int) -> Texture2D:
	if not clips.has(n):
		return null
	var fr: Array = clips[n]["frames"]
	cel = clampi(cel, 0, fr.size() - 1)
	return load_tex(String(fr[cel]))

func portrait_texture() -> Texture2D:
	var p := ""
	if raw.has("portrait") and raw["portrait"] is Dictionary:
		p = String((raw["portrait"] as Dictionary).get("file", ""))
	if p == "":
		p = "res://assets/fighters/%s/portrait.png" % id
	return load_tex(p)

static func load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	# Prefer the PNG on disk so stale .import caches cannot keep ghost alpha.
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null and ResourceLoader.exists(path):
		var loaded: Texture2D = load(path)
		if loaded != null:
			img = loaded.get_image()
	if img == null:
		_tex_cache[path] = null
		return null
	if img.is_compressed():
		img.decompress()
	_solidify_image(img)
	var t := ImageTexture.create_from_image(img)
	_tex_cache[path] = t
	return t

static func _solidify_image(img: Image) -> void:
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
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
	for p in tex_paths():
		load_tex(p)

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
	"2M": {"dmg": 34, "hs": 7, "adv_h": 3, "adv_b": -1, "push": 4, "rank": 2},
	"5K": {"dmg": 40, "hs": 8, "adv_h": 2, "adv_b": -1, "push": 6, "rank": 2},
	"5Kf": {"dmg": 46, "hs": 8, "adv_h": 2, "adv_b": -1, "push": 6, "rank": 2},
	"2K": {"dmg": 44, "hs": 9, "adv_h": 0, "adv_b": -4, "push": 6, "kd": true, "rank": 2},
	"5H": {"dmg": 66, "hs": 11, "adv_h": 2, "adv_b": -3, "push": 8, "heavy": true, "rank": 3},
	"5Hf": {"dmg": 72, "hs": 11, "adv_h": 1, "adv_b": -3, "push": 8, "heavy": true, "rank": 3},
	"2H": {"dmg": 60, "hs": 11, "adv_h": 0, "adv_b": -5, "push": 5, "launch": 1800, "heavy": true, "rank": 3},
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

func _hitbox_for(clip: String, lo: int, hi: int, kind: String) -> Array:
	# Body-to-fist, not fist-only. Using only "front" started the box at the glove
	# and missed anyone standing in the space between the two fighters.
	var reach := 150.0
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
	var x2 := maxf(reach + 18.0, 160.0) * sc
	y2 = maxf(y2, 170.0)
	return [x1, y1, x2, y2]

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
	var hb := _hitbox_for(clip, lo, hi, kind) if active > 0 else [0.0, 0.0, 0.0, 0.0]
	if props.get("tier", "normal") == "normal" and active > 0:
		if props.get("air", false):
			hb[0] = minf(float(hb[0]), -20.0)
			hb[1] = minf(float(hb[1]), -90.0)
			hb[3] = maxf(float(hb[3]), 160.0)
		# keep a cape from becoming a fullscreen poke, but never open a hole next to the body
		hb[2] = minf(maxf(float(hb[2]), 160.0), 340.0)
		hb[0] = minf(float(hb[0]), 12.0)
	if props.get("tier", "normal") != "normal" and active > 0 and kind in ["strike", "rising", "grab", "dash", "divekick", "chase"]:
		# specials / supers / finishers must reach well past touching range (they also home in, see fighter.gd)
		var mins := {"regular": 270.0, "style": 280.0, "super": 340.0, "finisher": 420.0}
		var need: float = float(mins.get(String(props.get("tier", "regular")), 270.0))
		hb[2] = maxf(float(hb[2]), need)
		hb[0] = minf(float(hb[0]), 30.0)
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
		"next": null, "req_hit": false, "style": false,
		"sound": clip_sound(clip),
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
	if not bool(m["piece"]) or n < 3:
		return cel_scaled(clip, t, int(m["total"]))
	var lo: int = int(m["cels"][0])
	var hi: int = int(m["cels"][1])
	var su := int(m["startup"])
	var ac := maxi(int(m["active"]), 1)
	if t < su:
		return clampi(int(float(t) * float(lo) / float(maxi(su, 1))), 0, maxi(lo - 1, 0)) if lo > 0 else 0
	if t < su + ac:
		return clampi(lo + int(float(t - su) * float(hi - lo + 1) / float(ac)), lo, hi)
	var rc := maxi(int(m["total"]) - su - ac, 1)
	var rest := n - 1 - hi
	if rest <= 0:
		return n - 1
	return clampi(hi + 1 + int(float(t - su - ac) * float(rest) / float(rc)), hi + 1, n - 1)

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
		p["level"] = String(n["level"])
		p["air"] = bool(n["air"])
		var m := _make_move(String(n["clip"]), slot, int(n["startup"]), int(n["active"]), int(n["recovery"]), p,
			n["cels"])
		normals[slot] = m
	_fill_missing_normals()
	# blink (back + M): the pack's generic teleport clip
	if clips.has("teleport"):
		var tc := clip_total("teleport")
		blink_move = _make_move("teleport", "Blink", 8, 0, maxi(tc - 8, 14), {"kind": "teleport", "tier": "blink",
			"cost": 250, "tele_at": 8})
	if clips.has("counter_parry"):
		parry_move = _make_move("counter_parry", "Parry", 1, 12, 20, {"kind": "parry", "tier": "parry"})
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
	var ncel := clip_cels(clip)
	var lo := mini(1, maxi(ncel - 1, 0))
	var hi := mini(lo + 1, maxi(ncel - 1, 0))
	normals[slot] = _make_move(clip, slot, su, ac, rc, p, [lo, hi])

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
	_fill_normal("2M", ["crouch_heavy", "crouch_light", "low_sweep"], used, 5, 4, 10, false, "low")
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
				p["launch"] = 2300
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
		"finisher":
			p["dmg"] = 420
			p["hs"] = 26
			p["kd"] = true
			p["cost"] = 3000
			p["heavy"] = true
			p["push"] = 14
			p["adv_b"] = -10
	if kind == "grab":
		p["unblockable"] = true
	if kind == "buff" or kind == "parry":
		p["dmg"] = 0
	var m := _make_move(clip, String(s["name"]), int(s["startup"]), int(s["active"]), int(s["recovery"]), p)
	m["fx"] = _pick_fx(clip, kind)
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
		# dashes / fades in the middle of a Y string ate the rest of the hits
		if kind == "teleport" or kind == "parry":
			continue
		if kind == "projectile" or kind == "grab":
			seg["kind"] = "strike"
		seg["tier"] = "style"
		seg["style"] = true
		seg["cost"] = int(st.get("cost", 500)) if segs.is_empty() else 0
		seg["air_only"] = false
		seg["unblockable"] = false
		seg["dmg"] = [46, 54, 96][mini(segs.size(), 2)]
		seg["hs"] = 9 if i < steps.size() - 1 else 14
		seg["adv_h"] = 16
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
		if clip.find(k) >= 0 or k.find(clip) >= 0:
			return k
	if kind == "projectile":
		for k in fx.keys():
			if k.find("projectile") >= 0:
				return k
	return ""
