# Smoother and faster with every bit of gore and physics kept: three techniques for after 1.00

Owner (2026-12-05): "come up with some 2-3 more possible techniques that we can do to super boost the smoothness and
framerate of the game without sacrificing gore and physics. This game is pure gore + physics (a Physics simulator in
disguise). Then write it in a very detailed MD file that we will implement later"

Written at the end of 1.00 (the infected's native step: handoff.md beside this). **Update, same day: technique 2 (the
separate render thread) was built and switched on for Windows in 1.00** (section 3, `handoff.md` section 9). Techniques
1 and 3 are not built yet. Each
technique is written so a later run can pick it up cold: what it is, the numbers behind it, what it must never change,
the design, the order of work with the files and functions it touches, how to prove the result is the same, how to
measure it, the risks, and what it should buy. Numbers marked *measured* come from runs on this PC (Ryzen 7 5700X,
RTX 4060); numbers marked *estimate* are reasoning to be checked by the first step of that technique.

The three, in the recommended order:

1. **Zero-allocation gore**: every node a hit or a death makes today is made once, behind the loading screen, and
   reused. Same blood, same amounts, no building and freeing in the frame of the hit. Aimed at the hitches in fights.
2. **The threaded frame** (*done in 1.00*): Godot's renderer on its own thread, on by default on Windows. Night 10:
   median 63-67 → 111-186 fps, 1% low 31-36 → 55-62, frames over 25 ms 73-148 → 1-7. The simulation is untouched;
   only when the draw happens changes.
3. **The native horde**: the infected's per-step state and loop in C++ (data-oriented, packed arrays), the
   independent parts on worker threads. Aimed at the biggest single cost left: the host's physics-step scripts.

---

## 0. Ground rules (binding on all three)

