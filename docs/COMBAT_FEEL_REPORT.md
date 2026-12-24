# Combat Feel Report — shot kick, hit flinch and landing dip

Date: 2026-12-24
Project: `new-game-project` (Godot AssaultCube recreation)

Goal: answer "do what u want to do to help the game be alive" by adding screen
life to shooting and movement, on top of the Phase 10 aim feedback. All new
effects are visual only. They never change `_yaw`, `_pitch`, `aim_dir_ac()` or
the AC simulation (shots, recoil, movement stay AC exact).

> Note: all checks below are headless, scripted, or measured on synthetic
> windowed frames. No human played the game during this update.

## 1. What changed (`scripts/player.gd` only)

- **Shot camera kick.** Every gun shot adds a short camera jolt: pitch up plus a
  little random yaw and roll, fading with `CAM_KICK_TAU` (0.055 s). Kick pitch
  per gun is `CAM_KICK_PITCH` (degrees, by WeaponDB id): knife 0, pistol 0.70,
  carbine 1.15, shotgun 1.35, subgun 0.40, sniper 1.60 (x0.35 when scoped),
  assault 0.55, grenade 0, akimbo 0.40 (roll alternates left/right). Yaw is a
  random ±0.18 and roll ±0.40 of the pitch kick. Capped at 2.0 deg pitch, 1.0
  deg yaw, 1.6 deg roll so fast auto fire cannot stack up. `_apply_shot_kick()`
  is called from `_fire_gun()`.
- **Hit flinch.** `take_damage()` adds a camera jolt scaled by the damage
  (0.3..1.0, full at 35): up to 1.0 deg pitch, ±0.7 deg yaw, ±0.9 deg roll.
- **Landing dip.** When AC reports a landing (`motion.just_landed_ms > 200`, the
  same event as the landing sound), `_apply_landing()` starts a critically
  damped spring (`LAND_SPRING_HZ` 2.6 Hz): the camera drops up to 0.42 AC units
  for a 750 ms+ fall (30 % for a short hop at the 200 ms threshold) and returns
  to the eye height in about 0.4 s. `_update_view_feel()` solves the spring
  exactly for each frame, so the result does not depend on frame rate.
- **Viewmodel dip.** The gun moves down a little with the landing dip
  (`VM_LAND_SHIFT` 0.12 of the camera dip).
- **Wiring.** `_apply_view()` writes the kick into `head.rotation` and the dip
  into `head.position.y`; `_process()` calls `_update_view_feel(delta)`. The
  death camera ignores both, and `spawn_at()` resets all new state.

## 2. Checks

- `tools/test_dev_map.gd` section N (5 new checks):
  - `dev_aim_camera_kick_moves_view_not_aim` PASS — a 0.6 / 0.2 / -0.3 deg kick
    moves `head.rotation` by exactly that, `aim_dir_ac()` changes by 0.00000,
    the kick after one 16 ms frame is 0.449 (fade), and after 1.3 s all three
    kick values are exactly 0 and the view is back on the aim angles.
  - `dev_aim_gunshot_adds_camera_kick` PASS — assault `_fire_gun()` gives pitch
    0.550, yaw 0.046, roll -0.073 (inside the jitter bounds), aim unchanged.
  - `dev_aim_hit_flinches_camera` PASS — 20 damage gives a 0.571 deg flinch,
    health 80, aim unchanged.
  - `dev_aim_landing_dip_springs_back` PASS — 250 ms fall peak 0.126 units,
    900 ms fall peak 0.420, `head.position.y` drops 0.420 while applied, the
    spring settles exactly to 0 and the eye height returns.
  - `dev_aim_real_landing_dips_camera` PASS — a real 3-unit drop makes the
    simulation land the player and the camera dips 0.126 units.
  - Dev suite: **66 PASS, 0 FAIL, `DEV SUMMARY fails=0`**, exit 0.
- `tools/test_play.gd` (1 new check):
  - `p11_camera_kick_flinch_and_landing_dip` PASS — live player: kick view
    offset 0.0105 rad pitch / -0.0052 rad roll, aim 0.00000, fades to 0.449
    after 16 ms and back to 0; real assault shot kicks 0.550; 20 damage flinch
    0.571; landing peak/drop 0.420 and returns to the eye height.
  - Play suite: **141 PASS, 0 FAIL, `TEST SUMMARY fails=0`**, exit 0 (all
    earlier mouse-look, crosshair, recoil, crouch and death-cam checks pass).
- Windowed frame check (1280x720 SubViewport, `dev_test_map`, temporary driver
  removed after use; snaps in `/tmp/feelv_*.png`). Phase correlation of the
  world area, crosshair and gun excluded:
  - rest frames: 0 px.
  - assault shot kick 0.55 deg: world moves 6.1 px down (top area) and 6.9 px
    (left); crosshair and gun stay fixed.
  - 1.0 deg reference kick: 11.0 px and 11.7 px down.
  - hit flinch (1.0 deg pitch + 0.5 deg yaw + 0.8 deg roll reference): 3.9-4.7
    px sideways and 5.7-8.0 px vertically. A 20-damage hit is 0.571 of that;
    35+ damage is the full value.
  - landing dip at peak (0.42 units): floor near the player moves about 20 px.

Reading: the 0.55 deg assault kick is about a 6 px punch at 720p. It is clearly
seen in motion with the crosshair pulse and gun kick back, and it is small
enough that the crosshair stays on target because the aim ray does not move.

## 3. Tuning knobs

- Shot kick: `Player.CAM_KICK_PITCH` (per gun, degrees),
  `CAM_KICK_SCOPED_SCALE`, `CAM_KICK_YAW_FRAC`, `CAM_KICK_ROLL_FRAC`,
  `CAM_KICK_PITCH_MAX`, `CAM_KICK_YAW_MAX`, `CAM_KICK_ROLL_MAX`,
  `CAM_KICK_TAU`.
- Hit flinch: `Player.CAM_HIT_KICK_PITCH`, `CAM_HIT_KICK_YAW`,
  `CAM_HIT_KICK_ROLL` (35 damage or more gives the full value).
- Landing: `Player.LAND_SPRING_HZ`, `LAND_DIP_MAX`, `LAND_DIP_FULL_FALL`,
  `LAND_DIP_MIN_SCALE`, `VM_LAND_SHIFT`.
- Set a value to 0 to turn that effect off.

## 4. Not done / limits

- No human playtest; the numbers are a feel choice, not an AC value.
- Bots do not flinch; only the local player camera does.
- No walking camera bob, no FOV kick, no new sounds, no gameplay rule changes.
- Backup before this change: `../backup_pre_combat_feel_2026-12-24`.
