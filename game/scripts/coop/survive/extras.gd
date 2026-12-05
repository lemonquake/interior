extends Node3D
## Survive the Night (0.88): what the nights are played for. The host decides all of it; every game draws it from the
## state the mode sends (`pack` / `apply`) and the squad's own records (team[id]).
##
## - Score, streaks and salvage: every kill is points and salvage, more to the head, more the faster they follow each
##   other (STREAK_T), more for the night's own.
## - Cards: at each dawn every survivor is dealt three and keeps one (PERKS: three rarities, they stack). Salvage deals
##   again.
## - Omens: from the second night the squad votes by day between two that change the coming night and what it pays.
## - The forge (the Materializer's page): salvage makes the weapon in the hands stronger, mark by mark, and gives its
##   rounds fire, frost or shock.
## - Call-ins: kills fill a meter; spent on a barrage, a field surgeon or an overdrive for the squad.
## - Three new infected: the Screamer (4), the Spitter (5), the Bloater (6).
## - Tasks by day: caches to open, a mast to hold, one of them to hunt.
## - The career (career.gd) and the awards at the end.

const Specials := preload("res://scripts/coop/survive/specials.gd")
const Career := preload("res://scripts/coop/survive/career.gd")
const STREAK_T := 4.0
const SPITTER := 4
const SCREAMER := 5
const BLOATER := 6

## id: [name, what it does (a level), rarity 0 common / 1 rare / 2 legendary, how many levels]
const PERKS := {
	"dmg": ["Hard Rounds", "+10% damage", 0, 5], "reload": ["Quick Hands", "+15% reload speed", 0, 4], "move": ["Light Feet", "+6% move speed", 0, 3],
	"grip": ["Steady Grip", "-18% recoil", 0, 3], "mag": ["Deep Magazine", "+20% magazine", 0, 3], "guard": ["Thick Skin", "-8% damage taken", 0, 4],
	"scav": ["Scavenger", "+1 material a pickup", 0, 3], "salv": ["Salvager", "+20% salvage", 0, 3], "build": ["Carpenter", "+25% health on what you build", 0, 3],
	"heal": ["Field Dressing", "+30% from HP kits", 0, 2],
	"steal": ["Blood Price", "+4 HP a kill", 1, 3], "head": ["Executioner", "+25% damage to the head", 1, 3], "pierce": ["Through and Through", "Rounds go through one more", 1, 2],
	"thorns": ["Barbed", "Your walls hurt what strikes them", 1, 3], "nades": ["Grenadier", "+2 grenades each dawn", 1, 2],
	"adren": ["Adrenaline", "A kill: +20% move and reload speed, 4 s", 1, 2], "signal": ["Signal", "Call-ins charge 30% faster", 1, 2],
	"chain": ["Arc", "Every 7th hit jumps to 3 more", 2, 2], "burst": ["Volatile", "Kills burst: 45 damage, 3.5 m", 2, 2],
	"wind": ["Second Wind", "Once a night: up again at 80 HP", 2, 1], "burn": ["Burning Rounds", "Hits burn: 8 a second, 3 s", 2, 2]}
const RARITY := ["Common", "Rare", "Legendary"]
## id: [name, what it does, what salvage is multiplied by]
const OMENS := {
	"calm": ["Clear Night", "Nothing changes", 1.0], "blood": ["Blood Moon", "40% more infected", 1.8], "fog": ["Fog", "Nobody sees past 30 m", 1.4],
	"storm": ["Storm", "Rain and lightning; the infected are faster", 1.5], "stampede": ["Stampede", "Runners, fewer of them", 1.6],
	"dark": ["Blackout", "No lamps, no floodlights", 1.5], "iron": ["Iron Night", "An armored one every 25 s", 1.7], "swarm": ["Swarm", "Twice as many, half as strong", 1.5]}
## key: [name, what it does, what it costs of the meter (100)]
const CALLS := {"barrage": ["Barrage", "Eight shells where you look", 100], "surgeon": ["Field Surgeon", "+80 HP near you, the downed up", 60], "overdrive": ["Overdrive", "The squad: +35% damage, 12 s", 80]}
const CALL_ORDER := ["barrage", "surgeon", "overdrive"]
const FORGE_COST := [60, 120, 200, 320]
const ELEMENTS := {"fire": ["Fire", 150], "frost": ["Frost", 150], "shock": ["Shock", 150]}
const REROLL := 25
const TASKS := {"cache": "Open the three caches", "mast": "Hold the radio mast", "hunt": "Hunt down the marked one"}

var sv
var session
var omen := "calm"
var omen_offer: Array = []
var overdrive := 0.0              # s left
var task := {}                    # {kind, spots: [Vector3], done: int, t: float, over: bool, target: key}
var awards: Array = []
var _burning := {}                # figure key -> [until, dps, by]
var _chilled := {}                # figure key -> [until, speed before]
var _hits := {}                   # id -> count (Arc)
var _adren := {}                  # id -> until
var _shells: Array = []           # (host) [when, at, by]
var _acid: Array = []             # (host) puddles [at, until]
var _globs: Array = []            # (every game) [node, from, to, t, len]
var _iron_wait := 25.0
var _task_wait := 0.0
var _task_spawn := 0.0
var _winded := {}                 # id -> true: Second Wind spent tonight
var _built := {}                  # id -> pieces placed
var _burn_wait := 0.0
var _mast: Node3D
var _cache_nodes: Array = []
var _rain: GPUParticles3D
var _rain_sound: AudioStreamPlayer
var _bolt_wait := 6.0
var _bolt_t := -1.0
var _bolt_light: DirectionalLight3D
var _puddle_nodes: Array = []
var _xp_night := 0
var _omen_k := 0.0
var _glob_mesh: Mesh
var ended := false

func setup(owner) -> void:
	sv = owner
	session = sv.session
	name = "Extras"
	_bolt_light = DirectionalLight3D.new()
	_bolt_light.light_color = Color(.75, .84, 1.0)
	_bolt_light.light_energy = 0.0
	_bolt_light.visible = false
	_bolt_light.rotation = Vector3(-1.0, .6, 0)
	add_child(_bolt_light)
	session.main.story.gun.tune_hook = _tune

func new_member(id: int) -> void:
	var p: Dictionary = session.team[id]
	for k in ["points", "heads", "streak", "salvage", "meter"]: p[k] = int(p.get(k, 0))
	p.streak_t = 0.0
	p.perks = {}
	p.offer = []
	p.forge = {}
	p.elem = {}
	p.omen_vote = -1
	p.call_t = 0.0
	p.rerolls = 0
	# What their rank starts them with (career.gd).
	for g: Array in Career.start_gifts(int(p.get("rank", 0))):
		match str(g[0]):
			"kit":
				if int(p.kits) < sv.MAX_KITS: sv.add_kit(p, "medium")
			"grenade":
				for n in int(g[1]): session.reward(id, "grenade")
			"reroll": p.rerolls = int(p.rerolls) + int(g[1])
			"salvage": p.salvage = int(p.salvage) + int(g[1])
			_: p.pieces[str(g[0])] = int(p.pieces.get(str(g[0]), 0)) + int(g[1])

