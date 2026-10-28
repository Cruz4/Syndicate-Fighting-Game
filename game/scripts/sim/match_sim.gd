class_name MatchSim
extends RefCounted
## Deterministic two-fighter match simulation, one step() per 1/60 s tick.
## Everything the view needs comes out through `events` (cleared at the start of each step).

const STAGE_HALF := 1500
const FP := 100
const PH_INTRO := 0
const PH_FIGHT := 1
const PH_KO := 2
const PH_OVER := 3
const ROUND_TIME := 99 * 60
const MAX_METER := 3000
const PARRY_COST := 500  # half of one bar (3 bars × 1000; parry = 1/6 of total)

var fighters: Array = []
var projs: Array = []
var events: Array = []
var phase := PH_INTRO
var phase_tick := 0
var round_no := 1
var wins := [0, 0]
var timer := ROUND_TIME
var combo := [{"hits": 0, "dmg": 0}, {"hits": 0, "dmg": 0}]
var round_winner := -1
var match_winner := -1
var rounds_to_win := 2
var mode_kind := ""
var mode_wave := 0
var mode_hold := 0
var mode_damage := 0
var mode_goal := 0
var mode_won := false
var mode_cursor := 0
var infinite_meter := false
var infinite_time := false
var training := false
var boss_fight := false
var tick := 0
var next_uid := 1

const HEAT_LINE := 0.25
const HEAT_METER := 1.65

var stage_id := ""

func in_heat(f: Fighter) -> bool:
	if f == null or f.is_ko:
		return false
	if f.hp <= 0:
		return false
	var cap := maxi(f.locked_max_hp, 1)
	return float(f.hp) / float(cap) <= HEAT_LINE

func grant_meter(f: Fighter, n: int) -> void:
	if f == null or n <= 0:
		return
	var tech := 3
	if f.def != null:
		tech = int(f.def.stats.get("TECH", 3))
	var mul := (1.0 + float(tech - 3) * 0.08) * f._kitf("meter")
	if in_heat(f):
		mul *= HEAT_METER
	var gain := int(ceil(float(n) * mul))
	f.meter = mini(MAX_METER, f.meter + gain)

func setup(id0: String, id1: String) -> void:
	fighters.clear()
	for i in range(2):
		var f := Fighter.new()
		f.setup(FighterDef.load_by_id(id0 if i == 0 else id1), i, self)
		fighters.append(f)
	new_round()

func new_round() -> void:
	fighters[0].reset_round(-330, 1)
	fighters[1].reset_round(330, -1)
	projs.clear()
	timer = ROUND_TIME
	phase = PH_INTRO
	phase_tick = 0
	round_winner = -1
	combo = [{"hits": 0, "dmg": 0}, {"hits": 0, "dmg": 0}]
	for f in fighters:
		f.set_state(Fighter.S_INTRO)

func reset_positions() -> void:
	for f in fighters:
		f.hp = f.def.max_hp
		f.is_ko = false
	fighters[0].reset_round(-330, 1)
	fighters[1].reset_round(330, -1)
	projs.clear()

func add_event(e: Dictionary) -> void:
	events.append(e)

func _mode_clear() -> void:
	if mode_won:
		return
	mode_won = true
	phase = PH_OVER
	phase_tick = 0
	round_winner = 0
	match_winner = 0
	add_event({"type": "match_over", "winner": 0, "mode": mode_kind, "wave": mode_wave, "time": tick, "damage": mode_damage})

func _mode_next_id() -> String:
	var ids := FighterDef.roster_ids()
	if ids.is_empty():
		return fighters[1].def.id
	var mine := String(fighters[0].def.id)
	for _n in range(ids.size()):
		mode_cursor = (mode_cursor + 1) % ids.size()
		var fid := String(ids[mode_cursor])
		if fid != mine:
			return fid
	return fighters[1].def.id

func _mode_next() -> void:
	mode_wave += 1
	if mode_kind == "time" and mode_wave >= mode_goal:
		_mode_clear()
		return
	var p: Fighter = fighters[0]
	var keep := p.hp
	var heal := int(p.locked_max_hp / 8)
	var nxt := _mode_next_id()
	var foe: Fighter = fighters[1]
	foe.setup(FighterDef.load_by_id(nxt), 1, self)
	foe.reset_round(420, -1)
	foe.set_state(Fighter.S_IDLE)
	p.hp = mini(p.locked_max_hp, keep + heal)
	p.is_ko = false
	add_event({"type": "mode_next", "wave": mode_wave, "name": foe.def.display, "heal": heal})

func _emit_intro(idx: int) -> void:
	if idx < 0 or idx >= fighters.size():
		return
	var f: Fighter = fighters[idx]
	add_event({
		"type": "vo_intro",
		"idx": idx,
		"clip": "intro",
		"sound": f.def.clip_sound("intro"),
	})

func super_freeze(idx: int, n: int) -> void:
	for f in fighters:
		f.hitstop = maxi(f.hitstop, n)

# ----------------------------------------------------------------------------------------------
func step(in0: int, in1: int) -> void:
	events.clear()
	tick += 1
	var i0 := in0
	var i1 := in1
	if phase == PH_INTRO or phase == PH_OVER or phase == PH_KO:
		i0 = 0
		i1 = 0
	var f0: Fighter = fighters[0]
	var f1: Fighter = fighters[1]
	f0.step(i0, f1)
	f1.step(i1, f0)
	_resolve_hits()
	_step_projectiles()
	_separate()
	if infinite_meter:
		f0.meter = MAX_METER
		f1.meter = MAX_METER
	_track_combos()
	_phase_logic()

