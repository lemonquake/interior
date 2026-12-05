extends SceneTree
## 0.95: Jump on a story map's ladder (player.gd `_ladder_jump`; Survive the Night's are tests/survive_ladder_jump.gd).
## PILCST's maintenance ladder, fourth floor to fifth (tests/coop_school.gd climbs it), host alone, headless.
##   godot --headless --path game --script res://tests/story_ladder_jump.gd   (prints STORY LADDER JUMP RESULT)
## 1. Half way up, Jump (the key, as an input event): off the rungs, out from them and up, not taken hold of again at
##    once though Forward is held toward them, down on the fourth floor; the view upright.
## 2. Half way up, Back and Jump (the phone's button: `request_jump`): off too.
## 3. Near the top, Forward and Jump: a bound up the rungs and onto the fifth floor.
var game
var session
var failed := []
var checks := 0
var p: InteriorPlayer

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("STORY LADDER JUMP CHECK ", label, " ", ok)

func frames(count: int) -> void:
	for i in count: await physics_frame

func stand(at: Vector3, yaw: float) -> void:
	p.reset_motion(at)
	p.rotation.y = yaw
	session.team[1].pos = at
	session.team[1].yaw = yaw

func keys(forward: bool, back := false) -> void:
	if forward: Input.action_press("forward")
	else: Input.action_release("forward")
	if back: Input.action_press("back")
	else: Input.action_release("back")

## Jump as the key gives it: an input event through the viewport (player.gd `_input` -> `request_jump`).
func jump_key() -> void:
	var e := InputEventAction.new()
	e.action = "jump"
	e.pressed = true
	Input.parse_input_event(e)
	await physics_frame
	var r := InputEventAction.new()
	r.action = "jump"
	r.pressed = false
	Input.parse_input_event(r)

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	session.host()
	session.start_game()
	await frames(20)
	var m = session.mission
	session.harmless = true
	p = game.player
	var o: Vector3 = m.Street.ORIGIN
	var H: float = m.SCHOOL.H
	var r: Array = m.debug_jump("brickalley")
	check(not r.is_empty() and m.school != null, "the school built (stage %d)" % m.stage)
	m.flags.floor3 = true
	m.flags.floor4 = true
	for k in m.enemies.keys():
		m.enemies[k].queue_free()
		m.enemies.erase(k)
	var foot := o + Vector3(36.0, 3 * H + .05, 532.7)
	var floor4 := o.y + 3 * H
	var into := Vector3(sin(PI), 0, cos(PI)) * -1.0
	var outv := -into
	# 1. Half way up, Jump (the key).
	await _climb(foot, 1.4)
	check(p.on_ladder and p.global_position.y - floor4 > 1.0, "half way up the ladder (%.2f m)" % (p.global_position.y - floor4))
	var at0 := p.global_position
	await jump_key()
	await frames(2)
	check(not p.on_ladder and p.velocity.dot(outv) > 1.5 and p.velocity.y > 0.0, "Jump (the key): off the rungs, out and up (v %s)" % str(p.velocity.snapped(Vector3.ONE * .01)))
	keys(true)
	var regrabbed := -1
	var most_roll := 0.0
	for i in 30:
		await physics_frame
		most_roll = maxf(most_roll, absf(p.camera.rotation.z))
		if p.on_ladder and regrabbed < 0: regrabbed = i
	keys(false)
	check(regrabbed < 0, "not taken hold of again at once (%d)" % regrabbed)
	for i in 120:
		await physics_frame
		most_roll = maxf(most_roll, absf(p.camera.rotation.z))
		if p.is_on_floor(): break
	var out1 := (p.global_position - at0).dot(outv)
	print("STORY LADDER JUMP push-off: %.2f m out, at %.2f m over the fourth floor, roll at most %.3f rad" % [out1, p.global_position.y - floor4, most_roll])
	check(p.is_on_floor() and absf(p.global_position.y - floor4) < .3 and out1 > .3, "down on the fourth floor out from the ladder (%.2f m out, %.2f m up)" % [out1, p.global_position.y - floor4])
	check(most_roll < .12, "the view upright (roll at most %.3f rad)" % most_roll)
	check(p._fits(p.global_position, p._standing_shape), "not in a wall")
	# 2. Half way up, Back and Jump (the phone's button).
	await _climb(foot, 1.4)
	check(p.on_ladder, "half way up again")
	keys(false, true)
	p.request_jump()
	await frames(3)
	check(not p.on_ladder and p.velocity.dot(outv) > 1.5, "Back and Jump (the phone's button): off (v %s)" % str(p.velocity.snapped(Vector3.ONE * .01)))
	keys(false)
	for i in 120:
		await physics_frame
		if p.is_on_floor(): break
	check(p.is_on_floor() and absf(p.global_position.y - floor4) < .3, "down on the fourth floor again (%.2f m up)" % (p.global_position.y - floor4))
	# 3. Near the top, Forward and Jump: up and onto the fifth floor.
	await _climb(foot, H - 1.0)
	check(p.on_ladder, "most of the way up (%.2f m)" % (p.global_position.y - floor4))
	keys(true)
	await jump_key()
	var up := false
	for i in 150:
		await physics_frame
		if not p.on_ladder and not p.mantling and p.global_position.y - o.y > 4 * H - .3 and p.is_on_floor():
			up = true
			break
	keys(false)
	await frames(10)
	check(up, "Forward and Jump near the top: onto the fifth floor (%.2f m over the fourth)" % (p.global_position.y - floor4))
	print("STORY LADDER JUMP RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

## Onto the ladder from its foot (facing it) and up until `until` over the fourth floor (or held still).
func _climb(foot: Vector3, until: float) -> void:
	stand(foot, PI)
	await frames(5)
	keys(true)
	var last := -INF
	var still := 0
	for i in 600:
		await physics_frame
		if p.on_ladder and p.global_position.y - foot.y >= until: break
		if p.on_ladder and absf(p.global_position.y - last) < .001:
			still += 1
			if still > 20: break
		else: still = 0
		last = p.global_position.y
	keys(false)
	await frames(2)
