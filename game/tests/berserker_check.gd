extends SceneTree
## 0.74: the Berserker (scripts/coop/berserker.gd) on a host, in the Rip Room's ballroom and atrium:
##   godot [--headless] --fixed-fps 60 --path game --script res://tests/berserker_check.gd -- [--shots=<dir>]
## Its clips in the shared library; one made: its kind, the usual health, its speed; on all fours; onto a wall and flat
## against it; off the wall onto someone below (a blow); away from a round (a dodge) and from someone's sights; up
## onto a gallery after someone (a jump high); put down by the usual damage; the ballroom's one waiting on the pine
## wall until someone comes; the atrium's (always one by its second storey); the town's spawns never one of the Rip
## Room's. Rendered (no --headless) with --shots: pictures of it running, on the wall, in the air.
## Prints INTERIOR_BERSERKER ok|FAIL.
var game
var session
var m
var rr
var bz
var failed := []
var checks := 0
var shots := ""
var cam: Camera3D

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("BZ CHECK ", label, " ", ok)

func frames(count: int) -> void:
	for i in count: await physics_frame

func at(l: Vector3) -> Vector3: return rr.world(rr.RO + l)
func loc(w: Vector3) -> Vector3: return rr.local(w) - rr.RO

func tp(l: Vector3, yaw := PI) -> void:
	session.debug_move_one(1, at(l), yaw)
	await frames(10)

func settle() -> void:
	await frames(30)
	for i in 3000:
		var cs = session.get("_chapter_screen")
		if session.board_open:
			for id: int in session.team: session.team[id].next_ready = true
			session._board_ready()
		if not session._catching and not session.board_open and (cs == null or not cs.visible) and not m.unloading(): break
		await process_frame
	await frames(30)

func clear() -> void:
	for k in m.enemies.keys():
		if is_instance_valid(m.enemies[k]) and not m.enemies[k].has_meta("boss"): m.enemies[k].queue_free()
		m.enemies.erase(k)
	await frames(2)

func make(l: Vector3):
	var g: Vector3 = m.ground(at(l) + Vector3.UP * .8)
	if not g.is_finite(): g = at(l)
	var z = m.spawn_exact(g, false, false, m.BERSERKER)
	await frames(2)
	return z

func heal() -> void:
	session.team[1].hp = m.MAX_HP

## The player's own sights on a point (yaw and the look's pitch, as play sets them).
func aim_at(w: Vector3) -> void:
	var eye: Vector3 = game.player.global_position + Vector3.UP * 1.6
	var d := w - eye
	game.player.rotation.y = atan2(-d.x, -d.z)
	game.player._look_pitch = atan2(d.y, Vector2(d.x, d.z).length())
	session.team[1].yaw = game.player.rotation.y
	session.team[1].pitch = game.player._look_pitch

func state(z) -> String: return str(bz.st.get(z.key, {}).get("s", "?"))

