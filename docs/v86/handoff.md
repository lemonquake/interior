# 0.85 handoff: Survive the Night

Owner (2026-12-01): a new mode in the Multiplayer menu, "Survive the Night", on the squad game's systems: up to five
survivors (humans, squad AI, or one human with AI) fortify a forest cabin by day and survive a timed siege at night,
then repair, gather and craft before the squad votes for the next wave. A photo of a timber A-frame cabin as the
reference for the starting cabin. A second brief replaced the three-minute first daylight with an open daylight that
lasts until every human votes ("Vote to Start Wave"), and asked for the two stations to be seen from the cabin's
entrance by day and night. Mid-run: "go download tree models that are efficient for this game mode while also looking
nice enough". Work, renders and logs: work/v85s/.

## 1. How it is started

Multiplayer > host > the room's new GAME row: MISSION (the story) or SURVIVE THE NIGHT (host picks; everyone sees it;
the public listing names it). MODE (Easy / Normal / Hard) still sets the loadout. START MISSION starts it: a loading
screen ("Survive the Night", "Loading") while the forest and cabin are made (about 3 s on this PC), then the squad
stands in the cabin's living room.

## 2. What was built (scripts/coop/survive/)

- **survive.gd**: a mission (extends mission.gd) so the infected, hits, gore, healthkits, downed and revives, squad AI,
  networking and debug all work as in the story. The phases (day, dusk, night, dawn), the votes, the waves, the
  infected's way in, the Ammo Chest and Materializer rules, the pickups, the state each game is sent
  (`pack_state` / `apply_state`), the structure RPCs, debug commands. Tuning in `TUNE`, `RECIPES`, `MATS`.
  - Daylight stays until every connected human has voted (squad AI count as ready; a solo player needs one vote;
    votes can be withdrawn; a player leaving drops the count). Then dusk (14 s, the night's kinds read on threads),
    then the night: 240 s, +30 s a night, up to 420 s. The timer shows only at night.
  - Waves: 24 + 12 a night + 5 per extra survivor; on their feet at once 16 + 3 a night + 3 per extra survivor (max 44,
    phones 26). Pulses from one route (later nights two at once), lulls that shorten night by night, every route in the
    last quarter. Routes: the five trails and the forest between them, one more every two nights. Kinds: the town's the
    first night, students from the second, staff and runners from the third, the laboratory's from the fourth.
  - Dawn: what is left of the wave falls (two a tick), votes reset, everything built, its damage, the bags, the kits,
    the chest and the store carry over.
  - Wiped: everyone down (the usual downed and revive rules); the results say "Night N. The squad was overrun."
- **forest.gd**: one seed (the run seed), every peer the same forest 4.5 km from the town: a level clearing (46 m),
  rolling ground beyond, five trails out to landmarks (a hunter's lookout, a creek and log, a nipa hut, boulders, a
  fallen giant) and a ring trail joining them, trees, undergrowth and ground cover from the new CC0 models, a thicket
  and unseen walls at 170 m. Ground colliders and trunks for the play area up front; drawn by 32 m chunks a slice a
  frame round the camera, let go of past 215 m. Trails rasterised into a 1 m grid once (the planner was 1.7 s).
- **cabin.gd** (written by a helper agent to a fixed interface): the A-frame from the photo, scaled for five: glazed
  gable with the middle doors slid open (2.5 m), deck and steps, log-sided extension with the terrace, string lights,
  exterior stair; living area, bunks for five, bar and supply shelves, workshop. 25 draw surfaces, ~86k triangles,
  ~33 ms to build warm, 9 lights (2 on phones: `keep_lights`). tests/survive_cabin_views.gd renders it.
- **stations.gd**: the Ammo Chest (long steel crate on skids, lid propped open, a blue band and edge glow, three
  rounds as its icon, "Ammo Chest" over it) and the Materializer (tall machine, hopper, amber porthole, a gear icon,
  "Materializer" over it), both facing into the room and seen from the entrance (tests check it through the glass).
  The pickups' models (wood, scrap metal, cloth, gunpowder), pooled by survive.gd.
- **build.gd**: the pieces on one 3 m grid (H = 2.4 m levels): standard, half-width, corner, low barricade, reinforced,
  slotted, gate left / right, floor, support, stairs, ladder. Slots, snapping with hold, rotation, the checks with short
  reasons (No pieces left, Socket taken, Too far, Outside the build area, Too close to the cabin, Blocked terrain,
  Someone is in the way, Needs support, No headroom, Stairs need a floor to reach / a clear way, Ladder needs a floor
  above / clear ground, Gate needs clearance). Health and three damage looks a piece; support and collapse; gates pair
  across one opening and share one state, a lone section shows its partner as a ghost and does not open; ladders join
  InteriorPlayer.ladders (player.gd now takes a ladder's climbing line, any facing). Drawn as one MultiMesh per kind and
  damage look; simple box colliders on layer 2. The infected's way in: a cheapest-path search over the grid (a wall
  far dearer than any walk round to a gap), run as a job 0.9 ms a tick.
  - Climbing: one wall (2.4 m) is within the player's edge grab (2.65 m) and the infected climb a lone one after
    hammering it a while; two stacked stop both (checked with player.gd's own `hang_probe`).
- **hud.gd**: the night's timer; the squad's votes and the Vote to Start Wave button (V) in daylight; build mode (N;
  mouse wheel picks, R turns, left click places; the see-through preview, blue fits / red with the reason); the
  Materializer's page; one lesson at a time on the first day and when each thing becomes relevant (building, rotating,
  snapping, gates, gathering, the chest, crafting ammo and HP kits), with the keys bound now; station markers the
  first morning and a marker on a breach; dusk, contact, breach and dawn cues (banner, a tint, a sound: the siren, the
  siege sting, bangs, a whistle). Phones: round BUILD / TURN / ◀ / ▶ / PLACE buttons.
- **survive_bots.gd** (host): one plan for the squad AI: a square perimeter round the cabin keepout (sides moved out
  where the ground will not take a wall), one gate on the entrance side, the most exposed edges first, one side per
  bot, every edge / pickup / crafting / repair reserved. Then repairs, a second wall on exposed edges, a second line of
  low barricades behind the gate, a lookout (support, floor, ladder) in the most exposed corner; gathering through the
  gate (they open and shut it), crafting what is short, rounds from the chest. At night: inside the walls on the side
  they come at, one on the lookout. Ladders and lone walls climbed by a scripted move; jobs that fail are banned for a
  while and re-planned.
- Session, lobby, bots, debug: session.gd `kind` / `KINDS` / `set_kind`, `begin(..., game_kind)` (the loading screen
  first for this mode), state packing by the mission, `_apply_figures`, the corpse cap by mission, `local_use`, the
  mode's page blocks the player, structures sent to a game that comes in late; lobby_ui.gd GAME row; bots.gd three
  hooks (`bot_decide`, `bot_way`, `bot_move`); debug_menu.gd a Survive page (pieces to you or the squad, infinite,
  materials, refill the chest, dusk, dawn, wave 2/3/5/8, stress 20/40/80, all down) and Stats lines (infected, corpses,
  detached parts, blood decals, pickups, structures, forest chunks, chest, store).

## 3. The trees (asset downloads)

Poly Haven's trees (where the project's came from) are 120k-240k triangles each, far too heavy for a forest. Downloaded
from OpenGameArt, all CC0 (archives in the scratchpad, hashes in game/assets/models/forest/source.json, credit in
licenses/ASSET_LICENSES.md): Free isometric plants-pack (rubberduck; models and textures by Yughues / Nobiax, 24.5 MB),
Palm tree v2 (Yughues, 3 MB), tree by atze (Yughues texture, 4.4 MB); also fetched but not used: free vegetation pack
(rubberduck), Free 3D plants models and Branches textures pack 04 (Yughues). Converted with
tools/blender/export_forest.py (Blender 5.2): joined, real size (that pack is in cm), stood upright (it stands along
world +Y), origin at the base, one alpha-cut double-sided material, textures at most 1024 and shared in textures/:
51 models, 20-10,900 triangles, 14 MB. tests/forest_models_views.gd and tests/forest_orient_views.gd render them.

