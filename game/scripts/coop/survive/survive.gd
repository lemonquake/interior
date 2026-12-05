extends "res://scripts/coop/mission.gd"
## Survive the Night (0.85): the squad game's second mode. A forest clearing far from the town (forest.gd), the
## A-frame cabin in it (cabin.gd), the Ammo Chest and the Materializer in the cabin (stations.gd), what the squad builds
## (build.gd). Daylight lasts until every human votes to start the wave; the night is a timed siege; dawn ends it,
## what is left of the wave falls, and the next daylight begins with everything as the night left it.
##
## It is a mission (scripts/coop/mission.gd): the infected, their hits and gore, the healthkits, the downed and
## revives, the squad AI, the networking and the debug menu all work as in the story missions. What differs: the host's
## tick (`_tick`: the phases, the waves, the infected's way in through the squad's walls), every peer's `render`, the E
## actions, and the state it sends (`pack_state` / `apply_state`, session.gd).
##
## Tuning: TUNE (waves, pacing, the chest, pickups, cleanup), RECIPES, MATS.

const ForestScript := preload("res://scripts/coop/survive/forest.gd")
const BuildScript := preload("res://scripts/coop/survive/build.gd")
## (Loaded when the game starts: the cabin's builder; tests fall back to a plain stand-in while it is missing.)
const CABIN := "res://scripts/coop/survive/cabin.gd"
const CABIN_STAND_IN := "res://tests/_survive_cabin_stand_in.gd"
const StationsScript := preload("res://scripts/coop/survive/stations.gd")
const HudScript := preload("res://scripts/coop/survive/hud.gd")
const SquadJobs := preload("res://scripts/coop/survive/survive_bots.gd")
const Specials := preload("res://scripts/coop/survive/specials.gd")
const DefencesScript := preload("res://scripts/coop/survive/defences.gd")
const SupplyScript := preload("res://scripts/coop/survive/supply.gd")
## 0.88: score, cards, omens, the forge, call-ins, tasks, the new infected, the career.
const ExtrasScript := preload("res://scripts/coop/survive/extras.gd")
var extras
## 0.93: the Iron Helmet, the Climber, the Charger, the Burrower and the Breaker (hunters.gd).
const HuntersScript := preload("res://scripts/coop/survive/hunters.gd")
## 0.95: the Flyer, the Shade and the Hurler (stalkers.gd).
const StalkersScript := preload("res://scripts/coop/survive/stalkers.gd")
const CrowdBodyS := preload("res://scripts/crowd/crowd_body.gd")
var hunters
var stalkers

var survive := true

var TUNE := {
	"start_walls": 30,
	## 0.87: a starting kit beside the walls (a tower, two ladders, a deck): less to grind before the first night.
	"start_kit": {"stairs": 4, "ladder": 4, "floor": 4, "low": 4},
	"chest_start": 2000, "chest_cap": 2000,
	"allow": 100, "allow_secs": 120.0,
	"reserve_cap": {"pistol": 180, "rifle": 300, "shotgun": 64, "sniper": 40},
	"night_secs": 240.0, "night_add": 30.0, "night_max": 420.0,
	"dusk_secs": 14.0, "dawn_secs": 10.0,
	## 0.86: nonstop from every side until the timer ends. A batch: (base + level a night) x (1 + player a survivor
	## past the first); one every `batch_every` s (faster each night, to `batch_min`). On their feet at once: the cap.
	"batch_base": 2.0, "batch_level": .45, "batch_player": .5, "batch_every": 7.0, "batch_faster": .5, "batch_min": 2.5,
	"boss_every": 6, "boss_fodder": .65,
	"cap_base": 14, "cap_add": 2, "cap_per_player": 3, "cap_max": 34, "cap_phone": 22,
	"spawn_r": [62.0, 125.0], "spawn_clear": 42.0, "spawn_gap": .7,
	"wall_hit": [6.0, 11.0], "bash_wait": [.85, 1.35], "climb_after": [6.0, 14.0], "climb_chance": .55,
	## 0.87: more lying about, bigger piles, back sooner; walked over is taken (no key), within `pickup_walk` m.
	"pickup_cap_area": 4, "pickup_total": 46, "pickup_refill": 12.0, "pickup_life": 420.0, "pickup_gap": 6.0,
	"pickup_clear": 20.0, "drop_chance": .6, "drop_life": 300.0, "pickup_walk": 1.45,
	"corpse_cap": 24, "corpse_life": 160.0, "corpse_cap_phone": 14,
	## 0.86, the mess: past these counts the oldest go (each game its own: blood marks, spots, torn-off parts, gibs);
	## after each wave all of it. Items on the ground past `items_soft`: the oldest get `item_expire` s more.
	"mess_decals": 150, "mess_spots": 200, "mess_parts": 14, "mess_gibs": 30,
	"mess_phone": [70, 90, 8, 16],
	"items_soft": 24, "item_expire": 60.0,
	"repair_share": .25, "repair_wood": 1,
	"store_start": {"wood": 30, "scrap": 12, "cloth": 6, "powder": 4, "stone": 12},
	## 0.87: what each night survived puts in the Materializer at dawn: base + per night (night n).
	"dawn_reward": {"wood": [10, 4], "stone": [6, 3], "scrap": [4, 2], "cloth": [2, 1], "powder": [2, 1]},
	## 0.87: a piece taken down comes back while it is at least this whole.
	"salvage_at": .5,
}
const MATS := ["wood", "stone", "scrap", "cloth", "powder"]
const MAT_NAMES := {"wood": "Wood", "stone": "Stone", "scrap": "Scrap metal", "cloth": "Cloth", "powder": "Gunpowder", "sentry_ammo": "Sentry Gun Ammo"}
## 0.92: Sentry Gun Ammo: carried by each survivor (`sentry_ammo`, rounds, no limit), loaded into a sentry gun by hand
## (E at it); dropped by the infected now and then, in every supply drop, made at the Materializer. A gun with none
## carried is loaded from scrap and gunpowder instead (SENTRY_LOAD_COST a SENTRY_LOAD rounds).
const SENTRY_PICK := 25
const SENTRY_LOAD := 50
const SENTRY_LOAD_COST := {"scrap": 1, "powder": 1}
const SENTRY_DROP_CHANCE := .14
const SENTRY_SUPPLY := 100
## What the Materializer makes: [id, name, {material: count}, what comes out, how many].
## 0.87: cheaper all round (the owner: not too grindy), and the new walls and the floodlight.
const RECIPES := [
	["ammo", "Ammo", {"scrap": 2, "powder": 2}, "ammo", 60],
	["kit", "HP kit", {"cloth": 2}, "kit", 1],
	["wall", "Standard wall", {"wood": 3}, "wall", 2],
	["half", "Half-width wall", {"wood": 2}, "half", 2],
	["corner", "Corner piece", {"wood": 2}, "corner", 2],
	["low", "Low barricade", {"wood": 2}, "low", 2],
	["sandbag", "Sandbag wall", {"stone": 3, "cloth": 1}, "sandbag", 2],
	["slotted", "Slotted wall", {"wood": 3, "scrap": 1}, "slotted", 1],
	["palisade", "Log palisade", {"wood": 5}, "palisade", 1],
	["reinforced", "Reinforced wall", {"wood": 2, "scrap": 2}, "reinforced", 1],
	["stone", "Stone wall", {"stone": 5}, "stone", 1],
	["iron", "Iron wall", {"scrap": 14, "stone": 6}, "iron", 1],
	["gate", "Gate (left and right)", {"wood": 4, "scrap": 1}, "gate", 1],
	["floor", "Floor", {"wood": 3}, "floor", 2],
	["support", "Support", {"wood": 2}, "support", 1],
	["stairs", "Stairs", {"wood": 3}, "stairs", 2],
	["ladder", "Ladder", {"wood": 2}, "ladder", 2],
	["sentry", "Sentry gun", {"wood": 4, "scrap": 6, "powder": 2}, "sentry", 1],
	["sentry_ammo", "Sentry Gun Ammo", {"scrap": 1, "powder": 1}, "sentry_ammo", SENTRY_LOAD],
	["spikes", "Spike trap", {"wood": 4, "scrap": 1}, "spikes", 2],
	["floodlight", "Floodlight", {"scrap": 3, "wood": 2}, "floodlight", 1],
]

var forest
var structures
var cabin
var stations
var hud
var jobs
var defences
var supply
var origin := Vector3.ZERO        # the clearing's middle (the build grid's origin) on its ground
var cabin_yaw := 0.0
var phase := "day"                # day, dusk, night, dawn
var night := 0                    # the wave last started (0 before the first)
var phase_t := 0.0
var night_len := 0.0
var chest := 2000
var store := {}
var pickups := {}                 # id -> [Vector3, kind, amount, born, area]
var _pick_nodes := {}
var _pick_pool := {}
var _next_pick := 1
var _next_piece := 1
var _pulses: Array = []
var _routes: Array = []
var _spawned := 0
var _kinds: Array = []
var _kind_loads: Array = []
var _cues: Array = []             # [id, kind, at]
var _cue_id := 0
var _seen_cue := 0
var _contact := false
var _refill_wait := 3.0
var _dawn_kill: Array = []
var _field := {}
var _field_wait := 0.0
var _nav_jobs: Array = []
var _sv_ready := false
var _climb := {}                  # figure key -> [piece id, when]
var _bash_target := {}            # figure key -> piece id
var corpse_cap := 24
var _corpse_born := {}
var _env: Environment
var _sun: DirectionalLight3D
var _night_sky: Material
var _day_sky: ProceduralSkyMaterial
var _sky: Sky
var _amb := {}
var light_k := 0.0                # 0 day .. 1 night (every peer, from the phase)
var _hidden_lights: Array = []
var inf_walls := false
var _sv_t := [0, 0, 0, 0]
## The night's siege so far (the log at dawn, the Stats page): blows on walls, pieces broken, climbs over, blows on the squad.
var siege := {"wall_hits": 0, "broken": 0, "climbs": 0, "squad_hits": 0}
var stress := 0
## 0.87 (host): pieces taken down with the remove key (tests, the Stats page); kills at dusk (the dawn report's count).
var removed := 0
var _kills_at_dusk := {}
var _hurt_at_dusk := {}
var _night_began := 0.0
var _walk_wait := 0.0

# ---------------------------------------------------------------- the world (every peer, behind the loading screen)

func setup(owner_session) -> void:
	session = owner_session
	name = "Survive"
	rng.seed = int(session.run_seed) * 7919 + 101
	director = null
	keep_all = false
	corpse_cap = int(TUNE.corpse_cap_phone) if session.main.mobile else int(TUNE.corpse_cap)
	InteriorSurfaces.no_grab = []
	# 0.97: the living's hit boxes are moved only when something looks for them, here (InteriorZombie.lazy_hits).
	InteriorZombie.lazy_hits = not ("--eager-hits" in OS.get_cmdline_user_args())
	var t0 := Time.get_ticks_usec()
	_put_town_away()
	forest = ForestScript.new()
	add_child(forest)
	forest.setup(int(session.run_seed))
	forest.build_core()
	origin = forest.ORIGIN
	# The cabin in the middle of the clearing, its glass doors toward the first trail.
	cabin = (load(CABIN) if ResourceLoader.exists(CABIN) else load(CABIN_STAND_IN)).new()
	cabin.name = "Cabin"
	add_child(cabin)
	cabin_yaw = snappedf(-float(forest.approaches[0]) + PI * .5, PI * .5)
	cabin.position = origin
	cabin.rotation.y = cabin_yaw
	cabin.build()
	# (Phones: two lamps, the hall's and the porch's; the rest glow from their materials only.)
	if session.main.mobile and cabin.has_method("keep_lights"): cabin.keep_lights([0, 5])
	structures = BuildScript.new()
	add_child(structures)
	structures.setup(origin, forest)
	for b: AABB in cabin.keepout: structures.keepout.append(cabin.transform * b)
	defences = DefencesScript.new()
	add_child(defences)
	defences.setup(self)
	supply = SupplyScript.new()
	add_child(supply)
	supply.setup(self)
	stations = StationsScript.new()
	add_child(stations)
	stations.setup(self, cabin.transform * cabin.chest_spot, cabin.transform * cabin.materializer_spot)
	extras = ExtrasScript.new()
	add_child(extras)
	extras.setup(self)
	hunters = HuntersScript.new()
	add_child(hunters)
	hunters.setup(self)
	stalkers = StalkersScript.new()
	add_child(stalkers)
	stalkers.setup(self)
	forest.build_near(origin, 110.0)
	# The build area's ground read into the nav's map in the background (frames between ticks first, as the missions':
	# `idle_work`), the cabin's middle out: the squad AI's searches there were reading it as they went.
	var o: Vector3 = origin - Street.ORIGIN
	var reach: float = BuildScript.W * (BuildScript.GRID_N + 1)
	for r: float in [12.0, 24.0, 36.0, reach]:
		map_ahead(o.x - r, o.x + r, o.z - r, o.z + r, o.y)
	_warm()
	_sky_and_light()
	_ambience()
	# Where the squad begins: the living room, one spot each.
	var spots: Array = []
	for s: Vector3 in cabin.spawn_spots: spots.append(cabin.transform * s)
	var ids: Array = session.team.keys()
	ids.sort()
	for n in ids.size():
		var id: int = ids[n]
		session.team[id].pos = spots[n % spots.size()] + Vector3.UP * .1
		session.team[id].yaw = cabin_yaw + PI
	nav.space = get_world_3d().direct_space_state
	if multiplayer.is_server():
		chest = int(TUNE.chest_start)
		store = (TUNE.store_start as Dictionary).duplicate()
		for id: int in session.team: _new_member(id)
		jobs = SquadJobs.new()
		add_child(jobs)
		jobs.setup(self)
	hud = HudScript.new()
	session.main.hud.add_child(hud)
	hud.setup(self)
	session.hint_queue = []
	print("SURVIVE_READY %.1f ms (forest, cabin, stations); seed %d" % [(Time.get_ticks_usec() - t0) / 1000.0, int(session.run_seed)])

## (host) A squad member's survival things: 30 walls, nothing gathered, no vote yet, a fresh ammunition allowance.
func _new_member(id: int) -> void:
	var p: Dictionary = session.team[id]
	p.pieces = {"wall": int(TUNE.start_walls)}
	for t: String in TUNE.start_kit: p.pieces[t] = int(TUNE.start_kit[t])
	p.mats = {}
	for m in MATS: p.mats[m] = 0
	p.sentry_ammo = 0
	p.vote = false
	p.allow = [-1000.0, 0]
	if extras != null: extras.new_member(id)

## The town, its rooms and the fields are put away on every peer: hidden, processing off, their lights out. (Far
## from the forest, so their colliders never meet anyone; the scene is reloaded when the game ends.)
func _exit_tree() -> void:
	InteriorZombie.lazy_hits = false

func _put_town_away() -> void:
	var main: Node = session.main
	var spared: Array = [main.player, main.get("zombies"), main.get("grenades"), main.get("atmosphere_particles"), main.get("bodycam"), self, session]
	for child in main.get_children():
		if not child is Node3D or child in spared or child.is_ancestor_of(main.player): continue
		for l in child.find_children("*", "Light3D", true, false):
			if (l as Light3D).visible:
				(l as Light3D).visible = false
				_hidden_lights.append(l)
		(child as Node3D).visible = false
		child.process_mode = Node.PROCESS_MODE_DISABLED
		# (0.91: what sets its own mode (the hamsters, the aquarium, the clock, the street's encounters: "pausable")
		# kept running under a disabled parent: stopped too.)
		for n in child.find_children("*", "", true, false):
			if n.process_mode != Node.PROCESS_MODE_INHERIT and n.process_mode != Node.PROCESS_MODE_DISABLED: n.process_mode = Node.PROCESS_MODE_DISABLED
	var w = main.get("stream")
	if w != null and is_instance_valid(w):
		for zone in ["town", "street", "backstreets", "school", "outer", "hospital", "riproom"]: w.drop(zone)
	# The town's night and its rooms' sounds (dogs, the street, the house) stay with the town.
	for audio_name in ["NightAudio", "RoomAudio"]:
		var a: Node = main.get_node_or_null(audio_name)
		if a == null: continue
		a.process_mode = Node.PROCESS_MODE_DISABLED
		for s in a.find_children("*", "AudioStreamPlayer", true, false): (s as AudioStreamPlayer).stop()
		for s in a.find_children("*", "AudioStreamPlayer3D", true, false): (s as AudioStreamPlayer3D).stop()
	if main.get("menu_street") != null and main.menu_street != null:
		main.menu_street.visible = false

func _sky_and_light() -> void:
	_env = Environment.new()
	_day_sky = ProceduralSkyMaterial.new()
	_day_sky.sky_top_color = Color(.33, .52, .78)
	_day_sky.sky_horizon_color = Color(.7, .75, .78)
	_day_sky.ground_horizon_color = Color(.55, .58, .55)
	_day_sky.ground_bottom_color = Color(.18, .2, .16)
	_day_sky.sun_angle_max = 30.0
	_night_sky = InteriorNight.sky_material()
	_sky = Sky.new()
	_sky.sky_material = _day_sky
	_sky.radiance_size = Sky.RADIANCE_SIZE_64
	_env.background_mode = Environment.BG_SKY
	_env.sky = _sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.fog_enabled = true
	_env.fog_sky_affect = .35
	_env.glow_enabled = true
	_env.adjustment_enabled = true
	for we in session.main.find_children("*", "WorldEnvironment", true, false):
		(we as WorldEnvironment).environment = _env
	if session.main.find_children("*", "WorldEnvironment", true, false).is_empty():
		var we2 := WorldEnvironment.new()
		we2.environment = _env
		add_child(we2)
	_sun = DirectionalLight3D.new()
	_sun.name = "Survive sun"
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 55.0 if not session.main.mobile else 30.0
	_sun.shadow_bias = .05
	_sun.shadow_normal_bias = 1.1
	add_child(_sun)
	_light(0.0)

## The light at `k` (0 broad day, 1 the night): sun to moon, sky, fog and ambient between them.
func _light(k: float) -> void:
	light_k = k
	var day_rot := Vector3(deg_to_rad(-52.0), cabin_yaw + .9, 0)
	var dusk_rot := Vector3(deg_to_rad(-8.0), cabin_yaw + 1.6, 0)
	var moon_rot := Vector3(deg_to_rad(-38.0), cabin_yaw - 1.1, 0)
	if k < .5:
		var a := k * 2.0
		_sun.rotation = day_rot.lerp(dusk_rot, a)
		_sun.light_color = Color(1.0, .95, .86).lerp(Color(1.0, .55, .32), a)
		_sun.light_energy = lerpf(1.25, .35, a)
	else:
		var b := (k - .5) * 2.0
		_sun.rotation = moon_rot
		_sun.light_color = Color(1.0, .55, .32).lerp(InteriorNight.MOON_COLOR, b)
		_sun.light_energy = lerpf(.12, InteriorNight.MOON_ENERGY * .55, b)
	_sky.sky_material = _day_sky if k < .62 else _night_sky
	_day_sky.sky_top_color = Color(.33, .52, .78).lerp(Color(.12, .1, .2), clampf(k * 1.6, 0, 1))
	_day_sky.sky_horizon_color = Color(.7, .75, .78).lerp(Color(.75, .42, .26), clampf(k * 1.8, 0, 1))
	_env.background_energy_multiplier = lerpf(1.0, .6, k)
	_env.ambient_light_energy = lerpf(.95, .2, k)
	# 0.93: a little less of everything laid over the picture ("I can't even see a thing because of the bloom"): by day
	# the glow is kept to what truly blazes (the sun on the sky's edge, a muzzle) and the haze thinner; by night a
	# touch less haze and grey. `_scope_view` thins both again through a scope.
	_env.fog_density = lerpf(.0024, .02, k)
	_env.fog_light_color = Color(.68, .74, .78).lerp(Color(.035, .045, .07), k)
	_env.fog_light_energy = lerpf(1.0, .5, k)
	_env.glow_intensity = lerpf(.16, .3, k)
	_env.glow_bloom = lerpf(0.0, .012, k)
	_env.glow_hdr_threshold = lerpf(1.3, 1.0, k)
	_env.adjustment_saturation = lerpf(1.0, .86, k)
	_env.adjustment_brightness = lerpf(1.0, .96, k)
	_env.tonemap_exposure = lerpf(1.0, 1.05, k)
	if cabin != null and cabin.has_method("set_lit"): cabin.set_lit(clampf((k - .25) * 1.6, 0.0, 1.0))
	if stations != null: stations.set_night(k)

