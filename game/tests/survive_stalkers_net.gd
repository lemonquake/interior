extends SceneTree
## 0.95: the Flyer, the Shade and the Hurler as a second game sees them. The host opens Survive the Night with one AI and
## starts it; a second game (started by this test, `--role=join`) drops in in the AI's place; then the host makes one
## of each by the survivors. The joiner checks it draws them as they are: the Flyer with its wings and no legs, up in
## the air and leaning into its turns (worked out there from where it is drawn), the Shade tar-black, the Hurler big.
## 0.96: and a Boss Flyer: drawn twice a Flyer's size with hit boxes to match, its Super Swoop's warning seen there, and
## shot down in the air (by the host, once the joiner says so through a second file) it comes down to the ground there
## and its loot is seen falling and lies on the ground.
##   godot --headless --path game --script res://tests/survive_stalkers_net.gd   (no --fixed-fps: real time)
## (the joiner's own checks come back through a file; SLEEP_COOP_PORT sets the port)
const Stalkers := preload("res://scripts/coop/survive/stalkers.gd")
var game
var session
var role := "host"
var port := 25108
var out := ""
var failed: Array = []
var checks := 0
var trace: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("STALKERS NET CHECK [%s] %s %s" % [role, label, ok])

func wait_for(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call(): return true
		await process_frame
	return cond.call()

func humans(s) -> Array: return s.team.keys().filter(func(i): return i > 0)

## How far `p` is over the first thing under it a survivor could stand on (the ground, a floor or stairs, the cabin's
## floors, terrace and steps: survive.gd `_rests_on`); 99 when nothing such is under it within 2 m.
func over_surface(sv, p: Vector3) -> float:
	var hit: Dictionary = sv.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * .4, p + Vector3.DOWN * 2.0, 2))
	if hit.is_empty() or not sv._rests_on(hit): return 99.0
	return p.y - (hit.position as Vector3).y

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.trim_prefix("--role=")
		if a.begins_with("--port="): port = int(a.trim_prefix("--port="))
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if OS.get_environment("SLEEP_COOP_PORT").is_valid_int() and role == "host": port = int(OS.get_environment("SLEEP_COOP_PORT"))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	if role == "join": await joiner()
	else: await host()
	print("STALKERS NET RESULT [%s] %s (%d checks)" % [role, "ok" if failed.is_empty() else "FAILED %s" % [failed], checks])
	if role == "join" and out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify({"ok": failed.is_empty(), "failed": failed, "checks": checks, "trace": trace}))
		f.close()
	quit(0 if failed.is_empty() else 1)

