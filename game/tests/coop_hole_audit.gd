extends SceneTree
## 0.67: holes in the squad game's world. At every chapter-one teleport and every debug jump, as play leaves the world
## there (the jump settles what is behind; the chapter boards load what is ahead), a walkability flood fill out to
## RADIUS metres round the spot: 0.75 m cells, the player's capsule (standing, or crouching under low roofs), steps
## of 0.45 m, and (`--climb`, on by default) every climb the player's own mantle code allows from each cell. Loose
## props, doors and gates do not stop it (they can be pushed or opened).
## Then every reachable cell's four sides: a side a body can step over (nothing at chest height between) with no
## floor under it for 40 m is an edge over the VOID (a hole in the world: fail); a floor more than 4 m down is a DROP
## (listed, for a look: a fall the squad might not climb back from).
##   godot --headless --path game --script res://tests/coop_hole_audit.gd -- [--only=a,b] [--radius=36] [--no-climb] [--no-grab]
## Prints HOLE void|drop <place> <street-local x,y,z> lines, a summary per place and INTERIOR_HOLE_AUDIT ok|FAIL <n>.
## 0.79: and every edge the hands can take hold of off a jump (scripts/player.gd `hang_probe`, from the jump's top and
## from part way up, eight ways from every cell): GRAB <place> <edge> top <m over the floor> up|over -> <where to>. Each
## place is filled twice, without the hang and with it; the ground only a hang reaches is listed in clusters
## (GRAB_NEW), and holes and fences reached by the second fill fail as before. All of it to work/v80/grabs.json.
const CELL := .75
const STEP := .45
const JUMP_UP := .75
const JUMP_APEX := .8
const STEP_DOWN := 1.2
const GO := ["courtyard", "bridge", "farbank", "warrengate", "plankbridge", "dodonghouse"]
const JUMP := ["ramp", "gate", "storeroad", "mart", "siege", "office", "jonna", "backstreets", "arcade", "brickalley",
	"school", "lobby", "floor2", "floor3", "floor4", "floor5", "horde", "sneak", "field", "heavyarm",
	"outerstreet", "outerbus", "outerplaza", "outerterrace", "outerstation", "outerplatform", "outertunnel", "outerriver",
	"outerpizza", "outermart", "outerboutique", "outerbridge", "outerbank"]
