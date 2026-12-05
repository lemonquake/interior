extends SceneTree
## Survive the Night (0.85): the mode's performance under load: the host and four squad AI (five survivors), a built-up
## base (the squad's perimeter in two layers, its gate, the second line, the lookout and more), a late night's siege
## held at a set number of infected on their feet, the camera on the base. Rendered and uncapped.
##   PC:    godot --path game --script res://tests/survive_perf.gd -- --out=<dir> [--secs=60] [--wave=6] [--active=40]
##   phone: godot --path game --rendering-method gl_compatibility --script res://tests/survive_perf.gd -- --mobile-test --render-size=1600x720 --quality=0 --out=<dir>
## Prints SURVIVE_PERF lines (and writes perf.json): the machine, the settings, median fps, 1% low, worst frames, the
## host's tick, memory, draw calls, the state each game is sent a second, infected / bodies / structures counts.
var game
var session
var sv
var out := "user://survive_perf"
var secs := 60.0
var wave := 6
var active := 40
## 0.87 (`--mix`): the new pieces in the base too: stone, iron and palisade walls in the ring, stair towers to its top,
## a floodlight facing out on each side.
var mix := false

## 0.93: `--no-hunters`: the same siege without the five new ones (hunters.gd), to weigh them.
var no_hunters := false
## 0.95: `--no-stalkers`: the same without the Flyer, the Shade and the Hurler (stalkers.gd), to weigh them.
## 0.96: `--flyers`: two Boss Flyers and a swarm of Flyers put in as the window starts (out in the forest; another swarm
## whenever fewer than four Flyers are up), to weigh the swarms and the Boss Flyer.
var no_stalkers := false
var flyers := false
var fly_most := 0
var boss_most := 0
## 0.94 (`--scripts`): where the frame's scripts went over the window, part of the tree by part (script_profile.gd).
var prof = null
## 0.97 (`--profile`): where each frame went, as pvp_perf's `--profile` (nodes that run first and last bracket them):
## the scripts' physics step, the physics engine's step, the scripts' process step, what follows (deferred calls,
## skeletons), and the renderer's draw. Mean ms a frame over the window, printed as SURVIVE_PERF_SPLIT.
var profile := false
var marks := {"ps": 0, "pe": 0, "s": 0, "e": 0, "pre": 0, "phys_scripts": 0.0, "phys_engine": 0.0, "proc": 0.0, "post": 0.0, "steps": 0, "flush": 0.0, "draw": 0.0}
var split_sum := {"phys_scripts": 0.0, "phys_engine": 0.0, "proc": 0.0, "post": 0.0, "flush": 0.0, "draw": 0.0, "steps": 0.0}

class Mark extends Node:
	var cb: Callable
	func _process(_d: float) -> void: cb.call(false)
	func _physics_process(_d: float) -> void: cb.call(true)

func _mark(physics: bool, which: String) -> void:
	var now := Time.get_ticks_usec()
	match which:
		"start":
			if physics:
				if int(marks.e) > 0 and int(marks.pe) < int(marks.e): marks.post += (now - int(marks.e)) / 1000.0
				elif int(marks.pe) > 0: marks.phys_engine += (now - int(marks.pe)) / 1000.0
				marks.ps = now
			else:
				if int(marks.pe) > int(marks.e): marks.phys_engine += (now - int(marks.pe)) / 1000.0
				elif int(marks.e) > 0: marks.post += (now - int(marks.e)) / 1000.0
				marks.s = now
		"end":
			if physics:
				marks.phys_scripts += (now - int(marks.ps)) / 1000.0
				marks.steps += 1
				marks.pe = now
			else:
				marks.proc += (now - int(marks.s)) / 1000.0
				marks.e = now

