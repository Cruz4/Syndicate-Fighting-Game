class_name CpuBrain
extends RefCounted
## Opponent AI.  It only produces input masks, exactly like a human, so every move
## (motions, chains, cancels) goes through the same parser.  Range decisions use the real
## hitboxes (Fighter.would_hit), so it never throws attacks that cannot reach.

var rng := RandomNumberGenerator.new()
var queue: Array = []
var plan: Array = []       # follow-up button masks pressed as the string connects
var cool := 0
var cancel_cool := 0
const DIFF_NAMES := ["EASY", "NORM", "HARD", "HARDCODE", "GOD", "TRAINED"]
const DIFF_LEVELS := [0.32, 0.55, 0.78, 1.85, 2.85, -1.0]
const DIFF_CHIPS := ["EASY", "NORM", "HARD", "H.CODE", "GOD", "TRAIN"]
const GOD_INDEX := 4
const TRAINED_LEVEL := -1.0

static func clamp_diff(i: int) -> int:
	return clampi(i, 0, DIFF_NAMES.size() - 1)

static func level_for(i: int) -> float:
	return float(DIFF_LEVELS[clamp_diff(i)])

static func name_for(i: int) -> String:
	return String(DIFF_NAMES[clamp_diff(i)])

static func chip_for(i: int) -> String:
	return String(DIFF_CHIPS[clamp_diff(i)])

static func name_for_level(lv: float) -> String:
	if is_trained(lv):
		return "TRAINED"
	var best := 0
	var dist := 99.0
	for i in range(DIFF_LEVELS.size()):
		if is_trained(float(DIFF_LEVELS[i])):
			continue
		var d := absf(lv - float(DIFF_LEVELS[i]))
		if d < dist:
			dist = d
			best = i
	return name_for(best)

static func is_trained(lv: float) -> bool:
	return lv < 0.0

var level := 0.55          # 0..1: reaction / aggression
var showcase := false      # title-menu demo: throw specials, not just pokes
var block_until := 0
var block_low := false
var charge_left := 0
var foot_intent := ""
var foot_left := 0
var mode := 1              # 1 = fight, 2 = stand still, 3 = crouch, 4 = block everything, 5 = ghost
var ghost: StyleGhost = null
var ghost_wait := 0
var ghost_link := false
var ghost_burst := false
var ghost_prev := ""
var ghost_pulse := false
var ghost_air_n := 0
var ghost_jc := false
var ghost_last_sp := ""

const POKES := ["5H", "5K", "2K", "5L", "2L", "2H"]

func _init(seed_value: int = 1234) -> void:
	rng.seed = seed_value

static func dmask(d: int, facing: int) -> int:
	var fw := Inp.RIGHT if facing > 0 else Inp.LEFT
	var bk := Inp.LEFT if facing > 0 else Inp.RIGHT
	var m := 0
	match d:
		1: m = Inp.DOWN | bk
		2: m = Inp.DOWN
		3: m = Inp.DOWN | fw
		4: m = bk
		6: m = fw
		7: m = Inp.UP | bk
		8: m = Inp.UP
		9: m = Inp.UP | fw
	return m

## Expand a command string ("236K", "66M", "236236L") into per-tick masks.
func macro(cmd: String, facing: int) -> Array:
	var pc := Inp.parse_command(cmd)
	var mot: PackedInt32Array = pc[0]
	var btn := String(pc[1])
	var out := []
	var bit := int(Inp.BUTTON_BIT.get(btn, 16))
	if mot.size() == 2 and mot[0] == mot[1]:
		out.append(dmask(mot[0], facing))
		out.append(dmask(mot[0], facing))
		out.append(0)
		out.append(0)
		out.append(dmask(mot[0], facing))
		out.append(dmask(mot[0], facing) | bit)
		out.append(bit)
		return out
	for d in mot:
		out.append(dmask(d, facing))
		out.append(dmask(d, facing))
	if out.size() > 0:
		out[out.size() - 1] = out[out.size() - 1] | bit
	out.append(bit)
	out.append(0)
	return out

func _push(arr: Array) -> void:
	for m in arr:
		queue.append(m)

## Input masks that perform normal `slot` from neutral.
func normal_masks(slot: String) -> Array:
	match slot:
		"5L": return [Inp.BL, 0]
		"5H": return [Inp.BH, 0]
		"5K": return [Inp.BK, 0]
		"2L": return [Inp.DOWN, Inp.DOWN | Inp.BL, Inp.DOWN]
		"2K": return [Inp.DOWN, Inp.DOWN | Inp.BK, Inp.DOWN]
		"2H": return [Inp.DOWN, Inp.DOWN | Inp.BH, Inp.DOWN]
		"2M": return [Inp.DOWN, Inp.DOWN | Inp.BM, Inp.DOWN]
	return [0]

# ----------------------------------------------------------------------------------------------
## 0 none, 1 stand-guard threat, 2 low threat, 3 aerial / overhead (stand guard)
func _threat(me: Fighter, opp: Fighter, sim: MatchSim, dist: float) -> int:
	# GOD looks earlier than Hardcode. The hitbox check stays the real swing.
	var see := 26 if _apex() else (16 if _brutal() else 10)
	var pad := 28.0 if _apex() else (48.0 if _brutal() else 90.0)
	var proj_r := 640.0 if _apex() else (480.0 if _brutal() else 320.0)
	var jump_r := 420.0 if _apex() else (340.0 if _brutal() else 260.0)
	# A cocked B is a freeze, not a swing. Blocking it for the whole charge is how they look scared.
	if opp.heavy_cocked:
		return 0
	if opp.state == Fighter.S_ATTACK and opp.move != null and bool(opp.move.get("guard_break", false)):
		return 0
	if opp.state == Fighter.S_ATTACK and opp.move != null and int(opp.move["active"]) > 0:
		var mv: Dictionary = opp.move
		var s := int(mv["startup"])
		if opp.move_tick >= s - see and opp.move_tick < s + int(mv["active"]) and String(mv["kind"]) != "parry":
			var reach := opp.rect_for(mv).grow(pad)
			if reach.intersects(me.hurt_rect()):
				if opp.y > 0 or bool(mv["air"]):
					return 3
				return 2 if String(mv["level"]) == "low" else 1
	for p in sim.projs:
		if int(p["owner"]) != me.idx:
			var pdx := float(p["x"]) / 100.0 - me.px()
			if absf(pdx) < proj_r and signf(pdx) == signf(float(me.facing)):
				return 1
	if opp.y > 0 and dist < jump_r:
		return 3
	return 0

