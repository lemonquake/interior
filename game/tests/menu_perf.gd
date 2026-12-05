extends SceneTree
## 0.94: the frame rate of the screens a player sits in between games, rendered and uncapped: the home screen, the
## Multiplayer screen (browsing), a room with four squad AI in the 3D squad room, the Profile page (its turntable) and
## the Sleepy Store over the room. Each is held `--secs` seconds (default 6) after a second to settle.
##   godot --path game --script res://tests/menu_perf.gd -- [--quality=2] [--render-size=1920x1080] [--front]
##   phone: --rendering-method gl_compatibility ... -- --mobile-test --render-size=1600x720 --quality=0
## Prints MENU_PERF {json} per screen: median fps, 1% low, worst frame, CPU/GPU render ms, draw calls.
var game
var secs := 6.0

func _initialize() -> void: run.call_deferred()

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="): return a.trim_prefix("--" + k + "=")
	return d

func measure(label: String) -> void:
	for i in 60: await process_frame
	var times: Array = []
	var cpu := 0.0
	var gpu := 0.0
	var draws := 0.0
	var vp := root.get_viewport_rid()
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < int(secs * 1e6):
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var n := maxi(times.size(), 1)
	var sorted := times.duplicate()
	sorted.sort()
	var med: float = sorted[n / 2]
	var p99: float = sorted[mini(n - 1, int(n * .99))]
	print("MENU_PERF " + JSON.stringify({"screen": label, "frames": n, "median_fps": snappedf(1000.0 / med, .1),
		"low1_fps": snappedf(1000.0 / p99, .1), "worst_ms": snappedf(sorted[n - 1], .1),
		"cpu_ms": snappedf(cpu / n, .01), "gpu_ms": snappedf(gpu / n, .01), "draws": int(draws / n)}))

func run() -> void:
	secs = float(_arg("secs", "6"))
	if "--front" in OS.get_cmdline_user_args():
		root.always_on_top = true
		DisplayServer.window_move_to_foreground()
	var rs := _arg("render-size", "1920x1080").split("x")
	root.size = Vector2i(int(rs[0]), int(rs[1]))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	game._apply_quality(int(_arg("quality", "2")))
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await measure("home")
	var session = game.coop
	session.page()
	await measure("multiplayer_browse")
	session.host()
	for i in 4: session.add_bot()
	await measure("room_4_ai")
	game.open_profile("overview", "multiplayer")
	await measure("profile_over_room")
	game.profile_ui.show_tab("store")
	await measure("store_over_room")
	game.profile_ui._back()
	session.end_session()
	game._show_menu("home")
	game.open_profile("customize")
	await measure("profile_customize")
	print("MENU_PERF_DONE")
	quit(0)
