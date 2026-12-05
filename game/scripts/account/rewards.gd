extends Node
## 0.94: rewards as they are earned (autoload "Rewards"). Every infected killed, headshot, special, boss, player
## killed in PvP, revive, heal, piece built, night survived, chapter cleared and round won is counted here as it
## happens and sent to the accounts server every few seconds (POST /earn), which pays coins and experience at once,
## levels up, unlocks achievements and moves contracts on, and answers with what was gained (shown small in the corner,
## reward_toasts.gd). Nothing is decided here: the server checks every count against how fast play can earn it.
##
## The host says what each player did (session.credit → `kill` / `add` on that player's own game); the player's own
## game adds what it did it with (its gun's family, or its grenade), which only it knows.
##
## A game opens with `begin` (POST /play/start, which answers with the game before it: the Coin Rewards screen shows
## it as this one starts) and closes with `finish` (POST /match with `live`: the win, the first win of the day, the
## awards, time played), whose line-by-line rewards the Coin Rewards screen shows (coin_rewards_ui.gd) when the game
## ends or is left. The debug menu used in a game stops it earning (`stop`).

signal earned(result: Dictionary)          ## a batch came back: {gained {coins, xp}, lines [...], profile {...}}
signal summary_ready(summary: Dictionary, when: String)   ## a game's rewards line by line ("start", "end", "left")

const PROGRESS_PATH := "res://assets/progress/progress.json"
const FLUSH_EVERY := 2.5
## Sent at once rather than with the next batch: the big ones.
const SOON := ["boss", "chapter", "night", "round"]
## The weapon groups achievements and contracts count by (gun_holds.gd's families).
const GROUPS := {"pistol": "pistol", "machine_pistol": "pistol", "hand_cannon": "pistol", "revolver": "pistol",
	"smg": "smg", "smg_compact": "smg", "rifle": "rifle", "battle_rifle": "rifle", "pump": "shotgun", "lever": "shotgun",
	"break": "shotgun", "auto_shotgun": "shotgun", "bolt": "sniper", "bolt_heavy": "sniper", "dmr": "sniper"}

var progress: Dictionary = {}
var ach_by := {}
var run := ""
var mode := ""
var live := false              ## this game earns (signed in and opened on the server)
var stopped := ""              ## why this game stopped earning ("debug")
var previous: Dictionary = {}  ## the game before this one (shown as this one starts)
var last: Dictionary = {}      ## the last game's rewards (shown as it ends or is left)
var pending_show := ""         ## "left": the menu shows `last` when it comes up
var game_coins := 0            ## earned so far this game
var game_xp := 0
var level_at_start := 0         ## the level when this game began (the results say if it went up)
var _queue := {}
var _sending := false
var _t := 0.0
var _last_shot := -100.0
var _shot_group := ""
var _shot_id := "-"
var _holds: GDScript = null
var _last_nade := -100.0
var toasts: CanvasLayer
var screen: CanvasLayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_progress()
	_holds = load("res://scripts/coop/gun_holds.gd")
	toasts = load("res://scripts/account/reward_toasts.gd").new()
	add_child(toasts)
	screen = load("res://scripts/account/coin_rewards_ui.gd").new()
	add_child(screen)

func _load_progress() -> void:
	var f := FileAccess.open(PROGRESS_PATH, FileAccess.READ)
	if f == null: return
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary: progress = d
	for a: Dictionary in progress.get("achievements", []): ach_by[str(a.id)] = a

func achievement(id: String) -> Dictionary: return ach_by.get(id, {})
func achievements() -> Array: return progress.get("achievements", [])
func achieved() -> Dictionary: return Account.me.get("achieved", {}) if Account.me.get("achieved") is Dictionary else {}
func contracts() -> Array: return Account.me.get("contracts", []) if Account.me.get("contracts") is Array else []
func road() -> Dictionary: return progress.get("road", {})
func boards() -> Array: return progress.get("boards", [])
func accolade_name(id: String) -> String: return str(progress.get("accolades", {}).get(id, id))
## The title a player shows: the name of the achievement it came from ("" for none).
func title_name(id: String) -> String: return str(ach_by.get(id, {}).get("name", "")) if id != "" else ""
## A title another player says they wear: kept only if it is one (a gold or platinum achievement's).
func title_ok(id: String) -> String: return id if id != "" and bool(ach_by.get(id, {}).get("title", false)) else ""

