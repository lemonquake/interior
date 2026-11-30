extends SceneTree
## 0.76 (owner, 2026-11-29: "go to the Hospital outside first then play the game as if you play as the player all the
## way to the 5th floor of Rip Room and see if those paths you made are ACTUALLY PATHABLE, WALKABLE, NOT BLOCKED BY
## OBJECTS OR WALLS WITHOUT COLLISIONS, OR INVISIBLE WALLS"): the real player, on the keys a player presses, from the
## ambulances outside the hospital to the door at the top of the Rip Room's fifth floor. No teleports between steps.
##
## Each leg: a flood of every spot the player's own body reaches from where it stands (walking, the steps the feet
## take, drops, crouching where standing does not fit, every climb and vault `_try_mantle` allows, the ladders), the
## shortest way through it to the leg's goal, then the player walked along it with forward / jump / crouch held as a
## player holds them (the yaw turned toward the way). A goal the flood cannot reach, or a walk that stops for good, is
## a FAIL with where (the run then puts the player at the goal and goes on, so one run finds every break).
## `--audit`: each area's whole reach (the flood run to its end) is also scanned for invisible walls (a ray stopped
## where nothing is drawn, as tests/fake_audit.gd) and drawn as a map (reached floor by height, the walked way, the
## invisible spots red) to <out>/maps/*.png; findings to <out>/invisible.json.
##   godot --headless --path game --script res://tests/playthrough.gd -- [--audit] [--from=<leg>] [--only=<leg>]
##       [--out=<dir>] [--slow]
## Prints PLAYTHROUGH leg ..., and last INTERIOR_PLAYTHROUGH ok|FAIL.
## 0.77 `--perf` (rendered, no --fixed-fps): every frame of the walk timed (tests/walk_sampler.gd) at the game's
## quality (`--quality=2`), uncapped, written to <out>/perf_walk.jsonl for tools/walk_perf.py; `--bots` the squad AI
## along; `--boot` the EXE's boot files read first; `--trace` also where each long process stage went (tests/spike_trace.gd, `--trace-ms=20`).
const CELL := .5
const STEP_UP := .45
const DROP_WALK := 1.25
const DROP_MAX := 3.4
const PROXY := 1 << 29
const PROXY_ANY := 1 << 28
const OFFS := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]
const WALK := 0
const CLIMB := 1
const LADDER := 2
const DROP := 3
const JUMP := 4
const LIP := .17
const JUMP_UP := .8
const SLOPE_N := .72
## The test body hovers this much over the floor (its head where the real one's is): a lip under it, a stair's last
## tread a few centimetres short of the floor it meets, is what the feet step over (player.gd `_climb_lip`, .16).
const FEET := .12

var game
var session
var m
var player
var space: PhysicsDirectSpaceState3D
var place          # hospital or Rip Room script (world()/local())
var origin := Vector3.ZERO
var failed: Array = []
var notes: Array = []
var out_dir := "res://../work/v77/play"
var audit := false
var from_leg := ""
var only_leg := ""
var started := false
var stand := CapsuleShape3D.new()
var low := CapsuleShape3D.new()
var q_fit := PhysicsShapeQueryParameters3D.new()
var mask := 6
var leg_name := ""
var t_run := 0

# The flood's last result (world positions).
var f_pos := {}
var f_parent := {}
var f_kind := {}
var f_low := {}
var f_yaw := {}
var f_ny := {}
var walked: PackedVector3Array = PackedVector3Array()

func _initialize() -> void: run.call_deferred()

## (`--perf`: the walker's own work between frames (its steering, its looks) is timed and taken off the frame it ran
## in; what it asks of the game (a shot, a word, a press) is not: that is play.)
var _resumed := 0
var _game_us := 0
func frames(n: int) -> void:
	if sampler != null and _resumed > 0: sampler.add_tool(Time.get_ticks_usec() - _resumed - _game_us)
	_game_us = 0
	for i in n: await physics_frame
	_resumed = Time.get_ticks_usec()

func _interact(action: String) -> void:
	var t := Time.get_ticks_usec()
	m.interact(1, action)
	_game_us += Time.get_ticks_usec() - t

func at(l: Vector3) -> Vector3: return place.world(origin + l)
func here() -> Vector3: return place.local(player.global_position) - origin
func lv(w: Vector3) -> Vector3: return place.local(w) - origin

func fail(label: String) -> void:
	failed.append("%s: %s" % [leg_name, label])
	print("PLAYTHROUGH FAIL [%s] %s" % [leg_name, label])

func note(label: String) -> void:
	notes.append("%s: %s" % [leg_name, label])
	print("PLAYTHROUGH NOTE [%s] %s" % [leg_name, label])

## Is this leg to be played (--from / --only)? Legs before --from are skipped by the debug jump to them instead.
var to_leg := ""
var _past_to := false
func leg(name: String) -> bool:
	# `--to=<leg>`: the run ends when the leg after it would start.
	if _past_to and name != to_leg:
		_finish()
		return false
	if name == to_leg: _past_to = true
	leg_name = name
	if only_leg != "" and name != only_leg: return false
	if from_leg != "" and not started:
		if name != from_leg: return false
	started = true
	if sampler != null: sampler.set_leg(name)
	if tracer != null: tracer.arm(game)
	if dbg_at.is_finite(): _list_at(dbg_at)
	print("PLAYTHROUGH leg %s (t %d s)" % [name, (Time.get_ticks_msec() - t_run) / 1000])
	return true

# ---------------------------------------------------------------- the body's reach

func _solid(hit: Dictionary) -> bool:
	var body: Object = hit.get("collider")
	return body != null and not (body is RigidBody3D) and not (body is CharacterBody3D) and not (body is PhysicalBone3D)

## The floor under p (from `up` over it down to `down` under it): its height, or NAN.
func _floor(p: Vector3, up: float, down: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * (up + .05), p + Vector3.DOWN * down, mask)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty() or not _solid(hit) or (hit.normal as Vector3).y < .6: return NAN
	return (hit.position as Vector3).y

## Room for the body standing (or crouched) on p, a floor whose normal's y is `ny` (on a slope the capsule's round
## foot sits higher off the floor's point under its middle).
func _fits(p: Vector3, shape: CapsuleShape3D, ny := 1.0) -> bool:
	q_fit.shape = shape
	q_fit.collision_mask = mask
	q_fit.margin = .01
	q_fit.exclude = [player.get_rid()]
	var lift := shape.radius / maxf(ny, .5) - shape.radius + .035 + FEET
	q_fit.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (shape.height * .5 + lift))
	for hit in space.intersect_shape(q_fit, 8):
		if _solid(hit): return false
	return true

## (Debug) what the body standing at p would be inside.
func _who_at(p: Vector3, shape: CapsuleShape3D, ny := 1.0) -> String:
	if not dbg_at.is_finite(): return ""
	q_fit.shape = shape
	var lift := shape.radius / maxf(ny, .5) - shape.radius + .035 + FEET
	q_fit.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (shape.height * .5 + lift))
	var out := []
	for hit in space.intersect_shape(q_fit, 8):
		var co = hit.collider
		var nm := str(co.name) if co is Node else "?"
		if co is CollisionObject3D:
			var sn = (co as CollisionObject3D).shape_owner_get_owner((co as CollisionObject3D).shape_find_owner(int(hit.shape)))
			if sn is CollisionShape3D: nm += "#%d@%s" % [int(hit.shape), str(lv((sn as CollisionShape3D).global_position).snapped(Vector3.ONE * .01))]
		out.append(nm)
	return ",".join(out)

func _key(p: Vector3) -> Vector3i: return Vector3i(roundi(p.x / CELL), roundi(p.z / CELL), roundi(p.y * 4.0))

## The highest floor under p within `up` over it and `down` under it: {y, n} or {}.
func _floor_hit(p: Vector3, up: float, down: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * (up + .02), p + Vector3.DOWN * down, mask)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and _solid(hit) and (hit.normal as Vector3).y < .6:
		# (Straight down a seam between two slabs the ray can take a side face: a hair aside.)
		q.from += Vector3(.031, 0, .027)
		q.to += Vector3(.031, 0, .027)
		hit = space.intersect_ray(q)
	if hit.is_empty() or not _solid(hit) or (hit.normal as Vector3).y < .6: return {}
	return {"y": (hit.position as Vector3).y, "n": hit.normal}

## Along a slope from p to the floor y at q: the floor under the way rising evenly the whole way (not a side step onto
## a stair's edge, which only meets the line half way).
func _ramp_between(p: Vector3, q: Vector3, y: float) -> bool:
	# (The floor's profile along the way, every 6 cm: a slope, and a slope running into a landing, rise a little at
	# each sample; a step (a stair's side edge, a slab's lip) is one jump between two samples.)
	var last := p.y
	for i in 8:
		var t := (i + 1) / 8.0
		var h := _floor_hit(p.lerp(q, t), JUMP_UP, DROP_MAX)
		if h.is_empty(): return false
		var hy: float = h.y
		# (No rise between two samples more than the feet step over (a sill, a seam); the normals of the samples
		# between are not asked: a ray down the joint of a stair's slab and its landing takes the slab's end.)
		if hy - last > LIP - .01: return false
		last = hy
	return absf(last - y) < .05

