extends RefCounted
## 0.75 (host): where the infected come from, and the one rule they never break: nobody in the squad ever sees one
## come into being, and none comes into being close by.
##
## Owner (2026-11-28): "NEVER EVER spawn zombies in front and near the player like a jumpscare - have a system that
## actually calculates and actually knows the waypoints of ALL the maps and SPAWN POINTS like the zombies may burst
## out the doors or they are from the alleys ... I don't want to see them spawn when the players can see them."
##
## Every infected the game makes goes through `mission.spawn`, and `admit` here looks at where it would stand:
##   - SEEN: any player's eye (their pose, the way they look, standing / crouched / down) has a clear line to its
##     feet, middle or head, inside a cone wider than the widest lens (the bodycam's) and within VIEW_RANGE;
##   - NEAR: an awake one within NEAR_AWAKE m of anyone in the squad (bots too: it would be on them at once), one
##     not yet hunting within NEAR_IDLE m.
## Either way it is HELD: made, but not in the world (hidden, out of the physics, out of `mission.enemies`, so no
## peer gets it, nothing aims at it, nothing it does counts). Every few ticks a held one is looked at again: if its
## spot is clear now it comes out there; an awake one held more than RELOCATE_AFTER s is moved instead to the best
## hidden spawn point near where it was meant to be (`place_near`); one that was meant to wait (asleep, wandering,
## eating) waits for its own spot longer, then takes a hidden one close by. Past HOLD_AWAKE / HOLD_IDLE s, or once
## the chapter changes, a held one is let go of.
##
## The spawn points are the map's own (`mouths`, `candidates`): the waypoint graph (scripts/waypoints.gd) knows
## every place a body can stand on every map the squad has been near, and how they join. From whoever a wave comes
## for, the graph is walked outward (`_walk`, by the way a body would go, not through walls) and every node between
## RING_MIN and RING_MAX metres of walking is a candidate. Doorways and alley mouths registered by the maps (`mouth`)
## score highest, then the graph's dead ends and corridors (a node with one or two links: the end of an alley, a
## doorway, a stair's landing), then the rest; behind the squad's backs scores a little more. The best candidate
## nobody sees and nobody is near is where it comes from. Nothing is ever placed off the graph (inside a wall, on a
## roof nobody can reach, behind a chapter's seal: the graph is joined to the players, so a sealed area is not).
##
## The NOW standard: the walk is remembered for a second per start node; a placement looks at most CHECKS spots
## (three rays each per player); held ones are looked at a few a tick.

const NEAR_AWAKE := 12.0
const NEAR_IDLE := 6.0
const VIEW_RANGE := 90.0
## A little past side-on (93 degrees each way from where they look): the bodycam's lens is wide, and heads turn.
const VIEW_COS := -0.05
const PROBES := [0.3, 1.0, 1.62]
const STANDING_EYE := 1.58
const CROUCH_EYE := 0.88
const DOWNED_EYE := 0.36
## Walking metres from the player a wave's infected come from.
const RING_MIN := 15.0
const RING_MAX := 46.0
const RING_BEST := 24.0
const RELOCATE_AFTER := 0.35
const IDLE_PATIENCE := 9.0
const HOLD_AWAKE := 24.0
const HOLD_IDLE := 70.0
const FORGET := 160.0
const CHECKS := 14
## A placed waiter (`mission.spawn_lurker`) is made only unseen and with nobody within this many metres of it.
const LURK_NEAR := 3.0
const LURK_KEEP := 150.0
const LOOK_EVERY := 0.12
const LOOKS_PER_TICK := 4
const LOOK_BUDGET_US := 1500
const MOUTH_CELL := 2.5
## Before the graph has filled in round the players (a few seconds after a board or a jump): spots tried at random.
const SAMPLES := 10
const THIN := 12

