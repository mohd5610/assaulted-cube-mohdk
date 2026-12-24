# PROJECT_AUDIT.md

Phase 1: audit of the current Godot project before modification. No files were changed
for this audit. Line numbers refer to the project at the start of Phase 4.

## 0. Scene and script inventory

- `project.godot`: main scene `res://scenes/main.tscn`; autoload `Settings`;
  1280x720 viewport (`canvas_items`, `expand`), Forward Plus, Jolt physics, MSAA 3D=2;
  no `[input]` action map; physics tick uses the Godot default 60 Hz.
- `scenes/main.tscn` + `scripts/main.gd`: builds the main menu in code, selects map
  and bot count through `Settings`, then opens `scenes/game.tscn`.
- `scenes/game.tscn` + `scripts/game.gd`: whole match manager (`Node3D`). Instantiates
  map, player, bots, pickups, HUD, audio, environment.
- `scripts/player.gd`: `CharacterBody3D` + `CapsuleShape3D`; movement, input, camera,
  weapons, viewmodel and HUD updates all in one class (954 lines).
- `scripts/ac_map.gd`: `.acmap` parser (header, config, entities, RLE cubes), texture
  lookup, light loading, small query helpers.
- `scripts/world_builder.gd`: generates world `ArrayMesh` batches, one trimesh
  `StaticBody3D`, and mapmodel nodes.
- `scripts/bot.gd`: `Node3D` bot with direct position movement and simplified combat.
- `scripts/pickup.gd`: visual pickup node with local respawn timer.
- `scripts/hud.gd`: custom-drawn `CanvasLayer` HUD plus project pause/end panels and
  scoreboard.
- `scripts/weapon_db.gd`: weapon definitions, ammo/pickup tables, kill messages.
- `scripts/md2_loader.gd`, `scripts/md3_loader.gd`: custom AC model loaders (frame 0
  only, no tags/animation).
- `scripts/sfx.gd`: non-positional one-shot audio via `AudioStreamPlayer`.
- `scripts/pathfinder.gd`: grid path helper for bots.
- `scripts/impact_fx.gd`, `scripts/ui_style.gd`, `scripts/settings.gd`: effects, UI
  styling, settings.
- `scripts/main.gd`: menu and scene transition.
- `tools/`: conversion/bake scripts, screenshot driver, `test_play.gd` headless test and
  several debug scenes. `scenes/` has no gameplay scene besides `main.tscn` and `game.tscn`.

## 1. Duplicated systems and incorrect architecture

1. **No single game clock or simulation loop.** `game.gd` runs match logic in
   `_process(delta)`; `player.gd` runs its own accumulator in `_physics_process`;
   `bot.gd`, `pickup.gd` and `hud.gd` run in `_process(delta)`; item respawns and
   respawn timers mix `delta` and `Time.get_ticks_msec()` (`pickup.gd`, `game.gd`,
   `hud.gd`). Pausing the tree therefore does not freeze every timer consistently.
2. **Two incompatible physics worlds.** Player movement uses `CharacterBody3D` and
   `move_and_slide()` against a giant trimesh `StaticBody3D`; bullets use Godot
   `PhysicsRayQueryParameters3D` against the same trimesh and additionally hit mapmodel
   boxes. Original AC only uses cube-grid rules for movement and hitscan; mapmodels do
   not block hitscan. The two systems cannot agree on floors, corners, slopes or clips.
3. **Simulation and rendering mixed.** Player input and camera rotation are handled in
   `_unhandled_input`; viewmodel/HUD updates happen inside physics callbacks; weapon
   fire can happen at most once per physics frame because attack is attempted in
   `_physics_process`; bots move directly in `_process` without collision. This fights
   the SceneTree lifecycle and makes timing frame-rate dependent.
4. **Match state split across nodes.** Player state lives on `Player`, bot scores on each
   `Bot`, item timers on each `Pickup`, frag lockout on `Game`, HUD messages on `Hud`.
   `Game` owns `respawn_bot()` and `_check_pickups()` but item nodes also run their own
   timers. Respawn immunity is applied once at startup in `Game` instead of on every
   player spawn.
5. **Placeholder / dead files.** `scripts/player.gd` contains commented and unused
   copies of old helpers; `flat_map.tscn`, `collision_shape_3d.gd` and
   `zz_tmp_add_green_line.gd` are stray test artifacts; `tools/dbg_*.gd` and
   `tools/dump_radar.gd` are debug-only. `addons/` is unrelated to this project.
