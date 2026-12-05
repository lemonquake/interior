extends RefCounted
## Survive the Night (0.86): the infected that are more than the usual ones. Every peer dresses a figure the same way
## from its kind alone (the snapshot carries the kind: `net_kind`), so a client draws a Titan as a Titan.
##
## - Armored (from the boss waves, every sixth night): one of the town's people in the riot gear the squad can wear
##   (helmet, chest armour, pauldrons, leg guards, boots: assets/characters/gear), 500 health, the gear taking most of
##   a round (ARMOUR by where it lands); nothing under the gear comes off while it stands.
## - Jumper (from night four): quick, and it covers ground in bounds: it leaps at a survivor from a few metres off and
##   over a lone wall without stopping to climb it.
## - Titan (night ten, two on night twenty...): one of the maintenance men grown four times over, a spiked club in its
##   right hand; slow, its clips at a third of their pace, a blow every few seconds that takes 75; 1000 health; it
##   breaks walls in a few blows.
## - Doctor Lucky (night nine, and every ninth after): the hospital's Doctor Lucky (lucky_body.gd) as one of the wave:
##   his run, his leaps and his claws, no hospital fight round him.
##
## A kind is the infected's own model number (mission.gd INFECTED) plus VARIANT * the variant; Doctor Lucky keeps
## mission.LUCKY_KIND.

const VARIANT := 1000
const ARMORED := 1
const JUMPER := 2
const TITAN := 3

const ARMOR_GEAR := ["helmet_riot", "armor_riot_chest", "pauldron_riot", "legguard_riot"]
## What is left of a round by where it lands on an armored one.
const ARMOUR := {"head": .4, "chest": .45, "spine": .45, "hips": .55, "upper_arm.L": .6, "upper_arm.R": .6,
	"thigh.L": .7, "thigh.R": .7, "shin.L": .55, "shin.R": .55}
const ARMORED_HP := 500.0
const TITAN_SCALE := 4.0
const TITAN_HP := 1000.0
const TITAN_HIT := 75
const TITAN_RATE := .34
const LUCKY_HP := 1600.0
const LUCKY_MAP := {"walk_hurt": "lucky_run", "run_hurt": "lucky_run", "idle_hurt": "lucky_idle", "idle": "lucky_idle",
	"launch": "lucky_leap", "hit_front": "lucky_hit", "hit_back": "lucky_hit", "stagger_heavy": "lucky_hit",
	"stagger_small": "lucky_hit", "knockdown": "lucky_hit", "getup": "lucky_land", "alert": "lucky_scream",
	"wall_impact": "lucky_swipe", "dual_heavy": "lucky_double", "dual_1": "lucky_idle", "dual_2": "lucky_idle",
	"dual_3": "lucky_idle"}
const LUCKY_ATTACKS := ["lucky_swipe", "lucky_backhand", "lucky_lunge", "lucky_double"]

static func encode(base: int, variant: int) -> int: return base + VARIANT * variant
static func base_of(kind: int) -> int: return kind % VARIANT if kind >= VARIANT else kind
static func variant_of(kind: int) -> int: return kind / VARIANT if kind >= VARIANT else 0

static func label(z) -> String:
	if z == null or not is_instance_valid(z): return ""
	if z.has_meta("sv_titan"): return "Titan"
	if z.has_meta("sv_lucky"): return "Doctor Lucky"
	if z.has_meta("sv_armor"): return "Armored"
	if z.has_meta("sv_x"): return {4: "Spitter", 5: "Screamer", 6: "Bloater"}.get(int(z.get_meta("sv_x")), "")
	if z.has_meta("sv_st"): return str(load("res://scripts/coop/survive/stalkers.gd").NAMES.get(int(z.get_meta("sv_st")), ""))
	if z.has_meta("sv_hunt"): return str(load("res://scripts/coop/survive/hunters.gd").NAMES.get(int(z.get_meta("sv_hunt")), ""))
	if z.has_meta("sv_jump"): return "Jumper"
	return ""