func _ambience() -> void:
	for spec in [["night", "res://assets/audio/night/cricket_field.ogg", -14.0], ["frogs", "res://assets/audio/night/frog_chorus.ogg", -20.0],
			["gecko", "res://assets/audio/night/gecko_tokay.ogg", -26.0]]:
		var a := AudioStreamPlayer.new()
		a.stream = load(spec[1])
		if a.stream is AudioStreamOggVorbis: (a.stream as AudioStreamOggVorbis).loop = true
		a.volume_db = -60.0
		a.set_meta("full", spec[2])
		a.bus = "Master"
		add_child(a)
		_amb[spec[0]] = a

# ---------------------------------------------------------------- the host's tick

func tick(delta: float) -> void:
	_tt_mark("start")
	_tick(delta)
	_tt_report()

func _tick(delta: float) -> void:
	nav.space = get_world_3d().direct_space_state
	say_time = maxf(0, say_time - delta)
	if say_time <= 0: text_line = ""
	if stage >= OVER: return
	_later_tick()
	_tt_mark("later")
	# (The read-ahead: a tick's share here only when no frame between two ticks took it.)
	if not _ahead_spans.is_empty():
		_ahead_owed += 1
		if _ahead_owed > 1:
			_ahead_owed -= 1
			premap_step(NAV_AHEAD_US)
	else: _ahead_owed = 0
	_nav_tick()
	_tt_mark("nav")
	_waypoints(delta)
	_tt_mark("waypoints")
	heal_tick(delta)
	_tt_mark("heal")
	# (0.88: Second Wind before anyone is counted out.)
	for id: int in session.team:
		if int(session.team[id].hp) <= 0: extras.on_down(id)
	var living: Array = session.team.keys().filter(func(id): return int(session.team[id].hp) > 0)
	if living.is_empty():
		print("SURVIVE_WIPED night %d" % night)
		stage = FAILED
		text_line = "Night %d. The squad was overrun." % maxi(night, 1)
		return
	for id: int in session.team:
		if not session.team[id].has("pieces"): _new_member(id)
	phase_t += delta
	extras.tick(delta)
	match phase:
		"day": _day_tick(delta, living)
		"dusk":
			if phase_t >= float(TUNE.dusk_secs): _begin_night()
		"night": _night_tick(delta, living)
		"dawn":
			_dawn_tick()
			if phase_t >= float(TUNE.dawn_secs) and _dawn_kill.is_empty():
				phase = "day"
				phase_t = 0.0
				# 0.86: after the wave, the dead are taken away (a few a tick) and every game sweeps its blood.
				_corpse_sweep = true
				for id: int in session.team: session.team[id].vote = false
	_tt_mark("phase")
	var t0 := Time.get_ticks_usec()
	_infected(delta)
	var t1 := Time.get_ticks_usec()
	_tt_mark("infected")
	_corpses_tick()
	_items_tick(delta)
	_walk_pickups(delta)
	var t2 := Time.get_ticks_usec()
	_tt_mark("corpses")
	if jobs != null: jobs.tick(delta)
	defences.tick(delta)
	supply.tick(delta)
	var t3 := Time.get_ticks_usec()
	_tt_mark("squad jobs")
	if session.timing:
		_sv_t[0] += t1 - t0
		_sv_t[1] += t2 - t1
		_sv_t[2] += t3 - t2
		_sv_t[3] += 1
		if _sv_t[3] >= 120:
			print("SURVIVE_TIMING infected %d  corpses %d  squad jobs %d  (µs per tick, %d figures, field %s)" % [_sv_t[0] / _sv_t[3], _sv_t[1] / _sv_t[3], _sv_t[2] / _sv_t[3], enemies.size(), str(structures.field_running())])
			_sv_t = [0, 0, 0, 0]

## Daylight: the pickups come back, and the night starts once every connected human has voted.
func _day_tick(delta: float, _living: Array) -> void:
	_refill_wait -= delta
	if _refill_wait <= 0.0:
		_refill_wait = float(TUNE.pickup_refill)
		_refill_pickups()
	if votes_needed() > 0 and votes_in() >= votes_needed():
		_begin_dusk()

func votes_needed() -> int:
	var n := 0
	for id: int in session.team:
		if not session.is_bot(id): n += 1
	return n

func votes_in() -> int:
	var n := 0
	for id: int in session.team:
		if not session.is_bot(id) and bool(session.team[id].get("vote", false)): n += 1
	return n

func _begin_dusk() -> void:
	phase = "dusk"
	phase_t = 0.0
	night += 1
	extras.on_dusk()
	night_len = minf(float(TUNE.night_secs) + float(TUNE.night_add) * (night - 1), float(TUNE.night_max))
	_plan_night()
	for k in siege: siege[k] = 0
	# 0.87: where everyone stood at dusk (the dawn report counts the night from here).
	_kills_at_dusk.clear()
	_hurt_at_dusk.clear()
	for id: int in session.team:
		_kills_at_dusk[id] = int(session.team[id].get("kills", 0))
		_hurt_at_dusk[id] = int(session.team[id].get("hurt", 0))
	_night_began = Time.get_ticks_msec() / 1000.0
	_cue("dusk", origin)
	print("SURVIVE_DUSK night %d (%.0f s, batch %d every %.1f s, boss wave %s)" % [night, night_len, _batch_size, _batch_every, str(boss_wave)])

## The night's plan (0.86): no set number. From the dark all round, in batches, without a stop until the timer runs out:
## how many a batch and how many on their feet at once by the night and the squad's size; the kinds by the night (the
## town's people the first two, then everything the town has); 0.92: jumpers, spitters, screamers, bloaters and a few
## armored from night three; every sixth night a boss
## wave of armored infected; a Titan every tenth night (one more each ten); Doctor Lucky every ninth.
func _plan_night() -> void:
	var players := maxi(session.team.size(), 1)
	var mul := float(session.MODES[session.mode].get("waves", 1.0))
	_batch_size = maxi(1, int(round((float(TUNE.batch_base) + float(TUNE.batch_level) * (night - 1)) * (1.0 + float(TUNE.batch_player) * (players - 1)) * mul)))
	_batch_every = maxf(float(TUNE.batch_every) - float(TUNE.batch_faster) * (night - 1), float(TUNE.batch_min))
	boss_wave = night % int(TUNE.boss_every) == 0
	if boss_wave: _batch_size = maxi(1, int(round(_batch_size * float(TUNE.boss_fodder))))
	wave_total = 0
	wave_left = 1
	_spawned = 0
	_pending = 0
	_contact = false
	_next_batch = 4.0
	_specials.clear()
	# The armored: through the boss wave, evenly, from its first minute to its last fifth.
	if boss_wave:
		var n := int(ceil((2.0 + night / float(TUNE.boss_every)) * (.6 + .4 * players)))
		for i in n: _specials.append([lerpf(20.0, night_len * .8, float(i) / maxf(n - 1, 1)), "armored"])
	if night % 10 == 0:
		for i in night / 10: _specials.append([night_len * (.22 + .5 * float(i) / maxf(night / 10, 1)), "titan"])
	if night % 9 == 0: _specials.append([night_len * .3, "lucky"])
	# 0.96: the Boss Flyer every fifth night from the fifth (one more each fifth, three at most: stalkers.gd).
	if night >= StalkersScript.B_FROM and night % StalkersScript.B_EVERY == 0:
		var nb := mini(night / StalkersScript.B_EVERY, 3)
		for i in nb: _specials.append([night_len * (.15 + .55 * float(i) / maxf(nb, 1)), "boss_flyer"])
	# 0.92: from the third night on, armored ones in every night's mix too (one more each third night).
	if not boss_wave and night >= 3:
		var a := mini(1 + (night - 3) / 3, 4)
		for i in a: _specials.append([night_len * (.25 + .5 * float(i) / maxf(a, 1)), "armored"])
	_specials.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	# The kinds and their weights.
	_kinds.clear()
	var r := RandomNumberGenerator.new()
	r.seed = int(session.run_seed) + night * 17
	for i in 6: _kinds.append([r.randi_range(0, STUDENT_FIRST - 1), 1.0])
	if night >= 3:
		for i in 2: _kinds.append([r.randi_range(STUDENT_FIRST, TEACHER_FIRST - 1), .8])
		_kinds.append([r.randi_range(TEACHER_FIRST, JANITOR_FIRST - 1), .45])
		_kinds.append([r.randi_range(JANITOR_FIRST, LAB_FIRST - 1), .35])
		_kinds.append([r.randi_range(RUNNER_FIRST, RUNNER_FIRST + 4), .3 + .04 * night])
	if night >= 4:
		for i in 2: _kinds.append([r.randi_range(LAB_FIRST, RUNNER_FIRST - 1), .5])
	if night >= 7: _kinds.append([BERSERKER, .12])
	extras.on_night_planned.call_deferred()
	_jump_share = 0.0 if night < 3 else minf(.1 + .03 * (night - 3), .35)
	_kind_loads.clear()
	var paths := {}
	for kd: Array in _kinds: paths["res://assets/characters/zombies/z_%s.glb" % INFECTED[int(kd[0])]] = true
	if _jump_share > 0.0:
		for j in 5: paths["res://assets/characters/zombies/z_%s.glb" % INFECTED[RUNNER_FIRST + j]] = true
	for s: Array in _specials:
		if str(s[1]) == "titan":
			for j in 2: paths["res://assets/characters/zombies/z_%s.glb" % INFECTED[JANITOR_FIRST + j]] = true
		elif str(s[1]) == "lucky":
			paths[LUCKY_BODY.ASSET] = true
			paths[LUCKY_BODY.CLIPS_ASSET] = true
	# 0.93: what the night's new ones wear (hunters.gd), from the second night.
	if night >= 2:
		for list: Array in HuntersScript.GEAR.values():
			for gid: String in list:
				var gf: Dictionary = InteriorGearDress.facts(gid)
				if str(gf.get("file", "")) != "": paths[str(gf.file)] = true
		var lf: Dictionary = InteriorGearDress.facts(HuntersScript.LAMP)
		if str(lf.get("file", "")) != "": paths[str(lf.file)] = true
		# 0.95: the Flyer's wings and the Hurler's stones (stalkers.gd).
		for sp: String in StalkersScript.paths(): paths[sp] = true
	if _specials.any(func(s: Array) -> bool: return str(s[1]) == "armored"):
		for id: String in Specials.ARMOR_GEAR:
			var f: Dictionary = InteriorGearDress.facts(id)
			if str(f.get("file", "")) != "": paths[str(f.file)] = true
	for path: String in paths:
		if not ResourceLoader.has_cached(path): ResourceLoader.load_threaded_request(path)
		_kind_loads.append(path)

var boss_wave := false
var _batch_size := 2
var _batch_every := 7.0
var _next_batch := 4.0
var _pending := 0
var _specials: Array = []          # [when (s into the night), "armored" / "titan" / "lucky"]
var _jump_share := 0.0

var _kind_held: Array = []
func _begin_night() -> void:
	phase = "night"
	phase_t = 0.0
	# (What was read behind the dusk is kept, held here for the night: the figures are made from it. 0.85: a model fetched
	# and not held was let go at once, and each kind's first figure read it again: ~44 ms in one tick, a kind at a time.)
	_kind_held.clear()
	for path: String in _kind_loads:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED: _kind_held.append(ResourceLoader.load_threaded_get(path))
		elif ResourceLoader.has_cached(path): _kind_held.append(load(path))
	print("SURVIVE_NIGHT %d begins (batch %d every %.1f s, cap %d, boss wave %s, specials %s)" % [night, _batch_size, _batch_every, _cap(), str(boss_wave), str(_specials.map(func(s): return s[1]))])
	if boss_wave: _cue("boss", origin)

## How many may be on their feet at once: by the night and the squad's size (the phone's own limit).
func _cap() -> int:
	var cap := mini(int(TUNE.cap_base) + int(TUNE.cap_add) * (night - 1) + int(TUNE.cap_per_player) * maxi(0, session.team.size() - 1), int(TUNE.cap_max))
	if session.main.mobile: cap = mini(cap, int(TUNE.cap_phone))
	if stress > 0: cap = maxi(cap, stress)
	return cap

func _night_tick(delta: float, living: Array) -> void:
	if phase_t >= night_len:
		_begin_dawn()
		return
	# One figure a tick at most (each is 1-2 ms to make; a batch in one tick was 3-4 ms, an armored one in its gear more).
	if not _spawn_q.is_empty():
		var job: Callable = _spawn_q.pop_front()
		if job.is_valid(): job.call()
	# The night's own: the armored, a Titan, Doctor Lucky, each at its moment (they count over the cap).
	while not _specials.is_empty() and phase_t >= float(_specials[0][0]):
		var s: Array = _specials.pop_front()
		var at := _spawn_point(rng.randf() * TAU, living)
		if not at.is_finite(): at = _spawn_point(rng.randf() * TAU, [])
		if at.is_finite():
			_pending += 1
			_spawn_q.push_front(_special_one.bind(at, str(s[1])))
	var active := 0
	for z in enemies.values():
		if not z.dead and z.hp > 0: active += 1
	_next_batch -= delta
	if _next_batch > 0.0: return
	var room := _cap() - active - _pending
	if room <= 0:
		_next_batch = .6
		return
	_next_batch = _batch_every * rng.randf_range(.8, 1.2)
	# A batch: somewhere in the dark all round (not by anyone, not by a landmark), a few metres between them; made a
	# few a tick (mission.later) so no frame carries the lot.
	var n := mini(_batch_size, room)
	var centre := _spawn_point(rng.randf() * TAU, living)
	if not centre.is_finite(): return
	for i in n:
		_pending += 1
		_spawn_q.append(_batch_one.bind(centre, i))

var _spawn_q: Array[Callable] = []
func _special_one(at: Vector3, what: String) -> void:
	_pending = maxi(_pending - 1, 0)
	if phase != "night": return
	var z = _spawn_kind(at, _special_kind(what))
	if z != null and what != "armored": _cue(what, z.position)

func _batch_one(centre: Vector3, i: int) -> void:
	_pending = maxi(_pending - 1, 0)
	if phase != "night": return
	var off := Vector3(rng.randf_range(-7.0, 7.0), 0, rng.randf_range(-7.0, 7.0)) if i > 0 else Vector3.ZERO
	var at := ground(centre + off + Vector3.UP * 1.0)
	if not at.is_finite(): at = centre
	var kind := _pick_kind()
	if _jump_share > 0.0 and rng.randf() < _jump_share:
		kind = Specials.encode(RUNNER_FIRST + rng.randi_range(0, 4), Specials.JUMPER)
	else:
		kind = extras.variant_for(kind)
		if kind < Specials.VARIANT and hunters != null: kind = hunters.variant_for(kind)
		if kind < Specials.VARIANT and stalkers != null: kind = stalkers.variant_for(kind)
	var made = _spawn_kind(at, kind)
	if made != null and extras.omen == "storm": made.speed = minf(made.speed * 1.15, 5.4)
	# 0.96: Flyers come in swarms: the rest of this one's follow it out of the same dark (stalkers.gd).
	if made != null and stalkers != null and int(made.get_meta("sv_st", 0)) == StalkersScript.FLYER: stalkers.swarm(made)

func _special_kind(what: String) -> int:
	match what:
		"armored": return Specials.encode(rng.randi_range(0, STUDENT_FIRST - 1), Specials.ARMORED)
		"titan": return Specials.encode(JANITOR_FIRST + rng.randi_range(0, 1), Specials.TITAN)
		"lucky": return LUCKY_KIND
		"boss_flyer": return Specials.encode(rng.randi_range(0, STUDENT_FIRST - 1), StalkersScript.BOSS)
	return 0

## (host) One infected of `kind` (a variant's kind included) at `at`, dressed and with the variant's health and pace.
func _spawn_kind(at: Vector3, kind: int):
	var z = spawn_exact(at, false, false, kind)
	if z == null: return null
	if kind >= Specials.VARIANT or kind == LUCKY_KIND: Specials.stats(z, kind, self, session.team.size())
	z.set_meta("route", atan2(at.z - origin.z, at.x - origin.x))
	_spawned += 1
	wave_total = _spawned
	return z

## Every peer: a figure made from its kind (Survive's variants dressed from it: specials.gd).
func make_enemy(id: int, kind: int, at: Vector3):
	var base := Specials.base_of(kind)
	var z = super.make_enemy(id, base, at)
	if z != null and (kind != base or kind == LUCKY_KIND): Specials.dress(z, kind, self)
	return z

func _pick_kind() -> int:
	if _kinds.is_empty(): return rng.randi_range(0, STUDENT_FIRST - 1)
	var total := 0.0
	for kd: Array in _kinds: total += float(kd[1])
	var roll := rng.randf() * total
	for kd: Array in _kinds:
		roll -= float(kd[1])
		if roll <= 0.0:
			var path := "res://assets/characters/zombies/z_%s.glb" % INFECTED[int(kd[0])]
			var st := ResourceLoader.load_threaded_get_status(path)
			if st == ResourceLoader.THREAD_LOAD_LOADED: _kind_held.append(ResourceLoader.load_threaded_get(path))
			if ResourceLoader.has_cached(path) or st != ResourceLoader.THREAD_LOAD_IN_PROGRESS: return int(kd[0])
	return int(_kinds[0][0])

## A spot in the dark round the clearing at bearing `a` (wandering off it a little each try): not by a landmark, not
## within reach of anyone living.
func _spawn_point(a: float, living: Array) -> Vector3:
	var span: Array = TUNE.spawn_r
	for tries in 8:
		var r := rng.randf_range(float(span[0]), float(span[1]))
		var b := a + (rng.randf_range(-.5, .5) if tries > 0 else 0.0)
		var flat := Vector2(cos(b), sin(b)) * r + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
		# (Not by a landmark: the trails end at them, inside the ring they come from, and the fallen giant's log is a
		# wall 20 m long; 0.85's stress run had infected held against it all night.)
		if forest.landmark_near(flat, 6.0): continue
		var at: Vector3 = forest.to_world(flat)
		var ok := true
		for id in living:
			if (session.team[id].pos as Vector3).distance_to(at) < float(TUNE.spawn_clear): ok = false
		if not ok: continue
		var g := ground(at + Vector3.UP * 1.0)
		if g.is_finite(): return g
	return Vector3.INF

