extends Node
## Survive the Night (0.85, host): what the squad AI do in this mode, on top of scripts/coop/bots.gd (which still
## fights, revives, heals and moves them). The same rules as the humans: their own pieces, the same placement checks
## (survive.try_place), the Materializer's store and recipes, the Ammo Chest's allowance.
##
## One plan for the squad: a square perimeter round the cabin (its sides moved out where the ground or something on it
## will not take a wall), one paired gate on the cabin's entrance side, the most exposed edges (facing the trails) first.
## Each bot takes a side and reserves the edge, pickup or crafting it is on, so no two do the same thing. Once the
## perimeter stands: repairs, a second wall on the most exposed edges, a second line behind the gate, a lookout (a
## support, a floor, a ladder) in a corner; gathering out through the gate; crafting what the squad lacks; rounds from
## the chest. At night: inside the walls at the side the infected come at, up on the lookout when it has a view, and
## to a breach when one opens.

const BuildScript := preload("res://scripts/coop/survive/build.gd")
var sv
var session
var plan: Array = []             # [{p: slot, prio: float, side: int}]
var gate_slot := {}
var second: Array = []           # slots for the second line and the lookout, in order
var claims := {}                 # key -> bot id
var jobs := {}                   # bot id -> job
var banned := {}                 # key -> until (s): a target that did not work out
var inside := {}                 # Vector2i -> true: the cells inside the perimeter (when it is shut)
var enclosed := false
var _rect := Rect2i()            # the plan's cells, grown by two: the flood never goes past it
var _rev := -1
var _plan_wait := 0.0
var _gate_passes := {}           # bot id -> [gate id, side it started on]
var climbing := {}               # bot id -> {from, to, t, len, kind}

func setup(survive) -> void:
	sv = survive
	session = survive.session
	name = "SurviveSquadJobs"

func now() -> float: return Time.get_ticks_msec() / 1000.0

# ---------------------------------------------------------------- the plan

func _make_plan() -> void:
	var st = sv.structures
	var box := AABB()
	var first := true
	for b: AABB in st.keepout:
		box = b if first else box.merge(b)
		first = false
	var W: float = BuildScript.W
	var i0 := int(floor((box.position.x - st.origin.x) / W)) - 1
	var i1 := int(ceil((box.end.x - st.origin.x) / W)) + 1
	var j0 := int(floor((box.position.z - st.origin.z) / W)) - 1
	var j1 := int(ceil((box.end.z - st.origin.z) / W)) + 1
	# Square it, then move each side out until every edge of it will take a wall (three tries a side).
	var w := i1 - i0
	var h := j1 - j0
	if w < h:
		i0 -= (h - w) / 2
		i1 = i0 + h
	elif h < w:
		j0 -= (w - h) / 2
		j1 = j0 + w
	for tries in 3:
		var bad := [_side_bad(0, i0, i1, j0, j1), _side_bad(1, i0, i1, j0, j1), _side_bad(2, i0, i1, j0, j1), _side_bad(3, i0, i1, j0, j1)]
		if not (bad[0] or bad[1] or bad[2] or bad[3]): break
		if bad[0]: j0 -= 1
		if bad[1]: j1 += 1
		if bad[2]: i0 -= 1
		if bad[3]: i1 += 1
	plan.clear()
	_rect = Rect2i(i0 - 2, j0 - 2, i1 - i0 + 4, j1 - j0 + 4)
	# The gate: the middle of the side the cabin's glass doors face.
	var face: Vector3 = -(sv.cabin.global_basis.z)
	var gate_side := 0
	if absf(face.x) > absf(face.z): gate_side = 3 if face.x > 0 else 2
	else: gate_side = 1 if face.z > 0 else 0
	for side in 4:
		var edges := _side_edges(side, i0, i1, j0, j1)
		for n in edges.size():
			var e: Dictionary = edges[n]
			if side == gate_side and n == edges.size() / 2:
				gate_slot = e.duplicate()
				continue
			var mid: Vector3 = st.transform_of(e).origin
			var out: Vector3 = (mid - st.origin)
			out.y = 0
			var prio := 0.0
			for a in sv.forest.approaches:
				prio = maxf(prio, out.normalized().dot(Vector3(cos(float(a)), 0, sin(float(a)))))
			plan.append({"p": e, "prio": prio, "side": side})
	plan.sort_custom(func(a, b): return float(a.prio) > float(b.prio))
	# After the perimeter: the second line behind the gate (low barricades round the cell inside it), then a lookout in
	# the corner nearest the most exposed side.
	second.clear()
	if not gate_slot.is_empty():
		var cells: Array = BuildScript.edge_cells(int(gate_slot.r) % 2, int(gate_slot.i), int(gate_slot.j))
		var inner: Vector2i = cells[0] if _is_inside_cell(cells[0], i0, i1, j0, j1) else cells[1]
		var dir: Vector2i = inner - (cells[1] if inner == cells[0] else cells[0])
		var across := Vector2i(dir.y, dir.x)
		# Low barricades either side of the way in from the gate (the way itself left open), and one more a cell further
		# in on each side: cover facing the gate for whoever holds it.
		for k in [-1, 1]:
			second.append(_edge_between(inner, inner + across * k, "low"))
			second.append(_edge_between(inner + across * k, inner + across * k + dir, "low"))
	var corner := Vector2i(i0, j0)
	var best := -INF
	for c in [Vector2i(i0, j0), Vector2i(i1 - 1, j0), Vector2i(i0, j1 - 1), Vector2i(i1 - 1, j1 - 1)]:
		var mid2: Vector3 = st.cell_centre(c.x, c.y, 0) - st.origin
		var s := 0.0
		for a in sv.forest.approaches: s = maxf(s, mid2.normalized().dot(Vector3(cos(float(a)), 0, sin(float(a)))))
		if s > best:
			best = s
			corner = c
	var inward := Vector2i(1 if corner.x == i0 else -1, 0)
	second.append({"t": "support", "i": corner.x, "j": corner.y, "l": 0, "r": 0})
	second.append({"t": "floor", "i": corner.x, "j": corner.y, "l": 1, "r": 0})
	second.append(_ladder_slot(corner + inward, corner))
	print("SURVIVE_SQUAD plan: %d edges (%d x %d cells), gate %s, then %d more" % [plan.size(), i1 - i0, j1 - j0, str(gate_slot), second.size()])

