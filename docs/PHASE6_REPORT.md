# Phase 6 — AssaultCube authenticity verification report

Date: 2026-12-23. Project: AssaultCube 1.3.0.2 -> Godot 4.8 (Linux x86_64).

Backup before Phase 6 edits: `P/../backup_pre_phase6_2026-12-23` (sibling of the project).
No commits, pushes or deploys were made.

## 1. Manual playtest status (REQUIRED, OUTSTANDING)

**No human playtest has been done.** The assistant cannot physically play the game. All
results below come from headless checks, scripted input, and a scripted live window. These
are not human playtesting and do not prove authenticity of feel.

A runnable test build and a step-by-step human checklist are ready:

- Build: `build/phase6_test/AssaultCubeGodot.x86_64` (Linux x86_64, embedded PCK,
  151,869,120 bytes, SHA-256 `4b8180f0ec928700d53b01fa2674b9a27b33ae56a451c0e9eb471752634ee86c`).
  Export excludes `tools/` and `docs/` and includes the raw game data (`*.acmap`,
  `*.light`, `*.md2`, `*.md3`, `*.cfg`, `*.txt`).
- Checklist: `docs/PHASE6_HUMAN_PLAYTEST.md` (sections A-F: menu, movement feel,
  visuals, bots, grenade/knife/quick actions, free notes).
- Check: the exported binary was launched headless with `--quit-after 3`; it exited 0. A
  human has not run it interactively or viewed its rendered menu/gameplay.

## 2. Actual differences remaining

### Movement feel
No physics values were changed in Phase 6. Earlier phases set the 200 Hz AC motion model
and live checks still measure forward/backward/diagonal/strafe speeds, jumping, air
control, crouching and mouse look (for example live forward steady 15.84, diagonal 22.43,
jump height 2.94 cubes, air time 595 ms, crouched speed 6.41). Subtle feel - start/stop
mouse response, camera motion, landing, crouch transitions, rapid direction changes,
circle strafing - is **not human-verified**. Use checklist section B.

### Visual differences still present
Fixed and compared in `docs/compare/ac_desert_p6_ref_vs_port.jpg` and
`docs/compare/ac_desert_p6_detail_cmp.jpg` (same `ac_desert.acmap`, x=170.30 y=169.60,
yaw 251, FOV 90):

- Bulb/hanging skin now matches AC (white glass, dark socket).
- Grenade pickup colours now match AC (white/red) instead of dark.
- Room ceiling/wall shading now has the per-vertex corner light gradient.
- Crosshair is white with alpha mask (no black box).
- Radar now uses 4 px/cell floor texture with cell light; team icon badge (CLA/RVSF) is
  drawn; radar icons are loaded.

Remaining visible differences:

- HUD messages/top text use Godot's font, not AC's bitmap font (unfinished).
- AC's `fps 200` counter is absent.
- Viewmodel is slightly larger and sits further right/lower than AC; glove/hand shading
  is a little brighter/greener.
- Radar map is slightly darker/greyer than AC's tan radar; blue teammate blip only shows
  when a teammate is alive (the reference capture had 0 bots, so AC shows none).
- AC `/whereami` debug text is not shown in normal play (only the capture used it).
- Crosshair does not switch to AC's teammate-warning colour over teammates.

### Bot AI differences still present
Implemented this phase: enemy-team nearest-visible targeting (player or enemy bot),
team-aware bot-versus-bot visibility and fire, no reload while a visible enemy remains
when the magazine is not empty, AC `sMinDesiredAmmo` = 6 reload threshold, 20-round
magazine / 40 reserve / 2 s reload, wall-probing strafes and circle strafe at 10-26 cubes,
5 s bot respawn, unclamped visual light, and cleared combat state on death/spawn.

Still simplified compared with AC `bot_ai.cpp`:

- Bots use the assault rifle only. AC `ChoosePreferredWeapon()` and weapon switching are
  not implemented.
- AC bot skill files/levels (aim speed, attack delay, search delay, prediction, circle
  strafe flags) are not reproduced; menu difficulty does not change bot skill parameters.
