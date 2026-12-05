extends SceneTree
## Survive the Night (0.93): the five new infected (scripts/coop/survive/hunters.gd), host alone, harmless.
##   godot --path game --resolution 1600x900 --script res://tests/survive_hunters.gd -- --out=<dir> [--only=<part>]
## 1. The mix: from the second night each of the five comes out of the night's rolls, more of them later on.
## 2. Iron Helmet: a round to the head does nothing (and the gun's round stops there); one to the chest does.
## 3. Climber: twice the pace; over a perimeter two walls high (nobody else climbs that) and inside, nothing broken.
## 4. Charger: roars, runs at a survivor in the open (the blow, held off by harmless); into a wall: the wall takes it.
## 5. Burrower: under a perimeter two walls high and up inside, nothing broken; nothing hits it while it is under.
## 6. Breaker: past the survivors to a floodlight, and it is down in a few blows.
## Pictures: each of them standing in daylight (`hunters_lineup*`), a climber on a wall, a charger running, a burrower
## coming up.
var game
var session
var sv
var hunters
var out := "user://survive_hunters"
var only := ""
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SURVIVE HUNTERS CHECK %s %s" % [label, ok])

func frames(n: int) -> void:
	for i in n: await process_frame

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
	hunters = sv.hunters
	session.harmless = true
	sv.night_len = 99999.0
	sv._batch_every = 99999.0
	sv._next_batch = 99999.0
	sv.survive_debug(1, "infinite")
	while sv.jobs.plan.is_empty(): await physics_frame
	# (The game's title card gone first.)
	var wait := Time.get_ticks_msec() + 15000
	while session._chapter_screen != null and session._chapter_screen.visible and Time.get_ticks_msec() < wait: await process_frame
	check(hunters != null, "the mode has its hunters")
	if only == "" or only == "mix": _mix()
	if only == "" or only == "look": await _lineup()
	if only == "" or only == "iron": await _iron()
	if only == "" or only == "climber": await _climber()
	if only == "" or only == "charger": await _charger()
	if only == "" or only == "burrower": await _burrower()
	if only == "" or only == "breaker": await _breaker()
	Engine.time_scale = 1.0
	print("SURVIVE HUNTERS RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

# ---------------------------------------------------------------- 1. the mix

func _mix() -> void:
	var st = sv.structures
	var was: int = sv.night
	for night in [1, 2, 3, 8, 14]:
		sv.night = night
		var got := {}
		for i in 6000:
			var k: int = hunters.variant_for(3)
			var v: int = k / 1000
			got[v] = int(got.get(v, 0)) + 1
		print("SURVIVE HUNTERS mix night %d: %s" % [night, str(got)])
		if night == 1: check(got.size() == 1, "none of them on the first night")
		if night == 2: check(got.has(7) and got.has(8) and not got.has(9) and not got.has(10), "the second night: helmets and climbers only")
		if night == 8:
			check(got.has(9) and got.has(10), "from the third: chargers and burrowers")
			check(not got.has(11), "no breaker while nothing built fights back")
			var share := 1.0 - float(got.get(0, 0)) / 6000.0
			check(share > .12 and share < .3, "night 8: a fair share of them (%.2f)" % share)
	# A floodlight built: the breakers come too.
	_put(_free_cell("floodlight"))
	sv.night = 8
	var b := 0
	for i in 6000:
		if hunters.variant_for(3) / 1000 == 11: b += 1
	check(b > 60, "with a floodlight up, breakers too (%d of 6000)" % b)
	sv._break(st.pieces.keys(), false)
	sv.night = was

# ---------------------------------------------------------------- pictures

func _lineup() -> void:
	sv.phase = "day"
	sv.light_k = 0.0
	sv._light(0.0)
	var a: float = float(sv.forest.approaches[0]) + .9
	var c: Vector3 = sv.forest.to_world(Vector2(cos(a), sin(a)) * 24.0)
	var side := Vector3(-sin(a), 0, cos(a))
	var toward := Vector3(cos(a), 0, sin(a))
	var made: Array = []
	var words := ["iron", "climber", "charger", "burrower", "breaker"]
	for n in words.size():
		var at: Vector3 = sv.ground(c + side * (float(n) - 2.0) * 1.25 + Vector3.UP * 2.0)
		if not at.is_finite(): at = c + side * (float(n) - 2.0) * 1.25
		var z = sv._spawn_kind(at, 1000 * int(hunters.WORDS[words[n]]) + [1, 5, sv.JANITOR_FIRST, 3, 12][n])
		if z == null: continue
		z.asleep = true
		z.rotation.y = atan2(toward.x, toward.z)
		made.append(z)
	check(made.size() == 5, "all five made (%d)" % made.size())
	for z in made: check(z.has_meta("sv_hunt"), "%s dressed as its kind" % hunters.NAMES.get(int(z.get_meta("sv_hunt", 0)), "?"))
	if sv.hud != null: sv.hud.visible = false
	await frames(20)
	var eye: Vector3 = c - toward * 6.2 + Vector3.UP * 1.55
	game._gun_look(eye, c + Vector3.UP * .95)
	await _shot("hunters_lineup")
	# Close: each of them.
	for n in made.size():
		var z = made[n]
		var at2: Vector3 = z.position
		game._gun_look(at2 - toward * 1.45 + Vector3.UP * 1.45 + side * .25, at2 + Vector3.UP * 1.15)
		await _shot("hunters_%s" % words[n])
	# By night, the lineup again (the climber's lamp).
	sv.phase = "night"
	sv.light_k = 1.0
	sv._light(1.0)
	game._gun_look(eye, c + Vector3.UP * .95)
	await frames(10)
	await _shot("hunters_lineup_night")
	sv.phase = "day"
	sv.light_k = 0.0
	sv._light(0.0)
	_clear()
	if sv.hud != null: sv.hud.visible = true

func _shot(label: String) -> void:
	await frames(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .88)
	print("SURVIVE HUNTERS SHOT ", label)

## A picture of `z` from a few metres off to its side.
func _shot_of(z, label: String, off := 4.5, up := 1.4) -> void:
	if sv.hud != null: sv.hud.visible = false
	var fwd := Vector3(-sin(z.rotation.y), 0, -cos(z.rotation.y))
	var side := fwd.cross(Vector3.UP)
	var at: Vector3 = z.position
	var was := Engine.time_scale
	Engine.time_scale = .05
	# (From the side, or round it till nothing stands between: never from inside the cabin.)
	var eye := at + side * off - fwd * 1.5 + Vector3.UP * up
	var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
	for k in 12:
		var a := TAU * float(k) / 12.0
		var e := at + (side * cos(a) - fwd * sin(a)) * off + Vector3.UP * up
		var q := PhysicsRayQueryParameters3D.create(e, at + Vector3.UP * 1.0, 1 | 2)
		var inside := false
		for b: AABB in sv.structures.keepout:
			if b.grow(.3).has_point(e): inside = true
		if not inside and space.intersect_ray(q).is_empty():
			eye = e
			break
	game._gun_look(eye, at + Vector3.UP * 1.0)
	await _shot(label)
	Engine.time_scale = was
	if sv.hud != null: sv.hud.visible = true

# ---------------------------------------------------------------- 2. iron helmet

func _iron() -> void:
	var c: Vector3 = sv.origin + Vector3(14, 0, 0)
	var at: Vector3 = _ground_near(c + Vector3.UP * 2.0)
	var z = sv._spawn_kind(at, 7000 + 2)
	z.asleep = true
	for i in 5: await physics_frame
	var hp0: float = z.hp
	check(is_equal_approx(hp0, hunters.IRON_HP), "an iron helmet's health (%.0f)" % hp0)
	var head: Node3D = z.bodies.get("head")
	var cap: CapsuleShape3D = null
	for ch in head.get_children():
		if ch is CollisionShape3D: cap = (ch as CollisionShape3D).shape as CapsuleShape3D
	check(cap != null and cap.radius >= .139, "its head hit box the helmet's size")
	sv.damage(1, int(z.key), "head", head.global_position, Vector3.FORWARD, 400.0, 80.0, 300.0)
	check(is_equal_approx(z.hp, hp0) and not z.dead, "a round to the head does nothing (%.0f)" % z.hp)
	check(z.severed.is_empty(), "and nothing comes off")
	sv.damage(1, int(z.key), "chest", z.position + Vector3.UP * 1.2, Vector3.FORWARD, 60.0, 40.0)
	check(z.hp < hp0 - 50.0, "one to the chest does (%.0f)" % z.hp)
	# The gun's own round: from the player at its head, the round stops at the helmet (nothing behind it is hit).
	var gun: InteriorGun = game.story.gun
	gun.infinite_ammo = true
	var eye: Vector3 = head.global_position + Vector3(-6, 0, 0)
	game._gun_look(eye, head.global_position)
	session.team[1].pos = game.player.global_position
	var behind = sv._spawn_kind(sv.ground(head.global_position + Vector3(2.5, 1.0, 0)), 4)
	behind.asleep = true
	for i in 20: await physics_frame
	var hp1: float = z.hp
	var hp_b: float = behind.hp
	game.player.aim_offset = Vector2.ZERO
	gun.select("rifle")
	await create_timer(1.0).timeout
	game._gun_look(eye, head.global_position)
	var hits_before: int = int(session.team[1].hits)
	gun.try_fire()
	await create_timer(.6).timeout
	print("SURVIVE HUNTERS iron gun: hp %.0f -> %.0f, behind %.0f -> %.0f, hits %d -> %d, last %s" % [hp1, z.hp, hp_b, behind.hp, hits_before, int(session.team[1].hits), str(gun.last_hit.get("collider", null)) if gun.get("last_hit") is Dictionary else "?"])
	check(z.hp >= hp1 - .5, "the gun's round to its head does nothing")
	check(behind.hp >= hp_b - .5, "and stops there (nothing behind is hit)")
	_clear()

# ---------------------------------------------------------------- 3. climber

func _climber() -> void:
	_perimeter(2, -1)
	for i in 40: await physics_frame
	check(sv.structures.pieces.size() >= sv.jobs.plan.size() * 2, "two walls high round the cabin (%d pieces)" % sv.structures.pieces.size())
	_reset()
	var counted := 0
	var speed_sum := 0.0
	var made: Array = []
	for i in 4:
		var z = _spawn_at(i, 4, 8000 + i)
		if z != null:
			made.append(z)
			speed_sum += float(z.speed)
			counted += 1
	check(counted == 4, "four climbers")
	check(speed_sum / maxf(counted, 1) >= 4.6, "twice the usual pace (%.2f m/s; the usual 1.8-3.15)" % (speed_sum / maxf(counted, 1)))
	var broken0: int = int(sv.siege.broken)
	Engine.time_scale = 2.0
	var snapped := false
	var until := Time.get_ticks_msec() + int(45.0 * 1000.0 / Engine.time_scale)
	var top := 0.0
	while Time.get_ticks_msec() < until:
		session.team[1].pos = sv.origin + Vector3(0, .7, 0)
		for z in made:
			if z.has_meta("climb"):
				var c: Array = z.get_meta("climb")
				top = maxf(top, z.position.y - sv.origin.y)
				if not snapped and int(c[0]) == 0 and z.position.y > sv.origin.y + 2.2:
					snapped = true
					await _shot_of(z, "hunters_climber_wall", 4.2, 2.6)
		if _inside() >= 2: break
		await process_frame
	print("SURVIVE HUNTERS climbers: siege %s, inside %d, highest %.1f m" % [str(sv.siege), _inside(), top])
	check(int(sv.siege.climbs) >= 2, "they climb (%d)" % int(sv.siege.climbs))
	check(top > 4.0, "up a wall two high (%.1f m)" % top)
	check(_inside() >= 1, "and get inside (%d)" % _inside())
	check(int(sv.siege.broken) == broken0, "nothing broken on the way")
	Engine.time_scale = 1.0
	_clear()

# ---------------------------------------------------------------- 4. charger

func _charger() -> void:
	var st = sv.structures
	sv._break(st.pieces.keys(), false)
	_reset()
	# In the open: at the survivor.
	var a: float = float(sv.forest.approaches[0])
	var me: Vector3 = sv.origin + Vector3(cos(a), 0, sin(a)) * 12.0
	me = _ground_near(me + Vector3.UP * 2.0)
	var from: Vector3 = _ground_near(me + Vector3(cos(a), 0, sin(a)) * 16.0 + Vector3.UP * 2.0)
	var z = sv._spawn_kind(from, 9000 + sv.JANITOR_FIRST)
	z.set_meta("ch_next", 0.0)
	var blocked0: int = int(sv.blocked_hits)
	var charged := false
	var fastest := 0.0
	var snapped := false
	var last: Vector3 = z.position
	var until := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < until:
		session.team[1].pos = me + Vector3.UP * .05
		game.player.global_position = me + Vector3.UP * .05
		await physics_frame
		var v: float = Vector2(z.position.x - last.x, z.position.z - last.z).length() * Engine.physics_ticks_per_second
		last = z.position
		if z.has_meta("charge"):
			charged = true
			fastest = maxf(fastest, v)
			var c: Array = z.get_meta("charge")
			if not snapped and int(c[0]) == 1 and float(c[1]) > .35:
				snapped = true
				await _shot_of(z, "hunters_charger_run", 5.0, 1.5)
				last = z.position
		elif charged and int(sv.blocked_hits) > blocked0: break
	print("SURVIVE HUNTERS charger open: charged %s, fastest %.1f m/s, blocked %d" % [str(charged), fastest, int(sv.blocked_hits) - blocked0])
	check(charged, "a charger charges a survivor it sees")
	check(fastest > 7.0, "fast (%.1f m/s)" % fastest)
	check(int(sv.blocked_hits) > blocked0, "and reaches them (the blow, held off)")
	_clear()
	# Into a wall: a lone wall between them.
	_perimeter(1, -1)
	_reset()
	var z2 = _spawn_at(0, 1, 9000 + sv.JANITOR_FIRST, 30.0)
	z2.set_meta("ch_next", 0.0)
	var walls0 := {}
	for id in st.pieces: walls0[id] = float(st.pieces[id].hp)
	var slammed := false
	var until2 := Time.get_ticks_msec() + 22000
	while Time.get_ticks_msec() < until2:
		session.team[1].pos = sv.origin + Vector3(0, .7, 0)
		await physics_frame
		if z2.stun > 1.5 and z2.stun_clip == "knockdown":
			slammed = true
			break
	var lost := 0.0
	for id in walls0:
		if st.pieces.has(id): lost = maxf(lost, float(walls0[id]) - float(st.pieces[id].hp))
		else: lost = maxf(lost, float(walls0[id]))
	print("SURVIVE HUNTERS charger wall: slammed %s, most a wall lost %.0f, siege %s" % [str(slammed), lost, str(sv.siege)])
	check(slammed, "into the wall, and down")
	check(lost >= hunters.CHARGE_WALL - 1.0, "the wall takes the blow (%.0f)" % lost)
	_clear()

# ---------------------------------------------------------------- 5. burrower

func _burrower() -> void:
	_perimeter(2, -1)
	_reset()
	var made: Array = []
	for i in 3:
		var z = _spawn_at(i, 3, 10000 + i * 3)
		if z != null: made.append(z)
	var broken0: int = int(sv.siege.broken)
	Engine.time_scale = 2.0
	var under_hit := false
	var dug := false
	var snapped := false
	var until := Time.get_ticks_msec() + int(50.0 * 1000.0 / Engine.time_scale)
	while Time.get_ticks_msec() < until:
		session.team[1].pos = sv.origin + Vector3(0, .7, 0)
		for z in made:
			if z.has_meta("sv_under") and not under_hit:
				dug = true
				var hp0: float = z.hp
				sv.damage(1, int(z.key), "chest", z.position + Vector3.UP, Vector3.DOWN, 500.0, 50.0)
				under_hit = true
				check(is_equal_approx(z.hp, hp0) and not z.dead, "nothing hits a burrower under the ground")
			if z.has_meta("dig") and not snapped:
				var c: Array = z.get_meta("dig")
				if int(c[0]) == 2 and float(c[1]) > .3:
					snapped = true
					await _shot_of(z, "hunters_burrower_up", 4.0, 1.8)
		var up := 0
		for z in made:
			if _is_inside(z) and not z.has_meta("dig"): up += 1
		if up >= 2: break
		await process_frame
	print("SURVIVE HUNTERS burrowers: dug %s, inside %d, siege %s" % [str(dug), _inside(), str(sv.siege)])
	check(dug, "a burrower goes under")
	check(_inside() >= 1, "and comes up inside (%d)" % _inside())
	check(int(sv.siege.broken) == broken0, "nothing broken")
	var came := 0
	for z in made:
		if _is_inside(z) and not z.has_meta("dig"):
			came += 1
			check(z.position.y > sv.origin.y - .6 and z.visible and not z.has_meta("sv_under"), "up on the ground, drawn, hittable")
	check(came >= 2, "two of them come up inside the walls (%d)" % came)
	Engine.time_scale = 1.0
	_clear()

# ---------------------------------------------------------------- 6. breaker

func _breaker() -> void:
	var st = sv.structures
	_perimeter(1, -1)
	# A floodlight inside the walls, off to the side of the survivor.
	_put(_free_cell("floodlight"))
	var lamp := -1
	for id in st.pieces:
		if str(st.pieces[id].t) == "floodlight": lamp = int(id)
	check(lamp >= 0, "a floodlight up")
	_reset()
	var made: Array = []
	for i in 3:
		var z = _spawn_at(i, 3, 11000 + 12 + i)
		if z != null: made.append(z)
	var hp0: float = float(st.pieces[lamp].hp) if st.pieces.has(lamp) else 0.0
	Engine.time_scale = 2.0
	var until := Time.get_ticks_msec() + int(60.0 * 1000.0 / Engine.time_scale)
	var went_for := false
	while Time.get_ticks_msec() < until:
		session.team[1].pos = sv.origin + Vector3(0, .7, 0)
		for z in made:
			if int(z.get_meta("brk", -1)) == lamp: went_for = true
		if not st.pieces.has(lamp): break
		await process_frame
	var left: float = float(st.pieces[lamp].hp) if st.pieces.has(lamp) else 0.0
	print("SURVIVE HUNTERS breakers: lamp %.0f -> %.0f, siege %s" % [hp0, left, str(sv.siege)])
	check(went_for, "breakers make for the floodlight")
	check(left < hp0 * .5, "and it is down, or nearly (%.0f of %.0f)" % [left, hp0])
	Engine.time_scale = 1.0
	_clear()

# ---------------------------------------------------------------- helpers (survive_siege.gd's)

## The ground at `at` (from 2 m over it), else a little round it: the forest is new each run and a spot can fall on a
## trunk (`sv.ground` then gives nothing and the spawn after it fails).
func _ground_near(at: Vector3) -> Vector3:
	for n in 9:
		var g: Vector3 = sv.ground(at + (Vector3(cos(n * 2.4), 0, sin(n * 2.4)) * (.8 + .4 * n) if n > 0 else Vector3.ZERO))
		if g.is_finite(): return g
	return sv.forest.ground(at)

func _spawn_at(i: int, n: int, kind: int, r := 30.0):
	var a: float = float(sv.forest.approaches[0])
	var off := (float(i) - n * .5) * .12
	var at: Vector3 = sv.forest.to_world(Vector2(cos(a + off), sin(a + off)) * r)
	return sv._spawn_kind(_ground_near(at + Vector3.UP * 2.0), kind)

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

## A cell inside the walls a piece of kind `t` can go on, nearest the cabin (the cabin turns with the forest's seed:
## no fixed cell is free every run).
func _free_cell(t: String) -> Dictionary:
	var st = sv.structures
	var best := {}
	var best_d := INF
	for i in range(-4, 5):
		for j in range(-4, 5):
			var p := {"t": t, "i": i, "j": j, "l": 0, "r": 0}
			if st.why_not(p, -1, Vector3.INF, []) != "": continue
			var d: float = st.cell_centre(i, j, 0).distance_to(sv.origin)
			if d < best_d:
				best_d = d
				best = p
	check(not best.is_empty(), "a free cell for a %s" % t)
	return best

func _put(p: Dictionary) -> void:
	var st = sv.structures
	session.team[1].pos = st.transform_of(p).origin + (sv.origin - st.transform_of(p).origin).normalized() * 2.5
	var why: String = sv.try_place(1, p)
	if why != "": print("SURVIVE HUNTERS could not place %s: %s" % [str(p), why])
	session.team[1].pos = sv.origin + Vector3(0, .7, 0)
	game.player.global_position = sv.origin + Vector3(0, .7, 0)

func _reset() -> void:
	for k in sv.siege: sv.siege[k] = 0

func _clear() -> void:
	for k in sv.enemies.keys():
		var z = sv.enemies[k]
		sv.enemies.erase(k)
		z.queue_free()

func _is_inside(z) -> bool:
	var r: Rect2i = sv.jobs._rect.grow(-2)
	return not z.dead and z.hp > 0 and r.has_point(sv.structures.cell_of(z.position))

func _inside() -> int:
	var n := 0
	for z in sv.enemies.values():
		if _is_inside(z): n += 1
	return n
