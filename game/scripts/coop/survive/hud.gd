extends Control
## Survive the Night (0.85): this player's screen and hands for the mode (every peer).
## - the time until dawn at the top during the night (and the night's number);
## - the squad and their votes at the top right in daylight, with the Vote to Start Wave button;
## - build mode: the piece, how many are left, its keys and what is wrong where it points, a see-through preview of its
##   exact shape on the slot it snaps to (held while the aim stays near), placed with a click;
## - the Materializer's page; the first daylight's lessons, one at a time, each when it is wanted; markers on the two
##   stations the first morning and on a breach; the cues for dusk, the first contact, a breach and dawn.
## Every key shown is the one bound now (`key`).

const BuildScript := preload("res://scripts/coop/survive/build.gd")
const ExtrasHud := preload("res://scripts/coop/survive/extras_hud.gd")
## 0.88: cards, omens, streak, salvage, call-ins (not in PvP: it has no extras).
var ex
var survive
var session
var main
var building := false
var piece := "wall"
var rot := 0
var _stick := {}
var _slot := {}
var _why := ""
var _refused := ""
var _refused_t := 0.0
var _ghost: MeshInstance3D
var _aim_piece := -1
var _aim_hit := Vector3.ZERO
var _timer: Label
var _night_word: Label
var _squad: VBoxContainer
var _squad_panel: PanelContainer
var _vote_btn: Button
var _build_panel: PanelContainer
var _build_name: Label
var _build_keys: Label
var _build_why: Label
var _banner: Label
var _banner_t := 0.0
var _flash: ColorRect
var _flash_t := 0.0
var _flash_col := Color.BLACK
var _lesson: Label
var _lesson_key := ""
var _lessons_done := {}
var _lesson_t := 0.0
var _markers: Array = []        # [world pos, words, colour, until (s)]
var live_markers: Array = []     # 0.86: this frame's own (the supply drops, the Titan, Doctor Lucky): filled every frame
var _maker: PanelContainer
var _maker_body: VBoxContainer
var _t := 0.0
var _placed := 0
var _placed_climb := false
var _rotated := false
var _audio: AudioStreamPlayer
var _vote_sent := false
# 0.87: the build bar (the group's pieces and how many of each), the preview in parts (a stair tower, a long ladder),
# taking a piece down (hold), stairs that turn to the wall by themselves until R is pressed, pings, the dawn report.
var _ghosts: Array = []          # MeshInstance3D: the preview's parts (the first is `_ghost`)
var _auto := true
var _remove_t := 0.0
var _remove_id := -1
var _remove_sent := -1
var _bar: PanelContainer
var _bar_tabs: HBoxContainer
var _bar_row: HBoxContainer
var _bar_sig := ""
var _report: PanelContainer
var _report_body: VBoxContainer
var _report_t := 0.0
var _pings := {}                 # player id -> the marker (an entry of `_markers`)
const REMOVE_HOLD := .45

static func key(action: String) -> String:
	if not InputMap.has_action(action): return "?"
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var k := e as InputEventKey
			var code: int = k.keycode
			if k.physical_keycode != 0: code = DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
			return OS.get_keycode_string(code)
		if e is InputEventMouseButton:
			return {MOUSE_BUTTON_LEFT: "Left click", MOUSE_BUTTON_RIGHT: "Right click", MOUSE_BUTTON_MIDDLE: "Middle click",
				MOUSE_BUTTON_WHEEL_UP: "Wheel up", MOUSE_BUTTON_WHEEL_DOWN: "Wheel down"}.get((e as InputEventMouseButton).button_index, "Mouse")
	return "?"

## The piece keys as one: "Mouse wheel" when both turn the wheel (else their keys).
static func wheel() -> String:
	var a := key_mouse("build_prev")
	var b := key_mouse("build_next")
	if a.begins_with("Wheel") and b.begins_with("Wheel"): return "Mouse wheel"
	return "%s / %s" % [key("build_prev"), key("build_next")]

## Like `key`, a mouse button first when the action has one.
static func key_mouse(action: String) -> String:
	if not InputMap.has_action(action): return "?"
	for e in InputMap.action_get_events(action):
		if e is InputEventMouseButton:
			return {MOUSE_BUTTON_WHEEL_UP: "Wheel up", MOUSE_BUTTON_WHEEL_DOWN: "Wheel down"}.get((e as InputEventMouseButton).button_index, "Mouse")
	return key(action)

static func _bind(action: String, keys: Array, buttons: Array = []) -> void:
	if InputMap.has_action(action): return
	InputMap.add_action(action)
	for code in keys:
		var e := InputEventKey.new()
		e.physical_keycode = code
		InputMap.action_add_event(action, e)
	for b in buttons:
		var m := InputEventMouseButton.new()
		m.button_index = b
		InputMap.action_add_event(action, m)

func setup(owner) -> void:
	survive = owner
	session = owner.session
	main = session.main
	name = "SurviveHud"
	# (Anchors and offsets both: anchors alone left it a point in the corner, and everything centred on that.)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bind("build_mode", [KEY_N])
	_bind("build_rotate", [KEY_R])
	_bind("build_next", [KEY_BRACKETRIGHT], [MOUSE_BUTTON_WHEEL_DOWN])
	_bind("build_prev", [KEY_BRACKETLEFT], [MOUSE_BUTTON_WHEEL_UP])
	_bind("vote", [KEY_V])
	# 0.87: the next group of pieces (Tab), taking a piece down (hold the right button), a ping (middle click).
	_bind("build_group", [KEY_TAB])
	_bind("build_remove", [], [MOUSE_BUTTON_RIGHT])
	_bind("ping", [], [MOUSE_BUTTON_MIDDLE])
	_build_ui()
	_ghost = _ghost_part()
	_ghosts.append(_ghost)
	_audio = AudioStreamPlayer.new()
	add_child(_audio)
	if survive.extras != null:
		ex = ExtrasHud.new()
		add_child(ex)
		ex.setup(self)
	# The first morning: both stations marked for a while.
	var until := 20.0
	_markers.append([survive.stations.chest_at() + Vector3.UP * 1.0, "Ammo Chest", survive.stations.BLUE, until])
	_markers.append([survive.stations.maker_at() + Vector3.UP * 1.4, "Materializer", survive.stations.AMBER, until])

func _ghost_part() -> MeshInstance3D:
	var g := MeshInstance3D.new()
	g.name = "Build preview"
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visible = false
	survive.add_child(g)
	return g

## 0.87: the preview drawn in parts: [[mesh kind, transform], ...] (build.gd `draws`) in one material.
func _show_ghost(parts: Array, mat: Material) -> void:
	while _ghosts.size() < parts.size(): _ghosts.append(_ghost_part())
	for n in _ghosts.size():
		var g: MeshInstance3D = _ghosts[n]
		if n >= parts.size():
			g.visible = false
			continue
		g.mesh = survive.structures.meshes.get("%s|0" % parts[n][0])
		g.material_override = mat
		g.global_transform = parts[n][1]
		g.visible = true

