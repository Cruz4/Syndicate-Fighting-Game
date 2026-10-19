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
var infinite_meter := false
var infinite_time := false
var training := false
var tick := 0
var next_uid := 1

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
		if d.is_neutral() or d.state == Fighter.S_AIR or d.state == Fighter.S_LAND or d.state == Fighter.S_WAKE:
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
			if phase_tick >= 100:
				phase = PH_FIGHT
				phase_tick = 0
				for f in fighters:
					f.set_state(Fighter.S_IDLE)
				add_event({"type": "fight"})
		PH_FIGHT:
			if not infinite_time:
				timer -= 1
			var k0: bool = fighters[0].is_ko
			var k1: bool = fighters[1].is_ko
			var over := false
			if k0 or k1:
				over = true
				if k0 and k1:
					round_winner = -2
				else:
					round_winner = 1 if k0 else 0
			elif timer <= 0 and not infinite_time:
				over = true
				var h0: int = fighters[0].hp
				var h1: int = fighters[1].hp
				round_winner = -2 if h0 == h1 else (0 if h0 > h1 else 1)
			if over and not training:
				phase = PH_KO
				phase_tick = 0
				add_event({"type": "ko", "winner": round_winner, "time_out": timer <= 0})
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
	if not (skip_states.has(a.state) or skip_states.has(b.state)):
		if a.y < 140 * FP and b.y < 140 * FP:
			var min_d := int((a.push_half() + b.push_half()) * FP)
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
	if not (skip_states.has(a.state) or skip_states.has(b.state)) and a.y < 140 * FP and b.y < 140 * FP:
		var min2 := int((a.push_half() + b.push_half()) * FP)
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

# ----------------------------------------------------------------------------------------------
# Hit resolution
# ----------------------------------------------------------------------------------------------
func _resolve_hits() -> void:
	var f0: Fighter = fighters[0]
	var f1: Fighter = fighters[1]
	if f0.hit_active() and f1.hit_active() and f0.move != null and f1.move != null:
		var k0 := String(f0.move["kind"])
		var k1 := String(f1.move["kind"])
		var strike := k0 in ["strike", "rising", "dash", "divekick", "chase"] \
			and k1 in ["strike", "rising", "dash", "divekick", "chase"]
		if strike and (f0.attack_rect().intersects(f1.attack_rect()) or f0.attack_rect().intersects(f1.hurt_rect()) \
				or f1.attack_rect().intersects(f0.hurt_rect())):
			f0.hit_done = true
			f1.hit_done = true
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
		if a.hit_active() and not a.hit_done:
			if d.invuln > 0 and not d.parry_active():
				continue
			if d.state == Fighter.S_DOWN or d.state == Fighter.S_WAKE:
				continue
			if d.air_locked:
				continue
			var ar: Rect2 = a.attack_rect()
			var hr: Rect2 = d.hurt_rect()
			if ar.intersects(hr):
				var inter := ar.intersection(hr)
				queue.append([a, d, a.move, inter.get_center()])
	for q in queue:
		_apply_hit(q[0], q[1], q[2], null, q[3])

