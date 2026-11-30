extends "res://scripts/coop/outer_row.gd"
## 0.70 (owner, 2026-11-26: "Bridge isnt even finished. No trigger to go to Hospital"): the long bridge's far bank,
## where the army held the bridge. The deck comes down its ramp to the checkpoint in the riverfront's fence: a sliding
## gate between two posts, standing open, its motor on the east post. Through it: the checkpoint the army left (sandbag
## walls, barriers, the floodlight tower still running off its generator and aimed down the bridge, the booth, the
## trucks, the tent, its dead), the riverfront road between the floodwall and the shut shophouses, shut at both ends (a
## building down across it west, a burning pile-up east) and the side street north under a fallen front. Everyone
## through the gate: it rolls shut behind them on whatever is still on the bridge (outer_street.gd `_close_gate`,
## `gate_sync`), the chapter's board comes up and the hospital loads behind it (mission.gd `_win_outer_street`).

## The gate's line (street-local z), the opening between its posts (x), how far east the leaf stands while open.
const GATE_Z := 1100.6
const GATE_X0 := 88.4
const GATE_X1 := 99.6
const GATE_STOW := 12.4
## The floodwall's line along the far bank (the army's fence on it; the water south of it).
const BANK_Z := 1100.0
const ARMY := "#4a5a3a"
## The far bank's own root (drawn only from the bridge on: outer_street.gd `_view`); the ramp stays the bridge's.
const R_BANK := 12
const BANK_NAMES := ["Far bank"]
const SANDBAG := "#8a7a5a"
## How tall the bank's edges stop a body (the floodwall, the gate's posts and leaf, the ramp's parapets): over what
## anyone reaches standing on anything there (2 m + the hands' 2.38 m).
const WALL_H := 4.6
## The gate's leaf (moved by outer_street.gd `gate_sync`; its collider is a child and moves with it), its beacon.
var bank_gate: Node3D
var bank_gate_body: StaticBody3D
var bank_beacon: StandardMaterial3D

## On the far bank's side of the gate (street-local): through the checkpoint.
static func past_gate(lp: Vector3) -> bool:
	return lp.z > GATE_Z + 1.0 and lp.z < 1150.0 and lp.x > 12.0 and lp.x < 176.0 and lp.y > -1.5

