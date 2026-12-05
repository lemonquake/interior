extends Node3D
## Survive the Night and its PvP (0.92, every game): what the built pieces do when they are struck, when they break and
## when they go up. Owned by build.gd (`fx`), driven by its `redraw` every frame.
##
## - Struck (`hit`): the piece jolts away from the blow and settles (its drawn instances moved in their MultiMesh: no
##   node), and what it is made of flies off where it was hit: splinters and wood dust, stone chips and grit, sparks off
##   steel, sand out of the bags; each its own knock. An iron wall the infected cannot break rings and throws sparks.
## - Broken (`fall`): the piece is drawn falling away from what broke it (a wall tips over on its foot, what stood
##   higher drops, a low one slumps), lands with a thump and a burst, then sinks out of sight; planks, stones, plates or
##   bags thrown out of it tumble, bounce and settle (a pool of each, one MultiMesh); a cloud of dust rolls out where
##   it stood and hangs a few seconds.
## - Put up (`pop`): the piece rises into place with a little overshoot, a ring of dust at its foot and a thump.
##
## The particles are gun_fx.gd's (pooled, every mode's); the sounds go on its voices too.

const WALLS := ["wall", "half", "corner", "low", "reinforced", "slotted", "palisade", "stone", "iron", "sandbag", "gate_l", "gate_r"]
## What each piece is made of: [debris thrown, second debris, dust colour, chip colour, sparks].
const STUFF := {
	"wood": [["plank", "splinter"], Color(.5, .42, .32), Color(.46, .34, .2), 1],
	"log": [["log", "splinter"], Color(.46, .38, .28), Color(.42, .3, .18), 0],
	"stone": [["stone", "grit"], Color(.62, .6, .56), Color(.52, .5, .46), 4],
	"metal": [["sheet", "splinter"], Color(.48, .47, .46), Color(.38, .34, .3), 16],
	"bag": [["bag", "grit"], Color(.66, .58, .42), Color(.6, .5, .34), 0],
}
const STUFF_OF := {"palisade": "log", "stone": "stone", "iron": "metal", "reinforced": "metal", "sentry": "metal",
	"floodlight": "metal", "sandbag": "bag"}
const BLOW_SOUNDS := {
	"wood": ["res://assets/audio/siege/bang_a.ogg", "res://assets/audio/siege/bang_b.ogg", "res://assets/audio/siege/bang_c.ogg", "res://assets/audio/siege/bang_d.ogg"],
	"log": ["res://assets/audio/siege/bang_b.ogg", "res://assets/audio/siege/bang_d.ogg"],
	"stone": ["hit_stone_1", "hit_stone_2", "hit_stone_3", "hit_stone_4"],
	"metal": ["res://assets/audio/sfx/impactMetal_heavy_000.ogg", "res://assets/audio/sfx/impactMetal_heavy_001.ogg", "res://assets/audio/sfx/impactMetal_heavy_002.ogg"],
	"bag": ["hit_cloth_1", "hit_cloth_2", "hit_cloth_3", "hit_cloth_4"],
}
const BREAK_SOUNDS := {
	"wood": ["hit_wood_1", "hit_wood_2", "hit_wood_3", "hit_wood_4"],
	"log": ["hit_wood_2", "hit_wood_3", "hit_wood_4"],
	"stone": ["hit_stone_1", "hit_stone_2", "hit_stone_3", "hit_stone_4"],
	"metal": ["hit_metal_1", "hit_metal_2", "hit_metal_3", "res://assets/audio/sfx/impactPlate_medium_000.ogg"],
	"bag": ["hit_dirt_1", "hit_dirt_2", "hit_cloth_1", "hit_cloth_3"],
}
const THUDS := ["res://assets/audio/zombies/thud_1.ogg", "res://assets/audio/zombies/thud_2.ogg", "res://assets/audio/zombies/thud_3.ogg"]
const MAX_FALLING := 10
const DEBRIS_N := 56
const DEBRIS_N_PHONE := 24
const GRAVITY := 9.8

