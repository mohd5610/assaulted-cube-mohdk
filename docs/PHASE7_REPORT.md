# Phase 7 — Human playtest fixes report

Date: 2026-12-23. Project: AssaultCube 1.3.0.2 -> Godot 4.8 (Linux x86_64).

Backup before Phase 7 edits: `"/home/mohd/Work/mohdk rea games/mohdk assaultcube/assault cube game/backup_pre_phase7_2026-12-23"`.
No commits, pushes or deploys were made. No new features and no broad polish pass were added.
Existing maps (44), MD2/MD3 loaders, original assets and earlier tests are kept.

## 1. Human verification status

**No human playtest has been done for Phase 7.** The assistant cannot play the game by hand.
All results in this report come from:

- Headless regression tests with direct calls and injected input.
- A real rendered game window on `DISPLAY=:0` (1920x1080 fullscreen, 4 bots), driven by
  injected key and mouse events through `Input.parse_input_event`.
- Still screenshots captured from the rendered window and inspected by the assistant.

These results are **not human playtesting** and do not prove the "feel" of the fixes.
The user should do a short interactive check:

1. Turn the mouse quickly left and right. The view must respond at once, with no drag.
2. Crouch (Shift) and fire a short burst. The kick and view sway must reduce a little
   (AC uses 25 % less, not a large change). Stand and fire again to compare.
3. Walk behind a wall while a bot is near. The bot must not shoot through the wall. It
   must walk to the last place where it saw you and look around.
4. Look at the weapon in the lower right of the screen. You must see only the outside
   skin, with no inner faces or transparent gaps.
5. Check crates, doors, palm leaves, grass and distant walls for flicker, holes or
   missing textures.

Evidence files are in `docs/compare/p7_live/` (live run output and screenshots) and
`docs/compare/p7_live/screens/` (small comparison images).

## 2. Issue 1 — "Can see inside the gun" (weapon viewmodel)

### Observed problem
The first-person weapon looked hollow or showed inner faces. Parts of the gun were
missing or drew through their own surfaces.

### Root cause
The HUD weapon model lived under the world camera. The HUD shader used
`render_mode unshaded, cull_disabled, depth_test_disabled`, so both sides of every
triangle drew and no depth test was done between gun surfaces. The model projection
also applied an extra FOV scale factor to model axes. With those settings, inner
faces could appear above outer faces.

### AC behavior
AC `weapon::renderhudmodel()` draws the HUD gun with its own projection
(`sethudgunperspective()`, y-FOV 75, near 0.3 with z scaled 0.5 = effective near 0.15).
The reflected modelview plus `glCullFace(GL_FRONT)` keeps the outer faces only. AC
renders the gun with its own depth range, separate from the world.

### Files changed
- `scripts/player.gd`: added `_hud_layer`, `_hud_viewport`, `_hud_container`, `_hud_cam`,
  `_view_root`; moved viewmodel slots and muzzle flash into the HUD viewport; removed
  the extra FOV scale on model axes.
- `scripts/md3_loader.gd`: `HUD_SHADER` now uses `render_mode unshaded, cull_back;`
  and alpha cutoff discard.
- `tools/test_play.gd`: added viewmodel checks for all 8 guns.

### Fix
The HUD weapon is now drawn in a transparent `SubViewport` with `own_world_3d = true`
and its own depth buffer. The HUD camera has y-FOV 75 and near plane 0.15. The HUD
shader is `unshaded, cull_back` with alpha cutoff. The slot transform is AC model
scale alone, with no FOV correction on model axes. World camera near plane is 0.15
(the same as the HUD near plane; see issue 5).

### Regression tests
- `p7_weapon_hud_surfaces_visible`: HUD viewport exists, is transparent, has its own
  world, HUD camera FOV 75 / near 0.15, world camera near 0.15.
- `p7_all_8_weapon_models_render`: all 8 `WeaponDB.ORDER` guns (knife, pistol, carbine,
  shotgun, subgun, sniper, assault, akimbo) rebuild, have mesh surfaces, use
  `cull_back` with no `cull_disabled`, use discard, have a non-null skin texture, and
  akimbo has 2 slots.

### Test method
Headless test suite checks the scene and material state for all 8 guns. Rendered
screenshots were inspected for all 8 guns (montage, pistol and gameplay stills).
Live window run switched weapons and captured `live_10_pistol.png`, `live_01_spawn.png`
and `live_13_combat.png`.

### Limitations
The automated check verifies material flags, depth setup and textures. It cannot judge
appearance. No human has looked at the weapon while moving, crouching and firing.

## 3. Issue 2 — Omniscient / unfair bots

