# AssaultCube — Godot 4 Remake (GDScript)

A single-player remake of **AssaultCube 1.3** in **Godot 4.8**, written in **GDScript only**.
You play against bots on 3 arenas with all AssaultCube weapons, pickups and 14 game modes.
Networking is not in this build; the `Net` autoload only holds phase-2 hooks.

This is an unofficial fan project. Original AssaultCube code and assets belong to their
authors — see [CREDITS.md](CREDITS.md) and the `licenses/` folder.

## Requirements

- Godot 4.8 (`/home/mohd/.local/bin/godot` in this workspace)
- No addons, no services, no build step

## Run

```sh
/home/mohd/.local/bin/godot --path /home/mohd/Work/assaultcube-godot
```

The main menu opens. Choose **PLAY** → game mode, map, primary weapon, bot count (0–10),
bot skill, score limit, time limit → **START MATCH**. Press **Esc** to pause.

## Automated checks

```sh
/home/mohd/.local/bin/godot --headless --path /home/mohd/Work/assaultcube-godot \
  --fixed-fps 60 -- --autotest
```

The headless test suite (`scripts/tests/test_runner.gd`) prints `[PASS]` / `[FAIL]` per
check, then `AUTOTEST PASSED: N/N` and exits with code 0 when all checks pass.
It covers data tables, maps/navigation, all 9 weapons, reload/switch, armour math, pickups,
grenades, all 14 modes, flags (CTF/HTF/KTF), round modes, time limits, bot AI, UI, pause,
settings save/load, assets/licenses and the network stub.

Optional screenshot helper (needs a display; writes PNGs and quits):

```sh
/home/mohd/.local/bin/godot --path /home/mohd/Work/assaultcube-godot \
  --resolution 1280x720 -- --capture --capture-dir=/tmp/acshots
```

## What is in the game

### Weapons (AC stats)

| Slot | Weapon | Damage | Mag | Reserve | Fire delay | Reload | Notes |
|---|---|---|---|---|---|---|---|
| 1 | MTP-57 AR (assault) | 22 | 20 | 40 / 60 | 0.12 s | 2.0 s | automatic, spread bloom |
| 1 | TMP-M&A CB (carbine) | 60 | 10 | 20 / 30 | 0.72 s | 1.8 s | semi-auto, accurate |
| 1 | V-19 CS (shotgun) | 12 × 6.5 | 7 | 21 / 35 | 0.88 s | 2.4 s | close-range bonus, falloff |
| 1 | A-ARD/10 (subgun) | 16 | 30 | 60 / 90 | 0.08 s | 1.65 s | automatic, spread grows |
| 1 | AD-81 SR (sniper) | 82 (×3 head) | 5 | 15 / 25 | 1.50 s | 1.95 s | RMB scope, narrows spread |
| 2 | Pistol | 18 | 10 | 50 / 90 | 0.16 s | 1.4 s | semi-auto; becomes akimbo when active |
| 2 | Akimbo (powerup, 25 s) | 18 | 20 | 0 / 100 | 0.08 s | 1.4 s | automatic, replaces pistol |
| 3 | Grenade | 200 max, 10 m radius | – | pickups | 0.65 s | – | physics bounce, 2 s fuse, self-kill under 2 m |
| 4 | Knife | 50 | – | – | 0.50 s | – | melee 2.2 m, gib kill |

Weapon slots follow AC: `1` primary (assault/carbine/shotgun/subgun/sniper; pistol in
Pistol Frenzy; sniper in OSOK; knife in Last Swiss Standing), `2` pistol/akimbo, `3`
grenades, `4` knife, `Q` last weapon, mouse wheel cycles. `R` reloads, `G` throws a quick
grenade. Switching takes 0.22 s; reloading blocks fire and switch. An empty mag clicks and
auto-reloads when the option is on.

### Combat rules

- Health 100, armour 0–100. Armour uses the AC tiered formula (≤25: 16 %, ≤50: 17/25 − 1,
  >50: 4/25 + 25 of the damage), loses the absorbed points, and piercing reduces the
  protected part (knife 100 %, sniper 95 %, grenade 50 %, others 0 %).
- Headshots are ×3 for the sniper (gib on kill); knife kills gib too.
- No friendly fire in team modes: bullets and melee pass through teammates.
- Spawn protection lasts 1.5 s. Non-round modes respawn after 2.5 s.
- Recoil kicks the camera per shot and recovers; spread cones and dynamic bloom apply.
- Spawn state follows AC: OSOK health 1; Survivor 100 armour + 2 grenades; no-items modes
  have no pickups; Pistol Frenzy has no primary.

### Game modes (14)

| id | Mode | Teams | Scoring |
|---|---|---|---|
| dm | Deathmatch | FFA | frags, 20 |
| tdm | Team Deathmatch | CLA / RVSF | team frags, 20 |
| surv | Survivor | FFA | rounds, 5 (no items, 100 armour + 2 grenades) |
| tsurv | Team Survivor | teams | rounds, 5 |
| ctf | Capture the Flag | teams | captures, 5 |
| pf / tpf | Pistol Frenzy | FFA / teams | frags, 20 |
| lss / tlss | Last Swiss Standing | FFA / teams | rounds, 5, knife only, no items |
| osok / tosok | One Shot One Kill | FFA / teams | frags, 20, sniper + knife, health 1 |
| htf | Hunt the Flag | teams | hunts, 10 |
| ktf / tktf | Keep the Flag | FFA / teams | holds, 10 |

