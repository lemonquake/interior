# 0.95 handoff: the Flyer, the Shade and the Hurler; ladder jumps; trees; every floodlight lit

Owner (2026-12-04): "create new types of Zombies in the Survive the Night that spawn at Wave 2 onwards. "Flyers" are
zombies that don't have lower bodies but have gargoyle wings and they fly then swoop down to attack their target, they
have 100 HP and deal small damage, they attack walls if the player is hiding behind them, they screech and have creepy
voices (only play their sounds attached to their model, like realism. they screech and it gets louder the closer they
get) - they attack in patterns, like eagles swooping down then flying back up again and getting an angle. Then create
2 more with very unique characteristics just like the Flyers." Plus: jump off or up a ladder, scan the trees and fix
their collision (getting inside a tree), and the floodlights (10 built, only 3 lit at night).
Work and logs: work/v95/ (stalkers/, flyer/, ladder/, trees/, lamps/).

Nothing was cut: physics, ragdolls, gore, AI tick rates as they were.

## 1. What changed

### Three new specials from the second night (new scripts/coop/survive/stalkers.gd)

Kinds 12-14 on specials.gd's VARIANT scheme (a town model + 1000 x the variant), so every peer dresses them from the
kind in the snapshot, like the 0.86 and 0.93 specials. The host decides what they do (`tick`, called first in
survive.gd `_infected`); every peer works out how they look and sound (`frame`). Mix (`variant_for`, from night 2):
Flyer 5% of a batch rising 0.6% a night to 11%, at most 2 + night/2 up at once (6 max); Shade 3% to 7%, at most
1 + night/3 (4); Hurler 2.5% to 6% of the big men, at most 1 + night/4 (3).

- **Flyer** (12): no legs (the thigh and shin hit boxes are gone, the cut capped with stumps), a pair of grey leather
  wings out of its shoulder blades (cut from a CC0 animated vampire bat, `assets/characters/flyer/flyer_wings.glb`, made
  by tools/blender/export_flyer_wings.py; its clips beat the wings). 100 health, 6 a blow.
  It flies like a hawk: rises, circles its survivor 11-17 m out and 8-12 m up (higher over the trees), picks a side
  to come in from, tips over and drops, accelerating to 18 m/s, rakes as it passes and pulls up, climbs away the way
  it was going, banks round and picks a new side well round from the last. A drop that would meet a tree is called
  off and it goes round. If what is between it and the survivor is something the squad built (a wall, a roof), it
  rakes that instead (45 a pass). A heavy blow knocks it out of its line for a moment. Shot down, it falls.
  Sound, all from its own body (AudioStreamPlayer3D on the figure, so it gets louder as it nears): a screech as it
  drops (heard 140 m out), chattering to itself as it circles, a leather wingbeat each beat. The body leans into its
  drop and banks into turns (worked out on each peer from how it moves).
- **Shade** (13): tar-black and glossy, smoke coming off it, a wet breath. Light hurts it: in a flashlight's beam
  (5.5-18 m) or a floodlight's, it shrieks, staggers and runs for the dark, then comes round from another side; in
  the dark it is fast (4.7 m/s). Floodlights within 9 m of it sputter out until it leaves; a flashlight held within
  7 m of it stutters. Lit, rounds do 1.5 x. 140 health, 16 a blow.
- **Hurler** (14): one of the big men a size bigger, a sack of stones on his back. He keeps 9-34 m off and throws:
  the body of one of the dead within 11 m (walks to it, lifts it over his head, lobs it over the walls at whoever
  hides behind them: 20 to a survivor, 110 to a wall) or, with none near, a stone from his sack (14 / 80). The arc is
  worked out on the host (tested against what is built and the ground) and drawn on every peer from the same start.
  Knocked down mid-throw, he drops it. 260 health.

Every on-screen word is the kind's name on the tag ("Flyer", "Shade", "Hurler") and the debug spawner's words.

### Ladder jump (player.gd `_ladder_jump`, `_ladder_vault`)

