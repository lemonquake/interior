extends SceneTree
## 0.94: the rewards' screens, drawn against a local accounts server (never the live one): three accounts earn as they
## play (live /earn), then the third's Profile: Contracts with the level road, Achievements (all, then one group), the
## title picker and a title worn, Leaderboards (this week and all time, everyone); the corner as coins and an
## achievement come in; the Coin Rewards screen as a game ends, at the side as the next starts, after leaving.
## Pictures with --shots=<dir>.
##   python -I server/accounts/sleep_accounts.py --port 18482 --db <tmp>/a.db --catalog game/assets/store/catalog.json
##     --progress game/assets/progress/progress.json --no-proxy
##   godot --path game --script res://tests/progress_views.gd -- --api=http://127.0.0.1:18482/api/v1 --shots=<dir>
var game
var Account
var Rewards
var out := ""
var failed: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failed.append(label)
	print("PROGRESS CHECK %s %s" % [label, ok])

func shot(label: String, frames := 40) -> void:
	for i in frames: await process_frame
	if out == "" or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .9)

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
	if n is Label and (n as Label).text.contains(part) and (n as Label).is_visible_in_tree(): return true
	if n is Button and (n as Button).text.contains(part.to_upper()) and (n as Button).is_visible_in_tree(): return true
	for c in n.get_children():
		if find_text(c, part): return true
	return false

## One account that has played: a game opened on the server and `counts` earned in it.
func played(user: String, shown: String, counts: Dictionary) -> void:
	var err: String = await Account.register(user, "sixsix", shown)
	check(err == "", "registered " + user)
	var run := "test-%s-%d" % [user, randi() % 100000]
	var r: Dictionary = await Account.post_api("/play/start", {"run": run, "mode": "survive"})
	check(r.ok, "play opened for " + user)
	var e: Dictionary = await Account.post_api("/earn", {"run": run, "counts": counts})
	check(e.ok, "earned for %s %s" % [user, e.get("error", "")])

func run() -> void:
	var api := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): out = a.trim_prefix("--shots=")
		if a.begins_with("--api="): api = a.trim_prefix("--api=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	Account = root.get_node("/root/Account")
	Rewards = root.get_node("/root/Rewards")
	if api != "": Account.base_url = api
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	var tag := str(randi() % 100000)
	await played("pa" + tag, "Ana", {"kill": 58, "headshot": 22, "special": 6, "k.runner": 3, "w.rifle": 40, "built": 30})
	Account.sign_out()
	await played("pb" + tag, "Ben", {"kill": 41, "headshot": 9, "w.shotgun": 30, "revive": 3})
	Account.sign_out()
	await played("pc" + tag, "Tester", {"kill": 33, "headshot": 12, "special": 2, "k.armored": 1, "heal": 4, "w.pistol": 20, "built": 12})
	await Account.refresh_me()
	check(Rewards.achieved().size() >= 4, "achievements unlocked by play: %d" % Rewards.achieved().size())
	check(Rewards.contracts().size() == 6, "three daily and three weekly contracts")
	# --- the Profile's new tabs
	game.open_profile("contracts")
	var pui = game.profile_ui
	check(is_instance_valid(pui) and pui.visible and pui.tab == "contracts", "Contracts opens")
	check(find_text(pui, "Level road"), "the level road is on Contracts")
	await shot("01_contracts", 60)
	pui._body.get_parent().scroll_vertical = 100000
	await shot("02_contracts_road", 20)
	pui.show_tab("achievements")
	await wait(1.0)
	check(pui._ach_grid != null and pui._ach_grid.get_child_count() == Rewards.achievements().size(), "every achievement listed (%d)" % (pui._ach_grid.get_child_count() if pui._ach_grid else -1))
	await shot("03_achievements", 20)
	pui.ach_group = "Specials"
	pui._build_ach_grid()
	await wait(.5)
	await shot("04_achievements_specials", 20)
	# A title: the first gold or platinum one (given here by the test, as the server would by play).
	var title_id := ""
	for a: Dictionary in Rewards.achievements():
		if bool(a.get("title", false)) and Rewards.achieved().has(str(a.id)): title_id = str(a.id)
	pui._title_picker()
	await shot("05_title_picker", 20)
	if title_id != "":
		await pui._pick_title(title_id)
		check(Rewards.title() == title_id and pui._title.visible, "a title chosen shows under the name")
	else:
		var bad: String = await Rewards.set_title("kills_1")
		check(bad != "", "a title that isn't a title is refused (%s)" % bad)
		if is_instance_valid(pui._modal): pui._modal.queue_free()
	pui.show_tab("boards")
	check(await wait_for(func(): return pui._board_list != null and pui._board_list.get_child_count() >= 3, 8.0), "the board lists the three players")
	check(find_text(pui._board_list, "Ana"), "the leader is on the board")
	await shot("06_board_week", 20)
	pui.board = "headshots"
	pui.board_period = "all"
	pui._build_boards_again()
	await wait_for(func(): return pui._board_list.get_child_count() >= 3, 8.0)
	await shot("07_board_headshots_all", 20)
	pui._back()
	# --- the corner: coins and an achievement as they come
	Rewards.toasts.show_result({"gained": {"coins": 31, "xp": 120}, "lines": [{"kind": "achievement", "ref": "kills_50", "coins": 75},
		{"kind": "contract", "ref": str(Rewards.contracts()[0].id), "coins": 100}]}, Account.level())
	await shot("08_corner", 20)
	# --- the Coin Rewards screen: the end of a game, the side panel at the next start
	var sample := {"mode": "survive", "result": "done", "coins": 412, "xp": 1380, "lines": [
		{"kind": "event", "ref": "kill", "count": 86, "coins": 86, "xp": 688}, {"kind": "event", "ref": "headshot", "count": 31, "coins": 31, "xp": 124},
		{"kind": "event", "ref": "special", "count": 4, "coins": 20, "xp": 80}, {"kind": "event", "ref": "night", "count": 3, "coins": 120, "xp": 360},
		{"kind": "achievement", "ref": "kills_50", "count": 1, "coins": 75, "xp": 0}, {"kind": "accolade", "ref": "kills", "count": 1, "coins": 25, "xp": 50},
		{"kind": "time", "ref": "", "count": 1260, "coins": 0, "xp": 312}, {"kind": "party", "ref": "", "count": 1, "coins": 30, "xp": 0}]}
	Rewards.screen.show_summary(sample, "end")
	await shot("09_coin_rewards_end", 30)
	Rewards.screen.close()
	await wait(.4)
	Rewards.screen.show_summary(sample, "start")
	await shot("10_coin_rewards_start", 30)
	print("PROGRESS RESULT ", "ok" if failed.is_empty() else "FAILED %s" % [failed])
	quit(0 if failed.is_empty() else 1)