var st
var main: Node
var mobile := false
var hits := 0                       # (tests, the Stats page) blows shown, pieces seen fall, pieces seen go up
var falls := 0
var pops := 0
var _anims := {}                    # id -> {kind, t, dur, amp, side, axis}
var _falling: Array = []            # {node, t, kind, side, stuff, drop, rest, landed, land_t, sink, base, length}
var _holders: Array[Node3D] = []    # spare fall holders
var _debris := {}                   # kind -> {mm, live: Array, next}
var _later: Array = []              # [when, key, at, db, pitch] sounds a moment later

func setup(structures) -> void:
	st = structures
	name = "BuildFx"
	var owner_node = st.get_parent()
	if owner_node != null and owner_node.get("session") != null: main = owner_node.session.main
	mobile = main != null and bool(main.get("mobile"))
	# (Moved every drawn frame, not every physics step: no physics interpolation, for the falling pieces either.)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_make_debris()

func _gfx() -> InteriorGunFx:
	return InteriorGunFx.of(main) if main != null else null

static func stuff_of(t: String) -> String:
	return str(STUFF_OF.get(t, "wood"))

# ---------------------------------------------------------------- struck

## Piece `id` struck at `at` (world; INF: its middle) by something at `from`, `force` about 1 for an infected's blow.
## `held`: nothing came off (an iron wall and an infected): it rings.
func hit(id: int, at: Vector3, from: Vector3, force := 1.0, held := false) -> void:
	var p: Dictionary = st.pieces.get(id, {})
	if p.is_empty(): return
	hits += 1
	var t := str(p.t)
	var xf: Transform3D = st.transform_of(p)
	var face: Vector3 = xf.basis.z
	var src := from if from.is_finite() else (at if at.is_finite() else xf.origin + face)
	var side := 1.0 if (src - xf.origin).dot(face) >= 0.0 else -1.0
	# The jolt: away from the blow (an iron wall hardly moves, a low one less).
	var amp := clampf(.035 * force, .012, .1)
	if t == "iron": amp *= .3
	elif t in ["low", "sandbag", "stone"]: amp *= .5
	if not t in WALLS: amp *= .6
	_anims[id] = {"kind": "shake", "t": 0.0, "dur": .5, "amp": amp, "side": -side, "axis": Vector3.RIGHT if t in WALLS or t == "ladder" else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()}
	# Where it was struck: on its face toward the blow.
	var point := at
	if not point.is_finite() or point.distance_to(xf.origin) > 3.0:
		point = xf.origin + Vector3.UP * randf_range(.9, 1.6)
	if t in WALLS:
		var local: Vector3 = xf.affine_inverse() * point
		var th := float(st.PIECES[t].get("thick", st.THICK))
		local.z = side * (th * .5 + .02)
		local.y = clampf(local.y, .25, (1.0 if bool(st.PIECES[t].get("low", false)) else st.H) - .2)
		local.x = clampf(local.x, -st.W * .45, st.W * .45)
		point = xf * local
	var normal := (face * side).normalized() if t in WALLS else (src - point).normalized()
	_burst(stuff_of(t), point, normal, force, held)