## 0.69: the hospital's jumps.
const BRIDGE_SPOTS := [Vector3(94.0, 2.0, 868.0), Vector3(91.6, 2.0, 938.0), Vector3(94.0, 2.0, 1004.0)]
const BANK_SPOTS := [Vector3(94.0, 0, 1108.0), Vector3(40.0, 0, 1108.0), Vector3(140.0, 0, 1108.0), Vector3(61.0, 0, 1124.0)]
const HOSP := ["hospital", "hosplobby", "hospstairs", "hosp2f", "berido", "kitchen", "records", "hosp3f", "labdoor", "lab", "lucky", "hosproof"]
## 0.73: Doctor Louie's hallway and the Rip Room's jumps (no fences: every floor is shut on all sides).
const RIP := ["louie", "ripdoor", "riproom", "ripstack", "ripgallery", "rip2", "ripkey", "riphall", "rip3", "ripmez", "rip4", "ripdive", "rip5", "riptop"]
## 0.69 (hospital-local boxes [lo, hi]): per jump, `wall` = boxes the fill may not enter (the way play is meant to take,
## shut off, to see whether there is another), `fence` = boxes it must not reach (a way round a trigger: fail).
const HOSP_FENCES := {
	"hospital": {"fence": [["third floor", Vector3(-24, 8.0, 0), Vector3(24, 30, 36)], ["the duct", Vector3(-24, 6.75, 19), Vector3(-6, 8.3, 32)], ["records room", Vector3(-10.9, 3.8, 25.3), Vector3(-3.1, 6.6, 33.3)]]},
	"hosplobby": {"wall": [["the stairwell", Vector3(-24, -1, 22), Vector3(-16, 9, 36)]], "fence": [["upstairs, not by the stairwell", Vector3(-24, 3.0, 0), Vector3(24, 30, 36)]]},
	"hospstairs": {"fence": [["third floor", Vector3(-24, 8.0, 0), Vector3(24, 30, 36)], ["the duct", Vector3(-24, 6.75, 19), Vector3(-6, 8.3, 32)], ["records room", Vector3(-10.9, 3.8, 25.3), Vector3(-3.1, 6.6, 33.3)]]},
	"hosp2f": {"fence": [["third floor", Vector3(-24, 8.0, 0), Vector3(24, 30, 36)], ["the duct", Vector3(-24, 6.75, 19), Vector3(-6, 8.3, 32)], ["records room", Vector3(-10.9, 3.8, 25.3), Vector3(-3.1, 6.6, 33.3)], ["ground floor", Vector3(-24, -2, 0), Vector3(24, 3.0, 36)]]},
	"berido": {"fence": [["third floor", Vector3(-24, 8.0, 0), Vector3(24, 30, 36)], ["the duct", Vector3(-24, 6.75, 19), Vector3(-6, 8.3, 32)], ["records room", Vector3(-10.9, 3.8, 25.3), Vector3(-3.1, 6.6, 33.3)], ["ground floor", Vector3(-24, -2, 0), Vector3(24, 3.0, 36)]]},
	"kitchen": {"fence": [["third floor", Vector3(-24, 8.0, 0), Vector3(24, 30, 36)], ["records room", Vector3(-10.9, 3.8, 25.3), Vector3(-3.1, 6.6, 33.3)], ["ground floor", Vector3(-24, -2, 0), Vector3(24, 3.0, 36)]]},
	"records": {"fence": [["third floor", Vector3(-24, 8.0, 0), Vector3(24, 30, 36)], ["the corridor", Vector3(-24, 3.8, 0), Vector3(24, 6.6, 24.9)], ["ground floor", Vector3(-24, -2, 0), Vector3(24, 3.0, 36)]]},
	"hosp3f": {"fence": [["below the third floor", Vector3(-24, -2, 0), Vector3(24, 7.9, 36)], ["the roof", Vector3(-30, 12.4, -10), Vector3(30, 40, 40)]]},
	"labdoor": {"fence": [["below the third floor", Vector3(-24, -2, 0), Vector3(24, 7.9, 36)], ["the roof", Vector3(-30, 12.4, -10), Vector3(30, 40, 40)]]},
	"lab": {"fence": [["below the third floor", Vector3(-24, -2, 0), Vector3(24, 7.9, 36)], ["the roof", Vector3(-30, 12.6, -10), Vector3(30, 40, 40)]]},
	"lucky": {"fence": [["below the third floor", Vector3(-24, -2, 0), Vector3(24, 7.9, 36)], ["the roof", Vector3(-30, 12.6, -10), Vector3(30, 40, 40)]]},
	# (0.73: from the laboratory's roof Doctor Louie's stair goes down to the main roof and his hallway: below the roof
	# is still out of bounds, and so is anywhere off the building but his hallway.)
	"hosproof": {"fence": [["below the roof", Vector3(-24, -2, 0), Vector3(24, 12.2, 36)], ["off the front", Vector3(-30, -2, -12), Vector3(30, 30, -.4)],
		["off the back", Vector3(-30, -2, 36.4), Vector3(30, 30, 50)], ["off the east side", Vector3(24.4, -2, -10), Vector3(40, 30, 40)],
		["off the west side, not in the hallway", Vector3(-40, -2, -10), Vector3(-24.4, 30, 25.6)],
		["off the west side, past the hallway", Vector3(-40, -2, 30.4), Vector3(-24.4, 30, 40)]]},
}
var walls: Array = []
var fences: Array = []
var fence_rows: Array = []
var main
var s
var m
var space: PhysicsDirectSpaceState3D
var stand := CapsuleShape3D.new()
var crouch := CapsuleShape3D.new()
var climber: InteriorPlayer
var climb := true
var radius := 36.0
var only: Array = []
var voids := {}
var drops := {}
var void_rows: Array = []
var drop_rows: Array = []
var climbs_found := 0
## 0.79: edge grabs.
var grab := true
var grabbing := false
var grab_seen := {}
var grab_rows: Array = []
var new_rows: Array = []
var grabs_found := 0

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _settled() -> void:
	# (A jump's catch-up starts on the session's next frame: wait for it to begin before waiting for its end.)
	await frames(10)
	for i in 3600:
		var cs = s.get("_chapter_screen")
		if s.get("_catching") != true and (cs == null or not cs.visible) and not bool(s.get("board_open")): break
		await process_frame
	await frames(30)
	for i in 10: await physics_frame

func _key(c: Vector2i, y: float) -> String: return "%d,%d,%d" % [c.x, c.y, roundi(y * 1.5)]
func _cell_of(x: float, z: float) -> Vector2i: return Vector2i(floori(x / CELL), floori(z / CELL))
func _centre(c: Vector2i) -> Vector2: return Vector2((c.x + .5) * CELL, (c.y + .5) * CELL)

