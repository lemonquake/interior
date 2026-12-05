extends "res://scripts/coop/bots.gd"
## Survive the Night PvP (0.88, host): the AI of both sides. They play by the players' rules: the same random three
## weapons, their own rounds flown through the air (speed, drag, drop) and weighed where they land, the same pieces to
## build with, the same loot. What they know is what they have seen (a cone ahead, a line to it, how far the light lets
## them), what they have heard (shots near enough), and what their own side has just called out.
##
## - The preparation: they raise their base's ring (a plan per side: walls, sandbags, slotted walls, ways out left open).
## - The round: attackers by three ways (the middle, the two ridges), marksmen to the lookouts and the glades, guards at
##   home. Seen: they stop or side-step, settle the sights and fire in bursts or single shots by the weapon and the
##   distance, leading a runner and holding over for the drop. Lost: they go to where it was, or throw a grenade there.
##   Hurt and alone: a healthkit. Near the end of the time the side with fewer alive has to come out; the other holds.
## - Skill (the host's setting) is how soon they react, how close their first rounds go and how fast they settle.
##
## Ways: a 1.5 m grid over the arena (AStarGrid2D, one per side: a side's own gates are open to it), the trunks, the
## landmarks, the cabins and everything built marked on it.

const CELL := 1.5
const GR := 138
const SKILLS := [
	{"react": .75, "err": .05, "settle": .75, "dmg": .55, "turn": 4.5, "head": .04, "gap": 1.35},
	{"react": .48, "err": .034, "settle": 1.05, "dmg": .75, "turn": 6.5, "head": .09, "gap": 1.1},
	{"react": .32, "err": .022, "settle": 1.5, "dmg": .9, "turn": 9.0, "head": .16, "gap": 1.0},
	{"react": .22, "err": .014, "settle": 2.1, "dmg": 1.0, "turn": 12.0, "head": .25, "gap": .92}]

class Fighter extends Bot:
	var side := 0
	var still := 0                # physics ticks stood still on the floor without a slide (see _walk)
	var role := "attack"          # attack, snipe, guard
	var lane := 0
	var way: Array = []
	var wi := 0
	var foe := 0
	var foe_at := Vector3.INF
	var foe_vel := Vector3.ZERO
	var foe_seen := -100.0
	var foe_first := 0.0
	var sees := false
	var err := Vector2.ZERO
	var err_to := Vector2.ZERO
	var err_wait := 0.0
	var arms := {}
	var ammo := {}
	var cur := "rifle"
	var swap_left := 0.0
	var nades := 2
	var nade_wait := 6.0
	var strafe := 0.0
	var strafe_wait := 0.0
	var crouch := false
	var heard_at := Vector3.INF
	var heard_t := -100.0
	var pts := PackedVector3Array()
	var pts_goal := Vector3.INF
	var pts_wait := 0.0
	var build: Dictionary = {}
	var build_wait := 0.0
	var post := Vector3.INF
	var post_wait := 0.0
	var head_aim := false
	var stun := 0.0
	var goal_kind := ""

class Rnd:
	var by := 0
	var side := 0
	var from: Vector3
	var dir: Vector3
	var p: Dictionary
	var t := 0.0
	var s := 0.0
	var reach := 400.0
	var dmg := 1.0
	var weapon := ""

var grids: Array[AStarGrid2D] = []
var _marks: Array = [[], []]
var _rev := -1
var _rounds: Array[Rnd] = []
var intel := [{}, {}]             # side -> {foe id: [where, when]}
var plans := [[], []]
var _claimed := {}
var _path_turn := 0
var _prev := {}                   # id -> where they were last think (how fast they go)
var rounds_flown := 0
var fired_shots := 0

func setup(owner_session) -> void:
	super.setup(owner_session)
	_make_grids()
	for side in 2: _make_plan(side)

func skill() -> Dictionary: return SKILLS[clampi(int(mission.rules.get("skill", 1)), 0, 3)]

