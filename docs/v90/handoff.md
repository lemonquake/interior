# 0.89 handoff: accounts, the Profile page, the Sleepy Store, the 3D squad room, 12 v 12

Owner (2026-12-02): "Implement all" (the five multiplayer improvements: rejoin / drop-in / resume; party, invites, room
codes, Quick Play, host tools; proximity voice and a ping wheel; netcode: interpolation, lag compensation, a ping
readout; a 3D squad room, a cinematic debrief, one career), then 24 players (12 v 12), a login (password of 6 characters
or more and nothing else), a database (profile picture, stats, name, settings), a Profile page with the player's own
survivor turning in 3D, the outfit and hair choosers moved out of the room into the Profile page, the "SLEEPY STORE"
(premium outfits and cosmetics), "TRIPLE A", and an ultra premium 3D squad room. Then (second session): "continue the
work. there are plenty of broken stuff. then publish". Work, logs and renders: work/v89/.

## 1. Accounts (scripts/account/, server/accounts/)

- server/accounts/sleep_accounts.py: Python standard library only (ThreadingHTTPServer, SQLite WAL, scrypt n=2^14).
  Accounts, sessions (tokens), profiles (name, look, settings, picture, level, xp, coins), stats (totals, by mode, bests),
  owned items, matches (one per account and run, 409 for a second), friends and requests, parties, rooms (codes, privacy
  public / friends / invite, the lobby listing, Quick Play), presence, live events by long poll. Pictures stored as PNG.
  Tests: `python -I server/accounts/test_accounts.py` (63 of 63). A match under 45 s earns nothing; a quit earns a third.
- scripts/account/account.gd (autoload `Account`): sign in / create / sign out / keep me signed in / play offline (guest),
  the look and settings sent to the server, pictures cached, store buy / wear, friends, party, rooms, `report_match`,
  `met`, the old offline career imported once to the first account. `live_event` for toasts and the party.
- login_ui.gd (before the home menu), home_card.gd (top right of the home menu), profile_ui.gd (Overview, Customize,
  Sleepy Store, Account), stage.gd (SleepStage: the turntable and the store pictures), cosmetics.gd (headwear and face
  pieces on a survivor), ui_kit.gd (shared pieces), toasts.gd (invite / friend cards, top right, 14 s, three at most).
- The store: game/assets/store/catalog.json, 98 items (30 outfits, 18 hair, 15 headwear, 6 face, 14 hair colours,
  8 banners, 7 frames). 12 new outfit models, 16 headwear / face models (gear_cos_*.glb) with icons; 53 pictures
  (assets/ui/store, tests/store_thumbs.gd), 4 place banners taken in the game (assets/ui/banners, tests/banner_art.gd).

## 2. Games count for the account (session.gd)

`begin()` gives each game a run id and start time; `results()` and `end_session()` (left half way: "quit") call
`_report_game`, which sends kills, headshots, revives, shots, hits, damage taken and by mode deaths / assists / damage /
rounds (PvP), nights (Survive), chapters (Story). The results screen shows "+N XP  •  +N coins" (and "Level N" on a new
level). Play again keeps everyone's account id, picture, headwear, face piece, frame and banner (it lost them).
tests/match_report.gd (needs a local accounts server on 18481): 8 of 8 (scored, the line on the results, coins and XP
moved, the same run refused, a game left half way still counted).

## 3. The multiplayer room

- squad_room.gd: the room in 3D (a carport at night). Fits as many survivors as the width allows (112 px a place, up
  to MAX_SHOWN), "+N MORE" for the rest; plates sized every frame from where the survivors stand on screen, so they
  never touch; the depth blur starts behind the squad; a survivor who changes place walks there.
- lobby_ui.gd: PvP's settings moved under the room (two columns); side lists compact; the side switch is a small ⇄.
- 12 v 12 (`max_team`, ENet 23 others). Room codes, privacy, Quick Play, party and friends, kick before the start.

## 4. Fixed in the second session

- Games never reached the account (nothing called `report_match`): now every finished or left game does.
- `last_results` was never reset at a game's start, so a second game in the same world could not report a quit.
- A second game in the same world connected the gun's `fired` twice (an error each start).
- performance.gd `_tree_shadows` read the position of trees put away out of the tree (230 errors a squad game).
- PvP room: nothing under the bottom bar any more, settings under the room, plates apart, figures sharp.
- Play again dropped the account's cosmetics. Invites had no card in the game.
- Phone Profile page: the turntable hint offered a wheel and a double-click; on a phone it says only "DRAG TO TURN".

## 5. Checks and numbers

- server/accounts/test_accounts.py: 63 of 63. tests/account_views.gd: every check passes on PC (first session) and in
  phone mode (gl_compatibility 1600x720, second session; work/v89/acc_phone). tests/lobby_views.gd: ok (PvP 12 v 12 shows
  5 places and "+7 MORE", plates apart). tests/match_report.gd: 8 of 8.
