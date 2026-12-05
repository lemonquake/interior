extends "res://scripts/coop/survive/survive.gd"
## Survive the Night PvP (0.88): two sides of up to ten (players and squad AI) in the arena (arena_forest.gd), a cabin and
## its stations each, north and south. Rounds: everyone back at their base for the preparation (building, arming; nobody
## leaves and nobody is hurt), then until one side is wiped out or the time is up (the side with fewer alive loses; level,
## nobody scores). First to the score limit takes the match. Day and night turn, three minutes each, on the match's own
## clock, through the rounds.
##
## Back from the dead: a random rifle, sniper rifle and handgun, new each time; whoever lived keeps what they carry and is
## only filled with rounds. Ten random rifles lie on each base's two tables, new every round. The forest is laid with
## ammunition, attachments, gear, grenades and healthkits every round; a body leaves a lootbox with all it carried. What
## is built stays from round to round, with its damage.
##
## It is Survive's mission (building, the stations, pickups, the sky) with its own rounds, hits and network state: the
## host decides everything; a player's own rounds are weighed on their own game and reported (`fighter_shot`), the squad
## AI's are flown by the host (pvp_bots.gd).

const ArenaScript := preload("res://scripts/coop/survive/arena_forest.gd")
const PvpHud := preload("res://scripts/coop/survive/pvp_hud.gd")
const DAY := 180.0
const NIGHT := 180.0
const TURN := 14.0
## A round does this much more to a survivor (200 HP) than to an infected: a rifle four to the body, a sniper rifle one.
const HARM := 1.25
const PREP_R := 40.0
const OVER_SECS := 7.0
const BOX_REACH := 2.4
const START_PIECES := {"wall": 14, "low": 4, "sandbag": 6, "half": 2, "slotted": 4, "floor": 4, "stairs": 3, "ladder": 2, "support": 2, "gate_l": 1, "gate_r": 1, "floodlight": 1}
const ROUND_PIECES := {"wall": 4, "sandbag": 2, "slotted": 1, "stairs": 1, "floor": 1}
const ROUND_STORE := {"wood": 16, "stone": 8, "scrap": 8, "cloth": 2, "powder": 4}

var pvp := true
var rules := {}
var bases: Array = []            # {centre, yaw, cabin, stations, chest, store, spawns: [Vector3], tables: [Vector3]}
var score := [0, 0]
var round_no := 0
var rphase := "prep"             # prep, live, over
var rt := 0.0
var clock := 20.0
var last_win := -1
var last_why := ""
var boxes := {}                  # id -> [Vector3, yaw, items: Array, whose name, side]
var avatar_frame := -1
var mvp := -1
var _next_box := 1
var _box_nodes := {}
var _table_nodes: Array = []
var _fresh := {}                 # (host) id -> true: died last round (a new loadout)
var _harmed := {}                # (host) victim -> {by: damage}
## 0.94 (host): where each fighter stood over the last second, [NetClock seconds, place] newest last. A hit from a
## player is checked against where its target was when the shooter saw it (their snapshot and their ping behind),
## not only where it is now: a fair shot on a runner over a slow link counts, and a shot nowhere near them doesn't.
var _trail := {}
const TRAIL_SECS := 1.0
const TRAIL_STEP := .033
## (and never more than a second's worth of places, whatever the frames do: what was_near reads stays small)
const TRAIL_MAX := 31
const HIT_REACH := 3.5
var _trail_t := 0.0
var _near_wait := 0.0
var kits_out := {}               # (host) id -> its random three
var spectate := 0
var _spec_cam: Camera3D
var _spec_at := Vector3.ZERO
var _spec_yaw := 0.0
var _spec_pitch := -.2
var _was_dead := false
var _won_logged := false
var _held: Array = []

# ---------------------------------------------------------------- the world

func setup(owner_session) -> void:
	session = owner_session
	name = "Survive"
	rules = session.rules.duplicate()
	rng.seed = int(session.run_seed) * 7919 + 203
	director = null
	corpse_cap = 12 if session.main.mobile else 26
	InteriorSurfaces.no_grab = []
	InteriorZombie.lazy_hits = not ("--eager-hits" in OS.get_cmdline_user_args())
	var t0 := Time.get_ticks_usec()
	_put_town_away()
	forest = ArenaScript.new()
	add_child(forest)
	forest.setup(int(session.run_seed))
	forest.build_core()
	origin = forest.ORIGIN
	structures = BuildScript.new()
	add_child(structures)
	structures.setup(origin, forest)
	structures.side_of = _own_ground
	var cabin_script: GDScript = load(CABIN) if ResourceLoader.exists(CABIN) else load(CABIN_STAND_IN)
	for side in 2:
		var at: Vector2 = ArenaScript.BASES[side]
		var c: Node3D = cabin_script.new()
		c.name = "Cabin %s" % session.SIDE_NAMES[side]
		add_child(c)
		c.position = forest.to_world(at)
		c.rotation.y = PI if side == 0 else 0.0
		c.build()
		if c.has_method("keep_lights"): c.keep_lights([0] if session.main.mobile else [0, 1, 5])
		for b: AABB in c.keepout: structures.keepout.append(c.transform * b)
		structures.centres.append(c.position)
		var st: Node3D = StationsScript.new()
		add_child(st)
		st.setup(self, c.transform * c.chest_spot, c.transform * c.materializer_spot)
		var b := {"centre": c.position, "yaw": c.rotation.y, "cabin": c, "stations": st, "chest": int(TUNE.chest_cap), "store": {"wood": 40, "stone": 16, "scrap": 16, "cloth": 6, "powder": 8},
			"spawns": [], "tables": []}
		# (0.89: twelve a side, two rows of six.)
		for k in 12: b.spawns.append(c.transform * Vector3(-9.0 + (k % 6) * 3.0, .1, -17.0 - (k / 6) * 3.0))
		for x in [-7.2, 3.6]:
			var table: Vector3 = c.transform * Vector3(x, 0, -12.6)
			b.tables.append(table)
			structures.keepout.append(AABB(table - Vector3(1.9, 0, .9), Vector3(3.8, 1.6, 1.8)))
			_table(table, c.rotation.y)
		_banner(c.transform * Vector3(-12.5, 0, -9.0), session.SIDE_COLOURS[side])
		bases.append(b)
	cabin = bases[0].cabin
	cabin_yaw = 0.0
	stations = bases[0].stations
	defences = DefencesScript.new()
	add_child(defences)
	defences.setup(self)
	for side in 2: forest.build_near(bases[side].centre, 80.0)
	forest.build_near(origin, 60.0)
	_warm()
	_sky_and_light()
	_ambience()
	for id: int in session.team: _new_member(id)
	nav.space = get_world_3d().direct_space_state
	var ids: Array = session.team.keys()
	ids.sort()
	var seat := [0, 0]
	for id: int in ids:
		var side: int = session.side_of(id)
		session.team[id].pos = bases[side].spawns[seat[side] % 12]
		session.team[id].yaw = bases[side].yaw
		seat[side] += 1
		session.team[id].outfit_own = session.team[id].get("outfit", "default")
		session.team[id].outfit = session.SIDE_OUTFITS[side]
	# (Read and drawn behind the screen: both sides' clothes, the gibs' first use: the first to fall stopped a frame.)
	for side in 2: _held.append(load(session.Figure.asset_for("Alex", str(session.SIDE_OUTFITS[side]))))
	hud = PvpHud.new()
	session.main.hud.add_child(hud)
	hud.setup(self)
	session.hint_queue = []
	# The bag in a match is the match's own: nothing brought in, nothing taken out (the saved one is left as it is).
	var inv := InteriorInventory.current
	if inv != null: inv.begin_match()
	print("PVP_READY %.1f ms, %d v %d, %s; seed %d" % [(Time.get_ticks_usec() - t0) / 1000.0, session.side_count(0), session.side_count(1), str(rules), int(session.run_seed)])

## 0.94 (host): a player dropped in (session `_drop_in`) in the place of AI `replaced` (0: a free place). They carry
## on with its kit (or a new one); if it was already dead in the round under way, so are they until the next.
var _late := {}
func dropped_in(id: int, replaced: int, replaced_hp: int) -> void:
	if not session.team.has(id): return
	if not session.team[id].has("pieces"): _new_member(id)
	var arms: Dictionary = kits_out.get(replaced, {})
	if arms.is_empty(): arms = _random_kit()
	kits_out.erase(replaced)
	kits_out[id] = arms
	if replaced_hp <= 0 and rphase == "live":
		session.team[id].hp = 0
		return
	_late[id] = arms

