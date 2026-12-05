extends SceneTree
## Survive the Night (0.95): the Flyer, the Shade and the Hurler (scripts/coop/survive/stalkers.gd), host alone,
## harmless (a blow that lands counts in `blocked_hits`).
##   godot --path game --resolution 1600x900 --script res://tests/survive_stalkers.gd -- --out=<dir> [--only=<part>]
## 1. mix: none on the first night; from the second all three; never more than their caps.
## 2. look: each of them by day and by night (pictures).
## 3. flyer: up into the air, round its survivor, down at them from an angle, a blow as it passes, back up; again from
##    another side.
## 4. shelter: a survivor against a wall two high: the Flyer rakes the wall that hides them.
## 5. shade: a flashlight on it drives it off (it shrieks); in the dark it comes in; a floodlight near it goes out.
## 6. hurler: a body picked up and thrown at a survivor 15 m off; with no body near, a stone.
## 0.96:
## 7. plan: the Boss Flyer on the fifth and tenth nights (two on the tenth), not the fourth or sixth.
## 8. loot: what is let go high in the air, over a wall's top, over a tree, lands on the ground (seen falling first).
## 9. swarm: a Flyer comes with its swarm (4 + night / 2), none alone after it; they come down one after another.
## 10. knock: a Flyer's pass that lands throws the survivor back.
## 11. boss: twice the size (hit boxes too), 250 health; it dodges a gun held on it and a round past it; it warns
##     (screech, the dust down its line, "Super Swoop" over it) and skims the line: 70 to the survivor in it, thrown;
##     shot down it drops to the ground, its loot with it.
var game
var session
var sv
var st
var out := "user://survive_stalkers"
var only := ""
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SURVIVE STALKERS CHECK %s %s" % [label, ok])

func frames(n: int) -> void:
	for i in n: await process_frame

func _on(part: String) -> bool: return only == "" or Array(only.split(",")).has(part)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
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
	st = sv.stalkers
	session.harmless = true
	sv.night_len = 99999.0
	sv._batch_every = 99999.0
	sv._next_batch = 99999.0
	sv.survive_debug(1, "infinite")
	while sv.jobs.plan.is_empty(): await physics_frame
	var wait := Time.get_ticks_msec() + 15000
	while session._chapter_screen != null and session._chapter_screen.visible and Time.get_ticks_msec() < wait: await process_frame
	check(st != null, "the mode has its stalkers")
	if _on("mix"): _mix()
	if _on("look"): await _lineup()
	if _on("flyer"): await _flyer()
	if _on("shelter"): await _shelter()
	if _on("shade"): await _shade()
	if _on("hurler"): await _hurler()
	if _on("plan"): _plan()
	if _on("loot"): await _loot()
	if _on("swarm"): await _swarm()
	if _on("knock"): await _knock()
	if _on("boss"): await _boss()
	Engine.time_scale = 1.0
	print("SURVIVE STALKERS RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

# ---------------------------------------------------------------- 1. the mix

func _mix() -> void:
	var was: int = sv.night
	for night in [1, 2, 6, 12]:
		sv.night = night
		var got := {}
		for i in 6000:
			# (0.96: a Flyer starts a swarm and holds the next off a while: the share is each one's chance.)
			st._swarm_next = 0.0
			var v: int = st.variant_for(3) / 1000
			got[v] = int(got.get(v, 0)) + 1
		print("SURVIVE STALKERS mix night %d: %s" % [night, str(got)])
		if night == 1: check(got.size() == 1, "none of them on the first night")
		if night == 2: check(got.has(12) and got.has(13) and got.has(14), "the second night: all three")
		if night == 6:
			var share := 1.0 - float(got.get(0, 0)) / 6000.0
			check(share > .1 and share < .25, "night 6: a fair share of them (%.2f)" % share)
	sv.night = was
	st._swarm_next = 0.0
	st._swarm_owed = false

# ---------------------------------------------------------------- pictures

func _night(on: bool) -> void:
	sv.phase = "night" if on else "day"
	sv.light_k = 1.0 if on else 0.0
	sv._light(sv.light_k)

func _lineup() -> void:
	_night(false)
	var a: float = float(sv.forest.approaches[0]) + .9
	var c: Vector3 = sv.forest.to_world(Vector2(cos(a), sin(a)) * 24.0)
	var side := Vector3(-sin(a), 0, cos(a))
	var toward := Vector3(cos(a), 0, sin(a))
	var made: Array = []
	var kinds := [12000 + 3, 13000 + 5, 14000 + sv.JANITOR_FIRST]
	for n in 3:
		var at: Vector3 = sv.ground(c + side * (float(n) - 1.0) * 1.9 + Vector3.UP * 2.0)
		if not at.is_finite(): at = c + side * (float(n) - 1.0) * 1.9
		var z = sv._spawn_kind(at, kinds[n])
		if z == null: continue
		z.asleep = true
		z.rotation.y = atan2(toward.x, toward.z)
		if n == 0: z.position.y += 1.3
		made.append(z)
	check(made.size() == 3, "all three made (%d)" % made.size())
	for z in made: check(z.has_meta("sv_st"), "%s dressed as its kind" % st.NAMES.get(int(z.get_meta("sv_st", 0)), "?"))
	var fl = made[0] if made.size() > 0 else null
	if fl != null:
		check(not fl.bodies.has("thigh.L") and not fl.bodies.has("shin.R"), "the Flyer has no legs to hit")
		check(fl.find_child("WingRig", true, false) != null, "the Flyer has its wings")
		check(is_equal_approx(fl.hp, st.F_HP), "the Flyer's health (%.0f)" % fl.hp)
	if sv.hud != null: sv.hud.visible = false
	await frames(20)
	var eye: Vector3 = c - toward * 7.0 + Vector3.UP * 1.7
	game._gun_look(eye, c + Vector3.UP * 1.3)
	await _shot("stalkers_lineup")
	var words := ["flyer", "shade", "hurler"]
	for n in made.size():
		var z = made[n]
		var at2: Vector3 = z.position
		game._gun_look(at2 - toward * 2.3 + Vector3.UP * 1.7 + side * .5, at2 + Vector3.UP * 1.25)
		await _shot("stalkers_%s" % words[n])
		game._gun_look(at2 + toward * 2.3 + Vector3.UP * 1.9 + side * .4, at2 + Vector3.UP * 1.3)
		await _shot("stalkers_%s_back" % words[n])
	_night(true)
	game._gun_look(eye, c + Vector3.UP * 1.3)
	await frames(10)
	await _shot("stalkers_lineup_night")
	_night(false)
	_clear()
	if sv.hud != null: sv.hud.visible = true

func _shot(label: String) -> void:
	await frames(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .88)
	print("SURVIVE STALKERS SHOT ", label)

## The survivor (the player and their record) kept at `me`, looking at `at`.
func _stand(me: Vector3, at := Vector3.INF) -> void:
	session.team[1].pos = me
	game.player.global_position = me
	if at.is_finite():
		var to := at - me
		session.team[1].yaw = atan2(-to.x, -to.z)
		session.team[1].pitch = atan2(to.y - 1.55, Vector2(to.x, to.z).length())

## As _stand, and the player's own view turned at `at` (the host's own pose is sent from it, over the record).
func _aim(me: Vector3, at: Vector3) -> void:
	_stand(me, at)
	var to := at - (me + Vector3.UP * 1.55)
	game.player.rotation = Vector3(0, atan2(-to.x, -to.z), 0)
	game.player.set("_look_pitch", atan2(to.y, Vector2(to.x, to.z).length()))
	game.player.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())

