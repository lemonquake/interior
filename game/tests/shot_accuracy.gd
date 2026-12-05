extends SceneTree
## 0.90: every weapon on its sights sends its round to what the sights show: the front post's tip (iron sights), the
## reticle (a red dot, a holographic sight, a built-in reflex window), the cross of a scope (the scope's own view).
## Measured with the round's real path (its drop and its slowing) against a wall on the sight line at 10, 50, 150 and
## 300 m, settled; on every round of a quick string (the sights still moving from the last kick); and straight after a
## fast swing (the weapon still hanging back). Spread is off (`spread_scale` 0): this is where the weapon points.
## Headless:
##   godot --headless --fixed-fps 60 --path game --script res://tests/shot_accuracy.gd [-- --only=ar15,glock17] [--out=<file>]
## Prints per weapon and sight:
##   ACC <id> <sight> d10 <mrad> d50 <mrad> d150 <mrad> d300 <mrad> string <worst mrad> swing <mrad> origin <m>
##     dN      the angle between where the sights showed and where the round struck, from the eye (milliradians:
##             1 mrad is 10 cm at 100 m)
##     origin  how far the round left from the drawn muzzle (where the flash is; on a scope, from under the scope)
## and ACC_FAIL for any settled error over 0.3 mrad within the weapon's reach (buckshot: 60 m), a string or swing error
## over 0.6 mrad.
var main
var gun: InteriorGun
var player: InteriorPlayer
var wall: StaticBody3D
var only: Array = []
var out := ""
var rows: Array = []
var fails: Array = []
const DISTANCES := [10.0, 50.0, 150.0, 300.0]
const PITCH := .35

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

func physics(n: int) -> void:
	for i in n: await physics_frame

## A direction (or a point) in the view model's frame, as the world's lens shows it: the same place on the screen.
func view_to_world(v: Vector3) -> Vector3:
	var cam := player.camera
	var k := tan(deg_to_rad(cam.fov) * .5) / tan(deg_to_rad(gun._view_camera.fov) * .5)
	var local := Vector3(v.x / -v.z * k, v.y / -v.z * k, -1.0).normalized()
	return (cam.global_basis * local).normalized()

func lens_nodes() -> Array:
	var found: Array = []
	if gun._rifle == null: return found
	for n in gun._rifle.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.is_visible_in_tree(): continue
		var hit := mi.material_override is ShaderMaterial and (mi.material_override as ShaderMaterial).shader == InteriorGun.LENS_SHADER
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var m := mi.get_surface_override_material(s)
				if m is ShaderMaterial and (m as ShaderMaterial).shader == InteriorGun.LENS_SHADER and int((m as ShaderMaterial).get_shader_parameter("style")) > 0:
					hit = true
		if hit: found.append(mi)
	return found

## Where the sights show, as a ray from the eye: [kind, direction].
func sight_ray() -> Array:
	var cam := player.camera
	if gun.scoped > .9:
		return ["scope", -cam.global_basis.z]
	var inv: Transform3D = gun._view_camera.global_transform.affine_inverse()
	if gun.weapon != "pistol":
		var lenses := lens_nodes()
		if not lenses.is_empty():
			# A reflex reticle is drawn at infinity along its glass's own axis (optic_lens.gdshader `axis_local`).
			var mi := lenses[0] as MeshInstance3D
			var axis := (inv.basis * mi.global_basis * Vector3(0, 0, -1)).normalized()
			return ["reticle", view_to_world(axis)]
		var tip: Vector3 = inv * (gun._rifle.global_transform * (gun._rifle_at["front_sight"] as Vector3))
		return ["post", view_to_world(tip)]
	var held: Transform3D = inv * gun._glock.global_transform
	return ["post", view_to_world(held * gun._p_front)]

func mrad(a: Vector3, b: Vector3) -> float:
	return a.angle_to(b) * 1000.0

func impact() -> Vector3:
	if gun.last_hits.size() > 1:
		var sum := Vector3.ZERO
		for h: Dictionary in gun.last_hits: sum += h.position
		return sum / float(gun.last_hits.size())
	if not gun.last_hit.is_empty(): return gun.last_hit.position
	return Vector3.INF

func place_wall(dir: Vector3, dist: float) -> void:
	var eye := player.camera.global_position
	var size := 4.0 + dist * .25
	(wall.get_child(0) as CollisionShape3D).shape.size = Vector3(size, size, .4)
	wall.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), eye + dir * dist)
	await physics(2)

## One round now, measured against the sights as they were the moment before.
func shot_error(fire: bool) -> Array:
	var ref: Array = sight_ray()
	var eye := player.camera.global_position
	gun.last_hit = {}
	gun.last_hits.clear()
	if fire:
		gun.try_fire()
	else:
		gun._hitscan()
	var at := impact()
	if not at.is_finite(): return [ref[0], -1.0, 0.0]
	if mrad(at - eye, ref[1]) > .6:
		print("ACC_DEBUG2 ref ", ref[1], " cam ", -player.camera.global_basis.z, " shot_dir ", gun.last_shot_direction, " origin ", gun.last_shot_origin, " eye ", eye, " at ", at, " hits ", gun.last_hits.size(), " wall ", wall.global_position, " collider ", gun.last_hit.get("collider"))
	var origin := gun.last_shot_origin.distance_to(gun.muzzle_world())
	return [ref[0], mrad(at - eye, ref[1]), origin]

