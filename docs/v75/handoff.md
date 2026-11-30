# 0.75 handoff: the bridge-to-Rip-Room scan, where the infected come from, the squad's gun handling

Owner (2026-11-28): complete scan and error detection from the Bridge to the Hospital to the Rooftop to the Rip Room
to the 5th floor (voids, wrong/no collision, wrong objects, Z texture glitches); a complete overhaul of how zombies
are spawned (never in front of or near a player; spawn points from all maps' waypoints, doors, alleys); squadmates
animated when shooting, reloading, hit, vaulting (Azrin and Azrael's vault); build and publish.

Work, logs, pictures: work/v76/ (scan/, spawn/, anim/, suite*/, final/).

## 1. The scan (a subagent; full report in work/v76/scan/)

| Scan | Tool | Before | After |
|---|---|---|---|
| Edges off the world (nothing below for 60 m), offsets 0 / 0.375 m | tests/world_audit.gd `--coop` (new mode, player's own climbing, 39 places) | 476 / 39 (bridge, riverside) | 0 / 0 |
| Fall-in, no way out | same | 11 / 40 | 1 / 8 (Rip Room furniture-climb lattice effects; reach floods walk them) |
| Views straight through to nothing | tests/void_views.gd (new; magenta sky, 23 indoor jumps) | 33 (hospital) | 0 |
| Fake (drawn, walk-through) clusters / spots | tests/fake_audit.gd (+ bridge spots) | 46 / 131 | 25 / 52 (553 of 617 rays are cloth curtains, on purpose) |
| Invisible (solid, nothing drawn) clusters / spots | same | 36 / 63 | 26 / 52 |
| Z-fight / floating: bridge, far bank, riverside, hospital, Rip Room | tests/surface_audit.gd + tools/surface_audit.py | 2/12, 48/23, 4/16, 7/7, 4/18 | 0/0, 35/1 (hidden faces), 1/1, 0/1 (deliberate), 0/10 (neon beads) |

Fixes (file:line in the report): bridge arch feet colliders inside the drawn ribs, parapets as guards with mesh
screens, the deck hole's barriers on the deck with a screen, the river wall a 2 m guard, planters solid, tricycle off
the wall; far bank wreck/booth/tent/front solid, floodlight tower legs instead of a big invisible box, vehicle boxes
fitted; hospital ceiling holes closed by dark cavities, lights hung on cables, monitors/ducts/mullions/coat stand/coffee
machine/water cooler solid, parapet and skyline flicker; hospital.gd `_view`: the third floor drawn from the records
room; Rip Room balustrades follow the stairs, lights against ceilings and walls, deck/step/terrace/diving-board flicker.

## 2. Where the infected come from (scripts/coop/spawn_director.gd, host)

- Every `mission.spawn` goes through `director.admit`. SEEN: a clear ray from any human's eye (standing/crouched/down)
  to the feet, middle or head of the spot, inside a 93-degree cone, within 90 m. NEAR: anyone of the squad within
  12 m (awake) / 6 m (asleep, wandering). Either: HELD (made, hidden, out of the physics and `mission.enemies`, sent to
  nobody), let out where it is once clear, or (awake, after 0.35 s) moved to the best hidden spawn point near where it
  was meant to be. Held ones count toward waves; let go after 24 s / 70 s or 160 m from everyone.
- Spawn points: the waypoint graph walked outward from the player (BFS along links: by the way a body walks, only
  nodes joined to the squad, so never behind a seal), 15-46 m; doorways score highest (reported by the wall builders:
  outer_kit `doorway` from hospital_world/rip_world/outer_row walls with gaps, plus Store Road's houses, the college's
  classroom doors, the Rip Room's burst doors), then the graph's dead ends/corridors, behind the squad a little more.
  Before the graph is there (seconds after a board), random samples under the same rules.
- `mission.spawn_lurker`: placed waiters (the hospital's balcony faller, the ER bay behind its curtain (now waiting
  there from the lockdown on), the morgue's; Outer Street's body bags, train, stair; the Rip Room's wall Berserker and
  watcher) are made exactly at their spot but only when nobody sees it (3 m clear); door bursts (college classrooms,
  Rip Room doors) are made behind the still-shut door (no near rule) and the door opens after.
- waypoints.gd: the new circle round the players is built first (`NEAR_FIRST`); after a jump nothing near was built
  for a minute.
- `spawn_exact` (tests, the debug Berserker); debug jumps place exactly (they build round where the squad is put).
- `--spawn-audit` prints INTERIOR_SPAWN_VIOLATION for any infected that comes into being seen or near; the suite runs
  it on every row and fails on a violation (SLEEP_SUITE_NO_AUDIT=1 to leave it out). New suite rows: spawns,
  spawns_hospital, spawns_rip (tests/spawn_director_check.gd: held in view, out unseen 12+ m away, sleeper waits for its
  own spot, waves from 24 facings: 0 seen/near, all on the joined graph, placement under 2.2 ms).
- Before 0.75 `spawn_near` picked a spot 7.5-15 m away and ranked one in plain view of the player higher.

## 3. The squad's gun handling (scripts/coop/squad_pose.gd, every peer)

A SkeletonModifier3D on every survivor figure with a gun (made in figure.carry), over the town rig's clips:
low ready / aim (rifle shouldered and bladed, pistol isosceles, pitch from the look), recoil per shot, reloads keyed
to gun.gd's own times (mag out and dropped as a falling copy, fresh from the vest, seated, handle/slide racked, sounds
at the gun; shotgun shell by shell), a flinch when health drops, and the vault and climb: Azrin and Azrael's speed
vault keys (E:/GameDev/azrin_and_azrael tools/blender/build_character.py `vault`) turned into the town rig's space,
two-bone IK on every limb, the planted hand on the real top, a foot clamp so the tucked feet clear it. Data: the team
table's `act` (9 floats: session._my_act for players via send_pose, bots.gd for the AI). Tests:
tests/squad_pose_views.gd (renders, hands on the gun within 2 mm), tests/squad_pose_game.gd (AI squad in a real game:
aim, reload, kick, flinch all seen). Pictures: work/v76/squad_animation_sheet.jpg, work/v76/anim/game_sheet.jpg.

## 4. Text on screen added

None in the game. Release notes (shown in the launcher and on the site): tools/release/notes/0.75.0.md, 0.75.1.md.

## 5. Checks, performance, build, publish (0.75.0)

work/v76/final/STATUS.txt (the unattended finish: work/v76/finish.py): the full suite 35/37 (coop_integration and
coop_heavyarm), the failed rows again (work/v76/final/suite_rows: 6/7, coop_jumps_each passed on its retry), perf
sweeps, both exports. The driver then stopped at the publish (exit 0xC0000142: the session that started it had closed
its console); the five publish steps were run by hand: 0.75.0 live for the launchers, the APK and the site
(2026-11-28 ~18:00).

## 6. 0.75.1: a weapon laid on the ground stopped the frame (and a sleeper held through a shot)

The 0.75.0 sweeps had one 75-470 ms frame in many rows (the bridge, the far bank, the mart, the bus, the Heavy-arm,
the hospital's lobby; work/v76/final/perf_*.log), all in the process stage. Found with two new tools:
- tests/spike_trace.gd (`-- --spike-trace` on tests/coop_perf_sweep.gd): a marker under every node of the tree; a
  frame over 30 ms prints where between the markers the time went. Both long frames fell inside the session's own
  `_process` (mission.render).
- Statement timing inside mission.render (taken out again): the `drops` loop, `_lay_weapon`, a blocking
  `load()` of the weapon's own model (3-11 MB .glb with up to 14 textures) on the frame it was laid, on every peer,
  at the first sight of each of the 21 kinds. Old (since 0.48): 0.75's NEAR_FIRST waypoints only scatter the drops
  sooner, so they now land inside the sweep's measuring window.

Fix: `InteriorArsenal.scene(id)` reads a weapon's model once and keeps it (mission `_lay_weapon`, gun.gd
`_build_variant`, `_show_pistol_model`); the PC reads all of them at boot (tools/boot_manifest.py EXTRA_DIRS now has
assets/models/guns: they were never in it); a phone with 3.5 GB or more reads them in its menus (phone_warm.gd), a
smaller phone keeps the last 6 it saw. The sweep reads them first (it starts main.tscn without the boot scene).
After: 0 long frames in 42 rows (work/v76/spike/fix*.log, ab_*.log); worst frames 18-29 ms where the squad fights
(physics scripts), as before 0.75.

Also checked, not a cost: the squad's gun handling. tests/squad_pose_bench.gd: 19-21 us per squadmate per pose
(aim/ready), 24 reload, 42 vault: under 0.1 ms a frame for four. (A skeleton advanced by hand runs its modifiers in its
deferred update: they land in the sweep's "render" bucket, not "process".) `-- --no-squad-pose` (measuring only)
leaves the town rig's clips alone. **This PC's sweeps swing up to 2x between runs** (work/v76/spike/ab_*.log: the
same build and place 114 vs 292 fps, every stage halved): compare only interleaved, repeated runs.

The suite's coop_escape failed once ("a shot wakes the rest of them, 1 still asleep"): a sleeper held by the spawn
director (hidden, not processed) did not hear the shot and came out asleep. mission `fired` now wakes held ones too
(`director.held_figures()`); woken while held, they come out hunting under the director's rules for the awake.

Then coop_escape and coop_heavyarm failed (again and on retry). Traced (work/v76/heavy/): both tests took the first
squad AI for "none": its id is -1 (session.add_bot counts down from -1), the tests' "no bot" was -1 too. Heavy-arm's
checks never put the AI down before the charge, so he went for it (nearer) one run in three; coop_escape skipped "the
squad AI is in the room". Tests now use 0 for none. That check then failed for real one run in four: in the hide, a
squad AI walked into 501 only behind its leader (the quiet trail, four steps back), so it stopped in the doorway when
the leader stopped just inside, or went for a pickup in the corridor, and the door waited its full 40 s and shut with
it outside. Now `_start_hide` sends every squad AI on its feet to its own spot in 501 (escape HIDE_SPOTS, bots.gd
`send_all`, a hold), let go at `_start_sneak` (`release`). coop_escape 4/4 after.

Release notes: tools/release/notes/0.75.1.md. Checks, perf, exports, publish: work/v76/final_751/STATUS.txt
(work/v76/finish_751.py): suite 37/37 first time; perf_pc/perf_phone; both exports; 0.75.1 live for the launchers,
the APK and the site (2026-11-28 20:02). Earlier attempts: work/v76/final_751_run1, _run2.

| 63 places, whole run | 0.75.0 | 0.75.1 |
|---|---|---|
| PC frames over 100 ms | 7 (warrengate 620, bridge 319, bank 264, mart 204, bus 198, Heavy-arm 175, brickalley 111) | 0 |
| Phone mode frames over 100 ms | 8 (arcade 455, bank 455, bridge 296, hosplobby 248, warrengate 153, ...) | 1 (warrengate 113) |
| PC rows over 25 ms | 13 | 5 (storeroad 32, floor2 33, floor3 26, floor5 41, outerplaza 33: fights, as in 0.73) |
| Phone rows over 33 ms | 16 | 6 (warrengate 113, bridge 64, storeroad 63 (since 0.73), field 41, courtyard 38, riptop 34 (results screen)) |

(Medians went 169 -> 193 PC and 119 -> 229 phone mode, but this PC swings up to 2x between runs: not a measure.)
EXE start-up: files read 13.5 s (was 11.0 s: the arsenal's 127 files), first frame at 24.3 s (22.9 s).

## 7. Open

- Phone mode, `go warrengate` (chapter one's teleport to the canal warren): two ~110 ms frames in the render stage
  (draws: likely shaders compiled on first sight). 0.73: 17 ms; 0.75.0: 153 ms; PC 12 ms. Not traced yet.
- coop_heavyarm's drum check ("a drum in his lane went up on him") fails about 2 runs in 22: the charge "crashed" (moved
  under 35% of its step) before reaching the drum. Neither the infected (layer 8) nor bodies are on his mask (1|2|4),
  14 traced runs in a row passed: cause not found. The suite's retry covers it.

- The scripted scares now wait for nobody to be looking (owner's rule): a player staring at the balcony or a body bag
  delays that beat until they look away.
- Cloth curtains have no collider, so the sight check sees through them (the ER one is placed early for that reason).
- Strafing still plays forward walk legs under the aimed upper body.
- Junctions in work/v76/snap*, snap_before, snap_final point at game/assets and game/.godot: `rmdir` them, never
  delete recursively.