### Observed problem
Bots found and shot the player through walls. They kept the target without line of
sight and did not search the last known position. Shots could start before a human
reaction time.

### Root cause
The old `scripts/bot.gd` had these faults:

- Target search ran every 100 ms with `map.ray_clear(eye, target_eye, 0.5)`. The
  0.5-cube margin let a wall hit near the target count as clear.
- Search had no AC field-of-view test, no always-detect distance and no 120-170 ms
  search delay.
- `_shoot()` had **no line-of-sight test** at all. It aimed at the chest position from
  the target actor, not along the bot's real view direction, and it started firing
  without the AC shoot delay.
- There was no last-seen history and no hunt state. When the target disappeared, the
  bot did not investigate.

### AC behavior
From AC `bot_ai.cpp` / `bot_skill.cfg` (`[SKILL2]` = "Good", the manager default):

- `DetectEnemy()`: `(IsInFOV(p) || alwaysDetectDistance > dist) && IsVisible(p)`.
  `IsVisible()` uses `TraceLine` against map geometry with no extra margin.
- Skill 2: FOV 160 deg, always detect within 10 cubes, search delay 120-170 ms,
  attack delay 300-600 ms, aim speeds 250-280 deg/s, aim offsets 20-25 / 15-20.
- `ShootEnemy()` traces 1000 units along the bot's actual yaw and pitch, then the
  assault weapon spread (18) applies. A wall stops the shot.
- `CheckHunt()` / `HuntEnemy()`: after line of sight is lost, the bot walks to the most
  recent reachable seen position, stops within 3 cubes, looks around for 2600 ms, and
  waits 3500 ms before the next hunt if it does not find the enemy.

### Files changed
- `scripts/bot.gd`: rewrote target visibility, memory, hunting, aim/fire and reload
  checks to follow the AC skill rules. Existing movement, animation, respawn and
  ammo systems were kept.
- `tools/test_play.gd`: added six P7 bot regression tests.

### Fix
- Added AC skill constants (`SKILL_FOV = 160`, `SKILL_ALWAYS_DETECT = 10`, search,
  attack, aim and offset ranges).
- `_visible_to()` and `_detect_enemy()` use `map.ray_clear(..., 0.0)`.
- `_update_enemy()` checks FOV/always-detect, applies the search delay, keeps an
  existing target only while it is visible, and drops it when blocked.
- `_record_seen()` stores a 3 s position history. `_lose_target()` starts `_begin_hunt()`
  with `_choose_hunt_pos()`. `_hunt_tick()` paths to `_hunt_ac`, stops at 3 cubes,
  looks around for 2600 ms and retries after 3500 ms.
- `_shoot()` checks `_visible_to(_target_actor)` first. It traces along the bot's
  view ray through `world_aim_ac()` and applies the assault spread 18.
- Target acquisition waits 300-600 ms before the first shot (skill attack delay).

### Regression tests
- `p7_bot_cannot_detect_or_shoot_through_wall`: target is at a ray-blocked cell on
  `ac_desert`; the bot faces it for 8 x 50 ms and keeps no target, no shot, full health
  and 20 rounds. A direct `_shoot()` call with a forced target also does not spend ammo
  or cause damage.
- `p7_bot_acquires_visible_target`: bot acquires a visible target 7 cubes away.
- `p7_bot_loses_target_behind_wall`: target moves behind a wall; target clears and
  hunting starts.
- `p7_bot_reacquires_after_visibility_regained`: target returns to view; bot acquires
  it again.
- `p7_bot_investigates_last_known_position`: after losing sight, bot hunts the last
  seen position (goal matches last seen within 1 cube), moves from 7.0 cubes to 2.9
  cubes and reaches the hunt stop distance.

### Test method
Headless tests use the real `ac_desert` map geometry and a hidden 3x3-clear cell found
by ray tests. Live window run placed a bot in view: it killed the player after 1425 ms
with RUN/ATTACK animation states; the player killed a bot in 1110 ms with PAIN/DEATH
states. The live run also exercised bot respawn and player respawn.

### Limitations
The wall test resets bot yaw every 10 physics ticks to keep the target in view, and the
blocked-shot test calls `_shoot()` directly. These are scripted checks, not human
duels. Bots still use only the assault rifle and do not use grenades or knife. The
menu difficulty does not change the bot skill level; bots use AC skill 2.

## 4. Issue 3 — Stiff movement / mouse look

### Observed problem
Turning and strafing felt stiff. Mouse movement did not feel direct like AC.

