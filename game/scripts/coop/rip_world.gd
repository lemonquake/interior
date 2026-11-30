extends "res://scripts/coop/outer_kit.gd"
## 0.73: the Rip Room, laid down once on every peer behind the board at Doctor Louie's door (scripts/coop/riproom.gd
## runs the night in it). Owner's brief (2026-11-27, references work/Reference/Rip Room): the weirdest, most uncanny
## place of all; very quiet, everything echoes; huge rooms the squad climbs and vaults its way up through, one after
## another; dark, lit by little LEDs here and there; the first room has no infected; the second sends fast runners
## after them from far away (extreme tag round its obstacles), a key somewhere in it and, after the long way up, a long
## hallway of doors where only the right one opens; the fourth room vibrant and cute, which is what makes it eerie.
## Seven floors in all: these are the first five.
##
## The references, room by room:
##  - floor 1, the houses: whole houses built indoors on a red carpet under a drop ceiling (cream lap siding, white
##    trim, dark green roofs, pillars, potted plants), stacked up the far wall like the houses in the shaft picture,
##    to a gallery of damask wallpaper and brass sconces under a chandelier.
##  - floor 2, the yellow rooms: open floors stacked over each other with great holes cut through them, yellow
##    chevron wallpaper, mustard carpet, a grid of fluorescent panels (most of them dead), pillars through every floor;
##    on top, the long hallway of doors (the atrium's maroon doors in cream walls, red carpet, sconces).
##  - floor 3, the ballroom: red carpet in terraces and sunken pits, knotty pine panelling, red velvet curtains, crystal
##    chandeliers, a fireplace with portraits, a gallery round its far end.
##  - floor 4, the pastel rooms: the mall's pink arches over tiled columns and a floor of coloured glazed squares, the
##    pool room beside an office (salmon sofas, glass tables, cubicles), a diving tower in pastels.
##  - floor 5, the atrium: balconies of white railings round a void, cream siding, maroon doors, sconces, five storeys
##    under a drop ceiling; its stairs are gone.
## Between them stairs, long and narrow and dark; the last one is the mint and pink tiled stair.
##
## Rip-local metres (`p(x, y, z)` puts them in street-local): +z further in, +x east, the first floor at y 0. Each
## floor lies further north and higher than the last (floor bases B1..B5), so nothing overlaps.

const RO := Vector3(420.0, 0.0, 1500.0)
const B1 := 0.0
const B2 := 31.0
const B3 := 62.0
const B4 := 84.0
const B5 := 100.0
## Floor 1 (the houses): x -30..30, z 0..60, its ceiling 24; the gallery at 17 along the north wall.
const F1_TOP := 24.0
const GAL_Y := 17.0
## Floor 2 (the yellow rooms): x -32..32, z 90..154; its open floors; the hallway of doors beyond its north wall.
const F2_Z0 := 90.0
const F2_Z1 := 154.0
const F2_TOP := B2 + 24.0
const L := [B2, B2 + 5.0, B2 + 10.0, B2 + 15.0, B2 + 20.0]
const HALL_Z0 := 154.3
const HALL_Z1 := 158.4
const DOORS := 16
## Floor 3 (the ballroom): x -30..30, z 188..248; terraces; the gallery at B3 + 10.
const F3_Z0 := 188.0
const F3_Z1 := 248.0
const T3 := [B3, B3 + 1.2, B3 + 2.4, B3 + 3.6]
const MEZ := B3 + 10.0
## Floor 4 (the pastel rooms): x -20..20, z 272..336; the upper landing at B4 + 8.
const F4_Z0 := 272.0
const F4_Z1 := 336.0
const UP4 := B4 + 8.0
## Floor 5 (the atrium): x -12..12, z 354..398; balconies every 4.2 m.
const F5_Z0 := 354.0
const F5_Z1 := 398.0
const LV := [B5, B5 + 4.2, B5 + 8.4, B5 + 12.6, B5 + 16.8]
## The void at each balcony level 1..4: half width, z from, z to (it widens going up).
const VOID := [[0.0, 0.0, 0.0], [5.0, 361.0, 391.0], [6.6, 359.4, 392.6], [8.2, 357.8, 394.2], [9.8, 356.2, 395.8]]

const R_F1 := 0
const R_S1 := 1
const R_F2 := 2
const R_S2 := 3
const R_F3 := 4
const R_S3 := 5
const R_F4 := 6
const R_S4 := 7
const R_F5 := 8
const RROOTS := ["Rip Room: the houses", "Rip Room: the first stair", "Rip Room: the yellow rooms", "Rip Room: the second stair",
	"Rip Room: the ballroom", "Rip Room: the third stair", "Rip Room: the pastel rooms", "Rip Room: the tiled stair", "Rip Room: the atrium"]

## Materials.
const CARPET := "r:carpet|#6a161b"
const CARPET_Y := "r:carpet|#7a6a32"
const DAMASK := "r:damask|#b49c6c"
const SIDING := "r:siding|#d6c8a0"
const SIDING2 := "r:siding|#cbbf98"
const TRIM := "#e8e2d2"
const SHINGLE := "roof_slates_02|#4a5a4a"
const CEIL := "r:ceiling|#b4aa8c"
const CEIL_Y := "r:ceiling|#b0a466"
const CHEV := "r:chevron|#c8b448"
const WOOD := "dark_paneled_wood|#c08a52"
const VELVET := "velour_velvet|#701020"
const PLASTER := "white_plaster_02|#e4d6cc"
const PASTEL := "r:pastel"
const TILE_MINT := "r:tile|#a4dcc6"
const TILE_PINK := "r:tile|#f2b8bc"
const TILE_BLUE := "r:tile|#7ea8e2"
const TILE_YEL := "r:tile|#f0d868"
const TILE_SALMON := "r:tile|#f0b0a0"
const PINK := "white_plaster_02|#f0bcc2"
const MAROON := "#5a1a1e"
const BRASS := "#b8963c"
const STEEL := "#2c3034"
const WARM := Color(1.0, .78, .5)
const PALE := Color(.95, .92, .8)
const LED_R := Color(1.0, .1, .06)
const LED_G := Color(.2, 1.0, .4)
const LED_C := Color(.2, .85, 1.0)

## Places the night uses (rip-local).
const SPAWN := Vector3(0.0, 0.0, -7.0)
const KEY_AT := Vector3(-27.4, L[3] + .8, 121.0)
const END_DOOR := Vector3(6.0, LV[4], F5_Z1)

var _rmats := {}
var door_x: Array = []
## Which of the hallway's doors the key opens (from the run's seed: the same on every peer).
var right_door := 0
var right_leaf: Node3D
var key_node: Node3D
var seal_s1: Node3D
var seal_s2: Node3D
var seal_s3: Node3D
var seal_s4: Node3D
var burst_doors: Array = []
var watcher_at := Vector3.ZERO

func p(x: float, y: float, z: float) -> Vector3: return RO + Vector3(x, y, z)
func pv(v: Vector3) -> Vector3: return RO + v

func mat(id: String) -> Material:
	if not id.begins_with("r:"): return super.mat(id)
	if _rmats.has(id): return _rmats[id]
	var base := id.trim_prefix("r:")
	var tint := Color.WHITE
	if "|" in base:
		tint = Color(base.get_slice("|", 1))
		base = base.get_slice("|", 0)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = load("res://assets/riproom/%s.png" % base)
	sm.albedo_color = tint
	sm.uv1_triplanar = true
	sm.uv1_world_triplanar = true
	var size: float = {"carpet": 2.0, "damask": 1.0, "siding": 1.6, "chevron": 1.2, "ceiling": 1.2, "pastel": 2.4, "tile": .8}.get(base, 1.0)
	sm.uv1_scale = Vector3.ONE / size
	sm.roughness = {"carpet": 1.0, "damask": .8, "siding": .7, "chevron": .85, "ceiling": .95, "pastel": .08, "tile": .12}.get(base, .8)
	if base in ["pastel", "tile"]: sm.metallic_specular = .9
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_rmats[id] = sm
	return sm

func build_rip() -> void:
	zguard = true
	make_roots(RROOTS)
	under = range(RROOTS.size())
	right_door = rng.randi_range(2, DOORS - 3)
	floor1()
	stair1()
	floor2()
	hallway()
	stair2()
	floor3()
	stair3()
	floor4()
	stair4()
	floor5()
	seals()

# ---------------------------------------------------------------- pieces

## A solid block from y0 to y1 (its top is walked on).
func blk(r: int, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, id: String, top := "") -> void:
	span(r, p(x0, y0, z0), p(x1, y1, z1), id, true)
	if top != "": bx(r, p((x0 + x1) * .5, y1 + .006, (z0 + z1) * .5), Vector3(x1 - x0, .012, z1 - z0), top)

## A wall along x at z (thickness t, centred on z) from x0 to x1, y0 to y1, with openings [centre x, width, height].
func wall_x(r: int, z: float, x0: float, x1: float, y0: float, y1: float, id: String, gaps: Array = [], t := .3) -> void:
	var cuts: Array = gaps.duplicate()
	cuts.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var x := x0
	for g: Array in cuts:
		var a := float(g[0]) - float(g[1]) * .5
		var b := float(g[0]) + float(g[1]) * .5
		if a > x: span(r, p(x, y0, z - t * .5), p(a, y1, z + t * .5), id, true)
		doorway(p(float(g[0]), y0, z), Vector3.BACK, b - a, float(g[2]))
		if y0 + float(g[2]) < y1: span(r, p(a, y0 + float(g[2]), z - t * .5), p(b, y1, z + t * .5), id, true)
		x = b
	if x < x1: span(r, p(x, y0, z - t * .5), p(x1, y1, z + t * .5), id, true)

func wall_z(r: int, x: float, z0: float, z1: float, y0: float, y1: float, id: String, gaps: Array = [], t := .3) -> void:
	var cuts: Array = gaps.duplicate()
	cuts.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var z := z0
	for g: Array in cuts:
		var a := float(g[0]) - float(g[1]) * .5
		var b := float(g[0]) + float(g[1]) * .5
		if a > z: span(r, p(x - t * .5, y0, z), p(x + t * .5, y1, a), id, true)
		doorway(p(x, y0, float(g[0])), Vector3.RIGHT, b - a, float(g[2]))
		if y0 + float(g[2]) < y1: span(r, p(x - t * .5, y0 + float(g[2]), a), p(x + t * .5, y1, b), id, true)
		z = b
	if z < z1: span(r, p(x - t * .5, y0, z), p(x + t * .5, y1, z1), id, true)

## A slab (top at y) over x0..x1, z0..z1 with rectangular holes [x0, x1, z0, z1]: cut into strips between the holes'
## x edges. `under` is drawn as its ceiling (a thin skin under it), `edge` along every edge it has.
func slab(r: int, x0: float, x1: float, z0: float, z1: float, y: float, top: String, holes: Array, below := "", thick := .45, edge := "") -> void:
	var xs := [x0, x1]
	for h: Array in holes:
		for v in [float(h[0]), float(h[1])]:
			if v > x0 and v < x1 and not v in xs: xs.append(v)
	xs.sort()
	for i in xs.size() - 1:
		var a: float = xs[i]
		var b: float = xs[i + 1]
		var mid := (a + b) * .5
		var cuts: Array = []
		for h: Array in holes:
			if mid > float(h[0]) and mid < float(h[1]): cuts.append([maxf(float(h[2]), z0), minf(float(h[3]), z1)])
		cuts.sort_custom(func(u, v): return float(u[0]) < float(v[0]))
		var z := z0
		for c: Array in cuts:
			if float(c[0]) > z: _slab_piece(r, a, b, z, float(c[0]), y, top, below, thick, edge)
			z = maxf(z, float(c[1]))
		if z < z1: _slab_piece(r, a, b, z, z1, y, top, below, thick, edge)

func _slab_piece(r: int, a: float, b: float, z0: float, z1: float, y: float, top: String, below: String, thick: float, edge: String) -> void:
	if b - a < .05 or z1 - z0 < .05: return
	span(r, p(a, y - thick, z0), p(b, y, z1), top, true)
	if below != "": bx(r, p((a + b) * .5, y - thick - .01, (z0 + z1) * .5), Vector3(b - a, .02, z1 - z0), below)
	if edge != "":
		for e: Array in [[a, b, z0, z0], [a, b, z1, z1], [a, a, z0, z1], [b, b, z0, z1]]:
			var ex0: float = e[0]
			var ex1: float = e[1]
			var ez0: float = e[2]
			var ez1: float = e[3]
			bx(r, p((ex0 + ex1) * .5, y - thick * .5 - .015, (ez0 + ez1) * .5), Vector3(maxf(ex1 - ex0, .03) + .02, thick - .01, maxf(ez1 - ez0, .03) + .02), edge)

## White balusters and a handrail from a to b (on the floor at a's height), its collider `h` tall.
func balustrade(r: int, a: Vector3, b: Vector3, h := 1.05, id := TRIM, every := .3) -> void:
	var d := b - a
	var n := maxi(1, int(d.length() / every))
	var yaw := atan2(d.x, d.z)
	for i in n + 1:
		var q := a.lerp(b, float(i) / n)
		bx(r, q + Vector3.UP * h * .5, Vector3(.05, h - .08, .05), id)
	# (0.76: down a stair the rails and what stops a body follow its slope: they were level at its middle height, the
	# rail in the air over the foot and under the steps at the top, the balusters at the foot walked through.)
	var along := Basis(Vector3.UP, yaw)
	if absf(d.y) > .01: along = Basis.looking_at(d.normalized(), Vector3.UP)
	bx(r, (a + b) * .5 + Vector3.UP * (h - .03), Vector3(.12, .07, d.length() + .1), id, false, along)
	bx(r, (a + b) * .5 + Vector3.UP * .08, Vector3(.08, .06, d.length()), id, false, along)
	solid(r, (a + b) * .5 + Vector3.UP * (h * .5), Vector3(.12, h, d.length()), along)

## A balustrade along a line with gaps [from, to] (distances along it).
func balustrade_gaps(r: int, a: Vector3, b: Vector3, gaps: Array, h := 1.05, id := TRIM) -> void:
	var len := a.distance_to(b)
	var dir := (b - a) / len
	var t := 0.0
	var cuts: Array = gaps.duplicate()
	cuts.sort_custom(func(u, v): return float(u[0]) < float(v[0]))
	for g: Array in cuts:
		if float(g[0]) > t + .2: balustrade(r, a + dir * t, a + dir * float(g[0]), h, id)
		t = maxf(t, float(g[1]))
	if len > t + .2: balustrade(r, a + dir * t, b, h, id)

## A tiny LED (no light of its own): merged with the rest of its colour.
func led(r: int, at: Vector3, col: Color, size := .035, energy := 4.0) -> void:
	bx(r, at, Vector3(size, size, size), "glow#%s*%.1f" % [col.to_html(false), energy])

## A small real light with a glowing bulb: the only kind of light these rooms have.
func glim(r: int, at: Vector3, col: Color, energy: float, reach: float, mode := 1, bulb := Vector3(.1, .1, .1)) -> void:
	lamp(r, at, col, energy, reach, mode, bulb, "", true, false, 3.0)

## A soft light over a wide area (a gentle falloff, faded out only far off): what lets a big dark room be read at
## all, warm or cold as the room is.
func fill(r: int, at: Vector3, col: Color, energy: float, reach: float, mode := 1) -> void:
	var l := omni(r, at, col, energy, reach)
	l.omni_attenuation = .75
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 20.0
	lamp_light(l, energy, mode)

