extends RefCounted
## Full kit + combo book for one fighter. Shared by the title Move List and the in-fight overlay.

const STAND := ["5L", "5L2", "5L3", "5M", "5K", "5H"]
const CROUCH := ["2L", "2Mf", "2K", "2H", "2M"]
const AIR := ["jL", "jM", "jH", "jK"]
const NAMES := {
	"5L": "Light jab", "5L2": "Light cross", "5L3": "Light hook",
	"5M": "Medium", "5K": "Kick", "5H": "Heavy",
	"2L": "Crouch light", "2Mf": "Crouch medium", "2K": "Sweep", "2H": "Crouch heavy", "2M": "Uppercut",
	"jL": "Jump light", "jM": "Jump medium", "jH": "Jump heavy", "jK": "Jump kick",
}
const BIND_COL := Color(0.52, 0.82, 1.0, 0.95)

static func slot_notation(slot: String) -> String:
	return slot

static func slot_bind(slot: String, player: int) -> String:
	if slot == "2M" or slot == "2Mf":
		return BindLabels.command(slot, player)
	return BindLabels.slot_tag(slot, player)

static func slot_name(slot: String, m: Dictionary) -> String:
	var raw := String(m.get("name", "")).strip_edges()
	if raw != "" and raw != slot and not NAMES.has(raw):
		return raw
	return String(NAMES.get(slot, raw if raw != "" else slot))

static func locomotion_rows(player: int) -> Array:
	var rows: Array = []
	var pad := BindLabels.use_pad(player)
	_sec(rows, "STANCE / LOCOMOTION")
	rows.append(_row("6", "Walk forward", Color(1, 1, 1, 0.9), BindLabels.action_label(player, "right")))
	rows.append(_row("4", "Walk back", Color(1, 1, 1, 0.9), BindLabels.action_label(player, "left")))
	rows.append(_row("2", "Crouch", Color(1, 1, 1, 0.9), BindLabels.action_label(player, "down")))
	rows.append(_row("8", "Jump", Color(1, 1, 1, 0.9), BindLabels.action_label(player, "up")))
	rows.append(_row("4", "Stand block", Color(1, 1, 1, 0.9), BindLabels.dir_label(player, "4", pad)))
	rows.append(_row("1", "Crouch block", Color(1, 1, 1, 0.9), BindLabels.dir_label(player, "1", pad)))
	rows.append(_row("66", "Dash", Color(1, 1, 1, 0.9), BindLabels.action_label(player, "dash")))
	rows.append(_row("44", "Backdash", Color(1, 1, 1, 0.9), BindLabels.action_label(player, "backdash")))
	rows.append(_row("hold", "Charge", Color(1, 1, 1, 0.9), BindLabels.action_label(player, "charge")))
	return rows

static func kit_rows(d: FighterDef, player: int) -> Array:
	var rows: Array = locomotion_rows(player)
	if d == null:
		return rows
	_sec(rows, "STANDING ATTACKS")
	for slot in STAND:
		_norm(rows, d, player, slot)
	_sec(rows, "CROUCH")
	for slot in CROUCH:
		_norm(rows, d, player, slot)
	_sec(rows, "JUMP")
	for slot in AIR:
		_norm(rows, d, player, slot)
	return rows

