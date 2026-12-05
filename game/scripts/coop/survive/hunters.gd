extends Node3D
## Survive the Night (0.93): five more of the night's own, mixed in among the rest from the second night (specials.gd
## gives each its kind: a town model + VARIANT * 7..11). Every peer dresses them from the kind alone (`dress`); what
## they do is the host's (`tick`, `at_wall`, and survive.gd `damage` for the helmet); how it looks while they do it is
## every peer's (`frame`: a climber flat to the face of a wall, the dust over a burrower, a charger's stride).
##
## - Iron Helmet (7): a pot of welded iron over the whole head, a slit to see out of. A round to the head rings off it
##   and does nothing else: the body has to be shot. Heavier than most (150).
## - Climber (8): one of the town's linemen, the headlamp, the coil of rope and the harness still on; twice as fast as
##   the rest. At a wall it does not hammer: up the face, over the top and down the far side, however many walls high,
##   logs and iron too; up onto a platform to a survivor the same way. What is low it is over in half the time.
## - Charger (9): a big one, scrap plate on his shoulders. He roars, then runs straight at a survivor he can see:
##   whoever he reaches he throws; a wall in his way takes the blow (most of a standard wall) and he goes down for a
##   moment.
## - Burrower (10): caked in mud. At a wall he goes into the ground and comes up inside, a few steps from a survivor;
##   nothing reaches him while he is under, and the ground over him smokes with dust.
## - Breaker (11): a worker in a hard hat with a length of pipe, after what fights back: the sentry guns, the
##   floodlights and the spike traps first, eight times as hard as the rest hit them.

const Specials := preload("res://scripts/coop/survive/specials.gd")
const BuildScript := preload("res://scripts/coop/survive/build.gd")

const IRON := 7
const CLIMBER := 8
const CHARGER := 9
const BURROWER := 10
const BREAKER := 11
const NAMES := {IRON: "Iron Helmet", CLIMBER: "Climber", CHARGER: "Charger", BURROWER: "Burrower", BREAKER: "Breaker"}
## The debug words (survive.gd `survive_debug`).
const WORDS := {"iron": IRON, "climber": CLIMBER, "charger": CHARGER, "burrower": BURROWER, "breaker": BREAKER}
## What they wear of the squad's gear (read behind the dusk with the night's models: survive.gd `_plan_night`).
const GEAR := {CHARGER: ["pauldron_scrap"], BREAKER: ["hardhat"]}
const LAMP := "cos_headlamp"

const IRON_HP := 150.0
## Up a wall's face, m/s; how far under the top its feet are when its hands go over.
const CLIMB_V := 2.7
const CLIMB_TOP := 1.25
const CLIMB_OVER := .5
## The climber flat to the wall: its crawl turned up (every peer), raised and brought in to the face.
const TILT := PI * .5
const TILT_UP := .85
const TILT_IN := .28
const CHARGE_V := 8.5
const CHARGE_NEAR := 6.5
const CHARGE_FAR := 26.0
const CHARGE_ROAR := 1.0
const CHARGE_TIME := 2.6
const CHARGE_REACH := 34.0
const CHARGE_TURN := .9
const CHARGE_HIT := 32
const CHARGE_WALL := 280.0
const DIG_DEPTH := 2.2
const DIG_DOWN := 1.1
const DIG_UP := .9
const DIG_V := 3.4
const DIG_MAX := 9.0
const DIG_WAIT := 12.0
## Came up short of its spot (none to be had yet, or too long under): it tries again this soon, DIG_TRIES times in a
## row, then gives up digging for DIG_WAIT and goes at the wall like the rest.
const DIG_AGAIN := 3.0
const DIG_TRIES := 3
const BREAK_R := 70.0
const BREAK_MUL := 8.0
const BREAK_WALL_MUL := 2.5
const MACHINES := ["sentry", "floodlight", "spikes"]

var sv
var session
var _figs: Array = []              # (every peer) the ones dressed here
var _iron_mat: StandardMaterial3D
var _slit_mat: StandardMaterial3D
var _mud_mat: StandardMaterial3D
var _mud_tint := {}                # (phones) body material id -> its mud-brown copy
const MUD_TINT := Color(.62, .5, .38)
var _webbing_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _lens_mat: StandardMaterial3D
var _rope_mat: StandardMaterial3D
var _dust_t := 0.0
var _scrape_t := 0.0

func setup(owner) -> void:
	sv = owner
	session = sv.session
	name = "Hunters"
	_iron_mat = _tex("rusty_metal_03", Color(.46, .44, .43), .86, 3.2)
	_slit_mat = StandardMaterial3D.new()
	_slit_mat.albedo_color = Color(.015, .012, .01)
	_slit_mat.roughness = 1.0
	_mud_mat = StandardMaterial3D.new()
	_mud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mud_mat.albedo_texture = load("res://assets/outdoor/textures/brown_mud_02/albedo.jpg")
	_mud_mat.albedo_color = Color(.78, .7, .6, .9)
	_mud_mat.roughness = .9
	_mud_mat.uv1_scale = Vector3.ONE * 4.0
	_webbing_mat = StandardMaterial3D.new()
	_webbing_mat.albedo_color = Color(.62, .36, .1)
	_webbing_mat.roughness = .9
	_steel_mat = StandardMaterial3D.new()
	_steel_mat.albedo_color = Color(.36, .36, .37)
	_steel_mat.metallic = .8
	_steel_mat.roughness = .42
	_rope_mat = StandardMaterial3D.new()
	_rope_mat.albedo_color = Color(.7, .58, .3)
	_rope_mat.roughness = .95
	_lens_mat = StandardMaterial3D.new()
	_lens_mat.albedo_color = Color(1.0, .93, .7)
	_lens_mat.emission_enabled = true
	_lens_mat.emission = Color(1.0, .9, .62)
	_lens_mat.emission_energy_multiplier = 7.0
	# (Their merged parts made now, behind the mode's loading, once for every figure: `_merge`.)
	_helm_mesh()
	_rope_mesh()
	_harness_mesh()
	_pipe_mesh()

