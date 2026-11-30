extends SceneTree
## 0.70 probe: the long bridge's far bank. `-- --mode=views [--out=<dir>]` captures it (rendered, Forward+);
## `-- --mode=walk` (headless) walks the real player body off the deck, down the ramp and through the checkpoint's gate
## and checks the chapter ends there (the gate shut behind, the board up) and that the shut gate holds.
var main
var cam: Camera3D
var out_dir := "res://../work/v70/screens"
var s
var m
var o: Vector3
var checks := 0
var failed := []

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func physics(n: int) -> void:
	for i in n: await physics_frame

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("BRIDGE_PROBE CHECK ", label, " ", ok)

func settle() -> void:
	await frames(45)
	for i in 900:
		var cs = s.get("_chapter_screen")
		var busy: bool = s.get("_catching") == true or s.get("board_open") == true
		if not busy and (cs == null or not cs.visible): break
		await process_frame
	await frames(20)

func clear_infected() -> void:
	for k in m.enemies.keys():
		if is_instance_valid(m.enemies[k]): m.enemies[k].queue_free()
		m.enemies.erase(k)

func here() -> Vector3: return main.player.global_position - o

func walk(pts: Array, per := 900) -> float:
	var player: InteriorPlayer = main.player
	Input.action_press("forward")
	for p: Vector3 in pts:
		var tgt: Vector3 = o + p
		for step in per:
			var d := Vector2(tgt.x - player.global_position.x, tgt.z - player.global_position.z)
			if d.length() < .5: break
			player.rotation.y = atan2(-d.x, -d.y)
			s.team[s.local_id()].pos = player.global_position
			s.team[s.local_id()].yaw = player.rotation.y
			await physics_frame
	Input.action_release("forward")
	await physics(8)
	s.team[s.local_id()].pos = player.global_position
	await physics(4)
	var last: Vector3 = o + pts[pts.size() - 1]
	return Vector2(last.x - player.global_position.x, last.z - player.global_position.z).length()

func shot(label: String, eye: Vector3, aim: Vector3) -> void:
	var player: InteriorPlayer = main.player
	var at := Vector3(eye.x, eye.y - 1.6, eye.z)
	player.reset_motion(at)
	s.team[s.local_id()].pos = at
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 72.0
		cam.far = 900.0
		root.add_child(cam)
	cam.current = true
	cam.global_position = eye
	cam.look_at(aim, Vector3.UP)
	await frames(30)
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(out_dir).path_join(label + ".jpg")
	var img: Image = root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(path, 0.9)
	print("BRIDGE_VIEW ", path)