- No bot item pickup/shopping, hearing, crouch logic, sniper scope logic, hunting or full
  AC waypoint/pathfinding. Navigation is the port's simplified existing pathing.
- Bots do not use grenades or knife.

### Missing gameplay still present
Implemented and tested this phase: grenade selection/held/throw state, quick grenade,
quick knife, TDM menu label, bot respawn timer, team spawn filter. Bots still do not use
grenades/knife; no AC HUD hints or demo/spectator features were added. See
`docs/PHASE6_HUMAN_PLAYTEST.md` section E for manual checks.

## 3. Changes made

### Visuals and HUD
- `scripts/md3_loader.gd`: removed V flip (AC `md3.h` reads tcverts raw and SDL uploads
  rows top-down like Godot); non-HUD lighting uses `light * 2` unclamped. Fixes bulb glass,
  pickup colours, viewmodel gun texture and bot light.
- `scripts/world_builder.gd`: floor/ceiling polygons now interpolate per-corner cell light
  at `(x,y)`, `(x+1,y)`, `(x+1,y+1)`, `(x,y+1)`; bounds guard added.
- `scripts/hud.gd`: crosshair RGB -> white RGBA mask; teamicons texture loaded and drawn
  top-right; radar rebuilt at 4 px/cell with floor texture and cell light; radar map
  transform corrected (pos*4, scale*2.4/4).
- `scripts/pickup.gd`: `setup_item(item, light)` uses `nade.jpg` and cell light; `game`
  assigned before setup so pickup respawn clock uses game simulation time.
- `scripts/impact_fx.gd`: added `explosion(parent, pos)` flash and sparks.
- Assets added: grenade MD2 models and configs, `assets/misc/teamicons.png`,
  `assets/misc/font_default.cfg`, `assets/models/pickups/nade/md3.cfg`.

### Gameplay (verified against AC 1.3.0.2 source before implementing)
- `scripts/grenade_projectile.gd` (new): AC grenade prepare/throw (10 x 10 ms steps, DNF
  snap, visual), bounce physics and bounce sound, visual light x2, fuse/explode hook,
  destroy visual.
- `scripts/player.gd`: grenade state machine (select with mag > 0, activation consumes one,
  held in hand until release, throw wait, velocity formula, auto-switch to primary after
  last grenade, drop in-hand grenade on death); quick grenade on G (cook in hand, throw on
  release, restore previous gun); quick knife on MOUSE3 press (`weapon knife; attack`
  alias; release does not cancel the swing; a pending knife attack is held until the
  non-auto swing fires).
- `scripts/input_setup.gd`: added `quick_knife` on MOUSE_BUTTON_MIDDLE; quick_nade G kept.
- `scripts/game.gd`: projectile list, add/tick/explode grenades using AC distance to actor
  middle, `200 * (1 - dist/10)` damage with radius 10, push direction, self-damage, gib
  kill and player/bot scoring; `resolve_bot_shot()`; pickups reset on game clock.
- `scripts/bot.gd`: enemy-team target selection/visibility, bot-vs-bot combat, AC reload
  rules (`CheckReload`: min 6, no reload while enemy visible and mag > 0, 2 s reload),
  20/40 ammo, wall-probing strafes, circle strafing, 5 s respawn, reset on death/spawn.
- `scripts/main.gd`: menu subtitle "GODOT EDITION • SINGLE-PLAYER TEAM DEATHMATCH";
  footer lists G quick grenade and MOUSE3 quick knife.

Source references checked: `weapon.cpp` (grenade attack state, throw wait 325 ms,
attackdelay 650 ms, explosion damage/radius, bounce), `bot_ai.cpp` (`CheckReload`,
`ChoosePreferredWeapon`, skill code), `bot.cpp`/skill config, `resetbinds.cfg`
(`key_knifeattack`), `clientgame.cpp` team spawn selection, `md3.h`/`texture.cpp` UV
handling, `hud.cpp` radar/crosshair/team icons.

## 4. Automated results

Test command:
`godot --headless --path . res://tools/test_play.tscn` (timeout 200 s).