static func extra_rows(d: FighterDef, player: int) -> Array:
	var rows: Array = []
	if d == null:
		return rows
	_sec(rows, "SYSTEM")
	var pad := BindLabels.use_pad(player)
	var pary := BindLabels.action_label(player, "parry")
	if d.throw_move != null:
		var tk := BindLabels.pair("l", "k", player)
		rows.append(_row("L+K", String(d.throw_move.get("name", "Throw")), Color(1, 1, 1, 0.9), tk))
		rows.append(_row("j.L+K", "Air throw", Color(1, 1, 1, 0.9), "j." + tk))
		rows.append(_row("L+K", "Throw break", Color(0.85, 0.95, 1.0), tk))
	rows.append(_row("L+H", "Crash grab", Color(1, 1, 1, 0.9), BindLabels.pair("l", "h", player)))
	rows.append(_row("L+M", "Exchange", Color(1, 1, 1, 0.9), BindLabels.pair("l", "m", player)))
	if d.parry_move != null:
		rows.append(_row("Parry", "Parry", Color(1, 1, 1, 0.9), pary + "  ↙↙"))
	if d.air_parry_move != null:
		rows.append(_row("j.Parry", "Air parry", Color(1, 1, 1, 0.9), "j." + pary))
	rows.append(_row("66", "Chase", Color(1, 1, 1, 0.9), BindLabels.action_label(player, "dash")))
	rows.append(_row("Parry", "Surge", Color(0.85, 0.95, 1.0), pary))
	rows.append(_row("any", "Throw recover", Color(0.85, 0.95, 1.0), "any face"))
	rows.append(_row("4+H", "Reflect", Color(1, 1, 1, 0.85),
		BindLabels.dir_label(player, "4", pad) + "+" + BindLabels.action_label(player, "h")))
	if d.style_move != null:
		rows.append(_row("Y", String(d.style_move.get("name", "Style")), UiKit.GOLD_HI, BindLabels.action_label(player, "style")))
	if d.blink_move != null:
		rows.append(_row("4M", "Blink", Color(1, 1, 1, 0.9), BindLabels.command("4M", player)))
	_sec(rows, "SPECIALS")
	var order := {"regular": 0, "super": 1, "finisher": 2, "screen": 3}
	var list := d.specials.duplicate()
	list.sort_custom(func(a, b): return int(order.get(String(a.get("tier", "")), 9)) < int(order.get(String(b.get("tier", "")), 9)))
	var last_tier := ""
	for m2 in list:
		if String(m2.get("kind", "")) == "revert":
			continue
		var cmd := String(m2.get("command", ""))
		if cmd == "":
			continue
		var tier := String(m2.get("tier", "regular"))
		if tier != last_tier and tier != "regular":
			_sec(rows, "SUPER" if tier == "super" else ("SCREEN" if tier == "screen" else "FINISHER"))
			last_tier = tier
		var col := Color(1, 1, 1) if tier == "regular" else (Color(0.55, 0.88, 1.0) if tier == "super" else Color(1.0, 0.62, 0.92))
		var chip := cmd
		if bool(m2.get("air_only", false)):
			chip = "j." + chip
		var bind := BindLabels.command(cmd, player)
		if bool(m2.get("air_only", false)):
			bind = "j." + bind
		rows.append(_row(chip, String(m2.get("name", "")), col, bind))
	return rows

static func move_rows(d: FighterDef, player: int) -> Array:
	return kit_rows(d, player) + extra_rows(d, player)

static func combo_rows(d: FighterDef, player: int) -> Array:
	var rows: Array = []
	if d == null:
		return rows
	var routes: Array = BindLabels.routes_for(d.id)
	if routes.is_empty() and d.id == "ill_mask_fire":
		routes = BindLabels.routes_for("ill_mask")
	_sec(rows, "COMBOS")
	if routes.is_empty():
		rows.append(_row("—", "No routes listed for this fighter", Color(1, 1, 1, 0.45)))
		return rows
	for r in routes:
		var nm := String(r.get("name", "Combo"))
		var route := BindLabels.notation(String(r.get("route", "")), player)
		rows.append({"kind": "combo", "cmd": nm, "name": route, "col": Color(1.0, 0.92, 0.7)})
	return rows

