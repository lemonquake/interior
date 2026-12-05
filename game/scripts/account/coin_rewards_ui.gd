extends CanvasLayer
## 0.94: the Coin Rewards screen: a game's rewards line by line (what was done, how many, the experience and coins
## each paid, levels reached and their road items, achievements, contracts, the win, the first win of the day, the
## awards, the party's share), the game's totals, the balance and the level after it. Shown when a game ends (over its
## results), when it is left (over the menu it comes back to) and when the next one starts (the game before it, at
## the left side, going by itself after a while so play isn't held up). Rewards' child: it lives through scene reloads.

const K := preload("res://scripts/account/ui_kit.gd")
const MODE_NAMES := {"mission": "Story Missions", "survive": "Survive the Night", "pvp": "Survive the Night PvP"}
const RESULT_NAMES := {"win": "Won", "loss": "Lost", "draw": "Draw", "done": "Finished", "quit": "Left"}
## What each line is called (only lines that paid something are listed).
const EVENT_NAMES := {"kill": "Infected killed", "headshot": "Headshots", "special": "Special infected", "boss": "Bosses",
	"pk": "Players killed", "pk_head": "PvP headshots", "revive": "Revives", "heal": "Heals", "built": "Pieces built",
	"night": "Nights survived", "chapter": "Chapters cleared", "round": "Rounds won"}
const START_STAY := 9.0

var _root: Control
var _shade: ColorRect
var _panel: PanelContainer
var _left := 0.0

func _ready() -> void:
	layer = 96
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = K.theme()
	add_child(_root)
	visible = false
	get_parent().summary_ready.connect(show_summary)

func _process(delta: float) -> void:
	if not visible or _left <= 0.0: return
	_left -= delta
	if _left <= 0.0: close()

func is_open() -> bool: return visible

func close() -> void:
	if not visible: return
	_left = 0.0
	var p := _panel
	if p != null and is_instance_valid(p):
		var tw := p.create_tween()
		tw.tween_property(p, "modulate:a", 0.0, .18)
		await tw.finished
	if p == _panel: visible = false