func _solid(hit: Dictionary) -> bool:
	var body: Object = hit.get("collider")
	if body == null: return false
	if body is RigidBody3D or body is AnimatableBody3D or body is CharacterBody3D or body is PhysicalBone3D: return false
	if body is Node and ((body as Node).is_in_group("interior_doors") or (body as Node).get_parent() is InteriorPushGate): return false
	return true

func _floor(x: float, z: float, y: float, up := STEP) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, y + up + .05, z), Vector3(x, y - 1.6, z), 6)
	var exclude: Array[RID] = []
	for attempt in 5:
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty(): return NAN
		if _solid(hit):
			if (hit.normal as Vector3).y < .6: return NAN
			return (hit.position as Vector3).y
		exclude.append(hit.rid)
	return NAN

func _fits(x: float, z: float, floor_y: float) -> int:
	for i in 2:
		var shape: CapsuleShape3D = stand if i == 0 else crouch
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.collision_mask = 6
		query.margin = .02
		query.transform = Transform3D(Basis.IDENTITY, Vector3(x, floor_y + .2 + shape.height * .5, z))
		var blocked := false
		for hit in space.intersect_shape(query, 16):
			if _solid(hit):
				blocked = true
				break
		if not blocked: return i + 1
	return 0

func _passes(from: Vector2, to: Vector2, y: float) -> bool:
	for t: float in [.25, .5, .75]:
		var p := from.lerp(to, t)
		if _fits(p.x, p.y, y) == 0: return false
	return true

## What is under (x, z) below `y`: the first solid floor's height within 40 m, or NAN.
func _landing(x: float, z: float, y: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, y + .3, z), Vector3(x, y - 40.0, z), 6)
	var exclude: Array[RID] = []
	for attempt in 6:
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty(): return NAN
		if _solid(hit): return (hit.position as Vector3).y
		exclude.append(hit.rid)
	return NAN

func _fill(place: String, seed: Vector3) -> Dictionary:
	var c0 := _cell_of(seed.x, seed.z)
	var y0 := _floor(seed.x, seed.z, seed.y + .2, .8)
	if is_nan(y0):
		print("HOLE_SEED no floor under %s (%s)" % [place, str(_local(seed))])
		return {}
	var queue: Array = [[c0, y0]]
	var seen := {}
	var cells := {}
	var head := 0
	var t0 := Time.get_ticks_msec()
	while head < queue.size():
		var item: Array = queue[head]
		head += 1
		var c: Vector2i = item[0]
		var y: float = item[1]
		var key := _key(c, y)
		if seen.has(key): continue
		seen[key] = true
		var p := _centre(c)
		if Vector2(seed.x, seed.z).distance_to(p) > radius: continue
		if _fits(p.x, p.y, y) == 0: continue
		cells[key] = [c, y]
		for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + off
			var q := _centre(n)
			var fy := _floor(q.x, q.y, y, JUMP_UP if climb else STEP)
			# 0.79: a drop of up to 4 m off an edge is a way too (off a wall's top, a ledge): where it lands is reached.
			if climb and (is_nan(fy) or y - fy > STEP_DOWN) and _fits(q.x, q.y, y) != 0 and _passes(p, q, y):
				var down := _landing(q.x, q.y, y)
				if not is_nan(down) and y - down <= 4.0 and y - down > STEP_DOWN:
					fy = down
			if is_nan(fy): continue
			if climb:
				if fy - y > JUMP_UP or y - fy > 4.0: continue
			elif absf(fy - y) > STEP: continue
			if seen.has(_key(n, fy)): continue
			if _walled(Vector3(q.x, fy, q.y)): continue
			if not _passes(p, q, maxf(y, fy)): continue
			queue.append([n, fy])
		if climb: _climbs(p, y, queue, seen)
	var fenced := {}
	for k: String in cells:
		var cy: float = cells[k][1]
		var cc := _centre(cells[k][0])
		var hl := _hosp(Vector3(cc.x, cy + .1, cc.y))
		for fn: Array in fences:
			if fenced.has(fn[0]) or _fence_seen.has(place + "|" + String(fn[0])): continue
			if AABB(fn[1], fn[2] - fn[1]).has_point(hl):
				fenced[fn[0]] = true
				_fence_seen[place + "|" + String(fn[0])] = true
				fence_rows.append([place + (" (with the hang)" if grabbing else ""), fn[0], hl.snapped(Vector3.ONE * .1)])
				print("HOLE fence %s%s reached %s at hospital %s" % [place, " (with the hang)" if grabbing else "", fn[0], str(hl.snapped(Vector3.ONE * .1))])
	var nv := 0
	var nd := 0
	for k: String in cells:
		var c: Vector2i = cells[k][0]
		var y: float = cells[k][1]
		var here := _centre(c)
		for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q := _centre(c + off)
			var near := _floor(q.x, q.y, y)
			if not is_nan(near) and absf(near - y) <= STEP: continue
			var above := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, y + 1.3, q.y), Vector3(q.x, y + .05, q.y), 6))
			if not above.is_empty() and (above.normal as Vector3).y > .6: continue
			if _fits(q.x, q.y, y) == 0 or not _passes(here, q, y): continue
			var landed := _landing(q.x, q.y, y)
			var at := _local(Vector3(q.x, y, q.y)).snapped(Vector3.ONE * .1)
			var spot := "%d,%d,%d" % [roundi(q.x), roundi(y), roundi(q.y)]
			if is_nan(landed):
				nv += 1
				if not voids.has(spot):
					voids[spot] = place
					void_rows.append([place + (" (with the hang)" if grabbing else ""), at])
					print("HOLE void %s%s %s" % [place, " (with the hang)" if grabbing else "", str(at)])
			elif y - landed > 4.0:
				nd += 1
				if not drops.has(spot):
					drops[spot] = place
					drop_rows.append([place, at, snappedf(y - landed, .1)])
					print("HOLE drop %s %s fall %.1f m" % [place, str(at), y - landed])
	print("HOLE_PLACE %s%s cells %d voids %d drops %d climbs %d grabs %d (%d ms)" % [place, " (with the hang)" if grabbing else "", cells.size(), nv, nd, climbs_found, grabs_found, Time.get_ticks_msec() - t0])
	climbs_found = 0
	grabs_found = 0
	return cells

