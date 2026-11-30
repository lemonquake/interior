# 0.77.0 handoff: Doctor Louie runs; the hospital and the Rip Room measured frame by frame; the stream ring

Owner (2026-11-29): "Doctor Louie moves so slow. make him run. also, do an intensive FPS average check on the
Hospital level up to the 5th floor in Rip Room because I have sudden FPS drops and spikes randomly like there seems
to be rendering in the background that is totally unnecessary? Create a system where it will only stream a certain
distance of the level for the players to totally reserve space and performance".

Work, logs and data: work/v78/ (perf/ one folder per measured walk, final/ the finish driver's logs).

## 1. Doctor Louie runs

scripts/coop/hospital_louie.gd: `LOUIE_RUN` 4.6 m/s (a sprinting player is 4.7) with the run clip (`_step_louie`
picks run over 2.4 m/s, as Doctor Berido does), the last steps to his panel at 2.2 m/s; he holds up for whoever is
furthest back past `LOUIE_WAIT_AT` 14 m (was 11 m at 1.8 m/s). tests/hospital_check.gd checks the run clip and his
pace; the perf walks and the playthrough follow him down the hallway at the new pace.

## 2. The measurement: every frame of the walk

tests/playthrough.gd `--perf` (rendered, no `--fixed-fps`): the 0.76 walker plays the hospital and the Rip Room on
the keys, and tests/walk_sampler.gd logs every frame: its time split into physics scripts, the physics engine,
process, and render (itself split into the end-of-frame flush and the renderer's own draw), the GPU's time for the
3D view, draw calls / objects / primitives, pipeline compiles, where the player stands and the leg. The walker's own
work (its path flood, its steering, the sampler writing its file) is timed and taken off; what it asks of the game
(a shot, a word, a press) is play and stays. `--boot` reads the EXE's boot files first (as a PC player has them),
`--to=<leg>` stops early, `--trace` / `--tick-trace` say where long frames went.
`python -I tools/walk_perf.py <dir>/perf_walk.jsonl [--compare=<other>]` sums it up per leg and lists every spike.

    godot --path game --script res://tests/playthrough.gd -- --perf --boot --quality=2 --render-size=1920x1080 --out=<dir>
    godot --path game --rendering-method gl_compatibility --script res://tests/playthrough.gd -- --perf --boot
        --mobile-test --quality=0 --render-size=1600x720 --out=<dir>

## 3. What the spikes were (none of it was drawing)

On this PC the GPU spends ~1.7 ms on a frame and the renderer 100-400 draws: the drops were the processor, in the
host's tick, at moments. Found by the walk and its traces, each fixed at the root:

| What | Where it showed | Cost before | Fix |
|---|---|---|---|
| The laboratory's door opening: `nav.forget_box` -> waypoints `refresh_box` walked every link round the door again in one tick, each over ground just forgotten | lab door, the frame it opens | 120-160 ms | waypoints.gd: links dropped at once, re-walked in `grow`'s budget (the queue new nodes' links wait in); only nodes at the box's heights. Every door and gate in the game uses it. |
| The infected's chase searched its way (`nav.path`, one a tick) with no time limit: a runner across the Rip Room's tall rooms, a search to the goal then along the waypoints | Rip Room floors 2, 3, 5 | 13-34 ms ticks, dozens | figure.gd `SEARCH_US` 3 ms deadline; out of time it keeps its way and looks again in .25 s (what it read stays read): the squad AI's and the doctors' rule since 0.67/0.69 |
| `nav.path` went on to its next searches after one had run out of time, and checked the clock every sixth cell | Doctor Berido following | 11 ms (deadline 4) | zombie_nav.gd: an aborted search ends the answer; the clock every second cell |
| Waypoints `seed_around`: a new circle (~2600 points) sorted by a script comparison | arriving after a board or a jump | 9-18 ms | buckets by distance, nearest first (same order) |
| The spawn director placing held infected: four looks a tick, each walking the waypoints and every spot's sight lines | the laboratory's people | 4-7 ms | `LOOK_BUDGET_US` 1.5 ms a tick |

Ruled out by measuring: the hospital's and the Rip Room's parts switched by viewpoint (`_view`: 2-7 ms per switch,
tests/flip_cost.gd), the PC's adaptive render scale stepping (3-6 ms frames, tests/scale_cost.gd), a kill (~3 ms;
the first of a session ~17 ms, tests/kill_cost.gd), a line of talk coming up (nothing, tests/say_cost.gd).

Phone mode (the compatibility renderer, on this PC) is at ~300 fps average for the walk, but 4-6 frames of 25-80 ms
stay, all inside the renderer's own draw, at moments not places (entering the hospital, the stairwell, Louie's
hallway, Rip Room floors 1 and 4; not the same spots run to run). Not subtitles and not the building's own materials
(the warm-up below did not move them on this PC). Open; a real phone's shader compiles are slower than this PC's, so
the warm-up stays for them, unverified on a device.

The district warm-up (session.gd `_warm_district`, a "Warming up" step behind the hospital's and the Rip Room's
boards): a camera of its own in the middle of every part of the district, four ways round, every part shown and the
ring all in, one view a frame, then everything back as it was.

## 4. The stream ring

scripts/coop/stream_ring.gd (preloaded by outer_kit.gd as `StreamRing`; no class_name). Every peer, every district
built with the outer kit that opts in (the hospital and the Rip Room: `stream_start(main)` at the end of
`after_build`, `stream_tick(eye)` in `sync` after `_view`):

- `index(roots)`: every VisualInstance3D under the district's roots whose box is no bigger than BIG (12 m) on any side
  goes into a 12 m cell by its centre (models, small meshes, glowing tubes and bulbs, signs, smoke). Never: lights,
  walls/floors/ceilings (the merged pieces are bigger than 12 m: cutting them at the ring's edge would open a void
  across a big room), anything under a physics body that is not static, figures, `never_stream`/`never_prune`.
  Colliders are not touched. The hospital: 415-418 things in 49-51 cells, 1.9 ms behind the board; the Rip Room 228
  in 99, 1.4 ms.
- `tick(eye)`: PER_FRAME (24) cells a frame against the camera: past `radius + MARGIN` (6 m) a cell's things go to
  render layers 0 (no draw, no shadow pass; the instance stays, so coming back costs nothing), inside `radius` they
  get their layers back (what a script set meanwhile is kept). Radius by quality: Low 32, Medium 40, High 52,
  Ultra 70 m; phones 32. `--no-stream` keeps everything in.
- Lights: left to their own distance fade (all of them have one, 24-90 m). `beyond()` tells outer_kit `_lamps_tick`
  to skip a lamp whose light is past its fade from this camera (it is not drawn).
- Memory: what is behind the squad is let go of at each seal as before (the NOW standard); the ring keeps the area
  the squad is in loaded so walking back is instant.

Checked: tests/riproom_check.gd "the stream ring: far cells out, near cells in" (every cell past the radius has its
things on no layer, every cell inside has them back).

## 5. Text on screen added

None ("Warming up" is the loading board's existing caption). Release notes: tools/release/notes/0.77.0.md.

## 6. Checks, performance, build, publish

The walk, ambulances to the Rip Room's fifth floor, per leg (work/v78/perf/; `tools/walk_perf.py`). "Before" is the
0.76 code: base1 (worst frame and frames over 25 ms; capped at 120 fps by `_play`, and the walker's own work and its
kill-everything-in-range shooting not yet taken off, so its worst frames are partly the tool's: the lab door's 160 ms
and the bookcase's 67 ms were the game's, `refresh_box`), base2 (uncapped, but with the spike tracer's markers in
the tree: its averages are low for that reason too, not a like-for-like fps comparison). "After": after2 (PC High,
1920x1080, uncapped, boot files read) and phone1 (compatibility renderer, 1600x720, Low, ring 32 m, on this PC).

| leg | before: worst ms (frames >25 ms) | before (traced): avg / 1% low fps | after PC: avg / 1% low fps, worst ms | after phone mode: avg / 1% low, worst ms |
|---|---|---|---|---|
| doctors | 12.8 (0) | 247 / 111 | 441 / 221, 5.2 | 202 / 111, 17.6 |
| inside | 34.0 (1) | 207 / 99 | 402 / 202, 20.2 | 172 / 86, 78.1 |
| stairwell | 35.0 (1) | 173 / 81 | 328 / 137, 15.2 | 175 / 87, 52.0 |
| berido | 24.0 (0) | 205 / 96 | 266 / 122, 15.5 | 201 / 93, 17.7 |
| ladder | 39.9 (1) | 188 / 92 | 223 / 99, 14.0 | 192 / 95, 30.1 |
| bookcase | 66.8 (1) | - | 276 / 157, 9.6 | 242 / 128, 9.4 |
| third | 16.7 (0) | 227 / 116 | 278 / 143, 16.1 | 222 / 113, 17.2 |
| items | 160.5 (1) | 265 / 124 | 373 / 187, 9.7 | 298 / 146, 11.6 |
| lab | 26.4 (1) | 171 / 75 | 221 / 88, 19.2 | 177 / 71, 24.3 |
| roof | 13.5 (0) | 240 / 118 | 317 / 175, 7.8 | 250 / 124, 10.1 |
| louie | 13.1 (0) | 234 / 127 | 313 / 186, 8.8 | 267 / 136, 36.3 |
| rip1 | 15.1 (0) | 336 / 148 | 413 / 230, 6.5 | 411 / 196, 24.6 |
| rip2 | 33.7 (3) | - | 290 / 160, 13.4 | 314 / 147, 12.8 |
| rip3 | 42.5 (6) | - | 371 / 185, 16.4 | 359 / 166, 12.0 |
| rip4 | 27.9 (1) | - | 386 / 197, 12.1 | 369 / 181, 43.2 |
| rip5 | 28.2 (2) | - | 377 / 194, 11.5 | 376 / 182, 13.6 |

Whole walk, after, PC: 239,349 frames, average 332 fps, median 370, 1% low 154, worst 20.2 ms; 3 frames over 16.7 ms,
none over 25. Before (base1): 18 frames over 25 ms, 9 over 33, worst 160.5 ms. Phone mode after: average 302, 1% low
120, 6 frames over 25 ms (the open draw spikes, section 3). The host tick: base2 printed dozens of ticks over 8 ms
(9-160 ms); after2 three (8.6-11 ms, the Rip Room's infected).

The ring on and off (phone mode, Rip Room floors 3-4 from their jumps, work/v78/perf/ab_on, ab_off): draws 121 vs 127
and 131 vs 130. These levels were already merged into big pieces and hidden part by part (`_view`), so there was
little drawn in the background to take away: the ring is a small saving here, and the rule for what is built next.

Release driver (work/v78/finish_770.py, work/v78/final/STATUS.txt), 2026-11-29: mission suite 38/38 first time
(with `playthrough`, and the new checks: hospital_check "Doctor Louie runs ahead (run clip, up to 4.6 m/s)",
riproom_check "the stream ring: far cells out, near cells in (224 items, 98 cells: 11 near in, 85 far out, 0
wrong)"); standing perf sweeps PC + phone mode; Windows export 05:09, Android 05:10; published 05:15 (stage,
upload, activate, apk, site). The EXE's own capture (balcony) boots and draws: work/v78/exe/.

Standing sweep (tools/sweep_table.py, 0.76.0 -> 0.77.0, PC High): the hospital and Rip Room places within run-to-run
noise, worst frames all under 25 ms, draws down where the ring has far detail to cut (rip2 406 -> 183, riptop
500 -> 387, lucky 349 -> 298, louie 383 -> 326). Phone mode read 10-30% lower medians, but every bucket rose
together, the physics engine's too (nothing here touches it), and places this does not touch dropped as well (the
courtyard, the school): this PC's swing between runs. Measured on its own (tests/ring_cost.gd, phone mode): the ring's
tick 7-8 µs a frame, the lamps' fade check 10-13 µs.

Screenshots sent: work/v78/shots/shots/walk_louie_02_there.jpg (Louie mid-run on the roof), work/v78/shots/louie_sheet.jpg
(the walk behind him).

Not committed (as the runs before it).

## Left open

- Phone mode: 4-6 draw spikes of 25-80 ms per walk inside the compatibility renderer's draw (section 3), cause not
  found; the district warm-up is in for real phones, unverified on a device.
- The first kill of a session ~17 ms (tests/kill_cost.gd): one-time; not traced.
- The Rip Room's infected loop still has 8-11 ms ticks now and then on floor 3 (after2: two) under the 16.7 ms line.

## 7. Gotchas

- interior.gd `_play()` sets `Engine.max_fps` 120 when play starts: a perf test must set it back to 0 every frame
  (walk_sampler does), or every number is capped (the first walk here was).
- A test's coroutine (`await physics_frame`) runs before the physics stage's first node, so its work (and a sampler
  writing a file) lands in the frame's "render" share: time it and take it off.
- The frames after a multi-second frame (the walker's flood) are slow for the test's sake: drop 0.4 s after one.
- A method called `_set` overrides Object's: every script that loads it fails to compile.
- The rendered walk runs in real time: ~14 minutes from the ambulances to the Rip Room's fifth floor.
