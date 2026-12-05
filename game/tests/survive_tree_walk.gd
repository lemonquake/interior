extends "res://tests/survive_build.gd"
## Survive the Night (0.95): the player walked into the forest's trees on the keys (forest.gd's trunk solids,
## solid_shapes.gd), host alone, rendered by day for the pictures.
##   godot --path game --script res://tests/survive_tree_walk.gd -- --out=<dir> [--no-shots] [--seed=N]
## (`--seed`: the global random seed before the run starts, so a forest that failed can be walked again.)
## For each tree model (and a fallen log, a boulder and a stump), the nearest one to the clearing with room round it:
## the player set 2.5 m out from its drawn trunk, facing it, and walked in on Forward for two seconds, straight at it
## and at 30 degrees either side (sliding along it). How near the player's body (radius .24) comes to what is drawn of
## the trunk, anywhere from 12 cm over his feet to his head (his round bottom reaching less far out under 24 cm; what is
## lower: stood on, a stump's top, not in it), what is drawn cut every 20 cm up a trunk, every 5 cm up a prop: never
## inside it (CLEAR_MIN), and on a trunk (not a bamboo clump) stopped within GAP_MAX of it. A picture of each.
const CLEAR_MIN := -.06
const GAP_MAX := .3
const Solids := preload("res://scripts/coop/survive/solid_shapes.gd")

