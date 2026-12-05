extends SceneTree
## Survive the Night (0.87): building, as the owner asked for it (host alone, harmless; rendered for the pictures).
##   godot --path game --script res://tests/survive_build.gd -- --out=<dir>
## 1. Floors: one on the ground stands clear of it, a raised one a hair over the walls under it (0.86 drew its boards
##    in the same plane as the ground and the walls' tops: the Z flicker).
## 2. The new walls (log palisade, stone, iron, sandbags): placed, their health, the palisade not climbed, sandbags
##    stepped over; one wall upgraded to another in place, the old one back in the pieces.
## 3. Taking pieces down: back in the pieces when whole enough, not when nearly through, and what it held up with it.
## 4. Stairs: set against a wall three high they reach its top (three pieces); aimed at, a level taller; up to fifteen
##    levels and no more; walked up on the keys to the top of a two-level tower and a one-level flight.
## 5. Ladders: against a wall two high, two pieces, climbed on the keys to its top (held there with no floor beyond),
##    and onto a floor beyond when there is one; extended to fifteen.
## 6. Less grind: materials walked over are taken; crafting takes what the crafter carries; five at a go.
## 7. Dawn: the report reaches the HUD and the night's materials are in the Materializer. Pings. Floodlights at night.
## 8. (0.92) Sturdier walls take longer; an iron wall the infected cannot break (it rings); a blow jolts a wall and
##    throws off what it is made of; a broken one falls with debris and dust; a new one pops up. A stair tower walled in
##    on all four sides is still walked to its top. Floodlights: real spot lights, switched off and on, an infected
##    drawn to where one shines until it is hit.
var game
var session
var sv
var st
var out := "user://survive_build"
var failed: Array = []
var checks := 0
var shots := true

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SURVIVE BUILD CHECK %s %s" % [label, ok])

func frames(n: int) -> void:
	for i in n: await physics_frame

func shot(label: String) -> void:
	if not shots: return
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_jpg(out.path_join(label + ".jpg"), .9)
	print("SURVIVE BUILD SHOT ", label)

func look(from: Vector3, at: Vector3) -> void:
	var p: InteriorPlayer = game.player
	p.global_position = from - Vector3.UP * 1.6
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	var to := at - from
	p.rotation.y = atan2(-to.x, -to.z)
	if p.camera != null:
		p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	session.team[1].pos = p.global_position

func stand(at: Vector3, yaw := 0.0) -> void:
	var p: InteriorPlayer = game.player
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.rotation.y = yaw
	if p.camera != null: p.camera.rotation.x = 0.0
	p.reset_physics_interpolation()
	session.team[1].pos = at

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
	await _floors()
	await _walls()
	await _removal()
	await _stairs()
	await _ladders()
	await _grind()
	await _realism()
	await _night_things()
	print("SURVIVE BUILD RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

## A clear row of cells on the ground, `n` long along +x from a spot `out_m` metres out at bearing `a` (no terrain, no
## cabin, no landmark in the way: every wall of it fits).
func clear_row(a: float, out_m: float, n: int, strict := false) -> Vector2i:
	for k in (120 if strict else 40):
		var at: Vector3 = sv.origin + Vector3(cos(a + k * .3), 0, sin(a + k * .3)) * (out_m + 3.0 * (k / 21))
		var c: Vector2i = st.cell_of(at)
		var ok := true
		for dx in range(-1, n + 1):
			for dz in range(-4 if strict else -2, 3):
				if st.why_not({"t": "wall", "i": c.x + dx, "j": c.y + dz, "l": 0, "r": 0}, -1, Vector3.INF, []) != "": ok = false
				# (0.92, `strict`: a walk) both edge directions and the approach in front: what earlier parts built stands.
				if strict and st.why_not({"t": "wall", "i": c.x + dx, "j": c.y + dz, "l": 0, "r": 1}, -1, Vector3.INF, []) != "": ok = false
				if st.why_not({"t": "floor", "i": c.x + dx, "j": c.y + dz, "l": 0, "r": 0}, -1, Vector3.INF, []) != "": ok = false
		if ok: return c
	return Vector2i(9999, 9999)

func give(t: String, n: int) -> void:
	sv.survive_debug(1, "walls %s %d me" % [t, n])

func near(c: Vector2i) -> void:
	session.team[1].pos = st.cell_centre(c.x, c.y, 0) + Vector3(0, .1, -4)

# ---------------------------------------------------------------- 1. floors

func _floors() -> void:
	var c := clear_row(.4, 20.0, 3)
	check(c.x < 9999, "a clear spot for the floors")
	near(c)
	give("floor", 4)
	give("support", 2)
	var f0 := {"t": "floor", "i": c.x, "j": c.y, "l": 0, "r": 0}
	check(sv.try_place(1, f0) == "", "a floor on the ground")
	await frames(2)
	var y0: float = st.transform_of(f0).origin.y - sv.origin.y
	check(absf(y0 - st.FLOOR_LIFT) < .001, "it stands %.2f m over the ground (its boards clear of it)" % y0)
	# Its top board's upper face is where the feet are: the collider's top.
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(st.cell_centre(c.x, c.y, 0) + Vector3(.3, 2.0, .2), st.cell_centre(c.x, c.y, 0) + Vector3(.3, -1.0, .2), 2))
	check(not hit.is_empty() and absf(float(hit.position.y) - sv.origin.y - st.FLOOR_LIFT) < .02, "its walking face is its drawn face (%.3f)" % (float(hit.position.y) - sv.origin.y if not hit.is_empty() else -1.0))
	# Raised: on a support, a hair over the tops of what is under it.
	var c2 := c + Vector2i(2, 0)
	check(sv.try_place(1, {"t": "support", "i": c2.x, "j": c2.y, "l": 0, "r": 0}) == "", "a support")
	var f1 := {"t": "floor", "i": c2.x, "j": c2.y, "l": 1, "r": 0}
	check(sv.try_place(1, f1) == "", "a raised floor on it")
	var y1: float = st.transform_of(f1).origin.y - sv.origin.y
	check(y1 > st.H + .005, "a raised floor's boards over the tops under it (%.3f over %.2f)" % [y1, st.H])
	await frames(3)
	look(st.cell_centre(c.x, c.y, 0) + Vector3(-1.2, 1.1, -2.6), st.cell_centre(c.x + 1, c.y, 0) + Vector3(0, 0, .4))
	await shot("01_floor_on_ground")

