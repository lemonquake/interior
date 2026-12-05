class_name InteriorQuickSound
extends RefCounted
## 0.91: short sounds started many times a second (shots, impacts, wounds, the infected's and the fighters' cries)
## kept as plain samples. Starting an Ogg Vorbis sound sets up its decoder every time it plays: 0.5 ms on the main
## thread for each shot heard and each wound (two a wound), and a 12 v 12 fight starts dozens a second. The same
## sound decoded once (the engine's own decoder, at the engine's own mix rate) and kept as a WAV starts in 0.002 ms.
## Long or looping sounds are left as they are. What is heard is the same sound.

const MAX_SECONDS := 4.0
static var _done := {}
## 1.01: the Ogg kept as well. With only the sample held the Ogg was freed after the call, and every `load()` of it read
## the file again (0.66 ms each of a Flyer swarm's wingbeats): now it is the loader's cached copy.
static var _kept := {}

## `s` as a sample when it is a short Ogg Vorbis sound; else `s` itself. Kept by its path: made once a game.
static func of(s: AudioStream) -> AudioStream:
	if s == null or not s is AudioStreamOggVorbis: return s
	var key := s.resource_path if s.resource_path != "" else str(s.get_instance_id())
	if _done.has(key): return _done[key]
	var out: AudioStream = s
	var ogg := s as AudioStreamOggVorbis
	var length := s.get_length()
	if not ogg.loop and length > 0.0 and length <= MAX_SECONDS:
		var made := _sample(s, length)
		if made != null: out = made
	_done[key] = out
	_kept[key] = s
	return out

static func _sample(s: AudioStream, length: float) -> AudioStreamWAV:
	var rate := int(AudioServer.get_mix_rate())
	var pb := s.instantiate_playback()
	if pb == null: return null
	pb.start(0.0)
	var frames: PackedVector2Array = pb.mix_audio(1.0, int(ceil(length * rate)) + 32)
	if frames.is_empty(): return null
	# (One channel when both are the same, looked at every 97th frame: most of these were recorded in one.)
	var mono := true
	for i in range(0, frames.size(), 97):
		if absf(frames[i].x - frames[i].y) > .0001:
			mono = false
			break
	# A WAV of 32-bit floats in memory, read by the engine's own WAV reader into 16-bit samples.
	var pcm := frames.to_byte_array()
	var wav := PackedByteArray()
	wav.resize(44)
	wav.encode_u32(0, 0x46464952)
	wav.encode_u32(4, 36 + pcm.size())
	wav.encode_u32(8, 0x45564157)
	wav.encode_u32(12, 0x20746d66)
	wav.encode_u32(16, 16)
	wav.encode_u16(20, 3)
	wav.encode_u16(22, 2)
	wav.encode_u32(24, rate)
	wav.encode_u32(28, rate * 8)
	wav.encode_u16(32, 8)
	wav.encode_u16(34, 32)
	wav.encode_u32(36, 0x61746164)
	wav.encode_u32(40, pcm.size())
	wav.append_array(pcm)
	return AudioStreamWAV.load_from_buffer(wav, {"force/mono": mono, "compress/mode": 0, "edit/trim": false, "edit/normalize": false, "edit/loop_mode": 0})
