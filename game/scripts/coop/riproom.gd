extends "res://scripts/coop/rip_world.gd"
## 0.73: the Rip Room (mission stage 19; scripts/coop/rip_world.gd lays it down). Built on every peer behind the board
## at Doctor Louie's door, never before. The way (owner, 2026-11-27):
##   the houses: no infected; up through the houses stacked against the far wall to the gallery, the long stair ->
##   the yellow rooms (the stair's shutter drops behind the squad; the houses are put away): runners come from far
##   off and keep coming, a key somewhere, the climbs up the open floors that nothing following can take, the
##   hallway of doors at the top: the key opens one -> the second stair -> the ballroom (its shutter; the yellow rooms
##   put away): runners out of the curtains, terraces, furniture piled to the gallery -> the third stair -> the
##   pastel rooms (shutter; the ballroom put away): bright and cute and empty; one of them standing still facing the
##   wall; the changing rooms; the diving tower to the landing -> the tiled stair -> the atrium (shutter; the pastel
##   rooms put away): its stairs gone, climbed storey by storey while its doors burst open -> the door at the top
##   (for now, the end of the run: floors six and seven come later).
## Host: `host_tick` (where the squad is, the seals, the runners, the zones), `interact`. Every peer: `sync` (the
## shutters, what is put away, the key, the doors, what is drawn from where the viewer is), `steer`.

const RUNNER_KINDS := [87, 88, 89, 90, 91]
const STEPS := [
	["rip_f2", "Climb your way up and out of the first room."],
	["rip_key", "Find the key somewhere in this room."],
	["rip_hall", "Climb up to the hallway at the top."],
	["rip_door", "Find the door the key opens."],
	["rip_f3", "Through the door, and up."],
	["rip_ball", "Find your way up and out of this room."],
	["rip_f4", "Find your way up and out of this room."],
	["rip_watch", "Find your way up and out of this room."],
	["rip_f5", "Find your way up and out of this room."],
	["rip_top", "Climb to the door at the top."],
]
const PROMPTS := {"rip_key": "E  •  Take the key"}
## Where runners come from in the yellow rooms (rip-local), the far ones chosen first.
const F2_SPAWNS := [Vector3(-24, B2, 100), Vector3(24, B2, 150), Vector3(-28, B2, 150), Vector3(20, B2, 94),
	Vector3(24, B2 + 5, 100), Vector3(-26, B2 + 5, 108), Vector3(0, B2 + 5, 150), Vector3(-20, B2 + 5, 140),
	Vector3(26, B2 + 10, 140), Vector3(-26, B2 + 10, 130), Vector3(18, B2 + 10, 96), Vector3(-6, B2 + 10, 150),
	Vector3(26, B2 + 15, 120), Vector3(-20, B2 + 15, 98), Vector3(20, B2 + 15, 150), Vector3(-28, B2 + 15, 140),
	Vector3(-26, B2 + 20, 150), Vector3(26, B2 + 20, 150)]
## The yellow rooms' stairs: [x, z at the foot, z at the head, the floor at the foot].
const F2_STAIRS := [[29.8, 134.0, 143.0, 0], [-29.8, 140.0, 149.0, 1], [29.8, 100.0, 109.0, 2], [-29.8, 137.0, 146.0, 3]]
const BALL_SPAWNS := [Vector3(28.4, B3 + 1.2, 210), Vector3(28.4, B3 + 2.4, 222), Vector3(28.4, B3 + 3.6, 234), Vector3(-28, B3 + 3.6, 244),
	Vector3(20, B3 + 3.6, 246), Vector3(-26, B3 + 2.4, 220), Vector3(28.4, B3, 198)]

