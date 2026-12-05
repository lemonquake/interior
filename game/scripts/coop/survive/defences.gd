extends Node3D
## Survive the Night (0.86): the defences that fight for the squad, built like any other piece (build.gd: "sentry" and
## "spikes", cell pieces made at the Materializer).
##
## - Sentry gun: a battle rifle on a swivel over a tripod in a ring of sandbags. It turns to the nearest infected it can
##   see within RANGE and fires on its own. 0.92: from its own belt of MAG rounds, a second's reload from what it holds
##   besides (up to RESERVE), topped up by hand (Sentry Gun Ammo, or scrap and powder: survive.gd `load_sentry`); an
##   empty one is a silent gun. Its kills are its builder's. The infected tear at it when they pass it (build.gd health,
##   three damage looks, broken like a wall).
## - Spike trap: a frame of sharpened stakes flat on the ground (no collider: they walk on to it). Each infected on it
##   is cut and stumbles every SPIKE_EVERY seconds; each cut wears the trap down.
##
## The host aims, fires and cuts; every game draws the guns turning and firing from the host's word (`sv_shot`).

const BuildScript := preload("res://scripts/coop/survive/build.gd")
const GUN := "bulwark_g3"
const RANGE := 23.8              # 0.92: 34 m before (cut by 30%)
const FIRE_GAP := .5              # 0.92: .2 s before (its rate cut by 60%)
const MAG := 50                   # 0.92: its belt; then RELOAD seconds to feed the next from its reserve
const RELOAD := 1.0
const RESERVE := 200              # 0.92: what it holds besides its belt
const LOOK_GAP := .25
const DAMAGE := 26.0
const KNOCK := 60.0
const SPIKE_EVERY := .55
const SPIKE_HURT := 14.0
const SPIKE_WEAR := 9.0
const HEAD_Y := 1.32

var sv
var guns := {}             # piece id -> {pivot, flash, light, yaw, pitch, aim, target, wait, look, shot_t}
var _rev := -1
var _spike_wait := 0.0
var _gun_scene: PackedScene
var _flash_mat: StandardMaterial3D
var shots := 0             # (host) rounds fired by every sentry so far (tests, the Stats page)
var reloads := 0           # (every game) belts fed (tests)
var ammo := {}             # 0.92: piece id -> [in its belt, in reserve, reload left (s)] (the host's; the others' from `apply`)
var blackout := false      # (extras.gd, the Blackout omen) no lamp burns
var cuts := 0              # (host) cuts by every spike trap so far

func setup(owner) -> void:
	sv = owner
	name = "Defences"
	_gun_scene = InteriorArsenal.scene(GUN)
	if _gun_scene == null and ResourceLoader.exists(InteriorArsenal.model_path(GUN)): _gun_scene = load(InteriorArsenal.model_path(GUN))
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, .78, .4)
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

## 0.92: the guns' rounds, to the other games (survive.gd `pack_state`, pvp.gd `_pack_slow`).
func pack() -> Dictionary:
	var out := {}
	for id in ammo: out[id] = [int(ammo[id][0]), int(ammo[id][1]), 1 if float(ammo[id][2]) > 0.0 else 0]
	return out

func apply(d: Dictionary) -> void:
	if sv.multiplayer.is_server(): return
	for id in ammo.keys():
		if not d.has(id): ammo.erase(id)
	for id in d: ammo[int(id)] = [int(d[id][0]), int(d[id][1]), RELOAD if int(d[id][2]) == 1 else 0.0]

## Gun `id`'s rounds: [in its belt, in reserve] (a new one: full).
func rounds_of(id: int) -> Array:
	var a: Array = ammo.get(id, [MAG, RESERVE, 0.0])
	return [int(a[0]), int(a[1])]

## (host) A round out of gun `id`'s belt (true), or none: an empty belt is fed from the reserve (RELOAD seconds, seen
## and heard on every game), an empty reserve leaves it silent.
func take_round(id: int) -> bool:
	if not ammo.has(id): ammo[id] = [MAG, RESERVE, 0.0]
	var a: Array = ammo[id]
	if float(a[2]) > 0.0: return false
	if int(a[0]) <= 0:
		if int(a[1]) > 0:
			a[2] = RELOAD
			sv.sv_sentry_reload.rpc(id)
		return false
	a[0] = int(a[0]) - 1
	return true

## (host, every tick) Belts being fed: full after RELOAD seconds.
func ammo_tick(delta: float) -> void:
	for id in ammo:
		var a: Array = ammo[id]
		if float(a[2]) <= 0.0: continue
		a[2] = float(a[2]) - delta
		if float(a[2]) <= 0.0:
			var n := mini(MAG - int(a[0]), int(a[1]))
			a[0] = int(a[0]) + n
			a[1] = int(a[1]) - n
			a[2] = 0.0

## (host) `n` rounds put into gun `id`'s reserve (as many as it has room for). Returns how many went in.
func load_rounds(id: int, n: int) -> int:
	if not ammo.has(id): ammo[id] = [MAG, RESERVE, 0.0]
	var a: Array = ammo[id]
	var k := clampi(n, 0, RESERVE - int(a[1]))
	a[1] = int(a[1]) + k
	return k

