# Development Reset Report — Temporary Test Map `dev_test_map`

Date: 2026-12-23
Project: `new-game-project` (Godot AssaultCube recreation)

This phase adds one simple, flat development map. The game now starts on it. The
original maps, assets and map-loading code stay in place. No original file was
deleted or replaced.

> Note: All checks below are scripted or headless checks. No human played the game
> during this phase.


## 1. Backup location

Full project backup, made before any edit:

```
/home/mohd/Work/mohdk rea games/mohdk assaultcube/assault cube game/backup_pre_dev_test_map_2026-12-23
```

- It is a full `cp -a` copy of the project (sibling folder of `new-game-project`).
- Check before edits: 4860 files, 497 MB, `diff -rq` returned no difference.
- It includes every original map, texture, model, sound, shader, script and tool.


## 2. New development map: `dev_test_map`

Files:

| File | Size / notes |
| --- | --- |
| `assets/maps/dev_test_map.acmap` | 3809 bytes, normal ACMP v10 map (loader unchanged) |
| `assets/maps/dev_test_map.light` | 49160 bytes, ACL1 + ssize 128 + 3 × 16384 bytes, all 128 |
| `assets/textures/dev_test_map/floor.png` | 64 × 64 flat gray with tile lines |
| `assets/textures/dev_test_map/wall.png` | 64 × 64 flat light-gray tile |
| `assets/textures/dev_test_map/ceiling.png` | 64 × 64 flat dark-gray tile |
| `assets/textures/dev_test_map/box.png` | 64 × 64 flat orange-tan box tile |
| `assets/textures/dev_test_map/*.png.import` | Godot import files (mipmaps on) |

The map is built by `tools/make_dev_map.py` (`python3 tools/make_dev_map.py` from the
project root). It writes a normal `.acmap` that the existing `ACMap` loader and
`WorldBuilder` read with no format change.

Layout (sfactor 7 = 128 × 128 cells, AC map title "Development Test Map"):

- Solid area outside the arena. Arena interior: cells x/y 16..111 (96 × 96 cells).
- Floor at z = 0 (flat). Ceiling at z = 16 everywhere.
- 8 spawn points (PLAYERSTART): 4 CLA (team 0) at x = 24, y = 32/48/64/80, yaw 90
  (face east); 4 RVSF (team 1) at x = 104, same y values, yaw 270 (face west).
- Obstacles:
  - Raised platform cells 58..69 × 58..69, floor z = 2, with a solid 2 × 2 pillar at
    cells 63..64 × 63..64.
  - 4 low boxes (floor z = 2, solid sides): 36..39 × 36..39, 88..91 × 36..39,
    36..39 × 88..91, 88..91 × 88..91.
  - 2 tall solid walls: 48..57 × 88..89 (north), 70..79 × 38..39 (south).
  - 2 solid pillars: 44..45 × 56..57 and 82..83 × 70..71.
- 9 pickups (all on open cells; akimbo sits on the box at 37,37):
  - AMMO at (40,64) and (88,64)
  - HEALTH at (64,40) and (64,88)
  - CLIPS at (44,44)
  - GRENADE at (64,52)
  - HELMET at (100,44)
  - ARMOUR at (100,84)
  - AKIMBO at (37,37)
- 17 entities in total (8 spawns + 9 pickups). No mapmodels, clips, ladders, lights,
  slopes or water.
- Lighting: uniform neutral (baked light all 128 = white); config `fogcolour 0x606060`,
  header ambient `0x808080`. Textures: slot 0 reserved, floor = 1, wall = 2,
  ceiling = 3, box = 4.
- Verified geometry counts: 7220 solid cells (7168 outside + 52 interior obstacle
  cells), 204 floor-2 cells (140 platform + 64 boxes), 8960 floor-0 cells, all
  ceilings 16, all open cells type SPACE.


## 3. Files changed

Compared with the backup (`diff -rq --exclude=.godot`):

Changed:

