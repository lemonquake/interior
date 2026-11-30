class_name InteriorModelKit
extends RefCounted
## Places downloaded GLB models (res://assets/models/, made by tools/blender/process_downloads.py)
## in builder scripts. Instances stay linked to their GLB: they carry the "keep_instance" meta,
## so editor/bake_room.gd keeps them as scene instances instead of flattening their meshes.
## Every model is pivoted on its bottom centre in metres; `anchor` places it by its bounds.

const ROOT := "res://assets/models/"
## Leaf and frond materials arrive as glTF BLEND; alpha scissor keeps them sorted and shadowed.
const FOLIAGE_HINTS := ["lea", "frond", "leef", "twi", "hair", "bra", "palm", "banana", "plant", "material.001", "lambert1"]

static var _cache: Dictionary = {}

static func scene(path: String) -> PackedScene:
	var _t := Time.get_ticks_usec()
	var _r = scene__timed(path)
	InteriorLoadClock.tally("model scene load", _t)
	return _r

static func scene__timed(path: String) -> PackedScene:
	var full := path if path.begins_with("res://") else ROOT + path + ".glb"
	if not _cache.has(full):
		_cache[full] = load(full)
	return _cache[full]

## Instances `path` under `parent`. `at` is where the anchor point of the (rotated, scaled) bounds
## lands: "bottom" = bottom centre, "back" = centre of the -Z face after rotation, "center".
static func place(parent: Node, path: String, at: Vector3, yaw_deg := 0.0, scale := 1.0, anchor := "bottom",
		tilt := Vector3.ZERO, label := "") -> Node3D:
	var node := scene(path).instantiate() as Node3D
	node.name = (label if label != "" else path.get_file().get_basename()).validate_node_name()
	node.set_meta("keep_instance", true)
	parent.add_child(node, true)
	var basis := Basis.from_euler(Vector3(deg_to_rad(tilt.x), deg_to_rad(yaw_deg), deg_to_rad(tilt.z))).scaled(Vector3.ONE * scale)
	node.transform = Transform3D(basis, Vector3.ZERO)
	var box := local_bounds(node)
	var box_in_parent := node.transform * box
	var offset := Vector3.ZERO
	match anchor:
		"bottom":
			offset = Vector3(box_in_parent.get_center().x, box_in_parent.position.y, box_in_parent.get_center().z)
		"back":
			offset = Vector3(box_in_parent.get_center().x, box_in_parent.get_center().y, box_in_parent.position.z)
		"front":
			offset = Vector3(box_in_parent.get_center().x, box_in_parent.get_center().y, box_in_parent.end.z)
		"left":
			offset = Vector3(box_in_parent.position.x, box_in_parent.get_center().y, box_in_parent.get_center().z)
		"right":
			offset = Vector3(box_in_parent.end.x, box_in_parent.get_center().y, box_in_parent.get_center().z)
		"top":
			offset = Vector3(box_in_parent.get_center().x, box_in_parent.end.y, box_in_parent.get_center().z)
		"center":
			offset = box_in_parent.get_center()
		_:
			offset = Vector3.ZERO
	node.position = at - offset
	return node