- **Never cut** (AGENTS.md's NOW standard; the owner, 2026-11-18): ragdolls, bodies, the 16 hit boxes per infected,
  wounds, cut limbs, blood amounts, corpse limits (`InteriorZombies.MAX_CORPSES`), AI tick rates, the physics rate
  (60 Hz), Jolt settings that change how bodies move (`use_enhanced_internal_edge_removal` stays as it is: 0.97 found
  it changes how a body slides over internal edges).
- **Same result.** Each technique gives the same answer, more cheaply or somewhere else. Each comes with a test that
  proves it, in the 1.00 pattern (`tests/native_same.gd`): both ways in one process on the same input, compared to the
  bit, on a built base, a worn one, and through a real night's siege.
- **Measure same-run.** `tests/survive_perf.gd --mix --wave=10 --flyers --profile --tick-profile --ab=<switch>`
  (PC Forward+, High, 1920x1080), plus phone mode (`--rendering-method gl_compatibility -- --mobile-test
  --render-size=1600x720 --quality=0`). This PC swings 2x run to run: compare the halves of one run, run it twice,
  and **check the halves drew alike** (`draw_calls` in `SURVIVE_PERF_AB`). 1.00's second A/B had the native half
  drawing 14% more (984 against 862), and its median fell even though its scripts were faster.
- **Phones.** No Android NDK on this machine. Native code needs a GDScript twin used when the library is absent
  (1.00's `scripts/horde_native.gd` pattern) until the NDK is installed. Then: `platform=android arch=arm64` in
  `tools/build_native.py`, `android.*` lines in `game/bin/horde.gdextension`, and `bin/*` out of the Android preset's
  `exclude_filter` (1.00 put it there).
- **No on-screen text without the owner's words.** None of the three needs any; an Options switch for the render
  thread would, so that one asks first (section 3.5).

---

## 1. Where a frame goes after 1.00

Night 10, base built, a Flyer swarm and two Boss Flyers, PC, 1.00's A/B (`work/v100/perf/ab_native2`, the native
half; *measured*):

| Part | ms | What it is | Technique |
|---|---|---|---|
| Physics-step scripts | 5.7 a step | the host's tick: each infected's chase and its `move_and_slide` (41-47 µs each, 1.26 ms a step), the floodlight lure, the Flyers, the way-in field | 3 |
| Physics engine (Jolt) | 1.8 a step | bodies, ragdolls of the dead, hit boxes | untouched |
| Process | 2.5 | figures posed (`clips.advance`, `skeleton.advance`), interpolation, sounds, UI | 1 in part |
| Post: flush + draw | 1.9 + 4.2 | the renderer's CPU side on the main thread, ~900-980 draw calls | 2 |
| The frame | median ~16 ms (62-64 fps) | p99 34 ms; 147-266 frames over 25 ms a minute | all |

The infected's own tick (`SURVIVE_PERF_TICKS`, ms a tick, *measured*): infected 4.05, of which chase 1.23, lure 1.23,
stalkers 0.61, way in 0.31, nearest 0.25, the field 0.24.

**What 1.00 learned about the native boundary** (`tests/native_same.gd` timings, same input both ways, *measured*):

| Function | GDScript | native | faster |
|---|---|---|---|
| the way-in field (whole run) | 14.1 ms | 2.0 ms | 7.0x |
| the way-search (over ground already read) | 10.5 ms | 1.6 ms | 6.4x |
| one edge's cost | 4.15 µs | 1.76 µs | 2.4x |
| `lure_near` | 8.6 µs | 4.4 µs | 2.0x |
| `lamp_on` | 1.39 µs | 1.39 µs | 1.0x |

C++ pays for loops over data it owns. A function that is mostly reads of GDScript members and Dictionaries costs the
same either way: C++ reads them through the same Variant lookups GDScript does. That is why 1.00 left `chase()` in
GDScript (it is mostly member reads and writes on the figure, plus engine calls), and it is the core of technique 3.

**Smoothness is the 1% low.** A median of ~63 fps against a 1% low of ~32 is the jitter a player feels. The likely
mechanism (*to check first*, section 2.5 step 1): the physics runs at 60 Hz and the frames at ~60 fps, so one slow frame
owes two physics steps in the next, each ~7.5 ms (scripts + Jolt), and that frame runs 25-30 ms. Anything that makes a
step cheaper, or takes the draw off the main thread, shrinks those frames more than it moves the median.

**After the render thread (1.00, *measured*, `handoff.md` section 9.4).** With the draw off the main thread, frames
without a physics step run at a 4.6 ms median (218 fps), and frames carrying one at 11.5 ms (87 fps; p99 18.8). About
half the frames carry a step at 150+ fps, so the 1% low (~56-60) is now set entirely by the step. In those frames:
5.4 ms of the host's physics-step scripts, plus ~3.9 ms of engine work around the step (Jolt's body-state callbacks
for ragdolls and hit boxes, the transform flush; a native profiler is needed to split it). **Technique 3 is now the
main lever**, with a profiler look at that engine part beside it.

---

## 2. Technique 1: Zero-allocation gore

