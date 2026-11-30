class_name InteriorInventoryUI
extends CanvasLayer
## 0.78: the inventory screen (I or Tab; Esc or the same key shuts it). The owner asked for "a replica of an inventory
## system from an ARPG like Diablo and Torchlight 2 where the players can see what they are equipping": the survivor
## in the middle, turned with the mouse, wearing what is in the five gear slots round them (and the black backpack
## that is always on), thin lines from each slot to where it sits on the body; the bag of 32 pockets beside them; what
## everything worn adds up to; the item under the pointer on a card with how it compares to what is worn. The Weapons
## tab is the weapons screen (weapons_page.gd).
##
## Mouse: drag an item between pockets, onto a slot to wear it (the slots it can go in pulse green), off a slot to take
## it off, out of the window to drop it on the ground; right-click (or double-click) wears or takes off. Touch: the
## same with a finger (a long press drags), and the buttons under the item's details.
## The world keeps going behind it (a squad game is never paused); the survivor stands still while it is open.

const PANEL := Vector2(1200, 664)
const CELL := 66.0
const GAP := 6.0
const COLS := 8
const GREEN := Color(.42, .95, .52)
const BLUR_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 3.2 * amount).rgb;
	float v = smoothstep(1.15, .25, length(SCREEN_UV - vec2(.5)));
	c = mix(c, c * .28, amount);
	c *= mix(1.0, v, .7 * amount);
	COLOR = vec4(c, 1.0);
}
"""
const SND_OPEN := preload("res://assets/audio/sfx/drawer_open.ogg")
const SND_PICK := preload("res://assets/audio/sfx/ammo_pickup.ogg")
const SND_WEAR := preload("res://assets/audio/sfx/key_pickup.ogg")
const SND_DROP := preload("res://assets/audio/sfx/impactPlate_medium_000.ogg")
const WEAPONS_PAGE := preload("res://scripts/inventory/weapons_page.gd")
const FIGURE := preload("res://scripts/coop/figure.gd")

var main: Node
var inv: InteriorInventory
var is_open := false
var page := "gear"
var _was_playing := false
var _time := 0.0
var _fade := 0.0

var _dim: ColorRect
var _dim_mat: ShaderMaterial
var _root: Control
var _panel: Panel
var _tab_buttons := {}
var _gear_page: Control
var _weapons: Control
var _cells: Array = []
var _slots := {}
var _back_cell: InteriorItemCell
var _count_label: Label
var _stats_box: VBoxContainer
var _details: VBoxContainer
var _details_buttons: HBoxContainer
var _tip: InteriorItemTip
var _lines: Control
var _drop_hint: Label
var _sound: AudioStreamPlayer

var _doll_box: SubViewportContainer
var _doll_vp: SubViewport
var _doll_pivot: Node3D
var _doll_fig
var _doll_cam: Camera3D
var _doll_turn := 0.0
var _doll_spin := 0.0
var _doll_drag := false
var _doll_sig := ""

## The drag in hand: {"from": "bag"|"slot", "key": index or slot, "item": Dictionary, "ghost": Control, "start": Vector2}
var _drag := {}
var _press := {}
var _selected := {}
var _hover_cell: InteriorItemCell
## 0.79: with nothing picked, the details panel shows what the pointer is on (`_preview`, kept a moment after it
## leaves so a sweep across the pockets does not flicker), and the floating card is not needed beside it.
var _preview := {}
var _preview_left := 0.0
var _tab_mark: ColorRect

func _init() -> void:
	layer = 60
	name = "Inventory"

func setup(main_node: Node, inventory: InteriorInventory) -> void:
	main = main_node
	inv = inventory
	inv.changed.connect(_refresh)
	_build()
	visible = false

# ---------------------------------------------------------------- open / shut

## 0.79: the survivor and what they wear made, and both 3D views drawn once, before the screen is first opened (behind
## the loading screen: interior.gd puts it off with InteriorLoadClock.later). Opened cold it was 180 ms in one frame
## and a 60 ms frame after it.
func prepare() -> void:
	if inv == null or main == null or _doll_vp == null: return
	InteriorGearDress.warm()
	_refresh_doll()
	_doll_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _weapons != null: _weapons.prepare()

func can_open() -> bool:
	if main == null or not main.get("started"): return false
	var coop = main.get("coop")
	if coop == null or not coop.active: return false
	if main.menu != null and main.menu.visible: return false
	var dbg = main.get_node_or_null("DebugMenu")
	if dbg != null and bool(dbg.get("open")): return false
	return main.player.playing or is_open

func toggle() -> void:
	if is_open: close()
	elif can_open(): open()

func open(which := "") -> void:
	if is_open: return
	is_open = true
	if which != "": page = which
	visible = true
	_was_playing = main.player.playing
	main.player.playing = false
	main.player.release_object()
	if main.get("touch") != null: main.touch.set_enabled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_page(page)
	_refresh()
	_doll_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_play(SND_OPEN, -16.0)
	_root.process_mode = Node.PROCESS_MODE_INHERIT
	_preview = {}
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_root.modulate.a = 0.0
	_root.scale = Vector2(.97, .97)
	tw.tween_property(_root, "modulate:a", 1.0, .15)
	tw.tween_property(_root, "scale", Vector2.ONE, .2)
	tw.tween_method(_set_fade, 0.0, 1.0, .18)

func close() -> void:
	if not is_open: return
	_cancel_drag()
	_tip.visible = false
	is_open = false
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_root, "modulate:a", 0.0, .11)
	tw.tween_property(_root, "scale", Vector2(.98, .98), .11)
	tw.tween_method(_set_fade, _fade, 0.0, .13)
	tw.chain().tween_callback(func():
		if not is_open:
			visible = false
			# (0.79: shut, its pockets and pages do no work at all.)
			_root.process_mode = Node.PROCESS_MODE_DISABLED
			_doll_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			if _weapons != null: _weapons.shown(false))
	if _was_playing and main.has_method("_play"): main._play()

func _set_fade(v: float) -> void:
	_fade = v
	_dim_mat.set_shader_parameter("amount", v)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not is_open:
		var k := (event as InputEventKey).physical_keycode
		if (k == KEY_I or k == KEY_TAB) and can_open():
			open()
			get_viewport().set_input_as_handled()

## Open, the keys that shut it are taken before anything else sees them (Esc would open the pause as well).

# ---------------------------------------------------------------- building it

func _build() -> void:
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BLUR_SHADER
	_dim_mat.shader = sh
	_dim.material = _dim_mat
	add_child(_dim)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_CENTER)
	_root.size = PANEL
	_root.position = -PANEL * .5
	_root.pivot_offset = PANEL * .5
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_panel = Panel.new()
	var ps := SleepType.panel(0, 0, 2)
	ps.bg_color = Color(.028, .025, .027, .965)
	ps.shadow_size = 40
	_panel.add_theme_stylebox_override("panel", ps)
	_panel.size = PANEL
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_panel)
	_panel.draw.connect(_draw_panel)
	# Header: the two tabs, the close mark.
	var x := 28.0
	for t: Array in [["gear", "Inventory"], ["weapons", "Weapons"]]:
		var b := _tab(str(t[1]))
		b.position = Vector2(x, 14)
		var which: String = t[0]
		b.pressed.connect(func(): _show_page(which))
		_panel.add_child(b)
		_tab_buttons[which] = b
		x += b.get_combined_minimum_size().x + 26
	# 0.79: a sodium rule under the page shown, sliding to the other when it changes.
	_tab_mark = ColorRect.new()
	_tab_mark.color = SleepType.SODIUM
	_tab_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_mark.size = Vector2(10, 2)
	_tab_mark.position = Vector2(28, 56)
	_panel.add_child(_tab_mark)
	var shut := _flat_button("×", SleepType.text(400), 30)
	shut.position = Vector2(PANEL.x - 54, 8)
	shut.size = Vector2(40, 40)
	shut.pressed.connect(close)
	_panel.add_child(shut)
	_gear_page = Control.new()
	_gear_page.position = Vector2(0, 64)
	_gear_page.size = PANEL - Vector2(0, 64)
	_gear_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_gear_page)
	_build_doll()
	_build_bag()
	_weapons = WEAPONS_PAGE.new()
	_weapons.position = Vector2(0, 64)
	_weapons.size = PANEL - Vector2(0, 64)
	_panel.add_child(_weapons)
	_weapons.setup(self)
	_tip = InteriorItemTip.new()
	_tip.visible = false
	_tip.z_index = 20
	add_child(_tip)
	_drop_hint = SleepType.kicker("Drop on the ground", 14, Color(SleepType.SODIUM, .95), 3)
	_drop_hint.visible = false
	add_child(_drop_hint)
	_sound = AudioStreamPlayer.new()
	_sound.bus = "Master"
	add_child(_sound)
	_root.process_mode = Node.PROCESS_MODE_DISABLED

func _tab(words: String) -> Button:
	var b := _flat_button(words.to_upper(), SleepType.street(3), 24)
	b.toggle_mode = true
	return b

func _flat_button(words: String, font: Font, size: int) -> Button:
	var b := Button.new()
	b.text = words
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	SleepType.style(b, font, size, Color(SleepType.BONE, .5))
	b.add_theme_color_override("font_hover_color", SleepType.BONE)
	b.add_theme_color_override("font_pressed_color", SleepType.SODIUM)
	b.add_theme_color_override("font_hover_pressed_color", SleepType.SODIUM)
	return b

## Buttons under the item's details: dark plates with a bone hairline, sodium on hover.
static func plate_button(words: String, wide := 0.0) -> Button:
	var b := Button.new()
	b.text = words.to_upper()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	SleepType.style(b, SleepType.street(2), 15, SleepType.BONE)
	for st: Array in [["normal", Color(.08, .072, .068, .97), Color(SleepType.BONE, .14)], ["hover", Color(.16, .1, .05, .98), Color(SleepType.SODIUM, .8)],
			["pressed", Color(.22, .12, .04, 1.0), SleepType.SODIUM], ["disabled", Color(.05, .045, .045, .8), Color(SleepType.BONE, .05)]]:
		var s := StyleBoxFlat.new()
		s.bg_color = st[1]
		s.border_color = st[2]
		s.set_border_width_all(1)
		s.content_margin_left = 14
		s.content_margin_right = 14
		s.content_margin_top = 6
		s.content_margin_bottom = 6
		b.add_theme_stylebox_override(str(st[0]), s)
	b.add_theme_color_override("font_hover_color", SleepType.SODIUM)
	b.add_theme_color_override("font_disabled_color", Color(SleepType.BONE, .25))
	if wide > 0.0: b.custom_minimum_size.x = wide
	return b

func _draw_panel() -> void:
	# The header's rule, and a faint grain of lines across the panel (the bag's canvas).
	_panel.draw_line(Vector2(24, 58), Vector2(PANEL.x - 24, 58), Color(SleepType.BONE, .08), 1.0)
	var y := 70.0
	while y < PANEL.y:
		_panel.draw_line(Vector2(2, y), Vector2(PANEL.x - 2, y), Color(1, 1, 1, .008), 1.0)
		y += 4.0
	if page == "gear":
		_panel.draw_line(Vector2(516, 84), Vector2(516, PANEL.y - 22), Color(SleepType.BONE, .06), 1.0)

func _show_page(which: String) -> void:
	var changed := which != page or _tab_mark.size.x < 20.0
	page = which
	_preview = {}
	for k: String in _tab_buttons:
		var b: Button = _tab_buttons[k]
		b.button_pressed = k == which
		b.add_theme_color_override("font_color", SleepType.SODIUM if k == which else Color(SleepType.BONE, .45))
	var tb: Button = _tab_buttons[which]
	var mark_at := Vector2(tb.position.x + 4.0, 56.0)
	var mark_w := tb.get_combined_minimum_size().x - 8.0
	if changed and is_open and _tab_mark.size.x >= 20.0:
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(_tab_mark, "position", mark_at, .16)
		tw.tween_property(_tab_mark, "size:x", mark_w, .16)
	else:
		_tab_mark.position = mark_at
		_tab_mark.size.x = mark_w
	_gear_page.visible = which == "gear"
	_weapons.visible = which == "weapons"
	_weapons.shown(which == "weapons" and is_open)
	_doll_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if which == "gear" and is_open else SubViewport.UPDATE_DISABLED
	_tip.visible = false
	_panel.queue_redraw()
	if which == "weapons": _weapons.refresh()

# ---------------------------------------------------------------- the survivor and the five slots

const DOLL_RECT := Rect2(24, 18, 480, 420)
const SLOT_SIZE := 70.0
## Where each slot sits round the survivor (in the doll's rect), and the bone its line goes to.
const SLOT_AT := {"head": [Vector2(0, 22), "head"], "shoulder": [Vector2(0, 132), "upper_arm.L"], "body": [Vector2(0, 242), "chest"],
	"lower": [Vector2(410, 132), "thigh.R"], "feet": [Vector2(410, 242), "foot.R"]}
const BACK_AT := Vector2(410, 22)
## Where each slot's line may land: [bone, next bone, how far toward it]; the one on the slot's side wins.
const LINE_TO := {
	"head": [["head", "", 0.0]],
	"shoulder": [["upper_arm.L", "forearm.L", .12], ["upper_arm.R", "forearm.R", .12]],
	"body": [["chest", "neck", .35]],
	"lower": [["thigh.L", "shin.L", .4], ["thigh.R", "shin.R", .4]],
	"feet": [["foot.L", "toe.L", .4], ["foot.R", "toe.R", .4]],
}

func _build_doll() -> void:
	var frame := Control.new()
	frame.position = DOLL_RECT.position
	frame.size = DOLL_RECT.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_page.add_child(frame)
	_doll_box = SubViewportContainer.new()
	_doll_box.stretch = true
	_doll_box.position = Vector2(80, 0)
	_doll_box.size = Vector2(320, 420)
	_doll_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_doll_box.mouse_default_cursor_shape = Control.CURSOR_DRAG
	frame.add_child(_doll_box)
	_doll_box.gui_input.connect(_doll_input)
	_doll_vp = SubViewport.new()
	_doll_vp.own_world_3d = true
	_doll_vp.transparent_bg = true
	_doll_vp.msaa_3d = Viewport.MSAA_4X
	_doll_vp.size = Vector2i(640, 840)
	_doll_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_doll_box.add_child(_doll_vp)
	_stage(_doll_vp, 1.0, false)
	_doll_cam = Camera3D.new()
	_doll_cam.fov = 30.0
	_doll_cam.position = Vector3(0, 1.0, 3.9)
	_doll_vp.add_child(_doll_cam)
	_doll_cam.look_at(Vector3(0, .92, 0), Vector3.UP)
	_doll_pivot = Node3D.new()
	_doll_vp.add_child(_doll_pivot)
	_lines = Control.new()
	_lines.size = DOLL_RECT.size
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_lines)
	_lines.draw.connect(_draw_lines)
	for slot: String in InteriorItems.SLOTS:
		var c := _make_cell("slot", slot, SLOT_SIZE)
		c.position = SLOT_AT[slot][0]
		c.glyph = slot
		frame.add_child(c)
		_slots[slot] = c
		var cap := SleepType.kicker(InteriorItems.SLOT_NAMES[slot], 11, Color(SleepType.BONE, .42), 2)
		cap.position = c.position + Vector2(0, SLOT_SIZE + 4)
		cap.size = Vector2(SLOT_SIZE, 14)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		frame.add_child(cap)
	_back_cell = _make_cell("back", "back", SLOT_SIZE)
	_back_cell.position = BACK_AT
	_back_cell.locked = true
	_back_cell.set_item({"id": InteriorItems.BACKPACK, "r": 0, "m": {}})
	frame.add_child(_back_cell)
	var bcap := SleepType.kicker("Back", 11, Color(SleepType.BONE, .42), 2)
	bcap.position = BACK_AT + Vector2(0, SLOT_SIZE + 4)
	bcap.size = Vector2(SLOT_SIZE, 14)
	bcap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frame.add_child(bcap)
	# What it all adds up to.
	var stats_panel := PanelContainer.new()
	var sps := StyleBoxFlat.new()
	sps.bg_color = Color(.045, .04, .04, .7)
	sps.border_color = Color(SleepType.BONE, .07)
	sps.border_width_top = 1
	sps.content_margin_left = 18
	sps.content_margin_right = 18
	sps.content_margin_top = 10
	sps.content_margin_bottom = 10
	stats_panel.add_theme_stylebox_override("panel", sps)
	stats_panel.position = Vector2(24, 450)
	stats_panel.size = Vector2(480, 130)
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_page.add_child(stats_panel)
	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 2)
	stats_panel.add_child(_stats_box)

## A small studio for a 3D view: a warm sodium key from above and in front, a cold moon rim behind, a soft fill,
## glow on (the green of a mount that can take what is dragged), and a dark floor disc to stand on.
static func _stage(vp: SubViewport, scale_floor: float, neutral := false) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.55, .55, .6)
	env.ambient_light_energy = .3 if neutral else .35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if neutral:
		# A product shot: metal and glass need something to reflect (a dim studio sky with a bright strip
		# overhead), the background stays see-through. Without it a black rifle reads flat grey.
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(.3, .31, .34)
		sky_mat.sky_horizon_color = Color(.16, .15, .15)
		sky_mat.ground_horizon_color = Color(.08, .075, .07)
		sky_mat.ground_bottom_color = Color(.02, .02, .02)
		sky_mat.sky_curve = .35
		sky_mat.sun_angle_max = 8.0
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.sky = sky
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.glow_enabled = true
	env.glow_intensity = .9
	env.glow_bloom = .05
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, .6)
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, .93, .84) if neutral else Color(1.0, .78, .55)
	key.light_energy = 1.25 if neutral else 1.55
	key.rotation_degrees = Vector3(-38, 28, 0)
	key.shadow_enabled = true
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(.6, .72, 1.0)
	rim.light_energy = 1.7 if neutral else 1.3
	rim.rotation_degrees = Vector3(-18, 200, 0)
	vp.add_child(rim)
	var fill := OmniLight3D.new()
	fill.light_color = Color(.9, .88, .95)
	fill.light_energy = .5
	fill.omni_range = 8.0
	fill.position = Vector3(-2.2, 1.4, 2.4)
	vp.add_child(fill)
	if scale_floor > 0.0:
		var disc := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(1.6, 1.6) * scale_floor
		disc.mesh = q
		var m := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded, blend_mix, depth_draw_never, cull_disabled;\nvoid fragment(){ float d = length(UV - vec2(.5)) * 2.0; ALBEDO = vec3(0.0); ALPHA = .75 * smoothstep(1.0, .15, d); }"
		m.shader = sh
		disc.material_override = m
		vp.add_child(disc)

func _doll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT: _doll_drag = mb.pressed
	elif event is InputEventMouseMotion and _doll_drag:
		_doll_spin += (event as InputEventMouseMotion).relative.x * .012
	elif event is InputEventScreenDrag:
		_doll_spin += (event as InputEventScreenDrag).relative.x * .012

## The survivor as the squad sees them: their character, outfit and hair, and what they wear.
func _refresh_doll() -> void:
	var coop = main.get("coop")
	var who := "Alex"
	var outfit := "default"
	var hair := "default"
	var hair_color := 0
	if coop != null:
		var slot := int(coop.preferred)
		if coop.peer != null and coop.team.has(coop.local_id()): slot = int(coop.team[coop.local_id()].slot)
		who = coop.NAMES[clampi(slot, 0, 4)]
		outfit = str(coop.custom_outfit)
		hair = str(coop.custom_hair)
		hair_color = int(coop.custom_hair_color)
	var sig := "%s/%s/%s/%d" % [who, outfit, hair, hair_color]
	if sig != _doll_sig or _doll_fig == null or not is_instance_valid(_doll_fig):
		_doll_sig = sig
		if _doll_fig != null and is_instance_valid(_doll_fig): _doll_fig.queue_free()
		_doll_fig = FIGURE.new()
		_doll_pivot.add_child(_doll_fig)
		_doll_fig.setup(FIGURE.asset_for(who, outfit), Vector3.ZERO, "", false)
		_doll_fig.apply_hair(hair, hair_color, who)
		_doll_fig._drive_by_hand(false)
		_doll_fig.pose("idle")
	_doll_fig.apply_gear(inv.worn_ids())

func _draw_lines() -> void:
	if _doll_fig == null or not is_instance_valid(_doll_fig) or _doll_fig.skeleton == null: return
	var sk: Skeleton3D = _doll_fig.skeleton
	var vp_scale := _doll_box.size / Vector2(_doll_vp.size)
	for slot: String in InteriorItems.SLOTS:
		var c: InteriorItemCell = _slots[slot]
		var left_side := c.position.x < 200
		# The line goes to the near side of the body (whichever arm, thigh or foot is on the slot's side as the
		# survivor turns), so no line crosses the figure.
		var p := Vector2.INF
		for spot: Array in LINE_TO[slot]:
			var bi := sk.find_bone(str(spot[0]))
			var bj := sk.find_bone(str(spot[1])) if spot[1] != "" else -1
			if bi < 0: continue
			var at := sk.get_bone_global_pose(bi).origin
			if bj >= 0: at = at.lerp(sk.get_bone_global_pose(bj).origin, float(spot[2]))
			var world := sk.global_transform * at
			if _doll_cam.is_position_behind(world): continue
			var q := _doll_cam.unproject_position(world) * vp_scale + _doll_box.position
			if not p.is_finite() or (q.x < p.x if left_side else q.x > p.x): p = q
		if not p.is_finite(): continue
		var from := c.position + Vector2(SLOT_SIZE if left_side else 0.0, SLOT_SIZE * .5)
		var worn: bool = inv.worn.get(slot) is Dictionary
		var col := Color(InteriorItems.rarity_color(inv.worn[slot]), .55) if worn else Color(SleepType.BONE, .12)
		if c.target == 1: col = Color(GREEN, .5 + .4 * sin(_time * 6.0))
		var mid := Vector2(lerpf(from.x, p.x, .35), from.y)
		_lines.draw_line(from, mid, col, 1.0, true)
		_lines.draw_line(mid, p, col, 1.0, true)
		_lines.draw_circle(p, 2.5 if worn else 2.0, col)
		_lines.draw_arc(p, 5.0 + 1.5 * sin(_time * 2.0), 0, TAU, 16, Color(col, col.a * .5), 1.0)

# ---------------------------------------------------------------- the bag

const BAG_AT := Vector2(540, 52)

func _build_bag() -> void:
	var head := SleepType.kicker("Bag", 18, Color(SleepType.BONE, .8), 3)
	head.position = Vector2(540, 14)
	_gear_page.add_child(head)
	_count_label = SleepType.label("", SleepType.mono(), 17, Color(SleepType.BONE, .6))
	_count_label.position = Vector2(600, 14)
	_gear_page.add_child(_count_label)
	var sort := plate_button("Sort")
	sort.position = Vector2(540 + COLS * (CELL + GAP) - GAP - 74, 8)
	sort.custom_minimum_size = Vector2(74, 30)
	sort.pressed.connect(func():
		# 0.79: the pockets whose contents changed flash, so the sort is seen to happen.
		var before: Array = []
		for c in _cells: before.append(str((c as InteriorItemCell).item.id) if (c as InteriorItemCell).item != null else "")
		_selected = {}
		inv.sort()
		for i in _cells.size():
			var c: InteriorItemCell = _cells[i]
			var now := str(c.item.id) if c.item != null else ""
			if now != str(before[i]) and now != "": c.flash = .55
		_play(SND_PICK, -20.0))
	_gear_page.add_child(sort)
	for i in InteriorItems.BAG_SIZE:
		var c := _make_cell("bag", i, CELL)
		c.position = BAG_AT + Vector2((i % COLS) * (CELL + GAP), (i / COLS) * (CELL + GAP))
		_gear_page.add_child(c)
		_cells.append(c)
	# The item last picked: its card, and what can be done with it.
	var details_panel := PanelContainer.new()
	var dps := StyleBoxFlat.new()
	dps.bg_color = Color(.045, .04, .04, .7)
	dps.border_color = Color(SleepType.BONE, .07)
	dps.border_width_top = 1
	dps.content_margin_left = 18
	dps.content_margin_right = 18
	dps.content_margin_top = 12
	dps.content_margin_bottom = 12
	details_panel.add_theme_stylebox_override("panel", dps)
	details_panel.position = Vector2(540, BAG_AT.y + 4 * (CELL + GAP) + 10)
	details_panel.size = Vector2(COLS * (CELL + GAP) - GAP, 230)
	details_panel.clip_contents = true
	details_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_page.add_child(details_panel)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	details_panel.add_child(dv)
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 2)
	_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(_details)
	_details_buttons = HBoxContainer.new()
	_details_buttons.add_theme_constant_override("separation", 8)
	dv.add_child(_details_buttons)

func _make_cell(kind: String, key, side: float) -> InteriorItemCell:
	var c := InteriorItemCell.new()
	c.kind = kind
	c.key = key
	c.size = Vector2(side, side)
	c.custom_minimum_size = c.size
	c.pressed.connect(_cell_pressed)
	c.released.connect(_cell_released)
	c.hovered.connect(_cell_hovered)
	return c

func _refresh() -> void:
	if inv == null: return
	for i in _cells.size():
		(_cells[i] as InteriorItemCell).set_item(inv.bag[i])
	for slot: String in _slots:
		(_slots[slot] as InteriorItemCell).set_item(inv.worn.get(slot))
	_count_label.text = "%d / %d" % [inv.count(), InteriorItems.BAG_SIZE]
	_count_label.add_theme_color_override("font_color", Color(SleepType.RUST, .95) if inv.full() else Color(SleepType.BONE, .6))
	_refresh_stats()
	if _doll_vp != null and is_open: _refresh_doll()
	_refresh_selected()
	if _weapons != null and _weapons.visible: _weapons.refresh()

func _refresh_stats() -> void:
	for c in _stats_box.get_children(): c.queue_free()
	var t := inv.totals()
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.add_child(SleepType.label("%d" % int(t.armor), SleepType.mono(), 34, SleepType.BONE))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	col.add_child(SleepType.kicker("Armor", 13, Color(SleepType.BONE, .6), 2))
	col.add_child(SleepType.label("Damage taken  -%d%%" % roundi(InteriorItems.reduction(float(t.armor)) * 100.0), SleepType.text(500), 14, InteriorItemTip.GREEN if int(t.armor) > 0 else Color(SleepType.BONE, .4)))
	top.add_child(col)
	_stats_box.add_child(top)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 0)
	for k: String in ["move", "reload", "recoil", "handling"]:
		var v := int(t.get(k, 0))
		var row := HBoxContainer.new()
		row.custom_minimum_size.x = 200
		var l := SleepType.label(InteriorItems.STAT_NAMES[k], SleepType.text(500), 14, Color(SleepType.BONE, .62))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(SleepType.label("%+d%%" % v, SleepType.mono(), 15, InteriorItemTip.GREEN if v > 0 else (InteriorItemTip.RED if v < 0 else Color(SleepType.BONE, .4))))
		grid.add_child(row)
	_stats_box.add_child(grid)

## The details panel: the last item picked (in the bag or worn) and its buttons; with nothing picked, the item under
## the pointer (0.79), its comparison and what a right-click does.
func _refresh_selected() -> void:
	for c in _details.get_children():
		_details.remove_child(c)
		c.queue_free()
	for c in _details_buttons.get_children(): c.queue_free()
	for c in _cells + _slots.values(): (c as InteriorItemCell).selected = false
	var picked := not _selected.is_empty()
	var showing: Dictionary = _selected if picked else _preview
	var item = _item_of(showing)
	if not item is Dictionary:
		_details.add_child(SleepType.label("Nothing picked", SleepType.text(500), 15, Color(SleepType.BONE, .3)))
		return
	var cell := _selected_cell()
	if cell != null: cell.selected = true
	var worn := {}
	if InteriorItems.is_gear(item) and str(showing.from) == "bag":
		var w = inv.worn.get(InteriorItems.slot_of(item))
		if w is Dictionary: worn = w
	if not picked:
		InteriorItemTip.fill(_details, item, worn, _hint_for(str(showing.from), item), true)
		return
	InteriorItemTip.fill(_details, item, worn, "", true)
	if str(_selected.from) == "slot":
		var off := plate_button("Take off")
		off.pressed.connect(func(): _unwear(str(_selected.key), -1))
		off.disabled = inv.full()
		_details_buttons.add_child(off)
	elif InteriorItems.is_gear(item):
		var on := plate_button("Wear")
		on.pressed.connect(func(): _wear(int(_selected.key)))
		_details_buttons.add_child(on)
	else:
		var fit := plate_button("Fit to a weapon")
		fit.pressed.connect(func():
			_show_page("weapons")
			_weapons.pick_attachment(int(_selected.key)))
		_details_buttons.add_child(fit)
	if str(_selected.from) == "bag":
		var drop := plate_button("Drop")
		drop.pressed.connect(func(): _drop(int(_selected.key)))
		_details_buttons.add_child(drop)

func _selected_item():
	return _item_of(_selected)

func _item_of(sel: Dictionary):
	if sel.is_empty(): return null
	if str(sel.from) == "bag": return inv.bag[int(sel.key)]
	if str(sel.from) == "slot": return inv.worn.get(str(sel.key))
	return null

## The line under an item's card: what a right-click does with it.
static func _hint_for(from: String, item: Dictionary) -> String:
	if from == "bag": return "Right-click to wear" if InteriorItems.is_gear(item) else "Right-click to fit to a weapon"
	if from == "slot": return "Right-click to take off"
	return ""

func _selected_cell() -> InteriorItemCell:
	if _selected.is_empty(): return null
	if str(_selected.from) == "bag": return _cells[int(_selected.key)]
	return _slots.get(str(_selected.key))

# ---------------------------------------------------------------- what the hands do

func _wear(i: int) -> void:
	var item = inv.bag[i]
	if not item is Dictionary or not InteriorItems.is_gear(item): return
	var slot := InteriorItems.slot_of(item)
	if inv.equip(i):
		(_slots[slot] as InteriorItemCell).flash = 1.0
		_selected = {"from": "slot", "key": slot}
		_play(SND_WEAR, -12.0)
		_refresh_selected()

func _unwear(slot: String, at: int) -> void:
	if inv.unequip(slot, at):
		_selected = {}
		_play(SND_PICK, -14.0)
		_refresh_selected()

func _drop(i: int) -> void:
	var item := inv.take(i)
	if item.is_empty(): return
	var coop = main.get("coop")
	if coop != null and coop.active: coop.drop_item(InteriorItems.drop_kind(item))
	_selected = {}
	_play(SND_DROP, -14.0)
	_refresh_selected()

func _cell_pressed(c: InteriorItemCell, button: int, double: bool) -> void:
	if c.kind == "back": return
	if button == MOUSE_BUTTON_LEFT:
		if double:
			_quick(c)
			return
		if c.item != null:
			_press = {"cell": c, "at": get_viewport().get_mouse_position()}
			_selected = {"from": c.kind, "key": c.key}
			_preview = {}
			_refresh_selected()
		elif not _selected.is_empty():
			# (0.79: a click on an empty pocket lets go of what was picked.)
			_selected = {}
			_refresh_selected()
	elif button == MOUSE_BUTTON_RIGHT:
		_quick(c)

## Right-click or double-click: wear it, take it off, or (an attachment) to the weapons screen with it.
func _quick(c: InteriorItemCell) -> void:
	if c.item == null: return
	if c.kind == "bag":
		if InteriorItems.is_gear(c.item): _wear(int(c.key))
		else:
			_show_page("weapons")
			_weapons.pick_attachment(int(c.key))
	elif c.kind == "slot":
		_unwear(str(c.key), -1)

func _cell_released(_c: InteriorItemCell, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT and not _drag.is_empty(): _end_drag()
	_press = {}

func _cell_hovered(c: InteriorItemCell, on: bool) -> void:
	_hover_cell = c if on else (null if _hover_cell == c else _hover_cell)
	if not on or c.item == null or not _drag.is_empty():
		_tip.visible = false
		# (The preview stays a moment after the pointer leaves: no flicker across the gaps between pockets.)
		if not _preview.is_empty() and _preview.get("cell") == c: _preview_left = .22
		return
	if _selected.is_empty() and page == "gear" and (c.kind == "bag" or c.kind == "slot"):
		_preview = {"from": c.kind, "key": c.key, "cell": c}
		_preview_left = 0.0
		_tip.visible = false
		_refresh_selected()
		return
	var worn := {}
	var hint := ""
	if c.kind == "bag" and InteriorItems.is_gear(c.item):
		var w = inv.worn.get(InteriorItems.slot_of(c.item))
		if w is Dictionary: worn = w
		hint = "Right-click to wear"
	elif c.kind == "bag": hint = "Right-click to fit to a weapon"
	elif c.kind == "slot": hint = "Right-click to take off"
	_tip.show_item(c.item, worn, hint)
	_tip.visible = true
	_place_tip()

func _place_tip() -> void:
	var m := get_viewport().get_mouse_position()
	var vs := get_viewport().get_visible_rect().size
	var s := _tip.size
	var at := m + Vector2(22, 18)
	if at.x + s.x > vs.x - 8: at.x = m.x - s.x - 18
	if at.y + s.y > vs.y - 8: at.y = vs.y - s.y - 8
	_tip.position = at

# ---------------------------------------------------------------- dragging

func _input(event: InputEvent) -> void:
	if not is_open: return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_I or k == KEY_TAB or k == KEY_ESCAPE:
			if not _drag.is_empty(): _cancel_drag()
			else: close()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		var m := (event as InputEventMouseMotion).position
		if _drag.is_empty() and not _press.is_empty() and m.distance_to(_press.at) > 7.0:
			_begin_drag(_press.cell)
		if not _drag.is_empty():
			_move_drag(m)
		elif _tip.visible:
			_place_tip()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if not _drag.is_empty(): _end_drag()
			_press = {}
			_doll_drag = false

func _begin_drag(c: InteriorItemCell) -> void:
	if c.item == null: return
	_drag = {"from": c.kind, "key": c.key, "item": c.item}
	_tip.visible = false
	var ghost := InteriorItemCell.new()
	ghost.size = Vector2(CELL, CELL) * 1.08
	ghost.set_item(c.item)
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.modulate = Color(1, 1, 1, .92)
	ghost.rotation = -.06
	ghost.pivot_offset = ghost.size * .5
	ghost.z_index = 30
	add_child(ghost)
	_drag.ghost = ghost
	c.dim = true
	c.queue_redraw()
	_play(SND_PICK, -20.0)
	_mark_targets()
	_move_drag(get_viewport().get_mouse_position())

## Every slot and pocket says whether the item in hand can go there.
func _mark_targets() -> void:
	var item: Dictionary = _drag.item
	for slot: String in _slots:
		var c: InteriorItemCell = _slots[slot]
		c.target = 1 if InteriorItems.is_gear(item) and InteriorItems.slot_of(item) == slot else 2
	for c in _cells:
		var cell := c as InteriorItemCell
		if str(_drag.from) == "slot" and cell.item != null:
			cell.target = 1 if InteriorItems.slot_of(cell.item) == str(_drag.key) else 0
		else:
			cell.target = 0
	_weapons.drag_marks(item if InteriorItems.is_attachment(item) else {})

func _move_drag(m: Vector2) -> void:
	_drag["at"] = m
	var g: Control = _drag.ghost
	g.position = m - g.size * .5
	var inside := _panel.get_global_rect().has_point(m)
	_drop_hint.visible = not inside and str(_drag.from) == "bag"
	if _drop_hint.visible: _drop_hint.position = m + Vector2(-60, 40)

func _end_drag() -> void:
	# Where it was let go: the drag's last point (the pointer, or a finger that has no pointer).
	var m: Vector2 = _drag.get("at", get_viewport().get_mouse_position())
	var from := str(_drag.from)
	var key = _drag.key
	var item: Dictionary = _drag.item
	var done := false
	if not _panel.get_global_rect().has_point(m):
		if from == "bag":
			_drop(int(key))
			done = true
	elif page == "weapons":
		done = _weapons.drop_attachment_at(m, item, from, key)
	else:
		for slot: String in _slots:
			var c: InteriorItemCell = _slots[slot]
			if c.get_global_rect().has_point(m) and from == "bag" and InteriorItems.is_gear(item) and InteriorItems.slot_of(item) == slot:
				_wear(int(key))
				done = true
		if not done:
			for i in _cells.size():
				var c: InteriorItemCell = _cells[i]
				if not c.get_global_rect().has_point(m): continue
				if from == "bag":
					if i != int(key):
						inv.move(int(key), i)
						_selected = {"from": "bag", "key": i}
						_play(SND_PICK, -22.0)
				elif from == "slot":
					_unwear(str(key), i)
				done = true
	_cancel_drag()
	_refresh_selected()

func _cancel_drag() -> void:
	if _drag.has("ghost") and is_instance_valid(_drag.ghost): (_drag.ghost as Node).queue_free()
	_drag = {}
	_drop_hint.visible = false
	for c in _cells + _slots.values():
		(c as InteriorItemCell).target = 0
		(c as InteriorItemCell).dim = false
		(c as InteriorItemCell).queue_redraw()
	if _weapons != null: _weapons.drag_marks({})

func dragging() -> Dictionary: return _drag

## For the weapons page: start a drag of an attachment from its list (the same ghost and drop rules).
func begin_drag_from(kind: String, key, item: Dictionary) -> void:
	var fake := InteriorItemCell.new()
	fake.kind = kind
	fake.key = key
	fake.set_item(item)
	_begin_drag(fake)
	fake.free()

func _process(delta: float) -> void:
	if not is_open and _fade <= 0.0: return
	# (Held still with the pointer free for as long as it is open, whatever else asks the game to go on.)
	if is_open:
		if main.player.playing: main.player.playing = false
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_time += delta
	if _preview_left > 0.0:
		_preview_left -= delta
		if _preview_left <= 0.0:
			_preview = {}
			_refresh_selected()
	if is_open and page == "gear" and _doll_fig != null and is_instance_valid(_doll_fig):
		if not _doll_drag: _doll_spin = lerpf(_doll_spin, sin(_time * .35) * .35, 1.0 - exp(-.8 * delta))
		_doll_turn = lerpf(_doll_turn, _doll_spin, 1.0 - exp(-10.0 * delta))
		_doll_pivot.rotation.y = PI + .2 + _doll_turn
		_lines.queue_redraw()

func _play(stream: AudioStream, db: float) -> void:
	_sound.stream = stream
	_sound.volume_db = db
	_sound.pitch_scale = randf_range(.96, 1.05)
	_sound.play()
