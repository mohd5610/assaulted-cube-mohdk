# GODOT_ARCHITECTURE.md

Phase 2: the target Godot 4.8 foundation for a faithful AssaultCube recreation. This
document does not describe the old code; it describes what the project should become
and why each piece exists.

## 1. Design rules

- One source of truth for simulation time: a 200 Hz fixed-step simulation clock in
  milliseconds. Rendering never changes simulation state.
- Use Godot for what it does well: scene tree, rendering, `Camera3D`, `InputMap`,
  `ArrayMesh`, `CanvasLayer` UI, `AudioStreamPlayer3D`, resource loading and lifecycle.
- Do not ask Jolt or `CharacterBody3D` to imitate Cube's cube-grid box movement. AC
  movement is a small, deterministic, grid-based algorithm; it is implemented directly
  over `ACMap`.
- Do not build a generic engine. Only the rules AC actually uses are recreated, with
  source references for every constant.
- Keep the existing `.acmap` maps, textures, models, audio and docs untouched.

## 2. Timing: `SimClock` and fixed 200 Hz ticks

- `project.godot` sets `physics/common/physics_ticks_per_second = 200` and
  `physics/common/max_physics_steps_per_frame = 16` (8 would drop time at low frame
  rates; 200 Hz needs headroom). Godot calls `_physics_process(delta)` at 5 ms steps.
- `SimClock` lives on `Game`. It maintains:
  - `tick`: integer tick counter, `sim_millis = tick * 5`;
  - `last_millis`: previous simulation millisecond for timers;
  - `curtime`: milliseconds advanced this tick (always 5, unless paused);
  - pause flag so pause freezes simulation time and all gameplay timers.
- Original `physicsframe()` uses `ceil(diff / 5)` microsteps per frame and
  `moveres = diff / physsteps`; fixed 5 ms ticks at 200 Hz are equivalent when frames
  arrive normally. We expose `Engine.get_physics_interpolation_fraction()` for render
  interpolation and never advance gameplay in `_process`.
- All timers in the project use `sim_millis` comparisons or countdowns decremented in
  simulation ticks:
  - weapon `gunwait`, reload, switch, scope, akimbo (AC milliseconds);
  - item respawn countdown (`spawntime()`), 250 ms item cooldown, 500 ms spawn immunity;
  - respawn timers (`tryrespawn()` 2000 ms FFA, 7500 ms bot re-add);
  - HUD blink, bob and radar sweep.
- `Time.get_ticks_msec()` and `delta` must not be used for gameplay state. Render-only
  effects (damage flash fade) may use `_process` delta but are cosmetic.

## 3. Input and camera

- `InputMap` actions (registered at startup or in `project.godot`):
  `forward` (W, Up), `backward` (S, Down), `left` (A, Left), `right` (D, Right),
  `jump` (Space, RCtrl), `crouch` (LCtrl, C, LShift), `attack` (MOUSE1),
  `secondary`/`scope` (MOUSE2), `reload` (R), `prev_weapon` (Q), `next_weapon` (E),
  `quick_nade` (G), `show_map` (LAlt), `show_scores` (Tab), `pause` (Esc),
  `slot_1..slot_8` (1..8). Defaults follow `config/resetbinds.cfg` plus the existing
  project conveniences.
- `InputRouter` (on `Player`) handles `_input` only to accumulate raw mouse motion
  `Vector2(relative.x, relative.y)` while captured. `Game._physics_process` consumes
  the accumulated delta once per simulation tick and calls the AC-equivalent
  `apply_mouse_look()`:
  - `cursor = delta / 33.0 * sensitivity_scale * scope_scale`;
  - `yaw += cursor.x * sens` (sens default 3.0, `Settings` default changed to 3.0);
  - `pitch -= cursor.y * sens`; inversion option flips sign;
  - scope scale uses `scopesensscale` default 0.5 unless `scopesens` is set;
  - clamp pitch to +-90 and wrap yaw 0..360.
- Key state is sampled from InputMap actions in the tick (edge detection for jump and
  reload). Pause and weapon-slot keys may be handled as UI events outside simulation
  where they do not affect game state.
- Camera output is computed in `_process(t)` from the previous and current simulation
  state at `f = Engine.get_physics_interpolation_fraction()`:
  - eye position = chest position + current eye height (AC `playerent::o` is eye
    position, `maxeyeheight = 4.5`, `aboveeye = 0.7` in Cube units; we keep Cube units
    for physics and convert to Godot meters with a single `UNIT` constant at render
    boundaries, 1 cube = 1 unit for now to preserve existing assets);
  - yaw/pitch from simulation, roll from strafe/turn (`movroll`/`effroll`);
  - `Camera3D.fov`: vertical FOV from AC `recomputecamera()`: horizontal `fov` default
    90 (scoped 50), `fovy = 2 * atan2(tan(fov/2), aspect)`; set `keep_aspect = KEEP_HEIGHT`
    only if using horizontal semantics, or set vertical fov directly as computed.
    Near 0.15; far from fog (`fog * 5 / 2`); fog range `(fog + 64)/8 .. fog`.
