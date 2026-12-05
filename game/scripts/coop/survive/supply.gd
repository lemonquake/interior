extends Node3D
## Survive the Night (0.86): supply drops. At set moments of the night a crate comes down under a parachute
## somewhere out past the build area, a red flare burning on it; whoever reaches it and opens it (E) gets what it
## carries: a rare weapon for the one who opened it (a piece of gear when it is a squad AI), rounds into the Ammo
## Chest, an HP kit for everyone, materials spilled round it. Going out for it is the risk: the infected come from
## every side, and the flare is the one light out there.
##
## The host picks the moments, the spots and what is inside; every game draws the crate falling from the same state
## (`pack` / `apply`: where, when it was let go in the host's time, opened or not).

const FALL := 15.0
const FROM_H := 90.0
const LINGER := 40.0                 # an opened crate stays this long, then goes
const CRATE := "res://assets/models/canal/wooden_crate_01/wooden_crate_01.gltf"
const REACH := 2.3

var sv
var drops := {}                      # id -> [land Vector3, t0 (host s), opened at (host s, 0: shut), opener id]
var _next := 1
var _plan: Array = []                # (host) moments of this night still to come (s into the night)
var _planned_night := -1
var _nodes := {}                     # id -> {root, crate, chute, ropes, flare, light, smoke, landed}
var _crate_scene: PackedScene
var _chute_mat: StandardMaterial3D
var _rope_mat: StandardMaterial3D
var _flare_mat: StandardMaterial3D
var opened := 0                      # (host) how many were opened this run

func setup(owner) -> void:
	sv = owner
	name = "Supply"
	_crate_scene = load(CRATE) if ResourceLoader.exists(CRATE) else null
	_chute_mat = StandardMaterial3D.new()
	_chute_mat.albedo_color = Color(.36, .38, .26)
	_chute_mat.roughness = .9
	_chute_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rope_mat = StandardMaterial3D.new()
	_rope_mat.albedo_color = Color(.55, .52, .44)
	_rope_mat.roughness = .9
	_flare_mat = StandardMaterial3D.new()
	_flare_mat.albedo_color = Color(1.0, .2, .12)
	_flare_mat.emission_enabled = true
	_flare_mat.emission = Color(1.0, .18, .08)
	_flare_mat.emission_energy_multiplier = 6.0

func pack() -> Dictionary: return drops

func apply(d: Dictionary) -> void:
	drops = d

# ---------------------------------------------------------------- the host

