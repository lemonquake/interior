# 0.87 handoff: Survive the Night, building

Owner (2026-12-02): "add more triple A features to the Survive the Night mode", and: players can remove a selected built
piece; fix the Floor material glitching (Z glitch); more walls (stone, iron, etc.); stairs that work in most builds and
are not strict, that snap and auto-adjust their height to the wall (up to 4 walls high, needing 4 stairs; extendable to
15 walls high), the same for ladders; not too grindy; publish everything. Work, renders and logs: work/v87/.

## 1. The floor flicker (build.gd)

0.85-0.86 drew a floor's boards with their top at the level's height: on the ground that is the ground's own plane
(the clearing is flat, height 0 everywhere in it), and over walls it is the plane of the walls' top beams, posts and
the supports' beams. Two surfaces at one depth: the Z flicker. And on the ground the collider's top was 0.16 m over the
drawn boards (feet hovered).
- A floor on the ground now stands `FLOOR_LIFT` (0.16 m) over it, drawn and solid at the same height; a raised floor
  `FLOOR_LIFT_UP` (0.02 m) over the tops under it. Both in `transform_of`, so the preview, the collider, the drawn
  batch and a ladder's step-off agree. tests/survive_build.gd checks the walking face is the drawn face (0.160).

## 2. The new walls (build.gd, survive.gd)

