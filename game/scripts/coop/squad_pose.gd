extends SkeletonModifier3D
## How the squad looks to each other with a gun in their hands (players and the squad AI, every peer).
##
## 0.75 began it (owner, 2026-11-28: "animate the players when they are shooting ... no reload animations and no hit
## animations"). 0.84 rebuilt it (owner, 2026-11-30: "the current animations are way way way too off ... research
## deeply about gun holding poses and gun firing animations where the holder has animations on gun recoil and
## impact ... all guns and all types of guns have different poses and animations"): every weapon is held as its
## kind is held (scripts/coop/gun_holds.gd: fifteen families from the Glock to the .50 bolt gun, from the research
## in docs/v84/handoff.md), and the squad sees the gun each one really carries.
##
## Built the way the research says third-person shooters build it: the gun is placed first, where the body puts it,
## and both hands are pinned to it after (two-bone IK in skeleton space); the legs keep the town rig's clips while
## moving and take a stance when the gun is up and they stand still.
##   - THE GUN: a long gun's butt in the shoulder pocket (under the collarbone, inside the shoulder), the bore along
##     the look; aiming down the sights the head comes down and over onto the stock (a small solve puts the right eye
##     on the sight line, the butt sliding a little in the pocket for the rest), the right shoulder shrugged up, the
##     chest bladed. A handgun out in both hands at eye height (modern isosceles; the revolver and the .50 in the
##     Weaver, bladed, support elbow down); a stockless SMG pushed out the same way. At the ready: the long gun's
##     butt still in the shoulder, the muzzle 40-50 degrees down and in; the handgun at the low ready, arms out and
##     down; running, the long gun across the chest and the handgun in at the chest, muzzle down.
##   - THE LEGS: standing still with the gun up, the family's stance (feet shoulder width, support foot forward,
##     knees soft, hips down, turned with the blade); crouched and still, a kneel (right knee down, left shin upright)
##     with a long gun up, a deep squat otherwise.
##   - FIRE: a spring per shot through the gun (muzzle rise about the shoulder, or the wrist for a handgun; the gun
##     driven back), the chest rocked back and the right shoulder pushed, the head with the stock; the first shot of a
##     burst the hardest, the climb of a long burst fought down; scaled by the weapon's own kick. Muzzle flash at its
##     muzzle, cases out of its port (figure.gd).
##   - WORKING IT: the pump's stroke (support hand back and home), the bolt (the right hand off the grip: up, back,
##     forward, down, back to the grip, the cheek kept on the stock), the lever, timed to the owner's own (act[13]).
##   - RELOAD: keyed to the owner's own reload (scripts/gun.gd): magazine guns (the support hand to the magazine,
##     the old one dropped, a fresh one from the vest, seated, the charging handle where that gun has it: rear, right,
##     left-forward, top; the bullpups' behind the grip, the P90's on top), handguns (the slide racked), the revolver
##     (cylinder out, muzzle up, the empties out, muzzle down, the speedloader, closed), shells into the port one at a
##     time, the double gun broken open; the head down at the work.
##   - HIT: a spring kick from where the blow came (the attacker's side: team[id].hit), the chest twisted and
##     pushed, the head snapped, the gun knocked off line, a stagger in the hips; heavier blows more.
##   - VAULT / CLIMB / ROLL / HANG (0.75, 0.79): the whole body, below, the gun slung on the back while both hands
##     are needed.
##
## Skeleton space (the town rig): forward +Z, left +X, up +Y; every arm and leg bone points along its own +Y; a hand's
## palm faces its own -Z. A gun's hold frame (`kit`): x left, y up, z along the bore, its origin the middle of the
## grip.

const Holds := preload("res://scripts/coop/gun_holds.gd")

const AIM_HOLD := 1.1            # s the gun stays up after the last shot
const RIFLE_RELOAD := [.62, 1.45, 1.85, 1.9, 2.4]
const PISTOL_RELOAD := [.30, .95, 1.27, 1.30, 1.6]
const SHELL_TIME := .58
## The owner's pump and bolt (scripts/gun.gd PUMP, BOLT): fractions of the stroke in seconds.
const PUMP := [.16, .32, .4, .58]
const PUMP_TIME := .66
const PUMP_TRAVEL := .085
const BOLT := [.2, .4, .5, .7, .85]
const BOLT_TIME := .95
const BOLT_TRAVEL := .095
## act (from the owner, through the team table): [flags, reload s, reload length, mantle 0..1, height, time, side,
## across (horizontal m from where the climb starts to where it ends), drop (m the far side's ground lies below the
## near side's)]. Flags:
const F_AIM := 1
const F_RELOAD := 2
const F_MANTLE := 4
const F_OVER := 8
const F_SHELLS := 16
const F_DRAWN := 32
## 0.79: a roll (forward, or backward), a hang from an edge, and a climb / vault that starts from one. act [9] the
## roll 0..1, [10] its length, [11] the hands' way along the edge while hanging; [4] the top over the feet.
const F_ROLL := 64
const F_ROLL_BACK := 128
const F_HANG := 256
const F_FROM_HANG := 512
## 0.84: down the sights (not only up from a shot); a pump / bolt / lever stroke under way. act [12] the weapon in the
## hands (gun_holds.gd index_of, -1 none), [13] the stroke's time (s, -1 none), [14] how fast they move (m/s), [15] the
## attachments on that weapon (gun_holds.gd att_bit, one bit each).
const F_ADS := 1024
const F_CYCLE := 2048
const ACT_SIZE := 16

## The gun hand round a grip, in the hold frame: the fingers forward and down by the grip's angle, the palm to the
## left (against the grip), the thumb up over it. PALM_* is where the middle of the grip sits in the hand's own frame.
const GRIP_ANGLE := .3
const PALM_R := Vector3(.0, .07, -.024)
const PALM_L := Vector3(.0, .056, -.022)
## The shoulder pocket from the right shoulder joint, in the chest's frame: in (toward the neck), up on the shoulder
## (the butt rides high, the shoulder shrugged), out on the front of the chest.
const POCKET := Vector3(.07, .045, .085)
## The right eye from the head bone (the face's measured front: tests/rig_probe.gd).
const EYE_R := Vector3(-.032, .1, .112)
## The neck bone's length (to the head bone), rest.
const NECK_LEN := .12

var fig: Node3D
var rifle := true
var drawn := true
var down := false
var pitch_goal := 0.0
var pitch := 0.0
var w_upper := 0.0
var w_aim := 0.0
var w_ads := 0.0
var w_run := 0.0
var w_stand := 0.0
var w_kneel := 0.0
var w_squat := 0.0
var aim_until := 0.0
var aiming := false
var ads := false
var speed := 0.0
## The weapon in the hands and how it is held (gun_holds.gd spec; the model's points: figure.gun_kit).
var held := ""
var spec := {}
var reload_t := -1.0
var reload_len := 2.4
var _reload_age := 0.0
var shells := false
var cycle_t := -1.0
var _cycle_steps := 0
var mantle_t := -1.0
var mantle := {"over": false, "height": 1.0, "time": .6, "side": 1.0, "across": .6, "drop": 0.0, "hang": false}
var _w_mantle := 0.0
var roll_t := -1.0
var roll_time := .64
var roll_back := false
var _w_roll := 0.0
var hang_on := false
var hang_height := 1.72
var hang_slide := 0.0
var _w_hang := 0.0
var _hang_clock := 0.0
var _w_sling := 0.0
var _last_us := 0
var _clock := 0.0
var _steps := 0
var b := {}
var rest := {}
var _len := {}
var _mag_hidden := false
var _hand_mag: Node3D
var _hand_mag_kind := ""
## Springs (value, velocity) for the recoil: muzzle rise, back, chest rock, yaw, roll; and the hit: chest twist, chest
## pitch, chest roll, head pitch, head yaw, gun yaw, gun dip, hips x, hips z.
var _rc: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _rc_k: Array[float] = [30.0, .55, 30.0, .55, 30.0, .55, 30.0, .55, 30.0, .55]
var _hit: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _hit_k: Array[float] = [15.0, .42, 15.0, .42, 15.0, .42, 15.0, .42, 15.0, .42, 15.0, .42, 15.0, .42, 15.0, .42, 15.0, .42]
## (0.75's names, read by tests and kept: how far into a shot's kick the gun is, and into a hit's flinch, 0..1.)
var recoil: float:
	get: return clampf(absf(_rc[0]) / maxf(float((spec.get("recoil", [.05]) as Array)[0]), .01), 0.0, 1.0)
var flinch: float:
	get: return clampf((absf(_hit[0]) + absf(_hit[2]) + absf(_hit[6])) / .2, 0.0, 1.0)
var _climb := 0.0
var _burst := 0
var _last_kick := -10.0
var _roll_sign := 1.0
## (Measured each pose) how far the support hand and the gun hand ended from where they were sent, in metres; how
## far the right eye is from the sight line when aimed down the sights; where the butt is from the pocket.
var support_err := 0.0
var grip_err := 0.0
var eye_err := 0.0
var butt_err := 0.0
var weld_debug := Vector4.ZERO
## The gun's hold frame as last placed (skeleton space) and the right hand's state (on the grip, or working the gun).
var gun_frame := Transform3D.IDENTITY
var _hand_on_grip := true
## Brass to throw (figure.gd): cases waiting for the port.
var cases_due := 0

func _init(owner_fig: Node3D) -> void:
	fig = owner_fig
	name = "SquadPose"