- Viewmodel is a child of the camera (or drawn by a second camera pass) with AC HUD gun
  perspective (75 degrees, near 0.3) and AC sway/kick values; it is positioned from
  simulation weapon state and rendered in `_process`.

## 4. World: `ACMap` and `WorldRenderer`

`ACMap` is the authoritative geometry object:

- Parse header, config records, entities and RLE columns; add RLE code 254 and
  `floor >= ceil -> floor = ceil - 1`; keep all `.acmap` formats the loader already
  accepts plus the current version 10 maps.
- Store per-cell arrays: `types`, `floors`, `ceils`, `wtex`, `ftex`, `ctex`, `vdelta`,
  `tags` (already partially present). Add semantics:
  - `SOLID` blocks; `CORNER` uses the corner/mip test equivalent;
  - `FHF` floor height = floor - vdelta/16 average neighbor rule; `CHF` ceiling height
    = ceil + vdelta/16 (per `physics.cpp` collide);
  - `TAGCLIP` and `TAGPLCLIP` mark clip volumes for movement; `TAGLADDER` via LADDER
    entities; water when `floor < waterlevel`.
- Entities keep **integer map coordinates** (`e.x`, `e.y` in cube cells; Godot world
  `(x, 0, -y)` mapping is applied only at the coordinate boundary). Light, playerstart,
  pickups, mapmodels, ladders/clips/flags/sounds are resolved to typed records with
  `attr1..attr4`, flags and original index. No entity is moved by the parser.
- Geometry API (all in cube-cell coordinates, one `UNIT` conversion at the API edge):
  - `cell_type(x, y)`, `floor_z(x, y)`, `ceil_z(x, y)`, `cell_flags(x, y)`;
  - `ray_cast(from, dir, max_dist)` — `raycube`-equivalent grid march for hitscan;
  - `solid_at_rect`, `corner_test`, heightfield sampling for `ACMotion`.
- Rendering (`WorldRenderer`) uses the same data:
  - one `ArrayMesh` surface per texture batch, built once per map (cached by map path);
  - AC texture scale rule: `TEXTURESCALE = 32.0`, `xf = 32 / tex_width`,
    `yf = -32 / tex_height`; walls U from min coordinate and V from `-z` (fixing the
    current double-multiplied wall UV); flats use floor/ceiling textures;
  - overbright lighting: baked/cell light is multiplied by 2 like AC's
    `setuptmu("T * P x 2")`; vertex colour carries light;
  - walls culled by the same facing rule where the cube renderer does; corner/FHF/CHF
    topology emitted from the cell data;
  - mapmodel instances use their config yaw/pitch/roll/scale and cell light
    (not unlit white), and are visual-only for hitscan; movement collision uses
    `mmcollide`-equivalent data only where AC does.
- Mapmodel/clip collision bodies are not on the hitscan path. The giant trimesh
  `StaticBody3D` is removed from gameplay collision after `ACMotion` is in place.

## 5. Movement, collision and hit volumes: `ACMotion`

- `ACMotion` implements the AC `physent` box for players and bots:
  - radius 1.1, eye height 4.5 standing / 3.375 crouched, aboveeye 0.7, maxspeed 16;
  - position stored as AC eye position (`o`) and velocity `vel`; `yaw`, `pitch`;
  - `move_step(input, curtime_ms)` = `moveplayer()` + `resizephysent()` +
    `updatecrouch()`:
    - friction 6 ground / 20 water / 30 air / 1.5 ladder;
    - `fpsfric = max(friction * 20 / curtime, 1)`; velocity update with `speed =
      curtime/1000 * maxspeed * crouch_mul`; water divisor 2000;
    - jump `vel.z = 2.0`; crouch-jump in air `vel.z += 0.3` once; optional double jump
      window; ladder vertical clamp; water damp `vel/8`;
    - gravity `dropf = 19 + timeinair/15`; `drop = dropf * ct/20/100/moveres`;
      `rise = speed/moveres/1.2`;
    - `collide(d, spawn, drop, rise)` against cube grid + clips + ladders + other
      players, then slide retries (corner, y, x, drop);
    - floor/ceiling rules: stick within 0.01, rise up to 1.26, ceiling glue 0.1,
      `vel.z = 0` on contact, `onfloor` flag;
    - eye height moves at `0.6 * speed / moveres` toward 4.5 or 3.375.
  - The simulation stores previous and current eye positions for render
    interpolation in `_process`.