var _m
var gone: Array = []
var _seal_t := [0.0, 0.0, 0.0, 0.0]
var _door_t := 0.0
var _tried_seen := 0
var _burst_t := {}
## Host.
var _f2_next := 0.0
var _f2_dead_at: Array = []
var _watcher
var _zones_done := {}
var _top_t := -1.0
var _strand := {}
## 0.74: how many Berserkers this run has met (floors 3 to 5: now and then; by the atrium's second storey always one).
var bz_met := 0
const BZ_CHANCE := .55
var _dropped := false
## Supplies left about each floor (rip-local): ammo and healthkits, a gun at the hallway's end.
const DROPS := [[Vector3(12.2, 3.2, 27.4), "ammo"], [Vector3(11.7, 3.2, 26.4), "kit"],
	[Vector3(-3.0, B2, 94.0), "ammo"], [Vector3(3.0, B2, 94.0), "kit"], [Vector3(-25.6, B2 + 15.0, 119.2), "ammo"],
	[Vector3(24.0, B2 + 10.0, 104.0), "kit"], [Vector3(-34.0, B2 + 20.0, 156.4), "gun"], [Vector3(34.0, B2 + 20.0, 156.4), "ammo"],
	[Vector3(-20.0, B3, 192.0), "ammo"], [Vector3(-6.0, B3 + 10.0, 244.0), "ammo"], [Vector3(6.0, B3 + 10.0, 245.0), "kit"],
	[Vector3(-2.4, B4, 315.0), "ammo"], [Vector3(2.0, B4, 320.6), "kit"],
	[Vector3(0.0, B5, 380.0), "ammo"], [Vector3(-10.0, B5 + 8.4, 370.0), "ammo"], [Vector3(10.0, B5 + 12.6, 384.0), "kit"]]

func build(street: Node3D) -> void:
	var t0 := Time.get_ticks_usec()
	s = street
	name = "Rip Room"
	rng.seed = int(s.get("seed_value") if s.get("seed_value") != null else 508) * 73 + 7301
	build_rip()
	commit(160.0, 160.0)
	print("INTERIOR_COOP_RIP built in %d ms (%d lamps, door %d)" % [int((Time.get_ticks_usec() - t0) / 1000), lamps.size(), right_door])

## (every peer, after `build`) The key on its desk; everything but the houses hidden until it is near.
func after_build(m) -> void:
	_m = m
	key_node = key_mesh()
	key_node.set_meta("never_prune", true)
	key_node.position = world(pv(KEY_AT))
	m.add_child(key_node)
	Shine.apply(key_node)
	for i in roots.size(): roots[i].visible = i <= R_S1
	# 0.77: the stream ring over the whole Rip Room (scripts/coop/stream_ring.gd), on every peer (0.81: a zone of the
	# world ring, scripts/stream_world.gd).
	stream_label = "riproom"
	stream_start(m.session.main if m.session != null else null)

const Shine := preload("res://scripts/pickup_shine.gd")

func spot_w(at: Vector3) -> Vector3: return world(pv(at))
func _local(w: Vector3) -> Vector3: return local(w) - RO

## Which part of the Rip Room a rip-local point is in: 1 the houses, 2 the first stair, 3 the yellow rooms and their
## hallway, 4 behind the right door and the second stair, 5 the ballroom, 6 the third stair, 7 the pastel rooms,
## 8 the tiled stair, 9 the atrium.
static func zone(lp: Vector3) -> int:
	if lp.z < 60.4: return 1
	if lp.z < 89.8: return 2
	if lp.z < 158.6: return 3
	if lp.z < 187.8: return 4
	if lp.z < 248.4: return 5
	if lp.z < 271.8: return 6
	if lp.z < 336.4: return 7
	if lp.z < 353.8: return 8
	return 9

# ---------------------------------------------------------------- objectives and the E key

## (The step after the furthest one done: a beat the squad went past without setting off never holds the line back.)
func objective(flags: Dictionary) -> String:
	var last := -1
	for i in STEPS.size():
		if bool(flags.get(STEPS[i][0], false)): last = i
	return STEPS[mini(last + 1, STEPS.size() - 1)][1]

