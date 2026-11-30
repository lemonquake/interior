# 0.83 handoff: how the squad holds, fires, works and reloads every gun

Owner (2026-11-30), with four reference pictures of a man aiming a pistol (standing, walking, squatting, kneeling):
"research deeply about Gun holding poses and Gun firing animations where the holder has animations on gun recoil and
impact then do a comprehensive implementation. I wanna see this to all the player models and the players should be
able to see each other firing and doing proper poses. The current animations are way way way too off ... then publish
all". Then: "this just doesnt apply to handguns, but for all guns and all types of guns have different poses and
animations". During the run: "the shotgun is upside down when the player is holding it!! also, show the actual
inserted attachments if any"; of the crouched handgun (a deep two-footed squat): "IDIOTIC ... SEE THIS REFERENCE"
(a picture of a low crouch, right leg folded under), then "his other leg must be kneeling".
Work, renders and logs: work/v84/ (before/, r1..r6/, final/, sent/).

## 1. What was wrong (work/v84/before_sheet.jpg, before_crops.jpg)

- Every squadmate showed an AR-15 or a Glock whatever they held: the team table only had `rifle: bool`
  (session.gd `a.carry(p.rifle)`); a shotgun or sniper rifle showed as the Glock.
- The 0.75 pose put the rifle at chest height with the stock under the armpit, the head upright and the arms folded
  (the gun 0.30 m ahead of the chest, not in the shoulder); the pistol was held close in like a phone. No stance: the
  legs stood straight. Crouched, the clips' crouch-walk played in place.
- Shots: one flash per team update (20 a second), so an SMG's bursts merged; the flash was a light at a fixed point
  in front of the figure, not at the gun. The flinch was random in direction.

## 2. The research (a research agent, sources in its report kept here)

Stances (isosceles: feet ~0.38 m, soft knees, arms nearly straight with 10-20 deg of bend, gun at eye height; Weaver:
hips ~45 deg, support elbow bent and down, push-pull; carbine: butt in the pocket under the collarbone, cheek weld,
firing elbow ~45 deg down, support hand under the handguard or C-clamp; battle rifle: more upright, stock higher;
pump gun: aggressive forward lean, push-pull; bolt rifle: upright, firing elbow high; low ready ~45 deg down, Sul
muzzle at the ground); kneeling (right knee down, left shin vertical, weight on the right heel); recoil (Smith 1991, a
.308 standing: impulse 24-35 ms, rifle 0.10 m back, 4.1 deg lift, shoulders turned 5.2 deg; free recoil 3.4 ft-lb 9 mm,
~5 5.56, ~17 .308, 23-30 12 ga, ~40 .338, 70-83 .50 BMG; peaks at 40-60 ms); engines (CryEngine's spring recoil with
a strong first shot, Kinemation's per-shot curves with alternating roll, spring stiffness/damping); actions after a
shot (pump started in the recoil, bolt lift/back/forward/down with the cheek kept on the comb); reloads (revolver:
cylinder out, muzzle up, ejector, muzzle down, speedloader); hit reactions (upper-body additive, ~0.3 s light, ~0.7 s
heavy, chest 6-12 deg away, head 4-8 deg, gun 5-15 deg off line, IK pulls it back); the usual faults (floating support
hand, no torso follow on pitch, stock off the shoulder, T-rex arms, recoil only in the hands).
Sources included: ammunitiontogo.com/lodge (isosceles, Weaver), thearmorylife.com (Weaver, AR ready positions),
everydaymarksman.co (rifle and kneeling positions), blog.primaryarms.com (C-clamp), resources.mossberg.com
(shotgun push-pull), open.uct.ac.za (Smith 1991 recoil measurements), cryengine.com docs (recoil spring),
kinemation.gitbook.io (recoil curves), shootingillustrated.com (bolt running), gundigest.com/revolverguy.com
(revolver reloads).

## 3. What was built

- **scripts/coop/gun_holds.gd** (new): fifteen families (pistol, machine_pistol, hand_cannon, revolver, smg_compact,
  smg, rifle, battle_rifle, pump, lever, break, auto_shotgun, bolt, bolt_heavy, dmr) and every weapon's family
  (FAMILY_OF); each family's hold, stance, blade, lean, cheek, elbow, feet, ready, recoil spring [rise, back, chest
  rock, rate, damping, climb], action after a shot, reload style, weight. Per weapon: its own kick (punch.x over its
  mechanism's), bullpups (BULLPUP), top magazine (P90), magazine in the grip (Uzi, MAC), charging handle side
  (CHARGE), hand-set sockets where a model's are wrong (SOCKETS: the Bastion's grip and handguard). index_of/id_at
  (the weapon in the act), att_bit/att_ids (the attachments).
