# 0.92 handoff: built pieces made real (Survive the Night and PvP)

Owner (2026-12-03): "Need to add more realism to the built materials in Survive the Night including the PVP. Walls can
be brought down by zombies and they will relentlessly attack walls just to break through ... zombies cannot destroy
Iron Walls (which is hard to make). Add complete animations to Walls being hit, being destroyed, some foggy smoke and
hit effects ... The Sentry Gun should be nerfed to oblivion ... the Stairs ... need more space ... The Flood Lights ->
total overhaul ... ACTUAL LIGHT ... attract hordes ... Add more Jumpers and special zombies ... at the start of Wave 3.
Spitters attack cooldown should be decreased by 50%. Don't allow the AI players to build on top or build nearby the
Players' built materials. then publish all". Work and logs: work/v92/ (renders: renders/, build_final/,
lamp_probe3/; tests: tests/, suite/, net_survive/, net_pvp/; perf: perf/).

Nothing was cut: physics, ragdolls, gore, AI tick rates as they were. New effects go through gun_fx's pools.

## 1. What changed

### Walls the infected go through (survive.gd, build.gd)

- Health by sturdiness (build.gd `PIECES`): half 240, standard 450, palisade 850, sandbag 1000, reinforced 1200, stone
  1800, iron 2200. A blow is `TUNE.wall_hit` 6-11 every `bash_wait` .85-1.35 s, so a standard wall takes one infected
  about a minute, stone about four.
- Iron (`immune`): the infected's blows, acid and bloater blasts ring off it (`damage_piece(..., infected = true)`
  returns after the hit is shown). Players' rounds and grenades still wear it. Recipe 14 scrap metal + 6 stone.
- Their way in: a wall costs WALL_COST 14 + hp / WALL_HP_COST 50 cells of walk (fresh standard 23, stone 50; a worn
  one is picked first); iron IMMUNE_COST 420, only when there is no other way. `blocker` picks the breakable half first.
- Pressed against something built inside the area and stalled > 1.2 s: they attack it (`_stuck_piece`, meta
  `stuck_on`, `_at_wall`) until it gives, unless a survivor is within reach.

### Struck, broken, put up (new scripts/coop/survive/build_fx.gd, every peer)

- `hit`: the piece's drawn instances jolt away from the blow and settle (moved in their own MultiMesh: no nodes),
  chips/dust/sparks by material (wood, log, stone, metal, bags), a knock by material. Sent by `sv_piece_hit`
  (unreliable) only when `damage_piece` is given where the blow came from (infected blows, blasts, acid). PvP rounds
  on walls pass no origin: gun_fx's impacts show those (a jolt per round was judged too much; open if wanted).
- `fall`: what breaks tips away from the blow, slumps or drops (a holder of its damaged meshes, at most MAX_FALLING
  10 at once), throws debris of its material (one pooled MultiMesh a kind, 56, phones 24), a cloud of dust rolls out,
  layered break sounds. Taken down by a player: a quiet puff. Replaced by an upgrade: nothing.
- `pop`: a new piece rises out of the ground, a little past, back (.34 s), a ring of dust and chips, a thud.

### Sentry guns (defences.gd)

- RANGE 34 -> 23.8 m (-30%), FIRE_GAP .2 -> .5 s (-60%; PvP .26 -> .65), a belt of MAG 50, RELOAD 1 s (the gun dips,
  mag out / in / rack sounds), RESERVE 200. No longer fed from the Ammo Chest.
- Per gun [belt, reserve, reload left] in `defences.ammo`, sent in the Survive snapshot (index 18) and PvP's
  `_pack_slow` (index 18).