func prompt(action: String) -> String:
	if action.begins_with("rip_door_"):
		var k := int(action.trim_prefix("rip_door_"))
		if not bool(_m.flags.get("rip_key", false)): return "Locked."
		if int(_m.flags.get("rip_tried", 0)) & (1 << k): return "Not this one."
		return "E  •  Try the key"
	return PROMPTS.get(action, "")

func candidate(at_w: Vector3, flags: Dictionary) -> String:
	var lp := _local(at_w)
	# (0.76.0: within reach across the floor (the key lies on the desk, .8 up): counted with its height it took
	# standing within 1.5 m, and the chair by the desk kept a body further off than that.)
	if zone(lp) == 3 and not bool(flags.get("rip_key", false)) and Vector2(lp.x - KEY_AT.x, lp.z - KEY_AT.z).length() < 1.8 and absf(lp.y + .8 - KEY_AT.y) < 1.2: return "rip_key"
	if zone(lp) == 3 and lp.y > L[4] - .6 and lp.z > HALL_Z0 + .4 and not bool(flags.get("rip_door", false)):
		for k in door_x.size():
			if absf(lp.x - float(door_x[k])) < .9 and HALL_Z1 - lp.z < 1.6: return "rip_door_%d" % k
	return ""

func interact(m, id: int, action: String) -> void:
	var f: Dictionary = m.flags
	if action == "rip_key":
		_flag(m, "rip_key")
	elif action.begins_with("rip_door_"):
		if not bool(f.get("rip_key", false)): return
		var k := int(action.trim_prefix("rip_door_"))
		if k == right_door:
			_flag(m, "rip_door")
			m.nav.forget_box(AABB(world(p(float(door_x[k]) - 1.5, L[4] - .5, HALL_Z1 - 1.5)), Vector3(3.0, 3.0, 3.0)))
			m.session.gather_bots(world(p(float(door_x[k]), L[4], HALL_Z0 + 2.0)))
		else:
			f.rip_tried = int(f.get("rip_tried", 0)) | (1 << k)

func _flag(m, key: String) -> void:
	if bool(m.flags.get(key, false)): return
	m.flags[key] = true
	print("INTERIOR_COOP_RIP ", key)

# ---------------------------------------------------------------- the host's night