- Final run: **101 TEST PASS, 0 TEST FAIL, `TEST SUMMARY fails=0`**, no script errors.
- All 71 pre-Phase-6 checks still pass. 30 new P6 checks:
  `p6_menu_tdm_label`, `p6_crosshair_alpha_mask`, `p6_team_icon_and_radar_loaded`,
  `p6_pickups_use_sim_clock`, `p6_pickup_nade_cfg_ships`,
  `p6_bot_respawn_time_5000ms`, `p6_team_spawns_filtered_by_team`,
  `p6_test_lane_found`, `p6_grenade_selectable_with_mag`,
  `p6_grenade_activation_takes_one_mag`,
  `p6_grenade_held_in_hand_not_thrown`,
  `p6_grenade_release_enters_throwing`, `p6_grenade_throw_velocity_nonzero`,
  `p6_grenade_throwwait_then_keeps_slot_with_mag`,
  `p6_grenade_explosion_40_damage_at_8`,
  `p6_grenade_kill_one_frag_and_gib_msg`, `p6_grenade_bounce_rests_on_floor`,
  `p6_quick_knife_switches_and_hits`, `p6_quick_nade_cooks_in_hand`,
  `p6_quick_nade_release_throws`, `p6_quick_nade_returns_to_previous_gun`,
  `p6_grenade_auto_switch_after_last`, `p6_bot_targets_enemy_ignores_same_team`,
  `p6_bot_vs_bot_mutual_visibility`,
  `p6_bot_vs_bot_shot_spends_ammo_and_damages`,
  `p6_bot_does_not_reload_with_visible_enemy`,
  `p6_bot_reloads_when_no_enemy_low_ammo`,
  `p6_bot_reload_refills_from_reserve`, `p6_bot_respawn_timer_is_5000ms`,
  `p6_bot_respawns_on_timer`.
- Note: the first P6 run had 3 failures, fixed by (a) holding a pending quick-knife attack
  until it fires, and (b) moving test bots to 3 and 7 cubes: at 2 cubes the bot spawn
  collided with the player's 1.1 radius actor and AC `entinmap` relocated it.

Scripted live window run (`tools/live_validate.tscn`, 4 bots, 1920x1080, DISPLAY=:0):
completed with `LV|DONE`, no script errors, 21 output files; movement, weapon fire/reload/
switch, player kill, bot attack, death overlay and click respawn all produced valid data.
`key3_grenade selectable=false` is expected: the player spawns with 0 grenades in AC.
This is injected input, not human play.

## 5. Screenshots (matching map, coordinates, yaw, FOV)

Original/reference and Godot captures use the same `ac_desert.acmap` at
x=170.30 y=169.60, yaw 251, FOV 90, 1920x1080:

- `docs/compare/ac_desert_p6_ref_vs_port.jpg` - AC 1.3.0.2 live reference (left) and
  Godot Phase 6 (right), labeled.
- `docs/compare/ac_desert_p6_ref_godot.png` - full-size Godot Phase 6 reference capture.
- `docs/compare/ac_desert_p6_detail_cmp.jpg` - detail pairs (bulb, crosshair, radar +
  team badge), AC left / Godot right.
- `docs/compare/ac_desert_p6_live_montage.jpg` - scripted live run: menu, spawn, fire
  while moving, reload, combat, bot death, dead overlay, respawn.
- `docs/compare/ac_desert_p6_live_spawn.jpg`, `_live_muzzle_flash.jpg`,
  `_live_respawn.jpg`, `ac_desert_p6_live_output.txt`, `ac_desert_p6_live_summary.json`.
- Original AC reference source frame: `docs/compare/ac_desert_p5_ref_ac.png` (reused).

## 6. Unfinished features

- Human interactive playtest (checklist prepared; not performed).
- HUD/messages AC bitmap font (`font_default.cfg` copied but not used for text rendering).
- AC fps counter, exact viewmodel placement/scale and glove shading, exact radar tint,
  teammate crosshair warning.
- Full AC bot AI: weapon choice, skill configs/difficulty scaling, prediction, hearing,
  item goals, crouch/scope behavior, grenades/knife, full waypoint navigation.
- Human verification of movement feel, audio balance, long-session stability and
  performance on target hardware.
