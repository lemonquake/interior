extends SceneTree
## 0.77 (tests only): what it costs to hide and show a whole part of a district (a root of the hospital or the Rip
## Room, as their `_view` does by the viewer's position) by its `visible`, against taking its drawn things off the
## render layers (the stream ring's way). Rendered, uncapped. Per root: the frames right after each switch.
##   godot --path game --script res://tests/flip_cost.gd -- --render-size=1920x1080 [--jump=rip2]
## Prints INTERIOR_FLIP_COST {json} per root and way.
var main
var s
var m

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _timed(n: int) -> Array:
	var out := []
	var prev := Time.get_ticks_usec()
	for i in n:
		await process_frame
		var now := Time.get_ticks_usec()
		out.append(snappedf((now - prev) / 1000.0, .01))
		prev = now
	return out

func _run() -> void:
	var jump := "rip2"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jump="): jump = a.trim_prefix("--jump=")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40: await process_frame
	main.set_meta("performance_audit", true)
	s = main.coop
	s.host()
	s.start_game()
	for i in 20: await process_frame
	main._apply_quality(2)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	m = s.mission
	m.harmless = true
	s.harmless = true
	print("FLIP > jump ", jump, " -> ", m.debug_command(1, "jump " + jump))
	await frames(10)
	for i in 3000:
		var cs = s.get("_chapter_screen")
		if s.board_open:
			for id: int in s.team: s.team[id].next_ready = true
			s._board_ready()
		if s.get("_catching") != true and (cs == null or not cs.visible) and not s.board_open: break
		await process_frame
	await frames(200)
	Engine.max_fps = 0
	var place = m.riproom if jump.begins_with("rip") else m.hospital
	# The district's own view is held still while roots are switched here.
	place.set_meta("hold_view", true)
	var base: Array = await _timed(240)
	base.sort()
	print("INTERIOR_FLIP_COST ", JSON.stringify({"base_median": base[base.size() / 2], "base_p99": base[int(base.size() * .99)]}))
	for ri in place.roots.size():
		var r: Node3D = place.roots[ri]
		if not is_instance_valid(r): continue
		var vis := r.find_children("*", "VisualInstance3D", true, false)
		var was := r.visible
		# By `visible`: off then on (or on then off), three times.
		var by_vis := []
		for k in 3:
			r.visible = not r.visible
			by_vis.append_array(await _timed(2))
			await frames(20)
			r.visible = not r.visible
			by_vis.append_array(await _timed(2))
			await frames(20)
		# By layers: every drawn thing under it off every layer, then back.
		var masks := PackedInt32Array()
		for v: VisualInstance3D in vis: masks.append(v.layers)
		var by_layer := []
		r.visible = true
		await frames(30)
		for k in 3:
			var t0 := Time.get_ticks_usec()
			for v: VisualInstance3D in vis: v.layers = 0
			var set_ms := (Time.get_ticks_usec() - t0) / 1000.0
			by_layer.append(snappedf(set_ms, .01))
			by_layer.append_array(await _timed(2))
			await frames(20)
			t0 = Time.get_ticks_usec()
			for j in vis.size(): (vis[j] as VisualInstance3D).layers = masks[j]
			by_layer.append(snappedf((Time.get_ticks_usec() - t0) / 1000.0, .01))
			by_layer.append_array(await _timed(2))
			await frames(20)
		r.visible = was
		await frames(20)
		print("INTERIOR_FLIP_COST ", JSON.stringify({"root": r.name, "drawn": vis.size(), "visible_ms": by_vis, "layers_ms_set_then_frames": by_layer}))
	s.end_session()
	quit()