func far_bank() -> void:
	var r := R_BRIDGE
	var e := BRIDGE_END
	# The ramp off the deck, its red parapets on down to the gate's posts (3 m: nobody gets over them into the river),
	# the apron at its foot, the abutment and its piers under it.
	ramp(r, Vector3(94.0, 2.0, e), Vector3(94.0, 0.0, e + 12.0), 11.0, ROAD, .5)
	for sx: float in [88.4, 99.6]:
		side_wall(r, Vector3(sx, 2.0, e), Vector3(sx, 0.0, e + 12.0), 1.15, .2, "#8a2a24", 4)
		span(r, Vector3(sx - .1, -.6, e + 12.0), Vector3(sx + .1, 1.15, BANK_Z - .4), "#8a2a24", true)
		solid(r, Vector3(sx, WALL_H * .5, (e + BANK_Z) * .5), Vector3(.2, WALL_H, BANK_Z - e))
		# (0.76: what stops a body up to WALL_H is drawn, as on the deck: the welded mesh on posts over the parapet,
		# its foot inside the wall where the wall comes down the ramp. It was a wall of nothing over the river.)
		bx(r, Vector3(sx, (1.15 + WALL_H) * .5, (e + BANK_Z - .4) * .5), Vector3(.02, WALL_H - 1.15, BANK_Z - .4 - e), "mesh#7a7e78")
		bx(r, Vector3(sx, WALL_H, (e + BANK_Z - .4) * .5), Vector3(.07, .07, BANK_Z - .4 - e), "#8a2a24")
		var pz := e + .2
		while pz < BANK_Z - .3:
			var foot := maxf(1.15, 2.0 - 2.0 * (pz - e) / 12.0 + 1.15)
			bx(r, Vector3(sx, (foot + WALL_H) * .5, pz), Vector3(.06, WALL_H - foot, .06), "#8a2a24")
			pz += 3.2
	span(r, Vector3(88.5, -.5, e + 11.8), Vector3(99.5, 0.0, BANK_Z + 1.0), ROAD, true)
	span(r, Vector3(87.4, -3.6, e - .4), Vector3(100.6, -.3, BANK_Z), CONC)
	for pz: float in [e + 3.0, e + 9.0]:
		for px: float in [90.5, 97.5]: cyl(R_SKY, Vector3(px, -2.0, pz), .7, 3.4, CONC, Basis.IDENTITY, 12)
	# The bank: one slab under all of it; the revetment down to the water (seen from the bridge).
	r = R_BANK
	span(r, Vector3(8.0, -1.0, BANK_Z), Vector3(182.0, -.02, 1160.0), DIRT, true)
	bx(R_SKY, Vector3(48.0, -1.7, BANK_Z - 2.6), Vector3(78.0, .5, 5.4), STONE, false, Basis(Vector3.RIGHT, -.55))
	bx(R_SKY, Vector3(140.0, -1.7, BANK_Z - 2.6), Vector3(80.0, .5, 5.4), STONE, false, Basis(Vector3.RIGHT, -.55))
	# The floodwall along the water and the army's fence on it (steel palings; razor wire along the checkpoint's
	# stretch). It stops a body up to WALL_H: nobody reaches its top, even off the sandbags or the generator.
	for seg: Array in [[8.0, GATE_X0 - 1.2], [GATE_X1 + 1.2, 182.0]]:
		var x0: float = seg[0]
		var x1: float = seg[1]
		span(r, Vector3(x0, 0, BANK_Z - .35), Vector3(x1, 1.3, BANK_Z + .05), "concrete_wall_008|#b9b3a3")
		span(r, Vector3(x0, 1.3, BANK_Z - .42), Vector3(x1, 1.42, BANK_Z + .12), "concrete_wall_008|#cfc9b9")
		solid(r, Vector3((x0 + x1) * .5, WALL_H * .5, BANK_Z - .15), Vector3(x1 - x0, WALL_H, .6))
		var px := x0 + .3
		while px < x1:
			bar(r, Vector3(px, 1.42, BANK_Z - .15), Vector3(px, 2.95, BANK_Z - .15), .035, "#2e3a2a")
			px += .24
		for y: float in [1.6, 2.85]: bx(r, Vector3((x0 + x1) * .5, y, BANK_Z - .15), Vector3(x1 - x0, .05, .07), "#2e3a2a")
		var post := x0 + 1.0
		while post < x1:
			bx(r, Vector3(post, 2.2, BANK_Z - .15), Vector3(.1, 1.6, .1), "#2e3a2a")
			post += 3.0
		for k in int((x1 - x0) / 3.0):
			if rng.randf() < .12: smear(r, "smear_wall", Vector3(rng.randf_range(x0, x1), .6, BANK_Z + .07), Vector3(0, 0, 1), rng.randf_range(.6, 1.4), .5, .5)
	for seg: Array in [[58.0, GATE_X0 - 1.2], [GATE_X1 + 1.2, 130.0]]: wire_coil(r, Vector3(seg[0], 3.2, BANK_Z - .15), Vector3(seg[1], 3.2, BANK_Z - .15), .32)
	# The gate: its two posts (hazard stripes on their faces), the track across the road, the motor on the east post,
	# its beacon on top, the control box with its lamp, the guide post the open leaf stands against.
	for px: float in [GATE_X0 - .6, GATE_X1 + .6]:
		bx(r, Vector3(px, 1.65, BANK_Z + .2), Vector3(1.2, 3.3, 1.2), "concrete_wall_008|#c8c2b2")
		solid(r, Vector3(px, WALL_H * .5, BANK_Z + .2), Vector3(1.2, WALL_H, 1.2))
		bx(r, Vector3(px, 3.35, BANK_Z + .2), Vector3(1.32, .1, 1.32), "#5a5e58")
		for k in 4: bx(r, Vector3(px, .5 + k * .7, BANK_Z + .81), Vector3(1.2, .28, .01), YELLOW if k % 2 == 0 else "#151515")
	bx(r, Vector3((GATE_X0 + GATE_X1 + GATE_STOW) * .5, .015, GATE_Z), Vector3(GATE_X1 - GATE_X0 + GATE_STOW + .6, .03, .16), "#3a3c3a")
	bx(r, Vector3(101.5, .55, GATE_Z + .75), Vector3(1.0, 1.1, .8), ARMY, true)
	bx(r, Vector3(101.5, 1.12, GATE_Z + .75), Vector3(1.06, .05, .86), "#3a4630")
	bx(r, Vector3(GATE_X1 + 1.05, 1.5, BANK_Z + .9), Vector3(.36, .5, .2), "#8a8e8a")
	var ok_lamp := glow_piece(r, Vector3(GATE_X1 + 1.0, 1.6, BANK_Z + 1.01), Vector3(.06, .06, .02), Color(.3, 1.0, .4), 2.4)
	lamp_light(null, 0.0, 0, "", ok_lamp, 2.4)
	bank_beacon = glow_piece(r, Vector3(GATE_X1 + .6, 3.56, BANK_Z + .2), Vector3(.26, .3, .26), Color(1.0, .55, .08), 0.0)
	pipe(r, Vector3(GATE_X1 + GATE_STOW + .4, 0, GATE_Z + .35), Vector3(GATE_X1 + GATE_STOW + .4, 3.0, GATE_Z + .35), .06, "#3a3c3a", 8)
	cable(r, Vector3(101.5, 1.0, GATE_Z + 1.15), Vector3(110.6, .4, 1104.2), .3)
	gate_leaf(r)
	_bank_road(r)
	_checkpoint(r)
	_bank_fronts(r)

