class_name SquadTracker
extends CanvasLayer
## 0.90: the player tracker, a debug tool for the squad games (debug menu > Squad > Tracker, F7 in a squad game once
## the debug menu has been opened in this run, or `tracker` in the menu's command line). Every player in the game, wherever they are, shown the way a map hack shows
## them, so a squad game can be followed and checked from any seat. Two parts, each on its own switch:
##
##   marks  every other player on the screen through walls at any distance: brackets round the body, the name (with AI
##          for the squad AI and the PvP bots), how far, the health or DOWN / DEAD, in their side's colour (in PvP the
##          other side is named too); off the view or behind you, pinned to the screen's edge and pointing their way.
##   map    a radar turned with the view: every player as an arrow pointing where they face, you in the middle, its
##          range fitted to the farthest of them and ringed; the infected as dots (on their own switch).
##
## The same in the story's squad game, Survive the Night and PvP: it reads the session's `team` (everyone's place,
## heading and health, as this computer has them) and the figures as they are drawn here. Nothing is sent, nothing
## in the game changes: only what this computer already knows is drawn, and only on this screen.

const KEY := KEY_F7
## Off the view, a mark sits on this ellipse (fractions of the screen from its centre).
const PIN := Vector2(.43, .41)
## The radar's diameter and where it sits, on a 1080-line screen.
const MAP_PX := 260.0
const MAP_AT := Vector2(28.0, 150.0)
## The radar's ranges (m): the smallest that holds everyone.
const RANGES := [25.0, 50.0, 100.0, 200.0, 400.0, 800.0, 1600.0, 3200.0, 6400.0]
const DOWN_RED := Color(.92, .2, .14)
const DEAD_GREY := Color(.62, .6, .58)
const INFECTED := Color(.78, .2, .14, .85)

var main: Node
var marks := false
var map := false
var bots := true
var infected := false
## F7 answers only once the debug menu has been opened in this run (Q W E R T Y; debug_menu.gd `show_menu`): a debug
## tool, not a key any player of a public PvP game can find by pressing it.
var armed := false
var _canvas: Control
## What the last frame drew (the tests read these): marks on the view, marks pinned to its edge, arrows on the radar.
var drawn_marks := 0
var drawn_pinned := 0
var drawn_arrows := 0
var _said := ""
var _k := 0.0
var _taken: Array[Rect2] = []
var _said_until := 0.0

static func of(main_node: Node) -> SquadTracker:
	if main_node == null or not is_instance_valid(main_node): return null
	var found := main_node.get_node_or_null("SquadTracker") as SquadTracker
	if found != null: return found
	var t := SquadTracker.new()
	t.name = "SquadTracker"
	t.main = main_node
	main_node.add_child(t)
	return t

func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_canvas)
	_canvas.draw.connect(_draw_all)
	visible = false

## The squad game being played, or null.
func session() -> Node:
	if main == null: return null
	var coop: Variant = main.get("coop")
	if coop == null or not is_instance_valid(coop) or not bool(coop.get("active")) or coop.get("mission") == null: return null
	return coop

func on() -> bool: return marks or map

func set_marks(v: bool) -> void:
	marks = v
	_settled()

func set_map(v: bool) -> void:
	map = v
	_settled()

## Both parts on, or both off.
func toggle() -> void:
	var v := not on()
	marks = v
	map = v
	_settled()

func _settled() -> void:
	_said = "TRACKER ON" if on() else "TRACKER OFF"
	_said_until = Time.get_ticks_msec() / 1000.0 + 1.4
	var menu: Node = get_tree().get_first_node_in_group("debug_menu") if is_inside_tree() else null
	if menu != null and menu.has_method("tracker_changed"): menu.call("tracker_changed")

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo: return
	if not armed or (event as InputEventKey).physical_keycode != KEY or session() == null: return
	toggle()
	get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	var live := session() != null
	var talking := Time.get_ticks_msec() / 1000.0 < _said_until
	visible = live and (on() or talking)
	if visible: _canvas.queue_redraw()

# ---------------------------------------------------------------- who is where

## Everyone in the game as this computer has them: [{id, name, pos, yaw, hp, side, bot, down, dead, me}].
func players() -> Array:
	var s := session()
	var out: Array = []
	if s == null: return out
	var me := int(s.local_id())
	var pvp: bool = s.mission.get("pvp") == true
	for id: int in s.team:
		var bot: bool = s.is_bot(id)
		if bot and not bots: continue
		var p: Dictionary = s.team[id]
		var pos: Vector3 = p.get("pos", Vector3.ZERO)
		var yaw := float(p.get("yaw", 0.0))
		if id == me and main.get("player") != null:
			pos = main.player.global_position
			yaw = main.player.global_rotation.y
		else:
			var a: Variant = (s.avatars as Dictionary).get(id)
			if a != null and is_instance_valid(a):
				pos = (a as Node3D).global_position
				yaw = (a as Node3D).global_rotation.y
		var hp := int(p.get("hp", 0))
		out.append({"id": id, "name": str(s.display_name(id)), "pos": pos, "yaw": yaw, "hp": hp, "side": int(s.side_of(id)),
			"bot": bot, "down": hp <= 0 and not pvp, "dead": hp <= 0 and pvp, "me": id == me})
	return out

