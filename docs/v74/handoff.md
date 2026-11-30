# 0.74 handoff: the hospital and the Rip Room scanned and fixed end to end; the Berserker

Owner (2026-11-27): "at the Hospital level and Rip Room level, completely scan through all the nook and cranny and
detect any unusual broken textures, broken paths, wrong collision or lack of collision, wrong object or lack of
object, blandness, etc etc etc and fix all. At the Rip Room 3rd to 5th floor, occasionally the players may encounter
the special zombie 'Berserker' that is on four running and can jump high and stick to walls like Lurkers in Resident
Evil, they still have normal zombie health but they are tricky to kill since they jump and jump. then rebuild and
republish the new version."

Work, logs and pictures: work/v75/.

## 1. How it was scanned

| Scan | What it finds | Tool | Before | After |
|---|---|---|---|---|
| Drawn vs solid, at every hospital and Rip Room debug jump (26), 32 m round each | FAKE: drawn, walked through; INVISIBLE: solid, nothing drawn | tests/fake_audit.gd (+ work/v72/by_line.py) | 191 fake spots, 167 invisible | 109 fake (cloth: ward curtains, the ballroom's velvet drapes, the breathing curtain; stair nosings), 49 invisible (see 6) |
| Faces of two materials in one plane (z-fighting: flicker), and pieces touching nothing (floating) | every box and model of both levels dumped at 21 jumps (each floor while it is loaded) | new: tests/surface_audit.gd + tools/surface_audit.py (`--tol`, `--place`) | 448 face pairs (0.3 mm), 185 floating pieces | 16 face pairs (small, far), 24 floating (the neon sign's beads, on their wires) |
| Holes, the ways round triggers | walk floods with the player's climbing | tests/coop_hole_audit.gd (suite rows hospital_holes, rip_holes) | pass | pass |
| By eye: 61 views of every room, work light | blandness, wrong or missing things | tests/rip_views.gd, work/v75/views.json, sheets work/v75/sheet_*.jpg | | |

## 2. What was fixed

Z-fighting, at the root: `outer_kit` `zguard` (on for the hospital and the Rip Room): every drawn box and cylinder
grown by a hair that is the same for each material and differs between materials (0.6 to 4.2 mm, given out in turn);
colliders keep their sizes. Then by hand: the hospital's pavement over the road (360 m2 of flicker), door-frame heads
under their lintels, window frames, wainscot and rail ends inside their walls, the roof's front parapet over the front
wall, the third stair's wall slope, the ballroom terraces' edge strips.

Floating: hospital ceiling panels set into the tiles (`tube`), the laboratory's hex lights into its ceiling, the
skyline's windows on their buildings' faces (and no skyline block across Doctor Louie's hallway), the ambulances'
back doors hinged on the body, the ER's monitors on the wall on brackets, the theatre's trays on a trolley, the
serving line's guard on posts, the third floor's key cabinet, electrical panels, fuse box and the director's screen
against their walls and on their floors and desks; rubble (`outer_kit.rubble`) heaped from the ground (a core in two
tiers where asked); the hospital's heaps (`heap_h`) built on three tiers; Rip Room LEDs on what they are fixed to, the
ballroom's candle sconces on the pine (their candles in cups), the chandeliers on their chains, the neon heart and star
hung on wires, the atrium's collapsed stair from the floor to the wall.

Collision: the street's rubble walls, the lobby stair's rubble, the way north and the east hall's rubble now drawn as
big as their colliders (fallen slabs stood on edge all round, chunks at their feet); the barricades rebuilt as rows of
furniture filling their boxes; the scrub room's door shut by a cabinet jammed in it (a tall invisible box stood over
the tipped shelf); the lobby's glass front stops a body only where a pane is (broken-out ground panes are open: shards
in the frame corners, glass on the floor); solid now: lamp posts, wheelchairs, standing oxygen, the morgue's drawers,
the anaesthesia machine, the fume hood, knocked-over chairs (low, stepped over), the flare stand, the fireplace's
opening; stair railings' colliders follow their stairs (`outer_kit.railing`: a level box at the flight's middle height
before, everywhere).

Wrong objects: the hallway of doors' wainscot, chair rail and skirting broken at all sixteen doorways and the way in;
the pool room's pink band no longer crosses the arcade's opening.

Blandness: the ballroom's terraces and floor laid with 28 banquet tables (cloths to the floor, plates, glasses,
candles, a few lit; six velvet chairs each, some pushed back or lying on their backs; all solid); the pastel office's
cubicles have screens, keyboards, papers and chairs; the hospital's electrical room panels have doors, handles,
warning plates and conduits.

