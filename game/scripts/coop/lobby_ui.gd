extends Control
## 0.45: the multiplayer screens, full-screen over the menu street.
##
##  Browse   the open games (from the online lobby, no addresses), who is online right now and what they are
##           doing, the public lobby chat, your name (click to change), Host game, and Join by address for LAN
##           or VPN play.
##  Room     the squad you hosted or joined: five places with each survivor's name, character, Host / AI / You
##           badges and Ready; your survivor's look; the squad's own chat (only the squad sees it); Ready up, and
##           for the host Start mission once everyone is ready.
## session.gd owns the network; this file only draws and forwards clicks.
##
## 0.88 (owner: overhauled): behind every screen the picture of the game it is about; Browse, then HOST A GAME: three
## cards (the story missions, Survive the Night, Survive the Night PvP); the room of the one picked: a squad of five, or
## PvP's two sides of up to ten with the host's settings. The rank (career.gd) goes with the name.
const Career := preload("res://scripts/coop/survive/career.gd")
const ART := "res://assets/ui/modes/%s.jpg"
const MODES_ORDER := ["mission", "survive", "pvp"]
const CARD_TITLES := {"mission": "Story Missions", "survive": "Survive the Night", "pvp": "Survive the Night PvP"}
const CARD_LINES := {"mission": ["Co-op", "1 to 5 players"], "survive": ["Co-op", "1 to 5 players", "Build by day, hold by night"],
	"pvp": ["Team against team", "Up to 12 v 12, with AI", "Rounds, two bases, day and night"]}
## 0.89: the account's pieces (pictures, levels, coins), the squad room in 3D, what friends are doing.
const K := preload("res://scripts/account/ui_kit.gd")
const SquadRoom := preload("res://scripts/coop/squad_room.gd")
const PRESENCE := {"menu": "In menus", "lobby": "In a room", "hosting": "Hosting", "playing": "Playing", "offline": "Offline"}
const CARD_TINT := {"mission": Color(.86, .2, .16), "survive": Color(1.0, .62, .25), "pvp": Color(.4, .7, 1.0)}

const BONE := Color(.9, .88, .84)
const DIM := Color(.6, .6, .62)
const FAINT := Color(.42, .42, .45)
const ACCENT := Color(.72, .36, .1)
const ACCENT_HI := Color(.95, .6, .24)
const GOOD := Color(.2, .66, .36)
const WARN := Color(.9, .62, .2)
const STATE_TEXT := {"menu": ["In menus", Color(.2, .66, .36)], "hosting": ["Hosting a game", Color(.9, .62, .2)],
	"in a lobby": ["In a squad", Color(.9, .62, .2)], "in a game": ["On a mission", Color(.78, .16, .16)]}

var session
var net
var view := ""
var _fonts := {}

var _body: Control
var _footer_left: HBoxContainer
var _footer_right: HBoxContainer
var _note: Label
var _name_label: Label
var _dot: Panel
var _status: Label
# browse
var _games: VBoxContainer
var _games_empty: Control
var _games_count: Label
var _online: VBoxContainer
var _online_count: Label
var _lobby_chat: RichTextLabel
var _lobby_input: LineEdit
var _address_row: HBoxContainer
# room
var _squad: VBoxContainer
var _squad_count: Label
var _party_chat: RichTextLabel
var _party_input: LineEdit
var _ready: Button
var _start: Button
## 0.46: the game mode: the host's three buttons, everyone's line saying what it means.
var _mode_buttons := {}
## 0.85: the game: a mission or Survive the Night (the host's buttons).
var _kind_buttons := {}
var _mode_about: Label
var _room_title: Label
var _room_sub: Label
var _lobby_lines: Array = []
var _art: TextureRect
var _art_key := ""
var _picking := false            # the mode cards are up (before hosting)
var _sides: Array = []           # PvP's room: a column a side
var _rules_box: Container
var _room_kind := ""
# 0.89
var _me_portrait: SleepUIKit.Portrait
var _me_button: Button
var _store_button: Button
var _me_level: SleepUIKit.LevelBadge
var _me_coins: HBoxContainer
var _stage: SleepSquadRoom
var _code_box: VBoxContainer
var _invite_list: VBoxContainer
var _party_box: VBoxContainer
var _friends_box: VBoxContainer
var _friends_tab := "friends"
var _friend_tabs := {}
var _code_edit: LineEdit
var _room_tools: Control

func setup(owner_session) -> void:
	session = owner_session
	net = session.lobby
	name = "LobbyUI"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = _theme()
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(.012, .01, .012, .94))
	grad.set_color(1, Color(.012, .01, .012, .72))
	g.gradient = grad
	g.fill_from = Vector2(0, 0)
	g.fill_to = Vector2(1, 0)
	shade.texture = g
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	# The picture of the game this screen is about, dim behind it, drifting a little.
	_art = TextureRect.new()
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.modulate = Color(1, 1, 1, 0)
	add_child(_art)
	var veil := TextureRect.new()
	var vg := GradientTexture2D.new()
	var vgrad := Gradient.new()
	vgrad.set_color(0, Color(.012, .01, .012, .74))
	vgrad.set_color(1, Color(.012, .01, .012, .5))
	vg.gradient = vgrad
	vg.fill_from = Vector2(0, 0)
	vg.fill_to = Vector2(0, 1)
	veil.texture = vg
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 36)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	column.add_child(_header())
	var rule := ColorRect.new()
	rule.color = Color(1, 1, 1, .07)
	rule.custom_minimum_size.y = 1
	column.add_child(rule)
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_body)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	footer.custom_minimum_size.y = 54
	column.add_child(footer)
	_footer_left = HBoxContainer.new()
	_footer_left.add_theme_constant_override("separation", 10)
	footer.add_child(_footer_left)
	_note = _text("", 14, DIM)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_note.clip_text = true
	footer.add_child(_note)
	_footer_right = HBoxContainer.new()
	_footer_right.add_theme_constant_override("separation", 10)
	footer.add_child(_footer_right)
	net.changed.connect(_net_changed)
	net.chat.connect(_lobby_line)
	net.status.connect(_net_status)
	Account.changed.connect(func(): if visible: _refresh_name())
	Account.social_changed.connect(_social_changed)
	_net_status("Online" if net.online else "Connecting to the lobby…", net.online)

# ---------------------------------------------------------------- look

## 0.54: the game's own faces (SleepType), not Windows' Bahnschrift. Condensed is the street-sign capitals (set
## in capitals: `_text` and `_button` upper-case what they show in it); the rest is the text face at `weight`.
func font(weight: int, condensed := false, spacing := 0) -> Font:
	var key := "%d/%s/%d" % [weight, condensed, spacing]
	if _fonts.has(key): return _fonts[key]
	var f: Font = SleepType.street(spacing + 1) if condensed else SleepType.text(clampi(weight, 400, 800))
	_fonts[key] = f
	return f

