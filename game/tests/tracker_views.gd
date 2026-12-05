extends SceneTree
## 0.90: the player tracker (scripts/coop/tracker.gd) in a real squad game: every player marked through walls with how
## far, pinned to the edge when out of view, and all of them on the radar; F7 turns it on and off.
##   godot --path game --script res://tests/tracker_views.gd -- [--mode=pvp|mission|survive] [--size=6] [--shots=<dir>]
##   two computers' worth, on one: the host with `--wait-peer`, then a second process with `--peer` (it joins 127.0.0.1,
##   turns its own tracker on and checks it lists everyone the host has).
## Prints TRACKER CHECK lines and TRACKER_VIEWS {passed, ...}.
var game
var session
var tracker: SquadTracker
var out := ""
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("TRACKER CHECK %s %s" % [label, ok])

func frames(n: int) -> void:
	for i in n: await process_frame

func shot(label: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless": return
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .9)

func wait_until(cond: Callable, limit: float) -> bool:
	var until := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < until:
		if cond.call(): return true
		await process_frame
	return cond.call()

## Opens and closes the debug menu, as Q W E R T Y does: from then on F7 answers.
func unlock() -> void:
	var menu: Node = root.get_tree().get_first_node_in_group("debug_menu")
	if menu == null: menu = game.get("debug_menu")
	menu.show_menu()
	await frames(3)
	menu.close()
	await frames(2)

func press_f7() -> void:
	# (Straight to the tracker's own key handler: this computer's real keys and mouse are shut out of the window.)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_F7
	k.keycode = KEY_F7
	k.pressed = true
	tracker._input(k)
	await frames(2)

## The tracker lists everyone, draws a mark for everyone else (on the view or on its edge) and an arrow for everyone.
func check_all(label: String) -> void:
	await frames(6)
	var listed := tracker.players().size()
	check(listed == session.team.size(), "%s: everyone listed (%d of %d)" % [label, listed, session.team.size()])
	var bad := 0
	for e: Dictionary in tracker.players():
		if not (e.pos as Vector3).is_finite(): bad += 1
	check(bad == 0, "%s: every place known (%d unknown)" % [label, bad])
	if DisplayServer.get_name() != "headless":
		check(tracker.drawn_marks + tracker.drawn_pinned == session.team.size() - 1, "%s: a mark for every other player (%d on the view, %d on the edge)" % [label, tracker.drawn_marks, tracker.drawn_pinned])
		check(tracker.drawn_arrows == session.team.size(), "%s: an arrow on the radar for everyone (%d)" % [label, tracker.drawn_arrows])

func run() -> void:
	var mode := "pvp"
	var size := 6
	var peer := false
	var wait_peer := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="): mode = a.trim_prefix("--mode=")
		elif a.begins_with("--size="): size = int(a.trim_prefix("--size="))
		elif a.begins_with("--shots="): out = a.trim_prefix("--shots=")
		elif a == "--peer": peer = true
		elif a == "--wait-peer": wait_peer = true
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	root.set_disable_input(true)
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	for w: String in InteriorArsenal.WEAPONS: InteriorArsenal.scene(w)
	session = game.coop
	tracker = SquadTracker.of(game)
	check(tracker != null, "the tracker is there before the menu is opened")
	if peer:
		session.page()
		session.address = "127.0.0.1"
		session.join_game()
		check(await wait_until(func(): return session.active and session.mission != null, 120.0), "joined the host's game")
		await create_timer(8.0).timeout
		await unlock()
		await press_f7()
		check(tracker.marks and tracker.map, "F7 turns it on (client)")
		await check_all("client")
		await shot("client")
		_finish()
		return
	session.set_kind(mode)
	if mode == "pvp":
		session.rules.size = size
		session.rules.prep = 4
		session.rules.time = 240
	session.host()
	if wait_peer:
		check(await wait_until(func(): return session.humans() >= 2, 120.0), "the second computer joined")
	if mode == "pvp": session.fill_bots()
	else:
		for i in 3: session.add_bot()
	session.start_game()
	check(await wait_until(func(): return session.active and session.mission != null, 60.0), "the game is up")
	if mode == "pvp":
		await wait_until(func(): return session.mission.rphase == "live", 40.0)
	await create_timer(3.0).timeout
	# Off at first; F7 turns both parts on.
	check(not tracker.on(), "off until asked for")
	# F7 is a debug key: nothing until the debug menu has been opened in this run.
	await press_f7()
	check(not tracker.on() and not tracker.armed, "F7 does nothing before the debug menu is opened")
	await unlock()
	check(tracker.armed, "opening the debug menu arms F7")
	await press_f7()
	check(tracker.marks and tracker.map and tracker.visible, "F7 turns it on")
	await check_all(mode)
	await shot("%s_marks" % mode)
	# Turned round: the others behind, pinned to the edge.
	game.player.rotate_y(PI)
	await create_timer(.6).timeout
	await check_all("%s turned" % mode)
	await shot("%s_behind" % mode)
	game.player.rotate_y(PI)
	# The infected on the radar (the squad game: there are some).
	tracker.infected = true
	await create_timer(1.5).timeout
	await shot("%s_infected" % mode)
	if wait_peer:
		# Give the second computer time to look before the game goes.
		await create_timer(20.0).timeout
	await press_f7()
	check(not tracker.marks and not tracker.map, "F7 turns it off")
	await create_timer(1.8).timeout
	check(not tracker.visible, "nothing drawn once it is off")
	_finish()

func _finish() -> void:
	print("TRACKER_VIEWS ", JSON.stringify({"passed": failed.is_empty(), "checks": checks, "failures": failed}))
	quit(0 if failed.is_empty() else 1)