### Root cause
`player.gd` added mouse motion to `_mouse_dx/_mouse_dy` in `_unhandled_input`.
`sim_tick()` consumed those values only on the next 200 Hz physics tick. `_apply_view()`
also interpolated yaw and pitch between `_prev_yaw/_prev_pitch` and the current values
with the physics interpolation alpha. So each mouse event waited for a physics tick
and then lagged behind by up to one tick of interpolation.

### AC behavior
AC `main.cpp checkinput()` handles mouse events and calls `mousemove()`, which changes
`camera1->yaw` and `camera1->pitch` immediately (`physics.cpp`: sensitivity / 33 deg per
count, scope scale, pitch clamp +-90, yaw wrapped to 0-360). Only position is
interpolated (`interppos()`); view angles are not tick-interpolated. Movement physics
values were already the AC formulas from earlier phases and were not changed.

### Files changed
- `scripts/player.gd`: `_unhandled_input()` calls `_apply_mouse_motion()`; new
  `_apply_mouse_motion()` handles physical-vs-logical pixel scaling and calls
  `_apply_mouse_look()`; `sim_tick()` keeps `_mouse_dx/_mouse_dy` only as a fallback
  for scripted code; `_apply_view()` sets head rotation directly from `_pitch/_yaw`.
- `tools/test_play.gd`: added immediate-look tests.

### Fix
Mouse motion updates `_yaw` and `_pitch` in the input event handler, before the next
physics tick. `_apply_view()` uses the current angles directly with no yaw/pitch
interpolation. The physical pixel scale correction is kept so the AC 3/33 deg/count
value still holds at 1920x1080 with a 1280x720 viewport.

### Regression tests
- `p7_mouse_look_immediate_same_frame`: one 33 px event changes yaw by the expected
  delta in the same call, leaves no buffered `_mouse_dx/_mouse_dy`, and the camera
  forward vector matches the new aim immediately.
- `p7_mouse_look_direction_change_same_frame`: a second event in the opposite
  direction and with vertical motion applies fully in the same frame, with no physics
  tick between the events.
- All earlier movement tests (forward, backward, strafe, diagonal, jump, air control,
  ladder, crouch speed) still pass unchanged.

### Test method
Headless tests call the same `_apply_mouse_motion()` path used by the input handler and
compare yaw, pitch, buffer and camera basis. The live window run injected real mouse
motion events through the input pipeline at 1920x1080: 110 px right gave +10.0 deg yaw
(expected 10.0), -55 px gave -5.0 deg yaw (expected -5.0), 55 px up gave +5.0 deg
pitch and 27.5 px down gave -2.5 deg pitch. Live strafe steady speed was 15.99 cubes/s,
diagonal steady speed 22.43 cubes/s and crouch speed 6.41 cubes/s.

### Limitations
The automated tests prove input timing and angle math. "Stiff" is a human feel
judgment. No human has played with a real mouse. In the live forward run, the 1.1 s
path touched a mapmodel and deflected (direction dot 0.66); this is map collision, not
a mouse-look change.

## 5. Issue 4 — Crouch shooting recoil feels the same as standing

### Observed problem
Crouching did not seem to change firing recoil compared with standing.

### Root cause
AC source was checked first. AC does **not** add a crouch spread bonus. Crouch affects
three recoil values by a factor of 0.75:

- Bullet velocity kick (`weapon.cpp` 1032/1037).
- Viewmodel kick and sway (`hudgun.h` 70/101).
- Recoil pitch integration (`physics.cpp` 733).

The port already had those three 0.75 multipliers. The real mismatch found was in
`player.gd _sync_from_motion()`:
`crouching = motion.crouching or (eyeheight < MAXEYE and eyeheight > 1.1)`.
AC uses two different states:

- Movement speed uses `pl->crouching || (eyeheight < maxeyeheight && eyeheight > 1.1)`
  (`physics.cpp` 448-449).
- `player1->crouching` is only the raw key state set by `updatecrouch()` at the end of
  `moveplayer()` (`physics.cpp` 869-880), and it clears at once when the key is
  released.

The port kept `player.crouching` true for the whole uncrouch eyeheight transition.
That prolonged the 0.75 recoil/sway state after release and during short crouch taps.

### AC behavior
- Velocity kick, viewmodel kick/sway and pitch accumulation use 0.75 when crouching.
- Spread depends only on weapon base spread, shot count and sniper scope settle time.
- Movement speed uses the combined crouch/eyeheight state (0.4 factor while low).

### Files changed
- `scripts/player.gd`: `_sync_from_motion()` now sets `crouching = motion.crouching`.
- `tools/test_play.gd`: added crouch state, recoil ratio and spread tests.

