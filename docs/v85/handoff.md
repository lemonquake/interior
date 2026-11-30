# 0.84.0 handoff (2026-11-30)

Owner asked (two screenshots of the laboratory catwalk's ladder): "The ladder in Doctor Lucky don't have a proper hole
and it's blocked by something even though the players can get through. Also, make Dodong Sikma run and the players
should follow him. And let the Students and Maam Teves disappear in the Outer Streets stage. Make Doctor Louie Run.
then republish". Work dir work/v85.

## 1. The roof hatch (hospital_world.gd `roof()`)

The catwalk ladder's hole in the laboratory roof (x 13.5..14.5, z 34.6..35.8, hospital-local) was open in the slab,
but `roof()` drew the hatch's lid shut over it: a 1 x 0.1 x 1 m plate at LAB_ROOF + .05 with no collider. That is the
"something" in the screenshots. Now the lid stands open on its east hinge, leaning 12 degrees back (solid), with a
stay, a steel lip round the opening (drawn only), and the ladder's rails carried 1.1 m over the roof as grab rails.
Views: work/v85/hatch (tests/rip_views.gd with work/v85/hatch_spots.json, jump hosproof).

## 2. Dodong runs (mission.gd `escort`)

DODONG_RUN 4.2 m/s with the `run` clip (crouch_walk at 1.55 under the fallen roof, as before). He follows
`_dodong_friend()` (the nearest human on their feet, the squad AI only with no human up): holds up and turns back to
them at DODONG_WAIT_AT 12 m, runs on under DODONG_GO_AT 7 m (`_dodong_waits`). He turns into each leg over a moment.
Warren leaves open at 3.6 m ahead of him (was 2.15). tests/escort_views.gd renders him running (work/v85/escort).

## 3. Ma'am Teves and the students (mission.gd `people_gone`)

`people_gone()` = flags.outer_built or flags.bridge_out. outer_built is set when the squad leaves PILCST's rear-gate
board (`start_outer_street`) and by the debug jumps into Outer Street (`_settle`), so the board's "with Ma'am Teves
and her students (n of 5)" still counts them. Every peer frees them in render; escape `_ensure_people` and the host's
`_move_people` stop there. Tests: outer_street_walk now checks they are gone; coop_jumps checks it at every jump from
stage 16 (the "with the squad" check stays for 13-15).

## 4. Doctor Louie (hospital_louie.gd)

LOUIE_RUN 4.6 -> 5.4 m/s (the run clip is made for 5.62: at 4.6 its legs turned over faster than he went, a jog on the
spot), the last stretch to the panel 2.2 -> 3.2 (run clip), and two marks for waiting: holds past LOUIE_WAIT_AT 16 m,
off again under LOUIE_GO_AT 9 m (`_louie_holds`; one mark at 14 m had him stop-start behind a walking player).
hospital_check: "Doctor Louie runs ahead (run clip true, up to 5.4 m/s)".

## 5. Checks

Targeted rows 10/10 (work/v85/suite1): dodong_escort, dodong_escort_fight, coop_integration, coop_jumps_outer,
coop_jumps_hospital, hospital, hospital_holes, outer_walk, outer_walk_mart, spawns_hospital. Full suite, perf sweeps,
exports and publish: work/v85/finish_840.py --and-ship, progress in work/v85/final_run/STATUS.txt.

Version 0.84.0: project.godot, export_presets.cfg (file/product version, Android code 84 + name). Release notes
tools/release/notes/0.84.0.md.

## Screenshots sent

| File | What |
|---|---|
| work/v85/sent/hatch.jpg | up the ladder from the catwalk (open to the sky); the open lid, lip and grab rails from the roof |
| work/v85/sent/dodong_run.jpg | Dodong running the escort, seen from behind |

## 6. Result (2026-11-30 21:18)

0.84.0 is live: Windows EXE + PCK (Sleep-0.84.0-windows.zip, the EXE's start-up report reaches the menu at 28.8 s),
Android APK (version code 84), launcher update activated, site. Full suite 45/45 (grab_live's warrengate canal edge
failed once, passed on the retry; nothing there changed). Perf (work/v85/final_run): Outer Street up on PC (outerstreet
93 -> 106 fps, outerbus 91 -> 98, outermart 78 -> 80) and in phone mode (outerbus worst 34 -> 23 ms, outermart worst
60 -> 22 ms). hosproof/louie read low in the PC sweep (163/108) but 336/231 fps, worst 8.6/10.1 ms run alone, and
match 0.83 in phone mode. Not committed.
