extends Node
## 0.89: the player's account (autoloaded as Account). Everything the Sleep server keeps for a player goes through here:
## signing in and out, the profile (in-game name, look, picture, settings, level, experience, coins, stats, games
## played), the Sleepy Store, friends, the party, rooms by code, Quick Play, and the live events (invites, requests,
## who came online), which arrive by a long poll the server answers the moment something happens.
##
## The server: server/accounts/sleep_accounts.py behind Caddy (HTTPS). SLEEP_ACCOUNTS_URL points tests at one on this PC.
## Offline (no server, or "Play offline"): a guest profile kept on this computer; the store and friends wait for a
## sign-in; LAN games still work. The last profile seen is cached, so a signed-in player who loses the server keeps
## their look and name.

signal changed                       ## the profile, look, coins, level or stats changed
signal signed_in
signal signed_out
signal social_changed                ## friends, requests, recent players or the party changed
signal live_event(e: Dictionary)     ## one event from the server (friend_request, party_invite, room_invite, party_room…)
signal picture_ready(id: int)        ## a player's picture arrived
signal connection(online: bool)

const CFG := "user://account.cfg"
const CACHE := "user://account_cache.json"
const GUEST := "user://guest_profile.cfg"
const PICTURES := "user://pictures"
const DEFAULT_URL := "https://sleep.15-235-246-87.sslip.io/api/v1"
const PW_MIN := 6
const LOOK_KEYS := ["character", "outfit", "hair", "hair_color", "head", "face", "banner", "frame"]

var base_url: String = OS.get_environment("SLEEP_ACCOUNTS_URL") if OS.get_environment("SLEEP_ACCOUNTS_URL") != "" else DEFAULT_URL
var token := ""
var username := ""
## The server's /me: {account, profile {name, look, settings, picture, level, xp, need, coins}, stats, owned, matches}.
var me := {}
var guest := false
## "Keep me signed in": off, the sign-in lasts until the game closes (the token is not written down).
var remember := true
var online := false
var busy := false
var social := {"friends": [], "requests": [], "sent": [], "recent": [], "party": null}
## Every catalog item by id (game/assets/store/catalog.json).
var catalog := {}
var _seq := 0
var _polling := false
var _poll_req: HTTPRequest
var _profile_dirty := {}
var _profile_at := 0.0
var _presence := {}
var _presence_at := 0.0
var _social_at := 0.0
var _pics := {}          # id -> [ver, Texture2D]
var _pic_wait := {}      # "id:ver" -> true while fetching
var _settings_at := 0.0
var _started := false
## Tests, captures and audits (any run with game arguments, or --script) share this computer's user:// with the real
## game: they never write the sign-in down, and start as a guest unless they sign in themselves.
var ephemeral: bool = "--script" in OS.get_cmdline_args() or not OS.get_cmdline_user_args().is_empty()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_catalog()
	# 0.89: invites and friend requests, shown wherever the player is (scripts/account/toasts.gd).
	add_child(load("res://scripts/account/toasts.gd").new())
	var cfg := ConfigFile.new()
	DirAccess.make_dir_recursive_absolute(PICTURES)
	if ephemeral:
		guest = true
		_load_guest()
		return
	if cfg.load_encrypted_pass(CFG, _key()) == OK:
		token = str(cfg.get_value("account", "token", ""))
		username = str(cfg.get_value("account", "username", ""))
		guest = bool(cfg.get_value("account", "guest", false))
		remember = bool(cfg.get_value("account", "remember", true))
	if FileAccess.file_exists(CACHE):
		var data = JSON.parse_string(FileAccess.get_file_as_string(CACHE))
		if data is Dictionary and token != "": me = data
	if guest: _load_guest()
	DirAccess.make_dir_recursive_absolute(PICTURES)
	if get_node_or_null("/root/GameSettings") != null and GameSettings.has_signal("changed"):
		GameSettings.changed.connect(_settings_changed)

## Tests and the boot scene call this once: a remembered sign-in is checked with the server (quietly).
func start() -> void:
	if _started: return
	_started = true
	if token != "": _resume()

