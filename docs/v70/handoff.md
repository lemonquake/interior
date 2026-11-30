# 0.70 handoff: the long bridge finished, the trigger into the hospital

Owner (2026-11-26): "Bridge isnt even finished. No trigger to go to Hospital. TOTAL IDIOTIC WORK"

## What was wrong (measured before any change: work/v70/screens, work/v70/probe_*.log)

| Problem | Cause |
|---|---|
| The bridge's far half drew bare: no arches, wrecks, rails, line or lamps past the middle (also the far-bank skyline's lit towers) | PILCST's `escape.clean()` keeps a box that ended at z 864 (sized before 0.65 lengthened Outer Street). On the debug-jump path Outer Street is built first and the clean catches up after, so `_prune` hid every prop of Outer Street past z 864 (41 + 19 nodes at the far end alone). The same stale box made the debug menu's "The bridge's far end" teleport read "put away". |
| The deck ended in a grey box | Past the barricade the ramp came down into a 50 x 48 m dirt pen walled by 4 m concrete boxes and a rust sheet: never finished. |
| No trigger to the hospital | The chapter ended at an unmarked line on the deck (z 1062), and only in stage 17. A squad that got onto the bridge without the finale starting (a debug teleport there during stage 16) could cross and nothing ever happened (probe B: stage 16 at z 1070, `bridge_out` false). |
| A hole off the deck | A wrecked taxi parked against the west railing at z 1048: on its roof, the railing's collider (top 3.45 m) was a 5 cm step into the river (hole audit, `outerbank`). The middle of the span (z 833..1038) had never been audited. |

## What changed

- **scripts/coop/outer_bank.gd (new)**, in the chain outer_row.gd -> outer_bank.gd -> outer_dread.gd -> outer_street.gd:
  the far bank. The ramp comes down off the deck between red parapets to the army's checkpoint in the riverfront's
  fence: a sliding gate (steel palings, hazard band, razor wire) between two striped posts, standing open, its motor and
  amber beacon on the east post. Through it: sandbag walls (a machine gun on the west one), staggered barriers, a
  floodlight tower on its generator with two heads aimed down the bridge (one failing) and one turned in on the gate,
  the guard booth (lit, its door kicked in), the army's trucks, a tent, three dead soldiers (DEAD figures, kind 18
  sundalo), casings, blood; the riverfront road (floodwall with the army's fence on it, lamps), shut west by a building
  come down across it and east by a burning pile-up; shophouses along it; a side street north toward the hospital
  under a fallen front; taller blocks behind. Every edge stops a body at WALL_H 4.6 m (over anyone's reach standing on
  anything there).
- **The trigger** (outer_street.gd): everyone (the squad's people; bots are brought along) through the gate
  (`past_gate`) -> `_close_gate`: flag `bridge_gate`, the gate rolls shut over GATE_TIME 3 s on every peer
  (`gate_sync`: motor, rattle, beacon, clang; its collider moves with it) -> `_gate_closed`: anything that got through
  on the squad's heels is put down (as at PILCST's rear gate), the nav forgets the gate's cells, `_win_outer_street`
  raises the board and the hospital loads behind it. The board comes after the gate is shut on purpose: the board's
  first loading step hides Outer Street, so a seal shown under it would never be seen.
- Stage 16 with anyone already on the deck or through the gate starts the finale, so crossing always ends the chapter.
- mission.gd: Outer Street carries meta `never_prune` (no earlier chapter's unload puts it away; it has its own
  seals); `_win_outer_street` and `_settle` (hospital jumps) raise `bridge_gate`; the far bank's ground read into the
  nav's map with the rest of the chapter (`premap_outer`); debug jump `outerbank` (debug menu: "The far bank").
- escape.gd: PILCST's keep box runs over all of Outer Street (to z 1254).
- outer_row.gd: the deck's parapets stop a body up to PARAPET_H 4.4 m over the deck; the old dirt pen removed.
  outer_world.gd: the old GOAL_Z constants removed.
- Steering: "bridge" area runs down the ramp; new "bank" area and the link through the gate.

## Text on screen added in 0.70

- Debug menu (Missions tab, Outer Street): button "The far bank".
- Debug jump note: "Outer Street: the bridge's far end, the checkpoint's gate ahead".
No in-game text, signs or lines were added (the gate, the checkpoint and the board use no new words).

- The far bank has its own root (R_BANK 12, "Far bank"): drawn only from the bridge's first arch on (z > 860), so
  Market Row and the mart pay nothing for it.
- mission.gd KEEP_HI (the backstreets' and the mart's unloads) runs on to z 1260 for the same reason as PILCST's box:
  those unloads happen long before Outer Street exists, but what they keep is where the debug teleports stay open.

## Checks

- tests/bridge_probe.gd `--mode=walk` (suite row `bridge_bank`): the real player body off the deck, through the
  barricade's gap, down the ramp, through the gate: the gate rolls shut (no board yet), shuts across the bridge's
  mouth, holds anyone going back; the floodwall, the fronts, both heaps, the side street and the floodwall by the gate
  all stop a body; then the board. 12/12. (work/v70/probe_walk2.log)
- Hole audit (suite row `bridge_holes`, new spots `bridgespan`: three along the span, four on the far bank with the
  gate shut): outerbridge, outerbank, z 868/938/1004, far bank x 94/40/140 and the side street: 0 voids, 0 drops,
  0 fences. Before the parapet fix: 1 void (the taxi by the west rail, z 1048). (work/v70/holes_bank*.log)
- tests/coop_jumps.gd: at the bridge jumps the far gate open, nothing of the bridge or bank hidden, the far end's
  teleport open; past the bridge's board the gate shut. tests/outer_street_walk.gd walks on down through the gate
  (the gate rolling, shut, then the board).
- Mission suite (29 rows, two new): first run 27/29 (the far-end teleport closed by the old KEEP_HI, fixed; and
  coop_kits_modes picking a hurt bot's patch-up over the crates' grenades, which passed alone). Final run 28/29: the one
  miss was hospital_check's "he clings to the walls" (Doctor Lucky's fight is random); the hospital rows then passed
  twice in a row alone. (work/v70/suite_run1.txt, suite_final.txt, suite_hosp1, suite_hosp2)

