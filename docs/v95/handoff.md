# 0.94 handoff: coins as you play, 161 achievements, drop-in, smoother netcode, the Profile everywhere

Owner (2026-12-04): "Give me 10 HUGE SIGNIFICANT IMPROVEMENTS to the overall multiplayer experience ... Turn on the
Coin rewards system - every zombie kill, every Level up, every Achievement unlock (create at least 100
Achievements), every PVP kill ... in real time rewards ... the game is degrading and getting worse FPS ... What's the
use of the Profile button at the upper-right if it's not even clickable??? ENABLE IT!! then republish the game."
Then: "allow the players to customize their players while even inside lobbies and allow them to access their
profile and the Sleepy store and in real time show the changes", and on the plan: "Go, one release".
Work and logs: work/v94/ (perf/ every measured run, shots/ the renders).

Nothing was cut: physics, ragdolls, gore, AI tick rates as they were.

## 1. What changed

### The Profile, the Store and your look in every lobby (interior.gd, lobby_ui.gd, profile_ui.gd, session.gd)

- The Profile card at the top right opens everywhere: the home card, the Multiplayer screen, and inside a room (as a
  panel over the room; the room stays open). The room has CUSTOMIZE and SLEEPY STORE buttons.
- A changed look (outfit, hair, head, face, frame, banner, picture, a bought item put on, a title, a level reached)
  goes to the room at once: `_account_changed` compares with the look last sent (`_pushed_look`), not the one a moment
  before (a change made on the Profile page had already reached the account and was never sent).
- tests/profile_access.gd.

### 1-2. Coins as they are earned; 161 achievements (rewards.gd autoload, reward_toasts.gd, coin_rewards_ui.gd, server)

- `Rewards` (scripts/account/rewards.gd, autoload after Account) opens a game on the server (`/play/start`), sends
  what this player earned every 2.5 s (`/earn`; boss, chapter, night, round at once) and closes it at the end.
  The host credits each player (`session.credit`, `credit_kill`, `credit_all`); the squad AI earn nothing.
- What pays, and what each achievement, contract and award is, lives in one file: tools/progress/build_progress.py
  writes game/assets/progress/progress.json, read by the game and the server. Events: kill 1 coin, headshot +1,
  special 5, boss 50, PvP kill 10 (+5 headshot), revive 5, heal 2, night 20 x the night, chapter 50, round won,
  level 100; achievements 25-500 by tier. The server pays only inside a game it opened, caps each event per minute,
  and the debug menu stops a game's rewards (`rewards_off`, a REWARDS OFF card).
- 161 achievements in 8 groups (Infected 21, Specials 33, Story Missions 12, Survive the Night 22, PvP 16, Squad 9,
  Weapons 15, Career 33); 57 of them (gold and platinum) give a title.
- The corner shows coins and unlocks as they land. The Coin Rewards screen lists a game line by line: at the end of a
  game, after leaving one (back at the menu), and at the side when the next one starts (the game before).

### 3-7. Contracts, the level road, titles, leaderboards, awards

- Contracts: three daily and three weekly from 17 and 10 (`daily`, `weekly`), one free change a day (`/contracts/reroll`).
- Level road: every level pays 100 coins; 26 levels from 5 to 100 also give a Store item. First win of the day +75
  coins; a party adds 10%.
- Titles: chosen in the Profile (`/title`), sent with the look, checked on every peer (`Rewards.title_ok`); shown
  under the name in the Profile, on squad room plates and lobby rows, over the head in game (a second line of the
  tag) and under the name on every board (`session.name_block`).
- Leaderboards (`/leaderboard`): Infected kills, Headshots, Player kills, Best night, Wins, Level; this week or all
  time; everyone or friends.
- Awards at the end (`session.accolades`, `_debrief`): MVP, Most kills, Most headshots, Most revives, Most built, Most
  damage, Longest streak, ties shared, each 25 coins and 50 XP.

### 8. Drop-in and rejoin (session.gd `dropin_open`, `_drop_in`, `rejoin`; lobby_ui.gd)

