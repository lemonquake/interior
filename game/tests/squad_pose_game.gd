extends SceneTree
## 0.75: the squad AI in a real game, as the host sees them (scripts/coop/squad_pose.gd over the clips):
##   godot --path game --script res://tests/squad_pose_game.gd -- --shots=<dir> [--place=outerplaza]
## Two AI squadmates, infected put in front of them: they raise their guns and fire (the act's aim flag, the shot
## count), run dry and reload (the reload flag), and are hit (the flinch). Pictures every half second from beside
## them; checks that the poses were taken (aim, reload, a kick, a flinch). Prints SQUAD_GAME ok|FAIL.
var game
var session
var m
var shots := ""
var cam: Camera3D
var failed := []

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await physics_frame

func settle() -> void:
	await frames(30)
	for i in 3000:
		var cs = session.get("_chapter_screen")
		if session.board_open:
			for id: int in session.team: session.team[id].next_ready = true
			session._board_ready()
		if not session._catching and not session.board_open and (cs == null or not cs.visible) and not m.unloading(): break
		await process_frame
	await frames(30)

func shot(name: String, eye: Vector3, look: Vector3) -> void:
	if shots == "": return
	cam.current = true
	cam.global_position = eye
	cam.look_at(look, Vector3.UP)
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(ProjectSettings.globalize_path(shots).path_join(name + ".jpg"), .88)
	print("SQUAD_GAME SHOT ", name)

func run() -> void:
	var place := "outerplaza"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.trim_prefix("--shots=")
		if a.begins_with("--place="): place = a.trim_prefix("--place=")
	if shots != "": DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	game.capturing = true
	session = game.coop
	session.host()
	session.add_bot()
	session.add_bot()
	session.start_game()
	await frames(30)
	for i in 600:
		if session.mission != null: break
		await frames(1)
	m = session.mission
	print("SQUAD_GAME > ", m.debug_command(1, "jump " + place))
	await settle()
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 200.0
	root.add_child(cam)
	var lamp := OmniLight3D.new()
	lamp.light_energy = 2.4
	lamp.omni_range = 22.0
	cam.add_child(lamp)
	var bots: Array = []
	for id: int in session.team:
		if session.is_bot(id): bots.append(id)
	if bots.is_empty():
		print("SQUAD_GAME FAIL no AI squadmates")
		quit(1)
		return
	# The host steps back out of the way; the squad stands together.
	var lead: int = bots[0]
	var a = session.avatars.get(lead)
	await frames(30)
	var seen := {"aim": false, "reload": false, "kick": false, "flinch": false}
	var bp: Vector3 = session.team[lead].pos
	var fwd := Vector3(-sin(float(session.team[lead].yaw)), 0, -cos(float(session.team[lead].yaw)))
	for wave in 3:
		for i in 4:
			var g: Vector3 = m.ground(bp + fwd * (9.0 + i * 1.5) + Vector3((i - 1.5) * 1.2, .8, 0))
			if g.is_finite(): m.spawn_exact(g, false)
		# Their magazines nearly empty: the reload comes soon.
		for b in session.bots.bots.values():
			b.mag = mini(b.mag, 6)
		for k in 60:
			await frames(8)
			a = session.avatars.get(lead)
			if a == null or a.squad_pose == null: continue
			var sp = a.squad_pose
			if sp.w_aim > .8: seen.aim = true
			if sp.reload_t >= 0.0: seen.reload = true
			if sp.recoil > .2: seen.kick = true
			if k % 8 == 0 and a.squad_pose != null:
				var side: Vector3 = a.global_position + a.global_basis.x * 2.6 + a.global_basis.z * -1.2 + Vector3.UP * 1.4
				await shot("bot_w%d_%02d" % [wave, k], side, a.global_position + Vector3.UP * 1.1)
		# A blow (the flinch): health down a little, as the host's own damage does.
		session.team[lead].hp = maxi(40, int(session.team[lead].hp) - 10)
		await frames(3)
		a = session.avatars.get(lead)
		if a != null and a.squad_pose != null and a.squad_pose.flinch > .3: seen.flinch = true
	print("SQUAD_GAME seen ", seen)
	for k in seen:
		if not seen[k]: failed.append(k)
	print("SQUAD_GAME %s" % ("ok" if failed.is_empty() else "FAIL " + str(failed)))
	quit(0 if failed.is_empty() else 1)