## The ground at `at` (from 2 m over it), else a little round it: the forest is new each run and a spot can fall on a trunk.
func _ground_near(at: Vector3) -> Vector3:
	for n in 9:
		var g: Vector3 = sv.ground(at + (Vector3(cos(n * 2.4), 0, sin(n * 2.4)) * (.8 + .4 * n) if n > 0 else Vector3.ZERO))
		if g.is_finite(): return g
	return sv.forest.ground(at)

func _open_spot(r := 13.0) -> Vector3:
	var a: float = float(sv.forest.approaches[0])
	return sv.ground(sv.origin + Vector3(cos(a), 0, sin(a)) * r + Vector3.UP * 2.0)

# ---------------------------------------------------------------- 3. the Flyer in the open

func _flyer() -> void:
	sv._break(sv.structures.pieces.keys(), false)
	_night(true)
	var me := _open_spot()
	var a: float = float(sv.forest.approaches[0])
	var z = sv._spawn_kind(_ground_near(me + Vector3(cos(a), 0, sin(a)) * 18.0 + Vector3.UP * 2.0), 12000 + 2)
	check(z != null, "a Flyer made")
	if z == null: return
	var blocked0: int = int(sv.blocked_hits)
	var dives: Array = []
	var top := 0.0
	var climbed_after := 0.0
	var struck_at := -1.0
	var last_ph := ""
	var snap := {}
	var until := Time.get_ticks_msec() + 32000
	while Time.get_ticks_msec() < until:
		_stand(me, z.position + Vector3.UP * 1.25)
		await physics_frame
		if z.dead or not z.has_meta("fly"): continue
		var f: Dictionary = z.get_meta("fly")
		var h: float = z.position.y + st.F_PIVOT - sv.forest.height_at(z.position)
		top = maxf(top, h)
		var ph := str(f.ph)
		if ph == "dive" and last_ph != "dive":
			dives.append(atan2(z.position.z - me.z, z.position.x - me.x))
		if int(sv.blocked_hits) > blocked0 and struck_at < 0.0: struck_at = Time.get_ticks_msec() / 1000.0
		if struck_at > 0.0 and ph != "dive": climbed_after = maxf(climbed_after, h)
		last_ph = ph
		if ph == "circle" and h > 7.0 and not snap.has("circle"):
			snap.circle = true
			await _view_from(me, z, "stalkers_flyer_circle")
		if ph == "dive" and z.position.distance_to(me) < 9.0 and not snap.has("dive"):
			snap.dive = true
			await _view_from(me, z, "stalkers_flyer_dive")
		if ph == "dive" and z.position.distance_to(me) < 12.0 and not snap.has("side") and snap.has("dive"):
			snap.side = true
			await _side_of(z, "stalkers_flyer_dive_side")
		if ph == "pull" and not snap.has("pull"):
			snap.pull = true
			await _side_of(z, "stalkers_flyer_pull")
		if dives.size() >= 4 and climbed_after > 6.0: break
	var spread := 0.0
	for i in dives.size():
		for j in range(i + 1, dives.size()): spread = maxf(spread, absf(angle_difference(float(dives[i]), float(dives[j]))))
	print("SURVIVE STALKERS flyer: top %.1f m, dives %d %s, struck %d, back up to %.1f m" % [top, dives.size(), str(dives), int(sv.blocked_hits) - blocked0, climbed_after])
	check(top > 6.0, "it flies (%.1f m up)" % top)
	check(dives.size() >= 2, "it drops on them again and again (%d)" % dives.size())
	check(int(sv.blocked_hits) > blocked0, "its blows land (%d)" % (int(sv.blocked_hits) - blocked0))
	check(climbed_after > 5.0, "and climbs away after (%.1f m)" % climbed_after)
	check(spread > 1.0, "from different sides (%.0f degrees apart)" % rad_to_deg(spread))
	# Shot down: it falls.
	var ground_y: float = sv.forest.height_at(z.position)
	if not z.dead:
		var up0: float = z.position.y + st.F_PIVOT - ground_y
		sv.damage(1, int(z.key), "spine", z.position + Vector3.UP * 1.25, Vector3.FORWARD, 150.0, 30.0)
		for i in 150: await physics_frame
		# (Whatever is left of it: its highest part, over what is under it: the ground, or the cabin's deck or roof.)
		var high := -INF
		var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
		var parts: Array = []
		for body: Node3D in z.bodies.values():
			if is_instance_valid(body): parts.append(body.get_rid())
		for body: Node3D in z.bodies.values():
			if not is_instance_valid(body): continue
			var q := PhysicsRayQueryParameters3D.create(body.global_position, body.global_position + Vector3.DOWN * 30.0)
			q.exclude = parts
			var hit: Dictionary = space.intersect_ray(q)
			var under: float = (hit.position as Vector3).y if not hit.is_empty() else sv.forest.height_at(body.global_position)
			high = maxf(high, body.global_position.y - under)
		print("SURVIVE STALKERS flyer shot at %.1f m up, highest part now %.2f m over what is under it (%d parts)" % [up0, high, z.bodies.size()])
		check(z.dead and high < 1.3, "shot down, it falls to the ground (%.1f m)" % high)
		await _side_of(z, "stalkers_flyer_dead")
	_clear()