func _climbs(p: Vector2, y: float, queue: Array, seen: Dictionary) -> void:
	for turn in 8:
		var yaw := TAU * turn / 8.0
		for grounded: bool in [true, false]:
			climber.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, y + (0.0 if grounded else JUMP_APEX), p.y))
			climber.force_update_transform()
			climber.mantling = false
			if not climber._try_mantle(grounded): continue
			var mt: Dictionary = climber._mantle
			var to: Vector3 = mt.to
			climber.mantling = false
			climber.crouching = false
			climber._capsule.height = InteriorPlayer.STANDING_HEIGHT
			climber._collision.position.y = InteriorPlayer.STANDING_HEIGHT * .5
			var cell := _cell_of(to.x, to.z)
			if seen.has(_key(cell, to.y)): continue
			if _walled(to): continue
			climbs_found += 1
			queue.append([cell, to.y])
	if grabbing: _grabs(p, y, queue, seen)

## 0.79: the hang from this cell: a jump straight at an edge, caught at the jump's top or part way up, eight ways.
func _grabs(p: Vector2, y: float, queue: Array, seen: Dictionary) -> void:
	# (Only where a jump can be made: standing room, and room over the head for the jump's top.)
	if _fits(p.x, p.y, y) != 1 or _fits(p.x, p.y, y + JUMP_APEX) != 1: return
	for turn in 8:
		var yaw := TAU * turn / 8.0
		var forward := -Basis(Vector3.UP, yaw).z
		for lift: float in [JUMP_APEX, .4]:
			var l: Dictionary = climber.hang_probe(Vector3(p.x, y + lift, p.y), forward, y)
			if l.is_empty(): continue
			var plan: Dictionary = l.plan
			var to: Vector3 = plan.to
			var edge: Vector3 = l.edge
			var spot := "%d,%d,%d" % [roundi(edge.x * 2.0), roundi(edge.y * 4.0), roundi(edge.z * 2.0)]
			if not grab_seen.has(spot):
				grab_seen[spot] = true
				grabs_found += 1
				var row := [_place_now, _local(edge).snapped(Vector3.ONE * .1), snappedf(edge.y - y, .01), String(plan.kind), _local(to).snapped(Vector3.ONE * .1)]
				print("GRAB %s %s top %.2f %s -> %s" % row)
				# (Where the jump was made from and which way, for tests/grab_live.gd.)
				row.append_array([_local(Vector3(p.x, y, p.y)).snapped(Vector3.ONE * .01), snappedf(yaw, .0001)])
				grab_rows.append(row)
			var cell := _cell_of(to.x, to.z)
			if seen.has(_key(cell, to.y)): continue
			if _walled(to): continue
			queue.append([cell, to.y])