## Every peer: the figure made from `kind` dressed as its variant. `host`: health and pace are the host's to set.
static func dress(z, kind: int, mission) -> void:
	# (0.98: its look changes and gear hangs on its bones: drawn whole.)
	z._crowd_leave("look")
	var variant := variant_of(kind)
	z.set_meta("kind", base_of(kind))
	if kind != base_of(kind): z.set_meta("net_kind", kind)
	if kind == mission.LUCKY_KIND:
		_lucky(z, mission)
		return
	match variant:
		ARMORED: _armored(z)
		JUMPER: _jumper(z)
		TITAN: _titan(z, mission)
		4, 5, 6: load("res://scripts/coop/survive/extras.gd").dress(z, variant)
		7, 8, 9, 10, 11:
			# 0.93 (hunters.gd).
			if mission.get("hunters") != null: mission.hunters.dress(z, variant)
		12, 13, 14, 15:
			# 0.95 (stalkers.gd); 0.96 the Boss Flyer (15).
			if mission.get("stalkers") != null: mission.stalkers.dress(z, variant)

## (host) Health and pace by the variant, after mission.gd `spawn` has set the usual ones; `players`: the squad's size.
static func stats(z, kind: int, mission, players: int) -> void:
	if kind == mission.LUCKY_KIND:
		z.hp = LUCKY_HP * (1.0 + .25 * maxi(players - 1, 0))
		z.speed = 5.0
		z.nerve = 1.0
		z.set_meta("leap_wait", 2.0)
		return
	match variant_of(kind):
		ARMORED:
			z.hp = ARMORED_HP
			z.speed = randf_range(1.7, 2.3)
			z.nerve = 1.0
		JUMPER:
			z.speed = randf_range(3.5, 4.3)
			z.hp = 80.0
			z.set_meta("leap_wait", randf_range(1.0, 2.5))
		4, 5, 6: load("res://scripts/coop/survive/extras.gd").stats(z, variant_of(kind))
		7, 8, 9, 10, 11: load("res://scripts/coop/survive/hunters.gd").stats(z, variant_of(kind))
		12, 13, 14, 15: load("res://scripts/coop/survive/stalkers.gd").stats(z, variant_of(kind))
		TITAN:
			z.hp = TITAN_HP
			z.speed = 1.55
			z.nerve = 1.0

static func _armored(z) -> void:
	z.set_meta("sv_armor", true)
	z.apply_gear(ARMOR_GEAR, false)

static func _jumper(z) -> void:
	z.set_meta("sv_jump", true)

static func _lucky(z, mission) -> void:
	z.set_meta("sv_lucky", true)
	z.set_meta("sv_boss", true)
	z.set_meta("never_prune", true)
	# (Not the hospital's fight: the wave's rules, his own clips for theirs.)
	if z.has_meta("boss"): z.remove_meta("boss")
	z.fight = null
	z.clip_map = LUCKY_MAP.duplicate()
	z.attacks = LUCKY_ATTACKS
	z.menace = ["lucky_idle"]
	z.reach = 1.75
	z.attack_gap = 1.3

static func _titan(z, mission) -> void:
	z.set_meta("sv_titan", true)
	z.set_meta("sv_boss", true)
	z.set_meta("never_prune", true)
	var model: Node3D = null
	for c in z.get_children():
		if c is Node3D and not c is CollisionShape3D and c.find_child("Skeleton3D", true, false) != null:
			model = c
			break
	if model != null: model.scale = Vector3.ONE * TITAN_SCALE
	for c in z.get_children():
		if c is CollisionShape3D:
			var capsule := CapsuleShape3D.new()
			capsule.radius = .75
			capsule.height = 6.0
			(c as CollisionShape3D).shape = capsule
			(c as CollisionShape3D).position.y = 3.0
			break
	z.floor_snap_length = .8
	z.sway = .03
	z.anim_rate = TITAN_RATE
	if z.clips != null: z.clips.speed_scale = TITAN_RATE
	z.attacks = ["dual_heavy", "boss_sweep", "atk_overhead"]
	z.menace = ["dual_heavy"]
	z.reach = 3.6
	z.attack_gap = 5.2
	z.voice.pitch_scale = .55
	z.voice.unit_size = 14.0
	z.voice.max_distance = 110.0
	z.voice.volume_db = 4.0
	# Its hit boxes: where its bones are drawn (the bodies follow them) but a man's size unless made bigger (a body
	# keeps no scale of its own).
	for body in (z.bodies as Dictionary).values():
		(body as PhysicalBone3D).mass *= 6.0
		for c in (body as Node).get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
				var cap := ((c as CollisionShape3D).shape as CapsuleShape3D).duplicate() as CapsuleShape3D
				cap.radius *= TITAN_SCALE
				cap.height *= TITAN_SCALE
				(c as CollisionShape3D).shape = cap
	z.set_meta("no_ragdoll", true)
	_club(z)

