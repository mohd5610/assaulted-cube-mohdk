# ENGINE_ARCHITECTURE.md

Phase 0: how original AssaultCube (Cube engine) works, how Godot 4.8 handles the same
responsibilities, and the proposed architecture for this port.

## 0. Evidence basis

- Original source: local copy at `../source/AC-master/` (assaultcube/AC). File and
  function names below are real and were read directly.
- Current project scripts and scenes were read directly (see `PROJECT_AUDIT.md`).
- Godot: `/home/mohd/.local/bin/godot`, version `4.8-stable (official)`, verified with
  read-only headless probes before any code change:
  - defaults: physics tick 60 Hz, max physics steps 8, physics engine Jolt;
  - `Node3D` physics-interpolation methods exist; the `physics/common/physics_interpolation`
    project setting does not exist in 4.8;
  - `Camera3D.KEEP_WIDTH == 0`, `Camera3D.KEEP_HEIGHT == 1`;
  - `Engine.get_physics_interpolation_fraction()` and `Engine.is_in_physics_frame()` exist;
  - `CharacterBody3D`, `InputMap`, `ResourceLoader`, `AudioStreamPlayer3D`, `NavigationAgent3D`
    exist. No Godot 3.x API is assumed.

## 1. How the original AssaultCube engine works

### 1.1 Initialisation

- `main()` (`main.cpp`) starts SDL, parses the command line, runs `initclient()` and
  `initworld()` (`clientgame.cpp`, `worldio.cpp`), then enters the main loop.
- `initworld()` calls `load_world()` (`worldio.cpp:927`) to read `.acmap` (header, map
  config records, entity list, RLE cube columns) and builds the cube array and light data.
  Map config records (`eflags & 7 == 5`) carry `mapmodel`, `texture`, `fog`, `fogcolour`,
  `mapsound`, etc.
- `initclient()` sets up the local player, default weapons, item tables and binds
  (`config/keymap.cfg` executes `config/resetbinds.cfg`; for example `W forward`,
  `LSHIFT crouch`, `RCTRL jump`, `MOUSE1 attack`, `R reload`, `Q key_prevweapon`,
  `LALT key_showmap`).

### 1.2 Main loop, frame timing and tick timing

- `main.cpp` computes `millis = SDL_GetTicks() - clockrealbase` and game time
  `curtime` (scaled by `gamespeed`).
- SDL events are pumped each iteration (`pollevent`, `injectkey`, `injectmousemove`).
- `updateworld(curtime, lastmillis)` (`clientgame.cpp:663`) is the single game update
  entry. Its order includes `physicsframe()`, `checkweaponstate()`, `shoot(player1, worldpos)`,
  `movebounceents()`, `moveotherplayers()`, `BotManager.Think()`, `movelocalplayer()`,
  `checkitems()`, `c2sinfo()`.
- `physicsframe()` (`physics.cpp:779`) is the fixed-step accumulator:
  `PHYSFPS = 200`, `PHYSFRAMETIME = 5` ms. It computes
  `diff = lastmillis - lastphysframe`, `physsteps = ceil(diff / physframetime)`, and
  runs that many discrete physics microsteps, passing `moveres = diff / physsteps`.
  `moveplayer(pl, moveres, local, curtime)` (`physics.cpp:398`) advances velocity and
  position one discrete step; a render position is interpolated (`interppos`).
- Rendering is a separate pass, `gl_drawframe()` (`rendergl.cpp:1019`), called after
  simulation with the current camera.

### 1.3 Input and camera

- Keys are translated into game commands via the keymap; commands change player input
  state (`move`, `strafe`, `jump`, `crouch`, `attack`).
- `mousemove(idx, idy)` (`physics.cpp:913`) uses default `sens = 3.0`: cursor delta is
  divided by 33, multiplied by sensitivity and scope scale, then
  `yaw += dx * cursens`, `pitch -= dy * cursens` (inverted mouse flips). Scope sensitivity
  defaults to `scopesensscale = 0.5`; `fixcamerarange()` clamps pitch to +-90 degrees and
  wraps yaw to 0..360.
