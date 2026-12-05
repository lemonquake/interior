extends Control
## 0.89: the Profile page. Left, the player's survivor on a turntable (SleepStage: drag to turn, scroll to come close).
## Right, the player's card (banner, picture in its frame, name, level, experience, coins) over four tabs:
##   Overview      the stats over every game and by mode, the bests, the last games played
##   Customize     survivor, outfit, hair, hair colour, headwear, face piece, banner, frame (moved here from the room)
##   Sleepy Store  what can be bought with the coins games earn: tried on the survivor before buying
##   Account       the profile picture (a portrait of the survivor, or an image), the name, the password, sign out
## Everything is the account's (scripts/account/account.gd); a guest's look stays on this computer.

const K := preload("res://scripts/account/ui_kit.gd")
const Stage := preload("res://scripts/account/stage.gd")
## (0.94: Contracts with the level road, Achievements with titles, Leaderboards.)
const TABS := [["overview", "Overview"], ["contracts", "Contracts"], ["achievements", "Achievements"], ["boards", "Leaderboards"],
	["customize", "Customize"], ["store", "Sleepy Store"], ["account", "Account"]]
const SLOTS := [["character", "Survivor"], ["outfit", "Outfit"], ["hair", "Hair"], ["hair_color", "Hair colour"],
	["head", "Headwear"], ["face", "Face"], ["banner", "Banner"], ["frame", "Frame"]]
const STORE_FILTERS := [["", "All"], ["outfit", "Outfits"], ["head", "Headwear"], ["face", "Face"],
	["hair_color", "Hair colours"], ["banner", "Banners"], ["frame", "Frames"]]
const MODE_NAMES := {"mission": "Story Missions", "survive": "Survive the Night", "pvp": "Survive the Night PvP"}
const HEAD_SLOTS := ["hair", "hair_color", "head", "face"]

var main
var mobile := false
var stage: SleepStage
var tab := "overview"
var slot := "outfit"
var store_filter := ""
var _body: VBoxContainer
var _tab_buttons := {}
var _header: Control
var _banner: TextureRect
var _portrait: SleepUIKit.Portrait
var _name: Label
var _title: Label
var _user: Label
var _level: SleepUIKit.LevelBadge
var _xp_bar: ProgressBar
var _xp_text: Label
var _coins_box: HBoxContainer
var _note: Label
var _try := {}                 # try-on: slot -> value, over the real look (the store's preview)
var _try_item := ""
var _try_bar: HBoxContainer
var _figure_sig := ""
var _detail: PanelContainer
var _modal: Control

func _ready() -> void:
	name = "ProfileUI"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = K.theme()
	var bg := ColorRect.new()
	bg.color = Color(.012, .011, .013)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	# The stage, with its overlay (back, the page's name, the try-on bar).
	var left := Control.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# (0.94: a little narrower, for the card's seven tabs)
	left.size_flags_stretch_ratio = .78 if not mobile else .8
	left.clip_contents = true
	row.add_child(left)
	stage = Stage.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left.add_child(stage)
	var fade := K.shade(0.0, .85)
	fade.anchor_left = .7
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(fade)
	var top := HBoxContainer.new()
	top.position = Vector2(28, 22)
	top.add_theme_constant_override("separation", 16)
	left.add_child(top)
	top.add_child(K.button("‹  Back", "", _back, Vector2(120, 46), 15))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -4)
	top.add_child(titles)
	titles.add_child(K.text("SLEEP", 12, K.ACCENT_HI, 700, true, 3))
	titles.add_child(K.serif("Profile", 38))
	# (A phone has no wheel to come closer with: only the drag is offered there.)
	var hint := K.text("DRAG TO TURN" if mobile else "DRAG TO TURN  •  SCROLL TO COME CLOSER  •  DOUBLE-CLICK TO RESET", 12, Color(1, 1, 1, .28), 600, true, 2)
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.position = Vector2(30, -40)
	left.add_child(hint)
	_try_bar = HBoxContainer.new()
	_try_bar.anchor_top = 1.0
	_try_bar.anchor_bottom = 1.0
	_try_bar.position = Vector2(28, -104)
	_try_bar.add_theme_constant_override("separation", 10)
	_try_bar.visible = false
	left.add_child(_try_bar)
	# The card and the tabs.
	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_stylebox_override("panel", K.box(Color(.018, .017, .02, .97), Color(1, 1, 1, .05), 0, 0, 30, 24))
	row.add_child(right)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	right.add_child(col)
	col.add_child(_build_header())
	# (0.94: seven tabs: a second row on a narrow window rather than names cut short)
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 0)
	tabs.add_theme_constant_override("v_separation", 0)
	col.add_child(tabs)
	for t: Array in TABS:
		var b := K.button(t[1], "Tab", func(): show_tab(t[0]), Vector2(0, 46), 14)
		b.toggle_mode = true
		for st: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var sb := (K.theme().get_stylebox(st, "Tab") if K.theme().has_stylebox(st, "Tab") else K.theme().get_stylebox(st, "Button")).duplicate() as StyleBox
			sb.content_margin_left = 12
			sb.content_margin_right = 12
			b.add_theme_stylebox_override(st, sb)
		tabs.add_child(b)
		_tab_buttons[t[0]] = b
	var rule := ColorRect.new()
	rule.color = Color(1, 1, 1, .07)
	rule.custom_minimum_size.y = 1
	col.add_child(rule)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(holder)
	var sc := ScrollContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	holder.add_child(sc)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 14)
	sc.add_child(_body)
	_detail = PanelContainer.new()
	_detail.visible = false
	col.add_child(_detail)
	_note = K.text("", 14, K.DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_note)
	Account.changed.connect(_account_changed)
	Account.picture_ready.connect(_picture_arrived)

func _picture_arrived(id: int) -> void:
	if visible and id == Account.account_id(): _refresh_header()

static func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

func show_tab(t: String) -> void:
	visible = true
	tab = t
	for k: String in _tab_buttons: (_tab_buttons[k] as Button).button_pressed = k == t
	_detail.visible = false
	(_body.get_parent() as ScrollContainer).scroll_vertical = 0
	_end_try()
	if stage != null: stage.focus(t == "customize" and slot in HEAD_SLOTS)
	_refresh_all()
	_body.modulate.a = 0.0
	create_tween().tween_property(_body, "modulate:a", 1.0, .18)

func _refresh_all() -> void:
	_refresh_header()
	_refresh_stage()
	_clear(_body)
	match tab:
		"overview": _build_overview()
		"contracts": _build_contracts()
		"achievements": _build_achievements()
		"boards": _build_boards()
		"customize": _build_customize()
		"store": _build_store()
		"account": _build_account()

func _account_changed() -> void:
	if not visible: return
	_refresh_header()
	_refresh_stage()
	if tab in ["customize", "store"]: _refresh_tiles()

func note(t: String, bad := false) -> void:
	_note.text = t
	_note.add_theme_color_override("font_color", K.BAD.lightened(.3) if bad else K.DIM)

func _back() -> void:
	_end_try()
	main.close_profile()

# ---------------------------------------------------------------- the card

