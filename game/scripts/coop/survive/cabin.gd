extends Node3D
## Survive the Night (0.85): the squad's cabin in the forest clearing. A warm timber A-frame (glass doors in its front
## gable, a raised deck with wide steps before them) with a flat-roofed box beside it whose roof is a terrace (a
## stair up the outside of its east wall, string lights on tall posts over it). Inside: the living room under the
## A-frame, the bar and the supply shelves at its back, and in the box the workshop (open to the hall, seen from the
## doors) and the bunk room for five.
##
## Local space: origin = centre of the house footprint on the ground, y = 0 is the clearing's ground. The main
## entrance (the glass doors and the front deck) faces local -Z. Everything is built under this node: boxes merged
## by material (InteriorBoxKit, one mesh each, each piece its own shade of the wood by vertex colour), box colliders
## on the Room layer, and a few of the project's models. Textures are laid on in this node's own space (triplanar),
## so the cabin can stand turned any way.

## The A-frame: its ridge runs along z at XA; the roof's outer face meets y = 0 at XA +- HB; K is its rise per run.
const XA := -1.6
const HB := 5.4
const K := 1.45
const RT := .3
## Floor (and deck) top, the stone plinth's top, the extension's ceiling and its roof terrace's deck.
const FL := .6
const PL := .45
const CEIL := 3.5
const TER := 4.0
## The footprint: the extension's east wall, the front and back walls (outer faces); the roof's overhangs.
const XE := 7.0
const Z0 := -6.0
const Z1 := 6.0
const WT := .16
const ZF := -6.8
const ZB := 6.5
## Where the A-frame's east roof comes down onto the terrace: the hall opens into the extension under it.
const XJ := XA + HB - TER / K
## The glass doors in the front gable: four panels, the middle two slid open behind the outer two.
const DOOR_X0 := -4.2
const DOOR_X1 := 1.0
const DOOR_TOP := 3.2
const HEAD_TOP := 3.42
## The front deck and its steps.
const DX0 := -5.9
const DX1 := 2.6
const DZ0 := -10.0
const ST0 := -3.6
const ST1 := .4
const STEP_RUN := .36
## The stair up the east wall to the terrace: its treads (x), the landing's front and back edges (z).
const SX0 := XE + .06
const SX1 := XE + 1.3
const SZL := 1.0
const SZE := 2.3
## The hall's east side: open to the workshop from the front wall to OPEN_Z; the bunk room's doorway; the wall
## between the workshop and the bunk room.
const OPEN_Z := -.9
const BUNK_Z0 := 1.45
const BUNK_Z1 := 3.3
const PART_Z := .25

const TEX := "res://assets/outdoor/textures/"
## Material id -> [texture, metres a tile, tint over each piece's own shade (sRGB, from its vertices)]. The grain and
## the boards of "oak" and "board" run level on every upright face; "~" before an id lays the same material on in a
## space turned a quarter about z, so they run up instead (posts, legs, balusters, the walls' boards).
## "!" after an id: the same material on a mesh that throws no shadow (lamp fittings, wires).
const WOODS := {
	"oak": ["res://assets/materials/oak_color.jpg", 1.5, Color(1.0, .97, .94)],
	"board": [TEX + "wood_floor_worn/albedo.jpg", 2.2, Color(1.12, 1.04, .96)],
	"planks": [TEX + "weathered_planks/albedo.jpg", 1.7, Color(1.38, 1.2, .84)],
	"dark": [TEX + "dark_wooden_planks/albedo.jpg", 1.6, Color(.9, .76, .62)],
	"stone": [TEX + "rustic_stone_wall_02/albedo.jpg", 2.4, Color(.95, .9, .86)],
	"fabric": [TEX + "fabric_pattern_07/albedo.jpg", .7, Color(1, 1, 1)],
	"rug": [TEX + "floral_jacquard/albedo.jpg", 1.4, Color(1.6, 1.1, .85)],
}
const HONEY := Color(.95, .84, .7)
const DECK := Color(.92, .8, .66)
const SHINGLE := Color(.86, .74, .58)
const IRON := Color(.17, .16, .15)
const TIN := Color(.62, .62, .6)
const GLOW_OFF := Color(.62, .58, .5)
const GLOW_ON := Color(1.0, .86, .62)
const GLOW := 3.2
const WARM := Color(1.0, .74, .46)

var keepout: Array[AABB] = []
var chest_spot := Transform3D.IDENTITY
var materializer_spot := Transform3D.IDENTITY
var entrance := Vector3.ZERO
var spawn_spots: Array[Vector3] = []
var lookout := Vector3.ZERO
var lights: Array[Light3D] = []
## (Tests: milliseconds each part of build() took.)
var timings := {}
## The files build() reads: the PC boot's preload holds them all (assets/boot_manifest.json), and build() takes
## ~30 ms; read cold from disk (a phone) they add ~150 ms, so a loader may ask for them on threads beforehand.
const MODELS := ["decor/sofa_02", "nichols/nh_barrel_stove", "fields/lantern", "nichols/nh_medical_box",
	"nichols/nh_bench_vice_01", "nichols/nh_handsaw_wood", "nichols/nh_hatchet", "nichols/nh_crowbar_01",
	"nichols/nh_sledgehammer_01", "nichols/nh_metal_tool_chest"]
static func files() -> PackedStringArray:
	var out := PackedStringArray()
	for m: String in MODELS: out.append(InteriorModelKit.ROOT + m + ".glb")
	for w: String in WOODS: out.append(str(WOODS[w][0]))
	return out

var _kits := {}
var _mats := {}
var _solid: StaticBody3D
var _props: Node3D
var _rng := RandomNumberGenerator.new()
var _bases: Array[float] = []
var _glow: StandardMaterial3D
var _lit := -1.0
var _rot := Basis(Vector3(0, 0, 1), PI * .5)
var _rot_inv := Basis(Vector3(0, 0, 1), -PI * .5)
var _cols := 0
var _t := 0
var _turned := false
var _p0 := {}
var _u2 := {}
var _n2 := {}
var _len := {}
static var _front_cw := -1

func build() -> void:
	var start := Time.get_ticks_usec()
	_t = start
	_rng.seed = 8501
	_solid = StaticBody3D.new()
	_solid.name = "Cabin solid"
	_solid.collision_layer = 2
	_solid.collision_mask = 0
	_solid.set_meta("surface", "wood")
	add_child(_solid)
	_props = Node3D.new()
	_props.name = "Cabin props"
	add_child(_props)
	_slopes()
	_shell()
	_lap("shell")
	_roof()
	_lap("roof")
	_front()
	_back()
	_lap("gables")
	_wing()
	_terrace()
	_lap("wing + terrace")
	_stair()
	_deck()
	_lap("stair + deck")
	_living()
	_kitchen()
	_lap("living + kitchen")
	_workshop()
	_bunks()
	_lap("workshop + bunks")
	_lamps()
	_string_lights()
	_lap("lights")
	_commit()
	_lap("meshes")
	_spots()
	set_lit(0.0)
	timings["total"] = (Time.get_ticks_usec() - start) / 1000.0

func _lap(label: String) -> void:
	var now := Time.get_ticks_usec()
	timings[label] = (now - _t) / 1000.0
	_t = now

## 0 = lamps off (the bulbs dark), 1 = the full warm night lighting. Cheap: called every frame at dusk and dawn.
func set_lit(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - _lit) < .001: return
	_lit = amount
	var on := amount > .002
	for i in lights.size():
		lights[i].visible = on
		lights[i].light_energy = _bases[i] * amount
	if _glow != null:
		_glow.emission_energy_multiplier = GLOW * amount
		_glow.albedo_color = GLOW_OFF.lerp(GLOW_ON, amount)

# --- Pieces ---------------------------------------------------------------------------------------------------------

## Every material here is one of two shaders: each kind of StandardMaterial3D is a shader compiled the first time one
## is made (~25 ms each on a PC, in build()), so the paint and the metal carry a plain white texture laid on like the
## woods', and the glass glows (black) as the bulbs do.
static var _white: ImageTexture

func _mat(id: String) -> StandardMaterial3D:
	if _mats.has(id): return _mats[id]
	var m := StandardMaterial3D.new()
	m.resource_name = "Cabin " + id
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = .84
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 8.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if WOODS.has(id):
		var spec: Array = WOODS[id]
		m.albedo_texture = load(str(spec[0]))
		m.uv1_scale = Vector3.ONE / float(spec[1])
		m.albedo_color = spec[2]
		if id in ["fabric", "rug"]: m.roughness = .95
	else:
		if _white == null:
			var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
			img.fill(Color.WHITE)
			_white = ImageTexture.create_from_image(img)
		m.albedo_texture = _white
		if id in ["glass", "glow"]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.emission_enabled = true
			m.emission = Color.BLACK
		if id == "glass":
			m.albedo_color = Color(.6, .68, .68, .17)
			m.roughness = .04
			m.metallic_specular = .9
		elif id == "glow":
			m.albedo_color = GLOW_OFF
			m.emission = Color(1.0, .72, .4)
			m.emission_energy_multiplier = 0.0
			_glow = m
		elif id == "paint":
			m.roughness = .7
		elif id == "metal":
			m.metallic = .5
			m.roughness = .5
	_mats[id] = m
	return m

func _kit(id: String) -> InteriorBoxKit:
	var k: InteriorBoxKit = _kits.get(id)
	if k == null:
		k = InteriorBoxKit.new()
		_kits[id] = k
	return k

## Every vertex laid since the last call gets this shade.
func _paint(k: InteriorBoxKit, c: Color) -> void:
	var n := k.vertices.size() - k.colors.size()
	if n <= 0: return
	var pad := PackedColorArray()
	pad.resize(n)
	pad.fill(c)
	k.colors.append_array(pad)

func _add_box(id: String, xf: Transform3D, size: Vector3, col: Color) -> void:
	if id.begins_with("~"): xf = Transform3D(_rot_inv, Vector3.ZERO) * xf
	var k := _kit(id)
	k.box(size.abs(), xf)
	_paint(k, col)

## An upright box between two corners.
func bx(id: String, a: Vector3, b: Vector3, col := Color.WHITE) -> void:
	var lo := a.min(b)
	var hi := a.max(b)
	_add_box(id, Transform3D(Basis.IDENTITY, (lo + hi) * .5), hi - lo, col)

## A thin square bar from a to b.
func _rod(id: String, a: Vector3, b: Vector3, thick: float, col: Color) -> void:
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < .98 else Vector3.RIGHT
	_add_box(id, Transform3D(Basis.looking_at(d.normalized(), up), (a + b) * .5), Vector3(thick, thick, d.length()), col)

func cyl(id: String, at: Vector3, radius: float, h: float, col: Color, basis := Basis.IDENTITY, sides := 10) -> void:
	var xf := Transform3D(basis, at)
	if id.begins_with("~"): xf = Transform3D(_rot_inv, Vector3.ZERO) * xf
	var k := _kit(id)
	k.cylinder(radius, h, sides, xf)
	_paint(k, col)

## A wood shade a little off `c`, so no two boards are quite alike.
func _vary(c: Color, amount := .08) -> Color:
	var f := 1.0 + _rng.randf_range(-amount, amount)
	var w := _rng.randf_range(-.025, .025)
	return Color(clampf(c.r * f * (1.0 + w), 0, 1), clampf(c.g * f, 0, 1), clampf(c.b * f * (1.0 - w), 0, 1))