var f
var want_seed := -1

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a == "--no-shots": shots = false
		elif a.begins_with("--seed="): want_seed = int(a.trim_prefix("--seed="))
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.host()
	session.set_kind("survive")
	if want_seed >= 0: seed(want_seed)
	session.start_game()
	while not (session.active and session.mission != null and session.mission.get("forest") != null): await process_frame
	for i in 90: await physics_frame
	sv = session.mission
	st = sv.structures
	f = sv.forest
	session.harmless = true
	sv.night_len = 99999.0
	var wait := Time.get_ticks_msec() + 15000
	while session._chapter_screen != null and session._chapter_screen.visible and Time.get_ticks_msec() < wait: await process_frame
	if sv.hud != null: sv.hud.visible = false
	var done := {}
	for kind in ["canopy", "leafy", "palm", "bamboo"]:
		for m: String in f.KINDS[kind][0]:
			var t := _pick(m)
			if t.is_empty():
				print("SURVIVE TREE WALK %s: none with room round it" % m)
				continue
			await _walk_tree(m, t)
			done[m] = true
	for label in ["fallen_trunk", "boulder", "tree_stump"]:
		await _walk_prop(label)
	print("SURVIVE TREE WALK RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

## Tree model `m` nearest the clearing (in the play area) with no other tree within 3.5 m of it: its plan entry.
func _pick(m: String) -> Array:
	var all: Array = []
	for key in f._chunks:
		var plan = f._chunks[key].plan
		if plan == null: continue
		for kind in ["canopy", "leafy", "palm", "bamboo"]:
			for t: Array in plan[kind]: all.append(t)
	var best: Array = []
	var best_d := INF
	for t: Array in all:
		if str(t[0]) != m: continue
		var at: Vector3 = (t[1] as Transform3D).origin
		var d := Vector2(at.x - f.ORIGIN.x, at.z - f.ORIGIN.z).length()
		if d > f.PLAY_R - 20.0 or d >= best_d: continue
		var alone := true
		for o: Array in all:
			if o == t: continue
			if ((o[1] as Transform3D).origin - at).length() < 3.5 + (2.0 if str(o[0]).begins_with("bamboo") or m.begins_with("bamboo") else 0.0):
				alone = false
				break
		if alone:
			best = t
			best_d = d
	return best

## What is drawn of tree `t` from its foot to a head's height: points (world) round its cuts every 20 cm.
func _drawn_tree(t: Array) -> PackedVector3Array:
	var m := str(t[0])
	var xf: Transform3D = t[1]
	var s := float(t[2])
	var mesh: Mesh = f.meshes[m]
	var tri := Solids.culms(m, mesh) if m.begins_with("bamboo") else Solids.triangles(mesh)
	var out := PackedVector3Array()
	var y := .1
	while y <= 1.75:
		var hm := (y + .08) / s
		for p in _slice(tri, hm): out.append(xf * Vector3(p.x, hm, p.y))
		y += .2
	return out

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
		var n := maxi(1, int(ceil(u.distance_to(v) / .04)))
		for k in n + 1: pts.append(u.lerp(v, float(k) / n))
	return pts

func _walk_tree(m: String, t: Array) -> void:
	var drawn := _drawn_tree(t)
	await _walk(m, drawn, not m.begins_with("bamboo"))

## Prop `label` nearest the clearing (in the play area) with no tree standing within 1.5 m of what is drawn of it (a
## trunk beside a log stops the body short of the log).
func _walk_prop(label: String) -> void:
	var trees: Array = []
	for key in f._chunks:
		var plan = f._chunks[key].plan
		if plan == null: continue
		for kind in ["canopy", "leafy", "palm", "bamboo"]:
			for t: Array in plan[kind]: trees.append((t[1] as Transform3D).origin)
	var node: Node3D = null
	var best := INF
	for c in f.get_children():
		if not c is Node3D or not str(c.name).begins_with(label): continue
		var at := (c as Node3D).global_position
		var d := Vector2(at.x - f.ORIGIN.x, at.z - f.ORIGIN.z).length()
		if d >= best or d >= f.PLAY_R - 20.0: continue
		var box := AABB()
		var first := true
		for mi_n in c.find_children("*", "MeshInstance3D", true, false):
			var b := (mi_n as MeshInstance3D).global_transform * (mi_n as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		var room := Vector2(box.size.x, box.size.z).length() * .5 + 1.5
		var mid := box.get_center()
		var alone := true
		for t: Vector3 in trees:
			if Vector2(t.x - mid.x, t.z - mid.z).length() < room:
				alone = false
				break
		if alone:
			best = d
			node = c
	if node == null:
		print("SURVIVE TREE WALK %s: none" % label)
		return
	var tris := PackedVector3Array()
	var foot := INF
	for mi_n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_n as MeshInstance3D
		var xf := mi.global_transform
		for p in Solids.triangles(mi.mesh):
			var w := xf * p
			tris.append(w)
			foot = minf(foot, w.y)
	var ground: float = f.height_at(node.global_position)
	# (Every 5 cm: a log's low end is under 30 cm.)
	var drawn := PackedVector3Array()
	var y := maxf(ground, foot) + .05
	while y <= ground + 1.75:
		for q in _slice(tris, y): drawn.append(Vector3(q.x, y, q.y))
		y += .05
	await _walk(label, drawn, true)

## The player walked in on what `drawn` outlines, from the clearing's side, straight and at 30 degrees either side.
func _walk(label: String, drawn: PackedVector3Array, tight: bool) -> void:
	if drawn.size() < 3:
		print("SURVIVE TREE WALK %s: nothing drawn at a body's height" % label)
		return
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p in drawn:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	var c := (lo + hi) * .5
	var reach := 0.0
	for p in drawn: reach = maxf(reach, Vector2(p.x, p.z).distance_to(c))
	var from_clearing := (c - Vector2(f.ORIGIN.x, f.ORIGIN.z)).normalized()
	var worst := INF
	var stopped_at := 0.0
	for k in 3:
		var dir := from_clearing.rotated(deg_to_rad([0.0, 30.0, -30.0][k]))
		var start2 := c - dir * (reach + 2.5)
		var start := Vector3(start2.x, 0, start2.y)
		start.y = f.height_at(start) + .05
		stand(start, atan2(-dir.x, -dir.y))
		await frames(8)
		Input.action_press("forward")
		var closest := INF
		var p: InteriorPlayer = game.player
		var rose := 0.0
		var touch := ""
		for i in 120:
			await physics_frame
			var me := Vector2(p.global_position.x, p.global_position.z)
			rose = maxf(rose, p.global_position.y - start.y)
			for j in p.get_slide_collision_count():
				var hit := p.get_slide_collision(j)
				if hit.get_normal().y > .7: continue
				var at := hit.get_position()
				var shape_n = hit.get_collider_shape()
				var gap := INF
				for q in drawn: gap = minf(gap, Vector2(q.x, q.z).distance_to(Vector2(at.x, at.z)))
				var what := "?"
				if shape_n is CollisionShape3D:
					var cs := shape_n as CollisionShape3D
					what = "%s (%s, in %s, at %s)" % [cs.name, cs.shape.get_class() if cs.shape else "-", str(cs.get_parent().get_path()).get_file(), str(cs.global_position.snappedf(.01))]
				touch = "%s at %.2f m over the feet, %.2f m (flat) from the nearest drawn point" % [what, at.y - p.global_position.y, gap]
			# (The body is a capsule: under .24 m over its feet its round bottom reaches less far out.)
			var near := INF
			for q in drawn:
				var h := q.y - p.global_position.y
				if h <= .12: continue
				var r := .24 if h >= .24 else sqrt(.0576 - (.24 - h) * (.24 - h))
				near = minf(near, me.distance_to(Vector2(q.x, q.z)) - r)
			closest = minf(closest, near)
		Input.action_release("forward")
		await frames(4)
		var past := (Vector2(p.global_position.x, p.global_position.z) - c).dot(dir)
		print("SURVIVE TREE WALK %s way %d: closest %.2f, ended %.2f m along past its middle, rose %.2f m; last touched %s" % [label, k, closest, past, rose, touch])
		if k == 0:
			stopped_at = closest
			await shot("walk_" + label)
		worst = minf(worst, closest)
	print("SURVIVE TREE WALK %s: reach %.2f m; the body came within %.2f m of the drawn bark walking straight in, %.2f at the nearest of three ways" % [label, reach, stopped_at, worst])
	check(worst >= CLEAR_MIN, "%s: never inside what is drawn (%.2f m)" % [label, worst])
	if tight: check(stopped_at <= GAP_MAX, "%s: stopped at the bark, not short of it (%.2f m)" % [label, stopped_at])
