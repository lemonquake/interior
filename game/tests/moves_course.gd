extends SceneTree
## 0.79: the roll (double-tap Crouch) and the hang (edge grab, climb up, vault over, along, let go) on a course of
## their own: the player's real code, the real inputs, the physics ticking. Headless:
##   godot --headless --path game --script res://tests/moves_course.gd
## Rendered (`--frames=<dir>`): first-person frames through the forward roll, the hang and the climb, to look at.
## Prints PASS/FAIL lines and INTERIOR_MOVES ok|FAIL <failed>/<checks>.

var checks := 0
var failures: Array[String] = []
var world: Node3D
var player: InteriorPlayer
var frames_dir := ""
var shots := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures.append(message)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func block(at: Vector3, size: Vector3, group := "") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.55, .52, .48) if group == "" else Color(.5, .3, .2)
	mesh.material_override = mat
	body.add_child(mesh)
	world.add_child(body)
	body.global_position = at + Vector3(0, size.y * .5, 0)
	if group != "":
		body.add_to_group(group)
	return body

func press(action: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = on
	Input.parse_input_event(ev)
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)

func release_all() -> void:
	for a in ["forward", "back", "left", "right", "jump", "crouch", "run"]:
		if Input.is_action_pressed(a):
			press(a, false)

func place(at: Vector3, yaw := 0.0) -> void:
	release_all()
	player.reset_motion(at)
	player.rotation = Vector3(0, yaw, 0)
	player._look_pitch = 0.0
	await ticks(8)

func tap_crouch(gap_ticks := 6) -> void:
	press("crouch", true)
	await ticks(2)
	press("crouch", false)
	await ticks(gap_ticks)
	press("crouch", true)
	await ticks(2)
	press("crouch", false)

func settled() -> bool:
	return not player.rolling and not player.hanging and not player.mantling and player.camera.rotation.is_finite() \
		and absf(player.camera.rotation.x) < 1.5 and player._roll_pitch == 0.0

func shot(name: String) -> void:
	if frames_dir == "":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(frames_dir.path_join("%02d_%s.png" % [shots, name]))
	shots += 1