func _build_header() -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", K.box(Color(0, 0, 0, 0), Color(1, 1, 1, .08), 1, 6, 0, 0))
	card.clip_contents = true
	card.custom_minimum_size.y = 196
	var layer := Control.new()
	layer.custom_minimum_size.y = 196
	card.add_child(layer)
	_banner = TextureRect.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.modulate = Color(.78, .76, .74)
	layer.add_child(_banner)
	var over := K.shade(.15, .92, true)
	layer.add_child(over)
	var side := K.shade(.75, .1)
	layer.add_child(side)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 22
	row.offset_right = -22
	row.offset_top = 22
	row.offset_bottom = -18
	row.add_theme_constant_override("separation", 18)
	layer.add_child(row)
	_portrait = K.Portrait.new()
	_portrait.custom_minimum_size = Vector2(120, 120)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_END
	_portrait.ring_width = 4.0
	_portrait.glow = 1.0
	row.add_child(_portrait)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.size_flags_vertical = Control.SIZE_SHRINK_END
	who.add_theme_constant_override("separation", 2)
	row.add_child(who)
	_user = K.text("", 13, Color(1, 1, 1, .5), 600, true, 2)
	who.add_child(_user)
	_title = K.text("", 12, K.ACCENT_HI, 700, true, 2)
	_title.visible = false
	who.add_child(_title)
	_name = K.serif("", 44)
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.clip_text = true
	who.add_child(_name)
	var lv := HBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	who.add_child(lv)
	_level = K.LevelBadge.new()
	_level.custom_minimum_size = Vector2(34, 34)
	lv.add_child(_level)
	var bar_col := VBoxContainer.new()
	bar_col.add_theme_constant_override("separation", 4)
	bar_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lv.add_child(bar_col)
	_xp_text = K.text("", 12, Color(1, 1, 1, .62), 600, true, 2)
	bar_col.add_child(_xp_text)
	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(220, 6)
	_xp_bar.add_theme_stylebox_override("background", K.box(Color(1, 1, 1, .12), Color(0, 0, 0, 0), 0, 3, 0, 0))
	_xp_bar.add_theme_stylebox_override("fill", K.box(K.ACCENT_HI, Color(0, 0, 0, 0), 0, 3, 0, 0))
	bar_col.add_child(_xp_bar)
	var coin_col := VBoxContainer.new()
	coin_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	coin_col.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(coin_col)
	_coins_box = HBoxContainer.new()
	coin_col.add_child(_coins_box)
	return card

func _refresh_header() -> void:
	if _name == null: return
	var l := _look()
	_banner.texture = K.banner_texture(str(l.get("banner", "street")))
	var ring := K.frame_colour(str(l.get("frame", "rust")))
	_portrait.set_player(Account.picture(Account.account_id(), Account.picture_ver()), ring, Account.display_name())
	_name.text = Account.display_name()
	var t := Rewards.title_name(Rewards.title()) if Account.signed() else ""
	_title.text = t
	_title.visible = t != ""
	_user.text = ("@" + Account.username) if Account.signed() else "PLAYING OFFLINE"
	_level.level = Account.level()
	_level.colour = ring.lightened(.1)
	_level.queue_redraw()
	_xp_text.text = "LEVEL %d   •   %s / %s XP" % [Account.level(), K._thousands(Account.xp()), K._thousands(Account.need())]
	_xp_bar.max_value = maxi(Account.need(), 1)
	_xp_bar.value = Account.xp()
	_xp_bar.add_theme_stylebox_override("fill", K.box(ring.lightened(.15), Color(0, 0, 0, 0), 0, 3, 0, 0))
	_clear(_coins_box)
	if Account.signed(): _coins_box.add_child(K.coins(Account.coins(), 22))
	if stage != null: stage.set_ring(ring)

# ---------------------------------------------------------------- the survivor on the stage

## The look shown: the player's, with what is being tried on over it.
func _look() -> Dictionary:
	var l: Dictionary = Account.look().duplicate()
	for k: String in _try: l[k] = _try[k]
	return l

func _refresh_stage() -> void:
	if stage == null or not is_inside_tree(): return
	var l := _look()
	var sig := "%s|%s" % [l.get("character", 0), l.get("outfit", "default")]
	if sig != _figure_sig or not stage.figures.has("me"):
		_figure_sig = sig
		stage.set_figure("me", l)
	else:
		var fig = stage.figures["me"]
		var who: String = Stage.NAMES[clampi(int(l.get("character", 0)), 0, 4)]
		fig.apply_look(l, who)

func _try_on(item: Dictionary) -> void:
	var s := str(item.get("slot", ""))
	_try.clear()
	_try_item = str(item.get("id", ""))
	if s in ["banner", "frame"]:
		_try[s] = str(item.key)
		_refresh_header()
	elif s == "hair_color":
		_try[s] = int(item.key)
	else:
		_try[s] = str(item.key)
	stage.focus(s in HEAD_SLOTS)
	_refresh_stage()
	_clear(_try_bar)
	_try_bar.add_child(K.chip("TRYING ON", K.RARITY.get(str(item.get("rarity", "common")), K.DIM), true, 12))
	_try_bar.add_child(K.text(str(item.get("name", "")), 18, K.BONE, 600))
	_try_bar.add_child(K.button("Take it off", "", _end_try, Vector2(0, 36), 14))
	_try_bar.visible = true

func _end_try() -> void:
	if _try.is_empty(): return
	_try.clear()
	_try_item = ""
	if _try_bar != null: _try_bar.visible = false
	if stage != null: stage.focus(false)
	_refresh_header()
	_refresh_stage()

# ---------------------------------------------------------------- Overview

func _build_overview() -> void:
	if not Account.signed():
		_body.add_child(_guest_box("You're playing offline. Sign in to keep your stats, picture and store items on your account, on any computer or phone."))
	var tiles := GridContainer.new()
	tiles.columns = 4 if not mobile else 2
	tiles.add_theme_constant_override("h_separation", 10)
	tiles.add_theme_constant_override("v_separation", 10)
	_body.add_child(tiles)
	var t := Account.stat("time")
	for spec: Array in [["Kills", K._thousands(Account.stat("kills"))], ["Headshots", K._thousands(Account.stat("headshots"))],
			["Revives", K._thousands(Account.stat("revives"))], ["Wins", K._thousands(Account.stat("wins"))],
			["Games", K._thousands(Account.stat("matches"))], ["Time played", "%dh %02dm" % [t / 3600, (t / 60) % 60]],
			["Longest shot", "%d m" % Account.stat("best.longest")], ["Most kills in a game", str(Account.stat("best.kills"))]]:
		tiles.add_child(_tile(spec[0], spec[1]))
	var modes: Array = K.panel("BY GAME")
	_body.add_child(modes[0])
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 8)
	(modes[1] as VBoxContainer).add_child(grid)
	for h in ["", "GAMES", "KILLS", "WINS", "TIME"]: grid.add_child(K.text(h, 11, K.FAINT, 700, true, 2))
	for m: String in ["mission", "survive", "pvp"]:
		var n := K.text(str(MODE_NAMES[m]), 15, K.BONE, 600)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(n)
		var mt := Account.stat(m + ".time")
		for v in [Account.stat(m + ".matches"), Account.stat(m + ".kills"), Account.stat(m + ".wins")]: grid.add_child(K.mono(K._thousands(v), 16, K.BONE))
		grid.add_child(K.mono("%dh %02dm" % [mt / 3600, (mt / 60) % 60], 16, K.DIM))
	var recent: Array = K.panel("LAST GAMES", "" if not Account.matches().is_empty() else "NONE YET")
	_body.add_child(recent[0])
	for m: Dictionary in Account.matches():
		(recent[1] as VBoxContainer).add_child(_match_row(m))