func host_tick(m, delta: float, living: Array) -> void:
	var humans: Array = []
	var anyone: Array = []
	for id: int in living:
		var lp := _local(m.session.team[id].pos)
		anyone.append(lp)
		if not m.session.is_bot(id): humans.append(lp)
	var who: Array = humans if not humans.is_empty() else anyone
	var f: Dictionary = m.flags
	if who.is_empty(): return
	if not _dropped:
		_dropped = true
		for d: Array in DROPS: _drop(m, d[0], d[1])
	var least := INF
	for lp: Vector3 in who: least = minf(least, lp.z)
	# The seals: all of the squad through the next floor's door, its shutter down behind them.
	if not bool(f.get("rip_f2", false)) and least > F2_Z0 + .8:
		_flag(m, "rip_f2")
		m.session.gather_bots(world(p(0, B2, F2_Z0 + 2.5)))
		_f2_next = 2.0
	if not bool(f.get("rip_f3", false)) and least > F3_Z0 + .8:
		_flag(m, "rip_f3")
		m.session.gather_bots(world(p(0, B3, F3_Z0 + 2.5)))
		_free_in(m, func(lp: Vector3) -> bool: return lp.z < F3_Z0)
	if not bool(f.get("rip_f4", false)) and least > F4_Z0 + .8:
		_flag(m, "rip_f4")
		m.session.gather_bots(world(p(0, B4, F4_Z0 + 2.5)))
		_free_in(m, func(lp: Vector3) -> bool: return lp.z < F4_Z0)
		_watcher_out(m)
	if not bool(f.get("rip_f5", false)) and least > F5_Z0 + .8:
		_flag(m, "rip_f5")
		m.session.gather_bots(world(p(10, B5, F5_Z0 + 2.5)))
		_free_in(m, func(lp: Vector3) -> bool: return lp.z < F5_Z0)
	for lp: Vector3 in who:
		if zone(lp) == 3 and lp.y > L[4] - .6 and lp.z > HALL_Z0: _flag(m, "rip_hall")
	# The yellow rooms: runners, always some, from as far from the squad as there is.
	if bool(f.get("rip_f2", false)) and not bool(f.get("rip_f3", false)): _f2_tag(m, delta, anyone)
	# The ballroom: they come out of the curtains once the squad is up the first terrace.
	if bool(f.get("rip_f3", false)) and not bool(f.get("rip_ball", false)):
		for lp: Vector3 in who:
			if zone(lp) == 5 and lp.z > 205.0:
				_flag(m, "rip_ball")
				var n := clampi(3 + humans.size(), 4, 7)
				for i in n:
					var at: Vector3 = BALL_SPAWNS[i % BALL_SPAWNS.size()]
					var kind: int = RUNNER_KINDS[rng.randi() % RUNNER_KINDS.size()]
					m.later(func() -> void: _spawn(m, at, kind, true))
				# 0.74: now and then a Berserker up on the pine wall ahead, flat against it, waiting.
				if rng.randf() < BZ_CHANCE: m.later(func() -> void: _berserker(m, Vector3(-29.97, T3[2] + 3.1, 216.0), Vector3(1, 0, 0)))
				break
	# The pastel rooms: the one standing still; once it moves, the changing rooms open.
	if bool(f.get("rip_f4", false)) and not bool(f.get("rip_watch", false)):
		var woke: bool = _watcher == null or not is_instance_valid(_watcher) or _watcher.hp <= 0 or not _watcher.asleep
		for lp: Vector3 in who:
			if lp.distance_to(watcher_at) < 7.0: woke = true
		if woke:
			_flag(m, "rip_watch")
			if _watcher != null and is_instance_valid(_watcher) and _watcher.hp > 0: _watcher.asleep = false
			var bz_here := rng.randf() < BZ_CHANCE
			for i in 2:
				var b: Array = burst_doors[i]
				for j in 2:
					var at: Vector3 = (b[1] as Vector3) + Vector3(0, 0, -.6 + j * 1.2)
					var kind: int = RUNNER_KINDS[rng.randi() % RUNNER_KINDS.size()]
					# (0.74: now and then one of the four is a Berserker.)
					if bz_here and i == 1 and j == 0:
						m.later(func() -> void: _berserker(m, at, Vector3.ZERO, true))
						continue
					m.later(func() -> void: _spawn(m, at, kind, true, true))
				# (0.75: the door opens once they are made behind it: they burst out, never appear in front of anyone.)
				var key := "rip_burst_%d" % i
				m.later(func() -> void: f[key] = true)
	# The atrium: each storey's doors burst open when someone climbs onto it.
	if bool(f.get("rip_f5", false)):
		for lp: Vector3 in who:
			if zone(lp) != 9: continue
			for k in [1, 2, 3, 4]:
				if lp.y > LV[k] - .5 and not _zones_done.has("lv%d" % k):
					_zones_done["lv%d" % k] = true
					for i in range(2, burst_doors.size()):
						var b: Array = burst_doors[i]
						if int(b[3]) != k: continue
						var key := "rip_burst_%d" % i
						# (0.74: a Berserker out of one of the second storey's doors if the run has met none yet, and
						# now and then out of one of the fourth's.)
						var bz_here: bool = (k == 2 and bz_met == 0) or (k == 4 and rng.randf() < BZ_CHANCE * .6)
						for j in clampi(1 + int(humans.size() / 2), 1, 3):
							var kind: int = RUNNER_KINDS[rng.randi() % RUNNER_KINDS.size()]
							var at: Vector3 = b[1]
							if bz_here and j == 0:
								bz_here = false
								m.later(func() -> void: _berserker(m, at, Vector3.ZERO, true))
								continue
							m.later(func() -> void: _spawn(m, at, kind, true, true))
						m.later(func() -> void: f[key] = true)
		_unreachable(m, delta, who)
		# The top: everyone at the door to the sixth floor.
		var at_top := 0
		for lp: Vector3 in who:
			if lp.y > LV[4] - .5 and Vector2(lp.x - END_DOOR.x, lp.z - END_DOOR.z).length() < 5.0: at_top += 1
		if at_top == who.size() and not bool(f.get("rip_top", false)):
			_flag(m, "rip_top")
			_top_t = 2.5
	if _top_t > 0.0:
		_top_t -= delta
		if _top_t <= 0.0: m._win_riproom()

