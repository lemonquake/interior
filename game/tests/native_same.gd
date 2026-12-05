extends SceneTree
## 1.00: the infected's native step (native/horde, scripts/horde_native.gd) gives the same answers as the GDScript it
## stands in for, on the same input, to the bit. A Survive game with the base built (the perf test's base, floodlights and
## stair towers in it): in one frame each, the GDScript and the native answer to the same question, compared exactly.
##   - the way in: every edge's cost, the whole field from several sets of targets (walls worn down, a gate opened)
##   - the way-search: 240 searches across the forest and the base, either side first (the second reads no new ground:
##     both read the same cells), a short limit, shut cells, a deadline already past, the whole `path` with its legs
##   - the lamps' lure: lure_near from 400 places, and the native lure's own lamp_on (the game's lamp_on stays GDScript:
##     a few lookups, no faster across the boundary) (a lamp worn down, one switched off, the blackout)
##   - a real night: night 10's siege on the worn base for `--siege=` (45) seconds. Every physics frame, from where four
##     of the living infected stand, the lure and the way-search to their goal asked both ways; between the game's own
##     way-in runs, the field from the squad's places; every second, every edge's cost; the base hit as it goes.
##   godot --headless --fixed-fps 60 --path game --script res://tests/native_same.gd
const HN := preload("res://scripts/horde_native.gd")
var game
var session
var sv
var checks := 0
var fails: Array = []
var args := OS.get_cmdline_user_args()
var tm := {}                       # what -> [GDScript us, native us, asked]

## Time each side apart (whole loops, not per call): what it costs the game each way.
func _time(what: String, native: bool, us: int, asked: int = 0) -> void:
	var t: Array = tm.get(what, [0, 0, 0])
	t[1 if native else 0] += us
	if native: t[2] += asked
	tm[what] = t

