extends SceneTree
## 0.82: every weapon's iron sights found on its model and written to res://assets/models/guns/sights.json, which
## scripts/gun.gd reads for the line the eye comes down to. Headless:
##   godot --headless --path game --script res://tests/sight_measure.gd [-- --only=ar15,gtk44] [--dry]
##
## The model is made solid (its triangles) and looked at from behind along the bore with a grid of rays (half a
## millimetre apart, 24 mm across and 9 cm down from its top). A ray that passes the rear sight (through the notch
## or the aperture) and stops on something in the front part of the gun has found the front sight; the highest such
## ray with nothing above it is the front post's tip, and the sight line runs just over it, parallel to the bore.
## What the rays meet beside and under that line in the back part is the rear sight (its place along the gun).
## A gun with nothing in front to aim over (a bare rail) gets the highest point of its top instead, flagged "none".
##
## sights.json: id -> {"x", "y": the line across and up (the model's frame), "front": the front sight's place along
## the bore (model z), "rear": the rear sight's (null when there is none), "kind": "post" | "none"}.
## Hand settings live in res://assets/models/guns/sights_hand.json (same keys, plus "back": the eye moved back by so
## many metres) and win over what is measured.
const OUT := "res://assets/models/guns/sights.json"
const LAYER := 1 << 20
const STEP := .0005
const HALF_W := .03
const DEPTH := .12

var only: Array = []
var dry := false
## --pics=<dir>: a picture of each gun from behind (the rays: red where they stop in the front part, blue in the back
## part, the line in yellow) and from the side (its top, 1 px a millimetre, the line in yellow, the front and rear
## sights' places in red and blue).
var pics := ""
## --profile: the top along the gun printed for every gun asked for (TOP lines), not only those with nothing to aim over.
var profile := false

func _initialize() -> void: _run.call_deferred()