# ---------------------------------------------------------------- 2. the new walls, upgrades

func _walls() -> void:
	var c := clear_row(2.2, 22.0, 6)
	check(c.x < 9999, "a clear row for the walls")
	near(c + Vector2i(2, 0))
	var kinds := ["wall", "palisade", "stone", "iron", "sandbag", "reinforced"]
	for k in kinds: give(k, 3)
	for n in kinds.size():
		var w := {"t": kinds[n], "i": c.x + n, "j": c.y, "l": 0, "r": 0}
		session.team[1].pos = st.cell_centre(c.x + n, c.y, 0) + Vector3(0, .1, -4)
		var why: String = sv.try_place(1, w)
		check(why == "", "%s placed (%s)" % [kinds[n], why])
		var id: int = st.id_of(w)
		if id >= 0: check(is_equal_approx(float(st.pieces[id].hp), float(st.PIECES[kinds[n]].hp)), "%s at %d health" % [kinds[n], int(st.PIECES[kinds[n]].hp)])
	var pal: int = st.id_of({"t": "palisade", "i": c.x + 1, "j": c.y, "l": 0, "r": 0})
	var std: int = st.id_of({"t": "wall", "i": c.x, "j": c.y, "l": 0, "r": 0})
	check(pal >= 0 and not st.climbable(pal) and st.climbable(std), "the palisade is not climbed (a standard wall is)")
	check(st.edge_cost(Vector2i(c.x + 4, c.y - 1), Vector2i(c.x + 4, c.y)) < 4.0, "sandbags are stepped over (the way in goes over them)")
	check(st.edge_cost(Vector2i(c.x + 2, c.y - 1), Vector2i(c.x + 2, c.y)) > 40.0, "a stone wall has to be broken")
	await frames(3)
	look(st.cell_centre(c.x + 3, c.y, 0) + Vector3(0, 2.0, -9.5), st.cell_centre(c.x + 3, c.y, 0) + Vector3(0, .9, 0))
	await shot("02_new_walls")
	look(st.cell_centre(c.x + 3, c.y, 0) + Vector3(-2.0, 1.5, -4.0), st.cell_centre(c.x + 2, c.y, 0) + Vector3(0, 1.0, 0))
	await shot("02b_stone_iron_close")
	# Damage looks.
	var stone: int = st.id_of({"t": "stone", "i": c.x + 2, "j": c.y, "l": 0, "r": 0})
	var iron: int = st.id_of({"t": "iron", "i": c.x + 3, "j": c.y, "l": 0, "r": 0})
	for id in [pal, stone, iron]: sv.damage_piece(id, float(st.pieces[id].hp) * .75)
	await frames(3)
	look(st.cell_centre(c.x + 2, c.y, 0) + Vector3(0, 1.8, -7.5), st.cell_centre(c.x + 2, c.y, 0) + Vector3(0, .9, 0))
	await shot("03_walls_damaged")
	# Upgrade in place: a stone wall on the standard wall's edge, a wall stacked on it stays.
	var up_w := {"t": "wall", "i": c.x, "j": c.y, "l": 1, "r": 0}
	session.team[1].pos = st.cell_centre(c.x, c.y, 0) + Vector3(0, .1, -4)
	check(sv.try_place(1, up_w) == "", "a wall stacked on the standard wall")
	var walls_before := int(session.team[1].pieces.get("wall", 0))
	var stones_before := int(session.team[1].pieces.get("stone", 0))
	var swap := {"t": "stone", "i": c.x, "j": c.y, "l": 0, "r": 0}
	check(st.replace_target(swap) == std, "a stone wall aimed at the standard wall's edge would take its place")
	check(sv.try_place(1, swap) == "", "the standard wall upgraded to stone")
	await frames(2)
	check(st.piece_at(st.keys_of(swap)[0]).get("t", "") == "stone", "stone stands on the edge now")
	check(int(session.team[1].pieces.wall) == walls_before + 1 and int(session.team[1].pieces.stone) == stones_before - 1, "the standard wall back in the pieces, a stone wall used")
	check(st.tall_on_edge(0, c.x, c.y, 1), "the wall stacked on it still stands")
	var low := {"t": "sandbag", "i": c.x, "j": c.y, "l": 0, "r": 0}
	check(st.why_not(low, -1, Vector3.INF, []) == "Holds up what is above", "a low wall is not swapped in under a stacked one")

