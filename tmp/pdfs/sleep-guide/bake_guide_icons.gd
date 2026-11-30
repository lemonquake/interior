extends SceneTree
## 0.78: the item pictures the bag, the slots and the weapons screen draw (A:/3rd Harmonik/interior/tmp/pdfs/sleep-guide/model-icons/<id>.png, 256 px,
## see-through): each piece of gear and each attachment rendered from its own model, the weapons too
## (weapon_<id>.png). An item with no model yet is skipped (its cell keeps the name). Rendered, not headless:
##   godot --path game --script res://tests/bake_item_icons.gd -- [--only=<id>,<id>] [--sheet=<abs png>]
const SIZE := 512
const OUT := "A:/3rd Harmonik/interior/tmp/pdfs/sleep-guide/model-icons"
var vp: SubViewport
var cam: Camera3D
var holder: Node3D

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var only := []
	var sheet_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(","))
		elif a.begins_with("--sheet="): sheet_path = a.trim_prefix("--sheet=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	vp = SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	InteriorInventoryUI._stage(vp, 0.0, true)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = .01
	cam.far = 20.0
	vp.add_child(cam)
	holder = Node3D.new()
	vp.add_child(holder)
	var ids := []
	for id: String in InteriorItems.GEAR: ids.append(id)
	ids.append(InteriorItems.BACKPACK)
	for id: String in InteriorItems.ATTACHMENTS: ids.append(id)
	var made := []
	for id: String in ids:
		if not only.is_empty() and not only.has(id): continue
		var path := InteriorItems.model_path(id)
		if not ResourceLoader.exists(path):
			print("ICON SKIP ", id, " (no model)")
			continue
		var model := (load(path) as PackedScene).instantiate() as Node3D
		var gear := InteriorItems.GEAR.has(id) or id == InteriorItems.BACKPACK
		# Gear from the front three-quarter (the pieces face +Z), attachments from the right, muzzle to the right.
		var look := Vector3(.55, .32, 1.0) if gear else Vector3(1.0, .42, -.38)
		await shoot(model, look, OUT.path_join(id + ".png"))
		made.append(id)
	for wid: String in InteriorArsenal.WEAPONS:
		var cls := InteriorArsenal.class_of(wid)
		if not only.is_empty() and not only.has("weapon_" + wid) and not only.has("weapons"): continue
		var scene := InteriorGunMounts.model_scene(wid)
		if scene == null: continue
		var w := scene.instantiate() as Node3D
		# Pistols are made the other way round (muzzle +Z).
		await shoot(w, Vector3(1.0, .25, .18) if cls == "pistol" else Vector3(1.0, .25, -.18), OUT.path_join("weapon_%s.png" % wid))
		made.append("weapon_" + wid)
	print("ICONS MADE ", made.size(), " ", made)
	if sheet_path != "": _sheet(made, sheet_path)
	quit(0)

func shoot(model: Node3D, look: Vector3, out_path: String) -> void:
	for c in holder.get_children(): c.queue_free()
	holder.add_child(model)
	await process_frame
	var dir := look.normalized()
	cam.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), Vector3.ZERO)
	# Fit: the model's box corners in the camera's frame.
	var inv := cam.global_transform.affine_inverse()
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	# From the mesh points themselves (a skinned piece's own box is not to be trusted), in its rest pose.
	# A jacket hangs its sleeves down for its picture (it is made in the T pose).
	var skel: Skeleton3D = null
	for n in model.find_children("*", "Skeleton3D", true, false): skel = n as Skeleton3D
	var posed := false
	if skel != null:
		for side in [["upper_arm.L", -1.0], ["upper_arm.R", 1.0]]:
			var b := skel.find_bone(side[0])
			if b < 0: continue
			var parent := skel.get_bone_parent(b)
			var pg := skel.get_bone_global_rest(parent).basis if parent >= 0 else Basis()
			var g := Basis(Vector3(0, 0, 1), side[1] * deg_to_rad(80.0)) * skel.get_bone_global_rest(b).basis
			skel.set_bone_pose_rotation(b, (pg.inverse() * g).get_rotation_quaternion())
			posed = true
		if posed:
			await process_frame
			await process_frame
	for v in model.find_children("*", "MeshInstance3D", true, false):
		var mi := v as MeshInstance3D
		if mi.mesh == null: continue
		var t := inv * mi.global_transform
		var mesh: Mesh = mi.bake_mesh_from_current_skeleton_pose() if posed and mi.skin != null else mi.mesh
		for si in mesh.get_surface_count():
			var vs: PackedVector3Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			for p0 in vs:
				var p := t * p0
				lo = lo.min(p)
				hi = hi.max(p)
	var centre := (lo + hi) * .5
	var ext := hi - lo
	print("ICON FIT ", out_path.get_file(), " ", ext)
	cam.size = maxf(ext.x, ext.y) * 1.12
	cam.global_transform.origin = cam.global_transform * Vector3(centre.x, centre.y, hi.z + 2.0)
	# Let the new camera reach the renderer before the picture is read (one frame late gave the last item's framing).
	for i in 3: await process_frame
	for i in 3: await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.save_png(ProjectSettings.globalize_path(out_path))
	print("ICON ", out_path)

func _sheet(ids: Array, path: String) -> void:
	var cols := 8
	var cell := 140
	var rows := ceili(ids.size() / float(cols))
	var img := Image.create(cols * cell, rows * cell, false, Image.FORMAT_RGBA8)
	img.fill(Color(.06, .055, .05))
	for i in ids.size():
		var src := Image.load_from_file(ProjectSettings.globalize_path(OUT.path_join(str(ids[i]) + ".png")))
		src.resize(cell - 8, cell - 8, Image.INTERPOLATE_LANCZOS)
		var at := Vector2i((i % cols) * cell + 4, (i / cols) * cell + 4)
		img.fill_rect(Rect2i(at, Vector2i(cell - 8, cell - 8)), Color(.1, .09, .085))
		img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), at)
	img.save_png(path)
	print("ICON SHEET ", path)

