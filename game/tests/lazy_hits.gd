extends SceneTree
## 0.97: hit boxes told where they are when asked (InteriorZombie.lazy_hits, figure.gd `set_lazy_hits`) meet every line
## exactly as boxes moved with every step and pose do.
## A bare scene (a floor, a camera): `--n=` (40) infected walking about, a few crawling, posed as in the game. Every
## `ROUND_S`, once all have gone back to sleep, `--rays=` (60) lines are cast through InteriorSurfaces.seen_ray with the
## gun's mask: at a bone of one of them from 4-40 m, along the ground through a crowd, and through where one of them
## stood a second ago. Then every figure is told (all boxes where drawn) and the same lines cast again: the same thing
## must be met at the same spot. Awake ones' boxes must follow them, asleep ones' wait under the world with their
## simulator resting (but one kept, as a wounded one is). Last, one asleep is shot down: its ragdoll must start where it
## stood. First: `hits_pose` must put every box where the simulator does.
## 0.98 `--crowd`: every figure but the wounded one drawn from the bake (scripts/crowd/), its boxes told from the bake.
##   godot --path game --script res://tests/lazy_hits.gd -- [--n=40] [--rounds=24] [--rays=60] [--crowd]
## Prints LAZY_HITS lines and PASS/FAIL; exit code 1 on a fail.
const Figure := preload("res://scripts/coop/figure.gd")
const MODELS := ["atleta", "barbero", "bata_hoodie"]
const MASK := 2 | 4 | 16 | 64
const ROUND_S := 2.0
var n := 40
var rounds := 24
var rays := 60
var crowd := false
var figs: Array = []
var _t := 0.0
var _trail := {}                 # figure id -> [positions a step for the last second]
var fails: Array[String] = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="): n = int(a.trim_prefix("--n="))
		elif a.begins_with("--rounds="): rounds = int(a.trim_prefix("--rounds="))
		elif a.begins_with("--rays="): rays = int(a.trim_prefix("--rays="))
		elif a == "--crowd": crowd = true
	seed(9701)
	root.size = Vector2i(1280, 720)
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 2
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	fs.shape = box
	fs.position.y = -.5
	floor_body.add_child(fs)
	world.add_child(floor_body)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 6, 12)
	world.add_child(cam)
	cam.look_at(Vector3(0, 1, -6))
	InteriorZombie.lazy_hits = false
	for i in n:
		var z := Figure.new()
		world.add_child(z)
		z.setup("res://assets/characters/zombies/z_%s.glb" % MODELS[i % MODELS.size()], _spot(i, 0.0), "", true)
		z.pose("crawl" if i % 7 == 3 else ("run_hurt" if i % 5 == 1 else "walk_hurt"))
		figs.append(z)
	physics_frame.connect(_walk)
	for i in 30: await process_frame
	# Where the bone simulator puts each hit box (as the game had them) and where `hits_pose` puts it from the skeleton.
	var worst := 0.0
	for k in 10:
		await process_frame
		for z in figs:
			for b: PhysicalBone3D in (z.bodies as Dictionary).values():
				var want: Transform3D = b.global_transform
				var have: Transform3D = z.hits_pose(b)
				worst = maxf(worst, want.origin.distance_to(have.origin) + (want.basis.x - have.basis.x).length() + (want.basis.y - have.basis.y).length())
	_check(worst < .002, "hits_pose is where the simulator puts them (worst %.5f)" % worst)
	print("LAZY_HITS hits_pose against the simulator: worst %.6f" % worst)
	InteriorZombie.lazy_hits = true
	for z in figs: z.set_lazy_hits(true)
	# One with a wound on it: its simulator never rests.
	figs[5]._hits_keep = true
	if crowd:
		var inside := 0
		for z in figs:
			z._crowd_try()
			if z.crowd != null: inside += 1
		_check(inside == n - 1, "every figure but the wounded one in the crowd (%d of %d)" % [inside, n - 1])
		print("LAZY_HITS crowd: %d of %d drawn from the bake" % [inside, n])
	await process_frame
	var lazy := 0
	for z in figs: lazy += 1 if z._hits_lazy else 0
	_check(lazy == n, "every figure lazy after its first frame (%d of %d)" % [lazy, n])
	var space := world.get_world_3d().direct_space_state
	var met := 0
	var told := 0
	for r in rounds:
		# All asleep again (HITS_AWAKE_MS), then the round's lines in one physics frame.
		var t_end := Time.get_ticks_msec() + int(ROUND_S * 1000.0)
		while Time.get_ticks_msec() < t_end: await process_frame
		await physics_frame
		var asleep := 0
		for z in figs: asleep += 1 if z._hits_awake == 0 else 0
		var lines := _lines()
		var got: Array = []
		for l: Array in lines: got.append(InteriorSurfaces.seen_ray(space, l[0], l[1], MASK))
		for z in figs: told += 1 if z._hits_awake > 0 else 0
		# The truth: every figure's boxes where drawn (as moved with every step and pose), the same lines again.
		InteriorZombie.lazy_hits = false
		for z in figs: z.tell_hits()
		for i in lines.size():
			var want := InteriorSurfaces.seen_ray(space, lines[i][0], lines[i][1], MASK)
			var have: Dictionary = got[i]
			var same: bool = want.is_empty() == have.is_empty() and (want.is_empty() or (want.collider == have.collider and (want.position as Vector3).distance_to(have.position) < .01))
			if not want.is_empty() and want.collider is PhysicalBone3D: met += 1
			if not same:
				_check(false, "round %d line %d (%s): lazy %s, all told %s" % [r, i, lines[i][2], _say(have), _say(want)])
			checks += 1
		InteriorZombie.lazy_hits = true
		# Awake ones follow every move and pose (as before); asleep ones wait under the world, their simulator resting.
		if r % 4 == 1:
			for k in 18: await process_frame
			var off := 0.0
			var awake := 0
			for z in figs:
				# (One drawn from the bake is told afresh by every line near it, never followed.)
				if z._hits_awake == 0 or z.dead or z.crowd != null: continue
				awake += 1
				for b: PhysicalBone3D in (z.bodies as Dictionary).values():
					var at: Transform3D = PhysicsServer3D.body_get_state(b.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)
					off = maxf(off, at.origin.distance_to(b.global_position))
			_check(off < .002, "round %d: awake hit boxes follow their figure (%d awake, worst %.4f m)" % [r, awake, off])
		for z in figs:
			z._hits_awake = 1
			z._hits_tick()
			if z.dead: continue
			var parked := true
			for b: PhysicalBone3D in (z.bodies as Dictionary).values():
				parked = parked and (PhysicsServer3D.body_get_state(b.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM) as Transform3D).origin.y < -5000.0
			_check(parked, "round %d: #%d's hit boxes under the world asleep" % [r, figs.find(z)])
			_check(z.sim.active == bool(z._hits_keep), "round %d: #%d's simulator %s asleep" % [r, figs.find(z), "on" if z._hits_keep else "resting"])
		if r == 0: print("LAZY_HITS round 0: %d of %d asleep before the lines" % [asleep, n])
	_check(met > rounds * rays / 3, "lines met hit boxes %d times (of %d)" % [met, rounds * rays])
	print("LAZY_HITS %d lines compared, %d met a hit box, %d figures told near them (%.1f a round of %d)" % [checks, met, told, float(told) / rounds, n])
	# Shot down while asleep: the ragdoll starts where it stood, every box near it, none left under the world.
	var z0 = figs[0]
	await physics_frame
	var at: Vector3 = z0.global_position
	_check(z0._hits_awake == 0, "the one shot down was asleep")
	if crowd: _check(z0.crowd != null, "the one shot down was drawn from the bake")
	z0.go_limp(Vector3(0, 0, -60), "chest")
	for i in 40: await physics_frame
	var far := 0.0
	for b: PhysicalBone3D in (z0.bodies as Dictionary).values():
		far = maxf(far, Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length())
		_check(b.global_position.y > -1.0 and b.global_position.y < 2.5, "ragdoll body %s at y %.2f" % [b.name, b.global_position.y])
	_check(far < 3.0, "ragdoll lies where it fell (furthest body %.2f m out)" % far)
	_check(not z0._hits_lazy and (z0.collision_layer & InteriorZombie.HIT_NEAR) == 0, "the dead are not lazy")
	if crowd: _check(z0.crowd == null, "the dead are drawn whole")
	print("LAZY_HITS %s: %d checks, %d failed" % ["PASS" if fails.is_empty() else "FAIL", checks, fails.size()])
	for f in fails.slice(0, 20): print("  FAIL ", f)
	quit(0 if fails.is_empty() else 1)

