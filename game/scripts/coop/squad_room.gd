class_name SleepSquadRoom
extends SubViewportContainer
## 0.89: the room before a game, in 3D: the squad stands in a carport at night (wet concrete, a rusted yero wall, a
## string of bulbs along the beam, the street beyond in moonlit haze), each survivor in their own look under their own
## light. Not ready, the gun is slung and the light is cold; ready, it comes up to the low ready, the light warms and the
## ring under them flares. A player who joins walks in out of the dark; one who leaves steps back into it. Under each,
## their plate: picture in its frame, name, level, ready. Up to six stand in the room (this player in the middle);
## PvP's bigger sides show the rest as "+N" (the side lists have everyone).
## lobby_ui.gd feeds it (`sync`) from the team table; it draws only while the room is on screen.

signal kick_pressed(key: int)

const Figure := preload("res://scripts/coop/figure.gd")
const SquadPose := preload("res://scripts/coop/squad_pose.gd")
const K := preload("res://scripts/account/ui_kit.gd")
const NAMES := ["Alex", "Aljay", "Louie", "Anthony", "Clyde"]
const WARM := Color(1.0, .74, .46)
const COLD := Color(.55, .66, .95)
## The most who stand in the room at once.
const MAX_SHOWN := 6
const FOV := 30.0

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var env: Environment
var lite := false
var side_colour := Color(0, 0, 0, 0)
var can_kick := false
var plates_layer: Control
var _more: Label
var _slots: Array = []          # [{at, light, ring_mat, ring, plate, key, pulse, beam}]
var _figs := {}                 # key -> {fig, sig, ready, slot, member}
var _leaving: Array = []        # figures walking back out (no longer anyone's)
var _t := 0.0
var _intro := 1.0
var _cam_base := Vector3(0, 1.45, 7.0)
var _look_at := Vector3(0, .78, 0)
var _gap := 1.3
var _push := 0.0
var _count := 0
var _want := 5
var _members: Array = []
var _attrs: CameraAttributesPractical

func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	lite = RenderingServer.get_current_rendering_method() == "gl_compatibility" or OS.has_feature("mobile")

func _ready() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X if lite else Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if lite else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	vp.positional_shadow_atlas_size = 2048 if not lite else 1024
	vp.audio_listener_enable_3d = false
	add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	_build_set()
	var vig := TextureRect.new()
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(.5, .4)
	g.fill_to = Vector2(1.1, 1.05)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, .55, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, .18), Color(0, 0, 0, .8)])
	g.gradient = grad
	vig.texture = g
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)
	# A floor of shade under the plates so they read on any light.
	var foot := TextureRect.new()
	var fg := GradientTexture2D.new()
	fg.fill_from = Vector2(0, 0)
	fg.fill_to = Vector2(0, 1)
	var fgr := Gradient.new()
	fgr.offsets = PackedFloat32Array([0.0, 1.0])
	fgr.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, .62)])
	fg.gradient = fgr
	foot.texture = fg
	foot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	foot.anchor_left = 0.0
	foot.anchor_right = 1.0
	foot.anchor_top = .62
	foot.anchor_bottom = 1.0
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foot)
	plates_layer = Control.new()
	plates_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plates_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plates_layer)
	_more = K.text("", 13, K.BONE, 700, true, 3)
	_more.anchor_left = 1.0
	_more.anchor_right = 1.0
	_more.offset_left = -220
	_more.offset_right = -18
	_more.offset_top = 14
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_more)
	resized.connect(_resized)
	set_count(5)

# ---------------------------------------------------------------- the set

