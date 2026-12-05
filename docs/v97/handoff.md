# 0.96 handoff: loot that falls, Flyer swarms and knockback, the Boss Flyer

Owner (2026-12-04): "If the Flyers die or any jumpers or any kind of zombie, make sure the items they drop REALLY ACTUALL
DROP ON THE GROUND. Also, if Flyers spawn, they come in swarms like they are many than usual. Their swoop attack also
pushes their target back like a knockback. Create a Boss Flyer that is 2x bigger and is more agile and tries to dodge
bullets, they have 250 HP, they screech and signal a warning when they do their special Super Swoop attack that deals
70 HP in a line, and will spawn in every 5th wave onward. republish the game."
"Every 5th wave onward" is read as nights 5, 10, 15 ...: one Boss Flyer on night 5, two on night 10, three from 15.
Work and logs: work/v96/ (stalkers/, stalkers_old/, suite/, perf/).

Nothing was cut: physics, ragdolls, gore, AI tick rates as they were.

## 1. What changed

### Loot falls to the ground (survive.gd `_loot`, `rest_spot`, `pick_fall`, `_draw_falls`)

Before: a dead one's loot was put where its body was, so a Flyer shot 12 m up left its loot hanging 12 m up, and loot
from anything on a wall top, a tree or a roof stayed there.
Now every drop in Survive (every kind: Flyers, Jumpers, Lucky, the town's) is let go from the middle of the body
(`loot_from`: the position plus its `f_pivot`, .8 m for the walking ones) and `rest_spot` finds where it comes to rest:
straight down (mask 2) onto the first surface a survivor can stand on (`_rests_on`: the ground or anything less than
.9 m over it, a floor or stairs the squad built, the cabin's floors, terrace and steps), with room for it (`_room_at`, a
.25 m sphere). Off a wall's top, a sentry, a trunk, a boulder or a steep roof it is pushed out the way the surface
slopes (else out from where it was let go) a little further each try, up to 8 tries, then the terrain. Loot let go more
than 1.1 m over where it lands is drawn falling on every peer (`pick_fall` [from, host time], sent in the snapshot at
index 21; `_draw_falls` falls it at g with a spin, a dirt puff and a thud as it lands), and can't be walked over
until it lands (`_falling`). The host drops `pick_fall` entries after 5 s.
The cabin's roof terrace is at 4.0 m (`cabin.TER`): loot over it lands on it, which is right (survivors stand there).

### Flyers come in swarms; their swoop knocks you back (stalkers.gd)

- When the night's mix calls for a Flyer (`variant_for`, `_swarm_ok`), a swarm comes instead: `swarm_size()` =
  4 + night/2, 4 to 9, made a few ticks apart through survive's spawn queue (`swarm`, `_swarm_one`), each with its own
  turn in the drops (`f_order`: its first drop .75 s after the one before). The next swarm no sooner than
  max(45 - 2 x night, 22) s later, and never while more than one Flyer is up. At most `flyer_cap()` = 6 + night Flyers
  up at once (14, phones 9). The old cap of 2 + night/2 is gone.
- A Flyer's blow (`_fly_strike`) throws the survivor back 6.5 m/s along its flight and 2.4 m/s up (`F_PUSH`) through
  `knock()`: `session.knocked` (the player's own `throw_back`) for people, the body's velocity for squad AI. It pushes
  even when the hit itself is blocked by harmless.

### The Boss Flyer (stalkers.gd kind 15, `BOSS`)

- When: nights 5, 10, 15 ... (`B_FROM`, `B_EVERY`), min(night / 5, 3) of them, spread through the night
  (survive.gd `_plan_night` "boss_flyer" specials). A banner and a screech as each comes (hud cue `boss_flyer`).
- Body: a Flyer at twice the size (`_boss`: model x2, every hit box capsule x2 by hand since PhysicalBone3D ignores
  node scale, mass x4, `f_pivot` 2.5 m). No ragdoll (`no_ragdoll`: a ragdoll would shrink back to man size): shot
  down, it falls with gravity to where `rest_spot` says (`_boss_fall`, on every peer) and lands with a thud and dust.
  250 health, one of the wave's bosses (`sv_boss`, the boss tag and kill credit "bossflyer"), never pruned.
  Its voice and wings are pitched down; its blow 16 and a harder push (9, 3.2).
- Agile (`B_P`): cruise 11.5, dives at 23 m/s, turns faster, circles wider and higher than a Flyer.
- Dodges (`_dodge`): every round fired is reported to it (`session` `_shot_out`, `bot_shot`, `shots_report` ->
  `mission.shot_line` -> `stalkers.shot_line`); one passing within 3.2 m makes it throw itself aside (80%); a gun held
  on it (a survivor's aim within 1.9 m of it, from their yaw and pitch) past a reaction time of .18-.4 s does too (70%).
  The dodge is a hard sideways beat at 15 m/s for .38 s, away from trees, with a gap of 1.0-1.7 s before the next.
  Not in a Super Swoop or the last 9 m of a dive (it is committed).
- The Super Swoop (`_ss_begin`, `_ss_hits`, every 10-15 s when a survivor is in reach): it picks a line through the
  survivor (from 7 m short of them to 12 m past), checks it is clear (a built piece ends it with a crash; a tree ends
  it 1.5 m before; under 6 m it is not tried), then rears back and screeches for 1.7 s (`ss_wind`: the "Super Swoop"
  mark over it, dust and leaves lifting along the line on every peer, `_ss_lines`); then it drops to the line's start
  and skims it at 27 m/s, its middle 1.6 m over the ground, held onto the line. Everyone within 2.1 m of its path takes
  70 (once a swoop) and is thrown along it (12 m/s, 4.5 up). Armour softens the 70 like any other hit.
- Debug: `sv:bossflyer [n] [far]`, `sv:swarm [far]`; debug menu row "Flyer swarm", "Boss Flyer", "3 Shades",
  "2 Hurlers".
- Sounds: tools/stalker_sounds.py `boss` (boss_screech_1/2, boss_rush, boss_gust in assets/audio/stalkers/), made from
  recordings the game already has.

### Tests

- tests/survive_stalkers.gd new parts (rendered): `plan` (Boss Flyers by night: 0, 1, 0, 2, 3 on 4, 5, 6, 10, 15),
  `loot` (from 16 m, over a wall's top, over a tree, a Boss Flyer shot 14 m up: everything on the ground, drawn there,
  seen falling), `swarm` (night 4: a swarm of 6, no lone Flyer, their drops spread over ~10 s), `knock` (a Flyer's
  blow throws the survivor back), `boss` (2x hit boxes, 250, its name; dodges a gun held on it and a round past it; the
  Super Swoop's warning, the skim at 1.6 m, exactly 70 to an unarmoured survivor in its line, thrown along it; shot down
  7 m up, it lands on the ground). Night pictures are taken in a dusk light (`shot_light`) to be read.
  `_ground_near` for spawn spots (the forest is new each run; a spot on a trunk gave no ground and the old Hurler part
  could fail on it).
- tests/survive_stalkers_net.gd: a second game also checks the Boss Flyer there (drawn 2x, hit boxes 2x, its warning
  seen there, shot down by the host it lands on what is under it there, its loot seen falling and lying on a surface).

## 2. Numbers

Survive siege, night 10, the base built up (`tests/survive_perf.gd --mix --wave=10 --secs=60`, PC Forward+, High,
1920x1080; median fps / 1% low / worst frame). New `--flyers`: two Boss Flyers and a swarm of 9 put in as the window
starts, another swarm whenever fewer than four Flyers are up.

| Run | median | 1% low | worst | frames > 25 ms | on their feet |
|---|---|---|---|---|---|
| `--flyers` (12 Flyers + 2 Boss Flyers up) | 47.6 | 19.8 | 125.4 ms | 921 | 47 |
| `--no-stalkers` (none of them) | 63.0 | 29.2 | 49.6 ms | 311 | 41 |

The host tick is not where it goes (`--tick-profile`: "infected" 4.3 ms a tick with them, 4.9 without; a Flyer is
cheaper to run than a walker). The long frames are several ~9 ms physics ticks landing in one frame, and the extra
cost is on the drawing side (14 more skinned, animated figures with wings, up in the open sky where nothing hides
them). Not found yet: the script profile run (`--scripts`) was stopped when the owner asked to publish. The phone-mode
run was not done. This is well short of the NOW targets (144 fps, no frame over 25 ms) in this worst case; a normal
night has fewer up (one swarm of 4-9 at a time, Boss Flyers only on nights 5/10/15).

## 3. What is left

- **Performance with swarms up (first).** Find where the frame goes with a swarm in the sky (`--flyers --scripts`, then
  phone mode) and bring it back without cutting physics, gore or AI: likely the wing AnimationPlayers and skinning of
  far Flyers (animate far ones less often, as figure.gd does by screen size), their shadows, or the per-frame
  `_fly_look` of every one.

- The dodge reads a survivor's aim from the pose sent to the host (yaw and pitch), so on a laggy connection a
  joiner's aim is seen ~100 ms late. Rounds past it are reported at once.
- A dead Boss Flyer comes to rest where `rest_spot` puts a small thing; its big body can lie up against a wall or on
  the terrace steps. No ragdoll for it (by design: the ragdoll would be man-sized).

## 4. Checks

- tests/survive_stalkers.gd, every part (rendered): 62 checks, all pass, also under the suite's `--fixed-fps 60`.
- tests/survive_stalkers_net.gd: host 10 + joiner 17 checks pass (real time and `--fixed-fps 60`).
- `python -I tools/run_mission_suite.py`: 67/71 on the full run; the four that failed were rerun and pass:
  grab_live (story map ledge, 1/78, passes on rerun), survive_ladder_jump (passes on rerun), survive_hunters (a spawn
  spot on a trunk: fixed with `_ground_near`, the same flake as in 0.95's suite), survive_stalkers (fixed: see below).
  Not rerun as a whole after the last fixes.
- Bugs the checks found and fixed on the way: the dead Boss Flyer's straight ray landed on 4 m trunk-top colliders
  (now `rest_spot`); shot low (skimming, its feet under the ground, or over the cabin's terrace) it was left standing
  where it died, half buried or half inside the cabin (now it settles onto what is under its middle).
- Test-only fixes: the skim picture moved the player out of the line (taken after the hit now); the loot fall is timed
  by the clock, so under `--fixed-fps` the check waits for the clock; test player's armour stripped for the 70 check.

## 5. Screenshots sent

| File | What |
|---|---|
| work/v96/stalkers/stalkers_boss_lineup.jpg | the Boss Flyer beside a Flyer, by day |
| work/v96/stalkers/stalkers_boss_warning.jpg | rearing back for the Super Swoop (dusk light) |
| work/v96/stalkers/stalkers_boss_swoop.jpg | skimming its line, dust lifted along it |
| work/v96/stalkers/stalkers_boss_dead.jpg | shot down, on the ground with its loot round it |
| work/v96/stalkers/stalkers_swarm_sky.jpg | a swarm of Flyers |
| work/v96/stalkers/stalkers_loot_falling.jpg | loot from a kill 16 m up falling |

## 6. On-screen text added in 0.96

docs/v97/strings.md.

## 7. Builds and publishing

2026-12-05 00:25: builds/windows/Interior.exe + Interior.pck rebuilt (export_windows.py; boots to the menu in ~30 s),
builds/windows/Sleep-0.96.0-windows.zip; builds/android/Interior.apk (0.96.0, code 96, `--export-debug "Android"`),
949 MB. 0.96.0 staged (notes tools/release/notes/0.96.0.md), uploaded (17 new chunks), activated; APK published to
/downloads/Interior.apk. Website not changed.