## A model, its drawn shape made solid with a fitted box when it is something a body would stand against.
func prop(r: int, path: String, at: Vector3, yaw_deg := 0.0, scale := 1.0, solid_box := false) -> Node3D:
	var n: Node3D = place(r, path, at, yaw_deg, scale)
	if n != null and solid_box: InteriorModelKit.fit_box(bodies[r], n, .02)
	return n

## A door leaf (maroon, panelled, a brass knob) in an opening at `at` (the opening's floor centre) along x;
## `hinged`: an AnimatableBody turning on its west edge, else a fixed solid.
func door_leaf(r: int, at: Vector3, w: float, hh: float, col := MAROON, hinged := false, face := 1.0) -> Node3D:
	var n: Node3D
	if hinged:
		var ab := AnimatableBody3D.new()
		ab.sync_to_physics = false
		ab.collision_layer = 2
		n = ab
	else:
		var sb := StaticBody3D.new()
		sb.collision_layer = 2
		n = sb
	n.position = at + Vector3(-w * .5, 0, 0)
	var parts := [[Vector3(w - .02, hh - .02, .06), Vector3(w * .5, hh * .5, 0), col],
		[Vector3(w * .32, hh * .34, .07), Vector3(w * .28, hh * .7, 0), "#4a1418"], [Vector3(w * .32, hh * .34, .07), Vector3(w * .72, hh * .7, 0), "#4a1418"],
		[Vector3(w * .32, hh * .3, .07), Vector3(w * .28, hh * .27, 0), "#4a1418"], [Vector3(w * .32, hh * .3, .07), Vector3(w * .72, hh * .27, 0), "#4a1418"],
		[Vector3(.07, .07, .16), Vector3(w - .12, hh * .46, 0), BRASS]]
	for q: Array in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = q[0]
		mi.mesh = bm
		mi.position = q[1]
		mi.material_override = mat(str(q[2]))
		n.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w - .02, hh - .02, .08)
	cs.shape = bs
	cs.position = Vector3(w * .5, hh * .5, 0)
	n.add_child(cs)
	roots[r].add_child(n)
	return n

## A white door frame round an opening (centre x, floor y, wall z) facing ±z.
func frame_x(r: int, x: float, y: float, z: float, w: float, hh: float, id := TRIM, t := .34) -> void:
	for e in [-1.0, 1.0]: bx(r, p(x + e * (w * .5 + .05), y + hh * .5, z), Vector3(.1, hh, t), id)
	bx(r, p(x, y + hh + .06, z), Vector3(w + .3, .12, t), id)

## A steel shutter that drops into an opening (a seal): drawn up out of sight until `drop`.
func shutter(r: int, x: float, y: float, z: float, w: float, hh: float) -> Node3D:
	var n := StaticBody3D.new()
	n.collision_layer = 2
	n.position = p(x, y + hh + 2.6, z)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w + .3, hh + .1, .14)
	mi.mesh = bm
	mi.position = Vector3(0, (hh + .1) * .5, 0)
	mi.material_override = mat("painted_metal_shutter|#4a4e52")
	n.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w + .3, hh + .1, .2)
	cs.shape = bs
	cs.position = Vector3(0, (hh + .1) * .5, 0)
	cs.disabled = true
	n.add_child(cs)
	n.set_meta("drop_to", p(x, y, z))
	n.set_meta("shape", cs)
	roots[r].add_child(n)
	return n

## A house as the references build them indoors: lap siding, white corner boards and storey bands, windows (a few lit
## from inside), a door, a gable roof of dark green shingles (ridge along x; its slopes are walked on).
func house(r: int, x0: float, x1: float, z0: float, z1: float, y0: float, storeys: int, lit := 2, siding := SIDING, door := true) -> float:
	var sh := 3.2
	var eave := y0 + sh * storeys
	blk(r, x0, x1, z0, z1, y0, eave, siding)
	for c in [[x0, z0], [x1, z0], [x0, z1], [x1, z1]]:
		bx(r, p(float(c[0]), (y0 + eave) * .5, float(c[1])), Vector3(.22, eave - y0, .22), TRIM)
	for s in range(1, storeys + 1):
		bx(r, p((x0 + x1) * .5, y0 + sh * s - .06, z0), Vector3(x1 - x0 + .1, .14, .1), TRIM)
		bx(r, p((x0 + x1) * .5, y0 + sh * s - .06, z1), Vector3(x1 - x0 + .1, .14, .1), TRIM)
	var cx := (x0 + x1) * .5
	var lit_left := lit
	for s in storeys:
		var wy := y0 + s * sh + 1.0
		var n := maxi(1, int((x1 - x0) / 3.0))
		for k in n:
			var wx: float = x0 + (x1 - x0) * (k + .5) / n
			if s == 0 and door and absf(wx - cx) < 1.4: continue
			for wz: float in [z0 - .03, z1 + .03]:
				var lit_one := lit_left > 0 and rng.randf() < .35
				if lit_one: lit_left -= 1
				bx(r, p(wx, wy + .7, wz), Vector3(1.0, 1.4, .05), "glow#e8b060*0.9" if lit_one else "#14161c")
				bx(r, p(wx, wy + 1.44, wz), Vector3(1.2, .1, .1), TRIM)
				bx(r, p(wx, wy - .04, wz), Vector3(1.2, .08, .14), TRIM)
				bx(r, p(wx, wy + .7, wz), Vector3(.05, 1.4, .07), TRIM)
				bx(r, p(wx, wy + .7, wz), Vector3(1.0, .05, .07), TRIM)
	if door:
		bx(r, p(cx, y0 + 1.1, z0 - .03), Vector3(1.0, 2.2, .05), MAROON)
		bx(r, p(cx + .32, y0 + 1.05, z0 - .07), Vector3(.06, .06, .06), BRASS)
		bx(r, p(cx, y0 + 2.28, z0 - .05), Vector3(1.3, .14, .1), TRIM)
		for e in [-1.0, 1.0]: bx(r, p(cx + e * .58, y0 + 1.1, z0 - .05), Vector3(.12, 2.2, .1), TRIM)
		bx(r, p(cx, y0 + .1, z0 - .45), Vector3(1.6, .2, .8), TRIM, true)
	# The roof: two slopes of 30 degrees, gables in stepped siding, a fascia.
	var half := (z1 - z0) * .5 + .35
	var rise := half * tan(deg_to_rad(30.0))
	var ridge := eave + rise
	var slope_len := half / cos(deg_to_rad(30.0))
	for side in [-1.0, 1.0]:
		var basis := Basis(Vector3.RIGHT, deg_to_rad(30.0) * side)
		var mid := p(cx, eave + rise * .5, (z0 + z1) * .5 - side * half * .5) + basis.y * .09
		bx(r, mid, Vector3(x1 - x0 + .6, .18, slope_len), SHINGLE, true, basis)
	bx(r, p(cx, ridge + .1, (z0 + z1) * .5), Vector3(x1 - x0 + .7, .12, .3), "#2e3a30")
	var steps := 5
	for k in steps:
		var f := float(k) / steps
		var hz := (z1 - z0) * .5 * (1.0 - f)
		for gx in [x0 + .02, x1 - .02]:
			bx(r, p(gx, eave + rise * (f + .5 / steps), (z0 + z1) * .5), Vector3(.12, rise / steps, hz * 2.0), siding)
	return ridge

## A square pillar with a skirting and a top band.
func pillar(r: int, x: float, z: float, y0: float, y1: float, w: float, id: String, skirt := TRIM) -> void:
	blk(r, x - w * .5, x + w * .5, z - w * .5, z + w * .5, y0, y1, id)
	bx(r, p(x, y0 + .1, z), Vector3(w + .06, .2, w + .06), skirt)

## Climbing pieces: [x0, x1, z0, z1, top, look] from base y (each to the floor it stands on).
func climb(r: int, y0: float, pieces: Array) -> void:
	for c: Array in pieces:
		var x0 := float(c[0])
		var x1 := float(c[1])
		var z0 := float(c[2])
		var z1 := float(c[3])
		var top := float(c[4])
		var look: String = c[5] if c.size() > 5 else "cabinet"
		var base: float = float(c[6]) if c.size() > 6 else y0
		_dress_block(r, x0, x1, z0, z1, base, top, look)

## What a climbing piece is: a white cabinet, a stack of crates, a wardrobe, a brick plinth, an AC unit, a pastel
## block. Every one solid to its full size.
func _dress_block(r: int, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, look: String) -> void:
	var cx := (x0 + x1) * .5
	var cz := (z0 + z1) * .5
	var w := x1 - x0
	var d := z1 - z0
	match look:
		"crate":
			blk(r, x0, x1, z0, z1, y0, y1, "weathered_planks|#8a6e4a")
			var n := maxi(1, int((y1 - y0) / .6))
			for k in n: bx(r, p(cx, y0 + (y1 - y0) * (k + 1) / n - .02, cz), Vector3(w + .04, .05, d + .04), "#5a4630")
		"brick":
			blk(r, x0, x1, z0, z1, y0, y1, "red_brick|#9a5a48")
			bx(r, p(cx, y1 - .05, cz), Vector3(w + .08, .1, d + .08), "concrete_wall_008|#9a9282")
		"metal":
			blk(r, x0, x1, z0, z1, y0, y1, "#8a8e90")
			for k in 6: bx(r, p(cx, y0 + (y1 - y0) * (k + .5) / 6.0, z0 - .01), Vector3(w - .2, .04, .02), "#4a4e50")
		"wardrobe":
			blk(r, x0, x1, z0, z1, y0, y1, "dark_paneled_wood|#6a4428")
			for e in [-1.0, 1.0]: bx(r, p(cx + e * w * .22, (y0 + y1) * .5, z0 - .02), Vector3(w * .4, (y1 - y0) * .8, .03), "#4a2c18")
			bx(r, p(cx, y1 - .04, cz), Vector3(w + .06, .08, d + .06), "#3a2412")
		"pastel":
			blk(r, x0, x1, z0, z1, y0, y1, ["#f2b8c8", "#a8dcc8", "#f4dc78", "#a8c4f0", "#c8b0e8"][int(absf(cx * 3.1 + y1 * 7.3)) % 5])
			bx(r, p(cx, y1 - .03, cz), Vector3(w + .04, .06, d + .04), "#fafafa")
		"yellow":
			blk(r, x0, x1, z0, z1, y0, y1, "#b8a24a")
			for k in maxi(1, int((y1 - y0) / .5)): bx(r, p(cx, y0 + .25 + k * .5, z0 - .02), Vector3(w - .1, .03, .03), "#6a5a28")
			bx(r, p(cx, y1 - .03, cz), Vector3(w + .02, .06, d + .02), "#8a7a32")
		"desk":
			blk(r, x0, x1, z0, z1, y0, y1, "#c8bc9a")
			bx(r, p(cx, y1 - .03, cz), Vector3(w + .06, .06, d + .06), "#9a8a6a")
		_:
			# A white cabinet of drawers.
			blk(r, x0, x1, z0, z1, y0, y1, "#e2dccc")
			var n := maxi(2, int((y1 - y0) / .35))
			for k in n:
				var dy := y0 + (y1 - y0) * (k + .5) / n
				for face: Array in [[z0 - .015, true], [z1 + .015, true]]:
					bx(r, p(cx, dy, float(face[0])), Vector3(w - .12, (y1 - y0) / n - .06, .02), "#d4cebe")
					bx(r, p(cx, dy, float(face[0]) - .01 * signf(float(face[0]) - cz)), Vector3(.08, .03, .03), BRASS)
			bx(r, p(cx, y1 - .03, cz), Vector3(w + .06, .06, d + .06), "#cfc8b6")

# ---------------------------------------------------------------- floor 1: the houses