var dbg_at := Vector3.INF
var sampler
var tracer
var perf := false
## Every collider within 1.3 m of `l` (place-local), with its node and its box.
func _list_at(l: Vector3) -> void:
	space = player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 1.3
	q.shape = ball
	q.collision_mask = mask
	q.transform = Transform3D(Basis.IDENTITY, at(l) + Vector3.UP * 1.0)
	for hit in space.intersect_shape(q, 64):
		var co = hit.collider
		var info := ""
		if co is CollisionObject3D:
			var sn = (co as CollisionObject3D).shape_owner_get_owner((co as CollisionObject3D).shape_find_owner(int(hit.shape)))
			if sn is CollisionShape3D:
				var cs := sn as CollisionShape3D
				info = "%s centre %s" % [cs.shape.get_class(), str(lv(cs.global_position).snapped(Vector3.ONE * .01))]
				if cs.shape is BoxShape3D: info += " size %s yaw %.2f" % [str((cs.shape as BoxShape3D).size.snapped(Vector3.ONE * .01)), cs.global_rotation.y]
		print("PLAYTHROUGH DBG collider %s #%d %s layer %d" % [str(co.get_path()) if co is Node else str(co), int(hit.shape), info, co.collision_layer if co is CollisionObject3D else -1])
func _dbg(p: Vector3, what: String) -> void:
	if dbg_at.is_finite() and lv(p).distance_to(dbg_at) < 1.6: print("PLAYTHROUGH DBG %s at %s" % [what, str(lv(p).snapped(Vector3.ONE * .01))])

## Every spot the body reaches from `start` (world), within `box` (world), cheapest way first (a jump, a drop, a climb
## or a ladder costs more than walking), until a spot within `r` of `goal` (world) that `need` takes (or, with `goal`
## INF, until there is nowhere left). Returns the goal's key or null.
## How the body moves (scripts/player.gd): the feet step up only a lip (LIP_HEIGHT .16; more needs a jump, JUMP_SPEED
## 4.8 lifts it ~.8 m), walk slopes up to 44 degrees (a stair's sloped collider), drop off anything, crouch to fit,
## climb with `_try_mantle`, and ride ladders.
var _cost := {}
var _buckets := {}
var _c_max := 0

func _add(nk: Vector3i, n: Vector3, from_k: Vector3i, kind: int, crouch: bool, yaw: float, nc: int) -> void:
	if _cost.has(nk) and int(_cost[nk]) <= nc: return
	_cost[nk] = nc
	f_pos[nk] = n
	f_parent[nk] = from_k
	f_kind[nk] = kind
	f_low[nk] = crouch
	f_yaw[nk] = yaw
	if not _buckets.has(nc): _buckets[nc] = []
	(_buckets[nc] as Array).append(nk)
	_c_max = maxi(_c_max, nc)

## (The flood is the test's own work, all in one frame: `--perf` leaves that frame out.)
func flood(start: Vector3, goal: Vector3, r: float, box: AABB, need: Callable = Callable()) -> Variant:
	if sampler != null: sampler.busy(true)
	var found = _flood(start, goal, r, box, need)
	if sampler != null: sampler.busy(false)
	return found

func _flood(start: Vector3, goal: Vector3, r: float, box: AABB, need: Callable = Callable()) -> Variant:
	space = player.get_world_3d().direct_space_state
	f_pos.clear()
	f_parent.clear()
	f_kind.clear()
	f_low.clear()
	f_yaw.clear()
	f_ny.clear()
	_cost.clear()
	_buckets.clear()
	_c_max = 0
	var keep: Transform3D = player.global_transform
	var keep_crouch: bool = player.crouching
	player.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	player.process_mode = Node.PROCESS_MODE_DISABLED
	# (Off the whole metres the world is laid out on: the cells' rays never run down a seam.)
	start += Vector3(.013, 0, .017)
	var fy := _floor(start, .6, 2.0)
	if not is_nan(fy): start.y = fy
	# (The body stands there, so it fits: when the test's capsule says otherwise (a wall touched, a prop under the
	# feet), the nearest spot round it that does.)
	if not _fits(start, low):
		var found_at := Vector3.INF
		for rad: float in [.12, .25, .4, .6]:
			for i in 12:
				var o := Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * rad
				var y0 := _floor(start + o, .5, 1.0)
				if is_nan(y0): continue
				var c0 := Vector3(start.x + o.x, y0, start.z + o.z)
				if _fits(c0, low):
					found_at = c0
					break
			if found_at.is_finite(): break
		if found_at.is_finite(): start = found_at
		else: print("PLAYTHROUGH [%s] the flood's start %s does not fit" % [leg_name, str(lv(start).snapped(Vector3.ONE * .01))])
	var k0 := _key(start)
	f_pos[k0] = start
	f_parent[k0] = null
	f_kind[k0] = WALK
	f_low[k0] = not _fits(start, stand)
	f_yaw[k0] = 0.0
	_cost[k0] = 0
	_buckets[0] = [k0]
	var c := 0
	var done := {}
	var found = null
	var climbs := 0
	var t0 := Time.get_ticks_msec()
	while c <= _c_max:
		if not _buckets.has(c) or (_buckets[c] as Array).is_empty():
			_buckets.erase(c)
			c += 1
			continue
		var k: Vector3i = (_buckets[c] as Array).pop_back()
		if done.has(k) or int(_cost[k]) != c: continue
		done[k] = true
		var p: Vector3 = f_pos[k]
		var crouched: bool = f_low[k]
		if goal.is_finite() and p.distance_to(goal) < r and (not need.is_valid() or need.call(p)):
			found = k
			break
		var blocked := false
		for o: Vector2 in OFFS:
			var step := Vector3(o.x, 0, o.y) * CELL
			var q := p + step
			if not box.has_point(q): continue
			var diag := o.x != 0 and o.y != 0
			var hw := _floor_hit(q, JUMP_UP, DROP_MAX)
			if hw.is_empty():
				blocked = true
				_dbg(q, "no floor")
				continue
			var y: float = hw.y
			var kind := WALK
			var on_ramp := false
			if absf(y - p.y) > LIP:
				on_ramp = (hw.n as Vector3).y >= SLOPE_N and _ramp_between(p, q, y)
			if y - p.y > LIP:
				if not on_ramp:
					# (Under it a floor the feet just step to: under a table's top, the floor.)
					var hl := _floor_hit(q, LIP, DROP_MAX)
					if not hl.is_empty() and float(hl.y) - p.y <= LIP and _fits(Vector3(q.x, hl.y, q.z), low):
						y = hl.y
					elif y - p.y > JUMP_UP or crouched:
						blocked = true
						_dbg(q, "too high %.2f" % (y - p.y))
						continue
					else:
						kind = JUMP
			if kind == WALK and p.y - y > DROP_WALK: kind = DROP
			_dbg(q, "try from %s: floor %.2f n %.2f kind %d ramp %s" % [str(lv(p).snapped(Vector3.ONE * .01)), y, (hw.n as Vector3).y, kind, str(on_ramp)])
			var n := Vector3(q.x, y, q.z)
			var nk := _key(n)
			if done.has(nk): continue
			# (Half way across at the higher of the two floors: a drop leaves its edge level before it falls; only a
			# ramp goes between them on its slope.)
			var mid := p.lerp(n, .5)
			if kind == JUMP or kind == DROP or (p.y - y > LIP and not on_ramp): mid.y = maxf(p.y, y)
			else:
				# (The highest floor the body's round foot passes over: a sill, a wall's top a little proud of a stair's
				# last tread, is stepped over, not walked through.)
				var top := minf(p.y, y)
				for t: float in [.25, .5, .75]:
					var hs := _floor_hit(p.lerp(q, t), JUMP_UP, DROP_MAX)
					if not hs.is_empty(): top = maxf(top, minf(float(hs.y), maxf(p.y, y) + .02))
				mid.y = top
			var ny: float = minf((hw.n as Vector3).y, f_ny.get(k, 1.0)) if y == float(hw.y) else 1.0
			var low_here := false
			if _fits(n, stand, ny) and _fits(mid, stand, ny): low_here = false
			elif kind != JUMP and _fits(n, low, ny) and _fits(mid, low, ny): low_here = true
			else:
				blocked = true
				_dbg(q, "no room (%s) n %s mid %s: %s / %s" % [["walk", "climb", "ladder", "drop", "jump"][kind], str(lv(n).snapped(Vector3.ONE * .01)), str(lv(mid).snapped(Vector3.ONE * .01)), _who_at(n, stand, ny), _who_at(mid, stand, ny)])
				continue
			# (Diagonals: both sides of the corner open, or the body clips it.)
			if diag:
				var s1 := p + Vector3(o.x * CELL, maxf(0.0, y - p.y), 0)
				var s2 := p + Vector3(0, maxf(0.0, y - p.y), o.y * CELL)
				if not _fits(s1, low) or not _fits(s2, low): continue
			var extra := 0
			if kind == DROP: extra = 30
			elif kind == JUMP: extra = 300
			var nc := c + (14 if diag else 10) * (2 if low_here else 1) + extra
			_add(nk, n, k, kind, low_here, atan2(-step.x, -step.z), nc)
			if f_parent.get(nk) == k: f_ny[nk] = (hw.n as Vector3).y if y == float(hw.y) else 1.0
		# The ladders: from the foot (in its volume, facing it) to where its top steps off.
		for l: Array in InteriorPlayer.ladders:
			var bx: AABB = l[0]
			if bx.has_point(p + Vector3.UP * .3):
				var off: Vector3 = l[2]
				var into: Vector3 = -(l[1] as Vector3)
				_add(_key(off), off, k, LADDER, not _fits(off + Vector3.UP * .05, stand), atan2(-into.x, -into.z), c + 60)
		if blocked and not crouched:
			for turn in 8:
				# (Walked up to whatever is in front first, as a player does before the hands go up.)
				var b := Basis(Vector3.UP, TAU * turn / 8.0)
				var fwd := -b.z
				var from := p
				for i in 5:
					var nx := p + fwd * (.12 * (i + 1))
					if not _fits(nx, stand) or is_nan(_floor(nx, .1, .3)): break
					from = nx
				player.global_transform = Transform3D(b, from)
				player.force_update_transform()
				player.mantling = false
				if not player._try_mantle(true): continue
				var to: Vector3 = player._mantle.to
				player.mantling = false
				player.crouching = false
				player._capsule.height = InteriorPlayer.STANDING_HEIGHT
				player._collision.position.y = InteriorPlayer.STANDING_HEIGHT * .5
				if not box.has_point(to): continue
				var nk := _key(to)
				if done.has(nk): continue
				climbs += 1
				_dbg(from, "climb to %s" % str(lv(to).snapped(Vector3.ONE * .01)))
				# (A climb starts where the walk up to the wall ended: a spot of its own on the way.)
				var pk := k
				var pc := c
				if from.distance_to(p) > .05:
					var fk := Vector3i(roundi(from.x / CELL * 4.0), roundi(from.z / CELL * 4.0), 100000 + roundi(from.y * 4.0))
					f_pos[fk] = from
					f_parent[fk] = k
					f_kind[fk] = WALK
					f_low[fk] = false
					f_yaw[fk] = TAU * turn / 8.0
					_cost[fk] = c + 3
					done[fk] = true
					pk = fk
					pc = c + 3
				_add(nk, to, pk, CLIMB, false, TAU * turn / 8.0, pc + 80)
	player.global_transform = keep
	player.crouching = keep_crouch
	player._capsule.height = InteriorPlayer.CROUCH_HEIGHT if keep_crouch else InteriorPlayer.STANDING_HEIGHT
	player._collision.position.y = player._capsule.height * .5
	player.process_mode = Node.PROCESS_MODE_INHERIT
	print("PLAYTHROUGH flood %s: %d spots, %d climbs, %d ms%s" % [leg_name, done.size(), climbs, Time.get_ticks_msec() - t0, "" if found != null or not goal.is_finite() else " - GOAL NOT REACHED"])
	# (Only what was reached is kept: the map and the audit read f_pos. A found goal keeps its way.)
	for kk in f_pos.keys():
		if not done.has(kk): f_pos.erase(kk)
	return found