- `recomputecamera()` (`rendergl.cpp:504`) computes FOV (`fov` default 90, `scopefov` 50),
  `fovy = 2 * atan2(tan(fov/2), aspect)`, near clip 0.15, far clip `fog*5/2`, and fog
  range `(fog+64)/8 .. fog`. `transplayer()` (`rendergl.cpp:595`) applies player roll,
  pitch and yaw to the camera. The HUD weapon uses its own perspective (`setperspective(75, aspect, 0.3, farplane)`).
- Pitch recoil is smoothed inside `moveplayer()`; view roll comes from strafing/turning.

### 1.4 Player physics and collision

- `moveplayer()` is a first-person box simulation, not a rigid-body solver:
  - movement direction from forward/strafe and yaw;
  - friction 6 on ground, 20 in water, 30 in air, 1.5 on ladder; per-step friction
    factor `max(friction * 20 / curtime, 1)`;
  - speed uses `curtime / 1000 * maxspeed * crouch multiplier` (crouch slows movement on
    the floor to 0.4x; maxspeed 16 for the player);
  - jump sets `vel.z = 2.0`; an optional double jump exists; crouch-jump in air adds
    `vel.z += 0.3` once;
  - gravity is `dropf = (20 - 1) + timeinair / 15`, `drop = dropf * ct / 20 / 100 / moveres`;
    rise is `speed / moveres / 1.2`;
  - ladders clamp vertical speed and only move when pressing forward/backward; water
    divides vertical velocity by 8.
- `resizephysent()` moves the eye height toward standing (`maxeyeheight = 4.5`,
  `aboveeye = 0.7`) or crouched (`maxeyeheight * 3/4 = 3.375`) at `0.6 * speed / moveres`;
  `updatecrouch()` raises/lowers the target.
- `collide(d, spawn, drop, rise)` (`physics.cpp:213`) tests a box of radius 1.1 against
  cube cells in a swept rectangle:
  - SOLID rejects the move; CORNER uses `cornertest()` and mip maps; FHF/CHF heightfields
    are handled with `vdelta`; tags `TAGCLIP` and `TAGPLCLIP` select clip volumes;
  - other players collide through `plcollide()`; mapmodels/clip entities through
    `mmcollide()`;
  - vertical resolution sticks the player when close to a floor, rises over steps up to
    1.26, glues to ceilings within 0.1, zeroes `vel.z` on floor/ceiling contact, and sets
    `onfloor` when the gap is below 0.01 (0.1 crouched); `spawn = true` places the player
    at `lo + eyeheight`.
- `moveplayer()` retries a blocked move by sliding along corners, y-only, x-only, then
  drop; player-player contact pushes back proportionally.
- Hitscan uses `raycube()` / `raycubelos()` (`physics.cpp:8`) and
  `intersectgeometry()` (`weapon.cpp:435`) with the same cube/corner/heightfield rules.
  Mapmodels and clip entities do not block hitscan, only map geometry does.

### 1.5 World, entities and items

- `world.h` defines cube types SOLID=0, CORNER=1, FHF=2, CHF=3, SPACE=4, SEMISOLID=5 and
  the cube struct (floor, ceil, wall/floor/ceil textures, vdelta, tags). `rldecodecubes()`
  (`worldio.cpp:172`) decodes columns with run-length codes (255 repeats, 254 legacy,
  253 solid, default 8-byte cube); `floor >= ceil` is clamped to `ceil - 1`.
- Total cells = `1 << (2 * sfactor)` (all shipped maps use sfactor 8, 256x256).
- Entities are 16-byte records at `header_size + i*16`. Positions are integer cube
  coordinates, not cell centers. `gotoplayerstart()` (`clientgame.cpp:717`) places the
  player at `(e.x, e.y, e.z)` with yaw `attr1/10`, then `entinmap()` relocates if blocked.
  `findplayerstart()` (`clientgame.cpp:727`) implements FFA anti-spawn-kill selection
  with `SECURESPAWNDIST = 15`.
