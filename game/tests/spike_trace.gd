extends Node
## 0.75.1 (tests only): which part of the scene tree a long frame's process stage went to.
## A marker node is put last under every node down to DEPTH levels (nodes with more than WIDE children are not gone
## into); markers run in tree order with the nodes, so the time between one marker and the next is the processing of
## what lies between them in the tree. When a frame's process stage runs over LONG_MS, the biggest gaps are printed:
##   INTERIOR_SPIKE_TRACE {"ms": total, "gaps": [[ms, "after <marker>", "up to <marker>"], ...]}
const DEPTH := 6
const WIDE := 120
const CAP := 4000
const LONG_MS := 30.0
## (0.77: tests may set it lower.)
var long_ms := LONG_MS

var marks: Array[Node] = []
var labels: PackedStringArray = []
var times := PackedInt64Array()
## 0.77: the physics stage too (each node's _physics_process, in the same tree order).
var ptimes := PackedInt64Array()
var _pt0 := 0
var _t0 := 0
var on := false
var traces: Array = []

class Mark extends Node:
	var i := 0
	var t
	func _init(tracer, index: int, priority: int) -> void:
		t = tracer
		i = index
		name = "__spike_mark"
		process_priority = priority
		process_physics_priority = priority
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _process(_d: float) -> void:
		if i < 0: t._begin()
		elif i == 1 << 30: t._end()
		else: t.times[i] = Time.get_ticks_usec()
	func _physics_process(_d: float) -> void:
		if i < 0: t._pbegin()
		elif i == 1 << 30: t._pend()
		else: t.ptimes[i] = Time.get_ticks_usec()

func _ready() -> void:
	name = "SpikeTrace"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(Mark.new(self, -1, -2147483647))
	add_child(Mark.new(self, 1 << 30, 2147483647))

func arm(top: Node) -> void:
	disarm()
	_walk(top, 0)
	times.resize(marks.size())
	times.fill(0)
	ptimes.resize(marks.size())
	ptimes.fill(0)
	on = true

func _walk(n: Node, depth: int) -> void:
	if marks.size() >= CAP or n == self:
		return
	var kids := n.get_children()
	if depth < DEPTH and kids.size() <= WIDE:
		for c in kids:
			_walk(c, depth + 1)
	if kids.is_empty() and depth > 1:
		return
	var m := Mark.new(self, marks.size(), 0)
	marks.append(m)
	labels.append(str(n.get_path()).replace("/root/", ""))
	n.add_child(m, false, Node.INTERNAL_MODE_BACK)

func disarm() -> void:
	on = false
	for m in marks:
		if is_instance_valid(m):
			m.get_parent().remove_child(m)
			m.free()
	marks.clear()
	labels.clear()

func _begin() -> void:
	_t0 = Time.get_ticks_usec()
	if on:
		times.fill(0)

func _pbegin() -> void:
	_pt0 = Time.get_ticks_usec()
	if on:
		ptimes.fill(0)

func _pend() -> void:
	if not on:
		return
	_report(_pt0, ptimes, "physics")

func _end() -> void:
	if not on:
		return
	_report(_t0, times, "process")

func _report(t0: int, stamps: PackedInt64Array, stage: String) -> void:
	var now := Time.get_ticks_usec()
	var total := (now - t0) / 1000.0
	if total < long_ms:
		return
	var order: Array = []
	for i in stamps.size():
		if stamps[i] > 0:
			order.append([stamps[i], i])
	order.sort()
	var gaps: Array = []
	var prev_t := t0
	var prev_label := "(start of process)"
	for e in order:
		gaps.append([(e[0] - prev_t) / 1000.0, prev_label, labels[e[1]]])
		prev_t = e[0]
		prev_label = labels[e[1]]
	gaps.append([(now - prev_t) / 1000.0, prev_label, "(end of process)"])
	gaps.sort_custom(func(a, b): return a[0] > b[0])
	var top: Array = []
	for g in gaps.slice(0, 6):
		top.append([snappedf(g[0], .1), g[1], g[2]])
	var row := {"stage": stage, "ms": snappedf(total, .1), "marks": marks.size(), "gaps": top}
	traces.append(row)
	print("INTERIOR_SPIKE_TRACE ", JSON.stringify(row))
