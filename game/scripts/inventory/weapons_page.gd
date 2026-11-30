extends Control
## 0.78: the inventory's Weapons tab. The owner: "the player can see the 3D models of their weapons rotating and
## rotatable and ... add in Attachments (3D models of attachments ACTUALLY inserting and equipping into their weapons
## perfectly and animated), all the Attachments that can be equipped will be displayed at the side and the player can
## just Right-click to equip or drag them to the desired weapon where the COMPATIBLE weapon and its attachment place
## will glow and pulse green while dragging an attachment and it will snap ... very comprehensive and detailed ...
## firing rate, recoil (horizontal and vertical), reload time, magazine max ammo, damage, spread, etc. It will show
## the Attachments' additional effects in GREEN and it will reflect to the compatible weapons with Green + the value as
## the player hovers over them and drags, and also it will always show what they can give to the weapon."
##
## Left: the weapons carried, each with its mounts (filled or empty) and, while an attachment is in hand, a green
## pulse and what it would do to that one. Middle: the weapon on a turntable (drag to turn it, the wheel to come
## closer), its mounts marked on it; an attachment slides and clicks into its mount (a muzzle device screws on); the
## mounts' row under it (right-click one to take it off). Right: every figure of the weapon with a bar, what the
## attachment under the pointer or in hand would change in green (better) or red (worse); the attachments in the bag,
## each saying what it gives.

const GREEN := Color(.42, .95, .52)
const RED := Color(.93, .38, .3)
const CLASSES := ["pistol", "rifle", "shotgun", "sniper"]
const SND_IN := preload("res://assets/audio/sfx/gun_mag_in.ogg")
const SND_OUT := preload("res://assets/audio/sfx/gun_mag_out.ogg")
const SND_RACK := preload("res://assets/audio/sfx/gun_rack.ogg")
const SND_NO := preload("res://assets/audio/sfx/gun_dry.ogg")

var ui
var inv: InteriorInventory
var weapon_id := ""
var _gun
var _cards := {}
var _card_box: VBoxContainer
var _title: Label
var _subtitle: Label
var _viewer: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _pivot: Node3D
var _holder: Node3D
var _model: Node3D
var _model_id := ""
var _length := .9
var _mounts := {}
var _att_nodes := {}
var _ghost: Node3D
var _ghost_mat: StandardMaterial3D
var _ghost_id := ""
var _overlay: Control
var _mount_cells := {}
var _rows := {}
var _stats_box: VBoxContainer
var _list: VBoxContainer
var _list_cells := []
var _empty_note: Label
var _row_tip: InteriorItemTip
var _sound: AudioStreamPlayer
var _flashes: Array = []

var _yaw := -.42
var _pitch := -.12
var _yaw_goal := -.42
var _pitch_goal := -.12
var _zoom := 1.0
var _turning := false
var _idle := 0.0
var _time := 0.0
var _hover_att := ""
var _drag_item := {}
var _hover_mount := ""

func setup(owner_ui) -> void:
	ui = owner_ui
	inv = ui.inv
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()

# ---------------------------------------------------------------- building it

func _build() -> void:
	# Left: the carried weapons.
	var lhead := SleepType.kicker("Carried", 16, Color(SleepType.BONE, .75), 3)
	lhead.position = Vector2(28, 14)
	add_child(lhead)
	_card_box = VBoxContainer.new()
	_card_box.position = Vector2(24, 44)
	_card_box.size = Vector2(250, 540)
	_card_box.add_theme_constant_override("separation", 10)
	add_child(_card_box)
	# Middle: the weapon's name, the turntable, the mounts' row.
	_title = SleepType.label("", SleepType.serif(), 34, SleepType.BONE)
	_title.position = Vector2(300, 2)
	_title.size = Vector2(500, 44)
	add_child(_title)
	_subtitle = SleepType.kicker("", 12, Color(SleepType.BONE, .5), 3)
	_subtitle.position = Vector2(302, 44)
	add_child(_subtitle)
	_viewer = SubViewportContainer.new()
	_viewer.stretch = true
	_viewer.position = Vector2(292, 66)
	_viewer.size = Vector2(516, 370)
	_viewer.mouse_filter = Control.MOUSE_FILTER_STOP
	_viewer.mouse_default_cursor_shape = Control.CURSOR_DRAG
	add_child(_viewer)
	_viewer.gui_input.connect(_viewer_input)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.size = Vector2i(1032, 740)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewer.add_child(_vp)
	InteriorInventoryUI._stage(_vp, 0.0, true)
	_cam = Camera3D.new()
	_cam.fov = 26.0
	_cam.near = .01
	_vp.add_child(_cam)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_holder = Node3D.new()
	_pivot.add_child(_holder)
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(GREEN, .4)
	_ghost_mat.emission_enabled = true
	_ghost_mat.emission = GREEN
	_ghost_mat.emission_energy_multiplier = 2.2
	_ghost_mat.no_depth_test = true
	_ghost_mat.render_priority = 2
	_overlay = Control.new()
	_overlay.position = _viewer.position
	_overlay.size = _viewer.size
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)
	var x := 300.0
	for mount: String in InteriorItems.MOUNTS:
		var c := InteriorItemCell.new()
		c.kind = "mount"
		c.key = mount
		c.size = Vector2(76, 76)
		c.position = Vector2(x, 452)
		c.glyph = mount
		c.pressed.connect(_mount_pressed)
		c.hovered.connect(_mount_hovered)
		add_child(c)
		_mount_cells[mount] = c
		var cap := SleepType.kicker(InteriorItems.MOUNT_NAMES[mount], 11, Color(SleepType.BONE, .42), 2)
		cap.position = Vector2(x, 532)
		cap.size = Vector2(76, 14)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(cap)
		x += 102.0
	# Right: the figures, and the attachments in the bag.
	var shead := SleepType.kicker("Figures", 16, Color(SleepType.BONE, .75), 3)
	shead.position = Vector2(830, 14)
	add_child(shead)
	_stats_box = VBoxContainer.new()
	_stats_box.position = Vector2(826, 42)
	_stats_box.size = Vector2(352, 300)
	_stats_box.add_theme_constant_override("separation", 1)
	add_child(_stats_box)
	var ahead := SleepType.kicker("Attachments in the bag", 16, Color(SleepType.BONE, .75), 3)
	ahead.position = Vector2(830, 352)
	add_child(ahead)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(826, 378)
	scroll.size = Vector2(354, 214)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_empty_note = SleepType.label("None in the bag", SleepType.text(500), 14, Color(SleepType.BONE, .3))
	_row_tip = InteriorItemTip.new()
	_row_tip.visible = false
	_row_tip.z_index = 20
	_sound = AudioStreamPlayer.new()
	_sound.bus = "Master"
	add_child(_sound)

