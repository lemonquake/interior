extends Control
## Survive the Night (0.88): extras.gd on this player's screen: the streak as it builds, salvage and the call-ins' meter
## (small, bottom left), the three cards at dawn, the night's omen to vote on (under the squad's votes), the day's task
## (one line), the rank as it grows.

const Extras := preload("res://scripts/coop/survive/extras.gd")
const Career := preload("res://scripts/coop/survive/career.gd")
const CARD_COLOURS := [Color(.86, .84, .78), Color(.42, .72, 1.0), Color(1.0, .64, .2)]
var hud
var sv
var ex
var session
var _t := 0.0
var _streak := 0
var _streak_t := -10.0
var _salvage := 0
var _gain := 0
var _gain_t := -10.0
var _page: Control
var _cards: HBoxContainer
var _foot: Label
var _reroll: Button
var _page_sig := ""
var _shown_offer := ""
var _omens: VBoxContainer
var _omen_sig := ""
var _toast: Label
var _toast_t := 0.0
var _forge_box: VBoxContainer

func setup(owner) -> void:
	hud = owner
	sv = hud.survive
	ex = sv.extras
	session = sv.session
	name = "ExtrasHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_omens = VBoxContainer.new()
	_omens.add_theme_constant_override("separation", 3)
	hud._vote_btn.get_parent().add_child(_omens)
	_toast = SleepType.label("", SleepType.text(600), 18, SleepType.BONE)
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, .8))
	_toast.add_theme_constant_override("outline_size", 5)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_left = -400
	_toast.offset_right = 400
	_toast.offset_top = 186
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_toast)

func open() -> bool: return _page != null and _page.visible

func toast(words: String, secs := 5.0) -> void:
	_toast.text = words
	_toast_t = secs

func earned(xp: int, r: Array) -> void:
	var up: bool = int(r[1]) > int(r[0])
	toast("+%d XP   •   Rank %d" % [xp, int(r[1])], 6.0)
	if up:
		var fx := InteriorGunFx.of(session.main)
		if fx != null: fx.ui("ui_rank", -7.0)

