extends Node3D
## Survive the Night (0.95): three more of the night's own, mixed in among the rest from the second night (specials.gd
## gives each its kind: a town model + VARIANT * 12..14). Every peer dresses them from the kind alone (`dress`); what
## they do is the host's (`tick`, `dealt`); how it looks and sounds is every peer's (`frame`: a Flyer's lean into its
## dive and its wingbeats, the Shade's smoke and the lights dying round it, a body held over a Hurler's head).
##
## - Flyer (12): nothing below the waist; a pair of grey leather wings out of its back (the CC0 vampire bat by
##   rubberduck, assets/characters/flyer). It circles a survivor high up, then drops on them from an angle like a
##   hawk, rakes as it passes and climbs away, banks round and comes again from another side. Behind a wall, under a
##   roof, it rakes what hides them instead. It screeches as it drops and talks to itself as it circles, every sound
##   from its own body (louder the nearer). 100 health; a small wound a pass.
## - Shade (13): black as wet tar, smoke coming off it. It cannot bear light: caught in a flashlight's beam or a
##   floodlight's, it shrieks and runs into the dark, then comes round from another side; in the dark it is quick.
##   Lights near it die (a floodlight within DOUSE_R sputters out until it has gone; a flashlight held near it
##   stutters). Lit, rounds do half as much again.
## - Hurler (14): one of the big men, a sack of stones on his back. He keeps his distance and throws: the bodies of
##   the dead (he picks one up and lobs it over the walls at whoever hides behind them) or, with none near, a stone.
##
## 0.96:
## - Flyers come in swarms (`swarm`): never one alone; when the night's mix calls for one, a swarm of them (4 + a half
##   for each night, 9 at most) comes out of the same dark together, and their first drops come one after another. A
##   pass that lands throws the survivor back along its flight.
## - The Boss Flyer (15): every fifth night from the fifth (survive.gd `_plan_night`). A Flyer twice the size, quicker
##   and sharper in the air; it sees a gun's line on it (an aim held on it, a round past it) and throws itself aside
##   (`_dodge`). 250 health. Every so often it hangs high, beats hard and screeches (the warning: the wind of its wings
##   whips the leaves and dust up off the ground along the line it is about to take, and its mark says so), then
##   drops and skims that line at a man's chest: 70 to everyone in it, thrown along it (`_ss_*`). Shot down it drops
##   out of the sky by its own fall (`_boss_fall`), not as a ragdoll.

const Specials := preload("res://scripts/coop/survive/specials.gd")
const BuildScript := preload("res://scripts/coop/survive/build.gd")

const FLYER := 12
const SHADE := 13
const HURLER := 14
const BOSS := 15
const NAMES := {FLYER: "Flyer", SHADE: "Shade", HURLER: "Hurler", BOSS: "Boss Flyer"}
## The debug words (survive.gd `survive_debug`).
const WORDS := {"flyer": FLYER, "shade": SHADE, "hurler": HURLER, "bossflyer": BOSS}
const WINGS := "res://assets/characters/flyer/flyer_wings.glb"
const STONE := "res://assets/models/fields/boulder.glb"
const SND := "res://assets/audio/stalkers/"

# ---- the Flyer
const F_HP := 100.0
const F_HIT := 6
const F_WALL := 45.0
const F_CRUISE := 8.5
const F_DIVE := 18.0
const F_DIVE_ACC := 15.0
const F_CLIMB := 6.5
const F_TURN := 2.3
const F_DIVE_TURN := 1.7
const F_PULL_TURN := 2.8
## Where its weight hangs (the middle of what is left of it), over the figure's origin; all its flight is worked out there.
const F_PIVOT := 1.25
## Over the clearing, and over the trees out in the forest.
const F_LOW := Vector2(8.0, 12.5)
const F_HIGH := 24.0
const F_ORBIT := Vector2(11.0, 17.0)
const F_REACH := 1.75
## Wings on the chest bone: at the shoulder blades, the bat's forward (its -Z) up the spine.
const WING_AT := Vector3(0, .17, -.15)
const WING_BASIS := Basis(Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0))
## 0.96: a pass that lands throws them (m/s along its flight, and up).
const F_PUSH := Vector2(6.5, 2.4)
## 0.96: the swarms. Size 4 + night / 2 (9 at most); Flyers up at once 6 + the night (14 at most, 9 on phones); the
## least time between two swarms 45 s less 2 a night (22 at the least), and none while two or more of the last are up.
const SWARM := Vector2i(4, 9)
const SWARM_GAP := Vector2(22.0, 45.0)
const F_CAP := 14
const F_CAP_PHONE := 9

# ---- the Boss Flyer (0.96)
const B_FROM := 5
const B_EVERY := 5
const B_SCALE := 2.0
const B_HP := 250.0
const B_HIT := 16
const B_PUSH := Vector2(9.0, 3.2)
## The Super Swoop: every 10-15 s, a 1.7 s warning, then down and along a line at 27 m/s, its middle 1.6 m over the
## ground, from 7 m short of its survivor to 12 m past them (shorter if a tree or a wall stands in it: a wall it hits
## takes 220); 70 to everyone within 2.1 m of it, thrown along it.
const B_SS_EVERY := Vector2(10.0, 15.0)
const B_SS_WARN := 1.7
const B_SS_SPEED := 27.0
const B_SS_SKIM := 1.6
const B_SS_WIDTH := 2.1
const B_SS_LEAD := 7.0
const B_SS_PAST := 12.0
const B_SS_HIT := 70
const B_SS_PUSH := Vector2(12.0, 4.5)
const B_SS_WALL := 220.0
## Its dodge: a gun's line within B_AIM_R of its middle held on it a moment, or a round past within B_NEAR_MISS: it
## throws itself aside at B_DODGE_V for B_DODGE_T, then may again after 1-1.7 s.
const B_AIM_R := 1.9
const B_NEAR_MISS := 3.2
const B_DODGE_V := 15.0
const B_DODGE_T := .38
const B_DODGE_GAP := Vector2(1.0, 1.7)
## How each flies (the Flyer's, the Boss Flyer's): speeds, turns (rad/s), its height and orbit, its reach and blow.
const F_P := {"cruise": F_CRUISE, "dive": F_DIVE, "acc": F_DIVE_ACC, "climb": F_CLIMB, "turn": F_TURN, "dturn": F_DIVE_TURN,
	"pturn": F_PULL_TURN, "low": F_LOW, "orbit": F_ORBIT, "reach": F_REACH, "hit": F_HIT, "wall": F_WALL, "push": F_PUSH, "floor": 1.0}
const B_P := {"cruise": 11.5, "dive": 23.0, "acc": 21.0, "climb": 9.0, "turn": 3.6, "dturn": 2.7,
	"pturn": 4.2, "low": Vector2(10.0, 14.0), "orbit": Vector2(14.0, 20.0), "reach": 2.7, "hit": B_HIT, "wall": 90.0, "push": B_PUSH, "floor": 1.5}

# ---- the Shade
const S_HP := 140.0
const S_RUN := 4.7
const S_SLOW := 1.4
const S_BEAM := 18.0
const S_CONE := .96            # cos of the flashlight's half angle (16 degrees)
const S_CLOSE := 5.5           # nearer than this a flashlight only stutters: it does not drive it off
const DOUSE_R := 9.0
const S_HIT := 16
const S_LIT_MUL := 1.5
const S_MAX := 4

# ---- the Hurler
const H_SCALE := 1.2
const H_HP := 260.0
const H_NEAR := 9.0
const H_FAR := 34.0
const H_PICK := 11.0
const H_BODY_HIT := 20
const H_STONE_HIT := 14
const H_BODY_WALL := 110.0
const H_STONE_WALL := 80.0
const H_MAX := 3

var sv
var session
var _figs: Array = []              # (every peer) the ones dressed here
var _wing_scene: PackedScene
var _stone_mesh: Mesh
var _stone_mat: Material
var _tar := {}                     # body material id -> its tar-black copy (shared by every Shade)
var _sack_mat: StandardMaterial3D
var _rope_mat: StandardMaterial3D
var _held := {}                    # (every peer) corpse key -> hurler key, while it is carried
var _stones: Array = []            # (every peer) [MeshInstance3D, from, v0, t, until, landed at]
var _doused := {}                  # (every peer) floodlight piece id -> true while a Shade is near it
var _torch_base := -1.0
var _smoke_t := 0.0
var _g := 9.8

func setup(owner) -> void:
	sv = owner
	session = sv.session
	name = "Stalkers"
	_g = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	_sack_mat = StandardMaterial3D.new()
	_sack_mat.albedo_color = Color(.4, .32, .21)
	_sack_mat.roughness = 1.0
	var weave := "res://assets/outdoor/textures/fabric_pattern_07/"
	if ResourceLoader.exists(weave + "normal.jpg"):
		_sack_mat.normal_enabled = true
		_sack_mat.normal_texture = load(weave + "normal.jpg")
		_sack_mat.uv1_scale = Vector3.ONE * 3.0
	_rope_mat = StandardMaterial3D.new()
	_rope_mat.albedo_color = Color(.55, .45, .26)
	_rope_mat.roughness = .95

static func now() -> float: return Time.get_ticks_msec() / 1000.0

## 0.97: one of SND's sounds as a plain sample (scripts/quick_sound.gd): a swarm's wingbeats set up an Ogg decoder
## every beat, ~0.5 ms each on the main thread, a dozen and more a second with a swarm up. The same sound.
## (1.01: kept by name, so a wingbeat neither loads nor looks anything up but the name.)
static var _snds := {}
static func _snd(file: String) -> AudioStream:
	var s: AudioStream = _snds.get(file)
	if s == null:
		s = InteriorQuickSound.of(load(SND + file))
		_snds[file] = s
	return s

## (survive.gd `_warm`, behind the loading screen) every short sound of theirs made a sample once, so the first
## swarm of the night decodes nothing.
static func warm_sounds() -> void:
	# (ResourceLoader's listing: the exported game keeps only the imported copies, which DirAccess lists by other names.)
	for file: String in ResourceLoader.list_directory(SND):
		if file.ends_with(".ogg") and ResourceLoader.exists(SND + file): _snd(file)

## (survive.gd `_plan_night` and `_warm_view`) Read before the night that needs them.
static func paths() -> Array: return [WINGS, STONE]

