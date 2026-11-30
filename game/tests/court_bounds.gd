extends SceneTree
## 0.72: the old neighbourhood's bounds round the house and Dodong's courtyard. In the squad game at `jump dodong`,
## lists every box collider in a region (street-local, as fake_audit.gd writes them) and takes pictures from above
## and from chosen eyes with every collider outlined (bounds cyan, the rest yellow).
##   godot --path game --script res://tests/court_bounds.gd -- [--out=<dir>] [--views=<json>] [--region=x0,z0,x1,z1]
## The views JSON: [{"label": "...", "eye": [x,y,z], "aim": [x,y,z], "jump": "dodong"}] (street-local).
var main
var out_dir := "res://../work/v73/court"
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

func _is_bound(path: String) -> bool:
	return path.contains("Bound") or path.contains("BalconyBounds") or path.contains("Home exterior colliders") \
		or path.contains("Siege colliders") or path.contains("Seal") or path.contains("seal")

func _run() -> void:
	var views_path := ""
	var region := Rect2(55.0, -100.0, 60.0, 90.0)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--views="): views_path = a.trim_prefix("--views=")
		elif a.begins_with("--region="):
			var p := a.trim_prefix("--region=").split(",")
			region = Rect2(float(p[0]), float(p[1]), float(p[2]) - float(p[0]), float(p[3]) - float(p[1]))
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
	m.harmless = true
	m.keep_all = true
	m.flags.keep_all = true
	var o: Vector3 = m.Street.ORIGIN
	var at := ""
	# Every box collider in the region.
	var found: Array = []
	for c in root.find_children("*", "CollisionShape3D", true, false):
		var cs := c as CollisionShape3D
		if cs.disabled or not cs.is_inside_tree() or not cs.shape is BoxShape3D:
			continue
		var p := cs.global_position - o
		if not region.has_point(Vector2(p.x, p.z)):
			continue
		var path := str(cs.get_path()).replace("/root/Main/", "")
		var sz: Vector3 = (cs.shape as BoxShape3D).size
		var b := cs.global_transform.basis
		var yaw := atan2(b.x.z, b.x.x) * -1.0
		var scl := b.get_scale()
		found.append({"path": path, "c": p, "s": sz * scl, "yaw": yaw, "xf": cs.global_transform})
	found.sort_custom(func(a, b2): return a.path < b2.path)
	for f in found:
		var c: Vector3 = f.c
		var sz: Vector3 = f.s
		print("COLLIDER %s | c[%.2f, %.2f, %.2f] s[%.2f, %.2f, %.2f] yaw %.2f | x %.2f..%.2f z %.2f..%.2f y %.2f..%.2f" % [
			f.path, c.x, c.y, c.z, sz.x, sz.y, sz.z, f.yaw, c.x - sz.x * .5, c.x + sz.x * .5, c.z - sz.z * .5, c.z + sz.z * .5,
			c.y - sz.y * .5, c.y + sz.y * .5])
	var views: Array = []
	if views_path != "":
		views = JSON.parse_string(FileAccess.get_file_as_string(views_path))
	else:
		views = [{"jump": "dodong", "label": "top_court", "eye": [88.0, 28.0, -64.0], "aim": [88.0, -3.0, -63.9]}]
	for v: Dictionary in views:
		var j := str(v.get("jump", "dodong"))
		if j != at:
			m.debug_command(1, "jump " + j)
			await settle()
			at = j
		var eye := o + _v(v.eye)
		var aim := o + _v(v.aim)
		var player: InteriorPlayer = main.player
		var stand: Array = v.get("stand", [])
		var feet := o + _v(stand) if stand.size() == 3 else Vector3(eye.x, eye.y - 1.6, eye.z)
		player.reset_motion(feet)
		s.team[s.local_id()].pos = player.global_position
		for k in m.enemies.keys():
			if is_instance_valid(m.enemies[k]) and not m.enemies[k].has_meta("boss"): m.enemies[k].queue_free()
			m.enemies.erase(k)
		if cam == null:
			cam = Camera3D.new()
			cam.fov = float(v.get("fov", 75.0))
			cam.far = 400.0
			root.add_child(cam)
			var lamp := OmniLight3D.new()
			lamp.light_energy = 4.0
			lamp.omni_range = 70.0
			lamp.omni_attenuation = .4
			cam.add_child(lamp)
			lines = MeshInstance3D.new()
			lines.mesh = ImmediateMesh.new()
			var em := StandardMaterial3D.new()
			em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			em.no_depth_test = bool(v.get("xray", true))
			em.vertex_color_use_as_albedo = true
			lines.material_override = em
			root.add_child(lines)
		cam.fov = float(v.get("fov", 75.0))
		cam.current = true
		cam.global_position = eye
		if (aim - eye).length() > .05: cam.look_at(aim, Vector3.UP)
		var im := lines.mesh as ImmediateMesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		var only: String = str(v.get("only", ""))
		for f in found:
			if only != "" and not str(f.path).contains(only):
				continue
			var xf: Transform3D = f.xf
			var hs: Vector3 = (f.s as Vector3) * .5
			var col := Color(.2, .8, 1.0) if _is_bound(f.path) else Color(1.0, .85, .2)
			var bx := Transform3D(xf.basis.orthonormalized(), xf.origin)
			for e: Array in [[0,1],[1,3],[3,2],[2,0],[4,5],[5,7],[7,6],[6,4],[0,4],[1,5],[2,6],[3,7]]:
				for k: int in e:
					im.surface_set_color(col)
					im.surface_add_vertex(bx * Vector3(hs.x * (1 if k & 1 else -1), hs.y * (1 if k & 2 else -1), hs.z * (1 if k & 4 else -1)))
		# A 1 m street-local grid tick every 5 m along the region's edges, to read positions off the pictures.
		for gx in range(int(region.position.x), int(region.end.x) + 1, 5):
			for gz in range(int(region.position.y), int(region.end.y) + 1, 5):
				var g := o + Vector3(gx, -3.4, gz)
				im.surface_set_color(Color(1, .3, .3) if gx % 10 == 0 and gz % 10 == 0 else Color(.6, .2, .2))
				im.surface_add_vertex(g - Vector3(.4, 0, 0))
				im.surface_set_color(Color(1, .3, .3) if gx % 10 == 0 and gz % 10 == 0 else Color(.6, .2, .2))
				im.surface_add_vertex(g + Vector3(.4, 0, 0))
				im.surface_set_color(Color(1, .3, .3) if gx % 10 == 0 and gz % 10 == 0 else Color(.6, .2, .2))
				im.surface_add_vertex(g - Vector3(0, 0, .4))
				im.surface_set_color(Color(1, .3, .3) if gx % 10 == 0 and gz % 10 == 0 else Color(.6, .2, .2))
				im.surface_add_vertex(g + Vector3(0, 0, .4))
		im.surface_end()
		await frames(20)
		await RenderingServer.frame_post_draw
		var img: Image = root.get_viewport().get_texture().get_image()
		img.resize(1280, 720)
		img.convert(Image.FORMAT_RGB8)
		var path := ProjectSettings.globalize_path(out_dir).path_join(str(v.label) + ".jpg")
		img.save_jpg(path, .9)
		print("COURT_VIEW ", path)
	quit(0)

func _v(a: Array) -> Vector3: return Vector3(float(a[0]), float(a[1]), float(a[2]))
