extends SceneTree
## 0.98 (the horde): the infected's clips baked for the GPU. Every clip of the shared library (InteriorZombie._library:
## the walks, runs, reels, blows and the rest every co-op infected plays) is played through a real AnimationPlayer on the
## town skeleton, exactly as a figure plays it, and its pose read 60 times a second (twice its keys: the GPU mixes straight between two baked poses where AnimationPlayer turns each bone between its keys, and a fast swing's chord between them must stay short):
##   - the skinning matrix of each of the skin's 24 binds (the bone's pose times its bind, in the mesh's own space) into
##     one float texture the crowd shader skins every vertex from (crowd.gdshaderinc), and
##   - each bone's pose in the skeleton's space into a float array the CPU reads where the hit boxes are (crowd_anim.gd).
## Both come from the same pose, so a hit box is where the drawn body is, to float precision.
##   godot --headless --path game --script res://scripts/crowd/crowd_bake.gd
## Writes res://assets/crowd/zombie_anim.res (a CrowdAnim). Run again whenever a clip or the rig changes.

const CrowdAnimS := preload("res://scripts/crowd/crowd_anim.gd")
const OUT := "res://assets/crowd/zombie_anim.res"
const FPS := 60.0
## Rows a column of the texture holds (frames past it start the next column of binds): phones' GLES3 promise 2048.
const ROWS := 2048
## How far (m, any bone) a straight mix between two baked poses may stray from AnimationPlayer's pose half way between.
const CHORD := .015

var _done := false

func _process(_delta: float) -> bool:
	if _done: return true
	_done = true
	_bake()
	return false