func _tex(name_: String, tint: Color, metal: float, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var dir := "res://assets/outdoor/textures/%s/" % name_
	m.albedo_texture = load(dir + "albedo.jpg")
	m.albedo_color = tint
	if ResourceLoader.exists(dir + "normal.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(dir + "normal.jpg")
	if ResourceLoader.exists(dir + "roughness.jpg"): m.roughness_texture = load(dir + "roughness.jpg")
	m.metallic = metal
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	return m

static func now() -> float: return Time.get_ticks_msec() / 1000.0

# ---------------------------------------------------------------- the look (every peer)

## One of them made from its kind (specials.gd `dress`).
func dress(z, variant: int) -> void:
	# (0.98: its look changes and parts hang on its bones: drawn whole.)
	z._crowd_leave("look")
	z.set_meta("sv_hunt", variant)
	_figs.append(z)
	match variant:
		IRON: _iron(z)
		CLIMBER: _climber(z)
		CHARGER: _charger(z)
		BURROWER: _burrower(z)
		BREAKER: _breaker(z)

## (host) Health and pace (after mission.gd `spawn` has set the usual ones).
static func stats(z, variant: int) -> void:
	match variant:
		IRON:
			z.hp = IRON_HP
			z.speed = randf_range(1.8, 2.6)
		CLIMBER:
			z.hp = 85.0
			z.speed = randf_range(4.6, 5.6)
			z.sway = .05
		CHARGER:
			z.hp = 320.0
			z.speed = randf_range(2.0, 2.5)
			z.nerve = 1.0
			z.set_meta("ch_next", now() + randf_range(1.5, 3.5))
		BURROWER:
			z.hp = 120.0
			z.speed = randf_range(2.3, 3.0)
		BREAKER:
			z.hp = 170.0
			z.speed = randf_range(2.3, 2.9)
			z.nerve = 1.0

func _part(z, parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, basis := Basis.IDENTITY, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(basis, at)
	if not shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1 | 2 | InteriorZombie.RENDER_LAYER
	parent.add_child(mi)
	z._meshes.append(mi)
	return mi

## 0.93 (the NOW standard): a figure's small parts on one bone drawn as one mesh, a surface a material, made once and
## shared by every figure of its kind (a helmet of forty pieces was forty draws, each in the shadows too).
## `parts`: [[mesh, material, transform], ...].
var _merged := {}
func _merge(key: String, parts: Array) -> ArrayMesh:
	if _merged.has(key): return _merged[key]
	var tools := {}
	var order: Array = []
	for p: Array in parts:
		var mat: Material = p[1]
		if not tools.has(mat):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[mat] = st
			order.append(mat)
		(tools[mat] as SurfaceTool).append_from(p[0], 0, p[2])
	var am := ArrayMesh.new()
	for mat: Material in order:
		(tools[mat] as SurfaceTool).commit(am)
		am.surface_set_material(am.get_surface_count() - 1, mat)
	_merged[key] = am
	return am

func _on_bone(z, bone: String, label: String) -> Node3D:
	var sk: Skeleton3D = z.skeleton
	if sk == null or sk.find_bone(bone) < 0: return null
	var hold := BoneAttachment3D.new()
	hold.name = label
	hold.bone_name = bone
	sk.add_child(hold)
	return hold

static func _cyl(top: float, bottom: float, h: float, seg := 14) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

## The helmet: a drum of iron welded shut over the head (the head bone runs up it, its +Z to the face), a flat lid
## on it, a seam down the front and one round it, a flange at the neck, an eye slit under a brow plate, a few holes
## punched to breathe through, rivets round the lid and the rim.
const HELM_AT := Vector3(0, .1, .012)
func _iron(z) -> void:
	z.set_meta("sv_iron", true)
	var hold := _on_bone(z, "head", "Iron helmet")
	if hold == null: return
	_part(z, hold, _helm_mesh(), null, Vector3.ZERO)
	# (Its head hit box as big as the helmet: a round that strikes the iron is stopped by it.)
	var hb = (z.bodies as Dictionary).get("head")
	if hb != null:
		for c in (hb as Node).get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
				var cap := ((c as CollisionShape3D).shape as CapsuleShape3D).duplicate() as CapsuleShape3D
				cap.radius = maxf(cap.radius, .14)
				cap.height = maxf(cap.height, cap.radius * 2.0 + .06)
				(c as CollisionShape3D).shape = cap

static func _at(parts: Array, mesh: Mesh, mat: Material, pos: Vector3, b := Basis.IDENTITY) -> void:
	parts.append([mesh, mat, Transform3D(b, HELM_AT + pos)])

func _helm_mesh() -> ArrayMesh:
	if _merged.has("helm"): return _merged.helm
	var parts: Array = []
	_at(parts, _cyl(.125, .133, .3, 16), _iron_mat, Vector3.ZERO)
	_at(parts, _cyl(.131, .131, .022, 16), _iron_mat, Vector3(0, .155, 0))
	var flange := TorusMesh.new()
	flange.inner_radius = .13
	flange.outer_radius = .152
	flange.rings = 18
	flange.ring_segments = 4
	_at(parts, flange, _iron_mat, Vector3(0, -.148, 0), Basis.IDENTITY.scaled(Vector3(1.0, .6, 1.0)))
	var seam := TorusMesh.new()
	seam.inner_radius = .127
	seam.outer_radius = .137
	seam.rings = 18
	seam.ring_segments = 5
	_at(parts, seam, _iron_mat, Vector3.ZERO)
	_at(parts, _box(Vector3(.016, .29, .014)), _iron_mat, Vector3(0, 0, .131))
	_at(parts, _box(Vector3(.18, .02, .03)), _slit_mat, Vector3(0, .052, .12))
	_at(parts, _box(Vector3(.21, .03, .022)), _iron_mat, Vector3(0, .08, .128))
	for k in 5:
		var a := .25 + float(k % 3) * .14
		var y := -.04 - float(k / 3) * .035 - float(k % 3) * .004
		_at(parts, _cyl(.007, .007, .02, 6), _slit_mat, Vector3(sin(a) * .128, y, cos(a) * .128), Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, PI * .5))
	var rivet := SphereMesh.new()
	rivet.radius = .009
	rivet.height = .014
	rivet.radial_segments = 6
	rivet.rings = 2
	for k in 12:
		var a2 := TAU * float(k) / 12.0 + .26
		_at(parts, rivet, _iron_mat, Vector3(sin(a2) * .134, -.118, cos(a2) * .134))
		_at(parts, rivet, _iron_mat, Vector3(sin(a2) * .127, .132, cos(a2) * .127))
	return _merge("helm", parts)

## The climber: a lineman's headlamp (lit), a coil of rope slung across the chest, the waist belt of his harness and
## its lanyard hanging off the back.
func _climber(z) -> void:
	z.set_meta("sv_climb", true)
	z.apply_cosmetics(LAMP, "")
	if z.clips != null and z.clips.has_animation("run"): z.clip_map = {"run_hurt": "run", "walk_hurt": "run"}
	var head := _on_bone(z, "head", "Lamp")
	if head != null:
		var lens := SphereMesh.new()
		lens.radius = .027
		lens.height = .032
		lens.radial_segments = 8
		lens.rings = 3
		_part(z, head, lens, _lens_mat, Vector3(0, .158, .118), Basis.IDENTITY, false)
	var chest := _on_bone(z, "chest", "Rope")
	if chest != null: _part(z, chest, _rope_mesh(), null, Vector3.ZERO, Basis.IDENTITY, false)
	var hips := _on_bone(z, "hips", "Harness")
	if hips != null: _part(z, hips, _harness_mesh(), null, Vector3.ZERO, Basis.IDENTITY, false)

## (Over one shoulder and under the other arm: a ring round the chest, stretched along it and tipped; two turns.)
func _rope_mesh() -> ArrayMesh:
	if _merged.has("rope"): return _merged.rope
	var coil := TorusMesh.new()
	coil.inner_radius = .2
	coil.outer_radius = .235
	coil.rings = 22
	coil.ring_segments = 6
	return _merge("rope", [[coil, _rope_mat, Transform3D(Basis(Vector3.BACK, .85) * Basis.IDENTITY.scaled(Vector3(1.4, 1.0, .8)), Vector3(0, .05, 0))],
		[coil, _rope_mat, Transform3D(Basis(Vector3.BACK, .8) * Basis.IDENTITY.scaled(Vector3(1.36, 1.0, .84)), Vector3(0, .08, 0))]])

## The harness's waist belt, its lanyard down the back and the hook on its end.
func _harness_mesh() -> ArrayMesh:
	if _merged.has("harness"): return _merged.harness
	var belt := TorusMesh.new()
	belt.inner_radius = .182
	belt.outer_radius = .2
	belt.rings = 20
	belt.ring_segments = 4
	var hook := TorusMesh.new()
	hook.inner_radius = .018
	hook.outer_radius = .028
	hook.rings = 10
	hook.ring_segments = 4
	return _merge("harness", [[belt, _webbing_mat, Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 1.6, .78)), Vector3(0, .07, 0))],
		[_cyl(.009, .009, .46, 5), _webbing_mat, Transform3D(Basis(Vector3.RIGHT, .12), Vector3(.05, -.15, -.14))],
		[hook, _steel_mat, Transform3D(Basis(Vector3.BACK, PI * .5), Vector3(.05, -.39, -.17))]])