## From the survivor's own eyes at `z`.
func _view_from(me: Vector3, z, label: String) -> void:
	if sv.hud != null: sv.hud.visible = false
	var was := Engine.time_scale
	Engine.time_scale = .02
	game._gun_look(me + Vector3.UP * 1.55, z.position + Vector3.UP * st.F_PIVOT)
	await _shot(label)
	Engine.time_scale = was
	if sv.hud != null: sv.hud.visible = true

func _side_of(z, label: String, off := 5.0) -> void:
	if sv.hud != null: sv.hud.visible = false
	var was := Engine.time_scale
	Engine.time_scale = .02
	var at: Vector3 = z.position + Vector3.UP * st.F_PIVOT
	var fwd := Vector3(-sin(z.rotation.y), 0, -cos(z.rotation.y))
	var side := fwd.cross(Vector3.UP)
	var lit := _shot_light_on()
	game._gun_look(at + side * off + Vector3.UP * .6 - fwd * 1.0, at)
	await _shot(label)
	_shot_light_off(lit)
	Engine.time_scale = was
	if sv.hud != null: sv.hud.visible = true

# ---------------------------------------------------------------- 4. behind a wall

func _shelter() -> void:
	_night(true)
	_perimeter(2, -1)
	for i in 30: await physics_frame
	# Up against the inside of a wall on the forest side.
	var e: Dictionary = sv.jobs.plan[0]
	var wo: Vector3 = sv.structures.transform_of(e.p).origin
	var inward: Vector3 = (sv.origin - wo)
	inward.y = 0
	inward = inward.normalized()
	var me: Vector3 = sv.ground(wo + inward * 1.0 + Vector3.UP * 2.0)
	var hp0 := {}
	for pid in sv.structures.pieces: hp0[pid] = float(sv.structures.pieces[pid].hp)
	_reset()
	var z = sv._spawn_kind(_ground_near(wo - inward * 20.0 + Vector3.UP * 2.0), 12000 + 4)
	var raked := 0
	var snapped := false
	var until := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < until and z != null and not z.dead:
		_stand(me)
		await physics_frame
		var f: Dictionary = z.get_meta("fly", {})
		if str(f.get("ph", "")) == "dive" and int(f.get("on", -1)) >= 0 and not snapped and z.position.distance_to(me) < 10.0:
			snapped = true
			await _side_of(z, "stalkers_flyer_rake")
		if int(sv.siege.wall_hits) >= 2: break
	for pid in sv.structures.pieces:
		if hp0.has(pid) and float(sv.structures.pieces[pid].hp) < float(hp0[pid]): raked += 1
	print("SURVIVE STALKERS shelter: wall hits %d, pieces hurt %d, siege %s" % [int(sv.siege.wall_hits), raked, str(sv.siege)])
	check(int(sv.siege.wall_hits) >= 1 and raked >= 1, "behind a wall, it rakes the wall (%d)" % int(sv.siege.wall_hits))
	_clear()
	sv._break(sv.structures.pieces.keys(), false)

# ---------------------------------------------------------------- 5. the Shade

func _shade() -> void:
	sv._break(sv.structures.pieces.keys(), false)
	_night(true)
	var me := _open_spot(10.0)
	var a: float = float(sv.forest.approaches[0])
	var out_dir := Vector3(cos(a), 0, sin(a))
	var z = sv._spawn_kind(_ground_near(me + out_dir * 15.0 + Vector3.UP * 2.0), 13000 + 1)
	check(z != null, "a Shade made")
	if z == null: return
	var fl = game.story.flashlight
	fl.give()
	fl.set_on(true)
	# A beam on it: it shrieks and goes.
	var fled := false
	var nearest := 99.0
	var until := Time.get_ticks_msec() + 9000
	var snapped := false
	while Time.get_ticks_msec() < until:
		_stand(me, z.position + Vector3.UP * 1.3)
		session.team[1].light = true
		await physics_frame
		var s: Dictionary = z.get_meta("shade", {})
		if float(s.get("flee", 0.0)) > st.now(): fled = true
		nearest = minf(nearest, z.position.distance_to(me))
		if fled and not snapped:
			snapped = true
			game._gun_look(me + Vector3.UP * 1.55, z.position + Vector3.UP * 1.2)
			await _shot("stalkers_shade_lit")
	print("SURVIVE STALKERS shade lit: fled %s, nearest %.1f m" % [str(fled), nearest])
	check(fled, "a flashlight on it drives it off")
	check(nearest > 3.0, "it keeps out of reach while lit (%.1f m)" % nearest)
	# In the dark: it comes in.
	fl.set_on(false)
	session.team[1].light = false
	var blocked0: int = int(sv.blocked_hits)
	var close := 99.0
	until = Time.get_ticks_msec() + 12000
	snapped = false
	while Time.get_ticks_msec() < until:
		_stand(me, z.position + Vector3.UP * 1.3)
		session.team[1].light = false
		await physics_frame
		close = minf(close, z.position.distance_to(me))
		if close < 4.0 and not snapped:
			snapped = true
			game._gun_look(me + Vector3.UP * 1.55, z.position + Vector3.UP * 1.2)
			await _shot("stalkers_shade_dark")
		if int(sv.blocked_hits) > blocked0: break
	print("SURVIVE STALKERS shade dark: closest %.1f m, blows %d" % [close, int(sv.blocked_hits) - blocked0])
	check(close < 2.5, "in the dark it comes in (%.1f m)" % close)
	check(int(sv.blocked_hits) > blocked0, "and strikes")
	# A floodlight near it goes out.
	if sv.defences != null and sv.defences.has_method("lamp_dim"):
		var p := _free_cell("floodlight")
		_put(p)
		var lamp := -1
		for pid in sv.structures.pieces:
			if str(sv.structures.pieces[pid].t) == "floodlight": lamp = int(pid)
		check(lamp >= 0, "a floodlight up")
		if lamp >= 0:
			var lo: Vector3 = sv.structures.transform_of(sv.structures.pieces[lamp]).origin
			z.position = sv.ground(lo + Vector3(4, 2, 0))
			z.asleep = true
			for i in 20: await process_frame
			check(st.doused(lamp), "a floodlight near it goes out")
			# (From outside the base, the lamp between the camera and the cabin.)
			var outward: Vector3 = lo - sv.origin
			outward.y = 0
			outward = outward.normalized() if outward.length() > .1 else Vector3.RIGHT
			game._gun_look(lo + outward * 8.0 + Vector3.UP * 3.0, lo + Vector3.UP * 2.0)
			await _shot("stalkers_shade_lamp_out")
			z.position = sv.ground(lo + Vector3(30, 2, 0))
			for i in 20: await process_frame
			check(not st.doused(lamp), "and comes back once it has gone")
	_clear()
	sv._break(sv.structures.pieces.keys(), false)

