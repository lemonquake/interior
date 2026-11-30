extends SceneTree
## 0.77 (tests only): what one step of the PC's adaptive render scale costs (performance.gd moves the 3D view's
## scaling_3d_scale by .05 at most once a second while the card runs over or well under its budget). At a place
## (debug jump), rendered and uncapped: frames with the scale left alone, then a step every second, the frames right
## after each step against the rest.
##   godot --path game --script res://tests/scale_cost.gd -- --render-size=1920x1080 [--jump=hosp2f] [--quality=2]
## Prints INTERIOR_SCALE_COST {json}.
var main
var s
var m

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _run() -> void:
	var jump := "hosp2f"
	var quality := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jump="): jump = a.trim_prefix("--jump=")
		if a.begins_with("--quality="): quality = int(a.trim_prefix("--quality="))
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40: await process_frame
	main.set_meta("performance_audit", true)
	s = main.coop
	s.host()
	s.start_game()
	for i in 20: await process_frame
	main._apply_quality(quality)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	m = s.mission
	m.harmless = true
	s.harmless = true
	print("SCALE > jump ", jump, " -> ", m.debug_command(1, "jump " + jump))
	await frames(10)
	for i in 3000:
		var cs = s.get("_chapter_screen")
		if s.board_open:
			for id: int in s.team: s.team[id].next_ready = true
			s._board_ready()
		if s.get("_catching") != true and (cs == null or not cs.visible) and not s.board_open: break
		await process_frame
	await frames(240)
	var vp: Viewport = main.get_viewport()
	var base: Array[float] = []
	var after: Array[float] = []
	var t := Time.get_ticks_usec()
	var prev := t
	while Time.get_ticks_usec() - t < 4000000:
		await process_frame
		var now := Time.get_ticks_usec()
		base.append((now - prev) / 1000.0)
		prev = now
	var scales := [.95, 1.0, .95, .9, .95, 1.0, .95, .9, .85, .9]
	for sc in scales:
		vp.scaling_3d_scale = sc
		var t1 := Time.get_ticks_usec()
		var p1 := t1
		var k := 0
		while Time.get_ticks_usec() - t1 < 1000000:
			await process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - p1) / 1000.0
			p1 = now
			if k < 3: after.append(ms)
			else: base.append(ms)
			k += 1
	base.sort()
	var row := {"jump": jump, "base_median_ms": snappedf(base[base.size() / 2], .01), "base_p99_ms": snappedf(base[int(base.size() * .99)], .01),
		"base_worst_ms": snappedf(base[-1], .01), "after_step_ms": after.map(func(x): return snappedf(x, .1))}
	print("INTERIOR_SCALE_COST ", JSON.stringify(row))
	s.end_session()
	quit()
