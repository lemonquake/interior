extends SceneTree
## 0.71 (owner: "SCAN EVERY FUCKING FAKE COLLIDERS AND FAKE WALLS FAKE DOORS FAKE EVERYTHING"): what is drawn against
## what is solid, wherever the squad can stand.
##
## Every drawn mesh near a scan gets a twin on a layer of its own (PROXY: a trimesh of exactly its drawn faces, both
## sides). From every spot a body can stand on (grid columns, every floor) rays go out level in eight ways at three
## heights; each is cast against the drawn twins and against what stops a player. Where a drawn surface comes first
## and the body would go on through it, that mesh is FAKE there (drawn, walked through: a door drawn shut on the way,
## a panel across an opening); where the body stops and nothing is drawn, that collider is INVISIBLE (a wall of
## nothing). Findings are per node and 2 m cell, written to JSON with where they are (street-local), the collider's box,
## and with `--views` (rendered) a picture of each: red for fake, blue for invisible.
##
## The scans: each mission (JUMPS, in the run's order, the world kept whole: mission.keep_all), then each teleport
## place, around where the squad stands.
##   godot --path game --script res://tests/fake_audit.gd -- [--only=jump1,go:place] [--jumps-only] [--places-only]
##       [--views] [--radius=20] [--step=1.0] [--out=<dir>]
## The drawn twins' layers: ANY for everything drawn (glass, wire, railings and bars, cloth, leaves...), SOLID for what
## reads as a solid thing (what a body should not walk through).
const PROXY := 1 << 29
const PROXY_ANY := 1 << 28
const NEAR_DRAWN := .35
const NEAR_SOLID := .3
const LEVELS := [.45, 1.05, 1.6]
const REACH := 1.5
const SLACK := .4
const CELL := 2.0
const MIN_RAYS := 6
## 0.76: spots along the long bridge's deck and on the far bank past its gate (street-local), `bridgespan`.
const SPAN_SPOTS := [Vector3(94.0, 2.0, 832.0), Vector3(94.0, 2.0, 868.0), Vector3(94.0, 2.0, 904.0), Vector3(91.6, 2.0, 940.0),
	Vector3(94.0, 2.0, 976.0), Vector3(94.0, 2.0, 1012.0), Vector3(94.0, 2.0, 1048.0)]
const BANK_SPOTS := [Vector3(94.0, 0, 1108.0), Vector3(40.0, 0, 1108.0), Vector3(140.0, 0, 1108.0), Vector3(61.0, 0, 1124.0)]
## Never drawn surfaces at all (light, air, liquid on the ground, markers): whole words of the node's, its parent's
## or its mesh's name (0.71: "terrain" is not rain, "skyline" is not the sky, a fire escape is not a fire). Flames,
## glows and light cards are left out by their materials (additive, or unshaded and glowing).
const SKIP_WORDS := ["glow", "glows", "fog", "mist", "cloud", "clouds", "sky", "star", "stars", "moon", "rain", "smoke",
	"spark", "sparks", "blood", "stain", "stains", "smear", "smears", "spatter", "splat", "pool", "drip", "drips",
	"decal", "decals", "shine", "halo", "dust", "particle", "particles", "trail", "marker", "bodycam", "muzzle",
	"twinkle", "spin", "flame", "flames", "moonbeam", "beam", "beams", "cone", "cones"]
## Drawn, but nothing a body expects to stop it (cloth, paper, leaves, hanging lines, plants): ANY only.
const SOFT_WORDS := ["litter", "paper", "papers", "wire", "wires", "cable", "cables", "strap", "straps", "vine", "vines",
	"leaf", "leaves", "foliage", "grass", "weed", "weeds", "laundry", "curtain", "curtains", "banner", "flag", "cobweb",
	"trash", "trashbag", "garbage", "bag", "bags", "cloth", "rag", "rags", "tarp", "net", "nets", "plant", "plants",
	"shrub", "shrubs", "fern", "ferns", "reed", "reeds", "bamboo", "banana", "palm", "tree", "trees", "frond", "fronds"]

