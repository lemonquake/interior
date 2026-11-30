extends "res://tests/spike_trace.gd"
## 0.81 (tests only): where the scripts' time goes on average, per part of the tree (spike_trace's markers, every frame
## summed instead of the long ones printed). `dump(label, frames)` prints the biggest parts of process and physics.
var sums := {}
var stage_sums := {"process": 0.0, "physics": 0.0}
var counts := {"process": 0, "physics": 0}

func _report(t0: int, stamps: PackedInt64Array, stage: String) -> void:
	var now := Time.get_ticks_usec()
	stage_sums[stage] += (now - t0) / 1000.0
	counts[stage] += 1
	var order: Array = []
	for i in stamps.size():
		if stamps[i] > 0: order.append([stamps[i], i])
	order.sort()
	var prev_t := t0
	for e in order:
		var key: String = stage + " " + labels[e[1]]
		sums[key] = float(sums.get(key, 0.0)) + (e[0] - prev_t) / 1000.0
		prev_t = e[0]
	var key2: String = stage + " (end)"
	sums[key2] = float(sums.get(key2, 0.0)) + (now - prev_t) / 1000.0

func reset() -> void:
	sums.clear()
	stage_sums = {"process": 0.0, "physics": 0.0}
	counts = {"process": 0, "physics": 0}

func dump(label: String) -> void:
	var rows := []
	for k in sums:
		var stage := str(k).split(" ")[0]
		rows.append([float(sums[k]) / maxf(1, counts[stage]), k])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("PROFILE %s: process %.2f ms/frame (%d), physics %.2f ms/step (%d)" % [label, stage_sums.process / maxf(1, counts.process), counts.process, stage_sums.physics / maxf(1, counts.physics), counts.physics])
	for r in rows.slice(0, 22): print("PROFILE   %6.3f  %s" % [r[0], str(r[1]).left(150)])
