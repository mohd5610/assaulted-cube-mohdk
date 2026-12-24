# PORT_CHANGELOG.md

Record of Phase 4 work toward an AssaultCube-faithful Godot 4.8 foundation.
No commits or pushes were made. Backup before edits:
`../../backup_pre_engine_first_2026-12-22` (sibling of the project, 175 MB).

Validation command (Godot 4.8, headless, real `Game` scene):

```sh
godot --headless --path . res://tools/test_play.tscn
```

Current result: 35 checks, `fails=0`, exit 0 (5 consecutive runs). The exit
warnings about `PagedAllocator`/RID leaks also occurred in the baseline and are
not script errors. A rendered `tools/shot.tscn` screenshot of `ac_desert` was
taken and compared by eye with `docs/original/ac_desert_original_1.jpg` and
`_2.jpg`; differences are listed below. No audio or manual interactive session
was validated.

## Stage 0 - Backup and baseline

- Full project backup made before any source edit.
- Baseline headless test and `ac_desert` screenshot recorded.

## Stage 1 - Simulation clock (5 ms ticks)

Files: `project.godot`, `scripts/game.gd`, `scripts/settings.gd`, `scripts/input_setup.gd`.

- Physics ticks 200 Hz (`common/physics_ticks_per_second=200`,
  `max_physics_steps_per_frame=16`), Jolt physics engine.
- `Game` owns a 5 ms simulation clock (`sim_ms`) advanced in
  `_physics_process`; gameplay ticks (player, bots, items, pickups) run from it.
- Source basis: `main.cpp` main loop and `physics.cpp` `PHYSFPS 200` /
  `PHYSFRAMETIME 5`; `clientgame.cpp` tick ordering.
- Tested: `clock_advances_5ms_per_tick dt=50.00` (10 physics ticks).
- Not tested: pause/resume freeze behaviour in a live session.

## Stage 2 - Player physics (`ACMotion`)

Files: `scripts/ac_motion.gd` (new), `scripts/ac_map.gd`, `scripts/player.gd`, `scripts/game.gd`.

- Replaced `CharacterBody3D` player movement with a cube-grid port of AC
  `moveplayer()`/`collide()`: friction, 16 maxspeed, gravity
  `drop = (19 + timeinair/15) * curtime / 20 / 100`, jump impulse
  `vel.z = 2.0`, double-jump/crouch-jump rules, eyeheight 4.5 <-> 3.375,
  floor/ceiling rules, FHF/CHF heightfields, ladder/water hooks, clips.
- Fixed against `physics.cpp`: `d = vel * speed` is computed **before** the jump
  branch, so a jump impulse applies on the next tick (same as AC).
- Fixed against `world.h`: `sqr.vdelta` is an unsigned `uchar` (0..255). The
  earlier signed decode was wrong; slopes use `floor - vdelta/4` (FHF) and
  `ceil + vdelta/4` (CHF).
- AC coordinate convention kept internally: AC `(x, y, z)` eye origin, forward
  yaw 0 = AC `-y` = Godot `+z`.
- Tested: player spawns/settles on grid; forward speed 14.76 cubes/s after
  300 ms acceleration (limit 16); forward moves AC `-y` / Godot `+z` by 3.10
  cubes; friction stops; stays on floor; jump leaves floor and lands
  (`onfloor=true`); crouch eyeheight reaches 3.375 then returns to 4.5.
- Approximations / not fully tested:
  - one microstep per 5 ms tick (`moveres=1`) instead of AC's 10 microsteps;
  - corner collision uses a base-level approximation; tilted clip planes are
    ignored;
  - wall sliding, ceiling contact, 1.26-cube step rise, player-player push,
    ladder/water movement, double-jump on uneven terrain, and spawn relocation
    were not covered by the current test script.

## Stage 3 - Input and camera

Files: `scripts/input_setup.gd` (new), `scripts/player.gd`, `scripts/hud.gd`, `scripts/settings.gd`, `project.godot`.

- InputMap actions created by `InputSetup.ensure_actions()` for movement,
  jump/crouch, reload, weapon slots/cycling, quick-nade, scores, map, pause,
  scope, fire and wheel placeholders.
- Mouse delta accumulated in `_unhandled_input`, applied once per simulation
  tick using AC sensitivity formula (`delta / 33 * sensitivity`; default 3.0,
  scoped scale 0.5); pitch clamp and yaw wrap in `ACMotion`.
- Rendering interpolates from simulation state in `_process`; camera and
  viewmodel read simulation values.
- Tested: `mouse_sensitivity_ac_3deg_per_33px dyaw=3.000` and default eyeheight
  camera values.
- Not tested: live mouse capture, scope FOV/zoom transition, input focus in
  menus. No interactive session was run.

## Stage 4 - Map parsing, collision queries and rendering

Files: `scripts/ac_map.gd`, `scripts/world_builder.gd`, `scripts/game.gd`, `scripts/pickup.gd`, `tools/shot_driver.gd`.

- AC map parser keeps raw integer entity positions (no half-cell shift); items
  use `(x, y, floor + attr1/10)` with bob/spin in sim time; mapmodels use cell
  light; clips/ladders parsed; RLE 254 stops with warning; `floor >= ceil`
  clamps to `floor = ceil - 1`; unsigned `vdelta` slopes.
- `ACMap.ray_cube()` cube-grid ray returns hit distance/normal; `ray_clear()`
  used for LOS. Shared ray path used by hitscan and `world_aim_ac()`.
- `world_builder.gd`: fixed wall UV double `TEX_SCALE`; removed Godot trimesh
  `StaticBody3D` collision, so movement collision is entirely `ACMotion` on the
  cube grid and hitscan uses `ray_cube()`.
- Tested: `map_clips_ladders_parsed clips=9 ladders=2`;
  `item_positions_integer_ac`; `vdelta_unsigned_slopes_present
  slope_cells=1281 nonzero=1151`; `floor_less_than_ceil_all_cells bad=0`;
  screenshot rendered and inspected.
- Visual comparison: `ac_desert` geometry, textures, doors, crates, fence,
  HUD and viewmodel render in the screenshot. Noticeable differences from the
  original reference images: sky/fog colour and haze, HUD digit font weight
  and outline, mapmodel lighting. No visual parity claim is made.
- Not tested: parsing all 44 maps, hitscan rays through water/sky edge cases,
  FHF/CHF renderer versus collision visual continuity.

## Stage 5 - Weapons, hitscan and damage

Files: `scripts/game.gd`, `scripts/player.gd`, `scripts/bot.gd`, `scripts/weapon_db.gd`, `scripts/hud.gd`.

- Shared AC hitscan resolver: head sphere radius 0.4 at `o + 0.2z` (zone 2)
  tested before body cylinder (zone 1); nearest target by eye distance and
  player first; world ray shortens shots before targets.
- Assault rifle: 22 damage, fire/spread path through `Player._try_attack` and
  `Game.resolve_gun_shot`.
- Sniper: player headshot x3 damage (246 = 82*3), gib and 2-frag score.
- Shotgun: 21 rays x 3 rings from `createrays()` geometry, AC damage formula
  `(SGDMGTOTAL / 2100) * ring damage` with `SGDMGBONUS=65` when from eye to
  target eye `<= SGDMGDISTB/10 = 5` cubes; gib on all 63 hits.
- Added `Game.world_aim_ac()`: AC uses depth-buffer `worldpos` under the
  crosshair (shortened by `intersectgeometry`). Godot has no depth read there,
  so this approximates it with `map.ray_cube()`. Spread (`dist/1000`) and
  recoil kick (`unitv * recoil/dist`) now use that distance instead of a fixed
  1000-unit target; this was a real gameplay fix found while validating the
  shotgun.
- Tested results:
  - Assault 5 shots at head, health 100 -> 78 -> 56 -> 34 -> 12 -> 0, 5 shots
    used, 22 damage each, magazine debited 5, score 1, kill message
    `you shredded <bot>`.
  - Sniper headshot: bot health 0, `gib=true`, score 3 total (+2 gib).
  - Shotgun at 3 cubes: health 26 (74 damage = 9 ray damage + 65 bonus),
    `gib=true`.
- Not tested/implemented in this pass: knife gameplay test, reload timing
  edge cases, weapon switching 400 ms, scope timing, empty-mag 250 ms penalty,
  akimbo timer, grenades, bot weapon spread/other bot weapons. Bot fire uses
  the shared resolver with assault parameters only.

## Stage 6 - Items and pickups