## (every game) The host says gun `id` is feeding a new belt: it tips down, the box at its side comes off and back.
func reloaded(id: int) -> void:
	reloads += 1
	var g: Dictionary = guns.get(id, {})
	if g.is_empty(): return
	g.rl_t = RELOAD
	var fx := InteriorGunFx.of(sv.session.main)
	if fx == null: return
	var at: Vector3 = (g.pivot as Node3D).global_position
	fx.sound("res://assets/audio/sfx/gun_mag_out.ogg", at, -3.0, 5.0, 45.0, randf_range(.85, .95))
	get_tree().create_timer(RELOAD * .62, false).timeout.connect(func() -> void:
		if is_inside_tree(): fx.sound("res://assets/audio/sfx/gun_mag_in.ogg", at, -3.0, 5.0, 45.0, randf_range(.85, .95)))
	get_tree().create_timer(RELOAD * .9, false).timeout.connect(func() -> void:
		if is_inside_tree(): fx.sound("res://assets/audio/sfx/gun_rack.ogg", at, -5.0, 5.0, 45.0, randf_range(.9, 1.0)))

# ---------------------------------------------------------------- 0.87, 0.92: floodlights (every game)

## 0.92: a floodlight is a real light, as a survivor's torch is: a work lamp on a mast, a white spot light thrown down at
## the ground ahead of it (its pool about 14 m out) from dusk to dawn, a beam in the air and a glare off its glass that
## is blinding from in front. PC: the LAMPS_LIT nearest the eye burn, the LAMPS_SHADOW nearest of them throwing
## shadows; phones: the nearest LAMPS_LIT_PHONE, no shadows (the beam and the glare on all of them). Each can be switched
## off and on (E at it: a lit lamp draws the infected, survive.gd `_lure`).
##
## 0.95 (the owner: "I have 10 floodlights, and I could only see 3 opening their lights"): seen from behind (from inside
## the walls, the lamps aimed out over them) a burning lamp showed nothing at all: its glass and its glare face away, its
## beam was faded out whenever the view ran along its axis (meant for standing in its light, looking into it, but from
## behind it ran along it too), and only the LAMPS_LIT nearest the player threw a real light. Now the beam fades only
## looked into from in front; a halo round the head shows from any side (fainter from behind); the real lights go to the
## lamps whose light the camera sees, nearest first (`_lamp_rank`); and every other burning lamp lays down its own pool
## (`_pool_mesh`: the light the real one gives the ground, worked out once when it is built, drawn added), the two
## crossing over in POOL_FADE seconds. Every lamp that burns reads as lit, from anywhere, on every peer.
const LAMPS_LIT := 6
const LAMPS_LIT_PHONE := 2
const LAMPS_SHADOW := 2
const BEAM_LEN := 16.0
const BEAM_R := 4.4
## The real light (`_make_lamp`) and the pool laid down in its place (`_pool_mesh`, worked out from the same numbers).
const SPOT_ENERGY := 15.0
const SPOT_RANGE := 46.0
const SPOT_ANGLE := 31.0
const SPOT_ANGLE_ATT := 1.5
const SPOT_ATT := .75
const SPOT_COLOR := Color(1.0, .95, .86)
## What the ground gives back of the real light (how bright and what colour: the forest floor's brown), so a pool laid
## down matches a real one (tests/survive_lamp_count.gd --calibrate, its colour from the pictures).
const POOL_GAIN := .062
const POOL_FADE := .35
## (A pool's points: along the beam from the lamp's foot, and across it.)
const POOL_ALONG := [.5, 1.5, 2.5, 3.5, 4.6, 5.8, 7.2, 8.8, 10.6, 12.6, 15.0, 17.8, 21.0, 25.0, 30.0, 36.0, 43.0]
const POOL_ACROSS := 15
const BEAM_SOFT := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float k = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float edge = pow(abs(dot(NORMAL, VIEW)), 1.6);
	float d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float behind = -v.z / v.w - (-VERTEX.z);
	float fade = smoothstep(0.0, 1.0, clamp(behind / 3.2, 0.0, 1.0));
	float near = clamp(-VERTEX.z / 2.5, 0.0, 1.0);
	float drift = 0.85 + 0.15 * sin(UV.x * 37.0 + TIME * 0.6 + UV.y * 9.0);
	ALBEDO = vec3(1.0, .95, .84);
	// Seen from in front, standing in its light, the lamp's glare shows it, not a wall of haze: fades as the view
	// lines up with the beam looking into it. (0.95: only then: from behind, the view along the beam the same way it
	// runs, it is how a burning lamp aimed away is seen at all. The model's +Y runs back toward the lamp.)
	vec3 axis = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float side = 1.0 - smoothstep(0.45, 0.9, -dot(VIEW, axis));
	// (From behind the faces are seen nearly flat on: the edge term would all but hide it.)
	// (Seen so it is brightest by the head and gone well before its far rim: a disc round the lamp otherwise.)
	float behind_k = smoothstep(0.2, 0.8, dot(VIEW, axis));
	edge = mix(edge, max(edge, 0.3), behind_k);
	// (Faint: over the night's near-black, three beams' six faces added up to a wall of grey at .03.)
	ALPHA = k * .01 * pow(1.0 - along, 2.1 + 2.4 * behind_k) * edge * fade * near * drift * side;
}
"""
const BEAM_PLAIN := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float k = 0.0;
void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float edge = pow(abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = vec3(1.0, .95, .84);
	vec3 axis = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float side = 1.0 - smoothstep(0.45, 0.9, -dot(VIEW, axis));
	float behind_k = smoothstep(0.2, 0.8, dot(VIEW, axis));
	edge = mix(edge, max(edge, 0.3), behind_k);
	ALPHA = k * .012 * pow(1.0 - along, 3.0 + 2.4 * behind_k) * edge * side;
}
"""
## 0.95: a burning lamp's pool where it has no real light this frame: the light a real one would give the ground (the
## vertices' colour, `_pool_mesh`), added, as fogged as the ground under it.
const POOL := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float k = 0.0;
uniform float fog = 0.0;
uniform vec3 tint = vec3(1.0, .72, .33);
void fragment() {
	float seen = exp(-fog * length(VERTEX));
	ALBEDO = tint * COLOR.r * k * seen;
}
"""
## The glare: a billboard at the glass, brightest seen from in front of the lamp (its node's +Z is toward the lamp's aim).
const GLARE := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float k = 0.0;
varying float facing;
void vertex() {
	vec3 face = normalize(MODEL_MATRIX[2].xyz);
	vec3 to_eye = normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	facing = clamp(dot(face, to_eye), 0.0, 1.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r2 = dot(c, c);
	float core = exp(-r2 * 14.0);
	// (Down to nothing before the quad's edge: its square showed round the lamp otherwise.)
	// (0.95: falling off sooner and over longer: seen from behind, where only it shows, its rim read as a disc.)
	float halo = exp(-r2 * 4.5) * .34 * (1.0 - smoothstep(.3, 1.0, sqrt(r2)));
	float streak = exp(-abs(c.y) * 30.0) * (1.0 - smoothstep(.2, 1.0, abs(c.x))) * .45;
	float seen = .05 + .95 * pow(facing, 2.5);
	ALBEDO = vec3(1.0, .95, .86);
	// (0.95: the halo, the lit air round the head, shows from any side, fainter from behind; the glass's core and its
	// streak only from in front, as before.)
	ALPHA = clamp((core * seen + streak * seen * seen + halo * max(seen * seen, .3)) * k, 0.0, 1.0);
}
"""
var lamps := {}            # piece id -> {light, beam, glass, glare, at, dir, pool, ground (its laid-down pool), real 0..1}
var _beam_mat: ShaderMaterial
var _glare_mat: ShaderMaterial
var _glass_mat: StandardMaterial3D
var _pool_shader: Shader
var _lamp_k := -1.0
var lit_now := 0           # (tests, the Stats page) lamps burning with a real light this frame
var pools_now := 0         # 0.95 (tests) burning lamps with a laid-down pool showing this frame
## 0.95 (tests): the real lights allowed (-1: LAMPS_LIT, LAMPS_LIT_PHONE on phones).
var lamp_budget := -1