var _place_now := ""
var _fence_seen := {}
var trap_rows: Array = []

## 0.79: from a cell only the hang reaches, is there a way back to the ground the first fill reached (`home`)? Walking,
## climbing, the hang, and drops of up to 4 m (a fall the body takes without harm) count.
func _escapes(c0: Vector2i, y0: float, home: Dictionary) -> bool:
	var queue: Array = [[c0, y0]]
	var seen := {}
	var head := 0
	var start := _centre(c0)
	while head < queue.size() and head < 8000:
		var item: Array = queue[head]
		head += 1
		var c: Vector2i = item[0]
		var y: float = item[1]
		var key := _key(c, y)
		if seen.has(key): continue
		seen[key] = true
		if home.has(key): return true
		var p := _centre(c)
		if start.distance_to(p) > 30.0: continue
		if _fits(p.x, p.y, y) == 0: continue
		for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + off
			var q := _centre(n)
			var fy := _floor(q.x, q.y, y, JUMP_UP)
			if is_nan(fy) or y - fy > STEP_DOWN:
				# Off the edge: wherever it lands, if the fall is one to walk away from.
				if _fits(q.x, q.y, y) == 0 or not _passes(p, q, y): continue
				var landed := _landing(q.x, q.y, y)
				if is_nan(landed) or y - landed > 4.0: continue
				fy = landed
			elif fy - y > JUMP_UP: continue
			elif not _passes(p, q, maxf(y, fy)): continue
			if seen.has(_key(n, fy)): continue
			queue.append([n, fy])
		_climbs(p, y, queue, seen)
	return false

func _local(w: Vector3) -> Vector3: return w - m.Street.ORIGIN

## Hospital-local (scripts/coop/hospital_world.gd), or far away when there is no hospital.
func _hosp(w: Vector3) -> Vector3:
	if m.hospital == null: return Vector3(1e6, 1e6, 1e6)
	return m.hospital.local(w) - m.hospital.HO

func _walled(w: Vector3) -> bool:
	if walls.is_empty(): return false
	var hl := _hosp(w)
	for wl: Array in walls:
		if AABB(wl[1], wl[2] - wl[1]).has_point(hl): return true
	return false

func _quiet() -> void:
	for k in m.enemies.keys():
		if m.enemies[k].has_meta("boss"): continue
		m.enemies[k].queue_free()
		m.enemies.erase(k)
	m.wave_left = 0
	m.next_spawn = 9999.0

