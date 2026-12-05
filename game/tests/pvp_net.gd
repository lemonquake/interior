extends SceneTree
## Survive the Night PvP (0.88): real games on this PC, a host and --peers joining (AI fill the rest).
##   host: --role=host [--peers=3]    peer: --role=peer --n=<1..3>
## Host: everyone in and on a side, the match up everywhere; a peer's hit weighed, a peer killed and back with a new
## three; a lootbox filled by the dead player's own game and emptied by a peer; a wipe scores; the score limit ends it;
## PLAY AGAIN brings everyone back into the room. Peers: what they see (the others moving, rounds in the air, the score).
var game
var session
var role := "host"
var n := 0
var peers := 3
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("PVP NET %s%d %s %s" % [role, n, label, ok])

func wait_until(cond: Callable, secs: float) -> bool:
	var until := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < until:
		if cond.call(): return true
		await process_frame
	return cond.call()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.trim_prefix("--role=")
		elif a.begins_with("--n="): n = int(a.trim_prefix("--n="))
		elif a.begins_with("--peers="): peers = int(a.trim_prefix("--peers="))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	if role == "host": await host()
	else: await peer()

func host() -> void:
	session.set_kind("pvp")
	for k in [["size", 3], ["prep", 15], ["time", 600], ["score", 5]]: session.set_rule(k[0], k[1])
	session.host()
	check(await wait_until(func(): return session.humans() == peers + 1, 90.0), "all %d joined" % (peers + 1))
	await create_timer(1.0).timeout
	session.fill_bots()
	check(session.side_count(0) == 3 and session.side_count(1) == 3, "three a side")
	await wait_until(func(): return session.waiting_count() == 0, 20.0)
	session.start_game()
	check(await wait_until(func(): return session.active and session.network_ready.size() == session.humans() and session.mission.round_no == 1, 60.0), "everyone's game is up, round one")
	var pv = session.mission
	for b in session.bots.bots.values(): b.think = 1.0e9
	pv.structures.revision = pv.structures.revision
	await create_timer(3.0).timeout
	pv.rt = 999.0
	check(await wait_until(func(): return pv.rphase == "live", 5.0), "the round opens")
	var foe := 0
	var mine: int = session.side_of(1)
	for id: int in session.team:
		if id > 1 and session.side_of(id) != mine: foe = id
	check(foe > 1, "a player on the other side")
	# A shot of the host's, seen by the peers; a peer's rounds seen here.
	var drawn: int = session.shots_drawn
	pv.sv_note.rpc("shoot")
	for i in 10:
		session._shot_out(game.player.global_position + Vector3.UP * 1.5, Vector3(0, .05, 1).normalized(), "ar15")
		await create_timer(.1).timeout
	await create_timer(1.0).timeout
	check(session.shots_drawn > drawn, "the peers' rounds are seen here (%d)" % (session.shots_drawn - drawn))
	# The peer hits the host; the host kills the peer.
	var hp := int(session.team[1].hp)
	pv.sv_note.rpc("hit")
	check(await wait_until(func(): return int(session.team[1].hp) < hp, 8.0), "a peer's hit weighed (%d)" % int(session.team[1].hp))
	pv.harm(1, foe, "head", session.team[foe].pos + Vector3.UP * 1.6, Vector3.FORWARD, 900.0, "ar15")
	check(int(session.team[foe].hp) == 0 and pv.boxes.size() == 1, "a peer killed, a lootbox")
	var box: int = pv.boxes.keys()[0]
	check(await wait_until(func(): return (pv.boxes[box][2] as Array).size() >= 4, 6.0), "filled with what they carried (%d)" % (pv.boxes[box][2] as Array).size())
	session.team[1].pos = pv.boxes[box][0]
	pv.interact(1, "boxtake/%d/-1" % box)
	check((pv.boxes[box][2] as Array).size() < 6, "taken from")
	await create_timer(1.0).timeout
	# The rest of that side: a wipe.
	for id: int in session.team.keys():
		if session.side_of(id) != mine and int(session.team[id].hp) > 0: pv.harm(1, id, "chest", session.team[id].pos + Vector3.UP, Vector3.UP, 9000.0, "ar15")
	check(await wait_until(func(): return pv.rphase == "over" and pv.score[mine] == 1, 4.0), "the wipe scores (%s)" % str(pv.score))
	check(await wait_until(func(): return pv.round_no == 2, 12.0), "round two")
	await create_timer(2.5).timeout
	check(int(session.team[foe].hp) == 200 and (session.team[foe].pos as Vector3).distance_to(pv.bases[session.side_of(foe)].centre) < 40.0, "the dead peer is back at its base")
	pv.sv_note.rpc("back")
	await create_timer(2.0).timeout
	pv.rt = 999.0
	await wait_until(func(): return pv.rphase == "live", 5.0)
	pv.score[mine] = 4
	for id: int in session.team.keys():
		if session.side_of(id) != mine: pv.harm(1, id, "chest", session.team[id].pos + Vector3.UP, Vector3.UP, 9000.0, "ar15")
	check(await wait_until(func(): return pv.stage >= pv.OVER, 14.0), "the match is over (%s)" % str(pv.score))
	await create_timer(2.5).timeout
	# Again.
	var humans: int = session.humans()
	session.rematch()
	await create_timer(1.0).timeout
	check(await wait_until(func():
		game = current_scene
		return game != null and game.get("coop") != null and game.coop.peer != null and game.coop.ui != null and game.coop.ui.visible and not game.coop.active, 60.0), "back in the room")
	session = game.coop
	await create_timer(12.0).timeout
	check(session.kind == "pvp" and session.humans() == humans and session.multiplayer.get_peers().size() == humans - 1, "everyone came back (%d, %d connected)" % [session.humans(), session.multiplayer.get_peers().size()])
	print("PVP_NET host %d of %d" % [checks - failed.size(), checks], "" if failed.is_empty() else "  FAIL " + str(failed))
	quit(0 if failed.is_empty() else 1)

