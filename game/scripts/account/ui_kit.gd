class_name SleepUIKit
extends RefCounted
## 0.89: the pieces the account screens share (sign-in, Profile, the Sleepy Store, the squad room's cards), cut from the
## same cloth as the multiplayer screens (scripts/coop/lobby_ui.gd): the game's four faces (SleepType), dark panels
## with a hairline, the rust accent, sodium for what is chosen.

const BONE := Color(.9, .88, .84)
const DIM := Color(.6, .6, .62)
const FAINT := Color(.42, .42, .45)
const ACCENT := Color(.72, .36, .1)
const ACCENT_HI := Color(.95, .6, .24)
const GOOD := Color(.2, .66, .36)
const WARN := Color(.9, .62, .2)
const BAD := Color(.86, .22, .2)
const COIN := Color(1.0, .78, .3)
const RARITY := {"common": Color(.62, .64, .68), "rare": Color(.3, .62, 1.0), "epic": Color(.68, .36, .95), "legendary": Color(1.0, .66, .18)}
const RARITY_NAME := {"common": "Common", "rare": "Rare", "epic": "Epic", "legendary": "Legendary"}

static var _theme: Theme

static func box(bg: Color, border := Color(0, 0, 0, 0), width := 0, radius := 3, mx := 14, my := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	s.anti_aliasing = true
	return s

static func font(weight: int, condensed := false, spacing := 0) -> Font:
	return SleepType.street(spacing + 1) if condensed else SleepType.text(clampi(weight, 400, 800))

static func theme() -> Theme:
	if _theme != null: return _theme
	var t := Theme.new()
	t.default_font = font(400)
	t.default_font_size = 16
	t.set_color("font_color", "Label", BONE)
	t.set_font("font", "Button", font(600, true, 1))
	t.set_font_size("font_size", "Button", 16)
	for c in ["font_color", "font_focus_color"]: t.set_color(c, "Button", BONE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(.5, .5, .52))
	t.set_stylebox("normal", "Button", box(Color(1, 1, 1, .05), Color(1, 1, 1, .14), 1, 3, 18, 9))
	t.set_stylebox("hover", "Button", box(Color(1, 1, 1, .1), ACCENT, 1, 3, 18, 9))
	t.set_stylebox("pressed", "Button", box(ACCENT.darkened(.35), ACCENT, 1, 3, 18, 9))
	t.set_stylebox("disabled", "Button", box(Color(1, 1, 1, .025), Color(1, 1, 1, .06), 1, 3, 18, 9))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), Color(1, 1, 1, .35), 1, 3))
	for variant: Array in [["Primary", ACCENT, ACCENT_HI, ACCENT.darkened(.3)], ["Ready", Color(.15, .5, .27), Color(.2, .62, .34), Color(.12, .4, .22)],
			["Coin", Color(.62, .44, .08), Color(.82, .6, .14), Color(.5, .34, .06)]]:
		var n: String = variant[0]
		t.set_type_variation(n, "Button")
		var normal := box(variant[1], (variant[1] as Color).darkened(.45), 0, 3, 22, 10)
		normal.border_width_bottom = 3
		var hover := box(variant[2], (variant[2] as Color).darkened(.45), 0, 3, 22, 10)
		hover.border_width_bottom = 3
		hover.shadow_color = Color(variant[2], .35)
		hover.shadow_size = 10
		t.set_stylebox("normal", n, normal)
		t.set_stylebox("hover", n, hover)
		t.set_stylebox("pressed", n, box(variant[3], Color(0, 0, 0, 0), 0, 3, 22, 10))
		t.set_stylebox("disabled", n, box(Color(.16, .1, .1, .8), Color(1, 1, 1, .05), 1, 3, 22, 10))
		t.set_color("font_color", n, Color.WHITE)
	t.set_type_variation("Ghost", "Button")
	t.set_stylebox("normal", "Ghost", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 10, 6))
	t.set_stylebox("hover", "Ghost", box(Color(1, 1, 1, .07), Color(0, 0, 0, 0), 0, 3, 10, 6))
	t.set_stylebox("pressed", "Ghost", box(Color(1, 1, 1, .12), Color(0, 0, 0, 0), 0, 3, 10, 6))
	t.set_color("font_color", "Ghost", DIM)
	t.set_font_size("font_size", "Ghost", 14)
	t.set_type_variation("Tab", "Button")
	t.set_stylebox("normal", "Tab", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 16, 10))
	t.set_stylebox("hover", "Tab", box(Color(1, 1, 1, .05), Color(0, 0, 0, 0), 0, 0, 16, 10))
	var tab_on := box(Color(1, 1, 1, .06), ACCENT_HI, 0, 0, 16, 10)
	tab_on.border_width_bottom = 3
	t.set_stylebox("pressed", "Tab", tab_on)
	t.set_stylebox("hover_pressed", "Tab", tab_on)
	t.set_color("font_color", "Tab", DIM)
	t.set_color("font_pressed_color", "Tab", Color.WHITE)
	t.set_color("font_hover_pressed_color", "Tab", Color.WHITE)
	t.set_font_size("font_size", "Tab", 17)
	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, .5), Color(1, 1, 1, .12), 1, 3, 14, 11))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, .55), ACCENT, 1, 3, 14, 11))
	t.set_stylebox("read_only", "LineEdit", box(Color(0, 0, 0, .3), Color(1, 1, 1, .06), 1, 3, 14, 11))
	t.set_color("font_color", "LineEdit", BONE)
	t.set_color("font_placeholder_color", "LineEdit", FAINT)
	t.set_color("caret_color", "LineEdit", ACCENT_HI)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, .5))
	t.set_font_size("font_size", "LineEdit", 17)
	var panel := box(Color(.028, .027, .032, .92), Color(1, 1, 1, .065), 1, 4, 18, 14)
	panel.shadow_color = Color(0, 0, 0, .5)
	panel.shadow_size = 18
	t.set_stylebox("panel", "PanelContainer", panel)
	for st in ["normal", "pressed", "hover", "hover_pressed", "focus", "disabled"]: t.set_stylebox(st, "CheckBox", StyleBoxEmpty.new())
	t.set_color("font_hover_color", "CheckBox", BONE)
	t.set_color("font_pressed_color", "CheckBox", BONE)
	t.set_color("font_hover_pressed_color", "CheckBox", BONE)
	t.set_font("font", "CheckBox", font(500))
	t.set_font_size("font_size", "CheckBox", 15)
	t.set_color("font_color", "CheckBox", DIM)
	var grab := box(Color(1, 1, 1, .16), Color(0, 0, 0, 0), 0, 3, 0, 0)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(1, 1, 1, .3), Color(0, 0, 0, 0), 0, 3, 0, 0))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ACCENT, Color(0, 0, 0, 0), 0, 3, 0, 0))
	t.set_stylebox("scroll", "VScrollBar", box(Color(1, 1, 1, .03), Color(0, 0, 0, 0), 0, 3, 3, 0))
	t.set_font("normal_font", "RichTextLabel", font(400))
	t.set_font("bold_font", "RichTextLabel", font(700))
	t.set_font_size("normal_font_size", "RichTextLabel", 15)
	t.set_font_size("bold_font_size", "RichTextLabel", 15)
	t.set_color("default_color", "RichTextLabel", BONE)
	t.set_stylebox("normal", "RichTextLabel", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0, 0))
	t.set_stylebox("panel", "PopupMenu", box(Color(.05, .05, .06, .98), Color(1, 1, 1, .1), 1, 3, 6, 6))
	t.set_stylebox("hover", "PopupMenu", box(Color(ACCENT, .7), Color(0, 0, 0, 0), 0, 2, 6, 4))
	_theme = t
	return t