func _run() -> void:
	var mode := "views"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="): mode = a.trim_prefix("--mode=")
		if a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await frames(40)
	main.capturing = mode == "views"
	s = main.coop
	s.host()
	s.start_game()
	await frames(25)
	m = s.mission
	s.harmless = true
	o = m.Street.ORIGIN
	m.debug_jump("outerbridge")
	await settle()
	clear_infected()
	if mode == "views":
		var views := [
			["f01_deck_north", Vector3(94.0, 3.7, 1030.0), Vector3(94.0, 3.0, 1120.0)],
			["f02_barricade", Vector3(93.0, 3.7, 1068.0), Vector3(94.0, 2.0, 1110.0)],
			["f03_ramp_to_gate", Vector3(93.0, 3.4, 1084.0), Vector3(95.0, 1.2, 1108.0)],
			["f04_above", Vector3(110.0, 26.0, 1040.0), Vector3(92.0, 0.0, 1120.0)],
			["f05_checkpoint", Vector3(92.0, 1.7, 1102.6), Vector3(106.0, 1.0, 1108.0)],
			["f06_floodlight_back", Vector3(97.0, 1.7, 1111.0), Vector3(86.0, 3.0, 1100.0)],
			["f07_riverfront_west", Vector3(88.0, 1.7, 1108.0), Vector3(40.0, 2.0, 1110.0)],
			["f08_riverfront_east", Vector3(100.0, 1.7, 1108.0), Vector3(150.0, 2.0, 1108.0)],
			["f09_side_street", Vector3(61.0, 1.7, 1110.0), Vector3(61.0, 2.0, 1135.0)],
			["f10_aerial", Vector3(94.0, 40.0, 1050.0), Vector3(94.0, 0.0, 1114.0)],
			["f11_bridge_mid_north", Vector3(93.0, 3.7, 960.0), Vector3(94.0, 4.0, 1100.0)],
			["f13_tower_from_ramp", Vector3(91.0, 2.6, 1092.0), Vector3(83.0, 7.0, 1107.0)],
			["f14_tower_from_deck", Vector3(94.0, 3.7, 1058.0), Vector3(86.0, 5.0, 1107.0)],
			["f15_gate_from_apron", Vector3(94.0, 1.7, 1098.6), Vector3(94.0, 1.4, 1108.0)],
		]
		for v: Array in views:
			if only != "" and not str(v[0]) in only.split(","): continue
			await shot(str(v[0]), o + (v[1] as Vector3), o + (v[2] as Vector3))
		# The gate rolled shut behind the squad, seen from the checkpoint.
		if only == "" or "f12_gate_shut" in only.split(","):
			main.player.reset_motion(o + Vector3(94.0, 0, 1106.0))
			s.team[s.local_id()].pos = main.player.global_position
			await physics(10)
			m.outer_street._close_gate(m)
			await frames(40)
			await shot("f12_gate_closing", o + Vector3(97.0, 1.7, 1108.0), o + Vector3(93.0, 1.8, 1090.0))
			await frames(90)
			await shot("f12_gate_shut", o + Vector3(94.0, 1.7, 1107.0), o + Vector3(94.0, 1.6, 1088.0))
		quit(0)
		return
	# walk
	check(m.stage == 17 and not bool(m.flags.get("bridge_gate", false)), "on the bridge, the far gate open (stage %d)" % m.stage)
	main.player.reset_motion(o + Vector3(94.1, 2.2, 1056.0))
	s.team[s.local_id()].pos = main.player.global_position
	await physics(10)
	var left := await walk([Vector3(94.1, 2.0, 1070.0), Vector3(94.1, 2.0, 1084.0), Vector3(94.0, 0, 1097.0)])
	check(left < .8 and not bool(m.flags.get("bridge_out", false)), "through the barricade's gap and down the ramp: the chapter not over yet (%s)" % str(here().snapped(Vector3.ONE * .1)))
	left = await walk([Vector3(94.0, 0, 1100.0), Vector3(94.0, 0, 1103.2)])
	await physics(10)
	var os = m.outer_street
	check(bool(m.flags.get("bridge_gate", false)) and not bool(m.flags.get("bridge_out", false)), "through the checkpoint's gate: it rolls shut, no board yet (%s)" % str(here().snapped(Vector3.ONE * .1)))
	# (Held here: the board waits while the gate and the bank's edges are tried.)
	os._gate_wait = 9999.0
	await physics(int((os.GATE_TIME + .5) * 60.0))
	check(absf(os.bank_gate.position.x - os.GATE_X0) < .05, "the gate rolled shut across the bridge's mouth (leaf at x %.2f)" % os.bank_gate.position.x)
	left = await walk([Vector3(94.0, 0, 1098.0)], 240)
	check(here().z > os.GATE_Z, "the shut gate stops anyone going back (%s)" % str(here().snapped(Vector3.ONE * .1)))
	for t: Array in [["floodwall", Vector3(60.0, 0, 1096.0), Vector3(60.0, 0, 1104.0)], ["fronts", Vector3(120.0, 0, 1124.0), Vector3(120.0, 0, 1110.0)],
			["west heap", Vector3(12.0, 0, 1108.0), Vector3(30.0, 0, 1108.0)], ["east heap", Vector3(178.0, 0, 1108.0), Vector3(150.0, 0, 1108.0)],
			["side street", Vector3(61.0, 0, 1150.0), Vector3(61.0, 0, 1124.0)], ["floodwall by the gate", Vector3(106.0, 0, 1097.0), Vector3(106.0, 0, 1103.4)]]:
		main.player.reset_motion(o + (t[2] as Vector3))
		s.team[s.local_id()].pos = main.player.global_position
		await physics(6)
		var start := here()
		left = await walk([t[1]], 300)
		check(left > .8 and here().distance_to(start) > .3, "the %s holds (moved %.1f m, stopped %.1f short at %s)" % [t[0], here().distance_to(start), left, str(here().snapped(Vector3.ONE * .1))])
	os._gate_wait = 0.0
	await physics(20)
	check(bool(m.flags.get("bridge_out", false)) and bool(m.flags.get("board", false)), "the gate shut: the board up for the hospital")
	print("INTERIOR_BRIDGE_PROBE %s (%d checks) %s" % ["ok" if failed.is_empty() else "FAIL", checks, str(failed)])
	quit(0 if failed.is_empty() else 1)
