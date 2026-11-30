extends RefCounted
## 0.72 (owner: "BLAZING FAST" on low and middle phones): fewer draws from meshes that are already finished.
##
## On a phone a draw is most of a frame's processor time (this PC on the phone renderer: ~12 us a draw, 55-70 % of
## every frame). InteriorColourBatch merges box kits before they become meshes; this merges plain static meshes after
## they are made: the canal settlement's kit and box batches (a mesh per material per 24 m, 83 materials from the
## bridge, most alike but for their colour), the town's and the house's material batches, the siege wall's.
##
## What is merged: direct children of `parent` that are MeshInstance3D with no script and no children of their own,
## shown, not skinned, whose name starts with one of `prefixes`. Each surface goes with the surfaces that have a
## material alike in everything but `albedo_color` (InteriorColourBatch.signature: never a glowing one, never one that
## already draws vertex colours), that are drawn alike (layers, shadow, distance range, GI, sorting) and have the same
## vertex layout, in the same CELL square: one mesh, the colour carried by its vertices (sRGB in, linear out, as the
## uniform was); a surface whose material is not like that (a shader's, a glowing one) only with surfaces of that very
## material. A surface alone in its group keeps its own material. What is drawn is the same, in fewer draws.
## `-- --no-mesh-merge` leaves everything as it was (A/B).

const CELL := 24.0
const USED := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_INDEX

## Returns [meshes merged away, surfaces before, draws after].
static func merge(parent: Node3D, prefixes: Array, label := "Merged") -> Array:
	if parent == null or "--no-mesh-merge" in OS.get_cmdline_user_args():
		return [0, 0, 0]
	var groups := {}
	var order: Array[String] = []
	var members: Array[MeshInstance3D] = []
	var before := 0
	for child in parent.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.get_script() != null or mi.get_child_count() > 0 or not mi.visible or mi.mesh == null:
			continue
		if mi.skin != null or (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0) or mi.transform.basis.determinant() <= 0.0:
			continue
		var wanted := prefixes.is_empty()
		for p: String in prefixes:
			if String(mi.name).begins_with(p): wanted = true
		if not wanted:
			continue
		var mesh := mi.mesh
		var ok := true
		var keys: Array[String] = []
		for s in mesh.get_surface_count():
			var mat := mi.material_override if mi.material_override != null else mi.get_active_material(s)
			var sig := InteriorColourBatch.signature(mat)
			# (Not alike but for the colour, a shader's or a glowing one: only with surfaces of that very material.)
			if sig == "" and mat != null: sig = "same:%d" % mat.get_instance_id()
			if sig == "" or (mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES):
				ok = false
				break
			var format := _format(mesh, s)
			var look := "%d|%d|%.2f|%.2f|%.2f|%d|%d|%.2f|%s" % [mi.layers, mi.cast_shadow, mi.visibility_range_begin, mi.visibility_range_end,
				mi.visibility_range_end_margin, mi.visibility_range_fade_mode, mi.gi_mode, mi.sorting_offset, str(mi.has_meta("no_range"))]
			var c := mi.transform * mesh.get_aabb().get_center()
			var cell := Vector2i(floori(c.x / CELL), floori(c.z / CELL))
			keys.append("%s#%s#%d#%s" % [sig, look, format, str(cell)])
		if not ok:
			continue
		members.append(mi)
		for s in keys.size():
			before += 1
			if not groups.has(keys[s]):
				groups[keys[s]] = []
				order.append(keys[s])
			(groups[keys[s]] as Array).append([mi, s])
	# Nothing gained where no group has two.
	var gain := 0
	for key: String in order: gain += (groups[key] as Array).size() - 1
	if gain == 0:
		return [0, before, before]
	# Every group's arrays first: if any comes out wrong, nothing is changed.
	var built := {}
	for key: String in order:
		var list: Array = groups[key]
		if list.size() == 1: continue
		var arrays := _merged_arrays(list, not key.begins_with("same:"))
		if arrays.is_empty():
			push_warning("mesh_merge: %s kept as it was (a group did not merge cleanly)" % parent.name)
			return [0, before, before]
		built[key] = arrays
	# A mesh whose surfaces are all alone in their groups stays as it is.
	var gone := {}
	for key: String in order:
		if (groups[key] as Array).size() > 1:
			for pair: Array in groups[key]: gone[pair[0]] = true
	var made := 0
	for key: String in order:
		var list: Array = groups[key]
		if list.size() == 1 and not gone.has(list[0][0]): continue
		var first: MeshInstance3D = list[0][0]
		var s0: int = list[0][1]
		var mat0 := first.material_override if first.material_override != null else first.get_active_material(s0)
		var out := MeshInstance3D.new()
		out.name = "%s %d" % [label, made]
		var am := ArrayMesh.new()
		if list.size() == 1:
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, first.mesh.surface_get_arrays(s0))
			out.transform = first.transform
			out.material_override = mat0
		else:
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, built[key])
			if key.begins_with("same:"): out.material_override = mat0
			else: out.material_override = InteriorColourBatch.merged_material(InteriorColourBatch.signature(mat0), mat0 as StandardMaterial3D)
		out.mesh = am
		out.layers = first.layers
		out.cast_shadow = first.cast_shadow
		out.visibility_range_begin = first.visibility_range_begin
		out.visibility_range_end = first.visibility_range_end
		out.visibility_range_end_margin = first.visibility_range_end_margin
		out.visibility_range_fade_mode = first.visibility_range_fade_mode
		out.gi_mode = first.gi_mode
		out.sorting_offset = first.sorting_offset
		if first.has_meta("no_range"): out.set_meta("no_range", true)
		parent.add_child(out)
		made += 1
	var kept := 0
	for mi in members:
		if not gone.has(mi):
			kept += mi.mesh.get_surface_count()
			continue
		parent.remove_child(mi)
		mi.queue_free()
	return [gone.size(), before, made + kept]

