extends SceneTree
## 0.81 (diagnostic): the median frame (uncapped) at a place under changes: as is, the 3D view at half scale, the lens
## layers hidden, the 3D view not drawn at all; and the renderer's own setup / viewport CPU / GPU times.
##   godot --path game --script res://tests/frame_probe.gd -- --render-size=1920x1080 --quality=2 --places=go:courtyard
var main
var s
var m

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _median(n := 240) -> Array:
	var rid := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await frames(30)
	var t := []
	var prev := Time.get_ticks_usec()
	var setup := 0.0
	var cpu := 0.0
	var gpu := 0.0
	for i in n:
		await process_frame
		var now := Time.get_ticks_usec()
		t.append((now - prev) / 1000.0)
		prev = now
		setup += RenderingServer.get_frame_setup_time_cpu()
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	t.sort()
	return [t[t.size() / 2], t[int(t.size() * .99)], setup / n, cpu / n, gpu / n]

func _quiet() -> void:
	for k in m.enemies.keys():
		if m.enemies[k].has_meta("boss"): continue
		if m.enemies[k].asleep: continue
		m.enemies[k].queue_free()
		m.enemies.erase(k)
	m.wave_left = 0
	m.next_spawn = 9999.0

func _run() -> void:
	var quality := 2
	var list := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="): quality = int(a.trim_prefix("--quality="))
		if a.begins_with("--places="): list = a.trim_prefix("--places=")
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
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	m = s.mission
	m.harmless = true
	s.harmless = true
	for spec in list.split(","):
		var parts := spec.split(":")
		print("PROBE > ", m.debug_command(1, "%s %s" % [parts[0], parts[1]]))
		await frames(10)
		for i in 1500:
			var cs = s.get("_chapter_screen")
			if s.get("_catching") != true and (cs == null or not cs.visible): break
			await process_frame
		await frames(60)
		_quiet()
		Engine.max_fps = 0
		var out := []
		var r: Array = await _median()
		out.append("as is %.2f ms (1%% %.1f; setup %.2f cpu %.2f gpu %.2f)" % r)
		if "--quick" in OS.get_cmdline_user_args():
			r = await _median(400)
			out.append("again %.2f ms (1%% %.1f)" % [r[0], r[1]])
			print("PROBE %s: %s" % [spec, " | ".join(PackedStringArray(out))])
			continue
		var vp := root.get_viewport()
		var sc := vp.scaling_3d_scale
		vp.scaling_3d_scale = .5
		r = await _median()
		vp.scaling_3d_scale = sc
		out.append("half scale %.2f (gpu %.2f)" % [r[0], r[4]])
		var layers: Array = []
		for c in main.get_children():
			if c is CanvasLayer and (c as CanvasLayer).visible:
				layers.append(c)
				(c as CanvasLayer).visible = false
		r = await _median()
		for c in layers: (c as CanvasLayer).visible = true
		out.append("no canvas layers %.2f" % r[0])
		# Each canvas layer alone hidden, and the gun's own viewport not drawn.
		for c in main.get_children():
			if c is CanvasLayer and (c as CanvasLayer).visible:
				(c as CanvasLayer).visible = false
				r = await _median(160)
				(c as CanvasLayer).visible = true
				out.append("no %s %.2f" % [str(c.name).left(24), r[0]])
		for sv in main.find_children("*", "SubViewport", true, false):
			var was: int = (sv as SubViewport).render_target_update_mode
			(sv as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
			r = await _median(160)
			(sv as SubViewport).render_target_update_mode = was
			out.append("%s off %.2f (was mode %d)" % [str(sv.get_parent().name).left(20), r[0], was])
		vp.disable_3d = true
		r = await _median()
		vp.disable_3d = false
		out.append("no 3D %.2f" % r[0])
		print("PROBE %s: %s" % [spec, " | ".join(PackedStringArray(out))])
	s.end_session()
	quit()