var game
var session
var m
var player
var space: PhysicsDirectSpaceState3D
var out_dir := "res://../work/v71/fakes"
var radius := 20.0
var step := 1.0
var views := false
var proxies := {}            # mesh instance id -> [StaticBody3D, MeshInstance3D]
var fakes := {}
var invisible := {}
var scans := 0
var q_phys: PhysicsRayQueryParameters3D
var q_draw: PhysicsRayQueryParameters3D
var q_any: PhysicsRayQueryParameters3D
var q_near: PhysicsShapeQueryParameters3D
var _ball: SphereShape3D

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await physics_frame

func settle() -> void:
	await frames(30)
	for i in 1500:
		var busy: bool = session._catching or session.board_open
		var cs = session.get("_chapter_screen")
		if not busy and (cs == null or not cs.visible) and not m.unloading(): break
		if session.board_open:
			for id: int in session.team: session.team[id].next_ready = true
			session._board_ready()
		await process_frame
	await frames(20)

func run() -> void:
	var only: Array = []
	var jumps := true
	var places := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(",", false))
		elif a.begins_with("--radius="): radius = float(a.trim_prefix("--radius="))
		elif a.begins_with("--step="): step = float(a.trim_prefix("--step="))
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
		elif a == "--jumps-only": places = false
		elif a == "--places-only": jumps = false
		elif a == "--views": views = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	# (Every box the kits lay down kept with the lines that laid it: a fake names its code, `who`.)
	InteriorBoxKit.trace = true
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	game.capturing = true
	session = game.coop
	session.host()
	session.start_game()
	await frames(30)
	m = session.mission
	session.harmless = true
	m.harmless = true
	m.keep_all = true
	m.flags.keep_all = true
	player = game.player
	q_phys = PhysicsRayQueryParameters3D.new()
	q_phys.collision_mask = player.collision_mask
	q_phys.hit_back_faces = true
	q_draw = PhysicsRayQueryParameters3D.new()
	q_draw.collision_mask = PROXY
	q_draw.hit_back_faces = true
	q_any = PhysicsRayQueryParameters3D.new()
	q_any.collision_mask = PROXY_ANY
	q_any.hit_back_faces = true
	q_near = PhysicsShapeQueryParameters3D.new()
	_ball = SphereShape3D.new()
	q_near.shape = _ball
	var t0 := Time.get_ticks_msec()
	var last_jump := ""
	for place: String in m.JUMPS:
		if not jumps: break
		var span := place == "outerbank" and "bridgespan" in only
		if not only.is_empty() and not place in only and not span: continue
		var reply: String = m.debug_command(1, "jump " + place)
		last_jump = place
		await settle()
		_quiet()
		if only.is_empty() or place in only:
			await scan("jump:" + place, player.global_position)
			print("FAKE_AUDIT jump %s (%s) fakes %d invisible %d, %d s" % [place, reply.substr(0, 60), fakes.size(), invisible.size(), (Time.get_ticks_msec() - t0) / 1000])
		if span:
			# 0.76 (`--only=...,bridgespan`): the long bridge between its two jumps, and the far bank past the checkpoint's
			# gate (shut behind, as play leaves it; the board held off).
			for at: Vector3 in SPAN_SPOTS:
				player.reset_motion(m.Street.ORIGIN + at)
				session.team[session.local_id()].pos = player.global_position
				await frames(12)
				_quiet()
				await scan("span:%d,%d" % [int(at.x), int(at.z)], player.global_position)
			m.flags.bridge_gate = true
			m.outer_street._gate_wait = 9999.0
			for at: Vector3 in BANK_SPOTS:
				player.reset_motion(m.Street.ORIGIN + at)
				session.team[session.local_id()].pos = player.global_position
				await frames(220)
				_quiet()
				await scan("bank:%d,%d" % [int(at.x), int(at.z)], player.global_position)
			print("FAKE_AUDIT bridge span and far bank: fakes %d invisible %d" % [fakes.size(), invisible.size()])
	if places:
		# (After the jumps: from the hospital, with nothing put away. Alone (--places-only): from the run's start, every
		# place ahead built or woken by the map jump itself, so the town's places are open too.)
		if jumps and last_jump != "hosproof":
			m.debug_command(1, "jump hosproof")
			await settle()
		for pl: Array in m.places():
			var key := str(pl[0])
			if not only.is_empty() and not ("go:" + key) in only: continue
			var why: String = m.place_closed(key)
			if why != "":
				print("FAKE_AUDIT skip %s: %s" % [key, why])
				continue
			m.debug_command(1, "go " + key + " me")
			await frames(40)
			_quiet()
			await scan("go:" + key, player.global_position)
			print("FAKE_AUDIT go %s fakes %d invisible %d" % [key, fakes.size(), invisible.size()])
	var groups := [["fakes", _clusters(fakes)], ["invisible", _clusters(invisible)]]
	# (Written before the pictures too: a long picture run that dies still leaves the findings.)
	_write(groups)
	if views:
		for g: Array in groups: await _cluster_views(str(g[0]), g[1])
		_write(groups)
	print("FAKE_AUDIT done: %d scans, %d fake spots, %d invisible spots, %d s" % [scans, fakes.size(), invisible.size(), (Time.get_ticks_msec() - t0) / 1000])
	quit(0)