static func box(bg: Color, border := Color(0, 0, 0, 0), width := 0, radius := 3, mx := 14, my := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	s.anti_aliasing = true
	return s

func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(400)
	t.default_font_size = 16
	t.set_color("font_color", "Label", BONE)
	# Buttons: quiet by default, the accent on hover; a primary (red), a ready (green) and a ghost variation.
	t.set_font("font", "Button", font(600, true, 1))
	t.set_font_size("font_size", "Button", 16)
	for c in ["font_color", "font_focus_color"]: t.set_color(c, "Button", BONE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(.5, .5, .52))
	t.set_stylebox("normal", "Button", box(Color(1, 1, 1, .05), Color(1, 1, 1, .14), 1, 3, 18, 9))
	t.set_stylebox("hover", "Button", box(Color(1, 1, 1, .1), ACCENT, 1, 3, 18, 9))
	t.set_stylebox("pressed", "Button", box(ACCENT.darkened(.35), ACCENT, 1, 3, 18, 9))
	t.set_stylebox("disabled", "Button", box(Color(1, 1, 1, .025), Color(1, 1, 1, .06), 1, 3, 18, 9))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), Color(1, 1, 1, .35), 1, 3))
	for variant: Array in [["Primary", ACCENT, ACCENT_HI, ACCENT.darkened(.3)], ["Ready", Color(.15, .5, .27), Color(.2, .62, .34), Color(.12, .4, .22)]]:
		var n: String = variant[0]
		t.set_type_variation(n, "Button")
		var normal := box(variant[1], (variant[1] as Color).darkened(.45), 0, 3, 22, 10)
		normal.border_width_bottom = 3
		var hover := box(variant[2], (variant[2] as Color).darkened(.45), 0, 3, 22, 10)
		hover.border_width_bottom = 3
		hover.shadow_color = Color(variant[2], .35)
		hover.shadow_size = 10
		t.set_stylebox("normal", n, normal)
		t.set_stylebox("hover", n, hover)
		t.set_stylebox("pressed", n, box(variant[3], Color(0, 0, 0, 0), 0, 3, 22, 10))
		t.set_stylebox("disabled", n, box(Color(.16, .1, .1, .8), Color(1, 1, 1, .05), 1, 3, 22, 10))
		t.set_color("font_color", n, Color.WHITE)
	t.set_type_variation("Ghost", "Button")
	t.set_stylebox("normal", "Ghost", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 10, 6))
	t.set_stylebox("hover", "Ghost", box(Color(1, 1, 1, .07), Color(0, 0, 0, 0), 0, 3, 10, 6))
	t.set_stylebox("pressed", "Ghost", box(Color(1, 1, 1, .12), Color(0, 0, 0, 0), 0, 3, 10, 6))
	t.set_color("font_color", "Ghost", DIM)
	t.set_font_size("font_size", "Ghost", 14)
	# Fields.
	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, .5), Color(1, 1, 1, .12), 1, 3, 12, 9))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, .55), ACCENT, 1, 3, 12, 9))
	t.set_stylebox("read_only", "LineEdit", box(Color(0, 0, 0, .3), Color(1, 1, 1, .06), 1, 3, 12, 9))
	t.set_color("font_color", "LineEdit", BONE)
	t.set_color("font_placeholder_color", "LineEdit", FAINT)
	t.set_color("caret_color", "LineEdit", ACCENT_HI)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, .5))
	# Panels and lists.
	var panel := box(Color(.028, .027, .032, .9), Color(1, 1, 1, .065), 1, 4, 18, 14)
	panel.shadow_color = Color(0, 0, 0, .5)
	panel.shadow_size = 18
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("normal", "RichTextLabel", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0, 0))
	t.set_font("normal_font", "RichTextLabel", font(400))
	t.set_font("bold_font", "RichTextLabel", font(700))
	t.set_font("italics_font", "RichTextLabel", font(300))
	t.set_font_size("normal_font_size", "RichTextLabel", 15)
	t.set_font_size("bold_font_size", "RichTextLabel", 15)
	t.set_font_size("italics_font_size", "RichTextLabel", 14)
	t.set_color("default_color", "RichTextLabel", BONE)
	var grab := box(Color(1, 1, 1, .16), Color(0, 0, 0, 0), 0, 3, 0, 0)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(1, 1, 1, .3), Color(0, 0, 0, 0), 0, 3, 0, 0))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ACCENT, Color(0, 0, 0, 0), 0, 3, 0, 0))
	var track := box(Color(1, 1, 1, .03), Color(0, 0, 0, 0), 0, 3, 3, 0)
	t.set_stylebox("scroll", "VScrollBar", track)
	# Option buttons (the survivor's look) and their lists.
	t.set_font("font", "OptionButton", font(400))
	t.set_font_size("font_size", "OptionButton", 15)
	t.set_stylebox("normal", "OptionButton", box(Color(0, 0, 0, .45), Color(1, 1, 1, .12), 1, 3, 12, 7))
	t.set_stylebox("hover", "OptionButton", box(Color(1, 1, 1, .06), ACCENT, 1, 3, 12, 7))
	t.set_stylebox("pressed", "OptionButton", box(Color(1, 1, 1, .08), ACCENT, 1, 3, 12, 7))
	t.set_stylebox("focus", "OptionButton", box(Color(0, 0, 0, 0), Color(1, 1, 1, .3), 1, 3))
	t.set_stylebox("panel", "PopupMenu", box(Color(.05, .05, .06, .98), Color(1, 1, 1, .1), 1, 3, 6, 6))
	t.set_stylebox("hover", "PopupMenu", box(Color(ACCENT, .7), Color(0, 0, 0, 0), 0, 2, 6, 4))
	t.set_font("font", "PopupMenu", font(400))
	t.set_color("font_color", "PopupMenu", BONE)
	return t

func _text(words: String, size: int, colour := BONE, weight := 400, condensed := false, spacing := 0) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	if weight != 400 or condensed or spacing != 0: l.add_theme_font_override("font", font(weight, condensed, spacing))
	l.uppercase = condensed
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(words: String, variant: String, call: Callable, min_size := Vector2.ZERO, size := 16) -> Button:
	var b := Button.new()
	b.text = words.to_upper()
	if variant != "": b.theme_type_variation = variant
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(call)
	return b

func _panel(title: String, side := "") -> Array:
	var p := PanelContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	var tick := ColorRect.new()
	tick.color = ACCENT
	tick.custom_minimum_size = Vector2(3, 16)
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tick)
	head.add_child(_text(title, 15, BONE, 700, true, 2))
	var count := _text(side, 13, FAINT, 500, true, 1)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(count)
	return [p, v, count, head]

func _chip(words: String, colour: Color, filled := false) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", box(Color(colour, .9) if filled else Color(colour, .14), Color(colour, .7), 0 if filled else 1, 2, 8, 2))
	c.add_child(_text(words, 11, Color.WHITE if filled else colour.lightened(.25), 700, true, 1))
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _dot_panel(colour: Color, d := 9) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(d, d)
	p.add_theme_stylebox_override("panel", box(colour, Color(0, 0, 0, 0), 0, d))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _scroll(content: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(content)
	return s

func _chat_box(placeholder: String, on_send: Callable) -> Array:
	var log := RichTextLabel.new()
	log.bbcode_enabled = true
	log.scroll_following = true
	log.selection_enabled = true
	log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log.custom_minimum_size.y = 80
	log.add_theme_constant_override("line_separation", 3)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var input := LineEdit.new()
	input.placeholder_text = placeholder
	input.max_length = 160
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 15)
	input.text_submitted.connect(func(_t): _send_from(input, on_send))
	row.add_child(input)
	row.add_child(_button("SEND", "Primary", func(): _send_from(input, on_send), Vector2(64, 0), 14))
	return [log, row, input]

func _send_from(input: LineEdit, on_send: Callable) -> void:
	var t := input.text.strip_edges()
	if t.is_empty(): return
	input.clear()
	on_send.call(t)
	input.grab_focus()

static func escape(t: String) -> String: return t.replace("[", "[lb]")

func _stamp() -> String:
	var now := Time.get_time_dict_from_system()
	return "[color=#5d5d63]%02d:%02d[/color]  " % [now.hour, now.minute]

# ---------------------------------------------------------------- header

