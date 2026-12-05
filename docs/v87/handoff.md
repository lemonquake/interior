# 0.86 handoff: Survive the Night, the nonstop night

Owner (2026-12-01), on 0.85's mode: infected spawned in one place; they should come from everywhere, nonstop until the
timer, with the number per spawn worked out per player and level; other kinds from wave 3; every sixth wave a Boss wave
of Armored zombies (500 health, armour, counts per player); jumping zombies from level 4; a Titan on level 10 (slow, 4x
bigger and bulkier, spiked club, very slow attacks, 75 a blow, 1000 health; 1 on 10, 2 on 20, 3 on 30); Doctor Lucky on
level 9; cleanup of the mess (limbs, gore, bodies past a count; items past a count given a minute); and two very big
improvements of my choosing. Work, renders and logs: work/v86/.

## 1. The night (survive.gd)

- No wave total. From the moment night falls until the timer ends, batches come out of the dark at a random bearing all
  round the clearing (62-125 m out, not within 42 m of anyone, not by a landmark), a few metres apart.
  - A batch: round((2 + 0.45 x (night - 1)) x (1 + 0.5 x (survivors - 1)) x the mode's wave factor). Night 1 alone: 2;
    night 1 with five: 6; night 10 with five: 18. On a boss wave x 0.65 (the armored are the wave).
  - One every 7 s on night 1, 0.5 s sooner each night, never under 2.5 s.
  - On their feet at once (the cap): 14 + 2 a night + 3 per extra survivor, at most 34 (phones 22). A batch only fills
    what the cap leaves.
  - Made one figure a tick (survive's own `_spawn_q`; mission.later's three a tick was 3-4 ms of a tick).
- Kinds: nights 1-2 the town's people only; from 3 students, teachers, maintenance men and runners; from 4 the
  laboratory's; from 7 the Berserker now and then. Squad size counts squad AI (they fight).
- `TUNE`: batch_base, batch_level, batch_player, batch_every, batch_faster, batch_min, boss_every, boss_fodder, cap_*.

## 2. The wave's own (specials.gd; every game dresses them from the kind it is sent)

A kind on the wire is the model's number + 1000 x the variant (1 armored, 2 jumper, 3 Titan), carried as the figure's
meta `net_kind` (session.send_state, mission._finish, survive's fallen calls); survive.gd's `make_enemy` dresses it.

- **Armored** (boss waves, every sixth night): a townsperson in the squad's riot gear (helmet, chest armour, pauldrons,
  leg guards: assets/characters/gear). 500 health. What a round keeps by where it lands: head 0.4, chest/spine 0.45, hips
  0.55, upper arms 0.6, thighs 0.7, shins 0.55 (`ARMOUR`); a ring off the metal; nothing under the gear is torn off while
  it stands; walks 1.7-2.3 m/s, hits for 12, walls x1.4. Count for the night: ceil((2 + night / 6) x (0.6 + 0.4 x
  survivors)), spread evenly from 20 s to 80 % of the night (night 6: 3 alone, 8 with five; night 12 with five: 11).
  No boots: a boot's `covers_below` trims the body mesh per figure (14-22 ms each, measured).
- **Jumper** (from night 4): a runner model, 3.5-4.3 m/s, 80 health. With a clear line at 0.9 m and 1.9 m to a survivor
  3.2-9 m off it springs (an arc, `launch`), lands for 14 within 1.7 m and stumbles; again after 3-5 s. At a lone wall it
  goes straight over in under a second. Share of each batch: 8 % on night 4, +2.5 % a night, at most 30 %.
- **Titan** (night 10: one; 20: two; 30: three...): a maintenance man drawn at 4x (`TITAN_SCALE`), a nail-studded
  hardwood club in the right hand (made in specials.gd `_club`), its clips at 0.34 speed (`anim_rate`: its blows' timing
  follows), 1.55 m/s, reach 3.6 m, a blow every 5.2 s for 75 (less the survivor's own armour), walls x9, never climbs,
  1000 health, hardly flinches, nothing torn off. Its steps and blows are heard far (siege bangs pitched down). A mark over
  it ("Titan  n m") while it stands.
  - **Gotcha:** a PhysicalBone3D keeps no scale. Its hit boxes follow the drawn bones (positions right) but were a man's
    size, and killed it fell as a man-sized ragdoll. Its capsules are scaled 4x and it does not ragdoll: meta
    `no_ragdoll`, figure.go_limp plays `death_fwd` (slow, at its clip speed); its body is not cut up (survive `tear`).
- **Doctor Lucky** (night 9, and every ninth after: 18, 27...): lucky_body.gd with the hospital's fight left out; his own
  clips for the wave's (`LUCKY_MAP`), his four blows, 1.75 m reach, a blow every 1.3 s for 26, leaps from 3.2-15 m that
  land for 28, over lone walls at once, 5 m/s. 1600 health, +25 % per extra survivor. A mark over him.
- Titan and Lucky: a banner when they come (Titan / Doctor Lucky), a groan when they fall, 5 / 4 sure loot drops and a
  piece of gear for whoever kills them. Armored: 2 sure drops.
- figure.gd: `reach`, `attack_gap`, `anim_rate` (were 1.32, 3.3, 1).

## 3. Big improvement 1: defences that fight (defences.gd, build.gd)

Two new build pieces, made at the Materializer and placed in build mode like the rest (cells; level 0 or on a floor):
- **Sentry gun** (wood 4, scrap 6, gunpowder 2 -> 1; 320 health): a G3 (bulwark_g3) on a swivel over a tripod on a
  strapped plank crate. Every 0.25 s it picks the nearest infected it can see within 34 m (keeps its target while it
  can), turns to it, fires every ~0.2 s at its chest (a head now and then, the legs): 26 a round, one round from the
  Ammo Chest a shot (an empty chest: a silent gun). Its kills are its builder's. The infected tear at a sentry within a
  step of them when their survivor is not within 3 m (`_defence_in_way`). Every game sees it turn and fire (muzzle
  flash, light on PC, the shot heard: `sv_sentry_shot`).
- **Spike trap** (wood 4, scrap 1 -> 2; 240 health): stakes through a frame lying flat, nothing solid. Every 0.55 s each
  infected on it is cut in a shin for 14 and stumbles (not the Titan); each cut wears it 9 (the Titan 36).
- Debug: +5 sentry / spikes buttons; Stats lines (guns, rounds fired, cuts).

## 4. Big improvement 2: supply drops (supply.gd)

- At 30 % of nights 1-2, at 22 % and 60 % of nights 3-7, at 18 / 48 / 78 % from night 8: a crate (Poly Haven's wooden
  crate) under an olive parachute comes down over 15 s from 90 m, 30-62 m from the cabin, a red flare burning on it and
  red smoke rising (no light of its own on phones). Banner "Supply drop", a marker with its distance until it is opened.
- E next to it (2.3 m): a rare weapon (rarity 2+, not a pistol) with four magazines for whoever opened it (squad AI: a
  piece of gear), up to 300 rounds into the Ammo Chest, an HP kit for everyone living with room, six piles of materials
  round it. Everyone is told what was in it. The opened crate stays 40 s.
- Every game draws it from the host's state (`pack` / `apply`, the host's clock: `host_time`).

## 5. The mess

- Every game, every 0.5 s: past 150 blood marks, 200 spots, 14 torn-off parts, 30 gibs (phones 70 / 90 / 8 / 16) the
  oldest go, 16 at most a call (blood.gd `trim`). Bodies: cap 24 (phones 14), 160 s, as 0.85.
- Items on the ground past 24: the oldest past that get 60 s (blink their last 10 s), then gone (`_items_tick`).
- After each wave (dawn to daylight): every body taken away, three a tick (every game), and every game sweeps its blood,
  40 a frame.

## 6. Checks and numbers

- tests/survive_waves.gd (suite row `survive_waves`): 42 of 42. Plans by night (town only on 1, mix on 3, jumpers on 4,
  8 armored on 6 and 11 on 12 with five, Lucky on 9, a Titan on 10 and two on 20, batches growing with the night and the
  squad); a sped-up night 4: 54 made in 90 s from all 8 bearings, never past the cap, still coming after 60 s, none left
  at dawn; the Titan (1000, sent as a Titan, head at 6.3 m, its hit boxes up there, its blow, 22 rifle rounds to the
  chest); the armored (500, a head shot keeps 40 of 100, the head stays on); a jumper and Doctor Lucky leap; a sentry
  fires on its own (14 rounds, from the chest, 4 kills for its builder); a spike trap cuts and wears; a supply drop is
  opened (chest +300, a kit each); items get their minute and go; blood trimmed and swept.
- tests/survive_net.gd extended: the host spawns a Titan, Doctor Lucky, two armored, places a sentry and lets a drop
  go; every peer sees the Titan drawn at 4x, Lucky, the armored in their gear, the sentry gun, the drop. Host 13 of 13,
  peers 11 of 11 (work/v86/net1).
- Probes: tests/_survive_titan_probe.gd (the Titan up close, its hit boxes off its line, its fall),
  tests/_survive_defence_probe.gd (sentry, spikes, crate by day). Pictures in work/v86/titan, defence, waves3.
- tests/survive_perf.gd (night 6, the boss wave, 34 on their feet, 87 pieces, rendered, uncapped, 60 s; Ryzen 7 5700X,
  RTX 4060):

| Run | median fps | 1% low | p99 ms | worst ms | > 25 ms | > 33 ms |
|---|---|---|---|---|---|---|
| PC, first build of 0.86 | 79 | 36 | 28 | 124 | 81 | 22 |
| PC, after (spawns a figure a tick, armored without boots) | 72 | 43 | 23.5 | 35 | 25 | 3 |
| Phone mode, 22 on their feet, first | 68 | 25 | 40 | 284 | 337 | 96 |
| Phone mode, after (no flare light, gear and crate warmed) | 86 | 54 | 18.6 | 35 | 7 | 1 |

  What the long frames were: the armored made inside the tick with their boots (14-22 ms: the boot trims the body mesh);
  three figures a tick from mission.later (3-4 ms); on phones the falling flare's light reaching the canopy (50 ms frames
  for 1.3 s) and first draws of the gear and the crate (145-153 ms). The rest of the host tick is the infected's own
  movement at 34 on their feet (8-10 ms): AI, physics and hit boxes are off limits (AGENTS.md), so PC stays under 144
  fps on a full boss wave, as 0.85 did at 40.
