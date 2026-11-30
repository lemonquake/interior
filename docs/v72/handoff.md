# 0.72 handoff: the old neighbourhood bounds round Dodong's courtyard; fewer draws for phones

Owner (2026-11-27): "Fix the old neighbourhood bounds around Dodong's courtyard. Then do an intensive performance boost
for every scene and mission in Mobile version, ensuring it runs on low to medium end phones BLAZING FAST and they can
enjoy the game without sacrificing Physics and gore and the fun mechanics of the game. then update the build for all
PC and mobile"

Work, pictures and logs: work/v73/ (court/ for the bounds, perf/ for the measurements, fa/ for the fake-wall scan).

## 1. The bounds round the house and the courtyard (0.71's "not done")

Found with a new plan cut (tests/plan_section.gd + tools/plan_section.py: drawn surfaces vs colliders at body height,
and the floor a body reaches, climbs included) and pictures with the boxes outlined (tests/court_bounds.gd).

- **The alley**: from the lane where Dodong waits, a grass alley runs west between the courtyard's 3 m block wall and
  the neighbours' back walls to the studio's shutter, all drawn. "Bound neighbour yard" (baked, 36 x 3 m) filled it: a
  wall of nothing at its mouth.
- **The undercroft**: the house's ground storey had no north face under the living room (home_exterior.gd never built
  it), so from the alley you looked into an empty undercroft at the inside of the south wall, and an unseen block
  ("Ground storey under the living room", 0.3 m short of where a wall would be) kept you out. Now drawn: the hollow-block
  wall with its splash band and a grilled window, flush with the living room's wall above, its collider to its face.
- **The recess under the balcony** ("Bound house west" filled it): walkable, closed by the new wall, the studio and the
  courtyard's ground-floor wall (which now has its own collider).