func _key() -> String:
	return ("sleep-%s-account" % OS.get_unique_id()).sha256_text()

func _save_cfg() -> void:
	if ephemeral: return
	var cfg := ConfigFile.new()
	cfg.set_value("account", "token", token if remember else "")
	cfg.set_value("account", "username", username)
	cfg.set_value("account", "remember", remember)
	cfg.set_value("account", "guest", guest)
	cfg.save_encrypted_pass(CFG, _key())

func _save_cache() -> void:
	if guest or me.is_empty() or not remember or ephemeral: return
	var f := FileAccess.open(CACHE, FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(me))

# ---------------------------------------------------------------- what the game asks

func signed() -> bool: return token != "" and not me.is_empty() and not guest
## Can play: signed in (or kept from a sign-in), or a guest.
func ready_to_play() -> bool: return guest or (token != "" and not me.is_empty())
func account_id() -> int: return int(me.get("account", {}).get("id", 0)) if signed() else 0
func profile() -> Dictionary: return me.get("profile", {})
func display_name() -> String: return str(profile().get("name", "Survivor"))
func level() -> int: return int(profile().get("level", 0))
func xp() -> int: return int(profile().get("xp", 0))
func need() -> int: return int(profile().get("need", 400 + level() * 160))
func coins() -> int: return int(profile().get("coins", 0))
func picture_ver() -> int: return int(profile().get("picture", 0))
func stats() -> Dictionary: return me.get("stats", {})
func stat(key: String) -> int: return int(stats().get(key, 0))
func matches() -> Array: return me.get("matches", [])
func owned() -> Array: return me.get("owned", [])
func look() -> Dictionary:
	var l: Dictionary = profile().get("look", {})
	return l
func look_value(slot: String, fallback: Variant = "") -> Variant:
	var l := look()
	return l.get(slot, fallback)
func settings() -> Dictionary: return profile().get("settings", {})

## Free to everyone, or bought.
func has_item(id: String) -> bool:
	if not catalog.has(id): return false
	return int(catalog[id].get("price", 0)) == 0 or id in owned()

func item(id: String) -> Dictionary: return catalog.get(id, {})

func items_for(slot: String) -> Array:
	var out: Array = []
	for id: String in catalog:
		if str(catalog[id].get("slot", "")) == slot: out.append(catalog[id])
	return out

func _load_catalog() -> void:
	var path := "res://assets/store/catalog.json"
	if not FileAccess.file_exists(path): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		for it in data.get("items", []):
			if it is Dictionary: catalog[str(it.id)] = it

# ---------------------------------------------------------------- the server

## One call. Returns {ok, status, data, error}. Never blocks a frame: the request runs on its own thread.
func api(method: int, path: String, body: Variant = null, raw := PackedByteArray(), timeout := 15.0) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = timeout
	req.use_threads = true
	req.accept_gzip = true
	add_child(req)
	var headers := PackedStringArray(["Accept: application/json"])
	if token != "": headers.append("Authorization: Bearer " + token)
	var err := OK
	if raw.size() > 0:
		headers.append("Content-Type: image/png")
		err = req.request_raw(base_url + path, headers, method, raw)
	elif method == HTTPClient.METHOD_POST:
		headers.append("Content-Type: application/json")
		err = req.request(base_url + path, headers, method, JSON.stringify(body if body != null else {}))
	else:
		err = req.request(base_url + path, headers, method)
	if err != OK:
		req.queue_free()
		return {"ok": false, "status": 0, "data": {}, "error": "Couldn't reach the Sleep server."}
	var res: Array = await req.request_completed
	req.queue_free()
	var result: int = res[0]
	var code: int = res[1]
	var bytes: PackedByteArray = res[3]
	if result != HTTPRequest.RESULT_SUCCESS:
		print("Account: %s %s failed (HTTPRequest result %d)" % ["POST" if method == HTTPClient.METHOD_POST else "GET", path, result])
		_set_online(false)
		return {"ok": false, "status": 0, "data": {}, "error": "Couldn't reach the Sleep server. Check your connection."}
	_set_online(true)
	var data: Variant = {}
	var is_image := false
	for h: String in res[2]:
		if h.to_lower().begins_with("content-type: image/"): is_image = true
	if is_image: data = bytes
	elif bytes.size() > 0:
		var parsed = JSON.parse_string(bytes.get_string_from_utf8())
		if parsed is Dictionary: data = parsed
	if code == 401 and token != "" and not path in ["/login", "/register", "/password", "/delete"]:
		_ended()
	var ok := code >= 200 and code < 300
	var error := ""
	if not ok:
		error = str((data as Dictionary).get("error", "The server said no (%d)." % code)) if data is Dictionary else "The server said no (%d)." % code
	return {"ok": ok, "status": code, "data": data, "error": error}