# ---------------------------------------------------------------- 3. taking pieces down

func _removal() -> void:
	var c := clear_row(3.6, 18.0, 3)
	check(c.x < 9999, "a clear spot to take pieces down")
	near(c)
	give("wall", 4)
	give("support", 1)
	give("floor", 2)
	var w := {"t": "wall", "i": c.x, "j": c.y, "l": 0, "r": 0}
	sv.try_place(1, w)
	var n0 := int(session.team[1].pieces.wall)
	var said: String = sv.try_remove(1, st.id_of(w))
	await frames(2)
	check(not st.edge_blocked(0, c.x, c.y, 0) and int(session.team[1].pieces.wall) == n0 + 1, "a wall taken down goes back in the pieces (%s)" % said)
	sv.try_place(1, w)
	var id: int = st.id_of(w)
	sv.damage_piece(id, float(st.pieces[id].hp) * .7)
	var n1 := int(session.team[1].pieces.wall)
	said = sv.try_remove(1, id)
	check(int(session.team[1].pieces.wall) == n1 and said.contains("too damaged"), "a wall nearly through is not kept (%s)" % said)
	var s := {"t": "support", "i": c.x + 1, "j": c.y, "l": 0, "r": 0}
	near(c + Vector2i(1, 0))
	var why_s: String = sv.try_place(1, s)
	var why_f: String = sv.try_place(1, {"t": "floor", "i": c.x + 1, "j": c.y, "l": 1, "r": 0})
	print("SURVIVE BUILD support: '%s' floor: '%s'" % [why_s, why_f])
	var floors := int(session.team[1].pieces.floor)
	said = sv.try_remove(1, st.id_of(s))
	await frames(2)
	check(not st.floor_at(c.x + 1, c.y, 1) and int(session.team[1].pieces.floor) == floors + 1, "what it held up comes down with it, and back (%s)" % said)
	# The HUD's way: the remove key held on a piece in build mode asks for it.
	sv.try_place(1, w)
	await frames(2)
	sv.hud._set_building(true)
	look(st.cell_centre(c.x, c.y, 0) + Vector3(0, 1.6, -3.2), st.transform_of(w).origin + Vector3.UP * 1.2)
	Input.action_press("build_remove")
	for i in 30: await process_frame
	await shot("04_take_down")
	for i in 40: await process_frame
	Input.action_release("build_remove")
	await frames(3)
	check(not st.edge_blocked(0, c.x, c.y, 0), "held on it in build mode, it comes down")
	sv.hud._set_building(false)

# ---------------------------------------------------------------- 4. stairs

