# AssaultCube Authenticity Pass — Status

Godot 4.8 project recreating original AssaultCube (AC 1.3 source in
`mohdk rea games/mohdk assaultcube/source/AC-master/source/src`).
Rule: **authenticity comes before feature count**. Values below were ported
from the AC source, not guessed.

## Verified by running the game

Checked with real windowed renders (`tools/shot.tscn` -> 1280x720 SubViewport
screenshots) and a headless play-path test (`tools/test_play.tscn`).

- Maps: `ac_desert` and `ac_douze` load from original `.acmap` + `.light`.
  Geometry, textures, skies (panorama), fog and cell light are baked like AC.
- Mapmodels: MD3 loaded, positioned, scaled (1/16 of loader units x
  `mdlscale/100`), rotated per entity attributes. Skins resolve through
  `md3.cfg` `md3skin` rules for all 15 mapmodels used in `ac_desert`.
- Pickups: all 7 item MD3s load (including `nade/nade.jpg`), spin/bob like
  `renderent()`, collect and respawn. Pickup distance now matches
  `checkitems()`: player feet vs `(item.x, item.y, floor + attr1/10)` < 2.5.
- Weapons/viewmodel: original MD3 weapons, AC camera transform, hand skin,
  fitted to the bottom-right like the reference screenshot. Viewmodel is
  un-mirrored in camera space.
- Player: AC yaw/pitch, movement constants, 200 Hz ticks, recoil (reI/reB/reM),
  spread growth, reload, weapon switching, crouch/jump.
- Bots: MD2 player model with CLA/RVSF team skins, walk toward the player,
  shoot (assault, 22 dmg / 120 ms), can kill the player.
- Combat test result (headless, real attack path): 5 assault hits
  (22 dmg each) -> bot dies, `player_score` +1, kill message
  `you shredded Diesel`. Bot kill gives `you were shredded by Brick` and
  `bot_score` +1.
- Pickup test result: health pickup at 50 hp -> 83 hp (AC +33) and item
  deactivates.
- HUD: health/armour/weapon/grenade icons + digit textures, crosshair, radar
  (generated cell-colour map, mask, compass base + rotating N/E/S/W rose,
  green player arrow), kill messages, damage flash, pause and end panels,
  TAB scoreboard.

## Known differences / not done yet

- Radar map is generated from cell light x average floor texture; AC ships a
  hand-made preview image, so colours and brightness differ slightly.
- Sky/fog looks close but not pixel-identical to the reference capture
  (different viewpoint in `ac_desert`).
- The original reference screenshot was not reproduced from the exact same
  position, so a pixel-diff comparison was not done.
- Grenades, gib bodies, bullet holes and dynamic lights are not rendered.
- Bots are simplified: no bot-vs-bot fights, no pathfinding around the whole
  map (simple LOS chase/strafe/wander), fixed assault rifle.
- Mapmodels are static (MD3 frame 0 only); no MD3 animations.
- Viewmodel FOV/z-offset is approximated (AC uses a separate 75° HUD camera
  with z*0.5 and near 0.3).
- Pickup/items model offsets are approximated from MD3 bounds.
- No depth-sorted item offsets in doors (AC entity clipping nuances).
- 3D pickup/item render scale uses mdlscale default 100 (no md3.cfg override
  copied for pickups), which looks close at 1/16.

## Dev tools (not gameplay)

- `tools/shot.tscn` + `shot_driver.gd`: screenshot driver.
  `godot --path . res://tools/shot.tscn -- --map=ac_desert --out=/tmp/x.png --wait=4 [--cell=x,y --yaw=deg --pitch=deg --bots=N --size=1280x720]`
- `tools/test_play.tscn`: headless combat/pickup check.
- `tools/md3_bounds.gd`, `dbg_pickup.gd`, `dbg_skins.gd`, `dbg_spawns.gd`,
  `dump_radar.gd`, `dbg_mm.gd`: model/map inspection helpers.
- `tools/bake_light.py`: light baker from AC source data.

## Personal backup

Pre-pass copy: `../backup_pre_authenticity_2026-12-22/`.