func _initialize() -> void: run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	print("NATIVE_SAME %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok: fails.append(what)

func run() -> void:
	if HN.made == null:
		print("NATIVE_SAME FAIL: no native library loaded (game/bin/horde.gdextension; tools/build_native.py)")
		quit(1)
		return
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.host()
	session.set_kind("survive")
	for i in 4: session.add_bot()
	session.start_game()
	for i in 60: await physics_frame
	sv = session.mission
	sv.survive_debug(1, "infinite")
	await _build_base()
	session.harmless = true
	var siege_secs := 45.0
	for a in args:
		if a.begins_with("--siege="): siege_secs = float(a.trim_prefix("--siege="))
	_edges("built")
	_fields("built")
	_lure("night")
	await _searches()
	# The base worn and opened: a wall in three at under a third of its health, a gate opened.
	var st = sv.structures
	var k := 0
	for id in st.pieces.keys():
		k += 1
		var p: Dictionary = st.pieces[id]
		if k % 3 == 0: p.hp = float(p.hp) * .3
	for id in st.pieces.keys():
		if str(st.pieces[id].t) == "gate_l":
			sv.toggle_gate(id, 1)
			break
	await physics_frame
	_edges("worn")
	_fields("worn")
	_lure("worn")
	var df = sv.defences
	for id in df.lamps.keys():
		st.pieces[id]["off"] = true
		break
	_lure("one off")
	df.blackout = true
	_lure("blackout")
	df.blackout = false
	if siege_secs > 0.0: await _siege(siege_secs)
	for what: String in tm:
		var t: Array = tm[what]
		print("NATIVE_SAME time %-12s GDScript %8.2f ms, native %8.2f ms (%5.1fx), %d asked, %.2f / %.2f us each" % [what, t[0] / 1000.0, t[1] / 1000.0, float(t[0]) / maxf(float(t[1]), 1.0), t[2], float(t[0]) / maxf(t[2], 1), float(t[1]) / maxf(t[2], 1)])
	print("NATIVE_SAME %s: %d checks, %d failed" % ["PASS" if fails.is_empty() else "FAIL", checks, fails.size()])
	quit(0 if fails.is_empty() else 1)

## The perf test's base (tests/survive_perf.gd `--mix`): the squad's plan twice as high, walls of every kind, floodlights
## facing out, stair towers, the gate, the second line.
func _build_base() -> void:
	var st = sv.structures
	while sv.jobs.plan.is_empty(): await physics_frame
	var k := 0
	for e: Dictionary in sv.jobs.plan:
		k += 1
		for l in 2:
			var p: Dictionary = (e.p as Dictionary).duplicate()
			p.l = l
			if l == 1 and float(e.prio) < .2: p.t = "slotted"
			if l == 0: p.t = ["wall", "stone", "iron", "palisade", "low"][k % 5]
			_put(p)
	var plan: Array = sv.jobs.plan
	for n in plan.size():
		var e2: Dictionary = plan[n].p
		var cells: Array = st.edge_cells(int(e2.r) % 2, int(e2.i), int(e2.j))
		var inner: Vector2i = cells[0] if st.cell_centre(cells[0].x, cells[0].y, 0).distance_to(sv.origin) < st.cell_centre(cells[1].x, cells[1].y, 0).distance_to(sv.origin) else cells[1]
		var outer: Vector2i = cells[1] if inner == cells[0] else cells[0]
		var r: int = st.STAIR_DIR.find(outer - inner)
		if n % maxi(plan.size() / 4, 1) == 0: _put({"t": "floodlight", "i": inner.x, "j": inner.y, "l": 0, "r": r})
		elif n % maxi(plan.size() / 2, 1) == plan.size() / 4:
			var s2 := {"t": "stairs", "i": inner.x, "j": inner.y, "l": 0, "r": r}
			s2.h = st.auto_levels(s2)
			_put(s2)
	if not sv.jobs.gate_slot.is_empty():
		for t in ["gate_l", "gate_r"]:
			var g: Dictionary = sv.jobs.gate_slot.duplicate()
			g.t = t
			_put(g)
	for s: Dictionary in sv.jobs.second: _put(s)
	await physics_frame
	print("NATIVE_SAME base: %d pieces, %d lamps" % [st.count(), sv.defences.lamps.size()])

func _put(p: Dictionary) -> void:
	var st = sv.structures
	session.team[1].pos = st.transform_of(p).origin + Vector3(0, .1, 0) + (sv.origin - st.transform_of(p).origin).normalized() * 3.0
	sv.try_place(1, p)

# ---------------------------------------------------------------- the way in

func _edges(label: String) -> void:
	var e := _edge_pass()
	check(e[2] == 0, "edge costs (%s): %d edges, %d with something on them, %d differ" % [label, e[0], e[1], e[2]])

## Every edge's cost both ways: [edges, with something on them, differ].
func _edge_pass() -> Array:
	var st = sv.structures
	var pairs: Array = []
	for i in range(-16, 17):
		for j in range(-16, 17):
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				if st.in_grid(Vector2i(i, j) + d): pairs.append([Vector2i(i, j), Vector2i(i, j) + d])
	var got: Array = [PackedFloat64Array(), PackedFloat64Array()]
	for side in 2:
		HN.use(side == 1)
		var t0 := Time.get_ticks_usec()
		for ab: Array in pairs: got[side].append(st.edge_cost(ab[0], ab[1]))
		_time("edge_cost", side == 1, Time.get_ticks_usec() - t0, pairs.size())
	HN.use(true)
	var bad := 0
	var walls := 0
	for k in pairs.size():
		if got[0][k] > 0.0: walls += 1
		if got[0][k] != got[1][k]:
			bad += 1
			if bad < 4: print("NATIVE_SAME edge %s-%s: %s vs %s" % [pairs[k][0], pairs[k][1], got[0][k], got[1][k]])
	return [pairs.size(), walls, bad]

func _field_of(targets: Array) -> Array:
	var st = sv.structures
	var t0 := Time.get_ticks_usec()
	st.field_start(targets)
	while not st.field_step(1 << 30): pass
	_time("field", HN.native != null, Time.get_ticks_usec() - t0, 1)
	return [st.field_ready.duplicate(), (st._f_edges as Dictionary).duplicate()]

func _fields(label: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1001
	var sets: Array = []
	var squad: Array = []
	for id: int in session.team: squad.append(session.team[id].pos)
	sets.append(squad)
	for s in 5:
		var t: Array = []
		for q in 1 + s % 3: t.append(sv.origin + Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-30, 30)))
		sets.append(t)
	var bad := 0
	var cells := 0
	for t: Array in sets:
		HN.use(false)
		var g := _field_of(t)
		HN.use(true)
		var c := _field_of(t)
		var fg: PackedFloat32Array = g[0]
		var fc: PackedFloat32Array = c[0]
		var same := fg.size() == fc.size()
		if same:
			for i in fg.size():
				if fg[i] != fc[i] and not (is_inf(fg[i]) and is_inf(fc[i])):
					same = false
					break
				if not is_inf(fg[i]): cells += 1
		if not same or g[1] != c[1]:
			bad += 1
			print("NATIVE_SAME field differs (%s) for %s" % [label, str(t)])
	check(bad == 0, "the way-in field (%s): %d sets of targets, %d cells reached, %d differ" % [label, sets.size(), cells, bad])

