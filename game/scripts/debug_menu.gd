class_name InteriorDebugMenu
extends CanvasLayer
## 0.20: the debug menu. Type Q W E R T Y in order (each key within 2 s of the last) while playing to open it; the
## same sequence, Esc or Close shuts it. The world keeps running behind it so changes show live; the player stands
## still and the mouse is free until it closes.
##
## 0.71: rebuilt as one wide window in the game's own type and colours: pages down the side, a run timeline across
## the top (the chapters, where the run is, the bosses; click a chapter to jump to its start), a finder that searches
## every button on every page, a log of what the debug commands answered and a command line with history and Tab
## completion along the bottom. Pages:
##
## Missions  every mission by chapter, back and forth: forward finishes everything on the way as play does; back
##           revives a boss in place or builds the world again and jumps forward to the place (mission.jump_way).
##           Back a mission, restart this mission, complete the objective; the last jumps made.
## Bosses    Heavy-arm and Doctor Lucky: where each stands (not met, alive, dead), his health, go to him, revive, kill
##           offscreen (everything his death sets off), freeze, his health set, his moves forced.
## Places    every known place for you or the whole squad (map jumps: the mission stays where it is and no boss comes
##           back; a place the run has put away is reached by building the world again at the same mission point).
## Squad     who is in it and how they are, health and invulnerability, healthkits, the squad AI, ammunition;
##           0.90: the tracker (every player marked through walls with how far, and a radar of them all; F7).
## Weapons   every weapon, rounds, grenades (0.80: infinite), the flashlight, the hut's things (the local player's own hands).
## Equipment 0.80: every gear piece and attachment in the game, into the bag, on the ground, worn or fitted, alone, by
##           body part / mount or all at once (the inventory's things; each player's own).
## Infected  spawn and put down the infected (co-op), the solo game's director and its kinds.
## Player    speed, noclip, field of view, time scale, the FPS counter, the solo town's teleports.
## Lighting  exposure, ambient, moon, a fill light, street lamps, fog.
## Stats     frame times, draw calls, memory, nodes; the run's counts (infected, bodies, unloads, chapters loaded).
## Overrides that other systems also write (ambient, fog) are re-applied every frame while they are on.

const SEQUENCE := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y]
const SEQUENCE_GAP := 2.0
## 0.30: a window in the middle of the screen, in logical pixels (the screen is 1280 x 720 of them). 0.71: wider.
const PANEL_WIDTH := 1180.0
const PANEL_HEIGHT := 664.0
const C := preload("res://scripts/canal_settlement.gd")
const NICHOLS := preload("res://scripts/nichols_property.gd")
const W := preload("res://scripts/canal_warren.gd")
const COOP_MISSION := preload("res://scripts/coop/mission.gd")
const PAGES := ["Missions", "Bosses", "Places", "Squad", "Weapons", "Equipment", "Infected", "Player", "Lighting", "Stats", "Survive"]
const LOG_LINES := 5

var main: Node
var player: InteriorPlayer
var story: InteriorStory
var open := false
var _progress := 0
var _last_key_time := -10.0
var _was_playing := false
var _panel: PanelContainer
var _dim: ColorRect
var _info: Label
var _info_timer := 0.0
var _controls := {}
## Lighting state.
var _ambient_override := false
var _ambient_energy := 1.0
var _ambient_saved := -1.0
var _fog_off := false
var _fog_saved := {}
var _moon_scale := 1.0
var _moon_base := {}
var _fill: OmniLight3D
## 0.55: Player > Health > Invulnerable (0.71: the Squad page). Kept on while it is ticked (`_keep_god`): in single
## player the infected's director refuses every hurt and the body stops bleeding; in co-op the host's session and
## mission refuse every hurt to anyone in the squad.
var god := false
var _attributes: CameraAttributesPractical
## 0.71: the window's parts.
var _pages := {}
var _tab_buttons := {}
var _page := "Missions"
var _stack: VBoxContainer
var _search: LineEdit
var _found: ScrollContainer
var _found_box: VBoxContainer
var _actions: Array = []
var _log: Array = []
var _log_box: VBoxContainer
var _history: Array = []
var _history_i := -1
var _recent: Array = []
var _recent_row: HBoxContainer
var _timeline: Timeline
var _objective: Label
var _modes: Array = []
var _boss_cards := {}
var _roster: Label
var _stats: Label
## The section or chapter heading last made (the finder searches it with the buttons under it).
var _heading := ""

func setup(main_node: Node) -> void:
	main = main_node
	player = main.player
	story = main.story
	name = "DebugMenu"
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("debug_menu")
	_fill = OmniLight3D.new()
	_fill.name = "DebugFillLight"
	_fill.light_color = Color(1.0, .97, .92)
	_fill.omni_range = 18.0
	_fill.omni_attenuation = .8
	_fill.light_cull_mask = 0xFFFFF
	_fill.shadow_enabled = false
	_fill.visible = false
	main.add_child.call_deferred(_fill)
	_build()
	_panel.visible = false
	_dim.visible = false
	_fit.call_deferred()
	# 0.90: the player tracker (F7 in a squad game once this menu has been opened in this run).
	SquadTracker.of.call_deferred(main)

# ---------------------------------------------------------------- opening

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := event as InputEventKey
	var key: Key = k.physical_keycode
	if open:
		if key == KEY_ESCAPE:
			if _search.has_focus() and _search.text != "":
				_search.text = ""
				_on_search("")
			else:
				close()
			get_viewport().set_input_as_handled()
			return
		# 0.71: Ctrl+F finds; Ctrl+1..9 turn to a page (0.80: Ctrl+0 the tenth).
		if k.ctrl_pressed and key == KEY_F:
			_search.grab_focus()
			get_viewport().set_input_as_handled()
			return
		var page_i := 9 if key == KEY_0 else int(key - KEY_1)
		if k.ctrl_pressed and ((key >= KEY_1 and key <= KEY_9) or key == KEY_0) and page_i < PAGES.size():
			_show_page(PAGES[page_i])
			get_viewport().set_input_as_handled()
			return
	# (Q W E R T Y itself is read in `_poll_sequence`: in a co-op game T is the shove and is taken before it gets
	# here, which is why the menu never opened in multiplayer. Any other key breaks the sequence.)
	if not key in SEQUENCE:
		_progress = 0

## 0.49: the six keys read from the keyboard itself every frame, whoever handles the key events.
var _held := {}
func _poll_sequence() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var typing := focus is LineEdit or focus is TextEdit
	for key: Key in SEQUENCE:
		var down := Input.is_physical_key_pressed(key)
		if down and not bool(_held.get(key, false)) and not typing:
			_sequence_key(key)
		_held[key] = down

func _sequence_key(key: Key) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_key_time > SEQUENCE_GAP:
		_progress = 0
	_last_key_time = now
	if key == SEQUENCE[_progress]:
		_progress += 1
	else:
		_progress = 1 if key == SEQUENCE[0] else 0
	if _progress == SEQUENCE.size():
		_progress = 0
		if open:
			close()
		elif can_open():
			show_menu()

func can_open() -> bool:
	# (In a co-op game the session's own screens use the menu window too; a game in progress counts as started.)
	var coop_live: bool = main.get("coop") != null and main.coop != null and main.coop.active
	if not (main.started or coop_live) or (main.menu.visible and not coop_live):
		return false
	if story != null and (story.ui.inspect_active() or story.ui.dialogue_active()):
		return false
	return true

func show_menu() -> void:
	open = true
	# 0.90: from now on F7 turns the player tracker on and off (scripts/coop/tracker.gd `armed`).
	var tracker := SquadTracker.of(main)
	if tracker != null: tracker.armed = true
	_was_playing = player.playing
	player.playing = false
	player.release_object()
	main.touch.set_enabled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	_panel.visible = true
	_dim.visible = true
	_fit()
	_fit.call_deferred()

func close() -> void:
	open = false
	_panel.visible = false
	_dim.visible = false
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and _panel.is_ancestor_of(focus):
		focus.release_focus()
	if _was_playing:
		main._play()

# ---------------------------------------------------------------- 0.71: carried over a rewind's reload

## What the menu keeps across a rewind (coop/session.gd `rewind_now`): invulnerability, the page, the log, the last jumps.
func carry_out() -> Dictionary:
	var t := SquadTracker.of(main)
	return {"god": god, "page": _page, "log": _log.duplicate(), "recent": _recent.duplicate(), "history": _history.duplicate(),
		"nades": infinite_grenades, "rarity": eq_rarity,
		"tracker": [t.marks, t.map, t.bots, t.infected] if t != null else []}

func carry_in(d: Dictionary) -> void:
	if d.is_empty():
		return
	god = bool(d.get("god", false))
	infinite_grenades = bool(d.get("nades", false))
	_eq_set_rarity(int(d.get("rarity", eq_rarity)))
	_page = str(d.get("page", _page))
	_log = (d.get("log", []) as Array).duplicate()
	_recent = (d.get("recent", []) as Array).duplicate()
	_history = (d.get("history", []) as Array).duplicate()
	var keep: Array = d.get("tracker", [])
	if keep.size() == 4:
		var t := SquadTracker.of(main)
		if t != null:
			t.marks = bool(keep[0])
			t.map = bool(keep[1])
			t.bots = bool(keep[2])
			t.infected = bool(keep[3])
			tracker_changed()
	_show_page(_page)
	_draw_log()
	_draw_recent()

# ---------------------------------------------------------------- layout

func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = SleepType.text(500)
	theme.default_font_size = 15
	var button := StyleBoxFlat.new()
	button.bg_color = Color(.085, .075, .07, .97)
	button.border_color = Color(SleepType.BONE, .14)
	button.set_border_width_all(1)
	button.set_corner_radius_all(3)
	button.content_margin_left = 9
	button.content_margin_right = 9
	button.content_margin_top = 5
	button.content_margin_bottom = 5
	theme.set_stylebox("normal", "Button", button)
	var hover := button.duplicate() as StyleBoxFlat
	hover.bg_color = Color(.17, .12, .08)
	hover.border_color = Color(SleepType.SODIUM, .75)
	theme.set_stylebox("hover", "Button", hover)
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(.27, .16, .08)
	theme.set_stylebox("pressed", "Button", pressed)
	var off := button.duplicate() as StyleBoxFlat
	off.bg_color = Color(.04, .04, .04, .8)
	off.border_color = Color(SleepType.BONE, .05)
	theme.set_stylebox("disabled", "Button", off)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for type in ["Label", "Button", "CheckBox"]:
		theme.set_color("font_color", type, SleepType.BONE)
	theme.set_color("font_hover_color", "Button", Color(1.0, .94, .84))
	theme.set_color("font_pressed_color", "Button", SleepType.SODIUM)
	theme.set_color("font_disabled_color", "Button", Color(SleepType.BONE, .3))
	theme.set_color("font_hover_color", "CheckBox", Color(1.0, .94, .84))
	var field := StyleBoxFlat.new()
	field.bg_color = Color(0, 0, 0, .55)
	field.border_color = Color(SleepType.BONE, .18)
	field.set_border_width_all(1)
	field.set_corner_radius_all(3)
	field.content_margin_left = 8
	field.content_margin_right = 8
	field.content_margin_top = 4
	field.content_margin_bottom = 4
	theme.set_stylebox("normal", "LineEdit", field)
	var field_on := field.duplicate() as StyleBoxFlat
	field_on.border_color = Color(SleepType.SODIUM, .8)
	theme.set_stylebox("focus", "LineEdit", field_on)
	theme.set_color("font_color", "LineEdit", SleepType.BONE)
	theme.set_color("font_placeholder_color", "LineEdit", Color(SleepType.BONE, .35))
	theme.set_font("font", "LineEdit", SleepType.mono())
	var tip := StyleBoxFlat.new()
	tip.bg_color = Color(.02, .02, .02, .97)
	tip.border_color = Color(SleepType.SODIUM, .5)
	tip.set_border_width_all(1)
	tip.set_content_margin_all(8)
	theme.set_stylebox("panel", "TooltipPanel", tip)
	theme.set_color("font_color", "TooltipLabel", SleepType.BONE)
	theme.set_font("font", "TooltipLabel", SleepType.text(450))
	theme.set_font_size("font_size", "TooltipLabel", 14)
	return theme