func floor1() -> void:
	var r := R_F1
	# The vestibule behind Doctor Louie's door: dark steel, the door shut behind them, LEDs along the floor.
	blk(r, -2.6, 2.6, -12.4, 0.0, -.3, 0.0, "#1c1e20")
	wall_z(r, -2.6, -12.4, 0.0, 0.0, 3.4, "#24282c")
	wall_z(r, 2.6, -12.4, 0.0, 0.0, 3.4, "#24282c")
	blk(r, -2.8, 2.8, -12.4, 0.0, 3.4, 3.7, "#1a1c1e")
	blk(r, -2.6, 2.6, -12.6, -12.2, 0.0, 3.4, "#24282c")
	for e in [-1.0, 1.0]:
		bx(r, p(e * .66, 1.5, -12.15), Vector3(1.3, 3.0, .1), STEEL)
		bx(r, p(e * 1.36, 1.5, -12.12), Vector3(.03, 3.0, .03), "glow#ff2010*2.4")
	for z in range(-11, 0, 1):
		for e in [-1.0, 1.0]: led(r, p(e * 2.5, .06, float(z) + .5), LED_C, .03, 3.0)
	# (0.76: the lights at the stairs' heads up against their ceilings: they hung 8 to 18 cm under them.)
	glim(r, p(0, 3.38, -6.0), Color(.7, .85, 1.0), .5, 6.0, 1, Vector3(.6, .04, .1))
	# The room: carpet, cream siding up to the gallery, damask above it, the drop ceiling.
	blk(r, -30.4, 30.4, -.4, 60.4, -.4, 0.0, CARPET)
	wall_x(r, -.2, -30.4, 30.4, 0.0, 16.6, SIDING, [[0.0, 3.2, 3.0]], .4)
	wall_x(r, -.2, -30.4, 30.4, 16.6, F1_TOP, DAMASK, [], .4)
	wall_x(r, 60.2, -30.4, 30.4, 0.0, GAL_Y, SIDING, [], .4)
	wall_x(r, 60.2, -30.4, 30.4, GAL_Y, F1_TOP, DAMASK, [[0.0, 1.8, 2.6]], .4)
	for x in [-30.2, 30.2]:
		wall_z(r, x, -.4, 60.4, 0.0, 16.6, SIDING, [], .4)
		wall_z(r, x, -.4, 60.4, 16.6, F1_TOP, DAMASK, [], .4)
	for z in [.02, 59.98]: bx(r, p(0, 16.7, z), Vector3(60.4, .2, .1), TRIM)
	for x in [-29.98, 29.98]: bx(r, p(x, 16.7, 30), Vector3(.1, .2, 60.4), TRIM)
	blk(r, -30.4, 30.4, -.4, 60.4, F1_TOP, F1_TOP + .4, CEIL)
	# Skylights in the ceiling: dead but for two that glow faintly; the grid's tees.
	for c: Vector2 in [Vector2(-14, 10), Vector2(14, 10), Vector2(-14, 30), Vector2(14, 30), Vector2(0, 14), Vector2(-6, 44), Vector2(16, 46)]:
		var lit_sky: bool = c == Vector2(14, 30) or c == Vector2(-6, 44)
		bx(r, p(c.x, F1_TOP - .02, c.y), Vector3(2.4, .04, 1.2), "glow#e8e0c4*0.6" if lit_sky else "#7a7464")
	fill(r, p(14, 21.5, 30), Color(1.0, .84, .62), 1.0, 26.0, 1)
	fill(r, p(-6, 21.5, 44), Color(1.0, .84, .62), 1.0, 26.0, 1)
	fill(r, p(-14, 18.0, 14), Color(1.0, .8, .58), .7, 22.0, 2)
	fill(r, p(16, 4.0, 9.0), Color(1.0, .75, .45), .5, 8.0, 1)
	fill(r, p(-21, 4.0, 4.0), Color(1.0, .75, .45), .5, 8.0, 1)
	# The vestibule's opening.
	frame_x(r, 0.0, 0.0, 0.0, 3.2, 3.0)
	# Houses on the carpet (refs: the indoor neighbourhood).
	house(r, -27.0, -17.0, 5.0, 13.0, 0.0, 2, 2)
	house(r, 14.0, 24.0, 4.0, 12.0, 0.0, 2, 1)
	house(r, -26.0, -16.0, 21.0, 30.0, 0.0, 2, 1, SIDING2)
	house(r, 13.0, 23.0, 19.0, 27.0, 0.0, 2, 2)
	# H4's outside stair to its upper porch (a dead end with a supply box on it).
	stair(r, p(11.9, 0.0, 19.4), p(11.9, 3.2, 25.4), 1.3, 12, "worn_planks|#8a7a68", "#5a4a3a")
	blk(r, 11.2, 13.0, 25.4, 28.6, 0.0, 3.2, SIDING2, "worn_planks|#7a6a58")
	balustrade(r, p(11.2, 3.2, 28.6), p(13.0, 3.2, 28.6))
	balustrade(r, p(11.2, 3.2, 25.6), p(11.2, 3.2, 28.6))
	balustrade(r, p(11.25, 0.0, 19.4), p(11.25, 3.2, 25.4), 1.0)
	# Side houses round the stack, three storeys (gable ends to the room).
	house(r, -28.0, -15.0, 41.0, 53.0, 0.0, 3, 2, SIDING2)
	house(r, 15.0, 28.0, 41.0, 53.0, 0.0, 3, 2)
	# The pillars (the tall banded one in the middle, refs) and four more.
	pillar(r, 0.0, 24.0, 0.0, F1_TOP, 2.4, SIDING)
	for k in 8: bx(r, p(0, 2.6 + k * 2.7, 24.0), Vector3(2.7, .26, 2.7), TRIM)
	for q: Vector2 in [Vector2(-8, 16), Vector2(8, 16), Vector2(-8, 32), Vector2(8, 32)]:
		pillar(r, q.x, q.y, 0.0, F1_TOP, 1.2, SIDING)
		bx(r, p(q.x, F1_TOP - .3, q.y), Vector3(1.4, .3, 1.4), TRIM)
	# The white picket fence wall to wall: nothing for it but over.
	var segs := [[-29.9, -8.7], [-7.3, 7.3], [8.7, 29.9]]
	for sg: Array in segs:
		var a: float = sg[0]
		var b: float = sg[1]
		var n := int((b - a) / .22)
		for k in n + 1: bx(r, p(a + (b - a) * k / n, .46, 34.0), Vector3(.08, .92, .03), "#f0ece0")
		for yy in [.25, .7]: bx(r, p((a + b) * .5, yy, 34.03), Vector3(b - a, .08, .03), "#e8e4d8")
		solid(r, p((a + b) * .5, .48, 34.0), Vector3(b - a, .96, .12))
	# Hedges, low walls, plants (refs), lamp posts with little bulbs.
	for hg: Array in [[-14.0, -9.5, 18.6, 19.6], [9.5, 14.0, 14.0, 15.0], [-6.0, -2.0, 6.0, 7.0], [3.0, 7.0, 28.0, 29.0], [-14.0, -10.0, 37.0, 38.0]]:
		blk(r, float(hg[0]), float(hg[1]), float(hg[2]), float(hg[3]), 0.0, .95, "#26341f")
		bx(r, p((float(hg[0]) + float(hg[1])) * .5, .97, (float(hg[2]) + float(hg[3])) * .5), Vector3(float(hg[1]) - float(hg[0]) + .1, .08, 1.1), "#1e2a19")
	for q: Vector3 in [Vector3(-10, 0, 14), Vector3(10, 0, 18), Vector3(-6, 0, 30), Vector3(6, 0, 36.4), Vector3(-20, 0, 36), Vector3(24, 0, 33), Vector3(-3, 0, 2.6), Vector3(4, 0, 2.6)]:
		prop(r, ["decor/potted_plant_01", "decor/potted_plant_02", "decor/potted_plant_04"][int(absf(q.x + q.z)) % 3], pv(q), rng.randf() * 360.0, 1.4)
	for q: Vector3 in [Vector3(-11, 0, 26), Vector3(10.5, 0, 9.5), Vector3(-7.5, 0, 36.6)]:
		pipe(r, pv(q), pv(q) + Vector3.UP * 1.3, .04, "#1e2022", 6)
		solid_cyl(r, pv(q) + Vector3.UP * .65, .06, 1.3)
		glim(r, pv(q) + Vector3.UP * 1.36, WARM, .45, 4.6, 1, Vector3(.12, .12, .12))
	# The stack: houses built up the north wall in tiers (refs: the shaft of houses), climbed to the gallery.
	# Porch (steps up to it), the bay window, a dresser left against the house, the first deck.
	blk(r, -6.0, 6.0, 38.0, 42.0, 0.0, 1.0, "worn_planks|#7e6e5c")
	stair(r, p(-3.6, 0.0, 36.3), p(-3.6, 1.0, 38.0), 2.6, 3, "worn_planks|#7e6e5c", "#4a3e30")
	for x in [-5.8, 5.8]:
		pipe(r, p(x, 1.0, 38.15), p(x, 4.4, 38.15), .08, TRIM, 8)
		solid_cyl(r, p(x, 2.7, 38.15), .09, 3.4)
	bx(r, p(0, 4.5, 38.2), Vector3(12.0, .14, .14), TRIM)
	_house_block(r, -12.0, 12.0, 42.0, 54.0, 0.0, 4.4, SIDING, 3)
	blk(r, -1.6, 1.6, 41.0, 42.05, 1.0, 2.2, SIDING2)
	for x in [-1.1, 0.0, 1.1]: bx(r, p(x, 1.6, 40.98), Vector3(.9, .9, .04), "#12141a")
	bx(r, p(0, 2.22, 41.5), Vector3(3.4, .08, 1.2), SHINGLE)
	_dress_block(r, 1.6, 3.4, 41.0, 42.05, 1.0, 3.3, "cabinet")
	balustrade_gaps(r, p(-12.0, 4.4, 42.1), p(12.0, 4.4, 42.1), [[13.4, 15.6]])
	balustrade(r, p(-11.9, 4.4, 42.1), p(-11.9, 4.4, 54.0))
	balustrade(r, p(11.9, 4.4, 42.1), p(11.9, 4.4, 54.0))
	bx(r, p(0, 4.41, 48), Vector3(24, .02, 12), "worn_planks|#6e5e4e")
	# On the first deck: a dining table set for six and a lamp, as if indoors.
	blk(r, -9.0, -6.0, 43.2, 44.6, 4.4, 5.15, "dark_paneled_wood|#5a3a22")
	for k in 3: bx(r, p(-8.5 + k * 1.0, 5.17, 43.9), Vector3(.28, .02, .28), "#e8e4dc")
	# Crates, an AC unit, a wardrobe up to the second deck.
	_house_block(r, -9.0, 9.0, 47.0, 54.0, 4.4, 8.8, SIDING2, 2)
	climb(r, 4.4, [[-6.0, -4.2, 45.8, 47.05, 5.5, "crate"], [-7.8, -6.0, 45.8, 47.05, 6.6, "metal"], [-9.6, -7.8, 45.8, 47.05, 7.7, "wardrobe"]])
	balustrade_gaps(r, p(-9.0, 8.8, 47.1), p(9.0, 8.8, 47.1), [[-.2, 1.6]])
	balustrade(r, p(-8.9, 8.8, 47.1), p(-8.9, 8.8, 54.0))
	balustrade(r, p(8.9, 8.8, 47.1), p(8.9, 8.8, 54.0))
	# (0.76: 2 cm short of the north face: their ends and the block's were one plane in two colours.)
	bx(r, p(0, 8.81, 50.49), Vector3(18, .02, 6.98), "worn_planks|#6e5e4e")
	# On the second deck: a sofa facing nothing and a standard lamp that still works.
	blk(r, -6.0, -3.6, 51.6, 52.6, 8.8, 9.25, "fabric_pattern_07|#7a5a4a")
	blk(r, -6.0, -3.6, 52.4, 52.8, 9.25, 9.9, "fabric_pattern_07|#7a5a4a")
	pipe(r, p(-2.6, 8.8, 52.4), p(-2.6, 10.3, 52.4), .02, "#1a1a1a", 6)
	solid_cyl(r, p(-2.6, 9.55, 52.4), .12, 1.5)
	glim(r, p(-2.6, 10.4, 52.4), WARM, .55, 5.0, 1, Vector3(.3, .25, .3))
	# Three more steps (a cabinet, a stack of crates, a brick chimney) to the top deck, and four to the gallery.
	_house_block(r, -5.0, 6.6, 50.5, 54.0, 8.8, 13.2, SIDING, 2)
	climb(r, 8.8, [[5.0, 6.6, 49.3, 50.55, 9.95, "cabinet"], [6.6, 8.2, 49.3, 50.55, 11.1, "crate"], [6.6, 8.2, 50.55, 51.8, 12.25, "brick"]])
	balustrade_gaps(r, p(-5.0, 13.2, 50.6), p(6.6, 13.2, 50.6), [])
	balustrade(r, p(-4.9, 13.2, 50.6), p(-4.9, 13.2, 54.0))
	bx(r, p(.8, 13.21, 52.25), Vector3(11.6, .02, 3.5), "worn_planks|#6e5e4e")
	# On the top deck: a made bed under the ceiling.
	blk(r, -4.4, -2.4, 51.2, 53.6, 13.2, 13.7, "#d8d0c0")
	bx(r, p(-3.4, 13.75, 53.3), Vector3(1.6, .14, .5), "#ece8e0")
	# (0.76: the last step's cap ends at the gallery: it lay 9 cm over the carpet in the same plane and flickered.)
	climb(r, 13.2, [[4.6, 6.4, 52.2, 53.6, 14.35, "wardrobe"], [2.8, 4.6, 52.2, 53.6, 15.5, "cabinet"], [1.0, 2.8, 52.2, 53.6, 16.5, "crate"], [-.8, 1.0, 52.2, 53.95, 17.0, "brick"]])
	# The gallery: carpet, the white rail (open where the last step meets it), the damask wall, sconces, the door.
	blk(r, -30.0, 30.0, 54.0, 60.0, GAL_Y - .5, GAL_Y, CARPET)
	bx(r, p(0, GAL_Y - .52, 57), Vector3(60, .03, 6), CEIL)
	bx(r, p(0, GAL_Y - .25, 53.98), Vector3(60, .56, .1), TRIM)
	balustrade_gaps(r, p(-30.0, GAL_Y, 54.15), p(30.0, GAL_Y, 54.15), [[29.0, 31.2]])
	for x in [-27.0, 27.0]: pillar(r, x, 54.6, 0.0, GAL_Y - .5, .9, TRIM)
	var i := 0
	for x in [-24.0, -16.0, -8.0, 8.0, 16.0, 24.0]:
		bx(r, p(x, 19.0, 59.94), Vector3(.12, .4, .08), BRASS)
		for e in [-1.0, 1.0]: bx(r, p(x + e * .14, 19.26, 59.86), Vector3(.08, .14, .08), "glow#ffcc80*2.2" if i % 3 != 2 else "#5a5040")
		if i % 3 != 2: lamp_light(omni(r, p(x, 19.2, 59.4), WARM, .7, 6.5), .7, [1, 2][i % 2])
		i += 1
	frame_x(r, 0.0, GAL_Y, 59.98, 1.8, 2.6)
	led(r, p(0, GAL_Y + 2.85, 59.97), LED_G, .05, 3.0)
	# The chandelier over the stack (refs), one of its bulbs still lit.
	var ch := prop(r, "nichols/nh_chandelier_01", p(0, 19.6, 47.0), 0.0, 1.5)
	if ch == null: cyl(r, p(0, 20.4, 47.0), .8, .8, "#c8b070")
	pipe(r, p(0, 20.72, 47.0), p(0, F1_TOP, 47.0), .02, BRASS, 5)
	fill(r, p(0, 20.2, 47.0), WARM, 2.0, 18.0, 2)
	# Little lights here and there: LEDs on the deck rails, one glowing window high up, a nightlight under the stack.
	for q: Vector3 in [Vector3(-11.9, 5.5, 44), Vector3(11.9, 5.5, 50), Vector3(-8.9, 9.9, 49), Vector3(8.9, 9.9, 52), Vector3(-4.9, 14.3, 52)]: led(r, pv(q), LED_R, .03, 3.5)
	for q: Vector3 in [Vector3(-28.4, .3, 59.98), Vector3(28.4, .3, 59.98), Vector3(-1, .25, 59.98), Vector3(-29.98, 8.0, 20), Vector3(29.98, 8.0, 40)]: led(r, pv(q), LED_C if q.y < 1 else LED_R, .03, 3.0)
	# (0.76: the nightlight on the north wall under the gallery, the little garden light in the hedge's face: both
	# hung in the air in the open room.)
	glim(r, p(-20, 2.4, 59.95), Color(.6, .7, 1.0), .35, 5.0, 1, Vector3(.06, .06, .06))
	glim(r, p(-13.0, .4, 19.62), Color(.6, .75, 1.0), .3, 4.0, 1, Vector3(.05, .05, .05))
	# The first stair's seal waits over the gallery's door (it comes down behind the squad from the next floor).

## A block of a house in the stack (one or two storeys of windows on its south face).
func _house_block(r: int, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, siding: String, windows: int) -> void:
	blk(r, x0, x1, z0, z1, y0, y1, siding)
	for c in [[x0, z0], [x1, z0]]: bx(r, p(float(c[0]), (y0 + y1) * .5, float(c[1])), Vector3(.22, y1 - y0, .22), TRIM)
	bx(r, p((x0 + x1) * .5, y1 - .08, z0 - .04), Vector3(x1 - x0 + .2, .16, .12), TRIM)
	for k in windows:
		var wx: float = x0 + (x1 - x0) * (k + .5) / windows
		var lit := rng.randf() < .3
		bx(r, p(wx, y0 + 2.1, z0 - .03), Vector3(1.0, 1.3, .05), "glow#e8b060*0.8" if lit else "#14161c")
		bx(r, p(wx, y0 + 2.79, z0 - .05), Vector3(1.2, .1, .1), TRIM)
		bx(r, p(wx, y0 + 1.42, z0 - .07), Vector3(1.2, .08, .14), TRIM)

# ---------------------------------------------------------------- the first stair: up from the gallery

func stair1() -> void:
	var r := R_S1
	blk(r, -1.4, 1.4, 60.4, 62.0, GAL_Y - .3, GAL_Y, CARPET)
	stair(r, p(0, GAL_Y, 62.0), p(0, B2, 86.0), 2.6, 42, CARPET, "#3a0e10")
	blk(r, -1.4, 1.4, 86.0, 90.2, B2 - .3, B2, CARPET)
	for x in [-1.45, 1.45]:
		span(r, p(x - .15, GAL_Y, 60.4), p(x + .15, GAL_Y + 3.2, 62.0), "r:damask|#5a4a34", true)
		span(r, p(x - .15, B2, 86.0), p(x + .15, B2 + 3.2, 90.2), "r:damask|#5a4a34", true)
		_slope(r, p(x, GAL_Y, 62.0), p(x, B2, 86.0), Vector3(.3, 3.4, 0), "r:damask|#5a4a34")
	blk(r, -1.6, 1.6, 60.4, 62.0, GAL_Y + 3.2, GAL_Y + 3.5, "#2a2422")
	blk(r, -1.6, 1.6, 86.0, 90.2, B2 + 3.2, B2 + 3.5, "#2a2422")
	_slope(r, p(0, GAL_Y + 3.35, 62.0), p(0, B2 + 3.35, 86.0), Vector3(3.2, .3, 0), "#2a2422")
	for k in 6:
		var z := 64.0 + k * 4.0
		var y := GAL_Y + (z - 62.0) * (B2 - GAL_Y) / 24.0
		led(r, p(-1.28, y + .35, z), LED_R if k % 2 == 0 else WARM, .03, 3.0)
	glim(r, p(1.25, GAL_Y + (74.0 - 62.0) * (B2 - GAL_Y) / 24.0 + 2.2, 74.0), WARM, .35, 4.5, 2, Vector3(.08, .12, .08))
	glim(r, p(0, B2 + 3.18, 88.0), PALE, .4, 5.0, 1, Vector3(.5, .04, .12))