func _wings() -> PackedScene:
	if _wing_scene == null:
		_wing_scene = load(WINGS) as PackedScene
		var probe := _wing_scene.instantiate()
		var ap := probe.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null:
			for a in ["Bat_Flying", "Bat_Idle", "Bat_Attack"]:
				if ap.has_animation(a): ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		probe.free()
	return _wing_scene

func _stone() -> Mesh:
	if _stone_mesh == null:
		var s := (load(STONE) as PackedScene).instantiate()
		var mi := s.find_child("*", true, false) as MeshInstance3D
		for m in s.find_children("*", "MeshInstance3D", true, false):
			mi = m
			break
		if mi != null:
			_stone_mesh = mi.mesh
			_stone_mat = mi.get_active_material(0)
		s.free()
	return _stone_mesh

# ---------------------------------------------------------------- the look (every peer)

## One of them made from its kind (specials.gd `dress`).
func dress(z, variant: int) -> void:
	# (0.98: its look changes and wings or a sack hang on its bones: drawn whole.)
	z._crowd_leave("look")
	z.set_meta("sv_st", variant)
	_figs.append(z)
	match variant:
		FLYER: _flyer(z)
		SHADE: _shade(z)
		HURLER: _hurler(z)
		BOSS:
			_flyer(z)
			_boss(z)

## (host) Health and pace (after mission.gd `spawn` has set the usual ones).
static func stats(z, variant: int) -> void:
	match variant:
		FLYER:
			z.hp = F_HP
			z.speed = F_CRUISE
			z.nerve = 1.0
		BOSS:
			z.hp = B_HP
			z.speed = float(B_P.cruise)
			z.nerve = 1.0
		SHADE:
			z.hp = S_HP
			z.speed = S_RUN
			z.nerve = 1.0
		HURLER:
			z.hp = H_HP
			z.speed = randf_range(1.9, 2.3)
			z.nerve = 1.0

func _on_bone(z, bone: String, label: String) -> Node3D:
	var sk: Skeleton3D = z.skeleton
	if sk == null or sk.find_bone(bone) < 0: return null
	var hold := BoneAttachment3D.new()
	hold.name = label
	hold.bone_name = bone
	sk.add_child(hold)
	return hold

func _model_of(z) -> Node3D:
	if z.has_meta("st_model"): return z.get_meta("st_model")
	for c in z.get_children():
		if c is Node3D and not c is CollisionShape3D and c.find_child("Skeleton3D", true, false) != null:
			z.set_meta("st_model", c)
			return c
	return null

func _player(z, label: String, unit: float, far: float, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = label
	p.unit_size = unit
	p.max_distance = far
	p.volume_db = db
	p.position = Vector3.UP * F_PIVOT
	p.bus = z.voice.bus
	z.add_child(p)
	return p

## The Flyer: both legs gone at the hip (drawn in, the stumps raw), the wings on its back, its own voice.
func _flyer(z) -> void:
	z.set_meta("sv_fly", true)
	z.set_meta("no_crowd", true)
	var sk: Skeleton3D = z.skeleton
	if sk != null and z._sever_mod != null:
		for side in ["L", "R"]:
			var bone: String = "thigh." + side
			var id := sk.find_bone(bone)
			if id < 0: continue
			for part_name: String in z._names(z._chain(id)):
				if z.bodies.has(part_name):
					var part := z.bodies[part_name] as PhysicalBone3D
					z.bodies.erase(part_name)
					part.collision_layer = 0
					part.queue_free()
			z.severed[bone] = true
			z._sever_mod.bones.append(id)
			var hold := _on_bone(z, sk.get_bone_name(sk.get_bone_parent(id)), "Stump " + bone)
			if hold != null:
				var cap := InteriorZombieGore.stump(.075 * 1.25)
				hold.add_child(cap)
				var rest := sk.get_bone_rest(id)
				cap.transform = Transform3D(InteriorZombieGore.facing(rest.basis.y), rest.origin)
	var chest := _on_bone(z, "chest", "Wings")
	if chest != null:
		var w := _wings().instantiate() as Node3D
		w.name = "WingRig"
		w.transform = Transform3D(WING_BASIS, WING_AT)
		chest.add_child(w)
		for mi in w.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).layers = 1 | 2 | InteriorZombie.RENDER_LAYER
			z._meshes.append(mi)
		var ap := w.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null:
			# 0.97: the wings posed on the body's own clock (figure.gd `add_rig`): when it is, as often as it is (every
			# frame near and in view, less far off or out of view), not every frame whatever the distance.
			if z.has_method("add_rig"): z.add_rig(ap)
			ap.play("Bat_Flying")
			ap.speed_scale = .4
			ap.seek(randf() * .3, true)
			z.set_meta("f_wing", ap)
	z.set_meta("f_cry", _player(z, "Screech", 9.0, 140.0, 4.0))
	z.set_meta("f_beat", _player(z, "Wingbeat", 4.5, 55.0, -4.0))
	z.voice.unit_size = 6.0
	z.voice.max_distance = 70.0

## 0.96, the Boss Flyer: the Flyer twice the size. Its hit boxes made twice as big where they are (a body keeps no
## scale of its own: specials.gd's Titan); its own fall when it dies, not a ragdoll (one would shrink to a man's size).
## A deeper voice, heard further.
func _boss(z) -> void:
	z.set_meta("sv_bflyer", true)
	z.set_meta("sv_boss", true)
	z.set_meta("never_prune", true)
	z.set_meta("no_ragdoll", true)
	z.set_meta("f_scale", B_SCALE)
	z.set_meta("f_pivot", F_PIVOT * B_SCALE)
	var model := _model_of(z)
	if model != null: model.scale = Vector3.ONE * B_SCALE
	for body in (z.bodies as Dictionary).values():
		(body as PhysicalBone3D).mass *= 4.0
		for c in (body as Node).get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
				var cap := ((c as CollisionShape3D).shape as CapsuleShape3D).duplicate() as CapsuleShape3D
				cap.radius *= B_SCALE
				cap.height *= B_SCALE
				(c as CollisionShape3D).shape = cap
	for key in ["f_cry", "f_beat"]:
		var p := z.get_meta(key) as AudioStreamPlayer3D
		p.position = Vector3.UP * F_PIVOT * B_SCALE
		p.unit_size *= 1.8
		p.max_distance *= 1.5
	z.voice.pitch_scale = .62
	z.voice.unit_size = 10.0
	z.voice.max_distance = 110.0

## The Shade: its own materials turned to wet black (one copy of each, shared by every Shade).
func _shade(z) -> void:
	z.set_meta("sv_shade", true)
	for m in z._meshes:
		var mi := m as MeshInstance3D
		if mi == null or mi.mesh == null: continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as BaseMaterial3D
			if src == null: continue
			var key := src.get_instance_id()
			if not _tar.has(key):
				var copy := src.duplicate() as BaseMaterial3D
				copy.albedo_color = Color(src.albedo_color.r * .06, src.albedo_color.g * .06, src.albedo_color.b * .07, src.albedo_color.a)
				copy.roughness = .32
				copy.metallic_specular = .7
				copy.emission_enabled = false
				_tar[key] = copy
			mi.set_surface_override_material(s, _tar[key])
	var model := _model_of(z)
	if model != null: model.scale = Vector3(.94, 1.07, .94)
	z.set_meta("s_breath", _player(z, "Breath", 3.0, 26.0, -6.0))
	z.voice.pitch_scale = .8

## The Hurler: a size bigger, a sack of stones on his back.
func _hurler(z) -> void:
	z.set_meta("sv_hurl", true)
	var model := _model_of(z)
	if model != null: model.scale = Vector3.ONE * H_SCALE
	for c in z.get_children():
		if c is CollisionShape3D:
			var capsule := CapsuleShape3D.new()
			capsule.radius = .3
			capsule.height = 1.52 * H_SCALE
			(c as CollisionShape3D).shape = capsule
			(c as CollisionShape3D).position.y = .76 * H_SCALE
			break
	for body in (z.bodies as Dictionary).values():
		(body as PhysicalBone3D).mass *= 1.6
		for c in (body as Node).get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
				var cap := ((c as CollisionShape3D).shape as CapsuleShape3D).duplicate() as CapsuleShape3D
				cap.radius *= H_SCALE
				cap.height *= H_SCALE
				(c as CollisionShape3D).shape = cap
	z.reach = 1.5
	z.voice.pitch_scale = .72
	var chest := _on_bone(z, "chest", "Sack")
	if chest != null:
		var sack := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = .2
		sp.height = .44
		sp.radial_segments = 12
		sp.rings = 6
		sack.mesh = sp
		sack.material_override = _sack_mat
		sack.transform = Transform3D(Basis(Vector3.RIGHT, .25).scaled(Vector3(1.05, 1.15, .7)), Vector3(.04, .08, -.27))
		sack.layers = 1 | 2 | InteriorZombie.RENDER_LAYER
		chest.add_child(sack)
		z._meshes.append(sack)
		var strap := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = .17
		tor.outer_radius = .19
		tor.rings = 18
		tor.ring_segments = 4
		strap.mesh = tor
		strap.material_override = _rope_mat
		strap.transform = Transform3D(Basis(Vector3.BACK, .85) * Basis.IDENTITY.scaled(Vector3(1.35, 1.0, .82)), Vector3(0, .07, 0))
		strap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strap.layers = 1 | 2 | InteriorZombie.RENDER_LAYER
		chest.add_child(strap)
		z._meshes.append(strap)
	var hand := _on_bone(z, "hand.R", "Stone")
	if hand != null and _stone() != null:
		var st := MeshInstance3D.new()
		st.mesh = _stone_mesh
		st.material_override = _stone_mat
		st.scale = Vector3.ONE * .13
		st.position = Vector3(0, .1, .03)
		st.visible = false
		st.layers = 1 | 2 | InteriorZombie.RENDER_LAYER
		hand.add_child(st)
		z.set_meta("h_stone", st)

# ---------------------------------------------------------------- every frame (every peer)

## (every peer) Time as drawn: frames' deltas added up (a Flyer's speed is worked out against it, not the wall clock,
## which runs apart from it when frames are slowed or hurried).
var _ft := 0.0