## Godot's own unit box tells which way round a front face is wound.
func _cw() -> bool:
	if _front_cw < 0:
		var arr := BoxMesh.new().get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var d := (v[idx[1]] - v[idx[0]]).cross(v[idx[2]] - v[idx[0]]).dot(n[idx[0]])
		_front_cw = 1 if d < 0.0 else 0
	return _front_cw == 1

func _tri(k: InteriorBoxKit, a: int, b: int, c: int) -> void:
	var d := (k.vertices[b] - k.vertices[a]).cross(k.vertices[c] - k.vertices[a]).dot(k.normals[a] + k.normals[b] + k.normals[c])
	if (d > 0.0) == _cw():
		k.indices.append_array(PackedInt32Array([a, c, b]))
	else:
		k.indices.append_array(PackedInt32Array([a, b, c]))

func _vert(k: InteriorBoxKit, p: Vector3, n: Vector3) -> void:
	if _turned:
		p = _rot_inv * p
		n = _rot_inv * n
	k.vertices.append(p)
	k.normals.append(n)
	var t := Vector3.UP.cross(n)
	if t.length_squared() < .01: t = Vector3.RIGHT
	t = t.normalized()
	k.tangents.append_array(PackedFloat32Array([t.x, t.y, t.z, 1.0]))
	k.uvs.append(Vector2.ZERO)

func _face(k: InteriorBoxKit, pts: Array, n: Vector3) -> void:
	var base := k.vertices.size()
	for p: Vector3 in pts: _vert(k, p, n)
	for i in range(1, pts.size() - 1): _tri(k, base, base + i, base + i + 1)

## A convex outline in x/y (a piece of a gable) made solid from z0 to z1.
func prism(id: String, poly: PackedVector2Array, z0: float, z1: float, col: Color) -> void:
	if poly.size() < 3: return
	var k := _kit(id)
	_turned = id.begins_with("~")
	var c := Vector2.ZERO
	for p in poly: c += p
	c /= poly.size()
	var front: Array = []
	var back: Array = []
	for p in poly:
		front.append(Vector3(p.x, p.y, z0))
		back.append(Vector3(p.x, p.y, z1))
	_face(k, front, Vector3(0, 0, -1))
	_face(k, back, Vector3(0, 0, 1))
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if a.distance_to(b) < .001: continue
		var e := (b - a).normalized()
		var nn := Vector2(e.y, -e.x)
		if nn.dot((a + b) * .5 - c) < 0: nn = -nn
		_face(k, [Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(b.x, b.y, z1), Vector3(a.x, a.y, z1)], Vector3(nn.x, nn.y, 0))
	_turned = false
	_paint(k, col)

## A ring (a coil of rope, a lamp's hoop): radius `big` round the local z of `basis`, `small` thick.
func ring(id: String, at: Vector3, basis: Basis, big: float, small: float, col: Color, seg := 14, sides := 5) -> void:
	var k := _kit(id)
	var base := k.vertices.size()
	for i in seg + 1:
		var a := TAU * i / seg
		var dir := Vector3(cos(a), sin(a), 0)
		for j in sides + 1:
			var b := TAU * j / sides
			var nrm := dir * cos(b) + Vector3(0, 0, 1) * sin(b)
			_vert(k, at + basis * (dir * big + nrm * small), (basis * nrm).normalized())
	for i in seg:
		for j in sides:
			var a0 := base + i * (sides + 1) + j
			var b0 := a0 + sides + 1
			_tri(k, a0, b0, a0 + 1)
			_tri(k, a0 + 1, b0, b0 + 1)
	_paint(k, col)

func _clip(poly: PackedVector2Array, nrm: Vector2, c: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := nrm.dot(a) - c
		var db := nrm.dot(b) - c
		if da <= 0.0: out.append(a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out

## The A-frame's gable (under both slopes, west of the terrace) cut to a rectangle.
func _gable(x0: float, x1: float, y0: float, y1: float) -> PackedVector2Array:
	var p := PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])
	p = _clip(p, Vector2(1, 0), XJ)
	p = _clip(p, Vector2(-K, 1), K * (HB - XA))
	p = _clip(p, Vector2(K, 1), K * (HB + XA))
	return p

func _y_out(x: float) -> float:
	return (HB - absf(x - XA)) * K

# --- Colliders ------------------------------------------------------------------------------------------------------

func _colx(label: String, at: Vector3, size: Vector3, basis := Basis.IDENTITY, surface := "") -> CollisionShape3D:
	var c := CollisionShape3D.new()
	_cols += 1
	c.name = "%s %d" % [label, _cols]
	var b := BoxShape3D.new()
	b.size = size.abs()
	c.shape = b
	c.transform = Transform3D(basis, at)
	if surface != "": c.set_meta("surface", surface)
	_solid.add_child(c)
	return c

func _col(label: String, a: Vector3, b: Vector3, surface := "") -> CollisionShape3D:
	return _colx(label, (a + b) * .5, (b - a).abs(), Basis.IDENTITY, surface)

## A gable piece's collider: boxes in bands, each as wide as the gable at its top (the roof slab's own box covers
## the sliver left under each slope).
func _band_cols(label: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, surface := "") -> void:
	var y := y0
	while y < y1 - .01:
		var yt := minf(y + .45, y1)
		var lo := maxf(x0, XA - HB + yt / K)
		var hi := minf(minf(x1, XJ), XA + HB - yt / K)
		if hi - lo > .05: _col(label, Vector3(lo, y, z0), Vector3(hi, yt, z1), surface)
		y = yt

## A box on a slope from `a` to `b` (both on its walking line, b higher), `w` wide in x round `x`, `thick` deep under
## the line: a stair's or a step's ramp, which feet slide up smoothly over the treads drawn above it.
func _ramp(label: String, x: float, w: float, a: Vector3, b: Vector3, thick := .2) -> void:
	var d := Vector3(0, b.y - a.y, b.z - a.z)
	var ud := d.normalized()
	var nrm := Vector3(0, ud.z, -ud.y)
	var basis := Basis(Vector3(1, 0, 0), nrm, ud)
	var mid := Vector3(x, (a.y + b.y) * .5, (a.z + b.z) * .5) - nrm * thick * .5
	_colx(label, mid, Vector3(w, thick, d.length()), basis, "wood")

# --- Shell: plinth, floor, walls ------------------------------------------------------------------------------------

func _slopes() -> void:
	var th := atan(K)
	for side: int in [-1, 1]:
		var y0 := PL if side < 0 else TER
		var p0 := Vector2(XA + side * (HB - y0 / K), y0)
		var p1 := Vector2(XA, HB * K)
		_p0[side] = p0
		_u2[side] = (p1 - p0).normalized()
		_n2[side] = Vector2(side * sin(th), cos(th))
		_len[side] = p0.distance_to(p1)

func _slope_basis(side: int) -> Basis:
	var u2: Vector2 = _u2[side]
	var n2: Vector2 = _n2[side]
	var u := Vector3(u2.x, u2.y, 0)
	var n := Vector3(n2.x, n2.y, 0)
	return Basis(u, n, u.cross(n))

## A box lying on slope `side`: from s0 to s1 along it (metres up from its foot), its middle `depth` under the roof's
## outer face, `thick` across, from z0 to z1.
func _on_slope(id: String, side: int, s0: float, s1: float, depth: float, thick: float, z0: float, z1: float, col: Color) -> void:
	var p: Vector2 = (_p0[side] as Vector2) + (_u2[side] as Vector2) * ((s0 + s1) * .5) - (_n2[side] as Vector2) * depth
	_add_box(id, Transform3D(_slope_basis(side), Vector3(p.x, p.y, (z0 + z1) * .5)), Vector3(s1 - s0, thick, z1 - z0), col)

## How far up slope `side` the line `depth` under its outer face reaches height y; and the ridge.
func _s_at_y(side: int, y: float, depth: float) -> float:
	return (y - (_p0[side] as Vector2).y + (_n2[side] as Vector2).y * depth) / (_u2[side] as Vector2).y

func _s_at_ridge(side: int, depth: float) -> float:
	return (XA - (_p0[side] as Vector2).x + (_n2[side] as Vector2).x * depth) / (_u2[side] as Vector2).x

func _shell() -> void:
	# Stone plinth under all of it, the timber floor on it.
	bx("stone", Vector3(-6.85, -.3, Z0 - .05), Vector3(XE + .05, PL, Z1 + .05), Color(.9, .88, .86))
	bx("board", Vector3(-6.6, PL, Z0 + .05), Vector3(XE - .05, FL, Z1 - .05), Color(.86, .74, .6))
	_col("Cabin floor", Vector3(-6.85, -.3, Z0 - .05), Vector3(XE + .05, FL, Z1 + .05), "wood")

## A wall standing along x (axis "z": its thickness is along z) or along z (axis "x"), from a0 to a1 and y0 to y1,
## its outer face at `out` and the inside towards -`sign`; with holes [a0, a1, y0, y1] (windows). Inside it is lined
## with upright boards; outside a dark backing and log-cabin siding, rows of boards with dark gaps, up to the
## terrace's edge.
func _wall(axis: String, out: float, sign: float, a0: float, a1: float, y0: float, y1: float, holes: Array, label: String, siding := true) -> void:
	for r: Array in _cut(a0, a1, y0, y1, holes):
		_wbox("~board", axis, r[0], r[1], r[2], r[3], out - sign * WT, out, _vary(HONEY, .04))
		var c0 := _wp(axis, r[0], r[2], out - sign * WT)
		var c1 := _wp(axis, r[1], r[3], out + sign * .05)
		_col(label, c0.min(c1), c0.max(c1))
	if not siding: return
	var top := TER - .19
	for r: Array in _cut(a0, a1, y0, top, holes):
		_wbox("dark", axis, r[0], r[1], r[2], r[3], out, out + sign * .012, Color(.32, .25, .2))
	var wide: Array = []
	for h: Array in holes: wide.append([h[0] - .1, h[1] + .1, h[2] - .12, h[3] + .1])
	var y := y0 + .02
	while y < top - .05:
		var yt := minf(y + .2, top)
		for r: Array in _cut(a0, a1, y, yt, wide):
			var a: float = r[0]
			while a < r[1] - .01:
				var a2 := minf(a + _rng.randf_range(1.8, 4.2), r[1])
				if r[1] - a2 < .7: a2 = r[1]
				_wbox("oak", axis, a, a2 - .004, y, yt, out + sign * .012, out + sign * .048, _vary(Color(.9, .74, .58), .1))
				a = a2
		y = yt + .024
	# Fascia along the terrace's edge.
	_wbox("oak", axis, a0 - .05 * absf(sign), a1 + .05, top, TER + .015, out, out + sign * .06, _vary(HONEY, .04))

func _wp(axis: String, a: float, y: float, d: float) -> Vector3:
	return Vector3(a, y, d) if axis == "z" else Vector3(d, y, a)

func _wbox(id: String, axis: String, a0: float, a1: float, y0: float, y1: float, d0: float, d1: float, col: Color) -> void:
	bx(id, _wp(axis, a0, y0, d0), _wp(axis, a1, y1, d1), col)

