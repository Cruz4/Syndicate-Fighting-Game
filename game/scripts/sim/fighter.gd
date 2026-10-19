class_name Fighter
extends RefCounted
## One fighter's deterministic state.  All positions/velocities are integers in 1/100 px
## (FP).  World space: +x right, +y UP, floor at y = 0.

enum { S_IDLE, S_WALK, S_CROUCH, S_PREJUMP, S_AIR, S_LAND, S_DASH, S_BACKDASH, S_ATTACK, S_HIT, S_BLOCK,
	S_FALL, S_DOWN, S_WAKE, S_KO, S_WIN, S_INTRO, S_RUN, S_CHARGE, S_EXCHANGE, S_AIR_DASH }

const M_ALL := 0       # neutral: specials, style, normals
const M_CANCEL := 1    # cancel from a normal: specials, style, supers
const M_SUPER := 2     # cancel from a regular special: supers only

const FP := 100
const GRAV := 90
const JUMP_VY := 2250
const DASH_SPEED := 1050
const DASH_TICKS := 15
const BACKDASH_TICKS := 24
const BACKDASH_SPEED := 1240
const RUN_SPEED := 720
const CHARGE_RATE := 9          # meter per tick while powering up (1 bar in ~110 ticks)
const BUFFER := 6
const MAX_AIR_ACTIONS := 2
const MAX_CHAIN := 10
const EXCHANGE_COST := 1000     # L+M side-swap (1 bar)
const SURGE_COST := 2000        # burst out of hitstun (2 bars, once per round)
const SPARK_COST := 1000        # Charge+Parry buff from neutral
const SURGE_BUFF := 180
const AIR_DASH_TICKS := 12
const HIGH_JUMP_VY := 3100
const CHASE_HOME := 2200
const REFLECT_TICKS := 14
const BEHIND_NAMES := ["smoke_screen", "mirror_step", "double_take", "shadow_step", "mist_displace",
	"iron_stand", "swamp_warp", "cyber_drift", "mixtape_teleport", "smoke_illusion", "nitro_dash",
	"spotlight_warp", "glitch_warp", "sonic_warp", "clay_shroud", "flash_warp", "red_shift",
	"packet_shift", "wallfade"]

var def: FighterDef
var idx := 0
var sim = null
var alt := 0                    # cosmetic palette index (view only)

var x := 0
var y := 0
var vx := 0
var vy := 0
var facing := 1
var state := S_IDLE
var state_tick := 0

var hp := 1000
var meter := 0
var hitstop := 0
var hitstun := 0
var hitstun_total := 1
var hit_tick := 0
var hit_light := true
var block_tick := 0
var blockstun := 0
var block_crouch := false
var invuln := 0
var down_ticks := 0
var wake_total := 14
var is_ko := false

var move = null
var move_tick := 0
var move_hit := false
var move_confirm := -99
var hit_done := false
var air_actions := 0
var air_dash_used := false
var chain_depth := 0
var prejump_vx := 0
var snap := false      # started from a cancel / chain: closes the gap to a hit-stunned target
var lunge := false
var last_denied := -1
var charge_ticks := 0
var chase_move = null
var crash_move = null
var surge_ready := true
var exchange_ticks := 0
var high_jump := false
var crash_taken := false
var reflect_ticks := 0
var surge_anim := 0
var clash_open := false

var combo_hits := 0
var juggle := 0
var air_locked := false
var buff := 0
var slow := 0
var flash := 0

var buf := InputBuffer.new()
var anim_clip := "idle"
var anim_cel := 0
var anim_lift := 0.0
var last_x_input := 0

func setup(d: FighterDef, index: int, simulation) -> void:
	def = d
	idx = index
	sim = simulation
	_build_system_moves()
	reset_round(0, 1)
	meter = 0

func reset_round(px: int, face: int) -> void:
	x = px * FP
	y = 0
	vx = 0
	vy = 0
	facing = face
	state = S_IDLE
	state_tick = 0
	hp = def.max_hp
	hitstop = 0
	hitstun = 0
	blockstun = 0
	invuln = 0
	is_ko = false
	move = null
	move_tick = 0
	move_hit = false
	hit_done = false
	combo_hits = 0
	juggle = 0
	air_locked = false
	buff = 0
	slow = 0
	air_actions = 0
	air_dash_used = false
	chain_depth = 0
	lunge = false
	charge_ticks = 0
	surge_ready = true
	exchange_ticks = 0
	high_jump = false
	crash_taken = false
	clash_open = false
	reflect_ticks = 0
	surge_anim = 0
	buf.clear()
	_update_anim()

func px() -> float:
	return float(x) / FP

func py() -> float:
	return float(y) / FP

func fwd_bit() -> int:
	return Inp.RIGHT if facing > 0 else Inp.LEFT

func back_bit() -> int:
	return Inp.LEFT if facing > 0 else Inp.RIGHT

func is_neutral() -> bool:
	return state == S_IDLE or state == S_WALK or state == S_CROUCH

func grounded() -> bool:
	return y <= 0

func set_state(s: int) -> void:
	state = s
	state_tick = 0

## States in which holding back raises a guard.
func can_guard() -> bool:
	match state:
		S_IDLE, S_WALK, S_CROUCH, S_BLOCK, S_LAND, S_PREJUMP, S_RUN:
			return true
		S_BACKDASH:
			return state_tick >= 16
	return false