func _track_combos() -> void:
	for i in range(2):
		var d: Fighter = fighters[1 - i]
		if d.is_neutral() or d.state == Fighter.S_AIR or d.state == Fighter.S_LAND:
			var hits := int(combo[i]["hits"])
			if hits >= 3 and phase == PH_FIGHT and not d.is_ko:
				add_event({
					"type": "combo_end", "idx": i, "hits": hits, "dmg": int(combo[i]["dmg"]),
				})
			combo[i] = {"hits": 0, "dmg": 0}

func _phase_logic() -> void:
	phase_tick += 1
	match phase:
		PH_INTRO:
			if phase_tick == 1:
				add_event({"type": "round_intro", "round": round_no})
			if phase_tick == 12:
				_emit_intro(0)
			if phase_tick == 40:
				_emit_intro(1)
			if boss_fight and round_no == 1 and phase_tick == 55:
				add_event({"type": "boss_entrance", "idx": 1})
			if phase_tick >= 100:
				phase = PH_FIGHT
				phase_tick = 0
				for f in fighters:
					f.set_state(Fighter.S_IDLE)
				add_event({"type": "fight"})
		PH_FIGHT:
			if not infinite_time:
				timer -= 1
			if mode_kind == "damage" and mode_goal > 0 and mode_damage >= mode_goal and not mode_won:
				_mode_clear()
			if not mode_won:
				var chain := mode_kind == "survival" or mode_kind == "time" or mode_kind == "damage" or mode_kind == "super"
				var k0: bool = fighters[0].is_ko
				var k1: bool = fighters[1].is_ko
				if chain and k1 and not k0:
					mode_hold += 1
					if mode_hold >= 36:
						mode_hold = 0
						_mode_next()
				else:
					var over := false
					if k0 or k1:
						over = true
						if k0 and k1:
							round_winner = -2
						else:
							round_winner = 1 if k0 else 0
					elif timer <= 0 and not infinite_time:
						over = true
						if mode_kind == "damage" or mode_kind == "super":
							round_winner = 1
						else:
							var h0: int = fighters[0].hp
							var h1: int = fighters[1].hp
							round_winner = -2 if h0 == h1 else (0 if h0 > h1 else 1)
					if over and not training:
						phase = PH_KO
						phase_tick = 0
						var perfect := false
						if round_winner >= 0:
							perfect = fighters[round_winner].round_hurt <= 0
						add_event({
							"type": "ko", "winner": round_winner, "time_out": timer <= 0, "perfect": perfect,
						})
					elif over and training:
						for f in fighters:
							if f.is_ko:
								f.hp = f.def.max_hp
								f.is_ko = false
								f.set_state(Fighter.S_WAKE)
								f.invuln = 20
		PH_KO:
			if phase_tick == 70 and round_winner >= 0:
				var w: Fighter = fighters[round_winner]
				if w.is_neutral():
					w.set_state(Fighter.S_WIN)
				add_event({"type": "win_pose", "idx": round_winner})
			if phase_tick >= 170:
				if round_winner >= 0:
					wins[round_winner] += 1
				elif round_winner == -2:
					wins[0] += 1
					wins[1] += 1
				if wins[0] >= rounds_to_win or wins[1] >= rounds_to_win:
					phase = PH_OVER
					phase_tick = 0
					match_winner = 0 if wins[0] > wins[1] else (1 if wins[1] > wins[0] else -2)
					add_event({"type": "match_over", "winner": match_winner})
				else:
					round_no += 1
					new_round()
		PH_OVER:
			pass

# ----------------------------------------------------------------------------------------------
# Separation / walls
# ----------------------------------------------------------------------------------------------
func _separate() -> void:
	var a: Fighter = fighters[0]
	var b: Fighter = fighters[1]
	var lim := (STAGE_HALF - 60) * FP
	var skip_states := [Fighter.S_DOWN, Fighter.S_KO, Fighter.S_FALL]
	# A throw pins the victim in the hands. Do not shove them out to stance lockout.
	if a.is_throw_hold() or b.is_throw_hold() or a.grab_hold > 0 or b.grab_hold > 0:
		pass
	elif a.body_bump > 0 or b.body_bump > 0:
		pass
	elif not (skip_states.has(a.state) or skip_states.has(b.state)):
		if a.y < 140 * FP and b.y < 140 * FP:
			var min_d := _pair_gap(a, b)
			var dx := b.x - a.x
			if absi(dx) < min_d:
				var dirn := 1 if dx > 0 else (-1 if dx < 0 else (-a.facing))
				var push := (min_d - absi(dx)) / 2 + 1
				a.x -= dirn * push
				b.x += dirn * push
	var ca := false
	var cb := false
	if a.x < -lim:
		a.x = -lim
		ca = true
	elif a.x > lim:
		a.x = lim
		ca = true
	if b.x < -lim:
		b.x = -lim
		cb = true
	elif b.x > lim:
		b.x = lim
		cb = true
	# If a wall clamp re-created overlap, push the free fighter out.
	if a.body_bump <= 0 and b.body_bump <= 0 \
			and not (a.is_throw_hold() or b.is_throw_hold() or a.grab_hold > 0 or b.grab_hold > 0) \
			and not (skip_states.has(a.state) or skip_states.has(b.state)) and a.y < 140 * FP and b.y < 140 * FP:
		var min2 := _pair_gap(a, b)
		var dx2 := b.x - a.x
		if absi(dx2) < min2:
			var dir2 := 1 if dx2 >= 0 else -1
			if ca and not cb:
				b.x = a.x + dir2 * min2
			elif cb and not ca:
				a.x = b.x - dir2 * min2
	if b.x > lim:
		b.x = lim
	if b.x < -lim:
		b.x = -lim
	if a.x > lim:
		a.x = lim
	if a.x < -lim:
		a.x = -lim