## Runners in the yellow rooms: a few at first, then one more 6-9 s after each goes down, from the spot furthest
## from everyone (never within 24 m of anyone), until the right door is open.
func _f2_tag(m, delta: float, anyone: Array) -> void:
	if bool(m.flags.get("rip_door", false)): return
	var want := clampi(3 + 2 * _humans(m), 5, 10)
	var alive := 0
	for z in m.enemies.values():
		if is_instance_valid(z) and z.hp > 0 and int(z.get_meta("kind", -1)) in RUNNER_KINDS and zone(_local(z.position)) == 3: alive += 1
	_f2_next -= delta
	if _f2_next > 0.0 or alive + m._later.size() >= want: return
	_f2_next = rng.randf_range(6.0, 9.0) if alive >= 3 else 1.2
	var best := Vector3.INF
	var far := 0.0
	for sp: Vector3 in F2_SPAWNS:
		var d := INF
		for lp: Vector3 in anyone: d = minf(d, lp.distance_to(sp))
		if d > far:
			far = d
			best = sp
	if not best.is_finite() or far < 24.0: return
	var kind: int = RUNNER_KINDS[rng.randi() % RUNNER_KINDS.size()]
	var at := best + Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0))
	m.later(func() -> void: _spawn(m, at, kind, true))

func _humans(m) -> int:
	var n := 0
	for id: int in m.session.team:
		if not m.session.is_bot(id): n += 1
	return maxi(1, n)

## In the atrium the stairs are gone: one left on a storey below everyone for long enough is let go (it can never
## reach them, and the next storey's doors bring others).
func _unreachable(m, delta: float, who: Array) -> void:
	var low := INF
	for lp: Vector3 in who: low = minf(low, lp.y)
	for k in m.enemies.keys():
		var z = m.enemies[k]
		if not is_instance_valid(z) or z.hp <= 0: continue
		var lp := _local(z.position)
		if zone(lp) != 9 or lp.y > low - (9.0 if z.has_meta("bz") else 3.0):
			_strand.erase(k)
			continue
		_strand[k] = float(_strand.get(k, 0.0)) + delta
		if float(_strand[k]) > 14.0:
			z.queue_free()
			m.enemies.erase(k)
			_strand.erase(k)

func _watcher_out(m) -> void:
	var wp: Vector3 = m.ground(world(pv(watcher_at)) + Vector3.UP * .4)
	if not wp.is_finite(): wp = world(pv(watcher_at))
	# (0.75: placed to wait: made there only when nobody sees the spot.)
	m.spawn_lurker(wp, RUNNER_KINDS[rng.randi() % RUNNER_KINDS.size()], true, func(z) -> void:
		z.idle_mode = "wander"
		z.wander_wait = 99999.0
		z.home = z.position
		z.rotation.y = -PI * .5
		_watcher = z)

## `door`: out of a door that bursts (0.75: made behind it while it is shut, unseen, however close anyone stands).
func _spawn(m, at: Vector3, kind: int, awake: bool, door := false) -> void:
	var wp: Vector3 = m.ground(world(pv(at)) + Vector3.UP * .6)
	if not wp.is_finite(): wp = world(pv(at))
	if door:
		var dress := func(z) -> void: z.asleep = not awake
		m.spawn_lurker(wp, kind, not awake, dress, 0.0)
		return
	var z = m.spawn(wp, not awake, false, kind)
	if z == null: return
	z.asleep = not awake

