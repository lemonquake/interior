extends SceneTree
## 0.84: the survivor rig's hand and head frames and the face's extent (for the squad's sight lines).
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var fig = load("res://scripts/coop/figure.gd").new()
	root.add_child(fig)
	fig.setup("res://assets/characters/survivors/alex.glb", Vector3.ZERO, "Alex")
	await process_frame
	var sk: Skeleton3D = fig.skeleton
	for n in ["hand.R", "weapon.R", "hand.L", "weapon.L", "head", "neck", "chest", "foot.R", "hips"]:
		var g := sk.get_bone_global_rest(sk.find_bone(n))
		print("RIG_FRAME %s o=%s x=%s y=%s z=%s" % [n, g.origin, g.basis.x, g.basis.y, g.basis.z])
	# The face: vertices of the skinned meshes above the neck (bind pose = rest).
	var top := -1.0
	var front := -1.0
	var eye_band := []
	for m: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null: continue
		var xf := sk.global_transform.affine_inverse() * m.global_transform
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p := xf * v
				if p.y > 1.5:
					top = maxf(top, p.y)
					if absf(p.x) < .05: front = maxf(front, p.z)
		print("RIG_MESH ", m.name, " surfaces ", m.mesh.get_surface_count())
	print("RIG_FACE top=%.3f front(z, |x|<5cm)=%.3f" % [top, front])
	# The face's front at several heights (the eyes sit where the brow overhangs the sockets).
	for hy in [1.62, 1.65, 1.68, 1.70, 1.72, 1.75]:
		var f := -1.0
		for m: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
			if m.mesh == null: continue
			var xf := sk.global_transform.affine_inverse() * m.global_transform
			for s in m.mesh.get_surface_count():
				var verts: PackedVector3Array = m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				for v in verts:
					var p := xf * v
					if absf(p.y - hy) < .01 and absf(p.x + .032) < .015: f = maxf(f, p.z)
		print("RIG_FACE_AT y=%.2f front_z(x=-.032)=%.3f" % [hy, f])
	quit()
