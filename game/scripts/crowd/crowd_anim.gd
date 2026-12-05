class_name CrowdAnim
extends Resource
## 0.98 (the horde): the infected's clips baked for the GPU (scripts/crowd/crowd_bake.gd writes it; res://assets/crowd/
## zombie_anim.res). The crowd shader skins each vertex from `image`; the CPU reads `pose` for where a figure's bones
## are (its hit boxes), from the same frames with the same blend, so the two always agree.
##
## A figure drawn this way keeps two clip slots, each [clip info, start time, start phase, rate] (crowd time, seconds),
## and a cross-fade from the older to the newer, as AnimationPlayer does with its default blend: `Slot`, `phase`,
## `bone`. The shader (crowd.gdshaderinc) gets the same numbers through five instance uniforms.

## clip -> [first frame, frames, length (s), loops, frames a second]
@export var clips := {}
@export var fps := 30.0
@export var binds := 24
@export var bones := 24
@export var rows := 2048
## RGBA float: frame f is row f % rows of column f / rows; a column is binds x 3 texels (each bind's 3x4 matrix, by rows).
@export var image: Image
## Per frame, per skeleton bone: basis x, y, z, origin (the bone's pose in the skeleton's space).
@export var pose := PackedVector3Array()
@export var bone_names := PackedStringArray()
## Everywhere any baked pose reaches, in the mesh's own space, with room for the flesh round the bones: the crowd mesh's
## custom AABB (its own box is the bind pose's).
@export var bounds := AABB()
## Each clip's own reach (every bone over every frame of it, grown as `bounds`): a figure is culled by the box of the two
## clips it shows, as tight as its skeleton's would be, not by every pose any clip reaches.
@export var clip_bounds := {}
## The baked skin: each bind's bone and bind pose (the texture's binds are these, in this order).
@export var bind_bones := PackedInt32Array()
@export var bind_poses: Array = []

const PATH := "res://assets/crowd/zombie_anim.res"
static var _shared: CrowdAnim
static var _tried := false
var _tex: ImageTexture

## The baked clips, loaded once (null if the bake is missing: figures are then drawn as before).
static func shared() -> CrowdAnim:
	if not _tried:
		_tried = true
		if ResourceLoader.exists(PATH):
			_shared = load(PATH) as CrowdAnim
			if _shared != null and (_shared.image == null or _shared.pose.is_empty()): _shared = null
	return _shared

func texture() -> ImageTexture:
	if _tex == null: _tex = ImageTexture.create_from_image(image)
	return _tex

func has(clip: String) -> bool: return clips.has(clip)

# ---------------------------------------------------------------- the clock

## Seconds on the crowd clock, the same for every figure in a frame: sampled once a frame (the first ask of each frame,
## or by the driver below if nothing asked) and given to the shader at that moment (global `crowd_time`, declared in
## project.godot), so what the CPU reads this frame is what is drawn. (A frame's physics steps, process and drawing all
## share one Engine.get_process_frames().) It runs as the figures' AnimationPlayers do: at Engine.time_scale (the slow
## motion), stopped while the tree is paused.
static var _frame := -1
static var _now := 0.0
static var _last_us := -1
static var _driver: Node = null
static func now() -> float:
	var f := Engine.get_process_frames()
	if f != _frame:
		_frame = f
		var us := Time.get_ticks_usec()
		var tree := Engine.get_main_loop() as SceneTree
		if _last_us >= 0 and not (tree != null and tree.paused):
			# (A long stall, a loading screen, counts as one frame's worth, as a process delta would at most.)
			_now += minf(float(us - _last_us) / 1000000.0, .25) * Engine.time_scale
		_last_us = us
		RenderingServer.global_shader_parameter_set(&"crowd_time", _now)
		if _driver == null and tree != null and tree.root != null:
			# Asked every frame from the first ask on, even in a frame no figure asks (a crowd only asks when a clip changes
			# or a line comes near): the drawn clips move at the full frame rate. A node of the tree (freed with it).
			_driver = _Driver.new()
			_driver.name = "Crowd clock"
			tree.root.add_child.call_deferred(_driver)
	return _now

class _Driver extends Node:
	func _process(_delta: float) -> void: CrowdAnimS.now()
	func _exit_tree() -> void: CrowdAnimS._driver = null

const CrowdAnimS := preload("res://scripts/crowd/crowd_anim.gd")

# ---------------------------------------------------------------- one clip slot

## Where a clip slot is at time `t`: [frame a, frame b, mix] (absolute frames of the texture).
func frames_at(info: Array, phase: float) -> Vector3:
	var first := int(info[0])
	var n := int(info[1])
	var length := float(info[2])
	var loop := bool(info[3])
	var fps := float(info[4])
	var u: float
	if loop:
		u = fposmod(phase, length) * fps
	else:
		u = clampf(phase, 0.0, length) * fps
	var f0 := mini(int(u), n - 1)
	var f1 := f0 + 1
	# The time of frame f1: a loop's frame n is its first again, at `length`; an end holds its last frame.
	var t1: float
	if loop:
		t1 = minf(float(f1), length * fps)
		if f1 >= n: f1 = 0
	else:
		if f1 >= n: f1 = n - 1
		t1 = minf(float(f1), length * fps)
	var span := t1 - float(f0)
	var k := clampf((u - float(f0)) / span, 0.0, 1.0) if span > .0001 else 0.0
	return Vector3(first + f0, first + f1, k)

## Bone `b`'s pose (skeleton space) for a slot at frames `fr` (frames_at).
func bone_at(fr: Vector3, b: int) -> Transform3D:
	var i0 := (int(fr.x) * bones + b) * 4
	var i1 := (int(fr.y) * bones + b) * 4
	var k := fr.z
	return Transform3D(Basis(pose[i0].lerp(pose[i1], k), pose[i0 + 1].lerp(pose[i1 + 1], k), pose[i0 + 2].lerp(pose[i1 + 2], k)),
		pose[i0 + 3].lerp(pose[i1 + 3], k))

## Two slots blended: the newer's frames `a`, the older's `b`, `w` of the newer (1: the newer alone).
func bone_blend(a: Vector3, b: Vector3, w: float, bone: int) -> Transform3D:
	var ta := bone_at(a, bone)
	if w >= .9999: return ta
	var tb := bone_at(b, bone)
	return Transform3D(Basis(tb.basis.x.lerp(ta.basis.x, w), tb.basis.y.lerp(ta.basis.y, w), tb.basis.z.lerp(ta.basis.z, w)),
		tb.origin.lerp(ta.origin, w))
