extends "res://scripts/coop/survive/hud.gd"
## Survive the Night PvP (0.88): the match on this player's screen. At the top, small: each side's score and how many of
## it are alive, the round's clock, the time to nightfall or daybreak. Who fell to whom at the right. Held TAB: the board.
## A lootbox's page. Dead: whose shoulder this is. Nothing else (no crosshair, no hit mark); building is Survive's.

var _top: Control
var _feed: VBoxContainer
var _box_page: PanelContainer
var _box_list: VBoxContainer
var _box_id := -1
var _box_sig := ""
var _watch: Label
var _hits: Array = []          # [from world, until]
var _pop := 0.0
var _last_tick := -1
var _kept: Array = []

func setup(owner) -> void:
	super.setup(owner)
	_markers.clear()
	for s in ["res://assets/audio/heavyarm/whistle_call.wav", "res://assets/audio/sfx/impactPlate_medium_000.ogg", "res://assets/audio/zombies/death_1.ogg"]: _kept.append(load(s))
	_squad_panel.visible = false
	_timer.visible = false
	_night_word.visible = false
	_top = Control.new()
	_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_top)
	add_child(_top)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.offset_left = -520
	_feed.offset_right = -30
	_feed.offset_top = 24
	_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	_feed.add_theme_constant_override("separation", 3)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_feed)
	_watch = _label("", SleepType.text(600), 17, SleepType.BONE)
	_watch.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_watch.offset_left = -300
	_watch.offset_right = 300
	_watch.offset_top = -96
	_watch.offset_bottom = -60
	_watch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_watch)

func colour(side: int) -> Color: return session.SIDE_COLOURS[side].lightened(.25)

func blocking() -> bool: return super.blocking() or (_box_page != null and _box_page.visible)

func _input(event: InputEvent) -> void:
	if not session.active or survive.stage >= survive.OVER: return
	if _box_page != null and _box_page.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			var k := event as InputEventKey
			if k.keycode == KEY_ESCAPE or event.is_action("hold"):
				get_viewport().set_input_as_handled()
				_shut_box()
			elif k.keycode == KEY_F:
				get_viewport().set_input_as_handled()
				_take(-1)
		return
	var p: Dictionary = session.team.get(session.local_id(), {})
	if (p.is_empty() or int(p.hp) <= 0) and event is InputEventMouseButton and event.pressed and not session.local_menu:
		var mb := (event as InputEventMouseButton).button_index
		if mb in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			get_viewport().set_input_as_handled()
			survive.spectate_next(1 if mb == MOUSE_BUTTON_LEFT else -1)
			return
	super._input(event)

# ---------------------------------------------------------------- the round

func round_cue(which: String, win: int, why: String) -> void:
	var fx := InteriorGunFx.of(main)
	var mine: int = session.side_of(session.local_id())
	match which:
		"prep":
			_show_banner("Round %d" % survive.round_no, SleepType.BONE)
			_sound("res://assets/audio/sfx/impactPlate_medium_000.ogg", -12.0)
			_shut_box()
		"live":
			_show_banner("Go", colour(mine))
			_sound("res://assets/audio/heavyarm/whistle_call.wav", -12.0)
		"over":
			if win < 0:
				_show_banner("Draw", SleepType.BONE)
				if fx != null: fx.ui("ui_tick", -6.0)
			else:
				_show_banner("%s wins the round" % str(session.SIDE_NAMES[win]).capitalize(), colour(win))
				if fx != null: fx.ui("ui_win" if win == mine else "ui_loss", -10.0)
			_banner_t = 5.0
	if building and which == "over": _set_building(false)