## A sloped slab from a to b (centre line), `size` (x thickness, y thickness, _) across.
func _slope(r: int, a: Vector3, b: Vector3, size: Vector3, id: String) -> void:
	var d := b - a
	var basis := Basis.looking_at(d.normalized(), Vector3.UP)
	bx(r, (a + b) * .5 + Vector3.UP * size.y * .5 * (1.0 if size.y > 1.0 else 0.0), Vector3(size.x, size.y, d.length() + .2), id, true, basis)

# ---------------------------------------------------------------- floor 2: the yellow rooms

## The holes in each open floor (index 1..3; floor 4 is the north walkway only).
func f2_holes(k: int) -> Array:
	match k:
		1: return [[-8.0, 8.0, 104.0, 140.0], [28.0, 31.6, 133.6, 143.2], [-32.0, -22.0, 116.0, 128.0]]
		2: return [[-12.0, 12.0, 100.0, 144.0], [-31.6, -28.0, 139.6, 149.2], [22.0, 32.0, 112.0, 124.0]]
		3: return [[-15.0, 15.0, 97.0, 147.0], [28.0, 31.6, 99.6, 109.2], [-32.0, -24.0, 100.0, 110.0]]
	return []

func floor2() -> void:
	var r := R_F2
	# The ground floor, the walls of yellow chevrons, the ceiling over the top.
	blk(r, -32.4, 32.4, F2_Z0 - .4, F2_Z1 + .4, B2 - .4, B2, CARPET_Y)
	wall_x(r, F2_Z0 - .2, -32.4, 32.4, B2, F2_TOP, CHEV, [[0.0, 1.8, 2.6]], .4)
	wall_x(r, F2_Z1 + .2, -32.4, 32.4, B2, F2_TOP, CHEV, [[0.0, 3.0, L[4] - B2 + 3.0]], .4)
	for x in [-32.2, 32.2]: wall_z(r, x, F2_Z0 - .4, F2_Z1 + .4, B2, F2_TOP, CHEV, [], .4)
	blk(r, -32.4, 32.4, F2_Z0 - .4, F2_Z1 + .4, F2_TOP, F2_TOP + .4, CEIL_Y)
	# (The hallway's opening in the north wall goes from the walkway up: the part below it is filled in.)
	span(r, p(-1.5, B2, F2_Z1), p(1.5, L[4], F2_Z1 + .4), CHEV, true)
	frame_x(r, 0.0, B2, F2_Z0 - .02, 1.8, 2.6, "#8a7a32")
	# The open floors.
	for k in [1, 2, 3]:
		slab(r, -32.0, 32.0, F2_Z0, F2_Z1, L[k], CARPET_Y, f2_holes(k), CEIL_Y, .45, "#9a8a3a")
	slab(r, -32.0, 32.0, 146.0, F2_Z1, L[4], CARPET_Y, [], CEIL_Y, .45, "#9a8a3a")
	# Pillars through every floor.
	for x in [-26.0, -16.0, 16.0, 26.0]:
		for z in [96.0, 108.0, 120.0, 132.0, 144.0]:
			pillar(r, x, z, B2, F2_TOP, 1.4, CHEV, "#8a7a32")
	# The stairs (the long way up, and the only one the infected have): east, west, east, west.
	_f2_stair(r, 29.8, 134.0, 143.0, L[0], L[1])
	_f2_stair(r, -29.8, 140.0, 149.0, L[1], L[2])
	_f2_stair(r, 29.8, 100.0, 109.0, L[2], L[3])
	_f2_stair(r, -29.8, 137.0, 146.0, L[3], L[4])
	# Rails round the holes (open where the climbs and the stairs come up).
	_f2_rails(r)
	# The climbs (furniture stacked against the edges: the quick way up, and nothing that follows can take it).
	climb(r, L[0], [[-2.0, 0.0, 107.6, 108.8, L[0] + 1.0, "desk"], [-2.0, 0.0, 106.4, 107.6, L[0] + 2.0, "yellow"], [-2.0, 0.0, 105.2, 106.4, L[0] + 3.0, "cabinet"], [-2.0, 0.0, 104.0, 105.2, L[0] + 4.0, "yellow"]])
	climb(r, L[0], [[4.0, 6.0, 135.2, 136.4, L[0] + 1.0, "crate"], [4.0, 6.0, 136.4, 137.6, L[0] + 2.0, "yellow"], [4.0, 6.0, 137.6, 138.8, L[0] + 3.0, "desk"], [4.0, 6.0, 138.8, 140.0, L[0] + 4.0, "cabinet"]])
	climb(r, L[1], [[10.2, 12.0, 118.0, 119.2, L[1] + 1.0, "desk"], [10.2, 12.0, 119.2, 120.4, L[1] + 2.0, "yellow"], [10.2, 12.0, 120.4, 121.6, L[1] + 3.0, "cabinet"], [10.2, 12.0, 121.6, 122.8, L[1] + 4.0, "yellow"]])
	climb(r, L[1], [[-12.0, -10.2, 112.0, 113.2, L[1] + 1.0, "crate"], [-12.0, -10.2, 113.2, 114.4, L[1] + 2.0, "yellow"], [-12.0, -10.2, 114.4, 115.6, L[1] + 3.0, "desk"], [-12.0, -10.2, 115.6, 116.8, L[1] + 4.0, "cabinet"]])
	climb(r, L[2], [[13.2, 15.0, 124.0, 125.2, L[2] + 1.0, "desk"], [13.2, 15.0, 125.2, 126.4, L[2] + 2.0, "yellow"], [13.2, 15.0, 126.4, 127.6, L[2] + 3.0, "cabinet"], [13.2, 15.0, 127.6, 128.8, L[2] + 4.0, "yellow"]])
	climb(r, L[2], [[-4.0, -2.8, 145.2, 147.0, L[2] + 1.0, "crate"], [-2.8, -1.6, 145.2, 147.0, L[2] + 2.0, "yellow"], [-1.6, -.4, 145.2, 147.0, L[2] + 3.0, "desk"], [-.4, .8, 145.2, 147.0, L[2] + 4.0, "cabinet"]])
	climb(r, L[3], [[18.0, 20.0, 141.2, 142.4, L[3] + 1.0, "desk"], [18.0, 20.0, 142.4, 143.6, L[3] + 2.0, "yellow"], [18.0, 20.0, 143.6, 144.8, L[3] + 3.0, "cabinet"], [18.0, 20.0, 144.8, 146.0, L[3] + 4.0, "yellow"]])
	climb(r, L[3], [[-20.0, -18.0, 141.2, 142.4, L[3] + 1.0, "crate"], [-20.0, -18.0, 142.4, 143.6, L[3] + 2.0, "yellow"], [-20.0, -18.0, 143.6, 144.8, L[3] + 3.0, "desk"], [-20.0, -18.0, 144.8, 146.0, L[3] + 4.0, "cabinet"]])
	# Partitions on each floor (floor to the ceiling over it): rooms and corridors to run round.
	var parts := {0: [[-20.0, -20.0, 94.0, 102.0], [-24.0, -14.0, 112.0, 112.0], [14.0, 22.0, 100.0, 100.0], [20.0, 20.0, 114.0, 126.0], [-20.0, -10.0, 132.0, 132.0], [12.0, 12.0, 144.0, 152.0], [-12.0, -12.0, 92.0, 98.0]],
		1: [[-26.0, -26.0, 96.0, 104.0], [14.0, 24.0, 108.0, 108.0], [-20.0, -12.0, 146.0, 146.0], [20.0, 20.0, 126.0, 132.0], [-30.0, -22.0, 136.0, 136.0], [12.0, 18.0, 96.0, 96.0]],
		2: [[16.0, 26.0, 98.0, 98.0], [-24.0, -24.0, 112.0, 122.0], [-20.0, -14.0, 96.0, 96.0], [20.0, 20.0, 132.0, 140.0], [14.0, 20.0, 150.0, 150.0]],
		3: [[-30.0, -24.0, 118.0, 118.0], [-30.0, -24.0, 124.0, 124.0], [-24.0, -24.0, 114.0, 118.0], [20.0, 20.0, 112.0, 124.0], [16.0, 24.0, 134.0, 134.0]]}
	for k: int in parts:
		var y0: float = L[k]
		var y1: float = L[k + 1] - .45
		for w: Array in parts[k]:
			var x0: float = w[0]
			var x1: float = w[1]
			var z0: float = w[2]
			var z1: float = w[3]
			if x0 == x1: span(r, p(x0 - .15, y0, z0), p(x0 + .15, y1, z1), CHEV, true)
			else: span(r, p(x0, y0, z0 - .15), p(x1, y1, z0 + .15), CHEV, true)
	# The key's cubicle on the third open floor (west): partitions, a desk, a chair, the key on the desk.
	blk(r, -28.6, -26.2, 120.4, 121.6, L[3], L[3] + .76, "#c8bc9a")
	bx(r, p(-27.4, L[3] + .77, 121.0), Vector3(2.5, .03, 1.3), "#9a8a6a")
	blk(r, -27.8, -27.2, 122.0, 122.6, L[3], L[3] + .45, "#3a3a3a")
	led(r, p(-26.4, L[3] + .8, 120.6), LED_G, .02, 3.0)
	# The fluorescent panels under every floor: a grid, most of them dead, a few faint, a few still lit.
	var lit_at := [Vector3(-20, L[1], 96), Vector3(20, L[1], 120), Vector3(-6, L[1], 150), Vector3(26, L[2], 106), Vector3(-22, L[2], 104), Vector3(4, L[2], 148),
		Vector3(-26, L[3], 126), Vector3(22, L[3], 140), Vector3(-20, L[4], 150), Vector3(18, L[4], 150), Vector3(0, F2_TOP, 120), Vector3(-28, L[3], 114), Vector3(26, L[1], 98),
		Vector3(8, L[1], 96), Vector3(-14, L[2], 150), Vector3(24, L[3], 96), Vector3(-10, L[4], 150), Vector3(0, F2_TOP, 100), Vector3(0, F2_TOP, 140)]
	for k in [1, 2, 3, 4]:
		var yy: float = (L[k] if k < 4 else L[4]) - .47
		for x in range(-28, 29, 6):
			for z in range(94, 153, 6):
				var hole := false
				if k < 4:
					for h: Array in f2_holes(k):
						if float(x) > float(h[0]) - .6 and float(x) < float(h[1]) + .6 and float(z) > float(h[2]) - .4 and float(z) < float(h[3]) + .4: hole = true
				elif float(z) < 146.4: hole = true
				if hole: continue
				var faint: bool = (x * 7 + z * 3 + k) % 5 == 0
				bx(r, p(float(x), yy, float(z)), Vector3(1.2, .03, .6), "glow#e8e0a8*0.35" if faint else "#77714e")
	for at: Vector3 in lit_at:
		var yy: float = at.y - .5 if at.y < F2_TOP else F2_TOP - .05
		var d := lamp(r, p(at.x, yy, at.z), Color(1.0, .95, .72), 1.5, 14.0 if at.y < F2_TOP else 26.0, [2, 1, 3, 1][int(absf(at.x + at.z)) % 4], Vector3(1.2, .04, .6), "", true, false, 1.8)
		(d.l as OmniLight3D).omni_attenuation = .8
	# Little lights: green LEDs over the hallway's opening, red ones along the stairs, a buzzing exit light.
	led(r, p(0, L[4] + 3.2, F2_Z1 - .05), LED_G, .05, 3.0)
	for q: Vector3 in [Vector3(29.8, L[0] + .02, 133.6), Vector3(-29.8, L[1] + .02, 139.6), Vector3(29.8, L[2] + .02, 99.6), Vector3(-29.8, L[3] + .02, 136.6)]:
		for e in [-1.6, 1.6]: led(r, pv(q) + Vector3(e, 0, 0), LED_R, .04, 4.0)
	hum(r, p(20, L[1] - .6, 120), "res://assets/audio/nichols/bulb_hum.ogg", -22.0, 3.0)
	hum(r, p(-22, L[2] - .6, 104), "res://assets/audio/nichols/bulb_hum.ogg", -22.0, 3.0)

## One of the yellow rooms' stairs at x (3.6 wide) from z0 (floor y0) up to z1 (y1), rails both sides.
func _f2_stair(r: int, x: float, z0: float, z1: float, y0: float, y1: float) -> void:
	stair(r, p(x, y0, z0), p(x, y1, z1), 3.2, 15, CARPET_Y, "#5a4a1a")
	for e in [-1.7, 1.7]: _slope_rail(r, p(x + e, y0, z0), p(x + e, y1, z1), 1.0, "#6a5a28")

func _slope_rail(r: int, a: Vector3, b: Vector3, hh: float, id: String) -> void:
	var d := b - a
	var n := maxi(2, ceili(Vector2(d.x, d.z).length() / 1.4))
	for k in n + 1:
		var q := a.lerp(b, float(k) / n)
		pipe(r, q, q + Vector3.UP * hh, .025, id, 6)
	pipe(r, a + Vector3.UP * hh, b + Vector3.UP * hh, .03, id, 6)
	solid(r, (a + b) * .5 + Vector3.UP * (hh * .5 + .1), Vector3(.12, hh + .2, d.length()), Basis.looking_at(d.normalized(), Vector3.UP))

## The yellow rooms' rails: round each open floor's holes (the stairs' own rails do for theirs), open where a climb
## comes up over the edge.
func _f2_rails(r: int) -> void:
	# Floor 1's middle hole: open on the south edge at x -2..0 and the north at x 4..6.
	balustrade_gaps(r, p(-8.0, L[1], 104.05), p(8.0, L[1], 104.05), [[5.8, 8.2]])
	balustrade_gaps(r, p(-8.0, L[1], 139.95), p(8.0, L[1], 139.95), [[11.8, 14.2]])
	balustrade(r, p(-7.95, L[1], 104.0), p(-7.95, L[1], 140.0))
	balustrade(r, p(7.95, L[1], 104.0), p(7.95, L[1], 140.0))
	balustrade(r, p(-22.0, L[1], 116.05), p(-32.0, L[1], 116.05))
	balustrade(r, p(-22.0, L[1], 127.95), p(-32.0, L[1], 127.95))
	balustrade(r, p(-22.05, L[1], 116.0), p(-22.05, L[1], 128.0))
	# Floor 2's middle hole: open on the east edge at z 118..123 and the west at z 112..117.
	balustrade(r, p(-12.0, L[2], 100.05), p(12.0, L[2], 100.05))
	balustrade(r, p(-12.0, L[2], 143.95), p(12.0, L[2], 143.95))
	balustrade_gaps(r, p(11.95, L[2], 100.0), p(11.95, L[2], 144.0), [[17.6, 23.0]])
	balustrade_gaps(r, p(-11.95, L[2], 100.0), p(-11.95, L[2], 144.0), [[11.6, 17.2]])
	balustrade(r, p(22.0, L[2], 112.05), p(32.0, L[2], 112.05))
	balustrade(r, p(22.0, L[2], 123.95), p(32.0, L[2], 123.95))
	balustrade(r, p(22.05, L[2], 112.0), p(22.05, L[2], 124.0))
	# Floor 3's middle hole: open on the east at z 124..129 and the north at x -4..1.
	balustrade(r, p(-15.0, L[3], 97.05), p(15.0, L[3], 97.05))
	balustrade_gaps(r, p(-15.0, L[3], 146.95), p(15.0, L[3], 146.95), [[10.8, 16.0]])
	balustrade_gaps(r, p(14.95, L[3], 97.0), p(14.95, L[3], 147.0), [[26.8, 32.0]])
	balustrade(r, p(-14.95, L[3], 97.0), p(-14.95, L[3], 147.0))
	balustrade(r, p(-24.0, L[3], 100.05), p(-32.0, L[3], 100.05))
	balustrade(r, p(-24.0, L[3], 109.95), p(-32.0, L[3], 109.95))
	balustrade(r, p(-24.05, L[3], 100.0), p(-24.05, L[3], 110.0))
	# Round the stairs' openings in the floor above each (open only where the stair comes up).
	for h: Array in [[28.0, 31.6, 133.6, 143.2, L[1]], [-31.6, -28.0, 139.6, 149.2, L[2]], [28.0, 31.6, 99.6, 109.2, L[3]]]:
		var hx0: float = h[0]
		var hx1: float = h[1]
		var hz0: float = h[2]
		var hy: float = h[4]
		var inner: float = hx0 if hx0 > 0.0 else hx1
		balustrade(r, p(inner + (-.05 if hx0 > 0.0 else .05), hy, hz0), p(inner + (-.05 if hx0 > 0.0 else .05), hy, float(h[3])))
		balustrade(r, p(hx0, hy, hz0 - .05), p(hx1, hy, hz0 - .05))
	# The walkway on top: open where the climbs and the west stair come up.
	balustrade_gaps(r, p(-32.0, L[4], 146.05), p(32.0, L[4], 146.05), [[.4, 4.2], [11.8, 14.2], [49.8, 52.2]])