func _header() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.custom_minimum_size.y = 62
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	h.add_child(titles)
	_room_sub = _text("CO-OP  •  UP TO FIVE SURVIVORS", 12, ACCENT_HI, 700, true, 3)
	titles.add_child(_room_sub)
	_room_title = _text("Multiplayer", 44, BONE)
	_room_title.add_theme_font_override("font", SleepType.serif())
	titles.add_child(_room_title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(spacer)
	# 0.94: Customize and the Sleepy Store from the Multiplayer screen, inside a room too (over the room, kept open).
	var custom := _button("CUSTOMIZE", "Ghost", func(): session.main.open_profile("customize", "multiplayer"), Vector2(0, 46), 14)
	custom.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(custom)
	_store_button = _button("SLEEPY STORE", "Ghost", func(): session.main.open_profile("store", "multiplayer"), Vector2(0, 46), 14)
	_store_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_store_button)
	# 0.89: the player's card (picture, name, level, coins): the Profile page from here (0.94: inside a room too).
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", box(Color(1, 1, 1, .045), Color(1, 1, 1, .1), 1, 6, 12, 7))
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(chip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(row)
	var click := Button.new()
	_me_button = click
	click.focus_mode = Control.FOCUS_NONE
	click.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	click.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	click.add_theme_stylebox_override("hover", box(Color(1, 1, 1, .035), Color(ACCENT_HI, .7), 1, 6, 0, 0))
	click.add_theme_stylebox_override("pressed", box(Color(1, 1, 1, .06), Color(ACCENT_HI, .9), 1, 6, 0, 0))
	click.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# 0.94: inside a room too: the Profile opens over the room (which stays open), a changed look reaches it at once.
	click.pressed.connect(func(): session.main.open_profile("overview", "multiplayer"))
	chip.add_child(click)
	_me_portrait = K.Portrait.new()
	_me_portrait.custom_minimum_size = Vector2(44, 44)
	_me_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_me_portrait)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(who)
	_name_label = _text("", 18, BONE, 600)
	who.add_child(_name_label)
	var lv := HBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.add_child(lv)
	_me_level = K.LevelBadge.new()
	_me_level.custom_minimum_size = Vector2(20, 20)
	lv.add_child(_me_level)
	_rank_label = _text("", 12, ACCENT_HI, 700, true, 2)
	_rank_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv.add_child(_rank_label)
	_me_coins = HBoxContainer.new()
	_me_coins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(_me_coins)
	# The lobby connection.
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", box(Color(0, 0, 0, .35), Color(1, 1, 1, .08), 1, 14, 12, 6))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pill)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	pill.add_child(prow)
	_dot = _dot_panel(WARN)
	prow.add_child(_dot)
	_status = _text("", 13, BONE, 600, true, 1)
	prow.add_child(_status)
	_refresh_name()
	return h

var _rank_label: Label
func _refresh_name() -> void:
	if _name_label == null: return
	var ring := K.frame_colour(str(Account.look().get("frame", "rust")))
	var lvl: int = Account.level() if Account.signed() else Career.rank()
	_name_label.text = Account.display_name() if Account.ready_to_play() else net.player_name
	_me_portrait.set_player(Account.picture(Account.account_id(), Account.picture_ver()), ring, _name_label.text)
	_me_level.level = lvl
	_me_level.colour = ring.lightened(.1)
	_me_level.queue_redraw()
	_rank_label.text = "LEVEL %d" % lvl
	for c in _me_coins.get_children():
		_me_coins.remove_child(c)
		c.queue_free()
	if Account.signed(): _me_coins.add_child(K.coins(Account.coins(), 13))

func _net_status(text: String, ok: bool) -> void:
	if not is_instance_valid(_status): return
	var n: int = net.players.size() + 1
	_status.text = ("ONLINE  •  %d PLAYER%s" % [n, "" if n == 1 else "S"]) if ok else text.to_upper()
	_dot.add_theme_stylebox_override("panel", box(GOOD if ok else (WARN if text.begins_with("Connecting") else Color(.8, .2, .2)), Color(0, 0, 0, 0), 0, 9))
	if ok and _lobby_lines.is_empty():
		_add_lobby("", "You are online as %s. The lobby chat is public: everyone running the game sees it." % net.player_name, false, true)

# ---------------------------------------------------------------- views

func show_view() -> void:
	var want := "room" if session.peer != null else ("modes" if _picking else "browse")
	if session.peer != null: _picking = false
	visible = true
	_refresh_name()
	if want != view or (want == "room" and _room_kind != session.kind):
		_close_invites()
		view = want
		for c in _body.get_children(): c.queue_free()
		for c in _footer_left.get_children(): c.queue_free()
		for c in _footer_right.get_children(): c.queue_free()
		match view:
			"browse": _build_browse()
			"modes": _build_modes()
			_: _build_room()
		_body.modulate.a = 0.0
		create_tween().tween_property(_body, "modulate:a", 1.0, .2)
	_show_art(session.kind if view == "room" else "survive", .5 if view == "room" else .34)
	refresh()
	note(session.status)

static func art(kind: String) -> Texture2D:
	return load(ART % kind) if ResourceLoader.exists(ART % kind) else null

func _show_art(kind: String, strength: float) -> void:
	if _art_key == kind + str(strength): return
	_art_key = kind + str(strength)
	_art.texture = art(kind)
	_art.modulate.a = 0.0
	create_tween().tween_property(_art, "modulate:a", strength, .5)

func refresh() -> void:
	if view == "browse": _refresh_games(); _refresh_online()
	elif view == "room": refresh_room()
	_net_status("Online" if net.online else "Connecting to the lobby…", net.online)

func note(text: String) -> void:
	if is_instance_valid(_note): _note.text = text

func _net_changed() -> void:
	if not visible: return
	if view == "browse":
		_refresh_games()
		_refresh_online()
	_net_status("Online" if net.online else "Lobby offline. Retrying…", net.online)

# ---------------------------------------------------------------- browse

