extends Node3D
## Survive the Night (0.85): the forest round the clearing. Everything comes from one seed (the squad's run seed), so
## every peer builds the same forest: the ground (level in the clearing, rolling beyond), the trails out to the
## landmarks and the ring trail joining them, the trees, the undergrowth and the ground cover.
##
## The NOW standard: what is drawn is made by 32 m chunks a little each frame round the camera (STREAM_R) and let go of
## past DROP_R; only the ground's colliders and the trunks inside the play area (PLAY_R) are made up front (behind the
## loading screen), since the infected and the squad walk there whether anyone is looking or not.
## The models: assets/models/forest (CC0, see its source.json), each drawn as a MultiMesh per chunk, trees to
## TREE_REACH, undergrowth to UNDER_REACH and ground cover to COVER_REACH (the fog ends the view before that).

const ORIGIN := Vector3(3200.0, 0.0, -3200.0)
const CHUNK := 32.0
## (0.88: these three are the arena's to widen: arena_forest.gd.)
var HALF := 300.0                   # the forest drawn: -HALF..HALF in x and z round ORIGIN
var PLAY_R := 165.0                 # where anyone can go (a thicket and unseen walls stand at BOUND_R)
var BOUND_R := 170.0
const CLEAR_R := 46.0               # the clearing: level ground
const BLEND_R := 70.0               # rolling from here out
const TRAIL_HALF := 1.7
var STREAM_R := 175.0
var DROP_R := 215.0
const TREE_REACH := 165.0
const UNDER_REACH := 48.0
const COVER_REACH := 26.0
const BUILD_BUDGET_MS := 1.6
const DIR := "res://assets/models/forest/"

## The kinds drawn, by family: [models, collider radius at scale 1 (0: none), shadow, reach].
const KINDS := {
	"canopy": [["canopy_tree_a"], .62, true, TREE_REACH],
	"leafy": [["leafy_tree_a", "leafy_tree_c"], .2, true, TREE_REACH],
	"palm": [["coconut_palm"], .17, true, TREE_REACH],
	"bamboo": [["bamboo_b", "bamboo_d", "bamboo_f"], .55, true, TREE_REACH * .7],
	"under": [["monstera_a", "monstera_c", "monstera_d", "monstera_e", "palm_plant_a", "palm_plant_d", "palm_plant_f",
		"shrub_tall_a", "shrub_tall_d", "shrub_low_a", "shrub_low_d", "bush_a", "bush_d", "fern_curl_b"], 0.0, false, UNDER_REACH],
	"cover": [["grass_a", "grass_b", "grass_c", "weed_a", "weed_d"], 0.0, false, COVER_REACH],
}
## 0.95: each tree model's trunk, its own units: where its bands end, the last where its crown starts (a palm's trunk
## and a bamboo clump's culms: 3-4 m up at their sizes; a leafy tree's fork its own band, or the hull would lean out
## over the trunk below). A tree's solid is the hull of what is drawn of it in each band (solid_shapes.gd: a clump's
## culms only, not its leaves), turned and sized with it: 0.85's one cylinder a kind at the model's origin missed a
## leafy tree's and a palm's trunk by half a metre and a canopy tree's root flare (tests/survive_tree_scan.gd).
const TRUNK_TOP := {"canopy_tree_a": [2.6], "leafy_tree_a": [2.6], "leafy_tree_c": [2.0, 2.7], "coconut_palm": [1.2], "bamboo_b": [1.4], "bamboo_d": [1.4], "bamboo_f": [1.4]}
const Solids := preload("res://scripts/coop/survive/solid_shapes.gd")
## Darker than the downloaded textures were painted (the bamboo and the grass read bright and green at night).
const TINT := {"bamboo": Color(.62, .7, .58), "cover": Color(.7, .76, .66), "under": Color(.86, .9, .84)}

var seed_value := 5849
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var biome := FastNoiseLite.new()
var meshes := {}            # model name -> Mesh
var trails: Array = []      # PackedVector2Array (local x, z) each
var ring: PackedVector2Array
var landmarks: Array = []   # {name, at: Vector2 local, r}
var clutter: Array = []     # [Vector2 local, radius]: stumps and rocks in the clearing (nothing is built on them)
var approaches: Array = []  # angles (rad) the infected come in along: the trails and the forest between them
var pickup_spots: Array = []  # [Vector3 world, area, kind hint]
var ground_mat: ShaderMaterial
var _chunks := {}           # Vector2i -> {"node": Node3D, "made": bool, "plan": {} or null}
## How far each metre of the forest is from a trail (rasterised once from the trails: a lookup, not a search).
var _trail_grid := PackedFloat32Array()
var TG := 600
var _queue: Array = []
var _solid: StaticBody3D
var _bodies := {}           # chunk -> StaticBody3D (its ground and its trunks: the physics culls by chunk)
var _ready_core := false
var trees_total := 0
var _trunk_solids := {}     # "model|size" -> [ConvexPolygonShape3D a band, Vector2 its foot's middle (sized, not turned), reach]

# ---------------------------------------------------------------- the land

