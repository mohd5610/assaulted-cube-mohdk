# AssaultCube → Godot 4 — Full Conversion Plan (GDScript)

## 1. Goal
Remake the core AssaultCube (AC 1.3) single-player experience in Godot 4.8 with **GDScript only**:
all AC weapons, all bot-playable game modes, AC movement/shooting/damage rules, bots with AC skill
levels, pickups, flags, HUD, menus, settings and audio. Single-player + bots must be fully playable.
Networking is a documented phase-2 extension and never blocks the offline game.

Reference source (read-only): `/tmp/ac-godot-src/AC-master` (extracted from `/mnt/storage/AC-master.zip`).
Key files used: `source/src/server.h` (gun/ammo tables), `source/src/weapon.cpp` (fire/reload/spread),
`source/src/entity.h` (damage/armour/spawn state), `source/src/protocol.h` (game modes),
`source/src/server.cpp` (flag logic), `source/src/bot/botmanager.cpp` (5 skill levels),
`config/resetbinds.cfg` (default binds), `docs/package_copyrights.txt` + package licenses.

## 2. Run
- Godot 4.8: `/home/mohd/.local/bin/godot --path /home/mohd/Work/assaultcube-godot`
- First-time import (only needed after adding assets): `godot --headless --path . --import`
- Automated headless checks: `godot --headless --path . --fixed-fps 60 -- --autotest`
- No addons, no services, no build step.

## 3. Architecture (all gameplay built in GDScript)
```
assaultcube-godot/
  project.godot
  scenes/main.tscn                 # single root scene; everything else is built in code
  scripts/
    autoload/game_manager.gd       # "Game": state machine, settings, input map, shared match refs
    autoload/audio_manager.gd      # "Sfx": 2D/3D sound pools, buses, volume
    autoload/net_manager.gd        # "Net": phase-2 ENet hooks (offline stub)
    data/weapons.gd                # 9 AC weapons: exact AC-style stats, ammo tables, selection rules
    data/modes.gd                  # 14 single-player modes (FFA + team variants)
    data/bot_skills.gd             # Best / Good / Medium / Worse / Bad skills (from AC botmanager)
    data/maps.gd                   # 3 grid arenas (ASCII layout + pickups) with nav data
    world/materials.gd             # procedural textures + CC textures from AC packages
    world/arena.gd                 # builds map meshes/collision/lights + AStar3D navigation
    world/pickup.gd                # health, armour, helmet, clips, ammo, grenade, akimbo
    world/flags.gd                 # CTF / HTF / KTF flag state machines + bot objectives
    world/effects.gd               # tracers, muzzle flashes, impacts, blood, explosions
    world/fx.gd                    # short-lived visual effect node
    weapons/projectile.gd          # grenade RigidBody3D physics + radial damage
    weapons/viewmodel.gd           # procedural first-person weapon models + animation
    entities/combatant.gd          # shared health/armour/ammo/firing/reload/weapon logic
    entities/player.gd             # CharacterBody3D controller, camera, input, recoil, scope
    entities/bot.gd                # CharacterBody3D bot: FSM, pathing, aim, fire, objectives
    ui/ui_theme.gd                 # palette + stylebox/button/label helpers
    ui/main_menu.gd                # main/play/settings/controls/credits pages
    ui/hud.gd                      # crosshair, health/ammo, kill feed, flags, scoreboard, scope
    ui/pause_menu.gd               # resume / restart / quit to menu
    ui/match_over.gd               # winner, standings table, rematch / menu
    main.gd                        # match lifecycle, teams, spawns, rounds, scoring, pause
    tests/test_runner.gd           # automated headless acceptance tests (--autotest)
    tests/capture_runner.gd        # optional windowed screenshot helper (--capture)
  assets/
    audio/{weapon,player,misc}/*.ogg
    crosshairs/*.png + license.txt
    misc/{scope.png,startscreen.png,muzzleflash.jpg}
    textures/{stonewall_4.jpg,new_bricks_3.jpg} + licenses
  licenses/                        # AC source + package license/credit files
  README.md / CREDITS.md / GAME_PLAN.md
```
Rules: `class_name` data/entity classes; autoloads for global state; world root is `PROCESS_MODE_PAUSABLE`
while `Main` + UI are `PROCESS_MODE_ALWAYS` so pause works with `get_tree().paused`.

## 4. Weapons (AC enum: knife, pistol, carbine, shotgun, subgun, sniper, assault, grenade, akimbo)
Stats taken from `server.h` `guns[]`/`ammostats[]`. One unit = 1 m.