func _build() -> void:
	_dim = ColorRect.new()
	_dim.name = "DebugDim"
	_dim.color = Color(0, 0, 0, .35)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_panel = PanelContainer.new()
	_panel.name = "DebugPanel"
	_panel.theme = _theme()
	_panel.add_theme_stylebox_override("panel", SleepType.panel(18, 14, 2))
	add_child(_panel)
	get_viewport().size_changed.connect(_fit)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	_panel.add_child(column)
	# The head: the name, the live status, the finder, Close.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	column.add_child(head)
	head.add_child(SleepType.kicker("Debug", 24, SleepType.SODIUM, 4))
	_info = SleepType.label("", SleepType.mono(), 13, Color(SleepType.BONE, .72))
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# One long status line made the whole window wider than the screen had room for: it can no longer widen it.
	_info.clip_text = true
	_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_info)
	_search = LineEdit.new()
	_search.placeholder_text = "Find (Ctrl+F)"
	_search.custom_minimum_size.x = 230
	_search.clear_button_enabled = true
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(func(_t: String): _press_first_found())
	head.add_child(_search)
	var close_button := Button.new()
	close_button.text = "Close  (Esc)"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.pressed.connect(close)
	head.add_child(close_button)
	# Where the run stands, and the run's chapters.
	_objective = SleepType.label("", SleepType.text(500), 14, Color(SleepType.BONE, .86))
	_objective.clip_text = true
	column.add_child(_objective)
	_mission_now = _objective
	_timeline = Timeline.new()
	_timeline.CH = MISSION_JUMPS
	_timeline.custom_minimum_size.y = 38
	_timeline.picked.connect(_timeline_picked)
	column.add_child(_timeline)
	# The pages, down the side.
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	column.add_child(body)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 148
	side.add_theme_constant_override("separation", 4)
	body.add_child(side)
	var group := ButtonGroup.new()
	for i in PAGES.size():
		var label: String = PAGES[i]
		var t := Button.new()
		t.text = label.to_upper()
		t.toggle_mode = true
		t.button_group = group
		t.focus_mode = Control.FOCUS_NONE
		t.alignment = HORIZONTAL_ALIGNMENT_LEFT
		t.tooltip_text = "Ctrl+%d" % ((i + 1) % 10)
		SleepType.style(t, SleepType.street(2), 17)
		t.pressed.connect(func(): _show_page(label))
		side.add_child(t)
		_tab_buttons[label] = t
	_stack = VBoxContainer.new()
	_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_stack)
	_missions_tab(_tab("Missions"))
	_bosses_tab(_tab("Bosses"))
	_places_tab(_tab("Places"))
	_squad_tab(_tab("Squad"))
	_items_tab(_tab("Weapons"))
	_equipment_tab(_tab("Equipment"))
	_infected_tab(_tab("Infected"))
	_player_tab(_tab("Player"))
	_lighting_tab(_tab("Lighting"))
	_stats_tab(_tab("Stats"))
	_survive_tab(_tab("Survive"))
	_found = ScrollContainer.new()
	_found.name = "Found"
	_found.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_found.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_found.visible = false
	_stack.add_child(_found)
	_found_box = VBoxContainer.new()
	_found_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_found_box.add_theme_constant_override("separation", 6)
	_found.add_child(_found_box)
	# The foot: what the commands answered, the command line.
	var rule := ColorRect.new()
	rule.color = Color(SleepType.BONE, .1)
	rule.custom_minimum_size.y = 1
	column.add_child(rule)
	_log_box = VBoxContainer.new()
	_log_box.add_theme_constant_override("separation", 1)
	column.add_child(_log_box)
	for i in LOG_LINES:
		var l := SleepType.label("", SleepType.mono(), 13, Color(SleepType.BONE, .45 + .1 * i))
		l.clip_text = true
		_log_box.add_child(l)
	_console_out = _log_box.get_child(LOG_LINES - 1) as Label
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	column.add_child(line)
	line.add_child(SleepType.kicker("Command", 13, SleepType.SODIUM, 2))
	_console = LineEdit.new()
	_console.placeholder_text = "help, back, restart, jump mart, go lobby, boss lucky kill, spawn 5, give ar15, god on ..."
	_console.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_console.text_submitted.connect(func(_t: String): _run_console())
	_console.gui_input.connect(_console_keys)
	line.add_child(_console)
	var run := Button.new()
	run.text = "Run"
	run.focus_mode = Control.FOCUS_NONE
	run.pressed.connect(_run_console)
	line.add_child(run)
	_show_page(_page)
	show_reply("Type help, or find a button above.")

## Centres the window and keeps all of it on the screen: never wider or taller than the screen less a margin, and
## drawn smaller, whole, if what is inside still needs more room than that.
func _fit() -> void:
	if _panel == null or not _panel.is_inside_tree():
		return
	var bounds := _panel.get_viewport_rect().size
	var room := bounds - Vector2(40, 40)
	_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel.scale = Vector2.ONE
	var wanted := Vector2(minf(PANEL_WIDTH, room.x), minf(PANEL_HEIGHT, room.y))
	var least := _panel.get_combined_minimum_size()
	_panel.size = Vector2(maxf(wanted.x, least.x), maxf(wanted.y, least.y))
	var shrink := minf(1.0, minf(room.x / _panel.size.x, room.y / _panel.size.y))
	_panel.pivot_offset = Vector2.ZERO
	_panel.scale = Vector2(shrink, shrink)
	_panel.position = ((bounds - _panel.size * shrink) * .5).round()

func _tab(label: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = label
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stack.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	_pages[label] = scroll
	return box

func _show_page(label: String) -> void:
	if not _pages.has(label):
		label = "Missions"
	_page = label
	if _search != null and _search.text != "":
		_search.text = ""
	for key: String in _pages:
		(_pages[key] as Control).visible = key == label
	if _found != null:
		_found.visible = false
	for key: String in _tab_buttons:
		(_tab_buttons[key] as Button).set_pressed_no_signal(key == label)
	if open:
		_refresh()

## A section heading in street capitals over a hairline.
func _section(box: VBoxContainer, text: String, mode := "") -> Control:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 2)
	box.add_child(holder)
	if box.get_child_count() > 1:
		var gap := Control.new()
		gap.custom_minimum_size.y = 4
		holder.add_child(gap)
	holder.add_child(SleepType.kicker(text, 16, SleepType.SODIUM, 2))
	_heading = text
	var rule := ColorRect.new()
	rule.color = Color(SleepType.RUST, .55)
	rule.custom_minimum_size = Vector2(0, 1)
	holder.add_child(rule)
	_mode(holder, mode)
	return holder

func _subheading(box: VBoxContainer, text: String, mode := "") -> Label:
	var label := SleepType.label(text, SleepType.text(650), 14, Color(SleepType.SODIUM, .78))
	box.add_child(label)
	_heading = text
	_mode(label, mode)
	return label

func _note(box: VBoxContainer, text: String, mode := "") -> Label:
	var label := SleepType.label(text, SleepType.text(420), 13, Color(SleepType.BONE, .55))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(label)
	_mode(label, mode)
	return label

## 0.71: a part shown only in one game: "coop" (a squad game is on), "solo" (it is not); "" always.
func _mode(node: Control, mode: String) -> void:
	if mode != "":
		_modes.append([node, mode])

## A row of buttons: [[text, callable], ...] or [[text, callable, tooltip], ...]. Each also goes into the finder.
func _buttons(box: VBoxContainer, specs: Array, mode := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	_mode(row, mode)
	for spec in specs:
		var b := _button(str(spec[0]), spec[1] as Callable, str(spec[2]) if spec.size() > 2 else "")
		row.add_child(b)
		_actions.append([str(spec[0]), spec[1], _page_of(box), str(spec[2]) if spec.size() > 2 else "", _heading])
	return row

func _button(text: String, press: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.tooltip_text = tip
	b.pressed.connect(func():
		_used()
		press.call()
		_refresh())
	return b

## 0.94: the debug menu used during a squad game: that game earns no more rewards, for anyone in it.
func _used() -> void:
	var coop: Node = main.get("coop")
	if coop != null and bool(coop.get("active")): coop.debug_used()

## The page a box is on (its ScrollContainer's name), for the finder.
func _page_of(node: Node) -> String:
	var n := node
	while n != null:
		if n is ScrollContainer and _pages.has(str(n.name)):
			return str(n.name)
		n = n.get_parent()
	return _page

func _check(box: VBoxContainer, key: String, text: String, apply: Callable, mode := "") -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	c.toggled.connect(func(on: bool):
		_used()
		apply.call(on)
		_refresh())
	box.add_child(c)
	_mode(c, mode)
	_controls[key] = c
	return c

func _slider(box: VBoxContainer, key: String, text: String, lo: float, hi: float, value: float, apply: Callable, step := .05) -> HSlider:
	var row := HBoxContainer.new()
	box.add_child(row)
	var name_label := Label.new()
	name_label.text = text
	name_label.custom_minimum_size.x = 170
	row.add_child(name_label)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	row.add_child(s)
	var value_label := SleepType.label("%.2f" % value, SleepType.mono(), 14, SleepType.SODIUM)
	value_label.custom_minimum_size.x = 56
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	s.value_changed.connect(func(v: float):
		_used()
		value_label.text = "%.2f" % v
		apply.call(v))
	_controls[key] = s
	return s

## A card: a dark box with a rust rule on top, for one thing (a boss).
func _card(box: VBoxContainer) -> VBoxContainer:
	var card := PanelContainer.new()
	var style := SleepType.panel(14, 10, 2)
	style.shadow_size = 0
	style.bg_color = Color(.05, .045, .045, .9)
	card.add_theme_stylebox_override("panel", style)
	box.add_child(card)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 6)
	card.add_child(inside)
	return inside

# ---------------------------------------------------------------- 0.71: the finder

func _on_search(text: String) -> void:
	text = text.strip_edges().to_lower()
	for child in _found_box.get_children():
		child.queue_free()
	if text == "":
		_show_page(_page)
		return
	for key: String in _pages:
		(_pages[key] as Control).visible = false
	_found.visible = true
	var hits: Array = []
	for a: Array in _actions:
		if hits.size() >= 60:
			break
		var hay := ("%s %s %s %s" % [a[0], a[2], a[3], a[4]]).to_lower()
		if hay.contains(text):
			hits.append(a)
	_found_box.add_child(SleepType.kicker("%d found" % hits.size(), 14, SleepType.SODIUM, 2))
	var row: HBoxContainer = null
	for i in hits.size():
		if i % 3 == 0:
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			_found_box.add_child(row)
		var a: Array = hits[i]
		var b := _button("%s  ·  %s" % [a[0], a[4] if str(a[4]) != "" else a[2]], a[1] as Callable, str(a[3]))
		row.add_child(b)
	if row != null:
		for j in (3 - hits.size() % 3) % 3:
			var gap := Control.new()
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(gap)

func _press_first_found() -> void:
	for node in _found_box.find_children("*", "Button", true, false):
		if not (node as Button).disabled:
			(node as Button).pressed.emit()
			return

# ---------------------------------------------------------------- items (Weapons)

func _items_tab(box: VBoxContainer) -> void:
	if story == null:
		_note(box, "No hut story in this scene (control lab): items are unavailable.")
		return
	_section(box, "Glock 17")
	_buttons(box, [["Give Glock", story.debug_give_gun], ["Draw / holster", _draw_gun]])
	_section(box, "Bullets")
	_buttons(box, [["+17", func(): _rounds(17)], ["+60", func(): _rounds(60)], ["+200", func(): _rounds(200)], ["Fill magazine", _fill_magazine]])
	_check(box, "infinite", "Infinite ammo (the magazine never empties)", func(on: bool): story.gun.infinite_ammo = on)
	_section(box, "Secret weapons")
	_buttons(box, [["Summon AR-15", _summon_rifle], ["Draw / holster", _draw_rifle]])
	_note(box, "An automatic rifle, here only, with 300 rounds. Hold the left mouse button and it keeps firing; right button for the sights, R reloads, B switches automatic / single shots, 2 brings it up and 1 the pistol.")
	_buttons(box, [["Summon shotgun", _summon_shotgun], ["Draw / holster", _draw_shotgun]])
	_note(box, "A pump 12 gauge with 64 shells: nine pellets a shot, pumped after each, R loads shells one at a time (fire to stop loading), 3 brings it up. The bullet buttons above fill whichever weapon is in the hands.")
	_buttons(box, [["Summon sniper rifle", _summon_sniper], ["Draw / holster", _draw_sniper]])
	_note(box, "A bolt-action .338 with 40 rounds: five in the magazine, the bolt worked after each shot, 4 brings it up. Hold the right button to look through the scope: 8x, and the mouse wheel turns it down to 2x and back; Shift holds your breath. It takes off whatever it hits and goes through two bodies.")
	_buttons(box, [["Summon 10 grenades", _summon_grenades], ["Arsenal: every weapon, all the ammo", _arsenal],
		["Attachments and gear", func(): _show_page("Equipment"), "The Equipment page (Ctrl+6)"]])
	_check(box, "nades_infinite", "Infinite grenades (a pin pulled takes none away)", _set_infinite_grenades)
	# 0.48: the named arsenal (scripts/arsenal.gd): one of each kind is carried; summoning one swaps it in.
	for cls: String in ["pistol", "rifle", "shotgun", "sniper"]:
		_section(box, {"pistol": "Pistols (1)", "rifle": "Rifles (2)", "shotgun": "Shotguns (3)", "sniper": "Sniper rifles (4)"}[cls])
		var row: Array = []
		for id: String in InteriorArsenal.of_class(cls):
			row.append([InteriorArsenal.display_name(id), func(): _summon_model(id)])
			if row.size() == 4:
				_buttons(box, row)
				row = []
		if not row.is_empty():
			_buttons(box, row)
	_section(box, "Flashlight")
	_buttons(box, [["Give flashlight", story.debug_give_flashlight], ["On / off", _toggle_flashlight]])
	_slider(box, "torch_energy", "Brightness ×", .1, 4.0, 1.0, func(v: float): story.flashlight.energy_scale = v)
	_slider(box, "torch_range", "Reach (m)", 5.0, 80.0, InteriorFlashlight.RANGE, func(v: float): story.flashlight.light.spot_range = v, 1.0)
	_slider(box, "torch_angle", "Cone (°)", 8.0, 60.0, InteriorFlashlight.ANGLE, func(v: float): story.flashlight.light.spot_angle = v, 1.0)
	_section(box, "Other", "solo")
	_buttons(box, [["Give hut key", story.debug_give_key], ["Give everything", _give_everything]], "solo")
	_note(box, "Given items skip their hut scenes: taking the Glock here does not start the hooded man's call-out.", "solo")

func _draw_gun() -> void:
	if story.gun.owned:
		story.gun._key_weapon("pistol")

func _fill_magazine() -> void:
	story.debug_give_gun()
	story.gun.debug_fill()

## 0.27: the secret rifle, with a full magazine and three spare, straight into the hands.
func _summon_rifle() -> void:
	story.gun.give_rifle()
	story.gun.select("rifle")
	_say("Debug: AR-15 (2 draws it, B: automatic / single)")

func _draw_rifle() -> void:
	if story.gun.rifle_owned:
		story.gun._key_weapon("rifle")

## 0.28: the pump shotgun, loaded, with 64 shells.
func _summon_shotgun() -> void:
	story.gun.give_shotgun()
	story.gun.select("shotgun")
	_say("Debug: shotgun (3 draws it)")

func _draw_shotgun() -> void:
	if story.gun.shotgun_owned:
		story.gun._key_weapon("shotgun")

## 0.29: the sniper rifle, loaded, with 40 rounds.
func _summon_sniper() -> void:
	story.gun.give_sniper()
	story.gun.select("sniper")
	_say("Debug: sniper rifle (4 draws it, right button for the scope)")

func _draw_sniper() -> void:
	if story.gun.sniper_owned:
		story.gun._key_weapon("sniper")

## 0.28: the pistol, the rifle and the shotgun, each loaded, with 400 / 600 / 120 rounds more, and the rifle up.
## 0.29: and the sniper rifle with 80.
func _arsenal() -> void:
	story.debug_give_gun()
	story.debug_give_flashlight()
	var gun := story.gun
	gun.give_rifle()
	gun.give_shotgun()
	gun.add_rounds(400, "pistol")
	gun.add_rounds(600, "rifle")
	gun.add_rounds(120, "shotgun")
	gun.give_sniper()
	gun.add_rounds(80, "sniper")
	if gun.weapon == "pistol" and gun.loaded() == 0:
		gun.debug_fill()
	gun.select("rifle")
	if main.get("grenades") != null:
		main.grenades.give(10)
	_say("Debug: arsenal (1 pistol, 2 rifle, 3 shotgun, 4 sniper, hold 5 grenade)")

## 0.48: a named weapon, loaded, with plenty spare, into the hands (it takes the place of its kind).
func _summon_model(id: String) -> void:
	var gun := story.gun
	var size := int(gun.profile_of(id).mag)
	gun.give_model(id, size * 8)
	gun.select(InteriorArsenal.class_of(id))
	_say("Debug: %s" % InteriorArsenal.display_name(id))

## 0.43: ten frag grenades (hold 5, let go to throw).
func _summon_grenades() -> void:
	if main.get("grenades") != null:
		main.grenades.give(10)
		_say("Debug: 10 grenades (hold 5 to cook, let go to throw; sights up for a lob)")

func _toggle_flashlight() -> void:
	story.debug_give_flashlight()
	story.flashlight.toggle()

func _give_everything() -> void:
	story.debug_give_key()
	story.debug_give_gun()
	story.debug_give_flashlight()
	_rounds(60)

func _rounds(count: int) -> void:
	story.debug_give_gun()
	story.gun.add_rounds(count, story.gun.weapon)
	_say("Debug: +%d rounds" % count)

## A line on the screen (the story's notice) and in the menu's log.
func _say(text: String) -> void:
	if story != null:
		story.notify(text)
	log_line(text)

## 0.80: Weapons > Infinite grenades. Kept on while it is ticked (`_keep_toggles`), whatever sets the count (a mode's
## loadout at the start, a pickup).
func _set_infinite_grenades(on: bool) -> void:
	infinite_grenades = on
	if main.get("grenades") != null and main.grenades != null:
		main.grenades.infinite = on
	_say("Infinite grenades: on (hold 5)" if on else "Infinite grenades: off")

# ---------------------------------------------------------------- 0.80: equipment (the inventory's things)

## 0.80 (owner, 2026-11-29): "update and polish the debug functions to accommodate the new and improved inventory
## system, allowing the player to summon ALL ATTACHMENTS, specific attachment, specific body part equipment, specific
## item, also the Debug will have a new menu that shows all the Equipment in the game and the player can just summon
## them to their inventory or instantly dropped to the ground."
## The Equipment page: every gear piece by body part and every attachment by mount, each a card with its picture and,
## on hover, the item's own card from the inventory. A click on the picture or Bag: into the bag; a right-click or
## Drop: on the ground in front of you (a squad game; anyone takes it with E); Wear / Fit: straight onto you / onto the
## weapon in your hands. Whole groups and everything at once at the top of the page and of each group. Gear comes at
## the rarity picked at the top, and the card shows the very piece the next press gives (`_eq_peek`). What the bag has
## no room for goes on the ground in a squad game. Drops are laid a few a frame (`_eq_tick`), never all in one.
const EQ_DROPS_PER_FRAME := 2
const EQ_RANDOM := -1
var eq_rarity := 2
var infinite_grenades := false
var _eq_status: Label
var _eq_cards := {}
var _eq_rarity_buttons := {}
var _eq_pending := {}
var _eq_queue: Array = []
var _eq_base := Vector3.INF
var _eq_laid := 0

func _equipment_tab(box: VBoxContainer) -> void:
	_eq_status = SleepType.label("", SleepType.mono(), 14, Color(SleepType.BONE, .8))
	_eq_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_eq_status)
	var n_att := InteriorItems.ATTACHMENTS.size()
	var n_gear := InteriorItems.GEAR.size()
	_section(box, "Summon")
	_buttons(box, [["All attachments: bag", func(): _eq_give(InteriorItems.ATTACHMENTS.keys(), "bag"), "One of each of the %d attachments into the bag" % n_att],
		["All attachments: ground", func(): _eq_give(InteriorItems.ATTACHMENTS.keys(), "ground"), "One of each of the %d attachments on the ground in front of you" % n_att],
		["All gear: bag", func(): _eq_give(InteriorItems.GEAR.keys(), "bag"), "One of each of the %d gear pieces into the bag (the bag holds %d)" % [n_gear, InteriorItems.BAG_SIZE]],
		["All gear: ground", func(): _eq_give(InteriorItems.GEAR.keys(), "ground"), "One of each of the %d gear pieces on the ground in front of you" % n_gear]])
	_buttons(box, [["Everything: ground", func(): _eq_give(InteriorItems.ATTACHMENTS.keys() + InteriorItems.GEAR.keys(), "ground"), "One of every item in the game (%d) on the ground" % (n_att + n_gear)],
		["Wear a full set", _eq_wear_set, "A piece for every body part, put on (what was worn goes into the bag)"],
		["Full kit on the gun in hand", _eq_kit_gun, "An attachment on every mount the weapon in your hands has"],
		["Strip the gun in hand", _eq_strip_gun, "Its attachments back into the bag"]])
	_buttons(box, [["Take everything off", _eq_unwear, "What is worn back into the bag"], ["Empty the bag", _eq_empty, "What is worn and fitted stays"],
		["Clear everything", _eq_clear_all, "The bag, what is worn and what is fitted on every weapon"]])
	var rarity := HBoxContainer.new()
	rarity.add_theme_constant_override("separation", 6)
	box.add_child(rarity)
	var rl := SleepType.kicker("Gear rarity", 13, Color(SleepType.BONE, .6), 2)
	rl.custom_minimum_size.x = 120
	rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rarity.add_child(rl)
	var group := ButtonGroup.new()
	for r: int in [0, 1, 2, 3, EQ_RANDOM]:
		var b := Button.new()
		b.text = InteriorItems.RARITY_NAMES[r] if r >= 0 else "Random"
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if r >= 0:
			b.add_theme_color_override("font_color", Color(InteriorItems.RARITY_COLORS[r], .8))
			b.add_theme_color_override("font_pressed_color", InteriorItems.RARITY_COLORS[r])
			b.add_theme_color_override("font_hover_color", InteriorItems.RARITY_COLORS[r])
		b.set_pressed_no_signal(r == eq_rarity)
		b.pressed.connect(func(): _eq_set_rarity(r))
		rarity.add_child(b)
		_eq_rarity_buttons[r] = b
		_actions.append(["Gear rarity: %s" % b.text, func(): _eq_set_rarity(r), "Equipment", "", "Summon"])
	_note(box, "Click a picture: into the bag. Right-click it: on the ground in front of you. A gear card shows the very piece the next press gives.")
	for slot: String in InteriorItems.SLOTS:
		_eq_group(box, str(InteriorItems.SLOT_NAMES[slot]), InteriorItems.gear_for(slot), "gear")
	for mount: String in InteriorItems.MOUNTS:
		_eq_group(box, "%s attachments" % InteriorItems.MOUNT_NAMES[mount], InteriorItems.attachments_for(mount), "attachments")