Files: `scripts/pickup.gd`, `scripts/game.gd`, `scripts/ac_map.gd`, `scripts/player.gd`, `scripts/hud.gd`.

- Item state lives in `Game` on simulation time; `Pickup` is visual only
  (bob `sin(sim_ms/100+x+y)/20`, spin `sim_ms/10`, display height
  `floor + attr1/10 + 1.0`).
- Pickup check uses AC `checkitems()` position
  `(x, y, floor + eyeheight + attr1/10)` and distance `< 2.5`.
- Tested: 20 pickups spawned active; health pickup at 50 hp -> 83;
  spawn immunity 500 ms blocks pickup; pickup then becomes inactive; respawn
  delay `10 s` at 5 players (player + 4 bots); 250 ms cooldown blocks immediate
  re-pickup and allows it after cooldown; item reappears on simulation clock.
- Not tested: ammo/clips, helmet/armour, akimbo pickups and 30 s expiry,
  2/3/4-player respawn timings, multiple simultaneous pickups.

## Stage 7 - Bots

Files: `scripts/bot.gd`, `scripts/ac_motion.gd`, `scripts/game.gd`.

- Bots moved onto `ACMotion` (maxspeed 22 in test setup) and tick at 200 Hz;
  AC respawn delay 7500 ms in sim ms; line-of-sight/think at 10 Hz using
  `map.ray_clear()`; burst firing calls `Game.resolve_bot_shot()` (shared
  resolver); body collision with cube grid via `ACMotion`.
- Tested: bots do not kill passive test bot/player; player combat tests use
  bots spawned on the grid; bot kill scoring hook for sniper/assault/gib.
- Deferred / not verified: full AC skill tables (skill 0..4 reaction, aim
  offsets, circle strafing, item search), nav/waypoint pathfinding, bot item
  pickup, hearing, team logic, wall-blocking movement tests. Current bot AI is
  a simplified core, not full AC bot parity.

## Stage 8 - HUD and menus

Files: `scripts/hud.gd`, `scripts/player.gd`, `scripts/game.gd`.

- HUD timers/animation use simulation ms instead of wall time; crosshair size
  reads `Settings.crosshairsize` (15), assault 1.4x when `crosshairfx` is 1 or
  3 and shots > 3; scoped crosshair uses 24; scope overlay remains.
- Tested: crosshair/HUD animate and kill messages appear in test; screenshot
  shows HUD, radar, health/armour/ammo and viewmodel.
- Not verified: exact AC bitmap font, radar/minimap parity, menus/pause/end
  screen flows, manual UI check. Known visual differences are listed in Stage 4.

## Stage 9 - Remaining features

Deferred, not started: grenade projectiles/explosions, CTF/flag/arena/LSS/TOS
modes, positional audio/music and sound entities, full bot AI/teams, advanced
mapmodel/sound handling, online play.

## Test-harness notes (not game code)

- `tools/test_play.gd` now finds a deterministic flat straight lane with full
  3x3 body clearance and headroom, spawns the shotgun target 3 cubes away
  (greater than the 2.2 body-radius sum so `enter_map_at()` does not relocate
  it, and within the 5-cube bonus range), and checks the AC close-range bonus.
- During debugging the old test passed AC coordinates as Godot feet and used
  `motion.vel.length()` as if it were cubes/s; AC `pl->vel` is a normalized
  direction vector, so actual speed is `vel.length() * maxspeed`. The test now
  checks that and world axis mapping (AC `-y` == Godot `+z`).

## Phase 2 - Player and bot visuals (done, visual check passed)

Files: `scripts/md2_loader.gd` (new), `scripts/bot.gd`, tests in `tools/test_play.gd`,
`tools/shot_driver.gd` (`--botdemo`).

- GPU MD2 loader for AC `playermodels/tris.md2` (483 verts, 198 frames, `tag_head`),
  frame texture interpolation in the vertex shader, AC skins/light uniform, model scale
  from AC `md2.cfg` (`mdlscale 155`, `mdltrans 2 2 24`; same formula as `md2.h`).
- `bot.gd` implements AC `renderclient()` animation: idle/run/crouch/reverse, air jump,
  attack/pain (300 ms), death then lying-dead with sink `(t-2000)^3/1e10`, hidden after
  20 s, AC `anpos::setframes` (loop, reverse, END), 150 ms blend between animations.
- Skins: CLA/RVSF `playermodels/<team>/NN.jpg` (1-based, random by team as in AC).
- Verified by rendered `--botdemo` screenshots (`docs/compare/ac_desert_bots_montage.jpg`).
- Tests added: `md2_playermodel_loads`, `md2_tag_head_present`,
  `md2_frames_differ_idle_vs_run`, `md2_scale_matches_ac_scaleverts`,
  `ac_anim_table_frames`, `anpos_loop_interp`, `anpos_loop_wrap`, `anpos_reverse`,
  `bot_md2_attached`, `bot_faces_ac_yaw_180`, `bot_skin_asset_present`.
- Difference: AC world `tag_weapon` loot is not present in this build's MD2, so bots render
  unarmed (same as AC when `vwepname` is null).

## Phase 3 - World presentation (lighting fixed; visual check vs live AC 1.3.0.2)

Files: `scripts/world_builder.gd`, `scripts/md3_loader.gd`, `scripts/bot.gd`.

- AC draws strips, mapmodels, entities and clients with `setuptmu(0, "T * P x 2")`
  (`rendergl.cpp:705-728`): final colour is `min(1, 2 * texture * light)` in gamma space.
  World vertex cells now use `min(1, light_byte / 127.5)` with `vertex_color_is_srgb = true`.
- `md3_loader.gd` and `bot.gd` use the same doubled, clamped light with `source_color`
  shaders (unshaded, cull disabled), replacing the earlier StandardMaterial3D lighting.
  Pickups stay white (AC `rendermodel` without lookup); mapmodels use cell light.
- Real AC 1.3.0.2 client on this machine was started for reference
  (`LD_LIBRARY_PATH=/tmp/sdl2img/usr/lib`, `--loadmap=ac_desert`) and captured with `grim`;
  reference saved at `docs/original/ac_desert_ac1302_live_reference.jpg`, side-by-side in
  `docs/compare/ac_desert_ref_vs_port.jpg`. At spawn, live AC shows grey-brown brick,
  sand floor and the `makke/sand` blue sky, matching the port after the fix.
- Documented difference: `docs/original/ac_desert_original_1/2.jpg` show strong orange
  baked lighting and a purple cloudy sky. That is not produced by the official
  `ac_desert.cgz` in this AC 1.3.0.2 installation (all 109 light entities are white/grey,
  `loadsky "makke/sand"`), so those two references appear to come from a different map
  build/override. Fog (1024, 0x9f8255) and skybox setting follow the map cfg.
- Not verified: exact texture `scale` slots beyond default 1, dynamic model lighting
  fringe cases, shadow behaviour (AC static map shadows are not ported).

## Phase 4 - Hudgun models, animation and muzzle flash (implemented; visual check)

Files: `scripts/md3_loader.gd`, `scripts/player.gd`, `tools/shot_driver.gd`
(`--fire`, `--shot=N`), assets copied from AC packages: `assets/models/weapons/<w>/md3.cfg`
(all 8 weapons) and `assets/misc/muzzleflash.jpg`.

- MD3 loader now reads all frames and `tag_*` tags (IDP3 v15), parses `md3skin`,
  `md3anim` and `md3emit`; `apply_anim()` blends two frames with `anpos::setframes`
  semantics and updates the mesh; `sample_tag()` returns interpolated tag positions.
- Hudgun shader variant with `depth_test_disabled` (AC draws the hudgun after
  `glClear(GL_DEPTH_BUFFER_BIT)`).
- `player.gd` selects `gun idle` / `gun shoot` / `gun reload` exactly as
  `weaponmove::calcmove` + `gun::modelanim` (LOOP for guns, no loop for knife),
  frame interval 40 ms (AC `rendermodel(..., 40.0f, ...)`; `md3anim` speed when set),
  existing AC kick/sway/reload/switch rotation kept.
- Muzzle flash: `PT_HUDFLASH` (size `0.7 * arg2/100`, visible while weapon is in
  `gun shoot` and `dt < arg1` = 50 ms, `flashtime = max(attackdelay,120)/4`), drawn at
  the interpolated `tag_muzzle` position in camera space with a rotated quad.
- Verified by screenshots: `docs/compare/ac_desert_p4_fire.jpg` (ammo 19|40, shoot pose,
  flash at muzzle) and `docs/compare/ac_desert_p4_weapons_montage.jpg` (all 7 distinct
  viewmodels render with their skins/hands; pistol flash visible).
