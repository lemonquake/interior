# 0.73 handoff: Doctor Louie on the hospital's roof, and the Rip Room (floors 1 to 5 of 7)

Owner (2026-11-27): study work/Reference/Rip Room. On the hospital's roof a doctor, Doctor Louie, stops the squad: they
would not want to call for the chopper, the government is planning to decimate this part of the city, it has been
greenlit, it is too late now. He shows them a secret entrance (a long hallway to a metal, high-tech, electric door he
opens). Then the leaderboard; everyone accepts; the new map loads and the old ones unload: the Rip Room, huge. By its
end an exit leads to a forest where they must escape and survive (fruit, clean water). Inside: the weirdest, most
uncanny place; very quiet; footsteps, gunshots, hits and the radio echo; dark, little LED lights; obstacles to vault and
climb, each huge room climbed up and up. Room 1 no infected; room 2 five new special infected that run (light damage)
from far away (extreme tag round the obstacles); the way to room 3 a long hallway of doors at the top, the right door
needs a key from somewhere; room 4 vibrant and cute, which makes it uncanny. Seven floors; build five now. Build and
publish.

Work, pictures and logs: work/v74/.

## 1. The references (what was taken from each)

| Picture | What it gave |
|---|---|
| 0c46999a... (the shaft of houses under a gallery) | Floor 1's stack of houses climbed to a damask gallery with brass sconces and a chandelier |
| 2f26575a... (the atrium of balconies) | Floor 5: balconies of white balusters round a void, cream siding, maroon doors, sconces, drop ceiling |
| 5ce536d8... (houses indoors, pillars, plants) | Floor 1's houses on red carpet, the tall banded pillar, potted plants, skylight panels |
| 3b61c88e..., 8ffa56c1... (the yellow rooms) | Floor 2: open floors stacked with great holes, yellow chevron wallpaper, mustard carpet, fluorescent grid, pillars |
| 8f4dce5a... (the red ballroom) | Floor 3: carpet terraces and a sunken pit, knotty pine, velvet curtains, chandeliers, the fireplace and portraits |
| c01a4fd5... (the pastel mall) | Floor 4's arcade: pink arches on blue and yellow tiled columns over coloured glazed squares |
| videoframe_1756 (the pink pool office) | Floor 4's pool room: pool beside cubicles, salmon sofas, glass tables, floral pink paper, the stair up |
| videoframe_393 (mint and pink tiles) | The tiled stair between floors 4 and 5 |

## 2. What was built

