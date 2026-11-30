extends SceneTree
## 0.76: the box of a model's drawn faces past a plane (model frame): godot --headless --script res://tests/v76_model_slice.gd -- --path=res://x.glb --axis=0 --min=0.9
func _initialize() -> void:
	var path := ""
	var axis := 0
	var lo := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--path="): path = a.trim_prefix("--path=")
		elif a.begins_with("--axis="): axis = int(a.trim_prefix("--axis="))
		elif a.begins_with("--min="): lo = float(a.trim_prefix("--min="))
	var n: Node3D = (load(path) as PackedScene).instantiate()
	root.add_child(n)
	var ab := AABB()
	var first := true
	for g in n.find_children("*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		var xf: Transform3D = n.global_transform.affine_inverse() * mi.global_transform
		for v: Vector3 in mi.mesh.get_faces():
			var w: Vector3 = xf * v
			if w[axis] < lo: continue
			if first: ab = AABB(w, Vector3.ZERO)
			else: ab = ab.expand(w)
			first = false
	print("SLICE %s axis %d >= %.2f: pos %s size %s" % [path.get_file(), axis, lo, str(ab.position.snapped(Vector3.ONE * .01)), str(ab.size.snapped(Vector3.ONE * .01))])
	quit(0)