- Tests added: `md3_hudgun_frames_and_tag`, `md3_gun_shoot_anim_cfg`,
  `md3_apply_anim_interpolates`.
- Differences / not verified: flash blend is Godot `BLEND_MODE_ADD` (AC uses
  `GL_ONE, GL_ONE_MINUS_SRC_COLOR`); grenade GUN_THROW state machine not modelled (shows
  idle while attacking); weapon sounds, reload/switch audio and full recoil/spread feel
  were not tested interactively; `--shot=N` driver run for guns 2-5 had 0 mag so only
  the model/pose was checked visually.

Phase 4 follow-up (checked after the first test run):
- AC's `tris_high.md3` frames are identical for assault/pistol/subgun/carbine/sniper
  (168/132 frames static); only shotgun (34 f, 10 moving), knife (21 f, 12 moving)
  and grenade (35 f, 26 moving) have real vertex animation. `md3_apply_anim_interpolates`
  therefore uses the shotgun pump frames (frame 8..20, 78 moved verts).
- Shotgun shot verified with `--shot=3 --fire` (ammo 7, pump pose, `arg2=75` flash):
  `docs/compare/ac_desert_p4_shotgun_fire.png`.
- Final `tools/test_play.tscn` run after these edits: exit 0, `TEST SUMMARY fails=0`.

## Phase 5 - Movement authenticity and live-window validation (2026-12-23)

Backup before edits: `../backup_pre_phase5_2026-12-23` (131 MB, excludes `.godot`).
No commits or pushes were made. The existing MD2/MD3/lighting/weapon systems were preserved;
no asset loader was replaced and the game was not rebuilt. Source references below are in
`source/AC-master/source/src` unless noted.

**Honesty note:** no human played the game in this phase. Section 2 below describes
scripted runs of the real rendered game window with injected input events, not manual play.
Feel cannot be judged by these runs.

### 5.1 Changes made

- `scripts/ac_motion.gd`:
  - `cornertest()` now follows `physics.cpp collide()` corner rules: mapper-fault corner
    (`!h_exists`) blocks as solid; corner between non-solids blocks when outside the corner
    cell span or tag-clipped; corner surface bits 5/6 returned for slide resolution; tag-clip
    state carried through corner tests.
  - Bot-player contact yaw nudge `+-2` on first contact step (`physics.cpp moveplayer()`, `i==0`).
  - Landing sound trigger uses the water flag from the start of the move (`timeinair > 200 &&
    !timeinair && inwater == water`). Water transition uses the same start-of-move flag.
  - `MAXROLL = 0`: AC `ROLLMOVDEF` default 0, so `movroll` stays 0 (previous port allowed +-1).
- `scripts/player.gd`:
  - Strafe sign reversed to AC: `st = left - right`; with `physics.cpp moveplayer()`
    `strafe*cos(yaw-180)`, right strafe moves screen-right (AC +x at yaw 0).
  - Ladder keys `k_up`/`k_down` follow forward/backward keys (`physics.cpp dir()`), and
    `_update_ladders()` applies the `checkitems()` LADDER branch (`dist1 < 1.5`,
    `dist2 < attr1`, not crouching) after each move tick.
  - Mouse relative is multiplied by window/visible-rect scale so AC's raw counts/degree
    formula holds at 1920x1080 with `canvas_items` stretch (Godot scales `relative`).
  - Muzzle flash material replaced with `scripts/muzzle_flash.gdshader` (new file): AC
    `PT_HUDFLASH` blend `GL_ONE, GL_ONE_MINUS_SRC_COLOR` (screen: `src + dst*(1-src)`)
    instead of Phase 4's additive blend. Texture/emission position/timing unchanged.
- `scripts/game.gd`:
  - Death respawn is click-driven after the AC 2 s deathmatch delay (press+release attack,
    `physics.cpp attack(false)` -> `clientgame.cpp tryrespawn()`); no auto-respawn.
  - Team-aware TDM spawn selection (`findplayerstart`, `clientgame.cpp`): local player
    consumes `fixspawn` (`r = fixspawn-->0 ? 4 : rnd(10)+1`), bots use a separate cycle and
    server-style team filter; team = `actor.team & 1` (`entity.h team_base`); FFA-only
    spawns (team 100) are ignored in team mode. `bot_count = 0` is allowed for test captures.
  - Initial spawn consumes both fixed player scans, matching AC `startmap()` (client
    prediction) followed by `SV_SPAWNSTATE` (`clients2c.cpp`); the second result is visible.
    The first death respawn is therefore random (`fixspawn` exhausted).
- `scripts/bot.gd`: bots target only enemy-team players (`(team & 1) != (player.team & 1)`);
  same-team players are ignored. Dev-only `passive` test hook suppresses bot fire.
- `scripts/weapon_db.gd` / `player.gd`: number keys follow AC `config/resetbinds.cfg`:
  1 primary (dynamic), 2 pistol, 3 grenade, 4 melee; 5-8 unbound. `GUN_GRENADE` is not
  selectable because the throw state is not implemented.
- `scripts/hud.gd`: dead overlay shows AC's `CLICK TO RESPAWN` hint once the timer is 0.
- `scripts/main.gd`: Enter marks input handled before `_on_play()`; footer hints updated to
  the real bindings (1 primary, 2 pistol, 4 melee, Space/Ctrl jump, Shift/C crouch).
- `tools/`: new `live_validate.gd/.tscn` (scripted live-window driver) and
  `p5_perf_probe.gd/.tscn` (CPU probe); `shot_driver.gd` adds `--pos=x,y` for exact
  AC-coordinate reference frames; `test_play.gd` adds Phase 5 movement/spawn checks.
- Assets/environment unchanged. A runaway Godot process from a previous session
  (`main.tscn`, 100% CPU since Dec 22) was stopped before the final performance runs.

### 5.2 Movement parameters compared (AC 1.3.0.2 vs Godot)

| Parameter | AC value and source function | Godot current value | Difference | Correction / status |
|---|---|---|---|---|
| Simulation tick | 200 Hz, `PHYSFRAMETIME 5` ms (`main.cpp`; `physics.cpp PHYSFPS`); `moveplayer(..., curtime)` | 200 Hz physics, 5 ms `sim_ms`; `move_step(5, 1 microstep)` | none | kept; live 479 physics frames in 2400 ms |
| Ground friction | `friction = 6.0`; `fpsfric = max(friction*20/curtime, 1)` (`moveplayer`) | same 6.0 and formula (`ac_motion.gd`) | none | no change |
| Air friction | `30.0` (`moveplayer`); ladder `1.5`; water `20.0` | same | none | no change |
| Ground acceleration / velocity | `d = move + strafe`; `vel = (vel*(fpsfric-1) + d)/fpsfric`; `speed = curtime/1000*maxspeed` (`moveplayer`) | same | none | live steady forward/back/strafe `15.9912` u/s; avg incl. accel `14.3967` |
| Maximum speed | player `maxspeed = 16.0` (`entity.h playerent()` line 462); bots use 22 | 16.0 (`ACMotion.MAXSPEED`); bots 22 | none | diagonal peak `22.5718` (limit 16*sqrt2 = 22.627); lanes clear |
| Air control | air friction 30; `chspeed = 0.4` on floor/ladder/not crouched-in-air, `1.0` when `crouchedinair` (`moveplayer` line 446) | same `chspeed`/friction, air strafe accelerates from 0 | none | live: 555 ms air, right-strafe `mid_vy = 7.0932` u/s at 350 ms from `pre_right = 0` |
| Gravity | `gravity = 20.0`; `dropf = (20-1) + timeinair/15`; `drop = dropf*curtime/gravity/100/moveres`; water 5, ladder 0 (`moveplayer`) | same formula | none | kept |
| Jump velocity | `vel.z = 2.0` on floor/water (`moveplayer`); double-jump `< 250 ms`, strafing, `> 0.2` height gain scales `vel` by `1.25/max(horiz/curfullspeed, 1)` | same impulse and double-jump branch | none found | live single jump: height `2.9427`, air `595 ms`, pre-speed `15.85`; double-jump not exercised by live driver |
| Landing / floor clamp | `collide()` `floorclamp = crouching && (!lastjump || lastjump > 250 ms) ? 0.1 : 0.01` | same (`ac_motion.gd`) | none | live lands at `feet_z = 0.0093` on floor 0, `onfloor=true` |
| Crouching | `updatecrouch()`: eye target `maxeyeheight*3/4 = 3.375`, speed `0.6` cubes/s; crouch move `chspeed 0.4` (`physics.cpp` 770, 869-877) | eye 4.5 -> 3.375 -> 4.5; same `0.4` move factor | none | live eye `4.5 -> 3.375 -> 4.5`; crouch speed `6.4087` u/s |
| Collision dimensions | `maxeyeheight = 4.5`, `aboveeye = 0.7`, `radius = 1.1` (`entity.h` 459-462) | `MAXEYE 4.5`, `ABOVEEYE 0.7`, `RADIUS 1.1` | none at box level; corner mip level and tilted clips approximated | kept; documented differences below |
| Stair stepping | `collide()` `z1 += 1.26`, `spacelo > -1.26` -> `o.z += rise`; `rise = speed/moveres/1.2` (`physics.cpp` 228, 331) | same `1.26`, `-1.26`, rise formula | none | not exercised by flat-lane live driver |
| Camera height | eye at `o.z`, standing `+4.5` from feet; crouch 3.375 | same | none | live spawn eye `9.5` on floor 5; eye height `4.5` |
| Mouse look | `mousemove()`: `cursens = sensitivity/(33*sensitivityscale)`; defaults sensitivity 3, accel 0, filter 0, invmouse 0; `yaw += dx*cursens`, `pitch -= dy*cursens`; `fixcamerarange()` | same; Phase 5 multiplies `relative` by window/viewport scale | before fix, 1920x1080 gave 1.5x low delta; fixed | live dx=110 -> `+10.000 deg` yaw, dy=-55 -> `+5.000 deg` pitch; reverse `-5.000/-2.500` |
| Roll | `ROLLMOVDEF` default 0 (`maxroll`), so `movroll` stays 0 | `MAXROLL = 0` | none at defaults; roll not rendered | Phase 5 fixed earlier +-1 clamp |
| Spawn selection | `findplayerstart()`: `fixspawn-->0 ? 4 : rnd(10)+1`, team filter `team_base(t) = t & 1`; AC calls it at `startmap()` and again at `SV_SPAWNSTATE` | two initial `_pick_spawn` calls, then one per respawn | port initial = CLA 8th spawn `(171,181) yaw 1`; AC run with `--loadmap` had extra startmap so visible spawn was random | kept; normal singleplayer sequence matched, `--loadmap` randomness documented |

