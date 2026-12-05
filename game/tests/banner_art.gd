extends SceneTree
## 0.89: the Sleepy Store's place banners (assets/ui/banners/<key>.jpg), taken in the game itself: the squad game is
## jumped to each place and a camera stands a little behind and above the player's eyes, looking where they look.
##   godot --path game --resolution 1600x900 --script res://tests/banner_art.gd -- --out=<dir> [--only=mart,school]
var game
var session
var m
var out := ""
## [banner key, debug jump, camera: back m, up m, pitch deg, yaw offset deg]
const SHOTS := [["mart", "mart", 2.2, .5, 2.0, 0.0], ["school", "school", 2.6, .6, 8.0, 0.0],
	["hospital", "hospital", 2.6, .5, 6.0, 0.0], ["riproom", "ripgallery", 1.2, .2, 0.0, 0.0]]

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
	if out == "": out = ProjectSettings.globalize_path("res://assets/ui/banners")
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	session.host()
	session.start_game()
	for i in 30: await physics_frame
	m = session.mission
	session.harmless = true
	for s: Array in SHOTS:
		if not only.is_empty() and not (s[0] in only): continue
		var reply: String = m.debug_command(1, "jump " + str(s[1]))
		print("BANNER jump %s -> %s" % [s[1], reply])
		for i in 160: await physics_frame
		# A jump past a board catches the chapters up behind the chapter screen: wait for it (and the world) to finish.
		for i in 4000:
			if not session._catching and not m.stepping and (session._chapter_screen == null or not session._chapter_screen.visible): break
			await physics_frame
		for i in 90: await physics_frame
		game.hud.visible = false
		var hidden: Array = []
		for n in game.find_children("*", "CanvasLayer", true, false):
			if (n as CanvasLayer).visible:
				(n as CanvasLayer).visible = false
				hidden.append(n)
		if session._chapter_screen != null and session._chapter_screen.visible:
			session._chapter_screen.visible = false
			hidden.append(session._chapter_screen)
		if game.get("bodycam") != null and game.bodycam is CanvasLayer: game.bodycam.visible = false
		var p: Node3D = game.player
		var head: Camera3D = p.get_viewport().get_camera_3d()
		var basis: Basis = head.global_transform.basis if head != null else p.global_transform.basis
		var fwd := -basis.z
		fwd.y = 0.0
		fwd = fwd.normalized().rotated(Vector3.UP, deg_to_rad(float(s[5])))
		var eye: Vector3 = (head.global_position if head != null else p.global_position + Vector3.UP * 1.6) - fwd * float(s[2]) + Vector3.UP * float(s[3])
		var cam := Camera3D.new()
		cam.fov = 64.0
		cam.far = 400.0
		game.add_child(cam)
		cam.look_at_from_position(eye, eye + fwd + Vector3.UP * tan(deg_to_rad(float(s[4]))), Vector3.UP)
		cam.make_current()
		p.visible = false
		for i in 20: await process_frame
		await RenderingServer.frame_post_draw
		var path: String = out.path_join(str(s[0]) + ".jpg")
		root.get_viewport().get_texture().get_image().save_jpg(path, .9)
		print("BANNER_ART ", path)
		cam.queue_free()
		for n in hidden: if is_instance_valid(n): n.visible = true
		p.visible = true
		if head != null: head.make_current()
		game.hud.visible = true
	quit(0)