- Survive the Night and PvP take players while they go on (`DROPIN_KINDS`): the host keeps taking connections, the
  listing says `dropin`, a joiner takes an AI's place (in PvP on the side with fewer players) or a free one beside
  the host, and their game begins with the squad as it is (snapshots, what is built).
- A dropped connection (not the host closing the game: `host_closing`) offers Rejoin on the results: the world is
  rebuilt by a reload and joined again by the same code, listing or address.
- PvP: when a player's connection goes mid-game an AI takes their place on their side, with their kit, where they
  stood and their health (out until the next round if they were down) (pvp.gd `stand_in`, from session `_lost_peer`),
  so no side plays short; whoever drops in next takes an AI's place again. Survive leaves the place free.
- Fixed on the way: an AI added without a side (debug menu, Quick Play top-up, tests) was counted on the lighter side
  and then swapped back, so partly filled PvP games went 4 v 2; full fills were saved only by the side cap
  (session `add_bot`). The boards' column heads are right-aligned over their numbers now.
- Not built from the plan: drop-in to the Story (its chapters, seals and escorts cannot be rebuilt half way; it stays
  shut once begun), and holding a dropped player's own place and kit for 2 minutes (they come back in an AI's place).
- tests/dropin.gd (two games).

### 9. Smoother netcode (net_clock.gd, figure.gd, session.gd, pvp.gd)

- Every snapshot carries the host's physics frame; `NetClock` keeps the offset (the quickest packet sets it, slow ones
  only nudge it). Squad and infected figures are drawn 0.1 s behind the newest word, between the two samples either
  side (`figure._samples`, `_sample_at`; at most 0.15 s of carrying on past the newest). Every word is a sample,
  standing still too, so a stop is drawn as a stop. The host stamps each player's pose as it comes in (`_pose_at`).
- PvP hits: the host keeps where every fighter stood over the last second (`pvp._trail`, every 33 ms) and lets a hit
  through within 3.5 m of where its target is or was (was 5 m of where it is now): a fair shot over a slow link counts.
  (At most 31 places each, whatever the frames do, so the check stays small.)
- Ping: the host reads each player's round trip every 2 s (5 ms steps) into the squad; the chapter board, the Survive
  board and the PvP board have a Ping column (the host 0, the AI blank).

### 10. Watching a teammate when down (new scripts/coop/watch.gd)

- Down in the Story or Survive the Night: left or right click puts the eye at a standing teammate's shoulder and
  changes who; moving brings it home; up again, or nobody standing, it ends. Nothing is sent. Phones: not yet (no
  button for it). PvP's dead spectate (0.88) as it was.
- The faint centre mark shown while the gun is away is hidden while watching (it is this player's own) and back after.

### FPS (project.godot, interior.gd)

- Forward+ depth prepass off (`rendering/driver/depth_prepass/enable=false`).
- The Multiplayer screen and the Profile don't draw the town behind them (`disable_3d`; their own 3D, the squad room
  and the turntable, are SubViewports and go on).
- Phones: menus at 60 (were 30); in game, the screen's own rate from 60 up to 120 (90 and 120 Hz screens were held at 60).
- Survive siege, measured: CPU bound. The physics step is 11-14 ms with 40 infected up; the host's infected tick is
  4.4 ms of it, their movement (`move_and_slide`, 44 us each) most of that; the floodlight lure is lured infected
  chasing. A separate render thread (`--render-thread separate`) gave no median gain. Nothing more without changing
  how the infected move, which stays as it is.

### Tests and tools

- A bare `Rewards.` in gun.gd and grenade.gd broke every test started with `--script` that types `InteriorPlayer`
  (perf runs, walks): such a test compiles its class chain before the autoloads exist, so gun.gd failed to compile
  and the gun was dead for the whole run. Both now find it by path (`get_node_or_null(^"/root/Rewards")`). The game
  itself was never affected (autoloads come first there).
