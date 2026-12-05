# 0.91 handoff: Survive the Night PvP made fast (PC and phones), nothing cut

Owner (2026-12-03): "plenty of optimization problems in the Survive the Night PVP mode. please make sure that it's a
consistent 100-200 FPS all throughout especially when just using Low-Mid graphics! Do all the techniques and make sure
it's ultra smooth without sacrificing physics and gore. Then publish all." Work, logs and renders: work/v91/.

Nothing was cut: physics rate, ragdolls, hit boxes, wounds, blood amounts, gore cuts, AI tick rates and the AI's
behaviour are as they were. Every gain is less work done for the same result, work moved off the main thread, or work
done once (behind the loading screen) instead of in the frame that needs it.

## 1. What changed, by where the time went

Measured with tests/pvp_perf.gd (12 v 12, 1920x1080 rendered and uncapped, a fixed walk own base -> middle -> convoy
-> flank -> ridge -> their base; `--profile` splits every frame into physics scripts, physics engine, process, flush
and draw; `--phys-split` times each physics script group; `--tick-trace` the host tick's parts).

- **The hidden lobby room** (scripts/coop/squad_room.gd): its SubViewport world kept processing under the match. Off
  while it is not shown.
- **The town under the forest** (survive.gd `_put_town_away`): nodes that set their own process mode kept running
  after the town was put away; now every one is disabled.
- **The forest's ground** (forest.gd): a chunk's ground (17x17 heights, normals, colours) was worked out in the frame it
  was drawn, 7-14 ms, asking the height four times per corner. Now each point once (same samples, same normals), on a
  WorkerThreadPool job (`_ask_ground`, `GROUND_JOBS` 3 ahead of the stream), and kept (`ch.ground`) so a chunk let go of
  and drawn again costs nothing. `_notification` waits for jobs on exit.
- **The AI's ways** (pvp_bots.gd): `find_way` (AStarGrid2D) runs as a worker job (`_ask_way`/`_ways_tick`, one at a
  time); the piece marking waits for it and runs at most every 10 ticks. One standing still on the floor is not slid
  (`still`: no move_and_slide while it wants no move, the floor looked at again every 12th tick).
