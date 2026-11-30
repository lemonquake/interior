# 0.69 handoff: the hospital measured, its holes shut, its dread layer

Owner's ask (2026-11-26): run the full mission suite and the hospital perf sweep; no holes, clean triggers, enough
details and enough horror and creepiness, level design that holds up as an AAA game.

## What the measurements found (before any change)

| Check | Result before | Cause | Fix |
|---|---|---|---|
| Perf sweep, hospital rows (new) | **~3 fps everywhere in the hospital**, PC and phone mode: process ~350 ms a frame, render ~6 ms | After the bridge `mission.render` frees Ma'am Teves and the students every frame and `escape.render` (`_ensure_people`) made all five again every frame: five character loads a frame (`figure.setup` ~230 ms). Shipped in 0.68; it also stretched the board's hospital loading (37.8 s headless) | escape.gd `_ensure_people` returns once `bridge_out` is set |
| Mission suite, baseline (0.68 code, frozen copy work/v69/snap) | 21/26 ok; FAIL coop_integration, coop_jumps_hospital, outer_walk, outer_walk_mart, hospital (stopped: at 3 fps it was heading for its timeout) (work/v69/suite_baseline.txt) | see the rows below | |
| coop_integration | FAIL: "Outer Street complete -> final campaign results" | The test still ended the run at the bridge (0.68 moved the end to the hospital's flare) | The test walks bridge -> board -> hospital -> flare |
| outer_walk, outer_walk_mart | FAIL: "across the bridge: WON" | Same: stale since 0.68 | tests/outer_street_walk.gd expects the bridge's board |
| coop_jumps_hospital | FAIL 8 checks: "the shutters down" at every jump past the entrance | A debug jump starts the lockdown shutter nearly down (`_shutter_t` .999): the branch that turns its collider on never ran (the front was open onto the put-away street) | hospital.gd `sync` turns the collider on whenever `hosp_shut` is set |
| Hole audit, hospital (new rows) | 55 voids + 2 sequence breaks | (1) the second floor's outer walls stopped at its ceiling (6.9 m), 1.2 m under the third floor's slab: a crawlable plenum open to the outside, reached from the hidden stair (step off it onto the false wall's top). (2) the grand stair's hanging top was a perch reachable from the rubble/barricade (a way up past the stairwell). (3) the hidden stair was the second floor's root; nothing closed its shaft after the seal | (1) second-floor outer walls up to the slab; the hidden stair's shaft walled to the slab. (2) the hanging flight now hangs at a slant nobody stands on. (3) the stair is the third floor's; the floor's steel hatch rolls over its shaft at the seal |

Note: outer_kit's colliders live on `bodies[r]`, siblings of `roots[r]`: `_put_away` hides and stops a root but its
colliders stay. Holes come from open gaps, not from floors vanishing.

## The dread layer (scripts/coop/hospital_dread.gd)

hospital.gd now extends hospital_dread.gd, which extends hospital_world.gd. Host raises a flag; every peer plays it;
`dread_settle` (called from `debug_settle`) lays the beats behind a jump down as played.

| Where | Beat | Flag |
|---|---|---|
| Lobby | The public address's chime as the shutters come down; 4.6 s later something comes over the balcony's rail through a pane of its glass and drops into the lobby; the ring light starts to die | `hd_fall` |
| ER | The third bay's curtain torn aside from behind; a patient comes through it | `hd_er` |
| Back corridor | Its far light dies with a click; a gurney rolls out of the dark at the squad and bumps to a stop | `hd_gurney` |
| Morgue | A drawer slides out by itself; the tube goes bad; what was in it comes out | `hd_morgue` |
| Pharmacy (new) | Off the back corridor (what was a jammed door): shelves, counter, a dead pharmacist, a kit and ammunition, two infected | zone `pharmacy` |
| Duct | Something bangs along the duct behind the crawler, closer each time; the lights back there go out | `hd_vent` |
| Second floor | Speaker crackle when the fire door shuts; the nurses' station's monitor beeps and flatlines when someone walks up (per peer); the operating lamp swings on its arm; ward A's curtain moves as if breathed on | `hosp_f1_shut` |
| Third floor | The floor's hatch rolls over the hidden stair's shaft (the seal); every 7-13 s something heavy throws itself at the inside of the laboratory's door, the door shakes, the corridor strips flicker; after the five things are given: silence (speaker crackle) | `hosp_f2_shut`, `hd_thump` |
| Laboratory | The red pod knocks when someone stands near it, faster while the doctor tells the story; the tanks' glow beats like a heart, slow, racing while Doctor Lucky is out, dark when he dies (the brains stop turning) | `hd_pod` |

Seal triggers tightened: the fire door counts a player only past x -15.3 (clear of the doorway); the third floor's
seal only once nobody is on the hidden stair or over its shaft.
Doctor Lucky's and Doctor Berido's path searches are capped at 4 ms a tick (`nav.search_deadline`, as the squad AI's
since 0.67): someone up on the catwalk or the roof is unreachable for Lucky's feet and an uncapped search read the
whole hall.

## Details added

Wheelchairs, oxygen cylinders, crash cart, X-ray light boxes, folding screens, linen carts, yellow clinical-waste bins,
fire extinguishers, sanitizer dispensers, exit pictograms (green, a figure and a door, no words), a medicine trolley,
an anaesthesia machine, blood bags; the third floor's room fronts are real windows now (they were solid walls with a
glass decal), with blinds, the director's office dressed, a break room seen only through the glass (one of them on the
floor); the laboratory's jars, fume hood, restraint chair and the sheet-covered table, cables from the pods; outside:
police tape, cones, a tarp under the body bags, a stretcher on its side.

