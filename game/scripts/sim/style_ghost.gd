class_name StyleGhost
extends RefCounted
## Per-character habit table.  Records what a human committed to in a situation
## (range, own state, opponent state) and later rolls from those odds.
## Saved at user://style/<character>.json so the same ghost is there next session.

const DIR := "user://style"
const MIN_BIN := 6
const DECAY_AT := 72

static var _open := {}

var character_id := ""
var bins := {}
var samples := 0
var dirty := 0

static func for_id(id: String) -> StyleGhost:
	var key := _safe(id)
	if key == "":
		return null
	if _open.has(key):
		return _open[key]
	var g := StyleGhost.new()
	g.character_id = key
	g._load()
	_open[key] = g
	return g

static func for_fighter(f: Fighter) -> StyleGhost:
	if f == null or f.def == null:
		return null
	var id := f.form_base_id if f.form_base_id != "" else f.def.id
	return for_id(id)

static func flush_all() -> void:
	for key in _open.keys():
		(_open[key] as StyleGhost).save()

static func release(id: String) -> void:
	_open.erase(_safe(id))

static func self_tag(state: int) -> String:
	match state:
		Fighter.S_CROUCH:
			return "crh"
		Fighter.S_BLOCK:
			return "blk"
		Fighter.S_HIT, Fighter.S_FALL:
			return "hit"
		Fighter.S_DOWN, Fighter.S_KO:
			return "down"
		Fighter.S_WAKE:
			return "wake"
		Fighter.S_AIR, Fighter.S_PREJUMP, Fighter.S_AIR_DASH:
			return "air"
		Fighter.S_ATTACK:
			return "atk"
		_:
			return "neu"

static func range_tag(me: Fighter, opp: Fighter) -> String:
	var dist := absf(opp.px() - me.px())
	if dist < Fighter.THROW_RANGE:
		return "throw"
	var reach := 160.0
	if me.def != null:
		for s in ["5L", "5K", "5H"]:
			if me.def.normals.has(s):
				var hb = me.def.normals[s].get("hitbox", [])
				if hb is Array and (hb as Array).size() >= 3:
					reach = maxf(reach, float(hb[2]))
	if dist < reach + 36.0:
		return "close"
	if dist < reach + 240.0:
		return "mid"
	return "far"

static func situation(me: Fighter, opp: Fighter, self_state: int) -> String:
	return "%s|%s|%s" % [range_tag(me, opp), self_tag(self_state), self_tag(opp.state)]

## Action that just started, or "" if this state is not a choice.
static func action_of(f: Fighter) -> String:
	match f.state:
		Fighter.S_ATTACK:
			if f.move == null:
				return ""
			var m: Dictionary = f.move
			if String(m.get("slot", "")) == "throw":
				return "throw"
			if String(m.get("kind", "")) == "parry":
				return "parry"
			if bool(m.get("style", false)):
				return "style"
			if String(m.get("tier", "")) == "normal":
				var slot := String(m.get("slot", ""))
				return "n:" + slot if slot != "" else ""
			var cmd := String(m.get("command", ""))
			return "s:" + cmd if cmd != "" else ""
		Fighter.S_DASH:
			return "dash"
		Fighter.S_BACKDASH:
			return "backdash"
		Fighter.S_AIR_DASH:
			return "airback" if f.vx * f.facing < 0 else "airdash"
		Fighter.S_PREJUMP:
			if f.prejump_vx * f.facing > 80:
				return "jumpf"
			if f.prejump_vx * f.facing < -80:
				return "jumpb"
			return "jump"
		Fighter.S_RUN:
			return "run"
		Fighter.S_CHARGE:
			return "charge"
		Fighter.S_CROUCH:
			return "crouch"
		Fighter.S_WALK:
			return "walkb" if f.vx * f.facing < 0 else "walkf"
		Fighter.S_BLOCK:
			return "blockl" if f.block_crouch else "blockh"
		_:
			return ""

## A held B. Recorded on release, not when the swing starts, so a tap and a charge stay different.
static func is_charge_heavy(f: Fighter) -> bool:
	if f.state != Fighter.S_ATTACK or f.move == null or f.y > 0:
		return false
	var m: Dictionary = f.move
	if String(m.get("tier", "")) != "normal":
		return false
	var slot := String(m.get("slot", ""))
	return slot.ends_with("H") or slot.ends_with("Hf")

