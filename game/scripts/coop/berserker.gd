extends RefCounted
## 0.74: the Berserker, the Rip Room's special infected (floors 3 to 5, now and then). Owner's brief (2026-11-27):
## "on four running and can jump high and stick to walls ... they still have normal zombie health but they are tricky
## to kill since they jump and jump".
##
## One of the infected (`mission.spawn`, kind BERSERKER, the usual health and the usual death): it runs on all fours
## (its own clips, `clip_map`), and on top of that (host, `tick`):
##   - POUNCE: down on its haunches a moment (the tell: it stops dead and its back end comes up), then it is in the
##     air at whoever it is after, from five to fourteen metres off, and lands on them (a blow, thrown back);
##   - HIGH: someone on a storey or a terrace above it, it jumps straight up onto it (no stairs for it);
##   - WALL: it leaps onto the nearest wall and clings there out of reach, crawls along it toward its prey, and drops
##     onto them from it;
##   - DODGE: shot, or seen lined up in someone's sights, it springs away sideways or onto a wall; it is never where
##     the next round goes.
## Every peer (`render`): on a wall its body is laid flat against it head down (its yaw from the host faces the wall;
## the clip it is in says it is on a wall).
## The shared clips (berserker_anims.glb, tools/blender/human/berserker_clips.py) join the infected's library when
## the Rip Room is built (`add_clips`).
const CLIPS_ASSET := "res://assets/characters/zombies/berserker_anims.glb"
const LOOPED := ["bz_idle", "bz_run", "bz_wind", "bz_leap", "bz_cling", "bz_crawl"]
const WALL_CLIPS := ["bz_cling", "bz_crawl"]
## What it plays in place of the usual clips (figure.gd `pose`, `flinch`).
const CLIP_MAP := {"run_hurt": "bz_run", "walk_hurt": "bz_run", "run": "bz_run", "walk": "bz_run", "hero_run": "bz_run",
	"dual_1": "bz_swipe", "idle": "bz_idle", "idle_look": "bz_idle", "idle_hurt": "bz_idle", "alert": "bz_idle",
	"hit_front": "bz_hit", "hit_back": "bz_hit", "hit_left": "bz_hit", "hit_right": "bz_hit", "hit_light": "bz_hit",
	"hit_heavy": "bz_hit", "stagger_small": "bz_hit", "stagger_heavy": "bz_hit", "wall_impact": "bz_hit", "launch": "bz_leap"}
const SPEED := 5.4
const WIND := .38
const POUNCE_HURT := 10
const POUNCE_REACH := 1.9
## Down a wall at the crawl clip's own pace (berserker_clips.py CRAWL_SPEED), so its hands do not slide.
const CRAWL := .55
static var _added := false

var m
## Host: each one's state, by its key: {s, t, from, to, dur, arc, after, n, wall_for, cool, dodge, hp, aimed, mask}.
var st := {}
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
## (Counts for the checks: tests/berserker_check.gd.)
var count := {"pounce": 0, "high": 0, "wall": 0, "dodge": 0, "drop": 0, "landed_hits": 0}

func _init(mission) -> void:
	m = mission
	_rng.seed = 7517

## Its clips into the infected's shared library (once; every peer).
static func add_clips() -> void:
	InteriorZombie._load_shared()
	if _added: return
	_added = true
	if not ResourceLoader.exists(CLIPS_ASSET): return
	var scene := load(CLIPS_ASSET) as PackedScene
	if scene == null: return
	var root := scene.instantiate()
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null:
		for lib_name: StringName in player.get_animation_library_list():
			var lib := player.get_animation_library(lib_name)
			for clip: StringName in lib.get_animation_list():
				var nm := str(clip).get_slice("/", str(clip).get_slice_count("/") - 1)
				if InteriorZombie._library.has_animation(nm): continue
				var a: Animation = lib.get_animation(clip).duplicate()
				a.loop_mode = Animation.LOOP_LINEAR if nm in LOOPED else Animation.LOOP_NONE
				InteriorZombie._library.add_animation(nm, a)
	root.free()

## A figure made one (every peer, `mission.make_enemy`).
static func dress(z) -> void:
	z.clip_map = CLIP_MAP
	z.set_meta("bz", true)

# ---------------------------------------------------------------- host

