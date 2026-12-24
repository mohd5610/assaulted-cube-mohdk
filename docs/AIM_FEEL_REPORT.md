# Aim Feel Report — mouse-look feedback and viewmodel life

Date: 2026-12-24
Project: `new-game-project` (Godot AssaultCube recreation)

Goal: find out why aiming and shooting feel stiff and "dead" in the player's
54 s gameplay recording (`screenrecording-2026-12-24_00-11-22.mp4`) and add the
missing feel without changing the AC aim/hit math.

> Note: all checks below are headless, scripted, or measured on synthetic windowed
> frames. No human played the game during this update.

## 1. What the recording showed (frame by frame)

The recording was cut into frames (1896x1030, 60 fps, 54.3 s; HUD fps 89-100) and
turned moves were measured with phase correlation between frames.

- **Turns are slow.** Almost all mouse turns are 20-70 deg/s; the fastest pans
  (27-29 s, 40-41 s) are about 140 deg/s. No fast flicks at all.
- **The frame rhythm has small hitches.** Camera motion repeats as 3-frame steps
  (dx = +13, +13, +4 px). That is the 60 fps capture of a ~90-100 fps game, not
  mouse lag.
- **Mouse look path is correct.** `tools/live_validate.gd` (1920x1080 window)
  reports 110 mouse counts -> 10.0 deg yaw and 55 counts -> 5.0 deg pitch in the
  same frame (`dyaw1=10.000`, `expected_dyaw1=10.0`), with no smoothing or
  tick buffering. That is AC `physics.cpp mousemove` exactly (sens 3.0 =
  3/33 deg per physical mouse count).
- **The gun is welded to the camera.** During a turn the viewmodel does not
  move or tilt at all relative to the screen (checked in kill sequence 3.35-4.15 s
  and pistol hits 10.5-11.3 s).
- **No shot feedback.** Crosshair stays pixel-identical on every shot; hits on
  blue bots show only the small red spark; there is no hit marker and no hit
  sound (AC `hitsound` default is 0, so the port never had one).
- **What already works:** damage blend (red screen + splat) when hit, big
  centre kill/frag messages, death camera, console kill log.

Conclusion: aim input is not late or broken. What feels dead is that the screen
gives almost no response to pointing and shooting: the gun never reacts to the
mouse, and the crosshair never acknowledges a shot or a hit.

## 2. What changed

### `scripts/player.gd` (visual only, aim direction unchanged)

- **Viewmodel look lag.** `_update_viewmodel()` now measures the view angular
  speed from the yaw/pitch change each frame (clamped to 540/360 deg/s), smooths
  it (35 ms follow, 110 ms release) and moves the gun in camera space by up to
  0.045 units opposite the turn, with up to 2.0 deg yaw, 2.4 deg roll and 1.5 deg
  pitch tilt. The gun trails a fast turn and eases back to rest. New constants
  `VM_LOOK_*`; state `_vm_look_yaw/_vm_look_pitch/_vm_prev_yaw/_vm_prev_pitch`.
  Reset in `spawn_at()`. Skipped while scoped or dead.
- **Strafe camera roll.** `_update_cam_roll(delta)` tilts the view by up to
  `CAM_STRAFE_ROLL_DEG` (1.1 deg) into the sidestep direction, eased with a
  0.10 s time constant, and returns to level at rest. `_apply_view()` writes it
  to `head.rotation.z`; the death camera is unchanged (`z = 0`). AC `maxroll`
  default is 0, so this is a small added feel, not AC motion.

### `scripts/hud.gd` (aim feedback)

- **Per-shot crosshair pulse.** `on_player_shot()` sets `_cross_kick`
  (0.085 s). `_draw_crosshair()` grows the crosshair by up to 22 % and lets it
  ease back. Works for the scoped crosshair too.
- **Hit marker.** On an enemy hit `_hitmark_left` is set (0.16 s) and
  `_draw_hitmarker()` draws four diagonal ticks (radius 26-39 virtual px, white
  line with dark outline) around the crosshair, fading out. A kill draws them
  red-orange (1.0, 0.28, 0.2). Drawn unscoped and scoped.
- **Hit sound.** Every enemy hit also plays AC's own short "hit sound"
  `assets/audio/misc/impact_t.ogg` (0.095 s) at -11 dB, pitch 0.97-1.05 (this
  is AC's `hitsound` cvar sound, default off in AC). The sniper headshot sound
  and all existing HUD messages are unchanged.
- Timers count down in `_process()` (they freeze while paused) and the canvas
  already redraws every frame.

## 3. Checks

- `tools/test_dev_map.gd` section M (2 new checks):
  - `dev_aim_viewmodel_look_lag_eases` PASS — look speed 175 deg/s after a
    187 deg/s turn, gun shifts 0.022 units and twists 0.017 (basis x), 151 deg/s
    one frame after stopping, and back to rest (shift 0.00000, twist 0.00000).
  - `dev_aim_strafe_camera_roll_eases` PASS — rest 0.0000, strafe right
    -1.091 deg, `head.rotation.z = -0.0190 rad` matching `_cam_roll`, camera
    forward dot aim 1.00000, back to 0.0000 after 1 s.
  - Dev suite: **61 PASS, 0 FAIL, `DEV SUMMARY fails=0`**, exit 0.
- `tools/test_play.gd` (1 new check):
  - `p10_aim_feedback_pulse_and_hitmarker` PASS — miss: pulse 0.085 s, no
    marker; hit: marker 0.160 s, white; kill: red marker; `_process(0.2)`
    clears both timers.
  - Play suite: **140 PASS, `TEST SUMMARY fails=0`**, exit 0 (no existing check
    changed: mouse look, death camera, crosshair, HUD messages all still pass).
- Windowed frame check (1280x720, `dev_test_map`, temporary driver, removed
  after use):
  - Crosshair at rest 12 px wide; after a shot 14 px (pulse); back to 12 px
    0.35 s after the last hit.
  - Hit marker: white ticks span 21 px around the crosshair; kill ticks are red
    and span 23 px; both gone after 0.35 s.
  - Turning right at ~250 deg/s: the gun moves about 10 px left at the muzzle
    and 20 px at the stock (720p), then returns exactly to rest.

## 4. Tuning knobs (if it is too much or too little)

- `Player.VM_LOOK_SHIFT` (gun slide, units), `VM_LOOK_YAW_DEG`,
  `VM_LOOK_ROLL_DEG`, `VM_LOOK_PITCH_DEG` (tilt), `VM_LOOK_TAU_FOLLOW/RELEASE`
  (response time).
- `Player.CAM_STRAFE_ROLL_DEG`, `CAM_ROLL_TAU`.
- `Hud.CROSS_KICK_TIME`, `CROSS_KICK_SCALE`, `HITMARK_TIME`, `HITMARK_R0`,
  `HITMARK_LEN`; hit sound volume -11 dB in `Hud.on_player_shot()`.

## 5. Not done / limits

- No human playtest; the numbers above are a taste choice, not an AC value.
- Mouse sensitivity itself was left alone (it matches AC at 3/33 deg per count).
  If it still feels too slow at the default, the sensitivity slider already goes
  to 10.
- If the complaint was about the bots' aim looking stiff (not the player's),
  this update does not change bots; tell me and I will look at bot aim again.
- Backup before this change: `../backup_pre_aim_feel_2026-12-24`.