6. **Resource loading.** Every map/model load is synchronous on the main thread; no
   `ResourceLoader` use for keep-alive/caching; map assets are re-created on every match;
   `weapon_db.gd` and `ac_map.gd` duplicate item/entity name tables partially.

## 2. Timing, input and camera defects

- **Physics tick mismatch.** `project.godot` uses 60 Hz; original `PHYSFPS` is 200
  (`physics.cpp`: `PHYSFPS 200`, `PHYSFRAMETIME 5`). `player.gd` accumulates time with
  its own constant, so timers, attacks and movement do not share AC's 5 ms step.
- **Mouse sensitivity.** `Settings.mouse_sensitivity` defaults to `1.0`;
  `mousemove()` in AC uses `sens = 3.0` and `cursor / 33 * sensitivityscale`. Camera
  updates and recoil smoothing in `_unhandled_input`/`_physics_process` do not match
  AC's per-step `mousemove` + `fixcamerarange` pipeline.
- **Input hard-coded.** `player.gd` reads physical keycodes for WASD/Space/Ctrl/C/LMB/
  RMB/R/Q etc. instead of an InputMap. Project has no `[input]` section. AC defaults
  from `config/resetbinds.cfg` (`W forward`, `LSHIFT crouch`, `RCTRL jump`,
  `MOUSE1 attack`, `R reload`, `Q key_prevweapon`, `LALT key_showmap`) are not all
  represented (for example jump is on both Space and R-CTRL).
- **Weapon fire is frame-quantised.** `_physics_process` calls `_try_attack()` once per
  physics frame; `_gunwait`/`_attacking` are decremented in the same loop. Automatic
  weapons (attack delay 100 ms) and 200 Hz semantics are approximated at 60 Hz.
- **HUD uses wall clock.** `hud.gd` `_draw_equip()` and `_draw_radar_overlay()` read
  `Time.get_ticks_msec()`, so blink and attacking indicator do not freeze with the
  simulation and drift in pause.
- **Camera FOV/aspect.** Uses `Camera3D` defaults with custom code; check scope
  sensitivity path. AC `scopesensscale` default 0.5 matches current `0.5`, but the
  setting should remain explicit and source-cited.

## 3. Player physics and movement defects

1. **Residual vertical velocity after landing.** In `player.gd`, floor contact sets
   `_on_floor` but does not reliably zero `_velz`; AC `collide()` sets `vel.z = 0` on
   floor/ceiling contact. Result: upward drift/hop after jumps on some surfaces.
2. **One `move_and_slide()` per physics frame after microsteps.** The code computes
   several 200 Hz displacements and applies them in one capsule move; collision
   resolution order differs from AC's per-step `collide()` and slide retries
   (corner, y-only, x-only, drop). Step handling, wall sliding and ceiling contact are
   not AC-equivalent.
3. **Crouch eye height 5x too fast.** Current comment/value uses `9.6` cubes/s; AC
   `resizephysent()` uses `0.6 * speed / moveres` (approx. 1.92 cubes/s at normal
   speed) and clamps crouch eye height to `maxeyeheight * 3/4 = 3.375`.
4. **Missing AC mechanics.** No `crouchedinair` crouch-jump (`vel.z += 0.3`), optional
   double jump window (<250 ms, height > 0.2, velocity scale 1.25), ladder movement
   (only forward/backward, `vel.z` +-1), water vertical damping (`vel / 8`), player-player
   collision (`plcollide`) or push, and clip entities (`TAGCLIP`, `TAGPLCLIP`, `mmcollide`).
5. **Hitbox mismatch.** Player has a Godot capsule, not the AC box/cylinder/head sphere.
   Bot hit tests use the same approximate capsule/trimesh logic.
6. **No corner/FHF/CHF collision.** Movement relies on the trimesh approximation; AC
   corner cells and heightfields have specific `vdelta` and `cornertest` rules.
7. **Jump input.** AC uses jump edge (`jumpn`) disallowed while crouching; current code
   polls `is_action_just_pressed`-style state through physical keys in physics; double
   jump/crouch rules are not reproduced.

## 4. Weapon and combat defects

1. **Timers.** Attack gating uses per-frame decrements; reload/switch timings are
   approximations, not AC's `updatelastaction()`/`gunwait`/`weaponchangetime = 400`.
2. **Reload model.** AC `weapon::reload()` refuses at full mag/empty reserve, adds
   `reloadtime` to `gunwait` and transfers bullets immediately; verify current code
   matches exactly (it is close but timers are frame based).
