extends SceneTree
## 0.72: a plan cut of a region at body height, for fitting bounds to what is drawn. In the squad game at a jump:
## every drawn mesh near the region gets a twin (as in tests/fake_audit.gd); level rays sweep the region in rows and
## columns at one height and note where they cross a drawn surface (solid, or soft: cloth, leaves, wire) and where
## they cross what stops a player. The floor a body reaches from a start spot (walking, steps, small climbs) is
## flood-filled. Written as JSON (street-local) for tools/plan_section.py to draw.
##   godot --path game --script res://tests/plan_section.gd -- --region=x0,z0,x1,z1 [--jump=dodong] [--h=1.05]
##       [--step=.1] [--start=x,z] [--out=<file.json>] [--no-twins]
const PROXY := 1 << 29
const PROXY_ANY := 1 << 28
const SKIP_WORDS := ["glow", "glows", "fog", "mist", "cloud", "clouds", "sky", "star", "stars", "moon", "rain", "smoke",
	"spark", "sparks", "blood", "stain", "stains", "smear", "smears", "spatter", "splat", "pool", "drip", "drips",
	"decal", "decals", "shine", "halo", "dust", "particle", "particles", "trail", "marker", "bodycam", "muzzle",
	"twinkle", "spin", "flame", "flames", "moonbeam", "beam", "beams", "cone", "cones"]
const SOFT_WORDS := ["litter", "paper", "papers", "wire", "wires", "cable", "cables", "strap", "straps", "vine", "vines",
	"leaf", "leaves", "foliage", "grass", "weed", "weeds", "laundry", "curtain", "curtains", "banner", "flag", "cobweb",
	"trash", "trashbag", "garbage", "bag", "bags", "cloth", "rag", "rags", "tarp", "net", "nets", "plant", "plants",
	"shrub", "shrubs", "fern", "ferns", "reed", "reeds", "bamboo", "banana", "palm", "tree", "trees", "frond", "fronds"]

var game
var m
var player
var space: PhysicsDirectSpaceState3D
var q: PhysicsRayQueryParameters3D

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

func settle() -> void:
	await frames(45)
	for i in 1500:
		var s = game.coop
		var cs = s.get("_chapter_screen")
		var busy: bool = s.get("_catching") == true or s.get("board_open") == true or s.mission.unloading()
		if s.board_open:
			for id: int in s.team: s.team[id].next_ready = true
			s._board_ready()
		if not busy and (cs == null or not cs.visible): break
		await process_frame
	await frames(20)