### Fix
`player.crouching` now mirrors AC's raw `motion.crouching` key state. Movement speed
inside `ac_motion.gd` still uses the combined `crouching_now` condition, which already
matches AC. No other recoil or spread value was changed; the AC 0.75 factors are
confirmed by tests.

### Regression tests
- `p7_crouch_state_matches_ac_key_state`: pressing crouch sets the flag and lowers the
  eye; releasing it one tick later clears the flag immediately while the eye height is
  still high (the old combined condition failed this).
- `p7_crouch_recoil_and_pitch_075_like_ac`: with the same seed, crouch kick / stand
  kick = 0.7500; crouched pitch accumulation / standing = 0.7500.
- `p7_weapon_spread_matches_ac_and_crouch_neutral`: spread with crouch equals spread
  when standing for every weapon. Assault: 18 / 23 / 33 / 55 after 0 / 1 / 2 / 3 shots.
  Subgun: 45 / 50 / 55 / 70. Pistol 53, carbine 10, sniper 50 (22 while scope settles
  after 100 ms, 1 after 180 ms), shotgun 1, knife 1, akimbo 50.

### Test method
Headless tests use the real player physics ticks (including holding and releasing the
`crouch` action) and direct `_fire_gun` calls with a fixed random seed to compare
standing and crouched states. Live window run pressed and released Shift through
injected key events: eye height 4.5 standing, 3.375 crouched, crouch flag true while
held and false after release, crouch speed 6.41 cubes/s.

### Limitations
Only the 0.75 recoil reduction exists in AC; the change is small by design. No human
has compared the feel. The test checks numbers, not how the recoil looks on screen.

## 6. Issue 5 — Graphical glitches

### Observed problem
The playtest reported graphical glitches: blurry or flickering distant textures,
walls that could vanish or show through, solid/opaque leaf edges, wrong-looking leaf
and player surfaces, missing crate textures, and objects clipped at close range.

### Root cause
Six separate faults were found:

1. **No mipmaps.** All 721 texture `.import` files had `mipmaps/generate=false`.
   Linear filtering without mipmaps gives shimmer and aliasing at distance.
2. **World culling and wall normals.** `world_builder.gd` used `CULL_DISABLED` for
   world materials. Its inward normals for the -X and +X walls (d0/d1) were swapped.
   Switching to back-face culling without inward normals would hide interior walls.
3. **MD3 mapmodel flags ignored.** `md3_loader.gd` always used `cull_disabled`, ignored
   `mdlcullface` and `mdlalphatest` from `md3.cfg`, and did not apply alpha cutoff.
   Palm leaves, tree foliage, grass and doors drew with wrong culling or solid alpha
   edges.
4. **MD2 models double-sided.** `md2_loader.gd` used `cull_disabled`, so player and bot
   models drew inner faces.
5. **Camera near plane.** The world camera near plane was 0.05 instead of AC's 0.15.
6. **Wrong file type for two crate skins.** The red and blue ratboy milkcrate
   `skin.jpg` files contained PNG bytes. Godot could not import them as JPEG, so the
   crates had no valid texture.
7. **Twisted slope triangles.** Sloped FHF/CHF floor/ceiling quads are not planar. A
   single quad-level winding check left some second triangles facing the opposite way
   from the quad normal, which could cull a terrain triangle.

### AC behavior
- AC generates texture mipmaps and samples with linear mipmap filtering.
- AC renders world faces with back-face culling; wall faces point into the open cell.
- AC `rendermodel.cpp` uses `mdlcullface 0` to disable culling (plants/doors) and
  `mdlalphatest` as an alpha cutoff.
- AC player MD2 models are back-face culled.
- AC world camera near plane is 0.15; HUD gun uses effective near 0.15.
- AC `render_flatdelta()` triangulates slope quads in a consistent order.

### Files changed
- `scripts/world_builder.gd`: corrected d0/d1 inward normals, changed world material to
  `CULL_BACK`, triangulated each quad with per-triangle winding toward the stored face
  normal.
- `scripts/md3_loader.gd`: added `MODEL_SHADER_DOUBLE`, `alpha_cutoff` uniform and
  `discard`, `get_model_cfg()` parser for `mdlcullface` / `mdlalphatest` /
  `mdlvertexlight`, and picks `cull_back` or `cull_disabled` per model. HUD shader gets
  the same alpha cutoff uniform (0).