The town: `mission._next_variant` no longer picks the Rip Room's runners (since 0.73 one could turn up anywhere at
4.3 m/s) or the Berserker.

## 3. The Berserker

| Part | What | Files |
|---|---|---|
| Model | rip_berserker (INFECTED 92, `mission.BERSERKER`): a gaunt man, drained near-white skin, long matted hair, a torn stained sando, worn grey trousers, barefoot, hands and feet black with grime, fresh blood down the chin. 20,216 triangles. | tools/blender/human/build_zombies.py (Blender 5.2 command line) |
| Clips | bz_idle, bz_run (a four-limbed bound, 0.5 s), bz_wind, bz_leap, bz_land, bz_swipe, bz_hit, bz_cling, bz_crawl; every hand and foot contact measured at the floor. Into the infected's shared library when the Rip Room is built. | tools/blender/human/berserker_clips.py, build_berserker.py -> assets/characters/zombies/berserker_anims.glb |
| AI (host) | Runs on all fours at 5.4 m/s by the infected's own pathing (`chase`, its clips through `figure.clip_map`). Now and then: POUNCE (crouches 0.38 s, then lands on whoever it hunts from 5-15 m: 10 HP and thrown back), HIGH (someone 1.6-8 m above within 13 m: straight up onto where they stand), WALL (leaps onto a wall 2.3-4 m up, flat against it head down, creeps down toward them at its crawl's pace, drops on them). DODGE: hit (80 %) or lined up in someone's sights (within 6 degrees for 0.3 s), it springs 3-6 m to the side or onto a wall. Every leap checked clear along its arc. Usual health (90), usual damage, usual death and gore. | scripts/coop/berserker.gd; mission.gd (`spawn`, `make_enemy`, `tick`, `render`, `build_riproom`, `berserker` debug command) |
| Every peer | on a wall: its pitch from the clip it plays, its yaw from the host (no new network data) | berserker.gd `render` |
| Where | Floor 3: 55 % a run, one flat on the pine wall ahead of the squad when the runners come out of the curtains, waiting until someone comes within 16 m. Floor 4: 55 %, one of the changing rooms' four. Floor 5: always one out of a second-storey door if the run has met none, 33 % one out of a fourth-storey door. In the atrium a Berserker is let go only 9 m below everyone (it climbs). | riproom.gd (`bz_met`, `_berserker`) |
| Debug | `berserker` (console), "Berserker ahead" (Debug menu, The infected) | mission.gd, debug_menu.gd |

## 4. Checks

- tests/berserker_check.gd: 23/23 (work/v75/bz.log): clips, kind, health 90, speed, on all fours, onto a wall and flat
  head down on its face, off it onto the player (200 -> 190 HP), dodges a round (and the round still hurt), dodges the
  player's sights, jumps up onto the ballroom's gallery, three 30-point rounds put it down, the pine-wall one waits and
  drops when someone comes, the atrium's second storey, the town's spawns. Suite row `berserker`.
- Mission suite on the final code: 34/34 (work/v75/suite.txt 32/34; the two reruns 2/2: coop_squad's infected was a
  random kind and could be a 130-HP maintenance man (pinned to a townsperson), dodong_escort_fight lost Dodong to ten
  infected once and passed on the rerun).

## 5. Performance (NOW standard; work/v75/perf_pc.log, perf_phone.log)

PC (Forward+, High, 1920x1080) and phone mode (gl_compatibility, 1600x720, quality 0): fps median / 1% low / worst ms / draws. Phone rows marked * are from the re-measure after the export's fresh bake (work/v75/perf_phone2.log): in the first phone sweep, run on a stale bake, the lobby had one 232 ms frame (a draw stall) and the stack one 337 ms frame; neither came back.

