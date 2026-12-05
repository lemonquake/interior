extends SceneTree
## Survive the Night (0.95): the forest's trees (and its fallen logs, rocks, stumps and roots) against what stops a body
## (the owner: "the player can sometimes get inside the tree because of its very thin collision"). The forest alone
## (forest.gd, or the PvP arena's: `--arena`), headless.
##   godot --headless --path game --script res://tests/survive_tree_scan.gd -- [--arena] [--seed=N] [--every=N] [--check]
##       [--forest=<another forest.gd to measure, e.g. the one before>]
## 1. Each tree model as forest.gd draws it (its own space): its trunk cut across every 10 cm (a bamboo clump: its
##    culms, not its leaves), the cut's middle and how far it reaches (SURVIVE TREE PROFILE).
## 2. Every tree in the play area (every `--every`-th): a body (a cylinder the player's width, from 10 cm over the
##    ground to his height) moved in on the trunk from 12 ways round it until its solid stops it. Where it should stop:
##    where it first meets what is drawn of the trunk anywhere up its height. `in`: how far past that it gets (the solid
##    too thin, off the trunk, too short or missing); `gap`: how far short of it it is stopped (an unseen wall). A tree
##    lets a body in when it gets IN_MAX in anywhere, walls it off when stopped GAP_MAX short.
## 3. The same for the forest's props (logs, rocks, stumps, roots; the hut is a building, left out), from 16 ways, on
##    five lines across each.
## Only the object's own solid counts (a tree's: its shapes at its foot; a prop's: named for it, as forest.gd names
## them), never the ground's height maps.
## Prints SURVIVE TREE SCAN lines per kind, per prop and the totals; `--check` fails when anything lets a body in.
const IN_MAX := .1
const GAP_MAX := .25
const BODY_R := .24
const FOOT := .1
const HEAD := 1.75
const Solids := preload("res://scripts/coop/survive/solid_shapes.gd")
const PROPS := ["boulder", "fallen_trunk", "dead_trunk_b", "rock_moss_set", "root_cluster", "tree_stump"]

var f
var arena := false
var seed_value := 226328
var every := 1
var do_check := false
var forest_path := ""
var _tris := {}        # model -> PackedVector3Array (three a triangle: its trunk's; a clump's culms)
var _cuts := {}        # "model:h" -> PackedVector2Array (points round the cut, 4 cm apart)
var _probe: CylinderShape3D
var _q: PhysicsShapeQueryParameters3D
var space: PhysicsDirectSpaceState3D
var queries := 0