## Guard rules:  hold BACK = stand guard (stops ground mids/highs and projectiles).
## Hold DOWN+BACK = crouch guard: also stops lows and AERIAL attacks (aerials break a standing guard).
func _can_block(d: Fighter, mv: Dictionary, a: Fighter, is_proj: bool) -> bool:
	if bool(mv["unblockable"]):
		return false
	if not d.can_guard():
		return false
	if not d.is_blocking_input():
		return false
	var crouch := d.buf.held(Inp.DOWN)
	if String(mv["level"]) == "low" and not crouch:
		return false
	var aerial := bool(mv["air"]) or (not is_proj and a.y > 0)
	if aerial and not crouch:
		return false
	return true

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
		d.meter = mini(MAX_METER, d.meter + (600 if perfect else 250))
		if not is_proj:
			a.hit_done = true
			a.enter_hit(48 if perfect else 34, false)
			a.vx = -a.facing * 280
		else:
			proj["hit"] = true
		d.move = null
		d.set_state(Fighter.S_IDLE)
		d.invuln = maxi(d.invuln, 6)
		add_event({"type": "parry", "x": hx, "y": hy, "idx": d.idx, "perfect": perfect})
		return

	if not is_proj:
		a.hit_done = true
	else:
		proj["hit"] = true

	# ---- block
	if _can_block(d, mv, a, is_proj):
		var chip := 0
		if tier != "normal":
			chip = int(float(mv["dmg"]) * 0.12)
		if chip > 0:
			d.hp = maxi(1, d.hp - chip)
		var crouch := d.buf.held(Inp.DOWN)
		d.enter_block(maxi(3, remaining + int(mv["adv_b"]) - 4), crouch)
		var push := (int(mv["push"]) + 2) * FP
		d.vx = a.facing * push
		_wall_adjust(a, d, push, is_proj)
		var hs := int(mv["hs"]) - 2
		a.hitstop = maxi(hs, 4)
		d.hitstop = maxi(hs, 4)
		if not is_proj:
			a.move_hit = true
			a.move_confirm = a.move_tick
		a.meter = mini(MAX_METER, a.meter + 10 + int(mv["dmg"]) / 3)
		d.meter = mini(MAX_METER, d.meter + 6)
		add_event({"type": "block", "x": hx, "y": hy, "idx": d.idx, "heavy": bool(mv["heavy"]) or tier != "normal",
			"feel": _hit_feel(mv)})
		return

	# ---- hit
	var counter := d.state == Fighter.S_ATTACK and d.move != null and \
		d.move_tick < int(d.move["startup"]) + int(d.move["active"])
	var hits_so_far := d.combo_hits
	var scale := 1.0 if hits_so_far == 0 else maxf(0.35, 1.0 - 0.12 * float(hits_so_far))
	var dmg := float(mv["dmg"]) * a.def.dmg_mult * scale
	if counter:
		dmg *= 1.15
	if a.buff > 0:
		dmg *= 1.2
	var dmg_i := maxi(1, int(dmg)) if int(mv["dmg"]) > 0 else 0
	d.hp -= dmg_i
	if d.hp <= 0:
		d.hp = 0
		d.is_ko = true
	d.combo_hits += 1
	var hs2 := int(mv["hs"]) + (3 if counter else 0)
	a.hitstop = hs2
	d.hitstop = hs2
	if not is_proj:
		a.move_hit = true
		a.move_confirm = a.move_tick
	if tier == "normal" or tier == "regular" or tier == "style":
		a.meter = mini(MAX_METER, a.meter + dmg_i * 3 + 8)
	d.meter = mini(MAX_METER, d.meter + dmg_i * 3 / 2)
	combo[a.idx]["hits"] += 1
	combo[a.idx]["dmg"] += dmg_i

	var airborne := d.y > 0
	var launch := int(mv["launch"])
	var knock := bool(mv["kd"]) or launch > 0 or airborne or d.is_ko
	var push_v := (int(mv["push"]) + 1) * FP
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
			"slot": String(mv.get("slot", ""))})
		if d.is_ko:
			add_event({"type": "ko_hit", "x": hx, "y": hy, "idx": d.idx, "tier": tier})
		return
	if knock:
		var vy := 1100
		var vxk := a.facing * (250 + int(mv["push"]) * 45)
		if launch > 0:
			vy = launch
			vxk = a.facing * 220
		if airborne:
			d.juggle += 1
			vy = maxi(420, 900 - d.juggle * 120)
			vxk = a.facing * 180
			if d.juggle >= 5:
				d.air_locked = true
		if d.is_ko:
			vy = maxi(vy, 1500)
			vxk = a.facing * 600
		if launch == 0 and not airborne and bool(mv["kd"]) and not d.is_ko:
			vy = 1400
		d.enter_fall(vy, vxk)
	else:
		# a jump-in on a grounded target gets extra stun so the landing normal links (j.H > 5L)
		var jump_in := 9 if (a.y > 0 and d.y <= 0 and not is_proj) else 0
		var stun := maxi(8, remaining + int(mv["adv_h"]) + (2 if counter else 0) + jump_in)
		if not bool(mv["heavy"]) and tier == "normal":
			stun = mini(stun, 12)
		d.enter_hit(stun, not bool(mv["heavy"]))
		# combos stay snappy: little pushback on follow-up hits so links and chains connect
		if hits_so_far >= 1:
			push_v = push_v * 35 / 100
		else:
			push_v = push_v * 75 / 100
		d.vx = a.facing * push_v
		_wall_adjust(a, d, push_v, is_proj)
	var big := bool(mv["heavy"]) or tier != "normal"
	add_event({"type": "hit", "x": hx, "y": hy, "idx": d.idx, "attacker": a.idx, "big": big, "counter": counter,
		"dmg": dmg_i, "tier": tier, "kd": knock, "combo": combo[a.idx]["hits"],
		"combo_dmg": combo[a.idx]["dmg"], "dir": a.facing, "feel": _hit_feel(mv),
		"slot": String(mv.get("slot", ""))})
	if d.is_ko:
		add_event({"type": "ko_hit", "x": hx, "y": hy, "idx": d.idx, "tier": tier})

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
func spawn_projectile(f: Fighter, m: Dictionary) -> void:
	var tier := String(m["tier"])
	var big := tier != "regular"
	var p := {
		"uid": next_uid, "owner": f.idx, "x": f.x + f.facing * 90 * FP, "y": 150 * FP,
		"vx": f.facing * (1000 if not big else 850), "life": 160, "mv": m,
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
		p["age"] = int(p["age"]) + 1
		p["life"] = int(p["life"]) - 1
		var d: Fighter = fighters[1 - int(p["owner"])]
		var a: Fighter = fighters[int(p["owner"])]
		var w := float(p["w"])
		var h := float(p["h"])
		var r := Rect2(float(p["x"]) / FP - w * 0.5, float(p["y"]) / FP - h * 0.5, w, h)
		if d.invuln <= 0 and d.state != Fighter.S_DOWN and d.state != Fighter.S_WAKE and not d.air_locked \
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
	if tier == "super" or tier == "finisher":
		return tier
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

func try_grab(f: Fighter, m: Dictionary) -> void:
	var d: Fighter = fighters[1 - f.idx]
	f.hit_done = true
	if absf(d.px() - f.px()) > 210.0 or d.y > 0 or d.invuln > 0:
		add_event({"type": "whiff", "x": f.px(), "y": 120.0})
		return
	if not (d.is_neutral() or d.state == Fighter.S_BLOCK or d.state == Fighter.S_HIT or d.state == Fighter.S_DASH):
		return
	d.x = f.x + f.facing * 115 * FP
	_apply_hit(f, d, m, null)
	f.hit_done = true

# ----------------------------------------------------------------------------------------------
func hp_ratio(i: int) -> float:
	return float(fighters[i].hp) / float(fighters[i].def.max_hp)