## What a blow throws off a stuff at `p` (out along `n`), and its sound.
func _burst(stuff: String, p: Vector3, n: Vector3, force: float, held: bool) -> void:
	var fx := _gfx()
	if fx == null: return
	var spec: Array = STUFF[stuff]
	var k := (.5 if mobile else 1.0) * clampf(force, .5, 2.5)
	var chip: Color = spec[2]
	var dust: Color = spec[1]
	# Chips and splinters.
	for i in int(10 * k):
		var shade := randf_range(.65, 1.2)
		fx.puff(true, p, InteriorGunFx._cone(n, .9) * randf_range(1.2, 4.5) + Vector3.UP * randf_range(.5, 2.0), 9.8, .35, randf_range(.018, .05) * (1.4 if stuff == "log" else 1.0), .012, randf_range(.5, 1.0), Color(chip.r * shade, chip.g * shade, chip.b * shade), 1.0, 4.0, 1.0, .02 if stuff in ["wood", "log"] else 0.0, randf_range(-14, 14))
	# Dust out of it, then hanging.
	for i in maxi(1, int(4 * k)):
		fx.puff(true, p + n * .05, InteriorGunFx._cone(n, .7) * randf_range(.5, 1.8) + Vector3.UP * .2, -.08, 2.6, .12, randf_range(.6, 1.1) * clampf(force, .7, 1.6), randf_range(1.0, 2.2), dust, .42, 3.0, 1.0, 0.0, randf_range(-.6, .6))
	# Sparks off steel (a shower when it holds).
	var sparks := int(float(spec[3]) * k * (2.2 if held else 1.0))
	for i in sparks:
		fx.puff(false, p, InteriorGunFx._cone(n, 1.0) * randf_range(2.5, 9.0), 9.8, .7, .012, .006, randf_range(.2, .6), Color(1.0, randf_range(.55, .85), .3), 1.0, 2.0, 3.5, .02)
	if sparks > 0 and fx.night > .15:
		fx._burst(p + n * .2, (2.0 if held else 1.2) * fx.night, .05)
	var list: Array = BLOW_SOUNDS[stuff]
	fx.sound(str(list[randi() % list.size()]), p, -2.0 + minf(force - 1.0, 1.0) * 4.0, 6.0, 90.0, randf_range(.85, 1.05) * (.8 if force > 2.0 else 1.0))
	if held: fx.sound("ricochet_%d" % (1 + randi() % 4), p, -10.0, 5.0, 60.0, randf_range(.8, 1.1))

# ---------------------------------------------------------------- put up

func pop(id: int) -> void:
	var p: Dictionary = st.pieces.get(id, {})
	if p.is_empty(): return
	pops += 1
	_anims[id] = {"kind": "pop", "t": 0.0, "dur": .34, "amp": 1.0, "side": 1.0, "axis": Vector3.RIGHT}
	var fx := _gfx()
	if fx == null: return
	var xf: Transform3D = st.transform_of(p)
	var t := str(p.t)
	var spec: Array = STUFF[stuff_of(t)]
	var foot := xf.origin + Vector3.UP * .06
	var along: Vector3 = xf.basis.x
	var long: float = st.W * (.5 if t in ["half", "gate_l", "gate_r"] else 1.0) if t in WALLS else 1.2
	# A ring of dust out from its foot (along a wall's length, round anything else).
	var n := 6 if mobile else 12
	for i in n:
		var a := TAU * float(i) / n + randf_range(-.2, .2)
		var out := Vector3(cos(a), 0, sin(a))
		var at: Vector3 = foot + (along * randf_range(-.5, .5) * long if t in WALLS else out * .4)
		fx.puff(true, at, out * randf_range(1.2, 2.4) + Vector3.UP * .25, -.05, 3.2, .18, randf_range(.55, .95), randf_range(.8, 1.4), Color(.5, .44, .36), .38, 3.0, 1.0, 0.0, randf_range(-.8, .8))
	for i in (3 if mobile else 6):
		var c: Color = spec[2]
		fx.puff(true, foot + along * randf_range(-.5, .5) * long, Vector3(randf_range(-1, 1), randf_range(1.5, 3.0), randf_range(-1, 1)), 9.8, .3, .03, .012, randf_range(.4, .7), c, 1.0, 4.0, 1.0, 0.0, randf_range(-10, 10))
	fx.sound(str(THUDS[randi() % THUDS.size()]), foot, -7.0, 5.0, 50.0, randf_range(1.05, 1.25))

# ---------------------------------------------------------------- broken