func _bake() -> void:
	var t0 := Time.get_ticks_msec()
	InteriorZombie._load_shared()
	var lib: AnimationLibrary = InteriorZombie._library
	var scene := (load(InteriorZombie.MODEL_DIR + "z_tambay.glb") as PackedScene).instantiate() as Node3D
	root.add_child(scene)
	var skeleton := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var mesh_node: MeshInstance3D = null
	for m in scene.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).skin != null:
			mesh_node = m
			break
	var skin: Skin = mesh_node.skin
	var binds := skin.get_bind_count()
	var bind_bone := PackedInt32Array()
	for i in binds:
		var b := skin.get_bind_bone(i)
		if b < 0: b = skeleton.find_bone(skin.get_bind_name(i))
		bind_bone.append(b)
	var bones := skeleton.get_bone_count()
	# The mesh's own space from the skeleton's (identity when the mesh hangs straight under it, as the imports do).
	var rel := mesh_node.global_transform.affine_inverse() * skeleton.global_transform
	var player := AnimationPlayer.new()
	scene.add_child(player)
	player.add_animation_library("", lib)
	player.playback_default_blend_time = 0.0
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var names: Array = []
	for n: StringName in lib.get_animation_list(): names.append(str(n))
	names.sort()
	var clips := {}
	var frames := 0
	var reach := AABB()
	var skin_rows: Array[PackedFloat32Array] = []     # per frame: binds x 12
	var pose := PackedVector3Array()                   # per frame: bones x 4 (basis x, y, z, origin; skeleton space)
	var rates := {}
	var clip_reach := {}
	for clip: String in names:
		var anim := lib.get_animation(clip)
		var loop := anim.loop_mode != Animation.LOOP_NONE
		var length := maxf(anim.length, .001)
		player.stop()
		player.play(clip, 0.0)
		# Its own rate: FPS, or twice or four times that where a swing is so fast that a straight mix between two baked
		# poses strays more than CHORD from AnimationPlayer's at the moment half way between them.
		var fps := FPS
		while fps < FPS * 4.0 and _chord(player, skeleton, length, fps) > CHORD: fps *= 2.0
		rates[clip] = fps
		# A loop's last frame is its first again: left out, the shader wraps to frame 0. A clip that ends holds its end.
		var n := maxi(int(ceil(length * fps - .001)) + (0 if loop else 1), 1)
		clips[clip] = [frames, n, length, loop, fps]
		var box := AABB()
		var box_set := false
		for f in n:
			player.seek(minf(float(f) / fps, length), true, true)
			var row := PackedFloat32Array()
			row.resize(binds * 12)
			for i in binds:
				var s := rel * skeleton.get_bone_global_pose(bind_bone[i]) * skin.get_bind_pose(i)
				_put(row, i * 12, s)
			skin_rows.append(row)
			for b in bones:
				var g := skeleton.get_bone_global_pose(b)
				pose.append_array([g.basis.x, g.basis.y, g.basis.z, g.origin])
				var o := rel * g.origin
				reach = AABB(o, Vector3.ZERO) if reach.size == Vector3.ZERO and reach.position == Vector3.ZERO else reach.expand(o)
				box = box.expand(o) if box_set else AABB(o, Vector3.ZERO)
				box_set = true
		frames += n
		clip_reach[clip] = box.grow(.45)
	# The texture: frame f is row f % ROWS of column f / ROWS; each column binds x 3 texels wide (a 3x4 matrix's rows).
	var cols := maxi(int(ceil(float(frames) / ROWS)), 1)
	var h := mini(frames, ROWS)
	var w := cols * binds * 3
	var data := PackedFloat32Array()
	data.resize(w * h * 4)
	for f in frames:
		var c := f / ROWS
		var y := f % ROWS
		var row: PackedFloat32Array = skin_rows[f]
		for i in binds:
			for r in 3:
				var px := (y * w + c * binds * 3 + i * 3 + r) * 4
				for k in 4: data[px + k] = row[i * 12 + r * 4 + k]
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBAF, data.to_byte_array())
	var out = CrowdAnimS.new()
	out.image = img
	out.clips = clips
	out.fps = FPS
	out.binds = binds
	out.bones = bones
	out.rows = ROWS
	out.pose = pose
	out.bounds = reach.grow(.45)
	out.clip_bounds = clip_reach
	# The skin the texture's binds belong to: a mesh is drawn from the bake only if its own skin is this one.
	out.bind_bones = bind_bone
	out.bind_poses = []
	for i in binds: out.bind_poses.append(skin.get_bind_pose(i))
	out.bone_names = PackedStringArray()
	for b in bones: out.bone_names.append(skeleton.get_bone_name(b))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var err := ResourceSaver.save(out, OUT, ResourceSaver.FLAG_COMPRESS)
	# (Proof the poses move: the hand's travel over the run.)
	var run: Array = clips.get("run_hurt", [0, 1])
	var hand := skeleton.find_bone("hand.R")
	var a := pose[(int(run[0]) * bones + hand) * 4 + 3]
	var b := pose[((int(run[0]) + int(run[1]) / 2) * bones + hand) * 4 + 3]
	print("CROWD_BAKE clips: ", names)
	var fast: Array = []
	for c in rates:
		if float(rates[c]) > FPS: fast.append("%s %d fps" % [c, int(rates[c])])
	print("CROWD_BAKE baked faster: ", fast)
	print("CROWD_BAKE bounds ", out.bounds)
	print("CROWD_BAKE run_hurt hand.R travels %.3f m over half the cycle" % a.distance_to(b))
	print("CROWD_BAKE %d clips, %d frames, texture %dx%d (%d KB), pose %d KB, %d binds, %d bones, saved %s (%d) in %d ms" % [
		names.size(), frames, w, h, w * h * 16 / 1024, pose.size() * 12 / 1024, binds, bones, OUT, err, Time.get_ticks_msec() - t0])
	quit(0 if err == OK else 1)
	return

## The furthest any bone's place strays, half way between two poses baked `fps` times a second, between a straight mix of
## them and AnimationPlayer's own pose there.
static func _chord(player: AnimationPlayer, skeleton: Skeleton3D, length: float, fps: float) -> float:
	var worst := 0.0
	var n := int(ceil(length * fps - .001))
	var bones := skeleton.get_bone_count()
	for f in n:
		var t0 := float(f) / fps
		var t1 := minf(float(f + 1) / fps, length)
		player.seek(t0, true, true)
		var a: Array = []
		for b in bones: a.append(skeleton.get_bone_global_pose(b).origin)
		player.seek(t1, true, true)
		var c: Array = []
		for b in bones: c.append(skeleton.get_bone_global_pose(b).origin)
		player.seek((t0 + t1) * .5, true, true)
		for b in bones: worst = maxf(worst, skeleton.get_bone_global_pose(b).origin.distance_to((a[b] as Vector3).lerp(c[b], .5)))
	return worst

## A transform's three rows (basis row, origin) into `a` at `at`: the layout the shader and crowd_anim.gd read.
static func _put(a: PackedFloat32Array, at: int, t: Transform3D) -> void:
	for r in 3:
		a[at + r * 4] = t.basis.x[r]
		a[at + r * 4 + 1] = t.basis.y[r]
		a[at + r * 4 + 2] = t.basis.z[r]
		a[at + r * 4 + 3] = t.origin[r]