## 0.74: a Berserker at `at` (rip-local); `n`: made flat against the wall there, its normal `n`, waiting.
func _berserker(m, at: Vector3, n := Vector3.ZERO, door := false) -> void:
	if m.berserk == null: return
	bz_met += 1
	if n != Vector3.ZERO:
		# (0.75: flat on its wall, waiting: made there only when nobody sees that wall.)
		var wall: Vector3 = world(pv(at))
		m.spawn_lurker(wall, m.BERSERKER, false, func(z) -> void:
			m.berserk.cling(z, wall, n, 2.0)
			print("INTERIOR_COOP_RIP berserker on the wall at ", at))
		return
	var wp: Vector3 = m.ground(world(pv(at)) + Vector3.UP * .6)
	if not wp.is_finite(): wp = world(pv(at))
	if door:
		var said := func(_z) -> void: print("INTERIOR_COOP_RIP berserker out at ", at)
		m.spawn_lurker(wp, m.BERSERKER, false, said, 0.0)
		return
	var z = m.spawn(wp, false, false, m.BERSERKER)
	if z != null: print("INTERIOR_COOP_RIP berserker out at ", at)

func _drop(m, at: Vector3, kind: String) -> void:
	var dp: Vector3 = m.ground(world(pv(at)) + Vector3.UP * .4)
	if not dp.is_finite(): dp = world(pv(at))
	m.next_drop += 1
	match kind:
		"gun":
			var wid := InteriorArsenal.pick(rng)
			var mag := int(InteriorArsenal.stats(wid).get("mag", 12))
			m.drops[m.next_drop] = [dp, "weapon:" + wid, [mag, true, mag * 2]]
		"kit": m.drops[m.next_drop] = [dp, "healthkit:medium"]
		_: m.drops[m.next_drop] = [dp, "ammo:large"]

func _free_in(m, here: Callable) -> void:
	for k in m.enemies.keys():
		var z = m.enemies[k]
		if not is_instance_valid(z) or z.has_meta("boss"): continue
		if here.call(_local(z.position)):
			z.queue_free()
			m.enemies.erase(k)

# ---------------------------------------------------------------- every peer

