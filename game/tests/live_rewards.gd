extends SceneTree
## 0.94: rewards as they are earned. A fresh account hosts a story game with two of the squad AI and:
##   - kills infected through the game's own damage (one with a headshot): within a few seconds the server has paid
##     coins and experience for them, the account's balance moves while the game goes on, "First Infected" unlocks,
##     the corner chip shows the coins;
##   - a revive and a heal of a teammate are paid; one by the squad AI is not;
##   - the game is won: the end adds the win, the first win of the day and time played; the Coin Rewards screen comes
##     up over the results with those lines; the results show the awards;
##   - the next game starts: the Coin Rewards screen shows the game before it at the side and goes by itself;
##   - the debug menu is used: nothing more is paid in that game (a kill after it earns nothing);
##   - the game is left: back at the menu, its Coin Rewards come up once.
## Needs a running accounts server with the progress file (never the live one):
##   python -I server/accounts/sleep_accounts.py --port 18482 --db <tmp>/a.db --catalog game/assets/store/catalog.json
##     --progress game/assets/progress/progress.json --no-proxy
##   godot --headless --path game --script res://tests/live_rewards.gd -- --api=http://127.0.0.1:18482/api/v1
var game
var Account
var Rewards
var failed: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failed.append(label)
	print("LIVE CHECK %s %s" % [label, ok])

func find_text(n: Node, part: String) -> bool:
	if n is Label and (n as Label).text.contains(part) and (n as Label).is_visible_in_tree(): return true
	for c in n.get_children():
		if find_text(c, part): return true
	return false

## Real seconds (headless frames run uncapped).
func wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end: await process_frame

