class_name Fighter
extends RefCounted
## One fighter's deterministic state.  All positions/velocities are integers in 1/100 px
## (FP).  World space: +x right, +y UP, floor at y = 0.

const ClassKit := preload("res://scripts/sim/class_kit.gd")

enum { S_IDLE, S_WALK, S_CROUCH, S_PREJUMP, S_AIR, S_LAND, S_DASH, S_BACKDASH, S_ATTACK, S_HIT, S_BLOCK,
	S_FALL, S_DOWN, S_WAKE, S_KO, S_WIN, S_INTRO, S_RUN, S_CHARGE, S_EXCHANGE, S_AIR_DASH }

const M_ALL := 0       # neutral: specials, style, normals
const M_CANCEL := 1    # cancel from a normal: specials, style, supers
const M_SUPER := 2     # cancel from a regular special: supers only

const FP := 100
const GRAV := 90
const JUMP_VY := 2250
const DASH_SPEED := 1180
const DASH_TICKS := 15
const BACKDASH_TICKS := 26
const BACKDASH_SPEED := 1620
const RUN_SPEED := 1020
const SPD_WALK_REF := 450
const CHARGE_RATE := 9          # meter per tick while powering up (1 bar in ~110 ticks)
const BUFFER := 6
const MAX_AIR_ACTIONS := 2
const MAX_AIR_MOBILITY := 1     # double jump XOR air dash, not both
const MAX_CHAIN := 80
const EXCHANGE_COST := 1000     # L+M side-swap (1 bar)
const SURGE_COST := 2000        # burst out of hitstun (2 bars, once per round)
const RIPPLE_COST := 1000       # LB+RB out of block or hitstun (1 bar)
const RIPPLE_SPEED := 2600
const SPARK_COST := 1000        # Charge+Parry buff from neutral
const DASH_METER := 200         # forward dash / air dash
const BACKDASH_METER := 120     # back step â€” cheaper than a dash
const SURGE_BUFF := 180
const AIR_DASH_TICKS := 12
const THROW_FWD := 0
const THROW_UP := 1
const THROW_BACK := 3
const THROW_LEFT := -2
const THROW_RIGHT := 2
const THROW_DOWN := 4          # air throw only: slam them into the floor
const AIR_THROW_HOLD := 14     # both hang in the air this long, then the toss
const DOWN_MIN := 18
const DOWN_MAX := 54
const WAKE_NORMAL := 16
const WAKE_QUICK := 10
const WAKE_INVULN := 8
const WAKE_QUICK_INVULN := 3
const HIGH_JUMP_VY := 3100
const CHASE_HOME := 2200
const REFLECT_TICKS := 14
const THROW_RANGE := 248.0
const THROW_JUGGLE_RANGE := 360.0
const THROW_RUSH_MAX := 14
## Throw, then one follow-up (chase grab or air grab). The third needs the victim to reach neutral.
const MAX_THROW_CHAIN := 2
## While flying from a throw the victim may recover with a button / parry / block in this window.
const THROWN_RECOVER_FROM := 10
const THROWN_RECOVER_TO := 34
const THROW_INPUT_WIN := 12
const THROW_INPUT_SLACK := 7
const AIR_THROW_LAND := 10
const AIR_THROW_HEIGHT := 280.0 # px: same-level air grab window
## Heavy (B) cocks a few frames in, then holds. Two seconds is a full charge.
const HEAVY_COCK := 4
const HEAVY_FULL := 120
const HEAVY_HOLD_NEED := 8
## A combo charge keeps the opponent stunned only this long. Past that, they can get out.
const COMBO_CHARGE_GRACE := 48
## R-trigger follow-ups open after the hit, with a gap the opponent can block.
const STYLE_FOLLOW_FROM := 10
const STYLE_FOLLOW_TO := 26
const DOUBLE_JUMP_FLIP := 8     # hold the somersault on the second hop
const LAND_DEFAULT := 4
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
var wake_invuln_frames := 8
var is_ko := false

var move = null
var move_tick := 0
var move_hit := false
var move_blocked := false
var whiff_pad := 0
var move_confirm := -99
var hit_done := false
var strike_landed := 0
var air_actions := 0
var air_dash_used := false
var air_mobility_used := false
var double_jumped := false
var double_jump_tick := 0
var chain_depth := 0
var prejump_vx := 0
var jump_dir := 0		# -1 back jump, 0 neutral, 1 forward jump
var jump_vy0 := 0		# takeoff speed, drives which arc cel plays (view only)
var land_dir := 0		# jump_dir at touchdown, picks the landing cels (view only)
var snap := false      # started from a cancel / chain: closes the gap to a hit-stunned target
var lunge := false
var last_denied := -1
var charge_ticks := 0
var heavy_cocked := false
var heavy_charge := 0
var heavy_hold := 0
var combo_charge := false
var style_gate := -9999
var tele_gate := -9999
var chase_move = null
var crash_move = null
var ripple_move = null
var throw_move = null
var air_throw_move = null
var throw_rush := false
var throw_rush_ticks := 0
## Throws landed on this fighter since they last reached neutral. Capped by MAX_THROW_CHAIN so a
## throw can never be looped forever.
var throw_chain := 0
## This fighter's current throw was started from a dash / run / chase, which is the only way a
## grounded thrower may catch someone who is still flying from the last throw.
var chase_grab := false
## Chases already landed on this fighter since they last touched the ground. One per juggle.
var chase_taken := 0
var land_lag := LAND_DEFAULT
var land_wait := LAND_DEFAULT
var hit_pose := ""
var tumble_kind := 0
var tumble_sign := 1
var grab_hold := 0
var throw_dir := 0
var throw_tossed := false
var surge_ready := true
var exchange_ticks := 0
var high_jump := false
var crash_taken := false
var reflect_ticks := 0
var surge_anim := 0
var clash_open := false
## Frames two bodies are allowed to overlap after a chase slam.
var body_bump := 0

var combo_hits := 0
var stat_dealt := 0
var stat_taken := 0
var stat_best_combo := 0
var stat_supers := 0
var stat_parries := 0
var juggle := 0
var air_locked := false
var buff := 0
## Ticks the current buff started with (Surge/Spark 180, buff supers 300). The HUD bar drains against it.
var buff_total := 0
## What granted the buff, for the HUD chip: "SURGE", "SPARK" or the buff super's name.
var buff_src := ""
var slow := 0
var flash := 0

var buf := InputBuffer.new()
var anim_clip := "idle"
var anim_cel := 0
var anim_lift := 0.0
var last_x_input := 0
var clip_owner: FighterDef
var form_timer := 0
var form_timer_on := false
var form_start_delay := 0
var pending_base_return := false
var cashout_pending := false
var form_base_id := ""
var form_scale := 1.0
var form_bonus := 1.0
var locked_max_hp := 1000
var locked_dmg := 1.0
## Damage taken since the round started. A killing blow is PERFECT when this is still 0.
var round_hurt := 0

func setup(d: FighterDef, index: int, simulation) -> void:
	def = d
	clip_owner = d
	idx = index
	sim = simulation
	form_base_id = String(d.raw.get("form_base", d.id))
	if form_base_id == "":
		form_base_id = d.id
	locked_max_hp = d.max_hp
	locked_dmg = d.dmg_mult
	_build_system_moves()
	reset_round(0, 1)
	meter = 0
	stat_dealt = 0
	stat_taken = 0
	stat_best_combo = 0
	stat_supers = 0
	stat_parries = 0

func reset_round(px: int, face: int) -> void:
	x = px * FP
	y = 0
	vx = 0
	vy = 0
	facing = face
	state = S_IDLE
	state_tick = 0
	if def.id != form_base_id and form_base_id != "":
		apply_form(form_base_id)
	hp = locked_max_hp
	round_hurt = 0
	form_scale = 1.0
	form_bonus = 1.0
	form_timer = 0
	form_timer_on = false
	form_start_delay = 0
	pending_base_return = false
	cashout_pending = false
	hitstop = 0
	hitstun = 0
	blockstun = 0
	invuln = 0
	is_ko = false
	move = null
	move_tick = 0
	move_hit = false
	move_blocked = false
	whiff_pad = 0
	hit_done = false
	strike_landed = 0
	hit_pose = ""
	tumble_kind = 0
	tumble_sign = 1
	grab_hold = 0
	throw_dir = 0
	throw_tossed = false
	throw_rush = false
	throw_rush_ticks = 0
	land_lag = LAND_DEFAULT
	land_wait = LAND_DEFAULT
	combo_hits = 0
	juggle = 0
	air_locked = false
	buff = 0
	buff_total = 0
	buff_src = ""
	slow = 0
	air_actions = 0
	air_dash_used = false
	air_mobility_used = false
	double_jumped = false
	double_jump_tick = 0
	chain_depth = 0
	lunge = false
	charge_ticks = 0
	heavy_cocked = false
	heavy_charge = 0
	heavy_hold = 0
	combo_charge = false
	style_gate = -9999
	surge_ready = true
	exchange_ticks = 0
	high_jump = false
	jump_dir = 0
	jump_vy0 = 0
	land_dir = 0
	crash_taken = false
	chase_taken = 0
	clash_open = false
	body_bump = 0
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

## States in which holding back raises a guard (stand, crouch, or air).
func can_guard() -> bool:
	if throw_rush:
		return false
	match state:
		S_IDLE, S_WALK, S_CROUCH, S_BLOCK, S_LAND, S_PREJUMP, S_RUN, S_AIR:
			return true
		S_WAKE:
			return state_tick >= wake_invuln_frames
		S_BACKDASH:
			return state_tick >= 16
	return false

func guard_crouch() -> bool:
	return grounded() and buf.held(Inp.DOWN)

func kit() -> Dictionary:
	if def == null:
		return ClassKit.of("")
	return ClassKit.of(FighterDef.class_of_def(def))

func _kitf(key: String, fallback: float = 1.0) -> float:
	return float(kit().get(key, fallback))

## Class rule for a connecting strike. Normals and specials can disagree. Projectiles stack on top.
func _strike_class(mv: Dictionary) -> float:
	var tier := String(mv.get("tier", "normal"))
	var kind := String(mv.get("kind", ""))
	var mul := _kitf("special")
	if tier == "normal":
		var buttons := _kitf("normal")
		if buttons != 1.0:
			mul = buttons
	if kind == "projectile":
		mul *= _kitf("proj_dmg")
	if form_timer_on:
		mul *= form_bonus
	return mul

func _spd_mul(base: int) -> int:
	return int(float((base * maxi(def.walk_speed, 1)) / SPD_WALK_REF) * _kitf("speed"))

func _dash_speed() -> int:
	return _spd_mul(DASH_SPEED)

func _run_speed() -> int:
	return _spd_mul(RUN_SPEED)

func _backdash_speed() -> int:
	return int(float(_spd_mul(BACKDASH_SPEED)) * _kitf("backdash"))

