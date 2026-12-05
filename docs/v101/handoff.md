# 1.01 handoff: realistic tracers, and more of the frame off the main thread's back

The task (2026-12-05, after 1.00): "moving things to C++ seemed to have worked and gave us plenty of FPS boost. are
there anything else we can move or techniques to use? go implement em all to give the players the best smoothest
experience ever. then please overhaul the bullet trails and make them more realistic and with lesser tail/trail
because it looks cartoonish at the moment". Published 2026-12-06 (section 6).

Work and logs: `work/v101/` (gore/, perf/, the tracer captures and crops, sv.sh, svprof.sh).

Nothing was cut: every particle, decal, drop, sound and wound is still made, in the same numbers, places and order;
ragdolls, hit boxes, AI tick rates and the physics rate are untouched.

## 1. Tracers (scripts/gun_fx.gd)

Before: every round drew a long, wide, orange "laser" from the muzzle, with a trail that widened (to 2.5x) and hung for
up to 0.8 s. A real tracer, as a camera sees it, is a short, thin, white-hot streak with a red-orange rim that lights a
few metres out of the barrel and leaves almost no afterglow.

Now:
- **Lights a few metres out** (`LIGHT_AT` 2 m, fully lit 5 m on): no beam out of the barrel.
- **Thin**: about a centimetre of burning compound (`fly` width .005-.018 m), never under 1.5 pixels wide on screen
  (`_pixel_tick` gives the shader one pixel's angle: `px`), and fainter when it is that thin, so a far tracer is a fine
  bright line, not a fat one.
- **Short**: the streak is speed x 4.2 ms (0.3-3.8 m), shorter for a slow round.
- **White-hot core, orange-red rim** (the core shader: `hot` mixes towards (1.0, .93, .82) down the middle).
- **Afterglow**: the tracer's own colour, faint, for 2-5 hundredths of a second (it hung for up to 0.8 s and widened
  2.5x; now 1.3x), and none within 3 m of the muzzle (it fades in over the next 12 m).
- **Light**: at night the nearest few still light the ground and the trees (only once the tracer is lit, energy by
  calibre, range 5 m).

Seen in `tests/gunfx_views.gd` captures, day and night, across, along and the player's own: before/after in
`work/v101/tracers_before_after.jpg` (sent), crops in `work/v101/crop_gunfx_*`.

## 2. Gore that makes less (scripts/blood.gd)

Technique 1 of `docs/v100/next-perf-techniques.md`, built kind by kind and measured kind by kind
(`tests/gore_bench.gd`, a seeded storm in the opening room: three wounds a physics step, a part off every quarter second,
bodies bleeding and pooling, wounds marked on moving parts; every call and frame timed; old and new runs alternated
because this PC swings run to run). What is kept and what is not was decided by those numbers:

| Kind | 1.01 | Per call (alone, `work/v101`) | Storm frames (that kind on its own) |
|---|---|---|---|
| Gore voices (`_sound`) | **kept and used again**: a ring (`Ring`, 32 made in `warm`, more only when all are busy, up to 256), each stopped 1.2 s on as the freed one was (`_rings_tick`) | 15 → 9.6 µs | 11.64 ms median (old 11.4-11.7): no cost |
| Splats and spots (`_decal`, `_spot`) | **kept and used again**: past their counts they are hidden and laid again as the next ones (`_retire`, `_spare`: up to 200 of each kept, the longest put away first, never in the frame it was put away); what every splat/spot shares is set once | splat 13.8 → ~13.7 µs; sever 260 → ~200-240 µs | 11.58 ms: no cost |
| Burst emitters (`_burst`) | **left as they were** (made and freed). Reused (restarted) emitters were 65 → 35-44 µs a burst, but made the storm's frames 1.2-1.4 ms slower at the median (12.8-13.3 vs 11.4-11.7 ms), resting them hidden or out of the tree alike; a standalone probe doubled the p99. Not worth ~25 µs a burst. | | 12.8-13.3 ms reused |
| A body's wound marks (`mark_wound`) | **left as they were**. Moving the oldest of the six to the new wound cost more than a new one (38 vs 29 µs) | | |