## (host) Their game is up: at their side's base, whole, with that kit (a round under way or not).
func ready_late(id: int) -> void:
	if not _late.has(id) or not session.team.has(id) or stage >= OVER: return
	var arms: Dictionary = _late[id]
	_late.erase(id)
	var p: Dictionary = session.team[id]
	var b: Dictionary = bases[int(p.get("side", 0))]
	var spot := _clear_spawn(b.spawns[randi() % b.spawns.size()], b)
	p.pos = spot
	p.yaw = b.yaw
	p.hp = MAX_HP
	pv_spawn.rpc_id(id, spot, float(b.yaw), arms)

## 0.94 (host): a player's connection went in the middle of a game. An AI takes their place on their side (their kit,
## where they stood, their health; out until the next round if they were), so no side plays a player short. A player
## who drops in (or comes back) takes an AI's place again.
func stand_in(gone: int) -> void:
	if stage >= OVER or not session.team.has(gone) or session.is_bot(gone) or session.bots == null: return
	var was: Dictionary = session.team[gone]
	var id := -1
	while session.team.has(id): id -= 1
	session.register_member(id, int(was.get("slot", 0)))
	var p: Dictionary = session.team[id]
	p.side = int(was.get("side", 0))
	p.pos = was.pos
	p.yaw = float(was.get("yaw", 0.0))
	p.clip = "idle"
	p.kits = 2
	p.kit_sizes = ["medium", "medium"]
	p.heal_t = -1.0
	p.held = false
	_new_member(id)
	var arms: Dictionary = kits_out.get(gone, {})
	if arms.is_empty(): arms = _random_kit()
	kits_out.erase(gone)
	_late.erase(gone)
	kits_out[id] = arms
	session.bots.add(id, p.pos)
	if int(was.get("hp", 0)) > 0 or rphase != "live":
		p.hp = int(was.hp) if rphase == "live" else MAX_HP
		session.bots.respawn(id, p.pos, float(p.yaw), arms)
	else:
		p.hp = 0
	print("PVP_STAND_IN %d for %d, side %d" % [id, gone, int(p.side)])

func _new_member(id: int) -> void:
	var p: Dictionary = session.team[id]
	p.pieces = START_PIECES.duplicate()
	p.mats = {}
	for m in MATS: p.mats[m] = 0
	p.sentry_ammo = 0
	p.vote = false
	p.allow = [-1000.0, 0]
	for k in ["kills", "deaths", "assists", "dmg", "heads", "streak", "points"]: p[k] = 0

## (every game) Nobody builds nearer the enemy's cabin than their own.
func _own_ground(p: Dictionary, at: Vector3) -> bool:
	var by := int(p.get("by", session.local_id()))
	return base_side(at) == session.side_of(by)

func base_side(at: Vector3) -> int: return 0 if at.distance_squared_to(bases[0].centre) < at.distance_squared_to(bases[1].centre) else 1

## A long table of planks on two trestles: five rifles lie across it.
func _table(at: Vector3, yaw: float) -> void:
	var kit := InteriorBoxKit.new()
	for k in 4: kit.box(Vector3(3.4, .06, .24), Transform3D(Basis.IDENTITY, Vector3(0, .86, -.39 + k * .26)))
	for x in [-1.35, 1.35]:
		for z in [-.38, .38]: kit.box(Vector3(.09, .84, .09), Transform3D(Basis(Vector3.RIGHT, .12 * signf(-z)), Vector3(x, .42, z)))
		kit.box(Vector3(.08, .08, .8), Transform3D(Basis.IDENTITY, Vector3(x, .8, 0)))
	var mi := MeshInstance3D.new()
	mi.mesh = kit.commit()
	mi.material_override = structures.mats.plank
	mi.set_meta("no_range", true)
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.set_meta("surface", "wood")
	var c := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.4, .9, .95)
	c.shape = box
	c.position.y = .45
	body.add_child(c)
	body.add_child(mi)
	add_child(body)
	body.position = at
	body.rotation.y = yaw

## A side's colours over its base: a tall pole, a long banner.
func _banner(at: Vector3, colour: Color) -> void:
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = .04
	cyl.bottom_radius = .07
	cyl.height = 11.0
	pole.mesh = cyl
	pole.material_override = structures.mats.post
	add_child(pole)
	pole.position = at + Vector3.UP * 5.5
	var cloth := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2(1.5, 4.2)
	plane.subdivide_width = 4
	plane.subdivide_depth = 10
	cloth.mesh = plane
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode cull_disabled, diffuse_lambert;\nuniform vec4 tint : source_color;\nvoid vertex() { float k = UV.x; VERTEX.z += sin(TIME * 2.3 + UV.y * 5.0 - k * 2.0) * .13 * k; }\nvoid fragment() { ALBEDO = tint.rgb * (0.7 + 0.3 * step(0.06, UV.x)); EMISSION = tint.rgb * 0.16; ROUGHNESS = 0.9; }"
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", colour)
	cloth.material_override = m
	cloth.set_meta("no_range", true)
	add_child(cloth)
	cloth.position = at + Vector3(.82, 8.6, 0)

# ---------------------------------------------------------------- the rounds (host)

func alive(side: int) -> int:
	var n := 0
	for id: int in session.team:
		if int(session.team[id].get("side", 0)) == side and int(session.team[id].hp) > 0: n += 1
	return n

func _start_round(first := false) -> void:
	if stage >= OVER: return
	round_no += 1
	rphase = "prep"
	rt = 0.0
	_harmed.clear()
	drops.clear()
	boxes.clear()
	pickups.clear()
	heal_clear()
	_corpse_sweep = true
	_lay_tables()
	_lay_loot()
	for n in 10: _refill_pickups()
	var seat := [0, 0]
	var ids: Array = session.team.keys()
	ids.sort()
	for id: int in ids:
		var p: Dictionary = session.team[id]
		if not p.has("pieces"): _new_member(id)
		var side := int(p.get("side", 0))
		var b: Dictionary = bases[side]
		if not first:
			for t: String in ROUND_PIECES: p.pieces[t] = mini(int(p.pieces.get(t, 0)) + int(ROUND_PIECES[t]), 30)
		var spot: Vector3 = b.spawns[seat[side] % 12]
		seat[side] += 1
		spot = _clear_spawn(spot, b)
		var new_kit: bool = first or int(p.hp) <= 0 or _fresh.has(id) or not kits_out.has(id)
		p.hp = MAX_HP
		p.kits = 2
		p.kit_sizes = ["medium", "medium"]
		p.heal_t = -1.0
		p.held = false
		p.pos = spot
		p.yaw = b.yaw
		p.clip = "idle"
		var arms := {}
		if new_kit:
			arms = _random_kit()
			kits_out[id] = arms
			p.streak = 0
		if session.is_bot(id): session.bots.respawn(id, spot, float(b.yaw), arms)
		elif id == 1: pv_spawn(spot, float(b.yaw), arms)
		else: pv_spawn.rpc_id(id, spot, float(b.yaw), arms)
	if not first:
		for side in 2:
			for m: String in ROUND_STORE: bases[side].store[m] = int(bases[side].store.get(m, 0)) + int(ROUND_STORE[m])
			bases[side].chest = int(TUNE.chest_cap)
	_fresh.clear()
	pv_round.rpc("prep", round_no, score, -1, "")
	print("PVP_ROUND %d prep (%d - %d), %d v %d" % [round_no, score[0], score[1], alive(0), alive(1)])

func heal_clear() -> void:
	for t: int in healing.keys(): _end_heal(t)

## Somewhere by the spawn nothing has been built on.
func _clear_spawn(spot: Vector3, b: Dictionary) -> Vector3:
	for n in 12:
		var at: Vector3 = spot if n == 0 else spot + Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-4, 4))
		var g := ground(at + Vector3.UP * .6)
		if g.is_finite() and absf(g.y - (b.centre as Vector3).y) < .3 and _clear_ground(g): return g
	return spot + Vector3.UP * .1

func _random_kit() -> Dictionary:
	return {"rifle": _pick_gun("rifle"), "sniper": _pick_gun("sniper"), "pistol": _pick_gun("pistol")}

func _pick_gun(cls: String) -> String:
	var list: Array = InteriorArsenal.of_class(cls)
	return str(list[rng.randi() % list.size()])

static func full_ammo(id: String, mags := 5) -> Array:
	var size := int(InteriorGunFx.figures(id).mag)
	return [maxi(size - 1, 1), true, size * mags]

