# 0.98 handoff: the horde drawn from baked clips, and what the reference horde does

Owner (2026-12-05): "continue. also for the handling of many enemies, entity component system and gpu animation
baking. Then head over to the folder work/Video_Ref and thoroughly study how that game handles so many enemies at once
without even breaking a sweat and having consistent 150-200+ FPS all the time like a premium AAA game."
The study of the reference videos is horde-reference.md beside this. 0.97's handoff (docs/v98/handoff.md) had its
checks, what is left and builds sections empty: filled in from this run.
Work and logs: work/v98/ (perf/, sv.sh, sv_phone.sh, crowd_shots/, crowd_check.log, lazy_hits*.log).

Nothing was cut: every infected keeps its 16 hit boxes, its ragdoll, its wounds and cut limbs; AI tick rates, the
physics rate and blood amounts as they were. A figure drawn from the bake is the same body: its hit boxes are put where
the drawn body is from the same baked poses (0.5 mm), a round's line meets them (checked), and the moment anything needs
its skeleton (a round lands, a wound, a cut, death, a new look) it is drawn whole again for good.

## 1. GPU animation baking (scripts/crowd/)

- `crowd_bake.gd` (offline, `godot --headless --path game --script res://scripts/crowd/crowd_bake.gd`, under a
  second): every clip of the infected's shared library (46 clips) played through a real AnimationPlayer on the town
  skeleton, its pose read 60 times a second, 120 or 240 for the fastest swings (each clip's own rate, chosen so a
  straight mix between two baked poses strays at most 1.5 cm from AnimationPlayer's pose between them). Writes
  `assets/crowd/zombie_anim.res`: one RGBA float texture of skinning matrices (216x2048, 4382 frames, 6.9 MB) for the
  GPU and every bone's pose for the CPU (4.9 MB), from the same pose; each clip's own bounds. All 100 infected models
  share one skin, so one bake serves every one.
- `crowd.gdshaderinc` + `crowd_skin(_normal).gdshader`: the infected's own mesh (bone indices and weights kept) skinned
  in the vertex shader from the texture, the StandardMaterial look rebuilt (albedo, roughness, metallic, specular,
  normal map). Two clip slots and AnimationPlayer's 0.15 s cross-fade; loops wrap, one-shots hold their end. Per figure
  five instance uniforms set only when its clip changes; one global `crowd_time` (project.godot) set once a frame.
- `crowd_anim.gd` (the resource, the clock): the clock runs at Engine.time_scale (the slow motion) and stops while the
  tree is paused, as the figures' AnimationPlayers do; a small node ("Crowd clock") keeps it moving in frames where no
  figure asks. `crowd_body.gd`: one figure in the crowd (its meshes hidden, drawn instead by meshes of its own with the
  crowd material, culled by the box of the clips it shows); `play`, `current`, `set_rate` as AnimationPlayer's.
- `figure.gd`: `_crowd_try` (Survive's infected with lazy hit boxes, unwounded, nothing on its bones, no second pass
  over the body, every clip it plays baked) on its first tick; `pose`/`_animate` go to the crowd; `tell_hits` puts the
  hit boxes where the drawn body is from the bake; `_crowd_leave(why)` on a flinch, a wound, a cut, death, a clip not
  baked, gear, hair or cosmetics put on, a Survive kind dressing it (specials, hunters, stalkers); its AnimationPlayer
  carries on from the clip and moment the crowd was at (0.0000 m jump, checked).
- On in Survive the Night on PC (Forward+); off on the phones' renderer (section 3: `--crowd` forces it on for tests);
  `--no-crowd` switches it off. Survive's `_warm` reads the bake and readies its material behind the loading screen.
- What the reference horde does that Sleep does not (overlapping bodies, no ragdolls, death as a particle burst, one
  shared walk) stays out: it is the physics, gore and AI the NOW standard keeps (horde-reference.md section 3).

## 2. Faults found and fixed on the way

- **A resting bone simulator leaves its hit boxes on no layer.** Godot's PhysicalBone3D clears a body's collision layer
  and mask on the physics server when its simulator is not active. 0.97's whole figures turn the simulator back on when
  told; the crowd's first version did not, and a figure drawn from the bake could not be shot (found by the new line
  test: 0 of 16 lines met it). Now its boxes are put back on their own layer when woken, the simulator left resting.
