# The reference horde (work/Video_Ref): what it does, what it costs, what Sleep can take

Two 14-second clips of the same game (`Facebook.mp4` 2560x1440, `Facebook (1).mp4` 1920x1080, both 30 fps AV1, a
"Survive" horde mode). Studied frame by frame: 28 frames of each as contact sheets, crops of the densest moments at
full size, and a 12-frame run of one walk (frames in the session scratchpad `vref/`). What follows is what the pictures
show, then what that says about how it runs, then what of it fits Sleep without breaking the NOW standard's untouchables
(ragdolls, bodies, hit boxes, wounds, blood amounts, AI rates, the physics rate).

## 1. What is on screen

- **Numbers.** In the top-down clip 300-500 enemies are in view at once, packed shoulder to shoulder over a snow field.
  In the third-person clip a wall of about 200 fills a band 30-60 m out, with more behind it, piled on top of each
  other where the front rank stops (bodies stacked two and three high, overlapping freely).
- **Few models.** One skeleton mesh with a red-glowing skull is nearly all of the second clip; the first has two or
  three: plain skeletons, skeletons in red cloth, a larger brute now and then. Low poly, no cloth simulation, no hair.
- **Same clips, offset in time.** A 12-frame run of one walk shows the same shamble on every body, started at a
  different moment for each (no two neighbours in step), all at one speed. No turning on the spot, no stumbling, no
  reaction to a neighbour.
- **No physics between them.** Bodies pass into each other; the pile at the front is the crowd stacking, not bodies
  pushing. Nothing in the horde is knocked back by another.
- **Death is cheap.** A killed one does not fall as a body: it goes to a burst of bone pieces and a flat red pool on the
  ground, and gold coins pop up as flat discs. Nothing lies there afterwards to be simulated or shot again.
- **Reading at distance by light, not detail.** The red eyes (emissive, through bloom) carry the far horde: from 40 m
  the mass is a field of red points over a dark grey mass. The ground has one moon light with shadows; spells are
  additive sprites and bloom.
- **An open arena.** Snow field, a ruin floor, a few trees and rocks at the edges: nothing for a horde to path round,
  no doors, no stairs, no rooms.

## 2. How it runs at 150-200+ fps (what the pictures imply)

1. **The horde is not a set of objects.** Each enemy is a row of numbers (position, speed, clip, clip start) updated in
   tight native loops over arrays: Unity's DOTS/ECS or Unreal's Mass, the "entity component system" the owner named.
   Moving 500 of them toward one point with soft separation is a few hundred microseconds of native code.
2. **Animation baked to a texture, skinned in the vertex shader.** Every body plays a few clips; the poses are baked
   ahead of time (vertex positions or bone matrices per frame) and the vertex shader reads them at `time + offset`.
   The CPU sets nothing per body per frame. That is what the phase-offset, same-speed walk shows.
3. **Instanced drawing.** One draw call per model per pass, with per-instance data (position, clip, offset) in a
   buffer: 500 skeletons are a handful of draw calls. Few models makes this work.
4. **No per-enemy physics.** No capsule sweeps against the world (the arena is open and flat, a height lookup does),
   no colliders between enemies (they overlap), no ragdolls (death is a particle burst). Hits are distance checks
   against spheres or a spatial grid, not physics queries.
5. **Death removes the entity.** The body is gone the frame it dies; what remains is a decal and particles. Nothing
   accumulates over a wave.
6. **Art direction that hides the cheats.** Stylised low-poly skeletons, night, glow, a camera high or far enough that
   no single body is studied. One clip per state reads fine at that size.

So the reference pays almost nothing per enemy because each enemy is almost nothing: no skeleton, no physics body, no
node, no ragdoll, no wound, no pathfinding, one shared clip. That is the trade it makes.

## 3. What Sleep is, and why the same trade is not open

