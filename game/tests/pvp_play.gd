extends SceneTree
## Survive the Night PvP (0.88): a match played by the host and squad AI on both sides.
##   godot --path game --script res://tests/pvp_play.gd -- [--size=5] [--rounds=2] [--shots=<dir>] [--night] [--watch] [--time=120]
## Checks (PVP CHECK lines): everyone on a side, at their own base, the random three each, ten rifles a base, loot laid,
## nobody leaves or is hurt in the preparation, the AI build, the round opens and is fought (rounds flown, seen, hits,
## kills), a wipe or the time ends it and scores it, the dead are given a new three and the living keep theirs, boxes left
## where they fell and emptied by E, the score limit ends the match; day and night turn on the clock.
var game
var session
var pv
var out := ""
var failed: Array = []
var checks := 0
var size := 5
var rounds := 2
var secs := 120

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("PVP CHECK %s %s" % [label, ok])

func shot(label: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless": return
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .88)

func wait_until(cond: Callable, limit: float) -> bool:
	var until := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < until:
		if cond.call(): return true
		await process_frame
	return cond.call()

var frames: PackedFloat32Array = []
var _last := 0
func _process(_d: float) -> bool:
	var now := Time.get_ticks_usec()
	if pv != null and pv.rphase == "live" and _last > 0: frames.append((now - _last) / 1000.0)
	if pv != null and pv.rphase == "live" and not frames.is_empty() and frames[-1] > 45.0: print("PVP_LONG %.0f ms  t%.1f  corpses %d flights %d alive %d v %d round %d" % [frames[-1], pv.rt, pv.corpses.size(), InteriorGunFx.of(game).flights.size(), pv.alive(0), pv.alive(1), pv.round_no])
	_last = now
	return false

