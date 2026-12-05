extends SceneTree
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	for p in ["nature/island_tree_01","nature/island_tree_02","nature/tree_small_02","nature/jacaranda_tree","nature/palm_coconut_a","nature/palm_coconut_b","nature/shrub_02","nature/searsia_lucida","nature/banana_plant","nature/banana_small","fields/fern","fields/rock_moss_set","fields/boulder","fields/fallen_trunk","fields/dead_trunk_b","fields/tree_stump","fields/root_cluster","fields/bamboo_clump","fields/lantern","fields/bucket"]:
		var scene: PackedScene = load("res://assets/models/%s.glb" % p)
		if scene == null:
			print("MISSING ", p); continue
		var n: Node = scene.instantiate()
		var tris := 0
		var surfs := 0
		var meshes := 0
		var box := AABB()
		var first := true
		var stack: Array = [n]
		var lods := 0
		while not stack.is_empty():
			var c = stack.pop_back()
			if c is MeshInstance3D and c.mesh != null:
				meshes += 1
				var m: Mesh = c.mesh
				for s in m.get_surface_count():
					surfs += 1
					var arr := m.surface_get_arrays(s)
					var idx = arr[Mesh.ARRAY_INDEX]
					tris += (idx.size() / 3) if idx != null else (arr[Mesh.ARRAY_VERTEX].size() / 3)
					if m is ArrayMesh: lods = max(lods, 0)
				var t: Transform3D = Transform3D.IDENTITY
				var p2 = c
				while p2 != null and p2 is Node3D:
					t = (p2 as Node3D).transform * t
					p2 = p2.get_parent()
				var b: AABB = t * m.get_aabb()
				box = b if first else box.merge(b)
				first = false
			for k in c.get_children(): stack.append(k)
		print("MESH %s meshes=%d surfaces=%d tris=%d box=%s" % [p, meshes, surfs, tris, box])
		n.free()
	quit()