func frame(delta: float) -> void:
	_ft += delta
	_smoke_t -= delta
	var smoke := _smoke_t <= 0.0
	if smoke: _smoke_t = .14
	var shades: Array = []
	for n in range(_figs.size() - 1, -1, -1):
		var z = _figs[n]
		if z == null or not is_instance_valid(z) or not z.is_inside_tree():
			_figs.remove_at(n)
			continue
		match int(z.get_meta("sv_st", 0)):
			FLYER, BOSS: _fly_look(z, delta)
			SHADE:
				if not z.dead:
					shades.append(z)
					if smoke: _smoke(z)
				_breath(z)
	_douse(shades)
	_torch(shades)
	_carry_frame()
	_stones_frame(delta)
	_ss_frame(delta)

## A Flyer's lean: upright as it hangs in the air, forward into its flight, head first into a dive; banked into a
## turn. Worked out here from how it is drawn moving (the host sends where and which way, no more), so every peer
## leans it alike. Its wings: a slow beat gliding, a hard one climbing, held back in a dive, still when dead.
func _fly_look(z, delta: float) -> void:
	var model := _model_of(z)
	var ap: AnimationPlayer = z.get_meta("f_wing", null)
	var boss: bool = z.has_meta("sv_bflyer")
	if z.dead:
		if ap != null and not z.has_meta("f_dead"):
			z.set_meta("f_dead", true)
			if ap.has_animation("Bat_Die"):
				ap.play("Bat_Die")
				ap.speed_scale = .35
		if boss: _boss_fall(z, delta)
		return
	# (How fast it is drawn going: from one change of place to the next, however many frames apart: the host moves it
	# at the physics rate, a client every frame.)
	var p: Vector3 = z.global_position
	var t := _ft
	if not z.has_meta("f_last"):
		z.set_meta("f_last", p)
		z.set_meta("f_last_t", t)
	var last: Vector3 = z.get_meta("f_last")
	var raw: Vector3 = z.get_meta("f_raw", Vector3.ZERO)
	if p != last:
		var gap := maxf(t - float(z.get_meta("f_last_t", t - delta)), .004)
		raw = (p - last) / gap
		if raw.length() > 40.0: raw = Vector3.ZERO
		z.set_meta("f_raw", raw)
		z.set_meta("f_last", p)
		z.set_meta("f_last_t", t)
	elif t - float(z.get_meta("f_last_t", t)) > .3:
		raw = Vector3.ZERO
	var v: Vector3 = (z.get_meta("f_vel", Vector3.ZERO) as Vector3).lerp(raw, 1.0 - exp(-6.0 * delta))
	z.set_meta("f_vel", v)
	var yaw: float = z.rotation.y
	var yaw_rate := angle_difference(float(z.get_meta("f_yaw", yaw)), yaw) / maxf(delta, .001)
	z.set_meta("f_yaw", yaw)
	var flat := Vector2(v.x, v.z).length()
	var lean := lerpf(.25, .95, clampf(flat / 7.0, 0.0, 1.0)) + atan2(-v.y, maxf(flat, 1.5)) * .65
	lean = clampf(lean, .15, 1.5)
	var roll := clampf(-yaw_rate * .32, -.65, .65)
	# 0.96: the Boss Flyer winding up: reared back, hanging on hard beats.
	var winding := boss and warning(z)
	if winding:
		lean = -.25
		roll = 0.0
	var k := 1.0 - exp(-5.0 * delta)
	var cur: Vector2 = z.get_meta("f_tilt", Vector2(.3, 0))
	cur = cur.lerp(Vector2(lean, roll), k)
	z.set_meta("f_tilt", cur)
	if model != null:
		var s := float(z.get_meta("f_scale", 1.0))
		var pivot := Vector3.UP * F_PIVOT * s
		var b := Basis(Vector3.BACK, cur.y) * Basis(Vector3.RIGHT, -cur.x)
		model.transform = Transform3D(Basis.IDENTITY, pivot) * Transform3D(b, Vector3.ZERO) * Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * s), -pivot)
	if ap == null: return
	# (Beats: hard climbing or slow, slow gliding level, held in a fall.)
	var diving := v.y < -6.0 and not winding
	var rate := .55 if v.y > 1.5 or flat < 2.5 else .36
	if winding: rate = .95
	if diving:
		if ap.current_animation != "Bat_Attack": ap.play("Bat_Attack", .25)
		ap.speed_scale = .12
	else:
		if ap.current_animation != "Bat_Flying": ap.play("Bat_Flying", .3)
		ap.speed_scale = rate
	# One beat a cycle: the air the wing pushes, from its own body.
	var pos := ap.current_animation_position
	var lp := float(z.get_meta("f_beat_at", pos))
	z.set_meta("f_beat_at", pos)
	if not diving and pos < lp:
		var beat: AudioStreamPlayer3D = z.get_meta("f_beat")
		# (Not over the Boss Flyer's rush or its dive.)
		if boss and beat.playing and str(beat.get_meta("what", "")) == "rush": return
		beat.stream = _snd("flyer_flap_%d.ogg" % (1 + randi() % 3))
		beat.set_meta("what", "flap")
		beat.pitch_scale = randf_range(.8, 1.0) * (.55 if boss else 1.0)
		beat.volume_db = (-1.0 if rate > .4 else -6.0) + (3.0 if boss else 0.0)
		beat.play()

func _smoke(z) -> void:
	var fx := InteriorGunFx.of(session.main)
	if fx == null: return
	var at: Vector3 = z.global_position + Vector3(randf_range(-.18, .18), randf_range(.6, 1.6), randf_range(-.18, .18))
	fx.puff(true, at, Vector3(randf_range(-.15, .15), randf_range(.25, .6), randf_range(-.15, .15)), -.05, 1.6, .16, randf_range(.5, .8), randf_range(.9, 1.5), Color(.015, .014, .016), .55, 3.0, 1.0, 0.0, randf_range(-1, 1))

func _breath(z) -> void:
	var b: AudioStreamPlayer3D = z.get_meta("s_breath", null)
	if b == null: return
	if z.dead:
		if b.playing: b.stop()
		return
	if not b.playing:
		b.stream = _snd("shade_breath.ogg")
		b.pitch_scale = randf_range(.9, 1.05)
		b.play(randf() * 3.0)

## Floodlights within DOUSE_R of a Shade sputter and die; back once it has gone (every peer alike: they all see the
## same Shades and the same lamps).
func _douse(shades: Array) -> void:
	var d = sv.defences
	if d == null or not d.has_method("lamp_dim"): return
	var near := {}
	if not shades.is_empty():
		for pid in sv.structures.pieces:
			var pc: Dictionary = sv.structures.pieces[pid]
			if str(pc.t) != "floodlight": continue
			var o: Vector3 = sv.structures.transform_of(pc).origin
			for z in shades:
				if (z.global_position as Vector3).distance_to(o) < (DOUSE_R + (2.0 if _doused.has(pid) else 0.0)):
					near[pid] = true
					break
	for pid in near:
		if not _doused.has(pid):
			_doused[pid] = true
			d.lamp_dim(int(pid), true)
			var fx := InteriorGunFx.of(session.main)
			if fx != null: fx.sound(SND + "lamp_die.ogg", sv.structures.transform_of(sv.structures.pieces[pid]).origin + Vector3.UP * 3.0, -2.0, 5.0, 60.0, randf_range(.9, 1.1))
	for pid in _doused.keys():
		if not near.has(pid):
			_doused.erase(pid)
			if sv.structures.pieces.has(pid): d.lamp_dim(int(pid), false)

## (host) Is this lamp put out by a Shade just now?
func doused(pid: int) -> bool: return _doused.has(pid)

## The local flashlight stutters with a Shade within 7 m.
func _torch(shades: Array) -> void:
	var fl = session.main.story.flashlight if session.main.get("story") != null else null
	if fl == null: return
	var me: Vector3 = session.main.player.global_position
	var close := false
	for z in shades:
		if (z.global_position as Vector3).distance_to(me) < 7.0:
			close = true
			break
	if close and fl.on:
		if _torch_base < 0.0: _torch_base = fl.energy_scale
		fl.energy_scale = _torch_base * (randf_range(.0, .25) if randf() < .45 else randf_range(.5, 1.0))
	elif _torch_base >= 0.0:
		fl.energy_scale = _torch_base
		_torch_base = -1.0

# ---------------------------------------------------------------- 0.96: the Boss Flyer as every game sees it

## Winding up its Super Swoop just now (the marks over it say so: survive.gd `_boss_marks`).
func warning(z) -> bool:
	return z != null and is_instance_valid(z) and not z.dead and z.has_meta("ss_warn") and now() < float(z.get_meta("ss_warn"))

## (every peer) The lines warned of: the wind of its wings whips the leaves and the dust up off the ground along the
## whole of the line it is about to take, thickest as it goes; a gust heard down it. On a little after it has gone.
var _ss_lines: Array = []
func _ss_frame(_delta: float) -> void:
	if _ss_lines.is_empty(): return
	var fx := InteriorGunFx.of(session.main)
	var forest = sv.forest
	var phone: bool = session.main.mobile
	for n in range(_ss_lines.size() - 1, -1, -1):
		var l: Dictionary = _ss_lines[n]
		var age := _ft - float(l.t0)
		var warn := float(l.warn)
		if age > warn + 1.4 or fx == null:
			_ss_lines.remove_at(n)
			continue
		var a: Vector3 = l.a
		var b: Vector3 = l.b
		var along := b - a
		along.y = 0
		var length := along.length()
		if length < .5:
			_ss_lines.remove_at(n)
			continue
		var d := along / length
		if not bool(l.gust):
			l.gust = true
			fx.sound(SND + "boss_gust.ogg", (a + b) * .5, 2.0, 12.0, 120.0, randf_range(.95, 1.05))
		if age < float(l.next): continue
		var build := clampf(age / maxf(warn, .1), 0.0, 1.0)
		l.next = age + (.07 if phone else .04) * (1.6 - build * .8)
		var each := 1 if phone else 2
		if age > warn: each = 1
		for i in each:
			var q := a + d * randf() * length + d.cross(Vector3.UP) * randf_range(-.7, .7)
			var g := Vector3(q.x, forest.height_at(q) + .05, q.z)
			# The dust: up and along the line.
			fx.puff(true, g, Vector3(0, randf_range(.5, 1.4), 0) + d * randf_range(.6, 2.2), -.1, 2.4, .12, randf_range(.6, 1.1) * (.6 + .6 * build), randf_range(.8, 1.5), Color(.4, .34, .26), .55, 3.0, 1.0, 0.0, randf_range(-.8, .8))
			# The leaves: flung up, spinning, falling back.
			fx.puff(true, g + Vector3.UP * .05, Vector3(randf_range(-.6, .6), randf_range(2.0, 4.2), randf_range(-.6, .6)) + d * randf_range(1.0, 3.0), 3.0, 1.1, randf_range(.03, .05), .03, randf_range(1.0, 1.8), Color(.26, .2, .1), 1.0, 4.0, 1.0, .02, randf_range(-10, 10))