func _build_browse() -> void:
	_room_sub.text = "CO-OP AND TEAM AGAINST TEAM"
	_room_title.text = "Multiplayer"
	var cols := HBoxContainer.new()
	cols.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cols.add_theme_constant_override("separation", 18)
	_body.add_child(cols)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.75
	left.add_theme_constant_override("separation", 12)
	cols.add_child(left)
	# 0.89: Quick Play: one click into the best open room of a game (none open: this player hosts one).
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 12)
	quick.custom_minimum_size.y = 150
	left.add_child(quick)
	for k: String in MODES_ORDER:
		var tile := QuickTile.new()
		tile.ui = self
		tile.kind = k
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quick.add_child(tile)
	var games: Array = _panel("OPEN GAMES")
	(games[0] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(games[0])
	_games_count = games[2]
	var head: HBoxContainer = games[3]
	head.add_child(_button("REFRESH", "Ghost", _refresh_pressed))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	(games[1] as VBoxContainer).add_child(columns)
	for spec in [["", .55], ["HOST", 2.0], ["GAME", 2.0], ["PLAYERS", 1.1], ["STATUS", 1.1]]:
		var l := _text(spec[0], 11, FAINT, 700, true, 2)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_stretch_ratio = spec[1]
		columns.add_child(l)
	var pad := Control.new()
	pad.custom_minimum_size.x = 104
	columns.add_child(pad)
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(games[1] as VBoxContainer).add_child(stack)
	_games = VBoxContainer.new()
	_games.add_theme_constant_override("separation", 6)
	var scroll := _scroll(_games)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(scroll)
	var empty := VBoxContainer.new()
	empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	empty.alignment = BoxContainer.ALIGNMENT_CENTER
	empty.add_theme_constant_override("separation", 6)
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(empty)
	var e1 := _text("NO OPEN GAMES RIGHT NOW", 20, DIM, 700, true, 2)
	e1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.add_child(e1)
	var e2 := _text("Host one: everyone online sees it here straight away.", 15, FAINT)
	e2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.add_child(e2)
	_games_empty = empty
	# Host, a room by its code, and the old way in for LAN / VPN.
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	left.add_child(actions)
	actions.add_child(_button("HOST A GAME", "Primary", _open_modes, Vector2(280, 60), 22))
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "Room code"
	_code_edit.max_length = 7
	_code_edit.custom_minimum_size = Vector2(150, 50)
	_code_edit.add_theme_font_override("font", SleepType.mono())
	_code_edit.add_theme_font_size_override("font_size", 20)
	_code_edit.text_changed.connect(func(t: String):
		var up := t.to_upper()
		if up != t:
			var c := _code_edit.caret_column
			_code_edit.text = up
			_code_edit.caret_column = c)
	_code_edit.text_submitted.connect(func(t: String): _join_code())
	actions.add_child(_code_edit)
	actions.add_child(_button("JOIN", "", _join_code, Vector2(90, 50), 15))
	actions.add_child(_button("JOIN BY ADDRESS", "Ghost", _toggle_address, Vector2(0, 50), 14))
	_address_row = HBoxContainer.new()
	_address_row.add_theme_constant_override("separation", 8)
	_address_row.visible = false
	_address_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_address_row)
	var address := LineEdit.new()
	address.placeholder_text = "Host address (LAN or VPN)"
	address.text = session.address
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address.text_changed.connect(func(v): session.address = v.strip_edges())
	address.text_submitted.connect(func(_v): session.join_game())
	_address_row.add_child(address)
	_address_row.add_child(_button("CONNECT", "", func(): session.join_game(), Vector2(0, 0), 14))
	# The party, friends (and recent players, requests), and the lobby chat.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	cols.add_child(right)
	if Account.signed():
		var party: Array = _panel("PARTY")
		right.add_child(party[0])
		_party_box = party[1]
		var friends: Array = _panel("FRIENDS")
		(friends[0] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
		right.add_child(friends[0])
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 2)
		(friends[1] as VBoxContainer).add_child(tabs)
		_friend_tabs.clear()
		for t: Array in [["friends", "Friends"], ["recent", "Played with"], ["requests", "Requests"]]:
			var b := _button(t[1], "Ghost", func():
				_friends_tab = t[0]
				_refresh_friends(), Vector2(0, 32), 13)
			b.toggle_mode = true
			tabs.add_child(b)
			_friend_tabs[t[0]] = b
		var add := HBoxContainer.new()
		add.add_theme_constant_override("separation", 6)
		(friends[1] as VBoxContainer).add_child(add)
		var who := LineEdit.new()
		who.placeholder_text = "Add a friend by username"
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add.add_child(who)
		var send := func():
			if who.text.strip_edges().length() < 3: return
			var e: String = await Account.friend_add(who.text.strip_edges())
			note(e if e != "" else "Friend request sent to %s." % who.text.strip_edges())
			if e == "": who.clear()
		who.text_submitted.connect(func(_t): send.call())
		add.add_child(_button("ADD", "", send, Vector2(70, 0), 13))
		_friends_box = VBoxContainer.new()
		_friends_box.add_theme_constant_override("separation", 4)
		(friends[1] as VBoxContainer).add_child(_scroll(_friends_box))
		Account.refresh_social()
		_refresh_party()
		_refresh_friends()
	else:
		_party_box = null
		_friends_box = null
		var online: Array = _panel("ONLINE NOW")
		(online[0] as Control).custom_minimum_size.y = 200
		(online[0] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
		(online[0] as Control).size_flags_stretch_ratio = .75
		right.add_child(online[0])
		_online_count = online[2]
		_online = VBoxContainer.new()
		_online.add_theme_constant_override("separation", 2)
		(online[1] as VBoxContainer).add_child(_scroll(_online))
	var chat: Array = _panel("LOBBY CHAT", "PUBLIC")
	(chat[0] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	(chat[0] as Control).size_flags_stretch_ratio = .7
	right.add_child(chat[0])
	var parts: Array = _chat_box("Say something to everyone online…", _say_lobby)
	_lobby_chat = parts[0]
	_lobby_input = parts[2]
	(chat[1] as VBoxContainer).add_child(parts[0])
	(chat[1] as VBoxContainer).add_child(parts[1])
	for line: String in _lobby_lines: _lobby_chat.append_text(line + "\n")
	_footer_left.add_child(_button("‹  BACK", "", func(): session.leave_lobby(), Vector2(120, 46), 15))
	_footer_right.add_child(_text("v" + net.version, 12, FAINT, 500, true, 1))

func _join_code() -> void:
	var c := _code_edit.text.strip_edges()
	if c.is_empty():
		_code_edit.grab_focus()
		return
	session.join_code(c)

## Quick Play's tile: the game's picture, its name, and the button.
class QuickTile extends PanelContainer:
	var ui
	var kind := "mission"
	func _ready() -> void:
		var c: Color = ui.CARD_TINT[kind]
		var st: StyleBoxFlat = ui.box(Color(.02, .02, .024, .9), Color(c, .35), 1, 5, 0, 0)
		st.border_width_bottom = 3
		st.border_color = Color(c, .7)
		add_theme_stylebox_override("panel", st)
		clip_contents = true
		var art := TextureRect.new()
		art.texture = ui.art(kind)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.modulate = Color(.72, .72, .76)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(art)
		var shade := TextureRect.new()
		var g := GradientTexture2D.new()
		var grad := Gradient.new()
		grad.set_color(0, Color(0, 0, 0, .05))
		grad.set_color(1, Color(.01, .01, .012, .94))
		g.gradient = grad
		g.fill_from = Vector2(0, 0)
		g.fill_to = Vector2(0, 1)
		shade.texture = g
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
		var m := MarginContainer.new()
		for side in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + side, 14)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(m)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_END
		v.add_theme_constant_override("separation", 6)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(v)
		var t: Label = ui._text(str(ui.CARD_TITLES[kind]), 26, Color(.97, .95, .9))
		t.add_theme_font_override("font", SleepType.serif())
		t.add_theme_constant_override("outline_size", 6)
		t.add_theme_color_override("font_outline_color", Color(0, 0, 0, .5))
		v.add_child(t)
		var b: Button = ui._button("QUICK PLAY", "Primary", func(): ui.session.quick_play(kind), Vector2(0, 40), 15)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.disabled = not Account.signed()
		if not Account.signed(): b.tooltip_text = "Sign in to use Quick Play."
		v.add_child(b)

## From the relay. Our own lines come back from it as well: they were written when sent.
func _lobby_line(who: String, text: String, own: bool, system: bool) -> void:
	if own and not system: return
	_add_lobby(who, text, false, system)

func _add_lobby(who: String, text: String, own: bool, system: bool) -> void:
	var line := ""
	if system: line = _stamp() + "[i][color=#8b8b90]%s[/color][/i]" % escape(text)
	else: line = _stamp() + "[b][color=%s]%s[/color][/b]  %s" % ["#e05050" if own else "#e8c9a0", escape(who), escape(text)]
	_lobby_lines.append(line)
	if _lobby_lines.size() > 120: _lobby_lines.pop_front()
	if is_instance_valid(_lobby_chat) and view == "browse": _lobby_chat.append_text(line + "\n")

func _refresh_games() -> void:
	if not is_instance_valid(_games): return
	for c in _games.get_children(): c.queue_free()
	var list: Array = net.games()
	_games_empty.visible = list.is_empty()
	_games_count.text = "%d LISTED" % list.size() if net.online else "LOBBY OFFLINE"
	for g: Dictionary in list: _games.add_child(_game_row(g))

func _game_row(g: Dictionary) -> Control:
	var row := PanelContainer.new()
	var normal := box(Color(1, 1, 1, .035), Color(1, 1, 1, .05), 1, 3, 14, 10)
	var hot := box(Color(1, 1, 1, .075), Color(ACCENT, .7), 1, 3, 14, 10)
	row.add_theme_stylebox_override("panel", normal)
	row.mouse_entered.connect(func(): row.add_theme_stylebox_override("panel", hot))
	row.mouse_exited.connect(func(): row.add_theme_stylebox_override("panel", normal))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	row.add_child(h)
	var kind := str(g.get("kind", "mission"))
	if not CARD_TITLES.has(kind): kind = "mission"
	var thumb := TextureRect.new()
	thumb.texture = art(kind)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.custom_minimum_size = Vector2(64, 46)
	thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thumb.size_flags_stretch_ratio = .55
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(thumb)
	var host := VBoxContainer.new()
	host.add_theme_constant_override("separation", -2)
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.size_flags_stretch_ratio = 2.0
	h.add_child(host)
	host.add_child(_text(str(g.get("host", "?")), 17, BONE, 600))
	var same: bool = g.get("same_version", true)
	host.add_child(_text("Same version" if same else "Different version", 12, FAINT if same else WARN))
	var mission := _text(str(g.get("mission", "Olivar Family Mart")), 15, DIM)
	mission.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mission.size_flags_stretch_ratio = 2.0
	h.add_child(mission)
	var people := HBoxContainer.new()
	people.add_theme_constant_override("separation", 3)
	people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	people.size_flags_stretch_ratio = 1.1
	h.add_child(people)
	var humans := int(g.get("p", 1))
	var bots := int(g.get("b", 0))
	var room := maxi(int(g.get("max", 5)), 1)
	if room <= 5:
		for k in room:
			var pip := Panel.new()
			pip.custom_minimum_size = Vector2(9, 16)
			pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pip.add_theme_stylebox_override("panel", box(ACCENT_HI if k < humans else (Color(.35, .45, .6) if k < humans + bots else Color(1, 1, 1, .1)), Color(0, 0, 0, 0), 0, 2, 0, 0))
			people.add_child(pip)
	people.add_child(_text("  %d / %d" % [humans, room], 15, DIM, 600, true))
	var playing := str(g.get("st", "lobby")) != "lobby"
	var state := HBoxContainer.new()
	state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state.size_flags_stretch_ratio = 1.1
	state.add_child(_chip("PLAYING" if playing else "IN LOBBY", WARN if playing else GOOD))
	h.add_child(state)
	var why := ""
	# (0.94: Survive the Night and PvP take players in while they go on.)
	if playing and not bool(g.get("dropin", false)): why = "STARTED"
	elif humans >= room: why = "FULL"
	elif not same: why = "UPDATE"
	var join := _button("JOIN" if why == "" else why, "Primary", func(): session.join_listing(g), Vector2(96, 38), 15)
	join.disabled = why != ""
	if not same: join.tooltip_text = "Both of you need the same version of the game."
	h.add_child(join)
	row.gui_input.connect(_row_input.bind(g, join))
	return row

func _row_input(e: InputEvent, g: Dictionary, join: Button) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).double_click and not join.disabled: session.join_listing(g)