# ----------------------------------------------------------------------------------------------
func step(inp: int, opp: Fighter) -> void:
	buf.push(inp, facing)
	if flash > 0:
		flash -= 1
	if hitstop > 0:
		hitstop -= 1
		_update_anim()
		return
	state_tick += 1
	if invuln > 0:
		invuln -= 1
	if buff > 0:
		buff -= 1
	if slow > 0:
		slow -= 1
	if reflect_ticks > 0:
		reflect_ticks -= 1
	if surge_anim > 0:
		surge_anim -= 1
	match state:
		S_IDLE, S_WALK, S_CROUCH:
			_tick_neutral(inp, opp)
		S_PREJUMP:
			vx = 0
			if state_tick >= 4:
				vy = HIGH_JUMP_VY if high_jump else JUMP_VY
				vx = prejump_vx
				air_actions = 0
				air_dash_used = false
				high_jump = false
				set_state(S_AIR)
		S_AIR:
			_physics()
			if y <= 0 and vy <= 0:
				_land()
			elif _try_exchange(opp):
				pass
			elif _try_approach(opp):
				pass
			elif _try_chase(opp):
				pass
			elif _try_air_dash(inp):
				pass
			elif air_actions < MAX_AIR_ACTIONS:
				_try_start_move(M_ALL)
		S_LAND:
			vx = 0
			if state_tick >= 4:
				_to_neutral()
		S_DASH:
			vx = facing * (DASH_SPEED if state_tick < DASH_TICKS - 3 else DASH_SPEED / 3)
			var keep_run := (inp & fwd_bit()) != 0 or (inp & Inp.DASH) != 0
			# leave the lunge pose quickly so a held dash becomes a cycling run, not a frozen slide
			if keep_run and state_tick >= 8:
				vx = facing * RUN_SPEED
				set_state(S_RUN)
			elif state_tick >= DASH_TICKS:
				if keep_run:
					vx = facing * RUN_SPEED
					set_state(S_RUN)
				else:
					vx = 0
					_to_neutral()
			elif _try_approach(opp):
				pass
			elif _try_start_move(M_CANCEL):
				pass
		S_RUN:
			_tick_run(inp, opp)
		S_CHARGE:
			_tick_charge(inp, opp)
		S_EXCHANGE:
			invuln = maxi(invuln, 1)
			vx = 0
			if state_tick >= exchange_ticks:
				if y > 0:
					set_state(S_AIR)
				else:
					_to_neutral()
			elif _try_chase(opp):
				pass
			elif _try_start_move(M_CANCEL):
				pass
		S_AIR_DASH:
			_physics()
			if y <= 0 and vy <= 0:
				_land()
			elif state_tick >= AIR_DASH_TICKS:
				set_state(S_AIR)
			elif _try_exchange(opp):
				pass
			elif _try_start_move(M_ALL):
				pass
		S_BACKDASH:
			# hop-back: airborne so lows whiff, long invuln, then a deep slide
			if state_tick < 16:
				vx = -facing * BACKDASH_SPEED
				invuln = maxi(invuln, 1)
			else:
				vx = -facing * 480
			_physics()
			if y < 0:
				y = 0
				vy = 0
			if state_tick >= BACKDASH_TICKS:
				y = 0
				vy = 0
				vx = 0
				_to_neutral()
		S_ATTACK:
			_tick_attack(opp)
		S_HIT:
			if _try_surge(opp):
				pass
			elif clash_open and hit_tick >= 3 and y <= 0 and _try_start_move(M_ALL):
				clash_open = false
			else:
				hit_tick += 1
				hitstun -= 1
				if hit_tick >= 6 and y <= 0:
					var mb := _pressed_button()
					if mb >= 0:
						buf.consume(mb)
						hitstun = maxi(hitstun - 3, 0)
					if buf.pressed(9, BUFFER) and def.parry_move != null and meter >= SURGE_COST / 2:
						buf.consume(9)
						_try_surge(opp)
				vx = vx * 82 / 100
				var was_air := y > 0
				_physics()
				if was_air and y <= 0:
					y = 0
					vx = 0
					vy = 0
					juggle = 0
					air_locked = false
					clash_open = false
					set_state(S_DOWN)
					down_ticks = 9999 if is_ko else 34
					if sim != null:
						sim.add_event({"type": "land", "x": px(), "y": 0.0, "idx": idx, "hard": true})
				elif hitstun <= 0:
					clash_open = false
					if y > 0:
						air_locked = false
						set_state(S_FALL)
					else:
						_to_neutral()
		S_BLOCK:
			if _try_exchange(opp):
				pass
			elif _try_reflect():
				pass
			elif block_tick >= 3 and y <= 0 and _try_start_move(M_ALL):
				pass
			else:
				block_tick += 1
				blockstun -= 1
				vx = vx * 80 / 100
				if blockstun <= 0:
					vx = 0
					_to_neutral()
		S_FALL:
			_physics()
			if y <= 0 and vy <= 0:
				y = 0
				vx = 0
				vy = 0
				set_state(S_DOWN)
				down_ticks = 9999 if is_ko else 38
				juggle = 0
				air_locked = false
				if sim != null:
					sim.add_event({"type": "land", "x": px(), "y": 0.0, "idx": idx, "hard": true})
		S_DOWN:
			invuln = maxi(invuln, 1)
			if not is_ko and state_tick >= down_ticks:
				set_state(S_WAKE)
				wake_total = 14
				invuln = 16
		S_WAKE:
			invuln = maxi(invuln, 1)
			if state_tick >= wake_total:
				combo_hits = 0
				_to_neutral()
		S_KO:
			pass
		S_WIN, S_INTRO:
			vx = 0
	x += vx
	_update_anim()

