extends "res://scripts/coop/hospital_dread.gd"
## 0.73: Doctor Louie and the way off the roof, between hospital_dread.gd and hospital.gd. Owner (2026-11-27): on the
## roof a doctor (Doctor Louie) stops the squad and calls them over: they would not want to call for the chopper, the
## government is going to decimate this part of the city, it has been greenlit and it is too late now. He shows them a
## secret entrance: a long hallway to a metal, high-tech, electric door he opens. Then the board, and the Rip Room.
## At the door he tells them that at the end of the Rip Room an exit leads to a forest, to find their way there and
## survive there for the mean time: the forest has plenty of fruit and clean water.
##
## The way: the laboratory's roof (the flare's pad) -> a steel stair down its west side to the main roof (the
## parapet open there) -> west across the roof to an opening in its west parapet -> the hallway, a closed concrete
## bridge 62 m long at roof height, dark but for three tubes and the door's lights -> the door at its far end.
## Flags (host): hosp_louie (spoken to), hosp_louie_talk (his talk done), hosp_hall (he is at the door's panel),
## hosp_ripdoor (the door open), hosp_rip_talk (the forest told) -> mission `_leave_hospital` (the board).
## Every peer: `louie_sync` (where he is: flags.hosp_louie_at; the door's leaves and lights).

const LOUIE_AT := Vector3(-3.6, ROOF, 18.5)
## His walk to the door (hospital-local, on the main roof and along the hallway).
const LOUIE_WAY := [Vector3(-3.6, ROOF, 18.5), Vector3(-17.0, ROOF, 20.0), Vector3(-22.0, ROOF, 27.4), Vector3(-27.0, ROOF, 28.0), Vector3(-83.2, ROOF, 28.4)]
const LOUIE_PANEL := Vector3(-85.0, ROOF, 29.2)
## 0.77: he runs (owner: "Doctor Louie moves so slow. make him run"): a sprinting player's pace (player RUN_SPEED 4.7),
## the run clip over 2.4 m/s like Doctor Berido; he holds up for whoever is furthest back past LOUIE_WAIT_AT.
## 0.84 (owner again: "Make Doctor Louie Run"): at 4.6 m/s the run clip (made for 5.6) turned its legs over faster
## than he went: a jog on the spot that read as slow. Now a flat-out run near the clip's own pace, all the way to the
## door's panel; he holds up past LOUIE_WAIT_AT and is off again once the furthest back is within LOUIE_GO_AT (one mark
## had him stop and start every few steps behind a walking player).
const LOUIE_RUN := 5.4
const LOUIE_PANEL_PACE := 3.2
const LOUIE_WAIT_AT := 16.0
const LOUIE_GO_AT := 9.0
var _louie_holds := false
const HALL_X0 := -86.0
const HALL_X1 := -23.7
const HALL_Z0 := 26.0
const HALL_Z1 := 30.0
const HALL_TOP := ROOF + 3.2
const RIP_DOOR := Vector3(-86.0, ROOF, 28.0)
const RIP_DOOR_W := 2.6
const RIP_DOOR_H := 3.0
const LOUIE_ASSET := "res://assets/characters/survivors/hosp_louie.glb"
const LOUIE_TALK := [
	["Doctor Louie", "You don't want to call for the chopper."],
	["{P}", "Who are you?"],
	["Doctor Louie", "Louie. Doctor Louie."],
	["Doctor Louie", "The government is planning to decimate this part of the city. It has already been greenlit."],
	["Doctor Louie", "It's too late now."],
	["{P}", "Then how do we get out?"],
	["Doctor Louie", "There's a secret entrance. Follow me. I'll show you the way."],
]
const FOREST_TALK := [
	["Doctor Louie", "This is the Rip Room."],
	["Doctor Louie", "By the end of the Rip Room there will be an exit leading to a forest. Find your way there."],
	["Doctor Louie", "Escape there for the mean time and survive. The forest has plenty of fruits and clean water."],
]

## (0.73: the mission and the host's talk queue live here now, so Doctor Louie's talk shares them with hospital.gd.)
var _m
var _talk_q: Array = []
var _talk_wait := 0.0
var _talker := 0
var louie
var louie_state := "away"
var _louie_i := 1
var _louie_t := 0.0
var _louie_wait := 0.0
var _rip_leaf_n: Node3D
var _rip_leaf_s: Node3D
var _rip_screen: StandardMaterial3D
var _rip_frame_leds: Array = []
var _rip_door_t := 0.0

