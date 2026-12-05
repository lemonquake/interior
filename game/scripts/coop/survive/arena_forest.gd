extends "res://scripts/coop/survive/forest.gd"
## Survive the Night PvP (0.88): the arena. The same forest kit as Survive's, laid out for two sides: a level clearing
## with a cabin to the north and one to the south (252 m apart), three ways between them (down the middle through the
## wrecked convoy, and over a ridge on each flank under a hunter's lookout) and one across, with groves, glades and cover
## between. Everything stands the same seen from either base (turned half round about the middle): the land, the trails,
## the landmarks and the cover; only the single trees differ.

const BASES := [Vector2(0, -126), Vector2(0, 126)]
const RIDGE := 118.0
var loot_spots: Array = []      # [Vector3 world, tier 0..2]
var nav_blocks: Array = []      # [Vector2 local, radius]: nothing walks through these
var overlooks: Array = []       # [Vector2 local, side that is nearer or -1]: where a rifle sees far
const VEH := "res://assets/models/vehicles/"
const FIELDS := "res://assets/models/fields/"

func setup(seed_in: int) -> void:
	BOUND_R = 206.0
	PLAY_R = 201.0
	HALF = 330.0
	STREAM_R = 205.0
	DROP_R = 250.0
	TG = 700
	super.setup(seed_in)

func open_dist(p: Vector2) -> float: return minf(p.distance_to(BASES[0]), p.distance_to(BASES[1]))

func height(x: float, z: float) -> float:
	var r := open_dist(Vector2(x, z))
	if r <= CLEAR_R: return 0.0
	var roll := (noise.get_noise_2d(x, z) + noise.get_noise_2d(-x, -z)) * 3.4 + (detail.get_noise_2d(x, z) + detail.get_noise_2d(-x, -z)) * .22
	roll = absf(roll) * .7 + roll * .3
	var ridge := 5.2 * exp(-pow((absf(x) - RIDGE) / 30.0, 2.0)) * smoothstep(150.0, 60.0, absf(z))
	var dip := -1.8 * exp(-(x * x + z * z) / (46.0 * 46.0))
	return (roll + ridge + dip) * smoothstep(CLEAR_R, BLEND_R, r)

func tree_share(p: Vector2, _b: float) -> float:
	var g := (biome.get_noise_2d(p.x * .7, p.y * .7) + biome.get_noise_2d(-p.x * .7, -p.y * .7)) * .5
	var share := lerpf(.12, .56, smoothstep(-.22, .3, g))
	var td := trail_dist(p)
	if td < 9.0: share *= lerpf(.25, 1.0, smoothstep(3.0, 9.0, td))
	if p.length() < 34.0: share *= smoothstep(24.0, 34.0, p.length())
	return share

func _plan_trails() -> void:
	for k in 8: approaches.append(TAU * k / 8.0)
	var mid := PackedVector2Array()
	for i in 43:
		var z := -84.0 + i * 4.0
		mid.append(Vector2(sin(z * .05) * 7.0, z))
	trails.append(mid)
	for s in [-1.0, 1.0]:
		var way := PackedVector2Array()
		var pts := [Vector2(-30, -92), Vector2(-72, -78), Vector2(-104, -44), Vector2(-RIDGE, 0), Vector2(-104, 44), Vector2(-72, 78), Vector2(-30, 92)]
		for i in pts.size() - 1:
			for n in 6: way.append((pts[i] as Vector2).lerp(pts[i + 1], n / 6.0) * Vector2(s, s))
		way.append((pts[-1] as Vector2) * Vector2(s, s))
		trails.append(way)
	ring = PackedVector2Array()
	for i in 60: ring.append(Vector2(-RIDGE + i * 4.0, sin(i * 4.0 * .04 - RIDGE * .04) * 5.0))
	landmarks = [{"name": "convoy", "at": Vector2.ZERO, "r": 19.0}]
	for s in [1.0, -1.0]:
		landmarks.append({"name": "lookout", "at": Vector2(-RIDGE - 6.0, 0) * s, "r": 8.0})
		landmarks.append({"name": "boulders", "at": Vector2(-56, -46) * s, "r": 10.0})
		landmarks.append({"name": "hut", "at": Vector2(58, -44) * s, "r": 9.0})
		landmarks.append({"name": "fallen", "at": Vector2(-60, 3) * s, "r": 9.0})
		landmarks.append({"name": "truck", "at": Vector2(22, -62) * s, "r": 8.0})