# ---------------------------------------------------------------- 6. the Hurler

func _hurler() -> void:
	sv._break(sv.structures.pieces.keys(), false)
	_night(false)
	var me := _open_spot(8.0)
	var a: float = float(sv.forest.approaches[0])
	var out_dir := Vector3(cos(a), 0, sin(a))
	# A body to throw, near where it will stand.
	var dead = sv._spawn_kind(_ground_near(me + out_dir * 15.0 + out_dir.cross(Vector3.UP) * 2.0 + Vector3.UP * 2.0), 3)
	dead.hp = 0
	session.fallen.rpc(int(dead.key), dead.position, 3, 0.0, Vector3.ZERO, "chest")
	for i in 40: await physics_frame
	var z = sv._spawn_kind(_ground_near(me + out_dir * 16.5 + Vector3.UP * 2.0), 14000 + sv.JANITOR_FIRST)
	check(z != null, "a Hurler made")
	if z == null: return
	z.set_meta("hurl", {"ph": "", "t": 0.0, "next": 0.0, "body": -1})
	var blocked0: int = int(sv.blocked_hits)
	var corpse_top := -99.0
	var picked := false
	var snapped := false
	var until := Time.get_ticks_msec() + 16000
	while Time.get_ticks_msec() < until:
		_stand(me, z.position + Vector3.UP * 1.5)
		await physics_frame
		if not is_instance_valid(dead): break
		var h: Dictionary = z.get_meta("hurl", {})
		if int(h.get("body", -1)) == int(dead.key): picked = true
		var ch: Node3D = dead.bodies.get("chest")
		if ch != null:
			corpse_top = maxf(corpse_top, ch.global_position.y - sv.forest.height_at(ch.global_position))
			if corpse_top > 3.0 and not snapped:
				snapped = true
				await _side_of_point(ch.global_position, z.position, "stalkers_hurler_body")
		if int(sv.blocked_hits) > blocked0 and corpse_top > 2.0:
			for i in 60: await physics_frame
			break
	var landed := 99.0
	if is_instance_valid(dead) and dead.bodies.get("chest") != null: landed = Vector2((dead.bodies.chest as Node3D).global_position.x - me.x, (dead.bodies.chest as Node3D).global_position.z - me.z).length()
	print("SURVIVE STALKERS hurler body: picked %s, top %.1f m, landed %.1f m from them, blows %d" % [str(picked), corpse_top, landed, int(sv.blocked_hits) - blocked0])
	check(picked, "it picks up a body")
	check(corpse_top > 2.5, "and throws it (%.1f m up)" % corpse_top)
	check(landed < 4.0, "at the survivor (%.1f m off)" % landed)
	check(int(sv.blocked_hits) > blocked0, "and it hits")
	# No body near: a stone.
	for c in sv.corpses.duplicate():
		if is_instance_valid(c): c.queue_free()
	sv.corpses.clear()
	z.set_meta("hurl", {"ph": "", "t": 0.0, "next": 0.0, "body": -1})
	blocked0 = int(sv.blocked_hits)
	var stoned := false
	until = Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < until:
		_stand(me, z.position + Vector3.UP * 1.5)
		await physics_frame
		if not st._stones.is_empty() and not stoned:
			stoned = true
			for i in 12: await physics_frame
			var s: Array = st._stones[0]
			await _side_of_point((s[0] as Node3D).global_position, z.position, "stalkers_hurler_stone")
		if int(sv.blocked_hits) > blocked0: break
	print("SURVIVE STALKERS hurler stone: thrown %s, blows %d" % [str(stoned), int(sv.blocked_hits) - blocked0])
	check(stoned, "with no body near, a stone")
	check(int(sv.blocked_hits) > blocked0, "and it hits")
	_clear()

func _side_of_point(at: Vector3, from: Vector3, label: String) -> void:
	if sv.hud != null: sv.hud.visible = false
	var was := Engine.time_scale
	Engine.time_scale = .02
	var way := Vector3(at.x - from.x, 0, at.z - from.z).normalized()
	var side := way.cross(Vector3.UP)
	game._gun_look(at + side * 6.0 + Vector3.UP * .5 - way * 2.0, at)
	await _shot(label)
	Engine.time_scale = was
	if sv.hud != null: sv.hud.visible = true

# ---------------------------------------------------------------- 7. the Boss Flyer's nights

func _plan() -> void:
	var was: int = sv.night
	var counts := {}
	for night in [4, 5, 6, 10, 15]:
		sv.night = night
		sv._plan_night()
		counts[night] = (sv._specials as Array).filter(func(s: Array) -> bool: return str(s[1]) == "boss_flyer").size()
	print("SURVIVE STALKERS plan: Boss Flyers by night %s" % str(counts))
	check(int(counts[4]) == 0 and int(counts[6]) == 0, "no Boss Flyer on the fourth or sixth night")
	check(int(counts[5]) == 1, "one on the fifth (%d)" % int(counts[5]))
	check(int(counts[10]) == 2 and int(counts[15]) == 3, "two on the tenth, three on the fifteenth (%d, %d)" % [int(counts[10]), int(counts[15])])
	sv.night = was
	sv._specials.clear()