func _best_poke(me: Fighter, opp: Fighter) -> String:
	var ok := []
	for s in POKES:
		if me.def.normals.has(s) and me.would_hit(me.def.normals[s], opp):
			ok.append(s)
	if ok.is_empty():
		return ""
	if _agg() > 0.45 and rng.randf() < _agg():
		return String(ok[0])
	return String(ok[rng.randi() % ok.size()])

func _god() -> bool:
	return mode == 5 or level >= 1.12

## Hardcode. Same walk, dash, jump, and charge as everyone else. Harder because the
## choices are earlier and meaner, not because a movement got turned off.
func _brutal() -> bool:
	return mode == 5 or level >= 1.55

## GOD. Confirms every hit, spends meter, and does not hand the turn back.
## Sparring (mode 5) fights at this pace. Its own difficulty chip is left alone.
func _apex() -> bool:
	return mode == 5 or level >= 2.4

## 0 at the old versus pace, 1 when the CPU is trying to win.
func _agg() -> float:
	if _god():
		return 1.0
	return clampf((level - 0.5) / 0.5, 0.0, 1.0)

func _reach(me: Fighter) -> float:
	var r := 0.0
	for s in ["5L", "5K", "5H"]:
		if me.def.normals.has(s):
			r = maxf(r, float(me.def.normals[s]["hitbox"][2]))
	return r

func next_input(me: Fighter, opp: Fighter, sim: MatchSim) -> int:
	if mode == 2:
		return 0
	if mode == 3:
		return Inp.DOWN
	var dist := absf(opp.px() - me.px())
	if (_apex() or _brutal()) and opp.is_throw_startup() and me._throw_in_range(opp):
		return Inp.BL | Inp.BK
	if mode == 4:
		var th := _threat(me, opp, sim, dist)
		return me.back_bit() | (Inp.DOWN if th == 2 and me.y <= 0 else 0)
	if mode == 1 or mode == 5:
		var cock := _answer_cocked_heavy(me, opp)
		if cock >= 0:
			return cock
	if mode == 5 or is_trained(level):
		var ghost_in := _ghost_input(me, opp, sim)
		if ghost_in >= 0:
			return ghost_in
	if queue.size() > 0:
		return int(queue.pop_front())
	if sim.phase != MatchSim.PH_FIGHT:
		return 0
	var f := me.facing
	var fw := me.fwd_bit()
	var bk := me.back_bit()

	# ---- defend
	var thr := _threat(me, opp, sim, dist)
	var guard_odds := 1.0 if _brutal() else (0.995 if _god() else lerpf(0.30 + 0.55 * level, 0.97, _agg()))
	if thr > 0 and me.can_guard() and rng.randf() < guard_odds:
		block_until = sim.tick + (8 if _apex() else (24 if _brutal() else (28 if _god() else (18 if _agg() > 0.5 else 12))))
		block_low = thr == 2 and me.y <= 0
	if sim.tick < block_until and me.can_guard():
		return bk | (Inp.DOWN if block_low else 0)
	var st := me.state
	if st == Fighter.S_BLOCK:
		return bk | (Inp.DOWN if me.block_crouch else 0)
	if st == Fighter.S_HIT and me.surge_ready and me.meter >= 2000 and me.combo_hits >= 2 \
			and me.hit_tick == 4 \
			and rng.randf() < (1.0 if _apex() else (0.9 if _brutal() else lerpf(0.0, 0.55, _agg()))) \
			and (_brutal() or _agg() > 0.45):
		return Inp.PARRY
	if st == Fighter.S_WAKE and _agg() > 0.35:
		return bk
	if st == Fighter.S_HIT or st == Fighter.S_FALL or st == Fighter.S_DOWN or st == Fighter.S_WAKE:
		return 0
	if st == Fighter.S_ATTACK:
		return _followup(me, opp, dist, f)
	if st == Fighter.S_CHARGE:
		charge_left -= 1
		if charge_left > 0 and thr == 0:
			return Inp.CHARGE
		return 0
	if st == Fighter.S_AIR and _brutal():
		return _brutal_air(me, opp, dist, f)
	if st == Fighter.S_AIR:
		if not me.air_dash_used and rng.randf() < 0.14:
			if dist > 260.0:
				return Inp.DASH
			if dist < 180.0:
				return Inp.DASH | bk
		if me.air_actions < Fighter.MAX_AIR_ACTIONS and dist < 360.0 and rng.randf() < (0.34 if showcase else 0.18):
			if showcase and rng.randf() < 0.45:
				var air_sp := _pick_special(me, dist, "air")
				if air_sp != "":
					_push(macro(air_sp, f))
					return 0
			var pick := rng.randi() % 4
			return [Inp.BL, Inp.BM, Inp.BH, Inp.BK][pick] | fw
		return fw if dist > 300.0 else 0
	if st == Fighter.S_RUN:
		var b := _best_poke(me, opp)
		if b != "":
			plan = [Inp.BL, Inp.BH]
			return Inp.BL
		return fw
	if not me.is_neutral():
		return 0
	var class_act := _class_act(me, opp, dist, f)
	if class_act >= 0 and rng.randf() < (0.18 if _apex() else (0.42 if _brutal() else 0.74)):
		return class_act
	if _brutal():
		return _brutal_neutral(me, opp, dist, f)

	# ---- anti-air
	if opp.y > 0 and dist < 300.0:
		for m in me.def.specials:
			if String(m["kind"]) == "rising" and String(m["tier"]) == "regular" and rng.randf() < (0.82 if showcase else lerpf(0.55, 0.94, _agg())):
				_push(macro(String(m["command"]), f))
				return 0
		if not showcase:
			return bk | Inp.DOWN

	# ---- whiff punish
	var best := _best_poke(me, opp)
	if opp.state == Fighter.S_ATTACK and opp.move != null and opp.move_tick >= int(opp.move["startup"]) + int(opp.move["active"]) \
			and best != "" and me.def.normals.has("5H"):
		plan = [Inp.BL]
		_push(normal_masks("5H"))
		return 0

	cool -= 1
	if best != "":
		if cool > 0:
			return 0
		var idle_hi := 1 if _brutal() else (3 if _god() else (10 if showcase else int(lerpf(16.0, 5.0, _agg()))))
		cool = rng.randi_range(0 if _god() else (2 if _agg() > 0.5 else 4), maxi(idle_hi, 1)) - int(level * 6.0)
		if (showcase or _agg() > 0.35) and rng.randf() < lerpf(0.12, 0.5, maxf(_agg(), 0.42 if showcase else 0.0)):
			var close_sp := _pick_special(me, dist, "close")
			if close_sp == "":
				close_sp = _pick_special(me, dist, "mid")
			if close_sp != "":
				_push(macro(close_sp, f))
				return 0
		return _start_attack(me, opp, f, best)

	# ---- out of range: approach / zone
	var reach := _reach(me)
	var gap := dist - reach
	if gap > 380.0:
		var r := rng.randf()
		if r < 0.10 and _agg() < 0.65 and me.meter < 2400 and charge_left <= 0 and thr == 0 and dist > 520.0:
			charge_left = rng.randi_range(45, 120)
			return Inp.CHARGE
		if r < (0.58 if showcase else lerpf(0.40, 0.72, _agg())):
			var sp := _pick_special(me, dist, "far")
			if sp != "":
				_push(macro(sp, f))
				return 0
		# sprint in: tap, release, hold forward
		var run := [fw, 0, fw]
		for i in range(rng.randi_range(18, 34)):
			run.append(fw)
		_push(run)
		return 0
	if gap > 90.0:
		if _agg() > 0.55 and rng.randf() < 0.5:
			_push([fw, 0, fw | Inp.DASH])
			return fw
		if rng.randf() < (0.36 if showcase else lerpf(0.10, 0.46, _agg())):
			var sp2 := _pick_special(me, dist, "mid")
			if sp2 != "":
				_push(macro(sp2, f))
				return 0
		if rng.randf() < 0.07:
			_push([Inp.UP | fw, Inp.UP | fw, fw, fw, fw, fw, fw, fw, fw, fw, fw, fw, fw, fw, fw, fw, Inp.BH])
			return Inp.UP | fw
		return fw
	# just outside reach: bait with small steps
	var r2 := rng.randf()
	if r2 < 0.55:
		return fw
	if r2 < 0.80:
		return 0
	return bk