Sleep's infected are the opposite on every untouchable line: each is a CharacterBody3D that slides against the real
world (forest trunks, rocks, built walls, stairs, doors), with a Skeleton3D, 16 physical hit boxes rounds land on
exactly, wounds and craters that hang on its bones, blood by the amount dealt, cut limbs, and a full ragdoll when it
dies that stays a body (rounds and feet still move it). Its AI searches real ways in through what the squad built. The
NOW standard puts all of that out of bounds: "Never by cutting physics, gore or AI." A first-person camera also studies
single bodies at 2 m, where one shared walk and overlapping bodies would read as cheap.

What can be taken is everything in section 2 that does **not** remove one of those, applied where nothing needs the
real thing yet:

| Reference technique | Sleep's version | Status |
|---|---|---|
| Baked animation, vertex-shader skinning (2) | 0.98's crowd: every clip of the infected's library baked to one float texture; a figure nothing needs the skeleton of is drawn from it on the GPU; its hit boxes put where the drawn body is from the same bake, to 0.5 mm; out of the crowd for good the moment a round, a cut, a wound or death needs the skeleton | Done on PC (crowd_bake.gd, crowd_anim.gd, crowd_body.gd, crowd.gdshaderinc): +5.7% median, +20% 1% low at night 10. Off on phones until measured on one (handoff section 3) |
| Per-enemy data in arrays, native loops (1) | The CPU side of the crowd is five numbers per figure, set only on a clip change; one clock per frame for all | Done for animation; movement and AI are still per-node GDScript (section 4) |
| Instanced drawing (3) | The crowd material makes MultiMesh drawing possible (8 floats per instance carry both clip slots); 57 body variants keep batches small | Not done: measured first (section 4) |
| No per-enemy physics (4) | Not taken: the infected's slides, hit boxes and ragdolls stay. 0.97 already put hit boxes to sleep until a line comes near; the crowd keeps that | Kept |
| Death removes the entity (5) | Not taken: the dead stay ragdolls. 0.97: they sleep in Jolt (never frozen by hand) | Kept |
| Light carries the far horde (6) | Could be art direction for the far approach (eyes or a torch line in the trees), never a gameplay tell; owner's call | Idea only |

## 4. Where Sleep's frame goes, and what the reference says about each part

Night 10, the base built up, a Flyer swarm and two Boss Flyers (`tests/survive_perf.gd --mix --wave=10 --flyers`),
PC (Forward+, High, 1920x1080), split of one frame at ~65 fps (0.98 measurements, `work/v98/perf/`):

| Part | ms | What it is | Reference's answer |
|---|---|---|---|
| Physics-step scripts | 5.3-5.9 a step | the host's tick: each infected's chase and its `move_and_slide` (~47 µs each, ~1.3 ms a step), the floodlight lure (mostly the lured ones' own chase), Flyers' flight, the way-in field | native ECS loops; no slides |
| Process | 2.7 | figures posed (AnimationPlayer, Skeleton3D), interpolation, sounds, UI | baked animation (the crowd) |
| Render (flush + draw) | 1.8 + 3.7 | culling and draw lists on the CPU, ~830 draw calls | instancing |
| Jolt | 1.8 a step | bodies, ragdolls of the dead, hit boxes | no physics |

The reference's 150-200 fps comes from removing the per-enemy cost; Sleep's 60-70 here comes from keeping every enemy
real. The levers left that keep everything real, in order of size:

1. **The host's per-infected step in native code.** GDScript is the largest single cost. A GDExtension (C++) for the
   chase/steer/separation maths, calling the same `move_and_slide`, would keep every result and cut the script part
   several times over. Needs a C++ toolchain for Windows and the Android NDK for the APK: a release-sized job.
2. **Separate render thread** (0.97 experiment: 1% low 31-35 -> 39-43, frames over 25 ms 4-5x fewer): the render
   part overlaps the next frame's scripts. Godot still calls the mode experimental: the owner's call after a full
   playthrough.
3. **The crowd for the approach.** Infected not yet hit, out in the forest, drawn from the bake: their posing and skin
   work gone. Most valuable when a wave is far and many (the reference's whole case); in a close siege nearly every
   infected has been hit and is whole again, by design.
4. **Instanced crowd drawing.** Only once the crowd holds many figures of the same variant at once.