## A group (a body part, a mount): its heading with "all of them" buttons beside it, then a card per item.
func _eq_group(box: VBoxContainer, title: String, ids: Array, what: String) -> void:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 4)
	box.add_child(holder)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	holder.add_child(gap)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	holder.add_child(head)
	var t := SleepType.kicker(title, 16, SleepType.SODIUM, 2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(t)
	_heading = title
	for spec: Array in [["All: bag", "bag"], ["All: ground", "ground"]]:
		var where: String = spec[1]
		var b := _button(str(spec[0]), func(): _eq_give(ids, where), "Every %s %s (%d)" % [title.to_lower(), "into the bag" if where == "bag" else "on the ground", ids.size()])
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
		b.custom_minimum_size.x = 130
		head.add_child(b)
		_actions.append(["All %s: %s" % [title.to_lower(), where], func(): _eq_give(ids, where), "Equipment", b.tooltip_text, title])
	var rule := ColorRect.new()
	rule.color = Color(SleepType.RUST, .55)
	rule.custom_minimum_size = Vector2(0, 1)
	holder.add_child(rule)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	holder.add_child(grid)
	for id: String in ids:
		_eq_card(grid, id, what == "gear")
	# (A short last row: the cards as wide as the others.)
	for j in (4 - ids.size() % 4) % 4:
		var filler := Control.new()
		filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(filler)

func _eq_card(grid: GridContainer, id: String, gear: bool) -> void:
	var card := EqCard.new()
	card.menu = self
	card.id = id
	card.tooltip_text = id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.05, .045, .045, .92)
	style.border_color = Color(SleepType.BONE, .08)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(6)
	card.add_theme_stylebox_override("panel", style)
	grid.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var cell := EqCell.new()
	cell.menu = self
	cell.tooltip_text = id
	cell.custom_minimum_size = Vector2(66, 66)
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.set_item(_eq_peek(id))
	cell.pressed.connect(func(_c: InteriorItemCell, button: int, _double: bool):
		_used()
		if button == MOUSE_BUTTON_LEFT: _eq_give([id], "bag")
		elif button == MOUSE_BUTTON_RIGHT: _eq_give([id], "ground")
		cell.flash = 1.0
		_refresh())
	row.add_child(cell)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var nm := InteriorItems.name_of({"id": id})
	var name_label := SleepType.label(nm, SleepType.text(620), 14, SleepType.BONE)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(name_label)
	var what := SleepType.kicker(_eq_about(id), 11, Color(SleepType.BONE, .5), 1)
	what.clip_text = true
	col.add_child(what)
	var held := SleepType.label("", SleepType.mono(), 12, Color(SleepType.SODIUM, .85))
	held.clip_text = true
	col.add_child(held)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	col.add_child(actions)
	var on_text := "Wear" if gear else "Fit"
	var buttons: Array = []
	for spec: Array in [["Bag", func(): _eq_give([id], "bag"), "Into the bag"], ["Drop", func(): _eq_give([id], "ground"), "On the ground in front of you"],
			[on_text, func(): _eq_on(id), "Put on now (what was worn goes into the bag)" if gear else "Fitted to the weapon in your hands now"]]:
		var b := _button(str(spec[0]), spec[1] as Callable, str(spec[2]))
		_small(b)
		actions.add_child(b)
		buttons.append(b)
	_eq_cards[id] = {"cell": cell, "held": held, "on": buttons[2], "gear": gear}
	_actions.append([nm, func(): _eq_give([id], "bag"), "Equipment", "Into the bag", _heading])
	_actions.append(["%s: drop" % nm, func(): _eq_give([id], "ground"), "Equipment", "On the ground in front of you", _heading])
	_actions.append(["%s: %s" % [nm, on_text.to_lower()], func(): _eq_on(id), "Equipment", "Put on now" if gear else "Fitted to the weapon in your hands now", _heading])

## A card's buttons: the menu's own look with less room round the word, so four cards sit across the page.
var _small_looks := {}
func _small(b: Button) -> void:
	if _small_looks.is_empty():
		for look: String in ["normal", "hover", "pressed", "disabled"]:
			var st := _panel.theme.get_stylebox(look, "Button").duplicate() as StyleBoxFlat
			st.content_margin_left = 5
			st.content_margin_right = 5
			st.content_margin_top = 2
			st.content_margin_bottom = 2
			_small_looks[look] = st
	for look: String in _small_looks:
		b.add_theme_stylebox_override(look, _small_looks[look])
	b.add_theme_font_size_override("font_size", 13)

## Wear (gear) or Fit (an attachment).
func _eq_on(id: String) -> void:
	if InteriorItems.GEAR.has(id):
		_eq_wear(id)
	else:
		_eq_fit(id)

## The small line under a card's name: a gear piece's armour and what it always does; an attachment's weapons.
func _eq_about(id: String) -> String:
	if InteriorItems.GEAR.has(id):
		var spec: Dictionary = InteriorItems.GEAR[id]
		var parts: Array = ["Armor %d" % int(spec.armor)]
		for k: String in (spec.get("base", {}) as Dictionary):
			parts.append("%+d%% %s" % [int(spec.base[k]), InteriorItems.STAT_NAMES[k]])
		return "  ·  ".join(parts)
	var names := {"pistol": "Pistols", "rifle": "Rifles", "shotgun": "Shotguns", "sniper": "Snipers"}
	var out: Array = []
	for c in (InteriorItems.ATTACHMENTS[id].classes as Array): out.append(names[c])
	return ", ".join(out)

