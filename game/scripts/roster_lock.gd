class_name RosterLock
extends RefCounted
## Roster members outside OPEN are sealed: a right-facing silhouette, no name, not playable.
## Type UNLOCK on the title. Session lasts until the game closes. Kept is user:// until changed here.

const OPEN := [
	"byte_brawler",
	"iron_bastion",
	"sauce_boss",
	"nocturne",
	"silent_verse",
	"commodious_spells",
	"memo_the_stick",
]
const PATH := "user://roster_unlock.cfg"

static var session := {}
static var kept := {}
static var hidden := {}
static var _loaded := false


static func load_disk() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for raw_kept in cfg.get_value("kept", "ids", []):
		var kept_id := String(raw_kept).strip_edges()
		if kept_id != "":
			kept[kept_id] = true
	for raw_hidden in cfg.get_value("hidden", "ids", []):
		var hidden_id := String(raw_hidden).strip_edges()
		if hidden_id != "":
			hidden[hidden_id] = true


static func is_hidden(fid: String) -> bool:
	load_disk()
	return hidden.has(fid)


static func is_open(fid: String) -> bool:
	load_disk()
	if hidden.has(fid):
		return false
	return fid in OPEN or session.has(fid) or kept.has(fid)


static func open_roster() -> Array:
	load_disk()
	var out: Array = []
	for raw in FighterDef.roster_ids():
		var fid := String(raw)
		if is_open(fid):
			out.append(fid)
	return out


static func menu_list() -> Array:
	load_disk()
	var out: Array = []
	for raw in FighterDef.playable_ids(true):
		var fid := String(raw)
		if fid != "" and not out.has(fid):
			out.append(fid)
	return out


static func status_of(fid: String) -> String:
	load_disk()
	if hidden.has(fid):
		return "hidden"
	if kept.has(fid):
		return "kept"
	if session.has(fid):
		return "session"
	if fid in OPEN:
		return "open"
	return "sealed"


static func status_label(fid: String) -> String:
	match status_of(fid):
		"hidden":
			return "HIDDEN"
		"kept":
			return "KEPT"
		"session":
			return "THIS SESSION"
		"open":
			return "SHOWN"
		_:
			return "SEALED"


static func toggle_hidden(fid: String) -> String:
	load_disk()
	if hidden.has(fid):
		hidden.erase(fid)
	else:
		hidden[fid] = true
	_save()
	return status_of(fid)


static func cycle(fid: String) -> String:
	load_disk()
	if hidden.has(fid):
		hidden.erase(fid)
		_save()
		return status_of(fid)
	if fid in OPEN and not session.has(fid) and not kept.has(fid):
		hidden[fid] = true
		_save()
		return "hidden"
	match status_of(fid):
		"sealed":
			session[fid] = true
		"session":
			session.erase(fid)
			kept[fid] = true
			_save()
		"kept":
			hidden[fid] = true
			_save()
		_:
			hidden[fid] = true
			_save()
	return status_of(fid)


static func _save() -> void:
	var cfg := ConfigFile.new()
	var kept_ids: Array = []
	for fid in kept.keys():
		kept_ids.append(String(fid))
	kept_ids.sort()
	var hidden_ids: Array = []
	for fid in hidden.keys():
		hidden_ids.append(String(fid))
	hidden_ids.sort()
	cfg.set_value("kept", "ids", kept_ids)
	cfg.set_value("hidden", "ids", hidden_ids)
	cfg.save(PATH)


static func label_of(fid: String) -> String:
	var d := FighterDef.load_by_id(fid)
	var name := ""
	if d != null:
		name = String(d.display).strip_edges()
	if name == "":
		name = fid
	return name
