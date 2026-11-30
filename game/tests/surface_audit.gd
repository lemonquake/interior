extends SceneTree
## 0.74: what is drawn, dumped for tools/surface_audit.py: every box and cylinder the district kits laid down (world
## box, material id, the lines that laid it, whether it touches anything solid that is not its own collider), and
## every model drawn there (its world box). The Python side finds faces drawn over each other in two materials
## (z-fighting: they flicker), pieces touching nothing at all (floating in the air), and pieces sunk or lost.
##   godot --headless --path game --script res://tests/surface_audit.gd -- [--jumps=hosproof,riptop] [--under=Hospital,Rip Room]
##       [--out=<file.json>]
var game
var session
var m
var out_path := "res://../work/v75/surface.json"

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
	var jumps: Array = ["hosproof", "riptop"]
	var under: Array = ["Hospital", "Rip Room"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jumps="): jumps = Array(a.trim_prefix("--jumps=").split(",", false))
		elif a.begins_with("--under="): under = Array(a.trim_prefix("--under=").split(",", false))
		elif a.begins_with("--out="): out_path = a.trim_prefix("--out=")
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
	var boxes: Array = []
	var models: Array = []
	var seen := {}
	for j: String in jumps:
		print("SURFACE_AUDIT jump ", j, " ", m.debug_command(1, "jump " + j))
		await settle()
		for k in m.enemies.keys():
			if is_instance_valid(m.enemies[k]) and not m.enemies[k].has_meta("boss"): m.enemies[k].queue_free()
			m.enemies.erase(k)
		await frames(5)
		_dump(under, boxes, models, seen)
		print("SURFACE_AUDIT after %s: %d boxes, %d models" % [j, boxes.size(), models.size()])
	var f := FileAccess.open(ProjectSettings.globalize_path(out_path), FileAccess.WRITE)
	f.store_string(JSON.stringify({"origin": _a(m.Street.ORIGIN), "boxes": boxes, "models": models}))
	f.close()
	print("SURFACE_AUDIT done ", ProjectSettings.globalize_path(out_path))
	quit(0)

func _a(v: Vector3) -> Array: return [snappedf(v.x, .001), snappedf(v.y, .001), snappedf(v.z, .001)]

func _under(n: Node, under: Array) -> String:
	var p := n
	while p != null and p != game:
		for u: String in under:
			if str(p.name) == u: return u
		p = p.get_parent()
	return ""

func _dump(under: Array, boxes: Array, models: Array, seen: Dictionary) -> void:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = 0x7FFFFFFF
	q.exclude = [game.player.get_rid()]
	var shape := BoxShape3D.new()
	q.shape = shape
	# The kit each mesh was made of: kit id -> [mesh, place].
	var holder := {}
	for mi: Node in game.find_children("*", "MeshInstance3D", true, false):
		var place := _under(mi, under)
		if place == "": continue
		var g := mi as MeshInstance3D
		if g.mesh == null: continue
		var kits: Array = g.mesh.get_meta("kits", [])
		if kits.is_empty():
			if not seen.has(g.get_instance_id()) and not (g.get_parent() is Skeleton3D) and g.is_visible_in_tree():
				seen[g.get_instance_id()] = true
				var ab: AABB = g.get_aabb()
				var xf: Transform3D = g.global_transform * Transform3D(Basis.IDENTITY, ab.get_center())
				models.append({"name": str(g.get_path()).get_slice("/", -1) + " " + str(g.mesh.resource_name), "path": str(g.get_path()), "place": place,
					"c": _a(xf.origin), "b": [_a(xf.basis.x), _a(xf.basis.y), _a(xf.basis.z)], "s": _a(ab.size), "phys": _touch(space, q, shape, xf, ab.size, null)})
			continue
		for k in kits: holder[k] = [g, place]
	for mmi: Node in game.find_children("*", "MultiMeshInstance3D", true, false):
		var place := _under(mmi, under)
		if place == "" or seen.has(mmi.get_instance_id()): continue
		seen[mmi.get_instance_id()] = true
		var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null: continue
		var ab: AABB = mm.mesh.get_aabb()
		for i in mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count:
			var xf: Transform3D = (mmi as Node3D).global_transform * mm.get_instance_transform(i) * Transform3D(Basis.IDENTITY, ab.get_center())
			models.append({"name": str(mmi.name) + " " + str(mm.mesh.resource_name), "path": str(mmi.get_path()), "place": place,
				"c": _a(xf.origin), "b": [_a(xf.basis.x), _a(xf.basis.y), _a(xf.basis.z)], "s": _a(ab.size), "phys": _touch(space, q, shape, xf, ab.size, null)})
	for e: Array in InteriorBoxKit.traced:
		var kit: int = e[3]
		if not holder.has(kit): continue
		var key := "%d|%s|%s" % [kit, str(e[0]), str(e[1])]
		if seen.has(key): continue
		seen[key] = true
		var g: MeshInstance3D = holder[kit][0]
		var xf: Transform3D = g.global_transform * (e[0] as Transform3D)
		var size: Vector3 = e[1]
		# (The scale in the kit's transform is the box's: sizes are along its own axes.)
		var b := xf.basis.orthonormalized()
		var sc := xf.basis.get_scale()
		size = size * sc
		boxes.append({"c": _a(xf.origin), "b": [_a(b.x), _a(b.y), _a(b.z)], "s": _a(size), "id": str(InteriorBoxKit.trace_ids.get(kit, "?")),
			"who": str(e[2]), "round": bool(e[4]) if e.size() > 4 else false, "place": holder[kit][1], "vis": g.is_visible_in_tree(),
			"phys": _touch(space, q, shape, Transform3D(b, xf.origin), size, g)})

## Whether a box (grown 3 cm all round) touches anything solid that is not its own collider (a collider the same size
## at the same place).
func _touch(space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, shape: BoxShape3D, xf: Transform3D, size: Vector3, _g) -> bool:
	shape.size = (size + Vector3.ONE * .06).max(Vector3.ONE * .07)
	q.transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	for hit: Dictionary in space.intersect_shape(q, 16):
		var body = hit.get("collider")
		if body == null or not (body is CollisionObject3D): continue
		if body is CharacterBody3D or body is PhysicalBone3D or body is RigidBody3D: continue
		var owner_id: int = (body as CollisionObject3D).shape_find_owner(int(hit.get("shape", 0)))
		var own = (body as CollisionObject3D).shape_owner_get_owner(owner_id)
		if own is CollisionShape3D and (own as CollisionShape3D).shape is BoxShape3D:
			var cs := own as CollisionShape3D
			var bs: Vector3 = ((cs.shape as BoxShape3D).size)
			if cs.global_position.distance_to(xf.origin) < .02 and (bs - size).length() < .03: continue
		return true
	return false
