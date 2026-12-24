# Bot Human-Like Update Report — `scripts/bot.gd`

Date: 2026-12-23
Project: `new-game-project` (Godot AssaultCube recreation)

Goal: make the bots act less like a machine and more like a human player, while
keeping the AC skill table from the previous update (`docs/BOT_SKILL_REPORT.md`).

> Note: all checks below are headless / scripted. No human played the game during
> this update.

## 1. Web research (what was looked at)

| Source | Idea used here |
| --- | --- |
| LihFolk Vault — "AI Difficulty Tuning - Reaction Time, Aim Error and Fair Misses" (https://github.com/lihfolk-cy/v2-vault/blob/main/LihFolk%20Vault%20V2/09%20Gameplay%20Systems/AI%20Difficulty%20Tuning%20-%20Reaction%20Time%2C%20Aim%20Error%20and%20Fair%20Misses.md) | Human reaction is ~0.2-0.3 s, never below ~0.15 s. Aim at where the target **was** `lag` seconds ago (position history), so strafing works as a defence. Aim error starts large (6-10 deg), shrinks exponentially (half-life 0.6-1.5 s) to a small floor, and jumps up on disturbances. |
| ValTrainer — `coach_spec.md` aim metrics (https://github.com/idoraz1/ValTrainer/blob/main/ValTrainerGodot/docs/coach_spec.md) | Tracking lag by rank: about 115 ms (top) to 230 ms (lowest); reaction about 160-260 ms; crosshair jitter; reacquire time after a strafe reversal. Used to pick lag and error numbers per skill. |
| Schrum et al., "Humanlike Combat Behavior via Multiobjective Neuroevolution" (https://www.cs.utexas.edu/~ai-lab/pubs/schrum.believablebots12.pdf) | Superhuman accuracy is the clearest "bot" sign. Aim noise should grow with distance and target speed. Jumping in place looks very bot-like. |
| GameDev.net — "Close Quarters Development: Realistic Combat AI Part I" (https://gamedev.net/blogs/entry/2267533-close-quarters-development-realistic-combat-ai-part-i) | Human visual reaction to stimuli is about 250 ms; add a real delay before the first shot after sighting. |
| Durst et al., "Learning to Move Like Professional Counter-Strike Players" (https://d1qx31qr3h6wln.cloudfront.net/publications/v43i8_cgf15173.pdf) | Smooth aim trajectory; movement commands change about every 125 ms; fire frequency depends on distance — shorter, more controllable bursts at farther targets. |
| GameBot.ai — "How to Reduce Robotic Bot Behaviour" and "Key Considerations For Building FPS And Shooter Game AI Bots" (https://gamebot.ai/blog/reduce-robotic-behavior-ai-game-bots, https://gamebot.ai/blog/fps-shooter-game-ai-bots) | Adjustable aim drift, controlled variation in timing and movement, retreat under heavy damage, plausible mistakes, limited perception. |
| IEEE CoG 2019 — "Two Human-Like Imitation-Learning Bots with Probabilistic Behaviors" (https://ieee-cog.org/2019/papers/paper_26.pdf) | Bots should react visibly when hit from behind (already done in an earlier phase), move unpredictably, not pause at odd times, aim with some leading but not perfectly. |
| DeepWiki — AssaultCube Bot AI System (https://deepwiki.com/assaultcube/AC/7-bot-ai-system) | Reference for AC's own bot components (FOV, waypoints, skill, combat nav). |

## 2. What changed in `scripts/bot.gd`

### Skill table (5 rows: best / good / medium / worse / bad)

The AC `bot_skill.cfg` values stay unchanged. Each row got new human-like keys:

| Skill | track_lag_ms | aim_init_deg | aim_floor_deg | aim_half_ms | burst_min..max (near) | strafe run (ms) |
| --- | --- | --- | --- | --- | --- | --- |
| best | 110 | 2.2 | 0.45 | 300 | 4..8 | 190..520 |
| good | 140 | 4.0 | 0.9 | 420 | 3..7 | 180..560 |
| medium | 175 | 6.0 | 1.6 | 560 | 3..6 | 200..620 |
| worse | 215 | 9.0 | 2.6 | 720 | 2..5 | 230..680 |
| bad | 260 | 12.5 | 4.0 | 950 | 2..4 | 260..740 |

### Aim

- **Tracking lag** (`_lagged_target_pos`, `_track_hist`, `_record_track`): the bot aims
  at the enemy position from `track_lag_ms` ago, interpolated from a 600 ms position
  history. Strafing is now a real defence. After AC partial leading (`predict`) is added
  on top for best/good.
- **Converging aim error** (`_reset_aim_error`, `_update_aim_error`): starts at
  `aim_init_deg` on target acquire, shrinks exponentially (half-life `aim_half_ms`) to
  `aim_floor_deg`. Disturbances push it up again: target strafe reversal (+ error, 35%
  chance to flip error sign), target jump/landing (pitch error), taking a hit (flinch).
- **Hand sway**: a slow sine drift on yaw and pitch so the crosshair is never frozen.
- **No more per-tick aim jitter**: `_aim_to_ideal()` keeps the AC skill turn speed
  (fast when far from target, slow near it) but drops the random per-tick offset; all
  error comes from the converging model above. The AC `noise_x/y/z` values stay in the
  table for reference but are no longer applied per tick.

### Shooting

- **Burst fire** (`_update_burst`, `_choose_burst_len`, `_choose_burst_pause`): a
  visible target is engaged in bursts of `burst_min..burst_max` rounds (120 ms apart)
  with a pause between bursts (150-340 ms near, 240-520 ms far; 18% chance of an extra
  300-600 ms re-aim pause; multiplied by 1 + 0.12 * skill). Bursts get shorter with
  distance: near = full range, 14-30 cubes = about half, over 30 cubes = 1..burst_min.
  Reaction delay (`_shoot_ready_ms` from skill attack delay) is unchanged.
- A burst stops at once when the target is lost or hidden. The test/dev hook
  (`_burst_left = 1` before a shot) still fires one shot at once.

### Movement

- **Strafe runs** (`_combat_strafe_target`): one direction is held for a random
  0.18-0.74 s run (skill-based), then a short 100-230 ms pause with 32% chance, and a
  direction flip with 42% chance when both sides are open. The waist-height 3-cube
  wall probes stay, so a run never goes into a wall.
- **Counter-strafe**: best/good/medium bots reduce strafe to 30% while firing a burst
  at more than 12 cubes.
- **Combat jumps**: best/good/medium bots sometimes jump while strafing in a fight
  (rate 0.55 / 0.32 / 0.18 per second, cooldown 1.4-3.6 s). Never in place, never for
  worse/bad.
- **Retreat when badly hurt**: at health <= 32 with the enemy more than 7 cubes away,
  the bot paths to the nearest needed health item while still aiming and firing.
- **Backpedal while reloading**: the bot backs away if the way back is clear.

## 3. Checks run (Godot 4.8, headless)

| Command | Result |
| --- | --- |
| `godot --headless --path . res://tools/test_dev_map.tscn` | **59 PASS, 0 FAIL, `DEV SUMMARY fails=0`**, exit 0 |
| `godot --headless --path . res://tools/test_play.tscn` | `TEST SUMMARY fails=0`, exit 0 |

New checks (section L of `tools/test_dev_map.gd`):

- `dev_bot_aim_error_converges` — error 4.14 deg settles to the 0.90 deg floor
- `dev_bot_aim_error_jumps_on_strafe_reverse` — 0.90 -> 2.29 deg after a strafe reversal
- `dev_bot_tracks_lagged_position` — aim x = 6.00 where the target was 140 ms ago
- `dev_bot_fires_in_bursts_with_pauses` — 18 shots: gaps of 24 ticks (120 ms) inside
  bursts and 41-141 ticks (205-705 ms) between bursts
- `dev_bot_strafe_runs_pause_and_change` — 5 direction flips and 161 pause ticks in 4.5 s

Bot match probe (`tools/bot_probe.tscn`, dev_test_map, 4 bots, 60 s, headless):

- seed 1: 18 frags total (7 CLA / 11 RVSF), bots fired 89-115 shots each, 4-7 jumps,
  2-5 item pickups, 0 stuck seconds. Player died 2 times.
- seed 7: 15 frags total (5 / 10), 95-128 shots each, 5-7 jumps, 0 stuck seconds.
  Player died 4 times.

Exit-time `PagedAllocator` / RID leak warnings are the same as before this change and
are not script errors. No parse errors.

## 4. Not done / limits

- No human playtest was done; only headless checks and headless bot matches.
- No cover/peeking system yet: bots do not pick cover spots, peek out of cover, or
  flank. Retreat only goes to a health/ammo item when badly hurt.
- Still assault rifle only: no weapon choice, no bot grenades, knife or crouch.
- No reacting to enemy reload, no teammate awareness, no voice/long-term pattern.
- `search_items_in_combat` and the old `noise_x/y/z` aim values are kept in the table
  but not used for combat item search or per-tick noise.
- Backup: the last full pre-edit backup is
  `/home/mohd/Work/mohdk rea games/mohdk assaultcube/assault cube game/backup_pre_bot_skill_2026-12-23`
  (made before Phase 8, the skill table). There is no separate backup for this phase;
  restoring that folder reverts both Phase 8 and this phase.