## The item's own card from the inventory (scripts/inventory/item_tip.gd), against what is worn in its slot.
func _eq_tip(id: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.custom_minimum_size.x = 280
	if id == "":
		return box
	var item := _eq_peek(id)
	var worn := {}
	var inv := InteriorInventory.current
	if inv != null and InteriorItems.is_gear(item):
		var w = inv.worn.get(InteriorItems.slot_of(item))
		if w is Dictionary: worn = w
	InteriorItemTip.fill(box, item, worn, "Click: into the bag  ·  Right-click: on the ground")
	return box

## The next piece of `id` a press gives (rolled once and kept until it is given, or the rarity changes).
func _eq_peek(id: String) -> Dictionary:
	if not _eq_pending.has(id):
		var r := eq_rarity if eq_rarity >= 0 else randi_range(0, 3)
		_eq_pending[id] = InteriorItems.make(id, r)
	return _eq_pending[id]

func _eq_take(id: String) -> Dictionary:
	var item: Dictionary = _eq_peek(id).duplicate(true)
	_eq_pending.erase(id)
	return item

func _eq_set_rarity(r: int) -> void:
	eq_rarity = r
	_eq_pending.clear()
	for key: int in _eq_rarity_buttons:
		(_eq_rarity_buttons[key] as Button).set_pressed_no_signal(key == r)
	log_line("Gear rarity: %s" % (InteriorItems.RARITY_NAMES[r] if r >= 0 else "Random"))

func _eq_inv() -> InteriorInventory:
	var inv := InteriorInventory.current
	if inv == null or not is_instance_valid(inv):
		_say("Debug: no inventory in this scene")
		return null
	return inv

## The weapon in the hands (an InteriorArsenal id), or "".
func _eq_gun_id() -> String:
	if story == null or story.gun == null or not story.gun.has_weapon(story.gun.weapon):
		return ""
	return InteriorArsenal.resolve(str(story.gun.models.get(story.gun.weapon, story.gun.weapon)))

## New items of `ids` into the bag (what does not fit there goes on the ground in a squad game) or on the ground.
func _eq_give(ids: Array, where: String) -> void:
	var inv := _eq_inv()
	if inv == null:
		return
	var items: Array = []
	for id in ids:
		var item := _eq_take(str(id))
		if not item.is_empty(): items.append(item)
	if items.is_empty():
		return
	var what := InteriorItems.name_of(items[0]) if items.size() == 1 else "%d items" % items.size()
	if where == "ground":
		if not _coop_live():
			_say("Debug: the ground takes items in a squad game (Multiplayer); into the bag instead")
			where = "bag"
		else:
			_eq_lay(items)
			_say("Debug: %s on the ground in front of you (E takes)" % what)
			return
	var left := inv.add_many(items)
	var given := items.size() - left.size()
	if left.is_empty():
		_say("Debug: %s into the bag (%d / %d)" % [what, inv.count(), InteriorItems.BAG_SIZE])
	elif _coop_live():
		_eq_lay(left)
		_say("Debug: %d into the bag, which is full: %d on the ground in front of you" % [given, left.size()])
	else:
		_say("Debug: %d into the bag, which is full (%d / %d): %d left out" % [given, inv.count(), InteriorItems.BAG_SIZE, left.size()])

## Onto the ground round the player, a few a frame (`_eq_tick`): half a metre apart, the places in front first, then
## to the sides, then behind, never past a wall or over a drop; the next press goes on where the last left off while
## the player stands where they were.
func _eq_lay(items: Array) -> void:
	var here := player.global_position
	if not _eq_base.is_finite() or _eq_base.distance_to(here) > .8 or _eq_spots.is_empty():
		_eq_base = here
		_eq_laid = 0
		_eq_spots = _eq_free_spots()
	for item: Dictionary in items:
		var at: Vector3 = _eq_spots[_eq_laid % _eq_spots.size()] if not _eq_spots.is_empty() else here
		# (Past the last free place: the same places again, a hand's width over.)
		var lap := floori(float(_eq_laid) / float(maxi(_eq_spots.size(), 1)))
		at += Vector3(.17, 0, .17) * float(lap % 3)
		_eq_queue.append([InteriorItems.drop_kind(item), at])
		_eq_laid += 1

var _eq_spots: Array = []
## Free places on a half-metre grid round the player out to 3.4 m (the host takes a drop within 4 m of you), front
## first: a clear line to each from knee height (a quarter metre short of any wall) and ground under it.
func _eq_free_spots() -> Array:
	var fwd := -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > .01 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP)
	var space := player.get_world_3d().direct_space_state
	var base := player.global_position
	var from := base + Vector3.UP * .5
	var found: Array = []
	for ix in range(-6, 7):
		for iz in range(-6, 7):
			var off := right * (float(ix) * .5) + fwd * (float(iz) * .5)
			var d := off.length()
			if d < .9 or d > 3.4:
				continue
			var at := base + off
			var ray := PhysicsRayQueryParameters3D.create(from, at + Vector3.UP * .5 + off.normalized() * .25, player.collision_mask)
			ray.exclude = [player.get_rid()]
			if not space.intersect_ray(ray).is_empty():
				continue
			var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * .5, at + Vector3.DOWN * 1.2, player.collision_mask)
			down.exclude = [player.get_rid()]
			if space.intersect_ray(down).is_empty():
				continue
			var ahead := off.normalized().dot(fwd)
			found.append([d + 1.6 * (1.0 - ahead), at])
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array = []
	for f: Array in found: out.append(f[1])
	return out

## A few of the waiting drops each frame (a squad game's host lays them on every game).
func _eq_tick() -> void:
	if _eq_queue.is_empty():
		return
	if not _coop_live():
		_eq_queue.clear()
		return
	for k in EQ_DROPS_PER_FRAME:
		if _eq_queue.is_empty():
			break
		var d: Array = _eq_queue.pop_front()
		main.coop.drop_item(str(d[0]), d[1] as Vector3)

## Put on now; what was worn goes into the bag (or the ground).
func _eq_wear(id: String) -> void:
	var inv := _eq_inv()
	if inv == null or not InteriorItems.GEAR.has(id):
		return
	var item := _eq_take(id)
	var old := inv.wear(item)
	var said := "Debug: wearing %s" % _eq_named(item)
	if not old.is_empty():
		_eq_keep(inv, [old])
	_say(said)

func _eq_named(item: Dictionary) -> String:
	var nm := InteriorItems.name_of(item)
	if InteriorItems.is_gear(item): nm += " (%s)" % InteriorItems.RARITY_NAMES[int(item.get("r", 0))]
	return nm

## Items handed back (taken off, replaced) into the bag, the rest on the ground (a squad game) or said to be lost.
func _eq_keep(inv: InteriorInventory, items: Array) -> void:
	var left := inv.add_many(items)
	if left.is_empty():
		return
	if _coop_live():
		_eq_lay(left)
		log_line("The bag is full: %d on the ground" % left.size())
	else:
		log_line("The bag is full: %d left out" % left.size())

## Fitted to the weapon in the hands now; the one it replaces goes into the bag.
func _eq_fit(id: String) -> void:
	var inv := _eq_inv()
	if inv == null:
		return
	var gun := _eq_gun_id()
	if gun == "":
		_say("Debug: no weapon in your hands to fit it to")
		return
	if not InteriorItems.fits(id, gun):
		_say("Debug: %s does not fit the %s" % [InteriorItems.name_of({"id": id}), InteriorArsenal.display_name(gun)])
		return
	var item := _eq_take(id)
	var old := inv.fit(item, gun)
	if not old.is_empty():
		_eq_keep(inv, [old])
	_say("Debug: %s on the %s" % [InteriorItems.name_of(item), InteriorArsenal.display_name(gun)])

## A piece for every body part, at the rarity picked (a random one of each).
func _eq_wear_set() -> void:
	var inv := _eq_inv()
	if inv == null:
		return
	var back: Array = []
	for slot: String in InteriorItems.SLOTS:
		var ids := InteriorItems.gear_for(slot)
		var old := inv.wear(_eq_take(str(ids[randi_range(0, ids.size() - 1)])))
		if not old.is_empty(): back.append(old)
	_eq_keep(inv, back)
	_say("Debug: a full set on (armor %d)" % int(inv.totals().armor))

## An attachment on every mount the weapon in the hands has (the first that fits each; one already there stays).
func _eq_kit_gun() -> void:
	var inv := _eq_inv()
	if inv == null:
		return
	var gun := _eq_gun_id()
	if gun == "":
		_say("Debug: no weapon in your hands")
		return
	var on := inv.attached_to(gun)
	var fitted: Array = []
	for mount: String in InteriorItems.mounts_of(gun):
		if on.has(mount): continue
		for id: String in InteriorItems.attachments_for(mount):
			if InteriorItems.fits(id, gun):
				inv.fit(_eq_take(id), gun)
				fitted.append(InteriorItems.MOUNT_NAMES[mount])
				break
	_say("Debug: %s: %s" % [InteriorArsenal.display_name(gun), ("fitted " + ", ".join(fitted)) if not fitted.is_empty() else "every mount already has one"])

func _eq_strip_gun() -> void:
	var inv := _eq_inv()
	if inv == null:
		return
	var gun := _eq_gun_id()
	if gun == "":
		_say("Debug: no weapon in your hands")
		return
	var n := 0
	for mount: String in inv.attached_to(gun).keys():
		if inv.detach(gun, mount): n += 1
	_say("Debug: %d off the %s into the bag" % [n, InteriorArsenal.display_name(gun)] if n > 0 or inv.attached_to(gun).is_empty() else "Debug: the bag is full")

func _eq_unwear() -> void:
	var inv := _eq_inv()
	if inv == null:
		return
	var n := 0
	for slot: String in InteriorItems.SLOTS:
		if inv.unequip(slot): n += 1
	_say("Debug: %d taken off into the bag" % n)

func _eq_empty() -> void:
	var inv := _eq_inv()
	if inv == null:
		return
	inv.empty_bag()
	_say("Debug: the bag emptied")

func _eq_clear_all() -> void:
	var inv := _eq_inv()
	if inv == null:
		return
	inv.debug_clear()
	_say("Debug: the bag, what is worn and every weapon's attachments cleared")

## The page as things stand: the bag, what is worn, the gun in the hands; per card how many are held and whether it
## fits the gun in the hands. Only while the page is in front.
func _refresh_equipment() -> void:
	if _eq_status == null or not (_pages["Equipment"] as Control).visible:
		return
	var inv := InteriorInventory.current
	if inv == null or not is_instance_valid(inv):
		_eq_status.text = "No inventory in this scene."
		return
	var worn: Array = []
	for slot: String in InteriorItems.SLOTS:
		if inv.worn.get(slot) is Dictionary: worn.append(InteriorItems.SLOT_NAMES[slot])
	var gun := _eq_gun_id()
	var line := "Bag %d / %d    worn %s (armor %d)" % [inv.count(), InteriorItems.BAG_SIZE, ", ".join(worn) if not worn.is_empty() else "nothing", int(inv.totals().armor)]
	if gun != "":
		var on := inv.attached_to(gun)
		var mounts: Array = []
		for mount: String in InteriorItems.MOUNTS:
			if on.has(mount): mounts.append(InteriorItems.MOUNT_NAMES[mount])
		line += "    in hand %s: %s" % [InteriorArsenal.display_name(gun), ", ".join(mounts) if not mounts.is_empty() else "no attachments"]
	if not _eq_queue.is_empty():
		line += "    laying %d" % _eq_queue.size()
	_eq_status.text = line
	for id: String in _eq_cards:
		var card: Dictionary = _eq_cards[id]
		(card.cell as InteriorItemCell).set_item(_eq_peek(id))
		var h := inv.held_of(id)
		var bits: Array = []
		if int(h[0]) > 0: bits.append("%d in the bag" % int(h[0]))
		if bool(h[1]): bits.append("worn")
		if int(h[2]) > 0: bits.append("on %d gun%s" % [int(h[2]), "" if int(h[2]) == 1 else "s"])
		(card.held as Label).text = "  ·  ".join(bits)
		if not bool(card.gear):
			var b := card.on as Button
			var ok := gun != "" and InteriorItems.fits(id, gun)
			b.disabled = not ok
			b.tooltip_text = ("Fitted to the %s now" % InteriorArsenal.display_name(gun)) if ok else ("No weapon in your hands" if gun == "" else "Does not fit the %s" % InteriorArsenal.display_name(gun))

## A card on the Equipment page: hovering it shows the item's own card.
class EqCard extends PanelContainer:
	var menu: Object
	var id := ""
	func _make_custom_tooltip(_for_text: String) -> Object:
		return menu.call("_eq_tip", id)

class EqCell extends InteriorItemCell:
	var menu: Object
	func _make_custom_tooltip(_for_text: String) -> Object:
		return menu.call("_eq_tip", str(item.id) if item != null else "")

## 0.80: the command line's own commands, done here on this game (the inventory and the grenades are each player's
## own): item, items, bag, nades. True when `text` was one of them.
func _local_command(text: String) -> bool:
	var words := text.strip_edges().split(" ", false)
	if words.is_empty():
		return false
	var cmd := words[0].to_lower()
	var rest: Array = []
	for i in range(1, words.size()): rest.append(words[i].to_lower())
	match cmd:
		"help", "?":
			log_line("Here: item <name> [drop|wear|fit] [common|uncommon|rare|legendary]  |  items <all|attachments|gear|head|body|shoulder|lower|feet|optic|muzzle|under|mag|stock> [drop]  |  bag clear|empty  |  nades inf|off|<n>  |  tracker [on|off|marks|map|bots|infected]")
			return false
		"item":
			var where := "bag"
			var r := -2
			var name_words: Array = []
			for w: String in rest:
				if w in ["drop", "ground"]: where = "ground"
				elif w in ["wear", "fit", "on"]: where = "on"
				elif w in ["common", "uncommon", "rare", "legendary"]: r = ["common", "uncommon", "rare", "legendary"].find(w)
				else: name_words.append(w)
			var id := InteriorItems.find_id(" ".join(name_words))
			if id == "":
				show_reply("No one item called '%s'. Ids: %s" % [" ".join(name_words), ", ".join(InteriorItems.ATTACHMENTS.keys() + InteriorItems.GEAR.keys())])
				return true
			if r >= 0 and r != eq_rarity:
				_eq_set_rarity(r)
			if where == "on":
				_eq_on(id)
			else:
				_eq_give([id], where)
			return true
		"items":
			var group := str(rest[0]) if not rest.is_empty() else "all"
			var where := "ground" if ("drop" in rest or "ground" in rest) else "bag"
			var ids: Array = []
			match group:
				"all", "everything": ids = InteriorItems.ATTACHMENTS.keys() + InteriorItems.GEAR.keys()
				"attachments", "attach": ids = InteriorItems.ATTACHMENTS.keys()
				"gear": ids = InteriorItems.GEAR.keys()
				_:
					if group in InteriorItems.SLOTS: ids = InteriorItems.gear_for(group)
					elif group in InteriorItems.MOUNTS: ids = InteriorItems.attachments_for(group)
			if ids.is_empty():
				show_reply("items all | attachments | gear | %s | %s  [drop]" % [" | ".join(InteriorItems.SLOTS), " | ".join(InteriorItems.MOUNTS)])
				return true
			_eq_give(ids, where)
			return true
		"bag":
			var what := str(rest[0]) if not rest.is_empty() else ""
			if what in ["clear", "empty"]: _eq_empty()
			elif what == "all": _eq_clear_all()
			else:
				var inv := InteriorInventory.current
				show_reply("Bag %d / %d  ·  bag clear | bag all (and what is worn and fitted)" % [inv.count() if inv != null else 0, InteriorItems.BAG_SIZE])
			return true
		"tracker", "esp", "maphack":
			var t := _tracker()
			var what := str(rest[0]) if not rest.is_empty() else ""
			if t == null or t.session() == null:
				show_reply("The tracker is for squad games.")
				return true
			match what:
				"on": _tracker_set(true)
				"off": _tracker_set(false)
				"marks": t.set_marks(not t.marks)
				"map", "radar": t.set_map(not t.map)
				"bots", "ai": t.bots = not t.bots
				"infected", "zombies": t.infected = not t.infected
				"": t.toggle()
				_: show_reply("tracker [on | off | marks | map | bots | infected]")
			tracker_changed()
			show_reply("Tracker: marks %s, map %s, AI %s, infected %s" % ["on" if t.marks else "off", "on" if t.map else "off", "on" if t.bots else "off", "on" if t.infected else "off"])
			return true
		"nades", "grenades":
			var what := str(rest[0]) if not rest.is_empty() else ""
			if what in ["inf", "infinite", "on"]: _set_infinite_grenades(true)
			elif what == "off": _set_infinite_grenades(false)
			elif what.is_valid_int(): _give_grenades(int(what))
			else: show_reply("nades inf | nades off | nades <n>  (now %d%s)" % [int(main.grenades.count) if main.get("grenades") != null else 0, ", infinite" if infinite_grenades else ""])
			return true
	return false