# ----------------------------------------------------------------------------------------------
func step(inp: int, opp: Fighter) -> void:
	buf.push(inp, facing)
	if flash > 0:
		flash -= 1
	if body_bump > 0:
		body_bump -= 1
	if hitstop > 0:
		hitstop -= 1
		_update_anim()
		return
	_tick_form()
	state_tick += 1
	if invuln > 0:
		invuln -= 1
	if buff > 0:
		buff -= 1
		if buff == 0 and sim != null:
			sim.add_event({"type": "buff_end", "idx": idx, "x": px(), "y": py()})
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
				jump_vy0 = vy
				vx = prejump_vx
				if prejump_vx * facing > 80:
					jump_dir = 1
				elif prejump_vx * facing < -80:
					jump_dir = -1
				else:
					jump_dir = 0
				air_actions = 0
				air_dash_used = false
				air_mobility_used = false
				double_jumped = false
				double_jump_tick = 0
				high_jump = false
				set_state(S_AIR)
		S_AIR:
			_physics()
			if double_jumped:
				double_jump_tick += 1
			if grounded() and vy <= 0:
				_land()
			elif air_locked:
				pass
			elif _try_throw_break(opp):
				pass
			elif _try_exchange(opp):
				pass
			elif _try_approach(opp):
				pass
			elif _try_chase(opp):
				pass
			elif _try_throw(opp):
				pass
			elif _try_double_jump(inp):
				pass
			elif _try_ripple(false):
				pass
			elif _try_air_dash(inp):
				pass
			elif _try_air_parry():
				pass
			elif air_actions < MAX_AIR_ACTIONS:
				_try_start_move(M_ALL)
		S_LAND:
			vx = 0
			if state_tick >= land_wait:
				_to_neutral()
		S_DASH:
			vx = facing * (_dash_speed() if state_tick < DASH_TICKS - 3 else _dash_speed() / 3)
			var keep_run := (inp & fwd_bit()) != 0 or (inp & Inp.DASH) != 0
			# leave the lunge pose quickly so a held dash becomes a cycling run, not a frozen slide
			if keep_run and state_tick >= 8:
				vx = facing * _run_speed()
				set_state(S_RUN)
			elif state_tick >= DASH_TICKS:
				if keep_run:
					vx = facing * _run_speed()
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
				if not grounded():
					set_state(S_AIR)
				else:
					_to_neutral()
			elif _try_chase(opp):
				pass
			elif _try_start_move(M_CANCEL):
				pass
		S_AIR_DASH:
			_physics()
			if grounded() and vy <= 0:
				_land()
			elif state_tick >= AIR_DASH_TICKS:
				set_state(S_AIR)
			elif _try_exchange(opp):
				pass
			elif _try_throw(opp):
				pass
			elif _try_start_move(M_ALL):
				pass
		S_BACKDASH:
			# hop-back: airborne so lows whiff, long invuln, then a deep slide
			if state_tick < 16:
				vx = -facing * _backdash_speed()
				invuln = maxi(invuln, 1)
			else:
				vx = -facing * 560
			_physics()
			if grounded() and y < 0:
				y = 0
				vy = 0
			if state_tick >= BACKDASH_TICKS:
				if grounded():
					y = 0
					vy = 0
				vx = 0
				_to_neutral()
		S_ATTACK:
			_tick_attack(opp)
		S_HIT:
			if hit_pose == "grabbed":
				_hold_grabbed(opp)
			elif hit_pose.begins_with("thrown"):
				_tick_thrown(opp)
			elif _try_ripple(true):
				pass
			elif _try_surge(opp):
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
				var was_air := not grounded()
				_physics()
				if was_air and grounded():
					y = 0
					vx = 0
					vy = 0
					juggle = 0
					air_locked = false
					clash_open = false
					set_state(S_DOWN)
					down_ticks = 9999 if is_ko else 34
					if sim != null:
						sim.add_event({"type": "land", "x": px(), "y": py(), "idx": idx, "hard": true})
				elif hitstun <= 0:
					clash_open = false
					if not grounded():
						air_locked = false
						set_state(S_FALL)
					else:
						_to_neutral()
		S_BLOCK:
			if _try_exchange(opp):
				pass
			elif _try_reflect():
				pass
			elif _try_ripple(true):
				pass
			elif block_tick >= 3 and y <= 0 and _try_start_move(M_ALL):
				pass
			else:
				block_tick += 1
				blockstun -= 1
				if not grounded():
					_physics()
					if grounded() and vy <= 0:
						y = 0
						vy = 0
						vx = vx * 70 / 100
				else:
					vx = vx * 80 / 100
				if blockstun <= 0:
					vx = 0
					if not grounded():
						set_state(S_AIR)
					else:
						_to_neutral()
		S_FALL:
			_physics()
			if grounded() and vy <= 0:
				y = 0
				vx = 0
				vy = 0
				set_state(S_DOWN)
				down_ticks = 9999 if is_ko else 38
				juggle = 0
				chase_taken = 0
				air_locked = false
				if sim != null:
					sim.add_event({"type": "land", "x": px(), "y": py(), "idx": idx, "hard": true})
		S_DOWN:
			invuln = maxi(invuln, 1)
			vx = 0
			if not is_ko:
				_tick_down(inp)
		S_WAKE:
			if state_tick < wake_invuln_frames:
				invuln = maxi(invuln, 1)
			if state_tick <= 4 and _try_start_move(M_CANCEL):
				pass
			elif state_tick >= wake_total:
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
	chase_taken = 0
	air_locked = false
	throw_rush = false
	throw_chain = 0
	chase_grab = false
	chain_depth = 0
	lunge = false
	crash_taken = false
	clash_open = false
	if not grounded():
		set_state(S_AIR)
	elif buf.held(Inp.DOWN):
		set_state(S_CROUCH)
	else:
		set_state(S_IDLE)

func _tick_down(inp: int) -> void:
	var hold := (inp & Inp.DOWN) != 0
	var btn := _pressed_button()
	var rise := btn >= 0 or buf.pressed(8, BUFFER) or buf.pressed(Inp.BTN_BACKDASH, BUFFER) or (inp & Inp.UP) != 0
	if state_tick >= DOWN_MAX:
		_begin_wake(false)
		return
	if state_tick < DOWN_MIN:
		return
	if rise and not hold:
		_begin_wake(state_tick < DOWN_MIN + 12)

func _begin_wake(quick: bool) -> void:
	set_state(S_WAKE)
	wake_total = WAKE_QUICK if quick else WAKE_NORMAL
	wake_invuln_frames = WAKE_QUICK_INVULN if quick else WAKE_INVULN
	invuln = wake_invuln_frames
	if sim != null:
		sim.add_event({"type": "wakeup", "idx": idx, "x": px(), "y": py(), "quick": quick})

func _land() -> void:
	y = 0
	vy = 0
	vx = 0
	air_actions = 0
	air_dash_used = false
	air_mobility_used = false
	double_jumped = false
	double_jump_tick = 0
	land_dir = jump_dir
	jump_dir = 0
	jump_vy0 = 0
	air_locked = false
	throw_rush = false
	land_wait = maxi(land_lag, LAND_DEFAULT)
	land_lag = LAND_DEFAULT
	set_state(S_LAND)
	if sim != null:
		sim.add_event({"type": "land", "x": px(), "y": 0.0, "idx": idx, "hard": land_wait > LAND_DEFAULT})

func _physics() -> void:
	if y > 0 or vy > 0:
		DevTune.ensure()
		vy -= maxi(1, int(round(float(GRAV) * DevTune.gravity)))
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
	if _try_throw_break(opp):
		return
	if _try_throw(opp):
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
	if _parry_input() and def.parry_move != null:
		if _try_spend_parry():
			start_move(def.parry_move, false)
		return
	if (inp & Inp.CHARGE) != 0 and meter < MatchSim.MAX_METER and (inp & (Inp.UP | Inp.DOWN)) == 0:
		charge_ticks = 0
		set_state(S_CHARGE)
		vx = 0
		return
	if _try_ripple(false):
		return
	# dashes â€” the shoulder toward the opponent. Stick 44 is stricter so walk-back doesn't fire it.
	if buf.pressed(Inp.BTN_BACKDASH, BUFFER):
		buf.consume(Inp.BTN_BACKDASH)
		_start_dash(true)
		return
	var back_held := (inp & back_bit()) != 0
	if buf.pressed(8, BUFFER):
		buf.consume(8)
		_start_dash(back_held)
		return
	if state != S_CROUCH:
		if buf.double_tap(6, 14):
			_start_dash(false)
			return
		if buf.double_tap(4, 8, 2):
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

## Both shoulders. From neutral or the air it is free. From block or hitstun it spends a bar
## and blows their string off along the angle the bubble touched them.
func _try_ripple(paid: bool) -> bool:
	var mask := buf.masks[buf.head]
	if (mask & Inp.DASH) == 0 or (mask & Inp.BACKDASH) == 0:
		return false
	if not buf.pressed(8, BUFFER) and not buf.pressed(Inp.BTN_BACKDASH, BUFFER):
		return false
	if ripple_move == null:
		return false
	if paid and meter < RIPPLE_COST:
		if sim != null and (buf.pressed(8, BUFFER) or buf.pressed(Inp.BTN_BACKDASH, BUFFER)):
			sim.add_event({"type": "nometer", "idx": idx, "x": px(), "y": py()})
		return false
	if paid:
		meter -= RIPPLE_COST
	buf.consume(8)
	buf.consume(Inp.BTN_BACKDASH)
	hitstun = 0
	hitstop = 0
	start_move(ripple_move, false)
	if paid:
		invuln = maxi(invuln, int(ripple_move["startup"]) + int(ripple_move["active"]))
	return true


func _ripple_rect() -> Rect2:
	var reach := 210.0
	var top := maxf(def.idle_top, 180.0) + 150.0
	return Rect2(px() - reach, py() - 36.0, reach * 2.0, top + 36.0)


func _build_system_moves() -> void:
	var clip := "chase" if def.has_clip("chase") else ("dash" if def.has_clip("dash") else "idle")
	chase_move = def._make_move(clip, "Chase", 10, 18, 12, {
		"kind": "chase", "tier": "regular", "dmg": 110, "hs": 10, "push": 3,
		"launch": 1700, "level": "mid", "slot": "chase", "air": true
	})
	var grab_clip := "crash" if def.has_clip("crash") else ("heavy_normal" if def.has_clip("heavy_normal") else clip)
	crash_move = def._make_move(grab_clip, "Crash Grab", 11, 2, 22, {
		"kind": "grab", "tier": "regular", "dmg": 150, "hs": 12, "push": 8,
		"launch": 1550, "level": "mid", "slot": "crash", "unblockable": true,
		"kd": true, "heavy": true, "wall_bounce": true
	})
	if def.throw_move != null:
		throw_move = def.throw_move
	else:
		var tclip := "throw" if def.has_clip("throw") else ("crash" if def.has_clip("crash") else "idle")
		throw_move = def._make_move(tclip, "Throw", 8, 12, 28, {
			"kind": "grab", "tier": "regular", "dmg": 130, "hs": 12, "push": 10,
			"launch": 1400, "level": "mid", "slot": "throw", "unblockable": true, "kd": true,
			"toss_at": 40
		})
	air_throw_move = throw_move.duplicate()
	air_throw_move["air"] = true
	air_throw_move["name"] = "Air Throw"
	var rip_clip := "idle"
	if def.normals.has("5M"):
		rip_clip = String(def.normals["5M"].get("clip", "idle"))
	ripple_move = def._make_move(rip_clip, "Ripple", 5, 6, 16, {
		"kind": "ripple", "tier": "regular", "dmg": 78, "hs": 12, "push": 6,
		"launch": 1800, "kd": true, "level": "mid", "slot": "ripple", "air": true
	})

func juggle_open() -> bool:
	if hit_pose == "grabbed":
		return false
	return y > 0 and not air_locked and (state == S_HIT or state == S_FALL)

func _chase_allowed(opp: Fighter) -> bool:
	return opp != null and opp.chase_taken < 1

func _try_chase(opp: Fighter) -> bool:
	if opp == null or chase_move == null or not _chase_allowed(opp):
		return false
	if not (opp.state == S_HIT or opp.juggle_open()):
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
	if not buf.chord(4, 6, BUFFER, 3):
		return false
	if opp.crash_taken:
		return false
	buf.consume(4)
	buf.consume(6)
	start_move(crash_move, state == S_ATTACK)
	return true