static func text(words: String, size: int, colour := BONE, weight := 400, condensed := false, spacing := 0) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	if weight != 400 or condensed or spacing != 0: l.add_theme_font_override("font", font(weight, condensed, spacing))
	l.uppercase = condensed
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func serif(words: String, size: int, colour := BONE, italic := false) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_override("font", SleepType.serif(italic))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func mono(words: String, size: int, colour := BONE) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_override("font", SleepType.mono())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func button(words: String, variant: String, call: Callable, min_size := Vector2.ZERO, size := 16) -> Button:
	var b := Button.new()
	b.text = words.to_upper()
	if variant != "": b.theme_type_variation = variant
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(call)
	return b

static func panel(title: String, side := "") -> Array:
	var p := PanelContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	if title != "":
		var tick := ColorRect.new()
		tick.color = ACCENT
		tick.custom_minimum_size = Vector2(3, 16)
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(tick)
		head.add_child(text(title, 15, BONE, 700, true, 2))
	var count := text(side, 13, FAINT, 500, true, 1)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(count)
	return [p, v, count, head]

static func chip(words: String, colour: Color, filled := false, size := 11) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", box(Color(colour, .9) if filled else Color(colour, .14), Color(colour, .7), 0 if filled else 1, 2, 8, 2))
	c.add_child(text(words, size, Color.WHITE if filled else colour.lightened(.25), 700, true, 1))
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func scroll(content: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(content)
	return s

static func gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## A full-screen shade: dark at the left where the words are, thinner at the right.
static func shade(alpha_left := .94, alpha_right := .7, vertical := false) -> TextureRect:
	var r := TextureRect.new()
	var g := GradientTexture2D.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(.012, .01, .012, alpha_left))
	grad.set_color(1, Color(.012, .01, .012, alpha_right))
	g.gradient = grad
	g.fill_from = Vector2(0, 0)
	g.fill_to = Vector2(0, 1) if vertical else Vector2(1, 0)
	r.texture = g
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## A coin amount: the coin and the number in the mono face.
static func coins(n: int, size := 18) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := CoinIcon.new()
	c.custom_minimum_size = Vector2(size, size)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(c)
	h.add_child(mono(_thousands(n), size, COIN))
	return h