func _state(z) -> Dictionary:
	if not st.has(z.key):
		st[z.key] = {"s": "run", "t": 0.0, "cool": _rng.randf_range(1.0, 2.2), "dodge": 0.0, "hp": float(z.hp), "aimed": 0.0,
			"from": Vector3.ZERO, "to": Vector3.ZERO, "dur": 1.0, "arc": 1.0, "after": "land", "n": Vector3.ZERO, "wall_for": 2.0,
			"mask": -1, "layer": -1}
	return st[z.key]

func forget(key: int) -> void: st.erase(key)

## (host) One put on a wall to be found there (where the Rip Room puts one): it waits until someone comes near.
func cling(z, spot: Vector3, n: Vector3, hold := 3.0) -> void:
	var s := _state(z)
	s.s = "wall"
	s.t = 0.0
	s.n = n
	s.wall_for = hold
	if int(s.layer) < 0:
		s.layer = int(z.collision_layer)
		s.mask = int(z.collision_mask)
	z.collision_layer = 0
	z.collision_mask = 0
	z.velocity = Vector3.ZERO
	z.position = spot
	z.rotation.y = atan2(-n.x, -n.z)
	var below := PhysicsRayQueryParameters3D.create(spot + n * 1.0, spot + n * 1.0 + Vector3.DOWN * 12.0, 2)
	var hit: Dictionary = z.get_world_3d().direct_space_state.intersect_ray(below)
	s.floor_y = float((hit.position as Vector3).y) if not hit.is_empty() else spot.y - 3.0
	z.pose("bz_cling")

## One tick of one of them after the squad member `id` (at `target`; `aim` the way its feet take there). True when a
## blow of its own lands on its target this tick (mission's tick applies it as any infected's).
func tick(z, delta: float, aim: Vector3, target: Vector3, id: int, can_search: bool, underfoot: Array) -> bool:
	var s := _state(z)
	_space = z.get_world_3d().direct_space_state
	s.t += delta
	s.cool -= delta
	s.dodge -= delta
	var hit: bool = float(z.hp) < float(s.hp) - .5
	s.hp = float(z.hp)
	match str(s.s):
		"wind":
			_hold(z, delta)
			z.pose("bz_wind")
			_face(z, s.to if str(s.after) != "pounce" else target, delta, 14.0)
			if s.t >= float(s.get("wind", WIND)): _launch(z, s)
			return false
		"leap":
			_fly(z, s)
			return false
		"wall":
			return _wall(z, s, delta, target, id, hit)
		"land":
			_hold(z, delta)
			z.pose("bz_land")
			if s.t >= .32:
				_restore(z, s)
				s.s = "run"
				s.t = 0.0
			return false
	# On its feet (on its hands): shot, or lined up in someone's sights, it is gone from there.
	if hit and s.dodge <= 0.0 and _rng.randf() < .8 and _dodge(z, s, target): return false
	if _aimed_at(z, delta, s) and s.dodge <= 0.0 and _dodge(z, s, target): return false
	if s.cool <= 0.0 and z.stun <= 0.0 and z.vault_time < 0.0:
		s.cool = .45
		if _special(z, s, target): return false
	return z.chase(delta, aim, m.nav, can_search, underfoot)

## Stood (crouched) still where it is, falling if there is nothing under it.
func _hold(z, delta: float) -> void:
	z.velocity.x = 0.0
	z.velocity.z = 0.0
	if int(z.collision_mask) != 0:
		z.velocity.y = minf(0.0, z.velocity.y) - 16.0 * delta
		z.move_and_slide()

func _face(z, at: Vector3, delta: float, rate: float) -> void:
	var to: Vector3 = at - z.position
	to.y = 0.0
	if to.length() < .15: return
	z.rotation.y = lerp_angle(z.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-rate * delta))

## What it does next, now and then, instead of running at its prey.
func _special(z, s: Dictionary, target: Vector3) -> bool:
	var from: Vector3 = z.position
	var flat := Vector2(target.x - from.x, target.z - from.z).length()
	var up := target.y - from.y
	# Someone above it: straight up onto where they are.
	if up > 1.6 and up < 8.0 and flat < 13.0:
		var land := _ground(target)
		if land.is_finite() and _arc_clear(from, land, _arc_for(from, land)):
			count.high += 1
			_begin(z, s, land, "land", .3)
			return true
	if flat < 4.5 or flat > 15.0 or absf(up) > 3.0: return false
	var roll := _rng.randf()
	if roll < .5:
		var land := _ground(target - (target - from).normalized() * .6)
		if land.is_finite() and _arc_clear(from, land, _arc_for(from, land)):
			count.pounce += 1
			_begin(z, s, land, "pounce", WIND)
			return true
	elif roll < .85:
		var spot := _wall_spot(from, target)
		if not spot.is_empty():
			count.wall += 1
			s.n = spot[1]
			_begin(z, s, spot[0], "wall", .3)
			return true
	s.cool = _rng.randf_range(.8, 1.6)
	return false