- **Figures** (figure.gd): pose rate by distance and view (`POSE_HZ`, zoom-aware: a scoped view keeps the far ones
  full rate); the three side bands are one small skinned mesh (`wear_band`, a material per side, on the body's own Skin); meshes that
  bind the same bones share one Skin (`_share_skins`).
- **Grenades** (grenade.gd): every blast made new materials, freed with the effect, so every blast compiled its shaders
  again: 22-50 ms in one frame. The fire, smoke, soot and spark materials are made and built at setup (`get_rid()`)
  and shared (`_burst_material`).
- **Sounds** (new scripts/quick_sound.gd, `InteriorQuickSound.of`): starting an Ogg Vorbis sound set up its decoder
  every play, 0.5 ms on the main thread (a figure's every shot, each wound twice, every gunfire sound). Short (<= 4 s),
  non-looping Oggs are decoded once (the engine's own decoder, `AudioStreamPlayback.mix_audio`, at the mix rate) into
  an AudioStreamWAV (`load_from_buffer`, 16-bit, mono when both channels match): 0.002 ms a start. Used by gun_fx,
  blood, zombie `_stream` and figure `sound`; gun_fx.warm converts every gunfire sound and the figures' shot, cry and
  fall behind the loading screen. 115 sounds = 9.3 MB, 0.5 s to convert all (only those used are converted).
- **Phones** (survive.gd `_warm_view`, now also called by pvp.gd `render`): PvP never ran Survive's phone warm-up
  view (it has its own `render`). Added to it for both modes: every forest model as a MultiMesh of one and the forest
  ground, a torch-like SpotLight3D and a flash-like OmniLight3D over all of it (a phone readies each look again for
  each kind of light that first falls on it), a grenade blast, and in PvP a banded fighter and a lootbox per side.
  PvP lootboxes share their meshes and looks (`box_node`).
- **Loot on the ground** (survive.gd `draw_drops`, both modes): what is taken up is kept hidden, up to six of a kind
  (`_drop_pool`, `_keep_drop`), and laid again for the next drop of that kind instead of a new model each time.
- **Resource pickups** (survive.gd `_warm`, `_draw_pickups`): the field lays its 46 in the first frames of a match; only
  two of each were made behind the loading screen, so 36 were made in one frame (9 ms). Now about as many as it lays
  (`PICK_WARM`: wood 26, stone 12, scrap 6, cloth 4, powder 3) are made behind the loading screen, and any made in play
  are made three a frame at most (`PICK_NEW`).
- Earlier in the run (same version): session `update_avatars` reads its per-tick values once, gun_fx's sound queue is
  looked over only when the soonest is due, separation reads every bot's position once a tick.

## 2. Numbers (this PC: Ryzen 7 5700X, RTX 4060; Forward+ unless phone)

12 v 12, 1920x1080, rendered and uncapped, `--front`. Final runs walk the round's preparation at the base first
(`--prep`, new) and then the walk. "Over 25 ms" counts the test's own first frame (~62 ms, the frame the walk starts in).

| Graphics | Median fps (before -> after) | 1% low fps | Frames over 25 ms | Worst leg's median |
|---|---|---|---|---|
| Low | 95.4 -> **133.4** (150.2 in the run before the corpse fix below) | 43.8 -> **71.5** (73.7) | 45 -> **2** (1) | 108 (down the middle) |
| Mid | 98.6 -> **155.2** | 48.3 -> **75.1** | 17 -> **4** | 111 (down the middle) |
| High (no run before the work) | **152.9** (164.3 in a repeat) | **73.5** | **2** | 109 (down the middle) |
| Phone mode (Compatibility, 1600x720, Low; in brackets the first phone run of the work) | **102** (112; machine noise, see below) | **60.3** (68) | **3** (9), worst **38 ms** (153) | 94 (down the middle) |

Low, per leg (final): preparation 135, own base 163, down the middle 108, at the convoy 113, to the flank 153, over the
ridge 126, their base 142 (1% lows 68-87). Mid: 152 / 177 / 111 / 143 / 197 / 155 / 147. High: 138 / 154 / 109 / 113 /
157 / 166 / 206.

**Corpse fix (found by the suite):** a "dead stop posing once their ragdoll sleeps" step (figure.gd `_rest_check`) was
in this work until the end. coop_squad caught it: a skeleton whose modifiers stop is drawn in its clip's pose, so a
dead infected was drawn standing while its ragdoll lay on the ground (0.38's frozen corpses). It is gone: the dead are
posed by their ragdoll every frame, as before. The final Low run is after it (pvp_perf's check: 9 bodies, drawn within
0.5 mm of their ragdolls); Mid, High and phone mode were measured before it, with a few dead lying still per run, so
their numbers are a little high by about what one corpse's posing costs a frame (Low: 150 -> 133, inside this PC's
run-to-run swing).

Where a frame went (Low, final, ms a frame): draw 3.3, flush 1.0, physics engine 0.8, physics scripts 1.3, process 1.5;
0.5 physics steps a frame. Logs: work/v91/r_q0_fin2.txt (r_q0_fin.txt before the corpse fix), r_q1_fin.txt, r_q2_fin.txt, r_phone_fin.txt (`python -I
work/v91/sumperf.py <log>`, `python -I work/v91/legs.py <log>`).

This PC swings up to 2x run to run (one Low run of the final code gave median 340 fps, 1% low 132; the next 143):
compare interleaved runs. `--front` (new) keeps the test window in front.

## 3. What is left

- Frames with a physics step are the slow ones (Low: 9.3 ms median against 5.5 ms without): the physics engine is
  ~1.5 ms a step (368 hit-box bones, the corpses' ragdolls, 24 bodies) and the scripts ~2.5 ms (bot AI ~1.3, figures
  `update_avatars` ~0.7). Both untouchable in what they do; only cheaper ways of doing it are left.
- Draw is ~3 ms a frame on PC and follows how many figures are near and in view (each a few skinned surfaces). Turning
  the depth prepass off at start-up gave +13% on Low here but applies to every mode and every GPU: not done.
- Per event, still in the frame: a kill ~3 ms on the host (moving the figure to the mission ~0.8, the kill feed row
  ~0.7, the head wound), a hit ~0.7 ms (blood nodes: two particle bursts, decals, drops).
- A rare physics-script spike: one frame of 52-57 ms (physics scripts 29-32 ms in one step) in two of five final PC
  runs, mid-fight with 5-11 dead. Not seen again in the runs with `--phys-split` or `--tick-trace`, so not placed yet:
  the next run that shows it with `--phys-split` names the group.
- Phone mode's worst frames (34-38 ms, two a run) are in the draw (24-28 ms of it), mid-walk: a look readied the first
  time it is drawn. The warm-up view covers the forest, the figures, the lights and the blast; what is left is not
  known yet (a real phone's GPU log would show it).
- The middle of the map is the slowest place on every setting (draw: most figures in view at once).
- gun.gd `_cut_meshes` prints "Invalid array format for surface" for some weapon (seen in these runs, older than 0.91).
- Story co-op and solo convert blood and infected sounds on first use (1-5 ms once each) rather than behind a screen.

## 4. Checks

`python -I tools/run_mission_suite.py survive pvp_play gunfx lobby phone_coop coop_kits coop_squad coop_integration
debug_menu debug_equipment seals moves siege coop_store` (two at a time): 16 of 19 the first time. coop_squad failed on
"the drawn body lies on the ground" (the corpse step above: fixed, passes); survive_ladder ("at night it climbs onto
the lookout": its bot was held defending against the night's infected) and survive_extras ("it fell on them": the
barrage left 4 of 4) passed when run again on their own. Each of the 19 has passed (16 in the run, the other 3 run again after the fix). Logs: work/v71/suite/, the run
work/v91/suite.log.

## 5. On-screen text added in 0.91

None.

## 6. Builds and publishing

- builds/windows/Interior.exe + Interior.pck replaced (`python -I tools/export_windows.py`; its EXE start-up report:
  exit 0, menu frame at 29.4 s on a cold read after the export), Sleep-0.91.0-windows.zip 1843 MB.
- builds/android/Interior.apk (`--export-debug "Android"`), 947 MB.
- Published (tools/release/publish.py, logs work/v91/publish_*.log): stage with tools/release/notes/0.91.0.md, upload
  (16 new chunks, 0.03 GB), activate (0.91.0 live for every launcher), apk (0.91.0 on the server, sha256 12f131c7...),
  site (103 files). Checked on the server: release.json says 0.91.0 with the notes, Interior.apk.json says 0.91.0.
- Nothing committed.
