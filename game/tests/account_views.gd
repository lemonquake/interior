extends SceneTree
## 0.89: the account screens, end to end against a running accounts server (server/accounts/sleep_accounts.py):
## the guest's home and Profile, sign-in and create-account, a new account's home card, every Profile tab, the store
## (try on, buy, wear), the portrait taken of the survivor and uploaded, a new name. Pictures of each with --shots.
##   python server/accounts/sleep_accounts.py --port 18481 --db <tmp>/a.db --catalog game/assets/store/catalog.json --no-proxy
##   godot --path game --script res://tests/account_views.gd -- --api=http://127.0.0.1:18481/api/v1 --shots=<dir> [--mobile-test]
var game
var out := ""
var failed: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failed.append(label)
	print("ACCOUNT CHECK %s %s" % [label, ok])

func shot(label: String, frames := 40) -> void:
	for i in frames: await process_frame
	if out == "" or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .9)

func wait_for(cond: Callable, seconds := 10.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call(): return true
		await process_frame
		t += 1.0 / 60.0
	return cond.call()

func run() -> void:
	var api := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): out = a.trim_prefix("--shots=")
		if a.begins_with("--api="): api = a.trim_prefix("--api=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	var account = root.get_node("/root/Account")
	if api != "": account.base_url = api
	check(account.ephemeral, "tests never touch the player's own sign-in")
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	# The guest (a test starts as one): the home card, the Profile page.
	check(account.ready_to_play() and account.guest, "a test plays as a guest")
	check(is_instance_valid(game.home_card) and game.home_card.visible, "the home card")
	await shot("01_home_guest")
	game.open_profile("overview")
	check(is_instance_valid(game.profile_ui) and game.profile_ui.visible, "the Profile page opens")
	await shot("02_profile_guest", 60)
	game.profile_ui.show_tab("customize")
	await shot("03_customize_guest", 30)
	game.profile_ui._back()
	# Signed out: the sign-in screen stands before the home menu.
	account.sign_out()
	game._show_menu("home")
	check(is_instance_valid(game.login_ui) and not game.menu.visible, "the sign-in screen before the home menu")
	await shot("04_sign_in")
	var login = game.login_ui
	login._set_tab("new")
	await shot("05_create_account", 20)
	login._user.text = "ab"
	login._pass.text = "12345"
	login._submit()
	check(login._error.visible, "a short password is refused at once")
	await shot("06_error", 20)
	if api == "":
		print("ACCOUNT_VIEWS no --api: the server half skipped")
		_finish()
		return
	var user := "t%d" % (Time.get_ticks_usec() % 100000000)
	login._user.text = user
	login._name.text = "Tester"
	login._pass.text = "sleep1"
	login._pass2.text = "sleep1"
	login._submit()
	check(await wait_for(func(): return account.signed(), 15.0), "a new account with a 6-character password")
	check(await wait_for(func(): return not is_instance_valid(game.login_ui), 3.0), "the sign-in screen leaves")
	check(account.coins() > 0 and account.display_name() == "Tester", "the new profile (%d coins, %s)" % [account.coins(), account.display_name()])
	await shot("07_home_signed_in", 40)
	game.open_profile("overview")
	await shot("08_overview", 60)
	game.profile_ui.show_tab("customize")
	game.profile_ui.slot = "outfit"
	game.profile_ui._build_customize_tiles()
	await shot("09_customize_outfit", 40)
	game.profile_ui.slot = "head"
	game.profile_ui.stage.focus(true)
	game.profile_ui._build_customize_tiles()
	await shot("10_customize_head", 50)
	# The store: try on, buy what the starting coins cover, wear it.
	game.profile_ui.show_tab("store")
	await shot("11_store", 50)
	var pick: Dictionary = {}
	for id: String in account.catalog:
		var it: Dictionary = account.catalog[id]
		var p := int(it.get("price", 0))
		if p > 0 and p <= account.coins() and str(it.slot) in ["outfit", "head", "face"] and (pick.is_empty() or p > int(pick.price)): pick = it
	check(not pick.is_empty(), "something the starting coins can buy")
	if not pick.is_empty():
		game.profile_ui._select_store(pick)
		check(str(game.profile_ui._try.get(str(pick.slot), "")) == str(pick.key), "tried on before buying")
		await shot("12_try_on", 50)
		game.profile_ui._confirm_buy(pick)
		await shot("13_buy_confirm", 20)
		game.profile_ui._modal.queue_free()
		var before: int = account.coins()
		var e: String = await account.buy(str(pick.id))
		check(e == "" and account.has_item(str(pick.id)) and account.coins() == before - int(pick.price), "bought (%s)" % e)
		game.profile_ui._bought(pick)
		game.profile_ui._wear(pick)
		check(str(account.look().get(str(pick.slot), "")) == str(pick.key), "worn")
		await shot("14_wearing", 40)
		for i in 90: await process_frame
		await account.refresh_me()
		check(str(account.look().get(str(pick.slot), "")) == str(pick.key), "the server keeps the look")
	var dear: Dictionary = {}
	for id: String in account.catalog:
		if int(account.catalog[id].get("price", 0)) > account.coins(): dear = account.catalog[id]
	if not dear.is_empty():
		var e2: String = await account.buy(str(dear.id))
		check(e2 != "" and not account.has_item(str(dear.id)), "what the coins can't cover is refused (%s)" % e2)
	# The account tab: the portrait of the survivor, a new name.
	game.profile_ui.show_tab("account")
	await game.profile_ui._take_portrait()
	check(account.picture_ver() > 0, "the portrait is the profile picture")
	check(await wait_for(func(): return account.picture(account.account_id(), account.picture_ver()) != null, 8.0), "the picture comes back")
	var ne: String = await account.set_display_name("Night Tester")
	check(ne == "" and account.display_name() == "Night Tester", "a new name (%s)" % ne)
	game.profile_ui.show_tab("account")
	await shot("15_account", 40)
	game.profile_ui.show_tab("overview")
	await shot("16_overview_picture", 40)
	game.profile_ui._back()
	await shot("17_home_picture", 30)
	# Sign out and back in with the same password.
	account.sign_out()
	check(not account.signed(), "signed out")
	var le: String = await account.login(user, "sleep1")
	check(le == "" and account.signed() and account.display_name() == "Night Tester", "signed in again (%s)" % le)
	_finish()

func _finish() -> void:
	print("ACCOUNT_VIEWS ", "ok" if failed.is_empty() else "FAIL: " + str(failed))
	quit(0 if failed.is_empty() else 1)