## The rectangle a0..a1 x y0..y1 less the holes, as rectangles [a0, a1, y0, y1].
func _cut(a0: float, a1: float, y0: float, y1: float, holes: Array) -> Array:
	var ys := [y0, y1]
	for h: Array in holes:
		for v: float in [h[2], h[3]]:
			if v > y0 and v < y1 and not ys.has(v): ys.append(v)
	ys.sort()
	var out: Array = []
	for i in ys.size() - 1:
		var ya: float = ys[i]
		var yb: float = ys[i + 1]
		var spans: Array = [[a0, a1]]
		for h: Array in holes:
			if h[2] >= yb or h[3] <= ya: continue
			var next: Array = []
			for s: Array in spans:
				if h[1] <= s[0] or h[0] >= s[1]:
					next.append(s)
					continue
				if h[0] > s[0]: next.append([s[0], h[0]])
				if h[1] < s[1]: next.append([h[1], s[1]])
			spans = next
		for s: Array in spans:
			if s[1] - s[0] > .01: out.append([s[0], s[1], ya, yb])
	return out

## A window in a wall (see `_wall`): glass in the middle of the wall's thickness, a cross of glazing bars, trim
## boards round it outside and a sill.
func _window(axis: String, out: float, sign: float, a0: float, a1: float, y0: float, y1: float, label: String) -> void:
	var mid := out - sign * WT * .5
	_wbox("glass", axis, a0, a1, y0, y1, mid - .006, mid + .006, Color.WHITE)
	var g0 := _wp(axis, a0, y0, out - sign * WT)
	var g1 := _wp(axis, a1, y1, out)
	_col(label, g0.min(g1), g0.max(g1), "tile")
	var am := (a0 + a1) * .5
	_wbox("dark", axis, am - .03, am + .03, y0, y1, mid - .03, mid + .03, IRON.lerp(Color(.4, .3, .22), .6))
	var ym := (y0 + y1) * .5
	_wbox("dark", axis, a0, a1, ym - .03, ym + .03, mid - .03, mid + .03, IRON.lerp(Color(.4, .3, .22), .6))
	# Frame in the opening's sides, trim outside, sill.
	for s: Array in [[a0, a0 + .05, y0, y1], [a1 - .05, a1, y0, y1], [a0, a1, y1 - .05, y1], [a0, a1, y0, y0 + .04]]:
		_wbox("~oak", axis, s[0], s[1], s[2], s[3], out - sign * WT, out, _vary(HONEY, .04))
	var tc := _vary(Color(.86, .7, .54), .05)
	_wbox("~oak", axis, a0 - .11, a0, y0 - .02, y1 + .1, out, out + sign * .065, tc)
	_wbox("~oak", axis, a1, a1 + .11, y0 - .02, y1 + .1, out, out + sign * .065, tc)
	_wbox("oak", axis, a0 - .13, a1 + .13, y1, y1 + .12, out, out + sign * .075, tc)
	_wbox("oak", axis, a0 - .15, a1 + .15, y0 - .07, y0, out - sign * .02, out + sign * .1, tc)

# --- Roof -----------------------------------------------------------------------------------------------------------

func _roof() -> void:
	for side: int in [-1, 1]:
		var p0: Vector2 = _p0[side]
		var u2: Vector2 = _u2[side]
		var n2: Vector2 = _n2[side]
		var length: float = _len[side]
		var basis := _slope_basis(side)
		var n := Vector3(n2.x, n2.y, 0)
		# The slab: honey boards inside (the ceiling), shingles on top.
		var mid2 := (p0 + p0 + u2 * length) * .5 - n2 * RT * .5
		var at := Vector3(mid2.x, mid2.y, (ZF + ZB) * .5)
		_add_box("board", Transform3D(basis, at), Vector3(length, RT, ZB - ZF), Color(.9, .8, .68))
		_colx("Roof", at, Vector3(length, RT, ZB - ZF), basis, "wood")
		# Barge boards over the slab's ends.
		for z: float in [ZF - .035, ZB + .035]:
			_add_box("oak", Transform3D(basis, Vector3(mid2.x, mid2.y, z) + n * .05), Vector3(length + .04, RT + .17, .07), _vary(HONEY, .03))
		# Shingle courses, each lifted at its lower edge over the one below, in runs with staggered joints.
		var expose := .3
		var rows := int(ceil((length + .06) / expose))
		for r in rows:
			var s0 := -.07 + r * expose
			var s1 := minf(s0 + expose + .13, length + .02)
			var lo2 := p0 + u2 * s0 + n2 * .055
			var hi2 := p0 + u2 * s1 + n2 * .012
			var du := hi2 - lo2
			var ul := du.length()
			var uu := du / ul
			var nn2 := (n2 - uu * n2.dot(uu)).normalized()
			var ru := Vector3(uu.x, uu.y, 0)
			var rn := Vector3(nn2.x, nn2.y, 0)
			var rb := Basis(ru, rn, ru.cross(rn))
			var c2 := (lo2 + hi2) * .5 + nn2 * .016
			var z := ZF - .03
			while z < ZB + .03:
				var z2 := minf(z + _rng.randf_range(1.6, 4.0), ZB + .03)
				if ZB + .03 - z2 < .8: z2 = ZB + .03
				_add_box("planks", Transform3D(rb, Vector3(c2.x, c2.y, (z + z2) * .5)), Vector3(ul, .032, z2 - z - .008), _vary(SHINGLE, .1))
				z = z2
		# Ridge board.
		_on_slope("oak", side, length - .34, length + .02, -.1, .05, ZF - .06, ZB + .06, _vary(HONEY, .03))
		# Rafters under the inside face, from the floor (west) or the beam (east) to the ridge.
		var s_lo := _s_at_y(side, FL, RT + .1) if side < 0 else .3
		var s_hi := _s_at_ridge(side, RT + .1)
		for zr: float in [Z0 + .3, -3.0, -.2, 2.6, Z1 - .3]:
			_on_slope("oak", side, s_lo, s_hi, RT + .1, .2, zr - .07, zr + .07, _vary(Color(.86, .7, .54), .05))
	# Collar ties across the rafters.
	for zr: float in [Z0 + .3, -3.0, -.2, 2.6, Z1 - .3]:
		bx("oak", Vector3(XA - .95, 5.65, zr - .07), Vector3(XA + .95, 5.85, zr + .07), _vary(Color(.86, .7, .54), .05))
	# The stove's pipe out through the west slope, capped.
	var px := -4.95
	var pz := 2.7
	cyl("metal", Vector3(px, (1.53 + 3.95) * .5, pz), .075, 3.95 - 1.53, IRON)
	cyl("metal", Vector3(px, 3.98, pz), .13, .06, IRON)
	cyl("metal", Vector3(px, _y_out(px) + .06, pz), .16, .1, IRON)

# --- Gables ---------------------------------------------------------------------------------------------------------

func _front() -> void:
	var z0 := Z0
	var z1 := Z0 + WT
	# The wall west of the doors, under the slope, battens outside.
	prism("~board", _gable(-9.0, DOOR_X0 - .06, PL, HEAD_TOP), z0, z1, Color(.95, .85, .72))
	_band_cols("Front wall", -9.0, DOOR_X0 - .06, PL, HEAD_TOP, z0, z1)
	var bxx := -6.3
	while bxx < DOOR_X0 - .2:
		var top := minf(_y_out(bxx - .03), HEAD_TOP)
		if top > PL + .2: bx("~oak", Vector3(bxx - .03, PL, z0 - .03), Vector3(bxx + .03, top, z0), _vary(HONEY, .05))
		bxx += .42
	# Door frame and the beam over it, across the gable.
	var fc := Color(.42, .32, .24)
	bx("dark", Vector3(DOOR_X0 - .08, FL, z0 - .03), Vector3(DOOR_X0 + .03, DOOR_TOP, z1 + .02), fc)
	bx("dark", Vector3(DOOR_X1 - .03, FL, z0 - .03), Vector3(DOOR_X1 + .08, DOOR_TOP, z1 + .02), fc)
	bx("dark", Vector3(DOOR_X0, FL - .03, z0 - .04), Vector3(DOOR_X1, FL + .012, z1 + .02), fc)
	var hx0 := XA - HB + HEAD_TOP / K
	bx("oak", Vector3(hx0, DOOR_TOP, z0 - .05), Vector3(XJ, HEAD_TOP, z1 + .03), _vary(Color(.9, .76, .6), .03))
	_col("Front beam", Vector3(hx0, DOOR_TOP, z0 - .05), Vector3(XJ, HEAD_TOP, z1))
	# Four glass panels: the outer two fixed, the middle two slid open behind them (2.5 m clear between).
	var w := (DOOR_X1 - DOOR_X0) / 4.0
	_panel(DOOR_X0 + .03, DOOR_X0 + w, z0 + .035, "Front glass")
	_panel(DOOR_X1 - w, DOOR_X1 - .03, z0 + .035, "Front glass")
	_panel(DOOR_X0 + .07, DOOR_X0 + w + .04, z0 + .1, "Front glass", true)
	_panel(DOOR_X1 - w - .04, DOOR_X1 - .07, z0 + .1, "Front glass", true)
	# Glass above, up into the apex, with its bars.
	prism("glass", _gable(-9.0, 9.0, HEAD_TOP, 9.0), z0 + .07, z0 + .085, Color.WHITE)
	_band_cols("Front glass", -9.0, 9.0, HEAD_TOP, HB * K, z0 + .04, z0 + .11, "tile")
	for mx: float in [DOOR_X0 + w, XA, DOOR_X1 - w]:
		var top := minf(_y_out(mx - .05), _y_out(mx + .05)) - .02
		bx("~oak", Vector3(mx - .05, HEAD_TOP, z0 + .02), Vector3(mx + .05, top, z0 + .14), _vary(Color(.9, .76, .6), .03))
	for ty: float in [5.0, 6.55]:
		var half := HB - (ty + .12) / K
		bx("oak", Vector3(XA - half, ty, z0 + .02), Vector3(XA + half, ty + .12, z0 + .14), _vary(Color(.9, .76, .6), .03))
	# Trim along the soffit, where the glass meets the roof.
	for side: int in [-1, 1]:
		var s0 := _s_at_y(side, HEAD_TOP, RT + .05) if side < 0 else 0.0
		_on_slope("~oak", side, s0, _s_at_ridge(side, RT + .05), RT + .05, .1, z0 + .02, z0 + .14, _vary(Color(.9, .76, .6), .03))

## A glass door panel in a dark timber frame; `slid` ones carry a pull.
func _panel(x0: float, x1: float, zc: float, label: String, slid := false) -> void:
	var fc := Color(.36, .27, .2)
	var y0 := FL + .012
	var y1 := DOOR_TOP - .01
	bx("dark", Vector3(x0, y0, zc - .025), Vector3(x0 + .06, y1, zc + .025), fc)
	bx("dark", Vector3(x1 - .06, y0, zc - .025), Vector3(x1, y1, zc + .025), fc)
	bx("dark", Vector3(x0, y1 - .08, zc - .025), Vector3(x1, y1, zc + .025), fc)
	bx("dark", Vector3(x0, y0, zc - .025), Vector3(x1, y0 + .14, zc + .025), fc)
	bx("glass", Vector3(x0 + .06, y0 + .14, zc - .006), Vector3(x1 - .06, y1 - .08, zc + .006))
	if slid:
		var hx := x1 - .03 if x0 < XA else x0 + .03
		bx("metal", Vector3(hx - .012, FL + .9, zc + .03), Vector3(hx + .012, FL + 1.3, zc + .05), IRON)
	_col(label, Vector3(x0, FL, zc - .03), Vector3(x1, DOOR_TOP, zc + .03), "tile")