func _to_neutral() -> void:
	combo_hits = 0
	juggle = 0
	air_locked = false
	chain_depth = 0
	lunge = false
	crash_taken = false
	clash_open = false
	if y > 0:
		set_state(S_AIR)
	elif buf.held(Inp.DOWN):
		set_state(S_CROUCH)
	else:
		set_state(S_IDLE)

func _land() -> void:
	y = 0
	vy = 0
	vx = 0
	air_actions = 0
	air_dash_used = false
	set_state(S_LAND)
	if sim != null:
		sim.add_event({"type": "land", "x": px(), "y": 0.0, "idx": idx, "hard": false})

func _physics() -> void:
	if y > 0 or vy > 0:
		vy -= GRAV
		y += vy
		if y < 0:
			y = 0

func _face_opponent(opp: Fighter) -> void:
	if opp.x > x:
		facing = 1
	elif opp.x < x:
		facing = -1

# ----------------------------------------------------------------------------------------------
func _tick_neutral(inp: int, opp: Fighter) -> void:
	_face_opponent(opp)
	if reflect_ticks > 0:
		vx = 0
		_try_reflect()
		return
	if _try_exchange(opp):
		return
	if _try_approach(opp):
		return
	if _try_crash(opp):
		return
	if _try_reflect():
		vx = 0
		return
	if _try_spark():
		return
	if _try_chase(opp):
		return
	if _try_start_move(M_ALL):
		return
	if buf.pressed(9, BUFFER) and def.parry_move != null:
		buf.consume(9)
		start_move(def.parry_move, false)
		return
	if (inp & Inp.CHARGE) != 0 and meter < MatchSim.MAX_METER and (inp & (Inp.UP | Inp.DOWN)) == 0:
		charge_ticks = 0
		set_state(S_CHARGE)
		vx = 0
		return
	# dashes
	var back_held := (inp & back_bit()) != 0
	if buf.pressed(8, BUFFER):
		buf.consume(8)
		_start_dash(back_held)
		return
	if state != S_CROUCH:
		if buf.double_tap(6, 14):
			_start_dash(false)
			return
		if buf.double_tap(4, 14):
			_start_dash(true)
			return
	if (inp & Inp.UP) != 0:
		high_jump = buf.was_held(Inp.DOWN, 12) and (inp & Inp.DOWN) == 0
		prejump_vx = 0
		if (inp & fwd_bit()) != 0:
			prejump_vx = facing * 520
		elif (inp & back_bit()) != 0:
			prejump_vx = -facing * 460
		set_state(S_PREJUMP)
		vx = 0
		return
	if (inp & Inp.DOWN) != 0:
		if state != S_CROUCH:
			set_state(S_CROUCH)
		vx = 0
		return
	var sp := def.walk_speed
	if buff > 0:
		sp = sp * 125 / 100
	if slow > 0:
		sp = sp * 55 / 100
	if (inp & fwd_bit()) != 0:
		vx = facing * sp
		if state != S_WALK:
			set_state(S_WALK)
	elif (inp & back_bit()) != 0:
		vx = -facing * sp * 80 / 100
		if state != S_WALK:
			set_state(S_WALK)
	else:
		vx = 0
		if state != S_IDLE:
			set_state(S_IDLE)

func _build_system_moves() -> void:
	var clip := "chase" if def.has_clip("chase") else ("dash" if def.has_clip("dash") else "idle")
	chase_move = def._make_move(clip, "Chase", 10, 18, 12, {
		"kind": "chase", "tier": "regular", "dmg": 110, "hs": 10, "push": 3,
		"launch": 1600, "level": "mid", "slot": "chase", "air": true
	})
	var grab_clip := "crash" if def.has_clip("crash") else ("heavy_normal" if def.has_clip("heavy_normal") else clip)
	crash_move = def._make_move(grab_clip, "Crash Grab", 11, 2, 22, {
		"kind": "grab", "tier": "regular", "dmg": 150, "hs": 12, "push": 8,
		"launch": 1550, "level": "mid", "slot": "crash", "unblockable": true,
		"kd": true, "heavy": true, "wall_bounce": true
	})

func _try_chase(opp: Fighter) -> bool:
	if opp == null or opp.state != S_HIT or chase_move == null:
		return false
	if not buf.pressed(8, BUFFER):
		return false
	_start_chase(opp, true)
	return true

func _try_approach(opp: Fighter) -> bool:
	if opp == null or chase_move == null:
		return false
	if not buf.chord(5, 6, BUFFER, 3):
		return false
	_start_chase(opp, false)
	return true

func _start_chase(opp: Fighter, from_dash: bool = true) -> void:
	if from_dash:
		buf.consume(8)
	else:
		buf.consume(5)
		buf.consume(6)
	buf.clear_dirs()
	start_move(chase_move, true)
	if sim != null:
		sim.add_event({"type": "chase", "idx": idx, "x": px(), "y": py()})

func _try_crash(opp: Fighter) -> bool:
	if opp == null or crash_move == null or y > 0:
		return false
	if not buf.chord(4, 7, BUFFER, 3):
		return false
	if opp.crash_taken:
		return false
	buf.consume(4)
	buf.consume(7)
	start_move(crash_move, state == S_ATTACK)
	return true