## Performance (quiet machine; tests/coop_perf_sweep.gd, `outerbank` added)

0.69 = the frozen 0.69 copy (work/v69/final). Note: on the jump path 0.69 drew the bridge's far half and the far
skyline bare (the bug), so its bridge and mart numbers count less than real play drew.

PC (Forward+, High, 1920x1080; work/v70/perf/pc_*.log):

| Place | 0.69 fps / 1% low / worst ms | 0.70 fps / 1% low / worst ms | draws 0.69 -> 0.70 |
|---|---|---|---|
| outerbridge (the near end, facing the span) | 189.9 / 86.3 / 12.3 | 178.7 / 83.3 / 13.0; 160.1 / 78.6 / 13.9 | 247 -> 458 |
| outerbank (new: the deck's end, the far bank ahead) | - | 185.5 / 90.0 / 14.4; 193.2 / 89.8 / 13.0 | 383 |
| outermart | 89.2 / 57.5 / 20.1 | 82.8 / 56.3 / 19.1 (another run with 4 infected up: 80.7 / 51.5 / 29.0) | 998 -> 1335 |

Phone mode (gl_compatibility, 1600x720, quality 0, on this PC; work/v70/perf/phone_*.log):

| Place | 0.69 | 0.70 |
|---|---|---|
| outerbridge | 136.9 / 71.9 / 17.2 | 114.7 / 69.3 / 16.4 |
| outerbank | - | 115.2 / 73.7 / 14.0 |
| outermart (3 runs each) | 76.7 / 19.3; 66.7 / 46.1; 77.5 / 20.7 | 63.5 / 89.7; 79.8 / 17.9; 67.5 / 26.8 |

The bridge and the far bank meet both targets (PC >= 144, no frame over 25 ms; phone steady over 60, no frame over
33 ms). The mart misses them in both versions alike: ~80-90 fps on PC, and on the phone path runs with ~14 ms
physics-script frames and the odd render stall, in 0.69 as much as now. It is Market Row's (0.65), not this change's,
and still open.
- After the far bank moved to its own root (and on the exported code): coop_jumps_outer, bridge_bank, bridge_holes,
  outer_walk, outer_walk_mart, debug_menu 6/6 ok (work/v70/suite_outer_final).

## Build (2026-11-27)

- Windows: builds/windows/Interior.exe + Interior.pck via tools/export_windows.py (0.70.0), Sleep-0.70.0-windows.zip
  (1,643 MB); the EXE's start-up: menu frame at 19.4 s, exit 0 (work/v70/export_windows.log).
- Version bumped to 0.70.0 (project.godot, export presets; Android version code 70). Release notes:
  tools/release/notes/0.70.0.md.
- Not done (not asked): APK, publish, git commit and push.

## Screenshots sent

| When | File |
|---|---|
| Before / after, 9 views | work/v70/bridge_far_bank_sheet.jpg (work/v70/screens = before; after2, after3, after4 = after) |

## Not done / open

- Market Row's mart misses the frame targets in 0.69 and 0.70 alike (PC ~80-90 fps; phone path runs with ~14 ms
  physics-script frames and odd render stalls). Untouched here.
- The exported EXE has no capture view for the far bank (`--capture-review`); review shots are from the editor binary
  (tests/bridge_probe.gd `--mode=views`).