func setup(seed_in: int) -> void:
	seed_value = seed_in
	name = "Forest"
	rng.seed = seed_value * 31 + 7
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = .0075
	detail.seed = seed_value + 11
	detail.frequency = .045
	biome.seed = seed_value + 23
	biome.frequency = .012
	_plan_trails()
	_rasterise_trails()

## The ground's height at local (x, z): level in the clearing, rolling beyond, gentler along the trails.
## 0.88: how far local p is from the nearest clearing's middle (the arena has two).
func open_dist(p: Vector2) -> float: return p.length()

## 0.88: how thick the trees stand at local p (0..1; the arena's lanes and glades are thinner), and the thicket's lean.
func tree_share(_p: Vector2, _b: float) -> float: return .72

func height(x: float, z: float) -> float:
	var r := open_dist(Vector2(x, z))
	if r <= CLEAR_R: return 0.0
	var roll := noise.get_noise_2d(x, z) * 3.2 + detail.get_noise_2d(x, z) * .35
	# (Rolling ground rises from the clearing's level: no step down into it.)
	roll = absf(roll) * .8 + roll * .2
	var k := smoothstep(CLEAR_R, BLEND_R, r)
	return roll * k

func height_at(world: Vector3) -> float:
	return ORIGIN.y + height(world.x - ORIGIN.x, world.z - ORIGIN.z)

func ground(world: Vector3) -> Vector3:
	return Vector3(world.x, height_at(world), world.z)

func to_world(local: Vector2) -> Vector3:
	return ORIGIN + Vector3(local.x, height(local.x, local.y), local.y)

## The trails: five out from the clearing to a landmark each, and a ring joining them half way out.
func _plan_trails() -> void:
	var names := ["lookout", "creek", "hut", "boulders", "fallen"]
	var base := rng.randf() * TAU
	for k in 5:
		var a: float = base + TAU * float(k) / 5.0 + rng.randf_range(-.18, .18)
		approaches.append(a)
		var line := PackedVector2Array()
		var wobble := rng.randf() * 100.0
		var end_r := rng.randf_range(118.0, 148.0)
		var r := CLEAR_R - 4.0
		while r <= end_r:
			var side := sin(r * .045 + wobble) * 6.0 + sin(r * .11 + wobble * 2.0) * 2.0
			var dir := Vector2(cos(a), sin(a))
			line.append(dir * r + dir.orthogonal() * side * smoothstep(CLEAR_R, CLEAR_R + 20.0, r))
			r += 6.0
		trails.append(line)
		landmarks.append({"name": names[k], "at": line[line.size() - 1], "r": 10.0})
	# Between every two trails the forest itself is a way in.
	for k in 5: approaches.append(float(approaches[k]) + TAU / 10.0)
	ring = PackedVector2Array()
	for i in 72:
		var a := TAU * float(i) / 72.0
		var rr := 96.0 + sin(a * 3.0 + base) * 5.0
		ring.append(Vector2(cos(a), sin(a)) * rr)
	ring.append(ring[0])
	# Stumps and rocks left in the clearing.
	for i in 7:
		var a := rng.randf() * TAU
		var rr := rng.randf_range(24.0, CLEAR_R - 3.0)
		clutter.append([Vector2(cos(a), sin(a)) * rr, rng.randf_range(.7, 1.1)])

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), .0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

## How far local `p` is from the nearest trail (the spokes and the ring): from the grid, 99 when far from any.
func trail_dist(p: Vector2) -> float:
	var gx := int(p.x + TG * .5)
	var gz := int(p.y + TG * .5)
	if gx < 0 or gz < 0 or gx >= TG or gz >= TG: return 99.0
	return _trail_grid[gz * TG + gx]

func _rasterise_trails() -> void:
	_trail_grid.resize(TG * TG)
	_trail_grid.fill(99.0)
	var lines: Array = trails.duplicate()
	lines.append(ring)
	var reach := 9.0
	for line: PackedVector2Array in lines:
		for i in line.size() - 1:
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			var x0 := int(floor(minf(a.x, b.x) - reach + TG * .5))
			var x1 := int(ceil(maxf(a.x, b.x) + reach + TG * .5))
			var z0 := int(floor(minf(a.y, b.y) - reach + TG * .5))
			var z1 := int(ceil(maxf(a.y, b.y) + reach + TG * .5))
			for gz in range(maxi(z0, 0), mini(z1, TG - 1) + 1):
				for gx in range(maxi(x0, 0), mini(x1, TG - 1) + 1):
					var d := _seg_dist(Vector2(gx - TG * .5 + .5, gz - TG * .5 + .5), a, b)
					var k := gz * TG + gx
					if d < _trail_grid[k]: _trail_grid[k] = d

func landmark_near(p: Vector2, extra := 0.0) -> bool:
	for l: Dictionary in landmarks:
		if p.distance_to(l.at) < float(l.r) + extra: return true
	return false

## Something in the way of building at local p (a stump, a rock, a tree): for the build checks.
func obstacle(p: Vector2, radius: float) -> bool:
	for c: Array in clutter:
		if p.distance_to(c[0]) < float(c[1]) + radius: return true
	return false

# ---------------------------------------------------------------- the build (behind the loading screen)