| # | Weapon | Damage | Mag | Reserve (start/max) | Delay | Reload | Spread | Auto | Special |
|---|---|---|---|---|---|---|---|---|---|
| 0 | Knife | 50 | – | – | 0.50 s | – | melee 2.2 m | no | gib kill, 3 forgiving rays |
| 1 | Pistol | 18 | 10 | 50 / 90 | 0.16 s | 1.4 s | 5.0° | no | hitscan |
| 2 | Carbine (TMP-M&A CB) | 60 | 10 | 20 / 30 | 0.72 s | 1.8 s | 1.0° | no | semi rifle |
| 3 | Shotgun (V-19 CS) | 6.5×12 pellets | 7 | 21 / 35 | 0.88 s | 2.4 s | 5.0° | no | close-range bonus, falloff |
| 4 | SMG (A-ARD/10) | 16 | 30 | 60 / 90 | 0.08 s | 1.65 s | 4.0°→6.5° | yes | sustained spread |
| 5 | Sniper (AD-81 SR) | 82 (×3 head) | 5 | 15 / 25 | 1.50 s | 1.95 s | 4.5° / 0.03° scoped | no | scope (RMB), gib on headshot |
| 6 | Assault (MTP-57 AR) | 22 | 20 | 40 / 60 | 0.12 s | 2.0 s | 1.8°+bloom | yes | default primary |
| 7 | Grenade | 200 radial | 3 | pickups | 0.65 s | – | 10 m radius | – | cook + throw, 2 s fuse, bounce |
| 8 | Akimbo | 18 | 20 | 0 / 100 | 0.08 s | 1.4 s | 5.0° | yes | powerup 25 s, substitutes pistol |

Selection follows AC: `1` primary (assault/carbine/shotgun/smg/sniper chosen; pistol in PF; sniper in OSOK;
knife in LSS), `2` pistol→akimbo when active, `3` grenades, `4` knife, `Q` last weapon, wheel cycles,
`R` reload, `G` quick grenade. Switching blocks fire for 0.22 s; reload blocks switch/fire; mode rules
hide unavailable slots. Empty mag → click + auto-reload (option).

## 5. Combat rules (from `entity.h` / `weapon.cpp`)
- Health 100, armour 0–100. Armour absorbs AC tiered % (≤25: 16%, ≤50: 17/25−1, >50: 4/25+25),
  armour loses the absorbed points. Grenade suicide sets lethal damage.
- Headshot zone = above 88% of eye height; sniper headshot ×3 + gib; knife gib.
- Team modes: no friendly fire (bullets pass through teammates). Spawn protection 1.5 s.
- Recoil: per-shot camera kick (gun.recoil) recovering over time; spread cone + dynamic bloom.
- Hitscan: physics ray (world + combatants), teammate pass-through, impact traces and effects.
- Grenade: RigidBody3D bounce, 2 s fuse minus cook time, radial linear falloff over 10 m, self-damage.
- Spawn state (AC): `ammo = start - magsize`, `mag = magsize`; OSOK health = 1; Survivor armour = 100 +
  2 grenades; LSS knife only; PF no primary; no-items modes remove pickups.

## 6. Game modes (`Modes` data, single-player vs bots)
| id | Name | Teams | Rules | Score limit | Match ends by |
|---|---|---|---|---|---|
| dm | Deathmatch | FFA | all guns, pickups | 20 frags | frags / 10 min |
| tdm | Team Deathmatch | CLA/RVSF | no FF | 20 frags | team frags / 10 min |
| surv | Survivor | FFA | rounds, no items, 100 armour + 2 nades | 5 rounds | round wins |
| tsurv | Team Survivor | teams | same, team survives | 5 rounds | round wins |
| ctf | Capture the Flag | teams | steal enemy flag → own base while own flag home; drops return in 30 s | 5 captures | captures / 10 min |
| pf / tpf | Pistol Frenzy | FFA / teams | no primary, pistol/akimbo/knife/grenade | 20 frags | frags / 10 min |
| lss / tlss | Last Swiss Standing | FFA / teams | knife only, no items, rounds | 5 rounds | round wins |
| osok / tosok | One Shot One Kill | FFA / teams | sniper+knife, health 1, no items | 20 frags | frags / 10 min |
| htf | Hunt the Flag | teams | VIP holds own flag, enemy hunts dropped flag; auto-assign every 6 s | 10 hunts | hunts / 10 min |
| ktf / tktf | Keep the Flag | FFA / teams | steal active flag, hold 15 s to score; flags swap | 10 holds | holds / 10 min |

Round modes: 60 s round cap (resolved by alive count; FFA draw if everyone is dead), 3 s intermission;
dead players wait for the next round. Non-round modes respawn after 2.5 s at the spawn point farthest from enemies.

## 7. Bots (`bot.gd`)
- CharacterBody3D with procedural body (team-coloured torso/head/legs, weapon, Label3D name, health bar).
- Navigation: AStar3D grid graph built by `Arena` from walkable cells; direct movement when line-of-sight
  to goal; path is recomputed periodically or when the goal changes; stuck detection with strafe/jump recovery.
- Perception: periodic enemy scan using FOV, always-detect radius, hearing/last-attacker memory, world
  raycast LOS; reaction delay before firing.
