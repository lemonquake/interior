extends Node
## 0.77 (tests only): every frame of a walk, one row each, for the owner's "intensive FPS average check" from the
## hospital to the Rip Room's fifth floor (tests/playthrough.gd `--perf`). Marks at the lowest and highest priorities
## of the physics and process stages (as tests/frame_anatomy.gd) split each frame into physics scripts, the physics
## engine's step, process (scripts, animation, skeletons) and render (culling, draw submission, swap). With each row:
## where the player stands (place-local), the leg, the renderer's draw calls / objects / primitives, pipeline (shader)
## compiles this frame, and whether the test itself was busy (its own path flood or pictures: left out of the numbers).
##   rows: [t_ms, frame_ms, phys_scripts_ms, phys_engine_ms, process_ms, render_ms, steps, draws, objects, prims_k,
##          compiles, x, y, z, leg_index, busy, gpu_ms (the 3D view's own GPU time, a frame or two behind)]

var where: Callable
## True while a chapter board / loading screen covers the game (busy column 2: what a player waits through, apart).
var board: Callable
var legs: PackedStringArray = []
var leg := 0
var rows: Array = []
var on := false
var _busy := false
var _busy_seen := false
## (Frames after the test's own long frame are left out too: the physics steps it owed are run in them.)
var _busy_tail := 0
var _t0 := 0
var _f_start := 0
var _f_scripts := 0
var _f_engine := 0
var _f_render := 0
var _f_steps := 0
var _t_phys_start := 0
var _t_phys_end := 0
var _t_proc_start := 0
var _t_proc_end := 0
var _pending_engine := false
var _pending_render := false
var _compiles := 0

class Mark extends Node:
	var cb: Callable
	var phys := false
	func _init(callback: Callable, physics: bool, priority: int) -> void:
		cb = callback
		phys = physics
		if physics: process_physics_priority = priority
		else: process_priority = priority
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _physics_process(_d: float) -> void:
		if phys: cb.call()
	func _process(_d: float) -> void:
		if not phys: cb.call()

func _ready() -> void:
	name = "WalkSampler"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(Mark.new(_phys_start, true, -2147483647))
	add_child(Mark.new(_phys_end, true, 2147483647))
	add_child(Mark.new(_proc_start, false, -2147483647))
	add_child(Mark.new(_proc_end, false, 2147483647))

## Where the rows go: written as the walk goes (each leg), so a run cut short keeps what it measured.
var path := ""
var _written := 0

var _vp: RID

## The render share split: from the end of process to the renderer's start (deferred calls, nodes freed), the
## renderer's own draw (sync, culling, submission), and what is after it (the swap).
var _t_pre := 0
var _t_post := 0
var _f_flush := 0
var _f_draw := 0
var _f_tool := 0

## The test's own work in this frame (µs), taken off it by tools/walk_perf.py.
func add_tool(us: int) -> void:
	if us > 0: _f_tool += us

func _pre_draw() -> void:
	_t_pre = Time.get_ticks_usec()
	_f_flush += _t_pre - _t_proc_end

func _post_draw() -> void:
	_t_post = Time.get_ticks_usec()
	if _t_pre > 0: _f_draw += _t_post - _t_pre

func start() -> void:
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.frame_post_draw.connect(_post_draw)
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	if path != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_line(JSON.stringify({"legs": [], "cols": COLS}))
			f.close()
	_t0 = Time.get_ticks_usec()
	_compiles = _compile_count()
	on = true

func set_leg(n: String) -> void:
	flush()
	var i := legs.find(n)
	if i < 0:
		legs.append(n)
		i = legs.size() - 1
	leg = i

## The test's own work (its path flood, its pictures): the frames it runs in are marked and left out.
func busy(b: bool) -> void:
	_busy = b
	if b: _busy_seen = true

static func _compile_count() -> int:
	var n := 0
	for k in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
			Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(Performance.get_monitor(k))
	return n

func _phys_start() -> void:
	var now := Time.get_ticks_usec()
	if _pending_engine:
		_f_engine += now - _t_phys_end
		_pending_engine = false
	if _pending_render:
		_f_render += now - _t_proc_end
		_pending_render = false
	_t_phys_start = now

func _phys_end() -> void:
	var now := Time.get_ticks_usec()
	_f_scripts += now - _t_phys_start
	_f_steps += 1
	_pending_engine = true
	_t_phys_end = now

func _proc_start() -> void:
	var now := Time.get_ticks_usec()
	if _pending_engine:
		_f_engine += now - _t_phys_end
		_pending_engine = false
	if _pending_render:
		_f_render += now - _t_proc_end
		_pending_render = false
	_t_proc_start = now

func _proc_end() -> void:
	var now := Time.get_ticks_usec()
	# (Uncapped: the game sets its own frame cap when play starts, interior.gd `_play`.)
	if on and Engine.max_fps != 0: Engine.max_fps = 0
	if on and _f_start > 0:
		var c := _compile_count()
		var p := Vector3.INF
		if where.is_valid(): p = where.call()
		if not p.is_finite(): p = Vector3.ZERO
		rows.append([snappedf((now - _t0) / 1000.0, .01), snappedf((now - _f_start) / 1000.0, .001),
			snappedf(_f_scripts / 1000.0, .001), snappedf(_f_engine / 1000.0, .001), snappedf((now - _t_proc_start) / 1000.0, .001),
			snappedf(_f_render / 1000.0, .001), _f_steps,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
			snappedf(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0, .1),
			c - _compiles, snappedf(p.x, .1), snappedf(p.y, .1), snappedf(p.z, .1), leg,
			1 if (_busy or _busy_seen or _busy_tail > 0) else (2 if board.is_valid() and board.call() else 0),
			snappedf(RenderingServer.viewport_get_measured_render_time_gpu(_vp), .01), snappedf(_f_flush / 1000.0, .001),
			snappedf(_f_draw / 1000.0, .001), snappedf(_f_tool / 1000.0, .001)])
		_compiles = c
	if _busy or _busy_seen: _busy_tail = 3
	elif _busy_tail > 0: _busy_tail -= 1
	_busy_seen = _busy
	_f_start = now
	_f_scripts = 0
	_f_engine = 0
	_f_render = 0
	_f_steps = 0
	_f_flush = 0
	_f_draw = 0
	_f_tool = 0
	_t_proc_end = now
	_pending_render = true

const COLS := ["t", "ms", "phys_scripts", "phys_engine", "process", "render", "steps", "draws", "objects", "prims_k",
	"compiles", "x", "y", "z", "leg", "busy", "gpu", "flush", "draw", "tool"]

## The rows not yet written, appended; the legs' names go in a line of their own each time ({"legs": [...]}: the last wins).
func flush() -> void:
	if path == "" or _written >= rows.size(): return
	var f := FileAccess.open(path, FileAccess.READ_WRITE)
	if f == null: return
	f.seek_end()
	for i in range(_written, rows.size()): f.store_line(JSON.stringify(rows[i]))
	f.store_line(JSON.stringify({"legs": legs}))
	f.close()
	_written = rows.size()

func save(to := "") -> void:
	if to != "" and to != path:
		path = to
		_written = 0
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_line(JSON.stringify({"legs": legs, "cols": COLS}))
			f.close()
	flush()
