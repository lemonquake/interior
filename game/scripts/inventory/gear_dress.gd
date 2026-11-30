class_name InteriorGearDress
extends RefCounted
## 0.78: the modular survivors. Every gear piece (game/assets/characters/gear/gear_<id>.glb, tools/blender/human/
## build_gear.py) is a mesh skinned to the town skeleton, as the modular hair is: it is taken out of its own scene
## and put under the character's Skeleton3D (the bones are matched by name), over whatever body and outfit is worn.
## The black backpack is always on. A head piece hides the hair under it.
##
## Used by the squad's figures (coop/figure.gd apply_gear), the inventory's character (inventory_ui.gd) and the lobby.

const META := "gear_meshes"
const GEAR_JSON := "res://assets/characters/gear/gear.json"

static var _scenes := {}
static var _facts := {}

## What build_gear.py says about each piece (hides_hair, bones...).
static func facts(id: String) -> Dictionary:
	if _facts.is_empty():
		_facts["_"] = true
		if FileAccess.file_exists(GEAR_JSON):
			var data = JSON.parse_string(FileAccess.get_file_as_string(GEAR_JSON))
			if data is Array:
				for e in data:
					if e is Dictionary: _facts[str(e.get("id", ""))] = e
			elif data is Dictionary:
				for k in data: _facts[str(k)] = data[k]
	return _facts.get(id, {})

static func hides_hair(id: String) -> bool:
	var f := facts(id)
	if f.has("hides_hair"): return bool(f.hides_hair)
	return InteriorItems.GEAR.has(id) and str(InteriorItems.GEAR[id].slot) == "head"

static func scene(id: String) -> PackedScene:
	if _scenes.has(id): return _scenes[id]
	var path := InteriorItems.model_path(id)
	var packed: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	_scenes[id] = packed
	return packed

## Every gear scene read now (behind a loading screen; a piece first read in play would stop that frame).
static func warm() -> void:
	for id: String in InteriorItems.GEAR: scene(id)
	scene(InteriorItems.BACKPACK)

## `ids`: the five slots' gear ids ("" for none). Returns the meshes it put on (the caller keeps them for its own
## level of detail). What was put on before is taken off first.
static func dress(skeleton: Skeleton3D, ids: Array, backpack := true, layers := 0) -> Array[GeometryInstance3D]:
	var made: Array[GeometryInstance3D] = []
	if skeleton == null: return made
	undress(skeleton)
	var want: Array = []
	for id in ids:
		if str(id) != "" and InteriorItems.GEAR.has(str(id)): want.append(str(id))
	if backpack: want.append(InteriorItems.BACKPACK)
	var bald := false
	for id: String in want:
		if hides_hair(id): bald = true
		var packed := scene(id)
		if packed == null: continue
		var tmp := packed.instantiate()
		for mesh in tmp.find_children("*", "MeshInstance3D", true, false):
			var m := mesh as MeshInstance3D
			var at := m.global_transform if m.is_inside_tree() else _to_root(m, tmp)
			m.owner = null
			m.get_parent().remove_child(m)
			skeleton.add_child(m)
			m.name = "Gear_%s_%s" % [id, m.name]
			if m.skin != null:
				m.transform = Transform3D.IDENTITY
				m.skeleton = NodePath("..")
			else:
				# A rigid piece with no skin: kept where it sat on the rig, on its bone if it says which.
				var bone := str(facts(id).get("bones", [""])[0]) if facts(id).has("bones") else ""
				var bi := skeleton.find_bone(bone) if bone != "" else -1
				if bi >= 0:
					var att := BoneAttachment3D.new()
					att.bone_name = bone
					skeleton.add_child(att)
					m.reparent(att, false)
					m.transform = skeleton.get_bone_global_rest(bi).affine_inverse() * at
					att.set_meta("gear_attach", true)
				else:
					m.transform = at
			if layers != 0: m.layers = layers
			m.set_meta("gear_id", id)
			made.append(m)
		tmp.free()
	_hair(skeleton, bald)
	var cut := 0.0
	for id: String in want: cut = maxf(cut, covers_below(id))
	_cover(skeleton, cut)
	skeleton.set_meta(META, made)
	return made

static func undress(skeleton: Skeleton3D) -> void:
	if skeleton == null: return
	var old: Array = skeleton.get_meta(META, [])
	for m in old:
		if is_instance_valid(m):
			var p: Node = m.get_parent()
			if p != null and p.has_meta("gear_attach"): p.queue_free()
			else: m.queue_free()
	skeleton.set_meta(META, [])
	_hair(skeleton, false)
	_cover(skeleton, 0.0)