# ---------------------------------------------------------------- the hallway of doors

func hallway() -> void:
	var r := R_F2
	var y := L[4]
	var top := y + 3.2
	blk(r, -40.4, 40.4, HALL_Z0 - .1, HALL_Z1 + .4, y - .4, y, CARPET)
	var wall := "white_plaster_02|#cdbf98"
	# South wall (the yellow rooms' north wall is behind it), the doors' wall, the ends, the ceiling.
	wall_x(r, HALL_Z0, -40.4, 40.4, y, top, wall, [[0.0, 3.0, 3.0]], .2)
	door_x.clear()
	var gaps: Array = []
	for k in DOORS:
		var x := -37.5 + 5.0 * k
		door_x.append(x)
		gaps.append([x, 1.1, 2.3])
	wall_x(r, HALL_Z1 + .1, -40.4, 40.4, y, top, wall, gaps, .2)
	for x in [-40.3, 40.3]: wall_z(r, x, HALL_Z0, HALL_Z1 + .2, y, top, wall, [], .2)
	blk(r, -40.4, 40.4, HALL_Z0 - .1, HALL_Z1 + .4, top, top + .3, "white_plaster_02|#e8e0cc")
	# Wainscot, chair rail, skirting on both long walls. (0.74: broken at the openings: they ran across all sixteen
	# doorways and the way in, drawn across the door everyone walks through.)
	var door_gaps: Array = []
	for x: float in door_x: door_gaps.append([x - .62, x + .62])
	for face: Array in [[HALL_Z0 + .11, [[-1.55, 1.55]]], [HALL_Z1 - .01, door_gaps]]:
		var z: float = face[0]
		var x := -40.3
		for c: Array in (face[1] as Array) + [[40.3, 40.3]]:
			var a: float = c[0]
			if a - x > .05:
				bx(r, p((x + a) * .5, y + .5, z), Vector3(a - x, 1.0, .02), "#e2d8c0")
				bx(r, p((x + a) * .5, y + 1.02, z), Vector3(a - x, .06, .05), TRIM)
				bx(r, p((x + a) * .5, y + .07, z), Vector3(a - x, .14, .05), TRIM)
			x = c[1]
	# The doors: every one alike, maroon in a white frame; only one is not fixed shut.
	for k in DOORS:
		var x: float = door_x[k]
		frame_x(r, x, y, HALL_Z1 + .1, 1.1, 2.3, TRIM, .3)
		var leaf := door_leaf(r, p(x, y, HALL_Z1 + .1), 1.1, 2.3, MAROON, k == right_door)
		if k == right_door: right_leaf = leaf
		# A sconce between each pair, a dome light over each door (a few lit).
		var sx := x + 2.5
		if sx < 40.0:
			bx(r, p(sx, y + 1.9, HALL_Z1 - .04), Vector3(.1, .3, .06), BRASS)
			bx(r, p(sx, y + 2.12, HALL_Z1 - .12), Vector3(.12, .16, .12), "glow#ffc880*1.8" if k % 4 != 1 else "#5a5040")
		cyl(r, p(x, top - .04, (HALL_Z0 + HALL_Z1) * .5), .22, .05, "glow#f4e8d0*0.9" if k % 3 == 0 else "#a8a090", Basis.IDENTITY, 10)
		if k % 3 == 0: lamp_light(omni(r, p(x, top - .3, (HALL_Z0 + HALL_Z1) * .5), WARM, .95, 7.5), .95, [1, 2, 1, 3][int(k / 3) % 4])
	# A long runner rug down the middle.
	bx(r, p(0, y + .01, (HALL_Z0 + HALL_Z1) * .5), Vector3(78.0, .012, 1.4), "r:carpet|#4a0c10")
	# Behind the right door: a short corridor, then along to the middle and up (the second stair).
	var dx: float = door_x[right_door]
	blk(r, dx - 1.0, dx + 1.0, HALL_Z1 + .2, 167.0, y - .3, y, CARPET)
	var x0 := minf(dx, 0.0) - 1.3
	var x1 := maxf(dx, 0.0) + 1.3
	blk(r, x0, x1, 164.0, 167.0, y - .3, y, CARPET)
	for e in [-1.0, 1.0]: span(r, p(dx + e * 1.0 - .1, y, HALL_Z1 + .2), p(dx + e * 1.0 + .1, top, 163.9), "r:damask|#4a3a2a", true)
	wall_x(r, 167.1, x0, x1, y, top, "r:damask|#4a3a2a", [[0.0, 2.6, 3.2]], .2)
	wall_x(r, 163.9, x0, x1, y, top, "r:damask|#4a3a2a", [[dx, 2.0, 3.2]], .2)
	for x in [x0 - .1, x1 + .1]: wall_z(r, x, 163.9, 167.1, y, top, "r:damask|#4a3a2a", [], .2)
	blk(r, minf(x0, dx - 1.0) - .2, maxf(x1, dx + 1.0) + .2, HALL_Z1 + .2, 167.2, top, top + .3, "#2a2422")
	led(r, p(dx - .9, y + .2, 161.0), LED_R, .03, 3.0)
	glim(r, p((x0 + x1) * .5, top - .03, 165.5), WARM, .3, 5.0, 2, Vector3(.1, .06, .1))

# ---------------------------------------------------------------- the second stair: up to the ballroom

func stair2() -> void:
	var r := R_S2
	var y := L[4]
	stair(r, p(0, y, 167.0), p(0, B3, 186.0), 2.6, 33, CARPET, "#3a0e10")
	blk(r, -1.4, 1.4, 186.0, F3_Z0 + .2, B3 - .3, B3, CARPET)
	for x in [-1.45, 1.45]:
		_slope(r, p(x, y, 167.0), p(x, B3, 186.0), Vector3(.3, 3.4, 0), "dark_paneled_wood|#6a4428")
		span(r, p(x - .15, B3, 186.0), p(x + .15, B3 + 3.2, F3_Z0 + .2), "dark_paneled_wood|#6a4428", true)
	_slope(r, p(0, y + 3.35, 167.0), p(0, B3 + 3.35, 186.0), Vector3(3.2, .3, 0), "#1e1814")
	blk(r, -1.6, 1.6, 186.0, F3_Z0 + .2, B3 + 3.2, B3 + 3.5, "#1e1814")
	for k in 4:
		var z := 170.0 + k * 4.5
		led(r, p(1.28, y + (z - 167.0) * (B3 - y) / 19.0 + .3, z), WARM if k % 2 == 0 else LED_R, .03, 3.0)
	glim(r, p(0, B3 + 3.18, 187.0), WARM, .35, 4.5, 1, Vector3(.4, .04, .1))

# ---------------------------------------------------------------- floor 3: the ballroom

func floor3() -> void:
	var r := R_F3
	var top := B3 + 14.0
	# Terraces of carpet up the room (refs: the red ballroom's steps), a sunken pit, the gallery at the far end.
	blk(r, -30.4, 30.4, F3_Z0 - .4, F3_Z1 + .4, B3 - .4, B3, CARPET)
	blk(r, -30.0, 30.0, 206.0, 218.0, B3, T3[1], CARPET)
	blk(r, -30.0, 30.0, 218.0, 230.0, B3, T3[2], CARPET)
	blk(r, -30.0, 30.0, 230.0, F3_Z1, B3, T3[3], CARPET)
	for z: float in [206.0, 218.0, 230.0]:
		var ty: float = T3[1] if z == 206.0 else (T3[2] if z == 218.0 else T3[3])
		# (0.76: 3 mm further back: at the east wall its face and the velvet's were one plane.)
		bx(r, p(0, ty - .045, z - .013), Vector3(60, .08, .04), "#4a0a0e")
	# Carpeted steps up each terrace: west, east, west (the infected take these).
	stair(r, p(-26.0, B3, 202.4), p(-26.0, T3[1], 206.0), 3.6, 4, CARPET, "#4a0a0e")
	stair(r, p(26.0, T3[1], 214.4), p(26.0, T3[2], 218.0), 3.6, 4, CARPET, "#4a0a0e")
	stair(r, p(-26.0, T3[2], 226.4), p(-26.0, T3[3], 230.0), 3.6, 4, CARPET, "#4a0a0e")
	# The sunken pit (refs), two carpet steps down all round.
	_pit(r, -10.0, 6.0, 192.0, 202.0)
	# Walls: knotty pine to the gallery's height, plaster above; the ceiling with its vents.
	wall_x(r, F3_Z0 - .2, -30.4, 30.4, B3, top, WOOD, [[0.0, 1.8, 2.6]], .4)
	wall_x(r, F3_Z1 + .2, -30.4, 30.4, B3, top, WOOD, [[0.0, 1.8, MEZ - B3 + 2.6]], .4)
	span(r, p(-.9, B3, F3_Z1), p(.9, MEZ, F3_Z1 + .4), WOOD, true)
	for x in [-30.2, 30.2]: wall_z(r, x, F3_Z0 - .4, F3_Z1 + .4, B3, top, WOOD, [], .4)
	# (Plaster from the pine's top rail up; on the far wall round the gallery's door.)
	bx(r, p(0, B3 + 12.0, F3_Z0 + .03), Vector3(60.6, 4.0, .06), PLASTER)
	for e in [-1.0, 1.0]: bx(r, p(e * 15.6, B3 + 12.0, F3_Z1 - .03), Vector3(29.4, 4.0, .06), PLASTER)
	bx(r, p(0, (MEZ + 2.6 + top) * .5, F3_Z1 - .03), Vector3(1.9, top - MEZ - 2.6, .06), PLASTER)
	for x in [-29.97, 29.97]: bx(r, p(x, B3 + 12.0, (F3_Z0 + F3_Z1) * .5), Vector3(.06, 4.0, 60.6), PLASTER)
	for z in [F3_Z0 + .05, F3_Z1 - .05]: bx(r, p(0, B3 + 10.0, z), Vector3(60.6, .14, .1), "#5a3a20")
	for x in [-29.95, 29.95]: bx(r, p(x, B3 + 10.0, (F3_Z0 + F3_Z1) * .5), Vector3(.1, .14, 60.6), "#5a3a20")
	blk(r, -30.4, 30.4, F3_Z0 - .4, F3_Z1 + .4, top, top + .4, "white_plaster_02|#e0d2cc")
	for q: Vector2 in [Vector2(-18, 196), Vector2(4, 200), Vector2(18, 212), Vector2(-8, 226), Vector2(14, 236)]:
		bx(r, p(q.x, top - .02, q.y), Vector3(.8, .04, .5), "#8a8480")
	frame_x(r, 0.0, B3, F3_Z0 + .02, 1.8, 2.6, "#5a3a20")
	# Red velvet curtains down the east wall (refs), tall windows behind them, dark.
	for z in range(194, 240, 9):
		for k in 8:
			var depth := .18 if k % 2 == 0 else .08
			bx(r, p(29.6 - depth, B3 + 5.4, float(z) - 1.75 + k * .5), Vector3(.3 + depth, 10.8, .52), VELVET)
		bx(r, p(29.4, B3 + 10.95, float(z)), Vector3(.5, .3, 4.4), "#5a3a20")
	# The fireplace at the far end, under the gallery (refs): stone, black, portraits over it.
	var fz := F3_Z1 - .3
	blk(r, -2.6, 2.6, fz - .7, fz, T3[3], T3[3] + .25, "marble_tiles|#8a8a86")
	blk(r, -2.4, -1.4, fz - .5, fz, T3[3], T3[3] + 2.0, "marble_tiles|#9a9a96")
	blk(r, 1.4, 2.4, fz - .5, fz, T3[3], T3[3] + 2.0, "marble_tiles|#9a9a96")
	blk(r, -2.6, 2.6, fz - .6, fz, T3[3] + 2.0, T3[3] + 2.3, "#4a2c18")
	bx(r, p(0, T3[3] + 1.0, fz - .05), Vector3(2.8, 2.0, .06), "#0a0a0a", true)
	led(r, p(.3, T3[3] + .18, fz - .2), Color(1.0, .35, .1), .06, 2.0)
	for k in 3:
		var fr := prop(r, "decor/fancy_picture_frame_01", p(-1.6 + k * 1.6, T3[3] + 2.4, fz - .08), 180.0, 1.0)
		if fr == null: bx(r, p(-1.6 + k * 1.6, T3[3] + 2.8, fz - .05), Vector3(.8, 1.0, .06), "#2a1a10")
	# The gallery round the far end (refs: the raised end of the room), its wooden rail open where the furniture
	# piled up below it reaches its edge.
	blk(r, -30.0, 30.0, 240.0, F3_Z1, MEZ - .5, MEZ, CARPET)
	bx(r, p(0, MEZ - .52, 244), Vector3(60, .03, 8), "white_plaster_02|#d8cac4")
	bx(r, p(0, MEZ - .26, 239.97), Vector3(60, .55, .08), "#5a3a20")
	balustrade_gaps(r, p(-30.0, MEZ, 240.15), p(30.0, MEZ, 240.15), [[42.3, 44.1]], 1.0, "#6a4428")
	for x in [-20.0, -8.0, 8.0, 20.0]: pillar(r, x, 240.5, T3[3], MEZ - .5, .7, "#6a4428", "#3a2412")
	climb(r, T3[3], [[6.0, 7.6, 238.6, 240.0, T3[3] + 1.1, "cabinet"], [7.6, 9.2, 238.6, 240.0, T3[3] + 2.2, "wardrobe"], [9.2, 10.8, 238.6, 240.0, T3[3] + 3.3, "crate"],
		[10.8, 12.4, 238.6, 240.0, T3[3] + 4.4, "wardrobe"], [12.4, 14.0, 238.6, 240.0, T3[3] + 5.5, "cabinet"]])
	frame_x(r, 0.0, MEZ, F3_Z1 - .02, 1.8, 2.6, "#5a3a20")
	led(r, p(0, MEZ + 2.85, F3_Z1 - .08), LED_G, .05, 3.0)
	# Chandeliers in two rows (refs): most dark; two still lit, dim.
	var cs := [Vector3(-12, 0, 198), Vector3(12, 0, 198), Vector3(-12, 0, 214), Vector3(12, 0, 214), Vector3(-12, 0, 228), Vector3(12, 0, 228)]
	for k in cs.size():
		var c: Vector3 = cs[k]
		var ch := prop(r, "nichols/nh_chandelier_02", p(c.x, top - 2.4, c.z), k * 40.0, 1.3)
		if ch == null: cyl(r, p(c.x, top - 2.0, c.z), .7, .7, "#c8b070")
		pipe(r, p(c.x, top - 1.32, c.z), p(c.x, top, c.z), .02, BRASS, 5)
		if k != 2 and k != 5: fill(r, p(c.x, top - 2.6, c.z), WARM, 2.0, 18.0, [1, 2, 1, 1][k % 4])
	# Candle sconces on the pine (three still burning) and a lamp by the fireplace.
	for k in 6:
		var z := 196.0 + k * 8.0
		# (0.74: on the pine, the candle in its cup: both hung in the air 11 cm off the wall.)
		var sy := B3 + 4.2 + (T3[1] - B3 if z > 206.0 else 0.0)
		bx(r, p(-29.95, sy, z), Vector3(.1, .3, .1), BRASS)
		bx(r, p(-29.85, sy + .17, z), Vector3(.14, .04, .08), BRASS)
		if k % 2 == 0: glim(r, p(-29.82, sy + .24, z), Color(1.0, .7, .4), .8, 7.5, 2, Vector3(.04, .1, .04))
		else: bx(r, p(-29.82, sy + .24, z), Vector3(.035, .1, .035), "#e8e0cc")
	glim(r, p(-4.0, T3[3] + 1.3, 246.0), WARM, .8, 7.0, 1, Vector3(.3, .3, .3))
	# (0.76: its stand, a foot and a pole: the glowing shade hung 1.3 m up in the air.)
	cyl(r, p(-4.0, T3[3] + .02, 246.0), .18, .04, BRASS, Basis.IDENTITY, 12)
	pipe(r, p(-4.0, T3[3], 246.0), p(-4.0, T3[3] + 1.15, 246.0), .02, BRASS, 6)
	solid_cyl(r, p(-4.0, T3[3] + .6, 246.0), .1, 1.2)
	fill(r, p(.3, T3[3] + .5, F3_Z1 - 1.2), Color(1.0, .45, .18), .7, 6.0, 6)
	# (Low warm light along the room so its pine, its curtains and its terraces can be made out.)
	for q: Vector3 in [Vector3(-18, B3 + 4.0, 200), Vector3(18, B3 + 4.0, 206), Vector3(-16, T3[2] + 3.5, 224), Vector3(20, T3[3] + 3.5, 236)]:
		fill(r, pv(q), Color(1.0, .66, .46), .9, 15.0, 1)
	fill(r, p(0, MEZ + 2.4, 244.0), WARM, .8, 16.0, 1)
	# Furniture: armchairs and a sofa round the pit, a piano, a grandfather clock, the antique doll on the hearth.
	for q: Array in [["nichols/nh_armchair_01", Vector3(-12.5, B3, 197.0), 90.0], ["nichols/nh_armchair_01", Vector3(8.5, B3, 196.0), -90.0], ["nichols/nh_sofa_01", Vector3(-2.0, B3, 204.2), 180.0]]:
		prop(r, str(q[0]), pv(q[1]), float(q[2]), 1.0, true)
	# (0.76.0: its body, its keyboard and its bench boxed apart: one box round all three stood over the bench and either
	# side of it, a wall of nothing in front of the keys.)
	var piano := prop(r, "nichols/nh_dusty_piano", p(-18.0, T3[2], 224.0), 30.0, 1.0)
	if piano != null: InteriorModelKit.fit_boxes(bodies[r], piano, [[Vector3(-.46, 0, -.77), Vector3(0, 1.18, .77)],
		[Vector3(0, .55, -.74), Vector3(.12, .72, .74)], [Vector3(.12, 0, -.29), Vector3(.45, .45, .29)]])
	prop(r, "nichols/nh_vintage_grandfather_clock_01", p(-28.8, T3[3], 236.0), 90.0, 1.0, true)
	prop(r, "nichols/nh_antique_doll", p(.8, T3[3] + .25, fz - .45), 180.0, 1.0)
	for q: Vector3 in [Vector3(-24, T3[3], 244), Vector3(24, T3[3], 244), Vector3(-28, B3, 192), Vector3(26, T3[1], 208)]:
		prop(r, "decor/potted_plant_02", pv(q), rng.randf() * 360.0, 1.3)
	# Little lights: red LEDs on the terraces' edges, one at each step.
	for q: Vector3 in [Vector3(-29.5, T3[1] + .05, 206.2), Vector3(29.5, T3[2] + .05, 218.2), Vector3(-29.5, T3[3] + .05, 230.2), Vector3(29.5, B3 + .05, 189)]: led(r, pv(q), LED_R, .03, 3.5)
	# 0.74: the banquet laid on every terrace for nobody (the ballroom was bare red carpet from wall to wall): round
	# tables in their cloths, places set, candles, the chairs round them, a few pushed back or over.
	var k := 0
	for q: Vector3 in [Vector3(14, B3, 193.5), Vector3(22, B3, 194.5), Vector3(15, B3, 200.0), Vector3(-20, B3, 194.0), Vector3(-21, B3, 200.5)]:
		_banquet(r, q, k)
		k += 1
	for z: float in [209.5, 214.5]:
		for x: float in [-18.0, -9.0, 0.0, 9.0, 18.0]:
			_banquet(r, Vector3(x + (1.2 if z > 210.0 else -.6), T3[1], z), k)
			k += 1
	for z: float in [221.5, 226.5]:
		for x: float in [-9.0, 0.0, 9.0, 18.0]:
			_banquet(r, Vector3(x + (1.0 if z > 222.0 else -.8), T3[2], z), k)
			k += 1
	for x: float in [-18.0, -9.0, 0.0, 9.5, 19.0]:
		_banquet(r, Vector3(x, T3[3], 233.6), k)
		k += 1