func _initialize() -> void: run.call_deferred()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--arena": arena = true
		elif a.begins_with("--seed="): seed_value = int(a.trim_prefix("--seed="))
		elif a.begins_with("--every="): every = maxi(1, int(a.trim_prefix("--every=")))
		elif a == "--check": do_check = true
		elif a.begins_with("--forest="): forest_path = a.trim_prefix("--forest=")
	if forest_path == "": forest_path = "res://scripts/coop/survive/arena_forest.gd" if arena else "res://scripts/coop/survive/forest.gd"
	f = load(forest_path).new()
	root.add_child(f)
	f.setup(seed_value)
	var t0 := Time.get_ticks_usec()
	f.build_core()
	var shapes := 0
	var hulls := 0
	for c in f.find_children("*", "CollisionShape3D", true, false):
		if (c as CollisionShape3D).shape is HeightMapShape3D: continue
		shapes += 1
		if (c as CollisionShape3D).shape is ConvexPolygonShape3D: hulls += 1
	print("SURVIVE TREE SCAN forest built in %.0f ms (%s, seed %d): %d solid shapes but the ground, %d of them hulls" % [(Time.get_ticks_usec() - t0) / 1000.0, forest_path.get_file() + (" (arena)" if arena else ""), seed_value, shapes, hulls])
	for i in 3: await physics_frame
	space = f.get_world_3d().direct_space_state
	_probe = CylinderShape3D.new()
	_probe.radius = BODY_R
	_probe.height = HEAD - FOOT
	_q = PhysicsShapeQueryParameters3D.new()
	_q.shape = _probe
	_q.collision_mask = 2
	# 1. The models.
	for kind in ["canopy", "leafy", "palm", "bamboo"]:
		for m: String in f.KINDS[kind][0]: _profile(m, kind)
	# 2. The trees.
	var totals := {"trees": 0, "let_in": 0, "walled": 0}
	var by_model := {}
	var n := 0
	var t1 := Time.get_ticks_usec()
	for key in f._chunks:
		var plan = f._chunks[key].plan
		if plan == null: continue
		for kind in ["canopy", "leafy", "palm", "bamboo"]:
			for t: Array in plan[kind]:
				var xf: Transform3D = t[1]
				if Vector2(xf.origin.x - f.ORIGIN.x, xf.origin.z - f.ORIGIN.z).length() > f.BOUND_R - 2.0: continue
				n += 1
				if n % every != 0: continue
				var r := _tree(str(t[0]), xf, float(t[2]))
				if r.is_empty(): continue
				var k: Dictionary = by_model.get(t[0], {"trees": 0, "let_in": 0, "walled": 0, "in_max": 0.0, "gap_max": 0.0, "in_sum": 0.0, "gap_sum": 0.0, "worst": "", "missing": 0})
				k.trees += 1
				k.in_sum += float(r.in)
				k.gap_sum += float(r.gap)
				if bool(r.missing): k.missing += 1
				if float(r.in) > IN_MAX: k.let_in += 1
				if float(r.gap) > GAP_MAX: k.walled += 1
				if float(r.in) > float(k.in_max):
					k.in_max = float(r.in)
					k.worst = "%s %.2f m in at %s" % [str(t[0]), float(r.in), str((xf.origin - f.ORIGIN).snapped(Vector3.ONE * .1))]
				k.gap_max = maxf(float(k.gap_max), float(r.gap))
				by_model[t[0]] = k
	for m in by_model:
		var k: Dictionary = by_model[m]
		totals.trees += int(k.trees)
		totals.let_in += int(k.let_in)
		totals.walled += int(k.walled)
		print("SURVIVE TREE SCAN %-14s %4d trees: let in %4d (past the bark %.2f m on average, at most %.2f; no solid at all %d), walled %4d (short of the bark %.2f m on average, at most %.2f)%s" % [m, int(k.trees), int(k.let_in), float(k.in_sum) / maxf(1, int(k.trees)), float(k.in_max), int(k.missing), int(k.walled), float(k.gap_sum) / maxf(1, int(k.trees)), float(k.gap_max), ("  worst: " + str(k.worst)) if float(k.in_max) > IN_MAX else ""])
	print("SURVIVE TREE SCAN trees %d: %d let a body into the bark, %d wall it off short of the bark (%.1f s, %d queries)" % [int(totals.trees), int(totals.let_in), int(totals.walled), (Time.get_ticks_usec() - t1) / 1e6, queries])
	# 3. The props.
	var props := _props()
	print("SURVIVE TREE SCAN props %d: %d let a body in, %d wall it off" % [int(props.n), int(props.let_in), int(props.walled)])
	var ok: bool = int(totals.let_in) == 0 and int(props.let_in) == 0
	print("SURVIVE TREE SCAN RESULT %s" % ("clean" if ok else "problems"))
	quit(0 if ok or not do_check else 1)

# ---------------------------------------------------------------- the drawn shape

## Model `m`'s triangles that count as its trunk (a bamboo clump's culms only: its parts standing taller than 1.2).
func _trunk_tris(m: String) -> PackedVector3Array:
	if _tris.has(m): return _tris[m]
	var mesh: Mesh = f.meshes.get(m)
	var out := PackedVector3Array()
	if mesh != null:
		if m.begins_with("bamboo"):
			out = Solids.culms(m, mesh)
		else: out = Solids.triangles(mesh)
	_tris[m] = out
	return out