## The infected put down (their bodies are not walls).
func _quiet() -> void:
	for k in m.enemies.keys():
		if is_instance_valid(m.enemies[k]) and not m.enemies[k].has_meta("boss"): m.enemies[k].queue_free()
		m.enemies.erase(k)

# ---------------------------------------------------------------- the drawn twins

## 0: not drawn as a surface (skip), 1: drawn but soft or see-through (ANY), 2: drawn solid (SOLID and ANY).
## (Every render layer counts: the player's camera sees them all, and outdoor meshes are on layer 2.)
func _kind(gi: GeometryInstance3D) -> int:
	var mesh: Mesh = _mesh_of(gi)
	if mesh == null or not gi.is_visible_in_tree(): return 0
	if (gi.layers & 0xFFFFF) == 0: return 0
	var n: Node = gi
	while n != null and n != game:
		if n is CharacterBody3D or n is Skeleton3D or n is PhysicalBone3D or n == player: return 0
		n = n.get_parent()
	var words := _tokens(str(gi.name) + " " + str(gi.get_parent().name) + " " + str(mesh.resource_name))
	for w: String in SKIP_WORDS:
		if words.has(w): return 0
	var mat: Material = gi.material_override
	if mat == null and mesh.get_surface_count() > 0:
		mat = (gi as MeshInstance3D).get_active_material(0) if gi is MeshInstance3D else mesh.surface_get_material(0)
	var see_through := false
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		if bm.blend_mode != BaseMaterial3D.BLEND_MODE_MIX: return 0
		if bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and bm.emission_enabled: return 0
		if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and bm.albedo_color.a < .5: see_through = true
	for w: String in SOFT_WORDS:
		if words.has(w): return 1
	return 1 if see_through else 2

var _word_re: RegEx
## The lower-case words of a name ("Bank tree5/island_tree_02" -> bank, tree, island, tree).
func _tokens(text: String) -> Dictionary:
	if _word_re == null:
		_word_re = RegEx.new()
		_word_re.compile("[a-z]+")
	var out := {}
	for m: RegExMatch in _word_re.search_all(text.to_lower()): out[m.get_string()] = true
	return out

func _mesh_of(gi: GeometryInstance3D) -> Mesh:
	if gi is MeshInstance3D: return (gi as MeshInstance3D).mesh
	if gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null: return (gi as MultiMeshInstance3D).multimesh.mesh
	return null

## The drawn faces in the node's own space (every instance of a MultiMesh).
func _faces_of(gi: GeometryInstance3D) -> PackedVector3Array:
	var mesh := _mesh_of(gi)
	var faces := mesh.get_faces()
	if gi is MeshInstance3D: return faces
	var mm := (gi as MultiMeshInstance3D).multimesh
	var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	if faces.size() * count > 900000: return PackedVector3Array()
	var out := PackedVector3Array()
	out.resize(faces.size() * count)
	var k := 0
	for i in count:
		var xf := mm.get_instance_transform(i)
		for v: Vector3 in faces:
			out[k] = xf * v
			k += 1
	return out