## The charger: scrap plate on the shoulders, a size bigger, a deeper voice.
const CHARGER_SCALE := 1.12
func _charger(z) -> void:
	z.set_meta("sv_charge", true)
	z.apply_gear(GEAR[CHARGER], false)
	var model := _model_of(z)
	if model != null: model.scale = Vector3.ONE * CHARGER_SCALE
	z.set_meta("h_scale", CHARGER_SCALE)
	for c in z.get_children():
		if c is CollisionShape3D:
			var capsule := CapsuleShape3D.new()
			capsule.radius = .29
			capsule.height = 1.52 * CHARGER_SCALE
			(c as CollisionShape3D).shape = capsule
			(c as CollisionShape3D).position.y = .76 * CHARGER_SCALE
			break
	for body in (z.bodies as Dictionary).values():
		(body as PhysicalBone3D).mass *= 1.5
		for c in (body as Node).get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
				var cap := ((c as CollisionShape3D).shape as CapsuleShape3D).duplicate() as CapsuleShape3D
				cap.radius *= CHARGER_SCALE
				cap.height *= CHARGER_SCALE
				(c as CollisionShape3D).shape = cap
	z.voice.pitch_scale = .78

## The burrower: the ground's mud over all of him.
func _burrower(z) -> void:
	z.set_meta("sv_dig", true)
	# (Phones: a mud-brown copy of his own materials, shared by every burrower, rather than a second see-through
	# pass over each body.)
	var phone: bool = session.main.mobile
	for m in z._meshes:
		var mi := m as MeshInstance3D
		if mi == null or mi.skin == null: continue
		if not phone:
			mi.material_overlay = _mud_mat
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as BaseMaterial3D
			if src == null: continue
			var key := src.get_instance_id()
			if not _mud_tint.has(key):
				var copy := src.duplicate() as BaseMaterial3D
				copy.albedo_color = Color(src.albedo_color.r * MUD_TINT.r, src.albedo_color.g * MUD_TINT.g, src.albedo_color.b * MUD_TINT.b, src.albedo_color.a)
				copy.roughness = maxf(copy.roughness, .9)
				_mud_tint[key] = copy
			mi.set_surface_override_material(s, _mud_tint[key])

## The breaker: a hard hat and a length of pipe with its elbow still on, in his right hand.
func _breaker(z) -> void:
	z.set_meta("sv_break", true)
	z.apply_gear(GEAR[BREAKER], false)
	var hold := _on_bone(z, "hand.R", "Pipe")
	if hold == null: return
	_part(z, hold, _pipe_mesh(), null, Vector3.ZERO)

## (Held as the Titan's club is: across the fist, the far end out past the knuckles; the elbow at its end.)
func _pipe_mesh() -> ArrayMesh:
	if _merged.has("pipe"): return _merged.pipe
	var grip := Transform3D(Basis(Vector3.BACK, -PI * .5), Vector3(-.02, .075, 0))
	return _merge("pipe", [[_cyl(.021, .021, .78, 8), _steel_mat, grip * Transform3D(Basis.IDENTITY, Vector3(0, .25, 0))],
		[_cyl(.03, .03, .09, 8), _steel_mat, grip * Transform3D(Basis.IDENTITY, Vector3(0, .66, 0))],
		[_cyl(.021, .021, .12, 8), _steel_mat, grip * Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(0, .69, .055))]])

func _model_of(z) -> Node3D:
	if z.has_meta("h_model"): return z.get_meta("h_model")
	for c in z.get_children():
		if c is Node3D and not c is CollisionShape3D and c.find_child("Skeleton3D", true, false) != null:
			z.set_meta("h_model", c)
			return c
	return null

