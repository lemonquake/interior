extends SceneTree
## 0.81 (diagnostic): pictures from given street-local spots: `--jump=<place> --spots=x,y,z,yaw_deg;x,y,z,yaw_deg --out=<dir>`.
var main
func _initialize() -> void: call_deferred("_run")
func frames(n: int) -> void:
	for i in n: await process_frame
func _run() -> void:
	var jump := "backstreets"
	var spots := ""
	var out := "user://shots"
	var tag := "spot"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jump="): jump = a.trim_prefix("--jump=")
		if a.begins_with("--spots="): spots = a.trim_prefix("--spots=")
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--tag="): tag = a.trim_prefix("--tag=")
	var find := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--find="): find = a.trim_prefix("--find=")
	if find != "": InteriorBoxKit.trace = true
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await frames(40)
	main.set_meta("performance_audit", true)
	var s = main.coop
	s.host()
	s.fill_bots()
	s.start_game()
	await frames(20)
	var m = s.mission
	m.harmless = true
	s.harmless = true
	print("SPOT > ", m.debug_command(1, "jump " + jump))
	await frames(10)
	for i in 1500:
		var cs = s.get("_chapter_screen")
		if s.get("_catching") != true and (cs == null or not cs.visible): break
		await process_frame
	await frames(60)
	# `--find=<code line word>`: the first few boxes laid by that line (world), each looked at from 1.6 m in front.
	if find != "":
		var holder := {}
		for mi in main.find_children("*", "MeshInstance3D", true, false):
			var g := mi as MeshInstance3D
			if g.mesh == null: continue
			for kk in g.mesh.get_meta("kits", []): holder[kk] = g
		var picks: Array = []
		for e: Array in InteriorBoxKit.traced:
			if not str(e[2]).contains(find) or not holder.has(e[3]): continue
			# (The old posters, not the pipes: half a metre tall, a centimetre thick.)
			if find == "_blank" and (absf((e[1] as Vector3).y - .5) > .01 or (e[1] as Vector3).z > .02): continue
			var g: MeshInstance3D = holder[e[3]]
			if not g.is_visible_in_tree(): continue
			var xf: Transform3D = g.global_transform * (e[0] as Transform3D)
			var lo: Vector3 = xf.origin - m.Street.ORIGIN
			if lo.z < 80.0 or lo.z > 160.0: continue
			picks.append(xf)
		print("SPOT found %d" % picks.size())
		var list := []
		for xf: Transform3D in picks.slice(0, 4):
			var n: Vector3 = xf.basis.orthonormalized().z
			if absf(n.x) < absf(n.z): n = Vector3(0, 0, signf(n.z))
			else: n = Vector3(signf(n.x), 0, 0)
			# (From the lane's side: whichever of the two is open.)
			var o: Vector3 = xf.origin - m.Street.ORIGIN
			var eye: Vector3 = o + n * 1.8
			if m.ground(m.Street.ORIGIN + eye + Vector3.UP).y < -5.0 or not m.ground(m.Street.ORIGIN + Vector3(eye.x, 1.0, eye.z)).is_finite(): eye = o - n * 1.8
			var look: Vector3 = o - eye
			list.append("%.2f,0,%.2f,%.1f" % [eye.x, eye.z, rad_to_deg(atan2(-look.x, -look.z))])
		spots = ";".join(PackedStringArray(list))
	var k := 0
	for sp in spots.split(";"):
		var v := sp.split(",")
		var at: Vector3 = m.Street.ORIGIN + Vector3(float(v[0]), float(v[1]), float(v[2]))
		s.debug_move_one(1, at, deg_to_rad(float(v[3])))
		for id in s.bots.bots: s.bots.bots[id].body.global_position = at + Vector3(0, 0, -6)
		await frames(50)
		main.player.rotation.y = deg_to_rad(float(v[3]))
		await frames(20)
		var img := root.get_viewport().get_texture().get_image()
		img.save_jpg(out.path_join("%s_%d.jpg" % [tag, k]), .9)
		print("SPOT %d at %s yaw %s" % [k, str(at - m.Street.ORIGIN), v[3]])
		k += 1
	s.end_session()
	quit()
