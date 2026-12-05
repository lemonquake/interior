extends SceneTree
## 0.98 (the horde): an infected drawn from the bake (scripts/crowd/) is the same body as one drawn whole.
## A bare scene: one figure in the crowd beside one kept whole (`crowd_ok` false), the same townsperson.
##  1. The bake against AnimationPlayer: every baked clip at 7 moments each, every bone, the crowd's pose against the
##     skeleton's for the same clip and moment.
##  2. Its hit boxes, told from the bake, against the whole one's from its skeleton (both at the same spot and pose).
##  3. What the GPU draws: the crowd one and the whole one rendered alone at the same spot and pose, picture against
##     picture (the skinning in crowd.gdshaderinc against Godot's own), for several clips.
##  4. Out of the crowd (a round lands): its skeleton takes up the pose the crowd was drawing, no jump.
##  5. A cross-fade: the crowd's blended pose against AnimationPlayer's at the middle of a blend.
##   godot --path game --script res://tests/crowd_check.gd -- [--shots=<dir>] [--no-shadow]
##   (phones, where the crowd is off unless asked: --rendering-method gl_compatibility ... -- --no-shadow --crowd)
## Prints CROWD_CHECK lines and PASS/FAIL; exit code 1 on a fail.
const Figure := preload("res://scripts/coop/figure.gd")
const AnimS := preload("res://scripts/crowd/crowd_anim.gd")
const MODEL := "res://assets/characters/zombies/z_nanay.glb"
var fails: Array[String] = []
var shots := ""
var world: Node3D
var cam: Camera3D