func get_api(path: String, timeout := 15.0) -> Dictionary: return await api(HTTPClient.METHOD_GET, path, null, PackedByteArray(), timeout)
func post_api(path: String, body := {}) -> Dictionary: return await api(HTTPClient.METHOD_POST, path, body)

func _set_online(on: bool) -> void:
	if on == online: return
	online = on
	connection.emit(on)

# ---------------------------------------------------------------- signing in

func _device() -> String: return "%s %s" % [OS.get_name(), OS.get_model_name()]

## Returns "" when signed in, else what went wrong (to show under the fields).
func login(user: String, password: String) -> String:
	if busy: return "One moment…"
	busy = true
	var r := await post_api("/login", {"username": user.strip_edges(), "password": password, "device": _device()})
	busy = false
	if not r.ok: return r.error
	_take_session(r.data)
	return ""

func register(user: String, password: String, shown_name := "") -> String:
	if password.length() < PW_MIN: return "The password needs at least 6 characters."
	if busy: return "One moment…"
	busy = true
	var body := {"username": user.strip_edges(), "password": password, "device": _device(), "look": _local_look()}
	if shown_name.strip_edges() != "": body["name"] = shown_name.strip_edges()
	var r := await post_api("/register", body)
	busy = false
	if not r.ok: return r.error
	_take_session(r.data)
	return ""

func _take_session(data: Dictionary) -> void:
	token = str(data.get("token", ""))
	me = data.get("me", {})
	username = str(me.get("account", {}).get("username", username))
	guest = false
	_save_cfg()
	_save_cache()
	_after_sign_in()

## A remembered sign-in: the cached profile shows at once, the server confirms it.
func _resume() -> void:
	var r := await get_api("/me")
	if r.ok:
		me = r.data
		_save_cache()
		_after_sign_in()
	elif r.status == 0 and not me.is_empty():
		# The server is out of reach: carry on with the cached profile (online play waits for it).
		changed.emit()

func _after_sign_in() -> void:
	_apply_server_settings()
	_import_career()
	signed_in.emit()
	changed.emit()
	refresh_social()
	_poll_loop()

## Play without an account (no store, no friends; LAN games and the offline career only).
func play_offline() -> void:
	guest = true
	_load_guest()
	_save_cfg()
	signed_in.emit()
	changed.emit()

func sign_out() -> void:
	if token != "" and not guest: post_api("/logout", {})
	_ended()

func _ended() -> void:
	var was := token != "" or guest
	token = ""
	me = {}
	guest = false
	_polling = false
	_poll_gen += 1
	_seq = 0
	social = {"friends": [], "requests": [], "sent": [], "recent": [], "party": null}
	# A cancelled request never fires request_completed: freeing it drops the loop that waits on it.
	if is_instance_valid(_poll_req):
		_poll_req.cancel_request()
		_poll_req.queue_free()
	_save_cfg()
	if FileAccess.file_exists(CACHE) and not ephemeral: DirAccess.remove_absolute(CACHE)
	if was:
		signed_out.emit()
		changed.emit()

func change_password(old: String, new: String) -> String:
	if new.length() < PW_MIN: return "The password needs at least 6 characters."
	var r := await post_api("/password", {"old": old, "new": new})
	return "" if r.ok else r.error

