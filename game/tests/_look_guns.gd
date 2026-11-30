extends SceneTree
## Scratch (0.82): a few weapon models from three-quarters behind and from the side, lit, to see what is on top of them.
##   godot --path game --script res://tests/_look_guns.gd -- --out=<dir> --only=a,b
var out := ""
var only: Array = []

func _initialize() -> void: run.call_deferred()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.55, .6, .65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.9, .9, .92)
	env.environment.ambient_light_energy = 1.2
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30
	cam.near = .005
	world.add_child(cam)
	cam.current = true
	for id: String in only:
		var model := InteriorGunMounts.model_scene(id).instantiate() as Node3D
		world.add_child(model)
		var pistol := InteriorArsenal.class_of(id) == "pistol"
		var back := -1.0 if pistol else 1.0
		for view: Array in [["q", Vector3(.12, .12, .25 * back), Vector3(0, .05, 0)], ["side", Vector3(.45, .05, 0), Vector3(0, .05, 0)], ["top", Vector3(.0, .7, -.15 * back + .001), Vector3(0, 0, -.15 * back)]]:
			cam.look_at_from_position(view[1], view[2], Vector3.UP if view[0] != "top" else Vector3(0, 0, -back))
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%s-%s.png" % [id, view[0]]))
		model.queue_free()
		await process_frame
	quit()