## The hair (the default or a modular style) hidden under a head piece, shown again when it comes off.
static func _hair(skeleton: Skeleton3D, bald: bool) -> void:
	for n in skeleton.get_children():
		if not n is MeshInstance3D or n.has_meta("gear_id"): continue
		var nm := str(n.name)
		if nm.contains("Hair") or nm.contains("hair"):
			if bald:
				if not n.has_meta("gear_hid"):
					n.set_meta("gear_hid", (n as MeshInstance3D).visible)
				(n as MeshInstance3D).visible = false
			elif n.has_meta("gear_hid"):
				(n as MeshInstance3D).visible = bool(n.get_meta("gear_hid"))
				n.remove_meta("gear_hid")

## How high a boot's collar stands (m above the ground in the rig's rest pose); 0 for anything else.
static func covers_below(id: String) -> float:
	return float(facts(id).get("covers_below", 0.0))

## What a boot covers is hidden: every other skinned mesh on the rig (the body with its own shoes and trouser hems,
## trousers worn as gear) loses the triangles that lie wholly under the collar (less a little overlap) in the rest
## pose, so a boot can be the shape of a boot instead of a bucket round every shoe. A trimmed copy is made once per
## mesh and height and kept; taking the boots off puts the whole mesh back.
const COVER_OVERLAP := .018
static var _trimmed := {}
static var trim_ms := 0.0

static func _cover(skeleton: Skeleton3D, cut: float) -> void:
	for n in skeleton.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin == null: continue
		var gid := str(mi.get_meta("gear_id", ""))
		if gid != "" and (covers_below(gid) > 0.0 or gid == InteriorItems.BACKPACK): continue
		var whole: Mesh = mi.get_meta("gear_whole") if mi.has_meta("gear_whole") else mi.mesh
		if cut <= 0.0:
			if mi.has_meta("gear_whole"):
				mi.mesh = whole
				mi.remove_meta("gear_whole")
			continue
		if whole == null: continue
		var t := _trim(whole, mi.skin, skeleton, cut - COVER_OVERLAP)
		if t == null: continue
		if not mi.has_meta("gear_whole"): mi.set_meta("gear_whole", whole)
		mi.mesh = t

static func _trim(mesh: Mesh, skin: Skin, skeleton: Skeleton3D, below: float) -> Mesh:
	var key := "%d:%.3f" % [mesh.get_instance_id(), below]
	if _trimmed.has(key): return _trimmed[key]
	var am := mesh as ArrayMesh
	if am == null or skin.get_bind_count() == 0:
		_trimmed[key] = null
		return null
	var t0 := Time.get_ticks_usec()
	# The mesh's points into the rig's rest frame (through any bind: at rest they all agree).
	var bone := skin.get_bind_bone(0)
	if bone < 0: bone = skeleton.find_bone(str(skin.get_bind_name(0)))
	if bone < 0:
		_trimmed[key] = null
		return null
	var to_rest := skeleton.get_bone_global_rest(bone) * skin.get_bind_pose(0)
	var row := Vector4(to_rest.basis.x.y, to_rest.basis.y.y, to_rest.basis.z.y, to_rest.origin.y)
	var out := ArrayMesh.new()
	out.blend_shape_mode = am.blend_shape_mode
	for b in am.get_blend_shape_count(): out.add_blend_shape(am.get_blend_shape_name(b))
	var cut_any := false
	for si in am.get_surface_count():
		var arrays := am.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(verts.size())
			for i in verts.size(): idx[i] = i
		var inside := PackedByteArray()
		inside.resize(verts.size())
		for i in verts.size():
			var v := verts[i]
			inside[i] = 1 if row.x * v.x + row.y * v.y + row.z * v.z + row.w < below else 0
		var keep := PackedInt32Array()
		keep.resize(idx.size())
		var k := 0
		for i in range(0, idx.size() - 2, 3):
			var a := idx[i]
			var b := idx[i + 1]
			var c := idx[i + 2]
			if inside[a] == 1 and inside[b] == 1 and inside[c] == 1: continue
			keep[k] = a
			keep[k + 1] = b
			keep[k + 2] = c
			k += 3
		if k < idx.size(): cut_any = true
		if k == 0:
			keep.resize(3)
			keep[0] = 0
			keep[1] = 0
			keep[2] = 0
		else: keep.resize(k)
		arrays[Mesh.ARRAY_INDEX] = keep
		var flags := am.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(am.surface_get_primitive_type(si), arrays, am.surface_get_blend_shape_arrays(si), {}, flags)
		out.surface_set_material(si, am.surface_get_material(si))
		out.surface_set_name(si, am.surface_get_name(si))
	trim_ms = (Time.get_ticks_usec() - t0) / 1000.0
	var result: Mesh = out if cut_any else null
	_trimmed[key] = result
	return result

static func _to_root(n: Node3D, root: Node) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D: t = (p as Node3D).transform * t
		p = p.get_parent()
	return t