func _refresh_pressed() -> void:
	net.announce()
	_refresh_games()
	note("The list updates by itself as games open and close.")

func _toggle_address() -> void:
	_address_row.visible = not _address_row.visible
	if _address_row.visible: (_address_row.get_child(0) as LineEdit).grab_focus()

func _say_lobby(t: String) -> void:
	if not net.online:
		note("The lobby is offline: the chat will work once it reconnects.")
		return
	net.say(t)
	_add_lobby(net.player_name, t, true, false)

func _refresh_online() -> void:
	if not is_instance_valid(_online): return
	for c in _online.get_children(): c.queue_free()
	var everyone: Array = [[net.player_name + "  (you)", net.state, true]]
	var ids: Array = net.players.keys()
	ids.sort_custom(func(a, b): return str(net.players[a].get("n", "")) < str(net.players[b].get("n", "")))
	for who in ids: everyone.append([str(net.players[who].get("n", "?")), str(net.players[who].get("s", "menu")), false])
	_online_count.text = "%d" % everyone.size() if net.online else "OFFLINE"
	for p: Array in everyone:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 10)
		var st: Array = STATE_TEXT.get(p[1], STATE_TEXT.menu)
		r.add_child(_dot_panel(st[1], 8))
		var n := _text(p[0], 15, ACCENT_HI.lightened(.2) if p[2] else BONE, 600 if p[2] else 400)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		n.clip_text = true
		r.add_child(n)
		r.add_child(_text(st[0], 12, FAINT))
		var holder := MarginContainer.new()
		holder.add_theme_constant_override("margin_top", 5)
		holder.add_theme_constant_override("margin_bottom", 5)
		holder.add_child(r)
		_online.add_child(holder)
	if not net.online:
		_online.add_child(_text("Can't reach the lobby. LAN and VPN games still work through Join by address.", 13, FAINT))
		(_online.get_child(-1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

# ---------------------------------------------------------------- 0.89: the party and friends

func _social_changed() -> void:
	if not visible: return
	if view == "browse":
		_refresh_party()
		_refresh_friends()
	elif view == "room":
		_refresh_invites()

func _person_row(p: Dictionary, buttons: Array, sub := "") -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", box(Color(1, 1, 1, .03), Color(0, 0, 0, 0), 0, 4, 8, 6))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var look: Dictionary = p.get("look", {}) if p.get("look", {}) is Dictionary else {}
	var ring := K.frame_colour(str(look.get("frame", "rust")))
	var pic := K.Portrait.new()
	pic.custom_minimum_size = Vector2(34, 34)
	pic.ring_width = 2.0
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.set_player(Account.picture(int(p.get("id", 0)), int(p.get("picture", 0))), ring, str(p.get("name", "?")))
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	v.add_child(top)
	var n := _text(str(p.get("name", "?")), 15, BONE, 600)
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.clip_text = true
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(n)
	if int(p.get("level", 0)) > 0: top.add_child(_text("%d" % int(p.level), 12, ring.lightened(.3), 700, true, 1))
	var online := bool(p.get("online", false))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	v.add_child(line)
	line.add_child(_dot_panel(GOOD if online else Color(.35, .35, .38), 7))
	var what := sub
	if what == "":
		what = str(PRESENCE.get(str(p.get("state", "offline")) if online else "offline", "Online"))
		if online and str(p.get("detail", "")) != "": what += "  •  " + str(p.detail)
	line.add_child(_text(what, 12, FAINT))
	for b: Button in buttons: h.add_child(b)
	return row

func _refresh_party() -> void:
	if not is_instance_valid(_party_box): return
	while _party_box.get_child_count() > 1:
		var c := _party_box.get_child(1)
		_party_box.remove_child(c)
		c.queue_free()
	var party = Account.party()
	if not party is Dictionary:
		_party_box.add_child(_person_row({"id": Account.account_id(), "name": Account.display_name(), "level": Account.level(),
			"picture": Account.picture_ver(), "look": Account.look(), "online": true, "state": "menu"}, []))
		return
	var leader := int(party.get("leader", 0))
	for m: Dictionary in party.get("members", []):
		var btns: Array = []
		var id := int(m.get("id", 0))
		if Account.party_leader() and id != Account.account_id():
			btns.append(_button("LEAD", "Ghost", func(): Account.party_lead(id), Vector2(0, 30), 12))
			btns.append(_button("×", "Ghost", func(): Account.party_kick(id), Vector2(30, 30), 14))
		var row := _person_row(m, btns, "Leader" if id == leader else "")
		_party_box.add_child(row)
	var leave := _button("LEAVE PARTY", "Ghost", func(): Account.party_leave(), Vector2(0, 30), 12)
	leave.size_flags_horizontal = Control.SIZE_SHRINK_END
	_party_box.add_child(leave)

func _refresh_friends() -> void:
	if not is_instance_valid(_friends_box): return
	for k: String in _friend_tabs: (_friend_tabs[k] as Button).button_pressed = k == _friends_tab
	var req: Array = Account.social.get("requests", [])
	if _friend_tabs.has("requests"): (_friend_tabs.requests as Button).text = "REQUESTS" + ("  %d" % req.size() if not req.is_empty() else "")
	for c in _friends_box.get_children():
		_friends_box.remove_child(c)
		c.queue_free()
	var list: Array = Account.social.get(_friends_tab, [])
	if list.is_empty():
		var e := _text({"friends": "No friends yet. Add one by their username.", "recent": "Players you play with show here.",
			"requests": "No requests."}[_friends_tab], 13, FAINT)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_friends_box.add_child(e)
		return
	var in_party: bool = Account.in_party()
	for p: Dictionary in list:
		var id := int(p.get("id", 0))
		var btns: Array = []
		match _friends_tab:
			"requests":
				btns.append(_button("ACCEPT", "Ready", func(): Account.friend_accept(id), Vector2(0, 30), 12))
				btns.append(_button("×", "Ghost", func(): Account.friend_remove(id), Vector2(30, 30), 14))
			"recent":
				if not bool(p.get("friend", false)):
					var add_b := _button("ADD", "", func():
						var e: String = await Account.friend_add(id)
						note(e if e != "" else "Friend request sent."), Vector2(0, 30), 12)
					btns.append(add_b)
			_:
				var online := bool(p.get("online", false))
				var room := str(p.get("room", ""))
				if online and room != "" and session.peer == null:
					btns.append(_button("JOIN", "Primary", func(): session.join_code(room), Vector2(0, 30), 12))
				if online:
					var b := _button("INVITE", "", func():
						var e: String = await Account.party_invite(id)
						note(e if e != "" else "Invited %s to your party." % str(p.get("name", ""))), Vector2(0, 30), 12)
					var mates: Array = []
					if in_party:
						for m: Dictionary in Account.party().get("members", []): mates.append(int(m.get("id", 0)))
					b.disabled = id in mates
					btns.append(b)
		_friends_box.add_child(_person_row(p, btns))

# ---------------------------------------------------------------- the mode cards

func _open_modes() -> void:
	if session.peer != null: return
	_picking = true
	show_view()

func _close_modes() -> void:
	_picking = false
	show_view()

func _build_modes() -> void:
	_room_sub.text = "HOST A GAME"
	_room_title.text = "Choose a game"
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 22)
	_body.add_child(row)
	for n in MODES_ORDER.size():
		var card := ModeCard.new()
		card.ui = self
		card.kind = MODES_ORDER[n]
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_child(card)
		card.modulate.a = 0.0
		card.create_tween().tween_property(card, "modulate:a", 1.0, .35).set_delay(.07 * n)
	_footer_left.add_child(_button("‹  BACK", "", _close_modes, Vector2(120, 46), 15))

func _host(kind: String) -> void:
	session.set_kind(kind)
	_picking = false
	session.host_public()

## A game's card: its picture from edge to edge, slowly closer under the pointer, its name large over the dark foot of it.
class ModeCard extends Control:
	var ui
	var kind := "survive"
	var over := 0.0
	var _hot := false
	var _t := randf() * 20.0
	var _tex: Texture2D
	func _ready() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		focus_mode = Control.FOCUS_ALL
		_tex = ui.art(kind)
		mouse_entered.connect(func():
			_hot = true
			ui._show_art(kind, .42))
		mouse_exited.connect(func(): _hot = false)
	func _gui_input(e: InputEvent) -> void:
		var click: bool = e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not e.pressed and Rect2(Vector2.ZERO, size).has_point(e.position)
		if click or e.is_action_pressed("ui_accept"):
			accept_event()
			ui._host(kind)
	func _process(delta: float) -> void:
		_t += delta
		over = move_toward(over, 1.0 if _hot or has_focus() else 0.0, delta * 5.0)
		queue_redraw()
	func _draw() -> void:
		var c: Color = ui.CARD_TINT[kind]
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(.02, .02, .025))
		if _tex != null:
			# Covered, a little closer under the pointer, drifting.
			var ts := _tex.get_size()
			var k := maxf(size.x / ts.x, size.y / ts.y) * (1.06 + .05 * smoothstep(0.0, 1.0, over))
			var ds := ts * k
			var off := (size - ds) * .5 + Vector2(sin(_t * .23), cos(_t * .19)) * 8.0
			draw_texture_rect(_tex, Rect2(off, ds), false, Color(1, 1, 1).lerp(Color(.84, .84, .88), 1.0 - over))
		var foot := PackedVector2Array([Vector2(0, size.y * .38), Vector2(size.x, size.y * .38), Vector2(size.x, size.y), Vector2(0, size.y)])
		draw_polygon(foot, PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(.01, .01, .012, .96), Color(.01, .01, .012, .96)]))
		draw_rect(Rect2(0, size.y - 6, size.x, 6), Color(c, .55 + .45 * over))
		draw_rect(r, Color(c, .25 + .75 * over), false, 1.0 + 2.0 * over)
		var serif := SleepType.serif()
		var words: Array = str(ui.CARD_TITLES[kind]).split(" ")
		# The name in as many lines as it needs, the last over the facts.
		var size_px := int(clampf(size.x * .155, 34, 66))
		var lines: Array = []
		var line := ""
		for w: String in words:
			var t := (line + " " + w).strip_edges()
			if serif.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > size.x - 56 and line != "":
				lines.append(line)
				line = w
			else: line = t
		lines.append(line)
		var facts: Array = ui.CARD_LINES[kind]
		var y: float = size.y - 92.0 - facts.size() * 24.0 - (lines.size() - 1) * size_px * .98 - 10.0 * over
		for l: String in lines:
			draw_string_outline(serif, Vector2(28, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 8, Color(0, 0, 0, .5))
			draw_string(serif, Vector2(28, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(.97, .95, .9))
			y += size_px * .98
		y -= size_px * .98
		draw_rect(Rect2(28, y + 16, 46 + 60 * over, 3), c)
		y += 46
		for f: String in facts:
			draw_string(SleepType.text(500), Vector2(28, y), f, HORIZONTAL_ALIGNMENT_LEFT, size.x - 56, 17, Color(.92, .9, .84, .86))
			y += 24
		draw_string(SleepType.street(4), Vector2(28, size.y - 26), "HOST", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(c.lightened(.2), .55 + .45 * over))

# ---------------------------------------------------------------- room

func _build_room() -> void:
	_room_kind = session.kind
	_sides.clear()
	_squad = null
	_rules_box = null
	var cols := HBoxContainer.new()
	cols.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cols.add_theme_constant_override("separation", 18)
	_body.add_child(cols)
	if session.kind == "pvp":
		var sides := VBoxContainer.new()
		sides.add_theme_constant_override("separation", 12)
		sides.custom_minimum_size.x = 260
		cols.add_child(sides)
		_build_sides(sides)
	# 0.89: the squad room in 3D, the room's own tools under it.
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 10)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.55
	cols.add_child(mid)
	var frame := PanelContainer.new()
	var fst := box(Color(0, 0, 0, 1), Color(1, 1, 1, .08), 1, 6, 0, 0)
	frame.add_theme_stylebox_override("panel", fst)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	mid.add_child(frame)
	_stage = SquadRoom.new()
	_stage.can_kick = session.multiplayer.is_server()
	_stage.kick_pressed.connect(func(id: int): session.kick(id))
	frame.add_child(_stage)
	# Under the room: the host's tools and the game mode (PvP: the match's settings, in two columns).
	if session.kind != "pvp": _build_squad(mid)
	else: mid.add_child(_build_rules())
	# The room's code and who may find it, friends to invite, the chat.
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.custom_minimum_size.x = 330 if session.kind == "pvp" else 420
	cols.add_child(right)
	var code: Array = _panel("ROOM CODE")
	right.add_child(code[0])
	_code_box = code[1]
	_invite_list = null
	if Account.signed():
		var inv := _button("INVITE FRIENDS", "Ghost", _open_invites, Vector2(0, 28), 12)
		inv.size_flags_horizontal = Control.SIZE_SHRINK_END
		(code[3] as HBoxContainer).add_child(inv)
		Account.refresh_social()
	var chat: Array = _panel("CHAT", "ONLY THIS ROOM")
	(chat[0] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(chat[0])
	var parts: Array = _chat_box("Message the room…", func(t: String): session.send_party(t))
	_party_chat = parts[0]
	_party_input = parts[2]
	(chat[1] as VBoxContainer).add_child(parts[0])
	(chat[1] as VBoxContainer).add_child(parts[1])
	for entry: Array in session.party_log: _party_chat.append_text(_party_text(entry[0], entry[1]) + "\n")
	_footer_left.add_child(_button("‹  LEAVE", "", func(): session.leave_lobby(), Vector2(120, 46), 15))
	if session.multiplayer.is_server():
		# Another game without leaving the room.
		for k: String in MODES_ORDER:
			if k != session.kind: _footer_left.add_child(_button(str(CARD_TITLES[k]), "Ghost", func(): _change_kind(k), Vector2(0, 46), 14))
		_start = _button("START", "Primary", func(): session.start_game(), Vector2(300, 60), 24)
		_footer_right.add_child(_start)
	else:
		_ready = _button("READY UP", "Primary", func(): session.toggle_ready(), Vector2(240, 54), 20)
		_footer_right.add_child(_ready)
	_refresh_code()
	_refresh_invites()

func _change_kind(k: String) -> void:
	session.set_kind(k)
	show_view()

func _build_squad(parent: VBoxContainer) -> void:
	# (0.89: the squad stands in the 3D room above; here only the host's tools and the game mode.)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", box(Color(.028, .027, .032, .9), Color(1, 1, 1, .065), 1, 4, 14, 10))
	parent.add_child(bar)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	bar.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	_squad_count = _text("", 14, DIM, 700, true, 2)
	_squad_count.custom_minimum_size.x = 70
	_squad_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_squad_count)
	if session.multiplayer.is_server():
		row.add_child(_text("SQUAD AI", 11, FAINT, 700, true, 2))
		for spec in [["+ ADD", func(): session.add_bot()], ["FILL", func(): session.fill_bots()], ["− REMOVE", func(): session.remove_bot()]]:
			row.add_child(_button(spec[0], "", spec[1], Vector2(0, 34), 13))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	row.add_child(_text("MODE", 11, FAINT, 700, true, 2))
	_mode_buttons.clear()
	_kind_buttons.clear()
	for key: String in ["easy", "normal", "hard"]:
		var b := _button(str(session.MODES[key].label), "", func(): session.set_mode(key), Vector2(92, 34), 13)
		b.disabled = not session.multiplayer.is_server()
		row.add_child(b)
		_mode_buttons[key] = b
	_mode_about = _text("", 12, DIM)
	_mode_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_mode_about)