## The gate's leaf: a steel frame with palings, a hazard band, its wheels on the track, razor wire along its top. Its
## origin is the west end's foot: open at GATE_X0 + GATE_STOW, shut at GATE_X0.
func gate_leaf(r: int) -> void:
	bank_gate = Node3D.new()
	bank_gate.name = "Checkpoint gate"
	bank_gate.position = Vector3(GATE_X0 + GATE_STOW, 0, GATE_Z)
	roots[r].add_child(bank_gate)
	var w := GATE_X1 - GATE_X0
	var kits := {}
	var put := func(id: String, at: Vector3, size: Vector3, basis: Basis) -> void:
		if not kits.has(id): kits[id] = InteriorBoxKit.new()
		(kits[id] as InteriorBoxKit).box(size, Transform3D(basis, at))
	var steel := "#34402e"
	var I := Basis.IDENTITY
	put.call(steel, Vector3(w * .5, .28, 0), Vector3(w, .1, .09), I)
	put.call(steel, Vector3(w * .5, 2.78, 0), Vector3(w, .1, .09), I)
	put.call(steel, Vector3(w * .5, 1.42, 0), Vector3(w, .07, .07), I)
	for x: float in [.07, w - .07]: put.call(steel, Vector3(x, 1.5, 0), Vector3(.14, 2.7, .14), I)
	var px := .3
	while px < w - .2:
		put.call(steel, Vector3(px, 1.53, 0), Vector3(.035, 2.5, .035), I)
		px += .2
	for a: Array in [[Vector3(.1, .3, 0), Vector3(w * .5, 2.75, 0)], [Vector3(w - .1, .3, 0), Vector3(w * .5, 2.75, 0)]]:
		var d: Vector3 = (a[1] as Vector3) - (a[0] as Vector3)
		put.call(steel, ((a[0] as Vector3) + (a[1] as Vector3)) * .5, Vector3(.06, .06, d.length()), Basis.looking_at(d.normalized(), Vector3.FORWARD))
	var k := 0
	px = .2
	while px < w - .3:
		var col: String = YELLOW if k % 2 == 0 else "#141414"
		put.call(col, Vector3(px + .2, 1.42, .06), Vector3(.4, .24, .015), I)
		put.call(col, Vector3(px + .2, 1.42, -.06), Vector3(.4, .24, .015), I)
		px += .4
		k += 1
	kits["#121212"] = InteriorBoxKit.new()
	for wx: float in [.9, w - .9]:
		(kits["#121212"] as InteriorBoxKit).cylinder(.15, .1, 12, Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(wx, .15, 0)))
	px = .2
	while px < w:
		for i in 8:
			var a0 := TAU * i / 8.0
			var a1 := TAU * (i + 1) / 8.0
			var p0 := Vector3(px + .3 * i / 8.0, 3.12 + cos(a0) * .28, sin(a0) * .28)
			var p1 := Vector3(px + .3 * (i + 1) / 8.0, 3.12 + cos(a1) * .28, sin(a1) * .28)
			var dd := p1 - p0
			put.call("#8a8c88", (p0 + p1) * .5, Vector3(.015, .015, dd.length()), Basis.looking_at(dd.normalized(), Vector3.UP if absf(dd.normalized().y) < .98 else Vector3.FORWARD))
		px += .3
	for id: String in kits:
		var mi := MeshInstance3D.new()
		mi.mesh = (kits[id] as InteriorBoxKit).commit()
		mi.material_override = mat(id)
		mi.visibility_range_end = 400.0
		mi.layers = 1 | 2 | 8
		bank_gate.add_child(mi)
	bank_gate_body = StaticBody3D.new()
	bank_gate_body.name = "Checkpoint gate body"
	bank_gate_body.collision_layer = 2
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, WALL_H, .36)
	cs.shape = bs
	cs.position = Vector3(w * .5, WALL_H * .5, 0)
	bank_gate_body.add_child(cs)
	bank_gate.add_child(bank_gate_body)

