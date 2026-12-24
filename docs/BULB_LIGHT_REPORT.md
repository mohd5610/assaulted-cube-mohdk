# Map bulbs light the characters — report (Phase 13, 2026-12-24)

Request: the map light bulbs must light up the character when the character goes next to a
light. No new assets: this is a code upgrade only.

## What changed

When a character walks under (or next to) a map light bulb, the character lights up with a
warm light. Away from the bulbs the character looks normal again. This is visual only: aim,
spread, hit detection and movement are unchanged.

- `scripts/world_builder.gd`
  - `build_lights()` stores the bulb world positions on the `MapLights` node (`bulbs` meta,
    8 entries on `dev_test_map`).
  - `WorldBuilder.bulb_warmth(pos, bulbs)`: smooth 0..1 warm value from the horizontal
    distance to the nearest bulb, radius `BULB_LIGHT_RADIUS = 6.0` cubes. A bulb counts only
    when it hangs above the position (ceiling gap <= 24 cubes), so a bulb in a room on
    another floor does not light the character.
- `scripts/game.gd`
  - `bulbs` array filled from the `MapLights` node; `Game.bulb_warmth(pos)` helper.
- `scripts/bot.gd`
  - `_build_bulb_glow()`: additive warm billboard halo (`BulbGlow`, 5.2 cubes) around the
    MD2 model, from a radial gradient made in code (no asset file).
  - `_update_bulb_light(delta)`: fades a warm value toward the bulb warmth (time constant
    0.12 s). Adds `BULB_GLOW_COLOR` to the model `light_color` (the model gets brighter and
    warmer) and shows the halo with alpha `0.42 * warm`. Resets on spawn.
- `scripts/md3_loader.gd`
  - `HUD_SHADER` (first-person weapon viewmodel) has an `instance uniform vec4 bulb_color`
    and adds `c.rgb * bulb_color.rgb` to `ALBEDO`. The shared material cache is untouched;
    the value is set per mesh instance.
- `scripts/player.gd`
  - `_vm_meshes` collects the viewmodel mesh instances in `_rebuild_viewmodel()`.
  - `_update_viewmodel_bulb_light(delta)` sets `bulb_color` to `VM_BULB_COLOR * warm`
    (0.12 s fade), so the gun and hands warm up under a bulb and fade back away from it.

## Checks

- `tools/test_dev_map.gd` section P (+3 checks):
  - `dev_bulb_warmth_falloff`: 8 bulbs; under a bulb 1.000, 3 cubes away 0.500, 24 cubes
    away 0.000, above the bulb 0.000.
  - `dev_bot_lights_up_near_bulb`: bot under a bulb: warm 0.984, halo visible, model
    light_color (1.94, 1.77, 1.45); 24 cubes away: warm 0.000 and halo hidden.
  - `dev_viewmodel_lights_up_near_bulb`: player under a bulb: lit 0.995, instance
    `bulb_color` (0.99, 0.78, 0.45); 22.6 cubes away: lit 0.000 and color (0, 0, 0).
- Dev suite: **75 PASS, 0 FAIL, `DEV SUMMARY fails=0`**, exit 0.
- Play suite: **147 PASS, 0 FAIL, `TEST SUMMARY fails=0`**, exit 0.
- Windowed 1280x720 frames (`/tmp/p13v_*.png`, temp driver deleted):
  - `bot_lit` vs `bot_unlit`: the bot under the bulb is brighter and warmer with a soft warm
    halo; the bot 9 cubes away is darker and has no halo.
  - `vm_warm` vs `vm_cool`: the gun and hands are clearly lighter and warmer under a bulb.

## Not checked

- Human playtest in motion: the fade-in and fade-out were not watched as a live video (only
  still frames after 0.6 s).