func run() -> void:
	var region := Rect2(55.0, -100.0, 60.0, 65.0)
	var jump := "dodong"
	var h := 1.05
	var step := .1
	var start := Vector2(INF, INF)
	var out := "res://../work/v73/plan.json"
	var twins := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--region="):
			var p := a.trim_prefix("--region=").split(",")
			region = Rect2(float(p[0]), float(p[1]), float(p[2]) - float(p[0]), float(p[3]) - float(p[1]))
		elif a.begins_with("--jump="): jump = a.trim_prefix("--jump=")
		elif a.begins_with("--h="): h = float(a.trim_prefix("--h="))
		elif a.begins_with("--step="): step = float(a.trim_prefix("--step="))
		elif a.begins_with("--start="):
			var p := a.trim_prefix("--start=").split(",")
			start = Vector2(float(p[0]), float(p[1]))
		elif a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a == "--no-twins": twins = false
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	current_scene = game
	await frames(40)
	game.capturing = true
	var s = game.coop
	s.host()
	s.start_game()
	await frames(25)
	m = s.mission
	s.harmless = true
	m.harmless = true
	m.keep_all = true
	m.flags.keep_all = true
	if jump != "":
		m.debug_command(1, "jump " + jump)
		await settle()
	player = game.player
	var o: Vector3 = m.Street.ORIGIN
	for k in m.enemies.keys():
		if is_instance_valid(m.enemies[k]) and not m.enemies[k].has_meta("boss"): m.enemies[k].queue_free()
		m.enemies.erase(k)
	# Stand at the start first (what is shown or hidden goes by where the player is), then park the player out of the
	# way (the body would show in the cut).
	if start.x != INF:
		player.reset_motion(o + Vector3(start.x, player.global_position.y - o.y + .3, start.y))
		s.team[s.local_id()].pos = player.global_position
		await frames(60)
	var here: Vector3 = player.global_position
	player.reset_motion(o + Vector3(region.position.x - 30.0, 40.0, region.position.y - 30.0))
	player.set_physics_process(false)
	await frames(3)
	space = player.get_world_3d().direct_space_state
	q = PhysicsRayQueryParameters3D.new()
	q.exclude = [player.get_rid()]
	q.collide_with_areas = false
	var phys_mask: int = player.collision_mask
	# The ground at the region's centre.
	q.collision_mask = phys_mask
	var mid := o + Vector3(region.get_center().x, 0, region.get_center().y)
	var ground_y: float = here.y
	q.from = mid + Vector3.UP * 30.0
	q.to = mid + Vector3.DOWN * 40.0
	# (The player stands on the ground after the jump; the region's middle can be under a roof.)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ground="): ground_y = o.y + float(a.trim_prefix("--ground="))
	print("PLAN ground y (world) %.3f, street-local %.3f; player was at %s" % [ground_y, ground_y - o.y, str(here - o)])
	var box := AABB(o + Vector3(region.position.x, 0, region.position.y) + Vector3(-2, ground_y - o.y - 1.0, -2),
		Vector3(region.size.x + 4, 8.0, region.size.y + 4))
	var n_twins := 0
	if twins:
		n_twins = _twins(box)
		await frames(3)
		space = player.get_world_3d().direct_space_state
	print("PLAN twins: %d" % n_twins)
	var y: float = ground_y + h
	var cuts := {"solid": [], "soft": [], "phys": []}
	var masks := {"solid": PROXY, "soft": PROXY_ANY, "phys": phys_mask}
	for kind: String in masks:
		q.collision_mask = masks[kind]
		var pts: Array = cuts[kind]
		var zz := region.position.y
		while zz <= region.end.y:
			_sweep(o + Vector3(region.position.x, y - o.y, zz), o + Vector3(region.end.x, y - o.y, zz), pts, o, kind == "phys")
			zz += step
		var xx := region.position.x
		while xx <= region.end.x:
			_sweep(o + Vector3(xx, y - o.y, region.position.y), o + Vector3(xx, y - o.y, region.end.y), pts, o, kind == "phys")
			xx += step
		print("PLAN %s crossings: %d" % [kind, pts.size()])
	# Colliders (boxes) in the region, as boxes.
	var boxes: Array = []
	for c in root.find_children("*", "CollisionShape3D", true, false):
		var cs := c as CollisionShape3D
		if cs.disabled or not cs.is_inside_tree() or not cs.shape is BoxShape3D: continue
		var body := cs.get_parent() as CollisionObject3D
		if body == null or (body.collision_layer & phys_mask) == 0: continue
		var p := cs.global_position - o
		var sz: Vector3 = (cs.shape as BoxShape3D).size * cs.global_transform.basis.get_scale()
		if not region.grow(maxf(sz.x, sz.z)).has_point(Vector2(p.x, p.z)): continue
		var lo := p.y - sz.y * .5
		var hi := p.y + sz.y * .5
		if hi < ground_y - o.y + .1 or lo > ground_y - o.y + 2.2: continue
		var bx := cs.global_transform.basis.orthonormalized()
		var corners: Array = []
		for k in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
			var w: Vector3 = p + bx * (k * sz * .5)
			corners.append([snappedf(w.x, .01), snappedf(w.z, .01)])
		boxes.append({"path": str(cs.get_path()).replace("/root/Main/", ""), "corners": corners,
			"y": [snappedf(lo, .01), snappedf(hi, .01)], "c": [snappedf(p.x, .01), snappedf(p.y, .01), snappedf(p.z, .01)],
			"s": [snappedf(sz.x, .01), snappedf(sz.y, .01), snappedf(sz.z, .01)]})
	# Where a body gets to from the start (default: where the jump left the player).
	var st := Vector2(here.x - o.x, here.z - o.z) if start.x == INF else start
	var cellsz := .25
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--climb="): _climb = float(a.trim_prefix("--climb="))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cell="): cellsz = float(a.trim_prefix("--cell="))
	var reach := _reach(region, o, ground_y, st, cellsz, phys_mask)
	print("PLAN reached cells: %d" % reach.size())
	var places: Array = []
	if m.has_method("places"):
		pass
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"region": [region.position.x, region.position.y, region.end.x, region.end.y], "h": h,
		"ground": ground_y - o.y, "cuts": cuts, "boxes": boxes, "reach": reach, "reach_step": cellsz, "start": [st.x, st.y],
		"origin": [o.x, o.y, o.z]}))
	f.close()
	print("PLAN written ", ProjectSettings.globalize_path(out))
	quit(0)

## Every crossing of the line a..b (rays hop on past each hit).
func _sweep(a: Vector3, b: Vector3, pts: Array, o: Vector3, phys: bool) -> void:
	var from := a
	var dir := (b - a).normalized()
	for i in 400:
		q.from = from
		q.to = b
		var hit := space.intersect_ray(q)
		if hit.is_empty(): return
		var c = hit.collider
		if phys and (c is CharacterBody3D or c is PhysicalBone3D or c is RigidBody3D):
			from = (hit.position as Vector3) + dir * .02
			continue
		var p: Vector3 = hit.position - o
		pts.append([snappedf(p.x, .01), snappedf(p.z, .01)])
		from = (hit.position as Vector3) + dir * .02
		if from.distance_to(a) >= a.distance_to(b): return