func _is_inside_cell(c: Vector2i, i0: int, i1: int, j0: int, j1: int) -> bool:
	return c.x >= i0 and c.x < i1 and c.y >= j0 and c.y < j1

## The edge (as a slot of type t) between two neighbouring cells.
func _edge_between(a: Vector2i, b: Vector2i, t: String) -> Dictionary:
	if a.y == b.y: return {"t": t, "i": maxi(a.x, b.x), "j": a.y, "l": 0, "r": 1}
	return {"t": t, "i": a.x, "j": maxi(a.y, b.y), "l": 0, "r": 0}

## A ladder on the edge between `stand` and `top`, its face toward `stand`.
func _ladder_slot(stand: Vector2i, top: Vector2i) -> Dictionary:
	var e := _edge_between(stand, top, "ladder")
	for r in [int(e.r), int(e.r) + 2]:
		var s := e.duplicate()
		s.r = r
		if sv.structures.ladder_cells(s)[0] == stand: return s
	return e

func _side_edges(side: int, i0: int, i1: int, j0: int, j1: int) -> Array:
	var out: Array = []
	match side:
		0:
			for i in range(i0, i1): out.append({"t": "wall", "i": i, "j": j0, "l": 0, "r": 0})
		1:
			for i in range(i0, i1): out.append({"t": "wall", "i": i, "j": j1, "l": 0, "r": 0})
		2:
			for j in range(j0, j1): out.append({"t": "wall", "i": i0, "j": j, "l": 0, "r": 1})
		3:
			for j in range(j0, j1): out.append({"t": "wall", "i": i1, "j": j, "l": 0, "r": 1})
	return out

func _side_bad(side: int, i0: int, i1: int, j0: int, j1: int) -> bool:
	for e: Dictionary in _side_edges(side, i0, i1, j0, j1):
		var why: String = sv.structures.why_not(e, -1, Vector3.INF, [])
		if why in ["Blocked terrain", "Too close to the cabin", "Outside the build area"]: return true
	return false