func _try_reflect() -> bool:
	if reflect_ticks > 0:
		return false
	if not is_blocking_input():
		return false
	if not buf.pressed(7, BUFFER):
		return false
	if sim == null:
		return false
	var incoming := false
	for p in sim.projs:
		if int(p["owner"]) == idx:
			continue
		if absi(int(p["x"]) - x) < 320 * FP:
			p["owner"] = idx
			p["vx"] = -int(p["vx"])
			p["dir"] = -int(p["dir"])
			incoming = true
	if not incoming:
		return false
	buf.consume(7)
	reflect_ticks = REFLECT_TICKS
	sim.add_event({"type": "reflect", "idx": idx, "x": px(), "y": py()})
	return true

func _try_exchange(opp: Fighter) -> bool:
	if opp == null:
		return false
	if not buf.chord(4, 5, BUFFER, 3):
		return false
	if meter < EXCHANGE_COST:
		_denied(4)
		return false
	buf.consume(4)
	buf.consume(5)
	meter -= EXCHANGE_COST
	var from_block := state == S_BLOCK
	invuln = 16
	move = null
	blockstun = 0
	var dest := opp.x + (1 if opp.x >= x else -1) * 130 * FP
	var lim := (MatchSim.STAGE_HALF - 60) * FP
	dest = clampi(dest, -lim, lim)
	if sim != null:
		sim.add_event({"type": "exchange", "idx": idx, "x0": px(), "x1": float(dest) / float(FP),
			"y": py(), "guard": from_block})
	x = dest
	y = maxi(y, opp.y)
	_face_opponent(opp)
	set_state(S_EXCHANGE)
	exchange_ticks = 20 if from_block else 8
	return true

func _try_spark() -> bool:
	if (buf.masks[buf.head] & Inp.CHARGE) == 0 or not buf.pressed(9, BUFFER):
		return false
	if meter < SPARK_COST:
		_denied(9)
		return false
	buf.consume(9)
	meter -= SPARK_COST
	buff = SURGE_BUFF
	if def.has_clip("surge"):
		surge_anim = def.clip_total("surge")
	if sim != null:
		sim.add_event({"type": "surge", "idx": idx, "x": px(), "y": py(), "break": false})
	return true

func _try_surge(opp: Fighter) -> bool:
	if not surge_ready or not buf.pressed(9, BUFFER):
		return false
	if meter < SURGE_COST:
		_denied(9)
		return false
	buf.consume(9)
	meter -= SURGE_COST
	surge_ready = false
	invuln = 22
	buff = SURGE_BUFF
	if def.has_clip("surge"):
		surge_anim = def.clip_total("surge")
	hitstun = 0
	move = null
	if opp != null and (opp.state == S_ATTACK or opp.state == S_DASH or opp.state == S_AIR_DASH):
		opp.hit_done = true
		opp.enter_hit(28, false)
		opp.vx = (1 if opp.x > x else -1) * 1100
		opp.vy = 800
		if opp.y <= 0:
			opp.y = 1
	if sim != null:
		sim.add_event({"type": "surge", "idx": idx, "x": px(), "y": py(), "break": true})
	vx = 0
	set_state(S_IDLE)
	return true

## One air dash per jump: dash button, 66 forward, or 44 back.
func _try_air_dash(inp: int) -> bool:
	if air_dash_used or y <= 0:
		return false
	var back := false
	if buf.pressed(8, BUFFER):
		buf.consume(8)
		back = (inp & back_bit()) != 0
	elif buf.double_tap(4, 14):
		back = true
	elif buf.double_tap(6, 14):
		back = false
	else:
		return false
	_start_air_dash(back)
	return true

func _start_air_dash(back: bool) -> void:
	buf.clear_dirs()
	air_dash_used = true
	if back:
		invuln = maxi(invuln, 6)
		vx = -facing * BACKDASH_SPEED
	else:
		vx = facing * DASH_SPEED
	vy = maxi(vy, 280)
	set_state(S_AIR_DASH)
	if sim != null:
		sim.add_event({"type": "air_dash", "idx": idx, "x": px(), "y": py(), "dir": -facing if back else facing})

func _start_dash(back: bool) -> void:
	buf.clear_dirs()
	if back:
		set_state(S_BACKDASH)
		invuln = 14
		y = maxi(y, 8)
		vy = 520
		vx = -facing * BACKDASH_SPEED
		if sim != null:
			sim.add_event({"type": "dash", "x": px(), "y": py(), "idx": idx, "dir": -facing})
	else:
		set_state(S_DASH)
		if sim != null:
			sim.add_event({"type": "dash", "x": px(), "y": py(), "idx": idx, "dir": facing})

## Sprint: entered from a forward dash while forward (or dash) stays held.
func _tick_run(inp: int, opp: Fighter) -> void:
	if (inp & fwd_bit()) == 0 and (inp & Inp.DASH) == 0:
		vx = vx / 2
		set_state(S_IDLE)
		return
	if _try_exchange(opp):
		return
	if _try_approach(opp):
		return
	if _try_crash(opp):
		return
	if _try_chase(opp):
		return
	if _try_start_move(M_ALL):
		return
	if (inp & Inp.UP) != 0:
		prejump_vx = facing * 820
		set_state(S_PREJUMP)
		vx = 0
		return
	vx = facing * (RUN_SPEED * 125 / 100 if buff > 0 else RUN_SPEED)
	if state_tick % 7 == 3 and sim != null:
		sim.add_event({"type": "run_dust", "x": px(), "y": 0.0, "idx": idx, "dir": facing})

