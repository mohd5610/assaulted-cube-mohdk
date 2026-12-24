# IMPLEMENTATION_PLAN.md

Phase 3: staged, controlled implementation. No stage starts before the four documents
exist. A fresh full-project backup is made before Stage 1. Each stage is validated in
Godot 4.8 and recorded; features not completed are listed under "Deferred" instead of
being claimed.

## Global rules

- Preserve `assets/`, `docs/original/`, existing maps and derived light files. Never
  delete working assets or rewrite maps.
- One subsystem at a time; keep a working game after each stage. Use real AC source
  values, never invented ones.
- Use simulation milliseconds (`SimClock`) for all gameplay decisions; `_process` only
  renders and interpolates.
- Add source-file comments for copied constants.
- Tests run headless at 200 Hz through the real `Game` scene where possible; screenshots
  through `tools/shot.tscn`; manual/interactive checks only where headless cannot
  validate (mouse feel, audio). Report unverified items.
- After each stage: update this plan's status table and a change log
  (`docs/PORT_CHANGELOG.md`).

## Stage 0 - Backup and baseline

- Source refs: n/a.
- Files: whole project copied to a sibling backup directory
  `backup_pre_engine_first_<date>/` (outside the project), excluding nothing.
- Behaviour: baseline build/test/screenshot recorded before edits.
- Tests: run old `tools/test_play.tscn`; take one `tools/shot.tscn` screenshot of
  `ac_desert`.
- Risks: stale imports in `.godot`; back up everything including `.godot`? Exclude
  `.godot` cache from backup only if space is an issue; assets and scripts must be
  included. No source edits in this stage.

## Stage 1 - Engine foundation and timing

- Source refs: `main.cpp` millis loop; `physics.cpp` `PHYSFPS 200`,
  `PHYSFRAMETIME 5`, `physicsframe()`; `clientgame.cpp` `updateworld()` order;
  `weapon.cpp` `updatelastaction()`.
- Files: `project.godot`, `scripts/game.gd` (new `SimClock`/tick order), `scripts/settings.gd`
  (sensitivity 3.0, retain other values), plus a new `scripts/sim_clock.gd` if useful.
- Expected behaviour:
  - project physics tick = 200, max steps = 16;
  - `Game._physics_process` advances simulation exactly 5 ms per tick when playing and
    freezes when paused or ended; `sim_millis` exposed to all nodes;
  - all gameplay timers (respawn, items, bots, weapons) read simulation time;
  - `_process` never changes gameplay state.
- Tests: headless test prints 200 physics frames/sec simulated, 5 ms/tick; pause for
  500 real ms -> `sim_millis` unchanged; resume -> continues; timer test.
- Risks: existing scripts that assume `delta` in `_process` need adaptation; physics
  interpolation must not double-advance players.

## Stage 2 - Player physics and movement

- Source refs: `physics.cpp`: `moveplayer()`, `collide()`, `cornertest()`,
  `plcollide()`, `mmcollide()`, `resizephysent()`, `updatecrouch()`, `fixcamerarange()`;
  constants `PHYSFPS 200`, radius 1.1, maxeyeheight 4.5, aboveeye 0.7, maxspeed 16;
  `weapon.cpp` jump/crouch input rules (`attack()`, `mousemove()`).
- Files: new `scripts/ac_motion.gd`; `scripts/ac_map.gd` spatial queries; `scripts/player.gd`
  replaced in gameplay path (old `CharacterBody3D` removed); `scripts/game.gd` tick order.
- Expected behaviour:
  - first-person box movement on the cube grid at 200 Hz with AC friction, speed,
    gravity, jump, crouch-jump, double-jump, crouch eye height 4.5 <-> 3.375 at AC rate,
    ladder/water hooks, clip tags, ceiling/floor rules (`vel.z = 0` on contact, 0.01 /
    0.1 floor gap, 1.26 step rise), wall sliding retries, player-player push;
  - spawn placement via `entinmap()` equivalent;
  - no use of `CharacterBody3D` or trimesh collision for player movement.
- Tests: headless scripted inputs assert: gravity drop matches
  `drop = (19 + timeinair/15) * ct/20/100`; jump apex/timing; landing zeroes `vel.z`;
  crouch eye height reaches 3.375 and back; wall stops horizontal motion with velocity
  retained; ceiling stops rise; step rise; slide along wall; two-player collision;
  map spawn relocation.