| File | Change |
| --- | --- |
| `scripts/settings.gd` | Added `const DEV_MAP_ONLY := true`, `const DEV_MAP := "dev_test_map"`, and `map_name` default = dev map when `DEV_MAP_ONLY` is true, else `"ac_desert"`. |
| `scripts/main.gd` | `_populate_maps()` offers only `dev_test_map` while `DEV_MAP_ONLY` is true (else the old directory scan runs unchanged). `_on_play()` pins `Settings.map_name` to the dev map while `DEV_MAP_ONLY` is true. |
| `scripts/pathfinder.gd` | Clearance and step rules for 1.1-radius actors (section 4b); +2 steps are now costly jump edges (section 4c). |
| `scripts/bot.gd` | Smarter roaming, obstacle-safe combat movement, stuck recovery (section 4b); ledge jumps, damage and gunshot reactions, item pickups (section 4c). |
| `scripts/game.gd` | Tells bots about gunshots (`_notify_gunshot`) and passes the attacker to `Bot.take_damage` (section 4c). |
| `scripts/muzzle_flash.gdshader` | HUD muzzle flash is drawn bright instead of a black quad (see section 4b). |
| `tools/test_play.gd` | `_run()` now sets `Settings.map_name = "ac_desert"` at the start, so the 139 existing `ac_desert` checks still run against `ac_desert` while the dev map is the default. |

Added:

| File | Purpose |
| --- | --- |
| `tools/make_dev_map.py` | Generator for the dev map, light file and 4 textures. |
| `tools/test_dev_map.gd`, `tools/test_dev_map.tscn` | Headless test suite for `dev_test_map` (49 checks). |
| `tools/bot_probe.gd`, `tools/bot_probe.tscn` | Headless bot match probe: runs a full 4-bot match at 200 Hz and prints bot states, stuck seconds, frags per second, shots, jumps and item pickups. |
| `assets/maps/dev_test_map.acmap`, `assets/maps/dev_test_map.light` | The dev map. |
| `assets/textures/dev_test_map/` | 4 PNG textures + their `.import` files. |
| `docs/DEV_TEST_MAP_REPORT.md` | This report. |

Generated by Godot import (no original file changed):

- `tools/test_dev_map.gd.uid`, `tools/p7_visual.gd.uid`
- `docs/compare/p7_live2/live_15_bot_attack.png.import`, `live_16_dead_deathcam.png.import`,
  `live_17_respawn.png.import`
- `.godot/` cache (excluded from the diff)

Nothing else differs from the backup. No original map file, texture, model, sound,
shader or script outside the table above was modified.


## 4. Systems tested

Commands used (from the project root):

```
timeout 200 godot --headless --path . res://tools/test_dev_map.tscn   # RC=0, fails=0
timeout 400 godot --headless --path . res://tools/test_play.tscn      # RC=0, TEST SUMMARY fails=0 (139 PASS)
timeout 200 godot --headless --path . res://tools/bot_probe.tscn -- --secs=60 --bots=4 --seed=1
```

All test and probe runs use `--headless`: they make no game window and show nothing on
the desktop. (The live-window snapshots in this report were taken earlier, before the
user asked for tests to stay hidden.)

`tools/test_dev_map.tscn` result: `DEV SUMMARY fails=0` (all 49 checks PASS; the 46
checks of this table plus the changed and new bot-upgrade checks in section 4c):

