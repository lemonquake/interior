extends SceneTree
## 0.84: one weapon model alone from its right side, as made and turned over on its bore (for checking which way up
## a model is): <out>/<id>_asis.jpg, <id>_flipped.jpg.
##   godot --path game --script res://tests/model_side_view.gd -- --id=gausser_db --out=<dir>
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var id := "gausser_db"
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--id="): id = a.trim_prefix("--id=")
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.75, .76, .78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.8, .8, .8)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 60, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.0
	root.add_child(cam)
	cam.current = true
	var node := (InteriorArsenal.scene(id) as PackedScene).instantiate() as Node3D
	root.add_child(node)
	# The gun's right side (+X), muzzle (-Z) to the left of the picture.
	cam.global_position = Vector3(1.5, 0, -.25)
	cam.look_at(Vector3(0, 0, -.25), Vector3.UP)
	for flip in [false, true]:
		node.rotation = Vector3(0, 0, PI if flip else 0.0)
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		img.save_jpg(out.path_join("%s_%s.jpg" % [id, "flipped" if flip else "asis"]), .9)
	quit()
