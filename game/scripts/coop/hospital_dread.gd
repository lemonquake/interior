extends "res://scripts/coop/hospital_world.gd"
## 0.69: the hospital's dread, between hospital_world.gd (the building) and hospital.gd (the night). Owner (2026-11-26):
## no holes, clean triggers, enough details, enough horror and creepiness, level design that holds up as an AAA game.
## Beats (the host raises a flag; every peer plays it; a debug jump past one lays it down already played):
##  - the lockdown: the public address's chime as the shutters come down; then something comes over the balcony's
##    rail through a pane of its glass into the lobby (`hd_fall`) and the ring light over the lobby starts to die.
##  - the ER: the third bay's curtain is torn aside from behind (`hd_er`).
##  - the back corridor: its far light dies and a gurney rolls out of the dark at the squad (`hd_gurney`); a drawer
##    in the morgue slides open by itself (`hd_morgue`), and what was in it comes out.
##  - the duct: something bangs along it behind the crawler, and the lights back there go out (`hd_vent`).
##  - the quiet third floor: something heavy throws itself at the inside of the laboratory's door every few seconds
##    (`hd_thump`, a count); the corridor's strips flicker with each blow. Once all five things are found: silence.
##    When everyone is up, the floor's own steel hatch rolls over the hidden stair's shaft (the seal: `hosp_f2_shut`).
##  - the laboratory: the red pod at the end knocks when someone stands near it (`hd_pod`); the tanks' glow beats like
##    a heart, slow, then racing while Doctor Lucky is out, and goes dark when he dies.
##  - per peer, unsynced: the nurses' station's monitor beeping, flatlining when someone walks up to it; the operating
##    lamp swinging; a curtain in ward A that moves as if breathed on.
## Plus a pharmacy off the back corridor (its door was a jammed one) and the hospital's furniture of care: wheelchairs,
## oxygen, crash carts, X-ray boxes, screens, bins, exit pictograms (no words), blinds, the laboratory's jars, hood,
## restraint chair and the covered table.

const BEEP := "res://assets/audio/hospital/monitor_beep.wav"
const FLAT := "res://assets/audio/hospital/monitor_flat.wav"
const CHIME := "res://assets/audio/hospital/pa_chime.wav"
const STATIC := "res://assets/audio/hospital/pa_static.wav"
const A := "res://assets/audio/"

## Where (hospital-local).
const ER_X := 18.2
const ER_Z := 17.6
const ER_TRIGGER := Vector3(18.6, 0, 15.6)
const FALL_FROM := Vector3(1.5, F2 + .45, 11.3)
const GURNEY_FROM := Vector3(-11.4, 0, 31.05)
const GURNEY_TO := Vector3(-4.8, 0, 31.4)
const DRAWER_AT := Vector3(6.7, 1.45, 35.33)
const MORGUE_TRIGGER := Vector3(9.0, 0, 31.8)
const NURSE_MONITOR := Vector3(15.0, F2 + 1.3, 15.0)
const HATCH_SHUT_X := -6.95
const HATCH_OPEN_X := .55
const WELL_Z := 34.8
const PHARMACY_DOOR := Vector3(-4.0, 0, 33.0)

var _er_panels: Array = []
var _er_t := -1.0
var _pane: MeshInstance3D
var _shards: GeometryInstance3D
var _gurney: AnimatableBody3D
var _gurney_t := -1.0
var _gurney_sound: AudioStreamPlayer3D
var _drawer: Node3D
var _drawer_t := -1.0
var _ward_panels: Array = []
var _hatch: StaticBody3D
var _hatch_t := -1.0
var _beep: AudioStreamPlayer3D
var _flat_done := false
var _done := {}
var _thumps_seen := 0
var _pods_seen := 0
var _shake_t := 0.0
var _flick_t := 0.0
var _pod_shake := 0.0
var _seq: Array = []
var _clock := 0.0
var _swing := .05
var _swing_v := 0.0
var _swung := false
var _heart_fade := 1.0
var _quiet_flags := {}
## Roots put away on this peer (hospital.gd `_put_away`).
var gone: Array = []
## Host.
var _fall_wait := -1.0
var _thump_wait := 5.0
var _pod_wait := 2.5
## The one that came over the balcony (host; tests/hospital_check.gd follows it down).
var faller = null
## 0.75: the one waiting behind the ER's third curtain.
var _er_one = null

# ---------------------------------------------------------------- build (every peer, before `commit`)

func dread() -> void:
	_er_curtain()
	_balcony_pane()
	_gurney_build()
	_drawer_build()
	_ward_curtain()
	_hatch_build()
	_pharmacy()
	_details_ground()
	_details_upstairs()
	_details_third()
	_details_lab()
	_details_outside()
	_beep = _loop_player(R_F2, hv(NURSE_MONITOR), BEEP, -10.0, 3.0)

## A box mesh of its own (not batched: it moves).
func _part(parent: Node3D, size: Vector3, at: Vector3, id: String, basis := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.transform = Transform3D(basis, at)
	mi.material_override = mat(id)
	mi.visibility_range_end = 70.0
	parent.add_child(mi)
	return mi

func _er_curtain() -> void:
	var n := 7
	for i in n:
		var pivot := Node3D.new()
		pivot.position = h(ER_X - 1.5 + (i + .5) * 3.0 / n, 3.2, ER_Z)
		pivot.rotation.y = .25 if i % 2 == 0 else -.25
		roots[R_F1].add_child(pivot)
		_part(pivot, Vector3(.02, 2.0, .48), Vector3(0, -1.05, 0), CURTAIN, Basis(Vector3.UP, PI * .5))
		_er_panels.append(pivot)

func _balcony_pane() -> void:
	_pane = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(.98, 1.0, .02)
	_pane.mesh = bm
	_pane.position = h(1.5, F2 + .55, 12.05)
	_pane.material_override = mat("glass#9ab0c070")
	roots[R_F2].add_child(_pane)
	# The glass that came down with it: one multimesh (one draw), shown when the pane breaks.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var shard := BoxMesh.new()
	shard.size = Vector3(.1, .006, .08)
	mm.mesh = shard
	mm.instance_count = 26
	for i in 26:
		var on_floor := i < 18
		var at := h(1.5 + rng.randf_range(-1.4, 1.4), .012, rng.randf_range(9.6, 11.9)) if on_floor else h(1.5 + rng.randf_range(-.45, .45), F2 + .012, rng.randf_range(12.2, 12.8))
		var sc := Vector3(rng.randf_range(.4, 1.6), 1.0, rng.randf_range(.4, 1.5))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(sc), at))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat("glass#b8d0e0a0")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 60.0
	mmi.visible = false
	roots[R_LOBBY].add_child(mmi)
	_shards = mmi
	stain(R_LOBBY, "splat_a", h(1.5, 0, 11.0), .4, 1.4, 1.0)

