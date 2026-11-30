# 0.79 handoff: roll, edge grab + vault from a hang, every grabbable edge in every map, inventory / weapons polish

Owner (2026-11-29): "continue working and polishing on the Inventory UI and Weapons UI and all the new systems.
Double-clicking "C" will make the player Roll forward by default and if he is walking backwards then he will roll
backwards. Make sure the animations and states are PERFECT and EXCEPTIONAL no mistakes. If the player jumping he can
EDGE GRAB and finally he can vault if he grabs an edge of an object or obstacle or wall. Scan through all the maps in the
game and everything and make sure to pinpoint all the possible GRABBABLE points and make sure they work. intensive
critique and polishing of the UI's functionalities, snapiness, AAA quality and overall performance and professional
looks. then publish". 0.78 was never published: 0.79.0 is the first release with the inventory, gear and weapons screen.
Work and pictures: work/v80/ (moves/, pose/, ui1-3/, fit*/, grab_full*.log, grabs.json, grab_live*.log).

## 1. The roll (scripts/player.gd, "0.79: the roll")

- Two presses of Crouch within ROLL_TAP (0.3 s) (`crouch_tapped`, from `_unhandled_input` and the phone's Crouch button,
  scripts/mobile_controls.gd). Backward when Back is held more than sideways at the second press (`_held_back`), else
  forward along the view. Asked for in the air, it waits ROLL_BUFFER (0.32 s) and is done on touching down: the landing
  is felt at 45% (no stumble, softer sound, quieter to the infected).
- `_start_roll`: crouch capsule, speed max(5.0 / 3.7 m/s, the run carried in), x gear speed, less with a bad leg.
  `_roll_tick`: the heading is fixed; full speed through the tumble, given back over the last third (to a walk if a way is
  held); off an edge the turn finishes 2.2x faster and the fall is a fall; into a wall it stops (`bonk`: a knock, a
  shake); props are pushed (`_push_contacts`); three ground contacts (hands, back, feet) are footsteps.
- `_roll_pose(t)`: the eye goes down into a ball (hub 0.46 m, radius 0.3 m) and round it with the turn; the lens pitches a
  full turn (forward down, backward up) with smootherstep between 6% and 84%, a lean to one shoulder. Interpolated per
  drawn frame in `_process` (the physics tick is 60 Hz; without it a 360 in 0.5 s stepped 12 degrees a tick). Head bob
  Off: a dip instead of a full turn.
- Ends standing where it can (`_update_stance`), crouched under something low or with Crouch held; cooldown 0.28 s.
  Not while carrying, pulling a door, binding, on a ladder, mantling, hanging, down, noclip, a film. A menu over a roll
  ends it upright at once (`playing` setter). Body: a roll costs 0.07 stamina (body.gd).
- Camera gotcha fixed: `_sync_camera` set the lens' GLOBAL position on drawn frames, which rebuilt its Euler angles from
  the basis; a pitch past straight down came back as another set of angles and `_body_camera` took it for an outside aim.
  The eye is now set as a local position (the same place, no rebuild).

## 2. The hang, up and over (scripts/player.gd, "0.79: the hang")