## Done: a tall piece already stands on the edge (anyone's).
func _edge_done(e: Dictionary) -> bool:
	return sv.structures.tall_on_edge(int(e.r) % 2, int(e.i), int(e.j), int(e.l))

func _slot_key(p: Dictionary) -> String:
	return "%s:%d,%d,%d,%d" % [p.t, int(p.i), int(p.j), int(p.l), int(p.r) % 2]

# ---------------------------------------------------------------- who is inside

func _flood() -> void:
	var st = sv.structures
	inside.clear()
	var start: Vector2i = st.cell_of(sv.origin)
	var todo: Array = [start]
	inside[start] = true
	enclosed = true
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d: Vector2i in BuildScript.STAIR_DIR:
			var n: Vector2i = c + d
			if inside.has(n): continue
			# (A gate is a door in the wall: shut or open, the cells behind it are inside.)
			if _wall_between(c, n, false): continue
			if not st.in_grid(n) or not _rect.has_point(n):
				enclosed = false
				continue
			inside[n] = true
			todo.append(n)
	if not enclosed: inside.clear()

## A tall piece between two cells (gates count as open when `gates_open`).
func _wall_between(a: Vector2i, b: Vector2i, gates_open: bool) -> bool:
	var st = sv.structures
	var axis := 1 if a.y == b.y else 0
	var i := maxi(a.x, b.x) if axis == 1 else a.x
	var j := a.y if axis == 1 else maxi(a.y, b.y)
	var halves := 0
	for h in 2:
		var p: Dictionary = st.piece_at("e%d,%d,%d,0,%d" % [axis, i, j, h])
		if p.is_empty() or not bool(BuildScript.PIECES[p.t].tall): continue
		if gates_open and BuildScript.PIECES[p.t].slot == "gate": continue
		halves += 1
	return halves == 2

func is_inside(at: Vector3) -> bool:
	return enclosed and inside.has(sv.structures.cell_of(at))

func gate_id() -> int:
	if gate_slot.is_empty(): return -1
	var st = sv.structures
	var id = st.occ.get("e%d,%d,%d,0,0" % [int(gate_slot.r) % 2, int(gate_slot.i), int(gate_slot.j)])
	if id == null or BuildScript.PIECES[st.pieces[id].t].slot != "gate": return -1
	return int(id)

# ---------------------------------------------------------------- each tick

func tick(delta: float) -> void:
	_plan_wait -= delta
	if plan.is_empty() and _plan_wait <= 0.0:
		_plan_wait = 5.0
		_make_plan()
	if sv.structures.revision != _rev:
		_rev = sv.structures.revision
		_flood()
	var t := now()
	for k in banned.keys():
		if float(banned[k]) < t: banned.erase(k)
	for k in claims.keys():
		if not session.team.has(claims[k]) or int(session.team[claims[k]].hp) <= 0: claims.erase(k)

## (bots.gd `_decide`, after its retreat, revive and orders) this mode's job for the bot; true when it took over.
func decide(b, p: Dictionary, nearest: float) -> bool:
	if plan.is_empty(): return false
	var me: Vector3 = b.body.global_position
	# Stuck (a doorway, furniture, a corner of the walls): the job is let go of a while; still stuck, a short hop along
	# the way (as bots.gd's own catch-up does in the missions).
	if b.stuck > 6.0 and jobs.has(b.id):
		_ban(jobs[b.id], 30.0)
		jobs.erase(b.id)
	if b.stuck > 10.0 and not climbing.has(b.id):
		var to: Vector3 = b.dest - me
		to.y = 0.0
		var hop: Vector3 = sv.ground(me + to.normalized() * 1.6 + Vector3.UP * 1.0) if to.length() > .5 else Vector3.INF
		if hop.is_finite():
			b.body.global_position = hop
			b.body.reset_physics_interpolation()
		b.path.clear()
		b.stuck = 0.0
	var phase: String = sv.phase
	if phase == "night" or phase == "dusk":
		_drop(b)
		if b.target >= 0 and nearest < 9.0: return false
		var spot := _defend_spot(b)
		b.mode = "defend"
		b.dest = spot
		b.run = me.distance_to(spot) > 4.0
		return true
	# Daylight, or the dawn: work.
	if b.target >= 0 and nearest < 14.0: return false
	var job: Dictionary = jobs.get(b.id, {})
	if not job.is_empty() and not _job_valid(b, job): job = {}
	if job.is_empty():
		job = _new_job(b, p)
		jobs[b.id] = job
	if job.is_empty(): return false
	return _work(b, p, job)