func perk(id: int, k: String) -> int:
	if not session.team.has(id): return 0
	return int((session.team[id].get("perks", {}) as Dictionary).get(k, 0))

# ---------------------------------------------------------------- what this player's cards do to their own gun and feet

func _tune(p: Dictionary) -> Dictionary:
	var me: int = session.local_id()
	var mk := int((session.team.get(me, {}).get("forge", {}) as Dictionary).get(str(p.get("id", "")), 0)) if session.team.has(me) else 0
	p.mag = maxi(1, int(round(float(p.mag) * (1.0 + .2 * perk(me, "mag") + .08 * mk))))
	p.reload_mul = float(p.get("reload_mul", 1.0)) / (1.0 + .15 * perk(me, "reload") + .05 * mk)
	if perk(me, "grip") > 0:
		var f := pow(.82, perk(me, "grip"))
		p.climb = (p.climb as Vector2) * f
		p.flip = float(p.flip) * f
		p.punch = (p.punch as Vector3) * f
	if perk(me, "pierce") > 0:
		p.pierce = true
		p.passes = int(p.get("passes", 1)) + perk(me, "pierce")
	return p

func pace_mul() -> float:
	var me: int = session.local_id()
	var k := 1.0 + .06 * perk(me, "move")
	if _adren_on: k += .2 * perk(me, "adren")
	return k
var _adren_on := false
var _tuned := ""

# ---------------------------------------------------------------- hits (host)

## What a hit is worth once the shooter's cards, forge and the squad's overdrive are counted.
func dealt(id: int, bone: String, amount: float) -> float:
	var k := 1.0 + .1 * perk(id, "dmg")
	if bone == "head": k *= 1.0 + .25 * perk(id, "head")
	var w := held(id)
	if w != "" and session.team.has(id): k *= 1.0 + .18 * int((session.team[id].get("forge", {}) as Dictionary).get(w, 0))
	if overdrive > 0.0: k *= 1.35
	if omen == "swarm": k *= 2.0
	return amount * k

func held(id: int) -> String:
	var act: PackedFloat32Array = session.team.get(id, {}).get("act", PackedFloat32Array())
	if id == 1 and not session.is_bot(1): return InteriorArsenal.resolve(str(session.main.story.gun.models.get(session.main.story.gun.weapon, "")))
	return session.SquadHolds.id_at(int(act[12])) if act.size() > 12 else ""

var _in_chain := false
func after_hit(id: int, z, bone: String) -> void:
	if _in_chain or z == null or z.dead: return
	var el := str((session.team.get(id, {}).get("elem", {}) as Dictionary).get(held(id), ""))
	if perk(id, "burn") > 0 or el == "fire": _burning[z.key] = [now() + 3.0, 8.0 * maxi(perk(id, "burn"), 1), id]
	if el == "frost" and not z.has_meta("sv_boss") and not _chilled.has(z.key):
		_chilled[z.key] = [now() + 2.5, z.speed]
		z.speed *= .55
	elif el == "frost" and _chilled.has(z.key): _chilled[z.key][0] = now() + 2.5
	if el == "shock" and randf() < .14 and not z.has_meta("sv_boss"):
		z.stun = maxf(z.stun, .8)
		z.stun_clip = "stagger_small"
		ex_fx.rpc("shock", z.position + Vector3.UP * 1.1, Vector3.ZERO)
	_hits[id] = int(_hits.get(id, 0)) + 1
	if perk(id, "chain") > 0 and int(_hits[id]) % 7 == 0: _arc(id, z, 3 * perk(id, "chain"))

func _arc(id: int, z, n: int) -> void:
	_in_chain = true
	var from: Vector3 = z.position
	var left := n
	for k in sv.enemies.keys():
		if left <= 0: break
		var o = sv.enemies.get(k)
		if o == null or o == z or o.dead or o.hp <= 0 or from.distance_to(o.position) > 8.0: continue
		left -= 1
		ex_fx.rpc("arc", from + Vector3.UP * 1.1, o.position + Vector3.UP * 1.1)
		sv.damage(id, k, "chest", o.position + Vector3.UP * 1.1, (o.position - from).normalized(), 40.0, 60.0, 4.0)
	_in_chain = false

func killed(id: int, z, bone: String) -> void:
	if not session.team.has(id): return
	var p: Dictionary = session.team[id]
	var t := now()
	p.streak = int(p.get("streak", 0)) + 1 if t - float(p.get("streak_t", 0.0)) < STREAK_T else 1
	p.streak_t = t
	p.best_streak = maxi(int(p.get("best_streak", 0)), int(p.streak))
	var special := 1
	if z.has_meta("sv_titan"): special = 12
	elif z.has_meta("sv_lucky"): special = 10
	elif z.has_meta("sv_armor"): special = 4
	elif z.has_meta("sv_x"): special = 3
	elif z.has_meta("sv_hunt"): special = 4 if z.has_meta("sv_charge") else 3
	var mult := 1.0 + minf(float(int(p.streak) - 1) * .1, 1.5)
	var head := bone == "head"
	if head: p.heads = int(p.get("heads", 0)) + 1
	p.points = int(p.get("points", 0)) + int((10.0 + (5.0 if head else 0.0)) * special * mult)
	p.salvage = int(p.get("salvage", 0)) + maxi(1, int(round((1.5 + (1.0 if head else 0.0)) * special * minf(mult, 1.6) * float(OMENS[omen][2]) * (1.0 + .2 * perk(id, "salv")) * .7)))
	p.meter = minf(100.0, float(p.get("meter", 0.0)) + (3.0 + special) * (1.0 + .3 * perk(id, "signal")))
	if perk(id, "steal") > 0 and int(p.hp) > 0: p.hp = mini(sv.MAX_HP, int(p.hp) + 4 * perk(id, "steal"))
	if perk(id, "adren") > 0: p.adren_t = t
	if perk(id, "burst") > 0 and not _in_chain:
		_in_chain = true
		_blast(id, z.position, 3.5, 45.0 * perk(id, "burst"), false)
		_in_chain = false
	if z.has_meta("sv_bloat"): burst_bloater(z, id)
	if task.get("kind", "") == "hunt" and int(task.get("target", -1)) == int(z.key): _task_done(id)