# ---------------------------------------------------------------- 8. loot lands

## Each loot pickup made since `before` (not the day's own, laid meanwhile: area -2): [its key, where it lies, how far
## over the ground, where it is drawn now].
func _new_picks(before: int) -> Array:
	var out: Array = []
	for k in sv.pickups:
		if int(k) < before or int(sv.pickups[k][4]) != -2: continue
		var g: Vector3 = sv.pickups[k][0]
		var n: Node3D = sv._pick_nodes.get(k)
		out.append([k, g, g.y - sv.forest.height_at(g), n.global_position if n != null else Vector3.INF])
	return out

func _loot() -> void:
	sv._break(sv.structures.pieces.keys(), false)
	_night(false)
	var me := _open_spot(9.0)
	_stand(me)
	var a: float = float(sv.forest.approaches[0])
	var out_dir := Vector3(cos(a), 0, sin(a))
	# High in the air (a Flyer shot down 16 m up): it falls, and lies on the ground.
	var before: int = sv._next_pick
	var high: Vector3 = sv.forest.ground(me + out_dir * 6.0) + Vector3.UP * 16.0
	for i in 3: sv._loot(high + Vector3(i * .8, 0, 0), true)
	await frames(3)
	var picks := _new_picks(before)
	var mid := 0
	for p: Array in picks:
		if (p[3] as Vector3).is_finite() and (p[3] as Vector3).y > (p[1] as Vector3).y + 3.0: mid += 1
	await _shot_at(high + out_dir.cross(Vector3.UP) * 9.0 + Vector3.DOWN * 9.0, high + Vector3.DOWN * 6.0, "loot_falling")
	# (The fall is timed by the clock, as every pickup's life is: under --fixed-fps the frames outrun it.)
	var t_drop := Time.get_ticks_msec() + 3000
	for i in 150: await physics_frame
	while Time.get_ticks_msec() < t_drop: await physics_frame
	picks = _new_picks(before)
	var worst := 0.0
	var drawn_off := 0.0
	for p: Array in picks:
		worst = maxf(worst, absf(float(p[2])))
		if (p[3] as Vector3).is_finite(): drawn_off = maxf(drawn_off, (p[3] as Vector3).distance_to(p[1]))
	print("SURVIVE STALKERS loot from 16 m: %d made, %d seen in the air, lying %.2f m off the ground at worst, drawn %.2f m from it" % [picks.size(), mid, worst, drawn_off])
	check(picks.size() == 3 and mid >= 1, "dropped from high up, it is seen falling (%d of %d)" % [mid, picks.size()])
	check(worst < .25 and drawn_off < .05, "and lies on the ground (%.2f m, drawn %.2f m off)" % [worst, drawn_off])
	await _shot_at(sv.forest.ground(high) + out_dir * 3.5 + Vector3.UP * 1.6, sv.forest.ground(high), "loot_landed")
	# Over a wall's top (a climber shot on it): over the side, on the ground.
	_perimeter(1, -1)
	for i in 10: await physics_frame
	var e: Dictionary = sv.jobs.plan[0]
	var wxf: Transform3D = sv.structures.transform_of(e.p)
	before = sv._next_pick
	sv._loot(wxf.origin + Vector3.UP * (load("res://scripts/coop/survive/build.gd").H + .9), true)
	var wp: Array = _new_picks(before)
	var on_top := wp.size() > 0 and (wp[0][1] as Vector3).y > wxf.origin.y + 1.0
	print("SURVIVE STALKERS loot over a wall top (%.2f m): lies %.2f m over the ground at %s" % [wxf.origin.y + load("res://scripts/coop/survive/build.gd").H, float(wp[0][2]) if wp.size() > 0 else -1.0, str(wp[0][1]) if wp.size() > 0 else "-"])
	check(wp.size() == 1 and not on_top and absf(float(wp[0][2])) < .25, "over a wall's top it goes over the side to the ground")
	sv._break(sv.structures.pieces.keys(), false)
	# Over a tree: beside its trunk, on the ground, room to take it.
	var tree := Vector3.INF
	for key in sv.forest._chunks:
		var plan = sv.forest._chunks[key].plan
		if plan == null: continue
		for t: Array in plan["leafy"]:
			var o: Vector3 = (t[1] as Transform3D).origin
			if Vector2(o.x - sv.origin.x, o.z - sv.origin.z).length() < 60.0:
				tree = o
				break
		if tree.is_finite(): break
	if tree.is_finite():
		var worst_t := 0.0
		var cramped := 0
		before = sv._next_pick
		for i in 6: sv._loot(tree + Vector3(cos(i * 1.05) * .3, 14.0, sin(i * 1.05) * .3), true)
		for p: Array in _new_picks(before):
			worst_t = maxf(worst_t, absf(float(p[2])))
			if not sv._room_at(p[1]): cramped += 1
		print("SURVIVE STALKERS loot over a tree at %s: %.2f m off the ground at worst, %d in a trunk" % [str(tree), worst_t, cramped])
		check(worst_t < .3 and cramped == 0, "over a tree it lands beside the trunk (%.2f m, %d in it)" % [worst_t, cramped])
	# A Flyer shot down out of the air: its loot on the ground too (a Boss Flyer's: always some).
	var z = sv._spawn_kind(_ground_near(me + out_dir * 12.0 + Vector3.UP * 2.0), 15000 + 2)
	if z != null:
		z.position.y += 12.0
		for i in 4: await physics_frame
		before = sv._next_pick
		var up: float = z.position.y + float(z.get_meta("f_pivot")) - sv.forest.height_at(z.position)
		sv.damage(1, int(z.key), "spine", z.position + Vector3.UP * 2.5, Vector3.FORWARD, 400.0, 30.0)
		for i in 160: await physics_frame
		var bp := _new_picks(before)
		var bw := 0.0
		for p: Array in bp: bw = maxf(bw, absf(float(p[2])))
		print("SURVIVE STALKERS a Boss Flyer shot %.1f m up: %d things dropped, lying %.2f m off the ground at worst" % [up, bp.size(), bw])
		check(bp.size() >= 4 and bw < .25, "a Boss Flyer shot down in the air: its loot on the ground (%d, %.2f m)" % [bp.size(), bw])
	_clear()