3. **Shotgun vs player.** `_resolve_shotgun()` skips the local `Player` as a target, so
   bots' shotguns cannot damage the player correctly and player self-checks differ. Bonus
   distance uses feet instead of the AC eye position.
4. **Sniper/knife.** Sniper 3x headshot/gib and knife gib rules are not applied
   consistently for non-player shooters (bot shots use `resolve_bot_shot` which is
   simplified). `intersectgeometry()` is not used to shorten hitscan against the cube
   grid before target tests; Godot raycasts hit mapmodel boxes that AC ignores as vision
   blockers.
5. **Grenade.** `WeaponDB` and HUD support grenade counts, but there is no AC grenade
   projectile/explosion implementation; grenade weapon is not functional.
6. **Recoil/spread/scope.** Partial AC recoil/spread is present, but scope spread timing
   (50 -> 1 over 180 ms), scope recoil division after 180 ms and sniper un-scope on
   reload are incomplete.
7. **Effects.** No bullet-hole decals or AC shot tracers consistently; impact effects
   are approximate.

## 5. Map conversion and rendering defects

1. **Entity coordinates.** `ac_map.gd` places items, spawns and mapmodels at cell
   centers `(x + 0.5, ..., -(y + 0.5))` instead of AC integer `(e.x, e.y)` coordinates
   (with Godot's `-y` mapping). This shifts everything by half a cube from AC and
   changes pickup/trigger positions.
2. **Entity relocation.** `_nearest_open_cell()` moves entities whose cell is solid or
   closed; AC renders items at `e.x/e.y` and only relocates a spawning player through
   `entinmap()`; mapmodels remain at their map coordinates.
3. **Parser gaps.** Missing RLE code 254 (pre-v6), missing `floor >= ceil` clamp
   (`floor = ceil - 1`), ignores texture scale flags/extra config fields (`texture 0 ...`
   scale), and entity config parsing covers only a subset of `mapmodel`/`texture` fields.
4. **World mesh issues.** Wall UVs multiply by `TEX_SCALE` twice
   (`y * TEX_SCALE * scale_for(slot)` where `scale_for = 32 / tex_width`), making wall
   textures repeat about 32x too densely versus AC's `texturescale = 32` rule; flats use
   the correct single scale. Floors/ceilings/walls are emitted without AC's exact
   wall-facing/neighbor culling, corner geometry and heightfield logic; FHF/CHF
   neighbor heights are approximated in `_fh()`/`_gh()`.
5. **Mapmodel lighting.** `world_builder.gd` draws mapmodels unlit white with a comment
   claiming AC light 0; `rendermodel.cpp` tints models with cube light
   `glColor3ub(s->r,s->g,s->b)`. Collision boxes for mapmodels use `rad + 1.1` on the
   gameplay layer, blocking hitscan even though AC hitscan ignores mapmodels.
6. **Lighting.** Baked per-cell light is used as flat vertex colour without AC's
   overbright x2 multiply and neighbor interpolation; the baked light is an offline
   approximation (`bake_light.py`), so results differ from `worldlight.cpp`.
7. **Tags and special entities.** CLIP/PLCLIP volumes, LADDER, SOUND, CARROT, CTF flags,
   LIGHT entities do not have gameplay implementations. Mapmodel config parser reads
   only a subset of fields.
8. **Spawns.** `Game._pick_spawn()` uses a random/farthest heuristic from its own code
   instead of AC's `findplayerstart()` FFA scan (at most 10 spawns, `SECURESPAWNDIST=15`,
   nearest-enemy logic) plus `entinmap()` relocation.

## 6. Entities and pickup defects

- `pickup.gd` draws items at cell centers with an extra `+1.0` elevation instead of
  AC `(e.x, e.y, floor + attr1/10)`; bob phase uses `pos.x - pos.z` where AC uses
  `sin(lastmillis/100 + e.x + e.y)`, and uses wall clock.
- Pickup radius/check point differs from AC's `(e.x, e.y, floor + eyeheight + attr1/10)`
  and `< 2.5`; 250 ms per-item cooldown and 500 ms post-spawn immunity are not both
  implemented per lifecycle.
- Respawn times are in `game.gd` (`_respawn_time`) with approximate values instead of
  `spawntime()` (`server.cpp:1812`) and player-count rules; timers use frame delta.