| Part | What | Files |
|---|---|---|
| Doctor Louie | When someone reaches the laboratory's roof he appears at the foot of a new steel stair down its west side and calls out ("Hey! Up there! Don't fire that flare!"). E: his talk (7 lines). He walks the squad across the roof into his hallway (waits when anyone falls 11 m behind), works the door's panel 5 s: it goes green, the two leaves slide apart. When everyone is in the hallway (or 30 s) he tells them about the Rip Room and the forest (3 lines); 6.5 s later the board. The flare is no longer an ending. | coop/hospital_louie.gd (new, between hospital_dread and hospital), hospital.gd, hospital_world.gd (roof parapets opened; the roof's machinery and stair house solid, moved off his way) |
| The hallway | A closed concrete bridge 62 m long at roof height from an opening in the roof's west parapet: cable tray, pipes, rubber matting, tubes every 6 m (three lit), red floor dots, green exit pictogram, hazard bands, the door's frame lit red then cyan, the keypad panel. | hospital_louie.gd `louie_world` (root "Hospital roof hallway", unlit by the moon) |
| The board | "Davao Central Laboratory" / "Through Doctor Louie's door. Next: the Rip Room." Loading: putting the hospital away, letting go of it, building the Rip Room (~300 ms), loading the runners, premapping the yellow rooms and the ballroom for the nav, warming up. READY: the squad in the Rip Room's vestibule (stage 19). | session.gd, mission.gd `_leave_hospital`, `leave_hospital`, `build_riproom`, `premap_riproom`, `start_riproom` |
| Floor 1, the houses | 60 x 60 m, 24 m high. Houses with lap siding, white trim, green gable roofs, lit and dark windows; the banded pillar and four more; a white picket fence wall to wall (vault it); hedges, plants, little lamp posts. The stack against the far wall: porch, bay window, a dresser left outside, the first deck (a dining table set for six), crates, an AC unit, a wardrobe, the second deck (a sofa facing nothing, a lamp still on), a cabinet, crates, a chimney, the top deck (a made bed), four more pieces to the gallery. No infected. | coop/rip_world.gd `floor1` |
| Stair 1 | 24 m of narrow carpeted stair, dark damask, LED dots. | `stair1` |
| Floor 2, the yellow rooms | 64 x 64 m: the ground and three open floors 5 m apart, each with a big hole (wider each floor up) and side holes, then a walkway on top; pillars through all; partitions floor to ceiling; panels under every floor (most dead, some faint, 19 lit and flickering); two bulb hums. Four stairs (east, west, east, west: the only way up for the infected) and eight climbs of stacked desks, filing cabinets and crates against the holes' edges (the quick way, which nothing following can take). The key on a desk in a cubicle on the third open floor. | `floor2`; coop/riproom.gd `_f2_tag`, `steer` |
| The runners | From the moment everyone is in the yellow rooms: 5-10 alive (3 + 2 a player), each new one from the spawn point furthest from everyone (never within 24 m), 6-9 s after one goes down, until the right door is open. They run 4.3-4.9 m/s (the squad runs 4.7), have 85 % of the usual health, and each blow takes 3 HP every 1.6 s. Up and down the yellow rooms by the stairs only. | mission.gd `spawn`, the blow in `tick`; riproom.gd |
| The hallway of doors | 80 m, red carpet, cream walls, wainscot, a sconce between each pair, dome lights; 16 maroon doors. Without the key: "Locked."; with it: "E • Try the key"; a wrong one rattles and says "Not this one."; the right one (chosen from the run's seed, the same on every peer) unlocks and swings open onto a corridor to the second stair. | `hallway`, riproom.gd `candidate`, `prompt`, `interact` |
| Floor 3, the ballroom | 60 x 60 m: four carpet terraces up the room (carpeted steps on alternate sides), a sunken pit, knotty pine to 10 m, plaster above, velvet curtains down the east wall, six chandeliers (four lit), candle sconces, the fireplace with three portraits and the antique doll on its hearth, armchairs, a sofa, a piano, a grandfather clock. Furniture piled to the gallery at the far end. Runners come out of the curtains when the squad is up the first terrace. | `floor3`; riproom.gd |
| Floor 4, the pastel rooms | Bright. The arcade: pink arches on blue and yellow tiled columns, coloured glazed floor, balloons against the ceiling, a rocking horse, a neon heart and star. The pool room: salmon tiles, pink floral paper, the pool (still blue water, steps and a ladder out, 22 rubber ducks all facing the same way), the lounge (salmon sofas, glass tables, a lamp, three porcelain dolls on a sofa), the cubicles, a party table set for twelve with a cake and nobody, the stair up piled shut with sofas and cubicle walls. The diving tower (pastel blocks) to a narrow walk to the landing. One of them stands still at the far end facing the wall; when someone comes within 7 m (or it is woken) the two changing rooms' doors burst open and two more run out of each. | `floor4`; riproom.gd `_watcher_out` |
| Tiled stair | Mint tiles below, pink plaster above, a round lamp in the vault, a little sink at its foot. | `stair4` |
| Floor 5, the atrium | Five storeys of balconies round a void that widens going up; cream siding, maroon doors, sconces, a collapsed flight of stairs. Climbed storey by storey (each climb on the far side from the last). Seven doors burst open (two or three runners each) when someone reaches their storey; runners left on a storey below everyone for 14 s are let go. Everyone at the door at the top: the run is won (for now). | `floor5`; riproom.gd |
| Seals (NOW standard) | Each floor's door has a steel shutter that drops behind the squad once everyone is through; the floor and the stair behind are hidden, stopped, their colliders removed with them and their meshes let go of a little each frame; the dead there freed; (host) the infected there freed. What is drawn follows the viewer (`_view`): its own part and what can be seen into from it. | riproom.gd `sync`, `_put_away`, `_view` |
| The sound | While the squad is in the Rip Room: a long reverb and two late echoes on the guns, effects (footsteps), infected and voices (the radio) buses; the background bus 26 dB down. Taken off when leaving. | coop/rip_echo.gd, mission.gd `render` |
| New infected (5) | rip_bellhop, rip_housekeeper, rip_lifeguard, rip_clerk, rip_sleeper (INFECTED 87..91, `RUNNER_FIRST`): gaunt, near-white skin with a blue-green cast, sunken eyes, clothes faded but clean. Doctor Louie: hosp_louie (dark hair grey at the temples, short beard, glasses, white coat over navy). | tools/blender/human/build_zombies.py, build_hospital_people.py (Blender 5.2 command line) |
| Textures | carpet, damask, lap siding, chevron wallpaper, drop ceiling, pastel squares, glazed tile. | tools/riproom_textures.py -> game/assets/riproom |
| Debug | Jumps louie, ripdoor (hospital) and riproom, ripstack, ripgallery, rip2, ripkey, riphall, rip3, ripmez, rip4, ripdive, rip5, riptop (Missions tab "The Rip Room"); teleports hosphall and riphouses .. ripatrium. | mission.gd `JUMPS`, `places`; debug_menu.gd |

## 3. Checks

- tests/riproom_check.gd: 35/35 (work/v74/rip2.log). The board at Louie's door, the hospital put away, the echo on,
  each floor walked and climbed from its door to its way out by the player's own climbing code (`reach`: a flood over
  the floor that tries every climb and vault `_try_mantle` allows, no jumps), the first stair walked for real, the
  shutters and what they put away, the runners (first one 65 m off, 4.4 m/s, hunting), the key, a wrong door, the right
  door, the ballroom's runners, the one standing still and the changing rooms, the atrium's doors, the end.
  `-- --reach` runs only the floods.