- Bots use the same `ACMotion` object and cube collision; they are not `CharacterBody3D`.
- Hitboxes:
  - player body cylinder bottom at feet (`o - eyeheight`), top at eye height, radius
    1.1, oriented by pitch/4; head sphere radius 0.4 at `head` (`weapon.cpp`
    `intersectclosest()`); `hitzone` 0/1/2 body/head/other as in AC;
  - hitscan first shortens the ray with `intersectgeometry`-equivalent against the cube
    grid (including corners/FHF/CHF/water/sky rules), then tests targets; mapmodels are
    not hitscan blockers.
- `Game` resolves damage through one function used by player and bots:
  - knife: always gib, damage from `guninfo`;
  - sniper: headshot 3x and gib for player shooters (local rule documented);
  - shotgun: 21 rays, per-ray bonus/damage formula and `ceil`, gib at 63 hits;
  - push `vel += dir * (damage / 100 * pushfactor)`;
  - armour tiers and piercing through `playerstate::dodamage()` rules.

## 6. Game state and lifecycle: `Game`

- `Game` owns:
  - the loaded `ACMap`, `WorldRenderer`, `SimClock`;
  - the roster: local `Player` + `Bot` entries, each with team, score, alive state,
    respawn timestamp and AC body state;
  - item table built from map entities with `spawned`, `spawn_timer_ms`, `last_millis`;
  - match state (playing / ended), frag limit, damage events and HUD messages.
- Lifecycle order inside `Game._physics_process` (single place, mirrors AC
  `updateworld()` ordering):
  1. `sim_clock.advance()` (skip when paused/ended);
  2. consume input and apply mouse look;
  3. update local player weapon state (`updatelastaction` equivalent, reload, switch,
     attack, fire);
  4. step local player movement;
  5. step bots (`BotBrain` think + movement + weapon state);
  6. update other timers: respawn queues, item respawn countdowns;
  7. item checks/pickups (per alive player);
  8. emit events to HUD/audio and check round end.
- Spawning:
  - `find_player_start()` reproduces AC `findplayerstart()` FFA selection (scan at most
    `rnd(10)+1` spawns after `spawncycle`, nearest-enemy distance / `SECURESPAWNDIST=15`,
    prefer free or farthest);
  - `enter_map()` reproduces `entinmap()` relocation with `collide(..., spawn=true)`;
  - `spawn_player()` sets `weaponchanging = lastmillis - weaponchangetime/2` to block
    instant firing, loads spawn weapons from `spawnstate`, and sets the 500 ms pickup
    immunity via `last_spawn_millis`.
- Respawn: death -> respawn delay (2000 ms FFA, 0 arena, 5000 flags per `tryrespawn()`
  rules where relevant; bots use 7500 ms re-add delay) counted in simulation ms.
- Pickups:
  - item point `(e.x, e.y, floor + eyeheight + attr1/10)`, radius `< 2.5`;
  - `canpickup()` and `pickup()` rules from `entity.h` (clips add pistol + akimbo ammo,
    ammo adds primary, grenade adds grenades, health/helmet/armour via powerupstats,
    akimbo starts 30 s timer and full mag);
  - 250 ms per-item cooldown, 500 ms player spawn immunity;
  - respawn delay `spawntime(type)` with player-count formula; akimbo is not respawned
    after being removed (AC flags/akimbo semantics documented in plan).
- State changes are reported via signals (`player_damaged`, `player_died`, `item_picked`,
  `shot_fired`, `round_ended`) consumed by HUD/audio. No node polls another node's
  private fields.

## 7. Weapons: reusable controller

- `WeaponState` data per gun: `mag`, `ammo`, `gunwait_ms`, `reloading`, `shots`,
  `scoped_since_ms`, `akimbo_until_ms`, `next`, `prev`. Constants come from
  `WeaponDB` (verify every number against `weapon.cpp` `guninfo` table during Stage 5
  and fix mismatches; do not invent).
- `WeaponController` methods (mirroring AC names):
  - `update_last_action(now_ms)` subtracts elapsed from every `gunwait_ms`;
  - `try_attack(input, now_ms, shooter)` follows `gun::attack()`: gate on
    `now - last_action - gunwait >= 0`, reset shots when starting a burst, backdate
    `lastaction`, apply spread cube + recoil to owner velocity/pitch, fire resolvers,
    set `gunwait = attackdelay`, decrement mag, add 250 ms when empty;
  - `reload()` follows `weapon::reload()` (refuse full/empty, add `reloadtime`,
    transfer immediately, un-scope sniper);
  - `check_weapon_switch()` uses 400 ms and swaps at halfway; `select_weapon()` rules,
    akimbo substitution and quick-nade;
  - `check_akimbo()` expiry and switch-out rules, 30 s timer;
  - `sniper_scope()` state (spread 50 -> 1 over 180 ms, recoil /3 after 180 ms);
  - `fire_gun()` shared by local player and bots, calling `Game` hitscan/damage.