func _drop(b) -> void:
	var job: Dictionary = jobs.get(b.id, {})
	if job.has("claim"): claims.erase(job.claim)
	jobs.erase(b.id)

func _job_valid(b, job: Dictionary) -> bool:
	if float(job.get("until", INF)) < now():
		_ban(job, 40.0)
		return false
	match str(job.kind):
		"build":
			if _edge_done(job.p) and str(job.p.t) in ["wall", "reinforced"]: return false
			if sv.structures.occ.has(BuildScript.keys_of(job.p)[0]): return false
			if sv.stock_of(b.id, str(job.p.t)) == 0: return false
		"pick": return sv.pickups.has(int(job.k))
		"repair":
			var rp: Dictionary = sv.structures.pieces.get(int(job.id), {})
			return not rp.is_empty() and float(rp.hp) < sv.structures.max_hp_of(rp) - .5
		"sentry":
			return sv.defences != null and sv.defences.guns.has(int(job.id)) and int(sv.defences.rounds_of(int(job.id))[1]) < sv.defences.RESERVE
	return true

func _ban(job: Dictionary, secs: float) -> void:
	if job.has("claim"):
		banned[job.claim] = now() + secs
		claims.erase(job.claim)

func _claim(key: String, id: int) -> bool:
	if banned.has(key): return false
	if claims.has(key) and claims[key] != id: return false
	claims[key] = id
	return true