## Where a MultiMesh's instances are now (0 for a mesh).
func _sig(gi: GeometryInstance3D) -> float:
	if not gi is MultiMeshInstance3D: return 0.0
	var mm := (gi as MultiMeshInstance3D).multimesh
	var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	var sum := float(count)
	for i in count:
		var o := mm.get_instance_transform(i)
		sum += o.origin.x * 1.3 + o.origin.y * 2.1 + o.origin.z * .7 + o.basis.x.x + o.basis.z.y
	return sum

func _box_of(gi: GeometryInstance3D) -> AABB:
	return gi.global_transform * gi.get_aabb()

func _twin(gi: GeometryInstance3D) -> StaticBody3D:
	var faces := _faces_of(gi)
	if faces.size() < 3 or faces.size() > 900000: return null
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.collision_layer = PROXY_ANY
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.set_meta("mesh", gi)
	root.add_child(body)
	body.global_transform = gi.global_transform
	return body

## Twins for every drawn mesh in `box`, as it stands now (shown or hidden, where it is).
func _twins(box: AABB) -> void:
	for node in game.find_children("*", "GeometryInstance3D", true, false):
		if not (node is MeshInstance3D or node is MultiMeshInstance3D): continue
		var mi := node as GeometryInstance3D
		var id := mi.get_instance_id()
		var have: Array = proxies.get(id, [])
		var kind := _kind(mi)
		if kind > 0:
			if not _box_of(mi).intersects(box): kind = 0
		if kind == 0:
			if not have.is_empty() and is_instance_valid(have[0]): (have[0] as StaticBody3D).collision_layer = 0
			continue
		var t: StaticBody3D
		# (A MultiMesh whose instances move, the school's chairs drawn by their floor's MultiMesh: a new twin.)
		var sig := _sig(mi)
		if not have.is_empty() and is_instance_valid(have[0]) and have.size() > 2 and have[2] != sig:
			(have[0] as StaticBody3D).queue_free()
			have = []
		if have.is_empty() or not is_instance_valid(have[0]):
			t = _twin(mi)
			if t == null: continue
			proxies[id] = [t, mi, sig]
		else:
			t = have[0]
			if not t.global_transform.is_equal_approx(mi.global_transform): t.global_transform = mi.global_transform
		t.collision_layer = PROXY_ANY | (PROXY if kind == 2 else 0)

# ---------------------------------------------------------------- the scan

func scan(label: String, at: Vector3) -> void:
	scans += 1
	# (One floor: the school and the hospital draw only the floors round the viewer; another floor has its own scan.)
	var box := AABB(at - Vector3(radius, 2.6, radius), Vector3(radius * 2.0, 5.8, radius * 2.0))
	_twins(box.grow(2.0))
	await frames(2)
	space = player.get_world_3d().direct_space_state
	q_phys.exclude = [player.get_rid()]
	var dirs: Array = []
	for i in 8: dirs.append(Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)))
	# Every floor in every column of the box, then only those a body gets to from where the squad stands (walking, a
	# step or a climb up to chest height, a drop down) count: a roof nobody reaches or the inside of a solid is not play.
	var cols := {}
	var nx := int(box.size.x / step) + 1
	var nz := int(box.size.z / step) + 1
	for ix in nx:
		for iz in nz:
			var f: Array = _floors(box.position.x + ix * step, box.position.z + iz * step, box.end.y, box.position.y)
			if not f.is_empty(): cols[Vector2i(ix, iz)] = f
	var start := Vector2i(roundi((at.x - box.position.x) / step), roundi((at.z - box.position.z) / step))
	var seen := {}
	var queue: Array = []
	var best := -1
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var c := start + Vector2i(dx, dz)
			if not cols.has(c): continue
			for k in (cols[c] as Array).size():
				if absf((cols[c][k] as Vector3).y - at.y) < 1.2:
					seen[Vector3i(c.x, c.y, k)] = true
					queue.append(Vector3i(c.x, c.y, k))
	while not queue.is_empty():
		var n: Vector3i = queue.pop_back()
		var p: Vector3 = cols[Vector2i(n.x, n.y)][n.z]
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c := Vector2i(n.x, n.y) + o
			if not cols.has(c): continue
			var list: Array = cols[c]
			for k in list.size():
				var key := Vector3i(c.x, c.y, k)
				if seen.has(key): continue
				var q: Vector3 = list[k]
				var dy := q.y - p.y
				if dy > 1.25 or dy < -3.0: continue
				if not _passable(p, q, dy): continue
				seen[key] = true
				queue.append(key)
	var points := 0
	for key: Vector3i in seen:
		var floor_at: Vector3 = cols[Vector2i(key.x, key.y)][key.z]
		points += 1
		for h: float in LEVELS:
			for d: Vector3 in dirs:
				_ray(label, floor_at + Vector3.UP * h, d, h)
	print("FAKE_AUDIT scanned %s: %d spots reached of %d columns" % [label, points, cols.size()])