## Ten random rifles a base, five to a table.
func _lay_tables() -> void:
	for side in 2:
		var b: Dictionary = bases[side]
		for t in b.tables.size():
			for k in 5:
				var at: Vector3 = b.tables[t] + Basis(Vector3.UP, float(b.yaw)) * Vector3(-1.36 + k * .68, .93, 0)
				var id := _pick_gun("rifle")
				next_drop += 1
				drops[next_drop] = [at, "weapon:" + id, full_ammo(id, 4), "table"]

const LOOT_COUNT := [22, 40, 64]
## What lies in the forest this round: rounds, attachments, gear, grenades, healthkits; the better by the landmarks.
func _lay_loot() -> void:
	var spots: Array = forest.loot_spots.duplicate()
	for s: Array in forest.pickup_spots: spots.append([s[0], 0])
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = spots[i]
		spots[i] = spots[j]
		spots[j] = tmp
	spots.sort_custom(func(a, b): return int(a[1]) > int(b[1]) if rng.randf() < .35 else false)
	var want: int = LOOT_COUNT[clampi(int(rules.get("loot", 1)), 0, 2)]
	var used: Array = []
	for s: Array in spots:
		if used.size() >= want: break
		var at: Vector3 = s[0]
		var near := false
		for u: Vector3 in used:
			if u.distance_squared_to(at) < 49.0: near = true
		if near: continue
		var g := ground(at + Vector3.UP * 1.2)
		if not g.is_finite(): continue
		used.append(at)
		next_drop += 1
		drops[next_drop] = [g, _loot_kind(int(s[1]))]
		if str(drops[next_drop][1]).begins_with("weapon:"): drops[next_drop].append(full_ammo(str(drops[next_drop][1]).trim_prefix("weapon:"), 2))

func _loot_kind(tier: int) -> String:
	var r := rng.randf()
	if tier == 2 and r < .22:
		var rare: Array = []
		for w: String in InteriorArsenal.WEAPONS:
			if int(InteriorArsenal.WEAPONS[w].rarity) >= 3: rare.append(w)
		return "weapon:" + str(rare[rng.randi() % rare.size()])
	if r < .34: return "ammo:" + _roll_size(.4, .4)
	if r < .56: return "attach:" + str(InteriorItems.ATTACHMENTS.keys()[rng.randi() % InteriorItems.ATTACHMENTS.size()])
	if r < .72: return InteriorItems.random_drop(rng, tier) if rng.randf() < .5 else "gear:%s:%d:%d" % [InteriorItems.GEAR.keys()[rng.randi() % InteriorItems.GEAR.size()], mini(tier, 3), rng.randi()]
	if r < .86: return "grenade"
	return "healthkit:" + _roll_size(.5, .4)

func _tick(delta: float) -> void:
	nav.space = get_world_3d().direct_space_state
	say_time = maxf(0, say_time - delta)
	if say_time <= 0: text_line = ""
	if stage >= OVER: return
	if round_no == 0:
		# (Everyone's game is up: the first round.)
		_start_round(true)
		return
	clock += delta
	rt += delta
	_trail_t -= delta
	if _trail_t <= 0.0:
		_trail_t = TRAIL_STEP
		_keep_trail()
	heal_tick(delta)
	for id: int in session.team:
		if not session.team[id].has("pieces"): _new_member(id)
	match rphase:
		"prep":
			if rt >= float(rules.get("prep", 30)):
				rphase = "live"
				rt = 0.0
				pv_round.rpc("live", round_no, score, -1, "")
		"live":
			var a := alive(0)
			var b := alive(1)
			if a == 0 or b == 0: _end_round(-1 if a == b else (0 if a > 0 else 1), "wiped")
			elif rt >= float(rules.get("time", 300)): _end_round(-1 if a == b else (0 if a > b else 1), "time")
		"over":
			if rt >= OVER_SECS:
				if score[0] >= int(rules.get("score", 10)) or score[1] >= int(rules.get("score", 10)): _end_match()
				else: _start_round()
	_corpses_tick()
	_refill_wait -= delta
	if _refill_wait <= 0.0 and rphase == "live":
		_refill_wait = 18.0
		_refill_pickups()
	_walk_pickups(delta)
	_sentries(delta)
	while not structures.changed_boxes.is_empty(): structures.changed_boxes.pop_back()

func _end_round(win: int, why: String) -> void:
	rphase = "over"
	rt = 0.0
	last_win = win
	last_why = why
	if win >= 0: score[win] += 1
	for id: int in session.team:
		var p: Dictionary = session.team[id]
		if int(p.hp) <= 0: _fresh[id] = true
		elif int(p.get("side", 0)) == win: p.points = int(p.get("points", 0)) + 50
		if win >= 0 and int(p.get("side", 0)) == win: session.credit(id, {"round": 1})
	pv_round.rpc("over", round_no, score, win, why)
	print("PVP_ROUND %d over: %s (%s), %d - %d" % [round_no, "draw" if win < 0 else session.SIDE_NAMES[win], why, score[0], score[1]])

func _end_match() -> void:
	mvp = _best()
	stage = WON
	last_win = 0 if score[0] > score[1] else 1
	text_line = ""
	print("PVP_MATCH %s wins %d - %d" % [session.SIDE_NAMES[last_win], score[0], score[1]])
	net_send(true)

func _best() -> int:
	var best := -1
	var top := -1
	for id: int in session.team:
		if int(session.team[id].get("points", 0)) > top:
			top = int(session.team[id].get("points", 0))
			best = id
	return best

## (every game) The round turns: its banner and its sounds.
@rpc("authority", "call_local", "reliable")
func pv_round(which: String, n: int, sc: Array, win: int, why: String) -> void:
	round_no = n
	score = sc
	rphase = which
	last_win = win
	last_why = why
	if not multiplayer.is_server(): rt = 0.0
	if hud != null: hud.round_cue(which, win, why)
	if which == "prep":
		_mess_sweep = true
		var fx := InteriorGunFx.of(session.main)
		if fx != null: fx.flights.clear()
	if which == "over":
		session.Career.add("pvp_rounds", 1)
		if win == session.side_of(session.local_id()): session.Career.add("pvp_rounds_won", 1)

## (one game) Back at the base: the body, the weapons (a new three, or the ones in hand filled), a grenade.
@rpc("authority", "reliable")
func pv_spawn(at: Vector3, yaw: float, arms: Dictionary) -> void:
	var main = session.main
	var gun: InteriorGun = main.story.gun
	main.player.reset_motion(at + Vector3.UP * .05)
	main.player.rotation.y = yaw
	if main.player.get("_look_pitch") != null: main.player._look_pitch = 0.0
	session.last_hp = MAX_HP
	if session.team.has(session.local_id()): session.team[session.local_id()].hp = MAX_HP
	if not arms.is_empty():
		_empty_hands(gun)
		for cls in ["pistol", "sniper", "rifle"]:
			if arms.has(cls):
				var a := full_ammo(str(arms[cls]), 4 if cls == "pistol" else 5)
				gun.take_weapon(str(arms[cls]), int(a[0]), true, int(a[2]))
		var inv := InteriorInventory.current
		if inv != null: inv.begin_match()
		if main.grenades != null: main.grenades.give(2 - int(main.grenades.count))
	else:
		for cls in ["pistol", "rifle", "shotgun", "sniper"]:
			if not gun.has_weapon(cls): continue
			var id := str(gun.models[cls])
			var size := int(gun.profile_of(id).mag)
			var st := {"mag": size, "chambered": true, "reserve": maxi(size * 5, 0)}
			if gun.weapon == cls:
				gun.mag = size
				gun.chambered = true
				gun.reserve = int(st.reserve)
				gun.reloading = false
				gun._reload_t = -1.0
			else: gun._stock[cls] = st
		gun.ammo_changed.emit()
		gun._update_hud()
		if main.grenades != null and int(main.grenades.count) < 2: main.grenades.give(2 - int(main.grenades.count))
	gun.select.call_deferred("rifle" if gun.has_weapon("rifle") else gun.weapon)
	session._kits_hud()

func _empty_hands(gun: InteriorGun) -> void:
	gun.holster(true)
	gun._pending = ""
	gun.owned = false
	gun.rifle_owned = false
	gun.shotgun_owned = false
	gun.sniper_owned = false
	gun.mag = 0
	gun.chambered = false
	gun.reserve = 0
	gun.reloading = false
	gun._reload_t = -1.0
	gun._shell_t = -1.0
	for cls: String in gun._stock: gun._stock[cls] = {"mag": 0, "chambered": false, "reserve": 0}

# ---------------------------------------------------------------- hits