## PvP: the two sides, a column each.
func _build_sides(cols: BoxContainer) -> void:
	_mode_buttons.clear()
	for side in 2:
		var c: Color = session.SIDE_COLOURS[side]
		var p := PanelContainer.new()
		var st := box(Color(.028, .027, .032, .9).lerp(c, .05), Color(c, .35), 1, 4, 14, 12)
		st.border_width_top = 4
		st.border_color = Color(c, .8)
		p.add_theme_stylebox_override("panel", st)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cols.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 5)
		p.add_child(v)
		var head := HBoxContainer.new()
		v.add_child(head)
		var t := _text(str(session.SIDE_NAMES[side]), 26, c.lightened(.35), 700, true, 4)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(t)
		var count := _text("", 18, DIM, 600, true, 1)
		head.add_child(count)
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 3)
		v.add_child(_scroll(list))
		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 6)
		v.add_child(foot)
		var specs: Array = [["JOIN", func(): session.pick_side(side)]]
		if session.multiplayer.is_server():
			specs += [["+ AI", func(): session.add_bot(side)], ["FILL", func(): _fill_side(side)], ["− AI", func(): _drop_ai(side)]]
		for spec: Array in specs:
			var b := _flat(_button(spec[0], "", spec[1], Vector2(0, 30), 13), 6, 4, true)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			foot.add_child(b)
		_sides.append([list, count])