- Mission suite (`python -I tools/run_mission_suite.py`, logs work/v86/suite): 47 of 49, every Survive row passing
  (survive_play, survive_siege, survive_ladder, survive_waves). grab_live (one edge in the town) and coop_rewind (a
  script error in the story's `_prune_one` on a freed figure) failed once and passed run again (work/v86/suite_re).

## 7. On-screen text added (all new strings)

Banners: Boss Wave, Titan, Doctor Lucky, Supply drop. Markers: Titan, Doctor Lucky, Supply drop (with n m). Pieces and
recipes: Sentry gun, Spike trap. Prompt: E  •  Open the supply drop. Notice: "Supply drop: <weapon>, +n rounds in the
Ammo Chest, an HP kit each". Lessons: "A sentry gun fires on its own at what it can see, a round a shot from the Ammo
Chest." / "A spike trap cuts and trips whatever walks over it, and wears down as it does." / "A supply drop: get to it
and open it (E) for a rare weapon, rounds for the Ammo Chest and an HP kit each." Debug page: +5 sentry, +5 spikes,
Wave 6 (boss), Wave 9, Wave 10, The wave's own, Titan, Doctor Lucky, 3 Armored, 3 Jumpers, Supply drop; Stats lines.

## 8. Open, and what was decided without the owner

- "Level" is the night. Squad AI count as players for the per-player numbers.
- Doctor Lucky recurs every ninth night (the brief named night 9 only); the Titan count is night / 10 as asked.
- Titan health is a flat 1000 (not scaled by players); Lucky's is scaled (+25 % per extra survivor).
- The Titan is a maintenance man scaled up, not a new model; the club is built in code. A downloaded, purpose-made giant
  would read better.
- Squad AI do not build sentries or spike traps.
- coop_rewind's one-off script error (mission.gd `_prune_one` given a freed figure) is in the story mission, not looked into.
- Nothing committed; not published (builds below are local).

## 9. Builds

builds/windows/Interior.exe + Interior.pck and Sleep-0.86.0-windows.zip (tools/export_windows.py; the EXE starts a
Survive game: work/v86/exe/coop_jump_survive.png), builds/android/Interior.apk (0.86.0, code 86, `--export-debug`).
Release notes tools/release/notes/0.86.0.md.
