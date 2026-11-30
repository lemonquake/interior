extends SceneTree
## 0.79: every weapon with every attachment that fits it (one per mount, the first that fits), on the weapons screen's
## own mounts (scripts/inventory/gun_mounts.gd), pictured from the side and from above-front, to see that each one sits
## on the gun and not in the air or inside it. Rendered:
##   godot --path game --script res://tests/gun_fit_sheet.gd -- --out=<dir>
## Also prints FIT <weapon> <mount> <attachment> gap <m>: how far the attachment's nearest point is from the gun's
## surface (more than 2 cm: floating; checked against the mesh's points).
var out := ""

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

func _points(root: Node3D, rel_to: Node3D) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree(): continue
		var t := rel_to.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var step := maxi(1, v.size() / 1500)
			for i in range(0, v.size(), step): pts.append(t * v[i])
	return pts

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out == "": out = ProjectSettings.globalize_path("res://../work/v80/fit")
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.12, .12, .13)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.8, .8, .82)
	env.environment.ambient_light_energy = .9
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var floating: Array = []
	for id: String in InteriorArsenal.WEAPONS:
		var packed := InteriorGunMounts.model_scene(id)
		if packed == null: continue
		var holder := Node3D.new()
		world.add_child(holder)
		var model := packed.instantiate() as Node3D
		holder.add_child(model)
		var mounts := InteriorGunMounts.for_weapon(id, model)
		var gun_pts := _points(model, model)
		var fitted: Array = []
		for mount: String in InteriorItems.mounts_of(id):
			for att: String in InteriorItems.ATTACHMENTS:
				if str(InteriorItems.ATTACHMENTS[att].mount) != mount or not InteriorItems.fits(att, id): continue
				var t = InteriorGunMounts.mount_for(att, mounts)
				if t == null:
					print("FIT %s %s %s NO MOUNT POINT" % [id, mount, att])
					floating.append("%s %s: no mount point" % [id, att])
					break
				var node := InteriorGunMounts.attachment_model(att)
				model.add_child(node)
				node.transform = t
				await frames(1)
				var a_pts := _points(node, model)
				var gap := 1e9
				for p in a_pts:
					for q_i in range(0, gun_pts.size(), 3):
						gap = minf(gap, p.distance_to(gun_pts[q_i]))
					if gap < .004: break
				print("FIT %s %s %s gap %.3f m" % [id, mount, att, gap])
				if gap > .02: floating.append("%s %s: %.3f m" % [id, att, gap])
				fitted.append(att)
				break
		# Framed on the gun's box.
		var box := AABB()
		var first := true
		for p in _points(model, model):
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else: box = box.expand(p)
		var c := model.global_transform * box.get_center()
		var span := maxf(box.size.z, box.size.y * 2.0) * 1.15
		cam.size = span
		cam.global_position = c + Vector3(1.5, 0, 0)
		cam.look_at(c, Vector3.UP)
		await frames(3)
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(out.path_join("%s_side.png" % id))
		cam.global_position = c + Vector3(1.0, .9, .6)
		cam.look_at(c, Vector3.UP)
		await frames(3)
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(out.path_join("%s_top.png" % id))
		print("FIT_SHOT %s %s" % [id, str(fitted)])
		holder.queue_free()
		await frames(2)
	print("INTERIOR_GUN_FIT %s %d floating: %s" % ["ok" if floating.is_empty() else "CHECK", floating.size(), str(floating)])
	quit(0)
