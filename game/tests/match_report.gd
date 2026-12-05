extends SceneTree
## 0.89: a squad game earns the signed-in account its XP and coins: a fresh account plays the squad game to a win,
## the server scores it once (ACCOUNT_MATCH), the results show "+N XP • +N coins", the account's level/xp/coins move;
## then a second game is left half way (quit) and still reaches the server. Needs a running accounts server:
##   python server/accounts/sleep_accounts.py --port 18481 --db <tmp>/a.db --catalog game/assets/store/catalog.json --no-proxy
##   godot --headless --path game --script res://tests/match_report.gd -- --api=http://127.0.0.1:18481/api/v1
var game
var Account
var failed: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failed.append(label)
	print("MATCH CHECK %s %s" % [label, ok])

func find_text(n: Node, part: String) -> bool:
	if n is Label and (n as Label).text.contains(part): return true
	for c in n.get_children():
		if find_text(c, part): return true
	return false

func run() -> void:
	Account = root.get_node("/root/Account")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--api="): Account.base_url = a.trim_prefix("--api=")
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	var user := "mr%d" % (randi() % 1000000)
	var err: String = await Account.register(user, "sixsix", "Tester")
	check(err == "" and Account.signed(), "registered")
	var xp0: int = Account.xp() + Account.level() * 100000
	var coins0: int = Account.coins()
	var session = game.coop
	session.host()
	session.start_game()
	for i in 60: await physics_frame
	var m = session.mission
	session.harmless = true
	var me: Dictionary = session.team[session.local_id()]
	me["kills"] = 7
	me["heads"] = 2
	me["shots"] = 40
	me["hits"] = 20
	# Under 45 s a game earns nothing (the server's rule): this one "took" two minutes.
	session._game_t0 -= 120.0
	var run_id: String = session._game_run
	m.stage = m.WON
	var t := 0.0
	while t < 15.0 and session.account_report.is_empty():
		await process_frame
		t += 1.0 / 60.0
	check(session.account_report.has("xp") and int(session.account_report.xp) > 0, "scored %s" % session.account_report)
	for i in 30: await process_frame
	check(find_text(game, "XP  •  +"), "results show the earned line")
	check(Account.coins() > coins0, "coins %d -> %d" % [coins0, Account.coins()])
	check(Account.xp() + Account.level() * 100000 > xp0, "xp moved")
	# The same run is never scored twice.
	var again: Dictionary = await Account.report_match("mission", "win", 60, {"kills": 7}, run_id)
	check(again.has("error"), "the same run is not scored twice %s" % again)
	# Quit half way through a second game: still reported.
	session.end_session()
	for i in 30: await process_frame
	session.host()
	session.start_game()
	for i in 60: await physics_frame
	session.team[session.local_id()]["kills"] = 3
	session._game_t0 -= 90.0
	session.end_session()
	var st: Dictionary = {}
	for i in 20:
		for f in 30: await process_frame
		await Account.refresh_me()
		st = Account.me.get("stats", {}) if Account.me.get("stats") is Dictionary else {}
		if int(st.get("matches", 0)) >= 2: break
	print("MATCH stats ", st)
	# (0.94: kills are paid as they happen, never from the end's numbers: the 7 and 3 set here by hand count nothing.)
	check(int(st.get("matches", 0)) == 2 and int(st.get("kills", 0)) == 0, "the game left half way still counts")
	print("MATCH RESULT ", "ok" if failed.is_empty() else "FAILED %s" % [failed])
	quit(0 if failed.is_empty() else 1)