func _gurney_build() -> void:
	_gurney = AnimatableBody3D.new()
	_gurney.sync_to_physics = false
	_gurney.collision_layer = 2
	_gurney.position = hv(GURNEY_FROM)
	_gurney.rotation.y = PI * .5
	roots[R_F1].add_child(_gurney)
	_part(_gurney, Vector3(.62, .06, 1.9), Vector3(0, .8, 0), STEEL)
	_part(_gurney, Vector3(.58, .1, 1.8), Vector3(0, .88, 0), "#8a7a72")
	_part(_gurney, Vector3(.5, .14, .5), Vector3(0, .98, -.6), SHEET)
	for sz in [-.8, .8]:
		_part(_gurney, Vector3(.5, .7, .04), Vector3(0, .42, sz), STEEL)
		for sx in [-.24, .24]: _part(_gurney, Vector3(.05, .1, .1), Vector3(sx, .05, sz), "#141414")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(.62, .9, 1.9)
	cs.shape = bs
	cs.position = Vector3(0, .45, 0)
	_gurney.add_child(cs)
	stain(R_F1, "drag_a", hv(GURNEY_FROM + Vector3(2.4, 0, .2)), PI * .5, 3.0, .35, .7)

func _drawer_build() -> void:
	# The open slot behind the drawer (dark), the drawer itself: its front and the tray, a sheet on the tray.
	bx(R_F1, hv(DRAWER_AT) + Vector3(0, 0, .02), Vector3(.92, .6, .02), "#0a0a0a")
	_drawer = Node3D.new()
	_drawer.position = hv(DRAWER_AT)
	roots[R_F1].add_child(_drawer)
	_part(_drawer, Vector3(1.1, .7, .04), Vector3(0, 0, -.01), "#b8bcc2")
	_part(_drawer, Vector3(.3, .05, .05), Vector3(0, .1, -.05), "#7a7e82")
	_part(_drawer, Vector3(.9, .05, 1.8), Vector3(0, -.28, .9), "#9aa0a6")
	_part(_drawer, Vector3(.7, .16, 1.5), Vector3(.05, -.18, .95), SHEET, Basis(Vector3.UP, .12))

func _ward_curtain() -> void:
	var n := 10
	for i in n:
		if i >= 7: continue
		var pivot := Node3D.new()
		pivot.position = h(-15.8 + (i + .5) * 4.6 / n, C2 - .3, 30.4)
		pivot.rotation.y = .25 if i % 2 == 0 else -.25
		roots[R_F2].add_child(pivot)
		_part(pivot, Vector3(.02, 2.0, .48), Vector3(0, -1.05, 0), CURTAIN, Basis(Vector3.UP, PI * .5))
		_ward_panels.append(pivot)

## The third floor's own hatch: a steel plate in a slot in the annex's east wall, rolled out over the hidden stair's
## shaft once everyone is up (the second floor's seal).
func _hatch_build() -> void:
	_hatch = StaticBody3D.new()
	_hatch.collision_layer = 2
	_hatch.name = "Stair hatch"
	_hatch.position = h(HATCH_OPEN_X, F3 - .045, WELL_Z)
	roots[R_F3].add_child(_hatch)
	_part(_hatch, Vector3(7.5, .1, 2.44), Vector3.ZERO, "#5a5e62")
	_part(_hatch, Vector3(.3, .11, 2.44), Vector3(-3.6, 0, 0), HAZ)
	for k in 6: _part(_hatch, Vector3(.06, .112, 2.3), Vector3(-2.8 + k * 1.1, 0, 0), "#46494c")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(7.5, .1, 2.44)
	cs.shape = bs
	_hatch.add_child(cs)
	cs.disabled = true
	# Its slot in the wall, the motor housing over it.
	bx(R_F3, h(-2.0, F3 + .12, WELL_Z), Vector3(.24, .22, 2.5), "#2a2c2e")
	bx(R_F3, h(-2.2, F3 + 2.6, WELL_Z), Vector3(.3, .4, 1.2), "#5a5e62")
	bx(R_F3, h(-2.2, F3 + .1, 33.55), Vector3(.5, .2, .1), HAZ)

func _pharmacy() -> void:
	# Off the back corridor through what was a jammed door: shelves of the pharmacy, its counter, the dark. One of
	# the few rooms on the ground floor worth the detour: a kit and ammunition (hospital.gd zone "pharmacy").
	var r := R_F1
	wall_z(r, -8, 33, 36, 0, C1, WALL)
	wall_z(r, -1, 33, 36, 0, C1, WALL)
	ceiling(r, -8, -1, 33, 36, C1, CEIL, [[-6.5, -4.5, 34.0, 36.0]])
	# The door, kicked in: its leaf flat inside.
	bx(r, h(-4.3, .04, 34.0), Vector3(1.1, .05, 2.1), "#c8ccd2", false, Basis(Vector3.UP, .2))
	for k in 3: shelf(r, h(-6.9 + k * 2.0, 0, 35.55), 0.0, 1.8, k == 1)
	shelf(r, h(-7.6, 0, 34.3), PI * .5, 1.6)
	desk(r, h(-2.2, 0, 34.0), Vector3(1.4, 1.0, .7), "#d8dce0", "#e8ecf0")
	bx(r, h(-2.2, 1.6, 34.32), Vector3(1.4, 1.1, .02), "glass#c0d0d050", true)
	for i in 30:
		var at := h(rng.randf_range(-7.6, -1.4), .02, rng.randf_range(33.4, 35.2))
		bx(r, at, Vector3(rng.randf_range(.06, .16), rng.randf_range(.04, .1), rng.randf_range(.04, .1)), ["#e8e8e0", "#c8d8e8", "#e8c8c0", "#f0f0f0", "#a8c8a0"][i % 5], false, Basis(Vector3.UP, rng.randf() * TAU))
	# (0.76: over the counter, in the tiles left: under the hole it hung in the air.)
	tube(r, h(-2.1, C1 - .05, 34.2), 3, true, 5.5, .8)
	mess(r, Vector2(-7.6, 33.3), Vector2(-1.4, 35.6), F1, 14, 2)
	dead_spots.append([Vector3(-2.6, 0, 35.2), 83, -2.4, "death_crumple", .9])

# ---------------------------------------------------------------- the furniture of care

func wheelchair(r: int, at: Vector3, yaw: float, tipped := false) -> void:
	var b := Basis(Vector3.UP, yaw)
	# (0.76.0: on its side it rests on a wheel: it was turned about the floor under it and sank half into it.)
	if tipped:
		b = b * Basis(Vector3.FORWARD, 1.5)
		at += Vector3.UP * rest_lift(b, Vector3(-.33, 0, -.36), Vector3(.33, 1.03, .36))
	var up := b.y
	bx(r, at + up * .5, Vector3(.48, .05, .46), "#2a2c30", false, b)
	bx(r, at + b * Vector3(0, .78, -.22), Vector3(.48, .5, .04), "#2a2c30", false, b)
	for sx in [-.29, .29]:
		cyl(r, at + b * Vector3(sx, .3, -.05), .3, .03, "#1a1a1a", b * Basis(Vector3.FORWARD, PI * .5), 12)
		bx(r, at + b * Vector3(sx, .68, .0), Vector3(.03, .03, .44), STEEL, false, b)
		bx(r, at + b * Vector3(sx * .7, .08, .32), Vector3(.05, .1, .05), "#1a1a1a", false, b)
	# (0.74: it stops a body, standing or on its side: it was walked through.)
	if tipped: solid(r, at + b * Vector3(0, .515, 0), Vector3(.62, 1.03, .7), b)
	else: solid(r, at + Vector3(0, .5, 0), Vector3(.62, 1.0, .7), b)

