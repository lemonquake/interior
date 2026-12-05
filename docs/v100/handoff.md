# 1.00 handoff: the infected's step in native code (GDExtension), and the renderer on its own thread

The task (2026-12-05, from the 0.98 session): make the infected's per-physics-step script work in Survive the Night
faster by moving its maths into a GDExtension (C++), with every result kept identical; the GDScript path stays and is
used wherever the extension is not loaded (the Android APK: no NDK on this machine); prove the results identical with
a test in the mission suite; measure it same-run; suite, EXE, this handoff. Not published (that waits for the owner's
"build it"). The owner also asked for 2-3 more techniques for smoothness and frame rate that keep all the gore and
physics, written up for later: `next-perf-techniques.md` beside this. Then the owner asked for "more powerful ways
to boost this game's performance without sacrificing anything": the separate render thread was found to be held back
by a per-frame question to the renderer, fixed, measured across the whole game and switched on for Windows (section 9).

**Headline (PC, High, 1920x1080, measured).** Night 10 with the swarm: median 63-67 → 111-186 fps, 1% low 31-36 →
55-62, frames over 25 ms 73-148 → 1-7 a run. The whole squad run (63 places): no place under 100 fps median (7
before), the slowest 84.5 → 109.7, the typical place 167 → 263. Nothing in the simulation changed.

Work and logs: `work/v100/` (perf/, native_same*.log, suite/, sv.sh, svprof.sh, prof_wrap.gd, prof_table.py).

Nothing was cut: every infected keeps its hit boxes, ragdoll, wounds and cut limbs; AI tick rates, the physics rate
and blood amounts are as they were. `move_and_slide`, the hit boxes, the ragdolls and the AI's decisions are not
touched: the native code gives the same answers to the same questions, to the bit.

## 1. What runs native now

| GDScript (kept, the fallback) | Native (`HordeNative`, native/horde/src/horde.cpp) | Faster (same input, measured) |
|---|---|---|
| `zombie_nav.gd` `_search` (the A* way-search; now `_search_gd`) | `nav_search` | 6.4x |
| `build.gd` `field_start` / `field_step` (the way-in field) | `field_start` / `field_step` | 7.0x (a whole field) |
| `build.gd` `edge_cost` | `edge_cost` | 2.4x |
| `defences.gd` `lure_near` (the floodlights' lure) | `lure_near` (with its own `lamp_on` inside) | 2.0x |

Each GDScript function hands over at its top when the library is loaded (`if HordeN.native != null: return
HordeN.native...`) and otherwise runs its own body, unchanged. A field started on one side finishes on that side
(`build.gd` `_f_native`).

Line-for-line ports, not rewrites: the same heap order, the same ground reads (cached cells first, then `_floor` through
the GDScript, so the probe count and cache are shared), the same deadline checks (every second expanded cell and after
new ground), the same `_nudge` and rounding on the way back, the same edge-cost cache keys (`"e%d,%d,%d,%d,%d"`), the
same gate and low-wall rules. Exactness comes from: MSVC `/fp:precise` (no fused multiply-add), GDScript's own types
(scalars double, `Vector3` components 32-bit float, the field kept in a `PackedFloat32Array` and compared as double as
GDScript does), the engine's maths through `UtilityFunctions` (the same `sin`, `atan2`, `roundi`).

**Kept in GDScript, on purpose:**
- `defences.gd` `lamp_on`: 1.39 µs either way (measured). It is a few Dictionary and member reads; C++ reads them
  through the same lookups. The native lure uses its own copy (tested equal to it).
- `figure.gd` `chase()`: the profile (`work/v100/perf/prof_base.log`, `prof_table.py`) has its own GDScript at ~17 µs
  a call, mostly reads and writes of the figure's members and engine calls (`move_and_slide` 41-47 µs is the engine and
  untouchable). Its maths-heavy part, the way-search, is native now. A C++ chase reading the figure's members would cost
  what GDScript costs (the `lamp_on` result). The real gain needs the infected's step state to live native: that is
  technique 3 in `next-perf-techniques.md`, with its design and identity harness.

## 2. Files

