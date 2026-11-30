extends SceneTree
## 0.84: the cheek weld's solve for a few long guns (flex, cant, the eye's offset from the rear sight before the butt
## slides): WELD lines.
const SquadPose := preload("res://scripts/coop/squad_pose.gd")
const Holds := preload("res://scripts/coop/gun_holds.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var fig = load("res://scripts/coop/figure.gd").new()
	root.add_child(fig)
	fig.setup("res://assets/characters/survivors/alex.glb", Vector3.ZERO, "Alex")
	for id in ["ar15", "bastion_s17", "ironside_m37", "bolt338", "stinger_mp7"]:
		fig.carry_weapon(id)
		for i in 60:
			fig.pose("idle")
			fig.squad_act(PackedFloat32Array([SquadPose.F_DRAWN | SquadPose.F_AIM | SquadPose.F_ADS, 0, 0, 0, 0, 0, 1, 0, 0, -1, 0, 0, Holds.index_of(id), -1, 0]), true, 0.0, false)
			await process_frame
		var sp = fig.squad_pose
		var k: Dictionary = fig.gun_kit
		print("WELD %s flex %.2f cant %.2f off (%.3f, %.3f) eye_err %.3f butt %.3f sight %s butt_pt %s" % [id, sp.weld_debug.x, sp.weld_debug.y, sp.weld_debug.z, sp.weld_debug.w, sp.eye_err, sp.butt_err, k.sight, k.butt])
	quit()