func oxygen(r: int, at: Vector3, lying := false, yaw := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw)
	if lying: b = b * Basis(Vector3.RIGHT, PI * .5)
	cyl(r, at + b.y * .55, .09, 1.1, "#2a7a4a", b, 10)
	cyl(r, at + b.y * 1.14, .05, .1, "#c8c8c0", b, 8)
	# (0.74: a standing cylinder stops a body; one lying down is stepped over.)
	if not lying: solid_cyl(r, at + Vector3(0, .6, 0), .1, 1.2)

func crash_cart(r: int, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	bx(r, at + Vector3(0, .5, 0), Vector3(.75, .95, .55), "#b81e1e", false, b)
	for k in 4: bx(r, at + b * Vector3(0, .2 + k * .2, .28), Vector3(.68, .015, .01), "#7a1010", false, b)
	bx(r, at + Vector3(0, 1.02, 0), Vector3(.5, .12, .35), "#2a2c2e", false, b)
	solid(r, at + Vector3(0, .5, 0), Vector3(.75, 1.0, .55), b)

func extinguisher(r: int, at: Vector3) -> void:
	cyl(r, at, .08, .5, "#b81e1e", Basis.IDENTITY, 10)
	bx(r, at + Vector3(0, .3, 0), Vector3(.06, .08, .06), "#1a1a1a")

func sanitizer(r: int, at: Vector3, yaw: float) -> void:
	bx(r, at, Vector3(.12, .22, .1), "#e8ecf0", false, Basis(Vector3.UP, yaw))
	bx(r, at + Basis(Vector3.UP, yaw) * Vector3(0, -.08, .055), Vector3(.05, .03, .02), "#1d4ea8", false, Basis(Vector3.UP, yaw))

## An exit pictogram over a door: a green panel, the white door and the figure running for it (no words).
func exit_sign(r: int, at: Vector3, yaw: float, mode := 1) -> void:
	var b := Basis(Vector3.UP, yaw)
	var g := glow_piece(r, at, Vector3(.42, .2, .03), Color(.1, .85, .35), 1.4, b)
	lamps.append({"l": null, "e": 0.0, "m": mode, "p": rng.randf() * 10.0, "g": g, "ge": 1.4, "gate": "", "on": -1.0})
	bx(r, at + b * Vector3(.12, 0, .02), Vector3(.07, .13, .01), "#f0f4f0", false, b)
	bx(r, at + b * Vector3(-.06, .02, .02), Vector3(.03, .05, .01), "#f0f4f0", false, b)
	bx(r, at + b * Vector3(-.07, -.04, .02), Vector3(.05, .02, .01), "#f0f4f0", false, b * Basis(Vector3.BACK, .7))
	bx(r, at + b * Vector3(-.05, .065, .02), Vector3(.025, .025, .01), "#f0f4f0", false, b)

func biobin(r: int, at: Vector3, yaw := 0.0) -> void:
	bx(r, at + Vector3(0, .32, 0), Vector3(.42, .64, .42), "#d6b21c", true, Basis(Vector3.UP, yaw))
	bx(r, at + Vector3(0, .66, 0), Vector3(.44, .05, .44), "#b8961a", false, Basis(Vector3.UP, yaw))

## An X-ray light box on a wall (facing `yaw`): a cold white panel, the film's dark ribs on it, or dead.
func lightbox(r: int, at: Vector3, yaw: float, mode: int) -> void:
	var b := Basis(Vector3.UP, yaw)
	bx(r, at, Vector3(.75, .55, .05), "#d8dce0", false, b)
	if mode < 0:
		bx(r, at + b * Vector3(0, 0, .03), Vector3(.62, .44, .01), "#3a3e42", false, b)
		return
	var g := glow_piece(r, at + b * Vector3(0, 0, .03), Vector3(.62, .44, .01), Color(.85, .92, 1.0), 1.6, b)
	lamps.append({"l": null, "e": 0.0, "m": mode, "p": rng.randf() * 10.0, "g": g, "ge": 1.6, "gate": "", "on": -1.0})
	for k in 5: bx(r, at + b * Vector3(-.04, .14 - k * .07, .04), Vector3(.36 - absf(k - 2) * .05, .025, .005), "#30343a", false, b * Basis(Vector3.BACK, .15 * (k - 2)))
	bx(r, at + b * Vector3(-.04, 0, .041), Vector3(.03, .34, .005), "#30343a", false, b)

func screen_fold(r: int, at: Vector3, yaw: float) -> void:
	for k in 3:
		var b := Basis(Vector3.UP, yaw + (.5 if k % 2 == 0 else -.5))
		var c := at + Basis(Vector3.UP, yaw) * Vector3((k - 1) * .62, 0, 0)
		bx(r, c + Vector3(0, .95, 0), Vector3(.64, 1.5, .02), "fabric_pattern_07|#8aa0a0", false, b)
		bx(r, c + Vector3(0, .95, 0), Vector3(.68, 1.56, .015), STEEL, false, b)
		solid(r, c + Vector3(0, .9, 0), Vector3(.68, 1.66, .05), b)

func linen_cart(r: int, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	bx(r, at + Vector3(0, .55, 0), Vector3(.9, .7, .6), "#3a5a8a", false, b)
	bx(r, at + Vector3(0, .95, 0), Vector3(.8, .2, .5), "#e8e4dc", false, b * Basis(Vector3.RIGHT, .1))
	solid(r, at + Vector3(0, .5, 0), Vector3(.9, 1.0, .6), b)

func blinds(r: int, x: float, z: float, y0: float, w: float, hgt: float, raised := 0.0) -> void:
	var n := int(hgt / .11)
	for k in n:
		var y := y0 + hgt - k * .11
		if y < y0 + raised: break
		bx(r, h(x, y, z), Vector3(w, .012, .05), "#d8dad8", false, Basis(Vector3.RIGHT, .5))

func _details_ground() -> void:
	var r := R_LOBBY
	wheelchair(r, h(6.8, 0, 9.8), .6, true)
	wheelchair(r, h(-8.6, 0, 1.6), 2.0)
	oxygen(r, h(3.4, .1, 7.4), true, 1.1)
	extinguisher(r, h(9.8, .95, 14.2))
	sanitizer(r, h(9.86, 1.3, 2.6), -PI * .5)
	sanitizer(r, h(-9.86, 1.3, 2.6), PI * .5)
	exit_sign(r, h(9.86, 3.5, 8.0), -PI * .5)
	exit_sign(r, h(0, 3.45, 15.86), PI, 3)
	for k in 3: iv_pole(r, h(-2.6 + k * .8, 0, 13.4 + (k % 2) * .4))
	r = R_F1
	wheelchair(r, h(12.4, 0, 9.3), -1.0)
	linen_cart(r, h(15.6, 0, 6.9), 0.1)
	crash_cart(r, h(11.3, 0, 14.6), 1.4)
	oxygen(r, h(23.4, 0, 10.8))
	oxygen(r, h(23.1, 0, 11.2))
	lightbox(r, h(23.82, 1.7, 13.4), -PI * .5, 2)
	lightbox(r, h(23.82, 1.7, 14.3), -PI * .5, -1)
	screen_fold(r, h(21.4, 0, 16.5), .3)
	biobin(r, h(10.6, 0, 20.4))
	exit_sign(r, h(22.0, 2.75, 20.85), PI)
	# The back corridor and the way to the stairwell.
	wheelchair(r, h(14.0, 0, 30.7), PI, true)
	oxygen(r, h(1.0, .1, 32.4), true, .4)
	linen_cart(r, h(-10.4, 0, 32.45), PI * .5)
	exit_sign(r, h(-15.86, 2.75, 31.5), PI * .5)
	sanitizer(r, h(2.0, 1.3, 30.14), 0.0)
	extinguisher(r, h(-15.8, .95, 30.4))
	r = R_F1
	exit_sign(r, h(-16.14, F2 + 2.55, 23.3), -PI * .5, 2)

func _details_upstairs() -> void:
	var r := R_F2
	wheelchair(r, h(-1.0, F2, 24.2), 1.2)
	wheelchair(r, h(18.6, F2, 22.6), -.4, true)
	exit_sign(r, h(-15.86, F2 + 2.55, 23.3), PI * .5, 2)
	extinguisher(r, h(-15.8, F2 + .95, 21.6))
	sanitizer(r, h(-11.0, F2 + 1.3, 21.16), 0.0)
	sanitizer(r, h(12.0, F2 + 1.3, 24.86), PI)
	for x in [-14.0, 9.0]: biobin(r, h(x, F2, 24.4))
	# The nurses' station: a medicine trolley, a chart rack, blood on the counter.
	bx(r, h(13.0, F2 + .5, 16.7), Vector3(.6, .9, .45), "#e8ecf0", false, Basis(Vector3.UP, .3))
	for k in 6: bx(r, h(13.0 + (k % 3 - 1) * .15, F2 + .99, 16.7 + (k / 3 - .5) * .14), Vector3(.05, .08, .05), ["#e8e8e0", "#d8a040", "#c8d8e8"][k % 3], false)
	solid(r, h(13.0, F2 + .5, 16.7), Vector3(.6, .9, .45), Basis(Vector3.UP, .3))
	stain(r, "splat_a", h(15.4, F2 + 1.08, 15.0), .9, .8, .5)
	# The wards: screens, oxygen, bins, a bag of blood still on its stand.
	screen_fold(r, h(-12.0, F2, 27.0), 1.6)
	oxygen(r, h(-15.4, F2, 33.6))
	oxygen(r, h(5.4, F2, 26.0))
	biobin(r, h(5.4, F2, 30.6))
	for k in 3: bx(r, h(-.48 + k * 3.0, F2 + 1.62, 34.6), Vector3(.14, .22, .04), "#5a0a0a")
	# The theatre: the anaesthesia machine, oxygen, the sheets.
	bx(r, h(13.9, F2 + .7, 29.0), Vector3(.6, 1.4, .6), "#c8ccd0", true)
	var g := glow_piece(r, h(13.58, F2 + 1.2, 29.0), Vector3(.02, .25, .35), Color(.3, 1.0, .6), 1.0, Basis(Vector3.UP, PI * .5))
	lamps.append({"l": null, "e": 0.0, "m": 6, "p": 2.0, "g": g, "ge": 1.0, "gate": "", "on": -1.0})
	oxygen(r, h(14.4, F2, 30.0))
	bx(r, h(9.6, F2 + .05, 32.8), Vector3(1.4, .06, .9), "#a88078", false, Basis(Vector3.UP, .6))

func _details_third() -> void:
	var r := R_F3
	# The corridor: the lab coat dropped by the dead man, papers trailed to the laboratory's door, a fallen chair.
	bx(r, h(-20.3, F3 + .04, 24.7), Vector3(.6, .05, 1.0), "#eceeee", false, Basis(Vector3.UP, .5))
	litter(r, h(-6.0, F3, 24.0), Vector2(9.0, .9), 36, ["#f0f0ec", "#e8e4d8", "#f4f4f4"])
	chairs(r, h(-9.0, F3, 24.6), 1, 2.1, 1)
	exit_sign(r, h(-23.82, F3 + 2.6, 24.0), PI * .5)
	bx(r, h(-23.81, F3 + 1.4, 22.6), Vector3(.04, .16, .12), "#b81e1e")
	sanitizer(r, h(-18.0, F3 + 1.3, 22.16), 0.0)
	# Blinds behind the rooms' windows (some down, some half up, most left open).
	blinds(r, -22.4, 21.82, F3 + .9, 2.1, 1.4, 0.0)
	blinds(r, -12.2, 21.82, F3 + .9, 2.3, 1.4, .8)
	blinds(r, -4.0, 21.82, F3 + .9, 2.5, 1.4, .5)
	blinds(r, -14.8, 26.18, F3 + .9, 2.9, 1.4, .9)
	blinds(r, -10.0, 26.18, F3 + .9, 2.3, 1.4, 0.0)
	# The director's office: pictures in dark frames (faces turned to the wall), a dead plant, a coat on its hook.
	for k in 2: bx(r, h(-23.84, F3 + 1.7, 28.4 + k * 1.4), Vector3(.03, .6, .8), "#2a2420")
	cyl(r, h(-12.8, F3 + .2, 35.2), .2, .4, "#6a4a3a", Basis.IDENTITY, 10)
	for k in 5: bx(r, h(-12.8 + rng.randf_range(-.15, .15), F3 + .6, 35.2 + rng.randf_range(-.15, .15)), Vector3(.03, .45, .03), "#5a4a2a", false, Basis(Vector3.FORWARD, rng.randf_range(-.5, .5)))
	pipe(r, h(-23.2, F3, 34.8), h(-23.2, F3 + 1.8, 34.8), .02, "#2a2420", 6)
	# (0.76: the stand solid, the coat on it soft.)
	solid_cyl(r, h(-23.2, F3 + .9, 34.8), .06, 1.8)
	bx(r, h(-23.2, F3 + 1.3, 34.8), Vector3(.45, 1.0, .2), "#eceeee")
	# The break room (seen only through the corridor's glass): its table, the coffee, the water, one of them on the floor.
	desk(r, h(1.0, F3, 30.0), Vector3(1.8, .74, .9), "#e8ecf0", "#c8ccd0")
	chairs(r, h(1.0, F3, 31.0), 2, PI, 1)
	chairs(r, h(1.0, F3, 29.0), 2, 0.0)
	# (0.76: the coffee machine and the water cooler solid: walked through.)
	bx(r, h(3.6, F3 + .5, 27.0), Vector3(.5, 1.0, .5), "#2a2c2e", true)
	solid_cyl(r, h(3.6, F3 + .82, 34.8), .18, 1.64)
	bx(r, h(3.6, F3 + 1.1, 27.0), Vector3(.3, .2, .3), "#e8e8e0")
	cyl(r, h(3.6, F3 + .6, 34.8), .18, 1.2, "#d8dce0", Basis.IDENTITY, 10)
	cyl(r, h(3.6, F3 + 1.45, 34.8), .16, .4, "glass#80a8d0a0", Basis.IDENTITY, 10)
	lamp(r, h(1.0, C3 - .03, 30.0), Color(.9, .96, 1.0), .5, 6.0, 3, Vector3(1.2, .03, .3), "", true)
	dead_spots.append([Vector3(1.4, F3, 32.6), 78, 2.6, "death_fwd", .95])
	# The server room's floor: its cables pulled out.
	for k in 6: bx(r, h(-3.5 + k * .9, F3 + .02, 16.7 + sin(k) * .4), Vector3(.9, .03, .05), "#121212", false, Basis(Vector3.UP, rng.randf_range(-.6, .6)))

func _details_lab() -> void:
	var r := R_LAB
	for at: Vector3 in [Vector3(5.0, F3, 13.0), Vector3(23.0, F3, 32.6), Vector3(22.8, F3, 12.8)]: biobin(r, h(at.x, at.y, at.z))
	# Shelves of jars along the west wall, things floating in them.
	for k in 2:
		var z := 14.0 + k * 3.4
		shelf(r, h(4.5, F3, z), PI * .5, 2.6)
		for j in 9:
			var at := h(4.5, F3 + .32 + (j % 3) * .9, z - 1.0 + (j / 3) * .95)
			cyl(r, at, .11, .3, "glass#b8e0d870", Basis.IDENTITY, 10)
			bx(r, at + Vector3(0, -.02, 0), Vector3(.1, .12, .09), ["#8a5a5a", "#a87a70", "#6a4a4a"][j % 3], false, Basis(Vector3.UP, j))
	# The fume hood on the east wall, its sash half down, lit.
	bx(r, h(23.4, F3 + 1.0, 18.0), Vector3(1.0, 2.0, 1.8), "#e8ecf0", true)
	bx(r, h(22.88, F3 + 1.5, 18.0), Vector3(.02, .7, 1.6), "glass#c0d8e060")
	var hood := glow_piece(r, h(23.2, F3 + 1.85, 18.0), Vector3(.4, .02, 1.4), Color(.9, .95, 1.0), 1.4)
	lamps.append({"l": null, "e": 0.0, "m": 2, "p": 4.0, "g": hood, "ge": 1.4, "gate": "", "on": -1.0})
	solid(r, h(23.4, F3 + 1.0, 18.0), Vector3(1.0, 2.0, 1.8))
	# The restraint chair facing the tanks, its straps cut, the floor under it.
	var rc := h(18.2, F3, 29.2)
	var b := Basis(Vector3.UP, 2.4)
	bx(r, rc + Vector3(0, .5, 0), Vector3(.6, .08, .6), "#3a3e42", false, b)
	bx(r, rc + b * Vector3(0, 1.0, -.28), Vector3(.6, 1.0, .08), "#3a3e42", false, b)
	for sx in [-.32, .32]:
		bx(r, rc + b * Vector3(sx, .72, 0), Vector3(.06, .06, .5), "#3a3e42", false, b)
		bx(r, rc + b * Vector3(sx, .75, .05), Vector3(.08, .03, .1), "#2a1a14", false, b)
	for k in 4: bx(r, rc + b * Vector3(0, .25, .05 * k), Vector3(.08, .5, .08), STEEL, false, b)
	# (0.76.0: its seat and its back boxed apart: one 1.2 m box stood over the seat, nothing drawn in it.)
	solid(r, rc + Vector3(0, .27, 0), Vector3(.64, .54, .64), b)
	solid(r, rc + b * Vector3(0, 1.0, -.28), Vector3(.64, 1.0, .1), b)
	stain(r, "pool_big", rc + Vector3(0, .01, 0), .2, 1.4, 1.2)
	# The covered table: a sheet over what is on it.
	for p: Array in [[Vector3(0, 1.02, -1.1), Vector3(.34, .2, .3)], [Vector3(0, 1.0, -.4), Vector3(.5, .18, .9)], [Vector3(0, .98, .5), Vector3(.42, .14, .9)], [Vector3(0, 1.0, 1.15), Vector3(.36, .16, .24)]]:
		bx(r, h(20.5, 0, 30.0) + Vector3(0, F3, 0) + p[0], p[1], "#d8d4c8")
	bx(r, h(20.5, F3 + .93, 30.0), Vector3(.86, .02, 2.6), "#d8d4c8")
	stain(r, "splat_a", h(20.7, F3 + .945, 30.6), .3, .5, .35)
	# The cables from the pods to the tanks, across the floor.
	for k in 7:
		var x := 6.0 + k * 2.6
		var a := h(x, F3 + .03, 33.4)
		var t := h(14.0 + (x - 14.0) * .3, F3 + .03, 27.0)
		bar(r, a, t, .06, "#121212")

func _details_outside() -> void:
	var r := R_OUT
	# The police tape between the barricades and the cars, cones, a tarp under the bags, a stretcher on its side.
	for seg: Array in [[Vector3(-12.3, .9, -2.2), Vector3(-14.0, .9, -11.0)], [Vector3(12.3, .9, -2.2), Vector3(14.0, .9, -12.6)], [Vector3(-9.7, .9, -2.2), Vector3(-7.0, .9, -4.6)]]:
		bar(r, h(seg[0].x, seg[0].y, seg[0].z), h(seg[1].x, seg[1].y, seg[1].z), .02, YELLOW)
	for at: Vector3 in [Vector3(-20.0, 0, -14.0), Vector3(-18.6, 0, -15.6), Vector3(19.4, 0, -15.0), Vector3(3.6, 0, -9.0), Vector3(-3.0, 0, -10.4)]:
		cyl(r, h(at.x, .25, at.z), .14, .5, "#e0601a", Basis.IDENTITY, 8)
		solid(r, h(at.x, .25, at.z), Vector3(.28, .5, .28))
		bx(r, h(at.x, .02, at.z), Vector3(.36, .04, .36), "#e0601a")
	bx(r, h(-16.2, .01, -3.0), Vector3(5.6, .01, 2.2), "#2a4a8a", false, Basis(Vector3.UP, .05))
	gurney(r, h(-11.8, 0, -5.4), 2.2, true)
	litter(r, h(-6.0, 0, -5.0), Vector2(4.0, 2.0), 14, ["#c8e0e8", "#e8e8e0", "#1d4ea8", "#e8d8d0"])

# ---------------------------------------------------------------- the host

## 0.75: a beat's infected is placed to wait (`mission.spawn_lurker`): made exactly at its spot, but only when nobody
## sees that spot (owner: never one made in front of you); `then` gets it once it is.
func _dread_spawn(m, at: Vector3, kind: int, snap := true, awake := true, then := Callable(), clear_r := -1.0) -> void:
	var wp: Vector3 = world(hv(at))
	if snap:
		var g: Vector3 = m.ground(wp + Vector3.UP * .4)
		if g.is_finite(): wp = g
	m.spawn_lurker(wp, kind, not awake, func(z) -> void:
		z.set_meta("never_prune", true)
		if awake: z.asleep = false
		else:
			z.idle_mode = "wander"
			z.wander_wait = 99999.0
			z.home = z.position
		if then.is_valid(): then.call(z), clear_r)

func _raise(m, key: String) -> bool:
	if bool(m.flags.get(key, false)): return false
	m.flags[key] = true
	print("INTERIOR_COOP_HOSPITAL dread ", key)
	return true

## (host, from host_tick) `who`: the humans' hospital-local spots (everyone's when there are no humans).
func dread_host(m, delta: float, who: Array) -> void:
	var f: Dictionary = m.flags
	# The lockdown, then the one over the balcony.
	if bool(f.get("hosp_shut", false)) and not bool(f.get("hd_fall", false)):
		if _fall_wait < 0.0: _fall_wait = 4.6
		_fall_wait -= delta
		if _fall_wait <= 0.0 and _raise(m, "hd_fall"):
			_dread_spawn(m, FALL_FROM, [83, 85, 76][rng.randi() % 3], false, true, func(z) -> void: faller = z)
	# 0.75: the ER's third bay has its one from the lockdown on, standing behind the curtain (made unseen), woken when
	# someone comes to the bay.
	if bool(f.get("hosp_shut", false)) and not bool(f.get("hd_er_placed", false)) and not bool(f.get("hd_er", false)):
		f.hd_er_placed = true
		_dread_spawn(m, Vector3(17.3, 0, 18.1), 83, true, bool(f.get("hd_er", false)), func(z) -> void:
			z.rotation.y = PI * .5
			_er_one = z
			if bool(m.flags.get("hd_er", false)): z.asleep = false)
	for lp: Vector3 in who:
		if lp.y < 2.5:
			if not bool(f.get("hd_er", false)) and lp.distance_to(ER_TRIGGER) < 3.0 and _raise(m, "hd_er"):
				if _er_one != null and is_instance_valid(_er_one) and not _er_one.dead: _er_one.asleep = false
				# (Already put down, or never made: one behind the curtain the moment nobody sees through it.)
				else: _dread_spawn(m, Vector3(17.3, 0, 18.1), 83, true, true, func(z) -> void: _er_one = z, 0.0)
			if not bool(f.get("hd_gurney", false)) and lp.x > -1.0 and lp.x < 7.0 and lp.z > 30.0 and lp.z < 33.0:
				_raise(m, "hd_gurney")
			if not bool(f.get("hd_morgue", false)) and lp.distance_to(MORGUE_TRIGGER) < 2.6 and _raise(m, "hd_morgue"):
				_dread_spawn(m, Vector3(6.6, 0, 33.6), 86)
		if not bool(f.get("hd_vent", false)) and lp.y > 6.6 and lp.y < 8.3 and lp.x > -20.0 and lp.x < -7.0 and absf(lp.z - DUCT_Z) < .7:
			_raise(m, "hd_vent")
	# The third floor: blows on the inside of the laboratory's door while anyone is up there, until all five are found.
	if bool(f.get("hosp_third", false)) and not bool(f.get("hosp_items", false)):
		var up := false
		for lp: Vector3 in who:
			if lp.y > 8.2 and lp.y < 12.0 and lp.x < 4.0: up = true
		if up:
			_thump_wait -= delta
			if _thump_wait <= 0.0:
				_thump_wait = rng.randf_range(7.5, 13.0)
				f.hd_thump = int(f.get("hd_thump", 0)) + 1
	# The laboratory: his pod knocks when someone stands near it (faster while the doctor tells it).
	if bool(f.get("lab_open", false)) and not bool(f.get("lucky_out", false)):
		var near := false
		for lp: Vector3 in who:
			if lp.y > 8.0 and lp.distance_to(POD_LUCKY) < 6.5: near = true
		if near or bool(f.get("hosp_lab_clear", false)):
			_pod_wait -= delta
			if _pod_wait <= 0.0:
				_pod_wait = rng.randf_range(2.2, 3.6) if bool(f.get("hosp_lab_clear", false)) else rng.randf_range(3.5, 6.5)
				f.hd_pod = int(f.get("hd_pod", 0)) + 1

## (host, debug) The beats behind a jump's spot laid down as already played.
func dread_settle(m, upto: Array) -> void:
	var f: Dictionary = m.flags
	var behind := {"hosp_inside": ["hd_fall"], "hosp_upstairs": ["hd_er", "hd_gurney", "hd_morgue"], "hosp_records": ["hd_vent"]}
	for k: String in upto:
		for key: String in behind.get(k, []):
			f[key] = true
			_quiet_flags[key] = true
	if "hosp_inside" in upto:
		_fall_wait = 0.0
		_quiet_flags["shut"] = true
	if "hosp_upstairs" in upto: _quiet_flags["f1"] = true
	if "hosp_third" in upto: _quiet_flags["hatch"] = true
	if "hosp_items" in upto: _quiet_flags["items"] = true

# ---------------------------------------------------------------- every peer

## The flags the lamps read: the mission's, with this peer's own flicker on the third floor's strips.
func dread_flags(flags: Dictionary) -> Dictionary:
	if _flick_t <= 0.0: return flags
	var lf := flags.duplicate()
	lf["hd_flick"] = true
	return lf

func _once(key: String) -> bool:
	if _done.has(key): return false
	_done[key] = true
	return true

func _at(local_at: Vector3, path: String, volume := 0.0, unit := 10.0, quiet := false) -> void:
	if quiet: return
	sound(world(hv(local_at)), A + path if not path.begins_with("res://") else path, volume, unit)

var _first_sync := true

func dread_sync(flags: Dictionary, delta: float, viewer: Vector3) -> void:
	_clock += delta
	var v := local(viewer) - HO if viewer.is_finite() else Vector3.INF
	# (A peer that comes in after a beat (a late join, a jump) lays it down as played, without its sounds.)
	if _first_sync:
		_first_sync = false
		for pair: Array in [["hosp_shut", "shut"], ["hd_fall", "hd_fall"], ["hd_er", "hd_er"], ["hd_gurney", "hd_gurney"], ["hd_morgue", "hd_morgue"], ["hd_vent", "hd_vent"], ["hosp_f1_shut", "f1"], ["hosp_f2_shut", "hatch"], ["hosp_items", "items"]]:
			if bool(flags.get(pair[0], false)): _quiet_flags[pair[1]] = true
		_thumps_seen = int(flags.get("hd_thump", 0))
		_pods_seen = int(flags.get("hd_pod", 0))
	# --- one-off beats
	if bool(flags.get("hosp_shut", false)) and _once("shut"):
		var q := _quiet_flags.has("shut")
		_at(Vector3(0, 7.4, 6.5), CHIME, -2.0, 14.0, q)
		_at(Vector3(16.0, 3.2, 8.0), CHIME, -8.0, 10.0, q)
	if bool(flags.get("hd_fall", false)) and _once("fall"):
		var q := _quiet_flags.has("hd_fall")
		if is_instance_valid(_pane): _pane.visible = false
		if is_instance_valid(_shards): _shards.visible = true
		_at(Vector3(1.5, F2 + .6, 12.05), "sfx/hit_glass.ogg", 6.0, 12.0, q)
		_at(Vector3(1.5, F2 + .6, 11.8), "zombies/scream_2.ogg", 2.0, 14.0, q)
		if not ring_lamp.is_empty(): ring_lamp["m"] = 3
	if bool(flags.get("hd_er", false)) and _once("er"):
		_er_t = 0.0 if not _quiet_flags.has("hd_er") else 9.0
		_at(Vector3(ER_X, 1.4, ER_Z), "zombies/tear_1.ogg", 4.0, 9.0, _quiet_flags.has("hd_er"))
		_at(Vector3(ER_X, 1.4, ER_Z + .6), "zombies/growl_3.ogg", 2.0, 10.0, _quiet_flags.has("hd_er"))
	if bool(flags.get("hd_gurney", false)) and _once("gurney"):
		var q := _quiet_flags.has("hd_gurney")
		_gurney_t = 0.0 if not q else 9.0
		_at(Vector3(-13.0, 3.3, 31.5), "nichols/switch_click.ogg", 4.0, 10.0, q)
		_at(Vector3(-13.0, 3.3, 31.5), "nichols/arc_buzz.ogg", 0.0, 8.0, q)
		_at(Vector3(-14.5, 1.0, 31.6), "zombies/growl_1.ogg", -2.0, 10.0, q)
		if not q and is_instance_valid(_gurney):
			_gurney_sound = AudioStreamPlayer3D.new()
			_gurney_sound.stream = load(A + "siege/scrape.ogg")
			_gurney_sound.volume_db = -4.0
			_gurney_sound.unit_size = 8.0
			_gurney_sound.pitch_scale = 1.3
			_gurney.add_child(_gurney_sound)
			_gurney_sound.play()
	if bool(flags.get("hd_morgue", false)) and _once("morgue"):
		var q := _quiet_flags.has("hd_morgue")
		_drawer_t = 0.0 if not q else 9.0
		_at(DRAWER_AT, "sfx/drawer_open.ogg", 6.0, 8.0, q)
		_at(DRAWER_AT, "sfx/impactMetal_light_000.ogg", 0.0, 8.0, q)
		if not morgue_lamp.is_empty(): morgue_lamp["m"] = 3
	if bool(flags.get("hd_vent", false)) and _once("vent") and not _quiet_flags.has("hd_vent"):
		_seq = [[_clock + .2, "siege/bang_c.ogg", Vector3(DUCT_X, 7.5, 23.5), 0.0, 8.0], [_clock + 1.5, "sfx/impactMetal_heavy_002.ogg", Vector3(DUCT_X, 7.5, 27.0), 2.0, 8.0],
			[_clock + 2.5, "siege/bang_a.ogg", Vector3(DUCT_X, 7.5, 29.8), 2.0, 8.0], [_clock + 3.1, "siege/scrape.ogg", Vector3(-21.2, 7.5, DUCT_Z), -2.0, 8.0],
			[_clock + 4.4, "zombies/groan_2.ogg", Vector3(DUCT_X, 7.5, 27.5), -6.0, 8.0]]
	if bool(flags.get("hosp_f1_shut", false)) and _once("f1"):
		_at(Vector3(0, C2 - .1, 23.0), STATIC, -4.0, 10.0, _quiet_flags.has("f1"))
	if bool(flags.get("hosp_f2_shut", false)) and _once("hatch"):
		_hatch_t = 0.0 if not _quiet_flags.has("hatch") else 9.0
		if is_instance_valid(_hatch): (_hatch.get_child(_hatch.get_child_count() - 1) as CollisionShape3D).disabled = false
		_at(Vector3(-2.2, F3 + 2.6, WELL_Z), "siege/rattle.ogg", 2.0, 10.0, _quiet_flags.has("hatch"))
		_at(Vector3(-2.2, F3 + 2.6, WELL_Z), STATIC, -8.0, 8.0, _quiet_flags.has("hatch"))
	if bool(flags.get("hosp_items", false)) and _once("items"):
		_at(Vector3(-10.0, C3 - .1, 24.0), STATIC, -2.0, 12.0, _quiet_flags.has("items"))
	# --- counted beats
	var thumps := int(flags.get("hd_thump", 0))
	if thumps > _thumps_seen:
		_thumps_seen = thumps
		if v.is_finite() and v.y > 8.0 and v.y < 13.0:
			_at(BIG_DOOR + Vector3(.4, 2.2, 0), "sfx/impactMetal_heavy_00%d.ogg" % (thumps % 3), 4.0, 12.0)
			_at(BIG_DOOR + Vector3(.6, 1.2, 0), "siege/bang_b.ogg", -2.0, 10.0)
			if thumps % 3 == 2: _at(BIG_DOOR + Vector3(2.0, 1.6, 0), "zombies/growl_2.ogg", -8.0, 9.0)
			_shake_t = .45
			_flick_t = .22
	var pods := int(flags.get("hd_pod", 0))
	if pods > _pods_seen:
		_pods_seen = pods
		if v.is_finite() and v.y > 8.0:
			_at(POD_LUCKY + Vector3(0, 1.4, -.6), "siege/bang_a.ogg", 0.0, 8.0)
			if pods % 2 == 0: _at(POD_LUCKY + Vector3(0, 1.4, -.6), "sfx/hit_glass.ogg", -10.0, 6.0)
			_pod_shake = .4
	# --- what moves
	_animate(flags, delta, v)

func _animate(flags: Dictionary, delta: float, v: Vector3) -> void:
	_flick_t = maxf(0.0, _flick_t - delta)
	# The ER's curtain thrown aside: panels swung out, two torn down.
	if _er_t >= 0.0 and _er_t < 9.5:
		_er_t += delta
		var k := clampf(_er_t / .35, 0.0, 1.0)
		for i in _er_panels.size():
			var p: Node3D = _er_panels[i]
			if not is_instance_valid(p): continue
			var settle := 1.1 + .4 * sin(i * 1.7)
			var swing := lerpf(0.0, settle, k) + (sin(_er_t * 9.0 + i) * exp(-_er_t * 2.5) * .5 if _er_t < 3.0 else 0.0)
			p.rotation.x = swing * (1.0 if i % 2 == 0 else .7)
			if i in [2, 3] and _er_t > .3:
				p.rotation.x = PI * .5
				p.position.y = lerpf(p.position.y, h(0, .1, 0).y, minf(1.0, delta * 10.0))
	# The gurney rolling out of the dark, slowing, bumping to a stop.
	if _gurney_t >= 0.0 and _gurney_t < 9.5 and is_instance_valid(_gurney):
		_gurney_t += delta
		var k := clampf(_gurney_t / 2.8, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 2.6)
		_gurney.position = hv(GURNEY_FROM.lerp(GURNEY_TO, e))
		_gurney.rotation.y = PI * .5 + sin(e * PI) * .18
		if k >= 1.0 and is_instance_valid(_gurney_sound) and _gurney_sound.playing:
			_gurney_sound.stop()
			sound(_gurney.global_position + Vector3.UP * .8, A + "sfx/impactMetal_light_001.ogg", -2.0, 8.0)
	# The morgue's drawer sliding out.
	if _drawer_t >= 0.0 and _drawer_t < 9.5 and is_instance_valid(_drawer):
		_drawer_t += delta
		var k := clampf(_drawer_t / .7, 0.0, 1.0)
		_drawer.position = hv(DRAWER_AT) + Vector3(0, 0, -1.25 * (1.0 - pow(1.0 - k, 3.0)))
	# The hatch rolling over the shaft.
	if _hatch_t >= 0.0 and _hatch_t < 9.5 and is_instance_valid(_hatch):
		_hatch_t += delta
		var k := clampf(_hatch_t / 2.6, 0.0, 1.0)
		_hatch.position = h(lerpf(HATCH_OPEN_X, HATCH_SHUT_X, smoothstep(0.0, 1.0, k)), F3 - .045, WELL_Z)
		if k >= 1.0 and _hatch_t < 9.0:
			_hatch_t = 9.6
			_at(Vector3(-6.95, F3 + .2, WELL_Z), "sfx/impactMetal_heavy_001.ogg", 4.0, 12.0)
	# Ward A's curtain, breathing.
	if roots[R_F2].visible and not (R_F2 in gone):
		for i in _ward_panels.size():
			var p: Node3D = _ward_panels[i]
			p.rotation.x = .06 * sin(_clock * .9 + i * .5) * (.6 + .4 * sin(_clock * .23))
		# The operating lamp: swinging on its arm (it was knocked when someone came in; it never quite stops).
		if is_instance_valid(surgical_pivot):
			if not _swung and v.is_finite() and v.distance_to(Vector3(10.5, F2, 30.0)) < 4.5:
				_swung = true
				_swing_v = 1.1
				_at(Vector3(10.5, C2 - .2, 31.0), "siege/scrape.ogg", -14.0, 5.0)
			_swing_v += (-9.8 / .9 * sin(_swing)) * delta
			_swing_v *= exp(-.18 * delta)
			_swing += _swing_v * delta
			if absf(_swing) < .03 and absf(_swing_v) < .05: _swing_v = .12
			surgical_pivot.rotation.x = _swing
			surgical_pivot.rotation.z = _swing * .35
		# The nurses' station's monitor: steady, then flat when someone walks up to it.
		if is_instance_valid(_beep) and not _flat_done and v.is_finite() and v.distance_to(NURSE_MONITOR) < 3.2:
			_flat_done = true
			_beep.stop()
			_at(NURSE_MONITOR, FLAT, -6.0, 3.0)
	elif is_instance_valid(_beep) and _beep.playing and R_F2 in gone:
		_beep.stop()
	# The laboratory's door taking the blows from inside.
	if _shake_t > 0.0 and not bool(flags.get("lab_open", false)) and is_instance_valid(big_door_n):
		_shake_t = maxf(0.0, _shake_t - delta)
		var j := sin(_shake_t * 70.0) * _shake_t * .05
		big_door_n.position = h(4.0 + j, F3, 25.0)
		big_door_s.position = h(4.0 + j * .7, F3, 23.0)
	# His pod knocking, the tanks beating with his heart.
	if roots[R_LAB].visible:
		if _pod_shake > 0.0 and is_instance_valid(lucky_pod_glass):
			_pod_shake = maxf(0.0, _pod_shake - delta)
			lucky_pod_glass.scale = Vector3(1.0 + sin(_pod_shake * 60.0) * _pod_shake * .08, 1.0, 1.0)
		var out := bool(flags.get("lucky_out", false))
		var dead := bool(flags.get("hosp_lucky_dead", false))
		if dead: _heart_fade = maxf(0.0, _heart_fade - delta / 4.0)
		var bpm := 128.0 if out and not dead else (52.0 if not bool(flags.get("lab_open", false)) else 64.0)
		var pulse := _pulse(_clock, bpm) * _heart_fade
		for g: StandardMaterial3D in tank_glows: g.emission_energy_multiplier = .12 + .25 * _heart_fade + .9 * pulse
		if is_instance_valid(tank_light): tank_light.light_energy = .2 + 1.0 * _heart_fade + 1.8 * pulse
		if pod_glow != null: pod_glow.emission_energy_multiplier = 0.02 if out else .25 + 1.4 * pulse + _pod_shake * 3.0
	# What the duct did behind the crawler.
	while not _seq.is_empty() and float(_seq[0][0]) <= _clock:
		var ev: Array = _seq.pop_front()
		_at(ev[2], str(ev[1]), float(ev[3]), float(ev[4]))

## A heartbeat: the first sound sharp, the second softer, at `bpm`.
static func _pulse(t: float, bpm: float) -> float:
	var ph := fmod(t * bpm / 60.0, 1.0)
	return clampf(exp(-pow((ph - .03) / .035, 2.0)) + .6 * exp(-pow((ph - .2) / .04, 2.0)), 0.0, 1.0)

## A looping sound in a root (a WAV made to loop here).
func _loop_player(r: int, at: Vector3, path: String, volume: float, unit: float) -> AudioStreamPlayer3D:
	if not ResourceLoader.exists(path): return null
	var st = load(path)
	if st is AudioStreamWAV:
		st = (st as AudioStreamWAV).duplicate()
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = int(st.get_length() * st.mix_rate)
	var a := AudioStreamPlayer3D.new()
	a.stream = st
	a.volume_db = volume
	a.unit_size = unit
	a.max_distance = unit * 6.0
	a.autoplay = true
	a.position = at
	roots[r].add_child(a)
	return a