No movement parameter was retuned by feel or guesswork; values come from the AC source
lines above. `ac_motion.gd` still documents two known approximations: corner cells use
base mip level (no recursive corner mipmap) and tilted clip slabs (`attr6 != 0`) are treated
as untilted.

### 5.3 Scripted live-window validation (NOT human play)

Driver: `res://tools/live_validate.tscn -- --out=/tmp/p5_live9 --bots=4 --size=1920x1080`
(exit 0, `LV|DONE`). It starts the real main menu, injects Enter, then injects all keys/mouse
through `Input.parse_input_event` + `Input.flush_buffered_events`
(`use_events_for_actions=true`). Output and images are saved under `docs/compare/ac_desert_p5_*`.
Test-only hooks: `bot.passive` (bots move/aim/play animations but hold fire) during the kill
measurement so a second enemy cannot kill the player mid-check; scripted aiming helper;
scripted placement for bot tests. No human played; subjective feel is not assessed.

- Spawn: `x=171, y=181, floor=5, feet_z=5.0, eye_z=9.5, yaw=1, health=100, mag=20, reserve=40,
onfloor=true` = 8th CLA team spawn (two fixed `findplayerstart` scans).
- Walk forward / backward / strafe right / left (1100 ms each): distance `15.836` / `15.836` /
  `15.836` / `15.836`, steady and max `15.9912` u/s, `dir_dot = 1.0`, stayed on floor.
- Run/diagonal forward+right (700 ms): `dx=9.441, dy=9.441`, peak `22.5718`, steady `22.4348`
  u/s, `dir_dot = 1.0000`, on floor.
- Jump while moving: airborne `595 ms`, max height `2.9427`, horizontal air distance `9.4685`,
  landed `feet_z=0.0093` on floor 0, `onfloor=true`.
- Air control: airborne `555 ms`, strafe-right gained `mid_dy=1.3798` with `mid_vy=7.0932` u/s
  at 350 ms from `pre_right=0`, landed.
- Crouch: eye `4.5 -> 3.375 -> 4.5`, crouch flag true then cleared, forward speed `6.4087`
  u/s (~0.4 x 16), moved `6.947` in the crouched window.
- Mouse look at 1920x1080: `dx=+110 -> dyaw=+10.000 deg`, `dy=-55 -> dpitch=+5.000 deg`;
  `dx=-55 -> -5.000 deg`, `dy=+27.5 -> -2.500 deg`; mouse captured, window focused.
- Shooting while moving: 4 assault shots (`mag 20 -> 16`, reserve 40), moved `15.226` while
  firing, recoil pitch `+7.7747 deg`, muzzle flash seen on 19 frames, viewmodel AABB
  `(62.84, 12.69, 5.58)`, slots=1, scale=1.0.
- Reload: total `2000.0 ms`; reloading true after press and at 650 ms; mag `16 -> 20` and
  reserve `40 -> 36` applied at reload start (AC `weapon::reload`).
- Weapon switching: assault->pistol `405 ms` (mag 10, reserve 50, AABB 23.92x5.95x3.34),
  pistol->knife `405 ms` (mag 1, reserve 0, AABB 3.31x14.34x3.59), knife->assault `405 ms`;
  Q quick-switch worked; KEY_3 grenade not selectable (`_is_selectable(GRENADE)==false`);
  KEY_5 unbound no-op. 405 ms is 400 ms `weaponchangetime` plus 5 ms tick granularity.