- Mapmodels and items render at `(e.x, e.y, floor + offset)`: `renderent()` in
  `entities.cpp` uses `e.x, e.y` and `attr1/10` elevation for pickups with a bob of
  `(1 + sin(lastmillis/100 + e.x + e.y))/20`; `rendermapmodels()` uses `mmi->zoff + attr3/5`.
- Items are picked up in `checkitems()` / `trypickup()` / `pickupeffects()`
  (`entities.cpp:451/394/355`): the check point is `(e.x, e.y, floor + eyeheight + attr1/10)`
  and distance must be `< 2.5`; a 250 ms per-item cooldown and a 500 ms post-spawn
  immunity apply. `spawntime()` (`server.cpp:1812`) computes respawn seconds from player
  count (clips/ammo `np*2`, grenade `np+5`, health `np*5`, helmet/armour 25, akimbo 60;
  `np` is 4 for <3 players, 2 for >4, else 3). `checkitemspawns()` counts down in the
  server simulation clock.
- `playerstate::dodamage()` (`entity.h`) applies tiered armour reduction and piercing.
  `playerent::respawn()` sets a half weapon-change delay so respawned players cannot
  fire immediately.

### 1.6 Rendering pipeline, materials and models

- `render_world()` (`worldrender.cpp:297`) walks the cube grid and emits visible faces;
  `render_wall()` culls walls by facing direction and corner cells use mip-mapped
  geometry; per-cube lighting comes from cell colours and neighbor interpolation.
- `rendercubes.cpp` uses `texturescale = 32.0`, UV `xf = TEXTURESCALE / tex.xs`,
  `yf = -TEXTURESCALE / tex.ys`; wall U starts at the minimum coordinate and V is `-z`.
- World/model drawing uses overbright lighting (`setuptmu(0, "T * P x 2")` in
  `rendergl.cpp`), so sampled light is multiplied by 2 before clamping.
- `rendermodel()` (`rendermodel.cpp`) draws MD2/MD3 models with per-model animation
  types and tags (`modelattach`), tinted by the cube light at the model position
  (`glColor3ub(s->r, s->g, s->b)`). Pickups use `renderent()`; mapmodels use `renderattr`
  fields for yaw/pitch/roll and scale.

### 1.7 Weapons and combat

- A `guninfo` table defines per-weapon model, reload time, attack delay, damage,
  piercing, spread, recoil, magazine size, kick and push factor; `weapon` subclasses hold
  runtime state.
- Timing is millisecond-based. `updatelastaction(d, millis)` (`weapon.cpp:22`) subtracts
  elapsed time from every gun's `gunwait` and sets `lastaction`. `gun::attack()`
  (`weapon.cpp:1376`) requires `lastmillis - lastaction - gunwait >= 0`, sets
  `gunwait = attackdelay`, applies spread and recoil, spawns the shot, damages by
  hitscan, and decrements the magazine. Empty magazines add 250 ms `gunwait`.
- `weapon::reload()` (`weapon.cpp:968`) refuses at full magazine/empty reserve, sets
  `gunwait += reloadtime`, and immediately transfers bullets. `checkweaponswitch()`
  (`weapon.cpp:28`) uses `weaponchangetime = 400` ms, swapping at halfway. Akimbo has a
  30 s timer and expiry rules (`checkakimbo()` `weapon.cpp:1682`).
- Sniper `setscope()` (`weapon.cpp:1535`) tracks scope time: spread drops linearly
  from 50 to 1 over 180 ms; reload un-scopes. Shotgun fires `SGRAYS = 21` rays with the
  constants in `entity.h`; `raydamage()` (`weapon.cpp:778`) computes bonus within 5 cubes,
  counts ray hits by body zone, applies `ceil`, and gibs at 63 hits. Sniper headshots
  (`hitzone == 2`, head sphere radius 0.4) deal 3x damage and gib when the shooter is
  `player1`; knife always gibs. `hitpush()` (`weapon.cpp:632`) adds
  `dir * (damage / 100 * pushfactor)` to velocity.
