extends SceneTree
## 0.94: drop-in and rejoin. The host opens Survive the Night with a full squad (four of the squad AI) and starts it;
## a second game (started by this test, `--role=join`) joins by address while it goes on: it takes an AI's place, its
## game begins in the night as it is (snapshots, what is built), the host sees it. Then its connection "drops" and it
## rejoins from the results (the world rebuilt, straight back in by the same address): in again, in another AI's place.
## (`--kind=pvp`: the same in a PvP game, five AI a side short of full: the joiner takes the place of an AI on the
## side with fewer players.)
##   godot --headless --path game --script res://tests/dropin.gd [-- --kind=pvp]
## (the joiner's own checks come back through a file; SLEEP_COOP_PORT sets the port)
var game
var session
var role := "host"
var port := 25108
var out := ""
var failed: Array = []
var checks := 0
var kind := "survive"

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("DROPIN CHECK [%s] %s %s" % [role, label, ok])

func wait_for(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call(): return true
		await process_frame
	return cond.call()

func humans(s) -> Array: return s.team.keys().filter(func(i): return i > 0)
func bots(s) -> Array: return s.team.keys().filter(func(i): return i < 0)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.trim_prefix("--role=")
		if a.begins_with("--port="): port = int(a.trim_prefix("--port="))
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--kind="): kind = a.trim_prefix("--kind=")
	if OS.get_environment("SLEEP_COOP_PORT").is_valid_int() and role == "host": port = int(OS.get_environment("SLEEP_COOP_PORT"))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	if role == "join": await joiner()
	else: await host()
	print("DROPIN RESULT [%s] %s (%d checks)" % [role, "ok" if failed.is_empty() else "FAILED %s" % [failed], checks])
	if role == "join" and out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify({"ok": failed.is_empty(), "failed": failed, "checks": checks}))
		f.close()
	quit(0 if failed.is_empty() else 1)

func host() -> void:
	session.host_port = port
	session.host()
	session.set_kind(kind)
	var ai := 5 if kind == "pvp" else 4
	for i in ai: session.add_bot()
	check(session.team.size() == ai + 1, "the host and %d AI" % ai)
	session.start_game()
	check(await wait_for(func(): return session.active and session.mission != null, 20.0), "%s begins" % kind)
	await wait_for(func(): return false, 6.0)
	check(session.dropin_open(), "drop-in is open (an AI to replace)")
	check(bool(session._listing().get("dropin", false)), "the listing says so")
	check(not session.peer.refuse_new_connections, "the host still takes connections")
	var file := ProjectSettings.globalize_path("user://dropin_join_%d.json" % port)
	if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	var args := ["--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/dropin.gd",
		"--", "--role=join", "--port=%d" % port, "--out=" + file, "--kind=" + kind]
	var pid := OS.create_process(OS.get_executable_path(), args)
	check(pid > 0, "the joining game started")
	# In: an AI's place taken.
	check(await wait_for(func(): return humans(session).size() == 2, 120.0), "a player dropped in")
	var first: int = humans(session).filter(func(i): return i != 1)[0] if humans(session).size() == 2 else 0
	check(bots(session).size() == ai - 1 and session.team.size() == ai + 1, "in an AI's place (%d AI)" % bots(session).size())
	if kind == "pvp": check(session.side_count(0, true) == 1 and session.side_count(1, true) == 1, "on the side with fewer players")
	check(await wait_for(func(): return session.network_ready.has(first), 90.0), "the joiner's game is up and taking the night")
	# Out (its connection dropped), then back.
	check(await wait_for(func(): return not session.team.has(first), 90.0), "the joiner went")
	check(await wait_for(func(): return humans(session).size() == 2, 150.0), "the joiner rejoined")
	var second: int = humans(session).filter(func(i): return i != 1)[0] if humans(session).size() == 2 else 0
	check(second != first and session.team.size() == ai + 1, "back in another AI's place (team %d)" % session.team.size())
	check(await wait_for(func(): return session.network_ready.has(second), 90.0), "its game is up again")
	check(await wait_for(func(): return FileAccess.file_exists(file), 120.0), "the joiner finished")
	var said = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	check(said is Dictionary and bool(said.get("ok", false)), "the joiner's own checks passed %s" % str(said))
	session.end_session()

func joiner() -> void:
	session.address = "127.0.0.1"
	session.host_port = port
	session.join_game()
	check(await wait_for(func(): return session.active and session.mission != null, 120.0), "in a game already going")
	check(session.kind == kind, "it is " + kind)
	var me: int = session.local_id()
	if kind == "pvp":
		# (PvP sends its own small packets: pv_fast twenty times a second, pv_slow when something changes.)
		check(await wait_for(func(): return session.snap_t > 0.0 and session.team.has(me) and session.team.size() == 6, 30.0), "the host's packets arrive, the fighters as they are")
		check(int(session.mission.round_no) > 0, "in the round under way (%d)" % int(session.mission.round_no))
	else:
		check(await wait_for(func(): return session.last_state_tick > 0, 30.0), "the host's snapshots arrive")
		check(session.team.has(me) and session.team.has(1) and bots(session).size() == 3, "the squad as it is: the host, me, three AI")
		check(int(session.team[me].hp) > 0, "standing")
		check(await wait_for(func(): return session.mission.structures.pieces.size() > 0, 30.0), "what is built came over (%d pieces)" % session.mission.structures.pieces.size())
	await wait_for(func(): return false, 3.0)
	# 0.94: the squad drawn between the host's timed words (NetClock), and the host's reckoning of this game's ping.
	check(NetClock.ok, "the host's clock is heard")
	check(session.avatars.values().any(func(a): return a._samples.size() >= 2), "figures drawn from timed samples")
	check(await wait_for(func(): return session.team[me].has("ping"), 8.0), "the host's ping for this game arrives (%s ms)" % str(session.team[me].get("ping", "?")))
	# The connection "drops": the results offer to rejoin, and it does (the world rebuilt by a reload).
	session._lost_connection = true
	session.show_host_left = true
	check(session.can_rejoin(), "the results offer Rejoin")
	session.rejoin()
	await process_frame
	await process_frame
	check(await wait_for(func(): return current_scene != null and current_scene != game and current_scene.get("coop") != null, 30.0), "the world rebuilt")
	game = current_scene
	session = game.coop
	check(await wait_for(func(): return session.active and session.mission != null, 120.0), "back in the same game")
	check(await wait_for(func(): return session.last_state_tick > 0 or session.snap_t > 0.0, 30.0), "its snapshots again")
	check(session.team.has(session.local_id()) and session.kind == kind, "on the squad again")
	await wait_for(func(): return false, 2.0)
	session.end_session()