func _hide_ghost() -> void:
	for g: MeshInstance3D in _ghosts: g.visible = false

func _label(words: String, font: Font, size: int, colour := SleepType.BONE) -> Label:
	var l := SleepType.label(words, font, size, colour)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, .8))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _build_ui() -> void:
	# The time until dawn.
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.offset_left = -160
	top.offset_right = 160
	top.offset_top = 14
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_night_word = _label("", SleepType.street(3), 15, SleepType.MOON)
	_night_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_night_word)
	_timer = _label("", SleepType.mono(2), 30, SleepType.BONE)
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_timer)
	# The squad and their votes.
	_squad_panel = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(.02, .02, .025, .58)
	st.border_color = Color(SleepType.SODIUM, .55)
	st.border_width_top = 2
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 10
	st.content_margin_bottom = 12
	_squad_panel.add_theme_stylebox_override("panel", st)
	_squad_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_squad_panel.offset_left = -330
	_squad_panel.offset_right = -48
	_squad_panel.offset_top = 26
	add_child(_squad_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	_squad_panel.add_child(col)
	_squad = VBoxContainer.new()
	_squad.add_theme_constant_override("separation", 3)
	col.add_child(_squad)
	_vote_btn = Button.new()
	_vote_btn.focus_mode = Control.FOCUS_NONE
	SleepType.style(_vote_btn, SleepType.street(2), 15)
	_vote_btn.pressed.connect(_toggle_vote)
	col.add_child(_vote_btn)
	# Build mode.
	_build_panel = PanelContainer.new()
	_build_panel.add_theme_stylebox_override("panel", st.duplicate())
	_build_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_build_panel.offset_left = -500
	_build_panel.offset_right = -48
	_build_panel.offset_top = -150
	_build_panel.offset_bottom = -64
	_build_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_panel.visible = false
	add_child(_build_panel)
	var bcol := VBoxContainer.new()
	bcol.add_theme_constant_override("separation", 3)
	_build_panel.add_child(bcol)
	_build_name = _label("", SleepType.street(2), 18, SleepType.SODIUM)
	bcol.add_child(_build_name)
	_build_keys = _label("", SleepType.text(500), 13, Color(SleepType.BONE, .8))
	bcol.add_child(_build_keys)
	_build_why = _label("", SleepType.text(600), 14, Color(.6, .85, 1.0))
	bcol.add_child(_build_why)
	# 0.87: the build bar, bottom middle: the three groups, the group's pieces with how many of each.
	_bar = PanelContainer.new()
	var bs := st.duplicate() as StyleBoxFlat
	bs.content_margin_top = 8
	bs.content_margin_bottom = 8
	_bar.add_theme_stylebox_override("panel", bs)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.offset_left = -500
	_bar.offset_right = 500
	_bar.offset_top = -190
	_bar.offset_bottom = -22
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.visible = false
	add_child(_bar)
	var bar_col := VBoxContainer.new()
	bar_col.add_theme_constant_override("separation", 6)
	bar_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(bar_col)
	_bar_tabs = HBoxContainer.new()
	_bar_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar_tabs.add_theme_constant_override("separation", 22)
	_bar_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_col.add_child(_bar_tabs)
	_bar_row = HBoxContainer.new()
	_bar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar_row.add_theme_constant_override("separation", 6)
	_bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_col.add_child(_bar_row)
	# The piece, what placing it does and the keys live in the bar too (0.85's panel at the right overlapped it).
	for l: Label in [_build_name, _build_why]:
		l.get_parent().remove_child(l)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar_col.add_child(_build_name)
	bar_col.move_child(_build_name, 0)
	bar_col.add_child(_build_why)
	bar_col.move_child(_build_why, 1)
	_build_keys.get_parent().remove_child(_build_keys)
	_build_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar_col.add_child(_build_keys)
	_build_panel.queue_free()
	_build_panel = _bar
	# 0.87: the dawn report (left of the middle, under the banner; not in the way of the gun).
	_report = PanelContainer.new()
	_report.add_theme_stylebox_override("panel", st.duplicate())
	_report.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_report.offset_left = 48
	_report.offset_right = 430
	_report.offset_top = -150
	_report.offset_bottom = -150
	_report.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_report.visible = false
	add_child(_report)
	_report_body = VBoxContainer.new()
	_report_body.add_theme_constant_override("separation", 4)
	_report_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_report.add_child(_report_body)
	# Cues and lessons.
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(0, 0, 0, 0)
	add_child(_flash)
	_banner = _label("", SleepType.street(6), 46, SleepType.BONE)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -400
	_banner.offset_right = 400
	_banner.offset_top = 120
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.modulate.a = 0.0
	add_child(_banner)
	_lesson = _label("", SleepType.text(500), 16, Color(.9, .88, .82))
	_lesson.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_lesson.offset_left = -440
	_lesson.offset_right = 440
	_lesson.offset_top = -204
	_lesson.offset_bottom = -170
	_lesson.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lesson.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lesson.modulate.a = 0.0
	add_child(_lesson)
	if main.mobile: _touch_buttons()

## Phones: round buttons at the right edge for building (the rest is the shooter layout: scripts/mobile_controls.gd).
var _touch_build: Array = []
var _touch_remove := false
func _touch_buttons() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	col.offset_left = -84
	col.offset_right = -14
	col.offset_top = -250
	col.offset_bottom = 250
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	for spec in [["BUILD", func(): _set_building(not building), false], ["TURN", func():
			rot = (rot + 1) % 4
			_stick = {}
			_auto = false
			_rotated = true, true], ["◀", func(): _cycle(-1), true], ["▶", func(): _cycle(1), true], ["PLACE", _place, true],
			["REMOVE", func(): _touch_remove = not _touch_remove, true], ["PING", _ping_now, false]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(64, 64)
		b.focus_mode = Control.FOCUS_NONE
		var round := StyleBoxFlat.new()
		round.bg_color = Color(.04, .04, .05, .55)
		round.border_color = Color(SleepType.SODIUM, .6)
		round.set_border_width_all(2)
		round.set_corner_radius_all(32)
		b.add_theme_stylebox_override("normal", round)
		b.add_theme_stylebox_override("pressed", round)
		b.add_theme_stylebox_override("hover", round)
		SleepType.style(b, SleepType.street(1), 15)
		b.pressed.connect(spec[1])
		col.add_child(b)
		if bool(spec[2]):
			_touch_build.append(b)
			b.visible = false
	# 0.88: the board, and (not in PvP) the cards and the call-ins, across the top left.
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	top.offset_left = 28
	top.offset_top = 84
	top.add_theme_constant_override("separation", 8)
	add_child(top)
	var list: Array = [["BOARD", func() -> void:
		_tab = not _tab
		_tab_down = _t - 1.0]]
	if survive.extras != null:
		list.append(["CARDS", func() -> void: ex._touch(KEY_K)])
		for i in 3: list.append([["SHELLS", "SURGEON", "DRIVE"][i], func() -> void: ex._touch(KEY_6 + i)])
	for spec in list:
		var b2 := Button.new()
		b2.text = spec[0]
		b2.custom_minimum_size = Vector2(62, 62)
		b2.focus_mode = Control.FOCUS_NONE
		var round2 := StyleBoxFlat.new()
		round2.bg_color = Color(.04, .04, .05, .5)
		round2.border_color = Color(SleepType.SODIUM, .5)
		round2.set_border_width_all(2)
		round2.set_corner_radius_all(31)
		for st in ["normal", "pressed", "hover"]: b2.add_theme_stylebox_override(st, round2)
		SleepType.style(b2, SleepType.street(0), 12)
		b2.pressed.connect(spec[1])
		top.add_child(b2)

# ---------------------------------------------------------------- keys

func blocking() -> bool: return (_maker != null and _maker.visible) or (ex != null and ex.open())

func _input(event: InputEvent) -> void:
	if not session.active or survive.stage >= survive.OVER: return
	if ex != null and ex.open():
		if event is InputEventKey and ex.key(event): get_viewport().set_input_as_handled()
		return
	if blocking():
		if event is InputEventKey and event.pressed and not event.echo and ((event as InputEventKey).keycode == KEY_ESCAPE or event.is_action("hold")):
			get_viewport().set_input_as_handled()
			close_maker()
		return
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_TAB and not session._inventory_open():
		get_viewport().set_input_as_handled()
		if event.pressed and not event.is_echo():
			_tab_down = _t
			_tab = true
		elif not event.pressed:
			if _tab and building and _t - _tab_down < .2: _choose(BuildScript.GROUPS[(_group_of(piece) + 1) % BuildScript.GROUPS.size()][1][0])
			_tab = false
		return
	if session.local_menu or session.chatting or session._debug_open() or session._inventory_open(): return
	var p: Dictionary = session.team.get(session.local_id(), {})
	if p.is_empty() or int(p.hp) <= 0:
		if building: _set_building(false)
		return
	if ex != null and ex.key(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("build_mode") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_set_building(not building)
		return
	if event.is_action_pressed("vote") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_toggle_vote()
		return
	if event.is_action_pressed("ping") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_ping_now()
		return
	if not building: return
	if event.is_action("build_remove"):
		# (Held, read each frame: `_remove_tick`. The sights stay down in build mode.)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("build_rotate") and not event.is_echo():
		get_viewport().set_input_as_handled()
		rot = (rot + 1) % 4
		_stick = {}
		_rotated = true
		_auto = false
	elif event.is_action_pressed("build_next"):
		get_viewport().set_input_as_handled()
		_cycle(1)
	elif event.is_action_pressed("build_prev"):
		get_viewport().set_input_as_handled()
		_cycle(-1)
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode >= KEY_1 and (event as InputEventKey).keycode <= KEY_9:
		get_viewport().set_input_as_handled()
		var n: int = (event as InputEventKey).keycode - KEY_1
		var in_group: Array = BuildScript.GROUPS[_group_of(piece)][1]
		if n < in_group.size(): _choose(in_group[n])
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if event.pressed: _place()
	elif event.is_action_pressed("pause"):
		_set_building(false)

# ---------------------------------------------------------------- 0.88: the board (TAB held)

var _tab := false
var _tab_down := -10.0
var _board: PanelContainer
var _board_box: VBoxContainer
var _board_wait := 0.0
func _board_tick(delta: float) -> void:
	var on: bool = _tab and (not building or _t - _tab_down > .2) and survive.stage < survive.OVER and not session.local_menu
	if on and _board == null:
		_board = PanelContainer.new()
		_board.add_theme_stylebox_override("panel", SleepType.panel(30, 22, 2))
		_board.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_board.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_board.grow_vertical = Control.GROW_DIRECTION_BOTH
		_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_board_box = VBoxContainer.new()
		_board_box.add_theme_constant_override("separation", 8)
		_board.add_child(_board_box)
		add_child(_board)
	if _board == null: return
	_board.visible = on
	if not on:
		_board_wait = 0.0
		return
	_board_wait -= delta
	if _board_wait > 0.0: return
	_board_wait = .3
	for c in _board_box.get_children():
		_board_box.remove_child(c)
		c.queue_free()
	_board_box.add_child(SleepType.kicker(board_title(), 15, SleepType.BONE_DIM, 3))
	board_into(_board_box)
	_board.reset_size()
	_board.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)

func board_title() -> String: return "Night %d" % survive.night if survive.night > 0 else "Daylight"

func board_into(box: Control) -> void:
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	for h in ["", "Score", "Kills", "Head", "Revives", "Hurt", "Salvage", "Ping"]:
		var k := SleepType.kicker(h, 12, SleepType.BONE_DIM, 1)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(k)
	var ids: Array = session.team.keys()
	ids.sort_custom(func(a, b): return int(session.team[a].get("points", 0)) > int(session.team[b].get("points", 0)))
	for id: int in ids:
		var p: Dictionary = session.team[id]
		var me: bool = id == session.local_id()
		var rank := int(p.get("rank", 0))
		var n := SleepType.label(session.display_name(id) + ("   %d" % rank if rank > 0 else ""), SleepType.text(700 if me else 500), 17, SleepType.SODIUM if me else SleepType.BONE)
		n.custom_minimum_size.x = 210
		grid.add_child(session.name_block(id, n))
		for v in [p.get("points", 0), p.kills, p.get("heads", 0), p.revives, p.hurt, p.get("salvage", 0), session.ping_text(id)]:
			var l := SleepType.label(v if v is String else str(int(v)), SleepType.mono(), 17, SleepType.SODIUM if me else SleepType.BONE)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			l.custom_minimum_size.x = 58
			grid.add_child(l)

func _set_building(on: bool) -> void:
	building = on
	_stick = {}
	_remove_t = 0.0
	_touch_remove = false
	if on:
		var gun: InteriorGun = main.story.gun
		if gun.drawn: gun.holster()
		learned("build")
	_hide_ghost()
	_build_panel.visible = on
	_bar.visible = on
	_bar_sig = ""
	# (The lessons over the bar while it is up.)
	_lesson.offset_top = -292 if on else -204
	_lesson.offset_bottom = -258 if on else -170
	for b in _touch_build: (b as Control).visible = on

## 0.87: which of the build bar's groups a piece is in.
static func _group_of(t: String) -> int:
	for g in BuildScript.GROUPS.size():
		if t in BuildScript.GROUPS[g][1]: return g
	return 0

func _cycle(step: int) -> void:
	var i: int = BuildScript.ORDER.find(piece)
	_choose(BuildScript.ORDER[(i + step + BuildScript.ORDER.size()) % BuildScript.ORDER.size()])

func _choose(t: String) -> void:
	if t != piece: _auto = true
	piece = t
	_stick = {}

func _toggle_vote() -> void:
	if survive.phase != "day": return
	var p: Dictionary = session.team.get(session.local_id(), {})
	survive.vote(not bool(p.get("vote", false)))

func _place() -> void:
	if _slot.is_empty(): return
	if _why != "":
		refused(_why)
		return
	if multiplayer.is_server():
		var why: String = survive.try_place(1, _slot)
		if why != "": refused(why)
	else: survive.sv_place.rpc_id(1, _slot)
	_stick = _slot.duplicate()

func refused(why: String) -> void:
	_refused = why
	_refused_t = 2.2

## 0.87: the knock of a piece going in (its stuff's sound, where it stands), on every game.
const PLACE_SOUND := {"stone": "hit_stone", "sandbag": "hit_dirt", "iron": "hit_metal", "reinforced": "hit_metal", "sentry": "hit_metal", "floodlight": "hit_metal", "ladder": "hit_metal"}
func piece_added(_id: int, p: Dictionary) -> void:
	var t := str(p.get("t", ""))
	if BuildScript.PIECES.has(t):
		var at: Vector3 = survive.structures.transform_of(p).origin + Vector3.UP
		if at.distance_to(main.player.global_position) < 40.0: _sound3d("res://assets/audio/sfx/%s.ogg" % PLACE_SOUND.get(t, "hit_wood"), at, -4.0)
	if str(p.get("t", "")) in ["sentry", "spikes"] and int(p.get("o", 0)) == survive.session.local_id(): learned(str(p.t))
	if int(p.get("o", 0)) == session.local_id():
		_placed += 1
		if BuildScript.levels_of(p) > 1: _placed_climb = true
		learned("placed")
		if _placed >= 3: learned("snap")
		if str(p.t).begins_with("gate"): learned("gate")

## 0.87: a ping from this player: what the aim is on (an infected near the point, a pickup, a supply drop, a piece),
## else the spot itself.
func _ping_now() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null: return
	var from := cam.global_position
	# (0.97: the living near the line put their hit boxes in place first; their own bodies, HIT_NEAR, are not pinged.)
	InteriorZombie.hits_near_line(cam.get_world_3d().direct_space_state, from, from - cam.global_basis.z * 140.0)
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * 140.0, 0xFFFFFFFF & ~InteriorZombie.HIT_NEAR)
	q.exclude = [main.player.get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	var at: Vector3 = hit.position if not hit.is_empty() else from - cam.global_basis.z * 40.0
	var what := "here"
	var best := 2.6
	for z in survive.enemies.values():
		if not is_instance_valid(z) or z.dead: continue
		var d: float = Vector2(z.global_position.x - at.x, z.global_position.z - at.z).length()
		if d < best and absf(z.global_position.y + 1.0 - at.y) < 2.5:
			best = d
			what = "enemy"
			at = z.global_position + Vector3.UP * 1.9
	if what == "here":
		for k in survive.pickups:
			if (survive.pickups[k][0] as Vector3).distance_to(at) < 1.6:
				what = "pick:" + str(survive.pickups[k][1])
				at = survive.pickups[k][0]
				break
	if what == "here" and survive.supply != null:
		for d: Array in survive.supply.drops.values():
			if d.size() > 0 and d[0] is Vector3 and (d[0] as Vector3).distance_to(at) < 3.0:
				what = "supply"
				break
	if what == "here" and not hit.is_empty() and hit.collider != null and (hit.collider as Object).has_meta("piece"):
		var pp: Dictionary = survive.structures.pieces.get(int((hit.collider as Object).get_meta("piece")), {})
		if not pp.is_empty(): what = "piece:" + str(pp.t)
	survive.ping(at, what)

## 0.87 (every game): a squad member's ping: a mark for 8 s (their last one replaced) and a tick.
func pinged(id: int, at: Vector3, what: String) -> void:
	var words := "Here"
	var colour := Color(.62, .86, 1.0)
	if what == "enemy":
		words = "Infected"
		colour = Color(1.0, .45, .32)
	elif what == "supply":
		words = "Supply drop"
		colour = Color(1.0, .62, .45)
	elif what.begins_with("pick:"):
		words = str(survive.MAT_NAMES.get(what.trim_prefix("pick:"), "Materials"))
		colour = survive.stations.AMBER
	elif what.begins_with("piece:"):
		var t := what.trim_prefix("piece:")
		words = str(BuildScript.PIECES[t].name) if BuildScript.PIECES.has(t) else "Here"
	var m: Array = [at + Vector3.UP * .4, "%s  •  %s" % [session.display_name(id), words], colour, _t + 8.0]
	if _pings.has(id): _markers.erase(_pings[id])
	_pings[id] = m
	_markers.append(m)
	_sound("res://assets/audio/sfx/key_pickup.ogg", -12.0 if id != session.local_id() else -16.0)

## 0.87: the night survived (the host's word at dawn): the squad's kills and hurt, the best of them, what broke, what
## the night left in the Materializer. Shown 14 s.
func show_report(d: Dictionary) -> void:
	for c in _report_body.get_children(): c.queue_free()
	_report_body.add_child(SleepType.kicker("Night %d survived" % int(d.get("night", 0)), 20, SleepType.SODIUM, 3))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 2)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_report_body.add_child(grid)
	for h in ["", "Kills", "Hurt"]: grid.add_child(_label(h, SleepType.text(600), 12, Color(SleepType.BONE, .5)))
	var rows: Array = d.get("rows", [])
	for n in rows.size():
		var r: Array = rows[n]
		var star: bool = n == int(d.get("best", -1))
		var who := _label(str(r[0]) + ("  (AI)" if bool(r[3]) else ""), SleepType.text(600 if star else 500), 14, SleepType.SODIUM if star else SleepType.BONE)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(who)
		grid.add_child(_label(str(int(r[1])), SleepType.mono(1), 14, SleepType.BONE))
		grid.add_child(_label(str(int(r[2])), SleepType.mono(1), 14, Color(SleepType.BONE, .7)))
	if int(d.get("best", -1)) >= 0 and int(d.best) < rows.size():
		_report_body.add_child(_label("Most kills: %s" % str(rows[int(d.best)][0]), SleepType.text(600), 14, SleepType.SODIUM))
	_report_body.add_child(_label("Pieces broken: %d" % int(d.get("broken", 0)), SleepType.text(500), 14, Color(SleepType.BONE, .8)))
	var got: Array = []
	var reward: Dictionary = d.get("reward", {})
	for m in survive.MATS:
		if int(reward.get(m, 0)) > 0: got.append("+%d %s" % [int(reward[m]), str(survive.MAT_NAMES[m]).to_lower()])
	if not got.is_empty():
		var l := _label("Left in the Materializer: " + ", ".join(got), SleepType.text(500), 14, survive.stations.AMBER)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_report_body.add_child(l)
	_report.visible = true
	_report.modulate.a = 0.0
	_report_t = 14.0

func gate_moved(_id: int, _open: bool) -> void:
	_sound("res://assets/audio/sfx/lock_turn.ogg", -10.0)

func broke(at: Vector3) -> void:
	_markers.append([at + Vector3.UP * 1.4, "Breach", Color(SleepType.RUST, 1.0).lightened(.25), _t + 8.0])

## A lesson done: it is not shown again this run.
func learned(what: String) -> void:
	_lessons_done[what] = true

# ---------------------------------------------------------------- what the aim is on

func _aim() -> Dictionary:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null: return {}
	var from := cam.global_position
	var to := from - cam.global_basis.z * (12.0 if building else 4.2)
	var q := PhysicsRayQueryParameters3D.create(from, to, 2)
	q.exclude = [main.player.get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	return hit

func aimed_action() -> String:
	if building or _aim_piece < 0 or not survive.structures.pieces.has(_aim_piece): return ""
	var p: Dictionary = survive.structures.pieces[_aim_piece]
	if BuildScript.PIECES[p.t].slot == "gate": return "gate/%d" % _aim_piece
	if survive.phase == "day" and float(p.hp) < survive.structures.max_hp_of(p) - .5: return "repair/%d" % _aim_piece
	# 0.92: a sentry gun to load, a floodlight to switch.
	if str(p.t) == "sentry": return "sentry/%d" % _aim_piece
	if str(p.t) == "floodlight": return "lamp/%d" % _aim_piece
	return ""

## The rounds this player can still carry for the weapon in their hands.
func ammo_room() -> int:
	var gun: InteriorGun = main.story.gun
	var cls := str(gun.weapon)
	var cap := int((survive.TUNE.reserve_cap as Dictionary).get(cls, 150))
	return maxi(0, cap - int(gun.reserve))

# ---------------------------------------------------------------- every frame

func frame(delta: float) -> void:
	_t += delta
	var p: Dictionary = session.team.get(session.local_id(), {})
	if p.is_empty(): return
	var hit := _aim()
	_aim_piece = -1
	if not hit.is_empty():
		_aim_hit = hit.position
		var col: Object = hit.collider
		if col != null and col.has_meta("piece"): _aim_piece = int(col.get_meta("piece"))
	_phase_ui()
	_board_tick(delta)
	if ex != null: ex.frame(delta)
	_squad_ui(p)
	_build_ui_tick(p, hit, delta)
	_cues_tick(delta)
	_lessons(p, delta)
	if _report_t > 0.0:
		_report_t = maxf(0.0, _report_t - delta)
		_report.modulate.a = clampf(_report_t / .8, 0.0, 1.0) * clampf((14.0 - _report_t) / .4, 0.0, 1.0)
		_report.visible = _report_t > 0.0
	queue_redraw()
	if _maker != null and _maker.visible: _maker_refresh(p)

func _phase_ui() -> void:
	var ph: String = survive.phase
	if ph == "night":
		var left := maxf(survive.night_len - survive.phase_t, 0.0)
		_timer.text = "%d:%02d" % [int(left) / 60, int(left) % 60]
		_night_word.text = "Night %d" % survive.night
		_timer.add_theme_color_override("font_color", SleepType.BONE if left > 30.0 else SleepType.SODIUM)
	elif ph == "dusk":
		_timer.text = ""
		_night_word.text = "Night %d" % survive.night
	else:
		_timer.text = ""
		_night_word.text = ""

func _squad_ui(p: Dictionary) -> void:
	var day: bool = survive.phase == "day"
	_squad_panel.visible = day
	if not day: return
	var ids: Array = session.team.keys()
	ids.sort()
	while _squad.get_child_count() < ids.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var mark := _label("", SleepType.text(700), 15)
		mark.custom_minimum_size.x = 18
		row.add_child(mark)
		var who := _label("", SleepType.text(500), 15)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(who)
		var state := _label("", SleepType.mono(1), 12, Color(SleepType.BONE, .6))
		row.add_child(state)
		_squad.add_child(row)
	while _squad.get_child_count() > ids.size():
		var last := _squad.get_child(_squad.get_child_count() - 1)
		_squad.remove_child(last)
		last.queue_free()
	for n in ids.size():
		var id: int = ids[n]
		var q: Dictionary = session.team[id]
		var row := _squad.get_child(n) as HBoxContainer
		var bot: bool = session.is_bot(id)
		var ready: bool = bot or bool(q.get("vote", false))
		(row.get_child(0) as Label).text = "✓" if ready else "·"
		(row.get_child(0) as Label).add_theme_color_override("font_color", Color(.55, .9, .55) if ready else Color(SleepType.BONE, .4))
		(row.get_child(1) as Label).text = session.display_name(id)
		(row.get_child(2) as Label).text = "AI" if bot else ("Ready" if ready else "")
	var mine := bool(p.get("vote", false))
	_vote_btn.text = ("Withdraw vote  [%s]" if mine else "Vote to Start Wave  [%s]") % key("vote")
	_vote_btn.modulate = Color(.7, 1.0, .7) if mine else Color.WHITE
	# (The mouse is free only in menus: the key works anywhere, the button with the pointer.)

func _build_ui_tick(p: Dictionary, hit: Dictionary, _delta: float) -> void:
	_refused_t = maxf(0.0, _refused_t - _delta)
	if not building:
		_hide_ghost()
		_remove_t = 0.0
		return
	var structures = survive.structures
	var aim: Vector3
	var hit_piece := {}
	if hit.is_empty():
		var cam: Camera3D = get_viewport().get_camera_3d()
		aim = cam.global_position - cam.global_basis.z * 5.0
		aim.y = survive.forest.height_at(aim)
	else:
		aim = hit.position
		var col: Object = hit.collider
		if col != null and col.has_meta("piece"): hit_piece = structures.pieces.get(int(col.get_meta("piece")), {})
	_bar_tick(p)
	# 0.87: taking a piece down: the right button held on it (the bar fills, then it goes).
	if _remove_tick(hit_piece, _delta): return
	var eye: Vector3 = get_viewport().get_camera_3d().global_position
	_slot = structures.slot_for(piece, rot, aim, hit_piece, _stick, eye, _auto)
	_stick = _slot
	var stock: int = survive.stock_of(session.local_id(), piece)
	var bodies: Array = []
	for id: int in session.team: bodies.append(session.team[id].pos)
	for z in survive.enemies.values():
		if is_instance_valid(z) and not z.dead: bodies.append(z.position)
	_why = structures.why_not(_slot, stock, main.player.global_position, bodies)
	_show_ghost(structures.draws(_slot), structures.ghost_ok if _why == "" else structures.ghost_bad)
	var name: String = BuildScript.PIECES[piece].name
	var count := "unlimited" if stock < 0 else "× %d" % stock
	_build_name.text = "%s   %s" % [name, count]
	_build_keys.text = "%s  piece     %s  group     %s  rotate     Left click  place     Hold Right click  take down     %s  done" % [wheel(), key("build_group"), key("build_rotate"), key("build_mode")]
	# What placing it here does, when it is more than a piece.
	var fits := "Fits here"
	if _why == "":
		var swap: int = structures.replace_target(_slot)
		var levels: int = BuildScript.levels_of(_slot)
		if swap >= 0 and _slot.has("ext"):
			fits = "Make it taller: %d to %d levels  •  uses %d" % [levels - 1, levels, structures.cost_of(_slot)]
		elif swap >= 0:
			var old_t: String = structures.pieces[swap].t
			var up: bool = float(BuildScript.PIECES[piece].hp) >= float(BuildScript.PIECES[old_t].hp)
			fits = "%s: %s to %s  •  the old one back to you" % ["Upgrade" if up else "Swap", str(BuildScript.PIECES[old_t].name), name]
		elif levels > 1:
			fits = "%d levels, to the top of the wall  •  uses %d" % [levels, structures.cost_of(_slot)]
	var line := _refused if _refused_t > 0.0 else (_why if _why != "" else fits)
	_build_why.text = line
	_build_why.add_theme_color_override("font_color", Color(.6, .85, 1.0) if line == fits and _why == "" else Color(1.0, .55, .42))

## 0.87: the remove key held on a piece in build mode: the piece shown in red, and when held long enough the host is
## asked to take it down. True while it is being held (the placement preview is off then).
func _remove_tick(hit_piece: Dictionary, delta: float) -> bool:
	var held: bool = Input.is_action_pressed("build_remove") or _touch_remove
	var structures = survive.structures
	if not held or hit_piece.is_empty():
		_remove_t = 0.0
		_remove_id = -1
		if not held: _remove_sent = -1
		return false
	var id: int = structures.id_of(hit_piece)
	if id != _remove_id:
		_remove_id = id
		_remove_t = 0.0
	_slot = {}
	_show_ghost(structures.draws(hit_piece), structures.ghost_bad)
	if _remove_sent == id: return true
	_remove_t += delta
	var name := str(BuildScript.PIECES[hit_piece.t].name)
	var whole: bool = float(hit_piece.hp) >= structures.max_hp_of(hit_piece) * float(survive.TUNE.salvage_at)
	_build_name.text = "Take down: %s" % name
	_build_why.text = "Keep holding  •  %s" % ("back in your pieces" if whole else "too damaged to keep")
	_build_why.add_theme_color_override("font_color", Color(1.0, .55, .42))
	if _remove_t >= REMOVE_HOLD:
		_remove_sent = id
		_touch_remove = false
		if multiplayer.is_server():
			var said: String = survive.try_remove(1, id)
			if said != "": session.notice(said)
		else: survive.sv_remove.rpc_id(1, id)
	return true

## 0.87: the build bar: the three groups (the chosen one lit), the chosen group's pieces with the number key that picks
## each and how many this player has.
func _bar_tick(p: Dictionary) -> void:
	var have: Dictionary = p.get("pieces", {})
	var g := _group_of(piece)
	var sig := "%s|%d|%s|%s" % [piece, g, str(have), str(survive.inf_walls)]
	if sig == _bar_sig: return
	_bar_sig = sig
	for c in _bar_tabs.get_children(): c.queue_free()
	for c in _bar_row.get_children(): c.queue_free()
	for n in BuildScript.GROUPS.size():
		var tab := _label(str(BuildScript.GROUPS[n][0]), SleepType.street(2), 15, SleepType.SODIUM if n == g else Color(SleepType.BONE, .45))
		_bar_tabs.add_child(tab)
	var tab_key := _label("%s  next group" % key("build_group"), SleepType.text(500), 12, Color(SleepType.BONE, .5))
	_bar_tabs.add_child(tab_key)
	var list: Array = BuildScript.GROUPS[g][1]
	for n in list.size():
		var t: String = list[n]
		var tile := PanelContainer.new()
		var ts := StyleBoxFlat.new()
		var on := t == piece
		ts.bg_color = Color(.05, .05, .06, .75) if not on else Color(.2, .14, .05, .85)
		ts.border_color = Color(SleepType.SODIUM, .9) if on else Color(SleepType.BONE, .15)
		ts.set_border_width_all(2 if on else 1)
		ts.content_margin_left = 7
		ts.content_margin_right = 7
		ts.content_margin_top = 4
		ts.content_margin_bottom = 4
		tile.add_theme_stylebox_override("panel", ts)
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(col)
		var short := str(BuildScript.PIECES[t].name).replace(", left section", " (L)").replace(", right section", " (R)")
		col.add_child(_label("%d  %s" % [n + 1, short], SleepType.text(600), 12, SleepType.BONE if on else Color(SleepType.BONE, .8)))
		var left := -1 if survive.inf_walls else int(have.get(t, 0))
		col.add_child(_label("unlimited" if left < 0 else "× %d" % left, SleepType.text(600), 12, Color(.6, .85, 1.0) if left != 0 else Color(1.0, .55, .42, .8)))
		_bar_row.add_child(tile)

# ---------------------------------------------------------------- cues

func cue(kind: String, at: Vector3) -> void:
	match kind:
		"dusk":
			_show_banner("Night %d" % survive.night, SleepType.MOON)
			_flash_now(Color(.6, .25, .08, .22))
			_sound("res://assets/audio/sfx/siren_wail.ogg", -14.0)
			if building: _set_building(false)
		"contact":
			_show_banner("Contact", Color(1.0, .75, .55))
			_sound("res://assets/audio/siege/sting.ogg", -6.0)
		"breach":
			_show_banner("Breach", Color(SleepType.RUST, 1.0).lightened(.3))
			_flash_now(Color(.5, .05, .03, .22))
			_sound3d("res://assets/audio/siege/bang_a.ogg", at, 2.0)
			_sound3d("res://assets/audio/sfx/impactPlate_medium_000.ogg", at, 0.0)
			_markers.append([at + Vector3.UP * 1.4, "Breach", Color(SleepType.RUST, 1.0).lightened(.25), _t + 8.0])
		"boss":
			_show_banner("Boss Wave", Color(1.0, .55, .35))
			_flash_now(Color(.5, .08, .03, .25))
			_sound("res://assets/audio/sfx/siren_wail.ogg", -8.0)
		"titan":
			_show_banner("Titan", Color(1.0, .55, .35))
			_flash_now(Color(.4, .1, .04, .2))
			_sound3d("res://assets/audio/siege/groan_a.ogg", at, 8.0)
		"lucky":
			_show_banner("Doctor Lucky", Color(1.0, .55, .35))
			_flash_now(Color(.4, .1, .04, .2))
			_sound3d("res://assets/audio/zombies/scream_3.ogg", at, 8.0)
		"boss_flyer":
			# 0.96 (stalkers.gd).
			_show_banner("Boss Flyer", Color(1.0, .55, .35))
			_flash_now(Color(.4, .1, .04, .2))
			_sound3d("res://assets/audio/stalkers/boss_screech_1.ogg", at, 8.0)
		"felled":
			_sound3d("res://assets/audio/siege/groan_c.ogg", at, 6.0)
		"drop":
			_show_banner("Supply drop", Color(1.0, .62, .45))
			_sound("res://assets/audio/sfx/impactPlate_medium_000.ogg", -10.0)
		"task":
			_sound("res://assets/audio/sfx/key_pickup.ogg", -8.0)
		"taskdone":
			if ex != null and InteriorGunFx.of(main) != null: InteriorGunFx.of(main).ui("ui_rank", -8.0, 1.1)
		"dawn":
			_show_banner("Dawn", Color(1.0, .9, .7))
			_flash_now(Color(1.0, .85, .6, .18))
			_sound("res://assets/audio/heavyarm/whistle_call.wav", -12.0)

func _show_banner(words: String, colour: Color) -> void:
	_banner.text = words
	_banner.add_theme_color_override("font_color", colour)
	_banner_t = 3.2

func _flash_now(c: Color) -> void:
	_flash_col = c
	_flash_t = 1.0

func _cues_tick(delta: float) -> void:
	_banner_t = maxf(0.0, _banner_t - delta)
	_banner.modulate.a = clampf(_banner_t / .6, 0.0, 1.0) * clampf((3.2 - _banner_t) / .3, 0.0, 1.0) if _banner_t > 0.0 else 0.0
	_flash_t = maxf(0.0, _flash_t - delta * .7)
	_flash.color = Color(_flash_col.r, _flash_col.g, _flash_col.b, _flash_col.a * _flash_t)

func _sound(path: String, db: float) -> void:
	var a := AudioStreamPlayer.new()
	a.stream = load(path)
	a.volume_db = db
	add_child(a)
	a.play()
	a.finished.connect(a.queue_free)

func _sound3d(path: String, at: Vector3, db: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = load(path)
	a.volume_db = db
	a.unit_size = 12.0
	survive.add_child(a)
	a.global_position = at
	a.play()
	a.finished.connect(a.queue_free)

# ---------------------------------------------------------------- the first daylight's lessons

func _lessons(p: Dictionary, delta: float) -> void:
	_lesson_t = maxf(0.0, _lesson_t - delta)
	var want := ""
	var first_day: bool = survive.night == 0 and survive.phase == "day"
	var e := key("hold")
	if first_day:
		if not _lessons_done.has("build"): want = "%s  builds. You have %d standard walls." % [key("build_mode"), int((p.get("pieces", {}) as Dictionary).get("wall", 0))]
		elif building and not _rotated: want = "%s  chooses a piece     %s  turns the preview" % [wheel(), key("build_rotate")]
		elif building and not _lessons_done.has("placed"): want = "Left click places it where the preview shows. Blue fits; red says what is in the way."
		elif building and not _lessons_done.has("snap"): want = "Aim beside the last piece: the next one snaps on to it."
		elif _lessons_done.has("snap") and not _lessons_done.has("gate") and _t < 900.0:
			want = "A gate is a left and a right section across one opening. The Materializer makes them."
	# 0.86: the defences and the supply drops, the first time each matters.
	if want == "" and building and str(piece) == "sentry" and not _lessons_done.has("sentry"):
		want = "A sentry gun fires on its own at what it can see: a belt of 50, then its reserve. Load it with Sentry Gun Ammo (E at it)."
	if want == "" and building and str(piece) == "spikes" and not _lessons_done.has("spikes"):
		want = "A spike trap cuts and trips whatever walks over it, and wears down as it does."
	# 0.87: stairs and ladders to the top of a wall, taking pieces down, pings.
	if want == "" and building and str(piece) in ["stairs", "ladder"] and not _lessons_done.has("climb"):
		want = "Set against a wall, they reach its top by themselves (a piece a level, up to %d). Aim at one to make it a level taller." % BuildScript.AUTO_LEVELS
		if _placed_climb: learned("climb")
	if want == "" and building and _placed >= 4 and not _lessons_done.has("remove"):
		want = "Hold %s on a piece to take it down. Still whole enough, it goes back in your pieces." % key_mouse("build_remove").replace("Mouse", "Right click")
		if _remove_sent >= 0: learned("remove")
	if want == "" and survive.phase == "night" and not _lessons_done.has("ping"):
		want = "%s marks what you look at for the whole squad." % key_mouse("ping").replace("Mouse", "Middle click")
		if _pings.has(session.local_id()): learned("ping")
	if want == "" and not _lessons_done.has("supply") and survive.supply != null and not survive.supply.drops.is_empty():
		want = "A supply drop: get to it and open it (%s) for a rare weapon, rounds for the Ammo Chest and an HP kit each." % e
		for d: Array in survive.supply.drops.values():
			if float(d[2]) > 0.0: learned("supply")
	if want == "" and not _lessons_done.has("gather") and (not first_day or _lessons_done.has("snap")):
		for k in survive.pickups:
			if (survive.pickups[k][0] as Vector3).distance_to(main.player.global_position) < 14.0:
				want = "Materials lie in the forest by trees, trails and landmarks. Walk over them to take them; the Materializer takes them from you."
				if (survive.pickups[k][0] as Vector3).distance_to(main.player.global_position) < 2.5: learned("gather")
				break
	if want == "" and not _lessons_done.has("chest"):
		if ammo_room() > int((survive.TUNE.reserve_cap as Dictionary).get(str(main.story.gun.weapon), 150)) * .6 and survive.phase in ["day", "night"]:
			want = "Low on rounds: the Ammo Chest in the cabin.  %s  takes up to %d every two minutes." % [e, int(survive.TUNE.allow)]
	if want == "" and not _lessons_done.has("ammo_craft") and survive.chest < 700:
		want = "The Ammo Chest is running low: the Materializer makes ammo from scrap metal and gunpowder."
		if survive.chest < 500: learned("ammo_craft")
	if want == "" and not _lessons_done.has("kit_craft") and int(p.hp) < survive.MAX_HP * .5 and int(p.kits) == 0:
		want = "No HP kits left: the Materializer makes them from cloth."
	if want != _lesson_key:
		_lesson_key = want
		_lesson.text = want
	_lesson.modulate.a = move_toward(_lesson.modulate.a, 1.0 if want != "" else 0.0, delta * 3.0)

# ---------------------------------------------------------------- markers (drawn on the screen)

func _draw() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null: return
	var view := get_viewport_rect().size
	# 0.87: taking a piece down: a thin bar filling over the build bar.
	if building and _remove_id >= 0 and _remove_sent != _remove_id and _remove_t > 0.0:
		var w := 260.0
		var r := Rect2(view.x * .5 - w * .5, view.y - 160.0, w, 6.0)
		draw_rect(r, Color(0, 0, 0, .6))
		draw_rect(Rect2(r.position, Vector2(w * clampf(_remove_t / REMOVE_HOLD, 0.0, 1.0), 6.0)), Color(1.0, .5, .36, .95))
	var font: Font = SleepType.street(2)
	for m: Array in _markers + live_markers:
		if float(m[3]) < _t: continue
		var at: Vector3 = m[0]
		var behind := cam.is_position_behind(at)
		var s := cam.unproject_position(at)
		if behind: s = view - s
		var pinned := behind or s.x < 30 or s.y < 30 or s.x > view.x - 30 or s.y > view.y - 30
		s = Vector2(clampf(s.x, 40, view.x - 40), clampf(s.y, 60, view.y - 60))
		var c: Color = m[2]
		var pulse := .65 + .35 * sin(_t * 4.0)
		draw_arc(s, 11.0 + 3.0 * pulse, 0, TAU, 24, Color(c, .9), 2.0)
		draw_circle(s, 3.0, Color(c, 1.0))
		var metres := int(round(main.player.global_position.distance_to(at)))
		var words := "%s  %d m" % [m[1], metres]
		var size := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		var tp := s + Vector2(-size.x * .5, -20)
		draw_string_outline(font, tp, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, .8))
		draw_string(font, tp, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(c.lightened(.3), .95 if not pinned else .8))
	for n in range(_markers.size() - 1, -1, -1):
		if float(_markers[n][3]) < _t: _markers.remove_at(n)

# ---------------------------------------------------------------- the Materializer's page

func open_maker() -> void:
	if _maker == null: _build_maker()
	_maker.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_maker_refresh(session.team.get(session.local_id(), {}))
	learned("maker")

func close_maker() -> void:
	if _maker != null: _maker.visible = false
	if not main.mobile: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_maker() -> void:
	_maker = PanelContainer.new()
	_maker.add_theme_stylebox_override("panel", SleepType.panel(26, 20, 2))
	_maker.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_maker.offset_left = -430
	_maker.offset_right = 430
	_maker.offset_top = -300
	_maker.offset_bottom = 300
	_maker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_maker)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_maker.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := SleepType.kicker("Materializer", 22, survive.stations.AMBER, 4)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "Close  (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_maker)
	head.add_child(close)
	_maker_body = VBoxContainer.new()
	_maker_body.add_theme_constant_override("separation", 6)
	_maker_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_maker_body)
	_maker.clip_contents = true

