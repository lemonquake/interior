extends SceneTree
## 0.73: the Rip Room end to end on a host with one squad AI (scripts/coop/riproom.gd, rip_world.gd):
##   godot --headless --fixed-fps 60 --path game --script res://tests/riproom_check.gd
## The board at Doctor Louie's door loads it (the hospital put away); the echo on the sound buses; each floor walked
## and climbed from its door to its way out by the player's own climbing code (a flood over the floor, climbs and
## vaults included: `reach`); the runners of the yellow rooms (far off, fast, light blows); the key; the hallway's
## doors (a wrong one, the right one); every shutter and what it put away; the ballroom's runners; the one standing
## still in the pastel rooms and the changing rooms; the atrium's doors; the door at the top: WON.
## Prints INTERIOR_RIPROOM ok|FAIL.
var game
var session
var m
var rr
var failed := []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("RIP CHECK ", label, " ", ok)

func frames(count: int) -> void:
	for i in count: await physics_frame

func at(l: Vector3) -> Vector3: return rr.world(rr.RO + l)
func here() -> Vector3: return rr.local(game.player.global_position) - rr.RO

func tp(l: Vector3, yaw := PI) -> void:
	session.debug_move_one(1, at(l), yaw)
	if session.bots != null:
		for id: int in session.bots.bots: session.bots.bots[id].body.global_position = at(l + Vector3(.8, .3, -.6))
	await frames(12)

func _echo_on() -> bool:
	var i := AudioServer.get_bus_index("Guns")
	if i < 0: return false
	for k in AudioServer.get_bus_effect_count(i):
		if AudioServer.get_bus_effect(i, k).resource_name == "rip_echo": return true
	return false

var _ring_state := ""
func _ring_ok() -> bool:
	var ring = rr.streamer
	if ring == null or ring.cells.is_empty():
		_ring_state = "no ring"
		return false
	var eye: Vector3 = ring.eye
	var near_in := 0
	var far_out := 0
	var wrong := 0
	# (0.81: each cell's own reach, by the size of what is in it; out is out of the renderer's lists, not off the layers.)
	for cell: Dictionary in ring.cells:
		var box: AABB = cell.box
		var d := (eye.clamp(box.position, box.end) - eye).length()
		var reach: float = ring.reach_of(cell)
		if d < reach:
			if bool(cell.inside): near_in += 1
			else: wrong += 1
		elif d > reach + ring.MARGIN:
			if not bool(cell.inside): far_out += 1
			else: wrong += 1
	_ring_state = "%d items, %d cells: %d near in, %d far out, %d wrong, radius %.0f" % [ring.items, ring.cells.size(), near_in, far_out, wrong, ring.radius]
	return wrong == 0 and near_in > 0 and far_out > 0

func _runners() -> Array:
	var out: Array = []
	for z in m.enemies.values():
		if is_instance_valid(z) and z.hp > 0 and int(z.get_meta("kind", -1)) >= m.RUNNER_FIRST and int(z.get_meta("kind", -1)) < m.RUNNER_FIRST + 5: out.append(z)
	return out

# ---------------------------------------------------------------- the reach flood (the player's own climbing)

const CELL := .7
var stand := CapsuleShape3D.new()
var space: PhysicsDirectSpaceState3D

func _solid(hit: Dictionary) -> bool:
	var body: Object = hit.get("collider")
	return body != null and not (body is RigidBody3D) and not (body is CharacterBody3D)

func _floor(p: Vector3, up: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * (up + .05), p + Vector3.DOWN * 1.4, 2)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or not _solid(hit) or (hit.normal as Vector3).y < .6: return NAN
	return (hit.position as Vector3).y

func _fits(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = stand
	q.collision_mask = 2
	q.margin = .02
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (.22 + stand.height * .5))
	for hit in space.intersect_shape(q, 8):
		if _solid(hit): return false
	return true