func _tile(caption: String, value: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", K.box(Color(1, 1, 1, .035), Color(1, 1, 1, .06), 1, 4, 14, 12))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	v.add_child(K.mono(value, 28, K.BONE))
	v.add_child(K.text(caption, 11, K.FAINT, 700, true, 2))
	return p

func _match_row(m: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", K.box(Color(1, 1, 1, .03), Color(0, 0, 0, 0), 0, 3, 12, 8))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	row.add_child(h)
	var res := str(m.get("result", "done"))
	var rc: Color = {"win": K.GOOD, "loss": K.BAD, "quit": K.FAINT}.get(res, K.WARN)
	h.add_child(K.chip({"win": "WIN", "loss": "LOSS", "quit": "LEFT", "draw": "DRAW"}.get(res, "DONE"), rc, res == "win"))
	var n := K.text(str(MODE_NAMES.get(str(m.get("mode", "")), "Game")), 15, K.BONE, 600)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	var st: Dictionary = m.get("stats", {})
	h.add_child(K.mono("%d kills" % int(st.get("kills", 0)), 14, K.DIM))
	h.add_child(K.mono("+%d XP" % int(m.get("xp", 0)), 14, K.ACCENT_HI))
	h.add_child(K.mono("+%d" % int(m.get("coins", 0)), 14, K.COIN))
	h.add_child(K.text(_ago(float(m.get("at", 0))), 12, K.FAINT))
	return row

static func _ago(at: float) -> String:
	var d := Time.get_unix_time_from_system() - at
	if d < 90: return "just now"
	if d < 3600: return "%d min ago" % int(d / 60)
	if d < 86400 * 2: return "%d h ago" % int(d / 3600)
	return "%d days ago" % int(d / 86400)

func _guest_box(words: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", K.box(Color(K.ACCENT, .12), Color(K.ACCENT, .5), 1, 4, 16, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var l := K.text(words, 15, K.BONE)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(K.button("Sign in", "Primary", _to_sign_in, Vector2(130, 44), 15))
	return p

func _to_sign_in() -> void:
	main.leave_room_for_account()
	Account.sign_out()
	hide()
	main._show_menu("home")

# ---------------------------------------------------------------- 0.94: Contracts and the level road

## A thin bar: `value` of `most`.
static func _bar(value: int, most: int, colour: Color, h := 6) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, h)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = maxi(1, most)
	bar.value = clampi(value, 0, maxi(1, most))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", K.box(Color(1, 1, 1, .1), Color(0, 0, 0, 0), 0, 3, 0, 0))
	bar.add_theme_stylebox_override("fill", K.box(colour, Color(0, 0, 0, 0), 0, 3, 0, 0))
	return bar

## How long until `secs` from now, short: "3 days", "5 h 12 min", "40 min".
static func _left_text(secs: int) -> String:
	if secs >= 2 * 86400: return "%d days" % (secs / 86400)
	if secs >= 3600: return "%d h %02d min" % [secs / 3600, (secs / 60) % 60]
	return "%d min" % maxi(1, secs / 60)

## Contracts are dealt by the server's day and ISO week (UTC).
static func _until_day() -> int:
	var t := int(Time.get_unix_time_from_system())
	return 86400 - t % 86400

static func _until_week() -> int:
	var t := int(Time.get_unix_time_from_system())
	var weekday := (t / 86400 + 3) % 7     # 1970-01-01 was a Thursday; Monday is 0
	return (7 - weekday) * 86400 - t % 86400

func _build_contracts() -> void:
	if not Account.signed():
		_body.add_child(_guest_box("Sign in to take on contracts and climb the level road."))
		return
	var list := Rewards.contracts()
	var left := int(Account.me.get("rerolls", 0))
	for spec: Array in [["daily", "Today", _until_day()], ["weekly", "This week", _until_week()]]:
		var p: Array = K.panel(str(spec[1]), "New in " + _left_text(int(spec[2])))
		_body.add_child(p[0])
		var any := false
		for c: Dictionary in list:
			if str(c.get("kind", "")) != spec[0]: continue
			any = true
			(p[1] as VBoxContainer).add_child(_contract_row(c, left > 0))
		if not any: (p[1] as VBoxContainer).add_child(K.text("None right now.", 14, K.FAINT))
	_body.add_child(K.text("One contract a day can be changed for another." if left > 0 else "You've changed a contract today.", 13, K.FAINT))
	_build_road()

func _contract_row(c: Dictionary, can_change: bool) -> Control:
	var done := bool(c.get("done", false))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", K.box(Color(K.GOOD, .08) if done else Color(1, 1, 1, .035),
		Color(K.GOOD, .45) if done else Color(1, 1, 1, .06), 1, 4, 14, 10))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	h.add_child(v)
	var t := K.text(str(c.get("text", "")), 16, K.DIM if done else K.BONE, 600)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var goal := maxi(1, int(c.get("goal", 1)))
	var prog := mini(goal, int(c.get("progress", 0)))
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 10)
	v.add_child(bar_row)
	bar_row.add_child(_bar(prog, goal, K.GOOD if done else K.ACCENT_HI))
	bar_row.add_child(K.mono("%s / %s" % [K._thousands(prog), K._thousands(goal)], 13, K.DIM))
	var coins := K.coins(int(c.get("coins", 0)), 17)
	coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(coins)
	if done:
		h.add_child(K.chip("DONE", K.GOOD, true, 12))
	elif can_change:
		var b := K.button("Change", "Ghost", func(): _reroll(str(c.get("kind", "daily")), int(c.get("slot", 0))), Vector2(0, 36), 13)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
	return p

func _reroll(kind: String, slot: int) -> void:
	note("")
	var err: String = await Rewards.reroll(kind, slot)
	if err != "": note(err, true)
	if visible and tab == "contracts": _refresh_all()