func delete_account(password: String) -> String:
	var r := await post_api("/delete", {"password": password})
	if not r.ok: return r.error
	_ended()
	return ""

# ---------------------------------------------------------------- the guest

func _load_guest() -> void:
	var cfg := ConfigFile.new()
	cfg.load(GUEST)
	var l := _local_look()
	for k: String in LOOK_KEYS:
		if cfg.has_section_key("look", k): l[k] = cfg.get_value("look", k)
	var lobby_cfg := ConfigFile.new()
	lobby_cfg.load("user://lobby.cfg")
	var n := str(lobby_cfg.get_value("lobby", "name", "Survivor"))
	var Career = load("res://scripts/coop/survive/career.gd")
	me = {"account": {"id": 0, "username": ""}, "profile": {"name": n, "look": l, "settings": {}, "picture": 0,
		"level": Career.rank(), "xp": Career.into(), "need": Career.need(Career.rank()), "coins": 0}, "stats": {}, "owned": [], "matches": []}

## The look kept on this computer before 0.89 (the lobby's chooser), so a new account starts in it.
func _local_look() -> Dictionary:
	var cfg := ConfigFile.new()
	var out := {"character": 0, "outfit": "default", "hair": "default", "hair_color": 0, "head": "", "face": "", "banner": "street", "frame": "rust"}
	if cfg.load("user://coop_look.cfg") == OK:
		out.character = int(cfg.get_value("look", "character", 0))
		out.outfit = str(cfg.get_value("look", "outfit", "default"))
		out.hair = str(cfg.get_value("look", "hair", "default"))
		out.hair_color = int(cfg.get_value("look", "hair_color", 0))
	return out

# ---------------------------------------------------------------- the profile

## Change some of the look: shown at once, sent to the server a moment later (several changes in one call).
func set_look(changes: Dictionary) -> void:
	var p: Dictionary = me.get("profile", {})
	var l: Dictionary = (p.get("look", {}) as Dictionary).duplicate()
	for k: String in changes:
		if k in LOOK_KEYS: l[k] = changes[k]
	p["look"] = l
	me["profile"] = p
	if guest:
		if not ephemeral:
			var cfg := ConfigFile.new()
			cfg.load(GUEST)
			for k: String in l: cfg.set_value("look", k, l[k])
			cfg.save(GUEST)
	else:
		var pending: Dictionary = _profile_dirty.get("look", {})
		pending.merge(changes, true)
		_profile_dirty["look"] = pending
		_profile_at = 0.6
		_save_cache()
	changed.emit()

func set_display_name(n: String) -> String:
	var clean := ""
	for c in n.strip_edges():
		if c.unicode_at(0) >= 32 and not c in "[]{}<>\\\"": clean += c
	clean = clean.substr(0, 18).strip_edges()
	if clean.length() < 2: return "A name needs at least two letters."
	if guest:
		if not ephemeral:
			var cfg := ConfigFile.new()
			cfg.load("user://lobby.cfg")
			cfg.set_value("lobby", "name", clean)
			cfg.save("user://lobby.cfg")
		me["profile"]["name"] = clean
		changed.emit()
		return ""
	var r := await post_api("/profile", {"name": clean})
	if not r.ok: return r.error
	me = r.data
	_save_cache()
	changed.emit()
	return ""

func _process(delta: float) -> void:
	if _profile_at > 0.0:
		_profile_at -= delta
		if _profile_at <= 0.0: _send_profile()
	if _presence_at > 0.0:
		_presence_at -= delta
		if _presence_at <= 0.0 and signed(): post_api("/presence", _presence)
	if _social_at > 0.0:
		_social_at -= delta
		if _social_at <= 0.0: refresh_social()
	if _settings_at > 0.0:
		_settings_at -= delta
		if _settings_at <= 0.0: _send_settings()

func _send_profile() -> void:
	if not signed() or _profile_dirty.is_empty(): return
	var body := _profile_dirty
	_profile_dirty = {}
	var r := await post_api("/profile", body)
	if r.ok:
		# What the server kept (it drops pieces that are not owned).
		var l: Dictionary = look().duplicate()
		me = r.data
		_save_cache()
		if JSON.stringify(look()) != JSON.stringify(l): changed.emit()

