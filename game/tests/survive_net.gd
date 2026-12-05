extends SceneTree
## Survive the Night (0.85): five real games on this PC (one host, four joining by address), no squad AI.
##   host:  godot --headless --path game --script res://tests/survive_net.gd -- --role=host [--peers=4]
##   peer:  godot --headless --path game --script res://tests/survive_net.gd -- --role=peer --n=<1..4>
## The host checks (SURVIVE NET lines): everyone in, pieces placed by the host and by the peers seen everywhere, the
## peers' pieces paid from their own stock, two peers on the same socket at the same moment (one gets it, the other
## keeps its piece), a gate opened by a peer for everyone, the vote waiting for every human, a peer leaving during the
## vote (the count drops and the night starts), the dawn timer only at night. The peers report what they see.
var game
var session
var role := "host"
var n := 0
var peers := 4
var failed: Array = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SURVIVE NET %s %s %s" % [role, label, ok])

func wait_until(cond: Callable, secs: float) -> bool:
	var until := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < until:
		if cond.call(): return true
		await process_frame
	return cond.call()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.trim_prefix("--role=")
		elif a.begins_with("--n="): n = int(a.trim_prefix("--n="))
		elif a.begins_with("--peers="): peers = int(a.trim_prefix("--peers="))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	if role == "host": await host()
	else: await peer()