## -1 means the class has nothing to say this frame. Otherwise an input mask.
func _class_act(me: Fighter, opp: Fighter, dist: float, f: int) -> int:
	var cls := FighterDef.class_of_def(me.def)
	if cls == "":
		return -1
	var fw := me.fwd_bit()
	var bk := me.back_bit()
	var reach := _reach(me)
	var gap := dist - reach
	match cls:
		"Zoner", "Trapper":
			if gap < 70.0:
				return bk
			if rng.randf() < 0.62:
				var far := _pick_special(me, dist, "far")
				if far == "":
					far = _pick_special(me, dist, "mid")
				if far != "":
					_push(macro(far, f))
					return 0
			return -1
		"Grappler":
			if opp.y <= 0 and dist < Fighter.THROW_RANGE * me._kitf("throw_range") and rng.randf() < 0.46:
				return Inp.BL | Inp.BK
			if gap > 10.0:
				return fw
		"Mixup":
			if opp.y <= 0 and dist < Fighter.THROW_RANGE * me._kitf("throw_range") and rng.randf() < 0.34:
				return Inp.BL | Inp.BK
			if gap > 30.0 and rng.randf() < 0.4:
				return fw
		"Rushdown", "Pressure", "Rekka":
			if gap > 16.0:
				if rng.randf() < 0.5:
					_push([fw, 0, fw | Inp.DASH])
					return fw
				return fw
		"Juggernaut":
			if gap > 24.0:
				return fw
		"Sentinel":
			if gap < 8.0:
				return bk
			if gap > 150.0:
				return fw
		"Counter", "Predictive":
			if opp.state == Fighter.S_ATTACK and opp.move != null and gap < 130.0 \
					and opp.move_tick < int(opp.move["startup"]) + 4:
				return bk
	return -1

func _commit_foot(kind: String, frames: int, me: Fighter) -> int:
	foot_intent = kind
	foot_left = frames
	return _foot_mask(me)

func _foot_mask(me: Fighter) -> int:
	var fw := me.fwd_bit()
	var bk := me.back_bit()
	match foot_intent:
		"back":
			return bk
		"fwd":
			return fw
		"still":
			return 0
		"dash":
			if foot_left == 8:
				return 0
			return fw
	return 0

## Air uses the same hop, air-dash, and buttons. Back-dash when the jump was too deep.
func _brutal_air(me: Fighter, opp: Fighter, dist: float, f: int) -> int:
	var fw := me.fwd_bit()
	var bk := me.back_bit()
	if not me.air_dash_used:
		if dist < 150.0 and opp.y <= 0:
			return Inp.DASH | bk
		if dist > 340.0:
			return Inp.DASH
	if opp.y > 0 and dist < 320.0 and me.air_actions < Fighter.MAX_AIR_ACTIONS:
		var air_sp := _pick_special(me, dist, "air")
		if air_sp != "":
			_push(macro(air_sp, f))
			return 0
		return Inp.BH | fw
	if dist < 320.0 and me.air_actions < Fighter.MAX_AIR_ACTIONS and opp.y <= 40.0:
		return Inp.BK | fw
	if dist > 260.0:
		return fw
	return 0

