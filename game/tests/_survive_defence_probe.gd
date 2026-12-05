extends SceneTree
## (probe) By day: a sentry gun, a spike trap and a landed supply crate up close (how they read).
var game
var session
var sv
var out := "user://defence_probe"

func _initialize() -> void: run.call_deferred()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.host()
	session.set_kind("survive")
	session.start_game()
	for i in 90: await physics_frame
	sv = session.mission
	session.harmless = true
	sv.hud.visible = false
	sv.survive_debug(1, "infinite")
	var st = sv.structures
	var spots := {}
	for t in ["sentry", "spikes"]:
		for i in range(-6, 7):
			for j in range(-6, 7):
				if spots.has(t): continue
				var p := {"t": t, "i": i, "j": j, "l": 0, "r": 0}
				var c: Vector3 = st.cell_centre(i, j, 0)
				if c.distance_to(sv.origin) < 12.0 or (spots.has("sentry") and c.distance_to(spots.sentry) < 4.0): continue
				if st.why_not(p, -1, Vector3.INF, []) != "": continue
				session.team[1].pos = c + Vector3(1.5, .7, 0)
				if sv.try_place(1, p) == "": spots[t] = c
	for i in 10: await process_frame
	print("PROBE guns %d scene %s" % [sv.defences.guns.size(), str(sv.defences._gun_scene)])
	var sp: Vector3 = spots.sentry
	var out_dir: Vector3 = (sp - sv.origin).normalized()
	var side := out_dir.cross(Vector3.UP)
	await _shot("sentry_side", sp + side * 2.6 + Vector3.UP * 1.9, sp + Vector3.UP * 1.1)
	await _shot("sentry_back", sp - out_dir * 2.8 + side * .8 + Vector3.UP * 2.1, sp + Vector3.UP * 1.2)
	var sk: Vector3 = spots.spikes
	await _shot("spikes", sk + Vector3(2.4, 1.9, 2.4), sk)
	var id: int = sv.supply.drop_now()
	var land: Vector3 = sv.supply.drops[id][0]
	await create_timer(4.0).timeout
	await _shot("drop_coming", land + (sv.origin - land).normalized() * 16.0 + Vector3.UP * 2.0, land + Vector3.UP * 40.0)
	while not sv.supply.landed(id): await physics_frame
	for i in 60: await physics_frame
	await _shot("drop_day", land + (sv.origin - land).normalized() * 4.5 + Vector3.UP * 1.9, land + Vector3.UP * .5)
	quit(0)

func _shot(label: String, eye: Vector3, look: Vector3) -> void:
	var p: InteriorPlayer = game.player
	p.noclip = true
	p.global_position = eye - Vector3.UP * 1.6
	var to := look - eye
	p.rotation.y = atan2(-to.x, -to.z)
	p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .85)