func add(id: int, at: Vector3) -> void:
	var b := Fighter.new()
	b.id = id
	b.index = bots.size()
	b.side = session.side_of(id)
	b.gun = RIFLE
	b.think = randf() * THINK
	b.body = CharacterBody3D.new()
	b.body.name = "Bot %d" % -id
	b.body.collision_layer = 0
	b.body.collision_mask = 2
	b.body.floor_snap_length = .4
	b.body.floor_max_angle = deg_to_rad(52.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .26
	capsule.height = 1.0
	shape.shape = capsule
	shape.position.y = .52
	b.body.add_child(shape)
	add_child(b.body)
	b.body.global_position = at
	b.last_at = at
	b.dest = at
	b.yaw = float(session.team[id].yaw)
	session.team[id].armor = 0
	session.team[id].gear = []
	bots[id] = b

## A round begins for it: at its spawn, with a new three (or what it lived with, filled).
func respawn(id: int, at: Vector3, yaw: float, arms: Dictionary) -> void:
	var b: Fighter = bots.get(id)
	if b == null: return
	b.body.global_position = at + Vector3.UP * .05
	b.body.velocity = Vector3.ZERO
	b.body.reset_physics_interpolation()
	b.yaw = yaw
	b.pitch = 0.0
	b.foe = 0
	b.sees = false
	b.foe_seen = -100.0
	b.heard_t = -100.0
	b.pts.clear()
	b.way.clear()
	b.wi = 0
	b.build = {}
	b.post = Vector3.INF
	b.nades = 2
	b.stuck = 0.0
	b.stun = 0.0
	b.down_said = false
	b.goal_kind = ""
	if not arms.is_empty(): b.arms = arms.duplicate()
	for cls: String in b.arms:
		var size := int(InteriorGunFx.figures(str(b.arms[cls])).mag)
		b.ammo[cls] = [size, size * 5]
	b.reload_left = 0.0
	b.cur = "rifle"
	b.side = session.side_of(id)
	# What it is for this round: one in five a marksman, one in five at home, the rest by the three ways.
	var rank := 0
	for other: int in bots:
		if other > id and bots[other].side == b.side: rank += 1
	b.role = "attack"
	if rank % 5 == 3: b.role = "snipe"
	elif rank % 5 == 4: b.role = "guard"
	b.lane = (rank + mission.round_no) % 3
	_lane_way(b)

func belongings(id: int) -> Array:
	var b: Fighter = bots.get(id)
	var out: Array = []
	if b == null: return out
	for cls: String in b.arms:
		var a: Array = b.ammo.get(cls, [0, 0])
		out.append(["weapon:" + str(b.arms[cls]), 1, [int(a[0]), true, int(a[1])]])
	if b.nades > 0: out.append(["grenade", b.nades])
	if randf() < .5: out.append(["attach:" + str(InteriorItems.ATTACHMENTS.keys()[randi() % InteriorItems.ATTACHMENTS.size()]), 1])
	return out

# ---------------------------------------------------------------- the ways

func _cell(at: Vector3) -> Vector2i: return Vector2i(roundi((at.x - mission.origin.x) / CELL), roundi((at.z - mission.origin.z) / CELL))
func _at(c: Vector2i) -> Vector3:
	var w: Vector3 = mission.origin + Vector3(c.x * CELL, 0, c.y * CELL)
	w.y = mission.forest.height_at(w)
	return w

func _make_grids() -> void:
	var t0 := Time.get_ticks_usec()
	var f = mission.forest
	var solid := {}
	var far: float = (f.PLAY_R - 3.0) / CELL
	for nb: Array in f.nav_blocks: _disc(solid, nb[0], float(nb[1]) + .4)
	for key in f._chunks:
		var plan = f._chunks[key].plan
		if plan == null: continue
		# (0.95: each trunk where it is drawn and as wide as its solid, forest.gd `trunk_disc`; the palms too.)
		for kind in ["canopy", "bamboo", "leafy", "palm"]:
			for t: Array in plan[kind]:
				var disc: Array = f.trunk_disc(t)
				var at: Vector2 = disc[0]
				_disc(solid, at + Vector2(f.ORIGIN.x - mission.origin.x, f.ORIGIN.z - mission.origin.z), float(disc[1]) + .3)
	for b: AABB in mission.structures.keepout:
		var g := b.grow(.45)
		for x in range(int(floor((g.position.x - mission.origin.x) / CELL)), int(ceil((g.end.x - mission.origin.x) / CELL)) + 1):
			for z in range(int(floor((g.position.z - mission.origin.z) / CELL)), int(ceil((g.end.z - mission.origin.z) / CELL)) + 1):
				if absf(x * CELL - (g.get_center().x - mission.origin.x)) <= g.size.x * .5 and absf(z * CELL - (g.get_center().z - mission.origin.z)) <= g.size.z * .5: solid[Vector2i(x, z)] = true
	for side in 2:
		var g2 := AStarGrid2D.new()
		g2.region = Rect2i(-GR, -GR, GR * 2 + 1, GR * 2 + 1)
		g2.cell_size = Vector2.ONE * CELL
		g2.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g2.jumping_enabled = true
		g2.update()
		for x in range(-GR, GR + 1):
			# (Outside the ring nothing walks: whole runs of a column at once.)
			var h := int(sqrt(maxf(far * far - float(x * x), 0.0))) if absf(x) < far else -1
			if h < 0: g2.fill_solid_region(Rect2i(x, -GR, 1, GR * 2 + 1), true)
			else:
				g2.fill_solid_region(Rect2i(x, -GR, 1, maxi(GR - h, 0)), true)
				g2.fill_solid_region(Rect2i(x, h, 1, maxi(GR - h + 1, 0)), true)
		for c: Vector2i in solid:
			if g2.is_in_boundsv(c): g2.set_point_solid(c, true)
		grids.append(g2)
	print("PVP_WAYS %.0f ms, %d blocked cells" % [(Time.get_ticks_usec() - t0) / 1000.0, solid.size()])

func _disc(solid: Dictionary, at: Vector2, r: float) -> void:
	for x in range(int(floor((at.x - r) / CELL)), int(ceil((at.x + r) / CELL)) + 1):
		for z in range(int(floor((at.y - r) / CELL)), int(ceil((at.y + r) / CELL)) + 1):
			if Vector2(x * CELL, z * CELL).distance_to(at) <= r: solid[Vector2i(x, z)] = true

## Everything built, on both grids (only when something went up or came down).
func _mark_pieces() -> void:
	for side in 2:
		for c: Vector2i in _marks[side]: grids[side].set_point_solid(c, false)
		_marks[side] = []
	var st = mission.structures
	for id in st.pieces:
		var p: Dictionary = st.pieces[id]
		if int(p.l) != 0: continue
		var pts: Array = []
		var slot: String = st.PIECES[p.t].slot
		var i := int(p.i) * 2
		var j := int(p.j) * 2
		var axis := int(p.r) % 2
		match slot:
			"edge": pts = [0, 1, 2]
			"gate": pts = [0, 1] if str(p.t) == "gate_l" else [1, 2]
			"half": pts = [0, 1] if (int(p.r) / 4) % 2 == 0 else [1, 2]
			"cell":
				if not str(p.t) in ["floor", "spikes"]: pts = [9]
		for side in 2:
			if slot == "gate" and int(p.get("sd", side)) == side and not st.partner_of(id).is_empty(): continue
			for k: int in pts:
				var c := Vector2i(i + 1, j + 1) if k == 9 else (Vector2i(i + k, j) if axis == 0 else Vector2i(i, j + k))
				if grids[side].is_in_boundsv(c) and not grids[side].is_point_solid(c):
					grids[side].set_point_solid(c, true)
					_marks[side].append(c)

func _free(side: int, c: Vector2i) -> Vector2i:
	var g := grids[side]
	c = c.clamp(Vector2i(-GR, -GR), Vector2i(GR, GR))
	if not g.is_point_solid(c): return c
	for r in range(1, 7):
		for x in range(-r, r + 1):
			for z in [-r, r]:
				for q in [c + Vector2i(x, z), c + Vector2i(z, x)]:
					if g.is_in_boundsv(q) and not g.is_point_solid(q): return q
	return c

func _clear_cells(side: int, a: Vector2i, b: Vector2i) -> bool:
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y)) * 2
	for k in range(1, n):
		var q := Vector2(a).lerp(Vector2(b), float(k) / n)
		if grids[side].is_point_solid(Vector2i(roundi(q.x), roundi(q.y))): return false
	return true

