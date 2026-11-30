extends SceneTree
## 0.71: a rewind (a debug jump back: the world built again) with a second player connected, two processes:
##   godot --headless --path game --script res://tests/coop_rewind_net.gd -- --host
##   godot --headless --path game --script res://tests/coop_rewind_net.gd -- --peer
## The host runs to Store Road, jumps back to Dodong (both games reload their scenes on the same connection), then on
## to the mart front; the client must follow each step (its run's stage from the host's snapshots) and stay in the squad.
var game
var session
var failed := []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("NET CHECK ", label, " ", ok)

func frames(count: int) -> void:
	for i in count: await physics_frame

func wait_for(cond: Callable, ms: int) -> bool:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		if cond.call(): return true
		await process_frame
	return false

func rebuilt(old) -> bool:
	var ok := await wait_for(func(): return current_scene != null and current_scene != old and is_instance_valid(current_scene) and current_scene.get("coop") != null and current_scene.coop.active, 120000)
	if ok:
		game = current_scene
		session = game.coop
	return ok

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	if "--peer" in OS.get_cmdline_user_args():
		await create_timer(4.0).timeout
		session.address = "127.0.0.1"
		session.join_game()
		check(await wait_for(func(): return session.active, 90000), "client: in the mission")
		check(await wait_for(func(): return session.mission.stage == 4, 90000), "client: the host's jump to Store Road arrived")
		var old = game
		check(await rebuilt(old), "client: the scene built again and back in the run on the same connection")
		check(await wait_for(func(): return session.mission.stage == 4 and session.team.size() == 3, 120000), "client: on to the mart front with the host (stage %d, squad %d)" % [session.mission.stage, session.team.size()])
		await create_timer(25.0).timeout
		finish("CLIENT")
		return
	session.host()
	session.add_bot()
	check(await wait_for(func(): return session.team.size() == 3, 90000), "host: the client joined")
	session.start_game()
	check(await wait_for(func(): return session.network_ready.size() == 2, 30000), "host: both ready")
	await frames(30)
	var m = session.mission
	m.debug_command(1, "jump storeroad")
	await frames(120)
	var reply: String = m.debug_command(1, "jump dodong")
	check(reply.contains("rebuilding"), "host: jump dodong is a rebuild (%s)" % reply)
	var old = game
	check(await rebuilt(old), "host: the scene built again, the run started again")
	m = session.mission
	var client := 0
	for id: int in session.team:
		if id > 1: client = id
	check(client != 0, "host: the client is still in the squad (%s)" % str(session.team.keys()))
	check(await wait_for(func(): return session.network_ready.size() == 2, 30000), "host: the client ready again")
	await frames(60)
	check(m.stage == 0, "host: at Dodong (stage %d)" % m.stage)
	var before: Vector3 = session.team[client].pos if client != 0 else Vector3.ZERO
	m.debug_command(1, "jump mart")
	await frames(240)
	check(m.stage == 4, "host: at the mart front (stage %d)" % m.stage)
	check(client != 0 and (session.team[client].pos as Vector3).distance_to(before) > 5.0, "host: the client's own moves arrive after the rebuild")
	await create_timer(8.0).timeout
	finish("HOST")

func finish(who: String) -> void:
	print("INTERIOR_COOP_REWIND_NET %s %s (%d checks) %s" % [who, "ok" if failed.is_empty() else "FAIL", checks, str(failed)])
	quit(0 if failed.is_empty() else 1)
