extends Control
## 0.89: signing in, over the menu street, before the home menu. Two tabs (Sign in, Create account), a password of at
## least 6 characters and nothing else asked of it, "Keep me signed in", the server's state, and Play offline (a guest
## profile on this computer: LAN games and the offline career). interior.gd shows it while Account.ready_to_play() is
## false and goes home when `done` fires.

signal done

const K := preload("res://scripts/account/ui_kit.gd")

var mobile := false
var _tab := "in"
var _card: PanelContainer
var _form: VBoxContainer
var _tabs := {}
var _user: LineEdit
var _name: LineEdit
var _pass: LineEdit
var _pass2: LineEdit
var _keep: CheckBox
var _error: Label
var _go: Button
var _dot: Panel
var _server: Label
var _busy := false

func _ready() -> void:
	name = "LoginUI"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = K.theme()
	add_child(K.shade(.55, .9))
	add_child(K.shade(.0, .55, true))
	# The title, where the home menu has it.
	var left := VBoxContainer.new()
	left.anchor_left = .075
	left.anchor_top = .2
	left.anchor_right = .075
	left.anchor_bottom = .2
	left.grow_horizontal = Control.GROW_DIRECTION_END
	left.grow_vertical = Control.GROW_DIRECTION_END
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not mobile:
		SleepMenu.title_block(left, Color(.91, .92, .86))
		add_child(left)
	# The card.
	_card = PanelContainer.new()
	var st := K.box(Color(.022, .02, .024, .93), Color(1, 1, 1, .08), 1, 6, 36, 30)
	st.border_width_top = 3
	st.border_color = Color(K.ACCENT, .9)
	st.shadow_color = Color(0, 0, 0, .65)
	st.shadow_size = 40
	_card.add_theme_stylebox_override("panel", st)
	_card.custom_minimum_size = Vector2(500 if not mobile else 620, 0)
	if mobile:
		_card.set_anchors_preset(Control.PRESET_CENTER)
	else:
		_card.anchor_left = .62
		_card.anchor_right = .62
		_card.anchor_top = .5
		_card.anchor_bottom = .5
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_card.add_child(col)
	col.add_child(K.text("ACCOUNT", 13, K.ACCENT_HI, 700, true, 3))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	col.add_child(tabs)
	for spec: Array in [["in", "Sign in"], ["new", "Create account"]]:
		var b := K.button(spec[1], "Tab", func(): _set_tab(spec[0]), Vector2(0, 46), 19)
		b.toggle_mode = true
		tabs.add_child(b)
		_tabs[spec[0]] = b
	var rule := ColorRect.new()
	rule.color = Color(1, 1, 1, .07)
	rule.custom_minimum_size.y = 1
	col.add_child(rule)
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 10)
	col.add_child(_form)
	_error = K.text("", 15, K.BAD.lightened(.25), 500)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.custom_minimum_size.x = 420
	_error.visible = false
	col.add_child(_error)
	_go = K.button("", "Primary", _submit, Vector2(0, 60), 22)
	col.add_child(_go)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	col.add_child(foot)
	_dot = Panel.new()
	_dot.custom_minimum_size = Vector2(9, 9)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_dot)
	_server = K.text("", 13, K.FAINT, 600, true, 1)
	_server.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_server)
	foot.add_child(K.button("Play offline", "Ghost", _offline, Vector2(0, 34), 14))
	_set_tab("in")
	_card.modulate.a = 0.0
	_card.position.y += 18
	var tw := create_tween().set_parallel()
	tw.tween_property(_card, "modulate:a", 1.0, .35)
	tw.tween_property(_card, "position:y", _card.position.y - 18, .45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_server_state(Account.online, true)
	Account.connection.connect(func(on): _server_state(on, false))
	_check_server()

func _check_server() -> void:
	var r: Dictionary = await Account.get_api("/health", 8.0)
	if is_inside_tree(): _server_state(r.ok, false)

func _server_state(on: bool, unknown: bool) -> void:
	var c := K.FAINT if unknown else (K.GOOD if on else K.BAD)
	_dot.add_theme_stylebox_override("panel", K.box(c, Color(0, 0, 0, 0), 0, 9))
	_server.text = "CHECKING THE SLEEP SERVER…" if unknown else ("SLEEP SERVER ONLINE" if on else "CAN'T REACH THE SLEEP SERVER")

func _field(caption: String, placeholder: String, secret := false) -> LineEdit:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_form.add_child(box)
	box.add_child(K.text(caption, 12, K.FAINT, 700, true, 2))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.secret = secret
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.custom_minimum_size.y = 48
	e.text_submitted.connect(func(_t): _next_from(e))
	e.text_changed.connect(func(_t): _error.visible = false)
	row.add_child(e)
	if secret:
		var eye := K.button("Show", "Ghost", func(): pass, Vector2(70, 48), 13)
		eye.pressed.connect(func():
			e.secret = not e.secret
			eye.text = "SHOW" if e.secret else "HIDE")
		row.add_child(eye)
	return e

func _set_tab(t: String) -> void:
	_tab = t
	for k: String in _tabs: (_tabs[k] as Button).button_pressed = k == t
	for c in _form.get_children(): c.queue_free()
	_name = null
	_pass2 = null
	_error.visible = false
	_user = _field("Username", "3 to 16 letters or numbers")
	if Account.username != "" and t == "in": _user.text = Account.username
	if t == "new": _name = _field("Name in game", "What the squad sees (you can change it later)")
	_pass = _field("Password", "At least 6 characters", true)
	if t == "new": _pass2 = _field("Confirm password", "The same password again", true)
	_keep = CheckBox.new()
	_keep.text = "Keep me signed in"
	_keep.button_pressed = Account.remember
	_form.add_child(_keep)
	_go.text = "SIGN IN" if t == "in" else "CREATE ACCOUNT"
	(_pass if _user.text != "" else _user).grab_focus.call_deferred()

func _next_from(e: LineEdit) -> void:
	var order: Array = [_user, _name, _pass, _pass2].filter(func(x): return x != null)
	var i := order.find(e)
	if i >= 0 and i < order.size() - 1: (order[i + 1] as LineEdit).grab_focus()
	else: _submit()

func _say(t: String) -> void:
	_error.text = t
	_error.visible = t != ""
	if t != "":
		var tw := create_tween()
		var x := _card.position.x
		for k in 4: tw.tween_property(_card, "position:x", x + (6.0 if k % 2 == 0 else -6.0), .045)
		tw.tween_property(_card, "position:x", x, .045)

func _submit() -> void:
	if _busy: return
	var user := _user.text.strip_edges()
	var pw := _pass.text
	if user.length() < 3: return _say("Enter your username.")
	if pw.length() < Account.PW_MIN: return _say("The password needs at least 6 characters.")
	if _tab == "new" and _pass2 != null and _pass2.text != pw: return _say("The passwords don't match.")
	_busy = true
	_go.disabled = true
	_go.text = "SIGNING IN…" if _tab == "in" else "CREATING…"
	Account.remember = _keep.button_pressed
	var err := ""
	if _tab == "in": err = await Account.login(user, pw)
	else: err = await Account.register(user, pw, _name.text if _name != null else "")
	if not is_inside_tree(): return
	_busy = false
	_go.disabled = false
	_go.text = "SIGN IN" if _tab == "in" else "CREATE ACCOUNT"
	if err != "":
		_say(err)
		return
	_leave()

func _offline() -> void:
	Account.play_offline()
	_leave()

var _leaving := false
func _leave() -> void:
	if _leaving: return
	_leaving = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, .25)
	tw.tween_callback(func():
		done.emit()
		queue_free())

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