func find_way(side: int, from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := _free(side, _cell(from))
	var b := _free(side, _cell(to))
	var ids := grids[side].get_id_path(a, b, true)
	var out := PackedVector3Array()
	var k := 0
	while k < ids.size():
		out.append(_at(ids[k]))
		var next := k + 1
		for j in range(mini(k + 14, ids.size() - 1), k + 1, -1):
			if _clear_cells(side, ids[k], ids[j]):
				next = j
				break
		k = next
	return out

## 0.91: a way is looked for on a worker thread, one at a time (as it was one a tick): over the 277 x 277 cells a way
## to somewhere shut off (into a walled base) searched the whole grid, up to 42 ms of a host tick. The one who asked
## walks on meanwhile as it did while waiting its turn (its old way, or straight at the goal) and has the new one a
## tick or two later. The grids are changed (`_mark_pieces`) only while no search is reading them.
var _way_job := -1
var _way_out: Array = []
var _way_for := 0
var _mark_frame := -100

func _ask_way(b: Fighter, from: Vector3, to: Vector3) -> void:
	var out: Array = []
	var side := b.side
	_way_out = out
	_way_for = b.id
	_way_job = WorkerThreadPool.add_task(func(): out.append(find_way(side, from, to)), false, "pvp way")

func _ways_tick() -> void:
	if _way_job < 0 or not WorkerThreadPool.is_task_completed(_way_job): return
	WorkerThreadPool.wait_for_task_completion(_way_job)
	_way_job = -1
	var b: Fighter = bots.get(_way_for)
	if b == null or _way_out.is_empty() or not is_instance_valid(b.body): return
	b.pts = _way_out[0]
	var me := b.body.global_position
	if not b.pts.is_empty() and Vector2(b.pts[0].x - me.x, b.pts[0].z - me.z).length() < 1.6: b.pts.remove_at(0)

func _notification(what: int) -> void:
	# (Nothing may still be searching these grids once the AI goes.)
	if (what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE) and _way_job >= 0:
		WorkerThreadPool.wait_for_task_completion(_way_job)
		_way_job = -1

## Its way over for the round: out of the base, down its lane, into the other's.
func _lane_way(b: Fighter) -> void:
	b.way.clear()
	b.wi = 0
	var s := 1.0 if b.side == 0 else -1.0
	var pts: Array
	match b.lane:
		0: pts = [Vector2(0, -92), Vector2(randf_range(-8, 8), -58), Vector2(randf_range(-16, 16), -26), Vector2(randf_range(-14, 14), 4), Vector2(randf_range(-12, 12), 44), Vector2(randf_range(-10, 10), 88)]
		1: pts = [Vector2(-30, -92), Vector2(-72, -76), Vector2(-104, -42), Vector2(-112, 2), Vector2(-100, 46), Vector2(-66, 82), Vector2(-26, 100)]
		_: pts = [Vector2(28, -94), Vector2(68, -74), Vector2(102, -44), Vector2(112, -2), Vector2(102, 44), Vector2(70, 80), Vector2(28, 98)]
	for q: Vector2 in pts: b.way.append(q * Vector2(s, s) + Vector2(randf_range(-5, 5), randf_range(-5, 5)))
	var f = mission.forest
	match b.role:
		"snipe":
			var posts := [Vector2(-88, -26), Vector2(86, -30), Vector2(-30, -44), Vector2(34, -40), Vector2(0, -66)]
			b.post = f.to_world((posts[randi() % posts.size()] as Vector2) * s + Vector2(randf_range(-6, 6), randf_range(-6, 6)))
		"guard":
			var c: Vector3 = mission.bases[b.side].centre
			b.post = c + Vector3(randf_range(-14, 14), 0, s * randf_range(14, 24))
		_: b.post = Vector3.INF

# ---------------------------------------------------------------- the base

func _make_plan(side: int) -> void:
	var jc := roundi(mission.forest.BASES[side].y / 3.0)
	var f := 1 if side == 0 else -1
	var near := jc - 3 * f
	var far := jc + 9 * f
	var j0 := mini(near, far)
	var j1 := maxi(near, far)
	var front := j1 if side == 0 else j0
	var back := j0 if side == 0 else j1
	var out: Array = []
	for i in range(-6, 6):
		if not i in [-1, 0]: out.append([0.0 + absf(i) * .1, {"t": ["wall", "slotted", "sandbag"][posmod(i, 3)], "i": i, "j": front, "l": 0, "r": 0}])
		if not i in [-3, 2]: out.append([3.0 + absf(i) * .1, {"t": "wall", "i": i, "j": back, "l": 0, "r": 0}])
	for j in range(j0, j1):
		for x in [-6, 6]:
			if absi(j - jc) != 5: out.append([1.5 + absf(j - front) * .05, {"t": "wall" if posmod(j, 4) != 1 else "slotted", "i": x, "j": j, "l": 0, "r": 1}])
	# Sandbags out in front of the way out, and either side of it inside.
	for i in [-3, 0, 2]: out.append([.4, {"t": "sandbag", "i": i, "j": front + 2 * f, "l": 0, "r": 0}])
	for i in [-4, 3]: out.append([2.0, {"t": "low", "i": i, "j": front - 2 * f, "l": 0, "r": 0}])
	# A second course on the corners.
	for i in [-6, -5, 4, 5]: out.append([4.0, {"t": "wall", "i": i, "j": front, "l": 1, "r": 0}])
	out.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	plans[side] = out

func _build_tick(b: Fighter, p: Dictionary, now: float) -> bool:
	if b.build.is_empty():
		var best := INF
		for e: Array in plans[b.side]:
			var slot: Dictionary = e[1]
			var key := "%d:%s" % [b.side, str(slot)]
			if float(_claimed.get(key, -1.0)) > now or mission.structures.occ.has(mission.structures.keys_of(slot)[0]): continue
			if int(slot.l) == 1 and not mission.structures.tall_on_edge(0, int(slot.i), int(slot.j), 0): continue
			if int(p.pieces.get(slot.t, 0)) <= 0 and not mission.inf_walls: continue
			# (0.92: never on or by a player's own building.)
			if mission.by_player_build(slot): continue
			var d: float = float(e[0]) * 8.0 + b.body.global_position.distance_to(mission.structures.transform_of(slot).origin)
			if d < best:
				best = d
				b.build = slot
		if b.build.is_empty(): return false
		_claimed["%d:%s" % [b.side, str(b.build)]] = now + 14.0
		b.build_wait = now + 12.0
	var at: Vector3 = mission.structures.transform_of(b.build).origin
	var inward: Vector3 = (mission.bases[b.side].centre - at)
	inward.y = 0
	b.dest = at + inward.normalized() * 2.2
	b.run = true
	b.goal_kind = "build"
	var flat := Vector2(at.x - b.body.global_position.x, at.z - b.body.global_position.z).length()
	if flat < 4.6:
		var why: String = mission.try_place(b.id, b.build.duplicate())
		if why != "Someone is in the way": b.build = {}
	elif now > b.build_wait: b.build = {}
	return true

# ---------------------------------------------------------------- each tick

func tick(delta: float) -> void:
	_frame += 1
	_path_turn = 0
	mission.nav.space = get_world_3d().direct_space_state
	_ways_tick()
	if mission.structures.revision != _rev and _frame - _mark_frame >= 10 and _way_job < 0:
		_rev = mission.structures.revision
		_mark_frame = _frame
		_mark_pieces()
	_rounds_tick(delta)
	# (0.91: where each one stands, read once a tick for the keeping apart: every one asked every other's body.)
	_sep_pos.resize(bots.size())
	_sep_ids.resize(bots.size())
	var n := 0
	for id: int in bots:
		_sep_pos[n] = (bots[id] as Fighter).body.global_position
		_sep_ids[n] = id
		n += 1
	for id: int in bots.keys():
		if not session.team.has(id):
			remove(id)
			continue
		_one(bots[id], delta)
var _sep_pos := PackedVector3Array()
var _sep_ids := PackedInt32Array()

func _one(b: Fighter, delta: float) -> void:
	var p: Dictionary = session.team[b.id]
	var now := Time.get_ticks_msec() / 1000.0
	if int(p.hp) <= 0:
		b.body.velocity = Vector3.ZERO
		p.light = false
		return
	b.reload_left = maxf(0.0, b.reload_left - delta)
	b.swap_left = maxf(0.0, b.swap_left - delta)
	b.stun = maxf(0.0, b.stun - delta)
	b.nade_wait -= delta
	if b.reload_left <= 0.0 and bool(p.get("reloading", false)):
		p.reloading = false
		var a: Array = b.ammo[b.cur]
		var size := int(InteriorGunFx.figures(str(b.arms[b.cur])).mag)
		var take := mini(size - int(a[0]), int(a[1]))
		a[0] = int(a[0]) + take
		a[1] = int(a[1]) - take
	b.think -= delta
	if b.think <= 0.0:
		b.think = THINK * randf_range(.85, 1.15)
		_look(b, p, now)
		_plan_move(b, p, now)
	_walk(b, p, delta)
	_shoot(b, p, delta, now)
	var flags := SquadPose.F_DRAWN
	if b.sees or now - b.foe_seen < 1.5: flags |= SquadPose.F_AIM | SquadPose.F_ADS
	var r_t := 0.0
	var r_len := 0.0
	if bool(p.get("reloading", false)):
		flags |= SquadPose.F_RELOAD
		r_len = 2.3
		r_t = clampf(r_len - b.reload_left, 0.0, r_len)
	var weapon := str(b.arms.get(b.cur, "ar15"))
	p.act = PackedFloat32Array([flags, r_t, r_len, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, -1.0, 0.0, 0.0, SquadHolds.index_of(weapon), -1.0, Vector2(b.body.velocity.x, b.body.velocity.z).length(), 0.0])
	p.pos = b.body.global_position
	p.yaw = b.yaw
	p.pitch = b.pitch
	p.rifle = b.cur != "pistol"
	# A light at night on the way, out when someone is in sight or it lies in wait.
	p.light = mission.light_k > .55 and not b.sees and b.role != "snipe" and now - b.foe_seen > 6.0 and mission.rphase == "live" and b.index % 2 == 0

func _eye_of(p: Dictionary) -> Vector3: return (p.pos as Vector3) + Vector3.UP * (.95 if str(p.clip) == "crouch_walk" else 1.5)

## What it sees, and who it goes for.
func _look(b: Fighter, p: Dictionary, now: float) -> void:
	var eye := _eye(b)
	if b.crouch: eye.y -= .5
	var look := Vector3(-sin(b.yaw), 0, -cos(b.yaw))
	var far := lerpf(105.0, 44.0, mission.light_k)
	var best := 0
	var best_v := INF
	var rays := 0
	var was := b.foe
	if mission.rphase == "live":
		for id: int in session.team:
			var q: Dictionary = session.team[id]
			if int(q.get("side", 0)) == b.side or int(q.hp) <= 0: continue
			var d: float = eye.distance_to(q.pos)
			var reach := far
			if bool(q.light): reach += 45.0 * mission.light_k
			if now - float(q.get("last_shot", -9.0)) < .8: reach += 55.0
			if b.cur == "sniper": reach += 30.0
			if d > reach: continue
			var to: Vector3 = ((q.pos as Vector3) - eye).normalized()
			var cone := look.dot(Vector3(to.x, 0, to.z).normalized())
			if cone < .3 and d > 5.0 and id != was: continue
			var v := d * (.6 if id == was else 1.0) * (1.4 - cone * .4)
			if v >= best_v or rays >= 4: continue
			rays += 1
			if not _sight(eye, _eye_of(q) + Vector3.DOWN * .25) and not _sight(eye, _eye_of(q)): continue
			best_v = v
			best = id
	b.sees = best != 0
	if best != 0:
		var q2: Dictionary = session.team[best]
		if best != was or now - b.foe_seen > 2.5:
			b.foe_first = now
			b.head_aim = randf() < float(skill().head)
			var e: float = float(skill().err) * 2.6
			b.err = Vector2(randf_range(-e, e), randf_range(-e, e) * .7)
			if not b.said.has("sp%d" % (int(now) / 12)): say(b, "spotted", false, 14.0)
		b.foe = best
		var was_at: Array = _prev.get(best, [q2.pos, now - .125])
		var dt := maxf(now - float(was_at[1]), .05)
		b.foe_vel = b.foe_vel.lerp(((q2.pos as Vector3) - (was_at[0] as Vector3)) / dt, .5).limit_length(6.0)
		_prev[best] = [q2.pos, now]
		b.foe_at = q2.pos
		b.foe_seen = now
		intel[b.side][best] = [q2.pos, now]
	elif b.foe != 0 and (not session.team.has(b.foe) or int(session.team[b.foe].hp) <= 0):
		b.foe = 0
		b.foe_seen = -100.0

func struck(id: int, by: int) -> void:
	var b: Fighter = bots.get(id)
	if b == null: return
	b.stun = maxf(b.stun, .1)
	if not session.team.has(by) or session.side_of(by) == b.side: return
	if not b.sees:
		b.foe_at = session.team[by].pos
		b.foe_seen = Time.get_ticks_msec() / 1000.0 - .6
		b.heard_at = b.foe_at
		b.heard_t = b.foe_seen
		b.think = minf(b.think, .05)

func heard_shot(id: int, at: Vector3) -> void:
	if not session.team.has(id): return
	var now := Time.get_ticks_msec() / 1000.0
	session.team[id].last_shot = now
	for b: Fighter in bots.values():
		if b.side == session.side_of(id) or b.sees: continue
		var d: float = b.body.global_position.distance_to(at)
		if d < 85.0 and now - b.heard_t > 1.5:
			b.heard_at = at + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * d * .12
			b.heard_t = now

## Where it goes.
func _plan_move(b: Fighter, p: Dictionary, now: float) -> void:
	var me := b.body.global_position
	b.run = false
	b.crouch = false
	b.face = Vector3.ZERO
	if mission.in_heal(b.id):
		b.dest = me
		return
	if mission.rphase != "live":
		if mission.rphase == "prep" and int(p.get("side", 0)) == b.side and _build_tick(b, p, now): return
		var c: Vector3 = mission.bases[b.side].centre
		var s := 1.0 if b.side == 0 else -1.0
		if mission.rphase == "prep": b.dest = c + Vector3(-12.0 + (b.index % 10) * 2.6, 0, s * 23.0)
		else: b.dest = me
		b.face = Vector3(0, 0, s)
		return
	var left: float = float(mission.rules.get("time", 300)) - mission.rt
	var mine: int = mission.alive(b.side)
	var theirs: int = mission.alive(1 - b.side)
	var d_foe := me.distance_to(b.foe_at) if b.foe_at.is_finite() else INF
	# The weapon for the distance (the sniper rifle for far, the handgun when the long one is dry up close).
	_choose(b, p, d_foe if now - b.foe_seen < 6.0 else 999.0, now)
	if b.sees:
		b.goal_kind = "fight"
		var sniper := b.cur == "sniper"
		b.strafe_wait -= THINK
		if b.strafe_wait <= 0.0:
			b.strafe_wait = randf_range(.5, 1.3)
			b.strafe = [-1.0, 1.0, 0.0, 0.0][randi() % 4] if not sniper else 0.0
		b.crouch = sniper or (d_foe > 35.0 and b.strafe == 0.0)
		var to := (b.foe_at - me)
		to.y = 0
		var across := to.normalized().cross(Vector3.UP)
		b.dest = me + across * b.strafe * 2.5
		if d_foe > 60.0 and not sniper and b.role == "attack" and b.index % 2 == 0: b.dest = me + to.normalized() * 3.0 + across * b.strafe * 2.0
		if int(p.hp) < 60 and d_foe < 40.0:
			b.dest = me - to.normalized() * 5.0 + across * b.strafe * 3.0
			b.run = true
		return
	# Out of sight a moment: healthkit, reload, a grenade at where they went.
	if int(p.hp) <= 110 and int(p.kits) > 0 and now - b.foe_seen > 2.5 and now - b.heard_t > 2.0:
		if mission.start_heal(b.id, b.id):
			b.dest = me
			return
	var a: Array = b.ammo.get(b.cur, [0, 0])
	if int(a[0]) < int(InteriorGunFx.figures(str(b.arms.get(b.cur, "ar15"))).mag) * .4 and int(a[1]) > 0 and b.reload_left <= 0.0 and not bool(p.get("reloading", false)): _load(b, p)
	if b.nades > 0 and b.nade_wait <= 0.0 and now - b.foe_seen > .7 and now - b.foe_seen < 4.0 and d_foe > 10.0 and d_foe < 30.0: _throw(b)
	var chase := now - b.foe_seen < 9.0 and d_foe < (70.0 if b.role == "attack" else 30.0)
	if chase:
		b.goal_kind = "chase"
		b.dest = b.foe_at
		b.run = now - b.foe_seen > 1.0
		if d_foe < 3.0: b.foe_seen = -100.0
		return
	# What its own side called out, or a shot heard near.
	var call_at := Vector3.INF
	var call_d := 75.0 if b.role == "attack" else 32.0
	for id in intel[b.side]:
		var it: Array = intel[b.side][id]
		if now - float(it[1]) > 8.0: continue
		var d := me.distance_to(it[0])
		if d < call_d:
			call_d = d
			call_at = it[0]
	if not call_at.is_finite() and now - b.heard_t < 7.0 and b.heard_at.distance_to(me) < (80.0 if b.role == "attack" else 40.0): call_at = b.heard_at
	if call_at.is_finite() and b.role != "snipe":
		b.goal_kind = "call"
		b.dest = call_at
		b.run = me.distance_to(call_at) > 30.0
		b.face = call_at - me
		return
	if call_at.is_finite(): b.face = call_at - me
	# Something worth having near by.
	var loot := _loot_near(b, p)
	if loot.is_finite():
		b.goal_kind = "loot"
		b.dest = loot
		_take_near(b, p)
		return
	# The last of the time: fewer have to come out; more hold where they are.
	var must: bool = left < 60.0 and mine <= theirs
	var hold: bool = left < 45.0 and mine > theirs
	b.goal_kind = b.role
	if b.role in ["snipe", "guard"] and b.post.is_finite() and not must:
		b.dest = b.post
		b.run = me.distance_to(b.post) > 14.0
		if me.distance_to(b.post) < 3.0:
			b.crouch = b.role == "snipe"
			b.scan += THINK
			var s2 := 1.0 if b.side == 0 else -1.0
			b.face = Basis(Vector3.UP, sin(b.scan * .35 + b.index) * .9) * Vector3(0, 0, s2)
			b.post_wait += THINK
			if b.post_wait > 26.0:
				b.post_wait = 0.0
				_lane_way(b)
		return
	if hold and b.wi > 1:
		b.dest = me
		b.scan += THINK
		b.face = Basis(Vector3.UP, b.scan * .8 + b.index) * Vector3.FORWARD
		return
	if b.wi >= b.way.size():
		# In their base: round it, looking.
		var c2: Vector3 = mission.bases[1 - b.side].centre
		b.scan += THINK
		var ang := b.scan * .25 + b.index * 1.3
		b.dest = c2 + Vector3(cos(ang), 0, sin(ang)) * 15.0
		b.run = false
		return
	var next: Vector3 = mission.forest.to_world(b.way[b.wi])
	if Vector2(next.x - me.x, next.z - me.z).length() < 5.0:
		b.wi += 1
		return
	b.dest = next
	b.run = b.wi < 2 or must

func _choose(b: Fighter, p: Dictionary, d: float, now: float) -> void:
	if bool(p.get("reloading", false)) or b.swap_left > 0.0: return
	var want := b.cur
	var has := func(c: String) -> bool: return b.arms.has(c) and int(b.ammo[c][0]) + int(b.ammo[c][1]) > 0
	if b.role == "snipe" and d > 38.0 and has.call("sniper"): want = "sniper"
	elif d > 95.0 and d < 900.0 and has.call("sniper"): want = "sniper"
	elif has.call("rifle"): want = "rifle"
	elif d < 40.0 and has.call("pistol"): want = "pistol"
	elif has.call("sniper"): want = "sniper"
	if want == "rifle" and int(b.ammo.rifle[0]) == 0 and d < 12.0 and has.call("pistol") and int(b.ammo.pistol[0]) > 0: want = "pistol"
	if want != b.cur and (d > 45.0 or now - b.foe_first > .6 or int(b.ammo[b.cur][0]) == 0):
		b.cur = want
		b.swap_left = .7

func _load(b: Fighter, p: Dictionary) -> void:
	b.reload_left = 2.3 if b.cur != "pistol" else 1.6
	p.reloading = true

func _loot_near(b: Fighter, p: Dictionary) -> Vector3:
	var me := b.body.global_position
	var a: Array = b.ammo.get("rifle", [0, 0])
	var low: bool = int(a[0]) + int(a[1]) < int(InteriorGunFx.figures(str(b.arms.get("rifle", "ar15"))).mag) * 2
	var best := Vector3.INF
	var near := 12.0
	for k in mission.drops:
		var kind := str(mission.drops[k][1])
		if (mission.drops[k] as Array).size() > 3: continue
		var want: bool = (kind.begins_with("ammo") and low) or (kind.begins_with("healthkit") and int(p.kits) < 2) or (kind == "grenade" and b.nades < 3)
		var d: float = me.distance_to(mission.drops[k][0])
		if want and d < near:
			near = d
			best = mission.drops[k][0]
	if low or int(p.kits) == 0:
		for k in mission.boxes:
			var d2: float = me.distance_to(mission.boxes[k][0])
			if d2 < near and not (mission.boxes[k][2] as Array).is_empty() and not b.said.has("box%d" % k):
				near = d2
				best = mission.boxes[k][0]
	return best

func _take_near(b: Fighter, p: Dictionary) -> void:
	var me := b.body.global_position
	for k in mission.drops.keys():
		var kind := str(mission.drops[k][1])
		if (mission.drops[k] as Array).size() > 3 or me.distance_to(mission.drops[k][0]) > 1.6: continue
		if kind.begins_with("ammo"):
			b.ammo.rifle[1] = int(b.ammo.rifle[1]) + 60
			mission.drops.erase(k)
		elif kind.begins_with("healthkit") and int(p.kits) < 3:
			mission.add_kit(p, "medium")
			mission.drops.erase(k)
		elif kind == "grenade":
			b.nades += 1
			mission.drops.erase(k)
	for k in mission.boxes:
		if me.distance_to(mission.boxes[k][0]) > 1.8 or b.said.has("box%d" % k): continue
		b.said["box%d" % k] = 0
		var keep: Array = []
		for it: Array in mission.boxes[k][2]:
			if str(it[0]).begins_with("healthkit") and int(p.kits) < 3: mission.add_kit(p, "medium")
			elif str(it[0]) == "grenade" and b.nades < 4: b.nades += 1
			else: keep.append(it)
		mission.boxes[k][2] = keep
		b.ammo.rifle[1] = int(b.ammo.rifle[1]) + 45

func _throw(b: Fighter) -> void:
	var nades = session.main.grenades
	if nades == null: return
	b.nades -= 1
	b.nade_wait = randf_range(9.0, 16.0)
	var from := _eye(b) + Vector3.UP * .15
	var to := b.foe_at + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var t := clampf(flat.length() / 12.0, .7, 2.0)
	var vel := flat / t + Vector3.UP * (4.9 * t + (to.y - from.y) / t)
	var id := "%d:%d" % [b.id, randi() % 100000]
	nades._spawn(id, from + flat.normalized() * .4, vel, 2.9, true)
	session.grenade_out.rpc(id, from + flat.normalized() * .4, vel, 2.9)
	say(b, "fire_in_the_hole", false, 8.0)

# ---------------------------------------------------------------- on foot

func _walk(b: Fighter, p: Dictionary, delta: float) -> void:
	var me := b.body.global_position
	var patching: bool = mission.in_heal(b.id) or bool(p.get("held", false))
	var to := b.dest - me
	to.y = 0
	var wish := Vector3.ZERO
	b.pts_wait -= delta
	if to.length() > .7 and not patching:
		var step := b.dest
		var direct := to.length() < 3.0
		if not direct:
			if (b.pts.is_empty() or b.pts_goal.distance_to(b.dest) > 4.0 or b.stuck > .7) and b.pts_wait <= 0.0 and _path_turn < 1 and _way_job < 0:
				_path_turn += 1
				_ask_way(b, me, b.dest)
				b.pts_goal = b.dest
				b.pts_wait = randf_range(.9, 1.5)
			while not b.pts.is_empty() and Vector2(b.pts[0].x - me.x, b.pts[0].z - me.z).length() < .8: b.pts.remove_at(0)
			if not b.pts.is_empty(): step = b.pts[0]
		wish = Vector3(step.x - me.x, 0, step.z - me.z).normalized()
	for i in _sep_pos.size():
		if _sep_ids[i] == b.id: continue
		var ox: float = me.x - _sep_pos[i].x
		var oz: float = me.z - _sep_pos[i].z
		var l2 := ox * ox + oz * oz
		if l2 < 1.0 and l2 > .000001:
			var l := sqrt(l2)
			wish += Vector3(ox / l, 0, oz / l) * (1.0 - l) * 1.3
	# Pressed against something: round it.
	if b.stuck > .45:
		wish = (wish + wish.cross(Vector3.UP) * (1.0 if (b.index + int(b.stuck * 1.2)) % 2 == 0 else -1.0) * 1.4)
	if b.stuck > 3.5:
		var hop: Vector3 = mission.ground(me + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 1.4 + Vector3.UP * 1.0)
		if hop.is_finite():
			b.body.global_position = hop
			b.body.reset_physics_interpolation()
		b.pts.clear()
		b.stuck = 0.0
	if wish.length() > 1.0: wish = wish.normalized()
	var speed := InteriorPlayer.RUN_SPEED if b.run else InteriorPlayer.WALK_SPEED * 1.15
	if b.crouch: speed = InteriorPlayer.CROUCH_SPEED
	if int(p.hp) <= 60: speed *= .7
	if b.stun > 0.0: speed *= .6
	if patching:
		wish = Vector3.ZERO
		speed = 0.0
	var v := b.body.velocity
	v.x = move_toward(v.x, wish.x * speed, 24.0 * delta)
	v.z = move_toward(v.z, wish.z * speed, 24.0 * delta)
	v.y = 0.0 if b.body.is_on_floor() else v.y - 16.0 * delta
	b.body.velocity = v
	# 0.91: one standing still on the floor (shooting, healing, waiting) is not slid: nothing would move it. The floor
	# under it is looked at again every twelfth tick (a piece knocked away beneath it).
	if v == Vector3.ZERO and wish.length_squared() < .0001 and b.body.is_on_floor() and b.still < 12: b.still += 1
	else:
		b.still = 0
		b.body.move_and_slide()
	if b.body.is_on_wall() and wish.length() > .1:
		var ahead := b.body.global_position + wish * .4
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * .6, ahead + Vector3.DOWN * .1, 2))
		if not hit.is_empty() and hit.position.y - b.body.global_position.y > .03 and hit.position.y - b.body.global_position.y < .5: b.body.global_position.y = hit.position.y + .02
	if b.body.global_position.y < mission.origin.y - 12.0:
		b.body.global_position = mission.forest.ground(b.body.global_position) + Vector3.UP * .3
	var moved := Vector2(b.body.global_position.x - b.last_at.x, b.body.global_position.z - b.last_at.z).length()
	b.stuck = b.stuck + delta if wish.length() > .3 and moved < speed * delta * .25 else maxf(0.0, b.stuck - delta * 1.5)
	b.last_at = b.body.global_position
	# Held at home until the round opens.
	if mission.rphase == "prep":
		var c: Vector3 = mission.bases[b.side].centre
		var off2 := Vector2(b.body.global_position.x - c.x, b.body.global_position.z - c.z)
		if off2.length() > mission.PREP_R: b.body.global_position -= Vector3(off2.normalized().x, 0, off2.normalized().y) * (off2.length() - mission.PREP_R)
	var planar := Vector2(v.x, v.z).length()
	p.clip = "walk_hurt" if planar > .2 and int(p.hp) <= 60 else ("run" if planar > 3.0 else ("walk" if planar > .2 else "idle"))
	if b.crouch: p.clip = "crouch_walk"
	if not b.sees and Time.get_ticks_msec() / 1000.0 - b.foe_seen > 1.5:
		var look := b.face if b.face.length() > .1 else (Vector3(v.x, 0, v.z) if planar > .5 else Vector3.ZERO)
		if look.length() > .1: b.yaw = lerp_angle(b.yaw, atan2(-look.x, -look.z) + sin(Time.get_ticks_msec() * .0011 + b.index) * .28, 1.0 - exp(-5.0 * delta))
		b.pitch = lerpf(b.pitch, -.03, 1.0 - exp(-4.0 * delta))

