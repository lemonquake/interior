# 0.97 handoff: what a swarm costs, and hit boxes told when asked

Owner (2026-12-05): "find and fix the frame-rate cost of the swarms now. research how we can utilize some perfect
techniques to handle swarms and swarms of units without sacrificing physics and gore".
The research half (what crowd games do, what fits Sleep, in what order) is swarm-research.md beside this.
Work and logs: work/v97/ (perf/, sv.sh, sv_phone.sh).

Nothing was cut: every infected keeps all of its hit boxes, its ragdoll, its wounds and cut limbs; AI tick rates, the
physics rate, blood amounts and pose rates as they were. Every round meets exactly what it met before (checked line by
line, section 4).

## 1. Where the frame went (Survive, night 10, the base built up, a Flyer swarm and two Boss Flyers up)

`tests/survive_perf.gd --mix --wave=10 --flyers --profile` (PC, Forward+, High, 1920x1080), before the fix:

| Part | ms | Note |
|---|---|---|
| Physics step, scripts | ~6.4 a step | the host's AI (infected, squad, Flyers' flight), each infected's `move_and_slide` 47 µs |
| Physics step, Jolt | ~2.2-2.5 a step | ~860 living hit boxes moved through the broadphase every step |
| Process (scripts) | ~2.7 a frame | posing, figures' own frame work |
| Skeletons, deferred calls | ~2.3-2.7 a frame | the bone simulator setting 16 hit boxes to every pose (~27 µs a figure a pose) |
| Draw | ~4.1 a frame | ~950 draw calls with the swarm up, ~660 without |

The physics step runs 60 times a second whatever the frame rate, so at ~55 fps over half of every second went to it
before a frame was drawn. The swarm's own extra was ~3.2 ms a frame on the drawing side (14-16 more whole figures in the
open sky, nothing hides them), with the physics step about the same per step.

Measured and ruled out (A/B in the same run, `--ab=`): Flyer and figure shadows (no change), the Flyers' wing rigs
(61.8 vs 61.5 fps, after they were put on the body's pose clock), hit boxes made STATIC or given mask 0 while still moved
every step (no change: the cost is moving them, whatever kind they are).

## 2. What changed

### Hit boxes told where they are when asked (zombie.gd, figure.gd, surfaces.gd, survive.gd, pvp.gd, hud.gd, defences.gd)

In Survive the Night and PvP (`InteriorZombie.lazy_hits`, on from their `setup`, off in `_exit_tree`; `--eager-hits`
turns it off for a run):

- A living figure's 16 hit boxes are STATIC in Jolt and **asleep**: parked far under the world (`HITS_PARK`), not moved
  with every step and pose. If nothing hangs on them (`_hits_keep`: no crater on one, nothing bleeding from one; PvP
  survivors always keep it, their own pose comes before the simulator), the bone simulator rests too.
- Its own body (the .25 m capsule it walks with, moved every step anyway) carries `HIT_NEAR` (layer 24, which nothing
  collides with or looks for).
- Every line that can meet hit boxes calls `InteriorZombie.hits_near_line(space, a, b)` first: one capsule query
  (`NEAR_REACH` 2.2 m round the line: a crawler's head is 1.8 m from its feet) finds every figure near it, and each
  `tell_hits()`: its boxes put where it is drawn now, computed from the skeleton's own pose exactly as the simulator does
  (`hits_pose`; checked to 0.006 mm), and kept following every move and pose (as before) for `HITS_AWAKE_MS` (1.5 s)
  after the last call. `InteriorSurfaces.seen_ray` does it for every line through it with HITBOX in its mask (every
  gun's rounds and sight, the squad bots' sight, gun_fx's rounds); the ping (`hud.gd _ping_now`, all layers) calls it
  and leaves `HIT_NEAR` out of its own mask.
- Anything about to read where a living figure's bones are wakes it first: `figure.cut` (and keeps it posed from then
  on), the sentries' aim and the spikes (defences.gd).
- Shot down while asleep (`go_limp`): its boxes are put where it is drawn, KINEMATIC again, then the ragdoll starts from
  there as before. The dead are never lazy.
- The Boss Flyer and the Titan (drawn 1.3x or more) keep their boxes moved every step: they reach further than
  `NEAR_REACH`.
- Story maps are untouched (lazy_hits off): their drag tables collide with living hit boxes (mask 16).

### Flyer, Shade and Hurler sounds as samples; wings on the body's pose clock (stalkers.gd, figure.gd, survive.gd)

- Their sounds go through InteriorQuickSound (decoded once to samples, as the infected's own sounds already were) and are
  decoded while Survive warms up (`StalkersScript.warm_sounds`), not mid-swarm (an Ogg started ~0.5 ms each).
- A Flyer's wing rig is posed with its body (`figure.add_rig`): when the body is, as often as it is (the 0.91 pose
  rates by distance and sight), instead of every frame by itself; once dead the wings run by themselves (Bat_Die).

### Measuring tools

- `tests/survive_perf.gd`: `--profile` (where each frame went, SURVIVE_PERF_SPLIT), `--ab=<what>` (a change off and on
  in alternating legs of the same run; follow, hitspace, static, quiet, nomask, simsleep, flyshadow, figshadow, wings,
  lazy), `--front`.
- `tests/pose_bench.gd`: posing a crowd part by part in a bare scene (`--cap=60` so every frame carries a pose).
- `tests/lazy_hits.gd`: the check in section 4.
- `--tick-profile` parts for the infected's tick (survive.gd `_infected`, mission.gd `_tt_part`) and each
  `move_and_slide` (figure.gd `_slide`).

## 3. Numbers

Night 10 siege with the swarm and Boss Flyers (`--mix --wave=10 --flyers`), the fix off and on in alternating legs of
the same run (`--ab=lazy --profile`):

| | median fps | 1% low | Jolt a step | skeletons a frame |
|---|---|---|---|---|
| PC (Forward+, High, 1920x1080), off | 56.6 | 29.8 | 2.41 ms | 2.58 ms |
| PC, on | 58.9 | 32.8 | 1.82 ms | 2.14 ms |
| Phone mode (gl_compatibility, 1600x720, quality 0), off | 49.0 | 24.2 | 2.34 ms | 2.74 ms |
| Phone mode, on | 55.1 | 27.9 | 1.81 ms | 1.85 ms |

The first half alone (boxes told when asked, simulator still on) measured 50.8 -> 53.6 median, 25.0 -> 29.2 1% low on
PC; the simulator resting measured 53.6 -> 55.8 on its own. This PC swings up to 2x between runs, so only the halves of
one run are compared. Still well short of the NOW targets (PC median 144, no frame over 25 ms) in this worst case.

## 4. Checks

0.97 was cut off by the usage cap before its checks ran; they ran with 0.98 on top (docs/v99/handoff.md section 4):
`tests/lazy_hits.gd`, the Survive and PvP tests, `python -I tools/run_mission_suite.py`. One 0.97 fault was found and
fixed there: a wound on a figure whose simulator had gone to rest (1.5 s after the last line came near) stopped
following its arm; a wounded figure now keeps its hit boxes posed (figure.gd `bleed`, `_hits_keep`).

## 5. What is left

Carried into 0.98 (docs/v99/handoff.md): the pose budget, the forest flow field, the Separate render thread (owner's
call), a GPU-drawn crowd. 0.98 did the GPU-drawn crowd for real figures (not spectacle only): the baked clips.

## 6. On-screen text added in 0.97

None.

## 7. Builds and publishing

Not built on its own: built and published with 0.98 (docs/v99/handoff.md section 7).