func _new_job(b, p: Dictionary) -> Dictionary:
	var me: Vector3 = b.body.global_position
	var pieces: Dictionary = p.get("pieces", {})
	var store: Dictionary = sv.store
	# 1. The perimeter, from this bot's side first (with walls in hand).
	if int(pieces.get("wall", 0)) > 0 or sv.inf_walls:
		var mine: int = b.index % 4
		var pick := {}
		var pick_d := INF
		for e: Dictionary in plan:
			var slot: Dictionary = e.p
			if _edge_done(slot): continue
			var key := _slot_key(slot)
			if banned.has(key) or (claims.has(key) and claims[key] != b.id): continue
			# (0.92: never on or by a player's own building.)
			if sv.by_player_build(slot): continue
			var d: float = me.distance_to(sv.structures.transform_of(slot).origin) - float(e.prio) * 30.0 - (20.0 if int(e.side) == mine else 0.0)
			if d < pick_d:
				pick_d = d
				pick = slot
		if not pick.is_empty() and _claim(_slot_key(pick), b.id):
			return {"kind": "build", "p": pick, "claim": _slot_key(pick), "until": now() + 60.0}
	# 2. The gate (with both sections in hand), else make one.
	if not gate_slot.is_empty() and gate_id() < 0 and not sv.structures.edge_blocked(int(gate_slot.r) % 2, int(gate_slot.i), int(gate_slot.j), 0):
		for t in ["gate_l", "gate_r"]:
			var g := gate_slot.duplicate()
			g.t = t
			if sv.structures.occ.has(BuildScript.keys_of(g)[0]): continue
			if int(pieces.get(t, 0)) > 0 or sv.inf_walls:
				if _claim(_slot_key(g) + t, b.id): return {"kind": "build", "p": g, "claim": _slot_key(g) + t, "until": now() + 60.0}
		if _can_make("gate") and _claim("craft:gate", b.id): return {"kind": "craft", "recipe": "gate", "claim": "craft:gate", "until": now() + 50.0}
	var walls_left := 0
	for e: Dictionary in plan:
		if not _edge_done(e.p): walls_left += 1
	# 3. Rounds when low.
	if b.mag + b.reserve < int(b.gun.mag) * 3 and sv.chest > 0 and sv.allowance_left(b.id)[0] > 0 and _claim("chest:%d" % b.id, b.id):
		return {"kind": "chest", "claim": "chest:%d" % b.id, "until": now() + 40.0}
	# 4. Repairs (wood in hand or in the store).
	if int((p.get("mats", {}) as Dictionary).get("wood", 0)) + int(store.get("wood", 0)) > 0:
		var worst := -1
		var low := .8
		for id in sv.structures.pieces:
			var q: Dictionary = sv.structures.pieces[id]
			var f: float = float(q.hp) / sv.structures.max_hp_of(q)
			if f < low and _claim_free("repair:%d" % id, b.id):
				low = f
				worst = int(id)
		if worst >= 0 and _claim("repair:%d" % worst, b.id): return {"kind": "repair", "id": worst, "claim": "repair:%d" % worst, "until": now() + 45.0}
	# 4b. 0.92: a sentry gun low on rounds: loaded (Sentry Gun Ammo in hand, else scrap and gunpowder).
	if sv.defences != null:
		var can_load: bool = int(p.get("sentry_ammo", 0)) > 0
		if not can_load:
			can_load = true
			for m: String in sv.SENTRY_LOAD_COST:
				if int((p.get("mats", {}) as Dictionary).get(m, 0)) + int(store.get(m, 0)) < int(sv.SENTRY_LOAD_COST[m]): can_load = false
		if can_load:
			for gid in sv.defences.guns:
				if int(sv.defences.rounds_of(int(gid))[1]) < sv.defences.RESERVE / 4 and _claim("sentry:%d" % int(gid), b.id):
					return {"kind": "sentry", "id": int(gid), "claim": "sentry:%d" % int(gid), "until": now() + 45.0}
	# 5. Carrying materials: into the Materializer.
	var carried := 0
	for m in sv.MATS: carried += int((p.get("mats", {}) as Dictionary).get(m, 0))
	if carried >= 6: return {"kind": "deposit", "until": now() + 50.0}
	# 6. Crafting what the squad lacks: walls while the perimeter is open, ammo for a low chest, then the second line
	#    and the lookout's pieces, else stack second walls on the most exposed edges.
	if walls_left > 0 and _can_make("wall") and _claim("craft:wall", b.id): return {"kind": "craft", "recipe": "wall", "claim": "craft:wall", "until": now() + 50.0}
	if sv.chest < 1400 and _can_make("ammo") and _claim("craft:ammo", b.id): return {"kind": "craft", "recipe": "ammo", "claim": "craft:ammo", "until": now() + 50.0}
	if walls_left == 0:
		for s: Dictionary in second:
			if sv.structures.occ.has(BuildScript.keys_of(s)[0]): continue
			var key := _slot_key(s)
			if banned.has(key) or sv.by_player_build(s): continue
			if sv.stock_of(b.id, str(s.t)) != 0:
				if sv.structures.why_not(s, -1, Vector3.INF, []) == "" and _claim(key, b.id): return {"kind": "build", "p": s, "claim": key, "until": now() + 60.0}
			elif _can_make(str(s.t)) and _claim("craft:" + str(s.t), b.id):
				return {"kind": "craft", "recipe": str(s.t), "claim": "craft:" + str(s.t), "until": now() + 50.0}
			break
		if int(pieces.get("wall", 0)) > 0:
			for e: Dictionary in plan:
				var up := (e.p as Dictionary).duplicate()
				up.l = 1
				var key2 := _slot_key(up)
				if float(e.prio) < .55 or banned.has(key2) or _edge_done(up) or sv.by_player_build(up): continue
				if sv.structures.why_not(up, -1, Vector3.INF, []) == "" and _claim(key2, b.id): return {"kind": "build", "p": up, "claim": key2, "until": now() + 60.0}
	# 7. Gathering: the nearest pickup nobody has.
	var best := -1
	var near := 150.0
	for k in sv.pickups:
		var d2: float = me.distance_to(sv.pickups[k][0])
		if d2 < near and _claim_free("pick:%d" % k, b.id):
			near = d2
			best = int(k)
	if best >= 0 and _claim("pick:%d" % best, b.id): return {"kind": "pick", "k": best, "claim": "pick:%d" % best, "until": now() + 90.0}
	# 8. Nothing to do: look over the walls.
	return {"kind": "watch", "until": now() + 12.0}