func _give_grenades(n: int) -> void:
	if main.get("grenades") != null and main.grenades != null:
		main.grenades.give(n)
		_say("Debug: %d grenades (hold 5 to cook, let go to throw)" % int(main.grenades.count))

# ---------------------------------------------------------------- lighting

func _lighting_tab(box: VBoxContainer) -> void:
	_section(box, "Camera")
	_slider(box, "exposure", "Exposure ×", .25, 6.0, 1.0, _set_exposure)
	_section(box, "Ambient")
	_check(box, "ambient_on", "Override ambient light", func(on: bool):
		_ambient_override = on
		var env := _environment()
		if env == null:
			return
		if on:
			_ambient_saved = env.ambient_light_energy
		elif _ambient_saved >= 0.0:
			env.ambient_light_energy = _ambient_saved)
	_slider(box, "ambient", "Ambient energy", 0.0, 4.0, 1.0, func(v: float): _ambient_energy = v)
	_section(box, "Lights")
	_slider(box, "moon", "Moon ×", 0.0, 6.0, 1.0, _set_moon)
	_slider(box, "fill", "Fill light (follows you)", 0.0, 6.0, 0.0, func(v: float):
		_fill.light_energy = v
		_fill.visible = v > .001)
	_check(box, "lamps", "Street lamps on", _set_lamps)
	_check(box, "fog", "Fog", func(on: bool):
		_fog_off = not on
		var env := _environment()
		if env != null and on and not _fog_saved.is_empty():
			env.fog_enabled = _fog_saved.fog
			env.volumetric_fog_enabled = _fog_saved.volumetric
			_fog_saved.clear())
	_buttons(box, [["Reset lighting", _reset_lighting]])
	_note(box, "Exposure is a camera multiplier on top of the scene's own grade. Street lamps off is what the alarm does.")

func _environment() -> Environment:
	var world := main.get_viewport().world_3d
	if world != null and world.environment != null:
		return world.environment
	for node in main.find_children("*", "WorldEnvironment", true, false):
		if (node as Node).get_viewport() == main.get_viewport():
			return (node as WorldEnvironment).environment
	return null

func _set_exposure(v: float) -> void:
	if _attributes == null:
		_attributes = player.camera.attributes as CameraAttributesPractical
		if _attributes == null:
			_attributes = CameraAttributesPractical.new()
			player.camera.attributes = _attributes
	_attributes.exposure_multiplier = v

func _moon_lights() -> Array[DirectionalLight3D]:
	var out: Array[DirectionalLight3D] = []
	for label in ["Moon", "SkyFill"]:
		var light := main.find_child(label, true, false) as DirectionalLight3D
		if light != null:
			out.append(light)
	return out

func _set_moon(v: float) -> void:
	_moon_scale = v
	for light in _moon_lights():
		if not _moon_base.has(light):
			_moon_base[light] = light.light_energy
		light.light_energy = _moon_base[light] * v

func _street_lamps() -> Array[Light3D]:
	var out: Array[Light3D] = []
	for node in main.find_children("Street lamp*", "Light3D", true, false):
		out.append(node as Light3D)
	return out

func _set_lamps(on: bool) -> void:
	for lamp in _street_lamps():
		if lamp.has_meta("shot_out"):
			continue
		lamp.visible = on
		if on and lamp.light_energy < .05:
			lamp.light_energy = float(lamp.get_meta("debug_energy", 1.0))
			if lamp.has_meta("base_energy"):
				lamp.set_meta("base_energy", lamp.light_energy)
		elif not on and lamp.light_energy >= .05:
			lamp.set_meta("debug_energy", lamp.light_energy)

func _reset_lighting() -> void:
	(_controls["exposure"] as HSlider).value = 1.0
	(_controls["ambient_on"] as CheckBox).button_pressed = false
	(_controls["ambient"] as HSlider).value = 1.0
	(_controls["moon"] as HSlider).value = 1.0
	(_controls["fill"] as HSlider).value = 0.0
	(_controls["fog"] as CheckBox).button_pressed = true

# ---------------------------------------------------------------- player

func _player_tab(box: VBoxContainer) -> void:
	_section(box, "Movement")
	_slider(box, "speed", "Speed ×", .25, 6.0, 1.0, func(v: float): player.debug_speed = v)
	_check(box, "noclip", "Noclip (fly: WASD, Space up, C down, Shift fast)", func(on: bool): player.noclip = on)
	_slider(box, "fov", "Field of view", 50.0, 110.0, float(player.get("_base_fov")), func(v: float): player.set("_base_fov", v), 1.0)
	if main.get("body") != null and main.body != null:
		_note(box, "0.33: no health bar. A blow bleeds until it clots or you bind it (stand still, hold H). Under 62 you start to limp; under 35 the limp is full and you cannot run until you are back over 45. Running empties the lungs in about 13 s. Falls over 2.5 m hurt. V shoves what is in arm's reach. Z / X lean. Space at a ledge up to chest height climbs it; a low thin wall is vaulted.", "solo")
	_section(box, "Game")
	_slider(box, "timescale", "Time scale", .1, 3.0, 1.0, func(v: float): Engine.time_scale = v)
	_check(box, "fps", "FPS counter", func(on: bool): main.fps_label.visible = on)
	# 0.81: everything drawn at once (the world ring off), for comparisons; the Stats page shows the ring's counts.
	_check(box, "stream_off", "Draw everything (the stream ring off)", func(on: bool):
		var sw = main.get("stream")
		if sw != null and is_instance_valid(sw): sw.set_enabled(not on))
	_buttons(box, [["Time scale 1", func(): (_controls["timescale"] as HSlider).value = 1.0], ["Slow (0.25)", func(): (_controls["timescale"] as HSlider).value = .25],
		["Fast (2)", func(): (_controls["timescale"] as HSlider).value = 2.0]])
	_section(box, "Teleport (the town)", "solo")
	_buttons(box, [["Living room", func(): _teleport(player.get("_spawn_position"), false)], ["Courtyard", func(): _teleport(Vector3(10.0, -2.75, 4.0))],
		["Street", func(): _teleport(Vector3(18.9, -2.75, 6.0))], ["Field road", func(): _teleport(Vector3(21.0, -2.75, 58.0))]], "solo")
	if story != null:
		_buttons(box, [["Hut yard", func(): _teleport(story.hut.call_spot())], ["Scarecrow", _to_scarecrow],
			["Canal bridge", func(): _teleport(C.at(-.5, C.FLOOR, C.BRIDGE_Z - 1.6))], ["Warren gate", func(): _teleport(W.at(-22.0, W.FLOOR, 9.5))]], "solo")
	# 0.21: the Nichols property. 0.22: the cellar, the tunnel. 0.23: the walled town's ways through.
	_buttons(box, [["Nichols gate", func(): _teleport(Vector3(-12.0, -2.75, -55.0))], ["Nichols foyer", func(): _teleport(NICHOLS.local(0.0, 2.0, .2))],
		["Nichols upstairs", func(): _teleport(NICHOLS.local(-6.5, 1.3, 4.6))], ["Nichols parlour", func(): _teleport(NICHOLS.local(-8.0, 3.0, .2))]], "solo")
	_buttons(box, [["Cellar door", func(): _teleport(NICHOLS.local(1.95, 7.4, .2))], ["Cellar", func(): _teleport(NICHOLS.local(-6.0, 14.0, -2.5))],
		["Tunnel", func(): _teleport(NICHOLS.local(2.6, 16.8, -3.4))], ["Cellar lights", _toggle_cellar_lights]], "solo")
	_buttons(box, [["Wall hole", func(): _teleport(Vector3(InteriorTownSiege.HOLE_X, -2.75, InteriorTownSiege.NORTH_Z - 2.0))],
		["Slum passage", func(): _teleport(Vector3(-20.5, -2.75, 18.1))],
		["Secret crawl", func(): _teleport(Vector3(InteriorTownSiege.SECRET_X + 1.9, -2.75, InteriorTownSiege.SOUTH_Z + 2.6))],
		["Hooded man to hole", _stranger_to_hole]], "solo")
	_note(box, "In a squad game the places are on the Places page.", "coop")
	_section(box, "Scene", "solo")
	_buttons(box, [["Restart", _restart]], "solo")

func _toggle_cellar_lights() -> void:
	var basement := get_tree().get_first_node_in_group("nichols_basement")
	if basement != null:
		basement.set_basement_lights(not basement.lights_on)

## Skips the gate scene: the hooded man waits at the hole in the north wall, as if the gate had been opened.
func _stranger_to_hole() -> void:
	var man := get_tree().get_first_node_in_group("stranger")
	if man != null and man.has_method("to_hole") and int(man.get("state")) in [InteriorStranger.State.AT_GATE,
			InteriorStranger.State.CUTSCENE, InteriorStranger.State.WALK_AWAY, InteriorStranger.State.POSTED]:
		man.to_hole()

func _to_scarecrow() -> void:
	if story.hut.crow_route.size() >= 3:
		_teleport(story.hut.crow_route[2])

## Puts the player on the floor under `at` (a ray from 1.2 m above it); `drop` false uses `at` as it is.
func _teleport(at: Vector3, drop := true) -> void:
	var target := at
	if drop:
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 8.0, player.collision_mask)
		query.exclude = [player.get_rid()]
		var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			target = (hit.position as Vector3) + Vector3.UP * .05
		else:
			target = at + Vector3.UP * .3
	player.reset_motion(target)

# ---------------------------------------------------------------- 0.49: missions (0.55: every mission; 0.71: back and forth)

## The Missions page's jumps by chapter: [heading, first stage, last stage, [[mission.JUMPS key, button], ...]], in the
## order the run goes. (The run timeline draws the same chapters.)
const MISSION_JUMPS := [
	["The canal and Store Road", 0, 4, [["dodong", "Dodong (start)"], ["escort", "Escort Dodong"], ["keys", "Dodong's house"],
		["ramp", "Floodwall ramp"], ["gate", "Old Salmonan gate"], ["storeroad", "Store Road"], ["mart", "Mart front"]]],
	["Olivar Family Mart", 5, 7, [["siege", "Mart siege"], ["office", "Office calls"], ["jonna", "Jonna talks"],
		["board", "Chapter board"]]],
	["The backstreets", 8, 9, [["backdoor", "Back door (key)"], ["backstreets", "Service gate"], ["arcade", "Avenida arcade"],
		["brickalley", "Brick alley"], ["school", "School gate"]]],
	["PILCST: up to the fifth floor", 10, 10, [["lobby", "Lobby"], ["floor2", "Second floor"], ["fireescape", "Fire escape"],
		["floor3", "Third floor"], ["floor4", "Fourth floor"], ["ladder", "Maintenance ladder"], ["duct", "Mechanical room"],
		["floor5", "Fifth floor"]]],
	["PILCST: the way out", 11, 15, [["teves", "Ma'am Teves"], ["horde", "The horde"], ["sneak", "Sneak past"],
		["firedoor", "Fire door (5F)"], ["blast", "After the blast"], ["room208", "Room 208"], ["field", "School field"],
		["heavyarm", "Heavy-arm"], ["heavykey", "Heavy-arm's key"], ["reargate", "Rear gate open"],
		["pilcstout", "Out (the board)"]]],
	["Outer Street", 16, 17, [["outerstreet", "The lane"], ["outerbus", "The bus"], ["outerplaza", "The plaza"],
		["outerterrace", "The terrace"], ["outerstation", "The concourse"], ["outerplatform", "The platform"],
		["outertunnel", "The tunnel"], ["outerriver", "The river road"], ["outermart", "The mart"], ["outerbridge", "The bridge"], ["outerbank", "The far bank"]]],
	["Davao Central Laboratory", 18, 18, [["hospital", "Outside"], ["hosplobby", "The lobby"], ["hospstairs", "Back stairwell"],
		["hosp2f", "Second floor"], ["berido", "Doctor Berido"], ["kitchen", "Kitchen ladder"], ["records", "Records room"],
		["hosp3f", "Third floor"], ["labdoor", "Lab door"], ["lab", "The laboratory"], ["lucky", "Doctor Lucky"], ["hosproof", "The roof"],
		["louie", "Doctor Louie"], ["ripdoor", "Louie's door"]]],
	["The Rip Room", 19, 19, [["riproom", "The houses"], ["ripstack", "The stack"], ["ripgallery", "The gallery"], ["rip2", "Yellow rooms"],
		["ripkey", "The key"], ["riphall", "Hallway of doors"], ["rip3", "The ballroom"], ["ripmez", "Ballroom gallery"], ["rip4", "Pastel rooms"],
		["ripdive", "Diving tower"], ["rip5", "The atrium"], ["riptop", "The top door"]]],
]
var _console: LineEdit
var _console_out: Label
var _mission_now: Label
var _jump_buttons := {}
var _go_buttons := {}
var _jump_names := {}

func _missions_tab(box: VBoxContainer) -> void:
	_section(box, "This mission", "coop")
	_buttons(box, [["Back a mission", func(): _coop("cmd:back"), "The mission before this one, from where it begins (the world is built again)."],
		["Restart this mission", func(): _coop("cmd:restart"), "This mission again from where it begins (the world is built again)."],
		["Complete objective", func(): _coop("cmd:complete"), "Completes it the way play would and puts the squad where the next one begins."],
		["Where am I?", func(): _coop("cmd:where")]], "coop")
	_recent_row = HBoxContainer.new()
	_recent_row.add_theme_constant_override("separation", 6)
	box.add_child(_recent_row)
	_mode(_recent_row, "coop")
	_note(box, "Start or join a co-op game (Multiplayer) for the missions.", "solo")
	_section(box, "Jump to a mission", "coop")
	_note(box, "Forward: everything on the way is finished the way play leaves it (doors, keys, gates, the board's loading, floors crossed, the blast) and any boss on the way is killed offscreen, his death setting off everything it does in play. Back (blue): the world is built again on every game in the squad (a few seconds; the connection stays) and the run goes forward to the place, so any boss from there on is alive again. Back to a boss in his own chapter (orange) revives him where he is. The squad goes too.", "coop")
	for chapter: Array in MISSION_JUMPS:
		_subheading(box, chapter[0], "coop")
		for e: Array in chapter[3]:
			_jump_names[str(e[0])] = str(e[1])
		_place_rows(box, chapter[3], func(place: String): _jump(place), _jump_buttons, "coop", "Missions")