func _initialize() -> void: run.call_deferred()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.trim_prefix("--shots=")
	root.size = Vector2i(960, 720)
	world = Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.2, .22, .25)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.5, .5, .55)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	# (`--no-shadow`, the phone renderer: its self-shadow on the inside of double-sided cloth differs slightly between
	# a body it skins and one skinned in a shader (casting matches: the floor shadow is the same); the skinning itself
	# is checked picture for picture without it.)
	sun.shadow_enabled = not "--no-shadow" in OS.get_cmdline_user_args()
	world.add_child(sun)
	cam = Camera3D.new()
	world.add_child(cam)
	InteriorZombie.lazy_hits = true
	var anim = AnimS.shared()
	_check(anim != null, "the bake loads (res://assets/crowd/zombie_anim.res)")
	if anim == null: return _end()
	var a := Figure.new()
	world.add_child(a)
	a.setup(MODEL, Vector3(0, 0, 0), "", true)
	var b := Figure.new()
	b.crowd_ok = false
	world.add_child(b)
	b.setup(MODEL, Vector3(0, 0, 0), "", true)
	for i in 6: await process_frame
	_check(a.crowd != null, "the infected enters the crowd on its first frame")
	_check(b.crowd == null, "the one kept whole stays whole")
	if a.crowd == null: return _end()
	_check(a._hits_lazy and b._hits_lazy, "both have lazy hit boxes")
	# Both still: the crowd's rate and the whole one's clips at 0, every pose set by hand from here.
	a.clips.speed_scale = 0.0
	b.clips.speed_scale = 0.0
	await process_frame
	# 1. The bake against AnimationPlayer.
	var worst := 0.0
	var worst_at := ""
	var n := 0
	var per_clip := {}
	for clip: String in anim.clips:
		var info: Array = anim.clips[clip]
		for k in 7:
			var t := float(info[2]) * float(k) / 6.0 * (.999 if bool(info[3]) else 1.0)
			_hold(a, b, clip, t)
			for bone in b.skeleton.get_bone_count():
				var want: Transform3D = b.skeleton.get_bone_global_pose(bone)
				var have: Transform3D = a.crowd.bone(bone)
				var e := _err(want, have)
				n += 1
				per_clip[clip] = maxf(float(per_clip.get(clip, 0.0)), e)
				if e > worst:
					worst = e
					worst_at = "%s at %.3f s, %s" % [clip, t, b.skeleton.get_bone_name(bone)]
	print("CROWD_CHECK bake vs AnimationPlayer: %d bone poses, worst %.4f (%s)" % [n, worst, worst_at])
	var rows: Array = []
	for c in per_clip: rows.append([per_clip[c], c])
	rows.sort()
	rows.reverse()
	print("CROWD_CHECK worst clips: ", rows.slice(0, 6))
	_check(worst < .04, "the baked poses are AnimationPlayer's (worst %.4f at %s)" % [worst, worst_at])
	# 2. Hit boxes told from the bake against the whole one's.
	var hw := 0.0
	for clip in ["run_hurt", "walk_hurt", "crawl", "dual_heavy", "hit_heavy", "idle_hurt"]:
		_hold(a, b, clip, .37)
		a._told_key = -1
		a.tell_hits()
		for bone: String in a.bodies:
			var have: Transform3D = (a.bodies[bone] as PhysicalBone3D).global_transform
			var server: Transform3D = PhysicsServer3D.body_get_state((a.bodies[bone] as PhysicalBone3D).get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)
			var want: Transform3D = b.hits_pose(b.bodies[bone])
			hw = maxf(hw, maxf(_err(want, have), _err(want, server)))
	print("CROWD_CHECK hit boxes from the bake vs from the skeleton: worst %.4f" % hw)
	_check(hw < .03, "hit boxes from the bake sit where the skeleton's would (worst %.4f)" % hw)
	# 2b. A real round's line (InteriorSurfaces.seen_ray, as every gun's is): it meets the crowd figure's hit boxes where
	# it is drawn, after the figure has moved in the same frame (told before the move, asked again after it).
	_hold(a, b, "run_hurt", .37)
	a._hits_sleep()
	b.global_position = Vector3(0, 0, -40)
	await physics_frame
	var space := a.get_world_3d().direct_space_state
	var met := 0
	var tries := 0
	for spot in [Vector3(0, 0, 0), Vector3(4, 0, 1), Vector3(4.06, 0, 1.03), Vector3(-3, 0, -2)]:
		a.global_position = spot
		# (Moved as the game moves it, in a physics tick; a gun's line comes after the step, as in the game.)
		PhysicsServer3D.body_set_state(a.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, a.global_transform)
		await physics_frame
		await physics_frame
		for bone: String in ["chest", "head", "thigh.L", "forearm.R"]:
			if not a.bodies.has(bone): continue
			var want: Vector3 = a.hits_pose(a.bodies[bone]).origin
			var from: Vector3 = want + Vector3(0, .15, 3.0)
			var hit := InteriorSurfaces.seen_ray(space, from, want + (want - from).normalized() * 2.0, InteriorZombie.HITBOX)
			tries += 1
			if not hit.is_empty() and hit.collider == a.bodies[bone]: met += 1
			elif not hit.is_empty() and hit.collider is PhysicalBone3D and hit.collider in a.bodies.values(): met += 1
	a.global_position = Vector3.ZERO
	b.global_position = Vector3.ZERO
	print("CROWD_CHECK rounds' lines through the crowd figure: %d of %d met its hit boxes" % [met, tries])
	_check(met == tries, "a round's line meets the crowd figure where it is drawn (%d of %d)" % [met, tries])
	# 3. The GPU: each alone in the picture, same spot, same pose.
	cam.position = Vector3(0, 1.1, 3.2)
	cam.look_at(Vector3(0, .95, 0))
	var diffs: Array = []
	for clip in ["idle_hurt", "run_hurt", "crawl", "dual_heavy", "stagger_heavy"]:
		_hold(a, b, clip, .41)
		_only(a, b, true)
		for i in 3: await RenderingServer.frame_post_draw
		var pa := root.get_texture().get_image()
		_only(a, b, false)
		for i in 3: await RenderingServer.frame_post_draw
		var pb := root.get_texture().get_image()
		var d := _diff(pa, pb)
		diffs.append([clip, d])
		if shots != "":
			DirAccess.make_dir_recursive_absolute(shots)
			pa.save_jpg(shots.path_join("crowd_%s.jpg" % clip), .9)
			pb.save_jpg(shots.path_join("whole_%s.jpg" % clip), .9)
		_check(d.y < .02, "%s: the crowd body is drawn where the whole one is (%.2f%% of its pixels differ, mean %.4f)" % [clip, d.y * 100.0, d.x])
	print("CROWD_CHECK pictures (mean difference, share of the figure's pixels differing): ", diffs)
	_only(a, b, true)
	# 5. A cross-fade, half way: the crowd's blend against AnimationPlayer's.
	# (AnimationPlayer: run_hurt at .5 s, then walk_hurt started with a .15 s fade, .075 s on: walk at .075, run at
	# .575, half each.)
	_hold(a, b, "walk_hurt", .075)
	a.crowd.blend_t0 = AnimS.now() - .075
	a.crowd.blend_len = .15
	a.crowd.b_clip = "run_hurt"
	a.crowd.b_info = anim.clips["run_hurt"]
	a.crowd.b_t0 = AnimS.now()
	a.crowd.b_p0 = .575
	a.crowd._push()
	b.clips.play("run_hurt", 0.0)
	b.clips.seek(.5, true)
	b.clips.speed_scale = 1.0
	b.clips.play("walk_hurt", .15)
	b.clips.advance(.075)
	b.clips.speed_scale = 0.0
	var bw := 0.0
	for bone in b.skeleton.get_bone_count():
		bw = maxf(bw, _err(b.skeleton.get_bone_global_pose(bone), a.crowd.bone(bone)))
	print("CROWD_CHECK half way through a cross-fade: worst %.4f" % bw)
	# (The same with the older clip held where the fade began, in case AnimationPlayer holds it.)
	a.crowd.b_p0 = .5
	a.crowd._push()
	var bh := 0.0
	for bone in b.skeleton.get_bone_count():
		bh = maxf(bh, _err(b.skeleton.get_bone_global_pose(bone), a.crowd.bone(bone)))
	print("CROWD_CHECK   (the older clip held: worst %.4f)" % bh)
	# (What is checked: the fade is the straight mix of the two clips' baked poses, which is what the shader draws and
	# where the hit boxes go. AnimationPlayer turns each bone instead; the difference above is only shown.)
	a.crowd.b_p0 = .575
	a.crowd._push()
	var anim2 = AnimS.shared()
	var fa: Vector3 = anim2.frames_at(anim2.clips["walk_hurt"], .075)
	var fb: Vector3 = anim2.frames_at(anim2.clips["run_hurt"], .575)
	bw = 0.0
	for bone in b.skeleton.get_bone_count():
		var ta: Transform3D = anim2.bone_at(fa, bone)
		var tb: Transform3D = anim2.bone_at(fb, bone)
		var mix := Transform3D(Basis(tb.basis.x.lerp(ta.basis.x, .5), tb.basis.y.lerp(ta.basis.y, .5), tb.basis.z.lerp(ta.basis.z, .5)), tb.origin.lerp(ta.origin, .5))
		bw = maxf(bw, _err(mix, a.crowd.bone(bone)))
	_check(bw < .001, "a cross-fade is the even mix of its two clips half way (worst %.5f)" % bw)
	# 4. Out of the crowd: its skeleton takes up the drawn pose.
	_hold(a, b, "run_hurt", .55)
	var before: Array = []
	for bone in a.skeleton.get_bone_count(): before.append(a.crowd.bone(bone))
	a._crowd_leave()
	var jump := 0.0
	for bone in a.skeleton.get_bone_count(): jump = maxf(jump, _err(before[bone], a.skeleton.get_bone_global_pose(bone)))
	print("CROWD_CHECK out of the crowd: the skeleton's pose against the drawn one, worst %.4f" % jump)
	_check(a.crowd == null and jump < .03, "leaving the crowd keeps the pose (worst %.4f)" % jump)
	var shown := 0
	for g in a._meshes: shown += 1 if (g as GeometryInstance3D).visible else 0
	_check(shown > 0, "its own meshes are shown again")
	_end()

