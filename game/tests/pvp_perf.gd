extends SceneTree
## Survive the Night PvP (0.91): the frame rate of a full match on one game: the host and its squad AI on both sides,
## the round live (the preparation skipped), the camera walking the arena as a player would: at its own base, down the
## middle to the convoy, a turn there, out to the flank's lookout, on to the other side's base. Rendered and uncapped.
##   PC:    godot --path game --script res://tests/pvp_perf.gd -- --out=<dir> [--quality=0] [--size=12] [--speed=7]
##   phone: godot --path game --rendering-method gl_compatibility --script res://tests/pvp_perf.gd -- --mobile-test --render-size=1600x720 --quality=0 --out=<dir>
## `--size` is players a side (12: twenty-four survivors). `--still` keeps the camera at the convoy (no walk).
## Prints PVP_PERF lines (and writes perf.json): the machine, the settings, per leg and overall: median fps, 1% low,
## worst frame, frames over 10 / 16.7 / 25 ms, process / physics / render CPU / GPU times, draw calls, primitives.
## Every frame over 12 ms is printed as PVP_PERF_LONG with what was happening.
var game
var session
var pv
var out := "user://pvp_perf"
var size := 12
var quality := 0
var speed := 7.0
var still := false
var legs: Array = []
var long_frames: Array = []
## `--exp=a,b`: measurements with one thing switched off (not for play): nosun (the sun's shadow), nolamps (every
## lamp's shadow), nosim (live figures' hit boxes not moved by the pose), trees90 (trees drawn to 90 m), nohud.
var exp: PackedStringArray = []

