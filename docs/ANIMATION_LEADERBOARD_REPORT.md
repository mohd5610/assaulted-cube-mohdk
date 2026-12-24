# Phase 12 report: leaderboard fix, animations, map light bulbs (2026-12-24)

Request: "make better animation for the whole game", "fix the leaderboard", "a little
light bulbs in map that light up a little".

Everything here is visual or UI only. The AC aim ray, hit tests, movement, weapon and
pickup logic are unchanged. The backup before edits is `../backup_pre_animation_2026-12-24`.

## 1. Leaderboard (scoreboard and round end)

### The bug
The round-end check in `game.gd` used `bot_score` (the sum of ALL bots' frags, both
teams) against the frag limit when a bot killed the player or another bot, and
`player_score >= frag_limit` when the player got a frag. In a live game the screen said
"DEFEAT - You 7 - Bots 20" while the HUD team icons showed CLA 21 vs RVSF 4: the player's
own team had already won. Team deathmatch ends when a TEAM reaches the frag limit.

### The fix
- `game.gd`: new `_check_team_frag_limit()` uses `team_frags()` (player + bots per team,
  the same numbers the HUD team icons and the scoreboard show). The round ends when
  either team has `frag_limit` or more frags; the player wins when their own team has at
  least as many team frags as the other team. All three kill paths call it.
  `bot_score` is still kept up to date (stats and existing tests).
- `hud.gd` `show_end(victory)`: the end screen now shows the final **leaderboard**:
  - title VICTORY / DEFEAT,
  - team score line "CLA  21  —  18  RVSF",
  - "Your team: CLA • You: 12 frags, 3 deaths",
  - a table: NAME / FRAGS / DEATHS header, one coloured band per team (winner first,
    CLA red, RVSF blue) with the team total, then every player sorted by frags (deaths,
    client number), the local player in orange with "(you)".
  - Data comes from the same `scoreboard_rows()` the TAB scoreboard uses.
  - Helpers for tests: `end_board_rows()`, `end_team_scores()`.

## 2. Animations (new, not AC)

| Where | What moves |
| --- | --- |
| Main menu (`main.gd`) | Logo, tagline, menu panel and footer fade in one after another (0.04-0.25 s delays, 0.32 s each). Alpha only, so buttons work at once. |
| Buttons and option rows (`ui_style.gd`) | `wire_hover_scale()`: grow to 103.5 % under the mouse (1.2 % for option rows), dip to 96.5 % of that on press, ease back. One scale tween per control, pivot at the centre. |
| Pause and round-over panels (`hud.gd`) | Panel fades in (0.16 s) and scales from 94 % to 100 % with a small overshoot (0.24 s), starting one frame after it is shown so the centre pivot is right. Runs while the tree is paused. |
| Round-over leaderboard (`hud.gd`) | Table rows fade in one by one (0.035 s apart, 0.16 s each). |
| TAB / death scoreboard (`hud.gd`) | Slides up 26 virtual units and fades in over 0.14 s (ease-out cubic); closes instantly. All scoreboard colours now carry the fade alpha. |
| First-person gun (`player.gd`) | Idle breathing while alive: the gun floats +/-0.012 units and rolls +/-0.45 deg about the barrel, one breath every 3.1 s (`VM_BREATH_*`). Never touches `_yaw`/`_pitch` or the aim ray. |
| Map pickups (`pickup.gd`, `game.gd`) | A respawned item pops in: scale 0 to 100 % with a ~109 % overshoot over 0.26 s (`respawn_pop()`, called from `_tick_items`). |

## 3. Map light bulbs (new, not AC)

`world_builder.gd` `build_lights(map)` adds a `MapLights` node to the world (after the
map models). AC maps have no visible lamps, only baked light, and the world meshes are
unshaded with per-vertex baked colour, so a Godot `OmniLight3D` would not show. Instead
each lamp adds light itself:

- a small warm unshaded **bulb** (sphere radius 0.2, colour 1.0/0.95/0.78) with a dark
  socket up to the ceiling, 0.55 units below the ceiling;
- an additive **halo** billboard (1.7 units, radial gradient, alpha 0.5, warm) that
  faces the camera;
- an additive **floor light pool** (radial gradient quad, alpha 0.2, warm, size 55 % of
  the headroom clamped to 4-9 units) on the floor under the lamp.

Placement: a 3x3 grid at 1/4, 2/4 and 3/4 of the map size (cells 32/64/96 on a 128 map),
keeping only open, walkable cells with at least 6 units of headroom. The dev map has 8
lamps (the centre cell 64/64 is the solid pillar); larger maps get up to 9. They add
only a little light and never change the simulation. Real maps (ac_desert 109, ac_douze
167, ac_swamp 126, ac_africa 118, ac_kazemat 115 light entities) also get the same 3x3
grid, because their light entities are mostly red-tinted baked-light hints, not lamps.

## 4. Checks

- Headless dev suite (`tools/test_dev_map.tscn`): **72 PASS, 0 FAIL, `DEV SUMMARY
  fails=0`**, exit 0 (was 66; +6 checks). New section O: team-frag victory, end-screen
  leaderboard rows/labels, team-frag-only round end + defeat, 8 map bulbs (mesh,
  material, position, pool height), pickup respawn pop, viewmodel breathing (shift
  0.0217, roll 0.0142 rad, aim unchanged).
- Headless play suite (`tools/test_play.tscn`): **147 PASS, 0 FAIL, `TEST SUMMARY
  fails=0`**, exit 0 (was 141; +6 checks). New `p12_*`: team-frag victory end, end-screen
  leaderboard, end panel animates in while paused (alpha 0.99, scale 1.00, rows shown),
  pause panel animates in, scoreboard slide-in values, button hover/press/rest scale.
- Windowed 1280x720 frames (temporary SubViewport driver, deleted after use):
  - `menu`: menu fully faded in, layout unchanged.
  - `lamps_near`, `lamps_diag`, `lamps_pool`: 8 ceiling bulbs with warm halos visible
    around the arena and soft warm pools on the floor; no bulbs on walls or in the pillar.
  - `tab`: TAB pressed with an input event opens the scoreboard, fully slid in.
  - `pause`: pause panel at 100 % with the dim behind it.
  - `end`: VICTORY panel "CLA 21 — 18 RVSF", table rows CLA (Player (you) 12/3,
    Diesel 9/0) then RVSF (6/0 each).

## 5. Not done

- No human playtest. In-between animation frames (fades, slide, pop, breathing) were not
  watched in motion; they are covered by the value checks above and by end-state
  snapshots. Tuning values (speeds, overshoot, lamp brightness) are a visual choice.
- Real maps got no windowed frame check; they use the same `build_lights` path.