New sounds (made in tools/hospital_sounds.py, machine tones): monitor beep (loop), flatline, PA chime, speaker crackle.

## Text on screen added in 0.69

None. (The exit signs are pictograms.)

## Checks

- tests/hospital_check.gd: 62/62 (was 47), the new beats and seals included (work/v69/hospital_check.log).
- tests/coop_hole_audit.gd: hospital jumps added, with per-jump `wall`/`fence` boxes for ways round a trigger; a fence
  reached now fails the audit. Hospital before: 55 voids, 2 fences; after: 0 voids, 0 fences, 1 drop (the roof's ladder hatch back to the catwalk, 4.2 m, intended) (work/v69/holes/before.log, final.log). Suite row `hospital_holes`.
- tests/coop_jumps.gd: the beats behind/ahead of every hospital jump, the hatch shut.
- tests/coop_integration.gd: bridge -> board -> hospital -> flare.
- Mission suite, final (work/v69/final copy, work/v69/suite_final.txt): 26/27 ok, then 27/27: the one failure was
  hospital_check's "it fell to the lobby's floor", which counted live infected near the balcony (the squad AI can shoot
  the faller first). The check now follows the faller itself (hospital_dread.gd `faller`); hospital, hospital_holes
  and coop_jumps_hospital then passed three runs in a row (work/v69/check). Baseline was 21/26.
- Perf sweep (hospital rows added to tests/coop_perf_sweep.gd; `lab` and `lucky` measured with their infected up):
Measured with nothing else running (the first "after" pass ran beside the suite and showed 25-55 ms physics-script
  spikes at Lucky and the roof that a headless profile could not reproduce; they were the machine, not the game).
  `lab` and `lucky` are measured with their infected up (the fight), the rest quieted as the sweep always does.

  PC (Forward+, High, 1920x1080; work/v69/perf/pc_before.log, pc_quiet.log):

  | Place | fps before -> after | 1% low | worst ms |
  |---|---|---|---|
  | hospital (outside) | 2.6 -> 283 | 2.0 -> 117 | 493 -> 11.3 |
  | hosplobby | 2.5 -> 322 | 1.9 -> 123 | 514 -> 13.1 |
  | hospstairs | 3.1 -> 326 | 2.2 -> 138 | 451 -> 9.3 |
  | hosp2f | 3.2 -> 174 | 2.7 -> 75 | 368 -> 16.0 |
  | berido | 3.2 -> 414 | 2.2 -> 142 | 446 -> 9.3 |
  | kitchen | 3.2 -> 217 | 2.7 -> 76 | 366 -> 14.1 |
  | records | 3.3 -> 351 | 2.8 -> 129 | 351 -> 11.5 |
  | hosp3f | 3.7 -> 397 | 2.9 -> 94 | 345 -> 13.1 |
  | labdoor | 3.7 -> 428 | 2.3 -> 120 | 438 -> 12.4 |
  | lab (10 infected fighting) | 3.8 -> **118** | 2.9 -> 57 | 344 -> 18.9 |
  | lucky (his fight) | 3.6 -> 168 | 3.2 -> 69 | 317 -> 15.9 |
  | hosproof | 3.4 -> 224 | 2.7 -> 83 | 371 -> 13.3 |

  Phone mode (gl_compatibility, 1600x720, quality 0, on this PC; phone_before.log, phone_quiet.log, phone_quiet2.log):
  hospital 194, hosplobby 217, hospstairs 262, hosp2f 175 (13.4 ms worst after the warm-up fix; one 68.7 ms render
  stall before it), berido 266, kitchen 95-138, records 228, hosp3f 281, labdoor 278, lab 89-94 (worst 22.9-30.7 ms),
  lucky 159, hosproof 195 fps; every frame within 33 ms. Before: 2.4-3.1 fps everywhere.

  The one miss: the laboratory fight on PC, 118 fps median against the 144 target (no frame over 19 ms). Its frame is
  spread thin: draw submission 4.0 ms, animation 2.1, physics 2.7 for 10 live infected and 8 bodies; what is left to
  cut there is AI and gore, which the NOW standard forbids.
  Also fixed for the phone path: the town's and school's infected models the hospital's floors use (kinds 7, 8, 9,
  27, 39, 50) are now loaded and warmed behind the bridge's board (mission.gd `hospital_assets`).

## Build (2026-11-26)

- Windows: builds/windows/Interior.exe + Interior.pck via tools/export_windows.py (0.69.0), Sleep-0.69.0-windows.zip
  (1,643 MB); EXE start-up: menu frame at 18.9 s, exit 0 (work/v69/export_windows2.log, the final code).
- The hospital frames were captured with the editor binary on the same code (tests/v63_views.gd `--set=hospital2`):
  the exported EXE ignores an external `--script` and its own `--capture-review` has no hospital view.
- Not done: APK, publish, git commit/push (not asked this time). Release notes are ready in
  tools/release/notes/0.69.0.md.

## Screenshots sent

| When | File |
|---|---|
| The dread layer, 14 views | work/v69/dread_sheet.jpg (work/v69/screens/) |

## Not done / open

- The laboratory fight on PC: 118 fps median with 10 infected up (target 144); every frame under 19 ms.
- The exported EXE has no hospital capture view (`--capture-review`); the review shots are from the editor binary.
- Not asked this time, not done: APK, publish (notes ready: tools/release/notes/0.69.0.md), git commit and push.
- The full-run hole audit (every chapter) was not re-run; only the hospital's jumps (the rest is unchanged code).