func shown(on: bool) -> void:
	if _vp == null: return
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	set_process(on)

# ---------------------------------------------------------------- what is carried

func _carried() -> Array:
	var out: Array = []
	_gun = null
	var main: Node = ui.main
	if main != null and main.get("story") != null and main.story != null: _gun = main.story.get("gun")
	if _gun == null: return out
	for cls: String in CLASSES:
		if _gun.has_weapon(cls): out.append(InteriorArsenal.resolve(str(_gun.models.get(cls, cls))))
	return out

func refresh() -> void:
	var ids := _carried()
	if not weapon_id in ids: weapon_id = ids[0] if not ids.is_empty() else ""
	if _gun != null and weapon_id == "" : weapon_id = ""
	# 0.79: the cards, the list and the figures are made again only when something they show has changed (a tab
	# switch rebuilt all of them: 9 ms in one frame).
	var sig := JSON.stringify([ids, weapon_id, inv.attached, inv.bag, inv.worn_ids()])
	_show_weapon(weapon_id)
	_refresh_mounts()
	if sig == _sig and _card_box.get_child_count() > 0: return
	_sig = sig
	_build_cards(ids)
	_build_list()
	_refresh_stats()

## 0.79: the weapon shown made and drawn once ahead of the first look (inventory_ui.gd `prepare`).
func prepare() -> void:
	refresh()
	if _vp != null: _vp.render_target_update_mode = SubViewport.UPDATE_ONCE

var _sig := ""

func _build_cards(ids: Array) -> void:
	for c in _card_box.get_children(): c.queue_free()
	_cards.clear()
	if ids.is_empty():
		_card_box.add_child(SleepType.label("No weapons carried", SleepType.text(500), 15, Color(SleepType.BONE, .35)))
		return
	for id: String in ids:
		var card := _WeaponCard.new()
		card.page = self
		card.weapon_id = id
		card.custom_minimum_size = Vector2(250, 104)
		_card_box.add_child(card)
		_cards[id] = card

func _select(id: String) -> void:
	if id == weapon_id: return
	weapon_id = id
	_show_weapon(id)
	_build_list()
	_refresh_mounts()
	_refresh_stats()
	for k: String in _cards: (_cards[k] as Control).queue_redraw()
	_play(SND_RACK, -20.0)

# ---------------------------------------------------------------- the turntable

func _show_weapon(id: String) -> void:
	_title.text = InteriorArsenal.display_name(id) if id != "" else ""
	var st := InteriorArsenal.stats(id)
	var cls := InteriorArsenal.class_of(id)
	_subtitle.text = ("%s  ·  %s" % [{"pistol": "Pistol", "rifle": "Rifle", "shotgun": "Shotgun", "sniper": "Sniper rifle"}.get(cls, ""), str(st.get("round", InteriorGun.PROFILES[cls].round))]) if id != "" else ""
	if id == _model_id and _model != null:
		_fit_attachments(false)
		return
	_model_id = id
	if _model != null: _model.queue_free()
	_model = null
	_att_nodes.clear()
	_clear_ghost()
	if id == "": return
	var packed := InteriorGunMounts.model_scene(id)
	if packed == null: return
	_model = packed.instantiate() as Node3D
	_holder.add_child(_model)
	_mounts = InteriorGunMounts.for_weapon(id, _model)
	# Centred on the turntable, the muzzle to the right (pistols are made the other way round).
	var box := _box(_model)
	_length = maxf(box.size.z, .15)
	_holder.rotation.y = PI if cls == "pistol" else 0.0
	_model.position = -box.get_center()
	_zoom = 1.0
	_yaw_goal = -.42
	_pitch_goal = -.12
	_fit_attachments(false)