## (every peer, each frame) The climber turned flat to the wall while it climbs; the charger's stride at its pace; the
## burrower gone from sight under the ground and the dust over it.
func frame(delta: float) -> void:
	_dust_t -= delta
	_scrape_t -= delta
	var puff := _dust_t <= 0.0
	if puff: _dust_t = .1
	var scrape := _scrape_t <= 0.0
	if scrape: _scrape_t = .7
	for n in range(_figs.size() - 1, -1, -1):
		var z = _figs[n]
		if z == null or not is_instance_valid(z) or not z.is_inside_tree():
			_figs.remove_at(n)
			continue
		match int(z.get_meta("sv_hunt", 0)):
			CLIMBER: _climb_look(z, delta)
			CHARGER:
				if z.clips != null:
					var rate := 1.4 if z.anim_name == "hero_run" and not z.dead else 1.0
					if z.clips.speed_scale != rate: z.clips.speed_scale = rate
			BURROWER: _dig_look(z, puff, scrape)

func _climb_look(z, delta: float) -> void:
	var want := 1.0 if not z.dead and z.anim_name == "crawl" else 0.0
	var k := float(z.get_meta("h_tilt", 0.0))
	if k == want and k == 0.0: return
	k = move_toward(k, want, delta * 7.0) if not z.dead else 0.0
	z.set_meta("h_tilt", k)
	var model := _model_of(z)
	if model == null: return
	var e := smoothstep(0.0, 1.0, k)
	model.transform = Transform3D(Basis(Vector3.RIGHT, TILT * e) * Basis(Vector3.UP, PI), Vector3(0, TILT_UP * e, -TILT_IN * e))

func _dig_look(z, puff: bool, scrape: bool) -> void:
	var gy: float = sv.forest.height_at(z.position) if sv.forest != null else z.position.y
	var depth: float = gy - z.position.y
	var hide: bool = depth > 1.0 and not z.dead
	if z.visible == hide: z.visible = not hide
	if z.dead or depth < .35: return
	var fx := InteriorGunFx.of(session.main)
	if fx == null: return
	var at := Vector3(z.position.x, gy + .04, z.position.z)
	if puff:
		fx.puff(true, at + Vector3(randf_range(-.3, .3), 0, randf_range(-.3, .3)), Vector3(randf_range(-.25, .25), randf_range(.5, 1.2), randf_range(-.25, .25)), -.1, 2.4, .18, randf_range(.7, 1.2), randf_range(.9, 1.6), Color(.36, .3, .23), .5, 3.0, 1.0, 0.0, randf_range(-1, 1))
		fx.puff(true, at, InteriorGunFx._cone(Vector3.UP, .8) * randf_range(1.0, 2.6), 9.8, .4, randf_range(.015, .035), .01, randf_range(.4, .8), Color(.24, .19, .14), 1.0, 4.0, 1.0, 0.0, randf_range(-14, 14))
	if scrape: fx.sound("res://assets/audio/siege/scrape.ogg", at, -10.0, 4.0, 40.0, randf_range(.55, .7))

# ---------------------------------------------------------------- what they do (host)

## (host, survive.gd `_infected`) True when this one is moved here this tick.
func tick(z, target: Vector3, d: float, id: int, delta: float, can_search: bool) -> bool:
	if z.has_meta("climb"): return _climb_tick(z, delta)
	if z.has_meta("dig"): return _dig_tick(z, target, delta)
	if z.has_meta("charge"): return _charge_tick(z, delta)
	if not z.has_meta("sv_hunt"): return false
	match int(z.get_meta("sv_hunt")):
		CLIMBER:
			_quick_vault(z)
			return _climb_up_to(z, target)
		CHARGER: return _charge_ready(z, target, d, id)
		BREAKER: return _break_tick(z, d, delta, can_search)
	return false

## (host, survive.gd `_at_wall`) At a wall in the way: the climber goes up it, the burrower under it. True while it
## does.
func at_wall(z, wall: int, delta: float) -> bool:
	if not z.has_meta("sv_hunt") or not sv.structures.pieces.has(wall): return false
	var v := int(z.get_meta("sv_hunt"))
	if v != CLIMBER and v != BURROWER: return false
	var spot: Vector3 = sv.structures.strike_spot(wall, z.position)
	if Vector2(z.position.x - spot.x, z.position.z - spot.z).length() > 1.6: return false
	if z.stun > 0.0 or z.vault_time >= 0:
		# (Knocked back from it: the stagger runs its course where it stands.)
		z.chase(delta, z.position, sv.nav, false, sv.underfoot, false)
		return true
	if v == CLIMBER: return _climb_start(z, wall)
	if _dig_start(z): return true
	# (Waiting to go under again: it claws at the wall's foot, never at the wall; given up, it goes at it like the rest.)
	if int(z.get_meta("dig_fail", 0)) >= DIG_TRIES or sv.phase == "dawn": return false
	z.velocity = Vector3.ZERO
	z.rotation.y = atan2(-(spot.x - z.position.x), -(spot.z - z.position.z))
	z.pose("devour")
	return true

## (host) Dawn: any of them under the ground comes up where it is (they fall with the rest).
func surface_all() -> void:
	for z in sv.enemies.values():
		if z.dead or not z.has_meta("dig"): continue
		var gy: float = sv.forest.height_at(z.position)
		z.position.y = gy + .03
		z.remove_meta("dig")
		z.remove_meta("sv_under")

## The night's mix (survive.gd `_batch_one`): what one picked as `kind` becomes. From the second night the helmets and
## the climbers, from the third the rest, a little more of each every night.
## (tests: tests/survive_perf.gd `--no-hunters`, the same siege without them.)
var mix_off := false
func variant_for(kind: int) -> int:
	var n: int = sv.night
	if mix_off or n < 2 or kind == sv.BERSERKER or kind >= Specials.VARIANT: return kind
	var r := randf()
	var acc := minf(.04 + .005 * n, .09)
	if r < acc: return Specials.encode(kind, IRON)
	acc += minf(.03 + .004 * n, .07)
	if r < acc: return Specials.encode(kind, CLIMBER)
	if n < 3: return kind
	acc += minf(.015 + .002 * n, .04)
	if r < acc: return Specials.encode(_heavy(kind), CHARGER)
	acc += minf(.02 + .002 * n, .045)
	if r < acc: return Specials.encode(kind, BURROWER)
	acc += minf(.02 + .002 * n, .045)
	if r < acc and _any_machine(): return Specials.encode(kind, BREAKER)
	return kind