func _claim_free(key: String, id: int) -> bool:
	return not banned.has(key) and (not claims.has(key) or claims[key] == id)

func _can_make(recipe: String) -> bool:
	for r: Array in sv.RECIPES:
		if str(r[0]) != recipe: continue
		for m: String in r[2]:
			if int(sv.store.get(m, 0)) < int(r[2][m]): return false
		return true
	return false

## Doing the job: walking there (through the gate when it is the other side of the walls) and doing it on arrival.
func _work(b, p: Dictionary, job: Dictionary) -> bool:
	var me: Vector3 = b.body.global_position
	var st = sv.structures
	match str(job.kind):
		"build":
			var slot: Dictionary = job.p
			var xf: Transform3D = st.transform_of(slot)
			var at := xf.origin
			# Stand on the inside of it (toward the clearing's middle), a little back.
			var face := xf.basis.z
			var side := 1.0 if (sv.origin - at).dot(face) >= 0.0 else -1.0
			var stand := at + face * side * 2.2
			if str(slot.t) in ["floor", "support"]: stand = at + (sv.origin - at).normalized() * 3.2
			stand = Vector3(stand.x, st.origin.y + .05, stand.z)
			b.mode = "build"
			b.dest = stand
			b.face = (at - me).normalized()
			b.run = me.distance_to(stand) > 6.0
			if Vector2(me.x - stand.x, me.z - stand.z).length() < 1.4:
				var why: String = sv.try_place(b.id, slot)
				if why == "" or why == "Socket taken": _drop(b)
				elif why == "Someone is in the way": pass
				else:
					print("SURVIVE_SQUAD %s can't place %s: %s" % [session.display_name(b.id), str(slot), why])
					_ban(job, 60.0)
					jobs.erase(b.id)
			return true
		"craft", "deposit":
			var maker: Vector3 = sv.stations.maker_at()
			var spot: Vector3 = maker + (sv.origin - maker).normalized() * 0.0 + sv.stations.maker.global_basis.z * 1.3
			b.mode = "craft"
			b.dest = spot
			b.run = me.distance_to(spot) > 6.0
			if me.distance_to(maker) < 2.6:
				sv._deposit_for(b.id)
				if str(job.kind) == "craft": sv._craft_for(b.id, str(job.recipe))
				_drop(b)
			return true
		"chest":
			var chest: Vector3 = sv.stations.chest_at()
			var spot2: Vector3 = chest + sv.stations.chest.global_basis.z * 1.2
			b.mode = "chest"
			b.dest = spot2
			b.run = me.distance_to(spot2) > 6.0
			if me.distance_to(chest) < 2.4:
				var cap := int((sv.TUNE.reserve_cap as Dictionary).get("rifle" if b.gun.rifle else "pistol", 150))
				var n: int = sv.withdraw(b.id, maxi(0, cap - b.reserve))
				b.reserve += n
				_drop(b)
			return true
		"repair":
			var rp: Dictionary = st.pieces.get(int(job.id), {})
			if rp.is_empty():
				_drop(b)
				return false
			var at2: Vector3 = st.transform_of(rp).origin
			var face2: Vector3 = st.transform_of(rp).basis.z
			var side2 := 1.0 if (sv.origin - at2).dot(face2) >= 0.0 else -1.0
			var stand2 := at2 + face2 * side2 * 1.6
			b.mode = "repair"
			b.dest = Vector3(stand2.x, st.origin.y, stand2.z)
			b.face = (at2 - me).normalized()
			if me.distance_to(b.dest) < 1.6:
				var said: String = sv.repair(int(job.id), b.id)
				if said == "" or said.begins_with("Not") or said.begins_with("Repairs"): _drop(b)
			return true
		"sentry":
			var sp: Dictionary = st.pieces.get(int(job.id), {})
			if sp.is_empty():
				_drop(b)
				return false
			var at3: Vector3 = st.transform_of(sp).origin
			var back: Vector3 = sv.origin - at3
			back.y = 0
			var stand3: Vector3 = at3 + back.normalized() * 1.5
			b.mode = "repair"
			b.dest = Vector3(stand3.x, st.origin.y, stand3.z)
			b.face = (at3 - me).normalized()
			if me.distance_to(b.dest) < 1.6:
				sv.load_sentry(int(job.id), b.id)
				_drop(b)
			return true
		"pick":
			var k := int(job.k)
			if not sv.pickups.has(k):
				_drop(b)
				return false
			var at3: Vector3 = sv.pickups[k][0]
			b.mode = "gather"
			b.dest = at3
			b.run = me.distance_to(at3) > 5.0
			if me.distance_to(at3) < 1.6:
				sv.interact(b.id, "pick%d" % k)
				_drop(b)
			return true
		"watch":
			var gid := gate_id()
			var spot3: Vector3 = sv.origin
			if gid >= 0:
				var g: Dictionary = st.pieces[gid]
				var gx: Transform3D = st.transform_of(g)
				spot3 = gx.origin + (sv.origin - gx.origin).normalized() * 4.0
			b.mode = "watch"
			b.dest = Vector3(spot3.x, st.origin.y, spot3.z) + Vector3(b.index * 1.3 - 2.0, 0, 0)
			b.face = (b.dest - sv.origin).normalized()
			return true
	return false

