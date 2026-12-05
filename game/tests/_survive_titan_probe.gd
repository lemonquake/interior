extends SceneTree
## (probe) The Titan up close: its club from the side and the front, its hit boxes against its drawn body (a ray at
## its drawn arm), and where it lies when it falls.
var game
var session
var sv
var out := "user://titan_probe"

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
	for i in 60: await physics_frame
	sv = session.mission
	session.harmless = true
	sv.hud.visible = false
	var t = sv._spawn_kind(sv.ground(sv.origin + Vector3(0, 2, -26)), sv.Specials.encode(sv.JANITOR_FIRST, sv.Specials.TITAN))
	for i in 20: await physics_frame
	var space: PhysicsDirectSpaceState3D = sv.get_world_3d().direct_space_state
	for bone in ["head", "chest", "upper_arm.R", "thigh.L", "shin.R"]:
		var b := (t.bodies as Dictionary).get(bone) as PhysicalBone3D
		var at := b.global_position
		# A ray 0.3 m off the bone's line still meets it (a man's box would be missed at that).
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(.3, 0, 8), at + Vector3(.3, 0, -8), 16))
		print("PROBE titan %s at %.2f m: off-line ray %s" % [bone, at.y - t.global_position.y, str(hit.get("collider", null))])
	sv.phase = "day"
	var c: Vector3 = t.global_position
	for view in [["side", Vector3(9, 4, 0)], ["front", Vector3(0, 4, 10)], ["hand", Vector3(3.5, 3.5, 3.5)]]:
		await _shot("titan_" + str(view[0]), c + (view[1] as Vector3), c + Vector3(0, 3.0, 0))
	# Down.
	while t.hp > 0: sv.damage(1, t.key, "chest", t.position + Vector3.UP * 4, Vector3.FORWARD, 60.0, 95.0)
	for i in 300: await physics_frame
	await _shot("titan_fallen", c + Vector3(7, 5, 7), c)
	print("PROBE titan fallen: where %s, model scale %s" % [str((t.where() - c).snapped(Vector3.ONE * .1)), "ok"])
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
