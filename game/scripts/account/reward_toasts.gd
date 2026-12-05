extends CanvasLayer
## 0.94: what a batch of rewards gave, small in the top-right corner wherever the player is (Rewards' child, so it lives
## through scene reloads): the coins as they come (one chip, "+N" counting up while it stays, the game's total under
## it), and a card for each achievement unlocked, level reached, item given on the level road and contract finished.
## Nothing stays: the chip goes 2.5 s after the last coin, a card after 4.5 s. The HUD stays almost empty.

const K := preload("res://scripts/account/ui_kit.gd")
const TIER := {"bronze": Color(.74, .47, .27), "silver": Color(.78, .79, .82), "gold": Color(1.0, .78, .3), "platinum": Color(.72, .9, .96)}
const CHIP_STAY := 2.5
const CARD_STAY := 4.5
const MAX_CARDS := 3

var _root: Control
var _chip: PanelContainer
var _chip_add: Label
var _chip_total: Label
var _chip_coins := 0
var _chip_t := 0.0
var _cards: VBoxContainer
var _col: VBoxContainer

func _ready() -> void:
	layer = 94
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = K.theme()
	add_child(_root)
	var col := VBoxContainer.new()
	col.anchor_left = 1.0
	col.anchor_right = 1.0
	col.offset_left = -330
	col.offset_right = -22
	col.offset_top = 20
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)
	_col = col
	_chip = PanelContainer.new()
	_chip.size_flags_horizontal = Control.SIZE_SHRINK_END
	_chip.add_theme_stylebox_override("panel", K.box(Color(.02, .019, .022, .72), Color(K.COIN, .35), 1, 4, 12, 6))
	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip.modulate.a = 0.0
	col.add_child(_chip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip.add_child(row)
	var icon := K.CoinIcon.new()
	icon.custom_minimum_size = Vector2(18, 18)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	_chip_add = K.mono("", 18, K.COIN)
	row.add_child(_chip_add)
	_chip_total = K.mono("", 12, Color(1, 1, 1, .45))
	_chip_total.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_chip_total)
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 8)
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_cards)

func _process(delta: float) -> void:
	# In a game the corner is empty; at the menus the player's card is there: below it.
	var main := get_tree().current_scene
	_col.offset_top = 20.0 if main == null or main.get("started") != false else 214.0
	if _chip_t > 0.0:
		_chip_t -= delta
		_chip.modulate.a = clampf(_chip_t / .4, 0.0, 1.0) if _chip_t < .4 else minf(1.0, _chip.modulate.a + delta * 8.0)
		if _chip_t <= 0.0: _chip_coins = 0

func show_result(d: Dictionary, level_was: int) -> void:
	var gained: Dictionary = d.get("gained", {}) if d.get("gained") is Dictionary else {}
	var c := int(gained.get("coins", 0))
	if c > 0:
		_chip_coins += c
		_chip_add.text = "+" + K._thousands(_chip_coins)
		_chip_total.text = K._thousands(Account.coins())
		_chip_t = CHIP_STAY
	for l: Dictionary in (d.get("lines", []) if d.get("lines") is Array else []):
		var coins := int(l.get("coins", 0))
		match str(l.get("kind", "")):
			"achievement":
				var a: Dictionary = Rewards.achievement(str(l.ref))
				card("ACHIEVEMENT", str(a.get("name", l.ref)), coins, TIER.get(str(a.get("tier", "bronze")), K.ACCENT_HI))
			"level": card("LEVEL %s" % str(l.ref), "", coins, K.ACCENT_HI)
			"item": card("LEVEL REWARD", str(Account.item(str(l.ref)).get("name", l.ref)), 0, K.ACCENT_HI)
			"contract":
				var text := str(l.ref)
				for cc: Dictionary in Rewards.contracts():
					if str(cc.get("id", "")) == str(l.ref): text = str(cc.get("text", text))
				card("CONTRACT", text, coins, K.GOOD)

func note_stopped() -> void:
	card("REWARDS OFF", "The debug menu was used in this game.", 0, K.FAINT)

## One card: a coloured edge, what it is, its name, what it paid.
func card(kind: String, words: String, coins: int, colour: Color) -> void:
	while _cards.get_child_count() >= MAX_CARDS:
		var old := _cards.get_child(0)
		_cards.remove_child(old)
		old.queue_free()
	var p := PanelContainer.new()
	var st := K.box(Color(.02, .019, .022, .84), Color(1, 1, 1, .07), 1, 4, 0, 0)
	st.border_width_left = 3
	st.border_color = Color(1, 1, 1, .07)
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	var bar := ColorRect.new()
	bar.color = colour
	bar.custom_minimum_size = Vector2(3, 0)
	row.add_child(bar)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	col.add_child(K.gap(6))
	col.add_child(K.text(kind, 11, colour.lightened(.15), 700, true, 2))
	if words != "":
		var l := K.text(words, 15, K.BONE, 600)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 200
		col.add_child(l)
	col.add_child(K.gap(6))
	if coins > 0:
		var c := K.coins(coins, 15)
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(c)
	row.add_child(K.gap(0))
	(row.get_child(row.get_child_count() - 1) as Control).custom_minimum_size.x = 8
	_cards.add_child(p)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, .2)
	tw.tween_interval(CARD_STAY)
	tw.tween_property(p, "modulate:a", 0.0, .5)
	tw.tween_callback(p.queue_free)
