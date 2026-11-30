extends SceneTree
## 0.78: where the long stage steps of a debug jump go (the stepped jump's 18 -> 19 took 4.2 s in one frame, 15 -> 16
## 2.7 s). Jumps to the place before, then times each part of the next step by hand.
##   godot --headless --fixed-fps 60 --path game --script res://tests/jump_profile.gd [-- --step=19|16]
var game
var session
var m

func _initialize() -> void: run.call_deferred()

func t(label: String, c: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	c.call()
	print("PROFILE %-34s %8.1f ms" % [label, (Time.get_ticks_usec() - t0) / 1000.0])

func run() -> void:
	var step := 19
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--step="): step = int(a.trim_prefix("--step="))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20: await process_frame
	session = game.coop
	session.host()
	session.add_bot()
	session.start_game()
	for i in 30: await physics_frame
	m = session.mission
	session.harmless = true
	if step == 19:
		m.debug_command(1, "jump ripdoor")
		for i in 120: await physics_frame
		print("PROFILE at stage %d" % m.stage)
		t("hospital.debug_finish", func(): m.hospital.debug_finish(m))
		t("_leave_hospital", func(): m._leave_hospital())
		t("berserk add_clips", func(): m.BERSERK_SCRIPT.add_clips())
		t("riproom new+build", func():
			m.riproom = m.RIP_SCRIPT.new()
			m.riproom.set_meta("never_prune", true)
			m.street.add_child(m.riproom)
			m.riproom.build(m.street))
		t("riproom after_build", func(): m.riproom.after_build(m))
		t("nav.forget_box", func(): m.nav.forget_box(AABB(m.riproom.world(m.RIP_SCRIPT.RO + Vector3(-45, -2, -15)), Vector3(90, 130, 430))))
		t("start_riproom (rest)", func(): m.start_riproom())
	else:
		m.debug_command(1, "jump pilcstout")
		for i in 120: await physics_frame
		print("PROFILE at stage %d" % m.stage)
		t("outer new+build", func():
			m.outer_street = m.OUTER_STREET.new()
			m.outer_street.set_meta("never_prune", true)
			m.street.add_child(m.outer_street)
			m.outer_street.build(m.street))
		t("outer after_build", func(): m.outer_street.after_build(m))
		t("drop_rear_stub", func(): if m.school != null and m.school.has_method("drop_rear_stub"): m.school.drop_rear_stub())
		t("nav.forget_box", func(): m.nav.forget_box(AABB(m.outer_street.world(Vector3(-20, -14, 595)), Vector3(130, 40, 290))))
		t("premap_outer", func(): m.premap_outer())
		t("start_outer_street (rest)", func(): m.start_outer_street())
	for i in 10: await physics_frame
	quit(0)