func _lamp_mats() -> void:
	if _beam_mat != null: return
	_beam_mat = ShaderMaterial.new()
	var sh := Shader.new()
	# (PC: faded where it meets the ground or anything else, by the depth behind it: a hard line there otherwise.
	# Phones' renderer gets the plain one, fainter.)
	sh.code = BEAM_SOFT if not sv.session.main.mobile else BEAM_PLAIN
	_beam_mat.shader = sh
	_glare_mat = ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = GLARE
	_glare_mat.shader = gs
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glass_mat.albedo_color = Color(1.0, .96, .88)
	_pool_shader = Shader.new()
	_pool_shader.code = POOL

## 0.95: what the real light (`_make_lamp`'s numbers) gives the ground at `p` (its normal up), from a lamp at `at`
## aimed `dir`, before its energy: Godot's own falloffs (by distance to its range, and toward the cone's rim) and the
## angle the light comes in at.
static func spot_on_ground(at: Vector3, dir: Vector3, p: Vector3) -> float:
	var v := p - at
	var d := v.length()
	if d < .05 or d >= SPOT_RANGE: return 0.0
	var l := v / d
	var cut := cos(deg_to_rad(SPOT_ANGLE))
	var scos := l.dot(dir)
	if scos <= cut: return 0.0
	var rim := maxf(.0001, (1.0 - scos) / (1.0 - cut))
	var cone := 1.0 - pow(rim, SPOT_ANGLE_ATT)
	var nd := d / SPOT_RANGE
	nd *= nd
	nd *= nd
	nd = maxf(1.0 - nd, 0.0)
	nd *= nd
	return nd * pow(d, -SPOT_ATT) * cone * maxf(-l.y, 0.0)