- Risks: GDScript float differences vs C++ (use tolerances); corner/FHF/CHF geometry
  details; old test helpers tied to `CharacterBody3D`.

## Stage 3 - Camera and mouse handling

- Source refs: `physics.cpp` `mousemove()`, `fixcamerarange()`; `rendergl.cpp`
  `recomputecamera()`, `transplayer()`, `gl_drawframe()`; `config/resetbinds.cfg` binds.
- Files: `project.godot` `[input]` actions; `scripts/player.gd` input accumulation and
  camera; `scripts/hud.gd` scope/crosshair reads; `scripts/settings.gd`.
- Expected behaviour:
  - InputMap actions for movement/weapons/scoreboard/pause; mouse captured during play;
  - raw mouse delta accumulated in `_input`, applied once per tick with AC formula
    (`/33 * sensitivity`, default 3.0, scope scale 0.5, pitch clamp +-90, yaw wrap);
  - camera recomputed per render frame with AC FOV (90/50, vertical conversion),
    near/far/fog planes, pitch/yaw/roll, position interpolation;
  - jump edge not accepted while crouched; double-jump window rule.
- Tests: headless synthetic `InputEventMouseMotion` -> yaw/pitch deltas match formula;
  pitch clamp at +-90; InputMap action names exist; camera fov changes when scoped.
- Risks: InputMap edits to `project.godot` syntax; headless mouse capture no-op; ensure
  UI menus still receive clicks when mouse visible.

## Stage 4 - Map geometry, collision and rendering

- Source refs: `worldio.cpp` `load_world()`, `rldecodecubes()`; `world.h` cube struct;
  `worldrender.cpp` `render_world()`/`render_wall()`; `rendercubes.cpp` TEXTURESCALE;
  `rendergl.cpp` overbright `setuptmu`; `entities.cpp` `renderent()`, `rendermapmodels()`;
  `clientgame.cpp` `gotoplayerstart()`, `findplayerstart()`, `SECURESPAWNDIST`.
- Files: `scripts/ac_map.gd`, `scripts/world_builder.gd`, `scripts/game.gd` spawns,
  `scripts/pickup.gd` positions, `scripts/bot.gd` positions, `tools/shot_driver.gd`.
- Expected behaviour:
  - parser: RLE 254, `floor >= ceil` clamp, integer entity positions (no half-cell
    shift, no parser relocation for items/mapmodels), config fields used by renderer;
  - renderer: fix wall UV double scale to AC `TEXTURESCALE = 32` rule; overbright x2
    light; cell/corner/heightfield topology; mapmodel light and transforms; visual
    mapmodels do not block hitscan;
  - collision: `ACMap` helpers return SOLID/CORNER/FHF/CHF/clips/water consistently for
    `ACMotion` and hitscan;
  - spawns: `findplayerstart()` FFA scan + `entinmap()` relocation.
- Tests: parser checks on all 44 maps (no exceptions, expected entity counts/positions
  against raw bytes); screenshot comparison of `ac_desert` (UV density, lighting,
  positions); ray tests through flat/corner/FHF/CHF/sky/water; movement on slopes/steps;
  spawn points are open after `entinmap()`.
- Risks: changing mesh generation can expose pre-existing cracks/lighting issues; some
  maps may use unsupported config records or old cube versions; keep fallbacks and log
  unsupported records instead of crashing. Avoid rewriting the asset converters unless
  required.

## Stage 5 - Weapons and viewmodels

- Source refs: `weapon.cpp`: `updatelastaction()`, `gun::attack()`, `shotgun::attack()`,
  `shotgun::attackphysics()`, `sniperrifle::setscope()`, `sniperrifle::reload()`,
  `knife::attack()`, `shoot()`, `intersectclosest()`, `intersectgeometry()`,
  `raydamage()`, `hitpush()`, `weapon::reload()`, `checkweaponswitch()`,
  `selectweapon()`, `checkakimbo()`; `entity.h` weapon table and shotgun constants;
  `rendergl.cpp` `sethudgunperspective()`; `renderhud.cpp` scope/crosshair.
- Files: `scripts/weapon_db.gd`, new `scripts/weapon_controller.gd`, `scripts/player.gd`,
  `scripts/bot.gd`, `scripts/game.gd`, `scripts/md2_loader.gd`/`md3_loader.gd` (frames/
  tags only if needed), `scripts/hud.gd`.
