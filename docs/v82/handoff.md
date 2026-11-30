# 0.81 handoff: the world ring (streaming on every map), and what was really costing frames

Owner (2026-11-29): "we have like a streaming technique that we use in the Hospital and Rip Room level where we only
load parts of the map where the players are near, correct? I wish to see that with every part of the game starting from
the very beginning map. Tell me all the advantages of it and polish the technique more. I wanna see a consistent
100-200 FPS all across every part of the game. then republish. if there are more things that I missed talking or
pointing out, do it as well then tell me in your reports what you did."
Work, logs and pictures: work/v82/ (perf/, probe/, shots/, final/).

## 1. The world ring (scripts/stream_world.gd, scripts/coop/stream_ring.gd)

One ring on every peer (main's `stream`), from the main menu's courtyard to the Rip Room's top. Each district joins it
as a zone once it stands and leaves it at the seal that puts it away:

| zone | joins | leaves |
|---|---|---|
| `town` (chapter one: courtyard, canal, bridge, far bank, warren, Nichols) | 30 frames after the loading screen (interior.gd `_stream_town`) | the Old Salmonan gate's seal (`_unload_road`) or `_leave_behind` |
| `street` (Store Road, the mart, the office, the service alley) | squad game start (mission `setup`) | `_leave_behind` |
| `backstreets` | squad game start | `school_shut` |
| `school` (PILCST, yard, field, rear gate) | `_build_school` | `leave_outer_street` |
| `outer` (Outer Street) | outer_street `after_build` | `leave_outer_street` (`stream_stop`) |
| `hospital`, `riproom` | as in 0.77 (in one go behind their boards) | `leave_hospital`; the Rip Room stays |

What changed in the technique (0.77 -> 0.81):

- Out of the renderer, not off the layers. A streamed-out thing's instance is hidden in the RenderingServer
  (`instance_set_visible`): out of the culling tree and unpaired from every light. 0.77 set `layers = 0`, which left
  lights paired with things on no layer: every run printed "BUG, indexing did not unpair geometries from light"
  (26-212 a run), and with the ring on every map the game crashed on exit twice in eight runs. 0 since. The node's own
  `visible` is never touched; a district that shows a whole part again (`_view`, the backstreets woken) re-shows its
  nodes to the renderer, and each indexed thing listens (`visibility_changed`) and goes straight back out if its cell
  is out.
- Reach by size: cells are keyed by place and size class. Under 0.5 m at 0.6 of the radius, under 1.5 m at 1, under
  4 m at 1.6, 4-12 m at 3x. Anything that glows (a bulb, a tube, a lit window, sparks) keeps the 3x reach whatever its
  size; a sign at least 1.6 (the first version lost the long bridge's arch bulbs at 31 m: work/v82/shots/
  outerbridge_ring_compare.jpg; fixed: outerbridge_ring_compare2.jpg).
- Sliced indexing (`begin`/`step`, 1.5 ms a frame): the town is ~1450 things, Store Road ~600, PILCST ~650-1100,
  Outer Street ~1000. The hospital and the Rip Room still index in one go behind their boards.
- One shared tick budget (50 µs a frame over all zones, at least 8 cells a zone), cells held as packed arrays. Measured
  ~0.1 ms a frame with the profiler's markers in (the first version was 0.2-0.3 ms).
- A jump (the eye moved 14 m in a frame: teleport, respawn, chapter start) refills the cells round the new spot at
  once from a grid of the cells.
- CPU particles out of reach stop processing; GPU particles' speed goes to 0; both come back where they were.
- The shadow budget, held by the ring: below Ultra nothing under 0.5 m or lying flat (<4 cm tall) throws a shadow
  (performance.gd keeps owning the solo town's small things, `perf_cast`), and every district lamp's shadow ends at
  14/19/24/38 m by quality (`SHADOW_FADE`, the ladder performance.gd already gave the town's lamps; Store Road's lamps
  drew theirs to 50-65 m).
- The squad's carried gun and worn gear: parts under 30% of the gun's length (a whole pistol) and gear pieces under
  0.22 m throw no shadow (figure.gd `quiet_small_shadows`). Each was a draw in every face of every lamp's shadow every
  frame the squad moved.
- Quality: Options' level changes every zone's radius and the shadow budget at once (`stream.set_quality`).
- Debug: Player > "Draw everything (the stream ring off)"; Stats shows "stream ring on/off, radius, cells out of all,
  things, µs a frame" and each zone's "label out/cells". `--no-stream` as before.

What the ring buys (same spot, ring off then on, back to back: tests/draw_census.gd `--ab`, work/v82/perf/
census_ab.log): the backstreets -20..30% draw calls, Store Road's gate -5%, Outer Street -3..8%, PILCST -4%;
chapter one's town, the mart and the hospital ~0 (already culled by distance ranges since 0.26 and by viewpoint
since 0.67). Its value is that no district pays for what is far, whatever is built next.

## 2. What was really costing frames (found with new tools, fixed)

- The squad AI (bots.gd `_move`): a bot whose way search ran out of its 4 ms retried 0.05 s later, for ever. In front
  of Olivar Mart the bots wanted a rifle on top of the soldiers' crates (a cell no way leads to): 2.7-4.0 ms of every
  host tick, with no infected about. Now each search in a row that runs out waits twice as long (0.05 -> 1 s), and a
  rifle on the crates is walked to on the floor in front of it. AI ticks every tick as before. Mart 78 -> 108 fps.
- Sleeping infected (figure.gd `idle`): each ran `move_and_slide()` every tick just to stand still. Standing still on
  the floor, not shoved, not wading, with no other figure within a step or two (`alone`, mission `_crowd_fill` /
  `_alone`: 1.2 m squares of every infected, survivor and squad member), the slide is skipped (it would move them
  nowhere), except one tick in 8 each, so ground taken from under one is found at once. School floor 5 with 34
  infected: the host tick 5.4-6.2 -> 2.6-3.6 ms. (The first version skipped it in a crowd too: a slide also eases a
  body out of one pressing into it, and the horde filing past 501 jammed on the ones that had stopped: coop_escape
  "went past 501's door to the west end" 2; with `alone`, 3 and 4; 0.80 had 4. The old code also gave 2 once in the
  suite and 4 on its retry: that row varies run to run.)
- The house's rooms behind the gate (mission `_prune_one`/`_prune`): performance.gd hides the rooms by distance
  (`perf_hidden`) and the chapter-one unload skipped hidden nodes, and the house holds the night's environment (whole
  "moon holders" were skipped too): the hamsters, the aquarium and the rooms ran to the end of the run. Now a
  `perf_hidden` node is put away like any other, and a moon holder's other children are looked at.