## 0.95: the pool lamp `at` (aimed `dir`) lays on the ground where it has no real light: a sheet over the ground along
## the beam (its points on the forest's ground, a few centimetres over it), each point as lit as the real light would
## light it (`spot_on_ground`, in the vertex colour). In world space (the node stays at the origin).
func _pool_mesh(at: Vector3, dir: Vector3) -> ArrayMesh:
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length_squared() > .0001 else Vector3.BACK
	var across := flat.cross(Vector3.UP)
	var foot := Vector3(at.x, 0.0, at.z)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var spread := tan(deg_to_rad(SPOT_ANGLE + 4.0))
	for a: float in POOL_ALONG:
		var half := .8 + a * spread * 1.15
		for s in POOL_ACROSS:
			var u := -1.0 + 2.0 * float(s) / float(POOL_ACROSS - 1)
			var p := foot + flat * a + across * (u * half)
			var gy: float = sv.forest.height_at(p) if sv.forest != null else sv.origin.y
			p.y = gy + .05
			verts.append(p)
			var e := spot_on_ground(at, dir, Vector3(p.x, gy, p.z)) * SPOT_ENERGY * POOL_GAIN
			cols.append(Color(e, e, e, 1.0))
	var idx := PackedInt32Array()
	var n := POOL_ACROSS
	for r in POOL_ALONG.size() - 1:
		for s in n - 1:
			var a0 := r * n + s
			# (Faces up: clockwise seen from above, Godot's front.)
			idx.append_array([a0, a0 + n, a0 + 1, a0 + 1, a0 + n, a0 + n + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

func _make_lamp(id: int) -> void:
	_lamp_mats()
	var st = sv.structures
	var xf: Transform3D = st.transform_of(st.pieces[id])
	var head: Basis = xf.basis * Basis(Vector3.RIGHT, BuildScript.LAMP_TILT)
	var at: Vector3 = xf * BuildScript.LAMP_AT + head * Vector3(0, 0, .23)
	var dir: Vector3 = (head * Vector3.BACK).normalized()
	var look := Basis.looking_at(dir, Vector3.UP)
	var beam := MeshInstance3D.new()
	beam.name = "Floodlight beam %d" % id
	var cone := CylinderMesh.new()
	cone.top_radius = .26
	cone.bottom_radius = BEAM_R
	cone.height = BEAM_LEN
	cone.radial_segments = 16
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	beam.mesh = cone
	beam.material_override = _beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.set_meta("no_range", true)
	beam.set_meta("no_shoot", true)
	add_child(beam)
	# (The cone's narrow end at the lamp, its length along the beam.)
	beam.global_transform = Transform3D(look * Basis(Vector3.RIGHT, PI * .5), at + dir * BEAM_LEN * .5)
	beam.visible = false
	# The glass alight (the built lamp's own glass is dark: this is over it while it burns) and its glare.
	var glass := MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(.5, .34)
	glass.mesh = gq
	glass.material_override = _glass_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.set_meta("no_range", true)
	add_child(glass)
	glass.global_transform = Transform3D(head, xf * BuildScript.LAMP_AT + head * Vector3(0, 0, .186))
	glass.visible = false
	var glare := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(2.6, 2.6)
	glare.mesh = fq
	glare.material_override = _glare_mat
	glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glare.set_meta("no_range", true)
	add_child(glare)
	glare.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), at + dir * .06)
	glare.visible = false
	var light := SpotLight3D.new()
	light.name = "Floodlight %d" % id
	light.set_meta("no_shoot", true)
	light.light_color = SPOT_COLOR
	light.light_energy = 0.0
	light.spot_range = SPOT_RANGE
	light.spot_angle = SPOT_ANGLE
	light.spot_angle_attenuation = SPOT_ANGLE_ATT
	light.spot_attenuation = SPOT_ATT
	light.light_specular = .45
	light.light_volumetric_fog_energy = .6
	light.shadow_enabled = false
	light.shadow_bias = .04
	light.shadow_normal_bias = 1.2
	light.shadow_blur = 1.3
	light.distance_fade_enabled = true
	light.distance_fade_begin = 110.0
	light.distance_fade_length = 25.0
	add_child(light)
	light.global_transform = Transform3D(look, at)
	light.visible = false
	# Where its pool lies: along the beam to the ground.
	var pool := at + dir * 14.0
	for n in 3:
		var gy: float = sv.forest.height_at(pool) if sv.forest != null else sv.origin.y
		pool = at + dir * clampf((at.y - gy) / maxf(-dir.y, .05), 2.0, 40.0)
	# 0.95: the pool it lays down itself while one of the real lights is elsewhere (its own material: its own fade).
	var ground := MeshInstance3D.new()
	ground.name = "Floodlight pool %d" % id
	ground.mesh = _pool_mesh(at, dir)
	var gm := ShaderMaterial.new()
	gm.shader = _pool_shader
	ground.material_override = gm
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.set_meta("no_range", true)
	ground.set_meta("no_shoot", true)
	add_child(ground)
	ground.global_transform = Transform3D.IDENTITY
	ground.visible = false
	lamps[id] = {"light": light, "beam": beam, "glass": glass, "glare": glare, "at": at, "dir": dir, "pool": pool, "ground": ground, "gmat": gm, "real": 0.0}