## Triangles `tri` cut across at height `h`: points round the cut, 4 cm apart (x, z).
static func _slice(tri: PackedVector3Array, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(0, tri.size(), 3):
		var a := tri[i]
		var b := tri[i + 1]
		var c := tri[i + 2]
		if minf(a.y, minf(b.y, c.y)) > h or maxf(a.y, maxf(b.y, c.y)) < h: continue
		var ends: Array = []
		for e in [[a, b], [b, c], [c, a]]:
			var p: Vector3 = e[0]
			var q: Vector3 = e[1]
			if (p.y - h) * (q.y - h) > 0.0 or is_equal_approx(p.y, q.y): continue
			var x := p.lerp(q, (h - p.y) / (q.y - p.y))
			ends.append(Vector2(x.x, x.z))
		if ends.size() < 2: continue
		var u: Vector2 = ends[0]
		var v: Vector2 = ends[1]
		var steps := maxi(1, int(ceil(u.distance_to(v) / .04)))
		for s in steps + 1: pts.append(u.lerp(v, float(s) / steps))
	return pts

func _cut(m: String, h: float) -> PackedVector2Array:
	var key := "%s:%.2f" % [m, h]
	if not _cuts.has(key): _cuts[key] = _slice(_trunk_tris(m), h)
	return _cuts[key]

static func _mid(pts: PackedVector2Array) -> Vector2:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	return (lo + hi) * .5

static func _reach(pts: PackedVector2Array, c: Vector2) -> float:
	var r := 0.0
	for p in pts: r = maxf(r, p.distance_to(c))
	return r

func _profile(m: String, kind: String) -> void:
	var line := ""
	for k in 45:
		var h := k * .1
		var pts := _cut(m, h)
		if pts.size() < 3: continue
		var c := _mid(pts)
		line += "  %.1f:(%.2f,%.2f)r%.2f" % [h, c.x, c.y, _reach(pts, c)]
	var top = f.get("TRUNK_TOP")
	print("SURVIVE TREE PROFILE %s (%s; its solid: %s)%s" % [m, kind, ("hulls to %s" % str(top[m])) if top is Dictionary and (top as Dictionary).has(m) else ("cylinder r %.2f at the origin" % float(f.KINDS[kind][1])), line])

# ---------------------------------------------------------------- the body

## Tree `m` drawn at `xf` (size `s`): {in, gap, missing}.
func _tree(m: String, xf: Transform3D, s: float) -> Dictionary:
	var ground: float = xf.origin.y + .08
	var drawn := PackedVector2Array()
	var foot := PackedVector2Array()
	var y := ground + FOOT
	while y <= ground + HEAD + .001:
		var hm := snappedf((y - xf.origin.y) / s, .01)
		for p in _cut(m, hm):
			var w: Vector3 = xf * Vector3(p.x, hm, p.y)
			drawn.append(Vector2(w.x, w.z))
			if y < ground + FOOT + .05: foot.append(Vector2(w.x, w.z))
		y += .1
	if drawn.size() < 3: return {}
	var c := _mid(foot if foot.size() >= 3 else drawn)
	var origin := Vector2(xf.origin.x, xf.origin.z)
	var own := func(node: Node3D) -> bool: return Vector2(node.global_position.x, node.global_position.z).distance_to(origin) < .05
	var most_in := 0.0
	var most_gap := 0.0
	var missing := false
	for i in 12:
		var a := TAU * i / 12
		var r := _line(drawn, c, Vector2(cos(a), sin(a)), ground, own)
		if r.is_empty(): continue
		most_in = maxf(most_in, float(r.in))
		most_gap = maxf(most_gap, float(r.gap))
		missing = missing or bool(r.missing)
	return {"in": most_in, "gap": most_gap, "missing": missing}

## The body moved in on `drawn` (points, world x, z) from far out along `d` through `c`: {in, gap, missing}, or {}
## when nothing drawn is on that line.
func _line(drawn: PackedVector2Array, c: Vector2, d: Vector2, ground: float, own: Callable) -> Dictionary:
	# Where the body should stop: the first drawn point it would meet coming in (its centre that far out along d).
	var stop := -INF
	var far := 0.0
	for p in drawn:
		var v := p - c
		var along := v.dot(d)
		far = maxf(far, absf(along))
		var lat := absf(v.cross(d))
		if lat < BODY_R: stop = maxf(stop, along + sqrt(BODY_R * BODY_R - lat * lat))
	if stop == -INF: return {}
	var t_out := stop + 1.0
	# (Stopped already out there: a wall at least a metre short; where it ends.)
	if _blocked(c + d * t_out, ground, own):
		var t := t_out
		while t < stop + 3.0 and _blocked(c + d * t, ground, own): t += .1
		return {"in": 0.0, "gap": t - stop, "missing": false}
	var t_free := t_out
	var t_hit := INF
	var t := t_out - .15
	while t > -far - BODY_R - .3:
		if _blocked(c + d * t, ground, own):
			t_hit = t
			break
		t_free = t
		t -= .15
	if t_hit == INF: return {"in": stop + far + BODY_R, "gap": 0.0, "missing": true}
	for k in 5:
		var mid := (t_free + t_hit) * .5
		if _blocked(c + d * mid, ground, own): t_hit = mid
		else: t_free = mid
	var reached := (t_free + t_hit) * .5
	return {"in": maxf(0.0, stop - reached), "gap": maxf(0.0, reached - stop), "missing": false}

## Is the body at `p` (from FOOT over `ground` to HEAD) in a solid `own` says is the object's?
func _blocked(p: Vector2, ground: float, own: Callable) -> bool:
	queries += 1
	_q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, ground + (FOOT + HEAD) * .5, p.y))
	for hit: Dictionary in space.intersect_shape(_q, 16):
		var body := hit.collider as CollisionObject3D
		if body == null: continue
		var shape_node = body.shape_owner_get_owner(body.shape_find_owner(int(hit.shape)))
		if not shape_node is CollisionShape3D: continue
		var cs := shape_node as CollisionShape3D
		if cs.shape is HeightMapShape3D: continue
		if own.call(cs): return true
	return false