static func paint(c: CanvasItem, box: Rect2, d: FighterDef, player: int, scroll: int, title: String, footer: String = "") -> int:
	var F := UiKit.display()
	var B := UiKit.body()
	UiKit.glass(c, UiKit.cut_plate(box, 16.0), Color(0.03, 0.04, 0.08), 0.96, UiKit.GOLD, 2.0)
	var head_h := 92.0
	var foot_h := 88.0 if footer != "" else 18.0
	var p1x := box.end.x - 118.0
	var p2x := box.end.x - 48.0
	var shown := title
	var title_max := p1x - box.position.x - 56.0
	while shown.length() > 4 and F.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x > title_max:
		shown = shown.substr(0, shown.length() - 2)
	if shown != title:
		shown = shown.strip_edges() + "…"
	UiKit.text(c, F, Vector2(box.position.x + 28, box.position.y + 42), shown, 28, Color(1, 1, 1), 0, 4)
	UiKit.text(c, F, Vector2(p1x, box.position.y + 40), "P1", 20, UiKit.P1 if player == 0 else Color(1, 1, 1, 0.32), 1, 3)
	UiKit.text(c, F, Vector2(p2x, box.position.y + 40), "P2", 20, UiKit.P2 if player == 1 else Color(1, 1, 1, 0.32), 1, 3)
	var sub := BindLabels.move_list_subtitle(player)
	var sub_max := box.size.x - 56.0
	while sub.length() > 8 and F.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > sub_max:
		sub = sub.substr(0, sub.length() - 2).strip_edges() + "…"
	UiKit.text(c, B, Vector2(box.position.x + 28, box.position.y + 68), sub, 14, Color(1, 1, 1, 0.52), 0, 2)
	UiKit.hline_glow(c, box.position.x + 24, box.end.x - 24, box.position.y + 82, UiKit.GOLD, 1.6)
	var y0 := box.position.y + head_h
	var y1 := box.end.y - foot_h
	var gutter := 18.0
	var inner := box.size.x - 48.0
	var col_w := (inner - gutter * 2.0) / 3.0
	var x_kit := box.position.x + 24.0
	var x_sys := x_kit + col_w + gutter
	var x_cmb := x_sys + col_w + gutter
	var left := kit_rows(d, player)
	var mid := extra_rows(d, player)
	var right := combo_rows(d, player)
	var vis := _count_fit(left, F, B, col_w, y1 - y0)
	vis = mini(vis, _count_fit(mid, F, B, col_w, y1 - y0))
	vis = mini(vis, _count_fit(right, F, B, col_w, y1 - y0))
	var max_scroll := maxi(0, maxi(left.size(), maxi(mid.size(), right.size())) - maxi(vis, 8))
	scroll = clampi(scroll, 0, max_scroll)
	_paint_col(c, F, B, left, scroll, x_kit, x_kit + col_w, y0, y1)
	_paint_col(c, F, B, mid, scroll, x_sys, x_sys + col_w, y0, y1)
	_paint_col(c, F, B, right, scroll, x_cmb, x_cmb + col_w, y0, y1)
	if footer != "":
		UiKit.hline_glow(c, box.position.x + 24, box.end.x - 24, box.end.y - 58, UiKit.alpha(UiKit.GOLD, 0.55), 1.2)
		var leg := _controls_blurb(player)
		UiKit.text(c, B, Vector2(box.get_center().x, box.end.y - 38), leg, 14, Color(1, 1, 1, 0.52), 1, 3)
		UiKit.text(c, B, Vector2(box.get_center().x, box.end.y - 16), footer, 16, Color(1, 1, 1, 0.62), 1, 3)
	return max_scroll

static func _controls_blurb(player: int) -> String:
	return "Face: %s L  %s M  %s H  %s K   ·   %s parry   %s style   %s charge   ·   %s grab" % [
		BindLabels.action_label(player, "l"), BindLabels.action_label(player, "m"),
		BindLabels.action_label(player, "h"), BindLabels.action_label(player, "k"),
		BindLabels.action_label(player, "parry"), BindLabels.action_label(player, "style"),
		BindLabels.action_label(player, "charge"), BindLabels.pair("l", "k", player),
	]