## At night: inside the walls on the side they come at (the breach if there is one), or up on the lookout.
func _defend_spot(b) -> Vector3:
	var st = sv.structures
	var heat := Vector3.ZERO
	var n := 0
	for z in sv.enemies.values():
		if z.dead or z.hp <= 0: continue
		var v: Vector3 = z.position - sv.origin
		v.y = 0
		if v.length() < 90.0:
			heat += v.normalized() / maxf(v.length(), 10.0)
			n += 1
	var dirn := Vector3(cos(float(sv.forest.approaches[0])), 0, sin(float(sv.forest.approaches[0]))) if n == 0 or heat.length() < .0001 else heat.normalized()
	# The lookout, for the bot that was first in the squad, when it stands.
	if b.index == 0 and second.size() >= 2:
		var fl: Dictionary = second[second.size() - 2]
		if st.floor_at(int(fl.i), int(fl.j), 1):
			return st.cell_centre(int(fl.i), int(fl.j), 1) + Vector3.UP * .05
	var r := 9.0
	if not plan.is_empty():
		var far := 0.0
		for e: Dictionary in plan: far = maxf(far, Vector2(st.transform_of(e.p).origin.x - sv.origin.x, st.transform_of(e.p).origin.z - sv.origin.z).length())
		r = maxf(far - 3.5, 6.0)
	var spread: float = (b.index - 1.5) * .28
	var d := Basis(Vector3.UP, spread) * dirn
	b.face = d
	return st.origin + d * r + Vector3.UP * .05

# ---------------------------------------------------------------- moving: the gate, ladders and lone walls

