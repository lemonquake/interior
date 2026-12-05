extends Control
## 0.89: the player's card at the home screen's top right: picture in its frame, name, level and the bar to the next,
## coins. The whole card opens the Profile page. A guest's card says so and offers the sign-in instead.

const K := preload("res://scripts/account/ui_kit.gd")

var main
var _card: Button
var _portrait: SleepUIKit.Portrait
var _name: Label
var _sub: Label
var _level: SleepUIKit.LevelBadge
var _bar: ProgressBar
var _coins: HBoxContainer
var _dot: Panel

func _ready() -> void:
	name = "HomeCard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = K.theme()
	_card = Button.new()
	_card.anchor_left = 1.0
	_card.anchor_right = 1.0
	_card.offset_left = -404
	_card.offset_right = -30
	_card.offset_top = 26
	_card.offset_bottom = 26 + 104
	_card.focus_mode = Control.FOCUS_NONE
	_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st := K.box(Color(.02, .019, .022, .82), Color(1, 1, 1, .08), 1, 6, 14, 12)
	st.shadow_color = Color(0, 0, 0, .5)
	st.shadow_size = 20
	var hot := st.duplicate() as StyleBoxFlat
	hot.bg_color = Color(.04, .036, .038, .92)
	hot.border_color = Color(K.ACCENT_HI, .7)
	_card.add_theme_stylebox_override("normal", st)
	_card.add_theme_stylebox_override("hover", hot)
	_card.add_theme_stylebox_override("pressed", hot)
	_card.pressed.connect(_open)
	add_child(_card)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -16
	row.offset_top = 12
	row.offset_bottom = -12
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(row)
	_portrait = K.Portrait.new()
	_portrait.custom_minimum_size = Vector2(80, 80)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait.ring_width = 3.0
	_portrait.glow = .8
	row.add_child(_portrait)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	_name = K.serif("", 26)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.clip_text = true
	top.add_child(_name)
	_dot = Panel.new()
	_dot.custom_minimum_size = Vector2(8, 8)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_dot)
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 8)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(mid)
	_level = K.LevelBadge.new()
	_level.custom_minimum_size = Vector2(24, 24)
	mid.add_child(_level)
	_sub = K.text("", 12, Color(1, 1, 1, .55), 600, true, 2)
	_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mid.add_child(_sub)
	_coins = HBoxContainer.new()
	_coins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(_coins)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 4
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("background", K.box(Color(1, 1, 1, .1), Color(0, 0, 0, 0), 0, 2, 0, 0))
	col.add_child(_bar)
	Account.changed.connect(refresh)
	Account.connection.connect(func(_on): refresh())
	Account.picture_ready.connect(_picture_arrived)
	visibility_changed.connect(_shown)
	refresh()

func _picture_arrived(id: int) -> void:
	if id == Account.account_id(): refresh()

func _shown() -> void:
	if not visible: return
	refresh()
	_card.modulate.a = 0.0
	create_tween().tween_property(_card, "modulate:a", 1.0, .3)

func refresh() -> void:
	if _name == null: return
	var ring := K.frame_colour(str(Account.look().get("frame", "rust")))
	_portrait.set_player(Account.picture(Account.account_id(), Account.picture_ver()), ring, Account.display_name())
	_name.text = Account.display_name()
	_level.level = Account.level()
	_level.colour = ring.lightened(.1)
	_level.queue_redraw()
	for c in _coins.get_children():
		_coins.remove_child(c)
		c.queue_free()
	var signed := Account.signed()
	if signed:
		_sub.text = "Level %d" % Account.level()
		_coins.add_child(K.coins(Account.coins(), 16))
	else:
		_sub.text = "Playing offline  •  Sign in"
	_bar.max_value = maxi(Account.need(), 1)
	_bar.value = Account.xp()
	_bar.add_theme_stylebox_override("fill", K.box(ring.lightened(.15), Color(0, 0, 0, 0), 0, 2, 0, 0))
	var c := K.GOOD if signed and Account.online else (K.FAINT if not signed else K.WARN)
	_dot.add_theme_stylebox_override("panel", K.box(c, Color(0, 0, 0, 0), 0, 8))
	_dot.visible = signed

func _open() -> void:
	if main == null: return
	if Account.signed() or Account.guest: main.open_profile("overview")