## Hold CHARGE to power up the super meter.  Any attack input cancels it; being hit ends it.
func _tick_charge(inp: int, opp: Fighter) -> void:
	vx = 0
	_face_opponent(opp)
	if (inp & Inp.CHARGE) == 0 or meter >= MatchSim.MAX_METER:
		_to_neutral()
		return
	if _try_spark():
		return
	if _try_start_move(M_ALL):
		return
	var before := meter / 1000
	meter = mini(MatchSim.MAX_METER, meter + CHARGE_RATE)
	charge_ticks += 1
	if sim != null:
		if charge_ticks % 5 == 1:
			sim.add_event({"type": "charge", "x": px(), "y": 0.0, "idx": idx, "level": meter / 1000})
		if meter / 1000 > before:
			sim.add_event({"type": "charge_bar", "x": px(), "y": 0.0, "idx": idx, "level": meter / 1000})

# ----------------------------------------------------------------------------------------------
# Move selection
# ----------------------------------------------------------------------------------------------
func _denied(bi: int) -> void:
	var pt := buf.press_tick[bi]
	if pt != last_denied and sim != null:
		last_denied = pt
		sim.add_event({"type": "nometer", "idx": idx, "x": px(), "y": py()})

func _try_start_move(mode: int) -> bool:
	var air := y > 0
	var cancel := mode != M_ALL
	for m in def.specials:
		if bool(m["air_only"]) != air:
			continue
		if mode == M_SUPER and String(m["tier"]) == "regular":
			continue
		var bi := int(m["btn"])
		if not buf.pressed(bi, BUFFER):
			continue
		var mot: PackedInt32Array = m["mot"]
		var ok := false
		if mot.size() == 2 and mot[0] == mot[1] and (mot[0] == 6 or mot[0] == 4 or mot[0] == 2):
			ok = buf.double_tap(mot[0], 18) or (mot[0] == 6 and (state == S_DASH or state == S_RUN) and state_tick < 16)
		else:
			ok = buf.motion(mot, 8 + 5 * mot.size())
		if not ok:
			continue
		if meter < int(m["cost"]):
			_denied(bi)
			continue
		if air and air_actions >= MAX_AIR_ACTIONS:
			continue
		start_move(m, cancel)
		return true
	# Y: signature move
	if def.style_move != null and not air and buf.pressed(Inp.BTN_STYLE, BUFFER):
		if meter >= int(def.style_move["cost"]):
			buf.consume(Inp.BTN_STYLE)
			start_move(def.style_move, cancel)
			return true
		_denied(Inp.BTN_STYLE)
	if cancel:
		return false
	# normals
	var b := _pressed_button()
	if b < 0:
		return false
	# Blink is back + M so standing M can be a medium punch
	if b == 5 and not air and buf.held(back_bit()) and def.blink_move != null:
		if meter >= int(def.blink_move["cost"]):
			buf.consume(5)
			start_move(def.blink_move, false)
			return true
		_denied(5)
		return false
	var slot := _slot_for(b, air, "")
	if not def.normals.has(slot):
		return false
	if air and air_actions >= MAX_AIR_ACTIONS:
		return false
	buf.consume(b)
	start_move(def.normals[slot], false)
	return true

func _pressed_button() -> int:
	if buf.pressed(6, BUFFER):
		return 6
	if buf.pressed(7, BUFFER):
		return 7
	if buf.pressed(4, BUFFER):
		return 4
	if buf.pressed(5, BUFFER):
		return 5
	return -1

## Normal slot for a pressed button.  `cur` is the slot we are cancelling from (light variants).
func _slot_for(b: int, air: bool, cur: String) -> String:
	var letter: String = ["L", "M", "H", "K"][b - 4]
	if air:
		return "j" + letter
	if buf.held(Inp.DOWN):
		return "2" + letter
	var fwd := buf.held(fwd_bit())
	var back := buf.held(back_bit())
	if cur != "":
		var follow := _follow_slot(cur, letter)
		if follow != "" and def.normals.has(follow):
			return follow
	if fwd and def.normals.has("6" + letter):
		return "6" + letter
	if back and def.normals.has("4" + letter):
		return "4" + letter
	return "5" + letter

func _follow_slot(cur: String, letter: String) -> String:
	# Same button: auto-combo next piece. Other button: that button's follow-up pose.
	var cur_l := cur.substr(cur.length() - 1, 1)
	if cur_l == "2" or cur_l == "3":
		cur_l = "L"
	if letter == "L":
		match cur:
			"5L", "6L", "4L", "2L":
				return "5L2"
			"5L2":
				return "5L3"
			_:
				return "5L2" if def.normals.has("5L2") else "5L"
	if letter == cur_l:
		var tagged := "5" + letter + "f"
		if def.normals.has(tagged):
			return tagged
	var tagged2 := "5" + letter + "f"
	if def.normals.has(tagged2):
		return tagged2
	return "5" + letter