func shot(name: String, eye: Vector3, look: Vector3) -> void:
	if shots == "" or DisplayServer.get_name() == "headless": return
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 70.0
		cam.far = 300.0
		root.add_child(cam)
		var lamp := OmniLight3D.new()
		lamp.light_energy = 2.0
		lamp.omni_range = 30.0
		cam.add_child(lamp)
	cam.current = true
	cam.global_position = eye
	cam.look_at(look, Vector3.UP)
	# (Held a moment: the lens blends the last frames, and the first one drawn is still the old view.)
	for i in 24: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(ProjectSettings.globalize_path(shots).path_join(name + ".jpg"), .88)
	print("BZ SHOT ", name)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.trim_prefix("--shots=")
	if shots != "": DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	game.capturing = true
	session = game.coop
	session.host()
	session.start_game()
	await frames(30)
	m = session.mission
	print("BZ > ", m.debug_command(1, "jump rip3"))
	await settle()
	rr = m.riproom
	bz = m.berserk
	check(bz != null, "the brain made with the Rip Room")
	if "--views" in OS.get_cmdline_user_args():
		await _views()
		quit(0)
		return
	var missing: Array = []
	for c in ["bz_idle", "bz_run", "bz_wind", "bz_leap", "bz_land", "bz_swipe", "bz_hit", "bz_cling", "bz_crawl"]:
		if not InteriorZombie._library.has_animation(c): missing.append(c)
	check(missing.is_empty(), "its clips in the infected's library (missing %s)" % str(missing))
	await clear()
	m.flags.rip_ball = true
	# --- One made: kind, health, speed, its clips.
	await tp(Vector3(0, rr.B3, 191.0), PI)
	var z = await make(Vector3(0, rr.B3, 203.0))
	check(z != null and int(z.get_meta("kind", -1)) == m.BERSERKER and z.has_meta("bz"), "a Berserker made (kind %d)" % m.BERSERKER)
	check(z != null and absf(float(z.hp) - 90.0) < .01, "the usual health (%.0f)" % (z.hp if z != null else -1.0))
	check(z != null and absf(float(z.speed) - bz.SPEED) < .01, "its speed %.1f m/s" % (z.speed if z != null else -1.0))
	# --- On all fours, after the player.
	var anims := {}
	var states := {}
	var moved := 0.0
	var last: Vector3 = z.position
	for i in 240:
		session.harmless = true
		m.harmless = true
		await frames(1)
		if not is_instance_valid(z): break
		anims[str(z.anim_name)] = true
		states[state(z)] = true
		moved += Vector2(z.position.x - last.x, z.position.z - last.z).length()
		last = z.position
		if i == 30: await shot("bz_run", at(Vector3(4, rr.B3 + 1.2, 196)), z.global_position + Vector3.UP * .5)
	print("BZ seen anims ", anims.keys(), " states ", states.keys(), " moved %.1f" % moved)
	check(anims.has("bz_run"), "it runs on all fours (bz_run)")
	check(moved > 6.0, "it covers ground (%.1f m in 4 s)" % moved)
	# --- Onto a wall, flat against it.
	await clear()
	await tp(Vector3(-6, rr.B3, 196.0), PI)
	z = await make(Vector3(-22, rr.B3, 196.0))
	bz._space = z.get_world_3d().direct_space_state
	var spot: Array = bz._wall_spot(z.position, at(Vector3(-6, rr.B3, 196.0)))
	check(not spot.is_empty(), "a wall to leap onto found from the pit's side")
	var on_wall := false
	var flat := false
	var near_wall := false
	if not spot.is_empty():
		var s: Dictionary = bz._state(z)
		s.n = spot[1]
		bz._begin(z, s, spot[0], "wall", .3)
		for i in 120:
			session.harmless = true
			await frames(1)
			if state(z) == "wall":
				on_wall = true
				await frames(25)
				flat = absf(z.rotation.x + PI * .5) < .15 and str(z.anim_name) in bz.WALL_CLIPS
				var n: Vector3 = spot[1]
				var q := PhysicsRayQueryParameters3D.create(z.position + n * .6, z.position - n * .4, 2)
				var hit: Dictionary = z.get_world_3d().direct_space_state.intersect_ray(q)
				near_wall = not hit.is_empty() and (hit.position as Vector3).distance_to(z.position) < .35
				await shot("bz_wall", z.global_position + n * 4.0 + Vector3.UP * .5, z.global_position)
				break
	check(on_wall, "it leapt onto the wall")
	check(flat, "flat against the wall (pitch %.2f, clip %s)" % [z.rotation.x, str(z.anim_name)])
	check(near_wall, "on the wall's face, not off it")
	# --- Off the wall onto the player under it: a blow.
	if on_wall:
		session.harmless = false
		m.harmless = false
		heal()
		var hp0 := int(session.team[1].hp)
		var hits0: int = bz.count.landed_hits
		await tp(loc(z.position) + (spot[1] as Vector3) * 4.0 + Vector3(0, -loc(z.position).y + rr.B3, 0), 0.0)
		heal()
		hp0 = int(session.team[1].hp)
		var s: Dictionary = bz._state(z)
		s.wall_for = 0.0
		var dropped := false
		for i in 150:
			game.player.velocity = Vector3.ZERO
			await frames(1)
			if state(z) == "leap" and not dropped:
				dropped = true
				await shot("bz_leap", z.global_position + Vector3(4, 1, 0), z.global_position)
			if int(bz.count.landed_hits) > hits0: break
		check(dropped, "off the wall at the player")
		check(int(bz.count.landed_hits) > hits0 and int(session.team[1].hp) < hp0, "the landing struck (%d -> %d HP)" % [hp0, int(session.team[1].hp)])
		session.harmless = true
		m.harmless = true
		heal()
	# --- Shot: away from where the round came (it is not where the next one goes).
	await clear()
	await tp(Vector3(0, rr.B3, 190.0), PI)
	z = await make(Vector3(0, rr.B3, 199.0))
	var d0: int = bz.count.dodge
	var hp_before := float(z.hp)
	for k in 6:
		if int(bz.count.dodge) > d0: break
		var s: Dictionary = bz._state(z)
		s.cool = 5.0
		if state(z) == "run": m.damage(1, z.key, "chest", z.global_position + Vector3.UP * .5, Vector3(0, 0, 1), 10.0, 40.0)
		await frames(30)
	check(int(bz.count.dodge) > d0, "shot, it springs away (%d dodges)" % (int(bz.count.dodge) - d0))
	check(is_instance_valid(z) and float(z.hp) < hp_before, "the round still hurt it (%.0f -> %.0f)" % [hp_before, z.hp if is_instance_valid(z) else -1.0])
	# --- Seen in someone's sights: away again.
	await clear()
	await tp(Vector3(0, rr.B3, 190.0), PI)
	z = await make(Vector3(4, rr.B3, 204.0))
	d0 = bz.count.dodge
	for i in 240:
		if not is_instance_valid(z): break
		var s: Dictionary = bz._state(z)
		s.cool = 5.0
		aim_at(z.global_position + Vector3.UP * .6)
		await frames(1)
		if int(bz.count.dodge) > d0: break
	check(int(bz.count.dodge) > d0, "lined up in the player's sights, it springs away")
	# --- Up onto the gallery after someone on it (no stairs for it).
	await clear()
	await tp(Vector3(-2, rr.MEZ, 243.5), PI)
	z = await make(Vector3(-2, rr.T3[3], 236.5))
	var h0: int = bz.count.high
	var up_there := false
	for i in 600:
		session.harmless = true
		if is_instance_valid(z):
			var s: Dictionary = bz._state(z)
			if str(s.s) == "run": s.cool = minf(float(s.cool), .1)
		await frames(1)
		if is_instance_valid(z) and loc(z.position).y > rr.MEZ - .6 and state(z) != "leap":
			up_there = true
			break
	check(int(bz.count.high) > h0 and up_there, "it jumps up onto the gallery after the player (%d jumps)" % (int(bz.count.high) - h0))
	# --- The usual damage puts it down.
	await clear()
	await tp(Vector3(0, rr.B3, 190.0), PI)
	z = await make(Vector3(0, rr.B3, 200.0))
	var key: int = z.key
	for k in 3: m.damage(1, key, "chest", z.global_position + Vector3.UP * .5, Vector3(0, 0, 1), 30.5, 30.0)
	await frames(20)
	check(not m.enemies.has(key), "three 30-point rounds put it down, as any infected")
	# --- The ballroom's: flat on the pine wall, waiting until someone comes; then down at them.
	await clear()
	# (0.75: it is made on its wall only while nobody sees the wall: the player faces away from it.)
	await tp(Vector3(0, rr.B3, 191.0), 0.0)
	var met0: int = rr.bz_met
	rr._berserker(m, Vector3(-29.97, rr.T3[2] + 3.1, 216.0), Vector3(1, 0, 0))
	await frames(5)
	var w = null
	for e in m.enemies.values():
		if is_instance_valid(e) and e.has_meta("bz"): w = e
	check(w != null and state(w) == "wall" and rr.bz_met == met0 + 1, "the ballroom's waits on the pine wall")
	await frames(180)
	check(w != null and is_instance_valid(w) and state(w) == "wall", "it stays there while nobody is near")
	await shot("bz_pine", at(Vector3(-22, rr.T3[2] + 2.5, 212.0)), w.global_position if w != null else at(Vector3(-29, 68, 216)))
	var dr0: int = bz.count.drop
	await tp(Vector3(-21, rr.T3[1], 212.0), -PI * .5)
	for i in 600:
		game.player.velocity = Vector3.ZERO
		await frames(1)
		if int(bz.count.drop) > dr0: break
	check(int(bz.count.drop) > dr0, "someone near: down off the wall at them")
	# --- The atrium: by its second storey there has always been one.
	await clear()
	print("BZ > ", m.debug_command(1, "jump rip5"))
	await settle()
	rr = m.riproom
	rr.bz_met = 0
	await tp(Vector3(-8.0, rr.LV[2], 362.0), PI)
	var found := false
	for i in 400:
		await frames(1)
		for e in m.enemies.values():
			if is_instance_valid(e) and e.has_meta("bz"): found = true
		if found: break
	check(found and rr.bz_met >= 1, "the atrium's second storey: a Berserker out of a door (met %d)" % rr.bz_met)
	# --- Never one of the Rip Room's in the town's spawns.
	var bad := 0
	for i in 400:
		if m._next_variant() >= m.RUNNER_FIRST: bad += 1
	check(bad == 0, "the town's spawns never pick a runner or a Berserker (%d of 400)" % bad)
	print("INTERIOR_BERSERKER %s %d/%d %s" % ["ok" if failed.is_empty() else "FAIL", checks - failed.size(), checks, str(failed)])
	quit(0 if failed.is_empty() else 1)

