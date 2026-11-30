extends SceneTree
## 0.76: the drawn boxes (AABB in their own frame) of models, to fit colliders: godot --headless --script res://tests/v76_model_boxes.gd -- path,path
func _initialize() -> void:
	var paths: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--paths="): paths = Array(a.trim_prefix("--paths=").split(",", false))
	for p: String in paths:
		var ps: PackedScene = load(p)
		if ps == null:
			print("BOX ", p, " missing")
			continue
		var n: Node3D = ps.instantiate()
		root.add_child(n)
		var ab := AABB()
		var first := true
		for g in n.find_children("*", "MeshInstance3D", true, false):
			var mi := g as MeshInstance3D
			var b: AABB = (n.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
			ab = b if first else ab.merge(b)
			first = false
		print("BOX %s pos %s size %s" % [p.get_file(), str(ab.position.snapped(Vector3.ONE * .01)), str(ab.size.snapped(Vector3.ONE * .01))])
		n.queue_free()
	quit(0)