func _strike_into(a: Fighter, b: Fighter) -> bool:
	if a.state != Fighter.S_ATTACK or a.move == null:
		return false
	if b.state != Fighter.S_HIT and b.state != Fighter.S_BLOCK:
		return false
	return String(a.move.get("kind", "")) in ["strike", "rising", "dash", "divekick", "chase"]


## While a strike is actually hitting, the bodies may overlap enough for the extended limb to meet.
func _pair_gap(a: Fighter, b: Fighter) -> int:
	var base := int((a.push_half() + b.push_half()) * FP)
	if _strike_into(a, b) or _strike_into(b, a):
		return maxi(base - 56 * FP, int(96.0 * FP))
	return base


## Step the attacker in so the contact drawing reaches the other body. Separation allows this overlap.
func _plant_strike(a: Fighter, d: Fighter) -> void:
	if a == null or d == null or a.move == null:
		return
	if String(a.move.get("kind", "")) not in ["strike", "rising", "dash", "divekick", "chase"]:
		return
	if (d.x > a.x) != (a.facing > 0):
		return
	var clip := String(a.move.get("clip", ""))
	var cel := a.def.contact_index(clip, a.move.get("cels") if bool(a.move.get("piece", false)) else null)
	var reach := a.def.cel_reach(clip, cel)
	if reach < 0.0:
		return
	reach *= a._box_scale()
	var gap := absf(float(d.x - a.x)) / float(FP)
	var near := d.push_half() * 0.82
	var short := (gap - near) - reach
	if short <= 8.0:
		return
	var step := minf(short, 56.0)
	a.x += a.facing * int(step * float(FP))


# ----------------------------------------------------------------------------------------------
# Hit resolution
# ----------------------------------------------------------------------------------------------
func _is_chase(mv: Dictionary) -> bool:
	return String(mv.get("kind", "")) == "chase" or String(mv.get("slot", "")) == "chase"

func _chasing(f: Fighter) -> bool:
	return f.state == Fighter.S_ATTACK and f.move != null and String(f.move.get("kind", "")) == "chase"

func _chase_close(a: Fighter, b: Fighter) -> bool:
	if absi(a.y - b.y) > int(150.0 * FP):
		return false
	var reach := int((a.push_half() + b.push_half() + 36.0) * float(FP))
	return absi(a.x - b.x) <= reach

## Two flights meet. Bodies cross, then they are thrown apart along the horizon.
func _chase_bump(a: Fighter, b: Fighter) -> void:
	var dirn := 1 if b.x >= a.x else -1
	if absi(b.x - a.x) < 4 * FP:
		dirn = a.facing if a.facing != 0 else 1
	var mid := (a.x + b.x) / 2
	var bite := int(34.0 * float(FP))
	a.x = mid - dirn * bite
	b.x = mid + dirn * bite
	a.facing = dirn
	b.facing = -dirn
	var kick := 3600
	a.vx = -dirn * kick
	b.vx = dirn * kick
	a.vy = 0
	b.vy = 0
	a.body_bump = 12
	b.body_bump = 12
	a.hitstop = 8
	b.hitstop = 8
	a.enter_clash(18, true)
	b.enter_clash(18, true)
	var hy := maxf(a.py(), b.py()) + 110.0
	add_event({"type": "clash", "x": float(mid) / float(FP), "y": hy, "chase": true})

func _resolve_hits() -> void:
	var f0: Fighter = fighters[0]
	var f1: Fighter = fighters[1]
	if _chasing(f0) and _chasing(f1) and _chase_close(f0, f1):
		_chase_bump(f0, f1)
		return
	if f0.hit_active() and f1.hit_active() and f0.move != null and f1.move != null:
		var k0 := String(f0.move["kind"])
		var k1 := String(f1.move["kind"])
		var strike := k0 in ["strike", "rising", "dash", "divekick", "chase"] \
			and k1 in ["strike", "rising", "dash", "divekick", "chase"]
		if strike and (f0.attack_rect().intersects(f1.attack_rect()) or f0.attack_rect().intersects(f1.hurt_rect()) \
				or f1.attack_rect().intersects(f0.hurt_rect())):
			f0.hit_done = true
			f1.hit_done = true
			if k0 == "chase" or k1 == "chase":
				_chase_bump(f0, f1)
			else:
				f0.enter_clash(10)
				f1.enter_clash(10)
				f0.vx = -f0.facing * 820
				f1.vx = -f1.facing * 820
				add_event({"type": "clash", "x": (f0.px() + f1.px()) * 0.5, "y": maxf(f0.py(), f1.py()) + 90.0})
			return
	var queue := []
	for i in range(2):
		var a: Fighter = fighters[i]
		var d: Fighter = fighters[1 - i]
		if a.hit_active() and a.move != null:
			if d.invuln > 0 and not d.parry_active():
				continue
			if d.state == Fighter.S_DOWN:
				continue
			if d.air_locked:
				continue
			var strikes := maxi(int(a.move.get("strikes", 1)), 1)
			var gap := maxi(int(a.move.get("strike_gap", 8)), 3)
			var elapsed := a.move_tick - int(a.move["startup"])
			var want := 0
			if strikes > 1:
				want = clampi(int(elapsed / gap), 0, strikes - 1)
			if strikes <= 1 and a.hit_done:
				continue
			if strikes > 1 and a.strike_landed > want:
				continue
			var ar: Rect2 = a.attack_rect()
			var hr: Rect2 = d.hurt_rect()
			if ar.intersects(hr):
				var inter := ar.intersection(hr)
				queue.append([a, d, a.move, inter.get_center()])
	for q in queue:
		_apply_hit(q[0], q[1], q[2], null, q[3])