- The host's background reading of the ground (mission `idle_work`): the nav read-ahead (`premap_step`, 0.8 ms) and
  the waypoint graph growing (`grow`, 0.7 ms) run first in frames without a physics step; a tick only does a share no
  frame took. The same work at the same rate.
- senses.gd `light_at`: a lamp out of the tree is passed over (35 "!is_inside_tree" errors a run).

Looked at and left (measured, not worth it or not allowed): a separate render thread (13-14 ms frames vs 8-10: the
game reads the renderer every frame), no depth pre-pass (+1 ms on the GPU at the gate), dual-paraboloid lamp shadows
(-35% draws but the lighting visibly changed: work/v82/shots/gate_cube.jpg vs gate_dp.jpg), figures without lamp
shadows (most of Store Road's shadow cost, but it is the look), the canal's plants without shadows / a coarser LOD
(0.2-0.5 ms).

## 3. Numbers

Checks (work/v82/final/STATUS.txt, work/v82/finish_810.py): the mission suite 42/44 first time, the two failed rows
passed on the driver's retry (44/44): coop_jumps_each "brickalley: the backstreets' own waiting ahead" (13 of the
backstreets' spots picked at random, only a few past the brick alley: 0 that run, 1-2 in earlier releases) and
coop_escape "went past 501's door to the west end" (2; see section 2). After the crowd rule and the posters, the rows
they touch again on the final code (work/v82/final/suite2): road_seal, coop_integration, coop_backstreets, coop_school,
coop_heavyarm, phone_coop, spawns x3, coop_jumps_each all ok; coop_escape failed "a shot wakes the rest of them (1
still asleep)" once, then 4/4 with the sleeper change and 3/4 without it (`-- --no-still-skip`: one failed "west end
(2)"): that test varies run to run by itself.

