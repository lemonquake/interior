extends RefCounted
## Survive the Night (0.95): solids made from what is drawn. The forest's trees stood on a cylinder of one radius a
## kind at the model's origin (0.85), where a leafy tree's or a palm's trunk is drawn half a metre to a side of it, a
## canopy tree's root flare past it, a bamboo clump's culms round it; the fallen logs, the rock sets and the roots had
## nothing, the boulders and stumps a box round their bounds (corners in the air, sides walked into). Now each is the
## convex hull of its own drawn points (a tree's trunk in a band or two up to where its crown starts, a clump's culms,
## a log in lengths along it, a rock set rock by rock), kept to the points farthest along 82 directions: at most 2%
## inside the drawn shape. Made once a model (its own space, behind the loading screen) and kept for the run.
## tests/survive_tree_scan.gd measures the result against what is drawn.

const AZIMUTHS := 16
const TILTS := [-60.0, -30.0, 0.0, 30.0, 60.0]

static var _dirs := PackedVector3Array()
static var _trunks := {}     # "model|lo|top" -> PackedVector3Array (its hull's points, its own space)
static var _culms := {}      # model -> PackedVector3Array (a bamboo clump's culms' triangles, three points each)
static var _parts := {}      # "mesh|how" -> Array of PackedVector3Array (each part's hull points, its own space)

static func directions() -> PackedVector3Array:
	if _dirs.is_empty():
		for e: float in TILTS:
			for i in AZIMUTHS:
				var a := TAU * i / AZIMUTHS
				_dirs.append(Vector3(cos(a) * cos(deg_to_rad(e)), sin(deg_to_rad(e)), sin(a) * cos(deg_to_rad(e))))
		_dirs.append(Vector3.UP)
		_dirs.append(Vector3.DOWN)
	return _dirs

## The hull of `points`: its corners (the engine's), kept to those farthest along each direction when there are many.
static func hull_points(points: PackedVector3Array) -> PackedVector3Array:
	if points.size() < 4: return points
	var am := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = points
	am.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arr)
	var shape := am.create_convex_shape(true, false)
	var corners: PackedVector3Array = shape.points if shape != null else points
	if corners.size() <= 48: return corners
	var out := PackedVector3Array()
	var taken := {}
	for d in directions():
		var best := -INF
		var at := -1
		for i in corners.size():
			var v := corners[i].dot(d)
			if v > best:
				best = v
				at = i
		if at >= 0 and not taken.has(at):
			taken[at] = true
			out.append(corners[at])
	return out

