extends SceneTree
## Survive the Night (0.85): the squad's cabin (scripts/coop/survive/cabin.gd) on its own in a clearing, turned and
## moved off the origin (nothing in it may lean on where it stands). Built twice: the first time it reads its files
## from disk, the second as the PC boot's preload leaves them. Prints its counts (meshes, draw surfaces, triangles,
## lights, colliders) and build times, checks its spots (stations' 1.8 m circles, spawn spots, all clear), walks a
## capsule round it (steps, deck, doors, workshop, bunk room, the stair to the terrace, against the rails), and saves
## renders by day and at dusk with its lamps lit (the two station spots marked by coloured boxes in the doorway view).
##   godot --path game --script res://tests/survive_cabin_views.gd -- --out=<dir> [--no-walk] [--no-views]
const CABIN := preload("res://scripts/coop/survive/cabin.gd")
var out := "user://"
var cabin: Node3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var cam: Camera3D
var markers: Array[Node3D] = []

func _initialize() -> void: run.call_deferred()

func _count(n: Node) -> Dictionary:
	var meshes := 0
	var surfaces := 0
	var tris := 0
	var shadowless := 0
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null: continue
		meshes += 1
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: shadowless += 1
		for s in mi.mesh.get_surface_count():
			surfaces += 1
			var arr := mi.mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += (idx.size() / 3) if idx != null else (arr[Mesh.ARRAY_VERTEX].size() / 3)
	var lights := n.find_children("*", "Light3D", true, false)
	var shadowed := 0
	for l in lights:
		if (l as Light3D).shadow_enabled: shadowed += 1
	return {"meshes": meshes, "surfaces": surfaces, "tris": tris, "shadowless": shadowless,
		"lights": lights.size(), "shadowed": shadowed,
		"colliders": n.find_children("*", "CollisionShape3D", true, false).size()}

func _env(dusk: bool) -> void:
	sky_mat.sky_top_color = Color(.36, .55, .82) if not dusk else Color(.1, .13, .26)
	sky_mat.sky_horizon_color = Color(.72, .78, .84) if not dusk else Color(.62, .4, .3)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = Color(.2, .22, .18) if not dusk else Color(.05, .05, .05)
	env.ambient_light_energy = 1.0 if not dusk else .3
	env.fog_light_color = sky_mat.sky_horizon_color
	sun.light_energy = 1.25 if not dusk else .12
	sun.light_color = Color(1.0, .96, .88) if not dusk else Color(1.0, .6, .4)
	sun.rotation_degrees = Vector3(-48, 35, 0) if not dusk else Vector3(-6, 70, 0)

func _shot(at: Vector3, look: Vector3, label: String, fov := 60.0, show_marks := false) -> void:
	for m in markers: m.visible = show_marks
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = fov
	cam.global_position = cabin.to_global(at)
	cam.look_at(cabin.to_global(look), Vector3.UP)
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .9)
	print("CABIN_VIEW ", out.path_join(label + ".jpg"))

func _mark(xf: Transform3D, size: Vector3, colour: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	cabin.add_child(mi)
	mi.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, size.y * .5, 0))
	# A short nose on the station's forward (-Z) side.
	var nose := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(.2, .2, .4)
	nose.mesh = nm
	nose.material_override = m
	mi.add_child(nose)
	nose.position = Vector3(0, .2, -size.z * .5 - .2)
	markers.append(mi)