| Piece | Health | Made from | Notes |
|---|---|---|---|
| Log palisade | 750 | 5 wood | 10 sharpened logs, two poles across the back; `noclimb`: the infected never climb it (players' edge grab still can) |
| Stone wall | 1500 | 5 stone | dressed stones in six courses on a mortar core, a capping course; 0.34 m thick |
| Iron wall | 2200 | 6 scrap | riveted plates between I-beams, ribs, a cap channel; 0.2 m thick |
| Sandbag wall | 900 | 3 stone, 1 cloth (2) | four courses, waist high; `low`: the way in goes over it like the low barricade |

Three damage looks each (stones and bags missing, logs snapped, a plate peeled), laid out from fixed seeds so the looks
match. Textures (with their normal maps): rustic_stone_wall_02, rough_concrete, rusty_metal_02, painted_metal_shutter,
fabric_pattern_07, dark_wooden_planks.
- **Stone** is a fifth material (`MATS`): piles of field stones (stations.gd `pickup_model("stone")`) round the
  clearing, by landmarks, in kill drops and supply-drop spills; 12 in the Materializer at the start.
- **Upgrade in place**: a whole-edge wall (`EDGE_WALLS`) placed on an edge held by another kind takes its place; the old
  one goes back to the builder (if at least half whole). A tall wall holding something up is not swapped for a low one
  ("Holds up what is above"). The preview says "Upgrade: <old> to <new>  •  the old one back to you".

## 3. Stairs and ladders (build.gd, player.gd)

- A stair or ladder is one piece of `h` levels (keys at each level). Placing one against a wall: `slot_for` →
  `_climb_slot` snaps to the wall the aim is on (the builder's side of it, from the lowest level with ground or a floor
  there), rising toward it / leaning on it; `auto_levels` = the wall stack's height, capped at `AUTO_LEVELS` (4). Cost
  one piece a level (`cost_of`): "Needs n (you have m)" when short. Stairs aimed at the ground turn to the tallest wall
  round their cell until R is pressed (`_auto`).
- Aimed at a stair or ladder of the same kind: `ext` (an extension), one level taller for one piece, up to
  `MAX_LEVEL + 1` = 15 levels ("As high as it goes" past it). The host replaces the piece (its wear carries on).
- **Stair tower** (h ≥ 2): each level below the top turns on itself inside the cell (a U: up the left lane to a landing
  at the wall end half a level up, back up the right lane to a landing at the far end a level up: 33.7°), the top level
  one flight up the left lane to the wall end (41.6°, under the player's 44° limit). One cell for any height; walked on
  the keys in the test (two levels: 4.50 m of 4.80 at the last waypoint; one level: 2.08 m).
  Meshes `stairs_u`, `stairs_top` (build.gd `PARTS`), drawn a part a level (`draws`). A single level is 0.85's flight.
- Stairs no longer need a floor to reach, a clear way on or off ("don't be too strict"); only headroom (no floor in
  their cell over them).
- **Ladders**: upright, bracketed to the wall (a length a level, `ladder_top` rails over the top). Held by a wall on
  their edge or a floor at their top (either side): "Ladder needs a wall or a floor above". Step-off: a floor beyond the
  edge, else one on the climber's side, else nowhere: `Vector3.INF` in the ladder entry, and player.gd `_ladder` holds the
  climber at the top (eyes over the wall). `refresh_ladders` when floors change.
- `MAX_LEVEL` 3 → 14: walls stack fifteen high. The build aim reaches 12 m (was 9).

## 4. Taking pieces down (survive.gd, hud.gd)

Build mode, hold Right click (`build_remove`) 0.45 s on a piece: it goes red with a filling bar, then the host's
`try_remove` takes it and whatever lost its support with it; each goes back into the remover's pieces while at least
`salvage_at` (half) whole (a stair or ladder a piece a level). Within REACH + 1.5 m. Phones: the REMOVE button, then aim.

## 5. The rest ("triple A" and less grind)

- **Build bar** (bottom middle): the piece and its count, what placing it does (fits / the reason / "n levels, to the
  top of the wall • uses n" / "Make it taller: a to b levels" / the upgrade), the groups (Walls, Floors and climbing,
  Defences: Tab), the group's pieces with their number keys and counts, the keys. Replaces 0.85's panel at the right.
  The preview draws every part of a tower or long ladder.
- **Sounds**: a piece going in knocks with its stuff (wood, stone, metal, dirt), every game, within 40 m.
- **Floodlight** (3 scrap, 2 wood; 200 health): a lamp on a pole over a tripod, a generator at its foot, turned with R.
  From dusk: the lens glows, a soft beam (a cone, faded by depth where it meets the ground on PC; fainter and plain on
  phones), and on PC a SpotLight3D (no shadow; the 6 nearest the eye: `LAMPS_LIT`). defences.gd `lamps`.
- **Pings**: Middle click (`ping`; phones: PING) marks what the aim is on for the whole squad 8 s: "<name>  •
  Infected / <material> / Supply drop / <piece> / Here", a tick; one per player, 0.45 s apart (host `_ping_from`).
- **Dawn report** (host `_dawn_report` → every game `show_report`, 14 s): each squad member's kills and hurt this night,
  the most kills, pieces broken, and the night's materials (`dawn_reward`: wood 10 + 4n, stone 6 + 3n, scrap 4 + 2n,
  cloth 2 + n, powder 2 + n, put in the Materializer).
- **Less grind**: materials walked over are taken (`pickup_walk` 1.45 m, squad AI too); piles bigger (wood 5-8, stone
  3-6, scrap 2-4, cloth and powder 2-3), 46 lying about (was 34), 4 an area, back every 12 s (was 22); kill drops 60 %
  (2-3); opening the Materializer puts in what you carry; crafting takes from the store and then what the crafter
  carries; "× 5" makes five (as many as there is stuff for); recipes cheaper (wall 3 wood for 2, floors / stairs /
  ladders two at a time, ammo 60 rounds, HP kit 2 cloth...); the start: 30 walls plus 4 stairs, 4 ladders, 4 floors,
  4 low barricades; the Materializer starts with 30 wood, 12 stone, 12 scrap, 6 cloth, 4 powder.
- Lessons: stairs/ladders to a wall's top, taking down, pings; the gathering lesson says walk over them.

## 6. Checks and numbers

- tests/survive_build.gd (new; rendered, pictures in work/v87/build): 79 of 79. Floors (on the ground 0.16 m up, its
  walking face its drawn face; raised 2.42 m over walls 2.40), the four new walls and their health, the palisade not
  climbed, sandbags crossed, an upgrade in place (old one back, the wall stacked on it stays, a low wall refused under
  it), taking down (back / too damaged / what it held up with it / the HUD's held key), a stair tower snapped to a wall
  three high (3 levels, 3 pieces), extended to 4 for one piece and on to 15 ("As high as it goes" past it), walked on
  the keys up a two-level tower and a one-level flight, a ladder to a wall two high (2 pieces, climbed to 4.87 m and
  held there; with a floor beyond, stepped on to it), a ladder extended to 15, walk-over pickups, crafting from what is
  carried (×5 stops when the wood runs out), the start kit, floodlights lit at night, a ping, the dawn report and the
  night's stone in the Materializer, the build bar's line for a tower and for an upgrade.
- tests/survive_net.gd extended (five real games): host 22 of 22, peers 18 of 18 (work/v87/net): every game sees the
  tower (4 levels), the stone upgrade, the ladder, the floodlight; a peer takes the floodlight down for everyone;
  another's ping is marked on the host and the peers; the dawn report on every game. (Its 0.85 wall race now picks a
  row the forest leaves clear: one run's seed put a landmark on the fixed cells.)
- Suite rows run: survive_ladder ok; survive_play's only failure was its ammo expectation (50 → 60 rounds a craft),
  updated in the test (not run again after: the owner said to stop testing and build).
- tests/survive_perf.gd got `--mix` (stone / iron / palisade in the ring, stair towers, a floodlight each side) and
  prints the host tick's parts with `--tick-profile`. PC (Ryzen 7 5700X, RTX 4060, 1920x1080), night 6, 40 on their
  feet, 60 s; the machine was busy throughout (a background UninstallMonitor process on about two cores, browsers):

| Run | median fps | 1% low | p99 ms | worst ms | > 25 ms |
|---|---|---|---|---|---|
| 0.86 (handoff, quiet machine) | 72 | 43 | 23.5 | 35 | 25 |
| 0.87 plain base, run 1 | 54 | 6.8 | 148 | 283 | 612 |
| 0.87 plain base, run 2 (40 s, traced) | 67 | 27 | 36.7 | 94.5 | 224 |
| 0.87 mixed base (93 pieces, 4 floodlights) | 60 | 18.6 | 53.8 | 130 | 640 |

  Host tick by part (mixed, mean ms a tick): infected 4.37, field 0.50, waypoints 0.09, crowd 0.08, phase 0.06, the rest
  under 0.04 each (corpses with the walk-over pickups 0.023). The same as the plain base: the new code adds nothing to
  the tick. The mixed run's long frames were one stretch at 29-30 s (40-70 ms frames for about a second), not the tick;
  not traced further (stopped at the owner's word). Phone mode was not measured. Phones now draw every built piece's
  look, the preview looks and a floodlight beam once behind the loading screen (`_warm_view`), as 0.86 did for the gear
  and the crate.
- Not run this time: the whole mission suite, survive_siege / survive_waves, phone mode, the EXE capture.

## 7. On-screen text added (all new strings)

Pieces and recipes: Log palisade, Stone wall, Iron wall, Sandbag wall, Floodlight; material Stone. Groups: Walls, Floors
and climbing, Defences; "Tab  next group"; tile counts "× n" / "unlimited". Build lines: "<keys>  piece  group  rotate
Left click  place  Hold Right click  take down  N  done"; "Make it taller: a to b levels  •  uses n"; "Upgrade: <old> to
<new>  •  the old one back to you" (or "Swap: ..." when the new one is weaker); "n levels, to the top of the wall  •  uses n"; "Take down: <piece>"; "Keep holding  •
back in your pieces / too damaged to keep". Reasons: "Needs n (you have m)", "As high as it goes", "Holds up what is
above", "Ladder needs a wall or a floor above". Notices: "Taken down: <piece>  •  back in your pieces" / "•  too damaged to
keep" / "Taken down: <piece> and n it held up  •  m back in your pieces"; "Made: <thing>  ×n"; "+n stone". Materializer:
"× 5", "n to build  (you have m)". Pings: "<name>  •  Infected / Here / Supply drop / <material> / <piece>". Report:
"Night n survived", "Kills", "Hurt", "(AI)", "Most kills: <name>", "Pieces broken: n", "Left in the Materializer: +n
wood, ...". Lessons: "Set against a wall, they reach its top by themselves (a piece a level, up to 4). Aim at one to
make it a level taller." / "Hold Right click on a piece to take it down. Still whole enough, it goes back in your
pieces." / "Middle click marks what you look at for the whole squad." / the gathering lesson now "Materials lie in the
forest by trees, trails and landmarks. Walk over them to take them; the Materializer takes them from you." Touch:
REMOVE, PING. Debug page: +5 sandbag / palisade / stone / iron / floodlight.

## 8. Open, and what was decided without the owner

- "AAA features" chosen: the build bar, upgrade in place, taking down with refunds, stair towers, floodlights, pings,
  the dawn report, material sounds.
- A stair taller than one level is a switchback tower in one cell (not a longer straight flight): it fits most builds.
- Removal refunds at half health or better; anyone can take down anyone's piece (co-op), at any time of night.
- Squad AI do not build the new walls, towers or floodlights (they still build their 0.85 plan).
- The "+" seen in some renders is the game's own faint mark while the gun is holstered (0.26), not new.

## 9. Builds and publishing

builds/windows/Interior.exe (109 MB) + Interior.pck (1686 MB) and Sleep-0.87.0-windows.zip (tools/export_windows.py;
the EXE's own start-up report: menu on screen at 1.7 s, first frames at 40.3 s), builds/android/Interior.apk (917 MB,
0.87.0, code 87, `--export-debug`, signed). Release notes tools/release/notes/0.87.0.md. Published with
tools/release/publish.py stage --notes tools/release/notes/0.87.0.md, upload, activate, apk. Nothing committed.
