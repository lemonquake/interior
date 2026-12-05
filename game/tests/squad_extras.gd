extends SceneTree
## 0.94: the squad's smaller new pieces, in one hosted game with the squad AI (no server, no second game):
##   --kind=survive (default): down, the eye goes to a teammate standing (watch.gd) and changes who; moving brings it
##     home; up again, it is home. A title worn shows under the name on the boards and over the head; the AI wear none.
##     The boards' Ping: the host 0, the AI nothing.
##   --kind=pvp: the host keeps where every fighter stood over the last second (pvp.gd `_trail`); a hit is let through
##     near where its target is or was a moment ago, and not near nowhere they have been; what is a second old is gone.
##   --kind=mission: a Story game won with the squad AI: the results carry the awards (the debrief) and who won them.
##   godot --headless --path game --script res://tests/squad_extras.gd -- --kind=survive|pvp|mission
## (Rendered, with --shots=<dir>: pictures of the down view, the boards with Ping and a title, the debrief.)
var game
var session
var kind := "survive"
var failed: Array = []
var Rewards
var out := ""

func shot(label: String, frames := 30) -> void:
	for i in frames: await process_frame
	if out == "" or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .9)

## A board drawn as it is in game (Tab), centred over the view, for a picture.
func show_board(fill: Callable) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(.02, .02, .025, .86)
	st.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", st)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	fill.call(box)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.reset_size()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	return layer

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failed.append(label)
	print("EXTRAS CHECK [%s] %s %s" % [kind, label, ok])

func wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end: await process_frame