func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in ["hips", "spine", "chest", "neck", "head", "shoulder.L", "upper_arm.L", "forearm.L", "hand.L", "shoulder.R",
			"upper_arm.R", "forearm.R", "hand.R", "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]:
		b[n] = sk.find_bone(n)
	for n in b:
		if int(b[n]) >= 0:
			rest[n] = sk.get_bone_global_rest(int(b[n]))
	for side in ["L", "R"]:
		_len["ua" + side] = (rest["forearm." + side].origin - rest["upper_arm." + side].origin).length()
		_len["fa" + side] = (rest["hand." + side].origin - rest["forearm." + side].origin).length()
		_len["th" + side] = (rest["shin." + side].origin - rest["thigh." + side].origin).length()
		_len["sh" + side] = (rest["foot." + side].origin - rest["shin." + side].origin).length()

# ---------------------------------------------------------------- the hand frames and the weapon's points

## The gun hand in the hold frame (its wrist, its basis): the grip in the middle of the fist. (Worked out once.)
static var _grip_hand := Transform3D()
static var _grip_hand_made := false
static func grip_hand() -> Transform3D:
	if _grip_hand_made:
		return _grip_hand
	_grip_hand_made = true
	_grip_hand = _make_grip_hand()
	return _grip_hand

static func _make_grip_hand() -> Transform3D:
	var s := sin(GRIP_ANGLE)
	var c := cos(GRIP_ANGLE)
	var basis := Basis(Vector3(0, -c, -s), Vector3(0, -s, c), Vector3(-1, 0, 0))
	return Transform3D(basis, -(basis * PALM_R))

## A hand's basis with the fingers along `fingers` and the palm facing `palm` (both hands: the palm is the bone's -Z).
static func hand_basis(fingers: Vector3, palm: Vector3) -> Basis:
	var y := fingers.normalized()
	var z := -palm.normalized()
	z = (z - y * z.dot(y)).normalized()
	return Basis(y.cross(z), y, z)

static func _rel(n: Node, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c: Node = n
	while c != null and c != root:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t

static var _kits := {}

## Weapon `id`'s points in its hold frame, from its model `node` (scripts/gun.gd's sockets on a long gun; a handgun
## sits on the Glock's frame, forward +Z), and `to_g`: model -> hold frame. Kept per weapon.
static func kit_of(id: String, node: Node3D) -> Dictionary:
	if _kits.has(id):
		return _kits[id]
	var handgun := InteriorArsenal.class_of(id) == "pistol"
	var at := {}
	for key: String in ["grip_r", "grip_l", "muzzle", "eject", "rear_sight", "front_sight", "butt", "bolt_handle"]:
		var s := node.find_child(key, true, false) as Node3D
		if s != null:
			at[key] = _rel(s, node).origin
	var fix: Dictionary = Holds.SOCKETS.get(id, {})
	for key: String in fix:
		at[key] = fix[key]
	var box := AABB()
	var first := true
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null:
			continue
		var bb := _rel(m, node) * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var sp := Holds.spec(id)
	var k := {"handgun": handgun, "length": box.size.z}
	var to_g: Transform3D
	if handgun:
		# (The Glock's frame: its rear sight at (0, .073, -.0625), the grip's middle a fist's height under the slide.)
		var grip := Vector3(0, -.035, -.058)
		to_g = Transform3D(Basis.IDENTITY, -grip)
		var bore: float = (at.muzzle as Vector3).y if at.has("muzzle") else .045
		k.bore = bore - grip.y
		k.muzzle = to_g * (at.muzzle as Vector3) if at.has("muzzle") else to_g * Vector3(0, bore, box.end.z)
		k.sight = to_g * Vector3(0, .0731, -.0625)
		var ps := InteriorGun.sight_spec(id)
		if ps.has("y"):
			k.sight = to_g * Vector3(float(ps.get("x", 0.0)), float(ps.y), -.0625 - float(ps.get("back", 0.0)))
		k.front = to_g * Vector3(0, .0731, .1014)
		k.support = Vector3(.031, -.016, .006)
		k.eject = to_g * Vector3(-.014, bore + .012, .0)
		k.mag = Vector3(0, -.075, -.012)
		k.mag_body = Vector3(0, -.02, -.006)
		k.charge = to_g * Vector3(0, .062, -.085)
		k.cylinder = to_g * Vector3(0, bore - .01, .0)
		k.butt = Vector3(0, 0, -.1)
	else:
		var grip: Vector3 = at.get("grip_r", Vector3(0, -.11, .027))
		to_g = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -grip)
		var bore := -grip.y
		k.bore = bore
		k.muzzle = to_g * (at.muzzle as Vector3) if at.has("muzzle") else to_g * Vector3(0, 0, box.position.z)
		k.butt = to_g * (at.butt as Vector3) if at.has("butt") else to_g * Vector3(0, -.04, box.end.z)
		k.sight = to_g * (at.rear_sight as Vector3) if at.has("rear_sight") else Vector3(0, bore + .06, -.04)
		# (The line the owner's own eye comes down to: tests/sight_measure.gd and the hand settings, as scripts/gun.gd
		# reads it; a scoped weapon keeps its scope's.)
		var ss := InteriorGun.sight_spec(id)
		if ss.has("y") and not bool(InteriorArsenal.stats(id).get("scope", InteriorArsenal.class_of(id) == "sniper" and InteriorArsenal.is_stock(id))):
			var rz: float = (at.rear_sight as Vector3).z if at.has("rear_sight") else -.02
			k.sight = to_g * Vector3(float(ss.get("x", 0.0)), float(ss.y), rz)
		k.front = to_g * (at.front_sight as Vector3) if at.has("front_sight") else Vector3(0, bore + .06, .3)
		# The support palm under the handguard (or the pump), a hand's thickness below where the socket marks it.
		var guard: Vector3 = to_g * (at.grip_l as Vector3) if at.has("grip_l") else Vector3(0, bore - .03, .25)
		k.support = guard + Vector3(0, -.03, float(sp.get("reach", 0.0)))
		k.eject = to_g * (at.eject as Vector3) if at.has("eject") else Vector3(-.03, bore, .08)
		# The magazine where the hand takes it: ahead of the grip, behind it in a bullpup, on top in the P90.
		if bool(sp.top_mag):
			k.mag = Vector3(0, bore + .05, -.04)
		elif bool(sp.mag_in_grip):
			k.mag = Vector3(0, -.09, -.004)
		elif bool(sp.bullpup):
			k.mag = Vector3(0, -.035, -.14)
		else:
			k.mag = Vector3(0, -.04, .12)
		k.mag_body = (k.mag as Vector3) + Vector3(0, .05, 0)
		# The charging handle as that gun has it.
		match str(sp.charge):
			"right": k.charge = Vector3(-.045, bore - .005, .1)
			"left": k.charge = Vector3(.045, bore + .015, .24)
			"top": k.charge = Vector3(0, bore + .045, .06)
			_: k.charge = Vector3(0, bore + .03, -.1)
		k.bolt = to_g * (at.bolt_handle as Vector3) if at.has("bolt_handle") else Vector3(-.055, bore - .03, .0)
		k.port = Vector3(0, bore - .075, .09)
		k.breech = Vector3(0, bore + .01, .04)
	k.to_g = to_g
	# The parts that move or come out, where the model has them as their own meshes.
	k.parts = {}
	for want: Array in [["mag_node", ["ar15_magazine", "sn_magazine", "magazine_7", "magazine"]], ["forend", ["sg_forend"]], ["bolt_node", ["sn_bolt"]],
			["slide", ["slide"]]]:
		for nm: String in want[1]:
			var hit := node.find_child(nm, true, false) as Node3D
			if hit == null:
				for n: Node in node.find_children("*" + nm + "*", "Node3D", true, false):
					if n is MeshInstance3D or not n.find_children("*", "MeshInstance3D", true, false).is_empty():
						hit = n as Node3D
						break
			if hit != null and (hit is MeshInstance3D or not hit.find_children("*", "MeshInstance3D", true, false).is_empty()):
				(k.parts as Dictionary)[want[0]] = node.get_path_to(hit)
				break
	_kits[id] = k
	return k

## The kit with attachments on (`placed`: attachment id -> its transform on the model): an optic's glass is what the
## eye comes down to, a muzzle device moves the muzzle out (a suppressor dims the flash), a foregrip takes the support
## hand.
static func kit_with(base: Dictionary, placed: Dictionary) -> Dictionary:
	var k := base.duplicate()
	var to_g: Transform3D = k.to_g
	for att: String in placed:
		var t: Transform3D = placed[att]
		match att:
			"red_dot", "holo", "scope_4x":
				var eye: Vector3 = to_g * (t * Vector3(0, float(InteriorGun.OPTIC_EYE.get(att, .031)), 0))
				k.sight = Vector3(0, eye.y, (k.sight as Vector3).z)
			"suppressor":
				k.muzzle = (k.muzzle as Vector3) + Vector3(0, 0, .15 if bool(k.handgun) else .17)
				k.quiet = true
			"compensator", "muzzle_brake", "choke":
				k.muzzle = (k.muzzle as Vector3) + Vector3(0, 0, .05)
			"grip_vertical", "grip_angled":
				var at: Vector3 = to_g * t.origin
				k.support = at + (Vector3(0, -.055, -.005) if att == "grip_vertical" else Vector3(0, -.028, .02))
				k.fore_grip = att
	return k

# ---------------------------------------------------------------- what the owner is doing

## From session.update_avatars every frame: the owner's act (see the flags above), the gun, where they look.
func set_act(act: PackedFloat32Array, is_rifle: bool, look_pitch: float, is_down: bool) -> void:
	rifle = is_rifle
	down = is_down
	pitch_goal = clampf(look_pitch, -1.2, 1.2)
	if act.size() < 9:
		return
	var flags := int(act[0])
	drawn = flags & F_DRAWN != 0
	aiming = flags & F_AIM != 0
	ads = flags & F_ADS != 0 if act.size() >= ACT_SIZE else aiming
	if flags & F_RELOAD != 0:
		var t := float(act[1])
		shells = flags & F_SHELLS != 0
		reload_len = maxf(.3, float(act[2])) if float(act[2]) > 0.0 else (SHELL_TIME if shells else reload_len)
		# (Caught up to the owner's clock when it drifts; a fresh reload starts where theirs is.)
		if shells:
			if reload_t < 0.0:
				_steps = 0
				_reload_age = 0.0
				reload_t = t
			elif absf(fmod(reload_t, reload_len) - t) > .2 and absf(fmod(reload_t, reload_len) - t) < reload_len - .2:
				reload_t = floor(reload_t / reload_len) * reload_len + t
		elif reload_t < 0.0 or absf(reload_t - t) > .25:
			if reload_t < 0.0:
				_steps = 0
				_reload_age = 0.0
			reload_t = t
	elif reload_t >= 0.0 and not shells and reload_t < reload_len - .05:
		# Finished (or cancelled) there: run out the last of it here.
		reload_t = maxf(reload_t, reload_len - .3)
	elif shells:
		reload_t = -1.0
		shells = false
	if flags & F_MANTLE != 0:
		var t := float(act[3])
		mantle = {"over": flags & F_OVER != 0, "height": float(act[4]), "time": maxf(.2, float(act[5])), "side": float(act[6]), "across": float(act[7]), "drop": float(act[8]),
			"hang": flags & F_FROM_HANG != 0}
		if mantle_t < 0.0 or absf(mantle_t - t) > .2:
			# (Straight on from the hang's own pose: no blend through the clip under it.)
			if mantle_t < 0.0 and bool(mantle.get("hang", false)) and _w_hang > .5:
				_w_mantle = 1.0
			mantle_t = t
	elif mantle_t >= 0.0 and mantle_t < .9:
		mantle_t = maxf(mantle_t, .9)
	hang_on = false
	if act.size() >= 12:
		if flags & F_ROLL != 0:
			var rt := float(act[9])
			roll_time = maxf(.2, float(act[10]))
			roll_back = flags & F_ROLL_BACK != 0
			if roll_t < 0.0 or absf(roll_t - rt) > .2:
				roll_t = rt
		elif roll_t >= 0.0 and roll_t < .9:
			roll_t = maxf(roll_t, .9)
		if flags & F_HANG != 0 and flags & F_MANTLE == 0:
			hang_on = true
			hang_height = clampf(float(act[4]), 1.1, 2.3)
			hang_slide = clampf(float(act[11]), -1.0, 1.0)
	if act.size() >= ACT_SIZE:
		speed = maxf(0.0, float(act[14]))
		var ct := float(act[13])
		if flags & F_CYCLE != 0 and ct >= 0.0:
			if cycle_t < 0.0 or absf(cycle_t - ct) > .15:
				if cycle_t < 0.0:
					_cycle_steps = 0
				cycle_t = ct
		elif cycle_t >= 0.0 and cycle_t < _cycle_len() - .12:
			cycle_t = maxf(cycle_t, _cycle_len() - .12)
	else:
		var v: Vector3 = fig.get("_seen_velocity") if fig.get("_seen_velocity") != null else Vector3.ZERO
		speed = Vector2(v.x, v.z).length()

## Another gun in the hands (figure.carry_weapon): its family's figures; the magazine copy made from the last one
## goes.
func gun_changed(id := "") -> void:
	if _hand_mag != null:
		_hand_mag.get_parent().queue_free()
		_hand_mag = null
		_hand_mag_kind = ""
	reload_t = -1.0
	cycle_t = -1.0
	if id != "":
		held = id
		spec = Holds.spec(id)
		rifle = not bool(spec.handgun)

func _cycle_len() -> float:
	return BOLT_TIME if str(spec.get("action", "")) == "bolt" else PUMP_TIME

## A shot (the owner's shot count went up): the recoil springs kicked, by the family and the weapon's own kick.
func kick() -> void:
	aim_until = _clock + AIM_HOLD
	if spec.is_empty():
		return
	var r: Array = spec.recoil
	var k := float(spec.kick)
	# The first of a burst the hardest; a long burst climbs, fought down (decays while the trigger rests).
	var first := _clock - _last_kick > maxf(.25, float(spec.interval) * 2.5)
	_burst = 0 if first else _burst + 1
	_last_kick = _clock
	var hard := 1.25 if first else (.8 if _burst > 2 else 1.0)
	# (Held to the family's range: a heavy weapon's own kick moves it within that, never off the chart.)
	var rise := minf(float(r[0]) * k * hard * randf_range(.85, 1.15), float(r[0]) * 1.3)
	_roll_sign = -_roll_sign
	_spring_kick(_rc, _rc_k, 0, rise, float(r[3]), float(r[4]))
	_spring_kick(_rc, _rc_k, 1, minf(float(r[1]) * k * hard * randf_range(.9, 1.1), float(r[1]) * 1.3), float(r[3]), float(r[4]))
	_spring_kick(_rc, _rc_k, 2, minf(float(r[2]) * k * hard, float(r[2]) * 1.3), float(r[3]) * .8, float(r[4]))
	_spring_kick(_rc, _rc_k, 3, rise * .28 * randf_range(-1.0, 1.0), float(r[3]), float(r[4]))
	_spring_kick(_rc, _rc_k, 4, rise * .3 * _roll_sign, float(r[3]), float(r[4]))
	_climb = minf(_climb + float(r[5]) * k, .1)
	var action := str(spec.action)
	if action == "" and str(spec.reload) != "break" and str(spec.reload) != "revolver":
		cases_due += 1

## Hurt (the owner's health went down): `side` -1..1 which way they reel (+1 to their left), `back` 1 struck from the
## front, -1 from behind; `amount` the health lost (a zombie's blow is 3-9, a Heavy-arm's 25+).
func hit(side := 0.0, back := 1.0, amount := 8.0) -> void:
	aim_until = maxf(aim_until, _clock + .5)
	var m := clampf(amount / 8.0, .6, 2.2)
	var w := 15.0
	var z := .42
	_spring_kick(_hit, _hit_k, 0, side * .16 * m, w, z)          # chest twist, away from the blow
	_spring_kick(_hit, _hit_k, 1, -back * .13 * m, w, z)         # chest pitch: back from the front, forward from behind
	_spring_kick(_hit, _hit_k, 2, side * .07 * m, w, z)          # chest roll
	_spring_kick(_hit, _hit_k, 3, -back * .2 * m, w * 1.2, z)    # head snap
	_spring_kick(_hit, _hit_k, 4, side * .18 * m, w * 1.2, z)
	_spring_kick(_hit, _hit_k, 5, side * .2 * m, w, z)           # the gun knocked off line
	_spring_kick(_hit, _hit_k, 6, .16 * m, w, z)                  # and down
	_spring_kick(_hit, _hit_k, 7, side * .05 * m, w * .7, .55)   # the hips: a stagger, away from it
	_spring_kick(_hit, _hit_k, 8, -back * .05 * m, w * .7, .55)

## A damped spring in `s` (value, velocity at 2 * i; its rate and damping in `k`) kicked so it peaks near `peak`
## (rate `w` rad/s, damping `z`).
static func _spring_kick(s: Array[float], k: Array[float], i: int, peak: float, w: float, z: float) -> void:
	# (The peak of x'' = -w^2 x - 2 z w x' after a velocity v0: v0 / w * exp(-z / sqrt(1 - z^2) * atan(sqrt(1 - z^2) / z)).)
	var d := sqrt(maxf(1.0 - z * z, .01))
	var f := exp(-z / d * atan(d / z))
	s[i * 2 + 1] += peak * w / f
	k[i * 2] = w
	k[i * 2 + 1] = z

static func _spring_step(s: Array[float], k: Array[float], n: int, dt: float) -> void:
	for i in n:
		var rz := Vector2(k[i * 2], k[i * 2 + 1])
		var x := s[i * 2]
		var v := s[i * 2 + 1]
		# (Small steps: a 60 Hz frame is coarse for a 38 rad/s spring.)
		var steps := maxi(1, int(ceil(dt * rz.x / .35)))
		var h := dt / steps
		for j in steps:
			v += (-rz.x * rz.x * x - 2.0 * rz.y * rz.x * v) * h
			x += v * h
		s[i * 2] = x
		s[i * 2 + 1] = v

# ---------------------------------------------------------------- every pose

## 0.84: the skeleton's own step (figure.gd advances it by hand: the time since its last pose, a far squadmate's two
## to four frames together, a fixed-rate test's 1/60) moves every blend, spring and clock.
func _process_modification_with_delta(delta: float) -> void:
	_pose_step(clampf(delta, 0.0, .1))

## (Called directly, as tests/squad_pose_bench.gd does: the wall clock's step.)
func _process_modification() -> void:
	var now := Time.get_ticks_usec()
	_pose_step(clampf(float(now - _last_us) / 1e6, 0.0, .1) if _last_us > 0 else .016)
	_last_us = now

func _pose_step(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or b.is_empty() or int(b["hand.R"]) < 0:
		return
	_clock += dt
	_advance(dt)
	if _w_mantle > .001:
		_pose_mantle(sk)
	elif _w_roll > .001:
		_pose_roll(sk)
	elif _w_hang > .001:
		_pose_hang(sk)
	elif w_upper > .001 and not spec.is_empty():
		_pose_armed(sk, w_upper)
	if _hand_mag != null and _hand_mag.visible and (w_upper < .5 or reload_t < 0.0):
		_hand_mag.visible = false
	_place_gun(sk)

func _advance(dt: float) -> void:
	var clip: String = fig.anim_name
	var armed: bool = drawn and not down and fig.carried != null and clip in ["idle", "walk", "run", "walk_hurt", "crouch_walk"]
	var cycling := cycle_t >= 0.0
	var up := armed and (aiming or _clock < aim_until or cycling) and reload_t < 0.0
	var heavy := float(spec.get("weight", 1.0))
	var still := speed < .35
	var crouch := clip == "crouch_walk"
	var long := not bool(spec.get("handgun", false)) and str(spec.get("hold", "shoulder")) == "shoulder"
	w_upper = move_toward(w_upper, 1.0 if armed else 0.0, dt * 5.0)
	w_aim = move_toward(w_aim, 1.0 if up else 0.0, dt * ((8.0 if up else 3.2) / heavy))
	w_ads = move_toward(w_ads, 1.0 if up and (ads or cycling) else 0.0, dt * 5.0 / heavy)
	w_run = move_toward(w_run, 1.0 if armed and clip == "run" and not up and reload_t < 0.0 else 0.0, dt * 6.0)
	w_stand = move_toward(w_stand, (.5 + .5 * w_aim) if armed and still and not crouch and clip != "run" else 0.0, dt * 4.0)
	# (Owner, 2026-11-30, on the crouched handgun: "his other leg must be kneeling": crouched and still, every gun is
	# held from a kneel, right knee down, left foot planted ahead. The squat is kept for nothing now.)
	w_kneel = move_toward(w_kneel, 1.0 if armed and still and crouch else 0.0, dt * 4.0)
	w_squat = move_toward(w_squat, 0.0, dt * 4.0)
	# Slung (on the back, or in its holster): put away, or both hands needed for a roll or a hang.
	var sling := (not drawn and not down) or _w_hang > .3 or _w_roll > .3 or (_w_mantle > .3 and bool(mantle.get("hang", false)))
	_w_sling = move_toward(_w_sling, 1.0 if sling else 0.0, dt * 6.0)
	pitch = lerpf(pitch, pitch_goal, 1.0 - exp(-14.0 * dt))
	_spring_step(_rc, _rc_k, 5, dt)
	_spring_step(_hit, _hit_k, 9, dt)
	_climb = maxf(0.0, _climb - dt * (.06 if _clock - _last_kick < .3 else .35))
	if reload_t >= 0.0:
		var before := reload_t
		reload_t += dt
		_reload_age += dt
		_reload_events(before, reload_t)
		if shells:
			if reload_t > 30.0:
				reload_t = -1.0
		elif reload_t >= reload_len:
			reload_t = -1.0
			_show_gun_mag(true)
	if cycle_t >= 0.0:
		var c0 := cycle_t
		cycle_t += dt
		_cycle_events(c0, cycle_t)
		if cycle_t >= _cycle_len():
			cycle_t = -1.0
	if mantle_t >= 0.0:
		mantle_t += dt / float(mantle.time)
		if mantle_t >= 1.0:
			mantle_t = -1.0
	_w_mantle = move_toward(_w_mantle, 1.0 if mantle_t >= 0.0 else 0.0, dt * 12.0)
	if roll_t >= 0.0:
		roll_t += dt / roll_time
		if roll_t >= 1.0:
			roll_t = -1.0
	_w_roll = move_toward(_w_roll, 1.0 if roll_t >= 0.0 else 0.0, dt * 14.0)
	_w_hang = move_toward(_w_hang, 1.0 if hang_on else 0.0, dt * 10.0)
	_hang_clock += dt

# ---------------------------------------------------------------- the armed body

const ARMED_BONES := ["hips", "spine", "chest", "neck", "head", "shoulder.L", "upper_arm.L", "forearm.L", "hand.L", "shoulder.R",
	"upper_arm.R", "forearm.R", "hand.R", "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]

func _pose_armed(sk: Skeleton3D, w: float) -> void:
	# (The clips' pose kept only while this blends in or out.)
	var anim := {}
	var hips_anim := Vector3.ZERO
	if w < .999:
		for n: String in ARMED_BONES:
			anim[n] = sk.get_bone_pose_rotation(int(b[n]))
		hips_anim = sk.get_bone_pose_position(int(b.hips))
	var kit: Dictionary = fig.gun_kit
	var sp := spec
	var hold := str(sp.hold)
	var shoulder := hold == "shoulder"
	var ru := _reload_u()
	var rw := _reload_weight(ru)
	var up := w_aim * (1.0 - rw)
	var fl := _hit
	# ---- the legs and the hips (standing still: the stance; crouched and still: the kneel or the squat).
	var blade := lerpf(float(sp.blade) * .35, float(sp.blade), up) * (1.0 - .7 * w_run)
	_pose_legs(sk, blade, sp)
	# ---- the torso: bladed, leaning into the gun, pitched with the look; the recoil's rock and the hit's push on it.
	var p := pitch * (1.0 - rw)
	var lean := lerpf(.05, float(sp.lean), up) * (1.0 - .4 * float(sp.up)) * (1.0 - .5 * w_squat) + .14 * w_run + .1 * w_kneel * (1.0 - .7 * w_ads) + .06 * w_squat + .12 * rw
	lean += -p * .32 - _rc[4] + fl[2]
	var chest_roll := (.09 * up * (.4 + .6 * w_ads) if shoulder else 0.0) + fl[4]
	var chest_yaw := blade + fl[0] + _rc[6] * .2
	var hips_yaw := _hips_yaw
	_set_global(sk, "spine", Basis(Vector3.UP, lerpf(hips_yaw, chest_yaw, .55)) * Basis(Vector3.RIGHT, lean * .5) * Basis(Vector3.BACK, chest_roll * .5) * rest.spine.basis)
	_set_global(sk, "chest", Basis(Vector3.UP, chest_yaw) * Basis(Vector3.RIGHT, lean) * Basis(Vector3.BACK, chest_roll) * rest.chest.basis)
	var chest: Transform3D = sk.get_bone_global_pose(int(b.chest))
	var cb := chest.basis.orthonormalized()
	# ---- the collarbones: the right shrugged up for the stock (pushed back by the recoil), both forward for a handgun.
	var lift_r := (.2 if shoulder else .06) * up + .04
	var fwd_r := (.04 if shoulder else .2) * up - _rc[2] * 1.2
	var lift_l := (.06 if shoulder else .05) * up
	# (The support shoulder forward: reaching along the handguard, more so for a long gun's fore-end at the ready.)
	var fwd_l := (.3 if shoulder else .2) * maxf(up, .85)
	_set_global(sk, "shoulder.R", cb * Basis(Vector3.UP, fwd_r) * Basis(Vector3.BACK, -lift_r) * rest["shoulder.R"].basis)
	_set_global(sk, "shoulder.L", cb * Basis(Vector3.UP, -fwd_l) * Basis(Vector3.BACK, lift_l) * rest["shoulder.L"].basis)
	var sh_r: Vector3 = sk.get_bone_global_pose(int(b["upper_arm.R"])).origin
	var sh_l: Vector3 = sk.get_bone_global_pose(int(b["upper_arm.L"])).origin
	# ---- the head (before the gun: where the eye is decides where a handgun goes).
	var neck_o: Vector3 = sk.get_bone_global_pose(int(b.neck)).origin
	var look := Basis(Vector3.RIGHT, -p)
	var head_yaw := fl[8] - _rc[6] * .1
	var gaze := -p * .75 + .06 * up + .45 * rw + fl[6]
	var flex := lerpf(.08, .22, up)
	var cant := 0.0
	# ---- the gun's frame.
	var g: Transform3D
	var pocket: Vector3 = sh_r + cb * POCKET
	if shoulder:
		g = _gun_shoulder(kit, sp, pocket, look, up, ru, rw, cb, chest)
		# Down the sights: the head down and over onto the stock until the right eye is on the sight line.
		var weld := w_ads * up
		if weld > .01:
			var solved := _weld(kit, g, neck_o, head_yaw, gaze, weld)
			flex = lerpf(flex, solved.x, weld)
			cant = solved.y * weld
			var eye := _eye(neck_o, head_yaw, flex, cant, gaze)
			var off := g.basis.inverse() * (eye - (g * (kit.sight as Vector3)))
			weld_debug = Vector4(flex, cant, off.x, off.y)
			# (What the head could not take, the butt slides in the pocket for: a few centimetres at most.)
			# (A tall optic: the butt rides lower in the shoulder, the chin on the stock, rather than the head going up.)
			var slide := Vector3(clampf(off.x, -.035, .035), clampf(off.y - .012, -.065, .03), 0) * weld
			g.origin += g.basis * slide
			off -= slide
			eye_err = Vector2(off.x, off.y - .012).length()
		else:
			cant = float(sp.cheek) * .25 * up
	else:
		flex = lerpf(.06, .14, up)
		var eye := _eye(neck_o, head_yaw, flex, 0.0, gaze)
		g = _gun_hands(kit, sp, eye, look, up, ru, rw, cb, chest, sh_r, sh_l)
	g = _gun_motion(g, kit, sp, shoulder)
	gun_frame = g
	butt_err = (g * (kit.butt as Vector3)).distance_to(pocket) if shoulder else 0.0
	# ---- the head and the neck, as solved (with the stock on a recoil, the snap of a hit).
	var stock_lift := (_rc[0] * .35 if shoulder else 0.0) * w_ads
	_set_global(sk, "neck", Basis(Vector3.UP, head_yaw * .5) * Basis(Vector3.BACK, cant * .8) * Basis(Vector3.RIGHT, flex) * rest.neck.basis)
	_set_global(sk, "head", Basis(Vector3.UP, head_yaw) * Basis(Vector3.BACK, cant) * Basis(Vector3.RIGHT, gaze - stock_lift) * rest.head.basis)
	# ---- the gun hand: on the grip, or off it working the bolt or the lever.
	var hand_r := g * grip_hand()
	hand_r = _gun_hand_work(hand_r, g, kit, sp)
	var elbow := float(sp.elbow)
	# (Working the bolt or the lever the elbow drops under it.)
	if not _hand_on_grip:
		elbow = 0.0
	var pole_r := cb * (Vector3(-1.0, lerpf(-1.5, -.1, elbow), -.45) if shoulder else Vector3(-.85, -1.0, -.1))
	_ik(sk, "R", hand_r.origin, pole_r)
	_set_global(sk, "hand.R", hand_r.basis.orthonormalized())
	grip_err = sk.get_bone_global_pose(int(b["hand.R"])).origin.distance_to(hand_r.origin)
	# ---- the support hand on the gun (or away fetching, loading, working).
	var sup := _support(g, kit, sp, ru, chest)
	var on_gun: Vector3 = sup[0]
	var off_gun: float = sup[1]
	var hb: Basis = _support_basis(g, sp, hold, kit)
	var wrist_l: Vector3 = on_gun - hb * PALM_L
	# (Out of reach: the hand takes the handguard further back, as a short arm does.)
	var reach: float = (_len.uaL + _len.faL) * .985
	var over := sh_l.distance_to(wrist_l) - reach
	if over > 0.0 and off_gun < .5:
		wrist_l -= g.basis.z * minf(over * 1.3, .2)
	var pole_l := cb * (Vector3(.55, -1.0, -.1) if shoulder else (Vector3(.25, -1.0, -.35) if bool(sp.weaver) else Vector3(.8, -1.0, -.05)))
	_ik(sk, "L", wrist_l, pole_l)
	var forearm_l: Basis = sk.get_bone_global_pose(int(b["forearm.L"])).basis
	_set_global(sk, "hand.L", hb.slerp(forearm_l.orthonormalized(), off_gun) if off_gun > .001 else hb)
	support_err = sk.get_bone_global_pose(int(b["hand.L"])).origin.distance_to(wrist_l) if off_gun < .5 else 0.0
	if _hand_mag != null:
		_hand_mag.visible = _in_hand(ru)
	# Blended over the clips by the layer's weight.
	if w < .999:
		for n: String in ARMED_BONES:
			var i := int(b[n])
			sk.set_bone_pose_rotation(i, (anim[n] as Quaternion).slerp(sk.get_bone_pose_rotation(i), w))
		sk.set_bone_pose_position(int(b.hips), hips_anim.lerp(sk.get_bone_pose_position(int(b.hips)), w))

## Where the right eye is with the neck flexed `flex`, the head canted `cant` and pitched `gaze` (skeleton space).
func _eye(neck_o: Vector3, yaw: float, flex: float, cant: float, gaze: float) -> Vector3:
	var nb := Basis(Vector3.UP, yaw * .5) * Basis(Vector3.BACK, cant * .8) * Basis(Vector3.RIGHT, flex)
	var hb := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, cant) * Basis(Vector3.RIGHT, gaze)
	return neck_o + nb * Vector3(0, NECK_LEN, 0) + hb * EYE_R

## The cheek weld: the neck's flex and the head's cant (over onto the stock) that put the right eye on the sight line,
## held to what a neck does: the cant takes the side, the flex the height, a few rounds each. Returns (flex, cant).
var _weld_last := Vector2(.3, .25)
func _weld(kit: Dictionary, g: Transform3D, neck_o: Vector3, yaw: float, gaze: float, _weld_w: float) -> Vector2:
	# (From last frame's answer: it moves little between frames, two rounds keep up.)
	var flex := _weld_last.x
	var cant := _weld_last.y
	var inv := g.basis.inverse()
	var sight: Vector3 = (kit.sight as Vector3) + Vector3(0, .012, 0)
	var h := .03
	for it in 2:
		var e := inv * (_eye(neck_o, yaw, flex, cant, gaze) - g.origin) - sight
		var dx := (inv * (_eye(neck_o, yaw, flex, cant + h, gaze) - g.origin) - sight).x - e.x
		if absf(dx) > 1e-5:
			cant = clampf(cant - e.x * h / dx, -.05, .5)
		e = inv * (_eye(neck_o, yaw, flex, cant, gaze) - g.origin) - sight
		var dy := (inv * (_eye(neck_o, yaw, flex + h, cant, gaze) - g.origin) - sight).y - e.y
		if absf(dy) > 1e-5:
			flex = clampf(flex - e.y * h / dy, .05, .8)
		if Vector2(e.x, e.y).length() < .004:
			break
	_weld_last = Vector2(flex, cant)
	return _weld_last

## A long gun's frame: the butt in the pocket (the bore along the look), at the low ready (muzzle down and in, the
## butt still in the shoulder), across the chest running, in to the chest for a reload.
func _gun_shoulder(kit: Dictionary, sp: Dictionary, pocket: Vector3, look: Basis, up: float, ru: float, rw: float, cb: Basis, chest: Transform3D) -> Transform3D:
	var butt: Vector3 = kit.butt
	var aim_b := look * Basis(Vector3.BACK, -.03) * Basis(Vector3.RIGHT, -_climb)
	var aim := Transform3D(aim_b, pocket - aim_b * butt)
	# Hip-shouldered (up from a shot, not down the sights): the same, the butt a little lower and the head up.
	aim.origin += Vector3(0, -.035, 0) * (1.0 - w_ads)
	var ready_b := Basis(Vector3.UP, float(sp.ready_in)) * Basis(Vector3.RIGHT, float(sp.ready_dip)) * Basis(Vector3.BACK, .12)
	var low := pocket + cb * Vector3(.0, -.04, -.01)
	var ready := Transform3D(ready_b, low - ready_b * butt)
	var g := ready.interpolate_with(aim, up)
	if w_run > .001:
		# Across the chest: the grip at the right of the belly, the muzzle up past the left shoulder.
		var run_b := Basis(Vector3.UP, .95) * Basis(Vector3.RIGHT, -.55) * Basis(Vector3.BACK, -.5)
		var run := Transform3D(run_b, chest.origin + cb * Vector3(-.11, -.16, .2))
		g = g.interpolate_with(run, w_run * (1.0 - up))
	if rw > .001:
		g = g.interpolate_with(_reload_frame(kit, sp, ru, pocket, cb, chest), rw)
	return g

## A handgun or a stockless gun out in both hands: its rear sight on the line from the eye along the look, `arm` out
## (and no further than both arms reach); at the low ready the same swung down from the shoulders; running, in at
## the chest, muzzle down; in to the chest for a reload.
func _gun_hands(kit: Dictionary, sp: Dictionary, eye: Vector3, look: Basis, up: float, ru: float, rw: float, cb: Basis, chest: Transform3D, sh_r: Vector3, sh_l: Vector3) -> Transform3D:
	var arm := float(sp.arm) - (.06 if bool(sp.weaver) else 0.0)
	var sight: Vector3 = kit.sight
	var aim_b := look * Basis(Vector3.RIGHT, -_climb)
	# (Pointed, not down the sights: lower, the head over it.)
	var drop := Vector3(0, -.07, -.04) * (1.0 - w_ads)
	var aim := Transform3D(aim_b, eye + aim_b * Vector3(.0, -.006, arm) + aim_b * drop - aim_b * sight)
	# Both wrists within reach: pulled back along the look until they are.
	var reach: float = (_len.uaR + _len.faR) * .97
	for i in 3:
		var wr: Vector3 = (aim * grip_hand()).origin
		var wl: Vector3 = aim * (kit.support as Vector3) - _support_basis(aim, sp, str(sp.hold), kit) * PALM_L
		var over := maxf(sh_r.distance_to(wr), sh_l.distance_to(wl)) - reach
		if over <= .002:
			break
		aim.origin -= aim_b.z * over
	# The low ready: the same pose swung down about the shoulders' middle, the muzzle further down.
	var mid := (sh_r + sh_l) * .5
	var dip := float(sp.ready_dip)
	var swing := Basis(Vector3.RIGHT, dip * .75)
	var ready := Transform3D(swing * Basis(Vector3.UP, float(sp.ready_in)) * Basis(Vector3.RIGHT, dip * .4) * look.inverse() * aim.basis, mid + swing * (aim.origin - mid))
	ready.origin += Vector3(0, .02, -.04)
	var g := ready.interpolate_with(aim, up)
	if w_run > .001:
		# In at the chest, muzzle down at the ground ahead (Sul).
		var run_b := Basis(Vector3.RIGHT, 1.15) * Basis(Vector3.UP, .15)
		var run := Transform3D(run_b, chest.origin + cb * Vector3(-.04, .08, .2))
		g = g.interpolate_with(run, w_run * (1.0 - up))
	if rw > .001:
		g = g.interpolate_with(_reload_frame(kit, sp, ru, sh_r + cb * POCKET, cb, chest), rw)
	return g

## The recoil and the hit on the gun: the muzzle up about the butt (a long gun) or the wrist (a handgun), driven back,
## a little yaw and roll; knocked off line by a blow.
func _gun_motion(g: Transform3D, kit: Dictionary, _sp: Dictionary, shoulder: bool) -> Transform3D:
	var pivot: Vector3 = (kit.butt as Vector3) if shoulder else Vector3(0, -.02, -.06)
	var turn := Basis(Vector3.UP, _rc[6] + _hit[10]) * Basis(Vector3.RIGHT, -_rc[0] + _hit[12]) * Basis(Vector3.BACK, _rc[8])
	var local := Transform3D(Basis.IDENTITY, pivot) * Transform3D(turn, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)
	local.origin += Vector3(0, _rc[2] * (.15 if shoulder else .45) - _hit[12] * .12, -_rc[2])
	return g * local

## Working the gun with the right hand: the bolt (up, back, forward, down), the lever (down and forward, back).
func _gun_hand_work(hand: Transform3D, g: Transform3D, kit: Dictionary, sp: Dictionary) -> Transform3D:
	_hand_on_grip = true
	if cycle_t < 0.0:
		return hand
	var action := str(sp.action)
	var t := cycle_t
	if action == "bolt":
		var k := smoothstep(0.0, .14, t) * (1.0 - smoothstep(float(BOLT[4]) - .03, BOLT_TIME, t))
		if k <= .001:
			return hand
		_hand_on_grip = k < .05
		var lift := smoothstep(.05, float(BOLT[0]), t) - smoothstep(float(BOLT[3]), float(BOLT[4]), t)
		var back := smoothstep(float(BOLT[0]), float(BOLT[1]), t) - smoothstep(float(BOLT[2]), float(BOLT[3]), t)
		var knob: Vector3 = (kit.bolt as Vector3) + Vector3(.012 * lift, .035 * lift, -BOLT_TRAVEL * back)
		# Up from below to the knob: the fingers up and forward round it, the palm in toward the gun, the elbow kept low.
		var hb := hand_basis(g.basis * Vector3(.15, .6, .78), g.basis * Vector3(.85, .45, -.1))
		var at: Vector3 = g * (knob + Vector3(-.018, -.012, -.012)) - hb * Vector3(0, .062, -.022)
		return hand.interpolate_with(Transform3D(hb, at), k)
	if action == "lever":
		var open := smoothstep(float(PUMP[0]), float(PUMP[1]), t) - smoothstep(float(PUMP[2]), float(PUMP[3]), t)
		if open <= .001:
			return hand
		_hand_on_grip = false
		var swing := Basis(g.basis.x, .55 * open)
		return Transform3D(swing * hand.basis, hand.origin + g.basis * Vector3(0, -.075 * open, .045 * open))
	return hand

## The support hand's basis on the gun: under the handguard, palm up, the fingers round its right side; on a
## handgun round the gun hand from the left, thumbs forward.
func _support_basis(g: Transform3D, sp: Dictionary, hold: String, kit := {}) -> Basis:
	# A foregrip: round the vertical one as a second pistol grip (palm in, thumb up), the angled one under and in.
	match str(kit.get("fore_grip", "")):
		"grip_vertical": return hand_basis(g.basis * Vector3(-.2, -.25, .95), g.basis * Vector3(-1, 0, 0))
		"grip_angled": return hand_basis(g.basis * Vector3(-.45, -.1, .88), g.basis * Vector3(-.6, .8, 0))
	if hold == "pistol":
		return hand_basis(g.basis * Vector3(-.45, -.7, .25), g.basis * Vector3(-.85, .35, .1))
	if bool(sp.get("weaver", false)):
		return hand_basis(g.basis * Vector3(-.45, -.7, .25), g.basis * Vector3(-.85, .35, .1))
	return hand_basis(g.basis * Vector3(-.75, .05, .55), g.basis * Vector3(0, 1, -.05))

# ---------------------------------------------------------------- the legs

var _hips_yaw := 0.0
const LEG_BONES := ["hips", "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]

## Standing still with the gun: the family's stance (feet apart, the support foot forward, knees soft, the hips down
## and turned with the blade); crouched and still: a kneel (right knee down, left shin upright) with a long gun up,
## else a deep squat. Blended over the clips' legs by how far each is in.
func _pose_legs(sk: Skeleton3D, blade: float, sp: Dictionary) -> void:
	var total := w_stand + w_kneel + w_squat
	_hips_yaw = 0.0
	var hit_shift := Vector3(_hit[14], 0, _hit[16])
	if total < .001:
		if hit_shift.length_squared() > 1e-6:
			sk.set_bone_pose_position(int(b.hips), sk.get_bone_pose_position(int(b.hips)) + hit_shift)
		return
	var hips_rest: Vector3 = rest.hips.origin
	var feet: Array = sp.feet
	var fl: Vector2 = feet[0]
	var fr: Vector2 = feet[1]
	var handgun := bool(sp.handgun)
	var ankle := float(rest["foot.L"].origin.y)
	var poses := [
		[w_stand, hips_rest + Vector3(.0, -float(sp.drop), .02), blade * float(sp.hips), Vector3(fl.x, ankle, fl.y), Vector3(fr.x, ankle, fr.y),
			Vector3(.3, 0, 1), Vector3(-.3, 0, 1), .15, -.3 if handgun else -.55, Vector3.ZERO],
		[w_kneel, Vector3(.0, .555, -.02), -.3 if handgun else -.5, Vector3(.13, ankle, .36), Vector3(-.17, .13, -.4),
			Vector3(.2, .3, 1), Vector3(0, -.6, 1), .1, -.1, Vector3(0, -.9, -.43)],
		# (The owner's reference, 2026-11-30: a deep squat, feet wide and flat, the left a little ahead, knees out over
		# the toes, the hips down near the knees, the back upright, arms straight out.)
		[w_squat, Vector3(.0, .47, -.05), -.1, Vector3(.26, ankle, .1), Vector3(-.25, ankle, -.08),
			Vector3(1, .25, .7), Vector3(-1, .25, .7), .5, -.6, Vector3.ZERO],
	]
	var hips_at := Vector3.ZERO
	var yaw := 0.0
	var foot_l := Vector3.ZERO
	var foot_r := Vector3.ZERO
	var pole_l := Vector3.ZERO
	var pole_r := Vector3.ZERO
	var turn_l := 0.0
	var turn_r := 0.0
	var down_r := Vector3.ZERO
	for pz: Array in poses:
		var k := float(pz[0]) / total
		hips_at += (pz[1] as Vector3) * k
		yaw += float(pz[2]) * k
		foot_l += (pz[3] as Vector3) * k
		foot_r += (pz[4] as Vector3) * k
		pole_l += (pz[5] as Vector3) * k
		pole_r += (pz[6] as Vector3) * k
		turn_l += float(pz[7]) * k
		turn_r += float(pz[8]) * k
		down_r += (pz[9] as Vector3) * k
	var w := minf(total, 1.0)
	_hips_yaw = yaw * w
	var names := LEG_BONES
	var anim := {}
	if w < .999:
		for n: String in names:
			anim[n] = sk.get_bone_pose_rotation(int(b[n]))
	var hips_pos := sk.get_bone_pose_position(int(b.hips))
	sk.set_bone_pose_position(int(b.hips), hips_pos.lerp(hips_at + hit_shift, w))
	_set_global(sk, "hips", Basis(Vector3.UP, yaw) * rest.hips.basis)
	_leg_ik(sk, "L", foot_l, pole_l)
	_leg_ik(sk, "R", foot_r, pole_r)
	var rest_dir: Vector3 = (rest["foot.L"].basis as Basis).y
	_aim(sk, "foot.L", Basis(Vector3.UP, turn_l) * rest_dir)
	var dir_r := Basis(Vector3.UP, turn_r) * rest_dir
	if w_kneel > .001:
		dir_r = dir_r.slerp(down_r.normalized(), w_kneel / total)
	_aim(sk, "foot.R", dir_r)
	if w < .999:
		for n: String in names:
			var i := int(b[n])
			sk.set_bone_pose_rotation(i, (anim[n] as Quaternion).slerp(sk.get_bone_pose_rotation(i), w))

# ---------------------------------------------------------------- the gun put where it is

## Every pose: the carried gun in the hands (its frame from the posed gun hand while that is on the grip, else as
## placed), on the back or in its holster when put away, blended between.
func _place_gun(sk: Skeleton3D) -> void:
	var gun: Node3D = fig.carried
	if gun == null or fig.gun_kit.is_empty():
		return
	var kit: Dictionary = fig.gun_kit
	var in_hand: Transform3D
	if _hand_on_grip or w_upper < .999:
		in_hand = sk.get_bone_global_pose(int(b["hand.R"])) * grip_hand().affine_inverse()
	else:
		in_hand = gun_frame
	var g := in_hand
	if _w_sling > .001:
		g = in_hand.interpolate_with(_slung(sk, kit), _w_sling)
	gun.transform = g * (kit.to_g as Transform3D)
	_move_parts(gun, kit)

## Put away: a long gun across the back (muzzle up behind the right shoulder), a handgun in a holster on the right
## hip (muzzle down).
func _slung(sk: Skeleton3D, kit: Dictionary) -> Transform3D:
	if bool(kit.handgun):
		var hips: Transform3D = sk.get_bone_global_pose(int(b.hips))
		var hb := hips.basis.orthonormalized() * Basis(Vector3.RIGHT, PI * .5) * Basis(Vector3.BACK, .08)
		return Transform3D(hb, hips.origin + hips.basis.orthonormalized() * Vector3(-.19, -.02, .03) - hb * Vector3(0, -.03, .02))
	var chest: Transform3D = sk.get_bone_global_pose(int(b.chest))
	var cb := chest.basis.orthonormalized()
	var bore := cb * Vector3(-.6, .8, 0).normalized()
	var top := cb * Vector3(0, 0, -1)
	var gb := Basis(top.cross(bore).normalized(), top, bore).orthonormalized()
	var mid := ((kit.muzzle as Vector3) + (kit.butt as Vector3)) * .5
	return Transform3D(gb, chest.origin + cb * Vector3(0, .06, -.17) - gb * mid)

## The parts that move: the pump's forend back with the support hand, the bolt back with the right, the magazine out.
func _move_parts(gun: Node3D, kit: Dictionary) -> void:
	var parts: Dictionary = kit.parts
	if cycle_t >= 0.0 or gun.has_meta("moved"):
		var t := cycle_t
		for key: String in ["forend", "bolt_node"]:
			if not parts.has(key):
				continue
			var n := gun.get_node_or_null(parts[key]) as Node3D
			if n == null:
				continue
			if not n.has_meta("rest"):
				n.set_meta("rest", n.transform)
			var r: Transform3D = n.get_meta("rest")
			if t < 0.0:
				n.transform = r
			elif key == "forend":
				n.transform = r.translated(Vector3(0, 0, _pump_back(t)))
			else:
				var lift := smoothstep(.05, float(BOLT[0]), t) - smoothstep(float(BOLT[3]), float(BOLT[4]), t)
				var back := smoothstep(float(BOLT[0]), float(BOLT[1]), t) - smoothstep(float(BOLT[2]), float(BOLT[3]), t)
				n.transform = Transform3D(Basis(Vector3.BACK, lift * 1.05) * r.basis, r.origin + Vector3(0, 0, back * BOLT_TRAVEL))
		if t >= 0.0:
			gun.set_meta("moved", true)
		elif gun.has_meta("moved"):
			gun.remove_meta("moved")

func _pump_back(t: float) -> float:
	if t < 0.0:
		return 0.0
	return PUMP_TRAVEL * (smoothstep(float(PUMP[0]), float(PUMP[1]), t) - smoothstep(float(PUMP[2]), float(PUMP[3]), t))

# ---------------------------------------------------------------- reloads

func _reload_u() -> float:
	if reload_t < 0.0:
		return -1.0
	if shells:
		return fmod(reload_t, reload_len) / reload_len
	return clampf(reload_t / reload_len, 0.0, 1.0)

## How far the gun is in the reload position (in over the first moment, out over the last).
func _reload_weight(u: float) -> float:
	if u < 0.0:
		return 0.0
	if shells:
		return minf(1.0, _reload_age / .25)
	return smoothstep(0.0, .1, u) * (1.0 - smoothstep(.86, 1.0, u))

## The owner's own reload times, as fractions of its length (scripts/gun.gd).
func _times() -> Array:
	var src: Array = PISTOL_RELOAD if bool(spec.get("handgun", false)) else RIFLE_RELOAD
	var total := float(src[4])
	return [float(src[0]) / total, float(src[1]) / total, float(src[2]) / total, float(src[3]) / total]

## The gun's frame while reloading, by how the weapon is loaded.
func _reload_frame(kit: Dictionary, sp: Dictionary, u: float, pocket: Vector3, cb: Basis, chest: Transform3D) -> Transform3D:
	var style := str(sp.reload)
	var butt: Vector3 = kit.butt
	match style:
		"pistol":
			# In at the chest, muzzle up a little and turned in, the magazine well to the support hand.
			var pb := Basis(Vector3.UP, .35) * Basis(Vector3.RIGHT, -.25) * Basis(Vector3.BACK, -.4)
			return Transform3D(pb, chest.origin + cb * Vector3(-.05, .05, .3))
		"revolver":
			# The cylinder out to the left; muzzle up for the empties, down for the speedloader; closed.
			var up := smoothstep(.12, .25, u) * (1.0 - smoothstep(.36, .48, u))
			var dn := smoothstep(.4, .52, u) * (1.0 - smoothstep(.82, .95, u))
			var rb := Basis(Vector3.UP, .3) * Basis(Vector3.RIGHT, -1.25 * up + .85 * dn) * Basis(Vector3.BACK, -.9 * (1.0 - up))
			return Transform3D(rb, chest.origin + cb * Vector3(-.02, .02 + .08 * up, .28))
		"shells":
			# Down at the waist, the butt under the arm, upright (a little canted): the support hand comes up from below
			# to the loading port under the receiver.
			var sb := Basis(Vector3.UP, .22) * Basis(Vector3.RIGHT, -.1) * Basis(Vector3.BACK, .18)
			var at := pocket + cb * Vector3(.0, -.13, .03)
			return Transform3D(sb, at - sb * butt)
		"break":
			# Broken open: the stock under the arm, the barrels tipped down (on the hinge: the whole gun here).
			var bb := Basis(Vector3.UP, .25) * Basis(Vector3.RIGHT, .45)
			var at := pocket + cb * Vector3(.02, -.13, -.02)
			return Transform3D(bb, at - bb * butt)
	if bool(sp.bullpup):
		# Out of the shoulder and forward, muzzle up, rolled: the magazine behind the grip comes to the hand.
		var bp := Basis(Vector3.UP, .35) * Basis(Vector3.RIGHT, -.3) * Basis(Vector3.BACK, .2)
		return Transform3D(bp, chest.origin + cb * Vector3(-.1, -.02, .3))
	if bool(sp.handgun) or str(sp.hold) == "compact":
		var cpb := Basis(Vector3.UP, .35) * Basis(Vector3.RIGHT, -.2) * Basis(Vector3.BACK, -.45)
		return Transform3D(cpb, chest.origin + cb * Vector3(-.06, .0, .3))
	# A magazine gun: the butt down off the shoulder, in toward the chest, muzzle up a little, rolled so the well faces
	# the support hand.
	var mb := Basis(Vector3.UP, .42) * Basis(Vector3.RIGHT, -.2) * Basis(Vector3.BACK, .3)
	var at := pocket + cb * Vector3(.03, -.1, .02)
	return Transform3D(mb, at - mb * butt)

## The support hand: on the gun (its palm where the gun's support point is, pushed with the pump), or about a
## reload. Returns [where the palm goes (skeleton space), how far off the gun the hand is 0..1].
func _support(g: Transform3D, kit: Dictionary, sp: Dictionary, u: float, chest: Transform3D) -> Array:
	var on: Vector3 = (kit.support as Vector3)
	if str(sp.action) == "pump" and cycle_t >= 0.0:
		on += Vector3(0, 0, -_pump_back(cycle_t))
	var on_gun: Vector3 = g * on
	if u < 0.0:
		return [on_gun, 0.0]
	var cb := chest.basis.orthonormalized()
	var style := str(sp.reload)
	var vest: Vector3 = chest.origin + cb * Vector3(.14, -.2, .21)
	var belt: Vector3 = chest.origin + cb * Vector3(.19, -.32, .13)
	if style == "shells":
		var port: Vector3 = g * (kit.port as Vector3)
		if u < .4: return [belt.lerp(port, smoothstep(.08, .4, u)), 1.0 - smoothstep(.3, .4, u)]
		if u < .66: return [port + g.basis.z * -.05 * smoothstep(.4, .62, u), 0.0]
		return [port.lerp(belt, smoothstep(.66, 1.0, u)), smoothstep(.66, .76, u)]
	if style == "break":
		var breech: Vector3 = g * (kit.breech as Vector3)
		if u < .4: return [belt.lerp(breech, smoothstep(.08, .4, u)), 1.0 - smoothstep(.3, .4, u)]
		if u < .62: return [breech + g.basis.z * .03 * smoothstep(.4, .6, u), 0.0]
		return [breech.lerp(belt, smoothstep(.62, 1.0, u)), smoothstep(.62, .72, u)]
	if style == "revolver":
		var cyl: Vector3 = g * (kit.cylinder as Vector3) + g.basis.x * .03
		if u < .5: return [cyl, .2]
		if u < .6: return [cyl.lerp(belt, smoothstep(.5, .6, u)), 1.0]
		if u < .7: return [belt, 1.0]
		if u < .82: return [belt.lerp(cyl, smoothstep(.7, .82, u)), 1.0 - smoothstep(.76, .82, u)]
		return [cyl.lerp(on_gun, smoothstep(.86, .98, u)), 0.0]
	var tt := _times()
	var well: Vector3 = g * (kit.mag as Vector3)
	var drop := well + g.basis.y * -.22
	var handle: Vector3 = g * (kit.charge as Vector3)
	var pull := Vector3(0, 0, -.07)
	match str(sp.charge):
		"right": pull = Vector3(0, 0, -.09)
		"left": pull = Vector3(0, -.01, -.1)
		"top": pull = Vector3(0, 0, -.06)
		"slide": pull = Vector3(0, 0, -.05)
	var pulled: Vector3 = handle + g.basis * pull
	var out := float(tt[0])
	var into := float(tt[1])
	var rack := float(tt[2])
	var done := float(tt[3])
	if str(sp.action) == "bolt":
		# A bolt gun's box: out, a fresh one in; the right hand runs the bolt at the end (`_cycle` from the owner).
		handle = on_gun
		pulled = on_gun
	if bool(sp.handgun):
		# The magazine falls free at the button; the hand goes for a fresh one, seats it, racks the slide.
		var pouch: Vector3 = chest.origin + cb * Vector3(.19, -.32, .13)
		if u < out: return [on_gun.lerp(pouch, smoothstep(0.0, out, u)), smoothstep(0.0, out * .5, u)]
		if u < into - .16: return [pouch, 1.0]
		if u < into: return [pouch.lerp(well, smoothstep(into - .16, into, u)), 1.0]
		if u < rack - .1: return [well.lerp(handle, smoothstep(into + .04, rack - .1, u)), 1.0]
		if u < done + .03: return [handle.lerp(pulled, smoothstep(rack - .1, done + .03, u)), 1.0]
		return [pulled.lerp(on_gun, smoothstep(done + .03, .94, u)), 1.0 - smoothstep(.85, .94, u)]
	if u < .1: return [on_gun.lerp(well, smoothstep(0.0, .1, u)), smoothstep(0.0, .05, u)]
	if u < out: return [well, 1.0]
	if u < out + .08: return [well.lerp(drop, smoothstep(out, out + .08, u)), 1.0]
	if u < out + .2: return [drop.lerp(vest, smoothstep(out + .08, out + .2, u)), 1.0]
	if u < into - .1: return [vest, 1.0]
	if u < into: return [vest.lerp(well, smoothstep(into - .1, into, u)), 1.0]
	if u < into + .06: return [well + g.basis.y * .015 * sin((u - into) / .06 * PI), 1.0]
	if u < rack - .02: return [well.lerp(handle, smoothstep(into + .06, rack - .02, u)), 1.0]
	if u < done + .02: return [handle.lerp(pulled, smoothstep(rack - .02, done + .02, u)), 1.0]
	return [pulled.lerp(on_gun, smoothstep(done + .02, .92, u)), 1.0 - smoothstep(.84, .92, u)]

## Something in the support hand: a magazine on its way in, a shell, the speedloader.
func _in_hand(u: float) -> bool:
	if u < 0.0:
		return false
	var style := str(spec.get("reload", "mag"))
	if style == "shells" or style == "break":
		return u > .08 and u < .42
	if style == "revolver":
		return u > .55 and u < .8
	var tt := _times()
	if bool(spec.get("handgun", false)):
		return u >= float(tt[1]) - .2 and u < float(tt[1])
	return (u >= float(tt[0]) and u < float(tt[0]) + .08) or (u >= float(tt[1]) - .16 and u < float(tt[1]))

## Sounds, the magazine and the brass at the owner's reload's steps.
func _reload_events(before: float, now: float) -> void:
	var style := str(spec.get("reload", "mag"))
	if shells:
		var a := int(floor(before / reload_len))
		var c := int(floor(now / reload_len))
		var u0 := fmod(before, reload_len) / reload_len
		var u1 := fmod(now, reload_len) / reload_len
		if (c == a and u0 < .55 and u1 >= .55) or (c > a and u1 >= .55):
			_sound("gun_mag_in", -9.0, 1.15)
		# The double gun: broken open at the start (the two empties thrown).
		if _steps == 0:
			_steps = 1
			if style == "break":
				_sound("gun_mag_out", -8.0, .8)
				cases_due += 2
		return
	var u0 := before / reload_len
	var u1 := now / reload_len
	if style == "revolver":
		if u0 < .28 and u1 >= .28:
			_sound("gun_mag_out", -8.0, 1.2)
			cases_due += 6
		if u0 < .76 and u1 >= .76:
			_sound("gun_mag_in", -8.0, 1.1)
		if u0 < .9 and u1 >= .9:
			_sound("gun_rack", -10.0, 1.3)
		return
	var tt := _times()
	if u0 < float(tt[0]) and u1 >= float(tt[0]):
		_sound("gun_mag_out", -8.0, 1.0 if bool(spec.get("handgun", false)) else .85)
		_show_gun_mag(false)
		_drop_mag()
	if u0 < float(tt[1]) and u1 >= float(tt[1]):
		_sound("gun_mag_in", -7.0, 1.0 if bool(spec.get("handgun", false)) else .85)
		_show_gun_mag(true)
	if u0 < float(tt[2]) and u1 >= float(tt[2]):
		_sound("gun_rack", -8.0, 1.0 if bool(spec.get("handgun", false)) else .8)

## The pump, the bolt, the lever: the sounds and the case out at their steps.
func _cycle_events(before: float, now: float) -> void:
	var action := str(spec.get("action", ""))
	if action == "bolt":
		if before < .05 and now >= .05: _sound("gun_rack", -9.0, 1.25)
		if before < float(BOLT[1]) and now >= float(BOLT[1]): cases_due += 1
		if before < float(BOLT[3]) and now >= float(BOLT[3]): _sound("gun_mag_in", -9.0, .95)
	elif action != "":
		if before < float(PUMP[0]) and now >= float(PUMP[0]): _sound("gun_rack", -7.0, .72 if action == "pump" else .9)
		if before < float(PUMP[1]) and now >= float(PUMP[1]): cases_due += 1
		if before < float(PUMP[2]) and now >= float(PUMP[2]): _sound("gun_mag_in", -9.0, .8)

func _sound(key: String, volume: float, pitch_scale: float) -> void:
	var path := "res://assets/audio/sfx/%s.ogg" % key
	if not ResourceLoader.exists(path):
		path = "res://assets/audio/sfx/%s.wav" % key
	if not ResourceLoader.exists(path):
		return
	if fig.has_method("sound"):
		fig.sound(load(path), volume)
		fig.voice.pitch_scale = pitch_scale

## The magazine in the carried gun (a part of the model of its own), shown or not; the one in the hand made from it
## (or a plain one of the right size when the model's magazine is not a part of its own).
func _gun_mag() -> Node3D:
	if fig.carried == null or fig.gun_kit.is_empty():
		return null
	var parts: Dictionary = fig.gun_kit.parts
	if parts.has("mag_node"):
		return fig.carried.get_node_or_null(parts.mag_node) as Node3D
	return null

func _show_gun_mag(on: bool) -> void:
	var mag := _gun_mag()
	if mag != null:
		mag.visible = on
	_mag_hidden = not on
	_make_hand_mag(mag)

func _make_hand_mag(mag: Node3D) -> void:
	var kind := str(spec.get("reload", "mag"))
	if _hand_mag != null and _hand_mag_kind == kind:
		return
	if _hand_mag != null:
		_hand_mag.get_parent().queue_free()
		_hand_mag = null
	var sk := get_skeleton()
	var att := BoneAttachment3D.new()
	att.bone_name = "hand.L"
	sk.add_child(att)
	if mag != null and kind != "shells" and kind != "break" and kind != "revolver":
		_hand_mag = mag.duplicate() as Node3D
		att.add_child(_hand_mag)
		_hand_mag.transform = Transform3D(Basis.from_euler(Vector3(0, 0, PI * .5)), Vector3(0, .06, .02))
	else:
		_hand_mag = _plain_part(kind)
		att.add_child(_hand_mag)
		_hand_mag.transform = Transform3D(Basis(Vector3.BACK, PI * .5), Vector3(0, .065, -.03))
	_hand_mag_kind = kind
	_hand_mag.visible = false

## A plain magazine, shell or speedloader for a model that has none of its own.
func _plain_part(kind: String) -> Node3D:
	var m := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.roughness = .55
	match kind:
		"shells", "break":
			var c := CylinderMesh.new()
			c.top_radius = .0115
			c.bottom_radius = .0115
			c.height = .07
			c.radial_segments = 8
			m.mesh = c
			mat.albedo_color = Color(.55, .08, .06)
		"revolver":
			var c := CylinderMesh.new()
			c.top_radius = .022
			c.bottom_radius = .022
			c.height = .035
			c.radial_segments = 10
			m.mesh = c
			mat.albedo_color = Color(.12, .12, .12)
			mat.metallic = .6
		_:
			var bx := BoxMesh.new()
			bx.size = Vector3(.025, .11, .035) if bool(spec.get("handgun", false)) else Vector3(.028, .16, .065)
			m.mesh = bx
			mat.albedo_color = Color(.09, .09, .09)
			mat.metallic = .4
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

## The old magazine let fall: a copy drops from the gun to the floor and lies there a while.
func _drop_mag() -> void:
	if not fig.is_inside_tree() or fig.carried == null:
		return
	var mag := _gun_mag()
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 2
	body.mass = .3
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var handgun := bool(spec.get("handgun", false))
	box.size = Vector3(.025, .1, .035) if handgun else Vector3(.03, .14, .06)
	shape.shape = box
	body.add_child(shape)
	var copy: Node3D = mag.duplicate() as Node3D if mag != null else _plain_part("mag")
	body.add_child(copy)
	copy.transform = Transform3D.IDENTITY
	fig.get_parent().add_child(body)
	var at: Transform3D = mag.global_transform if mag != null else fig.carried.global_transform * (fig.gun_kit.to_g as Transform3D).affine_inverse() * Transform3D(Basis.IDENTITY, fig.gun_kit.mag)
	body.global_transform = at
	body.linear_velocity = -at.basis.y.normalized() * 1.2 + Vector3(0, -.5, 0)
	body.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-2, 2), randf_range(-4, 4))
	var timer := body.get_tree().create_timer(9.0)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(body): body.queue_free())