## A blast on the infected (and, `pieces`, on what is built; `squad`: on the survivors).
func _blast(id: int, at: Vector3, r: float, dmg: float, squad: bool, pieces := 0.0) -> void:
	ex_fx.rpc("burst", at + Vector3.UP * .8, Vector3(r, 0, 0))
	for k in sv.enemies.keys():
		var o = sv.enemies.get(k)
		if o == null or o.dead or o.hp <= 0: continue
		var d: float = o.position.distance_to(at)
		if d > r: continue
		var f := 1.0 - d / r * .6
		if session.team.has(id): sv.damage(id, k, "chest", o.position + Vector3.UP * 1.1, (o.position - at + Vector3.UP * .6).normalized(), dmg * f, 260.0 * f, 30.0 * f)
	if pieces > 0.0:
		for pid in sv.structures.pieces.keys():
			if not sv.structures.pieces.has(pid): continue
			var d2: float = sv.structures.transform_of(sv.structures.pieces[pid]).origin.distance_to(at)
			if d2 < r: sv.damage_piece(pid, pieces * (1.0 - d2 / r * .6), at, true)
	if squad:
		for m: int in session.team:
			var q: Dictionary = session.team[m]
			if int(q.hp) > 0 and (q.pos as Vector3).distance_to(at) < r: sv._hurt(m, int(dmg * (1.0 - (q.pos as Vector3).distance_to(at) / r * .6)), at)

## What reaches `id` of a blow.
func guard(id: int, hurt: int) -> int:
	return maxi(1, int(round(hurt * pow(.92, perk(id, "guard"))))) if hurt > 0 else hurt

## (host) Down: Second Wind, once a night.
func on_down(id: int) -> void:
	if perk(id, "wind") > 0 and not _winded.has(id):
		_winded[id] = true
		session.team[id].hp = 80
		session.personal(id, "Second Wind")
		ex_fx.rpc("heal", session.team[id].pos + Vector3.UP, Vector3.ZERO)

func wall_struck(piece_id: int, z) -> void:
	var by := int(sv.structures.pieces.get(piece_id, {}).get("o", 0))
	if perk(by, "thorns") > 0 and z != null and not z.dead: sv.damage(by, int(z.key), "chest", z.position + Vector3.UP, Vector3.UP, 12.0 * perk(by, "thorns"), 20.0, 1.0)

func built(id: int) -> void: _built[id] = int(_built.get(id, 0)) + 1

func piece_mul(id: int) -> float: return 1.0 + .25 * perk(id, "build")

# ---------------------------------------------------------------- the host's tick

func now() -> float: return Time.get_ticks_msec() / 1000.0

func tick(delta: float) -> void:
	overdrive = maxf(0.0, overdrive - delta)
	var t := now()
	for id: int in session.team:
		var p: Dictionary = session.team[id]
		if not p.has("perks"): new_member(id)
		if int(p.get("streak", 0)) > 0 and t - float(p.streak_t) > STREAK_T: p.streak = 0
		if int(p.hp) <= 0: on_down(id)
	_burn_wait -= delta
	if _burn_wait <= 0.0:
		_burn_wait = .5
		for k in _burning.keys():
			var z = sv.enemies.get(k)
			if z == null or z.dead or float(_burning[k][0]) < t:
				_burning.erase(k)
				continue
			_in_chain = true
			sv.damage(int(_burning[k][2]), k, "chest", z.position + Vector3.UP * 1.1, Vector3.UP, float(_burning[k][1]) * .5, 6.0, .5)
			_in_chain = false
			ex_fx.rpc("flame", z.position + Vector3.UP * .9, Vector3.ZERO)
		for k in _chilled.keys():
			var z2 = sv.enemies.get(k)
			if z2 == null or z2.dead: _chilled.erase(k)
			elif float(_chilled[k][0]) < t:
				z2.speed = float(_chilled[k][1])
				_chilled.erase(k)
		for n in range(_acid.size() - 1, -1, -1):
			if float(_acid[n][1]) < t:
				_acid.remove_at(n)
				continue
			for id: int in session.team:
				var q: Dictionary = session.team[id]
				if int(q.hp) > 0 and Vector2(q.pos.x - _acid[n][0].x, q.pos.z - _acid[n][0].z).length() < 1.7 and absf(q.pos.y - _acid[n][0].y) < 1.5: sv._hurt(id, 4, _acid[n][0])
	while not _shells.is_empty() and t >= float(_shells[0][0]):
		var s: Array = _shells.pop_front()
		_blast(int(s[2]), s[1], 6.5, 260.0, false)
	if sv.phase == "night":
		if omen == "iron":
			_iron_wait -= delta
			if _iron_wait <= 0.0:
				_iron_wait = 25.0
				sv._specials.push_front([0.0, "armored"])
	elif sv.phase == "day": _task_tick(delta)

func on_night_planned() -> void:
	match omen:
		"blood": sv._batch_size = int(ceil(sv._batch_size * 1.4))
		"swarm": sv._batch_size = sv._batch_size * 2
		"stampede":
			sv._batch_size = maxi(1, int(round(sv._batch_size * .75)))
			sv._kinds.clear()
			for j in 5: sv._kinds.append([sv.RUNNER_FIRST + j, 1.0])
			for j in 5: sv._kind_loads.append("res://assets/characters/zombies/z_%s.glb" % sv.INFECTED[sv.RUNNER_FIRST + j])
			for path in sv._kind_loads:
				if not ResourceLoader.has_cached(path): ResourceLoader.load_threaded_request(path)
	_iron_wait = 10.0
	_winded.clear()
	if not task.is_empty() and not bool(task.get("over", false)): task = {}

## The night's new ones, among the rest: what one spawned at random becomes (-1: what it was going to be).
func variant_for(kind: int) -> int:
	var n: int = sv.night
	var r := randf()
	# 0.92: all three from the third night on, more of them each night.
	if n < 3: return kind
	if r < minf(.03 + .005 * n, .07): return Specials.encode(sv.rng.randi_range(0, sv.STUDENT_FIRST - 1), SCREAMER)
	if r < minf(.1 + .008 * n, .18): return Specials.encode(sv.rng.randi_range(0, sv.STUDENT_FIRST - 1), SPITTER)
	if r < minf(.16 + .008 * n, .26): return Specials.encode(sv.rng.randi_range(0, sv.STUDENT_FIRST - 1), BLOATER)
	return kind

func on_dusk() -> void:
	# The omen the squad chose: the most votes (a tie: the host's, else the first).
	omen = "calm"
	if not omen_offer.is_empty():
		var v := [0, 0]
		for id: int in session.team:
			var k := int(session.team[id].get("omen_vote", -1))
			if k in [0, 1]: v[k] += 1
		var pick := 0 if v[0] > v[1] else (1 if v[1] > v[0] else maxi(int(session.team.get(1, {}).get("omen_vote", 0)), 0))
		omen = str(omen_offer[pick])
	omen_offer = []
	for id: int in session.team: session.team[id].omen_vote = -1

func on_dawn() -> void:
	var n: int = sv.night
	for id: int in session.team:
		var p: Dictionary = session.team[id]
		p.points = int(p.get("points", 0)) + 40 + 20 * n
		p.salvage = int(p.get("salvage", 0)) + int((8 + 3 * n) * float(OMENS[omen][2]))
		for k in perk(id, "nades") * 2: session.reward(id, "grenade")
		if session.is_bot(id): _bot_card(id)
		else: p.offer = deal(id)
		# A wounded squad is mended a little by the light.
		if int(p.hp) > 0: p.hp = mini(sv.MAX_HP, int(p.hp) + 60)
	omen_offer = []
	var keys: Array = OMENS.keys()
	keys.shuffle()
	for k in keys:
		if omen_offer.size() < 2 and k != omen: omen_offer.append(k)
	_task_wait = 12.0
	ex_dawn.rpc(n)

