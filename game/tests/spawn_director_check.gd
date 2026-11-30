extends SceneTree
## 0.75: where the infected come from (scripts/coop/spawn_director.gd), on a host:
##   godot --headless --fixed-fps 60 --path game --script res://tests/spawn_director_check.gd -- --spawn-audit [--place=outerplaza]
## An awake one asked for in plain view, 7 m ahead: held, then out of a hidden spawn point at least 12 m away that
## nobody sees. One meant to sleep there: held while the player looks, out on its own spot once they look away. One
## asked for out of sight and far: out at once. Waves (`spawn_near`) from every facing: never seen coming, never near,
## always on the waypoint graph joined to the player; how long a placement takes. With --spawn-audit every infected
## that comes into the world on the way is watched (INTERIOR_SPAWN_VIOLATION). Prints INTERIOR_SPAWNS ok|FAIL.
var game
var session
var m
var d
var failed := []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SPAWN CHECK ", label, " ", ok)

func frames(count: int) -> void:
	for i in count: await physics_frame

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
	d.drop_all()
	for k in m.enemies.keys():
		if is_instance_valid(m.enemies[k]) and not m.enemies[k].has_meta("boss"): m.enemies[k].queue_free()
		m.enemies.erase(k)
	await frames(2)

func me() -> Vector3: return session.team[1].pos

func face(yaw: float) -> void:
	game.player.rotation.y = yaw
	game.player._look_pitch = 0.0
	session.team[1].yaw = yaw
	session.team[1].pitch = 0.0
	await frames(4)

## A spot `dist` m out that the player, turned toward it, sees: [spot, yaw] (or empty).
func open_view(dist: float) -> Array:
	for k in 16:
		var yaw := k * TAU / 16.0
		var dir := Vector3(-sin(yaw), 0, -cos(yaw))
		var spot: Vector3 = m.ground(me() + dir * dist + Vector3.UP * .6)
		if not spot.is_finite(): continue
		await face(yaw)
		if d.seen(spot): return [spot, yaw]
	return []

func wait_out(z, limit: int) -> bool:
	for i in limit:
		if m.enemies.has(z.key): return true
		await frames(1)
	return m.enemies.has(z.key)