func _box(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "VisualInstance3D", true, false):
		var v := c as VisualInstance3D
		if not v.visible: continue
		var t := InteriorGunMounts._rel(v, n)
		var b := t * v.get_aabb()
		if first:
			out = b
			first = false
		else: out = out.merge(b)
	return out

func _viewer_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_turning = mb.pressed and ui.dragging().is_empty()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed: _zoom = clampf(_zoom * .9, .45, 1.4)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed: _zoom = clampf(_zoom * 1.1, .45, 1.4)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and _hover_mount != "": _detach(_hover_mount)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _turning:
			_yaw_goal += mm.relative.x * .011
			_pitch_goal = clampf(_pitch_goal + mm.relative.y * .007, -1.1, .9)
			_idle = 0.0
		_hover_mount = _mount_near(mm.position) if not _turning else ""
	elif event is InputEventScreenDrag:
		_yaw_goal += (event as InputEventScreenDrag).relative.x * .011
		_idle = 0.0

func _process(delta: float) -> void:
	if not visible: return
	_time += delta
	_idle += delta
	if _idle > 3.0 and not _turning: _yaw_goal += delta * .32
	_yaw = lerpf(_yaw, _yaw_goal, 1.0 - exp(-9.0 * delta))
	_pitch = lerpf(_pitch, _pitch_goal, 1.0 - exp(-9.0 * delta))
	_pivot.rotation = Vector3(_pitch, _yaw, 0)
	var d := _length * 1.95 * _zoom
	_cam.position = Vector3(d, .04 * _length, 0)
	_cam.look_at(Vector3.ZERO, Vector3.UP)
	if _ghost != null:
		_ghost_mat.albedo_color = Color(GREEN, .22 + .22 * (.5 + .5 * sin(_time * 6.0)))
	for f in _flashes: f.t -= delta
	_flashes = _flashes.filter(func(f): return f.t > 0.0)
	_overlay.queue_redraw()

## A mount's point on the screen (in the viewer's frame).
func _mount_screen(mount: String) -> Vector2:
	var t = _mount_t(mount)
	if t == null or _model == null: return Vector2.INF
	var world: Vector3 = _model.global_transform * (t as Transform3D).origin
	if _cam.is_position_behind(world): return Vector2.INF
	return _cam.unproject_position(world) * (_viewer.size / Vector2(_vp.size))

func _mount_t(mount: String):
	match mount:
		"mag":
			var on: Dictionary = inv.attached_to(weapon_id)
			if on.has("mag") and str(on.mag.id) == "mag_coupler": return _mounts.get("mag_side")
			if InteriorArsenal.class_of(weapon_id) == "shotgun": return _mounts.get("side")
	return _mounts.get(mount)

func _mount_near(p: Vector2) -> String:
	var best := ""
	var bd := 26.0
	for mount: String in InteriorItems.mounts_of(weapon_id):
		var s := _mount_screen(mount)
		if s.is_finite() and s.distance_to(p) < bd:
			bd = s.distance_to(p)
			best = mount
	return best

func _draw_overlay() -> void:
	if weapon_id == "": return
	var font := SleepType.street(2)
	var target := ""
	if not _drag_item.is_empty() and InteriorItems.fits(str(_drag_item.id), weapon_id): target = InteriorItems.slot_of(_drag_item)
	elif _hover_att != "" and InteriorItems.fits(_hover_att, weapon_id): target = str(InteriorItems.ATTACHMENTS[_hover_att].mount)
	var on: Dictionary = inv.attached_to(weapon_id)
	for mount: String in InteriorItems.mounts_of(weapon_id):
		var s := _mount_screen(mount)
		if not s.is_finite(): continue
		var filled := on.has(mount)
		if mount == target:
			var p := .5 + .5 * sin(_time * 6.0)
			_overlay.draw_circle(s, 6.0, Color(GREEN, .9))
			_overlay.draw_arc(s, 12.0 + 5.0 * p, 0, TAU, 32, Color(GREEN, .85 - .5 * p), 2.0, true)
			_overlay.draw_arc(s, 24.0 + 10.0 * p, 0, TAU, 40, Color(GREEN, .35 * (1.0 - p)), 2.0, true)
			_label(font, s + Vector2(16, -14), str(InteriorItems.MOUNT_NAMES[mount]).to_upper(), GREEN)
		elif mount == _hover_mount:
			_overlay.draw_arc(s, 11.0, 0, TAU, 28, Color(SleepType.SODIUM, .9), 2.0, true)
			var words := str(InteriorItems.MOUNT_NAMES[mount]).to_upper()
			if filled: words += "  ·  " + InteriorItems.name_of(on[mount]).to_upper()
			_label(font, s + Vector2(16, -14), words, SleepType.SODIUM)
		elif filled:
			_overlay.draw_circle(s, 3.0, Color(SleepType.SODIUM, .8))
		elif _drag_item.is_empty():
			_overlay.draw_arc(s, 6.0, 0, TAU, 20, Color(SleepType.BONE, .35), 1.2, true)
			_overlay.draw_line(s - Vector2(3, 0), s + Vector2(3, 0), Color(SleepType.BONE, .45), 1.0)
			_overlay.draw_line(s - Vector2(0, 3), s + Vector2(0, 3), Color(SleepType.BONE, .45), 1.0)
	for f in _flashes:
		var s := _mount_screen(str(f.mount))
		if not s.is_finite(): continue
		var k: float = 1.0 - f.t / .6
		_overlay.draw_arc(s, 8.0 + 46.0 * k, 0, TAU, 48, Color(GREEN, .9 * (1.0 - k)), 3.0 * (1.0 - k) + 1.0, true)

