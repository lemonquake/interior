extends SceneTree
## 1.01: gore that makes less (scripts/blood.gd: voices, splats and spots kept and used again) and the drops in C++
## (native/horde/src/gore.cpp) leave the same blood as before, to the bit. One seeded storm in the
## opening room run twice in one game, the old way (nothing kept, the drops in GDScript) and the new: three wounds a
## physics step, a part off every quarter second, bodies bleeding (and dripping onto their own spots) and pooling,
## wounds marked on moving parts, past every count (old marks put away and used again). Compared after each:
##   - every mark there (splats, spots, pools, wounds): where, how big, which picture, how it fades
##   - the counts every step (marks, spots, drops in the air)
##   - a voice used again draws on the random numbers as a new one does (the same next number after a volley)
## (Everything else in the game draws on the same random numbers, more or fewer a frame: so each step, and the blood's
## own frame and physics frame, start from a seed of their own, the same both times.)
##   - rendered: the drops as drawn (the MultiMesh's own buffer) every 10th step
##   godot --fixed-fps 60 --path game --script res://tests/gore_same.gd -- [--steps=360]
const HordeN := preload("res://scripts/horde_native.gd")
var main: Node
var blood: InteriorBlood
var steps := 360
var fails: Array = []
var checks := 0
var drawn := false
## Which of the new ways the second run takes: both (the game's), or `--new=pool` / `--new=native` alone.
var new_pool := true
var new_native := true

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--steps="): steps = int(a.trim_prefix("--steps="))
		if a == "--new=pool": new_native = false
		if a == "--new=native": new_pool = false
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	print("GORE_SAME %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok: fails.append(what)

static func _bits(values: Array) -> String:
	var f := PackedFloat32Array(values)
	return f.to_byte_array().hex_encode()

static func _xf(t: Transform3D) -> Array:
	return [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z]

## Every mark there now, each as one exact line; sorted (the order they hang in differs once marks are used again).
func _marks(holder: Node) -> Array:
	var out: Array = []
	var seen := {}
	var list: Array = get_nodes_in_group("blood_decals")
	for n in holder.find_children("*", "Decal", true, false): list.append(n)
	for n: Node in list:
		if seen.has(n) or not (n is Decal) or not (n as Decal).is_visible_in_tree() or n.is_queued_for_deletion(): continue
		seen[n] = true
		var d := n as Decal
		var tex := d.texture_albedo.get_instance_id() if d.texture_albedo != null else 0
		var nrm := d.texture_normal.get_instance_id() if d.texture_normal != null else 0
		out.append("%s %d %d %d %s" % [_bits(_xf(d.global_transform) + [d.size.x, d.size.y, d.size.z, d.distance_fade_begin, d.distance_fade_length, d.normal_fade, d.upper_fade, d.lower_fade, d.modulate.r, d.modulate.g, d.modulate.b, d.modulate.a, d.albedo_mix]), tex, nrm, d.cull_mask, str(d.distance_fade_enabled)])
	out.sort()
	return out

## Seeds the random numbers just before the blood's frame and physics frame (it runs first of all, the blood next).
class Reseed extends Node:
	var n := 0
	var pn := 0
	func _process(_d: float) -> void:
		n += 1
		seed(1000003 + n * 31)
	func _physics_process(_d: float) -> void:
		pn += 1
		seed(2000003 + pn * 37)

func run() -> void:
	root.size = Vector2i(1280, 720)
	drawn = DisplayServer.get_name() != "headless"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main._play()
	for i in 40: await process_frame
	blood = main.zombies.blood
	if not HordeN.gore_on or blood._gore == null:
		print("GORE_SAME FAIL: no native gore (game/bin/horde.gdextension; tools/build_native.py)")
		quit(1)
		return
	var native = blood._gore
	var cam: Camera3D = main.player.camera
	var eye := cam.global_position
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	blood.warm(eye + Vector3.DOWN * 40.0)
	for i in 20: await process_frame
	blood.process_priority = -1000
	blood.process_physics_priority = -1000
	# A voice used again (and a volley's bursts): the same random numbers drawn as the old way.
	var spot := eye + fwd * 2.5
	var after := []
	for way in [false, true]:
		InteriorBlood.pooled = way
		seed(77)
		blood._burst(spot, fwd, 1.3)
		blood._sound(spot, "flesh_1", -2.0)
		for i in 2: blood._burst(spot, -fwd, 2.0)
		after.append(randi())
		for i in 3: await process_frame
	check(after[0] == after[1], "a volley draws the same random numbers both ways (%d, %d)" % after)
	for i in 120: await process_frame
	var old := await _storm(false, null, eye, fwd)
	var now := await _storm(new_pool, native if new_native else null, eye, fwd)
	print("GORE_SAME old: %d marks, %d spots kept; new: %d marks" % [old.marks.size(), old.spots_made, now.marks.size()])
	check(old.marks.size() > 300 and old.spots_made > 200, "the storm left blood (%d marks, %d spots landed)" % [old.marks.size(), old.spots_made])
	if new_pool: check(int(now.spares) > 0, "marks were put away and used again (%d spare)" % int(now.spares))
	check(old.counts == now.counts, "the counts every step")
	if old.counts != now.counts:
		for i in mini(old.counts.size(), now.counts.size()):
			if old.counts[i] != now.counts[i]:
				print("  first differs at step %d: %s vs %s" % [i, str(old.counts[i]), str(now.counts[i])])
				break
	check(old.marks == now.marks, "every mark, to the bit (%d)" % old.marks.size())
	if old.marks != now.marks:
		var a: Array = old.marks.filter(func(x): return not now.marks.has(x))
		var b: Array = now.marks.filter(func(x): return not old.marks.has(x))
		print("  only before: %d, only now: %d; e.g. %s | %s" % [a.size(), b.size(), str(a.slice(0, 2)), str(b.slice(0, 2))])
	if drawn:
		check(old.drawn.size() > 10 and old.drawn == now.drawn, "the drops as drawn (%d looks)" % old.drawn.size())
	print("GORE_SAME %s: %d checks, %d failed" % ["PASS" if fails.is_empty() else "FAIL", checks, fails.size()])
	quit(0 if fails.is_empty() else 1)

## One storm, the old way (`pool` false, no native) or the new.
func _storm(pool: bool, native, eye: Vector3, fwd: Vector3) -> Dictionary:
	blood.clear()
	for i in 3: await process_frame
	InteriorBlood.pooled = pool
	blood._gore = native
	blood._budget = 0.0
	blood._queued.clear()
	var side := fwd.cross(Vector3.UP)
	var holder := Node3D.new()
	root.add_child(holder)
	var reseed := Reseed.new()
	reseed.process_priority = -1001
	reseed.process_physics_priority = -1001
	root.add_child(reseed)
	var parts: Array[Node3D] = []
	for i in 6:
		var b := Node3D.new()
		holder.add_child(b)
		b.global_position = eye + fwd * (2.2 + i * .3) + side * (i - 2.5) * .5 + Vector3.DOWN * .5
		parts.append(b)
	await physics_frame
	seed(1011)
	var counts: Array = []
	var looks: Array = []
	var landed := 0
	for step in steps + 150:
		await physics_frame
		seed(1011 + step * 7919)
		var k := step / 60.0
		for i in parts.size():
			parts[i].global_position = eye + fwd * (2.6 + sin(k * .7 + i) * .8) + side * cos(k * .5 + i * 1.3) * 1.6 + Vector3.DOWN * .5
		if step < steps:
			for w in 3:
				var at := eye + fwd * randf_range(1.8, 3.6) + side * randf_range(-1.4, 1.4) + Vector3.DOWN * randf_range(.1, .7)
				var dir := (fwd + Vector3(randf_range(-.3, .3), randf_range(-.25, .1), randf_range(-.3, .3))).normalized()
				blood.wound(null, null, at, dir, randf_range(28.0, 95.0), randf() < .2)
				var part := parts[randi() % parts.size()]
				blood.mark_wound(holder, part, part.global_position + Vector3.UP * .2, dir, 1)
			if step % 15 == 0:
				var at := eye + fwd * randf_range(2.0, 3.2) + side * randf_range(-1.0, 1.0) + Vector3.DOWN * .3
				blood.sever_burst(at, Vector3.UP, 1.2, randf() < .3)
			if step % 30 == 0:
				blood.pool(eye + fwd * randf_range(2.0, 3.5) + side * randf_range(-1.2, 1.2))
			if step % 45 == 0:
				blood.bleed(parts[randi() % parts.size()], Vector3.ZERO, Vector3.FORWARD, 14.0, 6.0, randf() < .5)
		counts.append([blood.count(), blood.spots(), blood.flying(), blood.bleeders()])
		if drawn and step % 10 == 5 and blood._fly_mesh.visible_instance_count > 0:
			var n := blood._fly_mesh.visible_instance_count
			var buf := RenderingServer.multimesh_get_buffer(blood._fly_mesh.get_rid())
			looks.append([n, buf.slice(0, n * 12).to_byte_array().hex_encode().md5_text()])
	for i in 2: await process_frame
	landed = blood._spots.size()
	reseed.queue_free()
	var out := {"marks": _marks(holder), "counts": counts, "drawn": looks, "spots_made": landed,
		"spares": blood._spare_splats.size() + blood._spare_spots.size()}
	holder.queue_free()
	return out
