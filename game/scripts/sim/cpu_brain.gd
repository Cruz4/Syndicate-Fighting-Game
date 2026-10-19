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
var level := 0.55          # 0..1: reaction / aggression
var block_until := 0
var block_low := false
var charge_left := 0
var mode := 1              # 1 = fight, 2 = stand still, 3 = crouch, 4 = block everything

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
	return [0]

# ----------------------------------------------------------------------------------------------
## 0 none, 1 stand-guard threat, 2 low threat, 3 aerial threat (crouch guard needed)
func _threat(me: Fighter, opp: Fighter, sim: MatchSim, dist: float) -> int:
	if opp.state == Fighter.S_ATTACK and opp.move != null and int(opp.move["active"]) > 0:
		var mv: Dictionary = opp.move
		var s := int(mv["startup"])
		if opp.move_tick >= s - 10 and opp.move_tick < s + int(mv["active"]) and String(mv["kind"]) != "parry":
			var reach := opp.rect_for(mv).grow(90.0)
			if reach.intersects(me.hurt_rect()):
				if opp.y > 0 or bool(mv["air"]):
					return 3
				return 2 if String(mv["level"]) == "low" else 1
	for p in sim.projs:
		if int(p["owner"]) != me.idx:
			var pdx := float(p["x"]) / 100.0 - me.px()
			if absf(pdx) < 320.0 and signf(pdx) == signf(float(me.facing)):
				return 1
	if opp.y > 0 and dist < 260.0:
		return 3
	return 0

func _best_poke(me: Fighter, opp: Fighter) -> String:
	var ok := []
	for s in POKES:
		if me.def.normals.has(s) and me.would_hit(me.def.normals[s], opp):
			ok.append(s)
	if ok.is_empty():
		return ""
	return String(ok[rng.randi() % ok.size()])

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
	if mode == 4:
		var th := _threat(me, opp, sim, dist)
		return me.back_bit() | (Inp.DOWN if th >= 2 else 0)
	if queue.size() > 0:
		return int(queue.pop_front())
	if sim.phase != MatchSim.PH_FIGHT:
		return 0
	var f := me.facing
	var fw := me.fwd_bit()
	var bk := me.back_bit()

	# ---- defend
	var thr := _threat(me, opp, sim, dist)
	if thr > 0 and me.can_guard() and rng.randf() < 0.30 + 0.55 * level:
		block_until = sim.tick + 12
		block_low = thr >= 2
	if sim.tick < block_until and me.can_guard():
		return bk | (Inp.DOWN if block_low else 0)
	var st := me.state
	if st == Fighter.S_BLOCK:
		return bk | (Inp.DOWN if me.block_crouch else 0)
	if st == Fighter.S_HIT or st == Fighter.S_FALL or st == Fighter.S_DOWN or st == Fighter.S_WAKE:
		return 0
	if st == Fighter.S_ATTACK:
		return _followup(me, opp, dist, f)
	if st == Fighter.S_CHARGE:
		charge_left -= 1
		if charge_left > 0 and thr == 0:
			return Inp.CHARGE
		return 0
	if st == Fighter.S_AIR:
		if not me.air_dash_used and rng.randf() < 0.14:
			if dist > 260.0:
				return Inp.DASH
			if dist < 180.0:
				return Inp.DASH | bk
		if me.air_actions < Fighter.MAX_AIR_ACTIONS and dist < 330.0 and rng.randf() < 0.18:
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

	# ---- anti-air
	if opp.y > 0 and dist < 300.0:
		for m in me.def.specials:
			if String(m["kind"]) == "rising" and String(m["tier"]) == "regular" and rng.randf() < 0.55:
				_push(macro(String(m["command"]), f))
				return 0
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
		cool = rng.randi_range(4, 16) - int(level * 6.0)
		return _start_attack(me, opp, f, best)

	# ---- out of range: approach / zone
	var reach := _reach(me)
	var gap := dist - reach
	if gap > 380.0:
		var r := rng.randf()
		if r < 0.16 and me.meter < 2400 and charge_left <= 0 and thr == 0 and dist > 520.0:
			charge_left = rng.randi_range(45, 120)
			return Inp.CHARGE
		if r < 0.40:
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
		if rng.randf() < 0.10:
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

func _start_attack(me: Fighter, opp: Fighter, f: int, best: String) -> int:
	var r := rng.randf()
	var def := me.def
	if me.meter >= 3000 and r < 0.10:
		var sp0 := _pick_finisher(me)
		if sp0 != "":
			_push(macro(sp0, f))
			return 0
	if me.meter >= 1000 and r < 0.20:
		var sp1 := _pick_super(me)
		if sp1 != "":
			_push(macro(sp1, f))
			return 0
	if def.style_move != null and me.meter >= int(def.style_move["cost"]) and r < 0.32:
		return Inp.STYLE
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
	if me.move_hit and String(me.move["tier"]) == "normal":
		if not plan.is_empty():
			if rng.randf() < 0.7:
				return int(plan.pop_front())
			return 0
		cancel_cool -= 1
		if cancel_cool <= 0 and rng.randf() < 0.5:
			cancel_cool = 20
			var d := me.def
			if me.meter >= 1000 and rng.randf() < 0.3:
				var s1 := _pick_super(me)
				if s1 != "":
					_push(macro(s1, f))
					return 0
			if d.style_move != null and me.meter >= int(d.style_move["cost"]) and rng.randf() < 0.3:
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
		if String(m["tier"]) != "regular" or bool(m["air_only"]):
			continue
		var k := String(m["kind"])
		var ok := false
		match where:
			"close":
				ok = k == "strike" or k == "rising" or k == "dash" or k == "grab" or k == "teleport"
			"mid":
				ok = k == "projectile" or k == "dash" or k == "teleport"
			"far":
				ok = k == "projectile" or k == "teleport" or k == "buff"
		if not ok:
			continue
		if where == "close" and (k == "strike" or k == "rising" or k == "grab") and not me.would_hit(m, me.sim.fighters[1 - me.idx]):
			continue
		cand.append(String(m["command"]))
	if cand.is_empty():
		return ""
	return cand[rng.randi() % cand.size()]

func _pick_super(me: Fighter) -> String:
	var cand := []
	for m in me.def.specials:
		if String(m["tier"]) == "super" and me.meter >= 1000 and String(m["kind"]) != "buff":
			cand.append(String(m["command"]))
	if cand.is_empty():
		return ""
	return cand[rng.randi() % cand.size()]

func _pick_finisher(me: Fighter) -> String:
	for m in me.def.specials:
		if String(m["tier"]) == "finisher" and me.meter >= 3000:
			return String(m["command"])
	return ""