## Guard: back = stand (mid / high / aerial). Down-back = crouch (low / mid).
## Must be facing the attacker. Crouch loses to overheads / highs. Air back-block ignores high / low.
func _can_block(d: Fighter, mv: Dictionary, a: Fighter, proj) -> bool:
	if bool(mv.get("unblockable", false)) or bool(mv.get("guard_break", false)) or String(mv.get("kind", "")) == "grab":
		return false
	if not d.can_guard():
		return false
	if not d.is_blocking_input():
		return false
	if not _faces_incoming(d, a, proj):
		return false
	if d.y > 0:
		return true
	var crouch := d.guard_crouch()
	var level := String(mv.get("level", "mid"))
	if level == "low" and not crouch:
		return false
	if (level == "overhead" or level == "high") and crouch:
		return false
	return true

func _faces_incoming(d: Fighter, a: Fighter, proj) -> bool:
	var src_x := a.px() if a != null else d.px()
	if proj != null:
		src_x = float(proj["x"]) / float(FP)
	var dx := src_x - d.px()
	if absf(dx) < 10.0:
		if a == null:
			return true
		return d.facing != a.facing
	return (dx > 0.0 and d.facing > 0) or (dx < 0.0 and d.facing < 0)

func _apply_hit(a: Fighter, d: Fighter, mv: Dictionary, proj, pt: Vector2 = Vector2.INF) -> void:
	var is_proj := proj != null
	var remaining := 14 if is_proj else maxi(int(mv["total"]) - a.move_tick, 4)
	var hx := d.px() - float(d.facing) * 10.0
	var hy := d.py() + clampf(d.def.idle_top * 0.55, 60.0, 200.0)
	if not is_proj:
		if pt != Vector2.INF:
			hx = pt.x
			hy = pt.y
	else:
		hx = float(proj["x"]) / FP
		hy = float(proj["y"]) / FP
	var tier := String(mv["tier"])

	# ---- parry: attacker is broken open, defender is free to launch a combo
	if d.parry_active() and not bool(mv["unblockable"]):
		var perfect := d.perfect_parry()
		var fr := 18 if perfect else 10
		a.hitstop = fr
		d.hitstop = 4
		var pay := 600 if perfect else 250
		pay = int(round(float(pay) * d._kitf("parry_meter")))
		grant_meter(d, pay)
		d.stat_parries += 1
		if not is_proj:
			a.hit_done = true
			a.enter_hit(48 if perfect else 34, false, "parry_stun")
			a.vx = -a.facing * 280
			if a.y > 0:
				a.vy = mini(a.vy, 400)
		else:
			proj["hit"] = true
		d.move = null
		if d.y > 0:
			d.set_state(Fighter.S_AIR)
		else:
			d.set_state(Fighter.S_IDLE)
		d.invuln = maxi(d.invuln, 6)
		add_event({"type": "parry", "x": hx, "y": hy, "idx": d.idx, "perfect": perfect})
		return

	if not is_proj:
		a.hit_done = true
		a.strike_landed += 1
		if a.strike_landed < maxi(int(mv.get("strikes", 1)), 1):
			a.hit_done = false
	else:
		proj["hit"] = true

	# ---- block
	if _can_block(d, mv, a, proj):
		var chip := 0
		if tier != "normal":
			chip = int(float(mv["dmg"]) * 0.12 * d._kitf("chip"))
		if chip > 0:
			d.hp = maxi(1, d.hp - chip)
			d.round_hurt += chip
		var crouch := d.guard_crouch()
		d.enter_block(maxi(3, remaining + int(mv["adv_b"]) - 4), crouch)
		var push := (int(mv["push"]) + 2) * FP
		d.vx = a.facing * push
		_wall_adjust(a, d, push, is_proj)
		var hs := int(mv["hs"]) - 2
		hs = maxi(hs, 9)
		a.hitstop = hs
		d.hitstop = hs
		_plant_strike(a, d)
		if not is_proj:
			a.move_hit = true
			a.move_blocked = true
			a.move_confirm = a.move_tick
		if not _is_chase(mv):
			grant_meter(a, int(round(float(10 + int(mv["dmg"]) / 3) * a._kitf("block_meter"))))
			grant_meter(d, 6)
		add_event({"type": "block", "x": hx, "y": hy, "idx": d.idx, "heavy": bool(mv["heavy"]) or tier != "normal",
			"feel": _hit_feel(mv)})
		return

	# ---- hit
	var counter := d.state == Fighter.S_ATTACK and d.move != null and \
		d.move_tick < int(d.move["startup"]) + int(d.move["active"])
	var hits_so_far := d.combo_hits
	var scale := 1.0 if hits_so_far == 0 else maxf(0.35, 1.0 - 0.12 * float(hits_so_far))
	var dmg := float(mv["dmg"]) * a.locked_dmg * scale
	if counter:
		dmg *= 1.15 * a._kitf("counter")
	if a.buff > 0:
		dmg *= 1.2
	dmg *= a._strike_class(mv)
	var dmg_i := maxi(1, int(dmg)) if int(mv["dmg"]) > 0 else 0
	var strikes := maxi(int(mv.get("strikes", 1)), 1)
	var last_strike := strikes <= 1 or a.strike_landed >= strikes
	d.hp -= dmg_i
	d.round_hurt += dmg_i
	a.stat_dealt += dmg_i
	d.stat_taken += dmg_i
	if a.idx == 0:
		mode_damage += dmg_i
	if a.combo_hits + 1 > a.stat_best_combo:
		a.stat_best_combo = a.combo_hits + 1
	var show_tier := String(mv.get("tier", ""))
	if show_tier == "super" or show_tier == "finisher" or show_tier == "screen":
		a.stat_supers += 1
		if a.idx == 0 and mode_kind == "super":
			_mode_clear()
	if d.hp <= 0:
		d.hp = 0
		d.is_ko = true
	d.combo_hits += 1
	if String(mv.get("kind", "")) == "chase" or String(mv.get("slot", "")) == "chase":
		d.chase_taken += 1
	var hs2 := int(mv["hs"]) + (3 if counter else 0)
	if strikes > 1 and not last_strike:
		hs2 = mini(hs2, 8)
	hs2 = maxi(hs2, 9)
	a.hitstop = hs2
	d.hitstop = hs2
	_plant_strike(a, d)
	if not is_proj:
		a.move_hit = true
		a.move_confirm = a.move_tick
	if not _is_chase(mv):
		# Style (R) spends meter to use — landing it must not refill the bar.
		if tier != "style":
			grant_meter(a, dmg_i * 3 / 2)
		if tier == "normal" or tier == "regular" or tier == "style":
			grant_meter(d, dmg_i * 3 + 8)
	combo[a.idx]["hits"] += 1
	combo[a.idx]["dmg"] += dmg_i

	var airborne := d.y > 0 or d.state == Fighter.S_FALL
	var rehit := airborne and hits_so_far >= 1
	var launch := int(mv["launch"])
	var aim := int(mv.get("charge_aim", 0))
	var broke := bool(mv.get("guard_break", false))
	if broke:
		add_event({"type": "guard_break", "x": hx, "y": hy, "idx": d.idx, "attacker": a.idx,
			"aim": aim, "dir": a.facing})
	var knock := bool(mv["kd"]) or launch != 0 or airborne or d.is_ko or (broke and aim != 0)
	if strikes > 1 and not last_strike and not d.is_ko:
		knock = airborne
		launch = 0
	var push_v := (int(mv["push"]) + 1) * FP
	if rehit and not is_proj:
		a.air_dash_used = false
		a.air_actions = maxi(0, a.air_actions - 1)
	if bool(mv.get("wall_bounce", false)):
		d.crash_taken = true
		var lim := (STAGE_HALF - 80) * FP
		d.x = clampi(d.x + a.facing * 380 * FP, -lim, lim)
		var at_wall := (a.facing > 0 and d.x >= lim) or (a.facing < 0 and d.x <= -lim)
		if at_wall:
			d.enter_fall(1500, -a.facing * 980)
			add_event({"type": "wall_bounce", "x": d.px(), "y": d.py(), "idx": d.idx, "dir": a.facing})
		else:
			d.enter_fall(1300, a.facing * 720)
		add_event({"type": "hit", "x": hx, "y": hy, "idx": d.idx, "attacker": a.idx, "big": true, "counter": counter,
			"dmg": dmg_i, "tier": tier, "kd": true, "combo": combo[a.idx]["hits"],
			"combo_dmg": combo[a.idx]["dmg"], "dir": a.facing, "feel": _hit_feel(mv),
			"slot": String(mv.get("slot", "")), "juggle": d.juggle, "rehit": rehit,
			"clip": String(mv.get("clip", "")), "kx": d.vx, "ky": d.vy, "proj": is_proj})
		if d.is_ko:
			_emit_ko_hit(a, d, hx, hy, tier)
		return
	if knock:
		var vy := 1100
		var vxk := a.facing * (250 + int(mv["push"]) * 45)
		if launch != 0:
			vy = launch
			vxk = a.facing * 220
		if airborne:
			d.juggle += 1
			if rehit:
				vy = mini(2140, 940 + d.juggle * 200)
				vxk = a.facing * (150 + mini(d.juggle, 5) * 24)
			else:
				vy = maxi(vy, 980)
				vxk = a.facing * 180
			if d.juggle >= 8:
				d.air_locked = true
		if d.is_ko:
			vy = maxi(vy, 1500)
			vxk = a.facing * 600
		if launch == 0 and not airborne and bool(mv["kd"]) and not d.is_ko:
			vy = 1400
		if broke and aim == 2:
			vy = 2480
			vxk = a.facing * 70
		elif broke and aim < 0:
			vy = 1320
			vxk = -1100
		elif broke and aim > 0:
			vy = 1320
			vxk = 1100
		if String(mv.get("kind", "")) == "ripple":
			var away := _ripple_away(a, d)
			vxk = away.x
			vy = away.y
		d.enter_fall(vy, vxk)
	else:
		# a jump-in on a grounded target gets extra stun so the landing normal links (j.H > 5L)
		var jump_in := 9 if (a.y > 0 and d.y <= 0 and not is_proj) else 0
		var stun := maxi(8, remaining + int(mv["adv_h"]) + (2 if counter else 0) + jump_in)
		if not bool(mv["heavy"]) and tier == "normal":
			stun = mini(stun, 12)
		if strikes > 1 and not last_strike:
			stun = maxi(int(mv.get("strike_gap", 8)) + 6, 14)
		if tier == "style" and mv.get("next") != null:
			stun = mini(stun, 12)
		if broke:
			stun = maxi(stun, 26)
		d.enter_hit(stun, not bool(mv["heavy"]))
		# combos stay snappy: little pushback on follow-up hits so links and chains connect
		if hits_so_far >= 1:
			push_v = push_v * 35 / 100
		else:
			push_v = push_v * 75 / 100
		d.vx = a.facing * push_v
		_wall_adjust(a, d, push_v, is_proj)
	var big := bool(mv["heavy"]) or tier != "normal" or rehit
	add_event({"type": "hit", "x": hx, "y": hy, "idx": d.idx, "attacker": a.idx, "big": big, "counter": counter,
		"dmg": dmg_i, "tier": tier, "kd": knock, "combo": combo[a.idx]["hits"],
		"combo_dmg": combo[a.idx]["dmg"], "dir": a.facing, "feel": _hit_feel(mv),
		"slot": String(mv.get("slot", "")), "juggle": d.juggle, "rehit": rehit,
		"clip": String(mv.get("clip", "")), "kx": d.vx, "ky": d.vy, "proj": is_proj,
		"guard_break": broke, "aim": aim})
	if d.is_ko:
		_emit_ko_hit(a, d, hx, hy, tier)