func _stairs() -> void:
	sv.inf_walls = false
	var c := clear_row(5.0, 20.0, 4)
	check(c.x < 9999, "a clear spot for the stairs")
	near(c)
	give("wall", 12)
	give("stairs", 6)
	# A wall three high along an edge.
	for l in 3: sv.try_place(1, {"t": "wall", "i": c.x, "j": c.y, "l": l, "r": 0})
	check(st.tall_on_edge(0, c.x, c.y, 2), "a wall three high")
	# Aimed at it from the -z side: stairs in the cell in front of it, rising to it, three levels, three pieces.
	var wall_mid: Vector3 = st.transform_of({"t": "wall", "i": c.x, "j": c.y, "l": 1, "r": 0}).origin + Vector3.UP * 1.2
	var eye := wall_mid + Vector3(0, 0, -4.0)
	var slot: Dictionary = st.slot_for("stairs", 0, wall_mid + Vector3(0, 0, -.1), st.piece_at(st._hk(0, c.x, c.y, 1, 0)), {}, eye, true)
	print("SURVIVE BUILD stairs slot ", slot)
	check(int(slot.get("h", 0)) == 3 and int(slot.l) == 0 and Vector2i(int(slot.i), int(slot.j)) == Vector2i(c.x, c.y - 1), "snapped to the wall: three levels from the ground, in front of it")
	check(st.cost_of(slot) == 3, "three stairs for three levels")
	var have := int(session.team[1].pieces.stairs)
	session.team[1].pos = st.cell_centre(c.x, c.y - 2, 0) + Vector3(0, .1, 0)
	check(sv.try_place(1, slot) == "", "the stair tower placed")
	await frames(3)
	check(int(session.team[1].pieces.stairs) == have - 3, "three stairs used")
	var sid: int = st.id_of(slot)
	check(sid >= 0 and st.levels_of(st.pieces[sid]) == 3, "one piece, three levels")
	look(st.cell_centre(c.x, c.y - 1, 0) + Vector3(-6.5, 5.0, -7.0), st.cell_centre(c.x, c.y - 1, 1))
	await shot("05_stairs_to_wall")
	# Aimed at the tower: a level taller (from beside it again: the picture moved the camera away).
	session.team[1].pos = st.cell_centre(c.x, c.y - 2, 0) + Vector3(0, .1, 0)
	var ext: Dictionary = st.slot_for("stairs", 0, st.cell_centre(c.x, c.y - 1, 2), st.pieces[sid], {}, eye, true)
	check(int(ext.get("h", 0)) == 4 and ext.has("ext") and st.cost_of(ext) == 1, "aimed at, it would be a level taller for one piece")
	check(sv.try_place(1, ext) == "", "made a level taller")
	await frames(2)
	sid = st.id_of(ext)
	check(sid >= 0 and int(st.pieces[sid].get("h", 1)) == 4 and not st.pieces[sid].has("ext"), "four levels now")
	# Up to fifteen, no more.
	sv.inf_walls = true
	var top: Dictionary = st.pieces[sid]
	var guard := 0
	while int(top.get("h", 1)) < st.MAX_LEVEL + 1 and guard < 20:
		guard += 1
		session.team[1].pos = st.cell_centre(c.x, c.y - 2, 0) + Vector3(0, .1, 0)
		var e2: Dictionary = st.slot_for("stairs", 0, Vector3.ZERO, top, {}, eye, true)
		var why: String = sv.try_place(1, e2)
		if why != "":
			print("SURVIVE BUILD extend refused at %d: %s" % [int(top.get("h", 1)), why])
			break
		await frames(1)
		top = st.pieces[st.id_of(e2)]
	check(int(top.get("h", 1)) == 15, "extended to fifteen levels (%d)" % int(top.get("h", 1)))
	var e3: Dictionary = st.slot_for("stairs", 0, Vector3.ZERO, top, {}, eye, true)
	check(st.why_not(e3, -1, Vector3.INF, []) == "As high as it goes", "not past fifteen")
	await frames(3)
	look(st.cell_centre(c.x, c.y - 1, 0) + Vector3(-16.0, 14.0, -22.0), st.cell_centre(c.x, c.y - 1, 6))
	await shot("06_stairs_fifteen")
	sv.try_remove(1, st.id_of(top))
	sv.inf_walls = false
	await frames(3)
	# Walked up on the keys: a two-level tower against a two-high wall.
	var c2 := clear_row(1.2, 26.0, 3, true)
	check(c2.x < 9999, "a clear spot for the walk")
	near(c2)
	for l in 2: sv.try_place(1, {"t": "wall", "i": c2.x, "j": c2.y, "l": l, "r": 0})
	var s2 := {"t": "stairs", "i": c2.x, "j": c2.y - 1, "l": 0, "r": 0}
	s2.h = st.auto_levels(s2)
	check(int(s2.h) == 2, "against a wall two high: two levels")
	session.team[1].pos = st.cell_centre(c2.x, c2.y - 2, 0) + Vector3(0, .1, 0)
	check(sv.try_place(1, s2) == "", "a two-level tower")
	await frames(3)
	var xf: Transform3D = st.transform_of(s2)
	var way: Array = [Vector3(-st.LANE_X, 0, -2.6), Vector3(-st.LANE_X, 0, -1.2), Vector3(-st.LANE_X, 1.2, 1.15), Vector3(st.LANE_X, 1.2, 1.15),
		Vector3(st.LANE_X, 2.4, -1.15), Vector3(-st.LANE_X, 2.4, -1.15), Vector3(-st.LANE_X, 4.8, 1.25)]
	var got := await walk(xf, way, 30.0)
	var feet: float = game.player.global_position.y - sv.origin.y
	print("SURVIVE BUILD walked the tower to %.2f m (top %.2f), reached %d of %d" % [feet, st.H * 2, got, way.size()])
	check(got == way.size() and absf(feet - st.H * 2) < .45, "walked up a two-level tower to its top (%.2f m)" % feet)
	await shot("07_on_top_of_the_tower")
	# And a one-level flight, the whole width.
	var s1 := {"t": "stairs", "i": c2.x + 1, "j": c2.y - 1, "l": 0, "r": 0, "h": 1}
	session.team[1].pos = st.cell_centre(c2.x + 1, c2.y - 2, 0) + Vector3(0, .1, 0)
	sv.try_place(1, {"t": "wall", "i": c2.x + 1, "j": c2.y, "l": 0, "r": 0})
	check(st.auto_levels(s1) == 1 and sv.try_place(1, s1) == "", "a flight to a wall one high")
	await frames(3)
	got = await walk(st.transform_of(s1), [Vector3(0, 0, -2.6), Vector3(0, 0, -1.4), Vector3(0, 2.4, 1.2)], 12.0)
	feet = game.player.global_position.y - sv.origin.y
	check(got == 3 and absf(feet - st.H) < .45, "walked up a one-level flight (%.2f m)" % feet)

# ---------------------------------------------------------------- 8. 0.92: sturdier, iron, struck, broken, put up