# ---------------------------------------------------------------- the lamps' lure

func _lure(label: String) -> void:
	var df = sv.defences
	var k_was: float = df._lamp_k
	df._lamp_k = 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 2002
	var bad := 0
	var found := 0
	var asks: Array = []
	for i in 400: asks.append([sv.origin + Vector3(rng.randf_range(-70, 70), rng.randf_range(-1, 3), rng.randf_range(-70, 70)), rng.randf_range(5.0, 70.0)])
	var got: Array = [[], []]
	for side in 2:
		HN.use(side == 1)
		var t0 := Time.get_ticks_usec()
		for q: Array in asks: got[side].append(df.lure_near(q[0], q[1]))
		_time("lure_near", side == 1, Time.get_ticks_usec() - t0, asks.size())
		t0 = Time.get_ticks_usec()
		for id in df.lamps.keys():
			for rep in 20:
				if side == 1: HN.made.lamp_on(df, id)
				else: df.lamp_on(id)
		_time("lamp_on", side == 1, Time.get_ticks_usec() - t0, df.lamps.size() * 20)
	HN.use(true)
	for i in asks.size():
		var g: Array = got[0][i]
		var c: Array = got[1][i]
		if not g.is_empty(): found += 1
		if g != c:
			bad += 1
			if bad < 4: print("NATIVE_SAME lure %s r %.1f: %s vs %s" % [asks[i][0], asks[i][1], g, c])
	var lamps := 0
	for id in df.lamps.keys():
		var g2: bool = df.lamp_on(id)
		if g2 != HN.made.lamp_on(df, id): bad += 1
		if g2: lamps += 1
	for kk in [.29, .3, .31]:
		df._lamp_k = kk
		for id in df.lamps.keys():
			var g3: bool = df.lamp_on(id)
			if g3 != HN.made.lamp_on(df, id): bad += 1
	df._lamp_k = k_was
	check(bad == 0, "the lamps' lure (%s): 400 places, %d drawn to a lamp, %d lamps burning, %d differ" % [label, found, lamps, bad])

# ---------------------------------------------------------------- the way-search

## A place on the forest floor `x`, `z` from the middle of the clearing (INF where nothing stands: a trunk, a rock).
func _spot(x: float, z: float) -> Vector3:
	var p: Vector3 = sv.origin + Vector3(x, 0, z)
	p.y = sv.forest.height_at(p) + .5
	return sv.ground(p)