## Away from the attacker, along the line between the two bodies. Right of them flies right.
## Above them flies up that angle. A side hit still gets enough lift to leave the floor.
func _ripple_away(a: Fighter, d: Fighter) -> Vector2i:
	var ac := a.hurt_rect().get_center()
	var dc := d.hurt_rect().get_center()
	var dir := Vector2(dc.x - ac.x, dc.y - ac.y)
	if dir.length() < 12.0:
		dir = Vector2(float(a.facing), 0.85)
	if dir.y < absf(dir.x) * 0.85:
		dir.y = absf(dir.x) * 0.85
	dir = dir.normalized()
	return Vector2i(int(dir.x * float(Fighter.RIPPLE_SPEED)), int(dir.y * float(Fighter.RIPPLE_SPEED)))


func _emit_ko_hit(a: Fighter, d: Fighter, hx: float, hy: float, tier: String) -> void:
	add_event({
		"type": "ko_hit", "x": hx, "y": hy, "idx": d.idx, "attacker": a.idx, "tier": tier,
		"perfect": a.round_hurt <= 0, "hits": int(combo[a.idx]["hits"]),
	})

func _wall_adjust(a: Fighter, d: Fighter, push: int, is_proj: bool) -> void:
	if is_proj:
		return
	var lim := (STAGE_HALF - 80) * FP
	var dirn := a.facing
	if (dirn > 0 and d.x >= lim) or (dirn < 0 and d.x <= -lim):
		a.vx = -dirn * push
		d.vx = 0

