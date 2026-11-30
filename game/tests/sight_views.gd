extends SceneTree
## 0.82: every weapon on its sights: iron sights, and each optic that fits it (red dot, holographic, 4x), pictured
## from the eye with the right button held, and measured. Rendered:
##   godot --path game --script res://tests/sight_views.gd -- --out=<dir> [--only=ar15,gtk44] [--size=1600x900]
## Prints per view:
##   SIGHT <weapon> <optic> centre <a> ring <a> post <px> line <px> optic_px <px>
##     above   how much of a band just over the middle the weapon covers (iron sights: the target over the post)
##     centre  how much of the middle of the picture (a circle 2% of the height) the weapon covers (0 clear .. 1 solid);
##             on an optic this is the glass and must be near 0 (the dot is tiny)
##     ring    the same for a circle 8% of the height (an optic's housing round the glass may cover some of it)
##     post    how far the front sight (or the optic's line) is drawn from the middle, in pixels
##     line    how far apart the rear and the front sight are drawn (iron sights: in line = 0)
## and SIGHT_FAIL lines for a view that hides the middle. The player's own bag (user://inventory.json, shared with the
## EXE) is put back as it was.
var main
var gun: InteriorGun
var out := ""
var only: Array = []
var fails: Array = []
var rows: Array = []
var hip := false

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

func cover(img: Image, r_frac: float) -> float:
	var w := img.get_width()
	var h := img.get_height()
	var r := int(h * r_frac)
	var sum := 0.0
	var n := 0
	var step := maxi(1, r / 12)
	for y in range(-r, r + 1, step):
		for x in range(-r, r + 1, step):
			if x * x + y * y > r * r: continue
			sum += img.get_pixel(w / 2 + x, h / 2 + y).a
			n += 1
	return sum / maxf(n, 1)

## The share of a band just above the middle of the picture (2 px over it, up to 3% of the height, 4% across) the
## weapon covers: the target over the front post (iron sights) or through the glass must be seen.
func above(img: Image) -> float:
	var w := img.get_width()
	var h := img.get_height()
	var sum := 0.0
	var n := 0
	for y in range(h / 2 - int(h * .03), h / 2 - 2, 2):
		for x in range(w / 2 - int(h * .02), w / 2 + int(h * .02), 2):
			sum += img.get_pixel(x, y).a
			n += 1
	return sum / maxf(n, 1)

func view_px(local_in_gun: Vector3) -> Vector2:
	var cam: Camera3D = gun._view_camera
	var world: Vector3
	if gun.weapon == "pistol":
		world = gun._glock.global_transform * local_in_gun
	else:
		world = gun._rifle.global_transform * local_in_gun
	var size := Vector2(gun._viewport.size)
	return cam.unproject_position(world) - size * .5

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
		if a == "--hip": hip = true
	if out == "": out = ProjectSettings.globalize_path("res://../work/v83/sights")
	DirAccess.make_dir_recursive_absolute(out)
	var saved := FileAccess.get_file_as_bytes(InteriorInventory.SAVE_PATH)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30: await process_frame
	main._play()
	var stranger: Node = main.get_node_or_null("Stranger")
	if stranger != null:
		stranger.process_mode = Node.PROCESS_MODE_DISABLED
		stranger.visible = false
	main._apply_quality(2)
	# Nothing from this computer's mouse or keys reaches the game while it pictures (the window stays out of the way).
	root.set_disable_input(true)
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	gun = main.story.gun
	gun.infinite_ammo = true
	main.story.debug_give_gun()
	var inv: InteriorInventory = InteriorInventory.current
	var room_eye := Vector3(.62, 1.6, 1.3)
	var room_at := Vector3(.62, 1.4, -2.4)
	for id: String in InteriorArsenal.WEAPONS:
		if not only.is_empty() and not id in only: continue
		var cls := InteriorArsenal.class_of(id)
		var key := InteriorArsenal.resolve(id)
		gun.give_model(id, 60)
		var optics: Array = [""]
		for o: String in ["red_dot", "holo", "scope_4x"]:
			if InteriorItems.fits(o, key): optics.append(o)
		for optic: String in optics:
			# Only this optic on the weapon (nothing else, so the view is the sights alone).
			inv.attached.erase(key)
			if optic != "": inv.fit(InteriorItems.attachment(optic), key)
			else: inv._touch()
			main._gun_look(room_eye, room_at)
			if gun.weapon != cls or not gun.drawn:
				gun.select(cls)
				await create_timer(1.6).timeout
			gun.refit()
			await frames(6)
			main._gun_look(room_eye, room_at)
			main.player.aim_offset = Vector2.ZERO
			var label := "%s-%s" % [id, optic if optic != "" else "iron"]
			if hip:
				await create_timer(.5).timeout
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join(label + "-hip.png"))
			Input.action_press("aim")
			await create_timer(1.3).timeout
			main._gun_look(room_eye, room_at)
			main.player.aim_offset = Vector2.ZERO
			await create_timer(.35).timeout
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			shot.save_png(out.path_join(label + ".png"))
			var view := gun._viewport.get_texture().get_image()
			var c := cover(view, .02) * gun._container.modulate.a
			var r := cover(view, .08) * gun._container.modulate.a
			var up := above(view) * gun._container.modulate.a
			var post := -1.0
			var line := -1.0
			if gun.weapon == "pistol":
				var a := view_px(gun._p_rear)
				var b := view_px(gun._p_front)
				post = b.length()
				line = a.distance_to(b)
			elif gun._rifle != null:
				var a := view_px(gun._rifle_at["rear_sight"])
				var b := view_px(gun._rifle_at["front_sight"])
				post = b.length()
				line = a.distance_to(b)
			var row := "SIGHT %-14s %-8s above %.2f centre %.2f ring %.2f post %.0f line %.0f scoped %.2f" % [id, optic if optic != "" else "iron", up, c, r, post, line, gun.scoped]
			print(row)
			rows.append(row)
			# Iron sights: clear over the post. An optic: clear glass round the dot. Off the middle: the line is not
			# where it is drawn (more than 3 px).
			var bad := ""
			if gun.scoped < .5 and up > .3: bad = "covered over the middle %.2f" % up
			if gun.scoped < .5 and optic != "" and c > .35: bad = "glass covered %.2f" % c
			if gun.scoped < .5 and post > 3.5: bad = "line drawn %.0f px off the middle" % post
			if bad != "":
				fails.append(label)
				print("SIGHT_FAIL ", label, " ", bad)
			Input.action_release("aim")
			await create_timer(.4).timeout
	# The player's own bag back.
	var f := FileAccess.open(InteriorInventory.SAVE_PATH, FileAccess.WRITE)
	f.store_buffer(saved)
	f.close()
	inv.set_process(false)
	inv._dirty = false
	var log := FileAccess.open(out.path_join("sights.txt"), FileAccess.WRITE)
	log.store_string("\n".join(rows) + "\n")
	log.close()
	print("SIGHT_VIEWS ", out, " views ", rows.size(), " fails ", fails.size(), " ", fails)
	quit(1 if not fails.is_empty() else 0)
