# Build output

- Always replace the main Windows build at `builds/windows/Interior.exe` when building an update.
- Do not create alternate executable builds such as `Interior-room-update.exe`.
- If the main executable is running and prevents replacement, close that game process as needed to update the main build.

# The NOW standard (performance first, owner's rule since 0.66)

The game only pays for what the squad is doing now. "ULTRA SMOOTH ... BLAZING FAST in all the scenarios" on PC and
phones is the bar for every change, not a polish pass at the end.

- **Behind the squad is gone.** Every chapter or area ends at a seal the story explains (a gate rolls shut, a shutter
  is padlocked, a rear gate is chained), and on every peer what lies behind it is put away: hidden, processing off,
  its dead and infected freed, its meshes let go of (`mission._soft_unload(..., sliced = true)` during play, or in
  one go behind a chapter screen). A new area is not finished until it has its seal and its unload. Current seals:
  the Old Salmonan gate (chapter one, `_road_seal_check`), the mart's shutter (board), the service gate (backstreets),
  Rommel's gate (`school_shut`), PILCST's rear gate (city board), the far bank's checkpoint gate (hospital board), the
  hospital's lockdown shutter, stairwell fire door and third-floor hatch, Doctor Louie's door (Rip Room board), the
  Rip Room's four stair shutters (`riproom.gd` `_put_away`, colliders included). Outer Street, the hospital and the
  Rip Room hide their parts by viewpoint (`_view`).
- **Survive the Night (0.85) is one place, far from the town.** At its start (behind its loading screen) the town, the
  rooms and the fields are put away on every peer (`survive._put_town_away`: hidden, processing and sound off) and the
  forest is built 4.5 km off (`forest.gd`): its ground colliders and trunks for the play area up front, what is drawn by
  32 m chunks a slice a frame round the camera and let go of past `DROP_R`. Its meshes carry `no_range` (they keep
  their own reach: performance.gd's ranges by size would end the forest a few tens of metres out). The way-in search
  of the infected (`build.gd` field) runs as a job, `FIELD_BUDGET_US` a tick.
- **Survive the Night PvP (0.88) is one place too** (`pvp.gd`, `arena_forest.gd`): the same put-away and streaming as
  Survive, two bases 252 m apart. Its twenty survivors are sent in pvp.gd's own small packets (`net_send`: ~40 bytes each
  unreliable, the rest reliable and only when changed), figures are made one a frame, the AI's ways come from AStarGrid2D
  (`pvp_bots.gd`), never from zombie_nav. Every round, impact and muzzle in every mode is drawn by `gun_fx.gd` (pooled
  MultiMeshes, no node per shot): new effects go through it. Built pieces struck, falling and put up (0.92) are drawn
  by `build_fx.gd`: their instances moved in their own MultiMesh, dust and chips through gun_fx's `puff`, debris one
  pooled MultiMesh a kind, at most `MAX_FALLING` pieces falling at once.
- **Ahead is not built until it is needed.** Districts ahead are built or woken at a chapter board or just before the
  squad reaches them (`wake_ahead`, `build_outer_street`), never at the start of the run.
- **No frame carries bulk work.** Spawns made in bulk go through `mission.later` (a few a tick); unloads are sliced
  (`UNLOAD_BUDGET_MS`); a client builds at most `session.NEW_PER_SNAPSHOT` new figures per snapshot; anything that
  would take more than a couple of milliseconds at once is split or moved behind a loading screen.
- **Never by cutting physics, gore or AI.** Ragdolls, bodies, hit boxes, wounds, blood amounts, AI tick rates and
  the physics rate are untouchable. Frame rate comes from drawing, processing and loading less of what is not now.