func _realism() -> void:
	var P: Dictionary = st.PIECES
	check(float(P.iron.hp) > float(P.stone.hp) and float(P.stone.hp) > float(P.reinforced.hp) and float(P.reinforced.hp) > float(P.palisade.hp) and float(P.palisade.hp) > float(P.wall.hp) and float(P.wall.hp) > float(P.half.hp),
		"0.92: the sturdier the wall, the more it takes (half %d, wall %d, palisade %d, reinforced %d, stone %d, iron %d)" % [int(P.half.hp), int(P.wall.hp), int(P.palisade.hp), int(P.reinforced.hp), int(P.stone.hp), int(P.iron.hp)])
	var iron_r: Array = []
	for r: Array in sv.RECIPES:
		if str(r[0]) == "iron": iron_r = r
	check(not iron_r.is_empty() and int((iron_r[2] as Dictionary).get("scrap", 0)) >= 12 and int((iron_r[2] as Dictionary).get("stone", 0)) > 0, "0.92: an iron wall is hard to make (%s)" % str(iron_r[2] if not iron_r.is_empty() else {}))
	var c := clear_row(.9, 30.0, 4)
	check(c.x < 9999, "a clear row for the blows")
	near(c)
	for k in ["wall", "iron", "stone"]: give(k, 3)
	var pops0: int = st.fx.pops
	var w := {"t": "wall", "i": c.x, "j": c.y, "l": 0, "r": 0}
	var fe := {"t": "iron", "i": c.x + 1, "j": c.y, "l": 0, "r": 0}
	var sw := {"t": "stone", "i": c.x + 2, "j": c.y, "l": 0, "r": 0}
	for q in [w, fe, sw]: check(sv.try_place(1, q) == "", "%s placed" % str(q.t))
	await frames(2)
	check(st.fx.pops >= pops0 + 3, "0.92: each pops up as it is built (%d)" % (st.fx.pops - pops0))
	look(st.cell_centre(c.x + 1, c.y, 0) + Vector3(-1.0, 1.7, -6.5), st.cell_centre(c.x + 1, c.y, 0) + Vector3(0, .8, 0))
	var wid: int = st.id_of(w)
	var iid: int = st.id_of(fe)
	var sid: int = st.id_of(sw)
	check(st.immune(iid) and not st.immune(wid) and not st.immune(sid), "only the iron wall holds against the infected")
	var from: Vector3 = st.transform_of(fe).origin + Vector3(0, 0, -1.3)
	var hp0 := float(st.pieces[iid].hp)
	var hits0: int = st.fx.hits
	for i in 40: sv.damage_piece(iid, 500.0, from, true)
	await frames(2)
	check(is_equal_approx(float(st.pieces[iid].hp), hp0), "0.92: forty heavy blows from the infected and the iron wall is whole (%.0f)" % float(st.pieces[iid].hp))
	check(st.fx.hits >= hits0 + 40, "each of them seen and heard (%d)" % (st.fx.hits - hits0))
	sv.damage_piece(iid, 120.0, from)
	check(float(st.pieces[iid].hp) < hp0, "a blast still dents it")
	# A blow: the wall jolts and settles.
	sv.damage_piece(wid, 8.0, st.transform_of(w).origin + Vector3(0, 0, -1.3), true)
	await process_frame
	await process_frame
	var moved := false
	for e: Array in st.instances_of(wid):
		if not (e[0] as MultiMesh).get_instance_transform(int(e[1])).is_equal_approx(e[2]): moved = true
	check(moved, "0.92: a blow jolts the wall")
	await shot("12_wall_struck")
	for i in 50: await process_frame
	var settled := true
	for e: Array in st.instances_of(wid):
		if not (e[0] as MultiMesh).get_instance_transform(int(e[1])).is_equal_approx(e[2]): settled = false
	check(settled, "and settles back")
	# Broken: it falls away from the blow, debris and dust.
	var falls0: int = st.fx.falls
	sv.damage_piece(sid, 99999.0, st.transform_of(sw).origin + Vector3(0, 0, -1.3), true)
	await frames(1)
	var debris := 0
	for k: String in st.fx._debris: debris += (st.fx._debris[k].live as Array).size()
	check(not st.pieces.has(sid) and st.fx.falls == falls0 + 1 and st.fx._falling.size() >= 1, "0.92: a broken wall is seen falling (%d)" % st.fx._falling.size())
	check(debris >= 6, "and throws out its stones (%d)" % debris)
	for i in 16: await process_frame
	await shot("13_wall_falling")
	for i in 45: await process_frame
	await shot("14_collapse_dust")
	for i in 400: await process_frame
	check(st.fx._falling.is_empty(), "the fallen wall gone into the ground after a while")
	for q in [w, fe]:
		var qid: int = st.id_of(q)
		if qid >= 0: sv.try_remove(1, qid)
	await _stairs_walled()