func _throw_chord() -> bool:
	if buf.chord(4, 7, THROW_INPUT_WIN, THROW_INPUT_SLACK):
		return true
	# L+K: allow holding one face button and tapping the other (common on pad).
	if buf.pressed(4, THROW_INPUT_WIN) and buf.was_held(Inp.BK, 14):
		return true
	if buf.pressed(7, THROW_INPUT_WIN) and buf.was_held(Inp.BL, 14):
		return true
	return false

func is_throw_startup() -> bool:
	return state == S_ATTACK and move != null and String(move.get("slot", "")) == "throw" \
		and not move_hit and move_tick < int(move.get("startup", 5))

func _throw_in_range(opp: Fighter) -> bool:
	if opp == null:
		return false
	var reach := _kitf("throw_range")
	var max_r := THROW_RANGE * reach
	if y <= 0 and opp.y > 0 and _can_juggle_throw(opp):
		max_r = THROW_JUGGLE_RANGE * reach
	elif y > 0 and (opp.y > 0 or opp.juggle_open()):
		max_r = THROW_JUGGLE_RANGE * reach
	if absf(opp.px() - px()) > max_r:
		return false
	if y > 0:
		if opp.juggle_open():
			return true
		return opp.y > 0 and absf(opp.py() - py()) <= AIR_THROW_HEIGHT
	if opp.y > 0:
		return _can_juggle_throw(opp)
	return opp.y <= 0


func _can_juggle_throw(opp: Fighter) -> bool:
	if opp == null or opp.y <= 0:
		return false
	# Someone still flying from a throw cannot be re-grabbed by a thrower who just stands on the
	# ground (that was an endless throw / catch / throw loop). They have to chase (dash + grab)
	# or be in the air themselves (air throw).
	if y <= 0 and opp.hit_pose.begins_with("thrown") and not chase_grab:
		return false
	if opp.throw_chain >= MAX_THROW_CHAIN:
		return false
	return opp.juggle_open() or (opp.state == S_HIT and not opp.air_locked)

func _try_throw_break(opp: Fighter) -> bool:
	if opp == null or sim == null or not _throw_chord():
		return false
	if not opp.is_throw_startup():
		return false
	buf.consume(4)
	buf.consume(7)
	sim.break_throw(self, opp)
	return true

func _try_throw(opp: Fighter) -> bool:
	if opp == null or throw_move == null:
		return false
	var airborne := y > 0
	if airborne and (air_throw_move == null or air_locked):
		return false
	# Jump + L+K together is an air throw: leave the chord live so it fires after takeoff.
	if not airborne and buf.held(Inp.UP):
		return false
	if not _throw_chord():
		return false
	buf.consume(4)
	buf.consume(7)
	throw_dir = _throw_stick()
	throw_tossed = false
	# Dash / run / chase into the grab: this is what lets a grounded thrower catch a flying victim.
	chase_grab = state == S_DASH or state == S_RUN or state == S_BACKDASH \
		or (state == S_ATTACK and move != null and String(move.get("kind", "")) == "chase")
	if opp != null and not airborne and opp.y > 0 and opp.hit_pose.begins_with("thrown") \
			and absf(opp.px() - px()) > THROW_JUGGLE_RANGE:
		chase_grab = true  # too far to reach from here: the run-in is the chase
	if airborne:
		# Always play the air grab, even if they miss. try_grab decides whether it connects.
		_begin_throw(true)
		return true
	if _throw_in_range(opp):
		_begin_throw(opp != null and opp.y > 0 and _can_juggle_throw(opp))
		return true
	if opp != null and opp.y > 0 and opp.hit_pose.begins_with("thrown") and not chase_grab:
		return false  # still flying from the last throw and close: no grounded re-grab
	_start_throw_rush()
	return true

func _start_throw_rush() -> void:
	throw_rush = true
	throw_rush_ticks = 0
	set_state(S_RUN)
	if sim != null:
		sim.add_event({"type": "dash", "x": px(), "y": py(), "idx": idx, "dir": facing})

func _tick_throw_rush(opp: Fighter) -> void:
	_face_opponent(opp)
	throw_rush_ticks += 1
	vx = facing * _dash_speed()
	if _try_throw_break(opp):
		return
	if _throw_in_range(opp) or throw_rush_ticks >= THROW_RUSH_MAX:
		throw_rush = false
		_begin_throw(false)

func _begin_throw(airborne: bool) -> void:
	throw_rush = false
	if airborne:
		land_lag = AIR_THROW_LAND
		start_move(air_throw_move, state == S_ATTACK)
	else:
		start_move(throw_move, state == S_ATTACK)

func _throw_stick() -> int:
	var inp := buf.masks[buf.head]
	if (inp & Inp.UP) != 0:
		return THROW_UP
	if y > 0 and (inp & Inp.DOWN) != 0:
		return THROW_DOWN
	if (inp & back_bit()) != 0:
		return THROW_BACK
	if (inp & fwd_bit()) != 0:
		return THROW_FWD
	var rel_l := Inp.LEFT if facing > 0 else Inp.RIGHT
	var rel_r := Inp.RIGHT if facing > 0 else Inp.LEFT
	if (inp & rel_l) != 0:
		return THROW_LEFT
	if (inp & rel_r) != 0:
		return THROW_RIGHT
	return THROW_FWD

func is_throw_hold() -> bool:
	return state == S_ATTACK and move != null and String(move.get("slot", "")) == "throw" \
		and move_hit and not throw_tossed

## Parry has three ways in so nobody needs a particular button: the parry button (R3 / View on a
## pad, I on keys) or a quick double tap of away-down (down-back, down-back) on any device.
func _parry_tap() -> bool:
	return buf.double_tap(1, 16, 2)

func _parry_input() -> bool:
	return buf.pressed(9, BUFFER) or _parry_tap()

func _parry_cost() -> int:
	return maxi(1, int(round(float(MatchSim.PARRY_COST) * _kitf("parry_cost"))))

func _parry_meter_ok() -> bool:
	if sim != null and sim.infinite_meter:
		return true
	return meter >= _parry_cost()

func _try_spend_parry() -> bool:
	if not _parry_meter_ok():
		if sim != null:
			sim.add_event({"type": "nometer", "idx": idx})
		return false
	if sim == null or not sim.infinite_meter:
		meter -= _parry_cost()
	buf.consume(9)
	buf.clear_dirs()
	return true

func _try_air_parry() -> bool:
	if def.air_parry_move == null:
		return false
	if not _parry_input():
		return false
	if air_actions >= MAX_AIR_ACTIONS:
		return false
	if not _try_spend_parry():
		return false
	start_move(def.air_parry_move, false)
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
	var cost := int(round(float(EXCHANGE_COST) * _kitf("exchange")))
	if meter < cost:
		_denied(4)
		return false
	buf.consume(4)
	buf.consume(5)
	meter -= cost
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
	buff_total = SURGE_BUFF
	buff_src = "SPARK"
	if def.has_clip("surge"):
		surge_anim = def.clip_total("surge")
	if sim != null:
		sim.add_event({"type": "surge", "idx": idx, "x": px(), "y": py(), "break": false, "spark": true})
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
	buff_total = SURGE_BUFF
	buff_src = "SURGE"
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

func _up_edge() -> bool:
	var cur := buf.masks[buf.head]
	if (cur & Inp.UP) == 0:
		return false
	var prev_idx := ((buf.head - 1) % InputBuffer.SIZE + InputBuffer.SIZE) % InputBuffer.SIZE
	return (buf.masks[prev_idx] & Inp.UP) == 0

func _can_air_mobility() -> bool:
	return y > 0 and not air_locked and not air_mobility_used

## One extra hop per jump. Uses the same mobility slot as an air dash.
func _try_double_jump(inp: int) -> bool:
	if not _can_air_mobility():
		return false
	if not _up_edge():
		return false
	air_mobility_used = true
	air_dash_used = true
	double_jumped = true
	double_jump_tick = 0
	high_jump = false
	vy = JUMP_VY
	jump_vy0 = JUMP_VY
	if (inp & fwd_bit()) != 0:
		vx = facing * 520
		jump_dir = 1
	elif (inp & back_bit()) != 0:
		vx = -facing * 460
		jump_dir = -1
	if sim != null:
		sim.add_event({"type": "double_jump", "idx": idx, "x": px(), "y": py(), "dir": jump_dir})
	return true

## One air dash per jump: dash button, 66 forward, or 44 back.
func _try_air_dash(inp: int) -> bool:
	if air_dash_used or air_mobility_used or y <= 0:
		return false
	var back := false
	if buf.pressed(Inp.BTN_BACKDASH, BUFFER):
		buf.consume(Inp.BTN_BACKDASH)
		back = true
	elif buf.pressed(8, BUFFER):
		buf.consume(8)
		back = (inp & back_bit()) != 0
	elif buf.double_tap(4, 8, 2):
		back = true
	elif buf.double_tap(6, 14):
		back = false
	else:
		return false
	return _start_air_dash(back)

## Fixed ninth of a full bar. The bar is 3 sections; each R costs 1/3 of one section
## so a full bar (MAX_METER=3000) pays 333 and yields 9 presses. Same cost every press.
func _ninth_cost() -> int:
	if sim != null and sim.infinite_meter:
		return 0
	return maxi(1, MatchSim.MAX_METER / 9)


func _can_pay_ninth() -> bool:
	if sim != null and sim.infinite_meter:
		return true
	return meter >= _ninth_cost()


func _priced_ninth(m: Dictionary) -> Dictionary:
	var paid: Dictionary = m.duplicate(true)
	paid["cost"] = _ninth_cost()
	return paid


func _pay_mobility(back: bool) -> bool:
	var cost := int(round(float(BACKDASH_METER if back else DASH_METER) * _kitf("dash_cost")))
	if sim != null and sim.infinite_meter:
		return true
	if meter < cost:
		if sim != null:
			sim.add_event({"type": "nometer", "idx": idx, "x": px(), "y": py()})
		return false
	meter -= cost
	return true

func _start_air_dash(back: bool) -> bool:
	if not _pay_mobility(back):
		return false
	buf.clear_dirs()
	air_dash_used = true
	air_mobility_used = true
	jump_dir = -1 if back else 1
	jump_vy0 = 0   # no somersault after an air dash; hold the descent pose
	if back:
		invuln = maxi(invuln, 6)
		vx = -facing * _backdash_speed()
	else:
		vx = facing * _dash_speed()
	vy = maxi(vy, 280)
	set_state(S_AIR_DASH)
	if sim != null:
		sim.add_event({"type": "air_dash", "idx": idx, "x": px(), "y": py(), "dir": -facing if back else facing})
	return true

func _start_dash(back: bool) -> void:
	if not _pay_mobility(back):
		return
	buf.clear_dirs()
	if back:
		set_state(S_BACKDASH)
		invuln = 16
		y = maxi(y, 10)
		vy = 580
		vx = -facing * _backdash_speed()
		if sim != null:
			sim.add_event({"type": "dash", "x": px(), "y": py(), "idx": idx, "dir": -facing})
	else:
		set_state(S_DASH)
		if sim != null:
			sim.add_event({"type": "dash", "x": px(), "y": py(), "idx": idx, "dir": facing})