## Hardcode on the ground. Walks in, walks out, dashes, and charges. God skips the walks that give a turn away.
func _brutal_neutral(me: Fighter, opp: Fighter, dist: float, f: int) -> int:
	var fw := me.fwd_bit()
	var reach := _reach(me)
	var gap := dist - reach
	var punish := ""
	if opp.state == Fighter.S_ATTACK and opp.move != null \
			and opp.move_tick >= int(opp.move["startup"]) + int(opp.move["active"]):
		punish = _best_poke(me, opp)
	var jump_in := opp.y > 0 and dist < 340.0
	if foot_left > 0 and punish == "" and not jump_in:
		foot_left -= 1
		return _foot_mask(me)
	foot_left = 0
	foot_intent = ""
	if jump_in:
		for m in me.def.specials:
			if String(m["kind"]) == "rising" and String(m["tier"]) == "regular":
				_push(macro(String(m["command"]), f))
				return 0
		if me.def.normals.has("2H") and dist < reach + 80.0:
			_push(normal_masks("2H"))
			return 0
		return _commit_foot("back", 8, me)
	if punish != "":
		plan = [Inp.BL, Inp.BH]
		_push(normal_masks(punish))
		return 0
	if opp.state == Fighter.S_ATTACK and opp.move != null and opp.move_tick < int(opp.move["startup"]):
		var theirs := _reach(opp)
		if dist > theirs - 10.0 and dist < theirs + 120.0:
			return _commit_foot("back", maxi(6, int(opp.move["startup"]) - opp.move_tick), me)
	if opp.state == Fighter.S_WAKE or (opp.state == Fighter.S_DOWN and not opp.is_ko and opp.down_ticks <= 22):
		if opp.state == Fighter.S_WAKE and opp.state_tick >= opp.wake_invuln_frames and dist < Fighter.THROW_RANGE and rng.randf() < 0.55:
			return Inp.BL | Inp.BK
		if dist < 260.0 and me.def.normals.has("2L"):
			plan = [Inp.BH]
			_push(normal_masks("2L"))
			return 0
		if gap > 160.0 and opp.state == Fighter.S_DOWN:
			var run := [fw, 0, fw]
			for i in range(10):
				run.append(fw)
			_push(run)
			return 0
		return _commit_foot("fwd", 10, me)
	if opp.state == Fighter.S_BLOCK and me.y <= 0 and dist < Fighter.THROW_RANGE:
		var mix := rng.randf()
		if mix < 0.34:
			return Inp.BL | Inp.BK
		if mix < 0.62:
			var low := _best_poke(me, opp)
			if low != "":
				plan = [Inp.BH]
				_push(normal_masks(low))
				return 0
		return _commit_foot("back", rng.randi_range(8, 14), me)
	if me.meter >= 3000 and dist < reach + 80.0:
		var fin := _pick_finisher(me)
		if fin != "":
			_push(macro(fin, f))
			return 0
	if me.meter >= 1000 and dist < reach + 40.0 and rng.randf() < 0.45:
		var sup := _pick_super(me)
		if sup != "":
			_push(macro(sup, f))
			return 0
	var best := _best_poke(me, opp)
	if best != "" and opp.state != Fighter.S_ATTACK:
		if me.def.style_move != null and me.meter >= 9 and rng.randf() < 0.28:
			return Inp.STYLE
		plan = [Inp.BL, Inp.BH]
		if me.def.normals.has("5L") and rng.randf() < 0.65:
			return Inp.BL
		_push(normal_masks(best))
		return 0
	if gap > 420.0:
		if not _apex() and me.meter < 2200 and opp.is_neutral() and charge_left <= 0 and rng.randf() < 0.16:
			charge_left = rng.randi_range(40, 90)
			return Inp.CHARGE
		if rng.randf() < 0.42:
			var far := _pick_special(me, dist, "far")
			if far != "":
				_push(macro(far, f))
				return 0
		if rng.randf() < 0.22 and opp.is_neutral():
			var dash_in := [fw, 0, fw]
			for i in range(rng.randi_range(12, 22)):
				dash_in.append(fw)
			_push(dash_in)
			return 0
		return _commit_foot("fwd", rng.randi_range(10, 18), me)
	if gap > 70.0:
		var step := rng.randf()
		if not _apex() and step < 0.24:
			return _commit_foot("back", rng.randi_range(6, 12), me)
		if step < (0.62 if _apex() else 0.4) and opp.is_neutral():
			_push([fw, 0, fw | Inp.DASH])
			return fw
		if step < (0.84 if _apex() else 0.55):
			var mid := _pick_special(me, dist, "mid")
			if mid != "":
				_push(macro(mid, f))
				return 0
		return _commit_foot("fwd", rng.randi_range(6, 12), me)
	if not _apex() and rng.randf() < 0.38:
		return _commit_foot("back", rng.randi_range(5, 10), me)
	if not _apex() and rng.randf() < 0.2:
		return _commit_foot("still", rng.randi_range(4, 8), me)
	if _apex() and me.meter >= 1000 and rng.randf() < 0.55:
		var fin := _pick_finisher(me) if me.meter >= 3000 else ""
		if fin == "":
			fin = _pick_super(me)
		if fin != "":
			_push(macro(fin, f))
			return 0
	return _commit_foot("fwd", rng.randi_range(4, 8), me)