## Every triangle of `mesh`, three points each.
static func triangles(mesh: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx == null or (idx as PackedInt32Array).is_empty(): out.append_array(v)
		else:
			for i in (idx as PackedInt32Array): out.append(v[i])
	return out

## `mesh`'s points (each once: seams joined) and its connected parts: [the points, the part each is in, how many parts,
## the triangles (indices into the points, three each)].
static func _connected(mesh: Mesh) -> Array:
	var pos := PackedVector3Array()
	var tri := PackedInt32Array()
	var id_of := {}
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var remap := PackedInt32Array()
		remap.resize(v.size())
		for i in v.size():
			var k := Vector3i((v[i] * 512.0).round())
			var id: int = id_of.get(k, -1)
			if id < 0:
				id = pos.size()
				id_of[k] = id
				pos.append(v[i])
			remap[i] = id
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx == null or (idx as PackedInt32Array).is_empty():
			for i in v.size(): tri.append(remap[i])
		else:
			for i in (idx as PackedInt32Array): tri.append(remap[i])
	var up := PackedInt32Array()
	up.resize(pos.size())
	for i in up.size(): up[i] = i
	for t in range(0, tri.size(), 3):
		var a := tri[t]
		while up[a] != a: a = up[a]
		for k in [1, 2]:
			var b := tri[t + k]
			while up[b] != b:
				up[b] = up[up[b]]
				b = up[b]
			if a != b: up[b] = a
	var part_of := PackedInt32Array()
	part_of.resize(pos.size())
	var slot := {}
	for i in pos.size():
		var r := _root(up, i)
		var n: int = slot.get(r, -1)
		if n < 0:
			n = slot.size()
			slot[r] = n
		part_of[i] = n
	return [pos, part_of, slot.size(), tri]

## Each part's points (`_connected`'s), a PackedVector3Array a part.
static func _groups(con: Array) -> Array:
	var pos: PackedVector3Array = con[0]
	var part_of: PackedInt32Array = con[1]
	var n: int = con[2]
	var count := PackedInt32Array()
	count.resize(n)
	count.fill(0)
	for i in part_of.size(): count[part_of[i]] += 1
	var start := PackedInt32Array()
	start.resize(n + 1)
	start[0] = 0
	for k in n: start[k + 1] = start[k] + count[k]
	var fill := start.duplicate()
	var order := PackedInt32Array()
	order.resize(pos.size())
	for i in part_of.size():
		order[fill[part_of[i]]] = i
		fill[part_of[i]] += 1
	var out: Array = []
	for k in n:
		var pts := PackedVector3Array()
		pts.resize(count[k])
		for j in count[k]: pts[j] = pos[order[start[k] + j]]
		out.append(pts)
	return out

static func _root(up: PackedInt32Array, x: int) -> int:
	while up[x] != x:
		up[x] = up[up[x]]
		x = up[x]
	return x

## The points of triangles `tri` from height `lo` up to `top` (cut at both: where an edge crosses, the point on it).
static func cut_band(tri: PackedVector3Array, lo: float, top: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for t in range(0, tri.size(), 3):
		var a := tri[t]
		var b := tri[t + 1]
		var c := tri[t + 2]
		if minf(a.y, minf(b.y, c.y)) > top or maxf(a.y, maxf(b.y, c.y)) < lo: continue
		for e in 3:
			var p := tri[t + e]
			var q := tri[t + (e + 1) % 3]
			if p.y <= top and p.y >= lo: out.append(p)
			for h in [lo, top]:
				if (p.y - h) * (q.y - h) < 0.0: out.append(p.lerp(q, (h - p.y) / (q.y - p.y)))
	return out

## A bamboo clump's culms (`mesh`'s parts standing taller than 1.2, not its leaves): their triangles.
static func culms(model: String, mesh: Mesh) -> PackedVector3Array:
	if _culms.has(model): return _culms[model]
	var con := _connected(mesh)
	var pos: PackedVector3Array = con[0]
	var part_of: PackedInt32Array = con[1]
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	lo.resize(int(con[2]))
	hi.resize(int(con[2]))
	lo.fill(INF)
	hi.fill(-INF)
	for i in pos.size():
		lo[part_of[i]] = minf(lo[part_of[i]], pos[i].y)
		hi[part_of[i]] = maxf(hi[part_of[i]], pos[i].y)
	var out := PackedVector3Array()
	var tri: PackedInt32Array = con[3]
	for t in range(0, tri.size(), 3):
		var k := part_of[tri[t]]
		if hi[k] - lo[k] <= 1.2: continue
		out.append(pos[tri[t]])
		out.append(pos[tri[t + 1]])
		out.append(pos[tri[t + 2]])
	_culms[model] = out
	return out

## Tree model `model`'s trunk (`mesh`, its own space) from `lo` up to `top`: its hull's points. `only_culms`: a bamboo
## clump's culms, not its leaves.
static func trunk(model: String, mesh: Mesh, lo: float, top: float, only_culms: bool) -> PackedVector3Array:
	var key := "%s|%.2f|%.2f" % [model, lo, top]
	if _trunks.has(key): return _trunks[key]
	var tri := culms(model, mesh) if only_culms else triangles(mesh)
	var pts := hull_points(cut_band(tri, lo, top))
	_trunks[key] = pts
	return pts

## A prop's solid parts (`mesh`, its own space). `how`: "whole" (one hull: a boulder, a stump), "lengths" (one hull,
## in lengths along it: a log's bend) or "parts" (a hull a connected part, the smallest left out (moss, twigs: under
## 4% of the whole's size), a long one in lengths: a rock set rock by rock, roots). (Finding the parts is the costly
## one: tens of milliseconds a model.)
static func parts(mesh: Mesh, how := "parts") -> Array:
	var key := "%d|%s" % [mesh.get_instance_id(), how]
	if _parts.has(key): return _parts[key]
	var out := []
	var whole := mesh.get_aabb().size.length()
	var groups: Array = []
	if how == "parts": groups = _groups(_connected(mesh))
	else:
		var all := PackedVector3Array()
		for s in mesh.get_surface_count(): all.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		groups = [all]
	for pts: PackedVector3Array in groups:
		var box := AABB(pts[0], Vector3.ZERO)
		for p in pts: box = box.expand(p)
		if box.size.length() < whole * .04: continue
		var axis := 0 if box.size.x >= box.size.z else 2
		var span := box.size[axis]
		var thick := maxf(maxf(box.size.y, box.size[2 - axis]), span / 8.0)
		# (Lengths about as long as it is thick: a branch's stub widens only its own length's hull.)
		var n := clampi(int(round(span / thick)), 1, 12)
		if n == 1 or how == "whole":
			out.append(hull_points(pts))
			continue
		# (In lengths, each a quarter into the next: nothing between them open.)
		var step := span / n
		for k in n:
			var lo := box.position[axis] + step * (k - .25)
			var hi := box.position[axis] + step * (k + 1.25)
			var bin := PackedVector3Array()
			for p in pts:
				if p[axis] >= lo and p[axis] <= hi: bin.append(p)
			if bin.size() >= 4: out.append(hull_points(bin))
	_parts[key] = out
	return out

## Solids for a placed prop (`node`, its meshes as they stand) in `body` (a body at the world's origin, as the
## forest's is): a CollisionShape3D a part, named for the prop and set at its own origin.
static func fit(body: CollisionObject3D, node: Node3D, how := "parts", surface := "") -> int:
	var made := 0
	var body_inv := _to_top(body).affine_inverse()
	var at := body_inv * _to_top(node).origin
	for mi_n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_n as MeshInstance3D
		if mi.mesh == null: continue
		var rel := body_inv * _to_top(mi)
		for pts: PackedVector3Array in parts(mi.mesh, how):
			var moved := PackedVector3Array()
			moved.resize(pts.size())
			for i in pts.size(): moved[i] = rel * pts[i] - at
			var shape := ConvexPolygonShape3D.new()
			shape.points = moved
			var c := CollisionShape3D.new()
			c.name = (String(node.name) + " solid").validate_node_name()
			c.shape = shape
			c.position = at
			if surface != "": c.set_meta("surface", surface)
			body.add_child(c, true)
			made += 1
	return made

static func _to_top(n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var walker: Node = n
	while walker != null:
		if walker is Node3D: t = (walker as Node3D).transform * t
		walker = walker.get_parent()
	return t