## A picture from `eye` at `at`.
func _shot_at(eye: Vector3, at: Vector3, label: String) -> void:
	if sv.hud != null: sv.hud.visible = false
	var was := Engine.time_scale
	Engine.time_scale = .02
	var lit := _shot_light_on()
	game._gun_look(eye, at)
	await _shot("stalkers_" + label)
	_shot_light_off(lit)
	Engine.time_scale = was
	if sv.hud != null: sv.hud.visible = true

## 0.96: the pictures of what happens at night taken in a dusk light (`shot_light`, 0 day .. 1 night) to be read; the
## light it was put back after.
var shot_light := -1.0
func _shot_light_on() -> Array:
	if shot_light < 0.0: return []
	var was := [sv.phase, sv.light_k]
	sv.phase = "day"
	sv.light_k = shot_light
	sv._light(shot_light)
	return was

func _shot_light_off(was: Array) -> void:
	if was.is_empty(): return
	sv.phase = was[0]
	sv.light_k = was[1]
	sv._light(sv.light_k)

# ---------------------------------------------------------------- 9. the swarm

func _swarm() -> void:
	sv._break(sv.structures.pieces.keys(), false)
	_night(true)
	var was: int = sv.night
	sv.night = 4
	var me := _open_spot(10.0)
	_stand(me)
	var a: float = float(sv.forest.approaches[0])
	# The mix calls for a Flyer: it starts a swarm.
	st._swarm_next = 0.0
	st._swarm_owed = false
	var kind := 3
	for i in 4000:
		kind = st.variant_for(3)
		if kind / 1000 == st.FLYER: break
	check(kind / 1000 == st.FLYER and st._swarm_owed, "the mix calls for a Flyer")
	var lead = sv._spawn_kind(_ground_near(me + Vector3(cos(a), 0, sin(a)) * 24.0 + Vector3.UP * 2.0), kind)
	var more: int = st.swarm(lead)
	check(more == st.swarm_size() - 1, "a swarm of %d follows it (%d more)" % [st.swarm_size(), more])
	# None alone after it: the mix holds them off until the swarm is down and some time has gone.
	var lone := 0
	for i in 3000:
		if st.variant_for(3) / 1000 == st.FLYER: lone += 1
	check(lone == 0, "no Flyer alone while the swarm is up (%d)" % lone)
	var up := 0
	var dives := {}
	var first := {}
	var snapped := false
	var until := Time.get_ticks_msec() + 26000
	while Time.get_ticks_msec() < until:
		_stand(me)
		await physics_frame
		up = 0
		for z in sv.enemies.values():
			if z.dead or int(z.get_meta("sv_st", 0)) != st.FLYER: continue
			up += 1
			var f: Dictionary = z.get_meta("fly", {})
			if str(f.get("ph", "")) == "dive" and not first.has(z.key): first[z.key] = Time.get_ticks_msec()
			if str(f.get("ph", "")) == "dive": dives[z.key] = true
		if up >= st.swarm_size() and not snapped and Time.get_ticks_msec() > until - 19000:
			snapped = true
			var mid := Vector3.ZERO
			for z in sv.enemies.values():
				if not z.dead and int(z.get_meta("sv_st", 0)) == st.FLYER: mid += z.position + Vector3.UP * st.F_PIVOT
			mid /= float(up)
			var back := Vector3(me.x - mid.x, 0, me.z - mid.z).normalized()
			shot_light = .45
			await _shot_at(me + back * 6.0 + Vector3.UP * 1.4, mid, "swarm_sky")
			shot_light = -1.0
		if dives.size() >= st.swarm_size(): break
	var times: Array = first.values()
	times.sort()
	var spread := (int(times[-1]) - int(times[0])) / 1000.0 if times.size() > 1 else 0.0
	print("SURVIVE STALKERS swarm night 4: %d up, %d have dropped, first drops over %.1f s" % [up, dives.size(), spread])
	check(up == st.swarm_size(), "all %d up together (%d)" % [st.swarm_size(), up])
	check(dives.size() >= 3 and spread > 1.0, "they come down one after another (%d over %.1f s)" % [dives.size(), spread])
	sv.night = was
	st._swarm_next = 0.0
	_clear()

# ---------------------------------------------------------------- 10. thrown back

func _knock() -> void:
	sv._break(sv.structures.pieces.keys(), false)
	_night(true)
	var me := _open_spot()
	var a: float = float(sv.forest.approaches[0])
	var z = sv._spawn_kind(_ground_near(me + Vector3(cos(a), 0, sin(a)) * 18.0 + Vector3.UP * 2.0), 12000 + 2)
	var k0: int = st.knocks
	var thrown := 0.0
	var until := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < until and st.knocks == k0:
		_stand(me, z.position + Vector3.UP * 1.25)
		await physics_frame
	for i in 2:
		await physics_frame
		thrown = maxf(thrown, Vector3(game.player._thrown.x, 0, game.player._thrown.z).length())
	print("SURVIVE STALKERS knock: %d, push %s, player thrown at %.1f m/s" % [st.knocks - k0, str(st.last_push), thrown])
	check(st.knocks > k0 and Vector2(st.last_push.x, st.last_push.z).length() > 5.0, "a Flyer's pass that lands throws them back (%.1f m/s)" % Vector2(st.last_push.x, st.last_push.z).length())
	check(thrown > 2.0, "and the player's own game moves them (%.1f m/s)" % thrown)
	_clear()

# ---------------------------------------------------------------- 11. the Boss Flyer