## Chain (gatling) into another normal after the current one connected.
func _try_chain() -> bool:
	var cur := String(move["slot"])
	if cur == "" or chain_depth >= MAX_CHAIN:
		return false
	var b := _pressed_button()
	if b < 0:
		return false
	var air := y > 0
	var slot := _slot_for(b, air, cur)
	if not def.normals.has(slot):
		slot = "5" + ["L", "M", "H", "K"][b - 4]
	if not def.normals.has(slot):
		return false
	var nm: Dictionary = def.normals[slot]
	buf.consume(b)
	var depth := chain_depth + 1
	start_move(nm, true)
	chain_depth = depth
	if sim != null:
		sim.add_event({"type": "chain", "idx": idx, "x": px(), "y": py(), "depth": depth, "slot": slot})
	return true

func start_move(m: Dictionary, cancel: bool, chained: bool = false) -> void:
	var carry := vx if (state == S_RUN or state == S_DASH) else 0
	move = m
	move_tick = 0
	move_hit = false
	hit_done = false
	move_confirm = -99
	meter = maxi(0, meter - int(m["cost"]))
	clash_open = false
	if not chained and not cancel:
		chain_depth = 0
	if int(m["btn"] if m.has("btn") else 0) >= 4:
		buf.consume(int(m["btn"]))
	buf.clear_dirs()
	set_state(S_ATTACK)
	lunge = false
	snap = cancel
	if y <= 0:
		vx = 0
		if carry != 0 and String(m["tier"]) == "normal":
			vx = carry * 70 / 100
			lunge = true
		if sim != null and not cancel:
			var o = sim.fighters[1 - idx]
			_face_opponent(o)
	else:
		air_actions += 1
	var kind := String(m["kind"])
	# Cancelling a confirmed hit into a special / super is a guaranteed combo: the target stays in
	# hitstun until the cancel's first active frame (this is what makes "xx" routes land).
	if cancel and sim != null and not bool(m["style"]) and String(m["tier"]) != "normal":
		var tgt: Fighter = sim.fighters[1 - idx]
		if tgt.state == S_HIT and tgt.y <= 0 and kind != "projectile" and kind != "buff" and kind != "parry":
			tgt.hitstun = maxi(tgt.hitstun, int(m["startup"]) + 3)
	if kind == "rising" or kind == "teleport":
		invuln = maxi(invuln, int(m["tele_at"]) + (4 if kind == "rising" else 3))
	var tier := String(m["tier"])
	if tier == "super" or tier == "finisher":
		if sim != null:
			sim.add_event({"type": "super", "idx": idx, "x": px(), "y": py(), "name": m["name"], "tier": tier,
				"clip": String(m.get("clip", "")), "sound": String(m.get("sound", ""))})
			sim.super_freeze(idx, 34 if tier == "super" else 52)
	elif bool(m["style"]) and not chained and sim != null:
		sim.add_event({"type": "style", "idx": idx, "x": px(), "y": py(), "name": m["name"],
			"clip": String(m.get("clip", "")), "sound": String(m.get("sound", ""))})
	if sim != null and tier != "super" and tier != "finisher" and not bool(m.get("style", false)):
		sim.add_event({"type": "vo_attack", "idx": idx, "name": String(m["name"]), "tier": tier,
			"slot": String(m.get("slot", "")), "kind": kind, "clip": String(m.get("clip", "")),
			"sound": String(m.get("sound", ""))})

func hit_active() -> bool:
	if state != S_ATTACK or move == null:
		return false
	if int(move["active"]) <= 0:
		return false
	if String(move["kind"]) == "parry":
		return false
	return move_tick >= int(move["startup"]) and move_tick < int(move["startup"]) + int(move["active"])

func parry_active() -> bool:
	if state != S_ATTACK or move == null:
		return false
	if String(move["kind"]) != "parry":
		return false
	var s := int(move["startup"])
	return move_tick >= s and move_tick < s + maxi(int(move["active"]), 12)

func perfect_parry() -> bool:
	return parry_active() and move_tick < int(move["startup"]) + 3