func _thing(path: String, at: Vector2, yaw: float, s: float, sink := 0.0, inset := .12, solid := true) -> void:
	var n := _model(path, at, yaw, s, sink)
	if n == null: return
	# (0.95: the rocks and logs stand on their own drawn shape, as the forest's do (forest.gd `_solid_prop`): a box round
	# a boulder's or a log's bounds let a body into its sides and stopped it in the air past its corners. The hut and
	# the wrecks keep their box.)
	var kind := path.get_file().get_basename()
	if solid and path.begins_with(FIELDS) and PROP_SOLID.has(kind): _solid_prop(n, "wood" if kind.contains("trunk") else "")
	elif solid: InteriorModelKit.fit_box(_solid, n, inset)
	if path.begins_with(VEH): _paint(n)
	for g in n.find_children("*", "GeometryInstance3D", true, false): (g as GeometryInstance3D).visibility_range_end = 190.0

## The convoy's paint: the vehicles' models come bare (slots by name); olive, rusted through, glass gone dark.
const SLOTS := {"paint": Color(.46, .44, .34), "paint2": Color(.3, .3, .24), "metal": Color(.42, .4, .36), "rust": Color(.5, .36, .26), "chrome": Color(.5, .5, .48),
	"rim": Color(.3, .26, .22), "trim": Color(.13, .13, .12), "dark": Color(.06, .06, .06), "rubber": Color(.05, .05, .05), "glass": Color(.05, .06, .07), "crack": Color(.5, .52, .52),
	"interior": Color(.2, .19, .17), "seat": Color(.17, .18, .16), "floor": Color(.14, .14, .13), "lamp_front": Color(.5, .48, .42), "lamp_rear": Color(.25, .07, .05),
	"lamp_amber": Color(.4, .24, .07), "yellow": Color(.45, .38, .14), "strap": Color(.4, .38, .33)}