func _inputs() -> void:
	var keys := {"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "jump": KEY_SPACE, "crouch": KEY_C,
		"run": KEY_SHIFT, "hold": KEY_E, "sneak": KEY_CTRL, "lean_left": KEY_Z, "lean_right": KEY_X, "fire": KEY_F11, "throw": KEY_F12, "inspect": KEY_F10, "channel": KEY_F9}
	for a: String in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
			var k := InputEventKey.new()
			k.physical_keycode = keys[a]
			InputMap.action_add_event(a, k)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frames="):
			frames_dir = a.trim_prefix("--frames=")
			DirAccess.make_dir_recursive_absolute(frames_dir)
	_inputs()
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.35, .4, .48)
	env.environment.ambient_light_color = Color(.6, .6, .6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.add_child(env)
	block(Vector3(20, -1, -10), Vector3(120, 1, 120))
	# The course (lanes along x; the player faces -z at yaw 0).
	block(Vector3(6, 1.1, -3.9), Vector3(3, .4, 1.8))                 # C: a low beam to roll under
	block(Vector3(12, 0, -5), Vector3(3, 2.3, 2))                     # H: a block to hang from and climb onto
	block(Vector3(18, 0, -4.1), Vector3(3, 2.2, .2))                  # I: a thin wall, ground beyond
	block(Vector3(24, 0, -5), Vector3(2, 2.3, 2))                     # J: a short block to move along
	block(Vector3(30, 0, -1), Vector3(3, 2.5, 2))                     # F: a platform to drop off (roll on landing)
	block(Vector3(36, 0, -2.5), Vector3(3, 3, 1))                     # D: a wall to roll into
	block(Vector3(42, 0, -1), Vector3(3, 1.5, 2))                     # E: a ledge to roll off
	block(Vector3(48, 0, -5), Vector3(3, 3.3, 2))                     # L1: too high to reach
	block(Vector3(54, 0, -5), Vector3(3, 2.3, 2))                     # L2: no room on top, too deep to vault
	block(Vector3(54, 2.6, -5.1), Vector3(3, .3, 1.8))
	block(Vector3(60, 0, -5), Vector3(3, 2.3, 2))                     # N: room on top only to crouch
	block(Vector3(60, 3.55, -5.15), Vector3(3, .3, 1.7))
	block(Vector3(66, 0, -4.1), Vector3(1.2, 2.2, .1), "interior_doors")  # a door's top: never held
	block(Vector3(72, 0, -5), Vector3(3, 2.3, 2))                     # M: jump straight up beside it
	block(Vector3(78, 2.0, -5.0), Vector3(3, .3, 2))                  # S: a deck's thin edge, nothing under it
	player = InteriorPlayer.new()
	world.add_child(player)
	player.playing = true
	if frames_dir != "":
		root.get_viewport().size = Vector2i(960, 540)
	await ticks(10)

	# ---------------------------------------------------------------- the roll
	await place(Vector3(0, 0, 0))
	var z0 := player.global_position.z
	await tap_crouch()
	await ticks(1)
	check(player.rolling, "a double tap of Crouch rolls (standing still)")
	check(not bool(player._roll.get("back", true)), "standing still, the roll is forward")
	var lowest := 9.0
	var most := 0.0
	var t_start := Time.get_ticks_msec()
	var n := 0
	var pitch0 := player.camera.rotation.x
	while player.rolling and n < 200:
		await ticks(1)
		n += 1
		lowest = minf(lowest, player._eye_y)
		# (0.80: the owner wants the lens upright through a roll: no turn over, no lean.)
		most = maxf(most, maxf(absf(player.camera.rotation.x - pitch0), absf(player.camera.rotation.z)))
		if n == 18 and shots < 4:
			await shot("roll_middle")
	check(n >= 30 and n <= 50, "the forward roll lasts about 0.64 s (%d ticks)" % n)
	check(most < .03 and player._roll_pitch == 0.0, "the view stays upright through the roll (most %.3f rad off)" % most)
	check(lowest < .75 and lowest > .5, "the eye goes down to the ball's height (lowest %.2f m)" % lowest)
	var gone := z0 - player.global_position.z
	check(gone > 2.2 and gone < 3.6, "a forward roll carries about 2.5-3 m (%.2f)" % gone)
	await ticks(30)
	check(settled() and not player.crouching, "after the roll: standing, the view upright")
	check(absf(player._eye_y - InteriorPlayer.STANDING_EYE) < .05, "the eye back at standing height (%.2f)" % player._eye_y)
	# Walking back: the roll goes backward.
	await place(Vector3(0, 0, 0))
	press("back", true)
	await ticks(20)
	await tap_crouch()
	await ticks(1)
	check(player.rolling and bool(player._roll.back), "walking backwards, the roll is backward")
	var most_b := 0.0
	var pitch_b := player.camera.rotation.x
	n = 0
	while player.rolling and n < 200:
		await ticks(1)
		n += 1
		most_b = maxf(most_b, maxf(absf(player.camera.rotation.x - pitch_b), absf(player.camera.rotation.z)))
	press("back", false)
	check(most_b < .03, "the backward roll keeps the view upright too (most %.3f rad off)" % most_b)
	check(player.global_position.z > 2.0, "the backward roll carries backward (z %.2f)" % player.global_position.z)
	await ticks(30)
	check(settled(), "after the backward roll: the view upright")
	# Slow taps are a crouch, not a roll. (Half a second of the wall clock: the taps are timed as the fingers make them,
	# and the suite runs the physics faster than real time.)
	await place(Vector3(0, 0, 0))
	press("crouch", true)
	await ticks(2)
	press("crouch", false)
	OS.delay_msec(500)
	press("crouch", true)
	await ticks(2)
	press("crouch", false)
	await ticks(2)
	check(not player.rolling, "two presses half a second apart do not roll")
	await ticks(20)
	# Into a low gap: still crouched at the end where standing does not fit.
	await place(Vector3(6, 0, -1.2))
	await tap_crouch()
	n = 0
	while (player.rolling or n < 2) and n < 200:
		await ticks(1)
		n += 1
	await ticks(10)
	check(not player.rolling and player.crouching and absf(player._capsule.height - InteriorPlayer.CROUCH_HEIGHT) < .01, "rolled under a low beam: crouched at the end (z %.2f)" % player.global_position.z)
	check(player.global_position.y < .1 and player.global_position.z < -2.4, "under the beam, on the floor")
	await place(Vector3(6, 0, 1.0))
	# Into a wall: stops short, never through it.
	await place(Vector3(36, 0, -.6))
	await tap_crouch()
	n = 0
	while (player.rolling or n < 2) and n < 200:
		await ticks(1)
		n += 1
	await ticks(20)
	check(player.global_position.z > -2.0 + .2, "rolled into a wall: stopped in front of it (z %.2f)" % player.global_position.z)
	check(settled(), "after the knock: the view upright")
	# Off a ledge: a fall, then on the ground below with everything upright.
	await place(Vector3(42, 1.5, -.3))
	await tap_crouch()
	n = 0
	while (player.rolling or n < 2) and n < 300:
		await ticks(1)
		n += 1
	await ticks(60)
	check(player.global_position.y < .1 and player.is_on_floor(), "rolled off a ledge: down on the ground below (y %.2f)" % player.global_position.y)
	check(settled(), "after rolling off: the view upright")
	# A roll asked for just before touching down takes the landing.
	await place(Vector3(30, 2.5, -1.2))
	var landed := [0.0]
	var on_land := func(_s: String, speed: float) -> void: landed[0] = speed
	player.landed.connect(on_land)
	press("forward", true)
	n = 0
	while player.global_position.y > 1.05 and n < 200:
		await ticks(1)
		n += 1
	press("forward", false)
	await tap_crouch(3)
	n = 0
	while not player.rolling and n < 60:
		await ticks(1)
		n += 1
	check(player.rolling, "a roll asked for in the air is done on touching down")
	check(landed[0] > -4.0 and landed[0] < 0.0, "a rolled landing is soft (felt %.2f m/s)" % landed[0])
	player.landed.disconnect(on_land)
	n = 0
	while player.rolling and n < 200:
		await ticks(1)
		n += 1
	await ticks(20)
	check(settled(), "after the landing roll: upright")

	# ---------------------------------------------------------------- the hang
	await place(Vector3(12, 0, -3.45))
	press("forward", true)
	press("jump", true)
	await ticks(2)
	press("jump", false)
	n = 0
	while not player.hanging and n < 60:
		await ticks(1)
		n += 1
	check(player.hanging, "jumping at a 2.3 m block, pushing at it: the hands take hold of its edge")
	press("forward", false)
	await ticks(14)
	if player.hanging:
		var feet: Vector3 = player._hang.feet
		check(absf(float(player._hang.top) - 2.3) < .02, "the edge held is the block's top (%.2f)" % float(player._hang.top))
		check(player.global_position.distance_to(feet) < .02 and absf(feet.y - (2.3 - InteriorPlayer.HANG_DROP)) < .02, "hanging at arm's length under it")
		var eye := player.camera.global_position.y
		check(eye < 2.3 and eye > 2.0, "the eye just under the edge (%.2f)" % eye)
		check(String(player._hang.plan.kind) == "up", "from it the way is up")
		await shot("hang")
		await ticks(30)
		check(player.hanging and player.global_position.distance_to(feet) < .02, "the hang holds (no sliding, no falling)")
	press("forward", true)
	n = 0
	while (player.hanging or player.mantling) and n < 200:
		await ticks(1)
		n += 1
		if player.mantling and float(player._mantle.t) > .5 and shots < 8 and frames_dir != "" and not player.has_meta("shot_climb"):
			player.set_meta("shot_climb", true)
			await shot("climb_from_hang")
	press("forward", false)
	await ticks(10)
	check(absf(player.global_position.y - 2.3) < .05 and player.global_position.z < -4.1, "Forward on the hang: up onto the top (%s)" % str(player.global_position.snapped(Vector3.ONE * .01)))
	check(settled() and not player.crouching, "on top, standing, upright")
	# Over a thin wall from a hang.
	await place(Vector3(18, 0, -3.45))
	press("forward", true)
	press("jump", true)
	await ticks(2)
	press("jump", false)
	n = 0
	while not player.hanging and n < 60:
		await ticks(1)
		n += 1
	check(player.hanging and String(player._hang.plan.kind) == "over", "a thin 2.2 m wall: held, and the way is over it")
	n = 0
	while (player.hanging or player.mantling or not player.is_on_floor()) and n < 300:
		await ticks(1)
		n += 1
	press("forward", false)
	await ticks(20)
	check(player.global_position.z < -4.3 and player.global_position.y < .1, "vaulted over from the hang: down on the far side (%s)" % str(player.global_position.snapped(Vector3.ONE * .01)))
	check(settled(), "over the wall: upright")
	# Along the edge, and stopping where it ends.
	await place(Vector3(24, 0, -3.45))
	press("forward", true)
	press("jump", true)
	await ticks(2)
	press("jump", false)
	n = 0
	while not player.hanging and n < 60:
		await ticks(1)
		n += 1
	press("forward", false)
	check(player.hanging, "hanging from the short block")
	await ticks(14)
	var x0 := player.global_position.x
	press("right", true)
	await ticks(90)
	press("right", false)
	var x1 := player.global_position.x
	check(player.hanging and x1 > x0 + .2, "Right: the hands go along the edge (%.2f m)" % (x1 - x0))
	check(x1 < 25.0 - .2, "and stop before its end (x %.2f, the end at 25)" % x1)
	press("left", true)
	await ticks(40)
	press("left", false)
	check(player.hanging and player.global_position.x < x1 - .2, "Left: back along it")
	# Letting go, and not taking hold again on the way down.
	press("back", true)
	await ticks(3)
	press("back", false)
	press("forward", true)
	n = 0
	var regrab := false
	while not player.is_on_floor() and n < 120:
		await ticks(1)
		n += 1
		regrab = regrab or player.hanging
	press("forward", false)
	check(not regrab and player.global_position.y < .1, "Back lets go: down to the ground, not caught again")
	# Crouch lets go too, and is not the first half of a roll.
	await place(Vector3(24, 0, -3.45))
	press("forward", true)
	press("jump", true)
	await ticks(2)
	press("jump", false)
	n = 0
	while not player.hanging and n < 60:
		await ticks(1)
		n += 1
	press("forward", false)
	await ticks(20)
	press("crouch", true)
	await ticks(2)
	press("crouch", false)
	await ticks(4)
	press("crouch", true)
	await ticks(2)
	press("crouch", false)
	n = 0
	var rolled := false
	while n < 90:
		await ticks(1)
		n += 1
		rolled = rolled or player.rolling
	check(not player.hanging and not rolled, "Crouch lets go of the edge, and a second press is not a roll")
	# Where there is no going on, nothing is held.
	for case: Array in [[48.0, "a 3.3 m wall (too high)"], [54.0, "a top with no room on it, too deep to vault"], [66.0, "a door's top"]]:
		await place(Vector3(float(case[0]), 0, -3.45))
		press("forward", true)
		press("jump", true)
		await ticks(2)
		press("jump", false)
		var held := false
		for i in 70:
			await ticks(1)
			held = held or player.hanging
		press("forward", false)
		check(not held, "not held: " + String(case[1]))
	# Room on top only to crouch: up, and crouched there.
	await place(Vector3(60, 0, -3.45))
	press("forward", true)
	press("jump", true)
	await ticks(2)
	press("jump", false)
	n = 0
	while (not player.hanging) and n < 60:
		await ticks(1)
		n += 1
	check(player.hanging, "held under a low roof over the top")
	n = 0
	while (player.hanging or player.mantling) and n < 200:
		await ticks(1)
		n += 1
	press("forward", false)
	await ticks(10)
	check(absf(player.global_position.y - 2.3) < .05 and player.crouching, "up onto it, crouched under the roof")
	# Jumping straight up beside a ledge, not pushing at it: not held; Jump again in the air: held.
	await place(Vector3(72, 0, -3.45))
	press("jump", true)
	await ticks(2)
	press("jump", false)
	var grabbed := false
	for i in 60:
		await ticks(1)
		grabbed = grabbed or player.hanging
	check(not grabbed, "a jump in place beside it, not pushing at it: not held")
	await place(Vector3(72, 0, -3.45))
	press("jump", true)
	await ticks(2)
	press("jump", false)
	await ticks(12)
	press("jump", true)
	await ticks(2)
	press("jump", false)
	n = 0
	while not player.hanging and n < 30:
		await ticks(1)
		n += 1
	check(player.hanging, "Jump pressed again in the air in front of it: held")
	# A deck's edge (a 0.3 m slab, open under it): held as long as it is held, then up onto it.
	await place(Vector3(78, 0, -3.45))
	press("forward", true)
	press("jump", true)
	await ticks(2)
	press("jump", false)
	n = 0
	while not player.hanging and n < 60:
		await ticks(1)
		n += 1
	press("forward", false)
	var held_on := player.hanging
	for i in 90:
		await ticks(1)
		held_on = held_on and player.hanging
	check(held_on, "a deck's thin edge with nothing under it: held, and it holds")
	press("forward", true)
	n = 0
	while (player.hanging or player.mantling) and n < 200:
		await ticks(1)
		n += 1
	press("forward", false)
	await ticks(10)
	check(absf(player.global_position.y - 2.3) < .05, "up onto the deck (%s)" % str(player.global_position.snapped(Vector3.ONE * .01)))
	# What the probe costs (it runs every tick in the air while pushing at something): at a ledge with a plan, and in
	# front of a wall too high to hold.
	await place(Vector3(12, 0, -3.45))
	var t_us := Time.get_ticks_usec()
	for i in 500: player.hang_probe(Vector3(12, .6, -3.6), Vector3(0, 0, -1), 0.0)
	var with_plan := (Time.get_ticks_usec() - t_us) / 500.0
	t_us = Time.get_ticks_usec()
	for i in 500: player.hang_probe(Vector3(48, .6, -3.6), Vector3(0, 0, -1), 0.0)
	var no_ledge := (Time.get_ticks_usec() - t_us) / 500.0
	print("INTERIOR_MOVES probe cost: %.1f us with a plan, %.1f us at a wall too high" % [with_plan, no_ledge])
	print("INTERIOR_MOVES ", "ok" if failures.is_empty() else "FAIL", " %d/%d" % [failures.size(), checks])
	for f in failures:
		print("  failed: ", f)
	quit(0 if failures.is_empty() else 1)
