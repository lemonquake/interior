# 0.82 handoff: every sight and scope fixed, and the new guns

Owner (2026-11-30), with a screenshot of the AR-15's red dot as a solid black disc: "idiotic. trash!! how many trash
sights are in this game? scan through them and fix all. fix all iron sights and scopes and rebuild both exe and apk".
Then: "additionally, create more guns. 10 new automatic rifles, 10 new SMGs including Uzi, 3 new Shotguns, 3 new
Sniper bolt action, 3 new Semi-auto Snipers". Then, of the Talon P90: "idiotic sight/scope".
Work, logs and pictures: work/v83/ (sights/before, sights/pass1..4, measure/, look/).

## 1. What was wrong (the scan: tests/sight_views.gd, 59 views, 45 failed before)

Every weapon was put on its sights and pictured from the eye, with iron sights and with each optic that fits it
(work/v83/sights/before, before_iron.jpg). Faults, all of them systemic:

- Optics (red dot, holo, 4x): the eye line was `base + a guessed height`, 3.5 cm behind the optic's middle, so the
  eye sat in or right behind the housing. The red dot's housing was a closed cylinder (its glass inside solid metal:
  the owner's black disc); the glass material was a dark tint at 32% (two panes: ~54% dark); the "red dot" was a
  0.7 mm bead on the front glass, only on the line from one eye position. The 4x scope put the eye inside its tube.
- Iron sights on the long guns: the line was process_guns.py's guess (the top of the receiver less 8 mm, 2 cm ahead
  of the grip), never the real notch and post: the eye looked into rear sight blocks, receivers and built-in optics.
- Pistols: every pistol used the Glock's two points (the top of the slide), so the eye was 4-6 mm under the sights of
  the other models and looked at the back of the slide.
- Models with no sights to aim over: the Corsair M4 (flat-top, no irons), the Talon P90 (a tall rail riser in front
  of the eye), the Pump 12 (no bead). The GTK-44, Hornet MP9 and Auger A3 carry built-in reflex sights whose glass is
  part of the gun's texture (dark) and had no reticle.

## 2. The fixes

