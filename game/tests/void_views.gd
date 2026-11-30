extends SceneTree
## 0.76: gaps you can see the void through. At each debug jump (indoor places: the hospital's floors, Doctor Louie's
## hallway, the Rip Room), from spots round where the jump leaves the player (the floors a body walks to from there, up
## and down stairs, within `--radius` of it, every `--step` metres), six views (a cube: four ways, up, down) at eye height,
## rendered with the background a flat magenta, no fog, no glow, a linear tone map: every magenta pixel is somewhere the
## world is not drawn. A view with more than `--min` of its pixels magenta is written with its spot (VOID_VIEW lines,
## voids.json, the pictures). Windows to the outside show the sky the same way: those are read by eye.
##   godot --path game --script res://tests/void_views.gd -- --jumps=a,b [--radius=16] [--step=3] [--min=0.002] [--out=<dir>]
var main
var s
var m
var out_dir := "res://../work/v76/scan/void_views"
var radius := 16.0
var step := 3.0
var min_frac := .002
var cam: Camera3D
var rows: Array = []
const RES := 256

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func settle() -> void:
	await frames(45)
	for i in 1800:
		var cs = s.get("_chapter_screen")
		var busy: bool = s.get("_catching") == true or s.get("board_open") == true or m.unloading()
		if s.board_open:
			for id: int in s.team: s.team[id].next_ready = true
			s._board_ready()
		if not busy and (cs == null or not cs.visible): break
		await process_frame
	await frames(20)