- tools/run_mission_suite.py (logs work/v89/suite, summary work/v89/suite_run.txt): 16 rows run, 16 ok (moves,
  grab_live, grab_scan, inventory_views, dodong_escort, dodong_escort_fight, road_seal, coop_integration, rip_jumps_out,
  coop_jumps_outer, coop_jumps_go, coop_jumps_each, coop_jumps_hospital, hospital, berserker, riproom). The owner then
  said "drop all tests and publish now": the remaining rows (holes, bridge, chapters, school, outer walks, phone_coop,
  playthrough, survive_*, pvp_play, gunfx_views, lobby_views and the rest) were NOT run on 0.89.
- Not measured: 12 v 12 PvP frame rate (0.88's 10 v 10 was 123-142 fps median, below the 144 bar), the 3D room and the
  Profile page on a real phone.

## 6. On-screen text added in 0.89 (all new strings)

Second session: "To the other side" (tooltip), "+%d XP  •  +%d coins", "Level %d", "%s invited you to their room",
"%s invited you to their party", "%s wants to be friends", "%s is now your friend", "JOIN", "ACCEPT", "CLOSE",
"A friend", "Finish this game first.", "+%d MORE".
First session: the sign-in screen (ACCOUNT, Sign in, Create account, Username "3 to 16 letters or numbers", Name in game
"What the squad sees (you can change it later)", Password "At least 6 characters", Confirm password "The same password
again", Keep me signed in, SIGN IN / CREATE ACCOUNT / SIGNING IN… / CREATING…, CHECKING THE SLEEP SERVER… / SLEEP SERVER
ONLINE / CAN'T REACH THE SLEEP SERVER, Play offline, its error lines), the home card ("Level n", "Playing offline  •
Sign in"), the Profile page (Overview / Customize / Sleepy Store / Account, stat names, "DRAG TO TURN  •  SCROLL TO COME
CLOSER  •  DOUBLE-CLICK TO RESET", slot names, Their own clothes, WEARING, the store's featured cards and prices, buy
confirm, "Not enough coins yet.", "Sign in to use the Sleepy Store.", profile picture / name / password / sign out /
delete), the room (OPEN, READY, NOT READY, LV n, AI, HOST, INVITE FRIENDS, ONLINE NOW, ROOM CODE, PUBLIC / FRIENDS /
INVITE ONLY, "Sign in to give the room a code.", "Remove from the room", Quick Play's lines "Finding a game…", "Sign in
to use Quick Play.", "Looking for room %s…", "That room can't be reached.", "That game has already started.", "That room
is full."), and the 98 store item names in catalog.json.

## 7. Not done (said plainly)

- Rejoin, drop-in and resume: not built (`dropin_open()` returns false; the server and room listing carry the flag).
- Netcode (interpolation, lag compensation, a ping readout), proximity voice chat, the ping wheel, the cinematic debrief:
  not built.
- Every outfit shows dark bands over the chest: the survivors' backpack shoulder straps (the bag shows from behind on the
  Profile turntable). Not a fault, but over a barong or pyjamas it reads like a vest; the owner may want the bag off on
  the Profile stage and in the room.
- The squad room and Profile page were never measured on a real phone; the 24-player perf is in section 5.

## 8. Builds, servers and publishing

- builds/windows/Interior.exe + Interior.pck (0.89.0) and Sleep-0.89.0-windows.zip (1843 MB) by tools/export_windows.py.
  The EXE's start-up report (taken while the suite ran beside it, so slow): menu on screen 1.7 s, first frames 34.4 s.
  EXE menu capture: work/v89/exe (home, options, pause, squad pause, squad options).
- builds/android/Interior.apk (0.89.0, code 89, `--export-debug`), 947 MB.
- Servers (the owner said yes in this session): server/deploy/install.sh ran on the VPS: sleep-accounts (127.0.0.1:8481,
  database /var/lib/sleep-accounts) behind Caddy's /api/v1, the relay with 24 clients a room (it had been 8, so 0.88's
  big PvP rooms over the internet never filled), mosquitto and Caddy restarted, all four active. Backups of the 0.88
  Caddy file and relay: ~/sleep.caddy.bak-088, ~/sleep_relay.py.bak-088 on the VPS. https://sleep.15-235-246-87.sslip.io
  /api/v1/health answers {"ok":true,"server":"0.89.0"} and the game reaches it over HTTPS.
- Published: the live release was 0.87.0 (0.88 was never published), so the release notes staged are 0.89's and 0.88's
  together (work/v89/notes_stage_0.89.0.md; tools/release/notes/0.89.0.md has 0.89's alone). publish.py stage, upload,
  activate, apk.

Renders sent: room_pvp, room_survive, store, store_pictures_sheet, banners_sheet, invite_cards, phone_accounts_sheet
(work/v89/renders).
