extends SceneTree
## 0.71: debug jumps back and forth (coop/mission.gd jump_way, session.gd rewind):
##   - Heavy-arm: a jump past him kills him offscreen (key on the ground); a jump back to him in his chapter revives
##     him in place (sitting, full health, his body gone, the key gone, the gate chained again, the drums back); the
##     Bosses page's kill / revive / health / freeze; forward to the gate open, back to him again (the gate shuts).
##   - a mission jump back across chapters builds the world again (the scene reloaded, the connection kept, the squad
##     AI back) and lands at the place's stage; forward from there to Doctor Lucky; killed; a map jump back into a
##     place put away rebuilds at the same mission point with nothing put away and Doctor Lucky still dead; a mission
##     jump back to him revives him in place; a jump to the hospital's start rebuilds and he is not out.
##   godot --headless --fixed-fps 60 --path game --script res://tests/coop_rewind.gd
var game
var session
var m
var failed := []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("REWIND CHECK ", label, " ", ok)

func frames(count: int) -> void:
	for i in count: await physics_frame

func cmd(line: String) -> String:
	var reply: String = m.debug_command(1, line)
	print("REWIND > %s  ->  %s" % [line, reply])
	return reply

func open_game() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	session.host()
	session.add_bot()
	session.start_game()
	await frames(30)
	m = session.mission
	session.harmless = true

## After a rewind: the scene is built again; wait for the new game's run to be under way at its place.
func after_rebuild(label: String) -> bool:
	var old = game
	var waited := 0
	while waited < 6000:
		await process_frame
		waited += 1
		var now = current_scene
		if now != null and now != old and is_instance_valid(now) and now.get("coop") != null and now.coop.active and now.coop.mission != null and not now.coop.has_carry():
			game = now
			session = now.coop
			m = session.mission
			for i in 30: await process_frame
			print("REWIND rebuilt (%s) after %d frames" % [label, waited])
			return true
	check(false, "%s: the world was built again and the run went on" % label)
	return false

func boss_corpses(kind: int) -> int:
	var n := 0
	for c in m.corpses:
		if is_instance_valid(c) and int(c.get_meta("kind", 0)) == kind: n += 1
	return n

