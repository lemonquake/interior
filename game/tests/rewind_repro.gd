extends SceneTree
## 0.81 (diagnostic): back and forth between the backstreets and Jonna's office (each jump back rebuilds the world),
## rendered, to catch the phone renderer's crash seen once in the sweep.
var main
func _initialize() -> void: call_deferred("_run")
func frames(n: int) -> void:
	for i in n: await process_frame
func _settled(s) -> void:
	await frames(10)
	for i in 1800:
		var cs = s.get("_chapter_screen")
		if s.get("_catching") != true and (cs == null or not cs.visible): break
		await process_frame
	await frames(45)
func _run() -> void:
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
	for round in 6:
		for place in ["mart", "office", "backstreets", "jonna"]:
			s = (current_scene as Node).get("coop") if current_scene != null else null
			if s == null or s.get("mission") == null:
				await frames(60)
				s = (current_scene as Node).get("coop")
			print("REPRO round %d jump %s -> %s" % [round, place, s.mission.debug_command(1, "jump " + place)])
			await frames(5)
			# (A jump back reloads the scene: wait for the new one.)
			for i in 600:
				await process_frame
				var cs = current_scene
				if cs != null and cs.get("coop") != null and cs.coop.get("mission") != null and cs.coop.active: break
			await _settled((current_scene as Node).coop)
			await frames(90)
	print("REPRO done")
	quit()