# ---------------------------------------------------------------- vault and climb (the whole body)

## Azrin and Azrael's speed vault (build_character.py `vault`), its keys in the town rig's skeleton space (Blender
## (x, y, z) -> (x, z, -y); rotations about the same turned axes): pelvis in hip heights, spine/head degrees (x: lean
## forward), arms in arm lengths from the shoulder, legs in hip heights from the hip; poles as directions.
const VAULT_KEYS := [
	[0.0, {"pelvis": Vector3(0, -.06, 0), "spine": Vector3(16, 0, 0), "head": Vector3(-8, 0, 0),
		"arm_l": [Vector3(.12, -.55, .55), Vector3(1, 0, -1)], "arm_r": [Vector3(-.12, -.55, .55), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.03, -.84, .2), Vector3(0, .1, 1)], "leg_r": [Vector3(-.03, -.74, -.3), Vector3(0, .1, 1)]}],
	[0.3, {"pelvis": Vector3(0, .02, -.04), "spine": Vector3(34, 0, 0), "head": Vector3(-22, 0, 0),
		"arm_l": [Vector3(.12, -.72, .6), Vector3(1, 0, -1)], "arm_r": [Vector3(-.12, -.72, .6), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.07, -.32, .3), Vector3(0, 0, 1)], "leg_r": [Vector3(-.07, -.34, .26), Vector3(0, 0, 1)]}],
	[0.55, {"pelvis": Vector3(0, 0, 0), "spine": Vector3(22, 0, 0), "head": Vector3(-14, 0, 0),
		"arm_l": [Vector3(.14, -.9, -.05), Vector3(1, 0, -1)], "arm_r": [Vector3(-.14, -.9, -.05), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.07, -.38, .5), Vector3(0, .3, 1)], "leg_r": [Vector3(-.07, -.4, .46), Vector3(0, .3, 1)]}],
	[0.8, {"pelvis": Vector3(0, -.07, 0), "spine": Vector3(8, 0, 0), "head": Vector3(-4, 0, 0),
		"arm_l": [Vector3(.55, -.45, 0), Vector3(1, 0, -.5)], "arm_r": [Vector3(-.55, -.45, 0), Vector3(-1, 0, -.5)],
		"leg_l": [Vector3(.05, -.75, .3), Vector3(0, .1, 1)], "leg_r": [Vector3(-.05, -.78, .18), Vector3(0, .1, 1)]}],
	[1.0, {"pelvis": Vector3(0, -.04, 0), "spine": Vector3(10, 0, 0), "head": Vector3(-4, 0, 0),
		"arm_l": [Vector3(.2, -.8, -.15), Vector3(1, 0, -1)], "arm_r": [Vector3(-.2, -.8, .2), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.02, -.84, -.15), Vector3(0, .1, 1)], "leg_r": [Vector3(-.02, -.82, .25), Vector3(0, .1, 1)]}],
]
## A climb onto what is too deep to vault, in the same form: reach for the ledge, pull, the right knee up onto it,
## stand.
const CLIMB_KEYS := [
	[0.0, {"pelvis": Vector3(0, -.08, 0), "spine": Vector3(18, 0, 0), "head": Vector3(-20, 0, 0),
		"arm_l": [Vector3(.18, .3, .55), Vector3(1, -.6, -1)], "arm_r": [Vector3(-.18, .3, .55), Vector3(-1, -.6, -1)],
		"leg_l": [Vector3(.04, -.8, .1), Vector3(0, .1, 1)], "leg_r": [Vector3(-.04, -.8, .05), Vector3(0, .1, 1)]}],
	[0.3, {"pelvis": Vector3(0, -.03, .05), "spine": Vector3(34, 0, 0), "head": Vector3(-18, 0, 0),
		"arm_l": [Vector3(.2, -.4, .5), Vector3(1, -.3, -1)], "arm_r": [Vector3(-.2, -.4, .5), Vector3(-1, -.3, -1)],
		"leg_l": [Vector3(.05, -.86, -.06), Vector3(0, .1, 1)], "leg_r": [Vector3(-.06, -.46, .36), Vector3(0, .1, 1)]}],
	[0.55, {"pelvis": Vector3(0, -.1, .06), "spine": Vector3(28, 0, 0), "head": Vector3(-10, 0, 0),
		"arm_l": [Vector3(.2, -.85, .25), Vector3(1, 0, -1)], "arm_r": [Vector3(-.2, -.85, .25), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.05, -.72, -.26), Vector3(0, .1, 1)], "leg_r": [Vector3(-.06, -.4, .32), Vector3(0, .1, 1)]}],
	[0.8, {"pelvis": Vector3(0, -.06, 0), "spine": Vector3(12, 0, 0), "head": Vector3(-4, 0, 0),
		"arm_l": [Vector3(.35, -.75, .05), Vector3(1, 0, -.5)], "arm_r": [Vector3(-.35, -.75, .05), Vector3(-1, 0, -.5)],
		"leg_l": [Vector3(.04, -.8, -.14), Vector3(0, .1, 1)], "leg_r": [Vector3(-.04, -.84, .06), Vector3(0, .1, 1)]}],
	[1.0, {"pelvis": Vector3(0, -.02, 0), "spine": Vector3(6, 0, 0), "head": Vector3(-2, 0, 0),
		"arm_l": [Vector3(.2, -.85, .05), Vector3(1, 0, -1)], "arm_r": [Vector3(-.2, -.85, .1), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.02, -.86, -.04), Vector3(0, .1, 1)], "leg_r": [Vector3(-.02, -.86, .04), Vector3(0, .1, 1)]}],
]

