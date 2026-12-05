extends SceneTree
## 0.94: the Profile can be reached by the mouse from everywhere it is offered, as a player clicks it (real mouse
## events through the viewport, not calls): the home screen's card (top right), the Multiplayer screen's card, and the
## same card inside a room, where the Profile and the Sleepy Store open over the room without leaving it, and a look
## changed there reaches the room's table at once. Prints PROFILE CHECK lines; exits 1 on a failed check.
##   godot --path game --script res://tests/profile_access.gd [-- --shots=<dir>]
var main
var failed: Array = []
var out := ""

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failed.append(label)
	print("PROFILE CHECK %s %s" % [label, ok])

func shot(label: String) -> void:
	for i in 20: await process_frame
	if out == "" or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .9)

func wait_for(cond: Callable, seconds := 8.0) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if cond.call(): return true
		await process_frame
	return cond.call()

## A real click at the middle of `c`: the pointer moves there, presses and lets go. Says what the pointer was over.
func click(c: Control) -> String:
	var at := c.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	Input.parse_input_event(mv)
	await process_frame
	await process_frame
	var over: Control = root.gui_get_hovered_control()
	var under := str(over.get_path()) if over != null else "nothing"
	for pressed in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = pressed
		b.position = at
		b.global_position = at
		Input.parse_input_event(b)
		await process_frame
	await process_frame
	print("PROFILE click at %s over %s" % [at, under])
	return under

func profile_open() -> bool: return is_instance_valid(main.profile_ui) and main.profile_ui.visible

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): out = a.trim_prefix("--shots=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40: await process_frame
	var account = root.get_node("/root/Account")
	check(account.ready_to_play(), "the test plays (as a guest)")
	# 1. The home screen's card.
	check(is_instance_valid(main.home_card) and main.home_card.visible, "the home card shows")
	if is_instance_valid(main.home_card):
		await click(main.home_card._card)
		check(await wait_for(profile_open, 3.0), "clicking the home card opens the Profile")
		await shot("01_profile_from_home")
		if profile_open(): main.profile_ui._back()
		check(await wait_for(func(): return main.current_menu == "home", 3.0), "Back returns to the home screen")
	# 2. The Multiplayer screen's card, outside a room.
	var session = main.coop
	session.page()
	await wait_for(func(): return session.ui != null and session.ui.visible, 3.0)
	for i in 10: await process_frame
	var ui = session.ui
	check(ui != null and is_instance_valid(ui._me_button), "the Multiplayer screen's own card")
	if ui != null and is_instance_valid(ui._me_button):
		await click(ui._me_button)
		check(await wait_for(profile_open, 3.0), "clicking the lobby card opens the Profile")
		if profile_open(): main.profile_ui._back()
		check(await wait_for(func(): return session.ui.visible and not profile_open(), 3.0), "Back returns to the Multiplayer screen")
	# 3. Inside a room: the Profile and the Store over the room, the room kept, a look changed there seen at once.
	session.host()
	check(await wait_for(func(): return session.peer != null, 5.0), "a room is opened")
	for i in 20: await process_frame
	if ui != null and is_instance_valid(ui._me_button):
		await click(ui._me_button)
		check(await wait_for(profile_open, 3.0), "the card opens the Profile inside a room")
		check(session.peer != null, "the room stays open under the Profile")
		await shot("02_profile_in_room")
		var before := str(session.team[1].get("outfit", ""))
		var pick := ""
		for e: Array in session.Figure.OUTFITS:
			if str(e[0]) != before and account.has_item("outfit:" + str(e[0])):
				pick = str(e[0])
				break
		if pick == "":
			for e: Array in session.Figure.OUTFITS:
				if str(e[0]) != before:
					pick = str(e[0])
					break
		account.set_look({"outfit": pick})
		check(await wait_for(func(): return str(session.team[1].get("outfit", "")) == pick, 2.0), "a look changed in the Profile reaches the room's table (%s -> %s)" % [before, pick])
		main.profile_ui.show_tab("store")
		await shot("03_store_in_room")
		main.profile_ui._back()
		check(await wait_for(func(): return session.ui.visible and not profile_open(), 3.0), "Back returns to the room")
		check(session.peer != null, "still in the room")
		check(is_instance_valid(ui._store_button), "a Sleepy Store button in the room")
		if is_instance_valid(ui._store_button):
			await click(ui._store_button)
			check(await wait_for(func(): return profile_open() and main.profile_ui.tab == "store", 3.0), "the Store opens from the room")
			if profile_open(): main.profile_ui._back()
		account.set_look({"outfit": before})
		await wait_for(func(): return str(session.team[1].get("outfit", "")) == before, 2.0)
	# 4. The host starts the game while the Profile is up: the Profile goes, the game shows.
	if ui != null and is_instance_valid(ui._me_button):
		await click(ui._me_button)
		print("PROFILE before start open=", await wait_for(profile_open, 3.0))
		session.start_game()
		check(await wait_for(func(): return session.active, 30.0), "the game starts")
		check(await wait_for(func(): return not profile_open(), 5.0), "the Profile closes when the game starts")
	print("PROFILE_ACCESS %s" % ("ok" if failed.is_empty() else "FAILED %s" % str(failed)))
	quit(0 if failed.is_empty() else 1)