func upload_picture(png: PackedByteArray) -> String:
	if not signed(): return "Sign in to set a profile picture."
	var r := await api(HTTPClient.METHOD_POST, "/picture", null, png)
	if not r.ok: return r.error
	me["profile"]["picture"] = int(r.data.get("picture", 0))
	var img := Image.new()
	if img.load_png_from_buffer(png) == OK:
		_pics[account_id()] = [picture_ver(), ImageTexture.create_from_image(img)]
		img.save_png("%s/%d_%d.png" % [PICTURES, account_id(), picture_ver()])
	_save_cache()
	changed.emit()
	picture_ready.emit(account_id())
	return ""

## A player's picture: at once when it is here, else null (fetched; picture_ready says when it came).
func picture(id: int, ver: int) -> Texture2D:
	if id <= 0 or ver <= 0: return null
	if _pics.has(id) and int(_pics[id][0]) == ver: return _pics[id][1]
	var path := "%s/%d_%d.png" % [PICTURES, id, ver]
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			var t := ImageTexture.create_from_image(img)
			_pics[id] = [ver, t]
			return t
	var key := "%d:%d" % [id, ver]
	if not _pic_wait.has(key):
		_pic_wait[key] = true
		_fetch_picture(id, ver)
	return null

func _fetch_picture(id: int, ver: int) -> void:
	var r := await api(HTTPClient.METHOD_GET, "/picture/%d?v=%d" % [id, ver])
	_pic_wait.erase("%d:%d" % [id, ver])
	if not r.ok or not r.data is PackedByteArray: return
	var img := Image.new()
	if img.load_png_from_buffer(r.data) != OK: return
	img.save_png("%s/%d_%d.png" % [PICTURES, id, ver])
	_pics[id] = [ver, ImageTexture.create_from_image(img)]
	picture_ready.emit(id)

func refresh_me() -> void:
	if not signed(): return
	var r := await get_api("/me")
	if r.ok:
		me = r.data
		_save_cache()
		changed.emit()

func player(id: int) -> Dictionary:
	var r := await get_api("/player/%d" % id)
	return r.data if r.ok else {}

# ---------------------------------------------------------------- settings follow the player

func _settings_changed() -> void:
	if signed(): _settings_at = 2.0

func _send_settings() -> void:
	if not signed() or get_node_or_null("/root/GameSettings") == null: return
	var out := {}
	for section: String in ["game", "sound"]:
		if not GameSettings.config.has_section(section): continue
		var part := {}
		for k: String in GameSettings.config.get_section_keys(section): part[k] = GameSettings.config.get_value(section, k)
		out[section] = part
	out["at"] = Time.get_unix_time_from_system()
	_profile_dirty["settings"] = {"game_settings": out}
	_profile_at = 0.1

func _apply_server_settings() -> void:
	if get_node_or_null("/root/GameSettings") == null: return
	var s: Dictionary = settings().get("game_settings", {})
	if s.is_empty():
		_settings_at = 1.0     # the first sign-in: this computer's settings go up
		return
	for section: String in ["game", "sound"]:
		var part: Dictionary = s.get(section, {})
		for k: String in part: GameSettings.config.set_value(section, k, part[k])
	if not ephemeral: GameSettings.config.save(GameSettings.PATH)
	GameSettings.apply_volumes()

## The offline career on this computer (before 0.89) goes to the first account signed in here, once: a second account
## made on the same computer starts from nothing. Tests never send it.
const CAREER_SENT := "user://career_sent.cfg"
func _import_career() -> void:
	if not signed() or bool(profile().get("imported", false)) or ephemeral or FileAccess.file_exists(CAREER_SENT): return
	var Career = load("res://scripts/coop/survive/career.gd")
	var cfg: ConfigFile = Career.cfg()
	var st := {}
	if cfg.has_section("career"):
		for k: String in cfg.get_section_keys("career"):
			if not k in ["rank", "xp"]: st[k] = int(cfg.get_value("career", k, 0))
	var r := await post_api("/import", {"rank": Career.rank(), "xp": Career.into(), "stats": st})
	if r.ok:
		var mark := ConfigFile.new()
		mark.set_value("career", "account", account_id())
		mark.save(CAREER_SENT)
		me = r.data
		_save_cache()
		changed.emit()

