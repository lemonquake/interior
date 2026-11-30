# 0.71 handoff: debug back and forth, bosses revived and killed, the debug window rebuilt, fake walls and invisible colliders, no Tagalog

Owner (2026-11-27):
- "total polish of all the Debug functions with HUGE SIGNIFICANT IMPROVEMENTS. make sure that Mission jumping/skipping
  and map jumping can go BACK AND FORTH and FORWARD AND BACK ... You can revive and kill Bosses if the player decides to
  jump back and forth some maps and missions ... very very significant improvements for the Debug UI ... then go bump up
  the game version, build the game, update the site and game files so everyone can download the update for both PC and
  mobile"
- "jumping MAPS ONLY will not revive the boss if it was already killed (different when you rewind a Mission)"
- "The Bus doors in the Outer Streets can be seen as closed even if the players go through them ... the Train ... the
  doors connecting to its other bodies there are no openings ... SCAN EVERY FUCKING FAKE COLLIDERS AND FAKE WALLS FAKE
  DOORS FAKE EVERYTHING"
- "Remove all fucking corny Tagalog lines ... REMOVE THEM ALL", then "if there are already Voicelines then leave those"

## 1. Jumps back and forth (coop/mission.gd, coop/session.gd)

- `mission.jump_way(place)`: "forward" (in place, as before: everything on the way finished as play does), "boss" (back,
  in place, inside a boss's own stage: Heavy-arm at stage 15 before the squad is out of the gate; Doctor Lucky from his
  death back to his fight), "rebuild" (any other jump back). `jump_blocked` no longer refuses going back.
- A place is behind the run when its stage is, or when the run already did a step of its stage the place comes before
  (`_past_within`: the road's gate, the lockup and board, out of the mart's back, PILCST's floors, Heavy-arm's fight,
  Outer Street's and the hospital's steps). `_ahead_within` / `current_point()`: the furthest mission point the run has
  reached (a JUMPS key).
- **Rebuild** (session `rewind` -> `rewind_now` RPC on every game): what a run puts away behind it (meshes let go of) can
  not be put back in place, so every game reloads its scene (`main._restart()`), the connection kept: the multiplayer
  peer belongs to the tree, the relay's TCP line and the router's UPnP port are carried (`Engine` meta "coop_rewind";
  a static var could die with its script), `_notification(PREDELETE)` does not close them during a rewind. After the
  reload (`interior.gd` -> `resume_rewind`) the host waits up to 60 s for every player's game to say `rewound`, starts
  the same squad (`begin.rpc`, the AI too), and jumps forward to the place; then any follow-up commands. The held
  chapter screen says "Rebuilding the world" meanwhile. Every client->host / host->client RPC on the session now returns
  at once when its node is not in the tree (an RPC landing mid-reload crashed `send_pose`).
- **Map jumps** (`go`): never change the mission or a boss. A place the run has put away is reached by a rebuild back to
  `current_point()` with `mission.keep_all` (also `flags.keep_all`, so clients follow): nothing is put away for the rest
  of that game, every place stays open; `keep_bosses(boss_states())` puts each boss back as he was (a dead one is killed
  offscreen again, a living one revived). Places now include the hospital (11) and the far bank; the hospital is built
  early when a map jump goes there first. The Nichols places read "not in the squad game" (the property is dropped).
- New commands: `back` (the mission before, from its start), `restart` (this mission from its start), `point`, and
  `boss <heavy|lucky> <revive|kill|hp 0-100|freeze|charge|throw|roar|leap|wall|scream>`.

## 2. Bosses

- Heavy-arm (heavyarm.gd): `debug_revive` (his body off every peer through flag `heavy_life`, the key gone, the gate
  chained again: school.gd `_rear_gate_sync` now also closes it, the drums back: `_make_drum`, his rocks/pack/queues
  forgotten; he sits at full health and the fight starts as in play), `debug_health`, `frozen`. A jump past him already
  killed him (`debug_down` / `debug_finish`): his key, his body, his death line.