## `when`: "end" (the game just ended), "left" (it was left; the menu is up), "start" (the game before this one).
func show_summary(s: Dictionary, when: String) -> void:
	if s.is_empty(): return
	for c in _root.get_children():
		_root.remove_child(c)
		c.queue_free()
	var side := when == "start"
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0.0 if side else .55)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE if side else Control.MOUSE_FILTER_STOP
	_root.add_child(_shade)
	_panel = PanelContainer.new()
	var st := K.box(Color(.018, .017, .02, .96), Color(1, 1, 1, .08), 1, 6, 26, 20)
	st.border_width_top = 2
	st.border_color = Color(K.ACCENT, .9)
	st.shadow_color = Color(0, 0, 0, .55)
	st.shadow_size = 26
	_panel.add_theme_stylebox_override("panel", st)
	var w := 420.0 if side else 560.0
	if side:
		# At the left, away from the gun and the corner's coins.
		_panel.anchor_left = 0.0
		_panel.anchor_right = 0.0
		_panel.anchor_top = .5
		_panel.anchor_bottom = .5
		_panel.offset_left = 24
		_panel.offset_right = 24 + w
		_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	else:
		_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size.x = w
	_root.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	col.add_child(K.text("COIN REWARDS", 12, K.ACCENT_HI, 700, true, 3))
	col.add_child(K.serif("Your last game" if side else ("This game" if when == "end" else "The game you left"), 30 if side else 36))
	var sub := str(MODE_NAMES.get(str(s.get("mode", "")), ""))
	var res := str(s.get("result", ""))
	if res != "" and res != "null": sub += "  •  " + str(RESULT_NAMES.get(res, res.capitalize()))
	if sub != "": col.add_child(K.text(sub.to_upper(), 12, K.DIM, 600, true, 2))
	var rule := ColorRect.new()
	rule.color = Color(1, 1, 1, .07)
	rule.custom_minimum_size.y = 1
	col.add_child(rule)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 5)
	var lines: Array = s.get("lines", []) if s.get("lines") is Array else []
	var shown := 0
	for l: Dictionary in lines:
		var row := _line(l)
		if row == null: continue
		list.add_child(row)
		shown += 1
	if shown == 0: list.add_child(K.text("Nothing earned in this game.", 15, K.DIM))
	if s.has("stopped"): list.add_child(K.text("The debug menu was used in this game.", 13, K.FAINT))
	if shown > (7 if side else 11):
		var sc := K.scroll(list)
		sc.custom_minimum_size.y = 230 if side else 330
		col.add_child(sc)
	else:
		col.add_child(list)
	var rule2 := ColorRect.new()
	rule2.color = Color(1, 1, 1, .07)
	rule2.custom_minimum_size.y = 1
	col.add_child(rule2)
	var tot := HBoxContainer.new()
	tot.add_theme_constant_override("separation", 14)
	col.add_child(tot)
	var tl := K.text("TOTAL", 14, K.BONE, 700, true, 2)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tot.add_child(tl)
	tot.add_child(K.text("+%s XP" % K._thousands(int(s.get("xp", 0))), 15, K.DIM, 600, true, 1))
	tot.add_child(K.coins(int(s.get("coins", 0)), 20))
	# The balance and where the level stands now.
	var bal := HBoxContainer.new()
	bal.add_theme_constant_override("separation", 10)
	col.add_child(bal)
	var badge := K.LevelBadge.new()
	badge.custom_minimum_size = Vector2(26, 26)
	badge.level = Account.level()
	badge.colour = K.frame_colour(str(Account.look().get("frame", "rust"))).lightened(.1)
	bal.add_child(badge)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 3)
	bal.add_child(lv)
	lv.add_child(K.text("LEVEL %d  •  %s / %s XP" % [Account.level(), K._thousands(Account.xp()), K._thousands(Account.need())], 12, K.DIM, 600, true, 1))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 5)
	bar.max_value = maxi(1, Account.need())
	bar.value = Account.xp()
	bar.add_theme_stylebox_override("background", K.box(Color(1, 1, 1, .1), Color(0, 0, 0, 0), 0, 2, 0, 0))
	bar.add_theme_stylebox_override("fill", K.box(K.ACCENT_HI, Color(0, 0, 0, 0), 0, 2, 0, 0))
	lv.add_child(bar)
	bal.add_child(K.coins(Account.coins(), 18))
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(foot)
	foot.add_child(K.button("Close" if side else "Continue", "" if side else "Primary", close, Vector2(140 if side else 200, 42), 15))
	visible = true
	_panel.modulate.a = 0.0
	_panel.create_tween().tween_property(_panel, "modulate:a", 1.0, .25)
	_left = START_STAY if side else 0.0

## One line: what it was (with how many), its experience, its coins. Lines that paid nothing aren't shown.
func _line(l: Dictionary) -> Control:
	var coins := int(l.get("coins", 0))
	var xp := int(l.get("xp", 0))
	var kind := str(l.get("kind", ""))
	var ref := str(l.get("ref", ""))
	var count := int(l.get("count", 0))
	var label := ""
	var colour := K.BONE
	match kind:
		"event":
			if not EVENT_NAMES.has(ref) or (coins <= 0 and xp <= 0): return null
			label = "%s  ×%s" % [EVENT_NAMES[ref], K._thousands(count)]
		"level":
			label = "Level %s" % ref
			colour = K.ACCENT_HI
		"item":
			label = "Level reward: %s" % str(Account.item(ref).get("name", ref))
			colour = K.ACCENT_HI
		"achievement":
			label = "Achievement: %s" % str(Rewards.achievement(ref).get("name", ref))
			colour = Color(1.0, .78, .3)
		"contract":
			label = "Contract finished"
			for c: Dictionary in Rewards.contracts():
				if str(c.get("id", "")) == ref: label = "Contract: %s" % str(c.get("text", ""))
			colour = K.GOOD.lightened(.2)
		"win": label = "Win"
		"first_win": label = "First win of the day"
		"time": label = "Time played  %d min" % int(round(count / 60.0))
		"party": label = "Party bonus"
		"accolade": label = Rewards.accolade_name(ref)
		_: return null
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l1 := K.text(label, 15, colour)
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l1.clip_text = true
	l1.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(l1)
	if xp > 0: row.add_child(K.text("+%s XP" % K._thousands(xp), 13, K.FAINT, 600, true, 1))
	var c := K.coins(coins, 15) if coins > 0 else null
	if c != null:
		c.custom_minimum_size.x = 64
		c.alignment = BoxContainer.ALIGNMENT_END
		row.add_child(c)
	else:
		row.add_child(K.gap(0))
		(row.get_child(row.get_child_count() - 1) as Control).custom_minimum_size.x = 64
	return row