- `native/horde/` (new): `SConstruct` (godot-cpp's SConstruct, `/fp:precise`, output to `game/bin/`),
  `src/horde.h`, `src/horde.cpp` (634 lines), `src/register_types.cpp`. `native/.gitignore` keeps SCons outputs out.
- `tools/build_native.py` (new): `python -I tools/build_native.py [--clean]`: clones godot-cpp at the pinned commit
  (`8f5fd84de8d5f533c5f72bb438e9e5cb8b029137`, `api_version=4.7`) into `.local/godot-cpp`, makes a venv with SCons
  (`.local/tools/scons-venv`), builds `platform=windows target=template_release arch=x86_64`, removes `.lib`/`.exp`.
  MSVC 14.51 (Visual Studio 2026) on this machine. A first build takes several minutes (godot-cpp's bindings).
- `game/bin/horde.gdextension` + `horde.windows.template_release.x86_64.dll` (335 KB, the release build used by both the
  editor and exports; `reloadable = false`).
- `game/.godot/extension_list.cfg`: lists the extension (the editor writes it; headless test runs need it present).
- `game/scripts/horde_native.gd` (new): the holder. `native` is the library or null (`--no-native`, not loaded);
  `use(on)` switches for tests and the A/B.
- `game/scripts/zombie_nav.gd`, `game/scripts/coop/survive/build.gd`, `game/scripts/coop/survive/defences.gd`: the
  hand-overs.
- `game/tests/native_same.gd` (new) + its row in `tools/run_mission_suite.py`.
- `game/tests/survive_perf.gd`: `--ab=native` (on = native as the game runs, off = GDScript).
- `game/export_presets.cfg`: Android excludes `bin/*` (no Windows DLL in the APK; the APK runs the GDScript).

## 3. Proved the same (`tests/native_same.gd`, in the suite)

`godot --headless --fixed-fps 60 --path game --script res://tests/native_same.gd [-- --siege=45]`. A Survive game with
the perf test's base (walls of every kind, floodlights, stair towers, the gate, the second line; 84 pieces, 5 lamps).
Each question asked both ways in one frame, compared exactly:

- edge costs: 2112 edges, built and worn (a third of the pieces at 30%, a gate open): 0 differ.
- the way-in field: 6 sets of targets (the squad, random), 6534 cells, built and worn: 0 differ (and the edge caches equal).
- the lure: 400 places at night, worn, a lamp off, the blackout; `lamp_on` at the 0.29/0.3/0.31 dusk edge: 0 differ.
- the way-search: 240 searches (226-229 over 20 points, ~158,000 cells), either side first, short limits, shut cells:
  0 differ, and the second side read no new ground (both read the same cells). Out of time (a deadline already past):
  the same cell, the same answer. The whole `path`: 0 differ.
- **a real night**: night 10's siege on the worn base for 45 s, the base hit through the game's own `damage_piece`
  (14% worn, 8 of 83 pieces broken mid-night), up to 48 infected: from where the infected stood each frame, 4,854
  lure questions, 4,854 way-searches (1.5 million cells), 68 fields (74,052 cells), 48,576 edge costs: **0 differ**.

`NATIVE_SAME PASS: 15 checks, 0 failed` (work/v100/native_same6.log).

## 4. Measured

Same-run A/B, `tests/survive_perf.gd --mix --wave=10 --flyers --profile --tick-profile --ab=native` (PC Forward+, High,
1920x1080, six legs alternating off/on; `work/v100/perf/ab_native`, `ab_native2`):

| | physics-step scripts | median fps | 1% low | draw calls |
|---|---|---|---|---|
| run 1 off / on | 6.26 / 5.82 ms (−0.44) | 62.1 / 63.3 | 30.4 / 32.1 | 858 / 931 |
| run 2 off / on | 6.17 / 5.69 ms (−0.48) | 64.6 / 62.3 | 31.7 / 33.6 | 862 / 984 |

The physics-step script time falls ~7.5% in both runs and the 1% low rises in both. The median moves inside the noise:
in run 2 the native half drew 14% more (what was on screen in those legs), and its median fell for that, not for the
scripts. Baseline profile (night 10, before): median 61.2, 1% low 29.3, scripts 6.30 ms a step.

## 5. Checks and builds

- **The mission suite with the native step** (before the render thread; `work/v100/suite_all.log`): 74 of 76. The two
  failures, `survive_waves` and `survive_stalkers`, were rerun alone with the extension and with `--no-native`
  (`work/v100/rerun/`): `survive_waves` passed both ways; `survive_stalkers` failed with `--no-native` as well (two
  checks on a Flyer's knockback) and passed twice with the extension: a timing flake in the test, not the native code.
- **The mission suite on the new default** (separate render thread on Windows; `work/v100/suite_rt_all.log`,
  `work/v100/suite_rt/`): 74 of 76, `survive_waves` and `survive_stalkers` among the passes. The two failures:
  - `phone_coop` crashed: OpenGL on its own render thread (section 9.2). Its row and `crowd_check_phone` now run with
    `--render-thread safe`; boot's guard covers a PC that falls back to OpenGL. Rerun through the suite tool:
    `crowd_check_phone` ok; `phone_coop` failed once on "touch controls up in the squad game" (a timing check), then
    passed three runs of three (`work/v100/suite_rt2`, `suite_rt3_*`).
  - `survive_extras` failed "it fell on them" in every separate-mode run: a test timing fault (section 9.2), fixed in
    the test; now 30 of 30 in both modes, three runs.
- `native_same` passes in both suite runs.
- **Export** (`python -I tools/export_windows.py`, `work/v100/export_100.log`): `builds/windows/Interior.exe` 1.00.0
  (`project.godot` `config/version`, `export_presets.cfg` file and product versions, Android `version/code=100`,
  `version/name="1.00.0"`), `Interior.pck`, `horde.windows.template_release.x86_64.dll` beside them, and
  `Sleep-1.00.0-windows.zip` (1.85 GB, the DLL inside). The EXE's own start-up report: menu on screen at 2.6 s, menu
  ready at 28.9 s (0.98's: 2.5 s and 29.9 s). It runs with the separate render thread (its log shows the engine's
  Separate-only messages). **Not published**: that waits for the owner's word.
- **Not done**: the owner's full playthrough of the EXE with the render thread on (0.97's condition for it), the APK
  (not exported: phones are unchanged in behaviour apart from the version), the hospital/Rip Room walk
  (`tests/playthrough.gd --perf`) on the new default (the whole-run sweep covers those places).

## 6. On-screen strings added

None. (boot.gd's guard prints one line to the log only: `BOOT render thread: OpenGL, the old way written to ...`.)

## 7. Gotchas

- Headless runs load extensions only from `game/.godot/extension_list.cfg`; the editor writes it, a fresh checkout's
  tests need it (it is in `.godot/`, which is not in git).
- Tests that compare a way-search both ways must let both read the same ground: the first search reads new cells (ray
  probes) and a search out of time also stops after reading new ground, so the deadline comparison runs an untimed
  search first.
- Godot passes a GDScript `float` as double and a `Vector3`'s components as float32: keep the C++ types the same, or
  answers differ in the last bit.
- `CPUParticles3D` draws from the global random generator as it emits (checked in 4.7.2), so the scripts' random
  sequence depends on frame timing: the game is not frame-exact deterministic, and a two-process replay would not
  prove identity. Hence the one-process, both-ways design of the test.
- Rebuilding godot-cpp from a different SConstruct path rebuilds it all (minutes); always build through
  `tools/build_native.py`.
- No Android NDK here: the APK carries no extension (`bin/*` excluded) and runs the GDScript. To build for phones,
  install the NDK, add `platform=android arch=arm64` to `build_native.py` and `android.*` lines to the `.gdextension`,
  take `bin/*` out of the Android exclude filter, and run `native_same` on the device build.
- **The render thread (section 9).** Any `RenderingServer` getter, `Performance` render monitor, `get_image()` or
  `surface_get_arrays` waits for the render thread: never one a frame. `--render-thread single` is not a mode (use
  `safe`). OpenGL with the separate thread can crash in 4.7.2. `OS.get_cmdline_args()` leaves out
  the engine's own arguments (`--path`, `--rendering-method`, `--render-thread`). Under `--fixed-fps`, a faster frame
  rate runs game time ahead of the wall clock: a test that waits by game time for something that happens on the wall
  clock (`Time.get_ticks_msec`) breaks when frames get faster (survive_extras' barrage). Test boot's restart without
  `timeout`: the console wrapper (`..._console.exe`) stays up while the instance it led to runs, so under `timeout` a
  restart looks like a hang (whether `quit()` with `set_restart_on_exit` would have worked was not settled; the guard
  uses `OS.create_process` and `OS.kill`, tested).

## 8. What is next

`next-perf-techniques.md`, now in this order: **the native horde** (the infected's step state and loop in C++): with
the draw off the main thread, the frames that carry the 60 Hz physics step set the 1% low (section 9.4), and this is
what makes the step cheaper. Beside it, a native profiler's look at the ~3.9 ms of engine work around the step. Then
**zero-allocation gore** (pooled hit and death nodes) for the fights' spikes. The threaded frame is done (section 9);
its last condition is the owner's playthrough of the EXE.

## 9. The separate render thread, switched on (Windows)

The owner, after the native step: "continue and find more powerful ways to boost this game's performance without
sacrificing anything. All the other zombie games have at least 100+ FPS consistently all across the board, so why
can't we do it when they are also using Godot?"

### 9.1 What was wrong

The frame was CPU-bound on the main thread (night 10: the card 4-5 ms, the frame ~16 ms), and the renderer's CPU side
(culling, draw lists, ~6 ms) ran on that same thread after the scripts. Godot can draw on its own thread
(`--render-thread separate`), but 0.97 measured only +5-7% median with it. The reason, found now: **the game asked the
renderer a question every frame**. `scripts/performance.gd` (the adaptive render scale) read the card's time with
`RenderingServer.viewport_get_measured_render_time_gpu` each frame, and the perf harnesses read draw-call and object
counts each frame. Every getter that returns a value makes the main thread wait for the render thread to finish all
queued work, which removes the overlap every frame.

### 9.2 What changed

- `game/project.godot`: `rendering/driver/threads/thread_model.windows=2` (Separate) in `[rendering]`. Windows only;
  Android keeps its thread model. The engine prints its "experimental" warning at start.
- `game/scripts/performance.gd`: the scaler reads the card's time four times a second (`_gpu_since`), not every
  frame. It still takes a 0.5 s mean and makes one decision a second, as before.
- `game/tests/survive_perf.gd`: the renderer counters are read every 30th frame. New in it: `by_steps` in
  SURVIVE_PERF_ANATOMY (frames grouped by how many physics steps they carried, counter-reading frames apart), `--ab=gpuread`
  (the scaler's reads on or off by leg), and the camera's slow turn by time, not by frame. A faster run had been turning
  further and looking at a different siege.
- `game/tests/coop_perf_sweep.gd`: the renderer counters are read every 30th frame.
- `game/tests/_rt_tex_probe.gd` (diagnostic, new): which texture work raises the engine's empty-image error.
- **OpenGL stays on one thread.** Godot 4.7.2 with OpenGL on its own render thread crashed in the suite (`phone_coop`
  on a PC: `FATAL: Index p_index = 0 is out of bounds`). A PC with neither Vulkan nor
  D3D12 falls back to OpenGL by itself, so:
  - `game/project.godot`: `application/config/project_settings_override="user://render_thread.cfg"`, a per-PC
    settings file read at start (missing on most PCs; no error when missing, checked).
  - `game/scripts/boot.gd` `_render_thread_guard()`, first thing in boot: on Windows, on OpenGL, with the separate
    thread in effect, it writes `driver/threads/thread_model.windows=1` into that file, starts the game again with
    `--rendering-method gl_compatibility` (and `--path` from the editor binary), and ends its own process at once
    (`OS.kill`; nothing is loaded or saved yet, and no engine shutdown on OpenGL with the separate thread is needed).
    From then on that PC starts the old way. A start on Vulkan or D3D12
    removes the file (that start still runs the old way; the next is separate). Nothing on screen. Tested: OpenGL with
    no file → file written, new instance up, first one gone; OpenGL with the file → old way, no action; Vulkan with the
    file → old way, file removed; Vulkan again → separate (`work/v100/rerun_rt/guard_*.log`).
  - `tools/run_mission_suite.py`: the two OpenGL rows (`phone_coop`, `crowd_check_phone`) run with `--render-thread
    safe`, as phones do (tests start at `main.tscn`, not through boot's guard).
  - `AGENTS.md`: the phone-mode command gains `--render-thread safe`; a new rule under the NOW standard: no renderer
    questions in per-frame code.
- `game/tests/survive_extras.gd`: the barrage check waits until the shells are down (`wait_until(... _shells.is_empty()
  ...)`). The shells land on the wall clock (`extras.now()`), and under `--fixed-fps 60` the test's 6.3 s of game time
  was 2.7 s of wall clock in the old mode (two of eight shells down) and 1.6 s on the separate thread (none down: "it
  fell on them (4 of 4 left)", three runs of three). A test timing fault the faster frames exposed; in play, game time
  is the wall clock. Now 30 of 30 in both modes.

The way back: `Interior.exe --render-thread safe`. Without a command line, put an `override.cfg` beside `Interior.exe`
with `[rendering]` on one line and `driver/threads/thread_model.windows=1` on the next. To undo it for good, remove the
line from `project.godot` and export again.

### 9.3 Measured

**Night 10 with the swarm** (`survive_perf.gd --mix --wave=10 --flyers`, PC Forward+, High, 1920x1080; interleaved
runs, `work/v100/perf/rt_*`, `anat_*`):

| | median fps | 1% low | p99 ms | frames over 25 ms |
|---|---|---|---|---|
| safe (as before), 4 runs | 63.2 / 67.0 / 64.5 / 63.9 | 35.8 / 34.2 / 33.5 / 31.5 | 27.9-31.7 | 97 / 73 / 116 / 148 |
| separate, 6 runs | 111.2 / 181.3 / 179.9 / 185.0 / 169.1 / 138.4 | 55.4 / 59.1 / 61.7 / 58.0 / 55.0 / 56.1 | 16.2-18.2 | 1 / 7 / 2 / 3 / 6 / 2 |

The median's spread in separate mode comes from where the camera looks: frames are no longer main-thread bound
unless they carry a physics step. Survive's load time is unchanged (ready in 1.28-1.37 s against 1.31-1.55 s).

**The scaler's reads** (`--ab=gpuread`, same run): off 195.7 / on 169.3 median, 1% low 60.5 / 60.5, draws 896 / 891.
The 1% low is identical. The median gap is the legs' view (the A/Bs swing like this); one read per 0.25 s
costs nothing that can be measured, so it stays.

**The whole squad run, place by place** (`coop_perf_sweep.gd`, PC High 1920x1080, `work/v100/sweep/`): 63 places,
**before → after**:

| | before (safe) | after (separate) |
|---|---|---|
| slowest place's median | 84.5 fps (floor2) | 109.7 fps (floor2) |
| places under 100 fps median | 7 | 0 |
| places under 144 fps median | 25 | 6 |
| median of the places' medians | 167.4 | 263.4 |
| lowest 1% low | 39.7 | 51.1 |
| places with 1% low under 60 | 4 | 1 |
| per-place median gain | | 1.44x (0.96x-2.33x) |

The full table is in section 9.7. "Worst ms" (one frame in 3 s) rose at a few places (floor4 61.5, field 37.7, sneak
32.3) and fell at others (outerstation 59.6 → 11.6, ripmez 27.8 → 5.6). One frame in a 3 s window is noise in this
sweep; the 1% low, which rose almost everywhere, is the reliable measure.

### 9.4 What is left between this and a steady 100+: the physics step

The frame anatomy at night 10 (`work/v100/perf/anat_sep2.log`, `by_steps`):

| frames | share | median ms | p99 ms | physics-step scripts |
|---|---|---|---|---|
| without a physics step | 49% | 4.59 (218 fps) | 7.7 | 0 |
| with one step | 51% | 11.53 (87 fps) | 18.8 | 5.44 ms |

The 1% low (~56-60 fps) is set by the frames that carry the 60 Hz step: 5.4 ms of the host's scripts (each infected's
chase and `move_and_slide`, the lure, the Flyers, the squad AI) and ~3.9 ms of engine work around the step. That
engine work is Jolt's body-state callbacks for the ragdolls and hit boxes (`flush_queries`) and the transform flush;
splitting it further needs a native profiler. Neither the AI's rate nor the physics rate may change, so the step has
to get cheaper. That means technique 3 (the native horde) in `next-perf-techniques.md`, plus a look inside the engine
part with a profiler.

### 9.5 Tried and not adopted

- **Physics on its own thread** (`physics/3d/run_on_separate_thread`, a temporary `override.cfg`): 8,634 script
  errors in one night (`work/v100/perf/physthread.log`). The game ray-casts from per-frame code
  (`surfaces.gd` `seen_ray` and others), and with the physics on its own thread the space can only be queried during the
  step. Moving those queries would change when the game sees things, so it is not a same-result change.
- `rendering/limits/spatial_indexer/threaded_cull_minimum_instances`: already 1000 here, and the scenes have more
  instances than that, so culling is already threaded.

### 9.6 Checks

- The engine's `_texture_2d_update: p_image is empty` error appears 3-9 times a run in separate mode only, at boot and
  when the squad comes in, after a font loads. No game script calls that engine path (checked); the likely source is
  the engine's font glyph cache. A probe (`tests/_rt_tex_probe.gd`) with labels, game fonts, gradients, noise, image
  updates, Label3D and rich text raises none. The same HUD screen in both modes (night 10: the timer, "BOSS FLYER",
  the markers and distances, chat, the hint, ammo, salvage) shows every string with the same glyphs.
- `frame_pre_draw` / `frame_post_draw` are emitted on the main thread in 4.7.2 separate mode (probe), so gun.gd's
  `await RenderingServer.frame_post_draw` and the crowd's clock are safe.
- The project setting is honoured: with no `--render-thread` argument, Godot starts in Separate mode on Windows
  (the probe log prints the warning).
- The mission suite on the new default: see section 5.
- Survive's load time and the HUD: unchanged (above).

### 9.7 The sweep, place by place (before → after)

`python -I tools/sweep_table.py work/v100/sweep/sweep_separate.log work/v100/sweep/sweep_safe.log --md`. Render,
physics scripts, process and physics engine are ms a frame from `tests/frame_anatomy.gd`.

| place | fps | 1% low | worst ms | draws | objects | render | phys scripts | process | phys engine |
|---|---|---|---|---|---|---|---|---|---|
| go courtyard | 121.7 -> 202.3 | 81.8 -> 98.8 | 13.7 -> 11.7 | 1168 -> 1165 | 1374 -> 1369 | 5.44 -> 2.71 | 0.67 -> 0.41 | 1.8 -> 1.6 | 0.45 -> 0.32 |
| go bridge | 116.1 -> 134.5 | 77.7 -> 99.7 | 14.8 -> 20.5 | 1617 -> 1594 | 1976 -> 1953 | 5.97 -> 4.54 | 0.64 -> 0.57 | 1.6 -> 1.81 | 0.33 -> 0.29 |
| go farbank | 115.3 -> 125.5 | 82.1 -> 88.0 | 13.1 -> 13.9 | 1580 -> 1579 | 1909 -> 1909 | 5.82 -> 4.98 | 0.65 -> 0.69 | 1.46 -> 1.67 | 0.31 -> 0.32 |
| go warrengate | 185.1 -> 183.4 | 111.0 -> 123.7 | 10.7 -> 10.7 | 710 -> 686 | 901 -> 1080 | 3.99 -> 3.04 | 0.42 -> 0.48 | 1.31 -> 1.55 | 0.21 -> 0.23 |
| go plankbridge | 200.7 -> 261.0 | 107.0 -> 147.0 | 10.7 -> 7.5 | 392 -> 368 | 515 -> 553 | 3.44 -> 2.27 | 0.43 -> 0.34 | 1.25 -> 1.26 | 0.19 -> 0.14 |
| go dodonghouse | 173.3 -> 176.0 | 105.9 -> 122.7 | 10.1 -> 10.1 | 758 -> 735 | 896 -> 948 | 4.26 -> 3.31 | 0.52 -> 0.51 | 1.34 -> 1.5 | 0.23 -> 0.22 |
| jump ramp | 100.3 -> 118.4 | 71.6 -> 84.9 | 15.7 -> 12.9 | 2532 -> 2286 | 2697 -> 2441 | 6.79 -> 5.68 | 0.74 -> 0.75 | 1.49 -> 1.67 | 0.37 -> 0.36 |
| jump gate | 109.7 -> 153.4 | 69.8 -> 98.7 | 16.1 -> 11.4 | 2426 -> 2124 | 2674 -> 2361 | 6.52 -> 4.15 | 0.72 -> 0.53 | 1.43 -> 1.44 | 0.38 -> 0.26 |
| jump storeroad | 85.2 -> 168.9 | 52.9 -> 107.4 | 20.0 -> 12.0 | 2584 -> 2311 | 3162 -> 2692 | 7.96 -> 3.51 | 1.32 -> 0.55 | 1.81 -> 1.49 | 0.65 -> 0.31 |
| jump mart | 134.5 -> 187.8 | 88.2 -> 117.3 | 13.2 -> 9.2 | 1419 -> 1411 | 2128 -> 2006 | 5.42 -> 3.37 | 0.55 -> 0.39 | 1.37 -> 1.3 | 0.27 -> 0.17 |
| jump siege | 137.8 -> 178.2 | 86.4 -> 117.8 | 13.3 -> 9.3 | 1673 -> 1562 | 2180 -> 2089 | 5.4 -> 3.57 | 0.52 -> 0.41 | 1.35 -> 1.31 | 0.24 -> 0.18 |
| jump office | 213.0 -> 203.7 | 137.4 -> 147.4 | 9.5 -> 8.5 | 469 -> 563 | 920 -> 1000 | 3.43 -> 2.95 | 0.3 -> 0.34 | 1.22 -> 1.3 | 0.13 -> 0.14 |
| jump jonna | 215.8 -> 242.5 | 126.1 -> 159.8 | 10.0 -> 21.9 | 375 -> 374 | 664 -> 784 | 3.2 -> 2.43 | 0.32 -> 0.31 | 1.22 -> 1.3 | 0.12 -> 0.12 |
| jump backstreets | 138.0 -> 298.8 | 89.2 -> 132.6 | 12.1 -> 8.4 | 571 -> 647 | 866 -> 911 | 4.42 -> 1.76 | 0.65 -> 0.31 | 1.8 -> 1.51 | 0.43 -> 0.21 |
| jump arcade | 181.9 -> 333.8 | 111.9 -> 162.3 | 9.9 -> 7.1 | 479 -> 461 | 783 -> 708 | 3.55 -> 1.53 | 0.43 -> 0.27 | 1.54 -> 1.3 | 0.25 -> 0.14 |
| jump brickalley | 197.0 -> 302.4 | 113.2 -> 193.8 | 18.5 -> 5.6 | 608 -> 549 | 961 -> 865 | 3.33 -> 1.79 | 0.35 -> 0.23 | 1.47 -> 1.28 | 0.16 -> 0.09 |
| jump school | 143.2 -> 187.2 | 94.1 -> 132.6 | 11.6 -> 9.1 | 1313 -> 1243 | 1661 -> 1617 | 4.76 -> 2.97 | 0.49 -> 0.4 | 1.64 -> 1.66 | 0.2 -> 0.15 |
| jump lobby | 159.9 -> 203.4 | 70.9 -> 111.5 | 15.1 -> 9.5 | 816 -> 826 | 1421 -> 1419 | 4.13 -> 2.57 | 0.8 -> 0.62 | 1.69 -> 1.65 | 0.39 -> 0.34 |
| jump floor2 | 84.5 -> 109.7 | 39.7 -> 51.1 | 27.4 -> 25.2 | 860 -> 1262 | 1603 -> 1918 | 5.61 -> 3.45 | 3.07 -> 2.51 | 2.3 -> 2.29 | 1.23 -> 1.05 |
| jump floor3 | 93.6 -> 163.1 | 53.5 -> 85.6 | 21.8 -> 17.3 | 1580 -> 1532 | 2155 -> 2154 | 6.1 -> 3.5 | 1.74 -> 1.08 | 2.09 -> 1.9 | 0.7 -> 0.52 |
| jump floor4 | 96.0 -> 138.2 | 68.2 -> 67.8 | 16.5 -> 61.5 | 1457 -> 1523 | 1987 -> 2089 | 5.81 -> 3.72 | 1.46 -> 1.63 | 2.02 -> 2.08 | 0.59 -> 0.71 |
| jump floor5 | 85.3 -> 124.2 | 48.6 -> 62.2 | 21.6 -> 21.4 | 1460 -> 1473 | 1987 -> 2081 | 5.82 -> 3.54 | 2.38 -> 1.92 | 2.16 -> 2.09 | 0.98 -> 0.84 |
| jump horde | 198.3 -> 235.6 | 111.3 -> 127.0 | 10.6 -> 10.9 | 389 -> 330 | 788 -> 731 | 3.08 -> 2.23 | 0.42 -> 0.41 | 1.61 -> 1.67 | 0.16 -> 0.15 |
| jump sneak | 106.6 -> 239.5 | 66.5 -> 80.1 | 22.2 -> 32.3 | 627 -> 565 | 1150 -> 987 | 4.6 -> 2.03 | 1.31 -> 0.83 | 2.11 -> 1.95 | 0.8 -> 0.47 |
| jump field | 95.6 -> 190.4 | 64.1 -> 75.8 | 17.6 -> 37.7 | 768 -> 836 | 1288 -> 1356 | 5.45 -> 2.27 | 1.66 -> 1.16 | 2.34 -> 2.41 | 0.58 -> 0.44 |
| jump heavyarm | 139.7 -> 273.2 | 87.7 -> 126.2 | 12.0 -> 8.2 | 1054 -> 1091 | 1298 -> 1390 | 4.52 -> 1.87 | 0.82 -> 0.53 | 1.86 -> 1.75 | 0.27 -> 0.18 |
| jump outerstreet | 122.9 -> 203.6 | 68.3 -> 113.5 | 17.3 -> 10.4 | 988 -> 999 | 1359 -> 1244 | 4.92 -> 2.18 | 0.69 -> 0.42 | 2.45 -> 2.25 | 0.34 -> 0.22 |
| jump outerbus | 125.0 -> 220.9 | 78.0 -> 105.7 | 19.2 -> 11.1 | 965 -> 950 | 1376 -> 1340 | 4.64 -> 1.58 | 0.83 -> 0.54 | 2.62 -> 2.43 | 0.3 -> 0.23 |
| jump outerplaza | 111.4 -> 259.3 | 79.5 -> 155.6 | 13.5 -> 11.2 | 767 -> 701 | 1129 -> 1125 | 4.57 -> 1.38 | 0.81 -> 0.36 | 2.76 -> 2.22 | 0.32 -> 0.12 |
| jump outerterrace | 111.1 -> 221.9 | 79.6 -> 111.0 | 13.2 -> 10.3 | 910 -> 926 | 1426 -> 1556 | 4.79 -> 1.81 | 0.79 -> 0.47 | 2.61 -> 2.3 | 0.33 -> 0.19 |
| jump outerstation | 112.9 -> 242.4 | 71.6 -> 106.0 | 59.6 -> 11.6 | 557 -> 563 | 768 -> 891 | 4.24 -> 1.42 | 1.23 -> 0.46 | 2.73 -> 2.41 | 0.41 -> 0.19 |
| jump outerplatform | 146.6 -> 317.8 | 86.7 -> 134.4 | 55.0 -> 52.2 | 288 -> 288 | 432 -> 511 | 3.59 -> 1.21 | 0.91 -> 0.44 | 2.41 -> 1.87 | 0.36 -> 0.15 |
| jump outertunnel | 154.2 -> 323.5 | 91.4 -> 140.0 | 11.9 -> 10.0 | 282 -> 281 | 385 -> 476 | 3.52 -> 1.34 | 0.74 -> 0.36 | 2.28 -> 1.75 | 0.35 -> 0.15 |
| jump outerriver | 167.4 -> 281.5 | 88.5 -> 131.6 | 11.8 -> 9.1 | 86 -> 91 | 262 -> 315 | 2.87 -> 1.15 | 0.54 -> 0.37 | 2.63 -> 2.21 | 0.17 -> 0.12 |
| jump outerpizza | 184.4 -> 325.8 | 105.3 -> 160.1 | 21.3 -> 7.2 | 85 -> 84 | 303 -> 290 | 2.72 -> 1.14 | 0.44 -> 0.3 | 2.36 -> 1.97 | 0.15 -> 0.1 |
| jump outermart | 93.2 -> 214.6 | 64.3 -> 99.7 | 18.8 -> 11.1 | 1218 -> 1323 | 1453 -> 1611 | 5.64 -> 1.57 | 1.34 -> 0.59 | 2.89 -> 2.6 | 0.41 -> 0.21 |
| jump outerboutique | 120.0 -> 260.2 | 71.1 -> 104.8 | 15.4 -> 11.5 | 1217 -> 1267 | 1702 -> 1555 | 4.85 -> 1.41 | 0.84 -> 0.44 | 2.57 -> 2.3 | 0.24 -> 0.12 |
| jump outerbridge | 158.8 -> 347.3 | 97.8 -> 160.7 | 11.2 -> 17.9 | 330 -> 343 | 788 -> 611 | 3.36 -> 1.05 | 0.54 -> 0.28 | 2.49 -> 1.93 | 0.16 -> 0.09 |
| jump outerbank | 160.3 -> 263.4 | 96.6 -> 139.2 | 12.6 -> 23.5 | 340 -> 348 | 551 -> 658 | 3.14 -> 1.42 | 0.55 -> 0.33 | 2.52 -> 2.17 | 0.16 -> 0.1 |
| jump hospital | 210.0 -> 422.3 | 124.1 -> 206.9 | 10.0 -> 5.9 | 242 -> 244 | 368 -> 518 | 2.94 -> 1.08 | 0.36 -> 0.21 | 1.55 -> 1.19 | 0.14 -> 0.07 |
| jump hosplobby | 242.6 -> 356.0 | 136.6 -> 194.1 | 8.8 -> 6.3 | 235 -> 245 | 427 -> 433 | 2.51 -> 1.36 | 0.32 -> 0.23 | 1.44 -> 1.28 | 0.12 -> 0.08 |
| jump hospstairs | 269.6 -> 308.2 | 155.4 -> 178.5 | 7.2 -> 7.3 | 70 -> 84 | 262 -> 228 | 2.19 -> 1.56 | 0.3 -> 0.29 | 1.41 -> 1.43 | 0.1 -> 0.09 |
| jump hosp2f | 181.0 -> 260.8 | 90.9 -> 115.8 | 13.8 -> 12.9 | 267 -> 293 | 525 -> 539 | 3.17 -> 1.81 | 0.68 -> 0.48 | 1.74 -> 1.67 | 0.26 -> 0.17 |
| jump berido | 317.9 -> 459.1 | 148.1 -> 225.1 | 9.5 -> 7.1 | 56 -> 77 | 334 -> 357 | 1.92 -> 0.99 | 0.26 -> 0.19 | 1.23 -> 1.12 | 0.09 -> 0.06 |
| jump kitchen | 245.3 -> 258.2 | 120.1 -> 152.6 | 10.3 -> 7.2 | 242 -> 206 | 574 -> 515 | 2.67 -> 1.91 | 0.38 -> 0.37 | 1.38 -> 1.59 | 0.13 -> 0.13 |
| jump records | 258.5 -> 371.9 | 146.5 -> 204.7 | 8.3 -> 6.0 | 113 -> 116 | 429 -> 296 | 2.4 -> 1.24 | 0.31 -> 0.22 | 1.44 -> 1.31 | 0.1 -> 0.06 |
| jump hosp3f | 356.4 -> 501.0 | 198.4 -> 264.8 | 6.0 -> 4.4 | 62 -> 64 | 510 -> 364 | 1.69 -> 0.96 | 0.21 -> 0.15 | 1.1 -> 0.97 | 0.06 -> 0.04 |
| jump labdoor | 336.4 -> 423.7 | 175.9 -> 240.4 | 6.9 -> 4.6 | 90 -> 89 | 340 -> 191 | 1.81 -> 1.21 | 0.23 -> 0.17 | 1.17 -> 0.99 | 0.07 -> 0.05 |
| jump lab | 136.6 -> 297.8 | 69.3 -> 103.1 | 17.7 -> 12.7 | 195 -> 175 | 472 -> 509 | 3.88 -> 1.48 | 1.23 -> 0.65 | 2.04 -> 1.75 | 0.51 -> 0.26 |
| jump lucky | 165.1 -> 383.4 | 90.0 -> 136.3 | 12.3 -> 12.9 | 326 -> 417 | 639 -> 888 | 3.67 -> 1.11 | 0.77 -> 0.34 | 1.88 -> 1.47 | 0.23 -> 0.09 |
| jump hosproof | 258.9 -> 501.3 | 120.0 -> 164.0 | 10.3 -> 8.7 | 57 -> 72 | 308 -> 465 | 2.36 -> 0.85 | 0.42 -> 0.23 | 1.4 -> 1.19 | 0.12 -> 0.06 |
| jump louie | 189.8 -> 291.2 | 102.6 -> 125.2 | 10.4 -> 9.9 | 362 -> 394 | 582 -> 637 | 3.46 -> 1.72 | 0.53 -> 0.37 | 1.57 -> 1.48 | 0.15 -> 0.1 |
| jump riproom | 310.2 -> 362.1 | 169.6 -> 229.9 | 6.8 -> 5.1 | 252 -> 250 | 518 -> 428 | 2.07 -> 1.54 | 0.2 -> 0.17 | 1.17 -> 1.07 | 0.07 -> 0.06 |
| jump ripstack | 280.0 -> 302.3 | 160.7 -> 194.3 | 9.6 -> 7.4 | 235 -> 234 | 512 -> 423 | 2.31 -> 1.78 | 0.23 -> 0.23 | 1.2 -> 1.3 | 0.08 -> 0.07 |
| jump ripgallery | 328.5 -> 336.2 | 191.2 -> 209.8 | 6.6 -> 6.9 | 186 -> 188 | 448 -> 362 | 1.97 -> 1.63 | 0.19 -> 0.2 | 1.07 -> 1.13 | 0.07 -> 0.06 |
| jump rip2 | 257.4 -> 279.3 | 157.3 -> 179.8 | 7.8 -> 6.3 | 233 -> 233 | 398 -> 398 | 2.46 -> 1.95 | 0.26 -> 0.26 | 1.3 -> 1.34 | 0.1 -> 0.09 |
| jump riphall | 275.6 -> 302.2 | 171.3 -> 193.6 | 6.9 -> 7.9 | 228 -> 219 | 393 -> 384 | 2.24 -> 1.75 | 0.24 -> 0.23 | 1.25 -> 1.27 | 0.08 -> 0.08 |
| jump rip3 | 296.0 -> 313.5 | 174.3 -> 199.2 | 6.8 -> 6.0 | 169 -> 173 | 342 -> 490 | 2.09 -> 1.68 | 0.2 -> 0.22 | 1.21 -> 1.29 | 0.07 -> 0.07 |
| jump ripmez | 302.8 -> 314.9 | 185.4 -> 200.1 | 27.8 -> 5.6 | 124 -> 126 | 289 -> 435 | 2.06 -> 1.73 | 0.2 -> 0.21 | 1.19 -> 1.23 | 0.07 -> 0.07 |
| jump rip4 | 309.8 -> 339.9 | 173.5 -> 202.6 | 7.5 -> 25.6 | 186 -> 202 | 351 -> 511 | 2.01 -> 1.58 | 0.21 -> 0.2 | 1.18 -> 1.2 | 0.08 -> 0.07 |
| jump ripdive | 291.8 -> 286.3 | 186.1 -> 190.2 | 6.7 -> 21.2 | 81 -> 91 | 246 -> 256 | 2.12 -> 1.85 | 0.21 -> 0.24 | 1.17 -> 1.34 | 0.07 -> 0.08 |
| jump rip5 | 298.9 -> 323.5 | 184.1 -> 199.2 | 7.6 -> 5.2 | 130 -> 136 | 282 -> 298 | 2.06 -> 1.66 | 0.2 -> 0.21 | 1.16 -> 1.23 | 0.07 -> 0.07 |
| jump riptop | 283.9 -> 314.2 | 150.3 -> 198.1 | 22.9 -> 25.6 | 487 -> 569 | 794 -> 856 | 2.43 -> 1.78 | 0.2 -> 0.19 | 1.08 -> 1.19 | 0.07 -> 0.06 |