## The level road: an item every few levels (given on reaching it), the next one to reach picked out.
func _build_road() -> void:
	var road: Dictionary = Rewards.road()
	var levels: Array = []
	for k: String in road: levels.append(int(k))
	levels.sort()
	var lv := Account.level()
	var next := 0
	for l: int in levels:
		if l > lv:
			next = l
			break
	var p: Array = K.panel("Level road", ("Next at level %d" % next) if next > 0 else "All reached")
	_body.add_child(p[0])
	(p[1] as VBoxContainer).add_child(K.text("Each level pays %d coins. These levels also give an item." % int(Rewards.progress.get("end", {}).get("level_coins", 100)), 14, K.DIM))
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 196
	(p[1] as VBoxContainer).add_child(sc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	sc.add_child(row)
	var focus: Control = null
	for l: int in levels:
		var it: Dictionary = Account.item(str(road[str(l)]))
		var got := lv >= l or str(road[str(l)]) in Account.owned()
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(124, 0)
		var edge := K.ACCENT_HI if l == next else (K.GOOD if got else Color(1, 1, 1, .07))
		var st := K.box(Color(1, 1, 1, .04) if got or l == next else Color(1, 1, 1, .02), Color(edge, .6 if l == next else .35), 1, 5, 8, 8)
		st.border_width_top = 3
		st.border_color = edge
		card.add_theme_stylebox_override("panel", st)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		card.add_child(col)
		col.add_child(K.text("Level %d" % l, 12, K.ACCENT_HI if l == next else (K.GOOD.lightened(.2) if got else K.FAINT), 700, true, 2))
		var th := _thumb(it)
		th.custom_minimum_size = Vector2(0, 92)
		col.add_child(th)
		var n := K.text(str(it.get("name", "")), 13, K.BONE if got or l == next else K.DIM, 600)
		n.clip_text = true
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(n)
		col.add_child(K.text("Yours" if got else ("Next" if l == next else "Locked"), 11, K.GOOD if got else (K.ACCENT_HI if l == next else K.FAINT), 700, true, 2))
		if not got and l != next: card.modulate = Color(1, 1, 1, .62)
		row.add_child(card)
		if l == next: focus = card
	if focus != null:
		(func():
			if is_instance_valid(sc) and is_instance_valid(focus): sc.scroll_horizontal = int(maxf(0.0, focus.position.x - 140.0))).call_deferred()

# ---------------------------------------------------------------- 0.94: Achievements and titles

const ACH_GROUPS := ["Infected", "Specials", "Weapons", "Story Missions", "Survive the Night", "PvP", "Squad", "Career"]
const TIER_COLOUR := {"bronze": Color(.74, .47, .27), "silver": Color(.78, .79, .82), "gold": Color(1.0, .78, .3), "platinum": Color(.72, .9, .96)}
const TIER_NAME := {"bronze": "Bronze", "silver": "Silver", "gold": "Gold", "platinum": "Platinum"}
var ach_group := ""
var _ach_grid: GridContainer
var _ach_token := 0

func _build_achievements() -> void:
	if not Account.signed():
		_body.add_child(_guest_box("Sign in to unlock achievements and earn their coins and titles."))
		return
	var all: Array = Rewards.achievements()
	var got: Dictionary = Rewards.achieved()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	_body.add_child(head)
	var count := VBoxContainer.new()
	count.add_theme_constant_override("separation", 0)
	head.add_child(count)
	count.add_child(K.mono("%d / %d" % [got.size(), all.size()], 30, K.BONE))
	count.add_child(K.text("Unlocked", 11, K.FAINT, 700, true, 2))
	var bar_col := VBoxContainer.new()
	bar_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_col.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(bar_col)
	bar_col.add_child(_bar(got.size(), all.size(), K.ACCENT_HI, 8))
	var tcol := VBoxContainer.new()
	tcol.add_theme_constant_override("separation", 2)
	head.add_child(tcol)
	tcol.add_child(K.text("Title", 11, K.FAINT, 700, true, 2))
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 10)
	tcol.add_child(trow)
	var current := Rewards.title_name(Rewards.title())
	trow.add_child(K.text(current if current != "" else "None", 17, K.ACCENT_HI if current != "" else K.DIM, 600))
	trow.add_child(K.button("Choose", "Ghost", _title_picker, Vector2(0, 34), 13))
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	_body.add_child(chips)
	for g: String in [""] + ACH_GROUPS:
		var total := 0
		var have := 0
		for a: Dictionary in all:
			if g != "" and str(a.get("group", "")) != g: continue
			total += 1
			if got.has(str(a.id)): have += 1
		var b := K.button("%s  %d/%d" % ["All" if g == "" else g, have, total], "Tab", func():
			ach_group = g
			for c in chips.get_children(): (c as Button).button_pressed = str(c.get_meta("g")) == ach_group
			_build_ach_grid(), Vector2(0, 36), 13)
		b.toggle_mode = true
		b.button_pressed = ach_group == g
		b.set_meta("g", g)
		chips.add_child(b)
	_ach_grid = GridContainer.new()
	_ach_grid.columns = 2 if not mobile else 1
	_ach_grid.add_theme_constant_override("h_separation", 10)
	_ach_grid.add_theme_constant_override("v_separation", 10)
	_body.add_child(_ach_grid)
	_build_ach_grid()

## The cards of the chosen group: the nearest to done first, then the unlocked, then the rest. Built a slice a frame
## (all 160 at once would be one long frame).
func _build_ach_grid() -> void:
	if not is_instance_valid(_ach_grid): return
	_ach_token += 1
	var token := _ach_token
	_clear(_ach_grid)
	var got: Dictionary = Rewards.achieved()
	var list: Array = []
	for a: Dictionary in Rewards.achievements():
		if ach_group != "" and str(a.get("group", "")) != ach_group: continue
		var goal := maxi(1, int(a.get("goal", 1)))
		var have := got.has(str(a.id))
		var frac := 1.0 if have else clampf(float(Rewards.stat_value(str(a.get("stat", "")))) / goal, 0.0, .999)
		list.append([a, have, frac])
	list.sort_custom(func(x, y):
		if x[1] != y[1]: return not x[1]
		return float(x[2]) > float(y[2]))
	var n := 0
	for e: Array in list:
		if token != _ach_token or not is_instance_valid(_ach_grid): return
		_ach_grid.add_child(_ach_card(e[0], e[1], got.get(str(e[0].id), 0)))
		n += 1
		if n % 24 == 0: await get_tree().process_frame

func _ach_card(a: Dictionary, have: bool, at: Variant) -> Control:
	var tc: Color = TIER_COLOUR.get(str(a.get("tier", "bronze")), K.DIM)
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := K.box(Color(tc, .07) if have else Color(1, 1, 1, .03), Color(tc, .4) if have else Color(1, 1, 1, .06), 1, 4, 12, 10)
	st.border_width_left = 3
	st.border_color = tc if have else Color(tc, .35)
	p.add_theme_stylebox_override("panel", st)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	var n := K.text(str(a.get("name", "")), 16, K.BONE if have else Color(K.BONE, .8), 600)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(n)
	top.add_child(K.chip(str(TIER_NAME.get(str(a.get("tier", "")), "")).to_upper(), tc, have, 10))
	var d := K.text(str(a.get("desc", "")), 13, K.DIM)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	var goal := maxi(1, int(a.get("goal", 1)))
	if have:
		var when := K.text("Unlocked " + _ago(float(at)), 12, Color(tc, .9).lightened(.1), 600)
		when.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(when)
	else:
		var now_v := mini(goal, Rewards.stat_value(str(a.get("stat", ""))))
		foot.add_child(_bar(now_v, goal, Color(tc, .85), 5))
		foot.add_child(K.mono("%s / %s" % [K._thousands(now_v), K._thousands(goal)], 12, K.FAINT))
	if bool(a.get("title", false)): foot.add_child(K.chip("TITLE", K.ACCENT_HI, false, 10))
	var c := K.coins(int(a.get("coins", 0)), 14)
	foot.add_child(c)
	return p