func _nearest_to(goal: Vector3) -> Vector3:
	var best := INF
	var at_b := Vector3.INF
	for k in f_pos:
		var d: float = (f_pos[k] as Vector3).distance_to(goal)
		if d < best:
			best = d
			at_b = f_pos[k]
	return at_b

func _path(k) -> Array:
	var out: Array = []
	while k != null:
		out.push_front(k)
		k = f_parent[k]
	return out

# ---------------------------------------------------------------- walking it

var _jump_ev := InputEventAction.new()

func _hold(action: String, on: bool) -> void:
	if not InputMap.has_action(action): return
	if on: Input.action_press(action)
	else: Input.action_release(action)

func _release_all() -> void:
	for a in ["forward", "back", "left", "right", "crouch", "jump", "run", "sneak"]:
		if InputMap.has_action(a): Input.action_release(a)

func _face(to: Vector3) -> void:
	var d: Vector3 = to - player.global_position
	d.y = 0.0
	if d.length() < .01: return
	player.rotation.y = atan2(-d.x, -d.z)

func _flat(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()

## The farthest of the next spots straight ahead with nothing in the body's way (the corner cut a player cuts).
func _ahead(path: Array, i: int) -> int:
	var best := i
	var from: Vector3 = player.global_position
	for j in range(i, mini(i + 10, path.size())):
		if f_kind[path[j]] != WALK or f_low[path[j]] != f_low[path[i]]: break
		var to: Vector3 = f_pos[path[j]]
		if absf(to.y - from.y) > 1.0: break
		var ok := true
		var n := int(_flat(from, to) / .25) + 1
		var last_y := from.y
		for s in n:
			var t := (s + 1.0) / n
			var pt := from.lerp(to, t)
			var fy := _floor(Vector3(pt.x, last_y, pt.z), LIP, DROP_WALK)
			if is_nan(fy) or not _fits(Vector3(pt.x, fy, pt.z), stand if not f_low[path[i]] else low):
				ok = false
				break
			last_y = fy
		if not ok: break
		best = j
	return best

## Straight from `from` to `to` on the feet: the floor under the way within a step of the last, room for the body
## all along it.
func _clear_line(from: Vector3, to: Vector3, crouched := false) -> bool:
	var n := int(_flat(from, to) / .2) + 1
	var last_y := from.y
	for s in n:
		var pt := from.lerp(to, (s + 1.0) / n)
		var fy := _floor(Vector3(pt.x, last_y, pt.z), LIP, DROP_WALK)
		if is_nan(fy) or not _fits(Vector3(pt.x, fy, pt.z), low if crouched else stand): return false
		last_y = fy
	return true

func _there(goal: Vector3, r: float, want: String, need: Callable) -> bool:
	var pos: Vector3 = player.global_position
	if pos.distance_to(goal) >= r: return false
	if need.is_valid() and not need.call(pos): return false
	return want == "" or m.candidate(1) == want

## Walk the player from where it stands to within `r` of `goal_l` (place-local), as a player: forward toward the
## way, jump at a step or a wall (a climb), crouch where it is low, into a ladder and up. Re-planned from where it is
## when it stops getting anywhere; FAIL when the flood cannot get there or the body cannot. `want`: the E prompt that
## has to be up there (pressing E needs it); `need`: what a spot has to be (place-agnostic, world position).
func go(goal_l: Vector3, r: float, box_l: AABB, label: String, want := "", need: Callable = Callable(), seconds := 240.0) -> bool:
	var goal := at(goal_l)
	var box := AABB(at(box_l.position), box_l.size)
	var tries := 0
	var t_end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while tries < 4:
		tries += 1
		if _there(goal, r, want, need): return true
		var gk = flood(player.global_position, goal, r * .8, box, need)
		if gk == null and tries < 4:
			# (As far as it goes for now: the world changes on the way, a scripted scare moves what was in the way, a
			# door opens. Walked there, then looked at again.)
			var nk = null
			var best := INF
			for kk in f_pos:
				var dd: float = (f_pos[kk] as Vector3).distance_to(goal)
				if dd < best:
					best = dd
					nk = kk
			if nk != null and (f_pos[nk] as Vector3).distance_to(player.global_position) > 1.5:
				print("PLAYTHROUGH [%s] %s: no way yet; walking as near as it goes (%s) and looking again" % [leg_name, label, str(lv(f_pos[nk]).snapped(Vector3.ONE * .1))])
				await _walk(_path(nk), f_pos[nk], .6, "", Callable(), t_end)
				await frames(30)
				continue
		if gk == null:
			var near := _nearest_to(goal)
			_map("NOWAY_%s_%d" % [leg_name, failed.size()], f_pos.duplicate(), [])
			if dbg_at.is_finite():
				for kk in f_pos:
					if lv(f_pos[kk]).distance_to(dbg_at) < 2.5: print("PLAYTHROUGH DBG reached %s" % str(lv(f_pos[kk]).snapped(Vector3.ONE * .01)))
			fail("%s: NO WAY there for the body: %s (the nearest it gets: %s, %.1f m off)" % [label, str(goal_l.snapped(Vector3.ONE * .1)), str(lv(near).snapped(Vector3.ONE * .1)), near.distance_to(goal)])
			_last_near = near
			return false
		var path := _path(gk)
		if dbg_at.is_finite():
			for pk in path:
				if lv(f_pos[pk]).distance_to(dbg_at) < 4.0: print("PLAYTHROUGH DBG path %s kind %d low %s" % [str(lv(f_pos[pk]).snapped(Vector3.ONE * .01)), f_kind[pk], str(f_low[pk])])
		var jumps: Array = []
		for pi in path.size():
			if f_kind[path[pi]] == JUMP and (f_pos[path[pi]] as Vector3).y - (f_pos[path[pi - 1]] as Vector3).y < InteriorPlayer.MANTLE_LOW:
				var a0: Vector3 = lv(f_pos[path[pi - 1]])
				var a1: Vector3 = lv(f_pos[path[pi]])
				jumps.append("%s up %.2f m" % [str(a1.snapped(Vector3.ONE * .1)), a1.y - a0.y])
		if not jumps.is_empty(): note("%s: the only way has a step the feet do not take (a jump): %s" % [label, ", ".join(jumps)])
		var res: int = await _walk(path, goal, r, want, need, t_end)
		if res == 1:
			print("PLAYTHROUGH [%s] reached %s (%s)" % [leg_name, label, str(here().snapped(Vector3.ONE * .1))])
			await snap("%s_%02d_there" % [leg_name, _snaps])
			return true
		if res == 2: break
		print("PLAYTHROUGH [%s] %s: stopped at %s, planning again" % [leg_name, label, str(here().snapped(Vector3.ONE * .1))])
	_last_near = player.global_position
	fail("%s: the body could not get there; STUCK at %s on the way to %s" % [label, str(here().snapped(Vector3.ONE * .1)), str(goal_l.snapped(Vector3.ONE * .1))])
	await snap("%s_%02d_STUCK" % [leg_name, _snaps])
	return false

var _last_near := Vector3.INF
var _approach_best := INF
var _approach_t := 0

## 1 there, 0 stuck (plan again), 2 out of time.
func _walk(path: Array, goal: Vector3, r: float, want: String, need: Callable, t_end: int) -> int:
	var i := 1
	var best_d := INF
	var stall := 0
	var tries := 0
	while i < path.size():
		if Time.get_ticks_msec() > t_end:
			_release_all()
			return 2
		await _keep_alive()
		var pos: Vector3 = player.global_position
		walked.append(pos)
		_walk_frames += 1
		if dbg_at.is_finite() and _walk_frames % 20 == 0 and lv(pos).distance_to(dbg_at) < 3.0:
			print("PLAYTHROUGH DBG walk at %s i %d/%d next %s crouching %s vel %s yaw %.2f floor %s mantling %s" % [str(lv(pos).snapped(Vector3.ONE * .01)), i, path.size(), str(lv(f_pos[path[mini(i, path.size() - 1)]]).snapped(Vector3.ONE * .01)), str(player.crouching), str(player.velocity.snapped(Vector3.ONE * .01)), player.rotation.y, str(player.is_on_floor()), str(player.mantling)])
			for sc in player.get_slide_collision_count():
				var col: KinematicCollision3D = player.get_slide_collision(sc)
				print("PLAYTHROUGH DBG   touching %s n %s at %s" % [str(col.get_collider().name) if col.get_collider() is Node else "?", str(col.get_normal().snapped(Vector3.ONE * .01)), str(lv(col.get_position()).snapped(Vector3.ONE * .01))])
		if shots and _walk_frames % 420 == 0: await snap("%s_%02d" % [leg_name, _snaps])
		if _there(goal, r, want, need):
			_release_all()
			return 1
		# Past the spots already walked by (on the way, or the corner cut), the next.
		var furthest := -1
		for j in range(i, mini(i + 12, path.size())):
			var fk: int = f_kind[path[j]]
			if fk != WALK and fk != DROP: break
			var fp: Vector3 = f_pos[path[j]]
			# (Not past a spot the way starts up from (a stair's foot) without standing on it: cut, the corner goes
			# over the stair's side edge.)
			if _flat(pos, fp) < .4 and absf(pos.y - fp.y) < .8:
				if j + 1 < path.size() and (f_kind[path[j + 1]] == WALK or f_kind[path[j + 1]] == DROP) and _flat(pos, fp) > .15 						and not _clear_line(pos, f_pos[path[j + 1]], f_low[path[j + 1]]): continue
				furthest = j
		if furthest >= i: i = furthest + 1
		if i >= path.size(): break
		var k: Vector3i = path[i]
		var p: Vector3 = f_pos[k]
		var kind: int = f_kind[k]
		# Crouched for the low spots just ahead, up again past them.
		var low_soon := false
		for j in range(i, mini(i + 3, path.size())):
			if f_low[path[j]]: low_soon = true
		_hold("crouch", low_soon)
		if kind == CLIMB or kind == JUMP:
			var from: Vector3 = f_pos[path[i - 1]]
			# (Lined up first, as a player does at a ledge: onto the spot, slowed, square to the climb.)
			if _flat(pos, from) > .14 and not player.mantling:
				_face(from)
				_hold("forward", true)
				_hold("sneak", _flat(pos, from) < .6)
				# (Not getting onto it (fallen off, the other side of something): planned again.)
				var dd := _flat(pos, from) + absf(pos.y - from.y)
				if dd < _approach_best - .05:
					_approach_best = dd
					_approach_t = 0
				else:
					_approach_t += 1
					if _approach_t > 60 * 4:
						_approach_best = INF
						_approach_t = 0
						_release_all()
						return 0
				continue
			_approach_best = INF
			_approach_t = 0
			_hold("sneak", false)
			_hold("forward", false)
			if kind == CLIMB: player.rotation.y = f_yaw[k]
			else: _face(p)
			await frames(8)
			_hold("forward", true)
			if not player.mantling: player.request_jump()
			await frames(6)
			for w in 90:
				if not player.mantling and player.is_on_floor(): break
				await frames(1)
			await frames(3)
			if player.global_position.y > p.y - .25 and _flat(player.global_position, p) < 1.0:
				i += 1
				tries = 0
			else:
				tries += 1
				if tries > 4:
					_release_all()
					return 0
			continue
		if kind == LADDER:
			var foot: Vector3 = f_pos[path[i - 1]]
			player.rotation.y = f_yaw[k]
			_hold("forward", true)
			var t := 0
			while _flat(player.global_position, p) > .2 or player.on_ladder:
				await frames(1)
				t += 1
				if t > 60 * 25:
					_release_all()
					return 0
				if not player.on_ladder and t > 120 and _flat(player.global_position, foot) > 1.5 and _flat(player.global_position, p) > 1.5: break
			i += 1
			continue
		var j := _ahead(path, i) if kind == WALK and not f_low[k] else i
		_face(f_pos[path[j]])
		_hold("forward", true)
		var left := 0.0
		for jj in range(i, path.size()): left += 1.0
		if left < best_d - .5:
			best_d = left
			stall = 0
		else:
			stall += 1
			if stall > 60 * 6:
				_release_all()
				return 0
	_release_all()
	# The last bit: straight at the goal.
	for f in 300:
		if _there(goal, r, want, need): return 1
		_face(goal)
		_hold("forward", player.global_position.distance_to(goal) > r * .5)
		await _keep_alive()
	_release_all()
	return 1 if _there(goal, r, want, need) else 0

## A frame of play: the infected near the squad shot down (as a player would), the talk listened through.
var _ka := 0
func _keep_alive() -> void:
	await frames(1)
	_ka += 1
	if _ka % 20 == 0:
		_shoot_near(26.0)
		if m.candidate(1) == "hosp_listen": _interact("hosp_listen")

func _shoot_near(within: float) -> void:
	for k in m.enemies.keys():
		var z = m.enemies[k]
		if not is_instance_valid(z) or z.has_meta("boss") or z.get("dead") == true: continue
		if z.global_position.distance_to(player.global_position) < within:
			var t := Time.get_ticks_usec()
			m.damage(1, k, "head", z.global_position + Vector3.UP * 1.5, Vector3.FORWARD, 999.0, 60.0)
			_game_us += Time.get_ticks_usec() - t
			# (`--perf`: one a time, as a player shoots: all in range at once was twelve deaths in one frame.)
			if perf: return

func listen(flag: String, frames_max := 2400) -> bool:
	for i in frames_max:
		if bool(m.flags.get(flag, false)): return true
		if m.candidate(1) == "hosp_listen" and i % 6 == 0: _interact("hosp_listen")
		await _keep_alive()
	return bool(m.flags.get(flag, false))

func wait_flag(flag: String, frames_max := 1200) -> bool:
	for i in frames_max:
		if bool(m.flags.get(flag, false)): return true
		await _keep_alive()
	return false

## E on what the player stands by.
func press(action: String, label: String) -> bool:
	for i in 30:
		if m.candidate(1) == action:
			_interact(action)
			await frames(6)
			return true
		await frames(2)
	fail("%s: no '%s' where the player stands (%s, candidate '%s')" % [label, action, str(here().snapped(Vector3.ONE * .1)), m.candidate(1)])
	return false

## After a FAIL: the player put at the goal so the run goes on (said in the log).
func put(l: Vector3, yaw := PI) -> void:
	session.debug_move_one(1, at(l), yaw)
	await frames(15)

func step(l: Vector3, r: float, box_l: AABB, label: String, want := "", need: Callable = Callable()) -> void:
	if not await go(l, r, box_l, label, want, need):
		# (Put where the body could get nearest when that is close, else at the goal itself.)
		var to: Vector3 = at(l)
		if _last_near.is_finite() and _last_near.distance_to(at(l)) < 2.5: to = _last_near
		print("PLAYTHROUGH [%s] put at %s to go on" % [leg_name, str(lv(to).snapped(Vector3.ONE * .1))])
		session.debug_move_one(1, to + Vector3.UP * .05, player.rotation.y)
		await frames(15)

# ---------------------------------------------------------------- the audit: invisible walls, the map

var proxies := {}
var invisible := {}
var q_phys: PhysicsRayQueryParameters3D
var q_any: PhysicsRayQueryParameters3D

## The whole reach from where the player stands, scanned and drawn.
func survey(name: String, box_l: AABB, indoor := true) -> void:
	if not audit: return
	await frames(2)
	flood(player.global_position, Vector3.INF, 0.0, AABB(at(box_l.position), box_l.size))
	var reach := f_pos.duplicate()
	var lows := f_low.duplicate()
	var box := AABB(at(box_l.position), box_l.size)
	# (The session's frame (mission.render, which sets what each place shows from the player) held while the floor is
	# looked over: what is drawn is what the place shows from each patch of floor, as its viewpoint culling (`_view`)
	# would show it to someone standing there. Its colliders stay: only `_process` stops.)
	session.set_process(false)
	# (Up to 40 m over the floor too: the open-overhead check looks for anything drawn above.)
	var tb := box.grow(2.0)
	tb.size.y += 40.0
	_twins(tb)
	if dbg_at.is_finite():
		var pt := at(dbg_at)
		for node in game.find_children("*", "GeometryInstance3D", true, false):
			var gi := node as GeometryInstance3D
			var bb: AABB = gi.global_transform * gi.get_aabb()
			if not bb.grow(.05).has_point(pt): continue
			var mesh := _mesh_of(gi)
			pass
		for wait in 2: await physics_frame
		for lift: float in [1.8, 5.0]:
			var qq := PhysicsRayQueryParameters3D.create(pt - Vector3.UP * (16.0 - 8.4 - lift), pt + Vector3.UP * 30.0, PROXY_ANY)
			qq.hit_back_faces = true
			var hh := space.intersect_ray(qq)
			print("PLAYTHROUGH DBG up-ray from %.1f: %s" % [lift, str(hh.get("collider")) + " at " + str(lv(hh.position).snapped(Vector3.ONE * .01)) if not hh.is_empty() else "nothing"])
		for node in game.find_children("*", "GeometryInstance3D", true, false):
			var gi := node as GeometryInstance3D
			var bb: AABB = gi.global_transform * gi.get_aabb()
			if not bb.grow(.05).has_point(pt): continue
			var mesh := _mesh_of(gi)
			print("PLAYTHROUGH DBG mesh %s class %s drawn %s visible %s surfaces %d twinned %s layers %d aabb %s" % [str(game.get_path_to(gi)), gi.get_class(), str(_drawn(gi)), str(gi.is_visible_in_tree()), mesh.get_surface_count() if mesh != null else -1, str(proxies.has(gi.get_instance_id())), gi.layers, str(bb.size.snapped(Vector3.ONE * .1))])
	await frames(2)
	space = player.get_world_3d().direct_space_state
	var dirs: Array = []
	for i in 8: dirs.append(Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)))
	var groups := {}
	for k in reach:
		var l: Vector3 = lv(reach[k])
		var g := Vector3i(floori(l.x / 3.0), floori(l.y / 2.0), floori(l.z / 3.0))
		if not groups.has(g): groups[g] = []
		(groups[g] as Array).append(k)
	var spots := {}
	var open: Array = []
	var cells := {}
	for g: Vector3i in groups:
		var ks: Array = groups[g]
		_set_view(lv(reach[ks[0]]) + Vector3.UP * 1.6)
		_twins_show()
		await physics_frame
		space = player.get_world_3d().direct_space_state
		for k in ks:
			var p: Vector3 = reach[k]
			for h: float in ([.45, 1.05, 1.6] if not lows[k] else [.3, .7]):
				for d: Vector3 in dirs:
					_feet_y = p.y
					var hit = _ray(p + Vector3.UP * h, d)
					if hit != null:
						var hp3: Vector3 = hit.position
						var cell := Vector3i(floori(hp3.x / 1.0), floori(hp3.y / 1.0), floori(hp3.z / 1.0))
						var c: Dictionary = spots.get(cell, {"at": hp3, "rays": 0, "from": p, "shape": _shape_box(hit)})
						c.rays += 1
						spots[cell] = c
			# Indoors: floor with nothing drawn over it (a ceiling the view leaves out, a room with none): black void.
			if indoor and not lows[k]:
				q_any.from = p + Vector3.UP * 1.8
				q_any.to = p + Vector3.UP * 40.0
				if space.intersect_ray(q_any).is_empty():
					open.append(p)
					var oc := Vector2i(floori(lv(p).x / 2.0), floori(lv(p).z / 2.0))
					cells[oc] = int(cells.get(oc, 0)) + 1
	var list: Array = []
	for c in spots.values():
		if c.rays < 3: continue
		var info := ""
		if (c.shape as Array).size() == 2:
			var xf: Transform3D = c.shape[0]
			info = " box at %s size %s" % [str(lv(xf.origin).snapped(Vector3.ONE * .01)), str((c.shape[1] as Vector3).snapped(Vector3.ONE * .01))]
		list.append({"area": name, "at": _r(lv(c.at)), "from": _r(lv(c.from)), "rays": c.rays, "world": _r(c.at), "eye": c.from + Vector3.UP * 1.5, "aim": c.at, "box": c.shape, "info": info})
		print("PLAYTHROUGH INVISIBLE [%s] %s (%d rays) from %s%s" % [name, str(lv(c.at).snapped(Vector3.ONE * .1)), c.rays, str(lv(c.from).snapped(Vector3.ONE * .1)), info])
	list.sort_custom(func(a, b): return int(a.rays) > int(b.rays))
	invisible[name] = list
	if indoor:
		for oc: Vector2i in cells:
			print("PLAYTHROUGH OPEN [%s] nothing drawn overhead at x %d..%d z %d..%d (%d spots)" % [name, oc.x * 2, oc.x * 2 + 2, oc.y * 2, oc.y * 2 + 2, cells[oc]])
		var olist: Array = []
		for oc: Vector2i in cells: olist.append([oc.x * 2 + 1, oc.y * 2 + 1, cells[oc]])
		invisible[name + "_open"] = olist
	_map(name, reach, list, open)
	_write()
	if shots:
		var n := 0
		for c: Dictionary in list:
			n += 1
			if n > 40: break
			await shot("%s_inv%02d_%d,%d,%d" % [name, n, roundi(c.at[0]), roundi(c.at[1]), roundi(c.at[2])], c.eye, c.aim, c.box)
		# (A picture from the middle of each patch of floor with nothing drawn over it, looking up and ahead.)
		var done_o := {}
		for op: Vector3 in open:
			var oc := Vector2i(floori(lv(op).x / 4.0), floori(lv(op).z / 4.0))
			if done_o.has(oc) or done_o.size() >= 12: continue
			done_o[oc] = true
			await shot("%s_open_%d,%d" % [name, roundi(lv(op).x), roundi(lv(op).z)], op + Vector3.UP * 1.5, op + Vector3(0, 4.0, 3.0))
	for id in proxies:
		if is_instance_valid(proxies[id][0]): (proxies[id][0] as StaticBody3D).queue_free()
	proxies.clear()
	session.set_process(true)
	await frames(2)