## A charger is one of the maintenance men when the night has one read in (survive.gd `_kinds`), else `kind`.
func _heavy(kind: int) -> int:
	for kd: Array in sv._kinds:
		var k := int(kd[0])
		if k >= sv.JANITOR_FIRST and k < sv.LAB_FIRST: return k
	return kind

func _any_machine() -> bool:
	for p: Dictionary in sv.structures.pieces.values():
		if str(p.t) in MACHINES: return true
	return false

# ---------------------------------------------------------------- the climber

## A low thing (a barricade, sandbags, a table) vaulted in half the usual time, and no fall at the end of it.
func _quick_vault(z) -> void:
	if z.vault_time >= 0.0:
		if not z.has_meta("h_vq"):
			z.set_meta("h_vq", true)
			z.vault_dur *= .5
	elif z.has_meta("h_vq"):
		z.remove_meta("h_vq")
		if z.stun > .3:
			z.stun = .3
			z.stun_clip = "stagger_small"

func _climb_start(z, wall: int) -> bool:
	var st = sv.structures
	var p: Dictionary = st.pieces[wall]
	var xf: Transform3D = st.transform_of(p)
	var face: Vector3 = xf.basis.z
	var along: Vector3 = xf.basis.x
	var mid: Vector3 = xf.origin
	var side := 1.0 if (z.position - mid).dot(face) >= 0.0 else -1.0
	# The top of the stack it stands in (a wall on a wall on a wall...).
	var axis := int(p.r) % 2
	var lv := int(p.l)
	while lv < BuildScript.MAX_LEVEL + 1 and st.tall_on_edge(axis, int(p.i), int(p.j), lv + 1): lv += 1
	var top: float = mid.y + float(lv - int(p.l) + 1) * BuildScript.H
	var half := float(BuildScript.PIECES[str(p.t)].get("thick", BuildScript.THICK)) * .5
	var w := BuildScript.W * (.5 if str(p.t) in ["half", "gate_l", "gate_r"] else 1.0)
	# (Where it is along the wall, spread a little by who it is: three at one spot go up side by side.)
	var s := clampf((z.position - mid).dot(along) + (float(int(z.key) % 5) - 2.0) * .32, -w * .5 + .3, w * .5 - .3)
	var foot: Vector3 = mid + along * s + face * side * (half + .34)
	foot.y = z.position.y
	var over: Vector3 = mid + along * s - face * side * (half + .42)
	# Where it comes down on the far side: the ground, or a floor built there.
	var hit: Dictionary = sv.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(over.x, top + .5, over.z), Vector3(over.x, top - 60.0, over.z), 2))
	if hit.is_empty(): return false
	var land: Vector3 = hit.position + Vector3.UP * .03
	var into := -face * side
	_begin_climb(z, foot, top, over, land, into)
	return true

func _begin_climb(z, foot: Vector3, top: float, over: Vector3, land: Vector3, into: Vector3) -> void:
	z.rotation.y = atan2(-into.x, -into.z)
	z.velocity = Vector3.ZERO
	z.path.clear()
	z.remove_meta("stuck_on")
	# [phase 0 up / 1 over / 2 down, time in it, where it climbs, the top, the far side, where it lands, falling speed]
	z.set_meta("climb", [0, 0.0, foot, top, over, land, 0.0])
	sv.siege.climbs += 1
	sv.threat = 3.0

## Up to a survivor on a platform within a couple of metres of it: up the side, and on beside them.
func _climb_up_to(z, target: Vector3) -> bool:
	if target.y < z.position.y + 1.8 or z.stun > 0.0 or z.vault_time >= 0 or z.swing != "": return false
	var flat := Vector2(target.x - z.position.x, target.z - z.position.z)
	if flat.length() > 3.2 or flat.length() < .5: return false
	if Engine.get_physics_frames() % 6 != int(z.key) % 6: return false
	var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
	# (Nothing over it: under the platform it cannot go up through the floor.)
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(z.position + Vector3.UP * .4, Vector3(z.position.x, target.y + 1.0, z.position.z), 2)).is_empty(): return false
	var into := Vector3(flat.x, 0, flat.y).normalized()
	var land := target - into * .9
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(z.position.x, target.y + .9, z.position.z), land + Vector3.UP * .9, 2)).is_empty(): return false
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(land + Vector3.UP * .6, land + Vector3.DOWN * 1.2, 2))
	if down.is_empty(): return false
	land = down.position + Vector3.UP * .03
	# Against the side of what it stands on (its edge, or what holds it up), else where it is.
	var foot: Vector3 = z.position
	for h in [.12, .5, 1.2]:
		var side := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(z.position.x, land.y - h, z.position.z), Vector3(land.x, land.y - h, land.z), 2))
		if not side.is_empty():
			var at: Vector3 = side.position - into * .34
			foot = Vector3(at.x, z.position.y, at.z)
			break
	_begin_climb(z, foot, land.y + .35, land, land, into)
	return true

func _climb_tick(z, delta: float) -> bool:
	var c: Array = z.get_meta("climb")
	if z.dead:
		z.remove_meta("climb")
		return false
	if z.stun >= 1.0:
		# Knocked off it (a blast, buckshot up close): it falls where it is.
		z.remove_meta("climb")
		z.velocity = Vector3.ZERO
		return false
	z.stun = 0.0
	z.shove = Vector3.ZERO
	c[1] = float(c[1]) + delta
	var foot: Vector3 = c[2]
	var top: float = c[3]
	match int(c[0]):
		0:
			var y: float = minf(z.position.y + CLIMB_V * delta, top - CLIMB_TOP)
			var flat := Vector2(z.position.x, z.position.z).lerp(Vector2(foot.x, foot.z), 1.0 - exp(-12.0 * delta))
			z.position = Vector3(flat.x, y, flat.y)
			z.pose("crawl")
			if y >= top - CLIMB_TOP - .001:
				c[0] = 1
				c[1] = 0.0
		1:
			var k := clampf(float(c[1]) / CLIMB_OVER, 0.0, 1.0)
			var a := Vector3(foot.x, top - CLIMB_TOP, foot.z)
			var over: Vector3 = c[4]
			var b := Vector3(over.x, top - .35, over.z)
			z.position = a.lerp(b, smoothstep(0.0, 1.0, k)) + Vector3.UP * sin(k * PI) * (CLIMB_TOP - .35)
			z.pose("launch")
			if k >= 1.0:
				c[0] = 2
				c[6] = 0.0
		2:
			var land: Vector3 = c[5]
			c[6] = float(c[6]) - 16.0 * delta
			var y2: float = z.position.y + float(c[6]) * delta
			z.pose("launch")
			if y2 <= land.y:
				z.position = land
				z.remove_meta("climb")
				z.velocity = Vector3.ZERO
				z.stalled = 0.0
				z.stun = .9 if top - land.y > 5.0 else .3
				z.stun_clip = "stagger_small"
				return true
			z.position = Vector3(land.x, y2, land.z)
	z.velocity = Vector3.ZERO
	return true