# ---------------------------------------------------------------- the host's talk (hospital.gd's people and him)

## One line at a time on everyone's screen; E (or time) goes on.
func _say_all(m, lines: Array, who: int) -> void:
	_talk_q = lines.duplicate()
	_talker = who
	_talk_wait = .2

func _talk_tick(m, delta: float) -> void:
	if _talk_q.is_empty(): return
	_talk_wait -= delta
	if _talk_wait > 0.0: return
	var line: Array = _talk_q.pop_front()
	var who: String = line[0]
	if who == "{P}":
		var slot: int = int(m.session.team[_talker].slot) if m.session.team.has(_talker) else 0
		who = m.session.NAMES[slot % m.session.NAMES.size()]
	var text: String = line[1]
	m.say(who + "\n" + text, 60)
	_talk_wait = clampf(2.6 + text.length() * .062, 4.5, 13.0)
	if _talk_q.is_empty(): _talk_wait = -1.0

func talking() -> bool: return not _talk_q.is_empty()

func _flag(m, key: String) -> void:
	if bool(m.flags.get(key, false)): return
	m.flags[key] = true
	print("INTERIOR_COOP_HOSPITAL ", key)

# ---------------------------------------------------------------- the way, laid down with the building

func louie_world() -> void:
	# The steel stair down the laboratory's west side (its parapet open at z 17.6..19.4), rails both sides.
	var r := R_SKY
	stair(r, h(4.1, LAB_ROOF, 18.5), h(-1.9, ROOF, 18.5), 1.5, 18, "#5c6064", "#2a2c2e")
	for z in [17.72, 19.28]:
		_slope_rail(r, h(4.1, LAB_ROOF, z), h(-1.9, ROOF, z), 1.05, "#3a3e42")
	bx(r, h(4.6, LAB_ROOF + .02, 18.5), Vector3(1.0, .04, 1.6), "#2a2c2e")
	# A caged bulb on a post by the stair's foot, where Doctor Louie waits.
	pipe(r, h(-5.2, ROOF, 16.8), h(-5.2, ROOF + 2.6, 16.8), .04, "#3a3e42", 6)
	solid_cyl(r, h(-5.2, ROOF + 1.3, 16.8), .06, 2.6)
	lamp(r, h(-5.2, ROOF + 2.7, 16.8), Color(1.0, .82, .6), 1.2, 9.0, 1, Vector3(.14, .18, .14), "", true, false, 3.0)
	# The hallway: a closed concrete bridge from the roof's west parapet, 62 m to the door.
	r = R_HALL
	var wallc := "concrete_block_wall|#7e8286"
	span(r, h(HALL_X0 - 6.2, ROOF - .3, HALL_Z0 - .2), h(HALL_X1, ROOF, HALL_Z1 + .2), "concrete_floor_02|#4e5052", true)
	span(r, h(HALL_X0 - 6.2, ROOF, HALL_Z0 - .2), h(HALL_X1 - .4, HALL_TOP, HALL_Z0), wallc, true)
	span(r, h(HALL_X0 - 6.2, ROOF, HALL_Z1), h(HALL_X1 - .4, HALL_TOP, HALL_Z1 + .2), wallc, true)
	span(r, h(HALL_X0 - 6.4, HALL_TOP, HALL_Z0 - .2), h(HALL_X1 - .4, HALL_TOP + .3, HALL_Z1 + .2), "concrete_wall_008|#6a6c6e", true)
	# Its outside: the same box seen from the roof, a parapet's cap on it.
	span(r, h(HALL_X0 - 6.4, HALL_TOP + .3, HALL_Z0 - .3), h(HALL_X1 - .4, HALL_TOP + .45, HALL_Z1 + .3), "white_plaster_02|#b8babc")
	# The way in from the roof: a steel frame in the parapet's opening.
	for z in [HALL_Z0 + .12, HALL_Z1 - .12]: bx(r, h(HALL_X1 - .5, ROOF + 1.5, z), Vector3(.2, 3.0, .2), "#3a3e42")
	bx(r, h(HALL_X1 - .5, ROOF + 3.05, (HALL_Z0 + HALL_Z1) * .5), Vector3(.2, .3, HALL_Z1 - HALL_Z0), "#3a3e42")
	# Inside: a cable tray and pipes overhead, rubber matting, tubes every 6 m (three of them still lit).
	for x in range(-28, -84, -2): bx(r, h(float(x), HALL_TOP - .35, HALL_Z1 - .35), Vector3(.05, .04, .42), "#2a2c2e")
	bx(r, h((HALL_X0 + HALL_X1) * .5, HALL_TOP - .38, HALL_Z1 - .14), Vector3(HALL_X1 - HALL_X0, .03, .04), "#2a2c2e")
	bx(r, h((HALL_X0 + HALL_X1) * .5, HALL_TOP - .38, HALL_Z1 - .56), Vector3(HALL_X1 - HALL_X0, .03, .04), "#2a2c2e")
	for k in 3: pipe(r, h(HALL_X1 - .6, HALL_TOP - .25 - k * .16, HALL_Z0 + .2), h(HALL_X0 + .2, HALL_TOP - .25 - k * .16, HALL_Z0 + .2), .05 - k * .01, ["#6a6e70", "#4a5a6a", "#7a5a3a"][k], 8)
	bx(r, h((HALL_X0 + HALL_X1) * .5, ROOF + .01, 28.0), Vector3(HALL_X1 - HALL_X0 - 1.0, .02, 1.4), "#1c1e20")
	var i := 0
	for x in range(-29, -85, -6):
		var lit := i in [1, 5, 8]
		var t: Dictionary = lamp(r, h(float(x), HALL_TOP - .06, 28.0), Color(.78, .86, .92), 1.6 if lit else 0.0, 9.5, [2, 1, 3][i % 3] if lit else 0, Vector3(1.2, .05, .12), "", lit, false, 2.2 if lit else .05)
		if not lit: t.ge = .02
		i += 1
	# Little lights: green exit pictograms (no words) over the door back to the roof, red dots along the floor.
	# (0.76: against the frame's head: it hung 8 cm off it.)
	glow_piece(r, h(HALL_X1 - .62, ROOF + 3.0, 28.0), Vector3(.04, .16, .34), Color(.2, 1.0, .4), 1.6)
	for x in range(-34, -86, -8): glow_piece(r, h(float(x), ROOF + .08, HALL_Z0 + .04), Vector3(.03, .03, .02), Color(1.0, .1, .06), 3.0)
	# The door's end: hazard bands on the floor, the wall with its opening, the frame lit along its edges.
	bx(r, h(HALL_X0 + 1.2, ROOF + .012, 28.0), Vector3(1.6, .012, HALL_Z1 - HALL_Z0 - .3), HAZ)
	var dz0: float = RIP_DOOR.z - RIP_DOOR_W * .5
	var dz1: float = RIP_DOOR.z + RIP_DOOR_W * .5
	span(r, h(HALL_X0 - .3, ROOF, HALL_Z0 - .2), h(HALL_X0, HALL_TOP, dz0 - .2), "#2a2e32", true)
	span(r, h(HALL_X0 - .3, ROOF, dz1 + .2), h(HALL_X0, HALL_TOP, HALL_Z1 + .2), "#2a2e32", true)
	span(r, h(HALL_X0 - .3, ROOF + RIP_DOOR_H + .2, dz0 - .2), h(HALL_X0, HALL_TOP, dz1 + .2), "#2a2e32", true)
	for z in [dz0 - .1, dz1 + .1]:
		bx(r, h(HALL_X0 + .02, ROOF + (RIP_DOOR_H + .2) * .5, z), Vector3(.12, RIP_DOOR_H + .2, .2), "#3a3e42")
		_rip_frame_leds.append(glow_piece(r, h(HALL_X0 + .1, ROOF + (RIP_DOOR_H + .1) * .5, z), Vector3(.02, RIP_DOOR_H, .03), Color(1.0, .12, .08), 2.4))
	bx(r, h(HALL_X0 + .02, ROOF + RIP_DOOR_H + .1, RIP_DOOR.z), Vector3(.12, .2, RIP_DOOR_W + .4), "#3a3e42")
	_rip_frame_leds.append(glow_piece(r, h(HALL_X0 + .1, ROOF + RIP_DOOR_H + .02, RIP_DOOR.z), Vector3(.02, .03, RIP_DOOR_W), Color(1.0, .12, .08), 2.4))
	# The panel on the north wall by the door: a screen and a keypad.
	bx(r, h(LOUIE_PANEL.x, ROOF + 1.35, HALL_Z1 - .04), Vector3(.36, .5, .06), "#1a1c1e")
	_rip_screen = glow_piece(r, h(LOUIE_PANEL.x, ROOF + 1.45, HALL_Z1 - .08), Vector3(.26, .16, .01), Color(1.0, .15, .1), 2.0)
	for k in 9: bx(r, h(LOUIE_PANEL.x - .07 + (k % 3) * .07, ROOF + 1.22 - int(k / 3) * .06, HALL_Z1 - .08), Vector3(.05, .04, .01), "#6a6e72")
	# The two leaves (they slide into the wall either side) and what lies beyond: dark, a few red pinpricks.
	_rip_leaf_n = _rip_leaf(r, h(HALL_X0 - .15, ROOF, RIP_DOOR.z + RIP_DOOR_W * .25))
	_rip_leaf_s = _rip_leaf(r, h(HALL_X0 - .15, ROOF, RIP_DOOR.z - RIP_DOOR_W * .25))
	for p: Vector3 in [Vector3(-88.4, ROOF + 2.6, HALL_Z0 + .05), Vector3(-90.6, ROOF + .3, HALL_Z1 - .05), Vector3(-91.9, ROOF + 1.7, 27.2)]:
		glow_piece(r, h(p.x, p.y, p.z), Vector3(.025, .025, .025), Color(1.0, .08, .05), 4.0)
	span(r, h(HALL_X0 - 6.4, ROOF, HALL_Z0 - .2), h(HALL_X0 - 6.2, HALL_TOP, HALL_Z1 + .2), "#121416", true)

