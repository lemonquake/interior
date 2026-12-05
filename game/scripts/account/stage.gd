class_name SleepStage
extends SubViewportContainer
## 0.89: a small lit set in its own 3D world, for the Profile page (one survivor on a turntable) and the squad room
## (the squad lined up: scripts/coop/squad_room.gd). Wet concrete under them, a sodium key light, a cold rim from
## behind, haze, dust in the light, a plinth whose ring glows in the player's frame colour. Forward+ adds reflections
## on the floor, volumetric haze and depth of field; phones (Compatibility) get the same set lit plainly.

const Figure := preload("res://scripts/coop/figure.gd")
const NAMES := ["Alex", "Aljay", "Louie", "Anthony", "Clyde"]

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var env: Environment
var key: SpotLight3D
var rim: SpotLight3D
var pool: SpotLight3D
var ring_mat: StandardMaterial3D
var pivot: Node3D
var figures := {}          # key -> Figure
var lite := false          # phones / Compatibility
## Turntable: the turn the player gives it (drag), the zoom (0 whole body .. 1 the head), auto-turn when left alone.
var turn := PI + .35
var turn_speed := 0.0
var zoom := 0.0
var zoom_goal := 0.0
var drag := false
var idle_for := 0.0
var turntable := true
var _cam_from := Transform3D.IDENTITY
var _t := 0.0
var _dust: Node3D
var _shooting := false

func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	lite = RenderingServer.get_current_rendering_method() == "gl_compatibility" or OS.has_feature("mobile")

func _ready() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_2X if lite else Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if lite else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	vp.positional_shadow_atlas_size = 2048
	vp.audio_listener_enable_3d = false
	add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	_build_set()
	# The lens's vignette: the edges fall to black, so the stage reads as a lit pool in the dark.
	var vig := TextureRect.new()
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(.5, .45)
	g.fill_to = Vector2(1.05, 1.0)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, .55, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, .18), Color(0, 0, 0, .72)])
	g.gradient = grad
	vig.texture = g
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)

func _build_set() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.012, .011, .014)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.33, .34, .42)
	env.ambient_light_energy = .32
	env.tonemap_mode = Environment.TONE_MAPPER_AGX if not lite else Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = .55
	env.glow_bloom = .08
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(.012, .011, .014)
	env.fog_density = .045
	env.fog_sky_affect = 0.0
	if not lite:
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.ssr_fade_in = .2
		env.ssr_fade_out = 2.5
		env.ssao_enabled = true
		env.ssao_intensity = 1.6
		env.ssao_radius = .9
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = .011
		env.volumetric_fog_albedo = Color(.9, .86, .8)
		env.volumetric_fog_emission = Color(0, 0, 0)
		env.volumetric_fog_anisotropy = .55
		env.volumetric_fog_length = 22.0
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.06
		env.adjustment_saturation = .94
	we.environment = env
	if not lite:
		var attrs := CameraAttributesPractical.new()
		attrs.dof_blur_far_enabled = true
		attrs.dof_blur_far_distance = 7.5
		attrs.dof_blur_far_transition = 5.0
		attrs.dof_blur_amount = .06
		we.camera_attributes = attrs
	world.add_child(we)
	# The floor: wet concrete, dark, a little shine.
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(40, 40)
	var floor := MeshInstance3D.new()
	floor.mesh = floor_mesh
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(.055, .052, .05)
	fm.roughness = .32
	fm.metallic = .0
	fm.albedo_texture = _noise_texture(512, .9, 24.0)
	fm.uv1_scale = Vector3(18, 18, 1)
	fm.roughness_texture = _noise_texture(512, 1.0, 6.0)
	fm.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	floor.material_override = fm
	floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(floor)
	# The plinth: a low dark disc, its edge a thin ring of light in the player's frame colour.
	var disc := CylinderMesh.new()
	disc.top_radius = .78
	disc.bottom_radius = .82
	disc.height = .07
	disc.radial_segments = 64
	var plinth := MeshInstance3D.new()
	plinth.mesh = disc
	plinth.position.y = .035
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(.035, .034, .036)
	pm.roughness = .45
	pm.metallic = .6
	plinth.material_override = pm
	world.add_child(plinth)
	var torus := TorusMesh.new()
	torus.inner_radius = .795
	torus.outer_radius = .812
	torus.rings = 96
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.position.y = .071
	ring_mat = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(.95, .5, .15)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(.95, .5, .15)
	ring_mat.emission_energy_multiplier = 3.0
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ring)
	plinth.set_meta("stage_plinth", true)
	ring.set_meta("stage_plinth", true)
	# Lights: sodium key from the front left, a cold rim from behind right, a pool on the floor.
	key = SpotLight3D.new()
	key.light_color = Color(1.0, .72, .45)
	key.light_energy = 9.0
	key.spot_range = 14.0
	key.spot_angle = 30.0
	key.spot_attenuation = .8
	key.shadow_enabled = true
	key.shadow_blur = 1.5
	key.light_volumetric_fog_energy = .9
	world.add_child(key)
	key.look_at_from_position(Vector3(-2.6, 4.2, 3.4), Vector3(0, 1.0, 0))
	rim = SpotLight3D.new()
	rim.light_color = Color(.55, .7, 1.0)
	rim.light_energy = 11.0
	rim.spot_range = 12.0
	rim.spot_angle = 26.0
	rim.shadow_enabled = not lite
	rim.light_volumetric_fog_energy = 1.3
	world.add_child(rim)
	rim.look_at_from_position(Vector3(2.4, 3.6, -3.2), Vector3(0, 1.2, 0))
	pool = SpotLight3D.new()
	pool.light_color = Color(1.0, .86, .7)
	pool.light_energy = 3.0
	pool.spot_range = 9.0
	pool.spot_angle = 22.0
	pool.light_volumetric_fog_energy = 2.2
	world.add_child(pool)
	pool.look_at_from_position(Vector3(0, 6.0, .2), Vector3(0, 0, 0))
	var fill := OmniLight3D.new()
	fill.light_color = Color(.8, .7, .62)
	fill.light_energy = .35
	fill.omni_range = 6.0
	fill.position = Vector3(1.6, 1.2, 2.6)
	world.add_child(fill)
	# Behind them: a haze wall the rim light catches, so the figure stands out of the dark.
	var back := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(16, 9)
	back.mesh = quad
	back.position = Vector3(0, 3.5, -7.5)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_texture = _glow_texture()
	bm.albedo_color = Color(.15, .17, .24, .8)
	back.material_override = bm
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(back)
	_dust = _make_dust()
	world.add_child(_dust)
	pivot = Node3D.new()
	world.add_child(pivot)
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.near = .05
	cam.far = 60.0
	world.add_child(cam)
	cam.current = true