## (the shooter's game) A round of this player's met `fig` (an avatar): the blood now, the rest is the host's.
func fighter_shot(fig, body: Node3D, bone: String, point: Vector3, way: Vector3, dealt: float, knock: float, _tear: float, weapon: String) -> void:
	if fig.dead:
		return
	var id: int = fig.member_id
	if not session.team.has(id): return
	var friend: bool = session.side_of(id) == session.side_of(session.local_id())
	if rphase != "live" or (friend and int(rules.get("ff", 0)) == 0): return
	fig.bleed(body, point, way, dealt, bone == "head")
	var which := str(session.main.story.gun.models.get(weapon, weapon))
	if multiplayer.is_server(): harm(1, id, bone, point, way, dealt * HARM, which, knock)
	else: pv_hit.rpc_id(1, id, bone, point, way, dealt, which, knock)

@rpc("any_peer", "call_remote", "reliable", 3)
func pv_hit(id: int, bone: String, point: Vector3, way: Vector3, dealt: float, weapon: String, knock: float) -> void:
	if not multiplayer.is_server() or stage >= OVER: return
	var by := multiplayer.get_remote_sender_id()
	if not session.team.has(by) or not session.team.has(id) or not InteriorZombie.BODIES.has(bone): return
	if not point.is_finite() or not way.is_finite() or not was_near(id, point): return
	# (A round fired just before its shooter fell still counts: it was on its way.)
	harm(by, id, bone, point, way.normalized(), clampf(dealt, 0.0, 1400.0) * HARM, weapon if InteriorArsenal.WEAPONS.has(weapon) else "", clampf(knock, 0.0, 700.0))

## (host) a place of every fighter, a few times a tick's worth a second, kept a second.
func _keep_trail() -> void:
	var now := NetClock.now()
	for id: int in session.team:
		var t: Array = _trail.get(id, [])
		t.append([now, session.team[id].pos])
		while t.size() > 2 and (now - float(t[0][0]) > TRAIL_SECS or t.size() > TRAIL_MAX): t.pop_front()
		_trail[id] = t
	for id in _trail.keys():
		if not session.team.has(id): _trail.erase(id)

## (host) Whether a hit at `point` could be on `id`: near where they are, or where they were in the last second.
func was_near(id: int, point: Vector3) -> bool:
	if point.distance_to(session.team[id].pos) <= HIT_REACH: return true
	for s: Array in _trail.get(id, []):
		if point.distance_to(s[1]) <= HIT_REACH: return true
	return false

## (host) `id` is struck: by whom, where, how hard. Everyone sees the blood and the jerk.
func harm(by: int, id: int, bone: String, point: Vector3, way: Vector3, dealt: float, weapon: String, knock := 80.0) -> void:
	if rphase != "live" or stage >= OVER or not session.team.has(id): return
	var p: Dictionary = session.team[id]
	if int(p.hp) <= 0: return
	if by != id and session.team.has(by) and session.side_of(by) == session.side_of(id) and int(rules.get("ff", 0)) == 0: return
	if harmless or session.harmless:
		blocked_hits += 1
		return
	var hurt := clampi(armored(p, roundi(dealt)), 1, int(p.hp))
	p.hp = int(p.hp) - hurt
	p.hurt = int(p.hurt) + hurt
	session.hurt(id, hurt, session.team[by].pos if session.team.has(by) else point)
	if session.team.has(by) and by != id:
		var q: Dictionary = session.team[by]
		q.hits = int(q.hits) + 1
		q.dmg = int(q.get("dmg", 0)) + hurt
		var log: Dictionary = _harmed.get(id, {})
		log[by] = int(log.get(by, 0)) + hurt
		_harmed[id] = log
	pv_struck.rpc(id, bone, point, way, dealt, by)
	if session.is_bot(id): session.bots.struck(id, by)
	if int(p.hp) <= 0: _die(by, id, bone, way, weapon, knock)

@rpc("authority", "call_local", "unreliable_ordered", 3)
func pv_struck(id: int, bone: String, point: Vector3, way: Vector3, dealt: float, by: int) -> void:
	if not is_inside_tree(): return
	var fx := InteriorGunFx.of(session.main)
	if fx != null: fx.impact(point, -way, "flesh", .8, by == session.local_id() and false)
	if id == session.local_id():
		if hud != null: hud.struck_from(by)
		return
	var a = session.avatars.get(id)
	if a == null or a.dead or by == session.local_id(): return
	a.bleed((a.bodies as Dictionary).get(bone), point, way, dealt, bone == "head")

func _die(by: int, id: int, bone: String, way: Vector3, weapon: String, knock: float) -> void:
	var p: Dictionary = session.team[id]
	p.hp = 0
	p.deaths = int(p.get("deaths", 0)) + 1
	p.streak = 0
	var head := bone == "head"
	var team_kill: bool = session.team.has(by) and by != id and session.side_of(by) == session.side_of(id)
	var metres := 0
	if session.team.has(by) and by != id:
		var q: Dictionary = session.team[by]
		metres = int((q.pos as Vector3).distance_to(p.pos))
		if not team_kill:
			q.kills = int(q.kills) + 1
			q.streak = int(q.get("streak", 0)) + 1
			if head: q.heads = int(q.get("heads", 0)) + 1
			q.points = int(q.get("points", 0)) + 100 + (25 if head else 0)
			q.best_streak = maxi(int(q.get("best_streak", 0)), int(q.streak))
			var keys := {"pk": 1}
			if head: keys["pk_head"] = 1
			if int(q.streak) == 5: keys["x.streak5"] = 1
			session.credit(by, keys)
		else: q.points = int(q.get("points", 0)) - 100
	for helper: int in _harmed.get(id, {}):
		if helper != by and session.team.has(helper) and int(_harmed[id][helper]) >= 40 and session.side_of(helper) != session.side_of(id):
			session.team[helper].assists = int(session.team[helper].get("assists", 0)) + 1
			session.team[helper].points = int(session.team[helper].get("points", 0)) + 50
	_harmed.erase(id)
	_end_heal(id)
	# The box: what they carried (a player's game tells the host what that was; the AI's is known here).
	var box := _next_box
	_next_box += 1
	var g := ground((p.pos as Vector3) + Vector3.UP * .6)
	boxes[box] = [g if g.is_finite() else p.pos, float(p.yaw), _piece_loot(p), session.display_name(id), session.side_of(id)]
	if session.is_bot(id): (boxes[box][2] as Array).append_array(session.bots.belongings(id))
	pv_fallen.rpc(by, id, p.pos, float(p.yaw), way * maxf(knock, 60.0) * 1.9, bone, weapon, head, metres, box)
	print("PVP_KILL %s > %s (%s%s, %d m)" % [session.display_name(by) if session.team.has(by) else "?", session.display_name(id), weapon, ", head" if head else "", metres])

## The materials and half of the pieces they had on them.
func _piece_loot(p: Dictionary) -> Array:
	var out: Array = []
	for m: String in p.get("mats", {}):
		if int(p.mats[m]) > 0:
			out.append(["mats:" + m, int(p.mats[m])])
			p.mats[m] = 0
	for k in mini(int(p.get("kits", 0)), 3): out.append(["healthkit:medium", 1])
	p.kits = 0
	return out

## (every game) `id` is dead: the body falls where it stood (their figure, or a new one for the player's own).
@rpc("authority", "call_local", "reliable")
func pv_fallen(by: int, id: int, at: Vector3, yaw: float, push: Vector3, bone: String, weapon: String, head: bool, metres: int, box: int) -> void:
	if not is_inside_tree() or not session.team.has(id): return
	var p: Dictionary = session.team[id]
	p.hp = 0
	var a = session.avatars.get(id)
	if a == null or not is_instance_valid(a):
		a = session.Figure.new()
		add_child(a)
		a.session = session
		var who: String = session.char_of(id)
		a.setup(session.Figure.asset_for(who, str(p.get("outfit", "default"))), at, who)
		a.apply_hair(str(p.get("hair", "default")), int(p.get("hair_color", 0)), who)
		a.apply_gear(p.get("gear", []))
		a.rotation.y = yaw
		a.arm(id)
		a.wear_band(session.SIDE_COLOURS[session.side_of(id)])
	else:
		session.avatars.erase(id)
		session._avatar_text.erase(id)
		a.get_parent().remove_child(a)
		add_child(a)
		a.global_position = at
	a.replicated = false
	if a.squad_pose != null: a.squad_pose.active = false
	if a.carried != null:
		a.carried.queue_free()
		a.carried = null
	if a.lamp != null: a.lamp.visible = false
	a.key = -200 - id
	a.sound(preload("res://assets/audio/zombies/death_1.ogg"), -14.0)
	a.go_limp(push, bone)
	corpses.append(a)
	if corpses.size() > corpse_cap:
		var old = corpses.pop_front()
		if is_instance_valid(old): old.queue_free()
	var blood = session.blood()
	if blood != null and head: blood.wound(a, (a.bodies as Dictionary).get("head"), at + Vector3.UP * 1.6, push.normalized(), 90.0, true)
	if hud != null: hud.killed(by, id, weapon, head, metres)
	if id == session.local_id():
		spectate = by if session.team.has(by) and by != id else 0
		_was_dead = true
		session.Career.add("pvp_deaths", 1)
		var kit := _my_kit()
		if multiplayer.is_server(): _fill_box(box, kit)
		else: pv_kit.rpc_id(1, box, kit)
		_empty_hands(session.main.story.gun)
		session.main.player.release_object()
	elif by == session.local_id():
		session.Career.add("pvp_kills", 1)
		if head: session.Career.add("pvp_heads", 1)

