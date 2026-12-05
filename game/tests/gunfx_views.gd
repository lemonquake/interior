extends SceneTree
## 0.88: gunfire, pictured and checked: rounds on their way by day and by night (their fall over distance), what they do
## to dirt, wood, stone and metal, the muzzle, the arena from both bases.
##   godot --path game --script res://tests/gunfx_views.gd -- --shots=<dir>
var game
var session
var pv
var out := ""
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("GUNFX CHECK %s %s" % [label, ok])

func shot(label: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .9)

func stand(at: Vector3, look: Vector3) -> void:
	game.player.noclip = true
	game.player.global_position = at
	game.player._look_pitch = 0.0
	var to := look - (at + Vector3.UP * 1.58)
	game.player.rotation = Vector3(0, atan2(-to.x, -to.z), 0)
	game.player._look_pitch = atan2(to.y, Vector2(to.x, to.z).length())
	session.team[1].pos = at
	for i in 24: await process_frame

func volley(from: Vector3, to: Vector3, weapon: String, n: int, gap: int) -> void:
	for i in n:
		var aim := (to - from).normalized()
		aim = (aim + Vector3(randfn(0, .012), randfn(0, .008), randfn(0, .012))).normalized()
		session._draw_shot([-9, from, aim, session.SquadHolds.index_of(weapon)])
		for k in gap: await process_frame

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
	session.set_kind("pvp")
	session.rules.size = 1
	session.rules.prep = 15
	session.host()
	session.fill_bots()
	session.start_game()
	while not (session.active and session.mission != null and session.mission.round_no == 1): await process_frame
	pv = session.mission
	pv.rules.prep = 9999
	pv.rules.time = 99999
	session.harmless = true
	pv.rphase = "live"
	session.bots.process_mode = Node.PROCESS_MODE_DISABLED
	for b in session.bots.bots.values(): b.think = 1.0e9
	var fx := InteriorGunFx.of(game)
	var gun: InteriorGun = game.story.gun
	for i in 60: await process_frame
	var f = pv.forest
	# The map.
	await stand(pv.bases[0].centre + Vector3(0, 0, 26), pv.bases[0].centre + Vector3(0, 3, 0))
	await shot("00_base_north")
	await stand(pv.bases[0].centre + Vector3(-7.2, 0, 16.5), pv.bases[0].centre + Vector3(-7.2, 1.0, 12.6))
	await shot("01_table")
	await stand(f.to_world(Vector2(16, -34)) + Vector3.UP * 5.0, f.to_world(Vector2(0, 0)) + Vector3.UP)
	await shot("02_convoy")
	await stand(f.to_world(Vector2(-104, -10)), f.to_world(Vector2(-124, 0)) + Vector3.UP * 4.0)
	await shot("03_lookout")
	await stand(f.to_world(Vector2(-10, -66)), f.to_world(Vector2(0, 0)) + Vector3.UP * 2)
	await shot("04_lane")
	await stand(f.to_world(Vector2(40, -90)) + Vector3.UP * 46.0, f.to_world(Vector2(0, 10)))
	await shot("05_over")
	# Physics: a 9 mm and a .338 at 150 m.
	var p9 := InteriorGunFx.figures("glock17")
	var p338 := InteriorGunFx.figures("bolt338")
	var drop9 := -InteriorGun.path_point(Vector3.ZERO, Vector3.FORWARD, 150.0, float(p9.velocity), float(p9.drag)).y
	var drop338 := -InteriorGun.path_point(Vector3.ZERO, Vector3.FORWARD, 150.0, float(p338.velocity), float(p338.drag)).y
	check(drop9 > drop338 * 2.0 and drop338 > .05, "the fall at 150 m: 9 mm %.2f m, .338 %.2f m" % [drop9, drop338])
	check(InteriorGunFx.reach_of(p9) < InteriorGunFx.reach_of(InteriorGunFx.figures("ar15")) and InteriorGunFx.reach_of(InteriorGunFx.figures("ar15")) < InteriorGunFx.reach_of(p338), "reach: 9 mm %.0f, 5.56 %.0f, .338 %.0f, buckshot %.0f m" % [InteriorGunFx.reach_of(p9), InteriorGunFx.reach_of(InteriorGunFx.figures("ar15")), InteriorGunFx.reach_of(p338), InteriorGunFx.reach_of(InteriorGunFx.figures("pump12"))])
	for night in [false, true]:
		pv.clock = pv.DAY + 60.0 if night else 30.0
		pv._light(1.0 if night else 0.0)
		for i in 40: await process_frame
		var tag := "night" if night else "day"
		# Across the view: a firefight over the middle.
		var me: Vector3 = f.to_world(f.trails[0][10]) + Vector3.UP * .1
		await stand(me, f.to_world(f.trails[0][20]) + Vector3.UP * 2.0)
		var a: Vector3 = f.to_world(f.trails[0][13] + Vector2(16, 0)) + Vector3.UP * 1.9
		var b: Vector3 = f.to_world(f.trails[0][19] + Vector2(-26, 0)) + Vector3.UP * 2.4
		volley(a, b, "ar15", 12, 2)
		volley(b, a + Vector3(2, 0, 1), "gtk44", 10, 3)
		for i in 7: await process_frame
		await shot("10_%s_across_a" % tag)
		for i in 5: await process_frame
		await shot("10_%s_across_b" % tag)
		for i in 40: await process_frame
		# Slow heavy rounds, far: the arc.
		volley(f.to_world(Vector2(20, -50)) + Vector3.UP * 2.0, f.to_world(Vector2(-50, 40)) + Vector3.UP * 9.0, "stormcrow_oc14", 8, 4)
		for i in 26: await process_frame
		await shot("11_%s_arc" % tag)
		for i in 50: await process_frame
		# What they do, close: dirt, wood, stone, metal.
		for spec in [["dirt", Vector3.UP], ["wood", Vector3(0, .2, 1)], ["stone", Vector3(0, .3, 1)], ["metal", Vector3(0, .2, 1)]]:
			var at: Vector3 = game.player.camera.global_position - game.player.camera.global_basis.z * 3.4 + Vector3.DOWN * .5
			if str(spec[0]) == "dirt":
				at = f.ground(at)
			var n := fx.impacts
			fx.impact(at, (game.player.camera.global_basis * Vector3(0, 0, 1)) if str(spec[0]) != "dirt" else Vector3.UP, str(spec[0]), 1.3)
			check(fx.impacts == n + 1, "an impact on %s (%s)" % [spec[0], tag])
			await process_frame
			await process_frame
			await shot("12_%s_%s_a" % [tag, spec[0]])
			for i in 9: await process_frame
			await shot("12_%s_%s_b" % [tag, spec[0]])
			for i in 60: await process_frame
		# The player's own rifle, fired.
		gun.select("rifle")
		for i in 90: await process_frame
		pv.rphase = "live"
		var flown := fx.flown
		var shots_out: int = session.shots_drawn
		for n in 6:
			gun.try_fire()
			for i in 3: await process_frame
		check(fx.flown > flown, "the player's own rounds are drawn (%d)" % (fx.flown - flown))
		await shot("13_%s_own" % tag)
		for i in 3: await process_frame
		gun.try_fire()
		await process_frame
		await process_frame
		await shot("13_%s_own_b" % tag)
		for i in 80: await process_frame
	for i in 420: await process_frame
	check(fx.flights.is_empty(), "every round has landed or run out")
	print("GUNFX %d of %d" % [checks - failed.size(), checks], "" if failed.is_empty() else "  FAIL: " + str(failed))
	quit(0 if failed.is_empty() else 1)
