extends SceneTree
## 0.97 (measurement only, changes nothing in the game): what posing a crowd of co-op infected costs, part by part.
## A bare scene (a floor, a moon with shadows, a camera), `--n=` (48) infected walking in place in view, uncapped.
## Each condition is held for `--frames=` (300) frames after a settle, in turn, twice (A B C ... A B C ...), and prints
##   POSE_BENCH <condition> frame <ms> proc <ms> flush <ms> draw <ms> phys_scripts <ms> phys_engine <ms>
##   godot --path game --script res://tests/pose_bench.gd -- [--n=48] [--frames=300] [--move] [--cap=60]
## (`--cap=60`: frames held to 60 a second, so every frame carries a pose; read "busy", the work in a frame.)
## Conditions:
##   base       as the game has them
##   nofollow   hit boxes not told when their figure moves or is posed (they lag: only to weigh the telling)
##   nosim      the hit boxes' simulator switched off (no hit boxes follow the pose at all)
##   nosever    the cut-limb modifier switched off
##   noanim     the clips held (the skeleton still posed, the hit boxes still told)
##   hidden     not drawn (nothing posed, nothing drawn: the floor of it)
const Figure := preload("res://scripts/coop/figure.gd")
const MODELS := ["atleta", "barbero", "bata_hoodie"]
var n := 48
var frames := 300
var move := false
var cap := 0
var figs: Array = []
var marks := {"ps": 0, "pe": 0, "s": 0, "e": 0, "pre": 0, "phys_scripts": 0.0, "phys_engine": 0.0, "proc": 0.0, "post": 0.0, "flush": 0.0, "draw": 0.0}

class Mark extends Node:
	var cb: Callable
	func _process(_d: float) -> void: cb.call(false)
	func _physics_process(_d: float) -> void: cb.call(true)

func _mark(physics: bool, which: String) -> void:
	var now := Time.get_ticks_usec()
	if which == "start":
		if physics:
			if int(marks.e) > 0 and int(marks.pe) < int(marks.e): marks.post += (now - int(marks.e)) / 1000.0
			elif int(marks.pe) > 0: marks.phys_engine += (now - int(marks.pe)) / 1000.0
			marks.ps = now
		else:
			if int(marks.pe) > int(marks.e): marks.phys_engine += (now - int(marks.pe)) / 1000.0
			elif int(marks.e) > 0: marks.post += (now - int(marks.e)) / 1000.0
			marks.s = now
	else:
		if physics:
			marks.phys_scripts += (now - int(marks.ps)) / 1000.0
			marks.pe = now
		else:
			marks.proc += (now - int(marks.s)) / 1000.0
			marks.e = now

func _initialize() -> void: run.call_deferred()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="): n = int(a.trim_prefix("--n="))
		elif a.begins_with("--frames="): frames = int(a.trim_prefix("--frames="))
		elif a == "--move": move = true
		elif a.begins_with("--cap="): cap = int(a.trim_prefix("--cap="))
	root.size = Vector2i(1920, 1080)
	Engine.max_fps = cap
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 2
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	fs.shape = box
	fs.position.y = -.5
	floor_body.add_child(fs)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	fm.mesh = plane
	floor_body.add_child(fm)
	world.add_child(floor_body)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 55.0
	sun.rotation = Vector3(deg_to_rad(-38), .6, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 3, 0)
	world.add_child(cam)
	cam.look_at(Vector3(0, 1, -18))
	for i in n:
		var z := Figure.new()
		world.add_child(z)
		var row := i / 8
		var col := i % 8
		z.setup("res://assets/characters/zombies/z_%s.glb" % MODELS[i % MODELS.size()], Vector3((col - 3.5) * 2.4, 0, -8.0 - row * 3.0), "", true)
		z.pose("walk_hurt")
		figs.append(z)
	for which in ["start", "end"]:
		var m := Mark.new()
		m.process_priority = -1000000 if which == "start" else 1000000
		m.process_physics_priority = -1000000 if which == "start" else 1000000
		m.cb = _mark.bind(which)
		root.add_child(m)
	RenderingServer.frame_pre_draw.connect(func():
		marks.pre = Time.get_ticks_usec()
		if int(marks.e) > 0: marks.flush += (int(marks.pre) - int(marks.e)) / 1000.0)
	RenderingServer.frame_post_draw.connect(func():
		if int(marks.pre) > 0: marks.draw += (Time.get_ticks_usec() - int(marks.pre)) / 1000.0)
	physics_frame.connect(_walk)
	for i in 120: await process_frame
	var conds := ["base", "nofollow", "nosim", "nosever", "noanim", "hidden"]
	var rows := {}
	for round in 2:
		for c: String in conds:
			_cond(c, true)
			for i in 60: await process_frame
			for k in marks: if marks[k] is float: marks[k] = 0.0
			var t0 := Time.get_ticks_usec()
			for i in frames: await process_frame
			var ms := (Time.get_ticks_usec() - t0) / 1000.0 / frames
			var r: Array = rows.get(c, [])
			r.append([ms, float(marks.proc) / frames, float(marks.flush) / frames, float(marks.draw) / frames, float(marks.phys_scripts) / frames, float(marks.phys_engine) / frames])
			rows[c] = r
			_cond(c, false)
	for c: String in conds:
		var avg := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		for r: Array in rows[c]:
			for k in 6: avg[k] += float(r[k]) / float(rows[c].size())
		print("POSE_BENCH %-9s frame %.2f busy %.2f proc %.2f flush %.2f draw %.2f phys_scripts %.2f phys_engine %.2f  (%d figures%s%s)" % [c, avg[0], avg[1] + avg[2] + avg[3] + avg[4] + avg[5], avg[1], avg[2], avg[3], avg[4], avg[5], n, ", moving" if move else "", ", capped %d" % cap if cap > 0 else ""])
	quit()

## (each physics step, `--move`) every figure along a small circle, as a walking crowd moves.
var _t := 0.0
func _walk() -> void:
	if not move: return
	_t += 1.0 / 60.0
	for i in figs.size():
		var z = figs[i]
		var row := i / 8
		var col := i % 8
		var a := _t * .8 + float(i)
		z.position = Vector3((col - 3.5) * 2.4 + cos(a) * .6, 0, -8.0 - row * 3.0 + sin(a) * .6)
		z.rotation.y = a

func _cond(c: String, on: bool) -> void:
	for z in figs:
		match c:
			"nofollow":
				for b in (z.bodies as Dictionary).values(): (b as Node3D).set_notify_transform(not on)
			"nosim":
				if z.sim != null: z.sim.active = not on
			"nosever":
				if z._sever_mod != null: z._sever_mod.active = not on
			"noanim":
				if on: z.clips.pause()
				else: z.clips.play()
			"hidden":
				z.visible = not on
