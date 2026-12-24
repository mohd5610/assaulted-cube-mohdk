# Bot Skill Update Report — AC `bot_skill.cfg` table + menu difficulty

Date: 2026-12-23
Project: `new-game-project` (Godot AssaultCube recreation)

This update makes the Godot bots read the five AssaultCube skill levels from
`bot_skill.cfg`. The menu difficulty choice (Easy / Normal / Hard) now selects one
of those levels. Before this, `scripts/bot.gd` had the "Good" level hard-coded as
`SKILL_*` constants.

> Note: All checks below are headless / scripted. No human played the game during
> this update.

## 1. Source used

- Source zip: `/mnt/storage/AC-master.zip` (sha256 `6b787475325ff7eb690dd82b7f5281bc9cfdde7f0d2618039b841721810279a7`, AC_VERSION 1302).
  `/mnt/storage/AC-master (1).zip` is the same file (same sha256).
- Extracted to random folder: `/home/mohd/Work/ac-extract-j2yBcz/AC-master` (2284 files, 77 MB).
- Check: `diff -rq` against the vault copy `mohdk rea games/mohdk assaultcube/source/AC-master` returned no difference.
  No source file in the vault needed an update.
- Files read for this change:
  - `AC-master/bot/bot_skill.cfg` — the 5 skill blocks `[SKILL1]` .. `[SKILL5]`
  - `AC-master/source/src/bot/botmanager.cpp` — `CreateSkillData()` parser (keys), `ChangeBotSkill()`
  - `AC-master/source/src/bot/bot_ai.cpp` — `GetEnemyPos()` noise per skill, `DetectEnemy()` FOV / always-detect, search and attack delays, `DoCombatNav()` `m_sSkillNr > 2` hold when yaw error > 90, `HearSound()`
  - `AC-master/source/src/bot/bot.cpp` — `AimToIdeal()` aim speed / aim offset

## 2. Backup

Full backup made before edits:

```
/home/mohd/Work/mohdk rea games/mohdk assaultcube/assault cube game/backup_pre_bot_skill_2026-12-23
```

`rsync -a --exclude=.godot new-game-project/ backup/`, 2950 files, 340 MB, diff clean.

## 3. What changed

### `scripts/bot.gd`

- Removed the hard-coded `SKILL_*` constants. Added:
  - `SKILL_NAMES := ["best", "good", "medium", "worse", "bad"]` (AC index 0..4)
  - `SKILL_DATA` — 5 dictionaries with the `bot_skill.cfg` values:
    aim x/y speed ranges, aim x/y offset ranges, min/max attack delay (ms),
    min/max search delay (ms), always-detect radius, predict, circle strafe,
    search items in combat, hear volume, FOV, and enemy position noise x/y/z.
  - `_skill_nr`, `_skill`, `set_skill(nr)` (clamps 0..4, also sets the circle-strafe
    weight), `skill_name()`.
- `setup()` now calls `set_skill(Settings.bot_skill_index())`, so each spawned bot
  gets the skill for the chosen menu difficulty.
- Replaced every `SKILL_*` use with the active `_skill` row:
  - FOV cone check, always-detect radius
  - search delay, attack delay (and the 0.6x attack delay on `on_damaged`)
  - `_get_enemy_pos()`: predict flag, predict divisor by skill (`_skill_nr + 1`),
    and noise ranges (0 for best; ±3/±3/±6 good; ±8/±8/±12 medium; ±15/±15/±25 worse; ±20/±20/±35 bad)
  - `_aim_to_ideal()`: aim speed and aim offset ranges from `_skill`
  - `hear_gunshot()`: hearing range = `HEAR_RANGE * hear_volume / 60.0`
    (Good = 60 stays at the old 26 cubes; best 32.5, medium 17.3, worse 13.0, bad 6.5)
  - `_combat_tick()`: worse/bad skills (`_skill_nr > 2`) stop moving when the
    enemy is more than 90° off their view (AC `bot_ai.cpp` DoCombatNav).

### `scripts/settings.gd`

- New `bot_skill_index()`: Easy -> 3 (worse), Normal -> 1 (good, AC default),
  Hard -> 0 (best).

### `tools/test_dev_map.gd`

- New section K, 5 checks:
  - `dev_bot_skill_table_matches_bot_skill_cfg` — all 5 rows equal the cfg values
  - `dev_difficulty_maps_to_ac_skill` — 0->3, 1->1, 2->0
  - `dev_bot_setup_uses_difficulty_skill` — fresh bot on Hard gets skill 0 / FOV 200; on Easy skill 3 / FOV 120
  - `dev_bot_skill_changes_fov_and_always_detect` — target 11 cubes north of a bot facing east: unseen at Good (FOV 160, detect 10), seen at Best (FOV 200, detect 12), unseen at Bad (detect 4)
  - `dev_bot_skill_changes_aim_speed` — 90° yaw error in 50 ms: Best step 27.06°, Bad step 7.79°

## 4. Checks run (Godot 4.8, headless)

| Command | Result |
| --- | --- |
| `godot --headless --path . res://tools/test_dev_map.tscn` | **54 PASS, 0 FAIL, `DEV SUMMARY fails=0`**, exit 0 |
| `godot --headless --path . res://tools/test_play.tscn` | `TEST SUMMARY fails=0`, exit 0 |

Exit-time `PagedAllocator` / RID leak warnings are the same as before this change
and are not script errors. No parse errors.

## 5. Not done / limits

- `min_general_delay` / `max_general_delay` in `bot_skill.cfg` are not parsed by
  AC `botmanager.cpp`, so they are not used here either.
- `search_items_in_combat` and `hear_volume` are stored in the table and the
  hear range is applied, but bots still do not pick items in combat (no AC combat
  item search path yet).
- Still simplified vs AC: assault rifle only, no AC waypoint navigation, no bot
  grenades/knife/crouch, no reaction-delay defaults, no skill change command in
  the HUD (`botskill` equivalent).
- No human playtest was done; only headless checks.

## 6. Restore

```sh
cd "/home/mohd/Work/mohdk rea games/mohdk assaultcube/assault cube game"
rsync -a --delete --exclude=.godot backup_pre_bot_skill_2026-12-23/ new-game-project/
```