func _set_view(v: Vector3) -> void:
	if place == null: return
	if place == m.hospital: place._view(v, m.flags)
	else: place._view(v)

func _r(v: Vector3) -> Array: return [snappedf(v.x, .01), snappedf(v.y, .01), snappedf(v.z, .01)]

func _ray(from: Vector3, d: Vector3) -> Variant:
	var to := from + d * 1.2
	q_phys.from = from
	q_phys.to = to
	q_phys.exclude = [player.get_rid()]
	var ph := space.intersect_ray(q_phys)
	if ph.is_empty() or not _solid(ph): return null
	var pd := from.distance_to(ph.position)
	q_any.from = from
	q_any.to = to + d * .4
	var ah := space.intersect_ray(q_any)
	var ad := from.distance_to(ah.position) if not ah.is_empty() else INF
	if ad <= pd + .35: return null
	if _near(ph.position, .3): return null
	# (A drawn top over where the ray stopped, a table's or a car's, is what the body meets there: not a wall of
	# nothing.)
	# (A column 30 cm wide: a handrail's thin pipe over a railing's box counts.)
	var hgt := maxf(.1, 1.85 - (from.y - _feet_y))
	_col.size = Vector3(.3, hgt, .3)
	_q_col.shape = _col
	_q_col.collision_mask = PROXY_ANY
	_q_col.transform = Transform3D(Basis.IDENTITY, ph.position + d * .06 + Vector3.UP * (hgt * .5 + .02))
	if not space.intersect_shape(_q_col, 1).is_empty(): return null
	return ph