## Away from where the rounds come: to the side and a little back, or onto a wall.
func _dodge(z, s: Dictionary, target: Vector3) -> bool:
	s.dodge = _rng.randf_range(1.1, 2.0)
	var from: Vector3 = z.position
	if _rng.randf() < .35:
		var spot := _wall_spot(from, target)
		if not spot.is_empty():
			count.dodge += 1
			s.n = spot[1]
			z.stun = 0.0
			_begin(z, s, spot[0], "wall", .1)
			return true
	var to := (target - from)
	to.y = 0.0
	to = to.normalized() if to.length() > .1 else Vector3.FORWARD
	var side := to.cross(Vector3.UP)
	var order := [1.0, -1.0] if _rng.randf() < .5 else [-1.0, 1.0]
	for e: float in order:
		for dist: float in [_rng.randf_range(4.0, 6.0), 3.0]:
			var want := from + (side * e * .85 - to * _rng.randf_range(.1, .5)).normalized() * dist
			var land := _ground(want)
			if not land.is_finite() or absf(land.y - from.y) > 2.5: continue
			if not _arc_clear(from, land, _arc_for(from, land)): continue
			count.dodge += 1
			z.stun = 0.0
			_begin(z, s, land, "land", .1)
			return true
	return false

## Someone has had it in their sights (within 6 degrees of its middle, 35 m) for a moment.
func _aimed_at(z, delta: float, s: Dictionary) -> bool:
	var mid: Vector3 = z.position + Vector3.UP * .6
	var seen := false
	for pid: int in m.session.team:
		var p: Dictionary = m.session.team[pid]
		if int(p.hp) <= 0: continue
		var eye: Vector3 = p.pos + Vector3.UP * 1.6
		var to := mid - eye
		var d := to.length()
		if d > 35.0 or d < 1.5: continue
		var yaw := float(p.yaw)
		var pitch := float(p.get("pitch", 0.0))
		var look := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		if look.dot(to / d) > cos(deg_to_rad(6.0)):
			seen = true
			break
	s.aimed = float(s.aimed) + delta if seen else 0.0
	return float(s.aimed) > .3 and _rng.randf() < delta * 2.2

## The leap begins after its wind-up (`wind` seconds crouched).
func _begin(z, s: Dictionary, to: Vector3, after: String, wind: float) -> void:
	s.s = "wind"
	s.t = 0.0
	s.to = to
	s.after = after
	s.wind = wind
	s.arc = _arc_for(z.position, to)

func _launch(z, s: Dictionary) -> void:
	s.from = z.position
	var d: float = (s.from as Vector3).distance_to(s.to)
	s.dur = clampf(d / 11.0, .32, 1.05)
	s.arc = _arc_for(s.from, s.to)
	s.s = "leap"
	s.t = 0.0
	# (Through the air nothing stops it: its own capsule off until it lands; rounds still find its bones.)
	if int(s.layer) < 0:
		s.layer = int(z.collision_layer)
		s.mask = int(z.collision_mask)
	z.collision_layer = 0
	z.collision_mask = 0
	z.velocity = Vector3.ZERO
	z.stun = 0.0
	# (A scream as it goes for someone; a snarl when it is only getting away.)
	if str(s.after) == "pounce" or (str(s.after) == "land" and float(s.arc) > 2.5): z.sound(InteriorZombie._stream("scream_%d" % (1 + _rng.randi() % 3)), -1.0)
	else: z.sound(InteriorZombie._stream("growl_%d" % (1 + _rng.randi() % 3)), -4.0)

func _restore(z, s: Dictionary) -> void:
	if int(s.layer) >= 0:
		z.collision_layer = int(s.layer)
		z.collision_mask = int(s.mask)
		s.layer = -1