func run() -> void:
	var place := "outerplaza"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--place="): place = a.trim_prefix("--place=")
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
	d = m.director
	print("SPAWN > ", m.debug_command(1, "jump " + place))
	await settle()
	session.harmless = true
	m.harmless = true
	check(d != null and d.guard, "the director is there and on")
	# The graph round the player filled in first (the spawn points are its nodes).
	for i in 900:
		if m.nav.waypoints != null and m.nav.waypoints.pending() == 0 and m.nav.waypoints.nodes.size() > 300: break
		await frames(1)
	print("SPAWN graph nodes %d" % (m.nav.waypoints.nodes.size() if m.nav.waypoints != null else 0))
	var g = m.nav.waypoints
	var start: int = g.nearest(me(), 3)
	var walk: Array = d._walk(me(), 46.0)
	var reach := 0.0
	for e: Array in walk: reach = maxf(reach, float(e[1]))
	print("SPAWN graph: pending %d, links %d, start node %d (%s, %d links), player at %s, walk %d nodes out to %.1f m, joined %d" % [g.pending(), g.links, start,
		str(g.nodes[start][0]) if start >= 0 else "-", (g.nodes[start][2] as PackedInt32Array).size() if start >= 0 else -1, str(me()), walk.size(), reach, g.joined(me()).size()])
	await clear()
	# --- Awake, in plain view 7 m ahead: held, then out where nobody sees, 12 m or more away.
	var v: Array = await open_view(7.0)
	check(not v.is_empty(), "an open view 7 m out found")
	if not v.is_empty():
		var z = m.spawn(v[0], false)
		check(z != null and not m.enemies.has(z.key) and d.held.has(z.key), "an awake one asked for in plain view is held")
		var out: bool = await wait_out(z, 120)
		check(out, "it comes out within 2 s (held %d)" % d.held.size())
		if out:
			var at: Vector3 = z.global_position
			var far := Vector2(at.x - me().x, at.z - me().z).length()
			check(far >= d.NEAR_AWAKE - .2, "out %.1f m away (12 or more)" % far)
			check(not d.seen(at), "out where the player does not see it")
			check(z.visible and z.process_mode == Node.PROCESS_MODE_INHERIT, "drawn and moving once out")
	await clear()
	# --- Meant to sleep in plain view 9 m out: held while looked at; out on its own spot once the player looks away.
	v = await open_view(9.0)
	if not v.is_empty():
		var z = m.spawn(v[0], true)
		check(z != null and d.held.has(z.key), "a sleeper asked for in plain view is held")
		await frames(60)
		check(d.held.has(z.key), "still held while the player looks (1 s)")
		await face(float(v[1]) + PI)
		var out: bool = await wait_out(z, 60)
		check(out and z.global_position.distance_to(v[0]) < .2, "out on its own spot once they look away (%s)" % str(z.global_position.distance_to(v[0]) if out else -1.0))
	await clear()
	# The graph out to the waves' distances (in play it grows as the squad walks; here the jump just put them down).
	var out_to := 0.0
	for i in 2400:
		out_to = 0.0
		for e: Array in d._walk(me(), d.RING_MAX): out_to = maxf(out_to, float(e[1]))
		if out_to > 30.0: break
		await frames(1)
	var roomy: bool = out_to > d.RING_MIN + 6.0
	print("SPAWN graph walks out to %.1f m from the player%s" % [out_to, "" if roomy else " (a small closed area: placements fall back to samples)"])
	# --- Out of sight and far: out at once.
	var hidden := Vector3.INF
	for e: Array in d._walk(me(), 40.0):
		var p: Vector3 = m.nav.waypoints.nodes[e[0]][0]
		if float(e[1]) > 20.0 and not d.seen(p) and not d.near(p, d.NEAR_AWAKE):
			hidden = m.ground(p + Vector3.UP * .4)
			if hidden.is_finite(): break
	if roomy: check(hidden.is_finite(), "a hidden node 20+ m away found")
	if hidden.is_finite():
		var z = m.spawn(hidden, false)
		check(z != null and m.enemies.has(z.key), "one asked for out of sight and far is out at once")
	await clear()
	# --- Waves from every facing.
	var placed := 0
	var worst := 0
	var bad := 0
	var off_graph := 0
	var joined := {}
	for id in m.nav.waypoints.joined(me()): joined[id] = true
	for k in 24:
		await face(k * TAU / 24.0 + randf() * .3)
		var before: Array = m.enemies.keys()
		# (The placement alone timed: making a figure is its model and ragdoll, the first of a kind a load.)
		var t0 := Time.get_ticks_usec()
		d.place_for(session.team[1])
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		var ok: bool = m.spawn_near(session.team[1])
		if not ok: continue
		for key in m.enemies.keys():
			if key in before: continue
			placed += 1
			var at: Vector3 = m.enemies[key].global_position
			if d.seen(at) or d.near(at, d.NEAR_AWAKE): bad += 1
			var node: int = m.nav.waypoints.nearest(at, 2)
			if node < 0 or not joined.has(node): off_graph += 1
		if m.enemies.size() > 14: await clear()
	print("SPAWN waves placed %d, seen/near %d, off the graph %d, worst placement %d us" % [placed, bad, off_graph, worst])
	check(placed >= 16, "waves found hidden spawn points (%d of 24)" % placed)
	check(bad == 0, "no wave's infected seen or near as it came (%d)" % bad)
	if roomy: check(off_graph == 0, "every one on the graph joined to the player (%d off)" % off_graph)
	check(worst < 4000, "a placement takes under 4 ms (%d us)" % worst)
	print("SPAWN ", d.report())
	if d.audit:
		print("SPAWN audit: %d looked at, %d violations" % [d.audited, d.violations])
		check(d.violations == 0, "the audit saw none come in view or near (%d)" % d.violations)
	print("INTERIOR_SPAWNS %s (%d checks%s)" % ["ok" if failed.is_empty() else "FAIL", checks, "" if failed.is_empty() else ", failed: " + str(failed)])
	quit(0 if failed.is_empty() else 1)