func _ring_mark(at: Vector3, radius: float, colour: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = .02
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	cabin.add_child(mi)
	mi.position = at + Vector3(0, .03, 0)
	markers.append(mi)

## Is anything of the cabin's (Room layer) inside an upright cylinder at a local spot?
func _clear(space: PhysicsDirectSpaceState3D, at: Vector3, radius: float, y0: float, y1: float) -> Array:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = y1 - y0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 2
	q.transform = Transform3D(cabin.global_transform.basis, cabin.to_global(Vector3(at.x, (y0 + y1) * .5, at.z)))
	var names: Array = []
	for hit in space.intersect_shape(q, 16):
		var body := hit.collider as CollisionObject3D
		var owner_id := body.shape_find_owner(int(hit.shape))
		var node := body.shape_owner_get_owner(owner_id) as Node
		names.append(String(node.name))
	return names

func _walk(label: String, points: Array) -> void:
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = .3
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = .9
	body.add_child(shape)
	body.collision_layer = 0
	body.collision_mask = 2
	body.floor_max_angle = deg_to_rad(42.0)
	body.floor_snap_length = .4
	root.add_child(body)
	body.global_position = cabin.to_global(points[0])
	var ok := true
	for i in range(1, points.size()):
		var goal: Vector3 = points[i]
		var target := cabin.to_global(goal)
		var frames := 0
		var low := 99.0
		while frames < 60 * 12:
			await physics_frame
			var d := target - body.global_position
			d.y = 0.0
			if d.length() < .3: break
			var v := d.normalized() * 2.6
			body.velocity.x = v.x
			body.velocity.z = v.z
			body.velocity.y = -.5 if body.is_on_floor() else body.velocity.y - 9.8 / 60.0
			body.move_and_slide()
			low = minf(low, cabin.to_local(body.global_position).y)
			frames += 1
		var at := cabin.to_local(body.global_position)
		var reached := Vector2(at.x - goal.x, at.z - goal.z).length() < .45 and absf(at.y - goal.y) < .35
		if not reached: ok = false
		print("CABIN_WALK %s leg %d to %s: %s, at %s, %.1f s" % [label, i, goal, "reached" if reached else "STOPPED", at.snapped(Vector3.ONE * .01), frames / 60.0])
	body.queue_free()
	print("CABIN_WALK %s: %s" % [label, "all legs reached" if ok else "NOT ALL REACHED"])

## Walk at something that should stop it (a rail) and see it stopped there, still at the height it started.
func _blocked(label: String, from: Vector3, to: Vector3, stop_before: float) -> void:
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = .3
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = .9
	body.add_child(shape)
	body.collision_mask = 2
	body.collision_layer = 0
	body.floor_snap_length = .4
	root.add_child(body)
	body.global_position = cabin.to_global(from)
	var target := cabin.to_global(to)
	for f in 60 * 5:
		await physics_frame
		var d := target - body.global_position
		d.y = 0
		if d.length() < .2: break
		var v := d.normalized() * 3.0
		body.velocity = Vector3(v.x, -.5 if body.is_on_floor() else body.velocity.y - 9.8 / 60.0, v.z)
		body.move_and_slide()
	var at := cabin.to_local(body.global_position)
	var travelled := Vector2(at.x - from.x, at.z - from.z).length()
	var held := travelled < stop_before and absf(at.y - from.y) < .3
	print("CABIN_RAIL %s: %s, stopped at %s after %.2f m" % [label, "held" if held else "GOT THROUGH", at.snapped(Vector3.ONE * .01), travelled])
	body.queue_free()

func run() -> void:
	var walk := true
	var views := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a == "--no-walk": walk = false
		if a == "--no-views": views = false
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = .0025
	we.environment = env
	root.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	root.add_child(sun)
	_env(false)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = load("res://assets/outdoor/textures/leaves_forest_ground/albedo.jpg")
	gm.uv1_scale = Vector3(90, 90, 1)
	gm.roughness = .95
	ground.material_override = gm
	root.add_child(ground)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 2
	var floor_shape := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(300, 1, 300)
	floor_shape.shape = fb
	floor_shape.position.y = -.5
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	cam = Camera3D.new()
	cam.far = 500
	root.add_child(cam)
	cam.current = true
	# Cold build (files read from disk), then a warm one as the PC boot's preload leaves them.
	cabin = Node3D.new()
	cabin.set_script(CABIN)
	cabin.position = Vector3(6.0, 0, -4.0)
	cabin.rotation_degrees.y = 25.0
	root.add_child(cabin)
	var t0 := Time.get_ticks_usec()
	cabin.build()
	var cold := (Time.get_ticks_usec() - t0) / 1000.0
	var cold_parts: Dictionary = cabin.timings.duplicate()
	var twin := Node3D.new()
	twin.set_script(CABIN)
	twin.position = Vector3(200, 0, 200)
	root.add_child(twin)
	t0 = Time.get_ticks_usec()
	twin.build()
	var warm := (Time.get_ticks_usec() - t0) / 1000.0
	var warm_parts: Dictionary = twin.timings.duplicate()
	twin.free()
	var c := _count(cabin)
	print("CABIN_BUILD cold %.1f ms, warm %.1f ms" % [cold, warm])
	print("CABIN_BUILD parts cold ", cold_parts)
	print("CABIN_BUILD parts warm ", warm_parts)
	print("CABIN_COUNT meshes %d, draw surfaces %d (%d without shadows), triangles %d, lights %d (%d with shadows), colliders %d" % [c.meshes, c.surfaces, c.shadowless, c.tris, c.lights, c.shadowed, c.colliders])
	var models := {}
	for n in cabin.get_node("Cabin props").get_children():
		var key := String(n.name).rstrip("0123456789")
		models[key] = int(models.get(key, 0)) + 1
	print("CABIN_MODELS ", models)
	print("CABIN_SPOT entrance ", cabin.entrance)
	print("CABIN_SPOT chest_spot ", cabin.chest_spot)
	print("CABIN_SPOT materializer_spot ", cabin.materializer_spot)
	print("CABIN_SPOT lookout ", cabin.lookout)
	print("CABIN_SPOT spawn_spots ", cabin.spawn_spots)
	for k in cabin.keepout.size():
		var b: AABB = cabin.keepout[k]
		print("CABIN_KEEPOUT %d %s .. %s" % [k, b.position.snapped(Vector3.ONE * .01), b.end.snapped(Vector3.ONE * .01)])
	# Spots: nothing of the cabin within the stations' circles or on the spawn spots.
	await physics_frame
	await physics_frame
	var space := cabin.get_world_3d().direct_space_state
	var fl: float = cabin.FL
	var chest_hits := _clear(space, cabin.chest_spot.origin, 1.8, fl + .05, fl + 1.2)
	var mat_hits := _clear(space, cabin.materializer_spot.origin, 1.8, fl + .05, fl + 1.2)
	print("CABIN_CLEAR chest circle 1.8 m: ", "clear" if chest_hits.is_empty() else str(chest_hits))
	print("CABIN_CLEAR materializer circle 1.8 m: ", "clear" if mat_hits.is_empty() else str(mat_hits))
	var spawns: Array = cabin.spawn_spots
	for i in spawns.size():
		var hits := _clear(space, spawns[i], .35, fl + .05, fl + 1.85)
		var nearest := 99.0
		for j in spawns.size():
			if j != i: nearest = minf(nearest, (spawns[i] as Vector3).distance_to(spawns[j]))
		print("CABIN_CLEAR spawn %d %s: %s, nearest other %.2f m" % [i, spawns[i], "clear" if hits.is_empty() else str(hits), nearest])
	print("CABIN_CLEAR lookout: ", "clear" if _clear(space, cabin.lookout, .35, cabin.TER + .05, cabin.TER + 1.85).is_empty() else "BLOCKED")
	# Markers: the Ammo Chest (red), the Materializer (blue), their circles; spawn spots (green).
	_mark(cabin.chest_spot, Vector3(1.2, 1.0, .7), Color(.95, .15, .1))
	_mark(cabin.materializer_spot, Vector3(1.0, 1.0, 1.0), Color(.1, .35, 1.0))
	_ring_mark(cabin.chest_spot.origin, 1.8, Color(1, .2, .1, .18))
	_ring_mark(cabin.materializer_spot.origin, 1.8, Color(.1, .4, 1, .18))
	for s: Vector3 in spawns:
		_ring_mark(s, .3, Color(.1, 1, .2, .6))
	if views:
		var e: Vector3 = cabin.entrance
		var te: float = cabin.TER
		var xe: float = cabin.XE
		await _shot(Vector3(15.0, 6.0, -22.0), Vector3(.5, 3.0, -1.0), "01_front34_day", 55.0)
		await _shot(Vector3(-16.0, 4.0, -18.0), Vector3(-1.0, 2.8, -1.0), "02_front34_west_day", 55.0)
		await _shot(Vector3(17.0, 7.0, 17.0), Vector3(0.0, 3.0, 0.0), "03_back34_day", 55.0)
		await _shot(e + Vector3(0, 1.65, 0), Vector3(-.9, fl + .7, -3.4), "04_entrance_stations", 75.0, true)
		await _shot(Vector3(1.4, fl + 1.7, -5.3), Vector3(6.4, fl + 1.1, -1.4), "05_workshop", 70.0)
		await _shot(Vector3(1.0, fl + 1.65, 1.9), Vector3(5.0, fl + .7, 4.6), "06_bunks", 75.0)
		await _shot(Vector3(xe + .65, te + 1.65, 1.6), Vector3(2.5, te + 1.3, -3.5), "07_terrace_from_stair", 72.0)
		await _shot(Vector3(.4, fl + 1.7, -5.0), Vector3(-3.2, fl + 1.2, 4.5), "08_hall_living_kitchen", 75.0)
		await _shot(Vector3(-1.6, fl + 1.65, 1.4), Vector3(-1.8, fl + 1.4, 5.84), "09_kitchen", 70.0)
		await _shot(Vector3(-1.2, fl + 1.6, -2.2), Vector3(-5.0, fl + .5, 1.2), "09b_living", 70.0)
		await _shot(Vector3(-1.6, 1.7, -16.0), Vector3(-1.6, 2.6, -4.0), "10_front_straight_day", 60.0)
		# Plan: straight down, each keep-out box outlined (drawn over everything), the station circles.
		var plan: Array[Node3D] = []
		var outline := StandardMaterial3D.new()
		outline.albedo_color = Color(1, .9, .1)
		outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		outline.no_depth_test = true
		for b: AABB in cabin.keepout:
			var bc := b.get_center()
			for edge: Array in [[Vector3(b.size.x, .02, .06), Vector3(bc.x, 0, b.position.z)], [Vector3(b.size.x, .02, .06), Vector3(bc.x, 0, b.end.z)],
					[Vector3(.06, .02, b.size.z), Vector3(b.position.x, 0, bc.z)], [Vector3(.06, .02, b.size.z), Vector3(b.end.x, 0, bc.z)]]:
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = edge[0]
				mi.mesh = bm
				mi.material_override = outline
				cabin.add_child(mi)
				mi.position = (edge[1] as Vector3) + Vector3(0, 9.0, 0)
				plan.append(mi)
		for m in markers: m.visible = true
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 34.0
		cam.global_transform = cabin.global_transform * Transform3D(Basis.looking_at(Vector3.DOWN, Vector3(0, 0, -1)), Vector3(0, 40, -2))
		for i in 8: await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_jpg(out.path_join("11_plan_keepouts.jpg"), .9)
		print("CABIN_VIEW ", out.path_join("11_plan_keepouts.jpg"))
		for p in plan: p.queue_free()
		# Dusk, the lamps lit.
		_env(true)
		cabin.set_lit(1.0)
		await _shot(Vector3(15.0, 6.0, -22.0), Vector3(.5, 3.0, -1.0), "12_dusk_front34", 55.0)
		await _shot(Vector3(-1.6, 1.7, -16.0), Vector3(-1.6, 2.6, -4.0), "13_dusk_front_straight", 60.0)
		await _shot(e + Vector3(0, 1.65, 0), Vector3(-.9, fl + .7, -3.4), "14_dusk_entrance", 75.0)
		await _shot(Vector3(xe + .65, te + 1.65, 1.6), Vector3(2.5, te + 1.3, -3.5), "15_dusk_terrace", 72.0)
		await _shot(Vector3(.4, fl + 1.7, -5.0), Vector3(-3.2, fl + 1.2, 4.5), "16_dusk_hall", 75.0)
		await _shot(Vector3(1.0, fl + 1.65, 1.9), Vector3(5.0, fl + .7, 4.6), "17_dusk_bunks", 75.0)
		var t1 := Time.get_ticks_usec()
		for i in 100: cabin.set_lit(float(i % 50) / 49.0)
		print("CABIN_SETLIT %.4f ms a call" % ((Time.get_ticks_usec() - t1) / 1000.0 / 100.0))
		_env(false)
		cabin.set_lit(0.0)
	if walk:
		for m in markers: m.visible = false
		var te: float = cabin.TER
		var sx: float = (cabin.SX0 + cabin.SX1) * .5
		await _walk("house", [Vector3(-1.6, .05, -14.0), Vector3(-1.6, fl, -8.5), Vector3(-1.6, fl, -5.0),
			Vector3(-.4, fl, -4.0), cabin.materializer_spot.origin, Vector3(-.3, fl, 0.0), Vector3(-.3, fl, 2.4),
			Vector3(3.0, fl, 2.4), Vector3(-.5, fl, 2.4), Vector3(-1.2, fl, -4.5), cabin.chest_spot.origin,
			Vector3(-1.6, fl, -8.0), Vector3(-1.6, 0.0, -13.0)])
		await _walk("stair", [Vector3(sx, .05, -8.0), Vector3(sx, 0.0, -5.6), Vector3(sx, te, 1.6),
			Vector3(5.0, te, 1.6), cabin.lookout, Vector3(3.0, te, 5.0)])
		await _blocked("terrace front", Vector3(4.0, te, -4.0), Vector3(4.0, te, -9.0), 2.0)
		await _blocked("terrace east", Vector3(5.5, te, -3.0), Vector3(10.0, te, -3.0), 1.6)
		await _blocked("terrace back", Vector3(5.8, te, 4.0), Vector3(5.8, te, 9.0), 2.0)
		await _blocked("landing", Vector3(sx, te, 1.65), Vector3(sx + 4.0, te, 1.65), 1.0)
		await _blocked("deck side", Vector3(1.6, fl, -8.0), Vector3(6.0, fl, -8.0), 1.4)
	quit()