- **Told once a frame, even if moved since.** The crowd's "told this frame" key now includes where the figure stands.
- **0.97: a wound stopped following a resting arm** (the simulator rests 1.5 s after the last line; a wound hangs on a
  hit box). A wounded figure keeps its hit boxes posed (`bleed`: `_hits_keep`).
- **The clock's frame hook crashed the game on quit** (a lambda on RenderingServer outlived its script): replaced by a
  node of the tree.

## 3. Numbers

Night 10 siege with the swarm and Boss Flyers (`tests/survive_perf.gd --mix --wave=10 --flyers --profile
--ab=crowd`): the crowd off and on in alternating legs of the same run (this PC swings up to 2x run to run; only halves
of one run are compared). `crowd` A/B: on = drawn from the bake where they can be, as the game runs now; off = all
whole. New in the A/B output: each half's draw calls, how many were in the crowd on average, why they left.

| | median fps | 1% low | draw calls | process | skeletons/flush | draw (CPU) |
|---|---|---|---|---|---|---|
| PC (Forward+, High, 1920x1080), off | 52.7 | 22.7 | 929 | 3.20 ms | 2.36 ms | 4.63 ms |
| PC, on (24 of ~46 standing in the crowd) | 55.7 | 27.3 | 901 | 2.91 ms | 2.17 ms | 4.61 ms |
| Phone mode (gl_compatibility, 1600x720, quality 0), off | 52.7 | 29.4 | 569 | 3.07 ms | 2.06 ms | 5.36 ms |
| Phone mode, on (22 of 44) | 52.8 | 26.1 | 610 | 2.91 ms | 1.95 ms | 6.12 ms |

- PC: +3.0 fps median (+5.7%), 1% low +4.6 (+20%), physics-step scripts 8.24 -> 6.98 ms (no simulators set to every
  pose for the crowd's hit boxes when woken). Before each figure was culled by the box of the clips it shows, the crowd
  used one box for every pose of every clip (2.5 x 3.6 x 3.4 m, crawls included): that run measured on 57.2 / off 58.4,
  its CPU drawing 0.4 ms higher (the big boxes went into more lights' shadow passes). Per-clip boxes fixed it.
- Phone mode: nothing saved (median the same, 1% low lower, ~40 more draw calls, 0.8 ms more drawing), and the phone
  renderer readied the crowd material for each new light the first time it met it, mid-fight: 401 ms and 239 ms frames
  as the crowd switched on. **The crowd is off on the phones' renderer** (`crowd_body.gd` `_off`; `--crowd` forces it
  for tests): phones run exactly as 0.97. To be measured on a real phone before it is turned on there.
- The first crowd figure of a session cost one 72-78 ms frame on PC (the bake read, 30 ms; the shader readied, ~45 ms).
  Survive's `_warm` now does both behind its loading screen (`CrowdBody.warm`, a 64x64 viewport of its own, 4 frames):
  the first crowd figure's frame after it, 4.1 ms (a whole one's: 4.6 ms).
- Still short of the NOW targets (PC median 144, no frame over 25 ms) in this worst case. Where the rest goes and what
  can take it is horde-reference.md section 4: the host's per-infected step in GDScript (5-8 ms a physics step), the
  CPU side of drawing (~900 draw calls: each infected is 2-3 surfaces of one of 100 models, so batching by model merges
  little), Jolt ~2 ms a step.

## 4. Checks

- `tests/crowd_check.gd` (new): the bake against AnimationPlayer (7728 bone poses, worst 3.2 cm on the fastest swing,
  1.1 cm elsewhere), hit boxes from the bake against the skeleton's (0.5 mm), a round's line through
  InteriorSurfaces.seen_ray meeting the crowd figure at four spots (16 of 16; 0 of 16 before the layer fix), pictures
  of the crowd body against the whole one (under 0.15% of its pixels differ), a cross-fade's even mix, leaving the
  crowd (0.0000 m). PASS on PC; on the phone renderer PASS with `--no-shadow --crowd` (its self-shadow on the inside of
  double-sided cloth differs slightly; cast shadows on the ground are the same).