## The titles this player has (gold and platinum achievements unlocked) to show under their name: one, or none.
func _title_picker() -> void:
	if is_instance_valid(_modal): _modal.queue_free()
	_modal = Control.new()
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, .6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and is_instance_valid(_modal): _modal.queue_free())
	_modal.add_child(shade)
	var box := PanelContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(520, 0)
	_modal.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	box.add_child(col)
	col.add_child(K.text("Title", 12, K.ACCENT_HI, 700, true, 3))
	col.add_child(K.serif("Choose a title", 32))
	var got: Dictionary = Rewards.achieved()
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	var mine := Rewards.title()
	var none := K.button("None", "Tab", func(): _pick_title(""), Vector2(0, 38), 14)
	none.toggle_mode = true
	none.button_pressed = mine == ""
	flow.add_child(none)
	var any := false
	for a: Dictionary in Rewards.achievements():
		if not bool(a.get("title", false)) or not got.has(str(a.id)): continue
		any = true
		var id := str(a.id)
		var b := K.button(str(a.get("name", id)), "Tab", func(): _pick_title(id), Vector2(0, 38), 14)
		b.toggle_mode = true
		b.button_pressed = mine == id
		flow.add_child(b)
	col.add_child(K.scroll(flow) if any else flow)
	if any: (col.get_child(col.get_child_count() - 1) as Control).custom_minimum_size.y = 220
	else: col.add_child(K.text("Gold and Platinum achievements give titles.", 14, K.DIM))
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(foot)
	foot.add_child(K.button("Close", "", func(): if is_instance_valid(_modal): _modal.queue_free(), Vector2(140, 42), 15))

func _pick_title(id: String) -> void:
	var err: String = await Rewards.set_title(id)
	if is_instance_valid(_modal): _modal.queue_free()
	if err != "": note(err, true)
	if visible: _refresh_all()

# ---------------------------------------------------------------- 0.94: Leaderboards

var board := "kills"
var board_period := "week"
var board_scope := "all"
var _board_list: VBoxContainer
var _board_me: HBoxContainer
var _board_token := 0

func _build_boards() -> void:
	if not Account.signed():
		_body.add_child(_guest_box("Sign in to see the leaderboards and your place on them."))
		return
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	_body.add_child(chips)
	for b: Dictionary in Rewards.boards():
		var id := str(b.id)
		var btn := K.button(str(b.get("name", id)), "Tab", func():
			board = id
			_build_boards_again(), Vector2(0, 36), 14)
		btn.toggle_mode = true
		btn.button_pressed = board == id
		chips.add_child(btn)
	var opts := HBoxContainer.new()
	opts.add_theme_constant_override("separation", 6)
	_body.add_child(opts)
	for spec: Array in [["week", "This week"], ["all", "All time"]]:
		var p := str(spec[0])
		var btn := K.button(str(spec[1]), "Ghost", func():
			board_period = p
			_build_boards_again(), Vector2(0, 34), 13)
		btn.toggle_mode = true
		btn.button_pressed = board_period == p and board != "level" or (p == "all" and board == "level")
		btn.disabled = board == "level" and p == "week"
		opts.add_child(btn)
	var sep := Control.new()
	sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opts.add_child(sep)
	for spec: Array in [["all", "Everyone"], ["friends", "Friends"]]:
		var s := str(spec[0])
		var btn := K.button(str(spec[1]), "Ghost", func():
			board_scope = s
			_build_boards_again(), Vector2(0, 34), 13)
		btn.toggle_mode = true
		btn.button_pressed = board_scope == s
		opts.add_child(btn)
	_board_me = HBoxContainer.new()
	_board_me.add_theme_constant_override("separation", 12)
	_body.add_child(_board_me)
	_board_list = VBoxContainer.new()
	_board_list.add_theme_constant_override("separation", 4)
	_body.add_child(_board_list)
	_board_list.add_child(K.text("Loading...", 14, K.FAINT))
	_load_board()

func _build_boards_again() -> void:
	if tab != "boards": return
	_clear(_body)
	_build_boards()

func _load_board() -> void:
	_board_token += 1
	var token := _board_token
	var d: Dictionary = await Rewards.leaderboard(board, "all" if board == "level" else board_period, board_scope)
	if token != _board_token or not is_instance_valid(_board_list) or tab != "boards": return
	_clear(_board_list)
	if d.has("error"):
		_board_list.add_child(K.text(str(d.error), 14, K.BAD.lightened(.3)))
		return
	var rows: Array = d.get("rows", []) if d.get("rows") is Array else []
	var me: Dictionary = d.get("me", {}) if d.get("me") is Dictionary else {}
	_clear(_board_me)
	var mine := K.text("You", 12, K.FAINT, 700, true, 2)
	_board_me.add_child(mine)
	_board_me.add_child(K.mono(("#%s" % K._thousands(int(me.get("rank", 0)))) if int(me.get("rank", 0)) > 0 else "-", 20, K.ACCENT_HI))
	_board_me.add_child(K.mono(K._thousands(int(me.get("value", 0))), 20, K.BONE))
	if rows.is_empty():
		_board_list.add_child(K.text("Nobody on this board yet.", 14, K.FAINT))
		return
	for r: Dictionary in rows: _board_list.add_child(_board_row(r))

func _board_row(r: Dictionary) -> Control:
	var me := int(r.get("id", 0)) == Account.account_id()
	var rank := int(r.get("rank", 0))
	var p := PanelContainer.new()
	var st := K.box(Color(K.ACCENT, .14) if me else Color(1, 1, 1, .03), Color(K.ACCENT_HI, .6) if me else Color(0, 0, 0, 0), 1 if me else 0, 3, 12, 6)
	p.add_theme_stylebox_override("panel", st)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var rc: Color = [Color(1.0, .78, .3), Color(.78, .79, .82), Color(.74, .47, .27)][rank - 1] if rank >= 1 and rank <= 3 else K.DIM
	var rl := K.mono(str(rank), 18, rc)
	rl.custom_minimum_size.x = 34
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(rl)
	var pic := K.Portrait.new()
	pic.custom_minimum_size = Vector2(36, 36)
	pic.ring_width = 2.0
	pic.set_player(Account.picture(int(r.get("id", 0)), int(r.get("picture", 0))), K.frame_colour(str(r.get("frame", "rust"))), str(r.get("name", "")))
	h.add_child(pic)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_theme_constant_override("separation", -2)
	h.add_child(who)
	var n := K.text(str(r.get("name", "")), 16, K.BONE, 600)
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.add_child(n)
	var t := Rewards.title_name(str(r.get("title", "")))
	if t != "": who.add_child(K.text(t, 11, K.ACCENT_HI, 700, true, 1))
	var badge := K.LevelBadge.new()
	badge.custom_minimum_size = Vector2(26, 26)
	badge.level = int(r.get("level", 0))
	badge.colour = K.frame_colour(str(r.get("frame", "rust"))).lightened(.1)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(badge)
	var v := K.mono(K._thousands(int(r.get("value", 0))), 18, K.BONE)
	v.custom_minimum_size.x = 90
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(v)
	return p