- Item respawn timers live in the `Pickup` node instead of the authoritative game state.
- Initial item spawn state and `setpickupspawn()` semantics need verification against
  AC.

## 7. Bot defects

- `bot.gd` extends `Node3D`, has no body or collision; it moves `global_position` in
  `_process` ignoring walls, heightfields, gaps, gravity and ladders. It cannot fall or
  be blocked.
- Simplified AI: only targets the local player, fixed 22 damage / 120 ms assault shots,
  no AC skill table (reaction, aim error/speed, attack delay, field of view, hearing,
  item search, circle strafing), no visibility based on AC `raycubelos`.
- Bot respawn delay (5 s) is not the AC bot re-add delay (7500 ms in
  `BotManager.Think`/`m_fReAddBotDelay`); bots do not use `spawnplayer()`/weapon state.
- Bot shots use a separate simplified resolver instead of the shared AC weapon/hitscan
  code; bots use Godot raycasts for line of sight.
- Bot visuals are frame 0 only; no weapon model or animation states.

## 8. HUD, menus, audio, settings

- **HUD**: crosshair size is hard-coded 15 and always expands for assault after 3
  shots; AC uses `crosshairsize` (sniper scope crosshair size 24.0) and only expands
  with `crosshairfx` 1/3. Blink/attack indicator use wall clock. Radar is a generated
  full-map texture; AC default `showmap=0` uses the circular vicinity radar generated
  in `drawminimap()` (`rendergl.cpp:804`, `renderhud.cpp:693`). Kill-message colours are
  approximate; AC font is not used. HUD health/armour/weapon layout is otherwise close.
- **Menus**: main menu, pause panel, end panel and TAB scoreboard are custom Godot UI
  ("GODOT EDITION" branding). They are functional but not original AC menus. Pause
  uses `get_tree().paused` and `PROCESS_MODE_ALWAYS` HUD; gameplay nodes are not uniformly
  pause-aware because of mixed timers.
- **Audio**: `Sfx.play()` creates non-positional `AudioStreamPlayer` one-shots with no
  distance attenuation, no loops for map sounds, no spatial footsteps, no polyphony
  management. `AudioStreamPlayer3D` is unused.
- **Settings**: `mouse_sensitivity = 1.0` (AC default 3.0), `frag_limit = 20`,
  `bot_count = 4`, `difficulty = 1`; no key rebinding, no AC settings names.

## 9. Test and tooling state

- `tools/test_play.gd` depends on private fields (`_gunwait`, `_attacking`,
  `_try_attack()`, `spawn()`, `_check_pickups()`, `_pitchvel`) and on the 60 Hz project
  setup; it must be updated with the new architecture, not deleted.
- `tools/shot.tscn` renders via `SubViewport` and `await RenderingServer.frame_post_draw`
  for screenshots; it can stay as the visual check harness but must wait for the new
  simulation clock.
- `tools/bake_light.py`, `tools/convert_assets.py` produced the existing derived assets;
  they are not required at runtime and must not be rerun destructively.

## 10. Resource handling and hygiene

- Assets: 44 `.acmap` maps plus `.light` files, textures, models and audio are present
  under `assets/`; `docs/original/` holds reference screenshots. These must be preserved.
- Synchronous parse/build of the entire map and model textures on scene load causes a
  startup hitch; `ACMap` and `WorldBuilder` should cache parsed grids/textures/materials
  between matches where safe.
- Debug tools and stray temporary scene/script files should be removed or moved out of
  gameplay paths only after backup and with a record of the change (Phase 4 hygiene).

## 11. Summary severity

| Severity | Findings |
|---|---|
| Critical | No shared simulation clock; Godot capsule/trimesh physics instead of AC movement; frame-quantised weapons; entity positions wrong by half a cube; hitscan via trimesh that includes mapmodels; missing AC corner/FHF/CHF and item rules |
| High | Bot physics/AI disconnected from AC; pickup lifecycle on wall clock; no reload/switch/scope timing parity; shotgun/bot damage errors; map UV scale 32x bug; no clip/ladder/water/player collision |
| Medium | InputMap/hard-coded keys and sensitivity; HUD crosshair/radar differences; non-positional audio; synchronous resource loads; spawn selection heuristic |
| Low | Stray debug files; partial config parsing; cosmetic effects and UI branding |

Phase 2 (`GODOT_ARCHITECTURE.md`) and Phase 3 (`IMPLEMENTATION_PLAN.md`) define the
controlled fixes for these findings.