func _aim_at() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return Vector3.INF
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 90.0, 2)
	q.exclude = [session.main.player.get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3.INF

## True when the key was one of these.
func key(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.is_echo(): return false
	var k := (event as InputEventKey).physical_keycode
	if open():
		if k in [KEY_1, KEY_2, KEY_3]: _take(k - KEY_1)
		elif k == KEY_R: ex.ask("reroll")
		elif k in [KEY_K, KEY_ESCAPE]: shut()
		return true
	if k == KEY_K:
		if not (session.team.get(session.local_id(), {}).get("offer", []) as Array).is_empty(): show_page()
		return true
	if hud.building: return false
	if k in [KEY_6, KEY_7, KEY_8]:
		var which: String = Extras.CALL_ORDER[k - KEY_6]
		var m := float(session.team.get(session.local_id(), {}).get("meter", 0.0))
		if m < float(Extras.CALLS[which][2]): return true
		var at := _aim_at() if which == "barrage" else (session.main.player.global_position as Vector3)
		if at.is_finite():
			ex.ask("call", [which, at])
			toast(str(Extras.CALLS[which][0]), 2.5)
		return true
	if k in [KEY_9, KEY_0] and sv.phase == "day" and not ex.omen_offer.is_empty():
		ex.ask("omen", 0 if k == KEY_9 else 1)
		return true
	return false

## (Phones: the same as the key.)
func _touch(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	key(e)

func _take(n: int) -> void:
	var offer: Array = session.team.get(session.local_id(), {}).get("offer", [])
	if n >= offer.size(): return
	var k := str(offer[n])
	ex.ask("card", n)
	var fx := InteriorGunFx.of(session.main)
	if fx != null: fx.ui("ui_card", -5.0, [1.0, 1.12, 1.26][int(Extras.PERKS[k][2])])
	toast("%s   •   %s" % [Extras.PERKS[k][0], Extras.PERKS[k][1]], 4.0)
	shut()

func show_page() -> void:
	if _page == null: _build_page()
	_page.visible = true
	_page_sig = ""
	_page.modulate.a = 0.0
	_page.create_tween().tween_property(_page, "modulate:a", 1.0, .25)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()

func shut() -> void:
	if not open(): return
	_page.visible = false
	if not session.main.mobile: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_page() -> void:
	_page = Control.new()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_STOP
	var dark := ColorRect.new()
	dark.color = Color(.01, .01, .012, .62)
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(dark)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.add_theme_constant_override("separation", 20)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	_page.add_child(col)
	_cards = HBoxContainer.new()
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("separation", 26)
	col.add_child(_cards)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	col.add_child(row)
	_reroll = Button.new()
	_reroll.focus_mode = Control.FOCUS_NONE
	_reroll.custom_minimum_size = Vector2(250, 44)
	SleepType.style(_reroll, SleepType.street(2), 17)
	_reroll.pressed.connect(func(): ex.ask("reroll"))
	row.add_child(_reroll)
	_foot = SleepType.label("", SleepType.text(500), 15, SleepType.BONE_DIM)
	row.add_child(_foot)
	add_child(_page)

func _refresh() -> void:
	var p: Dictionary = session.team.get(session.local_id(), {})
	var offer: Array = p.get("offer", [])
	if offer.is_empty():
		shut()
		return
	var sig := str(offer) + str(p.get("salvage", 0)) + str(p.get("rerolls", 0))
	if sig == _page_sig: return
	_page_sig = sig
	for c in _cards.get_children():
		_cards.remove_child(c)
		c.queue_free()
	for n in offer.size(): _cards.add_child(_card(n, str(offer[n]), int((p.get("perks", {}) as Dictionary).get(offer[n], 0))))
	var free := int(p.get("rerolls", 0))
	_reroll.text = ("Deal again  (R)   •   %d free" % free) if free > 0 else "Deal again  (R)   •   %d salvage" % Extras.REROLL
	_reroll.disabled = free <= 0 and int(p.get("salvage", 0)) < Extras.REROLL
	_foot.text = "Salvage %d   •   1 / 2 / 3 takes one   •   K  later" % int(p.get("salvage", 0))

func _card(n: int, k: String, have: int) -> Control:
	var spec: Array = Extras.PERKS[k]
	var rare := int(spec[2])
	var c: Color = CARD_COLOURS[rare]
	var b := Button.new()
	b.custom_minimum_size = Vector2(270, 360)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(.045, .04, .038, .97).lerp(Color(c, 1.0), .05 if state == "normal" else .13)
		st.border_color = Color(c, .55 if state == "normal" else 1.0)
		st.set_border_width_all(2)
		st.border_width_top = 6
		st.set_corner_radius_all(4)
		st.shadow_color = Color(c, .0 if state == "normal" else .4)
		st.shadow_size = 0 if state == "normal" else 22
		b.add_theme_stylebox_override(state, st)
	b.pressed.connect(_take.bind(n))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 22)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 12)
	b.add_child(v)
	v.add_child(SleepType.kicker(Extras.RARITY[rare], 14, c, 4))
	var art := Glyph.new()
	art.k = k
	art.c = c
	art.custom_minimum_size = Vector2(0, 130)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art)
	var title := SleepType.label(str(spec[0]), SleepType.serif(), 32, SleepType.BONE)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title)
	var what := SleepType.label(str(spec[1]), SleepType.text(500), 17, Color(SleepType.BONE, .85))
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(what)
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(foot)
	for i in int(spec[3]):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(16, 5)
		pip.color = c if i < have else (Color(c, .55) if i == have else Color(1, 1, 1, .12))
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		foot.add_child(pip)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(gap)
	foot.add_child(SleepType.label(str(n + 1), SleepType.mono(), 22, Color(c, .9)))
	b.pivot_offset = b.custom_minimum_size * .5
	b.scale = Vector2(.9, .9)
	b.modulate.a = 0.0
	var tw := b.create_tween().set_parallel()
	tw.tween_property(b, "scale", Vector2.ONE, .32).set_delay(n * .09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "modulate:a", 1.0, .25).set_delay(n * .09)
	b.mouse_entered.connect(func(): b.create_tween().tween_property(b, "scale", Vector2(1.045, 1.045), .12))
	b.mouse_exited.connect(func(): b.create_tween().tween_property(b, "scale", Vector2.ONE, .14))
	return b