# ---------------------------------------------------------------- Customize and the store's tiles

var _tiles: Control
var _slot_chips: HFlowContainer
func _build_customize() -> void:
	var chips := HFlowContainer.new()
	_slot_chips = chips
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	_body.add_child(chips)
	for s: Array in SLOTS:
		var b := K.button(s[1], "Tab", func():
			slot = s[0]
			stage.focus(slot in HEAD_SLOTS)
			_build_customize_tiles(), Vector2(0, 38), 15)
		b.toggle_mode = true
		b.button_pressed = slot == s[0]
		b.set_meta("slot", s[0])
		chips.add_child(b)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	_body.add_child(flow)
	_tiles = flow
	stage.focus(slot in HEAD_SLOTS)
	_build_customize_tiles()

func _build_customize_tiles() -> void:
	if not is_instance_valid(_tiles): return
	if is_instance_valid(_slot_chips):
		for c in _slot_chips.get_children():
			if c is Button: (c as Button).button_pressed = str(c.get_meta("slot", "")) == slot
	_clear(_tiles)
	var l := Account.look()
	if slot == "character":
		for i in Stage.NAMES.size():
			_tiles.add_child(_tile_card({"id": "character.%d" % i, "slot": "character", "key": str(i), "name": Stage.NAMES[i], "price": 0}, int(l.get("character", 0)) == i))
		return
	if slot in ["head", "face", "outfit", "hair"]:
		var none_name: String = {"head": "None", "face": "None", "outfit": "Their own clothes", "hair": "Their own hair"}[slot]
		var none_key: String = "" if slot in ["head", "face"] else "default"
		_tiles.add_child(_tile_card({"id": slot + ".none", "slot": slot, "key": none_key, "name": none_name, "price": 0}, str(l.get(slot, none_key)) in ["", "default", none_key]))
	for it: Dictionary in _sorted(Account.items_for(slot)):
		var worn := str(l.get(slot, "")) == str(it.key)
		_tiles.add_child(_tile_card(it, worn))

func _refresh_tiles() -> void:
	if tab == "customize": _build_customize_tiles()
	elif tab == "store": _build_store_grid()

static func _sorted(list: Array) -> Array:
	var order := {"common": 0, "rare": 1, "epic": 2, "legendary": 3}
	var out := list.duplicate()
	out.sort_custom(func(a, b):
		var pa := int(a.get("price", 0))
		var pb := int(b.get("price", 0))
		if (pa == 0) != (pb == 0): return pa == 0
		var ra: int = order.get(str(a.get("rarity", "common")), 0)
		var rb: int = order.get(str(b.get("rarity", "common")), 0)
		if ra != rb: return ra < rb
		return str(a.get("name", "")) < str(b.get("name", "")))
	return out

## A tile: its picture (or swatch), name, and what it is to the player (worn, free, owned, or its price).
func _tile_card(it: Dictionary, worn: bool, store := false) -> Control:
	var id := str(it.get("id", ""))
	var price := int(it.get("price", 0))
	var owned := price == 0 or id in Account.owned() or id.ends_with(".none") or id.begins_with("character.")
	var rarity := str(it.get("rarity", "common"))
	var rc: Color = K.RARITY.get(rarity, K.DIM)
	var card := Button.new()
	card.custom_minimum_size = Vector2(150, 196) if not store else Vector2(172, 228)
	card.focus_mode = Control.FOCUS_ALL
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := K.box(Color(1, 1, 1, .035), Color(rc, .25) if price > 0 else Color(1, 1, 1, .07), 1, 5, 8, 8)
	normal.border_width_bottom = 3
	normal.border_color = Color(rc, .55) if price > 0 else Color(1, 1, 1, .07)
	var hot := normal.duplicate() as StyleBoxFlat
	hot.bg_color = Color(1, 1, 1, .075)
	hot.border_color = rc if price > 0 else K.ACCENT
	hot.shadow_color = Color(rc, .25)
	hot.shadow_size = 12
	if worn:
		normal.border_color = K.ACCENT_HI
		normal.set_border_width_all(2)
		normal.border_width_bottom = 3
	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", hot)
	card.add_theme_stylebox_override("pressed", hot)
	card.add_theme_stylebox_override("focus", K.box(Color(0, 0, 0, 0), Color(1, 1, 1, .3), 1, 5))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 8
	v.offset_right = -8
	v.offset_top = 8
	v.offset_bottom = -8
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var pic := _thumb(it)
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(pic)
	var n := K.text(str(it.get("name", "")), 14, K.BONE, 600)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = card.custom_minimum_size.x - 16
	n.max_lines_visible = 2
	v.add_child(n)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(foot)
	if worn: foot.add_child(K.chip("WEARING", K.ACCENT_HI, true))
	elif owned and price > 0: foot.add_child(K.chip("OWNED", K.GOOD))
	elif price > 0: foot.add_child(K.coins(price, 15))
	if price > 0 and not worn:
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		foot.add_child(sp)
		foot.add_child(K.text(str(K.RARITY_NAME.get(rarity, "")), 10, rc, 700, true, 1))
	card.pressed.connect(func(): _picked(it, owned))
	card.mouse_entered.connect(_grow.bind(card, 1.03))
	card.mouse_exited.connect(_grow.bind(card, 1.0))
	return card

func _grow(c: Control, to: float) -> void:
	if not is_instance_valid(c): return
	c.pivot_offset = c.size * .5
	c.create_tween().tween_property(c, "scale", Vector2(to, to), .12)

## The tile's picture: the store's render, the item's icon, the banner itself, or a swatch.
func _thumb(it: Dictionary) -> Control:
	var s := str(it.get("slot", ""))
	var id := str(it.get("id", ""))
	if s == "hair_color" or s == "frame":
		var sw := Swatch.new()
		var c: Array = it.get("color", [.5, .5, .5])
		sw.colour = Color(float(c[0]), float(c[1]), float(c[2]))
		sw.ring = s == "frame"
		sw.custom_minimum_size = Vector2(0, 110)
		return sw
	var tex: Texture2D = null
	if s == "banner": tex = K.banner_texture(str(it.get("key", "")))
	for path: String in ["res://assets/ui/store/%s.png" % id.replace(".", "_"), "res://assets/ui/items/%s.png" % str(it.get("key", ""))]:
		if tex == null and ResourceLoader.exists(path): tex = load(path)
	if tex != null:
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if s == "banner" else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.custom_minimum_size = Vector2(0, 110)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return r
	var ph := Swatch.new()
	ph.colour = Color(.12, .11, .12)
	ph.letter = str(it.get("name", "?")).substr(0, 1)
	ph.custom_minimum_size = Vector2(0, 110)
	return ph

class Swatch extends Control:
	var colour := Color.GRAY
	var ring := false
	var letter := ""
	func _ready() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * .5
		var r := minf(size.x, size.y) * .36
		if letter != "":
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, .03))
			var f := SleepType.serif()
			var w := f.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 54)
			draw_string(f, c + Vector2(-w.x * .5, 18), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Color(1, 1, 1, .25))
			return
		if ring:
			for k in 5: draw_circle(c, r + 3.0 + k * 3.0, Color(colour, .14 - k * .025))
			draw_circle(c, r, colour)
			draw_circle(c, r - 6.0, Color(.06, .055, .06))
		else:
			draw_circle(c, r, colour)
			draw_circle(c + Vector2(-r * .3, -r * .3), r * .32, Color(1, 1, 1, .12))