## Sprint: entered from a forward dash while forward (or dash) stays held.
func _tick_run(inp: int, opp: Fighter) -> void:
	if throw_rush:
		_tick_throw_rush(opp)
		return
	if (inp & fwd_bit()) == 0 and (inp & Inp.DASH) == 0:
		vx = vx / 2
		set_state(S_IDLE)
		return
	if _try_throw_break(opp):
		return
	if _try_exchange(opp):
		return
	if _try_approach(opp):
		return
	if _try_throw(opp):
		return
	if _try_crash(opp):
		return
	if _try_chase(opp):
		return
	if _try_start_move(M_ALL):
		return
	if (inp & Inp.UP) != 0:
		high_jump = buf.was_held(Inp.DOWN, 12) and (inp & Inp.DOWN) == 0
		prejump_vx = facing * 820
		set_state(S_PREJUMP)
		vx = 0
		return
	vx = facing * (_run_speed() * 125 / 100 if buff > 0 else _run_speed())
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
	var rate := CHARGE_RATE
	if sim != null and sim.in_heat(self):
		rate = int(ceil(float(CHARGE_RATE) * MatchSim.HEAT_METER))
	meter = mini(MatchSim.MAX_METER, meter + rate)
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
			ok = buf.motion(mot, 14 + 8 * mot.size())
		if not ok:
			continue
		if meter < int(m["cost"]) and (sim == null or not sim.infinite_meter):
			_denied(bi)
			continue
		if pending_base_return:
			continue
		if bool(m.get("cashout", false)) and (not form_timer_on or form_timer <= 0):
			continue
		if String(m.get("transform", "")) != "" and def.id != form_base_id:
			continue
		if String(m.get("kind", "")) == "copy" and def.id != form_base_id:
			continue
		if def.id != form_base_id and String(m.get("tier", "")) == "finisher":
			continue
		if air and air_actions >= MAX_AIR_ACTIONS:
			continue
		start_move(m, cancel)
		return true
	# Signature (style / Y). Each later press is its own follow-up, on the ground or in the air.
	# Every R press (opener and continuous follow-ups) costs a fixed ninth of a full bar.
	if def.style_move != null and buf.pressed(Inp.BTN_STYLE, BUFFER):
		if air and air_actions >= MAX_AIR_ACTIONS:
			pass
		elif _can_pay_ninth():
			buf.consume(Inp.BTN_STYLE)
			start_move(_priced_ninth(def.style_move), cancel)
			return true
		else:
			_denied(Inp.BTN_STYLE)
	if cancel:
		return false
	# normals
	var b := _pressed_button()
	if b < 0:
		return false
	# Blink is back + Y (medium). Holding back or tapping back into it costs the same ninth.
	if b == 5 and not air and buf.held(back_bit()) and def.blink_move != null:
		if _can_pay_ninth():
			buf.consume(5)
			start_move(_priced_ninth(def.blink_move), false)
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
		if letter == "M":
			if buf.held(back_bit()) and def.normals.has("2Mf"):
				return "2Mf"
			if def.normals.has("2M"):
				return "2M"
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
		if def.follow_slot_has_art(tagged):
			return tagged
	var tagged2 := "5" + letter + "f"
	if def.follow_slot_has_art(tagged2):
		return tagged2
	return "5" + letter

## Chain (gatling) into another normal after the current one connected.
func _held_heavy_chain() -> bool:
	# X, X, hold B. The press has to survive the hit freeze, so the buffer is wider than a tap.
	if not buf.held(Inp.BH):
		return false
	if buf.consumed[6] >= buf.press_tick[6]:
		return false
	return buf.now() - buf.press_tick[6] <= 28

func _try_chain() -> bool:
	var cur := String(move["slot"])
	if cur == "" or chain_depth >= MAX_CHAIN:
		return false
	var b := _pressed_button()
	if b < 0 and _held_heavy_chain():
		b = 6
	if b < 0:
		return false
	var air := y > 0
	var slot := _slot_for(b, air, cur)
	if not def.normals.has(slot):
		slot = "5" + ["L", "M", "H", "K"][b - 4]
	if not def.normals.has(slot):
		return false
	var nm: Dictionary = def.normals[slot]
	if not def.follow_slot_has_art(slot):
		var alt := _follow_slot(cur, ["L", "M", "H", "K"][b - 4])
		if alt != "" and def.normals.has(alt) and def.follow_slot_has_art(alt):
			slot = alt
			nm = def.normals[slot]
	buf.consume(b)
	var depth := chain_depth + 1
	start_move(nm, true, true)
	chain_depth = depth
	if sim != null:
		sim.add_event({"type": "chain", "idx": idx, "x": px(), "y": py(), "depth": depth, "slot": slot})
	return true

func _snap_style_range(opp: Fighter) -> void:
	if opp == null or y > 0:
		return
	if (opp.x > x) != (facing > 0):
		return
	var want := push_half() + opp.push_half() + 6.0
	var gap := absf(float(opp.x - x)) / float(MatchSim.FP) - want
	if gap <= 6.0:
		return
	var step := mini(int(gap * float(MatchSim.FP) * 0.62), 110 * MatchSim.FP)
	x += facing * step

func _snap_chain_range(opp: Fighter) -> void:
	if opp == null or y > 0:
		return
	if opp.state != S_HIT and opp.state != S_BLOCK and not opp.juggle_open():
		return
	var want := push_half() + opp.push_half() - 8.0
	var gap := absf(float(opp.x - x)) / float(MatchSim.FP) - want
	if gap <= 0.5:
		return
	if (opp.x > x) != (facing > 0):
		return
	var step := mini(int(gap * float(MatchSim.FP) * 0.92), 58 * MatchSim.FP)
	x += facing * step


## Watch speed shortens or stretches the whole action. Pictures stay on the same startup / active / recovery.
func _with_clip_speed(m: Dictionary) -> Dictionary:
	var sp := def.clip_speed(String(m.get("clip", "")))
	if sp > 0.99 and sp < 1.01:
		return m
	m = m.duplicate(true)
	var su := maxi(1, int(round(float(int(m.get("startup", 1))) / sp)))
	var active := int(m.get("active", 0))
	var ac := 0
	if active > 0:
		ac = maxi(1, int(round(float(active) / sp)))
	var total := maxi(1, int(round(float(int(m.get("total", su + ac))) / sp)))
	if total < su + ac:
		total = su + ac
	m["startup"] = su
	m["active"] = ac
	m["total"] = total
	if m.has("recovery"):
		m["recovery"] = maxi(0, total - su - ac)
	if m.has("tele_at"):
		m["tele_at"] = mini(int(round(float(int(m["tele_at"])) / sp)), su)
	if int(m.get("toss_at", 0)) > 0:
		m["toss_at"] = maxi(1, int(round(float(int(m["toss_at"])) / sp)))
	return m

func start_move(m: Dictionary, cancel: bool, chained: bool = false) -> void:
	heavy_cocked = false
	heavy_charge = 0
	heavy_hold = 0
	combo_charge = false
	if bool(m.get("style", false)):
		style_gate = buf.press_tick[Inp.BTN_STYLE]
	var carry := vx if (state == S_RUN or state == S_DASH) else 0
	var chain_link := chained and cancel and String(m.get("tier", "")) == "normal"
	var style_link := chained and cancel and bool(m.get("style", false))
	if (chain_link or style_link) and sim != null:
		_snap_chain_range(sim.fighters[1 - idx])
		if style_link:
			_snap_style_range(sim.fighters[1 - idx])
	var resolved := def.resolve_attack_clip(m)
	if resolved != String(m.get("clip", "")):
		m = m.duplicate(true)
		m["clip"] = resolved
	if chain_link:
		m = def.chain_tuned_move(m)
	m = _with_clip_speed(m)
	if chain_link or style_link:
		if not chain_link:
			m = m.duplicate(true)
		m["contact_now"] = true
	move = m
	combo_charge = chain_link and _is_heavy_normal(m) and buf.held(Inp.BH)
	clip_owner = def
	move_tick = 0
	if String(m.get("kind", "")) == "teleport":
		tele_gate = buf.now()
	move_hit = false
	move_blocked = false
	whiff_pad = 0
	hit_done = false
	strike_landed = 0
	move_confirm = -99
	meter = maxi(0, meter - int(m["cost"]))
	if bool(m.get("cashout", false)) or String(m.get("kind", "")) == "cashout":
		form_timer_on = false
		form_timer = 0
		cashout_pending = true
		pending_base_return = false
	clash_open = false
	throw_tossed = false
	if not chained and not cancel:
		chain_depth = 0
	if int(m["btn"] if m.has("btn") else 0) >= 4:
		buf.consume(int(m["btn"]))
	buf.clear_dirs()
	set_state(S_ATTACK)
	lunge = false
	snap = cancel
	if grounded():
		vx = 0
		if carry != 0 and String(m["tier"]) == "normal":
			vx = carry * 70 / 100
			lunge = true
		if sim != null and not cancel:
			var o = sim.fighters[1 - idx]
			_face_opponent(o)
	else:
		if String(m.get("slot", "")) != "throw":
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
	if kind == "ripple":
		invuln = maxi(invuln, int(m["startup"]) + 2)
	var tier := String(m["tier"])
	if tier == "super" or tier == "finisher" or tier == "screen":
		if sim != null:
			sim.add_event({"type": "super", "idx": idx, "x": px(), "y": py(), "name": m["name"], "tier": tier,
				"clip": String(m.get("clip", "")), "sound": String(m.get("sound", ""))})
			sim.super_freeze(idx, 34 if tier == "super" else 52)
			# Keep the victim locked through the windup so a 3-bar cinematic actually lands.
			var tgt2: Fighter = sim.fighters[1 - idx]
			if tgt2 != null and tgt2.state != S_KO and tgt2.state != S_DOWN:
				var lock := int(m["startup"]) + (52 if tier != "super" else 34)
				tgt2.hitstop = maxi(tgt2.hitstop, lock)
			invuln = maxi(invuln, int(m["startup"]) + 4)
			var clipn := String(m.get("clip", ""))
			if clipn == "house_of_many_faces" or clipn == "dread_constellation":
				sim.add_event({"type": "identity_super", "idx": idx, "x": px(), "y": py(),
					"clip": clipn, "dir": facing})
	elif bool(m["style"]) and not chained and sim != null:
		sim.add_event({"type": "style", "idx": idx, "x": px(), "y": py(), "name": m["name"],
			"clip": String(m.get("clip", "")), "sound": String(m.get("sound", ""))})
	if sim != null and tier != "super" and tier != "finisher" and tier != "screen" and not bool(m.get("style", false)):
		sim.add_event({"type": "vo_attack", "idx": idx, "name": String(m["name"]), "tier": tier,
			"slot": String(m.get("slot", "")), "kind": kind, "clip": String(m.get("clip", "")),
			"sound": String(m.get("sound", ""))})

## Once the warp has happened, a combo can continue on the next press. The button that
## started the teleport does not count, so the move does not replay itself.
func _try_teleport_follow(opp: Fighter) -> bool:
	if opp == null or (opp.state != S_HIT and not opp.juggle_open()):
		return false
	if _try_chase(opp):
		return true
	var air := y > 0
	for spec in def.specials:
		if bool(spec["air_only"]) != air:
			continue
		var bi := int(spec["btn"])
		if buf.press_tick[bi] <= tele_gate or not buf.pressed(bi, BUFFER):
			continue
		var mot: PackedInt32Array = spec["mot"]
		var ok := false
		if mot.size() == 2 and mot[0] == mot[1] and (mot[0] == 6 or mot[0] == 4 or mot[0] == 2):
			ok = buf.double_tap(mot[0], 18)
		else:
			ok = buf.motion(mot, 14 + 8 * mot.size())
		if not ok:
			continue
		if meter < int(spec["cost"]) and (sim == null or not sim.infinite_meter):
			continue
		buf.consume(bi)
		start_move(spec, true)
		_pad_combo_stun(opp)
		return true
	var b := _pressed_button()
	if b < 0 or buf.press_tick[b] <= tele_gate:
		return false
	var slot := _slot_for(b, air, "")
	if not def.normals.has(slot):
		return false
	buf.consume(b)
	start_move(def.normals[slot], true)
	_pad_combo_stun(opp)
	return true


