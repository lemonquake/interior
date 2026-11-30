extends SceneTree
## 0.73 (debug): why a climb in the Rip Room is or is not made: the player's own `_try_mantle` steps, each printed.
##   godot --headless --path game --script res://tests/rip_probe.gd -- --jump=rip5 --at=5.96,104.2,373.66 --yaw=180
var game
var session
var m

func _initialize() -> void: run.call_deferred()

func frames(count: int) -> void:
	for i in count: await physics_frame

func arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="): return a.split("=", true, 1)[1]
	return fallback

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	session.host()
	session.start_game()
	await frames(30)
	m = session.mission
	session.harmless = true
	print("PROBE > ", m.debug_command(1, "jump " + arg("jump", "rip5")))
	for i in 3000:
		if session._chapter_screen == null or not session._chapter_screen.visible: break
		await frames(1)
	await frames(30)
	var rr = m.riproom
	var pl: InteriorPlayer = game.player
	pl.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	pl.process_mode = Node.PROCESS_MODE_DISABLED
	var a := arg("at", "0,0,0").split(",")
	var l := Vector3(float(a[0]), float(a[1]), float(a[2]))
	var yaw := deg_to_rad(float(arg("yaw", "180")))
	pl.global_transform = Transform3D(Basis(Vector3.UP, yaw), rr.world(rr.RO + l))
	pl.force_update_transform()
	await frames(2)
	var forward := -pl.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var feet := pl.global_position
	var space := pl.get_world_3d().direct_space_state
	var mask := 2
	var reach_up := InteriorPlayer.MANTLE_HIGH
	var wall := INF
	for h: float in [.22, .45, .7, .95, 1.2]:
		var from := feet + Vector3.UP * h
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + forward * .72, mask))
		print("PROBE wall ray h %.2f: %s" % [h, str(hit.get("position", "none")) + " n " + str(hit.get("normal", "")) + " " + str(hit.get("collider", ""))])
		if hit and absf((hit.normal as Vector3).y) < .6: wall = minf(wall, from.distance_to(hit.position))
	print("PROBE wall ", wall)
	var d := wall + .1
	var above := feet + Vector3.UP * (reach_up + .3)
	print("PROBE head ray ", space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 1.0, above, mask)))
	print("PROBE over ray ", space.intersect_ray(PhysicsRayQueryParameters3D.create(above, above + forward * d, mask)))
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(above + forward * d, feet + forward * d + Vector3.UP * .15, mask))
	print("PROBE top ", top)
	if not top.is_empty(): print("PROBE height ", (top.position as Vector3).y - feet.y, " unseen ", InteriorSurfaces.unseen(top.collider, int(top.get("shape", 0))), " rail ", InteriorSurfaces.rail(top.collider, int(top.get("shape", 0))))
	pl.mantling = false
	print("PROBE try_mantle: ", pl._try_mantle(true), " ", pl._mantle)
	print("PROBE test_move up ", pl.test_move(pl.global_transform, Vector3.UP * .6))
	print("PROBE fits standing at feet ", pl._fits(feet, pl._standing_shape))
	quit(0)