func _label(font: Font, at: Vector2, words: String, c: Color) -> void:
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_overlay.draw_rect(Rect2(at + Vector2(-6, -13), Vector2(w + 12, 19)), Color(0, 0, 0, .7))
	_overlay.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, c)

# ---------------------------------------------------------------- attachments on the model

## What is fitted to the weapon shown, on the model. `animate_mount`: the one just fitted slides in.
func _fit_attachments(animate: bool, animate_mount := "") -> void:
	if _model == null: return
	var on: Dictionary = inv.attached_to(weapon_id)
	for mount: String in _att_nodes.keys():
		if not on.has(mount) or str(_att_nodes[mount].get_meta("att")) != str(on[mount].id):
			(_att_nodes[mount] as Node).queue_free()
			_att_nodes.erase(mount)
	for mount: String in on:
		if _att_nodes.has(mount) or _leaving.has(mount): continue
		var id := str(on[mount].id)
		var t = InteriorGunMounts.mount_for(id, _mounts)
		if t == null: continue
		var node := InteriorGunMounts.attachment_model(id)
		node.set_meta("att", id)
		_model.add_child(node)
		_att_nodes[mount] = node
		node.transform = t
		if animate and mount == animate_mount: _slide_in(node, t, id)

## In along its way (from above, below, the front or behind), the last few centimetres slowing into place with a
## small overshoot; a muzzle device turns as it goes, screwed on. A click and a green ring when it seats.
func _slide_in(node: Node3D, t: Transform3D, id: String) -> void:
	var spec: Dictionary = InteriorItems.ATTACHMENTS[id]
	var way: Vector3 = spec.get("insert", Vector3.UP)
	var dist := clampf(_length * .16, .05, .14)
	var spin := bool(spec.get("spin", false))
	var ref: WeakRef = weakref(node)
	var tw := create_tween()
	tw.tween_method(func(k: float):
		var n := ref.get_ref() as Node3D
		if n == null: return
		var off := way * dist * (1.0 - k)
		var turn := Basis(Vector3(0, 0, 1), (1.0 - k) * TAU * 1.5) if spin else Basis.IDENTITY
		n.transform = t * Transform3D(turn, off)
		n.scale = Vector3.ONE * lerpf(.92, 1.0, minf(k * 1.4, 1.0)), 0.0, 1.0, .42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		_play(SND_IN, -8.0)
		_flashes.append({"mount": InteriorItems.slot_of({"id": id}), "t": .6}))

var _leaving := {}
func _slide_out(mount: String, then: Callable) -> void:
	var node: Node3D = _att_nodes.get(mount)
	if node == null or not is_instance_valid(node):
		then.call()
		return
	_att_nodes.erase(mount)
	_leaving[mount] = true
	var id := str(node.get_meta("att"))
	var spec: Dictionary = InteriorItems.ATTACHMENTS[id]
	var way: Vector3 = spec.get("insert", Vector3.UP)
	var t := node.transform
	var dist := clampf(_length * .2, .06, .16)
	_play(SND_OUT, -10.0)
	# Held weakly: a rebuild of the weapon can free the piece while it slides.
	var ref: WeakRef = weakref(node)
	var tw := create_tween()
	tw.tween_method(func(k: float):
		var n := ref.get_ref() as Node3D
		if n == null: return
		n.transform = t * Transform3D(Basis.IDENTITY, way * dist * k)
		n.scale = Vector3.ONE * (1.0 - .5 * k), 0.0, 1.0, .24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_leaving.erase(mount)
		var n := ref.get_ref() as Node3D
		if n != null: n.queue_free()
		then.call())