static func _arc_for(from: Vector3, to: Vector3) -> float:
	return 1.0 + .38 * maxf(to.y - from.y, 0.0) + from.distance_to(to) * .07

static func _arc_at(from: Vector3, to: Vector3, arc: float, k: float) -> Vector3:
	return from.lerp(to, k) + Vector3.UP * (arc * 4.0 * k * (1.0 - k))

func _fly(z, s: Dictionary) -> void:
	var k := clampf(float(s.t) / float(s.dur), 0.0, 1.0)
	z.pose("bz_leap")
	var dir: Vector3 = (s.to as Vector3) - (s.from as Vector3)
	dir.y = 0.0
	if dir.length() > .2: z.rotation.y = atan2(-dir.x, -dir.z)
	z.position = _arc_at(s.from, s.to, s.arc, k)
	if k < 1.0: return
	s.t = 0.0
	match str(s.after):
		"wall":
			s.s = "wall"
			s.wall_for = _rng.randf_range(1.3, 2.8)
			var n: Vector3 = s.n
			z.rotation.y = atan2(-n.x, -n.z)
			s.floor_y = float((s.from as Vector3).y)
			z.pose("bz_cling")
		"pounce":
			s.s = "land"
			_impact(z)
		_:
			s.s = "land"

## Landing on them: everyone at the spot is cut and thrown back.
func _impact(z) -> void:
	for pid: int in m.session.team:
		var p: Dictionary = m.session.team[pid]
		if int(p.hp) <= 0: continue
		var to: Vector3 = p.pos - z.position
		if to.length() > POUNCE_REACH or absf(to.y) > 1.6: continue
		if m.harmless or m.session.harmless:
			m.blocked_hits += 1
			continue
		var hurt_by := mini(m.armored(p, POUNCE_HURT), int(p.hp))
		p.hp -= hurt_by
		p.hurt += hurt_by
		m.session.hurt(pid, hurt_by, z.position)
		count.landed_hits += 1
		if not m.session.is_bot(pid): m.session.knocked.rpc(pid, Vector3(to.x, 0, to.z).normalized() * 3.0 + Vector3.UP * 1.2)
	z.sound(InteriorZombie._stream("thud_%d" % (1 + _rng.randi() % 3)), 2.0)

## On a wall: still, then crawling along it toward its prey below, then down onto them (shot: off it at once).
func _wall(z, s: Dictionary, delta: float, target: Vector3, _id: int, hit: bool) -> bool:
	var n: Vector3 = s.n
	z.velocity = Vector3.ZERO
	# (Head down on it, watching them: once someone is near it creeps down the wall toward them, at its crawl's own
	# pace, to two metres or so over the floor.)
	var near_now: bool = target.distance_to(z.position) < 16.0
	var crawl: bool = near_now and float(s.t) > .5 and float(z.position.y) - float(s.get("floor_y", z.position.y - 3.0)) > 2.5
	z.pose("bz_crawl" if crawl else "bz_cling")
	if crawl:
		var next: Vector3 = z.position + Vector3.DOWN * CRAWL * delta
		# (Only while there is wall under it there and nothing in its way.)
		var back := PhysicsRayQueryParameters3D.create(next + n * .3, next - n * .4, 2)
		var ahead := PhysicsRayQueryParameters3D.create(z.position + n * .25, next + n * .25 + Vector3.DOWN * .9, 2)
		if not _space.intersect_ray(back).is_empty() and _space.intersect_ray(ahead).is_empty(): z.position = next
	# (Lined up in someone's sights up there: off the wall at once, as when it is hit.)
	if not hit and float(s.t) > .5 and _aimed_at(z, delta, s): hit = true
	if hit or float(s.t) >= float(s.wall_for):
		var land := _ground(target)
		var near: bool = target.distance_to(z.position) < 16.0
		if land.is_finite() and near and _arc_clear(z.position, land, _arc_for(z.position, land) * .6):
			count.drop += 1
			s.s = "leap"
			s.after = "pounce"
			s.from = z.position
			s.to = land
			s.t = 0.0
			s.dur = clampf((z.position as Vector3).distance_to(land) / 12.0, .3, .9)
			s.arc = _arc_for(z.position, land) * .6
			z.sound(InteriorZombie._stream("scream_%d" % (1 + _rng.randi() % 3)), -1.0)
			return false
		# Its prey too far yet: it waits up there (a while), crawling after them.
		if not hit and not near and float(s.t) < 14.0:
			s.wall_for = float(s.wall_for) + .8
			return false
		# Nobody to drop on from here: down to the floor under it.
		var below := _ground(z.position + n * 1.2)
		if not below.is_finite(): below = _ground(z.position + n * 2.5)
		if below.is_finite():
			s.s = "leap"
			s.after = "land"
			s.from = z.position
			s.to = below
			s.t = 0.0
			s.dur = .45
			s.arc = .4
		else:
			s.wall_for = float(s.wall_for) + 1.0
	return false

