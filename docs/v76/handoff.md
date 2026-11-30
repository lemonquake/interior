# 0.76.0 handoff: the hospital and the Rip Room played through on foot

Owner (2026-11-29, with a screenshot of the hospital's ground floor: the ER's curtained bays on the left, a big empty
space ahead under black, "an invisible wall"): "what is that empty space in the Hospital level with an invisible
wall??? ... go to the Hospital outside first then play the game as if you play as the player all the way to the 5th
floor of Rip Room and see if those paths you made are ACTUALLY PATHABLE, WALKABLE, NOT BLOCKED BY OBJECTS OR WALLS
WITHOUT COLLISIONS, OR INVISIBLE WALLS ... then build the game, update the game, publish it".

Work, logs, maps and pictures: work/v77/ (play/, final/).

## 1. The empty space in the screenshot

hospital_world.gd `ground_floor`: the ER (x 10..24, z 10..21) had no west wall north of the lobby's (x 10, z 16..21).
Through it: a pocket x 2..10, z 16..21 with no ceiling of its own (the second floor's slab over it is not drawn from
the ground floor: `_view`), so black above, and at its far side (z 21) the face of `solid(h(11, C1 * .5, 25.5))`, the
"rest of the ground floor's rooms, shut" block, which draws nothing: the invisible wall. Fix: `wall_z(r, 10, 16, 21,
0, F2 - .3, WALL)`. The old scans missed it: fake_audit scanned 20 m round each debug jump, and nothing walked there.

## 2. tests/playthrough.gd: the real player, on the keys, the whole way

`godot --headless --fixed-fps 60 --path game --script res://tests/playthrough.gd -- [--audit] [--shots] [--from=leg]
[--only=leg] [--dbg=x,y,z] [--view=jump:x,y,z,yaw,pitch:label] [--out=dir]`. Suite row `playthrough` (2700 s).

- From the bridge's board: the ambulances (talk), inside (shutters), round to the stairwell and up, Doctor Berido
  (through the crawl hole), the kitchen's ladder, the vents, the drop into the records room, the bookcase, the hidden
  stair, the five things, the laboratory door, the lab, Doctor Lucky (`debug_kill`), the catwalk ladder to the roof,
  the steel stair to Doctor Louie, following him down his hallway, his door, the board; the Rip Room's five floors:
  the stack, the first stair, the key, every door tried from the nearest, each stair up, the diving tower, the atrium
  storey by storey to the top door (stage WON). No teleports between steps (hospital_check and riproom_check
  teleport: the stairwell, the hidden stair's top and the Rip Room's stairs had never been walked).
- Each step: a flood of every spot the player's own body reaches (cost-ordered: walking 10, a jump +300, a drop
  +30, a ladder 60, a climb 80), then the player walked along it with forward / jump / crouch / sneak and the yaw,
  re-planned when it stops getting anywhere or the world changes (the gurney scare rolling its gurney away).