- Bots: 4 bots alive (Talon/Brick/Frost/Echo; teams 0/1/0/1; skins 0/2/3/2), all
  `RUN|LOOP`, speeds 8.15-12.77 u/s during the measured instant (velocity varies with
  pathing/turning; previous run's corrected log showed up to 21.89 with maxspeed 22).
- Kill test: target Brick killed in `755 ms`; mag `20 -> 14`; score `0 -> 1`; recorded bot
  states `RUN|LOOP`, `PAIN`, `DEATH`.
- Bot attack: enemy Echo killed the player in `485 ms`; `ATTACK` state recorded; no forced
  fallback damage. Dead overlay logged `last_killer=Echo`.
- Death/respawn: 2.45 s wait, left click (press+release) respawned the player; new position
  `(171, 158)` yaw `359`, health 100, mag 20, reserve 40 (random CLA spawn, fixspawn exhausted).
  No auto-respawn before the click (also covered headless).
- Images: `docs/compare/ac_desert_p5_live_montage.jpg` (16 rendered frames),
  `ac_desert_p5_live_spawn.jpg`, `_fire_moving.jpg`, `_combat.jpg`, `_dead_overlay.jpg`,
  `_respawn.jpg`; log `ac_desert_p5_live_output.txt`; JSON `ac_desert_p5_live_summary.json`.

### 5.4 Weapon validation

MD3 loader, `md3.cfg` animation names and `tag_muzzle` sampling were kept. Re-checked in
the live window: assault fire/scale/position/recoil/ammo, reload timing, pistol and knife
switching/pose, quick-switch, and blank KEY_3/KEY_5 bindings (see 5.3). Earlier Phase 4
screenshots for shotgun/sniper/carbine/subgun/akimbo remain in `docs/compare/`.

- Muzzle flash blending: replaced `BLEND_MODE_ADD` with `scripts/muzzle_flash.gdshader`
  implementing AC `PT_HUDFLASH` screen blend (`renderparticles.cpp`, `glBlendFunc(GL_ONE,
  GL_ONE_MINUS_SRC_COLOR)`). Screenshot `docs/compare/ac_desert_p5_muzzle_flash.jpg`
  (captured with `shot_driver --fire`) shows the star flash at the muzzle blended over the
  wall; live fire run counted flash visible on 19 frames. The live `live_08` snapshot was
  taken between two shots, so it shows recoil/ammo but not the flash itself.
- Remaining grenade issue: `GUN_THROW`/throw state machine is still not modelled; the
  grenade viewmodel is not selectable (KEY_3 stays on current weapon) and throwing is not
  implemented. Quick-knife (MOUSE3) and quick-nade (G) binds are also not ported.
- Weapon sound/audio cues were not audited in this phase.

### 5.5 Player and bot animation validation

- Regenerated `--botdemo` renders (team 0, botidx 0) for idle, run, runback, jump, crouch,
  attack, pain, death, lying, plus team 1 idle: `docs/compare/ac_desert_p5_bot_anims.jpg`.
  Each was drawn through `Bot._update_visual()` using AC `renderclient()` state rules
  (MD2 frames, 150 ms blend, `anpos::setframes`, death -> lying + sink). Logs showed team/skin
  pairs: team 0 skins 0/3/2, team 1 skin 2; all models visible, weights/lights applied.
- Live combat logged actual bot animation states `RUN|LOOP`, `PAIN`, `DEATH` on the killed
  bot and `ATTACK` on the bot that killed the player; no bot stayed stuck in an attack or
  pain state in the run. `shot_driver` and `live_validate` logs confirm team skins are
  taken from the per-team skin list. Same-team bots only wander because bot AI does not fight
  bot-vs-bot; team-vs-team bot combat is therefore not validated.
- Bot movement speed log was corrected to `vel * maxspeed` (`vel` is unitless direction/
  ratio, matching AC `playerent.vel`); this was a logging bug in the test driver, not a bot
  speed bug.

### 5.6 Original AC 1.3.0.2 vs Godot comparison

- Live reference: installed AC 1.3.0.2 (`game/assaultcube.sh --home=/tmp/acref_p5c
  --loadmap=ac_desert`, `LD_LIBRARY_PATH=/tmp/sdl2img/usr/lib`, `DISPLAY=:0`). `whereami` was
  bound to F6 through `autoexec.cfg`; after Escape/E/F6 the live HUD printed
  `you are at (170.30,169.60)` with a CLA icon. Cell `(170,169)` is CLA spawn index 32
  (`(170,169)`, yaw 251, z 13 before falling); `entinmap()` relocated the player slightly to
  `(170.30,169.60)`. Clean frame: `docs/compare/ac_desert_p5_ref_ac.png`.
- Godot matched frame (`shot_driver --map=ac_desert --bots=0 --pos=170.30,169.60
  --yaw=251 --size=1920x1080`, FOV 90, pitch 0):
  `docs/compare/ac_desert_p5_ref_godot.png`. Side-by-side labelled:
  `docs/compare/ac_desert_p5_ref_vs_port.jpg` (same `ac_desert.acmap` parse, same coordinates,
  same yaw, same 90 FOV, same camera height 4.5).
- Matched result: room/window/door frame, ceiling planks, crate and wall pickups, lamp
  position, window view into the courtyard and viewmodel/gun horizon all line up geometrically
  at the same place and angle. Visible differences in the matched pair: AC's bulb is bright
  white (self-lit) while Godot's bulb/shade is dark; the wall pickup (grenade/ammo model) is
  light grey in AC and darker with a red tip in Godot; Godot's room lighting is slightly
  darker/less graded; HUD font, radar, crosshair style and the AC `fps 200` counter differ;
  the viewmodel hand/glove texture and weapon shading differ slightly. No pixel-parity claim
  is made.
- Live AC spawn is random per launch: one launch gave RVSF spawn (75,107) (10th RVSF spawn),
  another gave CLA; AC `--loadmap` performs an extra `startmap()` so both `fixspawn` scans and
  one random spawn happen before the visible spawn. An earlier clean screenshot without
  `whereami` was therefore not used as the reference. The port matches the normal
  singleplayer sequence (two fixed scans -> 8th CLA spawn `(171,181) yaw 1`) and does not
  reproduce `--loadmap`'s extra random scan; its first death respawn is random team spawn.
- AC singleplayer forces TDM (`client.cpp:98`), which is why the port uses team spawns and
  enemy-team targeting. The main menu label still says `SINGLE-PLAYER DEATHMATCH`.

### 5.7 Performance and stability

Live window (`/tmp/p5_live9`, 4 bots, 2400 ms perf window, 1920x1080 Forward+):

- 288 process frames, average `120.21 fps` / `8.319 ms`; p50 `8.333`, p95 `8.333`,
  p99 `8.377`, max `8.599 ms`; 0 frames > 33 ms, 0 > 50 ms.
- Physics 479 frames in 2400 ms (expected 480 at 200 Hz); `sim_delta=2395 ms`,
  sim/wall ratio `0.9979`; tree not paused, game not paused, round not over, 4 bots.
- Memory at end: RSS `298.7 MB`, HWM `298.7 MB`, VMS `1653.5 MB`, static `115.7 MB`
  (peak `129.6 MB`). Adapter: AMD Radeon RX 550 (RADV POLARIS12), Godot 4.8-stable.
- Stability note: one intermediate run (live6) measured only 4 frames / 2.88 s while a
  previous session's runaway Godot process (`--path . res://scenes/main.tscn`, 100% CPU
  since Dec 22) was still alive. That process was stopped; live7/8/9 returned to ~120 fps.
  No script errors occurred in live9; only Godot's deprecation warning for
  `move_to_foreground()` appeared. An earlier run's `ERROR: NO GRAB` was a harmless startup
  mouse-capture warning, absent in live9.

CPU probe (`tools/p5_perf_probe.tscn`, headless, script-side CPU only, one run;
`docs/compare/ac_desert_p5_perf.txt`):

- `ac_desert.acmap` load/parse: `11.26 ms` (65536 cells, 43 spawns, 45 mapmodels, 109 lights).
- All 44 `.acmap` maps parsed: `586.16 ms` total, average `13.32 ms`, max `42.55 ms`
  (`ac_venison.acmap`), total `3,227,648` cells.
- Game scene build on `ac_desert` with 4 bots: `245.64 ms`, 292 nodes.
- MD3: `apply_anim()` assault viewmodel `53.3 us/call` (range 8 frames), `sample_tag()`
  `0.596 us/call`; player `_update_viewmodel(0.016)` `4.078 us/call` in this probe.
- MD2: `Bot._update_visual()` idle `3.852 us/call`, run `3.914 us/call`; bot `sim_tick()`
  `33.5 us/call`.
- Probe process RSS/HWM `185.36 MB` (headless, no GPU rendering).

These are single-run measurements on this machine; they are not a GPU benchmark and no
optimization was added that changes AC behaviour. Frame pacing stayed at the 60 Hz-style
8.33 ms cadence (the window is running at ~120 fps), with physics ticking at 200 Hz.

### 5.8 Automated tests

`godot --headless --path . res://tools/test_play.tscn`: exit 0, 71 checks,
`TEST SUMMARY fails=0` (run after all Phase 5 edits). New checks added in Phase 5:
`phase5_lane_found`, `strafe_right_moves_ac_plus_y_yaw90`,
`strafe_right_matches_camera_right`, `strafe_left_moves_ac_minus_y_yaw90`,
`strafe_left_opposes_camera_right`, `backward_moves_ac_plus_y`,
`jump_while_moving_airborne_and_lands`, `air_strafe_left_moves_ac_minus_x`,
`ladder_checkitems_and_climb`, `death_then_no_autorespawn_before_click`,
`dead_after_2s_without_click`, `click_to_respawn_after_delay`,
`corner_mapper_fault_blocks`, `corner_nonsolid_clears_tagclip`,
`corner_solid_keeps_tagclip`.

### 5.9 Remaining differences and known bugs

Remaining differences:

- Physics approximations kept from earlier phases: corner mipmap uses base level; tilted
  clip slabs are treated as untilted; rotated clips use the `mmcollide()` formula; mapmodel
  collision uses config `rad/h/zoff`. Stair stepping matches source but was not exercised by
  the flat-lane live driver; double-jump and ladder climb are headless-tested, not live-window
  tested.
- Bot AI is simplified, not full AC bot parity: only assault bursts, 10 Hz LOS think,
  simplified pathing; bots only target the enemy-team human player, so same-team bots
  wander and bot-vs-bot fights do not happen; no bot skill tables/item pickup/hearing.
- Grenade throw state is missing; KEY_3 does not select grenade; quick-knife (MOUSE3) and
  quick-nade (G) are not bound/implemented.
- The main menu still labels singleplayer as `SINGLE-PLAYER DEATHMATCH` while gameplay uses
  AC's TDM rules (team spawns, enemy-team targeting, same-team bots ignore the player).
- Spawn parity: port local player is fixed CLA (team 0), bots alternate 0/1; AC randomizes
  the player team per launch. Port initial spawn matches AC normal singleplayer (8th CLA
  spawn), but the port does not emulate the extra `--loadmap` startmap random spawn; AC's
  `--loadmap` reference session therefore sat on a different random spawn (matched instead
  by overriding Godot coordinates/yaw to the recorded WHEREAMI value).