## 4. Checks and numbers

- tests/survive_play.gd (suite row `survive_play`): 71 checks, 71 pass (four squad AI, two nights): daylight open with
  no votes, no timer by day, the votes panel, both stations seen from the entrance, placing (cost, same socket twice,
  a second builder on the same socket keeps its piece, snap beside, stacking, support, gates pairing / lone section /
  shared state, raised floors, stairs, ladder, collapse when the support goes, the preview), the player's own edge grab
  (one wall yes, two no), the chest (allowance 100 / 2 min, shared stock, carry limit, running dry), crafting (full
  chest and full kit pouch block and keep the ingredients, ammo into the chest, HP kit, deposit, gate), the squad AI
  building, two nights: vote -> dusk -> night with the timer -> infected -> dawn clears them -> daylight, votes reset,
  corpses under the cap.
- tests/survive_siege.gd (suite row `survive_siege`): 6 of 6: a shut perimeter is hammered and broken (64 blows, 14 in),
  doubled walls are never climbed, with a gap they walk in through it (0 blows on walls, 10 in). Lone walls climbed
  (seen: 4 in one run).
- tests/survive_net.gd: five games on this PC (host + four joining): all join, every game up, pieces from the host and
  the peers seen everywhere and paid from each one's own stock, two peers on one socket at once (one gets it, the
  other keeps its piece), a gate made of two peers' sections, the vote waits for all five, the holdout leaves and the
  night starts, every peer sees the night and its timer, a gate opened by a peer: host 11 of 11, each peer 5 of 5 (the
  one that leaves reports 3 before it goes).