# ---------------------------------------------------------------- its rounds

func _shoot(b: Fighter, p: Dictionary, delta: float, now: float) -> void:
	if b.foe == 0 or not session.team.has(b.foe) or now - b.foe_seen > 1.2: return
	var q: Dictionary = session.team[b.foe]
	if int(q.hp) <= 0: return
	var weapon := str(b.arms.get(b.cur, "ar15"))
	var f: Dictionary = InteriorGunFx.figures(weapon)
	var sk := skill()
	var eye := _eye(b)
	if b.crouch: eye.y -= .5
	var at: Vector3 = (q.pos as Vector3 if b.sees else b.foe_at) + Vector3.UP * ((1.5 if b.head_aim else 1.1) - (.5 if str(q.clip) == "crouch_walk" else 0.0))
	var d := eye.distance_to(at)
	# Lead and holdover: how long it takes to get there, what gravity takes meanwhile.
	var t := float(f.drag) / float(f.velocity) * (exp(d / float(f.drag)) - 1.0)
	at += Vector3(b.foe_vel.x, 0, b.foe_vel.z) * t * .9 + Vector3.UP * 4.9 * t * t
	var to := at - eye
	# The sights settle while it has them: the error it began with shrinks, and wanders.
	b.err_wait -= delta
	if b.err_wait <= 0.0:
		b.err_wait = randf_range(.18, .4)
		var held := now - b.foe_first
		var e: float = float(sk.err) * (1.0 + 1.6 * exp(-held * float(sk.settle))) * (1.0 + Vector2(b.body.velocity.x, b.body.velocity.z).length() * .16)
		if b.cur == "sniper": e *= .4
		elif b.cur == "pistol": e *= 1.25
		if b.crouch: e *= .75
		if b.stun > 0.0: e *= 1.8
		b.err_to = Vector2(randfn(0.0, e), randfn(0.0, e * .7))
	b.err = b.err.lerp(b.err_to, 1.0 - exp(-6.0 * delta))
	var want_yaw := atan2(-to.x, -to.z) + b.err.x
	var want_pitch := atan2(to.y, Vector2(to.x, to.z).length()) + b.err.y
	b.yaw = lerp_angle(b.yaw, want_yaw, 1.0 - exp(-float(sk.turn) * delta))
	b.pitch = lerpf(b.pitch, want_pitch, 1.0 - exp(-float(sk.turn) * delta))
	if not b.sees or b.reload_left > 0.0 or b.swap_left > 0.0 or now < b.next_shot or mission.rphase != "live": return
	if now - b.foe_first < float(sk.react) * (1.0 + d / 120.0): return
	var a: Array = b.ammo[b.cur]
	if int(a[0]) <= 0:
		if int(a[1]) > 0: _load(b, p)
		return
	if absf(angle_difference(b.yaw, want_yaw)) > .09 + 1.2 / maxf(d, 4.0): return
	var aim := Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, b.pitch)
	var dir := -aim.z
	for id: int in session.team:
		if id == b.id or int(session.team[id].hp) <= 0 or session.side_of(id) != b.side: continue
		var mate: Vector3 = session.team[id].pos + Vector3.UP * 1.1
		var along := (mate - eye).dot(dir)
		if along > 0.0 and along < d and mate.distance_to(eye + dir * along) < .55:
			b.next_shot = now + .2
			return
	a[0] = int(a[0]) - 1
	p.shots = int(p.shots) + 1
	p.last_shot = now
	fired_shots += 1
	var gap := float(f.interval)
	if not bool(f.get("automatic", false)): gap = maxf(gap, .26 if b.cur == "pistol" else .34)
	if b.cur == "sniper": gap = maxf(gap, 1.1 if str(f.get("cycle", "hand")) != "self" else .6)
	b.next_shot = now + gap * float(sk.gap) * randf_range(.95, 1.15)
	if bool(f.get("automatic", false)):
		b.burst += 1
		if b.burst >= (randi_range(3, 5) if d > 22.0 else randi_range(7, 12)):
			b.burst = 0
			b.next_shot += randf_range(.2, .5) * float(sk.gap)
	var spread := float((f.spread as Array)[0])
	var jitter := aim * Basis(Vector3.UP, randfn(0.0, spread)) * Basis(Vector3.RIGHT, randfn(0.0, spread))
	var from := eye + aim * Vector3(.12, -.16, -.45)
	for k in int(f.get("pellets", 1)):
		var r := Rnd.new()
		r.by = b.id
		r.side = b.side
		r.from = from
		r.dir = -jitter.z if k == 0 else (-jitter.z + Vector3(randfn(0, .012), randfn(0, .012), randfn(0, .012))).normalized()
		r.p = f
		r.reach = InteriorGunFx.reach_of(f)
		r.dmg = float(sk.dmg)
		r.weapon = weapon
		_rounds.append(r)
		rounds_flown += 1
	session.bot_shot(b.id, from, -jitter.z, weapon)
	heard_shot(b.id, from)

