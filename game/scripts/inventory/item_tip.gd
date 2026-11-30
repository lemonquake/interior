class_name InteriorItemTip
extends PanelContainer
## 0.78: the card that follows the pointer over an item (and the inventory's details panel uses the same lines):
## its name in its rarity's colour, what it is, its armour or what it does to a weapon, its rolled stats, and against
## what is worn in the same slot the difference, better in green, worse in red.

const GREEN := Color(.45, .92, .52)
const RED := Color(.93, .38, .3)

var _box: VBoxContainer

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := SleepType.panel(16, 12, 2)
	s.bg_color = Color(.025, .022, .024, .97)
	s.shadow_size = 18
	add_theme_stylebox_override("panel", s)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	custom_minimum_size = Vector2(290, 0)

## `worn`: what is worn in its slot (for gear), or {} for none. `hint`: one small line at the bottom.
func show_item(item: Dictionary, worn := {}, hint := "") -> void:
	clear()
	fill(_box, item, worn, hint)
	var s := get_theme_stylebox("panel") as StyleBoxFlat
	if s != null: s.border_color = Color(InteriorItems.rarity_color(item), .9)
	shrink()

## Emptied at once (not at the end of the frame), so the card is measured by what it holds now.
func clear() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()

func shrink() -> void:
	size = Vector2.ZERO
	reset_size()

## `compact` (0.79, the inventory's docked details panel): smaller type and the comparison in two columns, so a
## piece with every line still fits its panel.
static func fill(box: VBoxContainer, item: Dictionary, worn := {}, hint := "", compact := false) -> void:
	if item.is_empty(): return
	var tint := InteriorItems.rarity_color(item)
	var name_label := SleepType.label(InteriorItems.name_of(item), SleepType.serif(), 22 if compact else 26, tint)
	box.add_child(name_label)
	var gear := InteriorItems.is_gear(item)
	var what := ""
	if gear:
		what = "%s  ·  %s" % [InteriorItems.RARITY_NAMES[int(item.get("r", 0))], InteriorItems.SLOT_NAMES[InteriorItems.slot_of(item)]]
	else:
		what = "Attachment  ·  %s" % InteriorItems.MOUNT_NAMES[InteriorItems.slot_of(item)]
	box.add_child(SleepType.kicker(what, 12, Color(SleepType.BONE, .55), 2))
	box.add_child(_rule())
	if gear:
		var m: Dictionary = item.get("m", {})
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		row.add_child(SleepType.label("%d" % int(m.get("armor", 0)), SleepType.mono(), 27 if compact else 34, SleepType.BONE))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -2)
		col.add_child(SleepType.kicker("Armor", 12, Color(SleepType.BONE, .6), 2))
		var worn_armor := int((worn.get("m", {}) as Dictionary).get("armor", 0)) if not worn.is_empty() else -1
		if worn_armor >= 0 and worn_armor != int(m.get("armor", 0)):
			var d := int(m.get("armor", 0)) - worn_armor
			col.add_child(SleepType.label("%+d" % d, SleepType.mono(), 14, GREEN if d > 0 else RED))
		row.add_child(col)
		box.add_child(row)
		for k: String in ["move", "reload", "recoil", "handling"]:
			if not m.has(k): continue
			var v := int(m[k])
			box.add_child(SleepType.label("%+d%%  %s" % [v, InteriorItems.STAT_NAMES[k]], SleepType.text(500), 14 if compact else 15, GREEN if v > 0 else RED))
		var extra := int(m.get("armor", 0)) - int(InteriorItems.GEAR[str(item.id)].armor)
		if extra > 0 and int(item.get("r", 0)) > 0:
			box.add_child(SleepType.label("+%d  Armor (rarity)" % extra, SleepType.text(500), 12 if compact else 13, Color(SleepType.BONE, .5)))
		if not worn.is_empty():
			box.add_child(_rule())
			box.add_child(SleepType.kicker("Against worn: %s" % InteriorItems.name_of(worn), 11, Color(SleepType.BONE, .45), 1))
			var wm: Dictionary = worn.get("m", {})
			var any := false
			var grid := GridContainer.new()
			grid.columns = 2 if compact else 1
			grid.add_theme_constant_override("h_separation", 28)
			grid.add_theme_constant_override("v_separation", 0)
			grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for k: String in ["armor", "move", "reload", "recoil", "handling"]:
				var d := int(m.get(k, 0)) - int(wm.get(k, 0))
				if d == 0: continue
				any = true
				var unit := "" if k == "armor" else "%"
				grid.add_child(SleepType.label("%+d%s  %s" % [d, unit, InteriorItems.STAT_NAMES[k]], SleepType.mono(), 13 if compact else 14, GREEN if d > 0 else RED))
			if any: box.add_child(grid)
			else: box.add_child(SleepType.label("The same", SleepType.text(500), 13, Color(SleepType.BONE, .5)))
	else:
		for line: Array in effects(str(item.id)):
			box.add_child(SleepType.label(str(line[0]), SleepType.text(560), 15, GREEN if bool(line[1]) else RED))
		var spec: Dictionary = InteriorItems.ATTACHMENTS[str(item.id)]
		var classes: Array = []
		for c in spec.classes: classes.append({"pistol": "Pistols", "rifle": "Rifles", "shotgun": "Shotguns", "sniper": "Sniper rifles"}[c])
		box.add_child(SleepType.label("Fits: " + ", ".join(classes), SleepType.text(500), 13, Color(SleepType.BONE, .55)))
	if hint != "":
		box.add_child(_rule())
		box.add_child(SleepType.kicker(hint, 11, Color(SleepType.SODIUM, .75), 2))

## What an attachment does, in words a player reads: [line, better?].
static func effects(att_id: String) -> Array:
	var spec: Dictionary = InteriorItems.ATTACHMENTS.get(att_id, {})
	var out: Array = []
	var names := {"climb_y": ["Vertical recoil", false], "climb_x": ["Horizontal recoil", false], "flip": ["Muzzle flip", false],
		"punch": ["Kick", false], "kick": ["Kick", false], "volume": ["Noise", false], "flash": ["Muzzle flash", false],
		"flash_range": ["Flash glare", false], "damage": ["Damage", true], "velocity": ["Muzzle velocity", true],
		"pattern": ["Shot pattern", false], "knock": ["Stopping power", true], "spread_bloom": ["Spread per shot", false],
		"spread_ads": ["Spread on the sights", false], "ads_pace": ["Aim speed", true], "mag": ["Magazine", true], "reload": ["Reload time", false]}
	for k: String in (spec.get("mul", {}) as Dictionary):
		if not names.has(k): continue
		var f := float(spec.mul[k])
		var pct := roundi((f - 1.0) * 100.0)
		var up_good: bool = names[k][1]
		var good := (pct > 0) == up_good
		out.append(["%+d%%  %s" % [pct, names[k][0]], good])
	for k: String in (spec.get("add", {}) as Dictionary):
		if k == "ads_fov":
			out.append(["+%d°  Zoom" % roundi(-float(spec.add[k])), true])
	return out

static func _rule() -> Control:
	var r := ColorRect.new()
	r.color = Color(SleepType.BONE, .1)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