func _colour(e: Dictionary, pvp: bool) -> Color:
	if bool(e.dead): return DEAD_GREY
	if bool(e.down): return DOWN_RED
	var c: Color = SleepType.BONE
	if pvp:
		var s := session()
		c = (s.SIDE_COLOURS[int(e.side) % s.SIDE_COLOURS.size()] as Color).lightened(.3)
	return Color(c, .82) if bool(e.bot) else c

func _state(e: Dictionary) -> String:
	if bool(e.dead): return "DEAD"
	if bool(e.down): return "DOWN"
	return "%d HP" % int(e.hp)

# ---------------------------------------------------------------- drawing

func _draw_all() -> void:
	var camera := get_viewport().get_camera_3d()
	var view := _canvas.get_viewport_rect().size
	var unit := view.y / 1080.0
	var s := session()
	drawn_marks = 0
	drawn_pinned = 0
	drawn_arrows = 0
	_taken.clear()
	# The body camera's glass bends the picture (bodycam_lens.gdshader): the marks are put where it shows them.
	var bodycam: Variant = main.get("bodycam") if main != null else null
	_k = InteriorBodycam.DISTORTION if bodycam != null and is_instance_valid(bodycam) and bool(bodycam.get("enabled")) else 0.0
	if camera != null and s != null:
		var list := players()
		# Nearest first: their labels get the places, the far ones stack round them.
		var here := camera.global_position
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return here.distance_squared_to(a.pos) < here.distance_squared_to(b.pos))
		var pvp: bool = s.mission.get("pvp") == true
		if marks:
			for e: Dictionary in list:
				if not bool(e.me): _mark(camera, e, view, unit, pvp)
		if map:
			_map(camera, list, view, unit, pvp)
	if Time.get_ticks_msec() / 1000.0 < _said_until:
		_text(Vector2(view.x * .5, view.y * .2), _said, SleepType.street(3), int(24.0 * unit), Color(SleepType.SODIUM, .95), unit)

func _mark(camera: Camera3D, e: Dictionary, view: Vector2, unit: float, pvp: bool) -> void:
	var feet: Vector3 = e.pos
	var lying := bool(e.down) or bool(e.dead)
	var head := feet + Vector3.UP * (.55 if lying else 1.8)
	var metres := int(round(camera.global_position.distance_to(feet)))
	var col := _colour(e, pvp)
	var who := str(e.name)
	if bool(e.bot) and not "(AI)" in who: who += " (AI)"
	var info := "%d m  ·  %s" % [metres, _state(e)]
	if not camera.is_position_behind(head) and not camera.is_position_behind(feet):
		var a := _lensed(camera.unproject_position(head), view)
		var b := _lensed(camera.unproject_position(feet), view)
		var mid := (a + b) * .5
		if Rect2(Vector2.ZERO, view).grow(-6.0 * unit).has_point(mid):
			var h := clampf(b.y - a.y, 18.0 * unit, view.y * .9)
			var w := h * (1.1 if lying else .44)
			var box := Rect2(Vector2(mid.x - w * .5, b.y - h), Vector2(w, h))
			_brackets(box, col, unit)
			# The label over the brackets; where another is already, stacked above it with a thread down.
			var name_size := int(16.0 * unit)
			var info_size := int(14.0 * unit)
			var bw := maxf(SleepType.text(620).get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x,
				SleepType.mono().get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, info_size).x) + 8.0 * unit
			var bh := 36.0 * unit
			var spot := Rect2(Vector2(mid.x - bw * .5, box.position.y - 6.0 * unit - bh), Vector2(bw, bh))
			for i in 8:
				var clash := false
				for r: Rect2 in _taken:
					if r.intersects(spot):
						clash = true
						spot.position.y = r.position.y - bh - 2.0 * unit
						break
				if not clash: break
			_taken.append(spot)
			if spot.end.y < box.position.y - 8.0 * unit:
				_canvas.draw_line(Vector2(mid.x, spot.end.y), Vector2(mid.x, box.position.y - 2.0 * unit), Color(col, .45), maxf(1.0, 1.2 * unit))
			_text(Vector2(mid.x, spot.position.y + 15.0 * unit), who, SleepType.text(620), name_size, col, unit)
			_text(Vector2(mid.x, spot.position.y + 31.0 * unit), info, SleepType.mono(), info_size, Color(SleepType.BONE, .92), unit)
			drawn_marks += 1
			return
	drawn_pinned += 1
	# Off the view or behind: on the edge, pointing their way.
	var centre := view * .5
	var p := _lensed(camera.unproject_position(head), view)
	var way := p - centre
	if camera.is_position_behind(head): way = -way
	if way.length() < .01: way = Vector2.DOWN
	way = way.normalized()
	var ra := view.x * PIN.x
	var rb := view.y * PIN.y
	var at := centre + way * (ra * rb / sqrt(pow(rb * way.x, 2.0) + pow(ra * way.y, 2.0)))
	# (Clear of the radar: under it.)
	var disc := Rect2(MAP_AT * unit, Vector2(MAP_PX, MAP_PX + 40.0) * unit).grow(18.0 * unit)
	if map and disc.has_point(at): at.y = disc.end.y + 12.0 * unit
	var side := Vector2(-way.y, way.x)
	var r := 9.0 * unit
	_canvas.draw_circle(at, r + 3.0 * unit, Color(0, 0, 0, .45))
	_canvas.draw_arc(at, r, 0.0, TAU, 28, col, maxf(1.5, 2.0 * unit), true)
	var tip := at + way * (r + 11.0 * unit)
	_canvas.draw_colored_polygon(PackedVector2Array([tip, at + way * (r + 3.0 * unit) + side * 6.0 * unit, at + way * (r + 3.0 * unit) - side * 6.0 * unit]), col)
	_text(at + Vector2(0, -r - 7.0 * unit), who, SleepType.text(620), int(14.0 * unit), col, unit)
	_text(at + Vector2(0, r + 17.0 * unit), info, SleepType.mono(), int(13.0 * unit), Color(SleepType.BONE, .9), unit)