- Visual differences listed in 5.6 (bulb self-lighting, pickup brightness/colour, room light
  gradient, HUD/radar/font/crosshair, weapon/glove shading, AC fps counter); audio and
  footstep/landing sounds were not audited in this phase.
- `ac_motion.gd` keeps AC's default `ROLLMOVDEF=0` (no roll); if a user changes AC's
  `rollmov` cvar, the port will not match that non-default setting.

Known bugs / limitations from this phase:

- No functional failure remained in the final scripted live run: kill, bot attack, death
  overlay, click respawn, weapon fire/reload/switch, movement and mouse all passed.
- The live-driver's `live_08_fire_moving` screenshot catches the gap between shots, so the
  muzzle flash is evidenced by the separate `--fire` screenshot and the 19-frame flash
  counter, not by that snapshot.
- Two earlier scripted live runs exposed test-harness issues, not game bugs: the kill test
  could be interrupted when two enemy bots stood together (fixed by making all bots passive
  during measurement), and bot-attack placement could pick a line near a wall corner where
  the bot's 0.5 LOS margin failed (fixed by using the player's real eye height and a 0.6
  margin).
- `tools/live_validate.gd` does not write `live_log.txt` in this environment (the stdout
  capture is saved as `docs/compare/ac_desert_p5_live_output.txt` instead); the JSON summary
  and screenshots were written normally.
- No human manual play session was performed; subjective feel, sound, and long-session
  stability remain unverified.

## Phase 6 - Authenticity verification (2026-12-23)

Full report: `docs/PHASE6_REPORT.md`. Human playtest plan: `docs/PHASE6_HUMAN_PLAYTEST.md`.
Backup before edits: `P/../backup_pre_phase6_2026-12-23`. No commits or pushes.

### 6.1 Human playtest status

**Outstanding.** The assistant cannot play interactively. All checks in this phase are
headless, scripted or injected-input runs and do not prove authenticity of feel. A Linux
x86_64 test build was exported (`build/phase6_test/AssaultCubeGodot.x86_64`, embedded PCK,
excludes tools/docs, SHA-256 `5ac8c350a9126469a81ba1882f8e57cf3c1132cfaf6cec58ae5af1d9258ac207`)
and launched headless with `--quit-after 3` (exit 0). The first export omitted raw game data
(`*.acmap`, `*.light`, `*.md2`, `*.md3`, `*.cfg`, `*.txt`) so the map failed to load; the fix
adds them to `include_filter` and the rebuilt file (151,869,120 bytes, SHA-256
`4b8180f0ec928700d53b01fa2674b9a27b33ae56a451c0e9eb471752634ee86c`) starts to the menu
without errors. It has not been viewed or played by a human. `docs/PHASE6_HUMAN_PLAYTEST.md` has the setup and checklist for movement feel,
visuals, bots, grenade/knife/quick actions, and respawn.

### 6.2 Visual fixes

- Root cause of many colour errors: `scripts/md3_loader.gd` flipped V, but AC `md3.h`
  reads tcverts raw and `texture.cpp` uploads SDL rows top-down like Godot. Removed the
  MD3 V flip (MD2 keeps its flip). Non-HUD MD3 light now uses `light * 2` unclamped.
  This fixed the hanging bulb (white glass/dark socket), pickup colours (white/red),
  viewmodel gun texture and bot lighting.
- `scripts/world_builder.gd`: floor/ceiling quads use per-vertex corner cell light
  `(x,y)/(x+1,y)/(x+1,y+1)/(x,y+1)` for AC's smooth room gradient.
- `scripts/hud.gd`: crosshair uses white RGB -> alpha mask (no black square); team icon
  texture loaded/drawn top-right; radar rebuilt at 4 px/cell with floor texture and light;
  radar map transform matches layout (pos*4, scale 2.4/4).
- `scripts/pickup.gd`: use `nade.jpg`, cell light, and sim clock (`game` assigned before
  setup). Assets copied: grenade MD2/config, `teamicons.png`, `font_default.cfg`,
  `pickups/nade/md3.cfg`.
- Remaining visual differences: Godot font instead of AC bitmap font; no `fps 200`
  counter; viewmodel slightly larger/lower-right, hand slightly brighter/greener; radar
  slightly darker/greyer; teammate blip needs a live teammate; crosshair teammate
  warning colour missing.

### 6.3 Gameplay added (source-verified)

- `scripts/grenade_projectile.gd` (new) and `scripts/game.gd`: AC grenade prepare/throw
  steps (10 x 10 ms), throw velocity, 325 ms throw wait, 650 ms attack delay, bounce and
  bounce SFX, visual light x2, fuse/explosion damage `200*(1-dist/10)` radius 10, push,
  self-damage, gib kill, frag/gib message and scoring.
- `scripts/player.gd`: grenade select (needs mag > 0) consumes one, held in hand until
  release, throwing state, auto-switch to primary after last grenade, drop in-hand on
  death; quick grenade G cooks in hand and returns to previous gun; quick knife MOUSE3
  (`weapon knife; attack` alias) switches/swings and no longer cancels on release (added a
  pending flag so the swing holds until it fires). `scripts/input_setup.gd` binds quick
  knife to MOUSE_BUTTON_MIDDLE.
- `scripts/main.gd`: subtitle now `GODOT EDITION  •  SINGLE-PLAYER TEAM DEATHMATCH`;
  footer lists G quick grenade and MOUSE3 quick knife.
- Team spawn logic was already AC-matched in `game.gd::_pick_spawn`; added a regression
  test. Bot respawn timer is 5000 ms.

### 6.4 Bot improvements

`scripts/bot.gd`: bots now choose the nearest visible enemy-team actor (player or enemy
bot), so bot-vs-bot fights work; 10 Hz think/visibility; AC `CheckReload` rules (min desired
ammo 6, do not reload while a visible enemy remains and mag > 0), 20-round magazine,
40 reserve, 2 s reload; wall-probing strafes and circle strafe at 10-26 cubes; 5 s respawn;
unclamped visual light; reset combat state on death/spawn. Still simplified: assault rifle
only (no AC `ChoosePreferredWeapon`), no AC skill file/difficulty scaling, prediction,
hearing, item goals, crouch/scope, bot grenades/knife or full AC waypoint navigation.

### 6.5 Tests and live run

- `godot --headless --path . res://tools/test_play.tscn`: **101 PASS, 0 FAIL,
  `TEST SUMMARY fails=0`** (71 existing + 30 new P6 checks; list in `PHASE6_REPORT.md`).
- Scripted live window run (`tools/live_validate.tscn`, 4 bots, DISPLAY=:0): `LV|DONE`,
  no script errors, 21 files, movement/fire/reload/switch/kill/bot attack/death overlay/
  respawn all valid. `key3_grenade selectable=false` is expected with 0 grenades at spawn.
  This is injected input, not human play.
- First P6 run had 3 failures fixed: quick-knife pending swing, and test bot placement
  moved from 2 to 3/7 cubes because at 2 cubes AC `entinmap` relocated the bot away from
  the player's 1.1 actor radius.

### 6.6 Screenshots

Matching `ac_desert.acmap`, x=170.30 y=169.60, yaw 251, FOV 90, 1920x1080:
`docs/compare/ac_desert_p6_ref_vs_port.jpg` (AC reference left, Godot P6 right, labels),
`ac_desert_p6_ref_godot.png`, `ac_desert_p6_detail_cmp.jpg` (bulb/crosshair/radar),
`ac_desert_p6_live_montage.jpg`, `ac_desert_p6_live_spawn.jpg`,
`ac_desert_p6_live_muzzle_flash.jpg`, `ac_desert_p6_live_respawn.jpg`, plus live output
and summary files.

### 6.7 Unfinished

Human playtest; AC bitmap font for HUD/messages; fps counter; exact viewmodel/glove/radar
look; full AC bot AI (weapons, skill/difficulty, prediction, hearing, items, bots using
grenades/knife, full navigation); human check of feel, audio, stability and performance.

## Phase 8 - AC bot skill table from `bot_skill.cfg` (2026-12-23)

Source: `/mnt/storage/AC-master.zip` extracted to
`/home/mohd/Work/ac-extract-j2yBcz/AC-master` (same sha256 as `(1).zip`; vault copy
already identical). Backup before edits: `../../backup_pre_bot_skill_2026-12-23`.