func _slope_rail(r: int, a: Vector3, b: Vector3, hh: float, id: String) -> void:
	var d := b - a
	var n := maxi(2, ceili(Vector2(d.x, d.z).length() / 1.4))
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		pipe(r, p, p + Vector3.UP * hh, .025, id, 6)
	pipe(r, a + Vector3.UP * hh, b + Vector3.UP * hh, .03, id, 6)
	pipe(r, a + Vector3.UP * hh * .5, b + Vector3.UP * hh * .5, .018, id, 5)
	var mid := (a + b) * .5 + Vector3.UP * (hh * .5 + .1)
	solid(r, mid, Vector3(.12, hh + .2, d.length()), Basis.looking_at(d.normalized(), Vector3.UP))

func _rip_leaf(r: int, at: Vector3) -> Node3D:
	var n := AnimatableBody3D.new()
	n.sync_to_physics = false
	n.collision_layer = 2
	n.position = at
	var w: float = RIP_DOOR_W * .5
	var parts := [[Vector3(.14, RIP_DOOR_H, w), Vector3(0, RIP_DOOR_H * .5, 0), "#2c3034"],
		[Vector3(.16, .04, w - .1), Vector3(0, .9, 0), "#16181a"], [Vector3(.16, .04, w - .1), Vector3(0, 2.1, 0), "#16181a"],
		[Vector3(.16, .5, .04), Vector3(0, 1.5, 0), "#16181a"]]
	for p: Array in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		mi.mesh = bm
		mi.position = p[1]
		mi.material_override = mat(str(p[2]))
		n.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(.14, RIP_DOOR_H, w)
	cs.shape = bs
	cs.position = Vector3(0, RIP_DOOR_H * .5, 0)
	n.add_child(cs)
	roots[r].add_child(n)
	return n