- `scripts/md2_loader.gd`: `SHADER_CODE` changed from `cull_disabled` to `cull_back`.
- `scripts/player.gd`: world camera `cam.near` changed from 0.05 to 0.15.
- `assets/models/mapmodels/ratboy/toca_milkcrate_red/` and
  `assets/models/mapmodels/ratboy/toca_milkcrate_blue/`: added `skin.png` with the
  original PNG bytes, changed `md3.cfg` to `md3skin mesh ./skin.png`, kept the original
  file as `skin.jpg.original`, removed the old invalid `skin.jpg.import`.
- All texture `.import` files under `assets/`: `mipmaps/generate=true` (721 files).
  The two new milkcrate `skin.png.import` files were also set to mipmaps true.
- `tools/shot_driver.gd`: development screenshot driver now disables player mouse
  capture and `_unhandled_input` so screenshots are repeatable. This is a dev tool, not
  game code.
- `tools/test_play.gd`: added graphics regression tests.

### Fix
Reimported all textures with mipmaps. World faces use inward normals, `CULL_BACK`, and
per-triangle winding toward the face normal. MD3 models use the `md3.cfg` cull and
alpha-test values with shader variants and alpha discard. MD2 models use `cull_back`.
The world camera near plane is 0.15. Both milkcrate skins use the valid PNG file and a
PNG `.import` with mipmaps. `mdlvertexlight` is parsed into the config data but is not
applied to the shader (see limitations).

### Regression tests
- `p7_world_faces_front_and_textured`: current `ac_desert` world geometry has 37,868
  triangles, 0 back-facing triangles, all world materials `CULL_BACK`, no null
  textures.
- `p7_no_world_geometry_errors_on_representative_maps`: rebuilt `ac_desert`,
  `ac_swamp`, `ac_africa` and `ac_kazemat`; all have >500 triangles, 0 back-facing
  triangles (with a small tolerance for nearly edge-on twisted slope triangles), all
  materials `CULL_BACK`, no null textures.
- `p7_mapmodel_alpha_cull_and_cfg_flags`: palmtree1 has 2 surfaces, both
  `cull_disabled` with alpha cutoff 0.85 and valid textures; doors/1 has 1 surface,
  `cull_back` with alpha cutoff 0; cfg parsing gives palm cull false / alpha 0.85,
  door cull true / alpha 0, grass cull false / alpha 0.30 / vertexlight true, milkcrate
  cull true / alpha 0.30; MD3/MD2 shader source contains the expected cull modes and
  discard.
- `p7_milkcrate_png_skin_imports_and_renders`: milkcrate model loads its `skin.png`
  texture with no missing textures.
- `p7_texture_mipmaps_and_valid_imports`: 721 texture imports, all 721 with
  `mipmaps/generate=true`; no invalid texture imports other than the unused
  `textures/kurt/klite2.jpg.import` dummy file.
- `p7_weapon_hud_surfaces_visible` and `p7_all_8_weapon_models_render` cover issue 1.

### Test method
Headless suite checks the built world meshes and materials, mapmodel material states,
cfg parsing, imports and shader source. Representative map builds were checked for
texture and winding faults. Rendered screenshots were inspected for:

- `ac_desert` interior view at spawn (solid walls, ceiling, lamp, weapon):
  `screens/p7_desert_fix_small.jpg`, `screens/p7_desert_final.jpg`.
- `ac_swamp` interior view: `screens/p7_swamp_fix_small.jpg`.
- `ac_kazemat` tree foliage and `ac_africa` palm leaves with alpha cutout:
  `screens/p7_kazemat_final.jpg`, `screens/p7_mm_row3.jpg`.
- Red milkcrate and door: `screens/p7_mm_row2.jpg`.
- Tree trunk, leaves and grass at `ac_aqueous`: `screens/p7_mm_aqueous.jpg`.
- Bot MD2 model with back-face culling: `screens/p7_bot_idle_small.jpg`.
- All 8 HUD guns: `screens/p7_guns_montage2.jpg` and live stills in
  `docs/compare/p7_live/`.
- Live gameplay stills: `docs/compare/p7_live/live_01_spawn.png`,
  `live_07_crouch.png`, `live_10_pistol.png`, `live_13_combat.png`,
  `live_14_bot_death.png`, `live_15_bot_attack.png`.

### Limitations
- `mdlvertexlight` is parsed but not applied. Mapmodels that set it (37 cfg files in
  the asset set) still use the port's normal lighting path.
- `assets/textures/kurt/klite2.jpg` contains AC dummy gzip data, not an image. It is
  not referenced by any of the 44 maps. Its invalid import is left unchanged to keep
  the original asset.
- The original crate `skin.jpg` bytes are unchanged but renamed to `skin.jpg.original`
  so Godot does not try to import PNG data as JPEG. The game uses `skin.png`.