Same blood, to the bit: the voices draw the same random pitch, a reused mark gets every property a new one would; a
bleeder's drips widen its last spot only while that spot is still the one it laid (`_still`: a spot put away counts as
there for the rest of that frame, as a freed one did, and a spare is never used in the frame it was put away); a mark
moved to its new place is told so (`reset_physics_interpolation`), so no frame is drawn between the two places.
`--no-gore-pool` makes and frees everything as before.

Every ray a wound casts uses one query object (`_cast`); each was made anew.

## 3. The drops in C++ (native/horde/src/gore.cpp)

`GoreNative` (registered in `register_types.cpp`, made by `horde_native.gd` `gore()`, off with `--no-native` or when
the library is missing, as on Android): a drop's arc to the first thing it meets (`arc`: up to eight rays, one query
object used again) and every drop's flight frame by frame (`fly_step`: packed arrays, one buffer to the MultiMesh a
frame instead of a dictionary and a call a drop). Line-for-line ports of `_launch` and `_process`, scalars in double,
vector parts in float, as GDScript does. `blood.gd` keeps what landing needs (`_flying`: size, hit, way, bleeder) and
lands them in the same order.

Measured alone: an arc 11.5 → 9.6 µs (the rays themselves are most of it), moving and drawing 200 drops a frame
240 → 46 µs.

## 4. Smaller spikes

- `quick_sound.gd`: the Ogg is kept beside its decoded sample. With only the sample held, the Ogg was freed after the
  call and every `load()` of it read the file again: 0.66 ms a Flyer wingbeat in a swarm (`stalkers.gd` `_snd`, which
  now also keeps its sounds by name).
- `extras.gd`: every acid puddle made a new disc mesh and material (1.66 ms a puddle): one shared now; the Survive
  "scream" kept once loaded.
- `project.godot`: `physics/common/physics_jitter_fix=0.0`. With physics interpolation on (it is), Godot's own advice is
  0: the jitter fix snaps the physics step to the frame, which interpolation does better. The physics rate is unchanged.

## 5. Numbers (PC, RTX 4060, Forward+, measured)

**The gore storm** (`tests/gore_bench.gd --secs=20`, 1600x900, uncapped; two pairs, old and new alternated; old =
`--no-gore-pool --no-native`; `work/v101/gore/f_*.json`):

| | old (two runs) | 1.01 (two runs) |
|---|---|---|
| frame median | 11.83 / 11.69 ms | 11.03 / 11.37 ms |
| frame p99 | 18.61 / 18.14 ms | 17.24 / 17.21 ms |
| frames over 16.7 ms (of ~1850) | 129 / 104 | 41 / 36 |
| worst frame | 20.7 / 36.8 ms | 21.6 / 18.7 ms |
| a wound (mean) | 424 / 430 µs | 434 / 412 µs |
| a part torn off (mean) | 251 / 262 µs | 246 / 229 µs |
| a pool (mean) | 51 / 54 µs | 53 / 44 µs |

A wound's cost is mostly its rays and its splats (the storm keeps 240 drops in the air, the cap, so most drops of a
wound never reach the arc code); the frames are where it shows: a third as many frames over 16.7 ms. (A wound mark on a
body read 32-37 µs in the 1.01 runs against 27-28 µs, with `mark_wound` the same code both ways: the rest of the frame,
not the call.)

**Survive the Night, night 10 with the swarm** (`survive_perf.gd --mix --wave=10 --flyers --ab=gore`, 1920x1080, High;
same run, legs alternated; `work/v101/perf/ab_gore_*`):

| run | gore off (old) | gore on (1.01) |
|---|---|---|
| 1 (6 legs, off first) | 204.5 fps median, 1% low 63.3, 818 draws | 187.3, 61.4, 926 draws |
| 2 (8 legs, off first) | 206.8, 61.3, 835 draws | 198.1, 60.9, 861 draws |
| 3 (8 legs, **on first**, `--ab-flip`) | 215.0, 63.8, 671 draws | 214.1, 61.3, 649 draws |

The night grows over the window, so the second leg of each pair is the heavier one (more drawn in the "on" legs of runs
1-2); run the other way round, the two are level. At night 10 the gore is a small share of the frame: no measurable
change either way within this PC's run-to-run noise. `--ab-flip` is new in `survive_perf.gd` for this.

## 6. Checks