# ---------------------------------------------------------------- him

## (every peer, after the building) Doctor Louie, out of sight until the squad is on the roof.
func louie_after(m) -> void:
	var Fig = load("res://scripts/coop/figure.gd")
	louie = Fig.new()
	louie.set_meta("never_prune", true)
	m.add_child(louie)
	var asset := LOUIE_ASSET if ResourceLoader.exists(LOUIE_ASSET) else "res://assets/characters/survivors/hosp_doctor_m.glb"
	louie.setup(asset, world(hv(LOUIE_AT)), "Doctor Louie")
	louie.rotation.y = -PI * .5
	louie.pose("idle")
	louie.visible = false
	louie.process_mode = Node.PROCESS_MODE_DISABLED

func _louie_local() -> Vector3: return local(louie.position) - HO if louie != null else Vector3.INF

func louie_candidate(p: Vector3, flags: Dictionary) -> String:
	if louie == null or not louie.visible: return ""
	if bool(flags.get("hosp_roof", false)) and not bool(flags.get("hosp_louie", false)):
		var l := _louie_local()
		if p.distance_to(l) < 3.4 and absf(p.y - l.y) < 1.6: return "hosp_louie"
	return ""

## (host) Him, from the moment someone is up on the roof to the board.
func louie_host(m, delta: float, who: Array) -> void:
	if louie == null: return
	var f: Dictionary = m.flags
	var at := _louie_local()
	match louie_state:
		"away":
			if bool(f.get("hosp_roof", false)):
				louie_state = "call"
				_put_louie(LOUIE_AT, -PI * .5)
				m.say("Doctor Louie\nHey! Up there! Don't fire that flare!", 7)
				print("INTERIOR_COOP_HOSPITAL louie calls")
		"call":
			louie.pose("idle")
			var near := _nearest(who, at)
			if near.is_finite(): _turn_louie(near, delta)
		"talk":
			louie.pose("idle")
			if m.session.team.has(_talker): _turn_louie(local(m.session.team[_talker].pos) - HO, delta)
			if _talk_q.is_empty() and _talk_wait <= 0.0:
				_flag(m, "hosp_louie_talk")
				louie_state = "lead"
				_louie_i = 1
		"lead":
			# Ahead of the squad, waiting for whoever is furthest back when they fall behind.
			var behind := 0.0
			for lp: Vector3 in who: behind = maxf(behind, Vector2(lp.x - at.x, lp.z - at.z).length())
			if behind > LOUIE_WAIT_AT: _louie_holds = true
			elif behind < LOUIE_GO_AT: _louie_holds = false
			if _louie_holds and _louie_i > 1:
				louie.pose("idle")
				var near := _nearest(who, at)
				if near.is_finite(): _turn_louie(near, delta)
			else:
				var goal: Vector3 = LOUIE_WAY[_louie_i]
				if _step_louie(goal, LOUIE_RUN, delta):
					_louie_i += 1
					if _louie_i >= LOUIE_WAY.size():
						louie_state = "panel"
		"panel":
			if _step_louie(LOUIE_PANEL, LOUIE_PANEL_PACE, delta):
				_flag(m, "hosp_hall")
				louie_state = "work"
				_louie_t = 0.0
		"work":
			louie.pose("idle")
			_turn_louie(LOUIE_PANEL + Vector3(0, 0, 2.0), delta)
			_louie_t += delta
			if _louie_t > 5.0:
				_flag(m, "hosp_ripdoor")
				louie_state = "door"
				_louie_wait = 0.0
		"door":
			louie.pose("idle")
			var near := _nearest(who, at)
			if near.is_finite(): _turn_louie(near, delta)
			_louie_wait += delta
			var all_in := not who.is_empty()
			for lp: Vector3 in who:
				if lp.x > -60.0 or lp.y < ROOF - 1.0: all_in = false
			if (all_in or _louie_wait > 30.0) and _rip_door_t > .9 and _talk_q.is_empty():
				louie_state = "forest"
				_louie_t = -1.0
				_say_all(m, FOREST_TALK, _talker)
		"forest":
			louie.pose("idle")
			var near := _nearest(who, at)
			if near.is_finite(): _turn_louie(near, delta)
			# (The last line stays up a few seconds before the board covers it.)
			if _talk_q.is_empty() and _talk_wait <= 0.0:
				_louie_t = _louie_t + delta if _louie_t >= 0.0 else 0.0
				if _louie_t > 6.5:
					_flag(m, "hosp_rip_talk")
					louie_state = "done"
					m._leave_hospital()
		"done":
			louie.pose("idle")
	if louie_state != "away":
		f.hosp_louie_at = [louie.position.x, louie.position.y, louie.position.z, louie.rotation.y, louie.anim_name]

