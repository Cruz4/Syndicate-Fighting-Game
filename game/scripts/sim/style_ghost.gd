class_name StyleGhost
extends RefCounted
## Your playbook.  Records what a human did at a distance, in a state, and what they
## pressed next.  Ghost / TRAINED roll from that table so the dummy plays like you,
## not like a generic CPU.  Saved at user://style/_you.json (and per-character copies).

const DIR := "user://style"
const PLAYER := "_you"
const MIN_BIN := 6
const DECAY_AT := 240

static var _open := {}

var character_id := ""
var bins := {}
var links := {}
var waits := {}
var samples := 0
var dirty := 0
var last_act := ""
var last_tick := -1
var chain := ""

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

static func for_player() -> StyleGhost:
	return for_id(PLAYER)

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

## How far, in 70px slices.  d0 is bodies touching, d3 is poke range, d6+ is fullscreen.
static func range_tag(me: Fighter, opp: Fighter) -> String:
	var dist := absf(opp.px() - me.px())
	return "d%d" % clampi(int(dist / 70.0), 0, 10)

static func situation(me: Fighter, opp: Fighter, self_state: int) -> String:
	return "%s|%s|%s" % [range_tag(me, opp), self_tag(self_state), self_tag(opp.state)]

static func gap_tag(frames: int) -> String:
	if frames < 3:
		return "0"
	if frames < 8:
		return "4"
	if frames < 16:
		return "10"
	return "20"

static func gap_frames(tag: String) -> int:
	match tag:
		"0":
			return 0
		"4":
			return 4
		"10":
			return 8
		_:
			return 16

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

static func is_commit(act: String) -> bool:
	return act.begins_with("n:") or act.begins_with("s:") or act.begins_with("h:") \
		or act in ["throw", "parry", "style", "surge", "dash", "backdash", "jump", "jumpf", "jumpb", "airdash", "airback"]

## Record the action that began this frame.  prev_state is the state before the step.
static func observe(me: Fighter, opp: Fighter, prev_state: int) -> void:
	if me.state_tick != 0 or prev_state == me.state:
		return
	if is_charge_heavy(me):
		return
	var act := action_of(me)
	if act == "":
		return
	var key := situation(me, opp, prev_state if prev_state >= 0 else me.state)
	var tick: int = 0
	if me.sim != null:
		tick = int(me.sim.tick)
	record(me, key, act, weight_of(act), tick)

static func record(me: Fighter, key: String, act: String, w: int, tick: int = -1) -> void:
	if me == null or key == "" or act == "":
		return
	var t: int = tick
	if t < 0:
		t = int(me.sim.tick) if me.sim != null else 0
	_file(for_fighter(me), key, act, w, t)
	var fid := me.form_base_id if me.form_base_id != "" else (me.def.id if me.def != null else "")
	if not _safe(fid).ends_with("_test") and not _safe(fid).begins_with("test_"):
		_file(for_player(), key, act, w, t)

static func _file(who: StyleGhost, key: String, act: String, w: int, tick: int) -> void:
	if who == null:
		return
	who.note(key, act, w)
	who.remember(act, tick, key)

func ready() -> bool:
	return samples >= MIN_BIN

func note(key: String, act: String, w: int = 1) -> void:
	if key == "" or act == "" or w <= 0:
		return
	if not bins.has(key):
		bins[key] = {}
	var bin: Dictionary = bins[key]
	bin[act] = int(bin.get(act, 0)) + w
	samples += w
	dirty += w
	_decay_bin(bin)
	if dirty >= 16:
		save()

func remember(act: String, tick: int, key: String) -> void:
	if act == "":
		return
	if last_act != "" and last_act != act and last_tick >= 0:
		var gap := tick - last_tick
		if gap >= 0 and gap < 96:
			note_link(last_act, key, act, weight_of(act))
			note_wait(last_act, gap)
			chain = "%s→%s" % [_short(last_act), _short(act)]
		else:
			chain = _short(act)
	else:
		chain = _short(act)
	last_act = act
	last_tick = tick

func note_link(prev: String, key: String, act: String, w: int = 1) -> void:
	if prev == "" or act == "" or w <= 0:
		return
	var parts := key.split("|")
	var lk := "%s|%s|%s" % [prev, parts[0] if parts.size() > 0 else "*", parts[1] if parts.size() > 1 else "*"]
	if not links.has(lk):
		links[lk] = {}
	var bin: Dictionary = links[lk]
	bin[act] = int(bin.get(act, 0)) + w
	dirty += 1
	_decay_bin(bin)

func note_wait(prev: String, frames: int) -> void:
	if prev == "" or frames < 0:
		return
	if not waits.has(prev):
		waits[prev] = {}
	var row: Dictionary = waits[prev]
	var tag := gap_tag(frames)
	row[tag] = int(row.get(tag, 0)) + 1
	dirty += 1

## Empty string when this situation (and its coarser fallbacks) is still thin.
func pick(key: String, rng: RandomNumberGenerator, reject: Array = []) -> String:
	var bin := _merged(key)
	return _roll(bin, rng, reject, reject.is_empty())