## Piece `p` (a copy: it is being taken out) broken, `from` what broke it (INF: it fell with what held it).
## `quiet`: taken down by a player (a puff of dust and it is gone).
func fall(id: int, p: Dictionary, from: Vector3, quiet := false) -> void:
	if p.is_empty() or not st.PIECES.has(str(p.get("t", ""))): return
	falls += 1
	var t := str(p.t)
	var stuff := stuff_of(t)
	var xf: Transform3D = st.transform_of(p)
	var face: Vector3 = xf.basis.z
	var side := (-1.0 if (from - xf.origin).dot(face) >= 0.0 else 1.0) if from.is_finite() else (1.0 if randf() < .5 else -1.0)
	var fx := _gfx()
	var box: AABB = st._box_of(p, xf)
	var mid := box.get_center()
	if quiet:
		_dust(stuff, mid, box, 4 if mobile else 8, .7)
		if fx != null: fx.sound(str(THUDS[randi() % THUDS.size()]), mid, -10.0, 5.0, 40.0, 1.2)
		return
	# What is drawn falls (up to MAX_FALLING at once; past that the dust and the debris are enough).
	var holder: Node3D = null
	if _falling.size() < MAX_FALLING:
		holder = _holders.pop_back() if not _holders.is_empty() else null
		if holder == null:
			holder = Node3D.new()
			holder.name = "Falling"
			add_child(holder)
		for c in holder.get_children(): c.queue_free()
		holder.visible = true
		holder.global_transform = xf
		var inv := xf.affine_inverse()
		var state := 2
		for d: Array in st.draws(p):
			var mesh: Mesh = st.meshes.get("%s|%d" % [d[0], state], st.meshes.get("%s|0" % d[0]))
			if mesh == null: continue
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.transform = inv * (d[1] as Transform3D)
			mi.set_meta("no_range", true)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			holder.add_child(mi)
		var tall := t in WALLS and not bool(st.PIECES[t].get("low", false))
		var kind := "tip" if tall or t in ["ladder", "floodlight", "sentry"] else ("slump" if t in WALLS else "drop")
		var thick := float(st.PIECES[t].get("thick", st.THICK))
		var land_at: Vector3 = xf.origin + face * side * (st.H * .55 if kind == "tip" else 0.0)
		var rest := _ground_y(land_at, xf.origin.y)
		_falling.append({"node": holder, "t": 0.0, "kind": kind, "side": side, "stuff": stuff, "drop": maxf(xf.origin.y - rest, 0.0),
			"landed": false, "land_t": 0.0, "base": xf, "pivot": Vector3(0, 0, side * thick * .5), "spin": Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized(),
			"long": st.W if t in WALLS else 1.0, "box": box, "tilt": randf_range(.25, .5)})
	# Out of it at once: debris and dust where it stood, the crack of it going.
	var debris: Array = STUFF[stuff][0]
	var big := 1.0 if t in WALLS or t in ["stairs", "floor", "support"] else .6
	var n_big := int((8 if mobile else 14) * big)
	for i in n_big:
		var at := box.position + Vector3(randf(), randf(), randf()) * box.size
		var away := Vector3(randf_range(-1, 1), randf_range(.4, 1.4), randf_range(-1, 1))
		away += face * side * randf_range(.3, 1.2)
		_throw(str(debris[0]) if i % 3 != 2 else str(debris[1]), at, away.normalized() * randf_range(2.0, 6.0) * (1.2 if from.is_finite() else .7))
	_dust(stuff, mid, box, 7 if mobile else 16, 1.0)
	if fx == null: return
	var list: Array = BREAK_SOUNDS[stuff]
	fx.sound("blast_%d" % (1 + randi() % 2), mid, -6.0, 8.0, 140.0, randf_range(.45, .6))
	for k in 4:
		_later.append([fx.now + k * randf_range(.06, .14), str(list[randi() % list.size()]), mid + Vector3(randf_range(-1, 1), randf_range(0, 1.5), randf_range(-1, 1)), -1.0 - k * 1.5, randf_range(.7, .95)])
	if stuff in ["wood", "log"]:
		var bl: Array = BLOW_SOUNDS.wood
		fx.sound(str(bl[randi() % bl.size()]), mid, 0.0, 7.0, 110.0, randf_range(.62, .75))