- **scripts/coop/squad_pose.gd** (rewritten above the 0.75/0.79 vault, roll and hang, which are kept):
  - the gun placed first, both hands pinned to it (two-bone IK); the carried gun hangs off the skeleton now (not the
    hand), so the right hand can leave the grip for a bolt or a lever (`_place_gun`; `--no-squad-pose` keeps the old
    hand attachment);
  - long guns: the butt at the shoulder pocket (POCKET from the right shoulder joint, the shoulder shrugged), the bore
    along the look; down the sights a small solve (`_weld`) bends the neck and cants the head over the stock until the
    right eye is on the sight line (the line the owner's own eye uses: sights.json / sights_hand.json, or an optic's
    glass), the butt sliding up to a few cm in the pocket for the rest (lower for a tall optic: a chin weld);
  - handguns and stockless SMGs: the rear sight on the line from the eye, `arm` out, held to both arms' reach;
    Weaver for the revolver and the Eruption .50;
  - ready: long guns butt in the shoulder, muzzle down and a little in; handguns low ready; running, long guns across
    the chest, handguns in at the chest muzzle down (Sul); put away, long guns slung on the back, handguns holstered;
  - legs: standing still the family's stance; crouched and still a kneel (right knee down, left foot ahead) for every
    gun (the owner's call; the deep squat is kept in the code at weight 0);
  - recoil: damped springs per shot (rise about the butt or the wrist, back, chest rock, collarbone push, yaw, an
    alternating roll, the head with the stock), the first shot of a burst the hardest, a burst's climb fought down,
    held to the family's range (`kick`);
  - working: pump (support hand and the stock pump's forend back and home), bolt (right hand up from under the knob,
    back, forward, down, cheek kept), lever; timed by the owner's own stroke (act[13]);
  - reloads by style: magazine (out and dropped, a fresh one from the vest, seated, the charging handle where that gun
    has it), pistol (slide racked), revolver (cylinder out, muzzle up, six cases out, muzzle down, speedloader,
    closed), shells one at a time up into the port (the gun kept upright: rolled over it read as upside down),
    the double-barrel broken open; a plain magazine, shell or speedloader in the hand where the model has none;
  - hit: springs kicked from the attacker's side (chest twisted and pushed, head snapped, gun off line, a stagger in
    the hips), by the health lost.