## A roll of razor wire from a to b (rings of short bars), `rad` round.
func wire_coil(r: int, a: Vector3, b: Vector3, rad: float) -> void:
	var d := b - a
	var along := d.normalized()
	var side := along.cross(Vector3.UP).normalized()
	var n := int(d.length() / .34)
	for j in n:
		var c := a + along * (j * .34)
		var last := c + Vector3.UP * rad
		for i in range(1, 9):
			var ang := TAU * i / 8.0
			var p := c + along * (.34 * i / 8.0) + Vector3.UP * cos(ang) * rad + side * sin(ang) * rad
			bar(r, last, p, .014, "#8a8c88")
			last = p

## A wall of sandbags between two corners (lo, hi): its core and rows of bags over it.
func sandbags(r: int, lo: Vector3, hi: Vector3) -> void:
	span(r, lo + Vector3(.05, 0, .05), hi - Vector3(.05, 0, .05), SANDBAG, true)
	var sz := hi - lo
	var along_x := sz.x >= sz.z
	var length := sz.x if along_x else sz.z
	var rows := int(sz.y / .2)
	var cols := ["#8a7a5a", "#7e7052", "#958563"]
	for row in rows:
		var t := 0.0 if row % 2 == 0 else .3
		while t < length - .25:
			var bl := minf(.6, length - t)
			var cy := lo.y + .1 + row * .2
			var tw := Basis(Vector3.UP, rng.randf_range(-.04, .04))
			if along_x: bx(r, Vector3(lo.x + t + bl * .5, cy, (lo.z + hi.z) * .5), Vector3(bl - .03, .19, sz.z + .06), cols[rng.randi() % 3], false, tw)
			else: bx(r, Vector3((lo.x + hi.x) * .5, cy, lo.z + t + bl * .5), Vector3(sz.x + .06, .19, bl - .03), cols[rng.randi() % 3], false, tw)
			t += .6