## A card's picture, drawn: a few strokes for what it does.
class Glyph extends Control:
	var k := ""
	var c := Color.WHITE
	func _draw() -> void:
		var m := size * .5
		var r := minf(size.x, size.y) * .42
		draw_circle(m, r * 1.12, Color(c, .07))
		draw_arc(m, r * 1.12, 0, TAU, 48, Color(c, .35), 1.5, true)
		var L := func(a: Vector2, b: Vector2, w := 3.0) -> void: draw_line(m + a * r, m + b * r, c, w, true)
		match k:
			"dmg", "pierce", "head", "burn":
				# a round, point up (through a plate, a head, alight)
				var pts := PackedVector2Array([m + Vector2(-.18, .55) * r, m + Vector2(-.18, -.15) * r, m + Vector2(0, -.7) * r, m + Vector2(.18, -.15) * r, m + Vector2(.18, .55) * r])
				draw_colored_polygon(pts, Color(c, .85))
				if k == "pierce":
					for x in [-.75, .5]: L.call(Vector2(x, .1), Vector2(x + .28, .1))
				elif k == "head": draw_arc(m + Vector2(0, -.25) * r, r * .62, 0, TAU, 32, c, 2.0, true)
				elif k == "burn":
					for s in [-1.0, 1.0]: draw_polyline(PackedVector2Array([m + Vector2(.3 * s, .6) * r, m + Vector2(.62 * s, .1) * r, m + Vector2(.36 * s, -.2) * r, m + Vector2(.52 * s, -.62) * r]), c, 3.0, true)
				else:
					for x in [-.55, .55]: L.call(Vector2(x, .5), Vector2(x, -.1), 2.0)
			"reload":
				draw_arc(m, r * .6, -.4, TAU * .78, 32, c, 4.0, true)
				draw_colored_polygon(PackedVector2Array([m + Vector2(.42, -.5) * r, m + Vector2(.78, -.2) * r, m + Vector2(.4, -.06) * r]), c)
			"move", "adren":
				for i in 3: draw_polyline(PackedVector2Array([m + Vector2(-.5 + i * .4, -.5) * r, m + Vector2(-.1 + i * .4, 0) * r, m + Vector2(-.5 + i * .4, .5) * r]), Color(c, .4 + .3 * i), 4.0, true)
				if k == "adren": L.call(Vector2(-.8, .78), Vector2(.8, .78), 2.0)
			"grip":
				for i in 3: draw_arc(m + Vector2(0, .5) * r, r * (.35 + i * .35), PI * 1.15, PI * 1.85, 24, Color(c, 1.0 - i * .28), 3.5, true)
			"mag":
				draw_rect(Rect2(m + Vector2(-.28, -.65) * r, Vector2(.56, 1.3) * r), c, false, 3.0)
				for i in 4: L.call(Vector2(-.16, -.4 + i * .27), Vector2(.16, -.4 + i * .27))
			"guard", "wind":
				var sh := PackedVector2Array([m + Vector2(0, -.75) * r, m + Vector2(.6, -.48) * r, m + Vector2(.52, .2) * r, m + Vector2(0, .75) * r, m + Vector2(-.52, .2) * r, m + Vector2(-.6, -.48) * r, m + Vector2(0, -.75) * r])
				draw_polyline(sh, c, 3.5, true)
				if k == "wind":
					L.call(Vector2(0, .3), Vector2(0, -.35))
					L.call(Vector2(-.22, -.1), Vector2(0, -.38))
					L.call(Vector2(.22, -.1), Vector2(0, -.38))
			"scav", "salv":
				for i in 3: draw_rect(Rect2(m + Vector2(-.6 + i * .42, .1 - i * .28) * r, Vector2(.34, .5) * r), c, i == 2, -1.0 if i == 2 else 2.5)
				if k == "salv": draw_arc(m + Vector2(.35, -.55) * r, r * .2, 0, TAU, 20, c, 3.0, true)
			"build", "thorns":
				for i in 4: L.call(Vector2(-.6 + i * .4, -.5), Vector2(-.6 + i * .4, .6), 5.0)
				L.call(Vector2(-.75, 0), Vector2(.75, 0), 4.0)
				if k == "thorns":
					for i in 4: draw_colored_polygon(PackedVector2Array([m + Vector2(-.7 + i * .4, -.5) * r, m + Vector2(-.6 + i * .4, -.85) * r, m + Vector2(-.5 + i * .4, -.5) * r]), c)
			"heal", "steal":
				draw_rect(Rect2(m + Vector2(-.14, -.55) * r, Vector2(.28, 1.1) * r), c)
				draw_rect(Rect2(m + Vector2(-.55, -.14) * r, Vector2(1.1, .28) * r), c)
				if k == "steal": draw_arc(m, r * .8, 0, TAU, 32, c, 2.0, true)
			"nades":
				draw_circle(m + Vector2(0, .15) * r, r * .42, Color(c, .85))
				draw_rect(Rect2(m + Vector2(-.12, -.5) * r, Vector2(.24, .24) * r), c)
				draw_arc(m + Vector2(.25, -.5) * r, r * .16, 0, TAU, 20, c, 2.5, true)
			"signal":
				for i in 3: draw_arc(m + Vector2(0, .5) * r, r * (.4 + i * .34), PI * 1.25, PI * 1.75, 24, c, 3.5, true)
				draw_circle(m + Vector2(0, .5) * r, r * .12, c)
			"chain":
				draw_polyline(PackedVector2Array([m + Vector2(-.75, -.3) * r, m + Vector2(-.2, -.05) * r, m + Vector2(-.35, .3) * r, m + Vector2(.3, .05) * r, m + Vector2(.15, -.3) * r, m + Vector2(.78, .1) * r]), c, 4.0, true)
			"burst":
				for i in 8:
					var d := Vector2.from_angle(TAU * i / 8.0)
					L.call(d * .28, d * (.8 if i % 2 == 0 else .55), 4.0)