func _show_ghost(id: String) -> void:
	if id == _ghost_id and _ghost != null: return
	_clear_ghost()
	if id == "" or _model == null or not InteriorItems.fits(id, weapon_id): return
	var t = InteriorGunMounts.mount_for(id, _mounts)
	if t == null: return
	_ghost_id = id
	_ghost = InteriorGunMounts.attachment_model(id)
	_model.add_child(_ghost)
	_ghost.transform = t
	for m in _ghost.find_children("*", "GeometryInstance3D", true, false):
		(m as GeometryInstance3D).material_override = _ghost_mat
		(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _clear_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost): _ghost.queue_free()
	_ghost = null
	_ghost_id = ""

# ---------------------------------------------------------------- fitting and taking off

func _attach(bag_index: int, id: String) -> bool:
	var item = inv.bag[bag_index] if bag_index >= 0 and bag_index < inv.bag.size() else null
	if not item is Dictionary or not InteriorItems.fits(str(item.id), id):
		_play(SND_NO, -10.0)
		return false
	var mount := InteriorItems.slot_of(item)
	var before := weapon_id
	var u := int(item.get("u", -1))
	var go := func():
		# (The bag may have moved meanwhile: the same item, wherever it is now.)
		var at := bag_index if inv.bag[bag_index] is Dictionary and int(inv.bag[bag_index].get("u", -2)) == u else _bag_index_of(item)
		if at >= 0 and inv.attach(at, id):
			if id != before: _select(id)
			_clear_ghost()
			_fit_attachments(true, mount)
			_refresh_mounts()
			_refresh_stats()
			_build_list()
			for k: String in _cards: (_cards[k] as Control).queue_redraw()
			(_mount_cells[mount] as InteriorItemCell).flash = 1.0
	if id == weapon_id and _att_nodes.has(mount): _slide_out(mount, go)
	else:
		if id != weapon_id: _select(id)
		go.call()
	return true

func _detach(mount: String) -> void:
	if not inv.attached_to(weapon_id).has(mount): return
	if inv.full():
		_play(SND_NO, -10.0)
		var coop = ui.main.get("coop")
		if coop != null and coop.active: coop.notice("Your bag is full (%d)." % InteriorItems.BAG_SIZE)
		return
	var wid := weapon_id
	_slide_out(mount, func():
		inv.detach(wid, mount)
		_refresh_mounts()
		_refresh_stats()
		_build_list()
		for k: String in _cards: (_cards[k] as Control).queue_redraw())

func _mount_pressed(c: InteriorItemCell, button: int, double: bool) -> void:
	if c.item == null: return
	if button == MOUSE_BUTTON_RIGHT or double: _detach(str(c.key))
	elif button == MOUSE_BUTTON_LEFT: ui._press = {"cell": c, "at": get_viewport().get_mouse_position()}

func _mount_hovered(c: InteriorItemCell, on: bool) -> void:
	_hover_mount = str(c.key) if on else ""
	if on and c.item != null:
		_row_tip_show(c.item, "Right-click to take off")
	else: _row_tip_hide()

func _refresh_mounts() -> void:
	var have := InteriorItems.mounts_of(weapon_id)
	var on: Dictionary = inv.attached_to(weapon_id)
	for mount: String in _mount_cells:
		var c: InteriorItemCell = _mount_cells[mount]
		c.set_item(on.get(mount))
		c.locked = not mount in have
		c.dim = not mount in have

## The inventory page's "Fit to a weapon": the weapons screen with that attachment picked and shown where it goes.
func pick_attachment(bag_index: int) -> void:
	var item = inv.bag[bag_index] if bag_index >= 0 and bag_index < inv.bag.size() else null
	if not item is Dictionary: return
	if not InteriorItems.fits(str(item.id), weapon_id):
		for id: String in _carried():
			if InteriorItems.fits(str(item.id), id):
				_select(id)
				break
	_hover_att = str(item.id)
	_show_ghost(_hover_att)
	_refresh_stats()

# ---------------------------------------------------------------- dragging (the inventory screen holds the drag)

## An attachment in hand (or {} when the drag ends): where it can go, marked.
func drag_marks(item: Dictionary) -> void:
	_drag_item = item
	for k: String in _cards:
		(_cards[k] as Control).queue_redraw()
	for mount: String in _mount_cells:
		var c: InteriorItemCell = _mount_cells[mount]
		c.target = 0 if item.is_empty() else (1 if InteriorItems.fits(str(item.id), weapon_id) and InteriorItems.slot_of(item) == mount else 2)
	if item.is_empty():
		_clear_ghost()
		_hover_att = ""
	else:
		_hover_att = str(item.id)
		_show_ghost(_hover_att)
	_refresh_stats()