func _pad_combo_stun(opp: Fighter) -> void:
	if opp == null or opp.state != S_HIT or move == null:
		return
	opp.hitstun = maxi(opp.hitstun, int(move.get("startup", 4)) + 6)


## Grounded normals jump-cancel on hit only. Blocked attacks stay stuck in recovery.
func _try_jump_cancel() -> bool:
	if move_blocked or y > 0:
		return false
	if not buf.held(Inp.UP):
		return false
	high_jump = buf.was_held(Inp.DOWN, 12) and not buf.held(Inp.DOWN)
	prejump_vx = 0
	if buf.held(fwd_bit()):
		prejump_vx = facing * 520
	elif buf.held(back_bit()):
		prejump_vx = -facing * 460
	move = null
	vx = 0
	set_state(S_PREJUMP)
	return true

func hit_active() -> bool:
	if state != S_ATTACK or move == null:
		return false
	if int(move["active"]) <= 0:
		return false
	var kind := String(move["kind"])
	if kind == "parry" or kind == "grab":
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
	return parry_active() and move_tick < int(move["startup"]) + 3 + int(kit().get("parry_window", 0))

## True when a parry button this frame would actually come out.
func parry_ready() -> bool:
	if not _parry_meter_ok():
		return false
	if y > 0:
		return state == S_AIR and def.air_parry_move != null and air_actions < MAX_AIR_ACTIONS
	if def.parry_move == null:
		return false
	return state == S_IDLE or state == S_WALK or state == S_CROUCH

## 0..1 while a special is in the gap a parry press still catches. -1 outside that gap.
## The ring finishes growing on the last frame the button still works.
func parry_tell() -> float:
	if state != S_ATTACK or move == null:
		return -1.0
	var tier := String(move.get("tier", ""))
	if tier != "regular" and tier != "style" and tier != "super" and tier != "finisher" and tier != "screen":
		return -1.0
	var kind := String(move.get("kind", ""))
	if kind != "strike" and kind != "rising" and kind != "dash" and kind != "divekick" and kind != "chase":
		return -1.0
	if bool(move.get("unblockable", false)) or int(move.get("active", 0)) <= 0:
		return -1.0
	var span := 12
	var startup := int(move["startup"])
	var strikes := maxi(int(move.get("strikes", 1)), 1)
	var gap := maxi(int(move.get("strike_gap", 8)), 3)
	for n in range(strikes):
		var hit := startup + (n * gap if strikes > 1 else 0)
		if move_tick >= hit:
			continue
		if n > 0 and move_tick <= startup + (n - 1) * gap:
			continue
		var open := hit - span
		if move_tick < open:
			return -1.0
		var close := hit - 1
		return clampf(float(move_tick - open) / float(maxi(close - open, 1)), 0.0, 1.0)
	return -1.0

func _is_heavy_normal(m: Dictionary) -> bool:
	if String(m.get("tier", "")) != "normal" or y > 0:
		return false
	var slot := String(m.get("slot", ""))
	if slot.begins_with("j"):
		return false
	return slot.ends_with("H") or slot.ends_with("Hf")

func _charge_aim() -> int:
	var inp := buf.masks[buf.head]
	if (inp & Inp.UP) != 0:
		return 2
	if (inp & Inp.LEFT) != 0 and (inp & Inp.RIGHT) == 0:
		return -1
	if (inp & Inp.RIGHT) != 0:
		return 1
	return 0

func _charge_lunge() -> bool:
	return buf.held(fwd_bit()) or buf.held(back_bit())

func _begin_heavy_cock(m: Dictionary, opp: Fighter) -> void:
	heavy_cocked = true
	heavy_charge = 0
	vx = 0
	if sim != null:
		sim.add_event({"type": "heavy_cock", "idx": idx, "x": px(), "y": py(), "level": 0, "combo": combo_charge})
	_hold_combo_charge(m, opp)

## A held B cocks. A tap or a mash that lets go plays the heavy with no charge effect.
## The hold is allowed to pause on the last windup frame, so a short startup cannot skip the charge.
## Returns true while the picture stays cocked or is waiting out that hold.
func _freeze_heavy_charge(m: Dictionary, opp: Fighter) -> bool:
	if bool(m.get("guard_break", false)) or not _is_heavy_normal(m):
		return false
	var startup := maxi(int(m.get("startup", 1)), 1)
	var held := buf.held(Inp.BH)
	if held:
		heavy_hold += 1
	else:
		heavy_hold = 0
	if not heavy_cocked:
		if not held:
			return false
		if heavy_hold >= HEAVY_HOLD_NEED and move_tick < startup:
			_begin_heavy_cock(m, opp)
			return true
		# Still holding as the swing is about to start: wait here until the hold is real.
		if move_tick >= startup - 1 and heavy_hold >= 3:
			return true
		return false
	if held and heavy_charge < HEAVY_FULL:
		heavy_charge += 1
		vx = 0
		if sim != null and heavy_charge % 8 == 0:
			sim.add_event({"type": "heavy_charge", "idx": idx, "x": px(), "y": py(),
				"level": heavy_charge, "full": HEAVY_FULL})
		if heavy_charge < HEAVY_FULL:
			_hold_combo_charge(m, opp)
			return true
	_release_heavy(heavy_charge >= HEAVY_FULL)
	return false

## While a combo heavy is cocking, keep just enough stun to finish the swing.
## After the grace, stun drains and they can block or escape a long charge.
func _hold_combo_charge(m: Dictionary, opp: Fighter) -> void:
	if not combo_charge or opp == null or heavy_charge > COMBO_CHARGE_GRACE:
		return
	if opp.state != S_HIT or opp.hitstun <= 0:
		return
	var rest := maxi(int(m.get("startup", 1)) - move_tick, 0) + 8
	if opp.hitstun < rest:
		opp.hitstun = rest

func _release_heavy(full: bool) -> void:
	heavy_cocked = false
	var ratio := clampf(float(heavy_charge) / float(HEAVY_FULL), 0.0, 1.0)
	var charged := heavy_charge > 0 and move != null
	var aim := _charge_aim() if charged else 0
	var lunge := _charge_lunge() if ratio >= 0.45 else false
	if charged:
		var base_dmg := int(move["dmg"])
		var powered: Dictionary = (move as Dictionary).duplicate(true)
		powered["dmg"] = maxi(base_dmg, int(round(float(base_dmg) * lerpf(1.0, 1.45, ratio))))
		powered["hs"] = int(powered.get("hs", 8)) + int(round(lerpf(1.0, 8.0, ratio)))
		powered["heavy"] = ratio >= 0.35
		powered["charge_aim"] = aim
		powered["charge_lunge"] = lunge
		powered["charge_ratio"] = ratio
		if ratio >= 0.85:
			powered["guard_break"] = true
		if powered.get("hitbox") is Array and (powered["hitbox"] as Array).size() >= 3:
			var hb: Array = (powered["hitbox"] as Array).duplicate()
			hb[2] = float(hb[2]) + lerpf(16.0, 84.0, ratio)
			powered["hitbox"] = hb
		if aim != 0 and ratio >= 0.4:
			powered["kd"] = true
			var cap := 2460.0 if aim == 2 else 1320.0
			powered["launch"] = int(lerpf(640.0, cap, ratio))
		move = powered
		if sim != null:
			sim.spawn_charge_spark(self, base_dmg, ratio, aim)
	if sim != null:
		sim.add_event({"type": "heavy_release", "idx": idx, "x": px(), "y": py(),
			"full": full, "aim": aim, "lunge": lunge, "dir": facing, "ratio": ratio})

func _try_style_next() -> bool:
	if move == null or not bool(move.get("style", false)):
		return false
	var nx = move.get("next")
	if nx == null or not (nx is Dictionary):
		return false
	# A new R press. The opener's press does not count. Do not expire it early:
	# the follow window can outlast a long startup.
	var pt := buf.press_tick[Inp.BTN_STYLE]
	if pt <= style_gate or buf.consumed[Inp.BTN_STYLE] >= pt:
		return false
	if not _can_pay_ninth():
		_denied(Inp.BTN_STYLE)
		return false
	buf.consume(Inp.BTN_STYLE)
	var step := int(move.get("style_step", 0)) + 1
	var follow: Dictionary = (nx as Dictionary).duplicate(true)
	follow["style_step"] = step
	start_move(_priced_ninth(follow), true, true)
	if sim != null:
		sim.add_event({"type": "style_follow", "idx": idx, "x": px(), "y": py(),
			"name": String(move["name"]) if move != null else "", "step": step, "dir": facing})
	return true

func _try_style_blow() -> bool:
	var b := _pressed_button()
	if b < 0 and _held_heavy_chain():
		b = 6
	if b < 0:
		return false
	var air := y > 0
	var slot := _slot_for(b, air, "")
	if not def.normals.has(slot):
		slot = "5" + ["L", "M", "H", "K"][b - 4]
	if air:
		slot = "j" + ["L", "M", "H", "K"][b - 4]
	if not def.normals.has(slot):
		return false
	buf.consume(b)
	start_move(def.normals[slot], true, true)
	return true