## The Titan's club: a length of hardwood, thicker toward the head, nails driven through it and bent, a wire round the
## grip. Made in the skeleton's own size (the figure's scale makes it four times that).
static func _club(z) -> void:
	var sk: Skeleton3D = z.skeleton
	if sk == null or sk.find_bone("hand.R") < 0: return
	var hold := BoneAttachment3D.new()
	hold.name = "Club"
	hold.bone_name = "hand.R"
	sk.add_child(hold)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(.34, .23, .15)
	wood.roughness = .85
	var bark := "res://assets/outdoor/textures/dark_wooden_planks/albedo.jpg"
	if ResourceLoader.exists(bark):
		wood.albedo_texture = load(bark)
		wood.albedo_color = Color(.8, .68, .58)
		wood.uv1_triplanar = true
		wood.uv1_scale = Vector3.ONE * 2.4
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(.33, .3, .27)
	iron.metallic = .85
	iron.roughness = .45
	var rust := StandardMaterial3D.new()
	rust.albedo_color = Color(.36, .16, .08)
	rust.metallic = .4
	rust.roughness = .8
	var club := Node3D.new()
	hold.add_child(club)
	# (The hand bone runs along +Y; the club is held across the fist, its head toward the knuckles' side.)
	club.transform = Transform3D(Basis(Vector3.BACK, -PI * .5), Vector3(-.02, .075, .0))
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = .085
	cyl.bottom_radius = .045
	cyl.height = .95
	cyl.radial_segments = 10
	cyl.rings = 2
	shaft.mesh = cyl
	shaft.material_override = wood
	shaft.position = Vector3(0, .36, 0)
	club.add_child(shaft)
	var cap := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = .088
	sph.height = .12
	sph.radial_segments = 10
	sph.rings = 4
	cap.mesh = sph
	cap.material_override = wood
	cap.position = Vector3(0, .835, 0)
	club.add_child(cap)
	var wrap := MeshInstance3D.new()
	var wcyl := CylinderMesh.new()
	wcyl.top_radius = .052
	wcyl.bottom_radius = .05
	wcyl.height = .16
	wcyl.radial_segments = 8
	wcyl.rings = 1
	wrap.mesh = wcyl
	wrap.material_override = rust
	wrap.position = Vector3(0, -.04, 0)
	club.add_child(wrap)
	# The nails: through the head in rings, some bent.
	var nail := CylinderMesh.new()
	nail.top_radius = .0
	nail.bottom_radius = .009
	nail.height = .11
	nail.radial_segments = 5
	nail.rings = 1
	var r := RandomNumberGenerator.new()
	r.seed = 4471
	for ring in 5:
		var y := .5 + ring * .075
		var rad := lerpf(.068, .085, float(ring) / 4.0)
		for k in 7:
			var a := TAU * (float(k) + (.5 if ring % 2 == 1 else 0.0)) / 7.0 + r.randf_range(-.15, .15)
			var out := Vector3(cos(a), 0, sin(a))
			var n := MeshInstance3D.new()
			n.mesh = nail
			n.material_override = iron if r.randf() < .7 else rust
			var tilt := r.randf_range(-.25, .25)
			var b := Basis.looking_at(out, Vector3.UP).rotated(out.cross(Vector3.UP).normalized(), tilt) * Basis(Vector3.RIGHT, -PI * .5)
			n.transform = Transform3D(b, Vector3(0, y, 0) + out * (rad + .045))
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			club.add_child(n)
	z._meshes.append(shaft)
	z._meshes.append(cap)