## What this player carried: the weapons with their rounds, what was fitted to them and in the bag, the grenades.
func _my_kit() -> Array:
	var out: Array = []
	var gun: InteriorGun = session.main.story.gun
	for cls in ["rifle", "sniper", "shotgun", "pistol"]:
		if not gun.has_weapon(cls): continue
		var st: Dictionary = {"mag": gun.mag, "chambered": gun.chambered, "reserve": gun.reserve} if gun.weapon == cls else gun._stock[cls]
		out.append(["weapon:" + str(gun.models[cls]), 1, [int(st.mag), bool(st.chambered), int(st.reserve)]])
	var inv := InteriorInventory.current
	if inv != null:
		for it in inv.bag:
			if it is Dictionary: out.append([InteriorItems.drop_kind(it), 1])
		for w: String in inv.attached:
			for mount in inv.attached[w]:
				if inv.attached[w][mount] is Dictionary: out.append([InteriorItems.drop_kind(inv.attached[w][mount]), 1])
		for slot in inv.worn:
			if inv.worn[slot] is Dictionary: out.append([InteriorItems.drop_kind(inv.worn[slot]), 1])
	var g = session.main.grenades
	if g != null and int(g.count) > 0: out.append(["grenade", int(g.count)])
	return out.slice(0, 24)

@rpc("any_peer", "reliable")
func pv_kit(box: int, items: Array) -> void:
	if multiplayer.is_server(): _fill_box(box, items)

func _fill_box(box: int, items: Array) -> void:
	if not boxes.has(box): return
	var list: Array = boxes[box][2]
	for it in items.slice(0, 24):
		if not it is Array or (it as Array).size() < 2: continue
		var kind := str(it[0])
		var ok := kind == "grenade" or not InteriorItems.from_drop(kind).is_empty() or (kind.begins_with("weapon:") and InteriorArsenal.WEAPONS.has(kind.trim_prefix("weapon:")))
		if not ok: continue
		var row: Array = [kind, clampi(int(it[1]), 1, 20)]
		if kind.begins_with("weapon:"):
			var am: Array = it[2] if (it as Array).size() > 2 and it[2] is Array and (it[2] as Array).size() >= 3 else [0, false, 0]
			row.append([clampi(int(am[0]), 0, 120), bool(am[1]), clampi(int(am[2]), 0, 999)])
		list.append(row)

## (host, every blast) What it does: to everyone near with nothing between, the one who threw it too; to what is built.
func boom_by(at: Vector3, by: int) -> void:
	if not multiplayer.is_server() or rphase != "live": return
	var space := get_world_3d().direct_space_state
	for id: int in session.team.keys():
		var p: Dictionary = session.team[id]
		if int(p.hp) <= 0: continue
		var chest: Vector3 = p.pos + Vector3.UP * 1.05
		var d := chest.distance_to(at)
		if d > 8.5: continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * .25, chest, 2)).is_empty(): continue
		var f := clampf(1.0 - (d - 2.2) / 6.3, 0.0, 1.0)
		var way := (chest - at + Vector3.UP * .8).normalized()
		harm(by, id, "chest", chest, way, lerpf(10.0, 230.0, f * f), "grenade", 320.0 * f + 80.0)

func boom(at: Vector3) -> void:
	for id in structures.pieces.keys():
		var p: Dictionary = structures.pieces.get(id, {})
		if p.is_empty(): continue
		var d: float = structures.transform_of(p).origin.distance_to(at)
		if d < 4.2: damage_piece(id, 260.0 * (1.0 - d / 4.2), at)

## (every game, the shooter's) A round into what is built: the host wears it down (wood quickly, stone and iron hardly).
const STOPS := {"stone": .12, "iron": .07, "reinforced": .2, "sandbag": .12, "palisade": .4}
func piece_shot(pid: int, dealt: float) -> void:
	if rphase != "live": return
	if multiplayer.is_server(): _piece_hurt(pid, dealt)
	else: pv_piece.rpc_id(1, pid, dealt)

@rpc("any_peer", "unreliable", "call_remote")
func pv_piece(pid: int, dealt: float) -> void:
	if multiplayer.is_server(): _piece_hurt(pid, clampf(dealt, 0.0, 400.0))

func _piece_hurt(pid: int, dealt: float) -> void:
	var p: Dictionary = structures.pieces.get(pid, {})
	if p.is_empty() or rphase != "live": return
	damage_piece(pid, dealt * .22 * float(STOPS.get(str(p.t), 1.0)))

## (host) A shot heard: the squad AI near enough turn to it.
func heard_shot(id: int, at: Vector3, _weapon: String) -> void:
	if session.bots != null and session.bots.has_method("heard_shot"): session.bots.heard_shot(id, at)

## (this game) A round passed close: the view flinches.
func near_miss(by: int, d: float) -> void:
	if session.side_of(by) == session.side_of(session.local_id()): return
	if int(session.team.get(session.local_id(), {"hp": 0}).hp) > 0: session.main.player.punch(Vector3(randf_range(-.5, .5), randf_range(-.6, .6), randf_range(-1, 1)) * (1.0 - d / 4.5))

func fired(id: int) -> void:
	if stage >= OVER or not session.team.has(id): return
	var p: Dictionary = session.team[id]
	if p.hp <= 0: return
	p.shots += 1

## (host) The sentry guns: at the nearest of the other side they can see.
var _sentry_look := 0.0
func _sentries(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	defences.ammo_tick(delta)
	for id in defences.guns:
		var g: Dictionary = defences.guns[id]
		var pc: Dictionary = structures.pieces.get(id, {})
		if pc.is_empty(): continue
		g.look = float(g.look) - delta
		g.wait = float(g.wait) - delta
		var owner_id := int(pc.get("o", 1))
		var side := int(pc.get("sd", 0))
		var muzzle: Vector3 = (g.pivot as Node3D).global_position
		if float(g.look) <= 0.0:
			g.look = defences.LOOK_GAP
			g.target = 0
			var best: float = defences.RANGE
			for m: int in session.team:
				var q: Dictionary = session.team[m]
				if int(q.hp) <= 0 or int(q.get("side", 0)) == side or rphase != "live": continue
				var d := muzzle.distance_to(q.pos)
				if d >= best: continue
				var at: Vector3 = q.pos + Vector3.UP * 1.1
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle + (at - muzzle).normalized() * .7, at, 2)).is_empty():
					best = d
					g.target = m
			if int(g.target) == 0 and g.aim.is_finite(): sv_sentry_aim.rpc(id, Vector3.INF)
		if int(g.target) == 0 or not session.team.has(int(g.target)) or float(g.wait) > 0.0: continue
		# 0.92: its own belt and reserve (defences.gd), its rate cut by 60% (.26 s a round before).
		if not defences.take_round(id):
			g.wait = .25
			continue
		g.wait = .65
		var q2: Dictionary = session.team[int(g.target)]
		var at2: Vector3 = q2.pos + Vector3.UP * 1.1 + Vector3(randf_range(-.5, .5), randf_range(-.4, .4), randf_range(-.5, .5)) * muzzle.distance_to(q2.pos) / 22.0
		sv_sentry_shot.rpc(id, at2)
		defences.shots += 1
		if at2.distance_to(q2.pos + Vector3.UP * 1.1) < .34: harm(owner_id, int(g.target), "chest", at2, (at2 - muzzle).normalized(), 17.0, "bulwark_g3", 60.0)

# ---------------------------------------------------------------- building (whose it is)