func _back() -> void:
	var z0 := Z1 - WT
	var z1 := Z1
	var wx0 := XA - .85
	var wx1 := XA + .85
	var wy0 := 4.55
	var wy1 := 5.95
	for r: Array in [[-9.0, 9.0, PL, wy0], [-9.0, 9.0, wy1, 9.0], [-9.0, wx0, wy0, wy1], [wx1, 9.0, wy0, wy1]]:
		prism("~board", _gable(r[0], r[1], r[2], r[3]), z0, z1, _vary(Color(.95, .85, .72), .03))
		_band_cols("Back wall", r[0], r[1], r[2], r[3], z0, z1)
	_window("z", Z1, 1.0, wx0, wx1, wy0, wy1, "Back window")
	# Battens outside, round the window.
	var x := XA - HB + .55
	while x < XJ - .05:
		var top := minf(_y_out(x - .03), _y_out(x + .03)) - .02
		if top > PL + .2:
			if x > wx0 - .16 and x < wx1 + .16:
				bx("~oak", Vector3(x - .03, PL, z1), Vector3(x + .03, wy0 - .08, z1 + .03), _vary(HONEY, .05))
				if top > wy1 + .14: bx("~oak", Vector3(x - .03, wy1 + .13, z1), Vector3(x + .03, top, z1 + .03), _vary(HONEY, .05))
			else:
				bx("~oak", Vector3(x - .03, PL, z1), Vector3(x + .03, top, z1 + .03), _vary(HONEY, .05))
		x += .42

# --- The extension: workshop and bunk room under the terrace --------------------------------------------------------

func _wing() -> void:
	# Outer walls, windows.
	var front_win := [3.6, 5.6, 1.55, 2.9]
	var east_win := [3.45, 4.95, 1.65, 2.85]
	var back_win := [3.25, 4.65, 1.75, 2.85]
	_wall("z", Z0, -1.0, XJ, XE, PL, CEIL, [front_win], "Workshop wall")
	_window("z", Z0, -1.0, front_win[0], front_win[1], front_win[2], front_win[3], "Workshop window")
	_wall("x", XE, 1.0, Z0, Z1, PL, CEIL, [east_win], "East wall")
	_window("x", XE, 1.0, east_win[0], east_win[1], east_win[2], east_win[3], "Bunk window")
	_wall("z", Z1, 1.0, XJ, XE, PL, CEIL, [back_win], "Bunk wall")
	_window("z", Z1, 1.0, back_win[0], back_win[1], back_win[2], back_win[3], "Bunk window")
	# Corner boards.
	var cc := _vary(HONEY, .03)
	bx("~oak", Vector3(XE - .02, PL, Z0 - .08), Vector3(XE + .08, TER + .015, Z0 + .02), cc)
	bx("~oak", Vector3(XE - .02, PL, Z1 - .02), Vector3(XE + .08, TER + .015, Z1 + .08), cc)
	bx("~oak", Vector3(XJ - .02, PL, Z0 - .07), Vector3(XJ + .13, TER + .015, Z0), cc)
	bx("~oak", Vector3(XJ - .02, PL, Z1), Vector3(XJ + .13, TER + .015, Z1 + .07), cc)
	# The beam the A-frame's east roof stands on, over the hall's open side; posts under it at the front and where
	# the wall begins.
	var gx0 := XJ - .36
	var gx1 := XJ + .02
	bx("oak", Vector3(gx0, 3.28, Z0 + WT), Vector3(gx1, CEIL + .02, Z1 - WT), _vary(Color(.9, .76, .58), .02))
	_col("Hall beam", Vector3(gx0, 3.28, Z0 + WT), Vector3(gx1, CEIL, Z1 - WT))
	var px0 := XJ - .27
	var px1 := XJ - .07
	bx("~oak", Vector3(px0, FL, Z0 + WT), Vector3(px1, 3.28, Z0 + WT + .2), _vary(HONEY, .03))
	_col("Hall post", Vector3(px0, FL, Z0 + WT), Vector3(px1, 3.28, Z0 + WT + .2))
	bx("~oak", Vector3(px0, FL, OPEN_Z - .2), Vector3(px1, 3.28, OPEN_Z), _vary(HONEY, .03))
	# The wall between the hall and the bunk room, with its doorway.
	var dy := FL + 2.3
	for r: Array in [[OPEN_Z, BUNK_Z0, FL, 3.28], [BUNK_Z1, Z1 - WT, FL, 3.28], [BUNK_Z0, BUNK_Z1, dy, 3.28]]:
		bx("~board", Vector3(px0 + .03, r[2], r[0]), Vector3(px1 - .03, r[3], r[1]), _vary(HONEY, .04))
		_col("Bunk wall", Vector3(px0, r[2], r[0]), Vector3(px1, r[3], r[1]))
	var tc := Color(.4, .3, .22)
	for z: float in [BUNK_Z0, BUNK_Z1 - .08]:
		bx("dark", Vector3(px0 - .02, FL, z), Vector3(px1 + .02, dy, z + .08), tc)
	bx("dark", Vector3(px0 - .02, dy, BUNK_Z0), Vector3(px1 + .02, dy + .1, BUNK_Z1), tc)
	# Workshop | bunk room.
	bx("~board", Vector3(px1, FL, PART_Z), Vector3(XE - WT, CEIL, PART_Z + .15), _vary(HONEY, .04))
	_col("Bunk wall", Vector3(px1, FL, PART_Z), Vector3(XE - WT, CEIL, PART_Z + .15))
	# Ceiling joists.
	var z := Z0 + WT + .5
	while z < Z1 - WT - .2:
		bx("oak", Vector3(XJ - .05, CEIL - .17, z - .06), Vector3(XE - WT, CEIL, z + .06), _vary(Color(.78, .62, .48), .05))
		z += 1.2

# --- Terrace --------------------------------------------------------------------------------------------------------

func _terrace() -> void:
	bx("board", Vector3(XJ - .3, CEIL, Z0 - .02), Vector3(XE + .02, TER - .04, Z1 + .02), Color(.92, .82, .7))
	_col("Terrace", Vector3(XJ - .3, CEIL, Z0 - .02), Vector3(XE + .02, TER, Z1 + .02), "wood")
	var x := XJ - .08
	while x < XE + .01:
		var x2 := minf(x + .16, XE + .02)
		bx("planks", Vector3(x + .005, TER - .04, Z0 - .01), Vector3(x2 - .005, TER, Z1 + .01), _vary(DECK, .1))
		x = x2
	# Railing round the three open sides; the east side opens onto the stair's landing.
	_rail_run(Vector3(XJ - .05, TER, Z0 + .05), Vector3(XE - .05, TER, Z0 + .05), "Terrace rail", true)
	_rail_run(Vector3(XJ - .05, TER, Z1 - .05), Vector3(XE - .05, TER, Z1 - .05), "Terrace rail", true)
	_rail_run(Vector3(XE - .05, TER, Z0 + .05), Vector3(XE - .05, TER, SZL), "Terrace rail", true)
	_rail_run(Vector3(XE - .05, TER, SZE), Vector3(XE - .05, TER, Z1 - .05), "Terrace rail", true)
	# A bench along the back rail and a crate for a table.
	_bench(Vector3(3.9, TER, Z1 - .45), 2.6, .42, .45, true)
	_crate(Vector3(3.9, TER, Z1 - 1.35), Vector3(.6, .5, .5))
	_col("Terrace table", Vector3(3.6, TER, Z1 - 1.6), Vector3(4.2, TER + .5, Z1 - 1.1))

## A timber railing from a to b (level, along x or z, a.y its foot): posts, top and foot rails, balusters (or one
## mid rail). Its collider stands its full height.
func _rail_run(a: Vector3, b: Vector3, label: String, balusters: bool, h := 1.02) -> void:
	var along_x := absf(b.x - a.x) > absf(b.z - a.z)
	var length := absf(b.x - a.x) if along_x else absf(b.z - a.z)
	var dir := (b - a).normalized()
	var side := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var posts := maxi(1, ceili(length / 1.6))
	for i in posts + 1:
		var p := a + dir * (length * i / posts)
		bx("~oak", p - side * .05 - dir * .05, p + side * .05 + dir * .05 + Vector3(0, h, 0), _vary(HONEY, .04))
	var cap := "oak"
	var lo := a - side * .065 + Vector3(0, h, 0)
	var hi := b + side * .065 + Vector3(0, h + .045, 0)
	bx("oak", lo, hi, _vary(Color(.88, .74, .58), .04))
	bx("oak", a - side * .03 + Vector3(0, .08, 0), b + side * .03 + Vector3(0, .15, 0), _vary(Color(.86, .72, .56), .04))
	if balusters:
		var n := int(length / .15)
		for i in range(1, n):
			var p := a + dir * (length * i / n)
			bx("~oak", p - side * .02 - dir * .02 + Vector3(0, .15, 0), p + side * .02 + dir * .02 + Vector3(0, h, 0), _vary(HONEY, .06))
	else:
		bx(cap, a - side * .025 + Vector3(0, h * .5, 0), b + side * .025 + Vector3(0, h * .5 + .08, 0), _vary(Color(.86, .72, .56), .04))
	_col(label, a.min(b) - side * .07 - (Vector3(.05, 0, 0) if along_x else Vector3(0, 0, .05)), a.max(b) + side * .07 + Vector3(0, h + .08, 0) + (Vector3(.05, 0, 0) if along_x else Vector3(0, 0, .05)))

# --- The stair up to the terrace ------------------------------------------------------------------------------------