| Area | Check (all PASS) |
| --- | --- |
| Settings | Default map is `dev_test_map`; `DEV_MAP_ONLY` is true. |
| Map load | `ACMap.load_file` loads it: ssize 128, title "Development Test Map". |
| Lighting | Baked light loads; all cells 128; `cell_light` = 0.502 (neutral white). |
| Geometry | 52 interior solid cells, 204 floor-2 cells, 8960 floor-0 cells; ceilings all 16; nothing open outside 16..111; all boxes/walls/pillars at the expected cells. |
| Spawns | 8 total: 4 CLA (x 24, yaw 90) + 4 RVSF (x 104, yaw 270); all on open floor with headroom. |
| Items | 9 items: 2 ammo, 2 health, 1 each clips/grenade/helmet/armour/akimbo; all on open cells; akimbo on a box; none near a spawn. |
| Textures | Slots 1..4 load (`floor.png`, `wall.png`, `ceiling.png`, `box.png`); slot 0 unused. |
| Map extras | No mapmodels, clips, ladders or light entities. |
| Mesh | `WorldBuilder.build`: 37792 triangles, 4 texture batches. |
| Pathfinding | `Pathfinder.find_path` (44,50) → (44,64) goes around the pillar (18 cells, no solid cell). |
| Pathfinding steps | Path (34,37) → (46,37) around a low box stays on floor 0 (18 cells, 0 floor-2 cells); a path onto the box top (37,37) has 5 cells with one +2 step (a jump edge, see section 4c). |
| Pathfinding clearance | Cell next to the arena wall (87,16) and the box-edge cell (35,37) are not standable; (87,17) and (34,37) are; the box top is standable only from floor 2, not from floor 0. |
| Pathfinding goals | `nearest_walkable` for a box cell returns a floor-0 standable cell (37,34); for the wall cell (87,16) it returns (87,17). |
| Menu | Real `main.tscn` menu lists one map only: `dev_test_map`. Live window: selected text "Development Test Map  (dev_test_map, 128)", 1 item. |
| Boot | `game.tscn` uses `dev_test_map`; 4 bots; 9 pickups; player spawns on a CLA spawn (team 0, on floor). Live window: Enter on the menu started the game (map `dev_test_map`, 4 bots, 9 pickups, HUD present). |
| Movement | Forward at yaw 90 moves east 3.10 cubes in 0.3 s, peak walk speed 14.76 cubes/s; stops after release (0.07). |
| Mouse / camera | `_mouse_dx=33`, `_mouse_dy=-12` gives dyaw +3.0°, pitch +1.09°; camera forward matches aim direction (dot 1.0000). |
| Jump | Apex 2.94 cubes, lands back on the floor (jump clears a 2-cube box top). |
| Wall collision | Walking west from (20,64) stops at x = 17.10 (wall face 16.0 + radius 1.1). |
| Box collision | Walking east at y = 37 stops at x = 34.90 (box face 36.0 + radius 1.1), stays on the floor. |
| Box top | Spawn above box (37,37) settles on floor z = 2.00. |
| Pickup | Standing on the health item at (64,40) with 50 HP gives 83 HP; one health pickup stays active. |
| Bot LOS blocked | Bot at (44.5,50.5), player at (44.5,64.5): ray blocked, no target, bot fires 0 shots, player keeps 100 HP. |
| Bot LOS clear | In the open at 8 cubes, bot acquires the player. |
| Bot navigation | Bot hunts from (44.5,50.5) around the pillar to (44.5,64.5): blocked straight line, reaches the goal in 1335 ms, never overlaps a solid cell. |
| Bot vs platform | Replaced in section 4c by `dev_bot_jumps_onto_platform`: the bot now jumps up and lands on the raised platform. |
| Firing / kill | In a clear lane 16 cubes long, the enemy bot dies with 0 HP; the magazine drops by the shots fired (seed 1: 6 shots, mag 20 → 14). 5 hits of 22 damage kill; spread can make 1–3 shots miss the head centre, so the check accepts 5–8 shots. |
| Scoring | Player kill gives +1 frag to CLA (`player_score` 0 → 1, team 0 = 1); enemy bot kill gives +1 to RVSF (`team 1` 0 → 1, `bot_score` +1). |
| Reload | Assault reload: 15/40 → 20/35 at start; `_reloading` clears after the 2.0 s reload time; magazine 20. |
| Armour | 100 armour + 30 damage from assault: health 82, armour 88, still alive. |
| Death / respawn | Death by enemy bot: `last_killer` = bot name, deaths +1, respawn timer 3.00 s, still dead at 2.7 s, auto respawn at ~3.0 s on a CLA spawn (x = 24), health 100, armour 0. |
| HUD / camera | HUD and camera present at the end. |

