# Light Gore Report (dark red blood splat on hit)

## Goal

Light gore when a character gets shot: a small dark red blood splat at the hit point.

## What changed

- New `scripts/blood_fx.gd` (`BloodFX`, Node3D, group `blood_fx`, node name `BloodSplat`):
  - 2-4 soft dark red splat patches (billboard quads with a procedural splat texture: a
    round blob with radial fingers and two small holes) that grow and fade in 0.32-0.50 s.
  - 5-10 small dark red droplets (spheres) that fly out, fall with gravity and vanish in
    0.28-0.55 s.
  - Dark red colours: splat (0.22-0.45, 0.015-0.03, 0.015-0.025), droplets (0.36, 0.02, 0.02).
  - Blood sprays back toward the shooter and out to the sides, so the splat stays in view
    instead of hiding inside the body.
  - Simulated in `_step(dt)`; frees itself when done. It never changes gameplay state.
- `scripts/game.gd`: `_apply_hit_impact(gun_id, shooter, target, zone, point_ac, dir_ac)`
  now calls `BloodFX.spawn(world_root, hit point in Godot space, shot direction, amount)`.
  - Amount: normal hit 1.0 (2 splats, 5 drops), head hit 1.2, sniper/shotgun 1.45 (4 splats,
    10 drops), knife 0.85.
  - The bullet/knife path passes the shot direction; the shotgun path passes the aim
    direction.
  - Damage, aim and hit math are unchanged.
- No new asset files: the splat texture is procedural.

## Tests

- `tools/test_dev_map.gd` section S (+2):
  - `dev_blood_splat_light_gore`: the splat is in group `blood_fx`, 2-4 patches and 5-10
    drops, dark red colours, patches grow, drops move, the effect finishes and frees itself,
    and a heavy hit spawns more.
  - `dev_gunshot_hit_splats_blood`: a real `resolve_gun_shot` hit on a bot damages it
    (100 -> 78) and adds one `BloodFX` node at the hit point.
  - Dev suite: **85 PASS, 0 FAIL, `DEV SUMMARY fails=0`**, exit 0.
- `tools/test_play.gd`: **149 PASS, 0 FAIL, `TEST SUMMARY fails=0`**, exit 0 (hit-path
  regression check).
- Windowed Forward+ check (960x540, `dev_test_map`, temporary `tools/tmp_gore_visual`
  driver, removed after use): frames before the shot, right after, +0.10 s and +0.8 s showed
  the dark red splat at the shoulder with droplets over the vest, then it faded away. No
  script or shader errors in the log.

## Not done

- Human playtest; the splat in real play was only checked on still frames.