PC sweep, Forward+, High, 1920x1080, 4 squad AI (tests/coop_perf_sweep.gd; 0.80.0 base work/v82/perf/base_pc.log ->
0.81 work/v82/final/perf_pc.log; this PC swings 10-30% run to run):

| place | fps | 1% low | worst ms |
|---|---|---|--- |
| go courtyard | 100.8 -> 94.6 | 59.5 -> 67.9 | 17.4 -> 15.0 |
| go bridge | 110.1 -> 101.2 | 61.7 -> 61.5 | 18.7 -> 19.3 |
| go farbank | 115.9 -> 104.0 | 53.8 -> 63.0 | 21.4 -> 23.7 |
| go warrengate | 154.6 -> 167.7 | 86.1 -> 82.4 | 14.5 -> 15.5 |
| go plankbridge | 172.8 -> 206.8 | 101.2 -> 114.2 | 13.5 -> 10.3 |
| go dodonghouse | 139.1 -> 158.8 | 73.5 -> 89.8 | 15.2 -> 13.2 |
| jump ramp | 99.9 -> 88.8 | 54.3 -> 54.6 | 19.7 -> 19.4 |
| jump gate | 92.2 -> 97.7 | 52.4 -> 61.5 | 20.7 -> 17.3 |
| jump storeroad | 76.7 -> 84.0 | 46.4 -> 42.8 | 33.5 -> 27.9 |
| jump mart | 78.4 -> 124.4 | 55.8 -> 71.6 | 20.5 -> 16.3 |
| jump siege | 96.3 -> 116.8 | 50.7 -> 69.0 | 24.6 -> 16.5 |
| jump office | 190.1 -> 208.4 | 81.2 -> 106.8 | 17.2 -> 12.2 |
| jump jonna | 197.9 -> 205.8 | 108.8 -> 110.0 | 10.1 -> 12.9 |
| jump backstreets | 119.5 -> 154.8 | 65.5 -> 90.6 | 17.4 -> 13.1 |
| jump arcade | 134.6 -> 165.6 | 73.6 -> 80.9 | 14.6 -> 14.8 |
| jump brickalley | 140.1 -> 163.8 | 61.9 -> 97.3 | 20.2 -> 11.6 |
| jump school | 122.3 -> 125.3 | 74.2 -> 73.2 | 15.9 -> 16.9 |
| jump lobby | 120.7 -> 118.4 | 61.5 -> 71.4 | 17.3 -> 14.2 |
| jump floor2 | 76.0 -> 65.9 | 33.8 -> 30.2 | 33.7 -> 41.2 |
| jump floor3 | 81.5 -> 89.9 | 47.9 -> 54.8 | 25.7 -> 21.9 |
| jump floor4 | 75.6 -> 87.3 | 52.7 -> 53.2 | 19.7 -> 22.0 |
| jump floor5 | 79.3 -> 85.0 | 49.1 -> 57.6 | 23.8 -> 22.3 |
| jump horde | 182.9 -> 186.4 | 80.3 -> 92.6 | 13.2 -> 12.5 |
| jump sneak | 94.1 -> 92.7 | 53.6 -> 62.1 | 21.3 -> 17.2 |
| jump field | 81.3 -> 75.9 | 49.0 -> 42.7 | 22.7 -> 27.9 |
| jump heavyarm | 112.9 -> 112.0 | 72.7 -> 70.4 | 14.5 -> 15.3 |
| jump outerstreet | 102.1 -> 94.5 | 67.2 -> 66.7 | 15.7 -> 18.8 |
| jump outerbus | 93.8 -> 92.1 | 57.3 -> 62.3 | 18.7 -> 17.7 |
| jump outerplaza | 92.4 -> 99.1 | 47.9 -> 57.5 | 30.7 -> 29.3 |
| jump outerterrace | 99.1 -> 93.7 | 61.3 -> 70.1 | 18.5 -> 17.0 |
| jump outerstation | 98.1 -> 95.7 | 67.6 -> 68.8 | 15.0 -> 15.4 |
| jump outerplatform | 122.5 -> 117.8 | 67.3 -> 78.2 | 17.6 -> 13.8 |
| jump outertunnel | 145.5 -> 130.5 | 80.4 -> 76.0 | 14.0 -> 13.7 |
| jump outerriver | 131.7 -> 144.5 | 67.7 -> 74.5 | 19.6 -> 14.7 |
| jump outerpizza | 169.2 -> 154.5 | 80.9 -> 81.5 | 14.1 -> 13.5 |
| jump outermart | 79.4 -> 74.6 | 48.3 -> 42.4 | 27.8 -> 24.7 |
| jump outerboutique | 86.1 -> 93.5 | 51.6 -> 62.0 | 21.5 -> 17.6 |
| jump outerbridge | 131.6 -> 135.8 | 68.0 -> 84.0 | 15.9 -> 12.8 |
| jump outerbank | 154.5 -> 139.8 | 84.9 -> 70.3 | 13.8 -> 15.0 |
| jump hospital | 172.1 -> 187.1 | 90.9 -> 94.5 | 13.4 -> 12.5 |
| jump hosplobby | 196.9 -> 221.5 | 104.4 -> 118.5 | 11.1 -> 9.8 |
| jump hospstairs | 240.2 -> 261.4 | 134.4 -> 130.5 | 8.9 -> 9.9 |
| jump hosp2f | 153.0 -> 167.3 | 74.9 -> 86.1 | 16.3 -> 12.8 |
| jump berido | 260.8 -> 294.4 | 133.4 -> 145.6 | 8.1 -> 9.1 |
| jump kitchen | 201.0 -> 227.2 | 77.4 -> 99.6 | 15.1 -> 11.8 |
| jump records | 231.0 -> 245.6 | 131.1 -> 121.7 | 9.3 -> 10.1 |
| jump hosp3f | 292.3 -> 338.1 | 105.1 -> 162.4 | 12.4 -> 9.8 |
| jump labdoor | 313.6 -> 323.8 | 108.7 -> 170.2 | 11.6 -> 7.2 |
| jump lab | 123.7 -> 117.8 | 66.5 -> 60.4 | 18.9 -> 26.6 |
| jump lucky | 156.3 -> 154.2 | 61.5 -> 69.7 | 17.5 -> 17.8 |
| jump hosproof | 216.4 -> 205.4 | 72.3 -> 79.5 | 15.7 -> 14.1 |
| jump louie | 152.6 -> 157.5 | 71.7 -> 72.7 | 17.6 -> 14.8 |
| jump riproom | 301.9 -> 287.0 | 156.8 -> 138.2 | 9.9 -> 9.7 |
| jump ripstack | 265.9 -> 287.6 | 118.0 -> 133.7 | 9.3 -> 11.0 |
| jump ripgallery | 294.5 -> 287.9 | 150.7 -> 145.4 | 8.7 -> 9.6 |
| jump rip2 | 268.9 -> 259.7 | 116.2 -> 124.8 | 11.9 -> 13.9 |
| jump riphall | 261.2 -> 273.9 | 129.7 -> 144.4 | 8.8 -> 8.1 |
| jump rip3 | 300.5 -> 263.6 | 125.2 -> 133.8 | 10.1 -> 11.5 |
| jump ripmez | 346.6 -> 334.3 | 165.6 -> 168.3 | 6.8 -> 8.0 |
| jump rip4 | 277.2 -> 293.6 | 115.3 -> 125.7 | 10.3 -> 9.4 |
| jump ripdive | 330.8 -> 244.6 | 147.9 -> 115.0 | 9.7 -> 10.3 |
| jump rip5 | 318.5 -> 296.6 | 147.7 -> 133.2 | 10.8 -> 46.1 |
| jump riptop | 241.8 -> 228.9 | 123.2 -> 74.4 | 25.6 -> 31.3 |