## (every peer) Shot down, the Boss Flyer drops out of the air by its own fall (no ragdoll: specials.gd's Titan),
## its clip taking it down, and lands with a thud that shakes those near it.
func _boss_fall(z, delta: float) -> void:
	if not z.has_meta("f_fall"):
		var model := _model_of(z)
		if model != null: model.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * B_SCALE), Vector3.ZERO)
		# Where it comes down: carried on a little the way it flew, then the ground there as a dropped thing finds it
		# (survive.gd `rest_spot`): never a trunk's top or a post, beside them. It falls there in the time it takes.
		var at: Vector3 = z.global_position
		var v: Vector3 = z.get_meta("f_vel", Vector3.ZERO)
		var vy := minf(v.y, 0.0)
		var piv := float(z.get_meta("f_pivot", F_PIVOT))
		var t0 := (vy + sqrt(vy * vy + 2.0 * _g * maxf(at.y - sv.forest.height_at(at), 0.0))) / _g
		var drop := at + Vector3(v.x, 0, v.z) * .5 * t0 * .75
		var rest: Vector3 = sv.rest_spot(Vector3(drop.x, at.y + piv, drop.z)) if sv.has_method("rest_spot") else sv.forest.ground(drop)
		if rest.y > at.y - .05:
			# (Its middle over what it comes to rest on and its feet below it: shot skimming the ground, feet under it,
			# or low over the cabin's terrace: it settles onto it, not left standing in it.)
			z.set_meta("f_fall", [rest.y, (rest - at) / .35, false, rest, true])
		else:
			var t1 := maxf((vy + sqrt(vy * vy + 2.0 * _g * (at.y - rest.y))) / _g, .05)
			z.set_meta("f_fall", [rest.y, Vector3((rest.x - at.x) / t1, vy, (rest.z - at.z) / t1), false, rest, false])
	var fall: Array = z.get_meta("f_fall")
	if bool(fall[2]): return
	var v2: Vector3 = fall[1]
	var settle: bool = fall.size() > 4 and bool(fall[4])
	if not settle: v2.y -= _g * delta
	var p: Vector3 = z.global_position + v2 * delta
	if (p.y <= float(fall[0]) and not settle) or (settle and (p - z.global_position).length_squared() >= (fall[3] - z.global_position).length_squared()):
		p = fall[3]
		fall[2] = true
		_landed(p, true)
		var fx := InteriorGunFx.of(session.main)
		if fx != null:
			fx.impact(p + Vector3.UP * .1, Vector3.UP, "dirt", 2.2, false)
			fx.sound("res://assets/audio/siege/bang_b.ogg", p, 4.0, 10.0, 90.0, randf_range(.5, .58))
	fall[1] = v2
	z.global_position = p

# ---------------------------------------------------------------- what they do (host)

## (host, survive.gd `_infected`) True when this one is moved here this tick.
func tick(z, target: Vector3, d: float, id: int, delta: float, can_search: bool) -> bool:
	if not z.has_meta("sv_st"): return false
	match int(z.get_meta("sv_st")):
		FLYER, BOSS: return _fly_tick(z, id, delta)
		SHADE: return _shade_tick(z, target, d, id, delta, can_search)
		HURLER: return _hurl_tick(z, target, d, id, delta, can_search)
	return false

## (host, survive.gd `damage`) A round into one of these: a lit Shade takes half as much again. 0.96: a Boss Flyer hit
## throws itself aside if it may (`_dodge`).
func dealt(z, amount: float) -> float:
	if z.has_meta("sv_bflyer") and not z.dead:
		var f := _fly_state(z)
		f.shot_near = true
	if z.has_meta("s_lit") and now() < float(z.get_meta("s_lit")): return amount * S_LIT_MUL
	return amount

## The night's mix (survive.gd `_batch_one`): what one picked as `kind` becomes. From the second night, a little more
## of each every night, never more than so many of each at once. 0.96: a Flyer only as the first of a swarm (`swarm`).
var mix_off := false
func variant_for(kind: int) -> int:
	var n: int = sv.night
	if mix_off or n < 2 or kind == sv.BERSERKER or kind >= Specials.VARIANT: return kind
	var r := randf()
	var acc := minf(.05 + .006 * n, .11)
	if r < acc:
		if not _swarm_ok(): return kind
		_swarm_owed = true
		_swarm_next = now() + maxf(SWARM_GAP.y - 2.0 * n, SWARM_GAP.x)
		return Specials.encode(kind, FLYER)
	acc += minf(.03 + .004 * n, .07)
	if r < acc: return Specials.encode(kind, SHADE) if _count(SHADE) < mini(1 + n / 3, S_MAX) else kind
	acc += minf(.025 + .003 * n, .06)
	if r < acc: return Specials.encode(_heavy(kind), HURLER) if _count(HURLER) < mini(1 + n / 4, H_MAX) else kind
	return kind

func _count(v: int) -> int:
	var c := 0
	for z in sv.enemies.values():
		if not z.dead and int(z.get_meta("sv_st", 0)) == v: c += 1
	return c

func _heavy(kind: int) -> int:
	for kd: Array in sv._kinds:
		var k := int(kd[0])
		if k >= sv.JANITOR_FIRST and k < sv.LAB_FIRST: return k
	return kind

# ---------------------------------------------------------------- 0.96: the swarms (host)

var _swarm_next := 0.0
var _swarm_owed := false

## Flyers up at once: 6 + the night, 14 at most (9 on phones).
func flyer_cap() -> int:
	return mini(6 + int(sv.night), F_CAP_PHONE if session.main.mobile else F_CAP)

## How many a swarm is on this night.
func swarm_size() -> int: return clampi(SWARM.x + int(sv.night) / 2, SWARM.x, SWARM.y)

## May a swarm come now: long enough since the last, at most one of it still up, and room for a whole one.
func _swarm_ok() -> bool:
	var up := _count(FLYER)
	return now() >= _swarm_next and up <= 1 and up + SWARM.x <= flyer_cap()

## (host, survive.gd `_batch_one`) `lead`, a Flyer just made, the first of a swarm: the rest are made one a tick out of
## the same dark (they count over the night's cap, as its specials do), their first drops one after another. `forced`
## (the debug word): a swarm whatever the mix said, made a few a tick by day too. Returns how many more come.
func swarm(lead, forced := false) -> int:
	if not forced and not _swarm_owed: return 0
	_swarm_owed = false
	if forced: _swarm_next = now() + maxf(SWARM_GAP.y - 2.0 * int(sv.night), SWARM_GAP.x)
	lead.set_meta("f_order", 0)
	var n := mini(swarm_size() - 1, flyer_cap() - _count(FLYER))
	var at: Vector3 = lead.position
	for i in maxi(n, 0):
		var off := Vector3(randf_range(-4.5, 4.5), 0, randf_range(-4.5, 4.5))
		if forced: sv.later(_swarm_one.bind(at + off, i + 1, true))
		else:
			sv._pending += 1
			sv._spawn_q.append(_swarm_one.bind(at + off, i + 1, false))
	return maxi(n, 0)

func _swarm_one(at: Vector3, order: int, forced: bool) -> void:
	if not forced:
		sv._pending = maxi(sv._pending - 1, 0)
		if sv.phase != "night": return
	var g: Vector3 = sv.ground(at + Vector3.UP * 2.0)
	if not g.is_finite(): g = sv.forest.ground(at)
	var z = sv._spawn_kind(g, Specials.encode(randi_range(0, sv.STUDENT_FIRST - 1), FLYER))
	if z != null: z.set_meta("f_order", order)

# ---------------------------------------------------------------- the Flyer and the Boss Flyer (host)

## [phase, time in it, velocity at its middle, orbit way (1/-1), the angle it comes in from next, its height over the
## ground, the orbit's size, when it may drop, what it drops on (-1 a survivor, else a piece), struck yet, next sound]
## 0.96: a swarm's own drop in turn (`f_order`); the Boss Flyer's next Super Swoop, its dodge.
func _fly_state(z) -> Dictionary:
	if z.has_meta("fly"): return z.get_meta("fly")
	var P: Dictionary = _fp(z)
	var low: Vector2 = P.low
	var orbit: Vector2 = P.orbit
	var f := {"ph": "rise", "t": 0.0, "v": Vector3.UP * 2.0, "way": 1.0 if randf() < .5 else -1.0, "come": randf() * TAU,
		"h": randf_range(low.x, low.y), "r": randf_range(orbit.x, orbit.y), "at": now() + randf_range(1.5, 3.0) + float(z.get_meta("f_order", 0)) * .75,
		"on": -1, "spot": Vector3.ZERO, "hit": false, "say": now() + randf_range(1.0, 4.0), "ray": 0.0, "speed": float(P.cruise),
		"ss_next": now() + randf_range(5.0, 8.0), "dodge_at": 0.0, "aim_t": 0.0, "react": randf_range(.18, .4), "shot_near": false,
		"shot_dir": Vector3.ZERO, "after": "circle"}
	z.set_meta("fly", f)
	return f

func _fp(z) -> Dictionary: return B_P if z.has_meta("sv_bflyer") else F_P