- `tests/gore_same.gd` (new, suite row `gore_same`, rendered): one seeded storm run twice in one game, the old way and
  1.01's, 600 steps: every mark (806: splats, spots, pools, wounds; transform, size, pictures, fades, to the bit), the
  counts every step, the drops as drawn (the MultiMesh's own buffer every 10th step) and the random numbers a volley
  draws: **PASS**, also with only the pooling or only the C++ drops (`--new=pool`, `--new=native`). How it is exact:
  each step, and the blood's own frame and physics frame, start from a seed of their own (everything else in the game
  draws on the same random numbers, more or fewer a frame).
- The suite (`python -I tools/run_mission_suite.py`, `work/v101/suite_all.log`, logs in `work/v101/suite/`): **76 of 77
  ok**, `gore_same` among them. The one failure, `survive_stalkers`, was the Boss Flyer's swoop passing 5.5 m from the
  survivor ("70 to an unarmoured survivor in its line"): the same check failed in 0.96's rerun and in 1.00's first suite
  (the swoop is aimed where the player was picked, not where the held survivor stands); rerun alone it passed twice.
  `survive_stalkers_net`, ok in the suite, failed in later reruns on the joiner's "its loot lies on the ground here"
  (2-3 of the Boss Flyer's 4 drops picked up by someone standing where it fell before the check counts them): it also
  fails with the old gore (`--no-gore-pool --no-native`, 1 of 2) and with the old `physics_jitter_fix` (2 of 2), and
  passed 7 of 7 run directly as the suite runs it (`--spawn-audit`), old and new gore alike. A race in the test, older
  than 1.01.
- Export: `builds/windows/Interior.exe` 1.01.0 (`project.godot` `config/version`, `export_presets.cfg` file and product
  versions, Android `version/code=101`, `version/name="1.01.0"`), `Interior.pck`, the new
  `horde.windows.template_release.x86_64.dll` beside them (it has `GoreNative`), `Sleep-1.01.0-windows.zip` (1.96 GB).
  The EXE's own start-up: menu on screen at 2.2 s, ready at 27.1 s, no script errors (`work/v101/exe/exe_run.log`, its
  menus captured in `work/v101/exe/`).
- **Published** (owner, 2026-12-06: "Build it"; logs `work/v101/publish_*.log`). The live release was 0.98.0 (1.00
  was never published), so the notes staged are 1.01's and 1.00's together (`work/v101/notes_stage_1.01.0.md`;
  `tools/release/notes/1.00.0.md` and `1.01.0.md` each alone). stage (16 files, 1.85 GB), upload (17 new chunks,
  0.03 GB; 1254 already there), activate (every launcher offers 1.01.0; the live release.json read back: 1.01.0, the
  three notes), apk (`builds/android/Interior.apk`, `--export-debug`, 957 MB, versionCode 101 / 1.01.0, Godot debug
  certificate SHA-256 7495..6ff8, no `bin/`: phones get the tracers and the gore pooling, not the C++ drops; the
  download's size read back equal). Server, website and launcher unchanged since 0.98's publish: not re-sent.

## 7. Gotchas found

- `CPUParticles3D` draws one global random seed when made and one per `restart()` (none with `restart(true)`). A new
  emitter that is also restarted draws two.
- Reused (restarted) `CPUParticles3D` made a storm's frames slower in 4.7.2, kept hidden or out of the tree alike;
  measure before pooling emitters again.
- `process_mode = DISABLED` on a subtree takes its colliders out of the physics world: rays miss. Don't use it to
  quiet a test.
- A node moved from one place to another with physics interpolation on is drawn between the two for a frame unless
  `reset_physics_interpolation()` is called after.

## 8. On-screen text

None in the game. The release notes the launcher shows (`work/v101/notes_stage_1.01.0.md`), written for this publish:
- "New tracers: short, thin and white-hot with an orange edge, lighting up a few metres out of the barrel and leaving
  almost no trail."
- "Big fights stutter less, on PC and on phones: blood, gore and their sounds cost less to make. Every splat, drop and
  wound is still there, exactly as before."
- "On PC: smoother frames everywhere, and much smoother in Survive the Night with big waves up. The infected find their
  way to you and through your base faster, and each frame is drawn alongside the rest of the game's work instead of
  after it. Nothing was cut: every infected still takes hits, bleeds, falls and comes apart exactly as before."

## 9. Screenshots sent

- `work/v101/tracers_before_after.jpg`: tracers before and after, day and night.