func _picked(it: Dictionary, owned: bool) -> void:
	var s := str(it.get("slot", ""))
	if tab == "store" and not (owned and int(it.get("price", 0)) == 0):
		_select_store(it)
		return
	if not owned:
		store_filter = s
		show_tab("store")
		_select_store(it)
		return
	var v: Variant = it.get("key", "")
	if s in ["hair_color", "character"]: v = int(v)
	Account.set_look({s: v})
	_figure_sig = "" if s in ["character", "outfit"] else _figure_sig
	note("")
	_refresh_tiles()

# ---------------------------------------------------------------- the Sleepy Store

var _store_grid: HFlowContainer
func _build_store() -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	_body.add_child(head)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -4)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	titles.add_child(K.text("SPENT WITH THE COINS YOUR GAMES EARN", 11, K.FAINT, 700, true, 2))
	titles.add_child(K.serif("Sleepy Store", 40, K.BONE))
	if not Account.signed(): _body.add_child(_guest_box("Sign in to buy from the Sleepy Store. What you buy stays on your account."))
	# Featured: the large cards.
	var featured := HBoxContainer.new()
	featured.add_theme_constant_override("separation", 10)
	_body.add_child(featured)
	var feat: Array = []
	for id: String in Account.catalog:
		if bool(Account.catalog[id].get("featured", false)): feat.append(Account.catalog[id])
	feat = _sorted(feat)
	feat.reverse()
	for it: Dictionary in feat.slice(0, 3 if not mobile else 2): featured.add_child(_featured_card(it))
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	_body.add_child(chips)
	for f: Array in STORE_FILTERS:
		var b := K.button(f[1], "Tab", func():
			store_filter = f[0]
			for c in chips.get_children(): (c as Button).button_pressed = str(c.get_meta("f")) == store_filter
			_build_store_grid(), Vector2(0, 36), 14)
		b.toggle_mode = true
		b.button_pressed = store_filter == f[0]
		b.set_meta("f", f[0])
		chips.add_child(b)
	_store_grid = HFlowContainer.new()
	_store_grid.add_theme_constant_override("h_separation", 10)
	_store_grid.add_theme_constant_override("v_separation", 10)
	_body.add_child(_store_grid)
	_build_store_grid()

func _build_store_grid() -> void:
	if not is_instance_valid(_store_grid): return
	_clear(_store_grid)
	var l := Account.look()
	var list: Array = []
	for id: String in Account.catalog:
		var it: Dictionary = Account.catalog[id]
		if int(it.get("price", 0)) <= 0: continue
		if store_filter != "" and str(it.get("slot", "")) != store_filter: continue
		list.append(it)
	for it: Dictionary in _sorted(list):
		var worn := str(l.get(str(it.slot), "")) == str(it.key)
		_store_grid.add_child(_tile_card(it, worn, true))

func _featured_card(it: Dictionary) -> Control:
	var rc: Color = K.RARITY.get(str(it.get("rarity", "common")), K.DIM)
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 210)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st := K.box(Color(rc, .1), Color(rc, .7), 1, 6, 14, 12)
	st.border_width_top = 3
	st.shadow_color = Color(rc, .2)
	st.shadow_size = 16
	var hot := st.duplicate() as StyleBoxFlat
	hot.bg_color = Color(rc, .18)
	hot.shadow_size = 26
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", hot)
	b.add_theme_stylebox_override("pressed", hot)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14
	v.offset_right = -14
	v.offset_top = 12
	v.offset_bottom = -12
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	v.add_child(K.text("FEATURED  •  " + str(K.RARITY_NAME.get(str(it.get("rarity", "")), "")).to_upper(), 11, rc.lightened(.2), 700, true, 2))
	var pic := _thumb(it)
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(pic)
	var n := K.text(str(it.get("name", "")), 17, K.BONE, 700)
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.clip_text = true
	v.add_child(n)
	var owned: bool = str(it.id) in Account.owned()
	v.add_child(K.chip("OWNED", K.GOOD) if owned else K.coins(int(it.get("price", 0)), 17))
	b.pressed.connect(func(): _select_store(it))
	return b

## An item picked in the store: tried on, and the bar to buy (or wear) it.
func _select_store(it: Dictionary) -> void:
	_try_on(it)
	_clear(_detail)
	var rc: Color = K.RARITY.get(str(it.get("rarity", "common")), K.DIM)
	var st := K.box(Color(rc, .08), Color(rc, .6), 1, 6, 18, 14)
	st.border_width_left = 4
	_detail.add_theme_stylebox_override("panel", st)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	_detail.add_child(h)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	h.add_child(col)
	col.add_child(K.text(str(K.RARITY_NAME.get(str(it.get("rarity", "")), "")) + "  •  " + _slot_name(str(it.get("slot", ""))), 12, rc.lightened(.2), 700, true, 2))
	col.add_child(K.serif(str(it.get("name", "")), 30))
	var id := str(it.get("id", ""))
	var owned := Account.has_item(id)
	var worn := str(Account.look().get(str(it.slot), "")) == str(it.key)
	if worn:
		h.add_child(K.chip("WEARING", K.ACCENT_HI, true, 13))
	elif owned:
		h.add_child(K.button("Wear it", "Ready", func(): _wear(it), Vector2(150, 52), 18))
	else:
		h.add_child(K.coins(int(it.get("price", 0)), 24))
		var buy := K.button("Buy", "Coin", func(): _confirm_buy(it), Vector2(150, 52), 20)
		buy.disabled = not Account.signed()
		h.add_child(buy)
	_detail.visible = true
	_detail.modulate.a = 0.0
	create_tween().tween_property(_detail, "modulate:a", 1.0, .15)

static func _slot_name(s: String) -> String:
	for e: Array in SLOTS:
		if e[0] == s: return str(e[1])
	return s

func _wear(it: Dictionary) -> void:
	var v: Variant = it.get("key", "")
	if str(it.slot) == "hair_color": v = int(v)
	Account.set_look({str(it.slot): v})
	_try.clear()
	_figure_sig = ""
	_try_bar.visible = false
	note("Wearing %s." % str(it.get("name", "")))
	_select_store(it)
	_refresh_tiles()

