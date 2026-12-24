# Assault Cube — Godot Edition (playable prototype)

Single-player deathmatch against bots on the real AssaultCube maps, in Godot 4.8.

## Run

From this folder:

```
godot --path .
```

Or open `project.godot` in Godot 4.8 and press F5.

## Controls

- **W A S D** move, **Space** jump, **Ctrl** or **C** crouch
- **Mouse** look, **LMB** fire, **RMB** toggle scope (sniper)
- **1** Assault, **2** Pistol, **3** Knife, **4** Carbine, **5** Shotgun, **6** SMG, **7** Sniper, **8** Akimbo
- **Q / E** or **mouse wheel** cycle weapons
- **R** reload, **Tab** hold for scoreboard, **Esc** pause

## What is in this version

- All 44 official AssaultCube maps with their geometry, textures, sky panoramas, fog colors and entity spawns (spawn points, pickups).
- AC-style movement (ground/air acceleration, crouch, stair stepping, jump) and hitscan weapons using AC damage, fire rate, reload, spread and sounds.
- 8 weapons: Assault, Pistol, Knife, Carbine, Shotgun, SMG, Sniper, Akimbo (unlocked by the akimbo pickup).
- Pickups from the map: health, helmet, kevlar/armour, pistol clips, ammo boxes, akimbo; they respawn after a delay.
- Bots with A* navigation on the map grid, line-of-sight combat, strafing and respawning. 2, 3, 4, 6 or 8 bots, difficulty Easy / Normal / Hard.
- Deathmatch to 20 frags (first to 20 wins), HUD with health/armour/ammo, dynamic crosshair and hitmarker, scope overlay, kill feed, pickup messages, scoreboard, death overlay, pause menu, victory/defeat screen.
- Main menu: map, bot count, difficulty, mouse sensitivity.

## Not in this version

Multiplayer, CTF / TOSOK / LSS modes, grenades, grenade launcher and minigun, team logic (bot teams are visual only), animated MD2/MD3 poses (player/bot models use a static pose with walk bob, weapon models are static), map editor.

## Assets and tooling

All maps, textures, sounds, weapon/pickup models and player models come from the local AssaultCube game packages.

`tools/convert_assets.py` produced `assets/` from `../game/packages`:
- `.cgz` maps were decompressed offline into raw `.acmap` files, because Godot's `FileAccess` cannot open AssaultCube's gzip `.cgz` files directly.
- Cubemap skies were stitched into 1024x512 panorama JPGs (`assets/skies/`).
- Textures, OGG sounds, MD3 weapon/pickup models and the MD2 player model were copied.
- `assets/misc/menu_logo.png` is cropped from `startscreen.png` to remove its "LOADING..." line.

If you export a standalone build, add `*.acmap`, `*.md3` and `*.md2` to the export preset's non-resource include filter (Export -> Resources -> Filters to export non-resource files), because the loaders read those files with `FileAccess`.