func _begin_dawn() -> void:
	phase = "dawn"
	phase_t = 0.0
	_spawn_q.clear()
	_pending = 0
	wave_left = 0
	_dawn_kill.clear()
	for k in enemies.keys():
		var z = enemies[k]
		if not z.dead and z.hp > 0: _dawn_kill.append(k)
	_cue("dawn", origin)
	# 0.94: the night survived, for everyone's account.
	session.credit_all({"night": 1})
	if hunters != null: hunters.surface_all()
	extras.on_dawn()
	print("SURVIVE_DAWN night %d survived, %d left fall; siege %s" % [night, _dawn_kill.size(), str(siege)])
	_dawn_report()
	for id: int in session.team:
		var p: Dictionary = session.team[id]
		p.vote = false

## 0.87 (host): the night survived, told to everyone (hud.gd's report): the squad's kills and hurt this night, what was
## broken, and what the night left in the Materializer (`dawn_reward`, by the night: less to gather by day).
func _dawn_report() -> void:
	var reward := {}
	for m: String in TUNE.dawn_reward:
		var r: Array = TUNE.dawn_reward[m]
		reward[m] = int(r[0]) + int(r[1]) * night
		store[m] = int(store.get(m, 0)) + int(reward[m])
	var rows: Array = []
	var best := -1
	var best_k := -1
	var ids: Array = session.team.keys()
	ids.sort()
	for id: int in ids:
		var q: Dictionary = session.team[id]
		var k := int(q.get("kills", 0)) - int(_kills_at_dusk.get(id, 0))
		var h := int(q.get("hurt", 0)) - int(_hurt_at_dusk.get(id, 0))
		rows.append([session.display_name(id), k, h, session.is_bot(id)])
		if k > best_k:
			best_k = k
			best = rows.size() - 1
	var data := {"night": night, "secs": int(night_len), "rows": rows, "best": best if best_k > 0 else -1, "broken": int(siege.broken),
		"hits": int(siege.wall_hits), "reward": reward, "boss": boss_wave}
	print("SURVIVE_REPORT %s" % JSON.stringify(data))
	sv_report.rpc(data)

@rpc("authority", "call_local", "reliable")
func sv_report(data: Dictionary) -> void:
	if hud != null: hud.show_report(data)

## Dawn: what is left of the wave falls where it stands, two a tick (not all in one frame).
func _dawn_tick() -> void:
	for n in 2:
		if _dawn_kill.is_empty(): return
		var k = _dawn_kill.pop_back()
		var z = enemies.get(k)
		if z == null or z.dead: continue
		z.hp = 0
		session.fallen.rpc(k, z.position, int(z.get_meta("net_kind", z.get_meta("kind"))), z.rotation.y, Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 40.0, "chest")

# ---------------------------------------------------------------- the infected (host)

var _zt: Array = []
func _infected(delta: float) -> void:
	underfoot.clear()
	for c in corpses:
		if is_instance_valid(c): underfoot.append(c.where())
	_crowd_fill()
	_tt_mark("crowd")
	# The way in (build.gd): a search a slice a tick, started again 0.6 s after the last finished.
	_field_wait -= delta
	if structures.field_running(): structures.field_step()
	elif _field_wait <= 0.0 and not enemies.is_empty():
		_field_wait = .6
		var targets: Array = []
		for id: int in session.team:
			if int(session.team[id].hp) > 0: targets.append(session.team[id].pos)
		structures.field_start(targets)
		structures.field_step()
	_tt_mark("field")
	lured = 0
	var keys := enemies.keys()
	var frame := Engine.get_physics_frames()
	for j in keys.size():
		# (0.95: one taken away earlier this tick, by a blast or a kill in another's turn, is skipped.)
		var z = enemies.get(keys[j])
		if z == null or not is_instance_valid(z) or z.hp <= 0 or z.dead: continue
		var tp := Time.get_ticks_usec() if tick_profile else 0
		var id := nearest(z.position)
		if not id: continue
		var target: Vector3 = session.team[id].pos
		var d: float = z.position.distance_to(target)
		if d < 40.0 and not _contact and phase == "night":
			_contact = true
			_cue("contact", z.position)
		# 0.88: those left sleeping by a cache wake when someone comes close, is heard to fire, or they are hit.
		if z.asleep:
			if d < 12.0 or z.hit_sum > 0.0 or (d < 38.0 and absi(Time.get_ticks_msec() - int(session.team[id].shot_at)) < 400): z.asleep = false
			else:
				z.velocity = Vector3.ZERO
				z.pose("idle_hurt")
				continue
		if d < 7.0: threat = 3.0
		# Never lost under the ground or far out of the forest.
		if z.position.y < origin.y - 6.0 or Vector2(z.position.x - origin.x, z.position.z - origin.z).length() > forest.BOUND_R + 10.0:
			var back: Vector3 = _spawn_point(float(z.get_meta("route", 0.0)), [])
			if back.is_finite():
				z.position = back
				z.path.clear()
			continue
		if tick_profile: tp = _tt_part("i: nearest", tp)
		# 0.95: a Flyer's flight, a Shade out of the light, a Hurler's throw (stalkers.gd).
		var own: bool = stalkers != null and stalkers.tick(z, target, d, id, delta, j == frame % maxi(keys.size(), 1))
		if tick_profile: tp = _tt_part("i: stalkers", tp)
		if own: continue
		# 0.86: a jumper or Doctor Lucky in the air: the arc to where it was going, a blow where it lands.
		if z.has_meta("leap"):
			_leap_tick(z, delta)
			continue
		if (z.has_meta("sv_jump") or z.has_meta("sv_lucky")) and _leap_ready(z, target, d, delta): continue
		if tick_profile: tp = _tt_part("i: leap", tp)
		# 0.93: up a wall, under it, a charge, after the machines (hunters.gd).
		own = hunters != null and hunters.tick(z, target, d, id, delta, j == frame % maxi(keys.size(), 1))
		if tick_profile: tp = _tt_part("i: hunters", tp)
		if own: continue
		# 0.88: the Spitter's, the Screamer's and the Bloater's own ways.
		own = extras.special_tick(z, target, d, id, delta)
		if tick_profile: tp = _tt_part("i: extras", tp)
		if own: continue
		# 0.86: a sentry gun or a spike trap in its way (or within a step of it): torn at first.
		own = _defence_in_way(z, target, d, delta)
		if tick_profile: tp = _tt_part("i: defence", tp)
		if own: continue
		# (One way-search a tick, in turn, as the missions do: each gets one every so many ticks.)
		var can_search: bool = j == frame % maxi(keys.size(), 1)
		var aim := target
		var strike := true
		var c: Vector2i = structures.cell_of(z.position)
		var tc: Vector2i = structures.cell_of(target)
		var elevated: bool = target.y > origin.y + 1.6
		# 0.92: drawn by a floodlight (its light first, then the lamp), until they have a survivor's scent.
		own = _lure_tick(z, c, d, delta, can_search)
		if tick_profile: tp = _tt_part("i: lure", tp)
		if own: continue
		# Out in the forest with the squad in the build area: to the nearest edge of the area first, where the way in
		# takes over (a search for someone behind walls finds no way and was 15-30 ms of one tick).
		if not structures.in_grid(c) and structures.in_grid(tc) and not structures.field_ready.is_empty():
			aim = _area_edge(z.position)
			strike = false
		# Out in the forest and pressed against something with no way found (a log, rocks): along it, a few metres at a
		# time to one side (the other after three tries), until the way on is open.
		if not structures.in_grid(c) and z.stalled > 2.0 and z.vault_time < 0 and z.stun <= 0.0:
			var tries := int(z.get_meta("side_tries", 0)) + 1
			z.set_meta("side_tries", tries)
			var to_aim := Vector3(aim.x - z.position.x, 0, aim.z - z.position.z).normalized()
			var flip := 1.0 if (int(z.key) + tries / 3) % 2 == 0 else -1.0
			z.path = PackedVector3Array([z.position + to_aim.cross(Vector3.UP) * flip * 6.0 - to_aim * .8])
			z.nav_wait = 2.5
			z.stalled = 0.0
		# In the build area (and the squad within reach of its walls): along the way in, breaking what is in it.
		if structures.in_grid(c) and not structures.field_ready.is_empty() and (c != tc or elevated):
			# (The next cell is the one whose cost plus the step into it is least: a wall's price counts.)
			var here: float = structures.field_at(c)
			var best := c
			var best_v := INF
			for dd: Vector2i in BuildScript.STAIR_DIR:
				var n: Vector2i = c + dd
				var v: float = structures.field_at(n) + 1.0 + structures.edge_cost_cached(c, n)
				if v < best_v:
					best_v = v
					best = n
			if best_v > here + .01: best = c
			if best != c:
				var wall: int = structures.blocker(c, best)
				if wall >= 0 and structures.edge_cost_cached(c, best) >= 4.0:
					if _at_wall(z, wall, delta): continue
					aim = structures.strike_spot(wall, z.position)
					strike = false
				elif d > 4.0:
					aim = structures.cell_centre(best.x, best.y, 0)
					strike = false
			elif elevated and z.position.distance_to(Vector3(target.x, z.position.y, target.z)) < 4.5:
				# Under someone up on a platform: tear down what holds it up.
				var hold := _holding_up(tc)
				if hold >= 0:
					if _at_piece(z, hold, delta): continue
					aim = structures.strike_spot(hold, z.position)
					strike = false
		# 0.92: pressed against something built inside the area and getting nowhere: at it until it gives (the way in
		# goes through the walls; nothing stops them for long).
		if structures.in_grid(c) and z.vault_time < 0 and d > 2.6:
			if z.stalled > 1.2 and not z.has_meta("stuck_on"):
				var sw := _stuck_piece(z, c, aim)
				if sw >= 0: z.set_meta("stuck_on", sw)
			if z.has_meta("stuck_on"):
				if _at_wall(z, int(z.get_meta("stuck_on")), delta): continue
				z.remove_meta("stuck_on")
		elif z.has_meta("stuck_on"): z.remove_meta("stuck_on")
		if tick_profile: tp = _tt_part("i: way in", tp)
		var tz := Time.get_ticks_usec() if tick_trace else 0
		var struck: bool = berserk.tick(z, delta, aim, target, id, can_search, underfoot) if z.has_meta("bz") and berserk != null else z.chase(delta, aim, nav, can_search, underfoot, strike and aim == target)
		if tick_trace: _zt.append([Time.get_ticks_usec() - tz, z, can_search, strike])
		if struck: _hit_player(z, id)
	if tick_profile: _tt_parts_done(["i: nearest", "i: stalkers", "i: leap", "i: hunters", "i: extras", "i: defence", "i: lure", "i: way in"])
	if tick_trace:
		var sum := 0
		for r: Array in _zt: sum += int(r[0])
		if tick_profile:
			# (0.94: of the infected's part, how much is their own chase: the walk, the slide, the way-search.)
			var e: Array = tick_sums.get("infected: chase", [0.0, 0])
			e[0] += sum / 1000.0
			e[1] += 1
			tick_sums["infected: chase"] = e
		if sum > 6000:
			_zt.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
			var rows := []
			for r: Array in _zt.slice(0, 6):
				var q = r[1]
				rows.append([r[0], str((q.position - origin).snapped(Vector3.ONE * .1)), "st%.2f" % q.stalled, "p%d" % q.path.size(), "sc%d" % q.get_slide_collision_count(), "nw%.2f" % q.nav_wait, "srch" if r[2] else "", "stun" if q.stun > 0 else "", "sw" if q.swing != "" else "", "%.1f" % Vector2(q.position.x - origin.x, q.position.z - origin.z).length()])
			print("SURVIVE_ZTRACE %d us over %d | %s" % [sum, _zt.size(), JSON.stringify(rows)])
		_zt.clear()

const PICK_WARM := {"wood": 26, "stone": 12, "scrap": 6, "cloth": 4, "powder": 3, "sentry_ammo": 2}
const PICK_NEW := 3

## Behind the loading screen: what the first fight would otherwise read or make in a tick (0.85, measured: the first
## blood burst 13 ms, each blood sound's first play 1-5 ms, the first pickup of each kind dropped 9 ms).
func _warm() -> void:
	if session.main.mobile or "--warm-view" in OS.get_cmdline_user_args(): _warm_f = 0
	var blood = session.blood()
	if blood != null and blood.has_method("warm"): blood.warm(origin + Vector3.DOWN * 60.0)
	# 0.97: the stalkers' sounds as samples (a swarm's wingbeats decoded nothing mid-fight).
	StalkersScript.warm_sounds()
	# 0.98: the crowd's baked clips and its material (scripts/crowd/), before the first of the night is drawn from them.
	CrowdBodyS.warm(self, "res://assets/characters/zombies/z_%s.glb" % INFECTED[1])
	# (0.91: about as many of each as the field lays at its start, `PICK_WARM`: the field's 46 laid in the first frames
	# made 36 in one, 9 ms.)
	for kind: String in MATS + ["sentry_ammo"]:
		if not _pick_pool.has(kind): _pick_pool[kind] = []
		for i in int(PICK_WARM.get(kind, 2)):
			var n: Node3D = stations.pickup_model(kind)
			add_child(n)
			n.visible = false
			_pick_pool[kind].append(n)

## Phones (every game, the first frames, behind the loading screen while it holds): one infected wounded, its muzzle
## light, its fall and a cut drawn once by a camera of its own 200 m under the clearing, then all of it gone. A phone's
## renderer readies each material the first time it draws it: 0.85's phone run had 40-280 ms frames the first time
## the squad fired, the first wound and the first cut. Silent (the sound is off for those frames).
var _warm_f := -1
var _warm_root: Node3D
var _warm_cam: Camera3D
var _warm_prev: Camera3D
var _warm_fig
var _warm_drop: Node3D
var _warm_mute := false
func _warm_view() -> void:
	var blood = session.blood()
	var base: Vector3 = origin + Vector3.DOWN * 200.0
	match _warm_f:
		0:
			_warm_root = Node3D.new()
			_warm_root.name = "Warm view"
			add_child(_warm_root)
			var floor_body := StaticBody3D.new()
			floor_body.collision_layer = 2
			floor_body.collision_mask = 0
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(10, .2, 10)
			shape.shape = box
			floor_body.add_child(shape)
			_warm_root.add_child(floor_body)
			floor_body.global_position = base + Vector3.DOWN * .1
			_warm_prev = get_viewport().get_camera_3d()
			_warm_cam = Camera3D.new()
			_warm_cam.fov = 70.0
			_warm_root.add_child(_warm_cam)
			_warm_cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -.35), base + Vector3(0, 1.7, 0))
			_warm_cam.make_current()
			_warm_mute = AudioServer.is_bus_mute(0)
			AudioServer.set_bus_mute(0, true)
			_warm_fig = Figure.new()
			_warm_root.add_child(_warm_fig)
			_warm_fig.key = -77
			_warm_fig.session = session
			_warm_fig.setup("res://assets/characters/zombies/z_%s.glb" % INFECTED[0], base + Vector3(0, .05, -2.6), "", true)
			# 0.86: an armored one's gear and a supply crate with its flare and smoke, drawn once too.
			_warm_fig.apply_gear(Specials.ARMOR_GEAR, false)
			# 0.98: two drawn from the baked clips beside it (scripts/crowd/): the crowd's look, normal-mapped and plain,
			# readied here, not on the first of them the night sends.
			for k in 2:
				var c = Figure.new()
				_warm_root.add_child(c)
				c.key = -80 - k
				c.session = session
				c.setup("res://assets/characters/zombies/z_%s.glb" % INFECTED[1 + k], base + Vector3(-1.1 + k * 2.2, .05, -3.0), "", true)
			if supply != null: _warm_drop = supply.warm_at(base + Vector3(1.6, 0, -4.0))
			# 0.87: every built piece's look (the new walls' stuff, the stair parts, the lamp's lens), the build
			# preview's two looks and a floodlight's beam, in a row behind them.
			# 0.92: their worn and broken looks too (a row further back each: the infected now wear walls down every
			# night, and a broken piece falls in its broken look), and the debris a broken piece throws.
			var n := 0
			var per := {}
			for k: String in structures.meshes:
				var st_i := int(k.get_slice("|", 1))
				var m_i: int = per.get(st_i, 0)
				per[st_i] = m_i + 1
				var mi := MeshInstance3D.new()
				mi.mesh = structures.meshes[k]
				_warm_root.add_child(mi)
				mi.global_position = base + Vector3(-6.0 + (m_i % 8) * 1.6, -.5 + (m_i / 8) * 1.2, -9.0 - 4.0 * st_i)
				mi.scale = Vector3.ONE * .45
				n += 1
			if structures.fx != null: structures.fx.warm(base + Vector3(1.2, .3, -3.6))
			for g: Material in [structures.ghost_ok, structures.ghost_bad]:
				var gi := MeshInstance3D.new()
				gi.mesh = structures.meshes.get("wall|0")
				gi.material_override = g
				_warm_root.add_child(gi)
				gi.global_position = base + Vector3(-1.0 + n * .01, 0, -5.0)
				gi.scale = Vector3.ONE * .4
			if defences != null: _warm_root.add_child(defences.warm_beam(base + Vector3(2.5, 1.5, -6.0)))
			# 0.93: the new ones' iron, mud, webbing, steel and lamp, and the gear they wear.
			if hunters != null: hunters.warm(_warm_root, base + Vector3(-2.4, .4, -3.2))
			if stalkers != null: stalkers.warm(_warm_root, base + Vector3(-4.6, .4, -3.2))
			# 0.91: the forest's own looks (each tree and plant as the chunks draw them, a MultiMesh of one, and the
			# ground), lit by the blast's flash next frame: on a phone the first grenade in the trees was 50-150 ms.
			if forest != null:
				var t := 0
				for m: String in forest.meshes:
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.mesh = forest.meshes[m]
					mm.instance_count = 1
					mm.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * .12), Vector3.ZERO))
					var mmi := MultiMeshInstance3D.new()
					mmi.multimesh = mm
					_warm_root.add_child(mmi)
					mmi.global_position = base + Vector3(-3.0 + (t % 7) * 1.0, (t / 7) * .9, -6.0)
					t += 1
				if forest.ground_mat != null:
					var g := MeshInstance3D.new()
					var plane := PlaneMesh.new()
					plane.size = Vector2(4, 2)
					g.mesh = plane
					g.material_override = forest.ground_mat
					_warm_root.add_child(g)
					g.global_position = base + Vector3(0, .02, -4.5)
			# 0.91: and all of it under a torch's beam and a muzzle's flash (no shadow, as theirs): a phone readies each
			# look again for each kind of light that first falls on it, in the frame it does.
			var spot := SpotLight3D.new()
			spot.spot_range = 18.0
			spot.spot_angle = 40.0
			spot.light_energy = 3.0
			spot.distance_fade_enabled = true
			spot.distance_fade_begin = 30.0
			spot.distance_fade_length = 10.0
			_warm_root.add_child(spot)
			spot.global_transform = Transform3D(Basis(Vector3.RIGHT, -.3), base + Vector3(0, 1.6, .5))
			var omni := OmniLight3D.new()
			omni.omni_range = 12.0
			omni.light_energy = 2.0
			omni.shadow_enabled = false
			_warm_root.add_child(omni)
			omni.global_position = base + Vector3(0, 1.4, -3.0)
			# 0.91 (PvP): a fighter as the sides are drawn (a survivor in the side's bands).
			if get("pvp") == true:
				var f = Figure.new()
				_warm_root.add_child(f)
				f.key = -78
				f.session = session
				f.setup(Figure.asset_for("Alex", "tactical"), base + Vector3(-1.2, .05, -3.0), "Alex")
				f.arm(-78)
				f.wear_band(session.SIDE_COLOURS[1])
				for side in 2:
					var drop_box: Node3D = call("box_node", side)
					_warm_root.add_child(drop_box)
					drop_box.global_position = base + Vector3(1.6 + side * .8, 0, -3.2)
		1:
			# 0.91: a grenade's blast (its fire and smoke, its sparks and soot, its flash on everything here, its scorch).
			var nades := get_tree().get_first_node_in_group("grenades")
			if nades != null and nades.has_method("_visuals"): nades.call("_visuals", base + Vector3(.8, .05, -4.0))
			if blood != null and is_instance_valid(_warm_fig):
				var chest := (_warm_fig.bodies as Dictionary).get("chest") as Node3D
				var at: Vector3 = chest.global_position if chest != null else base + Vector3(0, 1.3, -2.6)
				blood.wound(_warm_fig, chest, at, Vector3(0, -.3, -1).normalized(), 60.0, false)
				blood.wound(_warm_fig, chest, at + Vector3(.1, .3, 0), Vector3(0, -.2, -1).normalized(), 90.0, true)
			if is_instance_valid(_warm_fig): _warm_fig.fire_flash(true)
		2:
			if is_instance_valid(_warm_fig):
				_warm_fig.go_limp(Vector3(0, 0, -30), "chest")
				_warm_fig.cut("upper_arm.L", Vector3(-1, 0, -.5).normalized(), 120.0, true)
				_warm_fig.cut("head", Vector3(0, .2, -1).normalized(), 140.0, true)
		7:
			if is_instance_valid(_warm_fig): _warm_fig.queue_free()
			if blood != null: blood.clear()
			if _warm_prev != null and is_instance_valid(_warm_prev): _warm_prev.make_current()
			_warm_root.queue_free()
			if _warm_drop != null and is_instance_valid(_warm_drop): _warm_drop.queue_free()
			for sc in get_tree().get_nodes_in_group("grenade_scorch"):
				if (sc as Node3D).global_position.distance_to(base) < 30.0: sc.queue_free()
			AudioServer.set_bus_mute(0, _warm_mute)
			_warm_f = -2
			print("SURVIVE_WARM_VIEW done")
			return
	_warm_f += 1