func louie_talk(m, id: int) -> void:
	m.flags.hosp_louie = true
	louie_state = "talk"
	_say_all(m, LOUIE_TALK, id)
	print("INTERIOR_COOP_HOSPITAL louie talk")

func _nearest(who: Array, at: Vector3) -> Vector3:
	var best := Vector3.INF
	for lp: Vector3 in who:
		if not best.is_finite() or lp.distance_to(at) < best.distance_to(at): best = lp
	return best

func _put_louie(at: Vector3, yaw: float) -> void:
	louie.visible = true
	louie.process_mode = Node.PROCESS_MODE_INHERIT
	louie.position = world(hv(at))
	louie.rotation.y = yaw
	louie.reset_physics_interpolation()

func _turn_louie(to_local: Vector3, delta: float) -> void:
	var d: Vector3 = hv(to_local) - local(louie.position)
	d.y = 0.0
	if d.length() > .3: louie.rotation.y = lerp_angle(louie.rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-4.0 * delta))

## A step toward `goal` (hospital-local, on flat roof or hallway floor); true when there.
func _step_louie(goal: Vector3, speed: float, delta: float) -> bool:
	var at := _louie_local()
	var d := goal - at
	d.y = 0.0
	if d.length() < .25:
		louie.pose("idle")
		return true
	var step := d.normalized() * minf(d.length(), speed * delta)
	louie.position = world(hv(Vector3(at.x + step.x, goal.y, at.z + step.z)))
	louie.rotation.y = lerp_angle(louie.rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-8.0 * delta))
	louie.pose("run" if speed > 2.4 else "walk")
	return false

