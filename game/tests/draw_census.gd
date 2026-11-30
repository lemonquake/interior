extends SceneTree
## 0.65 (diagnostic): what the camera draws, grouped by where it hangs in the tree. Every visible geometry instance
## inside its distance range and the camera's frustum counts its surfaces (one draw each, before shadows).
##   godot --path game --rendering-method gl_compatibility --script res://tests/draw_census.gd -- --mobile-test --quality=0 [--where=store|outer]
var main
var _deep := ""

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _surfaces(g: GeometryInstance3D) -> int:
	if g is MeshInstance3D:
		var m: Mesh = (g as MeshInstance3D).mesh
		return m.get_surface_count() if m != null else 0
	if g is MultiMeshInstance3D:
		var mm: MultiMesh = (g as MultiMeshInstance3D).multimesh
		return mm.mesh.get_surface_count() if mm != null and mm.mesh != null and mm.visible_instance_count != 0 and mm.instance_count > 0 else 0
	if g is CPUParticles3D:
		var cm: Mesh = (g as CPUParticles3D).mesh
		return cm.get_surface_count() if cm != null and (g as CPUParticles3D).emitting else 0
	return 1

func census(label: String) -> void:
	await frames(30)
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	var planes := cam.get_frustum()
	var groups := {}
	var kinds := {}
	var total := 0
	var count := 0
	var small := 0
	# 0.81: where the drawn surfaces are, by distance from the camera and by size (what a ring of a given radius takes away).
	var bins := [15.0, 30.0, 52.0, 80.0, 120.0, 1e9]
	var by_d := [0, 0, 0, 0, 0, 0]
	var small_by_d := [0, 0, 0, 0, 0, 0]
	var shadow := 0
	var rid := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var gpu := 0.0
	var cpu := 0.0
	for i in 30:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	for n in main.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree(): continue
		if not (g.layers & cam.cull_mask): continue
		var aabb := g.get_global_transform() * g.get_aabb()
		var c := aabb.get_center()
		var d := cam.global_position.distance_to(c)
		if g.visibility_range_end > 0.0 and d > g.visibility_range_end + g.visibility_range_end_margin: continue
		var inside := true
		for p: Plane in planes:
			# The AABB's corner furthest along the plane's normal (planes face outward).
			var far := Vector3(aabb.end.x if p.normal.x < 0 else aabb.position.x, aabb.end.y if p.normal.y < 0 else aabb.position.y, aabb.end.z if p.normal.z < 0 else aabb.position.z)
			if p.distance_to(far) > 0.0:
				inside = false
				break
		if not inside: continue
		var s := _surfaces(g)
		if s == 0: continue
		var dn := (cam.global_position.clamp(aabb.position, aabb.end) - cam.global_position).length()
		var bi := 0
		while dn > bins[bi]: bi += 1
		by_d[bi] += s
		if aabb.get_longest_axis_size() <= 12.0: small_by_d[bi] += s
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: shadow += s
		var path := str(main.get_path_to(g)).split("/")
		var key := "/".join(path.slice(0, mini(3, path.size() - 1)))
		if path.size() > 2 and path[2].begins_with("@CharacterBody3D"): key = "a figure (%s)" % g.get_class()
		if path.size() > 4 and path[2].begins_with("@Node3D"):
			# Inside a district: by the node it hangs from (named) and the mesh's own kind.
			var parent_name := str(g.get_parent().name)
			var mesh_kind := ""
			if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
				mesh_kind = (g as MeshInstance3D).mesh.get_class() + ("/shared" if (g as MeshInstance3D).mesh.resource_path != "" else "")
			key = "%s .. %s [%s] depth %d" % ["/".join(path.slice(0, 3)), parent_name.left(28), mesh_kind, path.size()]
		# 0.72 (`--deep=Canal settlement`): inside a named node, by its child and the mesh's kind and material count.
		if _deep != "" and str(main.get_path_to(g)).contains(_deep):
			var i := path.find(_deep)
			var mk := ""
			if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
				mk = (g as MeshInstance3D).mesh.get_class() + ("/shared" if (g as MeshInstance3D).mesh.resource_path != "" else "")
			var child := str(path[i + 1]) if i + 1 < path.size() else "-"
			child = child.rstrip("0123456789")
			key = "%s> %s [%s %s] %s" % [_deep, child.left(34), g.get_class(), mk, "ranged" if g.visibility_range_end > 0.0 else "no range"]
		groups[key] = int(groups.get(key, 0)) + s
		var kind := g.get_class()
		kinds[kind] = int(kinds.get(kind, 0)) + s
		total += s
		count += 1
		if aabb.get_longest_axis_size() < .6: small += s
	var rows := []
	for k in groups: rows.append([groups[k], k])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("CENSUS %s: %d surfaces in %d instances (%d in things under 0.6 m), draw calls %d, objects %d" % [label, total, count, small,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
	print("CENSUS kinds ", kinds)
	print("CENSUS gpu %.2f ms cpu %.2f ms (30-frame mean), shadow-casting surfaces %d" % [gpu / 30.0, cpu / 30.0, shadow])
	print("CENSUS by nearest distance (<=15,30,52,80,120,more): all %s, pieces <=12 m %s" % [str(by_d), str(small_by_d)])
	for r in rows.slice(0, 600 if _deep != "" else 40): print("CENSUS   %5d  %s" % [r[0], r[1]])
	# 0.81: the same spot with the world ring off and on again (draw calls, objects, render ms), back to back.
	if "--ab" in OS.get_cmdline_user_args() and main.get("stream") != null:
		var ab := []
		for on in [false, true, false, true]:
			main.stream.set_enabled(on)
			await frames(40)
			var d := 0
			var o := 0
			var c := 0.0
			var gg := 0.0
			for i in 60:
				await process_frame
				d += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				o += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
				c += RenderingServer.viewport_get_measured_render_time_cpu(rid)
				gg += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			ab.append("%s: %d draws %d objects cpu %.2f gpu %.2f" % ["on" if on else "off", d / 60, o / 60, c / 60.0, gg / 60.0])
		print("CENSUS ring A/B %s: %s" % [label, " | ".join(PackedStringArray(ab))])
	# 0.81: `--tris=<node name>`: the triangles drawn under that node by its children, for the camera's own pass.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tris="):
			var target := a.trim_prefix("--tris=")
			var tri := {}
			var cnt := {}
			var tot := 0
			for n in main.find_children("*", "GeometryInstance3D", true, false):
				var g := n as GeometryInstance3D
				var pth := str(main.get_path_to(g))
				if not pth.contains(target) or not g.is_visible_in_tree() or not (g.layers & cam.cull_mask): continue
				var aabb := g.get_global_transform() * g.get_aabb()
				var inside := true
				for pl: Plane in planes:
					var far := Vector3(aabb.end.x if pl.normal.x < 0 else aabb.position.x, aabb.end.y if pl.normal.y < 0 else aabb.position.y, aabb.end.z if pl.normal.z < 0 else aabb.position.z)
					if pl.distance_to(far) > 0.0:
						inside = false
						break
				if not inside: continue
				var d := cam.global_position.distance_to(aabb.get_center())
				if g.visibility_range_end > 0.0 and d > g.visibility_range_end + g.visibility_range_end_margin: continue
				var t := 0
				var mesh: Mesh = null
				var copies := 1
				if g is MeshInstance3D: mesh = (g as MeshInstance3D).mesh
				elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
					mesh = (g as MultiMeshInstance3D).multimesh.mesh
					copies = (g as MultiMeshInstance3D).multimesh.visible_instance_count if (g as MultiMeshInstance3D).multimesh.visible_instance_count >= 0 else (g as MultiMeshInstance3D).multimesh.instance_count
				if mesh == null: continue
				for si in mesh.get_surface_count():
					var il := 0
					if mesh is ArrayMesh: il = (mesh as ArrayMesh).surface_get_array_index_len(si)
					if il <= 0 and mesh is ArrayMesh: il = (mesh as ArrayMesh).surface_get_array_len(si)
					t += il / 3
				t *= copies
				var i := pth.find(target)
				var rest := pth.substr(i + target.length() + 1).split("/")
				var key := "%s [%s%s]" % [str(rest[0]).rstrip("0123456789").left(40), g.get_class(), " lod" if g.lod_bias != 1.0 else ""]
				if rest.size() > 1: key += " > " + str(rest[1]).rstrip("0123456789").left(30)
				tri[key] = int(tri.get(key, 0)) + t
				cnt[key] = int(cnt.get(key, 0)) + 1
				tot += t
			var tr := []
			for k in tri: tr.append([tri[k], k])
			tr.sort_custom(func(x, y): return x[0] > y[0])
			print("CENSUS tris under %s at %s: %dk (before LOD)" % [target, label, tot / 1000])
			for r in tr.slice(0, 20): print("CENSUS   T %7dk  x%d  %s" % [r[0] / 1000, cnt[r[1]], r[1]])
	# 0.81: `--canal-ab`: the canal settlement's instanced plants and rocks without moon/lamp shadows, a coarser level
	# of detail, both (what each saves on the graphics card).
	if "--canal-ab" in OS.get_cmdline_user_args():
		var mms: Array = []
		for n in main.find_children("*", "MultiMeshInstance3D", true, false):
			if str(main.get_path_to(n)).contains("Canal settlement") and (n as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: mms.append(n)
		var vp := root.get_viewport()
		var lod0 := vp.mesh_lod_threshold
		var out2 := []
		for mode in ["as is", "plants no shadow", "lod 2.5", "both", "as is"]:
			for n in mms: (n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mode in ["plants no shadow", "both"] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			vp.mesh_lod_threshold = 2.5 if mode in ["lod 2.5", "both"] else lod0
			await frames(30)
			var g2 := 0.0
			var pr2 := 0
			for k in 50:
				await process_frame
				g2 += RenderingServer.viewport_get_measured_render_time_gpu(rid)
				pr2 += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			out2.append("%s %.2f ms %dk" % [mode, g2 / 50.0, pr2 / 50000])
		print("CENSUS canal A/B %s (%d instanced, lod %.1f): %s" % [label, mms.size(), lod0, " | ".join(PackedStringArray(out2))])
	# 0.81: the graphics card's time with each big part of the world hidden in turn (what the view costs, by part).
	if "--gpu-parts" in OS.get_cmdline_user_args():
		var parts: Array = []
		var nb: Node = main.get_node_or_null("Balcony/Neighbourhood")
		if nb != null:
			for c in nb.get_children(): if c is Node3D and (c as Node3D).visible: parts.append(c)
		var st = main.coop.mission.street if main.coop != null and main.coop.mission != null else null
		if st != null: parts.append(st)
		var line := []
		var base_g := 0.0
		for i in 2:
			await frames(20)
			var t := 0.0
			for k in 40:
				await process_frame
				t += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			base_g = t / 40.0
		line.append("all %.2f ms, %d prims" % [base_g, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
		for part in parts:
			(part as Node3D).visible = false
			await frames(20)
			var t := 0.0
			var pr := 0
			for k in 40:
				await process_frame
				t += RenderingServer.viewport_get_measured_render_time_gpu(rid)
				pr += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			(part as Node3D).visible = true
			line.append("%s %.2f (%dk prims)" % [str(part.name).left(28), t / 40.0, pr / 40000])
		print("CENSUS gpu parts %s: %s" % [label, " | ".join(PackedStringArray(line))])
	# 0.81: lamp shadows: as they are, faded at 24 m, and with the figures throwing none (how much is movement).
	if "--shadow-ab" in OS.get_cmdline_user_args():
		var lamps: Array = []
		for n in main.find_children("*", "Light3D", true, false):
			if not n is DirectionalLight3D and (n as Light3D).shadow_enabled: lamps.append([n, (n as Light3D).distance_fade_enabled, (n as Light3D).distance_fade_shadow])
		var figs: Array = []
		for n in main.find_children("*", "GeometryInstance3D", true, false):
			var p := (n as Node).get_parent()
			var under_fig := false
			while p != null and p != main:
				if p is CharacterBody3D: under_fig = true
				p = p.get_parent()
			if under_fig and (n as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: figs.append([n, (n as GeometryInstance3D).cast_shadow])
		var rows2 := []
		for mode in ["as is", "fade 24", "as is", "no figure shadows", "fade 24 + no figure shadows"]:
			for e in lamps:
				var l: Light3D = e[0]
				if mode.begins_with("fade 24"):
					l.distance_fade_enabled = true
					l.distance_fade_shadow = minf(24.0, float(e[2]) if bool(e[1]) else 24.0)
				else:
					l.distance_fade_enabled = e[1]
					l.distance_fade_shadow = e[2]
			for e in figs:
				(e[0] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mode.contains("no figure") else e[1]
			await frames(40)
			var d := 0
			var c := 0.0
			var gg := 0.0
			for i in 60:
				await process_frame
				d += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				c += RenderingServer.viewport_get_measured_render_time_cpu(rid)
				gg += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			rows2.append("%s: %d draws cpu %.2f gpu %.2f" % [mode, d / 60, c / 60.0, gg / 60.0])
		for e in figs: (e[0] as GeometryInstance3D).cast_shadow = e[1]
		for e in lamps:
			(e[0] as Light3D).distance_fade_enabled = e[1]
			(e[0] as Light3D).distance_fade_shadow = e[2]
		print("CENSUS shadow A/B %s (%d lamps, %d figure pieces): %s" % [label, lamps.size(), figs.size(), " | ".join(PackedStringArray(rows2))])
	# 0.81: the lights that throw a shadow from here (within their shadow fade): each redraws its casters into its
	# shadow (six faces for an omni) whenever something in its reach moves.
	if "--lights" in OS.get_cmdline_user_args():
		var casters: Array = []
		for n in main.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not g.is_visible_in_tree() or g.layers == 0: continue
			casters.append([g, g.get_global_transform() * g.get_aabb(), _surfaces(g)])
		var lrows := []
		for n in main.find_children("*", "Light3D", true, false):
			var l := n as Light3D
			if l is DirectionalLight3D or not l.shadow_enabled or not l.is_visible_in_tree() or l.light_energy <= 0.0: continue
			var d := cam.global_position.distance_to(l.global_position)
			var reach := (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
			var shadow_end := l.distance_fade_shadow if l.distance_fade_enabled else 1e9
			var fade_end := l.distance_fade_begin + l.distance_fade_length if l.distance_fade_enabled else 1e9
			if d > fade_end or d > shadow_end + reach: continue
			var nc := 0
			var ns := 0
			for c: Array in casters:
				var b: AABB = c[1]
				if not ((c[0] as GeometryInstance3D).layers & l.light_cull_mask): continue
				if (l.global_position.clamp(b.position, b.end) - l.global_position).length() < reach:
					nc += 1
					ns += int(c[2])
			lrows.append([ns * (6 if l is OmniLight3D and (l as OmniLight3D).omni_shadow_mode == OmniLight3D.SHADOW_CUBE else (2 if l is OmniLight3D else 1)), "%s d=%.0f reach %.1f shadow_fade %.0f casters %d (%d surfaces) %s" % [str(main.get_path_to(l)).right(70), d, reach, shadow_end, nc, ns, l.get_class()]])
		lrows.sort_custom(func(a, b): return a[0] > b[0])
		# The casters of the busiest light, by size and kind.
		if not lrows.is_empty() and "--casters" in OS.get_cmdline_user_args():
			var top: Light3D = null
			var best := -1
			for n in main.find_children("*", "Light3D", true, false):
				var l := n as Light3D
				if l is DirectionalLight3D or not l.shadow_enabled or not l.is_visible_in_tree(): continue
				if cam.global_position.distance_to(l.global_position) > 30.0: continue
				var reach := (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
				var k := 0
				for c: Array in casters:
					var b: AABB = c[1]
					if (l.global_position.clamp(b.position, b.end) - l.global_position).length() < reach: k += 1
				if k > best:
					best = k
					top = l
			var byk := {}
			var reach2 := (top as OmniLight3D).omni_range if top is OmniLight3D else (top as SpotLight3D).spot_range
			for c: Array in casters:
				var b: AABB = c[1]
				if (top.global_position.clamp(b.position, b.end) - top.global_position).length() >= reach2: continue
				var g: GeometryInstance3D = c[0]
				var longest := b.get_longest_axis_size()
				var thin := minf(b.size.x, minf(b.size.y, b.size.z))
				var cls := "tiny<0.5" if longest < .5 else ("flat<4cm" if thin < .04 else ("small<2" if longest < 2.0 else ("mid<12" if longest <= 12.0 else "big")))
				var path := str(main.get_path_to(g)).split("/")
				var where := str(g.get_parent().name).rstrip("0123456789").left(30)
				var key := "%s | %s | %s" % [cls, g.get_class(), where]
				byk[key] = int(byk.get(key, 0)) + 1
			var kr := []
			for k in byk: kr.append([byk[k], k])
			kr.sort_custom(func(a, b): return a[0] > b[0])
			print("CENSUS casters of ", str(main.get_path_to(top)).right(50), " (", best, ")")
			for r in kr.slice(0, 30): print("CENSUS   C %4d  %s" % [r[0], r[1]])
		var tot := 0
		for r in lrows: tot += int(r[0])
		print("CENSUS shadow lights %d, caster draws if all redrawn %d" % [lrows.size(), tot])
		for r in lrows.slice(0, 14): print("CENSUS   L %5d  %s" % [r[0], r[1]])

func _run() -> void:
	var quality := 0
	var where := "store"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="): quality = int(a.trim_prefix("--quality="))
		if a.begins_with("--where="): where = a.trim_prefix("--where=")
		if a.begins_with("--deep="): _deep = a.trim_prefix("--deep=")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await frames(40)
	main.set_meta("performance_audit", true)
	var s = main.coop
	s.host()
	s.fill_bots()
	s.start_game()
	await frames(20)
	main._apply_quality(quality)
	var m = s.mission
	m.harmless = true
	if where == "store":
		for i in 4: m.debug_skip()
		m.wave_left = 0
		var stand: Vector3 = m.ground(m.Street.ORIGIN + Vector3(0, 0, 20))
		main.player.reset_motion(stand)
		main.player.rotation = Vector3(0, PI, 0)
		for id in s.bots.bots: s.bots.bots[id].body.global_position = stand + Vector3(randf_range(-1.5, 1.5), .1, -1.5)
		await census("store run")
		for i in 20: m.spawn_exact(m.ground(stand + Vector3(randf_range(-3, 3), 0, 14 + i * .8)))
		await census("store run, 20 infected")
		for id in s.bots.bots:
			s.bots.bots[id].reserve = 300
			s.bots.bots[id].mag = 17
		await frames(150)
		await census("store run, squad shooting")
		await frames(200)
		await census("store run, after")
	elif where == "places":
		# 0.66: `--places=go:bridge,jump:siege` (the debug commands, in order, one game).
		var list := ""
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--places="): list = a.trim_prefix("--places=")
		for spec in list.split(","):
			var parts := spec.split(":")
			print("CENSUS > ", m.debug_command(1, "%s %s" % [parts[0], parts[1]]))
			for i in 1200:
				var cs = s.get("_chapter_screen")
				if s.get("_catching") != true and (cs == null or not cs.visible): break
				await process_frame
			await frames(90)
			await census(spec)
	else:
		for spot: Array in [["outerstreet", "Outer Street start"], ["outermart", "the mart"], ["outerbridge", "the bridge"]]:
			m.debug_jump(spot[0])
			await frames(120)
			await census(spot[1])
	if "--kits" in OS.get_cmdline_user_args(): _kit_report(m.street)
	s.end_session()
	quit()

## The district's kit meshes (direct children with a material override): what merging by everything but the colour
## would leave, and how many vertices.
var _tsolo := {}
func _kit_report(street: Node) -> void:
	var sigs := {}
	var total := 0
	var meshes := 0
	for c in street.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null or not (mi.material_override is StandardMaterial3D): continue
		var m := mi.material_override as StandardMaterial3D
		var verts := 0
		for i in mi.mesh.get_surface_count(): verts += (mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var sig := "x"
		if m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not m.emission_enabled and m.next_pass == null and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL:
			sig = "%s|%s|%s|%.2f|%.2f|%.2f" % [m.albedo_texture.resource_path if m.albedo_texture != null else "-", str(m.uv1_triplanar), str(m.uv1_scale), m.roughness, m.metallic, m.metallic_specular]
		else:
			sig = "SOLO %s%s%s%s" % ["T" if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else "", "E%.1f" % m.emission_energy_multiplier if m.emission_enabled else "", "N" if m.next_pass != null else "", "U" if m.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL else ""]
		if sig == "SOLO T":
			var tk := "%s %s cull%d" % [m.albedo_texture.resource_path if m.albedo_texture else "-", str(m.albedo_color), m.cull_mode]
			_tsolo[tk] = int(_tsolo.get(tk, 0)) + 1
		if not sigs.has(sig): sigs[sig] = [0, 0]
		sigs[sig][0] += 1
		sigs[sig][1] += verts
		total += verts
		meshes += 1
	var trows := []
	for k in _tsolo: trows.append([_tsolo[k], k])
	trows.sort_custom(func(a, b): return a[0] > b[0])
	for r in trows.slice(0, 12): print("KITS  T x%d %s" % [r[0], r[1]])
	print("KITS %d meshes, %d vertices, %d groups after merging by colour" % [meshes, total, sigs.size()])
	var rows := []
	for k in sigs: rows.append([sigs[k][1], sigs[k][0], k])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows.slice(0, 30): print("KITS   %7d verts  %3d meshes  %s" % [r[0], r[1], str(r[2]).left(110)])