func build_core() -> void:
	var t0 := Time.get_ticks_usec()
	for kind: String in KINDS:
		for m: String in KINDS[kind][0]:
			if meshes.has(m): continue
			var scene: PackedScene = load(DIR + m + ".gltf")
			var inst := scene.instantiate()
			var mi := inst.find_children("*", "MeshInstance3D", true, false)
			if not mi.is_empty():
				var mesh: Mesh = (mi[0] as MeshInstance3D).mesh
				if TINT.has(kind): mesh = _tinted(mesh, TINT[kind])
				meshes[m] = mesh
			inst.free()
	ground_mat = _ground_material()
	_solid = StaticBody3D.new()
	_solid.name = "Forest ground and trunks"
	_solid.collision_layer = 2
	_solid.collision_mask = 0
	add_child(_solid)
	# The ground under the play area, by chunk (height maps), and the bounds.
	var n := int(ceil(BOUND_R / CHUNK)) + 1
	for cx in range(-n, n):
		for cz in range(-n, n):
			var c := Vector2(cx * CHUNK + CHUNK * .5, cz * CHUNK + CHUNK * .5)
			if c.length() - CHUNK * .75 > BOUND_R + 8.0: continue
			_ground_collider(Vector2i(cx, cz))
	_bounds()
	_landmarks()
	# The chunks inside the play area are planned now (their trunks get colliders); the rest when first drawn.
	var m := int(ceil(HALF / CHUNK))
	for cx in range(-m, m):
		for cz in range(-m, m):
			var key := Vector2i(cx, cz)
			var near := _chunk_centre(key).distance_to(ORIGIN) <= BOUND_R + CHUNK
			_chunks[key] = {"node": null, "plan": _plan_chunk(key) if near else null, "made": false, "ground": null}
	_trunk_colliders()
	_clearing_props()
	_ready_core = true
	print("SURVIVE_FOREST core %.1f ms, %d chunks, %d trees, %d pickup spots" % [(Time.get_ticks_usec() - t0) / 1000.0, _chunks.size(), trees_total, pickup_spots.size()])

## The chunks round `at` (world) made at once (behind the loading screen).
func build_near(at: Vector3, radius: float) -> void:
	for key: Vector2i in _chunks:
		if _chunk_centre(key).distance_to(at) < radius: _make_chunk(key)

func _chunk_centre(key: Vector2i) -> Vector3:
	return ORIGIN + Vector3((key.x + .5) * CHUNK, 0, (key.y + .5) * CHUNK)

static func _tinted(mesh: Mesh, tint: Color) -> Mesh:
	var copy: Mesh = mesh.duplicate()
	for s in copy.get_surface_count():
		var mat := copy.surface_get_material(s)
		if mat is StandardMaterial3D:
			var m2: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
			m2.albedo_color = m2.albedo_color * tint
			copy.surface_set_material(s, m2)
	return copy

func _ground_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back;
uniform sampler2D floor_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 0.22;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = world.xz * scale;
	vec3 f = texture(floor_tex, uv).rgb;
	vec3 g = texture(grass_tex, uv * 0.8 + vec2(0.31, 0.17)).rgb;
	vec3 p = texture(path_tex, uv * 1.1).rgb;
	// (A soft, broken edge between them: the texture's own light and dark parts decide where the grass gives way.)
	float lum = dot(f, vec3(0.33));
	float gw = smoothstep(0.0, 1.0, clamp(COLOR.r * 1.6 - 0.3 + (lum - 0.4) * 0.6, 0.0, 1.0));
	float pw = smoothstep(0.0, 1.0, clamp(COLOR.g * 1.5 - 0.25 + (lum - 0.4) * 0.5, 0.0, 1.0));
	vec3 c = mix(mix(f, g, gw), p, pw);
	ALBEDO = c * 0.92;
	ROUGHNESS = 0.94;
	SPECULAR = 0.2;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("floor_tex", load("res://assets/outdoor/textures/leaves_forest_ground/albedo.jpg"))
	m.set_shader_parameter("grass_tex", load("res://assets/outdoor/textures/sparse_grass/albedo.jpg"))
	m.set_shader_parameter("path_tex", load("res://assets/outdoor/textures/stony_dirt_path/albedo.jpg"))
	return m

func _ground_collider(key: Vector2i) -> void:
	# (A height map is centred on its node, one sample a metre: never scaled, Jolt takes it as it is.)
	var cells := int(CHUNK)
	var shape := HeightMapShape3D.new()
	shape.map_width = cells + 1
	shape.map_depth = cells + 1
	var data := PackedFloat32Array()
	data.resize((cells + 1) * (cells + 1))
	var x0 := key.x * CHUNK
	var z0 := key.y * CHUNK
	for j in cells + 1:
		for i in cells + 1:
			data[j * (cells + 1) + i] = height(x0 + i, z0 + j)
	shape.map_data = data
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position = ORIGIN + Vector3(x0 + CHUNK * .5, 0, z0 + CHUNK * .5)
	c.set_meta("surface", "grass")
	_chunk_body(key).add_child(c)

func _chunk_body(key: Vector2i) -> StaticBody3D:
	var b: StaticBody3D = _bodies.get(key)
	if b == null:
		b = StaticBody3D.new()
		b.name = "Forest solid %d,%d" % [key.x, key.y]
		b.collision_layer = 2
		b.collision_mask = 0
		add_child(b)
		_bodies[key] = b
	return b