## The forest's props (its own models: logs, rocks, stumps, roots), cut every 10 cm up the body's height over their foot
## and walked in on from 16 ways, five lines across each.
func _props() -> Dictionary:
	var out := {"n": 0, "let_in": 0, "walled": 0}
	for node in f.get_children():
		if not node is Node3D: continue
		var label := str(node.name)
		var kind := ""
		for k: String in PROPS:
			if label.begins_with(k): kind = k
		if kind == "": continue
		var mis: Array = (node as Node3D).find_children("*", "MeshInstance3D", true, false)
		if mis.is_empty(): continue
		out.n += 1
		var box := AABB()
		var first := true
		var tris := PackedVector3Array()
		for mi_n in mis:
			var mi := mi_n as MeshInstance3D
			var xf := mi.global_transform
			for p in Solids.triangles(mi.mesh):
				var w := xf * p
				tris.append(w)
				if first:
					box = AABB(w, Vector3.ZERO)
					first = false
				else: box = box.expand(w)
		var ground := box.position.y
		var drawn := PackedVector2Array()
		var y := ground + FOOT
		while y <= minf(ground + HEAD, box.end.y) + .001:
			drawn.append_array(_slice(tris, y))
			y += .1
		if drawn.size() < 3: continue
		var c := _mid(drawn)
		# (Its shapes: named for it, by model_kit.gd's fit_box as by solid_shapes.gd.)
		var own := func(cs: Node3D) -> bool: return str(cs.name).begins_with(label + " ")
		var most_in := 0.0
		var most_gap := 0.0
		var lines := 0
		for i in 16:
			var a := TAU * i / 16
			var d := Vector2(cos(a), sin(a))
			var across := d.orthogonal()
			var half := 0.0
			for p in drawn: half = maxf(half, absf((p - c).dot(across)))
			for o in [-.6, -.3, 0.0, .3, .6]:
				var r := _line(drawn, c + across * half * o, d, ground, own)
				if r.is_empty(): continue
				lines += 1
				most_in = maxf(most_in, float(r.in))
				most_gap = maxf(most_gap, float(r.gap))
		# (The PvP arena's root clusters are walked through on purpose: arena_forest.gd makes them with no solid.)
		var open := arena and label.begins_with("root")
		var bad := most_in > IN_MAX and not open
		if bad: out.let_in += 1
		if most_gap > GAP_MAX: out.walled += 1
		print("SURVIVE TREE SCAN prop %-18s at %s: past what is drawn %.2f m, short of it %.2f m (%d lines)%s" % [label, str(((node as Node3D).global_position - f.ORIGIN).snapped(Vector3.ONE * .1)), most_in, most_gap, lines, "  LETS IN" if bad else ("  (walked through, as made)" if open else "")])
	return out