func sync(flags: Dictionary, delta: float, viewer := Vector3.INF) -> void:
	_lamps_tick(flags)
	# The shutters, the floors behind them put away.
	var seals_list := [[seal_s1, "rip_f2", [R_F1, R_S1], "the houses"], [seal_s2, "rip_f3", [R_F2, R_S2], "the yellow rooms"],
		[seal_s3, "rip_f4", [R_F3, R_S3], "the ballroom"], [seal_s4, "rip_f5", [R_F4, R_S4], "the pastel rooms"]]
	for i in seals_list.size():
		var sl: Array = seals_list[i]
		if not bool(flags.get(sl[1], false)) or _seal_t[i] >= 1.0: continue
		var n: Node3D = sl[0]
		if _seal_t[i] == 0.0:
			sound(n.global_position, "res://assets/audio/siege/rattle.ogg", 4.0, 14.0)
			(n.get_meta("shape") as CollisionShape3D).disabled = false
		_seal_t[i] = move_toward(_seal_t[i], 1.0, delta / 1.6)
		var to: Vector3 = n.get_meta("drop_to")
		var from := to + Vector3.UP * (2.6 + 2.7)
		n.position = from.lerp(to, _seal_t[i] * _seal_t[i])
		if _seal_t[i] >= 1.0:
			sound(n.global_position, "res://assets/audio/sfx/impactMetal_heavy_001.ogg", 4.0, 14.0)
			_put_away(sl[2], str(sl[3]))
	# The key gone from its desk.
	if key_node != null and key_node.visible and bool(flags.get("rip_key", false)):
		key_node.visible = false
		if viewer.is_finite() and viewer.distance_to(key_node.global_position) < 8.0: sound(key_node.global_position, "res://assets/audio/sfx/key_pickup.ogg", -2.0, 4.0)
	# A wrong door tried: the handle rattles. The right one: the lock turns and it swings in.
	var tried := int(flags.get("rip_tried", 0))
	if tried != _tried_seen:
		var fresh := tried & ~_tried_seen
		_tried_seen = tried
		for k in DOORS:
			if fresh & (1 << k): sound(world(p(float(door_x[k]), L[4] + 1.0, HALL_Z1)), "res://assets/audio/sfx/gun_dry.ogg", 2.0, 6.0)
	if bool(flags.get("rip_door", false)) and _door_t < 1.0 and right_leaf != null:
		if _door_t == 0.0:
			sound(world(p(float(door_x[right_door]), L[4] + 1.0, HALL_Z1)), "res://assets/audio/sfx/lock_turn.ogg", 4.0, 8.0)
			sound(world(p(float(door_x[right_door]), L[4] + 1.0, HALL_Z1)), "res://assets/audio/nichols/door_open_b.ogg", 2.0, 10.0)
		_door_t = move_toward(_door_t, 1.0, delta / 1.4)
		right_leaf.rotation.y = -1.7 * smoothstep(0.0, 1.0, _door_t)
	# Doors thrown open from behind (the changing rooms, the atrium's).
	for i in burst_doors.size():
		if not bool(flags.get("rip_burst_%d" % i, false)): continue
		var t: float = _burst_t.get(i, 0.0)
		if t >= 1.0: continue
		var leaf: Node3D = burst_doors[i][0]
		if t == 0.0:
			sound(leaf.global_position + Vector3.UP, "res://assets/audio/siege/bang_b.ogg", 6.0, 16.0)
			sound(leaf.global_position + Vector3.UP, "res://assets/audio/zombies/scream_%d.ogg" % (1 + i % 3), 2.0, 22.0)
		t = move_toward(t, 1.0, delta / .35)
		_burst_t[i] = t
		var side := -1.0 if leaf.global_position.x > world(RO).x else 1.0
		leaf.rotation.y = side * 1.75 * t
	if not viewer.is_finite(): return
	_view(_local(viewer))
	stream_tick(viewer + Vector3.UP * 1.6)

## Roots put away on every peer: hidden, stopped, their colliders gone with them, their meshes let go of a little each
## frame; the dead lying there freed.
func _put_away(list: Array, label_text: String) -> void:
	var t := Time.get_ticks_usec()
	for r: int in list:
		if r in gone: continue
		gone.append(r)
		roots[r].visible = false
		roots[r].process_mode = Node.PROCESS_MODE_DISABLED
		bodies[r].process_mode = Node.PROCESS_MODE_DISABLED
		if _m != null:
			_m._free_stack.append(roots[r])
			_m._free_stack.append(bodies[r])
	if _m == null: return
	var z_lim := 0.0
	for r: int in list: z_lim = maxf(z_lim, [60.4, 89.8, 158.6, 187.8, 248.4, 271.8, 336.4, 353.8, 999.0][r])
	for lst: Array in [_m.victims, _m.corpses]:
		for i in range(lst.size() - 1, -1, -1):
			var fig = lst[i]
			if not is_instance_valid(fig): continue
			var lp := _local(fig.where())
			if lp.z < z_lim and lp.x > -60.0 and lp.x < 60.0 and lp.y > -10.0:
				fig.queue_free()
				lst.remove_at(i)
	print("INTERIOR_COOP_RIP put away %s (%.1f ms)" % [label_text, (Time.get_ticks_usec() - t) / 1000.0])