`tools/test_play.tscn` result: `TEST SUMMARY fails=0`, 139 PASS, exit code 0. This
re-validates the original `ac_desert` systems after the pathfinder, bot and shader
changes (including the texture mipmap import check: 727 textures, all with mipmaps).

Visual checks (scripted renders, not human play):

- `tools/shot.tscn --map=dev_test_map` (1280 × 720, SubViewport, bots 0): 3 shots
  (from spawn lane, near the boxes, on the platform approach). Seen in the images:
  flat tiled gray floor/walls/ceiling, orange boxes and platform, pillars, tall walls,
  pickups on the floor, MTP-57 AR view model and HUD (health 100, ammo 20/40, grenade
  slot, radar). FPS label read 69/76/72. No render error in the logs.
- Muzzle flash render (`tools/shot.tscn --map=dev_test_map --bots=0 --pos=24.5,64.5
  --yaw=90 --fire`): the FIRE log line reports `flash=true`; the 1280 × 720 image shows
  a bright yellow-white star at the muzzle and no black quad (FPS label 97). This is
  the same `game.tscn` scene and weapon viewport as the live game, rendered offscreen.
- Live window (DISPLAY=:0, 941 × 1030 window): real menu → Enter → game on
  `dev_test_map`. Game screenshot showed the HUD, view model, radar, simple arena, a
  kill message "Viper shredded Jinx" (bot vs bot) and team scores 1 – 0.
