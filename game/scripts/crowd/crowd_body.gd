extends RefCounted
## 0.98 (the horde): one infected drawn from the bake while nothing needs its skeleton.
##
## What a whole figure costs every frame it is posed (0.97, measured): its AnimationPlayer worked out, its Skeleton3D's
## 24 bones set and sent to the renderer, its skin worked out again on the GPU by a compute pass, the bone simulator
## moving its 16 hit boxes. A figure in the crowd pays none of it: its own mesh (the same ArrayMesh, bone weights and
## all) is drawn by a second MeshInstance3D whose material skins it from the baked clips (crowd.gdshaderinc), on the
## crowd clock, at whatever rate the screen runs (a figure 40 m off moves at the full frame rate, not 15-24 poses a
## second). The CPU keeps only which clip each of its two slots plays and since when: five numbers given to the shader
## when a clip changes, never per frame.
##
## Nothing about the body is cut. Its hit boxes are where the drawn body is: `bone` reads the bake at the same frames and
## blend the shader draws, and the figure puts them there whenever a line comes near (figure.gd `tell_hits`). The
## moment anything needs the skeleton itself (a round lands: wounds, craters and blood hang on its bones; a part is cut;
## it dies and the ragdoll takes over; anything is fixed to a bone) it leaves the crowd for good (`leave`): the
## AnimationPlayer takes over at the clip and moment the crowd was at, and the figure is whole again, as before.

const AnimS := preload("res://scripts/crowd/crowd_anim.gd")
const SKIN := preload("res://scripts/crowd/crowd_skin.gdshader")
const SKIN_N := preload("res://scripts/crowd/crowd_skin_normal.gdshader")

## The default cross-fade between clips (figure.gd: AnimationPlayer.playback_default_blend_time).
const BLEND := .15

static var _mats := {}            # source material -> its crowd ShaderMaterial (shared by every figure)
static var _skins := {}           # Skin -> whether it is the baked one (bind for bind)
## Off with `--no-crowd`, and on the phones' renderer (gl_compatibility) unless `--crowd`: measured in phone mode
## (0.98) it saved nothing (median the same, ~40 more draw calls and 0.8 ms more drawing a frame) and readied its
## material for each new light mid-fight (240-400 ms frames). PC (Forward+): on.
static var _off := "--no-crowd" in OS.get_cmdline_user_args() or (RenderingServer.get_current_rendering_method() == "gl_compatibility" and not "--crowd" in OS.get_cmdline_user_args())
## (tests, the Stats page) figures drawn from the bake now, and how many left it.
static var count := 0
static var left := 0
## (tests) why they left: reason -> how many.
static var left_why := {}
## (tests) every figure that came into the crowd.
static var entered := 0

var anim
var skeleton: Skeleton3D
var meshes: Array[MeshInstance3D] = []
var hidden: Array[GeometryInstance3D] = []
# Slot a (the newer) and slot b (the older, fading out): clip, [first, frames, length, loops], start time, start
# phase, rate.
var a_clip := ""
var a_info: Array = []
var a_t0 := 0.0
var a_p0 := 0.0
var b_clip := ""
var b_info: Array = []
var b_t0 := 0.0
var b_p0 := 0.0
var rate := 1.0
var blend_t0 := -1000.0
var blend_len := 0.0
# Frames worked out this crowd moment (bone reads in one frame share them).
var _at := -1.0
var _fa := Vector3.ZERO
var _fb := Vector3.ZERO
var _w := 1.0

static func available() -> bool: return not _off and AnimS.shared() != null

## Behind a loading screen (Survive's `_warm`): the bake read and sent to the GPU (~30 ms) and the crowd material drawn
## once, normal-mapped and plain, by a small viewport of its own (its shader readied: ~45 ms the first time on PC),
## not by the first infected of the night. `model`: an infected's scene; freed a few frames later.
static func warm(parent: Node, model: String) -> void:
	if not available(): return
	AnimS.shared().texture()
	var scene := load(model) as PackedScene
	if scene == null: return
	var view := SubViewport.new()
	view.name = "Crowd warm"
	view.size = Vector2i(64, 64)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(view)
	var cam := Camera3D.new()
	view.add_child(cam)
	cam.position = Vector3(0, 1.0, 3.0)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	view.add_child(sun)
	var body := scene.instantiate() as Node3D
	var shown := 0
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var src := m as MeshInstance3D
		if src.skin == null or src.mesh == null: continue
		var mi := MeshInstance3D.new()
		mi.mesh = src.mesh
		for s in src.mesh.get_surface_count():
			var mat := material_for(src.get_active_material(s))
			if mat != null: mi.set_surface_override_material(s, mat)
		view.add_child(mi)
		shown += 1
	body.free()
	# (A few frames drawn, then gone.)
	var tree := parent.get_tree()
	for i in 4: await tree.process_frame
	if is_instance_valid(view): view.queue_free()