- tests/sight_measure.gd: each model made solid (its triangles; glass left out per triangle by its texture's alpha)
  and looked at from the eye along the bore by a grid of rays 0.5 mm apart. The highest ray that passes the rear sight
  and stops on something in the front part of the gun is the front post's tip; the line runs over it, parallel to the
  bore. Glass on top of a gun big enough to look through is a built-in sight's window (the eye goes to its middle).
  Writes game/assets/models/guns/sights.json; `--pics=<dir>` draws each gun from behind and from the side.
- game/assets/models/guns/sights_hand.json: hand settings over it (`back` eye relief, `y`, added `parts`, `cut`,
  `fixed_optic`). scripts/gun.gd `sight_spec(id)` merges the two.
- scripts/gun.gd: long guns take the measured line (height and side; the weapon stays where it was along the bore);
  pistols take their own points (`_p_rear`, `_p_front`, used everywhere PISTOL_REAR/FRONT_SIGHT were).
- Optics: the eye comes level with the middle of the glass on the optic's own axis (`OPTIC_EYE`), the weapon stays
  where the iron sights hold it, unless the eye would be closer to the glass than `OPTIC_RELIEF` (19 cm red dot and
  holo). The glass and the modelled reticle are swapped for scripts/optic_lens.gdshader: clear glass with a faint
  rim coating, and the reticle thrown out to infinity (drawn where the eye's ray is parallel to the sight's axis), so
  the dot sits on the drawn sight line (where rounds go) from any eye position. Sizes are shares of the picture's
  height via `lens_k` (set each frame from the view lens; PROJECTION_MATRIX read 0 in this shader).
- The 4x scope goes into the scope view like the sniper rifles (items.gd attachments can now `set` figures:
  scope, scope_min/max 4, chevron reticle).
- tools/blender/story/build_attachments.py: `sleeve()` (a hollow tube); the red dot's housing and hood are hollow
  now; the glass is light. build_ar15.py: the AR-15's flip-up sights are parts of their own on hinges
  (`ar15_rear_sight`, `ar15_front_sight`) and fold flat under an optic.
- Added sights (`_add_sight_parts`, in the gun's finish): the Corsair M4's flip-up rear aperture and front post, a
  front blade with a bead on the Pump 12 and the Ironside M37, a white dot on the Glock's front post.
- Built-in windows (GTK-44, Hornet MP9, Auger A3): a pane behind the glass draws the dot; the GTK-44's glass texels
  were lightened (gtk44_Image_0.png, backup in work/v83/backup); the GTK-44 and the Hornet no longer take a rail optic
  (items.gd NO_MOUNT; one already fitted goes back into the bag, inventory.gd `_load`).
- Talon P90: its rail riser is cut out of the view model (`_cut_box`) and it always carries a red dot on its lower
  rail. The Vex revolver's loose see-through piece over the gun (brought into view by the corrected line) is cut too.

## 3. Checks

- tests/sight_views.gd (rendered): `--hip` also pictures each from the hip. Fails a view whose band over the middle
  is covered (iron sights), whose glass is covered (optics) or whose line is drawn more than 3 px off the middle.
- tests/aim_alignment.gd 11/11, tests/gun_integration.gd 42/42. tests/arsenal_integration.gd: counts updated for 54
  weapons; "both are driven back" (the T shove's distance) fails before and after this run's changes and with
  `--no-still-skip` too: an older regression to look at (front 0.08-0.30 m, behind 0.02-0.09 m; wants > .3 / > .2).
- Final pictures: work/v83/sights/all_sights_after.jpg (every gun on its sights), sights_before_after.jpg.

## 4. The 29 new weapons (owner: 10 automatic rifles, 10 SMGs with the Uzi, 3 shotguns, 3 bolt and 3 semi snipers)

Models found, cleaned and vetted by a helper run (work/v83/newguns: manifest.json, sheet_*.jpg; tools/assets/
fetch_guns.py, tools/blender/story/process_guns.py SPEC + gun_overrides.json, credits in
game/licenses/THIRD_PARTY_MODELS.md "0.83"; all CC BY 4.0 except the VSS, CC0). In scripts/arsenal.gd ("0.82: the new
weapons"), stats from the manifest (the VSS's flash 0 made .6). Names shown in game (invented in the arsenal's
style, the Uzi as asked): Harrier G36, Clarion F1, Warden ACR, Rampart 416, Lancer L-58, Kestrel K-12, Bulwark G3,
Osprey FNC, Stormcrow OC-14, Vulture VHS-2, Uzi, Wasp U-45, Mamba M-10, Stinger MP7, Drummer T-28, Volkov PP-41,
Scorpio V-61, Raptor MPX, Eisen MP-40, Jackal E-3, Bruin SG-12, Cyclone AA-12, Ranger 87, Glacier AWM, Sentinel M24,
Jaeger K98, Marshal M110, Whisper VSS, Vigil G28.
- mounts.json re-measured for all 54 (tests/gun_mounts_dump.gd); sights.json likewise.
- Built-in optics with painted glass (AK-12, AA-12, UMP's EOTech) are cut away and ours stand where they were;
  the carry-handle guns (FAMAS, Groza, VHS-2) carry an optic on the handle; `optic_at` moves the optic mount for the
  weapons screen and the hands alike (gun_mounts.gd `_optic_by_hand`). The ACR's misaligned flip-ups are replaced by
  ours. Flip-up rear sights in an optic's way fold away under one (`optic_cut`: 416, MP7, MPX, Viper).
- Wartime models (Thompson, PPSh, MP40, Kar98k) and flat-coloured ones (G36, MPX, Saiga, AA-12, M110) are as the
  helper found them; see its notes in the manifest.

## 5. On-screen text added

- The 29 weapon names above.
- "Scope %dx. Shift holds your breath." for a fixed-power scope (the existing line without its mouse-wheel half).

## 6. Gotchas

- The rendered capture (tests/sight_views.gd) must shut this computer's input out (`set_disable_input`, no focus):
  the owner's mouse moved the camera mid-run once and half the views were of the wrong room.
- `PROJECTION_MATRIX[1][1]` read 0 in the lens shader's fragment(): the lens scale is passed as `lens_k` instead.
- Downloaded models put glass inside one see-through texture atlas: sight_measure.gd tests each triangle's texel
  alpha. The helper's re-exports write JPEG textures, so new guns' glass is opaque: cut it, don't rely on it.
- Long-running checks from the Bash tool: start them as their own process (PowerShell Start-Process) and wait on a
  file; a background shell with a 10-minute limit would have killed the suite.

## 7. Build and publish (2026-11-30 04:06-04:14)

Owner: "scrap that. build and publish now" while the mission suite was running: the suite and the perf sweeps were
stopped unfinished (work/v83/final/STATUS.txt) and the ship ran (work/v83/finish_820.py --ship): Windows EXE + PCK,
Android APK, publish stage/upload/activate/apk/site. 0.82.0 is live.
Not done because of that: the mission suite, the PC and phone perf sweeps, and a last capture of the Ranger 87's and
the Gausser's added front blades (made like the Pump 12's, which were checked). A suite test had changed the player's
saved bag when it was stopped; it was put back from work/v83/backup/inventory.json (taken at this run's start).
