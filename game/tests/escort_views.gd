extends SceneTree
## 0.84: Dodong Sikma running home with the squad behind him: a few frames from a camera over the host's shoulder.
##   godot --path game --script res://tests/escort_views.gd -- [--out=res://../work/v85/escort]
var main
var out_dir := "res://../work/v85/escort"

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await frames(40)
	main.capturing = true
	var s = main.coop
	s.host()
	s.add_bot()
	s.start_game()
	await frames(25)
	var m = s.mission
	s.harmless = true
	m.harmless = true
	m.debug_command(1, "jump escort")
	await frames(120)
	var cam := Camera3D.new()
	cam.fov = 70.0
	root.add_child(cam)
	var player: InteriorPlayer = main.player
	var shots := 0
	var clips := {}
	for i in 2400:
		if m.stage != 1: break
		var g: Vector3 = m.guide.position
		var back := Vector3(-sin(m.guide.rotation.y), 0, -cos(m.guide.rotation.y))
		var me := g - back * 3.2
		player.reset_motion(me)
		s.team[s.local_id()].pos = me
		for k in m.enemies.keys():
			if is_instance_valid(m.enemies[k]): m.enemies[k].queue_free()
			m.enemies.erase(k)
		clips[m.guide.anim_name] = int(clips.get(m.guide.anim_name, 0)) + 1
		cam.current = true
		cam.global_position = me + Vector3.UP * 1.7 - back * .4 + Vector3(back.z, 0, -back.x) * .5
		cam.look_at(g + Vector3.UP * 1.0, Vector3.UP)
		if i in [200, 420, 640, 900] and m.guide.anim_name == "run":
			await RenderingServer.frame_post_draw
			var img: Image = root.get_viewport().get_texture().get_image()
			img.resize(1280, 720)
			img.convert(Image.FORMAT_RGB8)
			var path := ProjectSettings.globalize_path(out_dir).path_join("escort_%d.jpg" % shots)
			img.save_jpg(path, .88)
			shots += 1
			print("ESCORT_VIEW ", path)
		await process_frame
	print("ESCORT clips ", clips, " waypoint ", m.waypoint, "/", m.route.size(), " stage ", m.stage)
	quit(0)