## Can the squad get from `start` to within `r` of `goal` (rip-local), on foot, up stairs and by every climb and
## vault the player's code allows from where it stands (no jumps)? x/z bounds keep the flood to one floor.
var dbg := AABB()
func reach(start: Vector3, goal: Vector3, r: float, lo: Vector2, hi: Vector2) -> bool:
	space = game.player.get_world_3d().direct_space_state
	stand.radius = .26
	stand.height = 1.5
	var player = game.player
	player.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var seen := {}
	var queue: Array = [at(start)]
	var gw := at(goal)
	var best := INF
	var best_at := Vector3.ZERO
	var top := -INF
	var top_at := Vector3.ZERO
	var climbs := 0
	var t0 := Time.get_ticks_msec()
	while not queue.is_empty():
		var p: Vector3 = queue.pop_back()
		var l: Vector3 = rr.local(p) - rr.RO
		if l.x < lo.x or l.x > hi.x or l.z < lo.y or l.z > hi.y: continue
		var key := Vector3i(roundi(l.x / CELL), roundi(l.z / CELL), roundi(l.y * 2.0))
		if seen.has(key): continue
		seen[key] = true
		if not _fits(p):
			if dbg.has_point(l): print("RIP DBG nofit ", l.snapped(Vector3.ONE * .01))
			continue
		if dbg.has_point(l): print("RIP DBG at ", l.snapped(Vector3.ONE * .01))
		if p.distance_to(gw) < best:
			best = p.distance_to(gw)
			best_at = l
		if l.y > top:
			top = l.y
			top_at = l
		if p.distance_to(gw) < r:
			player.process_mode = Node.PROCESS_MODE_INHERIT
			print("RIP REACH %s -> %s in %d states (%d climbs, %d ms)" % [str(start), str(goal), seen.size(), climbs, Time.get_ticks_msec() - t0])
			return true
		var blocked := false
		for off: Vector3 in [Vector3(CELL, 0, 0), Vector3(-CELL, 0, 0), Vector3(0, 0, CELL), Vector3(0, 0, -CELL)]:
			var fy := _floor(p + off, .45)
			if is_nan(fy) or fy - p.y > .45 or p.y - fy > 1.25:
				blocked = true
				continue
			var n := Vector3(p.x + off.x, fy, p.z + off.z)
			# Nothing thin between (a rail, a wall's edge), and room to stand there.
			if not _fits(n) or not _fits(p.lerp(n, .5) + Vector3.UP * maxf(0.0, fy - p.y)):
				blocked = true
				continue
			queue.append(n)
		if blocked:
			for turn in 8:
				# (Walked up to whatever is in front first, as a player does before the hands go up.)
				var b := Basis(Vector3.UP, TAU * turn / 8.0)
				var fwd := -b.z
				var from := p
				for k in 5:
					var nx := p + fwd * (.15 * (k + 1))
					if not _fits(nx) or is_nan(_floor(nx, .3)): break
					from = nx
				player.global_transform = Transform3D(b, from)
				player.force_update_transform()
				player.mantling = false
				if not player._try_mantle(true): continue
				var to: Vector3 = player._mantle.to
				if dbg.has_point(l): print("RIP DBG climb ", (rr.local(from) - rr.RO).snapped(Vector3.ONE * .01), " -> ", (rr.local(to) - rr.RO).snapped(Vector3.ONE * .01))
				player.mantling = false
				player.crouching = false
				player._capsule.height = InteriorPlayer.STANDING_HEIGHT
				player._collision.position.y = InteriorPlayer.STANDING_HEIGHT * .5
				climbs += 1
				queue.append(to)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	print("RIP REACH %s -> %s FAILED: %d states, nearest %.1f m at %s, highest %s (%d climbs)" % [str(start), str(goal), seen.size(), best, str(best_at.snapped(Vector3.ONE * .1)), str(top_at.snapped(Vector3.ONE * .1)), climbs])
	return false