func run() -> void:
	var night := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="): size = int(a.trim_prefix("--size="))
		elif a.begins_with("--rounds="): rounds = int(a.trim_prefix("--rounds="))
		elif a.begins_with("--shots="): out = a.trim_prefix("--shots=")
		elif a.begins_with("--time="): secs = int(a.trim_prefix("--time="))
		elif a == "--night": night = true
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	# (As the boot does on a PC, scripts/phone_warm.gd on a phone: every weapon's model read once.)
	for w: String in InteriorArsenal.WEAPONS: InteriorArsenal.scene(w)
	session = game.coop
	session.set_kind("pvp")
	session.rules.size = size
	session.rules.prep = 15
	session.rules.time = secs
	session.rules.score = 5
	session.host()
	session.fill_bots()
	check(session.team.size() == size * 2 and session.side_count(0) == size and session.side_count(1) == size, "two sides of %d (%d)" % [size, session.team.size()])
	session.start_game()
	check(await wait_until(func(): return session.active and session.mission != null and session.mission.round_no == 1, 40.0), "the match is up")
	pv = session.mission
	if night: pv.clock = pv.DAY + 5.0
	await create_timer(1.0).timeout
	var mine: int = session.side_of(1)
	var ok := true
	for id: int in session.team:
		if (session.team[id].pos as Vector3).distance_to(pv.bases[session.side_of(id)].centre) > 40.0: ok = false
	check(ok, "everyone at their own base")
	var gun: InteriorGun = game.story.gun
	check(gun.rifle_owned and gun.sniper_owned and gun.owned, "a rifle, a sniper rifle and a handgun (%s, %s, %s)" % [gun.models.rifle, gun.models.sniper, gun.models.pistol])
	var tables := 0
	var loot := 0
	for k in pv.drops:
		if (pv.drops[k] as Array).size() > 3: tables += 1
		else: loot += 1
	check(tables == 20, "ten rifles at each base (%d)" % tables)
	check(loot >= 20, "loot in the forest (%d)" % loot)
	await shot("1_prep")
	# Held at the base, unhurt, until it opens.
	var p: InteriorPlayer = game.player
	var c: Vector3 = pv.bases[mine].centre
	p.global_position = c + Vector3(0, 1.0, 60.0 if mine == 0 else -60.0)
	await create_timer(.3).timeout
	check(Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length() < 41.0, "held at the base in the preparation")
	var foe := 0
	for id: int in session.team:
		if session.side_of(id) != mine: foe = id
	pv.harm(1, foe, "head", session.team[foe].pos + Vector3.UP * 1.6, Vector3.FORWARD, 500.0, "ar15")
	check(int(session.team[foe].hp) == 200, "nobody is hurt in the preparation")
	await wait_until(func(): return pv.rphase == "live", 25.0)
	check(pv.rphase == "live", "the round opens")
	check(pv.structures.count() >= size * 2, "the AI built (%d pieces)" % pv.structures.count())
	await shot("2_base_built")
	# The host looks on from a height over the middle (out of it: the AI fight it out).
	session.harmless = false
	var spot: Vector3 = pv.forest.to_world(Vector2(0, -8 if mine == 0 else 8)) + Vector3.UP * 14.0
	var was_models: Dictionary = gun.models.duplicate()
	for r in rounds:
		var rn: int = pv.round_no
		var shots0: int = session.bots.rounds_flown
		var t0 := Time.get_ticks_msec()
		var n := 0
		while pv.rphase == "live" and pv.round_no == rn and Time.get_ticks_msec() - t0 < (secs + 20) * 1000:
			await create_timer(4.0).timeout
			n += 1
			if int(session.team[1].hp) > 0 and n > 2:
				# (Stands somewhere it is not found.)
				p.noclip = true
				p.global_position = spot
				session.team[1].pos = spot
				p.look_at(spot + Vector3(0, -4, 22.0 * (1 if n % 2 == 0 else -1)), Vector3.UP)
			var roles := {}
			for id: int in session.bots.bots:
				if int(session.team[id].hp) > 0:
					var g: String = session.bots.bots[id].goal_kind
					roles[g] = int(roles.get(g, 0)) + 1
			print("PVP r%d t%d  %d v %d  flown %d shots %d  goals %s  far %.0f" % [rn, int(pv.rt), pv.alive(0), pv.alive(1), session.bots.rounds_flown, session.bots.fired_shots, str(roles), _front()])
			if n in [4, 7, 10]: await shot("r%d_%02d" % [rn, n])
		check(pv.rphase == "over" or pv.round_no > rn, "round %d ended (%s, %s, %d - %d)" % [rn, pv.last_why, str(pv.last_win), pv.score[0], pv.score[1]])
		check(session.bots.rounds_flown > shots0 + 10, "round %d was fought (%d rounds)" % [rn, session.bots.rounds_flown - shots0])
		await shot("r%d_over" % rn)
		var dead: Array = []
		var alive_kits := {}
		for id: int in session.team:
			if int(session.team[id].hp) <= 0: dead.append(id)
			else: alive_kits[id] = pv.kits_out[id]
		var boxed: int = pv.boxes.size()
		check(boxed >= dead.size() and (dead.is_empty() or boxed > 0), "a lootbox for each of the dead (%d for %d)" % [boxed, dead.size()])
		await wait_until(func(): return pv.round_no > rn or pv.stage >= pv.OVER, 12.0)
		if pv.stage >= pv.OVER: break
		await create_timer(.5).timeout
		var fresh := 0
		for id in dead: if int(session.team[id].hp) == 200: fresh += 1
		check(fresh == dead.size(), "the dead are back (%d of %d)" % [fresh, dead.size()])
		var kept := true
		for id in alive_kits: if pv.kits_out[id] != alive_kits[id]: kept = false
		check(kept, "the living keep their weapons")
		p.noclip = false
		await wait_until(func(): return pv.rphase == "live", 25.0)
	if frames.size() > 200:
		var f := frames.duplicate()
		f.sort()
		print("PVP_PERF median %.0f fps  1%% low %.0f  p99 %.1f ms  worst %.1f ms  >25 ms %d of %d" % [1000.0 / f[f.size() / 2], 1000.0 / f[int(f.size() * .99)], f[int(f.size() * .99)], f[-1], Array(f).filter(func(x): return x > 25.0).size(), f.size()])
	var total := 0
	var heads := 0
	for id: int in session.team:
		total += int(session.team[id].kills)
		heads += int(session.team[id].get("heads", 0))
	check(total > 0, "kills scored (%d, %d to the head)" % [total, heads])
	# A box: opened and emptied.
	if pv.rphase == "live" and pv.stage < pv.OVER:
		var b: int = pv._next_box
		pv._next_box += 1
		pv.boxes[b] = [session.team[1].pos, 0.0, [["grenade", 2], ["attach:red_dot", 1], ["weapon:gtk44", 1, [20, true, 60]]], "Test", 1 - mine]
		check(pv.candidate(1) == "box%d" % b or str(pv.candidate(1)).begins_with("drop"), "a lootbox in reach is offered (%s)" % pv.candidate(1))
		pv.interact(1, "boxtake/%d/-1" % b)
		check((pv.boxes[b][2] as Array).size() == 1, "take all leaves the weapon")
		pv.interact(1, "boxtake/%d/0" % b)
		check((pv.boxes[b][2] as Array).is_empty() and str(gun.models.rifle) == "gtk44", "the weapon taken by itself")
	# The sky turns.
	pv.clock = pv.DAY + 60.0
	check(pv.night_at(pv.clock) > .99 and pv.night_at(60.0) < .01 and pv.DAY == 180.0 and pv.NIGHT == 180.0, "three minutes' day, three minutes' night")
	# The score limit ends it.
	if pv.stage < pv.OVER:
		pv.score[mine] = 4
		for id: int in session.team.keys():
			if session.side_of(id) != mine: pv.harm(1, id, "chest", session.team[id].pos + Vector3.UP, Vector3.UP, 9000.0, "ar15")
		check(await wait_until(func(): return pv.stage >= pv.OVER, 20.0), "the score limit ends the match (%d - %d)" % [pv.score[0], pv.score[1]])
		await create_timer(1.5).timeout
		await shot("9_final")
	print("PVP_PLAY %d of %d" % [checks - failed.size(), checks], "" if failed.is_empty() else "  FAIL: " + str(failed))
	quit(0 if failed.is_empty() else 1)

func _front() -> float:
	var near := INF
	for a in session.team:
		for b in session.team:
			if session.side_of(a) == 0 and session.side_of(b) == 1 and int(session.team[a].hp) > 0 and int(session.team[b].hp) > 0:
				near = minf(near, (session.team[a].pos as Vector3).distance_to(session.team[b].pos))
	return near