- `shoot()` (`weapon.cpp:1673`) and `checkweaponstate()` drive local weapon state; the
  server re-validates hits in `serverevents.h` and applies `serverdamage()` /
  `serverpickup()` (`server.cpp:1886/1831`).

### 1.8 Audio and networking

- Audio plays through a sound manager with 3D attenuation and loops for map sounds and
  footsteps; `audiomanager` is fed by game events.
- The game is client/server. The server owns `gamemillis`, items, damage, frags and
  respawns; clients send inputs and shots (`c2sinfo`), the server sends events
  (`serverevents.h`: `SV_ITEMACC`, `SV_ITEMSPAWN`, `SV_DAMAGE`, `SV_DIED`, etc.). In
  single-player the local server runs in the same process (`server.cpp`).

## 2. How Godot 4.8 handles equivalent responsibilities

| Responsibility | Godot 4.8 facility | Behaviour / limit |
|---|---|---|
| Main loop | `SceneTree`; `_physics_process(delta)` and `_process(delta)` | `_physics_process` runs at fixed `physics/common/physics_ticks_per_second` (default 60, max 8 steps per frame). `_process` runs per rendered frame with variable delta. |
| Time | `Time`, `Engine` | No shared game-time clock; each script uses `Time.get_ticks_msec()`, `delta`, or timers. We must provide one simulation clock. |
| Physics | `PhysicsServer3D` (Jolt default in 4.8), `CharacterBody3D`, `move_and_slide()` | Rigid-body / capsule / trimesh physics. No swept cube-grid box physics, no AC corner/FHF/CHF rules, no `onfloor` gap of 0.01. |
| Input | `Input`, `InputMap`, `InputEventKey/MouseMotion` | Action map, physical keycodes, mouse mode capture. Mouse motion is delivered as events; it must be accumulated and sampled by the simulation. |
| Camera | `Camera3D` (`fov`, `keep_aspect`, `near`, `far`, `rotation`, `projection`) | FOV is vertical unless `keep_aspect = KEEP_HEIGHT` (verified). Viewmodel can be a separate `Camera3D`/`SubViewport` or rendered with a separate pass. |
| Rendering | `MeshInstance3D`, `ArrayMesh`, `StandardMaterial3D`/`ShaderMaterial`, `WorldEnvironment` | One draw call per mesh; materials can be unshaded or custom. `vertex_color_use_as_albedo` exists. No built-in Cube-style per-cube light interpolation. |
| Models | `ResourceLoader`, `ImporterMesh`, or custom loaders | GLB/GLTF import is Godot's path; this project already has custom MD2/MD3 loaders and real AC assets, so keep custom loaders and build `ArrayMesh`/surfaces. |
| Resources | `ResourceLoader.load`, `PackedScene`, `preload` | Synchronous loads on the main thread; background loading via `ResourceLoader.load_threaded_request`. |
| Audio | `AudioStreamPlayer`, `AudioStreamPlayer3D` | 3D attenuation and looping built in. |
| UI/HUD | `CanvasLayer`, `Control._draw()`, `Label`, `Button` | Immediate-mode drawing in `_draw()`; layout in 2D. |
| Scene/lifecycle | `Node` enter/exit tree, signals, `queue_free()` | Autoloads for global services; scenes for map match. |

## 3. Which original systems need to be recreated

1. **Simulation clock and 200 Hz discrete ticks** with millisecond weapon/item timers.
2. **AC player movement and collision** against the 256x256 cube grid, including
   friction, gravity, jump/crouch/double-jump, eye height, ceiling/floor rules, FHF/CHF,
   CORNER, clips, ladders, water and player-player push.
3. **AC hitscan geometry**: cube-marched rays and `intersectgeometry` equivalence,
   nearest-target selection, head/body hit zones, shotgun per-ray counting, damage and
   armour rules, push.