## What is drawn from where the viewer is: their own part and what can be seen into from it.
func _view(v: Vector3) -> void:
	if has_meta("hold_view"): return
	var vis := []
	vis.resize(roots.size())
	vis.fill(false)
	match zone(v):
		1:
			vis[R_F1] = true
			vis[R_S1] = v.z > 46.0 and v.y > 12.0
		2:
			vis[R_S1] = true
			vis[R_F1] = v.z < 70.0
			vis[R_F2] = v.z > 80.0
		3:
			vis[R_F2] = true
			vis[R_S1] = v.z < 98.0 and v.y < B2 + 4.0
			vis[R_S2] = bool(_m.flags.get("rip_door", false)) and v.y > L[4] - 1.0
		4:
			vis[R_S2] = true
			vis[R_F2] = v.z < 172.0
			vis[R_F3] = v.z > 178.0
		5:
			vis[R_F3] = true
			vis[R_S2] = v.z < 194.0
			vis[R_S3] = v.z > 236.0 and v.y > MEZ - 2.0
		6:
			vis[R_S3] = true
			vis[R_F3] = v.z < 256.0
			vis[R_F4] = v.z > 262.0
		7:
			vis[R_F4] = true
			vis[R_S3] = v.z < 280.0
			vis[R_S4] = v.z > 326.0 and v.y > UP4 - 2.0
		8:
			vis[R_S4] = true
			vis[R_F4] = v.z < 342.0
			vis[R_F5] = v.z > 346.0
		_:
			vis[R_F5] = true
			vis[R_S4] = v.z < 360.0
	for g: int in gone: vis[g] = false
	for i in roots.size():
		if roots[i].visible != vis[i]: roots[i].visible = vis[i]

# ---------------------------------------------------------------- the way, for the infected and the squad AI

## In the yellow rooms the only ways between the open floors for anything that cannot climb are the four stairs:
## a runner after someone on another floor makes for the nearest stair that leads that way.
func steer(from_w: Vector3, to_w: Vector3, flags: Dictionary) -> Vector3:
	var f := _local(from_w)
	var t := _local(to_w)
	if zone(f) != 3 or zone(t) != 3 or f.z > F2_Z1 or t.z > F2_Z1 + 5.0: return to_w
	var fl := _level(f.y)
	var tl := _level(t.y)
	if fl == tl: return to_w
	# On a stair: on to its far end.
	for st: Array in F2_STAIRS:
		if absf(f.x - float(st[0])) < 2.0 and f.z > float(st[1]) - 1.0 and f.z < float(st[2]) + 1.0 and f.y > L[int(st[3])] - .5 and f.y < L[int(st[3]) + 1] + .5:
			var up: bool = tl > int(st[3])
			return world(p(float(st[0]), L[int(st[3]) + 1] if up else L[int(st[3])], float(st[2]) + 1.6 if up else float(st[1]) - 1.6))
	var best := Vector3.INF
	for st: Array in F2_STAIRS:
		var foot := int(st[3])
		if tl > fl and foot == fl: best = p(float(st[0]), L[foot], float(st[1]) - 1.2)
		elif tl < fl and foot + 1 == fl: best = p(float(st[0]), L[foot + 1], float(st[2]) + 1.2)
	return world(best) if best.is_finite() else to_w

static func _level(y: float) -> int:
	var k := 0
	for i in L.size():
		if y > float(L[i]) - .8: k = i
	return k

# ---------------------------------------------------------------- debug

## (host, debug) The Rip Room done as play would do it: to the door at the top.
func debug_finish(m) -> void:
	debug_settle(m, STEPS.map(func(st: Array) -> String: return st[0]))
	_top_t = .05

## (host, debug) A jump into the Rip Room: its flags up to there set, the shutters behind down, the floors behind put
## away, the key and the right door as play would leave them.
func debug_settle(m, upto: Array) -> void:
	var f: Dictionary = m.flags
	for k: String in upto: f[k] = true
	if "rip_f2" in upto: _f2_next = 2.0
	if "rip_ball" in upto: _zones_done["ball"] = true
	if "rip_f4" in upto and not ("rip_watch" in upto) and _watcher == null: _watcher_out(m)
	if "rip_watch" in upto:
		for i in 2: f["rip_burst_%d" % i] = true
	if "rip_top" in upto:
		for k in [1, 2, 3, 4]: _zones_done["lv%d" % k] = true