- tests/survive_perf.gd: `--scripts` (script_profile over the window), `--spikes` (spike_trace, 25 ms).
- New: tests/live_rewards.gd, progress_views.gd, profile_access.gd, dropin.gd, squad_extras.gd (survive / pvp /
  mission); match_report.gd updated (kills are paid live, not from the end). The suite starts its own local accounts
  server for the rows that need one (`ACCOUNT_ROWS`).

## 2. Numbers

This PC (Ryzen 7 5700X, RTX 4060), uncapped, `work/v94/perf_batch.sh`: before = `work/v94/perf/base` (0.93's
code at the start of this work), after = `work/v94/perf/final`. Runs here swing up to 2x run to run; read single
rows with that in mind. Median fps / 1% low / worst frame.

Menus (tests/menu_perf.gd):

| Screen | PC before | PC after | Phone mode before | Phone mode after |
|---|---|---|---|---|
| Home | 228 / 182 / 9.7 ms | 196 / 137 / 8.6 ms | 121 / 86 | 171 / 129 |
| Multiplayer (rooms list) | 220 / 168 / 10.1 ms | **1091** / 477 / 7.8 ms | 30 (held) | **60** / 58 |
| A room with 4 AI | 189 / 138 / 12.3 ms | **544** / 212 / 9.7 ms | 30 | **60** / 50 |
| Profile over the room | 188 / 153 | **615** / 220 | 30 | **60** / 59 |
| Store over the room | 189 / 151 | **626** / 253 | 30 | **60** / 58 |
| Profile, Customize | 189 / 145 | **755** / 325 | 30 | **60** / 56 |

PvP 12v12, the walk's legs (tests/pvp_perf.gd):

| Leg | Low before | Low after | High before | High after | Phone mode before | Phone mode after |
|---|---|---|---|---|---|---|
| Preparation | 150 / 75 | 167 / 70 | 149 / 74 | 179 / 69 | 97 / 63 | 127 / 63 |
| Own base | 188 / 78 | 193 / 86 | 177 / 79 | 187 / 59 | 95 / 40 | **177 / 75** |
| Down the middle | 111 / 72 | **155** / 77 | 111 / 69 | 115 / 58 | 95 / 67 | 130 / 66 |
| At the convoy | 137 / 78 | 152 / 69 | 122 / 67 | 163 / 82 | 92 / 59 | 125 / 69 |
| To the flank | 172 / 80 | 188 / 85 | 166 / 80 | 149 / 66 | 109 / 59 | 165 / 74 |
| Over the ridge | 139 / 70 | 167 / 86 | 140 / 83 | 130 / 61 | 94 / 59 | 139 / 71 |
| Their base | 144 / 79 | 172 / 88 | 152 / 86 | 145 / 72 | 99 / 58 | 125 / 68 |

Story co-op, High 1080p (tests/coop_perf_sweep.gd):

| Place | Before | After |
|---|---|---|
| Courtyard | 93 / 65 | 103 / 73 |
| Mart | 118 / 71 | 127 / 68 |
| Siege | 121 / 72 | 139 / 73 |
| Backstreets | 129 / 84 | 138 / 77 |
| School | 123 / 86 | 138 / 86 |
| School 3rd floor | 85 / 40, 28.6 ms | 88 / 49, 23.7 ms |
| Outer Street | 104 / 62 | 129 / 63 |
| Outer plaza | 97 / 57 | 107 / 59 |
| Hospital | 196 / 101 | 186 / 88 |
| Lab | 148 / 64 | 121 / 58, 35.5 ms |
| Rip Room 3 | 343 / 166 | 301 / 137 |
| Rip Room top | 359 / 148 | 347 / 139 |

Survive the Night, night 6, 40 up (tests/survive_perf.gd --mix): PC 63.4 / 35.5 / 48.8 ms before, 63.6 / 28.8 /
53.0 ms after (other runs today 69.5-85.0 median); phone mode 55.9 / 27.8 / **111.9 ms** before, 60.4 / 27.8 /
**60.4 ms** after. The physics step is 11-14 ms of every frame here (section 1, FPS).