## The nearest point a cell inside the build area's edge (on the ground) from `at`, outside it.
func _area_edge(at: Vector3) -> Vector3:
	var w: float = BuildScript.W
	var lo := -float(BuildScript.GRID_N) * w + w * .5
	var hi := float(BuildScript.GRID_N + 1) * w - w * .5
	var x := origin.x + clampf(at.x - origin.x, lo, hi)
	var zz := origin.z + clampf(at.z - origin.z, lo, hi)
	return Vector3(x, forest.height_at(Vector3(x, 0, zz)) if forest != null else at.y, zz)

## 0.92 (host): what an infected in cell `c` is pressed against, toward `aim` (-1: nothing built within a step).
func _stuck_piece(z, c: Vector2i, aim: Vector3) -> int:
	var to := Vector2(aim.x - z.position.x, aim.z - z.position.z).normalized()
	var best := -1
	var best_v := 1.7
	for dd: Vector2i in BuildScript.STAIR_DIR:
		var w: int = structures.blocker(c, c + dd)
		if w < 0: continue
		var sp: Vector3 = structures.strike_spot(w, z.position)
		var off := Vector2(sp.x - z.position.x, sp.z - z.position.z)
		var v := off.length() - .6 * maxf(off.normalized().dot(to), 0.0)
		if v < best_v:
			best_v = v
			best = w
	return best

## 0.92 (host, at night): a burning floodlight draws the infected that have no survivor's scent yet (LURE_SHARE of
## them): first to where its light falls, then to the lamp itself, through whatever stands in the way, and they tear
## it down. One that is hit, or comes within AGGRO_R of a survivor, goes for them from then on (as they all do once
## the lamp is out). True while it drove `z` this tick.
const LURE_R := 60.0
const LURE_SHARE := .75
const AGGRO_R := 10.0
const POOL_REACHED := 3.5
const POOL_TIME := 14.0
var lured := 0                     # (tests, the Stats page) infected drawn by a lamp this tick
func _lure_tick(z, c: Vector2i, d: float, delta: float, can_search: bool) -> bool:
	if phase != "night" or defences == null or defences.lamps.is_empty(): return false
	if z.has_meta("aggro") or z.has_meta("sv_titan") or z.has_meta("sv_lucky") or z.has_meta("bz"): return false
	if z.hit_sum > 0.0 or d < AGGRO_R:
		z.set_meta("aggro", true)
		z.remove_meta("lure")
		return false
	if not z.has_meta("moth"): z.set_meta("moth", rng.randf() < LURE_SHARE)
	if not bool(z.get_meta("moth")): return false
	var lure: Array = z.get_meta("lure", [])
	var now := Time.get_ticks_msec() / 1000.0
	if lure.is_empty() or not defences.lamp_on(int(lure[0])) or Engine.get_physics_frames() % 90 == int(z.key) % 90:
		var found: Array = defences.lure_near(z.position, LURE_R)
		if found.is_empty():
			z.remove_meta("lure")
			return false
		if lure.is_empty() or int(lure[0]) != int(found[0]): lure = [int(found[0]), found[1], found[2], 0, now]
		z.set_meta("lure", lure)
	var lamp := int(lure[0])
	var pool: Vector3 = lure[1]
	var aim := pool
	if int(lure[3]) == 0:
		# To the light on the ground first.
		if Vector2(pool.x - z.position.x, pool.z - z.position.z).length() < POOL_REACHED or now - float(lure[4]) > POOL_TIME:
			lure[3] = 1
	if int(lure[3]) == 1:
		# Then the lamp: at it, or at what is between them and it.
		if _at_piece(z, lamp, delta):
			lured += 1
			return true
		var lc: Vector2i = structures.cell_of(lure[2])
		aim = structures.strike_spot(lamp, z.position)
		if structures.in_grid(c) and c != lc:
			var step := Vector2i(signi(lc.x - c.x), 0) if absi(lc.x - c.x) >= absi(lc.y - c.y) else Vector2i(0, signi(lc.y - c.y))
			var wall: int = structures.blocker(c, c + step)
			if wall >= 0 and structures.edge_cost_cached(c, c + step) >= 4.0:
				if _at_wall(z, wall, delta):
					lured += 1
					return true
				aim = structures.strike_spot(wall, z.position)
			elif Vector2(aim.x - z.position.x, aim.z - z.position.z).length() > 4.0:
				aim = structures.cell_centre(c.x + step.x, c.y + step.y, 0)
	lured += 1
	z.chase(delta, aim, nav, can_search, underfoot, false)
	return true

## The piece under an elevated cell to break: its support, its stairs, a ladder, else a wall below it.
func _holding_up(c: Vector2i) -> int:
	for key in ["v%d,%d,0" % [c.x, c.y]]:
		if structures.occ.has(key): return int(structures.occ[key])
	for axis in 2:
		for k in 2:
			var ii := c.x + (k if axis == 1 else 0)
			var jj := c.y + (k if axis == 0 else 0)
			for h in 2:
				var key2 := "e%d,%d,%d,0,%d" % [axis, ii, jj, h]
				if structures.occ.has(key2): return int(structures.occ[key2])
	return -1

## 0.86 (host): a jumper (or Doctor Lucky) close enough, with a clear line to them, springs at its survivor. True when
## it has left the ground.
func _leap_ready(z, target: Vector3, d: float, delta: float) -> bool:
	var wait := float(z.get_meta("leap_wait", 1.5)) - delta
	z.set_meta("leap_wait", wait)
	if wait > 0.0 or z.stun > 0.0 or z.vault_time >= 0 or z.swing != "": return false
	var lucky: bool = z.has_meta("sv_lucky")
	var far := 15.0 if lucky else 9.0
	if d < 3.2 or d > far or absf(target.y - z.position.y) > 1.6: return false
	var space := get_world_3d().direct_space_state
	for h in [.9, 1.9]:
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(z.position + Vector3.UP * h, target + Vector3.UP * h, 2)).is_empty():
			z.set_meta("leap_wait", .4)
			return false
	var flat := Vector3(target.x - z.position.x, 0, target.z - z.position.z)
	var to: Vector3 = target - flat.normalized() * .8
	var land := ground(to + Vector3.UP * 1.0)
	if not land.is_finite(): return false
	var dist: float = z.position.distance_to(land)
	z.set_meta("leap", [z.position, land, clampf(dist / (13.0 if lucky else 10.0), .45, 1.1), 1.4 + dist * .12, 0.0])
	z.set_meta("leap_wait", rng.randf_range(2.2, 3.6) if lucky else rng.randf_range(3.0, 5.0))
	z.velocity = Vector3.ZERO
	z.path.clear()
	z.rotation.y = atan2(-flat.x, -flat.z)
	z.sound(InteriorZombie._stream("scream_%d" % (1 + rng.randi() % 3)), 0.0 if lucky else -3.0)
	return true

func _leap_tick(z, delta: float) -> void:
	var l: Array = z.get_meta("leap")
	l[4] = float(l[4]) + delta
	var k := clampf(float(l[4]) / float(l[2]), 0.0, 1.0)
	z.position = (l[0] as Vector3).lerp(l[1], k) + Vector3.UP * (float(l[3]) * 4.0 * k * (1.0 - k))
	z.pose("launch")
	if k < 1.0: return
	z.remove_meta("leap")
	z.velocity = Vector3.ZERO
	z.stun = .5
	z.stun_clip = "getup" if z.has_meta("sv_lucky") else "stagger_small"
	var hurt := 28 if z.has_meta("sv_lucky") else 14
	for id: int in session.team:
		var p: Dictionary = session.team[id]
		if int(p.hp) <= 0: continue
		var to: Vector3 = p.pos - z.position
		if Vector2(to.x, to.z).length() < 1.7 and absf(to.y) < 1.6: _hurt(id, hurt, z.position)
	z.sound(load("res://assets/audio/zombies/thud_%d.ogg" % (1 + rng.randi() % 3)), -2.0)

## (host) `id` takes `hurt` from something at `from` (armour counts; the squad's usual hurt).
func _hurt(id: int, hurt: int, from: Vector3) -> void:
	if harmless or session.harmless:
		blocked_hits += 1
		return
	hurt = mini(extras.guard(id, armored(session.team[id], hurt)) if extras != null else armored(session.team[id], hurt), int(session.team[id].hp))
	session.team[id].hp -= hurt
	session.team[id].hurt += hurt
	siege.squad_hits += 1
	pressure += .35
	session.hurt(id, hurt, from)

## 0.86: a sentry gun within a step and its survivor not within reach: torn at as it passes. True while it is at it.
func _defence_in_way(z, _target: Vector3, d: float, delta: float) -> bool:
	if d < 3.0 or defences == null or defences.guns.is_empty(): return false
	var sid: int = int(z.get_meta("at_sentry", -1))
	if sid < 0 or not structures.pieces.has(sid):
		if Engine.get_physics_frames() % 10 != int(z.key) % 10: return false
		sid = defences.sentry_near(z.position, 1.55 + (z.reach if z.has_meta("sv_titan") else 0.0))
		if sid < 0:
			z.remove_meta("at_sentry")
			return false
		z.set_meta("at_sentry", sid)
	if not _at_piece(z, sid, delta):
		z.remove_meta("at_sentry")
		return false
	return true

@rpc("authority", "call_local", "unreliable")
func sv_sentry_shot(id: int, at: Vector3) -> void:
	if defences != null: defences.shot(id, at)

@rpc("authority", "call_local", "unreliable")
func sv_sentry_aim(id: int, at: Vector3) -> void:
	if defences != null: defences.aimed(id, at)

## At a wall in the way: hammering it, and over the top of a lone one after a while. True while it is at it.
func _at_wall(z, wall: int, delta: float) -> bool:
	# 0.93: the climber goes up it and the burrower under it (hunters.gd).
	if hunters != null and hunters.at_wall(z, wall, delta): return true
	if _climb.has(z.key) and int(_climb[z.key][0]) == wall and z.vault_time >= 0: return false
	return _at_piece(z, wall, delta)

func _at_piece(z, id: int, delta: float) -> bool:
	if not structures.pieces.has(id): return false
	var p: Dictionary = structures.pieces[id]
	var spot: Vector3 = structures.strike_spot(id, z.position)
	var off := Vector2(z.position.x - spot.x, z.position.z - spot.z).length()
	if off > (z.reach + .3 if z.has_meta("sv_titan") else 1.25) and str(p.t) != "sentry": return false
	var mid: Vector3 = structures.transform_of(p).origin
	z.rotation.y = lerp_angle(z.rotation.y, atan2(-(mid.x - z.position.x), -(mid.z - z.position.z)), 1.0 - exp(-8.0 * delta))
	z.velocity = Vector3.ZERO
	z.bash_wait -= delta
	z.pose("wall_impact" if z.bash_wait > .55 else "dual_heavy")
	threat = 3.0
	# A lone wall: some go over it instead (players can too; two stacked stop both).
	if structures.climbable(id):
		if not _climb.has(z.key) or int(_climb[z.key][0]) != id:
			var after: Array = TUNE.climb_after
			# (0.86: a jumper or Doctor Lucky goes straight over; the Titan never climbs: it breaks through.)
			var quick: bool = z.has_meta("sv_jump") or z.has_meta("sv_lucky")
			_climb[z.key] = [id, Time.get_ticks_msec() / 1000.0 + (rng.randf_range(.2, .6) if quick else rng.randf_range(float(after[0]), float(after[1]))), (quick or rng.randf() < float(TUNE.climb_chance)) and not z.has_meta("sv_titan")]
		var plan: Array = _climb[z.key]
		if int(plan[0]) == id and bool(plan[2]) and Time.get_ticks_msec() / 1000.0 > float(plan[1]):
			var face: Vector3 = structures.transform_of(p).basis.z
			var side := 1.0 if (z.position - mid).dot(face) >= 0.0 else -1.0
			z.vault_from = z.position
			z.vault_to = Vector3(mid.x, origin.y, mid.z) - face * side * .9
			z.vault_top = mid.y + BuildScript.H
			z.vault_dur = rng.randf_range(.7, .95) if (z.has_meta("sv_jump") or z.has_meta("sv_lucky")) else rng.randf_range(1.9, 2.6)
			z.vault_time = 0.0
			plan[2] = false
			siege.climbs += 1
			return true
	if z.bash_wait > 0.0: return true
	var waits: Array = TUNE.bash_wait
	z.bash_wait = rng.randf_range(float(waits[0]), float(waits[1]))
	var hits: Array = TUNE.wall_hit
	var dmg := rng.randf_range(float(hits[0]), float(hits[1]))
	var kind := int(z.get_meta("kind", 0))
	if z.has_meta("sv_titan"):
		dmg *= 9.0
		_sound_all("titan_smash", z.position)
	elif z.has_meta("sv_lucky"): dmg *= 2.2
	elif z.has_meta("sv_armor"): dmg *= 1.4
	elif kind == BERSERKER: dmg *= 3.0
	elif kind >= JANITOR_FIRST and kind < LAB_FIRST: dmg *= 1.6
	elif kind >= RUNNER_FIRST: dmg *= .6
	if z.has_meta("sv_hunt"): dmg *= HuntersScript.blow_mul(z, str(p.t))
	damage_piece(id, dmg, z.position, true)
	siege.wall_hits += 1
	extras.wall_struck(id, z)
	return true

func _hit_player(z, id: int) -> void:
	if harmless or session.harmless:
		blocked_hits += 1
		return
	if z.position.distance_to(session.team[id].pos) > z.reach + .45: return
	var hurt := mini(maxi(3, 9 - 3 * int(z.arms_lost)), int(session.team[id].hp))
	var kind := int(z.get_meta("kind", -1))
	# 0.86: the wave's own.
	if z.has_meta("sv_titan"):
		_hurt(id, Specials.TITAN_HIT, z.position)
		_sound_all("titan_smash", session.team[id].pos)
		return
	if z.has_meta("sv_lucky"):
		_hurt(id, 26, z.position)
		return
	if z.has_meta("sv_armor"): hurt = mini(12, int(session.team[id].hp))
	# 0.95: the Shade's claws, the Hurler's fists (stalkers.gd).
	elif z.has_meta("sv_shade"): hurt = mini(StalkersScript.S_HIT, int(session.team[id].hp))
	elif z.has_meta("sv_hurl"): hurt = mini(13, int(session.team[id].hp))
	elif kind >= RUNNER_FIRST and kind < RUNNER_FIRST + 5:
		hurt = mini(3, int(session.team[id].hp))
		z.attack_wait = 1.6
	hurt = extras.guard(id, armored(session.team[id], hurt))
	session.team[id].hp -= hurt
	session.team[id].hurt += hurt
	siege.squad_hits += 1
	pressure += .35
	session.hurt(id, hurt, z.position)

## (host) A piece takes `dmg`: its look changes at two thirds and one third; at nothing it breaks, and whatever it held
## up falls with it.
## 0.92: `from` where the blow came from (its jolt, what flies off, where it falls; INF: wear, nothing shown);
## `infected` an infected's doing (its blows, acid, a bloater): an iron wall takes none of it, it only rings.
func damage_piece(id: int, dmg: float, from := Vector3.INF, infected := false) -> void:
	var p: Dictionary = structures.pieces.get(id, {})
	if p.is_empty(): return
	var held: bool = infected and structures.immune(id)
	if from.is_finite(): sv_piece_hit.rpc(id, from, clampf(dmg / 8.0, .6, 3.0), held)
	if held: return
	var was: int = structures._state(p)
	var hp := float(p.hp) - dmg
	if hp <= 0.0:
		_break([id], true, from)
		return
	# (Here too: the host's own picture of it changes with its damage.)
	structures.set_hp(id, hp)
	if structures._state(p) != was: sv_piece_hp.rpc(id, hp)

func _break(ids: Array, breach: bool, from := Vector3.INF) -> void:
	var gone: Array = ids.duplicate()
	var at := Vector3.INF
	for id in ids:
		if structures.pieces.has(id):
			var p: Dictionary = structures.pieces[id]
			if int(p.l) == 0 and bool(BuildScript.PIECES[p.t].tall): at = structures.transform_of(p).origin
	# What it held up goes too (one check is enough to find all of it: lowest first). 0.92: each seen falling.
	for id in ids:
		_fall_fx(id, from, 0)
		structures.remove_piece(id)
	var more: Array = structures.unsupported()
	while not more.is_empty():
		for id in more:
			gone.append(id)
			_fall_fx(id, Vector3.INF, 0)
			structures.remove_piece(id)
		more = structures.unsupported()
	siege.broken += gone.size()
	# (Removed here already on the host: the rpc removes them on the others.)
	sv_piece_remove.rpc(gone, at if breach else Vector3.INF, 0, from)
	if breach and at.is_finite() and phase == "night": _cue("breach", at)

# ---------------------------------------------------------------- the host's housekeeping

