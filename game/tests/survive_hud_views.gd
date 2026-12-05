extends SceneTree
## Survive the Night (0.85): the mode's screen, pictured: daylight (the squad's votes, the vote button, a lesson, the
## station markers), build mode (the preview, the piece, its keys, what is wrong), the Materializer's page, the night's
## timer, the dawn.   godot --path game --script res://tests/survive_hud_views.gd -- --out=<dir> [--mobile-test]
var game
var session
var sv
var out := "user://survive_hud"

func _initialize() -> void: run.call_deferred()

func shot(label: String) -> void:
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .88)
	print("SURVIVE HUD ", label)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.host()
	session.set_kind("survive")
	for i in 2: session.add_bot()
	session.start_game()
	for i in 90: await physics_frame
	sv = session.mission
	var p: InteriorPlayer = game.player
	# Out on the deck, looking over the clearing.
	var ent: Vector3 = sv.cabin.global_transform * sv.cabin.entrance
	p.global_position = ent
	p.rotation.y = sv.cabin.global_rotation.y
	session.team[1].pos = ent
	await shot("hud_day")
	# Build mode, a few metres out, a wall in front.
	var st = sv.structures
	var spot: Vector3 = st.cell_centre(6, -1, 0) + Vector3(0, .1, 0)
	p.global_position = spot
	session.team[1].pos = spot
	p.rotation.y = 0.0
	sv.hud._set_building(true)
	await shot("hud_build")
	sv.hud.rot = 1
	sv.hud._stick = {}
	sv.hud._choose("gate_l")
	await shot("hud_build_gate")
	sv.hud._set_building(false)
	# The Materializer's page.
	p.global_position = sv.stations.maker_at() + sv.stations.maker.global_basis.z * 1.4
	session.team[1].pos = p.global_position
	sv.hud.open_maker()
	await shot("hud_maker")
	sv.hud.close_maker()
	# The night: its timer.
	sv.vote(true)
	for i in 30: await physics_frame
	await create_timer(float(sv.TUNE.dusk_secs) * .5).timeout
	await shot("hud_dusk")
	await create_timer(float(sv.TUNE.dusk_secs) * .5 + 2.0).timeout
	p.global_position = ent
	session.team[1].pos = ent
	await shot("hud_night")
	sv.survive_debug(1, "dawn")
	await create_timer(1.0).timeout
	await shot("hud_dawn")
	quit()