## Three cards: the rarer the later the night and the harder the omen.
func deal(id: int) -> Array:
	var out: Array = []
	var luck: float = clampf(.02 * sv.night + (float(OMENS[omen][2]) - 1.0) * .12, 0.0, .5)
	for n in 60:
		if out.size() >= 3: break
		var r := randf()
		var want := 2 if r < .05 + luck * .35 else (1 if r < .32 + luck else 0)
		var pool: Array = PERKS.keys().filter(func(k): return int(PERKS[k][2]) == want and perk(id, k) < int(PERKS[k][3]) and not k in out)
		if not pool.is_empty(): out.append(pool[randi() % pool.size()])
	return out

func _bot_card(id: int) -> void:
	var list: Array = deal(id).filter(func(k): return k in ["dmg", "guard", "head", "steal", "burst", "chain", "burn", "signal", "wind"])
	if list.is_empty(): list = ["dmg"]
	var perks: Dictionary = session.team[id].perks
	perks[list[0]] = mini(int(perks.get(list[0], 0)) + 1, int(PERKS[list[0]][3]))

# ---------------------------------------------------------------- what a player asks for (the host answers)

func ask(what: String, arg = null) -> void:
	if multiplayer.is_server(): _asked(1, what, arg)
	else: ex_ask.rpc_id(1, what, arg)

@rpc("any_peer", "reliable")
func ex_ask(what: String, arg) -> void:
	if multiplayer.is_server(): _asked(multiplayer.get_remote_sender_id(), what, arg)

func _asked(id: int, what: String, arg) -> void:
	if not session.team.has(id): return
	var p: Dictionary = session.team[id]
	if not p.has("perks"): return
	match what:
		"card":
			var offer: Array = p.get("offer", [])
			var n := int(arg)
			if n < 0 or n >= offer.size(): return
			var k := str(offer[n])
			p.perks[k] = mini(int(p.perks.get(k, 0)) + 1, int(PERKS[k][3]))
			p.offer = []
			print("SURVIVE_CARD %s takes %s (%d)" % [session.display_name(id), PERKS[k][0], int(p.perks[k])])
		"reroll":
			if (p.get("offer", []) as Array).is_empty(): return
			if int(p.get("rerolls", 0)) > 0: p.rerolls = int(p.rerolls) - 1
			elif int(p.salvage) >= REROLL: p.salvage = int(p.salvage) - REROLL
			else: return
			p.offer = deal(id)
		"omen":
			if sv.phase == "day" and int(arg) in [0, 1] and not omen_offer.is_empty(): p.omen_vote = int(arg)
		"forge":
			var w := str(arg)
			if not InteriorArsenal.WEAPONS.has(w): return
			var mk := int(p.forge.get(w, 0))
			if mk >= FORGE_COST.size() or int(p.salvage) < int(FORGE_COST[mk]): return
			p.salvage = int(p.salvage) - int(FORGE_COST[mk])
			p.forge[w] = mk + 1
			session.personal(id, "%s  Mk %d" % [InteriorArsenal.display_name(w), mk + 2])
			sv.stations.made()
		"elem":
			var parts := str(arg).split("/")
			if parts.size() != 2 or not ELEMENTS.has(parts[1]) or not InteriorArsenal.WEAPONS.has(parts[0]): return
			if str(p.elem.get(parts[0], "")) == parts[1] or int(p.salvage) < int(ELEMENTS[parts[1]][1]): return
			p.salvage = int(p.salvage) - int(ELEMENTS[parts[1]][1])
			p.elem[parts[0]] = parts[1]
			session.personal(id, "%s: %s rounds" % [InteriorArsenal.display_name(parts[0]), ELEMENTS[parts[1]][0]])
			sv.stations.made()
		"call":
			if int(p.hp) <= 0 or not arg is Array or (arg as Array).size() < 2: return
			_call_in(id, str(arg[0]), arg[1])

func _call_in(id: int, which: String, at) -> void:
	if not CALLS.has(which) or not at is Vector3 or not (at as Vector3).is_finite(): return
	var p: Dictionary = session.team[id]
	if float(p.get("meter", 0.0)) < float(CALLS[which][2]): return
	p.meter = float(p.meter) - float(CALLS[which][2])
	match which:
		"barrage":
			for n in 8:
				var off := Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)) if n > 0 else Vector3.ZERO
				var g: Vector3 = sv.forest.ground((at as Vector3) + off)
				if sv.structures.in_area(g) and absf((at as Vector3).y - g.y) > 1.2: g.y = (at as Vector3).y
				_shells.append([now() + 2.2 + n * .45, g, id])
			ex_fx.rpc("shells", at, Vector3.ZERO)
		"surgeon":
			for m: int in session.team:
				var q: Dictionary = session.team[m]
				if (q.pos as Vector3).distance_to(p.pos) > 16.0: continue
				if int(q.hp) <= 0: p.revives = int(p.revives) + 1
				q.hp = mini(sv.MAX_HP, maxi(int(q.hp), 0) + 80)
				ex_fx.rpc("heal", (q.pos as Vector3) + Vector3.UP, Vector3.ZERO)
		"overdrive":
			overdrive = 12.0
			ex_fx.rpc("overdrive", p.pos, Vector3.ZERO)
	print("SURVIVE_CALL %s by %s" % [which, session.display_name(id)])

# ---------------------------------------------------------------- the new infected (host)