func _brackets(r: Rect2, col: Color, unit: float) -> void:
	var line := maxf(1.5, 2.0 * unit)
	var k := minf(r.size.x, r.size.y) * .28
	var shade := Color(0, 0, 0, .5)
	for pass_i in 2:
		var c := shade if pass_i == 0 else col
		var o := Vector2(1, 1) * unit if pass_i == 0 else Vector2.ZERO
		var w := line + (1.5 * unit if pass_i == 0 else 0.0)
		for corner: Array in [[r.position, Vector2(1, 0), Vector2(0, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 0), Vector2(0, 1)],
				[Vector2(r.position.x, r.end.y), Vector2(1, 0), Vector2(0, -1)], [r.end, Vector2(-1, 0), Vector2(0, -1)]]:
			var at: Vector2 = (corner[0] as Vector2) + o
			_canvas.draw_line(at, at + (corner[1] as Vector2) * k, c, w)
			_canvas.draw_line(at, at + (corner[2] as Vector2) * k, c, w)

func _map(camera: Camera3D, list: Array, view: Vector2, unit: float, pvp: bool) -> void:
	var radius := MAP_PX * .5 * unit
	var centre := MAP_AT * unit + Vector2(radius, radius)
	var here := camera.global_position
	# Turned with the view: its heading (whatever the pitch) is up.
	var heading := camera.global_rotation.y
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
	var right := Vector3(cos(heading), 0.0, -sin(heading))
	# The range: the smallest that holds everyone (and the infected, when they are shown, within the largest).
	var far := 0.0
	for e: Dictionary in list:
		if not bool(e.me): far = maxf(far, Vector2((e.pos as Vector3).x - here.x, (e.pos as Vector3).z - here.z).length())
	var span: float = RANGES[-1]
	for r: float in RANGES:
		if far * 1.08 <= r:
			span = r
			break
	# The disc, its rings, north.
	_canvas.draw_circle(centre, radius + 4.0 * unit, Color(0, 0, 0, .35))
	_canvas.draw_circle(centre, radius, Color(SleepType.INK, .72))
	for k in [1.0 / 3.0, 2.0 / 3.0, 1.0]:
		_canvas.draw_arc(centre, radius * k, 0.0, TAU, 64, Color(SleepType.BONE, .14 if k < 1.0 else .4), maxf(1.0, 1.2 * unit), true)
	_canvas.draw_line(centre + Vector2(0, -radius), centre + Vector2(0, radius), Color(SleepType.BONE, .07), 1.0)
	_canvas.draw_line(centre + Vector2(-radius, 0), centre + Vector2(radius, 0), Color(SleepType.BONE, .07), 1.0)
	var north := Vector2(Vector3(0, 0, -1).dot(right), -Vector3(0, 0, -1).dot(fwd)).normalized()
	_text(centre + north * (radius - 12.0 * unit) + Vector2(0, 5.0 * unit), "N", SleepType.mono(), int(14.0 * unit), Color(SleepType.SODIUM, .85), unit)
	_text(centre + Vector2(radius * .72, radius * .72 + 14.0 * unit), "%d m" % int(span), SleepType.mono(), int(13.0 * unit), Color(SleepType.BONE, .7), unit)
	var per_m := radius / span
	# The infected.
	if infected:
		var s := session()
		var enemies: Variant = s.mission.get("enemies") if s != null else null
		if enemies is Dictionary:
			for k in enemies:
				var z: Variant = enemies[k]
				if z == null or not is_instance_valid(z) or not (z is Node3D): continue
				var d := (z as Node3D).global_position - here
				var m := Vector2(d.dot(right), -d.dot(fwd)) * per_m
				if m.length() > radius: continue
				_canvas.draw_circle(centre + m, maxf(1.5, 2.0 * unit), INFECTED)
	# The players: an arrow each, where they face; you in the middle.
	for e: Dictionary in list:
		var d := (e.pos as Vector3) - here
		var m := Vector2(d.dot(right), -d.dot(fwd)) * per_m
		var outside := m.length() > radius - 6.0 * unit
		if outside: m = m.normalized() * (radius - 6.0 * unit)
		var facing := Vector3(-sin(float(e.yaw)), 0.0, -cos(float(e.yaw)))
		var dir := Vector2(facing.dot(right), -facing.dot(fwd))
		if bool(e.me): dir = Vector2.UP
		var col := SleepType.SODIUM if bool(e.me) else _colour(e, pvp)
		var at := centre + m
		drawn_arrows += 1
		var size := (8.0 if bool(e.me) else 6.5) * unit
		if bool(e.dead):
			var q := size * .6
			_canvas.draw_line(at - Vector2(q, q), at + Vector2(q, q), col, maxf(1.5, 2.0 * unit))
			_canvas.draw_line(at - Vector2(q, -q), at + Vector2(q, -q), col, maxf(1.5, 2.0 * unit))
		else:
			if dir.length() < .01: dir = Vector2.UP
			dir = dir.normalized()
			var side := Vector2(-dir.y, dir.x)
			var pts := PackedVector2Array([at + dir * size, at - dir * size * .7 + side * size * .65, at - dir * size * .35, at - dir * size * .7 - side * size * .65])
			_canvas.draw_colored_polygon(pts, Color(0, 0, 0, .5) if outside else col)
			if outside or bool(e.bot):
				var ring := pts.duplicate()
				ring.append(pts[0])
				_canvas.draw_polyline(ring, col, maxf(1.0, 1.4 * unit), true)
		if not bool(e.me):
			# A name by the arrow where there is room for it (a crowd keeps its arrows, the nearest its names).
			var label := str(e.name).replace(" (AI)", "").substr(0, 12)
			var ls := int(12.5 * unit)
			var lw := SleepType.text(560).get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x
			var room := Rect2(at + Vector2(-lw * .5, -size - 4.0 * unit - ls), Vector2(lw, ls + 2.0 * unit))
			var free := true
			for r: Rect2 in _taken:
				if r.intersects(room):
					free = false
					break
			if free:
				_taken.append(room)
				_text(at + Vector2(0, -size - 4.0 * unit), label, SleepType.text(560), ls, Color(col, .92), unit)
	# Under it: how many, and how far the farthest is.
	var others := 0
	for e: Dictionary in list:
		if not bool(e.me): others += 1
	_text(centre + Vector2(0, radius + 24.0 * unit), "TRACKER  ·  %d PLAYERS  ·  FARTHEST %d m" % [others + 1, int(far)], SleepType.mono(1), int(14.0 * unit), Color(SleepType.BONE, .85), unit)

func _text(at: Vector2, words: String, font: Font, size: int, colour: Color, unit: float) -> void:
	if words == "": return
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	# (Never off the screen's side.)
	var o := Vector2(clampf(at.x - w * .5, 6.0 * unit, maxf(6.0 * unit, _canvas.size.x - w - 6.0 * unit)), at.y)
	_canvas.draw_string_outline(font, o, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, int(4.0 * unit)), Color(0, 0, 0, colour.a * .8))
	_canvas.draw_string(font, o, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, colour)

## Where the body camera's glass shows a point of the unbent picture (the inverse of bodycam_lens.gdshader `lens`).
func _lensed(p: Vector2, view: Vector2) -> Vector2:
	if _k <= 0.0 or view.y <= 0.0: return p
	var aspect := view.x / view.y
	var d := p / view - Vector2(.5, .5)
	d.x *= aspect
	var rs := d.length()
	if rs < .000001: return p
	var e := .5 * aspect * .97
	var n := 1.0 + _k * e * e
	var r := rs
	for i in 6:
		r -= (r * (1.0 + _k * r * r) / n - rs) / ((1.0 + 3.0 * _k * r * r) / n)
	var out := d * (r / rs)
	out.x /= aspect
	return (out + Vector2(.5, .5)) * view