## 0.74: a round table laid for a dinner nobody came to: its cloth to the floor, the places set (a plate, a glass),
## a candle in a brass holder (a few lit), six chairs round it, now and then one pushed back or lying on its back.
func _banquet(r: int, c: Vector3, k: int) -> void:
	var at := pv(c)
	cyl(r, at + Vector3(0, .385, 0), .86, .77, "#e6dccb", Basis.IDENTITY, 16)
	cyl(r, at + Vector3(0, .785, 0), .9, .03, "#efe6d6", Basis.IDENTITY, 16)
	solid_cyl(r, at + Vector3(0, .4, 0), .9, .8)
	for i in 6:
		var a := TAU * (i + .5) / 6.0 + float(k) * .37
		var d := Vector3(sin(a), 0, cos(a))
		cyl(r, at + d * .62 + Vector3(0, .806, 0), .13, .012, "#f8f6f0", Basis.IDENTITY, 10)
		cyl(r, at + d * .46 + d.cross(Vector3.UP) * .14 + Vector3(0, .86, 0), .03, .1, "glass#d8e8f070", Basis.IDENTITY, 6)
		var back := (i + k) % 5 == 0
		var over := (i * 3 + k) % 13 == 0
		var base := at + d * (1.12 + (.45 if back else 0.0))
		var b := Basis(Vector3.UP, atan2(d.x, d.z) + (.35 if back else 0.0))
		if over:
			b = b * Basis(Vector3.RIGHT, PI * .5)
			base += Vector3.UP * .25
		var ct := Transform3D(b, base)
		bx(r, ct * Vector3(0, .46, 0), Vector3(.46, .06, .46), "velour_velvet|#701020", false, b)
		bx(r, ct * Vector3(0, .77, .21), Vector3(.46, .56, .05), "velour_velvet|#701020", false, b)
		bx(r, ct * Vector3(0, 1.06, .21), Vector3(.5, .05, .07), BRASS, false, b)
		for e: Vector2 in [Vector2(-.19, -.19), Vector2(.19, -.19), Vector2(-.19, .19), Vector2(.19, .19)]:
			bx(r, ct * Vector3(e.x, .215, e.y), Vector3(.035, .43, .035), BRASS, false, b)
		if over: solid(r, at + d * 1.4 + Vector3(0, .2, 0), Vector3(.5, .4, .95), Basis(Vector3.UP, atan2(d.x, d.z)))
		else: solid(r, ct * Vector3(0, .45, .05), Vector3(.48, .9, .5), b)
	cyl(r, at + Vector3(0, .83, 0), .07, .06, BRASS, Basis.IDENTITY, 8)
	cyl(r, at + Vector3(0, .95, 0), .025, .2, "#ece4cc", Basis.IDENTITY, 6)
	if k % 3 == 0: bx(r, at + Vector3(0, 1.08, 0), Vector3(.025, .05, .025), "glow#ffb060*3.0")
	if k % 7 == 0: glim(r, at + Vector3(0, 1.1, 0), Color(1.0, .7, .4), .5, 4.5, 2, Vector3(.02, .04, .02))

func _pit(r: int, x0: float, x1: float, z0: float, z1: float) -> void:
	# (Cut out of the floor: its rim, two steps down to its floor, all carpeted.)
	blk(r, x0, x1, z0, z1, B3 - 1.0, B3 - .9, CARPET)
	for k in [0, 1]:
		var inset: float = .6 * (k + 1)
		var yy: float = B3 - .3 - .3 * k
		for e: Array in [[x0 + inset - .6, x0 + inset, z0 + inset - .6, z1 - inset + .6], [x1 - inset, x1 - inset + .6, z0 + inset - .6, z1 - inset + .6],
				[x0 + inset, x1 - inset, z0 + inset - .6, z0 + inset], [x0 + inset, x1 - inset, z1 - inset, z1 - inset + .6]]:
			blk(r, float(e[0]), float(e[1]), float(e[2]), float(e[3]), B3 - 1.0, yy, CARPET)
	# The floor of the room round it was laid whole: the pit's own floor replaces it here (a hole in it).
	bx(r, p((x0 + x1) * .5, B3 - .45, (z0 + z1) * .5), Vector3(x1 - x0, .02, z1 - z0), "#3a080c")

# ---------------------------------------------------------------- the third stair

func stair3() -> void:
	var r := R_S3
	blk(r, -1.4, 1.4, F3_Z1 + .4, 250.0, MEZ - .3, MEZ, CARPET)
	stair(r, p(0, MEZ, 250.0), p(0, B4, 270.0), 2.6, 36, CARPET, "#3a0e10")
	blk(r, -1.4, 1.4, 270.0, F4_Z0 + .2, B4 - .3, B4, PASTEL)
	for x in [-1.45, 1.45]:
		span(r, p(x - .15, MEZ, F3_Z1 + .4), p(x + .15, MEZ + 3.2, 250.0), WOOD, true)
		_slope(r, p(x, MEZ, 250.0), p(x, B4, 270.0), Vector3(.31, 3.4, 0), "white_plaster_02|#c8a8a8")
		span(r, p(x - .15, B4, 270.0), p(x + .15, B4 + 3.2, F4_Z0 + .2), PINK, true)
	blk(r, -1.6, 1.6, F3_Z1 + .4, 250.0, MEZ + 3.2, MEZ + 3.5, "#1e1814")
	_slope(r, p(0, MEZ + 3.35, 250.0), p(0, B4 + 3.35, 270.0), Vector3(3.2, .3, 0), "#2a2224")
	blk(r, -1.6, 1.6, 270.0, F4_Z0 + .2, B4 + 3.2, B4 + 3.5, "white_plaster_02|#f4dce0")
	# It brightens toward the top: the pastel floor's light spilling down.
	for k in 4:
		var z := 254.0 + k * 4.5
		led(r, p(-1.28, MEZ + (z - 250.0) * (B4 - MEZ) / 20.0 + .3, z), [LED_R, WARM, Color(1.0, .6, .8), Color(.6, .9, 1.0)][k], .03, 3.0)
	glim(r, p(0, B4 + 3.18, 271.0), Color(1.0, .85, .9), .9, 7.0, 0, Vector3(.6, .04, .3))

# ---------------------------------------------------------------- floor 4: the pastel rooms