# ----------------------------------------------------------------------------------------------
# Projectiles / grabs
# ----------------------------------------------------------------------------------------------
## Held B lets go. The spark's travel and damage follow how long it was held.
func spawn_charge_spark(f: Fighter, base_dmg: int, ratio: float, aim: int) -> void:
	var t := clampf(ratio, 0.0, 1.0)
	if t <= 0.0:
		return
	var speed := int(lerpf(12.0, 18.0, t) * float(FP))
	var life := int(round(lerpf(6.0, 44.0, t)))
	var vx := f.facing * speed
	var vy := 0
	if aim == 2:
		vx = int(float(f.facing) * float(speed) * 0.22)
		vy = speed
	elif aim == 3:
		vx = int(float(f.facing) * float(speed) * 0.18)
		vy = -speed
	elif aim < 0:
		vx = -speed
	elif aim > 0:
		vx = speed
	var ahead := 88.0 + t * 28.0
	var mv := {
		"dmg": maxi(6, int(round(float(base_dmg) * lerpf(0.22, 1.2, t)))),
		"hs": int(round(lerpf(6.0, 14.0, t))),
		"push": int(round(lerpf(1.0, 4.0, t))),
		"kd": aim != 0 and t >= 0.55,
		"launch": int(lerpf(0.0, -1400.0 if aim == 3 else (1600.0 if aim == 2 else 900.0), t)) if aim != 0 else 0,
		"guard_break": t >= 0.85,
		"heavy": t >= 0.5,
		"tier": "normal",
		"kind": "projectile",
		"level": "mid",
		"air": false,
		"slot": "charge_heavy",
		"clip": "charge_heavy",
		"name": "Charge",
		"strikes": 1,
		"wall_bounce": false,
		"unblockable": false,
		"adv_h": int(round(lerpf(2.0, 8.0, t))),
		"adv_b": -4,
		"charge_aim": aim,
	}
	var p := {
		"uid": next_uid, "owner": f.idx,
		"x": f.x + f.facing * int(ahead * float(FP)),
		"y": int((118.0 if aim == 2 else 150.0) * float(FP)),
		"vx": vx, "vy": vy, "life": life, "mv": mv,
		"w": lerpf(52.0, 124.0, t), "h": lerpf(44.0, 108.0, t),
		"fx": "charge_heavy", "age": 0, "hit": false, "dir": f.facing if aim == 0 or aim == 2 else (1 if vx > 0 else -1),
		"tier": "normal", "charge_spark": true, "arm": 2, "ratio": t,
	}
	next_uid += 1
	projs.append(p)

