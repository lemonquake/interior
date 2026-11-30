extends SceneTree
## 0.78: debug jumps made from inside the Rip Room (the owner: "in Rip Room I can't jump Map/Missions and the game just
## freezes and breaks"). Into the Rip Room as the debug menu does it, then out of it every way the menu offers:
##   - a Missions jump forward on a floor (rip3), back on the same stage (riproom: a rebuild), back a chapter (hospital,
##     louie, mart: rebuilds), "back", "restart";
##   - a Places (map) jump to a place put away behind the run (a rebuild at the same mission point) and one still open.
## Every step has a frame budget: a step that does not come back in it is reported as frozen, with where it stood.
##   godot --headless --fixed-fps 60 --path game --script res://tests/rip_jumps_out.gd [-- --only=a,b]
var game
var session
var m
var failed := []
var checks := 0
var step_name := ""

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("RIPOUT CHECK ", label, " ", ok)

func frames(count: int) -> void:
	for i in count: await physics_frame

func cmd(line: String) -> String:
	var t0 := Time.get_ticks_msec()
	print("RIPOUT > %s ..." % line)
	var reply: String = m.debug_command(1, line)
	print("RIPOUT > %s  ->  %s  (%d ms)" % [line, reply, Time.get_ticks_msec() - t0])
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

## The chapter screen down and the chapter's loading done (a jump past a board catches it up).
func settled(label: String, key: String) -> bool:
	var t0 := Time.get_ticks_msec()
	for i in 3000:
		await process_frame
		if session.chapters_loaded.has(key) and not session._catching and (session._chapter_screen == null or not session._chapter_screen.visible):
			print("RIPOUT %s settled in %d frames (%d ms)" % [label, i, Time.get_ticks_msec() - t0])
			return true
	check(false, "%s: settled (chapter %s loaded, screen down) [loaded %s, catching %s]" % [label, key, str(session.chapters_loaded.keys()), str(session._catching)])
	return false

func after_rebuild(label: String) -> bool:
	var old = game
	var t0 := Time.get_ticks_msec()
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
			print("RIPOUT rebuilt (%s) after %d frames, %d ms" % [label, waited, Time.get_ticks_msec() - t0])
			return true
	check(false, "%s: the world was built again and the run went on (waited %d frames)" % [label, waited])
	return false

func into_rip(place := "riproom") -> bool:
	cmd("jump " + place)
	if not await settled("jump " + place, "riproom"): return false
	await frames(60)
	check(m.stage == m.RIPROOM and m.riproom != null, "in the Rip Room (stage %d)" % m.stage)
	return true

func alive(label: String) -> void:
	# A few hundred frames of play after: the game still ticks and the player stands on something.
	var t0 := Time.get_ticks_msec()
	await frames(240)
	var p: Vector3 = game.player.global_position
	print("RIPOUT %s: 240 frames in %d ms, player at %s stage %d" % [label, Time.get_ticks_msec() - t0, str((p - m.Street.ORIGIN).snapped(Vector3.ONE * .1)), m.stage])
	check(p.is_finite() and p.y > -200.0, "%s: the player still in the world (%s)" % [label, str(p)])

func run() -> void:
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(",", false))
	var cases := ["fwd", "back_same", "go_open", "go_put_away", "back_chapter", "back_cmd", "restart", "go_hospital", "jump_mart"]
	for c: String in cases:
		if not only.is_empty() and not c in only: continue
		step_name = c
		print("RIPOUT ===== case %s" % c)
		await open_game()
		if not await into_rip(): break
		match c:
			"fwd":
				cmd("jump rip3")
				await alive("jump rip3")
				check(m.stage == m.RIPROOM, "jump rip3: still the Rip Room")
			"back_same":
				check(m.jump_way("riproom") == "forward", "riproom from riproom is forward/in place (%s)" % m.jump_way("riproom"))
				cmd("jump rip3")
				await frames(60)
				print("RIPOUT way riproom from rip3: %s" % m.jump_way("riproom"))
				cmd("jump riproom")
				if m.jump_way("riproom") == "rebuild" or session.has_carry():
					if await after_rebuild("jump riproom (back)"):
						await settled("after rebuild riproom", "riproom")
				await alive("back to riproom")
			"go_open":
				print("RIPOUT closed ripf3: %s" % m.place_closed("ripstack"))
				for pl: Array in m.places():
					if str(pl[2]) == "The Rip Room":
						var why: String = m.place_closed(str(pl[0]))
						print("RIPOUT place %s: %s" % [pl[0], why if why != "" else "open"])
				cmd("go " + str(_first_rip_place()))
				await alive("go rip place")
			"go_put_away":
				print("RIPOUT closed hosplobby: '%s'" % m.place_closed("hosplab"))
				cmd("go hosplab")
				if session.has_carry() or not session.active:
					if await after_rebuild("go hosplab"):
						await settled("after map jump", "riproom")
				await alive("go hosplab")
				check(m.stage == m.RIPROOM, "map jump: mission still the Rip Room (%d)" % m.stage)
			"go_hospital":
				cmd("go martfront")
				if session.has_carry() or not session.active:
					if await after_rebuild("go martfront"):
						await settled("after map jump martfront", "riproom")
				await alive("go martfront")
			"back_chapter":
				cmd("jump hospital")
				if await after_rebuild("jump hospital"):
					await settled("after rebuild hospital", "hospital")
				await alive("jump hospital")
				check(m.stage == m.HOSPITAL, "jump hospital: stage 18 (%d)" % m.stage)
			"back_cmd":
				cmd("back")
				if await after_rebuild("back"):
					await settled("after back", "hospital")
				await alive("back")
			"restart":
				# This mission again from where it begins: inside the Rip Room that is a jump to its own start, in place
				# (mission.gd "restart"), not a rebuild.
				cmd("restart")
				await settled("after restart", "riproom")
				await alive("restart")
			"jump_mart":
				cmd("jump mart")
				await after_rebuild("jump mart")
				await alive("jump mart")
				check(m.stage == 4, "jump mart: stage 4 (%d)" % m.stage)
		await close_game()
	finish()

func _first_rip_place() -> String:
	for pl: Array in m.places():
		if str(pl[2]) == "The Rip Room" and m.place_closed(str(pl[0])) == "": return str(pl[0])
	return "riproom"

func close_game() -> void:
	if game == null or not is_instance_valid(game): return
	var peer = session.peer
	var api: MultiplayerAPI = session.multiplayer
	game.queue_free()
	game = null
	for i in 4: await process_frame
	if peer != null: peer.close()
	api.multiplayer_peer = null
	for i in 2: await process_frame

func finish() -> void:
	print("INTERIOR_RIPOUT %s (%d checks) %s" % ["ok" if failed.is_empty() else "FAIL", checks, str(failed)])
	quit(0 if failed.is_empty() else 1)