## The drag let go of over this page: fitted where it fell (the turntable or a mount's cell: the weapon shown; a
## weapon's card: that weapon). Returns whether it went anywhere.
func drop_attachment_at(m: Vector2, item: Dictionary, from: String, key) -> bool:
	if not InteriorItems.is_attachment(item): return false
	if from == "mount":
		# A fitted one dragged off its weapon: back into the bag (onto another weapon's card: moved there).
		for id: String in _cards:
			if (_cards[id] as Control).get_global_rect().has_point(m) and id != weapon_id and InteriorItems.fits(str(item.id), id):
				var mount := str(key)
				var wid := weapon_id
				_slide_out(mount, func():
					inv.detach(wid, mount)
					var i := _bag_index_of(item)
					if i >= 0: _attach(i, id))
				return true
		if not _viewer.get_global_rect().has_point(m):
			_detach(str(key))
			return true
		return false
	var index := int(key)
	if _viewer.get_global_rect().has_point(m):
		return _attach(index, weapon_id)
	for mount: String in _mount_cells:
		if (_mount_cells[mount] as Control).get_global_rect().has_point(m):
			return _attach(index, weapon_id)
	for id: String in _cards:
		if (_cards[id] as Control).get_global_rect().has_point(m):
			return _attach(index, id)
	return false

func _bag_index_of(item: Dictionary) -> int:
	for i in inv.bag.size():
		if inv.bag[i] is Dictionary and int(inv.bag[i].get("u", -1)) == int(item.get("u", -2)): return i
	return -1

# ---------------------------------------------------------------- the figures

func _raw(id: String) -> Dictionary:
	var cls := InteriorArsenal.class_of(id)
	var out: Dictionary = (InteriorGun.PROFILES[cls] as Dictionary).duplicate(true)
	var own: Dictionary = InteriorArsenal.stats(id)
	for k: String in own: out[k] = own[k]
	return out

## The rows as fitted now, and as they would be with `att_id` fitted too (in its mount's place).
func _rows_for(id: String, att_id := "") -> Array:
	var on: Dictionary = inv.attached_to(id).duplicate()
	if att_id != "": on[str(InteriorItems.ATTACHMENTS[att_id].mount)] = {"id": att_id}
	return InteriorItems.weapon_rows(InteriorItems.apply(_raw(id), on, inv.worn), InteriorArsenal.class_of(id))

func _refresh_stats() -> void:
	for c in _stats_box.get_children(): c.queue_free()
	_rows.clear()
	if weapon_id == "": return
	var now := _rows_for(weapon_id)
	var bare := InteriorItems.weapon_rows(_raw(weapon_id), InteriorArsenal.class_of(weapon_id))
	var then: Array = []
	var preview := _hover_att != "" and InteriorItems.fits(_hover_att, weapon_id)
	if preview: then = _rows_for(weapon_id, _hover_att)
	for i in now.size():
		var row := _StatRow.new()
		row.page = self
		row.data = now[i]
		row.bare = bare[i]
		row.then = then[i] if preview else []
		row.custom_minimum_size = Vector2(352, 20)
		_stats_box.add_child(row)
		_rows[str(now[i][0])] = row

## Better or worse, and by how much, for one row: [text, better?] ("" when the same).
static func delta_text(a: Array, b: Array) -> Array:
	var va := float(a[2])
	var vb := float(b[2])
	if is_equal_approx(va, vb) or absf(vb - va) < .0001: return ["", true]
	var better := (vb > va) == (str(a[3]) == "hi")
	var pct := (vb - va) / maxf(absf(va), .0001) * 100.0
	return ["%+.0f%%" % pct if absf(pct) >= 1.0 else "%+.2f" % (vb - va), better]

# ---------------------------------------------------------------- the attachments in the bag

func _build_list() -> void:
	for c in _list.get_children():
		if c != _empty_note: c.queue_free()
	if _empty_note.get_parent() == _list: _list.remove_child(_empty_note)
	_list_cells.clear()
	var any := false
	for i in inv.bag.size():
		var item = inv.bag[i]
		if not item is Dictionary or not InteriorItems.is_attachment(item): continue
		any = true
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var fits := InteriorItems.fits(str(item.id), weapon_id)
		var cell := InteriorItemCell.new()
		cell.kind = "att"
		cell.key = i
		cell.custom_minimum_size = Vector2(58, 58)
		cell.size = cell.custom_minimum_size
		cell.set_item(item)
		cell.dim = not fits
		cell.pressed.connect(_list_pressed)
		cell.hovered.connect(_list_hovered)
		row.add_child(cell)
		_list_cells.append(cell)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(SleepType.label(InteriorItems.name_of(item), SleepType.text(600), 15, SleepType.BONE if fits else Color(SleepType.BONE, .4)))
		var lines := InteriorItemTip.effects(str(item.id))
		for line: Array in lines.slice(0, 2):
			col.add_child(SleepType.label(str(line[0]), SleepType.mono(), 12, (GREEN if bool(line[1]) else RED) if fits else Color(SleepType.BONE, .3)))
		if not fits and weapon_id != "":
			col.add_child(SleepType.kicker("Does not fit this weapon", 10, Color(SleepType.RUST, .8), 1))
		row.add_child(col)
		_list.add_child(row)
	if not any: _list.add_child(_empty_note)