var _veh_mats := {}
func _paint(n: Node3D) -> void:
	for g in n.find_children("*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var key: String = src.resource_name if src != null else ""
			if not SLOTS.has(key): continue
			if not _veh_mats.has(key):
				var m := StandardMaterial3D.new()
				m.albedo_color = SLOTS[key]
				m.roughness = .75
				if key in ["paint", "paint2", "metal", "rust", "chrome", "rim"]:
					m.albedo_texture = load("res://assets/outdoor/textures/rusty_metal_0%d/albedo.jpg" % (3 if key in ["rust", "rim"] else 2))
					m.albedo_color = (SLOTS[key] as Color).lightened(.35)
					m.uv1_triplanar = true
					m.uv1_scale = Vector3.ONE * .55
					m.metallic = .3
				elif key == "glass": m.roughness = .15
				_veh_mats[key] = m
			mi.set_surface_override_material(i, _veh_mats[key])

func _cover(at: Vector2, r: float) -> void: nav_blocks.append([at, r])

func _landmarks() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/outdoor/textures/weathered_planks/albedo.jpg")
	wood.uv1_triplanar = true
	wood.uv1_world_triplanar = true
	wood.uv1_scale = Vector3.ONE * .5
	wood.roughness = .9
	var bag := StandardMaterial3D.new()
	bag.albedo_texture = load("res://assets/outdoor/textures/rough_concrete/albedo.jpg")
	bag.albedo_color = Color(.82, .7, .5)
	bag.uv1_triplanar = true
	bag.uv1_scale = Vector3.ONE * 1.6
	bag.roughness = .95
	var bags := InteriorBoxKit.new()
	# The middle: a convoy that never got through. A bus across the way, trucks and cars behind and before it.
	_thing(VEH + "bus_shut.glb", Vector2(0, 0), 62.0, 1.0)
	_cover(Vector2(0, 0), 4.6)
	_cover(Vector2(2.6, -2.0), 2.6)
	_cover(Vector2(-2.6, 2.0), 2.6)
	for s in [1.0, -1.0]:
		var turn: float = 0.0 if s > 0 else 180.0
		_thing(VEH + "truck_wreck.glb", Vector2(-9.5, -9.0) * s, 24.0 + turn, 1.0)
		_cover(Vector2(-9.5, -9.0) * s, 3.4)
		_thing(VEH + "pickup_wreck.glb", Vector2(9.0, -10.5) * s, -38.0 + turn, 1.0)
		_cover(Vector2(9.0, -10.5) * s, 2.7)
		_thing(VEH + "sedan_wreck.glb", Vector2(15.0, 2.0) * s, 95.0 + turn, 1.0)
		_cover(Vector2(15.0, 2.0) * s, 2.6)
		for k in 3: _thing("res://assets/models/street/oil_drum.glb", Vector2(-4.0 + k * .9, -15.0 - (k % 2) * .5) * s, k * 40.0, 1.0)
		_cover(Vector2(-3.2, -15.2) * s, 1.6)
		for k in 2: _bags(bags, Vector2(-14.0 + k * 22.0, -18.0 + k * 2.0) * s, 12.0 - k * 30.0 + turn)
	for l: Dictionary in landmarks:
		var at: Vector2 = l.at
		var yaw := rad_to_deg(atan2(at.x, at.y))
		match str(l.name):
			"lookout": _lookout(at, wood)
			"hut":
				_thing(FIELDS + "bahay_kubo.glb", at, yaw + 180.0, 1.0, 0.0, .15)
				_cover(at, 3.6)
			"boulders":
				for i in 6:
					var q := at + Vector2(cos(i * 1.15), sin(i * 1.15)) * (2.2 + i * 1.15) * signf(-at.x)
					_thing(FIELDS + "boulder.glb", q, i * 47.0, 1.7 + .35 * ((i * 7) % 4), .25, .25)
					_cover(q, 2.0)
			"fallen":
				_thing(FIELDS + "dead_trunk_b.glb", at, yaw + 70.0, 4.0, 0.0, .3)
				_cover(at, 3.2)
				_thing(FIELDS + "root_cluster.glb", at + Vector2(6, -2) * signf(-at.x), yaw, 2.2, 0.0, .2, false)
			"truck":
				_thing(VEH + "van_wreck.glb", at, yaw + 35.0, 1.0)
				_cover(at, 3.0)
				_bags(bags, at + Vector2(0, 6.0) * signf(at.y) * -1.0, yaw)
		for i in 5:
			var a := TAU * i / 5.0 + .4
			var q := at + Vector2(cos(a), sin(a)) * (float(l.r) * (.72 if str(l.name) != "convoy" else .55))
			loot_spots.append([to_world(q), 2 if str(l.name) in ["convoy", "lookout"] else 1])
	# Cover along the ways: rocks, logs and sandbags by turns, the same seen from either side.
	for n in trails.size():
		var line: PackedVector2Array = trails[n]
		for i in range(3, line.size() / 2 if n == 0 else line.size() - 2, 4):
			var dir := (line[i] - line[i - 1]).normalized()
			var side := dir.orthogonal() * (TRAIL_HALF + 2.6) * (1.0 if i % 8 < 4 else -1.0)
			for s in ([1.0, -1.0] if n == 0 else [1.0]):
				var q: Vector2 = (line[i] + side) * s
				if landmark_near(q, 2.0) or open_dist(q) < CLEAR_R + 2.0: continue
				match (i / 4) % 3:
					0:
						_thing(FIELDS + "boulder.glb", q, i * 37.0, 1.35 + .25 * (i % 3), .2, .22)
						_cover(q, 1.5)
					1:
						_thing(FIELDS + "fallen_trunk.glb", q, rad_to_deg(atan2(dir.x, dir.y)) + 25.0, 1.5, 0.0, .2)
						_cover(q, 1.6)
					2: _bags(bags, q, rad_to_deg(atan2(dir.x, dir.y)) + 90.0)
				loot_spots.append([to_world(q + side.normalized() * s * 1.8), 0])
	var mi := MeshInstance3D.new()
	mi.name = "Sandbags"
	mi.mesh = bags.commit()
	mi.material_override = bag
	mi.set_meta("no_range", true)
	add_child(mi)

## Three courses of sandbags, 3 m long, waist high.
func _bags(kit: InteriorBoxKit, at: Vector2, yaw_deg: float) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var base := to_world(at)
	for row in 3:
		for k in 5:
			var off := Vector3(-1.2 + k * .6 + (.3 if row % 2 == 1 else 0.0), .16 + row * .3, .06 * ((k + row) % 2))
			if row == 1 and k == 4: continue
			kit.box(Vector3(.62, .3, .46), Transform3D(b * Basis(Vector3.UP, .07 * ((k * 3 + row) % 3 - 1)), base + b * off))
	var c := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.1, .95, .55)
	c.shape = box
	c.transform = Transform3D(b, base + Vector3.UP * .47)
	c.set_meta("surface", "fabric")
	_solid.add_child(c)
	for k in [-1.0, 0.0, 1.0]:
		var o: Vector3 = b * Vector3(k, 0, 0)
		_cover(at + Vector2(o.x, o.z), .55)