## (every peer) Where the host has him; the door's leaves sliding apart, its lights from red to cyan.
func louie_sync(flags: Dictionary, delta: float) -> void:
	if louie == null: return
	if not _m.multiplayer.is_server() and flags.has("hosp_louie_at"):
		var a: Array = flags.hosp_louie_at
		var to := Vector3(float(a[0]), float(a[1]), float(a[2]))
		if not louie.visible:
			louie.visible = true
			louie.process_mode = Node.PROCESS_MODE_INHERIT
			louie.position = to
		louie.position = louie.position.lerp(to, 1.0 - exp(-12.0 * delta)) if louie.position.distance_to(to) < 4.0 else to
		louie.rotation.y = lerp_angle(louie.rotation.y, float(a[3]), 1.0 - exp(-10.0 * delta))
		louie.pose(str(a[4]))
	if bool(flags.get("hosp_hall", false)) and not bool(flags.get("hosp_ripdoor", false)) and _rip_screen != null:
		_rip_screen.emission = Color(1.0, .7, .1) if int(Time.get_ticks_msec() / 300) % 2 == 0 else Color(1.0, .15, .1)
	if bool(flags.get("hosp_ripdoor", false)) and _rip_door_t < 1.0:
		if _rip_door_t == 0.0:
			sound(world(hv(RIP_DOOR) + Vector3.UP * 1.5), "res://assets/audio/nichols/arc_buzz.ogg", 4.0, 12.0)
			sound(world(hv(RIP_DOOR) + Vector3.UP * 1.5), "res://assets/audio/sfx/impactMetal_heavy_002.ogg", 4.0, 14.0)
			if _rip_screen != null: _rip_screen.emission = Color(.2, 1.0, .9)
			for g: StandardMaterial3D in _rip_frame_leds: g.emission = Color(.2, .9, 1.0)
		_rip_door_t = move_toward(_rip_door_t, 1.0, delta / 2.4)
		var s := smoothstep(0.0, 1.0, _rip_door_t) * (RIP_DOOR_W * .5 + .1)
		_rip_leaf_n.position = h(HALL_X0 - .15, ROOF, RIP_DOOR.z + RIP_DOOR_W * .25 + s)
		_rip_leaf_s.position = h(HALL_X0 - .15, ROOF, RIP_DOOR.z - RIP_DOOR_W * .25 - s)

## (host, debug) Him and the door as play would have them once the run is past `upto`'s steps.
func louie_settle(m, upto: Array) -> void:
	if louie == null: return
	if "hosp_roof" in upto:
		_put_louie(LOUIE_AT, -PI * .5)
		louie_state = "call"
	if "hosp_louie_talk" in upto:
		m.flags.hosp_louie = true
		louie_state = "lead"
		_louie_i = 1
	if "hosp_hall" in upto:
		_put_louie(LOUIE_PANEL, 0.0)
		louie_state = "work"
		_louie_t = 0.0
	if "hosp_ripdoor" in upto:
		louie_state = "door"
		_rip_door_t = .999
		if _rip_screen != null: _rip_screen.emission = Color(.2, 1.0, .9)
		for g: StandardMaterial3D in _rip_frame_leds: g.emission = Color(.2, .9, 1.0)
	if "hosp_rip_talk" in upto: louie_state = "done"
	if louie_state != "away":
		m.flags.hosp_louie_at = [louie.position.x, louie.position.y, louie.position.z, louie.rotation.y, "idle"]