## A cloud of dust where a piece stood (`box`), hanging a few seconds; `k` its weight.
func _dust(stuff: String, mid: Vector3, box: AABB, n: int, k: float) -> void:
	var fx := _gfx()
	if fx == null: return
	var dust: Color = STUFF[stuff][1]
	for i in n:
		var at := box.position + Vector3(randf(), randf_range(0.0, .7), randf()) * box.size
		at.y = minf(at.y, mid.y + .8)
		var out := Vector3(at.x - mid.x, 0, at.z - mid.z).normalized() if Vector2(at.x - mid.x, at.z - mid.z).length() > .05 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		fx.puff(true, at, out * randf_range(.6, 2.2) * k + Vector3.UP * randf_range(.15, .6), -.06, 1.1, randf_range(.35, .6), randf_range(2.0, 3.4) * k, randf_range(3.2, 5.6), dust.lerp(Color(.42, .4, .38), randf() * .3), .4, 3.0, 1.0, 0.0, randf_range(-.4, .4))

func _ground_y(at: Vector3, fallback: float) -> float:
	if st.forest != null and st.forest.has_method("height_at"): return float(st.forest.height_at(at))
	return fallback

# ---------------------------------------------------------------- debris (a pool of each, drawn by one MultiMesh)

func _make_debris() -> void:
	var cap := DEBRIS_N_PHONE if mobile else DEBRIS_N
	var specs := {
		"plank": [_box(Vector3(.62, .045, .13)), "plank"],
		"splinter": [_box(Vector3(.26, .035, .05)), "dark"],
		"log": [_log(), "log"],
		"stone": [_box(Vector3(.24, .16, .2)), "stone"],
		"grit": [_box(Vector3(.1, .07, .09)), "mortar"],
		"sheet": [_box(Vector3(.46, .02, .32)), "iron"],
		"bag": [_box(Vector3(.44, .17, .27)), "bag"],
	}
	for k: String in specs:
		var mesh: Mesh = specs[k][0]
		mesh.surface_set_material(0, st.mats.get(specs[k][1]))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = cap
		mm.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(40000, 4000, 40000))
		var gone := Transform3D(Basis().scaled(Vector3.ONE * .0001), Vector3(0, -5000, 0))
		for i in cap: mm.set_instance_transform(i, gone)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Debris " + k
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta("no_range", true)
		add_child(mmi)
		_debris[k] = {"mm": mm, "live": [], "next": 0, "cap": cap}

func _box(size: Vector3) -> ArrayMesh:
	var b := BoxMesh.new()
	b.size = size
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.get_mesh_arrays())
	return m

func _log() -> ArrayMesh:
	var c := CylinderMesh.new()
	c.top_radius = .12
	c.bottom_radius = .13
	c.height = .85
	c.radial_segments = 7
	c.rings = 1
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c.get_mesh_arrays())
	return m

## One piece of debris of `kind` thrown from `at` at `vel`: it tumbles, lands on the ground, bounces once, rests, sinks.
func _throw(kind: String, at: Vector3, vel: Vector3) -> void:
	var d: Dictionary = _debris.get(kind, {})
	if d.is_empty(): return
	var live: Array = d.live
	var slot := int(d.next)
	d.next = (slot + 1) % int(d.cap)
	for c: Array in live:
		if int(c[0]) == slot:
			live.erase(c)
			break
	var rest := _ground_y(at, at.y - 2.0)
	var b := Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))
	# [slot, pos, vel, basis, spin axis, spin rate, age, life, rest y, bounced, resting]
	live.append([slot, at, vel, b, Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf_range(5.0, 14.0), 0.0, randf_range(3.5, 5.5), rest, false, false])