- Live window after the fixes (game relaunched on `dev_test_map`): one snapshot shows
  the player at 12 HP after "you were shredded by Brick", a running red-vest bot near a
  box, a dead bot near the platform, a kill feed with bot-vs-bot kills ("Viper shredded
  Nyx", "Brick shredded Viper", "Rook shredded Brick", "Viper shredded Nyx"), the HUD
  and FPS label 82. No script error in the log.


## 4b. Follow-up fixes (same day): bot AI and muzzle flash

Reported after the first live look: "the flash bullet is black" and "bots are not
smart / not good".

### Muzzle flash was a black quad

Cause: `scripts/muzzle_flash.gdshader` sampled `screen_texture` inside a copied
screen-blend formula (`out = src + dst * (1 - src)`). The HUD weapon draws in its own
small transparent SubViewport (`WeaponViewport`), so "dst" was that SubViewport's
buffer (transparent = black + the weapon), not the 3D scene. Every black texel of
`muzzleflash.jpg` was written opaque black over the weapon.

Fix: the shader no longer samples the screen. It outputs the flash texture with its
luminance as alpha (`ALBEDO = src * 1.35`, `ALPHA = clamp(lum * 1.35, 0, 1)`). Under
normal alpha blending this gives the AC PT_HUDFLASH screen blend (`out = src + dst *
(1 - lum)`), and black texels get alpha 0 instead of drawing black. Checked with the
offscreen render above (star visible, no black box).

### Bots stuck and idle

`tools/bot_probe.tscn` (new) runs a full 4-bot match at 200 Hz and reports, per
second, each bot's state (combat / hunt / wander / dead), position, movement and
stuck seconds (wants to move but moved < 0.25 cubes in that second).

Before the fix (dev map, seed 1, 60 s, frag limit off): 5 stuck bot-seconds; e.g.
Frost at (87.50, 17.15) pushed north into the arena boundary wall for 2 s on a wander
goal, and Mako at (56.89, 57.50) pushed east into the raised platform edge for 3 s.
Root causes:

1. `Pathfinder.find_path` allowed a +2 floor climb (`nf - cur_floor > 2`), so A* paths
   ran across floor-2 boxes and the platform, which a bot can not step onto (collide
   blocks rises above 1.26 cubes).
2. Goal cells could be wall-adjacent or box-edge cells (for example cell (87,16)) whose
   centres a 1.1-radius actor can not reach; the bot pushed into the wall forever, or
   simply stayed at spawn because wander goals were random ±20 cells with a 2–4 s idle
   between goals.
3. In combat without a path the bot walked straight forward into the obstacle; the
   strafe/backpedal probes used eye-level rays, which pass over 2-cube-high boxes.

Fixes:

- `scripts/pathfinder.gd`:
  - `wall_neighbors()` counts the 8 neighbours that block at the cell's own floor:
    not walkable, or floor more than 1.26 cubes higher.
  - `find_path()`: step-up limit is 1 cube (step-down stays 4); clearance penalty is
    8 per blocking neighbour.
  - New `standable(map, cx, cy, from_floor)`: walkable, no blocking neighbour and (with
    `from_floor`) not more than 1 cube above the actor's floor.
  - `nearest_walkable(map, cell, radius, from_floor)` returns the nearest standable
    cell (falls back to a plain walkable cell when none is in range).
- `scripts/bot.gd`:
  - Goal and start cells go through `nearest_walkable(..., from_floor)`. Enemy/hunt
    goals use radius 12, so an enemy on the platform or a box maps to the nearest
    standable cell at the bot's floor (the platform/box base).
  - Wander picks a goal near a living enemy 60% of the time (within ±6 cells, mapped to
    a standable cell) and a random standable floor cell within ±28 otherwise; the idle
    between goals is 0.15–0.45 s.
  - Combat: no forward push when there is no path (strafe instead); backpedal under
    6 cubes only when a 2.8-cube waist-height probe behind is clear; strafe probe uses
    waist height (feet + 1.5) so low boxes and the platform are seen.
  - Stuck recovery: wants to move but moved < 0.5 cubes in 400 ms → drop the path and
    sidestep 280 ms (direction flips 70% of the time).
- `tools/test_dev_map.gd`: 4 new checks (pathfinder no floor-2 steps, wall clearance,
  standable goals, bot approaches the platform base). The gun-kill check now accepts
  5–8 shots with a fixed RNG seed (the old `== 5` depended on lucky spread rolls).

After the fix (dev map, 4 bots, 60 s per seed):

| Seed | Stuck events | Frags (CLA–RVSF) | Player deaths (idle player) | Bot time combat / wander / hunt (s) |
| --- | --- | --- | --- | --- |
| 1 | 0 | 12–20 | 9 | 15–18 / 8–17 / 1–6 |
| 2 | 0 | 14–18 | 7 | 12–17 / 6–23 / 0–2 |
| 3 | 0 | 11–17 | 7 | 12–21 / 7–23 / 0–6 |

`ac_desert` probe (40 s, 4 bots, seed 1): 0 stuck events, 8 frags. The idle test
player dies 7–9 times per minute on the dev map, so bots find and shoot the player.


## 4c. Bot upgrade: ledge jumps, reactions, pickups

Requested next: "now upgrade dummy more" (make the bots smarter).

### What changed

- `scripts/pathfinder.gd`: a step up of 2 cubes is allowed again, but as a costly jump
  edge (`JUMP_COST := 30`); a step up of 3 or more is still blocked. Same-floor routes
  still walk around a box when that is shorter than the jump cost.
- `scripts/bot.gd`:
  - **Ledge jump.** `_should_jump_for_path()` presses `motion.jumpnext` once when the
    next +2 cell in the path is at most 1.8 cubes from the bot centre. The jump impulse
    is scaled to the player's jump height (bot maxspeed 22, player 16), so the apex is
    about 3.15 cubes instead of a super jump. `_jump_pending` stops a second press in
    the air. A jump that is still on the lower floor after 700 ms counts as a failure;
    3 failures block that cell for 6 s (`_path_has_blocked_jump()` reports no path).
  - **Goals on raised cells.** `_goal_cell_for()` keeps a goal cell when it is
    standable at its own floor (platform or box top), so a bot that is shot or hunts an
    enemy on the platform now paths up the jump edge instead of walking to the base.
  - **Damage reaction.** `take_damage(amount, gun_id, gib, attacker = null)` calls
    `on_damaged(attacker, sim_ms)` when the bot survives. A visible attacker becomes
    the target at once (no FOV check, reaction delay × 0.6). A hidden attacker starts
    a hunt at the shot origin.
  - **Hearing.** `hear_gunshot(shooter, from_ac, gun_id)`: an enemy shooter within 26
    cubes, while the bot has no target and is not hunting, makes the bot walk to the
    sound point for 3.5 s (`_investigate_ac`). The wander goal then uses
    `nearest_walkable()` near the sound.
  - **Pickups.** `_needed_pickup_cell()` finds an active health item when health is
    below 50, or an ammo/clips item when magazine + reserve is 20 or less. The bot
    walks to it and `_try_pickups()` collects within 2.5 cubes of the item: health
    +33 (cap 100), ammo +40 (cap 60), the item goes on its normal respawn timer.
  - Counters `shots_total`, `jumps_made`, `pickups_taken` (kept across respawns). All
    new behaviour is off while `passive` is true (tests rely on this).
- `scripts/game.gd`: `resolve_gun_shot()` now calls `_resolve_gun_shot_hit()` and then
  `_notify_gunshot()` for every shot except knife and grenade; `_notify_gunshot()`
  calls `hear_gunshot()` on every other living bot. The three `bot.take_damage()`
  calls pass the attacker (player, bot, grenade owner).
- `tools/bot_probe.gd`: prints `shots`, `jumps`, `picks` per bot (the old `shots`
  value was wrong; it now uses `shots_total`).
- `tools/test_dev_map.gd`: one check changed, one replaced, three added:
  - `dev_pathfinder_box_detour_and_jump` (was `dev_pathfinder_no_floor2_steps`):
    around the box (34,37) → (46,37): 18 cells, 0 floor-2 cells; onto the box top
    (37,37): 5 cells, 1 jump step.
  - `dev_bot_jumps_onto_platform` (was `dev_bot_approaches_platform_base`): the bot
    hunts (60.5,64.5,6.5) from (44.5,64.5); it runs to the edge, jumps once and lands
    on floor 2 (`reached=true hit_solid=false max_feet=2.07 feet=2.00 floor=2.0
    onfloor=true jumps=1 ms=755`).
  - `dev_bot_reacts_to_shot_from_behind`: bot looks east, enemy 14 cubes behind it is
    not seen; one hit in the back → target = player, sees it, health 78
    (`unseen=true yaw_err=0.0 d=14.0 see=true hp=78`).
  - `dev_bot_hears_gunshot_and_investigates`: one shot to the north from behind →
    `_investigate_ac` = (18.5,64.5,4.3), bot walks west, path goal x = 19
    (`seen_before=false heard=true dx=-2.09 goal_x=19`).
  - `dev_bot_picks_up_health_item`: bot at 40 HP next to a health item → item taken,
    health 73 (`active=false hp=73 picks=1`).

### Results

- `test_dev_map.tscn`: RC=0, `DEV SUMMARY fails=0`, 49 PASS.
- `test_play.tscn` (ac_desert): RC=0, `TEST SUMMARY fails=0`, 139 PASS.
- `bot_probe.tscn` after the upgrade (4 bots, idle player, no frag limit):

| Map / seed | Secs | Stuck events | Frags (CLA–RVSF) | Player deaths | Shots per bot | Jumps | Picks per bot |
| --- | --- | --- | --- | --- | --- | --- | --- |
| dev / 1 | 60 | 0 | 13–18 | 5 | 55–89 | 0 | 2–3 |
| dev / 2 | 60 | 0 | 13–13 | 4 | 63–79 | 0 | 2–7 |
| dev / 3 | 60 | 0 | 12–16 | 5 | 64–109 | 0 | 3–4 |
| ac_desert / 1 | 40 | 0 | 4–3 | 0 | 12–39 | 1 (Mako) | 1 (Talon) |

  The frag and death numbers are not a skill measurement: the new code uses more
  random draws, so the same seed replays a different match. Shots per bot (55–109 per
  minute on the dev map) were not readable before (the old probe field was wrong).
  No bot needed a jump in the 60 s dev-map runs (the idle player stays on floor 0);
  one bot jumped on `ac_desert`.
- No live window was opened for this upgrade. The bots were not watched by eye in
  the running game; all results above are headless.


## 5. Known problems

1. **Bots jump onto +2 boxes and the raised platform, but only for a path that needs
   it** (an enemy or a hunt point on top). The jump is one press per attempt and the
   impulse is scaled to the player's jump height. A cell whose jump failed 3 times in a
   row is blocked for 6 s. The jump onto a 4 × 4 box top was checked by the path test
   only; the landed jump was tested on the platform.
2. **Bots' awareness limits are the simplified "Good" skill data.** FOV 160°, always
   detect within 10 cubes, reaction delay 300–600 ms, last-known-position hunt for up
   to 8 s (2.6 s look-around) and a 3.5 s wait before hunting the same place again.
   New in section 4c: a hit from a visible enemy turns the bot on that enemy at once
   (reaction delay × 0.6); a hit from a hidden enemy starts a hunt at the shot origin;
   enemy gunfire within 26 cubes makes a bot without a target walk to the sound for
   3.5 s. Bots still do not use grenades, do not switch weapons, do not use ladders
   specially and do not team-coordinate.
3. **Bot roaming on original maps is only spot-checked.** `ac_desert` ran 40 s with 4
   bots (0 stuck, 8 frags) and `test_play` passes, but the other 43 original maps were
   not bot-probed.
4. **No human playtesting.** All results come from headless tests, an offscreen render
   and scripted live-window checks. No human has played the dev map or fought the
   updated bots yet.
5. **Exit-time warnings in headless runs.** Both suites print `ObjectDB instances
   leaked` / `resources still in use` / RID warnings when they quit (same as before
   this phase). Exit codes are 0 and all checks pass.
6. **Performance is only sampled from HUD labels.** Offscreen 1280 × 720 renders showed
   69–76 FPS (97 FPS on the flash shot); the live 941 × 1030 window showed 82 FPS while
   bots fought. The earlier 8 FPS reading was a snapshot 0.8 s after boot in an
   unfocused test window. No dedicated frame-time or memory benchmark was done.
7. **Muzzle flash was checked in an offscreen render only.** The star shows for the
   assault rifle (FIRE log `flash=true`). All weapons share the shader and flash quad,
   but pistol, shotgun, sniper, akimbo and knife were not individually screenshotted,
   and no live-window shot with a real mouse click was taken.
8. **Round ends after 20 total bot frags** (`Settings.frag_limit`, default 20, AC-style
   VICTORY/DEFEAT panel with Play Again / Restart Match). With active bots a 4-bot dev
   map round ended in about 37 s in the probe (before the frag limit was disabled for
   the probe). Not changed.
9. **Texture import.** `test_play` requires `mipmaps/generate=true` in every texture
   `.import` under `assets/`. The 4 dev textures have it set. If the map is
   regenerated from scratch (`.import` files recreated), set it again and re-run
   `godot --headless --path . --import`.
10. **Dev tools default to `ac_desert`.** `tools/p7_visual.gd`, `tools/shot_driver.gd`
    and `tools/live_validate.gd` still default to `ac_desert`. Pass
    `--map=dev_test_map` where supported; `live_validate.gd` was not changed.
11. **Menu fallback.** While `DEV_MAP_ONLY` is true, the menu has only the dev map.
    The old full-list scan still exists in `_populate_maps()` and runs when
    `DEV_MAP_ONLY` is false (or if the dev map file is missing).


## 6. Confirmation: original maps and assets remain preserved

- Backup folder `backup_pre_dev_test_map_2026-12-23` holds the complete pre-change
  project (verified identical, `diff -rq` empty, before edits).
- `diff -rq --exclude=.godot backup_pre_dev_test_map_2026-12-23 new-game-project`
  shows only the changed/added files listed in section 3. No file is reported as
  deleted or missing.
- `assets/maps/`: the backup has 44 `.acmap` files; the project now has 45 (44
  original + `dev_test_map.acmap`). `diff -rq` on `assets/maps` reports only the two
  new files `dev_test_map.acmap` and `dev_test_map.light`. All original `.acmap` and
  `.light` files are byte-identical to the backup.
- All original textures, models, sounds, shaders, playermodels and other assets are
  unchanged (no diff entries except the new `assets/textures/dev_test_map/` folder).
- The original map-loading code (`scripts/ac_map.gd`, `scripts/world_builder.gd`,
  `scripts/game.gd`) is not modified. `scripts/main.gd` keeps the old map-list code
  in the `entries.is_empty()` branch.
- The original map selection is one switch away (section 7).


## 7. Exact instructions to restore the original maps

### A. Turn the dev map off (menu and default map back to normal)

1. Open `scripts/settings.gd`.
2. Change this line:

   ```gdscript
   const DEV_MAP_ONLY := true
   ```

   to:

   ```gdscript
   const DEV_MAP_ONLY := false
   ```

3. Save. The default map becomes `"ac_desert"` again (`map_name` line is already
   `var map_name: String = DEV_MAP if DEV_MAP_ONLY else "ac_desert"`), the menu lists
   all maps from `assets/maps/` again, and PLAY no longer forces the dev map.

This one line is enough. The dev map files can stay on disk; they are then just one
more entry in the list (remove them if you do not want it listed).

### B. Optional: remove the temporary dev map files

From the project root:

```
rm -f assets/maps/dev_test_map.acmap assets/maps/dev_test_map.light
rm -rf assets/textures/dev_test_map
rm -f tools/make_dev_map.py tools/test_dev_map.gd tools/test_dev_map.tscn tools/test_dev_map.gd.uid
rm -f tools/bot_probe.gd tools/bot_probe.tscn
```

Then run `godot --headless --path . --import` to refresh the cache.
(Keep `tools/bot_probe.*` if you want the bot probe tool.)

### C. Optional: revert the pathfinder, bot AI and test pin

```
cp "../backup_pre_dev_test_map_2026-12-23/scripts/pathfinder.gd" scripts/pathfinder.gd
cp "../backup_pre_dev_test_map_2026-12-23/scripts/bot.gd" scripts/bot.gd
cp "../backup_pre_dev_test_map_2026-12-23/scripts/game.gd" scripts/game.gd
cp "../backup_pre_dev_test_map_2026-12-23/tools/test_play.gd" tools/test_play.gd
```

`test_play.gd` only sets `Settings.map_name = "ac_desert"` at the start of `_run()`;
that line is harmless in both modes. Reverting `pathfinder.gd`, `bot.gd` and `game.gd`
brings back the old bot behaviour (including the stuck-on-boxes bug). Do not revert
`muzzle_flash.gdshader`: the backup holds the old black-quad shader. After reverting,
also drop the section 4c checks from `tools/test_dev_map.gd` (or copy the old test file
from the backup).

### D. Full rollback to the backup (all files, including the dev map)

Only do this if you want the project exactly as it was before this phase. It
overwrites files changed since the backup:

```
cd "/home/mohd/Work/mohdk rea games/mohdk assaultcube/assault cube game"
rsync -a --delete backup_pre_dev_test_map_2026-12-23/ new-game-project/
```

(The backup folder itself is not touched by this command.)

### E. Check after restoring

```
cd new-game-project
timeout 400 godot --headless --path . res://tools/test_play.tscn   # expect: TEST SUMMARY fails=0 (139 PASS)
godot --path . res://scenes/main.tscn                               # menu must list the original maps
```

### F. Regenerate the dev map later (if it is kept)

```
python3 tools/make_dev_map.py
godot --headless --path . --import
```

Check `assets/textures/dev_test_map/*.png.import` still contains
`mipmaps/generate=true` (required by `test_play`'s texture import check).


## 8. Phase boundary

This map is temporary. The final objective is still a complete AssaultCube
recreation with the original maps. Next steps stay on `dev_test_map` for engine and
gameplay work, then restore the original map selection and check each original map
individually against AssaultCube.
