extends SceneTree
## 0.81 (diagnostic): the same view with the world ring on and off (pop-in check).
##   godot --path game --script res://tests/shadow_mode_shots.gd -- --render-size=1920x1080 --quality=2 --out=<dir> --places=jump:gate
var main
var s
var m

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _shot(out: String, name: String) -> void:
	await frames(30)
	var d := 0
	for i in 20:
		await process_frame
		d += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var img := root.get_viewport().get_texture().get_image()
	img.save_jpg(out.path_join(name + ".jpg"), .88)
	print("SHOT %s draws %d" % [name, d / 20])

func _run() -> void:
	var quality := 2
	var list := ""
	var out := "user://shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="): quality = int(a.trim_prefix("--quality="))
		if a.begins_with("--places="): list = a.trim_prefix("--places=")
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await frames(40)
	main.set_meta("performance_audit", true)
	s = main.coop
	s.host()
	s.fill_bots()
	s.start_game()
	await frames(20)
	main._apply_quality(quality)
	m = s.mission
	m.harmless = true
	s.harmless = true
	for spec in list.split(","):
		var parts := spec.split(":")
		print("SHOT > ", m.debug_command(1, "%s %s" % [parts[0], parts[1]]))
		await frames(10)
		for i in 1500:
			var cs = s.get("_chapter_screen")
			if s.get("_catching") != true and (cs == null or not cs.visible): break
			await process_frame
		await frames(90)
		var tag := parts[1]
		await _shot(out, tag + "_ring_on")
		main.stream.set_enabled(false)
		await _shot(out, tag + "_ring_off")
		main.stream.set_enabled(true)
		continue
		var omnis: Array = []
		for n in main.find_children("*", "OmniLight3D", true, false):
			if (n as OmniLight3D).shadow_enabled and (n as OmniLight3D).omni_shadow_mode == OmniLight3D.SHADOW_CUBE:
				omnis.append(n)
				(n as OmniLight3D).omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		await _shot(out, tag + "_dp")
		for n in omnis: (n as OmniLight3D).omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	s.end_session()
	quit()
