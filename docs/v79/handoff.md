# 0.78 handoff (in progress): Rip Room jump freeze fixed, zombie attack variety, ARPG inventory, modular gear, weapons screen

Owner (2026-11-29): attack animation variations for every kind of infected (normal to specials); fix the freeze when
jumping Map/Missions from the Rip Room; a Diablo / Torchlight 2 style inventory (Head, Body, Shoulder, Lower body, Feet,
32 places); modular player models wearing the gear and always a black backpack; a Weapons screen with rotatable 3D
weapons and attachments that really fit (right-click or drag, compatible weapon + mount glow and pulse green, snap,
animated), very detailed figures (fire rate, recoil H/V, reload, magazine, damage, spread...), attachment effects in
green on hover and drag. Work and pictures: work/v79/ (ripout/, ui/, attacks/, gear/).

**Paused 2026-11-29 ~09:45 at 90% of the 5-hour usage window (resets ~13:50).** Both Blender helpers were stopped.
Nothing is exported, published or committed yet. Everything below compiles (`--check-only` clean) after
`godot --headless --path game --import`.

## Second session (2026-11-29, afternoon): the inventory and weapons screens finished, with pictures

The owner asked for screenshots while the two screens were worked on (sent: work/v79/ui/r2 "before", r4, r7, r8,
boots_before_after.png, gear_doll.png), then said the boots looked "so wide" in the pictures and when worn.