## The edge of the play area: a ring of unseen walls (never climbed or perched on), hidden in the thicket.
func _bounds() -> void:
	var body := StaticBody3D.new()
	body.name = "Forest bound"
	body.collision_layer = 2
	body.set_meta("unseen", true)
	add_child(body)
	var sides := 64
	for i in sides:
		var a := TAU * (float(i) + .5) / float(sides)
		var c := CollisionShape3D.new()
		c.name = "Bound %d" % i
		c.set_meta("unseen", true)
		var b := BoxShape3D.new()
		b.size = Vector3(TAU * BOUND_R / sides + .6, 9.0, 1.0)
		c.shape = b
		var p := Vector2(cos(a), sin(a)) * BOUND_R
		c.transform = Transform3D(Basis(Vector3.UP, -a + PI * .5), ORIGIN + Vector3(p.x, height(p.x, p.y) + 3.5, p.y))
		body.add_child(c)

# ---------------------------------------------------------------- the trees

## Where everything in one chunk stands: {kind: [[model, Transform3D (world)], ...]}. Pure: from the seed alone.
func _plan_chunk(key: Vector2i) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector3i(key.x, key.y, seed_value))
	var out := {}
	for kind: String in KINDS: out[kind] = []
	var cell := 4.2
	var per := int(CHUNK / cell)
	for j in per:
		for i in per:
			var p := Vector2(key.x * CHUNK + (i + r.randf()) * cell, key.y * CHUNK + (j + r.randf()) * cell)
			var dist := p.length()
			if dist > HALF: continue
			var td := trail_dist(p)
			var lm := landmark_near(p, 2.0)
			var b := biome.get_noise_2d(p.x, p.y)
			# The trees: none in the clearing (its edge ragged), on the trails or at the landmarks; thicker at the
			# bounds (a thicket nobody sees through).
			var edge := CLEAR_R + 4.0 + sin(atan2(p.y, p.x) * 7.0 + seed_value) * 2.5
			var od := open_dist(p)
			var wall := smoothstep(BOUND_R - 14.0, BOUND_R - 2.0, dist) * (1.0 - smoothstep(BOUND_R + 6.0, BOUND_R + 16.0, dist))
			var share := tree_share(p, b)
			var p_tree := share + wall * (.99 - share)
			if od > edge and td > TRAIL_HALF + 1.6 and not lm and r.randf() < p_tree:
				var kind := "canopy"
				var roll := r.randf()
				if b > .32 or wall > .5: kind = "bamboo" if roll < .75 else "leafy"
				elif b < -.35: kind = "palm" if roll < .55 else "leafy"
				elif roll < .5: kind = "canopy"
				elif roll < .85: kind = "leafy"
				else: kind = "palm"
				var models: Array = KINDS[kind][0]
				var m: String = models[r.randi() % models.size()]
				var s := r.randf_range(.85, 1.35)
				if kind == "palm": s = r.randf_range(2.5, 3.5)
				elif kind == "bamboo": s = r.randf_range(1.8, 2.6)
				var at := Vector3(p.x, height(p.x, p.y) - .08, p.y)
				out[kind].append([m, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), ORIGIN + at), s])
			# Undergrowth: under the trees and along the trails' edges, a little in the clearing's margin.
			var p_under := .55 if od > edge else (.12 if od > CLEAR_R - 6.0 else 0.0)
			if td < TRAIL_HALF + .6: p_under = 0.0
			elif td < TRAIL_HALF + 3.5: p_under += .3
			for u in 2:
				if r.randf() < p_under * .6 and not lm:
					var q := p + Vector2(r.randf_range(-2.4, 2.4), r.randf_range(-2.4, 2.4))
					if trail_dist(q) < TRAIL_HALF + .4: continue
					var models: Array = KINDS.under[0]
					var m: String = models[r.randi() % models.size()]
					var at := Vector3(q.x, height(q.x, q.y) - .04, q.y)
					out.under.append([m, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(.8, 1.5)), ORIGIN + at), 1.0])
			# Ground cover: grass and weeds everywhere but the trails, thinner in the forest's shade.
			var n_cover := 3 if od < CLEAR_R else 2
			for u in n_cover:
				if r.randf() < (.7 if od < CLEAR_R else .45):
					var q := p + Vector2(r.randf_range(-2.5, 2.5), r.randf_range(-2.5, 2.5))
					if trail_dist(q) < TRAIL_HALF: continue
					var models: Array = KINDS.cover[0]
					var m: String = models[r.randi() % models.size()]
					var at := Vector3(q.x, height(q.x, q.y) - .02, q.y)
					out.cover.append([m, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(.7, 1.3)), ORIGIN + at), 1.0])
	for kind in ["canopy", "leafy", "palm", "bamboo"]: trees_total += (out[kind] as Array).size()
	# Places materials can turn up in daylight (scripts/coop/survive/survive.gd, the spawner): at tree bases.
	var area := _area_of(Vector2(key.x * CHUNK + CHUNK * .5, key.y * CHUNK + CHUNK * .5))
	if area >= 0:
		for kind in ["canopy", "leafy"]:
			for t: Array in out[kind]:
				if r.randf() < .35:
					# (0.95: off the trunk as drawn, not the model's origin.)
					var disc := trunk_disc(t)
					var off := Vector2(r.randf_range(-1, 1), r.randf_range(-1, 1)).normalized() * (float(disc[1]) + 1.1)
					var q: Vector2 = (disc[0] as Vector2) + off
					if q.length() < PLAY_R - 6.0: pickup_spots.append([to_world(q), area, "tree"])
	return out