## The riverfront road on the far bank: its pavements, kerbs and lines; its lamps; shut west by a building come down
## across it and east by a burning pile-up.
func _bank_road(r: int) -> void:
	span(r, Vector3(8.0, 0, BANK_Z), Vector3(GATE_X0 - 1.2, .15, 1103.0), WALK, true)
	span(r, Vector3(GATE_X1 + 1.2, 0, BANK_Z), Vector3(182.0, .15, 1103.0), WALK, true)
	span(r, Vector3(GATE_X0 - 1.2, -.1, BANK_Z + 1.0), Vector3(GATE_X1 + 1.2, 0, 1103.0), ROAD, true)
	span(r, Vector3(8.0, -.1, 1103.0), Vector3(182.0, 0, 1113.0), ROAD, true)
	span(r, Vector3(8.0, 0, 1113.0), Vector3(56.0, .15, 1118.0), WALK, true)
	span(r, Vector3(66.0, 0, 1113.0), Vector3(182.0, .15, 1118.0), WALK, true)
	for zc: float in [1103.0, 1113.0]: bx(r, Vector3(95.0, .08, zc), Vector3(174.0, .17, .12), CURB)
	var dx := 10.0
	while dx < 176.0:
		bx(r, Vector3(dx + 1.5, .008, 1108.0), Vector3(3.0, .01, .14), "#d6d2c4")
		dx += 7.0
	# The lamps along the floodwall, most dead or dying away from the checkpoint.
	var lamps_at := [[28.0, -1], [46.0, 3], [64.0, 0], [122.0, 2], [140.0, -1], [156.0, 3]]
	for lp: Array in lamps_at: street_lamp(r, Vector3(float(lp[0]), .15, 1101.6), Vector3(0, 0, 1), int(lp[1]))
	# West: the corner building down across the road and the pavement, a car under it.
	heap(r, Vector3(8.0, 0, BANK_Z), Vector3(20.0, 7.0, 1118.5), 34)
	# (0.76: solid: its foot leans out past the heap and a body walked into it.)
	bx(r, Vector3(21.5, 3.6, 1109.0), Vector3(.5, 7.6, 15.0), WALL_IDS[2], true, Basis(Vector3.BACK, -.42))
	road_car(r, "sedan_wreck", Vector3(23.4, 0, 1106.6), 1.4, false, "", Vector3(.12, 0, .06))
	# East: the pile-up still burning, a truck across it.
	heap(r, Vector3(168.0, 0, BANK_Z), Vector3(182.0, 7.0, 1118.5), 28)
	road_car(r, "truck_wreck", Vector3(162.6, 0, 1107.0), 1.25, true)
	road_car(r, "taxi_wreck", Vector3(156.4, 0, 1111.0), -2.2, true)
	road_car(r, "sedan_wreck", Vector3(157.4, 0, 1104.2), .5, true)
	fire(r, Vector3(162.6, 1.6, 1107.0), 1.5, 16.0)
	fire(r, Vector3(171.0, 7.0, 1110.0), 1.0, 9.0)
	smoke(r, Vector3(165.0, 5.0, 1108.0), 34, 1.8)
	litter(r, Vector3(50.0, 0, 1108.0), Vector2(26.0, 5.0), 110)
	litter(r, Vector3(140.0, 0, 1108.0), Vector2(14.0, 5.0), 70)
	hum(r, Vector3(94.0, .5, BANK_Z - 2.0), "res://assets/audio/night/frog_chorus.ogg", -22.0, 18.0)