# ---------------------------------------------------------------- the charger

func _charge_ready(z, target: Vector3, d: float, id: int) -> bool:
	var t := now()
	if t < float(z.get_meta("ch_next", 0.0)) or z.stun > 0.0 or z.vault_time >= 0 or z.swing != "": return false
	if d < CHARGE_NEAR or d > CHARGE_FAR or absf(target.y - z.position.y) > 1.6: return false
	if Engine.get_physics_frames() % 8 != int(z.key) % 8: return false
	# (A clear run at them, or one through what they have built: never into a tree.)
	var hit: Dictionary = sv.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(z.position + Vector3.UP * 1.0, target + Vector3.UP * 1.0, 2))
	if not hit.is_empty() and not (hit.collider as Node).has_meta("piece"):
		z.set_meta("ch_next", t + .8)
		return false
	var flat := Vector3(target.x - z.position.x, 0, target.z - z.position.z).normalized()
	# [phase 0 the roar / 1 the run, time in it, its way, whose, where it set off, who it has hit]
	z.set_meta("charge", [0, 0.0, flat, id, z.position, []])
	z.rotation.y = atan2(-flat.x, -flat.z)
	z.velocity = Vector3.ZERO
	z.path.clear()
	hx.rpc("roar", z.position + Vector3.UP * 1.7, flat, int(z.key), 0)
	sv.threat = 3.0
	return true

func _charge_tick(z, delta: float) -> bool:
	var c: Array = z.get_meta("charge")
	if z.dead:
		z.remove_meta("charge")
		return false
	if z.stun >= 1.0:
		_end_charge(z, z.stun, z.stun_clip)
		return false
	z.stun = 0.0
	c[1] = float(c[1]) + delta
	var dir: Vector3 = c[2]
	var who: Dictionary = session.team.get(int(c[3]), {})
	var alive: bool = not who.is_empty() and int(who.hp) > 0
	var to := Vector3.ZERO
	if alive:
		to = Vector3((who.pos as Vector3).x - z.position.x, 0, (who.pos as Vector3).z - z.position.z)
	if int(c[0]) == 0:
		# The roar: it turns with them while it lets it out.
		z.velocity = Vector3.ZERO
		z.pose("war_cry")
		if to.length() > .5:
			dir = to.normalized()
			c[2] = dir
		z.rotation.y = lerp_angle(z.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-10.0 * delta))
		if float(c[1]) >= CHARGE_ROAR:
			c[0] = 1
			c[1] = 0.0
			c[4] = z.position
		return true
	# The run: straight, bending a little after them.
	if to.length() > .5:
		var ang := dir.signed_angle_to(to.normalized(), Vector3.UP)
		dir = dir.rotated(Vector3.UP, clampf(ang, -CHARGE_TURN * delta, CHARGE_TURN * delta)).normalized()
		c[2] = dir
	z.rotation.y = atan2(-dir.x, -dir.z)
	z.velocity = Vector3(dir.x * CHARGE_V, minf(z.velocity.y, 0.0) - 16.0 * delta, dir.z * CHARGE_V)
	z.move_and_slide()
	z.pose("hero_run")
	z.stalled = 0.0
	sv.threat = 3.0
	for m: int in session.team:
		var q: Dictionary = session.team[m]
		if int(q.hp) <= 0 or m in (c[5] as Array): continue
		var off: Vector3 = (q.pos as Vector3) - z.position
		if Vector2(off.x, off.z).length() < 1.35 and absf(off.y) < 1.7:
			(c[5] as Array).append(m)
			sv._hurt(m, CHARGE_HIT, z.position)
			if not session.is_bot(m) and not sv.harmless and not session.harmless: session.knocked.rpc(m, dir * 9.0 + Vector3.UP * 4.0)
			sv._sound_all("titan_smash", q.pos)
			_end_charge(z, .7, "stagger_small")
			return true
	for i in z.get_slide_collision_count():
		var col: KinematicCollision3D = z.get_slide_collision(i)
		if -col.get_normal().dot(dir) < .55: continue
		var other := col.get_collider() as Node
		if other != null and other.has_meta("piece"):
			# Into what they built: the wall takes it, and it is down a moment.
			sv.damage_piece(int(other.get_meta("piece")), CHARGE_WALL, z.position, true)
			sv.siege.wall_hits += 1
			sv._sound_all("titan_smash", col.get_position())
			hx.rpc("slam", col.get_position(), col.get_normal(), int(z.key), 0)
			_end_charge(z, 2.2, "knockdown")
			return true
		if col.get_normal().y < .5:
			# A trunk, a rock.
			hx.rpc("slam", col.get_position(), col.get_normal(), int(z.key), 1)
			_end_charge(z, 1.4, "stagger_heavy")
			return true
	# The rest of them in its way: thrown aside.
	for o in sv.enemies.values():
		if o == z or o.dead or o.hp <= 0 or o.has_meta("sv_boss"): continue
		var off2: Vector3 = o.position - z.position
		if off2.length() > 1.3 or off2.dot(dir) < 0.0: continue
		var aside := off2 - dir * off2.dot(dir)
		aside = aside.normalized() if aside.length() > .05 else dir.cross(Vector3.UP)
		o.knock_back(aside + dir * .6, 300.0)
	if float(c[1]) > CHARGE_TIME or z.position.distance_to(c[4]) > CHARGE_REACH: _end_charge(z, .5, "stagger_small")
	return true

func _end_charge(z, stun: float, clip: String) -> void:
	z.remove_meta("charge")
	z.set_meta("ch_next", now() + randf_range(5.0, 8.0))
	z.velocity = Vector3.ZERO
	z.stun = stun
	z.stun_clip = clip
	z.path.clear()

# ---------------------------------------------------------------- the burrower

