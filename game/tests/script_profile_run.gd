extends SceneTree
## 0.81 (diagnostic): the scripts' time per part of the tree at the given places (tests/script_profile.gd).
##   godot --path game --script res://tests/script_profile_run.gd -- --render-size=1920x1080 --quality=2 --places=jump:mart
var main
var s
var m
var prof

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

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
	prof = (load("res://tests/script_profile.gd") as GDScript).new()
	prof.long_ms = 1e9
	root.add_child(prof)
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await frames(40)
	for path in InteriorArsenal.model_paths():
		InteriorArsenal.scene(path.get_file().get_basename())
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
		print("PROFILE > ", m.debug_command(1, "%s %s" % [parts[0], parts[1]]))
		await frames(10)
		for i in 1500:
			var cs = s.get("_chapter_screen")
			if s.get("_catching") != true and (cs == null or not cs.visible): break
			await process_frame
		await frames(45)
		if not "--live" in OS.get_cmdline_user_args(): _quiet()
		await frames(45)
		Engine.max_fps = 0
		prof.arm(main)
		prof.reset()
		var ms = m.get_script()
		ms.tick_sums.clear()
		if "--bots" in OS.get_cmdline_user_args():
			for k in 6:
				await frames(60)
				for id in s.bots.bots:
					var b = s.bots.bots[id]
					var me: Vector3 = b.body.global_position
					print("BOT %d at %s dest %s mode %s path %d wait %.2f stuck %.1f straight %s" % [id, str((me - m.Street.ORIGIN).snapped(Vector3.ONE * .1)), str((b.dest - m.Street.ORIGIN).snapped(Vector3.ONE * .1)), b.mode, b.path.size(), b.path_wait, b.stuck, str(b.straight)])
		await frames(400)
		prof.dump(spec)
		prof.disarm()
		var rows := []
		for k in ms.tick_sums:
			var e: Array = ms.tick_sums[k]
			rows.append([float(e[0]) / maxf(1, int(e[1])), k, int(e[1])])
		rows.sort_custom(func(a, b): return a[0] > b[0])
		for r in rows.slice(0, 12): print("TICKPART %s %6.3f ms  %s (%d)" % [spec, r[0], r[1], r[2]])
	s.end_session()
	quit()