var _ball := SphereShape3D.new()
var _feet_y := 0.0
var _col := BoxShape3D.new()
var _q_col := PhysicsShapeQueryParameters3D.new()
var _q_near := PhysicsShapeQueryParameters3D.new()
## Anything drawn within r of `p`.
func _near(p: Vector3, r: float) -> bool:
	_ball.radius = r
	_q_near.shape = _ball
	_q_near.collision_mask = PROXY_ANY
	_q_near.transform = Transform3D(Basis.IDENTITY, p)
	return not space.intersect_shape(_q_near, 1).is_empty()

## The box of the shape a ray hit (world): [Transform3D, size] or [].
func _shape_box(hit: Dictionary) -> Array:
	var co = hit.collider
	if not co is CollisionObject3D: return []
	var owner_id: int = (co as CollisionObject3D).shape_find_owner(int(hit.shape))
	var sn = (co as CollisionObject3D).shape_owner_get_owner(owner_id)
	if sn is CollisionShape3D and (sn as CollisionShape3D).shape is BoxShape3D:
		return [(sn as CollisionShape3D).global_transform, ((sn as CollisionShape3D).shape as BoxShape3D).size]
	return []

# ---------------------------------------------------------------- pictures (--shots, run with a window)

var shots := false
var _cam: Camera3D
var _lines: MeshInstance3D

## A picture from `eye` at `aim` (world), lit by a work light, a box outlined in blue: no bodycam lens.
func shot(label: String, eye: Vector3, aim: Vector3, box: Array = []) -> void:
	if DisplayServer.get_name() == "headless": return
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 80.0
		_cam.far = 300.0
		# (In the viewport the player's camera draws into: the game draws its world in a viewport of its own.)
		var vp: Viewport = player.camera.get_viewport() if player.get("camera") != null else root
		vp.add_child(_cam)
		var lamp := OmniLight3D.new()
		lamp.light_energy = 2.2
		lamp.omni_range = 30.0
		lamp.omni_attenuation = .7
		_cam.add_child(lamp)
		_lines = MeshInstance3D.new()
		_lines.mesh = ImmediateMesh.new()
		var em := StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.no_depth_test = true
		em.vertex_color_use_as_albedo = true
		_lines.material_override = em
		_cam.get_parent().add_child(_lines)
	var keep: Camera3D = _cam.get_viewport().get_camera_3d()
	# (Drawn as the place shows it from the eye: the night held still meanwhile.)
	var was: bool = session.is_processing()
	session.set_process(false)
	_set_view(lv(eye))
	_cam.current = true
	# (The game's overlays off (the hud, the drawn gun, the bodycam lens): this camera's own picture.)
	var hidden: Array = []
	for cl in game.find_children("*", "CanvasLayer", true, false):
		if (cl as CanvasLayer).visible:
			(cl as CanvasLayer).visible = false
			hidden.append(cl)
	_cam.global_position = eye
	if (aim - eye).length() > .05: _cam.look_at(aim, Vector3.UP)
	var im := _lines.mesh as ImmediateMesh
	im.clear_surfaces()
	if box.size() == 2:
		var xf: Transform3D = box[0]
		var hs: Vector3 = box[1] * .5
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		for e: Array in [[0,1],[1,3],[3,2],[2,0],[4,5],[5,7],[7,6],[6,4],[0,4],[1,5],[2,6],[3,7]]:
			for k: int in e:
				im.surface_set_color(Color(.2, .7, 1.0))
				im.surface_add_vertex(xf * Vector3(hs.x * (1 if k & 1 else -1), hs.y * (1 if k & 2 else -1), hs.z * (1 if k & 4 else -1)))
		im.surface_end()
	# (A red cross where the ray stopped.)
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for ax: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		im.surface_set_color(Color(1, .15, .1))
		im.surface_add_vertex(aim - ax * .25)
		im.surface_set_color(Color(1, .15, .1))
		im.surface_add_vertex(aim + ax * .25)
	im.surface_end()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_save(label, _cam.get_viewport())
	im.clear_surfaces()
	if keep != null: keep.current = true
	for cl in hidden:
		if is_instance_valid(cl): (cl as CanvasLayer).visible = true
	session.set_process(was)

