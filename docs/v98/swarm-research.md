# Swarms without cutting physics or gore: what big crowd games do, and what fits Sleep

Owner (2026-12-05): "find and fix the frame-rate cost of the swarms now. research how we can utilize some perfect
techniques to handle swarms and swarms of units without sacrificing physics and gore".

This is the research half. What was measured and fixed in 0.97 is in handoff.md beside it.

## 1. Where a swarm's frame goes today (Survive, night 10, PC High 1920x1080)

`tests/survive_perf.gd --mix --wave=10 --flyers --profile --tick-profile`: the base built up, ~40 infected on their
feet, a Flyer swarm and two Boss Flyers in the sky, ~15 bodies down.

Two clocks run the game, and a swarm loads both:

| Clock | What runs on it | Cost | A second |
|---|---|---|---|
| Physics step, 60 a second, fixed | the host's infected AI and their walk (`move_and_slide`), squad AI, hit boxes following their figures, Jolt | scripts ~6.4 ms + engine ~2.2 ms = **~8.6 ms a step** | ~515 ms |
| Each drawn frame | posing every figure (clips, skeleton, hit boxes to the new pose), skeletons sent to the GPU, the draw itself | process ~2.7 + skeletons ~2.3 + draw ~4.2 = **~9.6 ms a frame** | the rest |

So at ~55 fps half of every second is gone to the physics step before a frame is drawn, and a swarm's extra cost is
per drawn frame: 13-16 more full figures (a Flyer is a whole infected, all 24 bones, 10 hit boxes, plus a 21-bone wing
rig), always in the open sky where nothing hides them.

Measured parts (A/B in the same run, `--ab=`):

- Hit boxes told every time their figure moves or is posed (Godot pushes each of the 16 to Jolt one by one,
  `NOTIFICATION_TRANSFORM_CHANGED` -> `body_set_state`): **~0.9 ms a step + 0.4 ms a frame** (fps 54.8 -> 58.7 with
  it off, measurement only).