func floor4() -> void:
	var r := R_F4
	var ar_top := B4 + 7.0
	var hall_top := B4 + 12.0
	# The arcade (refs: the pink mall): a floor of glazed coloured squares, pink walls, arches on tiled columns.
	blk(r, -8.4, 8.4, F4_Z0 - .4, 300.0, B4 - .4, B4, PASTEL)
	wall_x(r, F4_Z0 - .2, -8.4, 8.4, B4, ar_top, PINK, [[0.0, 1.8, 2.6]], .4)
	for x in [-8.2, 8.2]: wall_z(r, x, F4_Z0 - .4, 300.0, B4, ar_top, PINK, [], .4)
	blk(r, -8.4, 8.4, F4_Z0 - .4, 300.0, ar_top, ar_top + .3, "white_plaster_02|#f6e4e6")
	frame_x(r, 0.0, B4, F4_Z0 + .02, 1.8, 2.6, "#f6f0f2")
	for z in range(276, 300, 5):
		var col := TILE_BLUE if (z / 5) % 2 == 0 else TILE_YEL
		for x in [-6.4, 6.4]:
			cyl(r, p(x, B4 + 2.0, float(z)), .42, 4.0, col, Basis.IDENTITY, 14)
			solid_cyl(r, p(x, B4 + 2.0, float(z)), .42, 4.0)
			cyl(r, p(x, B4 + 4.05, float(z)), .5, .1, "#f8f4f6", Basis.IDENTITY, 14)
		_arch(r, float(z), 6.4, B4 + 4.1, PINK)
		cyl(r, p(0, ar_top - .03, float(z) + 2.5), .4, .06, "glow#fff4f0*1.6", Basis.IDENTITY, 14)
	for z in [279.5, 289.5, 297.0]: fill(r, p(0, ar_top - .6, z), Color(1.0, .94, .96), 1.8, 13.0, 0)
	# Cute things standing about with nobody near them: a rocking horse, balloons against the ceiling, flowers.
	prop(r, "nichols/nh_rocking_horse", p(-3.6, B4, 284.0), 30.0, 1.3, true)
	for k in 14:
		var bp := p(rng.randf_range(-6.0, 6.0), ar_top - .35 - rng.randf() * .3, rng.randf_range(278.0, 298.0))
		var col: String = ["#f4a8c0", "#a8d8f8", "#f8e488", "#b8f0d0", "#d8b8f8"][k % 5]
		cyl(r, bp, .26, .5, col, Basis.IDENTITY, 10)
		pipe(r, bp + Vector3.DOWN * .25, bp + Vector3.DOWN * 1.6, .004, "#f0f0f0", 3)
	for q: Vector3 in [Vector3(-7.3, 0, 286), Vector3(7.3, 0, 292), Vector3(7.3, 0, 278)]:
		prop(r, "decor/potted_plant_04", pv(q) + Vector3(0, B4, 0), rng.randf() * 360.0, 1.2)
	# A neon sign over the way into the pool room: a heart and a star in tubes (no words).
	_neon(r, Vector3(0, B4 + 5.6, 299.81))
	# (0.74: hung on two wires from the opening's head: it stood in the air in the middle of the opening.)
	for q: Vector2 in [Vector2(-1.4, B4 + 5.79), Vector2(1.4, B4 + 6.14)]: pipe(r, p(q.x, q.y, 299.81), p(q.x, B4 + 7.0, 299.81), .006, "#d8d8d8", 3)
	# The pool room (refs: the pink pool beside the office): salmon tiles, pink floral paper, the pool, the lounge.
	wall_x(r, 300.0, -20.4, 20.4, B4, hall_top, "r:damask|#f0b8b0", [[0.0, 16.0, 7.0]], .3)
	wall_x(r, F4_Z1 + .2, -20.4, 20.4, B4, hall_top, "r:damask|#f0b8b0", [[10.0, 1.8, UP4 - B4 + 2.6]], .4)
	span(r, p(9.1, B4, F4_Z1), p(10.9, UP4, F4_Z1 + .4), "r:damask|#f0b8b0", true)
	wall_z(r, -20.2, 300.0, F4_Z1 + .4, B4, hall_top, "r:damask|#f0b8b0", [[308.0, 1.2, 2.2], [316.0, 1.2, 2.2]], .4)
	wall_z(r, 20.2, 300.0, F4_Z1 + .4, B4, hall_top, "r:damask|#f0b8b0", [], .4)
	# (0.74: the south one either side of the arcade's opening only: it crossed the opening in the air.)
	for e in [-1.0, 1.0]: bx(r, p(e * 14.15, B4 + .6, 300.17), Vector3(12.3, 1.2, .04), PINK)
	bx(r, p(0, B4 + .6, F4_Z1 - .02), Vector3(40.6, 1.2, .04), PINK)
	for zz: Array in [[300.0, 307.4], [308.6, 315.4], [316.6, 336.0]]: bx(r, p(-19.98, B4 + .6, (float(zz[0]) + float(zz[1])) * .5), Vector3(.04, 1.2, float(zz[1]) - float(zz[0])), PINK)
	bx(r, p(19.98, B4 + .6, 318.0), Vector3(.04, 1.2, 36.0), PINK)
	blk(r, -20.4, 20.4, 300.0, F4_Z1 + .4, hall_top, hall_top + .3, "white_plaster_02|#f8eeee")
	for x in range(-16, 17, 4):
		for z in range(304, 336, 6): bx(r, p(float(x), hall_top - .02, float(z)), Vector3(1.2, .04, .3), "glow#fffaf4*1.4")
	for at: Vector3 in [Vector3(-10, 0, 308), Vector3(8, 0, 308), Vector3(-10, 0, 324), Vector3(8, 0, 322), Vector3(14, 0, 332), Vector3(0, 0, 316), Vector3(-16, 0, 332), Vector3(16, 0, 312)]:
		fill(r, p(at.x, B4 + 6.0, at.z), Color(1.0, .94, .95), 2.6, 18.0, 0)
	# The pool: sunk 1.8 m, blue tiles, still water, steps and a ladder out; rubber ducks round its edge.
	var px0 := -17.0
	var px1 := -3.0
	var pz0 := 304.0
	var pz1 := 326.0
	blk(r, -20.0, px0, 300.0, F4_Z1, B4 - .4, B4, TILE_SALMON)
	blk(r, px1, 20.0, 300.0, F4_Z1, B4 - .4, B4, TILE_SALMON)
	blk(r, px0, px1, 300.0, pz0, B4 - .4, B4, TILE_SALMON)
	blk(r, px0, px1, pz1, F4_Z1, B4 - .4, B4, TILE_SALMON)
	blk(r, px0, px1, pz0, pz1, B4 - 2.2, B4 - 1.8, TILE_BLUE)
	for e: Array in [[px0 - .3, px0, pz0, pz1], [px1, px1 + .3, pz0, pz1], [px0, px1, pz0 - .3, pz0], [px0, px1, pz1, pz1 + .3]]:
		blk(r, float(e[0]), float(e[1]), float(e[2]), float(e[3]), B4 - 2.2, B4, TILE_BLUE)
	bx(r, p((px0 + px1) * .5, B4 - .3, (pz0 + pz1) * .5), Vector3(px1 - px0, .04, pz1 - pz0), "glass#58b8e8a8")
	stair(r, p(-4.0, B4 - 1.8, 309.6), p(-4.0, B4, 304.0), 1.6, 6, TILE_BLUE, "#f8f8f8")
	for e in [-.5, .5]: pipe(r, p(-15.0 + e, B4 + .9, 304.1), p(-15.0 + e, B4 - 1.2, 304.4), .03, "#d8dcdc", 8)
	var duck := 0
	for k in 22:
		var t := float(k) / 22.0
		var at := Vector3(lerpf(px0 + .4, px1 - .4, t), B4, pz1 + .35) if k < 11 else Vector3(px1 + .35, B4, lerpf(pz0 + .5, pz1 - .5, t * 2.0 - 1.0))
		bx(r, pv(at) + Vector3(0, .07, 0), Vector3(.12, .1, .16), "#f4d838")
		bx(r, pv(at) + Vector3(0, .15, -.05), Vector3(.08, .08, .08), "#f4d838")
		bx(r, pv(at) + Vector3(0, .14, -.11), Vector3(.04, .02, .04), "#f08a28")
		duck += 1
	# The lounge by the pool (refs): salmon sofas, glass tables, a lamp with a yellow shade; dolls on a sofa.
	for sf: Array in [[-1.5, 312.0, 0.0], [-1.5, 318.0, 0.0], [2.5, 315.0, PI * .5]]:
		_sofa(r, Vector3(float(sf[0]), B4, float(sf[1])), float(sf[2]))
	for tb: Vector2 in [Vector2(.8, 312.0), Vector2(.8, 318.0)]:
		bx(r, p(tb.x, B4 + .45, tb.y), Vector3(1.0, .03, .7), "glass#c8e0e860", true)
		for c in [[-.45, -.3], [.45, -.3], [-.45, .3], [.45, .3]]: pipe(r, p(tb.x + float(c[0]), B4, tb.y + float(c[1])), p(tb.x + float(c[0]), B4 + .44, tb.y + float(c[1])), .015, "#d8d8d8", 6)
		bx(r, p(tb.x - .2, B4 + .475, tb.y), Vector3(.3, .015, .22), "#e86a8a")
	cyl(r, p(-1.6, B4 + .3, 309.6), .15, .6, "#f4d8a0", Basis.IDENTITY, 10)
	solid_cyl(r, p(-1.6, B4 + .45, 309.6), .25, .9)
	cyl(r, p(-1.6, B4 + .75, 309.6), .25, .3, "glow#f8e070*1.4", Basis.IDENTITY, 10)
	for k in 3: prop(r, "nichols/nh_porcelain_doll", p(-2.4 + k * .55, B4 + .45, 318.2), 180.0, 1.0)
	# The office beside it (refs): cubicles, desks, telephones; a carpet strip.
	bx(r, p(11.0, B4 + .01, 318.0), Vector3(2.0, .012, 34.0), "r:carpet|#8a8078")
	for row in 2:
		var cz := 304.0 + row * 7.0
		if true:
			blk(r, 13.0, 18.2, cz - .05, cz + .05, B4, B4 + 1.4, "#d8ccb0")
			blk(r, 12.95, 13.05, cz, cz + 3.0, B4, B4 + 1.4, "#d8ccb0")
			blk(r, 15.0, 18.0, cz + .2, cz + .9, B4, B4 + .74, "#e0d4b8")
			bx(r, p(16.0, B4 + .8, cz + .5), Vector3(.24, .1, .2), "#e8e4dc")
			# (0.74: a desk's things: its screen, its keyboard, papers squared off, its chair pushed in; the cubicles were
			# bare blocks.)
			bx(r, p(17.0, B4 + .99, cz + .78), Vector3(.52, .36, .05), "#e8e2d6")
			bx(r, p(17.0, B4 + .99, cz + .805), Vector3(.46, .3, .01), "#2a3a44")
			bx(r, p(17.0, B4 + .78, cz + .72), Vector3(.18, .07, .14), "#e8e2d6")
			bx(r, p(17.0, B4 + .752, cz + .45), Vector3(.44, .02, .14), "#f0ece2")
			for j in 3: bx(r, p(15.6 + j * .02, B4 + .745 + j * .004, cz + .5), Vector3(.21, .003, .3), "#fbfaf6")
			cyl(r, p(16.6, B4 + .47, cz + 1.45), .26, .07, "#e86a8a", Basis.IDENTITY, 10)
			bx(r, p(16.6, B4 + .78, cz + 1.68), Vector3(.42, .5, .06), "#e86a8a")
			pipe(r, p(16.6, B4 + .08, cz + 1.45), p(16.6, B4 + .44, cz + 1.45), .03, "#d8d8d8", 6)
			cyl(r, p(16.6, B4 + .04, cz + 1.45), .28, .04, "#d8d8d8", Basis.IDENTITY, 5)
			solid_cyl(r, p(16.6, B4 + .5, cz + 1.5), .3, 1.0)
	# The party table: twelve places and nobody, a pink cake, paper cups.
	blk(r, -14.0, -8.0, 330.0, 331.4, B4, B4 + .74, "#f8f4f0")
	for k in 12:
		var cx := -13.6 + (k % 6) * 1.1
		var cz := 329.6 if k < 6 else 331.8
		bx(r, p(cx, B4 + .78, cz + (.45 if k < 6 else -.45)), Vector3(.18, .02, .18), "#ffffff")
		cyl(r, p(cx + .2, B4 + .82, cz + (.45 if k < 6 else -.45)), .04, .12, ["#f8a8c8", "#a8d8f8", "#f8e888"][k % 3], Basis.IDENTITY, 8)
		blk(r, cx - .2, cx + .2, cz - .2, cz + .2, B4, B4 + .45, ["#f4b8c8", "#b8e0f4", "#f4e4a0"][k % 3])
	cyl(r, p(-11.0, B4 + .9, 330.7), .3, .3, "#f8c8d8", Basis.IDENTITY, 14)
	cyl(r, p(-11.0, B4 + 1.07, 330.7), .31, .04, "#ffffff", Basis.IDENTITY, 14)
	# The stair up to the landing: its flight piled shut with sofas and cubicle walls (no way up there).
	stair(r, p(16.0, B4, 318.0), p(16.0, UP4, 329.0), 2.2, 24, TILE_SALMON, "#f8f8f8")
	for k in 5:
		var z := 322.0 + k * 1.2
		blk(r, 14.9, 17.1, z, z + 1.1, B4 + (z - 318.0) * (UP4 - B4) / 11.0, B4 + (z - 318.0) * (UP4 - B4) / 11.0 + 2.6, ["#e8a4a0", "#d8ccb0", "#e8a4a0", "#d8ccb0", "#e8a4a0"][k])
	_slope_rail(r, p(14.8, B4, 318.0), p(14.8, UP4, 329.0), 1.0, "#1a1a1a")
	_slope_rail(r, p(17.2, B4, 318.0), p(17.2, UP4, 329.0), 1.0, "#1a1a1a")
	# The upper landing and the narrow pastel walk to it from the diving tower.
	blk(r, 6.0, 20.0, 329.0, F4_Z1, UP4 - .4, UP4, TILE_SALMON)
	bx(r, p(13.0, UP4 - .42, 332.5), Vector3(14.0, .03, 7.0), "white_plaster_02|#f6e6e8")
	balustrade(r, p(6.0, UP4, 329.05), p(14.8, UP4, 329.05), 1.05, "#f8f8f8")
	balustrade(r, p(17.2, UP4, 329.05), p(20.0, UP4, 329.05), 1.05, "#f8f8f8")
	blk(r, -6.6, 6.0, 330.2, 331.4, UP4 - .25, UP4, "#f8c8d8")
	balustrade(r, p(-6.6, UP4, 330.15), p(6.0, UP4, 330.15), 1.05, "#a8d8f8")
	balustrade(r, p(-6.6, UP4, 331.45), p(6.0, UP4, 331.45), 1.05, "#a8d8f8")
	frame_x(r, 10.0, UP4, F4_Z1 - .02, 1.8, 2.6, "#f8f8f8")
	led(r, p(10.0, UP4 + 2.85, F4_Z1 - .08), LED_G, .05, 3.0)
	# The diving tower (refs: pastel everything): blocks in pastels up to the walk, a board out over the pool.
	climb(r, B4, [[-12.0, -10.2, 327.0, 328.4, B4 + 1.2, "pastel"], [-10.2, -8.4, 327.0, 328.4, B4 + 2.4, "pastel"], [-8.4, -6.6, 327.0, 328.4, B4 + 3.6, "pastel"],
		[-8.4, -6.6, 328.4, 329.8, B4 + 4.8, "pastel"], [-10.2, -8.4, 328.4, 329.8, B4 + 6.0, "pastel"], [-12.0, -10.2, 328.4, 329.8, B4 + 7.2, "pastel"],
		[-12.0, -6.6, 329.8, 331.4, UP4, "pastel"]])
	# (0.76: 1.5 cm under the block's top it meets: their tops were one plane in two whites.)
	blk(r, -8.0, -7.0, 323.4, 327.0, B4 + 3.45, B4 + 3.585, "#f8f8f8")
	# Rails on the tower's top and the landing's open side.
	balustrade(r, p(-12.0, UP4, 331.35), p(-6.6, UP4, 331.35), 1.05, "#a8d8f8")
	balustrade(r, p(-11.95, UP4, 329.8), p(-11.95, UP4, 331.4), 1.05, "#a8d8f8")
	balustrade(r, p(6.05, UP4, 329.0), p(6.05, UP4, 330.15), 1.05, "#f8f8f8")
	balustrade(r, p(6.05, UP4, 331.45), p(6.05, UP4, F4_Z1), 1.05, "#f8f8f8")
	# The changing rooms on the west wall: two doors (what waits in them comes out when the room wakes).
	for k in 2:
		var dz := 308.0 + k * 8.0
		blk(r, -26.0, -19.9, dz - 3.0, dz + 3.0, B4 - .3, B4, TILE_PINK)
		wall_x(r, dz - 3.0, -26.0, -20.4, B4, B4 + 3.0, TILE_PINK, [], .2)
		wall_x(r, dz + 3.0, -26.0, -20.4, B4, B4 + 3.0, TILE_PINK, [], .2)
		wall_z(r, -26.0, dz - 3.0, dz + 3.0, B4, B4 + 3.0, TILE_PINK, [], .2)
		blk(r, -26.2, -20.4, dz - 3.2, dz + 3.2, B4 + 3.0, B4 + 3.3, "white_plaster_02|#f8eeee")
		# (The pool room's west wall gets an opening for each.)
		var leaf := _swing_door(r, Vector3(-20.2, B4, dz), "#a8d8f8")
		burst_doors.append([leaf, Vector3(-23.0, B4, dz), Vector3(-17.5, B4, dz)])
	# Where the one standing still waits: at the far end of the lounge, facing the wall.
	watcher_at = Vector3(19.0, B4, 334.0)
	led(r, p(19.9, B4 + .2, 300.4), LED_R, .03, 3.0)

## An arch over the arcade at z: two quarter circles of short boxes from the columns' heads.
func _arch(r: int, z: float, half: float, y: float, id: String) -> void:
	var n := 14
	for k in n:
		var a0 := PI * k / n
		var a1 := PI * (k + 1) / n
		var q0 := Vector3(cos(a0) * half, sin(a0) * half * .42, 0)
		var q1 := Vector3(cos(a1) * half, sin(a1) * half * .42, 0)
		var mid := (q0 + q1) * .5
		var d := q1 - q0
		bx(r, p(mid.x, y + mid.y, z), Vector3(d.length() + .05, .5, .6), id, false, Basis(Vector3.BACK, atan2(d.y, d.x)))
	bx(r, p(0, y + half * .42 + .35, z), Vector3(half * 2.0, .5, .6), id)

