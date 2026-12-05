class_name InteriorGunFx
extends Node3D
## 0.88: gunfire as it is seen and heard (one node under main, every mode, every peer).
##
## - Rounds in flight (`fly`): every projectile (your own from scripts/gun.gd, the others' and the squad AI's from the
##   host's word, the sentry guns') is drawn where it really is, frame by frame, along its own path: its speed, its
##   drag and what gravity has taken (gun.gd path_point: the parabola). 1.01: a tracer as a camera sees one: a short,
##   thin burning streak, lit a few metres out of the muzzle, with only a moment's afterglow. At night it glows and,
##   on a PC, the nearest few light the ground and the trees they pass.
## - What a round does where it lands (`impact`): the flash, the little blast, sparks, chips, earth or splinters thrown,
##   dust that hangs, smoke off what it burned, and the sound of that material, heard when it would arrive.
## - The shot itself (`shot`): flame, sparks, powder smoke at the muzzle; the report by calibre near by, and from far
##   off the dull late thump and the valley's answer (sound travels at 343 m/s). Rounds passing close crack or hiss.
##
## Nothing here makes a node per shot: four MultiMeshes whose particles move in their own shader from what they were
## born with, a handful of lights and voices used in turn.

const DIR := "res://assets/audio/gunfx/"
const SOUND := 343.0
const MAX_CORE := 128
const MAX_TRAIL := 900
const MAX_GLOW := 900
const MAX_SMOKE := 520
const VOICES := 26
## 1.01: how far out of the muzzle a round's tracer lights (it is fully lit 5 m on).
const LIGHT_AT := 2.0

## What each surface throws: [chips, chip colour, dust puffs, dust colour, sparks, flash, how far it jets].
const SURFACES := {
	"dirt": [16, Color(.17, .13, .09), 6, Color(.33, .27, .2), 0, .35, 1.0],
	"wood": [14, Color(.46, .34, .2), 4, Color(.5, .42, .32), 2, .45, .6],
	"stone": [12, Color(.5, .48, .44), 6, Color(.62, .6, .56), 6, .7, .75],
	"metal": [4, Color(.4, .38, .36), 2, Color(.5, .5, .52), 22, 1.0, .5],
	"fabric": [8, Color(.45, .38, .28), 4, Color(.52, .46, .38), 0, .25, .5],
	"glass": [16, Color(.75, .82, .86), 1, Color(.8, .85, .9), 4, .4, .5],
	"water": [18, Color(.66, .74, .8), 3, Color(.7, .76, .82), 0, .1, 1.3],
	"flesh": [0, Color(.3, .02, .02), 0, Color(.3, .05, .05), 0, 0.0, .3],
}
const HIT_SOUND := {"dirt": "hit_dirt", "wood": "hit_wood", "stone": "hit_stone", "metal": "hit_metal", "fabric": "hit_cloth", "glass": "hit_glass",
	"water": "hit_water", "flesh": "hit_flesh"}

