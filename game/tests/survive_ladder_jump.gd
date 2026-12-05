extends "res://tests/survive_build.gd"
## Survive the Night (0.95): Jump on a ladder (player.gd `_ladder_jump`, the owner: "Allow the player to Jump when
## climbing a ladder. Can jump to get out of the ladder or jump up forward to vault"). Host alone, on the keys.
##   godot --path game --script res://tests/survive_ladder_jump.gd -- --out=<dir> [--no-shots]
## 1. At the top of a ladder up a wall one high (nowhere to step off): Jump alone pushes off, out from the wall, falling
##    free to the ground, the ladder not taken hold of again at once though Forward is held toward it.
## 2. Half way up, Back and Jump: off too.
## 3. At the top, Forward and Jump: a vault over the wall to the ground beyond (the view upright throughout).
## 4. At the top of a ladder up a wall two high: Forward and Jump has nothing to go over to (the fall beyond too long):
##    held there still.
## 5. A ladder up to a floor: near its top, Forward and Jump bounds up the rungs and over onto the floor.
## 6. Half way up, the look turned away from the rungs, Forward and Jump: off, the way the look points.

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a == "--no-shots": shots = false
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.host()
	session.set_kind("survive")
	session.start_game()
	for i in 90: await physics_frame
	sv = session.mission
	st = sv.structures
	session.harmless = true
	sv.night_len = 99999.0
	var wait := Time.get_ticks_msec() + 15000
	while session._chapter_screen != null and session._chapter_screen.visible and Time.get_ticks_msec() < wait: await process_frame
	if sv.hud != null: sv.hud.visible = false
	give("wall", 12)
	give("ladder", 8)
	give("floor", 2)
	give("support", 2)
	await _one_high()
	await _two_high()
	await _to_a_floor()
	print("SURVIVE LADDER JUMP RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

var p: InteriorPlayer

## A wall three cells long, `levels` high, at row c, and a ladder on its middle (the builder's side, -z): its entry.
func _wall_and_ladder(c: Vector2i, levels: int) -> Array:
	near(c)
	for l in levels:
		for dx in [-1, 0, 1]: sv.try_place(1, {"t": "wall", "i": c.x + dx, "j": c.y, "l": l, "r": 0})
	var aim: Dictionary = st.piece_at(st._hk(0, c.x, c.y, 0, 0))
	var mid: Vector3 = st.transform_of(aim).origin + Vector3.UP * 1.2
	var slot: Dictionary = st.slot_for("ladder", 0, mid, aim, {}, mid + Vector3(0, 0, -4.0), true)
	var why: String = sv.try_place(1, slot)
	check(why == "", "a ladder on a wall %d high (%s)" % [levels, why])
	await frames(3)
	return st.ladders.get(st.id_of(slot), [])

func _keys(forward: bool, back := false) -> void:
	if forward: Input.action_press("forward")
	else: Input.action_release("forward")
	if back: Input.action_press("back")
	else: Input.action_release("back")

## Onto the ladder from its foot and up until held at its top (or `until_y` over the ground).
func _climb(entry: Array, until_y := INF) -> void:
	var foot: Vector3 = entry[3]
	var outv: Vector3 = entry[1]
	stand(foot + outv * .5 + Vector3.UP * .05, atan2(outv.x, outv.z))
	await frames(6)
	_keys(true)
	var last := -INF
	var still := 0
	for i in 600:
		await physics_frame
		if p.global_position.y - foot.y >= until_y: break
		if p.on_ladder and absf(p.global_position.y - last) < .001:
			still += 1
			if still > 20: break
		else: still = 0
		last = p.global_position.y
	_keys(false)
	await frames(2)

func _one_high() -> void:
	p = game.player
	var c := clear_row(2.3, 30.0, 3)
	check(c.x < 9999, "a clear spot for a wall one high")
	var entry := await _wall_and_ladder(c, 1)
	if entry.is_empty(): return
	var foot: Vector3 = entry[3]
	var outv: Vector3 = entry[1]
	var ground_y: float = foot.y
	# 1. At the top, Jump alone: off, out from the wall, to the ground; Forward held toward it all the while.
	await _climb(entry)
	check(p.on_ladder and p.global_position.y - ground_y > st.H - .3, "held at the top of a wall one high (%.2f m)" % (p.global_position.y - ground_y))
	await shot("ladder_01_at_top")
	p.request_jump()
	await frames(3)
	var away0: float = (p.global_position - foot).dot(outv)
	check(not p.on_ladder and p.velocity.dot(outv) > 1.5 and p.velocity.y > 0.0, "Jump alone: off the ladder, out from the wall and up (v %s)" % str(p.velocity.snapped(Vector3.ONE * .01)))
	await shot("ladder_02_pushed_off")
	# (Forward held at once, toward the ladder: not taken hold of again before LADDER_REGRAB.)
	_keys(true)
	var regrabbed_at := -1
	for i in 30:
		await physics_frame
		if p.on_ladder and regrabbed_at < 0: regrabbed_at = i
	_keys(false)
	check(regrabbed_at < 0, "not taken hold of again at once (%d)" % regrabbed_at)
	for i in 90:
		await physics_frame
		if p.is_on_floor(): break
	var away: float = (p.global_position - foot).dot(outv)
	print("SURVIVE LADDER JUMP push-off: %.2f m out at the jump, %.2f m out after, on the ground %s at %.2f" % [away0, away, p.is_on_floor(), p.global_position.y - ground_y])
	check(p.is_on_floor() and p.global_position.y - ground_y < .3, "fell free to the ground (%.2f m)" % (p.global_position.y - ground_y))
	# 2. Half way up, Back and Jump.
	await _climb(entry, 1.2)
	check(p.on_ladder, "half way up again")
	_keys(false, true)
	p.request_jump()
	await frames(4)
	check(not p.on_ladder and p.velocity.dot(outv) > 1.5, "Back and Jump half way up: off (v %s)" % str(p.velocity.snapped(Vector3.ONE * .01)))
	_keys(false)
	for i in 120:
		await physics_frame
		if p.is_on_floor(): break
	check(p.is_on_floor() and (p.global_position - foot).dot(outv) > .4, "down on the ground out from it (%.2f m out)" % (p.global_position - foot).dot(outv))
	# 6. Half way up, looking away, Forward and Jump: off the way the look points.
	await _climb(entry, 1.2)
	var side := outv.cross(Vector3.UP).normalized()
	var look := (outv + side).normalized()
	p.rotation.y = atan2(-look.x, -look.z)
	await frames(2)
	_keys(true)
	p.request_jump()
	await frames(4)
	var v := Vector3(p.velocity.x, 0, p.velocity.z)
	check(not p.on_ladder and v.dot(outv) > .8 and v.dot(side) > .8, "looking away, Forward and Jump: off the way the look points (v %s)" % str(p.velocity.snapped(Vector3.ONE * .01)))
	_keys(false)
	for i in 120:
		await physics_frame
		if p.is_on_floor(): break
	# 3. At the top, Forward and Jump: over the wall.
	await _climb(entry)
	check(p.on_ladder and p.global_position.y - ground_y > st.H - .3, "at the top again")
	_keys(true)
	p.request_jump()
	await frames(3)
	check(p.mantling, "Forward and Jump at the top: a vault begun")
	var most_roll := 0.0
	var most_pitch := 0.0
	var mid_shot := false
	for i in 150:
		await physics_frame
		most_roll = maxf(most_roll, absf(p.camera.rotation.z))
		most_pitch = maxf(most_pitch, absf(p.camera.rotation.x))
		if p.mantling and not mid_shot and float(p._mantle.t) > .45:
			mid_shot = true
			_keys(false)
			await shot("ladder_03_vault_over")
		if not p.mantling and p.is_on_floor(): break
	_keys(false)
	await frames(10)
	var beyond: float = (p.global_position - foot).dot(-outv)
	print("SURVIVE LADDER JUMP vault: %.2f m beyond the ladder's line, at %.2f m, roll at most %.3f rad" % [beyond, p.global_position.y - ground_y, most_roll])
	check(beyond > .6 and p.global_position.y - ground_y < .4 and p.is_on_floor(), "over the wall, down on the ground beyond (%.2f m in, %.2f m up)" % [beyond, p.global_position.y - ground_y])
	check(most_roll < .12, "the view upright (roll at most %.3f rad)" % most_roll)
	check(p._fits(p.global_position, p._standing_shape) or p._fits(p.global_position, p._crouch_shape), "not in the wall")
	await shot("ladder_04_beyond")

func _two_high() -> void:
	var c := clear_row(3.4, 34.0, 3)
	check(c.x < 9999, "a clear spot for a wall two high")
	var entry := await _wall_and_ladder(c, 2)
	if entry.is_empty(): return
	var foot: Vector3 = entry[3]
	await _climb(entry)
	var y0 := p.global_position.y
	check(p.on_ladder and y0 - foot.y > st.H * 2 - .3, "held at the top of a wall two high (%.2f m)" % (y0 - foot.y))
	_keys(true)
	p.request_jump()
	for i in 40: await physics_frame
	_keys(false)
	check(not p.mantling and p.on_ladder and absf(p.global_position.y - y0) < .2, "Forward and Jump with a long fall beyond: held there still (%.2f m)" % (p.global_position.y - foot.y))

func _to_a_floor() -> void:
	var c := clear_row(4.6, 30.0, 3)
	check(c.x < 9999, "a clear spot for a ladder to a floor")
	var entry := await _wall_and_ladder(c, 1)
	if entry.is_empty(): return
	sv.try_place(1, {"t": "support", "i": c.x, "j": c.y, "l": 0, "r": 0})
	var why: String = sv.try_place(1, {"t": "floor", "i": c.x, "j": c.y, "l": 1, "r": 0})
	check(why == "", "a floor beyond the ladder's top (%s)" % why)
	await frames(3)
	var lid := -1
	for id in st.ladders:
		if st.ladders[id] == entry: lid = int(id)
	entry = st.ladders.get(lid, entry)
	check((entry[2] as Vector3).is_finite(), "it steps off onto the floor")
	var foot: Vector3 = entry[3]
	await _climb(entry, st.H - .9)
	check(p.on_ladder, "most of the way up")
	_keys(true)
	p.request_jump()
	var on_it := false
	for i in 120:
		await physics_frame
		if not p.on_ladder and p.global_position.y > foot.y + st.H - .2 and st.cell_of(p.global_position) == c:
			on_it = true
			break
	_keys(false)
	await frames(10)
	check(on_it, "Forward and Jump near the top: up and over onto the floor (%.2f m, cell %s)" % [p.global_position.y - foot.y, str(st.cell_of(p.global_position))])
	await shot("ladder_05_onto_floor")