## 0.92: a three-level stair tower walled in on all four sides (open at its foot) walked to its top on the keys.
func _stairs_walled() -> void:
	var c := clear_row(2.9, 30.0, 3)
	check(c.x < 9999, "a clear spot for the walled-in tower")
	near(c)
	give("wall", 14)
	give("stairs", 4)
	var cx := c.x
	var cy := c.y - 1
	for l in 3: sv.try_place(1, {"t": "wall", "i": cx, "j": cy + 1, "l": l, "r": 0})
	var s3 := {"t": "stairs", "i": cx, "j": cy, "l": 0, "r": 0}
	s3.h = st.auto_levels(s3)
	check(int(s3.h) == 3, "against a wall three high: three levels (%d)" % int(s3.h))
	session.team[1].pos = st.cell_centre(cx, cy - 1, 0) + Vector3(0, .1, 0)
	check(sv.try_place(1, s3) == "", "the tower placed")
	var walls: Array = []
	for l in 3:
		walls.append({"t": "wall", "i": cx, "j": cy, "l": l, "r": 1})
		walls.append({"t": "wall", "i": cx + 1, "j": cy, "l": l, "r": 1})
	var placed := 0
	for q: Dictionary in walls:
		session.team[1].pos = st.cell_centre(cx, cy - 1, 0) + Vector3(0, .1, 0)
		var why: String = sv.try_place(1, q)
		if why == "": placed += 1
		else: print("SURVIVE BUILD walled tower: %s refused: %s" % [str(q), why])
	check(placed == walls.size(), "walled in on both sides, three high (%d of %d)" % [placed, walls.size()])
	await frames(3)
	var xf: Transform3D = st.transform_of(s3)
	var lx: float = st.LANE_X
	var way: Array = [Vector3(-lx, 0, -2.6), Vector3(-lx, 0, -1.2), Vector3(-lx, 1.2, 1.15), Vector3(lx, 1.2, 1.15),
		Vector3(lx, 2.4, -1.15), Vector3(-lx, 2.4, -1.15), Vector3(-lx, 3.6, 1.15), Vector3(lx, 3.6, 1.15),
		Vector3(lx, 4.8, -1.15), Vector3(-lx, 4.8, -1.15), Vector3(-lx, 7.2, 1.25)]
	var got := await walk(xf, way, 45.0)
	var feet: float = game.player.global_position.y - sv.origin.y
	print("SURVIVE BUILD walled tower walked to %.2f m (top %.2f), reached %d of %d" % [feet, st.H * 3, got, way.size()])
	check(got == way.size() and absf(feet - st.H * 3) < .45, "0.92: walked up a walled-in three-level tower to its top (%.2f m, %d of %d)" % [feet, got, way.size()])
	look(xf * Vector3(-lx, 6.0, -1.0), xf * Vector3(lx, 4.8, 1.2))
	await shot("15_walled_tower_inside")

## Walks the local player through `way` (points in the piece's space), facing each and holding forward. Returns how
## many it reached (within 0.4 m across, 0.8 m up or down).
func walk(xf: Transform3D, way: Array, seconds: float) -> int:
	var p: InteriorPlayer = game.player
	var start: Vector3 = xf * (way[0] as Vector3)
	stand(start + Vector3.UP * .05, 0.0)
	await frames(8)
	var reached := 1
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	Input.action_press("forward")
	while reached < way.size() and Time.get_ticks_msec() < until:
		var to: Vector3 = xf * (way[reached] as Vector3)
		var d: Vector3 = to - p.global_position
		if Vector2(d.x, d.z).length() < .4 and absf(d.y) < .8:
			reached += 1
			continue
		p.rotation.y = atan2(-d.x, -d.z)
		await physics_frame
	Input.action_release("forward")
	await frames(10)
	return reached

# ---------------------------------------------------------------- 5. ladders

func _ladders() -> void:
	var c := clear_row(.9, 32.0, 3)
	check(c.x < 9999, "a clear spot for the ladders")
	near(c)
	give("wall", 6)
	give("ladder", 4)
	give("floor", 2)
	give("support", 2)
	for l in 2: sv.try_place(1, {"t": "wall", "i": c.x, "j": c.y, "l": l, "r": 0})
	var aim: Dictionary = st.piece_at(st._hk(0, c.x, c.y, 0, 0))
	var mid: Vector3 = st.transform_of(aim).origin + Vector3.UP * 1.2
	var slot: Dictionary = st.slot_for("ladder", 0, mid, aim, {}, mid + Vector3(0, 0, -4.0), true)
	print("SURVIVE BUILD ladder slot ", slot)
	check(int(slot.get("h", 0)) == 2 and st.ladder_cells(slot)[0] == Vector2i(c.x, c.y - 1), "a ladder on the wall, the climber's side the builder's, two levels")
	var have := int(session.team[1].pieces.ladder)
	check(sv.try_place(1, slot) == "", "the ladder placed (no floor above needed)")
	await frames(3)
	check(int(session.team[1].pieces.ladder) == have - 2, "two ladders used")
	var lid: int = st.id_of(slot)
	var entry: Array = st.ladders.get(lid, [])
	check(not entry.is_empty() and not (entry[2] as Vector3).is_finite(), "nowhere to step off at its top (held there)")
	# Climbed on the keys: face the wall, forward.
	var p: InteriorPlayer = game.player
	var foot: Vector3 = entry[3]
	var out: Vector3 = entry[1]
	stand(foot + out * .5 + Vector3.UP * .05, atan2(out.x, out.z))
	await frames(6)
	Input.action_press("forward")
	var top_y: float = sv.origin.y
	for i in 420:
		await physics_frame
		top_y = maxf(top_y, p.global_position.y)
	Input.action_release("forward")
	print("SURVIVE BUILD ladder climbed to %.2f m (wall top %.2f)" % [top_y - sv.origin.y, st.H * 2])
	check(top_y - sv.origin.y > st.H * 2 - .3 and top_y - sv.origin.y < st.H * 2 + .6, "climbed to the top of the wall two high (%.2f m)" % (top_y - sv.origin.y))
	await shot("08_up_the_ladder")
	# A floor beyond at the top: it is stepped on to.
	var beyond := Vector2i(c.x, c.y)
	sv.try_place(1, {"t": "support", "i": beyond.x, "j": beyond.y, "l": 0, "r": 0})
	sv.try_place(1, {"t": "support", "i": beyond.x, "j": beyond.y, "l": 1, "r": 0})
	var fl := {"t": "floor", "i": beyond.x, "j": beyond.y, "l": 2, "r": 0}
	var why_f: String = sv.try_place(1, fl)
	check(why_f == "", "a floor at the ladder's top beyond the wall (%s)" % why_f)
	await frames(3)
	entry = st.ladders.get(lid, [])
	check(not entry.is_empty() and (entry[2] as Vector3).is_finite(), "now it steps off on to the floor")
	stand(foot + out * .5 + Vector3.UP * .05, atan2(out.x, out.z))
	await frames(6)
	Input.action_press("forward")
	for i in 480:
		await physics_frame
		if not p.on_ladder and p.global_position.y > sv.origin.y + st.H * 2 - .2: break
	Input.action_release("forward")
	await frames(20)
	var on_floor: bool = p.global_position.y > sv.origin.y + st.H * 2 - .2 and st.cell_of(p.global_position) == beyond
	check(on_floor, "climbed over on to the floor (%.2f m, cell %s)" % [p.global_position.y - sv.origin.y, str(st.cell_of(p.global_position))])
	# Extended to fifteen.
	sv.inf_walls = true
	var lad: Dictionary = st.pieces[lid]
	for k in 14:
		var e: Dictionary = st.slot_for("ladder", 0, Vector3.ZERO, lad, {}, Vector3.INF, true)
		if sv.try_place(1, e) != "": break
		await frames(1)
		lad = st.pieces[st.id_of(e)]
	check(int(lad.get("h", 1)) == 15, "a ladder extended to fifteen levels (%d)" % int(lad.get("h", 1)))
	check(st.why_not(st.slot_for("ladder", 0, Vector3.ZERO, lad, {}, Vector3.INF, true), -1, Vector3.INF, []) == "As high as it goes", "a ladder not past fifteen")
	sv.inf_walls = false