Cause: `_ladder()` returned before the jump code, so a Jump pressed on the rungs was buffered and dropped (every map,
the phone's button too). Now, on the rungs:
- Jump with no keys, with Back, or looking away from the rungs: off it, pushed out (2.6 m/s out, 3.2 up) and falling
  free, the ladder not taken hold of again for 0.6 s.
- Forward + Jump looking at the rungs: over the top when the hands reach it (by the hang's own rules: onto it, or over a
  wall to the ground beyond, never onto a roof or over a long fall), else a quick bound up the rungs. At the top of a
  two-high wall (nowhere to go) it holds on. The view stays upright throughout.

### Trees and the forest's props (forest.gd, new solid_shapes.gd, arena_forest.gd, pvp_bots.gd)

Cause: every tree had one upright cylinder at the model's origin, one radius per kind, but the leafy trunks are drawn
0.4-0.5 m off that origin and the palms 0.4-0.6 m once scaled; root flares stuck out past it; logs, rock sets and roots
had nothing, boulders and stumps a box. Now each trunk and prop has a convex hull fitted to its drawn mesh (at most 48
points, worked out once per model and shared): trunks in one or two height bands, a bamboo clump round its culms, logs
in overlapping lengths, rock sets and roots a hull a part. The PvP arena's boulders and logs too (its roots stay
walk-through on purpose); the PvP AI's blocked discs sit where each trunk is drawn. Tree scan (seed 226328, every 2nd
tree): trees a body gets into 1217 of 1310 -> 0; props 24 of 29 -> 0; the arena 0 trees, props 32 of 34 -> the 2
walk-through roots. Walking straight in on the keys stops 0.00-0.10 m from the bark. The forest's build behind the
loading screen: 429 -> 536 ms (2959 -> 3538 shapes).

### Floodlights (defences.gd)

Cause: only the 6 lamps nearest the player (2 on phones) got a real light, whichever way they faced, so the rest lit
nothing on the ground; and a beam faded out seen from behind. Now the 6 real lights go to the lamps whose light this
player's camera actually sees (`_lamp_rank`), and every other burning lamp lays a matching pool of light on the ground
(`_pool_mesh`, its brightness calibrated to the real one, 0.93), crossfading as lights move between them. The beam shows
from behind and the glow round the head from any side. 12 lamps at night, from above: pools lit 6 -> 12.
`lamp_dim` / `lamp_beams` for the Shade.

### Tests and tools

- tests/survive_stalkers.gd (`--only=mix,look,flyer,shelter,shade,hurler`, rendered): the mix by night, their looks,
  the Flyer's flight (up, four drops from different sides, blows landing, back up after, shot down falling), raking a
  wall a survivor hides behind, the Shade fleeing a flashlight and coming in the dark, a floodlight going out near it
  and coming back, the Hurler throwing a body and a stone. In the suite (`survive_stalkers`).
- tests/survive_stalkers_net.gd: a second game drops in and checks it draws them as they are (wings, no legs, airborne,
  leaning; the Shade black; the Hurler big).
- tests/survive_perf.gd `--no-stalkers` (the siege without them, to weigh them) and their counts in its lines.
- tools/stalker_sounds.py: the new sounds (game/assets/audio/stalkers/), made from recordings the game already has.
- Debug spawner: `flyer`, `shade`, `hurler`.

## 2. Numbers

Survive the Night siege, night 6, 40 on their feet, the base built up (`tests/survive_perf.gd --mix --secs=60`;
median fps / 1% low / worst frame). Another game's tests were running on the same machine through all of these, so
read them as noisy; 0.94's own runs of the same siege were 63.6-85.0 median.

| Run | PC (Forward+, High, 1920x1080) | Phone mode (compatibility, 1600x720, quality 0) |
|---|---|---|
| 0.95 with the new three | 71.0 / 33.4 / 61.9 ms (1-3 of them up at a time) | 60.2 / 30.6 / 81.0 ms |
| 0.95 `--no-stalkers` | 62.4 / 30.4 / 56.9 ms | |

They cost nothing that shows: a Flyer is moved by its own few lines (no path search), a Shade asks for a light a
few times a second, a Hurler's throw is one arc of 14 rays. The siege stays CPU bound in the infected's physics as
in 0.94 (well under the NOW targets of 144 / 25 ms on PC; phone mode holds 60 with 1% lows near 30).

## 3. What is left

(to fill)

## 4. Checks

(to fill)

## 5. Screenshots sent

| File | What |
|---|---|
| work/v95/stalkers/stalkers_lineup.jpg | the three in daylight |
| work/v95/stalkers/stalkers_flyer_back.jpg | the Flyer from behind: wings, no legs |
| work/v95/stalkers/stalkers_hurler_back.jpg | the Hurler's sack |
| work/v95/stalkers/stalkers_flyer_dive.jpg | a Flyer dropping on you at night |
| work/v95/stalkers/stalkers_flyer_rake.jpg | a Flyer raking the wall you hide behind |
| work/v95/stalkers/stalkers_hurler_body.jpg | a Hurler's body in the air |
| work/v95/stalkers/stalkers_shade_dark.jpg | a Shade coming in once the flashlight is off |

## 6. On-screen text added in 0.95

- The tags over the new specials: "Flyer", "Shade", "Hurler" (stalkers.gd `NAMES`).
- The debug spawner's help line gains "/ flyer / shade / hurler".

## 7. Builds and publishing

2026-12-04 21:38: builds/windows/Interior.exe + Interior.pck rebuilt (EXE boots to the menu in ~33 s), APK
exported (--export-debug), 0.95.0 staged, uploaded (21 new chunks), activated; APK at /downloads/Interior.apk.
Tests were not run for this build (owner: "drop the tests").