func _check(ok: bool, what: String) -> void:
	if not ok: fails.append(what)

func _say(h: Dictionary) -> String:
	if h.is_empty(): return "nothing"
	var c: Object = h.collider
	var who := ""
	if c is PhysicalBone3D: who = "%s of #%d" % [c.get_meta("bone", "?"), figs.find(c.get_meta("zombie", null))]
	else: who = str(c)
	return "%s at %s" % [who, h.position]

## The lines for one round: [from, to, kind].
func _lines() -> Array:
	var out: Array = []
	for i in rays:
		var kind := i % 3
		if kind == 0:
			# At a bone of one of them, from 4-40 m off, any way round, a little over the ground or from above.
			var z = figs[randi() % figs.size()]
			var parts: Array = (z.bodies as Dictionary).values()
			var aim: Vector3 = (parts[randi() % parts.size()] as Node3D).global_position
			var way := Vector3(randf_range(-1, 1), randf_range(-.15, .8), randf_range(-1, 1)).normalized()
			out.append([aim + way * randf_range(4.0, 40.0), aim - way * 3.0, "at a bone"])
		elif kind == 1:
			# Low along the ground, through the crowd (crawlers' heads, legs).
			var y := randf_range(.08, 1.9)
			var a := Vector3(randf_range(-24, 24), y, 20.0)
			out.append([a, Vector3(randf_range(-24, 24), randf_range(.08, 1.9), -40.0), "through the crowd"])
		else:
			# Through where one of them was a second ago (its boxes must not be left there).
			var z = figs[randi() % figs.size()]
			var trail: Array = _trail.get(z.get_instance_id(), [])
			var was: Vector3 = trail[0] if not trail.is_empty() else z.global_position
			var p := was + Vector3(0, randf_range(.3, 1.6), 0)
			var way := Vector3(randf_range(-1, 1), randf_range(-.1, .4), randf_range(-1, 1)).normalized()
			out.append([p + way * 12.0, p - way * 2.0, "where one was"])
	return out

func _spot(i: int, t: float) -> Vector3:
	var row := i / 8
	var col := i % 8
	var a := t * (.5 + float(i % 4) * .2) + float(i) * 1.7
	return Vector3((col - 3.5) * 3.0 + cos(a) * 1.4, 0, -4.0 - row * 3.5 + sin(a) * 1.4)

## Each physics step every figure along its own loop and turned the way it goes, as a crowd moves.
func _walk() -> void:
	_t += 1.0 / 60.0
	for i in figs.size():
		var z = figs[i]
		if z.dead: continue
		var p := _spot(i, _t)
		var v: Vector3 = p - z.position
		z.position = p
		if v.length() > .0001: z.rotation.y = atan2(v.x, v.z)
		var trail: Array = _trail.get(z.get_instance_id(), [])
		trail.append(p)
		if trail.size() > 60: trail.pop_front()
		_trail[z.get_instance_id()] = trail