## From floor `p` to the next column's floor `q` (`dy` up or down): nothing solid across at the body's height above
## the higher of the two.
func _passable(p: Vector3, q: Vector3, dy: float) -> bool:
	var top := maxf(p.y, q.y)
	for h in [.5, 1.1, 1.65]:
		q_phys.from = Vector3(p.x, top + h, p.z)
		q_phys.to = Vector3(q.x, top + h, q.z)
		var hit := space.intersect_ray(q_phys)
		if not hit.is_empty() and not _figure(hit.collider): return false
	# A climb up: the edge has to be grabbed from below (nothing over the start at the body's height).
	if dy > .45:
		q_phys.from = p + Vector3.UP * .1
		q_phys.to = p + Vector3.UP * (dy + 1.7)
		if not space.intersect_ray(q_phys).is_empty(): return false
	return true

## Where a body can stand in the column at x, z (top down): floors that face up, with head room.
func _floors(x: float, z: float, top: float, bottom: float) -> Array:
	var out: Array = []
	var y := top
	for i in 8:
		q_phys.from = Vector3(x, y, z)
		q_phys.to = Vector3(x, bottom, z)
		var hit := space.intersect_ray(q_phys)
		if hit.is_empty(): break
		var p: Vector3 = hit.position
		if (hit.normal as Vector3).y > .7 and not _figure(hit.collider):
			q_phys.from = p + Vector3.UP * .05
			q_phys.to = p + Vector3.UP * 1.75
			if space.intersect_ray(q_phys).is_empty(): out.append(p)
		y = p.y - .08
		if y <= bottom: break
	return out

func _figure(c: Object) -> bool:
	return c is CharacterBody3D or c is PhysicalBone3D

func _ray(label: String, from: Vector3, d: Vector3, h: float) -> void:
	var to := from + d * REACH
	q_phys.from = from
	q_phys.to = to
	var ph := space.intersect_ray(q_phys)
	if not ph.is_empty() and _figure(ph.collider): ph = {}
	q_draw.from = from
	q_draw.to = to
	var dh := space.intersect_ray(q_draw)
	var pd := from.distance_to(ph.position) if not ph.is_empty() else INF
	var dd := from.distance_to(dh.position) if not dh.is_empty() else INF
	# FAKE: something solid drawn first, the body going on through it, and no collider close by it either.
	if dd < REACH and pd > dd + SLACK:
		if _near(dh.position, NEAR_SOLID, q_phys.collision_mask): return
		var mi = (dh.collider as Node).get_meta("mesh") if (dh.collider as Node).has_meta("mesh") else null
		if mi == null or not is_instance_valid(mi): return
		var f := _note(fakes, str(game.get_path_to(mi)), label, dh.position, h, mi, from, d)
		if mi is MeshInstance3D:
			var who := _who(mi, dh.position)
			if who != "": f.whos[who] = int(f.whos.get(who, 0)) + 1
		return
	# INVISIBLE: the body stopped where nothing at all is drawn (not glass, not a railing's bars, not wire).
	if pd < REACH:
		q_any.from = from
		q_any.to = to
		var ah := space.intersect_ray(q_any)
		var ad := from.distance_to(ah.position) if not ah.is_empty() else INF
		if ad <= pd + SLACK: return
		if _near(ph.position, NEAR_DRAWN, PROXY_ANY): return
		var c: Node = ph.collider
		var key := str(game.get_path_to(c)) if c.is_inside_tree() and game.is_ancestor_of(c) else str(c.name)
		key += "#%d" % int(ph.shape)
		var f := _note(invisible, key, label, ph.position, h, c, from, d, int(ph.shape))
		# (How far behind the collider's face the first drawn thing is on this ray: a box a hand's width proud of a
		# wall, or nothing drawn within reach at all, 9.)
		var gap := minf(ad - pd, 9.0)
		f.gap_n = int(f.get("gap_n", 0)) + 1
		f.gap_sum = float(f.get("gap_sum", 0.0)) + gap