- tests/hospital_check.gd: 69/69 (work/v74/hospital_check.log), now ending with Louie: he calls out, no flare to fire,
  down the steel stair for real, his talk, his walk, his door opening, the forest, the board.
- tests/coop_jumps.gd: the run completes hospital -> Rip Room -> WON; each Rip Room jump checks the board loaded it,
  the hospital put away and which floors are behind their shutters.
- tests/coop_hole_audit.gd: the Rip Room's jumps added (suite row rip_holes). It found a hole (the changing rooms'
  doorways had no floor inside the wall's thickness: fixed) and unrailed edges (round the yellow rooms' stair openings,
  the pastel landing, the diving tower's top: railed). At hosproof it found that the main roof, walkable now (Louie's
  way), let you climb onto the 0.5 m front parapet and step off 13.5 m onto the unloaded street: every roof parapet and
  the front wall's top are rails now (`InteriorSurfaces.rail`: never stood on, vaulted only over a short drop). Its
  fence for hosproof now allows the main roof and the hallway and keeps everything below the roof and off the building.
- Walk-through props made solid: the floor-1 lamp posts (one moved off the porch), the porch posts, the deck's standing
  lamp, the lounge's table lamp.
- Mission suite on the final code: 33/33 (work/v74/suite.txt 31/32 with hospital_holes failing, then the reruns
  suite2.txt hospital rows 4/4, suite4.txt Rip Room rows 3/3, suite5.txt coop_integration + coop_rewind 2/2).
- Suite rows added: riproom, rip_holes, coop_jumps_rip.

## 4. Performance (NOW standard; work/v74/perf_pc.log, perf_phone.log)

PC (Forward+, High, 1920x1080; fps median / 1% low / worst ms / draws):

| Place | PC | Phone mode (gl_compatibility, 1600x720, quality 0) |
|---|---|---|
| jump hosproof | 332.8 / 156.0 / 7.2 / 37 | 442.1 / 172.8 / 8.4 / 93 |
| jump louie | 242.1 / 121.4 / 10.5 / 218 | 308.2 / 120.1 / 9.6 / 206 |
| jump riproom | 272.0 / 132.8 / 7.9 / 135 | 447.0 / 177.1 / 7.9 / 133 |
| jump ripstack | 253.7 / 129.9 / 8.7 / 102 | 444.0 / 167.7 / 8.7 / 122 |
| jump ripgallery | 276.2 / 132.3 / 7.9 / 64 | 477.8 / 172.7 / 6.6 / 99 |
| jump rip2 (runners live) | 242.8 / 127.2 / 8.5 / 290 | 444.0 / 162.7 / 9.6 / 136 |
| jump riphall | 258.6 / 126.9 / 8.3 / 190 | 399.0 / 159.0 / 19.5 / 160 |
| jump rip3 | 272.1 / 140.2 / 9.3 / 103 | 428.1 / 164.0 / 7.9 / 119 |
| jump ripmez | 285.5 / 146.1 / 7.4 / 51 | 470.4 / 187.1 / 9.1 / 97 |
| jump rip4 | 265.7 / 137.5 / 11.1 / 133 | 400.6 / 159.2 / 9.6 / 137 |
| jump ripdive | 241.2 / 126.9 / 8.3 / 36 | 480.3 / 186.6 / 7.4 / 93 |
| jump rip5 | 271.1 / 140.3 / 9.2 / 78 | 452.9 / 169.5 / 8.0 / 106 |
| jump riptop | 266.5 / 143.9 / 24.7 / 101 | 439.8 / 30.0 / 33.7 / 109 |