func _build_set() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.008, .009, .012)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.3, .33, .42)
	env.ambient_light_energy = .26
	env.tonemap_mode = Environment.TONE_MAPPER_AGX if not lite else Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.12
	env.glow_enabled = true
	env.glow_intensity = .7
	env.glow_bloom = .05
	env.glow_hdr_threshold = .95
	env.fog_enabled = true
	env.fog_light_color = Color(.01, .011, .015)
	env.fog_density = .03
	if not lite:
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.ssr_fade_out = 3.0
		env.ssao_enabled = true
		env.ssao_intensity = 1.8
		env.ssao_radius = 1.0
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = .026
		env.volumetric_fog_albedo = Color(.92, .9, .86)
		env.volumetric_fog_anisotropy = .62
		env.volumetric_fog_length = 28.0
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.08
		env.adjustment_saturation = .92
	we.environment = env
	if not lite:
		# Only the wall and the street beyond go soft: the far blur starts behind the squad (set by `_frame`, which
		# knows how far back the camera stands; a fixed 12 m blurred the whole line when PvP's six stood far off).
		_attrs = CameraAttributesPractical.new()
		_attrs.dof_blur_far_enabled = true
		_attrs.dof_blur_far_distance = 12.0
		_attrs.dof_blur_far_transition = 6.0
		_attrs.dof_blur_amount = .07
		we.camera_attributes = _attrs
	world.add_child(we)
	# Wet concrete: dark, the lights pooled in it.
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(40, 30)
	var floor := MeshInstance3D.new()
	floor.mesh = floor_mesh
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(.07, .067, .064)
	fm.albedo_texture = SleepStage._noise_texture(512, .9, 22.0)
	fm.uv1_scale = Vector3(16, 12, 1)
	fm.roughness = .24
	fm.roughness_texture = SleepStage._noise_texture(512, 1.0, 5.0)
	fm.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	floor.material_override = fm
	floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(floor)
	# The back wall: rusted corrugated iron (the game's own), grazed by a light from below.
	var wall := MeshInstance3D.new()
	var wq := QuadMesh.new()
	wq.size = Vector2(18, 6.5)
	wall.mesh = wq
	wall.position = Vector3(0, 3.25, -3.6)
	var wm := StandardMaterial3D.new()
	var base := "res://assets/outdoor/textures/rusty_corrugated_iron/"
	if ResourceLoader.exists(base + "albedo.jpg"): wm.albedo_texture = load(base + "albedo.jpg")
	if ResourceLoader.exists(base + "normal.jpg"):
		wm.normal_enabled = true
		wm.normal_texture = load(base + "normal.jpg")
		wm.normal_scale = 1.4
	if ResourceLoader.exists(base + "roughness.jpg"):
		wm.roughness_texture = load(base + "roughness.jpg")
		wm.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	wm.albedo_color = Color(.55, .5, .46)
	wm.uv1_scale = Vector3(6, 2.2, 1)
	wall.material_override = wm
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(wall)
	# The carport's frame: two posts and a beam, a string of bulbs hung along it.
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(.05, .048, .046)
	steel.roughness = .55
	steel.metallic = .5
	for x in [-5.4, 5.4]:
		var post := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(.14, 4.4, .14)
		post.mesh = pb
		post.position = Vector3(x, 2.2, .6)
		post.material_override = steel
		world.add_child(post)
	var beam := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(11.2, .16, .2)
	beam.mesh = bb
	beam.position = Vector3(0, 4.3, .6)
	beam.material_override = steel
	world.add_child(beam)
	_bulbs()
	# Beyond the open side: the street in moonlit haze.
	var haze := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(9, 5)
	haze.mesh = hq
	haze.position = Vector3(-7.2, 2.4, -1.5)
	haze.rotation.y = deg_to_rad(70)
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.albedo_texture = SleepStage._glow_texture()
	hm.albedo_color = Color(.22, .28, .42, .7)
	haze.material_override = hm
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(haze)
	# The lights the set always has: the street's sodium lamp through the open side, the moon's cold edge from behind,
	# and the wash up the wall.
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, .66, .36)
	lamp.light_energy = 6.0
	lamp.spot_range = 18.0
	lamp.spot_angle = 34.0
	lamp.shadow_enabled = true
	lamp.shadow_blur = 1.6
	lamp.light_volumetric_fog_energy = 1.0
	world.add_child(lamp)
	lamp.look_at_from_position(Vector3(-7.0, 5.0, 3.5), Vector3(0, 1.0, 0))
	var moon := SpotLight3D.new()
	moon.light_color = Color(.55, .68, 1.0)
	moon.light_energy = 7.0
	moon.spot_range = 14.0
	moon.spot_angle = 44.0
	moon.light_volumetric_fog_energy = .7
	world.add_child(moon)
	moon.look_at_from_position(Vector3(5.5, 4.4, -2.8), Vector3(0, 1.3, 0))
	var wash := SpotLight3D.new()
	wash.light_color = Color(.9, .55, .3)
	wash.light_energy = 3.5
	wash.spot_range = 7.0
	wash.spot_angle = 55.0
	wash.light_volumetric_fog_energy = 0.0
	world.add_child(wash)
	wash.look_at_from_position(Vector3(0, .2, -2.2), Vector3(0, 3.2, -3.6))
	world.add_child(_dust())
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = .05
	cam.far = 60.0
	world.add_child(cam)
	cam.current = true