## 0.97 (`--ab=<what>`, measurement only, changes nothing in the game): the window cut into `--legs=` (6) legs, the
## change off in the even ones and on in the odd ones, so both halves see the same siege on the same run (this PC
## swings 2x run to run). Prints SURVIVE_PERF_AB with each half's median fps and split. What can be switched:
##   follow     the living's hit boxes no longer told when their figure moves (they lag: only to weigh the following)
##   hitspace   the living's hit boxes out of the physics world (only to weigh what they cost there)
##   flyshadow  Flyers and Boss Flyers throw no shadow
##   wings      the Flyers' wing clips stopped
##   static     the living's hit boxes STATIC in Jolt (teleported when told) instead of KINEMATIC
##   quiet      as static, and never told at all (the floor a told-when-asked design could reach; rounds miss them)
##   nomask     the living's hit boxes look for nothing themselves (mask 0)
##   simsleep   the bone simulator off for the living while their hit boxes are asleep (their pose goes stale)
##   lazy       0.97's fix (on: hit boxes told when asked, as the game runs now; off: moved every step and pose)
##   figshadow  no infected throws a shadow
##   crowd      0.98's crowd (on: drawn from the baked clips where they can be, as the game runs now; off: all whole)
##   native     1.00's GDExtension (on: the way-search, way-in field and lamps in C++, as the game runs now; off: GDScript)
##   gore       1.01's gore (on: emitters, voices and marks kept and used again, the drops in C++, as the game runs now;
##              off: made and freed, the drops in GDScript; the drops in the air at each switch let go)
var ab := ""
var legs := 6
## (1.01) `--ab-flip`: the change on in the even legs instead (the night grows over the window, so the later leg of each
## pair is the heavier one: run both ways round).
var ab_flip := "--ab-flip" in OS.get_cmdline_user_args()
var ab_on := false
const CrowdBodyS := preload("res://scripts/crowd/crowd_body.gd")
const HordeN := preload("res://scripts/horde_native.gd")
var _crowd_sum := 0
var _ab_draws := [0, 0]
var _ab_samples := [0, 0]
var _stand_sum := 0
var _crowd_frames := 0
var ab_frames := [[], []]
var ab_split := [{}, {}]