static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

## The coin: a disc with a rim and a crescent (the game's sleep), drawn.
class CoinIcon extends Control:
	func _ready() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := minf(size.x, size.y) * .5
		var c := size * .5
		draw_circle(c, r, Color(.55, .36, .05))
		draw_circle(c, r * .86, Color(1.0, .78, .3))
		draw_circle(c, r * .62, Color(.86, .6, .14))
		draw_circle(c + Vector2(r * .2, -r * .12), r * .5, Color(1.0, .78, .3))

## A player's round picture with the ring of their frame (or their initial when there is no picture yet).
class Portrait extends Control:
	var texture: Texture2D
	var ring := Color(.72, .36, .1)
	var initial := "?"
	var ring_width := 3.0
	var glow := 0.0
	func _ready() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_player(tex: Texture2D, ring_colour: Color, letter: String) -> void:
		texture = tex
		ring = ring_colour
		initial = letter.substr(0, 1).to_upper() if letter != "" else "?"
		queue_redraw()
	func _draw() -> void:
		var r := minf(size.x, size.y) * .5
		var c := size * .5
		if glow > 0.0:
			for k in 4: draw_circle(c, r + 2.0 + k * 3.0, Color(ring, glow * (.16 - k * .035)))
		draw_circle(c, r, ring)
		var inner := r - ring_width
		draw_circle(c, inner, Color(.06, .055, .06))
		if texture != null:
			# The picture clipped to the circle: a fan of triangles carrying its UVs.
			var pts := PackedVector2Array()
			var uvs := PackedVector2Array()
			var n := 48
			for k in n:
				var a := TAU * k / n
				var d := Vector2(cos(a), sin(a))
				pts.append(c + d * inner)
				uvs.append(Vector2(.5, .5) + d * .5)
			draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, texture)
		else:
			var f := SleepType.serif()
			var fs := int(inner * 1.15)
			var w := f.get_string_size(initial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(f, c + Vector2(-w.x * .5, fs * .34), initial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ring.lightened(.3), .9))

## A frame's colour from its catalog id ("frame.<key>").
static func frame_colour(key: String) -> Color:
	var it: Dictionary = Account.item("frame." + key) if key != "" else {}
	var c: Array = it.get("color", [.72, .36, .1])
	return Color(float(c[0]), float(c[1]), float(c[2]))

static func banner_texture(key: String) -> Texture2D:
	var it: Dictionary = Account.item("banner." + (key if key != "" else "street"))
	var path := str(it.get("image", "res://assets/ui/menu_still.jpg"))
	if not ResourceLoader.exists(path): path = "res://assets/ui/menu_still.jpg"
	return load(path) as Texture2D

## The level badge: a hexagon with the number in the mono face.
class LevelBadge extends Control:
	var level := 0
	var colour := Color(.95, .6, .24)
	func _ready() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := minf(size.x, size.y) * .5
		var c := size * .5
		var pts := PackedVector2Array()
		for k in 6: pts.append(c + Vector2(cos(TAU * k / 6.0 + PI / 6.0), sin(TAU * k / 6.0 + PI / 6.0)) * r)
		draw_colored_polygon(pts, Color(colour.darkened(.55), .95))
		pts.append(pts[0])
		draw_polyline(pts, colour, 2.0, true)
		var f := SleepType.mono()
		var fs := int(r * .95)
		var t := str(level)
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(f, c + Vector2(-w.x * .5, fs * .36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