func _draw_top() -> void:
	var view := _top.get_viewport_rect().size
	var cx := view.x * .5
	var street := SleepType.street(2)
	var mono := SleepType.mono(1)
	var mine: int = session.side_of(session.local_id())
	# The clock.
	var secs := 0.0
	match str(survive.rphase):
		"prep": secs = float(survive.rules.get("prep", 30)) - survive.rt
		"live": secs = float(survive.rules.get("time", 300)) - survive.rt
	secs = maxf(secs, 0.0)
	var clock := "%d:%02d" % [int(ceil(secs)) / 60, int(ceil(secs)) % 60]
	if survive.rphase == "over": clock = ""
	var c := SleepType.BONE if secs > 30.0 or survive.rphase != "live" else SleepType.SODIUM
	_words(mono, clock, Vector2(cx, 44), 28, c)
	if survive.rphase == "prep": _words(street, "Preparation", Vector2(cx, 64), 14, SleepType.BONE_DIM)
	else:
		var night: bool = survive.night_at(survive.clock) > .5
		var tl: float = survive.turn_left()
		_words(street, "%s  %d:%02d" % ["Night" if night else "Day", int(tl) / 60, int(tl) % 60], Vector2(cx, 64), 14, SleepType.MOON if night else Color(1.0, .9, .7, .85))
	for s in 2:
		var dir := -1.0 if s == 0 else 1.0
		var col := colour(s)
		_words(SleepType.serif(), str(survive.score[s]), Vector2(cx + dir * 92.0, 50), 40, col)
		_words(street, str(session.SIDE_NAMES[s]) + ("  (you)" if s == mine else ""), Vector2(cx + dir * 92.0, 68), 13, Color(col, .85))
		# The living: a short stroke each, hollow for the dead.
		var n: int = 0
		var up: int = 0
		for id: int in session.team:
			if session.side_of(id) != s: continue
			n += 1
			if int(session.team[id].hp) > 0: up += 1
		for k in n:
			var x: float = cx + dir * (134.0 + k * 11.0)
			var r := Rect2(x - 3.0, 26, 6, 18)
			if k < up: _top.draw_rect(r, Color(col, .95))
			else: _top.draw_rect(r, Color(col, .28), false, 1.0)

var _top_last: Array = []
func _top_sig() -> Array:
	var secs := 0.0
	match str(survive.rphase):
		"prep": secs = float(survive.rules.get("prep", 30)) - survive.rt
		"live": secs = float(survive.rules.get("time", 300)) - survive.rt
	var counts := [0, 0, 0, 0]
	for id: int in session.team:
		var s: int = session.side_of(id)
		counts[s * 2] += 1
		if int(session.team[id].hp) > 0: counts[s * 2 + 1] += 1
	return [str(survive.rphase), int(ceil(maxf(secs, 0.0))), int(survive.turn_left()), survive.night_at(survive.clock) > .5, survive.score[0], survive.score[1],
		session.side_of(session.local_id()), counts, _top.get_viewport_rect().size]

func _words(font: Font, words: String, at: Vector2, size: int, col: Color) -> void:
	if words == "": return
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var p := at - Vector2(w.x * .5, 0)
	_top.draw_string_outline(font, p, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, .7))
	_top.draw_string(font, p, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _phase_ui() -> void:
	# (0.91: drawn again only when something on it changes: its words were laid out and outlined every frame.)
	var sig := _top_sig()
	if sig != _top_last:
		_top_last = sig
		_top.queue_redraw()
	var dead: bool = int(session.team.get(session.local_id(), {"hp": 0}).hp) <= 0
	_watch.visible = dead and survive.spectate != 0 and session.team.has(survive.spectate) and survive.stage < survive.OVER
	if _watch.visible: _watch.text = "Watching %s   •   Left / Right click: another" % session.display_name(survive.spectate)
	# The last seconds of the preparation and of the round, ticked.
	var left := -1
	if survive.rphase == "prep": left = int(ceil(float(survive.rules.get("prep", 30)) - survive.rt))
	elif survive.rphase == "live": left = int(ceil(float(survive.rules.get("time", 300)) - survive.rt))
	if left != _last_tick and left >= 0 and left <= 5:
		var fx := InteriorGunFx.of(main)
		if fx != null: fx.ui("ui_tick", -8.0)
	_last_tick = left
	if _box_page != null and _box_page.visible: _box_refresh()
	for n in range(_hits.size() - 1, -1, -1):
		if float(_hits[n][1]) < _t: _hits.remove_at(n)

func _squad_ui(_p: Dictionary) -> void: _squad_panel.visible = false

func _toggle_vote() -> void: pass

func _lessons(_p: Dictionary, delta: float) -> void:
	var want := ""
	if survive.round_no == 1 and survive.rphase == "prep" and not building: want = "%s  builds   •   TAB  the board   •   the tables by the cabin: ten rifles" % key("build_mode")
	if want != _lesson_key:
		_lesson_key = want
		_lesson.text = want
	_lesson.modulate.a = move_toward(_lesson.modulate.a, 1.0 if want != "" else 0.0, delta * 3.0)

# ---------------------------------------------------------------- who fell, who struck

func killed(by: int, id: int, weapon: String, head: bool, metres: int) -> void:
	var row := PanelContainer.new()
	var st := StyleBoxFlat.new()
	var me: int = session.local_id()
	st.bg_color = Color(.02, .02, .025, .62)
	st.border_color = Color(SleepType.SODIUM, .9) if me in [by, id] else Color(0, 0, 0, 0)
	st.set_border_width_all(1)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	row.add_theme_stylebox_override("panel", st)
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 9)
	row.add_child(h)
	if session.team.has(by) and by != id: h.add_child(_label(session.display_name(by), SleepType.text(600), 14, colour(session.side_of(by))))
	var how := "Grenade" if weapon == "grenade" else (InteriorArsenal.display_name(weapon) if InteriorArsenal.WEAPONS.has(weapon) else "")
	if head: how += "  •  head"
	if metres >= 60: how += "  •  %d m" % metres
	h.add_child(_label(how, SleepType.text(500), 12, SleepType.BONE_DIM))
	h.add_child(_label(session.display_name(id) if session.team.has(id) else "?", SleepType.text(600), 14, colour(session.side_of(id))))
	_feed.add_child(row)
	while _feed.get_child_count() > 6: _feed.get_child(0).free()
	var tw := row.create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(row, "modulate:a", 0.0, .6)
	tw.tween_callback(row.queue_free)
	if by == me and id != me:
		var fx := InteriorGunFx.of(main)
		if fx != null: fx.ui("ui_knock", -5.0, 1.25 if head else 1.0)