- **scripts/coop/figure.gd**: `carry_weapon(id)` (the real model; stock ones from their story models),
  `fit_attachments(mask)` (the owner's attachments on the same mounts as the first-person view, gun_mounts.gd),
  `shots_fired(n)` (shots that came together played at the weapon's rate), the muzzle flash at the gun's muzzle (a
  light and crossed additive cards, scaled by family, dimmed by a suppressor), brass and shells thrown from the port
  (a 12-instance MultiMesh per figure, scripted, no bodies), the report at the weapon's pitch.
- **scripts/coop/session.gd**: the act grew to 16: [12] the weapon (index), [13] the pump/bolt stroke (s), [14] speed
  (m/s), [15] attachments (bits); reload clocks in real seconds (an attachment's reload speed); F_ADS (down the
  sights), F_CYCLE. `hurt(id, amount, from)` keeps `team[id].hit` [x, z, amount, count] for the figures' flinch
  (mission.gd, berserker.gd, heavyarm.gd, lucky.gd pass where the blow came from). bots.gd sends the same act.
- **The Gausser Double-Barrel model was upside down** (grip hooking up, fore-end on top, 6.9 deg nose-down):
  tools/fix_gun_orientation.py turned its mesh node 180 deg on the bore, levelled the rib (9.3 deg), and put its
  sockets back on the turned shape; sights re-measured (sights.json), sights_hand.json's bead moved to the new rib
  (y .0255, blade at z -.6), mounts.json's gausser entries re-measured (its old seats dropped). Original kept at
  work/v84/gausser_db.orig.glb. First-person sight check passes (sight_views --only=gausser_db).

## 4. Checks and numbers

- tests/squad_holds_views.gd (new; suite row `squad_holds` runs `--check`): all 54 weapons at the ready and aimed:
  the gun hand on the grip (0.000 m), the support hand on the gun (<= 5 cm), the butt in the shoulder (<= 8 cm) and
  the eye on the sights (<= 4.5 cm): SQUAD_HOLDS ok. Renders: `--ids=...` `--poses=...` `--atts=red_dot,...`.
- tests/squad_pose_bench.gd (gained ads_stance_us and kneel_us): per figure per pose, this PC: ready 60.6 us, aim
  69.1, aimed down the sights in the stance 74.4, kneel 72.2, reload 68.6, vault 56.0 (0.75.1: ~20; part of the rise
  is the gun's own transform now set in the pose, which the hand attachment used to do outside it). Four squadmates
  near: ~0.3 ms a frame; further ones are posed every 2nd-4th frame (figure.gd LOD).
- tests/squad_pose_views.gd (0.75): SQUAD_POSE ok. tests/squad_pose_game.gd (two AI squadmates fighting on Outer
  Street, the real game): aim, reload, kick and flinch all seen, SQUAD_GAME ok (work/v84/game_views).
- Mission suite (work/v84/final_run): 44/45 on the first run (squad_holds failed: the pose's wall-clock step, see
  section 5); after the fix squad_holds, coop_squad, coop_integration, coop_jumps_go 4/4.
- PC sweep (Forward+, High, 1920x1080, 4 squad AI; work/v84/final_run/perf_pc.log, table work/v84/perf_pc_table.md):
  63 places, median 129.8 fps, slowest 70.8-81.9 (the same places as 0.81: Store Road, PILCST floors, the field, Outer
  Street's mart); e.g. courtyard 99.6 (0.81: 94.6), bridge 110.6 (101.2), Store Road 84.1 (84.0), floor 2 74.7 (65.9).
  Worst single frames, on arrival after a jump: Store Road 38.2 ms (0.80/0.81 runs: 33.5/27.9), floor 5 34.7,
  Outer Street plaza 30.1, floor 2 26.0.
- Phone mode (gl_compatibility, 1600x720, Low; perf_phone.log, perf_phone_table.md): 63 places, median 120.8 fps,
  slowest 66.8 (the far bank). Single render-side stalls on arrival: floor 2 234 ms (209 of it rendering, 17.5 process),
  the bridge 177 ms (163 rendering; no infected there, so no shots or muzzle flashes), Outer Street's mart 62 ms; the
  others under 35 ms. 0.81's phone sweep had one-offs of the same kind elsewhere (the far bank 144 ms once).
- tests/model_side_view.gd (new): a model alone from its right side as made and turned over (which way up it is).

## 5. Gotchas

- The town rig: hands have no fingers; a hand's palm is its bone's -Z, the fingers +Y; `weapon.R` is a melee socket
  (the object along the thumb), not a gun grip.
- Godot's CPUParticles3D has no per-particle emit here: the brass is scripted. `Basis.rotated` with a Dictionary-held
  axis printed "axis must be normalized" though it was: use Basis.from_euler.
- A runtime error in a SceneTree test's coroutine leaves the process running forever (squad_pose_game read removed
  fields `recoil`/`flinch`; they are read-only properties again).
- Models: the sockets from process_guns.py are guesses on several (generic mag/bolt; the Bastion's grip on the bore);
  check a model's way up with tests/model_side_view.gd, not by slicing vertices (long barrels have vertices only at
  their ends).
- Renders from tests/squad_holds_views.gd come out 800x450 whatever --resolution says: crop by aspect.
- The pose took its step from the wall clock (0.75's way): under the suite's `--fixed-fps 60` a headless frame is far
  shorter than 1/60 s, so the blends crawled (the first suite run: squad_holds 0/1, the eye 16 cm off). It now takes
  the skeleton's own step (`_process_modification_with_delta`: figure.gd's `skeleton.advance(_anim_acc)`), which is
  also right for a far squadmate posed every 2nd-4th frame. `_process_modification()` (the bench) keeps the wall clock.

- Waiting from the Bash tool: `sleep` returns at once there, so an `until ...; do sleep; done` loop spins out in
  seconds, not minutes. Wait on a long step with the Monitor tool (tail -f STATUS.txt). I stopped the first ship's
  Windows export after ~3 minutes believing it had hung for 40 (STATUS.txt 19:12, corrected there); it was restarted.

## 6. Build and publish

work/v84/finish_830.py (from 0.82's): `--rows a,b --and-ship` (suite rows, perf sweeps, the bag put back, then the
ship) or `--ship` (export_windows.py, the Android export, publish stage/upload/activate/apk/site with
tools/release/notes/0.83.0.md). Version 0.83.0: project.godot config/version AND game/export_presets.cfg
(application/file_version, product_version, Android version/code 83 and version/name): the first ship built
"Sleep-0.82.0-windows.zip" and was stopped before publishing to bump the presets. Progress:
work/v84/final_run/STATUS.txt.
0.83.0 is live (2026-11-30 19:25): Windows EXE + PCK (builds/windows, Sleep-0.83.0-windows.zip; the EXE's start-up
report reaches the menu at 27.8 s, no script errors), Android APK (builds/android/Interior.apk, 915 MB, version code
83), launcher update activated, APK and site published.

## 7. Open

- First person: the Bastion's grip_r/grip_l sockets in its .glb are still wrong (the third-person hold overrides
  them); the mag-fed shotguns (Bruin, AA-12) reload shell by shell in first person (the third person follows).
- Squadmates hold their weapon's base model plus fitted attachments; first-person-only touches (a built-in sight cut
  away under an optic, the lens shader on optic glass) are not on the third-person model.

## Screenshots sent

| File | What |
|---|---|
| work/v84/sent/fixes.jpg | Gausser right way up, upright shell reloads, the first crouched handgun (squat) |
| work/v84/sent/attachments.jpg | red dot, suppressor, vertical grip, extended magazine on four squad guns |
| work/v84/sent/handgun_kneel.jpg | crouched handguns kneeling (right knee down) |
| work/v84/sent/families.jpg | the final set: every kind's aim, the strokes, kneels, carries, reloads, hit, slung |