func _fly_tick(z, id: int, delta: float) -> bool:
	if z.dead: return false
	var f := _fly_state(z)
	var P: Dictionary = _fp(z)
	var boss: bool = z.has_meta("sv_bflyer")
	var piv := float(z.get_meta("f_pivot", F_PIVOT))
	var cruise := float(P.cruise)
	var who: Dictionary = session.team.get(id, {})
	if who.is_empty(): return false
	var t := now()
	var tp: Vector3 = who.pos
	var chest := tp + Vector3.UP * 1.15
	var b: Vector3 = z.position + Vector3.UP * piv
	var v: Vector3 = f.v
	var gy: float = sv.forest.height_at(b)
	var tgy: float = sv.forest.height_at(tp)
	var ph := str(f.ph)
	# A heavy blow (a blast, buckshot up close) knocks it out of its line: it drops a little, flailing. (Not the Boss
	# Flyer in its Super Swoop: it is committed.)
	if z.stun >= 1.0 and ph != "falter" and not ph.begins_with("ss_"):
		_fly_to(f, "falter")
	z.stun = 0.0
	z.shove = Vector3.ZERO
	f.t = float(f.t) + delta
	# Higher over the trees than over the clearing.
	var from_mid := Vector2(b.x - sv.origin.x, b.z - sv.origin.z).length()
	var up_to: float = lerpf(float(f.h), F_HIGH, clampf((from_mid - 36.0) / 14.0, 0.0, 1.0))
	var alt: float = maxf(tgy, gy) + up_to
	var c := Vector3(tp.x, alt, tp.z)
	var to_c := Vector2(c.x - b.x, c.z - b.z)
	var ang := atan2(b.z - tp.z, b.x - tp.x)
	# 0.96: the Boss Flyer sees a gun's line on it and throws itself aside.
	if boss: v = _dodge(z, f, b, v, chest, t, delta)
	var prev := b
	match str(f.ph):
		"rise":
			var want := Vector3(to_c.x, 0, to_c.y).normalized() * 3.0 + Vector3.UP * float(P.climb)
			v = _steer(v, want, float(P.turn) * 1.5 * delta)
			z.pose("idle_hurt")
			if b.y >= alt - 1.5:
				# (Its first way in: a little round from where it came up.)
				f.come = wrapf(ang + float(f.way) * randf_range(.9, 1.8), -PI, PI)
				_fly_to(f, "circle")
		"circle":
			var r := float(f.r)
			var want: Vector3
			if to_c.length() > r + 10.0:
				# Far off: straight for them, at its height.
				want = Vector3(to_c.x, (alt - b.y) * .6, to_c.y).normalized() * cruise
			else:
				var lead := ang + float(f.way) * .55
				var pt := Vector3(tp.x + cos(lead) * r, alt, tp.z + sin(lead) * r)
				want = (pt - b).normalized() * cruise
			v = _steer(v, want, float(P.turn) * delta)
			z.pose("idle_hurt")
			if t > float(f.say):
				f.say = t + randf_range(3.5, 8.0)
				st_fx.rpc("voice", z.position, Vector3.ZERO, int(z.key), randi() % 4)
			# 0.96: the Boss Flyer's Super Swoop, when it is due and in reach.
			if boss and t > float(f.ss_next) and int(who.hp) > 0 and to_c.length() < r + 6.0:
				if _ss_begin(z, f, b, tp): v = v * .5
				else: f.ss_next = t + 1.2
			# Round to the side it chose to come in from, and in reach of a drop: in, if its way is clear.
			elif t > float(f.at) and to_c.length() < r + 4.0 and absf(angle_difference(ang, float(f.come))) < .45 and int(who.hp) > 0:
				var pick := _dive_pick(z, b, chest)
				if pick == -2:
					# (A tree or the ground in the way: on round to another side.)
					f.come = wrapf(float(f.come) + float(f.way) * randf_range(1.2, 2.0), -PI, PI)
					f.at = t + .6
				else:
					f.on = pick
					if pick >= 0: f.spot = _piece_spot(pick, b)
					f.hit = false
					f.speed = maxf(v.length(), cruise)
					# (It tips over into the drop: half turned at them at once, the rest as it falls.)
					v = _turn(v.normalized(), (chest - b).normalized(), .55 * v.normalized().angle_to((chest - b).normalized())) * float(f.speed)
					_fly_to(f, "dive")
					st_fx.rpc("screech", z.position, Vector3.ZERO, int(z.key), randi() % 3)
					sv.threat = 3.0
		"dive":
			var aim: Vector3 = chest if int(f.on) < 0 else f.spot
			if int(f.on) >= 0 and not sv.structures.pieces.has(int(f.on)):
				f.on = -1
				aim = chest
			var to := aim - b
			f.speed = minf(float(f.speed) + float(P.acc) * delta, float(P.dive))
			# (Hard after them from high up; committed close in: a quick step aside at the last makes it miss.)
			var dturn := float(P.dturn)
			var turn := lerpf(dturn * .8, dturn * 1.9, clampf((to.length() - 3.0) / 12.0, 0.0, 1.0))
			var dir := _turn(v.normalized() if v.length() > .1 else to.normalized(), to.normalized(), turn * delta)
			v = dir * float(f.speed)
			z.pose("launch")
			# (Something of theirs between it and them, now that it is closer: it goes for that.)
			f.ray = float(f.ray) - delta
			if int(f.on) < 0 and float(f.ray) <= 0.0:
				f.ray = .15
				var pick2 := _dive_pick(z, b, chest)
				if pick2 >= 0:
					f.on = pick2
					f.spot = _piece_spot(pick2, b)
			var reach := float(P.reach)
			if to.length() < reach and not bool(f.hit):
				f.hit = true
				if int(f.on) < 0:
					z.pose("dual_1")
					if int(who.hp) > 0 and Vector3(tp.x, tp.y + 1.15, tp.z).distance_to(b) < reach + .3: _fly_strike(z, id, v)
				else:
					z.pose("wall_impact")
					sv.damage_piece(int(f.on), float(P.wall), z.position, true)
					sv.siege.wall_hits += 1
					st_fx.rpc("rake", b, v.normalized(), int(z.key), int(f.on))
				_fly_to(f, "pull")
			elif to.dot(v) < 0.0 or (b.y < gy + 1.25 * float(z.get_meta("f_scale", 1.0)) and v.y < 0.0) or float(f.t) > 3.2:
				_fly_to(f, "pull")
		"pull":
			# Up and away the way it was going, then round.
			var fl := Vector3(v.x, 0, v.z)
			if fl.length() < .5: fl = Vector3(-cos(ang), 0, -sin(ang))
			var want := fl.normalized() * cos(.7) * cruise * 1.2 + Vector3.UP * sin(.7) * cruise * 1.2
			v = _steer(v, want, float(P.pturn) * delta)
			z.pose("idle_hurt")
			if (b.y > alt - 1.0 and float(f.t) > .8) or float(f.t) > 3.0:
				# A new side to come in from, well round from the last.
				if randf() < .3: f.way = -float(f.way)
				var low: Vector2 = P.low
				var orbit: Vector2 = P.orbit
				f.come = wrapf(ang + float(f.way) * randf_range(1.6, 2.7), -PI, PI)
				f.at = t + randf_range(1.0, 2.6) * (.7 if boss else 1.0)
				f.r = randf_range(orbit.x, orbit.y)
				f.h = randf_range(low.x, low.y)
				_fly_to(f, "circle")
		"falter":
			v = v.lerp(Vector3(v.x * .4, -3.5, v.z * .4), 1.0 - exp(-4.0 * delta))
			z.pose("hit_heavy")
			if float(f.t) > .7: _fly_to(f, "rise")
		"dodge":
			# (Thrown aside: the burst eases off, then back to what it was doing.)
			v = v * exp(-2.2 * delta)
			z.pose("idle_hurt")
			if float(f.t) > B_DODGE_T: _fly_to(f, str(f.after))
		"ss_wind":
			# Hanging where it is on hard beats, turned down its line, screeching.
			v = v.lerp(Vector3.UP * .4, 1.0 - exp(-5.0 * delta))
			z.pose("alert")
			var sd: Vector3 = f.ss_dir
			z.rotation.y = lerp_angle(z.rotation.y, atan2(-sd.x, -sd.z), 1.0 - exp(-8.0 * delta))
			if float(f.t) > B_SS_WARN:
				f.speed = maxf(v.length(), 8.0)
				_fly_to(f, "ss_dive")
				st_fx.rpc("ss_go", b, f.ss_dir, int(z.key), 0)
				sv.threat = 3.0
		"ss_dive":
			# Down to the start of its line.
			var a: Vector3 = f.ss_a
			var to2 := a - b
			f.speed = minf(float(f.speed) + 40.0 * delta, B_SS_SPEED)
			# (Straight for the line's start: nothing else matters to it now.)
			v = _turn(v.normalized() if v.length() > .1 else to2.normalized(), to2.normalized(), 9.0 * delta) * float(f.speed)
			z.pose("launch")
			var sd2: Vector3 = f.ss_dir
			if to2.length() < 2.5 or (to2.dot(sd2) < 0.0 and b.y - gy < B_SS_SKIM + 1.2) or float(f.t) > 2.5:
				_fly_to(f, "ss_skim")
		"ss_skim":
			# Along its line at a man's chest, the ground's rise and fall under it, drawn back onto the line if the drop
			# left it beside it.
			var sd3: Vector3 = f.ss_dir
			var want_y := gy + B_SS_SKIM
			var a3: Vector3 = f.ss_a
			var off3 := Vector3(b.x - a3.x, 0, b.z - a3.z)
			off3 -= sd3 * off3.dot(sd3)
			var back := (-off3 * 7.0).limit_length(10.0)
			v = Vector3(sd3.x * B_SS_SPEED + back.x, clampf((want_y - b.y) * 9.0, -14.0, 14.0), sd3.z * B_SS_SPEED + back.z)
			z.pose("dual_1")
			var bb: Vector3 = f.ss_b
			if (b - bb).dot(sd3) >= -.2 or float(f.t) > 2.2:
				if int(f.ss_wall) >= 0 and sv.structures.pieces.has(int(f.ss_wall)):
					z.pose("wall_impact")
					sv.damage_piece(int(f.ss_wall), B_SS_WALL, z.position, true)
					sv.siege.wall_hits += 1
					st_fx.rpc("rake", b, sd3, int(z.key), int(f.ss_wall))
				f.ss_next = t + randf_range(B_SS_EVERY.x, B_SS_EVERY.y)
				v = Vector3(sd3.x, .5, sd3.z).normalized() * B_SS_SPEED * .7
				_fly_to(f, "pull")
	# (Never into the ground.)
	b += v * delta
	var floor_y: float = sv.forest.height_at(b) + float(P.floor)
	if b.y < floor_y:
		b.y = floor_y
		if v.y < 0.0: v.y = 0.0
	# 0.96: everyone in the Super Swoop's way, once each (as it comes down its line, and along it).
	if boss and str(f.ph) in ["ss_dive", "ss_skim"] and b.y - sv.forest.height_at(b) < 4.0: _ss_hits(z, f, prev, b)
	z.position = b - Vector3.UP * piv
	if Vector2(v.x, v.z).length() > .4 and str(f.ph) != "ss_wind": z.rotation.y = lerp_angle(z.rotation.y, atan2(-v.x, -v.z), 1.0 - exp(-9.0 * delta))
	z.velocity = Vector3.ZERO
	z.stalled = 0.0
	f.v = v
	return true