func _start_attack(me: Fighter, opp: Fighter, f: int, best: String) -> int:
	var r := rng.randf()
	var def := me.def
	var super_odds := 0.28 if showcase else lerpf(0.20, 0.42, _agg())
	if me.meter >= 3000 and r < (0.16 if showcase else 0.10):
		var sp0 := _pick_finisher(me)
		if sp0 != "":
			_push(macro(sp0, f))
			return 0
	if me.meter >= 1000 and r < super_odds:
		var sp1 := _pick_super(me)
		if sp1 != "":
			_push(macro(sp1, f))
			return 0
	if def.style_move != null and me.meter >= 9 and r < (0.40 if showcase else lerpf(0.32, 0.58, _agg())):
		return Inp.STYLE
	if showcase and r < 0.48:
		var spx := _pick_special(me, 0.0, "close")
		if spx == "":
			spx = _pick_special(me, absf(opp.px() - me.px()), "mid")
		if spx != "":
			_push(macro(spx, f))
			return 0
	if r < 0.55 and def.normals.has("5L"):
		# light string: 5L > 5L2 > 5L3 / 5H
		var variants := [[Inp.BL, Inp.BL], [Inp.BL, Inp.BL, Inp.BH], [Inp.BL, Inp.BK, Inp.BH], [Inp.BL, Inp.BH]]
		plan = variants[rng.randi() % variants.size()]
		return Inp.BL
	if r < 0.68 and def.normals.has("2L"):
		plan = [Inp.BL, Inp.BH]
		_push(normal_masks("2L"))
		return 0
	if r < 0.80:
		plan = [Inp.BH]
		_push(normal_masks(best))
		return 0
	if r < 0.90:
		var sp := _pick_special(me, 0.0, "close")
		if sp != "":
			_push(macro(sp, f))
			return 0
	plan = []
	_push(normal_masks(best))
	return 0

## While our attack is in progress: press the next link of the string, or cancel into a special.
func _followup(me: Fighter, opp: Fighter, dist: float, f: int) -> int:
	if me.move == null:
		return 0
	if me.move_hit and mode == 5 and String(me.move["tier"]) == "normal":
		var depth := maxi(opp.combo_hits, me.chain_depth)
		if depth >= 8 and me.meter >= 1000:
			var dump := ""
			if depth >= 14 and me.meter >= 3000:
				var fin := _pick_finisher(me)
				if fin != "" and _ghost_kind(me, fin) != "teleport" and _ghost_kind(me, fin) != "grab":
					dump = fin
			if dump == "":
				dump = _pick_super(me)
			if dump == "" or _ghost_kind(me, dump) == "teleport" or _ghost_kind(me, dump) == "grab":
				dump = _pick_special(me, dist, "close")
			if dump != "":
				ghost_last_sp = dump
				plan.clear()
				_push(macro(dump, f))
				return 0
	if me.move_hit and String(me.move["tier"]) == "style":
		var since := me.move_tick - me.move_confirm
		if since == Fighter.STYLE_FOLLOW_FROM + 2 and me.move.get("next") != null and rng.randf() < (1.0 if _apex() else (0.72 if showcase else lerpf(0.45, 0.94, _agg()))):
			return Inp.STYLE
		if since == Fighter.STYLE_FOLLOW_FROM + 4 and me.y > 0 and mode != 5 and rng.randf() < 0.22:
			return Inp.BL | Inp.BK
		return 0
	if me.move_hit and String(me.move["tier"]) == "normal":
		if not plan.is_empty():
			if rng.randf() < (1.0 if _brutal() else (0.99 if _god() else lerpf(0.7, 0.96, _agg()))):
				return int(plan.pop_front())
			return 0
		cancel_cool -= 1
		if cancel_cool <= 0 and rng.randf() < (1.0 if _apex() else (0.98 if _brutal() else (0.72 if showcase else lerpf(0.5, 0.88, _agg())))):
			cancel_cool = 0 if _apex() else (1 if _brutal() else (12 if showcase else int(lerpf(20.0, 6.0, _agg()))))
			var d := me.def
			if me.meter >= 1000 and rng.randf() < (0.7 if _apex() else 0.3):
				var s1 := _pick_super(me)
				if s1 != "":
					_push(macro(s1, f))
					return 0
			if d.style_move != null and me.meter >= 9 and rng.randf() < 0.3:
				return Inp.STYLE
			var sp := _pick_special(me, dist, "close")
			if sp != "":
				_push(macro(sp, f))
				return 0
	elif not me.move_hit:
		plan = []
	return 0

func _pick_special(me: Fighter, dist: float, where: String) -> String:
	var cand := []
	for m in me.def.specials:
		if String(m["tier"]) != "regular":
			continue
		var air_only := bool(m.get("air_only", false))
		if air_only and where != "air":
			continue
		if not air_only and where == "air":
			if not bool(m.get("air", false)) and String(m.get("kind", "")) != "divekick":
				continue
		var cmd := String(m.get("command", ""))
		if not _special_ready(me, cmd):
			continue
		var k := String(m["kind"])
		# Sparring was living on teleport into an air grab. Those are off the autopilot.
		if mode == 5 and (k == "teleport" or k == "grab"):
			continue
		var ok := false
		match where:
			"close":
				ok = k == "strike" or k == "rising" or k == "dash" or k == "grab" or k == "teleport" or k == "divekick"
			"mid":
				ok = k == "projectile" or k == "dash" or k == "teleport" or k == "divekick" or k == "strike"
			"far":
				ok = k == "projectile" or k == "teleport" or k == "buff"
			"air":
				ok = k == "divekick" or bool(m.get("air", false)) or air_only
		if not ok:
			continue
		if where == "close" and (k == "strike" or k == "rising" or k == "grab") and not showcase \
				and not me.would_hit(m, me.sim.fighters[1 - me.idx]):
			continue
		cand.append(cmd)
	if cand.is_empty():
		return ""
	return cand[rng.randi() % cand.size()]