## The nav's map forgets where walls went up or came down, a few boxes a tick (merged when they overlap).
func _nav_tick() -> void:
	while not structures.changed_boxes.is_empty():
		var b: AABB = structures.changed_boxes.pop_back()
		var merged := false
		for n in _nav_jobs.size():
			if (_nav_jobs[n] as AABB).grow(1.0).intersects(b):
				_nav_jobs[n] = (_nav_jobs[n] as AABB).merge(b)
				merged = true
				break
		if not merged: _nav_jobs.append(b)
		_field_wait = minf(_field_wait, .1)
	var t0 := Time.get_ticks_usec()
	while not _nav_jobs.is_empty() and Time.get_ticks_usec() - t0 < 600:
		nav.forget_box(_nav_jobs.pop_back())

func _waypoints(delta: float) -> void:
	if nav.waypoints == null: nav.waypoints = InteriorWaypoints.new(nav)
	_way_wait -= delta
	if _way_wait <= 0.0:
		_way_wait = .5
		var at: Array = []
		for id: int in session.team:
			if int(session.team[id].hp) > 0: at.append(session.team[id].pos)
		nav.waypoints.seed_around(at)
	if Engine.get_physics_frames() % 2 == 0:
		_grow_owed += 1
		if _grow_owed > 1:
			_grow_owed -= 1
			nav.waypoints.grow(600)

## The dead: kept as ragdolls up to corpse_cap and for corpse_life seconds; past either, the oldest the squad is not
## looking at go first, one a tick. (Their loot is a pickup of its own: it stays.)
func _corpses_tick() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _corpse_sweep:
		for n in 3:
			if corpses.is_empty():
				_corpse_sweep = false
				break
			var c = corpses.pop_front()
			if is_instance_valid(c):
				_corpse_born.erase(c.get_instance_id())
				sv_corpse_gone.rpc(c.key)
				c.queue_free()
		return
	for c in corpses:
		if is_instance_valid(c) and not _corpse_born.has(c.get_instance_id()): _corpse_born[c.get_instance_id()] = now
	if corpses.is_empty(): return
	var over := corpses.size() > corpse_cap
	var oldest = corpses[0]
	var old_t := float(_corpse_born.get(oldest.get_instance_id(), now)) if is_instance_valid(oldest) else 0.0
	if not over and now - old_t < float(TUNE.corpse_life): return
	var pick := -1
	for n in mini(corpses.size(), 6):
		var c = corpses[n]
		if not is_instance_valid(c):
			pick = n
			break
		if not _seen(c.where()):
			pick = n
			break
	if pick < 0: pick = 0
	var gone = corpses[pick]
	corpses.remove_at(pick)
	if is_instance_valid(gone):
		_corpse_born.erase(gone.get_instance_id())
		sv_corpse_gone.rpc(gone.key)
		gone.queue_free()

func _seen(at: Vector3) -> bool:
	for id: int in session.team:
		var p: Dictionary = session.team[id]
		var to := at - (p.pos as Vector3)
		if to.length() < 12.0: return true
		var look := Vector3(-sin(float(p.yaw)), 0, -cos(float(p.yaw)))
		if to.length() < 45.0 and look.dot(to.normalized()) > .5: return true
	return false

@rpc("authority", "call_remote", "reliable")
func sv_corpse_gone(key: int) -> void:
	for n in range(corpses.size() - 1, -1, -1):
		var c = corpses[n]
		if not is_instance_valid(c) or c.key == key:
			corpses.remove_at(n)
			if is_instance_valid(c): c.queue_free()

# ---------------------------------------------------------------- pickups (host spawns, every peer draws)

func _refill_pickups() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	# Stale ones (nobody near) go back to the pool.
	for k in pickups.keys():
		var pk: Array = pickups[k]
		if now - float(pk[3]) > float(TUNE.pickup_life) and not _near_squad(pk[0], 20.0): pickups.erase(k)
	if pickups.size() >= int(TUNE.pickup_total): return
	var per_area := {}
	for k in pickups: per_area[int(pickups[k][4])] = int(per_area.get(int(pickups[k][4]), 0)) + 1
	var spots: Array = forest.pickup_spots
	if spots.is_empty(): return
	var tries := 18
	while tries > 0 and pickups.size() < int(TUNE.pickup_total):
		tries -= 1
		var s: Array = spots[rng.randi() % spots.size()]
		var area := int(s[1])
		if area < 0 or int(per_area.get(area, 0)) >= int(TUNE.pickup_cap_area): continue
		var at: Vector3 = s[0]
		if _near_squad(at, float(TUNE.pickup_clear)): continue
		var close := false
		for k in pickups:
			if (pickups[k][0] as Vector3).distance_to(at) < float(TUNE.pickup_gap): close = true
		if close: continue
		var g := ground(at + Vector3.UP * 1.2)
		if not g.is_finite() or not _clear_ground(g): continue
		var kind := _pickup_kind(str(s[2]))
		var amount: int = {"wood": rng.randi_range(5, 8), "stone": rng.randi_range(3, 6), "scrap": rng.randi_range(2, 4), "cloth": rng.randi_range(2, 3), "powder": rng.randi_range(2, 3)}[kind]
		pickups[_next_pick] = [g, kind, amount, now, area]
		_next_pick += 1
		per_area[area] = int(per_area.get(area, 0)) + 1

func _pickup_kind(hint: String) -> String:
	var r := rng.randf()
	match hint:
		"landmark": return "scrap" if r < .3 else ("stone" if r < .6 else ("cloth" if r < .8 else "powder"))
		"log": return "wood"
	return "wood" if r < .55 else ("stone" if r < .75 else ("scrap" if r < .87 else ("cloth" if r < .95 else "powder")))

func _near_squad(at: Vector3, r: float) -> bool:
	for id: int in session.team:
		if (session.team[id].pos as Vector3).distance_to(at) < r: return true
	return false

## Somewhere a body can stand and reach: level enough and nothing solid in the way.
func _clear_ground(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = .45
	q.shape = s
	q.collision_mask = 2
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * .75)
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

## A kill (host): now and then something worth taking where it fell (scrap, cloth, gunpowder). 0.96: `at` is where the
## body was (a Flyer's high in the air, a climber's up a wall): what it drops falls from there to the first thing under
## it a survivor can stand on (`rest_spot`), drawn falling on every game (`pick_fall`). Until 0.96 it was laid at most
## 2 m under that: a Flyer shot down left its loot hanging in the air where it died.
func _loot(at: Vector3, sure := false) -> void:
	if not sure and rng.randf() > float(TUNE.drop_chance): return
	var r := rng.randf()
	var kind := "powder" if r < .4 else ("scrap" if r < .7 else ("cloth" if r < .85 else "stone"))
	# 0.92: now and then a belt for the sentry guns.
	var amount := rng.randi_range(2, 3)
	if rng.randf() < SENTRY_DROP_CHANCE:
		kind = "sentry_ammo"
		amount = SENTRY_PICK
	var g := rest_spot(at)
	var now := Time.get_ticks_msec() / 1000.0
	pickups[_next_pick] = [g, kind, amount, now - float(TUNE.pickup_life) + float(TUNE.drop_life), -2]
	if at.y - g.y > PICK_FALL_MIN: pick_fall[_next_pick] = [at, now]
	_next_pick += 1

## (host) Where a dead one's loot is let go: the middle of its body (a Flyer's is its own `f_pivot` over its feet).
func loot_from(enemy) -> Vector3:
	return (enemy.position as Vector3) + Vector3.UP * float(enemy.get_meta("f_pivot", .8))

## 0.96: where something let go at `from` comes to rest: straight down onto the first surface a survivor can stand on
## (the ground, a floor or stairs the squad built, the cabin's floors and deck, a log or a low rock); off a wall's top,
## a sentry, a tree, a boulder or a steep roof it goes over the side and on down. Never left in the air.
func rest_spot(from: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var p := from
	for n in 8:
		var low: float = forest.height_at(p) - 2.0
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, maxf(p.y + .3, low + 2.5), p.z), Vector3(p.x, low, p.z), 2))
		if hit.is_empty(): break
		var at: Vector3 = hit.position
		# (And room to take it: not inside a trunk the ray began in, or up against a post.)
		if _rests_on(hit) and _room_at(at): return at + Vector3.UP * .03
		# Off it: the way it slopes, else out from where it was let go, a little further each time.
		var out := Vector3((hit.normal as Vector3).x, 0, (hit.normal as Vector3).z)
		if out.length() < .2: out = Vector3(at.x - from.x, 0, at.z - from.z)
		if out.length() < .05: out = Vector3(cos(n * 2.4), 0, sin(n * 2.4))
		p = Vector3(at.x, at.y + .05, at.z) + out.normalized() * (.6 + .5 * n)
	return forest.ground(p) + Vector3.UP * .03

var _room_q: PhysicsShapeQueryParameters3D
func _room_at(at: Vector3) -> bool:
	if _room_q == null:
		_room_q = PhysicsShapeQueryParameters3D.new()
		var s := SphereShape3D.new()
		s.radius = .25
		_room_q.shape = s
		_room_q.collision_mask = 2
	_room_q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * .65)
	return get_world_3d().direct_space_state.intersect_shape(_room_q, 1).is_empty()

func _rests_on(hit: Dictionary) -> bool:
	if (hit.normal as Vector3).y < .65: return false
	var col := hit.collider as Node
	if col == null or col.has_meta("unseen"): return false
	if col.has_meta("piece"):
		var pid := int(col.get_meta("piece"))
		return structures.pieces.has(pid) and str(structures.pieces[pid].t) in ["floor", "stairs"]
	if cabin != null and col == cabin.get("_solid"): return true
	# (The ground, or what lies low on it; not the top of a trunk or a boulder.)
	return (hit.position as Vector3).y - forest.height_at(hit.position) < .9

## 0.96 (every game): loot falling from where it was let go. [from, the host's time it was let go]
var pick_fall := {}
const PICK_FALL_MIN := 1.1
## How long a thing let go `h` metres up takes to land.
func fall_secs(h: float) -> float: return sqrt(2.0 * maxf(h, 0.0) / 9.8)

## (every game, each frame) The ones on their way down: from where they were let go to where they lie, spinning.
var _fall_landed := {}
func _draw_falls() -> void:
	if pick_fall.is_empty():
		_fall_landed.clear()
		return
	var now := host_time()
	for k in pick_fall:
		if not _pick_nodes.has(k) or not pickups.has(k): continue
		var n: Node3D = _pick_nodes[k]
		var from: Vector3 = pick_fall[k][0]
		var to: Vector3 = pickups[k][0]
		var secs := fall_secs(from.y - to.y)
		var t := clampf(now - float(pick_fall[k][1]), 0.0, secs)
		if t < secs:
			var f := t / maxf(secs, .001)
			n.global_position = Vector3(lerpf(from.x, to.x, f), from.y - .5 * 9.8 * t * t, lerpf(from.z, to.z, f))
			n.rotation = Vector3(t * 5.0, float(k % 13) * .48 + t * 3.0, t * 4.0)
		elif not _fall_landed.has(k):
			_fall_landed[k] = true
			n.global_position = to
			n.rotation = Vector3(0, float(k % 13) * .48, 0)
			var fx := InteriorGunFx.of(session.main)
			if fx != null and session.main.player.global_position.distance_to(to) < 45.0:
				fx.impact(to + Vector3.UP * .03, Vector3.UP, "dirt", .55, true)
				fx.sound("hit_dirt_%d" % (1 + randi() % 4), to, -6.0, 4.0, 40.0, randf_range(.8, .95))

## (host, once a second) Those landed a while ago are no longer sent.
func _falls_tick(now: float) -> void:
	for k in pick_fall.keys():
		if not pickups.has(k) or now - float(pick_fall[k][1]) > 5.0: pick_fall.erase(k)
	for k in _fall_landed.keys():
		if not pick_fall.has(k): _fall_landed.erase(k)

## (host) Still on its way down: not to be walked over yet.
func _falling(k) -> bool:
	if not pick_fall.has(k) or not pickups.has(k): return false
	var from: Vector3 = pick_fall[k][0]
	return Time.get_ticks_msec() / 1000.0 - float(pick_fall[k][1]) < fall_secs(from.y - (pickups[k][0] as Vector3).y)

# ---------------------------------------------------------------- 0.88: what lies on the ground

## (A weapon put down or swapped, an item out of the bag: until 0.88 the host had them on the ground in this mode and
## nobody could see or take them.)
func drop_prompt(k: int) -> String:
	if not drops.has(k): return ""
	var e := HudScript.key("hold")
	var kind := str(drops[k][1])
	if kind.begins_with("weapon:"):
		var am: Array = drops[k][2] if (drops[k] as Array).size() > 2 and drops[k][2] is Array else [0, false, 0]
		return "%s  •  Take %s (%d rounds)" % [e, InteriorArsenal.display_name(kind.trim_prefix("weapon:")), int(am[0]) + (1 if bool(am[1]) else 0) + int(am[2])]
	if kind == "grenade": return "%s  •  Take frag grenade" % e
	if kind.begins_with("healthkit"): return "%s  •  Take %s" % [e, str(InteriorArsenal.KIT_NAMES[drop_size(kind)]).to_lower()]
	if kind.begins_with("gear:") or kind.begins_with("attach:"):
		var item := InteriorItems.from_drop(kind)
		if item.is_empty(): return ""
		var r := "  (%s)" % InteriorItems.RARITY_NAMES[int(item.r)] if InteriorItems.is_gear(item) and int(item.r) > 0 else ""
		return "%s  •  Take %s%s" % [e, InteriorItems.name_of(item), r]
	return "%s  •  Take ammo (%s box)" % [e, drop_size(kind)]

func take_drop(id: int, k: int) -> void:
	if not drops.has(k) or not session.team.has(id): return
	var p: Dictionary = session.team[id]
	if (p.pos as Vector3).distance_to(drops[k][0]) > 2.7: return
	var kind := str(drops[k][1])
	if kind.begins_with("healthkit"):
		if int(p.kits) >= MAX_KITS:
			session.personal(id, "You can't carry more than %d HP kits" % MAX_KITS)
			return
		add_kit(p, drop_size(kind))
		session.personal(id, "%s (%d)" % [InteriorArsenal.KIT_NAMES[drop_size(kind)], int(p.kits)])
	elif kind.begins_with("weapon:"):
		if session.is_bot(id): return
		var am: Array = drops[k][2] if (drops[k] as Array).size() > 2 and drops[k][2] is Array else [0, false, 0]
		drops.erase(k)
		session.give_weapon(id, kind.trim_prefix("weapon:"), am)
		return
	elif kind.begins_with("gear:") or kind.begins_with("attach:"):
		if session.is_bot(id): return
		if bool(p.get("bag_full", false)):
			session.personal(id, "Your bag is full (%d)." % InteriorItems.BAG_SIZE)
			return
		session.give_item(id, kind)
	elif kind == "grenade": session.reward(id, "grenade")
	else: session.reward(id, "ammo:" + drop_size(kind))
	drops.erase(k)

## (0.91: matched against what is drawn only when the list has changed or some are still to be laid: every drop's kind
## compared every frame was a tenth of a millisecond.)
## 0.91: what is taken up is kept, hidden (a few of each kind), and laid again for the next drop of that kind: a weapon's
## or a piece of gear's model made anew was 1-3 ms in the frame it fell, and a fight drops the same few again and again.
var _drops_seen := 0
var _drops_owed := true
var _drop_pool := {}
const DROP_POOL := 6
func draw_drops() -> void:
	var h := drops.hash()
	if h == _drops_seen and not _drops_owed: return
	_drops_seen = h
	_drops_owed = false
	for k in drop_nodes.keys():
		if not drops.has(k) or str(drops[k][1]) != str((drop_nodes[k] as Node).get_meta("kind", "")):
			_keep_drop(drop_nodes[k])
			drop_nodes.erase(k)
	var made := 0
	for k in drops:
		if drop_nodes.has(k): continue
		var kind := str(drops[k][1])
		var at: Vector3 = drops[k][0]
		var spare: Array = _drop_pool.get(kind, [])
		var again: Node3D = null
		while again == null and not spare.is_empty():
			var c = spare.pop_back()
			if is_instance_valid(c) and not (c as Node).is_queued_for_deletion(): again = c
		if again != null:
			again.position = at
			if kind.begins_with("weapon:"): again.rotation.y = float(k % 17) * .37 if (drops[k] as Array).size() < 4 else 0.0
			elif kind.begins_with("gear:") or kind.begins_with("attach:"): again.rotation.y = float(k % 17) * .37
			else: again.rotation.y = float(k % 13) * .48
			again.visible = true
			drop_nodes[k] = again
			continue
		# (A few a frame: a weapon's model laid down is a millisecond or two.)
		if made >= 2:
			_drops_owed = true
			break
		made += 1
		var n: Node3D
		if kind.begins_with("weapon:"):
			n = _lay_weapon(kind.trim_prefix("weapon:"), at, float(k % 17) * .37 if (drops[k] as Array).size() < 4 else 0.0)
			Shine.apply(n)
		elif kind.begins_with("gear:") or kind.begins_with("attach:"):
			n = LOOT_VIEW.lay(self, InteriorItems.from_drop(kind), at, float(k % 17) * .37)
			Shine.apply(n)
		else:
			n = Node3D.new()
			add_child(n)
			n.position = at
			n.rotation.y = float(k % 13) * .48
			var kit := InteriorBoxKit.new()
			var mark := InteriorBoxKit.new()
			var grow: float = {"small": .7, "medium": 1.0, "large": 1.35}.get(drop_size(kind), 1.0)
			var med := kind.begins_with("healthkit")
			if kind == "grenade":
				for x in [-.05, .05]:
					kit.box(Vector3(.06, .08, .06), Transform3D(Basis(Vector3.UP, x * 9.0), Vector3(x, .045, 0)))
					mark.box(Vector3(.025, .03, .025), Transform3D(Basis.IDENTITY, Vector3(x, .1, 0)))
			else:
				kit.box(Vector3(.31, .17, .22) * grow, Transform3D(Basis.IDENTITY, Vector3(0, .085 * grow, 0)))
				if med:
					mark.box(Vector3(.15, .012, .046) * grow, Transform3D(Basis.IDENTITY, Vector3(0, .172 * grow, 0)))
					mark.box(Vector3(.046, .013, .15) * grow, Transform3D(Basis.IDENTITY, Vector3(0, .172 * grow, 0)))
				else: mark.box(Vector3(.12, .012, .08) * grow, Transform3D(Basis.IDENTITY, Vector3(0, .173 * grow, 0)))
			for pair in [[kit, Color(.86, .84, .72) if med else (Color(.3, .34, .18) if kind != "grenade" else Color(.22, .27, .15))], [mark, Color(.7, .2, .16) if med else Color(.76, .7, .36)]]:
				var mi := MeshInstance3D.new()
				mi.mesh = (pair[0] as InteriorBoxKit).commit()
				var m := StandardMaterial3D.new()
				m.albedo_color = pair[1]
				m.roughness = .8
				mi.material_override = m
				n.add_child(mi)
			Shine.apply(n)
		n.set_meta("kind", kind)
		drop_nodes[k] = n

func _keep_drop(n: Node3D) -> void:
	if not is_instance_valid(n): return
	var kind := str(n.get_meta("kind", ""))
	var spare: Array = _drop_pool.get_or_add(kind, [])
	if kind == "" or spare.size() >= DROP_POOL or n.is_queued_for_deletion():
		n.queue_free()
		return
	n.visible = false
	spare.append(n)

# ---------------------------------------------------------------- damage (host): as the missions', the loot is the mode's

