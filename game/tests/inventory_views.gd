extends SceneTree
## 0.78: the inventory and the weapons screen in a squad game, drawn and pictured, and the hands' actions checked:
## wear, take off, sort, a drag onto a slot, an attachment fitted (its figures change, the gun's own profile too),
## taken off, the drop on the ground. Rendered (pictures into --out, default work/v79/ui).
##   godot --path game --script res://tests/inventory_views.gd -- [--out=<abs dir>] [--place=mart]
var game
var session
var m
var ui
var inv
var out := ""
var failed := []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("INVVIEW CHECK ", label, " ", ok)

func frames(n: int) -> void:
	for i in n: await process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := out.path_join(name + ".png")
	img.save_png(path)
	print("INVVIEW SHOT ", path)

func run() -> void:
	var place := "mart"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--place="): place = a.trim_prefix("--place=")
	if out == "": out = ProjectSettings.globalize_path("res://").path_join("../work/v79/ui")
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(30)
	session = game.coop
	session.host()
	session.add_bot()
	session.start_game()
	await frames(40)
	m = session.mission
	session.harmless = true
	m.debug_command(1, "jump " + place)
	for i in 900:
		await process_frame
		if not session._catching and (session._chapter_screen == null or not session._chapter_screen.visible): break
	await frames(60)
	Engine.max_fps = 0
	var gun = game.story.gun
	gun.give_rifle()
	gun.give_shotgun()
	inv = game.inventory
	ui = game.inventory_ui
	check(inv != null and ui != null, "the inventory and its screen are made with the game")
	inv.debug_clear()
	inv.debug_fill(2)
	check(inv.count() == InteriorItems.BAG_SIZE or inv.count() == InteriorItems.ATTACHMENTS.size() + InteriorItems.GEAR.size(), "the debug fill: %d in the bag" % inv.count())
	# Wear one of each slot (the first of each in the bag).
	for slot: String in InteriorItems.SLOTS:
		for i in inv.bag.size():
			if inv.bag[i] is Dictionary and InteriorItems.slot_of(inv.bag[i]) == slot:
				inv.equip(i)
				break
	check(inv.worn.size() == 5, "a piece worn in every slot (%d)" % inv.worn.size())
	await frames(4)
	var team_gear: Array = session.team[1].get("gear", [])
	check(team_gear.size() == 5 and str(team_gear[0]) != "", "the host's team table carries what is worn (%s)" % str(team_gear))
	check(int(session.team[1].get("armor", 0)) == int(inv.totals().armor), "and its armour (%d)" % int(session.team[1].get("armor", 0)))
	check(m.armored(session.team[1], 9) < 9, "a 9-point blow is cut by the armour (%d)" % m.armored(session.team[1], 9))
	var t_open := Time.get_ticks_usec()
	ui.open()
	var open_ms := (Time.get_ticks_usec() - t_open) / 1000.0
	# 0.79: the frames while it opens, and opening it shut and open again (the survivor already made).
	var worst := 0.0
	for i in 40:
		var f0 := Time.get_ticks_usec()
		await process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - f0) / 1000.0)
	print("INVVIEW open: %.1f ms in the call, worst frame after %.1f ms" % [open_ms, worst])
	check(ui.is_open and not game.player.playing, "I opens it: the survivor stands still")
	print("INVVIEW boot trim (last mesh, once per mesh and height): %.1f ms" % InteriorGearDress.trim_ms)
	await shot("01_inventory")
	# The card under the pointer, against what is worn.
	var cell = null
	for c in ui._cells:
		if c.item != null and InteriorItems.is_gear(c.item):
			cell = c
			break
	if cell != null:
		Input.warp_mouse(cell.get_global_rect().get_center())
		await frames(2)
		ui._cell_hovered(cell, true)
		await frames(6)
		check(not ui._preview.is_empty() and not ui._tip.visible, "0.79: nothing picked, the item under the pointer is shown in the details panel")
		await shot("02_tooltip")
		ui._cell_hovered(cell, false)
		# Dragged: the slot it goes in pulses green.
		ui._begin_drag(cell)
		var slot: String = InteriorItems.slot_of(cell.item)
		ui._move_drag((ui._slots[slot] as Control).get_global_rect().get_center() + Vector2(30, 10))
		check(ui._slots[slot].target == 1, "dragging a %s piece: its slot is marked to take it" % slot)
		await frames(10)
		await shot("03_drag_to_slot")
		var before = inv.worn[slot]
		# Let go over the slot in the same frame (a real pointer moving over the window must not move the drop).
		ui._move_drag((ui._slots[slot] as Control).get_global_rect().get_center())
		ui._end_drag()
		await frames(10)
		check(inv.worn[slot] != before, "dropped on the slot: it is worn, the other back in the bag")
	ui._doll_spin = 1.4
	await frames(30)
	await shot("04_turned")
	# The weapons screen.
	var t_w := Time.get_ticks_usec()
	ui._show_page("weapons")
	print("INVVIEW weapons page first shown: %.1f ms" % ((Time.get_ticks_usec() - t_w) / 1000.0))
	await frames(30)
	var wp = ui._weapons
	wp._select("ar15")
	await frames(30)
	check(wp.weapon_id == "ar15" and wp._model != null, "the weapons screen shows the rifle")
	check(not wp._mounts.is_empty(), "its mounts found (%s)" % str(wp._mounts.keys()))
	await shot("05_weapons")
	var att_cell = null
	for c in wp._list_cells:
		if c.item != null and str(c.item.id) == "compensator":
			att_cell = c
	if att_cell == null and not wp._list_cells.is_empty(): att_cell = wp._list_cells[0]
	if att_cell != null:
		Input.warp_mouse(att_cell.get_global_rect().get_center())
		wp._list_hovered(att_cell, true)
		await frames(20)
		check(wp._ghost != null, "hovering an attachment that fits: its ghost on the mount")
		await shot("06_attachment_hover")
		var climb_before: float = (gun.profile_of("ar15").climb as Vector2).y
		var att_id := str(att_cell.item.id)
		wp._list_hovered(att_cell, false)
		ui._begin_drag(att_cell)
		ui._move_drag(wp._viewer.get_global_rect().get_center())
		await frames(14)
		await shot("07_attachment_drag")
		ui._move_drag(wp._viewer.get_global_rect().get_center())
		ui._end_drag()
		await frames(8)
		await shot("08_inserting")
		await frames(40)
		await shot("09_fitted")
		check(inv.attached_to("ar15").size() >= 1, "dropped on the rifle: fitted (%s)" % str(inv.attached_to("ar15").keys()))
		var climb_after: float = (gun.profile_of("ar15").climb as Vector2).y
		if att_id == "compensator": check(climb_after < climb_before, "the compensator takes vertical recoil off the rifle in play (%.4f -> %.4f)" % [climb_before, climb_after])
	# Every attachment that fits the rifle, fitted, for the picture.
	for i in inv.bag.size():
		var it = inv.bag[i]
		if it is Dictionary and InteriorItems.is_attachment(it) and InteriorItems.fits(str(it.id), "ar15") and not inv.attached_to("ar15").has(InteriorItems.slot_of(it)):
			wp._attach(i, "ar15")
			await frames(30)
	wp._yaw_goal = -.9
	wp._pitch_goal = -.3
	await frames(40)
	await shot("10_rifle_kitted")
	for mount: String in inv.attached_to("ar15").keys():
		wp._detach(mount)
		await create_timer(.35).timeout
	check(inv.attached_to("ar15").is_empty(), "every attachment taken off again into the bag")
	wp._select("pump12")
	await frames(30)
	await shot("11_shotgun")
	ui.close()
	await frames(20)
	check(not ui.is_open, "shut again")
	# The drop: out of the bag onto the ground, there to be picked up.
	var n_drops: int = m.drops.size()
	var filled := -1
	for i in inv.bag.size():
		if inv.bag[i] is Dictionary: filled = i
	ui._drop(filled)
	await frames(4)
	check(m.drops.size() == n_drops + 1, "Drop: it lies on the ground (%d -> %d)" % [n_drops, m.drops.size()])
	await frames(30)
	await shot("12_dropped_in_world")
	print("INTERIOR_INVVIEW %s (%d checks) %s" % ["ok" if failed.is_empty() else "FAIL", checks, str(failed)])
	quit(0 if failed.is_empty() else 1)