func spawn_projectile(f: Fighter, m: Dictionary) -> void:
	var tier := String(m["tier"])
	var big := tier != "regular"
	var spd := f._kitf("proj_speed")
	var life_mul := f._kitf("proj_life")
	var p := {
		"uid": next_uid, "owner": f.idx, "x": f.x + f.facing * 90 * FP, "y": 150 * FP,
		"vx": int(float(f.facing * (1000 if not big else 850)) * spd),
		"life": maxi(20, int(round(160.0 * life_mul))), "mv": m,
		"w": 120.0 if big else 80.0, "h": 120.0 if big else 80.0, "fx": String(m.get("fx", "")),
		"age": 0, "hit": false, "dir": f.facing, "tier": tier,
	}
	next_uid += 1
	projs.append(p)
	add_event({"type": "proj_spawn", "idx": f.idx, "x": f.px(), "y": 150.0, "big": big})

func _step_projectiles() -> void:
	var keep := []
	for p in projs:
		p["x"] = int(p["x"]) + int(p["vx"])
		if p.has("vy"):
			p["y"] = int(p["y"]) + int(p["vy"])
		p["age"] = int(p["age"]) + 1
		p["life"] = int(p["life"]) - 1
		var d: Fighter = fighters[1 - int(p["owner"])]
		var a: Fighter = fighters[int(p["owner"])]
		var w := float(p["w"])
		var h := float(p["h"])
		var r := Rect2(float(p["x"]) / FP - w * 0.5, float(p["y"]) / FP - h * 0.5, w, h)
		var armed := int(p.get("arm", 0))
		if int(p["age"]) > armed and d.invuln <= 0 and d.state != Fighter.S_DOWN and d.state != Fighter.S_WAKE and not d.air_locked \
				and r.intersects(d.hurt_rect()):
			if d.reflect_ticks > 0:
				p["owner"] = d.idx
				p["vx"] = -int(p["vx"])
				p["dir"] = -int(p["dir"])
				d.reflect_ticks = 0
				add_event({"type": "reflect", "idx": d.idx, "x": float(p["x"]) / FP, "y": float(p["y"]) / FP})
			else:
				_apply_hit(a, d, p["mv"], p)
		var dead: bool = bool(p["hit"]) or int(p["life"]) <= 0 or absi(int(p["x"])) > (STAGE_HALF + 200) * FP
		if dead:
			add_event({"type": "proj_end", "x": float(p["x"]) / FP, "y": float(p["y"]) / FP, "hit": bool(p["hit"]),
				"owner": int(p["owner"]), "fx": String(p["fx"])})
		else:
			keep.append(p)
	# projectile clash
	for i in range(keep.size()):
		for j in range(i + 1, keep.size()):
			var p1: Dictionary = keep[i]
			var p2: Dictionary = keep[j]
			if int(p1["owner"]) != int(p2["owner"]) and absi(int(p1["x"]) - int(p2["x"])) < 90 * FP:
				p1["life"] = 0
				p2["life"] = 0
				add_event({"type": "clash", "x": float(p1["x"]) / FP, "y": float(p1["y"]) / FP})
	projs = keep.filter(func(p): return int(p["life"]) > 0)

func _hit_feel(mv: Dictionary) -> String:
	var tier := String(mv.get("tier", "normal"))
	if tier == "super" or tier == "finisher" or tier == "screen":
		return "finisher" if tier == "screen" else tier
	if tier == "regular" or tier == "style":
		return "special"
	var slot := String(mv.get("slot", mv.get("name", "")))
	var clip := String(mv.get("clip", "")).to_lower()
	var tail := slot.substr(slot.length() - 1, 1) if slot != "" else ""
	if tail == "K" or clip.find("kick") >= 0 or clip.find("sweep") >= 0:
		return "kick"
	if bool(mv.get("heavy", false)) or tail == "H":
		return "heavy"
	if tail == "M":
		return "medium"
	return "light"