func _fly_to(f: Dictionary, ph: String) -> void:
	f.ph = ph
	f.t = 0.0

## Velocity `v` turned and sped toward `want` by at most `step` radians (and a share of the speed).
static func _steer(v: Vector3, want: Vector3, step: float) -> Vector3:
	var s := lerpf(v.length(), want.length(), clampf(step * .8, 0.0, 1.0))
	var a := v.normalized() if v.length() > .05 else want.normalized()
	return _turn(a, want.normalized(), step) * s

static func _turn(a: Vector3, b: Vector3, step: float) -> Vector3:
	var ang := a.angle_to(b)
	if ang <= step or ang < .0001: return b
	var axis := a.cross(b)
	if axis.length() < .0001: axis = Vector3.UP if absf(a.y) < .9 else Vector3.RIGHT
	return a.rotated(axis.normalized(), step)

## What a drop from `b` at `chest` meets first: -1 nothing (the survivor), a piece's id (what hides them), -2 a tree or
## the ground (no drop from here).
func _dive_pick(z, b: Vector3, chest: Vector3) -> int:
	var q := PhysicsRayQueryParameters3D.create(b, chest, 2)
	var hit: Dictionary = sv.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty(): return -1
	var col := hit.collider as Node
	if col != null and col.has_meta("piece"): return int(col.get_meta("piece"))
	if (hit.position as Vector3).distance_to(chest) < .8: return -1
	return -2

## Where on a piece a Flyer rakes it: its top edge on the near side (or its middle for what is low).
func _piece_spot(pid: int, from: Vector3) -> Vector3:
	var st = sv.structures
	var xf: Transform3D = st.transform_of(st.pieces[pid])
	var top: Vector3 = xf.origin + Vector3.UP * BuildScript.H * .85
	var face: Vector3 = xf.basis.z
	var side := 1.0 if (from - xf.origin).dot(face) >= 0.0 else -1.0
	return top + face * side * .4

## A pass that lands: the wound, and (0.96) the survivor thrown back along its flight.
func _fly_strike(z, id: int, v: Vector3) -> void:
	var P: Dictionary = _fp(z)
	sv._hurt(id, int(P.hit), z.position)
	z.sound(load("res://assets/audio/zombies/claw_hit.ogg"), -2.0 + (3.0 if z.has_meta("sv_bflyer") else 0.0))
	var flat := Vector3(v.x, 0, v.z)
	if flat.length() < .1: flat = Vector3((session.team[id].pos as Vector3).x - z.position.x, 0, (session.team[id].pos as Vector3).z - z.position.z)
	var push: Vector2 = P.push
	knock(id, flat.normalized() * push.x + Vector3.UP * push.y)

## 0.96 (host): survivor `id` thrown along `push` (m/s): a player's own game moves them (session.gd `knocked`), the
## squad AI's body is shoved here. Thrown whatever the debug harmlessness (no harm in it).
var knocks := 0
var last_push := Vector3.ZERO
func knock(id: int, push: Vector3) -> void:
	if not session.team.has(id) or int(session.team[id].hp) <= 0: return
	knocks += 1
	last_push = push
	if session.is_bot(id):
		var bots = session.get("bots")
		if bots != null and (bots.bots as Dictionary).has(id):
			var body: CharacterBody3D = bots.bots[id].body
			if body != null: body.velocity += Vector3(push.x, maxf(push.y * .6, 0.0), push.z)
		return
	session.knocked.rpc(id, push)

# ---------------------------------------------------------------- 0.96: the Boss Flyer's dodge (host)

## (host, survive.gd `shot_line` from session.gd) A round's line as it is fired: past a Boss Flyer close enough, it
## knows (its next look throws it aside, if it may).
func shot_line(from: Vector3, dir: Vector3) -> void:
	if dir.length() < .5: return
	dir = dir.normalized()
	for z in _figs:
		if not is_instance_valid(z) or z.dead or not z.has_meta("sv_bflyer") or not sv.enemies.has(z.key): continue
		var b: Vector3 = z.position + Vector3.UP * float(z.get_meta("f_pivot", F_PIVOT))
		var along := (b - from).dot(dir)
		if along < 0.0 or along > 160.0: continue
		if (b - from - dir * along).length() < B_NEAR_MISS:
			var f := _fly_state(z)
			f.shot_near = true
			f.shot_dir = dir

## Its look each tick: a gun's line held on it (a beat of its reaction time), or a round past it, and its dodge is
## ready: it throws itself aside of that line (a burst sideways, a little up or down), then back to what it was doing.
## Not in its Super Swoop, nor in the last of a drop (it is committed).
func _dodge(z, f: Dictionary, b: Vector3, v: Vector3, chest: Vector3, t: float, delta: float) -> Vector3:
	var ph := str(f.ph)
	if ph.begins_with("ss_") or ph == "falter" or ph == "dodge" or (ph == "dive" and (chest - b).length() < 9.0):
		f.shot_near = false
		return v
	var line := Vector3.ZERO
	var aimed := false
	for m: int in session.team:
		var p: Dictionary = session.team[m]
		if int(p.hp) <= 0: continue
		var eye: Vector3 = (p.pos as Vector3) + Vector3.UP * 1.55
		var to := b - eye
		var dist := to.length()
		if dist > 90.0 or dist < 1.5: continue
		var yaw := float(p.yaw)
		var pitch := float(p.get("pitch", 0.0))
		var look := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		var along := to.dot(look)
		if along > 0.0 and (to - look * along).length() < B_AIM_R:
			aimed = true
			line = look
			break
	f.aim_t = float(f.aim_t) + delta if aimed else 0.0
	var near := bool(f.shot_near)
	f.shot_near = false
	if t < float(f.dodge_at): return v
	var go := false
	if near: go = randf() < .8
	elif aimed and float(f.aim_t) > float(f.react):
		go = randf() < .7
		if not go:
			# (Caught it out: it looks again a beat later.)
			f.aim_t = 0.0
			f.react = randf_range(.18, .4)
	if not go: return v
	if near and (f.shot_dir as Vector3).length() > .5: line = f.shot_dir
	if line.length() < .5:
		var nearest: Dictionary = session.team.get(sv.nearest(z.position), {})
		line = (b - ((nearest.pos as Vector3) + Vector3.UP * 1.55)).normalized() if not nearest.is_empty() else Vector3.FORWARD
	var side := line.cross(Vector3.UP)
	side = side.normalized() if side.length() > .05 else Vector3.RIGHT
	if randf() < .5: side = -side
	# (Not down into the ground, nor on into a trunk.)
	if b.y - sv.forest.height_at(b) < 4.0: side.y = absf(side.y)
	var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(b, b + side * 5.0, 2)).is_empty(): side = -side
	f.after = "circle" if str(f.ph) == "dive" else str(f.ph)
	f.dodge_at = t + randf_range(B_DODGE_GAP.x, B_DODGE_GAP.y)
	f.react = randf_range(.18, .4)
	f.aim_t = 0.0
	f.dodges = int(f.get("dodges", 0)) + 1
	_fly_to(f, "dodge")
	st_fx.rpc("dodge", b, side, int(z.key), 0)
	return v * .3 + side * B_DODGE_V + Vector3.UP * randf_range(-2.0, 3.5)

# ---------------------------------------------------------------- 0.96: the Super Swoop (host)

## Its line now, if it has one from where it hangs: from B_SS_LEAD short of the survivor to B_SS_PAST past them, along
## the ground, up to the first thing standing in it (a wall: it hits that; a tree: it pulls up before it); the drop
## from where it hangs to the line's start clear. The warning goes out to every game.
func _ss_begin(z, f: Dictionary, b: Vector3, tp: Vector3) -> bool:
	var d := Vector3(tp.x - b.x, 0, tp.z - b.z)
	if d.length() < 5.0: return false
	d = d.normalized()
	var flat_b := Vector3(b.x, 0, b.z)
	var a_flat := Vector3(tp.x, 0, tp.z) - d * B_SS_LEAD
	if (a_flat - flat_b).dot(d) < 4.0: a_flat = flat_b + d * 4.0
	var forest = sv.forest
	var a := Vector3(a_flat.x, forest.height_at(a_flat) + B_SS_SKIM, a_flat.z)
	var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(b, a, 2)).is_empty(): return false
	var total := (Vector3(tp.x, 0, tp.z) - a_flat).dot(d) + B_SS_PAST
	var end := a
	var wall := -1
	var p0 := a
	var s := 2.0
	while s <= total + .01:
		var q := a_flat + d * s
		var p := Vector3(q.x, forest.height_at(q) + B_SS_SKIM, q.z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p0, p, 2))
		if not hit.is_empty():
			var col := hit.collider as Node
			if col != null and col.has_meta("piece"):
				wall = int(col.get_meta("piece"))
				end = (hit.position as Vector3) - d * .3
			else: end = (hit.position as Vector3) - d * 1.5
			break
		end = p
		p0 = p
		s += 2.0
	if wall < 0 and (end - a).length() < 6.0: return false
	f.ss_a = a
	f.ss_b = end
	f.ss_dir = d
	f.ss_wall = wall
	f.ss_hit = {}
	_fly_to(f, "ss_wind")
	st_fx.rpc("ss_warn", a, end, int(z.key), 0, B_SS_WARN)
	sv.threat = 3.0
	return true

## Everyone within B_SS_WIDTH of its middle as it went from `p0` to `p1`, once a swoop: 70, thrown along its line.
func _ss_hits(z, f: Dictionary, p0: Vector3, p1: Vector3) -> void:
	var hit: Dictionary = f.ss_hit
	var seg := p1 - p0
	var l2 := maxf(seg.length_squared(), .0001)
	for m: int in session.team:
		if hit.has(m): continue
		var p: Dictionary = session.team[m]
		if int(p.hp) <= 0: continue
		var body: Vector3 = (p.pos as Vector3) + Vector3.UP * 1.0
		var k := clampf((body - p0).dot(seg) / l2, 0.0, 1.0)
		if body.distance_to(p0 + seg * k) > B_SS_WIDTH: continue
		hit[m] = true
		sv._hurt(m, B_SS_HIT, z.position)
		var sd: Vector3 = f.ss_dir
		knock(m, sd * B_SS_PUSH.x + Vector3.UP * B_SS_PUSH.y)
		st_fx.rpc("ss_hit", body, sd, int(z.key), m)