func _tick_attack(opp: Fighter) -> void:
	var m: Dictionary = move
	if _freeze_heavy_charge(m, opp):
		return
	m = move
	var kind := String(m["kind"])
	var s := int(m["startup"])
	var a := int(m["active"])
	var t := move_tick
	var tier := String(m["tier"])
	# Throw break must land during startup, before the grab connects.
	if String(m.get("slot", "")) == "throw" and not move_hit and t < s and opp != null and sim != null:
		if opp.is_throw_startup() or opp._throw_chord():
			if opp._throw_chord():
				opp.buf.consume(4)
				opp.buf.consume(7)
			sim.break_throw(self, opp)
			return
	# ---- R string: press R again for the next part, or any other attack.
	# This is not inside the "must have hit" block. A miss must not eat the rest of the string.
	if tier == "style" and t >= s:
		if _try_style_next():
			return
		if move_hit or t >= s + maxi(a, 1):
			if y > 0 and _try_throw(opp):
				return
			if y <= 0 and _try_throw(opp):
				return
			if _try_jump_cancel():
				return
			if y > 0 and _try_start_move(M_ALL):
				return
			if y <= 0 and _try_start_move(M_CANCEL):
				return
			if _try_style_blow():
				return
			if y > 0 and _try_air_dash(buf.masks[buf.head]):
				return
	# ---- cancels once the move has connected (hit or block)
	if move_hit:
		var since := t - move_confirm
		if String(m.get("slot", "")) == "throw" and not throw_tossed:
			pass
		elif tier == "normal" and since < 22 and _try_jump_cancel():
			return
		elif opp != null and opp.juggle_open() and since < 20:
			if y > 0 and _try_start_move(M_ALL):
				return
			if y <= 0 and _try_jump_cancel():
				return
			if _try_chase(opp):
				return
			if y > 0 and _try_air_dash(buf.masks[buf.head]):
				return
		if tier == "normal":
			if since < 18 and _try_start_move(M_CANCEL):
				return
			if _try_chain():
				return
			if _try_exchange(opp):
				return
			if _try_approach(opp):
				return
			if _try_throw_break(opp):
				return
			if _try_throw(opp):
				return
			if _try_crash(opp):
				return
			if since < 18 and (buf.pressed(8, BUFFER) or buf.double_tap(6, 12)):
				if opp != null and _chase_allowed(opp) and (opp.state == S_HIT or opp.juggle_open()):
					_start_chase(opp, true)
				elif y <= 0:
					buf.consume(8)
					_start_dash(false)
				return
		elif tier == "regular" and since < 16 and _try_start_move(M_SUPER):
			return
	if move_hit and String(m.get("slot", "")) == "throw" and throw_tossed:
		var since_throw := t - move_confirm
		if since_throw < 32 and _try_chase(opp):
			return
		if since_throw < 24 and _try_chain():
			return
		if y <= 0 and (buf.pressed(8, BUFFER) or buf.double_tap(6, 12)):
			buf.consume(8)
			move = null
			_start_dash(false)
			return
	# Chase -> grab: the follow-up after a toss. Dash after them, then L+K catches them (in the air
	# if they are still flying). Only works on a victim who did not recover.
	if kind == "chase" and opp != null and _throw_chord() and _try_throw(opp):
		return
	match kind:
		"ripple":
			vx = 0
			if t == 0 and sim != null:
				sim.add_event({"type": "ripple", "idx": idx, "x": px(), "y": py()})
		"chase":
			if opp != null:
				var tx := opp.x
				var ty := opp.y + (110 if opp.juggle_open() else 70) * FP
				x += clampi((tx - x) / 3, -CHASE_HOME, CHASE_HOME)
				y += clampi((ty - y) / 3, -1800, 1800)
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
				var hop := int(m.get("rise_vy", 0))
				if hop <= 0:
					hop = 1700
				vy = hop
				vx = facing * int(m.get("rise_vx", 150))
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
			var arrived := int(m.get("tele_at", s))
			if t == arrived:
				_do_teleport(opp, String(m["tier"]) == "blink")
				if opp != null and opp.state == S_HIT:
					opp.hitstun = maxi(opp.hitstun, 18)
			if t >= arrived and _try_teleport_follow(opp):
				return
		"projectile":
			if t == s and sim != null:
				sim.spawn_projectile(self, m)
		"transform":
			if t == s:
				var nid := String(m.get("transform", ""))
				if nid != "":
					var keep := clip_owner
					var entered := kit()
					apply_form(nid)
					clip_owner = keep if keep != null else def
					form_scale = float(entered.get("form", 1.0))
					form_bonus = float(entered.get("install", 1.0))
					form_start_delay = maxi(int(m["recovery"]), 1)
		"movement":
			if t == int(m.get("tele_at", s)):
				_do_slide(int(m.get("travel", 90)))
		"cashout":
			if y <= 0:
				vx = vx * 60 / 100
		"revert":
			pass
		"grab":
			if String(m.get("slot", "")) == "throw" and move_hit and not throw_tossed:
				throw_dir = _throw_stick()
				_pin_throw_victim(opp)
				var toss_at := int(m.get("toss_at", 0))
				if toss_at <= 0:
					toss_at = s + 30
				if y > 0:
					toss_at = mini(toss_at, move_confirm + AIR_THROW_HOLD)
				if t >= toss_at and sim != null:
					sim.finish_throw(self, opp, throw_dir)
			elif t >= s and t < s + maxi(a, 1) and not move_hit and sim != null:
				if not sim.try_grab(self, m) and t >= s + maxi(a, 1) - 1:
					whiff_pad = 18
					invuln = 0
		"buff":
			if t == s:
				buff = 300
				buff_total = 300
				buff_src = String(m.get("name", "POWER")).to_upper()
				if sim != null:
					sim.add_event({"type": "buff", "idx": idx, "x": px(), "y": py(), "name": buff_src, "ticks": buff_total})
		"copy":
			pass
		_:
			if y <= 0:
				if bool(m.get("charge_lunge", false)) and t < s + 3:
					vx = facing * 1560
				else:
					vx = vx * (88 if lunge else 60) / 100
	# ---- homing: strong moves and chained moves close the gap while winding up, so they reach
	if t < s and y <= 0 and opp != null and kind in ["strike", "rising", "grab"]:
		var cap := 0
		if String(m.get("slot", "")) == "throw":
			if opp.state == S_HIT or opp.juggle_open() or opp.state == S_BLOCK:
				cap = 2600
			else:
				cap = 1400
		elif tier == "finisher" or tier == "screen":
			cap = 3400
		elif tier == "super":
			cap = 2600
		elif tier == "regular" or tier == "style":
			cap = 1700
		elif snap and (opp.state == S_HIT or opp.state == S_BLOCK):
			cap = 2400 if bool(m.get("chain_visual", false)) else 1500
		elif tier == "normal":
			cap = 520
		if cap > 0 and ((opp.x > x) == (facing > 0)):
			var want := push_half() + opp.push_half() + 10.0
			if String(m.get("slot", "")) == "throw":
				want -= 14.0
			var gap := absf(float(opp.x - x)) / float(MatchSim.FP) - want
			if gap > 0.0:
				var step := mini(int(gap * float(MatchSim.FP)) / maxi(s - t, 1) + 1, cap)
				x += facing * step
	if y > 0 and is_throw_hold():
		# Air grab: the thrower and the victim hang in the air together until the toss.
		vx = 0
		vy = 0
	elif kind != "chase" and (not grounded() or vy > 0):
		_physics()
		if grounded() and vy <= 0:
			y = 0
			vx = 0
			if bool(m["air"]) or kind == "divekick":
				if String(m.get("slot", "")) == "throw":
					land_lag = AIR_THROW_LAND
				move = null
				_land()
				return
	if not move_hit and t == s + a and _whiff_open(m):
		whiff_pad = maxi(whiff_pad, 18 if String(m.get("kind", "")) == "grab" else 16)
		invuln = 0
	move_tick += 1
	var end_at := int(m["total"]) + whiff_pad
	if bool(m.get("style", false)) and m.get("next") != null:
		var opened := s if not move_hit else mini(s, move_confirm)
		end_at = maxi(end_at, opened + STYLE_FOLLOW_TO + int(kit().get("style", 0)) + 1)
	if move_tick >= end_at:
		if String(m.get("slot", "")) == "throw" and move_hit and not throw_tossed and sim != null:
			sim.finish_throw(self, opp, throw_dir)
		var nx = m["next"]
		if nx != null and not bool(m.get("style", false)) and (not bool(nx["req_hit"]) or move_hit):
			_face_opponent(opp)
			start_move(nx, true, true)
			return
		var end_kind := String(m.get("kind", ""))
		move = null
		vx = 0
		if end_kind == "copy":
			_borrow_face(opp)
		elif cashout_pending or end_kind == "revert":
			cashout_pending = false
			apply_form(form_base_id)
		clip_owner = def
		if y > 0:
			if String(m.get("slot", "")) == "throw":
				land_lag = AIR_THROW_LAND
			set_state(S_AIR)
		else:
			_to_neutral()

func _whiff_open(m: Dictionary) -> bool:
	var kind := String(m.get("kind", ""))
	if kind == "rising" or kind == "grab":
		return true
	var slot := String(m.get("slot", ""))
	var clip := String(m.get("clip", "")).to_lower()
	return slot == "2M" or clip == "uppercut" or slot == "throw" or slot == "crash"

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
	var r := Rect2()
	var core = def.cel_box(anim_clip, anim_cel, "core")
	if def.limb_hits() and core != null:
		return rect_from_local(core).grow(4.0)
	if def.cel_authored(anim_clip, anim_cel) and core != null:
		r = rect_from_local(core)
	if r.size.x < 8.0:
		var top := def.idle_top * 0.94
		var bottom := 0.0
		if core != null:
			top = clampf(float(core[3]) - 12.0, 70.0, def.idle_top)
			bottom = maxf(float(core[1]) - anim_lift, 0.0)
			top -= anim_lift
		if state == S_DOWN or state == S_KO:
			top = 70.0
		var half := 58.0 * maxf(def.scale, 0.9)
		if state == S_DOWN or state == S_KO or state == S_FALL:
			half = 70.0
		r = Rect2(px() - half, py() + bottom, half * 2.0, maxf(top - bottom, 30.0))
	# Authored cores can sit behind the origin. Keep a body column on the
	# feet so a jab at stance lockout still has something to hit.
	var col_w := push_half() * 1.36
	var col := Rect2(px() - col_w * 0.5, r.position.y, col_w, maxf(r.size.y, 90.0))
	return r.merge(col)

func _box_scale() -> float:
	# Commodious (and anyone flagged limb_hits) already stored boxes in world pixels.
	if def.limb_hits():
		return 1.0
	return maxf(def.scale, 0.85)

const HIT_REACH := 28.0

func _extend_hit(r: Rect2) -> Rect2:
	if r.size.x <= 0.0:
		return r
	if facing > 0:
		r.size.x += HIT_REACH
	else:
		r.position.x -= HIT_REACH
		r.size.x += HIT_REACH
	r.position.y -= 6.0
	r.size.y += 12.0
	return r

func rect_from_local(b: Array) -> Rect2:
	var sc := _box_scale()
	var x1 := float(b[0]) * sc
	var y1 := float(b[1]) * sc
	var x2 := float(b[2]) * sc
	var y2 := float(b[3]) * sc
	var p := px()
	var rx1 := p + x1 if facing > 0 else p - x2
	var rx2 := p + x2 if facing > 0 else p - x1
	return Rect2(rx1, py() + y1, maxf(rx2 - rx1, 8.0), maxf(y2 - y1, 8.0))

func rect_for(m: Dictionary) -> Rect2:
	var hb: Array = m["hitbox"]
	var vs := _box_scale()
	if move != null and not def.limb_hits():
		vs *= clampf(def.idle_top / maxf(def.cel_height(String(m["clip"]), anim_cel), 80.0), 0.88, 1.12)
	var x1 := float(hb[0]) * vs
	var y1 := float(hb[1]) * vs
	var x2 := float(hb[2]) * vs
	var y2 := float(hb[3]) * vs
	var kind := String(m.get("kind", "strike"))
	if not def.limb_hits() and kind in ["strike", "rising", "grab", "dash", "divekick"]:
		x2 = maxf(x2, 208.0)
	var p := px()
	var rx1 := p + x1 if facing > 0 else p - x2
	var rx2 := p + x2 if facing > 0 else p - x1
	return Rect2(rx1, py() + y1, rx2 - rx1, y2 - y1)

func attack_rect() -> Rect2:
	if move == null:
		return Rect2()
	if String(move.get("kind", "")) == "ripple":
		return _ripple_rect()
	if not hit_active():
		return _extend_hit(rect_for(move))
	var clip := String(move.get("clip", ""))
	# The picture's own front box is the hit. A fitted body does not keep the
	# old full-size reach, and it does not grow past the drawing.
	if def.limb_hits() or (bool(move.get("chain_visual", false)) and def.cel_authored(clip, anim_cel)):
		var hb = def.cel_box(clip, anim_cel, "front")
		if hb == null:
			hb = def.cel_box(clip, anim_cel, "bbox")
		if hb != null:
			return _extend_hit(rect_from_local(hb))
	# Body-to-fist range (so a jab still reaches at stance lockout). Authored
	# glove boxes can grow that, but they must not shrink it back to the fist.
	var r := rect_for(move)
	if def.cel_authored(clip, anim_cel):
		var hb2 = def.cel_box(clip, anim_cel, "front")
		if hb2 != null:
			r = r.merge(rect_from_local(hb2))
	return _extend_hit(r)

## Would move `m`, started right now, overlap the opponent's current hurtbox?
func would_hit(m: Dictionary, opp: Fighter) -> bool:
	if int(m["active"]) <= 0:
		return false
	return _extend_hit(rect_for(m)).intersects(opp.hurt_rect())