func frame(delta: float) -> void:
	_t += delta
	var p: Dictionary = session.team.get(session.local_id(), {})
	if p.is_empty() or not p.has("perks"): return
	var s := int(p.get("streak", 0))
	if s > _streak: _streak_t = _t
	if s > _streak and s in [10, 20, 30, 50]:
		hud._show_banner("× %d" % s, SleepType.SODIUM)
		var fx := InteriorGunFx.of(session.main)
		if fx != null: fx.ui("ui_card", -9.0, 1.3)
	_streak = s
	var sal := int(p.get("salvage", 0))
	if sal > _salvage:
		_gain = sal - _salvage + (_gain if _t - _gain_t < 1.4 else 0)
		_gain_t = _t
	_salvage = sal
	# A hand dealt: up by itself once nothing is going on (not over building, not in the middle of a fight).
	var offer := str(p.get("offer", []))
	if offer != "[]" and offer != _shown_offer and sv.phase == "day" and not hud.building and not hud.blocking() and not session.local_menu and int(p.hp) > 0:
		_shown_offer = offer
		show_page()
	if offer == "[]": _shown_offer = ""
	if open(): _refresh()
	_omen_list()
	_toast_t = maxf(0.0, _toast_t - delta)
	_toast.modulate.a = clampf(_toast_t / .5, 0.0, 1.0)
	queue_redraw()

func _omen_list() -> void:
	var sig := str(ex.omen_offer)
	for id: int in session.team: sig += str(session.team[id].get("omen_vote", -1))
	if sig == _omen_sig: return
	_omen_sig = sig
	for c in _omens.get_children():
		_omens.remove_child(c)
		c.queue_free()
	for n in ex.omen_offer.size():
		var spec: Array = Extras.OMENS[ex.omen_offer[n]]
		var votes := 0
		for id: int in session.team:
			if int(session.team[id].get("omen_vote", -1)) == n: votes += 1
		var mine: bool = int(session.team.get(session.local_id(), {}).get("omen_vote", -1)) == n
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s   %s   ×%.1f salvage%s\n%s" % [["9", "0"][n], spec[0], spec[2], "   •  %d" % votes if votes > 0 else "", spec[1]]
		SleepType.style(b, SleepType.text(500), 13)
		b.modulate = Color(1.0, .85, .55) if mine else Color.WHITE
		b.pressed.connect(func(): ex.ask("omen", n))
		_omens.add_child(b)

