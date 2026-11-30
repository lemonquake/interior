extends SceneTree
## 0.71 review captures of the debug window in a squad game (rendered):
##   godot --path game --script res://tests/debug_menu_views.gd -- [--out=<dir>]
var main
var out_dir := "res://../work/v71/debug_menu"

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func shot(label: String) -> void:
	await frames(12)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var path := ProjectSettings.globalize_path(out_dir).path_join(label + ".jpg")
	img.save_jpg(path, 0.9)
	print("DEBUG_VIEW ", path)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await frames(40)
	main.capturing = true
	var s = main.coop
	s.host()
	s.add_bot()
	s.add_bot()
	s.start_game()
	await frames(30)
	var m = s.mission
	s.harmless = true
	m.debug_command(1, "jump heavykey")
	for i in 900:
		if not s._catching and not s.board_open: break
		await process_frame
	await frames(90)
	var menu = main.get_node("DebugMenu")
	menu._remember("jump outermart")
	menu._remember("go lobby")
	menu._remember("jump heavykey")
	menu.log_line("> jump heavykey")
	menu.log_line("Stage 15: Heavy-arm down, the rear gate's key where he fell")
	menu.show_menu()
	for page: String in ["Missions", "Bosses", "Places", "Squad", "Stats"]:
		menu._show_page(page)
		await shot("menu_%s" % page.to_lower())
	menu._search.text = "heavy"
	menu._on_search("heavy")
	await shot("menu_find_heavy")
	menu._show_page("Bosses")
	m.debug_command(1, "boss heavy revive")
	menu._refresh()
	await shot("menu_bosses_revived")
	quit(0)