- **Only the near is drawn (0.77, the stream ring; 0.81, the world ring).** One ring on every peer (main's `stream`,
  `scripts/stream_world.gd`) covers every district from the courtyard on: chapter one's town (`town`, from boot),
  Store Road and the mart (`street`), the backstreets, PILCST (`school`), Outer Street (`outer`), the hospital, the Rip
  Room. A district joins it once it stands (`stream.add(label, roots, skip)`, mission `_stream_add`, outer_kit
  `stream_start`; indexed a slice a frame, or in one go behind a board) and leaves it at the seal that puts it away
  (`_stream_drop`, `stream_stop`; what is out stays out). Drawn detail is grouped in 12 m cells by size and taken out
  of the renderer (`RenderingServer.instance_set_visible`, never the node's `visible`, never the layers: 0.77's layers
  left lights paired with nothing and could crash) past a share of the radius from each peer's own camera (radius by
  quality 32/40/52/70 m, phones 32; clutter under 0.5 m at 0.6 of it, under 1.5 m at 1, under 4 m at 1.6, 4-12 m and
  anything that glows at 3x; signs at 1.6 or more). A teleport refills the cells round the new spot at once; smoke and
  sparks out of reach stop being worked out. The ring also holds the shadow budget: under Ultra nothing under 0.5 m or
  lying flat throws a shadow, and every district lamp's shadow ends at 14/19/24/38 m by quality (`SHADOW_FADE`).
  Walls, floors and ceilings (pieces over 12 m), bodies, figures and colliders are never streamed. A new district joins
  the ring and leaves it at its seal. `--no-stream` and the debug menu's Player > "Draw everything" switch it off; the
  Stats page shows its counts.
- **Every search has a deadline.** A path search (`nav.path`) on a host tick sets `nav.search_deadline` (3-4 ms) and
  keeps its old way when it runs out (`search_aborted`): the infected's chase, the squad AI, the doctors, Doctor Lucky.
  Changed ground (`nav.forget_box`) is re-linked in the waypoint graph's own budget, never in the tick that changed it.
  A search that keeps running out of time is not retried every few ticks (0.81: the squad AI waits twice as long after
  each one in a row, up to a second: a bot set on a rifle on top of the soldiers' crates was 3-4 ms of every tick). The
  host's background reading of the ground (read-ahead, waypoint graph) takes frames without a physics step first.
- **Measure before and after.** For the hospital and the Rip Room, `tests/playthrough.gd --perf` walks it on foot
  (rendered, uncapped, every frame logged; `--boot` the EXE's boot files read first, `--tick-trace` the host tick's
  long parts) and `python -I tools/walk_perf.py <out>/perf_walk.jsonl` sums it up per leg with every spike and where.
  `tests/coop_perf_sweep.gd` walks the whole run (rendered, uncapped) and prints fps,
  1% low, worst frame, draw calls and where the long frames went; run it on PC (Forward+, High, 1920x1080) and in
  phone mode (`--rendering-method gl_compatibility --render-thread safe -- --mobile-test --render-size=1600x720
  --quality=0`). Targets:
  PC median ≥ 144 fps and no frame over 25 ms; phone mode a steady 60 with no frame over 33 ms. Report the numbers
  for the places a change touches.
- **The renderer draws on its own thread (1.00, Windows).** `project.godot` `thread_model.windows=2`; the main thread
  queues the frame and goes on. Never ask the renderer a question in a per-frame path: a `RenderingServer` getter,
  a `Performance` render monitor, `get_image()`, `surface_get_arrays` each wait for the render thread and take the
  overlap away (the scaler's per-frame GPU-time read is why 0.97 measured so little). Read them a few times a
  second, or every 30th frame in tests. OpenGL stays on one thread: phones, `--render-thread safe` with
  `gl_compatibility` on a PC, and boot.gd's guard for a PC that falls back to OpenGL.
- **Mission checks run every time.** `python -I tools/run_mission_suite.py` runs every squad-game test (triggers,
  debug jumps, walks, chapters, seals). A new trigger needs a line in `mission._settle` and a check in
  `tests/coop_jumps.gd`.