func _experiments(first: bool) -> void:
	if exp.has("nosun") and pv._sun != null: pv._sun.shadow_enabled = false
	if exp.has("nolamps") and first:
		for l in game.find_children("*", "Light3D", true, false):
			if not l is DirectionalLight3D: (l as Light3D).shadow_enabled = false
	if exp.has("nosim"):
		for a in session.avatars.values():
			if is_instance_valid(a) and not a.dead and a.sim != null: a.sim.active = false
	if exp.has("trees90") and first:
		for mmi in pv.forest.find_children("*", "MultiMeshInstance3D", true, false):
			if (mmi as GeometryInstance3D).visibility_range_end > 100.0: (mmi as GeometryInstance3D).visibility_range_end = 90.0
	if exp.has("nohud") and first: pv.hud.visible = false
	if exp.has("nogun") and first:
		for v in game.find_children("*", "SubViewport", true, false):
			if str(v.get_path()).contains("GunView"): (v as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	if exp.has("noprepass") and first: ProjectSettings.set_setting("rendering/driver/depth_prepass/enable", false)
	if exp.has("notrees"):
		for key in pv.forest._chunks:
			var ch: Dictionary = pv.forest._chunks[key]
			if ch.made and is_instance_valid(ch.node) and not _exp_seen.has(ch.node.get_instance_id()):
				_exp_seen[ch.node.get_instance_id()] = true
				for mmi in ch.node.get_children():
					if mmi is MultiMeshInstance3D and (mmi as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: mmi.visible = false
	if exp.has("nobands") and first:
		for a in session.avatars.values():
			if is_instance_valid(a):
				for m in a.fighter_marks:
					if is_instance_valid(m): m.visible = false
	if exp.has("anim8"):
		for a in session.avatars.values():
			if is_instance_valid(a):
				a._lod_wait = 99.0
				a.anim_step = 8
	if exp.has("nofigs"):
		for a in session.avatars.values():
			if is_instance_valid(a): a.visible = false
		for a in pv.corpses:
			if is_instance_valid(a): a.visible = false
## `--profile`: where each frame went (bracketed by nodes that run first and last): the scripts' physics step, the
## physics engine's step, the scripts' process step, and what follows (the deferred calls, skeletons, the renderer).
var profile := false
var marks := {"ps": 0, "pe": 0, "s": 0, "e": 0, "pre": 0, "phys_scripts": 0.0, "phys_engine": 0.0, "proc": 0.0, "post": 0.0, "steps": 0, "flush": 0.0, "draw": 0.0}

## `--phys-split`: the physics step's scripts timed one by one (each given its own place in the order, a stamp between).
class Stamp extends Node:
	var stamps: Dictionary
	var key := ""
	func _physics_process(_d: float) -> void: stamps[key] = Time.get_ticks_usec()
var split_stamps := {}
var split_order: Array = []
var split_last := {}
func _phys_split_setup() -> void:
	var names := ["session.gd", "player.gd", "gun.gd", "grenade.gd", "blood.gd", "figure.gd"]
	var k := 0
	# (Everything left at the default place, 0, runs before the session: "default"; after the last, "rest".)
	var st_d := Stamp.new()
	st_d.stamps = split_stamps
	st_d.key = "default"
	st_d.process_physics_priority = 5
	root.add_child(st_d)
	split_order.append("default")
	for nm: String in names:
		k += 1
		for n in game.get_tree().root.find_children("*", "", true, false):
			var sc: Script = n.get_script()
			if sc != null and sc.resource_path.get_file() == nm: n.process_physics_priority = k * 10
		var st := Stamp.new()
		st.stamps = split_stamps
		st.key = nm
		st.process_physics_priority = k * 10 + 5
		root.add_child(st)
		split_order.append(nm)
	var st_r := Stamp.new()
	st_r.stamps = split_stamps
	st_r.key = "rest"
	st_r.process_physics_priority = 100000
	root.add_child(st_r)
	split_order.append("rest")
	var st0 := Stamp.new()
	st0.stamps = split_stamps
	st0.key = "start"
	st0.process_physics_priority = -100000
	root.add_child(st0)
func _phys_split_read() -> Array:
	var out: Array = []
	var last := int(split_stamps.get("start", 0))
	for nm: String in split_order:
		var t := int(split_stamps.get(nm, last))
		out.append("%s=%.1f" % [nm.get_basename(), (t - last) / 1000.0])
		last = t
	return out

class Mark extends Node:
	var cb: Callable
	func _process(_d: float) -> void: cb.call(false)
	func _physics_process(_d: float) -> void: cb.call(true)

func _mark(physics: bool, which: String) -> void:
	var now := Time.get_ticks_usec()
	match which:
		"start":
			if physics:
				# (Before the first step of a frame: what followed the last process step was the renderer's.)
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

func _initialize() -> void: run.call_deferred()

func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name): return a.trim_prefix("--%s=" % name)
	return fallback

func run() -> void:
	out = _arg("out", out)
	size = int(_arg("size", str(size)))
	quality = int(_arg("quality", str(quality)))
	speed = float(_arg("speed", str(speed)))
	still = "--still" in OS.get_cmdline_user_args()
	profile = "--profile" in OS.get_cmdline_user_args()
	# (`--front`: the window kept in front, as a player's game is: Windows gives a window behind others less.)
	if "--front" in OS.get_cmdline_user_args():
		root.always_on_top = true
		DisplayServer.window_move_to_foreground()
		root.grab_focus()
	DirAccess.make_dir_recursive_absolute(out)
	var rs := _arg("render-size", "1920x1080").split("x")
	root.size = Vector2i(int(rs[0]), int(rs[1]))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	# (As the boot does: every weapon's model read once, so a pickup mid-play reads nothing.)
	for w: String in InteriorArsenal.WEAPONS: InteriorArsenal.scene(w)
	session = game.coop
	session.set_kind("pvp")
	session.rules.size = size
	session.rules.prep = 15
	session.rules.time = 900
	session.rules.score = 50
	session.host()
	session.fill_bots()
	session.start_game()
	var until := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < until and not (session.active and session.mission != null and session.mission.get("round_no") == 1): await process_frame
	pv = session.mission
	game._apply_quality(quality)
	_uncap()
	# (`--prep`: the preparation measured first, at the base, as it is played: the AI building, figures made.)
	var prep_leg := "--prep" in OS.get_cmdline_user_args()
	for i in (2 if prep_leg else 20): await process_frame
	if not prep_leg: pv.debug_command(1, "live")
	if profile:
		for which in ["start", "end"]:
			var m := Mark.new()
			m.name = "Perf mark " + which
			m.process_priority = -1000000 if which == "start" else 1000000
			m.process_physics_priority = -1000000 if which == "start" else 1000000
			m.cb = _mark.bind(which)
			root.add_child(m)
		session.timing = true
		RenderingServer.frame_pre_draw.connect(func():
			marks.pre = Time.get_ticks_usec()
			if int(marks.e) > 0: marks.flush += (int(marks.pre) - int(marks.e)) / 1000.0)
		RenderingServer.frame_post_draw.connect(func():
			if int(marks.pre) > 0: marks.draw += (Time.get_ticks_usec() - int(marks.pre)) / 1000.0)
	var side: int = session.side_of(1)
	var s := 1.0 if side == 0 else -1.0
	var f = pv.forest
	var base: Vector2 = f.BASES[side]
	# The walk (local arena x, z): own base, down the middle, the convoy, the flank's lookout, the other base.
	var pts: Array = [base + Vector2(0, 14) * s, Vector2(0, -12) * s, Vector2(-108, -6) * s, Vector2(-40, 96) * s, Vector2(0, 110) * s]
	var p: InteriorPlayer = game.player
	p.noclip = true
	var at := _ground(pts[0])
	_place(p, at, Vector2(0, 1) * s)
	# Settle: everyone on their way (5 s), then measure.
	await create_timer(5.0).timeout
	_uncap()
	if profile: _census()
	if "--phys-split" in OS.get_cmdline_user_args(): _phys_split_setup()
	if "--shots" in OS.get_cmdline_user_args():
		await _shots(p)
		quit(0)
		return
	exp = _arg("exp", "").split(",")
	_experiments(true)
	# (`-d` and `--script-profile`: the engine's own script profiler prints the busiest functions every second.)
	if "--script-profile" in OS.get_cmdline_user_args() and EngineDebugger.is_active():
		EngineDebugger.profiler_enable("scripts", true)
		print("PVP_PERF script profiler on")
	var plan: Array = []
	if still:
		plan.append(["convoy (still)", 40.0, pts[1], pts[1]])
	else:
		plan.append(["own base", 8.0, pts[0], pts[0]])
		plan.append(["down the middle", pts[0].distance_to(pts[1]) / speed, pts[0], pts[1]])
		plan.append(["at the convoy", 10.0, pts[1], pts[1]])
		plan.append(["to the flank", pts[1].distance_to(pts[2]) / speed, pts[1], pts[2]])
		plan.append(["over the ridge", pts[2].distance_to(pts[3]) / speed, pts[2], pts[3]])
		plan.append(["their base", pts[3].distance_to(pts[4]) / speed, pts[3], pts[4]])
	if prep_leg and not still: plan.push_front(["preparation", float(session.rules.prep) - 2.0, pts[0], pts[0]])
	var all := _new_leg("all")
	var yaw_spin := 0.0
	for leg: Array in plan:
		var L := _new_leg(str(leg[0]))
		var t0 := Time.get_ticks_usec()
		var last := t0
		var secs: float = maxf(float(leg[1]), 1.0)
		var a: Vector2 = leg[2]
		var b: Vector2 = leg[3]
		while true:
			await process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - last) / 1000.0
			last = now
			var k := clampf((now - t0) / 1000000.0 / secs, 0.0, 1.0)
			var here: Vector2 = a.lerp(b, k)
			var dir: Vector2 = (b - a).normalized() if a.distance_to(b) > 1.0 else Vector2(sin(yaw_spin), cos(yaw_spin))
			if a.distance_to(b) <= 1.0: yaw_spin += ms / 1000.0 * .6
			_place(p, _ground(here), dir)
			# (The host's survivor is the camera: kept on its feet, the round kept live.)
			if session.team.has(1) and int(session.team[1].hp) < 120: session.team[1].hp = 200
			if pv.rphase == "prep" and L.name != "preparation": pv.debug_command(1, "live")
			if not exp.is_empty(): _experiments(false)
			_sample(L, ms)
			_sample(all, ms)
			for c in pv.corpses:
				if is_instance_valid(c) and c.skeleton != null and not _drawn.has(c.get_instance_id()):
					_drawn[c.get_instance_id()] = {}
					c.skeleton.skeleton_updated.connect(_keep_drawn.bind(c))
			# (Kept, printed at the end: a print a frame was itself most of a millisecond.)
			if ms > 16.7:
				var lf: Array = [snappedf(ms, .1), L.name, Engine.get_physics_frames(), pv.corpses.size(), pv.round_no, pv.rphase]
				if profile:
					for k2 in ["phys_scripts", "phys_engine", "proc", "post", "flush", "draw", "steps"]: lf.append(snappedf(float(marks[k2]), .1))
				if not split_order.is_empty(): lf.append(" ".join(_phys_split_read()))
				long_frames.append(lf)
			if profile:
				for k2 in ["phys_scripts", "phys_engine", "proc", "post", "flush", "draw"]: marks[k2] = 0.0
				marks.steps = 0
			if k >= 1.0: break
		legs.append(_sum(L))
		print("PVP_PERF_LEG ", JSON.stringify(legs[-1]))
	var result := {
		"machine": {"cpu": OS.get_processor_name(), "cores": OS.get_processor_count(), "gpu": RenderingServer.get_video_adapter_name()},
		"settings": {"render_size": "%dx%d" % [root.size.x, root.size.y], "method": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")), "mobile": game.mobile, "quality": game.quality,
			"scale_end": game.get_viewport().scaling_3d_scale, "players": session.team.size()},
		"all": _sum(all), "legs": legs,
		"load": {"rounds": pv.round_no, "score": pv.score, "corpses": pv.corpses.size(), "drops": pv.drops.size(), "structures": pv.structures.count(), "chunks_made": pv.forest.chunks_made(),
			"bot_rounds_flown": session.bots.rounds_flown, "blood": session.blood().count() if session.blood() != null else 0},
	}
	# The dead: what is drawn must lie where their bodies lie (0.38's frozen corpses).
	# (The final pose is only to be had as it is sent to the skin: `skeleton_updated`, kept for each body.)
	var rest := {"bodies": 0, "worst_gap_m": 0.0, "never_drawn": 0}
	for c in pv.corpses:
		if not is_instance_valid(c) or c.skeleton == null: continue
		rest.bodies += 1
		var seen: Dictionary = _drawn.get(c.get_instance_id(), {})
		if seen.is_empty():
			rest.never_drawn += 1
			continue
		for bone: String in c.bodies:
			var body := c.bodies[bone] as PhysicalBone3D
			if body == null or not seen.has(bone): continue
			var held: Vector3 = (body.global_transform * body.body_offset.affine_inverse()).origin
			var gap: float = (seen[bone] as Vector3).distance_to(held)
			rest.worst_gap_m = maxf(float(rest.worst_gap_m), gap)
	print("PVP_PERF_REST ", JSON.stringify(rest))
	long_frames.sort_custom(func(a, b): return a[0] > b[0])
	for lf in long_frames.slice(0, 40): print("PVP_PERF_LONG ", JSON.stringify(lf))
	result["long_frames"] = long_frames.size()
	print("PVP_PERF ", JSON.stringify(result))
	var fl := FileAccess.open(out.path_join("perf.json"), FileAccess.WRITE)
	fl.store_string(JSON.stringify(result, "\t"))
	fl.close()
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join("perf_view.jpg"), .85)
	quit()