- The hit boxes being in Jolt at all while their figure is alive: taking every living figure's hit boxes out of the
  physics space (measurement only: rounds then miss them) gave **73.8 -> 91.0 fps** in the same run (frame 13.5 ->
  11.0 ms: Jolt's step -0.5 ms, skeletons -0.5 ms, posing -0.4 ms). Godot 4.7's own code says why: a living figure's
  16 hit boxes are KINEMATIC bodies (the bone simulator is on), every push wakes them, and Jolt moves each one at its
  next step (`JoltBody3D::set_transform` only stores a kinematic body's transform; `_move_kinematic` in `pre_step`).
  ~860 of them awake, moving and swept through the broadphase every step, for nothing: nothing living ever bumps
  into them (their only use while the figure lives is being found by rounds and sight lines).
  Making them STATIC (moved at once when told) or giving them nothing to look for (mask 0) saved nothing (56.2 vs
  54.8, 59.8 vs 59.1 fps): the cost is moving ~860 bodies through the broadphase, whatever kind they are. Never
  moving them at all (measurement only) gave 57.8 -> 62.5.
- Posing a figure, part by part (`tests/pose_bench.gd --n=64 --move --cap=60`, a bare scene, every figure posed every
  frame): ~7.1 ms a frame for 64, ~2.4 of it with none of them drawn. The bone simulator setting each of its 16 hit
  boxes to the new pose is the biggest part, **~27 µs a figure a pose** (1.76 ms for 64; 0.27 of it pushing them to
  Jolt, 0.9 ms more in the next step moving them there); the clips and the rest of its frame ~13 µs; drawing it ~14 µs.
- The infected's own `move_and_slide`: 47 µs each, **~1.3 ms a step** for ~40.
- A Flyer's flight script: ~40 µs a tick each (~0.56 ms a step for 14).

## 2. What the big crowd games do

### World War Z (Saber, "Swarm engine"): tiers, and the far crowd is not physical at all
Up to ~500 interactive zombies; the thousands in the distance are a separate, **non-interactive** GPU crowd: 8
pre-baked variations, motion baked into textures (vertex animation), drawn like grass, following pre-made tracks.
Source: AMD GPUOpen, GDC 2019 "High Zombie Throughput in Modern Graphics" (gpuopen.com/gdc-presentations/2019/
gdc-2019-agtd4-high-zombie-throughput-in-modern-graphics.pdf).
**For Sleep:** every infected the squad can shoot keeps its hit boxes, ragdoll and wounds, so the GPU crowd only fits
things that can never be shot (a far-off horde on a ridge, a swarm circling at 200 m before it comes in). Useful later
for spectacle, not for the infected that fight.

### Unreal's Animation Budget Allocator (Fortnite's crowds): a fixed millisecond budget for posing
Each skeletal mesh gets a "significance" (by distance or a custom rule); the allocator spends a fixed ms budget a frame,
posing the significant ones every frame and the rest less often, interpolating between. Source: Epic,
"Animation Budget Allocator in Unreal Engine" (dev.epicgames.com/documentation/en-us/unreal-engine/
animation-budget-allocator-in-unreal-engine).
**For Sleep:** 0.91 already has the rate half (`figure.gd` POSE_HZ by distance over zoom, and unseen ones slower), and
0.97 put the Flyers' wings on it. What is missing is the *budget*: today a figure 20 m off in view is posed every frame
whatever the frame costs. A budget (ms a frame, ranked by screen size, nearest and in-scope always full rate) keeps
the frame flat when 60 come at once. Their hit boxes take the pose each time it is made, as now.

### Unreal's Animation Sharing: one pose worked out, many bodies wear it
Characters in the same state share one evaluated pose (leader/follower), so 100 -> 1000 characters costs little more.
Source: Epic, "Animation Sharing Plugin in Unreal Engine" (dev.epicgames.com/documentation/unreal-engine/
animation-sharing-plugin-in-unreal-engine). Its own limit: shared followers have no physics asset and no collision.
**For Sleep:** the infected all play the same small set of clips on the same 24-bone skeleton, so sharing fits the
drawing side well; but every infected needs its own hit boxes on its own pose, and the copy per figure from GDScript
costs about what the evaluation does. Only worth it as engine code (a GDExtension), and only for figures far enough
that their sway and stagger do not show.

### Left 4 Dead (Valve): the horde moves as one, each one only steers locally
Reactive path following for every actor and the horde kept moving as a group. Source: Michael Booth, "The AI Systems
of Left 4 Dead" (cdn.fastly.steamstatic.com/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf).
**For Sleep:** Survive already works this way inside the build area (the way-in field, `build.gd`, one search a slice a
tick for everyone). Outside it, each infected still asks `nav.path` in turn. A flow field over the forest from the
squad (the same field idea, wider and coarser) would give every infected its way in at O(1) and free the per-figure
searches; AI rate untouched, the same choices made.

### Days Gone (Bend): up to 500 Freakers, persistent hordes
The published material (GDC 2018 "Freak-O-System") is about the hordes' AI and needs; nothing on animation LOD was
found. Press analysis credits trimmed scene detail and budgeted polygon counts for the horde levels.
**For Sleep:** nothing new over the above.

### Source-engine shooters: hit boxes are not physics bodies until a round asks
The usual shooter way: a round's line is tested against the figure's coarse bounds first, then against its hit
boxes in the pose it has at that moment; nothing is moved in the physics world for figures nobody is shooting at.
**For Sleep:** done in 0.97 (handoff.md): the bodies stay exactly as they are (same capsules, same ragdoll, same
wounds); only *when* their place is told to Jolt changes: just before a line that can reach layer 16 passes near them,
instead of every move and every pose. The coarse bounds are the figure's own walking capsule (already moved every
step), found by one capsule query round the line; the bone simulator rests for a figure nothing has looked at or
wounded. The audit: 138 physics queries; the ones that can meet hit boxes all go through InteriorSurfaces.seen_ray
except the ping, which calls it itself. Checked line by line against boxes moved every step (tests/lazy_hits.gd).

## 3. Engine-side levers (Godot 4.7.2 + Jolt)

- **Separate render thread** (`rendering/driver/threads/thread_model` = Separate, or `--render-thread separate`):
  the draw (~4 ms a frame here) overlaps the next frame's scripts instead of following them. Godot's own docs still
  warn the Separate model "has several known bugs" (docs.godotengine.org/en/4.7/tutorials/performance/
  thread_safe_apis.html), and prints that it is experimental. Measured in 0.97 as an experiment only, not switched on:
  night 10 with the swarm, two interleaved pairs of runs (default / separate): median 63.5 / 67.9 and 62.7 / 65.4 fps,
  1% low 34.7 / 42.5 and 31.1 / 39.1, frames over 25 ms 102 / 25 and 255 / 46. The biggest single gain found for
  frame pacing; the owner's call, after a full playthrough on it.
- **Scene thread groups** (`process_thread_group = SUB_THREAD`, Godot 4.1+): nodes' processing on worker threads.
  The figures' posing is mostly their own (clips, skeleton, interpolation), so it could run on 8 cores; but posing
  moves hit boxes, which touches the physics server and the scene's transform lists. Needs an engine-level look
  before it is tried.
- **Jolt's motion queries** (`jolt_physics_3d/motion_queries/use_enhanced_internal_edge_removal`): cheaper
  `move_and_slide`, but it changes how a body slides over the ground's internal edges (snags). Not a same-result change;
  left alone.
- What is already done right: the infected never collide with each other (layer 0, crowd counted in a grid), the
  dead sleep in Jolt (never frozen by hand), meshes have generated LODs and shadow meshes, gunfire is pooled
  MultiMeshes (`gun_fx.gd`), the world ring draws only the near.

## 4. Order of work (each one measured before and after, nothing cut)

1. Done in 0.97: Flyer/Shade/Hurler sounds as samples, wings on the body's pose clock (handoff.md).
2. Done in 0.97: hit boxes told when asked, and the bone simulator resting while nothing looks (handoff.md): PC
   56.6 -> 58.9 median, 1% low 29.8 -> 32.8; phone mode 49.0 -> 55.1, 1% low 24.2 -> 27.9 (same run, off/on).
3. A pose budget on top of POSE_HZ (fixed ms a frame, ranked by screen size; near, in scope and hit ones full rate).
4. A forest flow field for the approach, so the horde stops asking `nav.path` one by one.
5. Experiments, each to the owner first: Separate render thread; figures' posing in a thread group.
6. For spectacle only (never anything that can be shot): a GPU-drawn far horde.