## (bots.gd `_move`) where the bot should head for now on its way to `dest`: the gate first when the walls are between.
func way(b, dest: Vector3) -> Vector3:
	var me: Vector3 = b.body.global_position
	var st = sv.structures
	# Up to a floor: the ladder (or the stairs) that reach it.
	if dest.y > st.origin.y + 1.5 and me.y < dest.y - 1.0:
		for id in st.ladders:
			var e: Array = st.ladders[id]
			var foot: Vector3 = e[3]
			var off: Vector3 = e[2]
			if absf(off.y - dest.y) < 1.0 and Vector2(off.x - dest.x, off.z - dest.z).length() < 4.5:
				if Vector2(me.x - foot.x, me.z - foot.z).length() < .9 and not climbing.has(b.id):
					climbing[b.id] = {"from": me, "to": off + Vector3.UP * .05, "t": 0.0, "len": 2.2}
				return Vector3(foot.x, me.y, foot.z)
	# Down from a floor: the same ladder, the other way.
	if me.y > st.origin.y + 1.5 and dest.y < me.y - 1.0:
		for id in st.ladders:
			var e2: Array = st.ladders[id]
			var off2: Vector3 = e2[2]
			if absf(off2.y - me.y) < 1.2 and Vector2(off2.x - me.x, off2.z - me.z).length() < 4.5:
				if Vector2(me.x - off2.x, me.z - off2.z).length() < .9 and not climbing.has(b.id):
					climbing[b.id] = {"from": me, "to": (e2[3] as Vector3) + Vector3.UP * .05, "t": 0.0, "len": 1.8}
				return Vector3(off2.x, me.y, off2.z)
	if not enclosed: return dest
	var gid := gate_id()
	# Through the gate it opened: shut it behind (it was shut, and the squad keeps it so).
	if _gate_passes.has(b.id):
		var pass_info: Array = _gate_passes[b.id]
		var gp: Dictionary = st.pieces.get(int(pass_info[0]), {})
		if gp.is_empty(): _gate_passes.erase(b.id)
		else:
			var gpx: Transform3D = st.transform_of(gp)
			var gmid := gpx.origin + gpx.basis.x * (BuildScript.W * .25)
			if (me - gmid).dot(gpx.basis.z) * float(pass_info[1]) < -1.5:
				if not st.gate_shut(int(pass_info[0])): sv.toggle_gate(int(pass_info[0]), b.id)
				_gate_passes.erase(b.id)
	var in_me := is_inside(me)
	var in_dest := is_inside(dest)
	if in_me == in_dest: return dest
	if gid < 0 or st.partner_of(gid).is_empty():
		# No gate yet: over the nearest lone wall.
		return _over_a_wall(b, dest)
	var g: Dictionary = st.pieces[gid]
	var gx: Transform3D = st.transform_of(g)
	var mid := gx.origin + gx.basis.x * (BuildScript.W * .25)
	var face := gx.basis.z
	var side := 1.0 if (me - mid).dot(face) >= 0.0 else -1.0
	var near_side := mid + face * side * 1.6
	var far_side := mid - face * side * 1.8
	if Vector2(me.x - near_side.x, me.z - near_side.z).length() < 1.6:
		if st.gate_shut(gid) and not st.partner_of(gid).is_empty():
			sv.toggle_gate(gid, b.id)
			_gate_passes[b.id] = [gid, side]
		return far_side
	return near_side

func _over_a_wall(b, dest: Vector3) -> Vector3:
	var me: Vector3 = b.body.global_position
	var st = sv.structures
	var best := -1
	var near := INF
	for id in st.pieces:
		if not st.climbable(id): continue
		var d: float = st.transform_of(st.pieces[id]).origin.distance_to(me) + st.transform_of(st.pieces[id]).origin.distance_to(dest) * .5
		if d < near:
			near = d
			best = id
	if best < 0: return dest
	var xf: Transform3D = st.transform_of(st.pieces[best])
	var side := 1.0 if (me - xf.origin).dot(xf.basis.z) >= 0.0 else -1.0
	var near_spot := xf.origin + xf.basis.z * side * .7
	if Vector2(me.x - near_spot.x, me.z - near_spot.z).length() < .8 and not climbing.has(b.id):
		climbing[b.id] = {"from": me, "to": xf.origin - xf.basis.z * side * .9 + Vector3.UP * .05, "t": 0.0, "len": 1.6, "arc": BuildScript.H + .3}
	return near_spot

## (bots.gd `_move`) a climb under way moves the bot itself: true while it does.
func move(b, p: Dictionary, delta: float) -> bool:
	var c: Dictionary = climbing.get(b.id, {})
	if c.is_empty(): return false
	c.t = float(c.t) + delta
	var k := clampf(float(c.t) / float(c.len), 0.0, 1.0)
	var from: Vector3 = c.from
	var to: Vector3 = c.to
	var pos := from.lerp(to, k)
	if c.has("arc"): pos.y = lerpf(from.y, to.y, k) + sin(k * PI) * float(c.arc)
	else: pos = Vector3(lerpf(from.x, to.x, smoothstep(.75, 1.0, k)), lerpf(from.y, to.y, smoothstep(0.0, .8, k)), lerpf(from.z, to.z, smoothstep(.75, 1.0, k)))
	b.body.global_position = pos
	b.body.velocity = Vector3.ZERO
	p.clip = "walk"
	if k >= 1.0:
		climbing.erase(b.id)
		b.path.clear()
		b.stuck = 0.0
	return true

func job_name(id: int) -> String:
	return str((jobs.get(id, {}) as Dictionary).get("kind", ""))