func _words(font: Font, words: String, at: Vector2, size: int, col: Color, right := false) -> void:
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var q := at - Vector2(w if right else 0.0, 0)
	draw_string_outline(font, q, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, .75))
	draw_string(font, q, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _draw() -> void:
	var p: Dictionary = session.team.get(session.local_id(), {})
	if p.is_empty() or not p.has("perks") or sv.stage >= sv.OVER: return
	var view := get_viewport_rect().size
	# Salvage and the meter, bottom left: small.
	var y := view.y - 40.0
	_words(SleepType.mono(), str(_salvage), Vector2(30, y), 20, SleepType.SODIUM)
	_words(SleepType.street(1), "salvage", Vector2(30 + SleepType.mono().get_string_size(str(_salvage), HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 7, y), 12, SleepType.BONE_DIM)
	if _t - _gain_t < 1.4: _words(SleepType.mono(), "+%d" % _gain, Vector2(150, y), 16, Color(SleepType.SODIUM, 1.0 - (_t - _gain_t) / 1.4))
	var m := float(p.get("meter", 0.0))
	draw_rect(Rect2(30, y + 9, 200, 4), Color(0, 0, 0, .5))
	draw_rect(Rect2(30, y + 9, 2.0 * m, 4), Color(.55, .8, 1.0, .9))
	var x := 30.0
	for n in 3:
		var c: Array = Extras.CALLS[Extras.CALL_ORDER[n]]
		if m >= float(c[2]):
			var words := "%d %s" % [6 + n, c[0]]
			_words(SleepType.street(1), words, Vector2(x, y + 30), 13, Color(.7, .88, 1.0))
			x += SleepType.street(1).get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16
	# The streak.
	if _streak >= 2:
		var age := _t - _streak_t
		var pop := 1.0 + .35 * exp(-age * 9.0)
		var a := clampf((Extras.STREAK_T - age) / .8, 0.0, 1.0)
		_words(SleepType.serif(), "× %d" % _streak, Vector2(view.x - 46, view.y * .52), int(46 * pop), Color(SleepType.SODIUM.lerp(Color(1.0, .35, .2), clampf(_streak / 25.0, 0, 1)), a), true)
		draw_rect(Rect2(view.x - 136, view.y * .52 + 12, 90.0 * a, 2), Color(SleepType.SODIUM, a * .8))
	if ex.overdrive > 0.0: _words(SleepType.street(2), "Overdrive  %d" % int(ceil(ex.overdrive)), Vector2(view.x * .5 - 60, 100), 18, Color(1.0, .6, .3))
	# The day's task, and the night's omen.
	var ty := 46.0
	if sv.phase == "day" and not (ex.task as Dictionary).is_empty() and not bool(ex.task.get("over", false)):
		var extra := ""
		if str(ex.task.kind) == "cache": extra = "   %d / 3" % int(ex.task.done)
		elif str(ex.task.kind) == "mast": extra = "   %d%%" % int(float(ex.task.t) / 40.0 * 100.0)
		_words(SleepType.text(600), str(Extras.TASKS[str(ex.task.kind)]) + extra, Vector2(30, ty), 17, Color(.98, .78, .4))
	elif sv.phase in ["dusk", "night"] and ex.omen != "calm":
		_words(SleepType.street(2), str(Extras.OMENS[ex.omen][0]), Vector2(30, ty), 17, Color(SleepType.MOON))
	if not (p.get("offer", []) as Array).is_empty() and not open(): _words(SleepType.text(600), "K   •   choose a card", Vector2(30, ty + 26), 16, SleepType.SODIUM)

# ---------------------------------------------------------------- the forge (on the Materializer's page)

func forge_into(box: Control) -> void:
	var me: int = session.local_id()
	var p: Dictionary = session.team.get(me, {})
	if not p.has("forge"): return
	var gun: InteriorGun = session.main.story.gun
	box.add_child(SleepType.kicker("Forge   •   %d salvage" % int(p.get("salvage", 0)), 16, SleepType.SODIUM, 3))
	for cls in ["pistol", "rifle", "shotgun", "sniper"]:
		if not gun.has_weapon(cls): continue
		var w := InteriorArsenal.resolve(str(gun.models[cls]))
		var mk := int((p.forge as Dictionary).get(w, 0))
		var el := str((p.elem as Dictionary).get(w, ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var n := SleepType.label("%s   Mk %d%s" % [InteriorArsenal.display_name(w), mk + 1, "   •   %s" % Extras.ELEMENTS[el][0] if el != "" else ""], SleepType.text(600), 15, SleepType.BONE)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
		if mk < Extras.FORGE_COST.size():
			var b := Button.new()
			b.text = "Mk %d   •   %d" % [mk + 2, Extras.FORGE_COST[mk]]
			b.tooltip_text = "+18% damage, +8% magazine, +5% reload speed"
			b.disabled = int(p.salvage) < int(Extras.FORGE_COST[mk])
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(func(): ex.ask("forge", w))
			row.add_child(b)
		for e: String in Extras.ELEMENTS:
			if e == el: continue
			var be := Button.new()
			be.text = "%s   •   %d" % [Extras.ELEMENTS[e][0], Extras.ELEMENTS[e][1]]
			be.disabled = int(p.salvage) < int(Extras.ELEMENTS[e][1])
			be.focus_mode = Control.FOCUS_NONE
			be.pressed.connect(func(): ex.ask("elem", "%s/%s" % [w, e]))
			row.add_child(be)