## What a stat stands at for an achievement's progress bar (the account's numbers; level and owned items too).
func stat_value(stat: String) -> int:
	if stat == "level": return Account.level()
	if stat == "owned":
		var n := 0
		for id in Account.owned(): if int(Account.item(str(id)).get("price", 0)) > 0: n += 1
		return n
	return Account.stat(stat)

# ---------------------------------------------------------------- a game

## A squad game began on this player's game (session.begin): open it on the server.
func begin(run_id: String, game_mode: String) -> void:
	run = run_id
	mode = game_mode
	_queue.clear()
	stopped = ""
	game_coins = 0
	game_xp = 0
	level_at_start = Account.level()
	live = false
	_t = 0.0
	if not Account.signed() or run_id == "": return
	var r: Dictionary = await Account.post_api("/play/start", {"run": run_id, "mode": game_mode})
	if run != run_id: return
	if not r.ok: return
	live = true
	previous = r.data.get("previous", {}) if r.data.get("previous") is Dictionary else {}
	if not previous.is_empty(): summary_ready.emit(previous, "start")

## Something this player did (the host said so, or this game saw it). Counted with the next batch.
func add(key: String, n := 1) -> void:
	if run == "" or stopped != "" or n <= 0 or not Account.signed(): return
	_queue[key] = int(_queue.get(key, 0)) + n
	if key in SOON: _t = FLUSH_EVERY

## The host credited this player a kill (`keys`: kill, headshot, special, k.<kind>, boss ...): what it was done with
## is this game's to say: its grenade if one of its own went off just before, else the gun it last fired.
func kill(keys: Dictionary) -> void:
	for k: String in keys: add(k, int(keys[k]))
	if not keys.has("kill"): return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_nade < 1.5 and now - _last_shot > .35:
		add("grenade_kill")
		add("w.grenade")
	elif _shot_group != "" and now - _last_shot < 2.5:
		add("w." + _shot_group)

## This player's own gun fired (gun.gd): which group it belongs to, for the kill that may follow.
func shot(weapon_id: String) -> void:
	_last_shot = Time.get_ticks_msec() / 1000.0
	if weapon_id == _shot_id: return
	_shot_id = weapon_id
	var fam: String = _holds.family_of(weapon_id) if weapon_id != "" else ""
	_shot_group = str(GROUPS.get(fam, ""))

## This player's own grenade went off (grenade.gd).
func grenade_blew() -> void: _last_nade = Time.get_ticks_msec() / 1000.0

## The debug menu was used in this game: nothing more is counted in it.
func stop(why: String) -> void:
	if run == "" or stopped != "": return
	stopped = why
	_queue.clear()
	toasts.note_stopped()

func _process(delta: float) -> void:
	if run == "" or not live: return
	_t += delta
	if _t >= FLUSH_EVERY and not _queue.is_empty() and not _sending: _flush()

func _flush() -> void:
	_t = 0.0
	if _queue.is_empty() or _sending: return
	_sending = true
	var send := _queue.duplicate()
	var for_run := run
	_queue.clear()
	var r: Dictionary = await Account.post_api("/earn", {"run": for_run, "counts": send})
	_sending = false
	if r.ok:
		_apply(r.data)
	elif int(r.status) == 0 and for_run == run:
		# Offline for a moment: back in the queue for the next try.
		for k: String in send: _queue[k] = int(_queue.get(k, 0)) + int(send[k])