# ---------------------------------------------------------------- 6. less grind

func _grind() -> void:
	var me: Dictionary = session.team[1]
	for m in sv.MATS: me.mats[m] = 0
	var at: Vector3 = sv.ground(sv.origin + Vector3(14, 2, 14))
	stand(at + Vector3.UP * .05)
	await frames(3)
	sv.pickups[777] = [at + Vector3(.5, 0, .3), "stone", 5, Time.get_ticks_msec() / 1000.0, -2]
	await frames(20)
	check(not sv.pickups.has(777) and int(me.mats.stone) == 5, "walked over, materials are taken (no key)")
	# Crafting from what is carried (the store empty): five at a go stops when the wood runs out.
	sv.store = {"wood": 0, "stone": 0, "scrap": 0, "cloth": 0, "powder": 0}
	me.mats.wood = 7
	var walls := int(me.pieces.get("wall", 0))
	check(sv.craft(1, "wall", 5) == "", "crafted from what is carried")
	check(int(me.pieces.wall) == walls + 4 and int(me.mats.wood) == 1, "five asked, two made (the wood ran out): 4 walls, 1 wood left")
	sv.store = (sv.TUNE.store_start as Dictionary).duplicate()
	check(int(sv.store.stone) > 0 and sv.MATS.has("stone"), "stone is a material, some in the Materializer from the start")
	check(int(me.pieces.get("stairs", 0)) >= 0 and (sv.TUNE.start_kit as Dictionary).has("stairs"), "a starting kit beside the walls")

# ---------------------------------------------------------------- 7. dawn, pings, floodlights