func _rounds_tick(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	for n in range(_rounds.size() - 1, -1, -1):
		var r := _rounds[n]
		r.t += delta
		var v0 := float(r.p.velocity)
		var drag := float(r.p.drag)
		var to := minf(InteriorGun.path_reach(r.t, v0, drag), r.reach)
		var done := false
		while r.s < to - .001 and not done:
			var next := minf(to, r.s + 24.0)
			var a := InteriorGun.path_point(r.from, r.dir, r.s, v0, drag)
			var b := InteriorGun.path_point(r.from, r.dir, next, v0, drag)
			var wall := InteriorSurfaces.seen_ray(space, a, b, 2 | InteriorModelKit.SHOT_LAYER, [])
			var stop := a.distance_to(wall.position) if not wall.is_empty() else INF
			var who := 0
			var bone := ""
			var at := Vector3.ZERO
			for id: int in session.team:
				var q: Dictionary = session.team[id]
				if int(q.hp) <= 0 or id == r.by or int(q.get("side", 0)) == r.side: continue
				var foot: Vector3 = q.pos
				if minf(a.distance_squared_to(foot), b.distance_squared_to(foot)) > 800.0: continue
				var low := str(q.clip) == "crouch_walk"
				var head := foot + Vector3.UP * (1.02 if low else 1.6)
				var h := InteriorGunFx._closest(a, b, head)
				var dh := a.distance_to(h)
				if h.distance_to(head) < .135 and dh < stop:
					stop = dh
					who = id
					bone = "head"
					at = h
					continue
				var pts := Geometry3D.get_closest_points_between_segments(a, b, foot + Vector3.UP * .15, foot + Vector3.UP * (.85 if low else 1.38))
				var db := a.distance_to(pts[0])
				if pts[0].distance_to(pts[1]) < .22 and db < stop:
					stop = db
					who = id
					at = pts[0]
					var up := pts[1].y - foot.y
					bone = "chest" if up > 1.05 else ("hips" if up > .8 else ("thigh.L" if up > .45 else "shin.L"))
			if who != 0:
				var s: float = r.s + stop
				var power := exp(-2.0 * s / drag)
				var mult := float((InteriorZombie.BODIES[bone] as Array)[5])
				mission.harm(r.by, who, bone, at, r.dir, float(r.p.damage) * power * mult * mission.HARM * r.dmg, r.weapon, float(r.p.knock))
				done = true
			elif not wall.is_empty():
				if (wall.collider as Object).has_meta("piece"): mission._piece_hurt(int((wall.collider as Object).get_meta("piece")), float(r.p.damage))
				done = true
			r.s = next
		if done or r.s >= r.reach - .01 or r.t > 4.0: _rounds.remove_at(n)

func reward(id: int, what: String) -> void:
	var b: Fighter = bots.get(id)
	if b == null: return
	if what == "grenade": b.nades += 1
	elif what.begins_with("ammo"): b.ammo.rifle[1] = int(b.ammo.rifle[1]) + 60

func heard(_speaker: int, _key: String) -> void: pass

## (The squad's lines are about the infected; only these mean anything here.)
func say(b, key: String, urgent := false, gap := 7.0) -> void:
	if key in ["fire_in_the_hole", "reloading", "low_ammo", "healing"]: super.say(b, key, urgent, maxf(gap, 10.0))