func host() -> void:
	session.host_port = port
	session.host()
	session.set_kind("survive")
	session.add_bot()
	session.start_game()
	check(await wait_for(func(): return session.active and session.mission != null and session.mission.get("jobs") != null, 30.0), "Survive the Night begins")
	var sv = session.mission
	session.harmless = true
	sv.night_len = 99999.0
	sv._batch_every = 99999.0
	sv._next_batch = 99999.0
	await wait_for(func(): return false, 5.0)
	var file := ProjectSettings.globalize_path("user://stalkers_net_%d.json" % port)
	if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	# (Real time on both: the Flyer's lean is worked out from how fast it is drawn moving.)
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/survive_stalkers_net.gd",
		"--", "--role=join", "--port=%d" % port, "--out=" + file]
	check(OS.create_process(OS.get_executable_path(), args) > 0, "the joining game started")
	check(await wait_for(func(): return humans(session).size() == 2, 120.0), "a player dropped in")
	var joined: int = humans(session).filter(func(i): return i != 1)[0] if humans(session).size() == 2 else 0
	check(await wait_for(func(): return session.network_ready.has(joined), 90.0), "the joiner's game is up")
	# Night, nothing else about, and one of each by the survivors.
	sv.phase = "night"
	sv.light_k = 1.0
	sv._light(sv.light_k)
	for k in sv.enemies.keys():
		var z = sv.enemies[k]
		sv.enemies.erase(k)
		z.queue_free()
	var me: Vector3 = session.team[1].pos
	var made := 0
	for kind in [12000 + 2, 13000 + 1, 14000 + 60, 15000 + 3]:
		var a := randf() * TAU
		var at := Vector3.INF
		for n in 10:
			at = sv.ground(me + Vector3(cos(a + n * .6), 0, sin(a + n * .6)) * 16.0 + Vector3.UP * 2.0)
			if at.is_finite(): break
		if sv._spawn_kind(at, kind) != null: made += 1
	check(made == 4, "one of each and a Boss Flyer made by the survivors (%d)" % made)
	# The Boss Flyer: once the joiner has looked at it, its Super Swoop, then shot down up in the air.
	var go := file + ".boss"
	if FileAccess.file_exists(go): DirAccess.remove_absolute(go)
	if await wait_for(func(): return FileAccess.file_exists(go), 150.0):
		var st = sv.stalkers
		var bz = null
		for z in sv.enemies.values():
			if is_instance_valid(z) and not z.dead and z.has_meta("sv_bflyer"): bz = z
		check(bz != null, "the Boss Flyer is still up")
		if bz != null:
			var f: Dictionary = st._fly_state(bz)
			f.ss_next = st.now()
			check(await wait_for(func(): return str(f.ph).begins_with("ss_"), 30.0), "it starts its Super Swoop")
			await wait_for(func(): return not str(f.ph).begins_with("ss_") and bz.position.y + float(bz.get_meta("f_pivot")) - sv.forest.height_at(bz.position) > 5.0, 25.0)
			var up: float = bz.position.y + float(bz.get_meta("f_pivot")) - sv.forest.height_at(bz.position)
			print("STALKERS NET boss shot %.1f m up" % up)
			sv.damage(1, int(bz.key), "chest", bz.position + Vector3.UP * 2.5, Vector3.FORWARD, 400.0, 30.0)
			check(bz.dead, "shot down %.1f m up" % up)
	check(await wait_for(func(): return FileAccess.file_exists(file), 150.0), "the joiner finished")
	var said = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	check(said is Dictionary and bool(said.get("ok", false)), "the joiner's own checks passed %s" % str(said))
	session.end_session()