func run() -> void:
	await open_game()
	var o: Vector3 = m.Street.ORIGIN
	# 1. Heavy-arm: past him, back to him (in place), the Bosses page.
	cmd("jump heavykey")
	await frames(30)
	var f = m.escape.fight
	check(f.state == "dead" and m.flags.has("heavy_key"), "jump heavykey: Heavy-arm killed offscreen, his key on the ground (%s)" % f.state)
	check(m.jump_way("heavyarm") == "boss", "back to Heavy-arm is a boss rewind in place (%s)" % m.jump_way("heavyarm"))
	var reply := cmd("jump heavyarm")
	await frames(30)
	f = m.escape.fight
	check(reply.contains("revived") and m.stage == 15, "jump heavyarm (back): %s" % reply)
	check(f.state == "sit" and is_equal_approx(f.hp, f.max_hp) and f.boss != null and is_instance_valid(f.boss), "Heavy-arm sits again at full health (%s, %.0f / %.0f)" % [f.state, f.hp, f.max_hp])
	check(boss_corpses(m.HEAVY_KIND) == 0 and not m.flags.has("heavy_key") and not bool(m.flags.get("reargate", false)), "his old body and the key are gone, the gate is chained")
	check(cmd("boss heavy kill").contains("dead") and f.state == "dead", "boss heavy kill: dead")
	await frames(10)
	check(boss_corpses(m.HEAVY_KIND) == 1, "his body lies there (%d)" % boss_corpses(m.HEAVY_KIND))
	check(cmd("boss heavy revive").contains("back") and f.state == "sit", "boss heavy revive: sitting again")
	await frames(10)
	check(boss_corpses(m.HEAVY_KIND) == 0, "the body taken off on revive")
	check(cmd("boss heavy hp 50").contains("of") and absf(f.hp - f.max_hp * .5) < 1.0, "boss heavy hp 50 (%.0f)" % f.hp)
	cmd("boss heavy freeze")
	check(f.frozen, "boss heavy freeze")
	cmd("boss heavy freeze")
	# Drums: one up, then a revive puts it back.
	f.explode(0, 1)
	await frames(10)
	check(f.barrels[0] == null, "a drum gone after it went up")
	cmd("boss heavy revive")
	await frames(10)
	check(f.barrels[0] != null and is_instance_valid(f.barrels[0]) and int(m.flags.get("drums", 0)) == 0, "the drums back after a revive")
	# Forward to the gate open, then back to him: the gate shuts again.
	cmd("jump reargate")
	await frames(120)
	check(bool(m.flags.get("reargate", false)) and m.school._rear_at > 0.0, "jump reargate: the gate swinging open (%.2f)" % m.school._rear_at)
	cmd("jump heavyarm")
	await frames(20)
	check(m.school._rear_at == 0.0 and m.school._rear_body.collision_layer == 2 and m.escape.fight.state == "sit", "back to Heavy-arm: the gate chained shut again, him sitting")
	# 2. A mission jump back across chapters: the world built again.
	check(m.jump_way("mart") == "rebuild", "back to the mart front is a rebuild (%s)" % m.jump_way("mart"))
	var bots_before: int = session.team.size() - session.humans()
	cmd("jump mart")
	if not await after_rebuild("jump mart"):
		finish()
		return
	await frames(60)
	check(m.stage == 4, "after the rebuild: stage 4 (%d)" % m.stage)
	var p: Vector3 = game.player.global_position
	check(Vector2(p.x - o.x, p.z - (o.z + 51.5)).length() < 3.0, "the host at the mart front (%s)" % str((p - o).snapped(Vector3.ONE * .1)))
	check(session.team.size() - session.humans() == bots_before and session.bots != null and session.bots.bots.size() == bots_before, "the squad AI came along (%d)" % bots_before)
	check(not m.keep_all and m.escape == null, "a fresh run: nothing of the college yet, the NOW standard's unloads on")
	# 3. Forward to Doctor Lucky, killed; a map jump back into a place put away keeps him dead.
	cmd("jump lucky")
	for i in 900:
		await process_frame
		if session.chapters_loaded.has("hospital") and not session._catching: break
	await frames(240)
	check(m.stage == m.HOSPITAL and m.hospital != null and m.hospital.lucky != null, "jump lucky: in the laboratory (stage %d)" % m.stage)
	check(cmd("boss lucky kill").contains("dead"), "boss lucky kill")
	await frames(120)
	check(bool(m.flags.get("hosp_lucky_dead", false)), "his death set off the chapter's end (hosp_lucky_dead)")
	check(m.place_closed("martfront") == "put away behind the run", "the mart front put away (%s)" % m.place_closed("martfront"))
	var point: String = m.current_point()
	check(point == "lucky", "the run's furthest point is Doctor Lucky's fight (%s)" % point)
	cmd("go martfront")
	if not await after_rebuild("go martfront"):
		finish()
		return
	for i in 900:
		await process_frame
		if session.chapters_loaded.has("hospital") and not session._catching: break
	await frames(120)
	check(m.stage == m.HOSPITAL and m.keep_all, "map jump: the mission still in the hospital (stage %d), nothing put away" % m.stage)
	check(bool(m.flags.get("hosp_lucky_dead", false)) and str(m.hospital.lucky_status()[0]) == "dead", "map jump: Doctor Lucky still dead (%s)" % str(m.hospital.lucky_status()))
	p = game.player.global_position
	check(Vector2(p.x - o.x, p.z - (o.z + 51.5)).length() < 3.0, "map jump: the host at the mart front (%s)" % str((p - o).snapped(Vector3.ONE * .1)))
	check(m.place_closed("lobby") == "" and m.place_closed("hosplab") == "", "after a map jump every place is open")
	check(cmd("go hosplab").contains("The laboratory") and m.stage == m.HOSPITAL, "go hosplab: straight there, no rebuild")
	await frames(30)
	# 4. A mission jump back to him: revived in place.
	check(m.jump_way("lucky") == "boss", "back to Doctor Lucky is a boss rewind in place (%s)" % m.jump_way("lucky"))
	reply = cmd("jump lucky")
	await frames(60)
	var ls: Array = m.hospital.lucky_status()
	check(str(ls[0]) != "dead" and str(ls[0]) != "none" and not bool(m.flags.get("hosp_lucky_dead", false)), "jump lucky (back): Doctor Lucky alive again (%s)" % str(ls))
	check(cmd("boss lucky hp 10").contains("of"), "boss lucky hp 10")
	check(cmd("boss lucky freeze").contains("frozen"), "boss lucky freeze")
	# 5. Back to the hospital's start: rebuilt, he is not out.
	check(m.jump_way("hospital") == "rebuild", "back to the hospital's start is a rebuild (%s)" % m.jump_way("hospital"))
	cmd("jump hospital")
	if not await after_rebuild("jump hospital"):
		finish()
		return
	for i in 900:
		await process_frame
		if session.chapters_loaded.has("hospital") and not session._catching: break
	await frames(60)
	check(m.stage == m.HOSPITAL and not bool(m.flags.get("lucky_out", false)) and not m.keep_all, "jump hospital (back): outside the hospital, Doctor Lucky not out, the unloads on again")
	check(cmd("back").contains("rebuilding") , "back: the mission before (a rebuild)")
	await after_rebuild("back")
	for i in 900:
		await process_frame
		if session.chapters_loaded.has("city") and not session._catching: break
	check(m.stage == 17, "back from the hospital: the bridge (stage %d)" % m.stage)
	finish()

func finish() -> void:
	print("INTERIOR_COOP_REWIND %s (%d checks) %s" % ["ok" if failed.is_empty() else "FAIL", checks, str(failed)])
	quit(0 if failed.is_empty() else 1)