- **Item pictures.** tests/bake_item_icons.gd renders every item from its own model into res://assets/ui/items/<id>.png
  (256 px, see-through, orthographic, framed from the mesh points, a jacket's sleeves dropped from the T pose) and every
  weapon into weapon_<id>.png (all 25 in InteriorArsenal.WEAPONS). Run it rendered, then `--import`. The cells already
  drew `InteriorItems.icon()`; the carried-weapon cards now draw the gun's picture too (weapons_page.gd `_WeaponCard`).
  Gotcha: read the picture only after 3 process frames + 3 frame_post_draw, or it has the last item's framing.
- **Attachment models.** tools/blender/story/build_attachments.py (13 GLBs into game/assets/models/attachments/,
  ~10 s for all): red dot (clamp, housing, see-through lens, glowing dot), holographic (hood, two panes, red ring),
  4x scope (rings, bell, turrets), suppressor, compensator (ports), muzzle brake (open baffles), choke (knurled, ported),
  vertical / angled foregrips, extended magazine, magazine coupler (second magazine + clamps), shell carrier (5 shells),
  recoil pad. Origins follow gun_mounts.gd, so the stand-in shapes are no longer used.
- **Viewer lights.** inventory_ui.gd `_stage(neutral)`: a dim studio sky for reflections only, softer key, stronger rim.
- **Leader lines** go to the near side of the body (`LINE_TO`: whichever arm / thigh / foot is on the slot's side).
- **Boots.** They were fitted round all 19 bodies' shoes and every trouser hem (buckets). build_gear.py now shapes footwear
  on the bare leg (`refs` = the base body for the feet slot), gives it a rounded toe box (`toe_box`: the front pulled onto
  its convex hull), evener leather; gear.json carries `covers_below` (BOOT_TOP: combat .245, work .195, high-tops .15,
  rubber .40). gear_dress.gd `_cover` / `_trim` cut out of every other skinned mesh on the rig (the body with its own
  shoes, trousers worn as gear) the triangles wholly under the collar less 1.8 cm in the rest pose; a trimmed copy is
  kept per mesh and height (2.3 ms once per mesh; the copy has no automatic mesh LODs), and taking the boots off puts the
  whole mesh back. Riot leg guards rebuilt over the new boots.
- **The 13 missing gear pieces** (build_gear.py, second batch, ~85 s for all): beanie (folded cuff, ribs), hard hat
  (brim, ridges), tactical helmet (high cut, rails, shroud, counterweight), riot helmet (visor, hubs), leather jacket,
  field jacket (4 pockets), plate carrier (plates, cummerbund, straps, pouches), riot chest guard (plates, straps,
  rivets), leather / riot / tactical / scrap shoulder guards (weighted along the arm: `pauldron_weights`, a copied skin
  left them out like shelves), the black backpack (straps). All 23 + backpack now in gear.json.
  tests/gear_doll_views.gd: four whole outfits on the inventory's survivor, front / three-quarter / back.
- **Fixes:** session.gd held the survivor still only for menus/chat/debug: now also while the inventory is open
  (`_inventory_open`); a drag lets go where it last was (`_drag.at`); the attachment slide tweens hold the piece weakly
  (no more "Lambda capture was freed"); inventory_views waits in time for the slide-outs. 17/17 checks pass.
- **Phones:** a BAG round button beside CHAT (squad game only) sends I.
- rip_jumps_out `restart` expectation fixed (inside the Rip Room it is an in-place jump to its start, not a rebuild);
  rip_jumps_out and inventory_views are rows of tools/run_mission_suite.py now.

Strings added this session: "BAG" (phone button). No other on-screen text.

**Mission suite (work/v79/suite):** 38/40. `coop_rewind` failed: a stepped jump starts `call_deferred`, so a rewind's
replay saw `stepping` false, did not wait on `jumped`, and its follow-up (`go martfront`) was refused "A jump is under
way." mission.gd now sets `stepping` before deferring (`debug_jump_stepped(id, place, claimed)`): coop_rewind 38/38.
`coop_heavyarm` ("a drum in his lane went up on him") passed 49/49 twice run alone; under the suite's load his charge
stalled ("walled") short of the drum. heavyarm.gd's crash line now says what he ran into, for the next time.
Version 0.78.0 (project.godot, export presets, Android code 78).

**Builds (not published):** `python -I tools/export_windows.py`: builds/windows/Interior.exe 109 MB + Interior.pck
1573 MB, Sleep-0.78.0-windows.zip 1682 MB; the EXE's start-up report reaches the menu (files read 14.4 s, first frames
at 25.0 s). Android: `--export-debug "Android" "A:/3rd Harmonik/interior/builds/android/Interior.apk"` (874 MB); the
output path must be absolute (a relative one is taken inside game/ and the export fails).

## 1. Rip Room jump freeze: FIXED (code), to verify in the EXE

Root cause: `InteriorZombieNav.forget_box` (scripts/zombie_nav.gd) visited every possible 0.3 m cell of the box; the
Rip Room's box (90 x 130 x 430 m) is ~52 million places: **4,706 ms in one frame** whenever the Rip Room is built
(behind Doctor Louie's board in play, and in every debug jump or rebuild that passes it: from inside the Rip Room every
jump back / map jump into a put-away place rebuilds and replays stages 0-19). Outer Street's box: 1,152 ms. Now it walks
the known cells when that is smaller: **54 ms / 36 ms**, same cells dropped (tests/jump_profile.gd `--step=19|16`).

Also: cross-chapter debug jumps from the menu and a rewind's replay now step **one stage a frame** behind a jump
screen on every game (mission.gd `debug_jump_stepped`, `stepping` pauses the host tick, `jumped` signal; session.gd
`jump_screen` / `jump_screen_done` RPCs; `_rewind_jump` awaits it; board catch-up waits while stepping;
`debug_command(id, line, stepped)` — the debug menu passes true, tests keep the old one-frame path).
Strings added: "Stage %d of %d", "Ready" (jump screen caption), "Jumping to %s...", "A jump is under way.".
Test: tests/rip_jumps_out.gd (every jump out of the Rip Room: forward, back same stage, back a chapter, back, restart,
map jumps open / put away / far). Headless all pass except `restart`, whose expectation was wrong (restart at the houses
is an in-place forward jump). Still seen in a rendered rebuild out of the Rip Room: 210 engine errors
"BUG, indexing did not unpair geometries from light" during the scene teardown (interior.gd `_restart`); compare with a
rendered rebuild from the hospital (`--coop-jump=lucky --coop-then=jump mart`) — that comparison run was void.
Flag added: `-- --coop-then=<cmd>|<cmd>` (interior.gd) runs debug commands through the debug menu after a `--coop-jump`.

## 2. Zombie attack variety (code done, clips half made)

- figure.gd: `attacks` / `menace` per figure; a blow (`_start_swing`, `_swing_on`) plays a whole clip and lands at
  the clip's contact moment (`attack_facts()` from res://assets/characters/zombies/zombie_attack_anims.json, the old
  clips' times in `OLD_HITS`), a lunge steps in, a stun cancels it; between blows the short dual_1/2/3 grabs; never the
  same clip twice (`pick_clip`, which skips clips the library does not have, so it works before the new file lands).
- mission.gd `attacks_for(kind)`: town / students / staff / lab / runners / Berserker sets (ATTACKS_*), MENACE_*.
- heavyarm.gd: MELEE table, five blows (boss_sweep, boss_slam, heavy_hammer, heavy_backhand, heavy_stomp).
- lucky.gd: SWIPES table (lucky_swipe, lucky_backhand, lucky_lunge, lucky_double), per-clip hits and reach.
- zombie.gd `_load_shared`: merges every clip of zombie_attack_anims.glb into the shared library.
- **Left to do:** the helper (tools/blender/human/attack_clips.py, build_attacks.py) iterated the 10 town clips
  (sheets in work/v79/attacks/sheet_atk_*.png, clips.json) but never exported game/assets/characters/zombies/
  zombie_attack_anims.glb; its last note: fixing straight arms and torso clipping. Not made yet: bz_pounce_rake, bz_bite,
  bz_double_swipe, lucky_backhand, lucky_lunge, lucky_double, heavy_hammer, heavy_backhand, heavy_stomp. Then copy
  work/v79/attacks/clips.json to game/assets/characters/zombies/zombie_attack_anims.json and run the berserker /
  heavyarm / riproom / hospital suite rows.

## 3. Inventory (code done, tested rendered)

scripts/inventory/: items.gd (InteriorItems: 22 gear pieces, 13 attachments, rarities, rolls, `apply` to weapon
profiles, `weapon_rows`), inventory.gd (InteriorInventory: bag 32, worn, attached per weapon id, user://inventory.json,
starter kit), inventory_ui.gd (InteriorInventoryUI: I / Tab, blurred backdrop, rotatable survivor with leader lines to
the five slots + locked Back slot, bag 8x4, Sort, details + Wear / Take off / Fit to a weapon / Drop, tooltips with
green/red comparison, drag & drop with green pulse, drop out of the window = on the ground), item_cell.gd, item_tip.gd,
weapons_page.gd (carried weapon cards with mount pips and green "what it would do"; turntable viewer drag/zoom/
auto-turn, mount markers, green ghost + pulse on hover/drag, slide-in with overshoot, muzzle devices screw on, click +
green ring; mount row, right-click to take off; 14 figure rows with bars, sodium tick = bare weapon, green/red preview;
attachment list with effects), gun_mounts.gd (mounts from sockets + mesh; stand-in shapes until real models),
gear_dress.gd (gear meshes onto any Skeleton3D, hair hidden under head pieces, backpack always), loot_view.gd.
Wiring: interior.gd makes them; gun.gd `profile_of` applies attachments + gear, `refit`, `reload_rate` (reload timeline
and pistol arms speed), `ads_spread`, `_fit_view_attachments` (attachments on the first-person gun, an optic takes the
sight line); session.gd `send_gear`/`gear_report` (team[id].gear, armor, bag_full), bots get gear, avatars dressed,
`give_item`/`got_item`/`drop_item`; mission.gd drops "gear:<id>:<r>:<seed>" / "attach:<id>" (kills 7%, specials 22%,
boss_loot 3 on Heavy-arm / Lucky death, map caches 30%), prompts, pickups, `armored` (armor/(armor+200)) on all infected
blows (mission, berserker, heavyarm, lucky); player.gd `gear_speed`. assets/models/attachments/mounts.json written by
tests/gun_mounts_dump.gd. boot_manifest EXTRA_DIRS += attachments, ui/items.
Test: tests/inventory_views.gd (rendered, pictures to work/v79/ui): 15/17 passed first run; the two fails fixed
since (stand-still hold in `_process`; detach captured the weapon id across a weapon switch) — re-run it.
Pictures sent to the owner: work/v79/ui/01_inventory.png, 06_attachment_hover.png.

**Left to do (after the second session):** check mount placement on the 21 named guns (many long guns have no `mag`
mount found; the AR-15 and pump are right); lobby preview wearing gear; the zombie attack clips (section 2); a perf sweep
with gear on the squad (trimmed meshes carry no automatic LODs); publish with the next "build it".

Strings added (report to the owner): tabs INVENTORY, WEAPONS; BAG, SORT, "%d / %d"; slot names Head, Shoulder, Body,
Lower body, Feet, Back; ARMOR, "Damage taken -%d%%", Move speed, Reload speed, Recoil control, Aim speed; "Nothing
picked"; WEAR, TAKE OFF, FIT TO A WEAPON, DROP; "Drop on the ground"; hints "Right-click to wear / take off / fit to a
weapon", "Right-click to fit · drag onto a weapon"; rarities Common, Uncommon, Rare, Legendary; "Attachment · <mount>",
"Against worn: %s", "The same", "+%d Armor (rarity)", "Fits: ..."; CARRIED, FIGURES, ATTACHMENTS IN THE BAG, "None in the
bag", "No weapons carried", "Does not fit this weapon", "%d fitted", mount names Optic, Muzzle, Underbarrel, Magazine,
Stock; the 14 figure names; "Bare weapon", "As fitted", "Attachments and gear", "With %s", "Better when higher/lower";
all 22 gear and 13 attachment names (items.gd); "Your bag is full (%d).", "E • Take <item> (<rarity>)".