## Which forest area a local point is in (8 sectors by 2 rings), or -1 in the clearing or out of the play area.
func _area_of(p: Vector2) -> int:
	var d := p.length()
	if open_dist(p) < CLEAR_R + 4.0 or d > PLAY_R - 4.0: return -1
	var sector := int(floor(fposmod(atan2(p.y, p.x), TAU) / TAU * 8.0)) % 8
	return sector + (8 if d > 105.0 else 0)

func area_count() -> int: return 16

func _trunk_colliders() -> void:
	for key: Vector2i in _chunks:
		if _chunk_centre(key).distance_to(ORIGIN) > BOUND_R + CHUNK: continue
		if _chunks[key].plan == null: continue
		var plan: Dictionary = _chunks[key].plan
		for kind in ["canopy", "leafy", "palm", "bamboo"]:
			for t: Array in plan[kind]:
				var xf: Transform3D = t[1]
				if Vector2(xf.origin.x - ORIGIN.x, xf.origin.z - ORIGIN.z).length() > BOUND_R + 3.0: continue
				var sol := trunk_solid(str(t[0]), float(t[2]))
				if sol.is_empty(): continue
				# (0.95: the hulls of the drawn trunk, sized already, at the tree's foot and turned with it.)
				for shape: Shape3D in sol[0]:
					var c := CollisionShape3D.new()
					c.shape = shape
					c.transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
					c.set_meta("surface", "wood")
					_chunk_body(key).add_child(c)

## 0.95: tree model `m` at size `s`: [its solid (the hulls of its drawn trunk, a band each, sized, in its own turn),
## its foot's middle (sized, not turned), how far its solid reaches from there]. Shared by the trees of a size (to 2%).
func trunk_solid(m: String, s: float) -> Array:
	var q := int(round(s * 50.0))
	var key := "%s|%d" % [m, q]
	if _trunk_solids.has(key): return _trunk_solids[key]
	var mesh: Mesh = meshes.get(m)
	if mesh == null or not TRUNK_TOP.has(m): return []
	var size := q / 50.0
	var shapes: Array = []
	var all := PackedVector3Array()
	var below := 0.0
	for top: float in TRUNK_TOP[m]:
		var pts: PackedVector3Array = Solids.trunk(m, mesh, below, top, m.begins_with("bamboo"))
		below = top
		if pts.size() < 4: continue
		var sized := PackedVector3Array()
		sized.resize(pts.size())
		for i in pts.size(): sized[i] = pts[i] * size
		var shape := ConvexPolygonShape3D.new()
		shape.points = sized
		shapes.append(shape)
		all.append_array(sized)
	if shapes.is_empty(): return []
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p in all:
		if p.y < .6:
			lo = lo.min(Vector2(p.x, p.z))
			hi = hi.max(Vector2(p.x, p.z))
	var mid := (lo + hi) * .5 if lo.x < INF else Vector2.ZERO
	var reach := 0.0
	for p in all: reach = maxf(reach, Vector2(p.x, p.z).distance_to(mid))
	var out := [shapes, mid, reach]
	_trunk_solids[key] = out
	return out

## 0.95: where tree `t` (a plan's [model, transform, size]) stands as drawn: [its trunk's foot (local x, z), how far its
## solid reaches from there].
func trunk_disc(t: Array) -> Array:
	var xf: Transform3D = t[1]
	var at := Vector2(xf.origin.x - ORIGIN.x, xf.origin.z - ORIGIN.z)
	var sol := trunk_solid(str(t[0]), float(t[2]))
	if sol.is_empty(): return [at, .3 * float(t[2])]
	var foot: Vector2 = sol[1]
	var w := xf.basis.orthonormalized() * Vector3(foot.x, 0.0, foot.y)
	return [at + Vector2(w.x, w.z), float(sol[2])]