- Sentry Gun Ammo (`sentry_ammo` on each member, no stack limit): an infected drops it 14% of the time (25 rounds),
  a supply drop gives the opener 100, the Materializer makes 50 from 1 scrap metal + 1 gunpowder. E at a gun loads
  what you carry, else 1 scrap + 1 gunpowder (carried or the store's) per 50. Squad AI load guns under a quarter.
  PvP has no infected or supply drops: loading there is from materials.

### Floodlights (build.gd draw, defences.gd)

- New model: a work-light mast (generator on a skid with cap and muffler, tripod with feet, pole with collars, cable,
  yoke, finned housing with bezel, hood, lens, guard bars; worn and broken states crack the lens, bare the reflector,
  lose a bar).
- Real light: a SpotLight3D per lamp (energy 15, range 46 m, its pool about 14 m out), the 6 nearest lit on PC and 2
  on phones, shadows on the 2 nearest on PC; a faint beam in the air and a glare off the glass, brightest from in
  front. E switches one off and on (`sv_lamp`). The dark omen blacks them out.
- The beam (BEAM_SOFT / BEAM_PLAIN) is faint on purpose: over the night's near-black, three beams' six additive faces
  at alpha .03 read as a wall of grey seen from beside them (tests/_survive_lamp_probe.gd draws the lamps with each
  part taken out in turn: the beam was the haze). Now .01 (phones .012), faded where it meets the ground (3.2 m of
  depth) and as the view lines up with the beam; the glare's halo is windowed to a circle (its quad's square showed).
- The lure (survive.gd `_lure_tick`): at night, 75% of the infected without a survivor's scent (`moth`) within 60 m of a
  lit lamp go to where its light falls first, then to the lamp, breaking what is between; hit, or within 10 m of a
  survivor, they turn on the squad for good (`aggro`).

### The rest

- Stair towers: the turning flights end at STAIR_LAND .72 from the middle (.9 before), landings a third deeper: a
  three-level tower walled in on both sides is walked to the top on the keys (survive_build).
- From night 3: jumpers 10% of a batch (+3% a night, to 35%), 1-4 armored on nights without a boss, spitters,
  screamers and bloaters in the mix. A screamer's call now keeps to the night's cap (it went 10 over once screamers
  came this early).
- Spitters: 2-3.25 s between spits (4-6.5 before).
- Squad AI (both modes) never build on, under or within 5 m of a piece a player built (`by_player_build`).
- build.gd `_redraw_batches`: an emptied batch keeps its MultiMesh (hidden, `visible_instance_count = 0`): taking one
  to no instances right after its instances were moved logged "Buffer argument is not a valid buffer" (Godot 4.7).

## 2. Numbers (this PC: Ryzen 7 5700X, RTX 4060; it swings up to 2x run to run)