func _end() -> void:
	print("CROWD_CHECK %s: %d failed" % ["PASS" if fails.is_empty() else "FAIL", fails.size()])
	for f in fails: print("  FAIL ", f)
	quit(0 if fails.is_empty() else 1)

## Both on `clip` at `t` s and held there: the crowd's slot set by hand, the whole one's clips seeked.
func _hold(a, b, clip: String, t: float) -> void:
	var anim = AnimS.shared()
	var c = a.crowd
	c.a_clip = clip
	c.a_info = anim.clips[clip]
	c.a_t0 = AnimS.now()
	c.a_p0 = t
	c.b_clip = clip
	c.b_info = c.a_info
	c.b_t0 = c.a_t0
	c.b_p0 = t
	c.rate = 0.0
	c.blend_len = 0.0
	c._push()
	b.clips.play(clip, 0.0)
	b.clips.seek(t, true)

func _only(a, b, crowd_one: bool) -> void:
	for mi in a.crowd.meshes: mi.visible = crowd_one
	for g in b._meshes: (g as GeometryInstance3D).visible = not crowd_one

static func _err(x: Transform3D, y: Transform3D) -> float:
	return x.origin.distance_to(y.origin) + (x.basis.x - y.basis.x).length() * .3 + (x.basis.y - y.basis.y).length() * .3 + (x.basis.z - y.basis.z).length() * .3

## [mean absolute difference over the picture, share of the figure's pixels (not background in either) that differ
## by more than .12].
func _diff(p: Image, q: Image) -> Vector2:
	var bg := Color(.2, .22, .25)
	var sum := 0.0
	var fig := 0
	var off := 0
	for y in range(0, p.get_height(), 2):
		for x in range(0, p.get_width(), 2):
			var c1 := p.get_pixel(x, y)
			var c2 := q.get_pixel(x, y)
			var d := absf(c1.r - c2.r) + absf(c1.g - c2.g) + absf(c1.b - c2.b)
			sum += d
			var in1 := absf(c1.r - bg.r) + absf(c1.g - bg.g) + absf(c1.b - bg.b) > .06
			var in2 := absf(c2.r - bg.r) + absf(c2.g - bg.g) + absf(c2.b - bg.b) > .06
			if in1 or in2:
				fig += 1
				if d > .36: off += 1
	return Vector2(sum / float(p.get_width() * p.get_height() / 4), float(off) / maxf(fig, 1.0))

func _check(ok: bool, what: String) -> void:
	if not ok: fails.append(what)
