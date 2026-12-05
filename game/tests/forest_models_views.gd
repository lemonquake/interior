extends SceneTree
## Survive the Night (0.85): the downloaded CC0 vegetation (assets/models/forest, see licenses/ASSET_LICENSES.md) in
## daylight: every model on a labelled grid, then a patch of forest made of them, to judge how they look and stand.
##   godot --path game --script res://tests/forest_models_views.gd -- --out=<dir> [--night]
const DIR := "res://assets/models/forest/"
var out := "user://"
var night := false

func _initialize() -> void: run.call_deferred()

func _models() -> Array:
	var names: Array = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".gltf") or f.ends_with(".glb"): names.append(f)
	names.sort()
	return names

func _tris(n: Node) -> int:
	var t := 0
	var stack: Array = [n]
	while not stack.is_empty():
		var c = stack.pop_back()
		if c is MeshInstance3D and c.mesh != null:
			for s in c.mesh.get_surface_count():
				var arr: Array = c.mesh.surface_get_arrays(s)
				var idx = arr[Mesh.ARRAY_INDEX]
				t += (idx.size() / 3) if idx != null else (arr[Mesh.ARRAY_VERTEX].size() / 3)
		for k in c.get_children(): stack.append(k)
	return t

func _shot(cam: Camera3D, at: Vector3, look: Vector3, label: String) -> void:
	cam.global_position = at
	cam.look_at(look, Vector3.UP)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .88)
	print("FOREST_VIEW ", label)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a == "--night": night = true
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(.36, .55, .82) if not night else Color(.02, .03, .06)
	sm.sky_horizon_color = Color(.72, .78, .84) if not night else Color(.05, .06, .09)
	sm.ground_horizon_color = sm.sky_horizon_color
	sm.ground_bottom_color = Color(.2, .22, .18)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.0 if not night else .35
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_density = .004
	e.fog_light_color = sm.sky_horizon_color
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.25 if not night else .12
	sun.light_color = Color(1.0, .96, .88) if not night else Color(.6, .7, 1.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = load("res://assets/outdoor/textures/leaves_forest_ground/albedo.jpg")
	gm.uv1_scale = Vector3(120, 120, 1)
	gm.roughness = .95
	ground.material_override = gm
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 600
	root.add_child(cam)
	cam.current = true
	# The grid: one per model, 14 m apart, labelled with its name and triangles.
	var names := _models()
	var cols := 9
	var report: Array = []
	for i in names.size():
		var scene: PackedScene = load(DIR + names[i])
		var n: Node3D = scene.instantiate()
		var x := float(i % cols) * 14.0
		var z := -float(i / cols) * 14.0
		n.position = Vector3(x, 0, z)
		root.add_child(n)
		var tris := _tris(n)
		var box := AABB()
		var first := true
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		var tag := Label3D.new()
		tag.text = "%s\n%d tris  %.1f m" % [names[i].get_basename(), tris, box.size.y]
		tag.font_size = 48
		tag.pixel_size = .01
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(x, -0.2 + 0.0, z + 4.5)
		tag.position.y = .6
		root.add_child(tag)
		report.append("%s tris=%d size=%s base_y=%.2f" % [names[i].get_basename(), tris, box.size.snapped(Vector3.ONE * .01), box.position.y])
	for line in report: print("FOREST_MODEL ", line)
	var rows := int(ceil(float(names.size()) / cols))
	var mid := Vector3((cols - 1) * 7.0, 0, -(rows - 1) * 7.0)
	await _shot(cam, mid + Vector3(0, 40, 62), mid + Vector3(0, 0, 4), "grid_overview")
	for r in rows:
		var row_mid := Vector3((cols - 1) * 7.0, 2.0, -r * 14.0)
		await _shot(cam, row_mid + Vector3(0, 6, 34), row_mid + Vector3(0, 3, 0), "grid_row_%d" % r)
	# A patch of forest from them, away from the grid.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var patch := Vector3(0, 0, 140)
	var families := {"tree": [], "palm": [], "under": [], "ground": []}
	for f in names:
		var b: String = f.get_basename()
		if b.begins_with("canopy_tree") or b.begins_with("leafy_tree"): families.tree.append(f)
		elif b.begins_with("coconut") or b.begins_with("bamboo"): families.palm.append(f)
		elif b.begins_with("monstera") or b.begins_with("palm_plant") or b.begins_with("shrub") or b.begins_with("bush") or b.begins_with("fern"): families.under.append(f)
		else: families.ground.append(f)
	# (Counts for a dense tropical stand; coconut palms and bamboo at their grown heights: x3 and x2.2.)
	var spec := [["tree", 150, .9, 1.4], ["palm", 60, 1.0, 1.0], ["under", 360, .9, 1.6], ["ground", 700, .8, 1.4]]
	var clear_spots := [patch + Vector3(0, 0, 38), patch + Vector3(6, 0, 16)]
	var placed := 0
	var tris_total := 0
	for s in spec:
		var list: Array = families[s[0]]
		if list.is_empty(): continue
		for i in int(s[1]):
			var p := patch + Vector3(rng.randf_range(-45, 45), 0, rng.randf_range(-45, 45))
			var blocked := false
			for c: Vector3 in clear_spots:
				if p.distance_to(c) < (9.0 if s[0] in ["tree", "palm"] else 3.0): blocked = true
			if blocked: continue
			var f: String = list[rng.randi() % list.size()]
			var n: Node3D = (load(DIR + f) as PackedScene).instantiate()
			n.position = p
			n.rotation.y = rng.randf() * TAU
			var k: float = rng.randf_range(s[2], s[3])
			if f.begins_with("coconut"): k = rng.randf_range(2.6, 3.4)
			elif f.begins_with("bamboo"): k = rng.randf_range(1.9, 2.5)
			n.scale = Vector3.ONE * k
			root.add_child(n)
			placed += 1
			tris_total += _tris(n)
	print("FOREST_PATCH plants %d tris %d (90 x 90 m)" % [placed, tris_total])
	await _shot(cam, patch + Vector3(0, 1.7, 48), patch + Vector3(0, 3, 0), "patch_eye")
	await _shot(cam, patch + Vector3(-30, 26, 70), patch + Vector3(0, 0, 0), "patch_high")
	await _shot(cam, patch + Vector3(6, 1.6, 16), patch + Vector3(-8, 3.0, -4), "patch_inside")
	quit()
