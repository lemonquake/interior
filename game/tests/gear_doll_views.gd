extends SceneTree
## 0.78: every piece of gear on the inventory's survivor, four whole outfits, each from the front, the three-quarter
## and the back, into one sheet (rendered; --out, default work/v79/ui/gear_doll.png).
##   godot --path game --resolution 1920x1080 --script res://tests/gear_doll_views.gd -- [--out=<abs png>]
const OUTFITS := [
	["helmet_tactical", "vest_plate", "pauldron_tactical", "pants_tactical", "boots_combat"],
	["helmet_riot", "armor_riot_chest", "pauldron_riot", "legguard_riot", "boots_rubber"],
	["hardhat", "jacket_field", "pauldron_scrap", "jeans_black", "boots_work"],
	["beanie", "jacket_leather", "pauldron_leather", "pants_cargo", "sneakers_high"],
]
const TURNS := [0.0, -.8, PI]

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

func run() -> void:
	var out := ProjectSettings.globalize_path("res://").path_join("../work/v79/ui/gear_doll.png")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(30)
	var session = game.coop
	session.host()
	session.start_game()
	await frames(60)
	session.harmless = true
	var inv = game.inventory
	var ui = game.inventory_ui
	ui.open()
	await frames(30)
	var tiles := []
	for outfit: Array in OUTFITS:
		inv.worn = {}
		for id: String in outfit:
			inv.worn[str(InteriorItems.GEAR[id].slot)] = {"u": 9000 + tiles.size(), "id": id, "r": 0, "m": {}}
		ui._refresh()
		await frames(10)
		for turn: float in TURNS:
			ui._doll_drag = true
			ui._doll_spin = turn
			ui._doll_turn = turn
			await frames(12)
			await RenderingServer.frame_post_draw
			var img: Image = ui._doll_vp.get_texture().get_image()
			tiles.append(img)
			img.save_png(out.get_base_dir().path_join("gear_doll_%d.png" % (tiles.size() - 1)))
	# The upper body of each view, at full size.
	var tw: int = tiles[0].get_width() / 2
	var th: int = tiles[0].get_height() * 9 / 20
	var sheet := Image.create(tw * TURNS.size() * 2, th * 2, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(.07, .065, .06))
	for i in tiles.size():
		var t: Image = tiles[i]
		t.convert(Image.FORMAT_RGBA8)
		t = t.get_region(Rect2i(t.get_width() / 4, t.get_height() / 20, tw, th))
		var col := (i / TURNS.size()) % 2 * TURNS.size() + i % TURNS.size()
		var row := (i / TURNS.size()) / 2
		sheet.blend_rect(t, Rect2i(Vector2i.ZERO, t.get_size()), Vector2i(col * tw, row * th))
	sheet.save_png(out)
	print("GEARDOLL SHEET ", out)
	quit(0)