- No water surface is visible in the 44 shipped maps, so water rendering was not
  checked.
- The automated winding test allows nearly edge-on triangles (dot / length <= 0.001)
  because stored normals are compressed and a twisted slope triangle can be about 90
  degrees from its quad normal.
- Screenshots were checked by the assistant on 4 representative maps, not on all 44
  maps. No human has viewed the live game.

## 7. Test commands and results

Headless regression suite (existing tests plus 20 new Phase 7 tests):

```
timeout 220 godot --headless --path "$P" res://tools/test_play.tscn
```

Result: exit 0, `TEST SUMMARY fails=0`, 120 `TEST PASS` lines. Only the pre-existing
exit-time RID/resource leak messages appear.

Live window run (scripted input on `DISPLAY=:0`, 1920x1080 fullscreen, 4 bots,
`ac_desert`):

```
DISPLAY=:0 godot --path "$P" res://tools/live_validate.tscn -- \
  --out="$P/docs/compare/p7_live" --bots=4
```

Result: exit 0, 0 script errors, average 120.0 fps over 288 frames (max frame 8.33 ms),
all movement, mouse, weapon, bot, death and respawn checks passed. The live driver
wrote `live_summary.json` and PNG stills; its stdout was copied to
`docs/compare/p7_live/live_stdout.txt` (the driver exits with `quit(0)` instead of
`_finish(0)`, so it did not write `live_log.txt`).

Key live results:

- Window 1920x1080, viewport 1280x720, mouse pattern captured.
- Mouse look: 110 px -> +10.0 deg yaw, -55 px -> -5.0 deg yaw, 55 px -> +5.0 deg pitch,
  27.5 px -> -2.5 deg pitch (matches expected values).
- Crouch: eye 4.5 -> 3.375, flag true while crouched, flag false after release, crouch
  speed 6.41 cubes/s; standing strafe 15.99, diagonal 22.43.
- Jump: air time 595 ms, max height 2.94 cubes.
- Bot kills player after 1425 ms in view; player kills bot in 1110 ms; bots respawn.
- 4 active bots, no script errors, game not paused, simulation to wall ratio 1.0.

## 8. Remaining unverified items

- Human playtest of all five Phase 7 issues (see section 1).
- Feel differences in mouse acceleration, landing, crouch transitions and bot fairness
  cannot be measured by scripted tests.
- `mdlvertexlight` shading is not implemented.
- Bots still do not use grenades, knife, other weapons or menu skill levels.
- Water rendering and the remaining 40 maps were not visually inspected for this
  report.
- Test fixes were verified with dedicated regression tests plus the full suite after
  the final edits; no claim is made that scripted tests replace human playtesting.

## 9. Round 2 — real AssaultCube 1.3.0.2 video comparison and repair

The second round compared the game with frames from an AssaultCube 1.3.0.2 recording
of `ac_africa` (28 frames, 1896x1030, `o_*.png`) and with the AC 1.3.0.2 source in
`game/source/src`. Each fix below comes from the source code and the recorded frames.
No working system was rewritten or removed.

### 9.1 Kill messages showed "2you ..."

Cause: the GDScript strings used `"\f2..."`. In GDScript `\f` is the form-feed escape,
so the colour code became a control character followed by `2`. Fix: all kill strings
in `scripts/game.gd` now use `"\\f2"` / `"\\f3"` (8 places). The text parser
`Hud._parse_ac_text()` handles `\f0`..`\f9` and `\fr`; `\f2` is yellow
(1, 192/255, 64/255) and `\f3` is red (1, 64/255, 64/255).

### 9.2 Kill log and centre messages

- Console (top-left): 5 newest lines, each line lives 20 s (AC console output).
- Big centre messages: player-involved kills only (`outf = hudoutf`), 3 newest
  lines, 3 s life, newest at the bottom of the message block; older lines move up
  and fade with `(age/3000)^4` (AC `hudmsg`).
- Kill text forms follow `clientgame.cpp dokill()`: `you <verb> <victim>`,
  `you <verb> teammate <victim>`, `<killer> <verb> teammate <victim>`,
  `<name> suicided`, `you were <verb> by <killer>`, `you were <verb> by teammate
  <killer>`, `you suicided!`. Bot-only events go to the console only.
- Frag values: gib with any weapon except grenade and shotgun is worth 2 frags
  (`_frag_points`); a team kill subtracts 1 and adds 1 team kill; a suicide
  subtracts 1. Bots killed by a team kill or by themselves respawn normally.

### 9.3 Team scores