# ---------------------------------------------------------------- the Shade (host)

func _shade_tick(z, target: Vector3, d: float, id: int, delta: float, can_search: bool) -> bool:
	var t := now()
	var s: Dictionary = z.get_meta("shade") if z.has_meta("shade") else {}
	if s.is_empty():
		s = {"flee": 0.0, "from": Vector3.ZERO, "flank": Vector3.INF, "flank_t": 0.0, "look": 0.0, "cry": 0.0}
		z.set_meta("shade", s)
	# Is it in a beam? (a few times a second each)
	s.look = float(s.look) - delta
	if float(s.look) <= 0.0:
		s.look = .12
		var src := _light_on(z)
		if src.is_finite():
			z.set_meta("s_lit", t + .4)
			if t > float(s.flee):
				# Caught: it shrieks, covers up and goes for the dark.
				s.flee = t + randf_range(2.4, 3.4)
				s.from = src
				z.stun = .55
				z.stun_clip = "stagger_heavy"
				if t > float(s.cry):
					s.cry = t + 1.6
					st_fx.rpc("shriek", z.position, Vector3.ZERO, int(z.key), randi() % 2)
				var away := Vector3(z.position.x - src.x, 0, z.position.z - src.z).normalized()
				var side := 1.0 if randf() < .5 else -1.0
				s.flank = target + away.rotated(Vector3.UP, side * randf_range(1.5, 2.1)) * randf_range(11.0, 15.0)
				s.flank_t = 0.0
	if t < float(s.flee):
		if z.stun > 0.0: return false
		var away2 := Vector3(z.position.x - (s.from as Vector3).x, 0, z.position.z - (s.from as Vector3).z).normalized()
		z.speed = S_RUN
		z.chase(delta, z.position + away2 * 6.0, sv.nav, can_search, sv.underfoot, false)
		return true
	z.speed = S_SLOW if z.has_meta("s_lit") and t < float(z.get_meta("s_lit")) else S_RUN
	# Round to another side through the dark before it comes in again.
	var fl: Vector3 = s.flank
	if fl.is_finite():
		s.flank_t = float(s.flank_t) + delta
		if Vector2(fl.x - z.position.x, fl.z - z.position.z).length() < 2.0 or float(s.flank_t) > 5.0 or d < 4.0:
			s.flank = Vector3.INF
		else:
			z.chase(delta, fl, sv.nav, can_search, sv.underfoot, false)
			return true
	return false

## Where the light comes from that has this Shade in it (a survivor's flashlight or a floodlight), INF none.
func _light_on(z) -> Vector3:
	var chest: Vector3 = z.position + Vector3.UP * 1.3
	var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
	for m: int in session.team:
		var p: Dictionary = session.team[m]
		if int(p.hp) <= 0 or not bool(p.get("light", false)): continue
		var eye: Vector3 = (p.pos as Vector3) + Vector3.UP * 1.55
		var to := chest - eye
		var dist := to.length()
		if dist > S_BEAM or dist < S_CLOSE: continue
		var yaw := float(p.yaw)
		var pitch := float(p.get("pitch", 0.0))
		var look := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		if look.dot(to / dist) < S_CONE: continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, chest, 2)).is_empty(): return eye
	var dfn = sv.defences
	if dfn != null and dfn.has_method("lamp_beams"):
		for beam: Array in dfn.lamp_beams():
			var pid := int(beam[0])
			if _doused.has(pid): continue
			var o: Vector3 = beam[1]
			var dir: Vector3 = beam[2]
			var to2 := chest - o
			var d2 := to2.length()
			if d2 > float(beam[3]) or d2 < .5: continue
			if dir.dot(to2 / d2) < float(beam[4]): continue
			var q := PhysicsRayQueryParameters3D.create(o + dir * .6, chest, 2)
			if space.intersect_ray(q).is_empty(): return o
	return Vector3.INF

# ---------------------------------------------------------------- the Hurler (host)

func _hurl_tick(z, target: Vector3, d: float, id: int, delta: float, can_search: bool) -> bool:
	var t := now()
	var h: Dictionary = z.get_meta("hurl") if z.has_meta("hurl") else {}
	if h.is_empty():
		h = {"ph": "", "t": 0.0, "next": t + randf_range(2.0, 4.0), "body": -1}
		z.set_meta("hurl", h)
	if z.stun >= 1.0 and str(h.ph) != "":
		# Knocked down mid-throw: what it held drops.
		_hurl_drop(z, h)
		return false
	match str(h.ph):
		"":
			if t < float(h.next) or z.stun > 0.0 or z.vault_time >= 0 or z.swing != "": return false
			if d < H_NEAR or d > H_FAR: return false
			if Engine.get_physics_frames() % 6 != int(z.key) % 6: return false
			var c = _corpse_near(z.position)
			if c != null:
				h.body = int(c.key)
				_held[int(c.key)] = -int(z.key) - 1
				h.ph = "fetch"
			else:
				h.ph = "stone"
				st_fx.rpc("stone_in", z.position, Vector3.ZERO, int(z.key), 0)
			h.t = t
			z.path.clear()
			return true
		"fetch":
			var c2 = _corpse_by(int(h.body))
			if c2 == null or t - float(h.t) > 5.0:
				_hurl_drop(z, h)
				h.next = t + 1.5
				return false
			var at: Vector3 = c2.where()
			var flat := Vector2(at.x - z.position.x, at.z - z.position.z)
			if flat.length() > 1.3:
				z.chase(delta, Vector3(at.x, z.position.y, at.z), sv.nav, can_search, sv.underfoot, false)
				return true
			z.velocity = Vector3.ZERO
			z.rotation.y = atan2(-flat.x, -flat.y)
			z.pose("devour")
			if str(h.get("lift", "")) == "":
				h.lift = "down"
				h.t2 = t
			elif t - float(h.t2) > .55:
				h.erase("lift")
				h.ph = "wind"
				h.t = t
				st_fx.rpc("lift", z.position, Vector3.ZERO, int(z.key), int(h.body))
			return true
		"stone":
			z.velocity = Vector3.ZERO
			z.pose("devour")
			if t - float(h.t) > .5:
				h.ph = "wind"
				h.t = t
			return true
		"wind":
			z.velocity = Vector3.ZERO
			var to := Vector2(target.x - z.position.x, target.z - z.position.z)
			z.rotation.y = lerp_angle(z.rotation.y, atan2(-to.x, -to.y), 1.0 - exp(-8.0 * delta))
			z.pose("dual_heavy")
			if t - float(h.t) > .95:
				_throw(z, h, target)
				h.ph = ""
				h.body = -1
				h.next = t + randf_range(5.0, 7.5)
			return true
	return false

func _hurl_drop(z, h: Dictionary) -> void:
	if int(h.body) >= 0:
		_held.erase(int(h.body))
		st_fx.rpc("drop", z.position, Vector3.ZERO, int(z.key), int(h.body))
	elif str(h.ph) in ["stone", "wind"]:
		st_fx.rpc("drop", z.position, Vector3.ZERO, int(z.key), -1)
	h.ph = ""
	h.body = -1

## A body lying within H_PICK of `at` that may be thrown (not a giant's, not one held already), nearest first.
func _corpse_near(at: Vector3):
	var best = null
	var bd := H_PICK
	for c in sv.corpses:
		if not is_instance_valid(c) or _held.has(int(c.key)) or c.has_meta("no_ragdoll") or c.has_meta("sv_boss"): continue
		if (c.bodies as Dictionary).size() < 6: continue
		var w: Vector3 = c.where()
		var dd := w.distance_to(at)
		if dd < bd and absf(w.y - at.y) < 1.5:
			bd = dd
			best = c
	return best

func _corpse_by(key: int):
	for c in sv.corpses:
		if is_instance_valid(c) and int(c.key) == key: return c
	return null

func _hands(z) -> Vector3:
	var sk: Skeleton3D = z.skeleton
	if sk != null:
		var l := sk.find_bone("hand.L")
		var r := sk.find_bone("hand.R")
		if l >= 0 and r >= 0:
			return sk.global_transform * ((sk.get_bone_global_pose(l).origin + sk.get_bone_global_pose(r).origin) * .5)
	return z.global_position + Vector3.UP * 2.3 * H_SCALE

## The throw: worked out here (where it comes down and when: the arc tested against what is built and the ground),
## drawn on every peer from the same start, the blow dealt here when it lands.
func _throw(z, h: Dictionary, target: Vector3) -> void:
	var from: Vector3 = z.position + Vector3.UP * 2.45 * H_SCALE - z.global_basis.z * .25
	var to: Vector3 = target + Vector3(randf_range(-1.1, 1.1), 0, randf_range(-1.1, 1.1))
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	var secs := clampf(flat / 12.5, .85, 2.3)
	var v0 := (to - from) / secs + Vector3.UP * .5 * _g * secs
	# Along the arc: the first thing it meets.
	var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
	var land := to
	var land_t := secs
	var steps := 14
	var prev := from
	for i in range(1, steps + 2):
		var tt := secs * float(i) / float(steps)
		var p := from + v0 * tt + Vector3.DOWN * .5 * _g * tt * tt
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(prev, p, 2))
		if not hit.is_empty():
			land = hit.position
			land_t = maxf(tt - secs / float(steps) * (1.0 - prev.distance_to(land) / maxf(prev.distance_to(p), .001)), .2)
			break
		prev = p
	var body := int(h.body)
	if body >= 0: _held.erase(body)
	st_fx.rpc("hurl", from, v0, int(z.key), body, land_t)
	sv.threat = 3.0
	var big := body >= 0
	get_tree().create_timer(land_t, false).timeout.connect(func() -> void:
		if not is_inside_tree(): return
		for m: int in session.team:
			var q: Dictionary = session.team[m]
			if int(q.hp) > 0 and ((q.pos as Vector3) + Vector3.UP * .8).distance_to(land) < (2.4 if big else 1.9): sv._hurt(m, H_BODY_HIT if big else H_STONE_HIT, from)
		var best := -1
		var bd := 2.0
		for pid in sv.structures.pieces.keys():
			var pc: Dictionary = sv.structures.pieces[pid]
			var sp: Vector3 = sv.structures.strike_spot(pid, land)
			var dd := Vector3(sp.x, clampf(land.y, sp.y - .2, sp.y + BuildScript.H), sp.z).distance_to(land)
			if dd < bd:
				bd = dd
				best = int(pid)
		if best >= 0:
			sv.damage_piece(best, H_BODY_WALL if big else H_STONE_WALL, from, true)
			sv.siege.wall_hits += 1)