## Anything on `mask` within `r` of `at`.
func _near(at: Vector3, r: float, mask: int) -> bool:
	_ball.radius = r
	q_near.transform = Transform3D(Basis.IDENTITY, at)
	q_near.collision_mask = mask
	q_near.exclude = [player.get_rid()]
	return not space.intersect_shape(q_near, 1).is_empty()

## A finding per node and 2 m cell (one merged mesh, or one body's many shapes, can be wrong in many places).
func _note(into: Dictionary, node_key: String, label: String, at: Vector3, h: float, node: Node, from: Vector3, d: Vector3, shape := -1) -> Dictionary:
	var cell := Vector3i(floori(at.x / CELL), floori(at.y / CELL), floori(at.z / CELL))
	var key := "%s@%d,%d,%d" % [node_key, cell.x, cell.y, cell.z]
	var f: Dictionary = into.get(key, {})
	if f.is_empty():
		f = {"key": key, "node": node_key, "rays": 0, "lo": at, "hi": at, "heights": {}, "scans": {}, "whos": {}, "class": node.get_class(),
			"names": _names(node), "spot": from, "dir": d, "new_in": label}
		if node is GeometryInstance3D and _mesh_of(node) != null:
			var gi := node as GeometryInstance3D
			var b: AABB = _box_of(gi)
			f["mesh_box"] = [_l(b.position), _r(b.size)]
			f["mesh"] = str(_mesh_of(gi).resource_name)
		if shape >= 0 and node is CollisionObject3D:
			var co := node as CollisionObject3D
			var sn = co.shape_owner_get_owner(co.shape_find_owner(shape))
			if sn is CollisionShape3D:
				var cs := sn as CollisionShape3D
				f["shape"] = cs.shape.get_class()
				var info := {"centre": _l(cs.global_position), "yaw": snappedf(cs.global_rotation.y, .01), "name": str(cs.name)}
				if cs.shape is BoxShape3D: info["size"] = _r((cs.shape as BoxShape3D).size)
				f["shape_box"] = info
		into[key] = f
	f.rays = int(f.rays) + 1
	f.lo = (f.lo as Vector3).min(at)
	f.hi = (f.hi as Vector3).max(at)
	f.heights[str(h)] = int(f.heights.get(str(h), 0)) + 1
	f.scans[label] = true
	return f

# ---------------------------------------------------------------- who drew it

const TCELL := 4.0
var _tcells := {}
var _tdone := 0

## The line that laid the box kit piece drawn at `at` in `mi` (the smallest traced piece holding the point), or "".
func _who(mi: MeshInstance3D, at: Vector3) -> String:
	var all: Array = InteriorBoxKit.traced
	while _tdone < all.size():
		var e: Array = all[_tdone]
		var size: Vector3 = e[1]
		var bb: AABB = (e[0] as Transform3D) * AABB(-size * .5, size)
		for x in range(floori(bb.position.x / TCELL), floori(bb.end.x / TCELL) + 1):
			for y in range(floori(bb.position.y / TCELL), floori(bb.end.y / TCELL) + 1):
				for z in range(floori(bb.position.z / TCELL), floori(bb.end.z / TCELL) + 1):
					var c := Vector3i(x, y, z)
					if not _tcells.has(c): _tcells[c] = []
					(_tcells[c] as Array).append(_tdone)
		_tdone += 1
	var p: Vector3 = mi.global_transform.affine_inverse() * at
	var cell := Vector3i(floori(p.x / TCELL), floori(p.y / TCELL), floori(p.z / TCELL))
	var best := ""
	var best_v := INF
	# (Only the kits this mesh was made of: districts share local coordinates.)
	var kits: Array = mi.mesh.get_meta("kits", []) if mi.mesh != null else []
	if kits.is_empty(): return ""
	for i: int in _tcells.get(cell, []):
		var e: Array = all[i]
		if not e[3] in kits: continue
		var size: Vector3 = e[1]
		var q: Vector3 = (e[0] as Transform3D).affine_inverse() * p
		if absf(q.x) > size.x * .5 + .04 or absf(q.y) > size.y * .5 + .04 or absf(q.z) > size.z * .5 + .04: continue
		var v := size.x * size.y * size.z
		if v < best_v:
			best_v = v
			best = "%s [%s %s]" % [e[2], str(_r(size)), str(_l(mi.global_transform * (e[0] as Transform3D).origin))]
	return best