# ---------------------------------------------------------------- the run

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	session.host()
	session.add_bot()
	session.start_game()
	await frames(30)
	m = session.mission
	session.harmless = true
	if "--reach" in OS.get_cmdline_user_args():
		print("RIP > ", m.debug_command(1, "jump riproom"))
		for i in 3000:
			if session._chapter_screen == null or not session._chapter_screen.visible: break
			await frames(1)
		rr = m.riproom
		await frames(30)
		await reach(rr.SPAWN, Vector3(0, rr.GAL_Y, 59.4), 1.2, Vector2(-30, -12), Vector2(30, 60.2))
		await reach(Vector3(0, rr.B2, rr.F2_Z0 + 2.0), rr.KEY_AT - Vector3(0, .8, -1.2), 1.4, Vector2(-32, 90), Vector2(32, 158.4))
		await reach(Vector3(0, rr.B2, rr.F2_Z0 + 2.0), Vector3(0, rr.L[4], 156.4), 1.2, Vector2(-32, 90), Vector2(32, 158.4))
		await reach(Vector3(0, rr.B3, rr.F3_Z0 + 2.0), Vector3(0, rr.MEZ, rr.F3_Z1 - .6), 1.2, Vector2(-30, 188), Vector2(30, 248.2))
		await reach(Vector3(0, rr.B4, rr.F4_Z0 + 2.0), Vector3(10, rr.UP4, rr.F4_Z1 - .6), 1.2, Vector2(-26, 272), Vector2(20, 336.2))
		dbg = AABB(Vector3(4.0, 103.5, 372.0), Vector3(4.0, 6.0, 7.0))
		await reach(Vector3(10, rr.B5, rr.F5_Z0 + 2.0), rr.END_DOOR + Vector3(0, 0, -1.2), 1.2, Vector2(-12, 354), Vector2(12, 398))
		quit(0)
		return
	# Doctor Louie's door open on the hospital's roof: his last words, the board, the Rip Room loading behind it.
	print("RIP > ", m.debug_command(1, "jump ripdoor"))
	for i in 2400:
		if session._chapter_screen == null or not session._chapter_screen.visible: break
		await frames(1)
	await frames(30)
	for i in 1200:
		m.interact(1, "hosp_listen")
		if bool(m.flags.get("rip_out", false)): break
		await frames(4)
	check(bool(m.flags.get("rip_out", false)) and bool(m.flags.get("board", false)), "Doctor Louie's door: the board up (stage %d)" % m.stage)
	var t0 := Time.get_ticks_msec()
	for i in 3000:
		if session._load_done: break
		await frames(1)
	check(session._load_done and m.riproom != null, "the board loaded the Rip Room (%d ms)" % (Time.get_ticks_msec() - t0))
	check(m.hospital == null or not m.hospital.visible, "the hospital put away")
	session._board_ready()
	await frames(30)
	rr = m.riproom
	check(m.stage == m.RIPROOM, "READY: into the Rip Room (stage %d)" % m.stage)
	check(here().distance_to(rr.SPAWN) < 4.0, "in the vestibule (%s)" % str(here().snapped(Vector3.ONE * .1)))
	await frames(10)
	check(_echo_on(), "the echo is on the sound buses")
	check(m.objective().begins_with("Climb your way up"), "objective: %s" % m.objective())
	check(_runners().is_empty(), "no infected in the first room")
	# 0.77: the stream ring: what is far from the camera is off the render layers, what is near drawn.
	await frames(maxi(60, rr.streamer.cells.size() / 24 * 3 + 20) if rr.streamer != null else 1)
	check(_ring_ok(), "the stream ring: far cells out, near cells in (%s)" % _ring_state)
	# Floor 1: from the vestibule to the gallery's door, climbing the stack.
	check(await reach(rr.SPAWN, Vector3(0, rr.GAL_Y, 59.4), 1.2, Vector2(-30, -12), Vector2(30, 60.2)), "the houses: up the stack to the gallery's door")
	# The first stair, walked for real to the yellow rooms.
	await tp(Vector3(0, rr.GAL_Y, 58.5), PI)
	game.player.rotation.y = PI
	Input.action_press("forward")
	for i in 1500:
		if here().z > rr.F2_Z0 + 2.0: break
		await frames(1)
	Input.action_release("forward")
	await frames(6)
	check(here().z > rr.F2_Z0 + 1.0 and absf(here().y - rr.B2) < .6, "up the first stair into the yellow rooms (%s)" % str(here().snapped(Vector3.ONE * .1)))
	await tp(Vector3(0, rr.B2, rr.F2_Z0 + 3.0))
	await frames(150)
	check(bool(m.flags.get("rip_f2", false)), "everyone in the yellow rooms")
	check(rr.R_F1 in rr.gone and rr.R_S1 in rr.gone and not (rr.seal_s1.get_meta("shape") as CollisionShape3D).disabled, "the shutter down, the houses put away")
	# The runners: far off, fast, coming.
	for i in 900:
		m.flush_later()
		if _runners().size() >= 4: break
		await frames(2)
	var rs := _runners()
	check(rs.size() >= 4, "runners in the yellow rooms (%d)" % rs.size())
	var far := INF
	for z in rs: far = minf(far, z.global_position.distance_to(game.player.global_position))
	check(far > 18.0, "they came from far off (nearest %.1f m)" % far)
	check(not rs.is_empty() and rs[0].speed > 4.2, "they run (%.1f m/s)" % (rs[0].speed if not rs.is_empty() else 0.0))
	var hunt := false
	for i in 240:
		await frames(2)
		for z in rs:
			if is_instance_valid(z) and not z.asleep and z.velocity.length() > 2.5: hunt = true
		if hunt: break
	check(hunt, "they hunt")
	# Every way in the yellow rooms: the key's cubicle and the hallway, from the door (climbs and stairs).
	check(await reach(Vector3(0, rr.B2, rr.F2_Z0 + 2.0), rr.KEY_AT - Vector3(0, .8, -1.2), 1.4, Vector2(-32, 90), Vector2(32, 158.4)), "the yellow rooms: to the key")
	check(await reach(Vector3(0, rr.B2, rr.F2_Z0 + 2.0), Vector3(0, rr.L[4], 156.4), 1.2, Vector2(-32, 90), Vector2(32, 158.4)), "the yellow rooms: up to the hallway of doors")
	# The key, the doors.
	await tp(rr.KEY_AT + Vector3(.2, -.8, 1.4), PI * .0)
	check(m.candidate(1) == "rip_key", "E at the key: %s" % m.candidate(1))
	m.interact(1, "rip_key")
	await frames(10)
	check(bool(m.flags.get("rip_key", false)) and not rr.key_node.visible, "the key taken")
	var wrong: int = (int(rr.right_door) + 3) % int(rr.DOORS)
	await tp(Vector3(float(rr.door_x[wrong]), rr.L[4], rr.HALL_Z1 - .8), PI)
	check(m.candidate(1) == "rip_door_%d" % wrong and m.prompt_for("rip_door_%d" % wrong).ends_with("Try the key"), "a wrong door: %s / %s" % [m.candidate(1), m.prompt_for(m.candidate(1))])
	m.interact(1, "rip_door_%d" % wrong)
	await frames(10)
	check(not bool(m.flags.get("rip_door", false)) and m.prompt_for("rip_door_%d" % wrong) == "Not this one.", "it does not open: %s" % m.prompt_for("rip_door_%d" % wrong))
	await tp(Vector3(float(rr.door_x[rr.right_door]), rr.L[4], rr.HALL_Z1 - .8), PI)
	m.interact(1, "rip_door_%d" % rr.right_door)
	await frames(120)
	check(bool(m.flags.get("rip_door", false)) and absf(rr.right_leaf.rotation.y) > 1.5, "the right door (%d) opens" % rr.right_door)
	check(await reach(Vector3(float(rr.door_x[rr.right_door]), rr.L[4], rr.HALL_Z1 - .8), Vector3(0, rr.B3, rr.F3_Z0 + 1.5), 1.2, Vector2(-41, 154), Vector2(41, 190)), "through the right door and up the second stair")
	# Floor 3.
	await tp(Vector3(0, rr.B3, rr.F3_Z0 + 3.0))
	await frames(150)
	check(bool(m.flags.get("rip_f3", false)) and rr.R_F2 in rr.gone, "the ballroom: the shutter down, the yellow rooms put away")
	check(await reach(Vector3(0, rr.B3, rr.F3_Z0 + 2.0), Vector3(0, rr.MEZ, rr.F3_Z1 - .6), 1.2, Vector2(-30, 188), Vector2(30, 248.2)), "the ballroom: up the terraces and the furniture to the gallery's door")
	await tp(Vector3(-20, rr.T3[1], 210.0))
	await frames(30)
	m.flush_later()
	await frames(10)
	check(bool(m.flags.get("rip_ball", false)) and _runners().size() >= 4, "out of the curtains (%d)" % _runners().size())
	# Floor 4.
	await tp(Vector3(0, rr.B4, rr.F4_Z0 + 3.0))
	await frames(150)
	check(bool(m.flags.get("rip_f4", false)) and rr.R_F3 in rr.gone and rr._watcher != null, "the pastel rooms: the shutter down, the ballroom put away, one standing still")
	check(rr._watcher != null and is_instance_valid(rr._watcher) and rr._watcher.asleep, "it stands still")
	check(await reach(Vector3(0, rr.B4, rr.F4_Z0 + 2.0), Vector3(10, rr.UP4, rr.F4_Z1 - .6), 1.2, Vector2(-26, 272), Vector2(20, 336.2)), "the pastel rooms: up the diving tower to the landing's door")
	await tp(rr.watcher_at + Vector3(-5.0, 0, -2.0), PI * .5)
	await frames(40)
	m.flush_later()
	await frames(30)
	check(bool(m.flags.get("rip_watch", false)) and bool(m.flags.get("rip_burst_0", false)), "it moves; the changing rooms burst open")
	# Floor 5.
	await tp(Vector3(10, rr.B5, rr.F5_Z0 + 3.0))
	await frames(150)
	check(bool(m.flags.get("rip_f5", false)) and rr.R_F4 in rr.gone, "the atrium: the shutter down, the pastel rooms put away")
	check(await reach(Vector3(10, rr.B5, rr.F5_Z0 + 2.0), rr.END_DOOR + Vector3(0, 0, -1.2), 1.2, Vector2(-12, 354), Vector2(12, 398)), "the atrium: storey by storey to the door at the top")
	await tp(Vector3(0, rr.LV[1], 370.0))
	await frames(20)
	check(bool(m.flags.get("rip_burst_2", false)), "the first storey's doors burst open")
	# The top.
	await tp(rr.END_DOOR + Vector3(-1.0, 0, -1.4))
	await frames(240)
	check(m.stage == m.WON, "everyone at the door at the top: as far as it goes for now (stage %d)" % m.stage)
	print("INTERIOR_RIPROOM %s (%d checks) %s" % ["ok" if failed.is_empty() else "FAIL", checks, str(failed)])
	quit(0 if failed.is_empty() else 1)