- `tests/lazy_hits.gd` (0.97's line check, 1440 lines): PASS; and `--crowd` (new: 39 of 40 walking figures drawn from
  the bake, the wounded one whole): PASS, the one shot down from the crowd ragdolls where it stood and is drawn whole.
- Every infected model's skin is the baked one (93 of 93 skinned meshes), every material converts.
- Mission suite (`python -I tools/run_mission_suite.py`, with the new rows crowd_check, crowd_check_phone,
  lazy_hits_crowd; log work/v98/suite.log, each row's in work/v71/suite/): **74 of 75** on the full run, the new rows
  included. The one that failed, survive_ladder ("at night it climbs onto the lookout": its bot stood held defending
  against the night's infected, 0.6 m up), passes run again on its own (2.0 m up, 3 of 3; work/v98/
  survive_ladder_rerun.log): the same flake as 0.92's (docs/v92/handoff.md). Nothing in 0.98 touches how the squad
  moves.

## 5. What is left

- The crowd on phones: measure on a real phone (its GPU skins the whole figures; the crowd would save that), with its
  material readied for every light it meets behind the loading screen, before turning it on there.
- The infected's per-step work in native code (a GDExtension for the chase, steering and separation maths, calling the
  same `move_and_slide`): the largest single cost left. Needs the Android NDK on this machine for the APK.
- Separate render thread (0.97's experiment: frames over 25 ms 4-5x fewer): the owner's call.
- The crowd holds only the not-yet-hit; a hit one is whole for good (its wounds hang on its bones). A wave far out in
  the forest benefits most; a close siege least.
- Ideas from the reference, the owner's call: light carrying the far horde (eyes, torches) as art direction.

## 6. On-screen text added in 0.98

None.

## 7. Builds and publishing

- `builds/windows/Interior.exe` (109 MB) + `Interior.pck` (1745 MB), `Sleep-0.98.0-windows.zip` (1854 MB), version
  0.98.0 (export log `work/v98/export_windows.log`).
- `builds/android/Interior.apk` (957 MB, `--export-debug`, version 0.98.0 / code 98; log `work/v98/export_apk.log`).
- The EXE checked on its own: `Interior.exe -- --coop-jump=survive "--coop-then=spawn 24" --coop-jump-capture=...`
  (`work/v98/exe_check/`): Survive loads (forest 686 ms, ready 1408 ms), the crowd's bake and material read behind its
  loading screen with no error, 24 infected spawned. Its four `Parameter "material" is null` lines at Survive's start
  were there in 0.92's logs too (work/v92, 2026-12-03): not from 0.98.
- The export's mesh bake could not be written (`world meshes: {"error":12}`, the file held open at that moment), so the
  build packs the bake of 2026-12-05 00:23. Nothing that bake is made from (its SOURCES scripts and the canal kit) has
  changed since: it is the right bake. The file is writable again; the next export rewrites it.
- **Published** (owner, 2026-12-05: "publish it all"; logs work/v98/publish_*.log). The live release was 0.96.0 (0.97
  was never published), so the notes staged are 0.98's and 0.97's together (work/v98/notes_stage_0.98.0.md;
  tools/release/notes/0.98.0.md has 0.98's alone). publish.py stage, upload (15 new chunks, 0.03 GB; 1239 already on
  the server), activate (every launcher offers 0.98.0), apk (957 MB to /downloads/Interior.apk), site (103 files; the
  same as was live). The VPS's relay, Caddy file and accounts server were already the repository's (same SHA-256): no
  server deploy needed.

## 8. Screenshots sent

| Picture | What it shows |
|---|---|
| `work/v98/crowd_shots/sheet_whole_vs_crowd.png` | five clips (idle_hurt, run_hurt, stagger_heavy, dual_heavy, crawl) of one infected drawn whole (top) and from the bake (bottom) |
| `work/v98/exe_check/coop_jump_survive.png` (not sent: no infected in view) | the built EXE in Survive's cabin after `spawn 24` |