static func _paint_col(c: CanvasItem, F: Font, B: Font, rows: Array, scroll: int, x0: float, x1: float, y0: float, y1: float) -> void:
	var col_w := x1 - x0
	var y := y0
	var i := 0
	while i < rows.size() and y < y1:
		if i < scroll:
			i += 1
			continue
		var r: Dictionary = rows[i]
		var h := _row_h(r, F, B, col_w)
		if y + h > y1 + 0.5:
			break
		var kind := String(r.get("kind", "row"))
		if kind == "head":
			UiKit.text(c, F, Vector2(x0 + 4, y + 22), String(r["name"]), 15, UiKit.GOLD_HI, 0, 3)
			UiKit.hline_glow(c, x0 + 4, x1 - 4, y + 28, UiKit.alpha(UiKit.GOLD, 0.55), 1.1)
			y += h
		elif kind == "combo":
			var used := UiKit.text_block(c, F, Vector2(x0 + 4, y + 16), String(r["cmd"]), 16, UiKit.GOLD_HI, col_w - 10, 3, 20.0)
			used += UiKit.text_block(c, B, Vector2(x0 + 4, y + 16 + used), String(r["name"]), 15, Color(1, 1, 1, 0.9), col_w - 10, 3, 19.0)
			y += maxf(h, used + 12.0)
		else:
			var cmd := String(r["cmd"])
			var chip_w := _chip_w(F, cmd, col_w)
			var chip := Rect2(x0 + 2, y + 4, chip_w, 26)
			UiKit.glass(c, UiKit.cut_plate(chip, 6.0), Color(0.07, 0.08, 0.14), 0.92, UiKit.alpha(UiKit.GOLD, 0.5), 1.1)
			var cmd_sz := 13 if cmd.length() > 18 else (14 if cmd.length() > 12 else 15)
			UiKit.text(c, F, chip.get_center() + Vector2(0, 6), cmd, cmd_sz, UiKit.GOLD_HI, 1, 3)
			var nx := x0 + chip_w + 12
			var bind := String(r.get("bind", ""))
			var name_w := x1 - nx
			if bind != "":
				name_w -= B.get_string_size(bind, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 12.0
			name_w = maxf(36.0, name_w)
			UiKit.text_block(c, B, Vector2(nx, y + 22), String(r["name"]), 16, r["col"], name_w, 2, 19.0)
			if bind != "":
				UiKit.text(c, B, Vector2(x1 - 2, y + 22), bind, 16, BIND_COL, 2, 3)
			y += h
		i += 1

static func _count_fit(rows: Array, F: Font, B: Font, col_w: float, height: float) -> int:
	var y := 0.0
	var n := 0
	for r in rows:
		var h := _row_h(r, F, B, col_w)
		if y + h > height:
			break
		y += h
		n += 1
	return n

static func _row_h(r: Dictionary, F: Font, B: Font, col_w: float) -> float:
	var kind := String(r.get("kind", "row"))
	if kind == "head":
		return 36.0
	if kind == "combo":
		var nh := float(UiKit.wrap_words(F, String(r["cmd"]), 16, col_w - 10).size()) * 20.0
		var rh := float(UiKit.wrap_words(B, String(r["name"]), 15, col_w - 10).size()) * 19.0
		return nh + rh + 14.0
	var chip_w := _chip_w(F, String(r["cmd"]), col_w)
	var bind := String(r.get("bind", ""))
	var name_w := maxf(40.0, col_w - chip_w - 14.0)
	if bind != "":
		name_w -= B.get_string_size(bind, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 12.0
	name_w = maxf(36.0, name_w)
	var lines := UiKit.wrap_words(B, String(r["name"]), 16, name_w)
	return maxf(34.0, 10.0 + float(lines.size()) * 19.0)

static func _chip_w(F: Font, cmd: String, col_w: float) -> float:
	var sz := 13 if cmd.length() > 18 else (14 if cmd.length() > 12 else 15)
	var tw := F.get_string_size(cmd, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	return clampf(tw + 22.0, 56.0, minf(col_w * 0.46, 220.0))

static func _sec(rows: Array, title: String) -> void:
	rows.append({"kind": "head", "cmd": "", "name": title, "col": UiKit.STEEL})

static func _row(cmd: String, nm: String, col: Color, bind: String = "") -> Dictionary:
	return {"kind": "row", "cmd": cmd, "name": nm, "bind": bind, "col": col}

static func _norm(rows: Array, d: FighterDef, player: int, slot: String) -> void:
	if not d.normals.has(slot):
		return
	rows.append(_row(slot_notation(slot), slot_name(slot, d.normals[slot]), Color(1, 1, 1), slot_bind(slot, player)))
