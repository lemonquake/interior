extends SceneTree
## 0.81 (diagnostic): where the graphics card's time goes, pass by pass (the renderer's own timestamps), and where the
## frame's processor time goes, at the given places.
##   godot --path game --script res://tests/gpu_passes.gd -- --render-size=1920x1080 --quality=2 --places=go:bridge,jump:gate
var main
var s
var m

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _passes(label: String) -> void:
	var rd := RenderingServer.get_rendering_device()
	EngineDebugger.profiler_enable("visual", true)
	var rid := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await frames(3)
	# Without the debugger the renderer's own timestamps may be off: then the effects are switched off one at a time.
	var sums := {}
	var n := 0
	for f in 60:
		await process_frame
		if rd == null: continue
		var c := rd.get_captured_timestamps_count()
		if c < 2: continue
		n += 1
		for i in range(1, c):
			var name := rd.get_captured_timestamp_name(i)
			var dt := (rd.get_captured_timestamp_gpu_time(i) - rd.get_captured_timestamp_gpu_time(i - 1)) / 1000000.0
			sums[name] = float(sums.get(name, 0.0)) + dt
	var rows := []
	for k in sums: rows.append([float(sums[k]) / maxf(1, n), k])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var tot := 0.0
	for r in rows: tot += r[0]
	print("GPU %s: %.2f ms over %d passes (%d frames)" % [label, tot, rows.size(), n])
	for r in rows.slice(0, 16): print("GPU   %6.3f ms  %s" % [r[0], r[1]])
	await _toggles(label)

var last_cpu := 0.0
var last_draws := 0
func _gpu_ms() -> float:
	var rid := root.get_viewport().get_viewport_rid()
	await frames(20)
	var t := 0.0
	var c := 0.0
	var d := 0
	for i in 40:
		await process_frame
		t += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		c += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		d += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	last_cpu = c / 40.0
	last_draws = d / 40
	return t / 40.0

func _toggles(label: String) -> void:
	var env: Environment = root.get_viewport().world_3d.environment if root.get_viewport().world_3d != null and root.get_viewport().world_3d.environment != null else null
	if env == null:
		for n in main.find_children("*", "WorldEnvironment", true, false): env = (n as WorldEnvironment).environment
	var base: float = await _gpu_ms()
	var out := "GPU %s toggles: all %.2f (cpu %.2f, %d draws)" % [label, base, last_cpu, last_draws]
	for prop in ["volumetric_fog_enabled", "ssao_enabled", "glow_enabled", "fog_enabled", "ssr_enabled", "ssil_enabled", "sdfgi_enabled"]:
		if env == null or not bool(env.get(prop)): continue
		env.set(prop, false)
		var t: float = await _gpu_ms()
		env.set(prop, true)
		out += ", %s off %.2f" % [prop.trim_suffix("_enabled"), t]
	# Every shadow off (the lights still lit).
	var shadowed: Array = []
	for n in main.find_children("*", "Light3D", true, false):
		if (n as Light3D).shadow_enabled and not n is DirectionalLight3D:
			shadowed.append(n)
			(n as Light3D).shadow_enabled = false
	var t2: float = await _gpu_ms()
	for l in shadowed: (l as Light3D).shadow_enabled = true
	out += ", lamp shadows off %.2f (cpu %.2f, %d draws; %d lamps)" % [t2, last_cpu, last_draws, shadowed.size()]
	var moons: Array = []
	for n in main.find_children("*", "DirectionalLight3D", true, false):
		if (n as Light3D).shadow_enabled:
			moons.append(n)
			(n as Light3D).shadow_enabled = false
	var t3: float = await _gpu_ms()
	for l in moons: (l as Light3D).shadow_enabled = true
	out += ", moon shadow off %.2f" % t3
	# The lens (bodycam canvas layers) and the 3D view at 70% scale.
	var vp := root.get_viewport()
	var sc := vp.scaling_3d_scale
	vp.scaling_3d_scale = .5
	var t4: float = await _gpu_ms()
	vp.scaling_3d_scale = sc
	out += ", half scale %.2f" % t4
	print(out)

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
		print("GPU > ", m.debug_command(1, "%s %s" % [parts[0], parts[1]]))
		await frames(10)
		for i in 1500:
			var cs = s.get("_chapter_screen")
			if s.get("_catching") != true and (cs == null or not cs.visible): break
			await process_frame
		await frames(90)
		Engine.max_fps = 0
		await _passes(spec)
	s.end_session()
	quit()