4. **AC map semantics**: integer entity coordinates, `floor/ceil` clamp, RLE 254,
   cube tags/clip volumes, map config parsing, spawn selection (`entinmap`,
   `findplayerstart`, `SECURESPAWNDIST`), item spawn timings.
5. **Weapon state machine** in simulation milliseconds: `gunwait`, reload, switch delay,
   scope timing, akimbo timer, fire spread/recoil, shotgun, knife, sniper zoom.
6. **Item lifecycle** on the simulation clock (respawn, bob phase, 250/500 ms rules).
7. **Bot simulation** integrated with the same physics, hitscan and clock.
8. **World rendering compatibility** for the existing Art assets: correct UV scale,
   overbright lighting, face/corner handling, mapmodel lighting and transforms.
9. **HUD semantics** driven by simulation time (crosshair size/colour, blink, radar).

## 4. Which systems Godot already provides

- Window, renderer, scene tree, frame loop and fixed-step callbacks.
- Input event delivery, action mapping and mouse capture.
- `Camera3D` projection, FOV/aspect/clip planes and per-frame transforms.
- `MeshInstance3D`/`ArrayMesh` rendering, materials, shaders, lights, fog,
  environment, viewport scaling.
- `CanvasLayer`/`Control` drawing and UI input for HUD and menus.
- `AudioStreamPlayer3D` for positional sounds.
- `ResourceLoader` and `PackedScene` for assets, plus `Tween`, `Timer`, signals for UI.
- `NavigationServer3D`/`AStarGrid2D` for high-level bot path planning (not AC bot
  behaviour, but usable as a path helper).

## 5. Systems that should use native Godot functionality

- Scene tree, node lifecycle and signals.
- Rendering of the generated world mesh, models, particles and HUD.
- Camera projection and viewport handling.
- InputMap action registration and mouse capture; raw mouse events via `_input`.
- `AudioStreamPlayer3D` for positional sound playback (panner/attenuation/loops).
- Resource loading and scene instancing.
- Menus, pause and settings UI.
- `AStarGrid2D` or the existing `AStarGrid2D`-like path helper for bot routes if it
  remains the simplest reliable route; final movement is still AC movement.

## 6. Systems that need custom GDScript

- `SimClock`/tick scheduler and all millisecond timers.
- Cube-grid collision and movement (`ACMotion`, `ACMap` spatial queries), including
  rays, corners, heightfields, clips, ladders and player collisions.
- Hitscan/melee/shotgun target tests and AC damage table.
- Map parser extensions and entity resolution rules.
- Weapon state machine, ammo/reload/switch/scope/akimbo timing, recoil/spread.
- Item pickup/respawn logic and pickup immunity.
- Bot controller using AC movement and skill parameters (reaction, aim error, aim
  speed, attack delay, FOV, hearing, item searching).
- HUD clock-driven pieces (crosshair, blinking, radar orientation) where built-in
  widgets do not match AC.
- Render helpers: world mesh generation with AC UV/light rules, MD2/MD3 frame/tag
  animation, viewmodel positioning.

## 7. Behaviours that cannot be reproduced exactly, and why

- **OpenGL immediate-mode rendering and fixed-function texture env**: Godot uses a
  Vulkan/Forward+ pipeline. Vertex positions and UVs can match, but blending, mip
  selection, driver-specific filtering and exact overbright rounding will differ.
- **Exact physics floating-point results**: AC uses 32-bit floats and a specific
  compiler; GDScript `float` is 64-bit and expression grouping differs. Tuning and test
  tolerances are needed; values are copied, not invented.
- **Frame pacing/interpolation**: AC renders with an interpolated position between
  fixed physics microsteps. We can interpolate manually in `_process`, but render
  timestamps and SDL timing never match exactly.
- **Original engine sound mixer/HRTF**: Godot's 3D audio panner and resampler differ in
  attenuation curves and mixing.