## (`--views`, rendered, with --shots) Still pictures of it: on the pine wall, crouched for a leap, on all fours.
func _views() -> void:
	await clear()
	session.harmless = true
	m.harmless = true
	await tp(Vector3(-14, rr.T3[1], 236.0), PI)
	var z = await make(Vector3(-20, rr.T3[1], 208.0))
	bz.cling(z, at(Vector3(-29.97, rr.T3[2] + 1.6, 216.0)), Vector3(1, 0, 0), 9999.0)
	(bz._state(z) as Dictionary).floor_y = at(Vector3(0, rr.T3[1], 0)).y
	await tp(Vector3(-14, rr.T3[1], 236.0), PI)
	for i in 90: await frames(1)
	await shot("view_wall", at(Vector3(-26.4, rr.T3[2] + 1.9, 215.0)), z.global_position + Vector3(0, 0, 0))
	await clear()
	await tp(Vector3(0, rr.B3, 190.0), PI)
	for kind_pose: String in ["bz_wind", "bz_idle", "bz_run"]:
		var y = await make(Vector3(2, rr.B3, 194.0))
		y.asleep = true
		y.idle_mode = ""
		y.rotation.y = PI * .5
		for i in 60:
			y.pose(kind_pose)
			await frames(1)
		y.process_mode = Node.PROCESS_MODE_DISABLED
		await shot("view_" + kind_pose.trim_prefix("bz_"), at(Vector3(-.5, rr.B3 + 1.0, 193.0)), y.global_position + Vector3.UP * .45)
		await clear()