## The checkpoint the army left at the bridge's foot.
func _checkpoint(r: int) -> void:
	# Sandbag walls either side of the way in from the gate; a machine gun on the west one, aimed down the bridge.
	sandbags(r, Vector3(78.6, 0, 1101.5), Vector3(86.6, 1.3, 1102.7))
	sandbags(r, Vector3(78.6, 0, 1102.7), Vector3(79.8, 1.3, 1106.6))
	sandbags(r, Vector3(102.4, 0, 1101.5), Vector3(109.6, 1.3, 1102.7))
	var mg := Vector3(84.0, 1.3, 1102.1)
	for lg: Vector3 in [Vector3(-.5, 0, .4), Vector3(.5, 0, .4), Vector3(0, 0, -.5)]: bar(r, mg + lg, mg + Vector3.UP * .45, .04, "#1a1c1a")
	bx(r, mg + Vector3(0, .55, 0), Vector3(.22, .2, .7), "#1a1c1a")
	pipe(r, mg + Vector3(0, .58, -.3), mg + Vector3(.25, .5, -1.5), .035, "#141614", 6)
	bx(r, mg + Vector3(.18, .5, .1), Vector3(.18, .16, .26), ARMY)
	for k in 26: bx(r, Vector3(84.0 + rng.randf_range(-1.6, 1.6), 1.32, 1102.1 + rng.randf_range(-.4, .4)), Vector3(.02, .02, .07), "#b8962a", false, Basis(Vector3.UP, rng.randf() * TAU))
	# Barriers across the way in, staggered (red and white, as on the bridge).
	for b: Array in [[Vector3(90.6, 0, 1105.2), 4.4], [Vector3(97.4, 0, 1108.6), 4.4]]:
		var c: Vector3 = b[0]
		var bw: float = b[1]
		for i in 2:
			var cx: float = c.x - bw * .5 + (i + .5) * bw * .5
			bx(r, Vector3(cx, .45, c.z), Vector3(bw * .5 - .06, .9, .55), "concrete_wall_008|#c8c4b8" if i % 2 == 0 else "concrete_wall_008|#b83a2a", true)
	# The floodlight tower, still running off the generator: two heads aimed down the bridge (one of them failing).
	var ft := Vector3(83.0, 0, 1107.6)
	for lg: Vector3 in [Vector3(-.9, 0, -.9), Vector3(.9, 0, -.9), Vector3(-.9, 0, .9), Vector3(.9, 0, .9)]:
		bar(r, ft + lg, ft + lg * .25 + Vector3.UP * 8.0, .08, "#5a5e58")
	for h: float in [2.5, 5.0]:
		var sc := 1.0 - h / 10.7
		for sd: Array in [[Vector3(-.9, 0, -.9), Vector3(.9, 0, -.9)], [Vector3(.9, 0, -.9), Vector3(.9, 0, .9)], [Vector3(.9, 0, .9), Vector3(-.9, 0, .9)], [Vector3(-.9, 0, .9), Vector3(-.9, 0, -.9)]]:
			bar(r, ft + (sd[0] as Vector3) * sc + Vector3.UP * h, ft + (sd[1] as Vector3) * sc + Vector3.UP * h, .05, "#5a5e58")
	# (0.76: solid along its legs and its platform: a box 1.6 m square to 8 m stood between the legs, a wall of nothing.)
	for lg: Vector3 in [Vector3(-.9, 0, -.9), Vector3(.9, 0, -.9), Vector3(-.9, 0, .9), Vector3(.9, 0, .9)]:
		var la := ft + lg
		var lb := ft + lg * .25 + Vector3.UP * 8.0
		solid(r, (la + lb) * .5, Vector3(.1, .1, la.distance_to(lb)), Basis.looking_at((lb - la).normalized(), Vector3.FORWARD))
	solid(r, ft + Vector3.UP * 8.05, Vector3(1.4, .12, 1.4))
	bx(r, ft + Vector3.UP * 8.05, Vector3(1.4, .12, 1.4), "#4a4e48")
	for i in 2:
		var head := ft + Vector3(-.4 + i * .8, 8.6, -.3)
		var aim := Vector3(93.0 + i * 2.0, 2.0, 1030.0)
		var hb := Basis.looking_at((aim - head).normalized(), Vector3.UP)
		bx(r, head, Vector3(.6, .5, .3), "#2a2e2a", false, hb)
		var g := glow_piece(r, head + hb * Vector3(0, 0, -.16), Vector3(.5, .4, .02), Color(.92, .96, 1.0), 4.0, hb)
		var l := spot(r, head + hb * Vector3(0, 0, -.4), aim, Color(.9, .95, 1.0), 9.0, 110.0, 13.0)
		l.distance_fade_begin = 160.0
		l.distance_fade_length = 30.0
		lamp_light(l, 9.0, 0 if i == 0 else 3, "", g, 4.0)
	# A third head turned in on the gate and the way through it.
	var head3 := ft + Vector3(.6, 8.4, .5)
	var aim3 := Vector3(94.0, 0, 1102.0)
	var hb3 := Basis.looking_at((aim3 - head3).normalized(), Vector3.UP)
	bx(r, head3, Vector3(.5, .42, .28), "#2a2e2a", false, hb3)
	var g3 := glow_piece(r, head3 + hb3 * Vector3(0, 0, -.15), Vector3(.42, .34, .02), Color(.92, .96, 1.0), 3.0, hb3)
	var l3 := spot(r, head3 + hb3 * Vector3(0, 0, -.35), aim3, Color(.9, .95, 1.0), 3.2, 34.0, 32.0)
	l3.distance_fade_begin = 120.0
	lamp_light(l3, 3.2, 0, "", g3, 3.0)
	cable(r, ft + Vector3(.9, .2, .9), Vector3(110.6, .4, 1104.2), .4)
	# The generator, running; jerrycans by it.
	var gn := Vector3(111.6, 0, 1104.4)
	bx(r, gn + Vector3(0, .62, 0), Vector3(2.2, 1.24, 1.1), ARMY, true)
	bx(r, gn + Vector3(-.6, .8, .56), Vector3(.7, .5, .02), "#2a2e2a")
	pipe(r, gn + Vector3(.8, 1.24, 0), gn + Vector3(.8, 1.9, 0), .06, "#2a2a28", 8)
	var gg := glow_piece(r, gn + Vector3(-.75, .95, .575), Vector3(.05, .05, .02), Color(1.0, .2, .1), 2.0)
	lamp_light(null, 0.0, 5, "", gg, 2.0)
	for k in 3: bx(r, gn + Vector3(1.5 + k * .38, .23, .3), Vector3(.18, .46, .34), ARMY if k != 1 else "#7a2a1a", true)
	hum(r, gn + Vector3.UP * .8, "res://assets/audio/nichols/fridge_hum.ogg", -10.0, 7.0)
	# The booth: lit inside, its windows toward the gate, its door kicked in, blood out of it.
	var bo := Vector3(104.2, 0, 1106.2)
	span(r, bo + Vector3(-1.6, 0, -1.4), bo + Vector3(1.6, 2.6, 1.4), "painted_plaster_wall|#d8d4c4", true)
	span(r, bo + Vector3(-1.8, 2.6, -1.6), bo + Vector3(1.8, 2.78, 1.6), "#5a5e58")
	# (Its windows: dirty glass over the lit inside, the blinds half down, a crack.)
	bx(r, bo + Vector3(-1.61, 1.55, 0), Vector3(.02, .9, 1.8), "glow#c8a878*0.16")
	bx(r, bo + Vector3(0, 1.55, -1.41), Vector3(2.0, .9, .02), "glow#c8a878*0.16")
	for k in 5:
		bx(r, bo + Vector3(-1.63, 1.95 - k * .09, 0), Vector3(.02, .05, 1.8), "#3a3630")
		bx(r, bo + Vector3(0, 1.95 - k * .09, -1.43), Vector3(2.0, .05, .02), "#3a3630")
	bx(r, bo + Vector3(-1.64, 1.55, 0), Vector3(.03, .96, .05), "#2a2a28")
	bx(r, bo + Vector3(0, 1.55, -1.44), Vector3(.05, .96, .03), "#2a2a28")
	bx(r, bo + Vector3(.4, 1.45, -1.445), Vector3(.9, .015, .01), "#e8e4dc", false, Basis(Vector3.BACK, .5))
	bx(r, bo + Vector3(.6, 1.0, 1.42), Vector3(.9, 2.0, .04), "#1a1a18")
	bx(r, bo + Vector3(1.2, 1.0, 1.75), Vector3(.86, 1.96, .05), "dark_wooden_planks|#5a6a4a", true, Basis(Vector3.UP, -1.2))
	var bl := omni(r, bo + Vector3(0, 2.0, -2.0), Color(1.0, .86, .6), .9, 6.0)
	lamp_light(bl, .9, 2, "", null, 0.0)
	stain(r, "drag_a", bo + Vector3(.4, 0, 2.6), PI * .5, 2.2, .9)
	smear(r, "smear_wall", bo + Vector3(1.0, 1.0, 1.44), Vector3(0, 0, 1), 1.0, .7)
	# The army's trucks: one where it was parked, one burnt out against the sandbags.
	road_car(r, "truck", Vector3(118.4, 0, 1108.4), PI * .5 + .08, false, ARMY)
	road_car(r, "truck_wreck", Vector3(72.0, 0, 1106.8), -PI * .5 + .25, true)
	# The tent: its canvas over the frame, a lamp inside, crates by it.
	var tn := Vector3(127.0, 0, 1107.6)
	span(r, tn + Vector3(-3.0, 0, -2.6), tn + Vector3(3.0, 2.0, 2.6), "#262a22", true)
	# (0.76: its canvas solid: up on the frame a body stood inside the roof.)
	for sd: float in [-1.0, 1.0]: bx(r, tn + Vector3(0, 2.55, sd * 1.4), Vector3(6.3, .06, 3.1), "#5a6448", true, Basis(Vector3.RIGHT, sd * .62))
	bx(r, tn + Vector3(-3.02, 1.2, 0), Vector3(.03, 2.4, 5.0), "#5a6448")
	bx(r, tn + Vector3(3.02, 1.2, 0), Vector3(.03, 2.4, 5.0), "#5a6448")
	bx(r, tn + Vector3(-3.06, 1.0, 1.0), Vector3(.02, 2.0, 1.6), "#0e100c")
	var tl := omni(r, tn + Vector3(-3.6, 1.6, 1.0), Color(1.0, .82, .55), .5, 4.0)
	lamp_light(tl, .5, 1, "", null, 0.0)
	for k in 5: bx(r, tn + Vector3(-4.0 + (k % 3) * .7, .25 + int(k / 3) * .5, -2.0 + (k % 2) * .4), Vector3(.6, .5, .4), ARMY if k % 2 == 0 else "#5a5a3a", true)
	# The dead are figures (outer_street.gd DEAD); their blood here, the casings, a helmet or two.
	for k in 70: bx(r, Vector3(rng.randf_range(84.0, 104.0), .012, rng.randf_range(1101.5, 1111.0)), Vector3(.02, .02, .06), "#b8962a", false, Basis(Vector3.UP, rng.randf() * TAU))
	for at: Vector3 in [Vector3(86.2, 0, 1104.6), Vector3(96.0, 0, 1104.0), Vector3(105.0, 0, 1109.6), Vector3(92.4, 0, 1110.6)]:
		stain(r, "pool_big", at, rng.randf() * TAU, 1.8, 1.4)
	drag(r, Vector3(96.0, 0, 1104.0), Vector3(92.2, 0, 1111.2))
	for at: Vector3 in [Vector3(88.2, .14, 1106.8), Vector3(99.6, .14, 1110.4)]:
		cyl(r, at, .16, .16, ARMY, Basis(Vector3.RIGHT, rng.randf_range(-.4, .4)), 10)
	# Loose coils dragged across the road either side of the checkpoint, left open.
	wire_coil(r, Vector3(66.0, .35, 1104.0), Vector3(66.0, .35, 1109.0), .35)
	wire_coil(r, Vector3(134.0, .35, 1108.0), Vector3(134.0, .35, 1112.6), .35)