- **AC network protocol/server model**: this is a local single-player recreation.
  Server-side validation logic is mirrored locally (spawntime, pickup rules, damage)
  but there is no ENet compatibility or online play.
- **GLSL shader/model skin quirks** and legacy MD2/MD3 edge cases: custom loaders can
  decode frames and tags, but obscure flags/anim blends may differ.
- **Full 1:1 wall/corner culling geometry for every map topology**: we will implement
  the documented heightfield/corner rules and verify visually; remaining differences
  must be listed rather than hidden.

## 8. Proposed architecture for the recreation

```
Main (main menu) -> game.tscn (Game node)
  Game (Node3D)                    <- owns session state
    SimClock (service)             <- 200 Hz ticks, millis(), pause-aware
    ACMap (loaded .acmap)          <- grid, tags, entities, cube queries
    WorldRenderer (Node3D)         <- ArrayMesh batches, mapmodels, lights
    Player (Node3D)                <- ACMovement + weapon/item state, no reliance on CharacterBody
    Bots (Node3D each)             <- ACMovement + BotBrain
    Pickups (Pickup nodes/entities) <- visual + AC item lifecycle
    Camera3D (child of Player)     <- recomputecamera equivalent in _process
    Viewmodel (Node3D)             <- child of camera, own near/fov handling
    HUD (CanvasLayer)              <- simulation-time driven
    Audio (AudioManager)           <- positional playback
```

- **Timing**: `SimClock` advances only in `_physics_process` at 200 Hz
  (`physics_ticks_per_second = 200`). The simulation tick uses a 5 ms step and
  millisecond counters; `curtime` for player movement is the fixed millisecond tick.
  No gameplay code reads `Time.get_ticks_msec()`; visual-only effects in `_process` may
  use render delta but must not feed game state.
- **Input**: actions registered in `project.godot`/InputMap. `_input` accumulates mouse
  delta; the next simulation tick applies it through an AC-style `mousemove` function
  in units of `sens = 3.0` and `/33`. Keys are polled through action strengths at tick
  time. Camera transforms are updated from simulation state in `_process` with the
  physics interpolation fraction.
- **Physics**: custom cube-grid movement. `CharacterBody3D`, `move_and_slide()` and the
  giant trimesh collision body are removed from the gameplay path. Jolt stays the
  project default but is not asked to emulate Cube physics. `ACMotion` exposes the
  AC functions directly (`collide`, `move_player`, `ray_cube`, corner and heightfield
  helpers).
- **World**: `ACMap` is the single source of truth for geometry and entities. The
  renderer builds meshes once from cube data with AC UVs (`TEXTURESCALE = 32`) and
  per-vertex light (overbright x2). Maps load in 2-3 frames across scene setup; no
  per-frame allocation.
- **Game state**: `Game` owns match state, scores, respawn queues, item spawn timers
  and bot roster. Entities report events (death, pickup, shot) through the game state,
  matching server-side ownership rather than per-node timers.
- **Entities**: `Player` and `Bot` share `ACMovement`/hitbox/damage code. Pickups are
  lightweight entities driven by `Game`; their node only renders the current state.
- **Weapons**: a `WeaponState` resource per gun (ammo, mag, gunwait, reload timer) and a
  `WeaponController` that mirrors `gun::attack`, `weapon::reload`, `checkweaponswitch`,
  `setscope`, `checkakimbo`, `raydamage` and `shotgun` formulas. Bots call the same
  resolver with bot shooter data.
- **Audio**: `AudioManager` listens to the same events and uses `AudioStreamPlayer3D`
  with AC-named assets already present in `assets/audio`.
- **HUD**: HUD reads simulation state and `sim_millis`; UI layout remains Godot-native.

### Mapping table