func _fill_side(side: int) -> void:
	while session.side_count(side) < int(session.rules.size) and session.add_bot(side): pass

func _drop_ai(side: int) -> void:
	for id: int in session.team.keys():
		if session.is_bot(id) and session.side_of(id) == side:
			session.team.erase(id)
			session.roster.rpc(session.team)
			session.draw_roster()
			return

## PvP: the host's settings; everyone sees them (under the squad room, two columns).
func _build_rules() -> Control:
	var panel: Array = _panel("SETTINGS", "" if session.multiplayer.is_server() else "THE HOST SETS THEM")
	(panel[0] as PanelContainer).add_theme_stylebox_override("panel", box(Color(.028, .027, .032, .9), Color(1, 1, 1, .065), 1, 4, 16, 10))
	(panel[1] as VBoxContainer).add_theme_constant_override("separation", 6)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 2)
	_rules_box = grid
	(panel[1] as VBoxContainer).add_child(grid)
	for k: String in session.RULES:
		var row := HBoxContainer.new()
		row.set_meta("k", k)
		row.add_theme_constant_override("separation", 4)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rules_box.add_child(row)
		row.custom_minimum_size.y = 28
		var l := _text(str(session.RULES[k][0]), 14, DIM, 500)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
		row.add_child(l)
		row.add_child(_step_button("‹", func(): _step_rule(k, -1)))
		var val := _text("", 15, ACCENT_HI, 600)
		val.custom_minimum_size.x = 92
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(val)
		row.add_child(_step_button("›", func(): _step_rule(k, 1)))
		for b in [row.get_child(1), row.get_child(3)]: (b as Control).visible = session.multiplayer.is_server()
	return panel[0]

func _step_button(words: String, call: Callable) -> Button:
	return _flat(_button(words, "Ghost", call, Vector2(26, 24), 15), 4, 0)

## A button's every state given small margins (a Button is as tall as its biggest state's box, the theme's disabled
## and focus ones included: without this a row of small buttons stands 45 px tall).
func _flat(b: Button, mx := 4, my := 0, framed := false) -> Button:
	var edge := Color(1, 1, 1, .14) if framed else Color(0, 0, 0, 0)
	var w := 1 if framed else 0
	b.add_theme_stylebox_override("normal", box(Color(1, 1, 1, .05) if framed else Color(0, 0, 0, 0), edge, w, 3, mx, my))
	b.add_theme_stylebox_override("hover", box(Color(1, 1, 1, .1) if framed else Color(1, 1, 1, .07), ACCENT if framed else edge, w, 3, mx, my))
	b.add_theme_stylebox_override("pressed", box(ACCENT.darkened(.35) if framed else Color(1, 1, 1, .12), ACCENT if framed else edge, w, 3, mx, my))
	b.add_theme_stylebox_override("hover_pressed", box(ACCENT.darkened(.3) if framed else Color(1, 1, 1, .12), ACCENT if framed else edge, w, 3, mx, my))
	b.add_theme_stylebox_override("disabled", box(Color(1, 1, 1, .02), Color(1, 1, 1, .05) if framed else edge, w, 3, mx, my))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), Color(1, 1, 1, .3), 1, 3, mx, my))
	return b

func _step_rule(k: String, step: int) -> void:
	var list: Array = session.RULES[k][1]
	session.set_rule(k, int(list[clampi(list.find(int(session.rules[k])) + step, 0, list.size() - 1)]))

func _refresh_sides() -> void:
	for side in 2:
		var list: VBoxContainer = _sides[side][0]
		for c in list.get_children(): c.queue_free()
		var ids: Array = session.team.keys().filter(func(i): return session.side_of(i) == side)
		ids.sort_custom(func(a, b): return (a > 0 and b < 0) or ((a > 0) == (b > 0) and absi(a) < absi(b)))
		(_sides[side][1] as Label).text = "%d / %d" % [ids.size(), int(session.rules.size)]
		for id: int in ids: list.add_child(_side_row(id, side))
		for n in maxi(0, int(session.rules.size) - ids.size()):
			var open := _text("OPEN", 13, Color(1, 1, 1, .2), 700, true, 2)
			open.custom_minimum_size.y = 30
			open.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			list.add_child(open)
	if _rules_box != null:
		for row in _rules_box.get_children():
			var k := str(row.get_meta("k"))
			(row.get_child(2) as Label).text = session.rule_text(k, int(session.rules[k]))

func _side_row(id: int, side: int) -> Control:
	var p: Dictionary = session.team[id]
	var row := PanelContainer.new()
	var ready: bool = bool(p.get("ready", false))
	var st := box(Color(1, 1, 1, .05), Color(0, 0, 0, 0), 0, 3, 10, 4)
	st.border_width_left = 4
	st.border_color = GOOD if ready else Color(.45, .45, .48)
	row.add_theme_stylebox_override("panel", st)
	row.custom_minimum_size.y = 28
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	row.add_child(h)
	var n := _text(session.display_name(id), 16, BONE if not session.is_bot(id) else DIM, 600)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	h.add_child(n)
	if int(p.get("rank", 0)) > 0: h.add_child(_text(str(int(p.rank)), 14, ACCENT_HI, 600, true))
	if session.title_of(id) != "": h.add_child(_text(session.title_of(id).to_upper(), 11, Color(ACCENT_HI, .8), 600, true, 2))
	if id == session.local_id(): h.add_child(_chip("YOU", ACCENT_HI))
	if id == 1: h.add_child(_chip("HOST", WARN))
	elif not session.is_bot(id) and ready: h.add_child(_chip("READY", GOOD, true))
	if session.multiplayer.is_server():
		var swap := _flat(_button("⇄", "Ghost", func(): session.pick_side(1 - side, id), Vector2(28, 22), 14), 4, 0)
		swap.tooltip_text = "To the other side"
		h.add_child(swap)
	return row

func _party_text(who: String, text: String) -> String:
	if who == "": return _stamp() + "[i][color=#8b8b90]%s[/color][/i]" % escape(text)
	var mine: bool = who == session.display_name(session.local_id())
	return _stamp() + "[b][color=%s]%s[/color][/b]  %s" % ["#e05050" if mine else "#e8c9a0", escape(who), escape(text)]

