extends SceneTree
## 0.75: the survivors' rig and carried guns, printed (bone rests, axes, gun bounds): for scripts/coop/squad_pose.gd.
func _initialize() -> void:
	var scene := load("res://assets/characters/survivors/alex.glb") as PackedScene
	var model := scene.instantiate() as Node3D
	root.add_child(model)
	model.rotation.y = PI
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	print("bones ", sk.get_bone_count())
	for i in sk.get_bone_count():
		var g := sk.get_bone_global_rest(i)
		var p := sk.get_bone_parent(i)
		print("BONE %d %s parent %s head %s y-axis %s x-axis %s" % [i, sk.get_bone_name(i), sk.get_bone_name(p) if p >= 0 else "-", str(g.origin.snapped(Vector3.ONE * .001)), str(g.basis.y.normalized().snapped(Vector3.ONE * .01)), str(g.basis.x.normalized().snapped(Vector3.ONE * .01))])
	for path in ["RIFLE", "GLOCK"]:
		var ps: PackedScene = InteriorGun.RIFLE if path == "RIFLE" else InteriorGun.GLOCK
		var gun := ps.instantiate() as Node3D
		root.add_child(gun)
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
			var xf := gun.global_transform.affine_inverse() * mi.global_transform
			var b := xf * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		print("GUN %s aabb pos %s size %s" % [path, str(box.position.snapped(Vector3.ONE * .001)), str(box.size.snapped(Vector3.ONE * .001))])
		for n in gun.find_children("*", "Node3D", true, false):
			print("   node ", n.name, " ", (gun.global_transform.affine_inverse() * (n as Node3D).global_transform).origin.snapped(Vector3.ONE * .001))
	quit(0)