- tests/survive_hud_views.gd: pictures of the HUD by day, in build mode, the Materializer's page, dusk, night, dawn.
- tests/survive_perf.gd (section 4a): the numbers, before and after the fixes.

## 4a. Performance (the second sitting, same day)

tests/survive_perf.gd: the host and four squad AI, the squad's whole base built twice as high (87 pieces), a night's
siege held at a set number of infected on their feet, the camera turning over the base; rendered, uncapped, 60 s.
`--tick-trace` adds the host tick's parts (INTERIOR_TICK_TRACE, INTERIOR_SESSION_TRACE with the squad AI's share)
and the infected's slowest six of a long tick (SURVIVE_ZTRACE: time, where, stalled, path, searching); frames over
40 ms are printed (SURVIVE_PERF_LONG). Logs and perf.json in work/v85s/ (perf_pc*, trace1-8, perf_after1, perf_n1,
perf_phone*). This PC: Ryzen 7 5700X, RTX 4060.

| Run | median fps | 1% low | p99 ms | worst ms | > 25 ms | > 33 ms |
|---|---|---|---|---|---|---|
| PC, night 6, 40 on their feet, before | 73-77 | 11-34 | 29-90 | 75-165 | 105-286 | 17-155 |
| PC, night 6, 40 on their feet, after | 84 | 50 | 20 | 31-38 | 3-11 | 0-2 |
| PC, night 1, 28 on their feet (5 survivors' cap), after | 120 | 64 | 15.7 | 27 | 1 | 0 |
| Phone mode, night 6, 26 (the phone cap), before | 87 | 50 | 19.9 | 282 | 32 | 29 |
| Phone mode, night 6, 26, after | 90 | 54 | 18.6 | 80 | 5 | 3 |

(Phone mode: `--rendering-method gl_compatibility -- --mobile-test --render-size=1600x720 --quality=0 --active=26`.)

What the long frames were, and what changed:
- **A search with no time limit** (`waypoints.gd` `_route`): an infected out in the forest looking for a squad behind
  its walls found no way, and the waypoint graph's route then walked all 4000 nodes: 15-30 ms in one tick, a tick in
  every few. `_route` now keeps the caller's `nav.search_deadline` (an answer out of time is not kept), and an infected
  outside the build area goes to the area's nearest edge first (`_area_edge`), where the way in (the field) takes over.
- **The night's models let go**: dusk read the night's kinds on threads, but nightfall fetched them without holding
  them, so each kind's first figure read its model again: ~44 ms a kind, in a row, at nightfall. Held for the night
  (`_kind_held`).
- **A search past its time on unread ground** (`zombie_nav.gd` `_search`): the time was checked every other cell
  expanded, and among the trunks one expansion read many cells (a ray, a body check, the nudges): 6-20 ms over. Now
  also after each cell read for the first time.
- **The host's in-between work**: the mode never ran `idle_work` (frames between ticks), so the waypoint graph grew in
  the tick (0.6-1.8 ms). It runs now, and the build area's ground is read into the nav's map in the background
  (`map_ahead`, the cabin out), as the missions do.
- **Held all night against a log**: infected spawned along a trail that ends at the fallen giant (a 20 m solid) and
  pressed against it for the whole night, searching every turn. No spawn within 16 m of a landmark now, and one
  pressed against something outside the area steps along it (6 m a try, the other way after three).
- **First times, behind the loading screen** (`_warm`): the first blood burst (13 ms), each blood sound's first read
  (1-5 ms; blood.gd `warm`), the first pickup of each material (9 ms; two of each pooled).
- **Phones: the first shot, wound and cut** (40-280 ms frames: the renderer readying each material the first time it
  draws it): `_warm_view` draws one infected wounded, its muzzle light, its fall and two cuts with a camera of its own
  200 m under the clearing, the first frames behind the loading screen, silent, then clears it all.

Still open (measured, not changed):
- At 40 on their feet the host tick is 8-11 ms: each infected's move (`move_and_slide`, 43 us) and chase (~100 us
  with it), the physics step with their hit boxes. AGENTS.md puts AI rates, physics and hit boxes off limits, so the
  PC median at the heaviest night is ~84 fps and a first night with a full squad ~120 fps: under the 144 target.
