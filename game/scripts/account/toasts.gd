extends CanvasLayer
## 0.89: news from the Sleep server that wants an answer, wherever the player is (menus, the room, a game): a card in
## the top-right corner with the friend's picture, what they want and a button (JOIN a room or a party, ACCEPT a
## friend). It goes by itself after a while; a newer one stacks under it. Made by the Account autoload, so it lives on
## through scene reloads. A room invite in the middle of a game says so instead of pulling the player out.

const K := preload("res://scripts/account/ui_kit.gd")
const STAY := 14.0
const MAX_CARDS := 3

var _stack: VBoxContainer

func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = K.theme()
	add_child(root)
	_stack = VBoxContainer.new()
	_stack.anchor_left = 1.0
	_stack.anchor_right = 1.0
	_stack.offset_left = -380
	_stack.offset_right = -24
	_stack.offset_top = 150
	_stack.add_theme_constant_override("separation", 10)
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_stack)
	Account.live_event.connect(_event)

func _event(e: Dictionary) -> void:
	var from: Dictionary = e.get("from", {}) if e.get("from") is Dictionary else {}
	var who := str(from.get("name", "A friend"))
	match str(e.get("t", "")):
		"room_invite":
			var room: Dictionary = e.get("room", {}) if e.get("room") is Dictionary else {}
			show_card(from, "%s invited you to their room" % who, "JOIN", func(): _join_room(room))
		"party_invite":
			var pid := str(e.get("party", ""))
			show_card(from, "%s invited you to their party" % who, "JOIN", func(): Account.party_join(pid))
		"friend_request":
			var fid := int(from.get("id", 0))
			show_card(from, "%s wants to be friends" % who, "ACCEPT", func(): Account.friend_accept(fid))
		"friend_added":
			show_card(from, "%s is now your friend" % who, "", Callable())

func _session():
	var scene := get_tree().current_scene
	return scene.get("coop") if scene != null else null

func _join_room(room: Dictionary) -> void:
	var s = _session()
	if s == null: return
	if s.active:
		s.note("Finish this game first.")
		return
	if s.peer != null: s.end_session()
	if s.get("main") != null: s.main._show_menu("multiplayer")
	s.join_room(room)

func show_card(from: Dictionary, line: String, act: String, call: Callable) -> void:
	while _stack.get_child_count() >= MAX_CARDS:
		var old := _stack.get_child(0)
		_stack.remove_child(old)
		old.queue_free()
	var card := PanelContainer.new()
	var st := K.box(Color(.03, .029, .034, .96), Color(1, 1, 1, .1), 1, 6, 14, 12)
	st.border_width_left = 3
	st.border_color = K.ACCENT_HI
	st.shadow_color = Color(0, 0, 0, .55)
	st.shadow_size = 16
	card.add_theme_stylebox_override("panel", st)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	var pic := K.Portrait.new()
	pic.custom_minimum_size = Vector2(44, 44)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var id := int(from.get("id", 0))
	pic.set_player(Account.picture(id, int(from.get("picture", 0))) if id > 0 else null, K.ACCENT_HI, str(from.get("name", "?")))
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var l := K.text(line, 15, K.BONE, 600)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	v.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	if act != "":
		row.add_child(K.button(act, "Primary", func():
			call.call()
			_close(card), Vector2(96, 32), 13))
	row.add_child(K.button("CLOSE", "Ghost", func(): _close(card), Vector2(0, 32), 12))
	_stack.add_child(card)
	card.modulate.a = 0.0
	var tw := card.create_tween()
	tw.tween_property(card, "modulate:a", 1.0, .2)
	get_tree().create_timer(STAY, true, false, true).timeout.connect(func(): if is_instance_valid(card): _close(card))

func _close(card: Control) -> void:
	if not is_instance_valid(card) or card.has_meta("closing"): return
	card.set_meta("closing", true)
	var tw := card.create_tween()
	tw.tween_property(card, "modulate:a", 0.0, .2)
	tw.tween_callback(card.queue_free)