func damage(id: int, victim: int, bone: String, point: Vector3, dir: Vector3, dealt: float, knock: float, tear := -1.0) -> void:
	if stage >= OVER or not enemies.has(victim) or not session.team.has(id): return
	var enemy = enemies[victim]
	var p: Dictionary = session.team[id]
	dir = dir.normalized() if dir.length() > .001 else Vector3.FORWARD
	# 0.93: under the ground (a burrower): nothing reaches it.
	if enemy.has_meta("sv_under"): return
	# 0.93: an iron helmet: a round to the head rings off it and does nothing more (hunters.gd).
	if enemy.has_meta("sv_iron") and bone == "head" and enemy.hp > 0:
		enemy.knock_back(dir, knock * .3)
		threat = 3.0
		if hunters != null: hunters.hx.rpc("ring", point, dir, victim, id)
		return
	dealt = extras.dealt(id, bone, dealt)
	if stalkers != null: dealt = stalkers.dealt(enemy, dealt)
	# 0.86: the armored one's gear takes most of a round and nothing under it comes off; the Titan and Doctor Lucky
	# hardly flinch and lose nothing while they stand.
	var boss: bool = enemy.has_meta("sv_boss")
	var guard := 1.0
	if enemy.has_meta("sv_armor") and enemy.hp > 0:
		guard = float(Specials.ARMOUR.get(bone, 1.0))
		dealt *= guard
		if guard < 1.0:
			tear = 0.0
			_sound_all("armor", point)
	enemy.knock_back(dir, knock * (.1 if boss else (.45 if guard < 1.0 or enemy.has_meta("sv_charge") else 1.0)))
	threat = 3.0
	if enemy.hp <= 0: return
	enemy.hp -= dealt
	p.hits += 1
	session.struck.rpc(victim, bone, point, dir, dealt, knock * (.2 if boss else 1.0), id)
	var torn := {"cut": "", "burst": false, "chunk": ""}
	if not boss or enemy.hp <= 0: torn = _tally(enemy, bone, tear if tear >= 0.0 else dealt * .5)
	var off: String = torn.cut
	if off == "head" or off == "chest" or off == "hips" or off == "spine" or off.begins_with("thigh") or off.begins_with("shin"):
		enemy.hp = 0
	if enemy.hp > 0:
		extras.after_hit(id, enemy, bone)
		_send_tear(enemy, torn, dir, knock)
		return
	p.kills += 1
	extras.killed(id, enemy, bone)
	if not enemies.has(victim): return
	var from := loot_from(enemy)
	_loot(from)
	# (The wave's own leave more where they fall.)
	var extra := 5 if enemy.has_meta("sv_titan") else (4 if enemy.has_meta("sv_lucky") or enemy.has_meta("sv_bflyer") else (2 if enemy.has_meta("sv_armor") else 0))
	for n in extra: _loot(from + Vector3(rng.randf_range(-2.5, 2.5), 0, rng.randf_range(-2.5, 2.5)), true)
	if boss: session.give_item(id, InteriorItems.random_drop(rng, 1))
	if boss: _cue("felled", enemy.position)
	_finish(id, victim, bone, dir)
	_send_tear(enemy, torn, dir, knock)
	_climb.erase(victim)

## (0.86) The Titan's body is not cut up (drawn four times the size its parts would be made at).
func tear(fig, bone: String, way: Vector3, knock: float, amount: float) -> void:
	if fig != null and is_instance_valid(fig) and fig.has_meta("sv_titan"): return
	# (0.96: nor the Boss Flyer, drawn twice the size its parts would be made at.)
	if fig != null and is_instance_valid(fig) and fig.has_meta("sv_bflyer"): return
	# (0.93: nor the head inside an iron helmet.)
	if fig != null and is_instance_valid(fig) and fig.has_meta("sv_iron") and bone == "head": return
	super.tear(fig, bone, way, knock, amount)

func boom(at: Vector3) -> void:
	# A frag next to the squad's own walls splinters them.
	for id in structures.pieces.keys():
		var p: Dictionary = structures.pieces[id]
		var d: float = structures.transform_of(p).origin.distance_to(at)
		if d < 4.0: damage_piece(id, 90.0 * (1.0 - d / 4.0), at)

## 0.96 (host, session.gd): a round's line as it is fired (anyone's, the squad AI's): the Boss Flyer sees it coming.
func shot_line(_id: int, from: Vector3, dir: Vector3) -> void:
	if stalkers != null: stalkers.shot_line(from, dir)

func quiet() -> bool: return false

func objective() -> String: return ""

# ---------------------------------------------------------------- building (host decides)

## (host) `id` wants piece `p` placed. Returns "" or why not. The cost comes out of their pieces.
func try_place(id: int, p: Dictionary) -> String:
	if not session.team.has(id) or int(session.team[id].hp) <= 0: return "Down"
	var clean := {"t": str(p.get("t", "")), "i": int(p.get("i", 0)), "j": int(p.get("j", 0)), "l": int(p.get("l", 0)), "r": int(p.get("r", 0))}
	if not BuildScript.PIECES.has(clean.t): return "Unknown piece"
	# 0.87: stairs and ladders a level or more (`h`); an extension of one (`ext`).
	if clean.t in ["stairs", "ladder"]: clean.h = clampi(int(p.get("h", 1)), 1, BuildScript.MAX_LEVEL + 1)
	if p.has("ext"): clean.ext = int(p.ext)
	# 0.93: a floodlight turned from a wall to where its beam has room (build.gd `lamp_facing`).
	if clean.t == "floodlight": clean.r = structures.lamp_facing(clean)
	var stock := stock_of(id, clean.t)
	var bodies: Array = []
	for other: int in session.team: bodies.append(session.team[other].pos)
	for z in enemies.values():
		if not z.dead: bodies.append(z.position)
	var why: String = structures.why_not(clean, stock, session.team[id].pos, bodies)
	if why != "": return why
	# 0.92: the squad AI never build on, under or right by what a player has built.
	if session.is_bot(id) and by_player_build(clean): return "Too close to a player's building"
	var cost: int = structures.cost_of(clean)
	var swap: int = structures.replace_target(clean)
	var hp: float = float(BuildScript.PIECES[clean.t].hp) * BuildScript.levels_of(clean) * (extras.piece_mul(id) if extras != null else 1.0)
	if extras != null: extras.built(id)
	if not inf_walls:
		var have: Dictionary = session.team[id].pieces
		have[clean.t] = int(have.get(clean.t, 0)) - cost
	clean.o = id
	clean.open = false
	if swap >= 0:
		var old: Dictionary = structures.pieces[swap]
		if clean.has("ext"):
			# A taller flight or ladder: the old one's wear carries on, the new levels whole.
			hp = float(old.hp) + float(BuildScript.PIECES[clean.t].hp) * cost
			clean.o = int(old.get("o", id))
		else:
			# Another kind of wall on its edge: the one that stood there goes back to the builder (whole enough).
			_refund(id, [old])
		structures.remove_piece(swap)
		sv_piece_remove.rpc([swap], Vector3.INF, 3)
	clean.erase("ext")
	clean.hp = hp
	var made := {"built": 1}
	if session.team.has(id): session.team[id]["built"] = int(session.team[id].get("built", 0)) + 1
	var extra := str({"sentry": "x.sentry", "floodlight": "x.flood", "spikes": "x.trap"}.get(str(clean.t), ""))
	if extra != "": made[extra] = 1
	session.credit(id, made)
	var pid := _next_piece
	_next_piece += 1
	sv_piece_add.rpc(pid, clean)
	return ""

## 0.92: piece `p` (not yet built) would stand on, under or within BOT_KEEP_OFF metres of a piece a player built.
const BOT_KEEP_OFF := 5.0
func by_player_build(p: Dictionary) -> bool:
	var at: Vector3 = structures.transform_of(p).origin
	for pid in structures.pieces:
		var q: Dictionary = structures.pieces[pid]
		if int(q.get("o", 0)) <= 0: continue
		var qa: Vector3 = structures.transform_of(q).origin
		if Vector2(qa.x - at.x, qa.z - at.z).length() < BOT_KEEP_OFF: return true
	return false

## 0.87 (host): pieces taken down by `id` go back into their pieces while they are whole enough (`salvage_at`): a stair
## or ladder a piece a level, a gate its section. Returns how many came back.
func _refund(id: int, taken: Array) -> int:
	if not session.team.has(id): return 0
	var have: Dictionary = session.team[id].pieces
	var back := 0
	for q: Dictionary in taken:
		if float(q.hp) < structures.max_hp_of(q) * float(TUNE.salvage_at): continue
		var n := BuildScript.levels_of(q)
		have[str(q.t)] = int(have.get(str(q.t), 0)) + n
		back += n
	return back

## 0.87 (host): `by` takes piece `pid` down (build mode: hold the remove key on it). It and whatever it held up come
## down; each goes back into `by`'s pieces when whole enough. Returns what to tell them.
func try_remove(by: int, pid: int) -> String:
	if not session.team.has(by) or int(session.team[by].hp) <= 0: return ""
	var p: Dictionary = structures.pieces.get(pid, {})
	if p.is_empty(): return ""
	var box_at: Vector3 = structures.transform_of(p).origin
	var me: Vector3 = session.team[by].pos
	if Vector2(box_at.x - me.x, box_at.z - me.z).length() > BuildScript.REACH + 1.5: return "Too far"
	var taken: Array = [p.duplicate()]
	var gone: Array = [pid]
	_fall_fx(pid, Vector3.INF, 2)
	structures.remove_piece(pid)
	var more: Array = structures.unsupported()
	while not more.is_empty():
		for m in more:
			taken.append((structures.pieces[m] as Dictionary).duplicate())
			gone.append(m)
			_fall_fx(m, Vector3.INF, 2)
			structures.remove_piece(m)
		more = structures.unsupported()
	sv_piece_remove.rpc(gone, Vector3.INF, 2)
	var back := _refund(by, taken)
	removed += gone.size()
	var name := str(BuildScript.PIECES[p.t].name)
	print("SURVIVE_REMOVED %s took down %s (+%d with it), %d back" % [session.display_name(by), name, gone.size() - 1, back])
	if back == 0: return "Taken down: %s  •  too damaged to keep" % name
	if gone.size() > 1: return "Taken down: %s and %d it held up  •  %d back in your pieces" % [name, gone.size() - 1, back]
	return "Taken down: %s  •  back in your pieces" % name

@rpc("any_peer", "reliable")
func sv_remove(pid: int) -> void:
	if not multiplayer.is_server(): return
	var by := multiplayer.get_remote_sender_id()
	var said := try_remove(by, pid)
	if said != "": session.personal(by, said)

func stock_of(id: int, t: String) -> int:
	if inf_walls: return -1
	if not session.team.has(id): return 0
	return int((session.team[id].get("pieces", {}) as Dictionary).get(t, 0))

@rpc("any_peer", "reliable")
func sv_place(p: Dictionary) -> void:
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	var why := try_place(id, p)
	if why != "":
		print("SURVIVE_REFUSED %s %s: %s" % [session.display_name(id), str(p), why])
		sv_refused.rpc_id(id, why)

@rpc("authority", "reliable")
func sv_refused(why: String) -> void:
	if hud != null: hud.refused(why)

@rpc("authority", "call_local", "reliable")
func sv_piece_add(pid: int, p: Dictionary) -> void:
	structures.add_piece(pid, p)
	_next_piece = maxi(_next_piece, pid + 1)
	if structures.fx != null: structures.fx.pop(pid)
	if hud != null: hud.piece_added(pid, p)

## `how`: 0 broken (it falls; the first ones away from `from`), 2 taken down (a puff of dust), 3 replaced (nothing).
@rpc("authority", "call_remote", "reliable")
func sv_piece_remove(ids: Array, breach_at: Vector3, how := 0, from := Vector3.INF) -> void:
	for n in ids.size():
		var id := int(ids[n])
		_fall_fx(id, from if n == 0 else Vector3.INF, how)
		structures.remove_piece(id)
	if breach_at.is_finite() and hud != null: hud.broke(breach_at)

## 0.92 (every game): piece `id` (still in) seen going: falling (`how` 0), taken down (2), or not at all (3).
func _fall_fx(id: int, from: Vector3, how: int) -> void:
	if how == 3 or structures.fx == null or not structures.pieces.has(id): return
	structures.fx.fall(id, (structures.pieces[id] as Dictionary).duplicate(), from, how == 2)

## 0.92: a blow on piece `id` from `from` (`force` about 1 an infected's), seen and heard on every peer; `held` an iron
## wall the infected cannot break.
@rpc("authority", "call_local", "unreliable")
func sv_piece_hit(id: int, from: Vector3, force: float, held: bool) -> void:
	if structures.fx != null and structures.pieces.has(id): structures.fx.hit(id, structures.strike_spot(id, from) + Vector3.UP * randf_range(.9, 1.5), from, force, held)

@rpc("authority", "call_remote", "reliable")
func sv_piece_hp(id: int, hp: float) -> void:
	structures.set_hp(id, hp)

@rpc("authority", "call_local", "reliable")
func sv_gate(id: int, open: bool) -> void:
	if multiplayer.is_server(): print("SURVIVE_GATE %d %s" % [id, "open" if open else "shut"])
	structures.set_open(id, open)
	if hud != null: hud.gate_moved(id, open)

## (host) everything built so far, to a game that has just come in.
func send_structures(peer_id: int) -> void:
	sv_all_pieces.rpc_id(peer_id, structures.pieces)

@rpc("authority", "reliable")
func sv_all_pieces(all: Dictionary) -> void:
	for id in structures.pieces.keys():
		if not all.has(id): structures.remove_piece(id)
	for id in all:
		if not structures.pieces.has(id): structures.add_piece(int(id), all[id])
		else: structures.set_hp(int(id), float(all[id].hp))

func toggle_gate(id: int, by: int) -> String:
	var p: Dictionary = structures.pieces.get(id, {})
	if p.is_empty() or BuildScript.PIECES[p.t].slot != "gate": return ""
	if structures.partner_of(id).is_empty(): return "This gate needs its %s section" % ("right" if str(p.t) == "gate_l" else "left")
	if session.team.has(by) and (session.team[by].pos as Vector3).distance_to(structures.transform_of(p).origin) > 4.5: return "Too far"
	sv_gate.rpc(id, not bool(p.get("open", false)))
	return ""

## 0.92: a material's name in a line ("+3 scrap metal"; Sentry Gun Ammo keeps its capitals).
func mat_word(kind: String) -> String:
	var w := str(MAT_NAMES.get(kind, kind))
	return w if kind == "sentry_ammo" else w.to_lower()

## 0.92 (host): something taken off the ground into `p`'s pockets.
func _take(p: Dictionary, kind: String, n: int) -> void:
	if kind == "sentry_ammo": p.sentry_ammo = int(p.get("sentry_ammo", 0)) + n
	else: p.mats[kind] = int(p.mats.get(kind, 0)) + n

## 0.92 (host): `by` loads sentry gun `id`: their Sentry Gun Ammo first; with none, SENTRY_LOAD rounds made of scrap and
## gunpowder (theirs, else the Materializer's). Returns what to tell them.
func load_sentry(id: int, by: int) -> String:
	var pc: Dictionary = structures.pieces.get(id, {})
	if pc.is_empty() or str(pc.t) != "sentry" or defences == null or not session.team.has(by): return ""
	var p: Dictionary = session.team[by]
	if (p.pos as Vector3).distance_to(structures.transform_of(pc).origin) > 4.5: return "Too far"
	var room: int = defences.RESERVE - int(defences.rounds_of(id)[1])
	if room <= 0: return "The sentry gun is full"
	var have := int(p.get("sentry_ammo", 0))
	var n := 0
	if have > 0:
		n = defences.load_rounds(id, mini(have, room))
		p.sentry_ammo = have - n
	else:
		var mats: Dictionary = p.get("mats", {})
		for m: String in SENTRY_LOAD_COST:
			if int(mats.get(m, 0)) + int(store.get(m, 0)) < int(SENTRY_LOAD_COST[m]): return "Sentry Gun Ammo is needed (or 1 scrap metal and 1 gunpowder)"
		for m: String in SENTRY_LOAD_COST:
			var from_mine := mini(int(mats.get(m, 0)), int(SENTRY_LOAD_COST[m]))
			mats[m] = int(mats.get(m, 0)) - from_mine
			store[m] = int(store.get(m, 0)) - (int(SENTRY_LOAD_COST[m]) - from_mine)
		n = defences.load_rounds(id, mini(SENTRY_LOAD, room))
	sv_sentry_loaded.rpc(id)
	print("SURVIVE_SENTRY_LOADED %d by %s: +%d" % [id, session.display_name(by), n])
	return "Sentry gun loaded  •  +%d rounds" % n

## 0.92 (host): `by` switches floodlight `id` off or on.
func toggle_lamp(id: int, by: int) -> String:
	var p: Dictionary = structures.pieces.get(id, {})
	if p.is_empty() or str(p.t) != "floodlight": return ""
	if session.team.has(by) and (session.team[by].pos as Vector3).distance_to(structures.transform_of(p).origin) > 4.5: return "Too far"
	sv_lamp.rpc(id, not bool(p.get("off", false)))
	return ""

@rpc("authority", "call_local", "reliable")
func sv_lamp(id: int, off: bool) -> void:
	if not structures.pieces.has(id): return
	structures.pieces[id].off = off
	if defences != null: defences.switched(id)

@rpc("authority", "call_local", "unreliable")
func sv_sentry_reload(id: int) -> void:
	if defences != null: defences.reloaded(id)

@rpc("authority", "call_local", "unreliable")
func sv_sentry_loaded(id: int) -> void:
	if defences == null or not defences.guns.has(id): return
	var fx := InteriorGunFx.of(session.main)
	if fx != null: fx.sound("res://assets/audio/sfx/ammo_pickup.ogg", (defences.guns[id].pivot as Node3D).global_position, -4.0, 5.0, 40.0, .85)

func repair(id: int, by: int) -> String:
	var p: Dictionary = structures.pieces.get(id, {})
	if p.is_empty(): return ""
	if phase != "day": return "Repairs wait for daylight"
	var top: float = structures.max_hp_of(p)
	if float(p.hp) >= top - .5: return "Not damaged"
	var mats: Dictionary = session.team[by].mats
	var cost := int(TUNE.repair_wood)
	if int(mats.get("wood", 0)) >= cost: mats.wood = int(mats.wood) - cost
	elif int(store.get("wood", 0)) >= cost: store.wood = int(store.wood) - cost
	else: return "Repairs need wood"
	var hp := minf(top, float(p.hp) + top * float(TUNE.repair_share))
	structures.set_hp(id, hp)
	sv_piece_hp.rpc(id, hp)
	return "Repaired  •  %d%%" % int(round(hp / top * 100.0))

# ---------------------------------------------------------------- the Ammo Chest and the Materializer (host)

## Rounds out of the chest for `id`: as many as their allowance, the chest and `room` (what they can carry) allow.
func withdraw(id: int, room: int) -> int:
	var p: Dictionary = session.team[id]
	var now := Time.get_ticks_msec() / 1000.0
	var win: Array = p.get("allow", [-1000.0, 0])
	if now - float(win[0]) >= float(TUNE.allow_secs): win = [now, 0]
	var left := int(TUNE.allow) - int(win[1])
	var n := mini(mini(left, chest), maxi(room, 0))
	if n <= 0:
		p.allow = win
		return 0
	chest -= n
	win[1] = int(win[1]) + n
	p.allow = win
	return n