## A wall it can leap onto from here, on the way to its prey: [where it clings, the wall's normal], or [].
func _wall_spot(from: Vector3, target: Vector3) -> Array:
	var chest := from + Vector3.UP * .8
	var to := target - from
	to.y = 0.0
	var base := atan2(to.x, to.z) if to.length() > .1 else _rng.randf() * TAU
	var best: Array = []
	var best_score := INF
	for k in 9:
		var a := base + (float(k) - 4.0) * .38 + _rng.randf_range(-.1, .1)
		var dir := Vector3(sin(a), 0, cos(a))
		var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + dir * 11.0, 2))
		if hit.is_empty(): continue
		var nrm: Vector3 = hit.normal
		if absf(nrm.y) > .2: continue
		nrm.y = 0.0
		nrm = nrm.normalized()
		var dist := chest.distance_to(hit.position)
		if dist < 2.5: continue
		var y := from.y + _rng.randf_range(2.3, 4.0)
		var spot := Vector3(hit.position.x, y, hit.position.z) + nrm * .06
		# A wall there at that height (not the top of something low), clear in front of it and over it, the way there
		# clear of everything.
		if _space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + nrm * .3, spot - nrm * .35, 2)).is_empty(): continue
		if not _space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + nrm * .3, spot + nrm * .3 + Vector3.UP * 1.1, 2)).is_empty(): continue
		if not _space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + nrm * .3, spot + nrm * .3 + Vector3.DOWN * 1.1, 2)).is_empty(): continue
		if not _arc_clear(from, spot + nrm * .35, _arc_for(from, spot)): continue
		var score := absf(dist - 6.0) + Vector2(spot.x - target.x, spot.z - target.z).length() * .5
		if score < best_score:
			best_score = score
			best = [spot, nrm]
	return best

## Nothing solid along the leap's arc (a few straight pieces of it).
func _arc_clear(from: Vector3, to: Vector3, arc: float) -> bool:
	var last := from + Vector3.UP * .6
	for i in range(1, 7):
		var k := float(i) / 6.0
		var p := _arc_at(from, to, arc, k) + Vector3.UP * (.6 if i < 6 else .5)
		var q := PhysicsRayQueryParameters3D.create(last, p, 2)
		if not _space.intersect_ray(q).is_empty(): return false
		last = p
	return true

func _ground(at: Vector3) -> Vector3:
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.4, at + Vector3.DOWN * 2.6, 2))
	if hit.is_empty() or hit.normal.y < .7: return Vector3.INF
	# (Room to stand there.)
	if not _space.intersect_ray(PhysicsRayQueryParameters3D.create(hit.position + Vector3.UP * .1, hit.position + Vector3.UP * 1.2, 2)).is_empty(): return Vector3.INF
	return hit.position + Vector3.UP * .02

# ---------------------------------------------------------------- every peer

func multiplayer_host() -> bool: return m.multiplayer.is_server()

## Laid flat on its wall while it is on one (the clip says so; its yaw is the wall's normal), upright otherwise.
func render(delta: float) -> void:
	if multiplayer_host() and Engine.get_process_frames() % 120 == 0:
		for k in st.keys():
			if not m.enemies.has(k): st.erase(k)
	for z in m.enemies.values():
		if not is_instance_valid(z) or not z.has_meta("bz") or z.dead: continue
		var on_wall: bool = str(z.anim_name) in WALL_CLIPS
		var want := -PI * .5 if on_wall else 0.0
		if absf(z.rotation.x - want) > .001:
			z.rotation.x = lerpf(z.rotation.x, want, 1.0 - exp(-16.0 * delta)) if absf(z.rotation.x - want) > .02 else want
		if absf(z.rotation.z) > .001: z.rotation.z = 0.0