var _snaps := 0
var _walk_frames := 0
## What the player sees now (the game's own camera, bodycam and all).
func snap(label: String) -> void:
	_snaps += 1
	if not shots or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	_save("walk_%s" % label)

func _save(label: String, vp: Viewport = null) -> void:
	var img: Image = (vp if vp != null else root.get_viewport()).get_texture().get_image()
	img.resize(960, 540)
	img.convert(Image.FORMAT_RGB8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "/shots"))
	img.save_jpg(ProjectSettings.globalize_path(out_dir + "/shots/%s.jpg" % label.validate_filename()), .86)

func _write() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var f := FileAccess.open(out_dir + "/invisible.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(invisible, " "))
	f.close()

## The reach from above: floor spots shaded by height (crouch spots blue), the walked way white, invisible spots red.
func _map(name: String, reach: Dictionary, list: Array, open: Array = []) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var ylo := INF
	var yhi := -INF
	for k in reach:
		var p: Vector3 = lv(reach[k])
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
		ylo = minf(ylo, p.y)
		yhi = maxf(yhi, p.y)
	if not lo.is_finite(): return
	var px := 8
	var w := int((hi.x - lo.x) / CELL) + 3
	var hgt := int((hi.y - lo.y) / CELL) + 3
	var img := Image.create(w * px, hgt * px, false, Image.FORMAT_RGB8)
	img.fill(Color(.08, .08, .1))
	var grid := Color(.13, .13, .16)
	for gx in range(int(ceil(lo.x)), int(hi.x) + 1):
		if gx % 2 != 0: continue
		var ix := int((gx - lo.x) / CELL + 1) * px
		if ix >= 0 and ix < w * px: img.fill_rect(Rect2i(ix, 0, 1, hgt * px), grid)
	for gz in range(int(ceil(lo.y)), int(hi.y) + 1):
		if gz % 2 != 0: continue
		var iz := (hgt - 1 - int((gz - lo.y) / CELL + 1)) * px
		if iz >= 0 and iz < hgt * px: img.fill_rect(Rect2i(0, iz, w * px, 1), grid)
	for k in reach:
		var p: Vector3 = lv(reach[k])
		var t := (p.y - ylo) / maxf(.1, yhi - ylo)
		var c := Color.from_hsv(.33 - .33 * t, .55, .85) if not f_low.get(k, false) else Color(.3, .5, 1.0)
		var ix := int((p.x - lo.x) / CELL + 1)
		var iz := hgt - 1 - int((p.z - lo.y) / CELL + 1)
		img.fill_rect(Rect2i(ix * px + 1, iz * px + 1, px - 1, px - 1), c)
	for wp: Vector3 in walked:
		var p := lv(wp)
		var ix := int((p.x - lo.x) / CELL + 1)
		var iz := hgt - 1 - int((p.z - lo.y) / CELL + 1)
		if ix >= 0 and iz >= 0 and ix < w and iz < hgt: img.fill_rect(Rect2i(ix * px + 3, iz * px + 3, 2, 2), Color.WHITE)
	for op: Vector3 in open:
		var p := lv(op)
		var ix := int((p.x - lo.x) / CELL + 1)
		var iz := hgt - 1 - int((p.z - lo.y) / CELL + 1)
		img.fill_rect(Rect2i(ix * px + 2, iz * px + 2, px - 3, px - 3), Color(1, 0, 1))
	for c: Dictionary in list:
		var p := Vector3(c.at[0], c.at[1], c.at[2])
		var ix := int((p.x - lo.x) / CELL + 1)
		var iz := hgt - 1 - int((p.z - lo.y) / CELL + 1)
		img.fill_rect(Rect2i(ix * px - 2, iz * px - 2, px + 4, px + 4), Color(1, .1, .1))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "/maps"))
	img.save_png(ProjectSettings.globalize_path(out_dir + "/maps/%s.png" % name))
	print("PLAYTHROUGH map %s: x %.1f..%.1f z %.1f..%.1f (+z up the picture, +x right, %d px a metre), y %.1f..%.1f" % [name, lo.x, hi.x, lo.y, hi.y, int(px / CELL), ylo, yhi])

# (The drawn twins, as tests/fake_audit.gd makes them.)
const SKIP_WORDS := ["glow", "glows", "fog", "mist", "cloud", "clouds", "sky", "star", "stars", "moon", "rain", "smoke",
	"spark", "sparks", "blood", "stain", "stains", "smear", "smears", "spatter", "splat", "pool", "drip", "drips",
	"decal", "decals", "shine", "halo", "dust", "particle", "particles", "trail", "marker", "bodycam", "muzzle",
	"twinkle", "spin", "flame", "flames", "moonbeam", "beam", "beams", "cone", "cones"]

## Drawn as a surface when shown (shown or not is asked per patch of floor: `_twins_show`).
func _drawn(gi: GeometryInstance3D) -> bool:
	var mesh: Mesh = _mesh_of(gi)
	if mesh == null: return false
	if (gi.layers & 0xFFFFF) == 0: return false
	var n: Node = gi
	while n != null and n != game:
		if n is CharacterBody3D or n is Skeleton3D or n is PhysicalBone3D or n == player: return false
		n = n.get_parent()
	var words := (str(gi.name) + " " + str(gi.get_parent().name) + " " + str(mesh.resource_name)).to_lower()
	var re := RegEx.create_from_string("[a-z]+")
	for mt: RegExMatch in re.search_all(words):
		if mt.get_string() in SKIP_WORDS: return false
	return true

## A surface of it drawn as a surface (not light, glow or a see-through layer)? Asked per surface: a merged mesh
## (scripts/mesh_merge.gd) holds a lamp's glowing panel and the ceiling round it in one.
func _surface_drawn(gi: GeometryInstance3D, s: int) -> bool:
	var mesh: Mesh = _mesh_of(gi)
	var mat: Material = gi.material_override
	if mat == null:
		mat = (gi as MeshInstance3D).get_active_material(s) if gi is MeshInstance3D else mesh.surface_get_material(s)
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		if bm.blend_mode != BaseMaterial3D.BLEND_MODE_MIX: return false
		if bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and bm.emission_enabled: return false
	return true

func _mesh_of(gi: GeometryInstance3D) -> Mesh:
	if gi is MeshInstance3D: return (gi as MeshInstance3D).mesh
	if gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null: return (gi as MultiMeshInstance3D).multimesh.mesh
	return null

## The faces of its drawn surfaces (its own space; every instance of a MultiMesh inside `box`).
func _faces_of(gi: GeometryInstance3D, box: AABB) -> PackedVector3Array:
	var mesh := _mesh_of(gi)
	var faces := PackedVector3Array()
	var all := true
	for s in mesh.get_surface_count():
		if not _surface_drawn(gi, s): all = false
	if all: faces = mesh.get_faces()
	else:
		for s in mesh.get_surface_count():
			if not _surface_drawn(gi, s): continue
			var arr := mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx = arr[Mesh.ARRAY_INDEX]
			if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
				for i in (idx as PackedInt32Array).size(): faces.append(verts[idx[i]])
			else: faces.append_array(verts)
	if faces.is_empty(): return faces
	if gi is MeshInstance3D: return faces
	var mm := (gi as MultiMeshInstance3D).multimesh
	var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	var mb := mesh.get_aabb()
	var gx := gi.global_transform
	var out := PackedVector3Array()
	for i in count:
		var xf := mm.get_instance_transform(i)
		if not ((gx * xf) * mb).intersects(box): continue
		out.append_array(xf * faces)
		if out.size() > 1500000: break
	return out

func _twins(box: AABB) -> void:
	for id in proxies:
		if is_instance_valid(proxies[id][0]): (proxies[id][0] as StaticBody3D).queue_free()
	proxies.clear()
	for node in game.find_children("*", "GeometryInstance3D", true, false):
		if not (node is MeshInstance3D or node is MultiMeshInstance3D): continue
		var gi := node as GeometryInstance3D
		if not (gi.global_transform * gi.get_aabb()).intersects(box): continue
		if not _drawn(gi): continue
		var faces := _faces_of(gi, box)
		if faces.size() < 3 or faces.size() > 1500000: continue
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var body := StaticBody3D.new()
		body.collision_layer = PROXY_ANY
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		root.add_child(body)
		body.global_transform = gi.global_transform
		proxies[gi.get_instance_id()] = [body, gi]

## Each twin on the drawn layer only while its mesh is shown.
func _twins_show() -> void:
	for id in proxies:
		var pr: Array = proxies[id]
		if not is_instance_valid(pr[0]): continue
		# (A mesh freed meanwhile was merged into a colour batch (scripts/mesh_merge.gd, a few a frame): its faces are
		# still drawn there.)
		var shown: bool = not is_instance_valid(pr[1]) or (pr[1] as GeometryInstance3D).is_visible_in_tree()
		(pr[0] as StaticBody3D).collision_layer = PROXY_ANY if shown else 0