var _ab_done := {}                 # figure instance id -> [on, dead] as last switched (each set once a change)
var _ab_gore = null
func _ab_apply(on: bool) -> void:
	var space: RID = game.get_world_3d().space
	if ab == "gore":
		var blood: InteriorBlood = game.zombies.blood
		if _ab_gore == null: _ab_gore = blood._gore
		InteriorBlood.pooled = on
		blood._flying.clear()
		if blood._gore != null: blood._gore.fly_clear()
		blood._fly_mesh.visible_instance_count = 0
		blood._gore = _ab_gore if on else null
		return
	# (The crowd's own switch, for the infected that come during the leg too.)
	if ab == "crowd": CrowdBodyS._off = not on
	if ab == "native":
		HordeN.use(on)
		return
	# (1.00) on = the adaptive scaler as the game runs it (the card's time read four times a second), off = no reads.
	if ab == "gpuread":
		game.performance.adaptive = on
		return
	for z in sv.enemies.values():
		if not is_instance_valid(z): continue
		var was: Array = _ab_done.get(z.get_instance_id(), [])
		if not was.is_empty() and bool(was[0]) == on and bool(was[1]) == bool(z.dead): continue
		_ab_done[z.get_instance_id()] = [on, z.dead]
		var fly: bool = int(z.get_meta("sv_st", 0)) in [12, 15]
		match ab:
			"follow":
				for b in (z.bodies as Dictionary).values():
					if is_instance_valid(b): (b as Node3D).set_notify_transform(not (on and not z.dead))
			"hitspace":
				for b in (z.bodies as Dictionary).values():
					if not is_instance_valid(b): continue
					var want: RID = RID() if on and not z.dead else space
					if PhysicsServer3D.body_get_space((b as PhysicalBone3D).get_rid()) != want: PhysicsServer3D.body_set_space((b as PhysicalBone3D).get_rid(), want)
			"static", "quiet":
				# living hit boxes STATIC in Jolt (teleported when told, never simulated); "quiet" also never told (the
				# floor a told-when-asked design could reach). The dead are left to their ragdoll.
				if z.dead: continue
				for b in (z.bodies as Dictionary).values():
					if not is_instance_valid(b): continue
					PhysicsServer3D.body_set_mode((b as PhysicalBone3D).get_rid(), PhysicsServer3D.BODY_MODE_STATIC if on else PhysicsServer3D.BODY_MODE_KINEMATIC)
					if ab == "quiet": (b as Node3D).set_notify_transform(not on)
			"lazy":
				# 0.97's fix: on = hit boxes told when asked (as the game runs now), off = moved with every step and pose
				InteriorZombie.lazy_hits = on
				if z.dead: continue
				var size: float = z.skeleton.global_basis.get_scale().y if z.skeleton != null else 1.0
				z.set_lazy_hits(on and size < 1.3)
			"simsleep":
				# (measurement only) the bone simulator off for the living while their hit boxes are asleep: what its
				# setting every hit box to every pose costs. Their boxes keep layer 16 (the pose they are told is stale).
				if z.dead or not z._hits_lazy or z.sim == null: continue
				z.sim.active = not on
				for b in (z.bodies as Dictionary).values():
					if not is_instance_valid(b): continue
					var rid: RID = (b as PhysicalBone3D).get_rid()
					PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)
					PhysicsServer3D.body_set_collision_layer(rid, InteriorZombie.HITBOX)
					PhysicsServer3D.body_set_collision_mask(rid, 2)
			"nomask":
				# living hit boxes look for nothing themselves (mask 0); rounds still find them by their layer
				for b in (z.bodies as Dictionary).values():
					if is_instance_valid(b): (b as PhysicalBone3D).collision_mask = 0 if on and not z.dead else 2
			"flyshadow", "figshadow":
				if ab == "figshadow" or fly:
					for m in z._meshes:
						if is_instance_valid(m) and m is GeometryInstance3D:
							(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			"wings":
				var ap = z.get_meta("f_wing", null)
				if ap != null and is_instance_valid(ap): (ap as AnimationPlayer).active = not on
			"crowd":
				# 0.98: on = drawn from the bake where they can be (as the game runs now), off = every one drawn whole
				if z.dead or not z.infected: continue
				if on: z._crowd_try()
				else: z._crowd_leave("ab")

func _initialize() -> void: run.call_deferred()

## (1.00 `--draw-census`, after the window, measurement only) who the draw calls are: each group's shadows switched
## off for a few frames (or a light's shadow), the camera's and the shadow passes' draw calls read, then put back.
## Prints SURVIVE_PERF_CENSUS: draws [visible, shadow] with everything, and how many each group's shadows take.
func _draws_now() -> Array:
	var vrid := root.get_viewport_rid()
	var v := 0.0
	var s := 0.0
	for i in 6:
		await process_frame
		if i < 2: continue
		v += RenderingServer.viewport_get_render_info(vrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		s += RenderingServer.viewport_get_render_info(vrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return [v / 4.0, s / 4.0]

func _draw_census() -> void:
	var groups := {"living infected": [], "the dead": [], "trees and forest": [], "the base": [], "defences": [], "the rest": []}
	var seen := {}
	for z in sv.enemies.values():
		if not is_instance_valid(z): continue
		for m in z.find_children("*", "GeometryInstance3D", true, false):
			seen[m] = true
			groups["the dead" if z.dead else "living infected"].append(m)
	for c in sv.corpses:
		if c is Node:
			for m in (c as Node).find_children("*", "GeometryInstance3D", true, false):
				if not seen.has(m):
					seen[m] = true
					groups["the dead"].append(m)
	for pair in [["trees and forest", sv.forest], ["the base", sv.structures], ["defences", sv.defences]]:
		if pair[1] == null: continue
		for m in (pair[1] as Node).find_children("*", "GeometryInstance3D", true, false):
			if not seen.has(m):
				seen[m] = true
				groups[pair[0]].append(m)
	for m in game.find_children("*", "GeometryInstance3D", true, false):
		if not seen.has(m) and (m as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and (m as Node3D).is_visible_in_tree():
			groups["the rest"].append(m)
	var base: Array = await _draws_now()
	var out := {"all": base, "groups": {}, "lights": []}
	for g: String in groups:
		var keep := {}
		for m in groups[g]:
			if not is_instance_valid(m): continue
			var gi := m as GeometryInstance3D
			if gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: continue
			keep[gi] = gi.cast_shadow
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var d: Array = await _draws_now()
		for gi in keep:
			if is_instance_valid(gi): gi.cast_shadow = keep[gi]
		out.groups[g] = {"casters": keep.size(), "shadow_draws": snappedf(float(base[1]) - float(d[1]), .1)}
	for l in game.find_children("*", "Light3D", true, false):
		var light := l as Light3D
		if not light.shadow_enabled or not light.is_visible_in_tree(): continue
		light.shadow_enabled = false
		var d2: Array = await _draws_now()
		light.shadow_enabled = true
		out.lights.append([light.get_class(), str(light.name), snappedf(float(base[1]) - float(d2[1]), .1)])
	print("SURVIVE_PERF_CENSUS ", JSON.stringify(out))

## (1.00) What the frames are made of: the GPU's time, physics steps a frame, and the long frames (over 25 ms) split by
## how many physics steps they carried, with their mean parts beside all frames' mean parts.
func _anatomy(anat: Array) -> Dictionary:
	var gpu: Array = []
	var steps := {}
	var parts := ["phys_scripts", "phys_engine", "proc", "post", "draw", "flush"]
	var all_sum := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var long_by := {}
	var long_sum := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var long_n := 0
	var rinfo := [0.0, 0.0, 0.0, 0.0]
	var rn := 0
	var by := {}
	for f: Array in anat:
		if float(f[8]) >= 0.0:
			gpu.append(float(f[8]))
			rn += 1
			for k in 4: rinfo[k] += float(f[9 + k])
		var s := str(mini(int(f[1]), 3))
		steps[s] = int(steps.get(s, 0)) + 1
		# (1.00) each step count's mean frame and parts: what a frame carrying a physics step costs against one without.
		# The frames that read the renderer's counters (every 30th, `*`) apart: with the separate render thread each
		# read waits for the renderer.
		var sb := s + ("*" if float(f[8]) >= 0.0 else "")
		if not by.has(sb): by[sb] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, []]
		by[sb][0] += float(f[0])
		for k in 6: by[sb][1 + k] += float(f[2 + k])
		by[sb][7].append(float(f[0]))
		for k in 6: all_sum[k] += float(f[2 + k])
		if float(f[0]) > 25.0:
			long_n += 1
			long_by[s] = int(long_by.get(s, 0)) + 1
			for k in 6: long_sum[k] += float(f[2 + k])
	gpu.sort()
	var out := {"frames": anat.size(), "gpu_median_ms": snappedf(float(gpu[gpu.size() / 2]), .01) if not gpu.is_empty() else 0.0,
		"gpu_p99_ms": snappedf(float(gpu[int(gpu.size() * .99)]), .01) if not gpu.is_empty() else 0.0, "steps_per_frame": steps,
		"long_frames": long_n, "long_by_steps": long_by, "all_mean": {}, "long_mean": {},
		"draws_visible": int(rinfo[0] / maxf(rn, 1)), "draws_shadow": int(rinfo[1] / maxf(rn, 1)),
		"objects_visible": int(rinfo[2] / maxf(rn, 1)), "objects_shadow": int(rinfo[3] / maxf(rn, 1))}
	for k in 6:
		out.all_mean[parts[k]] = snappedf(all_sum[k] / maxf(anat.size(), 1), .01)
		out.long_mean[parts[k]] = snappedf(long_sum[k] / maxf(long_n, 1), .01)
	out["by_steps"] = {}
	for s: String in by:
		var ms: Array = by[s][7]
		var n := float(ms.size())
		ms.sort()
		var d := {"n": int(n), "ms_mean": snappedf(by[s][0] / n, .01), "ms_median": snappedf(float(ms[ms.size() / 2]), .01),
			"ms_p99": snappedf(float(ms[int(ms.size() * .99)]), .01)}
		for k in 6: d[parts[k]] = snappedf(by[s][1 + k] / n, .01)
		out.by_steps[s] = d
	return out

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--secs="): secs = float(a.trim_prefix("--secs="))
		elif a.begins_with("--wave="): wave = int(a.trim_prefix("--wave="))
		elif a.begins_with("--active="): active = int(a.trim_prefix("--active="))
		elif a == "--mix": mix = true
		elif a == "--no-hunters": no_hunters = true
		elif a == "--no-stalkers": no_stalkers = true
		elif a == "--flyers": flyers = true
		elif a.begins_with("--ab="): ab = a.trim_prefix("--ab=")
		elif a.begins_with("--legs="): legs = int(a.trim_prefix("--legs="))
	DirAccess.make_dir_recursive_absolute(out)
	# (0.97 `--front`: the window kept in front, as a player's game is: Windows gives a window behind others less.)
	if "--front" in OS.get_cmdline_user_args():
		root.always_on_top = true
		DisplayServer.window_move_to_foreground()
	var size := Vector2i(1920, 1080)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--render-size="):
			var d := a.trim_prefix("--render-size=").split("x")
			size = Vector2i(int(d[0]), int(d[1]))
	root.size = size
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.host()
	session.set_kind("survive")
	for i in 4: session.add_bot()
	session.start_game()
	for i in 60: await physics_frame
	sv = session.mission
	if no_hunters and sv.get("hunters") != null: sv.hunters.mix_off = true
	if no_stalkers and sv.get("stalkers") != null: sv.stalkers.mix_off = true
	# Uncapped.
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if game.get("performance") != null: game.performance.frame_cap = 0
	# The base: everything the squad plan has, twice as high, with the second line and the lookout, built at once.
	sv.survive_debug(1, "infinite")
	var st = sv.structures
	while sv.jobs.plan.is_empty(): await physics_frame
	var placed := 0
	var k := 0
	for e: Dictionary in sv.jobs.plan:
		k += 1
		for l in 2:
			var p: Dictionary = (e.p as Dictionary).duplicate()
			p.l = l
			if l == 1 and float(e.prio) < .2: p.t = "slotted"
			if mix and l == 0: p.t = ["wall", "stone", "iron", "palisade"][k % 4]
			placed += _put(p)
	if mix:
		var plan: Array = sv.jobs.plan
		for n in plan.size():
			var e2: Dictionary = plan[n].p
			var cells: Array = st.edge_cells(int(e2.r) % 2, int(e2.i), int(e2.j))
			var inner: Vector2i = cells[0] if st.cell_centre(cells[0].x, cells[0].y, 0).distance_to(sv.origin) < st.cell_centre(cells[1].x, cells[1].y, 0).distance_to(sv.origin) else cells[1]
			var outer: Vector2i = cells[1] if inner == cells[0] else cells[0]
			var r: int = st.STAIR_DIR.find(outer - inner)
			if n % maxi(plan.size() / 4, 1) == 0: placed += _put({"t": "floodlight", "i": inner.x, "j": inner.y, "l": 0, "r": r})
			elif n % maxi(plan.size() / 2, 1) == plan.size() / 4:
				var s2 := {"t": "stairs", "i": inner.x, "j": inner.y, "l": 0, "r": r}
				s2.h = st.auto_levels(s2)
				placed += _put(s2)
	if not sv.jobs.gate_slot.is_empty():
		for t in ["gate_l", "gate_r"]:
			var g: Dictionary = sv.jobs.gate_slot.duplicate()
			g.t = t
			placed += _put(g)
	for s: Dictionary in sv.jobs.second: placed += _put(s)
	await physics_frame
	print("SURVIVE_PERF base: %d pieces" % st.count())
	# A late night's siege, held at `active` on their feet.
	sv.survive_debug(1, "wave %d" % wave)
	await create_timer(float(sv.TUNE.dusk_secs) + 1.0).timeout
	sv.stress = active
	sv._batch_every = .8
	sv._batch_size = maxi(sv._batch_size, 6)
	session.harmless = true
	# The camera: on the lookout, or over the base, toward where they come from.
	var a0: float = 0.0
	var toward := Vector3(cos(a0), 0, sin(a0))
	var eye: Vector3 = sv.origin + toward * 6.0 + Vector3.UP * 4.5
	var p: InteriorPlayer = game.player
	p.noclip = true
	p.global_position = eye - Vector3.UP * 1.6
	p.rotation.y = atan2(-toward.x, -toward.z)
	session.team[1].pos = p.global_position
	# Settle: wait until the siege is up to strength (or 40 s).
	var until := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < until:
		if _standing() >= active * .9: break
		await process_frame
	print("SURVIVE_PERF siege up: %d on their feet" % _standing())
	if flyers:
		print("SURVIVE_PERF flyers: %s, %s" % [sv.survive_debug(1, "bossflyer 2 far"), sv.survive_debug(1, "swarm far")])
		for i in 60: await process_frame
	sv.tick_sums.clear()
	var FigS: GDScript = load("res://scripts/coop/figure.gd")
	FigS.slide_us = 0
	FigS.slide_n = 0
	# (0.94 `--spikes`: a frame's process or physics stage over 25 ms prints where it went: spike_trace.gd.)
	if "--spikes" in OS.get_cmdline_user_args():
		var tr = (load("res://tests/spike_trace.gd") as GDScript).new()
		tr.long_ms = 25.0
		root.add_child(tr)
		tr.arm(game)
	profile = "--profile" in OS.get_cmdline_user_args()
	if profile:
		for which in ["start", "end"]:
			var m := Mark.new()
			m.name = "Perf mark " + which
			m.process_priority = -1000000 if which == "start" else 1000000
			m.process_physics_priority = -1000000 if which == "start" else 1000000
			m.cb = _mark.bind(which)
			root.add_child(m)
		RenderingServer.frame_pre_draw.connect(func():
			marks.pre = Time.get_ticks_usec()
			if int(marks.e) > 0: marks.flush += (int(marks.pre) - int(marks.e)) / 1000.0)
		RenderingServer.frame_post_draw.connect(func():
			if int(marks.pre) > 0: marks.draw += (Time.get_ticks_usec() - int(marks.pre)) / 1000.0)
	if "--scripts" in OS.get_cmdline_user_args():
		prof = (load("res://tests/script_profile.gd") as GDScript).new()
		prof.long_ms = 1e9
		root.add_child(prof)
		prof.arm(game)
		prof.reset()
	var frames: Array[float] = []
	var ticks: Array[float] = []
	# (1.00 `--profile`: each frame's anatomy, [ms, physics steps, phys scripts, phys engine, proc, post, draw, flush,
	# GPU ms], to say what the long frames are made of and whether the GPU is the limit. Printed as SURVIVE_PERF_ANATOMY.)
	var anat: Array = []
	if profile: RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var bytes: Array[int] = []
	var worst: Array = []
	var draws := 0
	var prims := 0
	var n := 0
	var n_s := 0
	var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
	var last := Time.get_ticks_usec()
	var next_bytes := Time.get_ticks_msec() + 1000
	var mem_peak := 0.0
	var next_swarm := Time.get_ticks_msec() + 5000
	var t_start := Time.get_ticks_msec()
	while Time.get_ticks_msec() < t_end:
		await process_frame
		if ab != "":
			var leg := int(float(Time.get_ticks_msec() - t_start) / (secs * 1000.0 / float(legs)))
			ab_on = (leg % 2 == 1) != ab_flip
			_ab_apply(ab_on)
		if flyers and Time.get_ticks_msec() > next_swarm:
			next_swarm = Time.get_ticks_msec() + 5000
			var up := 0
			for z in sv.enemies.values():
				if not z.dead and int(z.get_meta("sv_st", 0)) == 12: up += 1
			if up < 4: sv.survive_debug(1, "swarm far")
		if Engine.get_process_frames() % 30 == 0:
			var fu := 0
			var bu := 0
			for z in sv.enemies.values():
				if z.dead: continue
				var sk := int(z.get_meta("sv_st", 0))
				if sk == 12: fu += 1
				elif sk == 15: bu += 1
			fly_most = maxi(fly_most, fu)
			boss_most = maxi(boss_most, bu)
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		frames.append(ms)
		if ab != "": ab_frames[1 if ab_on else 0].append(ms)
		if ab == "crowd" and ab_on and Engine.get_process_frames() % 10 == 0:
			_crowd_sum += CrowdBodyS.count
			_stand_sum += _standing()
			_crowd_frames += 1
		ticks.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		# (1.00: the renderer's counters read every 30th frame only. A read is a call that waits for the renderer: with a
		# separate render thread, one a frame takes away the very overlap being measured.)
		var sampled := Engine.get_process_frames() % 30 == 0
		if sampled:
			var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			draws += dc
			if ab != "":
				_ab_draws[1 if ab_on else 0] += dc
				_ab_samples[1 if ab_on else 0] += 1
			prims += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			n_s += 1
		n += 1
		mem_peak = maxf(mem_peak, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
		if ms > 16.0: worst.append([snappedf(ms, .1), _standing(), sv.corpses.size()])
		if ms > 40.0: print("SURVIVE_PERF_LONG %.1f ms at %.2f s: standing %d, corpses %d, decals %d, physics frame %d, pieces %d, falling %d, %s%s" % [ms, (Time.get_ticks_msec() - t_end) / 1000.0 + secs, _standing(), sv.corpses.size(), session.blood().count() if session.blood() != null else 0, Engine.get_physics_frames(), sv.structures.count(), sv.structures.fx._falling.size() if sv.structures.fx != null else -1, _hunting(),
			(" | split ps %.1f pe %.1f proc %.1f post %.1f draw %.1f steps %d" % [marks.phys_scripts, marks.phys_engine, marks.proc, marks.post, marks.draw, marks.steps]) if profile else ""])
		if profile:
			var vrid := root.get_viewport_rid()
			var ri := [-1.0, -1.0, -1.0, -1.0, -1.0]
			if sampled:
				ri = [RenderingServer.viewport_get_measured_render_time_gpu(vrid),
					RenderingServer.viewport_get_render_info(vrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
					RenderingServer.viewport_get_render_info(vrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
					RenderingServer.viewport_get_render_info(vrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
					RenderingServer.viewport_get_render_info(vrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)]
			anat.append([ms, int(marks.steps), float(marks.phys_scripts), float(marks.phys_engine), float(marks.proc), float(marks.post), float(marks.draw), float(marks.flush)] + ri)
			for k2 in split_sum: split_sum[k2] += float(marks[k2])
			if ab != "":
				var h: int = 1 if ab_on else 0
				for k2 in split_sum: ab_split[h][k2] = float(ab_split[h].get(k2, 0.0)) + float(marks[k2])
			for k2 in ["phys_scripts", "phys_engine", "proc", "post", "flush", "draw"]: marks[k2] = 0.0
			marks.steps = 0
		if Time.get_ticks_msec() >= next_bytes:
			next_bytes += 1000
			bytes.append(_state_bytes() * int(1.0 / session.STATE_RATE))
		# Keep the camera turning slowly over the siege. (1.00: by time, .12 rad a second as it was at 60 fps: by the frame,
		# a faster run turned further and looked at a different siege.)
		p.rotation.y += .12 * ms / 1000.0
	frames.sort()
	ticks.sort()
	var med := frames[frames.size() / 2]
	var low1: float = frames[int(frames.size() * .99)]
	var result := {
		"machine": {"cpu": OS.get_processor_name(), "cores": OS.get_processor_count(), "gpu": RenderingServer.get_video_adapter_name(), "os": OS.get_name() + " " + OS.get_version()},
		"settings": {"render_size": "%dx%d" % [root.size.x, root.size.y], "method": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")), "mobile": game.mobile, "quality": game.quality},
		"load": {"survivors": session.team.size(), "structures": sv.structures.count(), "infected_on_feet": _standing(), "infected_total": sv.enemies.size(), "crowd_now": CrowdBodyS.count, "crowd_left": CrowdBodyS.left, "crowd_entered": CrowdBodyS.entered, "crowd_why": CrowdBodyS.left_why, "crowd_avg_on": snappedf(float(_crowd_sum) / maxf(float(_crowd_frames), 1.0), .1), "standing_avg_on": snappedf(float(_stand_sum) / maxf(float(_crowd_frames), 1.0), .1), "corpses": sv.corpses.size(), "blood_decals": session.blood().count() if session.blood() != null else 0, "pickups": sv.pickups.size(), "night": sv.night},
		"frames": frames.size(), "secs": secs,
		"fps_median": snappedf(1000.0 / med, .1), "fps_1pct_low": snappedf(1000.0 / low1, .1), "frame_median_ms": snappedf(med, .01), "frame_p99_ms": snappedf(low1, .01),
		"frame_worst_ms": snappedf(frames[frames.size() - 1], .01), "frames_over_25ms": frames.filter(func(f): return f > 25.0).size(), "frames_over_33ms": frames.filter(func(f): return f > 33.0).size(),
		"physics_tick_median_ms": snappedf(ticks[ticks.size() / 2], .01), "physics_tick_p99_ms": snappedf(ticks[int(ticks.size() * .99)], .01),
		"draw_calls_avg": draws / maxi(n_s, 1), "primitives_avg": prims / maxi(n_s, 1), "memory_static_peak_mb": snappedf(mem_peak, .1),
		"video_mem_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, .1),
		"state_bytes_per_sec_per_peer_median": bytes[bytes.size() / 2] if not bytes.is_empty() else 0,
		"long_frames": worst.slice(0, 20),
		"stalkers_end": _hunting(), "flyers_most": fly_most, "boss_flyers_most": boss_most,
	}
	print("SURVIVE_PERF ", JSON.stringify(result))
	if profile:
		var sp := {}
		for k2 in split_sum: sp[k2] = snappedf(float(split_sum[k2]) / maxf(n, 1), .01)
		sp["per_step_scripts"] = snappedf(float(split_sum.phys_scripts) / maxf(float(split_sum.steps), 1.0), .01)
		sp["per_step_engine"] = snappedf(float(split_sum.phys_engine) / maxf(float(split_sum.steps), 1.0), .01)
		print("SURVIVE_PERF_SPLIT ", JSON.stringify(sp))
		print("SURVIVE_PERF_ANATOMY ", JSON.stringify(_anatomy(anat)))
	if ab != "":
		var rows := {}
		for h in 2:
			var fr: Array = ab_frames[h]
			fr.sort()
			var sp2 := {}
			for k2 in ab_split[h]: sp2[k2] = snappedf(float(ab_split[h][k2]) / maxf(fr.size(), 1), .01)
			if sp2.has("steps"):
				sp2["per_step_scripts"] = snappedf(float(ab_split[h].phys_scripts) / maxf(float(ab_split[h].steps), 1.0), .01)
				sp2["per_step_engine"] = snappedf(float(ab_split[h].phys_engine) / maxf(float(ab_split[h].steps), 1.0), .01)
			rows["on" if h == 1 else "off"] = {"frames": fr.size(), "fps_median": snappedf(1000.0 / float(fr[fr.size() / 2]), .1) if not fr.is_empty() else 0.0,
				"fps_1pct_low": snappedf(1000.0 / float(fr[int(fr.size() * .99)]), .1) if not fr.is_empty() else 0.0, "split": sp2,
				"draw_calls": int(_ab_draws[h] / maxi(_ab_samples[h], 1))}
		print("SURVIVE_PERF_AB %s %s" % [ab, JSON.stringify(rows)])
	if prof != null:
		prof.dump("siege")
		prof.disarm()
	if "--draw-census" in OS.get_cmdline_user_args(): await _draw_census()
	# (`--tick-profile`: the host tick's parts, mean ms a tick over the window.)
	if not sv.tick_sums.is_empty():
		var rows: Array = []
		for label in sv.tick_sums: rows.append([label, snappedf(float(sv.tick_sums[label][0]) / maxf(float(sv.tick_sums[label][1]), 1.0), .001), int(sv.tick_sums[label][1])])
		rows.sort_custom(func(a, b) -> bool: return a[1] > b[1])
		print("SURVIVE_PERF_TICKS ", JSON.stringify(rows))
		var Fig: GDScript = load("res://scripts/coop/figure.gd")
		print("SURVIVE_PERF_SLIDES %.3f ms a tick, %d slides, %.1f us each" % [float(Fig.slide_us) / 1000.0 / maxf(float(sv.tick_sums.get("infected", [0, 1])[1]), 1.0), Fig.slide_n, float(Fig.slide_us) / maxf(Fig.slide_n, 1)])
	var f := FileAccess.open(out.path_join("perf.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(result, "\t"))
	f.close()
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join("perf_view.jpg"), .85)
	quit()

func _put(p: Dictionary) -> int:
	var st = sv.structures
	session.team[1].pos = st.transform_of(p).origin + Vector3(0, .1, 0) + (sv.origin - st.transform_of(p).origin).normalized() * 3.0
	return 1 if sv.try_place(1, p) == "" else 0

## 0.93: the new ones up and what they are doing: "hunters 4 (climb 1, dig 0, charge 1)".
func _hunting() -> String:
	var n := 0
	var c := {"climb": 0, "dig": 0, "charge": 0}
	for z in sv.enemies.values():
		if z.dead or not z.has_meta("sv_hunt"): continue
		n += 1
		for k in c:
			if z.has_meta(k): c[k] += 1
	var st := {12: 0, 13: 0, 14: 0, 15: 0}
	for z in sv.enemies.values():
		if not z.dead and st.has(int(z.get_meta("sv_st", 0))): st[int(z.get_meta("sv_st"))] += 1
	return "hunters %d (climb %d, dig %d, charge %d), flyers %d, shades %d, hurlers %d, boss flyers %d" % [n, c.climb, c.dig, c.charge, st[12], st[13], st[14], st[15]]

func _standing() -> int:
	var k := 0
	for z in sv.enemies.values():
		if not z.dead and z.hp > 0: k += 1
	return k

## What one game is sent in one state update (compressed, as session.send_state sends it).
func _state_bytes() -> int:
	var zombies := {}
	for k in sv.enemies:
		var z = sv.enemies[k]
		zombies[k] = [z.get_meta("kind"), z.position, z.rotation.y, z.anim_name]
	var packet := var_to_bytes([session.team, sv.pack_state(), zombies, Engine.get_physics_frames()]).compress(FileAccess.COMPRESSION_GZIP)
	return packet.size()