func _tick_attack(opp: Fighter) -> void:
	var m: Dictionary = move
	var kind := String(m["kind"])
	var s := int(m["startup"])
	var a := int(m["active"])
	var t := move_tick
	var tier := String(m["tier"])
	# ---- cancels once the move has connected (hit or block)
	if move_hit:
		var since := t - move_confirm
		if tier == "normal":
			if since < 18 and _try_start_move(M_CANCEL):
				return
			if _try_chain():
				return
			if _try_exchange(opp):
				return
			if _try_approach(opp):
				return
			if _try_crash(opp):
				return
			if since < 18 and (buf.pressed(8, BUFFER) or buf.double_tap(6, 12)):
				if opp.state == S_HIT:
					_start_chase(opp, true)
				elif y <= 0:
					buf.consume(8)
					_start_dash(false)
				return
			if since < 22 and y <= 0 and String(m["slot"]) == "2H" and buf.held(Inp.UP):
				prejump_vx = 0
				if buf.held(fwd_bit()):
					prejump_vx = facing * 520
				move = null
				set_state(S_PREJUMP)
				return
		elif tier == "regular" and since < 16 and _try_start_move(M_SUPER):
			return
	match kind:
		"chase":
			if opp != null:
				var tx := opp.x
				var ty := opp.y + 70 * FP
				x += clampi((tx - x) / 3, -CHASE_HOME, CHASE_HOME)
				y += clampi((ty - y) / 3, -1600, 1600)
				if y < 0:
					y = 0
				vx = 0
				vy = 0
				_face_opponent(opp)
		"dash":
			if t >= s and t < s + maxi(a, 6):
				vx = facing * (2400 if tier != "regular" else 1900)
			else:
				vx = vx * 70 / 100
		"rising":
			if t == s:
				vy = 1700
				vx = facing * 150
				if sim != null:
					sim.add_event({"type": "launch_fx", "x": px(), "y": 0.0, "idx": idx})
			elif t > s:
				vx = vx * 95 / 100
		"divekick":
			if t < s:
				vy = 0
				vx = 0
			elif t == s:
				vy = -1500
				vx = facing * 950
		"teleport":
			if t == int(m["tele_at"]):
				_do_teleport(opp, String(m["tier"]) == "blink")
		"projectile":
			if t == s and sim != null:
				sim.spawn_projectile(self, m)
		"grab":
			if t == s and sim != null:
				sim.try_grab(self, m)
		"buff":
			if t == s:
				buff = 300
				if sim != null:
					sim.add_event({"type": "buff", "idx": idx, "x": px(), "y": py()})
		_:
			if y <= 0:
				vx = vx * (88 if lunge else 60) / 100
	# ---- homing: strong moves and chained moves close the gap while winding up, so they reach
	if t < s and y <= 0 and opp != null and kind in ["strike", "rising", "grab"]:
		var cap := 0
		if tier == "finisher":
			cap = 3400
		elif tier == "super":
			cap = 2600
		elif tier == "regular" or tier == "style":
			cap = 1700
		elif snap and (opp.state == S_HIT or opp.state == S_BLOCK):
			cap = 1500
		elif tier == "normal":
			cap = 520
		if cap > 0 and ((opp.x > x) == (facing > 0)):
			var want := push_half() + opp.push_half() + 10.0
			var gap := absf(float(opp.x - x)) / float(MatchSim.FP) - want
			if gap > 0.0:
				var step := mini(int(gap * float(MatchSim.FP)) / maxi(s - t, 1) + 1, cap)
				x += facing * step
	if kind != "chase" and (y > 0 or vy > 0):
		_physics()
		if y <= 0 and vy <= 0:
			y = 0
			vx = 0
			if bool(m["air"]) or kind == "divekick":
				move = null
				_land()
				return
	move_tick += 1
	if move_tick >= int(m["total"]):
		var nx = m["next"]
		if nx != null and (not bool(nx["req_hit"]) or move_hit):
			_face_opponent(opp)
			start_move(nx, true, true)
			return
		move = null
		vx = 0
		if y > 0:
			set_state(S_AIR)
		else:
			_to_neutral()

func _do_teleport(opp: Fighter, is_blink: bool) -> void:
	var from_x := px()
	var tx := from_x
	var dirn := 1.0 if opp.px() >= from_x else -1.0
	var gap := absf(opp.px() - from_x)
	var behind := BEHIND_NAMES.has(String(move["clip"]))
	if is_blink:
		var inp := buf.masks[buf.head]
		if (inp & fwd_bit()) != 0:
			behind = false
		elif (inp & back_bit()) != 0:
			tx = from_x - facing * 300.0
			behind = false
			gap = -1.0
		else:
			behind = true
	if tx == from_x:
		if behind:
			tx = opp.px() + dirn * 130.0
		else:
			tx = from_x + dirn * minf(340.0, maxf(0.0, gap - 120.0))
	var lim := float(MatchSim.STAGE_HALF - 60)
	tx = clampf(tx, -lim, lim)
	if sim != null:
		sim.add_event({"type": "teleport", "x0": from_x, "x1": tx, "y": py(), "idx": idx})
	x = int(tx * FP)
	_face_opponent(opp)

# ----------------------------------------------------------------------------------------------
# Boxes
# ----------------------------------------------------------------------------------------------
func hurt_rect() -> Rect2:
	var top := def.idle_top * 0.94
	var bottom := 0.0
	var core = def.cel_box(anim_clip, anim_cel, "core")
	if core != null:
		top = clampf(float(core[3]) - 12.0, 70.0, def.idle_top)
		bottom = maxf(float(core[1]) - anim_lift, 0.0)
		top -= anim_lift
	if state == S_DOWN or state == S_KO:
		top = 70.0
	var half := 58.0 * maxf(def.scale, 0.9)
	if state == S_DOWN or state == S_KO or state == S_FALL:
		half = 70.0
	return Rect2(px() - half, py() + bottom, half * 2.0, maxf(top - bottom, 30.0))

func rect_for(m: Dictionary) -> Rect2:
	var hb: Array = m["hitbox"]
	var vs := 1.0
	if move != null:
		vs = clampf(def.idle_top / maxf(def.cel_height(String(m["clip"]), anim_cel), 80.0), 0.88, 1.12)
	var x1 := float(hb[0]) * vs
	var y1 := float(hb[1]) * vs
	var x2 := float(hb[2]) * vs
	var y2 := float(hb[3]) * vs
	var p := px()
	var rx1 := p + x1 if facing > 0 else p - x2
	var rx2 := p + x2 if facing > 0 else p - x1
	return Rect2(rx1, py() + y1, rx2 - rx1, y2 - y1)

func attack_rect() -> Rect2:
	return rect_for(move)

## Would move `m`, started right now, overlap the opponent's current hurtbox?
func would_hit(m: Dictionary, opp: Fighter) -> bool:
	if int(m["active"]) <= 0:
		return false
	return rect_for(m).grow(-4.0).intersects(opp.hurt_rect())