## Union of every mesh AABB below `node`, in `node`'s own space.
static func local_bounds(node: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for mesh_instance in node.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh_instance as MeshInstance3D
		if mi.mesh == null:
			continue
		var relative := Transform3D.IDENTITY
		var walker: Node = mi
		while walker != node and walker != null:
			relative = (walker as Node3D).transform * relative if walker is Node3D else relative
			walker = walker.get_parent()
		var box := relative * mi.mesh.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result

## Bounds of `node` expressed in the space of `space` (an ancestor).
static func bounds_in(node: Node3D, space: Node3D) -> AABB:
	var relative := Transform3D.IDENTITY
	var walker: Node = node
	while walker != space and walker != null:
		if walker is Node3D:
			relative = (walker as Node3D).transform * relative
		walker = walker.get_parent()
	return relative * local_bounds(node)

## A static box collider around `node` (shrunk by `inset` on each side) as a sibling body.
static func add_box_collider(owner_body: StaticBody3D, node: Node3D, inset := Vector3.ZERO, label := "") -> CollisionShape3D:
	var box := bounds_in(node, owner_body)
	var shape := BoxShape3D.new()
	shape.size = (box.size - inset * 2.0).max(Vector3.ONE * .02)
	shape.margin = .002
	var collision := CollisionShape3D.new()
	collision.name = (label if label != "" else String(node.name) + " collider").validate_node_name()
	collision.shape = shape
	collision.position = box.get_center()
	owner_body.add_child(collision, true)
	return collision

## 0.71: a box collider fitted to a model as it stands (its own bounds, turned, tilted and scaled with it), in
## `owner_body` (any body in the same tree as the model, built or not). A model drawn solid stops a body where it is
## drawn: nothing of it walked through, no box's corner sticking out past a turned or tipped model. `inset` shrinks
## it on each side (a crate's rounded edges, a chair's splayed legs).
static func fit_box(owner_body: CollisionObject3D, node: Node3D, inset := 0.0) -> CollisionShape3D:
	var local := local_bounds(node)
	var rel := _up_to_top(owner_body).affine_inverse() * _up_to_top(node)
	var scale := rel.basis.get_scale()
	var shape := BoxShape3D.new()
	shape.size = (local.size * scale - Vector3.ONE * inset * 2.0).max(Vector3.ONE * .04)
	var collision := CollisionShape3D.new()
	collision.name = (String(node.name) + " fitted").validate_node_name()
	collision.shape = shape
	collision.transform = Transform3D(rel.basis.orthonormalized(), rel * local.get_center())
	owner_body.add_child(collision, true)
	return collision

## 0.76.0: boxes fitted to the parts of one model (its own space, before its scale: [lo, hi] each), where one box
## round all of it would stand in the air (a piano with its bench: one box over the bench, a wall of nothing).
static func fit_boxes(owner_body: CollisionObject3D, node: Node3D, boxes: Array) -> void:
	var rel := _up_to_top(owner_body).affine_inverse() * _up_to_top(node)
	var scale := rel.basis.get_scale()
	for b: Array in boxes:
		var box := AABB(b[0], (b[1] as Vector3) - (b[0] as Vector3))
		var shape := BoxShape3D.new()
		shape.size = (box.size * scale).max(Vector3.ONE * .04)
		var collision := CollisionShape3D.new()
		collision.name = (String(node.name) + " part").validate_node_name()
		collision.shape = shape
		collision.transform = Transform3D(rel.basis.orthonormalized(), rel * box.get_center())
		owner_body.add_child(collision, true)

## 0.71: models drawn solid that a body must not walk through (by file name). Where a builder places one it gets a
## box fitted to it (`fit_if_solid`), unless it lies lower than a step (MIN_SOLID). Soft or small things (bags,
## dolls, tools, bottles, plants; trees have trunk colliders of their own) are left as they are.
## (Not the plastic monobloc chairs: scattered at random across the mart's floor and in rows, solid they jammed the
## table puzzle and the aisles; light enough to push, they want the school's synced chairs, not a static box.)
const SOLID_PROPS := ["wooden_crate", "cardboard_box", "oil_drum", "old_tyre", "tricycle", "food_cart",
	"food_stall", "power_box", "aircon_unit", "tool_chest", "dining_chair", "propane_tank", "vintage_suitcase",
	"metal_rack", "frame_shelves", "bed_frame", "metal_stool", "wheelchair", "vintage_cabinet", "sofa", "rockingchair",
	"dining_table", "coffeetable", "rocking_horse", "drum_kit"]
const MIN_SOLID := .3
## Of those, the open frames (legs, spokes, bars): their box keeps bodies out but rounds go on through it and strike
## the drawn frame itself (`shot_proxy`), as 0.49 did for the jeepneys and carts.
const OPEN_PROPS := ["monobloc_chair", "tricycle", "food_cart", "food_stall", "metal_rack", "frame_shelves", "bed_frame",
	"metal_stool", "wheelchair", "rockingchair", "dining_table", "coffeetable", "rocking_horse", "drum_kit", "dining_chair"]

static func fit_if_solid(owner_body: CollisionObject3D, node: Node3D, path: String) -> CollisionShape3D:
	if node == null or owner_body == null: return null
	# (`-- --no-fit-props` leaves them as they were: A/B.)
	if "--no-fit-props" in OS.get_cmdline_user_args(): return null
	var file := path.get_file()
	for w: String in SOLID_PROPS:
		if not file.contains(w): continue
		var local := local_bounds(node)
		var rel := _up_to_top(owner_body).affine_inverse() * _up_to_top(node)
		var size := local.size * rel.basis.get_scale()
		var upright := Transform3D(rel.basis.orthonormalized(), Vector3.ZERO) * AABB(-size * .5, size)
		if upright.size.y < MIN_SOLID: return null
		var box := fit_box(owner_body, node, .02)
		for o: String in OPEN_PROPS:
			if file.contains(o):
				shot_proxy(box, node)
				break
		return box
	return null

## The node's transform up to the top of its tree (in the tree or not yet).
static func _up_to_top(n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var walker: Node = n
	while walker != null:
		if walker is Node3D: t = (walker as Node3D).transform * t
		walker = walker.get_parent()
	return t

## 0.49: the layer only rounds strike (InteriorGun.MASK has it; nothing walks on it or is stopped by it).
const SHOT_LAYER := 64
static var _shot_shapes := {}

## 0.49: a box collider round a model keeps people out of it, but it is not the model: a round through a jeepney's
## open side, between a cart's legs or a rack's shelves went on striking the box, an invisible wall. The box is
## marked "unseen" (rounds go on through it, InteriorSurfaces.unseen) and the model's own drawn triangles go on the
## shot layer, so a round strikes what is drawn and nothing else.
static func shot_proxy(box: CollisionShape3D, model: Node3D, surface := "metal") -> StaticBody3D:
	if box != null:
		box.set_meta("unseen", true)
	if model == null:
		return null
	# (0.71: a model given its proxy where it was placed keeps that one.)
	if model.has_node("Shot mesh"):
		var had := model.get_node("Shot mesh") as StaticBody3D
		had.set_meta("surface", surface)
		return had
	var body := StaticBody3D.new()
	body.name = "Shot mesh"
	body.collision_layer = SHOT_LAYER
	body.collision_mask = 0
	body.set_meta("surface", surface)
	model.add_child(body)
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var key := mi.mesh.get_rid().get_id()
		if not _shot_shapes.has(key):
			_shot_shapes[key] = mi.mesh.create_trimesh_shape()
		if _shot_shapes[key] == null:
			continue
		var c := CollisionShape3D.new()
		c.shape = _shot_shapes[key]
		var relative := Transform3D.IDENTITY
		var walker: Node = mi
		while walker != model and walker != null:
			if walker is Node3D:
				relative = (walker as Node3D).transform * relative
			walker = walker.get_parent()
		c.transform = relative
		body.add_child(c)
	return body

## Runtime: alpha-scissor foliage, put every model mesh on `layers`, and optionally fade by distance.
static func prepare_instance(node: Node, layers: int, visibility_end := 0.0, shadows := true, foliage := false) -> void:
	var _t := Time.get_ticks_usec()
	prepare_instance__timed(node, layers, visibility_end, shadows, foliage)
	InteriorLoadClock.tally("model prepare_instance", _t)

static func prepare_instance__timed(node: Node, layers: int, visibility_end := 0.0, shadows := true, foliage := false) -> void:
	for child in node.find_children("*", "GeometryInstance3D", true, false):
		var geometry := child as GeometryInstance3D
		geometry.layers = layers
		if visibility_end > 0.0:
			geometry.visibility_range_end = visibility_end
			geometry.visibility_range_end_margin = visibility_end * .1
			geometry.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if not shadows:
			geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if geometry is MeshInstance3D:
			var mesh := (geometry as MeshInstance3D).mesh
			if mesh != null:
				for i in mesh.get_surface_count():
					_fix_alpha(mesh.surface_get_material(i), foliage)

static func _fix_alpha(material: Material, foliage_model := false) -> void:
	var standard := material as BaseMaterial3D
	if standard == null or standard.has_meta("alpha_fixed"):
		return
	standard.set_meta("alpha_fixed", true)
	if foliage_model:
		# Leaves and fronds are single sheets: draw both sides, and honour alpha even when the
		# glTF material was exported opaque (its texture still carries the leaf cut-outs).
		standard.cull_mode = BaseMaterial3D.CULL_DISABLED
		if standard.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and standard.albedo_texture != null:
			var image := standard.albedo_texture.get_image()
			if image != null:
				if image.is_compressed():
					image.decompress()
				if image.detect_alpha() != Image.ALPHA_NONE:
					standard.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					standard.alpha_scissor_threshold = .45
					standard.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	if standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
		var name := standard.resource_name.to_lower()
		var foliage := false
		for hint: String in FOLIAGE_HINTS:
			if name.contains(hint):
				foliage = true
		if foliage or standard.albedo_texture != null:
			standard.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			standard.alpha_scissor_threshold = .45
			standard.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
			standard.cull_mode = BaseMaterial3D.CULL_DISABLED