func wait_for(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call(): return true
		await process_frame
	return cond.call()

## Kills one infected in front of the host through mission.damage (the path every hit takes).
func kill_one(session, bone: String) -> bool:
	var m = session.mission
	var me: Dictionary = session.team[session.local_id()]
	var at: Vector3 = (me.pos as Vector3) + Vector3(0, 0, -4)
	# (exactly there: the spawn director would otherwise hold it until it can come out unseen)
	m._exact_spawn = true
	var z = m.spawn(m.ground(at), false, false, 0)
	m._exact_spawn = false
	if z == null: return false
	await physics_frame
	var id := -1
	for k in m.enemies:
		if m.enemies[k] == z: id = int(k)
	if id < 0: return false
	for i in 6:
		if not m.enemies.has(id): break
		m.damage(session.local_id(), id, bone, z.global_position + Vector3.UP * 1.6, Vector3.FORWARD, 400.0, 1.0)
		await physics_frame
	return not m.enemies.has(id) or int(m.enemies[id].hp) <= 0

func run() -> void:
	Account = root.get_node("/root/Account")
	Rewards = root.get_node("/root/Rewards")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--api="): Account.base_url = a.trim_prefix("--api=")
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	var user := "lr%d" % (randi() % 1000000)
	var err: String = await Account.register(user, "sixsix", "Tester")
	check(err == "" and Account.signed(), "registered")
	var coins0: int = Account.coins()
	var session = game.coop
	session.host()
	session.add_bot()
	session.add_bot()
	session.start_game()
	for i in 60: await physics_frame
	session.harmless = true
	check(await wait_for(func(): return Rewards.live, 10.0), "the game opened on the server (live)")
	# --- kills, as they happen
	var k1: bool = await kill_one(session, "head")
	var k2: bool = await kill_one(session, "chest")
	var k3: bool = await kill_one(session, "chest")
	check(k1 and k2 and k3, "three infected killed through damage()")
	check(await wait_for(func(): return Account.coins() > coins0, 8.0), "coins paid during the game %d -> %d" % [coins0, Account.coins()])
	check(Rewards.game_coins >= 3, "this game's coins so far %d" % Rewards.game_coins)
	check(Rewards.achieved().has("kills_1"), "First Infected unlocked live")
	check(Rewards.toasts._chip_t > 0.0 or Rewards.toasts._cards.get_child_count() > 0, "the corner shows what was paid")
	await Account.refresh_me()
	var st: Dictionary = Account.me.get("stats", {})
	check(int(st.get("kills", 0)) == 3 and int(st.get("headshots", 0)) == 1, "the account counts 3 kills, 1 headshot: %s" % st)
	# --- a revive and a heal of a teammate (the host credits them); the squad AI earn nothing
	var bot: int = -1
	for id: int in session.team:
		if session.is_bot(id): bot = id
	var before: int = Rewards.game_coins
	session.revived(session.local_id(), bot)
	session.credit(session.local_id(), {"heal": 1})
	session.credit(bot, {"kill": 1})
	check(await wait_for(func(): return Rewards.game_coins >= before + 7, 8.0), "revive + heal paid (%d -> %d)" % [before, Rewards.game_coins])
	# --- the win
	session.team[session.local_id()]["revives"] = 1
	session._game_t0 -= 150.0
	session.mission.stage = session.mission.WON
	check(await wait_for(func(): return session.account_report.has("xp"), 15.0), "the end was scored %s" % session.account_report)
	await wait(0.5)
	var last: Dictionary = Rewards.last
	var kinds := {}
	for l: Dictionary in last.get("lines", []): kinds[str(l.kind) + ":" + str(l.get("ref", ""))] = true
	print("LIVE last ", last)
	check(kinds.has("event:kill") and kinds.has("event:headshot") and kinds.has("win:") and kinds.has("first_win:") and kinds.has("time:"),
		"the game's lines: kills, headshots, win, first win, time " + str(kinds.keys()))
	check(kinds.has("accolade:revives") or kinds.has("accolade:mvp") or kinds.has("accolade:kills"), "an award was paid")
	check(Rewards.screen.visible and find_text(Rewards.screen, "This game"), "the Coin Rewards screen is up over the results")
	check(find_text(game, "MVP") or find_text(game, "Most kills"), "the results show the awards")
	check(find_text(Rewards.screen, "First win of the day"), "the screen lists the first win of the day")
	var coins_after_win: int = Account.coins()
	Rewards.screen.close()
	# --- the next game: the one before it at the side
	session.end_session()
	for i in 30: await process_frame
	session.host()
	session.start_game()
	for i in 60: await physics_frame
	session.harmless = true
	check(await wait_for(func(): return Rewards.screen.visible and find_text(Rewards.screen, "Your last game"), 10.0), "the next game shows the last one at the side")
	check(await wait_for(func(): return not Rewards.screen.visible, 12.0), "and it goes by itself")
	# --- the debug menu: nothing more paid in this game
	var k4: bool = await kill_one(session, "chest")
	await wait_for(func(): return Account.coins() > coins_after_win, 8.0)
	var c1: int = Account.coins()
	check(k4 and c1 > coins_after_win, "a kill in the second game is paid (%d -> %d)" % [coins_after_win, c1])
	session.debug_used()
	await wait(0.3)
	check(Rewards.stopped == "debug", "the debug menu stops this game's rewards")
	var k5: bool = await kill_one(session, "head")
	await wait(4.0)
	check(k5 and Account.coins() == c1, "a kill after the debug menu earns nothing (%d)" % Account.coins())
	# --- left half way: its Coin Rewards when the menu comes back
	session._game_t0 -= 90.0
	session.end_session()
	# (as after main._restart: a fresh world, at the menu before the server has answered)
	game.started = false
	game._show_menu("multiplayer")
	check(await wait_for(func(): return Rewards.screen.visible and find_text(Rewards.screen, "The game you left"), 10.0), "back at the menu: the game you left (answer after the menu)")
	check(find_text(Rewards.screen, "The debug menu was used in this game."), "it says the debug menu stopped it")
	print("LIVE RESULT ", "ok" if failed.is_empty() else "FAILED %s" % [failed])
	quit(0 if failed.is_empty() else 1)
