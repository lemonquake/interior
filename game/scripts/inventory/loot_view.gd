extends RefCounted
## 0.78: a piece of gear or an attachment lying on the ground (mission.gd's drops, every peer). The piece's own model:
## an attachment as it is; a gear piece taken off its skeleton (drawn as it was made, on the rest pose), a helmet or a
## pair of boots standing, a jacket or trousers laid flat on its back. The pickup shine goes on after (mission).

static func lay(parent: Node3D, item: Dictionary, at: Vector3, yaw: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Loot"
	parent.add_child(holder)
	holder.position = at
	holder.rotation.y = yaw
	if item.is_empty(): return holder
	var id := str(item.id)
	var path := InteriorItems.model_path(id)
	var packed: PackedScene = InteriorGearDress.scene(id) if InteriorItems.is_gear(item) else (load(path) as PackedScene if ResourceLoader.exists(path) else null)
	var body := Node3D.new()
	holder.add_child(body)
	if packed == null:
		_bundle(body, InteriorItems.rarity_color(item))
		return holder
	var tmp := packed.instantiate()
	var meshes: Array = tmp.find_children("*", "MeshInstance3D", true, false)
	for mesh in meshes:
		var m := mesh as MeshInstance3D
		var t := _to_root(m, tmp)
		m.owner = null
		m.get_parent().remove_child(m)
		# Off the skeleton: drawn as it was made.
		m.skin = null
		m.skeleton = NodePath()
		body.add_child(m)
		m.transform = t
	tmp.free()
	var slot := InteriorItems.slot_of(item)
	if slot in ["body", "lower"]:
		body.rotation.x = -PI * .5
	var box := _box(body)
	if box.size != Vector3.ZERO:
		var centre := box.get_center()
		body.position -= Vector3(centre.x, box.position.y, centre.z)
	return holder

## No model yet: a small canvas bundle in the item's rarity colour.
static func _bundle(at: Node3D, tint: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(.32, .12, .22)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.09, .09, .1).lerp(tint, .18)
	mat.roughness = .9
	mesh.material_override = mat
	mesh.position.y = .06
	at.add_child(mesh)

## The box round everything under `n`, in `n`'s parent's frame.
static func _box(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "VisualInstance3D", true, false):
		var v := c as VisualInstance3D
		var t := n.transform * _to_root(v, n)
		var b := t * v.get_aabb()
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	return out

static func _to_root(n: Node3D, root: Node) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D: t = (p as Node3D).transform * t
		p = p.get_parent()
	return t