# ---------------------------------------------------------------- what every game sees

## (host -> every game) "screech"/"voice": a Flyer's cry and its talk (`b` which take); "rake": a Flyer into a piece;
## "shriek": a Shade lit; "stone_in": a Hurler's hand into his sack; "lift": a body taken up (`b` its key);
## "hurl": it goes (`at` from, `dir` its speed, `b` the body or -1 a stone, `secs` when it lands); "drop": let go.
## (Reliable: few and far between, and a throw or a lift missed would leave a body where it is not.)
@rpc("authority", "call_local", "reliable")
func st_fx(what: String, at: Vector3, dir: Vector3, a: int, b: int, secs := 0.0) -> void:
	if not is_inside_tree(): return
	var z = sv.enemies.get(a)
	var fx := InteriorGunFx.of(session.main)
	match what:
		"screech":
			if z == null or z.dead: return
			var cry: AudioStreamPlayer3D = z.get_meta("f_cry", null)
			if cry == null: return
			var deep := .6 if z.has_meta("sv_bflyer") else 1.0
			cry.stream = _snd("flyer_screech_%d.ogg" % (1 + b % 3))
			cry.pitch_scale = randf_range(.92, 1.08) * deep
			cry.volume_db = 6.0
			cry.play()
			var whoosh: AudioStreamPlayer3D = z.get_meta("f_beat", null)
			if whoosh != null:
				whoosh.stream = _snd("flyer_dive.ogg")
				whoosh.set_meta("what", "rush")
				whoosh.volume_db = 0.0
				whoosh.pitch_scale = deep
				whoosh.play()
		"voice":
			if z == null or z.dead: return
			var cry2: AudioStreamPlayer3D = z.get_meta("f_cry", null)
			if cry2 == null or cry2.playing: return
			cry2.stream = _snd("flyer_voice_%d.ogg" % (1 + b % 4))
			cry2.pitch_scale = randf_range(.85, 1.1) * (.6 if z.has_meta("sv_bflyer") else 1.0)
			cry2.volume_db = -2.0
			cry2.play()
		"ss_warn":
			# 0.96: the Boss Flyer's warning: its scream, and its line (`at` to `dir`) whipped up off the ground.
			if z == null or z.dead: return
			z.set_meta("ss_warn", now() + secs)
			var cry3: AudioStreamPlayer3D = z.get_meta("f_cry", null)
			if cry3 != null:
				cry3.stream = _snd("boss_screech_%d.ogg" % (1 + randi() % 2))
				cry3.pitch_scale = randf_range(.96, 1.04)
				cry3.volume_db = 10.0
				cry3.play()
			_ss_lines.append({"a": at, "b": dir, "t0": _ft, "warn": secs, "next": 0.0, "gust": false})
		"ss_go":
			# Off its perch and down its line: the air tearing past it.
			if z == null or z.dead: return
			z.remove_meta("ss_warn")
			var rush: AudioStreamPlayer3D = z.get_meta("f_beat", null)
			if rush != null:
				rush.stream = _snd("boss_rush.ogg")
				rush.set_meta("what", "rush")
				rush.volume_db = 6.0
				rush.pitch_scale = randf_range(.95, 1.05)
				rush.play()
		"ss_hit":
			# Someone in its line: the blow (their own game throws them and shakes their view).
			if fx != null:
				fx.impact(at, -dir, "flesh", 1.4)
				fx.sound("res://assets/audio/zombies/claw_hit.ogg", at, 4.0, 8.0, 70.0, randf_range(.7, .8))
				fx.sound("hit_dirt_%d" % (1 + randi() % 4), at, 0.0, 6.0, 50.0, randf_range(.6, .7))
			if b == session.local_id() and session.main.player.has_method("jolt"): session.main.player.jolt(.03)
		"dodge":
			# Thrown aside on one hard beat.
			if z == null or z.dead: return
			var snap: AudioStreamPlayer3D = z.get_meta("f_beat", null)
			if snap != null and not (snap.playing and str(snap.get_meta("what", "")) == "rush"):
				snap.stream = _snd("flyer_flap_%d.ogg" % (1 + randi() % 3))
				snap.set_meta("what", "flap")
				snap.pitch_scale = randf_range(.5, .58)
				snap.volume_db = 5.0
				snap.play()
		"rake":
			if fx != null:
				fx.impact(at, -dir, "wood", 1.3)
				fx.sound("res://assets/audio/zombies/claw_hit.ogg", at, -2.0, 6.0, 60.0, randf_range(.8, .95))
		"shriek":
			if z == null or z.dead: return
			z.sound(load(SND + "shade_shriek_%d.ogg" % (1 + b % 2)), 2.0)
			z.voice.unit_size = 7.0
			z.voice.max_distance = 80.0
		"stone_in":
			if z == null: return
			var st: Node3D = z.get_meta("h_stone", null)
			if st != null: st.visible = true
			z.sound(load(SND + "hurler_heave_%d.ogg" % (1 + randi() % 2)), -2.0)
		"lift":
			if z == null: return
			if _corpse_by(b) != null: _held[b] = a
			z.sound(load(SND + "hurler_heave_%d.ogg" % (1 + randi() % 2)), -1.0)
		"drop":
			if b >= 0:
				_held.erase(b)
			elif z != null and z.has_meta("h_stone"):
				(z.get_meta("h_stone") as Node3D).visible = false
		"hurl":
			if z != null: z.sound(load(SND + "hurler_throw.ogg"), 0.0)
			if b >= 0 and _corpse_by(b) != null:
				_held.erase(b)
				_let_fly(_corpse_by(b), at, dir)
				get_tree().create_timer(secs, false).timeout.connect(_landed.bind(at + dir * secs + Vector3.DOWN * .5 * _g * secs * secs, true))
			else:
				if z != null and z.has_meta("h_stone"): (z.get_meta("h_stone") as Node3D).visible = false
				_fly_stone(at, dir, secs)

## (every peer, each frame) A body held is kept at its Hurler's hands.
func _carry_frame() -> void:
	if _held.is_empty(): return
	for key in _held.keys():
		var hk := int(_held[key])
		if hk < 0: continue           # (the host's own note: on its way to it, not held yet)
		var z = sv.enemies.get(hk)
		var c = _corpse_by(int(key))
		if z == null or z.dead or c == null:
			_held.erase(key)
			continue
		var hands := _hands(z)
		var chest := (c.bodies as Dictionary).get("chest") as PhysicalBone3D
		if chest == null:
			for bd in (c.bodies as Dictionary).values():
				chest = bd
				break
		if chest == null: continue
		var off: Vector3 = hands + Vector3.UP * .15 - chest.global_position
		for bd: PhysicalBone3D in (c.bodies as Dictionary).values():
			var xf := bd.global_transform
			xf.origin += off
			PhysicsServer3D.body_set_state(bd.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
			PhysicsServer3D.body_set_state(bd.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			bd.global_transform = xf

## A body let go at `from` with `v0`: every part of it on its way, turning end over end.
func _let_fly(c, from: Vector3, v0: Vector3) -> void:
	var chest := (c.bodies as Dictionary).get("chest") as PhysicalBone3D
	var off := Vector3.ZERO
	if chest != null: off = from - chest.global_position
	var spin := Vector3(randf_range(-4, 4), randf_range(-1, 1), randf_range(-4, 4))
	for bd: PhysicalBone3D in (c.bodies as Dictionary).values():
		var xf := bd.global_transform
		xf.origin += off
		PhysicsServer3D.body_set_state(bd.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
		bd.global_transform = xf
		var rid := bd.get_rid()
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, v0 + spin.cross(xf.origin - from) * .5)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, spin)

func _fly_stone(from: Vector3, v0: Vector3, secs: float) -> void:
	if _stone() == null: return
	var mi := MeshInstance3D.new()
	mi.mesh = _stone_mesh
	mi.material_override = _stone_mat
	mi.scale = Vector3.ONE * .13
	add_child(mi)
	mi.global_position = from
	_stones.append([mi, from, v0, 0.0, secs, false, Vector3(randf_range(-6, 6), randf_range(-2, 2), randf_range(-6, 6))])

func _stones_frame(delta: float) -> void:
	for n in range(_stones.size() - 1, -1, -1):
		var s: Array = _stones[n]
		var mi := s[0] as MeshInstance3D
		if not is_instance_valid(mi):
			_stones.remove_at(n)
			continue
		s[3] = float(s[3]) + delta
		var tt := minf(float(s[3]), float(s[4]))
		if not bool(s[5]):
			mi.global_position = (s[1] as Vector3) + (s[2] as Vector3) * tt + Vector3.DOWN * .5 * _g * tt * tt
			mi.rotation += (s[6] as Vector3) * delta
			if float(s[3]) >= float(s[4]):
				s[5] = true
				_landed(mi.global_position, false)
		elif float(s[3]) > float(s[4]) + 14.0:
			mi.queue_free()
			_stones.remove_at(n)

func _landed(at: Vector3, big: bool) -> void:
	var fx := InteriorGunFx.of(session.main)
	if fx == null: return
	fx.impact(at + Vector3.UP * .05, Vector3.UP, "dirt", 1.6 if big else 1.1, false)
	if big: fx.sound("res://assets/audio/zombies/thud_%d.ogg" % (1 + randi() % 3), at, 2.0, 6.0, 60.0, randf_range(.85, 1.0))
	fx.sound("hit_dirt_%d" % (1 + randi() % 4), at, 0.0 if big else -3.0, 6.0, 60.0, randf_range(.7, .9))
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_to(at) < 6.0 and session.main.player.has_method("jolt"): session.main.player.jolt(.035)

## (survive.gd `_warm_view`) Their looks drawn once behind the loading screen.
func warm(root: Node3D, at: Vector3) -> void:
	var w := _wings().instantiate() as Node3D
	root.add_child(w)
	w.global_position = at
	if _stone() != null:
		var mi := MeshInstance3D.new()
		mi.mesh = _stone_mesh
		mi.material_override = _stone_mat
		root.add_child(mi)
		mi.global_position = at + Vector3(1.0, 0, 0)
	var sack := MeshInstance3D.new()
	sack.mesh = SphereMesh.new()
	sack.material_override = _sack_mat
	root.add_child(sack)
	sack.global_position = at + Vector3(1.6, 0, 0)