func push_half() -> float:
	return def.push

# ----------------------------------------------------------------------------------------------
# Called by the match when this fighter is struck
# ----------------------------------------------------------------------------------------------
func enter_hit(ticks: int, light: bool) -> void:
	clash_open = false
	hitstun = ticks
	hitstun_total = maxi(ticks, 1)
	hit_tick = 0
	hit_light = light
	move = null
	set_state(S_HIT)
	flash = 3

func enter_clash(ticks: int) -> void:
	clash_open = true
	hitstun = ticks
	hitstun_total = maxi(ticks, 1)
	hit_tick = 0
	hit_light = true
	move = null
	hit_done = true
	set_state(S_HIT)
	flash = 2
	invuln = maxi(invuln, 5)

func enter_block(ticks: int, crouch: bool) -> void:
	blockstun = ticks
	block_tick = 0
	block_crouch = crouch
	move = null
	set_state(S_BLOCK)

func enter_fall(vel_y: int, vel_x: int) -> void:
	move = null
	vy = vel_y
	vx = vel_x
	if y <= 0:
		y = 1
	set_state(S_FALL)
	flash = 3

func is_blocking_input() -> bool:
	return (buf.masks[buf.head] & back_bit()) != 0

# ----------------------------------------------------------------------------------------------
# Animation selection (pure function of sim state)
# ----------------------------------------------------------------------------------------------
func _update_anim() -> void:
	anim_lift = 0.0
	var c := "idle"
	var cel := 0
	if reflect_ticks > 0 and def.has_clip("reflect"):
		c = "reflect"
		cel = def.cel_at("reflect", REFLECT_TICKS - reflect_ticks, false)
		anim_clip = c
		anim_cel = clampi(cel, 0, def.clip_cels(c) - 1)
		return
	if surge_anim > 0 and def.has_clip("surge") and (state == S_IDLE or state == S_WALK):
		c = "surge"
		cel = def.cel_at("surge", def.clip_total("surge") - surge_anim, false)
		anim_clip = c
		anim_cel = clampi(cel, 0, def.clip_cels(c) - 1)
		return
	match state:
		S_IDLE:
			c = "idle"
			cel = def.cel_at("idle", state_tick)
		S_INTRO:
			if def.has_clip("intro"):
				c = "intro"
				cel = def.cel_at("intro", state_tick, false)
			else:
				c = "idle"
				cel = def.cel_at("idle", state_tick)
		S_WIN:
			c = "idle"
			cel = def.cel_at("idle", state_tick)
		S_WALK:
			c = "walk_forward" if vx * facing >= 0 else "walk_backward"
			if not def.has_clip(c):
				c = "idle"
			cel = def.cel_at(c, state_tick * 2)
		S_CROUCH:
			c = "crouch"
			cel = def.cel_at("crouch", state_tick, false)
		S_PREJUMP:
			c = "jump"
			cel = 0
		S_AIR:
			c = "jump"
			cel = 1 if vy > 900 else (2 if vy > -900 else 3)
		S_LAND:
			c = "jump"
			cel = 4 if state_tick < 2 else 5
		S_DASH:
			c = "dash"
			cel = def.cel_scaled("dash", state_tick, 10)
		S_RUN:
			c = "walk_forward" if def.has_clip("walk_forward") else "run"
			if not def.has_clip(c):
				c = "dash" if def.has_clip("dash") else "idle"
			cel = def.cel_at(c, state_tick * 3)
		S_CHARGE:
			c = "charge" if def.has_clip("charge") else "crouch"
			cel = def.cel_at(c, state_tick)
		S_EXCHANGE:
			c = "exchange" if def.has_clip("exchange") else ("dash" if def.has_clip("dash") else "idle")
			cel = def.cel_at(c, state_tick)
		S_AIR_DASH:
			c = "dash" if def.has_clip("dash") else "jump"
			cel = def.cel_scaled(c, state_tick, AIR_DASH_TICKS)
		S_BACKDASH:
			c = "walk_backward" if def.has_clip("walk_backward") else "idle"
			cel = def.cel_at(c, state_tick * 2)
		S_ATTACK:
			if move != null:
				c = String(move["clip"])
				cel = def.move_cel(move, move_tick)
		S_HIT:
			c = "light_hit_reaction" if hit_light else "heavy_hit_reaction"
			cel = def.cel_scaled(c, hit_tick, hitstun_total + 2)
		S_BLOCK:
			if block_crouch:
				c = "crouch_block" if def.has_clip("crouch_block") else "crouch"
				cel = def.cel_at(c, block_tick, true)
			else:
				c = "stand_block" if def.has_clip("stand_block") else "counter_parry"
				cel = def.cel_at(c, block_tick, true)
		S_FALL:
			c = "knockout"
			cel = mini(def.cel_at("knockout", state_tick, false), 4)
		S_DOWN:
			c = "knockout"
			cel = 5 + mini(state_tick / 5, 2)
		S_WAKE:
			c = "knockout"
			cel = 7 - mini(state_tick * 4 / maxi(wake_total, 1), 3)
		S_KO:
			c = "knockout"
			cel = def.clip_cels("knockout") - 1
	if not def.has_clip(c):
		c = "idle"
	anim_clip = c
	anim_cel = clampi(cel, 0, def.clip_cels(c) - 1)