## True when the mode moves this one itself this tick.
func special_tick(z, target: Vector3, d: float, id: int, _delta: float) -> bool:
	if not z.has_meta("sv_x"): return false
	var t := now()
	var kind := int(z.get_meta("sv_x"))
	match kind:
		SPITTER:
			if t < float(z.get_meta("x_busy", 0.0)):
				z.velocity = Vector3.ZERO
				z.pose("dual_heavy")
				if not bool(z.get_meta("x_thrown", true)) and t > float(z.get_meta("x_busy")) - .5:
					z.set_meta("x_thrown", true)
					_spit(z, target)
				return true
			if d < 21.0 and t > float(z.get_meta("x_next", 0.0)) and z.vault_time < 0 and z.stun <= 0.0:
				z.set_meta("x_next", t + randf_range(2.0, 3.25))
				z.set_meta("x_busy", t + 1.1)
				z.set_meta("x_thrown", false)
				z.rotation.y = atan2(-(target.x - z.position.x), -(target.z - z.position.z))
				z.path.clear()
				return true
			if d < 9.0 and z.vault_time < 0:
				# (It keeps its distance: back, its face to them.)
				z.velocity = Vector3.ZERO
				z.pose("idle_hurt")
				z.rotation.y = lerp_angle(z.rotation.y, atan2(-(target.x - z.position.x), -(target.z - z.position.z)), .2)
				return d > 3.0
		SCREAMER:
			if t < float(z.get_meta("x_busy", 0.0)):
				z.velocity = Vector3.ZERO
				z.pose("alert")
				return true
			if d < 30.0 and t > float(z.get_meta("x_next", 0.0)) and z.vault_time < 0 and z.stun <= 0.0:
				z.set_meta("x_next", t + 15.0)
				z.set_meta("x_busy", t + 2.1)
				ex_fx.rpc("scream", z.position + Vector3.UP * 1.5, Vector3.ZERO)
				for o in sv.enemies.values():
					if o == z or o.dead or o.position.distance_to(z.position) > 45.0 or o.has_meta("sv_boss"): continue
					o.speed = minf(o.speed * 1.3, 5.2)
				if sv.phase == "night":
					# (0.92: screamers come from the third night, so their call keeps to the night's cap.)
					var room: int = sv._cap() - sv._pending
					for o in sv.enemies.values():
						if not o.dead and o.hp > 0: room -= 1
					var c: Vector3 = sv._spawn_point(atan2(z.position.z - sv.origin.z, z.position.x - sv.origin.x), [])
					if c.is_finite():
						for i in mini(3, room):
							sv._pending += 1
							sv._spawn_q.append(sv._batch_one.bind(c, i))
				return true
		BLOATER:
			if d < 2.2:
				sv.damage(id, int(z.key), "chest", z.position + Vector3.UP, Vector3.UP, 5000.0, 60.0, 0.0)
				return true
	return false

func _spit(z, target: Vector3) -> void:
	var from: Vector3 = z.position + Vector3.UP * 1.5
	var to: Vector3 = target + Vector3(randf_range(-.7, .7), 0, randf_range(-.7, .7))
	var secs := clampf(from.distance_to(to) / 13.0, .5, 1.6)
	ex_glob.rpc(from, to, secs)
	get_tree().create_timer(secs, false).timeout.connect(func() -> void:
		if not is_inside_tree(): return
		_acid.append([to, now() + 4.0])
		for m: int in session.team:
			var q: Dictionary = session.team[m]
			if int(q.hp) > 0 and (q.pos as Vector3).distance_to(to) < 1.9: sv._hurt(m, 16, to)
		for pid in sv.structures.pieces.keys():
			if sv.structures.pieces.has(pid) and sv.structures.transform_of(sv.structures.pieces[pid]).origin.distance_to(to) < 2.6: sv.damage_piece(pid, 45.0, from, true))

func burst_bloater(z, by: int) -> void:
	if z.has_meta("x_burst"): return
	z.set_meta("x_burst", true)
	_in_chain = true
	_blast(by, z.position, 5.0, 120.0, false, 180.0)
	_in_chain = false
	for m: int in session.team:
		var q: Dictionary = session.team[m]
		if int(q.hp) > 0 and (q.pos as Vector3).distance_to(z.position) < 5.0: sv._hurt(m, 45, z.position)
	_acid.append([z.position, now() + 5.0])
	ex_puddle.rpc(z.position, 5.0)

## (every game) One of them made: what it is told by.
static func dress(z, variant: int) -> void:
	z.set_meta("sv_x", variant)
	if variant == BLOATER: z.set_meta("sv_bloat", true)
	var colour: Color = {SPITTER: Color(.62, .95, .22), SCREAMER: Color(1.0, .25, .18), BLOATER: Color(1.0, .55, .12)}[variant]
	var m := StandardMaterial3D.new()
	m.albedo_color = colour.darkened(.35)
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = 1.1
	m.roughness = .25
	var spots: Array = {SPITTER: [["head", Vector3(0, .06, .09), .05], ["neck", Vector3(.05, .04, .05), .05], ["neck", Vector3(-.05, .04, .05), .045], ["chest", Vector3(.1, .14, .12), .055], ["chest", Vector3(-.09, .18, .12), .05]],
		SCREAMER: [["neck", Vector3(0, .03, .06), .07], ["head", Vector3(0, .05, .1), .04], ["chest", Vector3(0, .2, .13), .04]],
		BLOATER: [["spine", Vector3(0, .05, .13), .17], ["chest", Vector3(.12, .05, .1), .13], ["chest", Vector3(-.12, .08, .09), .12], ["hips", Vector3(0, .02, .12), .14], ["chest", Vector3(0, .12, -.15), .15], ["upper_arm.L", Vector3(0, .1, 0), .08], ["thigh.R", Vector3(.02, .15, .05), .09]]}[variant]
	if z.skeleton == null: return
	for s: Array in spots:
		if z.skeleton.find_bone(str(s[0])) < 0: continue
		var hold := BoneAttachment3D.new()
		hold.bone_name = str(s[0])
		z.skeleton.add_child(hold)
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = float(s[2])
		sp.height = float(s[2]) * 1.8
		sp.radial_segments = 10
		sp.rings = 5
		mi.mesh = sp
		mi.material_override = m
		mi.position = s[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hold.add_child(mi)

static func stats(z, variant: int) -> void:
	match variant:
		SPITTER:
			z.hp = 130.0
			z.speed = 2.6
			z.set_meta("x_next", Time.get_ticks_msec() / 1000.0 + randf_range(1.0, 3.0))
		SCREAMER:
			z.hp = 110.0
			z.speed = 3.0
		BLOATER:
			z.hp = 340.0
			z.speed = 1.7
			z.nerve = 1.0

# ---------------------------------------------------------------- the day's task (host)

func _task_tick(delta: float) -> void:
	if task.is_empty() or bool(task.get("over", false)):
		if sv.night < 1 or bool(task.get("over", false)): return
		_task_wait -= delta
		if _task_wait > 0.0: return
		_new_task()
		return
	match str(task.kind):
		"mast":
			var at: Vector3 = task.spots[0]
			var there := false
			for id: int in session.team:
				if int(session.team[id].hp) > 0 and not session.is_bot(id) and (session.team[id].pos as Vector3).distance_to(at) < 8.0: there = true
			if there:
				task.t = float(task.t) + delta
				_task_spawn -= delta
				if _task_spawn <= 0.0:
					_task_spawn = 3.6
					var a := randf() * TAU
					var g: Vector3 = sv.ground(sv.forest.to_world(Vector2(at.x - sv.origin.x, at.z - sv.origin.z) + Vector2(cos(a), sin(a)) * 26.0) + Vector3.UP)
					if g.is_finite(): sv._spawn_kind(g, sv._pick_kind() if not sv._kinds.is_empty() else sv.rng.randi_range(0, sv.STUDENT_FIRST - 1))
				if float(task.t) >= 40.0: _task_done(0)
		"hunt":
			var z = sv.enemies.get(int(task.target))
			if z == null or z.dead: _task_done(0)
			else: task.spots = [z.position]

func _new_task(want := "") -> void:
	var kinds: Array = TASKS.keys()
	var kind: String = want if TASKS.has(want) else kinds[maxi(sv.night - 1, 0) % kinds.size()]
	var marks: Array = sv.forest.landmarks.duplicate()
	marks.shuffle()
	task = {"kind": kind, "spots": [], "done": 0, "t": 0.0, "over": false, "target": -1, "opened": []}
	match kind:
		"cache":
			for n in 3: task.spots.append(sv.forest.to_world((marks[n].at as Vector2) + Vector2.from_angle(randf() * TAU) * 6.5))
			for at: Vector3 in task.spots:
				for i in 3:
					var g: Vector3 = sv.ground(at + Vector3(randf_range(-5, 5), 1.0, randf_range(-5, 5)))
					if g.is_finite(): sv.later(func() -> void: sv.spawn_exact(g, true, false, sv.rng.randi_range(0, sv.STUDENT_FIRST - 1)))
		"mast": task.spots.append(sv.forest.to_world((marks[0].at as Vector2) + Vector2.from_angle(randf() * TAU) * 7.0))
		"hunt":
			var g2: Vector3 = sv.ground(sv.forest.to_world((marks[0].at as Vector2) + Vector2(6, 6)) + Vector3.UP)
			if not g2.is_finite():
				task = {}
				return
			var z = sv._spawn_kind(g2, Specials.encode(sv.rng.randi_range(0, sv.STUDENT_FIRST - 1), Specials.ARMORED))
			if z == null:
				task = {}
				return
			z.hp = 900.0
			task.target = int(z.key)
			task.spots = [g2]
			for i in 4: sv._spawn_kind(g2 + Vector3(randf_range(-4, 4), .1, randf_range(-4, 4)), sv.RUNNER_FIRST + sv.rng.randi_range(0, 4))
	sv._cue("task", task.spots[0])
	print("SURVIVE_TASK %s at %s" % [kind, str(task.spots)])

## (host) A cache in reach of `at`: its number, -1 none.
func cache_near(at: Vector3) -> int:
	if str(task.get("kind", "")) != "cache" or bool(task.get("over", false)): return -1
	for n in (task.spots as Array).size():
		if not n in (task.opened as Array) and at.distance_to(task.spots[n]) < 2.3: return n
	return -1

func open_cache(id: int, n: int) -> void:
	if str(task.get("kind", "")) != "cache" or n in (task.opened as Array) or n < 0 or n >= (task.spots as Array).size(): return
	if (session.team[id].pos as Vector3).distance_to(task.spots[n]) > 3.0: return
	(task.opened as Array).append(n)
	task.done = int(task.done) + 1
	var p: Dictionary = session.team[id]
	p.salvage = int(p.salvage) + 20
	for k in 3: sv._loot((task.spots[n] as Vector3) + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)), true)
	session.give_item(id, InteriorItems.random_drop(sv.rng, 1))
	session.personal(id, "Cache %d of 3   •   +20 salvage" % int(task.done))
	if int(task.done) >= 3: _task_done(id)