# ---------------------------------------------------------------- the run

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--audit": audit = true
		elif a.begins_with("--from="): from_leg = a.trim_prefix("--from=")
		elif a.begins_with("--only="): only_leg = a.trim_prefix("--only=")
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
		elif a == "--shots": shots = true
		elif a == "--perf": perf = true
		elif a.begins_with("--to="): to_leg = a.trim_prefix("--to=")
		elif a.begins_with("--dbg="):
			var v := a.trim_prefix("--dbg=").split(",")
			dbg_at = Vector3(float(v[0]), float(v[1]), float(v[2]))
	t_run = Time.get_ticks_msec()
	stand.radius = .24
	stand.height = InteriorPlayer.STANDING_HEIGHT - .04 - FEET
	low.radius = .24
	low.height = InteriorPlayer.CROUCH_HEIGHT - .04 - FEET
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	session.host()
	if perf and "--bots" in OS.get_cmdline_user_args(): session.fill_bots()
	session.start_game()
	await frames(30)
	m = session.mission
	session.harmless = true
	player = game.player
	if perf:
		# (As the sweep: the arsenal's models read ahead as the EXE's boot does; the game's own quality; uncapped.)
		for path in InteriorArsenal.model_paths(): InteriorArsenal.scene(path.get_file().get_basename())
		# `--boot`: every file the EXE's boot reads ahead (assets/boot_manifest.json) read and kept first, as a PC
		# player has them (this script starts main.tscn without the boot scene; a phone reads them as it goes).
		if "--boot" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://assets/boot_manifest.json"):
			var man = JSON.parse_string(FileAccess.get_file_as_string("res://assets/boot_manifest.json"))
			var t_boot := Time.get_ticks_msec()
			for path: String in man.get("resources", []):
				if ResourceLoader.exists(path): InteriorLoadClock.kept.append(ResourceLoader.load(path))
			print("PLAYTHROUGH perf: boot files read (%d, %d ms)" % [InteriorLoadClock.kept.size(), Time.get_ticks_msec() - t_boot])
		game.set_meta("performance_audit", true)
		var quality := 2
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--quality="): quality = int(a.trim_prefix("--quality="))
		game._apply_quality(quality)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		sampler = (load("res://tests/walk_sampler.gd") as GDScript).new()
		root.add_child(sampler)
		sampler.where = func() -> Vector3: return here() if place != null and is_instance_valid(player) else Vector3.INF
		sampler.board = func() -> bool:
			var cs = session.get("_chapter_screen")
			return session.board_open or (cs != null and cs.visible)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
		sampler.path = ProjectSettings.globalize_path(out_dir) + "/perf_walk.jsonl"
		sampler.set_leg("start")
		sampler.start()
		if "--trace" in OS.get_cmdline_user_args():
			tracer = (load("res://tests/spike_trace.gd") as GDScript).new()
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--trace-ms="): tracer.long_ms = float(a.trim_prefix("--trace-ms="))
			root.add_child(tracer)
	mask = player.collision_mask
	q_phys = PhysicsRayQueryParameters3D.new()
	q_phys.collision_mask = mask
	q_phys.hit_back_faces = true
	q_any = PhysicsRayQueryParameters3D.new()
	q_any.collision_mask = PROXY_ANY
	q_any.hit_back_faces = true
	# --view=<jump>:x,y,z,yaw[:label] (place-local): one picture of what the player sees standing there (the game's camera).
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			var parts := a.trim_prefix("--view=").split(":")
			print("PLAYTHROUGH > ", m.debug_command(1, "jump " + parts[0]))
			await frames(60)
			for i in 3000:
				var cs = session.get("_chapter_screen")
				if session.board_open:
					for id: int in session.team: session.team[id].next_ready = true
					session._board_ready()
				if (cs == null or not cs.visible) and not session.board_open and not m.unloading(): break
				await frames(1)
			place = m.riproom if parts[0].begins_with("rip") else m.hospital
			origin = place.RO if parts[0].begins_with("rip") else place.HO
			var v := parts[1].split(",")
			session.debug_move_one(1, at(Vector3(float(v[0]), float(v[1]), float(v[2]))), float(v[3]))
			await frames(2)
			player._look_pitch = float(v[4]) if v.size() > 4 else 0.0
			for k in m.enemies.keys():
				if is_instance_valid(m.enemies[k]): m.damage(1, k, "head", m.enemies[k].global_position + Vector3.UP * 1.5, Vector3.FORWARD, 999.0, 60.0)
			await frames(90)
			shots = true
			await snap(parts[2] if parts.size() > 2 else "view")
			quit(0)
			return
	if from_leg != "" or only_leg != "":
		await _jump_to(from_leg if from_leg != "" else only_leg)
	else:
		await _to_hospital()
	await _hospital()
	await _riproom()
	_finish()

var _finished := false
func _finish() -> void:
	if _finished: return
	_finished = true
	_release_all()
	_write()
	if sampler != null:
		sampler.save()
		print("PLAYTHROUGH perf: %d frames -> %s/perf_walk.jsonl" % [sampler.rows.size(), out_dir])
	for n in notes: print("PLAYTHROUGH note: ", n)
	print("INTERIOR_PLAYTHROUGH %s (%d s) %s" % ["ok" if failed.is_empty() else "FAIL", (Time.get_ticks_msec() - t_run) / 1000, str(failed)])
	quit(0 if failed.is_empty() else 1)

func _board(load_flag: String) -> void:
	for i in 3000:
		if session._load_done: break
		await frames(1)
	await frames(20)
	session._board_ready()
	for i in 600:
		if session._chapter_screen == null or not session._chapter_screen.visible: break
		await frames(1)
	await frames(30)

## Across the bridge's gate: the board, the hospital loaded behind it, READY.
func _to_hospital() -> void:
	print("PLAYTHROUGH > ", m.debug_command(1, "jump outerbridge"))
	await frames(40)
	for i in 1500:
		if session._chapter_screen == null or not session._chapter_screen.visible: break
		await frames(1)
	m._win_outer_street()
	await frames(10)
	await _board("hospital")
	place = m.hospital
	origin = place.HO

## --from / --only: the debug jump that puts the run where that leg starts.
const LEG_JUMPS := {"doctors": "hospital", "inside": "hospital", "stairwell": "hosplobby", "berido": "hosp2f", "ladder": "kitchen",
	"bookcase": "records", "third": "records", "items": "hosp3f", "lab": "labdoor", "roof": "lucky", "louie": "hosproof",
	"rip1": "riproom", "rip2": "rip2", "rip3": "rip3", "rip4": "rip4", "rip5": "rip5"}
func _jump_to(name: String) -> void:
	var j: String = LEG_JUMPS.get(name, "hospital")
	print("PLAYTHROUGH > ", m.debug_command(1, "jump " + j))
	await frames(40)
	for i in 3000:
		var cs = session.get("_chapter_screen")
		if session.board_open:
			for id: int in session.team: session.team[id].next_ready = true
			session._board_ready()
		if (cs == null or not cs.visible) and not session.board_open and not m.unloading(): break
		await frames(1)
	await frames(60)
	if name.begins_with("rip"):
		place = m.riproom
		origin = place.RO
	else:
		place = m.hospital
		origin = place.HO

# ---------------------------------------------------------------- the hospital