func try_place(id: int, p: Dictionary) -> String:
	if not session.team.has(id) or int(session.team[id].hp) <= 0: return "Down"
	p.by = id
	var at: Vector3 = structures.transform_of({"t": str(p.get("t", "wall")), "i": int(p.get("i", 0)), "j": int(p.get("j", 0)), "l": int(p.get("l", 0)), "r": int(p.get("r", 0))}).origin
	if base_side(at) != session.side_of(id): return "Not your ground"
	var was: Callable = structures.side_of
	structures.side_of = Callable()
	var before: int = _next_piece
	var why: String = super.try_place(id, p)
	structures.side_of = was
	if why == "" and structures.pieces.has(before): pv_piece_side.rpc(before, session.side_of(id))
	return why

@rpc("authority", "call_local", "reliable")
func pv_piece_side(pid: int, side: int) -> void:
	if structures.pieces.has(pid): structures.pieces[pid].sd = side

func try_remove(by: int, pid: int) -> String:
	var p: Dictionary = structures.pieces.get(pid, {})
	if p.is_empty() or not session.team.has(by): return ""
	if int(p.get("sd", base_side(structures.transform_of(p).origin))) != session.side_of(by): return "Not yours"
	return super.try_remove(by, pid)

func toggle_gate(id: int, by: int) -> String:
	var p: Dictionary = structures.pieces.get(id, {})
	if not p.is_empty() and session.team.has(by) and int(p.get("sd", 0)) != session.side_of(by): return "Not yours"
	return super.toggle_gate(id, by)

# ---------------------------------------------------------------- the E actions

## A side's own chest, store and stations in the fields Survive's rules read.
func _use_base(side: int) -> void:
	chest = int(bases[side].chest)
	store = bases[side].store
	stations = bases[side].stations

func _put_base(side: int) -> void: bases[side].chest = chest

func candidate(id: int) -> String:
	if not session.team.has(id): return ""
	var p: Dictionary = session.team[id]
	if int(p.hp) <= 0: return ""
	var at: Vector3 = p.pos
	var side: int = session.side_of(id)
	var bot: bool = session.is_bot(id)
	if not bot and int(p.kits) > 0:
		for other: int in session.team:
			if other != id and session.side_of(other) == side and int(session.team[other].hp) > 0 and int(session.team[other].hp) < MAX_HP * .85 and at.distance_to(session.team[other].pos) < 2.0: return "patch%d" % other
	var d := _best_drop(id, at)
	if d != "": return d
	for k in boxes:
		if at.distance_to(boxes[k][0]) < BOX_REACH and not (boxes[k][2] as Array).is_empty(): return "box%d" % k
	if at.distance_to(bases[side].stations.chest_at()) < 2.3: return "chest"
	if at.distance_to(bases[side].stations.maker_at()) < 2.4: return "maker"
	if not bot and id == session.local_id() and hud != null:
		var aimed: String = hud.aimed_action()
		if aimed != "": return aimed
	return ""

## The drop the player means: near, and nearest to where they look.
func _best_drop(id: int, at: Vector3) -> String:
	var best := -1
	var best_v := INF
	var p: Dictionary = session.team[id]
	var eye := at + Vector3.UP * 1.5
	var look := Basis(Vector3.UP, float(p.yaw)) * Basis(Vector3.RIGHT, float(p.pitch)) * Vector3.FORWARD
	for k: int in drops:
		var dp: Vector3 = drops[k][0]
		if at.distance_to(dp) > 2.1: continue
		var to := dp - eye
		var v := 1.0 - look.dot(to.normalized()) + to.length() * .08
		if v < best_v:
			best_v = v
			best = k
	return "drop%d" % best if best >= 0 else ""

func prompt_for(action: String) -> String:
	var e := PvpHud.key("hold")
	if action.begins_with("box"):
		var b: Array = boxes.get(int(action.trim_prefix("box")), [])
		return "" if b.is_empty() else "%s  •  Lootbox: %s" % [e, str(b[3])]
	if action.begins_with("drop"): return drop_prompt(int(action.trim_prefix("drop")))
	_use_base(session.side_of(session.local_id()))
	return super.prompt_for(action)

func local_use(action: String) -> bool:
	if action.begins_with("box"):
		hud.open_box(int(action.trim_prefix("box")))
		return true
	_use_base(session.side_of(session.local_id()))
	return super.local_use(action)

func _chest_for(id: int, room: int) -> void:
	var side: int = session.side_of(id)
	_use_base(side)
	super._chest_for(id, room)
	_put_base(side)

func _craft_for(id: int, recipe: String, times := 1) -> void:
	var side: int = session.side_of(id)
	_use_base(side)
	super._craft_for(id, recipe, times)
	_put_base(side)

func _deposit_for(id: int, quiet_empty := false) -> void:
	_use_base(session.side_of(id))
	super._deposit_for(id, quiet_empty)

func interact(id: int, action: String) -> void:
	if stage >= OVER or not session.team.has(id): return
	var p: Dictionary = session.team[id]
	if int(p.hp) <= 0: return
	if action.begins_with("drop"):
		take_drop(id, int(action.trim_prefix("drop")))
		return
	if action.begins_with("boxtake/"):
		_take_box(id, int(action.get_slice("/", 1)), int(action.get_slice("/", 2)))
		return
	# 0.92: only your own side's sentry guns and floodlights.
	if action.begins_with("sentry/") or action.begins_with("lamp/"):
		var pc: Dictionary = structures.pieces.get(int(action.get_slice("/", 1)), {})
		if pc.is_empty() or int(pc.get("sd", base_side(structures.transform_of(pc).origin))) != session.side_of(id):
			session.personal(id, "Not yours")
			return
	_use_base(session.side_of(id))
	super.interact(id, action)

## (host) `id` takes row `row` of a box (-1: everything that goes in their hands, bag and pockets).
func _take_box(id: int, box: int, row: int) -> void:
	if not boxes.has(box) or (session.team[id].pos as Vector3).distance_to(boxes[box][0]) > BOX_REACH + .8: return
	var items: Array = boxes[box][2]
	var rows: Array = range(items.size()) if row < 0 else [row]
	var keep: Array = []
	for n in items.size():
		# (All of it: rounds and things, not somebody's guns over your own.)
		if n in rows and not (row < 0 and str(items[n][0]).begins_with("weapon:")) and _give(id, items[n]): continue
		keep.append(items[n])
	boxes[box][2] = keep

func _give(id: int, it: Array) -> bool:
	var p: Dictionary = session.team[id]
	var kind := str(it[0])
	if kind.begins_with("mats:"):
		var m := kind.trim_prefix("mats:")
		p.mats[m] = int(p.mats.get(m, 0)) + int(it[1])
	elif kind.begins_with("healthkit"):
		if int(p.kits) >= MAX_KITS: return false
		add_kit(p, drop_size(kind))
	elif kind == "grenade":
		for n in int(it[1]): session.reward(id, "grenade")
	elif kind.begins_with("weapon:"):
		if session.is_bot(id): return false
		session.give_weapon(id, kind.trim_prefix("weapon:"), it[2] if it.size() > 2 else [0, false, 0])
	elif kind.begins_with("gear:") or kind.begins_with("attach:"):
		if session.is_bot(id) or bool(p.get("bag_full", false)): return false
		session.give_item(id, kind)
	else: return false
	return true

# ---------------------------------------------------------------- what every game sees

func avatar_hidden(id: int) -> bool: return not session.team.has(id) or int(session.team[id].hp) <= 0

func avatar_made(a, id: int, _p: Dictionary) -> void:
	a.arm(id)
	a.wear_band(session.SIDE_COLOURS[session.side_of(id)])
	# (The other side wears no name: not even the one it was made with.)
	if a.caption != null: a.caption.text = ""

func tag_for(id: int, text: String, metres: int) -> String:
	if session.side_of(id) != session.side_of(session.local_id()): return ""
	if int(session.team[id].hp) <= 0: return text
	var t: String = session.title_of(id)
	return "%s   %d m" % [session.display_name(id), metres] + ("\n" + t if t != "" else "")

const CLIPS := ["idle", "walk", "walk_hurt", "run", "knockdown", "crawl", "down_idle", "crouch_walk"]
const FAST_KEYS := ["pos", "yaw", "pitch", "light", "clip", "act", "hp", "shots", "hit", "shot_at", "held", "heal_t"]
var _slow_wait := 0.0
var _slow_hash := 0
var _seen_fast := -1