func _task_done(_id: int) -> void:
	if bool(task.get("over", false)): return
	task.over = true
	for m: int in session.team:
		var p: Dictionary = session.team[m]
		p.salvage = int(p.salvage) + 40
		p.points = int(p.points) + 150
		match str(task.kind):
			"mast": p.meter = 100.0
			"cache": p.rerolls = int(p.get("rerolls", 0)) + 1
			"hunt":
				if not session.is_bot(m) and (p.get("offer", []) as Array).is_empty(): p.offer = deal(m)
		session.personal(m, "%s: done   •   +40 salvage%s" % [TASKS[str(task.kind)], {"mast": "   •   call-ins charged", "cache": "   •   a redeal", "hunt": "   •   a card"}[str(task.kind)]])
	sv._cue("taskdone", task.spots[0] if not (task.spots as Array).is_empty() else sv.origin)

# ---------------------------------------------------------------- what every game is told and draws

func pack() -> Array: return [omen, omen_offer, overdrive, task]
func apply(s: Array) -> void:
	if s.size() < 4: return
	omen = str(s[0])
	omen_offer = s[1]
	overdrive = float(s[2])
	task = s[3]

## (every game) The night survived: the career's experience.
@rpc("authority", "call_local", "reliable")
func ex_dawn(n: int) -> void:
	var xp := 60 + 25 * n
	var r := Career.earn(xp)
	Career.best("best_night", n)
	Career.add("nights", 1)
	if sv.hud != null and sv.hud.get("ex") != null: sv.hud.ex.earned(xp, r)

@rpc("authority", "call_local", "unreliable")
func ex_fx(kind: String, at: Vector3, b: Vector3) -> void:
	var fx := InteriorGunFx.of(session.main)
	if fx == null: return
	match kind:
		"arc":
			for n in 6:
				var a := at.lerp(b, n / 6.0) + Vector3(randf_range(-.2, .2), randf_range(-.2, .2), randf_range(-.2, .2))
				var c := at.lerp(b, (n + 1) / 6.0)
				fx._spawn(false, (a + c) * .5, (c - a).normalized() * .5, 0, 0, .02, .02, .16, Color(.55, .8, 1.0), 1.0, 2.0, 5.0, a.distance_to(c) * .9)
			fx._burst(b, 2.0, .06)
		"shock":
			for n in 8: fx._spawn(false, at, InteriorGunFx._cone(Vector3.UP, 1.6) * randf_range(1, 4), 2.0, 2.0, .012, .006, .25, Color(.55, .8, 1.0), 1.0, 2.0, 4.0, .03)
		"burst":
			fx._spawn(false, at, Vector3.ZERO, 0, 0, .3, b.x * .9, .12, Color(1.0, .6, .25), 1.0, 5.0, 3.0)
			fx._spawn(false, at, Vector3.ZERO, 0, 0, .3, b.x * 1.6, .28, Color(1.0, .55, .2), .7, 1.0, 2.0)
			for n in 10: fx._spawn(true, at, InteriorGunFx._cone(Vector3.UP, 1.4) * randf_range(1.5, 6), -.1, 2.6, .2, 1.3, randf_range(.8, 1.8), Color(.32, .28, .25), .6, 3.0, 1.0, 0.0, randf_range(-1, 1))
			for n in 18: fx._spawn(false, at, InteriorGunFx._cone(Vector3.UP, 1.5) * randf_range(3, 12), 9.8, .6, .02, .008, randf_range(.3, .8), Color(1.0, .6, .25), 1.0, 2.0, 3.0, .02)
			fx._burst(at, 5.0, .12)
			fx._play("blast_%d" % (1 + randi() % 2), at, 3.0, 12.0, 220.0, randf_range(.8, 1.0))
		"flame":
			for n in 4: fx._spawn(false, at + Vector3(randf_range(-.2, .2), randf_range(-.4, .5), randf_range(-.2, .2)), Vector3(0, randf_range(.8, 1.8), 0), 0, 1.0, .14, .04, randf_range(.3, .6), Color(1.0, .45, .12), .8, 0.0, 2.2)
		"heal":
			for n in 14: fx._spawn(false, at + Vector3(randf_range(-.4, .4), randf_range(-.8, .4), randf_range(-.4, .4)), Vector3(0, randf_range(.4, 1.2), 0), 0, .6, .03, .01, randf_range(.6, 1.2), Color(.5, 1.0, .6), .9, 0.0, 2.0)
		"overdrive":
			fx.ui("ui_rank", -7.0, 1.2)
		"shells":
			for n in 8: fx._due.append([fx.now + 1.2 + n * .45, "whiz_%d" % (1 + n % 3), at, 4.0, 14.0, 200.0, .5])
		"scream":
			var a := AudioStreamPlayer3D.new()
			a.stream = _scream(1 + randi() % 3)
			a.unit_size = 16.0
			a.max_distance = 160.0
			a.volume_db = 8.0
			a.pitch_scale = 1.25
			sv.add_child(a)
			a.global_position = at
			a.play()
			a.finished.connect(a.queue_free)
			for n in 3: fx._spawn(false, at, Vector3.ZERO, 0, 0, .4, 9.0 + n * 3.0, .5 + n * .18, Color(1.0, .3, .2), .35, 1.0, 1.2)

