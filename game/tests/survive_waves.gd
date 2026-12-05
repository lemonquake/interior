extends SceneTree
## Survive the Night (0.86): the new night and what came with it (host and four squad AI, harmless; rendered for the
## pictures).
##   godot --path game --script res://tests/survive_waves.gd -- --out=<dir>
## 1. Nonstop from every side: a night's batches keep coming until the timer, from many bearings, never past the cap.
## 2. The kinds by the night: the town's only the first nights, others from three, jumpers from four, the boss wave's
##    armored on six, Doctor Lucky on nine, a Titan on ten (two on twenty).
## 3. The Titan: four times the size, its hit boxes where it is drawn (a ray at its head finds its head), 1000 health,
##    its blow 75; the armored: the gear takes most of a round, nothing comes off; a jumper and Doctor Lucky leap.
## 4. Sentry gun: turns, fires from its own belt (0.92: 50, a second's reload from its reserve of 200, loaded by hand
##    with Sentry Gun Ammo or scrap and gunpowder), kills; a spike trap cuts what walks on it and wears down.
## 5. Supply drop: comes down, opened: rounds into the chest, kits, materials round it.
## 6. The mess: items past the soft count get their last minute and go; blood past the counts is trimmed; after the
##    wave the dead and the blood are swept away.
var game
var session
var sv
var out := "user://survive_waves"
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SURVIVE WAVES CHECK %s %s" % [label, ok])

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
	for i in 4: session.add_bot()
	session.start_game()
	for i in 60: await physics_frame
	sv = session.mission
	session.harmless = true
	await _plans()
	await _night()
	await _titan()
	await _armored_and_leaps()
	await _defences()
	await _drop()
	await _mess()
	Engine.time_scale = 1.0
	print("SURVIVE WAVES RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

## The plan of each night (no figures made): batch sizes, the boss waves, the Titan and Doctor Lucky.
func _plans() -> void:
	var rows := {}
	for n in [1, 3, 4, 6, 9, 10, 12, 20]:
		sv.night = n
		sv.night_len = minf(float(sv.TUNE.night_secs) + float(sv.TUNE.night_add) * (n - 1), float(sv.TUNE.night_max))
		sv._plan_night()
		var sp: Array = sv._specials.map(func(s): return s[1])
		rows[n] = [sv._batch_size, sv._batch_every, sv.boss_wave, sp, sv._kinds.size(), sv._jump_share]
		print("SURVIVE WAVES PLAN night %d: batch %d every %.1f s, boss %s, specials %s, %d kinds, jumpers %.2f, cap %d" % [n, sv._batch_size, sv._batch_every, str(sv.boss_wave), str(sp), sv._kinds.size(), sv._jump_share, sv._cap()])
	check(int(rows[1][4]) == 6 and float(rows[1][5]) == 0.0, "night 1: the town's people only, no jumpers")
	check(int(rows[3][4]) > 6, "night 3: other kinds in the mix")
	check(float(rows[3][5]) > 0.0 and float(rows[4][5]) > float(rows[3][5]), "0.92: jumpers from night 3, more on 4 (%.2f, %.2f)" % [float(rows[3][5]), float(rows[4][5])])
	check((rows[3][3] as Array).count("armored") >= 1, "0.92: armored in night 3's mix (%s)" % str(rows[3][3]))
	# 0.92: spitters, screamers and bloaters from night 3 (none before).
	var seen := {}
	for n in [2, 3]:
		sv.night = n
		var k := 0
		for i in 600:
			if sv.extras.variant_for(0) != 0: k += 1
		seen[n] = k
	print("SURVIVE WAVES SPECIALS of 600: night 2 %d, night 3 %d" % [int(seen[2]), int(seen[3])])
	check(int(seen[2]) == 0 and int(seen[3]) > 60, "0.92: specials from night 3 (%d of 600; night 2 %d)" % [int(seen[3]), int(seen[2])])
	check(bool(rows[6][2]) and (rows[6][3] as Array).count("armored") >= 3, "night 6: a boss wave of armored (%d)" % (rows[6][3] as Array).count("armored"))
	check(bool(rows[12][2]) and (rows[12][3] as Array).count("armored") > (rows[6][3] as Array).count("armored"), "night 12: more armored than night 6")
	check((rows[9][3] as Array).count("lucky") == 1, "night 9: Doctor Lucky")
	check((rows[10][3] as Array).count("titan") == 1 and (rows[20][3] as Array).count("titan") == 2, "a Titan on night 10, two on 20")
	check(int(rows[10][0]) > int(rows[1][0]), "batches grow with the night (%d -> %d)" % [int(rows[1][0]), int(rows[10][0])])
	# Per survivor: a squad of one against five.
	sv.night = 5
	sv.night_len = 360.0
	sv._plan_night()
	var five: int = sv._batch_size
	var keep: Dictionary = session.team.duplicate()
	for id in session.team.keys():
		if id != 1: session.team.erase(id)
	sv._plan_night()
	var one: int = sv._batch_size
	for id in keep: session.team[id] = keep[id]
	check(five > one, "a batch for five is bigger than for one (%d vs %d)" % [five, one])
	sv.night = 0
	sv.phase = "day"

## A night, sped up: they keep coming until the timer, from all round, never more on their feet than the cap.
func _night() -> void:
	sv.survive_debug(1, "wave 4")
	Engine.time_scale = 3.0
	while sv.phase != "night": await physics_frame
	var bearings := {}
	var top := 0
	var top_all := 0
	var over_top := 0
	var made_at: Array = []
	var seen := {}
	var jumpers := 0
	var until := Time.get_ticks_msec() + int(90000.0 / Engine.time_scale)
	while Time.get_ticks_msec() < until:
		_hold_squad()
		var up := 0
		var over := 0
		for k in sv.enemies:
			var z = sv.enemies[k]
			if z.dead or z.hp <= 0: continue
			up += 1
			# Made over the cap by design: the night's specials (armored, Titan, Lucky, Boss Flyer) and a Flyer
			# swarm's followers (0.96, stalkers.gd `swarm`; the lead is one of a batch and counts).
			if z.has_meta("sv_armor") or z.has_meta("sv_boss") or int(z.get_meta("f_order", 0)) > 0: over += 1
			if not seen.has(k):
				seen[k] = true
				made_at.append(sv.phase_t)
				var a: float = atan2(z.position.z - sv.origin.z, z.position.x - sv.origin.x)
				bearings[int(floor((a + PI) / (TAU / 8.0))) % 8] = true
				if z.has_meta("sv_jump"): jumpers += 1
		top = maxi(top, up - over)
		top_all = maxi(top_all, up)
		over_top = maxi(over_top, over)
		await physics_frame
	print("SURVIVE WAVES NIGHT made %d in 90 s, most on their feet %d (cap %d; %d with those over it, up to %d over it), bearings %s, jumpers %d" % [seen.size(), top, sv._cap(), top_all, over_top, str(bearings.keys()), jumpers])
	check(seen.size() >= 20, "they keep coming (%d in 90 s)" % seen.size())
	check(bearings.size() >= 4, "from every side (%d of 8 bearings)" % bearings.size())
	check(top <= sv._cap() + 1, "never more than the cap on their feet (%d of %d)" % [top, sv._cap()])
	var late := made_at.filter(func(t): return float(t) > 60.0).size()
	check(late > 0, "still coming late in the night (%d after 60 s)" % late)
	await _shot("night4_siege", sv.origin + Vector3(0, 9, 14), sv.origin + Vector3(0, 0, -20))
	sv.survive_debug(1, "dawn")
	while sv.phase != "day":
		_hold_squad()
		await physics_frame
	check(sv.enemies.values().filter(func(z): return not z.dead and z.hp > 0).is_empty(), "dawn: none left standing")
	Engine.time_scale = 1.0

func _hold_squad() -> void:
	for id in session.team:
		session.team[id].pos = sv.origin + Vector3(float(id % 3), .7, 0)
	game.player.global_position = sv.origin + Vector3(0, .7, 0)

func _clear() -> void:
	for k in sv.enemies.keys():
		var z = sv.enemies[k]
		sv.enemies.erase(k)
		z.queue_free()
	for c in sv.corpses: if is_instance_valid(c): c.queue_free()
	sv.corpses.clear()

## The Titan: its size, where its hit boxes are, its health and blow.
func _titan() -> void:
	_clear()
	sv.phase = "day"
	var at: Vector3 = sv.ground(sv.origin + Vector3(0, 2, -26))
	var z = sv._spawn_kind(at, sv.Specials.encode(sv.JANITOR_FIRST, sv.Specials.TITAN))
	await physics_frame
	check(z != null and z.has_meta("sv_titan"), "a Titan made")
	if z == null: return
	check(is_equal_approx(float(z.hp), 1000.0), "the Titan has 1000 health (%.0f)" % float(z.hp))
	check(int(z.get_meta("net_kind")) >= sv.Specials.VARIANT, "it is sent as a Titan (net_kind %d)" % int(z.get_meta("net_kind")))
	for i in 10: await physics_frame
	var head := (z.bodies as Dictionary).get("head") as Node3D
	var hy: float = head.global_position.y - z.global_position.y if head != null else 0.0
	print("SURVIVE WAVES TITAN head %.2f m up" % hy)
	check(hy > 5.0, "its head is four times as high (%.2f m)" % hy)
	# A ray at the head finds its head's hit box.
	var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
	var from: Vector3 = head.global_position + Vector3(0, 0, 6)
	var q := PhysicsRayQueryParameters3D.create(from, head.global_position + Vector3(0, 0, -2), InteriorZombie.HITBOX)
	var hit := space.intersect_ray(q)
	var bone := str((hit.collider as Node).get_meta("bone", "")) if not hit.is_empty() else ""
	check(bone != "", "a round at its head meets its hit boxes up there (%s)" % bone)
	# A blow lands for 75.
	session.harmless = false
	var before := int(session.team[1].hp)
	session.team[1].pos = z.position + Vector3(0, 0, 2.0)
	sv._hit_player(z, 1)
	# (75, less what the survivor's own armour takes.)
	check(before - int(session.team[1].hp) >= 55, "the Titan's blow lands hard (%d of 75)" % (before - int(session.team[1].hp)))
	session.team[1].hp = 200
	session.harmless = true
	# Its picture: the club, the size beside the cabin.
	z.rotation.y = 0.0
	await _shot("titan", sv.origin + Vector3(6, 3.0, -8), z.position + Vector3(0, 4, 0))
	await _shot("titan_close", z.position + Vector3(4, 6.5, 9), z.position + Vector3(0, 4.5, 0))
	# Shot down: 1000 takes many, nothing comes off while it stands.
	var n := 0
	while z.hp > 0 and n < 200:
		sv.damage(1, z.key, "chest", z.position + Vector3.UP * 4, Vector3.FORWARD, 46.0, 95.0)
		n += 1
	check(n >= 18, "it took %d rifle rounds to the chest" % n)
	await create_timer(2.5).timeout
	await _shot("titan_down", z.global_position + Vector3(5, 4, 7), z.where())
	_clear()

func _armored_and_leaps() -> void:
	var at: Vector3 = sv.ground(sv.origin + Vector3(4, 2, -18))
	var a = sv._spawn_kind(at, sv.Specials.encode(3, sv.Specials.ARMORED))
	await physics_frame
	check(a != null and a.has_meta("sv_armor") and is_equal_approx(float(a.hp), 500.0), "an armored one, 500 health")
	if a != null:
		var was: float = a.hp
		sv.damage(1, a.key, "head", a.position + Vector3.UP * 1.6, Vector3.FORWARD, 100.0, 60.0, 400.0)
		check(was - float(a.hp) < 60.0, "its helmet takes most of a head shot (%.0f of 100)" % (was - float(a.hp)))
		check(not (a.severed as Dictionary).has("head"), "its head stays on under the helmet")
		a.rotation.y = PI * .15
		await _shot("armored", a.position + Vector3(1.5, 1.7, 3.2), a.position + Vector3(0, 1.1, 0))
	_clear()
	# Leaps: a jumper and Doctor Lucky at the squad from a few metres.
	Engine.time_scale = 1.0
	sv.phase = "night"
	for what in ["jumper", "lucky"]:
		var spot: Vector3 = sv.ground(sv.origin + Vector3(0, 2, -16))
		var kind: int = sv.LUCKY_KIND if what == "lucky" else sv.Specials.encode(sv.RUNNER_FIRST, sv.Specials.JUMPER)
		var j = sv._spawn_kind(spot, kind)
		j.set_meta("leap_wait", 0.0)
		var leapt := false
		var until := Time.get_ticks_msec() + 12000
		while Time.get_ticks_msec() < until:
			for id in session.team: session.team[id].pos = sv.ground(sv.origin + Vector3(float(id) * .1, 2, -9))
			if is_instance_valid(j) and j.has_meta("leap"):
				leapt = true
				if what == "lucky": await _shot("lucky_leap", sv.origin + Vector3(5, 2.2, -4), j.position)
				break
			await physics_frame
		check(leapt, "%s leaps at the squad" % what)
		if what == "lucky" and is_instance_valid(j):
			for i in 40: await physics_frame
			await _shot("lucky", j.position + Vector3(2.5, 1.8, 3.5), j.position + Vector3(0, 1.2, 0))
		_clear()
	sv.phase = "day"

## A sentry and a spike trap out in front of the cabin; infected walked at them.
func _defences() -> void:
	_clear()
	var st = sv.structures
	sv.survive_debug(1, "infinite")
	var placed := {}
	for t in ["sentry", "spikes"]:
		for i in range(-6, 7):
			for j in range(-6, 7):
				if placed.has(t): break
				var p := {"t": t, "i": i, "j": j, "l": 0, "r": 0}
				var c: Vector3 = st.cell_centre(i, j, 0)
				if c.distance_to(sv.origin) < 12.0 or (t == "spikes" and placed.has("sentry") and c.distance_to(placed.sentry) < 5.0): continue
				if st.why_not(p, -1, Vector3.INF, []) != "": continue
				session.team[1].pos = c + Vector3(1.5, .7, 0)
				var why: String = sv.try_place(1, p)
				if why == "": placed[t] = c
	check(placed.has("sentry") and placed.has("spikes"), "a sentry and a spike trap placed (%s)" % str(placed.keys()))
	if not placed.has("sentry"): return
	for i in 3: await process_frame
	check(sv.defences.guns.size() == 1, "the sentry's gun is up (%d)" % sv.defences.guns.size())
	var gid: int = sv.defences.guns.keys()[0]
	var full: Array = sv.defences.rounds_of(gid)
	check(int(full[0]) == 50 and int(full[1]) == 200, "0.92: a new one comes with a belt of 50 and 200 in reserve (%s)" % str(full))
	check(is_equal_approx(sv.defences.RANGE, 23.8) and is_equal_approx(sv.defences.FIRE_GAP, .5), "0.92: its reach 23.8 m, a round every .5 s")
	var chest0: int = sv.chest
	var shots0: int = sv.defences.shots
	sv.phase = "night"
	var sp: Vector3 = placed.sentry
	var away: Vector3 = (sp - sv.origin).normalized()
	for i in 4:
		sv._spawn_kind(sv.ground(sp + away * (18.0 + i) + away.cross(Vector3.UP) * (i - 1.5) * 1.6 + Vector3.UP * 2), i)
	var kills0 := int(session.team[1].kills)
	var until := Time.get_ticks_msec() + 20000
	var pictured := false
	while Time.get_ticks_msec() < until:
		_hold_squad()
		if not pictured and sv.defences.shots > shots0 + 3:
			pictured = true
			await _shot("sentry_firing", sp + Vector3(0, 2.2, 0) - away * 3.0 + away.cross(Vector3.UP) * 2.0, sp + away * 10.0)
		if sv.enemies.values().filter(func(z): return not z.dead and z.hp > 0).is_empty(): break
		await physics_frame
	print("SURVIVE WAVES SENTRY shots %d, chest %d -> %d, kills %d" % [sv.defences.shots - shots0, chest0, sv.chest, int(session.team[1].kills) - kills0])
	check(sv.defences.shots > shots0, "the sentry fires on its own (%d)" % (sv.defences.shots - shots0))
	var after: Array = sv.defences.rounds_of(gid)
	check(sv.chest == chest0, "0.92: none out of the Ammo Chest (%d -> %d)" % [chest0, sv.chest])
	check(int(after[0]) + int(after[1]) < 250, "its rounds out of its own belt (%s)" % str(after))
	# The belt run out: a second to feed the next from the reserve.
	sv.defences.ammo[gid] = [0, 120, 0.0]
	var reloads0: int = sv.defences.reloads
	check(not sv.defences.take_round(gid), "an empty belt fires nothing")
	await process_frame
	check(sv.defences.reloads > reloads0, "and is fed again (seen on this game)")
	for i in 70: await physics_frame
	var fed: Array = sv.defences.rounds_of(gid)
	check(int(fed[0]) >= 44 and int(fed[1]) == 70, "after a second: the belt full again, 70 left (%s)" % str(fed))
	# Loaded by hand: Sentry Gun Ammo first, else scrap and gunpowder.
	sv.defences.ammo[gid] = [50, 0, 0.0]
	session.team[1].pos = st.transform_of(st.pieces[gid]).origin + Vector3(1.4, .5, 0)
	session.team[1].sentry_ammo = 75
	var said: String = sv.load_sentry(gid, 1)
	check(int(sv.defences.rounds_of(gid)[1]) == 75 and int(session.team[1].sentry_ammo) == 0, "75 Sentry Gun Ammo loaded (%s)" % said)
	session.team[1].mats.scrap = 1
	session.team[1].mats.powder = 1
	sv.load_sentry(gid, 1)
	check(int(sv.defences.rounds_of(gid)[1]) == 125 and int(session.team[1].mats.scrap) == 0, "and 50 more from 1 scrap and 1 gunpowder (%s)" % str(sv.defences.rounds_of(gid)))
	session.team[1].sentry_ammo = 500
	sv.load_sentry(gid, 1)
	check(int(sv.defences.rounds_of(gid)[1]) == 200 and int(session.team[1].sentry_ammo) == 425, "never past 200 (%s, %d left)" % [str(sv.defences.rounds_of(gid)), int(session.team[1].sentry_ammo)])
	print("SURVIVE WAVES SENTRY AMMO ok: %s" % str(sv.defences.pack()))
	check(int(session.team[1].kills) > kills0, "its kills are its builder's (%d)" % (int(session.team[1].kills) - kills0))
	_clear()
	if placed.has("spikes"):
		var sk: Vector3 = placed.spikes
		var cuts0: int = sv.defences.cuts
		var z = sv._spawn_kind(sv.ground(sk + Vector3(0, 2, 0)), 2)
		for i in 60:
			if is_instance_valid(z): z.position = Vector3(sk.x, z.position.y, sk.z)
			await physics_frame
		if is_instance_valid(z): print("SURVIVE WAVES SPIKE figure dead %s hp %.0f, %.2f m off, %.2f m over" % [str(z.dead), float(z.hp), Vector2(z.position.x - sk.x, z.position.z - sk.z).length(), z.position.y - sk.y])
		else: print("SURVIVE WAVES SPIKE figure gone")
		check(sv.defences.cuts > cuts0, "the spike trap cuts what stands on it (%d)" % (sv.defences.cuts - cuts0))
		var sid := -1
		for id in st.pieces:
			if str(st.pieces[id].t) == "spikes": sid = id
		check(sid >= 0 and float(st.pieces[sid].hp) < st.max_hp("spikes"), "and wears down")
		await _shot("spikes", sk + Vector3(2.5, 2.0, 2.5), sk)
		_clear()
	sv.phase = "day"

func _drop() -> void:
	_clear()
	sv.phase = "night"
	var id: int = sv.supply.drop_now()
	check(id > 0, "a supply drop let go")
	if id <= 0: return
	var land: Vector3 = sv.supply.drops[id][0]
	await create_timer(5.0).timeout
	await _shot("drop_falling", land + (sv.origin - land).normalized() * 14.0 + Vector3.UP * 3.0, land + Vector3.UP * 30.0)
	while not sv.supply.landed(id): await physics_frame
	for i in 30: await physics_frame
	await _shot("drop_landed", land + (sv.origin - land).normalized() * 5.0 + Vector3.UP * 1.9, land + Vector3.UP * .6)
	var chest0: int = sv.chest
	sv.chest = mini(sv.chest, 1200)
	chest0 = sv.chest
	for m in session.team: session.team[m].kits = 0
	session.team[1].pos = land + Vector3(1.0, .5, 0)
	game.player.global_position = session.team[1].pos
	var action: String = sv.candidate(1)
	check(action == "supply%d" % id, "E opens it when next to it (%s)" % action)
	sv.interact(1, action)
	check(float(sv.supply.drops[id][2]) > 0.0, "it is opened")
	check(sv.chest > chest0, "rounds into the Ammo Chest (%d -> %d)" % [chest0, sv.chest])
	check(int(session.team[1].get("sentry_ammo", 0)) >= 100, "0.92: Sentry Gun Ammo for the one who opened it (%d)" % int(session.team[1].get("sentry_ammo", 0)))
	var kitted := 0
	for m in session.team: kitted += 1 if int(session.team[m].kits) >= 1 else 0
	check(kitted == session.team.size(), "an HP kit each (%d of %d)" % [kitted, session.team.size()])
	sv.phase = "day"

func _mess() -> void:
	_clear()
	# Items: past the soft count the oldest get a minute.
	sv.pickups.clear()
	var now := Time.get_ticks_msec() / 1000.0
	for i in 34:
		sv.pickups[9000 + i] = [sv.origin + Vector3(20 + i * .5, 0, 20), "wood", 1, now - 100.0 + i, -2]
	sv._items_wait = 0.0
	sv._items_tick(.1)
	var expiring := 0
	for k in sv.pickups:
		if (sv.pickups[k] as Array).size() > 5: expiring += 1
	check(expiring == 34 - int(sv.TUNE.items_soft), "the oldest past %d get their last minute (%d)" % [int(sv.TUNE.items_soft), expiring])
	for k in sv.pickups:
		var pk: Array = sv.pickups[k]
		if pk.size() > 5: pk[5] = now - 1.0
	sv._items_wait = 0.0
	sv._items_tick(.1)
	check(sv.pickups.size() == int(sv.TUNE.items_soft), "and go when it runs out (%d left)" % sv.pickups.size())
	# Blood: past the counts trimmed; after the wave, swept.
	var blood = session.blood()
	for i in 60:
		var at: Vector3 = sv.origin + Vector3(randf_range(-8, 8), 1.2, randf_range(-8, 8))
		blood.wound(null, null, at, Vector3(randf_range(-1, 1), -1, randf_range(-1, 1)).normalized(), 60.0, false)
	for i in 30: await physics_frame
	var before: int = blood.count()
	sv._mess_wait = 0.0
	sv.TUNE.mess_decals = 10
	sv._mess_tick(.1)
	for i in 20:
		sv._mess_wait = 0.0
		sv._mess_tick(.1)
	print("SURVIVE WAVES MESS decals %d -> %d" % [before, blood.count()])
	check(blood.count() <= 10, "blood past the count is trimmed (%d -> %d)" % [before, blood.count()])
	sv.TUNE.mess_decals = 150
	sv.phase = "dawn"
	sv._mess_tick(.1)
	sv.phase = "day"
	for i in 30:
		sv._mess_tick(.016)
		await process_frame
	check(blood.count() == 0, "after the wave, all of it swept (%d)" % blood.count())

func _shot(label: String, eye: Vector3, look: Vector3) -> void:
	var p: InteriorPlayer = game.player
	p.noclip = true
	p.global_position = eye - Vector3.UP * 1.6
	var to := look - eye
	p.rotation.y = atan2(-to.x, -to.z)
	p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .85)
	print("SURVIVE WAVES SHOT ", label)
	p.noclip = false