**1.01: built and measured** (`docs/v101/handoff.md` sections 2-5). Kept: the gore's voices in a ring, splats and spots
used again, and the drops' arcs and flight in C++ (`GoreNative`); the same blood to the bit (`tests/gore_same.gd`). Left
as they were, because measured worse: restarted burst emitters (a storm's frames 1.2-1.4 ms slower at the median) and a
body's wound marks moved between hit boxes (slower than new ones). The gore storm: frames over 16.7 ms 104-129 → 36-41.

### 2.1 What

Every hit builds and frees nodes in the frame of the hit. In `scripts/blood.gd` today:

| Call | Per call | Made | Freed |
|---|---|---|---|
| `_burst` (up to 3 a physics frame) | 2 `CPUParticles3D` (`BloodMist` 10-27 particles, `BloodDrops` 22-65), ~16 properties set each | `add_child`, `emitting = true` | a `SceneTreeTimer` each, `queue_free` at 1.0 / 1.3 s |
| `_splat` → `_decal` (2-6 a hit, more for pellets) | a `Decal` node, 15 properties | `add_child` to the world or a prop | `_keep_decal` frees the oldest past `MAX_DECALS` |
| `_sound` (1-2 a hit) | an `AudioStreamPlayer3D` | `add_child` | when it ends |
| `mark_wound` | a `Decal` + a `Tween` (size, position) | `add_child` to the hit box | the holder's oldest past 6 |
| `pool` (a body at rest) | a `Decal` + a `Tween` + a sound | as above | as above |

A shotgun volley into a crowd does this dozens of times in one tick. The technique: a pool per kind, made behind the
loading screen (where `blood.warm` already runs), taken and given back instead of made and freed. Same look, same
counts, same places, same order of random draws. Only the node churn goes.

### 2.2 Why (numbers)

- *Measured in 0.91* (PvP, `pvp-perf` notes): ~0.7 ms of blood nodes per hit, a figure's reparent at death ~0.8 ms,
  the kill feed ~0.7 ms. Those land in the frame of the kill, which is the frame the player is watching.
- *Measured in 0.85*: the first burst of a game cost 13 ms until its materials were warmed (`blood.warm`). The
  material side was fixed then; the per-hit node side never was.
- Pools make gore **cheaper**, so the same frame budget carries more of it. That is the opposite of a cut.
- It helps technique 2: fewer render objects created and freed in one frame means smaller bursts on the render
  thread's command queue.

### 2.3 What it never changes

The number of particles, decals, sounds and wounds; their sizes, colours, lifetimes, places and parents (a splat on a
`RigidBody3D` prop still rides the prop; a wound still hangs on its hit box); `MAX_DECALS`; six wounds per holder;
the order of `randf()`/`randi()` calls (taking from a pool draws nothing random). The flat marks on phones
(`InteriorBloodMarks`, `flat`) are already batched and stay as they are.

### 2.4 Design

- **`scripts/gore_pool.gd`** (one per `InteriorBlood`, made in `setup`, filled in `warm`), one ring per kind:
  - **World decals**: `MAX_DECALS` `Decal` nodes made at warm-up under one world holder, `visible = false`.
    `_decal()` takes the one `_keep_decal` would have freed (the oldest), sets the properties the constructor set
    (size, textures, modulate, fades, cull mask, distance fade), shows it. The visible set is then exactly today's
    (today the oldest is freed the moment the next one is made). A splat on a prop reparents to the prop (today's
    rule); when that prop leaves the tree (`tree_exiting`), its decals go back to the ring, not with it.
  - **Wound decals**: each holder's list of six reuses its own oldest (today: free, then new). When a figure is freed
    (its corpse cleared), its wound decals go back to the pool first (`figure.gd` free path).
  - **Bursts**: a ring of `BloodMist` and `BloodDrops` `CPUParticles3D` sized to what can be in flight: up to 3 bursts
    a physics frame, the longest life 0.85 s, so the worst case is ~150 each. Start with 48 of each, and when the ring
    is empty, take the oldest still emitting (count how often that happens in the gore storm; grow the ring if ever).
    Reuse = set `amount`, velocities, scale, `global_transform`, then `restart()` (checked present in 4.7.2).
    `CPUParticles3D` has no `amount_ratio` in 4.7.2 (only `GPUParticles3D` does, checked), and setting a different
    `amount` resizes the emitter's particle arrays. That is still far cheaper than a new node, `add_child` and a
    timer, but measure it in the gore storm; if it shows, key the rings by amount (mist is `10 + int(power * 7)`, drops
    `22 + int(power * 18)`: a few dozen values at most) so a reused emitter usually keeps its `amount`.
  - **Sounds**: a ring of 24 `AudioStreamPlayer3D` under the world, round-robin, taking the oldest finished (or the
    oldest playing when all play, which is what the engine's own voice limit does anyway). Gore sounds are short: check
    each is decoded once to WAV (0.91's `scripts/quick_sound.gd`: Ogg `play()` costs ~0.5 ms on the main thread).
  - **Tweens** on wound runs and pools: one list in `InteriorBlood._process` that grows each listed decal by the same
    sine ease and time (`Tween.TRANS_SINE`, `EASE_OUT`: `sin(t * PI / 2)`), instead of one `Tween` object each.
- **Deaths**: the census in step 1 lists what a death makes (figure reparent into the corpse holder, the kill feed's
  line node, corpse bookkeeping, bleeders). Pool what is made; never delay the ragdoll (it switches in the same physics
  step as today).
- **The global random number generator.** `CPUParticles3D` draws its randoms from the engine's global generator,
  the same one GDScript's `randf()` uses. *Checked in 4.7.2* (a probe project): seeded the same, `randi()` after five
  frames differs when a 30-particle emitter fired in them, and is the same for two identical emissions. It draws as it
  emits, frame by frame, so the scripts' random sequence already depends on frame timing today (the game is not
  frame-exact deterministic). A restarted pooled emitter should draw as a new one does; the identity test (2.6) checks
  it by comparing the generator's state after a seeded volley both ways. The same fact is why GPU particles for blood
  are not a same-result change (section 6).

### 2.5 Order of work

1. **Spike census and the gore storm** (a day). Add to `tests/survive_perf.gd`: the physics steps in each frame
   (count `_physics_process` marks between `_process` marks) written beside each long frame, so the double-step
   mechanism in section 1 is confirmed or ruled out; and `--gore-storm`: seeded, a shotgun volley into six infected
   every 0.5 s at night 10, logging per-hit cost (`Time.get_ticks_usec` round `blood.wound` and the figure's damage)
   and `Performance.OBJECT_NODE_COUNT` before and after.
2. World decals (the biggest count), then bursts, sounds, wound decals, tweens: one kind at a time, each behind
   `--ab=gorepool`.
3. The death path: census, then pools for what it makes.
4. Identity test (2.6), then the suite.

### 2.6 Prove and measure

- **Identity** (`tests/gore_same.gd`, into `tools/run_mission_suite.py`): the same seeded scene hit the same way with
  pools off, then on, in one process: every visible decal's transform, size and textures; every burst's amount,
  lifetime, transform; every sound's key, place and volume; every wound list; and the global generator's state after
  (`seed(n)` before each run, then compare one `randi()` after). A pass is all equal.
- **Measure**: the gore storm's p99 and worst frame; night 10 `--ab=gorepool`; phone mode.
- **Targets**: per hit under 0.15 ms (from ~0.7); the gore storm's worst frame under 25 ms on PC; the node count flat
  through a storm once warm.

### 2.7 Risks

- A reused node keeps old state (a fade, a half-run tween, an old parent). Reset every property the constructor sets,
  in one `_reset_*` function per kind that is also what the warm-up calls.
- Props freed with decals on them: reclaim on `tree_exiting`.
- Memory: the pools hold what is on screen at the cap today; no new memory past the cap.

### 2.8 Effort and gain

2-4 days. Low risk. Phones gain as well (their particles and sounds). *Estimate*: no visible change to the median,
a clear one to fights' worst frames, and it is the safest first step.

---

## 3. Technique 2: The threaded frame (separate render thread): **done in 1.00, on by default on Windows**

Done in the same 1.00 run, after the owner asked for "more powerful ways ... without sacrificing anything". The full
account (numbers, files, what was checked) is in `handoff.md` section 9; this section keeps the plan's shape.

### 3.1 What

Godot's renderer on its own thread (`rendering/driver/threads/thread_model.windows=2` in `project.godot`; the command
line's `--render-thread safe` goes back to the old way, `--render-thread separate` forces it anywhere). The main thread
queues the frame's drawing and goes on to the next frame's scripts and physics while the render thread draws.

### 3.2 Why 0.97 measured so little, and what 1.00 measured

0.97 measured +5-7% median. **Something on the main thread asked the renderer a question every frame**, and every such
question (a `RenderingServer` getter that returns a value) waits for the render thread to finish everything queued:
the overlap the thread is there for was thrown away each frame. Two askers:

- the game itself: the adaptive render scale (`scripts/performance.gd`) read the card's time
  (`viewport_get_measured_render_time_gpu`) every frame; now four times a second (the same 0.5 s mean, the same one
  decision a second);
- the measuring harnesses: `tests/survive_perf.gd` read draw calls and objects (`Performance` render monitors) every
  frame, `tests/coop_perf_sweep.gd` too; now every 30th frame.

With the askers quiet, night 10 with the swarm (PC Forward+, High, 1920x1080, `survive_perf.gd --mix --wave=10
--flyers`, interleaved runs; *measured*):

| | median fps | 1% low | p99 ms | frames over 25 ms |
|---|---|---|---|---|
| safe (the old way), 4 runs | 63.2-67.0 | 31.5-35.8 | 27.9-31.7 | 73-148 |
| separate, 6 runs | 111-186 | 55.0-61.7 | 16.2-18.2 | 1-7 |

The median spread in separate mode is what the camera looks at (the forest or the base): the main thread is no
longer the limit in frames without a physics step. Load times are the same (Survive ready in 1.28-1.37 s against
1.31-1.55 s).

The whole squad run, place by place (`coop_perf_sweep.gd`, PC, High, 1920x1080; *measured*):

| | before (safe) | after (separate) |
|---|---|---|
| slowest place's median | 84.5 fps (floor2) | 109.7 fps (floor2) |
| places under 100 fps median | 7 of 63 | 0 |
| places under 144 fps median | 25 | 6 |
| median of the places' medians | 167.4 | 263.4 |
| lowest 1% low | 39.7 | 51.1 |
| per-place median gain | | 1.44x (0.96x-2.33x) |

Full per-place table: `handoff.md` section 9.7.

### 3.3 What it never changes

The simulation: physics, AI, gore and the network are computed exactly as before, on the same threads. The suite's
checks pass as before (handoff section 9). What changes is when the draw happens: up to one frame later (at 150 fps
about 7 ms). The owner's playtest of the EXE decides whether the aim feels right.

### 3.4 Hardening checklist: what was found

1. **Read-backs**: the per-frame ones were the whole story (3.2). What is left reads once (captures, the menu still,
   `--capture` tools, map building behind loading screens: `surface_get_arrays` for merges and shapes). Survive's load
   time is unchanged.
2. **Big per-frame buffers** (`multimesh_set_buffer`): not measured on their own; the gains above include their
   copies into the queue. Nothing changed.
3. **Renderer signals**: in 4.7.2 Separate mode `frame_pre_draw` / `frame_post_draw` are emitted on the main thread
   (checked with a probe), so gun.gd's `await frame_post_draw` and the crowd clock are safe.
4. **Shader compiles**: still warmed behind the loading screens as before.
5. **Gore storms**: the suite's Survive rows (sieges, swarms, the stalkers) pass; no command-queue warnings. One
   test (`survive_extras`' barrage) waited by game time for something that happens on the wall clock, which the
   faster frames exposed; fixed in the test.
6. **The world ring**: `instance_set_visible` calls are queued; nothing reads back.
7. **The GDExtension**: no renderer calls.
8. **Phones and OpenGL**: phones are untouched (the setting is `.windows` only). OpenGL on its own render thread
   can crash in 4.7.2, so a PC that falls back to OpenGL is put back on one thread by `boot.gd`
   `_render_thread_guard` (a per-PC settings file and one fresh start; `handoff.md` section 9.2), and the suite's
   OpenGL rows run with `--render-thread safe`.
9. **Physics on its own thread**: tried, not adopted (`handoff.md` section 9.5: the game's per-frame ray casts fail).

Engine messages seen only in Separate mode: 3-9 `_texture_2d_update: p_image is empty` errors a run, at boot and when
the squad comes in (the engine's own texture updates, likely the font glyph cache; no game script calls that path).
Every HUD string and marker was compared on the same screen in both modes: all there, same glyphs. The experimental
warning is printed at start.

### 3.5 Order of work (as done)

1. Probe the signals' thread and the read-backs. 2. Quiet the per-frame askers. 3. Measure interleaved runs and the
whole-run sweep in both modes. 4. Default on Windows only. 5. The suite. 6. The EXE. **Still open: the owner's full
playthrough of the EXE with it on** (0.97's condition), then publish only on the owner's word.

### 3.6 The way back

- Command line: `Interior.exe --render-thread safe`.
- Without the command line: a file `override.cfg` beside `Interior.exe` with the two lines
  `[rendering]` and `driver/threads/thread_model.windows=1`.
- For good: remove `driver/threads/thread_model.windows=2` from `game/project.godot` and export again.

### 3.7 Risks

An experimental engine mode upstream: crashes at quit, bugs in rarely used APIs. Mitigation: Windows only, the way
back above, the suite run both ways before releases while it stays experimental upstream. **New rule for every later
change: no `RenderingServer` getter, `Performance` render monitor, `get_image()` or `surface_get_arrays` in a per-frame
path.** One such call a frame takes back most of this gain.

---

## 4. Technique 3: The native horde (the infected's step state and loop in C++)

### 4.1 What

Move the per-infected step **state** (the members `chase()` and its callees read and write each tick) out of
GDScript into packed arrays owned by a native `HordeStep` (C++, `native/horde/src/`), and run the step for every
infected in one native call a tick. Each infected's `move_and_slide` is called from C++ directly
(`CharacterBody3D::move_and_slide` through godot-cpp, no Variant), on the same body, in the same order as today.
Things the game's scripts must see (a swing starting, a pose change, a light prop shoved, a vault, a detour) are called
back inline where their order matters, or returned as an event list applied after the loop where it does not.

Then the parts that read nothing another infected's step writes (the lure's choice of lamp, the nearest target, a new
way-search over ground already read) run on worker threads (`WorkerThreadPool`), joined before the sequential slide
loop.

### 4.2 Why (numbers)

- *Measured*: chase's own GDScript is ~17 µs a call (profiled), ~0.5 ms a tick, beside 1.26 ms of slides; the lure
  tick 1.23 ms; the Flyers' `_fly_tick` 0.61 ms; nearest 0.25 ms; `_infected`'s own loop 0.25 ms.
- *Measured in 1.00*: the same arithmetic runs 2-7x faster in C++ **when its data is native**, 1.0x when it is not.
- *Estimate*: the scripts' part of the infected tick 4.0 → 1.5-2.0 ms a step (the slides' 1.26 ms stay: they are the
  engine). That is ~2 ms off a ~16 ms frame on the median, and up to ~4 ms off a double-step frame. The first
  milestone (step 3 in 4.5) measures this on the chase alone before anything else moves.

### 4.3 What it never changes

`move_and_slide` (same body, velocity, order), hit boxes (figure.gd's lazy hits, `tell_hits`), ragdolls (death still
goes through figure.gd), the AI's decisions (same inputs, same maths, same branches), tick rates (every infected every
tick, as now). Floating-point identity, as 1.00: MSVC `/fp:precise` (no fused multiply-add), GDScript's types kept
(scalars are double; `Vector3` components are 32-bit floats, and `Vector3 * float` rounds to them), the engine's maths
called through `UtilityFunctions` (`sin`, `atan2`, `lerp_angle`, `exp`, `roundi`) so the same library answers.

### 4.4 Design

- **The store.** One slot per infected; `horde_slot` on the figure. Packed arrays per field (timers, pace, flags,
  goal, goal yaw, path index, sway phase, lure lamp id, stall time, lean grace); paths as one flat
  `PackedVector3Array` with per-slot offset and length. Position and velocity stay in the `CharacterBody3D`
  (read and written through godot-cpp's native calls each tick, which are cheap: no script lookup).
- **Who else reads it.** The inventory (step 1) lists, for each field, every script outside the chase that reads or
  writes it (network snapshot, hit code, the squad's AI, the debug menu, tests). Fields only the chase uses live
  native only. Fields others read are written back to the figure after that infected's step (one set per field), so
  every other script reads what it reads today. Measure the write-back: if it eats the gain, those readers move to
  accessors (`Horde.goal_of(figure)`), one reader at a time.
- **Order.** `survive.gd` `_infected` walks `enemies.keys()` and runs each infected's parts (lure, nearest, way-in,
  chase, ...) one infected at a time. A slide moves a body that a later infected's slide can meet, so the slides stay
  sequential in today's order. A part may be batched across infected (all lures first, say) only if it reads nothing a
  slide or another part writes in that tick. Lure (lamps, pieces), nearest (the squad's places) and the way-search
  (ground, pieces) qualify on first look; the inventory confirms or removes each.
- **Calls out.** `pose`, `_start_swing`, `_swing_on`, `try_vault`, `_shove_light`, `_unwade`, `clip_playing`,
  `pick_clip`, `nav.path` (already native inside), `nav.waypoints.detour`, survive's `_at_piece` and `_hit_player`.
  Each is ~1-2 µs through `Object::call`. Count them per tick in a siege (step 1): a walking infected should make
  none in most ticks, so the loop pays them only on events.
- **Threads** (the second phase, after the single-thread port passes identity): `WorkerThreadPool::add_native_group_task`
  over the batchable parts, joined before the slide loop. The way-search reads ground lazily through ray probes, and
  probes must run on the main thread (physics queries). So in a worker, a search that meets unread ground stops and
  is run again on the main thread at the join: same function, same answer. 1.00's test showed a second search over
  the same ground reads nothing new, so in a siege this is rare. The search deadline (3 ms, wall clock) is
  time-dependent today and stays so; in parallel it is checked per search, as now.
- **The GDScript twin stays.** Every port keeps its GDScript body, chosen by `HordeN.native` as in 1.00, both covered
  by the identity test. Android uses it until the NDK is here.

### 4.5 Order of work

1. **Inventory** (a day): every member `chase()` and its callees read and write (figure.gd ~1386-1567 in 1.00's
   numbering); every other reader of each (grep across `scripts/`); every random draw (`randf`, `randi`, `rng.*`) and
   time read (`Time.get_ticks_msec` in the sway direction) on the way; callbacks per tick, counted in a siege.
2. **The shadow harness first** (into `tests/native_same.gd`, a "chase" phase): each tick, for a few infected, save
   their state (members, the body's transform and velocity, the server's body state), run the GDScript chase and
   record (place, velocity, members, calls out), restore, run the native one, record, compare. Restore through
   `global_transform`, `velocity` and `PhysicsServer3D.body_set_state` so the server's body matches (a slide reads
   the server). Random draws: `seed` the global generator the same before each side. Time reads: pass the same value
   to both. If an exact restore cannot be made, fall back to a two-process replay with a recorded clock.
3. **Chase alone, state still in GDScript**, read into C++ locals once at the start of each infected's step and
   written back once at the end. Measure. If the reads and writes (fields x ~1.4 µs x 2) eat the gain, go straight to 4.
4. **Native-owned state** for the chase's own fields; write-back for shared ones.
5. **The lure tick, nearest, the Flyers' `_fly_tick`** (stalkers.gd: Dictionary state → packed), the same way, one at a
   time, each behind the identity test.
6. **Worker threads** for the independent parts.
7. Suite, A/B, EXE, handoff, as every release.

### 4.6 Prove and measure

- **Identity**: the shadow harness on the built base, the worn base and a 45-second real siege (1.00's three
  settings), in the suite (`native_same`).
- **Measure**: `--ab=native` (already in `survive_perf.gd`), with the steps-per-frame record from 2.5 step 1 to see
  the double-step frames shrink.
- **Targets**: physics-step scripts at night 10 ≤ 3.5 ms (from 5.7), 1% low ≥ 40 fps, frames over 25 ms halved.

### 4.7 Risks

- **Scope.** The chase reaches many systems. Mitigation: one part at a time behind the delegation, each passing the
  identity test before the next starts.
- **Hidden randomness and clocks** in the callees: the inventory lists them; the harness seeds and feeds both sides.
- **The network**: the host's snapshot reads figure members (place, goal, pose): write-backs happen before the
  snapshot is taken (check `session.update_avatars` order against the physics tick).
- **Phones**: the twin until the NDK; then a second build and the same identity test on the device.

### 4.8 Effort and gain

1-2 weeks. Medium-high risk (size, not novelty: 1.00 built the toolchain, the delegation pattern and the identity
test). *Estimate*: the largest script gain left, ~2 ms a step.

---

## 5. Summary and order

| | Technique | Aimed at | Gain | Effort | Risk | Phones |
|---|---|---|---|---|---|---|
| 1 | Zero-allocation gore | fights' worst frames | per hit ~0.7 → <0.15 ms (*estimate*) | 2-4 days | low | yes |
| 2 | Threaded frame (**done, 1.00**) | 1% low, frames over 25 ms | night 10: median 63-67 → 111-186, 1% low 31-36 → 55-62, frames over 25 ms 73-148 → 1-7 (*measured*) | done; the owner's playtest left | medium | Windows only |
| 3 | Native horde | physics-step scripts | 5.7 → ~3.5 ms a step (*estimate*) | 1-2 weeks | medium-high | after the NDK |

**Recommended order now: 3, then 1** (2 is done). With the draw off the main thread, the frames that carry a physics
step set the 1% low, and technique 3 is what makes the step cheaper; technique 1 takes the hit and death spikes out of
those same frames. *The text below was written before 2 was built.*

**Recommended order (as first written): 1, 2, 3.** Gore pools are cheap, safe, and make the render thread's queue calmer. The render
thread is the largest pacing gain and is already measured. The native horde is the largest script gain and the
largest job. They stack: 1 and 3 shrink the main thread's work, and 2 overlaps what is left with the draw. With all
three, the frame is bounded by the slower of the main thread (*estimate* ~9-11 ms at night 10) and the render thread
plus GPU (~6 ms of CPU-side draw today). That puts 80-100 fps at night 10 on this PC within reach, with every body,
hit box and drop of blood still in it. That is an estimate of what these three make possible, not a promise: each
step is measured on its own before the next.

## 6. Looked at and not chosen

- **Cutting slides, cheaper Jolt settings, shared poses, a non-physical far horde, frozen corpses**: each changes
  what the player sees or can do. Out under the ground rules.
- **Posing on worker threads** (scene thread groups, or `clips.advance` / `skeleton.advance` for many figures from
  `WorkerThreadPool`): process is 2.5 ms, mostly posing. But a figure's pose reaches `BoneAttachment3D` gear, the
  bone simulator's bodies on wounded figures, animation signals into GDScript and the renderer's skin updates, and
  which of those are safe off the main thread in 4.7.2 is an engine question not yet answered. A one-day experiment
  after technique 2 (whose thread rules it shares), not a plan yet.
- **GPU particles for blood** (`GPUParticles3D.emit_particle` from one emitter per kind): removes the per-burst node
  entirely. But the particles' randomness would move from the engine's global generator to the GPU, which changes the
  global random sequence the scripts draw from: a same-result question to settle first. Technique 1 gets most of the
  gain without it.
- **Merging each corpse's skinned surfaces into one mesh** (fewer draw calls): only worth it once the draw is the
  limit, which technique 2 decides; looks (gear, hair, cosmetics) make it a combinatorial job.