Files: `scripts/bot.gd`, `scripts/settings.gd`, `tools/test_dev_map.gd`, `docs/BOT_SKILL_REPORT.md`.

- `bot.gd`: hard-coded Good `SKILL_*` constants replaced by `SKILL_NAMES` and
  `SKILL_DATA` (5 rows: best/good/medium/worse/bad) with the `bot_skill.cfg` values
  read by `botmanager.cpp CreateSkillData()`: aim x/y speed and offset ranges,
  attack/search delays, always-detect radius, FOV, predict, circle strafe,
  search items in combat, hear volume, enemy position noise x/y/z. New `set_skill(nr)`
  and `skill_name()`; `setup()` calls `set_skill(Settings.bot_skill_index())`.
- Applied per skill: FOV cone, always-detect, search/attack delays (incl. 0.6x on
  damage), `_get_enemy_pos()` predict divisor and noise, `_aim_to_ideal()` speed and
  offset, hearing range `HEAR_RANGE * hear_volume / 60` (Good stays 26 cubes),
  and the AC `DoCombatNav` hold for skill > 2 when the enemy is > 90 deg off view.
- `settings.gd`: `bot_skill_index()` maps menu difficulty Easy -> 3 (worse),
  Normal -> 1 (good, AC default), Hard -> 0 (best).
- Tests: section K in `test_dev_map.gd` (5 checks: table values vs cfg, difficulty
  mapping, setup skill, FOV/always-detect, aim turn speed). Dev suite: **54 PASS,
  0 FAIL, `DEV SUMMARY fails=0`**; play suite: `TEST SUMMARY fails=0`; both exit 0.
- Not done: `min_general_delay`/`max_general_delay` are not parsed by AC and not used;
  combat item search, waypoint navigation, bot grenades/knife, weapon choice and
  human playtest remain. Details in `BOT_SKILL_REPORT.md`.

## Phase 9 - Human-like bot behaviour (2026-12-23)

Files: `scripts/bot.gd`, `tools/test_dev_map.gd`, `docs/BOT_HUMAN_REPORT.md`.
Web research sources and numbers are listed in `BOT_HUMAN_REPORT.md`.

- `bot.gd`: skill rows get new human-like keys (track_lag_ms, aim_init_deg,
  aim_floor_deg, aim_half_ms, burst_min/max, strafe_min/max); AC cfg values unchanged.
- Aim: tracking lag (aim at the position `track_lag_ms` ago from a 600 ms history) plus
  AC leading; converging aim error (large on acquire, exponential shrink to a skill
  floor, jumps on strafe reversal / target jump / taking a hit); slow hand sway; the
  per-tick random offset in `_aim_to_ideal` is removed (skill turn speed kept).
- Fire: bursts of `burst_min..burst_max` at 120 ms, pauses between bursts (shorter
  bursts and longer pauses at range and for lower skill, 18% long re-aim pause).
- Movement: strafe runs of 0.18-0.74 s with short pauses and random flips (wall probes
  kept), counter-strafe while firing at > 12 cubes (best/good/medium), occasional
  strafing jumps (best/good/medium, never in place), retreat to a health/ammo item at
  health <= 32, backpedal while reloading.
- Tests: section L in `test_dev_map.gd` (5 checks: error convergence, strafe-reversal
  jump, tracking lag, burst gaps, strafe runs). Dev suite: **59 PASS, 0 FAIL,
  `DEV SUMMARY fails=0`**; play suite: `TEST SUMMARY fails=0`; both exit 0.
  Probe match 60 s, 4 bots: 18 and 15 frags, 0 stuck seconds, no errors.
- Not done: human playtest; cover/peeking, weapon choice, bot grenades/knife/crouch,
  teammate awareness. No separate backup for this phase (last full backup is
  `backup_pre_bot_skill_2026-12-23`).

## Phase 10 - Aim feel: mouse-look feedback and viewmodel life (2026-12-24)

Files: `scripts/player.gd`, `scripts/hud.gd`, `tools/test_dev_map.gd`,
`tools/test_play.gd`, `docs/AIM_FEEL_REPORT.md`.
Full backup before edits: `../backup_pre_aim_feel_2026-12-24`.

- Recording review found the mouse-look and hit math correct (AC 3/33 deg per
  count, immediate, no smoothing) but no on-screen response to aiming/shooting:
  gun fixed to the camera, static crosshair, no hit marker or hit sound.
- `player.gd`: viewmodel look lag (smoothed view angular speed moves/tilts the
  gun opposite the turn, then it settles) and a 1.1 deg strafe camera roll in
  `head.rotation.z` (death camera still level). Visual only; aim unchanged.
- `hud.gd`: per-shot crosshair pulse (0.085 s, up to 22 %), hit marker ticks on
  enemy hits (0.16 s, white; red-orange on kill; unscoped and scoped) and AC's
  `impact_t.ogg` hit sound at -11 dB on hits.
- Tests: section M in `test_dev_map.gd` (2 checks: look-lag eases back, strafe
  roll eases back) and `p10_aim_feedback_pulse_and_hitmarker` in `test_play.gd`.
  Dev suite: **61 PASS, 0 FAIL, `DEV SUMMARY fails=0`**; play suite: **140 PASS,
  `TEST SUMMARY fails=0`**; both exit 0. Windowed 1280x720 frame check confirmed
  the pulse, both markers and the gun lag/return.
- Not done: human playtest; tuning values are a feel choice (see
  `AIM_FEEL_REPORT.md` section 4).

## Phase 11 - Combat feel: shot kick, hit flinch, landing dip (2026-12-24)

Files: `scripts/player.gd`, `tools/test_dev_map.gd`, `tools/test_play.gd`,
`docs/COMBAT_FEEL_REPORT.md`.
Full backup before edits: `../backup_pre_combat_feel_2026-12-24`.

- `player.gd` (visual only; aim ray and AC simulation unchanged):
  - Shot camera kick per gun (`CAM_KICK_PITCH`: 0.40-1.60 deg, assault 0.55,
    sniper 1.60 / 0.35x scoped, random yaw/roll, capped, fades in 0.055 s).
  - Hit flinch on `take_damage` (up to 1.0 deg pitch, 0.7 yaw, 0.9 roll).
  - Landing dip: critically damped spring (`LAND_DIP_MAX` 0.42 units, scaled
    by air time) solved exactly per frame, plus a small gun dip.
  - `_apply_view()` adds the kick to `head.rotation` and the dip to
    `head.position.y`; death camera untouched; `spawn_at()` resets new state.
- Tests: section N in `test_dev_map.gd` (5 checks) and
  `p11_camera_kick_flinch_and_landing_dip` in `test_play.gd`. Dev suite:
  **66 PASS, 0 FAIL, `DEV SUMMARY fails=0`**; play suite: **141 PASS, 0 FAIL,
  `TEST SUMMARY fails=0`**; both exit 0. Windowed 1280x720 frame check:
  assault shot moves the world 6-7 px, 1.0 deg reference 11 px, landing dip
  moves the floor about 20 px; crosshair and gun stay fixed.
- Not done: human playtest; tuning is a feel choice (see
  `COMBAT_FEEL_REPORT.md` section 3).

## Phase 12 - Team-frag round end, end-screen leaderboard, animations, map light bulbs (2026-12-24)

Files: `scripts/game.gd`, `scripts/hud.gd`, `scripts/ui_style.gd`, `scripts/main.gd`,
`scripts/player.gd`, `scripts/pickup.gd`, `scripts/world_builder.gd`,
`tools/test_dev_map.gd`, `tools/test_play.gd`, `docs/ANIMATION_LEADERBOARD_REPORT.md`.
Full backup before edits: `../backup_pre_animation_2026-12-24`.

- Leaderboard fix: the round ended when ALL bots together reached the frag limit
  ("DEFEAT - You 7 - Bots 20" while team icons showed CLA 21 vs RVSF 4). Now
  `game._check_team_frag_limit()` ends the round on TEAM frags from `team_frags()`; the
  player wins when their own team has at least as many frags as the other team.
- End screen `hud.show_end(victory)`: team score line ("CLA 21 — 18 RVSF"), your-team
  line, and a leaderboard table from `scoreboard_rows()` (winner band first, every player
  with frags/deaths, local player highlighted). Helpers: `end_board_rows()`,
  `end_team_scores()`.
- Animations (visual only): main menu staggered fade-in (`main._play_intro`); button and
  option hover/press scale (`UIStyle.wire_hover_scale`); pause and end panels fade and
  scale in while paused; leaderboard rows fade in one by one; TAB scoreboard slides up
  and fades in over 0.14 s; viewmodel idle breathing (`VM_BREATH_*`); pickup respawn pop
  (`Pickup.respawn_pop()`).