func _debris_frame(delta: float) -> void:
	for kind: String in _debris:
		var d: Dictionary = _debris[kind]
		var live: Array = d.live
		if live.is_empty(): continue
		var mm: MultiMesh = d.mm
		for i in range(live.size() - 1, -1, -1):
			var c: Array = live[i]
			c[6] = float(c[6]) + delta
			var pos: Vector3 = c[1]
			var vel: Vector3 = c[2]
			var b: Basis = c[3]
			var rest := float(c[8])
			if float(c[6]) >= float(c[7]):
				mm.set_instance_transform(int(c[0]), Transform3D(Basis().scaled(Vector3.ONE * .0001), Vector3(0, -5000, 0)))
				live.remove_at(i)
				continue
			if not bool(c[10]):
				vel.y -= GRAVITY * delta
				pos += vel * delta
				b = b.rotated(c[4], float(c[5]) * delta).orthonormalized()
				if pos.y <= rest + .04:
					pos.y = rest + .04
					if not bool(c[9]) and vel.y < -1.5:
						c[9] = true
						vel = Vector3(vel.x * .45, -vel.y * .3, vel.z * .45)
						c[5] = float(c[5]) * .4
					else:
						c[10] = true
						# (Lying down: flattened onto its widest face.)
						b = Basis(Vector3.UP, b.get_euler().y)
			else:
				# Its last second: into the ground.
				var left := float(c[7]) - float(c[6])
				if left < 1.0: pos.y = rest + .04 - (1.0 - left) * .3
			c[1] = pos
			c[2] = vel
			c[3] = b
			mm.set_instance_transform(int(c[0]), Transform3D(b, pos))

# ---------------------------------------------------------------- every frame

## (build.gd `redraw`) the batches were drawn again: whatever is in motion is put where it is now on the next frame.
func redrawn() -> void:
	pass

func frame(delta: float) -> void:
	if delta <= 0.0: return
	_anims_frame(delta)
	_fall_frame(delta)
	_debris_frame(delta)
	if not _later.is_empty():
		var fx := _gfx()
		if fx == null:
			_later.clear()
			return
		for i in range(_later.size() - 1, -1, -1):
			var e: Array = _later[i]
			if fx.now < float(e[0]): continue
			_later.remove_at(i)
			fx.sound(str(e[1]), e[2], float(e[3]), 6.0, 100.0, float(e[4]))

func _anims_frame(delta: float) -> void:
	if _anims.is_empty(): return
	for id in _anims.keys():
		var a: Dictionary = _anims[id]
		a.t = float(a.t) + delta
		var p: Dictionary = st.pieces.get(id, {})
		if p.is_empty():
			_anims.erase(id)
			continue
		var done := float(a.t) >= float(a.dur)
		var local := Transform3D.IDENTITY
		if not done:
			var k := float(a.t)
			if str(a.kind) == "shake":
				var w := float(a.amp) * sin(k * 34.0) * exp(-k * 8.5)
				var jig := float(a.amp) * .25 * sin(k * 53.0) * exp(-k * 10.0)
				local = Transform3D(Basis(a.axis, w * float(a.side)), Vector3(jig, 0, 0))
			else:
				# Up out of the ground, a little past, back.
				var f := k / float(a.dur)
				var sy := .2 + .86 * (1.0 - pow(1.0 - minf(f / .62, 1.0), 3.0))
				if f > .62: sy = lerpf(1.06, 1.0, (f - .62) / .38)
				var sx := lerpf(.94, 1.0, minf(f * 1.6, 1.0))
				local = Transform3D(Basis.from_scale(Vector3(sx, sy, sx)), Vector3.ZERO)
		var piece: Transform3D = st.transform_of(p)
		var inv := piece.affine_inverse()
		for e: Array in st.instances_of(id):
			var base: Transform3D = e[2]
			(e[0] as MultiMesh).set_instance_transform(int(e[1]), base if done else piece * local * inv * base)
		if done: _anims.erase(id)