func _pictures(id: String, space: PhysicsDirectSpaceState3D, grid: Array, nx: int, ny: int, top: float, lo: Vector3, hi: Vector3,
		x0: float, y0: float, post_z: float, rear: float, front_from: float, along: Callable) -> void:
	var img := Image.create(nx, ny, false, Image.FORMAT_RGB8)
	for iy in ny:
		for ix in nx:
			var z: float = grid[iy][ix]
			var c := Color(.05, .05, .06)
			if not is_nan(z):
				var a: float = along.call(z)
				c = Color(.9, .25, .2).lerp(Color(1, .6, .5), clampf((a - front_from) * 2.0, 0, 1)) if a >= front_from else Color(.2, .35, .9).lerp(Color(.6, .7, 1), clampf(a * 2.0, 0, 1))
			img.set_pixel(ix, iy, c)
	var ly := int(round((top - y0) / STEP))
	var lx := int(round((x0 + HALF_W) / STEP))
	for ix in nx:
		if ix % 2 == 0 and ly >= 0 and ly < ny: img.set_pixel(ix, ly, Color(1, 1, 0))
	for iy in ny:
		if iy % 2 == 0 and lx >= 0 and lx < nx: img.set_pixel(lx, iy, Color(1, 1, 0))
	img.resize(nx * 6, ny * 6, Image.INTERPOLATE_NEAREST)
	img.save_png(pics.path_join(id + "-back.png"))
	# The side: rays across (along +X) over the top 10 cm, 1 mm apart.
	var mm := .001
	var w := int((hi.z - lo.z) / mm) + 1
	var h := int((hi.y + .005 - (y0 - .1)) / mm) + 1
	var side := Image.create(w, h, false, Image.FORMAT_RGB8)
	side.fill(Color(.05, .05, .06))
	for iz in w:
		var z := lo.z + iz * mm
		for iy in h:
			var y := hi.y + .005 - iy * mm
			var q := PhysicsRayQueryParameters3D.create(Vector3(-.2, y, z), Vector3(.2, y, z), LAYER)
			q.hit_back_faces = true
			if space.intersect_ray(q):
				side.set_pixel(iz, iy, Color(.55, .55, .58))
	var sy := int(round((hi.y + .005 - y0) / mm))
	for iz in w:
		if iz % 3 == 0 and sy >= 0 and sy < h: side.set_pixel(iz, sy, Color(1, 1, 0))
	for mark: Array in [[post_z, Color(1, .2, .2)], [rear, Color(.3, .5, 1)]]:
		if is_nan(float(mark[0])): continue
		var iz := int(round((float(mark[0]) - lo.z) / mm))
		for iy in h:
			if iz >= 0 and iz < w and iy % 2 == 0: side.set_pixel(iz, iy, mark[1])
	side.resize(w * 2, h * 2, Image.INTERPOLATE_NEAREST)
	side.save_png(pics.path_join(id + "-side.png"))

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
		if a == "--dry": dry = true
		if a.begins_with("--pics="): pics = a.trim_prefix("--pics=")
		if a == "--profile": profile = true
	if pics != "": DirAccess.make_dir_recursive_absolute(pics)
	var data := {}
	if FileAccess.file_exists(OUT):
		var old = JSON.parse_string(FileAccess.get_file_as_string(OUT))
		if old is Dictionary: data = old
	var world := Node3D.new()
	root.add_child(world)
	for id: String in InteriorArsenal.WEAPONS:
		if not only.is_empty() and not id in only: continue
		var packed := InteriorGunMounts.model_scene(id)
		if packed == null:
			print("SIGHTS %s: no model" % id)
			continue
		var cls := InteriorArsenal.class_of(id)
		var model := packed.instantiate() as Node3D
		world.add_child(model)
		var body := StaticBody3D.new()
		body.collision_layer = LAYER
		body.collision_mask = 0
		world.add_child(body)
		var lo := Vector3.INF
		var hi := -Vector3.INF
		# Glass (a see-through surface) is not solid to the rays: its panes are kept apart (a built-in sight's window).
		var panes: Array = []
		for c in model.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree(): continue
			var to_model := model.global_transform.affine_inverse() * mi.global_transform
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var uv = arr[Mesh.ARRAY_TEX_UV]
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				if idx.is_empty():
					for k in v.size(): idx.append(k)
				# See-through: a blended material whose colour (or its texture where the triangle samples it) is not opaque.
				var mat := mi.get_active_material(s) as BaseMaterial3D
				var blended := mat != null and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				var img: Image = null
				if blended and mat.albedo_texture != null and uv != null:
					img = mat.albedo_texture.get_image()
					if img != null and img.is_compressed(): img.decompress()
				var faces := PackedVector3Array()
				var glass := PackedVector3Array()
				for t in range(0, idx.size() - 2, 3):
					var tri := [to_model * v[idx[t]], to_model * v[idx[t + 1]], to_model * v[idx[t + 2]]]
					var see := false
					if blended:
						var a := mat.albedo_color.a
						if img != null:
							var cuv: Vector2 = ((uv[idx[t]] as Vector2) + (uv[idx[t + 1]] as Vector2) + (uv[idx[t + 2]] as Vector2)) / 3.0
							cuv = Vector2(fposmod(cuv.x, 1.0), fposmod(cuv.y, 1.0))
							a *= img.get_pixel(mini(int(cuv.x * img.get_width()), img.get_width() - 1), mini(int(cuv.y * img.get_height()), img.get_height() - 1)).a
						see = a < .9
					if see: glass.append_array(tri)
					else: faces.append_array(tri)
				if not glass.is_empty():
					var plo := Vector3.INF
					var phi := -Vector3.INF
					for p in glass:
						plo = plo.min(p)
						phi = phi.max(p)
					panes.append([plo, phi, "%s %d tris" % [str(mat.resource_name), glass.size() / 3]])
				if faces.is_empty(): continue
				var shape := ConcavePolygonShape3D.new()
				shape.backface_collision = true
				shape.set_faces(faces)
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
				for p in faces:
					lo = lo.min(p)
					hi = hi.max(p)
		for pane: Array in panes:
			print("GLASS %-14s %s .. %s  (%s)" % [id, str((pane[0] as Vector3).snapped(Vector3.ONE * .001)), str((pane[1] as Vector3).snapped(Vector3.ONE * .001)), pane[2]])
		for i in 3: await physics_frame
		var space := world.get_world_3d().direct_space_state
		# Forward along the bore: -Z for the long guns, +Z for the pistols (the Glock's frame).
		var fwd := 1.0 if cls == "pistol" else -1.0
		# The rays start where the eye is on the sights (what is behind it, the stock, is never seen): the rear sight's
		# socket and the stance's distance behind it (PROFILES ads_at), less the view's near plane.
		var ads: Vector3 = (InteriorArsenal.WEAPONS[id].get("stats", {}) as Dictionary).get("ads_at", InteriorGun.PROFILES[cls].ads_at)
		var socket_z := InteriorGun.PISTOL_REAR_SIGHT.z
		if cls != "pistol":
			var rs := model.find_child("rear_sight", true, false) as Node3D
			socket_z = (model.global_transform.affine_inverse() * rs.global_transform).origin.z if rs != null else .0
		var eye_z := socket_z + ads.z * fwd
		var gun_back := lo.z if fwd > 0.0 else hi.z
		var back_z := eye_z + fwd * .012
		if (gun_back - back_z) * fwd > 0.0: back_z = gun_back - fwd * .01
		var front_z := (hi.z if fwd > 0.0 else lo.z) + fwd * .05
		var length := absf(front_z - fwd * .05 - back_z)
		var rear_end := back_z
		# Where along the gun (0 at its back, 1 at its muzzle end) a hit is.
		var along := func(z: float) -> float: return (z - rear_end) * fwd / maxf(length, .01)
		var front_from := .55 if cls == "pistol" else .5
		var nx := int(round(HALF_W * 2.0 / STEP)) + 1
		var ny := int(round(DEPTH / STEP)) + 1
		var top := hi.y + .002
		# hit[iy][ix]: the hit's z, or NAN.
		var grid: Array = []
		for iy in ny:
			var y := top - iy * STEP
			var row := PackedFloat32Array()
			row.resize(nx)
			for ix in nx:
				var x := -HALF_W + ix * STEP
				var q := PhysicsRayQueryParameters3D.create(Vector3(x, y, back_z), Vector3(x, y, front_z), LAYER)
				q.hit_back_faces = true
				var hit := space.intersect_ray(q)
				row[ix] = (hit.position as Vector3).z if hit else NAN
			grid.append(row)
		# Tops: a hit with nothing right above it.
		var best := Vector2i(-1, -1)
		for reach_mm: float in [1.5, 4.0]:
			for iy in range(1, ny):
				for ix in nx:
					var x := -HALF_W + ix * STEP
					if absf(x) > reach_mm * .001 + 1e-6: continue
					var z: float = grid[iy][ix]
					if is_nan(z) or not is_nan(float(grid[iy - 1][ix])): continue
					if along.call(z) < front_from: continue
					if best.y < 0 or iy < best.y or (iy == best.y and absf(x) < absf(-HALF_W + best.x * STEP)):
						best = Vector2i(ix, iy)
			if best.y >= 0: break
		var kind := "post"
		if best.y < 0:
			# Nothing in front to aim over: the highest point of the top near the middle.
			kind = "none"
			for iy in range(1, ny):
				for ix in nx:
					var x := -HALF_W + ix * STEP
					if absf(x) > .004: continue
					if not is_nan(float(grid[iy][ix])) and is_nan(float(grid[iy - 1][ix])):
						best = Vector2i(ix, iy)
						break
				if best.y >= 0: break
		if best.y < 0:
			print("SIGHTS %s: nothing found" % id)
			model.queue_free()
			body.queue_free()
			continue
		# The post's middle: the run of front hits on that row round the chosen column.
		var row_best: PackedFloat32Array = grid[best.y]
		var a := best.x
		var b := best.x
		var post_z: float = row_best[best.x]
		while a > 0 and not is_nan(row_best[a - 1]) and absf(row_best[a - 1] - post_z) < .03: a -= 1
		while b < nx - 1 and not is_nan(row_best[b + 1]) and absf(row_best[b + 1] - post_z) < .03: b += 1
		var x0 := -HALF_W + (a + b) * .5 * STEP
		var y0 := top - best.y * STEP + STEP * .5
		# The rear sight: what the rays meet in the back part beside and just under the line (within 4 mm below it
		# and 9 mm to the sides), nearest the muzzle of those (the blade itself, not the receiver behind it).
		var rear := NAN
		var rear_n := 0
		var rears: Array = []
		for iy in range(best.y, mini(ny, best.y + 17)):
			for ix in nx:
				var x := -HALF_W + ix * STEP
				if absf(x - x0) > .009: continue
				var z: float = grid[iy][ix]
				if is_nan(z) or along.call(z) >= front_from: continue
				rears.append(z)
		if rears.size() >= 6:
			rears.sort()
			# The middle of the hits on the rear sight (they are all on one face).
			rear = float(rears[rears.size() / 2])
			rear_n = rears.size()
		# How much of the picture round the line is open above it (a quick sanity check for the log).
		var open_above := 0
		var counted := 0
		for iy in range(maxi(0, best.y - 20), best.y):
			for ix in nx:
				counted += 1
				if is_nan(float(grid[iy][ix])): open_above += 1
		if pics != "":
			_pictures(id, space, grid, nx, ny, top, lo, hi, x0, y0, post_z, rear, front_from, along)
		var entry := {"x": snappedf(x0, .0001), "y": snappedf(y0, .0001), "front": snappedf(post_z, .0001),
			"rear": null if is_nan(rear) else snappedf(rear, .0001), "kind": kind}
		# A built-in sight: glass on top of the gun, ahead of the eye, big enough to look through (not a light's lens
		# under the barrel, not a loose see-through part floating over the gun). The eye goes to its middle.
		for pane: Array in panes:
			var plo: Vector3 = pane[0]
			var phi: Vector3 = pane[1]
			var mid := (plo + phi) * .5
			if phi.x - plo.x < .012 or phi.y - plo.y < .01: continue
			if mid.y < hi.y - .05 or plo.y > hi.y + .005: continue
			if (mid.z - eye_z) * fwd < .05: continue
			entry.kind = "window"
			entry.x = snappedf(mid.x, .0001)
			entry.y = snappedf(mid.y, .0001)
			entry["window"] = [[snappedf(plo.x, .0001), snappedf(plo.y, .0001), snappedf(plo.z, .0001)], [snappedf(phi.x, .0001), snappedf(phi.y, .0001), snappedf(phi.z, .0001)]]
			print("WINDOW %-14s %s .. %s" % [id, str(plo.snapped(Vector3.ONE * .001)), str(phi.snapped(Vector3.ONE * .001))])
		# The top along the gun (every 5 mm, the highest solid within 4 mm of the middle) for a gun with nothing to aim
		# over: where sights can be added (sights_hand.json "parts").
		if kind == "none" or profile:
			var prof: Array = []
			var z := eye_z + fwd * .02
			while (z - (front_z - fwd * .05)) * fwd < 0.0:
				var best_y := -INF
				for xo in [-.003, 0.0, .003]:
					var q := PhysicsRayQueryParameters3D.create(Vector3(xo, top + .01, z), Vector3(xo, top - .2, z), LAYER)
					q.hit_back_faces = true
					var hit := space.intersect_ray(q)
					if hit: best_y = maxf(best_y, (hit.position as Vector3).y)
				prof.append("%+.3f:%s" % [z, "-" if best_y == -INF else "%.4f" % best_y])
				z += fwd * (.005 if profile else .01)
			print("TOP %-14s %s" % [id, " ".join(prof)])
		data[id] = entry
		entry["eye"] = snappedf(eye_z, .0001)
		print("SIGHTS %-14s %-4s eye z %+.3f line x %+.4f y %.4f  front z %+.3f (%.2f)  rear z %s (%d hits)  top %.4f  open above %.0f%%  width %.1f mm" % [
			id, kind, eye_z, x0, y0, post_z, along.call(post_z), "none" if is_nan(rear) else "%+.3f (%.2f)" % [rear, along.call(rear)], rear_n,
			hi.y, 100.0 * open_above / maxf(counted, 1), (b - a + 1) * STEP * 1000.0])
		model.queue_free()
		body.queue_free()
		await process_frame
	if not dry:
		var f := FileAccess.open(OUT, FileAccess.WRITE)
		f.store_string(JSON.stringify(data, "\t", true) + "\n")
		f.close()
		print("SIGHTS written ", ProjectSettings.globalize_path(OUT))
	quit()