## A hunter's lookout on four posts with its ladder: a floor 5.2 m up, rails waist high, seen over the flank and into the
## middle.
func _lookout(at: Vector2, wood: Material) -> void:
	var kit := InteriorBoxKit.new()
	var base := to_world(at)
	for c in [Vector2(-1.6, -1.6), Vector2(1.6, -1.6), Vector2(-1.6, 1.6), Vector2(1.6, 1.6)]:
		kit.box(Vector3(.22, 6.4, .22), Transform3D(Basis.IDENTITY, base + Vector3(c.x, 3.0, c.y)))
		_box_solid(base + Vector3(c.x, 2.6, c.y), Vector3(.24, 5.2, .24))
	for i in 11: kit.box(Vector3(3.6, .07, .3), Transform3D(Basis.IDENTITY, base + Vector3(0, 5.2, -1.6 + i * .32)))
	_box_solid(base + Vector3(0, 5.18, 0), Vector3(3.6, .12, 3.6))
	# Rails round it, and the boards that stop a round on the two long sides.
	var gate: float = signf(-at.x)
	for side in 4:
		var b := Basis(Vector3.UP, PI * .5 * side)
		var out: Vector3 = b * Vector3(0, 0, 1.72)
		var ladder_side := absf(out.x) > 1.0 and signf(out.x) == gate
		if ladder_side: continue
		for h in [5.5, 5.8, 6.1]: kit.box(Vector3(3.5, .2, .06), Transform3D(b, base + out + Vector3.UP * h))
		var c := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(3.5, .95, .1)
		c.shape = box
		c.transform = Transform3D(b, base + out + Vector3.UP * 5.75)
		c.set_meta("surface", "wood")
		_solid.add_child(c)
	for i in 4: kit.box(Vector3(3.3, .1, .1), Transform3D(Basis(Vector3.FORWARD, .55 if i % 2 == 0 else -.55), base + Vector3(0, 2.4, -1.5 + 3.0 * (i / 2))))
	# The ladder, on the side toward the middle.
	var face := Vector3(gate, 0, 0)
	for i in 16: kit.box(Vector3(.05, .05, .5), Transform3D(Basis.IDENTITY, base + face * 1.85 + Vector3.UP * (.3 + i * .33)))
	for z in [-.27, .27]: kit.box(Vector3(.06, 5.9, .06), Transform3D(Basis.IDENTITY, base + face * 1.85 + Vector3(0, 2.95, z)))
	var foot := base + face * 2.15
	InteriorPlayer.ladders.append([AABB(foot + Vector3(-.5, -.2, -.5), Vector3(1.0, 5.75, 1.0)), face, base + face * .7 + Vector3.UP * 5.28, foot])
	ladders_made.append(InteriorPlayer.ladders[-1])
	_kit(kit, wood, "Lookout")
	overlooks.append([at, -1])
	nav_blocks.append([at, 1.9])

var ladders_made: Array = []
func _exit_tree() -> void:
	for l in ladders_made: InteriorPlayer.ladders.erase(l)

func _clearing_props() -> void:
	# (A few trees' worth of places materials turn up by the ways, as in Survive.)
	for line: PackedVector2Array in trails + [ring]:
		for i in range(2, line.size(), 4):
			var side := line[i] + (line[i] - line[i - 1]).normalized().orthogonal() * (TRAIL_HALF + 1.4) * (1 if i % 2 == 0 else -1)
			if open_dist(side) > CLEAR_R + 4.0: pickup_spots.append([to_world(side), _area_of(side), "trail"])