## Dust drifting through the light: few motes, lit by the key.
func _make_dust() -> Node3D:
	var p := CPUParticles3D.new()
	p.amount = 60 if lite else 140
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(2.6, 1.6, 2.0)
	p.position = Vector3(0, 1.7, .4)
	p.direction = Vector3(.3, .2, 0)
	p.spread = 180.0
	p.gravity = Vector3(0, -.004, 0)
	p.initial_velocity_min = .01
	p.initial_velocity_max = .05
	p.scale_amount_min = .5
	p.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(.008, .008)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, .86, .66, .55)
	m.albedo_texture = _glow_texture(32)
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

static func _noise_texture(n: int, contrast: float, freq: float) -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.frequency = freq / 1000.0
	noise.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = n
	t.height = n
	t.seamless = true
	t.noise = noise
	t.normalize = true
	var g := Gradient.new()
	g.set_color(0, Color(1.0 - contrast * .35, 1.0 - contrast * .35, 1.0 - contrast * .35))
	g.set_color(1, Color(1, 1, 1))
	t.color_ramp = g
	return t

static func _glow_texture(n := 128) -> Texture2D:
	var t := GradientTexture2D.new()
	t.width = n
	t.height = n
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(.5, .5)
	t.fill_to = Vector2(.5, 0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	t.gradient = g
	return t

# ---------------------------------------------------------------- figures

## A survivor in a profile's look ({character, outfit, hair, hair_color, head, face}), standing at `at` facing `yaw`.
static func make_figure(look: Dictionary, gear: Array = []) -> Node3D:
	var who: String = NAMES[clampi(int(look.get("character", 0)), 0, NAMES.size() - 1)]
	var fig := Figure.new()
	fig.setup(Figure.asset_for(who, str(look.get("outfit", "default"))), Vector3.ZERO, "", false)
	fig.apply_gear(gear)
	fig.apply_look(look, who)
	fig._drive_by_hand(false)
	fig.pose("idle")
	return fig

func set_figure(key_name: String, look: Dictionary, at := Vector3.ZERO, yaw := 0.0, gear: Array = []) -> Node3D:
	clear_figure(key_name)
	var fig := Figure.new()
	(pivot if turntable else world).add_child(fig)
	var who: String = NAMES[clampi(int(look.get("character", 0)), 0, NAMES.size() - 1)]
	fig.setup(Figure.asset_for(who, str(look.get("outfit", "default"))), at, "", false)
	fig.apply_gear(gear)
	fig.apply_look(look, who)
	fig._drive_by_hand(false)
	fig.pose("idle")
	fig.rotation.y = yaw
	figures[key_name] = fig
	return fig

func clear_figure(key_name: String) -> void:
	if figures.has(key_name):
		var f = figures[key_name]
		if is_instance_valid(f): f.queue_free()
		figures.erase(key_name)

func set_ring(c: Color) -> void:
	if ring_mat == null: return
	var tw := create_tween()
	tw.tween_property(ring_mat, "albedo_color", c, .4)
	tw.parallel().tween_property(ring_mat, "emission", c, .4)

## Frame the head (headwear, face pieces, hair) or the whole survivor.
func focus(on_head: bool) -> void:
	zoom_goal = 1.0 if on_head else 0.0

# ---------------------------------------------------------------- input and the camera

func _gui_input(e: InputEvent) -> void:
	if not turntable: return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			drag = mb.pressed
			if mb.double_click:
				turn = PI + .35
				zoom_goal = 0.0
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP: zoom_goal = clampf(zoom_goal + .15, 0.0, 1.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom_goal = clampf(zoom_goal - .15, 0.0, 1.0)
		idle_for = 0.0
	elif e is InputEventMouseMotion and drag:
		turn_speed = (e as InputEventMouseMotion).relative.x * .7
		turn += (e as InputEventMouseMotion).relative.x * .012
		idle_for = 0.0
	elif e is InputEventScreenDrag:
		turn += (e as InputEventScreenDrag).relative.x * .012
		idle_for = 0.0
	elif e is InputEventMagnifyGesture:
		zoom_goal = clampf(zoom_goal + ((e as InputEventMagnifyGesture).factor - 1.0), 0.0, 1.0)

func _process(delta: float) -> void:
	if not is_visible_in_tree() or cam == null: return
	_t += delta
	idle_for += delta
	if turntable and not _shooting:
		if not drag:
			turn += turn_speed * delta
			turn_speed = move_toward(turn_speed, 0.0, delta * 4.0)
			if idle_for > 4.0: turn += delta * .22 * clampf(idle_for - 4.0, 0.0, 1.0)
		pivot.rotation.y = lerp_angle(pivot.rotation.y, turn, 1.0 - exp(-12.0 * delta))
		zoom = lerpf(zoom, zoom_goal, 1.0 - exp(-6.0 * delta))
		# Whole survivor .. head and shoulders, the camera breathing a little.
		var far := Vector3(0, 1.02, 4.3)
		var near := Vector3(0, 1.55, 1.25)
		var look_far := Vector3(0, .92, 0)
		var look_near := Vector3(0, 1.56, 0)
		var at := far.lerp(near, zoom) + Vector3(sin(_t * .31) * .03, sin(_t * .43) * .02, 0)
		cam.look_at_from_position(at, look_far.lerp(look_near, zoom))
		if not lite and we_attrs() != null:
			we_attrs().dof_blur_far_distance = lerpf(7.5, 2.6, zoom)
	# The key light flickers very slightly (an old sodium lamp).
	if key != null: key.light_energy = 9.0 + sin(_t * 17.0) * .08 + (randf() * .5 if randf() < .004 else 0.0)

func we_attrs() -> CameraAttributesPractical:
	for c in world.get_children():
		if c is WorldEnvironment: return (c as WorldEnvironment).camera_attributes as CameraAttributesPractical
	return null

## A portrait of the figure's head: a square PNG (the profile picture), rendered from this stage.
func portrait(size_px := 256) -> Image:
	_shooting = true
	var keep_zoom := zoom
	var keep_turn := pivot.rotation.y
	pivot.rotation.y = PI + .25
	zoom = 1.0
	var at := Vector3(.05, 1.6, 1.05)
	cam.look_at_from_position(at, Vector3(0, 1.57, 0))
	var keep_dust := _dust.visible
	_dust.visible = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	_dust.visible = keep_dust
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	zoom = keep_zoom
	pivot.rotation.y = keep_turn
	_shooting = false
	var side := mini(img.get_width(), img.get_height())
	var crop := img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
	crop.resize(size_px, size_px, Image.INTERPOLATE_LANCZOS)
	return crop