func ready_wait() -> void:
	if not gun.chambered and not gun.reloading:
		gun.mag = gun.mag_size()
		gun.chambered = true
	for i in 240:
		if gun.ready_to_fire() and gun._time >= gun._next_shot and gun._pump_t < 0.0 and gun.chambered and not gun.reloading: return
		await process_frame

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	var saved := FileAccess.get_file_as_bytes(InteriorInventory.SAVE_PATH)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30: await process_frame
	main._play()
	var stranger: Node = main.get_node_or_null("Stranger")
	if stranger != null:
		stranger.process_mode = Node.PROCESS_MODE_DISABLED
		stranger.visible = false
	gun = main.story.gun
	player = main.player
	main.story.debug_give_gun()
	gun.infinite_ammo = true
	gun.instant_hits = true
	gun.long_reach = true
	wall = StaticBody3D.new()
	wall.name = "AccuracyWall"
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	wall.add_child(shape)
	wall.collision_layer = 2
	main.add_child(wall)
	var inv: InteriorInventory = InteriorInventory.current
	var stand := Vector3(20.3, -2.9, 6.0)
	for id: String in InteriorArsenal.WEAPONS:
		if not only.is_empty() and not id in only: continue
		var cls := InteriorArsenal.class_of(id)
		var key := InteriorArsenal.resolve(id)
		gun.give_model(id, 200)
		var optics: Array = [""]
		for o: String in ["red_dot", "holo", "scope_4x"]:
			if InteriorItems.fits(o, key): optics.append(o)
		for optic: String in optics:
			inv.attached.erase(key)
			if optic != "": inv.fit(InteriorItems.attachment(optic), key)
			else: inv._touch()
			player.reset_motion(stand)
			player.rotation = Vector3.ZERO
			player.set("_look_pitch", PITCH)
			player.camera.rotation.x = PITCH
			player.aim_offset = Vector2.ZERO
			if gun.weapon != cls or not gun.drawn:
				gun.select(cls)
				await frames(100)
				if not gun.drawn: gun.draw()
			gun.refit()
			await frames(30)
			gun.spread_scale = 0.0
			Input.action_press("aim")
			await frames(80)
			player.aim_offset = Vector2.ZERO
			await frames(20)
			var label := "%s %s" % [id, optic if optic != "" else "iron"]
			var row := {"id": id, "sight": optic if optic != "" else "iron"}
			var kind := ""
			var origin := 0.0
			# Settled, at each distance.
			for d: float in DISTANCES:
				await place_wall(sight_ray()[1], d)
				var e: Array = shot_error(false)
				kind = e[0]
				row["d%d" % int(d)] = snappedf(e[1], .001)
				origin = maxf(origin, e[2])
			# A quick string at 50 m: each round against the sights the moment before it.
			await place_wall(sight_ray()[1], 50.0)
			var worst := 0.0
			for i in 5:
				await ready_wait()
				var e: Array = shot_error(true)
				if e[1] >= 0.0: worst = maxf(worst, e[1])
				await frames(1)
			row["string"] = snappedf(worst, .001)
			# A fast swing back onto the open sky the rounds went into, and the round on the instant it stops.
			await frames(45)
			player.rotate_y(-.48)
			await frames(40)
			await ready_wait()
			for i in 8:
				player.rotate_y(.06)
				await process_frame
			var turned := player.camera.global_position
			await place_wall(sight_ray()[1], 30.0)
			var scoped_then := gun.scoped
			var s: Array = shot_error(true)
			row["swing"] = snappedf(s[1], .001)
			if s[1] < 0.0 or s[1] > .6:
				print("ACC_DEBUG ", id, " swing kind ", s[0], " scoped ", snappedf(scoped_then, .01), " drawn ", gun.drawn, " ready ", gun.ready_to_fire(), " chambered ", gun.chambered, " t ", snappedf(gun._time, .01), " next ", snappedf(gun._next_shot, .01), " mag ", gun.mag, " ads ", snappedf(gun._ads, .01))
			row["origin"] = snappedf(origin, .001)
			row["kind"] = kind
			var line := "ACC %-16s %-8s %-7s d10 %6.3f d50 %6.3f d150 %6.3f d300 %6.3f string %6.3f swing %6.3f origin %.3f" % [id, row.sight, kind,
				row.d10, row.d50, row.d150, row.d300, row.string, row.swing, row.origin]
			print(line)
			rows.append(row)
			var bad := ""
			# Buckshot is held to its own range (each ball leaves a little faster or slower than the next, so at 150 m
			# their drops differ by tens of centimetres, and it is spent before 300 m); everything else to its reach.
			var prof: Dictionary = gun._prof()
			var reach := 60.0 if int(prof.get("pellets", 1)) > 1 else InteriorGunFx.reach_of(prof)
			for d: float in DISTANCES:
				var v: float = row["d%d" % int(d)]
				if d > reach: continue
				if v < 0.0: bad += " d%d no hit" % int(d)
				elif v > .3: bad += " d%d %.2f" % [int(d), v]
			if float(row.string) > .6: bad += " string %.2f" % float(row.string)
			if float(row.swing) > .6 or float(row.swing) < 0.0: bad += " swing %.2f" % float(row.swing)
			if bad != "":
				fails.append(label)
				print("ACC_FAIL ", label, bad)
			Input.action_release("aim")
			await frames(20)
			player.rotation = Vector3.ZERO
	var f := FileAccess.open(InteriorInventory.SAVE_PATH, FileAccess.WRITE)
	f.store_buffer(saved)
	f.close()
	inv.set_process(false)
	inv._dirty = false
	var summary := {"views": rows.size(), "fails": fails.size(), "failed": fails}
	if out != "":
		var log := FileAccess.open(out, FileAccess.WRITE)
		log.store_string(JSON.stringify({"rows": rows, "summary": summary}, "  "))
		log.close()
	print("SHOT_ACCURACY ", JSON.stringify(summary))
	quit(1 if not fails.is_empty() else 0)