- Combat: skill-based turn speed, aim error wobble, aim at eye/chest, strafe/circle, weapon-range
  preferred distances, reload at empty/quiet, weapon fallback (primary → pistol → knife), grenades
  with ballistic toss at 8–24 m. Bot spread multiplier per skill.
- 5 skills (Best, Good, Medium, Worse, Bad) map AC's reaction, aim speed/offset, attack delay, FOV,
  detect distance, prediction, circle-strafe and item-search traits.
- Objectives: FlagManager supplies mode goals (steal/carry/chase/return/grab/hold); pickups are sought
  when hurt/low on ammo; otherwise patrol. Bots fight each other in FFA and enemy team in team modes.
- Death: hide body, drop carried flag, feed event, respawn via Main (or wait for next round).

## 8. HUD / UI / Settings
- Main menu: AC startscreen banner, Play / Settings / Controls / Credits / Quit.
- Play page: mode (14), map (3), primary weapon, bots 0–10, bot skill, score limit, time limit.
- Settings (saved to `user://settings.cfg`): player name, mouse sensitivity, FOV, master/SFX volume,
  crosshair (AC PNG list with preview), show FPS, invert Y, auto-reload.
- HUD: AC crosshair PNG, hit marker, damage vignette, health/armour bars, ammo mag/reserve, weapon
  name, grenade count, akimbo timer, reload bar, mode/timer/team scores, round info, flag status,
  kill feed, announcements, respawn countdown, FPS, Tab scoreboard, sniper scope overlay (`scope.png`).
- Pause (Esc): Resume, Restart Match, Quit to Menu. Match over: Victory/Defeat/Draw, standings table,
  K/D/accuracy, Rematch / Main Menu.

## 9. Asset reuse (copied from `packages/`, credits in CREDITS.md)
| Source | Destination | Use |
|---|---|---|
| `audio/weapon/*.ogg` (23 files) | `assets/audio/weapon/` | fire, reload, empty, knife, grenade, ricochet |
| `audio/player/*.ogg` (18) | `assets/audio/player/` | footsteps, jump, land, pain, die |
| `audio/misc/*.ogg` (12) | `assets/audio/misc/` | pickups, change gun, menu click, headshot tick |
| `crosshairs/*.png` + license | `assets/crosshairs/` | HUD crosshairs (CC BY-SA 2.0) |
| `misc/scope.png` | `assets/misc/` | sniper scope overlay (free use, Antiklimax) |
| `misc/startscreen.png` | `assets/misc/` | menu logo banner (CC BY-NC-SA 3.0) |
| `misc/muzzleflash.jpg` | `assets/misc/` | muzzle flash quad |
| `textures/openfootage/stonewall_4.jpg` | `assets/textures/` | arena walls (CC BY 3.0 AT) |
| `textures/jamz/new_bricks_3.jpg` | `assets/textures/` | depot walls (CC BY-SA 3.0) |
| License/credit texts | `licenses/` | attribution preservation |
Not copied: `.md2/.md3` models (stock Godot 4 importer unsupported → procedural viewmodels/bodies),
most AC textures (per-folder licenses forbid redistribution outside an unmodified AC package → procedural
materials generated at runtime), soundtracks (non-free licenses).

## 10. Networking (phase 2 — hooks only)
`Net` autoload documents ENetMultiplayerPeer setup, authoritative hit validation, snapshot/RPC layout
and the exact call sites where local events would become RPCs (`Combatant._do_fire`,
`Combatant.take_damage`, `Main._on_combatant_died`, `FlagManager`, pickups, spawn/round flow).
Single-player never touches it.

## 11. Milestones
- M1 Data + world: weapons/modes/skills/maps data, arena builder, navigation, materials. ✔
- M2 Combatant core: movement, weapons, reload, spread/recoil, damage/armour, grenades. ✔
- M3 Bots: perception, aiming, pathing, combat, objectives, pickups, skills. ✔
- M4 Modes + match flow: teams, scoring, rounds, flags (CTF/HTF/KTF), respawns, win/lose. ✔
- M5 UI/UX: menus, settings, HUD, scoreboard, pause, match-over, audio. ✔
- M6 Assets + docs + automated headless tests + visual check. ✔

## 12. Acceptance checks
1. Project imports and runs with no script parse/load errors.
2. All 9 weapons fire, consume ammo, reload, switch, and obey mode restrictions.
3. Bots spawn, see, move, shoot, kill, die, respawn; team modes have no friendly fire.
4. Pickups apply effects and respawn; mode no-item rules respected.
5. Grenade bounces, explodes, deals falloff damage and self-damage.
6. Every mode starts cleanly, scores correctly, and ends; round modes advance rounds.
7. Flag rules work for CTF, HTF, KTF and bots pursue objectives.
8. HUD, menus, settings persistence, pause, match-over and rematch flows work.
9. No missing-resource errors; CREDITS/README/licenses present.
10. Headless test suite (`-- --autotest`) passes; windowed screenshot reviewed if display available.
