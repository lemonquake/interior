extends SceneTree
## 0.71 review captures of the ways through vehicles (the bus at the pile-up, the stalled train), lit as in play:
##   godot --path game --script res://tests/vehicle_views.gd -- [--out=<dir>]
var main
var out_dir := "res://../work/v71/vehicles"
var cam: Camera3D

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func settle() -> void:
	await frames(45)
	for i in 900:
		var cs = main.coop.get("_chapter_screen")
		var busy: bool = main.coop.get("_catching") == true or main.coop.get("board_open") == true
		if not busy and (cs == null or not cs.visible): break
		await process_frame
	await frames(20)

func shot(label: String, eye: Vector3, aim: Vector3) -> void:
	var player: InteriorPlayer = main.player
	player.reset_motion(Vector3(eye.x, eye.y - 1.6, eye.z))
	main.coop.team[main.coop.local_id()].pos = player.global_position
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 72.0
		cam.far = 400.0
		root.add_child(cam)
	cam.current = true
	cam.global_position = eye
	cam.look_at(aim, Vector3.UP)
	await frames(24)
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(out_dir).path_join(label + ".jpg")
	var img: Image = root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(path, 0.9)
	print("VEHICLE_VIEW ", path)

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
	s.start_game()
	await frames(25)
	var m = s.mission
	s.harmless = true
	var o: Vector3 = m.Street.ORIGIN
	m.debug_jump("outerbus")
	await settle()
	# The bus: x 36.6..39.1, z 649.5..661.5, doors on the east side at z 652.0 and 660.3.
	await shot("bus_01_rear_door_side", o + Vector3(42.0, 1.6, 652.0), o + Vector3(39.1, 1.3, 652.0))
	await shot("bus_02_rear_door_angle", o + Vector3(41.5, 1.7, 647.5), o + Vector3(39.0, 1.3, 652.5))
	await shot("bus_03_front_door_side", o + Vector3(42.0, 1.6, 660.3), o + Vector3(39.1, 1.3, 660.3))
	await shot("bus_04_inside_to_front", o + Vector3(37.9, 1.95, 651.2), o + Vector3(37.9, 1.5, 660.5))
	await shot("bus_05_inside_rear_door", o + Vector3(37.4, 1.95, 655.0), o + Vector3(39.1, 1.3, 652.0))
	m.debug_jump("outerplatform")
	await settle()
	# The train: x 33.15..36.05, floor -10.15; car A z 713..731.6 (its forced door west at 722.3), car B 732.4..751.
	await shot("train_01_forced_door_platform", o + Vector3(31.0, -8.5, 719.0), o + Vector3(33.15, -9.2, 722.3))
	await shot("train_02_forced_door_square", o + Vector3(30.6, -8.55, 722.3), o + Vector3(33.15, -9.0, 722.3))
	await shot("train_03_inside_to_gangway", o + Vector3(34.6, -8.5, 724.0), o + Vector3(34.6, -8.9, 733.0))
	await shot("train_04_gangway_close", o + Vector3(34.6, -8.5, 729.6), o + Vector3(34.6, -8.9, 733.0))
	await shot("train_05_car_b_back", o + Vector3(34.6, -8.5, 742.0), o + Vector3(34.6, -8.9, 731.0))
	await shot("train_06_cab_front", o + Vector3(34.6, -8.5, 744.0), o + Vector3(34.6, -9.0, 752.0))
	await shot("train_07_cab_from_tunnel", o + Vector3(34.6, -9.6, 757.0), o + Vector3(34.6, -9.2, 750.0))
	quit(0)