func _stair() -> void:
	var n := 22
	var rise := TER / n
	var go := .27
	var zg := SZL - n * go
	var xc := (SX0 + SX1) * .5
	for i in range(1, n):
		var y := i * rise
		var za := SZL - (n - i) * go
		bx("oak", Vector3(SX0 + .07, y - .045, za - .025), Vector3(SX1 - .07, y, za + go), _vary(Color(.88, .76, .62), .07))
	var a := Vector3(xc, 0, zg)
	var b := Vector3(xc, TER, SZL)
	_ramp("Stair ramp", xc, SX1 - SX0, a, b)
	var d := b - a
	var ud := d.normalized()
	var nrm := Vector3(0, ud.z, -ud.y)
	var basis := Basis(Vector3(1, 0, 0), nrm, ud)
	for sx: float in [SX0 + .04, SX1 - .04]:
		var c := Vector3(sx, (a.y + b.y) * .5, (a.z + b.z) * .5) - nrm * .13
		_add_box("oak", Transform3D(basis, c), Vector3(.07, .3, d.length() + .25), _vary(Color(.84, .7, .55), .03))
	# The outer handrail: posts, a rail along the slope, a baluster a tread.
	var rail_h := .95
	var outer := SX1 - .045
	for t: float in [.08, .5, .93]:
		var p := a.lerp(b, t)
		bx("~oak", Vector3(outer - .045, p.y - .25, p.z - .045), Vector3(outer + .045, p.y + rail_h + .05, p.z + .045), _vary(HONEY, .04))
	_add_box("oak", Transform3D(basis, Vector3(outer, (a.y + b.y) * .5 + rail_h + .03, (a.z + b.z) * .5)), Vector3(.1, .05, d.length()), _vary(Color(.88, .74, .58), .03))
	for i in range(1, n):
		var zc := SZL - (n - i) * go + go * .5
		var line := (zc - zg) * rise / go
		bx("~oak", Vector3(outer - .02, i * rise, zc - .02), Vector3(outer + .02, line + rail_h, zc + .02), _vary(HONEY, .06))
	var hp := rail_h * ud.z
	_colx("Stair rail", Vector3(outer, (a.y + b.y) * .5, (a.z + b.z) * .5) + nrm * (hp + .1) * .5 - nrm * .05, Vector3(.12, hp + .15, d.length()), basis)
	# A handrail on brackets along the wall.
	_add_box("metal", Transform3D(basis, Vector3(XE + .11, (a.y + b.y) * .5 + .88, (a.z + b.z) * .5)), Vector3(.04, .04, d.length() - .4), IRON)
	for t: float in [.15, .5, .85]:
		var p := a.lerp(b, t)
		bx("metal", Vector3(XE + .04, p.y + .84, p.z - .015), Vector3(XE + .11, p.y + .87, p.z + .015), IRON)
	# Landing on posts, railed on its two open sides; a stone pad at the foot.
	var lx0 := XE + .055
	bx("planks", Vector3(lx0, TER - .06, SZL), Vector3(SX1, TER, SZE), _vary(DECK, .05))
	bx("oak", Vector3(lx0, TER - .28, SZL), Vector3(SX1, TER - .06, SZL + .1), _vary(HONEY, .04))
	bx("oak", Vector3(lx0, TER - .28, SZE - .1), Vector3(SX1, TER - .06, SZE), _vary(HONEY, .04))
	_col("Stair landing", Vector3(XE, TER - .28, SZL), Vector3(SX1, TER, SZE), "wood")
	for z: float in [SZL + .06, SZE - .06]:
		bx("~oak", Vector3(SX1 - .13, 0, z - .06), Vector3(SX1 - .01, TER - .06, z + .06), _vary(HONEY, .04))
		_col("Stair post", Vector3(SX1 - .13, 0, z - .06), Vector3(SX1 - .01, TER - .28, z + .06))
	var mz := -1.6
	var under := (mz - zg) * rise / go - .32
	bx("~oak", Vector3(SX1 - .14, 0, mz - .06), Vector3(SX1 - .02, under, mz + .06), _vary(HONEY, .04))
	_col("Stair post", Vector3(SX1 - .14, 0, mz - .06), Vector3(SX1 - .02, under, mz + .06))
	_rail_run(Vector3(SX1 - .05, TER, SZL), Vector3(SX1 - .05, TER, SZE), "Stair rail", true)
	_rail_run(Vector3(lx0, TER, SZE - .05), Vector3(SX1 - .05, TER, SZE - .05), "Stair rail", true)
	bx("stone", Vector3(SX0 - .05, -.1, zg - .7), Vector3(SX1 + .05, .03, zg + .05), Color(.85, .84, .82))

# --- The front deck -------------------------------------------------------------------------------------------------

func _deck() -> void:
	bx("dark", Vector3(DX0 + .04, 0, DZ0 + .04), Vector3(DX1 - .04, FL - .05, Z0 - .05), Color(.2, .16, .13))
	var rc := _vary(HONEY, .03)
	bx("oak", Vector3(DX0, .03, DZ0), Vector3(DX1, FL - .04, DZ0 + .05), rc)
	bx("oak", Vector3(DX0, .03, DZ0), Vector3(DX0 + .05, FL - .04, Z0 - .05), rc)
	bx("oak", Vector3(DX1 - .05, .03, DZ0), Vector3(DX1, FL - .04, Z0 - .05), rc)
	var x := DX0
	while x < DX1 - .01:
		var x2 := minf(x + .145, DX1)
		bx("planks", Vector3(x + .005, FL - .045, DZ0 - .03), Vector3(x2 - .005, FL, Z0 - .02), _vary(DECK, .1))
		x = x2
	_col("Deck", Vector3(DX0, 0, DZ0), Vector3(DX1, FL, Z0), "wood")
	# Wide steps down to the clearing.
	for i in range(1, 4):
		var top := FL - .15 * i
		var za := DZ0 - STEP_RUN * i
		var zb := DZ0 - STEP_RUN * (i - 1)
		bx("oak", Vector3(ST0, 0, za + .02), Vector3(ST1, top - .04, zb), _vary(HONEY, .04))
		bx("oak", Vector3(ST0 - .03, top - .045, za), Vector3(ST1 + .03, top, zb), _vary(Color(.88, .76, .62), .05))
	_ramp("Deck steps", (ST0 + ST1) * .5, ST1 - ST0, Vector3(0, 0, DZ0 - STEP_RUN * 4), Vector3(0, FL, DZ0))
	# Rails on its sides (stopping short of the roof's overhang on the west), benches along its front.
	_rail_run(Vector3(DX0 + .05, FL, DZ0 + .05), Vector3(DX0 + .05, FL, ZF - .15), "Deck rail", false, .95)
	_rail_run(Vector3(DX1 - .05, FL, DZ0 + .05), Vector3(DX1 - .05, FL, Z0 - .05), "Deck rail", false, .95)
	_rail_run(Vector3(DX0 + .05, FL, DZ0 + .05), Vector3(ST0 - .05, FL, DZ0 + .05), "Deck rail", false, .95)
	_rail_run(Vector3(ST1 + .05, FL, DZ0 + .05), Vector3(DX1 - .05, FL, DZ0 + .05), "Deck rail", false, .95)
	_bench(Vector3((DX0 + ST0) * .5, FL, DZ0 + .36), (ST0 - DX0) - .35, .42, .44, true)
	_bench(Vector3((ST1 + DX1) * .5, FL, DZ0 + .36), (DX1 - ST1) - .35, .42, .44, true)

# --- Furniture ------------------------------------------------------------------------------------------------------

## A plank bench on two slab legs.
func _bench(c: Vector3, length: float, depth: float, h: float, along_x: bool) -> void:
	var la := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var lw := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var half := length * .5
	var id := "oak"
	for k in 2:
		var w0 := -depth * .5 + k * depth * .5
		bx(id, c - la * half + lw * (w0 + .005) + Vector3(0, h - .06, 0), c + la * half + lw * (w0 + depth * .5 - .005) + Vector3(0, h, 0), _vary(Color(.9, .76, .6), .05))
	for s: float in [-1.0, 1.0]:
		var lc := c + la * s * (half - .2)
		bx("~oak", lc - la * .035 - lw * (depth * .5 - .04), lc + la * .035 + lw * (depth * .5 - .04) + Vector3(0, h - .06, 0), _vary(HONEY, .05))
	bx(id, c - la * (half - .2) - lw * .03 + Vector3(0, .12, 0), c + la * (half - .2) + lw * .03 + Vector3(0, .2, 0), _vary(HONEY, .05))
	_col("Bench", c - la * half - lw * depth * .5, c + la * half + lw * depth * .5 + Vector3(0, h, 0))

## A slatted wooden crate standing on the floor at c (bottom centre).
func _crate(c: Vector3, size: Vector3, col := Color(.86, .72, .56)) -> void:
	var lo := c - Vector3(size.x * .5, 0, size.z * .5)
	var hi := c + Vector3(size.x * .5, size.y, size.z * .5)
	bx("dark", lo + Vector3(.02, .02, .02), hi - Vector3(.02, .02, .02), Color(.3, .23, .18))
	var cc := _vary(col, .06)
	var n := 3
	var gap := size.y / n
	for i in n:
		var y0 := lo.y + i * gap + .01
		bx("oak", Vector3(lo.x, y0, lo.z), Vector3(hi.x, y0 + gap - .03, lo.z + .025), cc)
		bx("oak", Vector3(lo.x, y0, hi.z - .025), Vector3(hi.x, y0 + gap - .03, hi.z), cc)
		bx("oak", Vector3(lo.x, y0, lo.z), Vector3(lo.x + .025, y0 + gap - .03, hi.z), cc)
		bx("oak", Vector3(hi.x - .025, y0, lo.z), Vector3(hi.x, y0 + gap - .03, hi.z), cc)
	bx("board", Vector3(lo.x, hi.y - .025, lo.z), Vector3(hi.x, hi.y, hi.z), cc)
	for cx: float in [lo.x, hi.x - .05]:
		for cz: float in [lo.z, hi.z - .05]:
			bx("~oak", Vector3(cx, lo.y, cz), Vector3(cx + .05, hi.y, cz + .05), cc.darkened(.12))

func _model(path: String, at: Vector3, yaw := 0.0, scale := 1.0, tilt := Vector3.ZERO, solid := true, anchor := "bottom") -> Node3D:
	var n := InteriorModelKit.place(_props, path, at, yaw, scale, anchor, tilt)
	if solid and InteriorModelKit.fit_if_solid(_solid, n, path) == null:
		InteriorModelKit.fit_box(_solid, n, .02)
	return n

func _living() -> void:
	bx("rug", Vector3(-5.05, FL, -1.15), Vector3(-2.15, FL + .012, 1.15), Color(.95, .5, .36))
	# The sofa with its back to the low west slope, facing the room.
	_model("decor/sofa_02", Vector3(-4.95, FL, 0.0), 90.0)
	# Coffee table.
	var tc := Vector3(-3.55, FL, 0.0)
	bx("board", tc + Vector3(-.6, .4, -.36), tc + Vector3(.6, .46, .36), Color(.72, .54, .4))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			bx("~oak", tc + Vector3(sx * .52 - .035, 0, sz * .28 - .035), tc + Vector3(sx * .52 + .035, .4, sz * .28 + .035), _vary(HONEY, .05))
	bx("oak", tc + Vector3(-.52, .1, -.28), tc + Vector3(.52, .13, .28), _vary(HONEY, .05))
	_col("Coffee table", tc + Vector3(-.6, 0, -.36), tc + Vector3(.6, .46, .36))
	bx("paint", tc + Vector3(-.3, .13, -.15), tc + Vector3(.05, .21, .1), Color(.35, .42, .3))
	bx("paint", tc + Vector3(.12, .13, -.12), tc + Vector3(.4, .18, .14), Color(.55, .3, .22))
	cyl("paint", tc + Vector3(.25, .52, .05), .045, .12, Color(.9, .88, .82), Basis.IDENTITY, 10)
	# Benches either side.
	for bz: float in [-1.45, 1.45]:
		_bench(Vector3(-3.55, FL, bz), 1.5, .38, .45, true)
	# Wood stove on a stone hearth, the wood stacked by it.
	var sp := Vector3(-4.95, FL, 2.7)
	bx("stone", sp + Vector3(-.65, 0, -.62), sp + Vector3(.62, .07, .62), Color(.8, .78, .76))
	_model("nichols/nh_barrel_stove", sp + Vector3(0, .07, 0), 0.0)
	var lb := Basis(Vector3(1, 0, 0), PI * .5)
	for layer in 4:
		var count := 5 - layer
		for i in count:
			var lx := -5.22 + (i - (count - 1) * .5) * .15
			cyl("dark", Vector3(lx, FL + .07 + layer * .13, 1.62 + _rng.randf_range(-.04, .04)), .068, .46, _vary(Color(1.0, .86, .7), .15), lb, 7)
	_col("Firewood", Vector3(-5.6, FL, 1.36), Vector3(-4.84, FL + .52, 1.88))