## A string of bare bulbs sagging along the beam: glow only (no lights of their own), so they cost nothing.
func _bulbs() -> void:
	var wire := StandardMaterial3D.new()
	wire.albedo_color = Color(.02, .02, .02)
	wire.roughness = .8
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.albedo_color = Color(1.0, .78, .5)
	glass.emission_enabled = true
	glass.emission = Color(1.0, .68, .38)
	glass.emission_energy_multiplier = 5.0
	var sphere := SphereMesh.new()
	sphere.radius = .045
	sphere.height = .1
	sphere.radial_segments = 12
	sphere.rings = 6
	var spans := 4
	var pts: Array = []
	for i in spans * 6 + 1:
		var u := float(i) / float(spans * 6)
		var x := lerpf(-5.3, 5.3, u)
		var su := fmod(u * spans, 1.0)
		pts.append(Vector3(x, 4.18 - .32 * 4.0 * su * (1.0 - su), .64))
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = .006
		cyl.bottom_radius = .006
		cyl.height = a.distance_to(b)
		cyl.radial_segments = 4
		cyl.rings = 1
		seg.mesh = cyl
		seg.material_override = wire
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(seg)
		seg.position = (a + b) * .5
		seg.look_at((a + b) * .5 + (b - a), Vector3.FORWARD)
		seg.rotate_object_local(Vector3.RIGHT, PI * .5)
		if i % 3 == 1:
			var bulb := MeshInstance3D.new()
			bulb.mesh = sphere
			bulb.material_override = glass
			bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bulb.position = b + Vector3(0, -.07, 0)
			world.add_child(bulb)

func _dust() -> Node3D:
	var p := CPUParticles3D.new()
	p.amount = 50 if lite else 140
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(5.5, 2.0, 2.2)
	p.position = Vector3(0, 2.0, 0)
	p.direction = Vector3(.2, -.1, .1)
	p.spread = 180.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = .01
	p.initial_velocity_max = .05
	p.scale_amount_min = .5
	p.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(.012, .012)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = SleepStage._glow_texture(32)
	m.albedo_color = Color(1, .9, .75, .35)
	q.material = m
	p.mesh = q
	return p

# ---------------------------------------------------------------- the places

## How many places the room would have (up to six, one row; the middle first, then out to the right and left). As
## many of them stand as the room's width has space for (`_fits`); the rest of `sync`'s list is shown as "+N MORE".
func set_count(n: int) -> void:
	_want = clampi(n, 1, MAX_SHOWN)
	_apply_count()

## Each place needs about this many pixels across (a plate is ~100 wide at its narrowest).
const PLACE_PX := 112.0
func _fits() -> int:
	if size.x <= 1.0: return MAX_SHOWN
	return clampi(int(size.x / PLACE_PX), 2, MAX_SHOWN)