func _apply(d: Dictionary) -> void:
	var p: Dictionary = d.get("profile", {}) if d.get("profile") is Dictionary else {}
	var prof: Dictionary = Account.me.get("profile", {})
	var level_was := Account.level()
	for k in ["level", "xp", "need", "coins"]:
		if p.has(k): prof[k] = int(p[k])
	var gained: Dictionary = d.get("gained", {}) if d.get("gained") is Dictionary else {}
	game_coins += int(gained.get("coins", 0))
	game_xp += int(gained.get("xp", 0))
	var lines: Array = d.get("lines", []) if d.get("lines") is Array else []
	var took: Dictionary = d.get("took", {}) if d.get("took") is Dictionary else {}
	var st: Dictionary = Account.me.get("stats", {}) if Account.me.get("stats") is Dictionary else {}
	for l: Dictionary in lines:
		match str(l.get("kind", "")):
			"achievement":
				if not Account.me.get("achieved") is Dictionary: Account.me["achieved"] = {}
				Account.me["achieved"][str(l.ref)] = Time.get_unix_time_from_system()
			"item":
				if not str(l.ref) in Account.owned(): (Account.me["owned"] as Array).append(str(l.ref))
	# The account's own numbers follow (the Profile's bars), counted the server's way.
	var ev: Dictionary = progress.get("events", {})
	for k: String in took:
		var stat := str(ev.get(k, {}).get("stat", k)) if ev.has(k) else k
		st[stat] = int(st.get(stat, 0)) + int(took[k])
	if not Account.me.has("stats"): Account.me["stats"] = st
	earned.emit(d)
	toasts.show_result(d, level_was)
	if Account.level() != level_was: Account.changed.emit()

## The game ended (`how` "" or "quit"): what is still waiting goes, then the end (the win, the awards, time played).
## Returns the old report's fields with `rewards` (line by line) added.
func finish(how: String, result: String, duration: int, game_stats: Dictionary, accolades: Array = []) -> Dictionary:
	var for_run := run
	var was_live := live
	run = ""
	live = false
	if for_run == "" or not Account.signed(): return {}
	if was_live and not _queue.is_empty() and stopped == "":
		var send := _queue.duplicate()
		_queue.clear()
		var e: Dictionary = await Account.post_api("/earn", {"run": for_run, "counts": send})
		if e.ok: _apply(e.data)
	_queue.clear()
	var body := {"mode": mode, "result": result, "duration": duration, "stats": game_stats, "run": for_run,
		"live": was_live, "accolades": accolades}
	var r: Dictionary = await Account.post_api("/match", body)
	if not r.ok: return {"error": r.error}
	var prof: Dictionary = Account.me.get("profile", {})
	prof["level"] = int(r.data.get("level", Account.level()))
	prof["xp"] = int(r.data.get("into", Account.xp()))
	prof["need"] = int(r.data.get("need", Account.need()))
	prof["coins"] = int(r.data.get("total_coins", Account.coins()))
	last = r.data.get("rewards", {}) if r.data.get("rewards") is Dictionary else {}
	if not last.is_empty():
		if stopped != "": last["stopped"] = stopped
		if how == "quit":
			# Shown when the menu comes back, or now if it already has (the answer came after it).
			pending_show = "left"
			var main := get_tree().current_scene
			if main != null and main.get("started") == false and str(main.get("current_menu")) in ["home", "multiplayer"]: show_pending()
		else: summary_ready.emit(last, "end")
	Account.refresh_me()
	Account.changed.emit()
	return r.data

## The menu came up after a game was left: its rewards, once.
func show_pending() -> void:
	if pending_show == "" or last.is_empty(): return
	var when := pending_show
	pending_show = ""
	summary_ready.emit(last, when)

# ---------------------------------------------------------------- contracts, titles, leaderboards

func reroll(kind: String, slot: int) -> String:
	var r: Dictionary = await Account.post_api("/contracts/reroll", {"kind": kind, "slot": slot})
	if not r.ok: return r.error
	Account.me["contracts"] = r.data.get("contracts", contracts())
	Account.me["rerolls"] = int(r.data.get("rerolls", 0))
	Account.changed.emit()
	return ""

func set_title(id: String) -> String:
	var r: Dictionary = await Account.post_api("/title", {"title": id})
	if not r.ok: return r.error
	Account.me["profile"]["title"] = str(r.data.get("title", id))
	Account.changed.emit()
	return ""

func title() -> String: return str(Account.profile().get("title", ""))

func leaderboard(board: String, period: String, scope: String) -> Dictionary:
	var r: Dictionary = await Account.get_api("/leaderboard?board=%s&period=%s&scope=%s" % [board.uri_encode(), period.uri_encode(), scope.uri_encode()])
	return r.data if r.ok and r.data is Dictionary else {"error": r.error}