func _run() -> void:
	var jumps: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jumps="): jumps = Array(a.trim_prefix("--jumps=").split(",", false))
		elif a.begins_with("--radius="): radius = float(a.trim_prefix("--radius="))
		elif a.begins_with("--step="): step = float(a.trim_prefix("--step="))
		elif a.begins_with("--min="): min_frac = float(a.trim_prefix("--min="))
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	root.size = Vector2i(RES, RES)
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await frames(40)
	main.capturing = true
	s = main.coop
	s.host()
	s.start_game()
	await frames(25)
	m = s.mission
	s.harmless = true
	m.harmless = true
	cam = Camera3D.new()
	cam.fov = 90.0
	cam.far = 900.0
	cam.near = .05
	root.add_child(cam)
	for layer: CanvasLayer in main.find_children("*", "CanvasLayer", true, false): layer.visible = false
	var total := 0
	for j: String in jumps:
		print("VOID_VIEW > jump ", j, " -> ", m.debug_command(1, "jump " + j))
		await settle()
		for k in m.enemies.keys():
			if is_instance_valid(m.enemies[k]) and not m.enemies[k].has_meta("boss"): m.enemies[k].queue_free()
			m.enemies.erase(k)
		for layer: CanvasLayer in main.find_children("*", "CanvasLayer", true, false): layer.visible = false
		_magenta()
		var n := await _scan(j)
		total += n
		print("VOID_VIEW jump %s: %d views with the void in them" % [j, n])
	var f := FileAccess.open(ProjectSettings.globalize_path(out_dir).path_join("voids.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(rows, "\t"))
	f.close()
	print("VOID_VIEW done: %d views with the void in them" % total)
	quit(0)

## Every environment: the background flat magenta, nothing over it (fog, glow, tone map, adjustments).
func _magenta() -> void:
	for we: WorldEnvironment in main.find_children("*", "WorldEnvironment", true, false):
		var e := we.environment
		if e == null: continue
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(1, 0, 1)
		e.background_energy_multiplier = 1.0
		e.fog_enabled = false
		e.volumetric_fog_enabled = false
		e.glow_enabled = false
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		e.tonemap_exposure = 1.0
		e.adjustment_enabled = false
	for c: Camera3D in main.find_children("*", "Camera3D", true, false):
		if c.environment != null:
			c.environment.background_mode = Environment.BG_COLOR
			c.environment.background_color = Color(1, 0, 1)
			c.environment.fog_enabled = false
			c.environment.volumetric_fog_enabled = false

func _local(w: Vector3) -> Vector3: return (w - m.Street.ORIGIN).snapped(Vector3.ONE * .1)

func _scan(label: String) -> int:
	var player: InteriorPlayer = main.player
	var at: Vector3 = player.global_position
	var space := player.get_world_3d().direct_space_state
	var spots: Array = [at]
	var ball := CapsuleShape3D.new()
	ball.radius = .24
	ball.height = 1.45
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 6
	# Where a body walks from the jump's spot (1 m cells, steps and stairs up to half a metre, the capsule fitting at
	# each cell and half way to it), then every `step` metres of that.
	var cell := 1.0
	var seen := {}
	var queue: Array = [at]
	seen[Vector3i(0, roundi(at.y * 2.0), 0)] = true
	var head := 0
	var every := maxi(1, roundi(step / cell))
	while head < queue.size() and queue.size() < 5000:
		var p: Vector3 = queue[head]
		head += 1
		for d: Vector3 in [Vector3(cell, 0, 0), Vector3(-cell, 0, 0), Vector3(0, 0, cell), Vector3(0, 0, -cell)]:
			var x := p.x + d.x
			var z := p.z + d.z
			if Vector2(x - at.x, z - at.z).length() > radius: continue
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, p.y + .7, z), Vector3(x, p.y - .8, z), 6, [player.get_rid()]))
			if hit.is_empty() or (hit.normal as Vector3).y < .7: continue
			var fy: float = (hit.position as Vector3).y
			if absf(fy - p.y) > .55: continue
			var key := Vector3i(roundi((x - at.x) / cell), roundi(fy * 2.0), roundi((z - at.z) / cell))
			if seen.has(key): continue
			q.transform = Transform3D(Basis.IDENTITY, Vector3(x, fy + .2 + .725, z))
			if not space.intersect_shape(q, 1).is_empty(): continue
			q.transform = Transform3D(Basis.IDENTITY, Vector3((x + p.x) * .5, maxf(fy, p.y) + .2 + .725, (z + p.z) * .5))
			if not space.intersect_shape(q, 1).is_empty(): continue
			seen[key] = true
			var w := Vector3(x, fy, z)
			queue.append(w)
			if key.x % every == 0 and key.z % every == 0: spots.append(w)
	print("VOID_VIEW %s: %d cells walked, %d spots" % [label, queue.size(), spots.size()])
	var found := 0
	var faces := [[Vector3.FORWARD, Vector3.UP, "n"], [Vector3.BACK, Vector3.UP, "s"], [Vector3.LEFT, Vector3.UP, "w"], [Vector3.RIGHT, Vector3.UP, "e"],
		[Vector3.UP, Vector3.BACK, "up"], [Vector3.DOWN, Vector3.FORWARD, "down"]]
	var si := 0
	for sp: Vector3 in spots:
		player.reset_motion(sp)
		s.team[s.local_id()].pos = player.global_position
		await frames(4)
		var eye := sp + Vector3.UP * 1.6
		for fc: Array in faces:
			cam.current = true
			cam.global_position = eye
			cam.look_at(eye + (fc[0] as Vector3), fc[1] as Vector3)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var img: Image = root.get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			var count := 0
			for py in range(0, img.get_height(), 2):
				for px in range(0, img.get_width(), 2):
					var c := img.get_pixel(px, py)
					if c.r > .85 and c.b > .85 and c.g < .15: count += 1
			var frac := float(count) / float((img.get_height() / 2) * (img.get_width() / 2))
			if frac > min_frac:
				found += 1
				var file := "%s_%02d_%s.jpg" % [label, si, fc[2]]
				img.save_jpg(ProjectSettings.globalize_path(out_dir).path_join(file), .85)
				rows.append({"jump": label, "spot": str(_local(sp)), "look": fc[2], "void": snappedf(frac, .0001), "file": file})
				print("VOID_VIEW %s spot %s look %s: %.2f%% void (%s)" % [label, str(_local(sp)), fc[2], frac * 100.0, file])
		si += 1
	cam.current = false
	player.reset_motion(at)
	await frames(2)
	return found