func allowance_left(id: int) -> Array:
	var p: Dictionary = session.team.get(id, {})
	var win: Array = p.get("allow", [-1000.0, 0])
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(win[0]) >= float(TUNE.allow_secs): return [int(TUNE.allow), 0.0]
	return [int(TUNE.allow) - int(win[1]), float(TUNE.allow_secs) - (now - float(win[0]))]

func deposit(id: int) -> Dictionary:
	var mats: Dictionary = session.team[id].mats
	var moved := {}
	for m in MATS:
		var n := int(mats.get(m, 0))
		if n > 0:
			store[m] = int(store.get(m, 0)) + n
			mats[m] = 0
			moved[m] = n
	return moved

## One crafting at the Materializer: the ingredients from the store (0.87: and what the crafter carries, the store
## first), the output delivered, all or nothing. `times`: as many as that (0.87, the x5 button), stopping at the first
## that cannot be made; "" when at least one was.
func craft(id: int, recipe: String, times := 1) -> String:
	var made := 0
	var why := ""
	for n in maxi(times, 1):
		why = _craft_one(id, recipe)
		if why != "": break
		made += 1
	return "" if made > 0 else why

func _craft_one(id: int, recipe: String) -> String:
	var r: Array = []
	for rr: Array in RECIPES:
		if str(rr[0]) == recipe: r = rr
	if r.is_empty(): return "Unknown recipe"
	var cost: Dictionary = r[2]
	var p: Dictionary = session.team[id]
	var carried: Dictionary = p.get("mats", {})
	for m: String in cost:
		if int(store.get(m, 0)) + int(carried.get(m, 0)) < int(cost[m]): return "Not enough %s" % str(MAT_NAMES[m]).to_lower()
	match str(r[3]):
		"ammo":
			if chest + int(r[4]) > int(TUNE.chest_cap): return "The Ammo Chest is full (%d of %d)" % [chest, int(TUNE.chest_cap)]
		"kit":
			if int(p.kits) >= MAX_KITS: return "You can't carry more than %d HP kits" % MAX_KITS
	for m: String in cost:
		var from_store := mini(int(store.get(m, 0)), int(cost[m]))
		store[m] = int(store.get(m, 0)) - from_store
		if from_store < int(cost[m]): carried[m] = int(carried.get(m, 0)) - (int(cost[m]) - from_store)
	match str(r[3]):
		"ammo": chest += int(r[4])
		"kit": add_kit(p, "medium")
		"sentry_ammo": p.sentry_ammo = int(p.get("sentry_ammo", 0)) + int(r[4])
		"gate":
			p.pieces.gate_l = int(p.pieces.get("gate_l", 0)) + 1
			p.pieces.gate_r = int(p.pieces.get("gate_r", 0)) + 1
		_: p.pieces[str(r[3])] = int(p.pieces.get(str(r[3]), 0)) + int(r[4])
	return ""

# ---------------------------------------------------------------- the E actions

func candidate(id: int) -> String:
	if not session.team.has(id): return ""
	var p: Dictionary = session.team[id]
	if int(p.hp) <= 0: return ""
	var at: Vector3 = p.pos
	var bot: bool = session.is_bot(id)
	for other: int in session.team:
		if other != id and int(session.team[other].hp) == 0 and at.distance_to(session.team[other].pos) < 2.6: return "revive%d" % other
	if not bot and int(p.kits) > 0:
		for other: int in session.team:
			if other != id and int(session.team[other].hp) > 0 and int(session.team[other].hp) < MAX_HP and at.distance_to(session.team[other].pos) < 2.2: return "patch%d" % other
	for k in pickups:
		if at.distance_to(pickups[k][0]) < 1.9: return "pick%d" % k
	if extras != null and not bot and extras.cache_near(at) >= 0: return "cache%d" % extras.cache_near(at)
	if not bot:
		for k in drops:
			if at.distance_to(drops[k][0]) < 1.9: return "drop%d" % k
	if supply != null:
		var sd: int = supply.near(at)
		if sd > 0: return "supply%d" % sd
	if stations != null:
		if at.distance_to(stations.chest_at()) < 2.3: return "chest"
		if at.distance_to(stations.maker_at()) < 2.4: return "maker"
	# The local player's aim (a gate, a damaged piece): what the HUD sees in front of them.
	if not bot and id == session.local_id() and hud != null:
		var aimed: String = hud.aimed_action()
		if aimed != "": return aimed
	return ""

func prompt_for(action: String) -> String:
	var e := HudScript.key("hold")
	if action.begins_with("revive"): return "Hold %s  •  Help %s up (HP kit)" % [e, session.display_name(int(action.trim_prefix("revive")))]
	if action.begins_with("patch"): return "Hold %s  •  Patch up %s (HP kit)" % [e, session.display_name(int(action.trim_prefix("patch")))]
	if action.begins_with("pick"):
		var k := int(action.trim_prefix("pick"))
		if not pickups.has(k): return ""
		return "%s  •  Take %s (%d)" % [e, mat_word(str(pickups[k][1])), int(pickups[k][2])]
	if action == "chest":
		var a := allowance_left(session.local_id())
		var line := "%s  •  Ammo Chest  •  %d rounds" % [e, chest]
		line += "\nYour allowance: %d of %d" % [int(a[0]), int(TUNE.allow)]
		if float(a[1]) > 0.0: line += "  •  refreshes in %d:%02d" % [int(a[1]) / 60, int(a[1]) % 60]
		return line
	if action.begins_with("cache"): return "%s  •  Open the cache" % e
	if action.begins_with("drop"): return drop_prompt(int(action.trim_prefix("drop")))
	if action.begins_with("supply"): return "%s  •  Open the supply drop" % e
	if action == "maker": return "%s  •  Materializer  •  turn gathered materials into ammo, HP kits and construction pieces" % e
	if action.begins_with("gate/"):
		var gid := int(action.get_slice("/", 1))
		var gp: Dictionary = structures.pieces.get(gid, {})
		if gp.is_empty(): return ""
		if structures.partner_of(gid).is_empty(): return "This gate needs its %s section" % ("right" if str(gp.t) == "gate_l" else "left")
		return "%s  •  %s the gate" % [e, "Close" if bool(gp.get("open", false)) else "Open"]
	if action.begins_with("repair/"):
		var rid := int(action.get_slice("/", 1))
		var rp: Dictionary = structures.pieces.get(rid, {})
		if rp.is_empty(): return ""
		return "%s  •  Repair %s (%d%%)  •  1 wood" % [e, str(BuildScript.PIECES[rp.t].name).to_lower(), int(round(float(rp.hp) / structures.max_hp_of(rp) * 100.0))]
	if action.begins_with("sentry/"):
		var sid := int(action.get_slice("/", 1))
		if defences == null or not structures.pieces.has(sid): return ""
		var a: Array = defences.rounds_of(sid)
		var line := "Sentry gun  •  %d / %d  •  reserve %d / %d" % [int(a[0]), defences.MAG, int(a[1]), defences.RESERVE]
		var have := int(session.team.get(session.local_id(), {}).get("sentry_ammo", 0))
		if int(a[1]) >= defences.RESERVE: return line + "\nFull"
		if have > 0: return line + "\n%s  •  Load %d Sentry Gun Ammo" % [e, mini(have, defences.RESERVE - int(a[1]))]
		return line + "\n%s  •  Load %d rounds  •  1 scrap metal, 1 gunpowder" % [e, mini(SENTRY_LOAD, defences.RESERVE - int(a[1]))]
	if action.begins_with("lamp/"):
		var lp: Dictionary = structures.pieces.get(int(action.get_slice("/", 1)), {})
		if lp.is_empty(): return ""
		return "%s  •  Switch the floodlight %s" % [e, "on" if bool(lp.get("off", false)) else "off"]
	return ""

## (every peer) An action this game handles itself before asking the host: the Materializer's page.
func local_use(action: String) -> bool:
	if action == "maker" and hud != null:
		hud.open_maker()
		# 0.87: what they carry goes in as they open it (one step less).
		if multiplayer.is_server(): _deposit_for(1, true)
		else: sv_deposit.rpc_id(1)
		return true
	if action == "chest" and hud != null:
		var room: int = hud.ammo_room()
		if multiplayer.is_server(): _chest_for(1, room)
		else: sv_chest.rpc_id(1, room)
		return true
	return false

@rpc("any_peer", "reliable")
func sv_chest(room: int) -> void:
	if multiplayer.is_server(): _chest_for(multiplayer.get_remote_sender_id(), room)

func _chest_for(id: int, room: int) -> void:
	if not session.team.has(id): return
	var p: Dictionary = session.team[id]
	if (p.pos as Vector3).distance_to(stations.chest_at()) > 3.0: return
	var n := withdraw(id, room)
	if n > 0:
		if id == 1: sv_rounds(n)
		else: sv_rounds.rpc_id(id, n)
	else:
		var a := allowance_left(id)
		var why := "The Ammo Chest is empty" if chest <= 0 else ("You can't carry more rounds for this weapon" if room <= 0 else "Allowance used  •  refreshes in %d:%02d" % [int(a[1]) / 60, int(a[1]) % 60])
		session.personal(id, why)

@rpc("authority", "reliable")
func sv_rounds(n: int) -> void:
	var gun: InteriorGun = session.main.story.gun
	gun.add_rounds(n, gun.weapon)
	session.notice("+%d rounds" % n)
	if hud != null: hud.learned("chest")

@rpc("any_peer", "reliable")
func sv_craft(recipe: String, times := 1) -> void:
	if not multiplayer.is_server(): return
	_craft_for(multiplayer.get_remote_sender_id(), recipe, clampi(times, 1, 10))

@rpc("any_peer", "reliable")
func sv_deposit() -> void:
	if not multiplayer.is_server(): return
	_deposit_for(multiplayer.get_remote_sender_id(), true)

func _craft_for(id: int, recipe: String, times := 1) -> void:
	if not session.team.has(id) or (session.team[id].pos as Vector3).distance_to(stations.maker_at()) > 3.5: return
	var made := 0
	var why := ""
	for n in clampi(times, 1, 10):
		why = _craft_one(id, recipe)
		if why != "": break
		made += 1
	if made == 0: session.personal(id, why)
	else:
		var name := recipe
		for r: Array in RECIPES:
			if str(r[0]) == recipe: name = str(r[1])
		session.personal(id, "Made: %s" % name if made == 1 else "Made: %s  ×%d" % [name, made])
		stations.made()

func _deposit_for(id: int, quiet_empty := false) -> void:
	if not session.team.has(id) or (session.team[id].pos as Vector3).distance_to(stations.maker_at()) > 3.5: return
	var moved := deposit(id)
	if moved.is_empty():
		if not quiet_empty: session.personal(id, "Nothing to put in")
	else:
		var parts: Array = []
		for m in moved: parts.append("%d %s" % [int(moved[m]), str(MAT_NAMES[m]).to_lower()])
		session.personal(id, "Put in: " + ", ".join(parts))

func interact(id: int, action: String) -> void:
	if stage >= OVER or not session.team.has(id): return
	var p: Dictionary = session.team[id]
	if int(p.hp) <= 0: return
	if action.begins_with("revive") or action.begins_with("patch"):
		var other := int(action.trim_prefix("revive").trim_prefix("patch"))
		if not session.team.has(other) or (p.pos as Vector3).distance_to(session.team[other].pos) > 3.0: return
		if int(p.kits) > 0: start_heal(id, other)
		else: session.personal(id, "An HP kit is needed to help them up.")
	elif action.begins_with("pick"):
		var k := int(action.trim_prefix("pick"))
		if not pickups.has(k) or (p.pos as Vector3).distance_to(pickups[k][0]) > 2.4: return
		var kind := str(pickups[k][1])
		var n := int(pickups[k][2])
		if extras != null and kind != "sentry_ammo": n += extras.perk(id, "scav")
		_take(p, kind, n)
		pickups.erase(k)
		session.personal(id, "+%d %s" % [n, mat_word(kind)])
	elif action.begins_with("gate/"):
		var why := toggle_gate(int(action.get_slice("/", 1)), id)
		if why != "":
			print("SURVIVE_GATE %s: %s" % [session.display_name(id), why])
			session.personal(id, why)
	elif action.begins_with("repair/"):
		var rid := int(action.get_slice("/", 1))
		if structures.pieces.has(rid) and (p.pos as Vector3).distance_to(structures.transform_of(structures.pieces[rid]).origin) < 4.5:
			var said := repair(rid, id)
			if said != "": session.personal(id, said)
	elif action.begins_with("sentry/"):
		var said2 := load_sentry(int(action.get_slice("/", 1)), id)
		if said2 != "": session.personal(id, said2)
	elif action.begins_with("lamp/"):
		var said3 := toggle_lamp(int(action.get_slice("/", 1)), id)
		if said3 != "": session.personal(id, said3)
	elif action.begins_with("cache") and extras != null: extras.open_cache(id, int(action.trim_prefix("cache")))
	elif action.begins_with("drop"): take_drop(id, int(action.trim_prefix("drop")))
	elif action.begins_with("supply"):
		var was_open: int = supply.opened
		supply.open(int(action.trim_prefix("supply")), id)
		if supply.opened > was_open: session.credit(id, {"x.supply": 1})
	elif action == "chest": _chest_for(id, int(TUNE.reserve_cap.pistol))
	elif action == "maker": _deposit_for(id)

## 0.87 (every peer): a mark on what this player looks at (middle click), seen by the whole squad for a while.
## `what`: "enemy", "here", "supply", "pick:<material>" or "piece:<type>" (hud.gd reads it off the aim).
func ping(at: Vector3, what: String) -> void:
	if multiplayer.is_server(): _ping_from(1, at, what)
	else: sv_ping.rpc_id(1, at, what)

var _ping_t := {}
@rpc("any_peer", "reliable")
func sv_ping(at: Vector3, what: String) -> void:
	if multiplayer.is_server(): _ping_from(multiplayer.get_remote_sender_id(), at, what)

func _ping_from(id: int, at: Vector3, what: String) -> void:
	if not session.team.has(id) or not at.is_finite(): return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_ping_t.get(id, -9.0)) < .45: return
	_ping_t[id] = now
	if not (what in ["enemy", "here", "supply"] or what.begins_with("pick:") or what.begins_with("piece:")): what = "here"
	sv_pinged.rpc(id, at, what.left(32))

@rpc("authority", "call_local", "reliable")
func sv_pinged(id: int, at: Vector3, what: String) -> void:
	if hud != null: hud.pinged(id, at, what)

## (every peer) Voting for the night to begin.
func vote(on: bool) -> void:
	if multiplayer.is_server(): _vote_for(1, on)
	else: sv_vote.rpc_id(1, on)

@rpc("any_peer", "reliable")
func sv_vote(on: bool) -> void:
	if multiplayer.is_server(): _vote_for(multiplayer.get_remote_sender_id(), on)

func _vote_for(id: int, on: bool) -> void:
	if not session.team.has(id) or phase != "day": return
	session.team[id].vote = on

# ---------------------------------------------------------------- the state every peer sees

func pack_state() -> Array:
	return [stage, phase, night, phase_t, night_len, chest, store, pickups, threat, text_line, wave_left, wave_total, _cues, structures.revision, inf_walls,
		Time.get_ticks_msec() / 1000.0, boss_wave, supply.pack() if supply != null else {}, defences.pack() if defences != null else {}, drops, pack_extra(), pick_fall]

func apply_state(s: Array) -> void:
	if s.size() < 15: return
	stage = int(s[0])
	phase = str(s[1])
	night = int(s[2])
	phase_t = float(s[3])
	night_len = float(s[4])
	chest = int(s[5])
	store = s[6]
	pickups = s[7]
	threat = float(s[8])
	text_line = str(s[9])
	wave_left = int(s[10])
	wave_total = int(s[11])
	_cues = s[12]
	inf_walls = bool(s[14])
	if s.size() >= 19:
		_host_now = float(s[15])
		_host_at = Time.get_ticks_msec() / 1000.0
		boss_wave = bool(s[16])
		if supply != null: supply.apply(s[17])
		if defences != null: defences.apply(s[18])
	if s.size() >= 21:
		drops = s[19]
		apply_extra(s[20])
	if s.size() >= 22: pick_fall = s[21]

## (0.88: what the mode's newer parts send: survive.gd `extras`.)
func pack_extra() -> Array: return extras.pack() if extras != null else []
func apply_extra(s: Array) -> void:
	if extras != null: extras.apply(s)

## (session.gd: what a card does to this player's pace.)
func pace_mul() -> float: return extras.pace_mul() if extras != null else 1.0

func final_screen(box: Control) -> void:
	if extras != null: extras.final_screen(box)

func _cue(kind: String, at: Vector3) -> void:
	_cue_id += 1
	_cues.append([_cue_id, kind, at])
	if _cues.size() > 6: _cues.pop_front()

# ---------------------------------------------------------------- every frame, every peer

## How far the eye sees in the forest (the player's camera is made for rooms and streets: 35 m; the town's own script
## lengthens it out of doors, and that is put away with the town).
const VIEW_FAR := 220.0
const VIEW_FAR_PHONE := 130.0

## 0.93: through a scope the forest is seen far out (the owner could not make out a thing through a 16x by day): the
## camera's far end goes out with the power (SCOPE_FAR at most), the forest is made and drawn along the scope's line
## to that reach (forest.gd `look`), and the haze and the glow thin with the power. The body camera is told how dark it
## is (its low-light gain was on all day out here: the scope's picture went white). Every frame, after the light and the
## omens are set (pvp.gd too).
const SCOPE_FAR := 420.0
const SCOPE_FAR_PHONE := 280.0
const SCOPE_FOG := .45
## A scope gathers light: by night the picture through it this much brighter (ambient, exposure), by day not at all.
var scope_gather := Vector2(1.7, .45)
var scope_k := 0.0
var scope_power := 1.0
func _scope_view(base_far: float) -> void:
	var main: Node = session.main
	var cam: Camera3D = main.player.camera
	var k := 0.0
	var power := 1.0
	var gun = main.story.gun if main.get("story") != null and main.story != null else null
	if gun != null and is_instance_valid(gun) and cam != null and cam.current:
		k = clampf(float(gun.scoped), 0.0, 1.0)
		power = maxf(float(gun.scope_zoom), 1.0)
	scope_k = k
	scope_power = power
	var far := lerpf(base_far, minf(base_far + (power - 1.0) * 40.0, SCOPE_FAR_PHONE if main.mobile else SCOPE_FAR), k)
	if cam != null and cam.current: cam.far = far
	_env.fog_density *= lerpf(1.0, 1.0 / (1.0 + SCOPE_FOG * (power - 1.0)), k)
	_env.glow_intensity *= 1.0 - .6 * k
	var dark := k * light_k
	_env.ambient_light_energy *= 1.0 + scope_gather.x * dark
	_env.tonemap_exposure *= 1.0 + scope_gather.y * dark
	var bodycam = main.get("bodycam")
	if bodycam != null and is_instance_valid(bodycam) and bodycam.has_method("scene_light"): bodycam.scene_light(light_k)
	if forest != null and cam != null:
		if k > .5: forest.look(cam.global_position, -cam.global_basis.z, far - 6.0, deg_to_rad(cam.fov) * .5 + .1)
		else: forest.look(Vector3.ZERO, Vector3.ZERO, 0.0, 0.0)

