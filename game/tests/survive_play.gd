extends SceneTree
## Survive the Night (0.85): the mode played through by the host with squad AI, checked step by step.
##   godot --path game --script res://tests/survive_play.gd -- --out=<dir> [--bots=4] [--quick] [--nights=2]
## Checks (SURVIVE CHECK lines): the first daylight stays open until the vote; the dawn timer only in the night; the
## stations seen from the entrance by day and by night; placement (snap, stock, refusals, same socket twice, gate
## pairing, a lone gate section, support and collapse, stairs and ladder access); climbing (one wall yes, two no);
## the chest's allowance and stock; crafting (blocked output keeps the ingredients); the squad AI building; nights with
## the infected breaking in, dawn clearing them, the vote again; cleanup over several nights. Pictures into --out.
var game
var session
var sv
var out := "user://survive_play"
var failed: Array = []
var checks := 0
var bots := 4
var quick := false
var nights := 2

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SURVIVE CHECK %s %s" % [label, ok])

func frames(n: int) -> void:
	for i in n: await physics_frame

func secs(s: float) -> void:
	var until := Time.get_ticks_msec() + int(s * 1000.0 / maxf(Engine.time_scale, 1.0))
	while Time.get_ticks_msec() < until: await process_frame

func shot(label: String) -> void:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_jpg(out.path_join(label + ".jpg"), .88)
	print("SURVIVE SHOT ", label)

func look(from: Vector3, at: Vector3) -> void:
	var p: InteriorPlayer = game.player
	p.global_position = from - Vector3.UP * 1.6
	p.reset_physics_interpolation()
	var to := at - from
	p.rotation.y = atan2(-to.x, -to.z)
	if p.camera != null:
		p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	session.team[1].pos = p.global_position

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--bots="): bots = int(a.trim_prefix("--bots="))
		elif a == "--quick": quick = true
		elif a.begins_with("--nights="): nights = int(a.trim_prefix("--nights="))
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.host()
	session.set_kind("survive")
	check(session.kind == "survive", "host picks Survive the Night")
	for i in bots: session.add_bot()
	var t0 := Time.get_ticks_msec()
	session.start_game()
	await frames(20)
	sv = session.mission
	check(sv != null and sv.get("survive") == true, "the mode's mission is up")
	print("SURVIVE start took %d ms" % (Time.get_ticks_msec() - t0))
	if sv == null:
		report()
		return
	# ---- First daylight: open until the vote.
	check(sv.phase == "day", "first daylight")
	for id: int in session.team:
		check(int(session.team[id].pieces.get("wall", 0)) == 30, "30 walls for %s" % session.display_name(id))
	await secs(4.0)
	check(sv.phase == "day", "daylight stays open with no votes")
	check(sv.hud._timer.text == "", "no dawn timer in daylight")
	check(sv.hud._squad_panel.visible, "squad and votes shown in daylight")
	# ---- The stations from the entrance, by day.
	var ent: Vector3 = sv.cabin.global_transform * sv.cabin.entrance + Vector3.UP * 1.6
	var mid: Vector3 = (sv.stations.chest_at() + sv.stations.maker_at()) * .5 + Vector3.UP * 1.0
	look(ent, mid)
	await frames(10)
	check(_seen_from(ent, sv.stations.chest_at() + Vector3.UP * .9), "Ammo Chest seen from the entrance")
	check(_seen_from(ent, sv.stations.maker_at() + Vector3.UP * 1.3), "Materializer seen from the entrance")
	await shot("01_entrance_day")
	look(sv.origin + Vector3(28, 9, 28), sv.origin)
	await shot("02_clearing_day")
	# ---- Building rules (the host's checks).
	await _build_checks()
	# ---- The chest and the Materializer.
	_station_checks()
	# ---- The squad AI at work in daylight.
	Engine.time_scale = 3.0 if not quick else 2.0
	var before := _bot_pieces()
	await secs(45.0 if not quick else 20.0)
	var after := _bot_pieces()
	check(after > before, "the squad AI built (%d -> %d pieces)" % [before, after])
	print("SURVIVE squad jobs: ", _jobs())
	look(sv.origin + Vector3(-26, 12, 24), sv.origin)
	await shot("03_squad_building")
	Engine.time_scale = 1.0
	# ---- Nights.
	for n in nights:
		sv.vote(true)
		await frames(5)
		check(sv.phase == "dusk", "the vote starts night %d" % (n + 1))
		await secs(float(sv.TUNE.dusk_secs) + 1.0)
		check(sv.phase == "night", "night %d" % (n + 1))
		check(sv.hud._timer.text != "", "dawn timer shown at night")
		Engine.time_scale = 2.0
		await secs(40.0 if not quick else 20.0)
		check(sv.enemies.size() > 0, "infected came (%d)" % sv.enemies.size())
		look(sv.origin + Vector3(0, 7, 0), sv.origin + Vector3(20, 0, 20))
		await shot("04_night_%d" % (n + 1))
		var ent2: Vector3 = sv.cabin.global_transform * sv.cabin.entrance + Vector3.UP * 1.6
		look(ent2, (sv.stations.chest_at() + sv.stations.maker_at()) * .5 + Vector3.UP)
		await shot("05_entrance_night_%d" % (n + 1))
		Engine.time_scale = 1.0
		session.mission.survive_debug(1, "dawn")
		await secs(float(sv.TUNE.dawn_secs) + 4.0)
		check(sv.phase == "day", "dawn -> daylight after night %d" % (n + 1))
		var standing := 0
		for z in sv.enemies.values():
			if not z.dead and z.hp > 0 and not z.asleep: standing += 1
		check(standing == 0, "the wave's last fell at dawn")
		check(sv.votes_in() == 0, "votes reset for the next night")
		print("SURVIVE after night %d: corpses %d, pickups %d, pieces %d, blood %d" % [n + 1, sv.corpses.size(), sv.pickups.size(), sv.structures.count(), session.blood().count() if session.blood() != null else -1])
		check(sv.corpses.size() <= sv.corpse_cap, "corpses within the cap")
	report()