## Whether `skin` is the one the clips were baked for: the same binds, bones and bind poses in the same order (a piece
## of gear or hair skinned on its own has its own, and would be drawn wrong from the texture).
static func skin_ok(skin: Skin, skel: Skeleton3D) -> bool:
	if skin == null: return false
	if _skins.has(skin): return _skins[skin]
	var a = AnimS.shared()
	var ok: bool = a != null and skin.get_bind_count() == a.binds and a.bind_poses.size() == a.binds
	if ok:
		for i in a.binds:
			var b := skin.get_bind_bone(i)
			if b < 0: b = skel.find_bone(skin.get_bind_name(i))
			if b != a.bind_bones[i] or not skin.get_bind_pose(i).is_equal_approx(a.bind_poses[i]):
				ok = false
				break
	_skins[skin] = ok
	return ok

## The crowd material for one of the infected's imported materials (null: one it cannot draw).
static func material_for(src: Material) -> ShaderMaterial:
	if src == null: return null
	if _mats.has(src): return _mats[src]
	var base := src as BaseMaterial3D
	if base == null or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or base.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL \
			or base.emission_enabled or base.vertex_color_use_as_albedo or base.roughness_texture != null or base.metallic_texture != null:
		_mats[src] = null
		return null
	var a = AnimS.shared()
	var m := ShaderMaterial.new()
	m.shader = SKIN_N if base.normal_enabled else SKIN
	m.set_shader_parameter("albedo", base.albedo_color)
	m.set_shader_parameter("texture_albedo", base.albedo_texture)
	m.set_shader_parameter("roughness", base.roughness)
	m.set_shader_parameter("metallic", base.metallic)
	m.set_shader_parameter("specular", base.metallic_specular)
	m.set_shader_parameter("uv1_scale", base.uv1_scale)
	m.set_shader_parameter("uv1_offset", base.uv1_offset)
	if base.normal_enabled:
		m.set_shader_parameter("texture_normal", base.normal_texture)
		m.set_shader_parameter("normal_scale", base.normal_scale)
	m.set_shader_parameter("crowd_bones", a.texture())
	m.set_shader_parameter("crowd_binds", a.binds)
	m.set_shader_parameter("crowd_rows", a.rows)
	m.set_shader_parameter("crowd_fps", a.fps)
	_mats[src] = m
	return m

## Into the crowd: `skinned` (the figure's own skinned meshes) hidden, drawn instead by meshes of their own with the
## crowd material, playing `clip` from `phase`. False (nothing changed) if any of them cannot be drawn this way.
func enter(skel: Skeleton3D, skinned: Array, clip: String, phase: float, clip_rate: float) -> bool:
	anim = AnimS.shared()
	if anim == null or not anim.has(clip): return false
	var made: Array[MeshInstance3D] = []
	for g in skinned:
		var src := g as MeshInstance3D
		if src == null or src.mesh == null or not skin_ok(src.skin, skel):
			for x in made: x.free()
			return false
		var mi := MeshInstance3D.new()
		mi.name = "Crowd " + src.name
		mi.mesh = src.mesh
		# (Unbound: a MeshInstance3D made in code points at its parent skeleton and would be skinned by it.)
		mi.skeleton = NodePath()
		mi.skin = null
		for s in src.mesh.get_surface_count():
			var m := material_for(src.get_active_material(s))
			if m == null:
				for x in made: x.free()
				mi.free()
				return false
			mi.set_surface_override_material(s, m)
		mi.transform = src.transform
		mi.layers = src.layers
		mi.cast_shadow = src.cast_shadow
		mi.gi_mode = src.gi_mode
		mi.lod_bias = src.lod_bias
		mi.visibility_range_begin = src.visibility_range_begin
		mi.visibility_range_end = src.visibility_range_end
		mi.visibility_range_end_margin = src.visibility_range_end_margin
		mi.visibility_range_fade_mode = src.visibility_range_fade_mode
		made.append(mi)
	skeleton = skel
	for i in made.size():
		var src: Node = skinned[i]
		src.get_parent().add_child(made[i])
		(src as GeometryInstance3D).visible = false
		hidden.append(src)
	meshes = made
	rate = clip_rate
	var now: float = AnimS.now()
	a_clip = clip
	a_info = anim.clips[clip]
	a_t0 = now
	a_p0 = phase
	b_clip = clip
	b_info = a_info
	b_t0 = now
	b_p0 = phase
	blend_t0 = -1000.0
	blend_len = 0.0
	_push()
	count += 1
	entered += 1
	return true