func _confirm_buy(it: Dictionary) -> void:
	if is_instance_valid(_modal): _modal.queue_free()
	_modal = ColorRect.new()
	(_modal as ColorRect).color = Color(0, 0, 0, .7)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal)
	var box := PanelContainer.new()
	var rc: Color = K.RARITY.get(str(it.get("rarity", "common")), K.DIM)
	var st := K.box(Color(.025, .024, .028, .98), Color(rc, .8), 1, 8, 34, 28)
	st.border_width_top = 4
	st.shadow_color = Color(rc, .3)
	st.shadow_size = 40
	box.add_theme_stylebox_override("panel", st)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_modal.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.custom_minimum_size.x = 440
	box.add_child(v)
	v.add_child(K.text("SLEEPY STORE", 12, rc.lightened(.2), 700, true, 3))
	v.add_child(K.serif("Buy %s?" % str(it.get("name", "")), 34))
	var cost := HBoxContainer.new()
	cost.add_theme_constant_override("separation", 10)
	v.add_child(cost)
	cost.add_child(K.coins(int(it.get("price", 0)), 26))
	cost.add_child(K.text("of your %s" % K._thousands(Account.coins()), 15, K.DIM))
	var err := K.text("", 14, K.BAD.lightened(.3))
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	err.visible = false
	v.add_child(err)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var yes := K.button("Buy", "Coin", func(): pass, Vector2(0, 54), 20)
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(yes)
	row.add_child(K.button("Cancel", "", func(): _modal.queue_free(), Vector2(140, 54), 16))
	yes.pressed.connect(func():
		yes.disabled = true
		yes.text = "BUYING…"
		var e: String = await Account.buy(str(it.id))
		if e != "":
			err.text = e
			err.visible = true
			yes.disabled = false
			yes.text = "BUY"
			return
		_modal.queue_free()
		_bought(it))
	box.scale = Vector2(.94, .94)
	box.pivot_offset = Vector2(220, 120)
	box.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(box, "scale", Vector2.ONE, .2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(box, "modulate:a", 1.0, .15)

func _bought(it: Dictionary) -> void:
	var rc: Color = K.RARITY.get(str(it.get("rarity", "common")), K.DIM)
	note("%s is yours." % str(it.get("name", "")))
	# The ring flares in the item's colour, then settles back to the frame's.
	stage.set_ring(rc.lightened(.3))
	get_tree().create_timer(.9).timeout.connect(func(): if is_instance_valid(stage): stage.set_ring(K.frame_colour(str(_look().get("frame", "rust")))))
	_select_store(it)
	_refresh_tiles()
	_refresh_header()

# ---------------------------------------------------------------- Account

func _build_account() -> void:
	if not Account.signed():
		_body.add_child(_guest_box("You're playing offline. Sign in or make an account to set a picture, use the store and keep your stats."))
		return
	var pic: Array = K.panel("PROFILE PICTURE")
	_body.add_child(pic[0])
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 16)
	(pic[1] as VBoxContainer).add_child(ph)
	var p := K.Portrait.new()
	p.custom_minimum_size = Vector2(96, 96)
	p.set_player(Account.picture(Account.account_id(), Account.picture_ver()), K.frame_colour(str(Account.look().get("frame", "rust"))), Account.display_name())
	ph.add_child(p)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	ph.add_child(pv)
	pv.add_child(K.button("Use a portrait of my survivor", "Primary", _take_portrait, Vector2(0, 44), 15))
	if not mobile: pv.add_child(K.button("Choose an image…", "", _choose_image, Vector2(0, 40), 14))
	var nm: Array = K.panel("NAME IN GAME")
	_body.add_child(nm[0])
	var nr := HBoxContainer.new()
	nr.add_theme_constant_override("separation", 8)
	(nm[1] as VBoxContainer).add_child(nr)
	var name_edit := LineEdit.new()
	name_edit.text = Account.display_name()
	name_edit.max_length = 18
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nr.add_child(name_edit)
	var save_name := func():
		var e: String = await Account.set_display_name(name_edit.text)
		note(e if e != "" else "You're %s now." % Account.display_name(), e != "")
	name_edit.text_submitted.connect(func(_t): save_name.call())
	nr.add_child(K.button("Save", "", save_name, Vector2(100, 44), 14))
	var pw: Array = K.panel("PASSWORD", "AT LEAST 6 CHARACTERS")
	_body.add_child(pw[0])
	var old := LineEdit.new()
	old.secret = true
	old.placeholder_text = "Current password"
	(pw[1] as VBoxContainer).add_child(old)
	var fresh := LineEdit.new()
	fresh.secret = true
	fresh.placeholder_text = "New password"
	(pw[1] as VBoxContainer).add_child(fresh)
	(pw[1] as VBoxContainer).add_child(K.button("Change password", "", func():
		var e: String = await Account.change_password(old.text, fresh.text)
		if e == "":
			old.clear()
			fresh.clear()
		note(e if e != "" else "Password changed.", e != ""), Vector2(0, 42), 14))
	var out: Array = K.panel("SIGNED IN AS @" + Account.username.to_upper())
	_body.add_child(out[0])
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 10)
	(out[1] as VBoxContainer).add_child(orow)
	orow.add_child(K.button("Sign out", "", _to_sign_in, Vector2(140, 44), 15))
	var del := K.button("Delete account…", "Ghost", func(): _confirm_delete(), Vector2(0, 44), 14)
	orow.add_child(del)

func _take_portrait() -> void:
	_end_try()
	note("Taking the portrait…")
	var img: Image = await stage.portrait(256)
	var e: String = await Account.upload_picture(img.save_png_to_buffer())
	note(e if e != "" else "Your picture is set. Everyone sees it in rooms and on the boards.", e != "")
	if tab == "account": _refresh_all()

func _choose_image() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Images"])
	fd.use_native_dialog = true
	add_child(fd)
	fd.file_selected.connect(func(path: String):
		fd.queue_free()
		var img := Image.load_from_file(path)
		if img == null:
			note("That image couldn't be read.", true)
			return
		var side := mini(img.get_width(), img.get_height())
		img = img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
		img.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGB8)
		var e: String = await Account.upload_picture(img.save_png_to_buffer())
		note(e if e != "" else "Your picture is set.", e != "")
		if tab == "account": _refresh_all())
	fd.canceled.connect(func(): fd.queue_free())
	fd.popup_centered_ratio(.6)

func _confirm_delete() -> void:
	if is_instance_valid(_modal): _modal.queue_free()
	_modal = ColorRect.new()
	(_modal as ColorRect).color = Color(0, 0, 0, .75)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_modal)
	var box := PanelContainer.new()
	var st := K.box(Color(.03, .02, .02, .98), Color(K.BAD, .8), 1, 8, 34, 28)
	st.border_width_top = 4
	box.add_theme_stylebox_override("panel", st)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_modal.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.custom_minimum_size.x = 460
	box.add_child(v)
	v.add_child(K.serif("Delete your account?", 32))
	var l := K.text("Your profile, stats, picture and everything bought in the store are deleted for good. This can't be undone.", 15, K.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var pw := LineEdit.new()
	pw.secret = true
	pw.placeholder_text = "Your password"
	v.add_child(pw)
	var err := K.text("", 14, K.BAD.lightened(.3))
	v.add_child(err)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var go := K.button("Delete for good", "Primary", func(): pass, Vector2(0, 50), 16)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	row.add_child(K.button("Keep it", "", func(): _modal.queue_free(), Vector2(130, 50), 16))
	go.pressed.connect(func():
		var e: String = await Account.delete_account(pw.text)
		if e != "":
			err.text = e
			return
		_modal.queue_free()
		main.leave_room_for_account()
		hide()
		main._show_menu("home"))

func _unhandled_input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if is_instance_valid(_modal): _modal.queue_free()
		else: _back()