- A squad AI kill that cuts a limb is 3.5-4.5 ms for the cut itself (figure.gd `_sever`, every peer); most of the
  frames still over 25 ms are a kill landing on a heavy tick.
- Phone mode: three frames over 33 ms in 60 s, later in the siege as the dead pile up (a first draw not yet warmed).
- The way in (build.gd `field_step`) runs 0.9 ms of a tick about half the time; its edge costs are read again each
  run. A cache kept across runs (cleared per edge when a piece changes) would make a run several times shorter.

Checks after the fixes: the mission suite (`python -I tools/run_mission_suite.py`, logs work/v85s/suite2) 47 of 48;
`spawns` failed once ("every one on the graph joined to the player (1 off)": one wave infected by a waypoint not yet
in the test's snapshot of the graph, taken at its start while the graph is still linking; the tighter search deadline
moves when links land) and passed 3 of 3 run again. survive_play, survive_siege, survive_ladder, playthrough pass.
tests/survive_net.gd (five games, work/v85s/net2): host 11 of 11, peers 5 of 5.

## 5. On-screen text added (all new strings)

Lobby: GAME, MISSION, SURVIVE THE NIGHT (room title and listing "Survive the Night"). Loading: Survive the Night,
Loading. HUD: Night N, the timer, ✓ / ·, AI, Ready, Vote to Start Wave [V], Withdraw vote [V]; build: the piece names
(Standard wall, Half-width wall, Corner piece, Low barricade, Reinforced wall, Slotted wall, Gate, left section, Gate,
right section, Floor, Support, Stairs, Ladder), × n, unlimited, "Mouse wheel piece  R rotate  Left click place  N
done", Fits here, and the reasons in section 2; cues: Contact, Breach, Dawn; markers: Ammo Chest, Materializer,
Breach, n m. Lessons: "N builds. You have 30 standard walls." / "Mouse wheel chooses a piece  R turns the preview" /
"Left click places it where the preview shows. Blue fits; red says what is in the way." / "Aim beside the last piece:
the next one snaps on to it." / "A gate is a left and a right section across one opening. The Materializer makes
them." / "Materials lie in the forest by trees, trails and landmarks. E takes them; put them in the Materializer." /
"Low on rounds: the Ammo Chest in the cabin. E takes up to 100 every two minutes." / "The Ammo Chest is running low:
the Materializer makes ammo from scrap metal and gunpowder." / "No HP kits left: the Materializer makes them from
cloth." Prompts: Hold E • Help X up (HP kit) / Patch up X (HP kit), E • Take wood (3), E • Ammo Chest • n rounds /
Your allowance: n of 100 • refreshes in m:ss, E • Materializer • turn gathered materials into ammo, HP kits and
construction pieces, This gate needs its right / left section, E • Open / Close the gate, E • Repair standard wall
(n%) • 1 wood. Notices: +n rounds, +n wood (etc.), Made: X, Put in: ..., Nothing to put in, The Ammo Chest is empty,
You can't carry more rounds for this weapon, Allowance used • refreshes in m:ss, Not enough wood (etc.), The Ammo
Chest is full (n of 2000), You can't carry more than 3 HP kits, Repairs wait for daylight, Not damaged, Repairs need
wood, Repaired • n%, An HP kit is needed to help them up. The Materializer's page: Materializer, Close (Esc), You
carry:, Put in, In the Materializer:, Ammo Chest: n of 2000 • room for n, Make / Costs / Gives, the recipe names, n
rounds into the Ammo Chest, 1 HP kit (you have n of 3), 1 left and 1 right section, n to build. Materials: Wood, Scrap
metal, Cloth, Gunpowder. Results: Night N. The squad was overrun. Signs: Ammo Chest, Materializer. Phones: BUILD, TURN,
◀, ▶, PLACE. The debug page's buttons and notes.