func _ghost_kind(me: Fighter, cmd: String) -> String:
	for m in me.def.specials:
		if String(m.get("command", "")) == cmd:
			return String(m.get("kind", ""))
	return ""

## Combo dump. Strike / rising / dash only — teleport is an approach, not an ender.
func _ghost_pick(me: Fighter, where: String, allow_tp: bool) -> String:
	var cand: Array = []
	var reuse: Array = []
	for m in me.def.specials:
		if String(m["tier"]) != "regular":
			continue
		var air_only := bool(m.get("air_only", false))
		if air_only and where != "air":
			continue
		if not air_only and where == "air":
			if not bool(m.get("air", false)) and String(m.get("kind", "")) != "divekick":
				continue
		var cmd := String(m.get("command", ""))
		if not _special_ready(me, cmd):
			continue
		var k := String(m["kind"])
		if k == "teleport" and not allow_tp:
			continue
		var ok := false
		match where:
			"close":
				ok = k == "strike" or k == "rising" or k == "dash" or k == "divekick"
			"mid":
				ok = k == "projectile" or k == "dash" or k == "strike"
			"far":
				ok = k == "projectile" or k == "dash" or (k == "teleport" and allow_tp)
			"air":
				ok = k == "divekick" or bool(m.get("air", false)) or air_only
		if not ok:
			continue
		if cmd == ghost_last_sp:
			reuse.append(cmd)
			continue
		cand.append(cmd)
	if cand.is_empty():
		cand = reuse
	if cand.is_empty():
		return ""
	return String(cand[rng.randi() % cand.size()])

func _ghost_fire(me: Fighter, cmd: String) -> int:
	if cmd == "":
		return -1
	ghost_last_sp = cmd
	_push(macro(cmd, me.facing))
	if queue.size() > 0:
		return int(queue.pop_front())
	return 0

func _ghost_bar(me: Fighter, need: int) -> bool:
	if me.sim != null and me.sim.infinite_meter:
		return true
	return me.meter >= need

func _pick_super(me: Fighter) -> String:
	var cand := []
	for m in me.def.specials:
		var sk := String(m["kind"])
		if not _ghost_bar(me, 1000):
			break
		if String(m["tier"]) == "super" and sk != "buff" and sk != "copy":
			cand.append(String(m["command"]))
		elif sk == "copy" and me.def.id == me.form_base_id:
			cand.append(String(m["command"]))
	if cand.is_empty():
		return ""
	return cand[rng.randi() % cand.size()]

## Human sparring partner. Long confirms, meter dumps, and it actually defends.
func _ghost_input(me: Fighter, opp: Fighter, sim: MatchSim) -> int:
	if queue.size() > 0:
		return int(queue.pop_front())
	if sim.phase != MatchSim.PH_FIGHT:
		return 0
	var st := me.state
	var dist := absf(opp.px() - me.px())
	if st != Fighter.S_HIT and st != Fighter.S_FALL:
		ghost_burst = false
	if st == Fighter.S_HIT or st == Fighter.S_FALL:
		if not ghost_burst and me.hit_tick >= 4 and me.hit_tick <= 12 and me.combo_hits >= 3:
			if me.surge_ready and _ghost_bar(me, 2000):
				ghost_burst = true
				return Inp.PARRY
			if _ghost_bar(me, 1000):
				ghost_burst = true
				return Inp.DASH | Inp.BACKDASH
		return 0
	if st == Fighter.S_BLOCK:
		return me.back_bit() | (Inp.DOWN if me.block_crouch else 0)
	if st == Fighter.S_DOWN or st == Fighter.S_KO or st == Fighter.S_WIN or st == Fighter.S_INTRO:
		return 0
	# Confirms, air, and neutral belong to the god brain. The old script was one route:
	# lights, teleport, jump, air grab.
	if st == Fighter.S_ATTACK or st == Fighter.S_PREJUMP or st == Fighter.S_AIR or st == Fighter.S_AIR_DASH:
		block_until = 0
		return -1
	if st == Fighter.S_DASH or st == Fighter.S_BACKDASH or st == Fighter.S_RUN or st == Fighter.S_CHARGE:
		return -1
	if st == Fighter.S_WAKE and me.state_tick < me.wake_invuln_frames:
		return 0
	if not me.is_neutral() and st != Fighter.S_WAKE and st != Fighter.S_LAND:
		return 0
	var guard := _ghost_guard(me, opp, sim, dist)
	if guard >= 0:
		return guard
	return -1

func _ghost_threat(me: Fighter, opp: Fighter, sim: MatchSim, dist: float) -> int:
	if opp.heavy_cocked:
		return 0
	if opp.state == Fighter.S_ATTACK and opp.move != null and bool(opp.move.get("guard_break", false)):
		return 0
	if opp.state == Fighter.S_ATTACK and opp.move != null:
		var mv: Dictionary = opp.move
		if String(mv.get("kind", "")) == "parry":
			return 0
		var s := int(mv["startup"])
		var a := int(mv["active"])
		if opp.move_tick < s + a:
			if opp.y > 0 or bool(mv.get("air", false)):
				return 3
			return 2 if String(mv.get("level", "")) == "low" else 1
	for p in sim.projs:
		if int(p["owner"]) != me.idx:
			var pdx := float(p["x"]) / 100.0 - me.px()
			if absf(pdx) < 640.0 and signf(pdx) == signf(float(me.facing)):
				return 1
	if opp.y > 0 and dist < 420.0 and opp.vy < 0.0:
		return 3
	return 0