func struck_from(by: int) -> void:
	if session.team.has(by) and by != session.local_id(): _hits.append([session.team[by].pos, _t + 1.1])

func _draw() -> void:
	super._draw()
	# Struck: a smear at the edge of the picture on the side it came from.
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or _hits.is_empty(): return
	var view := get_viewport_rect().size
	for h: Array in _hits:
		var to: Vector3 = (h[0] as Vector3) - cam.global_position
		var local := cam.global_basis.inverse() * Vector3(to.x, 0, to.z)
		var ang := atan2(local.x, -local.z) - PI * .5
		var k := clampf((float(h[1]) - _t) / 1.1, 0.0, 1.0)
		var c := view * .5
		var r := view.y * .4
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in 13:
			var f := (i - 6) / 6.0
			var a := ang + f * .3
			pts.append(c + Vector2(cos(a), sin(a)) * r * 1.12)
			cols.append(Color(.62, .06, .04, 0.0))
		for i in range(12, -1, -1):
			var f2 := (i - 6) / 6.0
			var a2 := ang + f2 * .3
			pts.append(c + Vector2(cos(a2), sin(a2)) * r * (1.0 + .035 * absf(f2) + .012 * sin(i * 2.7)))
			cols.append(Color(.66, .07, .04, (1.0 - f2 * f2) * .62 * k))
		draw_polygon(pts, cols)

# ---------------------------------------------------------------- the board (TAB)

func board_into(box: Control) -> void:
	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 26)
	box.add_child(both)
	for s in 2:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		col.custom_minimum_size.x = 430
		both.add_child(col)
		var head := HBoxContainer.new()
		col.add_child(head)
		var t := SleepType.kicker(str(session.SIDE_NAMES[s]), 22, colour(s), 4)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(t)
		head.add_child(SleepType.label(str(survive.score[s]), SleepType.serif(), 34, colour(s)))
		var rule := ColorRect.new()
		rule.color = Color(colour(s), .7)
		rule.custom_minimum_size.y = 2
		col.add_child(rule)
		var grid := GridContainer.new()
		grid.columns = 8
		grid.add_theme_constant_override("h_separation", 13)
		grid.add_theme_constant_override("v_separation", 2)
		col.add_child(grid)
		for h in ["", "Score", "K", "D", "A", "Head", "Dmg", "Ping"]:
			var k := SleepType.kicker(h, 12, SleepType.BONE_DIM, 1)
			k.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(k)
		var ids: Array = session.team.keys().filter(func(i): return session.side_of(i) == s)
		ids.sort_custom(func(a, b): return int(session.team[a].get("points", 0)) > int(session.team[b].get("points", 0)))
		for id: int in ids:
			var p: Dictionary = session.team[id]
			var me: bool = id == session.local_id()
			var up: bool = int(p.hp) > 0
			var ink := SleepType.SODIUM if me else (SleepType.BONE if up else SleepType.BONE_DIM)
			var rank := int(p.get("rank", 0))
			var n := SleepType.label(session.display_name(id) + ("   %d" % rank if rank > 0 else ""), SleepType.text(700 if me else 500), 16, ink)
			n.custom_minimum_size.x = 170
			n.clip_text = true
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(session.name_block(id, n))
			for v in [p.get("points", 0), p.kills, p.get("deaths", 0), p.get("assists", 0), p.get("heads", 0), p.get("dmg", 0), session.ping_text(id)]:
				var l := SleepType.label(v if v is String else str(int(v)), SleepType.mono(), 16, ink)
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				l.custom_minimum_size.x = 34
				grid.add_child(l)