func _apply_count() -> void:
	var n := mini(_want, _fits())
	if n == _count and not _slots.is_empty(): return
	_count = n
	for s: Dictionary in _slots:
		for k in ["light", "ring", "plate", "beam"]:
			if s.get(k) != null: (s[k] as Node).queue_free()
	_slots.clear()
	_gap = 1.3 if n <= 5 else 1.18
	var order := _centre_order(n)
	for i in n:
		_slots.append(_make_slot(Vector3(float(order[i]) * _gap, 0, 0), i))
	for key in _figs.keys():
		var f: Dictionary = _figs[key]
		if int(f.slot) >= n:
			_drop(key)
		else:
			_walk_to(f, _slots[int(f.slot)].at)
	_frame()
	if not _members.is_empty(): sync(_members)
	_restyle()

func _resized() -> void:
	_apply_count()
	_frame()

## The camera takes in the whole line at this size: the squad from the head to a little below the feet (room for the
## plates), whatever the shape of the room on screen.
func _frame() -> void:
	if cam == null: return
	var aspect := maxf(.5, size.x / maxf(1.0, size.y))
	var t := tan(deg_to_rad(FOV * .5))
	var half := ((_count - 1) * .5 * _gap + .55) * 1.08
	var dist := maxf(half / (t * aspect), 5.4)
	_cam_base = Vector3(0, 1.45, dist)
	_look_at = Vector3(0, .78, 0)
	# The intro starts 2.2 m further back and the wall is 3.6 m behind the line.
	if _attrs != null: _attrs.dof_blur_far_distance = dist + 3.4
	# (The plates are sized each frame in `_process`, from where the places fall on screen.)

static func _centre_order(n: int) -> Array:
	var off := -(n - 1) * .5
	var spots: Array = []
	for i in n: spots.append(off + i)
	spots.sort_custom(func(a, b):
		if absf(a) != absf(b): return absf(a) < absf(b)
		return a > b)
	return spots

func _make_slot(at: Vector3, i: int) -> Dictionary:
	var light := SpotLight3D.new()
	light.light_color = COLD
	light.light_energy = 0.0
	light.spot_range = 7.5
	light.spot_angle = 19.0
	light.spot_attenuation = .7
	light.shadow_enabled = not lite
	light.light_volumetric_fog_energy = 2.4
	world.add_child(light)
	light.look_at_from_position(at + Vector3(0, 4.4, .9), at + Vector3(0, .9, 0))
	var torus := TorusMesh.new()
	torus.inner_radius = .42
	torus.outer_radius = .44
	torus.rings = 64
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.position = at + Vector3(0, .012, 0)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(1, 1, 1, .12)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.emission_enabled = true
	rm.emission = Color(1, 1, 1)
	rm.emission_energy_multiplier = 0.0
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ring)
	# Phones have no volumetric fog: a soft cone stands in for the light's beam.
	var beam: MeshInstance3D = null
	if lite:
		beam = MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = .05
		cone.bottom_radius = .75
		cone.height = 4.3
		cone.radial_segments = 24
		cone.rings = 1
		cone.cap_top = false
		cone.cap_bottom = false
		beam.mesh = cone
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.albedo_color = Color(COLD, 0.0)
		beam.material_override = bm
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.position = at + Vector3(0, 2.15, .2)
		world.add_child(beam)
	var plate := Plate.new()
	plate.room = self
	plates_layer.add_child(plate)
	return {"at": at, "light": light, "ring": ring, "ring_mat": rm, "plate": plate, "key": null, "pulse": 0.0, "i": i, "beam": beam, "scr": null}

## How many more of the side are not in the room (PvP's twelve a side), shown in its corner.
func set_more(_n: int) -> void:
	pass

# ---------------------------------------------------------------- who stands there

