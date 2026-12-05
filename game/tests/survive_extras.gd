extends SceneTree
## Survive the Night (0.88): what extras.gd adds, checked and (with --shots=<dir>, rendered) pictured.
##   godot --path game --script res://tests/survive_extras.gd -- [--shots=<dir>]
var game
var session
var sv
var ex
var out := ""
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("EXTRAS CHECK %s %s" % [label, ok])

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

func spawn_at(kind: int, off: Vector3):
	var at: Vector3 = sv.ground((game.player.global_position as Vector3) + off + Vector3.UP * 1.5)
	if not at.is_finite(): at = game.player.global_position + off
	return sv._spawn_kind(at, kind)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): out = a.trim_prefix("--shots=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.set_kind("survive")
	session.host()
	session.add_bot()
	session.start_game()
	check(await wait_until(func(): return session.active and session.mission != null and session.mission.get("extras") != null, 30.0), "the mode is up")
	sv = session.mission
	ex = sv.extras
	await create_timer(1.0).timeout
	var p: Dictionary = session.team[1]
	# Out on the clearing.
	var spot: Vector3 = sv.ground(sv.forest.to_world(Vector2(26, 18)) + Vector3.UP * 2.0)
	game.player.global_position = spot
	p.pos = spot
	for i in 10: await physics_frame
	check(p.has("perks") and p.has("salvage"), "a survivor's records")
	# Score, streak, salvage, the meter.
	session.harmless = true
	var kinds: Array = []
	for n in 5:
		var z = spawn_at(n, Vector3(4 + n, 0, 4))
		kinds.append(z)
	await create_timer(.3).timeout
	var sal := int(p.salvage)
	for z in kinds:
		if z != null and sv.enemies.has(z.key): sv.damage(1, z.key, "head", z.position + Vector3.UP * 1.5, Vector3.FORWARD, 900.0, 60.0)
	check(int(p.streak) >= 4 and int(p.salvage) > sal and int(p.heads) >= 4 and float(p.meter) > 10.0, "streak %d, salvage %d, heads %d, meter %.0f" % [int(p.streak), int(p.salvage), int(p.heads), float(p.meter)])
	await shot("1_streak")
	# Cards.
	p.offer = ex.deal(1)
	check((p.offer as Array).size() == 3, "three cards dealt (%s)" % str(p.offer))
	p.salvage = 400
	var before := str(p.offer)
	ex.ask("reroll")
	check(int(p.salvage) == 375, "dealt again for salvage (%s)" % str(str(p.offer) != before))
	p.offer = ["chain", "dmg", "head"]
	sv.hud.ex.show_page()
	await create_timer(.8).timeout
	check(sv.hud.blocking(), "the cards hold the player")
	await shot("2_cards")
	sv.hud.ex._take(0)
	check(ex.perk(1, "chain") == 1 and (p.offer as Array).is_empty() and not sv.hud.blocking(), "a card taken")
	# What cards do.
	var gun: InteriorGun = game.story.gun
	var mag0 := int(gun.profile_of("glock17").mag)
	p.perks.mag = 2
	p.perks.reload = 2
	p.perks.dmg = 2
	p.perks.guard = 2
	p.perks.move = 2
	await process_frame
	await process_frame
	check(int(gun.profile_of("glock17").mag) > mag0, "a deeper magazine (%d to %d)" % [mag0, int(gun.profile_of("glock17").mag)])
	check(absf(ex.dealt(1, "chest", 100.0) - 120.0) < .5 and ex.guard(1, 100) == 85 and ex.pace_mul() > 1.11, "damage, guard and pace")
	# The forge.
	p.salvage = 1000
	var w: String = ex.held(1)
	ex.ask("forge", w)
	ex.ask("elem", w + "/fire")
	check(int(p.forge.get(w, 0)) == 1 and str(p.elem.get(w, "")) == "fire" and int(p.salvage) == 1000 - 60 - 150, "the forge (%s Mk 2, fire)" % w)
	var zb = spawn_at(2, Vector3(6, 0, -5))
	await create_timer(.2).timeout
	if zb != null:
		zb.hp = 400.0
		sv.damage(1, zb.key, "chest", zb.position + Vector3.UP, Vector3.FORWARD, 20.0, 20.0)
		var h: float = zb.hp
		await create_timer(1.4).timeout
		check(zb.hp < h - 8.0, "it burns (%.0f to %.0f)" % [h, zb.hp])
		sv.damage(1, zb.key, "head", zb.position + Vector3.UP * 1.5, Vector3.FORWARD, 9000.0, 60.0)
	game.player.global_position = sv.stations.maker_at() + sv.stations.maker.global_basis.z * 1.4
	p.pos = game.player.global_position
	sv.hud.open_maker()
	await create_timer(.4).timeout
	await shot("3_forge")
	sv.hud.close_maker()
	game.player.global_position = spot
	p.pos = spot
	# Call-ins.
	var crowd: Array = []
	for n in 4: crowd.append(spawn_at(n, Vector3(-14 + n, 0, -12)))
	# (Held where they stand: running at the player they were out from under most of the shells before these land.)
	for z in crowd:
		if z != null: z.speed = 0.0
	await create_timer(.3).timeout
	p.meter = 100.0
	game.player.look_at(spot + Vector3(-12, 0, -12), Vector3.UP)
	ex.ask("call", ["barrage", spot + Vector3(-12, 0, -12)])
	check(float(p.meter) == 0.0 and ex._shells.size() == 8, "a barrage on its way (%d shells)" % ex._shells.size())
	await create_timer(3.3).timeout
	await shot("4_barrage")
	# (1.00: until the shells are down, by the clock they fall by. They land on the wall clock (extras `now()`), and
	# under `--fixed-fps` a faster frame rate runs the game's own time ahead of it: with the renderer on its own
	# thread the 3 s wait here was 1.6 s on the clock, before the first shell.)
	await wait_until(func(): return ex._shells.is_empty(), 8.0)
	await create_timer(.3).timeout
	var left := 0
	for z in crowd:
		if is_instance_valid(z) and not z.dead: left += 1
	check(left < 4, "it fell on them (%d of 4 left)" % left)
	p.meter = 100.0
	ex.ask("call", ["overdrive", spot])
	check(ex.overdrive > 11.0 and ex.dealt(1, "chest", 100.0) > 150.0, "overdrive")
	p.meter = 100.0
	p.hp = 50
	ex.ask("call", ["surgeon", spot])
	check(int(p.hp) == 130, "the field surgeon (%d)" % int(p.hp))
	ex.overdrive = 0.0
	# The new infected.
	sv.survive_debug(1, "clear")
	await create_timer(.4).timeout
	game.player.rotation = Vector3.ZERO
	p.yaw = 0.0
	sv.survive_debug(1, "spitter")
	sv.survive_debug(1, "screamer")
	sv.survive_debug(1, "bloater")
	await create_timer(.6).timeout
	var seen := {}
	for z in sv.enemies.values():
		if z.has_meta("sv_x"): seen[int(z.get_meta("sv_x"))] = z
	check(seen.size() == 3, "the Spitter, the Screamer and the Bloater (%d)" % seen.size())
	await shot("5_new_infected")
	var spat := false
	for n in 60:
		await create_timer(.1).timeout
		if ex._globs.size() > 0 and not spat:
			spat = true
			await shot("6_spit")
		if ex._acid.size() > 0: spat = true
	check(spat, "it spits")
	if seen.has(6) and is_instance_valid(seen[6]) and not seen[6].dead:
		sv.damage(1, int(seen[6].key), "chest", seen[6].position + Vector3.UP, Vector3.FORWARD, 9000.0, 60.0)
		await create_timer(.08).timeout
		await shot("7_bloater_burst")
		check(seen[6].dead and seen[6].has_meta("x_burst"), "the Bloater bursts")
	sv.survive_debug(1, "clear")
	await create_timer(.5).timeout
	# A task.
	sv.survive_debug(1, "task mast")
	check(str(ex.task.get("kind", "")) == "mast", "a task by day (%s)" % str(ex.task.get("kind", "")))
	game.player.global_position = (ex.task.spots[0] as Vector3) + Vector3(5, .6, 3)
	p.pos = game.player.global_position
	game.player.look_at((ex.task.spots[0] as Vector3) + Vector3.UP * 1.6, Vector3.UP)
	await create_timer(2.5).timeout
	check(float(ex.task.t) > 1.0, "the mast is held (%.1f s)" % float(ex.task.t))
	await shot("8_mast")
	ex.task.t = 39.8
	await create_timer(1.0).timeout
	check(bool(ex.task.over) and float(p.meter) >= 99.0, "the task pays")
	sv.survive_debug(1, "clear")
	sv.survive_debug(1, "task cache")
	for at: Vector3 in (ex.task.spots as Array).duplicate():
		game.player.global_position = at + Vector3(.6, .6, 0)
		p.pos = game.player.global_position
		var c: int = ex.cache_near(p.pos)
		if c >= 0: sv.interact(1, "cache%d" % c)
	check(int(ex.task.done) == 3 and bool(ex.task.over), "the three caches opened (%d)" % int(ex.task.done))
	sv.survive_debug(1, "clear")
	game.player.rotation = Vector3.ZERO
	game.player.global_position = spot
	p.pos = spot
	# A night with an omen, voted.
	ex.omen_offer = ["storm", "blood"]
	ex.ask("omen", 0)
	await create_timer(.3).timeout
	await shot("9_omens")
	sv.night = 4
	sv.vote(true)
	await wait_until(func(): return sv.phase in ["dusk", "night"], 8.0)
	check(ex.omen == "storm", "the omen voted (%s)" % ex.omen)
	sv.phase_t = float(sv.TUNE.dusk_secs)
	await wait_until(func(): return sv.phase == "night", 5.0)
	await create_timer(9.0).timeout
	ex._bolt_t = 0.0
	await shot("10_storm")
	check(sv.enemies.size() > 0, "the night comes (%d on their feet)" % sv.enemies.size())
	ex.omen = "blood"
	await create_timer(1.0).timeout
	await shot("11_blood")
	ex.omen = "storm"
	var xp0 := int(ex.Career.stat("xp_all"))
	sv.survive_debug(1, "dawn")
	await create_timer(.6).timeout
	check((p.offer as Array).size() == 3 and ex.omen_offer.size() == 2, "dawn deals three cards and two omens")
	check(int(ex.Career.stat("xp_all")) > xp0, "the career grows (rank %d)" % ex.Career.rank())
	check(not (session.team[-1].perks as Dictionary).is_empty(), "the squad AI takes a card")
	# The board, the end.
	sv.hud._tab = true
	sv.hud._tab_down = sv.hud._t - 1.0
	sv.hud.ex.shut()
	await create_timer(.5).timeout
	await shot("12_board")
	check(sv.hud._board != null and sv.hud._board.visible, "TAB held shows the board")
	sv.hud._tab = false
	# A weapon put down is seen and taken back.
	session.harmless = false
	sv.drops.clear()
	session._put_down(1, "gtk44", [12, true, 40])
	await create_timer(.4).timeout
	check(sv.drops.size() == 1 and sv.drop_nodes.size() == 1 and sv.candidate(1).begins_with("drop"), "a weapon put down is on the ground (%s)" % sv.candidate(1))
	if sv.candidate(1).begins_with("drop"): sv.interact(1, sv.candidate(1))
	check(sv.drops.is_empty() and str(gun.models.rifle) == "gtk44", "and taken up again")
	for id: int in session.team:
		session.team[id].perks = {}
		session.team[id].hp = 0
	check(await wait_until(func(): return sv.stage >= sv.OVER, 5.0), "the squad overrun ends it")
	await create_timer(1.2).timeout
	await shot("13_final")
	print("SURVIVE_EXTRAS %d of %d" % [checks - failed.size(), checks], "" if failed.is_empty() else "  FAIL: " + str(failed))
	quit(0 if failed.is_empty() else 1)