Round modes have a 60 s round cap, a 3 s intermission and no respawn between rounds.
Flag modes use the AC rules: CTF needs your own flag at home to capture, dropped flags
return after 30 s; HTF gives one player the flag to protect while the enemy hunts the
dropped flag; KTF swaps one carryable flag between players, and holding it for 15 s scores.

### Bots

- 5 skill levels (Best, Good, Medium, Worse, Bad) map AC bot traits: reaction time, aim
  speed/error, attack delay, FOV, detect distance, hearing, aggression and grenade chance.
- AStar3D navigation on a walkable grid, LOS checks, enemy scan, hearing, last-attacker
  memory, strafing at preferred weapon range, reload/weapon fallback, grenade tosses,
  pickup seeking, flag objectives and unstuck movement.
- Procedural team-coloured body, name tag and health bar; they fight each other in FFA.

### Arenas

3 original grid arenas built in code with AStar3D navigation, cover blocks, elevated
platforms, ramps, spawns, flag bases and pickups: **Godot Arena**, **Godot Depot**,
**Godot Dunes**. Pickups: health, armour, helmet, clips, ammo, grenade and akimbo; they
respawn 15 s after pickup.

### HUD, menus, settings, audio

- **Main menu**: AC startscreen logo, Play, Settings, Controls, Credits, Quit.
- **Play page**: mode, map, primary weapon, bots, bot skill, score limit, time limit.
- **Settings** (saved to `user://settings.cfg`): player name, mouse sensitivity, FOV,
  master/SFX volume, crosshair (12 AC crosshairs with preview), show FPS, invert Y,
  auto-reload, default primary.
- **HUD**: crosshair with dark outline, hit marker, damage vignette, health/armour bars,
  weapon/ammo/grenades/akimbo timer/reload bar, mode/timer/score, round banner, flag
  status, kill feed, announcements, respawn countdown, FPS, Tab scoreboard, sniper scope
  overlay.
- **Pause** (Esc): Resume, Restart Match, Quit to Menu. **Match over**: victory / defeat /
  draw, standings with score, kills, deaths, accuracy; Rematch or Main Menu.
- **Audio**: AC `.ogg` sounds for weapons, player and misc events through pooled 2D/3D
  players, Master and SFX volumes.

## Controls

| Action | Binding |
|---|---|
| Move | W A S D or arrow keys |
| Look | Mouse |
| Jump | Space |
| Crouch | Ctrl, C or Shift |
| Fire | Left mouse button |
| Scope (sniper) | Right mouse button |
| Reload | R |
| Weapons | 1 primary, 2 pistol/akimbo, 3 grenade, 4 knife |
| Last weapon / cycle | Q / mouse wheel |
| Quick grenade | G |
| Scoreboard | Tab (hold) |
| Pause | Esc |
| Menu click / release mouse | Mouse left (in menus) |

## Project layout

```
assaultcube-godot/
  project.godot                  # Godot 4.8 project, autoloads Game, Sfx, Net
  scenes/main.tscn               # single root scene; everything else is built in code
  scripts/
    main.gd                      # match lifecycle, teams, spawns, rounds, scoring, pause
    autoload/game_manager.gd     # Game: state, settings, input map, shared match refs
    autoload/audio_manager.gd    # Sfx: sound pools, buses, volumes
    autoload/net_manager.gd      # Net: phase-2 hooks, offline stub
    data/{weapons,modes,bot_skills,maps}.gd
    world/{arena,flags,pickup,effects,fx,materials}.gd
    weapons/{viewmodel,projectile}.gd
    entities/{combatant,player,bot}.gd
    ui/{ui_theme,main_menu,hud,pause_menu,match_over}.gd
    tests/{test_runner,capture_runner}.gd   # --autotest and --capture helpers
  assets/                        # audio, crosshairs, textures, misc (see CREDITS.md)
  licenses/                      # original AC license and credit texts
  GAME_PLAN.md                   # full-conversion design plan
  README.md / CREDITS.md
```

## Known gaps and differences from AC

- **Networking**: offline single-player only. `Net` (host/join/status) is a documented
  stub with phase-2 hooks; it is never used by the offline game.
- **Maps**: 3 original grid arenas, not the AC `.cgz` maps. No CGZ loader and no map editor.
- **Models**: AC `.md2`/`.md3` models are not imported. Viewmodels and bot bodies are
  procedural primitives built in code.
- **Other AC content**: only redistributable/CC files are copied (audio, 12 crosshairs,
  `scope.png`, `startscreen.png`, `muzzleflash.jpg`, two wall textures). AC textures whose
  licenses forbid copying outside the original package, sounds/music with non-free
  licenses (e.g. the AC soundtrack) are not included. Other surfaces use procedural
  materials.
- **Approximations**: shotgun pellets, recoil/bloom, knife rays, bot aim/pathing and flag AI
  are AC-like but not identical to the C++ code. Damage/armour, weapon stats, ammo tables,
  spawn state, mode rules and bot skill values come from the AC source.
- **14 modes** are implemented (see table). AC's full 1:1 feel, demo recording, server
  browser, master server and map editor are out of scope for this build.

## Licenses

AssaultCube and Cube engine code are free software under the zlib-like Cube license; bundled
assets keep their original licenses (CC BY-SA, CC BY-NC-SA, CC BY, GPL for a few sounds).
Read [CREDITS.md](CREDITS.md) and the files in `licenses/`, `assets/crosshairs/license.txt`
and `assets/misc/license.txt` before you reuse anything from this folder.