func _make_chunk(key: Vector2i) -> void:
	var ch: Dictionary = _chunks[key]
	if ch.made: return
	ch.made = true
	if ch.plan == null: ch.plan = _plan_chunk(key)
	var node := Node3D.new()
	node.name = "Chunk %d,%d" % [key.x, key.y]
	add_child(node)
	ch.node = node
	node.add_child(_ground_mesh(key))
	ch.ranged = []
	var plan: Dictionary = ch.plan
	for kind: String in plan:
		var by_model := {}
		for t: Array in plan[kind]:
			if not by_model.has(t[0]): by_model[t[0]] = []
			by_model[t[0]].append(t[1])
		for m: String in by_model:
			if not meshes.has(m): continue
			var list: Array = by_model[m]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[m]
			mm.instance_count = list.size()
			for i in list.size(): mm.set_instance_transform(i, list[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(KINDS[kind][2]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = float(KINDS[kind][3]) * reach_k
			mmi.visibility_range_end_margin = 8.0
			ch.ranged.append([mmi, float(KINDS[kind][3])])
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			# (Its own reach: performance.gd's ranges by size and quality would end the forest a few tens of metres out.)
			mmi.set_meta("no_range", true)
			node.add_child(mmi)

## 0.91: a chunk's ground (heights, normals, colours) was worked out in the frame that drew it, 7-14 ms, with its normal
## asked of the height four times at every corner of every triangle. Now each point is worked out once (the same
## normals: the same samples), on a worker thread while the chunk is still out of reach (`_ask_ground`), and the mesh is
## kept: a chunk drawn again after it was let go of costs nothing for its ground.
func _ground_mesh(key: Vector2i) -> MeshInstance3D:
	var ch: Dictionary = _chunks[key]
	if ch.get("ground") == null:
		if _ground_jobs.has(key): _take_ground(key)
		else: _keep_ground(key, _ground_arrays(key))
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = ch.ground
	mi.material_override = ground_mat
	mi.position = ORIGIN
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("no_range", true)
	return mi

## (Any thread: only reads the height, the clearing and the trails.)
func _ground_arrays(key: Vector2i) -> Array:
	var cells := 16
	var n := cells + 1
	var step := CHUNK / cells
	var x0 := key.x * CHUNK
	var z0 := key.y * CHUNK
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(n * n)
	nrms.resize(n * n)
	cols.resize(n * n)
	var e := .5
	for j in n:
		for i in n:
			var x := x0 + i * step
			var z := z0 + j * step
			var k := j * n + i
			verts[k] = Vector3(x, height(x, z), z)
			nrms[k] = Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()
			var d := open_dist(Vector2(x, z))
			var grass := 1.0 - smoothstep(CLEAR_R - 6.0, CLEAR_R + 9.0, d)
			var path := 1.0 - smoothstep(TRAIL_HALF - .4, TRAIL_HALF + 1.4, trail_dist(Vector2(x, z)))
			cols[k] = Color(grass, path, 0.0)
	var idx := PackedInt32Array()
	idx.resize(cells * cells * 6)
	var w := 0
	for j in cells:
		for i in cells:
			var a := j * n + i
			idx[w] = a
			idx[w + 1] = a + 1
			idx[w + 2] = a + n
			idx[w + 3] = a + 1
			idx[w + 4] = a + n + 1
			idx[w + 5] = a + n
			w += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

func _keep_ground(key: Vector2i, arr: Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_chunks[key].ground = mesh

const GROUND_JOBS := 3
var _ground_jobs := {}

func _ask_ground(key: Vector2i) -> void:
	var out := []
	_ground_jobs[key] = [WorkerThreadPool.add_task(func(): out.append(_ground_arrays(key)), false, "forest ground"), out]

func _take_ground(key: Vector2i) -> void:
	var job: Array = _ground_jobs[key]
	_ground_jobs.erase(key)
	WorkerThreadPool.wait_for_task_completion(int(job[0]))
	if not (job[1] as Array).is_empty(): _keep_ground(key, job[1][0])
	else: _keep_ground(key, _ground_arrays(key))

func _notification(what: int) -> void:
	# (Nothing may still be reading this forest once it goes.)
	if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE:
		for key in _ground_jobs.keys(): WorkerThreadPool.wait_for_task_completion(int(_ground_jobs[key][0]))
		_ground_jobs.clear()

## Each frame (every peer): the chunks round the camera made, a few at a time; the far ones let go.
## 0.91: the chunks are looked over only when the eye has gone SCAN_STEP since the last look (every chunk's distance,
## every frame, was half a millisecond of the arena's frames); what is still to be made is kept, nearest first.
const SCAN_STEP := 4.0
var _scan_at := Vector3.INF
var _want: Array = []
var _want_i := 0
func stream(eye: Vector3) -> void:
	if not _ready_core: return
	var t0 := Time.get_ticks_usec()
	var flat := Vector3(eye.x, ORIGIN.y, eye.z)
	if not _scan_at.is_finite() or _scan_at.distance_squared_to(flat) > SCAN_STEP * SCAN_STEP or _look_rescan:
		_scan_at = flat
		_look_rescan = false
		_want.clear()
		_want_i = 0
		for key: Vector2i in _chunks:
			var d := _chunk_centre(key).distance_to(flat)
			var ch: Dictionary = _chunks[key]
			# (0.93: and those along a scope's line, out to its reach.)
			var seen := _look_reach > 0.0 and d >= STREAM_R and _in_look(key)
			if not ch.made and (d < STREAM_R or seen): _want.append([d, key])
			elif ch.made and d > DROP_R and not seen and is_instance_valid(ch.node):
				ch.node.queue_free()
				ch.node = null
				ch.made = false
		_want.sort_custom(func(a, b): return a[0] < b[0])
	_reach_tick()
	# (0.91: grounds that are ready are taken in; the next few still wanted are asked of the workers, nearest first.)
	for key: Vector2i in _ground_jobs.keys():
		if WorkerThreadPool.is_task_completed(int(_ground_jobs[key][0])): _take_ground(key)
	var i := _want_i
	while i < _want.size():
		if Time.get_ticks_usec() - t0 > BUILD_BUDGET_MS * 1000.0: break
		var key: Vector2i = _want[i][1]
		var ch: Dictionary = _chunks[key]
		if not ch.made and ch.get("ground") == null:
			if not _ground_jobs.has(key):
				if _ground_jobs.size() >= GROUND_JOBS: break
				_ask_ground(key)
			i += 1
			if i - _want_i > GROUND_JOBS * 2: break
			continue
		if not ch.made: _make_chunk(key)
		if i == _want_i: _want_i += 1
		i += 1
	while _want_i < _want.size() and _chunks[_want[_want_i][1]].made: _want_i += 1

## 0.93: the line a scope looks along (survive.gd `_scope_view`, every frame): the chunks in its cone out to `reach` are
## made as well as those round the eye, and every kind is drawn out to that reach (its own reach times `reach_k`; the
## view through a scope is a few degrees wide, so what is drawn is what is in the cone). `reach` 0: nobody looks
## through one; what was made for the look goes with the next look round (SCAN_STEP).
var _look_from := Vector3.ZERO
var _look_dir := Vector2.ZERO
var _look_reach := 0.0
var _look_half := 0.0
var _look_rescan := false
var _look_at_ms := 0
var reach_k := 1.0
func look(from: Vector3, dir: Vector3, reach: float, half: float) -> void:
	var flat := Vector2(dir.x, dir.z)
	if reach <= 0.0 or flat.length() < .05:
		_look_reach = 0.0
		reach_k = 1.0
		return
	flat = flat.normalized()
	var was := _look_reach
	var turned := _look_dir.dot(flat) < cos(.06) or from.distance_to(_look_from) > SCAN_STEP or absf(reach - was) > 24.0 or absf(half - _look_half) > .03
	if was <= 0.0 or (turned and Time.get_ticks_msec() - _look_at_ms > 150):
		_look_from = from
		_look_dir = flat
		_look_reach = reach
		_look_half = half
		_look_rescan = true
		_look_at_ms = Time.get_ticks_msec()
	reach_k = maxf(1.0, reach / TREE_REACH)

func _in_look(key: Vector2i) -> bool:
	var c := _chunk_centre(key)
	var v := Vector2(c.x - _look_from.x, c.z - _look_from.z)
	var d := v.length()
	if d > _look_reach + CHUNK * .75: return false
	if d < CHUNK: return true
	return (v / d).dot(_look_dir) > cos(minf(_look_half + atan(CHUNK * .75 / d), PI * .5))

## A change of `reach_k` is laid over the made chunks' MultiMeshes a few chunks a frame (each chunk keeps its own as
## [MultiMeshInstance3D, the kind's reach]).
var _reach_set := 1.0
var _reach_keys: Array = []
const REACH_CHUNKS := 10
func _reach_tick() -> void:
	if not is_equal_approx(_reach_set, reach_k):
		_reach_set = reach_k
		_reach_keys = _chunks.keys()
	var n := 0
	while not _reach_keys.is_empty() and n < REACH_CHUNKS:
		var ch: Dictionary = _chunks[_reach_keys.pop_back()]
		if not ch.made: continue
		n += 1
		for e: Array in ch.get("ranged", []):
			if is_instance_valid(e[0]): (e[0] as GeometryInstance3D).visibility_range_end = float(e[1]) * _reach_set

func chunks_made() -> int:
	var n := 0
	for key in _chunks:
		if _chunks[key].made: n += 1
	return n

# ---------------------------------------------------------------- the landmarks and the clearing

func _model(path: String, at_local: Vector2, yaw_deg: float, s: float, sink := 0.0) -> Node3D:
	var n := InteriorModelKit.place(self, path, to_world(at_local) - Vector3.UP * sink, yaw_deg, s, "bottom")
	return n

func _box_solid(at: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.transform = Transform3D(basis, at)
	_solid.add_child(c)

func _landmarks() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/outdoor/textures/weathered_planks/albedo.jpg")
	wood.uv1_triplanar = true
	wood.uv1_world_triplanar = true
	wood.uv1_scale = Vector3.ONE * .5
	wood.roughness = .9
	for l: Dictionary in landmarks:
		var at: Vector2 = l.at
		var yaw := rad_to_deg(atan2(at.x, at.y))
		match str(l.name):
			"lookout":
				# A hunter's lookout on four posts, its ladder gone, the platform's boards half fallen.
				var kit := InteriorBoxKit.new()
				var base := to_world(at)
				for c in [Vector2(-1.4, -1.4), Vector2(1.4, -1.4), Vector2(-1.4, 1.4), Vector2(1.4, 1.4)]:
					kit.box(Vector3(.22, 6.2, .22), Transform3D(Basis.IDENTITY, base + Vector3(c.x, 3.1, c.y)))
					_box_solid(base + Vector3(c.x, 3.1, c.y), Vector3(.24, 6.2, .24))
				for i in 9:
					if i in [2, 6]: continue
					kit.box(Vector3(3.2, .07, .3), Transform3D(Basis(Vector3.RIGHT, .02 * (i % 3)), base + Vector3(0, 5.2, -1.3 + i * .32)))
				for i in 4:
					kit.box(Vector3(3.0, .1, .1), Transform3D(Basis(Vector3.FORWARD, .55 if i % 2 == 0 else -.55), base + Vector3(0, 2.4, -1.4 + 2.8 * (i / 2))))
				_kit(kit, wood, "Lookout")
			"creek":
				# A slow creek across the trail, a log laid over it.
				var water := MeshInstance3D.new()
				var plane := PlaneMesh.new()
				plane.size = Vector2(5.5, 40.0)
				water.mesh = plane
				var wm := StandardMaterial3D.new()
				wm.albedo_color = Color(.08, .1, .09, .85)
				wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				wm.roughness = .05
				wm.metallic_specular = .9
				water.material_override = wm
				water.position = to_world(at) + Vector3.UP * .06
				water.rotation.y = deg_to_rad(yaw) + PI * .5
				add_child(water)
				_solid_prop(_model("res://assets/models/fields/fallen_trunk.glb", at + Vector2(.6, 0), yaw + 90.0, 2.2), "wood")
				_solid_prop(_model("res://assets/models/fields/rock_moss_set.glb", at + Vector2(4, 5), yaw, .6))
			"hut":
				# An abandoned nipa hut on its stilts.
				var hut := _model("res://assets/models/fields/bahay_kubo.glb", at, yaw + 180.0, 1.0)
				if hut != null: InteriorModelKit.fit_box(_solid, hut, .15)
			"boulders":
				for i in 5:
					var off := Vector2(cos(i * 1.3), sin(i * 1.3)) * (2.0 + i * .9)
					_solid_prop(_model("res://assets/models/fields/boulder.glb", at + off, i * 47.0, rng.randf_range(1.6, 3.2), .2))
				_solid_prop(_model("res://assets/models/fields/rock_moss_set.glb", at + Vector2(-3, 2), yaw, 1.0))
			"fallen":
				# A giant down across the forest floor, its roots in the air.
				_solid_prop(_model("res://assets/models/fields/dead_trunk_b.glb", at, yaw + 70.0, 4.0), "wood")
				_solid_prop(_model("res://assets/models/fields/root_cluster.glb", at + Vector2(6, -2), yaw, 2.2), "wood")
		# Pickups turn up at the landmarks too.
		for i in 6:
			var a := rng.randf() * TAU
			var q: Vector2 = at + Vector2(cos(a), sin(a)) * rng.randf_range(float(l.r) * .7, float(l.r) + 4.0)
			if q.length() < PLAY_R - 6.0: pickup_spots.append([to_world(q), _area_of(q), "landmark"])
	# And along the trails' edges, by fallen logs.
	for line: PackedVector2Array in trails:
		for i in range(2, line.size(), 3):
			var side := line[i] + (line[i] - line[i - 1]).normalized().orthogonal() * (TRAIL_HALF + 1.4) * (1 if i % 2 == 0 else -1)
			if _area_of(side) >= 0: pickup_spots.append([to_world(side), _area_of(side), "trail"])
		for i in range(4, line.size() - 2, 5):
			var side := line[i] + (line[i] - line[i - 1]).normalized().orthogonal() * (TRAIL_HALF + 2.6) * (1 if i % 2 == 0 else -1)
			if _area_of(side) < 0: continue
			var log_yaw := rad_to_deg(atan2(side.x, side.y)) + 25.0
			_solid_prop(_model("res://assets/models/fields/fallen_trunk.glb", side, log_yaw, 1.4), "wood")
			# (0.95: beside the log on the trail's side, clear of its length: the log is solid now.)
			var beside := Vector2(cos(deg_to_rad(log_yaw)), -sin(deg_to_rad(log_yaw))).orthogonal()
			if beside.dot(line[i] - side) < 0.0: beside = -beside
			pickup_spots.append([to_world(side + beside * 1.0), _area_of(side), "log"])

func _kit(kit: InteriorBoxKit, mat: Material, label: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = kit.commit()
	mi.material_override = mat
	add_child(mi)

func _clearing_props() -> void:
	for c: Array in clutter:
		var p: Vector2 = c[0]
		if int(p.x * 10) % 2 == 0:
			_solid_prop(_model("res://assets/models/fields/tree_stump.glb", p, p.x * 40.0, float(c[1]) * 1.1), "wood")
		else:
			_solid_prop(_model("res://assets/models/fields/boulder.glb", p, p.y * 40.0, float(c[1]) * 1.2, .15))

## 0.95: a rock, log, stump or roots solid as drawn (solid_shapes.gd), where 0.85 had a box round its bounds (its
## corners in the air, its sides walked into) or nothing (the logs, the rock sets, the roots): a boulder or a stump one
## hull, a log one in lengths along it, a rock set or roots a hull a part.
const PROP_SOLID := {"boulder": "whole", "tree_stump": "whole", "fallen_trunk": "lengths", "dead_trunk_b": "lengths", "rock_moss_set": "parts", "root_cluster": "parts"}
func _solid_prop(n: Node3D, surface := "") -> void:
	if n == null: return
	var how := "parts"
	for k: String in PROP_SOLID:
		if str(n.name).begins_with(k): how = PROP_SOLID[k]
	Solids.fit(_solid, n, how, surface)
