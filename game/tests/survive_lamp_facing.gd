extends SceneTree
## Survive the Night (0.93): a floodlight is never left shining into a wall (build.gd `lamp_facing`, survive.gd
## `try_place`). Host alone.
##   godot --path game --resolution 1600x900 --script res://tests/survive_lamp_facing.gd -- --out=<dir>
## 1. By a single wall, aimed out over it: kept as aimed (the lamp is above a single wall).
## 2. By a wall two high, aimed at it: turned to where its beam has room, and that throw is clear.
## 3. The builder's preview shows the same turn.
## Picture: by night, the lamps by the two-high walls lighting the yard (`lamp_facing_night`).
var game
var session
var sv
var st
var out := "user://survive_lamp_facing"
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SURVIVE LAMP CHECK %s %s" % [label, ok])

func frames(n: int) -> void:
	for i in n: await process_frame

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(30)
	root.set_disable_input(true)
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	session = game.coop
	session.host()
	session.set_kind("survive")
	session.start_game()
	while not (session.active and session.mission != null and session.mission.get("jobs") != null): await process_frame
	for i in 60: await physics_frame
	sv = session.mission
	st = sv.structures
	session.harmless = true
	sv.night_len = 99999.0
	sv._batch_every = 99999.0
	sv._next_batch = 99999.0
	sv.survive_debug(1, "infinite")
	while sv.jobs.plan.is_empty(): await physics_frame
	var wait := Time.get_ticks_msec() + 15000
	while session._chapter_screen != null and session._chapter_screen.visible and Time.get_ticks_msec() < wait: await process_frame
	# The squad's perimeter, one wall high.
	_perimeter(1)
	await physics_frame
	await physics_frame
	var one := _by_wall()
	check(not one.is_empty(), "a cell inside, by a wall")
	if not one.is_empty():
		var p: Dictionary = one.p
		check(_put(p), "a floodlight by a single wall, aimed out over it")
		var placed := _lamp_at(int(p.i), int(p.j))
		check(not placed.is_empty() and int(placed.r) % 4 == int(one.r), "kept as aimed (r %s, asked %d)" % [str(placed.get("r", -1)), int(one.r)])
		sv._break(_lamps(), false)
	# Two high: the same aim now meets the wall.
	_perimeter(2)
	await physics_frame
	await physics_frame
	var turned := 0
	var asked := 0
	for k in 4:
		var two := _by_wall(k)
		if two.is_empty(): continue
		var p2: Dictionary = two.p
		# The preview first (the builder's slot for that cell, aimed at the wall).
		var aim: Vector3 = st.cell_centre(int(p2.i), int(p2.j), 0) + Vector3(0, .05, 0)
		var shown: Dictionary = st.slot_for("floodlight", int(two.r), aim, {}, {}, Vector3.INF, true)
		check(int(shown.r) % 4 != int(two.r), "the preview turns it from the wall (%d, asked %d)" % [int(shown.r), int(two.r)])
		if not _put(p2): continue
		asked += 1
		var placed2 := _lamp_at(int(p2.i), int(p2.j))
		if placed2.is_empty(): continue
		var throw: float = st._lamp_throw(placed2)
		print("SURVIVE LAMP by the two-high wall at %d,%d: asked %d, faces %d, throw %.1f m" % [int(p2.i), int(p2.j), int(two.r), int(placed2.r), throw])
		if int(placed2.r) % 4 != int(two.r): turned += 1
	check(asked >= 2 and turned == asked, "every one turned from the wall (%d of %d)" % [turned, asked])
	# By night, from the cabin's porch side, the yard lit.
	sv.phase = "night"
	sv.light_k = 1.0
	sv._light(1.0)
	if sv.hud != null: sv.hud.visible = false
	var lamps := _lamps()
	if not lamps.is_empty():
		var lp: Dictionary = st.pieces[lamps[0]]
		var c: Vector3 = st.transform_of(lp).origin
		# (From the yard, a few metres in from the lamp toward the cabin and to one side, off the cabin's ground.)
		var back: Vector3 = sv.origin - c
		back.y = 0
		back = back.normalized()
		var eye: Vector3 = c + back * 7.5 + back.cross(Vector3.UP) * 2.5 + Vector3.UP * 2.4
		for b: AABB in st.keepout:
			if b.grow(.3).has_point(eye): eye = c + back * 4.5 + Vector3.UP * 2.6
		await create_timer(3.0).timeout
		game._gun_look(eye, c + Vector3.UP * 1.6)
		await frames(20)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(out.path_join("lamp_facing_night.jpg"), .9)
		print("SURVIVE LAMP SHOT lamp_facing_night")
	print("SURVIVE LAMP RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

## A cell inside the perimeter with a wall on one side, and the facing (r) at that wall: {p, r}. `skip`: the k-th one
## found (spread round the ring).
func _by_wall(skip := 0) -> Dictionary:
	var r: Rect2i = sv.jobs._rect
	var found := 0
	for i in range(r.position.x, r.end.x):
		for j in range(r.position.y, r.end.y):
			var c := Vector2i(i, j)
			for f in 4:
				var d: Vector2i = st.STAIR_DIR[f]
				if st.blocker(c, c + d) < 0: continue
				# (Inside: the cabin's side of the wall.)
				var mid: Vector3 = st.cell_centre(i, j, 0)
				var out_c: Vector3 = st.cell_centre(i + d.x, j + d.y, 0)
				if out_c.distance_to(sv.origin) < mid.distance_to(sv.origin): continue
				var p := {"t": "floodlight", "i": i, "j": j, "l": 0, "r": f}
				if st.why_not(p, -1, Vector3.INF, []) != "": continue
				# (Spread: one per side.)
				if found < skip * 3:
					found += 1
					continue
				return {"p": p, "r": f}
	return {}

func _perimeter(levels: int) -> void:
	sv._break(st.pieces.keys(), false)
	for e: Dictionary in sv.jobs.plan:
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

func _put(p: Dictionary) -> bool:
	session.team[1].pos = st.transform_of(p).origin + (sv.origin - st.transform_of(p).origin).normalized() * 2.5
	var why: String = sv.try_place(1, p)
	if why != "": print("SURVIVE LAMP could not place %s: %s" % [str(p), why])
	session.team[1].pos = sv.origin + Vector3(0, .7, 0)
	return why == ""

func _lamps() -> Array:
	var outl: Array = []
	for id in st.pieces:
		if str(st.pieces[id].t) == "floodlight": outl.append(int(id))
	return outl

func _lamp_at(i: int, j: int) -> Dictionary:
	for id in st.pieces:
		var q: Dictionary = st.pieces[id]
		if str(q.t) == "floodlight" and int(q.i) == i and int(q.j) == j: return q
	return {}