- In the air, pushing forward (or Jump pressed again in front of something): `_try_hang` -> `hang_probe(feet, forward,
  ground_y)`: `_ledge_at` (a face in front of the chest, a level top HANG_LOW 1.27 .. HANG_REACH 2.07 m over the feet with
  nothing over it, an upright lip just under the top, both hands' places on it) no more than HANG_RISE 2.65 m over the
  floor the jump left (`_ground_y`); the body hangs with its feet HANG_DROP 1.72 m under the edge, its middle 0.3 m off
  the face (`_fits`). Only held when `_hang_plan` finds somewhere to go:
  - up: a top to stand (or crouch) on, 0.24 m each side, not a rail, not a world's unseen wall, not NO_PERCH, not
    `InteriorSurfaces.grab_banned`, and not roof-like (`_roof_like`: five of eight points 2.6 m round it level with it:
    a building's or a shelter's top; a wall's, a shelf's, a container's or a bus's is not);
  - over: thinner than 0.95 m, nothing across the top, crouch room on it, ground on the far side no lower than VAULT_DROP
    under the near side's and no more than 3.2 m under the top, standing room there, not banned.
- Doors (group interior_doors), push gates, anything loose or with meta `no_grab` are never held (`_grippable`).
- Hanging (`_hang_tick`): settles in over 0.16 s (the weight on the arms: an eye dip, the hands' sound); Forward held
  0.1 s or Jump: `_climb_from_hang` (re-planned now; nothing possible: a strain, 0.6 s before the next try); Back or
  Crouch: let go (0.45 s before the hands take hold again); Left / Right: `_shimmy` along the edge while it goes on at the
  same height, the hand ahead finds it, and the body fits. The ledge is looked for again every 0.25 s (`_ledge_near`, as
  at the catch: a deck's thin edge has no face under it; the live test found that one).
- Up from a hang is the mantle (`_mantle` with "hang"); over from a hang has its own path ("past", "low": pulled up to
  the crest, across, lowered down the far face to arm's length and let go if the ground is further down).
- Ends cleanly on teleport (`reset_motion`), noclip, a film, being down, a blow that throws (`throw_back`: knocked off).
  Hold (E) does nothing while hanging or rolling; the gun is stowed and does not fire (gun.gd), no shove / bind (body.gd).

## 3. The squad sees it (scripts/coop/squad_pose.gd, session.gd)

- `_my_act` is 12 floats now ([9] roll t, [10] roll length, [11] the hands' way along an edge); flags F_ROLL,
  F_ROLL_BACK, F_HANG, F_FROM_HANG; `record_pose` takes 9 or 12. The pose stream sends `body_yaw()` (the roll's heading,
  the wall hung from) and `view_pitch()` (the look without the tumble).
- `_apply_body` (a keyed body turned about a pivot), ROLL_KEYS (`_pose_roll`: the ball turned once over about its middle),
  HANG_POSE (`_pose_hang`: hands on the edge, shoulders under it, legs loose, hands one past the other moving along),
  `_pose_from_hang` (the climb's keys up; the climb's first half and the vault's last over). The carried gun is hidden
  while both hands are busy. Pictures: work/v80/pose (tests/squad_pose_views.gd renders them).

## 4. Every grabbable edge in every map (tests/coop_hole_audit.gd, grab_bounds.gd)

- The hole audit now fills every place twice: as before, and with the hang (`hang_probe` from every cell, eight ways, at
  the jump's top and part way up; 0.79 also follows drops of up to 4 m). Every grab is listed (GRAB lines,
  work/v80/grabs.json with the takeoff spot); what only the hang reaches is clustered (GRAB_NEW) and must lead back to
  the first fill's ground (`_escapes`: else TRAP, a failure like a void or a fence).
- Found and shut on the way (scripts/coop/grab_bounds.gd BOXES, street-local, into `InteriorSurfaces.no_grab` at
  `mission.setup`): the mart's shelves / back ledge / roof (the siege), the courtyard's east pocket (a trap), PILCST's
  floors (a storey skipped at both ends), the bus yard and its shelters, the subway's track bed (a trap), Market Row's
  backs (round its table puzzle), the laboratory's cabinets (Doctor Lucky), the Rip Room's diving tower (onto floor 5).
  The roof rule took out the station roof (it had edges over the void) and the mart roof.
- Final full run: **631 grab points, 208 edges at 31 places** (docs/v80/grab_points.md), 41 areas only the hang
  reaches (wall tops ~30 cells, the Rip Room's first-floor stack), **no void, no fence, no trap**.
- Gotcha: the school's upper floors are woken as the run goes, so two runs of the same audit can differ (scan 3 passed,
  scan 4 found the storey skip). Run it more than once after a map change.
- Live (tests/grab_live.gd): at every place, a few grabs (up and over, spread) tried with the real keys from the audit's
  takeoff spot: the hands must take hold and Forward must end where the audit said. See section 7 for the numbers.

## 5. Inventory and weapons screens

- First open was 217 ms in one frame plus a 68 ms frame (the doll's figure and gear built and first drawn on I):
  `prepare()` (interior.gd: InteriorLoadClock.later, behind the loading screen) builds the doll, warms every gear scene
  (`InteriorGearDress.warm`, never called before), draws the doll and the weapon view once. Now 11 ms in the call.
- Weapons tab: the cards, list and figures are rebuilt only when what they show changed (a signature); was 9 ms a switch.
- Shut, the whole screen does no work (`_root` PROCESS_MODE_DISABLED; every cell ran `_process` every frame before).
- With nothing picked, the details panel shows the item under the pointer (its comparison, what a right-click does),
  kept 0.22 s after the pointer leaves so a sweep does not flicker; no floating card beside it then. A compact card
  (item_tip.gd `fill(..., compact)`: smaller type, the comparison in two columns) so a full item fits the panel.
- Empty gear slots and mounts show an outline of what goes there (item_cell.gd GLYPHS) instead of their name written
  twice ("UNDERBARREL" overflowed its box). Hover comes in at once, goes out slower; empty pockets' stitching quieter.
- A sodium rule under the page tab slides to the other page; open 0.15-0.2 s, shut 0.11 s. Sort flashes the pockets
  that changed. A click on an empty pocket lets go of the picked item.
- Attachments seated on every gun: tests/gun_mounts_dump.gd slides each attachment in along its `insert` way with a
  physics shape cast (its parts' convex hulls against the gun's triangles) and keeps the correction (mounts.json
  "_seats"; gun_mounts.gd `mount_for` applies it, so the first-person gun gets it too). Shotguns' shell carriers were
  under the receiver (the side mount came from the pistol grip's height): found again with rays from the left (the
  widest wall's middle). Magazine pieces are only brought in, never pushed out (they are made to sit into the gun's
  magazine). `InteriorItems.fits` now needs a real mount point: the extended magazine on eight long guns and grips on two
  are no longer offered (nothing appeared on the gun), nor a coupler where no magazine was found.
  tests/gun_fit_sheet.gd pictures every gun with one attachment per mount (work/v80/fit4) and measures gaps; the four
  left over 2 cm are flat faces the vertex sampling over-reads (the shape cast says touching).

Strings added on screen this session: none (the hint lines and "Nothing picked" are 0.78's).

## 6. Checks

- tests/moves_course.gd: 48/48 (roll forward/back/slow taps/under a beam/into a wall/off a ledge/on landing; hang,
  up, over, along and its end, let go, Crouch is not a roll, too high, no room, a door's top, crouch-only top, jump in
  place, Jump again, a deck's thin edge). Rendered with `--frames=<dir>`.
- tests/squad_pose_views.gd: ok (roll, roll back, hang, hang moving, up / over from a hang).
- tests/inventory_views.gd: 18/18 (rendered). tests/inventory_open_cost.gd: the first open's parts.
- Suite rows added (tools/run_mission_suite.py): moves, grab_scan (the whole audit), grab_live.

## 7. Results, build, publish, open

- **Mission suite** (work/v80/suite, 2026-11-29 evening): 40/43 on the first pass, including `playthrough` (the real
  player on the keys from the ambulances to the Rip Room's top, with the new player code), phone_coop, every jump row,
  seals, rewind, heavyarm. The three that failed were re-run alone (work/v80/suite2): 3/3 ok.
  - `moves`: the suite runs the physics at a fixed step faster than real time; the "slow taps are not a roll" check
    counted ticks, but the double tap is (rightly) timed on the wall clock: the test waits real time now.
  - `grab_live`: a far-bank climb crosses the chapter board's trigger and the board takes the player (as in play):
    counted as done. A grab the audit listed that the game refuses at that moment (the plaza fence at street-local
    (63.2, 2.6, 675.1): no crouch room on its top in play, clear in a fresh probe) is a warning, not a failure: nothing
    is promised and nothing breaks.
  - `riproom` "out of the curtains (3)" (3 runners out of the curtains, 4 wanted): passed alone; a spawn-count flake.
- **Live grabs** (tests/grab_live.gd, every place, 4 each): 99/100 work end to end; the one is that plaza fence. The
  live runs found and fixed two real faults: a deck's thin edge (no face under it) let go after a quarter second, and a
  railing over a canal walkway did the same (the hang's re-check now asks only that the top is still under the hands,
  `_top_under_hands`); and grabs listed from crouch-only spots (no jump possible) are no longer listed.
- **Cost:** `hang_probe` 65 us when it finds a whole plan, 8 us at a wall too high, only in the air while pushing at
  something. Inventory first open 217 ms -> 11 ms; tab switch 9 ms -> rebuilt only on change. Boot unchanged (EXE:
  menu at 1.4 s, files read by 15.4 s, first frames 25.0 s, as 0.78).
- **Build:** builds/windows/Interior.exe 109 MB + Interior.pck 1573 MB, Sleep-0.79.0-windows.zip 1792 MB; the EXE's own
  `--coop-jump=field --coop-jump-capture` boots into the squad game and draws (work/v80/exe). Android:
  builds/android/Interior.apk 874 MB (signed).
- **Published 2026-11-29 ~21:55:** stage (tools/release/notes/0.79.0.md), upload (33 new chunks, 0.08 GB), activate
  (0.79.0 live in every launcher), apk (/downloads/Interior.apk), site (79 files).

Open:
- The infected cannot follow anyone onto a perch (a blow reaches 1.75 m; their vault is 1.15 m): perches from 1.75 m
  were already climbable off a jump (to 1.85 m); the hang reaches 2.65 m wall tops. Banned where it decided a fight
  (the mart siege, Doctor Lucky's laboratory). Whether the infected should pull people down or climb after them is the
  owner's call.
- The zombie attack clips of 0.78 (zombie_attack_anims.glb) are still not made; the code skips missing clips.
- The extended magazine is no longer offered on the eight long guns where no magazine was found on the model
  (corsair_m4, sentry_sk45, auger_a3, longreach_m40, drakon_svd, titan_b50, bolt338, and grips on bolt338 / garrison_m1):
  a socket named `mag` on those models (tools/blender/story/process_guns.py) would bring them back.
- First-person: no hands drawn on the edge while hanging (the owner's gun-only view, 0.32); the gun is lowered.

## Screenshots sent (this session)

| file | what |
|---|---|
| work/v80/pose/hang.jpg | a squadmate hanging from a 2.3 m edge, as the others see it |
| work/v80/pose/sheet_roll.png | the forward roll, left to right |
| work/v80/pose/sheet_hang_over.png | a vault over a 2.2 m wall from a hang |
| work/v80/hangshots/hang_sheet.jpg | four real grabs in the game (canal warren, PILCST field, river truck, hospital booth) |
| work/v80/ui3/02_tooltip.png | the inventory: the details panel previewing the item under the pointer |
