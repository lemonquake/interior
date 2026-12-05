# 0.93 handoff: scopes you can see through, five new specials, floodlights that face the yard

Owner (2026-12-03): "can you tone down the filters in the game? It really annoys me when using a Sniper with a scope
at daytime in Survive the Night and I can't even see a thing because of the bloom and the overly used filters! ...
give him an extended view distance when using a scope especially scopes that extend to 6 to 16x. Create 5 new Special
Zombies to mix in with the normal ones -> a zombie with an Iron Helmet that can't be headshot, a zombie that climbs
walls and vaults just to get to the players and are 2x faster than normal, and do more. then republish everything".
Mid-way: "the AI are stupidly building floodlights in front of walls" (night-6 screenshot, lamps just inside the
ring lighting the wall's face). Work and logs: work/v93/ (scope: scope_before/, scope_final/, scope_sheet_final.jpg;
hunters: hunters_final/, hunters_*.log; lamps: lamp/; perf: sv_on*, sv_off, sv_phone*, sv_mix_prof; suite: suite/).

Nothing was cut: physics, ragdolls, gore, AI tick rates as they were.

## 1. What changed

### Filters and scopes (bodycam.gd, bodycam_lens.gdshader, scope.gdshader, survive.gd, pvp.gd, forest.gd, atmosphere.gd)

- The bodycam lens a little weaker everywhere: vignette .42 -> .34, colour fringe .012 -> .009, grey (desaturate)
  .16 -> .11, grain .05 -> .042.
- Survive and PvP light (`_light`): glow .16 by day / .3 by night (was higher), no bloom by day (0 / .012), haze
  .0024 by day / .02 by night. `bodycam.scene_light` turns the camera's low-light gain off in daylight: it had been on
  all day out in the forest and was what turned a scope's picture white.
- Through a scope (`survive._scope_view`, every frame, PvP too): the camera's far end goes out with the power
  (220 m + 40 m a step of zoom, at most SCOPE_FAR 420 m, phones 280 m), haze thinned by power (SCOPE_FOG .45: about a
  tenth at 16x), glow down, the bodycam's lens effects dropped for the scope's own glass, the unease filter off, and
  the forest built and drawn out along the line the scope looks down (`forest.look`).
- After dark a scope gathers light (`scope_gather` (1.7, .45): ambient and exposure lifted by the dark share only, so
  nothing changes by day).

### Five new specials (new scripts/coop/survive/hunters.gd, variants 7-11; survive.gd, specials.gd)

Every peer dresses them from the kind alone (`dress`); what they do is the host's. Mixed in by `variant_for` from
night 2 (Iron Helmet 5%, Climber 3.8%), night 3 (Charger 2.1%, Burrower 2.6%, Breaker 2.6% once a sentry,
floodlight or spike trap stands), rising a little each night (caps 9%, 7%, 4%, 4.5%, 4.5%).

- Iron Helmet (7): a welded iron pot over the head with a slit. A round to the head rings off it (sparks, a clang)
  and does nothing more; 150 HP, the body has to be shot.
- Climber (8): a lineman with headlamp (a small lit lens), rope coil and harness; twice the speed of the rest. At a
  wall it climbs the face (2.7 m/s), goes over the top and drops down the far side, any height, any material; onto
  platforms after a survivor the same way; low cover vaulted in half the time.
- Charger (9): a heavy (maintenance-man model, 1.12x scale) with scrap pauldrons. Roars for a second, then charges at
  8.5 m/s for up to 2.6 s at a survivor it can see 6.5-26 m off: whoever it reaches takes 32 and is thrown; a wall in
  the way takes 280 and the Charger goes down for a moment.
- Burrower (10): caked in mud. At a wall it goes under (nothing can hit it there, dust over the spot) and comes up
  inside a few steps from a survivor, never inside the cabin (`_kept_out`). No spot found: it tries again in 3 s, three
  times, then goes at the wall like the rest for 12 s. Stays above ground at dawn. On phones its mud is a tinted copy
  of its own materials (one shared copy a material) rather than a see-through second pass over the body.
- Breaker (11): a hard hat and a steel pipe. Goes for sentry guns, floodlights and spike traps within 70 m first (8x
  the blow), walls 2.5x.
- The parts each kind wears are merged into one mesh a kind (`_merge`: a surface per material) to keep draw calls down
  (810 -> 728 draws at the 40-up siege).
- Debug menu (Survive page): "3 Iron Helmets", "3 Climbers", "2 Chargers", "3 Burrowers", "3 Breakers"; console
  `sv:iron|climber|charger|burrower|breaker <n> [far]`.

### Floodlights never shine into a wall (build.gd `lamp_facing`, survive.gd `try_place`)