func _fall_frame(delta: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		var f: Dictionary = _falling[i]
		f.t = float(f.t) + delta
		var t := float(f.t)
		var node: Node3D = f.node
		var base: Transform3D = f.base
		var local := Transform3D.IDENTITY
		var drop := 0.0
		var sink := 0.0
		var landed := bool(f.landed)
		match str(f.kind):
			"tip":
				var th := minf(.5 * 7.5 * t * t, PI * .5 - .04)
				var piv: Vector3 = f.pivot
				local = Transform3D(Basis.IDENTITY, piv) * Transform3D(Basis(Vector3.RIGHT, th * float(f.side)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -piv)
				if th > .5:
					var t0 := sqrt(2.0 * .5 / 7.5)
					drop = minf(float(f.drop), .5 * GRAVITY * pow(t - t0, 2.0))
				if not landed and th >= PI * .5 - .05 and drop >= float(f.drop) - .01: landed = true
			"slump":
				var s := maxf(1.0 - t * 2.2, .3)
				local = Transform3D(Basis.from_scale(Vector3(1.0 + (1.0 - s) * .25, s, 1.0 + (1.0 - s) * .6)), Vector3.ZERO)
				drop = minf(float(f.drop), .5 * GRAVITY * t * t)
				if not landed and s <= .31 and drop >= float(f.drop) - .01: landed = true
			_:
				drop = minf(float(f.drop), .5 * GRAVITY * t * t)
				var tilt := minf(t * 1.8, 1.0) * float(f.tilt)
				local = Transform3D(Basis(f.spin, tilt), Vector3.ZERO)
				if not landed and drop >= float(f.drop) - .01 and t > .35: landed = true
		if landed and not bool(f.landed):
			f.landed = true
			f.land_t = t
			_landed(f)
		if landed:
			sink = maxf(t - float(f.land_t) - .7, 0.0) * .8
		node.global_transform = Transform3D(Basis.IDENTITY, Vector3.DOWN * (drop + sink)) * base * local
		if sink > 2.4 or t > 6.0:
			node.visible = false
			for c in node.get_children(): c.queue_free()
			_holders.append(node)
			_falling.remove_at(i)

## A falling piece hits the ground: a thump, a burst of dust along it, a few more pieces off it.
func _landed(f: Dictionary) -> void:
	var fx := _gfx()
	var base: Transform3D = f.base
	var side := float(f.side)
	var along: Vector3 = base.basis.x
	var lie: Vector3 = base.origin + Vector3.DOWN * float(f.drop) + base.basis.z * side * (st.H * .5 if str(f.kind) == "tip" else 0.0)
	lie.y = _ground_y(lie, lie.y) + .15
	var stuff := str(f.stuff)
	var n := 5 if mobile else 10
	var dust: Color = STUFF[stuff][1]
	if fx != null:
		for i in n:
			var at := lie + along * randf_range(-.5, .5) * float(f.long)
			fx.puff(true, at, Vector3(randf_range(-1, 1), .15, randf_range(-1, 1)).normalized() * randf_range(1.0, 2.6), -.04, 1.4, .4, randf_range(1.8, 3.2), randf_range(2.6, 4.4), dust, .38, 3.0, 1.0, 0.0, randf_range(-.4, .4))
		fx.sound(str(THUDS[randi() % THUDS.size()]), lie, 0.0, 7.0, 90.0, randf_range(.55, .7))
	var debris: Array = STUFF[stuff][0]
	for i in (3 if mobile else 6):
		_throw(str(debris[i % 2]), lie + along * randf_range(-.5, .5) * float(f.long) + Vector3.UP * .2, Vector3(randf_range(-2, 2), randf_range(1.0, 3.0), randf_range(-2, 2)))

## (phones, behind the loading screen) one of each debris drawn once, so their looks are ready.
func warm(at: Vector3) -> void:
	for k: String in _debris:
		_throw(k, at + Vector3.UP * .5, Vector3.UP)
		var live: Array = _debris[k].live
		if not live.is_empty(): live[-1][8] = at.y      # (it lands on the warm view's floor, not the forest's)
