# Credits and Licenses

This folder is an unofficial, non-commercial fan remake of **AssaultCube 1.3** written from
scratch in GDScript for Godot 4. Game code in `scripts/` is new work; the original game
design, source code, audio, images and names belong to the AssaultCube authors and their
contributors.

## AssaultCube (original game)

- AssaultCube 1.3 by the AssaultCube team and contributors — https://assault.cubers.net
  Authors and history: `licenses/AssaultCube_README.txt`. The in-game AC "about" menu lists
  individual contributors.
- AssaultCube source code is mainly based on the **Cube** game/engine and uses the same
  zlib-like Cube license (see `licenses/` for the Cube engine readme), with code from
  **pCube** (Cube pro mod) and **Sauerbraten** (Cube successor).
- Cube engine authors: Wouter "Aardappel" van Oortmerssen, Lee "Eihrul" Salzman and others
  — http://www.cubeengine.com
- pCube authors: Adrian "driAn" Henke and others — http://p.cubers.net
- Sauerbraten authors: Wouter "Aardappel" van Oortmerssen, Lee "Eihrul" Salzman,
  Mike "Gilt" Dysart and others — http://www.sauerbraten.org
- **Cube Bot** ("Cube with Bots" 0.32) by Rick Helmus — bot behavior reference
  (`licenses/cube_bot-readme.txt`).

## Reused assets copied into `assets/`

| Asset | Files | Author / source | License |
|---|---|---|---|
| Weapon sounds | `audio/weapon/*.ogg` | Recorded by Markus "makkE" Bekel; `ric*.ogg` ricochets from OpenArena | AC package license; `ric*` GPL v2 (see `licenses/package_copyrights.txt`) |
| Player sounds | `audio/player/*.ogg` | Markus "makkE" Bekel and AC contributors (samples gathered by MitaMAN) | AC package license; per-file notes in `licenses/audio/` |
| Misc sounds | `audio/misc/*.ogg` | Markus "makkE" Bekel and AC contributors | AC package license; per-file notes in `licenses/audio/` |
| Crosshairs (12 PNGs) | `crosshairs/*.png` | Markus "makkE" Bekel (`cube`, `default`, `dot`, `dot_wide`, `red_dot`, `star`, `teammate`, `wide`, `x-dot`); Christopher "Topher" Crossen, Death Illustrated (`lines`, `tri`, `tri_dot`, `o`, `o_dot`, `o_x`) | CC Attribution-ShareAlike 2.0 — `assets/crosshairs/license.txt` |
| Scope overlay | `misc/scope.png` | Attila "Antiklimax" Feher | Free use granted by the author — `assets/misc/license.txt` |
| Startscreen logo | `misc/startscreen.png` | Gifted to Rabid Viper Productions by Lewis Communications; adapted by the AC team | CC Attribution-NonCommercial-ShareAlike 3.0 with origin clause — `assets/misc/license.txt` |
| Muzzle flash | `misc/muzzleflash.jpg` | Markus "makkE" Bekel | AC package license (`assets/misc/license.txt`) |
| Stone wall texture | `textures/stonewall_4.jpg` | Markus "openfootage.net" Huber, modified by Alejandro "Toca" | CC Attribution 3.0 Austria with additional clauses — `licenses/openfootage_license.txt` |
| Brick wall texture | `textures/new_bricks_3.jpg` | James "jamz" Harris | CC Attribution-ShareAlike 3.0 Unported — `licenses/jamz_license.txt` |

All original license and credit texts are kept in `licenses/` (AssaultCube and Cube engine
readmes, Cube Bot readme, `package_copyrights.txt`, texture licenses and per-sound notes in
`licenses/audio/`).

## Not copied

To respect the original licenses, this remake does **not** include:

- AC `.md2`/`.md3` models (replaced by procedural viewmodels and bot bodies)
- AC maps (`.cgz`) and the map editor data
- Most AC textures (folders whose license allows use only inside an unmodified AssaultCube
  package); these surfaces use procedural materials
- The AssaultCube soundtrack and other non-free audio

## Notes on modifications

- `startscreen.png` is shown cropped to the logo area and used as the menu banner.
- Crosshair PNGs are loaded at runtime and converted to alpha textures for the HUD; the
  original files are unchanged.
- Wall textures are applied to procedural box geometry.
- Sounds are played at altered pitch/volume by the game code.

## License of the new code

The new GDScript code and docs in this folder are provided for personal, non-commercial
use with the assets above. AssaultCube's code license is the zlib-like Cube license; any
reuse of the copied assets must follow the licenses listed here and in `licenses/`.