## 3. What is left

- Story drop-in and the 2-minute held place (see 8).
- Watching a teammate on phones.
- The NOW targets (PC median 144+, no frame over 25 ms) are met by the menus, PvP Low on most legs and the hospital
  and Rip Room; not by Story chapter one to Outer Street (88-139), PvP High in the middle, or the Survive siege
  (CPU bound in the infected's movement). Phone mode: menus at their 60 cap, PvP 125-177, Survive 60 with 1% lows of 28.
- Every achievement, contract and award name is a plain description: rename freely in tools/progress/build_progress.py
  (docs/v95/strings.md lists them all).

## 4. Checks

- Mission suite (`python -I tools/run_mission_suite.py`, log work/v94/suite_final.log): 59 of 63 on the full run. The
  four that failed were fixed and their rows run again, with the PvP and lobby rows after the side fix: dropin,
  dropin_pvp, squad_extras (survive / pvp / mission), lobby_views and pvp_play, 7 of 7.
  - squad_extras: `show_board` returned a CanvasLayer typed as a Control (parse error, the test only).
  - squad_extras pvp: under `--fixed-fps` uncapped the hit trail grew to 225 places; it is capped at 31 now.
  - dropin_pvp: a player who dropped left their side short (no AI took the place); `stand_in` now.
  - squad_extras survive (once, run beside another test): an AI patched the downed host up mid-check. The test takes
    the AI's kits away for it; the survive check ran clean 5 times after.
- Accounts server: server/accounts/test_accounts.py, 96 checks.
- Rendered: squad_extras survive / pvp / mission with pictures (11-14 below).

## 5. Screenshots sent

| File | What |
|---|---|
| work/v94/shots/01_contracts.jpg | Contracts and the level road |
| work/v94/shots/02_contracts_road.jpg | the level road further down |
| work/v94/shots/03_achievements.jpg | Achievements, all |
| work/v94/shots/04_achievements_specials.jpg | Achievements, Specials |
| work/v94/shots/05_title_picker.jpg | choosing a title |
| work/v94/shots/06_board_week.jpg | Leaderboards, this week |
| work/v94/shots/07_board_headshots_all.jpg | Headshots, all time |
| work/v94/shots/08_corner.jpg | coins and an achievement in the corner |
| work/v94/shots/09_coin_rewards_end.jpg | the Coin Rewards screen at a game's end |
| work/v94/shots/10_coin_rewards_start.jpg | the last game's rewards at the side as the next starts |
| work/v94/shots/11_down_watching.jpg | down, watching a teammate (the centre mark hidden) |
| work/v94/shots/12_survive_board_ping_title.jpg | the Survive board: Ping and a worn title |
| work/v94/shots/13_pvp_board_ping.jpg | the PvP board with Ping, 3 v 3 |
| work/v94/shots/14_results_debrief.jpg | the awards over a game's results |

## 6. On-screen text added in 0.94

All of it, with every achievement, contract, award and board name: docs/v95/strings.md.

## 7. Builds and publishing

- builds/windows/Interior.exe replaced (`python -I tools/export_windows.py`; it boots to the menu in the start-up report)
  and zipped as builds/windows/Sleep-0.94.0-windows.zip.
- builds/android/Interior.apk (`--export-debug "Android"`, signed and verified).
- Accounts server deployed (0.94.0, 161 achievements; only sleep-accounts restarted, the relay and mosquitto left
  running). The live database was copied first: /var/lib/sleep-accounts/backups/before-0.94-20261203T181117Z.db
  (accounts, owned and friends counts match the live one after). The service now passes `--progress`.
- Published with tools/release/publish.py: stage (notes tools/release/notes/0.94.0.md), upload (17 new chunks,
  0.03 GB), activate (release.json says 0.94.0, 13 notes), apk (947 MB, same size as the local build), site (103 files;
  the Profiles list and Quick Play line mention coins as you play, achievements, contracts, boards and drop-in).