Phone mode (gl_compatibility, 1600x720, Low; work/v82/final/perf_phone2.log): all 63 places; worst single frames
outerbank 144 ms (once), outerplatform 63, floor 5 44, Store Road 42, riptop 34 (the results screen, as in 0.77). The first phone sweep (perf_phone.log)
crashed once inside a debug jump back (a whole-world rebuild) right after the street's zone had indexed: not seen
again in 11 forced rebuilds (tests/rewind_repro.gd), coop_rewind rendered on the phone renderer, or the full re-run.
Same-run ring on / `--no-stream` in phone mode (work/v82/perf/phone_ring_on.log, _off.log): the same process time and
fps within noise at the mart, the office, the hospital's third floor and the Rip Room.

Still under 100 fps on PC High (median): the courtyard 95, the ramp 89, the gate 98, Store Road 84, PILCST's floors 2-5
(66-90), the sneak 93, the field 76, Outer Street's start, bus, plaza, terrace and station (92-99), its mart 75 and
boutique 94. Where the time goes there (tests/frame_probe.gd, draw_census, gpu_passes): ~4 ms of scripts
and physics with four squad AI, ~5-6 ms of the renderer's CPU work (Store Road: ~2 ms of it the street lamps' shadows,
redrawn every frame because the squad moves under them), the canvas layers and the gun's own view 1-2 ms, and on the
GPU the canal settlement's geometry from the bridge (~4 ms of 6.6).