func _ghost_guard(me: Fighter, opp: Fighter, sim: MatchSim, dist: float) -> int:
	var thr := _ghost_threat(me, opp, sim, dist)
	if thr == 0:
		if sim.tick < block_until and me.can_guard():
			return me.back_bit() | (Inp.DOWN if block_low else 0)
		return -1
	block_until = sim.tick + 14
	block_low = thr == 2 and me.y <= 0
	if not me.can_guard():
		if me.is_neutral() or me.state == Fighter.S_LAND:
			return me.back_bit() | Inp.DASH
		return -1
	var imminent := false
	if opp.state == Fighter.S_ATTACK and opp.move != null:
		imminent = opp.move_tick >= int(opp.move["startup"]) - 4
	var can_parry := me.def.parry_move != null and me._parry_meter_ok()
	if imminent and can_parry:
		if thr != 2 and rng.randf() < 0.70:
			return Inp.PARRY
		if thr == 2 and rng.randf() < 0.32:
			return Inp.PARRY
	return me.back_bit() | (Inp.DOWN if block_low else 0)

func _ghost_mash(me: Fighter, sim: MatchSim, hits: int) -> int:
	var bits: Array = [Inp.BL, Inp.BL, Inp.DOWN | Inp.BL, Inp.BK, Inp.BM, Inp.BH, Inp.DOWN | Inp.BM]
	var i := posmod(hits + me.chain_depth + int(sim.tick / 3), bits.size())
	return _ghost_tap(int(bits[i]), sim.tick)

func _ghost_string(me: Fighter, opp: Fighter, sim: MatchSim) -> int:
	if me.move == null:
		return 0
	if me.y > 0:
		return _ghost_air(me, opp, sim)
	if me.move_blocked:
		ghost_jc = false
		return 0
	var hits := maxi(opp.combo_hits, me.chain_depth)
	var tier := String(me.move.get("tier", ""))
	var kind := String(me.move.get("kind", ""))
	var slot := String(me.move.get("slot", ""))
	var launched := int(me.move.get("launch", 0)) > 800 or kind == "rising" or slot == "2M"
	var hung := opp.state == Fighter.S_HIT or opp.state == Fighter.S_FALL or opp.juggle_open()
	if not me.move_hit:
		return _ghost_mash(me, sim, hits)
	if tier == "super" or tier == "finisher":
		if hits >= 20 and tier == "super":
			var fin := _ghost_fire(me, _pick_finisher(me))
			if fin >= 0:
				return fin
		return 0
	if tier == "regular":
		if hits >= 18:
			var fin := _ghost_fire(me, _pick_finisher(me))
			if fin >= 0:
				return fin
		var sup := _ghost_fire(me, _pick_super(me))
		if sup >= 0:
			return sup
		return 0
	if hits >= 20:
		var fin2 := _ghost_fire(me, _pick_finisher(me))
		if fin2 >= 0:
			return fin2
	if hits >= 14:
		var ender := _ghost_fire(me, _ghost_pick(me, "close", false))
		if ender >= 0:
			return ender
		var sup2 := _ghost_fire(me, _pick_super(me))
		if sup2 >= 0:
			return sup2
	if hung and launched and hits >= 8 and hits < 12 and rng.randf() < 0.12:
		return Inp.UP | me.fwd_bit()
	if _ghost_bar(me, 9) and me.def.style_move != null and hits >= 6 and hits < 10 and rng.randf() < 0.16:
		return Inp.STYLE
	return _ghost_mash(me, sim, hits)

func _ghost_air(me: Fighter, opp: Fighter, sim: MatchSim) -> int:
	if me.air_actions >= Fighter.MAX_AIR_ACTIONS and me.state == Fighter.S_AIR:
		return me.fwd_bit() if absf(opp.px() - me.px()) > 160.0 else 0
	var hung := opp.state == Fighter.S_HIT or opp.state == Fighter.S_FALL or opp.juggle_open()
	var hits := opp.combo_hits
	if hung or absf(opp.px() - me.px()) < 320.0:
		if hung and hits >= 10:
			var air_sp := _ghost_fire(me, _ghost_pick(me, "air", false))
			if air_sp >= 0 and _ghost_kind(me, ghost_last_sp) != "grab":
				return air_sp
		return Inp.BH | me.fwd_bit()
	if not me.air_dash_used and absf(opp.px() - me.px()) > 260.0:
		return Inp.DASH
	return me.fwd_bit()

func _ghost_dp(me: Fighter) -> String:
	for m in me.def.specials:
		if String(m.get("kind", "")) != "rising" or String(m.get("tier", "")) != "regular":
			continue
		var cmd := String(m.get("command", ""))
		if _special_ready(me, cmd):
			return cmd
	return ""

func _ghost_tap(bit: int, tick: int) -> int:
	return bit if (tick % 2) == 0 else 0

func _ghost_cancel(me: Fighter, opp: Fighter) -> int:
	return _ghost_string(me, opp, me.sim)

func _queue_habit(me: Fighter, opp: Fighter, act: String) -> bool:
	var fw := me.fwd_bit()
	var bk := me.back_bit()
	var f := me.facing
	if act == "wait":
		ghost_wait = 18
		return true
	if act == "eat":
		return true
	if act == "walkf":
		_push_hold(fw, 14)
		return true
	if act == "walkb":
		_push_hold(bk, 12)
		return true
	if act == "crouch":
		_push_hold(Inp.DOWN, 16)
		return true
	if act == "blockh":
		_push_hold(bk, 18)
		return true
	if act == "blockl":
		_push_hold(bk | Inp.DOWN, 18)
		return true
	if act == "dash":
		_push([fw, 0, fw | Inp.DASH])
		return true
	if act == "run":
		var run := [fw, 0, fw | Inp.DASH]
		for _i in range(18):
			run.append(fw)
		_push(run)
		return true
	if act == "backdash":
		_push([Inp.BACKDASH, 0])
		return true
	if act == "airdash":
		if me.y <= 0 or me.air_dash_used:
			return false
		_push([Inp.DASH, 0])
		return true
	if act == "airback":
		if me.y <= 0 or me.air_dash_used:
			return false
		_push([Inp.DASH | bk, 0])
		return true
	if act == "jump":
		_push([Inp.UP, Inp.UP])
		return true
	if act == "jumpf":
		_push([Inp.UP | fw, Inp.UP | fw])
		return true
	if act == "jumpb":
		_push([Inp.UP | bk, Inp.UP | bk])
		return true
	if act == "charge":
		_push_hold(Inp.CHARGE, 36)
		return true
	if act == "throw":
		_push([Inp.BL | Inp.BK, Inp.BL | Inp.BK])
		return true
	if act == "parry":
		_push([Inp.PARRY])
		return true
	if act == "surge":
		if not me.surge_ready or me.meter < 2000:
			return false
		_push([Inp.PARRY])
		return true
	if act == "style":
		if me.def.style_move == null or me.meter <= 0:
			return false
		_push([Inp.STYLE, Inp.STYLE])
		return true
	if act.begins_with("h:"):
		var held := _hold_mask_for(act.substr(2), me, opp)
		if held < 0:
			return false
		_push_hold(held, 100)
		return true
	if act.begins_with("n:"):
		var masks := _masks_for_normal(act.substr(2), me, opp)
		if masks.is_empty():
			return false
		_push(masks)
		return true
	if act.begins_with("s:"):
		var cmd := _resolve_special(me, act.substr(2))
		if cmd == "":
			return false
		_push(macro(cmd, f))
		return true
	return false

