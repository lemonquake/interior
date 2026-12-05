# 0.96: every on-screen string added

The owner's rule is no invented text. Everything below is new in 0.96 and can be renamed. "Boss Flyer" and "Super
Swoop" are the owner's own words.

## Survive the Night

- "Boss Flyer": the tag over it (scripts/coop/survive/stalkers.gd `NAMES`) and the banner when one comes in
  (scripts/coop/survive/hud.gd, cue `boss_flyer`).
- "Super Swoop": the mark over a Boss Flyer while it winds up (survive.gd `_boss_marks`).

## Debug

- Debug menu (scripts/debug_menu.gd), a new row under the hunters: buttons "Flyer swarm" (tooltip "16 m ahead of you"),
  "Boss Flyer" (tooltip "14 m ahead of you"), "3 Shades", "2 Hurlers".
- Survive debug replies (survive.gd): "Debug: a swarm of %d Flyers", "Debug: no room for a swarm there".
- The survive debug help line: "... / flyer / shade / hurler, drop, clear" became
  "... / flyer / shade / hurler / bossflyer <n> [far], swarm [far], drop, clear".
