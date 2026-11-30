extends RefCounted
## 0.73: the Rip Room's sound (owner: very very quiet; footsteps, gunshots, hits, the radio all echo). While the squad
## is in it, every sound bus that carries what the squad does (guns, effects and steps, the infected, voices and the
## radio) gets a long reverb and two late echoes after whatever it already had, and the night's background is all but
## silenced. Effects are found again by name, so applying twice is harmless and leaving takes them all off.

const TAG := "rip_echo"
const LOUD := ["Guns", "Effects", "Zombies", "Voices"]
const HUSH := ["Background"]

static func apply(on: bool) -> void:
	for bus: String in LOUD + HUSH:
		var i := AudioServer.get_bus_index(bus)
		if i < 0: continue
		for k in range(AudioServer.get_bus_effect_count(i) - 1, -1, -1):
			var fx := AudioServer.get_bus_effect(i, k)
			if fx != null and fx.resource_name == TAG: AudioServer.remove_bus_effect(i, k)
		if not on: continue
		if bus in HUSH:
			var quiet := AudioEffectAmplify.new()
			quiet.resource_name = TAG
			quiet.volume_db = -26.0
			AudioServer.add_bus_effect(i, quiet)
			continue
		var verb := AudioEffectReverb.new()
		verb.resource_name = TAG
		verb.room_size = .9
		verb.damping = .22
		verb.spread = 1.0
		verb.hipass = .12
		verb.predelay_msec = 70.0
		verb.predelay_feedback = .35
		verb.dry = 1.0
		verb.wet = .32 if bus != "Voices" else .24
		AudioServer.add_bus_effect(i, verb)
		var echo := AudioEffectDelay.new()
		echo.resource_name = TAG
		echo.dry = 1.0
		echo.tap1_active = true
		echo.tap1_delay_ms = 260.0
		echo.tap1_level_db = -11.0
		echo.tap1_pan = -.3
		echo.tap2_active = true
		echo.tap2_delay_ms = 610.0
		echo.tap2_level_db = -18.0
		echo.tap2_pan = .35
		echo.feedback_active = false
		AudioServer.add_bus_effect(i, echo)