func _uncap() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(game.get_viewport().get_viewport_rid(), true)

## `--shots`: close views of a figure of each side (what they wear, their bands) and of one that has fallen.
func _shots(p: InteriorPlayer) -> void:
	var me: int = session.side_of(1)
	var picks := {}
	for id: int in session.avatars:
		var a = session.avatars[id]
		if not is_instance_valid(a) or a.dead: continue
		var key := "friend" if session.side_of(id) == me else "foe"
		if not picks.has(key): picks[key] = a
	var n := 0
	for key: String in picks:
		var a: Node3D = picks[key]
		for k in 3:
			var yaw: float = a.global_rotation.y + float([0.0, 2.4, -2.0][k])
			var off := Vector3(-sin(yaw), 0, -cos(yaw)) * 2.2
			var at := a.global_position + off
			p.global_position = Vector3(at.x, a.global_position.y - .25, at.z)
			p.rotation.y = atan2(-(a.global_position.x - at.x), -(a.global_position.z - at.z))
			p.reset_physics_interpolation()
			for f in 3: await process_frame
			p.global_position = Vector3(at.x, a.global_position.y - .25, at.z) + (a.global_position - a.global_position)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("shot_%s_%d.png" % [key, k]))
			n += 1
	# The bands, old (three rings on bone attachments, as before 0.91) and new (one skinned mesh), on one figure held
	# still, from the same two spots.
	if picks.has("friend"):
		var a: Node3D = picks.friend
		a.process_mode = Node.PROCESS_MODE_DISABLED
		var colour: Color = session.SIDE_COLOURS[me]
		var sk: Skeleton3D = a.skeleton
		for bn in ["upper_arm.L", "upper_arm.R", "head"]:
			var bi := sk.find_bone(bn)
			print("PVP_PERF_BAND bone %s idx %d rest %s pose %s parent %d" % [bn, bi, sk.get_bone_global_rest(bi).origin, sk.get_bone_global_pose(bi).origin, sk.get_bone_parent(bi)])
		var bm: MeshInstance3D = a.fighter_marks[0]
		print("PVP_PERF_BAND mesh aabb %s skin binds %d %s skeleton %s" % [bm.mesh.get_aabb(), bm.skin.get_bind_count(), [bm.skin.get_bind_name(0), bm.skin.get_bind_bone(0)], bm.skeleton])
		for which in ["new", "old"]:
			if which == "old":
				for m in a.fighter_marks:
					if is_instance_valid(m): m.free()
				a.fighter_marks.clear()
				_old_bands(a, colour)
			for k in 2:
				var side: Vector3 = a.global_basis.x * (1.0 if k == 0 else -1.0)
				var at: Vector3 = a.global_position + side * 1.1 - a.global_basis.z * .5
				p.global_position = at + Vector3.DOWN * .1
				p.rotation.y = atan2(-(a.global_position.x - at.x), -(a.global_position.z - at.z))
				p.reset_physics_interpolation()
				for f in 4: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join("bands_%s_%d.png" % [which, k]))
		a.process_mode = Node.PROCESS_MODE_INHERIT
	# A fallen one: the first that lies at rest.
	pv.debug_command(1, "live")
	for id: int in session.avatars.keys():
		if session.side_of(id) == me: continue
		pv._die(1, id, "chest", Vector3(0, 0, 1), "ar15", 80.0)
		break
	for f in 150: await process_frame
	for c in pv.corpses:
		if not is_instance_valid(c): continue
		var at: Vector3 = c.where() + Vector3(1.6, 0, 1.2)
		p.global_position = Vector3(at.x, c.where().y - 1.2, at.z)
		p.rotation.y = atan2(-(c.where().x - at.x), -(c.where().z - at.z))
		p.reset_physics_interpolation()
		for f in 4: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("shot_fallen.png"))
		print("PVP_PERF_SHOT fallen")
		break
	print("PVP_PERF_SHOTS %d in %s" % [n, out])

