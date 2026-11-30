extends SceneTree
## 0.77 (tests only): what one kill costs the frame it happens in (the body going limp: its ragdoll, the blood), at a
## place, rendered and uncapped. Infected are made where asked, left a moment, then shot dead one a second; the frames
## round each death are timed, split as tests/walk_sampler.gd splits them.
##   godot --path game --script res://tests/kill_cost.gd -- --render-size=1920x1080 [--jump=hosp3f] [--n=8] [--kind=77]
## Prints INTERIOR_KILL_COST {json} per kill and a summary.
var main
var s
var m
var sampler

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _run() -> void:
	var jump := "hosp3f"
	var n := 8
	var kind := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jump="): jump = a.trim_prefix("--jump=")
		if a.begins_with("--n="): n = int(a.trim_prefix("--n="))
		if a.begins_with("--kind="): kind = int(a.trim_prefix("--kind="))
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40: await process_frame
	for path in InteriorArsenal.model_paths(): InteriorArsenal.scene(path.get_file().get_basename())
	if FileAccess.file_exists("res://assets/boot_manifest.json"):
		var man = JSON.parse_string(FileAccess.get_file_as_string("res://assets/boot_manifest.json"))
		for path: String in man.get("resources", []):
			if ResourceLoader.exists(path): InteriorLoadClock.kept.append(ResourceLoader.load(path))
	main.set_meta("performance_audit", true)
	s = main.coop
	s.host()
	s.start_game()
	for i in 20: await process_frame
	main._apply_quality(2)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	m = s.mission
	m.harmless = true
	s.harmless = true
	print("KILL > jump ", jump, " -> ", m.debug_command(1, "jump " + jump))
	await frames(10)
	for i in 3000:
		var cs = s.get("_chapter_screen")
		if s.board_open:
			for id: int in s.team: s.team[id].next_ready = true
			s._board_ready()
		if s.get("_catching") != true and (cs == null or not cs.visible) and not s.board_open: break
		await process_frame
	await frames(120)
	sampler = (load("res://tests/walk_sampler.gd") as GDScript).new()
	root.add_child(sampler)
	var player: Node3D = main.player
	var fwd := -player.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var made: Array = []
	for i in n:
		var at: Vector3 = player.global_position + fwd * (5.0 + i * .9) + fwd.cross(Vector3.UP) * ((i % 3) - 1) * 1.2
		var z = m.spawn_exact(at, true, false, kind if kind >= 0 else 0) if m.has_method("spawn_exact") else m.spawn(at, true, false, kind if kind >= 0 else 0)
		if z != null: made.append(z)
	await frames(180)
	Engine.max_fps = 0
	sampler.start()
	await frames(240)
	var kills: Array = []
	for z in made:
		if not is_instance_valid(z): continue
		var key = m.enemies.find_key(z)
		if key == null: continue
		var before: int = sampler.rows.size()
		var t0 := Time.get_ticks_usec()
		m.damage(1, key, "head", z.global_position + Vector3.UP * 1.5, fwd, 999.0, 60.0)
		var call_ms := (Time.get_ticks_usec() - t0) / 1000.0
		await frames(60)
		var after: Array = sampler.rows.slice(before, before + 8)
		var worst := 0.0
		for r in after: worst = maxf(worst, float(r[1]))
		var row := {"call_ms": snappedf(call_ms, .01), "worst_frame_ms": worst,
			"frames": after.map(func(r): return [r[1], r[2], r[3], r[4], r[5]])}
		kills.append(row)
		print("INTERIOR_KILL_COST ", JSON.stringify(row))
		await frames(60)
	var base: Array = []
	for r in sampler.rows.slice(0, 240): base.append(float(r[1]))
	base.sort()
	var calls: Array = kills.map(func(k): return k.call_ms)
	calls.sort()
	print("INTERIOR_KILL_COST ", JSON.stringify({"summary": true, "base_median": base[base.size() / 2] if not base.is_empty() else 0.0,
		"call_ms_median": calls[calls.size() / 2] if not calls.is_empty() else 0.0, "call_ms_worst": calls[-1] if not calls.is_empty() else 0.0, "kills": kills.size()}))
	s.end_session()
	quit()