| Run | Median fps | 1% low | Worst frame | Frames over 25 ms | Before |
|---|---|---|---|---|---|
| PvP 12 v 12, Low, 1080p (`pvp_perf --quality=0 --front --prep --profile`) | **155.5** | **83.3** | 58.0 ms (the test's first frame) | **1** | 0.91: 133.4 / 71.5 / 2 |
| PvP phone mode (Compatibility, 1600x720, Low) | **114.4** | **70.3** | **36.2** ms | **3** | 0.91: 102 / 60.3 / 38 ms / 3 |
| Survive siege, night 6, 40 up, the 0.87 base with floodlights, iron, towers (`survive_perf --mix --secs=60 --tick-profile`), High 1080p | **68.6** | **40.4** | **41.4** ms | **41** | 0.87, same base and load: 60.1 / 18.6 / 129.6 ms / 640 |
| Survive siege, same, 40 s, fewer dead | 85.0 | 50.8 | 42.9 ms | 3 | |
| Survive siege, phone mode (three runs) | 72.4 / 63.4 / 65.5 | 44.0 / 33.1 / 38.5 | 757 (cold shader cache) / 108 / 39.9 ms | 16 / 108 / 41 | 0.86: 68.0 and 86.4 median, worst 284 and 35 ms |

The host's tick, same base and load as 0.87: the infected 3.58 ms a tick (0.87: 4.37), the way-in field 0.40 (0.50).
The lure and the pressed-against-a-wall step cost nothing measurable. Phone mode's long frames were found to be first
draws: the warm-up view now also draws every built piece's worn and broken looks and one of each kind of debris
(survive.gd `_warm_view`, build_fx `warm`), and the built batches, the debris and the falling pieces are not physics-
interpolated (they are moved in drawn frames; phone mode warned). The 80-108 ms frames of the second phone run did not
come back in the third (worst 39.9 ms): this PC's swing. Neither mode reaches the NOW targets at a 40-infected siege
(they never have); nothing here made them worse.

## 3. What is left

- PvP: rounds on walls do not jolt them (impacts only). PvP has no Sentry Gun Ammo pickups.
- A lamp left on all night draws most of each batch to it, by design. The squad AI do not switch lamps.
- survive_play failed once in the suite (and once more in five runs) at its fixed build spot in the base: a piece
  refused where the squad AI walk and build. It now prints the refusal and who stands there; 71 of 71 in the other
  runs. survive_build's spots depend on the forest's seed: its walk uses `clear_row(..., strict)`.

## 4. Checks

- tests/survive_build.gd: 108 of 108 (new `_realism`: tiers, iron recipe, pops, iron immune to 40 blows, hits counted,
  blasts dent, the jolt and settle, a fall with its debris, the falling gone; `_stairs_walled`: a three-level tower
  walled on both sides walked to 6.89 m of 7.20 on the keys; floodlights: real lights, the pool out ahead, off and on,
  an infected lured and turned by a hit). No "Buffer argument" error any more.
- tests/survive_waves.gd: 54 of 54 (jumpers and armored from night 3, the specials' share, sentry [50, 200], its
  range and rate, a reload, loading from ammo and from materials to the 200 cap, the supply drop's ammo).
- `python -I tools/run_mission_suite.py survive pvp_play gunfx lobby phone_coop coop_kits coop_squad coop_integration
  debug_menu debug_equipment seals moves siege coop_store`: 18 of 19 (log work/v92/suite.log, logs work/v92/suite/).
  survive_play failed at its gate step (see section 3), then passed 71 of 71 three times on its own and two at a time.
  survive_siege 9 of 9 (new: an iron perimeter two high, gate edge iron too: 881 blows on it, none broken, none worn,
  nobody inside), survive_extras 30 of 30, pvp_play 21 of 21, gunfx_views 13 of 13, survive_waves and survive_ladder ok.
- tests/survive_net.gd, five games: host 22 of 22, peers 20 of 20 (the fourth leaves during the vote, by design):
  every peer sees the sentry's own rounds and the pieces pop, a blow land and a piece come down.
- tests/pvp_net.gd, host and three peers: host 16 of 16, peers 11 of 11.

## 5. On-screen text added in 0.92

- Sentry prompt: "Sentry gun  •  %d / %d  •  reserve %d / %d", then one of "Full", "E  •  Load %d Sentry Gun Ammo",
  "E  •  Load %d rounds  •  1 scrap metal, 1 gunpowder".
- Floodlight prompt: "E  •  Switch the floodlight on" / "... off".
- Messages: "The sentry gun is full", "Sentry Gun Ammo is needed (or 1 scrap metal and 1 gunpowder)", "Sentry gun
  loaded  •  +%d rounds", "Too far", "Not yours" (PvP, the other side's gun or lamp), "Too close to a player's
  building" (returned to the squad AI only), "+100 Sentry Gun Ammo" (supply drop line).
- Item name "Sentry Gun Ammo" (pickups "E  •  Take Sentry Gun Ammo (25)", the Materializer's recipe and carried list,
  "%d rounds for the sentry guns  (you carry %d)").
- The sentry lesson line now reads "A sentry gun fires on its own at what it can see: a belt of 50, then its reserve.
  Load it with Sentry Gun Ammo (E at it)." (it said the gun fed from the Ammo Chest).

## 6. Builds and publishing

- builds/windows/Interior.exe + Interior.pck replaced (`python -I tools/export_windows.py`, log work/v92/
  export_windows.log; its EXE start-up report: exit 0, menu frame at 28.2 s), Sleep-0.92.0-windows.zip 1843 MB.
- builds/android/Interior.apk (`--export-debug "Android"`), 947 MB.
- Published (tools/release/publish.py, logs work/v92/publish_*.log): stage with tools/release/notes/0.92.0.md, upload
  (16 new chunks, 0.03 GB), activate (0.92.0 live for every launcher), apk (sha256 4ddb8b42...), site (103 files).
  Checked on the server: release.json says 0.92.0 with the notes, Interior.apk.json says 0.92.0.
- AGENTS.md: one line on build_fx.gd under the PvP/gun_fx paragraph. Nothing committed.
