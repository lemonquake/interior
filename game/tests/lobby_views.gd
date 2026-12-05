extends SceneTree
## 0.88: the multiplayer screens, pictured: browse, the three cards, the room of each game.
##   godot --path game --script res://tests/lobby_views.gd -- --shots=<dir> [--mobile-test]
var game
var session
var out := ""
var failed: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failed.append(label)
	print("LOBBY CHECK %s %s" % [label, ok])

func shot(label: String, frames := 40) -> void:
	for i in frames: await process_frame
	if out == "" or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .9)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): out = a.trim_prefix("--shots=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.page()
	var ui = session.ui
	session.lobby.players = {"a": {"n": "Test 1", "s": "hosting", "seen": 9e9, "v": session.lobby.version, "g": {"kind": "pvp", "mission": "Survive the Night PvP", "max": 20, "p": 7, "b": 5, "st": "lobby"}},
		"b": {"n": "Test 2", "s": "hosting", "seen": 9e9, "v": session.lobby.version, "g": {"kind": "survive", "mission": "Survive the Night", "max": 5, "p": 2, "b": 1, "st": "lobby"}},
		"c": {"n": "Test 3", "s": "in a game", "seen": 9e9, "v": session.lobby.version, "g": {"kind": "mission", "mission": "Olivar Family Mart", "max": 5, "p": 4, "b": 0, "st": "playing"}}}
	ui.refresh()
	await shot("1_browse")
	check(ui.view == "browse", "browse")
	ui._open_modes()
	await shot("2_cards")
	check(ui.view == "modes", "the three cards")
	for kind in ["pvp", "survive", "mission"]:
		session.set_kind(kind)
		ui._picking = false
		session.host()
		check(session.kind == kind and ui.view == "room" and ui._room_kind == kind, "the room of %s" % kind)
		if kind == "pvp":
			session.set_rule("size", 12)
			session.set_rule("score", 20)
			session.fill_bots()
			check(session.team.size() == 24 and session.side_count(0) == 12, "twelve a side (%d)" % session.team.size())
			session.pick_side(1)
			check(session.side_of(1) == 1 and session.side_count(1) == 12, "the host changes sides, an AI makes room")
		elif kind == "survive": session.add_bot()
		else:
			session.fill_bots()
			session.team[-1].ready = false
		await shot("3_room_" + kind, 120)
		# Up to six stand in the room, as many as its width has space for (PvP: this player's side), the rest "+N".
		var places: int = ui._stage._count if is_instance_valid(ui._stage) else -1
		var side: int = 12 if kind == "pvp" else session.team.size()
		var want: int = mini(places, side)
		check(is_instance_valid(ui._stage) and ui._stage.standing() == want and places >= mini(side, 3), "the squad room stands them (%d of %d, %d places)" % [ui._stage.standing() if is_instance_valid(ui._stage) else -1, want, places])
		if kind == "pvp": check(ui._stage._more.text == "+%d MORE" % (12 - places), "the rest of the side (%s)" % ui._stage._more.text)
		# No plate over another, and none past the room's edges.
		var plates: Array = []
		for s: Dictionary in ui._stage._slots:
			if (s.plate as Control).visible: plates.append((s.plate as Control).get_global_rect())
		var apart := true
		for i in plates.size():
			for j in range(i + 1, plates.size()):
				if (plates[i] as Rect2).grow(-2).intersects(plates[j]): apart = false
		check(apart, "the plates stand apart (%d)" % plates.size())
		if kind == "pvp":
			ui._change_kind("survive")
			check(session.kind == "survive" and session.team.size() <= 5, "another game without leaving (%d)" % session.team.size())
			ui._change_kind("pvp")
		session.end_session()
		game._show_menu("multiplayer")
	print("LOBBY_VIEWS ", "ok" if failed.is_empty() else "FAIL: " + str(failed))
	quit(0 if failed.is_empty() else 1)