## 0.87 (phones, behind the loading screen: survive.gd `_warm_view`) a beam, a glare and a lit glass drawn once at `at`,
## so their looks are ready.
func warm_beam(at: Vector3) -> Node3D:
	_lamp_mats()
	var holder := Node3D.new()
	holder.name = "Warm beam"
	var mi := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = .2
	cone.bottom_radius = 1.0
	cone.height = 3.0
	mi.mesh = cone
	mi.material_override = _beam_mat
	holder.add_child(mi)
	var pm := ShaderMaterial.new()
	pm.shader = _pool_shader
	pm.set_shader_parameter("k", .01)
	for m: Material in [_glare_mat, _glass_mat, pm]:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(.6, .6)
		q.mesh = qm
		q.material_override = m
		q.position = Vector3(.8 if m == _glass_mat else (-.8 if m == _glare_mat else 0.0), 0 if m != pm else -.6, .4)
		holder.add_child(q)
	holder.position = at
	return holder

const HordeN := preload("res://scripts/horde_native.gd")
## (every game) Lamp `id` burns now: night, switched on, its glass whole, no blackout. (1.00: kept in GDScript, a few
## lookups that cost the same across the native boundary; lure_near's native copy, HordeNative.lamp_on, matches it.)
func lamp_on(id: int) -> bool:
	if blackout or _lamp_k < .3 or not lamps.has(id): return false
	var p: Dictionary = sv.structures.pieces.get(id, {})
	return not p.is_empty() and not bool(p.get("off", false)) and sv.structures._state(p) < 2

## 0.95 (stalkers.gd, on every peer: a Shade near a lamp puts it out to look at while it is there) lamp `id` put out
## to look at or back: its light, beam, glare, glass and pool hidden, and it takes none of the real lights meanwhile.
## (Only how it looks: it still burns for `lamp_on` and `lure_near`.)
var _dimmed := {}
func lamp_dim(id: int, dim: bool) -> void:
	if dim: _dimmed[id] = true
	else: _dimmed.erase(id)

## 0.95 (stalkers.gd) the lamps burning now and not put out to look at: [id, where its light comes from, the beam's
## direction (normalised), its reach, the cosine of half its cone's angle] each.
func lamp_beams() -> Array:
	var out: Array = []
	for id in lamps:
		if not lamp_on(id) or _dimmed.has(id): continue
		out.append([id, lamps[id].at, lamps[id].dir, SPOT_RANGE, cos(deg_to_rad(SPOT_ANGLE))])
	return out

## (host) The burning lamp nearest `at` within `r`, by where its light falls: [id, its pool, the lamp] or [].
func lure_near(at: Vector3, r: float) -> Array:
	# 1.00: the same in native code where it is built (scripts/horde_native.gd).
	if HordeN.native != null: return HordeN.native.lure_near(self, at, r)
	var best: Array = []
	var best_d := r
	for id in lamps:
		if not lamp_on(id): continue
		var pool: Vector3 = lamps[id].pool
		var d := Vector2(pool.x - at.x, pool.z - at.z).length()
		if d < best_d:
			best_d = d
			best = [id, pool, lamps[id].at]
	return best

## (every game) Lamp `id` switched on or off: its switch heard.
func switched(id: int) -> void:
	var l: Dictionary = lamps.get(id, {})
	var fx := InteriorGunFx.of(sv.session.main)
	if l.is_empty() or fx == null: return
	fx.sound("res://assets/audio/sfx/lock_turn.ogg", l.at, -6.0, 4.0, 30.0, 1.7)