func render(delta: float) -> void:
	idle_work()
	if _warm_f >= 0: _warm_view()
	var eye: Vector3 = session.main.player.global_position
	var cam: Camera3D = session.main.player.camera
	if cam != null: cam.far = VIEW_FAR_PHONE if session.main.mobile else VIEW_FAR
	forest.stream(eye)
	structures.redraw()
	_unload_tick()
	# The light follows the phase (dusk and dawn as the turning of it).
	var want := 0.0
	match phase:
		"dusk": want = clampf(phase_t / float(TUNE.dusk_secs), 0.0, 1.0)
		"night": want = 1.0
		"dawn": want = 1.0 - clampf(phase_t / float(TUNE.dawn_secs), 0.0, 1.0)
	_light(move_toward(light_k, want, delta * .5))
	for key in _amb:
		var a: AudioStreamPlayer = _amb[key]
		var full: float = a.get_meta("full")
		var v: float = lerpf(-60.0, full, light_k) if key != "gecko" else lerpf(-60.0, full, maxf(light_k - .5, 0.0) * 2.0)
		a.volume_db = v
		if v > -55.0 and not a.playing: a.play()
		elif v <= -55.0 and a.playing: a.stop()
	var volume := -9.0 if threat > 0 and stage < OVER else -45.0
	music.volume_db = move_toward(music.volume_db, volume, delta * 15)
	if volume > -40 and not music.playing: music.play()
	if music.volume_db <= -44 and music.playing: music.stop()
	_draw_pickups()
	draw_drops()
	_mess_tick(delta)
	if hud != null:
		hud.live_markers.clear()
		_boss_marks()
	if supply != null: supply.frame(delta)
	if defences != null: defences.frame(delta)
	if extras != null: extras.frame(delta)
	if hunters != null: hunters.frame(delta)
	if stalkers != null: stalkers.frame(delta)
	_scope_view(VIEW_FAR_PHONE if session.main.mobile else VIEW_FAR)
	for c: Array in _cues:
		if int(c[0]) > _seen_cue:
			_seen_cue = int(c[0])
			if hud != null: hud.cue(str(c[1]), c[2])
	if hud != null: hud.frame(delta)
	if stations != null: stations.frame(delta)

## 0.86 (every game): a mark over each Titan and Doctor Lucky standing, and Titans' steps heard.
var _step_t := 0.0
func _boss_marks() -> void:
	var step := false
	_step_t -= get_process_delta_time()
	if _step_t <= 0.0:
		_step_t = 1.25
		step = true
	for z in enemies.values():
		if not is_instance_valid(z) or z.dead or not z.has_meta("sv_boss"): continue
		var top := 7.6 if z.has_meta("sv_titan") else (float(z.get_meta("f_pivot", 0.0)) + 1.9 if z.has_meta("sv_bflyer") else 2.4)
		# 0.96: the Boss Flyer winding up its Super Swoop says so over it.
		if stalkers != null and stalkers.warning(z): hud.live_markers.append([z.global_position + Vector3.UP * top, "Super Swoop", Color(1.0, .8, .42), INF])
		else: hud.live_markers.append([z.global_position + Vector3.UP * top, Specials.label(z), Color(.95, .55, .35), INF])
		if step and z.has_meta("sv_titan") and str(z.anim_name).contains("walk"):
			var a := AudioStreamPlayer3D.new()
			a.stream = load("res://assets/audio/siege/bang_b.ogg")
			a.unit_size = 9.0
			a.max_distance = 110.0
			a.volume_db = -2.0
			a.pitch_scale = randf_range(.4, .5)
			add_child(a)
			a.global_position = z.global_position
			a.play()
			a.finished.connect(a.queue_free)

## 0.86: the host's clock as this game sees it (items' expiry is in the host's time).
var _host_now := 0.0
var _host_at := 0.0
func host_time() -> float:
	if multiplayer.is_server(): return Time.get_ticks_msec() / 1000.0
	return _host_now + (Time.get_ticks_msec() / 1000.0 - _host_at)

var _corpse_sweep := false
var _mess_wait := 0.0
var _mess_sweep := false
var _seen_phase := "day"
## 0.86 (every game): past the counts the oldest of the mess goes, half a second at a time; at daylight after a
## wave all of it, a slice a frame.
func _mess_tick(delta: float) -> void:
	if phase != _seen_phase:
		if _seen_phase == "dawn" and phase == "day": _mess_sweep = true
		_seen_phase = phase
	var blood = session.blood()
	if blood == null or not blood.has_method("trim"): return
	if _mess_sweep:
		if blood.trim(0, 0, 0, 0, 40) == 0: _mess_sweep = false
		return
	_mess_wait -= delta
	if _mess_wait > 0.0: return
	_mess_wait = .5
	var lim: Array = TUNE.mess_phone if session.main.mobile else [TUNE.mess_decals, TUNE.mess_spots, TUNE.mess_parts, TUNE.mess_gibs]
	blood.trim(int(lim[0]), int(lim[1]), int(lim[2]), int(lim[3]), 16)

## 0.87 (host): materials walked over are taken, no key needed (everyone living, squad AI too).
func _walk_pickups(delta: float) -> void:
	_walk_wait -= delta
	if _walk_wait > 0.0 or pickups.is_empty(): return
	_walk_wait = .15
	var r := float(TUNE.pickup_walk)
	for id: int in session.team:
		var p: Dictionary = session.team[id]
		if int(p.hp) <= 0 or not p.has("mats"): continue
		var at: Vector3 = p.pos
		for k in pickups.keys():
			var pk: Array = pickups[k]
			var g: Vector3 = pk[0]
			if absf(g.y - at.y) > 1.7 or Vector2(g.x - at.x, g.z - at.z).length() > r: continue
			if _falling(k): continue
			var kind := str(pk[1])
			var n: int = int(pk[2]) + (extras.perk(id, "scav") if extras != null and kind != "sentry_ammo" else 0)
			_take(p, kind, n)
			pickups.erase(k)
			if not session.is_bot(id): session.personal(id, "+%d %s" % [n, mat_word(kind)])

var _items_wait := 1.0
## 0.86 (host): items on the ground past `items_soft`: the oldest are given `item_expire` seconds; gone when it runs out.
func _items_tick(delta: float) -> void:
	_items_wait -= delta
	if _items_wait > 0.0: return
	_items_wait = 1.0
	var now := Time.get_ticks_msec() / 1000.0
	_falls_tick(now)
	for k in pickups.keys():
		var pk: Array = pickups[k]
		if pk.size() > 5 and now >= float(pk[5]): pickups.erase(k)
	var over := pickups.size() - int(TUNE.items_soft)
	if over <= 0: return
	var keys: Array = pickups.keys()
	keys.sort_custom(func(a, b) -> bool: return float(pickups[a][3]) < float(pickups[b][3]))
	for k in keys:
		if over <= 0: break
		var pk2: Array = pickups[k]
		if pk2.size() <= 5: pk2.append(now + float(TUNE.item_expire))
		over -= 1

## Every game: a sound of the wave's at a place (the Titan's blows, a round off armour).
func _sound_all(kind: String, at: Vector3) -> void:
	if multiplayer.is_server(): sv_sound.rpc(kind, at)

const SOUNDS := {"armor": ["res://assets/audio/sfx/impactMetal_light_000.ogg", "res://assets/audio/sfx/impactMetal_light_001.ogg", "res://assets/audio/sfx/gun_ricochet.ogg"],
	"titan_smash": ["res://assets/audio/siege/bang_a.ogg", "res://assets/audio/siege/bang_c.ogg", "res://assets/audio/siege/bang_d.ogg"],
	"titan_step": ["res://assets/audio/siege/bang_b.ogg"]}
var _sound_at := {}
@rpc("authority", "call_local", "unreliable")
func sv_sound(kind: String, at: Vector3) -> void:
	if not SOUNDS.has(kind): return
	# (No more than one of a kind a tenth of a second: a burst on armour is one ring, not twenty.)
	var now := Time.get_ticks_msec()
	if now - int(_sound_at.get(kind, 0)) < 100: return
	_sound_at[kind] = now
	var list: Array = SOUNDS[kind]
	var a := AudioStreamPlayer3D.new()
	a.stream = load(str(list[randi() % list.size()]))
	a.unit_size = 10.0 if kind.begins_with("titan") else 4.0
	a.max_distance = 120.0 if kind.begins_with("titan") else 40.0
	a.volume_db = 4.0 if kind.begins_with("titan") else -6.0
	a.pitch_scale = randf_range(.5, .62) if kind.begins_with("titan") else randf_range(.9, 1.15)
	add_child(a)
	a.global_position = at
	a.play()
	a.finished.connect(a.queue_free)

func _draw_pickups() -> void:
	for k in _pick_nodes.keys():
		if not pickups.has(k):
			var n: Node3D = _pick_nodes[k]
			n.visible = false
			var kind: String = n.get_meta("kind")
			if not _pick_pool.has(kind): _pick_pool[kind] = []
			_pick_pool[kind].append(n)
			_pick_nodes.erase(k)
	# 0.86: one given its last minute blinks through its last ten seconds.
	var now := host_time()
	var made := 0
	for k in pickups:
		var pk: Array = pickups[k]
		if _pick_nodes.has(k):
			if pk.size() > 5:
				var left := float(pk[5]) - now
				(_pick_nodes[k] as Node3D).visible = left > 10.0 or fmod(left, .5) > .2
			continue
		var kind := str(pickups[k][1])
		var n: Node3D = null
		if _pick_pool.has(kind) and not (_pick_pool[kind] as Array).is_empty(): n = _pick_pool[kind].pop_back()
		else:
			# (0.91: made anew a few a frame, `PICK_NEW`; the rest the next frames.)
			if made >= PICK_NEW: continue
			made += 1
			n = stations.pickup_model(kind)
			add_child(n)
		n.global_position = pickups[k][0]
		n.rotation = Vector3(0, float(k % 13) * .48, 0)
		n.visible = true
		_pick_nodes[k] = n
	_draw_falls()

# ---------------------------------------------------------------- debug (host): the Survive page and commands

func survive_debug(id: int, what: String) -> String:
	var words := what.split(" ")
	match words[0]:
		"walls":
			var t := words[1] if words.size() > 1 else "wall"
			var n := int(words[2]) if words.size() > 2 else 10
			var who := words[3] if words.size() > 3 else "me"
			for m: int in session.team:
				if who == "me" and m != id: continue
				var have: Dictionary = session.team[m].pieces
				if t == "gate":
					have.gate_l = int(have.get("gate_l", 0)) + n
					have.gate_r = int(have.get("gate_r", 0)) + n
				else: have[t] = int(have.get(t, 0)) + n
			return "Debug: +%d %s (%s)" % [n, t, "squad" if who != "me" else "you"]
		"infinite":
			inf_walls = not inf_walls
			return "Debug: infinite pieces %s" % ("on" if inf_walls else "off")
		"mats":
			var n2 := int(words[1]) if words.size() > 1 else 20
			for m in MATS: session.team[id].mats[m] = int(session.team[id].mats.get(m, 0)) + n2
			for m in MATS: store[m] = int(store.get(m, 0)) + n2
			return "Debug: +%d of every material (you and the Materializer)" % n2
		"chest":
			chest = int(TUNE.chest_cap)
			return "Debug: Ammo Chest refilled (%d)" % chest
		"dusk":
			if phase != "day": return "Debug: it is not daylight"
			_begin_dusk()
			return "Debug: dusk"
		"dawn":
			if phase != "night" and phase != "dusk": return "Debug: no night to end"
			if phase == "dusk": _begin_night()
			_begin_dawn()
			return "Debug: dawn"
		"wave":
			var n3 := maxi(1, int(words[1]) if words.size() > 1 else night + 1)
			night = n3 - 1
			if phase == "day": _begin_dusk()
			return "Debug: night %d next" % n3
		"salvage":
			session.team[id].salvage = int(session.team[id].get("salvage", 0)) + (int(words[1]) if words.size() > 1 else 200)
			return "Debug: salvage %d" % int(session.team[id].salvage)
		"cards":
			session.team[id].offer = extras.deal(id)
			return "Debug: cards dealt"
		"meter":
			session.team[id].meter = 100.0
			return "Debug: call-ins charged"
		"omen":
			extras.omen = words[1] if words.size() > 1 and extras.OMENS.has(words[1]) else "calm"
			return "Debug: omen %s" % extras.omen
		"task":
			extras.task = {}
			extras._task_wait = 0.0
			extras._new_task(words[1] if words.size() > 1 else "")
			return "Debug: task %s" % str(extras.task.get("kind", "none"))
		"spitter", "screamer", "bloater":
			var made8 := 0
			var v8: int = {"spitter": extras.SPITTER, "screamer": extras.SCREAMER, "bloater": extras.BLOATER}[words[0]]
			for i in (int(words[1]) if words.size() > 1 and words[1].is_valid_int() else 1):
				var who8: Dictionary = session.team[id]
				var f8 := Vector3(-sin(float(who8.yaw)), 0, -cos(float(who8.yaw)))
				var at8 := ground((who8.pos as Vector3) + f8 * (13.0 + i * 2.0) + Vector3.UP * 2.0)
				if at8.is_finite() and _spawn_kind(at8, Specials.encode(rng.randi_range(0, STUDENT_FIRST - 1), v8)) != null: made8 += 1
			return "Debug: %d %s" % [made8, words[0]]
		"stress":
			var n4 := clampi(int(words[1]) if words.size() > 1 else 40, 0, 120)
			stress = n4
			if phase == "day":
				_begin_dusk()
			wave_left = maxi(wave_left, n4 * 2)
			return "Debug: stress test, %d at once" % n4
		"swarm":
			# 0.96: a swarm of Flyers, 16 m before the asker (or out in the forest with `far`).
			var who2: Dictionary = session.team.get(id, {})
			var at2 := Vector3.INF
			if "far" in words or who2.is_empty(): at2 = _spawn_point(rng.randf() * TAU, [])
			else: at2 = ground((who2.pos as Vector3) + Vector3(-sin(float(who2.yaw)), 0, -cos(float(who2.yaw))) * 16.0 + Vector3.UP * 2.0)
			if not at2.is_finite(): return "Debug: no room for a swarm there"
			var lead = _spawn_kind(at2, Specials.encode(rng.randi_range(0, STUDENT_FIRST - 1), StalkersScript.FLYER))
			if lead == null: return "Debug: no room for a swarm there"
			return "Debug: a swarm of %d Flyers" % (1 + stalkers.swarm(lead, true))
		"titan", "lucky", "armored", "jumper", "iron", "climber", "charger", "burrower", "breaker", "flyer", "shade", "hurler", "bossflyer":
			# 0.86: one (or n) of the wave's own, 14 m before the asker (or out in the forest with `far`).
			var n5 := int(words[1]) if words.size() > 1 and words[1].is_valid_int() else 1
			var made := 0
			for i in n5:
				var who: Dictionary = session.team.get(id, {})
				var at := Vector3.INF
				if "far" in words or who.is_empty():
					at = _spawn_point(rng.randf() * TAU, [])
				else:
					var yaw := float(who.yaw)
					var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
					at = ground((who.pos as Vector3) + fwd * (14.0 + i * 2.0) + fwd.cross(Vector3.UP) * (i - n5 * .5) * 2.0 + Vector3.UP * 2.0)
				if not at.is_finite(): continue
				var kind := Specials.encode(JANITOR_FIRST + rng.randi_range(0, 1) if words[0] == "hurler" else rng.randi_range(0, STUDENT_FIRST - 1), StalkersScript.WORDS[words[0]]) if StalkersScript.WORDS.has(words[0]) else Specials.encode(rng.randi_range(0, STUDENT_FIRST - 1), HuntersScript.WORDS[words[0]]) if HuntersScript.WORDS.has(words[0]) else LUCKY_KIND if words[0] == "lucky" else (Specials.encode(JANITOR_FIRST, Specials.TITAN) if words[0] == "titan" else (Specials.encode(rng.randi_range(0, STUDENT_FIRST - 1), Specials.ARMORED) if words[0] == "armored" else Specials.encode(RUNNER_FIRST + rng.randi_range(0, 4), Specials.JUMPER)))
				if _spawn_kind(at, kind) != null: made += 1
			return "Debug: %d %s" % [made, words[0]]
		"drop":
			var did: int = supply.drop_now()
			return "Debug: supply drop %d coming down" % did if did > 0 else "Debug: no spot for a supply drop"
		"clear":
			var gone := 0
			for k in enemies.keys():
				var z = enemies[k]
				if not z.dead:
					z.hp = 0
					session.fallen.rpc(k, z.position, int(z.get_meta("net_kind", z.get_meta("kind"))), z.rotation.y, Vector3.ZERO, "chest")
					gone += 1
			return "Debug: %d infected down" % gone
	return "Debug: survive commands: walls <type> <n> [squad], infinite, mats <n>, chest, dusk, dawn, wave <n>, stress <n>, titan, lucky, armored <n>, jumper <n> [far], iron / climber / charger / burrower / breaker / flyer / shade / hurler / bossflyer <n> [far], swarm [far], drop, clear"

func debug_command(id: int, line: String, _stepped := false) -> String:
	if line.begins_with("sv "): return survive_debug(id, line.trim_prefix("sv "))
	match line.split(" ")[0]:
		"where": return "Survive the Night  •  %s  •  night %d  •  %d infected  •  %d pieces" % [phase, night, enemies.size(), structures.count()]
		"spawn":
			var n := int(line.get_slice(" ", 1)) if line.get_slice(" ", 1).is_valid_int() else 5
			var made := 0
			for i in n:
				var at := _spawn_point(float(forest.approaches[i % forest.approaches.size()]), [])
				if at.is_finite() and spawn_exact(at, false, false, _pick_kind() if not _kinds.is_empty() else 0) != null: made += 1
			return "Debug: %d infected" % made
	return survive_debug(id, line)

## (tests/survive_net.gd) a word from the host to every game's test.
var note_hook: Callable
@rpc("authority", "call_remote", "reliable")
func sv_note(what: String) -> void:
	if note_hook.is_valid(): note_hook.call(what)

# ---------------------------------------------------------------- the squad AI (bots.gd asks)

func bot_decide(b, p: Dictionary, nearest: float) -> bool:
	return jobs != null and jobs.decide(b, p, nearest)

func bot_way(b, dest: Vector3) -> Vector3:
	return jobs.way(b, dest) if jobs != null else dest

func bot_move(b, p: Dictionary, delta: float) -> bool:
	return jobs != null and jobs.move(b, p, delta)

## The Stats page's lines.
func survive_stats() -> Array:
	var blood = session.blood()
	var parts := 0
	for c in corpses:
		if is_instance_valid(c): parts += (c.severed as Dictionary).size()
	return ["survive: %s  night %d  left %.0f s  made %d  batch %d / %.1f s  cap %d%s" % [phase, night, maxf(night_len - phase_t, 0.0) if phase == "night" else 0.0, wave_total, _batch_size, _batch_every, _cap(), "  boss wave" if boss_wave else ""],
		"sentry guns %d (rounds fired %d)    spike cuts %d    supply drops %d (opened %d)    floodlights %d    taken down %d" % [defences.guns.size(), defences.shots, defences.cuts, supply.drops.size(), supply.opened, defences.lamps.size(), removed],
		"infected %d    corpses %d    detached parts %d    blood decals %d    pickups %d    structures %d" % [enemies.size(), corpses.size(), parts, blood.count() if blood != null else 0, pickups.size(), structures.count()],
		"forest chunks drawn %d    Ammo Chest %d    store %s" % [forest.chunks_made(), chest, str(store)]]