func _jump(place: String) -> void:
	_remember("jump " + place)
	_coop("cmd:jump " + place)

## The last few jumps and teleports, as buttons above the chapters.
func _remember(command: String) -> void:
	_recent.erase(command)
	_recent.push_front(command)
	if _recent.size() > 5:
		_recent.resize(5)
	_draw_recent()

func _draw_recent() -> void:
	if _recent_row == null:
		return
	for c in _recent_row.get_children():
		c.queue_free()
	if _recent.is_empty():
		return
	_recent_row.add_child(SleepType.kicker("Last", 13, Color(SleepType.BONE, .5), 2))
	for command: String in _recent:
		var words := command.split(" ")
		var key := words[1] if words.size() > 1 else command
		var label: String = _jump_names.get(key, key) if words[0] == "jump" else "Go: %s" % key
		_recent_row.add_child(_button(label, func(): _coop("cmd:" + command), command))

## Rows of three buttons for places: [[key, button], ...]; a press hands `press` the key. Each is kept in `store`
## by its key (`_refresh_missions` marks and greys them), and goes into the finder.
func _place_rows(box: VBoxContainer, entries: Array, press: Callable, store: Dictionary, mode: String, page: String) -> void:
	var row: HBoxContainer = null
	for i in entries.size():
		if i % 4 == 0:
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			box.add_child(row)
			_mode(row, mode)
		var key: String = entries[i][0]
		var b := _button(entries[i][1], func(): press.call(key))
		row.add_child(b)
		store[key] = b
		_actions.append([str(entries[i][1]), func(): press.call(key), page, key, _heading])
	# (A short last row: its buttons as wide as the others.)
	if row != null:
		for j in (4 - entries.size() % 4) % 4:
			var gap := Control.new()
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(gap)

func _bring_squad() -> bool:
	return not _controls.has("coop_bring") or (_controls["coop_bring"] as CheckBox).button_pressed

func _mission() -> Node:
	var coop: Node = main.get("coop")
	return coop.mission if coop != null and coop.active and coop.mission != null else null

## The Missions and Places pages as the run stands: where it is, which missions are behind it (and how a jump there is
## made), which places are put away.
var _point := ""
func _refresh_missions() -> void:
	var m := _mission()
	if m != null:
		var chapter := _chapter_of(int(m.stage))
		_point = m.current_point()
		_objective.text = "Now: stage %d  ·  %s  ·  %s" % [m.stage, chapter, m.objective()]
	else:
		_point = ""
		_objective.text = "Start or join a co-op game first (Multiplayer) for the missions, the bosses and the places."
	_timeline.stage = int(m.stage) if m != null else -1
	_timeline.bosses = m.boss_states() if m != null else {}
	_timeline.queue_redraw()
	for key: String in _jump_buttons:
		var spec: Array = COOP_MISSION.JUMPS[key]
		var b: Button = _jump_buttons[key]
		var way: String = m.jump_way(key) if m != null else ""
		b.disabled = m == null
		b.set_meta("way", way)
		var tip := "jump %s  ·  stage %d: %s" % [key, int(spec[0]), spec[3]]
		match way:
			"rebuild": tip += "\nBack: the world is built again and the run goes forward to here (bosses from here on alive again)."
			"boss": tip += "\nBack in place: the boss is revived."
		if key == _point:
			tip += "\nThe run is here now."
		b.tooltip_text = tip
		# (Restyled only when it changes: a theme change relays the button out.)
		var look := way + ("*" if key == _point else "")
		if str(b.get_meta("look", "?")) == look:
			continue
		b.set_meta("look", look)
		b.remove_theme_color_override("font_color")
		b.remove_theme_stylebox_override("normal")
		if way == "rebuild":
			b.add_theme_color_override("font_color", SleepType.MOON)
		elif way == "boss":
			b.add_theme_color_override("font_color", SleepType.SODIUM)
		if key == _point:
			b.add_theme_stylebox_override("normal", _current_style())
	for key: String in _go_buttons:
		var why: String = m.place_closed(key) if m != null else "No co-op game"
		var b: Button = _go_buttons[key]
		var put_away := why == "put away behind the run"
		b.disabled = why != "" and not put_away
		b.tooltip_text = "go %s%s" % [key, "" if why == "" else "  ·  " + why]
		if str(b.get_meta("look", "?")) != str(put_away):
			b.set_meta("look", str(put_away))
			b.remove_theme_color_override("font_color")
			if put_away: b.add_theme_color_override("font_color", SleepType.MOON)
		if put_away:
			b.tooltip_text += "\nThe world is built again at the same mission point, nothing put away; no boss comes back."

var _current: StyleBoxFlat
func _current_style() -> StyleBoxFlat:
	if _current == null:
		_current = StyleBoxFlat.new()
		_current.bg_color = Color(.2, .12, .05, .97)
		_current.border_color = SleepType.SODIUM
		_current.set_border_width_all(2)
		_current.set_corner_radius_all(3)
		_current.content_margin_left = 9
		_current.content_margin_right = 9
		_current.content_margin_top = 4
		_current.content_margin_bottom = 4
	return _current

func _chapter_of(s: int) -> String:
	for ch: Array in MISSION_JUMPS:
		if s >= int(ch[1]) and s <= int(ch[2]):
			return str(ch[0])
	return "The run is over" if s >= COOP_MISSION.OVER else ""

func _timeline_picked(i: int) -> void:
	if i < 0 or i >= MISSION_JUMPS.size() or _mission() == null:
		return
	var first: String = (MISSION_JUMPS[i][3] as Array)[0][0]
	_jump(first)
	_refresh()

func _run_console() -> void:
	var text := _console.text.strip_edges()
	if text == "":
		return
	_console.text = ""
	_history.erase(text)
	_history.push_front(text)
	if _history.size() > 30:
		_history.resize(30)
	_history_i = -1
	_used()
	log_line("> " + text)
	# (0.80: the inventory's and the grenades' commands are this game's own; the rest go to the host.)
	if not _local_command(text):
		_coop("cmd:" + text)
	_refresh()

