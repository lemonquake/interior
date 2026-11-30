class_name InteriorItemCell
extends Control
## 0.78: one place in the inventory (a pocket of the bag, a gear slot, an attachment in the weapons screen's list or
## a weapon's mount), drawn by hand: the dark pocket with its stitched edge, the item's picture, its rarity as a glow
## that rises from the bottom edge, the hover lift, and while something is dragged a slow green pulse where it can go
## (`target` 1) or a dimming where it cannot (`target` 2). The screens own what it holds; it only says it was
## pressed, released, entered, left.

signal pressed(cell: InteriorItemCell, button: int, double: bool)
signal released(cell: InteriorItemCell, button: int)
signal hovered(cell: InteriorItemCell, on: bool)

const GREEN := Color(.42, .95, .52)
const STITCH := Color(.92, .9, .84, .16)

var item = null
var kind := "bag"
var key = 0
## A word drawn faint in an empty slot ("HEAD"), and a small glyph for a locked one.
var placeholder := ""
## 0.79: an empty gear slot or weapon mount shows the outline of what goes there (a slot or mount id: GLYPHS)
## instead of its name, which is already written under it.
var glyph := ""
var locked := false
var target := 0
var selected := false
var flash := 0.0
var dim := false
var hover_t := 0.0
var _hover := false
var _icon: Texture2D
var _icon_id := ""
static var _font: Font
static var _mono: Font

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	mouse_entered.connect(func():
		_hover = true
		hovered.emit(self, true))
	mouse_exited.connect(func():
		_hover = false
		hovered.emit(self, false))
	if _font == null:
		_font = SleepType.street(2)
		_mono = SleepType.mono()

func set_item(v) -> void:
	item = v if v is Dictionary else null
	var id := str(item.id) if item != null else ""
	if id != _icon_id:
		_icon_id = id
		_icon = InteriorItems.icon(id) if id != "" else null
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed: pressed.emit(self, mb.button_index, mb.double_click)
		else: released.emit(self, mb.button_index)
		accept_event()