## The room as it is: one entry per member, in the order of their places ({key, look, name, level, ready, host, you,
## bot, pic, acc, frame, weapon}). Places past the list stand open.
func sync(members: Array) -> void:
	_members = members
	if _more != null: _more.text = ("+%d MORE" % (members.size() - _slots.size())) if members.size() > _slots.size() else ""
	var seen := {}
	for i in mini(members.size(), _slots.size()):
		var m: Dictionary = members[i]
		var key: int = int(m.key)
		seen[key] = true
		var sig := "%s|%s|%s" % [m.look.get("character", 0), m.look.get("outfit", "default"), m.get("weapon", "")]
		var f: Dictionary = _figs.get(key, {})
		if f.is_empty() or str(f.sig) != sig:
			if not f.is_empty(): _remove_now(key)
			f = _spawn(key, m, i, sig)
		elif int(f.slot) != i:
			f.slot = i
			_walk_to(f, _slots[i].at)
		else:
			var who: String = NAMES[clampi(int(m.look.get("character", 0)), 0, 4)]
			(f.fig).apply_look(m.look, who)
		var was_ready: bool = bool(f.get("ready", false))
		f.ready = bool(m.get("ready", false))
		f.member = m
		if f.ready != was_ready:
			_slots[i].pulse = 1.0
			if f.ready: _push = 1.0
		_set_stance(f)
	for key in _figs.keys():
		if not seen.has(key): _drop(key)
	for i in _slots.size():
		var s: Dictionary = _slots[i]
		s.key = (members[i] as Dictionary).key if i < members.size() else null
		(s.plate as Plate).show_member(members[i] if i < members.size() else {}, i)
	_restyle()

## How many stand in the room now (not counting any walking back out).
func standing() -> int:
	return _figs.size()

func _spawn(key: int, m: Dictionary, i: int, sig: String) -> Dictionary:
	var look: Dictionary = m.look
	var who: String = NAMES[clampi(int(look.get("character", 0)), 0, 4)]
	var fig := Figure.new()
	world.add_child(fig)
	var at: Vector3 = _slots[i].at
	fig.setup(Figure.asset_for(who, str(look.get("outfit", "default"))), at + Vector3(0, 0, -2.4), "", false)
	fig.apply_look(look, who)
	fig._drive_by_hand(false)
	fig.rotation.y = PI + clampf(-at.x * .06, -.25, .25)
	var w := str(m.get("weapon", ""))
	if w != "": fig.carry_weapon(w)
	fig.pose("walk")
	var f := {"fig": fig, "sig": sig, "ready": false, "slot": i, "member": m}
	_figs[key] = f
	# Walks in out of the dark.
	var tw := fig.create_tween()
	tw.tween_property(fig, "position", at, 1.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): if is_instance_valid(fig) and _figs.get(key, {}).get("fig") == fig: fig.pose("idle"))
	f.tw = tw
	return f

## To another place (the order changed, or the room grew or shrank): the walk in, if still going, is cut short, and
## they step across.
func _walk_to(f: Dictionary, at: Vector3) -> void:
	var fig = f.fig
	if not is_instance_valid(fig): return
	var old = f.get("tw")
	if old is Tween and (old as Tween).is_valid(): (old as Tween).kill()
	if (fig as Node3D).position.distance_to(at) < .02: return
	fig.pose("walk")
	var tw: Tween = (fig as Node3D).create_tween()
	tw.tween_property(fig, "position", at, .7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): if is_instance_valid(fig): fig.pose("idle"))
	f.tw = tw

## Slung (not ready) or at the low ready (ready): the squad pose's own stances.
func _set_stance(f: Dictionary) -> void:
	var fig = f.fig
	if not is_instance_valid(fig) or fig.squad_pose == null: return
	var act := PackedFloat32Array()
	act.resize(SquadPose.ACT_SIZE)
	act[0] = float(SquadPose.F_DRAWN) if bool(f.ready) else 0.0
	fig.squad_act(act, str(fig.held_kind) == "rifle", -.55, false)

## Out of the room: they turn and walk back into the dark (no longer anyone's place), then go.
func _drop(key: int) -> void:
	var f: Dictionary = _figs.get(key, {})
	_figs.erase(key)
	if f.is_empty(): return
	var fig: Node3D = f.fig
	if not is_instance_valid(fig): return
	var old = f.get("tw")
	if old is Tween and (old as Tween).is_valid(): (old as Tween).kill()
	_leaving.append(fig)
	fig.pose("walk")
	fig.rotation.y = 0.0
	var tw := fig.create_tween()
	tw.tween_property(fig, "position", fig.position + Vector3(0, 0, -2.6), 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_leaving.erase(fig)
		fig.queue_free())