func _list_pressed(c: InteriorItemCell, button: int, double: bool) -> void:
	if c.item == null: return
	if button == MOUSE_BUTTON_RIGHT or double:
		_attach(int(c.key), weapon_id)
	elif button == MOUSE_BUTTON_LEFT:
		ui._press = {"cell": c, "at": get_viewport().get_mouse_position()}

func _list_hovered(c: InteriorItemCell, on: bool) -> void:
	if not ui.dragging().is_empty(): return
	if on and c.item != null:
		_hover_att = str(c.item.id)
		_show_ghost(_hover_att)
		_row_tip_show(c.item, "Right-click to fit  ·  drag onto a weapon")
	else:
		_hover_att = ""
		_clear_ghost()
		_row_tip_hide()
	_refresh_stats()
	for k: String in _cards: (_cards[k] as Control).queue_redraw()

func _row_tip_show(item: Dictionary, hint: String) -> void:
	var tip: InteriorItemTip = ui._tip
	tip.show_item(item, {}, hint)
	tip.visible = true
	ui._place_tip()

func _row_tip_hide() -> void:
	(ui._tip as Control).visible = false

func _play(stream: AudioStream, db: float) -> void:
	_sound.stream = stream
	_sound.volume_db = db
	_sound.pitch_scale = randf_range(.95, 1.06)
	_sound.play()

# ---------------------------------------------------------------- a weapon's card

