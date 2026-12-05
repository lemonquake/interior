extends SceneTree
## Diagnostic: what stands at a forest spot (scripts/coop/survive/forest.gd) for a seed: landmarks, solids near it.
##   godot --path game --script res://tests/_survive_stuck_probe.gd -- --seed=N --at=x,z [--at=x,z]
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var seed_v := 1
	var spots: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="): seed_v = int(a.trim_prefix("--seed="))
		elif a.begins_with("--at="):
			var d := a.trim_prefix("--at=").split(",")
			spots.append(Vector2(float(d[0]), float(d[1])))
	var f = load("res://scripts/coop/survive/forest.gd").new()
	root.add_child(f)
	f.setup(seed_v)
	f.build_core()
	for l: Dictionary in f.landmarks: print("PROBE landmark %s at %s r %.0f" % [l.name, str(l.at), float(l.r)])
	for i in 3: await physics_frame
	var space: PhysicsDirectSpaceState3D = f.get_world_3d().direct_space_state
	for at: Vector2 in spots:
		var w: Vector3 = f.to_world(at)
		print("PROBE spot %s ground %.2f trail %.1f" % [str(at), w.y - f.ORIGIN.y, f.trail_dist(at)])
		var q := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 3.0
		q.shape = sph
		q.collision_mask = 2 | 4
		q.transform = Transform3D(Basis.IDENTITY, w + Vector3.UP * 1.0)
		for hit in space.intersect_shape(q, 32):
			var c: Object = hit.collider
			var owner_shape = (c as CollisionObject3D).shape_owner_get_owner((c as CollisionObject3D).shape_find_owner(int(hit.shape)))
			var sh = owner_shape.shape if owner_shape is CollisionShape3D else null
			print("PROBE   hit %s shape %s at %s" % [c.name, sh.get_class() if sh != null else "?", str(((owner_shape as Node3D).global_position - f.ORIGIN).snapped(Vector3.ONE * .1)) if owner_shape is Node3D else "?"])
	quit()