func _audit(place: String) -> void:
	_quiet()
	for i in 5: await physics_frame
	var seed: Vector3 = main.player.global_position
	space = main.player.get_world_3d().direct_space_state
	# (Kept in the physics space while its processing is off: the mantle probe moves it by test motions.)
	main.player.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	_place_now = place
	grabbing = false
	var before := _fill(place, seed)
	if grab and climb:
		# 0.79: again with the hang; what only it reaches, in clusters of neighbouring cells.
		grabbing = true
		var after := _fill(place, seed)
		grabbing = false
		var fresh := {}
		for k: String in after:
			if not before.has(k): fresh[k] = after[k]
		var done := {}
		for k: String in fresh:
			if done.has(k): continue
			var group: Array = [k]
			done[k] = true
			var i := 0
			while i < group.size():
				var c: Vector2i = fresh[group[i]][0]
				var cy: float = fresh[group[i]][1]
				i += 1
				for k2: String in fresh:
					if done.has(k2): continue
					var c2: Vector2i = fresh[k2][0]
					if absi(c2.x - c.x) <= 1 and absi(c2.y - c.y) <= 1 and absf(float(fresh[k2][1]) - cy) < 1.3:
						done[k2] = true
						group.append(k2)
			var lo := Vector3(1e9, 1e9, 1e9)
			var hi := -lo
			for g: String in group:
				var gc := _centre(fresh[g][0])
				var gp := _local(Vector3(gc.x, float(fresh[g][1]), gc.y))
				lo = lo.min(gp)
				hi = hi.max(gp)
			var back := _escapes(fresh[k][0], float(fresh[k][1]), before)
			new_rows.append([place, group.size(), lo.snapped(Vector3.ONE * .1), hi.snapped(Vector3.ONE * .1), back])
			print("GRAB_NEW %s cells %d from %s to %s%s" % [place, group.size(), str(lo.snapped(Vector3.ONE * .1)), str(hi.snapped(Vector3.ONE * .1)), "" if back else "  TRAP: no way back"])
			if not back: trap_rows.append([place, lo.snapped(Vector3.ONE * .1), hi.snapped(Vector3.ONE * .1)])
	main.player.process_mode = Node.PROCESS_MODE_INHERIT
	main.player.reset_motion(seed)
	await frames(2)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(","))
		if a.begins_with("--radius="): radius = float(a.trim_prefix("--radius="))
		if a == "--no-climb": climb = false
		if a == "--no-grab": grab = false
	stand.radius = .24
	stand.height = 1.45
	crouch.radius = .24
	crouch.height = .8
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30: await process_frame
	s = main.coop
	s.host()
	s.add_bot()
	s.start_game()
	await frames(40)
	m = s.mission
	m.harmless = true
	s.harmless = true
	climber = main.player
	for place in GO:
		if not only.is_empty() and not place in only: continue
		print("HOLE > go ", place, " -> ", m.debug_command(1, "go " + place))
		await frames(30)
		await _audit("go " + place)
	for place in JUMP:
		if not only.is_empty() and not place in only: continue
		print("HOLE > jump ", place, " -> ", m.debug_command(1, "jump " + place))
		await _settled()
		await _audit("jump " + place)
	# 0.70: the long bridge between its two jumps (the near end's, the far bank's): three spots along the span, the hole in
	# the deck among them (`--only=bridgespan`).
	if only.is_empty() or "bridgespan" in only:
		if m.stage != 17:
			print("HOLE > jump outerbank -> ", m.debug_command(1, "jump outerbank"))
			await _settled()
		for at: Vector3 in BRIDGE_SPOTS:
			main.player.reset_motion(m.Street.ORIGIN + at)
			s.team[s.local_id()].pos = main.player.global_position
			await frames(10)
			await _audit("bridge span z %d" % int(at.z))
		# The far bank past the checkpoint's gate: the gate shut behind (as play leaves it), the board held off.
		m.flags.bridge_gate = true
		m.outer_street._gate_wait = 9999.0
		for at: Vector3 in BANK_SPOTS:
			main.player.reset_motion(m.Street.ORIGIN + at)
			s.team[s.local_id()].pos = main.player.global_position
			await frames(220)
			await _audit("far bank x %d z %d" % [int(at.x), int(at.z)])
	for place in HOSP + RIP:
		if not only.is_empty() and not place in only: continue
		print("HOLE > jump ", place, " -> ", m.debug_command(1, "jump " + place))
		await _settled()
		var how: Dictionary = HOSP_FENCES.get(place, {})
		walls = how.get("wall", [])
		fences = how.get("fence", [])
		await _audit("jump " + place)
		walls = []
		fences = []
	# (The whole run's to grabs.json, which tests/grab_live.gd reads; a run of a few places beside it, not over it.)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../work/v80"))
	var gname := "grabs.json" if only.is_empty() else "grabs_%s.json" % str(only[0]).replace(" ", "_")
	var gfile := FileAccess.open(ProjectSettings.globalize_path("res://../work/v80/" + gname), FileAccess.WRITE)
	if gfile != null: gfile.store_string(JSON.stringify({"grabs": grab_rows.map(func(r): return [r[0], str(r[1]), r[2], r[3], str(r[4]), str(r[5]), r[6]]), "new": new_rows.map(func(r): return [r[0], r[1], str(r[2]), str(r[3]), r[4]]), "traps": trap_rows.map(func(r): return [r[0], str(r[1]), str(r[2])])}, "	"))
	print("INTERIOR_GRAB_POINTS %d new areas %d traps %d" % [grab_rows.size(), new_rows.size(), trap_rows.size()])
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../work/v69/holes.json"), FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify({"voids": void_rows.map(func(r): return [r[0], str(r[1])]), "drops": drop_rows.map(func(r): return [r[0], str(r[1]), r[2]]), "fences": fence_rows.map(func(r): return [r[0], r[1], str(r[2])])}, "\t"))
	# (0.69: a fence reached is a way round a trigger: a failure like a void.)
	var bad := voids.size() + fence_rows.size() + trap_rows.size()
	print("INTERIOR_HOLE_AUDIT ", ("ok" if bad == 0 else "FAIL"), " voids %d drops %d fences %d" % [voids.size(), drops.size(), fence_rows.size()])
	s.end_session()
	quit(0 if bad == 0 else 1)