var m
var guard := true
## key -> {"z", "since" (s), "stage", "meant" (Vector3), "home" (bool: home was its spot), "moved" (bool)}
var held := {}
var stats := {"admitted": 0, "held": 0, "released": 0, "moved": 0, "dropped": 0, "placed": 0, "unplaced": 0}
## Registered spawn points: Vector2i bucket -> Array of [Vector3, String kind].
var mouths := {}
## Placed waiters not made yet (their spot seen): [at, kind, sleeping, dress, since].
var lurkers: Array = []
var mouth_count := 0
var _clock := 0.0
var _look_wait := 0.0
var _look_order: Array = []
var _viewers: Array = []
var _viewers_frame := -1
## Doorways the maps' wall builders report as they build (every peer builds; the host's director takes them in).
static var _doorways: Array = []
var _collected := {}
var _collect_wait := 0.0
var _walks := {}
var _dist := PackedFloat32Array()
## (Measured) the longest graph walk and placement so far, microseconds.
var walk_us := 0
var place_us := 0
## `-- --spawn-audit`: every infected that comes into the world is looked at as it does (tests): one seen coming
## into being, or close by, prints INTERIOR_SPAWN_VIOLATION (made exactly where asked, and the bosses, aside).
var audit := false
var violations := 0
var audited := 0
var _known := {}

func _init(mission) -> void:
	m = mission
	guard = not "--no-spawn-guard" in OS.get_cmdline_user_args()
	audit = "--spawn-audit" in OS.get_cmdline_user_args()

# ---------------------------------------------------------------- who sees what

## [eye, forward] for every player of the squad who has eyes on the world (the people, not the squad AI).
func viewers() -> Array:
	var frame := Engine.get_physics_frames()
	if frame == _viewers_frame:
		return _viewers
	_viewers_frame = frame
	_viewers = []
	for id: int in m.session.team:
		if m.session.is_bot(id):
			continue
		var p: Dictionary = m.session.team[id]
		var pos: Vector3 = p.pos
		if not pos.is_finite():
			continue
		var eye := STANDING_EYE
		if int(p.hp) <= 0:
			eye = DOWNED_EYE
		elif str(p.get("clip", "")) == "crouch_walk":
			eye = CROUCH_EYE
		var yaw := float(p.yaw)
		var pitch := float(p.get("pitch", 0.0))
		var fwd := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		_viewers.append([pos + Vector3.UP * eye, fwd])
	return _viewers