func _boss() -> void:
	sv._break(sv.structures.pieces.keys(), false)
	_night(false)
	# (Out in the clearing, clear of the cabin: the pictures from round it are not taken from inside it.)
	var me := _open_spot(20.0)
	var a: float = float(sv.forest.approaches[0])
	var out_dir := Vector3(cos(a), 0, sin(a))
	var side := out_dir.cross(Vector3.UP)
	# Its look, by day, beside a Flyer.
	var c: Vector3 = sv.forest.to_world(Vector2(cos(a + .9), sin(a + .9)) * 24.0)
	var fl = sv._spawn_kind(_ground_near(c - side * 2.2 + Vector3.UP * 2.0), 12000 + 3)
	var z = sv._spawn_kind(_ground_near(c + side * 1.6 + Vector3.UP * 2.0), 15000 + 3)
	check(z != null, "a Boss Flyer made")
	if z == null: return
	for f in [fl, z]:
		if f == null: continue
		f.asleep = true
		f.position.y += 1.3 * float(f.get_meta("f_scale", 1.0))
		f.rotation.y = atan2(-(sv.origin - c).x, -(sv.origin - c).z)
	check(is_equal_approx(z.hp, st.B_HP) and z.has_meta("sv_boss"), "250 health, one of the wave's bosses (%.0f)" % z.hp)
	check(Specials_label(z) == "Boss Flyer", "its name: %s" % Specials_label(z))
	var cap := 0.0
	var chest: PhysicalBone3D = z.bodies.get("chest")
	if chest != null:
		for ch in chest.get_children():
			if ch is CollisionShape3D and (ch as CollisionShape3D).shape is CapsuleShape3D: cap = ((ch as CollisionShape3D).shape as CapsuleShape3D).radius
	var fcap := 0.0
	if fl != null and fl.bodies.get("chest") != null:
		for ch in (fl.bodies.chest as Node).get_children():
			if ch is CollisionShape3D and (ch as CollisionShape3D).shape is CapsuleShape3D: fcap = ((ch as CollisionShape3D).shape as CapsuleShape3D).radius
	check(fcap > 0.0 and cap > fcap * 1.9, "its hit boxes twice a Flyer's (%.2f to %.2f)" % [cap, fcap])
	if sv.hud != null: sv.hud.visible = false
	await frames(20)
	var mid: Vector3 = (c + Vector3.UP * 2.6)
	var to_c: Vector3 = (sv.origin - c)
	to_c.y = 0
	to_c = to_c.normalized()
	game._gun_look(mid + to_c * 9.0 + Vector3.UP * .6, mid)
	await _shot("stalkers_boss_lineup")
	if sv.hud != null: sv.hud.visible = true
	_clear()
	# In the air: aimed at, it dodges; a round past it, it dodges.
	_night(true)
	z = sv._spawn_kind(_ground_near(me + out_dir * 20.0 + Vector3.UP * 2.0), 15000 + 4)
	var f0: Dictionary = st._fly_state(z)
	f0.ss_next = st.now() + 9999.0
	var until := Time.get_ticks_msec() + 14000
	while Time.get_ticks_msec() < until and int(f0.get("dodges", 0)) < 2:
		_aim(me, z.position + Vector3.UP * float(z.get_meta("f_pivot")))
		await physics_frame
	var aimed_dodges := int(f0.get("dodges", 0))
	print("SURVIVE STALKERS boss: dodged a gun held on it %d times" % aimed_dodges)
	check(aimed_dodges >= 2, "a gun held on it: it throws itself aside (%d)" % aimed_dodges)
	# (Looking away now; rounds past it.)
	var d1 := int(f0.get("dodges", 0))
	var moved := 0.0
	until = Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < until and int(f0.get("dodges", 0)) == d1:
		_aim(me, me - (z.position - me))
		var b: Vector3 = z.position + Vector3.UP * float(z.get_meta("f_pivot"))
		if str(f0.ph) in ["circle", "rise", "pull"]:
			var eye := me + Vector3.UP * 1.55
			sv.shot_line(1, eye, (b + side * 1.8 - eye).normalized())
		var before: Vector3 = b
		await physics_frame
		if int(f0.get("dodges", 0)) > d1:
			for i in 12: await physics_frame
			moved = (z.position + Vector3.UP * float(z.get_meta("f_pivot"))).distance_to(before)
	print("SURVIVE STALKERS boss: a round past it: dodged %s, %.1f m in 0.2 s" % [str(int(f0.get("dodges", 0)) > d1), moved])
	check(int(f0.get("dodges", 0)) > d1, "a round past it: it throws itself aside")
	# The Super Swoop: the warning, then the line: 70 to the survivor in it, thrown along it.
	session.harmless = false
	sv.harmless = false
	session.team[1].hp = 200
	var armor0 = session.team[1].get("armor", 0)
	session.team[1].armor = 0
	f0.ss_next = st.now()
	shot_light = .45
	var warned := false
	var marked := false
	var dusted := false
	var skimmed := false
	var hp0 := 200
	var k0: int = st.knocks
	var low := 99.0
	var snaps := {}
	var near_line := 99.0
	until = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < until:
		session.team[1].hp = maxi(int(session.team[1].hp), 1)
		_aim(me, me - (z.position - me))
		await physics_frame
		var ph := str(f0.ph)
		if ph == "ss_wind":
			if not warned:
				warned = true
				hp0 = int(session.team[1].hp)
				print("SURVIVE STALKERS boss swoop picked with them at %s (player %s, held at %s)" % [str(session.team[1].pos), str(game.player.global_position), str(me)])
			if st.warning(z): marked = true
			if not st._ss_lines.is_empty(): dusted = true
			if f0.t > 1.0 and not snaps.has("warn"):
				snaps.warn = true
				var la: Vector3 = f0.ss_a
				var lb: Vector3 = f0.ss_b
				var ld := (lb - la).normalized()
				await _shot_at(me - ld * 3.0 + ld.cross(Vector3.UP) * 5.0 + Vector3.UP * 2.6, z.position + Vector3.UP * 2.0 - ld * 2.0, "boss_warning")
				await _shot_at(la - ld * 4.0 + Vector3.UP * 1.7, lb, "boss_warning_line")
		if ph == "ss_skim" or ph == "ss_dive":
			var b3: Vector3 = z.position + Vector3.UP * float(z.get_meta("f_pivot"))
			near_line = minf(near_line, b3.distance_to(me + Vector3.UP * 1.0))
		if ph == "ss_skim":
			skimmed = true
			var b2: Vector3 = z.position + Vector3.UP * float(z.get_meta("f_pivot"))
			low = minf(low, b2.y - sv.forest.height_at(b2))
			# (Once it has struck them: a picture moves the player to the camera, out of its line.)
			if not snaps.has("skim") and (f0.ss_hit as Dictionary).has(1) and b2.distance_to(me) < 12.0:
				snaps.skim = true
				var sd: Vector3 = f0.ss_dir
				await _shot_at(me + sd * 3.0 + sd.cross(Vector3.UP) * 4.0 + Vector3.UP * 1.4, b2, "boss_swoop")
		if warned and ph == "pull": break
	var lost := hp0 - int(session.team[1].hp)
	session.harmless = true
	sv.harmless = true
	session.team[1].hp = 200
	session.team[1].armor = armor0
	print("SURVIVE STALKERS boss swoop: warned %s (mark %s, dust %s), skimmed %s at %.1f m, closest to them %.1f m, lost %d, thrown %d %s; line %s -> %s, them at %s" % [str(warned), str(marked), str(dusted), str(skimmed), low, near_line, lost, st.knocks - k0, str(st.last_push), str(f0.get("ss_a")), str(f0.get("ss_b")), str(me)])
	check(warned and marked and dusted, "it warns first: its mark, the dust down its line")
	check(skimmed and low < 2.4, "then skims its line at a man's chest (%.1f m)" % low)
	check(lost == st.B_SS_HIT, "70 to an unarmoured survivor in its line (%d, armour %s off for it)" % [lost, str(armor0)])
	check(st.knocks > k0 and Vector2(st.last_push.x, st.last_push.z).length() > 10.0, "and throws them along it")
	# Shot down: it drops out of the air to the ground.
	until = Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < until and z.position.y + float(z.get_meta("f_pivot")) - sv.forest.height_at(z.position) < 7.0:
		_stand(me)
		await physics_frame
	var up: float = z.position.y + float(z.get_meta("f_pivot")) - sv.forest.height_at(z.position)
	sv.damage(1, int(z.key), "chest", z.position + Vector3.UP * 2.5, Vector3.FORWARD, 400.0, 30.0)
	for i in 200: await physics_frame
	var left: float = _over_surface(z.global_position)
	print("SURVIVE STALKERS boss shot %.1f m up: its feet %.2f m over what it lies on after, %.2f over the earth (fall %s)" % [up, left, z.global_position.y - sv.forest.height_at(z.global_position), str(z.get_meta("f_fall", "none"))])
	check(z.dead and absf(left) < .6, "shot down, it drops to the ground (%.1f m up, %.2f m after)" % [up, left])
	await _side_of(z, "stalkers_boss_dead", 7.0)
	shot_light = -1.0
	# Shot as it skims (its middle at a man's chest, its feet under the ground): it settles onto the ground, not into it.
	var z2 = sv._spawn_kind(_ground_near(me + side * 6.0 + Vector3.UP * 2.0), 15000 + 5)
	if z2 != null:
		var g2: Vector3 = z2.position
		var f2: Dictionary = st._fly_state(z2)
		f2.ss_next = st.now() + 9999.0
		for i in 3: await physics_frame
		z2.position = Vector3(g2.x, sv.forest.height_at(g2) + st.B_SS_SKIM - float(z2.get_meta("f_pivot")), g2.z)
		sv.damage(1, int(z2.key), "chest", z2.position + Vector3.UP * 2.5, Vector3.FORWARD, 400.0, 30.0)
		for i in 60: await physics_frame
		var left2 := _over_surface(z2.global_position)
		print("SURVIVE STALKERS boss shot skimming: %.2f m over what it lies on (fall %s)" % [left2, str(z2.get_meta("f_fall", "none"))])
		check(z2.dead and absf(left2) < .3, "shot as it skims, it lies on the ground, not in it (%.2f m)" % left2)
	_clear()