func pick_follow(prev: String, key: String, rng: RandomNumberGenerator, reject: Array = []) -> String:
	if prev != "":
		var parts := key.split("|")
		var range_s := parts[0] if parts.size() > 0 else "*"
		var self_s := parts[1] if parts.size() > 1 else "*"
		for pair in [[prev, range_s, self_s], [prev, "*", self_s], [prev, "*", "*"]]:
			var bin := _link_sum(String(pair[0]), String(pair[1]), String(pair[2]))
			if _total(bin) >= 3:
				var got := _roll(bin, rng, reject, false)
				if got != "":
					return got
	return pick(key, rng, reject)

func pick_wait(prev: String, rng: RandomNumberGenerator) -> int:
	var row: Dictionary = waits.get(prev, {})
	if row.is_empty():
		return 0
	var tag := _roll(row, rng, [], false)
	return gap_frames(tag) if tag != "" else 0

func wipe() -> void:
	bins.clear()
	links.clear()
	waits.clear()
	samples = 0
	dirty = 0
	last_act = ""
	last_tick = -1
	chain = ""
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
	f.store_string(JSON.stringify({
		"v": 2,
		"id": character_id,
		"samples": samples,
		"bins": bins,
		"links": links,
		"waits": waits,
	}))
	dirty = 0

func _load() -> void:
	bins.clear()
	links.clear()
	waits.clear()
	samples = 0
	dirty = 0
	last_act = ""
	last_tick = -1
	chain = ""
	var path := _path(character_id)
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		return
	bins = _copy_counts((data as Dictionary).get("bins", {}))
	links = _copy_counts((data as Dictionary).get("links", {}))
	waits = _copy_counts((data as Dictionary).get("waits", {}))
	samples = 0
	for key in bins.keys():
		for act in (bins[key] as Dictionary).keys():
			samples += int((bins[key] as Dictionary)[act])

func _copy_counts(raw) -> Dictionary:
	var out := {}
	if not (raw is Dictionary):
		return out
	for key in (raw as Dictionary).keys():
		var src = (raw as Dictionary)[key]
		if not (src is Dictionary):
			continue
		var bin := {}
		for act in (src as Dictionary).keys():
			bin[String(act)] = int((src as Dictionary)[act])
		out[String(key)] = bin
	return out

func _merged(key: String) -> Dictionary:
	var parts := key.split("|")
	if parts.size() != 3:
		return bins.get(key, {})
	var exact := _sum(parts[0], parts[1], parts[2])
	if _total(exact) >= MIN_BIN:
		return exact
	var near := _sum_ranges(_range_neighbors(parts[0]), parts[1], parts[2])
	if _total(near) >= MIN_BIN:
		return near
	var same_self := _sum_ranges(_range_neighbors(parts[0]), parts[1], "*")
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

func _sum_ranges(ranges: Array, self_s: String, opp_s: String) -> Dictionary:
	var out := {}
	for r in ranges:
		var piece := _sum(String(r), self_s, opp_s)
		for act in piece.keys():
			out[act] = int(out.get(act, 0)) + int(piece[act])
	return out

func _link_sum(prev: String, range_s: String, self_s: String) -> Dictionary:
	var out := {}
	for key in links.keys():
		var p := String(key).split("|")
		if p.size() != 3:
			continue
		if p[0] != prev:
			continue
		if range_s != "*" and p[1] != range_s and not _range_neighbors(range_s).has(p[1]):
			continue
		if self_s != "*" and p[2] != self_s:
			continue
		var bin: Dictionary = links[key]
		for act in bin.keys():
			out[act] = int(out.get(act, 0)) + int(bin[act])
	return out

func _range_neighbors(r: String) -> Array:
	if r.begins_with("d") and r.length() >= 2:
		var n := int(r.substr(1))
		var out: Array = ["d%d" % n]
		if n > 0:
			out.append("d%d" % (n - 1))
		if n < 10:
			out.append("d%d" % (n + 1))
		return out
	match r:
		"throw", "close":
			return [r, "d0", "d1", "d2", "d3"]
		"mid":
			return [r, "d3", "d4", "d5"]
		"far":
			return [r, "d6", "d7", "d8", "d9"]
		_:
			return [r]

func _roll(bin: Dictionary, rng: RandomNumberGenerator, reject: Array, need_min: bool) -> String:
	var total := 0
	for act in bin.keys():
		if reject.has(String(act)):
			continue
		total += int(bin[act])
	if total <= 0:
		return ""
	if need_min and reject.is_empty() and total < MIN_BIN:
		return ""
	var roll := rng.randi() % total
	for act in bin.keys():
		if reject.has(String(act)):
			continue
		roll -= int(bin[act])
		if roll < 0:
			return String(act)
	return ""

func _total(bin: Dictionary) -> int:
	var n := 0
	for act in bin.keys():
		n += int(bin[act])
	return n

func _decay_bin(bin: Dictionary) -> void:
	var total := 0
	for k in bin.keys():
		total += int(bin[k])
	if total <= DECAY_AT:
		return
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

func _path(id: String) -> String:
	return DIR + "/" + _safe(id) + ".json"

static func _short(act: String) -> String:
	if act.begins_with("n:") or act.begins_with("h:") or act.begins_with("s:"):
		return act.substr(2)
	return act

static func _safe(id: String) -> String:
	var out := ""
	for i in id.length():
		var c := id.substr(i, 1)
		var code := c.unicode_at(0)
		var ok := (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or c == "_" or c == "-"
		out += c if ok else "_"
	return out
