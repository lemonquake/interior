# 0.90 handoff: true-to-sight guns, auto-reload, the player tracker, the new game page

Owner (2026-12-02): a debug "maphack" for the multiplayer games (every player marked with distance, anywhere, on and
off); a deep fix for every gun so the round leaves along what the iron sights, the reticle or the scope show; the game
page rewritten (modes, profiles, multiplayer) "like a real game page", not literal; then publish everything. Mid-run:
auto-reload at zero ammo. Work, logs and renders: work/v90/.

## 1. Every gun shoots where its sights point (scripts/gun.gd)

- `aim_line()`: the hip shot follows the drawn bore (`drawn_aim`); on the sights it blends (smoothstep .25-.85 of
  `_ads`) to `sight_aim()`: a scope (scoped >= .5) is the camera's own axis; a reflex sight (red dot, holo, a built-in
  window: `_reflex_sight`, set in `_fit_view_attachments`) is the drawn bore, since its reticle sits at infinity along it
  (optic_lens.gdshader `axis_local`); iron sights are the front post's tip projected through the view model's lens
  (k = 1 / `_view_ratio`), pistol and long guns alike.
- `zeroed(from, at, v0, drag)`: the round's lift for its drop at that range (4 iterations of path_point's own drop), so
  it meets the sight line at the aim point instead of falling under it. `_hitscan` uses it from `shot_origin`.
- `shot_origin(eye, aim_at)`: the drawn muzzle (or under the scope: `SCOPED_MUZZLE`), pulled back to the eye when a wall
  is between them (`seen_ray`, MASK) and lerped toward the eye when the muzzle is more than half way to the target.
- `_cone(p)`: one spread for both the shot and `spread_now()`. On the sights the resting cone is `SIGHTS_SPREAD` (.2) of
  the hip cone times the weapon's `ads_spread`, the bloom `SIGHTS_BLOOM` (.25). Pellets: `* minf(spread_scale, 1.0)`.
- `_fly`: the hit found on a long path segment is re-tested on a short chord round it (the segment's straight line was
  up to .5 mrad off the curve at 10 m).
- Auto-reload: `auto_reload` (on), `AUTO_RELOAD_AFTER` .22 s. In `_process`, an empty weapon (`loaded() == 0`) with
  `reserve > 0` reloads once its pump/bolt stroke, burst and busy time are over; a trigger pull on an empty weapon with
  rounds in the pocket reloads instead of dry-clicking (a dry click only with nothing to load). R works as before.

## 2. The player tracker (scripts/coop/tracker.gd, class SquadTracker)

- Debug menu > Squad > Tracker: marks (every other player through walls: brackets, name, "(AI)", distance, HP or
  DOWN / DEAD, in their side's colour; off the view or behind, pinned to the screen edge pointing their way), map (a
  heading-up radar of every player as arrows, ranged to the farthest, `MAP_PX` 260), AI players (default on), the
  infected on the radar. Command line: `tracker [on|off|marks|map|bots|infected]` (also `esp`, `maphack`).
- F7 toggles both parts in any squad game (Story, Survive, PvP) **only once the debug menu has been opened in that run**
  (`armed`, set by `show_menu`). Before, F7 worked for anyone in a public PvP match: a one-key wallhack.
- It draws only what this computer already has (session `team`, the figures): nothing is sent, nothing changes. Marks
  follow the body camera's lens (`_lensed`, the inverse of bodycam_lens.gdshader `lens`); labels never overlap (nearest
  first, the rest stacked with a thread down).
- Anyone who types Q W E R T Y can still use it, in PvP too, like every other debug-menu cheat (noclip, ammo...).

## 3. The game page (website/)

- New sections: at a glance (3 modes, 24 players, 50+ firearms, one account on PC and Android), Game modes (three cards
  with the lobby's mode art), Story Missions, Survive the Night, Survive the Night PvP, Combat, Multiplayer (Quick Play,
  room codes, parties, cross-play), Profiles (progress, record, Sleepy Store), the night mosaic, Download.
- New pictures in website/assets/shots: mode-story/survive/pvp (the lobby card art), survive-night and pvp-dusk (taken
  wide with tests/mode_art.gd at 1920x1080), survive-cabin/build/dusk, pvp-round/bases, combat-tracer, squad-room (the
  3D room cropped above the name plates), profile-store, profile-overview. Shots showing the owner's account name were
  left out or cropped.
- site.js: plainer live line ("N players online · N games running"), version lines without the launcher number.
- Local preview: .claude/launch.json "website" (python http.server 8765).

## 4. Checks

- tests/shot_accuracy.gd (new): 146 weapon x sight views, 0 failures (work/v90/acc_final.json). Worst settled error
  .075 mrad at 10/50 m, .44 mrad at 150 m (buckshot, judged to 60 m), .007 at 300 m; quick string .105, swing .047.
- tests/aim_alignment.gd: 11 of 11. tests/gun_integration.gd: 41 of 41 (step 7 now checks the auto-reload).
- tests/tracker_views.gd (new): PvP 12 players 14/14, story squad 14/14, host + joining client over the network 15/15
  and 7/7 (before the F7 gate); after the gate, PvP 12 players 16/16 (F7 dead until the menu opens, then on/off).
- tools/run_mission_suite.py, 15 rows touching guns, co-op, the debug menu, Survive and PvP (work/v90/suite,
  work/v90/suite_run.txt): 14 ok (moves, inventory_views, coop_integration, coop_chapters, coop_kits_modes,
  coop_store_survival, coop_squad, debug_menu, debug_equipment, pause_options, squad_holds, survive_play, gunfx_views,
  pvp_play). survive_waves failed once on "never more than the cap on their feet (35 of 32)"; rerun 42/42 (33 of 32,
  inside its +1). Survive's spawn code is not touched by 0.90: an old overshoot (something spawns a few over the cap now
  and then; not found yet). The other ~38 rows (school, outer, hospital, Rip Room, holes, playthrough, phone) not run.
- Not measured: frame rate (nothing in 0.90 draws more except the tracker, which is off unless a debug user turns it on).

## 5. On-screen text added in 0.90

Tracker: "TRACKER ON", "TRACKER OFF", "TRACKER  ·  %d PLAYERS  ·  FARTHEST %d m", "%d m  ·  %s", "%d HP", "DOWN",
"DEAD", " (AI)", "N", "%d m". Debug menu: "Tracker", "Mark every player through walls (name, distance, health)",
"Radar of every player (fitted to the farthest)", "AI players too", "The infected on the radar", "Tracker on",
"Tracker off", the F7 note, "The tracker is for squad games.", "Tracker: marks %s, map %s, AI %s, infected %s",
"tracker [on | off | marks | map | bots | infected]". The website copy is all new (index.html).

## 6. Builds and publishing

- Version 0.90.0 (project.godot, export_presets: Windows file/product version, Android name 0.90.0 code 90).
- builds/windows/Interior.exe (109 MB) + Interior.pck (1734 MB), Sleep-0.90.0-windows.zip (1843 MB), by
  tools/export_windows.py (work/v90/export.txt): EXE menu on screen 1.4 s, first frames 28.7 s.
- builds/android/Interior.apk (0.90.0, code 90, `--export-debug`), 947 MB (work/v90/apk_export.txt).
- Published (owner's "Publish everything"): publish.py stage (notes tools/release/notes/0.90.0.md), upload (23 new
  chunks, 0.05 GB), activate, apk, site (103 files). Logs work/v90/publish_*.log.