## How far `p` is over the first thing under it a survivor could stand on (the ground, a floor or stairs, the cabin's
## floors, terrace and steps: survive.gd `_rests_on`); 99 when nothing such is under it within 2 m.
func _over_surface(p: Vector3) -> float:
	var hit: Dictionary = sv.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * .4, p + Vector3.DOWN * 2.0, 2))
	if hit.is_empty() or not sv._rests_on(hit): return 99.0
	return p.y - (hit.position as Vector3).y

func Specials_label(z) -> String: return str(load("res://scripts/coop/survive/specials.gd").label(z))

# ---------------------------------------------------------------- helpers (survive_hunters.gd's)

func _perimeter(levels: int, skip: int) -> void:
	var s = sv.structures
	sv._break(s.pieces.keys(), false)
	var n := 0
	for e: Dictionary in sv.jobs.plan:
		if n == skip:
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

func _free_cell(t: String) -> Dictionary:
	var s = sv.structures
	var best := {}
	var best_d := INF
	for i in range(-4, 5):
		for j in range(-4, 5):
			var p := {"t": t, "i": i, "j": j, "l": 0, "r": 0}
			if s.why_not(p, -1, Vector3.INF, []) != "": continue
			var d: float = s.cell_centre(i, j, 0).distance_to(sv.origin)
			if d < best_d:
				best_d = d
				best = p
	check(not best.is_empty(), "a free cell for a %s" % t)
	return best

func _put(p: Dictionary) -> void:
	var s = sv.structures
	session.team[1].pos = s.transform_of(p).origin + (sv.origin - s.transform_of(p).origin).normalized() * 2.5
	var why: String = sv.try_place(1, p)
	if why != "": print("SURVIVE STALKERS could not place %s: %s" % [str(p), why])
	session.team[1].pos = sv.origin + Vector3(0, .7, 0)
	game.player.global_position = sv.origin + Vector3(0, .7, 0)

func _reset() -> void:
	for k in sv.siege: sv.siege[k] = 0

func _clear() -> void:
	for k in sv.enemies.keys():
		var z = sv.enemies[k]
		sv.enemies.erase(k)
		z.queue_free()