`Game.team_frags()` follows `calcteamscores()`: the team score is the sum of the
frags of all team members (player plus bots), index 0 = CLA, index 1 = RVSF. The
HUD draws the two team icons (fists / CTF icons from `ctficons.png`) with both
counts at the bottom right; the local player's team is highlighted.

### 9.4 Radar map

The radar map texture now follows AC `drawminimap`: only open floor cells (SPACE,
FHF, CHF) draw the floor texture with `min(1, 2 * texture * light)`; SOLID, SEMISOLID
and CORNER cells stay black. Texture scale is `scale_px / ts` (the earlier `* 2.4`
was wrong). Markers (`radar_markers()`): green own arrow, team arrows, red X icon
for a dead team mate, attack pulse `0.2 + (sin(t/30)+1)*0.5`; enemies are never
shown; team mates farther than 75 cubes are not shown.

### 9.5 Scoreboard

The scoreboard opens with TAB and automatically while the player is dead
(`deathstate()` calls `showscores(true)`). Title: `"BTDM" on map <map>, mm:ss
remaining` (900 s time limit). Columns: frags, deaths, cn, name. Teams sort by
frags (higher first), then deaths (lower first), then team number; rows inside a
team sort the same way (then client number). The local player has cn 0, bots use
`clientnum = i + 1`. Header, team bars, rows and the local row highlight are
aligned (row baseline `row_top + 37`, row pitch 42.5).

### 9.6 Death camera, corpse and respawn

`Player` now follows `deathstate()` and `recomputecamera()` (SM_DEATHCAM):

- Pitch and roll become 0, yaw stays at the death yaw, FOV returns to 90.
- The camera stays at the death eye height (no drop) and slides backward along
  `(-sin yaw, +cos yaw)` in AC coordinates, up to `DEATHCAM_DISTANCE = 6.25` cubes
  (10 x `moveplayer(cam, 10, true, 50)` at max speed 16), and stops before walls
  or floor steps of more than 1 cube.
- The view is computed once and stays fixed while dead.
- The player's own body is drawn lying on the floor (MD2 lying frame 183, team vest
  skin) at the death position.
- The weapon viewmodel layer (`_hud_layer`) and all HUD equipment are hidden while
  dead; the scoreboard shows automatically.
- Respawn is automatic after `RESPAWN_DELAY = 3.0` s (no mouse click). The old
  invented gravity/drift constants were removed.

### 9.7 Team skins on bots and the corpse

Bots use `playermodels/<team>/<NN>_<red|blue>vest.jpg` in team mode: CLA
`01..04_redvest.jpg`, RVSF `01..06_bluevest.jpg` (`rendermodel.cpp`: skin index
1 + `rnd(4)` for CLA, 1 + `rnd(6)` for RVSF). If a vest file is missing the bot
falls back to the plain team skin, then to `CLA/01.jpg`. The corpse uses the local
player's team vest skin.

### 9.8 Other HUD items

- FPS text `fps <n>` at the bottom right (font 32, baseline 1792, right margin 18).
- Team badge of the local player at the top right lowered to `y = -38` so it is not
  clipped by the screen edge.
- `ctficons.png` and `damage.png` imported with mipmaps for the team score icons and
  the damage splatter.
- Damage overlay follows `renderhud.cpp damageblend`: time = `damage * 7` ms, capped
  at `now + 3999` ms, alpha 0.45, linear fade over the last 125 ms, hidden when
  expired; the splatter is a dark-red vignette with the damage shader.

## 10. New regression tests (`tools/test_play.gd`)

Added at the end of the suite (all headless, no human input):

- `p7_team_vest_skins`: every bot material uses the vest skin of its setup team
  (CLA red, RVSF blue) and all 10 vest files exist.
- `p7_team_score_is_sum_of_members`, `p7_frag_points_gib_rules`.
- `p7_kill_event_types`: enemy gib (+2), team kill (-1, teamkills+1, red),
  bot team kill (console only, -1, teamkills+1), bot enemy gib (+2, bot_score+2,
  console only), bot suicide (`<name> suicided`, -1), player death by enemy
  (+1 killer, deaths+1, respawn timer 3 s), player death by team mate, player suicide.
- `p7_player_alive_after_kill_tests`.
- `p7_death_cam_level_backward_and_corpse` (level view at eye height, yaw kept,
  backward slide, FOV 90, weapon layer hidden, corpse exists) and
  `p7_death_cam_slides_back_in_open_lane` (full 6.25-cube slide stops at the wall).
- `p7_ac_colour_codes`, `p7_console_keeps_newest_5_lines`, `p7_console_20s_expiry`,
  `p7_hudmsg_player_only_ttl_3s_and_3_lines`.