func _remove_now(key: int) -> void:
	var f: Dictionary = _figs.get(key, {})
	if not f.is_empty() and is_instance_valid(f.fig): (f.fig as Node).queue_free()
	_figs.erase(key)

## The places' lights and rings: warm and bright for the ready, cold and low for the rest, dark when open.
func _restyle() -> void:
	for s: Dictionary in _slots:
		var f: Dictionary = _figs.get(s.key, {}) if s.key != null else {}
		var light: SpotLight3D = s.light
		var rm: StandardMaterial3D = s.ring_mat
		var tint: Color = side_colour if side_colour.a > 0.0 else WARM
		var beam_a := 0.0
		var beam_c := COLD
		if f.is_empty():
			light.light_energy = .0
			rm.albedo_color = Color(1, 1, 1, .1)
			rm.emission_energy_multiplier = 0.0
		elif bool(f.ready):
			light.light_color = tint.lerp(WARM, .35)
			light.light_energy = 8.0
			rm.albedo_color = Color(tint, .9)
			rm.emission = tint
			rm.emission_energy_multiplier = 2.4
			beam_a = .07
			beam_c = light.light_color
		else:
			light.light_color = COLD
			light.light_energy = 3.6
			rm.albedo_color = Color(COLD, .35)
			rm.emission = COLD
			rm.emission_energy_multiplier = .6
			beam_a = .035
		if s.beam != null: ((s.beam as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(beam_c, beam_a)

func _process(delta: float) -> void:
	# (0.91: off the screen (a game is on) its world stops: the figures' clips and skeletons ran every frame behind
	# the match.)
	var shown := is_visible_in_tree()
	if vp != null and shown != (vp.process_mode != Node.PROCESS_MODE_DISABLED):
		vp.process_mode = Node.PROCESS_MODE_INHERIT if shown else Node.PROCESS_MODE_DISABLED
	if not shown: return
	_t += delta
	_intro = move_toward(_intro, 0.0, delta / 1.8)
	_push = move_toward(_push, 0.0, delta * .6)
	# Eases in when the room opens; then a slow drift, and a breath closer when someone readies.
	var e := _intro * _intro * (3.0 - 2.0 * _intro)
	var drift := Vector3(sin(_t * .11) * .4, sin(_t * .07) * .05, -.3 * smoothstep(0.0, 1.0, _push)) + Vector3(0, .55, 2.2) * e
	cam.look_at_from_position(_cam_base + drift, _look_at + Vector3(sin(_t * .11) * .1, .1 * e, 0))
	# Where each place falls on screen; the plates as wide as the nearest two places are apart (less a margin), so
	# they never meet whatever the room's shape or the camera's drift.
	var xs: Array = []
	for s: Dictionary in _slots:
		if float(s.pulse) > 0.0:
			s.pulse = maxf(0.0, float(s.pulse) - delta * 1.4)
			var rm: StandardMaterial3D = s.ring_mat
			rm.emission_energy_multiplier = (2.4 if s.key != null and bool(_figs.get(s.key, {}).get("ready", false)) else .6) + 6.0 * float(s.pulse)
		var at: Vector3 = s.at
		if cam.is_position_behind(at):
			s.scr = null
			continue
		s.scr = cam.unproject_position(at + Vector3(0, 0, .5))
		xs.append((s.scr as Vector2).x)
	xs.sort()
	var room := 230.0
	for i in range(1, xs.size()): room = minf(room, float(xs[i]) - float(xs[i - 1]) - 8.0)
	var w := clampf(room, 92.0, 230.0)
	for s: Dictionary in _slots:
		var plate: Plate = s.plate
		if s.get("scr") == null:
			plate.visible = false
			continue
		plate.visible = true
		if absf(plate._w - w) > 1.0: plate.set_width(w)
		plate.position = ((s.scr as Vector2) - Vector2(w * .5, -4.0)).round()

# ---------------------------------------------------------------- the plates

## Under each place: the member's picture in its frame, name, level (and host, AI), whether they are ready; "Open"
## when nobody stands there.
class Plate extends PanelContainer:
	var room
	var _key = null
	var _sig := ""
	var _w := 170.0
	var _pic: Control
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size = Vector2(_w, 0)
	func set_width(w: float) -> void:
		_w = w
		custom_minimum_size.x = w
		size.x = w
		if is_instance_valid(_pic): _pic.visible = w >= 140.0
	func show_member(m: Dictionary, _slot: int) -> void:
		var sig := JSON.stringify(m) + str(room.can_kick)
		if sig == _sig: return
		_sig = sig
		for c in get_children():
			remove_child(c)
			c.queue_free()
		_key = m.get("key", null)
		var empty := m.is_empty()
		var ready := bool(m.get("ready", false))
		var ring: Color = K.frame_colour(str(m.get("frame", "rust"))) if not empty else Color(1, 1, 1, .2)
		if empty:
			add_theme_stylebox_override("panel", K.box(Color(0, 0, 0, .25), Color(1, 1, 1, .07), 1, 4, 8, 6))
			var l := K.text("OPEN", 12, Color(1, 1, 1, .3), 700, true, 4)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			add_child(l)
			modulate.a = 1.0
			return
		var st := K.box(Color(.012, .011, .014, .86), Color(1, 1, 1, .08), 1, 5, 9, 7)
		st.border_width_top = 0
		add_theme_stylebox_override("panel", st)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(v)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(h)
		var pic := K.Portrait.new()
		pic.custom_minimum_size = Vector2(36, 36)
		pic.visible = _w >= 140.0
		_pic = pic
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pic.ring_width = 2.0
		var acc := int(m.get("acc", 0))
		pic.set_player(Account.picture(acc, int(m.get("pic", 0))) if acc > 0 else null, ring, str(m.get("name", "?")))
		h.add_child(pic)
		var who := VBoxContainer.new()
		who.add_theme_constant_override("separation", -2)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(who)
		var you := bool(m.get("you", false))
		var n := K.text(str(m.get("name", "?")), 15, K.ACCENT_HI.lightened(.15) if you else K.BONE, 700)
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		n.clip_text = true
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.add_child(n)
		var bits: Array = []
		var lvl := int(m.get("level", 0))
		if bool(m.get("bot", false)): bits.append("AI")
		elif lvl > 0: bits.append("LV %d" % lvl)
		if str(m.get("title", "")) != "": bits.append(str(m.title))
		if bool(m.get("host", false)): bits.append("HOST")
		var sub := K.text("  •  ".join(bits), 11, K.DIM, 700, true, 2)
		sub.clip_text = true
		who.add_child(sub)
		if room.can_kick and not bool(m.get("host", false)) and not you:
			# Over the plate's corner (in the row it took the name's room).
			var over := Control.new()
			over.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(over)
			var x := K.button("×", "Ghost", func(): room.kick_pressed.emit(int(_key)), Vector2(20, 20), 13)
			x.tooltip_text = "Remove from the room"
			for sname in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
				x.add_theme_stylebox_override(sname, K.box(Color(1, 1, 1, .1) if sname == "hover" else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 10, 2, 0))
			x.anchor_left = 1.0
			x.anchor_right = 1.0
			x.offset_left = -14.0
			x.offset_right = 6.0
			x.offset_top = -6.0
			x.offset_bottom = 14.0
			over.add_child(x)
		# Ready: a lit strip in the side's (or the warm) colour; not yet, a dim one.
		var strip := PanelContainer.new()
		var lit: Color = K.GOOD.lightened(.1)
		strip.add_theme_stylebox_override("panel", K.box(Color(lit, .9) if ready else Color(1, 1, 1, .05), Color(0, 0, 0, 0), 0, 3, 6, 2))
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sl := K.text("READY" if ready else "NOT READY", 11, Color(.02, .05, .03) if ready else Color(1, 1, 1, .4), 700, true, 3)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		strip.add_child(sl)
		v.add_child(strip)
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, .35).set_delay(.4)