func _passive_habit(act: String) -> bool:
	return act in ["wait", "eat", "walkf", "walkb", "crouch", "blockh", "blockl"]

## -1 when this is not a cocked B. Otherwise the input that answers it.
## A held B freezes them in the windup. Walking back for two seconds is the wrong answer.
## A full charge guard-breaks, so the release is a leave, not a block.
func _answer_cocked_heavy(me: Fighter, opp: Fighter) -> int:
	var cocked := opp.heavy_cocked and opp.state == Fighter.S_ATTACK
	var breaking := opp.state == Fighter.S_ATTACK and opp.move != null and bool(opp.move.get("guard_break", false))
	if not cocked and not breaking:
		return -1
	block_until = 0
	foot_left = 0
	foot_intent = ""
	if not me.is_neutral() and me.state != Fighter.S_LAND and me.state != Fighter.S_RUN and me.state != Fighter.S_CHARGE:
		return -1
	queue.clear()
	plan.clear()
	ghost_wait = 0
	if breaking and not cocked:
		return Inp.BACKDASH if me.y <= 0 else me.back_bit()
	var dist := absf(opp.px() - me.px())
	if me.y <= 0 and opp.y <= 0 and dist < Fighter.THROW_RANGE * me._kitf("throw_range"):
		return Inp.BL | Inp.BK
	for s in ["5L", "2L", "5K", "2K"]:
		if me.def.normals.has(s) and me.would_hit(me.def.normals[s], opp):
			_push(normal_masks(s))
			if queue.size() > 0:
				return int(queue.pop_front())
	if opp.heavy_charge >= 80:
		return Inp.BACKDASH if me.y <= 0 else me.back_bit()
	return me.fwd_bit() | Inp.DASH

func _hold_mask_for(slot: String, me: Fighter, opp: Fighter) -> int:
	if slot == "" or not me.def.normals.has(slot) or me.y > 0:
		return -1
	var dist := absf(opp.px() - me.px())
	if dist > _reach(me) + 220.0:
		return -1
	var letter := ""
	for i in slot.length():
		var c := slot.substr(i, 1)
		if c in "LMHK":
			letter = c
			break
	var bit := int(Inp.BUTTON_BIT.get(letter, 0))
	if bit == 0:
		return -1
	if slot.begins_with("2"):
		return Inp.DOWN | bit
	if slot.begins_with("6"):
		return me.fwd_bit() | bit
	if slot.begins_with("4"):
		return me.back_bit() | bit
	return bit

func _push_hold(mask: int, frames: int) -> void:
	var seq := []
	for _i in range(frames):
		seq.append(mask)
	_push(seq)

func _masks_for_normal(slot: String, me: Fighter, opp: Fighter) -> Array:
	if not me.def.normals.has(slot):
		return []
	var air_slot := slot.begins_with("j")
	if air_slot != (me.y > 0):
		return []
	if me.y <= 0 and not me.would_hit(me.def.normals[slot], opp):
		return []
	var letter := ""
	for i in slot.length():
		var c := slot.substr(i, 1)
		if c in "LMHK":
			letter = c
			break
	var bit := int(Inp.BUTTON_BIT.get(letter, 0))
	if bit == 0:
		return []
	if air_slot:
		return [bit]
	if slot.begins_with("2"):
		return [Inp.DOWN, Inp.DOWN | bit, Inp.DOWN]
	if slot.begins_with("6"):
		var fw := me.fwd_bit()
		return [fw, fw | bit, bit]
	if slot.begins_with("4"):
		var bk := me.back_bit()
		return [bk, bk | bit, bit]
	return [bit]

func _resolve_special(me: Fighter, cmd: String) -> String:
	if _special_ready(me, cmd):
		return cmd
	var mot := ""
	for i in cmd.length():
		var c := cmd.substr(i, 1)
		if c in "123456789":
			mot += c
		else:
			break
	if mot == "":
		return ""
	for m in me.def.specials:
		var other := String(m.get("command", ""))
		if other.begins_with(mot) and _special_ready(me, other):
			return other
	return ""

func _special_ready(me: Fighter, cmd: String) -> bool:
	var air := me.y > 0
	for m in me.def.specials:
		if String(m.get("command", "")) != cmd:
			continue
		if bool(m.get("air_only", false)) != air:
			continue
		if me.sim != null and me.sim.infinite_meter:
			return true
		if me.meter < int(m.get("cost", 0)):
			continue
		return true
	return false

func _pick_finisher(me: Fighter) -> String:
	if not _ghost_bar(me, 3000):
		return ""
	for m in me.def.specials:
		if String(m["tier"]) == "finisher":
			return String(m["command"])
	return ""