## 3b. The backstreets' "glitched texture" (owner's phone screenshot, mid-run)

The circled L was the corner of one of the backstreets' "old posters" (`_blank`: 0.7 x 0.5 m, 1.25-1.75 m up): a flat
block of one dull colour on the brick, which reads as a patch where the wall's texture failed. They are paper now
(`poster|<tint>` in `_material`: assets/horror_textures/props/discarded_paper.png in world space, lighter tints; the
seed's draws are unchanged, so every run's layout is the same as before). The backstreets are laid out from each
game's seed, so the exact wall in the picture cannot be rebuilt; tests/spot_shots.gd `--find=_blank` finds the
posters of a run and photographs them (work/v82/shots/backstreets_poster_before_after.jpg). The surface audit
(tests/surface_audit.gd -> tools/surface_audit.py) finds no z-fighting in the backstreets.

## 4. New tools (tests only)

- tests/draw_census.gd: `--ab` (ring off/on back to back), `--lights` / `--casters` (each lamp's shadow casters),
  `--shadow-ab`, `--gpu-parts` (GPU time with each part of the town hidden), `--tris=<node>`, `--canal-ab`.
- tests/gpu_passes.gd: GPU time with each effect off in turn (SSAO, glow, fog, lamp/moon shadows, half scale).
- tests/script_profile.gd + script_profile_run.gd: where the scripts' time goes per part of the tree, every frame
  summed; with `--coop-timing --tick-profile` the host tick's parts (mission `tick_profile`, `tick_sums`).
- tests/spot_shots.gd: pictures from given spots after a jump, or (`--find=<code line>`) of the boxes a line laid.
  tests/rewind_repro.gd: jumps back and forth (world rebuilds), rendered.
- tests/frame_probe.gd: the median frame under changes (half scale, no canvas layers, no 3D, each layer, each
  SubViewport). tests/shadow_mode_shots.gd, tests/ring_shots.gd: the same view two ways.

## 5. Gotchas

- Two Godot runs at once share the squad game's port: the second fails to host, sits there rendering the menu
  uncapped, and drags the first one's numbers down (the first after-sweep's second half: work/v82/perf/after1_pc.log
  from `field` on is void; after1b_pc.log is the clean re-run).
- `RenderingServer.instance_set_visible` is undone by any visibility change above the node (Node3D propagates it to the
  renderer): hence the ring's `visibility_changed` listeners.
- A Light3D's distance fade on a light that had none fades the light itself at 40 m: the ring only shortens the
  shadow fade of lamps that already fade.
- This PC's GPU timings swing 10-30% run to run (boost clocks): compare A/B back to back in one run.
- Strings added on screen (debug menu only): "Draw everything (the stream ring off)"; Stats lines "stream ring on|off
  radius N m cells out N of N things N N µs a frame" and the zones' "label out/cells".

Not committed (as the runs before it).

## Screenshots sent (this session)

| file | what |
|---|---|
| work/v82/shots/outerbridge_ring_compare2.jpg | the long bridge, ring on / off: the same picture, the arch's bulbs there |
| work/v82/shots/backstreets_poster_before_after.jpg | a backstreets poster before (flat block) and after (paper), phone renderer |