func _neon(r: int, c: Vector3) -> void:
	for k in 16:
		var t := TAU * k / 16.0
		var hx := 16.0 * pow(sin(t), 3)
		var hy := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
		bx(r, pv(c) + Vector3(-1.4 + hx * .04, hy * .04, 0), Vector3(.07, .07, .04), "glow#ff5aa0*3.0")
	for k in 10:
		var a := TAU * k / 10.0
		var rad := .55 if k % 2 == 0 else .24
		var b := TAU * (k + 1) / 10.0
		var rb := .55 if (k + 1) % 2 == 0 else .24
		var q0 := Vector3(sin(a) * rad, cos(a) * rad, 0)
		var q1 := Vector3(sin(b) * rb, cos(b) * rb, 0)
		bar(r, pv(c) + Vector3(1.4, 0, 0) + q0, pv(c) + Vector3(1.4, 0, 0) + q1, .06, "glow#70e0ff*3.0")
	lamp_light(omni(r, pv(c) + Vector3(0, 0, -.6), Color(1.0, .5, .8), .8, 6.0), .8, 2)

func _sofa(r: int, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var c := pv(at)
	bx(r, c + b * Vector3(0, .22, 0), Vector3(2.2, .44, .9), "velour_velvet|#f0a49c", true, b)
	bx(r, c + b * Vector3(0, .65, .38), Vector3(2.2, .45, .2), "velour_velvet|#f0a49c", true, b)
	for e in [-1.0, 1.0]: bx(r, c + b * Vector3(e * 1.05, .55, 0), Vector3(.2, .3, .9), "velour_velvet|#e8968e", false, b)

func _swing_door(r: int, at: Vector3, col: String) -> Node3D:
	var ab := AnimatableBody3D.new()
	ab.sync_to_physics = false
	ab.collision_layer = 2
	ab.position = pv(at) + Vector3(0, 0, -.6)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(.06, 2.2, 1.2)
	mi.mesh = bm
	mi.position = Vector3(0, 1.1, .6)
	mi.material_override = mat(col)
	ab.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(.08, 2.2, 1.2)
	cs.shape = bs
	cs.position = Vector3(0, 1.1, .6)
	ab.add_child(cs)
	roots[r].add_child(ab)
	return ab

# ---------------------------------------------------------------- the tiled stair (refs: mint and pink)

func stair4() -> void:
	var r := R_S4
	var x := 10.0
	blk(r, x - 1.5, x + 1.5, F4_Z1 + .4, 338.0, UP4 - .3, UP4, "r:tile|#f8f4f4")
	stair(r, p(x, UP4, 338.0), p(x, B5, 352.0), 2.8, 26, "r:tile|#f8f4f4", "#f0a8b0")
	blk(r, x - 1.5, x + 1.5, 352.0, F5_Z0 + .2, B5 - .3, B5, "r:tile|#f8f4f4")
	for e in [-1.0, 1.0]:
		var wx: float = x + e * 1.55
		span(r, p(wx - .15, UP4, F4_Z1 + .4), p(wx + .15, UP4 + 3.6, 338.0), TILE_MINT, true)
		_slope(r, p(wx, UP4, 338.0), p(wx, B5, 352.0), Vector3(.3, 3.8, 0), TILE_MINT)
		span(r, p(wx - .15, B5, 352.0), p(wx + .15, B5 + 3.6, F5_Z0 + .2), TILE_MINT, true)
		_slope(r, p(x + e * 1.38, UP4 + 2.2, 338.0), p(x + e * 1.38, B5 + 2.2, 352.0), Vector3(.06, 1.6, 0), PINK)
	# The vault over it (boxes round a half circle), pink where the light falls.
	for k in 7:
		var a := PI * (k + .5) / 7.0
		var ox := cos(a) * 1.5
		var oy := sin(a) * .8
		_slope(r, p(x + ox, UP4 + 3.4 + oy, 338.0), p(x + ox, B5 + 3.4 + oy, 352.0), Vector3(.75, .2, 0), "white_plaster_02|#f4c8cc")
		bx(r, p(x + ox, UP4 + 3.4 + oy, F4_Z1 + 1.0), Vector3(.75, .2, 2.0), "white_plaster_02|#f4c8cc", false, Basis(Vector3.BACK, a - PI * .5))
		bx(r, p(x + ox, B5 + 3.4 + oy, 353.0), Vector3(.75, .2, 2.0), "white_plaster_02|#f4c8cc", false, Basis(Vector3.BACK, a - PI * .5))
	blk(r, x - 1.7, x + 1.7, F4_Z1 + .4, 338.0, UP4 + 4.3, UP4 + 4.5, "#e8c8cc")
	blk(r, x - 1.7, x + 1.7, 352.0, F5_Z0 + .2, B5 + 4.3, B5 + 4.5, "#e8c8cc")
	_slope(r, p(x, UP4 + 4.4, 338.0), p(x, B5 + 4.4, 352.0), Vector3(3.4, .2, 0), "#e8c8cc")
	# A round lamp in the vault and a small sink by the foot of the stair (refs).
	cyl(r, p(x, UP4 + (345.0 - 338.0) * (B5 - UP4) / 14.0 + 3.9, 345.0), .3, .08, "glow#fff0e8*2.0", Basis.IDENTITY, 14)
	lamp_light(omni(r, p(x, UP4 + (345.0 - 338.0) * (B5 - UP4) / 14.0 + 3.4, 345.0), Color(1.0, .92, .9), .9, 8.0), .9, 1)
	blk(r, x + 1.0, x + 1.4, 336.8, 337.6, UP4, UP4 + .8, "#f8f8f8")

# ---------------------------------------------------------------- floor 5: the atrium

func floor5() -> void:
	var r := R_F5
	var top := LV[4] + 4.2
	blk(r, -12.4, 12.4, F5_Z0 - .4, F5_Z1 + .4, B5 - .4, B5, CARPET)
	wall_x(r, F5_Z0 - .2, -12.4, 12.4, B5, top, SIDING, [[10.0, 1.8, 2.6]], .4)
	var bursts := [[1, 12.0, 372.0], [1, -12.0, 384.0], [2, 12.0, 388.0], [2, -12.0, 366.0], [3, 12.0, 364.0], [3, -12.0, 376.0], [4, 12.0, 380.0]]
	for side in [-1.0, 1.0]:
		for k in 5:
			var gaps: Array = []
			for b: Array in bursts:
				if int(b[0]) == k and signf(float(b[1])) == side: gaps.append([float(b[2]), 1.2, 2.2])
			wall_z(r, side * 12.2, F5_Z0 - .4, F5_Z1 + .4, LV[k], LV[k + 1] if k < 4 else top, SIDING, gaps, .4)
	wall_x(r, F5_Z1 + .2, -12.4, 12.4, B5, top, SIDING, [[END_DOOR.x, 1.4, LV[4] - B5 + 2.4]], .4)
	span(r, p(END_DOOR.x - .7, B5, F5_Z1), p(END_DOOR.x + .7, LV[4], F5_Z1 + .4), SIDING, true)
	blk(r, -12.4, 12.4, F5_Z0 - .4, F5_Z1 + .4, top, top + .4, CEIL)
	for c: Vector2 in [Vector2(-4, 366), Vector2(4, 376), Vector2(-4, 386), Vector2(2, 394)]:
		bx(r, p(c.x, top - .02, c.y), Vector3(2.4, .04, 1.2), "glow#e8e4d4*0.7")
	fill(r, p(0, top - 1.0, 376.0), Color(.92, .9, .82), 1.6, 30.0, 1)
	fill(r, p(0, top - 1.0, 392.0), Color(.92, .9, .82), 1.1, 22.0, 2)
	fill(r, p(0, LV[0] + 3.0, 368.0), WARM, .6, 12.0, 1)
	# The balconies: each a ring round the void (wider each storey up), cream siding behind, maroon doors, sconces.
	for k in [1, 2, 3, 4]:
		var y: float = LV[k]
		var v: Array = VOID[k]
		var vx: float = v[0]
		slab(r, -12.0, 12.0, F5_Z0, F5_Z1, y, CARPET, [[-vx, vx, float(v[1]), float(v[2])]], CEIL, .4, TRIM)
	# Rails round each void, open where a climb comes over.
	var gaps := {1: {"s": [[3.3, 6.7]]}, 2: {"e": [[376.2 - 359.4, 377.8 - 359.4]]}, 3: {"w": [[380.2 - 357.8, 381.8 - 357.8]]}, 4: {"n": [[9.8 - 1.4, 9.8 + .2]]}}
	for k in [1, 2, 3, 4]:
		var y: float = LV[k]
		var v: Array = VOID[k]
		var vx: float = v[0]
		var z0: float = v[1]
		var z1: float = v[2]
		var g: Dictionary = gaps.get(k, {})
		balustrade_gaps(r, p(-vx, y, z0 + .05), p(vx, y, z0 + .05), g.get("s", []))
		balustrade_gaps(r, p(-vx, y, z1 - .05), p(vx, y, z1 - .05), g.get("n", []))
		balustrade_gaps(r, p(vx - .05, y, z0), p(vx - .05, y, z1), g.get("e", []))
		balustrade_gaps(r, p(-vx + .05, y, z0), p(-vx + .05, y, z1), g.get("w", []))
	# Doors round every storey (on the east and west walls), sconces between them; the bursting ones are hinged
	# and have a closet behind them.
	for k in [0, 1, 2, 3, 4]:
		var y: float = LV[k]
		for side in [-1.0, 1.0]:
			for z in range(360, 396, 6):
				var burst := false
				for b: Array in bursts:
					if int(b[0]) == k and signf(float(b[1])) == side and absf(float(b[2]) - float(z)) < .1: burst = true
				var wx: float = side * 11.98
				if not burst:
					bx(r, p(wx, y + 1.1, float(z)), Vector3(.06, 2.2, 1.0), MAROON)
					bx(r, p(wx - side * .03, y + 1.05, float(z) - .32), Vector3(.05, .06, .06), BRASS)
				for e in [-1.0, 1.0]: bx(r, p(wx, y + 1.15, float(z) + e * .56), Vector3(.1, 2.3, .1), TRIM)
				bx(r, p(wx, y + 2.33, float(z)), Vector3(.1, .12, 1.3), TRIM)
				if z + 3 < 396:
					bx(r, p(wx - side * .04, y + 1.8, float(z) + 3.0), Vector3(.06, .3, .1), BRASS)
					bx(r, p(wx - side * .1, y + 2.0, float(z) + 3.0), Vector3(.12, .14, .12), "glow#ffc880*1.6" if (z + k) % 4 != 0 else "#4a4236")
		if k < 4:
			lamp_light(omni(r, p(-11.0, y + 2.0, 375.0 + k * 3.0), WARM, .85, 8.5), .85, [1, 2][k % 2])
			lamp_light(omni(r, p(11.0, y + 2.0, 387.0 - k * 3.0), WARM, .8, 8.5), .8, [2, 1][k % 2])
	for b: Array in bursts:
		var y: float = LV[int(b[0])]
		var side := signf(float(b[1]))
		var z: float = b[2]
		var wx: float = side * 12.2
		blk(r, minf(wx, wx + side * 3.0), maxf(wx, wx + side * 3.0), z - 1.6, z + 1.6, y - .3, y, CARPET)
		blk(r, minf(wx, wx + side * 3.0), maxf(wx, wx + side * 3.0), z - 1.6, z + 1.6, y + 2.8, y + 3.1, "#1a1816")
		for e in [-1.0, 1.0]: span(r, p(minf(wx, wx + side * 3.0), y, z + e * 1.6 - .1), p(maxf(wx, wx + side * 3.0), y + 2.8, z + e * 1.6 + .1), "#2a2622", true)
		span(r, p(wx + side * 3.0 - .1, y, z - 1.6), p(wx + side * 3.0 + .1, y + 2.8, z + 1.6), "#2a2622", true)
		var leaf := _swing_door(r, Vector3(side * 12.0, y, z), MAROON)
		burst_doors.append([leaf, Vector3(side * 13.4, y, z), Vector3(side * 9.5, y, z), int(b[0])])
	# The climbs, one storey at a time, each on the far side from the last (the stairs are gone).
	climb(r, LV[0], [[-1.5, 1.5, 361.0, 362.2, LV[0] + 3.3, "metal"], [-1.5, 1.5, 362.2, 363.4, LV[0] + 2.2, "wardrobe"], [-1.5, 1.5, 363.4, 364.6, LV[0] + 1.1, "cabinet"]])
	climb(r, LV[1], [[5.15, 6.6, 374.0, 375.2, LV[1] + 1.1, "cabinet"], [5.15, 6.6, 375.2, 376.4, LV[1] + 2.2, "crate"], [5.15, 6.6, 376.4, 377.6, LV[1] + 3.3, "wardrobe"]])
	climb(r, LV[2], [[-8.2, -6.75, 382.8, 384.0, LV[2] + 1.1, "cabinet"], [-8.2, -6.75, 381.6, 382.8, LV[2] + 2.2, "metal"], [-8.2, -6.75, 380.4, 381.6, LV[2] + 3.3, "crate"]])
	climb(r, LV[3], [[-3.6, -2.4, 394.35, 395.8, LV[3] + 1.1, "cabinet"], [-2.4, -1.2, 394.35, 395.8, LV[3] + 2.2, "wardrobe"], [-1.2, 0.0, 394.35, 395.8, LV[3] + 3.3, "crate"]])
	# The stairs that were: a collapsed flight lying across the ground floor's north end.
	# (0.74: its foot on the floor and its head against the north wall; it hung in the air at both ends.)
	_slope(r, p(-9.0, B5 + .15, 390.6), p(-5.0, B5 + 3.3, 397.6), Vector3(2.2, .3, 0), "#8a7a68")
	rubble(r, p(-6.0, B5, 395.0), Vector3(2.6, .8, 1.6), 22, "concrete_wall_008|#b4a894", true, true)
	# The door at the top (to the sixth floor): shut.
	frame_x(r, END_DOOR.x, LV[4], F5_Z1 - .02, 1.4, 2.4, TRIM)
	door_leaf(r, p(END_DOOR.x, LV[4], F5_Z1 + .05), 1.4, 2.4, MAROON, false)
	led(r, p(END_DOOR.x, LV[4] + 2.7, F5_Z1 - .08), LED_R, .05, 4.0)
	frame_x(r, 10.0, B5, F5_Z0 + .02, 1.8, 2.6, TRIM)
	# Little lights: a nightlight on each storey's floor.
	for k in 5: led(r, p(-11.985 if k % 2 == 0 else 11.985, LV[k] + .2, 370.0 + k * 5.0), LED_C, .03, 3.0)

# ---------------------------------------------------------------- the seals between floors

## The steel shutters that come down behind the squad once all of it is on the next floor (riproom.gd drops them).
func seals() -> void:
	seal_s1 = shutter(R_F2, 0.0, B2, F2_Z0 - .2, 1.8, 2.6)
	seal_s2 = shutter(R_F3, 0.0, B3, F3_Z0 - .2, 1.8, 2.6)
	seal_s3 = shutter(R_F4, 0.0, B4, F4_Z0 - .2, 1.8, 2.6)
	seal_s4 = shutter(R_F5, 10.0, B5, F5_Z0 - .2, 1.8, 2.6)

## The key, on the desk in its cubicle.
func key_mesh() -> Node3D:
	var n := Node3D.new()
	n.name = "Rip key"
	for q: Array in [[Vector3(.02, .008, .07), Vector3(0, .004, 0), BRASS], [Vector3(.04, .008, .04), Vector3(0, .004, -.05), BRASS], [Vector3(.05, .006, .03), Vector3(0, .003, -.1), "#f4a8c0"]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = q[0]
		mi.mesh = bm
		mi.position = q[1]
		mi.material_override = mat(str(q[2]))
		n.add_child(mi)
	return n
