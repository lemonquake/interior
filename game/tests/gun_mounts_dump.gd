extends SceneTree
## 0.78: every weapon's attachment mounts measured from its model (scripts/inventory/gun_mounts.gd measure) and
## written to res://assets/models/attachments/mounts.json, which the game reads instead of measuring in play.
## 0.79: and every attachment that fits each weapon seated on it ("_seats"): started 8 cm out along the way it goes
## on (items.gd `insert`), slid in with a physics shape cast (its parts' convex hulls against the gun's own triangles)
## until it touches; the difference from the measured mount is kept, so nothing floats off the gun or sinks into it.
##   godot --headless --path game --script res://tests/gun_mounts_dump.gd
const BACK := .08
const PAST := .05
const LAYER := 1 << 19

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := {}
	var seats := {}
	var world := Node3D.new()
	root.add_child(world)
	for id: String in InteriorArsenal.WEAPONS:
		var packed := InteriorGunMounts.model_scene(id)
		if packed == null:
			print("MOUNTS %s: no model" % id)
			continue
		var model := packed.instantiate() as Node3D
		var t0 := Time.get_ticks_usec()
		var m := InteriorGunMounts.measure(model, id)
		out[id] = InteriorGunMounts.to_json(m)
		var parts: Array = []
		for k: String in m: parts.append("%s %s" % [k, str((m[k] as Transform3D).origin.snapped(Vector3.ONE * .001))])
		print("MOUNTS %-14s %5.1f ms  %s" % [id, (Time.get_ticks_usec() - t0) / 1000.0, ", ".join(parts)])
		# The gun as something solid, where its model stands (the origin).
		world.add_child(model)
		var body := StaticBody3D.new()
		body.collision_layer = LAYER
		body.collision_mask = 0
		world.add_child(body)
		for c in model.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree(): continue
			var cs := CollisionShape3D.new()
			cs.shape = mi.mesh.create_trimesh_shape()
			body.add_child(cs)
			cs.global_transform = mi.global_transform
		for i in 3: await physics_frame
		var space := world.get_world_3d().direct_space_state
		var cls := InteriorArsenal.class_of(id)
		# 0.79: a shotgun's shell carrier goes on the receiver's left wall. The measured point (from the pistol grip's
		# height) was below the receiver on the pump guns and the carrier hung under them: found again with rays from
		# the left at the same place along the gun, the wall where the gun is widest, its middle.
		if cls == "shotgun" and m.has("side"):
			var st: Transform3D = m.side
			var hits: Array = []
			var y := st.origin.y - .06
			while y <= st.origin.y + .12:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-.3, y, st.origin.z), Vector3(.3, y, st.origin.z), LAYER))
				if hit: hits.append(hit.position)
				y += .004
			if not hits.is_empty():
				var wall := 0.0
				for h: Vector3 in hits: wall = minf(wall, h.x)
				var lo := INF
				var hi := -INF
				for h: Vector3 in hits:
					if h.x <= wall + .004:
						lo = minf(lo, h.y)
						hi = maxf(hi, h.y)
				var was := st.origin
				st.origin = Vector3(wall - .002, (lo + hi) * .5, st.origin.z)
				m.side = st
				out[id] = InteriorGunMounts.to_json(m)
				print("SIDE %-14s %s -> %s (the wall from %.3f to %.3f)" % [id, str(was.snapped(Vector3.ONE * .001)), str(st.origin.snapped(Vector3.ONE * .001)), lo, hi])
		var s := {}
		for att: String in InteriorItems.ATTACHMENTS:
			var spec: Dictionary = InteriorItems.ATTACHMENTS[att]
			if not cls in (spec.classes as Array): continue
			if str(spec.mount) in (InteriorItems.NO_MOUNT.get(InteriorArsenal.resolve(id), []) as Array): continue
			var t = InteriorGunMounts.mount_for(att, m)
			if t == null: continue
			var mount_t: Transform3D = t
			var way: Vector3 = spec.get("insert", Vector3.UP)
			var a_model := InteriorGunMounts.attachment_model(att)
			world.add_child(a_model)
			var best := 1.0
			var started_in := false
			for c in a_model.find_children("*", "MeshInstance3D", true, false):
				var mi := c as MeshInstance3D
				if mi.mesh == null: continue
				var hull := mi.mesh.create_convex_shape(true, true)
				if hull == null: continue
				var part_t := a_model.global_transform.affine_inverse() * mi.global_transform
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = hull
				q.collision_mask = LAYER
				q.transform = mount_t * Transform3D(Basis.IDENTITY, way * BACK) * part_t
				q.motion = mount_t.basis * (-way) * (BACK + PAST)
				var r := space.cast_motion(q)
				if r.size() >= 2:
					if float(r[0]) <= 0.0 and float(r[1]) <= 0.0: started_in = true
					best = minf(best, float(r[0]))
			a_model.queue_free()
			if started_in or best >= 1.0:
				print("SEAT %-14s %-14s left as measured (%s)" % [id, att, "already touching 8 cm out" if started_in else "touches nothing"])
				continue
			var travel := (BACK + PAST) * best
			var offset := way * (BACK - travel)
			# A magazine piece is made to go into the gun's own magazine a little: it is only ever brought in to close a
			# gap, never pushed out (that left the SCAR's extension 5 cm under its magazine).
			if str(spec.mount) == "mag" and BACK - travel > 0.0:
				print("SEAT %-14s %-14s left as measured (made to sit into the magazine)" % [id, att])
				continue
			print("SEAT %-14s %-14s %+.3f m along its way" % [id, att, BACK - travel])
			if offset.length() > .001: s[att] = [snappedf(offset.x, .0001), snappedf(offset.y, .0001), snappedf(offset.z, .0001)]
		if not s.is_empty(): seats[id] = s
		body.queue_free()
		model.queue_free()
		await process_frame
	out["_seats"] = seats
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/models/attachments"))
	var f := FileAccess.open(InteriorGunMounts.JSON_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	print("MOUNTS written %d weapons, %d with seats" % [out.size() - 1, seats.size()])
	quit(0)