@rpc("authority", "call_local", "reliable")
func ex_glob(from: Vector3, to: Vector3, secs: float) -> void:
	if _glob_mesh == null:
		var sp := SphereMesh.new()
		sp.radius = .13
		sp.height = .26
		sp.radial_segments = 10
		sp.rings = 5
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(.4, .7, .12)
		m.emission_enabled = true
		m.emission = Color(.6, .95, .2)
		m.emission_energy_multiplier = 1.8
		sp.material = m
		_glob_mesh = sp
	var mi := MeshInstance3D.new()
	mi.mesh = _glob_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = from
	_globs.append([mi, from, to, 0.0, secs])

## (1.01) The screams kept once loaded (each was read from disk again).
static var _screams := {}
static func _scream(n: int) -> AudioStream:
	if not _screams.has(n): _screams[n] = load("res://assets/audio/zombies/scream_%d.ogg" % n)
	return _screams[n]

@rpc("authority", "call_local", "reliable")
func ex_puddle(at: Vector3, secs: float) -> void:
	_puddle_nodes.append([_puddle(at), now() + secs])

## (1.01: one disc and one material for every puddle: each was a new mesh and material, 1.7 ms a puddle.)
static var _disc: CylinderMesh
static var _disc_mat: StandardMaterial3D

func _puddle(at: Vector3) -> Node3D:
	var mi := MeshInstance3D.new()
	if _disc == null:
		_disc = CylinderMesh.new()
		_disc.top_radius = 1.7
		_disc.bottom_radius = 1.7
		_disc.height = .02
		_disc.radial_segments = 20
		_disc.rings = 1
		_disc_mat = StandardMaterial3D.new()
		_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_disc_mat.albedo_color = Color(.35, .6, .1, .55)
		_disc_mat.emission_enabled = true
		_disc_mat.emission = Color(.5, .85, .15)
		_disc_mat.emission_energy_multiplier = .7
		_disc_mat.roughness = .1
	mi.mesh = _disc
	mi.material_override = _disc_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var g: Vector3 = sv.ground(at + Vector3.UP * .8)
	mi.global_position = (g if g.is_finite() else at) + Vector3.UP * .03
	return mi

func frame(delta: float) -> void:
	var me: int = session.local_id()
	var p: Dictionary = session.team.get(me, {})
	# The cards changed, or the forge: the gun's figures worked out again.
	var sig := str(p.get("perks", {})) + str(p.get("forge", {}))
	if sig != _tuned:
		_tuned = sig
		session.main.story.gun.refit()
	_adren_on = perk(me, "adren") > 0 and int(p.get("streak", 0)) > 0
	for n in range(_globs.size() - 1, -1, -1):
		var g: Array = _globs[n]
		g[3] = float(g[3]) + delta
		var k := clampf(float(g[3]) / float(g[4]), 0.0, 1.0)
		(g[0] as Node3D).global_position = (g[1] as Vector3).lerp(g[2], k) + Vector3.UP * (k * (1.0 - k) * 4.0 * (1.0 + (g[1] as Vector3).distance_to(g[2]) * .12))
		if k >= 1.0:
			var fx := InteriorGunFx.of(session.main)
			if fx != null:
				for i in 14: fx._spawn(true, (g[2] as Vector3) + Vector3.UP * .1, InteriorGunFx._cone(Vector3.UP, 1.0) * randf_range(1, 4), 9.8, .6, .05, .02, randf_range(.4, .8), Color(.42, .7, .14), .95, 4.0, 1.0)
				fx._play("hit_water_%d" % (1 + randi() % 4), g[2], 0.0, 6.0, 80.0, .75)
			_puddle_nodes.append([_puddle(g[2]), now() + 4.0])
			(g[0] as Node).queue_free()
			_globs.remove_at(n)
	for n in range(_puddle_nodes.size() - 1, -1, -1):
		if now() > float(_puddle_nodes[n][1]):
			(_puddle_nodes[n][0] as Node).queue_free()
			_puddle_nodes.remove_at(n)
	_task_frame()
	_omen_frame(delta)

## The omen's look, laid over the mode's own light each frame (survive.gd `_light` has just set it).
func _omen_frame(delta: float) -> void:
	var on: bool = sv.phase in ["dusk", "night"]
	_omen_k = move_toward(_omen_k, 1.0 if on else 0.0, delta * .25)
	var k: float = _omen_k * sv.light_k
	# (0.92: no floodlight burns, and none draws the infected.)
	if sv.defences != null: sv.defences.blackout = omen == "dark" and k > .05
	var env: Environment = sv._env
	match omen:
		"blood":
			sv._sun.light_color = sv._sun.light_color.lerp(Color(.95, .22, .14), k)
			sv._sun.light_energy *= 1.0 + .7 * k
			env.fog_light_color = env.fog_light_color.lerp(Color(.12, .016, .014), k)
		"fog":
			env.fog_density = lerpf(env.fog_density, .075, k)
			env.fog_light_color = env.fog_light_color.lerp(Color(.09, .1, .11), k)
		"storm":
			env.fog_density = lerpf(env.fog_density, .03, k)
		"dark":
			if sv.cabin != null and sv.cabin.has_method("set_lit") and k > .05: sv.cabin.set_lit(0.0)
	_storm(omen == "storm" and k > .1, delta)