func push_half() -> float:
	if def.limb_hits():
		# Stand at the current body, not the old full-size lockout.
		var half := 48.0
		var core = def.cel_box(anim_clip, anim_cel, "core")
		if core != null:
			half = maxf(absf(float(core[0])), absf(float(core[2])))
		if state == S_ATTACK:
			half *= 0.92
		return clampf(half, 28.0, 120.0)
	# Lockout is the current stance, not a skinny torso. Idle feet on these
	# 512 canvases run ~80â€“110 px from origin, then the sprite is scaled up.
	var sc := maxf(def.scale, 0.9)
	var half := 90.0 * sc
	var core = def.cel_box(anim_clip, anim_cel, "core")
	if core != null:
		var body := maxf(absf(float(core[0])), absf(float(core[2])))
		half = maxf(half, body * 1.5 * sc)
	var bbox = def.cel_box(anim_clip, anim_cel, "bbox")
	if bbox != null:
		var stance := maxf(absf(float(bbox[0])), absf(float(bbox[2])))
		half = maxf(half, minf(stance, 132.0) * 0.80 * sc)
	if state == S_ATTACK:
		half = maxf(half * 0.92, 84.0)
	return clampf(half, 88.0, 118.0)

# ----------------------------------------------------------------------------------------------
# Called by the match when this fighter is struck
# ----------------------------------------------------------------------------------------------
func enter_hit(ticks: int, light: bool, pose: String = "") -> void:
	if cashout_pending or (move != null and (bool(move.get("cashout", false)) or String(move.get("kind", "")) == "cashout")):
		pending_base_return = true
		cashout_pending = false
		form_timer_on = false
	clash_open = false
	hitstun = ticks
	hitstun_total = maxi(ticks, 1)
	hit_tick = 0
	hit_light = light
	hit_pose = pose
	if y > 0:
		_seed_tumble(light)
		if hit_pose == "":
			hit_pose = _air_hit_clip(light)
	grab_hold = 0
	throw_rush = false
	move = null
	clip_owner = def
	set_state(S_HIT)
	flash = 3

func enter_grabbed(ticks: int) -> void:
	enter_hit(ticks, false, "grabbed")
	grab_hold = ticks
	invuln = maxi(invuln, ticks)
	vx = 0
	vy = 0

func grab_hook() -> Vector2:
	# Hand / wrap point on the current throw cel. Victim snaps here so the clinch reads.
	var sc := maxf(def.scale, 0.85)
	var hx := 58.0 * sc
	var hy := 42.0 * sc
	var front = def.cel_box(anim_clip, anim_cel, "front")
	if front != null:
		var fx := (float(front[0]) + float(front[2])) * 0.5 * sc
		var fy := (float(front[1]) + float(front[3])) * 0.5 * sc
		if fx > 20.0:
			hx = fx
		hy = clampf(fy, 22.0, 88.0)
	return Vector2(hx, hy)

func _pin_throw_victim(opp: Fighter) -> void:
	if opp == null or opp.hit_pose != "grabbed":
		return
	var hook := grab_hook()
	opp.x = x + facing * int(hook.x * float(FP))
	if y > 0 or opp.y > 0:
		opp.y = maxi(maxi(y, opp.y), int(maxf(hook.y * 0.55, 16.0) * float(FP)))
	else:
		opp.y = int(maxf(hook.y * 0.55, 16.0) * float(FP))
	opp.vx = 0
	opp.vy = 0
	opp.facing = -facing
	opp.grab_hold = maxi(opp.grab_hold, 1)

func _hold_grabbed(opp: Fighter) -> void:
	vx = 0
	vy = 0
	hit_tick += 1
	var atk: Fighter = opp
	if sim != null:
		atk = sim.fighters[1 - idx]
	if atk != null:
		var hook := atk.grab_hook() if atk.is_throw_hold() else Vector2(58.0, 42.0)
		x = atk.x + atk.facing * int(hook.x * float(FP))
		y = int(maxf(hook.y * 0.55, 16.0) * float(FP))
		if atk.y > 0:
			y = maxi(y, atk.y)  # air grab: both hang together at the thrower's height
		facing = -atk.facing
		if atk.is_throw_hold():
			atk.throw_dir = atk._throw_stick()
			return
		# The thrower's hold ended early (an air grab that reaches the ground cuts the move): finish
		# the throw right now instead of leaving the victim pinned for ~45 ticks.
		if sim != null and not atk.throw_tossed and hit_pose == "grabbed":
			sim.finish_throw(atk, self, atk.throw_dir)
			return
	if hit_tick > 48:
		var dir := atk.throw_dir if atk != null else THROW_FWD
		var face := atk.facing if atk != null else -facing
		enter_thrown(dir, 36, face)

func _tick_thrown(opp: Fighter) -> void:
	hit_tick += 1
	hitstun -= 1
	if hit_tick >= 8:
		var mashing := (buf.masks[buf.head] & (Inp.BL | Inp.BM | Inp.BH | Inp.BK | Inp.DASH | Inp.PARRY)) != 0
		if mashing and (hit_tick % 2) == 0:
			hitstun = maxi(hitstun - 5, 0)
		# Recovery from a throw: parry (button or away-down tap), any attack, a dash, or holding
		# block. Whoever takes it cannot be juggle-grabbed again; whoever misses it can be.
		if not air_locked and hit_tick >= 8 and hit_tick <= THROWN_RECOVER_TO and _thrown_recover_input():
			if buf.pressed(9, BUFFER) or _parry_tap():
				if not _try_spend_parry():
					return
			elif _pressed_button() >= 0:
				buf.consume(_pressed_button())
			air_locked = true
			invuln = maxi(invuln, 8)
			clash_open = true
			enter_clash(14)
			y = maxi(y, 80)
			return
	var was_air := y > 0
	_physics()
	if was_air and y <= 0:
		y = 0
		vx = 0
		vy = 0
		juggle = 0
		if hitstun <= 0:
			air_locked = true
			invuln = maxi(invuln, 8)
			_to_neutral()
		else:
			air_locked = false
			clash_open = false
			set_state(S_DOWN)
			down_ticks = 9999 if is_ko else 34
			if sim != null:
				sim.add_event({"type": "land", "x": px(), "y": 0.0, "idx": idx, "hard": true})
	elif hitstun <= 0:
		if y > 0:
			air_locked = true
			invuln = maxi(invuln, 6)
			set_state(S_AIR)
		else:
			air_locked = true
			invuln = maxi(invuln, 8)
			_to_neutral()

func _thrown_recover_input() -> bool:
	if buf.pressed(9, BUFFER) or _parry_tap():
		return true
	if hit_tick < THROWN_RECOVER_FROM:
		return false
	if _pressed_button() >= 0 or buf.pressed(8, BUFFER) or buf.pressed(Inp.BTN_BACKDASH, BUFFER):
		return true
	# holding block counts too, but only a little later so a chase grab has a real window
	return hit_tick >= THROWN_RECOVER_FROM + 8 and buf.was_held(back_bit(), 2) and buf.held(back_bit())

func enter_thrown(dir: int, ticks: int = 36, launch_facing: int = 0) -> void:
	var up := dir == THROW_UP
	var pose := "thrown_up" if up and def.has_clip("thrown_up") else "thrown"
	enter_hit(ticks, false, pose)
	y = maxi(y, 80)
	juggle += 1
	air_locked = false
	grab_hold = 0
	throw_chain += 1
	var face := launch_facing if launch_facing != 0 else -facing
	var toss := _throw_toss_vector(dir, face)
	vy = toss.y
	vx = toss.x


func _throw_toss_vector(dir: int, thrower_facing: int) -> Vector2i:
	if dir == THROW_UP:
		return Vector2i(thrower_facing * 140, 2480)
	if dir == THROW_DOWN:
		return Vector2i(thrower_facing * 220, -2600)
	if dir == THROW_BACK:
		return Vector2i(-thrower_facing * 1620, 1220)
	if dir == THROW_LEFT:
		return Vector2i(-thrower_facing * 1620, 1180)
	if dir == THROW_RIGHT:
		return Vector2i(thrower_facing * 1620, 1180)
	return Vector2i(thrower_facing * 1560, 1240)


func _throw_landing_side(dir: int, thrower_facing: int) -> int:
	if dir == THROW_BACK or dir == THROW_LEFT:
		return -thrower_facing
	if dir == THROW_RIGHT:
		return thrower_facing
	return thrower_facing


func snap_thrown_past(thrower: Fighter, dir: int) -> void:
	if thrower == null:
		return
	var side := _throw_landing_side(dir, thrower.facing)
	var off := int(94.0 * float(FP))
	x = thrower.x + side * off
	facing = -side
	vx = side * (160 if dir == THROW_DOWN else 820)

func enter_clash(ticks: int, heavy: bool = false) -> void:
	clash_open = true
	hitstun = ticks
	hitstun_total = maxi(ticks, 1)
	hit_tick = 0
	hit_light = not heavy
	move = null
	heavy_cocked = false
	heavy_charge = 0
	combo_charge = false
	hit_done = true
	set_state(S_HIT)
	flash = 2
	invuln = maxi(invuln, 5)

func enter_block(ticks: int, crouch: bool) -> void:
	blockstun = ticks
	block_tick = 0
	block_crouch = crouch
	move = null
	heavy_cocked = false
	heavy_charge = 0
	combo_charge = false
	set_state(S_BLOCK)

func enter_fall(vel_y: int, vel_x: int) -> void:
	move = null
	heavy_cocked = false
	heavy_charge = 0
	combo_charge = false
	vy = vel_y
	vx = vel_x
	_seed_tumble(false)
	if grounded():
		y = maxi(y, 1)
	set_state(S_FALL)
	flash = 3

func is_blocking_input() -> bool:
	return (buf.masks[buf.head] & back_bit()) != 0

func _borrow_face(opp: Fighter) -> void:
	if opp == null or opp.def == null:
		return
	if def.id != form_base_id:
		return
	var nid := opp.form_base_id if opp.form_base_id != "" else opp.def.id
	if nid == "" or nid == def.id or nid == form_base_id:
		return
	var entered := kit()
	apply_form(nid)
	form_scale = maxf(form_scale, float(entered.get("form", 1.0)))
	form_bonus = maxf(form_bonus, float(entered.get("install", 1.0)))
	form_timer = int(round(900.0 * form_scale))
	form_timer_on = true
	form_start_delay = 0
	pending_base_return = false

func apply_form(fid: String) -> void:
	if fid == "" or def == null or def.id == fid:
		return
	var nxt := FighterDef.load_by_id(fid)
	if nxt == null or nxt.id == "":
		return
	var keep_hp := hp
	var keep_meter := meter
	def = nxt
	clip_owner = nxt
	hp = keep_hp
	meter = keep_meter
	_build_system_moves()
	if sim != null:
		sim.add_event({"type": "form", "idx": idx, "id": fid, "x": px(), "y": py()})

func _do_slide(dist: int) -> void:
	var dirn := facing
	var mask := buf.masks[buf.head]
	if (mask & Inp.LEFT) != 0:
		dirn = -1
	elif (mask & Inp.RIGHT) != 0:
		dirn = 1
	var lim := int((MatchSim.STAGE_HALF - 60) * FP)
	x = clampi(x + dirn * dist * FP, -lim, lim)
	if sim != null:
		sim.add_event({"type": "teleport", "x0": px() - float(dirn * dist), "x1": px(), "y": py(), "idx": idx})

func _tick_form() -> void:
	if form_start_delay > 0:
		form_start_delay -= 1
		if form_start_delay == 0 and def.id != form_base_id:
			form_timer = int(round(900.0 * form_scale))
			form_timer_on = true
	elif form_timer_on and grab_hold <= 0:
		form_timer -= 1
		if form_timer <= 0:
			form_timer_on = false
			pending_base_return = true
	if pending_base_return:
		_try_safe_revert()

