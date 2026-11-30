extends SceneTree
## 0.73 (copy of spot_views.gd; `--mood`: no work light, the place as it is lit): pictures of chosen spots for the fake-wall work, lit by a work light, with boxes outlined (a collider found
## invisible, or where one will go): no bodycam lens, the squad game where the run is at a jump.
##   godot --path game --script res://tests/spot_views.gd -- --spots=<json> [--out=<dir>]
## The JSON: [{"jump": "dodong", "go": "", "label": "...", "eye": [x,y,z], "aim": [x,y,z], "boxes": [[cx,cy,cz, sx,sy,sz, yaw], ...]}]
## (street-local, as fake_audit.gd writes them). Spots with the same jump share it, in the order given.
var main
var out_dir := "res://../work/v74/views"
var work_lamp := true
var cam: Camera3D
var lines: MeshInstance3D

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func settle() -> void:
	await frames(45)
	for i in 1500:
		var s = main.coop
		var cs = s.get("_chapter_screen")
		var busy: bool = s.get("_catching") == true or s.get("board_open") == true or s.mission.unloading()
		if s.board_open:
			for id: int in s.team: s.team[id].next_ready = true
			s._board_ready()
		if not busy and (cs == null or not cs.visible): break
		await process_frame
	await frames(20)

func _run() -> void:
	var spots_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--spots="): spots_path = a.trim_prefix("--spots=")
		elif a == "--mood": work_lamp = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var spots: Array = JSON.parse_string(FileAccess.get_file_as_string(spots_path))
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
	m.harmless = true
	m.keep_all = true
	m.flags.keep_all = true
	var o: Vector3 = m.Street.ORIGIN
	var at := ""
	for spot: Dictionary in spots:
		var j := str(spot.get("jump", ""))
		if j != "" and j != at:
			m.debug_command(1, "jump " + j)
			await settle()
			at = j
		if str(spot.get("go", "")) != "":
			m.debug_command(1, "go " + str(spot.go) + " me")
			await frames(40)
		var eye := o + _v(spot.eye)
		var aim := o + _v(spot.aim)
		var player: InteriorPlayer = main.player
		player.reset_motion(Vector3(eye.x, eye.y - 1.6, eye.z))
		s.team[s.local_id()].pos = player.global_position
		for k in m.enemies.keys():
			if is_instance_valid(m.enemies[k]) and not m.enemies[k].has_meta("boss"): m.enemies[k].queue_free()
			m.enemies.erase(k)
		if cam == null:
			cam = Camera3D.new()
			cam.fov = 75.0
			cam.far = 400.0
			root.add_child(cam)
			var lamp := OmniLight3D.new()
			lamp.light_energy = 3.0 if work_lamp else 0.0
			lamp.visible = work_lamp
			lamp.omni_range = 45.0
			lamp.omni_attenuation = .6
			cam.add_child(lamp)
			lines = MeshInstance3D.new()
			lines.mesh = ImmediateMesh.new()
			var em := StandardMaterial3D.new()
			em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			em.no_depth_test = true
			em.vertex_color_use_as_albedo = true
			lines.material_override = em
			root.add_child(lines)
		cam.current = true
		cam.global_position = eye
		if (aim - eye).length() > .05: cam.look_at(aim, Vector3.UP)
		var im := lines.mesh as ImmediateMesh
		im.clear_surfaces()
		var boxes: Array = spot.get("boxes", [])
		if not boxes.is_empty():
			im.surface_begin(Mesh.PRIMITIVE_LINES)
			for b: Array in boxes:
				var xf := Transform3D(Basis(Vector3.UP, float(b[6]) if b.size() > 6 else 0.0), o + Vector3(b[0], b[1], b[2]))
				var hs := Vector3(b[3], b[4], b[5]) * .5
				for e: Array in [[0,1],[1,3],[3,2],[2,0],[4,5],[5,7],[7,6],[6,4],[0,4],[1,5],[2,6],[3,7]]:
					for k: int in e:
						im.surface_set_color(Color(.2, .7, 1.0))
						im.surface_add_vertex(xf * Vector3(hs.x * (1 if k & 1 else -1), hs.y * (1 if k & 2 else -1), hs.z * (1 if k & 4 else -1)))
			im.surface_end()
		await frames(20)
		await RenderingServer.frame_post_draw
		var img: Image = root.get_viewport().get_texture().get_image()
		img.resize(1280, 720)
		img.convert(Image.FORMAT_RGB8)
		var path := ProjectSettings.globalize_path(out_dir).path_join(str(spot.label) + ".jpg")
		img.save_jpg(path, .88)
		print("SPOT_VIEW ", path)
	quit(0)

func _v(a: Array) -> Vector3: return Vector3(float(a[0]), float(a[1]), float(a[2]))