- Map light bulbs: `WorldBuilder.build_lights(map)` adds a `MapLights` node - 8 small warm
  unshaded bulbs on the dev map (3x3 grid, solid/low cells skipped), each with a socket,
  an additive halo billboard and an additive floor light pool.
- Tests: section O in `test_dev_map.gd` (+6) and `p12_*` in `test_play.gd` (+6). Dev suite:
  **72 PASS, 0 FAIL, `DEV SUMMARY fails=0`**; play suite: **147 PASS, 0 FAIL,
  `TEST SUMMARY fails=0`**; both exit 0. Windowed 1280x720 frames checked: menu, 3 lamp
  views (8 bulbs + floor pools), TAB scoreboard, pause panel, end leaderboard.
- Not done: human playtest; in-between animation frames not watched in motion; real maps
  not viewed in a windowed frame.

## Phase 13 - Map bulbs light the characters; GitHub update (2026-12-24)

Files: `scripts/world_builder.gd`, `scripts/game.gd`, `scripts/bot.gd`,
`scripts/md3_loader.gd`, `scripts/player.gd`, `scripts/ui_style.gd`,
`tools/test_dev_map.gd`, `docs/BULB_LIGHT_REPORT.md`.
Full backup before edits: `../backup_pre_bulb_light_2026-12-24`.

- Map light on characters (visual only, no new assets): a character that walks under a map
  light bulb lights up. `WorldBuilder.bulb_warmth(pos, bulbs)` gives a smooth 0..1 warm
  value from the horizontal distance to the nearest bulb (radius 6 cubes, bulb must hang
  above the position). `Game.bulb_warmth()` reads the bulb list stored on `MapLights`.
- Bots: `Bot._update_bulb_light()` adds a warm tint to the MD2 `light_color` and shows a
  soft additive billboard halo (`BulbGlow`, `BULB_HALO_COLOR`, 0.12 s fade) around the
  model. A bot away from the bulbs fades back to normal.
- Player weapon and hands: the HUD MD3 shader has a per-instance `bulb_color` uniform;
  `Player._update_viewmodel_bulb_light()` warms the viewmodel near a bulb and fades it out
  away from it (0.12 s). Aim, spread and hit math are unchanged.
- Tests: section P in `test_dev_map.gd` (+3: warmth falloff, bot lights up and fades,
  viewmodel lights up and fades). Dev suite: **75 PASS, 0 FAIL, `DEV SUMMARY fails=0`**;
  play suite: **147 PASS, 0 FAIL, `TEST SUMMARY fails=0`**; both exit 0. Windowed 1280x720
  frames checked: bot lit under a bulb vs unlit away from it; gun and hands warm under the
  bulb vs cool.
- Hover scale fix: `UIStyle._scale_to()` checks `has_meta("ui_scale_tween")` before it
  reads the meta value, so the first mouse hover no longer prints a `get_meta` error in the
  game log.
- GitHub: the project is committed and pushed to `mohd5610/assaulted-cube-mohdk` (`main`).
- Not done: human playtest; the fade in motion was not watched as a video.

## Phase 14 - Bomb range, real smoke, bot polish, character lighting (2026-12-24)

Files: `scripts/grenade_projectile.gd`, `scripts/game.gd`, `scripts/impact_fx.gd`,
`scripts/smoke_fx.gd` (new), `scripts/bot.gd`, `scripts/player.gd`, `scripts/ac_map.gd`,
`scripts/md2_loader.gd`, `scripts/md3_loader.gd`, `tools/test_play.gd`,
`tools/test_dev_map.gd`, `docs/BOMB_SMOKE_CHARACTER_REPORT.md`.
Full backup before edits: `../backup_pre_bomb_smoke_2026-12-24`.

- Bomb range: `GrenadeProjectile.EXPLOSION_RADIUS = 16.0` (was AC `EXPDAMRAD` 10). Damage stays
  linear `int(200 * (1 - dist / 16))`; `Game._explode_grenade()` and `ImpactFX.explosion()`
  use the radius for damage, flash layers, sparks and the floor shock ring.
- Real smoke: new `SmokeFX` (Node3D, group `explosion_smoke`): 34 soft billboard puffs + 22
  embers; outward burst with drag, wind, buoyant rise, fast growth, hot orange to grey haze,
  4.2-6.8 s fade; procedural lumpy cloud texture; simulated in `_step()` so headless tests
  cover it; frees itself when done.
- Bot animation (visual only): real ground/lateral speed measured from the AC sim; run cycle
  speed scales with ground speed; 130 ms stop hold; render-rate foot interpolation; smooth
  body yaw/pitch; strafe and forward lean; run bob; landing dip spring; recoil kick; hit
  flinch; idle breathing; soft contact shadow that shrinks/fades with jump height.
- Character lighting: `ACMap.light_at_pos_smooth()` bilinear light blend over cell centres
  plus temporal smoothing in the bot; MD2 and HUD MD3 shaders add a top light and thin rim
  light from the triangle normal; Phase 13 bulb warm light is kept.
- Viewmodel: speed-scaled movement bob (dip, side sway, roll) while moving on the floor;
  zero at rest; aim unchanged.
- Tests: `p6_grenade_explosion_50_damage_at_12` (renamed from the old 40-damage test),
  `p6_grenade_explosion_smoke_spawns`, `p6_grenade_beyond_radius_no_damage`, and section Q in
  `test_dev_map.gd` (+7). Dev suite: **82 PASS, 0 FAIL**; play suite: **149 PASS, 0 FAIL**.
- Windowed Forward+ frames checked with a temporary driver (removed): running bot, blast
  flash/ring, smoke at 0.10/0.65/1.65/3.25 s; no shader errors in the game log.
- Not done: human playtest; motion not watched as video.

## Follow-up: character brightness (2026-12-24)

The room was lit but the characters stayed very dark: AC player and weapon skins are dark
images (mean sRGB about 0.10 / 0.05) and the shaders only multiplied them by the map light.
- `scripts/md2_loader.gd` (bots, corpses, grenade): lift dark tones with `CHAR_GAMMA = 0.58`,
  `CHAR_GAIN = 1.35` before the map light; top light 0.82..1.12, rim 0.22.
- `scripts/md3_loader.gd`: `HUD_SHADER` (viewmodel) lifts with `HUD_GAMMA = 0.60`,
  `HUD_GAIN = 1.45`; world `MODEL_SHADER` / `MODEL_SHADER_DOUBLE` use `MODEL_GAMMA = 0.60`,
  `MODEL_GAIN = 1.35`. Light colours, bulb light and aim are unchanged; visual only.
- Test: `dev_character_skins_lifted_from_dark` in `tools/test_dev_map.gd` (section R).
  Dev suite: **83 PASS, 0 FAIL**.
- Windowed Forward+ frames checked on `ac_desert` and `dev_test_map`; bot crop mean rose
  from (18,15,13) to (50,35,34); no shader errors. Backup: `../backup_pre_char_light_2026-12-24`.
- Not done: human playtest.

## Follow-up: light gore (2026-12-24)

Light gore when a character gets shot: a small dark red blood splat at the hit point.
- New `scripts/blood_fx.gd` (`BloodFX`, group `blood_fx`): 2-4 dark red splat patches with a
  procedural splat texture (grow and fade in 0.32-0.50 s) plus 5-10 dark red droplets that
  fly out, fall and vanish (0.28-0.55 s). The blood sprays back toward the shooter so it
  stays in view. Simulated in `_step(dt)`; frees itself when done.
- `scripts/game.gd` `_apply_hit_impact(..., dir_ac)`: calls `BloodFX.spawn` at the hit point
  for bullets, knife and shotgun blasts. Amount 1.0 normal, 1.2 head, 1.45 sniper/shotgun,
  0.85 knife. Damage, aim and hit math are unchanged; no new asset files.
- Tests: section S in `tools/test_dev_map.gd` (+2): `dev_blood_splat_light_gore`,
  `dev_gunshot_hit_splats_blood`. Dev suite: **85 PASS, 0 FAIL**; play suite: **149 PASS,
  0 FAIL**. Windowed Forward+ frames checked with a temporary driver (removed); no script or
  shader errors. Backup: `../backup_pre_light_gore_2026-12-24`; report:
  `docs/LIGHT_GORE_REPORT.md`.
- Not done: human playtest.