class _WeaponCard extends Control:
	var page
	var weapon_id := ""
	var _hover := 0.0
	var _in := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func(): _in = true)
		mouse_exited.connect(func(): _in = false)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			page._select(weapon_id)
			accept_event()

	func _process(delta: float) -> void:
		var before := _hover
		_hover = move_toward(_hover, 1.0 if _in else 0.0, delta * 7.0)
		if before != _hover or not page._drag_item.is_empty(): queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var t := Time.get_ticks_msec() / 1000.0
		var chosen: bool = page.weapon_id == weapon_id
		var drag: Dictionary = page._drag_item
		var hover_att: String = page._hover_att
		var probe := str(drag.id) if not drag.is_empty() else hover_att
		var fits := probe != "" and InteriorItems.fits(probe, weapon_id)
		draw_rect(r, Color(.06, .055, .052, .96).lerp(Color(.12, .1, .09, .98), _hover * .6))
		if chosen: draw_rect(Rect2(0, 0, 3, r.size.y), SleepType.SODIUM)
		# The weapon's own picture on the right, behind the words; brighter when it is the one shown.
		var pic := InteriorItems.icon("weapon_" + InteriorArsenal.resolve(weapon_id))
		if pic != null:
			var side := r.size.y * 1.3
			draw_texture_rect(pic, Rect2(r.size.x - side - 2.0, (r.size.y - side) * .5, side, side), false,
				Color(1, 1, 1, .95 if chosen else .5 + .3 * _hover))
		var font_s := SleepType.serif()
		var font_k := SleepType.street(2)
		var font_m := SleepType.mono()
		draw_string(font_s, Vector2(14, 32), InteriorArsenal.display_name(weapon_id), HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 23, SleepType.BONE if chosen else Color(SleepType.BONE, .78))
		var cls := InteriorArsenal.class_of(weapon_id)
		draw_string(font_k, Vector2(14, 50), {"pistol": "PISTOL", "rifle": "RIFLE", "shotgun": "SHOTGUN", "sniper": "SNIPER RIFLE"}.get(cls, ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(SleepType.BONE, .45))
		# Its mounts: filled (sodium), empty (a hollow square); none where it has no mount.
		var on: Dictionary = page.inv.attached_to(weapon_id)
		var have := InteriorItems.mounts_of(weapon_id)
		var x := 14.0
		for mount: String in InteriorItems.MOUNTS:
			var sq := Rect2(x, 62, 12, 12)
			if mount in have:
				if on.has(mount): draw_rect(sq, Color(SleepType.SODIUM, .9))
				else: draw_rect(sq, Color(SleepType.BONE, .3), false, 1.0)
			x += 18.0
		# An attachment in hand or under the pointer: a green pulse and what it would do here, or dimmed.
		if probe != "":
			if fits:
				var p := .5 + .5 * sin(t * 6.0)
				if not drag.is_empty():
					draw_rect(r, Color(GREEN, .08 + .1 * p))
					draw_rect(r.grow(-1), Color(GREEN, .5 + .5 * p), false, 2.0)
				var best := _best(probe)
				if best[0] != "":
					draw_string(font_m, Vector2(14, 94), str(best[0]), HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 13, GREEN if bool(best[1]) else RED)
			else:
				draw_rect(r, Color(0, 0, 0, .5))
		elif not on.is_empty():
			draw_string(font_m, Vector2(110, 73), "%d fitted" % on.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(SleepType.BONE, .45))
		draw_rect(r, Color(SleepType.BONE, .08 + .1 * _hover), false, 1.0)

	## The biggest change the attachment would make to this weapon: ["Vertical recoil -25%", better?].
	func _best(att_id: String) -> Array:
		var a: Array = page._rows_for(weapon_id)
		var b: Array = page._rows_for(weapon_id, att_id)
		var best := ["", true]
		var mag := 0.0
		for i in a.size():
			var va := float(a[i][2])
			var vb := float(b[i][2])
			if absf(vb - va) < .0001: continue
			var pct := (vb - va) / maxf(absf(va), .0001) * 100.0
			var better := (vb > va) == (str(a[i][3]) == "hi")
			var score := absf(pct) * (1.0 if better else .5)
			if score > mag:
				mag = score
				best = ["%s  %+.0f%%" % [str(a[i][1]), pct], better]
		return best

# ---------------------------------------------------------------- a figure's row

class _StatRow extends Control:
	var page
	var data: Array = []
	var bare: Array = []
	var then: Array = []
	var _in := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func():
			_in = true
			queue_redraw()
			_tip())
		mouse_exited.connect(func():
			_in = false
			queue_redraw()
			(page.ui._tip as Control).visible = false)

	func _process(_d: float) -> void:
		if not then.is_empty(): queue_redraw()

	func _draw() -> void:
		var t := Time.get_ticks_msec() / 1000.0
		var font := SleepType.text(500)
		var mono := SleepType.mono()
		if _in: draw_rect(Rect2(Vector2(-4, 0), size + Vector2(8, 0)), Color(SleepType.BONE, .05))
		draw_string(font, Vector2(0, 15), str(data[1]), HORIZONTAL_ALIGNMENT_LEFT, 128, 13, Color(SleepType.BONE, .72))
		var bar := Rect2(132, 7, 112, 6)
		draw_rect(bar, Color(SleepType.BONE, .08))
		var top := float(data[5])
		var f_now := clampf(float(data[2]) / top, 0.0, 1.0)
		var f_bare := clampf(float(bare[2]) / top, 0.0, 1.0)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * f_now, bar.size.y)), Color(SleepType.BONE, .62))
		# What the fitted attachments did, against the bare weapon: a sodium tick where it stood before.
		if absf(f_now - f_bare) > .002:
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * f_bare - 1, -2), Vector2(2, bar.size.y + 4)), Color(SleepType.SODIUM, .8))
		var value := str(data[4])
		if not then.is_empty():
			var f_then := clampf(float(then[2]) / top, 0.0, 1.0)
			var d: Array = page.delta_text(data, then)
			if str(d[0]) != "":
				var good: bool = d[1]
				var col: Color = page.GREEN if good else page.RED
				var p := .65 + .35 * sin(t * 6.0)
				var a := minf(f_now, f_then)
				var b := maxf(f_now, f_then)
				draw_rect(Rect2(bar.position + Vector2(bar.size.x * a, 0), Vector2(bar.size.x * (b - a), bar.size.y)), Color(col, p))
				value = str(then[4])
				draw_string(mono, Vector2(318, 15), str(d[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
				draw_string(mono, Vector2(252, 15), value, HORIZONTAL_ALIGNMENT_LEFT, 64, 12, col)
				return
		draw_string(mono, Vector2(252, 15), value, HORIZONTAL_ALIGNMENT_LEFT, 98, 12, SleepType.BONE)

	## More about the row: the figure bare, as fitted, and with the attachment in hand.
	func _tip() -> void:
		var tip: InteriorItemTip = page.ui._tip
		tip.clear()
		var box: VBoxContainer = tip.get_child(0)
		box.add_child(SleepType.label(str(data[1]), SleepType.serif(), 22, SleepType.BONE))
		box.add_child(SleepType.label("Bare weapon  %s" % str(bare[4]), SleepType.mono(), 14, Color(SleepType.BONE, .6)))
		box.add_child(SleepType.label("As fitted  %s" % str(data[4]), SleepType.mono(), 14, SleepType.BONE))
		var d0: Array = page.delta_text(bare, data)
		if str(d0[0]) != "": box.add_child(SleepType.label("Attachments and gear  %s" % str(d0[0]), SleepType.mono(), 13, page.GREEN if bool(d0[1]) else page.RED))
		if not then.is_empty():
			var d: Array = page.delta_text(data, then)
			box.add_child(SleepType.label("With %s  %s  %s" % [InteriorItems.name_of({"id": page._hover_att}), str(then[4]), str(d[0])], SleepType.mono(), 13, page.GREEN if bool(d[1]) else page.RED))
		box.add_child(SleepType.label("Better when %s" % ("higher" if str(data[3]) == "hi" else "lower"), SleepType.text(500), 12, Color(SleepType.BONE, .4)))
		var s := tip.get_theme_stylebox("panel") as StyleBoxFlat
		if s != null: s.border_color = Color(SleepType.RUST, .9)
		tip.shrink()
		tip.visible = true
		page.ui._place_tip()