- The squad AI never builds floodlights (only players do, through the build menu; the AI's jobs have none). The lamps
  in the owner's screenshot were placed facing the wall they stood against, which nothing stopped.
- Now every placement (player, preview, PvP bots) goes through `lamp_facing`: the lamp's throw is measured with two
  rays along its beam (flat and dipped) against what is built. If the asked aim has 12 m or more of room it is kept
  (so a lamp over a single-height wall still looks out over it); otherwise it turns to the side with the longest
  throw. The build preview shows the turn before placing (`slot_for` with `auto`).

## 2. Numbers (this PC: Ryzen 7 5700X, RTX 4060; it swings up to 2x run to run)

Scopes, Survive by day, the same spot (tests/survive_scope_views.gd; mean luma of the scope's picture, far end):

| Zoom | Before (0.92) | After (0.93) |
|---|---|---|
| 5x | luma .75, far 220 m | luma .26, far 380 m |
| 10x | luma .74, far 220 m | luma .23, far 420 m |
| 16x | luma .75, far 220 m | luma .20, far 420 m, haze ~1/10 |
| 10x by night | | luma .108 with the light gathering, .091 without |

Survive siege, night 6, 40 up, the 0.87 base (`survive_perf --mix --secs=60`):

| Run | Median fps | 1% low | Worst frame | Frames over 25 ms | Draws | Before (0.92) |
|---|---|---|---|---|---|---|
| PC, High 1080p, hunters mixed in | **71.4** | **41.5** | 42.8 ms | 31 | 728 | 68.6 / 40.4 / 41.4 ms / 41 |
| PC, same, `--no-hunters` | 71.0 | 35.9 | 74.3 ms | 64 | | |
| Phone mode (Compatibility, 1600x720, Low), hunters mixed in | **63.0** | **35.1** | **38.7** ms | 104 | 477 | 72.4 / 63.4 / 65.5, worst 757 / 108 / 39.9 ms |
| Phone mode, `--no-hunters` | 59.1 | 31.9 | 107.7 ms | 199 | 509 | |

The host's infected tick 3.68 ms (0.92: 3.58). Before merging their parts and the phone mud tint the phone runs were
59-61 median with 113-146 ms worst frames; after, the hunters cost nothing measurable against the same build without
them. As in 0.92 neither mode reaches the NOW targets at a 40-up siege; nothing here made it worse.

## 3. What is left

- The names (Iron Helmet, Climber ...) are not shown in game: the owner gave no words for an introduction card.
- The Climber's climb is the crawl pose turned up the wall, not a made climbing animation.
- Scope renders differ run to run: the forest reseeds every start (A/B inside one run with `sv.scope_gather`).
- 4 "Parameter material is null" at Survive start date from 0.92.

## 4. Checks

- Mission suite (`python -I tools/run_mission_suite.py`): the full suite mid-way 19/20 (survive_hunters' floodlight step, fixed); after the last changes the Survive and PvP rows 6/7, then 7/7: survive_extras' barrage check raced the four infected running at the player out from under the shells (no 0.93 change to their pace); the test now holds them where they stand (0 of 4 left, twice).
- New tests/survive_hunters.gd: 42 checks, 0 failed (each of the five, the mix, nights, net dressing).
- New tests/survive_lamp_facing.gd: 8 checks, 0 failed (kept over a single wall, turned from a two-high wall 4 of 4,
  throw 16 m, the preview turns too).
- tests/survive_net.gd: host 22/0, peers 1-3 26/0 each (every peer sees all five dressed: helmet, lamp, gear, dig,
  pipe).
- tests/aim_alignment.gd 11/0, tests/gun_integration.gd 41/0.

## 5. Screenshots sent

| File | What |
|---|---|
| work/v93/scope_before_after.jpg | the scope by day before and after |
| work/v93/scope_sheet_final.jpg | 5x / 10x / 16x by day, 10x by night with and without light gathering |
| work/v93/hunters_final/hunters_lineup.jpg | the five side by side |
| work/v93/hunters_final/hunters_iron.jpg | Iron Helmet close |
| work/v93/hunters_final/hunters_climber_wall.jpg | a Climber on a wall's face |
| work/v93/hunters_final/hunters_charger_run.jpg | a Charger mid-charge |
| work/v93/hunters_final/hunters_burrower_up.jpg | a Burrower come up inside the ring |
| work/v93/hunters_final/hunters_lineup_night.jpg | the five by night (Climber's lamp lit) |
| work/v93/lamp/lamp_facing_night.jpg | lamps by two-high walls turned to light the yard |

## 6. On-screen text added in 0.93

- Debug menu buttons: "3 Iron Helmets", "3 Climbers", "2 Chargers", "3 Burrowers", "3 Breakers".
- Debug help line, added: "iron / climber / charger / burrower / breaker <n> [far]".
- Nothing in the game itself.

## 7. Builds and publishing

- builds/windows/Interior.exe + Interior.pck replaced (`python -I tools/export_windows.py`, log work/v93/
  export_windows.out; its EXE start-up report: exit 0, menu frame at 28.8 s), Sleep-0.93.0-windows.zip 1843 MB.
- builds/android/Interior.apk (`--export-debug "Android"`), 947 MB, versionCode 93 / 0.93.0.
- Published (tools/release/publish.py, logs work/v93/publish_*.log): stage with tools/release/notes/0.93.0.md, upload
  (16 new chunks, 0.03 GB), activate (0.93.0 live for every launcher), apk (sha256 0f23951b...), site (103 files).
  Checked on the server: release.json's manifest says 0.93.0 with the 11 notes, Interior.apk.json says 0.93.0.
- Test change: tests/survive_extras.gd holds the barrage's four infected in place (see Checks). Nothing committed.