## (host) Up to twenty-four survivors, twenty times a second: where they are in ~40 bytes each, unreliable; names, kit, scores and
## the round (what changes seldom), reliable and only when it has changed, four times a second at most.
func net_send(final_state := false) -> void:
	var fast := _pack_fast()
	var peers: Array = []
	for id in session.network_ready:
		if id != 1 and multiplayer.get_peers().has(id) and session.peer.get_peer(id).get_state() == ENetPacketPeer.STATE_CONNECTED: peers.append(id)
	for id in peers: pv_fast.rpc_id(id, fast)
	_slow_wait -= session.STATE_RATE
	if _slow_wait > 0.0 and not final_state: return
	_slow_wait = .25
	var slow := var_to_bytes(_pack_slow())
	var h := hash(slow)
	if h == _slow_hash and not final_state and peers.size() == _slow_peers: return
	_slow_hash = h
	_slow_peers = peers.size()
	var z := slow.compress(FileAccess.COMPRESSION_GZIP)
	for id in peers: pv_slow.rpc_id(id, z)
var _slow_peers := 0

func _pack_fast() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u32(Engine.get_physics_frames())
	b.put_float(rt)
	b.put_float(clock)
	b.put_u8(session.team.size())
	for id: int in session.team:
		var p: Dictionary = session.team[id]
		var at: Vector3 = (p.pos as Vector3) - origin
		b.put_32(id)
		b.put_16(clampi(roundi(at.x * 100.0), -32767, 32767))
		b.put_16(clampi(roundi(at.y * 100.0), -32767, 32767))
		b.put_16(clampi(roundi(at.z * 100.0), -32767, 32767))
		b.put_16(roundi(wrapf(float(p.yaw), -PI, PI) / PI * 32767.0))
		b.put_8(clampi(roundi(float(p.pitch) / 1.6 * 127.0), -127, 127))
		b.put_u8(maxi(CLIPS.find(str(p.clip)), 0) | (128 if bool(p.light) else 0) | (64 if bool(p.get("held", false)) else 0))
		b.put_u8(clampi(int(p.hp), 0, 255))
		b.put_u16(int(p.shots) & 65535)
		b.put_half(float(p.get("heal_t", -1.0)))
		var hit: Array = p.get("hit", [0.0, 0.0, 0, 0])
		b.put_u8(int(hit[3]) & 255)
		var act: PackedFloat32Array = p.get("act", PackedFloat32Array())
		var mask := 0
		for i in mini(act.size(), 16):
			if i != 0 and i != 12 and i != 15 and act[i] != 0.0: mask |= 1 << i
		b.put_u16(mask)
		b.put_u32(int(act[0]) if act.size() > 0 else 0)
		b.put_8(int(act[12]) if act.size() > 12 else -1)
		b.put_u16(int(act[15]) if act.size() > 15 else 0)
		for i in 16:
			if mask & (1 << i): b.put_half(act[i])
	return b.data_array

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func pv_fast(data: PackedByteArray) -> void:
	if not is_inside_tree() or not session.active or data.size() < 13: return
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var frame := b.get_u32()
	if frame <= _seen_fast: return
	_seen_fast = frame
	# 0.94: when the host had them (NetClock): the figures are drawn between its words, not chased.
	session.snap_t = NetClock.frame_t(frame)
	NetClock.heard(session.snap_t)
	rt = b.get_float()
	clock = b.get_float()
	for n in b.get_u8():
		var id := b.get_32()
		var at := origin + Vector3(b.get_16(), b.get_16(), b.get_16()) / 100.0
		var yaw := float(b.get_16()) / 32767.0 * PI
		var pitch := float(b.get_8()) / 127.0 * 1.6
		var bits := b.get_u8()
		var hp := b.get_u8()
		var shots := b.get_u16()
		var heal := b.get_half()
		var hits := b.get_u8()
		var mask := b.get_u16()
		var act := PackedFloat32Array()
		act.resize(16)
		act[0] = b.get_u32()
		act[12] = b.get_8()
		act[15] = b.get_u16()
		for i in 16:
			if mask & (1 << i): act[i] = b.get_half()
		if not session.team.has(id): continue
		var p: Dictionary = session.team[id]
		p.pos = at
		p.yaw = yaw
		p.pitch = pitch
		p.clip = CLIPS[mini(bits & 15, CLIPS.size() - 1)]
		p.light = bits & 128 != 0
		p.held = bits & 64 != 0
		p.hp = hp
		p.shots = shots
		p.heal_t = heal
		p.act = act
		p.hit = [INF, INF, 0, hits]

func _pack_slow() -> Array:
	var members := {}
	for id: int in session.team:
		var q: Dictionary = (session.team[id] as Dictionary).duplicate()
		for k in FAST_KEYS: q.erase(k)
		members[id] = q
	return [members, stage, rphase, round_no, score, last_win, last_why, drops, boxes, pickups, bases[0].chest, bases[0].store, bases[1].chest, bases[1].store, structures.revision, mvp, inf_walls, text_line, defences.pack()]

@rpc("authority", "reliable")
func pv_slow(z: PackedByteArray) -> void:
	if not is_inside_tree() or not session.active: return
	var s: Array = bytes_to_var(z.decompress_dynamic(1048576, FileAccess.COMPRESSION_GZIP))
	if s.size() < 18: return
	var members: Dictionary = s[0]
	for id in session.team.keys():
		if not members.has(id): session.team.erase(id)
	for id: int in members:
		var q: Dictionary = members[id]
		if not session.team.has(id):
			session.team[id] = {"pos": origin, "yaw": 0.0, "pitch": 0.0, "light": false, "clip": "idle", "hp": 0, "shots": 0, "held": false, "heal_t": -1.0}
		(session.team[id] as Dictionary).merge(q, true)
	stage = int(s[1])
	rphase = str(s[2])
	round_no = int(s[3])
	score = s[4]
	last_win = int(s[5])
	last_why = str(s[6])
	drops = s[7]
	boxes = s[8]
	pickups = s[9]
	bases[0].chest = int(s[10])
	bases[0].store = s[11]
	bases[1].chest = int(s[12])
	bases[1].store = s[13]
	mvp = int(s[15])
	inf_walls = bool(s[16])
	text_line = str(s[17])
	if s.size() > 18 and defences != null: defences.apply(s[18])

## The day's light on the match's clock: 0 day .. 1 night (the turn takes TURN seconds).
func night_at(t: float) -> float:
	var c := fposmod(t, DAY + NIGHT)
	if c < DAY: return clampf((c - (DAY - TURN)) / TURN, 0.0, 1.0)
	return 1.0 - clampf((c - (DAY + NIGHT - TURN)) / TURN, 0.0, 1.0)

func turn_left() -> float:
	var c := fposmod(clock, DAY + NIGHT)
	return (DAY - c) if c < DAY else (DAY + NIGHT - c)

const PVP_FAR := 300.0
func render(delta: float) -> void:
	# (0.91: a phone's first frames draw what the match will draw, behind the loading screen: survive.gd `_warm_view`.)
	if _warm_f >= 0: _warm_view()
	var me: int = session.local_id()
	var p: Dictionary = session.team.get(me, {})
	if not multiplayer.is_server():
		clock += delta
		rt += delta
	var eye: Vector3 = session.main.player.global_position
	var cam: Camera3D = session.main.player.camera
	var dead: bool = p.is_empty() or int(p.hp) <= 0
	_spectate_tick(delta, dead)
	if _spec_cam != null and _spec_cam.current: eye = _spec_cam.global_position
	if cam != null: cam.far = 150.0 if session.main.mobile else PVP_FAR
	forest.stream(eye)
	structures.redraw()
	_light(move_toward(light_k, night_at(clock), delta * .2))
	_env.fog_density = lerpf(.0016, .0115, light_k)
	for b: Dictionary in bases:
		if b.cabin.has_method("set_lit"): b.cabin.set_lit(clampf((light_k - .25) * 1.6, 0.0, 1.0))
		b.stations.set_night(light_k)
		b.stations.frame(delta)
	for key in _amb:
		var a: AudioStreamPlayer = _amb[key]
		a.volume_db = lerpf(-60.0, float(a.get_meta("full")) - 5.0, light_k)
		if a.volume_db > -55.0 and not a.playing: a.play()
		elif a.volume_db <= -55.0 and a.playing: a.stop()
	draw_drops()
	_draw_pickups()
	_draw_boxes()
	_mess_tick(delta)
	if defences != null: defences.frame(delta)
	# Held at the base until the round opens.
	if not dead and rphase == "prep" and stage < OVER:
		var c: Vector3 = bases[session.side_of(me)].centre
		var flat := Vector2(session.main.player.global_position.x - c.x, session.main.player.global_position.z - c.z)
		if flat.length() > PREP_R:
			var back := flat.normalized() * PREP_R
			session.main.player.global_position = Vector3(c.x + back.x, session.main.player.global_position.y, c.z + back.y)
			session.main.player.velocity = Vector3.ZERO
	_scope_view(150.0 if session.main.mobile else PVP_FAR)
	if hud != null:
		hud.live_markers.clear()
		hud.frame(delta)

