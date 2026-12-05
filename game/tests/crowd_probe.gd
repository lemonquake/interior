extends SceneTree
## 0.98 probe: what the infected's imported materials use, so the crowd shader draws them the same.
func _initialize() -> void:
	for v in ["tambay", "nanay", "lab_hazmat", "bumbero"]:
		var s := (load("res://assets/characters/zombies/z_%s.glb" % v) as PackedScene).instantiate()
		for m in s.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			print("MESH ", v, " ", mi.name, " parent ", mi.get_parent().name, " xform ", mi.transform, " surfaces ", mi.mesh.get_surface_count(), " lods? ", mi.mesh.get_class(), " shadow ", (mi.mesh as ArrayMesh).shadow_mesh != null, " cast ", mi.cast_shadow)
			for i in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
				if mat == null:
					print("  surf ", i, " ", mi.mesh.surface_get_material(i))
					continue
				print("  surf ", i, " ", mat.resource_name, " albedo ", mat.albedo_color, " tex ", mat.albedo_texture != null, " rough ", mat.roughness, " rtex ", mat.roughness_texture != null, " metal ", mat.metallic, " spec ", mat.metallic_specular,
					" normal ", mat.normal_enabled, " ", mat.normal_scale, " filter ", mat.texture_filter, " cull ", mat.cull_mode, " transp ", mat.transparency, " uv1 ", mat.uv1_scale, mat.uv1_offset, " shading ", mat.shading_mode, " diffuse ", mat.diffuse_mode, " spec_mode ", mat.specular_mode, " rim ", mat.rim_enabled, " ao ", mat.ao_enabled, " emission ", mat.emission_enabled, " vcolor ", mat.vertex_color_use_as_albedo, " fmt ", mi.mesh.surface_get_format(i))
		s.free()
	print("HAS get_shader_rid: ", ClassDB.class_has_method("Material", "get_shader_rid"), " ", ClassDB.class_has_method("BaseMaterial3D", "get_shader_rid"))
	quit()