func host() -> void:
	session.host()
	session.set_kind("survive")
	check(await wait_until(func(): return session.team.size() == peers + 1, 90.0), "all %d joined" % (peers + 1))
	await wait_until(func(): return session.waiting_count() == 0, 20.0)
	session.start_game()
	check(await wait_until(func(): return session.active and session.network_ready.size() == session.team.size(), 60.0), "everyone's game is up")
	var sv = session.mission
	check(sv.phase == "day", "daylight")
	# A piece from the host, seen by the peers (they say so).
	var st = sv.structures
	session.team[1].pos = st.cell_centre(8, 0, 0) + Vector3(0, .1, -4)
	check(sv.try_place(1, {"t": "wall", "i": 8, "j": 0, "l": 0, "r": 0}) == "", "host placed a wall")
	# The peers place theirs (sv_place); two of them aim at the same socket on purpose. (They stand by the sockets: the
	# host's own record of where each one is, as walking there would leave it.)
	_stand_peers(st.cell_centre(11, clear_j(st), 0) + Vector3(0, .1, -4))
	# (Every peer's test listening first: the last to come in sets its hook a moment after its game is up.)
	await create_timer(4.0).timeout
	sv.sv_note.rpc("place")
	check(await wait_until(func(): return st.count() >= 1 + peers - 1, 25.0), "the peers' pieces arrived (%d)" % st.count())
	var by: Dictionary = {}
	for id in st.pieces: by[int(st.pieces[id].o)] = int(by.get(int(st.pieces[id].o), 0)) + 1
	var spent := 0
	for id: int in session.team:
		if id == 1: continue
		spent += 30 - int(session.team[id].pieces.wall)
	check(spent == peers - 1, "each peer paid for its own (%d spent by %d peers, one lost the race)" % [spent, peers])
	# A gate (two peers' sections) opened by a peer.
	sv.survive_debug(1, "walls gate 1 squad")
	_stand_peers(st.cell_centre(6, 4, 0) + Vector3(0, .1, -3))
	sv.sv_note.rpc("gate")
	check(await wait_until(func():
		for id in st.pieces:
			if str(st.pieces[id].t) == "gate_l" and bool(st.pieces[id].get("open", false)): return true
		return false, 45.0), "a peer opened the gate")
	# The vote: the host and three peers vote; one keeps out; then it leaves: the night starts.
	sv.vote(true)
	sv.sv_note.rpc("vote")
	await wait_until(func(): return sv.votes_in() >= peers, 60.0)
	check(sv.phase == "day" and sv.votes_in() == peers and sv.votes_needed() == peers + 1, "the vote waits for every human (%d of %d)" % [sv.votes_in(), sv.votes_needed()])
	sv.sv_note.rpc("leave")
	check(await wait_until(func(): return session.team.size() == peers, 20.0), "the holdout left")
	check(await wait_until(func(): return sv.phase in ["dusk", "night"], 10.0), "the requirement dropped and the night began")
	check(await wait_until(func(): return sv.phase == "night", 30.0), "night")
	# 0.86: the wave's own and the new defences, seen in every game.
	session.harmless = true
	sv.survive_debug(1, "infinite")
	var stand: Vector3 = sv.origin + Vector3(0, .7, 0)
	session.team[1].pos = stand
	game.player.global_position = stand
	sv.survive_debug(1, "titan far")
	sv.survive_debug(1, "lucky far")
	sv.survive_debug(1, "armored 2 far")
	# 0.93: the five new ones (hunters.gd).
	for w in ["iron", "climber", "charger", "burrower", "breaker"]: sv.survive_debug(1, "%s 1 far" % w)
	var placed_sentry := false
	for i in range(-6, 7):
		for j in range(-6, 7):
			if placed_sentry: break
			var c: Vector3 = st.cell_centre(i, j, 0)
			if c.distance_to(sv.origin) < 12.0: continue
			session.team[1].pos = c + Vector3(1.5, .7, 0)
			placed_sentry = sv.try_place(1, {"t": "sentry", "i": i, "j": j, "l": 0, "r": 0}) == ""
	session.team[1].pos = stand
	check(placed_sentry, "a sentry gun placed")
	# 0.92: its rounds are the host's, seen on every game.
	for pid in st.pieces:
		if str(st.pieces[pid].t) == "sentry": sv.defences.ammo[pid] = [45, 33, 0.0]
	check(sv.supply.drop_now() > 0, "a supply drop let go")
	await create_timer(1.0).timeout
	sv.sv_note.rpc("specials")
	await create_timer(8.0).timeout
	# 0.87: building seen in every game: a stair tower to a wall three high and a level taller, a ladder, a wall upgraded
	# to stone, a floodlight a peer takes down, a peer's ping; then the dawn report on every game.
	var b := Vector2i(99, 99)
	for i in range(-12, 13):
		for j in range(-12, 13):
			if b.x != 99: break
			if st.cell_centre(i, j, 0).distance_to(sv.origin) < 14.0: continue
			var ok := true
			for q: Dictionary in [{"t": "wall", "i": i, "j": j, "l": 0, "r": 0}, {"t": "wall", "i": i + 1, "j": j, "l": 0, "r": 0},
					{"t": "stairs", "i": i, "j": j - 1, "l": 0, "r": 0, "h": 4}, {"t": "floodlight", "i": i + 2, "j": j - 1, "l": 0, "r": 2},
					{"t": "wall", "i": i + 2, "j": j, "l": 0, "r": 0}]:
				if st.why_not(q, -1, Vector3.INF, []) != "": ok = false
			if ok: b = Vector2i(i, j)
	check(b.x != 99, "a clear spot for the 0.87 pieces")
	session.team[1].pos = st.cell_centre(b.x, b.y - 2, 0) + Vector3(0, .7, 0)
	for l in 3: sv.try_place(1, {"t": "wall", "i": b.x, "j": b.y, "l": l, "r": 0})
	sv.try_place(1, {"t": "wall", "i": b.x + 1, "j": b.y, "l": 0, "r": 0})
	var tower := {"t": "stairs", "i": b.x, "j": b.y - 1, "l": 0, "r": 0}
	tower.h = st.auto_levels(tower)
	check(int(tower.h) == 3 and sv.try_place(1, tower) == "", "a stair tower to the wall three high")
	var tid: int = st.id_of(tower)
	var ext: Dictionary = st.slot_for("stairs", 0, Vector3.ZERO, st.pieces.get(tid, {}), {}, Vector3.INF, true)
	check(sv.try_place(1, ext) == "", "made a level taller")
	check(sv.try_place(1, {"t": "ladder", "i": b.x + 1, "j": b.y, "l": 0, "r": 2, "h": 1}) == "", "a ladder on a wall")
	check(sv.try_place(1, {"t": "stone", "i": b.x + 1, "j": b.y, "l": 0, "r": 0}) == "", "a wall upgraded to stone")
	check(sv.try_place(1, {"t": "floodlight", "i": b.x + 2, "j": b.y - 1, "l": 0, "r": 2}) == "", "a floodlight")
	_stand_peers(st.cell_centre(b.x + 2, b.y - 2, 0) + Vector3(0, .7, 0))
	var lamps_before: int = sv.defences.lamps.size()
	# 0.92: an infected's blow on the stone wall, seen on every game.
	var stone_id: int = st.id_of({"t": "stone", "i": b.x + 1, "j": b.y, "l": 0, "r": 0})
	if stone_id >= 0: sv.damage_piece(stone_id, 6.0, st.transform_of(st.pieces[stone_id]).origin + Vector3(0, 0, -1.4), true)
	sv.sv_note.rpc("build87")
	check(await wait_until(func():
		for id in st.pieces:
			if str(st.pieces[id].t) == "floodlight": return false
		return true, 20.0), "a peer took the floodlight down")
	check(await wait_until(func():
		for id in sv.hud._pings:
			if int(id) != 1: return true
		return false, 20.0), "a peer's ping is marked here")
	print("SURVIVE NET lamps %d -> %d" % [lamps_before, sv.defences.lamps.size()])
	sv.sv_note.rpc("report")
	await create_timer(4.0).timeout
	sv.survive_debug(1, "dawn")
	await create_timer(1.5).timeout
	check(sv.hud._report.visible, "the dawn report is up on the host")
	sv.sv_note.rpc("dawn")
	await create_timer(5.0).timeout
	print("SURVIVE NET RESULT host %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

## 0.87: the first row from j = 2 where the peers' three columns (i 10-12) are clear of the forest (the same in every
## game: one forest from one seed). A landmark on the fixed row refused them in one run.
static func clear_j(st) -> int:
	for j in range(2, 14):
		var ok := true
		for i in [10, 11, 12]:
			var w: String = st.why_not({"t": "wall", "i": i, "j": j, "l": 0, "r": 0}, -1, Vector3.INF, [])
			if w != "" and w != "Socket taken": ok = false
		if ok: return j
	return 2

func _stand_peers(at: Vector3) -> void:
	for id: int in session.team:
		if id != 1: session.team[id].pos = at

var _said := {}
func peer() -> void:
	var port := 25108
	session.address = "127.0.0.1"
	await create_timer(1.0 + n * .5).timeout
	session.join_game()
	check(await wait_until(func(): return session.peer != null and session.team.has(session.local_id()), 60.0), "joined")
	session.set_ready(true)
	check(await wait_until(func(): return session.active and session.mission != null and session.mission.get("survive") == true, 90.0), "in the game")
	var sv = session.mission
	sv.note_hook = func(what: String): _said[what] = true
	await wait_until(func(): return _said.has("place"), 60.0)
	check(await wait_until(func(): return sv.structures.count() >= 1, 10.0), "sees the host's wall")
	var st = sv.structures
	# Peers 1 and 2 go for the same socket; 3 and 4 their own.
	var i := 10 if n <= 2 else 8 + n
	# (0.87: the first row along from j = 2 the forest leaves clear: every game has the same forest, so 1 and 2 still
	# pick the same socket. A landmark on the fixed cell refused them in one run.)
	var j := clear_j(st)
	session.team[session.local_id()].pos = st.cell_centre(i, j, 0) + Vector3(0, .1, -4)
	sv.sv_place.rpc_id(1, {"t": "wall", "i": i, "j": j, "l": 0, "r": 0})
	await wait_until(func(): return _said.has("gate"), 40.0)
	if n == 1 or n == 2:
		var t := "gate_l" if n == 1 else "gate_r"
		session.team[session.local_id()].pos = st.cell_centre(6, 4, 0) + Vector3(0, .1, -3)
		sv.sv_place.rpc_id(1, {"t": t, "i": 6, "j": 4, "l": 0, "r": 0})
		if n == 1:
			await wait_until(func():
				var k := 0
				for id in st.pieces:
					if str(st.pieces[id].t).begins_with("gate"): k += 1
				return k >= 2, 20.0)
			await create_timer(1.0).timeout
			for id in st.pieces:
				if str(st.pieces[id].t) == "gate_l": session.use.rpc_id(1, "gate/%d" % int(id))
	await wait_until(func(): return _said.has("vote"), 40.0)
	if n != peers: sv.vote(true)
	await wait_until(func(): return _said.has("leave"), 40.0)
	if n == peers:
		print("SURVIVE NET peer %d leaving" % n)
		quit(0)
		return
	await wait_until(func(): return _said.has("specials"), 90.0)
	check(await wait_until(func():
		for z in sv.enemies.values():
			if z.has_meta("sv_titan"): return true
		return false, 8.0), "sees the Titan as a Titan")
	var titan_drawn := false
	for z in sv.enemies.values():
		if z.has_meta("sv_titan"):
			for c in z.get_children():
				if c is Node3D and (c as Node3D).scale.x > 3.5: titan_drawn = true
	check(titan_drawn, "drawn four times the size")
	check(sv.enemies.values().any(func(z): return z.has_meta("sv_lucky")), "sees Doctor Lucky")
	check(sv.enemies.values().any(func(z): return z.has_meta("sv_armor") and z.gear_sig != "?"), "sees the armored in their gear")
	# 0.93: each of the five new ones dressed as its kind: the iron helmet's drum, the climber's lamp, the charger's
	# size, the burrower's mud, the breaker's pipe.
	var hunt := {}
	for z in sv.enemies.values():
		if z.has_meta("sv_hunt"): hunt[int(z.get_meta("sv_hunt"))] = z
	check(hunt.size() == 5, "0.93: sees the five new ones (%s)" % str(hunt.keys()))
	if hunt.has(7): check(hunt[7].has_meta("sv_iron") and hunt[7].find_child("Iron helmet", true, false) != null, "the iron helmet's drum")
	if hunt.has(8): check(hunt[8].has_meta("sv_climb") and hunt[8].find_child("Lamp", true, false) != null, "the climber's lamp")
	if hunt.has(9): check(hunt[9].has_meta("sv_charge") and hunt[9].gear_sig != "?", "the charger in its gear")
	if hunt.has(10): check(hunt[10].has_meta("sv_dig"), "the burrower")
	if hunt.has(11): check(hunt[11].has_meta("sv_break") and hunt[11].find_child("Pipe", true, false) != null, "the breaker's pipe")
	check(await wait_until(func(): return sv.defences.guns.size() >= 1, 6.0), "sees the sentry gun")
	check(await wait_until(func(): return not sv.defences.guns.is_empty() and int(sv.defences.rounds_of(sv.defences.guns.keys()[0])[1]) == 33, 6.0), "0.92: sees the sentry's own rounds (%s)" % str(sv.defences.pack()))
	check(not sv.supply.drops.is_empty(), "sees the supply drop")
	# 0.87: the host's building; peer 1 takes the floodlight down, peer 2 pings.
	await wait_until(func(): return _said.has("build87"), 90.0)
	# (Filled from inside the wait: a lambda's own locals are copies.)
	var seen := {"tower": {}, "stone": false, "ladder": false, "lamp": -1}
	await wait_until(func():
		for id in st.pieces:
			var q: Dictionary = st.pieces[id]
			if str(q.t) == "stairs": seen.tower = q
			if str(q.t) == "stone": seen.stone = true
			if str(q.t) == "ladder": seen.ladder = true
			if str(q.t) == "floodlight": seen.lamp = int(id)
		return st.levels_of(seen.tower) == 4 and seen.stone and seen.ladder and int(seen.lamp) >= 0, 10.0)
	var tower: Dictionary = seen.tower
	var stone: bool = seen.stone
	var ladder: bool = seen.ladder
	var lamp: int = seen.lamp
	check(not tower.is_empty() and st.levels_of(tower) == 4, "sees the stair tower, four levels")
	check(stone, "sees the wall upgraded to stone")
	check(ladder and not st.ladders.is_empty(), "sees the ladder (and can climb it)")
	check(await wait_until(func(): return not sv.defences.lamps.is_empty(), 6.0), "sees the floodlight")
	if n == 1 and lamp >= 0: sv.sv_remove.rpc_id(1, lamp)
	if n == 2: sv.ping(st.transform_of(tower).origin + Vector3.UP * 2.0, "enemy")
	await wait_until(func(): return _said.has("report"), 60.0)
	check(sv.phase == "night" and sv.hud._timer.text != "", "sees the night and the dawn timer")
	check(st.count() >= 5, "sees every piece (%d)" % st.count())
	check(await wait_until(func(): return sv.defences.lamps.is_empty(), 4.0), "the floodlight taken down here too")
	check(sv.hud._pings.size() >= 1, "sees the ping")
	check(st.fx.pops >= 5 and st.fx.hits >= 1 and st.fx.falls >= 1, "0.92: sees pieces go up, a blow land and a piece come down (%d, %d, %d)" % [st.fx.pops, st.fx.hits, st.fx.falls])
	await wait_until(func(): return _said.has("dawn"), 30.0)
	check(await wait_until(func(): return sv.hud._report.visible, 6.0), "sees the dawn report")
	print("SURVIVE NET RESULT peer %d %d checks, %d failed: %s" % [n, checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)