func _dig_start(z) -> bool:
	if sv.phase == "dawn" or now() < float(z.get_meta("dig_next", 0.0)): return false
	var gy: float = sv.forest.height_at(z.position)
	# [phase 0 down / 1 under / 2 up, time in it, the ground's height where it went in (and comes up), where it is
	# going, time to look again]
	z.set_meta("dig", [0, 0.0, gy, Vector3.INF, 0.0])
	z.velocity = Vector3.ZERO
	z.path.clear()
	z.remove_meta("stuck_on")
	hx.rpc("dig", Vector3(z.position.x, gy, z.position.z), Vector3.UP, int(z.key), 0)
	sv.threat = 3.0
	return true

func _dig_tick(z, target: Vector3, delta: float) -> bool:
	var c: Array = z.get_meta("dig")
	if z.dead:
		z.remove_meta("dig")
		z.remove_meta("sv_under")
		return false
	z.stun = 0.0
	z.shove = Vector3.ZERO
	z.velocity = Vector3.ZERO
	c[1] = float(c[1]) + delta
	match int(c[0]):
		0:
			var k := clampf(float(c[1]) / DIG_DOWN, 0.0, 1.0)
			z.position.y = float(c[2]) - DIG_DEPTH * k * k
			z.pose("devour")
			if k > .45: z.set_meta("sv_under", true)
			if k >= 1.0:
				c[0] = 1
				c[1] = 0.0
				c[4] = 0.0
		1:
			c[4] = float(c[4]) - delta
			if float(c[4]) <= 0.0:
				c[4] = .5
				c[3] = _emerge_spot(z, target)
			var to: Vector3 = c[3]
			var out: bool = sv.phase == "dawn" or float(c[1]) > DIG_MAX or (not to.is_finite() and float(c[1]) > 2.0)
			var flat := Vector2(to.x - z.position.x, to.z - z.position.z) if to.is_finite() else Vector2.ZERO
			if not out and to.is_finite() and flat.length() > .35:
				var step := flat.normalized() * minf(DIG_V * delta, flat.length())
				z.position.x += step.x
				z.position.z += step.y
				z.rotation.y = atan2(-flat.x, -flat.y)
			elif out or to.is_finite():
				c[0] = 2
				c[1] = 0.0
				z.set_meta("dig_ok", not out)
				c[2] = sv.forest.height_at(z.position)
				hx.rpc("emerge", Vector3(z.position.x, float(c[2]), z.position.z), Vector3.UP, int(z.key), 0)
			z.position.y = sv.forest.height_at(z.position) - DIG_DEPTH
			z.pose("devour")
		2:
			var k2 := clampf(float(c[1]) / DIG_UP, 0.0, 1.0)
			z.position.y = float(c[2]) + .03 - DIG_DEPTH * (1.0 - k2) * (1.0 - k2)
			z.pose("getup")
			if k2 > .75: z.remove_meta("sv_under")
			if k2 >= 1.0:
				z.remove_meta("dig")
				z.remove_meta("sv_under")
				var tries := 0 if z.get_meta("dig_ok", false) else int(z.get_meta("dig_fail", 0)) + 1
				z.set_meta("dig_fail", tries)
				z.set_meta("dig_next", now() + (DIG_AGAIN if tries > 0 and tries < DIG_TRIES else DIG_WAIT))
				z.stalled = 0.0
				z.path.clear()
	return true

## Where a burrower comes up: the middle of a cell (never in a wall: the cells are 3 m across) near its survivor,
## open to the survivor's own (no wall between them on the way), with nothing built on its ground and nothing over it
## (the cabin's floor, a platform's): the one nearest 2 m from them. INF: nowhere.
func _emerge_spot(z, target: Vector3) -> Vector3:
	var st = sv.structures
	var tc: Vector2i = st.cell_of(target)
	if not st.in_grid(tc):
		var away := Vector3(z.position.x - target.x, 0, z.position.z - target.z)
		away = away.normalized() if away.length() > .1 else Vector3.FORWARD
		var g := Vector3(target.x, 0, target.z) + away * 2.2
		g.y = sv.forest.height_at(g)
		return g if _open_at(g) and not _kept_out(g) else Vector3.INF
	var best := Vector3.INF
	var best_v := INF
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var n := tc + Vector2i(dx, dy)
			if not st.in_grid(n): continue
			if st.occ.has("f%d,%d,0" % [n.x, n.y]) or st.occ.has("v%d,%d,0" % [n.x, n.y]): continue
			if not _open_between(tc, n): continue
			var c: Vector3 = st.cell_centre(n.x, n.y, 0)
			var v := absf(Vector2(target.x - c.x, target.z - c.z).length() - 2.0)
			if v >= best_v: continue
			c.y = sv.forest.height_at(c)
			if _kept_out(c) or not _open_at(c): continue
			best_v = v
			best = c
	return best

## No wall on the way from cell `a` to cell `b` (along x, then along z).
func _open_between(a: Vector2i, b: Vector2i) -> bool:
	var st = sv.structures
	var c := a
	while c.x != b.x:
		var nx := c + Vector2i(signi(b.x - c.x), 0)
		if st.blocker(c, nx) >= 0: return false
		c = nx
	while c.y != b.y:
		var ny := c + Vector2i(0, signi(b.y - c.y))
		if st.blocker(c, ny) >= 0: return false
		c = ny
	return true

## In the cabin's (or a station's) ground: never up through its floor.
func _kept_out(at: Vector3) -> bool:
	var me := AABB(at - Vector3(.4, 0, .4), Vector3(.8, 1.7, .8))
	for b: AABB in sv.structures.keepout:
		if b.intersects(me): return true
	return false

## Room to stand up at `at` (on the ground): nothing solid where its body would be.
var _stand_q: PhysicsShapeQueryParameters3D
func _open_at(at: Vector3) -> bool:
	if _stand_q == null:
		_stand_q = PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = .32
		cap.height = 1.7
		_stand_q.shape = cap
		_stand_q.collision_mask = 2 | 4
	_stand_q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.0)
	return sv.get_world_3d().direct_space_state.intersect_shape(_stand_q, 1).is_empty()