## In sight: nothing solid between, seen through glass (a pane: a box no more than 8 cm thick).
func _seen_from(eye: Vector3, at: Vector3) -> bool:
	var from := eye
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(from, at, 2)
		var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty(): return true
		if (hit.position as Vector3).distance_to(at) < 1.0: return true
		var body: CollisionObject3D = hit.collider
		var owner_id := body.shape_find_owner(int(hit.shape))
		var shape: Shape3D = body.shape_owner_get_shape(owner_id, 0)
		if not (shape is BoxShape3D and minf((shape as BoxShape3D).size.x, minf((shape as BoxShape3D).size.y, (shape as BoxShape3D).size.z)) <= .08): return false
		from = (hit.position as Vector3) + (at - eye).normalized() * .12
	return false

func _bot_pieces() -> int:
	var n := 0
	for id in sv.structures.pieces:
		if session.is_bot(int(sv.structures.pieces[id].o)): n += 1
	return n

func _jobs() -> Dictionary:
	var d := {}
	for id: int in session.team:
		if session.is_bot(id): d[session.display_name(id)] = sv.jobs.job_name(id)
	return d

func _build_checks() -> void:
	var st = sv.structures
	var me := 1
	var p: Dictionary = session.team[me]
	# Somewhere clear in the clearing, away from the cabin: 30 m out along +x.
	var base := Vector2i(9, -2)
	session.team[me].pos = st.cell_centre(base.x, base.y, 0) + Vector3(0, .1, -4)
	var wall := {"t": "wall", "i": base.x, "j": base.y, "l": 0, "r": 0}
	var before := int(p.pieces.wall)
	check(sv.try_place(me, wall) == "", "a wall placed")
	await frames(2)
	check(int(p.pieces.wall) == before - 1, "a wall costs one")
	check(sv.try_place(me, wall) == "Socket taken", "same socket twice refused")
	check(int(p.pieces.wall) == before - 1, "the refused one keeps its piece")
	var bot_id := -1
	for id: int in session.team:
		if session.is_bot(id): bot_id = id
	if bot_id != -1:
		var keep := int(session.team[bot_id].pieces.wall)
		session.team[bot_id].pos = session.team[me].pos
		var why: String = sv.try_place(bot_id, wall)
		check(why == "Socket taken" and int(session.team[bot_id].pieces.wall) == keep, "a second builder on the same socket keeps its piece")
	var next := {"t": "wall", "i": base.x + 1, "j": base.y, "l": 0, "r": 0}
	check(sv.try_place(me, next) == "", "the next wall beside it")
	# Climbing: one wall yes, two no.
	var lone_id: int = st.id_of(wall)
	check(st.climbable(lone_id), "a lone wall can be climbed")
	var up := wall.duplicate()
	up.l = 1
	check(sv.try_place(me, up) == "", "a wall stacked on a wall")
	check(not st.climbable(lone_id), "two stacked walls cannot be climbed")
	# The player's own edge grab (player.gd hang_probe), off a jump in front of each.
	await frames(2)
	var pl: InteriorPlayer = game.player
	for spec in [[next, true, "a player can take hold of the top of one wall"], [wall, false, "nor of two stacked"]]:
		var xf: Transform3D = st.transform_of(spec[0])
		var face: Vector3 = xf.basis.z
		var grab: Dictionary = pl.hang_probe(xf.origin + face * .55 + Vector3.UP * .7, -face, st.origin.y)
		check(grab.is_empty() != bool(spec[1]), spec[2])
	var floating := {"t": "wall", "i": base.x + 4, "j": base.y, "l": 1, "r": 0}
	session.team[me].pos = st.cell_centre(base.x + 4, base.y, 0) + Vector3(0, .1, -4)
	check(sv.try_place(me, floating) == "Needs support", "a wall in the air needs support")
	# Gates: a section alone shows its partner missing and does not open; the pair opens as one.
	sv.survive_debug(me, "walls gate 2 me")
	var gl := {"t": "gate_l", "i": base.x + 2, "j": base.y, "l": 0, "r": 0}
	session.team[me].pos = st.cell_centre(base.x + 2, base.y, 0) + Vector3(0, .1, -4)
	var why_gl: String = sv.try_place(me, gl)
	check(why_gl == "", "left gate section placed (%s)" % why_gl)
	await frames(2)
	var gid: int = st.id_of(gl)
	check(st.partner_of(gid).is_empty() and st._ghosts.has(gid), "a lone section shows its missing partner")
	check(sv.toggle_gate(gid, me) != "", "a lone section does not open")
	var gr := gl.duplicate()
	gr.t = "gate_r"
	check(sv.try_place(me, gr) == "", "right gate section placed")
	await frames(2)
	check(not st.partner_of(gid).is_empty() and not st._ghosts.has(gid), "the two sections pair")
	check(sv.toggle_gate(gid, me) == "", "the gate opens")
	await frames(3)
	var rid: int = st.id_of(gr)
	check(bool(st.pieces[gid].open) and bool(st.pieces[rid].open), "both sections share one state")
	sv.toggle_gate(gid, me)
	await frames(3)
	# Floors, supports, stairs, ladders.
	sv.survive_debug(me, "walls support 2 me")
	sv.survive_debug(me, "walls floor 3 me")
	sv.survive_debug(me, "walls stairs 1 me")
	sv.survive_debug(me, "walls ladder 1 me")
	var c := Vector2i(base.x + 1, base.y - 3)
	session.team[me].pos = st.cell_centre(c.x - 1, c.y - 1, 0) + Vector3.UP * .1
	check(sv.try_place(me, {"t": "floor", "i": c.x, "j": c.y, "l": 1, "r": 0}) == "Needs support", "a raised floor needs support")
	var why_p: String = sv.try_place(me, {"t": "support", "i": c.x, "j": c.y, "l": 0, "r": 0})
	if why_p != "":
		print("SURVIVE support refused: %s; standing there: %s" % [why_p, str(st.pieces.values().filter(func(q): return Vector2(st.transform_of(q).origin.x - st.cell_centre(c.x, c.y, 0).x, st.transform_of(q).origin.z - st.cell_centre(c.x, c.y, 0).z).length() < 3.0))])
		for m in session.team: print("SURVIVE  member %d at %s" % [m, str(session.team[m].pos)])
		print("SURVIVE  cell centre %s" % str(st.cell_centre(c.x, c.y, 0)))
	check(why_p == "", "a support (%s)" % why_p)
	var why_f: String = sv.try_place(me, {"t": "floor", "i": c.x, "j": c.y, "l": 1, "r": 0})
	check(why_f == "", "a raised floor on it (%s)" % why_f)
	why_f = sv.try_place(me, {"t": "floor", "i": c.x + 1, "j": c.y, "l": 1, "r": 0})
	check(why_f == "", "a floor beside it (held by its neighbour) (%s)" % why_f)
	check(sv.try_place(me, {"t": "stairs", "i": c.x, "j": c.y - 1, "l": 0, "r": 0}) == "", "stairs up to the floor")
	var lad := {"t": "ladder", "i": c.x + 1, "j": c.y, "l": 0, "r": 2}
	var why_l: String = sv.try_place(me, lad)
	if why_l != "":
		lad.r = 0
		why_l = sv.try_place(me, lad)
	check(why_l == "", "a ladder up to the floor (%s)" % why_l)
	await frames(3)
	look(st.cell_centre(c.x, c.y, 0) + Vector3(-7, 4, -8), st.cell_centre(c.x, c.y, 1))
	await shot("06_built_pieces")
	# Support lost: the support goes, the floors over it fall.
	var sup_id: int = st.id_of({"t": "support", "i": c.x, "j": c.y, "l": 0, "r": 0})
	sv._break([sup_id], false)
	await frames(3)
	check(not st.floor_at(c.x, c.y, 1), "losing its support drops the floor")
	# The build preview in front of the player.
	sv.hud._set_building(true)
	look(st.cell_centre(base.x, base.y, 0) + Vector3(0, 1.7, -5), st.cell_centre(base.x + 3, base.y, 0))
	await frames(6)
	check(sv.hud._ghost.visible, "the build preview shows")
	await shot("07_build_preview")
	sv.hud._set_building(false)

