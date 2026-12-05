class_name SleepCosmetics
extends RefCounted
## 0.89: what a player wears for looks alone (the Sleepy Store's headwear and face pieces), put on a survivor's
## skeleton the way gear is (scripts/inventory/gear_dress.gd): each piece is a mesh skinned to the town skeleton in
## game/assets/characters/gear/gear_<id>.glb (tools/blender/human/build_gear.py), taken out of its scene and put under
## the Skeleton3D. They give no armour and never take a gear slot: a helmet picked up in a game covers the headwear.

const META := "cos_meshes"
static var _scenes := {}

static func path_of(id: String) -> String: return "res://assets/characters/gear/gear_%s.glb" % id

static func exists(id: String) -> bool: return id != "" and ResourceLoader.exists(path_of(id))

static func scene(id: String) -> PackedScene:
	if _scenes.has(id): return _scenes[id]
	var packed: PackedScene = load(path_of(id)) as PackedScene if exists(id) else null
	_scenes[id] = packed
	return packed

## Puts `head` and `face` on (either may be ""). What was on before comes off first. Returns the meshes put on.
static func dress(skeleton: Skeleton3D, head: String, face: String) -> Array[GeometryInstance3D]:
	var made: Array[GeometryInstance3D] = []
	if skeleton == null: return made
	undress(skeleton)
	var bald := false
	for id: String in [head, face]:
		if id == "" or not exists(id): continue
		if InteriorGearDress.hides_hair(id): bald = true
		var packed := scene(id)
		if packed == null: continue
		var tmp := packed.instantiate()
		for mesh in tmp.find_children("*", "MeshInstance3D", true, false):
			var m := mesh as MeshInstance3D
			m.owner = null
			m.get_parent().remove_child(m)
			skeleton.add_child(m)
			m.name = "Cos_%s_%s" % [id, m.name]
			m.transform = Transform3D.IDENTITY
			if m.skin != null: m.skeleton = NodePath("..")
			m.set_meta("cos_id", id)
			made.append(m)
		tmp.free()
	_hair(skeleton, bald)
	skeleton.set_meta(META, made)
	return made

static func undress(skeleton: Skeleton3D) -> void:
	if skeleton == null: return
	for m in skeleton.get_meta(META, []):
		if is_instance_valid(m): (m as Node).queue_free()
	skeleton.set_meta(META, [])
	_hair(skeleton, false)

## The hair under a piece that covers it (a balaclava), and back when it comes off.
static func _hair(skeleton: Skeleton3D, bald: bool) -> void:
	for n in skeleton.get_children():
		if not n is MeshInstance3D or n.has_meta("gear_id") or n.has_meta("cos_id"): continue
		var nm := str(n.name)
		if not (nm.contains("Hair") or nm.contains("hair")): continue
		if bald:
			if not n.has_meta("cos_hid"): n.set_meta("cos_hid", (n as MeshInstance3D).visible)
			(n as MeshInstance3D).visible = false
		elif n.has_meta("cos_hid"):
			(n as MeshInstance3D).visible = bool(n.get_meta("cos_hid"))
			n.remove_meta("cos_hid")

## Every look piece's scene read now (behind a loading screen).
static func warm(ids: Array) -> void:
	for id in ids:
		if str(id) != "": scene(str(id))