- Doctor Lucky (lucky.gd, hospital.gd): `debug_revive` (flag `lucky_life`; `hosp_lucky_dead`, `hosp_roof`, `hosp_flare`
  undone, out of his pod again), `debug_health`, `debug_force` (leap, wall, scream), `frozen`; hospital `debug_lucky`,
  `lucky_status`, `_lucky_made`. **Fixed**: a jump past him (`hosproof`) never made him, so nothing died offscreen; he is
  made and killed now (his body lies in the laboratory).

## 3. The debug window (scripts/debug_menu.gd, rewritten)

One 1180 x 664 window (centred, shrinks to fit), in the game's own type (SleepType) and colours: pages down the side
(Missions, Bosses, Places, Squad, Weapons, Infected, Player, Lighting, Stats; Ctrl+1..9), a live status line, the run
timeline (the seven chapters, where the run is, the two bosses: hollow once dead; click a chapter to jump to its start),
a finder (Ctrl+F; searches every button and the headings over it; Enter presses the first), the last five jumps and map
jumps as buttons, a log of what the commands answered, a command line with history (Up/Down) and Tab completion
(commands, places, boss words). Jump buttons are coloured by how the jump is made (blue: a rebuild back, orange: a boss
revived in place, a sodium frame: where the run is now). Pages that only mean something in one game (solo or squad)
show only there. What it carries over a rebuild: invulnerability, the page, the log, the last jumps, the history.
Pictures: work/v71/debug_menu/ (sheet work/v71/debug_menu_sheet2.jpg).

## 4. Fake walls, fake doors, invisible colliders