# ---------------------------------------------------------------- games played

## A finished game: what it earned ({xp, coins, level_before, level, into, need, total_coins, bests}), or {} offline.
func report_match(mode: String, result: String, duration: int, game_stats: Dictionary, run_id: String) -> Dictionary:
	if not signed(): return {}
	var r := await post_api("/match", {"mode": mode, "result": result, "duration": duration, "stats": game_stats, "run": run_id})
	if not r.ok: return {"error": r.error}
	var p: Dictionary = me.get("profile", {})
	p["level"] = int(r.data.get("level", level()))
	p["xp"] = int(r.data.get("into", xp()))
	p["need"] = int(r.data.get("need", need()))
	p["coins"] = int(r.data.get("total_coins", coins()))
	refresh_me()
	changed.emit()
	return r.data

func met(ids: Array, mode: String) -> void:
	var clean: Array = ids.filter(func(i): return int(i) > 0 and int(i) != account_id())
	if signed() and not clean.is_empty(): post_api("/met", {"ids": clean, "mode": mode})

# ---------------------------------------------------------------- the store

func buy(id: String) -> String:
	if not signed(): return "Sign in to use the Sleepy Store."
	var r := await post_api("/store/buy", {"item": id})
	if not r.ok: return r.error
	me["owned"] = r.data.get("owned", owned())
	me["profile"]["coins"] = int(r.data.get("coins", coins()))
	_save_cache()
	changed.emit()
	return ""

# ---------------------------------------------------------------- friends and the party

func refresh_social() -> void:
	if not signed(): return
	var r := await get_api("/social")
	if r.ok:
		social = r.data
		social_changed.emit()

func _social_soon() -> void: _social_at = 0.8

func friend_add(name_or_id: Variant) -> String:
	var body := {"id": name_or_id} if name_or_id is int else {"name": str(name_or_id)}
	var r := await post_api("/friends/add", body)
	if r.ok:
		social = r.data
		social_changed.emit()
	return "" if r.ok else r.error

func friend_accept(id: int) -> String:
	var r := await post_api("/friends/accept", {"id": id})
	if r.ok:
		social = r.data
		social_changed.emit()
	return "" if r.ok else r.error

func friend_remove(id: int) -> String:
	var r := await post_api("/friends/remove", {"id": id})
	if r.ok:
		social = r.data
		social_changed.emit()
	return "" if r.ok else r.error

func search(text: String) -> Array:
	var r := await get_api("/search?name=" + text.uri_encode())
	return r.data.get("players", []) if r.ok else []

func party() -> Variant: return social.get("party", null)
func in_party() -> bool: return social.get("party", null) is Dictionary
func party_leader() -> bool: return in_party() and int(social.party.get("leader", 0)) == account_id()

func party_invite(id: int) -> String:
	var r := await post_api("/party/invite", {"id": id})
	if r.ok:
		social["party"] = r.data.get("party", null)
		social_changed.emit()
	return "" if r.ok else r.error

## Joining a party; returns the leader's room when they are in one ({} else).
func party_join(party_id: String) -> Dictionary:
	var r := await post_api("/party/join", {"party": party_id})
	if not r.ok: return {"error": r.error}
	social["party"] = r.data.get("party", null)
	social_changed.emit()
	return r.data.get("room", {}) if r.data.get("room", null) is Dictionary else {}

func party_leave() -> void:
	await post_api("/party/leave", {})
	social["party"] = null
	social_changed.emit()

func party_kick(id: int) -> void:
	var r := await post_api("/party/kick", {"id": id})
	if r.ok:
		social["party"] = r.data.get("party", null)
		social_changed.emit()