static func weight_of(act: String) -> int:
	if act.begins_with("h:"):
		return 8
	if act.begins_with("n:") or act.begins_with("s:") or act in ["throw", "parry", "style", "surge", "dash", "backdash", "jump", "jumpf", "jumpb", "airdash", "airback"]:
		return 4
	if act.begins_with("block") or act == "eat":
		return 2
	return 1

## Record the action that began this frame.  prev_state is the state before the step.
static func observe(me: Fighter, opp: Fighter, prev_state: int) -> void:
	if me.state_tick != 0 or prev_state == me.state:
		return
	if is_charge_heavy(me):
		return
	var act := action_of(me)
	if act == "":
		return
	var who := for_fighter(me)
	if who == null:
		return
	var st := prev_state if prev_state >= 0 else me.state
	who.note(situation(me, opp, st), act, weight_of(act))

func note(key: String, act: String, w: int = 1) -> void:
	if key == "" or act == "" or w <= 0:
		return
	if not bins.has(key):
		bins[key] = {}
	var bin: Dictionary = bins[key]
	bin[act] = int(bin.get(act, 0)) + w
	samples += w
	dirty += w
	var total := 0
	for k in bin.keys():
		total += int(bin[k])
	if total > DECAY_AT:
		var now := 0
		var drop: Array = []
		for k in bin.keys():
			var c := int(bin[k]) * 3 / 4
			if c <= 0:
				drop.append(k)
			else:
				bin[k] = c
				now += c
		for k in drop:
			bin.erase(k)
		samples = maxi(0, samples - (total - now))
	if dirty >= 16:
		save()

## Empty string when this situation (and its coarser fallbacks) is still thin.
func pick(key: String, rng: RandomNumberGenerator, reject: Array = []) -> String:
	var bin := _merged(key)
	var total := 0
	for act in bin.keys():
		if reject.has(String(act)):
			continue
		total += int(bin[act])
	if total <= 0:
		return ""
	if reject.is_empty() and total < MIN_BIN:
		return ""
	var roll := rng.randi() % total
	for act in bin.keys():
		if reject.has(String(act)):
			continue
		roll -= int(bin[act])
		if roll < 0:
			return String(act)
	return ""

func wipe() -> void:
	bins.clear()
	samples = 0
	dirty = 0
	var path := _path(character_id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func save() -> void:
	if character_id == "" or dirty <= 0:
		return
	DirAccess.open("user://").make_dir("style")
	var f := FileAccess.open(_path(character_id), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"v": 1, "id": character_id, "samples": samples, "bins": bins}))
	dirty = 0

func _load() -> void:
	bins.clear()
	samples = 0
	dirty = 0
	var path := _path(character_id)
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		return
	var raw = (data as Dictionary).get("bins", {})
	if not (raw is Dictionary):
		return
	for key in (raw as Dictionary).keys():
		var src = (raw as Dictionary)[key]
		if not (src is Dictionary):
			continue
		var bin := {}
		for act in (src as Dictionary).keys():
			bin[String(act)] = int((src as Dictionary)[act])
		bins[String(key)] = bin
	samples = 0
	for key in bins.keys():
		for act in (bins[key] as Dictionary).keys():
			samples += int((bins[key] as Dictionary)[act])

func _merged(key: String) -> Dictionary:
	var parts := key.split("|")
	if parts.size() != 3:
		return bins.get(key, {})
	var exact := _sum(parts[0], parts[1], parts[2])
	if _total(exact) >= MIN_BIN:
		return exact
	var same_self := _sum(parts[0], parts[1], "*")
	if _total(same_self) >= MIN_BIN:
		return same_self
	return _sum("*", parts[1], "*")

func _sum(range_s: String, self_s: String, opp_s: String) -> Dictionary:
	var out := {}
	for key in bins.keys():
		var p := String(key).split("|")
		if p.size() != 3:
			continue
		if range_s != "*" and p[0] != range_s:
			continue
		if self_s != "*" and p[1] != self_s:
			continue
		if opp_s != "*" and p[2] != opp_s:
			continue
		var bin: Dictionary = bins[key]
		for act in bin.keys():
			out[act] = int(out.get(act, 0)) + int(bin[act])
	return out

func _total(bin: Dictionary) -> int:
	var n := 0
	for act in bin.keys():
		n += int(bin[act])
	return n

func _path(id: String) -> String:
	return DIR + "/" + _safe(id) + ".json"

static func _safe(id: String) -> String:
	var out := ""
	for i in id.length():
		var c := id.substr(i, 1)
		var code := c.unicode_at(0)
		var ok := (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or c == "_" or c == "-"
		out += c if ok else "_"
	return out