## Dead: the eye at the shoulder of whoever did it a moment, then of a teammate (left and right click change who).
func _spectate_tick(delta: float, dead: bool) -> void:
	if stage >= OVER:
		return
	if not dead:
		if _spec_cam != null and _spec_cam.current:
			session.main.player.camera.make_current()
		_was_dead = false
		return
	if _spec_cam == null:
		_spec_cam = Camera3D.new()
		_spec_cam.fov = 70.0
		_spec_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_spec_cam)
	if not _spec_cam.current:
		_spec_cam.global_transform = session.main.player.camera.global_transform
		_spec_cam.make_current()
		_spec_at = _spec_cam.global_position
	_spec_cam.far = 150.0 if session.main.mobile else PVP_FAR
	if spectate != 0 and (not session.team.has(spectate) or int(session.team[spectate].hp) <= 0 or (session.side_of(spectate) != session.side_of(session.local_id()) and _spec_hold <= 0.0)): spectate = 0
	_spec_hold = maxf(0.0, _spec_hold - delta)
	if spectate == 0:
		for id: int in session.team:
			if id != session.local_id() and int(session.team[id].hp) > 0 and session.side_of(id) == session.side_of(session.local_id()):
				spectate = id
				break
	if spectate == 0 or not session.avatars.has(spectate): return
	var a = session.avatars[spectate]
	_spec_yaw = lerp_angle(_spec_yaw, a.rotation.y, 1.0 - exp(-7.0 * delta))
	_spec_pitch = lerpf(_spec_pitch, float(session.team[spectate].pitch) * .6, 1.0 - exp(-7.0 * delta))
	var b := Basis(Vector3.UP, _spec_yaw) * Basis(Vector3.RIGHT, clampf(_spec_pitch, -.6, .5))
	var head: Vector3 = a.global_position + Vector3.UP * 1.62
	var want: Vector3 = head + b * Vector3(.42, .18, 2.3)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(head, want, 2))
	if not hit.is_empty(): want = hit.position + (head - want).normalized() * .15
	_spec_at = _spec_at.lerp(want, 1.0 - exp(-12.0 * delta)) if _spec_at.distance_to(want) < 14.0 else want
	_spec_cam.global_transform = Transform3D(b, _spec_at)
var _spec_hold := 0.0

func spectate_next(step: int) -> void:
	var list: Array = []
	for id: int in session.team:
		if id != session.local_id() and int(session.team[id].hp) > 0 and session.side_of(id) == session.side_of(session.local_id()): list.append(id)
	if list.is_empty(): return
	list.sort()
	spectate = list[posmod(list.find(spectate) + step, list.size())]

## The lootboxes: an olive duffel with the side's band, shining.
func _draw_boxes() -> void:
	for k in _box_nodes.keys():
		if not boxes.has(k):
			_box_nodes[k].queue_free()
			_box_nodes.erase(k)
	for k in boxes:
		var b: Array = boxes[k]
		if _box_nodes.has(k):
			(_box_nodes[k] as Node3D).visible = not (b[2] as Array).is_empty()
			continue
		var n := box_node(int(b[4]))
		add_child(n)
		n.position = b[0]
		n.rotation.y = float(b[1]) + .6
		_box_nodes[k] = n

## A fallen fighter's box in their side's band. 0.91: its two meshes and its looks made once and shared (each box made
## its own, and the first one's looks were readied in the frame it appeared); shown once behind the loading screen.
static var _box_parts := {}
func box_node(side: int) -> Node3D:
	if _box_parts.is_empty():
		var kit := InteriorBoxKit.new()
		kit.box(Vector3(.62, .24, .3), Transform3D(Basis.IDENTITY, Vector3(0, .13, 0)))
		kit.box(Vector3(.56, .07, .24), Transform3D(Basis.IDENTITY, Vector3(0, .27, 0)))
		for x in [-.2, .2]: kit.box(Vector3(.05, .31, .32), Transform3D(Basis.IDENTITY, Vector3(x, .155, 0)))
		_box_parts.mesh = kit.commit()
		var bk := InteriorBoxKit.new()
		bk.box(Vector3(.1, .315, .325), Transform3D(Basis.IDENTITY, Vector3(0, .155, 0)))
		_box_parts.band = bk.commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(.24, .25, .17)
		m.roughness = .95
		_box_parts.mat = m
	var key := "band%d" % side
	if not _box_parts.has(key):
		var bm := StandardMaterial3D.new()
		bm.albedo_color = session.SIDE_COLOURS[side]
		bm.emission_enabled = true
		bm.emission = bm.albedo_color
		bm.emission_energy_multiplier = .5
		_box_parts[key] = bm
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _box_parts.mesh
	mi.material_override = _box_parts.mat
	n.add_child(mi)
	var band := MeshInstance3D.new()
	band.mesh = _box_parts.band
	band.material_override = _box_parts[key]
	n.add_child(band)
	Shine.apply(n, true, Vector3(0, .5, 0), .5)
	return n

# ---------------------------------------------------------------- the end

func pace_mul() -> float: return 1.0
func pack_extra() -> Array: return []
func final_screen(box: Control) -> void:
	var side: int = session.side_of(session.local_id())
	var won: bool = last_win == side
	var t := SleepType.label("%s  %d - %d" % ["Victory" if won else "Defeat", score[side], score[1 - side]], SleepType.serif(), 46, session.SIDE_COLOURS[last_win].lightened(.4))
	box.add_child(t)
	if session.team.has(mvp): box.add_child(SleepType.label("Best: %s" % session.display_name(mvp), SleepType.text(600), 18, SleepType.SODIUM))
	hud.board_into(box)
	if not _won_logged:
		_won_logged = true
		var me: Dictionary = session.team.get(session.local_id(), {})
		session.Career.add("pvp_matches", 1)
		if won: session.Career.add("pvp_wins", 1)
		var xp := int(me.get("points", 0)) + (400 if won else 150)
		var r: Array = session.Career.earn(xp)
		box.add_child(SleepType.label("+%d XP   •   Rank %d" % [xp, int(r[1])] + ("  (was %d)" % int(r[0]) if int(r[1]) > int(r[0]) else ""), SleepType.mono(1), 16, SleepType.BONE))
		var fx := InteriorGunFx.of(session.main)
		if fx != null: fx.ui("ui_win" if won else "ui_loss", -6.0)

func objective() -> String: return ""

func pack_state() -> Array: return []
func apply_state(_s: Array) -> void: pass

func _exit_tree() -> void:
	InteriorZombie.lazy_hits = false
	var inv := InteriorInventory.current
	if inv != null and is_instance_valid(inv): inv.end_match()

# ---------------------------------------------------------------- debug

func debug_command(id: int, line: String, _stepped := false) -> String:
	var words := line.trim_prefix("sv ").split(" ")
	match words[0]:
		"where": return "PvP  •  round %d %s  •  %d - %d  •  %d v %d" % [round_no, rphase, score[0], score[1], alive(0), alive(1)]
		"live":
			if rphase == "prep": rt = 9999.0
			return "Debug: the round opens"
		"night":
			clock = DAY if night_at(clock) < .5 else 0.0
			return "Debug: the sky turns"
		"win":
			var loser: int = 1 - session.side_of(id)
			for m: int in session.team.keys():
				if session.side_of(m) == loser and int(session.team[m].hp) > 0: harm(id, m, "chest", session.team[m].pos + Vector3.UP, Vector3.UP, 5000.0, "", 80.0)
			return "Debug: the other side falls"
		"score":
			score[session.side_of(id)] = int(words[1]) if words.size() > 1 else int(rules.score) - 1
			return "Debug: score %s" % str(score)
		"infinite":
			inf_walls = not inf_walls
			return "Debug: infinite pieces %s" % ("on" if inf_walls else "off")
	return "Debug: PvP commands: where, live, night, win, score <n>, infinite"

func survive_stats() -> Array:
	return ["pvp: round %d %s %.0f s  score %s  alive %d v %d  night %.2f" % [round_no, rphase, rt, str(score), alive(0), alive(1), light_k],
		"drops %d  boxes %d  pickups %d  structures %d  corpses %d  sentries %d" % [drops.size(), boxes.size(), pickups.size(), structures.count(), corpses.size(), defences.guns.size()]]