func _dig_burst(at: Vector3, big: bool) -> void:
	var fx := InteriorGunFx.of(session.main)
	if fx == null: return
	fx.impact(at + Vector3.UP * .05, Vector3.UP, "dirt", 1.8 if big else 1.2, false)
	for n in (14 if big else 8):
		fx.puff(true, at + Vector3(randf_range(-.5, .5), .05, randf_range(-.5, .5)), Vector3(randf_range(-.6, .6), randf_range(.6, 1.8), randf_range(-.6, .6)), -.1, 2.2, .25, randf_range(.9, 1.6), randf_range(1.0, 2.0), Color(.36, .3, .23), .55, 3.0, 1.0, 0.0, randf_range(-1, 1))
	for n in (16 if big else 6):
		fx.puff(true, at, InteriorGunFx._cone(Vector3.UP, .9) * randf_range(1.5, 4.5), 9.8, .3, randf_range(.02, .05), .015, randf_range(.5, 1.0), Color(.24, .19, .14), 1.0, 4.0, 1.0, 0.0, randf_range(-14, 14))
	fx.sound("hit_dirt_%d" % (1 + randi() % 4), at, 2.0 if big else -2.0, 6.0, 60.0, randf_range(.6, .75))
	fx.sound("res://assets/audio/siege/scrape.ogg", at, -4.0, 5.0, 50.0, randf_range(.5, .6))

# ---------------------------------------------------------------- the breaker

func _break_tick(z, d: float, delta: float, can_search: bool) -> bool:
	if d < 7.0: return false
	var st = sv.structures
	var t := now()
	var pid := int(z.get_meta("brk", -1))
	if pid < 0 or not st.pieces.has(pid) or t > float(z.get_meta("brk_t", 0.0)):
		pid = _machine_near(z.position)
		z.set_meta("brk", pid)
		z.set_meta("brk_t", t + 1.5 + randf() * .5)
	if pid < 0: return false
	var spot: Vector3 = st.strike_spot(pid, z.position)
	if Vector2(spot.x - z.position.x, spot.z - z.position.z).length() < 1.2:
		if sv._at_piece(z, pid, delta): return true
	var c: Vector2i = st.cell_of(z.position)
	var lc: Vector2i = st.cell_of(st.transform_of(st.pieces[pid]).origin)
	var aim := spot
	if st.in_grid(c) and c != lc:
		# Through what is between it and the machine, a cell at a time (as a floodlight's moths go: survive.gd).
		var step := Vector2i(signi(lc.x - c.x), 0) if absi(lc.x - c.x) >= absi(lc.y - c.y) else Vector2i(0, signi(lc.y - c.y))
		var wall: int = st.blocker(c, c + step)
		if wall >= 0 and st.edge_cost_cached(c, c + step) >= 4.0:
			if sv._at_wall(z, wall, delta): return true
			aim = st.strike_spot(wall, z.position)
		elif Vector2(aim.x - z.position.x, aim.z - z.position.z).length() > 4.0:
			aim = st.cell_centre(c.x + step.x, c.y + step.y, 0)
	elif not st.in_grid(c) and st.in_grid(lc):
		aim = sv._area_edge(z.position)
	if st.in_grid(c) and z.stalled > 1.2 and z.vault_time < 0:
		var sw: int = sv._stuck_piece(z, c, aim)
		if sw >= 0 and sv._at_wall(z, sw, delta): return true
	z.chase(delta, aim, sv.nav, can_search, sv.underfoot, false)
	return true

## The nearest sentry gun, floodlight or spike trap it can get at (on the ground, within BREAK_R), -1 none.
func _machine_near(at: Vector3) -> int:
	var st = sv.structures
	var best := -1
	var bd := BREAK_R
	for pid in st.pieces:
		var p: Dictionary = st.pieces[pid]
		if not str(p.t) in MACHINES: continue
		var o: Vector3 = st.transform_of(p).origin
		if absf(o.y - at.y) > 1.8: continue
		var dd := at.distance_to(o)
		if dd < bd:
			bd = dd
			best = int(pid)
	return best

## (survive.gd `_at_piece`) What one of these does to a piece a blow, times the usual.
static func blow_mul(z, t: String) -> float:
	if z.has_meta("sv_break"): return BREAK_MUL if t in MACHINES else BREAK_WALL_MUL
	if z.has_meta("sv_charge"): return 2.0
	return 1.0

# ---------------------------------------------------------------- what every game sees

## (host -> every game) "ring": a round off an iron helmet (`a` the figure, `b` who fired: they drew their own);
## "roar": a charger setting off; "slam": a charger into something; "dig" / "emerge": a burrower going in, coming up.
@rpc("authority", "call_local", "unreliable")
func hx(what: String, at: Vector3, dir: Vector3, a: int, b: int) -> void:
	if not is_inside_tree(): return
	var fx := InteriorGunFx.of(session.main)
	match what:
		"ring":
			if b == session.local_id(): return
			if fx != null: fx.impact(at, -dir, "metal", 1.3)
			var z = sv.enemies.get(a)
			if z != null and not z.dead: z.flinch(dir, 60.0, "chest")
		"roar":
			var z2 = sv.enemies.get(a)
			if z2 != null and not z2.dead:
				var s := AudioStreamPlayer3D.new()
				s.stream = InteriorZombie._stream("scream_%d" % (1 + randi() % 3))
				s.unit_size = 12.0
				s.max_distance = 120.0
				s.volume_db = 6.0
				s.pitch_scale = randf_range(.55, .62)
				add_child(s)
				s.global_position = at
				s.play()
				s.finished.connect(s.queue_free)
		"slam":
			if fx != null:
				fx.impact(at, dir, "wood" if b == 0 else "dirt", 2.0)
				fx.sound("blast_%d" % (1 + randi() % 2), at, -6.0, 8.0, 120.0, randf_range(.55, .65))
			var cam := get_viewport().get_camera_3d()
			if cam != null and cam.global_position.distance_to(at) < 14.0 and session.main.player.has_method("jolt"): session.main.player.jolt(.05)
		"dig": _dig_burst(at, false)
		"emerge": _dig_burst(at, true)

## (survive.gd `_warm_view`) Their looks drawn once behind the loading screen, at `at` under `root`.
func warm(root: Node3D, at: Vector3) -> void:
	var n := 0
	for m: Material in [_iron_mat, _slit_mat, _mud_mat, _webbing_mat, _steel_mat, _lens_mat, _rope_mat]:
		var mi := MeshInstance3D.new()
		mi.mesh = _box(Vector3(.2, .2, .2))
		mi.material_override = m
		root.add_child(mi)
		mi.global_position = at + Vector3(n * .3, 0, 0)
		n += 1
	for id: String in [GEAR[CHARGER][0], GEAR[BREAKER][0], LAMP]:
		var packed: PackedScene = InteriorGearDress.scene(id)
		if packed == null: continue
		var g := packed.instantiate() as Node3D
		if g == null: continue
		root.add_child(g)
		g.global_position = at + Vector3(n * .3, 0, .4)
		n += 1