func _storm(on: bool, delta: float) -> void:
	if on and _rain == null:
		_rain = GPUParticles3D.new()
		_rain.amount = 2600 if not session.main.mobile else 500
		_rain.lifetime = .9
		_rain.local_coords = false
		_rain.visibility_aabb = AABB(Vector3(-30, -25, -30), Vector3(60, 50, 60))
		var q := QuadMesh.new()
		q.size = Vector2(.006, .42)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(.6, .68, .78, .2)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		q.material = m
		_rain.draw_pass_1 = q
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(22, 1, 22)
		pm.direction = Vector3(.12, -1, .05)
		pm.spread = 2.0
		pm.initial_velocity_min = 17.0
		pm.initial_velocity_max = 22.0
		pm.gravity = Vector3(0, -6, 0)
		_rain.process_material = pm
		_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_rain)
	if _rain != null:
		_rain.emitting = on
		_rain.visible = on
		var cam := get_viewport().get_camera_3d()
		if cam != null: _rain.global_position = cam.global_position + Vector3.UP * 11.0
	if not on:
		_bolt_light.visible = false
		return
	_bolt_wait -= delta
	if _bolt_wait <= 0.0:
		_bolt_wait = randf_range(5.0, 14.0)
		_bolt_t = 0.0
		_bolt_light.rotation = Vector3(randf_range(-1.2, -.5), randf() * TAU, 0)
		var fx := InteriorGunFx.of(session.main)
		if fx != null:
			var away := randf_range(.4, 2.6)
			fx._due.append([fx.now + away, "far_heavy_%d" % (1 + randi() % 2), session.main.player.global_position + Vector3(randf_range(-60, 60), 40, randf_range(-60, 60)), 10.0 - away * 2.0, 60.0, 900.0, randf_range(.3, .45)])
	if _bolt_t >= 0.0:
		_bolt_t += delta
		var e := exp(-_bolt_t * 9.0) + (.8 * exp(-(_bolt_t - .16) * 12.0) if _bolt_t > .16 else 0.0)
		_bolt_light.visible = e > .02
		_bolt_light.light_energy = 2.6 * e
		if _bolt_t > .8: _bolt_t = -1.0

## The task's things in the world (a mast, the caches) and its mark.
func _task_frame() -> void:
	var kind := str(task.get("kind", "")) if sv.phase == "day" and not bool(task.get("over", false)) else ""
	var spots: Array = task.get("spots", [])
	if kind == "mast" and _mast == null and not spots.is_empty():
		_mast = Node3D.new()
		add_child(_mast)
		_mast.global_position = spots[0]
		var kit := InteriorBoxKit.new()
		for c in [Vector2(-.4, -.4), Vector2(.4, -.4), Vector2(-.4, .4), Vector2(.4, .4)]: kit.box(Vector3(.06, 9.0, .06), Transform3D(Basis.IDENTITY, Vector3(c.x, 4.5, c.y)))
		for i in 12:
			for s in 4: kit.box(Vector3(.85, .04, .04), Transform3D(Basis(Vector3.UP, PI * .5 * s) * Basis(Vector3.BACK, .5 * (1 if i % 2 == 0 else -1)), Vector3(0, .5 + i * .72, 0) + Basis(Vector3.UP, PI * .5 * s) * Vector3(0, 0, .4)))
		kit.box(Vector3(.7, .9, .5), Transform3D(Basis.IDENTITY, Vector3(.9, .45, 0)))
		var mi := MeshInstance3D.new()
		mi.mesh = kit.commit()
		mi.material_override = sv.structures.mats.steel
		_mast.add_child(mi)
	elif kind != "mast" and _mast != null:
		_mast.queue_free()
		_mast = null
	var want: int = spots.size() if kind == "cache" else 0
	if _cache_nodes.size() != want:
		for n in _cache_nodes: n.queue_free()
		_cache_nodes.clear()
		for at: Vector3 in (spots if want > 0 else []):
			var n := Node3D.new()
			add_child(n)
			n.global_position = at
			var scene: PackedScene = load("res://assets/models/canal/wooden_crate_01/wooden_crate_01.gltf")
			if scene != null:
				var c := scene.instantiate() as Node3D
				n.add_child(c)
			sv.Shine.apply(n, true, Vector3(0, .9, 0), .6)
			_cache_nodes.append(n)
	if kind == "" or sv.hud == null: return
	for n in spots.size():
		if kind == "cache" and n in (task.get("opened", []) as Array):
			(_cache_nodes[n] as Node3D).visible = false
			continue
		var words: String = {"cache": "Cache", "mast": "Radio mast  %d%%" % int(float(task.get("t", 0.0)) / 40.0 * 100.0), "hunt": "Marked"}[kind]
		sv.hud.live_markers.append([(spots[n] as Vector3) + Vector3.UP * (1.2 if kind != "hunt" else 2.2), words, Color(.98, .78, .4), INF])

# ---------------------------------------------------------------- the end: awards

func final_screen(box: Control) -> void:
	box.add_child(SleepType.label("Night %d" % maxi(sv.night, 1), SleepType.serif(), 50, SleepType.BONE))
	var best_was := Career.stat("best_night")
	var rows: Array = []
	for spec in [["Most kills", "kills"], ["Sharpshooter", "heads"], ["Longest streak", "best_streak"], ["Lifesaver", "revives"], ["Most salvage", "salvage"]]:
		var who := 0
		var top := 0
		for id: int in session.team:
			if int(session.team[id].get(spec[1], 0)) > top:
				top = int(session.team[id].get(spec[1], 0))
				who = id
		if who != 0: rows.append([spec[0], session.display_name(who), top])
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 12)
	box.add_child(grid)
	for r: Array in rows:
		var card := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(.08, .07, .06, .9)
		st.border_color = Color(SleepType.SODIUM, .6)
		st.border_width_top = 2
		st.set_content_margin_all(12)
		card.add_theme_stylebox_override("panel", st)
		var v := VBoxContainer.new()
		card.add_child(v)
		v.add_child(SleepType.kicker(str(r[0]), 13, SleepType.SODIUM, 2))
		v.add_child(SleepType.label(str(r[1]), SleepType.text(600), 18, SleepType.BONE))
		v.add_child(SleepType.label(str(r[2]), SleepType.mono(), 22, SleepType.BONE))
		grid.add_child(card)
	sv.hud.board_into(box)
	if not ended:
		ended = true
		var me: Dictionary = session.team.get(session.local_id(), {})
		var xp := int(me.get("points", 0)) / 6 + 40
		var r := Career.earn(xp)
		Career.add("games", 1)
		Career.add("kills", int(me.get("kills", 0)))
		Career.add("heads", int(me.get("heads", 0)))
		Career.best("best_night", sv.night)
		Career.save()
		sv.set_meta("xp_line", "+%d XP   •   Rank %d%s" % [xp, int(r[1]), ("  (was %d)" % int(r[0])) if int(r[1]) > int(r[0]) else ""])
		sv.set_meta("best_line", "Best night: %d%s" % [Career.stat("best_night"), "  (new)" if sv.night > best_was else ""])
		var fx := InteriorGunFx.of(session.main)
		if fx != null: fx.ui("ui_rank" if int(r[1]) > int(r[0]) else "ui_card", -6.0)
	box.add_child(SleepType.label("%s     %s" % [str(sv.get_meta("xp_line", "")), str(sv.get_meta("best_line", ""))], SleepType.mono(1), 16, SleepType.BONE))