- Expected behaviour:
  - weapon state machine in simulation ms: fire rate gate (`lastaction` + `gunwait`),
    auto/single, 250 ms empty-mag penalty, reload rules (immediate transfer, timers,
    sniper unscope), switch 400 ms and swap at halfway, akimbo timer/expiry, quick-nade;
  - spread cube and recoil to velocity/pitch; sniper scope timing 180 ms; shotgun 21
    rays, AC damage formula with distance bonus at eye position, gib at 63 hits;
    sniper 3x headshot/gib; knife gib; armour/piercing/push;
  - hitscan shortened by cube-grid `intersectgeometry` equivalent, nearest target,
    head sphere radius 0.4 + body cylinder; mapmodels never block hitscan;
  - shared resolver for player and bots (bot fire no longer a separate formula);
  - viewmodel positioning/fov/light close to AC; reload/switch visible state.
- Tests: timing tests at 200 Hz (assault 100 ms delay, sniper reload, switch 400 ms,
  scope spread curve); ammo/reload edge cases; headshot and shotgun damage numbers vs
  hand-computed AC formulas; wall vs mapmodel hitscan tests; bot-vs-player shotgun
  damage; recoil delta; push velocity.
- Risks: `WeaponDB` constants may differ from `guninfo` table — verify all and fix with
  source citations; bot weapon integration depends on Stage 7; grenade throwing is not
  claimed until Stage 9 if not implemented.

## Stage 6 - Entities and pickups

- Source refs: `entities.cpp` `renderent()`, `pickupeffects()`, `trypickup()`,
  `checkitems()`; `entity.h` `playerstate::canpickup()`, `pickup()`, `dodamage()`;
  `server.cpp` `spawntime()`, `checkitemspawns()`, `serverpickup()`,
  `setpickupspawn()`.
- Files: `scripts/pickup.gd`, `scripts/game.gd`, `scripts/ac_map.gd`, `scripts/player.gd`,
  `scripts/weapon_db.gd`, `scripts/hud.gd`.
- Expected behaviour:
  - pickup visual position `(e.x, e.y, floor + attr1/10)` (Cube elevation `ENTSCALE10`),
    bob `(1 + sin(sim_ms/100 + e.x + e.y))/20`, spin `sim_ms/10`;
  - collection point `(e.x, e.y, floor + eyeheight + attr1/10)`, distance `< 2.5`,
    per-item 250 ms cooldown, player 500 ms post-spawn immunity, `canpickup`/`pickup`
    rules (clips also add akimbo ammo, health/helmet/armour caps, akimbo timer);
  - respawn in sim ms via `spawntime()` with player-count rules, helmet/armour 25 s,
    akimbo 60 s; akimbo removal after expiry/pickup per AC semantics;
  - no pickup timer in the visual node; `Game` owns item state.
- Tests: spawn a player over a health item at 50 hp -> +X per powerupstats; repeated
  pickup blocked during 250 ms; after respawn blocked 500 ms; respawn timer equals
  `spawntime()` at 2/3/4/5 players; item coordinates and bob phase; akimbo 30 s expiry.
- Risks: player-count definition (`numplayers()` includes bots? verify against
  `server.cpp`); initial item state on match start; pickup radii near walls.

## Stage 7 - Bots and combat

- Source refs: `bot/botmanager.cpp` `CreateSkillData()` and Think loop; `physics.cpp`
  movement/collision; `weapon.cpp` shared fire/damage; `server.cpp` bot respawn/re-add
  delay; `bot/*.cpp` AI files as needed.
- Files: `scripts/bot.gd`, new `scripts/bot_brain.gd` (if split), `scripts/pathfinder.gd`,
  `scripts/game.gd`, `scripts/ac_motion.gd`, `scripts/weapon_controller.gd`.
- Expected behaviour:
  - bots use `ACMotion` and cube collision, stand on floors, cannot walk through walls,
    can be blocked/fall; follow waypoints around the map;
  - AC skill 1 defaults: reaction, aim offsets/speeds, attack delay, FOV 160, hearing
    60, circle strafe, item search; skill 0..4 table copied from source;
  - shared visibility (cube ray) and shared weapon firing/damage; bot respawn uses AC
    re-add delay in sim ms; bots pick up items with shared rules;
  - bot visuals show weapon and alive/dead state; no wallhack through geometry.
- Tests: headless: bot movement collides with wall; bot spawns on floor; bot shot
  damages player using shared resolver; player headshot on bot kills/gibs correctly;
  bot respawn time; bot visibility blocked by wall; bot uses skill 1 aim delay.