func try_grab(f: Fighter, m: Dictionary) -> bool:
	var d: Fighter = fighters[1 - f.idx]
	f.hit_done = true
	var normal := String(m.get("slot", "")) == "throw"
	var f_air := f.y > 0
	var d_air := d.y > 0
	var max_r := Fighter.THROW_RANGE
	if normal and f._can_juggle_throw(d):
		max_r = Fighter.THROW_JUGGLE_RANGE
	elif normal and f_air and (d_air or d.juggle_open()):
		max_r = Fighter.THROW_JUGGLE_RANGE
	if absf(d.px() - f.px()) > max_r or d.invuln > 0 or d.is_ko:
		add_event({"type": "whiff", "x": f.px(), "y": 120.0})
		return false
	# Throw / follow-up grab, then protection until they get back to neutral: no endless throw loops.
	if normal and d.throw_chain >= Fighter.MAX_THROW_CHAIN:
		add_event({"type": "whiff", "x": f.px(), "y": 120.0})
		return false
	# Ground throw cannot grab air unless they are jugglable. Air throw needs both airborne
	# at about the same height, or a juggle.
	if normal:
		var juggle_grab := (not f_air and d_air and f._can_juggle_throw(d))
		var both_air := f_air and d_air and absf(d.py() - f.py()) <= Fighter.AIR_THROW_HEIGHT
		var both_ground := not f_air and not d_air
		if not (both_ground or both_air or juggle_grab):
			add_event({"type": "whiff", "x": f.px(), "y": 120.0})
			return false
	elif d_air:
		add_event({"type": "whiff", "x": f.px(), "y": 120.0})
		return false
	# Throws / command grabs beat block. Invuln and knockdown still whiff.
	var st := d.state
	if st == Fighter.S_DOWN or st == Fighter.S_WAKE or st == Fighter.S_KO or st == Fighter.S_INTRO:
		add_event({"type": "whiff", "x": f.px(), "y": 120.0})
		return false
	if not (d.is_neutral() or st == Fighter.S_BLOCK or st == Fighter.S_HIT or st == Fighter.S_DASH
			or st == Fighter.S_RUN or st == Fighter.S_CHARGE or st == Fighter.S_BACKDASH or st == Fighter.S_LAND
			or st == Fighter.S_AIR or st == Fighter.S_AIR_DASH):
		add_event({"type": "whiff", "x": f.px(), "y": 120.0})
		return false
	var hook := f.grab_hook()
	d.x = f.x + f.facing * int(hook.x * float(FP))
	if normal:
		d.facing = -f.facing
		var hold := maxi(int(m.get("toss_at", 40)), 32)
		d.enter_grabbed(hold)
		if f_air or d_air:
			d.y = maxi(maxi(f.y, d.y), int(maxf(hook.y * 0.55, 16.0) * float(FP)))
		else:
			d.y = int(maxf(hook.y * 0.55, 16.0) * float(FP))
		f.move_hit = true
		f.move_confirm = f.move_tick
		f.throw_tossed = false
		f.throw_dir = f._throw_stick()
		f.hitstop = maxi(f.hitstop, 10)
		d.hitstop = maxi(d.hitstop, 10)
		add_event({"type": "grab", "idx": f.idx, "x": f.px(), "y": f.py()})
		add_event({"type": "got_em", "idx": f.idx, "x": f.px(), "y": f.py()})
		add_event({"type": "throw_hold", "idx": f.idx, "ticks": hold})
		return true
	_apply_hit(f, d, m, null)
	f.hit_done = true
	if f.move_hit:
		add_event({"type": "got_em", "idx": f.idx, "x": f.px(), "y": f.py()})
	return f.move_hit


func break_throw(a: Fighter, b: Fighter) -> void:
	if a == null or b == null:
		return
	for f in [a, b]:
		f.move = null
		f.clip_owner = f.def
		f.throw_rush = false
		f.throw_tossed = false
		f.whiff_pad = 0
		f.grab_hold = 0
		f.hit_pose = ""
		f.vx = 0
		f.invuln = maxi(f.invuln, 6)
	var mid := (a.x + b.x) / 2
	var sep := 90 * FP
	var lim := (STAGE_HALF - 60) * FP
	if a.x <= b.x:
		a.x = clampi(mid - sep, -lim, lim)
		b.x = clampi(mid + sep, -lim, lim)
	else:
		a.x = clampi(mid + sep, -lim, lim)
		b.x = clampi(mid - sep, -lim, lim)
	for f in [a, b]:
		if f.y > 0:
			f.air_locked = true
			f.set_state(Fighter.S_AIR)
		else:
			f.y = 0
			f.vy = 0
			f._to_neutral()
	add_event({"type": "throw_break", "idx": a.idx, "x": a.px(), "y": a.py()})


func finish_throw(f: Fighter, d: Fighter, dir: int) -> void:
	if f == null or d == null or f.throw_tossed:
		return
	if d.hit_pose != "grabbed" and d.state != Fighter.S_HIT:
		return
	f.throw_tossed = true
	# The follow-up windows (chase / dash / chain) count from the toss, not from the grab: a held
	# throw can be pinned for ~40 ticks, which used to leave no window at all.
	f.move_confirm = f.move_tick
	f.throw_dir = dir
	var mv = f.move if f.move != null else f.throw_move
	var dmg := 130
	if mv != null:
		dmg = maxi(1, int(mv.get("dmg", 130)))
	dmg = maxi(1, int(round(float(dmg) * f._kitf("throw_dmg"))))
	d.hp = maxi(0, d.hp - dmg)
	d.round_hurt += dmg
	if d.hp <= 0:
		d.is_ko = true
	d.combo_hits += 1
	combo[f.idx]["hits"] += 1
	combo[f.idx]["dmg"] += dmg
	grant_meter(f, dmg * 2 + 8)
	d.enter_thrown(dir, 44, f.facing)
	d.snap_thrown_past(f, dir)
	d.clash_open = true
	f.hitstop = 12
	d.hitstop = 12
	add_event({"type": "throw", "idx": f.idx, "x": f.px(), "y": f.py(), "dir": dir})
	if d.is_ko:
		_emit_ko_hit(f, d, d.px(), d.py() + 90.0, "throw")
	add_event({"type": "hit", "x": d.px(), "y": d.py() + 90.0, "idx": d.idx, "attacker": f.idx, "big": true,
		"counter": false, "feel": "heavy", "tier": "throw", "kd": true, "dir": f.facing, "dmg": dmg, "combo": combo[f.idx]["hits"],
		"combo_dmg": combo[f.idx]["dmg"], "slot": "throw", "juggle": d.juggle, "rehit": false, "clip": "", "kx": d.vx, "ky": d.vy, "proj": false})

# ----------------------------------------------------------------------------------------------
func hp_ratio(i: int) -> float:
	return float(fighters[i].hp) / float(fighters[i].def.max_hp)