| Place | PC | Phone mode |
|---|---|---|
| jump hospital | 325.5 / 121.4 / 10.0 / 200 | 185.2 / 88.3 / 13.6 / 246* |
| jump hosplobby | 423.4 / 147.6 / 9.4 / 205 | 217.4 / 92.2 / 13.1 / 248* |
| jump hospstairs | 362.5 / 141.9 / 12.0 / 68 | 325.9 / 133.9 / 11.9 / 107 |
| jump hosp2f | 217.8 / 83.8 / 17.5 / 199 | 207.1 / 84.9 / 14.1 / 177 |
| jump berido | 439.6 / 116.2 / 11.1 / 47 | 295.2 / 117.7 / 10.5 / 111 |
| jump kitchen | 276.1 / 83.6 / 13.1 / 178 | 210.9 / 73.5 / 15.1 / 206 |
| jump records | 483.1 / 167.0 / 7.7 / 79 | 285.6 / 115.2 / 12.2 / 154 |
| jump hosp3f | 529.1 / 179.6 / 7.9 / 50 | 264.8 / 86.6 / 13.6 / 148 |
| jump labdoor | 487.3 / 171.7 / 7.0 / 60 | 320.9 / 91.0 / 13.0 / 120 |
| jump lab | 178.8 / 67.4 / 19.9 / 176 | 108.0 / 60.9 / 18.4 / 296 |
| jump lucky | 214.2 / 73.1 / 15.8 / 79 | 191.9 / 67.4 / 17.3 / 146 |
| jump hosproof | 285.5 / 87.6 / 12.8 / 53 | 230.6 / 71.8 / 18.7 / 110 |
| jump louie | 197.2 / 76.1 / 15.1 / 308 | 177.0 / 75.2 / 16.7 / 301 |
| jump riproom | 443.3 / 190.3 / 6.7 / 246 | 374.7 / 148.3 / 10.2 / 139* |
| jump ripstack | 424.1 / 183.3 / 9.0 / 192 | 390.5 / 134.4 / 9.2 / 122* |
| jump ripgallery | 426.1 / 164.8 / 8.0 / 177 | 411.5 / 146.6 / 12.7 / 103* |
| jump rip2 | 369.1 / 156.2 / 8.6 / 376 | 332.0 / 128.5 / 9.7 / 164 |
| jump riphall | 400.5 / 195.2 / 11.1 / 206 | 298.5 / 122.6 / 11.3 / 174 |
| jump rip3 | 428.4 / 177.6 / 6.6 / 165 | 354.2 / 132.1 / 10.2 / 122* |
| jump ripmez | 444.6 / 190.2 / 8.3 / 139 | 359.7 / 143.0 / 17.6 / 135 |
| jump rip4 | 424.1 / 183.4 / 8.2 / 180 | 346.0 / 144.1 / 8.8 / 150 |
| jump ripdive | 399.5 / 101.6 / 10.5 / 75 | 401.6 / 104.0 / 12.1 / 99 |
| jump rip5 | 441.5 / 168.7 / 9.0 / 112 | 371.3 / 139.4 / 15.0 / 116* |
| jump riptop | 396.4 / 127.1 / 95.6 / 310 | 274.4 / 29.8 / 33.8 / 139* |

PC: every place over the 144 fps median (lowest: the laboratory's fight, 178.8), no frame in play over 25 ms. Phone mode: every place over 60 (lowest: the laboratory, 108), no frame in play over 33 ms. The atrium's top (riptop) is measured as the run is won there: its long frames (PC one of 95.6 ms, phone 30-34 ms) are the results screen, not play (0.73: 24.7 / 33.7).

## 6. Text on screen added (all of it, verbatim)

- Debug only: the button "Berserker ahead"; the console command `berserker` and its replies "A Berserker." and "No
  room for one there."
- Release notes: tools/release/notes/0.74.0.md.
- No name, tag or caption for the Berserker in play.

## 7. Build and publish

- Version 0.74.0 (export_presets.cfg: Windows file/product version, Android version/name 0.74.0, code 74; project.godot).
- Windows: tools/export_windows.py (world meshes and boot manifest re-baked first): builds/windows/Interior.exe (109 MB)
  + Interior.pck (1551 MB), Sleep-0.74.0-windows.zip (1660 MB); the EXE's start-up: menu frame at 20.2 s
  (work/v75/export_windows.log). The EXE jumped straight to rip3 (the ballroom's banquet tables) and hosplobby
  (`--coop-jump=... --coop-jump-capture=`): work/v75/exe/, work/v75/exe_sheet.jpg.
- Android: `--headless --path game --export-debug "Android" builds/android/Interior.apk` (862 MB).
- Published (standing order: build = publish): `publish.py stage --notes tools/release/notes/0.74.0.md`, `upload` (19
  new chunks, 0.03 GB), `activate` (0.74.0 live in every launcher), `apk` (862 MB), `site` (79 files). Log:
  work/v75/publish.log.
- Pictures sent to the owner: work/v75/berserker_views.jpg (on the pine wall head down, crouched before a leap, its
  idle crouch, the run).
- Not done: git commit (not asked).

## 8. Not done / open

- Invisible colliders left by the audit: the burnt sedan outside the hospital (drawn instanced, which the audit does
  not see: a false one), the second floor's shelf tops in the records room (reached only by climbing the shelves), the
  ground and second floors' back walls round the hidden stair (behind the hatch once it is shut).
- The Berserker crawls only down a wall (its clip's way); along a wall it stays put.
- Floors 6 and 7 of the Rip Room and the forest exit (the owner's next session).
- No physical phone: phone numbers are this PC on the phone renderer.