func party_lead(id: int) -> void:
	var r := await post_api("/party/lead", {"id": id})
	if r.ok:
		social["party"] = r.data.get("party", null)
		social_changed.emit()

## The leader brings the party to a room.
func party_to_room(code: String) -> void:
	if party_leader(): post_api("/party/room", {"code": code})

# ---------------------------------------------------------------- rooms

## The room this player hosts (code, or "" when the server can't be reached).
func open_room(fields: Dictionary) -> String:
	if not signed(): return ""
	var r := await post_api("/rooms/open", fields)
	return str(r.data.get("room", {}).get("code", "")) if r.ok else ""

func update_room(fields: Dictionary) -> void:
	if signed(): post_api("/rooms/update", fields)

func close_room() -> void:
	if signed(): post_api("/rooms/close", {})

func room_by_code(code: String) -> Dictionary:
	var clean := code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if clean.length() != 6: return {"error": "Room codes are six letters and numbers."}
	if not signed(): return {"error": "Sign in to join by code."}
	var r := await get_api("/rooms/" + clean)
	return r.data.get("room", {}) if r.ok else {"error": r.error}

func rooms(kind := "") -> Array:
	if not signed(): return []
	var r := await get_api("/rooms?kind=" + kind)
	return r.data.get("rooms", []) if r.ok else []

func quickplay(kind: String, skip: Array = []) -> Dictionary:
	if not signed(): return {"error": "Sign in for Quick Play."}
	var r := await post_api("/quickplay", {"kind": kind, "version": str(ProjectSettings.get_setting("application/config/version", "")), "skip": skip})
	if not r.ok: return {"error": r.error}
	return r.data.get("room", {}) if r.data.get("room", null) is Dictionary else {}

func invite_to_room(id: int, code: String) -> String:
	var r := await post_api("/invite", {"id": id, "code": code})
	return "" if r.ok else r.error

## What friends see this player doing (sent a moment later; several changes in one call).
func set_presence(state: String, kind := "", detail := "", room := "") -> void:
	var p := {"state": state, "kind": kind, "detail": detail, "room": room}
	if p == _presence: return
	_presence = p
	_presence_at = 0.4

func save_run(run: Variant) -> void:
	if signed(): post_api("/run", {"run": run})

# ---------------------------------------------------------------- live events

var _poll_gen := 0
func _poll_loop() -> void:
	if _polling: return
	_polling = true
	_poll_gen += 1
	var gen := _poll_gen
	var fails := 0
	while _polling and signed() and gen == _poll_gen:
		var req := HTTPRequest.new()
		req.timeout = 40.0
		# Not threaded: a threaded request blocks on its socket, and cancelling it (signing out, quitting) would hold the
		# main thread until the server's 25 s wait ran out. Polled a frame at a time it is cancelled at once.
		req.use_threads = false
		add_child(req)
		_poll_req = req
		var err := req.request(base_url + "/events?after=%d&wait=25" % _seq, PackedStringArray(["Authorization: Bearer " + token]))
		var res: Array = [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray()]
		if err == OK: res = await req.request_completed
		req.queue_free()
		if not _polling or not signed() or gen != _poll_gen: return
		if res[0] != HTTPRequest.RESULT_SUCCESS or int(res[1]) != 200:
			if int(res[1]) == 401:
				_ended()
				break
			fails += 1
			_set_online(false)
			await get_tree().create_timer(minf(2.0 * fails, 20.0), true, false, true).timeout
			continue
		fails = 0
		_set_online(true)
		var data = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
		if not data is Dictionary: continue
		_seq = maxi(_seq, int(data.get("seq", _seq)))
		for e in data.get("events", []):
			if e is Dictionary: _event(e)
	if gen == _poll_gen: _polling = false

func _event(e: Dictionary) -> void:
	match str(e.get("t", "")):
		"party":
			social["party"] = e.get("party", null)
			social_changed.emit()
		"friend_request", "friend_added", "friend_removed", "presence":
			_social_soon()
	live_event.emit(e)