func _night_things() -> void:
	# Floodlights round a spot, lit at night.
	var c := clear_row(4.4, 24.0, 3)
	near(c)
	give("floodlight", 3)
	give("wall", 4)
	for k in 3:
		var f := {"t": "floodlight", "i": c.x + k, "j": c.y, "l": 0, "r": 2}
		session.team[1].pos = st.cell_centre(c.x + k, c.y, 0) + Vector3(0, .1, -4)
		check(sv.try_place(1, f) == "", "a floodlight placed")
	await frames(3)
	check(sv.defences.lamps.size() >= 3, "its lamp made (%d)" % sv.defences.lamps.size())
	var stone_before := int(sv.store.get("stone", 0))
	sv.survive_debug(1, "dusk")
	while sv.phase != "night": await physics_frame
	for i in 240: await process_frame
	var lit := 0
	for id in sv.defences.lamps:
		if (sv.defences.lamps[id].beam as Node3D).visible: lit += 1
	check(lit >= 3, "at night the floodlights are on (%d)" % lit)
	# 0.92: real lights, switched off and on, and the infected drawn to them.
	check(sv.defences.lit_now >= 2, "0.92: they burn with real lights (%d)" % sv.defences.lit_now)
	var lid: int = sv.defences.lamps.keys()[0]
	var spot: SpotLight3D = sv.defences.lamps[lid].light
	check(spot.visible and spot.light_energy > 10.0 and spot.spot_range >= 40.0, "0.92: a real spot light (%.1f, %.0f m)" % [spot.light_energy, spot.spot_range])
	var pool: Vector3 = sv.defences.lamps[lid].pool
	var lamp_at: Vector3 = sv.defences.lamps[lid].at
	print("SURVIVE BUILD floodlight %d at %s, its pool %.1f m out" % [lid, str(lamp_at - sv.origin), Vector2(pool.x - lamp_at.x, pool.z - lamp_at.z).length()])
	check(Vector2(pool.x - lamp_at.x, pool.z - lamp_at.z).length() > 9.0, "its light falls well out ahead of it")
	session.team[1].pos = lamp_at + Vector3(0, -2.0, -1.5)
	check(sv.toggle_lamp(lid, 1) == "", "switched off")
	await frames(3)
	check(not (sv.defences.lamps[lid].beam as Node3D).visible and not sv.defences.lamp_on(lid), "it is off")
	sv.toggle_lamp(lid, 1)
	await frames(3)
	check(sv.defences.lamp_on(lid), "and on again")
	# One out in the dark beyond its light, the squad far off: it goes for the light.
	var dir: Vector3 = sv.defences.lamps[lid].dir
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	session.harmless = true
	sv.phase = "night"
	var z = sv._spawn_kind(sv.ground(pool + flat * 22.0 + Vector3.UP * 2.0), 0)
	z.set_meta("moth", true)
	var d0: float = Vector2(z.position.x - pool.x, z.position.z - pool.z).length()
	var until := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < until and is_instance_valid(z) and not z.has_meta("lure"):
		for m in session.team: session.team[m].pos = sv.origin + Vector3(0, 40, 0)
		await physics_frame
	for i in 240:
		for m in session.team: session.team[m].pos = sv.origin + Vector3(0, 40, 0)
		await physics_frame
	var d1: float = Vector2(z.position.x - pool.x, z.position.z - pool.z).length() if is_instance_valid(z) else 999.0
	print("SURVIVE BUILD lure: %.1f -> %.1f m from the light (lured %s, moth %s)" % [d0, d1, str(z.has_meta("lure")), str(z.get_meta("moth", "?"))])
	if bool(z.get_meta("moth", false)):
		check(z.has_meta("lure") and d1 < d0 - 2.0, "0.92: an infected goes for where the floodlight shines (%.1f -> %.1f m)" % [d0, d1])
		z.hit_sum = 1.0
		await frames(3)
		check(z.has_meta("aggro") and not z.has_meta("lure"), "0.92: hit, it forgets the light")
	z.queue_free()
	sv.enemies.erase(z.key)
	look(st.cell_centre(c.x + 1, c.y, 0) + Vector3(0, 3.5, 8.0), st.cell_centre(c.x + 1, c.y, 0) + Vector3(0, .5, -9.0))
	await shot("09_floodlights_night")
	look(st.cell_centre(c.x + 1, c.y, 0) + Vector3(-9.0, 2.2, -12.0), st.cell_centre(c.x + 1, c.y, 0) + Vector3(0, 1.5, 0))
	await shot("09b_floodlights_from_out")
	# A ping: everyone's marker.
	sv.ping(st.cell_centre(c.x + 1, c.y, 0) + Vector3(0, 0, -8), "here")
	await frames(4)
	check(sv.hud._pings.has(1), "a ping is marked")
	await shot("10_ping")
	# Dawn: the report and the night's materials.
	sv.survive_debug(1, "dawn")
	for i in 60: await process_frame
	check(sv.hud._report.visible and sv.hud._report_t > 0.0, "the dawn report is up")
	check(int(sv.store.get("stone", 0)) > stone_before, "the night left stone in the Materializer (%d -> %d)" % [stone_before, int(sv.store.get("stone", 0))])
	for i in 30: await process_frame
	await shot("11_dawn_report")
	# The build bar, the preview of a tower with its line.
	while sv.phase != "day": await physics_frame
	for i in 120: await process_frame
	var c3 := clear_row(5.8, 18.0, 3)
	near(c3)
	give("stairs", 4)
	for l in 3: sv.try_place(1, {"t": "wall", "i": c3.x, "j": c3.y, "l": l, "r": 0})
	await frames(2)
	sv.hud._set_building(true)
	sv.hud._choose("stairs")
	look(st.cell_centre(c3.x, c3.y - 1, 0) + Vector3(0, 1.7, -4.5), st.transform_of({"t": "wall", "i": c3.x, "j": c3.y, "l": 1, "r": 0}).origin + Vector3.UP * .6)
	for i in 20: await process_frame
	print("SURVIVE BUILD preview line: ", sv.hud._build_why.text)
	check(sv.hud._bar.visible and sv.hud._build_why.text.contains("levels"), "the build bar, and the preview reaching the wall's top (%s)" % sv.hud._build_why.text)
	await shot("12_build_bar_stairs")
	sv.hud._choose("stone")
	look(st.cell_centre(c3.x, c3.y - 1, 0) + Vector3(0, 1.7, -4.0), st.transform_of({"t": "wall", "i": c3.x, "j": c3.y, "l": 0, "r": 0}).origin + Vector3.UP * .9)
	for i in 20: await process_frame
	print("SURVIVE BUILD upgrade line: ", sv.hud._build_why.text)
	check(sv.hud._build_why.text.begins_with("Upgrade"), "aimed at a wall with another kind chosen: the upgrade is offered (%s)" % sv.hud._build_why.text)
	await shot("13_upgrade_preview")
	sv.hud._set_building(false)