func peer() -> void:
	await create_timer(2.0 + n).timeout
	session.address = "127.0.0.1"
	for t in 20:
		session.join_game()
		if await wait_until(func(): return session.team.size() > 0, 6.0): break
		session.end_session()
	check(session.team.size() > 0 and session.kind == "pvp" and int(session.rules.size) == 3, "in the room (%s)" % session.kind)
	session.toggle_ready()
	check(await wait_until(func(): return session.active and session.mission != null, 90.0), "the game is up")
	var pv = session.mission
	pv.note_hook = _note
	check(await wait_until(func(): return pv.round_no == 1 and game.story.gun.rifle_owned and game.story.gun.sniper_owned, 40.0), "at the base with the three")
	var me: int = session.local_id()
	check((game.player.global_position as Vector3).distance_to(pv.bases[session.side_of(me)].centre) < 40.0, "at its own base")
	check(await wait_until(func(): return session.avatars.size() == session.team.size() - 1, 20.0), "sees everyone (%d)" % session.avatars.size())
	check(await wait_until(func(): return pv.drops.size() >= 40, 5.0), "the tables and the loot (%d)" % pv.drops.size())
	await wait_until(func(): return pv.stage >= pv.OVER, 90.0)
	check(pv.score[0] + pv.score[1] >= 5, "the score (%s)" % str(pv.score))
	check(int(session.team[me].get("points", -1)) >= 0 and session.team[me].has("deaths"), "the records")
	await wait_until(func(): return current_scene != game and current_scene != null and current_scene.get("coop") != null and current_scene.coop.peer != null, 60.0)
	var again = current_scene
	check(again != game and again.get("coop") != null and await wait_until(func(): return again.coop.ui != null and again.coop.ui.visible and again.coop.team.size() > 0, 30.0), "back in the room")
	print("PVP_NET peer%d %d of %d" % [n, checks - failed.size(), checks], "" if failed.is_empty() else "  FAIL " + str(failed))
	await create_timer(25.0).timeout
	quit(0 if failed.is_empty() else 1)

func _note(what: String) -> void:
	var pv = session.mission
	var me: int = session.local_id()
	match what:
		"shoot":
			var drawn: int = session.shots_drawn
			for i in 8:
				session._shot_out(game.player.global_position + Vector3.UP * 1.5, Vector3(.1, .05, 1).normalized(), "gtk44")
				await create_timer(.1).timeout
			await create_timer(1.0).timeout
			check(session.shots_drawn > drawn, "others' rounds are seen (%d)" % (session.shots_drawn - drawn))
		"hit":
			if session.side_of(me) != session.side_of(1):
				pv.pv_hit.rpc_id(1, 1, "chest", (session.team[1].pos as Vector3) + Vector3.UP * 1.1, Vector3.FORWARD, 40.0, "ar15", 80.0)
		"back":
			check(int(session.team[me].hp) == 200 and game.player.camera.current, "alive again, looking out of its own eyes")
