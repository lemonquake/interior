extends SceneTree
## 0.93: Survive the Night through a scope, by day, at dusk and by night: the Titan B-50 (5-16x) at its powers along a
## trail, infected standing at 45, 75 and 110 m along the clearest line. Rendered (the window is kept from the real mouse and keys):
##   godot --path game --resolution 1600x900 --script res://tests/survive_scope_views.gd -- --out=<dir> [--mobile-test]
## Prints per view: SCOPE <label> far <m> fog <density> glow <i> luma <mean> spread <p95-p5> (the middle of the
## picture, inside the scope's circle) and how much of it is near white (clip).
var game
var session
var sv
var out := ""
var rows: Array = []

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

## The middle of the picture (inside the scope's circle): its mean brightness, the spread between dark and light and
## how much of it is near white.
func measure(img: Image) -> Array:
	var w := img.get_width()
	var h := img.get_height()
	var r := int(h * .3)
	var lum: Array = []
	var clip := 0
	for y in range(h / 2 - r, h / 2 + r, 6):
		for x in range(w / 2 - r, w / 2 + r, 6):
			if Vector2(x - w / 2, y - h / 2).length() > r: continue
			var c := img.get_pixel(x, y)
			var l := c.r * .299 + c.g * .587 + c.b * .114
			lum.append(l)
			if l > .93: clip += 1
	lum.sort()
	var sum := 0.0
	for l: float in lum: sum += l
	var n := maxi(lum.size(), 1)
	return [sum / n, float(lum[int(n * .95)]) - float(lum[int(n * .05)]), float(clip) / n]

func shot(label: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_jpg(out.path_join(label + ".jpg"), .9)
	var m := measure(img)
	var cam: Camera3D = game.player.camera
	var row := "SCOPE %-16s far %.0f fog %.5f glow %.2f luma %.3f spread %.3f clip %.3f scoped %.2f power %.0f" % [label, cam.far, sv._env.fog_density, sv._env.glow_intensity, m[0], m[1], m[2], game.story.gun.scoped, game.story.gun.scope_zoom]
	print(row)
	rows.append(row)

## The light held at `k` (0 day .. 1 night) whatever the phase would turn it to.
func hold_light(k: float) -> void:
	if k <= 0.0: sv.phase = "day"
	elif k >= 1.0: sv.phase = "night"
	else:
		sv.phase = "dusk"
		sv.phase_t = float(sv.TUNE.dusk_secs) * k
	sv.light_k = k
	sv._light(k)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out == "": out = ProjectSettings.globalize_path("res://../work/v93/scope")
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(30)
	root.set_disable_input(true)
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	session = game.coop
	session.set_kind("survive")
	session.host()
	session.start_game()
	while not (session.active and session.mission != null and session.mission.stations != null): await process_frame
	for i in 90: await physics_frame
	sv = session.mission
	session.harmless = true
	sv.night_len = 99999.0
	sv._batch_every = 99999.0
	sv._next_batch = 99999.0
	game.hud.visible = true
	var f = sv.forest
	# The longest clear look along a trail from the clearing's edge: the farthest trail point a ray reaches from the eye
	# at chest height (every trunk in the play area has its collider).
	var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
	var best := []
	for line: PackedVector2Array in f.trails:
		var e: Vector2 = line[1]
		var from: Vector3 = f.to_world(e) + Vector3.UP * 1.62
		for k in range(4, line.size()):
			var p: Vector2 = line[k]
			var span := p.distance_to(e)
			if span < 60.0: continue
			var to: Vector3 = f.to_world(p) + Vector3.UP * 1.2
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1 | 2))
			if hit.is_empty() and (best.is_empty() or span > float(best[2])): best = [e, p, span]
	var e2: Vector2 = best[0] if not best.is_empty() else Vector2(42, 0)
	var p2: Vector2 = best[1] if not best.is_empty() else Vector2(150, 0)
	var dir2 := (p2 - e2).normalized()
	var eye: Vector3 = f.to_world(e2) + Vector3.UP * 1.62
	print("SCOPE_LINE from %s along %s, %.0f m clear" % [str(e2), str(dir2), float(best[2]) if not best.is_empty() else 0.0])
	# The infected along it (asleep: they stand), at 60, 110 and 160 m.
	var clear: float = float(best[2]) if not best.is_empty() else 110.0
	for frac: float in [.4, .7, .97]:
		var dist := clear * frac
		var at: Vector3 = sv.ground(f.to_world(e2 + dir2 * dist) + Vector3.UP * 2.0)
		if not at.is_finite(): at = f.to_world(e2 + dir2 * dist)
		var z = sv._spawn_kind(at, int(dist) % 7)
		if z != null:
			z.asleep = true
			z.rotation.y = atan2(dir2.x, dir2.y)
	var look: Vector3 = f.to_world(e2 + dir2 * clear * .7) + Vector3.UP * 1.2
	# (The squad's list and the stations' marks off: the picture is the scope's.)
	if sv.hud != null: sv.hud.visible = false
	var gun: InteriorGun = game.story.gun
	gun.infinite_ammo = true
	gun.give_model("titan_b50", 20)
	game._gun_look(eye, look)
	session.team[1].pos = game.player.global_position
	gun.select("sniper")
	await create_timer(1.8).timeout
	for light: Array in [["day", 0.0], ["dusk", .55], ["night", 1.0]]:
		hold_light(float(light[1]))
		Input.action_release("aim")
		await create_timer(.6).timeout
		game._gun_look(eye, look)
		hold_light(float(light[1]))
		await shot("%s_hip" % light[0])
		Input.action_press("aim")
		for power: float in [5.0, 10.0, 16.0]:
			gun.scope_zoom = power
			await create_timer(1.2).timeout
			game._gun_look(eye, look)
			game.player.aim_offset = Vector2.ZERO
			hold_light(float(light[1]))
			await create_timer(.25).timeout
			await shot("%s_%dx" % [light[0], int(power)])
			if light[0] == "night" and power == 10.0:
				# (The same view without the scope's light gathering, to compare.)
				var was: Vector2 = sv.scope_gather
				sv.scope_gather = Vector2.ZERO
				await shot("night_10x_plain")
				sv.scope_gather = was
	Input.action_release("aim")
	var log := FileAccess.open(out.path_join("scope.txt"), FileAccess.WRITE)
	log.store_string("\n".join(rows) + "\n")
	log.close()
	print("SCOPE_VIEWS ", out, " views ", rows.size())
	quit(0)