- Bus and train (owner's examples; tools/blender/vehicles/build_vehicles.py, rebuilt bus_walk, metro_a, metro_b):
  the doorways were open in the collision but read shut: the inner linings ran across every doorway at waist height (a
  real fake wall, walked through), glass teeth filled the sills, the torn leaves hung in the openings, and the gangway
  "bellows" were drawn as solid panels right across the walk-through. Now: linings cut at the doors, no teeth on the
  sills, the bus's leaves torn back flat against the body / lying on the road, the train's forced door's twin across
  the car pulled a hand apart, the bellows are frames round the opening and the gangway's end door lies torn off beside
  it. Before/after: work/v71/vehicles_before_sheet.jpg, vehicles_after_sheet.jpg.
- The scan: tests/fake_audit.gd (see its header). (results and fixes: section 6)

## 5. Tagalog removed

Every sign, note, screen and unvoiced line put in English (40 edits; list in section 7). The eight Tagalog lines that
already have recorded voice clips are unchanged on the owner's word (Jonna "Salamat sa Diyos...", "Pssst! Hoy!", two of
her lines with "barangay"; Rommel "Diyos ko...", "Hoy... hoy!"; Ma'am Teves "Diyos ko... you're real...", "Diyos ko...
Mang Dado?"). Internal asset keys (z_kuya, lola ...) are never on screen and stay. Website: "Mang Dado" -> "Dado".

## 6. Fake walls and invisible colliders: the scan, the fixes, what is left (2026-11-27, second pass)

Owner (2026-11-27): "continue and make sure to fix all the FAKE COLLIDERS and FAKE WALLS - if players are meant to
cross those paths then why render some fake ass colliders and fake doors/walls?" The first pass ended with the scan
written and run but nothing fixed (its fix agents were cut off). Work, pictures and logs: work/v72/.

### The scan itself (tests/fake_audit.gd), fixed before trusting it

- It skipped every mesh off render layer 1: everything outdoors is on layer 2, so most "invisible" walls were drawn
  walls it could not see. Now any layer counts.
- MultiMesh-drawn things (the instanced rocks and props, the school's chairs drawn by their floor's MultiMesh) get
  drawn twins too, rebuilt when their instances move (the chairs settle after their twin was made).
- Names are matched as whole words: "terrain" was skipped as rain, "skyline" as sky, "Fire escape" as fire.
- New: each walk-through spot names the code line that drew it (`InteriorBoxKit.trace` records every kit box with
  its call stack; meshes carry their source kits), each invisible collider its node name and how far the first drawn
  surface is behind it (`gap`). `work/v72/by_line.py <dirs>` groups findings by code line / collider.
- New: tests/spot_views.gd: lit pictures of chosen spots with boxes outlined (no bodycam lens).
  `godot --path game --script res://tests/spot_views.gd -- --spots=<json> [--out=<dir>]`.

### Numbers (12+ rays per cluster = "strong"; mission points and every teleport place)

| | before (work/v72/scan_*) | after (work/v72/r6_*) |
|---|---|---|
| walk-through (FAKE) spots, mission points | 1020 (174 strong) | 344 (45 strong) |
| walk-through spots, teleport places | 1466 (258 strong) | 492 (84 strong) |
| invisible spots, mission points / places | 1587 / 2065 | 1395 / 1764 |

(The invisible counts are not like for like: the scan's own fixes uncovered more than they removed.)

### Fixed (what was drawn now stops a body where it is drawn; what stops a body is drawn)

- Shared: `InteriorModelKit.fit_box` (a box fitted to a model as it stands, turned/tilted/scaled) and
  `fit_if_solid` + SOLID_PROPS: every crate, cardboard box, drum, tyre stack, monobloc chair, tricycle, cart, stall,
  cabinet, sofa, table, stool, wheelchair... placed through street/backstreets/school/Outer Street helpers gets one
  (open frames: their box keeps bodies out, rounds go through it to the drawn frame). Neighbourhood carts and
  tricycles (baked scene) and the canal's model colliders refitted the same way (their axis-aligned boxes stood out
  past turned models). `InteriorBoxKit.mesh_material`: welded steel mesh for barriers that must stay.
- Store Road and the mart (street.gd): gondolas solid shelves and all (only the spine was; a body stood inside the
  stock); the open fridge door; the cigarette case; the checkpoint's sawhorse, barrels, the truck's bed; the
  forecourt bin; the shutter's guide rails; the waiting shed's backrest.
- PILCST (school.gd): registrar's glass; the main entrance's two glass leaves; goal posts and nets; hoop poles,
  lamp poles, flagpoles (yard, field, rear stub); room 501's desk barricade (a body of its own that moves with it).
- Backstreets: utility poles, barrels, the cars glimpsed down Pole Street.
- Outer Street: flyover piers round (box corners stood out of the round piers); the yellow stair's middle rail
  (the steering now keeps to the stair's south lane); every swung or hanging door leaf (`leaf()`); the pizzeria's
  oven dome and pendant shades; the court's drums; the flats' leaning board and crate; the mart's carts, board racks,
  escalator lumps, alley crates; boutique rounds; the pile-up heaps' big chunks; the power room's door; the triage
  tent's back wall. Bridge: the arches' feet and hangers; the parapet solids (4.4 m) now drawn as a steel-mesh
  screen on red posts over the rails; the river wall's 1.7 m collider drawn as a steel rail on the balustrade.
- Hospital: `desk()` drew its top as a second full-size block raised by half its height (desks and lab benches stood
  ~1.7 m tall, solid only to their real top): fixed. Shelving units (none was solid), server racks, electrical
  panels, waiting chairs (seat and back), cafeteria tables, ward cabinets, biohazard bins, folding screens, IV poles,
  the scrub room's sinks, the roof vent, the street's planters, fallen pipe, rubble heap and cones, the ambulances'
  open doors, the fallen ceiling slab, the pharmacy's glass; the records annex's shelves leave the door's front clear;
  the glass front's posts no longer stand in the open entrance (drawn above the door head only).
- Canal and warren: the ravine's two ends (12 m walls of nothing) fenced in welded mesh on posts; the road bridge's
  1.6 m guard drawn as a rail on posts; the catwalk's stilts, the warren's 40 old stilts in the channel, its
  boardwalk stilts and bridge post; the tin-sheet fence between the lane houses.

### Left, and why

- Cloth and plastic walked through on purpose: the hospital's bed curtains, the stockroom's strip curtain at the
  mart, the triage tent's torn flap, banners and boards hung on Market Row, the hall's stage curtains, umbrellas,
  leaves and fronds.
- The boards hanging outside 208's blown wall: over the drop the squad jumps (a collider would catch the jump).
- Small debris under ~0.5 m (rubble chunks round heaps), tops of furniture met only from on top of it.
- Vehicles: their boxes (fitted) still count "invisible" where a ray goes into a sidecar, a window opening or under a
  chassis; the stalled train's grab poles have no colliders.
- **Not done: the old neighbourhood's bounds round the house and Dodong's courtyard** (the balcony scene, baked:
  "Bound neighbour yard" stands ~2.5 m out from the neighbours' fence walls over the grass, "Bound south fields" over
  a lot gate drawn open, "Bound edge east", the house's "Ground storey" / "East rooms" bounds, the balcony's rail and
  stair bounds, the siege wall's 4.4 m collider over the yero seen from the balcony), and two PILCST bodies (the 2F
  gallery collapse box after the blast, boxes on the fourth floor at x 3 / 53, z 528..532). Each needs its drawn
  edge measured; see work/v72/spots/town*, by_line_r6.txt.

- Also left soft on purpose after the suite caught them jamming routes as solid: the plastic monobloc chairs
  (scattered at random over the mart's floor and in rows: they jammed the table puzzle; pushable ones would be the
  school's synced chairs), the clothes on the mart's racks, and the rubble chunks on heaps (the low heap through the
  broken wall into Azrin & Azrael is walked over).
- Fixed while at it: the flats' door out to the alley was drawn 14 degrees open, across the doorway the route uses
  (swung back into the hall now).

### Performance (PC, Forward+, 1920x1080, quiet; work/v72/perf_pc.log)

| Place | fps / 1% low / worst ms | draws | earlier |
|---|---|---|---|
| go bridge (canal) | 91.1 / 60.0 / 17.4 | 2092 | 0.67: 110.6 / 64.1 / 17.3, 2099 draws (0.67 final run: 71.2) |
| go plankbridge (warren) | 194.8 / 90.7 / 53.4 (one 43 ms spike) | 529 | 0.67: 208.9 / 101.4 / 16.0 |
| jump ramp | 94.3 / 56.5 / 19.7 | 2973 | 0.67: 94.2 / 57.1 / 27.5 |
| jump mart | 82.0 / 58.2 / 17.7 | 1524 | 0.67: 144.8 / 82.9 / 12.7 (see below) |
| jump siege | 99.8 / 54.2 / 22.0 | 2704 | 0.67: 104.4 / 61.8 / 18.0 |
| jump backstreets | 119.0 / 78.6 / 14.3 (14 infected) | 710 | 0.67: 151.1 / 84.5 / 14.6 |
| jump field | 88.5 / 50.9 / 23.1 | 826 | 0.67: 92.9 / 62.8 / 19.8 |
| jump outerplaza | 97.0 / 59.3 / 24.5 | 840 | 0.67: 105.7 / 59.1 / 36.7 |
| jump outerterrace | 92.9 / 65.3 / 20.2 | 886 | 0.67: 106.4 / 72.7 / 16.4 |
| jump outermart | 87.9 / 55.4 / 21.4 | 1375 | 0.70: 80.7 / 51.5 / 29.0 |
| jump outerbridge | 157.6 / 80.8 / 13.7 | 455 | 0.70: 178.7 and 160.1; 458 draws |
| jump outerbank | 176.5 / 90.0 / 12.1 | 393 | 0.70: 185.5 / 90.0 / 14.4; 383 draws (+10: the screen) |
| jump hosplobby / hosp2f / hosp3f | 260.5 / 200.7 / 386.8 | 244 / 257 / 64 | 0.69 quiet: 322.2 / 173.5 / 396.7 |

No frame over 25 ms except the warren's one load spike. The mart's drop against 0.67 is not this change: with the
new prop colliders off (`-- --no-fit-props`, an A/B switch in `InteriorModelKit.fit_if_solid`) it runs the same
(74-75 fps with, 72-74 without, two runs each: work/v72/perf_mart_*.log); its physics scripts take 3.6-4.6 ms a frame
against 0.7 ms in 0.67, which came in between 0.68 and this pass and is still open. Phone mode not measured this
pass.

### Tests changed (the geometry is right, the tests had leaned on the fakes)

- tests/coop_kits_modes.gd: the patched-up teammate is put in the aisle (it was put 1.2 m into a gondola: only the
  spine had been solid).
- tests/coop_backstreets_integration.gd: "floor under every lane cell" looks under a barrel, pole or parked
  tricycle standing on the floor.
- The kits test's teammate is healed after being helped up (a hurt teammate beside the drop was offered a patch-up
  before the rifle).

### Mission suite

- Final code: 30/30 ok (work/v72/suite_final.txt, logs work/v72/suite_final/). On the way it caught real route
  blocks (the flats' door, the mart's clothes and chairs, the breach heap's chunks), all handled above.

### Build (2026-11-27, 03:25)

- builds/windows/Interior.exe (109 MB) + Interior.pck (1534 MB) via tools/export_windows.py (0.71.0; world meshes
  and boot manifest re-baked first), Sleep-0.71.0-windows.zip (1643 MB); the EXE's start-up: menu frame at 19.6 s,
  exit 0 (work/v72/export_windows.log). The EXE itself at `--coop-jump=outerbridge` and `hosplobby` with
  `--coop-jump-capture`: work/v72/exe/.
- Not done: APK, publishing to the site, git commit.

### Pictures sent during the work

| Picture | What |
|---|---|
| work/v72/check1_b.jpg | the bridge's mesh screen (near, far), the hospital's lobby desk at desk height, server racks, the records shelves with the door's front clear, the round pier, the yellow stair's middle rail, the river wall's rail |
| work/v72/check1_a.jpg | the canal: the stilts under the catwalk, the ravine's end fence, the road bridge's rail, the tin fence; the mart's gondolas |

## 7. Text on screen added or changed in 0.71

- Debug window: page names, headings, buttons, notes and messages listed in debug_menu.gd (all functional; no story
  text). Rewind messages: "Rebuilding the world", "Waiting for the squad", "Waiting for the host", "Map jump (world
  rebuilt in N s): ...", "Rewound to <place> ...", "Back to <place>: rebuilding the world...".
- English for Tagalog (signs): DISTRICT 23-C, BY ORDER OF THE DISTRICT CAPTAIN, NO DUMPING OF GARBAGE HERE, DISTRICT
  EMERGENCY HOTLINE, CH 7 DISTRICT, NOVEMBER 2026, BAKERY, PHARMACY, GENERAL STORE, EATERY, RICE DEALER, E-LOAD HERE,
  ROAST CHICKEN, GASOLINE, NO SMOKING, UP / crawl, HELP 5TH FLOOR STILL ALIVE, SURVIVORS INSIDE, PEOPLE INSIDE knock 3x,
  "Brilliance of Science, Strength of Youth", "every district", RICE, "Boy" (for "Kuya Boy" on two notes), NENA'S RICE
  STORE, NO URINATING HERE, NO CREDIT, HON. CAPT. R. MABINI THANK YOU, OPEN 24 HOURS, ICE, NO CIGARETTE SALES TO
  MINORS, "Family prices, guaranteed!", EMERGENCY ADVISORY, ADVISORY; the warren's window: "Anyone there?". The TV's
  Bisaya pair and the ticker's Tagalog part were removed.
