extends SceneTree
## 0.72 diagnostic: what the town's model instances are made of (why they would not instance).
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	var main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 60: await process_frame
	var models: Node = main.find_child("Models", true, false)
	print("PROBE models node: ", models, " children ", models.get_child_count() if models else -1)
	var seen := {}
	for c in models.get_children():
		var k := String(c.name).rstrip("0123456789_")
		if seen.has(k): continue
		seen[k] = true
		var parts := []
		var stack := [c]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			var s: Script = n.get_script()
			parts.append("%s(%s%s%s)" % [n.get_class(), "script " if s != null else "", "overlay " if n is GeometryInstance3D and (n as GeometryInstance3D).material_overlay != null else "", "metas:" + ",".join(n.get_meta_list())])
			for ch in n.get_children(): stack.append(ch)
		print("PROBE ", c.name, ": ", " ".join(parts.slice(0, 6)))
		if seen.size() > 14: break
	var keys := {}
	for c in models.get_children():
		for mi in c.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var k := "%s|mesh %d|range %.1f/%.1f|layers %d|shadow %d|gi %d" % [String(c.name).rstrip("0123456789_"), m.mesh.get_instance_id(), m.visibility_range_end, m.visibility_range_end_margin, m.layers, m.cast_shadow, m.gi_mode]
			keys[k] = int(keys.get(k, 0)) + 1
	for k in keys: print("PROBE key ", keys[k], " ", k)
	quit(0)