func _lamps_frame(delta: float) -> void:
	var k: float = clampf((float(sv.light_k) - .45) * 2.2, 0.0, 1.0)
	_lamp_k = move_toward(maxf(_lamp_k, 0.0), k, delta * .8)
	lit_now = 0
	if lamps.is_empty(): return
	if _beam_mat != null:
		_beam_mat.set_shader_parameter("k", _lamp_k)
		_glare_mat.set_shader_parameter("k", _lamp_k)
		_glass_mat.albedo_color = Color(.3, .29, .26).lerp(Color(1.0, .96, .88), _lamp_k)
	var mobile: bool = sv.session.main.mobile
	var budget := lamp_budget if lamp_budget >= 0 else (LAMPS_LIT_PHONE if mobile else LAMPS_LIT)
	# 0.95: the real lights to the burning lamps whose light this peer's camera sees, nearest first (`_lamp_rank`); the
	# rest lay their pools down themselves. (0.92 gave them to the nearest the player, whichever way they shone.)
	var cam := get_viewport().get_camera_3d()
	var eye: Vector3 = cam.global_position if cam != null else sv.session.main.player.global_position
	var fwd: Vector3 = -cam.global_basis.z if cam != null else Vector3.ZERO
	var ranked: Array = []
	for id in lamps:
		if lamp_on(id) and _lamp_k > .01 and not _dimmed.has(id): ranked.append([_lamp_rank(lamps[id], eye, fwd), id])
	ranked.sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))
	var burning := {}
	for i in ranked.size(): burning[ranked[i][1]] = i < budget
	# (The shadows, as in 0.92: the LAMPS_SHADOW real ones nearest the player, so they do not jump about as the view turns.)
	var me: Vector3 = sv.session.main.player.global_position
	var shadowed: Array = []
	if not mobile:
		var by_me: Array = []
		for id in burning:
			if burning[id]: by_me.append([(lamps[id].at as Vector3).distance_squared_to(me), id])
		by_me.sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))
		for i in mini(LAMPS_SHADOW, by_me.size()): shadowed.append(by_me[i][1])
	var fog: float = 0.0
	var env = sv.get("_env")
	if env is Environment and (env as Environment).fog_enabled: fog = (env as Environment).fog_density
	var n_lit := 0
	var n_pools := 0
	for id in lamps:
		var l: Dictionary = lamps[id]
		var on := burning.has(id)
		(l.beam as Node3D).visible = on
		(l.glass as Node3D).visible = on
		(l.glare as Node3D).visible = on
		var want := 1.0 if on and bool(burning[id]) else 0.0
		# (Crossing over while it burns; a lamp coming on starts as it will be.)
		var was_lit := (l.light as Node3D).visible or (l.ground as Node3D).visible
		l.real = move_toward(float(l.real), want, delta / POOL_FADE) if on and was_lit else want
		var real := float(l.real)
		var light: SpotLight3D = l.light
		light.visible = on and real > .002
		if light.visible:
			light.light_energy = SPOT_ENERGY * _lamp_k * real
			light.shadow_enabled = id in shadowed
			n_lit += 1
		var g: MeshInstance3D = l.ground
		var gk := _lamp_k * (1.0 - real) if on else 0.0
		g.visible = gk > .002
		if g.visible:
			n_pools += 1
			var gm: ShaderMaterial = l.gmat
			gm.set_shader_parameter("k", gk)
			gm.set_shader_parameter("fog", fog)
	lit_now = n_lit
	pools_now = n_pools

## 0.95: how much lamp `l`'s real light is wanted (lower first): how far its light is from the eye, its beam's middle
## where it falls; far behind when neither the lamp, its beam nor its pool is before the eye (unless close by: its light
## falls round the eye); a lamp already with a real light kept a little ahead, so they do not change hands as the view
## sways.
func _lamp_rank(l: Dictionary, eye: Vector3, fwd: Vector3) -> float:
	var at: Vector3 = l.at
	var pool: Vector3 = l.pool
	var mid := (at + pool) * .5
	var score := eye.distance_to(mid)
	if fwd != Vector3.ZERO:
		var seen := false
		for p: Vector3 in [at, mid, pool, at.lerp(pool, .25), pool + (pool - at) * .4]:
			var v := p - eye
			var d := v.length()
			if d < 7.0 or v.dot(fwd) > d * .3:
				seen = true
				break
		if not seen: score += 1000.0
	if float(l.real) > .5: score *= .8
	return score

# ---------------------------------------------------------------- every game: the guns drawn

func frame(delta: float) -> void:
	var st = sv.structures
	if st.revision != _rev:
		_rev = st.revision
		for id in guns.keys():
			if not st.pieces.has(id) or str(st.pieces[id].t) != "sentry":
				(guns[id].pivot as Node3D).get_parent().queue_free()
				guns.erase(id)
				ammo.erase(id)
		for id in st.pieces:
			if str(st.pieces[id].t) == "sentry" and not guns.has(id):
				_make_gun(id)
				if not ammo.has(id): ammo[id] = [MAG, RESERVE, 0.0]
		for id in ammo.keys():
			if not st.pieces.has(id): ammo.erase(id)
		for id in lamps.keys():
			if not st.pieces.has(id) or str(st.pieces[id].t) != "floodlight":
				for part in ["beam", "light", "glass", "glare", "ground"]: (lamps[id][part] as Node).queue_free()
				lamps.erase(id)
				_dimmed.erase(id)
		for id in st.pieces:
			if str(st.pieces[id].t) == "floodlight" and not lamps.has(id): _make_lamp(id)
	_lamps_frame(delta)
	for id in guns:
		var g: Dictionary = guns[id]
		var pivot: Node3D = g.pivot
		var want: Vector3 = g.aim
		if want.is_finite():
			var to: Vector3 = want - pivot.global_position
			g.yaw = lerp_angle(float(g.yaw), atan2(to.x, to.z), 1.0 - exp(-14.0 * delta))
			g.pitch = lerpf(float(g.pitch), clampf(atan2(to.y, Vector2(to.x, to.z).length()), -.5, .6), 1.0 - exp(-14.0 * delta))
		else:
			# (Nothing to shoot: a slow sweep.)
			g.yaw = float(g.yaw) + delta * .35
			g.pitch = lerpf(float(g.pitch), 0.0, 1.0 - exp(-3.0 * delta))
		# 0.92: feeding a new belt: it tips down, the box at its side drops off and comes back.
		var dip := 0.0
		if float(g.get("rl_t", 0.0)) > 0.0:
			g.rl_t = float(g.rl_t) - delta
			dip = sin(PI * clampf(1.0 - float(g.rl_t) / RELOAD, 0.0, 1.0))
			(g.box as Node3D).position = Vector3(-.13 - .1 * dip, -.02 - .22 * dip, .02)
		elif (g.box as Node3D).position.y < -.021: (g.box as Node3D).position = Vector3(-.13, -.02, .02)
		pivot.global_rotation = Vector3(-float(g.pitch) + .5 * dip, float(g.yaw), .12 * dip)
		g.shot_t = float(g.shot_t) - delta
		var lit: bool = float(g.shot_t) > 0.0
		(g.flash as Node3D).visible = lit
		(g.light as OmniLight3D).visible = lit and not sv.session.main.mobile