func add_party_line(who: String, text: String) -> void:
	if is_instance_valid(_party_chat) and view == "room": _party_chat.append_text(_party_text(who, text) + "\n")

func refresh_room() -> void:
	if view != "room" or session.peer == null: return
	if _room_kind != session.kind:
		show_view()
		return
	var host_name: String = session.display_name(1) if session.team.has(1) else "…"
	_room_title.text = str(CARD_TITLES[session.kind])
	if session.kind == "pvp":
		_room_sub.text = "%s  •  %s  •  HOSTED BY %s" % [session.rule_text("size", int(session.rules.size)).to_upper(), session.rule_text("score", int(session.rules.score)).to_upper(), host_name.to_upper()]
		if _sides.size() == 2: _refresh_sides()
	else:
		_room_sub.text = "%s  •  HOSTED BY %s" % [str(session.MODES[session.mode].label), host_name.to_upper()]
		for key: String in _mode_buttons:
			var b: Button = _mode_buttons[key]
			if is_instance_valid(b): b.theme_type_variation = "Primary" if key == session.mode else ""
		if is_instance_valid(_mode_about):
			_mode_about.text = str(session.MODES[session.mode].about) + ("" if session.multiplayer.is_server() else "  (the host picks)")
		if is_instance_valid(_squad_count): _squad_count.text = "%d / 5" % session.team.size()
	_refresh_stage()
	_refresh_code()
	var waiting: int = session.waiting_count()
	if is_instance_valid(_start):
		_start.disabled = waiting > 0
		_start.text = "START" if waiting == 0 else "WAITING FOR %d" % waiting
	if is_instance_valid(_ready):
		var on: bool = session.team.has(session.local_id()) and bool(session.team[session.local_id()].get("ready", false))
		_ready.theme_type_variation = "Ready" if on else "Primary"
		_ready.text = "READY  ✓" if on else "READY UP"

## The squad room in 3D: this player in the middle, the rest out from them by their places (PvP: this player's side).
const ROOM_WEAPONS := {"mission": ["glock17"], "survive": ["ar15", "pump12", "glock17", "ar15", "bolt338"], "pvp": ["ar15", "pump12", "ar15", "bolt338"]}
func _refresh_stage() -> void:
	if not is_instance_valid(_stage): return
	var me: int = session.local_id()
	var ids: Array = session.team.keys()
	var my_side: int = session.side_of(me)
	if session.kind == "pvp": ids = ids.filter(func(i): return session.side_of(i) == my_side)
	ids.sort_custom(func(a, b):
		if a == me or b == me: return a == me
		var ba: bool = session.is_bot(a)
		if ba != session.is_bot(b): return not ba
		return int(session.team[a].slot) < int(session.team[b].slot))
	var count: int = int(session.rules.size) if session.kind == "pvp" else 5
	# As many stand as the room has width for (up to six); the rest of the list is its "+N MORE".
	_stage.set_count(mini(count, SquadRoom.MAX_SHOWN))
	_stage.side_colour = Color(session.SIDE_COLOURS[my_side], 1.0) if session.kind == "pvp" else Color(0, 0, 0, 0)
	var guns: Array = ROOM_WEAPONS[session.kind]
	if session.kind == "mission" and session.mode == "easy": guns = ["ar15"]
	var members: Array = []
	for id: int in ids:
		var p: Dictionary = session.team[id]
		var slot := int(p.slot)
		var bot: bool = session.is_bot(id)
		members.append({"key": id, "name": session.NAMES[slot % 5] if bot else session.display_name(id),
			"look": {"character": slot % 5, "outfit": str(p.get("outfit", "default")), "hair": str(p.get("hair", "default")),
				"hair_color": int(p.get("hair_color", 0)), "head": str(p.get("head", "")), "face": str(p.get("face", ""))},
			"level": int(p.get("rank", 0)), "ready": bool(p.get("ready", false)), "host": id == 1, "you": id == me, "bot": bot,
			"title": session.title_of(id),
			"acc": int(p.get("acc", 0)), "pic": int(p.get("pic", 0)), "frame": str(p.get("frame", "rust")),
			"weapon": str(guns[slot % guns.size()])})
	_stage.sync(members)

## The code friends type to come in (and the host's choice of who may find the room).
func _refresh_code() -> void:
	if not is_instance_valid(_code_box): return
	while _code_box.get_child_count() > 1:
		var c := _code_box.get_child(1)
		_code_box.remove_child(c)
		c.queue_free()
	var host: bool = session.multiplayer.is_server()
	var code: String = session.room_code if host else session.joined_code
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_code_box.add_child(row)
	if code == "":
		var why := "Waiting for the Sleep server…" if Account.signed() else "Sign in to give the room a code."
		row.add_child(_text(why, 14, FAINT))
	else:
		var shown := code.substr(0, 3) + "-" + code.substr(3)
		var l := Label.new()
		l.text = shown
		l.add_theme_font_override("font", SleepType.mono())
		l.add_theme_font_size_override("font_size", 40)
		l.add_theme_color_override("font_color", ACCENT_HI)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(_button("COPY", "", func():
			DisplayServer.clipboard_set(code)
			note("Room code %s copied." % shown), Vector2(84, 40), 14))
	if host:
		var priv := HBoxContainer.new()
		priv.add_theme_constant_override("separation", 4)
		_code_box.add_child(priv)
		for spec: Array in [["public", "Public"], ["friends", "Friends"], ["invite", "Invite only"]]:
			var b := _button(spec[1], "Primary" if session.room_privacy == spec[0] else "", func(): session.set_privacy(spec[0]), Vector2(0, 32), 12)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			priv.add_child(b)

var _invite_modal: Control
func _open_invites() -> void:
	if is_instance_valid(_invite_modal): return
	_invite_modal = Control.new()
	_invite_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_invite_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_invite_modal)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, .6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed: _close_invites())
	_invite_modal.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_invite_modal.add_child(centre)
	var panel: Array = _panel("INVITE FRIENDS", "ONLINE NOW")
	var p: PanelContainer = panel[0]
	p.add_theme_stylebox_override("panel", box(Color(.03, .029, .034, .98), Color(1, 1, 1, .1), 1, 6, 22, 18))
	p.custom_minimum_size = Vector2(520, 420)
	centre.add_child(p)
	_invite_list = VBoxContainer.new()
	_invite_list.add_theme_constant_override("separation", 4)
	(panel[1] as VBoxContainer).add_child(_scroll(_invite_list))
	var close := _button("CLOSE", "", _close_invites, Vector2(120, 40), 14)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	(panel[1] as VBoxContainer).add_child(close)
	_invite_modal.modulate.a = 0.0
	create_tween().tween_property(_invite_modal, "modulate:a", 1.0, .15)
	Account.refresh_social()
	_refresh_invites()

func _close_invites() -> void:
	if is_instance_valid(_invite_modal): _invite_modal.queue_free()
	_invite_modal = null
	_invite_list = null

## Friends who are online, each with Invite (the room's code goes to them).
func _refresh_invites() -> void:
	if not is_instance_valid(_invite_list): return
	for c in _invite_list.get_children():
		_invite_list.remove_child(c)
		c.queue_free()
	var code: String = session.room_code if session.multiplayer.is_server() else session.joined_code
	var shown := 0
	var here: Array = []
	for id: int in session.team: here.append(int(session.team[id].get("acc", 0)))
	for p: Dictionary in Account.social.get("friends", []):
		if not bool(p.get("online", false)): continue
		var fid := int(p.get("id", 0))
		var b := _button("INVITE", "", func():
			var e: String = await Account.invite_to_room(fid, code)
			note(e if e != "" else "Invited %s." % str(p.get("name", ""))), Vector2(0, 30), 12)
		b.disabled = code == "" or fid in here
		_invite_list.add_child(_person_row(p, [b]))
		shown += 1
	if shown == 0: _invite_list.add_child(_text("No friends online right now.", 13, FAINT))

# ---------------------------------------------------------------- keys

func _unhandled_input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if is_instance_valid(_invite_modal): _close_invites()
		elif view == "modes": _close_modes()
		else: session.leave_lobby()