func _process(delta: float) -> void:
	# (0.79: nothing to do while the screen is shut.)
	if not is_visible_in_tree():
		return
	var want := 1.0 if _hover else 0.0
	var before := hover_t
	# In at once (the pointer is there now), out a little slower.
	hover_t = move_toward(hover_t, want, delta * (16.0 if _hover else 8.0))
	if flash > 0.0: flash = maxf(0.0, flash - delta * 1.6)
	if before != hover_t or flash > 0.0 or target == 1 or (item != null and int(item.get("r", 0)) == 3):
		queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var t := Time.get_ticks_msec() / 1000.0
	var rar := int(item.get("r", 0)) if item != null else -1
	var tint: Color = InteriorItems.RARITY_COLORS[rar] if rar >= 0 else SleepType.BONE
	# The pocket: dark, a little lighter at the top; lifted a touch when the pointer is on it.
	var base := Color(.055, .05, .05, .96).lerp(Color(.1, .09, .085, .98), hover_t * .7)
	if kind == "slot" or kind == "mount": base = Color(.07, .062, .058, .97).lerp(Color(.12, .105, .095, .98), hover_t * .7)
	draw_rect(r, base)
	draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * .45)), Color(1, 1, 1, .025 + .02 * hover_t))
	# Rarity: a glow rising from the bottom edge, stronger for the rarer.
	if rar >= 0:
		var strength: float = [.12, .26, .34, .42][rar]
		if rar == 3: strength += .1 * (.5 + .5 * sin(t * 2.4))
		for i in 8:
			var f := float(i) / 8.0
			var h := r.size.y * (.55 - f * .5)
			draw_rect(Rect2(Vector2(0, r.size.y - h), Vector2(r.size.x, h)), Color(tint, strength * .12))
		draw_line(Vector2(2, r.size.y - 1.5), Vector2(r.size.x - 2, r.size.y - 1.5), Color(tint, .55 + .3 * hover_t), 2.0)
	# Where a dragged item can go: a slow green pulse; where it cannot: dimmed.
	if target == 1:
		var p := .5 + .5 * sin(t * 6.0)
		draw_rect(r, Color(GREEN, .1 + .12 * p))
		draw_rect(r.grow(-1), Color(GREEN, .55 + .45 * p), false, 2.0)
		draw_rect(r.grow(2 + 2 * p), Color(GREEN, .18 * (1.0 - p)), false, 2.0)
	# The picture, or the empty slot's word.
	var pad := 6.0 - 2.0 * hover_t
	if _icon != null:
		var ir := r.grow(-pad)
		var s := minf(ir.size.x, ir.size.y)
		var sq := Rect2(ir.position + (ir.size - Vector2(s, s)) * .5, Vector2(s, s))
		var mod := Color(1, 1, 1, .3 if dim or target == 2 else 1.0)
		draw_texture_rect(_icon, sq, false, mod)
	elif item != null:
		var nm := InteriorItems.name_of(item).to_upper()
		var words := nm.split(" ")
		var y := r.size.y * .5 - 7.0 * (words.size() - 1)
		for w in words:
			var ws := _font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			draw_string(_font, Vector2((r.size.x - ws.x) * .5, y + 4), w, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(tint, .9))
			y += 14.0
	elif glyph != "" and GLYPHS.has(glyph):
		_draw_glyph(r, Color(SleepType.BONE, .16 + .16 * hover_t))
	elif placeholder != "":
		var ws := _font.get_string_size(placeholder, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		draw_string(_font, Vector2((r.size.x - ws.x) * .5, r.size.y * .5 + 4), placeholder, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(SleepType.BONE, .3 + .15 * hover_t))
	if locked:
		var c := Vector2(r.size.x - 11, 11)
		draw_rect(Rect2(c - Vector2(5, 2), Vector2(10, 8)), Color(SleepType.BONE, .5))
		draw_arc(c - Vector2(0, 2), 3.5, PI, TAU, 8, Color(SleepType.BONE, .5), 1.5)
	# The stitched edge: short dashes, brighter on hover; the selected one in sodium (an empty pocket's quieter).
	var rest_a := STITCH.a if item != null or kind != "bag" else STITCH.a * .5
	var edge := Color(SleepType.SODIUM, .85) if selected else Color(STITCH, rest_a + .25 * hover_t)
	_dashes(r.grow(-3), edge)
	if flash > 0.0:
		draw_rect(r, Color(1, .95, .85, flash * .35))
		draw_rect(r.grow(flash * 6.0), Color(SleepType.SODIUM, flash * .5), false, 2.0)
	if dim or target == 2:
		draw_rect(r, Color(0, 0, 0, .45))

## 0.79: outlines of what an empty slot or mount takes, in a unit square (x right, y down), as polylines.
const GLYPHS := {
	"head": [[Vector2(.2, .66), Vector2(.22, .46), Vector2(.32, .3), Vector2(.5, .23), Vector2(.68, .3), Vector2(.78, .46), Vector2(.8, .66)],
		[Vector2(.12, .68), Vector2(.88, .68)]],
	"shoulder": [[Vector2(.18, .7), Vector2(.2, .5), Vector2(.32, .36), Vector2(.5, .32), Vector2(.64, .38), Vector2(.72, .5)],
		[Vector2(.26, .72), Vector2(.3, .56), Vector2(.42, .46), Vector2(.58, .44), Vector2(.7, .5), Vector2(.82, .66)]],
	"body": [[Vector2(.34, .2), Vector2(.2, .28), Vector2(.18, .5), Vector2(.28, .52), Vector2(.3, .8), Vector2(.7, .8), Vector2(.72, .52), Vector2(.82, .5), Vector2(.8, .28), Vector2(.66, .2), Vector2(.5, .3), Vector2(.34, .2)]],
	"lower": [[Vector2(.3, .2), Vector2(.7, .2), Vector2(.72, .82), Vector2(.56, .82), Vector2(.5, .42), Vector2(.44, .82), Vector2(.28, .82), Vector2(.3, .2)]],
	"feet": [[Vector2(.36, .18), Vector2(.56, .18), Vector2(.56, .56), Vector2(.8, .66), Vector2(.82, .78), Vector2(.34, .78), Vector2(.36, .18)],
		[Vector2(.34, .7), Vector2(.82, .7)]],
	"optic": [[Vector2(.16, .42), Vector2(.84, .42), Vector2(.84, .56), Vector2(.16, .56), Vector2(.16, .42)],
		[Vector2(.34, .56), Vector2(.34, .7)], [Vector2(.66, .56), Vector2(.66, .7)], [Vector2(.26, .7), Vector2(.74, .7)]],
	"muzzle": [[Vector2(.2, .4), Vector2(.8, .4), Vector2(.8, .6), Vector2(.2, .6), Vector2(.2, .4)],
		[Vector2(.38, .4), Vector2(.38, .6)], [Vector2(.5, .4), Vector2(.5, .6)], [Vector2(.62, .4), Vector2(.62, .6)]],
	"under": [[Vector2(.22, .3), Vector2(.78, .3)], [Vector2(.42, .3), Vector2(.4, .78), Vector2(.56, .78), Vector2(.58, .3)]],
	"mag": [[Vector2(.38, .2), Vector2(.6, .2), Vector2(.66, .5), Vector2(.72, .78), Vector2(.5, .82), Vector2(.44, .52), Vector2(.38, .2)]],
	"stock": [[Vector2(.82, .38), Vector2(.4, .38), Vector2(.16, .3), Vector2(.16, .7), Vector2(.34, .66), Vector2(.82, .52)]],
}

func _draw_glyph(r: Rect2, c: Color) -> void:
	var box := r.grow(-r.size.x * .2)
	for line: Array in GLYPHS[glyph]:
		var pts := PackedVector2Array()
		for p: Vector2 in line:
			pts.append(box.position + p * box.size)
		draw_polyline(pts, c, 1.5, true)

func _dashes(r: Rect2, c: Color) -> void:
	var dash := 5.0
	var gap := 3.0
	for side in 4:
		var a: Vector2
		var b: Vector2
		match side:
			0:
				a = r.position
				b = Vector2(r.end.x, r.position.y)
			1:
				a = Vector2(r.end.x, r.position.y)
				b = r.end
			2:
				a = r.end
				b = Vector2(r.position.x, r.end.y)
			_:
				a = Vector2(r.position.x, r.end.y)
				b = r.position
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, .001)
		var at := 0.0
		while at < length:
			draw_line(a + dir * at, a + dir * minf(at + dash, length), c, 1.0)
			at += dash + gap