- Risks: AC bot AI is large; full 1:1 tactical behaviour is out of scope for this pass.
  Implement a faithful skill-driven combat/movement core and document the rest as
  deferred rather than calling it complete.

## Stage 8 - HUD and menus

- Source refs: `renderhud.cpp` `drawcrosshair()` (`:212`), `drawradar()` (`:693`),
  HUD item positions; `rendergl.cpp` `drawminimap()` (`:804`); `config/resetbinds.cfg`.
- Files: `scripts/hud.gd`, `scripts/player.gd`, `scripts/game.gd`, `scripts/main.gd`.
- Expected behaviour:
  - HUD animation from `Game.sim_millis`; crosshair sizes per AC settings
    (`crosshairsize`, assault `crosshairfx` 1.4x, sniper scope 24); scope overlay;
    health/armour/weapon/grenade digits; radar orientation/minimap approach documented
    (vicinity radar is the target; if only the existing generated map remains for this
    pass, mark that difference);
  - kill messages, damage flash, dead overlay from sim state;
  - menus/pause/end/scoreboard remain Godot-native functional; no fake AC menu claims.
- Tests: crosshair colour/size logic pure function; pause freezes HUD animation;
  screenshot of desert + HUD; menu play button opens game with default settings.
- Risks: exact AC bitmap font is unavailable; generated radar texture differs from
  `drawminimap()`; document visual differences.

## Stage 9 - Remaining modes and features (deferred unless source-verified)

- Grenade projectile/explosion (`weapon.cpp` `grenades::attack()`, `EXPDAMRAD`, damage
  rules), CTF/flag/arena/LSS/TOS modes (`server.cpp` mode rules), sound entities/loops
  and positional audio, full bot AI/team logic, map sound effects, complete corner
  rendering/culling parity, old map format support beyond what exists, online play.
- Each item requires its own source references and tests before being called authentic.

## Status and change log

| Stage | Status | Notes |
|---|---|---|
| 0 Backup + baseline | done | Backup `backup_pre_engine_first_2026-12-22`; baseline test/screenshot recorded. |
| 1 Timing | implemented, core tested | 200 Hz / 5 ms sim clock in `Game`; `clock_advances_5ms_per_tick` passes. Pause freeze not tested live. |
| 2 Player physics | implemented, partial tests | `ACMotion` cube physics replaces `CharacterBody3D`; speed/axis/friction/jump/land/crouch eyeheight tested. Wall slide, ceiling, step rise, push, ladders/water not yet tested; one microstep per tick and base-level corners are approximations. |
| 3 Camera/input | implemented, partial tests | InputMap actions + AC mouse sensitivity test pass (3.0 deg / 33 px). Scope FOV and live mouse capture not tested interactively. |
| 4 Map/render | implemented, partial tests | Parser fixes, unsigned vdelta, ray_cube/ray_clear, UV fix, trimesh collision removed; parser/slope/item/clip tests + screenshot inspection done. All 44 maps, water/sky ray edge cases not tested; sky/fog/HUD font differ visibly. |
| 5 Weapons | implemented, partial tests | Shared hitscan resolver, assault 22 dmg/x5 kill, sniper 3x headshot+gib+2 frags, shotgun 63 rays+close bonus 74 dmg tested. `world_aim_ac` approximates AC `worldpos` depth read with a map ray; knife, reload/switch/scope timings, akimbo, grenades not tested. |
| 6 Pickups | implemented, core tested | Sim-owned item state; health pickup 50->83, 500 ms spawn immunity, 250 ms cooldown, 10 s respawn at 5 players tested. Other pickup types/timings not tested. |
| 7 Bots | simplified core | `ACMotion` bots, 200 Hz ticks, 7500 ms respawn, 10 Hz LOS/think, shared shot resolver. Full AC skill tables/pathfinding/hearing/teams deferred; bot wall-collision tests not written. |
| 8 HUD/menus | partial | Sim-clock HUD, crosshair/scope changes; screenshot shows HUD. Exact AC font, radar/minimap parity, menus/pause flows not verified. |
| 9 Modes | deferred | Not started. |

## Change log

See `docs/PORT_CHANGELOG.md` for source references, verified test results,
approximations and untested items. Current headless test: 35 checks,
`fails=0` over 5 consecutive runs; `ac_desert` screenshot compared with the
original reference images (visual differences documented). No commits made.
