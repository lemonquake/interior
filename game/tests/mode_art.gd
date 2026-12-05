extends SceneTree
## 0.88: the pictures on the mode cards (assets/ui/modes/<kind>.jpg), taken in the game itself.
##   godot --path game --resolution 1100x1400 --script res://tests/mode_art.gd -- --kind=survive|pvp --out=<file.jpg>
var game
var session
var m
var out := ""
var kind := "survive"

func _initialize() -> void: run.call_deferred()

func camera(at: Vector3, look: Vector3, fov: float) -> Camera3D:
	var c := Camera3D.new()
	c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	c.fov = fov
	c.far = 320.0
	game.add_child(c)
	c.look_at_from_position(at, look, Vector3.UP)
	c.make_current()
	return c

func save() -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out, .92)
	print("MODE_ART ", out)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kind="): kind = a.trim_prefix("--kind=")
		elif a.begins_with("--out="): out = a.trim_prefix("--out=")
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.set_kind(kind)
	session.rules.size = 4
	session.host()
	if kind == "pvp": session.fill_bots()
	session.start_game()
	while not (session.active and session.mission != null and session.mission.stations != null): await process_frame
	for i in 60: await physics_frame
	m = session.mission
	session.harmless = true
	game.player.noclip = true
	game.hud.visible = false
	if game.get("bodycam") != null and game.bodycam is CanvasLayer: game.bodycam.visible = false
	var fx := InteriorGunFx.of(game)
	if kind == "survive":
		m.night = 7
		m.phase = "night"
		m.night_len = 9999.0
		m._batch_every = 9999.0
		m._next_batch = 9999.0
		m.extras.omen = "blood"
		m._light(1.0)
		m.light_k = 1.0
		var xf: Transform3D = m.cabin.global_transform
		game.player.global_position = xf * Vector3(0, 40, 0)
		var eye: Vector3 = xf * Vector3(-3.4, 1.0, -20.5)
		var look: Vector3 = xf * Vector3(-.9, 4.3, 0)
		camera(eye, look, 60.0)
		session.team[1].pos = xf * Vector3(-1.6, .7, -3.0)
		for n in 15:
			var side := -1.0 if n % 2 == 0 else 1.0
			var at: Vector3 = m.ground(xf * Vector3(-2.2 + side * (.7 + (n % 5) * 1.05), 1.5, -17.6 + n * .62))
			if at.is_finite(): m._spawn_kind(at, n * 3 % 30 if n % 5 != 3 else [5004, 6003][n % 2])
		for i in 130:
			await process_frame
			session.team[1].pos = xf * Vector3(-1.6, .7, -3.0)
		game.player.global_position = xf * Vector3(0, 40, 0)
		for n in 7: fx.fly(xf * Vector3(-1.6 + n * .15, 1.7, -8.0), (xf.basis * Vector3(randf_range(-.28, .3), randf_range(-.02, .05), -1)).normalized(), 420.0, 600.0, 300.0, .12)
		for i in 3: await process_frame
		fx.muzzle(xf * Vector3(-1.4, 1.6, -8.4), xf.basis * Vector3(0, 0, -1), "heavy", false)
		await process_frame
	else:
		m.rphase = "live"
		m.rules.time = 99999
		session.bots.process_mode = Node.PROCESS_MODE_DISABLED
		for b in session.bots.bots.values(): b.think = 1.0e9
		m.clock = m.DAY - 8.0
		m._light(.47)
		m.light_k = .47
		var f = m.forest
		var c: Vector3 = f.to_world(Vector2(0, 0))
		var eye2: Vector3 = f.to_world(Vector2(-4.2, -31.5)) + Vector3.UP * 1.25
		camera(eye2, f.to_world(Vector2(-.5, 0)) + Vector3.UP * 4.6, 56.0)
		game.player.global_position = c + Vector3(0, 60, 0)
		session.team[1].pos = c + Vector3(0, 60, 0)
		var spots := [Vector2(-5.6, -28.6), Vector2(-2.9, -27.4), Vector2(-7.4, -25.4), Vector2(3.2, -17.0), Vector2(8.0, -14.0), Vector2(-1.5, -13.5), Vector2(11.0, -19.0)]
		var n := 0
		for id: int in session.bots.bots:
			var b = session.bots.bots[id]
			var near: bool = session.side_of(id) == 0
			var q: Vector2 = spots[n % 3] if near else spots[3 + n % 4]
			n += 1
			var at: Vector3 = f.to_world(q)
			b.body.global_position = at + Vector3.UP * .05
			var to := (c if near else eye2) - at
			b.yaw = atan2(-to.x, -to.z) + (.25 if near else -.1)
			session.team[id].pos = at
			session.team[id].yaw = b.yaw
			session.team[id].clip = "idle"
			session.team[id].light = false
		for i in 70:
			await process_frame
			m.clock = m.DAY - 7.4
			for a in session.avatars.values():
				if a.caption != null: a.caption.visible = false
			for id: int in session.bots.bots: session.team[id].act = PackedFloat32Array([session.SquadPose.F_DRAWN | session.SquadPose.F_AIM | session.SquadPose.F_ADS, 0, 0, 0, 0, 0, 1, 0, 0, -1, 0, 0, session.SquadHolds.index_of(["ar15", "gtk44", "lancer_l58", "clarion_f1"][absi(id) % 4]), -1, 0, 0])
		for k in 12:
			var from: Vector3 = f.to_world(spots[k % 3] as Vector2) + Vector3(.2, 1.45, .7) if k % 2 == 0 else f.to_world(spots[3 + k % 4] as Vector2) + Vector3.UP * 1.45
			var to2: Vector3 = (f.to_world(Vector2(randf_range(-4, 14), 4)) if k % 2 == 0 else f.to_world(Vector2(randf_range(-14, 2), -34))) + Vector3.UP * randf_range(1.0, 2.6)
			fx.fly(from, (to2 - from).normalized(), 260.0, 600.0, 300.0, 1.5)
			if k % 4 == 0: await process_frame
		for id: int in session.avatars:
			if session.side_of(id) == 1 or absi(id) % 2 == 0: session.avatars[id].fire_flash(true)
		await process_frame
		await process_frame
	await save()
	quit()