static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)

## The keyed spec at `t` (Azrin's `keyed`: smooth between neighbours).
func _keyed(keys: Array, t: float) -> Dictionary:
	for i in keys.size() - 1:
		var t0: float = keys[i][0]
		var t1: float = keys[i + 1][0]
		if t >= t0 and t <= t1:
			var k := _ease((t - t0) / maxf(1e-5, t1 - t0))
			var a: Dictionary = keys[i][1]
			var c: Dictionary = keys[i + 1][1]
			var out := {}
			for key: String in a:
				if a[key] is Array:
					out[key] = [(a[key][0] as Vector3).lerp(c[key][0], k), (a[key][1] as Vector3).lerp(c[key][1], k)]
				else:
					out[key] = (a[key] as Vector3).lerp(c[key], k)
			return out
	return keys[keys.size() - 1][1]

## How high the top of what is climbed is over the figure's feet at `t` (the owner's own path: scripts/player.gd
## `_mantle_tick`), and how far ahead its edge is.
func _top_rel(t: float) -> Vector2:
	var h := float(mantle.height)
	var rise: float
	if bool(mantle.get("hang", false)) and bool(mantle.over):
		# 0.79, over from a hang: up to the crest, across, lowered down the far face (`drop` under the top).
		rise = (h + .12) * smoothstep(0.0, .5, t) if t < .5 else lerpf(h + .12, h - float(mantle.drop), smoothstep(.55, 1.0, t))
		return Vector2(h - rise, HANG_EDGE - float(mantle.across) * smoothstep(.3, .8, t))
	if bool(mantle.get("hang", false)):
		rise = h * smoothstep(0.0, .62, t)
		return Vector2(h - rise, HANG_EDGE - float(mantle.across) * smoothstep(.42, 1.0, t))
	if bool(mantle.over):
		# Up to the crest, then down to the far side's ground (`drop` below the near side's).
		rise = (h + .1) * smoothstep(0.0, .62, t) if t < .62 else lerpf(h + .1, -float(mantle.drop), smoothstep(.62, 1.0, t))
	else:
		rise = h * smoothstep(0.0, .62, t)
	var ahead := .38 - float(mantle.across) * smoothstep(.42, 1.0, t)
	return Vector2(h - rise, ahead)