func _make_gun(id: int) -> void:
	var st = sv.structures
	var p: Dictionary = st.pieces[id]
	var base := Node3D.new()
	base.name = "Sentry %d" % id
	add_child(base)
	base.global_transform = st.transform_of(p)
	var pivot := Node3D.new()
	base.add_child(pivot)
	pivot.position = Vector3(0, HEAD_Y, 0)
	if _gun_scene != null:
		var gun: Node3D = _gun_scene.instantiate()
		pivot.add_child(gun)
		# (The arsenal's models point their muzzle along +Z.)
		gun.position = Vector3(0, .04, -.12)
	# A drum of rounds at its side and the swivel's block.
	var block := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(.12, .1, .22)
	block.mesh = bm
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(.16, .17, .17)
	steel.metallic = .8
	steel.roughness = .45
	block.material_override = steel
	block.position = Vector3(0, -.06, 0)
	pivot.add_child(block)
	var box := MeshInstance3D.new()
	var boxm := BoxMesh.new()
	boxm.size = Vector3(.12, .14, .26)
	box.mesh = boxm
	var olive := StandardMaterial3D.new()
	olive.albedo_color = Color(.24, .27, .17)
	olive.roughness = .7
	box.material_override = olive
	box.position = Vector3(-.13, -.02, .02)
	pivot.add_child(box)
	var flash := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(.32, .32)
	flash.mesh = q
	flash.material_override = _flash_mat
	flash.position = Vector3(0, .06, .95)
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.visible = false
	pivot.add_child(flash)
	var flash2 := flash.duplicate() as MeshInstance3D
	flash2.rotation.y = PI * .5
	flash.add_child(flash2)
	flash2.position = Vector3.ZERO
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, .7, .35)
	light.light_energy = 2.2
	light.omni_range = 6.0
	light.shadow_enabled = false
	light.visible = false
	light.position = Vector3(0, .06, 1.0)
	pivot.add_child(light)
	var yaw: float = (st.transform_of(p) as Transform3D).basis.get_euler().y
	guns[id] = {"pivot": pivot, "flash": flash, "light": light, "yaw": yaw, "pitch": 0.0, "aim": Vector3.INF, "target": -1,
		"wait": 0.0, "look": randf() * LOOK_GAP, "shot_t": 0.0, "dry": false, "box": box, "rl_t": 0.0}
	for m in base.find_children("*", "GeometryInstance3D", true, false): (m as GeometryInstance3D).set_meta("no_range", true)

## (every game) The host says gun `id` fired at `at`.
func shot(id: int, at: Vector3) -> void:
	var g: Dictionary = guns.get(id, {})
	if g.is_empty(): return
	g.aim = at
	g.shot_t = .05
	var pivot: Node3D = g.pivot
	# 0.88: its rounds are seen going, its report is the rifle's it is.
	var fx := InteriorGunFx.of(sv.session.main)
	if fx != null:
		var from: Vector3 = (g.flash as Node3D).global_position
		var dir: Vector3 = (at - from).normalized()
		var pr := InteriorGunFx.figures(GUN)
		fx.fly(from + dir * .4, dir, float(pr.velocity), float(pr.drag), InteriorGunFx.reach_of(pr), .9, Vector3.INF, true, pr, 0, 0)
		fx.shot(from, dir, GUN, pr)
		(g.flash as Node3D).rotation.z = randf() * TAU
		return
	var a := AudioStreamPlayer3D.new()
	a.stream = preload("res://assets/audio/sfx/gun_shot.ogg")
	a.unit_size = 9.0
	a.max_distance = 90.0
	a.volume_db = -3.0
	a.pitch_scale = randf_range(.92, 1.06)
	pivot.add_child(a)
	a.play()
	a.finished.connect(a.queue_free)
	(g.flash as Node3D).rotation.z = randf() * TAU

func aimed(id: int, at: Vector3) -> void:
	var g: Dictionary = guns.get(id, {})
	if not g.is_empty(): g.aim = at

# ---------------------------------------------------------------- the host: aiming, firing, the spikes

