# Phase 6 — Human playtest plan (OUTSTANDING)

**Status: not performed.** The assistant cannot play the game interactively. All automated
checks use injected input or scripted scenarios. They do not establish how the game feels.
A human tester must complete this checklist before Phase 6 can claim authenticity of feel.

## Builds to compare

- **Original AssaultCube 1.3.0.2:** start it the normal way from
  `/home/mohd/Work/mohdk rea games/mohdk assaultcube/game/assaultcube.sh`.
- **Godot 4.8 test build (Phase 6):**
  `/home/mohd/Work/mohdk rea games/mohdk assaultcube/assault cube game/new-game-project/build/phase6_test/AssaultCubeGodot.x86_64`
  (Linux x86_64, embedded PCK, excludes `tools/` and `docs/`).
- **Source launch (same content):**
  `godot --path "/home/mohd/Work/mohdk rea games/mohdk assaultcube/assault cube game/new-game-project"`

Both must use the same map (`ac_desert`), 1920x1080, FOV 90, mouse sensitivity the tester
normally uses, and difficulty Normal (Godot menu default). Run AC first, then Godot, and
alternate twice.

## Setup

1. Launch the Godot test build. Check the menu subtitle and footer.
2. Select map `ac_desert`, 4 bots, difficulty Normal, click **PLAY**.
3. In AC: start a single-player TDM match on `ac_desert` with 4 bots on the same
   machine/resolution and FOV 90.
4. For the visual reference position in AC, type `/whereami` and move to
   `(170.30, 169.60)` with yaw `251`, or use the recorded captures in
   `docs/compare/ac_desert_p6_ref_vs_port.jpg`. Godot reference capture can be made with:
   `godot --path <project> res://tools/shot.tscn -- --map=ac_desert --bots=0 --pos=170.30,169.60 --yaw=251 --size=1920x1080 --out=/tmp/p6_test_ref.png`

## Checklist (mark each item Pass / Fail / Notes)

### A. Menu and rules

| # | Check | AC | Godot | Notes |
|---|-------|----|-------|-------|
| A1 | Subtitle says single-player team deathmatch (TDM), not deathmatch | n/a | | |
| A2 | Footer shows G quick grenade and MOUSE3 quick knife | n/a | | |
| A3 | Player spawns on a CLA-team spawn; 4 bots alternate teams | | | |
| A4 | Death overlay stays until click; respawn delay matches AC | | | |

### B. Movement feel (identical input sequences in AC and Godot)

| # | Sequence | AC | Godot | Notes |
|---|----------|----|-------|-------|
| B1 | Hold W 2 s, release. Compare start acceleration and stopping slide. | | | |
| B2 | Hold W and tap A/D rapidly 6 times. Compare responsiveness and momentum. | | | |
| B3 | Strafe A only, then D only 2 s each. Compare speed and camera drift. | | | |
| B4 | Circle strafe (W+A, then W+D) around a corner/pillar. | | | |
| B5 | Jump while running forward. Compare takeoff, height, air time, landing. | | | |
| B6 | While airborne, hold A then D. Compare air steering. | | | |
| B7 | Hold crouch while moving; release. Compare eye height, speed, transitions. | | | |
| B8 | Mouse slow turn, fast 180 degree flick, 360 degree turn. Compare camera. | | | |
| B9 | Look fully up/down; compare pitch limits and camera framing. | | | |
| B10 | Jump onto a crate, walk off an edge, step up stairs. | | | |

### C. Visual matching (same position, yaw and FOV)

| # | Check | AC | Godot | Notes |
|---|-------|----|-------|-------|
| C1 | Hanging bulb is white glass on dark socket (matches) | | | |
| C2 | Wall/ceiling room shading and light gradient matches | | | |
| C3 | Pickups (grenade) have the correct white/red colours | | | |
| C4 | Weapon and hand shading; viewmodel size/position | | | |
| C5 | Crosshair is white without a black box | | | |
| C6 | Radar shape, map texture, player arrow, team badge | | | |
| C7 | HUD numbers/icons and message font vs AC bitmap font | | | |
| C8 | No AC `fps 200` counter (known difference) | | | |

### D. Bot behaviour

| # | Check | AC | Godot | Notes |
|---|-------|----|-------|-------|
| D1 | Bots navigate map without getting stuck or walking through walls | | | |
| D2 | Bots target only enemy-team actors; bots fight each other | | | |
| D3 | Bots do not see through walls; reaction feels fair | | | |
| D4 | Combat distance: advance/retreat, strafing, circle strafing | | | |
| D5 | Bots fire in bursts, stop to reload, do not reload openly when shot at | | | |
| D6 | Bot ammo: 20-round magazine, 40 reserve, reload takes 2 s | | | |
| D7 | Downed bot stays dead ~5 s, then respawns at its team spawn | | | |
| D8 | Overall difficulty feels comparable (not unfair, not passive) | | | |

### E. Missing gameplay

| # | Check | AC | Godot | Notes |
|---|-------|----|-------|-------|
| E1 | Pick up a grenade; KEY_3 selects it and shows it in hand | | | |
| E2 | Press attack with grenade: held in hand, released = throw, 325 ms wait | | | |
| E3 | Grenade bounces with sound, rests on floor, explodes after fuse | | | |
| E4 | Explosion damages player/bots by distance; self-damage and gib works | | | |
| E5 | Holding G (quick grenade) cooks, release throws, then returns to old gun | | | |
| E6 | MOUSE3 quick knife: switches to knife, swings, does not cancel on release | | | |
| E7 | Quick knife on a fresh press while knife already active still attacks | | | |
| E8 | Throwing the last grenade switches back to the primary weapon | | | |
| E9 | Grenades dropped on death behave like AC | | | |

### F. Free notes

Record any difference in feel, sound, visual or bot behaviour that the tables above miss.
Include map, coordinates, bot count and frame rate.

Tester name: ____________________  Date: ____________________
AC build/version: ____________________  Godot build SHA-256: `4b8180f0ec928700d53b01fa2674b9a27b33ae56a451c0e9eb471752634ee86c`
Overall result: [ ] Pass  [ ] Pass with differences  [ ] Fail
