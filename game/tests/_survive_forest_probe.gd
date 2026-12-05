extends SceneTree
## Diagnostic: the forest alone (scripts/coop/survive/forest.gd): what it planned, what it made, a view.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	root.size = Vector2i(1280, 720)
	var f = load("res://scripts/coop/survive/forest.gd").new()
	root.add_child(f)
	f.setup(226328)
	f.build_core()
	f.build_near(f.ORIGIN, 110.0)
	var made := 0
	var mmis := 0
	var inst := 0
	var grounds := 0
	for c in f.get_children():
		if str(c.name).begins_with("Chunk"):
			made += 1
			for k in c.get_children():
				if k is MultiMeshInstance3D:
					mmis += 1
					inst += (k as MultiMeshInstance3D).multimesh.instance_count
				elif k is MeshInstance3D: grounds += 1
	print("PROBE meshes %s" % str(f.meshes.keys()))
	print("PROBE chunks made %d, multimeshes %d, instances %d, grounds %d" % [made, mmis, inst, grounds])
	var near := 0
	var on_trail := 0
	for x in range(-150, 150, 10):
		for z in range(-150, 150, 10):
			var d: float = f.trail_dist(Vector2(x, z))
			if d < 99.0: near += 1
			if d < 2.0: on_trail += 1
	print("PROBE trail grid: %d of 900 samples near a trail, %d on one" % [near, on_trail])
	for t in [Vector2(60, 0), Vector2(0, 80), Vector2(-90, -40), Vector2(120, 100)]:
		print("PROBE height %s = %.2f, trail %.1f" % [t, f.height(t.x, t.y), f.trail_dist(t)])
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.6, .7, .8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.7, .7, .7)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.far = 800
	root.add_child(cam)
	cam.current = true
	cam.global_position = f.ORIGIN + Vector3(-26, 12, 24)
	cam.look_at(f.ORIGIN, Vector3.UP)
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join("forest_probe.jpg"), .85)
	quit()