## The node's own name and its named parents (the code's roots: "Pile-up", "bus_walk", "Station" ...).
func _names(n: Node) -> String:
	var parts: Array = []
	var k := n
	while k != null and k != game and parts.size() < 5:
		var nm := str(k.name)
		if not nm.begins_with("@"): parts.push_front(nm)
		k = k.get_parent()
	return "/".join(parts)

# ---------------------------------------------------------------- clusters and pictures

## The 2 m findings of one node that touch merged into one: a wall, a door, a box collider.
func _clusters(spots: Dictionary) -> Array:
	var by_node := {}
	for key: String in spots:
		var f: Dictionary = spots[key]
		if not by_node.has(f.node): by_node[f.node] = []
		(by_node[f.node] as Array).append(f)
	var out: Array = []
	for node: String in by_node:
		var list: Array = by_node[node]
		var left := list.duplicate()
		while not left.is_empty():
			var group: Array = [left.pop_back()]
			var grew := true
			while grew:
				grew = false
				for i in range(left.size() - 1, -1, -1):
					var g: Dictionary = left[i]
					for h: Dictionary in group:
						if _touch(g, h):
							group.append(g)
							left.remove_at(i)
							grew = true
							break
			var c := {"node": node, "names": group[0].names, "class": group[0].class, "rays": 0, "spots": group.size(), "whos": {},
				"lo": group[0].lo, "hi": group[0].hi, "scans": {}, "heights": {}, "shapes": [], "spot": group[0].spot, "dir": group[0].dir}
			var best := 0
			for g: Dictionary in group:
				c.rays = int(c.rays) + int(g.rays)
				c.lo = (c.lo as Vector3).min(g.lo)
				c.hi = (c.hi as Vector3).max(g.hi)
				for k in g.scans: c.scans[k] = true
				for k in g.heights: c.heights[k] = int(c.heights.get(k, 0)) + int(g.heights[k])
				for k in g.get("whos", {}): c.whos[k] = int(c.whos.get(k, 0)) + int(g.whos[k])
				c.gap_n = int(c.get("gap_n", 0)) + int(g.get("gap_n", 0))
				c.gap_sum = float(c.get("gap_sum", 0.0)) + float(g.get("gap_sum", 0.0))
				if g.has("shape_box") and not g.shape_box in c.shapes: (c.shapes as Array).append(g.shape_box)
				if g.has("mesh_box"): c["mesh_box"] = g.mesh_box
				if g.has("mesh"): c["mesh"] = g.mesh
				if int(g.rays) > best:
					best = int(g.rays)
					c.spot = g.spot
					c.dir = g.dir
			out.append(c)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.rays) > int(b.rays))
	return out

func _touch(a: Dictionary, b: Dictionary) -> bool:
	var ab := AABB(a.lo, (a.hi as Vector3) - (a.lo as Vector3)).grow(CELL * .75)
	return ab.intersects(AABB(b.lo, (b.hi as Vector3) - (b.lo as Vector3)).grow(.01))

var _marker: MeshInstance3D
var _edges: MeshInstance3D
var _cam: Camera3D