func _stool(c: Vector3) -> void:
	cyl("board", c + Vector3(0, .735, 0), .19, .045, _vary(Color(.7, .52, .38), .05), Basis.IDENTITY, 12)
	cyl("metal", c + Vector3(0, .36, 0), .026, .7, IRON, Basis.IDENTITY, 6)
	cyl("metal", c + Vector3(0, .012, 0), .17, .024, IRON, Basis.IDENTITY, 12)
	ring("metal", c + Vector3(0, .26, 0), Basis(Vector3.RIGHT, -PI * .5), .14, .011, IRON, 12, 4)
	_col("Bar stool", c + Vector3(-.19, 0, -.19), c + Vector3(.19, .76, .19))

## A five-gallon water jug, standing (bottom centre c).
func _jug(c: Vector3) -> void:
	var blue := _vary(Color(.42, .62, .8), .04)
	cyl("paint", c + Vector3(0, .19, 0), .135, .38, blue, Basis.IDENTITY, 12)
	cyl("paint", c + Vector3(0, .405, 0), .09, .05, blue, Basis.IDENTITY, 10)
	cyl("paint", c + Vector3(0, .455, 0), .032, .06, Color(.25, .45, .75), Basis.IDENTITY, 8)

## A row of tins on a shelf, with plain coloured bands round them.
func _tins(x0: float, x1: float, y: float, z: float) -> void:
	var x := x0
	var bands := [Color(.66, .2, .16), Color(.22, .42, .26), Color(.8, .62, .2), Color(.86, .84, .78), Color(.25, .32, .55)]
	while x < x1:
		var tall := .11 if _rng.randf() < .7 else .16
		var b: Color = bands[_rng.randi() % bands.size()]
		cyl("metal", Vector3(x, y + tall * .5, z), .042, tall, TIN, Basis.IDENTITY, 8)
		cyl("paint", Vector3(x, y + tall * .5, z), .0435, tall * .62, b, Basis.IDENTITY, 8)
		x += .1 + _rng.randf_range(0, .02)

func _kitchen() -> void:
	# The bar, facing the room.
	bx("~board", Vector3(-3.6, FL, 3.55), Vector3(0.0, FL + .98, 4.15), Color(.92, .8, .66))
	bx("oak", Vector3(-3.72, FL + .98, 3.33), Vector3(.12, FL + 1.04, 4.2), Color(.72, .55, .4))
	bx("dark", Vector3(-3.6, FL, 3.51), Vector3(0.0, FL + .1, 3.56), Color(.3, .23, .18))
	cyl("metal", Vector3(-1.8, FL + .22, 3.42), .022, 3.5, IRON, Basis(Vector3(0, 0, 1), PI * .5), 6)
	_col("Bar", Vector3(-3.72, FL, 3.33), Vector3(.12, FL + 1.04, 4.2))
	for sx: float in [-2.95, -1.8, -.65]:
		_stool(Vector3(sx, FL, 2.92))
	_model("fields/lantern", Vector3(-3.25, FL + 1.04, 3.78), 20.0, 1.0, Vector3.ZERO, false)
	for i in 3:
		cyl("paint", Vector3(-.55 + i * .13, FL + 1.04 + .07, 3.82 + (i % 2) * .08), .045, .14, Color(.92, .9, .84), Basis.IDENTITY, 10)
	# The back counter along the back wall, open shelves under it.
	var c0x := -3.9
	var c1x := .2
	var cz0 := 5.2
	var cz1 := Z1 - WT
	bx("board", Vector3(c0x - .02, FL + .86, cz0 - .03), Vector3(c1x + .02, FL + .92, cz1), Color(.7, .52, .38))
	for px: float in [c0x, -1.87, c1x - .04]:
		bx("~oak", Vector3(px, FL, cz0), Vector3(px + .04, FL + .86, cz1), _vary(HONEY, .04))
	bx("oak", Vector3(c0x, FL + .04, cz0), Vector3(c1x, FL + .08, cz1), _vary(HONEY, .04))
	bx("oak", Vector3(c0x, FL + .44, cz0), Vector3(c1x, FL + .48, cz1), _vary(HONEY, .04))
	bx("dark", Vector3(c0x, FL, cz1 - .02), Vector3(c1x, FL + .86, cz1), Color(.32, .25, .2))
	_col("Back counter", Vector3(c0x - .02, FL, cz0 - .03), Vector3(c1x + .02, FL + .92, cz1))
	# Under it: crates of supplies, jugs, a pot.
	_crate(Vector3(-3.4, FL + .08, 5.52), Vector3(.62, .34, .5))
	_crate(Vector3(-2.55, FL + .08, 5.52), Vector3(.55, .34, .5), Color(.8, .66, .5))
	for jx: float in [-1.55, -1.18]:
		cyl("metal", Vector3(jx, FL + .08 + .09, 5.5), .15, .18, Color(.32, .3, .28), Basis.IDENTITY, 12)
		ring("metal", Vector3(jx, FL + .08 + .18, 5.5), Basis(Vector3.RIGHT, -PI * .5), .15, .012, Color(.32, .3, .28), 12, 4)
	_tins(-.75, .05, FL + .08, 5.4)
	_tins(-.75, .05, FL + .08, 5.6)
	_tins(-3.75, -2.05, FL + .48, 5.45)
	for i in 4:
		bx("paint", Vector3(-1.75 + i * .4, FL + .48, 5.3), Vector3(-1.4 + i * .4, FL + .76 + (i % 2) * .05, 5.75), _vary(Color(.66, .52, .36), .06))
	# On it: a camp stove with a pot, a wash tub, the first-aid box, jars.
	bx("metal", Vector3(-3.3, FL + .92, 5.35), Vector3(-2.72, FL + 1.02, 5.68), Color(.22, .3, .24))
	for bx2: float in [-3.15, -2.87]:
		ring("metal", Vector3(bx2, FL + 1.03, 5.52), Basis(Vector3.RIGHT, -PI * .5), .07, .01, IRON, 10, 4)
	cyl("metal", Vector3(-3.15, FL + 1.04 + .08, 5.52), .12, .16, Color(.2, .3, .42), Basis.IDENTITY, 14)
	cyl("metal", Vector3(-3.15, FL + 1.04 + .165, 5.52), .125, .015, Color(.2, .3, .42), Basis.IDENTITY, 14)
	bx("metal", Vector3(-3.0, FL + 1.18, 5.505), Vector3(-2.85, FL + 1.2, 5.535), IRON)
	bx("metal", Vector3(-2.2, FL + .92, 5.3), Vector3(-1.6, FL + 1.12, 5.7), Color(.5, .52, .52))
	bx("metal", Vector3(-2.15, FL + 1.1, 5.34), Vector3(-1.65, FL + 1.105, 5.66), Color(.3, .34, .36))
	_model("nichols/nh_medical_box", Vector3(-.75, FL + .92, 5.52), 0.0, 1.0, Vector3.ZERO, false)
	for i in 4:
		cyl("paint", Vector3(-1.25 + i * .12, FL + 1.0, 5.68), .045, .16, Color(.78, .56, .26).lerp(Color(.85, .78, .6), i * .25), Basis.IDENTITY, 8)
	# Shelves on the wall above: tins, jars, bottles of water, boxes, rope.
	var sc := _vary(Color(.88, .72, .55), .03)
	for i in 3:
		var y := FL + 1.45 + i * .45
		bx("oak", Vector3(-3.7, y - .04, Z1 - WT - .3), Vector3(.2, y, Z1 - WT), sc)
		for bx3: float in [-3.5, -1.75, 0.0]:
			bx("dark", Vector3(bx3 - .02, y - .2, Z1 - WT - .22), Vector3(bx3 + .02, y - .04, Z1 - WT), IRON.lerp(sc, .3))
	_tins(-3.6, -2.0, FL + 1.45, 5.73)
	_tins(-3.55, -2.4, FL + 1.45, 5.6)
	for i in 6:
		cyl("paint", Vector3(-1.8 + i * .12, FL + 1.45 + .13, 5.7), .045, .26, Color(.72, .84, .9), Basis.IDENTITY, 8)
		cyl("paint", Vector3(-1.8 + i * .12, FL + 1.45 + .275, 5.7), .02, .03, Color(.2, .4, .75), Basis.IDENTITY, 6)
	for i in 3:
		bx("paint", Vector3(-1.0 + i * .38, FL + 1.45, 5.58), Vector3(-.66 + i * .38, FL + 1.45 + .24 + (i % 2) * .06, 5.82), _vary(Color(.68, .54, .38), .06))
	for i in 5:
		cyl("paint", Vector3(-3.55 + i * .13, FL + 1.9 + .08, 5.68), .05, .16, Color(.8, .55, .25).lerp(Color(.6, .3, .2), i * .2), Basis.IDENTITY, 8)
	_tins(-2.8, -1.2, FL + 1.9, 5.7)
	ring("paint", Vector3(-.6, FL + 1.9 + .06, 5.68), Basis(Vector3.RIGHT, -PI * .5), .15, .035, Color(.72, .6, .4), 14, 5)
	ring("paint", Vector3(-.6, FL + 1.9 + .13, 5.68), Basis(Vector3.RIGHT, -PI * .5), .14, .035, Color(.7, .58, .38), 14, 5)
	_crate(Vector3(-3.2, FL + 2.35, 5.68), Vector3(.5, .3, .28))
	for i in 4:
		bx("paint", Vector3(-2.5 + i * .34, FL + 2.35, 5.58), Vector3(-2.2 + i * .34, FL + 2.35 + .2, 5.82), _vary(Color(.6, .5, .36), .08))
	_tins(-1.0, .1, FL + 2.35, 5.7)
	# Rope hanging from a peg by the shelves; a lantern hook.
	bx("dark", Vector3(.52, FL + 1.9, 5.74), Vector3(.58, FL + 1.96, Z1 - WT), IRON)
	ring("paint", Vector3(.55, FL + 1.66, 5.77), Basis.IDENTITY, .24, .03, Color(.72, .6, .4), 16, 5)
	ring("paint", Vector3(.55, FL + 1.64, 5.73), Basis(Vector3.UP, .15), .22, .03, Color(.68, .56, .36), 16, 5)
	# Water and stores in the low corner behind the bar.
	for jz: float in [4.95, 5.27, 5.59]:
		for jx: float in [-4.62, -4.3]:
			_jug(Vector3(jx, FL, jz))
	_crate(Vector3(-5.22, FL, 5.3), Vector3(.45, .36, .82))
	_crate(Vector3(-5.22, FL + .36, 5.3), Vector3(.42, .32, .78), Color(.8, .66, .5))
	_crate(Vector3(-5.2, FL, 4.35), Vector3(.5, .45, .7), Color(.8, .66, .5))
	_col("Stores", Vector3(-5.5, FL, 3.98), Vector3(-4.12, FL + .7, Z1 - WT))
	# A gas bottle by the stove's end of the counter.
	var gb := Vector3(.55, FL, 5.45)
	cyl("paint", gb + Vector3(0, .32, 0), .16, .5, Color(.62, .2, .16), Basis.IDENTITY, 14)
	cyl("paint", gb + Vector3(0, .6, 0), .12, .06, Color(.62, .2, .16), Basis.IDENTITY, 14)
	cyl("paint", gb + Vector3(0, .035, 0), .15, .07, Color(.3, .28, .26), Basis.IDENTITY, 14)
	cyl("metal", gb + Vector3(0, .67, 0), .03, .08, Color(.7, .62, .35), Basis.IDENTITY, 8)
	ring("metal", gb + Vector3(0, .72, 0), Basis(Vector3.RIGHT, -PI * .5), .09, .012, Color(.4, .4, .4), 12, 4)
	_col("Gas bottle", gb + Vector3(-.17, 0, -.17), gb + Vector3(.17, .75, .17))