func _hospital() -> void:
	if place == null or place != m.hospital: return
	var hp = m.hospital
	# Hospital-local boxes for each part (floors kept apart by height).
	var OUT := AABB(Vector3(-40, -2, -40), Vector3(80, 6, 47))
	var F1B := AABB(Vector3(-26, -1, -20), Vector3(52, 4.6, 58))
	var F2B := AABB(Vector3(-26, 3.0, -1), Vector3(52, 5.0, 39))
	var F3B := AABB(Vector3(-26, 7.6, -1), Vector3(52, 10.0, 39))
	if leg("doctors"):
		await survey("hosp_street", OUT, false)
		await step(hp.NPC_AT[0] + Vector3(1.4, 0, -.6), 1.6, OUT, "to the doctors by the ambulance")
		if await press("hosp_talk", "speak to the doctors"):
			if not await listen("hosp_talked", 600): fail("the doctors' talk")
			for i in 60:
				if m.candidate(1) == "hosp_listen": _interact("hosp_listen")
				await frames(8)
	if leg("inside"):
		await step(Vector3(0, 0, 5.0), 1.5, AABB(Vector3(-40, -2, -40), Vector3(80, 6, 60)), "in through the hospital's doors")
		if not await wait_flag("hosp_shut", 300): fail("the shutters did not come down (hosp_inside %s)" % str(m.flags.get("hosp_inside", false)))
		await frames(240)
	if leg("stairwell"):
		await survey("hosp_f1", F1B)
		# (Up the stairwell at the back: the second floor's flag; the floor behind put away.)
		await step(Vector3(-12.0, hp.F2, 23.3), 1.6, AABB(Vector3(-26, -1, -1), Vector3(52, 6.5, 39)), "round to the stairwell and up to the second floor", "",
			func(p: Vector3) -> bool: return lv(p).y > 3.8)
		if not await wait_flag("hosp_f1_shut", 300): fail("the fire door did not shut behind (hosp_upstairs %s)" % str(m.flags.get("hosp_upstairs", false)))
		await frames(60)
	if leg("berido"):
		await survey("hosp_f2", F2B)
		var d: Vector3 = hp._doc_local()
		await step(d + Vector3(-1.6, 0, 0), 2.6, F2B, "to Doctor Berido (through the hole into the supply room)", "hosp_berido")
		if await press("hosp_berido", "speak to Doctor Berido"):
			if not await listen("hosp_berido_talk", 3000): fail("Doctor Berido's talk")
	if leg("ladder"):
		await step(Vector3(hp.LADDER_FOOT.x, hp.F2, 19.8), .8, F2B, "through the cafeteria to the kitchen's ladder")
		var DUCTB := AABB(Vector3(-26, 3.0, -1), Vector3(52, 5.6, 39))
		await step(Vector3(-6.0, hp.F2, 28.6), 2.2, DUCTB, "up the ladder, through the vents, down into the records room", "",
			func(p: Vector3) -> bool: return bool(m.flags.get("hosp_records", false)) or (lv(p).y < 5.0 and lv(p).x > -11.0 and lv(p).x < -3.0 and lv(p).z > 25.0))
		if not await wait_flag("hosp_records", 120): fail("not in the records room by the vents (hosp_ladder %s)" % str(m.flags.get("hosp_ladder", false)))
		_release_all()
		await frames(30)
	if leg("bookcase"):
		await step(hp.BOOKCASE + Vector3(0, 0, -1.0), 1.0, F2B, "to the bookcase", "hosp_bookcase")
		if await press("hosp_bookcase", "pull the bookcase"): await frames(160)
	if leg("third"):
		await step(Vector3(-7.0, hp.F3, 29.0), 2.0, AABB(Vector3(-26, 3.0, -1), Vector3(52, 9.0, 39)), "up the hidden stair to the third floor", "",
			func(p: Vector3) -> bool: return lv(p).y > 8.2)
		if not await wait_flag("hosp_f2_shut", 300): fail("the hatch did not shut below (hosp_third %s)" % str(m.flags.get("hosp_third", false)))
		await frames(60)
	if leg("items"):
		await survey("hosp_f3", F3B)
		for it: Array in hp.ITEMS:
			var k := str(it[0])
			if bool(m.flags.get("hosp_got_" + k, false)): continue
			var spot: Vector3 = it[2]
			await step(Vector3(spot.x, hp.F3, spot.z), 1.5, F3B, "to the %s" % str(it[1]), "hosp_item_" + k, func(p: Vector3) -> bool: return lv(p).y < hp.F3 + .4)
			await press("hosp_item_" + k, "take the %s" % str(it[1]))
		var dl: Vector3 = hp._doc_local()
		await step(dl + Vector3(-1.2, 0, 0), 2.6, F3B, "to Doctor Berido with all five", "hosp_give")
		await press("hosp_give", "give Doctor Berido what was found")
		if not await wait_flag("lab_open", 900): fail("the laboratory's door did not open")
	if leg("lab"):
		for i in 1800:
			m.flush_later()
			_shoot_near(60.0)
			if bool(m.flags.get("hosp_lab_clear", false)): break
			await frames(1)
		if not bool(m.flags.get("hosp_lab_clear", false)): fail("the laboratory never cleared")
		await step(Vector3(9.0, hp.F3, 21.0), 1.8, F3B, "into the laboratory")
		if not await listen("hosp_story", 3000): fail("Doctor Berido's story")
		for i in 900:
			if hp.lucky != null: break
			await _keep_alive()
		await frames(400)
		if hp.lucky != null: hp.lucky.debug_kill()
		if not await wait_flag("hosp_lucky_dead", 300): fail("Doctor Lucky")
		await frames(60)
	if leg("roof"):
		await survey("hosp_lab", AABB(Vector3(2, 7.6, 10), Vector3(24, 9.0, 28)))
		await step(Vector3(14.0, hp.LAB_ROOF, 30.6), 1.6, AABB(Vector3(-26, 7.6, -1), Vector3(52, 10.5, 39)), "up to the catwalk, its ladder, the laboratory's roof", "",
			func(p: Vector3) -> bool: return lv(p).y > 15.5)
		if not await wait_flag("hosp_roof", 120): fail("not on the roof")
	if leg("louie"):
		var ROOFB := AABB(Vector3(-90, 11.0, -1), Vector3(116, 7.0, 39))
		for i in 120:
			if hp.louie != null and hp.louie.visible: break
			await frames(2)
		await survey("hosp_roof", ROOFB, false)
		await step(hp.LOUIE_AT + Vector3(1.6, 0, 0), 1.8, ROOFB, "down the steel stair to Doctor Louie", "hosp_louie")
		if await press("hosp_louie", "speak to Doctor Louie"):
			if not await listen("hosp_louie_talk", 3000): fail("Doctor Louie's talk")
		# Behind him across the roof and down his hallway (he runs; he waits when the squad is 14 m back).
		var t := 0
		while hp.louie_state == "lead" or hp.louie_state == "panel":
			var l: Vector3 = hp._louie_local()
			if here().distance_to(l) > 3.5:
				await go(l, 3.0, ROOFB, "after Doctor Louie", "", Callable(), 8.0)
			else:
				await frames(20)
			t += 1
			if t > 400:
				fail("following Doctor Louie: he never got to his door (%s, %s)" % [hp.louie_state, str(l.snapped(Vector3.ONE * .1))])
				break
		if not await wait_flag("hosp_ripdoor", 900): fail("his door did not open")
		await frames(120)
		await step(Vector3(-80.0, hp.ROOF, 28.0), 2.0, ROOFB, "down the hallway to his door")
		await survey("hosp_hall", AABB(Vector3(-88, 11.0, 24.5), Vector3(66, 6.0, 7.0)))
		if not await listen("rip_out", 4000): fail("the Rip Room's board did not come")
		place = null
		await _board("riproom")
		place = m.riproom
		origin = place.RO

# ---------------------------------------------------------------- the Rip Room

func _rip_door_open() -> bool: return bool(m.flags.get("rip_door", false))

func _riproom() -> void:
	if m.riproom == null:
		if not leg_name.begins_with("rip") and only_leg == "" : fail("never got to the Rip Room")
		return
	place = m.riproom
	origin = place.RO
	var rr = m.riproom
	var ALL := AABB(Vector3(-50, -5, -20), Vector3(100, 130, 430))
	if leg("rip1"):
		await survey("rip_f1", AABB(Vector3(-32, -2, -14), Vector3(64, 30, 76)))
		await step(Vector3(0, rr.GAL_Y, 59.4), 1.4, AABB(Vector3(-32, -2, -14), Vector3(64, 30, 76)), "the houses: up the stack to the gallery's door")
		await step(Vector3(0, rr.B2, rr.F2_Z0 + 3.0), 1.6, AABB(Vector3(-34, -2, -14), Vector3(68, 50, rr.F2_Z0 + 20)), "up the first stair into the yellow rooms")
		if not await wait_flag("rip_f2", 300): fail("the yellow rooms' flag")
		await frames(120)
	if leg("rip2"):
		var F2B := AABB(Vector3(-34, rr.B2 - 2, 88), Vector3(68, 30, 72))
		await survey("rip_f2", F2B)
		await step(Vector3(rr.KEY_AT.x + .5, rr.L[3], 121.95), 1.6, F2B, "to the key", "rip_key")
		if await press("rip_key", "take the key"): await frames(10)
		await step(Vector3(0, rr.L[4], 156.4), 1.4, F2B, "up to the hallway of doors")
		if not await wait_flag("rip_hall", 200): note("rip_hall flag not raised at the hallway")
		# Every door tried from the nearest, as a player would.
		var order: Array = range(rr.door_x.size())
		var hx := here().x
		order.sort_custom(func(a, b): return absf(float(rr.door_x[a]) - hx) < absf(float(rr.door_x[b]) - hx))
		var HB := AABB(Vector3(-42, rr.L[4] - 1.5, 150), Vector3(84, 6, 12))
		for kd in order:
			if _rip_door_open(): break
			var dx := float(rr.door_x[kd])
			await step(Vector3(dx, rr.L[4], rr.HALL_Z1 - .8), 1.0, HB, "to door %d" % kd, "rip_door_%d" % kd)
			await press("rip_door_%d" % kd, "try door %d" % kd)
			await frames(20)
		if not _rip_door_open(): fail("no door opened")
		await frames(120)
	if leg("rip3"):
		await step(Vector3(0, rr.B3, rr.F3_Z0 + 3.0), 1.6, AABB(Vector3(-42, rr.L[4] - 2, 150), Vector3(84, rr.B3 - rr.L[4] + 8, rr.F3_Z0 - 150 + 10)), "through the right door and up the second stair")
		if not await wait_flag("rip_f3", 300): fail("the ballroom's flag")
		await frames(120)
		var F3B := AABB(Vector3(-32, rr.B3 - 2, rr.F3_Z0 - 2), Vector3(64, 30, rr.F3_Z1 - rr.F3_Z0 + 4))
		await survey("rip_f3", F3B)
		await step(Vector3(0, rr.MEZ, rr.F3_Z1 - .6), 1.4, F3B, "the ballroom: up to the gallery's door")
	if leg("rip4"):
		await step(Vector3(0, rr.B4, rr.F4_Z0 + 3.0), 1.6, AABB(Vector3(-34, rr.B3 - 2, rr.F3_Z0), Vector3(68, rr.B4 - rr.B3 + 8, rr.F4_Z0 - rr.F3_Z0 + 10)), "up the third stair into the pastel rooms")
		if not await wait_flag("rip_f4", 300): fail("the pastel rooms' flag")
		await frames(120)
		var F4B := AABB(Vector3(-28, rr.B4 - 4, rr.F4_Z0 - 2), Vector3(50, 30, rr.F4_Z1 - rr.F4_Z0 + 4))
		await survey("rip_f4", F4B)
		await step(Vector3(10, rr.UP4, rr.F4_Z1 - .6), 1.4, F4B, "the pastel rooms: up the diving tower to the landing's door")
	if leg("rip5"):
		await step(Vector3(10, rr.B5, rr.F5_Z0 + 3.0), 1.6, AABB(Vector3(-28, rr.B4 - 4, rr.F4_Z0), Vector3(56, rr.B5 - rr.B4 + 10, rr.F5_Z0 - rr.F4_Z0 + 10)), "up the fourth stair into the atrium")
		if not await wait_flag("rip_f5", 300): fail("the atrium's flag")
		await frames(120)
		var F5B := AABB(Vector3(-14, rr.B5 - 2, rr.F5_Z0 - 2), Vector3(28, 30, 400 - rr.F5_Z0 + 4))
		await survey("rip_f5", F5B)
		await step(rr.END_DOOR + Vector3(0, 0, -1.2), 1.4, F5B, "the atrium: storey by storey to the door at the top")
		for i in 400:
			if m.stage == m.WON: break
			await _keep_alive()
		if m.stage != m.WON: fail("the door at the top did not end it (stage %d)" % m.stage)
