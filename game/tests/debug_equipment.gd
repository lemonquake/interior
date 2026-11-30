extends SceneTree
## 0.80: the debug menu's Equipment page in a squad game: items laid on the ground in a spread before you (a few a
## frame, each where the host lays it, the very piece the card showed), the bag's overflow on the ground, a dropped
## piece taken back with the pickup, and Infinite grenades (a pin pulled takes none away). Headless:
##   godot --headless --fixed-fps 60 --path game --script res://tests/debug_equipment.gd
## Prints EQUIP CHECK lines and DEBUG_EQUIPMENT ok|FAIL.
var game
var session
var menu
var failed := []
var checks := 0
## `-- --shots=<dir>` (rendered): the page, its attachments, a hover card, and the attachments laid on the ground.
var shots := ""

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("EQUIP CHECK ", label, " ", ok)

func frames(count: int) -> void:
	for i in count: await physics_frame

## The menu lays drops in its `_process`: drawn frames, whatever the physics does.
func pframes(count: int) -> void:
	for i in count: await process_frame

func shot(name: String) -> void:
	if shots == "": return
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.save_jpg(shots.path_join(name + ".jpg"), .9)
	print("EQUIP SHOT ", shots.path_join(name + ".jpg"))

func _item_drops(m) -> Array:
	var out: Array = []
	for k in m.drops:
		var kind := str(m.drops[k][1])
		if kind.begins_with("gear:") or kind.begins_with("attach:"): out.append(k)
	return out

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.trim_prefix("--shots=")
	if shots != "": DirAccess.make_dir_recursive_absolute(shots)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	session.host()
	session.start_game()
	await frames(30)
	var m = session.mission
	session.harmless = true
	m.harmless = true
	menu = game.get_node("DebugMenu")
	var inv := InteriorInventory.current
	var keep := [inv.bag.duplicate(true), inv.worn.duplicate(true), inv.attached.duplicate(true)]
	inv.debug_clear()
	var player: InteriorPlayer = game.player
	if shots != "":
		game.capturing = true
		game.story.gun.give_model("corsair_m4", 120)
		game.story.gun.select("rifle")
		await frames(30)
	menu.show_menu()
	menu._show_page("Equipment")
	await frames(4)
	if shots != "":
		menu._eq_set_rarity(3)
		menu._eq_wear("helmet_tactical")
		menu._eq_wear("jacket_field")
		menu._eq_give(["boots_combat", "pants_cargo", "red_dot"], "bag")
		menu._eq_fit("suppressor")
		menu._refresh()
		await shot("01_equipment_page")
		(menu._pages["Equipment"] as ScrollContainer).scroll_vertical = 100000
		menu._refresh()
		await shot("02_equipment_attachments")
		var tip: Control = menu._eq_tip("helmet_riot")
		var holder := PanelContainer.new()
		holder.theme = menu._panel.theme
		holder.add_theme_stylebox_override("panel", menu._panel.theme.get_stylebox("panel", "TooltipPanel"))
		holder.add_child(tip)
		menu.add_child(holder)
		holder.position = Vector2(700, 160)
		(menu._pages["Equipment"] as ScrollContainer).scroll_vertical = 0
		await shot("03_hover_card")
		holder.queue_free()
		inv.debug_clear()
	# --- every attachment on the ground: a few a frame, spread out before the player, within the host's reach.
	var before := _item_drops(m).size()
	menu._eq_give(InteriorItems.ATTACHMENTS.keys(), "ground")
	check(menu._eq_queue.size() == InteriorItems.ATTACHMENTS.size(), "All attachments: ground: %d waiting to be laid" % menu._eq_queue.size())
	# (process_frame comes just before the nodes' _process: two of them, one frame of the menu's laying.)
	await pframes(2)
	var first := _item_drops(m).size() - before
	check(first > 0 and first <= menu.EQ_DROPS_PER_FRAME * 2, "laid a few a frame, not all at once (%d in the first)" % first)
	await pframes(20)
	var laid := _item_drops(m)
	check(laid.size() - before == InteriorItems.ATTACHMENTS.size(), "every attachment on the ground (%d)" % (laid.size() - before))
	var kinds := {}
	var far := 0.0
	var close := 9.0
	var spots: Array = []
	for k in laid:
		kinds[str(m.drops[k][1])] = true
		var at: Vector3 = m.drops[k][0]
		far = maxf(far, Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length())
		for s: Vector3 in spots: close = minf(close, s.distance_to(at))
		spots.append(at)
	var all_kinds := true
	for id: String in InteriorItems.ATTACHMENTS: all_kinds = all_kinds and kinds.has("attach:" + id)
	check(all_kinds, "one of each attachment lies there")
	check(far < 4.0 and close > .3, "spread before the player, within 4 m, none on top of another (furthest %.2f m, closest pair %.2f m)" % [far, close])
	await frames(10)
	var shown := 0
	for k in laid:
		if m.drop_nodes.has(k) and is_instance_valid(m.drop_nodes[k]): shown += 1
	check(shown == laid.size(), "each is drawn where it lies (%d of %d)" % [shown, laid.size()])
	if shots != "":
		menu.close()
		player._look_pitch = -.75
		await frames(20)
		await shot("04_attachments_on_the_ground")
		player._look_pitch = 0.0
		menu.show_menu()
		menu._show_page("Equipment")
	# --- a gear piece on the ground is the very piece its card showed.
	menu._eq_set_rarity(2)
	var next: Dictionary = menu._eq_peek("vest_plate")
	menu._eq_give(["vest_plate"], "ground")
	await pframes(4)
	var vest := {}
	for k in _item_drops(m):
		var kind := str(m.drops[k][1])
		if kind.begins_with("gear:vest_plate:"): vest = InteriorItems.from_drop(kind)
	check(not vest.is_empty() and int(vest.r) == 2 and vest.m == next.m, "a Rare plate carrier on the ground, the piece the card showed (%s)" % str(vest.get("m", {})))
	# --- more than the bag holds: the rest goes on the ground.
	var on_ground := _item_drops(m).size()
	menu._eq_give(InteriorItems.ATTACHMENTS.keys() + InteriorItems.GEAR.keys(), "bag")
	await pframes(30)
	var extra := InteriorItems.ATTACHMENTS.size() + InteriorItems.GEAR.size() - InteriorItems.BAG_SIZE
	check(inv.full() and _item_drops(m).size() - on_ground == extra, "everything into the bag: it fills up, the other %d on the ground (%d)" % [extra, _item_drops(m).size() - on_ground])
	# --- the pickup gives a dropped piece back (the host's got_item path).
	inv.empty_bag()
	session.got_item("gear:vest_plate:2:%d" % int(next.s))
	check(int(inv.held_of("vest_plate")[0]) == 1, "a piece taken up goes into the bag")
	inv.debug_clear()
	menu.close()
	await frames(4)
	# --- Infinite grenades: a pin pulled takes none away, the grenade still flies and goes off.
	var nades = game.grenades
	menu._set_infinite_grenades(true)
	await frames(2)
	var n0 := int(nades.count)
	check(nades.infinite and n0 >= 1, "Infinite grenades: one to pull even with none carried (%d)" % n0)
	Input.action_press("grenade")
	nades._pull_pin()
	await frames(3)
	check(nades.cooking and int(nades.count) == n0, "pin out: the count stays %d" % int(nades.count))
	Input.action_release("grenade")
	await frames(6)
	check(not nades.cooking and nades._live.size() >= 1, "let go: thrown (%d in the air)" % nades._live.size())
	for i in 3:
		await frames(int(nades.FUSE * 60) + 30)
		Input.action_press("grenade")
		nades._pull_pin()
		await frames(2)
		Input.action_release("grenade")
		await frames(4)
	check(int(nades.count) == n0, "four throws later the count is still %d (%d)" % [n0, int(nades.count)])
	await frames(int(nades.FUSE * 60) + 30)
	menu._set_infinite_grenades(false)
	await frames(2)
	nades.count = 2
	Input.action_press("grenade")
	nades._pull_pin()
	await frames(2)
	Input.action_release("grenade")
	await frames(4)
	check(not nades.infinite and int(nades.count) == 1, "off again: a throw takes one (%d left)" % int(nades.count))
	inv.bag = keep[0]
	inv.worn = keep[1]
	inv.attached = keep[2]
	inv.save()
	print("DEBUG_EQUIPMENT %s %d/%d %s" % ["ok" if failed.is_empty() else "FAIL", checks - failed.size(), checks, ", ".join(failed)])
	quit(0 if failed.is_empty() else 1)