const PARTICLE := """shader_type spatial;
render_mode unshaded, BLEND, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;
uniform float now = 0.0;
uniform float lit = 1.0;
DEPTH_DECL
varying flat float v_kind;
varying float v_k;
varying float v_alpha;
varying flat float v_seed;
varying flat vec3 v_tint;
void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	v_k = age / life;
	v_kind = MODEL_MATRIX[2].z;
	v_alpha = INSTANCE_CUSTOM.z;
	v_seed = fract(INSTANCE_CUSTOM.x * 13.37 + float(INSTANCE_ID) * 0.173);
	v_tint = COLOR.rgb * COLOR.a * 8.0;
	if (v_k < 0.0 || v_k >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 10.0);
	} else {
		vec3 vel = MODEL_MATRIX[0].xyz;
		float grav = MODEL_MATRIX[1].x;
		float damp = MODEL_MATRIX[1].y;
		float size = mix(MODEL_MATRIX[1].z, MODEL_MATRIX[2].x, 1.0 - pow(1.0 - v_k, 2.2));
		float tt = damp > 0.001 ? (1.0 - exp(-damp * age)) / damp : age;
		vec3 p = MODEL_MATRIX[3].xyz + vel * tt + vec3(0.0, -grav * 0.5 * age * age, 0.0);
		vec3 pv = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		float stretch = INSTANCE_CUSTOM.w;
		if (stretch > 0.0) {
			vec3 vn = (VIEW_MATRIX * vec4(vel * exp(-damp * age) + vec3(0.0, -grav * age, 0.0), 0.0)).xyz;
			float speed = length(vn);
			vec3 along = vn / max(speed, 0.001);
			vec3 side = normalize(cross(along, normalize(pv)) + vec3(0.00001));
			float w = max(size, -pv.z * 0.0011);
			VERTEX = pv + side * VERTEX.x * w + along * VERTEX.y * (w + speed * stretch);
		} else {
			float a = MODEL_MATRIX[2].y * age + v_seed * 6.28;
			vec2 q = vec2(VERTEX.x * cos(a) - VERTEX.y * sin(a), VERTEX.x * sin(a) + VERTEX.y * cos(a)) * size;
			VERTEX = pv + vec3(q, 0.0);
		}
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d) * 2.0;
	float a = 0.0;
	vec3 c = v_tint;
	if (v_kind < 0.5) { a = pow(max(1.0 - r, 0.0), 1.6) * (1.0 - v_k); }
	else if (v_kind < 1.5) { a = smoothstep(0.55, 0.85, r) * smoothstep(1.0, 0.88, r) * (1.0 - v_k) * (1.0 - v_k); }
	else if (v_kind < 2.5) { a = max(1.0 - abs(d.x) * 2.0, 0.0) * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.7, UV.y) * (1.0 - v_k * v_k); }
	else if (v_kind < 3.5) {
		float n = vn2(UV * 3.0 + v_seed * 19.0) * 0.6 + vn2(UV * 7.0 + v_seed * 41.0 - v_k * 0.7) * 0.4;
		a = smoothstep(0.1, 0.75, n * 1.25 * (1.0 - r * r) + (1.0 - r) * 0.25) * smoothstep(0.0, 0.06, v_k) * pow(1.0 - v_k, 1.4);
		c *= lit * (0.72 + 0.5 * n);
	}
	else if (v_kind < 4.5) { a = step(abs(d.x) + abs(d.y) * 0.7, 0.36 + v_seed * 0.1) * smoothstep(1.0, 0.8, v_k); c *= lit; }
	else { float ang = atan(d.y, d.x); float s = 0.55 + 0.45 * cos(ang * 4.0 + v_seed * 6.28) * cos(ang * 3.0 - v_seed * 4.0); a = pow(max(1.0 - r / max(s, 0.12), 0.0), 1.3) * (1.0 - v_k); }
	float soft = 1.0;
	DEPTH_CODE
	ALBEDO = c;
	ALPHA = clamp(a * v_alpha * soft, 0.0, 1.0);
}
"""
## 1.01: the tracer as a camera sees one: a short thread of burning compound (white-hot down its middle, orange-red
## at its edge, brightest at its head), never thinner than a pixel and the fainter for it, with only a moment's
## afterglow behind (0.88-1.00 drew a streak up to 11 m long and a glowing line that hung for most of a second across
## the whole field: a laser, not a round).
const RIBBON := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;
uniform float now = 0.0;
// (One pixel of the 3D picture as an angle, from the camera: set by gun_fx.gd when it changes.)
uniform float px = 0.0014;
varying float v_k;
varying float v_alpha;
varying flat vec3 v_tint;
varying flat float v_core;
void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	v_k = age / max(INSTANCE_CUSTOM.y, 0.001);
	v_core = MODEL_MATRIX[2].x;
	v_tint = COLOR.rgb * COLOR.a * 8.0;
	vec3 a = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec3 b = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz, 1.0)).xyz;
	if (v_k < 0.0 || v_k >= 1.0) { VERTEX = vec3(0.0, 0.0, 10.0); }
	else {
		// (Cut at the lens: what is behind the eye is not drawn across the picture.)
		float near = -0.15;
		if (a.z > near && b.z < near) a = mix(a, b, (near - a.z) / (b.z - a.z));
		if (b.z > near && a.z < near) b = mix(b, a, (near - b.z) / (a.z - b.z));
		vec3 p = mix(a, b, VERTEX.y + 0.5);
		vec3 along = normalize(b - a + vec3(0.000001));
		vec3 side = normalize(cross(along, normalize(p)) + vec3(0.000001));
		float w0 = MODEL_MATRIX[1].x * (v_core > 0.5 ? 1.0 : 1.0 + v_k * 0.3);
		// Thinner than a pixel and a half: drawn that wide, and as much fainter (the light it gives is the same).
		float w = max(w0, -p.z * px * 1.5);
		v_alpha = INSTANCE_CUSTOM.z * min(1.0, w0 / w + (v_core > 0.5 ? 0.42 : 0.03));
		// (Seen from behind it is a point of light: never thinner than it is wide.)
		VERTEX = p + side * VERTEX.x * w + along * sign(VERTEX.y) * w * (v_core > 0.5 ? 0.5 : 0.0);
		if (a.z > near && b.z > near) VERTEX = vec3(0.0, 0.0, 10.0);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float y = 1.0 - UV.y;
	float a;
	vec3 c = v_tint;
	if (v_core > 0.5) {
		a = pow(max(1.0 - x, 0.0), 1.4) * smoothstep(0.0, 0.6, y) * smoothstep(1.0, 0.94, y);
		// The burning thread: white-hot along its middle toward the head, its colour at the edge.
		float hot = pow(max(1.0 - x * 1.8, 0.0), 2.0) * smoothstep(0.25, 0.85, y);
		c = mix(v_tint, vec3(1.0, 0.93, 0.82) * max(v_tint.r, 1.0), hot * 0.8);
	} else {
		a = pow(max(1.0 - x, 0.0), 2.0) * pow(1.0 - v_k, 2.6);
	}
	ALBEDO = c;
	ALPHA = clamp(a * v_alpha, 0.0, 1.0);
}
"""

class Flight:
	var id := 0
	var from: Vector3
	var dir: Vector3
	var v0 := 400.0
	var drag := 420.0
	var t := 0.0
	var s := 0.0
	var end := INF            # where it stops (m along its path)
	var reach := 400.0
	var heat := 1.0
	var tint := Color(1.0, .72, .38)
	var offset := Vector3.ZERO   # from the bore's line to where the muzzle is seen, gone by 14 m
	var last := Vector3.INF
	var width := .03
	var quiet := false        # a ghost (another's round): it meets the world by itself here
	var passed := false
	var p := {}
	var by := 0
	var index := 0

var main: Node
## 0 broad day .. 1 night (main's own night, or what Survive's light says).
var night := 1.0
var now := 0.0
var flights: Array[Flight] = []
var flown := 0            # (tests) how many rounds have been drawn
var impacts := 0          # (tests) how many impacts
var _next := 1
var _core: MultiMesh
var _trail: MultiMesh
var _glow: MultiMesh
var _smoke: MultiMesh
var _mats: Array[ShaderMaterial] = []
var _at := {"trail": 0, "glow": 0, "smoke": 0}
var _lights: Array[OmniLight3D] = []
var _bursts: Array = []          # [OmniLight3D, until, peak]
var _voices: Array[AudioStreamPlayer3D] = []
var _voice := 0
var _due: Array = []             # [when, key, at, db, unit, max, pitch]
var _streams := {}
var _frame := -1
var _fx_budget := 0
var mobile := false

static func of(main_node: Node) -> InteriorGunFx:
	if main_node == null or not main_node.is_inside_tree(): return null
	var found := main_node.get_node_or_null("GunFx")
	if found != null: return found as InteriorGunFx
	var fx := InteriorGunFx.new()
	fx.name = "GunFx"
	fx.main = main_node
	fx.mobile = bool(main_node.get("mobile")) if main_node.get("mobile") != null else false
	main_node.add_child(fx)
	return fx

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_core = _layer("Rounds", RIBBON, MAX_CORE)
	_trail = _layer("Trails", RIBBON, MAX_TRAIL if not mobile else 260)
	_glow = _layer("Sparks", _particle("blend_add", false), MAX_GLOW if not mobile else 300)
	_smoke = _layer("Dust", _particle("blend_mix", not mobile), MAX_SMOKE if not mobile else 180)
	if not mobile:
		for i in 4: _lights.append(_lamp(5.0, Color(1.0, .6, .3)))
		for i in 4: _bursts.append([_lamp(7.0, Color(1.0, .74, .45)), 0.0, 0.0])
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.bus = "Gun" if AudioServer.get_bus_index("Gun") >= 0 else "Master"
		v.attenuation_filter_cutoff_hz = 20500.0
		add_child(v)
		_voices.append(v)

func _lamp(reach: float, colour: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.set_meta("no_shoot", true)
	l.light_color = colour
	l.omni_range = reach
	l.omni_attenuation = 1.5
	l.shadow_enabled = false
	l.visible = false
	add_child(l)
	return l

func _particle(blend: String, soft: bool) -> String:
	return PARTICLE.replace("BLEND", blend).replace("DEPTH_DECL", "uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;" if soft else "") \
		.replace("DEPTH_CODE", "float dz = texture(depth_tex, SCREEN_UV).x; vec4 up = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0); soft = v_kind > 2.5 && v_kind < 3.5 ? clamp((VERTEX.z - up.z / up.w) * 3.0, 0.0, 1.0) : 1.0;" if soft else "")

func _layer(label: String, code: String, count: int) -> MultiMesh:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	_mats.append(m)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	mm.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(40000, 4000, 40000))
	for i in count: mm.set_instance_custom_data(i, Color(-100.0, .001, 0, 0))
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.layers = 3
	node.set_meta("no_range", true)
	add_child(node)
	return mm

# ---------------------------------------------------------------- particles

func _spawn(smoke: bool, at: Vector3, vel: Vector3, grav: float, damp: float, size0: float, size1: float, life: float, colour: Color, alpha: float, kind: float, heat := 1.0, stretch := 0.0, spin := 0.0) -> void:
	var mm := _smoke if smoke else _glow
	var key := "smoke" if smoke else "glow"
	var i: int = _at[key]
	_at[key] = (i + 1) % mm.instance_count
	mm.set_instance_transform(i, Transform3D(Basis(vel, Vector3(grav, damp, size0), Vector3(size1, spin, kind)), at))
	mm.set_instance_color(i, Color(colour.r, colour.g, colour.b, clampf(heat / 8.0, 0.0, 1.0)))
	mm.set_instance_custom_data(i, Color(now, life, alpha, stretch))

static func _cone(dir: Vector3, spread: float) -> Vector3:
	var a := randf() * TAU
	var r := spread * sqrt(randf())
	var up := Vector3.UP if absf(dir.y) < .95 else Vector3.RIGHT
	var x := dir.cross(up).normalized()
	return (dir + x * cos(a) * r + dir.cross(x) * sin(a) * r).normalized()

# ---------------------------------------------------------------- rounds in flight

## A round leaves. `muzzle`: where it is seen to leave from (it joins the bore's line within a few metres). Returns its
## id (`land` ends it where it met something).
func fly(from: Vector3, dir: Vector3, v0: float, drag: float, reach: float, heat := 1.0, muzzle := Vector3.INF, ghost := false, p := {}, by := 0, index := 0) -> int:
	if flights.size() >= MAX_CORE: return 0
	var f := Flight.new()
	f.id = _next
	_next += 1
	f.from = from
	f.dir = dir
	f.v0 = v0
	f.drag = drag
	f.reach = reach
	f.heat = heat
	# 1.01: about a centimetre of burning compound (a heavy round's a little more), orange-red.
	f.width = clampf(.006 + heat * .005, .005, .018)
	f.tint = Color(1.0, .6, .32).lerp(Color(1.0, .42, .2), clampf(heat - .6, 0.0, 1.0))
	if muzzle.is_finite(): f.offset = muzzle - from
	f.last = from + f.offset
	f.quiet = ghost
	f.p = p
	f.by = by
	f.index = index
	flights.append(f)
	flown += 1
	return f.id

## The round `id` met something `s` metres along its path.
func land(id: int, s: float) -> void:
	for f in flights:
		if f.id == id:
			f.end = minf(f.end, s)
			return

func _point(f: Flight, s: float) -> Vector3:
	var p := InteriorGun.path_point(f.from, f.dir, s, f.v0, f.drag)
	return p + f.offset * clampf(1.0 - s / 14.0, 0.0, 1.0)

func _flights_tick(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3.ZERO
	var n := 0
	var bright := lerpf(.95, 1.0, night)
	var lamp := 0
	for k in range(flights.size() - 1, -1, -1):
		var f := flights[k]
		f.t += delta
		var s := minf(InteriorGun.path_reach(f.t, f.v0, f.drag), minf(f.reach, f.end))
		if f.quiet: s = _ghost_to(f, s, eye)
		var head := _point(f, s)
		# 1.01: it lights a few metres out of the muzzle (no beam out of the barrel), and leaves only a moment's
		# afterglow: what the eye keeps of a bright thing passing, gone in a few hundredths of a second.
		var lit := clampf((s - LIGHT_AT) / 5.0, 0.0, 1.0)
		var step := head.distance_to(f.last)
		if step > .02:
			if s > LIGHT_AT + 1.0:
				var parts := clampi(int(step / 14.0) + 1, 1, 4)
				for i in parts:
					var a := f.last if i == 0 else _point(f, lerpf(f.s, s, float(i) / parts))
					var b := head if i == parts - 1 else _point(f, lerpf(f.s, s, float(i + 1) / parts))
					_trail_bit(a, b, f, bright * clampf((s - LIGHT_AT - 1.0) / 12.0, 0.0, 1.0))
			f.last = head
		if n < MAX_CORE and lit > 0.0:
			# A streak as long as a camera's shutter sees it go: ~4 m for a rifle's, a pistol's under 2, a pellet's less.
			var speed := f.v0 * exp(-s / f.drag)
			var tail := _point(f, maxf(0.0, s - clampf(speed * .0042, .3, 3.8) * (.6 if f.heat < .5 else 1.0)))
			_core.set_instance_transform(n, Transform3D(Basis(head - tail, Vector3(f.width, 0, 0), Vector3(1.0, 0, 0)), tail))
			_core.set_instance_color(n, Color(f.tint.r, f.tint.g, f.tint.b, clampf((2.7 + 1.9 * night) * (.6 + .4 * f.heat) / 8.0, 0.0, 1.0)))
			_core.set_instance_custom_data(n, Color(now, 1.0, bright * lit, 0))
			n += 1
		if lamp < _lights.size() and night > .2 and f.index == 0 and lit > .5 and head.distance_squared_to(eye) < 60.0 * 60.0:
			_lights[lamp].visible = true
			_lights[lamp].global_position = head
			_lights[lamp].light_energy = .75 * night * (.5 + .5 * f.heat)
			lamp += 1
		f.s = s
		if s >= minf(f.reach, f.end) - .01 or f.t > 5.0: flights.remove_at(k)
	for i in range(lamp, _lights.size()): _lights[i].visible = false
	_core.visible_instance_count = n

func _trail_bit(a: Vector3, b: Vector3, f: Flight, bright: float) -> void:
	var i: int = _at.trail
	_at.trail = (i + 1) % _trail.instance_count
	_trail.set_instance_transform(i, Transform3D(Basis(b - a, Vector3(f.width * .7, 0, 0), Vector3(0, 0, 0)), a))
	# 1.01: the tracer's own colour, faint, for 2-5 hundredths of a second (it hung for up to 0.8 s, widening).
	_trail.set_instance_color(i, Color(f.tint.r, f.tint.g, f.tint.b, clampf((.5 + .8 * night) * (.6 + .4 * f.heat) / 8.0, 0.0, 1.0)))
	_trail.set_instance_custom_data(i, Color(now, lerpf(.025, .045, night) * (.8 + .3 * minf(f.heat, 1.5)), lerpf(.3, .45, night) * bright, 0))

## Another's round: it meets the world here by itself (no harm in it: the one who fired, or the host, decides that),
## lands with its own dust and sound, and is heard going past.
func _ghost_to(f: Flight, s: float, eye: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	if space == null: return s
	var at := f.s
	while at < s - .001:
		var to := minf(s, at + 24.0)
		var a := InteriorGun.path_point(f.from, f.dir, at, f.v0, f.drag)
		var b := InteriorGun.path_point(f.from, f.dir, to, f.v0, f.drag)
		if not f.passed and f.by != 0:
			var near := _closest(a, b, eye)
			var d := near.distance_to(eye)
			if d < 4.5 and near.distance_to(f.from) > 6.0:
				f.passed = true
				var fast := f.v0 * exp(-to / f.drag) > 360.0
				_play("crack_%d" % (1 + randi() % 3) if fast else "whiz_%d" % (1 + randi() % 3), near, lerpf(2.0, -8.0, d / 4.5), 6.0, 40.0, randf_range(.92, 1.1))
				var h: Variant = main.get("coop")
				if h != null and bool(h.get("active")) and h.get("mission") != null and (h.mission as Object).has_method("near_miss"): h.mission.near_miss(f.by, d)
		var hit := InteriorSurfaces.seen_ray(space, a, b, 2 | 4 | 16 | InteriorModelKit.SHOT_LAYER, [])
		if not hit.is_empty():
			var c := hit.collider as Node
			# (The one who fired is in its own way at the muzzle.)
			if c != null and c.has_meta("zombie") and hit.position.distance_to(f.from) < 1.2:
				at = minf(to, at + 1.3)
				continue
			f.end = at + a.distance_to(hit.position)
			if c != null and c.has_meta("zombie"): impact(hit.position, hit.normal, "flesh", 1.0, f.index > 0)
			else:
				var speed := f.v0 * exp(-f.end / f.drag)
				var surf := InteriorGun.surface_of(c, int(hit.get("shape", 0)), hit.position, hit.normal)
				impact(hit.position, hit.normal, surf, force_of(f.p) * clampf(speed / f.v0, .2, 1.0), f.index > 0)
				if f.index == 0 and hit.position.distance_to(eye) < 45.0 and main.get("story") != null and main.story.gun != null:
					main.story.gun._decal(hit.position, hit.normal, surf, c as Node3D if c is RigidBody3D else null)
			return f.end
		at = to
	return s

static func _closest(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	return a + ab * clampf((p - a).dot(ab) / maxf(ab.length_squared(), .0001), 0.0, 1.0)

## How hard a weapon's round hits (1 a rifle's): the size of its flash, dust and noise.
static func force_of(p: Dictionary) -> float:
	if p.is_empty(): return 1.0
	if int(p.get("pellets", 1)) > 1: return .6
	return clampf(sqrt(float(p.get("damage", 46.0)) / 46.0), .6, 2.4)

static func heat_of(p: Dictionary) -> float:
	if int(p.get("pellets", 1)) > 1: return .35
	return clampf(float(p.get("damage", 46.0)) / 60.0, .4, 2.0)

## How far a round really goes: to where a sixteenth of its energy is left.
static func reach_of(p: Dictionary) -> float:
	return clampf(maxf(float(p.get("range", 80.0)), float(p.get("drag", 420.0)) * 1.386), 80.0, 2200.0)

# ---------------------------------------------------------------- where it lands

func impact(at: Vector3, normal: Vector3, surface: String, force := 1.0, quiet := false) -> void:
	impacts += 1
	var spec: Array = SURFACES.get(surface, SURFACES.stone)
	var cam := get_viewport().get_camera_3d()
	var away := cam.global_position.distance_to(at) if cam != null else 0.0
	var out := normal.normalized() if normal.length() > .01 else Vector3.UP
	if Engine.get_process_frames() != _frame:
		_frame = Engine.get_process_frames()
		_fx_budget = 0
	_fx_budget += 1
	# (A load of shot, or a whole squad firing: the first few of a frame in full, the rest a puff.)
	var k := 1.0 if _fx_budget <= 4 else .3
	if quiet: k *= .4
	if mobile: k *= .5
	if away > 160.0: k *= .5
	var p := at + out * .03
	var dark := lerpf(.5, 1.0, night)
	if away < 320.0 and surface != "flesh":
		# The flash and the little blast of it.
		if float(spec[5]) > 0.0:
			_spawn(false, p, Vector3.ZERO, 0, 0, .12 * force, .8 * force * float(spec[5]) + .15, .08, Color(1.0, .74, .42), .95 * dark, 5.0, 3.2)
			_spawn(false, p, Vector3.ZERO, 0, 0, .2, .9 * force * float(spec[5]) + .2, .05, Color(1.0, .6, .3), .5 * dark, 0.0, 1.2)
		if not quiet: _spawn(false, p, out * .4, 0, 0, .1, (.5 + .35 * force) * float(spec[6]) + .2, .1, Color(1.0, .8, .6) if surface in ["stone", "metal"] else Color(.75, .66, .55), .1, 1.0, .6)
		# Sparks.
		for i in int(float(spec[4]) * k * minf(force, 1.6)):
			_spawn(false, p, _cone(out, 1.1) * randf_range(2.0, 11.0), 9.8, .8, .011, .006, randf_range(.18, .62), Color(1.0, randf_range(.55, .85), .3), 1.0, 2.0, 3.5, .018)
		# Earth, chips and splinters thrown.
		for i in int(float(spec[0]) * k * minf(force, 1.7)):
			var c: Color = spec[1]
			var shade := randf_range(.6, 1.25)
			_spawn(true, p, _cone(out, .75) * randf_range(1.2, 5.5) * sqrt(force), 9.8, .4, randf_range(.012, .04) * force, .01, randf_range(.45, 1.1), Color(c.r * shade, c.g * shade, c.b * shade), 1.0, 4.0, 1.0, .012 if surface == "wood" else 0.0, randf_range(-14, 14))
		# Dust and smoke: a jet out of the hole, then what hangs.
		var dust: Color = spec[3]
		for i in maxi(1, int(float(spec[2]) * k)):
			var jet: bool = i % 2 == 0
			_spawn(true, p + out * .04, _cone(out, .28 if jet else .9) * (randf_range(1.6, 4.4) * float(spec[6]) if jet else randf_range(.3, 1.0)) * sqrt(force), -.12, 3.4, .07, (randf_range(.5, .95) if jet else randf_range(.4, .7)) * force, randf_range(.7, 1.9), dust, .5, 3.0, 1.0, 0.0, randf_range(-.8, .8))
		if surface in ["wood", "metal"] and force > .9 and not quiet:
			_spawn(true, p, Vector3(randf_range(-.1, .1), .45, randf_range(-.1, .1)) + out * .2, -.2, .9, .05, .5, 2.6, Color(.5, .5, .52), .3, 3.0, 1.0, 0.0, .4)
	elif surface == "flesh" and away < 120.0:
		_spawn(true, p, out * 1.2, 1.0, 3.0, .05, .3, .35, Color(.28, .02, .02), .6, 3.0, 1.0)
	# The light of it.
	if not quiet and float(spec[5]) > .3 and away < 60.0 and night > .15: _burst(p + out * .15, 2.2 * force * float(spec[5]) * night, .06)
	if quiet: return
	var key: String = HIT_SOUND.get(surface, "hit_stone")
	_play("%s_%d" % [key, 1 + randi() % 4], at, lerpf(-6.0, 2.0, clampf(force - .5, 0.0, 1.0)), 5.5, 150.0, randf_range(.92, 1.09))
	if force > 1.25 and surface != "flesh": _play("blast_%d" % (1 + randi() % 2), at, -4.0, 7.0, 170.0, randf_range(.9, 1.08))
	if surface in ["metal", "stone"] and randf() < (.55 if surface == "metal" else .28): _play("ricochet_%d" % (1 + randi() % 4), at, -9.0, 6.0, 120.0, randf_range(.85, 1.15))

func _burst(at: Vector3, energy: float, secs: float) -> void:
	for b: Array in _bursts:
		if now >= float(b[1]):
			var l: OmniLight3D = b[0]
			l.global_position = at
			l.light_energy = energy
			l.visible = true
			b[1] = now + secs
			b[2] = energy
			return

# ---------------------------------------------------------------- the shot

## pistol, smg, rifle, heavy, fifty, shotgun or quiet: which report a weapon has.
## A weapon's figures with no one's attachments on it (the others' guns).
static var _figures := {}
static func figures(id: String) -> Dictionary:
	var key := InteriorArsenal.resolve(id)
	if key == "": key = "ar15"
	if not _figures.has(key):
		var out: Dictionary = (InteriorGun.PROFILES[InteriorArsenal.class_of(key)] as Dictionary).duplicate(true)
		var own: Dictionary = InteriorArsenal.stats(key)
		for k: String in own: out[k] = own[k]
		out["id"] = key
		_figures[key] = out
	return _figures[key]

static func report_of(id: String, p: Dictionary) -> String:
	if float(p.get("volume", 4.0)) < 2.0 or id in ["whisper_vss"]: return "quiet"
	match InteriorArsenal.class_of(id):
		"pistol": return "heavy" if float(p.get("damage", 34.0)) >= 70.0 else "pistol"
		"shotgun": return "shotgun"
		"sniper": return "fifty" if float(p.get("damage", 160.0)) >= 300.0 else "heavy"
	var d := float(p.get("damage", 46.0))
	return "smg" if d <= 39.0 else ("heavy" if d >= 60.0 else "rifle")

const REPORT := {"pistol": [1.0, "far_light", .6], "smg": [0.0, "far_light", .55], "rifle": [2.5, "far_rifle", 1.0], "heavy": [4.5, "far_heavy", 1.35],
	"fifty": [7.0, "far_heavy", 2.0], "shotgun": [5.0, "far_heavy", 1.4], "quiet": [-16.0, "", .25]}

## A shot at `at` along `dir` by somebody else: what is seen at the muzzle and what is heard, near and far.
func shot(at: Vector3, dir: Vector3, id: String, p: Dictionary) -> void:
	var kind := report_of(id, p)
	muzzle(at, dir, kind, false)
	var rep: Array = REPORT[kind]
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(at) if cam != null else 0.0
	if d < 120.0:
		var near := clampf(1.0 - (d - 55.0) / 65.0, 0.0, 1.0)
		if near > .02: _play("shot_%s_%d" % [kind, 1 + randi() % 2], at, float(rep[0]) + linear_to_db(near), 14.0, 240.0, randf_range(.96, 1.04))
	if str(rep[1]) != "" and d > 40.0:
		var far := clampf((d - 40.0) / 60.0, 0.0, 1.0)
		_play("%s_%d" % [rep[1], 1 + randi() % 2], at, float(rep[0]) - 1.0 + linear_to_db(far), 42.0, 900.0, randf_range(.94, 1.04))

## Flame, sparks and powder smoke at a muzzle. `own`: the player's (the view model has its own flame).
func muzzle(at: Vector3, dir: Vector3, kind: String, own: bool) -> void:
	var big: float = REPORT[kind][2]
	var dark := lerpf(.55, 1.0, night)
	if not own:
		_spawn(false, at + dir * .06, Vector3.ZERO, 0, 0, .1 * big, .34 * big + .06, .045, Color(1.0, .78, .45), .95 * dark, 5.0, 3.0)
		_spawn(false, at + dir * .12, dir * 3.0, 0, 0, .12 * big, .22 * big, .05, Color(1.0, .55, .2), .8 * dark, 0.0, 2.2)
		if big > .5: _burst(at + dir * .3, 3.4 * big * lerpf(.35, 1.0, night), .05)
	var n := int((3.0 if own else 4.0) * big)
	if not mobile:
		for i in n:
			_spawn(false, at + dir * .05, _cone(dir, .3) * randf_range(4.0, 14.0), 4.0, 2.5, .006, .004, randf_range(.05, .2), Color(1.0, .7, .32), .9, 2.0, 3.0, .012)
	for i in int((2.0 if mobile else 3.0) * maxf(big, .5)):
		_spawn(true, at + dir * ((.45 if own else .08) + i * .1), _cone(dir, .35) * randf_range(.6, 2.6) + Vector3.UP * .15, -.25, 2.8, .06, randf_range(.3, .6) * maxf(big, .6) * (.75 if own else 1.2), randf_range(.45, .9) if own else randf_range(.8, 1.8), Color(.55, .55, .58), .07 if own else .3, 3.0, 1.0, 0.0, randf_range(-.7, .7))

# ---------------------------------------------------------------- what is heard

## 0.92: a dust or chip particle (`smoke`: the dust layer, else the sparks') for the built pieces' hits, falls and
## new pieces (build_fx.gd): the same pooled MultiMeshes, nothing made.
func puff(smoke: bool, at: Vector3, vel: Vector3, grav: float, damp: float, size0: float, size1: float, life: float, colour: Color, alpha: float, kind: float, heat := 1.0, stretch := 0.0, spin := 0.0) -> void:
	_spawn(smoke, at, vel, grav, damp, size0, size1, life, colour, alpha, kind, heat, stretch, spin)

## 0.92: any sound (a key of this folder's, or a res:// path) heard at `at` when it would arrive, on the gunfire's voices.
func sound(key: String, at: Vector3, db := 0.0, unit := 6.0, far := 120.0, pitch := 1.0) -> void:
	_play(key, at, db, unit, far, pitch)

func _stream(key: String) -> AudioStream:
	if not _streams.has(key):
		var path := key if key.begins_with("res://") else DIR + key + ".ogg"
		# (0.91: kept as samples, scripts/quick_sound.gd: an Ogg set up its decoder for every shot heard.)
		_streams[key] = InteriorQuickSound.of(load(path)) if ResourceLoader.exists(path) else null
	return _streams[key]

## `key` at `at`, when its sound gets here.
func _play(key: String, at: Vector3, db: float, unit: float, far: float, pitch: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(at) if cam != null else 0.0
	if d > far: return
	if _due.size() < 80:
		_due.append([now + d / SOUND, key, at, db, unit, far, pitch])
		_due_next = minf(_due_next, now + d / SOUND)

## (0.91: nothing looked over until the soonest is due: up to eighty waited in the list, each looked at every frame.)
var _due_next := INF
func _sound_tick() -> void:
	if now < _due_next: return
	_due_next = INF
	for i in range(_due.size() - 1, -1, -1):
		var e: Array = _due[i]
		if now < float(e[0]):
			_due_next = minf(_due_next, float(e[0]))
			continue
		_due.remove_at(i)
		var s := _stream(str(e[1]))
		if s == null: continue
		var v := _voices[_voice]
		_voice = (_voice + 1) % _voices.size()
		v.stop()
		v.stream = s
		v.unit_size = float(e[4])
		v.max_distance = float(e[5])
		v.volume_db = float(e[3])
		v.pitch_scale = float(e[6])
		v.global_position = e[2]
		v.play()

## A sound of the HUD's (flat, at once).
func ui(key: String, db := -8.0, pitch := 1.0) -> void:
	var s := _stream(key)
	if s == null: return
	var a := AudioStreamPlayer.new()
	a.stream = s
	a.volume_db = db
	a.pitch_scale = pitch
	add_child(a)
	a.play()
	a.finished.connect(a.queue_free)

func _process(delta: float) -> void:
	now += delta
	var coop: Variant = main.get("coop")
	night = 1.0
	if coop != null and bool(coop.get("active")) and coop.get("mission") != null and (coop.mission as Object).get("light_k") != null: night = float(coop.mission.light_k)
	_mats[0].set_shader_parameter("now", now)
	_mats[1].set_shader_parameter("now", now)
	_mats[2].set_shader_parameter("now", now)
	_mats[3].set_shader_parameter("now", now)
	_mats[3].set_shader_parameter("lit", lerpf(1.0, .2, night))
	_pixel_tick()
	_flights_tick(delta)
	for b: Array in _bursts:
		var l: OmniLight3D = b[0]
		if l.visible and now >= float(b[1]): l.visible = false
	_sound_tick()

## 1.01: one pixel of the 3D picture as an angle (the camera's view over the rendered height), for the tracers' least
## width; set when it changes by a percent (the field of view, the window, the render scale).
var _px := 0.0
func _pixel_tick() -> void:
	var vp := get_viewport()
	var cam := vp.get_camera_3d()
	if cam == null: return
	var high := maxf(vp.get_visible_rect().size.y * vp.scaling_3d_scale, 240.0)
	var px := 2.0 * tan(deg_to_rad(clampf(cam.fov, 5.0, 150.0)) * .5) / high
	if absf(px - _px) > _px * .01:
		_px = px
		_mats[0].set_shader_parameter("px", px)
		_mats[1].set_shader_parameter("px", px)

## Behind a loading screen: everything here drawn and read once (the first shot of a game compiles nothing).
func warm(at: Vector3) -> void:
	for s: String in SURFACES: impact(at, Vector3.UP, s, 1.4, true)
	muzzle(at, Vector3.FORWARD, "rifle", false)
	fly(at, Vector3.FORWARD, 400.0, 400.0, 12.0)
	# (The first light and the first decal of a game ready their pipelines too: shown a moment behind the screen.)
	for l in _lights: l.visible = true
	for b: Array in _bursts:
		(b[0] as Node3D).visible = true
		(b[0] as Node3D).global_position = main.player.global_position + Vector3.UP
		b[1] = now + .5
	if main.get("story") != null and main.story.gun != null:
		main.story.gun._decal(main.player.global_position, Vector3.UP, "dirt", null)
		var hole: Node3D = main.story.gun._decals.pop_back() if not main.story.gun._decals.is_empty() else null
		if hole != null: get_tree().create_timer(1.5).timeout.connect(hole.queue_free)
	for f in DirAccess.get_files_at(DIR):
		var name := f.trim_suffix(".import").trim_suffix(".remap")
		if name.ends_with(".ogg"): _stream(name.get_basename())
	# (0.91: and the squad's and the fighters' own shot, cry and fall made samples now, not at the first of each.)
	for path in ["res://assets/audio/sfx/gun_shot.ogg", "res://assets/audio/zombies/death_1.ogg", "res://assets/audio/zombies/attack_1.ogg"]:
		if ResourceLoader.exists(path): InteriorQuickSound.of(load(path))