func _try_safe_revert() -> void:
	if def.id == form_base_id:
		pending_base_return = false
		return
	if y > 0:
		return
	match state:
		S_ATTACK, S_HIT, S_BLOCK, S_KO, S_DOWN, S_WAKE, S_INTRO, S_EXCHANGE, S_FALL:
			return
	if grab_hold > 0:
		return
	pending_base_return = false
	apply_form(form_base_id)
	if def.has_clip("borrowed_face_reversion"):
		var rm := def._make_move("borrowed_face_reversion", "Borrowed Face Reversion", 0, 0, 22, {
			"kind": "revert", "tier": "regular", "dmg": 0
		})
		start_move(rm, false)
	elif def.has_clip("revert_to_base"):
		var rm2 := def._make_move("revert_to_base", "Revert", 0, 0, 20, {
			"kind": "revert", "tier": "regular", "dmg": 0
		})
		start_move(rm2, false)

func _seed_tumble(light: bool) -> void:
	tumble_kind = posmod(juggle + combo_hits + (0 if light else 1) + (1 if vy > 1400 else 0), 3)
	tumble_sign = -1 if vx < 0 else 1
	if tumble_sign == 0:
		tumble_sign = -facing

func _first_clip(names: Array) -> String:
	for n in names:
		if def.has_clip(String(n)):
			return String(n)
	return ""

func _air_hit_clip(light: bool) -> String:
	var named := _first_clip(["air_hit_light" if light else "air_hit_heavy"])
	if named != "":
		return named
	if tumble_kind == 1:
		named = _first_clip(["air_tumble", "thrown_up", "thrown"])
	elif tumble_kind == 2:
		named = _first_clip(["thrown_up", "air_tumble", "thrown"])
	else:
		named = _first_clip(["thrown", "air_tumble", "thrown_up"])
	if named != "":
		return named
	return "light_hit_reaction" if light else "heavy_hit_reaction"

func _air_tumble_clip() -> String:
	if tumble_kind == 1:
		return _first_clip(["air_hit_heavy", "air_tumble", "thrown"])
	if tumble_kind == 2:
		return _first_clip(["thrown_up", "air_tumble", "air_hit_heavy"])
	return _first_clip(["air_tumble", "air_hit_heavy", "thrown", "air_hit_light"])

func _jump_air_clip() -> String:
	return _jump_clip_for(jump_dir)

func _jump_clip_for(dir: int) -> String:
	if dir > 0 and def.has_clip("jump_forward"):
		return "jump_forward"
	if dir < 0 and def.has_clip("jump_backward"):
		return "jump_backward"
	return "jump"

## Last cels of a directional jump clip are the landing. 14-cel art keeps 3, older 8-cel art keeps 2.
func _jump_land_cels(c: String) -> int:
	return 3 if def.clip_cels(c) >= 12 else 2

## Cel for a directional jump in the air, from where the body is on the arc, not a timer.
## First hop: rise and fall without the somersault. Double jump starts on the flip cel.
func _jump_arc_cel(c: String) -> int:
	var n := def.clip_cels(c)
	var air := maxi(n - _jump_land_cels(c), 1)
	if jump_vy0 <= 0:
		return maxi(air - 3, 0)
	var p := clampi((jump_vy0 - vy) * air / (2 * jump_vy0), 0, air - 1)
	var flip := air / 2
	if double_jumped:
		if double_jump_tick < DOUBLE_JUMP_FLIP:
			return clampi(flip + double_jump_tick / 4, 0, air - 1)
		return clampi(flip + p * (air - 1 - flip) / maxi(air - 1, 1), flip, air - 1)
	var rise_end := maxi(flip - 1, 0)
	if vy >= 0:
		return clampi(p * maxi(rise_end, 1) / maxi(air / 2, 1), 0, rise_end)
	var fall0 := mini(flip + 1, air - 1)
	return clampi(fall0 + (-vy) * (air - 1 - fall0) / maxi(jump_vy0, 1), fall0, air - 1)

func _jump_land_cel(c: String) -> int:
	var n := def.clip_cels(c)
	var lc := _jump_land_cels(c)
	var span := maxi(land_wait, 1)
	return n - lc + mini(lc - 1, state_tick * lc / span)

# ----------------------------------------------------------------------------------------------
# Animation selection (pure function of sim state)
# ----------------------------------------------------------------------------------------------
func _update_anim() -> void:
	anim_lift = 0.0
	var c := "idle"
	var cel := 0
	if reflect_ticks > 0 and def.has_clip("reflect"):
		c = "reflect"
		cel = def.cel_at("reflect", def.play_tick("reflect", REFLECT_TICKS - reflect_ticks), false)
		anim_clip = c
		anim_cel = clampi(cel, 0, def.clip_cels(c) - 1)
		return
	if surge_anim > 0 and def.has_clip("surge") and (state == S_IDLE or state == S_WALK):
		c = "surge"
		cel = def.cel_at("surge", def.play_tick("surge", def.clip_total("surge") - surge_anim), false)
		anim_clip = c
		anim_cel = clampi(cel, 0, def.clip_cels(c) - 1)
		return
	match state:
		S_IDLE:
			c = "idle"
			cel = def.cel_at("idle", def.play_tick("idle", state_tick))
		S_INTRO:
			if def.has_clip("intro"):
				c = "intro"
				cel = def.cel_at("intro", def.play_tick("intro", state_tick), false)
			else:
				c = "idle"
				cel = def.cel_at("idle", def.play_tick("idle", state_tick))
		S_WIN:
			c = "idle"
			cel = def.cel_at("idle", def.play_tick("idle", state_tick))
		S_WALK:
			c = "walk_forward" if vx * facing >= 0 else "walk_backward"
			if not def.has_clip(c):
				c = "idle"
			cel = def.cel_at(c, def.play_tick(c, state_tick, 2.0))
		S_CROUCH:
			if is_blocking_input() and def.has_clip("crouch_block"):
				c = "crouch_block"
				cel = def.cel_at(c, def.play_tick(c, state_tick), true)
			else:
				c = "crouch"
				cel = def.cel_at("crouch", def.play_tick("crouch", state_tick), false)
		S_PREJUMP:
			c = "jump"
			cel = 0
		S_AIR:
			if is_blocking_input() and def.has_clip("stand_block"):
				c = "stand_block"
				cel = def.cel_at(c, def.play_tick(c, state_tick), true)
			else:
				c = _jump_air_clip()
				if c == "jump":
					if double_jumped and double_jump_tick < DOUBLE_JUMP_FLIP:
						cel = 2
					elif vy > 900:
						cel = 1
					elif vy > -900:
						cel = 1 if not double_jumped else 3
					else:
						cel = 3
				else:
					cel = _jump_arc_cel(c)
		S_LAND:
			c = _jump_clip_for(land_dir)
			if c == "jump":
				cel = 4 if state_tick < 2 else 5
			else:
				cel = _jump_land_cel(c)
		S_DASH:
			c = "dash"
			cel = def.cel_scaled("dash", def.play_tick("dash", state_tick), 10)
		S_RUN:
			c = "walk_forward" if def.has_clip("walk_forward") else "run"
			if not def.has_clip(c):
				c = "dash" if def.has_clip("dash") else "idle"
			cel = def.cel_at(c, def.play_tick(c, state_tick, 3.0))
		S_CHARGE:
			c = "charge" if def.has_clip("charge") else "crouch"
			cel = def.cel_at(c, def.play_tick(c, state_tick))
		S_EXCHANGE:
			c = "exchange" if def.has_clip("exchange") else ("dash" if def.has_clip("dash") else "idle")
			cel = def.cel_at(c, def.play_tick(c, state_tick))
		S_AIR_DASH:
			c = _jump_air_clip()
			if c == "jump":
				c = "dash" if def.has_clip("dash") else "jump"
			cel = def.cel_scaled(c, def.play_tick(c, state_tick), AIR_DASH_TICKS)
		S_BACKDASH:
			c = "walk_backward" if def.has_clip("walk_backward") else "idle"
			cel = def.cel_at(c, def.play_tick(c, state_tick, 2.0))
		S_ATTACK:
			if move != null:
				c = String(move["clip"])
				var src: FighterDef = clip_owner if clip_owner != null else def
				cel = src.move_cel(move, move_tick)
				if def.has_clip("charge_heavy") and (heavy_cocked or float(move.get("charge_ratio", 0.0)) > 0.0):
					c = "charge_heavy"
					var cn := def.clip_cels(c)
					var hold_n := maxi(cn / 2, 1)
					if heavy_cocked:
						cel = clampi(int(float(hold_n - 1) * clampf(float(heavy_charge) / float(HEAVY_FULL), 0.0, 1.0)), 0, hold_n - 1)
					else:
						var tail := maxi(cn - hold_n, 1)
						cel = hold_n + mini(tail - 1, move_tick * tail / maxi(int(move.get("total", 1)), 1))
		S_HIT:
			if hit_pose != "" and def.has_clip(hit_pose):
				c = hit_pose
			elif hit_pose == "parry_stun" and def.has_clip("parry_stun"):
				c = "parry_stun"
			elif hit_pose == "grabbed" and def.has_clip("grabbed"):
				c = "grabbed"
			elif hit_pose.begins_with("thrown") and def.has_clip("thrown"):
				c = "thrown"
			elif y > 0:
				c = _air_hit_clip(hit_light)
			else:
				c = "light_hit_reaction" if hit_light else "heavy_hit_reaction"
			if c == "jump":
				cel = 1 + posmod(hit_tick / 3, 3)
			elif y <= 0 and hit_pose == "":
				# Each mash restarts the flinch. Hold that picture so the string does not
				# play the stand-back-up frames between hits.
				var hold_for := maxi(8, (hitstun_total * 2) / 3)
				if hit_tick < hold_for:
					cel = 0
				else:
					cel = def.cel_scaled(c, def.play_tick(c, hit_tick - hold_for), maxi(hitstun_total - hold_for + 2, 1))
			else:
				cel = def.cel_scaled(c, def.play_tick(c, hit_tick), hitstun_total + 2)
		S_BLOCK:
			if block_crouch:
				c = "crouch_block" if def.has_clip("crouch_block") else "crouch"
			elif y > 0 and def.has_clip("stand_block"):
				c = "stand_block"
			elif def.has_clip("stand_block"):
				c = "stand_block"
			else:
				c = "counter_parry" if def.has_clip("counter_parry") else "idle"
			cel = def.cel_at(c, def.play_tick(c, block_tick), true)
		S_FALL:
			c = _air_tumble_clip()
			if c == "jump":
				cel = 1 + posmod(state_tick / 3, 3)
			elif c == "knockout":
				cel = mini(def.cel_at("knockout", def.play_tick("knockout", state_tick), false), 2)
			else:
				cel = def.cel_at(c, def.play_tick(c, state_tick), true)
		S_DOWN:
			c = "knockout"
			cel = 5 + mini(def.play_tick("knockout", state_tick) / 5, 2)
		S_WAKE:
			c = "knockout"
			cel = 7 - mini(def.play_tick("knockout", state_tick) * 4 / maxi(wake_total, 1), 3)
		S_KO:
			c = "knockout"
			cel = def.clip_cels("knockout") - 1
	var src: FighterDef = clip_owner if (state == S_ATTACK and clip_owner != null) else def
	if not src.has_clip(c):
		if def.has_clip(c):
			src = def
		else:
			c = "idle"
			src = def
	anim_clip = c
	anim_cel = clampi(cel, 0, src.clip_cels(c) - 1)