func _pose_mantle(sk: Skeleton3D) -> void:
	var t := clampf(mantle_t if mantle_t >= 0.0 else 1.0, 0.0, 1.0)
	if bool(mantle.get("hang", false)):
		_pose_from_hang(sk, t)
		return
	var spec := _keyed(VAULT_KEYS if bool(mantle.over) else CLIMB_KEYS, t)
	var names := ["hips", "spine", "chest", "neck", "head", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R",
		"thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]
	var anim := {}
	for n: String in names:
		anim[n] = sk.get_bone_pose_rotation(int(b[n]))
	var hips_pos := sk.get_bone_pose_position(int(b.hips))
	var hip_h: float = rest["thigh.L"].origin.y
	var arm_len: float = _len.uaL + _len.faL
	# The pelvis (its offset in hip heights) and the torso (degrees, x a lean forward), the head.
	var pel: Vector3 = spec.pelvis
	# The feet where they must be (Azrin's ground lift, turned round): the owner's path lifts the feet to the top's
	# crest, so the pelvis is let down until, on a vault, the tucked feet just clear the top; on a climb the right foot
	# stands on the ledge; before and after, the feet are on the ground.
	var top := _top_rel(t)
	var rise := float(mantle.height) - top.x
	# (Past the crest the ground underfoot is the far side's.)
	var ground := -rise - (float(mantle.drop) if bool(mantle.over) and t >= .62 else 0.0)
	var thigh_y := hip_h * (1.0 + pel.y)
	var foot_l: float = thigh_y + (spec.leg_l[0] as Vector3).y * hip_h
	var foot_r: float = thigh_y + (spec.leg_r[0] as Vector3).y * hip_h
	var shift := 0.0
	if bool(mantle.over):
		var low := top.x + .07 if t > .14 and t < .7 else ground
		shift = low - minf(foot_l, foot_r)
	elif t >= .28:
		shift = top.x - foot_r
	else:
		shift = ground - minf(foot_l, foot_r)
	sk.set_bone_pose_position(int(b.hips), hips_pos.lerp(rest.hips.origin + pel * hip_h + Vector3(0, shift, 0), _w_mantle))
	var sp: Vector3 = spec.spine
	var spine_q := Basis.from_euler(Vector3(deg_to_rad(sp.x), deg_to_rad(sp.y), deg_to_rad(sp.z)))
	_set_global(sk, "hips", rest.hips.basis)
	_set_global(sk, "spine", Basis(Quaternion.IDENTITY.slerp(spine_q.get_rotation_quaternion(), .5)) * rest.spine.basis)
	_set_global(sk, "chest", spine_q * rest.chest.basis)
	var hd: Vector3 = spec.head
	var head_q := Basis.from_euler(Vector3(deg_to_rad(hd.x), deg_to_rad(hd.y), deg_to_rad(hd.z)))
	_set_global(sk, "neck", Basis(Quaternion.IDENTITY.slerp(head_q.get_rotation_quaternion(), .5)) * spine_q * rest.neck.basis)
	_set_global(sk, "head", head_q * spine_q * rest.head.basis)
	# The hands: from the keys, the planting one(s) put on the top while they bear on it.
	var plant_w := (smoothstep(.08, .22, t) * (1.0 - smoothstep(.5, .66, t))) if bool(mantle.over) else (1.0 - smoothstep(.55, .78, t))
	for side in ["L", "R"]:
		var key: Array = spec["arm_" + side.to_lower()]
		var s: Transform3D = sk.get_bone_global_pose(int(b["upper_arm." + side]))
		var target: Vector3 = s.origin + (key[0] as Vector3) * arm_len
		# The speed vault plants the left hand only; the right keeps the gun clear. A climb plants both.
		var plants: bool = side == "L" or not bool(mantle.over)
		if plants and plant_w > .001:
			var on_top := Vector3((.2 if side == "L" else -.2), top.x + .02, maxf(.12, top.y))
			target = target.lerp(on_top, plant_w)
		_ik(sk, side, target, key[1])
		_set_global(sk, "hand." + side, sk.get_bone_global_pose(int(b["forearm." + side])).basis)
	for side in ["L", "R"]:
		var key: Array = spec["leg_" + side.to_lower()]
		var hip: Transform3D = sk.get_bone_global_pose(int(b["thigh." + side]))
		_leg_ik(sk, side, hip.origin + (key[0] as Vector3) * hip_h, key[1])
	if _w_mantle < .999:
		for n: String in names:
			var i := int(b[n])
			sk.set_bone_pose_rotation(i, (anim[n] as Quaternion).slerp(sk.get_bone_pose_rotation(i), _w_mantle))

# ---------------------------------------------------------------- 0.79: the roll, the hang, out of a hang

## A forward roll in the same form as the vault (the body in its own frame; `_pose_roll` turns it over): down into a
## crouch, hands to the ground ahead, chin in, knees up to the chest (the ball), open out, up onto the feet.
const ROLL_KEYS := [
	[0.0, {"pelvis": Vector3(0, -.12, 0), "spine": Vector3(24, 0, 0), "head": Vector3(-8, 0, 0),
		"arm_l": [Vector3(.15, -.75, .45), Vector3(1, 0, -1)], "arm_r": [Vector3(-.15, -.75, .45), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.06, -.8, .12), Vector3(0, .1, 1)], "leg_r": [Vector3(-.06, -.78, -.1), Vector3(0, .1, 1)]}],
	[0.2, {"pelvis": Vector3(0, -.42, .08), "spine": Vector3(62, 0, 0), "head": Vector3(28, 0, 0),
		"arm_l": [Vector3(.2, -.85, .35), Vector3(1, 0, -1)], "arm_r": [Vector3(-.2, -.85, .35), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.08, -.45, .4), Vector3(0, .2, 1)], "leg_r": [Vector3(-.08, -.5, .3), Vector3(0, .2, 1)]}],
	[0.45, {"pelvis": Vector3(0, -.42, 0), "spine": Vector3(80, 0, 0), "head": Vector3(40, 0, 0),
		"arm_l": [Vector3(.18, -.55, .55), Vector3(1, 0, -1)], "arm_r": [Vector3(-.18, -.55, .55), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.09, -.2, .5), Vector3(0, .3, 1)], "leg_r": [Vector3(-.09, -.22, .48), Vector3(0, .3, 1)]}],
	[0.72, {"pelvis": Vector3(0, -.4, 0), "spine": Vector3(55, 0, 0), "head": Vector3(25, 0, 0),
		"arm_l": [Vector3(.2, -.6, .5), Vector3(1, 0, -1)], "arm_r": [Vector3(-.2, -.6, .5), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.08, -.42, .35), Vector3(0, .2, 1)], "leg_r": [Vector3(-.08, -.48, .25), Vector3(0, .2, 1)]}],
	[1.0, {"pelvis": Vector3(0, -.05, 0), "spine": Vector3(10, 0, 0), "head": Vector3(-4, 0, 0),
		"arm_l": [Vector3(.2, -.85, .1), Vector3(1, 0, -1)], "arm_r": [Vector3(-.2, -.85, .15), Vector3(-1, 0, -1)],
		"leg_l": [Vector3(.04, -.86, .05), Vector3(0, .1, 1)], "leg_r": [Vector3(-.04, -.84, -.05), Vector3(0, .1, 1)]}],
]
## Hanging from an edge: straight under the hands, the back a little arched, looking up at them, the legs loose.
const HANG_POSE := {"pelvis": Vector3(0, 0, .03), "spine": Vector3(-4, 0, 0), "head": Vector3(-22, 0, 0),
	"arm_l": [Vector3(.12, .6, .3), Vector3(1, -.3, -1)], "arm_r": [Vector3(-.12, .6, .3), Vector3(-1, -.3, -1)],
	"leg_l": [Vector3(.03, -.9, .12), Vector3(0, .1, 1)], "leg_r": [Vector3(-.04, -.86, .17), Vector3(0, .1, 1)]}