func _workshop() -> void:
	var x0 := 6.02
	var x1 := XE - WT - .005
	var z0 := -4.55
	var z1 := -1.3
	bx("board", Vector3(x0, FL + .86, z0), Vector3(x1, FL + .93, z1), Color(.8, .62, .45))
	for z: float in [z0 + .05, (z0 + z1) * .5, z1 - .05]:
		for x: float in [x0 + .05, x1 - .05]:
			bx("~oak", Vector3(x - .045, FL, z - .045), Vector3(x + .045, FL + .86, z + .045), _vary(HONEY, .05))
	bx("oak", Vector3(x0, FL + .74, z0), Vector3(x0 + .03, FL + .86, z1), _vary(HONEY, .04))
	bx("oak", Vector3(x0 + .03, FL + .16, z0 + .05), Vector3(x1, FL + .2, z1 - .05), _vary(HONEY, .04))
	_col("Workbench", Vector3(x0, FL, z0), Vector3(x1, FL + .93, z1))
	_crate(Vector3(6.42, FL + .2, -3.9), Vector3(.55, .3, .6))
	var bk := Vector3(6.42, FL + .2, -2.0)
	cyl("~oak", bk + Vector3(0, .17, 0), .15, .34, _vary(Color(.78, .62, .46), .05), Basis.IDENTITY, 12)
	for hy: float in [.05, .29]:
		ring("metal", bk + Vector3(0, hy, 0), Basis(Vector3.RIGHT, -PI * .5), .153, .01, IRON, 12, 4)
	_model("nichols/nh_bench_vice_01", Vector3(6.18, FL + .93, -4.25), -90.0, 1.0, Vector3.ZERO, false)
	# On the bench: offcuts, a box of nails, a hand plane.
	bx("board", Vector3(6.25, FL + .93, -3.4), Vector3(6.55, FL + .97, -2.6), Color(.86, .72, .55))
	bx("metal", Vector3(6.3, FL + .93, -2.3), Vector3(6.46, FL + 1.0, -2.14), Color(.4, .38, .34))
	bx("metal", Vector3(6.15, FL + .93, -1.9), Vector3(6.22, FL + 1.0, -1.62), Color(.5, .2, .15))
	# The tool wall over it.
	var wx := XE - WT
	bx("~oak", Vector3(wx - .03, FL + 1.12, z0 + .1), Vector3(wx, FL + 2.32, z1 - .1), Color(.86, .74, .6))
	_model("nichols/nh_handsaw_wood", Vector3(wx - .05, FL + 1.95, -3.95), 0.0, 1.0, Vector3.ZERO, false, "center")
	_model("nichols/nh_hatchet", Vector3(wx - .045, FL + 1.62, -3.25), 0.0, 1.3, Vector3.ZERO, false, "center")
	# A coil of wire on a peg.
	var wc := Vector3(wx - .045, FL + 1.78, -2.72)
	bx("dark", wc + Vector3(-.025, .14, -.02), wc + Vector3(.045, .18, .02), IRON)
	for i in 3:
		ring("metal", wc + Vector3(-.012 * i, 0, 0), Basis(Vector3.UP, PI * .5), .15 - i * .008, .009, Color(.45, .42, .38), 16, 4)
	_model("nichols/nh_crowbar_01", Vector3(wx - .05, FL + 1.72, -2.2), 0.0, 1.0, Vector3.ZERO, false, "center")
	# A hammer, a square and chisels made up on the board.
	bx("oak", Vector3(wx - .06, FL + 1.55, -1.95), Vector3(wx - .03, FL + 1.58, -1.65), Color(.7, .55, .4))
	bx("metal", Vector3(wx - .07, FL + 1.5, -1.68), Vector3(wx - .03, FL + 1.63, -1.62), IRON)
	bx("metal", Vector3(wx - .05, FL + 2.0, -1.95), Vector3(wx - .03, FL + 2.3, -1.92), Color(.55, .55, .52))
	bx("metal", Vector3(wx - .05, FL + 2.27, -1.95), Vector3(wx - .03, FL + 2.3, -1.75), Color(.55, .55, .52))
	for i in 4:
		var cz := -4.35 + i * .09
		bx("oak", Vector3(wx - .06, FL + 1.35, cz - .015), Vector3(wx - .035, FL + 1.47, cz + .015), Color(.62, .42, .28))
		bx("metal", Vector3(wx - .055, FL + 1.24, cz - .01), Vector3(wx - .04, FL + 1.35, cz + .01), Color(.55, .55, .52))
	_model("nichols/nh_sledgehammer_01", Vector3(6.6, FL, -.95), 0.0, 1.0, Vector3(0, 0, -10), false)
	_model("nichols/nh_metal_tool_chest", Vector3(6.6, FL, -5.3), -90.0)
	# Lumber rack along the bunk room's wall.
	var rz0 := -.38
	var rz1 := PART_Z
	for ux: float in [1.7, 3.7, 5.7]:
		bx("~oak", Vector3(ux - .04, FL, rz1 - .09), Vector3(ux + .04, FL + 1.85, rz1), _vary(HONEY, .04))
		for ay: float in [.35, .95, 1.55]:
			bx("oak", Vector3(ux - .03, FL + ay - .05, rz0), Vector3(ux + .03, FL + ay, rz1), _vary(HONEY, .04))
	for ay: float in [.35, .95, 1.55]:
		var layers := 3 if ay < 1.0 else 2
		for l in layers:
			var z := rz0 + .03
			while z < rz1 - .2:
				var len := _rng.randf_range(3.2, 4.3)
				var xs := 1.55 + _rng.randf_range(0, 4.3 - len)
				bx("oak", Vector3(xs, FL + ay + l * .045, z), Vector3(xs + len, FL + ay + l * .045 + .04, z + .19), _vary(Color(1.0, .9, .76), .08))
				z += .21
	_col("Lumber rack", Vector3(1.55, FL, rz0), Vector3(5.85, FL + 1.85, rz1))
	# Two sawhorses with a plank across.
	var lb := Basis(Vector3(0, 0, 1), .26)
	var rb := Basis(Vector3(0, 0, 1), -.26)
	for sx: float in [4.05, 5.35]:
		bx("oak", Vector3(sx - .05, FL + .72, -5.55), Vector3(sx + .05, FL + .8, -4.75), _vary(HONEY, .04))
		for lz: float in [-5.45, -4.85]:
			_add_box("~oak", Transform3D(lb, Vector3(sx - .1, FL + .37, lz)), Vector3(.06, .78, .06), _vary(HONEY, .05))
			_add_box("~oak", Transform3D(rb, Vector3(sx + .1, FL + .37, lz)), Vector3(.06, .78, .06), _vary(HONEY, .05))
	bx("board", Vector3(3.65, FL + .8, -5.28), Vector3(5.85, FL + .845, -5.02), Color(.92, .78, .6))
	_col("Sawhorses", Vector3(3.65, FL, -5.6), Vector3(5.85, FL + .85, -4.7))
	# Plywood leaning on the front wall.
	for i in 2:
		var tilt := Basis(Vector3(1, 0, 0), -.16 - i * .04)
		_add_box("board", Transform3D(tilt, Vector3(1.45 + .62 + i * .08, FL + 1.1, Z0 + WT + .2 + i * .05)), Vector3(1.22, 2.2, .018), _vary(Color(.96, .84, .66), .03))
	_col("Plywood", Vector3(1.4, FL, Z0 + WT), Vector3(2.8, FL + 2.2, Z0 + WT + .5))

## A bed: frame, headboard, mattress, a blanket drawn up and a pillow. `c` its middle on the floor; its head towards
## +along (x if along_x).
func _bed(c: Vector3, along_x: bool, blanket: Color) -> void:
	var b := func(id: String, a0: float, a1: float, y0: float, y1: float, w0: float, w1: float, col: Color) -> void:
		if along_x: bx(id, Vector3(c.x + a0, c.y + y0, c.z + w0), Vector3(c.x + a1, c.y + y1, c.z + w1), col)
		else: bx(id, Vector3(c.x + w0, c.y + y0, c.z + a0), Vector3(c.x + w1, c.y + y1, c.z + a1), col)
	var along := "oak"
	var across := "oak"
	var fc := _vary(Color(.86, .7, .54), .05)
	b.call(along, -1.03, 1.03, .12, .3, -.49, -.43, fc)
	b.call(along, -1.03, 1.03, .12, .3, .43, .49, fc)
	b.call(across, -1.03, -.97, .12, .42, -.49, .49, fc)
	for a: float in [-.99, .99]:
		for w: float in [-.45, .45]:
			b.call("~oak", a - .04, a + .04, 0.0, .3, w - .04, w + .04, fc)
	b.call("dark", -.98, .98, .24, .27, -.44, .44, Color(.35, .27, .2))
	b.call(across, .97, 1.04, 0.0, .86, -.49, .49, fc)
	b.call(across, .95, 1.06, .86, .9, -.52, .52, fc.darkened(.1))
	b.call("paint", -.98, .96, .27, .45, -.44, .44, Color(.86, .83, .76))
	b.call("fabric", -1.0, .35, .45, .49, -.47, .47, blanket)
	b.call("fabric", -1.0, .35, .29, .49, -.48, -.45, blanket)
	b.call("fabric", -1.0, .35, .29, .49, .45, .48, blanket)
	b.call("fabric", -1.04, -1.0, .3, .49, -.47, .47, blanket)
	b.call("fabric", .25, .42, .45, .515, -.47, .47, blanket.lightened(.15))
	b.call("paint", .55, .93, .45, .56, -.3, .3, Color(.92, .9, .86))
	var lo := Vector3(c.x - 1.04, c.y, c.z - .5) if along_x else Vector3(c.x - .5, c.y, c.z - 1.04)
	var hi := Vector3(c.x + 1.06, c.y + .52, c.z + .5) if along_x else Vector3(c.x + .5, c.y + .52, c.z + 1.06)
	_col("Bed", lo, hi)

func _bunks() -> void:
	_bed(Vector3(2.05, FL, 4.8), false, Color(.72, .26, .2))
	_bed(Vector3(3.95, FL, 4.8), false, Color(.3, .46, .3))
	_bed(Vector3(5.85, FL, 4.8), false, Color(.3, .36, .55))
	_bed(Vector3(5.8, FL, 1.3), true, Color(.78, .6, .26))
	_bed(Vector3(5.8, FL, 2.7), true, Color(.55, .34, .26))
	bx("rug", Vector3(2.4, FL, 1.0), Vector3(4.3, FL + .012, 3.0), Color(.85, .62, .42))
	# Crates for night tables, a candle on one; a footlocker; two packs.
	_crate(Vector3(3.0, FL, 5.5), Vector3(.45, .42, .38))
	_crate(Vector3(4.9, FL, 5.5), Vector3(.45, .42, .38), Color(.8, .66, .5))
	bx("paint", Vector3(2.93, FL + .42, 5.44), Vector3(3.07, FL + .48, 5.58), Color(.9, .88, .8))
	bx("glow", Vector3(2.98, FL + .48, 5.49), Vector3(3.02, FL + .56, 5.53))
	bx("paint", Vector3(4.78, FL + .42, 5.38), Vector3(5.02, FL + .47, 5.6), Color(.35, .3, .45))
	_col("Night crates", Vector3(2.77, FL, 5.31), Vector3(3.23, FL + .5, 5.69))
	_col("Night crates", Vector3(4.67, FL, 5.31), Vector3(5.13, FL + .5, 5.69))
	bx("dark", Vector3(3.55, FL, 3.2), Vector3(4.35, FL + .42, 3.62), Color(.38, .3, .24))
	bx("metal", Vector3(3.53, FL + .3, 3.18), Vector3(4.37, FL + .33, 3.64), IRON)
	_col("Footlocker", Vector3(3.55, FL, 3.2), Vector3(4.35, FL + .42, 3.62))
	for p: Array in [[Vector3(4.5, FL, 1.25), Color(.5, .46, .32)], [Vector3(4.5, FL, 2.62), Color(.55, .4, .28)]]:
		var pc: Vector3 = p[0]
		var col: Color = p[1]
		bx("paint", pc + Vector3(-.12, 0, -.17), pc + Vector3(.1, .46, .17), col)
		bx("paint", pc + Vector3(-.17, .05, -.13), pc + Vector3(-.12, .3, .13), col.darkened(.1))
		bx("paint", pc + Vector3(-.13, .42, -.17), pc + Vector3(.11, .5, .17), col.darkened(.15))