func joiner() -> void:
	session.address = "127.0.0.1"
	session.host_port = port
	session.join_game()
	check(await wait_for(func(): return session.active and session.mission != null, 120.0), "in the game")
	check(await wait_for(func(): return session.last_state_tick > 0, 30.0), "the host's snapshots arrive")
	var sv = session.mission
	var of := func(v: int):
		for z in sv.enemies.values():
			if is_instance_valid(z) and not z.dead and int(z.get_meta("sv_st", 0)) == v: return z
		return null
	check(await wait_for(func(): return of.call(12) != null and of.call(13) != null and of.call(14) != null, 90.0), "the three come over as their kinds")
	var fl = of.call(12)
	var sh = of.call(13)
	var hu = of.call(14)
	if fl != null:
		check(fl.find_child("WingRig", true, false) != null, "the Flyer has its wings here")
		check(not fl.bodies.has("thigh.L") and not fl.bodies.has("shin.R"), "and no legs")
	if sh != null:
		var mesh: Array = sh.find_children("*", "MeshInstance3D", true, false)
		var dark := false
		for m: MeshInstance3D in mesh:
			var mat := m.get_active_material(0)
			if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_color.v < .1: dark = true
		check(dark, "the Shade is drawn tar-black")
	if hu != null:
		var model: Node3D = hu.get_meta("st_model", null)
		check(hu.has_meta("sv_hurl") and model != null and model.scale.y > 1.1, "the Hurler is drawn big (%.2f)" % (model.scale.y if model != null else 0.0))
	# The Flyer up in the air, leaning into its turns and drops (from where it is drawn here).
	var top := 0.0
	var lean := 0.0
	var end := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < end and fl != null and is_instance_valid(fl) and not fl.dead:
		await process_frame
		top = maxf(top, fl.position.y + Stalkers.F_PIVOT - sv.forest.height_at(fl.position))
		lean = maxf(lean, (fl.get_meta("f_tilt", Vector2.ZERO) as Vector2).x)
		if Engine.get_process_frames() % 30 == 0 and trace.size() < 8:
			trace.append("%s vel %s raw %s tilt %s ft %.2f last_t %.2f figs %d" % [str(fl.position), str(fl.get_meta("f_vel", "-")), str(fl.get_meta("f_raw", "-")), str(fl.get_meta("f_tilt", "-")), float(sv.stalkers._ft), float(fl.get_meta("f_last_t", -1.0)), sv.stalkers._figs.size()])
		if top > 6.0 and lean > .6: break
	check(top > 6.0, "the Flyer is drawn flying (%.1f m up)" % top)
	check(lean > .6, "leaning as it flies (%.2f rad)" % lean)
	# 0.96: the Boss Flyer.
	var bf = of.call(15)
	check(bf != null and bf.has_meta("sv_bflyer"), "the Boss Flyer comes over as its kind")
	if bf != null:
		var st = sv.stalkers
		var bm: Node3D = st._model_of(bf)
		var sc: float = bm.transform.basis.get_scale().y if bm != null else 0.0
		check(sc > 1.9, "drawn twice a Flyer's size (%.2f)" % sc)
		var cap := 0.0
		var chest: PhysicalBone3D = bf.bodies.get("chest")
		if chest != null:
			for ch in chest.get_children():
				if ch is CollisionShape3D and (ch as CollisionShape3D).shape is CapsuleShape3D: cap = ((ch as CollisionShape3D).shape as CapsuleShape3D).radius
		check(cap > .25, "its hit boxes twice as big here (%.2f)" % cap)
		var go := out + ".boss"
		var gf := FileAccess.open(go, FileAccess.WRITE)
		gf.store_string("go")
		gf.close()
		check(await wait_for(func(): return is_instance_valid(bf) and st.warning(bf), 40.0), "its Super Swoop warning is seen here")
		check(await wait_for(func(): return not is_instance_valid(bf) or bf.dead, 60.0), "shot down, seen dead here")
		var died_y: float = bf.position.y + float(bf.get_meta("f_pivot", 2.5)) if is_instance_valid(bf) else 0.0
		var falling := false
		var t_end := Time.get_ticks_msec() + 8000
		while Time.get_ticks_msec() < t_end:
			if not sv.pick_fall.is_empty(): falling = true
			var ff: Array = bf.get_meta("f_fall", []) if is_instance_valid(bf) else []
			if Engine.get_process_frames() % 30 == 0 and is_instance_valid(bf) and trace.size() < 30:
				var pk: Array = []
				for k in sv.pickups:
					if int(sv.pickups[k][4]) != -2: continue
					var pn: Node3D = sv._pick_nodes.get(k)
					pk.append("%s g%.2f n%.2f f%s" % [str(k), (sv.pickups[k][0] as Vector3).y - sv.forest.height_at(sv.pickups[k][0]), pn.global_position.y - (sv.pickups[k][0] as Vector3).y if pn != null else -99.0, str(sv.pick_fall.get(k, "-"))])
				trace.append("boss %s up %.2f fall %s ht %.2f picks %s" % [str(bf.position), bf.position.y - sv.forest.height_at(bf.position), str(ff), sv.host_time(), str(pk)])
			if falling and ff.size() > 2 and bool(ff[2]) and Time.get_ticks_msec() > t_end - 3000: break
			await process_frame
		var ff2: Array = bf.get_meta("f_fall", []) if is_instance_valid(bf) else []
		var left: float = absf(over_surface(sv, bf.position)) if is_instance_valid(bf) else 99.0
		check(ff2.size() > 2 and bool(ff2[2]) and left < .3, "it comes down to the ground here (%.2f m over what it lies on, %.2f over the earth)" % [left, bf.position.y - sv.forest.height_at(bf.position) if is_instance_valid(bf) else 99.0])
		var worst := 0.0
		var n := 0
		var drop := 0.0
		for k in sv.pickups:
			if int(sv.pickups[k][4]) != -2: continue
			var g: Vector3 = sv.pickups[k][0]
			var node: Node3D = sv._pick_nodes.get(k)
			n += 1
			drop = maxf(drop, died_y - g.y)
			worst = maxf(worst, absf(over_surface(sv, g)))
			if node != null: worst = maxf(worst, absf(node.global_position.y - g.y))
		# (Only what drops further than survive.gd PICK_FALL_MIN is drawn falling: shot just over the terrace, it isn't.)
		check(falling or drop < 1.6, "its loot is seen falling here (from %.1f m over where it lies)" % drop)
		check(n >= 4 and worst < .3, "and lies on the ground here (%d, %.2f m)" % [n, worst])
	session.end_session()