## Flood fill of floor cells a body reaches (one floor per cell near the ground; steps up to .45 m, drops any).
var _body_q: PhysicsShapeQueryParameters3D
var _climb := .45
func _reach(region: Rect2, o: Vector3, ground_y: float, st: Vector2, cell: float, mask: int) -> Array:
	q.collision_mask = mask
	var cap := CapsuleShape3D.new()
	cap.radius = .3
	cap.height = 1.4
	_body_q = PhysicsShapeQueryParameters3D.new()
	_body_q.shape = cap
	_body_q.exclude = [player.get_rid()]
	var floors := {}
	var nx := int(region.size.x / cell) + 1
	var nz := int(region.size.y / cell) + 1
	for ix in nx:
		for iz in nz:
			var x := region.position.x + ix * cell
			var z := region.position.y + iz * cell
			q.from = o + Vector3(x, ground_y - o.y + (2.6 if _climb > .45 else 2.0), z)
			q.to = o + Vector3(x, ground_y - o.y - 1.5, z)
			var hit := space.intersect_ray(q)
			if hit.is_empty() or (hit.normal as Vector3).y < .7: continue
			if (hit.position as Vector3).y > ground_y + maxf(1.2, _climb + .1): continue
			var p: Vector3 = hit.position
			q.from = p + Vector3.UP * .05
			q.to = p + Vector3.UP * 1.7
			if not space.intersect_ray(q).is_empty(): continue
			# Room for a body (the player's capsule) standing there.
			_body_q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * .95)
			_body_q.collision_mask = mask
			if not space.intersect_shape(_body_q, 1).is_empty(): continue
			floors[Vector2i(ix, iz)] = p
	var s := Vector2i(roundi((st.x - region.position.x) / cell), roundi((st.y - region.position.y) / cell))
	var best := s
	var bd := INF
	for k: Vector2i in floors:
		var d := (k - s).length()
		if d < bd:
			bd = d
			best = k
	var seen := {best: true}
	var queue: Array = [best]
	while not queue.is_empty():
		var n: Vector2i = queue.pop_back()
		var p: Vector3 = floors[n]
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c := n + d
			if seen.has(c) or not floors.has(c): continue
			var qp: Vector3 = floors[c]
			if qp.y - p.y > _climb: continue
			if qp.y - p.y > .45:
				# A climb (the mantle): head room over the start up to the top, and the edge within reach.
				q.from = p + Vector3.UP * .1
				q.to = p + Vector3.UP * (qp.y - p.y + 1.7)
				var over := space.intersect_ray(q)
				if not over.is_empty() and not (over.collider is CharacterBody3D or over.collider is PhysicalBone3D or over.collider is RigidBody3D): continue
			var top := maxf(p.y, qp.y)
			var ok := true
			for hh in [.5, 1.1, 1.65]:
				q.from = Vector3(p.x, top + hh, p.z)
				q.to = Vector3(qp.x, top + hh, qp.z)
				var hit := space.intersect_ray(q)
				if not hit.is_empty() and not (hit.collider is CharacterBody3D or hit.collider is PhysicalBone3D or hit.collider is RigidBody3D):
					ok = false
					break
			if not ok: continue
			seen[c] = true
			queue.append(c)
	var out: Array = []
	for k: Vector2i in seen:
		out.append([snappedf(region.position.x + k.x * cell, .01), snappedf(region.position.y + k.y * cell, .01)])
	return out

# ---------------------------------------------------------------- drawn twins (as tests/fake_audit.gd)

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
func _tokens(text: String) -> Dictionary:
	if _word_re == null:
		_word_re = RegEx.new()
		_word_re.compile("[a-z]+")
	var out := {}
	for mm: RegExMatch in _word_re.search_all(text.to_lower()): out[mm.get_string()] = true
	return out

func _mesh_of(gi: GeometryInstance3D) -> Mesh:
	if gi is MeshInstance3D: return (gi as MeshInstance3D).mesh
	if gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null: return (gi as MultiMeshInstance3D).multimesh.mesh
	return null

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

func _twins(box: AABB) -> int:
	var n := 0
	for node in game.find_children("*", "GeometryInstance3D", true, false):
		if not (node is MeshInstance3D or node is MultiMeshInstance3D): continue
		var gi := node as GeometryInstance3D
		var kind := _kind(gi)
		if kind == 0: continue
		if not (gi.global_transform * gi.get_aabb()).intersects(box): continue
		var faces := _faces_of(gi)
		if faces.size() < 3 or faces.size() > 900000: continue
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var body := StaticBody3D.new()
		body.collision_layer = PROXY_ANY | (PROXY if kind == 2 else 0)
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		root.add_child(body)
		body.global_transform = gi.global_transform
		n += 1
	return n
