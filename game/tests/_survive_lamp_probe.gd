extends "res://tests/survive_build.gd"
## 0.92 probe (diagnostics, not a check): three floodlights at night seen from in front, drawn with each of their parts
## hidden in turn (beam, glare, glass, light), to see what makes the haze in front of them.
##   godot --path game --script res://tests/_survive_lamp_probe.gd -- --out=<dir>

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
	session.start_game()
	for i in 90: await physics_frame
	sv = session.mission
	st = sv.structures
	session.harmless = true
	var c := clear_row(4.4, 24.0, 3)
	near(c)
	give("floodlight", 3)
	for k in 3:
		var f := {"t": "floodlight", "i": c.x + k, "j": c.y, "l": 0, "r": 2}
		session.team[1].pos = st.cell_centre(c.x + k, c.y, 0) + Vector3(0, .1, -4)
		sv.try_place(1, f)
	await frames(3)
	sv.survive_debug(1, "dusk")
	while sv.phase != "night": await physics_frame
	for i in 240: await process_frame
	var views := [["front", Vector3(-9.0, 2.2, -12.0), Vector3(0, 1.5, 0)], ["ahead", Vector3(0, 1.7, -20.0), Vector3(0, 2.0, 0)]]
	for v: Array in views:
		look(st.cell_centre(c.x + 1, c.y, 0) + v[1], st.cell_centre(c.x + 1, c.y, 0) + v[2])
		for hide in ["none", "beam", "glare", "glass", "light", "all"]:
			var out_of: Array = []
			for id in sv.defences.lamps:
				var l: Dictionary = sv.defences.lamps[id]
				for part in ["beam", "glare", "glass", "light"]:
					if hide != part and hide != "all": continue
					var n: Node3D = l[part]
					out_of.append([n, n.get_parent()])
					n.get_parent().remove_child(n)
			await shot("probe_%s_%s" % [v[0], hide])
			for e: Array in out_of: (e[1] as Node).add_child(e[0])
			for i in 3: await process_frame
	print("LAMP PROBE done")
	quit(0)