## The fronts across the riverfront road: shophouses shut, the blocks behind them; the side street north between them
## (toward the hospital) under a fallen front.
func _bank_fronts(r: int) -> void:
	for seg: Array in [[20.0, 56.0], [66.0, 168.0]]:
		var x: float = seg[0]
		var x1: float = seg[1]
		while x < x1 - .5:
			var w := rng.randf_range(7.0, 10.5)
			if x1 - (x + w) < 5.0: w = x1 - x
			shophouse(r, Vector3(x + w * .5, .15, 1118.0), Vector3(0, 0, -1), w, 10.0, rng.randi_range(2, 4), [0, 0, 1, 2, 3][rng.randi() % 5])
			x += w
	# The side street: walled by the blocks either side, shut by the front that came down across it.
	span(r, Vector3(56.0, -.1, 1113.0), Vector3(66.0, 0, 1146.0), ROAD, true)
	block_bld(r, Vector3(44.0, 0, 1128.0), Vector3(56.0, 13.0, 1148.0), "e")
	block_bld(r, Vector3(66.0, 0, 1128.0), Vector3(80.0, 16.0, 1148.0), "w")
	heap(r, Vector3(55.8, 0, 1136.0), Vector3(66.2, 6.2, 1144.0), 30)
	# (0.76: the fallen front solid: its foot stands out from the heap and was walked through.)
	bx(r, Vector3(61.0, 3.0, 1134.6), Vector3(10.0, 6.4, .4), WALL_IDS[4], true, Basis(Vector3.RIGHT, .5))
	road_car(r, "van_wreck", Vector3(60.2, 0, 1130.4), 2.9, false, "#d8d6d0", Vector3(0, 0, 1.5))
	street_lamp(r, Vector3(56.6, 0, 1124.0), Vector3(1, 0, 0), -1)
	stain(r, "drag_a", Vector3(61.0, 0, 1122.0), PI, 3.0, 1.0)
	# The blocks behind the fronts: taller, a few windows lit (the city seen from the bridge).
	var bx0 := 14.0
	while bx0 < 172.0:
		var bw := rng.randf_range(10.0, 16.0)
		if bx0 + bw > 44.0 and bx0 < 80.0:
			bx0 = 80.0
			continue
		block_bld(r, Vector3(bx0, 0, 1128.0), Vector3(bx0 + bw - .4, rng.randf_range(10.0, 22.0), 1146.0), "s", false)
		bx0 += bw
