extends SceneTree
## 0.75.1: what the squad's gun handling (scripts/coop/squad_pose.gd) costs, per figure: four survivor figures with
## rifles, the modifier's own pose called directly (its weights held up: its clock is the wall's). In play a skeleton
## advanced by hand (figure.gd `_animate`) runs it in its deferred update at the end of the frame's process.
##   godot --headless --path game --script res://tests/squad_pose_bench.gd
## Prints SQUAD_POSE_BENCH {"ready_us": .., "aim_us": .., "reload_us": .., "vault_us": ..}: microseconds of one pose of
## one figure (in play each drawn squadmate is posed once a frame near, every 2nd-4th frame further off).
const SquadPose := preload("res://scripts/coop/squad_pose.gd")
const N := 400
var figs: Array = []

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

func act(flags: int, r_t := 0.0, r_len := 0.0) -> PackedFloat32Array:
	return PackedFloat32Array([flags, r_t, r_len, 0, 0, 0, 1, 0, 0])

## Microseconds per call of the modifier's own work (its script and the skeleton calls it makes), called directly.
func bench(a: PackedFloat32Array, aim: bool, mantle := false, extra := {}) -> float:
	var total := 0
	for f in figs:
		f.squad_act(a, true, .1, false)
	for i in N:
		for f in figs:
			var sp = f.squad_pose
			sp.w_upper = 1.0
			sp.w_aim = 1.0 if aim else 0.0
			# (0.84: the stance legs, the kneel, the cheek weld held up as asked.)
			for k: String in extra: sp.set(k, extra[k])
			if mantle:
				sp.mantle_t = .4
				sp._w_mantle = 1.0
			var t0 := Time.get_ticks_usec()
			sp._process_modification()
			total += Time.get_ticks_usec() - t0
	return float(total) / float(N * figs.size())

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	for i in 4:
		var fig = load("res://scripts/coop/figure.gd").new()
		world.add_child(fig)
		fig.setup("res://assets/characters/survivors/alex.glb", Vector3(i * 2.0, 0, 0), "Alex")
		fig.carry(true)
		figs.append(fig)
	await frames(10)
	# (Driven by hand here, as figure.gd's `_animate` drives them in play.)
	for f in figs:
		f.set_process(false)
		f._drive_by_hand(true)
	var D := SquadPose.F_DRAWN
	var out := {}
	bench(act(D), false)
	out["ready_us"] = snappedf(bench(act(D), false), .1)
	out["aim_us"] = snappedf(bench(act(D | SquadPose.F_AIM), true), .1)
	out["reload_us"] = snappedf(bench(act(D | SquadPose.F_RELOAD, 1.0, 2.4), false), .1)
	out["vault_us"] = snappedf(bench(act(D), false, true), .1)
	# 0.84: the worst of it: aimed down the sights (the cheek weld's solve) standing in the stance, and kneeling.
	var A := D | SquadPose.F_AIM | SquadPose.F_ADS
	out["ads_stance_us"] = snappedf(bench(act(A), true, false, {"w_ads": 1.0, "w_stand": 1.0, "mantle_t": -1.0, "_w_mantle": 0.0}), .1)
	out["kneel_us"] = snappedf(bench(act(A), true, false, {"w_ads": 1.0, "w_stand": 0.0, "w_kneel": 1.0, "mantle_t": -1.0, "_w_mantle": 0.0}), .1)
	var sp = figs[0].squad_pose
	out["posed"] = snappedf(sp.support_err, .001) > 0.0 or snappedf(sp.grip_err, .001) > 0.0
	print("SQUAD_POSE_BENCH ", JSON.stringify(out))
	quit()
