extends SceneTree
## 0.77 (tests only): what a line of talk costs the frame it comes up in (the subtitle's text, its glyphs drawn into
## the font's atlas the first time they are seen at that size), and the same line again. Phone mode is the case:
##   godot --path game --rendering-method gl_compatibility --script res://tests/say_cost.gd -- --mobile-test
##       --quality=0 --render-size=1600x720 [--jump=hospital]
## Prints INTERIOR_SAY_COST {json}.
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
		out.append(snappedf((now - prev) / 1000.0, .1))
		prev = now
	return out

func _run() -> void:
	var jump := "hospital"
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
	m = s.mission
	m.harmless = true
	s.harmless = true
	print("SAY > jump ", jump, " -> ", m.debug_command(1, "jump " + jump))
	await frames(10)
	for i in 3000:
		var cs = s.get("_chapter_screen")
		if s.board_open:
			for id: int in s.team: s.team[id].next_ready = true
			s._board_ready()
		if s.get("_catching") != true and (cs == null or not cs.visible) and not s.board_open: break
		await process_frame
	await frames(240)
	Engine.max_fps = 0
	var base: Array = await _timed(120)
	var lines := ["Doctor Louie\nThe government is planning to decimate this part of the city. It has already been greenlit.",
		"Officer\nThe shutters are coming down behind you! Go!",
		"Doctor Louie\nThe government is planning to decimate this part of the city. It has already been greenlit."]
	var out := {"base": base.slice(0, 10)}
	for i in lines.size():
		m.say(lines[i], 6)
		var t: Array = await _timed(8)
		out["line_%d" % i] = t
		await frames(60)
	print("INTERIOR_SAY_COST ", JSON.stringify(out))
	s.end_session()
	quit()