var _maker_sig := ""
func _maker_refresh(p: Dictionary) -> void:
	if p.is_empty(): return
	var sig := str([p.get("mats", {}), survive.store, survive.chest, p.get("kits", 0), p.get("pieces", {}), p.get("salvage", 0), p.get("forge", {}), p.get("elem", {}), p.get("sentry_ammo", 0)])
	if sig == _maker_sig: return
	_maker_sig = sig
	for c in _maker_body.get_children(): c.queue_free()
	var carry: Dictionary = p.get("mats", {})
	var carried: Array = []
	for m in survive.MATS: carried.append("%s %d" % [survive.MAT_NAMES[m], int(carry.get(m, 0))])
	carried.append("%s %d" % [survive.MAT_NAMES.sentry_ammo, int(p.get("sentry_ammo", 0))])
	var stored: Array = []
	for m in survive.MATS: stored.append("%s %d" % [survive.MAT_NAMES[m], int(survive.store.get(m, 0))])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_maker_body.add_child(row)
	var you := SleepType.label("You carry:  " + "   ".join(carried), SleepType.text(500), 14, SleepType.BONE)
	you.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(you)
	var put := Button.new()
	put.text = "Put in"
	put.focus_mode = Control.FOCUS_NONE
	put.pressed.connect(func():
		if multiplayer.is_server(): survive._deposit_for(1)
		else: survive.sv_deposit.rpc_id(1))
	row.add_child(put)
	_maker_body.add_child(SleepType.label("In the Materializer:  " + "   ".join(stored), SleepType.text(600), 14, survive.stations.AMBER))
	var room: int = int(survive.TUNE.chest_cap) - int(survive.chest)
	_maker_body.add_child(SleepType.label("Ammo Chest:  %d of %d  •  room for %d" % [survive.chest, int(survive.TUNE.chest_cap), room], SleepType.mono(), 13, Color(.6, .82, 1.0)))
	# 0.88: the forge.
	if ex != null: ex.forge_into(_maker_body)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 3)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 250)
	scroll.add_child(grid)
	_maker_body.add_child(scroll)
	for h in ["Make", "Costs", "Gives", "", ""]:
		grid.add_child(SleepType.kicker(h, 12, Color(SleepType.BONE, .5), 2))
	for r: Array in survive.RECIPES:
		var cost: Dictionary = r[2]
		var parts: Array = []
		var can := true
		for m: String in cost:
			parts.append("%d %s" % [int(cost[m]), str(survive.MAT_NAMES[m]).to_lower()])
			if int(survive.store.get(m, 0)) + int(carry.get(m, 0)) < int(cost[m]): can = false
		var gives := ""
		match str(r[3]):
			"ammo":
				gives = "%d rounds into the Ammo Chest" % int(r[4])
				if room < int(r[4]): can = false
			"kit":
				gives = "1 HP kit (you have %d of %d)" % [int(p.get("kits", 0)), survive.MAX_KITS]
				if int(p.get("kits", 0)) >= survive.MAX_KITS: can = false
			"gate": gives = "1 left and 1 right section"
			"sentry_ammo": gives = "%d rounds for the sentry guns  (you carry %d)" % [int(r[4]), int(p.get("sentry_ammo", 0))]
			_: gives = "%d to build  (you have %d)" % [int(r[4]), int((p.get("pieces", {}) as Dictionary).get(str(r[3]), 0))]
		grid.add_child(SleepType.label(str(r[1]), SleepType.text(600), 14, SleepType.BONE))
		grid.add_child(SleepType.label(", ".join(parts), SleepType.text(400), 13, Color(SleepType.BONE, .75)))
		grid.add_child(SleepType.label(gives, SleepType.text(400), 13, Color(SleepType.BONE, .75)))
		var b := Button.new()
		b.text = "Make"
		b.disabled = not can
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(76, 26)
		b.add_theme_font_size_override("font_size", 13)
		var id: String = r[0]
		b.pressed.connect(func():
			_maker_sig = ""
			if str(id) == "ammo": learned("ammo_craft")
			if str(id) == "kit": learned("kit_craft")
			if multiplayer.is_server(): survive._craft_for(1, id)
			else: survive.sv_craft.rpc_id(1, id))
		grid.add_child(b)
		# 0.87: five at a go (as many as there is stuff for).
		var b5 := Button.new()
		b5.text = "× 5"
		b5.disabled = not can or str(r[3]) == "kit"
		b5.focus_mode = Control.FOCUS_NONE
		b5.custom_minimum_size = Vector2(52, 26)
		b5.add_theme_font_size_override("font_size", 13)
		b5.pressed.connect(func():
			_maker_sig = ""
			if multiplayer.is_server(): survive._craft_for(1, id, 5)
			else: survive.sv_craft.rpc_id(1, id, 5))
		grid.add_child(b5)