func _old_bands(a, colour: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = .85
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = .12
	for spec in [["upper_arm.L",.062,.075,.13],["upper_arm.R",.062,.075,.13],["head",.117,.036,.118]]:
		if a.skeleton.find_bone(str(spec[0]))<0: continue
		var hold := BoneAttachment3D.new()
		hold.bone_name = str(spec[0])
		a.skeleton.add_child(hold)
		var ring := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = float(spec[1])
		cyl.bottom_radius = float(spec[1])
		cyl.height = float(spec[2])
		cyl.radial_segments = 14
		cyl.rings = 1
		cyl.cap_top = false
		cyl.cap_bottom = false
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		ring.mesh = cyl
		ring.material_override = m
		ring.position = Vector3(0,float(spec[3]),0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hold.add_child(ring)
		a.fighter_marks.append(hold)

func _ground(local: Vector2) -> Vector3:
	return pv.forest.to_world(local)

func _place(p: InteriorPlayer, at: Vector3, dir: Vector2) -> void:
	p.global_position = at + Vector3.UP * .05
	p.velocity = Vector3.ZERO
	p.rotation.y = atan2(-dir.x, -dir.y)

func _new_leg(label: String) -> Dictionary:
	return {"name": label, "frames": PackedFloat32Array(), "proc": PackedFloat32Array(), "phys": PackedFloat32Array(), "cpu": PackedFloat32Array(), "gpu": PackedFloat32Array(),
		"draws": 0, "prims": 0, "objects": 0, "n": 0, "m_phys_scripts": 0.0, "m_phys_engine": 0.0, "m_proc": 0.0, "m_post": 0.0, "m_steps": 0, "m_flush": 0.0, "m_draw": 0.0}

## What is in the tree: nodes that process (by script or class), skeletons, meshes, lights, bodies.
var _drawn := {}
var _exp_seen := {}
func _keep_drawn(c) -> void:
	if not is_instance_valid(c): return
	var seen: Dictionary = _drawn[c.get_instance_id()]
	for bone: String in c.bodies:
		var bi: int = c.skeleton.find_bone(bone)
		if bi >= 0: seen[bone] = (c.skeleton.global_transform * c.skeleton.get_bone_global_pose(bi)).origin

func _census() -> void:
	# (One figure, taken apart: what it draws and what it carries.)
	for a in session.avatars.values():
		if not is_instance_valid(a): continue
		var f := {"meshes": 0, "skinned": 0, "surfaces": 0, "skinned_surfaces": 0, "shadow_casters": 0, "lights": 0, "bone_attach": 0, "phys_bones": 0, "label3d": 0, "audio": 0, "nodes": 0, "particles": 0}
		var names: Array = []
		for n in a.find_children("*", "", true, false):
			f.nodes += 1
			if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree():
				var mi := n as MeshInstance3D
				f.meshes += 1
				var sc := mi.mesh.get_surface_count() if mi.mesh != null else 0
				f.surfaces += sc
				if mi.skin != null or mi.skeleton != NodePath(""):
					f.skinned += 1
					f.skinned_surfaces += sc
				if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: f.shadow_casters += 1
				names.append("%s%s(%d)" % [mi.name, "*" if mi.skin != null else "", sc])
			if n is Light3D and (n as Light3D).is_visible_in_tree(): f.lights += 1
			if n is BoneAttachment3D: f.bone_attach += 1
			if n is PhysicalBone3D: f.phys_bones += 1
			if n is Label3D: f.label3d += 1
			if n is AudioStreamPlayer3D: f.audio += 1
			if n is GPUParticles3D or n is CPUParticles3D: f.particles += 1
		print("PVP_PERF_FIGURE ", JSON.stringify(f), " ", " ".join(names))
		break
	var by := {}
	var counts := {"nodes": 0, "skeletons": 0, "mesh_instances": 0, "visible_meshes": 0, "lights": 0, "shadow_lights": 0, "rigid": 0, "physical_bones": 0, "anim_players": 0, "anim_trees": 0, "multimesh": 0, "audio": 0, "particles": 0, "areas": 0, "char_bodies": 0}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children(true))
		counts.nodes += 1
		var label := n.get_class()
		var sc: Script = n.get_script()
		if sc != null and sc.resource_path != "": label = sc.resource_path.get_file()
		var flags := ""
		if n.can_process():
			if n.is_processing(): flags += "p"
			if n.is_physics_processing(): flags += "P"
			if n.is_processing_internal(): flags += "i"
			if n.is_physics_processing_internal(): flags += "I"
		if flags != "":
			var key := label + " [" + flags + "]"
			by[key] = int(by.get(key, 0)) + 1
			if (int(by[key]) == 1 and not label in ["figure.gd", "Control"]) or (label in ["Skeleton3D", "AnimationPlayer", "GPUParticles3D"] and int(by[key]) <= 16): print("PVP_PERF_PROC_PATH %s %s" % [key, str(n.get_path())])
		if n is Skeleton3D: counts.skeletons += 1
		if n is MeshInstance3D:
			counts.mesh_instances += 1
			if (n as MeshInstance3D).is_visible_in_tree(): counts.visible_meshes += 1
		if n is Light3D and (n as Light3D).is_visible_in_tree():
			counts.lights += 1
			if (n as Light3D).shadow_enabled: counts.shadow_lights += 1
		if n is RigidBody3D: counts.rigid += 1
		if n is PhysicalBone3D: counts.physical_bones += 1
		if n is AnimationPlayer: counts.anim_players += 1
		if n is AnimationTree: counts.anim_trees += 1
		if n is MultiMeshInstance3D: counts.multimesh += 1
		if n is AudioStreamPlayer3D or n is AudioStreamPlayer: counts.audio += 1
		if n is GPUParticles3D or n is CPUParticles3D: counts.particles += 1
		if n is Area3D: counts.areas += 1
		if n is CharacterBody3D: counts.char_bodies += 1
	var rows: Array = []
	for k in by: rows.append([k, by[k]])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	print("PVP_PERF_CENSUS ", JSON.stringify(counts))
	print("PVP_PERF_PROCESSING ", JSON.stringify(rows))
	print("PVP_PERF_PHYSICS active %d  pairs %d  islands %d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])

func _sample(L: Dictionary, ms: float) -> void:
	# (A phone's game caps itself at 30 when its window loses focus, interior.gd `tune`: a click elsewhere on this PC.)
	if Engine.max_fps != 0: _uncap()
	var vp: RID = game.get_viewport().get_viewport_rid()
	L.frames.append(ms)
	L.proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	L.phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	L.cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
	L.gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	L.draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	L.prims += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	L.objects += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	L.n += 1
	if profile:
		for k in ["phys_scripts", "phys_engine", "proc", "post", "flush", "draw"]: L["m_" + k] += float(marks[k])
		L.m_steps += int(marks.steps)
		if not L.has("stepped"):
			L.stepped = PackedFloat32Array()
			L.flat = PackedFloat32Array()
		if int(marks.steps) > 0: L.stepped.append(ms)
		else: L.flat.append(ms)

static func _med(a: PackedFloat32Array) -> float:
	if a.is_empty(): return 0.0
	var s := a.duplicate()
	s.sort()
	return s[s.size() / 2]

static func _pct(a: PackedFloat32Array, q: float) -> float:
	if a.is_empty(): return 0.0
	var s := a.duplicate()
	s.sort()
	return s[mini(int(s.size() * q), s.size() - 1)]

func _sum(L: Dictionary) -> Dictionary:
	var fr: PackedFloat32Array = L.frames
	var n := maxi(int(L.n), 1)
	var over := func(lim: float) -> int:
		var c := 0
		for v in fr:
			if v > lim: c += 1
		return c
	return {"leg": L.name, "frames": fr.size(), "fps_median": snappedf(1000.0 / maxf(_med(fr), .01), .1), "fps_1pct_low": snappedf(1000.0 / maxf(_pct(fr, .99), .01), .1),
		"frame_median_ms": snappedf(_med(fr), .01), "frame_p99_ms": snappedf(_pct(fr, .99), .01), "frame_worst_ms": snappedf(_pct(fr, 1.0), .01),
		"over_10ms": over.call(10.0), "over_16ms": over.call(16.7), "over_25ms": over.call(25.0),
		"process_ms": snappedf(_med(L.proc), .01), "physics_ms": snappedf(_med(L.phys), .01), "physics_p99_ms": snappedf(_pct(L.phys, .99), .01),
		"render_cpu_ms": snappedf(_med(L.cpu), .01), "gpu_ms": snappedf(_med(L.gpu), .01), "gpu_p99_ms": snappedf(_pct(L.gpu, .99), .01),
		"draws": int(L.draws) / n, "prims": int(L.prims) / n, "objects": int(L.objects) / n,
		"by_step": {} if not L.has("stepped") else {"with_step_median_ms": snappedf(_med(L.stepped), .01), "with_step_p90_ms": snappedf(_pct(L.stepped, .9), .01), "without_median_ms": snappedf(_med(L.flat), .01),
			"without_p90_ms": snappedf(_pct(L.flat, .9), .01), "with_step_share": snappedf(float(L.stepped.size()) / maxf(L.stepped.size() + L.flat.size(), 1), .01)},
		"mean_frame_ms": snappedf(_mean(fr), .01), "split_ms_per_frame": {"phys_scripts": snappedf(float(L.m_phys_scripts) / n, .01), "phys_engine": snappedf(float(L.m_phys_engine) / n, .01),
			"process": snappedf(float(L.m_proc) / n, .01), "post_render": snappedf(float(L.m_post) / n, .01), "of_it_flush": snappedf(float(L.m_flush) / n, .01), "of_it_draw": snappedf(float(L.m_draw) / n, .01), "steps_per_frame": snappedf(float(L.m_steps) / n, .01)}}

static func _mean(a: PackedFloat32Array) -> float:
	var t := 0.0
	for v in a: t += v
	return t / maxf(a.size(), 1)
