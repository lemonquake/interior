extends SceneTree
const HordeN := preload("res://scripts/horde_native.gd")
## 1.01: what gore costs, hit by hit (zero-allocation gore and the drops in C++): a seeded storm in front of the player
## in the opening room (three wounds every physics step, a part off every quarter second, bodies bleeding and pooling,
## wounds marked on bodies), every call timed, every frame timed, the scene's nodes counted. Rendered and uncapped.
##   godot --path game --script res://tests/gore_bench.gd -- [--secs=20] [--out=<file.json>] [--no-gore-pool] [--no-native]
## Prints GORE_BENCH {...}. Measurement only: it changes nothing in the game.
var main: Node
var blood: InteriorBlood
var secs := 20.0
var out := ""
var times := {"wound": [], "sever": [], "pool": [], "mark": [], "bleed": []}
var frames: Array = []
var cpu: Array = []
var _last_us := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--secs="): secs = float(a.trim_prefix("--secs="))
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	run.call_deferred()

func _frame_mark() -> void:
	var now := Time.get_ticks_usec()
	frames.append((now - _last_us) / 1000.0)
	_last_us = now
	# The main thread's own share of the frame (its process and physics steps), not the drawing it waits on.
	cpu.append((Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)

func _timed(kind: String, cb: Callable) -> void:
	var t := Time.get_ticks_usec()
	cb.call()
	(times[kind] as Array).append(Time.get_ticks_usec() - t)

static func _stats(list: Array) -> Dictionary:
	if list.is_empty(): return {"n": 0}
	var s := list.duplicate()
	s.sort()
	var sum := 0.0
	for v in s: sum += float(v)
	return {"n": s.size(), "mean": snappedf(sum / s.size(), .1), "p50": s[s.size() / 2], "p95": s[int(s.size() * .95)], "p99": s[int(s.size() * .99)], "max": s[-1]}

func run() -> void:
	root.size = Vector2i(1600, 900)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main._play()
	for i in 40: await process_frame
	blood = main.zombies.blood
	var cam: Camera3D = main.player.camera
	var eye := cam.global_position
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	blood.warm(eye + Vector3.DOWN * 40.0)
	for i in 20: await process_frame
	seed(1011)
	# Bodies to mark and bleed from: plain nodes standing in for hit boxes, walking slowly round.
	var holder := Node3D.new()
	main.add_child(holder)
	var parts: Array[Node3D] = []
	for i in 6:
		var b := Node3D.new()
		holder.add_child(b)
		b.global_position = eye + fwd * (2.2 + i * .3) + side * (i - 2.5) * .5 + Vector3.DOWN * .5
		parts.append(b)
	var nodes0 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var objects0 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var peak := nodes0
	var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
	var step := 0
	_last_us = Time.get_ticks_usec()
	var t0 := Time.get_ticks_msec()
	process_frame.connect(_frame_mark)
	while Time.get_ticks_msec() < t_end:
		await physics_frame
		step += 1
		var k := (Time.get_ticks_msec() - t0) / 1000.0
		for i in parts.size():
			parts[i].global_position = eye + fwd * (2.6 + sin(k * .7 + i) * .8) + side * cos(k * .5 + i * 1.3) * 1.6 + Vector3.DOWN * .5
		for w in 3:
			var at := eye + fwd * randf_range(1.8, 3.6) + side * randf_range(-1.4, 1.4) + Vector3.DOWN * randf_range(.1, .7)
			var dir := (fwd + Vector3(randf_range(-.3, .3), randf_range(-.25, .1), randf_range(-.3, .3))).normalized()
			var dealt := randf_range(28.0, 95.0)
			var head := randf() < .2
			_timed("wound", func(): blood.wound(null, null, at, dir, dealt, head))
			var part := parts[randi() % parts.size()]
			_timed("mark", func(): blood.mark_wound(holder, part, part.global_position + Vector3.UP * .2, dir, 1))
		if step % 15 == 0:
			var at := eye + fwd * randf_range(2.0, 3.2) + side * randf_range(-1.0, 1.0) + Vector3.DOWN * .3
			var burst := randf() < .3
			_timed("sever", func(): blood.sever_burst(at, Vector3.UP, 1.2, burst))
		if step % 30 == 0:
			var at := eye + fwd * randf_range(2.0, 3.5) + side * randf_range(-1.2, 1.2)
			_timed("pool", func(): blood.pool(at))
		if step % 90 == 0:
			var part := parts[randi() % parts.size()]
			_timed("bleed", func(): blood.bleed(part, Vector3.ZERO, Vector3.FORWARD, 9.0, 5.0, randf() < .5))
		peak = maxf(peak, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for i in 90: await process_frame
	var nodes1 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var f := frames.duplicate()
	f.sort()
	var over := func(ms: float) -> int: return f.filter(func(x): return x > ms).size()
	var result := {
		"pool": InteriorBlood.pooled, "native": blood._gore != null,
		"secs": secs, "steps": step,
		"wound_us": _stats(times.wound), "mark_us": _stats(times.mark), "sever_us": _stats(times.sever), "pool_us": _stats(times.pool), "bleed_us": _stats(times.bleed),
		"frames": f.size(), "frame_median_ms": snappedf(float(f[f.size() / 2]), .01), "frame_p99_ms": snappedf(float(f[int(f.size() * .99)]), .01), "frame_worst_ms": snappedf(float(f[-1]), .01),
		"frames_over_16": over.call(16.7), "frames_over_25": over.call(25.0),
		"cpu_ms": _stats(cpu.map(func(x): return snappedf(x, .001))),
		"nodes_start": nodes0, "nodes_peak": peak, "nodes_end": nodes1, "objects_start": objects0, "objects_end": Performance.get_monitor(Performance.OBJECT_COUNT),
		"decals": blood.count(), "spots": blood.spots(), "flying": blood.flying(),
	}
	print("GORE_BENCH ", JSON.stringify(result))
	if out != "":
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file != null: file.store_string(JSON.stringify(result, "  "))
	quit(0)
