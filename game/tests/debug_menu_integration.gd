extends SceneTree
## 0.20: the debug menu (scripts/debug_menu.gd), headless:
## - Q W E R T Y opens it (a broken or slow sequence does not); Esc and the sequence close it; play resumes;
## - items: the Glock, rounds, fill, infinite ammo, the flashlight and its brightness, the key, everything;
## - lighting: exposure, the ambient override, the moon, the fill light, lamps, fog;
## - player: speed, noclip flight through a wall, teleports onto the floor; world: the drawer, the alarm.
##   godot --headless --fixed-fps 60 --path game --script res://tests/debug_menu_integration.gd

var checks := 0
var failures: Array[String] = []
var main: Node
var player: InteriorPlayer
var story: InteriorStory
var menu: InteriorDebugMenu

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)
	print(("PASS " if condition else "FAIL ") + message)

func _frames(count: int) -> void:
	for i in count:
		await physics_frame

func _key(code: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = code
	down.keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	await process_frame
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame

func _type(codes: Array) -> void:
	for code in codes:
		await _key(code)

## 0.71: a button by its page (the ScrollContainer it is in, however deep) and its text.
func _press(tab: String, text: String) -> void:
	for node in menu.find_children("*", "Button", true, false):
		var b := node as Button
		if b.text == text and menu._page_of(b) == tab:
			b.pressed.emit()
			return
	check(false, "Button %s / %s exists" % [tab, text])

func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main._play()
	await _frames(4)
	player = main.player
	story = main.story
	menu = main.get_node_or_null("DebugMenu") as InteriorDebugMenu
	check(menu != null and story != null, "The debug menu and the story are in the scene")
	if menu == null or story == null:
		_finish()
		return
	# 1. Opening.
	await _type([KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T])
	check(not menu.open, "Q W E R T alone does not open it")
	await _type([KEY_Q, KEY_W, KEY_X, KEY_E, KEY_R, KEY_T, KEY_Y])
	check(not menu.open, "A wrong key in the middle breaks the sequence")
	await _type([KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y])
	check(menu.open and menu._panel.visible, "Q W E R T Y opens the debug menu")
	check(not player.playing and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "The player stops and the mouse is free")
	await _key(KEY_ESCAPE)
	check(not menu.open and not menu._panel.visible and player.playing, "Esc closes it and play resumes")
	check(not main.menu.visible, "Esc does not also open the pause menu")
	await _type([KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y])
	check(menu.open, "It opens again")
	# 0.71: the window: every page, the finder, the log and the command history; centred and on the screen.
	check(menu._pages.size() == menu.PAGES.size() and menu._tab_buttons.size() == menu.PAGES.size(), "A page and a side button for each of %d pages" % menu.PAGES.size())
	var rect: Rect2 = menu._panel.get_global_rect()
	var view: Vector2 = menu._panel.get_viewport_rect().size
	check(rect.position.x >= 0 and rect.position.y >= 0 and rect.end.x <= view.x + 1 and rect.end.y <= view.y + 1 and absf(rect.get_center().x - view.x * .5) < 2.0, "The window is centred and on the screen (%s in %s)" % [rect, view])
	menu._show_page("Lighting")
	check(menu._pages["Lighting"].visible and not menu._pages["Missions"].visible, "A side button turns to its page")
	menu._search.text = "flashlight"
	menu._on_search("flashlight")
	await _frames(2)
	var found := 0
	for b in menu._found_box.find_children("*", "Button", true, false): found += 1
	check(menu._found.visible and found >= 2, "The finder lists the buttons that match (%d for flashlight)" % found)
	menu._show_page("Missions")
	check(not menu._found.visible and menu._search.text == "", "Turning to a page leaves the finder")
	menu.log_line("one")
	menu.log_line("two")
	check(menu._console_out.text == "two", "The log's newest line is at the foot (%s)" % menu._console_out.text)
	menu._history = ["stage", "help"]
	var up := InputEventKey.new()
	up.keycode = KEY_UP
	up.pressed = true
	menu._console_keys(up)
	check(menu._console.text == "stage", "Up brings back the last command (%s)" % menu._console.text)
	menu._console.text = "jum"
	menu._complete()
	check(menu._console.text == "jump ", "Tab completes a command (%s)" % menu._console.text)
	menu._console.text = "jump hosp3"
	menu._complete()
	check(menu._console.text == "jump hosp3f ", "Tab completes a place (%s)" % menu._console.text)
	menu._console.text = ""
	# 2. Items (0.71: the Weapons page).
	check(not story.has_gun, "No Glock before")
	_press("Weapons", "Give Glock")
	check(story.has_gun and story.gun.owned and story.hut.gun_taken, "Give Glock: owned, gone from the drawer")
	_press("Weapons", "+60")
	_press("Weapons", "+200")
	check(story.gun.reserve == 260, "+60 and +200 rounds go to the reserve (%d)" % story.gun.reserve)
	_press("Weapons", "Fill magazine")
	check(story.gun.loaded() == InteriorGun.MAG_SIZE + 1, "Fill magazine: 17 + 1 (%d)" % story.gun.loaded())
	check(story.inventory_label.text.contains("Glock 17"), "The inventory shows the Glock (%s)" % story.inventory_label.text)
	_press("Weapons", "Give flashlight")
	check(story.has_flashlight and story.flashlight.owned and story.hut.flashlight_taken, "Give flashlight: owned, gone from the drawer")
	_press("Weapons", "On / off")
	check(story.flashlight.on, "The flashlight switches on from the menu")
	(menu._controls["torch_energy"] as HSlider).value = 2.0
	await _frames(3)
	# (The bulb's switch-on stutter lasts 0.14 s; headless frames can be shorter: wait for it, not for frames.)
	for i in 120:
		if story.flashlight._flicker < 0.0: break
		await _frames(1)
	await _frames(1)
	check(is_equal_approx(story.flashlight.light.light_energy, InteriorFlashlight.ENERGY * 2.0), "Brightness × 2 (%.1f)" % story.flashlight.light.light_energy)
	(menu._controls["torch_range"] as HSlider).value = 50.0
	check(is_equal_approx(story.flashlight.light.spot_range, 50.0), "Reach 50 m")
	_press("Weapons", "Give hut key")
	check(story.has_key and story.hut.has_key, "Give hut key")
	(menu._controls["infinite"] as CheckBox).button_pressed = true
	check(story.gun.infinite_ammo, "Infinite ammo on")
	await _equipment()
	# 3. Lighting.
	(menu._controls["exposure"] as HSlider).value = 2.5
	var attributes := player.camera.attributes as CameraAttributesPractical
	check(attributes != null and is_equal_approx(attributes.exposure_multiplier, 2.5), "Exposure × 2.5 on the camera")
	(menu._controls["ambient"] as HSlider).value = 3.0
	(menu._controls["ambient_on"] as CheckBox).button_pressed = true
	await _frames(3)
	var env := menu._environment()
	check(env != null and is_equal_approx(env.ambient_light_energy, 3.0), "Ambient override holds at 3.0 (%.2f)" % (env.ambient_light_energy if env != null else -1.0))
	var moons := menu._moon_lights()
	var moon_before := moons[0].light_energy if not moons.is_empty() else 0.0
	(menu._controls["moon"] as HSlider).value = 3.0
	check(not moons.is_empty() and is_equal_approx(moons[0].light_energy, moon_before * 3.0), "Moon × 3")
	(menu._controls["fill"] as HSlider).value = 2.0
	await _frames(3)
	check(menu._fill.visible and menu._fill.global_position.distance_to(player.camera.global_position) < 1.0, "The fill light follows the camera")
	var fog_before := env.fog_enabled
	(menu._controls["fog"] as CheckBox).button_pressed = false
	await _frames(3)
	check(env != null and not env.fog_enabled, "Fog off holds")
	(menu._controls["lamps"] as CheckBox).button_pressed = false
	check(story.lamps_lit() == 0, "Street lamps off (%d lit)" % story.lamps_lit())
	(menu._controls["lamps"] as CheckBox).button_pressed = true
	check(story.lamps_lit() > 0, "Street lamps back on (%d lit)" % story.lamps_lit())
	_press("Lighting", "Reset lighting")
	await _frames(3)
	check(is_equal_approx(attributes.exposure_multiplier, 1.0) and not menu._ambient_override and not menu._fill.visible and env.fog_enabled == fog_before, "Reset lighting")
	# 4. Player.
	(menu._controls["speed"] as HSlider).value = 2.0
	check(is_equal_approx(player.debug_speed, 2.0), "Speed × 2")
	(menu._controls["speed"] as HSlider).value = 1.0
	_press("Player", "Courtyard")
	await _frames(20)
	check(player.global_position.distance_to(Vector3(10.0, -2.85, 4.0)) < .6, "Teleport: courtyard, on the floor (%s)" % player.global_position)
	_press("Player", "Hut yard")
	await _frames(30)
	var yard := story.hut.call_spot()
	check(Vector2(player.global_position.x - yard.x, player.global_position.z - yard.z).length() < .5, "Teleport: the hut yard (%s)" % player.global_position)
	# 0.23: the walled town's ways through.
	_press("Player", "Wall hole")
	await _frames(20)
	check(Vector2(player.global_position.x - InteriorTownSiege.HOLE_X, player.global_position.z - (InteriorTownSiege.NORTH_Z - 2.0)).length() < .5 and player.global_position.y < -2.6, "Teleport: in front of the wall hole, on the street (%s)" % player.global_position)
	_press("Player", "Slum passage")
	await _frames(20)
	check(player.global_position.distance_to(Vector3(-20.5, -2.75, 18.1)) < .6, "Teleport: the slum passage (%s)" % player.global_position)
	_press("Player", "Hooded man to hole")
	await _frames(3)
	var man := get_first_node_in_group("stranger")
	check(man == null or man.global_position.distance_to(InteriorTownSiege.STRANGER_WAIT) < .1, "The hooded man can be sent to the hole")
	await _key(KEY_ESCAPE)
	# Noclip: fly up through nothing and stay there (no gravity).
	player.noclip = true
	var start := player.global_position
	Input.action_press("jump")
	await _frames(30)
	Input.action_release("jump")
	await _frames(30)
	check(player.global_position.y > start.y + 1.5, "Noclip: Space flies up and stays (%.2f m)" % (player.global_position.y - start.y))
	player.noclip = false
	await _frames(60)
	check(player.global_position.y < start.y + .5, "Noclip off: gravity again")
	# 5. World.
	await _type([KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y])
	_press("Infected", "Open the drawer")
	await _frames(150)
	check(story.hut.drawer_open, "Open the drawer")
	_press("Infected", "Start the alarm")
	await _frames(5)
	check(story.lights_out and story._sirens.size() == 4, "Start the alarm: sirens")
	await _type([KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y])
	check(not menu.open and player.playing, "The sequence closes it too")
	# 6. Infinite ammo: shots leave the magazine full.
	story.gun.toggle()
	await _frames(60)
	for i in 5:
		story.gun.try_fire()
		await _frames(20)
	check(story.gun.loaded() == InteriorGun.MAG_SIZE + 1, "Infinite ammo: still 17 + 1 after 5 shots (%d)" % story.gun.loaded())
	_finish()

## 0.80: the Equipment page (the inventory's things) and Infinite grenades, in the solo scene (the ground is the squad
## game's: tests/debug_equipment.gd).
func _equipment() -> void:
	var inv := InteriorInventory.current
	check(inv != null, "There is an inventory")
	if inv == null: return
	# (The bag on this computer is the player's own: kept and put back at the end.)
	var keep := [inv.bag.duplicate(true), inv.worn.duplicate(true), inv.attached.duplicate(true)]
	inv.debug_clear()
	menu._show_page("Equipment")
	await _frames(2)
	check(menu._pages["Equipment"].visible and menu._eq_cards.size() == InteriorItems.GEAR.size() + InteriorItems.ATTACHMENTS.size(),
		"The Equipment page shows a card for every item in the game (%d)" % menu._eq_cards.size())
	_press("Equipment", "All attachments: bag")
	var all_in := inv.count() == InteriorItems.ATTACHMENTS.size()
	for id: String in InteriorItems.ATTACHMENTS: all_in = all_in and int(inv.held_of(id)[0]) == 1
	check(all_in, "All attachments: one of each in the bag (%d)" % inv.count())
	inv.empty_bag()
	menu._eq_set_rarity(3)
	var next: Dictionary = menu._eq_peek("helmet_riot")
	(menu._eq_cards["helmet_riot"].cell as InteriorItemCell).pressed.emit(menu._eq_cards["helmet_riot"].cell, MOUSE_BUTTON_LEFT, false)
	var got = inv.bag[0]
	check(got is Dictionary and str(got.id) == "helmet_riot" and int(got.r) == 3 and got.m == next.m, "A click on a card: that piece, Legendary, the very one the card showed (%s)" % str(got))
	check(InteriorItems.from_drop(InteriorItems.drop_kind(got)).m == got.m, "A summoned piece drops as the same piece (its seed kept)")
	inv.empty_bag()
	menu._eq_set_rarity(1)
	var heads := InteriorItems.gear_for("head")
	for node in menu._pages["Equipment"].find_children("*", "Button", true, false):
		if (node as Button).text == "All: bag" and (node as Button).tooltip_text.contains("head"):
			(node as Button).pressed.emit()
			break
	var all_head := inv.count() == heads.size()
	for it in inv.bag:
		if it is Dictionary: all_head = all_head and InteriorItems.slot_of(it) == "head" and int(it.r) == 1
	check(all_head, "A body part's All: bag gives every head piece, Uncommon (%d of %d)" % [inv.count(), heads.size()])
	_press("Equipment", "All gear: bag")
	_press("Equipment", "All attachments: bag")
	check(inv.full(), "All gear and all attachments on top: the bag fills up to %d and stops" % InteriorItems.BAG_SIZE)
	_press("Equipment", "Empty the bag")
	check(inv.count() == 0, "Empty the bag")
	menu._eq_give(["red_dot"], "ground")
	check(int(inv.held_of("red_dot")[0]) == 1, "Out of a squad game, Drop puts it in the bag instead")
	menu._eq_wear("vest_plate")
	check(inv.worn.get("body") is Dictionary and str(inv.worn.body.id) == "vest_plate", "Wear: the plate carrier is on")
	_press("Equipment", "Wear a full set")
	var worn_all := true
	for slot: String in InteriorItems.SLOTS: worn_all = worn_all and inv.worn.get(slot) is Dictionary
	check(worn_all and int(inv.held_of("vest_plate")[0]) == 1, "Wear a full set: all five on, the plate carrier back in the bag")
	_press("Equipment", "Take everything off")
	check(inv.worn.is_empty(), "Take everything off")
	story.gun._key_weapon("pistol")
	var gun_id: String = menu._eq_gun_id()
	check(gun_id == "glock17", "The gun in the hands is the Glock (%s)" % gun_id)
	var ok_fit := InteriorItems.fits("suppressor", gun_id)
	menu._eq_fit("suppressor")
	check(inv.attached_to(gun_id).has("muzzle") == ok_fit, "Fit: the suppressor on the Glock where it fits (%s)" % str(ok_fit))
	_press("Equipment", "Full kit on the gun in hand")
	check(inv.attached_to(gun_id).size() == InteriorItems.mounts_of(gun_id).size(), "Full kit: an attachment on every mount (%d of %d)" % [inv.attached_to(gun_id).size(), InteriorItems.mounts_of(gun_id).size()])
	_press("Equipment", "Strip the gun in hand")
	check(inv.attached_to(gun_id).is_empty(), "Strip the gun: its attachments off")
	inv.debug_clear()
	menu._console.text = "item riot helmet legendary"
	menu._run_console()
	var helm := false
	for it in inv.bag:
		if it is Dictionary and str(it.id) == "helmet_riot" and int(it.r) == 3: helm = true
	check(helm, "item riot helmet legendary: on the command line")
	menu._console.text = "items optic"
	menu._run_console()
	check(inv.count() == 1 + InteriorItems.attachments_for("optic").size(), "items optic: every optic (%d in the bag)" % inv.count())
	menu._console.text = "nad"
	menu._complete()
	check(menu._console.text == "nades ", "Tab completes nades (%s)" % menu._console.text)
	menu._console.text = "items hea"
	menu._complete()
	check(menu._console.text == "items head ", "Tab completes a body part (%s)" % menu._console.text)
	menu._console.text = "item hel"
	menu._complete()
	check(menu._console.text.begins_with("item hel") , "Tab offers the item ids (%s)" % menu._console.text)
	menu._console.text = ""
	menu._search.text = "riot helmet"
	menu._on_search("riot helmet")
	var found := 0
	for b in menu._found_box.find_children("*", "Button", true, false): found += 1
	check(found >= 3, "The finder finds an item's Bag / Drop / Wear (%d)" % found)
	menu._show_page("Equipment")
	(menu._controls["nades_infinite"] as CheckBox).button_pressed = true
	await _frames(2)
	check(main.grenades.infinite and int(main.grenades.count) >= 1, "Infinite grenades on: always one to pull (%d)" % int(main.grenades.count))
	(menu._controls["nades_infinite"] as CheckBox).button_pressed = false
	await _frames(2)
	check(not main.grenades.infinite, "Infinite grenades off")
	var ctrl0 := InputEventKey.new()
	ctrl0.physical_keycode = KEY_0
	ctrl0.keycode = KEY_0
	ctrl0.ctrl_pressed = true
	ctrl0.pressed = true
	menu._input(ctrl0)
	check(menu._pages["Stats"].visible, "Ctrl+0 turns to the tenth page")
	inv.bag = keep[0]
	inv.worn = keep[1]
	inv.attached = keep[2]
	inv.save()

func _finish() -> void:
	print("DEBUG_MENU ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