func _searches() -> void:
	var nav = sv.nav
	nav.space = sv.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 3003
	var bad := 0
	var long := 0
	var read_first := 0
	var reread := 0
	var expanded := 0
	var empty := 0
	for i in 240:
		var from: Vector3 = _spot(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		var to: Vector3 = _spot(rng.randf_range(-40, 40), rng.randf_range(-40, 40))
		if not from.is_finite() or not to.is_finite(): continue
		var limit: int = nav.EXPAND if i % 6 != 5 else 120
		if i % 10 == 7: nav.shut_for(nav.cell_of(from.lerp(to, .5)), 30.0)
		var first_native := i % 2 == 1
		var out := []
		for side in 2:
			HN.use(first_native if side == 0 else not first_native)
			nav.search_deadline = 0
			nav.search_aborted = false
			var p0: int = nav.probes
			var way: PackedVector3Array = nav._search(from, to, limit)
			out.append([way, nav.last_expanded, nav.probes - p0])
		if out[0][0].is_empty(): empty += 1
		read_first += int(out[0][2])
		reread += int(out[1][2])
		expanded += int(out[0][1])
		if out[0][0].size() > 20: long += 1
		if out[0][0] != out[1][0] or out[0][1] != out[1][1]:
			bad += 1
			if bad < 4: print("NATIVE_SAME search %s -> %s: %d/%d points, %d/%d cells" % [from, to, out[0][0].size(), out[1][0].size(), out[0][1], out[1][1]])
		if i % 40 == 0: await physics_frame
	check(bad == 0 and reread == 0, "the way-search: 240 searches (%d with no way, %d over 20 points, %d cells looked at), %d differ; ground read by the first %d, by the second %d" % [empty, long, expanded, bad, read_first, reread])
	# A deadline already past: both stop at the same cell and say so. (Over ground already read: a search out of time
	# also stops after reading new ground, so the two only start alike when neither has any to read.)
	var bad2 := 0
	for i in 20:
		var from: Vector3 = _spot(rng.randf_range(-50, 50), rng.randf_range(-50, 50))
		var to: Vector3 = _spot(rng.randf_range(-50, 50), rng.randf_range(-50, 50))
		if not from.is_finite() or not to.is_finite(): continue
		HN.use(false)
		nav.search_deadline = 0
		nav._search(from, to, nav.EXPAND)
		var out := []
		for side in 2:
			HN.use(side == 1)
			nav.search_aborted = false
			nav.search_deadline = 1
			var way: PackedVector3Array = nav._search(from, to, nav.EXPAND)
			out.append([way, nav.last_expanded, nav.search_aborted])
			nav.search_deadline = 0
			nav.search_aborted = false
		if out[0] != out[1]: bad2 += 1
	check(bad2 == 0, "the way-search out of time: the same cell, the same answer (%d differ)" % bad2)
	# The whole way, legs along the waypoints and all.
	var bad3 := 0
	var routed := 0
	for i in 40:
		var from: Vector3 = _spot(rng.randf_range(-90, 90), rng.randf_range(-90, 90))
		var to: Vector3 = _spot(rng.randf_range(-20, 20), rng.randf_range(-20, 20))
		if not from.is_finite() or not to.is_finite(): continue
		var r0: int = nav.routed
		HN.use(false)
		var g: PackedVector3Array = nav.path(from, to)
		HN.use(true)
		var c: PackedVector3Array = nav.path(from, to)
		if nav.routed > r0: routed += 1
		if g != c: bad3 += 1
	HN.use(true)
	check(bad3 == 0, "the whole way (path, %d along the waypoints): %d differ" % [routed, bad3])
	# What a search costs each way over ground already read (the first search of each pair reads it, untimed).
	for i in 60:
		var from: Vector3 = _spot(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		var to: Vector3 = _spot(rng.randf_range(-40, 40), rng.randf_range(-40, 40))
		if not from.is_finite() or not to.is_finite(): continue
		HN.use(false)
		nav.search_deadline = 0
		nav._search(from, to, nav.EXPAND)
		for side in 2:
			HN.use(side == 1)
			var t0 := Time.get_ticks_usec()
			nav._search(from, to, nav.EXPAND)
			_time("way-search", side == 1, Time.get_ticks_usec() - t0, 1)
	HN.use(true)

# ---------------------------------------------------------------- a real night

func _base_hp() -> float:
	var hp := 0.0
	for p: Dictionary in (sv.structures.pieces as Dictionary).values(): hp += float(p.get("hp", 0.0))
	return hp

## Night 10's siege, the squad harmless: the questions the game asks, from where the infected stand, while they break in.
func _siege(secs: float) -> void:
	HN.use(true)
	var nav = sv.nav
	var df = sv.defences
	var st = sv.structures
	sv.survive_debug(1, "wave 10")
	await create_timer(float(sv.TUNE.dusk_secs) + 1.0).timeout
	sv.stress = 40
	sv._batch_every = .8
	sv._batch_size = maxi(sv._batch_size, 6)
	var hp0 := _base_hp()
	var pieces0: int = st.count()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4004
	var n := {"frames": 0, "most": 0, "lure": 0, "drawn": 0, "search": 0, "cells": 0, "field": 0, "reached": 0, "edges": 0}
	var bad := {"lure": 0, "search": 0, "field": 0, "edges": 0}
	var turn := 0
	var until := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < until:
		await physics_frame
		n.frames += 1
		var living: Array = []
		for z in sv.enemies.values():
			if is_instance_valid(z) and not z.dead: living.append(z)
		n.most = maxi(n.most, living.size())
		for q in mini(4, living.size()):
			var z = living[(turn + q) % living.size()]
			var at: Vector3 = z.global_position
			HN.use(false)
			var lg: Array = df.lure_near(z.position, sv.LURE_R)
			HN.use(true)
			var lc: Array = df.lure_near(z.position, sv.LURE_R)
			n.lure += 1
			if not lg.is_empty(): n.drawn += 1
			if lg != lc: bad.lure += 1
			var to: Vector3 = z.goal if z.goal != Vector3.ZERO else sv.origin
			var out := []
			for side in 2:
				HN.use(side == 1)
				nav.search_deadline = 0
				nav.search_aborted = false
				out.append([nav._search(at, to, nav.EXPAND), nav.last_expanded])
			HN.use(true)
			n.search += 1
			n.cells += int(out[0][1])
			if out[0] != out[1]:
				bad.search += 1
				if bad.search < 4: print("NATIVE_SAME siege search %s -> %s: %d/%d points" % [at, to, out[0][0].size(), out[1][0].size()])
		turn += 4
		# Blows on the base through the game's own damage (the siege takes longer than this to reach the walls): three
		# pieces a third of their health down every 3 s, so pieces wear, change state and break mid-night.
		if n.frames % 180 == 90:
			var ids: Array = (st.pieces as Dictionary).keys()
			for w in mini(3, ids.size()):
				var id = ids[rng.randi() % ids.size()]
				if st.pieces.has(id): sv.damage_piece(int(id), st.max_hp_of(st.pieces[id]) * .35)
		if n.frames % 20 == 0 and not st.field_running():
			var targets: Array = []
			for id: int in session.team:
				if int(session.team[id].hp) > 0: targets.append(session.team[id].pos)
			var keep_ready = st.field_ready
			var keep_edges: Dictionary = (st._f_edges as Dictionary).duplicate()
			HN.use(false)
			var g := _field_of(targets)
			HN.use(true)
			var c := _field_of(targets)
			st.field_ready = keep_ready
			st._f_edges = keep_edges
			n.field += 1
			var fg: PackedFloat32Array = g[0]
			for v in fg:
				if not is_inf(v): n.reached += 1
			if fg != (c[0] as PackedFloat32Array) or g[1] != c[1]: bad.field += 1
		if n.frames % 60 == 0:
			var e := _edge_pass()
			n.edges += int(e[0])
			bad.edges += int(e[2])
	HN.use(true)
	var broke := 100.0 * (1.0 - _base_hp() / maxf(hp0, 1.0))
	print("NATIVE_SAME siege: %d frames, up to %d infected, the base %.0f%% worn down in it, %d of %d pieces broken" % [n.frames, n.most, broke, pieces0 - st.count(), pieces0])
	check(bad.lure == 0, "a real night, the lure: %d asked, %d drawn to a lamp, %d differ" % [n.lure, n.drawn, bad.lure])
	check(bad.search == 0 and n.search > 0, "a real night, the way-search: %d searches, %d cells looked at, %d differ" % [n.search, n.cells, bad.search])
	check(bad.field == 0 and n.field > 0, "a real night, the way-in field: %d fields, %d cells reached, %d differ" % [n.field, n.reached, bad.field])
	check(bad.edges == 0 and n.edges > 0, "a real night, edge costs: %d asked, %d differ" % [n.edges, bad.edges])