## 0.71: Up / Down walk the command history; Tab completes a command or a place.
func _console_keys(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_UP or key == KEY_DOWN:
		if _history.is_empty():
			return
		_history_i = clampi(_history_i + (1 if key == KEY_UP else -1), -1, _history.size() - 1)
		_console.text = "" if _history_i < 0 else str(_history[_history_i])
		_console.caret_column = _console.text.length()
		_console.accept_event()
	elif key == KEY_TAB:
		_complete()
		_console.accept_event()

const COMMANDS := ["help", "complete", "back", "restart", "jump", "go", "squad", "places", "stage", "point", "spawn", "berserker", "kill",
	"heal", "kits", "god", "give", "ammo", "bots", "tp", "where", "boss", "item", "items", "bag", "nades"]
func _complete() -> void:
	var words := _console.text.split(" ")
	var last := words[words.size() - 1].to_lower()
	var pool: Array = []
	if words.size() == 1:
		pool = COMMANDS
	elif words[0] in ["jump", "goto"]:
		pool = COOP_MISSION.JUMPS.keys()
	elif words[0] in ["go", "teleport"]:
		for pl: Array in COOP_MISSION.places():
			pool.append(str(pl[0]))
	elif words[0] == "boss":
		pool = ["heavy", "lucky"] if words.size() == 2 else ["revive", "kill", "hp", "freeze", "charge", "throw", "roar", "leap", "wall", "scream"]
	elif words[0] == "item":
		pool = InteriorItems.ATTACHMENTS.keys() + InteriorItems.GEAR.keys() if words.size() == 2 else ["drop", "wear", "fit", "common", "uncommon", "rare", "legendary"]
	elif words[0] == "items":
		pool = ["all", "attachments", "gear"] + InteriorItems.SLOTS + InteriorItems.MOUNTS if words.size() == 2 else ["drop"]
	elif words[0] == "bag":
		pool = ["clear", "all"]
	elif words[0] == "nades":
		pool = ["inf", "off"]
	var hits: Array = []
	for p in pool:
		if str(p).begins_with(last):
			hits.append(str(p))
	if hits.is_empty():
		return
	if hits.size() == 1:
		words[words.size() - 1] = hits[0]
		_console.text = " ".join(words) + " "
	else:
		show_reply("  ".join(hits.slice(0, 24)))
	_console.caret_column = _console.text.length()

## The host's answer to a command (session.notice passes it on while the menu is open).
func show_reply(text: String) -> void:
	log_line(text)

## 0.71: a line into the log at the foot (the newest at the bottom).
func log_line(text: String) -> void:
	for part in text.split("\n"):
		if part.strip_edges() != "":
			_log.append(part)
	if _log.size() > 40:
		_log = _log.slice(_log.size() - 40)
	_draw_log()

func _draw_log() -> void:
	if _log_box == null:
		return
	var n := _log_box.get_child_count()
	for i in n:
		var j := _log.size() - n + i
		(_log_box.get_child(i) as Label).text = str(_log[j]) if j >= 0 else ""

# ---------------------------------------------------------------- 0.71: bosses

func _bosses_tab(box: VBoxContainer) -> void:
	_note(box, "Start or join a co-op game (Multiplayer) for the bosses.", "solo")
	_note(box, "Kill: offscreen, everything his death sets off as in play (Heavy-arm's key on the ground, Doctor Lucky's flatline and the way to the roof). Revive: his fight back as the squad first meets it (Heavy-arm against the chained gate, the drums back; Doctor Lucky out of his pod). A mission jump back past a boss revives him; a map jump (Places) never does.", "coop")
	_boss_card(box, "heavy", "Heavy-arm", "PILCST: the field and the rear gate", "heavyarm",
		[["Charge", "charge"], ["Throw", "throw"], ["Roar", "roar"]])
	_boss_card(box, "lucky", "Doctor Lucky", "Davao Central Laboratory", "lucky",
		[["Leap", "leap"], ["Wall", "wall"], ["Scream", "scream"]])

func _boss_card(box: VBoxContainer, who: String, title: String, where: String, place: String, moves: Array) -> void:
	_heading = title
	var card := _card(box)
	_mode(card.get_parent() as Control, "coop")
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	card.add_child(top)
	top.add_child(SleepType.label(title, SleepType.serif(), 30, SleepType.BONE))
	var where_label := SleepType.kicker(where, 13, Color(SleepType.BONE, .5), 2)
	where_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	where_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(where_label)
	var status := SleepType.label("", SleepType.mono(), 15, SleepType.SODIUM)
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(status)
	var track := ColorRect.new()
	track.color = Color(SleepType.BONE, .1)
	track.custom_minimum_size.y = 6
	card.add_child(track)
	var fill := ColorRect.new()
	fill.color = SleepType.RUST
	fill.anchor_bottom = 1.0
	fill.anchor_right = 0.0
	track.add_child(fill)
	_buttons(card, [["Go to him", func(): _jump(place), "jump %s (back or forward as the run stands)" % place],
		["Revive", func(): _coop("cmd:boss %s revive" % who)], ["Kill (offscreen)", func(): _coop("cmd:boss %s kill" % who)],
		["Freeze / unfreeze", func(): _coop("cmd:boss %s freeze" % who)]])
	var hp_row: Array = [["Health 100%", func(): _coop("cmd:boss %s hp 100" % who)], ["50%", func(): _coop("cmd:boss %s hp 50" % who)],
		["10%", func(): _coop("cmd:boss %s hp 10" % who)]]
	for mv: Array in moves:
		hp_row.append([mv[0], func(): _coop("cmd:boss %s %s" % [who, mv[1]]), "Forces the move now"])
	_buttons(card, hp_row)
	var kill_row := card.get_child(card.get_child_count() - 2) as HBoxContainer
	((kill_row.get_child(2)) as Button).add_theme_color_override("font_color", Color(1.0, .55, .45))
	_boss_cards[who] = {"status": status, "fill": fill}

func _refresh_bosses() -> void:
	var m := _mission()
	var states: Dictionary = m.boss_states() if m != null else {}
	for who: String in _boss_cards:
		var card: Dictionary = _boss_cards[who]
		var st := ["none", 0.0, 0.0, false]
		if m != null and who == "heavy" and m.escape != null and m.escape.fight != null:
			var f = m.escape.fight
			st = [f.state, f.hp, f.max_hp, f.frozen]
		elif m != null and who == "lucky" and m.hospital != null:
			st = m.hospital.lucky_status()
		var word: String = str(states.get(who, "none"))
		var line := "Not met yet"
		if word == "dead":
			line = "Dead"
		elif str(st[0]) != "none":
			line = "%s  ·  %.0f / %.0f HP%s" % [str(st[0]), float(st[1]), float(st[2]), "  ·  frozen" if bool(st[3]) else ""]
		(card.status as Label).text = line
		(card.status as Label).add_theme_color_override("font_color", Color(SleepType.BONE, .5) if word != "alive" else SleepType.SODIUM)
		(card.fill as ColorRect).anchor_right = clampf(float(st[1]) / maxf(float(st[2]), 1.0), 0.0, 1.0) if word == "alive" else 0.0

# ---------------------------------------------------------------- 0.71: places (map jumps)

func _places_tab(box: VBoxContainer) -> void:
	_note(box, "Start or join a co-op game (Multiplayer) for the places; the solo town's are on the Player page.", "solo")
	_check(box, "coop_bring", "Bring the squad (the other players and the squad AI)", func(_on: bool): pass, "coop").set_pressed_no_signal(true)
	_buttons(box, [["Bring the squad to me", func(): _coop("cmd:squad")]], "coop")
	_note(box, "Map jumps: you, or the whole squad, moved without changing the mission; a boss stays as he is (a dead one stays dead). Places ahead of the run (the backstreets, the college, Outer Street, the hospital) are built or woken early. A place the run has put away behind it (blue) is reached by building the world again at the same mission point with nothing put away, for the rest of that game.", "coop")
	var groups: Array = []
	var items := {}
	for spot: Array in COOP_MISSION.places():
		var group: String = spot[2]
		if not items.has(group):
			groups.append(group)
			items[group] = []
		(items[group] as Array).append([spot[0], spot[1]])
	for group: String in groups:
		_subheading(box, group, "coop")
		_place_rows(box, items[group], func(key: String): _go(key), _go_buttons, "coop", "Places")
	_note(box, "Straight into a mission from the start: Interior.exe -- --coop-jump=mart  (also --coop-bots=2, --coop-mode=easy|normal|hard). Any mission by its command name (places lists them), or a stage 0-19.", "coop")

func _go(key: String) -> void:
	var line := "go %s%s" % [key, "" if _bring_squad() else " me"]
	_remember(line)
	_coop("cmd:" + line)

# ---------------------------------------------------------------- 0.71: the squad (0.55's health, 0.49's co-op)

func _squad_tab(box: VBoxContainer) -> void:
	_section(box, "Health")
	_check(box, "god", "Invulnerable: no damage of any kind (co-op: the whole squad)", _set_god)
	_buttons(box, [["Heal me", _heal_me], ["Heal the squad", _heal_squad], ["Hurt me 20", func(): _hurt_me(20)], ["To critical (30)", _to_critical]])
	_buttons(box, [["Healthkit +1 (me)", func(): _coop_health("kitme")], ["Healthkits: full (me)", func(): _coop_health("kitsme")],
		["Healthkits: full (squad)", func(): _coop_health("kitssquad")]], "coop")
	_note(box, "Invulnerable blocks everything: the infected, Heavy-arm, Doctor Lucky, grenades and fuel drums, falls, bleeding. In co-op the host's switch covers every player and the squad AI. Heal brings you back to full (and up again if you are down, in co-op); in single player it also stops the bleeding. Healthkits are co-op's (hold F on yourself, E on a teammate; up to %d each); in single player you bind wounds with H." % COOP_MISSION.MAX_KITS)
	_section(box, "The squad", "coop")
	_roster = SleepType.label("", SleepType.mono(), 14, SleepType.BONE)
	box.add_child(_roster)
	_mode(_roster, "coop")
	_buttons(box, [["Add AI squadmate", func(): _coop("add")], ["Fill squad with AI", func(): _coop("fill")], ["Remove AI", func(): _coop("remove")]], "coop")
	_buttons(box, [["Team: full ammo", func(): _coop("ammo")], ["Bring the squad to me", func(): _coop("cmd:squad")]], "coop")
	_note(box, "The squad AI follow the nearest player, cover them, give ground, reload, call things out and take orders from the voice menu (~ in a co-op game).", "coop")
	# 0.90: every player in the game, wherever they are (scripts/coop/tracker.gd).
	_section(box, "Tracker", "coop")
	_check(box, "tracker_marks", "Mark every player through walls (name, distance, health)", func(on: bool): _tracker().set_marks(on), "coop")
	_check(box, "tracker_map", "Radar of every player (fitted to the farthest)", func(on: bool): _tracker().set_map(on), "coop")
	_check(box, "tracker_bots", "AI players too", func(on: bool): _tracker().bots = on, "coop").set_pressed_no_signal(true)
	_check(box, "tracker_infected", "The infected on the radar", func(on: bool): _tracker().infected = on, "coop")
	_buttons(box, [["Tracker on", func(): _tracker_set(true)], ["Tracker off", func(): _tracker_set(false)]], "coop")
	_note(box, "F7 turns the tracker on and off in a squad game (once this menu has been opened); `tracker` in the command line too. It draws only what this computer already has: nothing is sent to the others.", "coop")

func _tracker() -> SquadTracker:
	return SquadTracker.of(main)

func _tracker_set(on: bool) -> void:
	var t := _tracker()
	if t == null: return
	t.marks = on
	t.map = on
	t._settled()

## The tracker was switched (here, F7 or the command line): the boxes follow.
func tracker_changed() -> void:
	var t := _tracker()
	if t == null: return
	for pair: Array in [["tracker_marks", t.marks], ["tracker_map", t.map], ["tracker_bots", t.bots], ["tracker_infected", t.infected]]:
		var c := _controls.get(pair[0]) as CheckBox
		if c != null: c.set_pressed_no_signal(bool(pair[1]))

func _refresh_roster() -> void:
	if _roster == null or not _coop_live():
		return
	var coop: Node = main.coop
	var lines: Array = []
	for id: int in coop.team:
		var p: Dictionary = coop.team[id]
		var hp := int(p.hp)
		var state := "down" if hp <= 0 else ("critical" if hp <= COOP_MISSION.CRITICAL_HP else "")
		lines.append("%-18s %4d HP  kits %d  kills %3d  %s" % [coop.display_name(id).substr(0, 18), hp, int(p.get("kits", 0)), int(p.get("kills", 0)), state])
	_roster.text = "\n".join(lines)

# ---------------------------------------------------------------- 0.71: the infected

func _infected_tab(box: VBoxContainer) -> void:
	_section(box, "The infected (co-op)", "coop")
	_buttons(box, [["1 ahead", func(): _coop("one")], ["5 round me", func(): _coop("five")], ["15 round me", func(): _coop("cmd:spawn 15")],
		["Berserker ahead", func(): _coop("cmd:berserker")], ["Kill all infected", func(): _coop("kill")]], "coop")
	_note(box, "They come from the run's own pools for where you are. Bosses are on the Bosses page.", "coop")
	if main.get("zombies") != null and main.zombies != null:
		# 0.28: the solo game's infected (scripts/zombies.gd).
		_section(box, "Zombies (single player)", "solo")
		_buttons(box, [["Spawn 1 ahead", func(): _spawn_zombies(0)], ["Spawn 5", func(): _spawn_zombies(5)], ["Spawn 15", func(): _spawn_zombies(15)]], "solo")
		_buttons(box, [["Kill all", main.zombies.kill_all], ["Clear bodies and blood", main.zombies.clear]], "solo")
		# 0.31: thirteen kinds (scripts/zombie.gd KINDS). One of each in an arc ahead, or one of a kind.
		_buttons(box, [["One of every kind", func():
			var made: int = main.zombies.spawn_every_kind()
			_say("Debug: %d kinds spawned ahead" % made)]], "solo")
		var kinds: Array = InteriorZombie.KINDS.keys()
		var row := []
		for kind: String in kinds:
			row.append([str((InteriorZombie.KINDS[kind] as Dictionary).label), func(): _spawn_kind(kind)])
			if row.size() == 4:
				_buttons(box, row, "solo")
				row = []
		if not row.is_empty():
			_buttons(box, row, "solo")
		_check(box, "zombies_passive", "They ignore me", _set_passive, "solo")
		_check(box, "zombies_slow", "Slow motion (a quarter speed)", _set_slow, "solo")
		_check(box, "senses_daylight", "They see in the dark (as before 0.33)", _set_daylight, "solo")
		_check(box, "senses", "Show light and sound (what they can see and hear of me)", _set_readout, "solo")
		_note(box, "0.33: they are blind in the dark. Out of the lamps, with the torch off, they see you only at arm's length, lose you in a couple of seconds and go quiet. They hear: running carries about 15 m, walking 7, crouching 3, a slow walk (hold Ctrl) under 2; a shot 55. A thrown thing or a breaking bulb draws them to where it landed. Shoot a lamp to put it out.", "solo")
	if story != null:
		_section(box, "The hut and the story", "solo")
		_buttons(box, [["Open the drawer", _open_drawer], ["Start the alarm", story.start_alarm]], "solo")
		_note(box, "The alarm: sirens over the town and fields, the street lamps die one by one. Objective: get home and close the door.", "solo")

func _set_passive(on: bool) -> void:
	main.zombies.passive = on
	if on:
		for zombie in main.zombies.alive():
			zombie.forget()

func _set_slow(on: bool) -> void:
	main.zombies.slow_motion = on

func _set_daylight(on: bool) -> void:
	main.senses.daylight = on

func _set_readout(on: bool) -> void:
	main.senses.readout = on

# ---------------------------------------------------------------- 0.71: stats

## 0.85: Survive the Night (host): pieces, materials, the chest, the night, a stress test. The live counts (infected,
## corpses, parts, blood, pickups, structures) are on the Stats page.
func _survive_tab(box: VBoxContainer) -> void:
	_note(box, "Start a Survive the Night game (Multiplayer, GAME: SURVIVE THE NIGHT) for these.", "solo")
	_section(box, "Wall pieces", "coop")
	var mine: Array = []
	for t in ["wall", "half", "corner", "low", "sandbag", "slotted", "palisade", "reinforced", "stone", "iron", "gate", "floor", "support", "stairs", "ladder", "sentry", "spikes", "floodlight"]:
		mine.append(["+5 %s" % t, func(): _coop("sv:walls %s 5 me" % t), "Adds five to your own pieces"])
	_buttons(box, mine.slice(0, 6), "coop")
	_buttons(box, mine.slice(6, 12), "coop")
	_buttons(box, mine.slice(12), "coop")
	_buttons(box, [["+10 of each to the squad", _survive_squad_pieces, "Every squad member, human and AI"],
		["Infinite pieces on / off", func(): _coop("sv:infinite"), "Placing takes nothing from anyone's pieces"]], "coop")
	_section(box, "Materials and the Ammo Chest", "coop")
	_buttons(box, [["+20 of every material", func(): _coop("sv:mats 20"), "To you and to the Materializer"],
		["Refill the Ammo Chest", func(): _coop("sv:chest")]], "coop")
	_section(box, "The night", "coop")
	_buttons(box, [["Skip to dusk", func(): _coop("sv:dusk"), "Starts the next wave now"], ["Skip to dawn", func(): _coop("sv:dawn"), "Ends the night; what is left of the wave falls"],
		["All infected down", func(): _coop("sv:clear")]], "coop")
	_buttons(box, [["Wave 2", func(): _coop("sv:wave 2")], ["Wave 3", func(): _coop("sv:wave 3")], ["Wave 5", func(): _coop("sv:wave 5")], ["Wave 6 (boss)", func(): _coop("sv:wave 6")],
		["Wave 9", func(): _coop("sv:wave 9")], ["Wave 10", func(): _coop("sv:wave 10")]], "coop")
	_section(box, "The wave's own", "coop")
	_buttons(box, [["Titan", func(): _coop("sv:titan"), "One 14 m ahead of you"], ["Doctor Lucky", func(): _coop("sv:lucky"), "14 m ahead of you"],
		["3 Armored", func(): _coop("sv:armored 3")], ["3 Jumpers", func(): _coop("sv:jumper 3")], ["Supply drop", func(): _coop("sv:drop"), "A crate comes down out past the walls"]], "coop")
	_buttons(box, [["3 Iron Helmets", func(): _coop("sv:iron 3")], ["3 Climbers", func(): _coop("sv:climber 3")], ["2 Chargers", func(): _coop("sv:charger 2")],
		["3 Burrowers", func(): _coop("sv:burrower 3")], ["3 Breakers", func(): _coop("sv:breaker 3")]], "coop")
	_buttons(box, [["Flyer swarm", func(): _coop("sv:swarm"), "16 m ahead of you"], ["Boss Flyer", func(): _coop("sv:bossflyer"), "14 m ahead of you"],
		["3 Shades", func(): _coop("sv:shade 3")], ["2 Hurlers", func(): _coop("sv:hurler 2")]], "coop")
	_section(box, "Stress test", "coop")
	_buttons(box, [["20 at once", func(): _coop("sv:stress 20")], ["40 at once", func(): _coop("sv:stress 40")], ["80 at once", func(): _coop("sv:stress 80")]], "coop")
	_note(box, "A night with this many infected on their feet at a time (the counts are on the Stats page).", "coop")

func _survive_squad_pieces() -> void:
	for t in ["wall", "half", "corner", "low", "sandbag", "slotted", "palisade", "reinforced", "stone", "iron", "gate", "floor", "support", "stairs", "ladder", "sentry", "spikes", "floodlight"]:
		_coop("sv:walls %s 10 squad" % t)

func _stats_tab(box: VBoxContainer) -> void:
	_section(box, "This frame")
	_stats = SleepType.label("", SleepType.mono(), 14, SleepType.BONE)
	box.add_child(_stats)
	_note(box, "Measured here, on this game (the host's counts for the run). The NOW standard's targets: PC median 144 fps or more and no frame over 25 ms; phones a steady 60 and no frame over 33 ms.")

func _refresh_stats() -> void:
	if _stats == null or not _pages["Stats"].visible:
		return
	var lines: Array = []
	lines.append("fps %d    process %.1f ms    physics %.1f ms" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	lines.append("draw calls %d    objects %d    primitives %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	lines.append("nodes %d    orphans %d    memory %.0f MB    video %.0f MB" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	lines.append("physics: active bodies %d    pairs %d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)])
	# 0.81: the world ring (scripts/stream_world.gd).
	var sw = main.get("stream")
	if sw != null and is_instance_valid(sw):
		var st: Dictionary = sw.stats()
		lines.append("stream ring %s    radius %.0f m    cells out %d of %d    things %d    %.0f µs a frame" % ["on" if st.enabled else "off", st.radius, st.out, st.cells, st.items, st.tick_us])
		lines.append("    " + "    ".join(PackedStringArray(st.zones)))
	var m := _mission()
	if m != null:
		lines.append("")
		lines.append("stage %d    point %s    infected %d    bodies %d    lying %d" % [m.stage, _point, m.enemies.size(), m.corpses.size(), m.victims.size()])
		lines.append("spawns waiting %d    unloading %s    put away %d    keep all %s" % [m._later.size(), str(m.unloading()), m.kept.size(), str(m.keep_all)])
		lines.append("chapters loaded %s" % str(main.coop.chapters_loaded.keys()))
		if m.has_method("survive_stats"):
			lines.append("")
			lines.append_array(m.survive_stats())
	_stats.text = "\n".join(lines)

# ---------------------------------------------------------------- co-op actions

func _coop(what: String) -> void:
	var coop: Node = main.coop
	if coop == null or not coop.active or coop.mission == null:
		_say("Debug: start or join a co-op game first")
		return
	var ahead := player.global_position - player.global_basis.z * 7.0
	if coop.multiplayer.is_server():
		coop_as(1, what, ahead)
	else:
		coop.debug_request.rpc_id(1, what, ahead)
		_say("Debug: sent to the host (%s)" % what)