## True when anyone in the squad could see a body standing at `at` (its feet on `at`).
func seen(at: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	for v: Array in viewers():
		var eye: Vector3 = v[0]
		var fwd: Vector3 = v[1]
		for h: float in PROBES:
			var q := at + Vector3.UP * h
			var d := q - eye
			var dist := d.length()
			if dist > VIEW_RANGE:
				break
			if dist < .01:
				return true
			if d.dot(fwd) / dist < VIEW_COS:
				continue
			var ray := PhysicsRayQueryParameters3D.create(eye, q, InteriorZombieNav.MASK)
			if space.intersect_ray(ray).is_empty():
				return true
	return false

## True when anyone in the squad (bots too) stands within `r` m of `at` (height counts double: a floor up is far).
func near(at: Vector3, r: float) -> bool:
	for id: int in m.session.team:
		var p: Dictionary = m.session.team[id]
		var pos: Vector3 = p.pos
		if not pos.is_finite():
			continue
		var d := Vector2(pos.x - at.x, pos.z - at.z).length() + absf(pos.y - at.y) * .5
		if d < r:
			return true
	return false

func clear(at: Vector3, awake: bool) -> bool:
	if not at.is_finite():
		return false
	if near(at, NEAR_AWAKE if awake else NEAR_IDLE):
		return false
	return not seen(at)

# ---------------------------------------------------------------- made, held, let out

## From `mission.spawn`, the figure just made: true when it may stand where it is now; otherwise it is held.
func admit(z, awake: bool) -> bool:
	if z == null:
		return true
	if not guard and not audit:
		return true
	z.set_meta("spawn_looked", true)
	var ok := clear(z.global_position, awake)
	if audit:
		audited += 1
		if not ok and not guard:
			_violation(z, awake, "near" if near(z.global_position, NEAR_AWAKE if awake else NEAR_IDLE) else "seen")
	if not guard or ok:
		stats.admitted += 1
		return true
	_hold(z)
	return false

func _violation(z, awake: bool, why: String) -> void:
	violations += 1
	print("INTERIOR_SPAWN_VIOLATION %s key %d kind %d at %s awake %s stage %d" % [why, z.key, int(z.get_meta("kind", -1)), str(z.global_position.snapped(Vector3.ONE * .1)), str(awake), int(m.stage)])

func _hold(z) -> void:
	var key: int = z.key
	m.enemies.erase(key)
	held[key] = {"z": z, "since": _clock, "stage": int(m.stage), "meant": z.global_position, "moved": false}
	z.visible = false
	z.process_mode = Node.PROCESS_MODE_DISABLED
	stats.held += 1

func _release(key: int, at: Vector3) -> void:
	var h: Dictionary = held[key]
	held.erase(key)
	var z = h.z
	if not is_instance_valid(z):
		return
	var was: Vector3 = z.global_position
	if at.distance_to(was) > .05:
		z.global_position = at
		# (Its home was where it was made: it is where it came out now.)
		if z.home.distance_to(was) < .6:
			z.home = at
		if z.wander_goal.is_finite():
			z.wander_goal = Vector3.INF
		stats.moved += 1
	z.goal = z.global_position
	z.path = PackedVector3Array()
	z.process_mode = Node.PROCESS_MODE_INHERIT
	z.visible = true
	z.reset_physics_interpolation()
	m.enemies[key] = z
	stats.released += 1

func _drop(key: int) -> void:
	var z = held[key].z
	held.erase(key)
	if is_instance_valid(z):
		z.queue_free()
	stats.dropped += 1

## Every tick on the host: the held ones looked at again, a few at a time.
func tick(delta: float) -> void:
	_clock += delta
	if not lurkers.is_empty():
		_lurk_tick()
	_collect_wait -= delta
	if _collect_wait <= 0.0:
		_collect_wait = 2.0
		_collect()
	if audit:
		_audit()
	if held.is_empty():
		return
	_look_wait -= delta
	if _look_wait > 0.0:
		return
	_look_wait = LOOK_EVERY
	if _look_order.is_empty():
		_look_order = held.keys()
	var n := 0
	# (0.77: and no more than LOOK_BUDGET_US of a tick: a look that places one (the waypoints walked, every spot's
	# sight lines) is ~1-2 ms, and four in one tick were 4-7 ms in the hospital's laboratory.)
	var t0 := Time.get_ticks_usec()
	while n < LOOKS_PER_TICK and not _look_order.is_empty() and (n == 0 or Time.get_ticks_usec() - t0 < LOOK_BUDGET_US):
		var key: int = _look_order.pop_back()
		if not held.has(key):
			continue
		n += 1
		_look(key)

func _look(key: int) -> void:
	var h: Dictionary = held[key]
	var z = h.z
	if not is_instance_valid(z) or z.dead:
		held.erase(key)
		return
	var age: float = _clock - float(h.since)
	var awake: bool = not z.asleep
	# (Let go of: held too long, the run over, or nobody of the squad anywhere near any more.)
	if age > (HOLD_AWAKE if awake else HOLD_IDLE) or m.stage >= m.OVER or not near(z.global_position, FORGET):
		_drop(key)
		return
	var at: Vector3 = z.global_position
	if clear(at, awake):
		_release(key, at)
		return
	if awake and age > RELOCATE_AFTER:
		var spot := place_near(h.meant, true)
		if spot.is_finite():
			_release(key, spot)
	elif not awake and age > IDLE_PATIENCE:
		var spot := place_near(h.meant, false, 14.0)
		if spot.is_finite():
			_release(key, spot)

## (Audit) anything that came into the world without being looked at here (not through `mission.spawn`): judged as
## it turns up. Made exactly where asked (tests, the debug look) and the bosses (their own scenes) aside.
func _audit() -> void:
	for k in m.enemies:
		if _known.has(k):
			continue
		_known[k] = true
		var z = m.enemies[k]
		if not is_instance_valid(z) or z.has_meta("spawn_looked") or z.has_meta("exact") or z.has_meta("boss"):
			continue
		var kind := int(z.get_meta("kind", -1))
		if kind == m.HEAVY_KIND or kind == m.LUCKY_KIND:
			continue
		audited += 1
		var awake: bool = not z.asleep
		if near(z.global_position, NEAR_AWAKE if awake else NEAR_IDLE):
			_violation(z, awake, "near (not through spawn)")
		elif seen(z.global_position):
			_violation(z, awake, "seen (not through spawn)")

## A placed waiter's spot: nobody sees it, nobody stands on it.
func lurk_clear(at: Vector3, clear_r := -1.0) -> bool:
	if not guard:
		return true
	var r := LURK_NEAR if clear_r < 0.0 else clear_r
	return (r <= 0.0 or not near(at, r)) and not seen(at)

func lurk(at: Vector3, kind: int, sleeping: bool, dress: Callable, clear_r := -1.0, student := false) -> void:
	lurkers.append([at, kind, sleeping, dress, _clock, clear_r, student])
	stats.lurked = int(stats.get("lurked", 0)) + 1

var _lurk_i := 0
func _lurk_tick() -> void:
	# (Two looked at a tick, in turn.)
	for n in mini(2, lurkers.size()):
		_lurk_i = (_lurk_i + 1) % lurkers.size()
		var l: Array = lurkers[_lurk_i]
		var at: Vector3 = l[0]
		if _clock - float(l[4]) > LURK_KEEP or m.stage >= m.OVER or not near(at, FORGET):
			lurkers.remove_at(_lurk_i)
			stats.dropped += 1
			return
		if lurk_clear(at, float(l[5])):
			lurkers.remove_at(_lurk_i)
			m.make_lurker(at, int(l[1]), bool(l[2]), l[3], bool(l[6]))
			stats.lurk_made = int(stats.get("lurk_made", 0)) + 1
			return

## 0.75.1: the figures held right now (they hear a shot as the rest do: mission `fired`).
func held_figures() -> Array:
	var out: Array = []
	for h: Dictionary in held.values():
		if is_instance_valid(h.z) and not h.z.dead:
			out.append(h.z)
	return out

## The number held right now (they still count toward a wave: they are on their way).
func held_count() -> int:
	return held.size() + lurkers.size()

## Every one held is let go of (a debug jump, a chapter's change, a rewind).
func drop_all() -> void:
	for key: int in held.keys():
		_drop(key)
	_look_order.clear()
	lurkers.clear()

# ---------------------------------------------------------------- the spawn points

## A map's own spawn point: a doorway (the far side of it, where a body stands), an alley's mouth, a stairwell,
## a vent's foot. Kept by bucket; only ever used where the waypoint graph has a node joined to the squad.
func mouth(at: Vector3, kind := "door") -> void:
	if not at.is_finite():
		return
	var b := Vector2i(floori(at.x / MOUTH_CELL), floori(at.z / MOUTH_CELL))
	if not mouths.has(b):
		mouths[b] = []
	for e: Array in mouths[b]:
		if (e[0] as Vector3).distance_to(at) < .8:
			return
	mouths[b].append([at, kind])
	mouth_count += 1

## A wall builder's doorway (world centre of the opening on the floor, the wall's normal): both sides of it.
static func doorway(at: Vector3, normal: Vector3) -> void:
	if _doorways.size() < 6000:
		_doorways.append([at, normal])

## The maps' doors taken in as they come to be: the doorways reported by the wall builders, Store Road's houses, the
## college's classroom doors, the Rip Room's doors that burst open.
func _collect() -> void:
	while not _doorways.is_empty():
		var e: Array = _doorways.pop_back()
		var n: Vector3 = e[1]
		mouth(e[0] + n * .9, "door")
		mouth(e[0] - n * .9, "door")
	var st = m.street
	if st != null and not _collected.has("street"):
		_collected.street = true
		for door in st.doors:
			if is_instance_valid(door):
				mouth(door.global_position, "door")
	var sc = m.school
	if sc != null and not _collected.has("school"):
		_collected.school = true
		for lane: Array in sc._door_lanes:
			mouth(sc.world(Vector3(float(lane[1]), int(lane[0]) * sc.H, float(lane[2]) + float(lane[3]) * .8)), "door")
	var rr = m.riproom
	if rr != null and not _collected.has("rip"):
		_collected.rip = true
		for b: Array in rr.burst_doors:
			mouth(rr.world(rr.pv(b[1])), "door")

## True when a registered spawn point lies within 2 m of `at` on its floor.
func is_mouth(at: Vector3) -> bool:
	var b := Vector2i(floori(at.x / MOUTH_CELL), floori(at.z / MOUTH_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Variant = mouths.get(b + Vector2i(dx, dz))
			if list == null:
				continue
			for e: Array in list:
				var p: Vector3 = e[0]
				if absf(p.y - at.y) < 1.4 and Vector2(p.x - at.x, p.z - at.z).length() < 2.0:
					return true
	return false

## Mouths registered inside a box are forgotten (a district let go of).
func forget_mouths(lo: Vector3, hi: Vector3) -> void:
	for b: Vector2i in mouths.keys():
		var keep: Array = []
		for e: Array in mouths[b]:
			var p: Vector3 = e[0]
			if p.x >= lo.x and p.x <= hi.x and p.y >= lo.y and p.y <= hi.y and p.z >= lo.z and p.z <= hi.z:
				mouth_count -= 1
			else:
				keep.append(e)
		if keep.is_empty():
			mouths.erase(b)
		else:
			mouths[b] = keep

## Every node of the waypoint graph within `reach` walking metres of `from` (along its links): [node id, metres].
## Remembered for a second per start node (a wave asks for several in a row).
func _walk(from: Vector3, reach: float) -> Array:
	var g = m.nav.waypoints
	if g == null:
		return []
	var start: int = g.nearest(from, 3)
	if start < 0:
		return []
	var key := Vector2i(start, int(reach))
	var now := Time.get_ticks_msec()
	if _walks.has(key) and now - int(_walks[key][0]) < 1000:
		return _walks[key][1]
	if _walks.size() > 48:
		_walks.clear()
	var t0 := Time.get_ticks_usec()
	var nodes: Array = g.nodes
	if _dist.size() < nodes.size():
		_dist.resize(nodes.size() + 1024)
		_dist.fill(INF)
	_dist[start] = 0.0
	var frontier := PackedInt32Array([start])
	var head := 0
	while head < frontier.size():
		var here: int = frontier[head]
		head += 1
		var d: float = _dist[here]
		var node: Array = nodes[here]
		var hp: Vector3 = node[0]
		for n: int in (node[2] as PackedInt32Array):
			var nd: float = d + hp.distance_to(nodes[n][0])
			if nd > reach or nd >= _dist[n] - .3:
				continue
			if _dist[n] == INF:
				frontier.append(n)
			_dist[n] = nd
	# (A node reached again by a shorter way keeps the shorter metres; the scratch distances put back for next time.)
	var out: Array = []
	out.resize(frontier.size())
	for i in frontier.size():
		var id: int = frontier[i]
		out[i] = [id, _dist[id]]
		_dist[id] = INF
	_walks[key] = [now, out]
	walk_us = maxi(walk_us, Time.get_ticks_usec() - t0)
	return out

## How good a node is as a place to come from: a registered doorway or alley mouth, then the graph's dead ends and
## corridors (one or two links), then anywhere.
func _source_score(id: int) -> float:
	var g = m.nav.waypoints
	var p: Vector3 = g.nodes[id][0]
	if is_mouth(p):
		return 3.0
	var links := (g.nodes[id][2] as PackedInt32Array).size()
	if links <= 1:
		return 2.0
	if links <= 2:
		return 1.4
	if links <= 4:
		return .6
	return 0.0

## Where a wave's infected comes from, for the player `p` (a team entry): the best hidden spawn point between RING_MIN
## and RING_MAX walking metres from them. INF when there is none right now (the caller tries again soon).
func place_for(p: Dictionary, keep := Callable()) -> Vector3:
	var t0 := Time.get_ticks_usec()
	var spot := _place_for(p, keep)
	place_us = maxi(place_us, Time.get_ticks_usec() - t0)
	return spot

## `keep`: only spots it says yes to (a side of a shut gate).
func _place_for(p: Dictionary, keep := Callable()) -> Vector3:
	var at: Vector3 = p.pos
	var yaw := float(p.yaw)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var nodes := _walk(at, RING_MAX)
	if nodes.size() < THIN:
		return _sample(at, RING_MIN, 32.0, true, fwd, keep)
	var g = m.nav.waypoints
	var ranked: Array = []
	for e: Array in nodes:
		var d: float = e[1]
		if d < RING_MIN:
			continue
		var pos: Vector3 = g.nodes[e[0]][0]
		if keep.is_valid() and not bool(keep.call(pos)):
			continue
		var way := Vector3(pos.x - at.x, 0, pos.z - at.z)
		var behind := 0.0
		if way.length() > .1:
			behind = -way.normalized().dot(fwd)
		var score: float = _source_score(e[0]) + behind * .8 - absf(d - RING_BEST) / 12.0 + m.rng.randf() * .9
		ranked.append([score, pos])
	return _best(ranked, true)

## A hidden spawn point near `meant` (where something was meant to come out): within `reach` walking metres of it,
## nearer better, mouths best. INF when there is none right now.
func place_near(meant: Vector3, awake: bool, reach := 30.0) -> Vector3:
	var nodes := _walk(meant, reach)
	var g = m.nav.waypoints
	var ranked: Array = []
	for e: Array in nodes:
		var pos: Vector3 = g.nodes[e[0]][0]
		var score: float = _source_score(e[0]) - float(e[1]) / 8.0 + m.rng.randf() * .5
		ranked.append([score, pos])
	var spot := _best(ranked, awake) if nodes.size() >= THIN else _sample(meant, 3.0, reach * .7, awake)
	if not spot.is_finite() and awake:
		# Nothing hidden near where it was meant to be: anywhere hidden on the way to the nearest of the squad.
		var close: int = m.nearest(meant)
		if close != 0 and m.session.team.has(close):
			spot = place_for(m.session.team[close])
	return spot

## Spots tried at random round `centre` (behind `fwd` first), on ground a body stands on (the nav's own look), with
## the same rules: nobody sees, nobody near. For before the graph is there.
func _sample(centre: Vector3, rmin: float, rmax: float, awake: bool, fwd := Vector3.ZERO, keep := Callable()) -> Vector3:
	for i in SAMPLES:
		var a: float = m.rng.randf_range(-PI, PI)
		var dir := Vector3(sin(a), 0, cos(a))
		if fwd != Vector3.ZERO and i < SAMPLES / 2 and dir.dot(fwd) > .2:
			dir = -dir
		var r: float = m.rng.randf_range(rmin, rmax)
		var at: Vector3 = m.ground(centre + dir * r + Vector3.UP * .6)
		if not at.is_finite() or (keep.is_valid() and not bool(keep.call(at))):
			continue
		if near(at, NEAR_AWAKE if awake else NEAR_IDLE):
			continue
		if is_nan(m.nav.floor_at(InteriorZombieNav.cell_of(at), at.y)):
			continue
		if not seen(at):
			stats.placed += 1
			return at
	stats.unplaced += 1
	return Vector3.INF

func _best(ranked: Array, awake: bool) -> Vector3:
	if ranked.is_empty():
		stats.unplaced += 1
		return Vector3.INF
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var tried := 0
	for r: Array in ranked:
		var pos: Vector3 = r[1]
		# (A quick look first: nobody close; then the rays.)
		if near(pos, NEAR_AWAKE if awake else NEAR_IDLE):
			continue
		tried += 1
		if not seen(pos):
			var floor_at: Vector3 = m.ground(pos + Vector3.UP * .4)
			if floor_at.is_finite():
				stats.placed += 1
				return floor_at
		if tried >= CHECKS:
			break
	stats.unplaced += 1
	return Vector3.INF

func report() -> String:
	return "spawns: %d admitted, %d held (%d out where they were, %d moved, %d dropped), %d placed, %d unplaced, %d mouths, %d held now; longest walk %d us, placement %d us" % [
		stats.admitted, stats.held, stats.released - stats.moved, stats.moved, stats.dropped, stats.placed, stats.unplaced, mouth_count, held.size(), walk_us, place_us]