## The face hung from is this far ahead of the feet (scripts/player.gd HANG_GAP).
const HANG_EDGE := .3
const BODY_BONES := ["hips", "spine", "chest", "neck", "head", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R",
	"thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]

## A keyed body (pelvis, torso, head, limbs, as in VAULT_KEYS) put on the skeleton, all of it turned by `turn` about
## `pivot` (skeleton space) and raised by `lift`; `hands` (side -> a point, skeleton space, before the turn) put the
## hands there instead of the keys. Blended over the clips by `w`.
func _apply_body(sk: Skeleton3D, spec: Dictionary, turn: Basis, pivot: Vector3, w: float, lift := 0.0, hands := {}, hand_w := 1.0) -> void:
	var anim := {}
	for n: String in BODY_BONES:
		anim[n] = sk.get_bone_pose_rotation(int(b[n]))
	var hips_pos := sk.get_bone_pose_position(int(b.hips))
	var hip_h: float = rest["thigh.L"].origin.y
	var arm_len: float = _len.uaL + _len.faL
	var pel: Vector3 = spec.pelvis
	var hips_at: Vector3 = rest.hips.origin + pel * hip_h + Vector3(0, lift, 0)
	hips_at = pivot + turn * (hips_at - pivot)
	sk.set_bone_pose_position(int(b.hips), hips_pos.lerp(hips_at, w))
	var sp: Vector3 = spec.spine
	var spine_q := Basis.from_euler(Vector3(deg_to_rad(sp.x), deg_to_rad(sp.y), deg_to_rad(sp.z)))
	_set_global(sk, "hips", turn * rest.hips.basis)
	_set_global(sk, "spine", turn * Basis(Quaternion.IDENTITY.slerp(spine_q.get_rotation_quaternion(), .5)) * rest.spine.basis)
	_set_global(sk, "chest", turn * spine_q * rest.chest.basis)
	var hd: Vector3 = spec.head
	var head_q := Basis.from_euler(Vector3(deg_to_rad(hd.x), deg_to_rad(hd.y), deg_to_rad(hd.z)))
	_set_global(sk, "neck", turn * Basis(Quaternion.IDENTITY.slerp(head_q.get_rotation_quaternion(), .5)) * spine_q * rest.neck.basis)
	_set_global(sk, "head", turn * head_q * spine_q * rest.head.basis)
	for side: String in ["L", "R"]:
		var key: Array = spec["arm_" + side.to_lower()]
		var s: Transform3D = sk.get_bone_global_pose(int(b["upper_arm." + side]))
		var target: Vector3 = s.origin + turn * ((key[0] as Vector3) * arm_len)
		if hands.has(side):
			target = target.lerp(pivot + turn * ((hands[side] as Vector3) - pivot), hand_w)
		_ik(sk, side, target, turn * (key[1] as Vector3))
		_set_global(sk, "hand." + side, sk.get_bone_global_pose(int(b["forearm." + side])).basis)
	for side: String in ["L", "R"]:
		var key: Array = spec["leg_" + side.to_lower()]
		var hip: Transform3D = sk.get_bone_global_pose(int(b["thigh." + side]))
		_leg_ik(sk, side, hip.origin + turn * ((key[0] as Vector3) * hip_h), turn * (key[1] as Vector3))
	if w < .999:
		for n: String in BODY_BONES:
			var i := int(b[n])
			sk.set_bone_pose_rotation(i, (anim[n] as Quaternion).slerp(sk.get_bone_pose_rotation(i), w))

static func _smoother(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)

## The roll: the keyed ball turned once over about its middle (forward: head first; backward: over the shoulders),
## in step with the owner's own (scripts/player.gd `_roll_pose`: the turn between 6% and 84% of it).
func _pose_roll(sk: Skeleton3D) -> void:
	var t := clampf(roll_t if roll_t >= 0.0 else 1.0, 0.0, 1.0)
	var spec := _keyed(ROLL_KEYS, t)
	var sense := -1.0 if roll_back else 1.0
	if roll_back:
		spec = spec.duplicate()
		spec.pelvis = Vector3((spec.pelvis as Vector3).x, (spec.pelvis as Vector3).y, -(spec.pelvis as Vector3).z - .06)
	var hip_h: float = rest["thigh.L"].origin.y
	var turn := Basis(Vector3.RIGHT, sense * TAU * _smoother((t - .1) / .72))
	_apply_body(sk, spec, turn, Vector3(0, .5 * hip_h, .05 * sense), _w_roll)

## Hanging: the hands on the top (`hang_height` over the feet, HANG_EDGE ahead), the body under them raised so the
## shoulders are an arm's bend below the edge; moving along it, the hands go one past the other.
func _pose_hang(sk: Skeleton3D) -> void:
	var spec := HANG_POSE.duplicate(true)
	var sw := sin(_hang_clock * 2.3)
	spec.spine = Vector3(-4.0 + sw * 1.5, 0, -hang_slide * 4.0)
	spec.leg_l = [(spec.leg_l[0] as Vector3) + Vector3(0, 0, sw * .03), spec.leg_l[1]]
	spec.leg_r = [(spec.leg_r[0] as Vector3) + Vector3(0, 0, -sw * .03), spec.leg_r[1]]
	var shoulder_y: float = rest["upper_arm.L"].origin.y
	var lift := (hang_height - .3) - shoulder_y
	var phase := sin(_hang_clock * 7.0)
	var lead := hang_slide * .07
	var hands := {"L": Vector3(.21 + lead * (1.0 + phase), hang_height + .03, HANG_EDGE - .05),
		"R": Vector3(-.21 + lead * (1.0 - phase), hang_height + .03, HANG_EDGE - .05)}
	_apply_body(sk, spec, Basis.IDENTITY, Vector3.ZERO, _w_hang, lift, hands)

## Up or over from a hang: the climb's keys (pulled up, a knee onto the top, stood up), or for a vault the climb's
## first half and the vault's last (over the top, down the far side), both hands on the top while they bear on it.
func _pose_from_hang(sk: Skeleton3D, t: float) -> void:
	var over := bool(mantle.over)
	var spec: Dictionary
	if over:
		spec = _keyed(CLIMB_KEYS, minf(t / .5, 1.0) * .55) if t < .5 else _keyed(VAULT_KEYS, .55 + (t - .5) / .5 * .45)
	else:
		spec = _keyed(CLIMB_KEYS, t)
	var top := _top_rel(t)
	var hip_h: float = rest["thigh.L"].origin.y
	var thigh_y := hip_h * (1.0 + (spec.pelvis as Vector3).y)
	var foot_r: float = thigh_y + (spec.leg_r[0] as Vector3).y * hip_h
	var foot_l: float = thigh_y + (spec.leg_l[0] as Vector3).y * hip_h
	# Hanging at first (the shoulders under the edge), then the right knee / foot onto the top; over, the feet
	# clear it and then hang below on the far side.
	var shoulder_y: float = rest["upper_arm.L"].origin.y
	var hang_lift := (top.x - .3) - shoulder_y
	var on_top := top.x - foot_r if not over else top.x + .07 - minf(foot_l, foot_r)
	var lift := lerpf(hang_lift, on_top, smoothstep(.1, .32, t))
	lift = lerpf(lift, 0.0, smoothstep(.62, .85, t) if over else smoothstep(.8, 1.0, t))
	var plant := (1.0 - smoothstep(.7, .9, t)) if over else (1.0 - smoothstep(.55, .78, t))
	var hands := {"L": Vector3(.2, top.x + .02, top.y - .04), "R": Vector3(-.2, top.x + .02, top.y - .04)}
	_apply_body(sk, spec, Basis.IDENTITY, Vector3.ZERO, _w_mantle, lift, hands, plant)

# ---------------------------------------------------------------- the solvers

## A bone's rotation given in skeleton space.
func _set_global(sk: Skeleton3D, bone: String, basis: Basis) -> void:
	var i := int(b[bone])
	var parent := sk.get_bone_parent(i)
	var pb := sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(i, (pb.inverse() * basis).get_rotation_quaternion())

## Turns a bone (shortest way) so its +Y points along `dir` (skeleton space).
func _aim(sk: Skeleton3D, bone: String, dir: Vector3) -> void:
	var g: Transform3D = sk.get_bone_global_pose(int(b[bone]))
	var cur := g.basis.y.normalized()
	var want := dir.normalized()
	if cur.dot(want) > .99999:
		return
	var q := Quaternion(cur, want) if cur.dot(want) > -.9999 else Quaternion(g.basis.x.normalized(), PI)
	_set_global(sk, bone, Basis(q) * g.basis)

## Two-bone IK for an arm: the upper arm and forearm turned so the wrist reaches `target`, the elbow toward `pole`.
func _ik(sk: Skeleton3D, side: String, target: Vector3, pole: Vector3) -> void:
	var s: Vector3 = sk.get_bone_global_pose(int(b["upper_arm." + side])).origin
	var dirs := _two_bone(s, target, float(_len["ua" + side]), float(_len["fa" + side]), pole)
	_aim(sk, "upper_arm." + side, dirs[0])
	_aim(sk, "forearm." + side, dirs[1])

func _leg_ik(sk: Skeleton3D, side: String, target: Vector3, pole: Vector3) -> void:
	var h: Vector3 = sk.get_bone_global_pose(int(b["thigh." + side])).origin
	var dirs := _two_bone(h, target, float(_len["th" + side]), float(_len["sh" + side]), pole)
	_aim(sk, "thigh." + side, dirs[0])
	_aim(sk, "shin." + side, dirs[1])

## Azrin's `two_bone`: the directions of the two bones from root `s` to reach `p` (lengths a, b), bent toward `pole`.
static func _two_bone(s: Vector3, p: Vector3, a: float, c: float, pole: Vector3) -> Array:
	var dv := p - s
	var d := clampf(dv.length(), 1e-4, a + c - 1e-4)
	var dir := dv.normalized() if dv.length() > 1e-5 else Vector3.FORWARD
	var cos_a := clampf((a * a + d * d - c * c) / (2.0 * a * d), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var pp := pole - dir * pole.dot(dir)
	pp = pp.normalized() if pp.length() > 1e-5 else Vector3(0, 0, 1)
	var elbow := s + (dir * cos_a + pp * sin_a) * a
	var wrist := s + dir * d
	return [(elbow - s).normalized(), (wrist - elbow).normalized()]