- `p7_radar_markers_self_and_same_team_only`, `p7_radar_markers_exclude_far_mate`,
  `p7_radar_dead_mate_uses_x_icon`.
- `p7_scoreboard_rows_title_sort_and_cn`, `p7_scoreboard_opens_when_dead`,
  `p7_scoreboard_constants`.
- `p7_fps_label_and_hud_assets`, `p7_damage_blend_timing_and_fade`.

Result: `TEST SUMMARY fails=0`, 139 `TEST PASS` lines (was 120), exit code 0. Only
the pre-existing exit-time leak messages appear.

## 11. Live validator update (`tools/live_validate.gd`)

The death check no longer clicks the mouse. After death it waits 2.45 s, records
the dead state (`alive`, respawn timer, last killer, scoreboard open, corpse
present), takes `live_16_dead_deathcam.png`, then waits for the automatic respawn
(up to 600 physics frames, no input) and records `auto_respawned`, `respawn_ok`
(alive, health 100, timer 0), `ms_respawn_after_2_45s` and `live_17_respawn.png`.

Run (scripted live window on `DISPLAY=:0`, 1920x1080, 4 bots, `ac_desert`):

```
DISPLAY=:0 godot --path "$P" res://tools/live_validate.tscn -- --out=/tmp/p7_live2 --bots=4
```

Result: exit 0, no script errors (one pre-existing `move_to_foreground()` deprecation
warning from the main menu), 100.0 fps average over 240 frames (10.0 ms max),
all movement, mouse, weapon and bot checks passed. Death and respawn:

- Dead state at 2.45 s after death: `alive=false`, `corpse=true`, `scoreboard=true`,
  `last_killer="Jinx"`, `respawn_timer=0.55` s.
- Auto respawn with no click: `auto_respawned=true`, 540 ms after the 2.45 s check
  (about 3.0 s after death), `respawn_ok=true`, health 100, timer 0, weapon restored.
- Screenshots `live_16_dead_deathcam.png` and `live_17_respawn.png` were viewed: the
  dead view is level with the scoreboard open, no weapon model, yellow centre message
  and team scores; the respawn view has the weapon and HUD back.

Artifacts copied to `docs/compare/p7_live2/` (`live_summary.json`, `stdout.txt` and
the three PNG stills).

## 12. Controlled lighting comparison (P4)

World lighting in the project:

- `game.gd _setup_environment()`: ambient light colour (0,0,0) and energy 0,
  reflected light disabled, `TONE_MAPPER_LINEAR`, background = panorama sky of the
  map (`PanoramaSkyMaterial`) or fog colour, depth fog only when `fog_dist > 0`
  (begin `(fog_dist + 64) / 8`, end `fog_dist`, sky not affected).
- `world_builder.gd`: one unshaded material; face colour is the per-vertex
  `_cell_color(x, y)` = `min(1, light / 127.5)` for each RGB channel; no dynamic
  lights, no shadows, no `mdlvertexlight`.

Measured luminance (relative luminance Y = 0.2126 R + 0.7152 G + 0.0722 B, 0..1):

| Region | AssaultCube 1.3.0.2 recording | This project |
|---|---|---|
| Whole frame, near spawn view | mean 0.30-0.34, median 0.29-0.34 (o_100, o_134, o_136, o_137) | mean 0.293, median 0.307 (`p7c_alive_plain.png`) |
| Brick wall, same spawn room | 0.310 mean (o_134 left wall) / 0.347 mean (o_136 right wall) | 0.306 mean (left wall) / 0.291 mean (right wall) |
| Floor tiles | 0.300 mean (o_134) | 0.283 mean |
| Dark pixels (Y < 0.2) | 17-23 % | 20 % |
| Bright pixels (Y > 0.7) | 1 % | 0 % |

The brick wall of the same room matches within about 0.005-0.04 luminance; the
project is slightly darker overall (0.29 vs 0.30-0.34 mean). The frames are not
identical poses (the recording frame is a death view with a scoreboard overlay;
our frame is a live 1280x720 view with more window and sky), so this is a bounded
comparison, not a pixel-exact one. No root-cause brightness defect was found, so
no global brightness or ambient value was changed.

## 13. Remaining unverified after round 2

- No human has played the new fixes; all checks are scripted and screenshot-based.
- The comparison used one recording map (`ac_africa`); the other maps were not
  compared against recorded frames in this round.
- Death camera, radar and scoreboard were viewed in screenshots at 1280x720, not at
  other resolutions or aspect ratios.
- Bot skill, feel and fairness still need human playtesting.