func wait_for(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call(): return true
		await process_frame
	return cond.call()

func find_text(n: Node, part: String) -> bool:
	if n is Label and (n as Label).text.contains(part): return true
	for c in n.get_children():
		if find_text(c, part): return true
	return false

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kind="): kind = a.trim_prefix("--kind=")
		if a.begins_with("--shots="): out = a.trim_prefix("--shots=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	Rewards = root.get_node("/root/Rewards")
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.host_port = {"pvp": 25131, "survive": 25132}.get(kind, 25133)
	if OS.get_environment("SLEEP_COOP_PORT").is_valid_int(): session.host_port = int(OS.get_environment("SLEEP_COOP_PORT"))
	session.host()
	session.set_kind(kind)
	for i in {"pvp": 5, "survive": 3}.get(kind, 2): session.add_bot()
	session.start_game()
	check(await wait_for(func(): return session.active and session.mission != null, 30.0), "the game begins")
	await wait(5.0)
	session.harmless = true
	if kind == "pvp": await pvp_checks()
	elif kind == "mission": await results_checks()
	else: await squad_checks()
	print("EXTRAS RESULT [%s] %s" % [kind, "ok" if failed.is_empty() else "FAILED %s" % [failed]])
	session.end_session()
	quit(0 if failed.is_empty() else 1)

func squad_checks() -> void:
	var me: int = session.local_id()
	var w = session.watch
	# --- the down view
	check(not w.can_watch(), "standing: nothing to watch from")
	# (No AI patching the host up half way through: their kits are taken away for this.)
	for i: int in session.team:
		if session.is_bot(i): session.team[i].kits = 0
	session.team[me].hp = 0
	await wait(.3)
	check(w.can_watch(), "down: a teammate can be watched")
	check(session.hint.text.contains("watch a teammate") or game.mobile, "the down line says how")
	w.step(1)
	await wait(.6)
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	var first: int = w.watching
	if not w.active():
		var hps := {}
		for i: int in session.team: hps[i] = [int(session.team[i].hp), session.avatars.has(i)]
		print("EXTRAS WATCH watching %d can %s standing %s team %s cam %s" % [w.watching, w.can_watch(), w._standing(), hps, w._cam])
	check(w.active() and cam == w._cam, "the eye is at a teammate's shoulder")
	var mark: CanvasItem = game.hud.get_node_or_null("Crosshair")
	check(mark == null or not mark.visible, "the centre mark is not over their view")
	await shot("11_down_watching")
	var a = session.avatars.get(first)
	check(a != null and cam.global_position.distance_to(a.global_position) < 4.0, "near them (%.1f m)" % (cam.global_position.distance_to(a.global_position) if a else -1.0))
	check(session.hint.text.contains("Watching " + session.display_name(first)), "the line names who: " + session.hint.text.replace("\n", " | "))
	w.step(1)
	await wait(.3)
	check(w.watching != first and w.active(), "a click: another teammate")
	Input.action_press("forward")
	await wait(.3)
	Input.action_release("forward")
	check(not w.active() and root.get_viewport().get_camera_3d() == game.player.camera, "moving: the eye is home")
	check(mark == null or mark.visible == not game.story.gun.drawn, "the mark is back as it was")
	w.step(-1)
	await wait(.3)
	if not w.active():
		print("EXTRAS WATCH again: watching %d can %s standing %s cam %s current %s vector %s menu %s" % [w.watching, w.can_watch(), w._standing(), w._cam, w._cam.current if w._cam else false, Input.get_vector("left", "right", "forward", "back"), session.local_menu])
	check(w.active(), "watching again")
	session.team[me].hp = 200
	await wait(.3)
	check(not w.active() and root.get_viewport().get_camera_3d() == game.player.camera, "up again: home")
	# --- titles and ping on the boards and over heads
	var title_id := ""
	for t: Dictionary in Rewards.achievements():
		if bool(t.get("title", false)):
			title_id = str(t.id)
			break
	check(title_id != "" and Rewards.title_ok(title_id) == title_id and Rewards.title_ok("kills_1") == "", "only gold and platinum achievements are titles")
	session.team[me].title = title_id
	var bot: int = session.team.keys().filter(func(i): return session.is_bot(i))[0]
	session.team[bot].title = title_id
	check(session.title_of(me) == Rewards.title_name(title_id) and session.title_of(bot) == "", "the host wears it, the AI none")
	var cell: Control = session.name_block(me, Label.new())
	check(cell is VBoxContainer and find_text(cell, Rewards.title_name(title_id)), "the board's name cell carries the title")
	cell.free()
	check(session.ping_text(me) == "0" and session.ping_text(bot) == "", "Ping: the host 0, the AI nothing")
	var box := VBoxContainer.new()
	root.add_child(box)
	session.mission.hud.board_into(box)
	check(find_text(box, "Ping") and find_text(box, Rewards.title_name(title_id)), "the night's board: Ping and the title")
	box.queue_free()
	if out != "":
		var shown := show_board(func(b): session.mission.hud.board_into(b))
		await shot("12_survive_board_ping_title")
		shown.queue_free()

func pvp_checks() -> void:
	var p = session.mission
	check(await wait_for(func(): return p._trail.size() == session.team.size(), 10.0), "every fighter's last second is kept (%d of %d)" % [p._trail.size(), session.team.size()])
	var id: int = session.team.keys().filter(func(i): return session.is_bot(i))[0]
	var at: Vector3 = session.team[id].pos
	var n: int = p._trail[id].size()
	check(n >= 10 and n <= 40, "about a second of places (%d)" % n)
	check(p.was_near(id, at + Vector3.UP * 1.6), "a hit on them where they are counts")
	check(not p.was_near(id, at + Vector3(40, 1.6, 0)), "a hit nowhere near them doesn't")
	# Where they were a moment ago (what a player a ping behind saw): counts, until it is a second old.
	var far := at + Vector3(60, 0, 60)
	(p._trail[id] as Array).push_front([NetClock.now() - .1, far])
	check(p.was_near(id, far + Vector3.UP * 1.5), "a hit where they were a moment ago counts")
	await wait(1.3)
	check(not p.was_near(id, far + Vector3.UP * 1.5), "a second later, that place is gone")
	var box := VBoxContainer.new()
	root.add_child(box)
	p.hud.board_into(box)
	check(find_text(box, "Ping"), "the PvP board has Ping")
	box.queue_free()
	if out != "":
		var shown := show_board(func(b): p.hud.board_into(b))
		await shot("13_pvp_board_ping")
		shown.queue_free()

func results_checks() -> void:
	var me: int = session.local_id()
	var bots: Array = session.team.keys().filter(func(i): return session.is_bot(i))
	session.team[me].merge({"kills": 31, "heads": 12, "revives": 2}, true)
	session.team[bots[0]].merge({"kills": 44, "heads": 6, "revives": 0}, true)
	session.team[bots[1]].merge({"kills": 12, "heads": 3, "revives": 4}, true)
	var won: Dictionary = session.accolades()
	check(won.get("kills", []) == [bots[0]] and won.get("heads", []) == [me] and won.get("revives", []) == [bots[1]], "the awards go to who earned them %s" % won)
	session.mission.stage = session.mission.WON
	check(await wait_for(func(): return session.last_results, 20.0), "the results come up")
	await wait(1.0)
	check(find_text(game, Rewards.accolade_name("kills")) and find_text(game, Rewards.accolade_name("mvp")), "the debrief shows the awards")
	await shot("14_results_debrief", 40)