riptop's long frame is the run ending there (the results screen), not play. These were measured before the last
lighting pass (more fill lights on floors 1, 3, 4 and 5; soft-falloff omni lights only, no shadows).

## 5. Text on screen added (all of it, verbatim)

- Objectives (hospital): "Speak to Doctor Louie.", "Listen to Doctor Louie.", "Follow Doctor Louie.", "Wait while Doctor
  Louie opens the door.", "Listen to Doctor Louie." (the flare's "Fire the flare to signal for help." removed).
- Prompt: "E • Speak to Doctor Louie" (the flare's "E • Fire the flare" removed).
- His call: "Doctor Louie / Hey! Up there! Don't fire that flare!"
- His talk (`LOUIE_TALK`): "You don't want to call for the chopper." / {P}: "Who are you?" / "Louie. Doctor Louie." /
  "The government is planning to decimate this part of the city. It has already been greenlit." / "It's too late now." /
  {P}: "Then how do we get out?" / "There's a secret entrance. Follow me. I'll show you the way."
- At the door (`FOREST_TALK`): "This is the Rip Room." / "By the end of the Rip Room there will be an exit leading to a
  forest. Find your way there." / "Escape there for the mean time and survive. The forest has plenty of fruits and clean
  water."
- Name over his head: "Doctor Louie".
- Board: "Davao Central Laboratory", "Through Doctor Louie's door. Next: the Rip Room."; loading title "The Rip Room";
  steps "Putting the hospital away", "Letting go of the hospital", "Building the Rip Room", "Loading the Rip Room".
- Rip Room objectives (`STEPS` in riproom.gd): "Climb your way up and out of the first room.", "Find the key somewhere
  in this room.", "Climb up to the hallway at the top.", "Find the door the key opens.", "Through the door, and up.",
  "Find your way up and out of this room." (floors 3 and 4), "Climb to the door at the top."
- Prompts: "E • Take the key", "Locked.", "E • Try the key", "Not this one."
- Mission objective lines (fallbacks) "The Rip Room." and the end "The Rip Room, floor 5 of 7" (also the results
  screen's title, END_TITLE; was "The flare is up over the hospital").
- Debug only: the jump and teleport names in section 2.
- Release notes: tools/release/notes/0.73.0.md.

## 6. Build and publish (2026-11-27)

- Version 0.73.0 (export_presets.cfg: Windows file/product version, Android version/name 0.73.0, code 73; project.godot).
- Windows: tools/export_windows.py (world meshes and boot manifest re-baked first): builds/windows/Interior.exe (109 MB)
  + Interior.pck (1548 MB), Sleep-0.73.0-windows.zip (1657 MB); the EXE's start-up: menu frame at 20.6 s, exit 0
  (work/v74/export_windows.log). The EXE jumped straight to riproom, rip2 and rip4 (`--coop-jump=... 
  --coop-jump-capture=`): work/v74/exe/.
- Android: `--headless --path game --export-debug "Android" builds/android/Interior.apk` (861 MB, verified by the export).
- Published (standing order: build = publish): `publish.py stage --notes tools/release/notes/0.73.0.md`, `upload` (25 new
  chunks, 0.05 GB), `activate` (0.73.0 live in every launcher; release.json reads 0.73.0), `apk` (served length matches
  the build), `site` (79 files). Log: work/v74/publish.log.
- Not done: git commit (not asked).

## 7. Not done / open

- Floors 6 and 7 (the owner's next session), and the exit to the forest after them. The door at the top of floor 5 is
  shut; reaching it with everyone ends the run for now.
- The runners use the infected's existing run clip at their faster pace (their legs read a little slow for 4.5 m/s).
- Squad AI cannot climb: at the climbs they fall behind and catch up the usual way (teleported behind the leader when
  32 m behind or stuck 5 s, and gathered at every shutter).
- No physical phone: phone numbers are this PC on the phone renderer.