- Grenade projectile and explosion are a separate Stage 9 item unless implemented with
  source-verified `grenades::attack()`; until then the grenade slot/pickup exists as in
  AC but throwing is not faked.

## 8. Bots

- `Bot` node owns `ACMotion` + `WeaponController` + `BotBrain`; no direct
  `global_position` writes outside simulation.
- `BotBrain` uses AC skill data (`botmanager.cpp` `CreateSkillData`, skill 0..4;
  default skill 1):
  - reaction time, aim offsets, aim speeds, attack delay, enemy search interval,
    FOV 160, hearing 60, circle-strafe and item-search flags;
  - visibility via AC cube ray (not Godot trimesh); aim error applied as target offset;
  - movement via waypoint/A* path to target or item, with AC movement input;
  - firing through the same `WeaponController`/`Game.fire_gun()` as the player.
- Bot respawn uses the AC re-add delay (7500 ms) counted in simulation time. Bots
  pick up items with the same `try_pickup()` rules.
- Bot skill tables are copied from source in Stage 7; values not needed by single-player
  skill 1 are documented as deferred.

## 9. HUD, audio, resources and scenes

- `HUD` (`CanvasLayer`): keeps the custom-drawn layout (items, digits, crosshair, radar,
  messages, scope) but all animation time comes from `Game.sim_millis` passed via
  `Hud.sync(sim_millis, state)` in `_process`. Crosshair size uses AC
  `crosshairsize` (15) and `crosshairfx` (assault expands to 1.4x only in modes 1/3);
  sniper scope crosshair 24.0. Health colour thresholds (<=25 red, <=50 orange) remain.
  Pause/end/scoreboard stay Godot UI and are driven by explicit state.
- `AudioManager` on `Game`: `Sfx` is upgraded to use a small pool of
  `AudioStreamPlayer3D` for world events (distance attenuation) and non-positional
  players for UI/local sounds. Map ambient loops start/stop with the match. Sound
  assets already present are reused; missing AC sounds are reported, not faked.
- Resources: parsed maps cached by path (`static` cache) and textures/materials cached
  in `WorldRenderer`; models cached; no per-frame loads. `main.gd` builds the menu as
  before; additional `Settings` defaults (sensitivity 3.0) are applied.

## 10. Scene tree (target)

```
scenes/main.tscn
  Main (Node)                       scripts/main.gd
    UI built in code (menu, settings, play button)

scenes/game.tscn
  Game (Node3D)                     scripts/game.gd
    SimClock                        (inner class / RefCounted)
    MapRoot (Node3D)                scripts/world_builder.gd output
    Player (Node3D)                 scripts/player.gd (+ ACMotion)
      Camera3D
      ViewmodelRoot
    Bots (Node3D)                   scripts/bot.gd (+ ACMotion)
    Pickups (Pickup nodes)          scripts/pickup.gd (visual state from Game)
    HUD (CanvasLayer)               scripts/hud.gd
    AudioManager (Node)
    WorldEnvironment / sun
```

- `Game` is the only node that advances gameplay. `Player`, `Bot`, `Pickup` and `HUD`
  expose state and visuals; they do not own clocks or match rules.
- Signals: `Game` emits typed events; HUD/audio connect once in `setup()`.

## 11. Verification strategy

- Headless gameplay test (`tools/test_play.tscn`, rewritten) asserts with real
  simulation ticks: clock rate, movement distances/friction/jump/crouch heights against
  AC formulas, collision on walls/corners/ceilings, weapon timings and ammo, shotgun ray
  counts and damage, reload/switch/scope timing, pickup radius/cooldowns/respawn,
  hitscan blocking by walls but not mapmodels, spawn points/relocation.
- Render test (`tools/shot.tscn`): screenshots before/after fixes; compare with
  `docs/original/ac_desert_original_*.jpg` and inspect wall scale, entity placement,
  lighting, viewmodel and HUD.
- Manual/interactive check in Godot 4.8 where headless cannot cover camera feel, mouse
  capture and audio; report honestly what was not checked.
- Every source constant used in code gets a comment path; any approximation is marked
  and listed in `IMPLEMENTATION_PLAN.md`.