| Original AssaultCube system | Original source | Godot equivalent | Port strategy |
|---|---|---|---|
| Main loop | `main.cpp` SDL loop, `updateworld()` (`clientgame.cpp:663`), `gl_drawframe()` (`rendergl.cpp:1019`) | `SceneTree`; `_physics_process`, `_process` | Adapt: `Game._physics_process` steps the sim; `_process` renders/interpolates |
| Timing / physics ticks | `physicsframe()`, `moveplayer(pl, moveres, local, curtime)` (`physics.cpp:779`, `398`) | fixed physics ticks (`physics_ticks_per_second=200`), `Engine.get_physics_interpolation_fraction()` | Recreate 5 ms microsteps and millisecond timers in `SimClock` |
| Input / keymap | `injectkey()`, `injectmousemove()`, `mousemove()` (`physics.cpp:913`), `config/resetbinds.cfg` | `InputMap`, `_input`, `InputEventMouseMotion` | Adapt: actions + accumulated mouse delta, default `sens=3.0` |
| Camera | `recomputecamera()`, `transplayer()` (`rendergl.cpp:504`, `595`), `fixcamerarange()` (`physics.cpp:893`) | `Camera3D` | Recreate FOV/fog/roll/pitch/yaw; manual interpolation in `_process` |
| Physics | `collide()` (`physics.cpp:213`), `cornertest()`, `plcollide()`, `mmcollide()`, `resizephysent()` | Jolt `PhysicsServer3D` / `CharacterBody3D` (not suitable for AC box rules) | Recreate in custom `ACMotion` over `ACMap` |
| World | `load_world()`, `rldecodecubes()` (`worldio.cpp:927`, `172`), `render_world()`/`render_wall()` (`worldrender.cpp`) | custom `ACMap` parser + `ArrayMesh` | Adapt: extend parser, fix entity semantics, AC UV/light, custom cube collision |
| Entities and items | `renderent()`, `rendermapmodels()` (`entities.cpp`), `checkitems()`, `trypickup()`, `pickupeffects()` (`entities.cpp:451/394/355`), `spawntime()` (`server.cpp:1812`) | Node-based entities, `Game` state | Adapt: integer positions, sim-clock lifecycle, 250/500 ms rules |
| Weapons | `gun::attack()` (`weapon.cpp:1376`), `weapon::reload()` (`weapon.cpp:968`), `updatelastaction()` (`weapon.cpp:22`), `raydamage()` (`weapon.cpp:778`), `hitpush()` (`weapon.cpp:632`), `setscope()` (`weapon.cpp:1535`) | Weapon controller + custom hitscan | Recreate behaviour and formulas in GDScript |
| Models / animation | `rendermodel()` (`rendermodel.cpp`), MD2/MD3 loaders in `model.cpp` | custom loaders + `ArrayMesh` / `MeshInstance3D` | Adapt: keep asset formats, add frames/tags needed for weapons/players |
| Rendering / materials | `rendergl.cpp` (`setuptmu` overbright), `rendercubes.cpp` | `StandardMaterial3D`/`ShaderMaterial`, `WorldEnvironment` | Adapt: correct UVs, overbright x2, cell light |
| Audio | `audiomanager`, `mapsound` | `AudioStreamPlayer3D`, `AudioStreamPlayer` | Adapt: positional playback and loops |
| Game state / networking | `server.cpp`, `serverevents.h`, `clientgame.cpp` | `Game` node, signals, local ownership | Adapt: local authoritative state; no ENet protocol |
| HUD / menus | `renderhud.cpp` (`drawcrosshair()` `renderhud.cpp:212`, `drawradar()` `:693`, `drawminimap()` `rendergl.cpp:804`) | `CanvasLayer` + `Control._draw()` / built-in UI | Adapt: clock-driven HUD, keep Godot menus |

## 9. Port boundaries

- Do not build a generic engine. Only the cube-grid rules AC actually needs are
  recreated.
- Use Godot for rendering, scene lifecycle, input delivery, UI, audio and resources.
- Every constant used in gameplay must cite the AC source line/file in code comments
  or the implementation plan; no value is guessed.
- If an AC behaviour is not implemented, it is recorded in `IMPLEMENTATION_PLAN.md` and
  the final report rather than replaced with an unrelated feature.