func _station_checks() -> void:
	var me := 1
	sv.chest = 2000
	var n: int = sv.withdraw(me, 500)
	check(n == 100, "a withdrawal is held to the allowance (100)")
	check(sv.chest == 1900, "the shared stock goes down")
	check(sv.withdraw(me, 500) == 0, "the allowance is used up for two minutes")
	check(float(sv.allowance_left(me)[1]) > 100.0, "the allowance's refresh is counted down")
	var bot_id := -1
	for id: int in session.team:
		if session.is_bot(id): bot_id = id
	if bot_id != -1: check(sv.withdraw(bot_id, 40) == 40, "the carry limit holds a withdrawal")
	sv.chest = 30
	if bot_id != -1:
		session.team[bot_id].allow = [-1000.0, 0]
		check(sv.withdraw(bot_id, 100) == 30, "the chest can run dry")
	check(sv.chest == 0, "dry")
	# Crafting: blocked output leaves the ingredients.
	sv.store = {"wood": 0, "scrap": 4, "cloth": 0, "powder": 4}
	sv.chest = int(sv.TUNE.chest_cap)
	check(sv.craft(me, "ammo") != "" and int(sv.store.scrap) == 4, "a full chest blocks ammo and keeps the ingredients")
	sv.chest = 100
	check(sv.craft(me, "ammo") == "" and sv.chest == 160 and int(sv.store.scrap) == 2, "ammo crafted into the chest")
	# (0.87: crafting takes what the crafter carries too: none carried here.)
	for m in sv.MATS: session.team[me].mats[m] = 0
	check(sv.craft(me, "kit") != "", "no cloth, no HP kit")
	sv.store.cloth = 3
	session.team[me].kits = 3
	check(sv.craft(me, "kit") != "" and int(sv.store.cloth) == 3, "a full kit pouch blocks an HP kit and keeps the cloth")
	session.team[me].kits = 0
	check(sv.craft(me, "kit") == "" and int(session.team[me].kits) == 1, "an HP kit crafted")
	session.team[me].mats.wood = 9
	sv.deposit(me)
	check(int(sv.store.wood) == 9 and int(session.team[me].mats.wood) == 0, "gathered wood deposited")
	check(sv.craft(me, "gate") == "" and int(session.team[me].pieces.gate_l) >= 1, "a gate crafted (both sections)")
	sv.chest = 1500
	sv.store = (sv.TUNE.store_start as Dictionary).duplicate()

func report() -> void:
	print("SURVIVE RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)