func tick(delta: float) -> void:
	var st = sv.structures
	var space := get_world_3d().direct_space_state
	ammo_tick(delta)
	for id in guns:
		var g: Dictionary = guns[id]
		if not st.pieces.has(id): continue
		g.look = float(g.look) - delta
		g.wait = float(g.wait) - delta
		var muzzle: Vector3 = (g.pivot as Node3D).global_position
		if float(g.look) <= 0.0:
			g.look = LOOK_GAP
			g.target = _pick(muzzle, space, int(g.target))
			if int(g.target) < 0 and g.aim.is_finite():
				g.aim = Vector3.INF
				sv.sv_sentry_aim.rpc(id, Vector3.INF)
		var z = sv.enemies.get(int(g.target))
		if z == null or z.dead or z.hp <= 0:
			g.target = -1
			continue
		z.tell_hits()   # (0.97: its bones where it is drawn, when nothing else has looked for them)
		var chest := (z.bodies as Dictionary).get("chest") as Node3D
		var at: Vector3 = chest.global_position if chest != null else z.position + Vector3.UP * 1.2
		if float(g.wait) > 0.0: continue
		# 0.92: out of its own belt (not the Ammo Chest); fed again from its reserve, silent when that is empty too.
		if not take_round(id):
			if not bool(g.dry):
				g.dry = true
				sv.sv_sentry_aim.rpc(id, at)
			g.wait = .25
			continue
		g.dry = false
		g.wait = FIRE_GAP * randf_range(.9, 1.15)
		shots += 1
		var owner_id: int = int(st.pieces[id].get("o", 1))
		if not sv.session.team.has(owner_id): owner_id = 1
		var dir := (at - muzzle).normalized()
		# (A head now and then, the legs: a gun on a swivel is not a marksman.)
		var roll := randf()
		var bone := "head" if roll < .12 else ("chest" if roll < .7 else ("spine" if roll < .85 else "thigh.L"))
		var body := (z.bodies as Dictionary).get(bone) as Node3D
		var point: Vector3 = body.global_position if body != null else at
		sv.sv_sentry_shot.rpc(id, point)
		if sv.session.team.has(owner_id): sv.damage(owner_id, int(z.key), bone, point, dir, DAMAGE * float((InteriorZombie.BODIES.get(bone, [0, 0, 0, 0, 0, 1.0]) as Array)[5]), KNOCK)
	_spike_wait -= delta
	if _spike_wait <= 0.0:
		_spike_wait = SPIKE_EVERY
		_spikes()

## The nearest live infected it can see (the last one kept while it still can).
func _pick(muzzle: Vector3, space: PhysicsDirectSpaceState3D, keep: int) -> int:
	var best := -1
	var best_d := RANGE
	for k in sv.enemies:
		var z = sv.enemies[k]
		if z.dead or z.hp <= 0: continue
		var d: float = z.position.distance_to(muzzle)
		if d > RANGE: continue
		if k == keep: d *= .7
		if d >= best_d: continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle + (z.position + Vector3.UP * 1.2 - muzzle).normalized() * .7, z.position + Vector3.UP * 1.2, 2))
		if not hit.is_empty(): continue
		best = k
		best_d = d
	return best

func _spikes() -> void:
	var st = sv.structures
	for id in st.pieces.keys():
		var p: Dictionary = st.pieces.get(id, {})
		if p.is_empty() or str(p.t) != "spikes": continue
		var c: Vector3 = st.transform_of(p).origin
		for k in sv.enemies.keys():
			var z = sv.enemies.get(k)
			if z == null or z.dead or z.hp <= 0 or z.has_meta("leap"): continue
			if absf(z.position.x - c.x) > BuildScript.W * .5 or absf(z.position.z - c.z) > BuildScript.W * .5 or absf(z.position.y - c.y) > 1.0: continue
			var owner_id: int = int(p.get("o", 1))
			if not sv.session.team.has(owner_id): owner_id = 1
			var leg := "shin.L" if randf() < .5 else "shin.R"
			z.tell_hits()
			var body := (z.bodies as Dictionary).get(leg) as Node3D
			var at: Vector3 = body.global_position if body != null else z.position + Vector3.UP * .4
			cuts += 1
			if not z.has_meta("sv_titan"):
				z.stun = maxf(z.stun, .45)
				z.stun_clip = "stagger_small"
			if sv.session.team.has(owner_id): sv.damage(owner_id, int(k), leg, at, Vector3.UP, SPIKE_HURT, 20.0, SPIKE_HURT * .8)
			if not st.pieces.has(id): break
			sv.damage_piece(id, SPIKE_WEAR * (4.0 if z.has_meta("sv_titan") else 1.0))
			if not st.pieces.has(id): break

## (host) A sentry within a step of `at` (-1: none): the infected tear at it as they pass.
func sentry_near(at: Vector3, r: float) -> int:
	var st = sv.structures
	for id in guns:
		if not st.pieces.has(id): continue
		var c: Vector3 = st.transform_of(st.pieces[id]).origin
		if Vector2(c.x - at.x, c.z - at.z).length() < r and absf(c.y - at.y) < 1.5: return id
	return -1
