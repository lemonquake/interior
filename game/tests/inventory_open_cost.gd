extends SceneTree
## 0.79: what opening the inventory costs, part by part, the first time and after (rendered):
##   godot --path game --script res://tests/inventory_open_cost.gd
var game
var session

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

func ms(t0: int) -> float: return (Time.get_ticks_usec() - t0) / 1000.0

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(30)
	session = game.coop
	session.host()
	session.add_bot()
	session.start_game()
	await frames(40)
	session.harmless = true
	session.mission.debug_command(1, "jump mart")
	for i in 900:
		await process_frame
		if not session._catching and (session._chapter_screen == null or not session._chapter_screen.visible): break
	await frames(90)
	var ui = game.inventory_ui
	for round in 3:
		var t0 := Time.get_ticks_usec()
		ui.open()
		var t_open := ms(t0)
		var worst := 0.0
		var worst_at := -1
		for i in 30:
			var f0 := Time.get_ticks_usec()
			await process_frame
			var f := ms(f0)
			if f > worst:
				worst = f
				worst_at = i
		print("INVCOST round %d: open() %.1f ms, worst frame after %.1f ms (frame %d)" % [round, t_open, worst, worst_at])
		var t1 := Time.get_ticks_usec()
		ui._show_page("weapons")
		var t_w := ms(t1)
		worst = 0.0
		for i in 20:
			var f0 := Time.get_ticks_usec()
			await process_frame
			worst = maxf(worst, ms(f0))
		print("INVCOST round %d: weapons page %.1f ms, worst frame after %.1f ms" % [round, t_w, worst])
		ui._show_page("gear")
		ui.close()
		await frames(30)
	# The parts of the first open, measured on a fresh doll.
	var fig_cls = load("res://scripts/coop/figure.gd")
	var t2 := Time.get_ticks_usec()
	var asset: String = fig_cls.asset_for("Alex", "default")
	var f = fig_cls.new()
	ui._doll_pivot.add_child(f)
	f.setup(asset, Vector3.ZERO, "", false)
	print("INVCOST a fresh doll's setup: %.1f ms" % ms(t2))
	t2 = Time.get_ticks_usec()
	f.apply_gear(game.inventory.worn_ids())
	print("INVCOST its gear: %.1f ms" % ms(t2))
	f.queue_free()
	session.end_session()
	quit(0)