func board_title() -> String: return "Round %d   •   %s" % [survive.round_no, session.rule_text("score", int(survive.rules.get("score", 10)))]

# ---------------------------------------------------------------- a lootbox's page

func open_box(id: int) -> void:
	if _box_page == null:
		_box_page = PanelContainer.new()
		_box_page.add_theme_stylebox_override("panel", SleepType.panel(24, 18, 2))
		_box_page.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_box_page.offset_left = -300
		_box_page.offset_right = 300
		_box_page.offset_top = -230
		_box_page.offset_bottom = 230
		_box_page.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_box_page)
		_box_list = VBoxContainer.new()
		_box_list.add_theme_constant_override("separation", 5)
		_box_page.add_child(_box_list)
	_box_id = id
	_box_sig = ""
	_box_page.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_box_refresh()

func _shut_box() -> void:
	if _box_page == null or not _box_page.visible: return
	_box_page.visible = false
	if not main.mobile: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _take(row: int) -> void: session._send("boxtake/%d/%d" % [_box_id, row])

static func item_words(it: Array) -> String:
	var kind := str(it[0])
	if kind.begins_with("weapon:"):
		var a: Array = it[2] if it.size() > 2 else [0, false, 0]
		return "%s  (%d rounds)" % [InteriorArsenal.display_name(kind.trim_prefix("weapon:")), int(a[0]) + (1 if bool(a[1]) else 0) + int(a[2])]
	if kind.begins_with("healthkit"): return str(InteriorArsenal.KIT_NAMES.get(kind.get_slice(":", 1), "Healthkit"))
	if kind == "grenade": return "Frag grenade  × %d" % int(it[1])
	if kind.begins_with("mats:"): return "%s  × %d" % [str({"wood": "Wood", "stone": "Stone", "scrap": "Scrap metal", "cloth": "Cloth", "powder": "Gunpowder"}.get(kind.trim_prefix("mats:"), "Materials")), int(it[1])]
	var item := InteriorItems.from_drop(kind)
	if not item.is_empty(): return InteriorItems.name_of(item) + (("  (%s)" % InteriorItems.RARITY_NAMES[int(item.r)]) if InteriorItems.is_gear(item) and int(item.r) > 0 else "")
	return kind

func _box_refresh() -> void:
	var b: Array = survive.boxes.get(_box_id, [])
	var p: Dictionary = session.team.get(session.local_id(), {})
	if b.is_empty() or p.is_empty() or int(p.hp) <= 0 or (main.player.global_position as Vector3).distance_to(b[0]) > 3.4:
		_shut_box()
		return
	var sig := str(b[2])
	if sig == _box_sig: return
	_box_sig = sig
	for c in _box_list.get_children(): c.queue_free()
	_box_list.add_child(SleepType.kicker("Lootbox: %s" % str(b[3]), 20, colour(int(b[4])), 3))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box_list.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)
	var items: Array = b[2]
	for n in items.size():
		var row := HBoxContainer.new()
		list.add_child(row)
		var l := SleepType.label(item_words(items[n]), SleepType.text(500), 16, SleepType.BONE)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var take := Button.new()
		take.text = "Take"
		take.focus_mode = Control.FOCUS_NONE
		take.custom_minimum_size = Vector2(76, 28)
		take.pressed.connect(_take.bind(n))
		row.add_child(take)
	if items.is_empty(): list.add_child(SleepType.label("Empty", SleepType.text(400), 15, SleepType.BONE_DIM))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	_box_list.add_child(foot)
	var all := Button.new()
	all.text = "Take all but the weapons  (F)"
	all.focus_mode = Control.FOCUS_NONE
	all.pressed.connect(_take.bind(-1))
	foot.add_child(all)
	var shut := Button.new()
	shut.text = "Close  (Esc)"
	shut.focus_mode = Control.FOCUS_NONE
	shut.pressed.connect(_shut_box)
	foot.add_child(shut)