## 6. Open, and what was decided without the owner

- Starting store in the Materializer: 10 wood, 4 scrap metal, 3 cloth (one gate's worth and a little), since the brief
  gives 30 walls but a gate must be crafted. Tunable (`TUNE.store_start`).
- Keys: N build mode, V vote, R rotate (in build mode), the mouse wheel or [ ] pieces, 1-9 pick a piece in build mode.
- Distant impostors were not made: trees end at 165 m (the fog ends the view first; Godot's import LODs thin them).
- "Disable settled ragdoll physics": AGENTS.md says ragdolls are untouchable, so corpses stay full ragdolls; Jolt puts
  settled bodies to sleep (no cost until hit). Corpses: cap 24 and 160 s, the oldest out of sight first, one a tick.
  Detached parts and blood keep blood.gd's own caps (20 pieces, 64 gibs, 340 decals).
- State is sent to every game (no per-player relevance filter); structures go as events, not every snapshot.
- The cabin's inside is dim by day (no sun inside; warm at dusk). Phones show 2 of its 9 lamps.
- Nothing committed (as since 0.8).

## 7. Screenshots sent

work/v85s/trees/forest_trees_sheet.jpg (the new tree set), work/v85s/cabin/10_front_straight_day.jpg (the cabin, in
progress), work/v85s/hud2/hud_day.jpg and work/v85s/play4/02_clearing_day.jpg (in game), work/v85s/exe/
coop_jump_survive.png (the built EXE: `Interior.exe -- --coop-jump=survive --coop-bots=4 --coop-jump-capture=<dir>`).

## 8. Builds

builds/windows/Interior.exe + Interior.pck and Sleep-0.85.0-windows.zip (tools/export_windows.py, 2026-12-01 20:08;
boot unchanged: the menu at 1.3 s, files read by ~17 s), builds/android/Interior.apk (0.85.0, code 85; `--export-debug`,
Godot's debug key as since 0.64: `--export-release` has no keystore). Release notes
tools/release/notes/0.85.0.md. Published 2026-12-01: the launcher update activated (0.85.0), the APK at /downloads/Interior.apk, the site.