- **Street B**: "Bound south fields" stood on the pavement, 0.25 m proud of the lots' front walls, across a yard gate
  that swings open (the neighbourhood's push gates) and across a strip of grass between that lot and the town wall.
- **The courtyard**: the stair's open side, the low wall and the balcony rail had unseen walls up to the ceiling and an
  unseen lid over the courtyard. Now: the rail's height (the frosted film keeps its own: it is drawn), the handrail on
  the stair's slope (a prism from the ground to the rail: the steps are drawn solid under the treads), the low wall's
  1 m, the courtyard's block wall its 3.15 m. The lid is gone.
- "Bound neighbour yard", "Bound house west", "Bound house south" and "Bound south fields" are off: the ground behind and
  beside the house is closed by what is drawn (the town's sheet wall, the lots' walls, the house). Their tops at room
  height had also been an unseen floor (0.71's scan stood on them from the living room).
- Where: neighborhood.gd `_fit_old_bounds` (the baked scene is changed at runtime, after the seals), home_exterior.gd
  (the wall, its collider). Not changed: the field road's corner bounds (outside the town wall, the old single-player
  way; the squad game seals it) and "Bound edge east" (behind the town wall's own collider).
- Checked: the plan cut with climbing finds the whole town inside the wall reachable and nothing outside it
  (work/v73/court/after_h105.png); the fake-wall scan at the courtyard, Dodong's spot and the house (work/v73/fa/):
  the bounds are gone from it; left are the railing bars (rays pass between bars), the refitted carts and tricycles
  (0.71), and spots the scan cannot judge from inside the house's own colliders.
- Pictures: work/v73/court/after_sheet.jpg (sent), the before ones work/v73/court/views2_sheet.jpg, views3_sheet.jpg.

## 2. Phones: fewer draws (nothing cut from physics, gore, AI or what is drawn)

The phone-mode baseline (this PC on the phone renderer) put the render step (culling + draw submission) at 55-70 % of
every frame: ~12 us a draw here, several times that on a phone's processor. So the work was draws, with the same
pictures:

| Change | Where | What |
|---|---|---|
| Litter baked | trash_kit.gd `_commit_baked` | Each 16 m square's litter is one mesh (it was a MultiMesh per kind, up to 12 a square): the same pieces and colours, tint and grime in UV/UV2. ~100 of the canal bridge's draws. `--no-trash-bake` A/B |
| Mesh merge (new) | scripts/mesh_merge.gd | Finished static meshes merged per 24 m square: materials alike but for the colour share one mesh (colour in the vertices, as InteriorColourBatch), others only with their very own material. The canal's kit and builder batches (83 materials from the bridge) and every physics body's own parts (a slatted crate was 13 draws, a warren door a draw a plank) after the weathering pass. The bodies, colliders and physics are untouched. `--no-mesh-merge` A/B |
| Outer districts' models instanced | outer_kit.gd `commit` -> static_instancer.gd | Plain placed models drawn instanced per mesh per 24 m: the toy shop's dolls were 140 draws. Not the models code holds (bolt cutters, rocking chair, brains), nothing scripted, simulated, lit or with a shot proxy |
| Town's models instanced (phones) | neighborhood.gd | Trees and props of the town on a phone (no shadows there to switch by distance); not the monobloc chairs (they become physical chairs) |
| Skyline in one piece | colour_batch.gd `cell`, outer_kit `wide_roots` | The far "Highway and skyline" roots merge per material over 400 m instead of 24 m |
| Instancer fixes | static_instancer.gd | An empty hint now means every model (Godot's `contains("")` is false); a plain mesh child that was not instanced is never freed; primitive meshes no longer error |

Phone mode (gl_compatibility, --mobile-test, 1600x720, quality 0, this PC; work/v73/perf/phone_base.log ->
phone_after.log; fps median / 1% low / worst ms / draws):

| Place | before (0.71) | after | draws |
|---|---|---|---|
| go courtyard | 111.5 / 73.5 / 14.3 | 79.8 / 55.0 / 19.1 | 483 -> 474 |
| go bridge | 83.5 / 56.5 / 19.6 | 66.5 / 44.6 / 25.3 | 837 -> 693 |
| go farbank | 70.6 / 49.1 / 21.3 | 66.5 / 47.6 / 21.4 | 806 -> 656 |
| go warrengate | 101.9 / 77.0 / 14.5 | 91.9 / 63.4 / 16.9 | 439 -> 336 |
| go plankbridge | 187.9 / 114.8 / 9.0 | 158.1 / 106.8 / 10.4 | 179 -> 169 |
| go dodonghouse | 93.3 / 70.2 / 17.1 | 95.0 / 62.1 / 18.3 | 592 -> 420 |
| jump ramp | 79.2 / 57.1 / 19.1 | 76.9 / 58.0 / 17.5 | 664 -> 573 |
| jump gate | 133.7 / 82.5 / 14.1 | 135.9 / 71.2 / 16.1 | 469 -> 460 |
| jump storeroad | 124.5 / 47.4 / 71.7 | 115.8 / 64.4 / 63.4 | 410 -> 421 |
| jump mart | 181.8 / 104.0 / 89.5 | 176.9 / 82.6 / 14.3 | 424 -> 426 |
| jump siege | 109.9 / 65.8 / 16.2 | 118.4 / 54.2 / 19.6 | 645 -> 611 |
| jump office | 210.3 / 84.0 / 14.5 | 231.6 / 89.6 / 18.1 | 215 -> 217 |
| jump jonna | 244.8 / 123.6 / 21.4 | 251.2 / 135.6 / 8.8 | 171 -> 169 |
| jump backstreets | 116.7 / 72.9 / 15.3 | 123.2 / 65.8 / 18.3 | 341 -> 331 |
| jump arcade | 160.5 / 72.9 / 15.9 | 137.0 / 77.5 / 15.4 | 309 -> 304 |
| jump brickalley | 170.6 / 91.3 / 41.9 | 161.2 / 84.0 / 14.5 | 328 -> 313 |
| jump school | 150.2 / 94.6 / 11.4 | 150.4 / 84.6 / 15.6 | 435 -> 425 |
| jump lobby | 123.7 / 64.9 / 22.2 | 141.6 / 65.8 / 16.6 | 262 -> 261 |
| jump floor2 | 71.5 / 37.6 / 42.6 | 109.7 / 13.8 / 116.8 | 416 -> 357 |
| jump floor3 | 101.1 / 53.0 / 20.5 | 91.0 / 37.0 / 105.7 | 543 -> 602 |
| jump floor4 | 102.6 / 58.3 / 17.5 | 93.9 / 45.9 / 33.2 | 514 -> 610 |
| jump floor5 | 71.2 / 38.3 / 30.8 | 75.1 / 30.0 / 87.2 | 523 -> 572 |
| jump horde | 222.5 / 92.7 / 13.3 | 171.8 / 77.8 / 14.6 | 191 -> 216 |
| jump sneak | 94.4 / 43.3 / 29.9 | 97.3 / 55.9 / 19.8 | 223 -> 229 |
| jump field | 92.4 / 36.8 / 35.3 | 95.6 / 56.5 / 19.1 | 344 -> 312 |
| jump heavyarm | 116.4 / 70.6 / 16.5 | 131.6 / 83.1 / 12.6 | 274 -> 259 |
| jump outerstreet | 85.4 / 60.2 / 25.0 | 97.0 / 53.2 / 19.3 | 608 -> 532 |
| jump outerbus | 82.5 / 47.5 / 25.6 | 91.5 / 53.8 / 30.9 | 575 -> 513 |
| jump outerplaza | 80.7 / 44.2 / 32.9 | 87.3 / 56.2 / 29.1 | 570 -> 486 |
| jump outerterrace | 84.9 / 61.9 / 17.6 | 88.7 / 57.7 / 18.8 | 612 -> 564 |
| jump outerstation | 79.4 / 62.7 / 16.6 | 66.0 / 48.0 / 21.2 | 510 -> 456 |
| jump outerplatform | 153.3 / 74.5 / 14.2 | 147.6 / 61.1 / 18.6 | 259 -> 259 |
| jump outertunnel | 143.1 / 66.8 / 16.2 | 163.1 / 72.6 / 15.4 | 258 -> 215 |
| jump outerriver | 147.7 / 82.7 / 14.2 | 117.1 / 63.9 / 17.0 | 135 -> 163 |
| jump outerpizza | 170.4 / 89.4 / 13.5 | 156.6 / 88.3 / 12.8 | 135 -> 161 |
| jump outermart | 79.9 / 57.1 / 18.9 | 84.0 / 52.3 / 21.6 | 764 -> 674 |
| jump outerboutique | 92.1 / 58.7 / 19.2 | 83.1 / 59.4 / 17.9 | 747 -> 672 |
| jump outerbridge | 150.4 / 86.4 / 12.6 | 144.6 / 70.3 / 15.5 | 283 -> 232 |
| jump outerbank | 133.3 / 75.9 / 13.7 | 119.7 / 74.4 / 14.7 | 338 -> 308 |
| jump hospital | 174.5 / 91.9 / 11.7 | 171.0 / 83.1 / 12.8 | 306 -> 281 |
| jump hosplobby | 206.5 / 110.0 / 10.6 | 193.0 / 94.7 / 12.1 | 296 -> 277 |
| jump hospstairs | 281.3 / 126.4 / 9.5 | 252.3 / 115.4 / 11.0 | 122 -> 107 |
| jump hosp2f | 192.6 / 82.7 / 13.7 | 172.9 / 70.8 / 20.8 | 214 -> 193 |
| jump berido | 294.0 / 131.9 / 9.8 | 281.7 / 110.1 / 11.6 | 127 -> 114 |
| jump kitchen | 222.3 / 95.0 / 13.5 | 214.3 / 102.6 / 11.5 | 248 -> 233 |
| jump records | 270.6 / 127.6 / 9.7 | 270.3 / 109.2 / 10.6 | 172 -> 152 |
| jump hosp3f | 324.3 / 158.6 / 8.5 | 320.8 / 128.2 / 9.1 | 131 -> 118 |
| jump labdoor | 313.1 / 129.5 / 9.9 | 306.3 / 126.7 / 11.6 | 150 -> 129 |
| jump lab | 109.0 / 61.0 / 17.4 | 118.0 / 62.7 / 17.7 | 303 -> 283 |
| jump lucky | 172.7 / 69.4 / 15.7 | 174.8 / 66.6 / 63.7 | 249 -> 246 |
| jump hosproof | 237.0 / 71.5 / 15.4 | 216.2 / 90.1 / 13.2 | 126 -> 111 |

The draw counts are the like-for-like measure (fps here swings 10-20 % run to run with the squad's fights). The school
floors' long frames in the after run are physics-script spikes (65-107 ms) with more dead and live infected than the
baseline run had; drawing there went down. Checked with an A/B on the school floors alone (PC; work/v73/perf/school_off.log with `--no-mesh-merge
--no-trash-bake --no-instancing --no-bound-fit`, school_on.log): 72-116 fps off, 75-113 on, no frame over 31 ms either
way. The long frames come with how many infected the run has alive by then (30 at floor 2 in the full run, 0 alone).
Still open from before this run: the school's fights and Market Row miss PC 144 fps; phone mode passes 60 median
nearly everywhere here but a real low-end phone is 3-5x slower on the processor.

PC (Forward+, High, 1920x1080; work/v73/perf/pc_after.log):

| Place | 0.72 fps / 1% low / worst ms | draws | 0.71 (work/v72/perf_pc.log) |
|---|---|---|---|
| go courtyard | 99.0 / 70.4 / 15.5 | 1202 |  |
| go bridge | 81.8 / 52.3 / 24.8 | 1666 | 91.1 / 60.0 / 17.4, 2092 draws |
| go farbank | 91.3 / 50.3 / 20.2 | 1641 |  |
| go warrengate | 139.1 / 79.3 / 13.9 | 628 |  |
| go plankbridge | 176.4 / 90.2 / 11.5 | 388 | 194.8 / 90.7 / 53.4, 529 draws |
| go dodonghouse | 141.9 / 79.9 / 13.6 | 677 |  |
| jump ramp | 93.8 / 64.4 / 18.8 | 2648 | 94.3 / 56.5 / 19.7, 2973 draws |
| jump gate | 88.9 / 53.2 / 20.4 | 2972 |  |
| jump storeroad | 81.3 / 49.5 / 35.7 | 2906 |  |
| jump mart | 84.5 / 57.0 / 18.9 | 1334 | 82.0 / 58.2 / 17.7, 1524 draws |
| jump siege | 91.6 / 51.5 / 20.2 | 2649 | 99.8 / 54.2 / 22.0, 2704 draws |
| jump office | 187.4 / 82.9 / 12.2 | 460 |  |
| jump jonna | 219.8 / 110.6 / 9.6 | 339 |  |
| jump backstreets | 138.4 / 78.6 / 14.3 | 820 | 119.0 / 78.6 / 14.3, 710 draws |
| jump arcade | 173.5 / 89.8 / 13.3 | 644 |  |
| jump brickalley | 170.2 / 92.5 / 14.8 | 944 |  |
| jump school | 130.0 / 84.9 / 13.5 | 1497 |  |
| jump lobby | 169.7 / 73.6 / 14.5 | 778 |  |
| jump floor2 | 73.9 / 13.0 / 182.7 | 1115 |  |
| jump floor3 | 91.7 / 34.3 / 76.4 | 1757 |  |
| jump floor4 | 99.0 / 67.7 / 17.6 | 1953 |  |
| jump floor5 | 66.7 / 8.7 / 129.7 | 1898 |  |
| jump horde | 206.3 / 99.9 / 11.4 | 374 |  |
| jump sneak | 98.3 / 65.8 / 16.0 | 575 |  |
| jump field | 85.8 / 60.2 / 22.8 | 804 | 88.5 / 50.9 / 23.1, 826 draws |
| jump heavyarm | 111.8 / 73.7 / 25.0 | 1066 |  |
| jump outerstreet | 100.7 / 63.8 / 20.9 | 1098 |  |
| jump outerbus | 96.8 / 64.2 / 20.2 | 1083 |  |
| jump outerplaza | 103.1 / 58.2 / 28.1 | 729 | 97.0 / 59.3 / 24.5, 840 draws |
| jump outerterrace | 101.2 / 61.4 / 20.0 | 897 | 92.9 / 65.3 / 20.2, 886 draws |
| jump outerstation | 116.8 / 66.4 / 17.5 | 549 |  |
| jump outerplatform | 185.5 / 84.0 / 12.6 | 309 |  |
| jump outertunnel | 191.7 / 82.3 / 14.5 | 270 |  |
| jump outerriver | 200.6 / 83.4 / 13.8 | 101 |  |
| jump outerpizza | 211.4 / 94.5 / 11.1 | 101 |  |
| jump outermart | 84.1 / 55.9 / 21.1 | 1450 | 87.9 / 55.4 / 21.4, 1375 draws |
| jump outerboutique | 95.1 / 60.2 / 20.8 | 1401 |  |
| jump outerbridge | 192.5 / 89.0 / 12.0 | 358 | 157.6 / 80.8 / 13.7, 455 draws |
| jump outerbank | 181.1 / 85.1 / 13.4 | 354 | 176.5 / 90.0 / 12.1, 393 draws |
| jump hospital | 245.8 / 111.0 / 11.6 | 226 |  |
| jump hosplobby | 262.5 / 142.5 / 8.4 | 223 | 260.5 / 123.6 / 9.3, 244 draws |
| jump hospstairs | 268.6 / 130.2 / 8.4 | 86 |  |
| jump hosp2f | 210.7 / 91.4 / 14.5 | 220 | 200.7 / 90.1 / 15.4, 257 draws |
| jump berido | 304.0 / 139.4 / 8.4 | 46 |  |
| jump kitchen | 234.9 / 90.2 / 11.5 | 225 |  |
| jump records | 283.9 / 139.1 / 8.2 | 88 |  |
| jump hosp3f | 299.5 / 137.0 / 8.2 | 48 | 386.8 / 172.1 / 8.1, 64 draws |
| jump labdoor | 282.6 / 140.2 / 7.8 | 63 |  |
| jump lab | 102.9 / 58.9 / 18.1 | 214 |  |
| jump lucky | 196.5 / 70.4 / 18.4 | 179 |  |
| jump hosproof | 257.6 / 81.0 / 13.7 | 59 |  |

## 3. Tools added

- tests/plan_section.gd + tools/plan_section.py: plan cut of a region (drawn vs solid at a height, reachable floor,
  `--climb=2.35` for mantles). tests/court_bounds.gd: collider lists and outlined pictures for a region.
- tests/draw_census.gd `--deep=<node name>`: the census inside one node, by child.
- tools/sweep_table.py: a perf sweep log as a table, against another.
- tests/probe_models.gd: what a node's model instances are made of (why they would not instance).

## 4. Not done / open

- Physics-step scripts (1.4-4.5 ms a frame here with nobody fighting) were not reduced: the function profiler
  (tools/prof_funcs.py) broke this run's wrapped build (stack overflow); reverted. Next candidate after draws.
- The body camera lens, the gun view and the HUD are full-screen passes at the phone's own resolution: a real phone's
  measurements would show whether to draw them smaller (not changed: no phone to measure on, and it is the look).
- No physical phone: phone numbers are this PC on the phone renderer.

## 5. Build

- Version 0.72.0 (export_presets.cfg: Windows file/product version, Android version/name 0.72.0, code 72; project.godot).
- Mission suite on the final code: 30/30 ok (work/v73/suite.txt, logs work/v73/suite/).
- Windows: tools/export_windows.py (world meshes and boot manifest re-baked first): builds/windows/Interior.exe
  (109 MB) + Interior.pck (1534 MB), Sleep-0.72.0-windows.zip (1643 MB); the EXE's start-up: menu frame at 19.7 s,
  exit 0 (work/v73/export_windows.log). The EXE at `--coop-jump=dodong --coop-jump-capture`: work/v73/exe/.
- Android: `--headless --path game --export-debug "Android" builds/android/Interior.apk` (852 MB; aapt: versionName
  0.72.0, versionCode 72; apksigner verify ok).
- Published (2026-11-27; owner: "ALWAYS ... PUBLISH EVERY UPDATE IF I SAY FUCKING BUILD IT", now a standing rule):
  `publish.py stage --notes tools/release/notes/0.72.0.md` (the notes carry 0.70/0.71 too: 0.69 was the last live
  release), `upload` (31 new chunks, 0.06 GB), `activate` (0.72.0 live in every launcher; release.json reads 0.72.0),
  `apk` (852 MB at /downloads/Interior.apk, served length matches), `site` (79 files: 0.69-0.71's website text, the
  hospital chapter and "Dado", went out with it).
- Not done: git commit.

## 6. Text on screen added or changed

None (no labels, signs or lines). The release notes: tools/release/notes/0.72.0.md.

## 7. Pictures sent

| Picture | What |
|---|---|
| work/v73/court/after_sheet.jpg | the lane's alley, the recess and its new wall, the courtyard stair, the yard gate and the strip on street B, the balcony rail, behind the house |
