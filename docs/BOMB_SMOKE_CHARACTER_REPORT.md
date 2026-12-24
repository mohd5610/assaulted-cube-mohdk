# Phase 14 - Bomb range, real smoke, bot animation and character lighting (2026-12-24)

Request: bigger bomb range, real-life smoke after the blast, bots that run smoothly without
looking glitchy, better character physics/animation, and premium character lighting.

Backup before edits: `../backup_pre_bomb_smoke_2026-12-24`.
No new asset files were added. Aim, hit and movement math are unchanged except the requested
blast radius. Bot and viewmodel changes are visual only.

## Bomb range

- `GrenadeProjectile.EXPLOSION_RADIUS = 16.0` (AC `EXPDAMRAD` was 10).
- `Game._explode_grenade()` uses the new radius for explosion visuals and the damage loop.
  Damage stays linear: `int(200 * (1 - dist / 16))` - 100 at 8 cubes, 50 at 12, 0 at 16+.
- `ImpactFX.explosion(parent, pos, radius := 16.0, floor_y := NAN)` scales the three additive
  flash layers and sparks with the radius and adds a warm floor shock ring (toned down so it
  does not wash out the floor).

## Smoke (`scripts/smoke_fx.gd`, new)

- `SmokeFX.spawn(parent, pos, radius)`: 34 soft billboard puffs + 22 flying embers per blast.
- Puffs burst outward with drag, drift with a light wind, rise (faster while hot), grow
  quickly then billow slowly, turn from hot orange to dark grey and then light grey haze,
  and fade out over 4.2-6.8 s. Embers arc up, fall and fade in 0.45-1.15 s.
- Puff texture is a cached procedural lumpy cloud (fbm value noise, radial alpha).
- Plain quads simulated in `_step()` / `_process()` (no GPU particles), so it works the same
  in headless tests. Node name `ExplosionSmoke`, group `explosion_smoke`; `is_done()` and
  `active_puffs()` helpers; frees itself when done.

## Bot animation and "physics" (visual only, `scripts/bot.gd`)

- Real ground speed and lateral speed are measured from the AC sim each tick (never written
  back to the sim).
- Run cycle speed scales with real ground speed, so slow movement does not skate. A 130 ms
  stop hold keeps the run cycle over small strafe pauses (no run/idle flicker).
- Render-rate feet interpolation between sim ticks; smoothed body turn (`VIS_YAW_TAU`) and
  pitch; strafe lean, forward run lean, run bob (two steps per cycle), landing dip spring on
  landing, recoil kick when firing, hit flinch on damage, idle breathing.
- Soft round contact shadow on the floor under the model (`ContactShadow`), shrinks and fades
  with jump height, hidden when dead.
- Smooth map light: `ACMap.light_at_pos_smooth(p)` blends the 4 nearest cell-centre lights
  (bilinear), then the bot eases its light over time (`VIS_LIGHT_TAU`). Bulb warmth from
  Phase 13 is kept.

## Character lighting (shader only)

- `MD2Loader.SHADER_CODE` (bots/models) and `MD3Loader.HUD_SHADER` (player weapon/hands):
  screen-space triangle normal gives a soft top light and a thin rim light, on top of the
  AC map light colour and bulb warmth. No new uniforms or assets.

## Player viewmodel (`scripts/player.gd`, visual only)

- Speed-scaled movement bob while moving on the floor: footstep-rate vertical dip, side sway
  and small roll (`VM_STEP_BOB_*`). Zero when standing still; scoped view has no bob.

## Tests

- `tools/test_play.gd`: `p6_grenade_explosion_50_damage_at_12` replaces the old 40-damage
  test (the radius is 16 now), plus `p6_grenade_explosion_smoke_spawns` and
  `p6_grenade_beyond_radius_no_damage` (16.5 cubes = no damage). Play suite: **149 PASS,
  0 FAIL, `TEST SUMMARY fails=0`**, exit 0.
- `tools/test_dev_map.gd` section Q (+7): wider radius, smoke plume grows/rises/fades/done,
  smooth map light across cell borders, bot run-cycle sync and stop hold, bot lean/bob/recoil/
  landing/shadow/light, dead bot hides shadow, viewmodel movement bob with unchanged aim.
  Dev suite: **82 PASS, 0 FAIL, `DEV SUMMARY fails=0`**, exit 0.

## Windowed check (Forward+ Vulkan, 1280x720)

- Temporary `tools/p14_visual` driver (removed after use) rendered the game scene: no shader
  or script errors in the log. Frames checked: posed running bot near the player, blast at
  0.10 s (warm floor ring, sparks), 0.65 s (first grey smoke rising), 1.65 s (thick grey
  cloud), 3.25 s (smoke haze at the ceiling).

## Not done

- Human playtest; motion was not watched as a live video, only still frames and headless
  tests. Full map light variation on all maps was not checked by eye.

## Follow-up: character brightness (2026-12-24)

- Problem: the room was lit, but characters stayed very dark. Cause: the AC player skins
  are very dark images (CLA redvest mean sRGB about 0.10, weapon skin about 0.05) and the
  character shaders only multiplied them by the map light (about 1.0 on the test map).
- Fix (visual only, shader side): lift dark tones before the map light, with a gamma curve
  and a small gain.
  - Bot/corpse/grenade MD2 shader (`scripts/md2_loader.gd`): `CHAR_GAMMA = 0.58`,
    `CHAR_GAIN = 1.35`; top light range 0.82..1.12, rim 0.22. Bot light values and the
    Phase 13/14 map-light smoothing and bulb warm light are unchanged.
  - Viewmodel MD3 shader (`scripts/md3_loader.gd` `HUD_SHADER`): `HUD_GAMMA = 0.60`,
    `HUD_GAIN = 1.45`; top light 0.84..1.10, rim 0.18. Bulb light unchanged.
  - World MD3 shaders (`MODEL_SHADER`, `MODEL_SHADER_DOUBLE`, e.g. weapon pickups):
    `MODEL_GAMMA = 0.60`, `MODEL_GAIN = 1.35`.
- Test: `tools/test_dev_map.gd` `dev_character_skins_lifted_from_dark` reads the shader
  constants, applies the lift to the real bot and weapon skins and checks the display
  brightness rises from dark (about 0.08 / 0.05) to visible (about 0.31 / 0.25).
- Windowed check (Forward+ Vulkan): frames on `ac_desert` and `dev_test_map`, no shader
  errors in the log. On `ac_desert` the bot crop mean rose from (18,15,13) to (50,35,34)
  against walls of (33,27,20). The viewmodel gun now shows its metal detail.
- Not done: human playtest. Full backup of touched files: `../backup_pre_char_light_2026-12-24`.