# --- Lamps ----------------------------------------------------------------------------------------------------------

## Phones draw two positional lights at most (project.godot `max_renderable_lights.mobile`): only the lamps numbered in
## `keep` stay (the bulbs and lamp glass still glow from their materials).
func keep_lights(keep: Array) -> void:
	var kept: Array[Light3D] = []
	var bases: Array[float] = []
	for i in lights.size():
		if i in keep:
			kept.append(lights[i])
			bases.append(_bases[i])
		else: lights[i].queue_free()
	lights = kept
	_bases = bases

func _light(at: Vector3, colour: Color, energy: float, reach: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = "Cabin lamp %d" % lights.size()
	l.position = at
	l.light_color = colour
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	l.distance_fade_enabled = true
	l.distance_fade_begin = 45.0
	l.distance_fade_length = 15.0
	add_child(l)
	lights.append(l)
	_bases.append(energy)
	return l

## A lamp under a dark shade hung on a rod from `top`.
func _pendant(at: Vector3, top: float, shade := .14) -> void:
	bx("metal!", at + Vector3(-.006, .06, -.006), Vector3(at.x + .006, top, at.z + .006), IRON)
	cyl("metal!", at + Vector3(0, .02, 0), shade, .12, IRON, Basis.IDENTITY, 12)
	cyl("glow", at + Vector3(0, -.05, 0), shade * .55, .05, Color.WHITE, Basis.IDENTITY, 10)

func _lamps() -> void:
	# The hall: a hoop of lamps hung from the middle collar tie (the one light that throws shadows).
	var hoop := Vector3(XA, 4.25, -.2)
	var hang := Vector3(XA, 4.95, -.2)
	bx("metal!", hang + Vector3(-.008, 0, -.008), Vector3(XA + .008, 5.65, -.192), IRON)
	for i in 3:
		var a := TAU * i / 3.0 + .5
		_rod("metal!", hang, hoop + Vector3(cos(a) * .42, 0, sin(a) * .42), .01, IRON)
	ring("metal!", hoop, Basis(Vector3.RIGHT, -PI * .5), .42, .018, IRON, 18, 4)
	for i in 6:
		var a := TAU * i / 6.0
		var p := hoop + Vector3(cos(a) * .42, .03, sin(a) * .42)
		cyl("metal!", p, .03, .04, IRON, Basis.IDENTITY, 6)
		cyl("glow", p + Vector3(0, .07, 0), .028, .1, Color.WHITE, Basis.IDENTITY, 6)
	_light(Vector3(XA, 4.05, -.2), WARM, 1.7, 10.0, true)
	# Over the bar.
	for px: float in [-2.65, -.85]:
		_pendant(Vector3(px, FL + 2.05, 3.78), _y_out(px) - .4)
	_light(Vector3(-1.75, FL + 1.85, 3.7), WARM, .9, 5.5)
	# The workshop: two shop lamps.
	for p: Vector3 in [Vector3(3.9, CEIL - .55, -2.7), Vector3(6.25, CEIL - .65, -2.9)]:
		_pendant(p, CEIL, .2)
	_light(Vector3(4.6, CEIL - .7, -2.8), WARM, 1.2, 6.5)
	# The bunk room: a lantern from the ceiling.
	var bl := Vector3(3.95, CEIL - .7, 2.4)
	bx("metal!", bl + Vector3(-.006, .2, -.006), Vector3(bl.x + .006, CEIL - .17, bl.z + .006), IRON)
	for s: Vector3 in [Vector3(-.1, 0, -.1), Vector3(.1, 0, -.1), Vector3(-.1, 0, .1), Vector3(.1, 0, .1)]:
		bx("metal!", bl + s - Vector3(.012, .15, .012), bl + s + Vector3(.012, .15, .012), IRON)
	bx("metal!", bl + Vector3(-.13, .15, -.13), bl + Vector3(.13, .2, .13), IRON)
	bx("glow", bl + Vector3(-.07, -.12, -.07), bl + Vector3(.07, .1, .07))
	_light(bl, WARM, .8, 5.5)
	# The stove's glow.
	_light(Vector3(-4.55, FL + .55, 2.7), Color(1.0, .55, .25), .7, 3.2)
	# A lantern on the beam over the doors.
	var pl := Vector3(XA, DOOR_TOP - .02, Z0 - .2)
	bx("metal!", Vector3(pl.x - .02, HEAD_TOP - .15, Z0 - .04), Vector3(pl.x + .02, HEAD_TOP - .1, Z0 - .2), IRON)
	bx("metal!", pl + Vector3(-.1, .05, -.1), pl + Vector3(.1, .1, .1), IRON)
	bx("metal!", pl + Vector3(-.09, -.3, -.09), pl + Vector3(.09, -.27, .09), IRON)
	bx("glow", pl + Vector3(-.06, -.27, -.06), pl + Vector3(.06, .05, .06))
	_light(pl + Vector3(0, -.15, -.25), WARM, .9, 6.0)

## Warm bulbs on sagging wires between tall posts over the terrace.
func _string_lights() -> void:
	var xw := XJ + .32
	var xe := XE - .16
	var posts := [Vector3(xw, TER, Z0 + .22), Vector3(xe, TER, Z0 + .22), Vector3(xe, TER, -.4), Vector3(xe, TER, Z1 - .22), Vector3(xw, TER, Z1 - .22), Vector3(xw, TER, -.4)]
	var ph := 2.65
	for p: Vector3 in posts:
		bx("~oak", p + Vector3(-.05, 0, -.05), p + Vector3(.05, ph, .05), _vary(HONEY, .04))
		bx("metal!", p + Vector3(-.06, ph - .04, -.06), p + Vector3(.06, ph, .06), IRON)
		_col("Light post", p + Vector3(-.06, 0, -.06), p + Vector3(.06, ph, .06))
	for pair: Array in [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 0], [0, 2], [2, 4]]:
		var a: Vector3 = posts[pair[0]] + Vector3(0, ph - .08, 0)
		var b: Vector3 = posts[pair[1]] + Vector3(0, ph - .08, 0)
		var span := a.distance_to(b)
		var sag := .2 + span * .045
		var steps := 8
		var last := a
		for i in range(1, steps + 1):
			var t := float(i) / steps
			var p := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
			var d := p - last
			_add_box("metal!", Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), (last + p) * .5), Vector3(.012, .012, d.length() + .01), Color(.08, .08, .08))
			last = p
		var bulbs := int(span / .48)
		for i in range(1, bulbs):
			var t := float(i) / bulbs
			var p := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
			cyl("metal!", p + Vector3(0, -.025, 0), .011, .05, Color(.1, .1, .1), Basis.IDENTITY, 6)
			cyl("glow", p + Vector3(0, -.083, 0), .024, .066, Color.WHITE, Basis.IDENTITY, 8)
	for z: float in [-3.5, 0.0, 3.5]:
		_light(Vector3((xw + xe) * .5, TER + 2.0, z), WARM, .55, 5.0)

# --- Meshes, spots, keep-outs ---------------------------------------------------------------------------------------

func _commit() -> void:
	var in_mats := 0
	var in_meshes := 0
	for id: String in _kits:
		var t0 := Time.get_ticks_usec()
		var mesh := (_kits[id] as InteriorBoxKit).commit()
		in_meshes += Time.get_ticks_usec() - t0
		if mesh == null: continue
		var mi := MeshInstance3D.new()
		mi.name = "Cabin " + id
		mi.mesh = mesh
		t0 = Time.get_ticks_usec()
		mi.material_override = _mat(id.trim_prefix("~").trim_suffix("!"))
		in_mats += Time.get_ticks_usec() - t0
		timings["of which materials"] = in_mats / 1000.0
		timings["of which mesh arrays"] = in_meshes / 1000.0
		if id.begins_with("~"): mi.transform = Transform3D(_rot, Vector3.ZERO)
		if id in ["glass", "glow"] or id.ends_with("!"): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_kits.clear()

func _spots() -> void:
	entrance = Vector3(XA, FL, Z0 - 1.4)
	# The Ammo Chest inside the doors on the west, facing the way in; the Materializer in the workshop, facing the
	# doors. Neither has anything within 1.8 m of it.
	chest_spot = Transform3D(Basis(Vector3.UP, -PI * .5), Vector3(-3.4, FL, -3.9))
	var m := Vector3(3.4, FL, -2.6)
	var to := entrance - m
	to.y = 0.0
	materializer_spot = Transform3D(Basis.looking_at(to.normalized(), Vector3.UP), m)
	spawn_spots = [Vector3(-1.8, FL, -1.2), Vector3(-.4, FL, -1.4), Vector3(-1.9, FL, .3), Vector3(-.5, FL, .2), Vector3(-1.2, FL, 1.6)]
	lookout = Vector3(4.3, TER, -5.0)
	keepout = [
		AABB(Vector3(-7.0, -.3, ZF - .1), Vector3(XE + .1 + 7.0, HB * K + .5, ZB + .1 - ZF + .1)),
		AABB(Vector3(DX0, 0, DZ0), Vector3(DX1 - DX0, 1.7, Z0 - DZ0)),
		AABB(Vector3(ST0 - .05, 0, DZ0 - STEP_RUN * 4), Vector3(ST1 - ST0 + .1, .7, STEP_RUN * 4)),
		AABB(Vector3(ST0 - .05, 0, DZ0 - STEP_RUN * 4 - 1.5), Vector3(ST1 - ST0 + .1, 2.5, 1.5)),
		AABB(Vector3(XE, 0, SZL - 22 * .27 - .75), Vector3(SX1 - XE + .1, TER + 1.2, SZE - (SZL - 22 * .27 - .75))),
		AABB(Vector3(XE - .1, 0, SZL - 22 * .27 - .75 - 1.5), Vector3(SX1 - XE + .3, 2.5, 1.5)),
	]
	for p: Vector3 in [Vector3(XJ + .32, TER, Z0 + .22), Vector3(XE - .16, TER, Z0 + .22), Vector3(XE - .16, TER, -.4), Vector3(XE - .16, TER, Z1 - .22), Vector3(XJ + .32, TER, Z1 - .22), Vector3(XJ + .32, TER, -.4)]:
		keepout.append(AABB(p - Vector3(.15, 0, .15), Vector3(.3, 2.7, .3)))