static func _format(mesh: Mesh, s: int) -> int:
	if mesh is ArrayMesh: return (mesh as ArrayMesh).surface_get_format(s) & USED
	# (A PrimitiveMesh: what its arrays hold.)
	var arrays := mesh.surface_get_arrays(s)
	var f := Mesh.ARRAY_FORMAT_VERTEX
	if arrays[Mesh.ARRAY_NORMAL] != null: f |= Mesh.ARRAY_FORMAT_NORMAL
	if arrays[Mesh.ARRAY_TANGENT] != null: f |= Mesh.ARRAY_FORMAT_TANGENT
	if arrays[Mesh.ARRAY_TEX_UV] != null: f |= Mesh.ARRAY_FORMAT_TEX_UV
	if arrays[Mesh.ARRAY_TEX_UV2] != null: f |= Mesh.ARRAY_FORMAT_TEX_UV2
	if arrays[Mesh.ARRAY_COLOR] != null: f |= Mesh.ARRAY_FORMAT_COLOR
	if arrays[Mesh.ARRAY_INDEX] != null: f |= Mesh.ARRAY_FORMAT_INDEX
	return f

## One surface from the list's [mesh instance, surface] pairs, in the parent's space, the colour of each one's
## material in its vertices. SurfaceTool does the copying (no per-vertex script work: phones build the world at
## start-up, with no cache); [] if its vertices do not come out as expected (the caller then changes nothing).
static func _merged_arrays(list: Array, recolour: bool) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := PackedColorArray()
	var part := PackedColorArray()
	for pair: Array in list:
		var mi: MeshInstance3D = pair[0]
		var s: int = pair[1]
		st.append_from(mi.mesh, s, mi.transform)
		if recolour:
			var mat := mi.material_override if mi.material_override != null else mi.get_active_material(s)
			var n: int = (mi.mesh as ArrayMesh).surface_get_array_len(s) if mi.mesh is ArrayMesh else (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			part.resize(n)
			part.fill((mat as StandardMaterial3D).albedo_color)
			cols.append_array(part)
	var arrays := st.commit_to_arrays()
	if arrays.size() <= Mesh.ARRAY_INDEX or (recolour and (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() != cols.size()):
		return []
	if recolour: arrays[Mesh.ARRAY_COLOR] = cols
	return arrays

## 0.72: every physics body under `root` (a loose prop, a door's leaf, a locked door): its own plain mesh parts merged
## per material, still its children (they move, tip and are carried with it exactly as before). Physics untouched.
## Run after a district's weathering pass (merged colour batches are not weathered). Returns [bodies, draws saved].
static func merge_bodies(root: Node) -> Array:
	var bodies := 0
	var saved := 0
	for node in root.find_children("*", "PhysicsBody3D", true, false):
		var r := merge(node as Node3D, [], "Part")
		if r[0] > 0:
			bodies += 1
			saved += int(r[1]) - int(r[2])
	return [bodies, saved]