- The body model (player.gd): the feet step only a lip (.17; more is a JUMP edge, noted: "a step the feet do not
  take"), ramps by floor profile (no rise over a lip between samples 6 cm apart), drops off anything, crouch where
  standing does not fit (the duct), climbs with `_try_mantle`, ladders from `InteriorPlayer.ladders`. The test body
  hovers FEET .12 over the floor (stair-top lips) with its head where the real one is; slope-aware lift.
- `--audit`: each area's whole reach scanned for invisible walls (rays at .45/1.05/1.6 in 8 ways against drawn twins
  of every mesh, per material surface; a drawn thing within .3 m, or a drawn column 30 cm wide overhead (a table's
  top, a handrail), is not a wall of nothing), and for floor with nothing drawn overhead indoors. The view is set
  per 3 m patch of floor with the place's own `_view` (session `set_process(false)` meanwhile: colliders stay). Maps
  (reached floor by height, crouch spots blue, the walked way white, invisible spots red, open-overhead magenta) to
  <out>/maps/*.png; `--shots` (with a window): a work-lit picture of each spot (overlays hidden) and the game's own
  view every 7 s of walking.

## 3. What the walk found and what was fixed

| Where | What | Fix |
|---|---|---|
| Hospital ER (ground floor) | open west side, the pocket, black above, invisible wall | west wall (section 1) |
| Rip Room key (yellow rooms) | "Take the key" only within 1.7 m of the key counted from the feet (the key .8 up): 1.5 m across the floor; the chair kept the body at 1.77 | riproom.gd candidate: 1.8 m across the floor, height within 1.2 |
| Tipped beds, gurneys, wheelchairs (hospital) | turned about the floor under them: half sunk into it; boxes over open frames | `rest_lift` lifts them onto the floor; drawn base/shelf plates; the wheelchair's box turned with it |
| Rip Room ballroom piano | one box round piano + bench: a wall of nothing over the bench and beside it | `InteriorModelKit.fit_boxes` (body, keyboard, bench) |
| Hospital lab restraint chair | one 1.2 m box over the seat | seat box + back box |
| Hidden stair's shaft | the second floor is put away at once when everyone is up while the hatch rolls 2.6 s: void beside the stair | the shaft's north wall on R_F3 |
| Hospital street's back row | 60 cm slots between the buildings, the row's boundary box across their mouths | a pilaster in each slot |

Checked and not a problem (the tool's own errors, fixed in the tool): the back corridor (64 cm slot by the parked
gurney before its scare: the scare always fires first), the stairwell and the steel stair (slope fit), the duct (a
"drop" through its wall), the hidden stair (side step onto its edge; corner cut by the walker), the stair tops in
the Rip Room (slope into landing), the house stack (the walker's climb lining up).

Left: the van lying on its side at the street's blocked west end has ~30 cm of box past its rear corner; the
audit's open-overhead check still misses some tile ceilings (cafeteria strip, east hall, lab north half): pictures
show them drawn (work/v77/play/shots6/shots/*open*). A tipped wheelchair's box covers the space between its wheels.

## 4. Text on screen added

None. Release notes: tools/release/notes/0.76.0.md.

## 5. Checks, performance, build, publish

work/v77/final/STATUS.txt (work/v77/finish_760.py), 2026-11-29: suite 38/38 first time (with `playthrough`), perf
PC + phone mode, both exports, publish: 0.76.0 live for the launchers, the APK and the site at 02:33. Final
playthrough: work/v77/play/run9.log `INTERIOR_PLAYTHROUGH ok` (168 s), from the vents on: run9a.log. The EXE's own
capture (balcony) boots and draws: work/v77/exe/.

Perf (tools/sweep_table.py, 0.75.1 -> 0.76.0, places this touches): PC medians 167-460 fps at the hospital and Rip
Room places, worst frames 5.8-20 ms (lab 167 fps / 17 ms, riptop 360 / 20 ms). Phone mode 151-443 fps, worst 7-25 ms
but riptop 33.7 ms (the results screen; 33.5 in 0.75.1). Elsewhere in that phone sweep one-off long frames at go
bridge (200 ms), outerboutique (67), field (38): nothing there changed (this PC swings up to 2x run to run, first-sight
shader compiles); not traced.

## 6. Gotchas

- A ray straight down a seam between two slabs takes a side face: offset the flood's grid off whole metres.
- `session.process_mode = DISABLED` removes the whole mission's colliders (bodies go with their process): to hold
  the per-frame view, `session.set_process(false)` only.
- mesh_merge's colour batches hold glow panels and ceilings in one mesh: judge drawn-ness per surface material.
- The game draws its world in the root viewport with canvas layers over it (hud, gun, lens): an inspection camera
  needs those hidden for a clean picture.
- Headless runs differ from rendered ones for some meshes (the burnt sedan read as undrawn headless): trust a
  rendered audit.
