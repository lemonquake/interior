extends SceneTree
## Survive the Night (0.85): the infected against the squad's walls (host alone, nobody shooting, harmless).
##   godot --path game --script res://tests/survive_siege.gd -- --out=<dir>
## 1. A shut perimeter of lone walls with a shut gate: they come at the walls, hit them, break or climb through.
## 2. The same doubled (two walls high): nobody climbs.
## 3. A gap left open: they come in through it rather than at the walls.
## 4. (0.92) Iron all round, two high, the gate's edge iron too: they hammer at it and nothing gives.
var game
var session
var sv
var out := "user://survive_siege"
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SURVIVE SIEGE CHECK %s %s" % [label, ok])

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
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
	for i in 60: await physics_frame
	sv = session.mission
	session.harmless = true
	sv.survive_debug(1, "infinite")
	while sv.jobs.plan.is_empty(): await physics_frame
	# 1. Lone walls, gate shut.
	_perimeter(1, -1)
	await physics_frame
	check(sv.jobs.enclosed, "the perimeter shuts the cabin in")
	_reset()
	_spawn(14)
	Engine.time_scale = 2.0
	await _run(70.0)
	print("SURVIVE SIEGE lone walls: ", sv.siege, " inside ", _inside())
	check(int(sv.siege.wall_hits) > 10, "they hit the walls (%d)" % int(sv.siege.wall_hits))
	check(int(sv.siege.broken) + int(sv.siege.climbs) > 0, "a wall broken or climbed (%d / %d)" % [int(sv.siege.broken), int(sv.siege.climbs)])
	await _shot("siege_lone_walls")
	_clear()
	# 2. Doubled walls: nobody climbs.
	_perimeter(2, -1)
	_reset()
	_spawn(10)
	await _run(45.0)
	print("SURVIVE SIEGE doubled walls: ", sv.siege)
	check(int(sv.siege.climbs) == 0, "nobody climbs two walls high")
	check(int(sv.siege.wall_hits) > 0, "they still hit them")
	_clear()
	# 3. A gap: through it, not at the walls.
	var gap := _perimeter(1, 5)
	_reset()
	_spawn(10)
	await _run(50.0)
	print("SURVIVE SIEGE with a gap: ", sv.siege, " inside ", _inside(), " gap ", gap)
	check(_inside() > 0 or _near_gap(gap) > 0, "they find the open way (%d inside, %d at the gap)" % [_inside(), _near_gap(gap)])
	_clear()
	# 4. 0.92: iron all round.
	var st = sv.structures
	sv._break(st.pieces.keys(), false)
	var edges: Array = []
	for e: Dictionary in sv.jobs.plan: edges.append(e.p)
	edges.append(sv.jobs.gate_slot)
	for q: Dictionary in edges:
		for l in 2:
			var p: Dictionary = q.duplicate()
			p.t = "iron"
			p.l = l
			_put(p)
	var irons := 0
	for id in st.pieces: irons += 1 if str(st.pieces[id].t) == "iron" else 0
	_reset()
	_spawn(12)
	await _run(45.0)
	var worn := 0
	for id in st.pieces:
		if str(st.pieces[id].t) == "iron" and float(st.pieces[id].hp) < st.max_hp_of(st.pieces[id]) - .5: worn += 1
	print("SURVIVE SIEGE iron: ", sv.siege, " irons ", irons, " worn ", worn, " inside ", _inside(), " rings ", st.fx.hits)
	check(irons >= edges.size() * 2 - 2, "an iron perimeter two high (%d)" % irons)
	check(int(sv.siege.wall_hits) > 5, "0.92: they hammer at the iron (%d)" % int(sv.siege.wall_hits))
	check(int(sv.siege.broken) == 0 and worn == 0, "0.92: and none of it gives (%d broken, %d worn)" % [int(sv.siege.broken), worn])
	await _shot("siege_iron")
	Engine.time_scale = 1.0
	print("SURVIVE SIEGE RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

## Everything built taken down, then the plan's perimeter built `levels` high (with the gate, shut), leaving out
## the plan's edge number `skip` (-1: none). Returns the gap's middle.
func _perimeter(levels: int, skip: int) -> Vector3:
	var st = sv.structures
	sv._break(st.pieces.keys(), false)
	var gap := Vector3.INF
	var n := 0
	for e: Dictionary in sv.jobs.plan:
		if n == skip:
			gap = st.transform_of(e.p).origin
			n += 1
			continue
		n += 1
		for l in levels:
			var p: Dictionary = (e.p as Dictionary).duplicate()
			p.l = l
			_put(p)
	for t in ["gate_l", "gate_r"]:
		var g: Dictionary = sv.jobs.gate_slot.duplicate()
		g.t = t
		_put(g)
	if levels > 1:
		var w: Dictionary = sv.jobs.gate_slot.duplicate()
		w.l = 1
		_put(w)
	return gap

func _put(p: Dictionary) -> void:
	var st = sv.structures
	session.team[1].pos = st.transform_of(p).origin + (sv.origin - st.transform_of(p).origin).normalized() * 2.5
	var why: String = sv.try_place(1, p)
	if why != "": print("SURVIVE SIEGE could not place %s: %s" % [str(p), why])
	session.team[1].pos = sv.origin + Vector3(0, .7, 0)
	game.player.global_position = sv.origin + Vector3(0, .7, 0)

func _reset() -> void:
	for k in sv.siege: sv.siege[k] = 0

func _spawn(n: int) -> void:
	var a: float = float(sv.forest.approaches[0])
	for i in n:
		var r := 30.0 + float(i % 4) * 2.0
		var off := (float(i) - n * .5) * .09
		var at: Vector3 = sv.forest.to_world(Vector2(cos(a + off), sin(a + off)) * r)
		sv.spawn_exact(sv.ground(at + Vector3.UP), false, false, i % 20)

func _run(secs: float) -> void:
	var until := Time.get_ticks_msec() + int(secs * 1000.0 / Engine.time_scale)
	while Time.get_ticks_msec() < until:
		session.team[1].pos = sv.origin + Vector3(0, .7, 0)
		await process_frame

func _clear() -> void:
	for k in sv.enemies.keys():
		var z = sv.enemies[k]
		sv.enemies.erase(k)
		z.queue_free()

## Inside the plan's square (its cells), whether or not it is shut.
func _inside() -> int:
	var r: Rect2i = sv.jobs._rect.grow(-2)
	var n := 0
	for z in sv.enemies.values():
		if not z.dead and z.hp > 0 and r.has_point(sv.structures.cell_of(z.position)): n += 1
	return n

func _near_gap(gap: Vector3) -> int:
	var n := 0
	for z in sv.enemies.values():
		if not z.dead and gap.is_finite() and z.position.distance_to(gap) < 4.0: n += 1
	return n

func _shot(label: String) -> void:
	var a: float = float(sv.forest.approaches[0])
	var p: InteriorPlayer = game.player
	var eye: Vector3 = sv.origin + Vector3(cos(a), 0, sin(a)) * 6.0 + Vector3.UP * 7.0
	p.noclip = true
	p.global_position = eye
	p.rotation.y = atan2(-cos(a), -sin(a))
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .85)
	p.noclip = false