## A picture of each cluster with enough rays, from where its strongest ray left, a few steps back: drawn and walked
## through red, invisible blue (see-through, outlined).
func _cluster_views(kind: String, list: Array) -> void:
	var colour := Color(1, .12, .1) if kind == "fakes" else Color(.15, .65, 1)
	var n := 0
	for c: Dictionary in list:
		if int(c.rays) < MIN_RAYS * 2: continue
		n += 1
		var lo: Vector3 = c.lo
		var hi: Vector3 = c.hi
		var centre := (lo + hi) * .5
		var spot: Vector3 = c.spot
		var d: Vector3 = c.dir
		player.reset_motion(spot - Vector3.UP * .4)
		for i in 8: await physics_frame
		space = player.get_world_3d().direct_space_state
		var eye := spot - d * 4.5 + Vector3.UP * .6
		q_phys.from = spot + Vector3.UP * .2
		q_phys.to = eye
		var hit := space.intersect_ray(q_phys)
		if not hit.is_empty(): eye = (hit.position as Vector3) + d * .25
		if _cam == null:
			_cam = Camera3D.new()
			_cam.fov = 80.0
			_cam.far = 300.0
			root.add_child(_cam)
			_marker = MeshInstance3D.new()
			_marker.mesh = BoxMesh.new()
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.no_depth_test = true
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_marker.material_override = mat
			root.add_child(_marker)
			_edges = MeshInstance3D.new()
			_edges.mesh = ImmediateMesh.new()
			var em := StandardMaterial3D.new()
			em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			em.no_depth_test = true
			em.vertex_color_use_as_albedo = true
			_edges.material_override = em
			root.add_child(_edges)
			# (The night is dark: a fill light at the lens so the picture shows what is drawn.)
			var fill := OmniLight3D.new()
			fill.light_energy = 2.5
			fill.omni_range = 30.0
			fill.shadow_enabled = false
			_cam.add_child(fill)
		var size := (hi - lo).abs() + Vector3(.12, .12, .12)
		(_marker.material_override as StandardMaterial3D).albedo_color = Color(colour, .06)
		(_marker.mesh as BoxMesh).size = size
		_marker.global_position = centre
		_marker.visible = true
		var im := _edges.mesh as ImmediateMesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		var a0 := centre - size * .5
		for e: Array in [[0,1],[1,3],[3,2],[2,0],[4,5],[5,7],[7,6],[6,4],[0,4],[1,5],[2,6],[3,7]]:
			for k: int in e:
				im.surface_set_color(colour)
				im.surface_add_vertex(a0 + Vector3(size.x * float(k & 1), size.y * float((k >> 1) & 1), size.z * float((k >> 2) & 1)))
		im.surface_end()
		_edges.visible = true
		_cam.current = true
		_cam.global_position = eye
		if (centre - eye).length() > .05 and absf((centre - eye).normalized().y) < .98: _cam.look_at(centre, Vector3.UP)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_viewport().get_texture().get_image()
		img.resize(960, 540)
		img.convert(Image.FORMAT_RGB8)
		var file := "%s_%03d.jpg" % [kind, n]
		img.save_jpg(ProjectSettings.globalize_path(out_dir).path_join(file), .85)
		c["view"] = file
		_marker.visible = false
		_edges.visible = false
	if _cam != null: _cam.current = false

# ---------------------------------------------------------------- out

## Street-local (Store Road on), rounded.
func _l(p: Vector3) -> Array:
	var l: Vector3 = p - m.Street.ORIGIN
	return [snappedf(l.x, .1), snappedf(l.y, .1), snappedf(l.z, .1)]

func _r(v: Vector3) -> Array: return [snappedf(v.x, .1), snappedf(v.y, .1), snappedf(v.z, .1)]

func _write(groups: Array) -> void:
	for g: Array in groups:
		var list: Array = []
		for c: Dictionary in g[1]:
			var o := c.duplicate()
			o.scans = (c.scans as Dictionary).keys()
			o.lo = _l(c.lo)
			o.hi = _l(c.hi)
			o.spot = _l(c.spot)
			o.dir = _r(c.dir)
			list.append(o)
		var path := ProjectSettings.globalize_path(out_dir).path_join("%s.json" % g[0])
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(list, "  "))
		file.close()
		var strong := list.filter(func(f: Dictionary) -> bool: return int(f.rays) >= MIN_RAYS * 2).size()
		print("FAKE_AUDIT wrote %s (%d clusters, %d with %d+ rays)" % [path, list.size(), strong, MIN_RAYS * 2])
		for i in mini(40, list.size()):
			var f: Dictionary = list[i]
			print("FAKE_AUDIT %s %4d rays %2d spots  %s  %s..%s  in %s" % [g[0], int(f.rays), int(f.spots), str(f.names), str(f.lo), str(f.hi), str((f.scans as Array).slice(0, 2))])