## Out of the crowd for good: the figure's own meshes shown again, ours freed. Returns [clip, phase] for its
## AnimationPlayer to carry on from (the newer slot; a cross-fade under way is finished at once).
func leave(why := "") -> Array:
	left_why[why] = int(left_why.get(why, 0)) + 1
	var out := [a_clip, phase_a()]
	for mi in meshes:
		if is_instance_valid(mi): mi.queue_free()
	meshes.clear()
	for g in hidden:
		if is_instance_valid(g): g.visible = true
	hidden.clear()
	count -= 1
	left += 1
	return out

## As AnimationPlayer.play(clip, blend): the newer slot starts `clip` from its beginning, the older fades out over
## `blend` seconds, still running. `restart` (a seek to 0 after it): from the beginning again even if it is the clip
## playing, without a fade. False if the clip is not baked (the figure must leave the crowd to play it).
func play(clip: String, blend := BLEND, restart := false) -> bool:
	if not anim.has(clip): return false
	var now: float = AnimS.now()
	if clip == current() and not restart: return true
	if clip == a_clip and restart and _weight(now) >= .9999:
		a_t0 = now
		a_p0 = 0.0
		_push()
		return true
	if blend > 0.0:
		# The older slot is whichever of the two shows more now.
		if _weight(now) >= .5:
			b_clip = a_clip
			b_info = a_info
			b_t0 = a_t0
			b_p0 = a_p0
		blend_t0 = now
		blend_len = blend
	else:
		blend_t0 = -1000.0
		blend_len = 0.0
	a_clip = clip
	a_info = anim.clips[clip]
	a_t0 = now
	a_p0 = 0.0
	_push()
	return true

## The clip playing, as AnimationPlayer.current_animation: "" once a clip that does not loop has ended.
func current() -> String:
	if a_info.is_empty(): return ""
	if not bool(a_info[3]) and phase_a() >= float(a_info[2]): return ""
	return a_clip

func playing() -> bool: return current() != ""

func phase_a() -> float: return a_p0 + (AnimS.now() - a_t0) * rate

## As AnimationPlayer.speed_scale: both slots carry on from where they are at the new rate.
func set_rate(r: float) -> void:
	if is_equal_approx(r, rate): return
	var now: float = AnimS.now()
	a_p0 += (now - a_t0) * rate
	a_t0 = now
	b_p0 += (now - b_t0) * rate
	b_t0 = now
	rate = r
	_push()

func _weight(now: float) -> float:
	return clampf((now - blend_t0) / blend_len, 0.0, 1.0) if blend_len > 0.0 else 1.0

## Bone `b`'s pose in the skeleton's space, as drawn this frame.
func bone(b: int) -> Transform3D:
	var now: float = AnimS.now()
	if now != _at:
		_at = now
		_fa = anim.frames_at(a_info, a_p0 + (now - a_t0) * rate)
		_w = _weight(now)
		_fb = anim.frames_at(b_info, b_p0 + (now - b_t0) * rate) if _w < .9999 else _fa
	return anim.bone_blend(_fa, _fb, _w, b)

## The five numbers the shader needs, to every crowd mesh of the figure.
func _push() -> void:
	_at = -1.0
	var ca := Vector4(float(a_info[0]), float(a_info[1]), float(a_info[2]), 1.0 if bool(a_info[3]) else 0.0)
	var cat := Vector4(a_t0, a_p0, rate, float(a_info[4]))
	var cb := Vector4(float(b_info[0]), float(b_info[1]), float(b_info[2]), 1.0 if bool(b_info[3]) else 0.0)
	var cbt := Vector4(b_t0, b_p0, rate, float(b_info[4]))
	var bl := Vector2(blend_t0, blend_len)
	# Drawn wherever the two clips it shows reach (the static mesh's own box is the bind pose).
	var box: AABB = anim.clip_bounds.get(a_clip, anim.bounds)
	if b_clip != a_clip: box = box.merge(anim.clip_bounds.get(b_clip, anim.bounds))
	for mi in meshes:
		mi.custom_aabb = box
		mi.set_instance_shader_parameter(&"crowd_a", ca)
		mi.set_instance_shader_parameter(&"crowd_at", cat)
		mi.set_instance_shader_parameter(&"crowd_b", cb)
		mi.set_instance_shader_parameter(&"crowd_bt", cbt)
		mi.set_instance_shader_parameter(&"crowd_blend", bl)