## 0.49 (host): a debug action for squad member `id` (the host, or a client through session.debug_request).
## `ahead` is a spot seven metres in front of them.
func coop_as(id: int, what: String, ahead: Vector3) -> void:
	var coop: Node = main.coop
	if coop == null or not coop.active or not coop.team.has(id):
		return
	var m: Node = coop.mission
	# 0.49: the Missions page and the command line (mission.debug_command): the reply goes back to whoever asked.
	# 0.85: Survive the Night's page (mission survive_debug).
	if what.begins_with("sv:"):
		var said: String = m.survive_debug(id, what.trim_prefix("sv:")) if m.has_method("survive_debug") else "Debug: only in a Survive the Night game"
		if said != "":
			coop.personal(id, said)
		return
	if what.begins_with("cmd:"):
		# (0.78: `true`: a jump across chapters steps a stage a frame behind the jump screen.)
		var reply: String = m.debug_command(id, what.trim_prefix("cmd:"), true)
		if reply != "":
			coop.personal(id, reply)
		return
	var me: Dictionary = coop.team[id]
	match what:
		"add":
			coop.add_bot()
		"fill":
			coop.fill_bots()
		"remove":
			coop.remove_bot()
		"one":
			m.spawn(m.ground(ahead))
		"five":
			var made := 0
			for i in 5:
				if m.spawn_near(me):
					made += 1
			coop.personal(id, "Debug: %d infected" % made)
		"kill":
			for k in m.enemies.keys():
				var z = m.enemies[k]
				if z.has_meta("boss"):
					continue
				m.damage(id, k, "head", z.global_position + Vector3.UP * 1.5, (z.global_position - (me.pos as Vector3)).normalized(), 999.0, 120.0)
		"heal":
			for who in coop.team:
				coop.team[who].hp = COOP_MISSION.MAX_HP
				coop.team[who].kits = maxi(int(coop.team[who].kits), 3)
				coop.reward(who, "refill")
		"kits":
			for who in coop.team:
				coop.team[who].kits = m.MAX_KITS
		"kit":
			me.kits = mini(int(me.kits) + 1, m.MAX_KITS)
		"hurt":
			me.hp = maxi(1, int(me.hp) - 40)
		# 0.55: Player > Health (0.71: the Squad page).
		"healme", "healsquad":
			var who_all: Array = [id] if what == "healme" else coop.team.keys()
			for who: int in who_all:
				_coop_heal(coop, m, who)
			coop.personal(id, "Healed: you, full health" if what == "healme" else "Healed: the whole squad, full health")
			return
		"hurt20", "critical":
			if bool(coop.harmless) or bool(m.harmless):
				coop.personal(id, "Invulnerable: untick it (Squad > Health) to be hurt")
				return
			me.hp = maxi(1, int(me.hp) - 20) if what == "hurt20" else mini(int(me.hp), 30)
			coop.personal(id, "Hurt: %d HP" % int(me.hp))
			return
		"kitme", "kitsme", "kitssquad":
			var to_fill: Array = coop.team.keys() if what == "kitssquad" else [id]
			for who: int in to_fill:
				var p: Dictionary = coop.team[who]
				var want: int = mini(int(p.kits) + 1, m.MAX_KITS) if what == "kitme" else m.MAX_KITS
				while int(p.kits) < want:
					m.add_kit(p, "medium")
			coop.personal(id, ("Healthkits: %d (hold F to use one)" % int(me.kits)) if what != "kitssquad" else "Healthkits: everyone at %d" % m.MAX_KITS)
			return
		"ammo":
			for who in coop.team:
				coop.reward(who, "refill")
		"skip":
			var to: Vector3 = m.debug_skip()
			if to.is_finite():
				if id == 1: _teleport(to + Vector3.UP * .1)
				else: coop.debug_teleport.rpc_id(id, to + Vector3.UP * .1)
		"harmless":
			m.harmless = true
			coop.harmless = true
			coop.personal(id, "Invulnerable: the whole squad, no damage of any kind")
			return
		"harmful":
			m.harmless = false
			coop.harmless = false
			coop.personal(id, "Invulnerable off: the squad can be hurt again")
			return
	coop.personal(id, "Debug: squad %d, infected %d, objective %d" % [coop.team.size(), m.enemies.size(), m.stage])

# ---------------------------------------------------------------- 0.55: health (0.71: the Squad page)

func _coop_live() -> bool:
	var coop: Node = main.get("coop")
	return coop != null and coop.active and coop.mission != null

## Invulnerable on or off, single player and co-op at once (whichever is being played; `_keep_god` holds it).
func _set_god(on: bool) -> void:
	god = on
	if main.get("zombies") != null and main.zombies != null:
		main.zombies.invulnerable = on
	if on and main.get("body") != null and main.body != null:
		main.body.bleeding = 0.0
	if _coop_live():
		_coop("harmless" if on else "harmful")
	else:
		_say("Invulnerable: no damage of any kind" if on else "Invulnerable off")

## Every frame: while the box is ticked it stays so (a co-op game started or hosted after ticking it, the single-player
## director remade by a restart). The host decides for the whole squad.
func _keep_god() -> void:
	if not god:
		return
	if main.get("zombies") != null and main.zombies != null and not main.zombies.invulnerable:
		main.zombies.invulnerable = true
	if main.get("body") != null and main.body != null and main.body.bleeding > 0.0:
		main.body.bleeding = 0.0
	if _coop_live() and main.coop.multiplayer.is_server() and not (bool(main.coop.harmless) and bool(main.coop.mission.harmless)):
		main.coop.harmless = true
		main.coop.mission.harmless = true

## Co-op (host): `who` back to full, up again if down, any patch-up on them ended.
func _coop_heal(coop: Node, m: Node, who: int) -> void:
	if not coop.team.has(who):
		return
	m._end_heal(who)
	coop.team[who].hp = COOP_MISSION.MAX_HP
	coop.team[who].held = false
	coop.team[who].heal_t = -1.0

func _heal_me() -> void:
	if _coop_live():
		_coop("healme")
		return
	_solo_heal()

func _heal_squad() -> void:
	if _coop_live():
		_coop("healsquad")
		return
	_solo_heal()

## Single player: full health, the bleeding stopped, rest's ceiling back to full.
func _solo_heal() -> void:
	if main.get("body") != null and main.body != null:
		main.body.heal()
	elif main.get("zombies") != null and main.zombies != null:
		main.zombies.health = 100.0
	_say("Healed: 100")

func _hurt_me(amount: int) -> void:
	if _coop_live():
		_coop("hurt20")
		return
	if main.get("zombies") == null or main.zombies == null:
		return
	if main.zombies.invulnerable:
		_say("Invulnerable: untick it to be hurt")
		return
	main.zombies.hurt_player(float(amount), player.global_position + player.global_basis.x)

func _to_critical() -> void:
	if _coop_live():
		_coop("critical")
		return
	if main.get("zombies") == null or main.zombies == null:
		return
	if main.zombies.invulnerable:
		_say("Invulnerable: untick it to be hurt")
		return
	main.zombies.hurt_player(maxf(1.0, main.zombies.health - 30.0), player.global_position + player.global_basis.x)

## Healthkits belong to co-op (single player binds wounds with H).
func _coop_health(what: String) -> void:
	if not _coop_live():
		_say("Healthkits are co-op's: in single player, stand still and hold H to bind a wound")
		return
	_coop(what)

func _spawn_zombies(count: int) -> void:
	var made := 0
	if count <= 0:
		made = 1 if main.zombies.spawn_ahead() != null else 0
	else:
		made = main.zombies.spawn_around(count)
	_say("Debug: %d infected spawned (%d alive)" % [made, main.zombies.alive().size()])

func _spawn_kind(kind: String) -> void:
	var zombie: InteriorZombie = main.zombies.spawn_ahead(8.0, kind)
	_say("Debug: %s" % (str((InteriorZombie.KINDS[kind] as Dictionary).label) if zombie != null else "no room to spawn"))

func _open_drawer() -> void:
	story.debug_give_key()
	if not story.hut.drawer_open:
		story.hut.use("drawer")

func _restart() -> void:
	Engine.time_scale = 1.0
	main._restart()

# ---------------------------------------------------------------- per frame

func _refresh() -> void:
	var coop := _coop_live()
	for pair: Array in _modes:
		var node = pair[0]
		if is_instance_valid(node):
			(node as Control).visible = coop if str(pair[1]) == "coop" else not coop
	if _controls.has("lamps"):
		var lit := false
		for lamp in _street_lamps():
			lit = lit or (lamp.visible and lamp.light_energy > .05)
		(_controls["lamps"] as CheckBox).set_pressed_no_signal(lit)
	if _controls.has("fog"):
		(_controls["fog"] as CheckBox).set_pressed_no_signal(not _fog_off)
	if _controls.has("fps"):
		(_controls["fps"] as CheckBox).set_pressed_no_signal(main.fps_label.visible)
	if _controls.has("noclip"):
		(_controls["noclip"] as CheckBox).set_pressed_no_signal(player.noclip)
	if _controls.has("zombies_passive"):
		(_controls["zombies_passive"] as CheckBox).set_pressed_no_signal(main.zombies.passive)
		if _controls.has("zombies_slow"):
			(_controls["zombies_slow"] as CheckBox).set_pressed_no_signal(main.zombies.slow_motion)
	if _controls.has("god"):
		(_controls["god"] as CheckBox).set_pressed_no_signal(god)
	if story != null and _controls.has("infinite"):
		(_controls["infinite"] as CheckBox).set_pressed_no_signal(story.gun.infinite_ammo)
	if _controls.has("nades_infinite"):
		(_controls["nades_infinite"] as CheckBox).set_pressed_no_signal(infinite_grenades)
	_refresh_equipment()
	_refresh_missions()
	_refresh_bosses()
	_refresh_roster()
	_refresh_stats()
	_update_info()

func _update_info() -> void:
	var p := player.global_position
	var text := "fps %d   ·   at %.1f, %.1f, %.1f" % [Engine.get_frames_per_second(), p.x, p.y, p.z]
	if story != null:
		var gun := story.gun
		text += "   ·   %s %s" % [gun.weapon_name(), ("%d + %d" % [gun.loaded(), gun.reserve]) if gun.has_weapon(gun.weapon) else "none"]
	if _coop_live():
		var m: Node = main.coop.mission
		text += "   ·   squad %d (%d AI)   ·   infected %d   ·   bodies %d" % [main.coop.team.size(),
				main.coop.team.size() - main.coop.humans(), m.enemies.size(), m.corpses.size()]
	elif main.get("zombies") != null and main.zombies != null:
		text += "   ·   infected %d   ·   health %d" % [main.zombies.alive().size(), int(main.zombies.health)]
	_info.text = text

func _process(delta: float) -> void:
	_poll_sequence()
	_keep_god()
	_keep_toggles()
	_eq_tick()
	var env := _environment()
	if env != null:
		if _ambient_override:
			env.ambient_light_energy = _ambient_energy
		if _fog_off:
			if _fog_saved.is_empty():
				_fog_saved = {"fog": env.fog_enabled, "volumetric": env.volumetric_fog_enabled}
			env.fog_enabled = false
			env.volumetric_fog_enabled = false
	if _fill.visible and _fill.is_inside_tree():
		var camera := main.get_viewport().get_camera_3d()
		if camera != null:
			_fill.global_position = camera.global_position + Vector3.UP * .4
	if open:
		_info_timer -= delta
		if _info_timer <= 0.0:
			_info_timer = .25
			_update_info()
			_refresh_bosses()
			_refresh_roster()
			_refresh_stats()
			_refresh_missions()
			_refresh_equipment()

## 0.80: Infinite grenades held while it is ticked (the grenades are remade by a rewind).
func _keep_toggles() -> void:
	var nades = main.get("grenades")
	if nades != null and is_instance_valid(nades) and bool(nades.infinite) != infinite_grenades:
		nades.infinite = infinite_grenades

# ---------------------------------------------------------------- 0.71: the run timeline

## The run's chapters across the window, one block each: the ones behind filled, the one the run is in lit sodium with
## a mark where the stage stands, the ones ahead outlined; a rust diamond for each boss (hollow once he is dead). A
## click on a chapter jumps to where it starts.
class Timeline extends Control:
	signal picked(chapter: int)
	var stage := -1
	var bosses := {}
	## The chapters ([heading, first stage, last stage, ...]: the menu's MISSION_JUMPS), set when it is made.
	var CH: Array = []
	const BOSS_AT := {"heavy": [4, .92], "lucky": [6, .7]}

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip_text = "The run: click a chapter to jump to where it starts."

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var w := size.x / float(CH.size())
			picked.emit(clampi(int((event as InputEventMouseButton).position.x / w), 0, CH.size() - 1))

	func _draw() -> void:
		var n := CH.size()
		var w := size.x / float(n)
		var font := SleepType.street(1)
		for i in n:
			var ch: Array = CH[i]
			var r := Rect2(i * w + 2.0, 2.0, w - 4.0, size.y - 4.0)
			var first := int(ch[1])
			var last := int(ch[2])
			var behind := stage > last
			var here := stage >= first and stage <= last
			if behind:
				draw_rect(r, Color(SleepType.BONE, .12))
			elif here:
				draw_rect(r, Color(SleepType.SODIUM, .2))
				var k := (float(stage - first) + .5) / float(last - first + 1)
				var x := r.position.x + r.size.x * k
				draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), SleepType.SODIUM, 3.0)
			draw_rect(r, Color(SleepType.SODIUM, .9) if here else Color(SleepType.BONE, .22), false, 1.0)
			var words := str(ch[0]).to_upper()
			draw_string(font, Vector2(r.position.x + 7.0, r.position.y + r.size.y * .5 + 6.0), words, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12.0, 13,
					SleepType.BONE if here else Color(SleepType.BONE, .55 if behind else .4))
		for who: String in BOSS_AT:
			var at: Array = BOSS_AT[who]
			var c := Vector2((float(at[0]) + float(at[1])) * w, size.y - 7.0)
			var pts := PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5), c + Vector2(-5, 0)])
			if str(bosses.get(who, "none")) == "dead":
				pts.append(pts[0])
				draw_polyline(pts, SleepType.RUST, 1.5)
			else:
				draw_colored_polygon(pts, SleepType.RUST)