func tick(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if sv.phase == "night":
		if _planned_night != sv.night:
			_planned_night = sv.night
			_plan.clear()
			var at: Array = [.3] if sv.night < 3 else ([.22, .6] if sv.night < 8 else [.18, .48, .78])
			for f: float in at: _plan.append(sv.night_len * f)
		while not _plan.is_empty() and sv.phase_t >= float(_plan[0]):
			_plan.pop_front()
			drop_now()
	# Opened and left long enough: gone.
	for id in drops.keys():
		var d: Array = drops[id]
		if float(d[2]) > 0.0 and now - float(d[2]) > LINGER: drops.erase(id)

## (host) A crate let go now over a spot out past the walls. Returns its id (0: no spot found).
func drop_now() -> int:
	var at := _spot()
	if not at.is_finite(): return 0
	var id := _next
	_next += 1
	drops[id] = [at, Time.get_ticks_msec() / 1000.0, 0.0, 0]
	sv._cue("drop", at)
	print("SURVIVE_DROP %d at %s (night %d)" % [id, str((at - sv.origin).snapped(Vector3.ONE * .1)), sv.night])
	return id

func _spot() -> Vector3:
	for tries in 16:
		var a: float = sv.rng.randf() * TAU
		var r: float = sv.rng.randf_range(30.0, 62.0)
		var flat := Vector2(cos(a), sin(a)) * r
		if sv.forest.landmark_near(flat, 4.0) or sv.forest.obstacle(flat, 1.6): continue
		var at: Vector3 = sv.forest.to_world(flat)
		var g: Vector3 = sv.ground(at + Vector3.UP * 1.5)
		if not g.is_finite() or not sv._clear_ground(g): continue
		return g
	return Vector3.INF

func landed(id: int) -> bool:
	var d: Array = drops.get(id, [])
	return not d.is_empty() and sv.host_time() - float(d[1]) >= FALL

## (host) `by` opens drop `id`: what is in it, handed out.
func open(id: int, by: int) -> void:
	var d: Array = drops.get(id, [])
	if d.is_empty() or float(d[2]) > 0.0 or not landed(id): return
	if not sv.session.team.has(by) or (sv.session.team[by].pos as Vector3).distance_to(d[0]) > REACH + .6: return
	d[2] = Time.get_ticks_msec() / 1000.0
	d[3] = by
	opened += 1
	var said: Array = []
	# A rare weapon for the one who opened it (the squad AI keep their own guns: gear for them).
	var picks: Array = []
	for w: String in InteriorArsenal.WEAPONS:
		var spec: Dictionary = InteriorArsenal.WEAPONS[w]
		if int(spec.get("rarity", 0)) >= 2 and str(spec.get("class", "")) != "pistol": picks.append(w)
	if not sv.session.is_bot(by) and not picks.is_empty():
		var which: String = picks[sv.rng.randi() % picks.size()]
		var mag := int((InteriorArsenal.WEAPONS[which].get("stats", {}) as Dictionary).get("mag", 30))
		sv.session.give_weapon(by, which, [mag, true, mag * 4])
		said.append(InteriorArsenal.display_name(which))
	else:
		sv.session.give_item(by, InteriorItems.random_drop(sv.rng, 1))
	var rounds := mini(300, int(sv.TUNE.chest_cap) - sv.chest)
	if rounds > 0:
		sv.chest += rounds
		said.append("+%d rounds in the Ammo Chest" % rounds)
	# 0.92: a case of Sentry Gun Ammo for the one who opened it.
	var bp: Dictionary = sv.session.team[by]
	bp.sentry_ammo = int(bp.get("sentry_ammo", 0)) + sv.SENTRY_SUPPLY
	said.append("+%d Sentry Gun Ammo" % sv.SENTRY_SUPPLY)
	var kits := 0
	for m: int in sv.session.team:
		var p: Dictionary = sv.session.team[m]
		if int(p.hp) > 0 and int(p.kits) < sv.MAX_KITS:
			sv.add_kit(p, "medium")
			kits += 1
	if kits > 0: said.append("an HP kit each")
	for n in 6: sv._loot((d[0] as Vector3) + Vector3(sv.rng.randf_range(-2.2, 2.2), 0, sv.rng.randf_range(-2.2, 2.2)), true)
	for m: int in sv.session.team: sv.session.personal(m, "Supply drop: " + ", ".join(said))
	print("SURVIVE_DROP_OPENED %d by %s: %s" % [id, sv.session.display_name(by), str(said)])

## The drop within reach of `at` that can be opened (0: none).
func near(at: Vector3) -> int:
	for id in drops:
		var d: Array = drops[id]
		if float(d[2]) > 0.0 or not landed(id): continue
		if at.distance_to(d[0]) < REACH: return id
	return 0

# ---------------------------------------------------------------- every game: drawn

func frame(delta: float) -> void:
	var now: float = sv.host_time()
	for id in _nodes.keys():
		if not drops.has(id):
			(_nodes[id].root as Node3D).queue_free()
			_nodes.erase(id)
	for id in drops:
		var d: Array = drops[id]
		if not _nodes.has(id): _make(id)
		var n: Dictionary = _nodes[id]
		var land: Vector3 = d[0]
		var k := clampf((now - float(d[1])) / FALL, 0.0, 1.0)
		var root: Node3D = n.root
		var t := now - float(d[1])
		if k < 1.0:
			var sway := sin(t * 1.3) * .12
			root.global_position = land + Vector3.UP * FROM_H * (1.0 - k) + Vector3(sin(t * .7), 0, cos(t * .6)) * 1.5 * (1.0 - k)
			root.rotation = Vector3(sway, t * .25, sway * .6)
		else:
			if not bool(n.landed):
				n.landed = true
				root.global_position = land
				root.rotation = Vector3(0, root.rotation.y, 0)
				_thud(land)
			# The chute settles over to one side and is gone a few seconds later.
			var after := t - FALL
			var chute: Node3D = n.chute
			chute.visible = after < 7.0
			if chute.visible:
				var s := clampf(1.0 - after / 5.0, .05, 1.0)
				chute.scale = Vector3(1.0 + (1.0 - s) * .4, s, 1.0 + (1.0 - s) * .4)
				chute.position = Vector3((1.0 - s) * 2.5, 1.0 + 5.5 * s, 0)
			(n.ropes as Node3D).visible = after < 1.5
		# The flare: burning until a while after it is opened.
		var lit := float(d[2]) <= 0.0 or now - float(d[2]) < 10.0
		var light: OmniLight3D = n.light
		# (Phones: no light of its own. Each light is one more pass for everything it reaches, and falling through the
		# canopy it reached a forest: 50 ms frames for as long as it fell. The flare's glow and its smoke stay.)
		light.visible = lit and not sv.session.main.mobile
		if lit: light.light_energy = 2.4 + sin(t * 23.0) * .5 + sin(t * 7.1) * .4
		(n.flare as Node3D).visible = lit
		if n.smoke != null: (n.smoke as CPUParticles3D).emitting = lit
		# Opened: the lid off, set against the side.
		if float(d[2]) > 0.0 and n.lid == null:
			n.lid = true
			var crate: Node3D = n.crate
			crate.rotation.z = .0
			_opened_look(n)
	if sv.hud != null:
		for id in drops:
			var d2: Array = drops[id]
			if float(d2[2]) <= 0.0: sv.hud.live_markers.append([(d2[0] as Vector3) + Vector3.UP * 1.6, "Supply drop", Color(1.0, .42, .3), INF])

## (Phones, behind the loading screen: survive.gd `_warm_view`) one drawn once at `at`, so its materials are ready.
func warm_at(at: Vector3) -> Node3D:
	_make(-99)
	var root: Node3D = _nodes[-99].root
	root.global_position = at
	_nodes.erase(-99)
	return root

func _make(id: int) -> void:
	var root := Node3D.new()
	root.name = "Drop %d" % id
	add_child(root)
	var crate: Node3D
	if _crate_scene != null:
		crate = _crate_scene.instantiate()
		root.add_child(crate)
		crate.scale = Vector3.ONE * 1.6
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, .8, 1.0)
		mi.mesh = bm
		mi.position.y = .4
		root.add_child(mi)
		crate = mi
	var chute := Node3D.new()
	root.add_child(chute)
	chute.position = Vector3(0, 6.5, 0)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 3.0
	sm.height = 2.4
	sm.is_hemisphere = true
	sm.radial_segments = 16
	sm.rings = 5
	dome.mesh = sm
	dome.material_override = _chute_mat
	chute.add_child(dome)
	var ropes := Node3D.new()
	root.add_child(ropes)
	for k in 6:
		var a := TAU * k / 6.0
		var top := Vector3(cos(a) * 2.8, 6.5, sin(a) * 2.8)
		var bottom := Vector3(cos(a) * .5, .9, sin(a) * .5)
		var rope := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = .012
		cm.bottom_radius = .012
		cm.height = top.distance_to(bottom)
		cm.radial_segments = 4
		cm.rings = 1
		rope.mesh = cm
		rope.material_override = _rope_mat
		var mid := (top + bottom) * .5
		var up := (top - bottom).normalized()
		var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < .9 else Vector3.RIGHT).normalized()
		rope.transform = Transform3D(Basis(side, up, side.cross(up)).orthonormalized(), mid)
		rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ropes.add_child(rope)
	var flare := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = .025
	fm.bottom_radius = .025
	fm.height = .3
	flare.mesh = fm
	flare.material_override = _flare_mat
	flare.position = Vector3(.45, 1.05, .45)
	flare.rotation.z = .5
	root.add_child(flare)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, .22, .12)
	light.light_energy = 2.4
	light.omni_range = 16.0
	light.omni_attenuation = 1.4
	light.position = Vector3(.45, 1.4, .45)
	light.shadow_enabled = false
	root.add_child(light)
	var smoke: CPUParticles3D = null
	smoke = CPUParticles3D.new()
	smoke.amount = 14 if sv.session.main.mobile else 26
	smoke.lifetime = 5.0
	smoke.local_coords = false
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.gravity = Vector3(.25, .5, 0)
	smoke.initial_velocity_min = .6
	smoke.initial_velocity_max = 1.1
	smoke.scale_amount_min = .6
	smoke.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, .3))
	curve.add_point(Vector2(1, 1.8))
	smoke.scale_amount_curve = curve
	var puff := QuadMesh.new()
	puff.size = Vector2(1.2, 1.2)
	var pm := StandardMaterial3D.new()
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	var tex: Texture2D = load("res://assets/zombies/blood/mist.png") if ResourceLoader.exists("res://assets/zombies/blood/mist.png") else null
	if tex != null: pm.albedo_texture = tex
	puff.material = pm
	smoke.mesh = puff
	var ramp := Gradient.new()
	ramp.set_color(0, Color(.75, .3, .25, .0))
	ramp.add_point(.15, Color(.7, .32, .28, .42))
	ramp.set_color(ramp.get_point_count() - 1, Color(.4, .38, .38, 0.0))
	smoke.color_ramp = ramp
	smoke.position = Vector3(.45, 1.2, .45)
	root.add_child(smoke)
	for g in root.find_children("*", "GeometryInstance3D", true, false): (g as GeometryInstance3D).set_meta("no_range", true)
	_nodes[id] = {"root": root, "crate": crate, "chute": chute, "ropes": ropes, "flare": flare, "light": light, "smoke": smoke, "landed": false, "lid": null}

func _opened_look(n: Dictionary) -> void:
	# (The crate has no lid of its own: a board knocked off and lying beside it.)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, .05, .35)
	board.mesh = bm
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(.5, .38, .25)
	board.material_override = wood
	(n.root as Node3D).add_child(board)
	board.position = Vector3(1.1, .05, .2)
	board.rotation = Vector3(0, .6, .08)
	var a := AudioStreamPlayer3D.new()
	a.stream = load("res://assets/audio/sfx/hit_wood.ogg")
	a.unit_size = 6.0
	(n.root as Node3D).add_child(a)
	a.play()
	a.finished.connect(a.queue_free)

func _thud(at: Vector3) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = load("res://assets/audio/siege/bang_b.ogg")
	a.unit_size = 10.0
	a.max_distance = 90.0
	a.pitch_scale = .7
	add_child(a)
	a.global_position = at
	a.play()
	a.finished.connect(a.queue_free)
