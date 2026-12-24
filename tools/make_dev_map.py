#!/usr/bin/env python3
"""Build the temporary development map `dev_test_map` (ACMP v10 .acmap + .light) and its
simple flat-color textures. The output is a normal map in `assets/maps/` that the existing
ACMap loader and WorldBuilder read without any change to the map format.

Run from the project root:  python3 tools/make_dev_map.py

Layout (sfactor 7 = 128 x 128 cells):
  - Solid rock outside the arena; arena interior is cells 16..111 (96 x 96 cells).
  - Flat floor at z=0, ceiling at z=16.
  - 8 PLAYERSTART entities: 4 CLA (team 0) on the west side facing east,
    4 RVSF (team 1) on the east side facing west.
  - Central raised platform (floor z=2) with a solid pillar, 4 low cover boxes (z=2),
    2 tall solid walls and 2 solid pillars.
  - A few pickups: 2 ammo, 2 health, clips, grenade, helmet, armour, akimbo.
  - Uniform neutral light (baked .light file, all cells 128 = white).
"""
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
MAP_PATH = ROOT / "assets" / "maps" / "dev_test_map.acmap"
LIGHT_PATH = ROOT / "assets" / "maps" / "dev_test_map.light"
TEX_DIR = ROOT / "assets" / "textures" / "dev_test_map"

SFACTOR = 7
SSIZE = 1 << SFACTOR
ARENA_MIN = 16
ARENA_MAX = 111  # inclusive
CEIL = 16
LIGHT_LEVEL = 128

# Texture slots (0 is reserved: ACMap/WorldBuilder never draw slot 0).
SLOT_FLOOR = 1
SLOT_WALL = 2
SLOT_CEIL = 3
SLOT_BOX = 4
TEXTURES = [
    "dev_test_map/wall.png",     # 0 reserved (not drawn)
    "dev_test_map/floor.png",    # 1
    "dev_test_map/wall.png",     # 2
    "dev_test_map/ceiling.png",  # 3
    "dev_test_map/box.png",      # 4
]

# Entity types (entity.h / ac_map.gd).
ENT_PLAYERSTART = 2
ENT_CLIPS = 3
ENT_AMMO = 4
ENT_GRENADE = 5
ENT_HEALTH = 6
ENT_HELMET = 7
ENT_ARMOUR = 8
ENT_AKIMBO = 9

# Obstacles as inclusive cell rectangles.
PLATFORM = (58, 58, 69, 69)      # raised floor z=2
PLATFORM_PILLAR = (63, 63, 64, 64)  # solid inside the platform
LOW_BOXES = [
    (36, 36, 39, 39),
    (88, 36, 91, 39),
    (36, 88, 39, 91),
    (88, 88, 91, 91),
]
TALL_WALLS = [
    (48, 88, 57, 89),   # north wall
    (70, 38, 79, 39),   # south wall
]
TALL_PILLARS = [
    (44, 56, 45, 57),
    (82, 70, 83, 71),
]

# Spawns: (x, y, yaw_degrees, team). yaw: 90 = +x (east), 270 = -x (west).
SPAWNS = [
    (24, 32, 90.0, 0), (24, 48, 90.0, 0), (24, 64, 90.0, 0), (24, 80, 90.0, 0),
    (104, 32, 270.0, 1), (104, 48, 270.0, 1), (104, 64, 270.0, 1), (104, 80, 270.0, 1),
]

# Pickups: (type, x, y). One per tuple; all on open floor except akimbo on a low box.
ITEMS = [
    (ENT_AMMO, 40, 64),
    (ENT_AMMO, 88, 64),
    (ENT_HEALTH, 64, 40),
    (ENT_HEALTH, 64, 88),
    (ENT_CLIPS, 44, 44),
    (ENT_GRENADE, 64, 52),
    (ENT_HELMET, 100, 44),
    (ENT_ARMOUR, 100, 84),
    (ENT_AKIMBO, 37, 37),
]

CELL_SOLID = 0
CELL_SPACE = 4

BOX_H = 2


def in_rect(x, y, r):
    return r[0] <= x <= r[2] and r[1] <= y <= r[3]


def cell_at(x, y):
    """Return (kind, floor_height, wall_tex, floor_tex, ceil_tex) for one cell."""
    if x < ARENA_MIN or x > ARENA_MAX or y < ARENA_MIN or y > ARENA_MAX:
        return (CELL_SOLID, 0, SLOT_WALL, SLOT_WALL, SLOT_WALL)
    if in_rect(x, y, PLATFORM_PILLAR):
        return (CELL_SOLID, 0, SLOT_WALL, SLOT_WALL, SLOT_WALL)
    for r in TALL_WALLS + TALL_PILLARS:
        if in_rect(x, y, r):
            return (CELL_SOLID, 0, SLOT_WALL, SLOT_WALL, SLOT_WALL)
    if in_rect(x, y, PLATFORM):
        return (CELL_SPACE, 2, SLOT_BOX, SLOT_BOX, SLOT_CEIL)
    for r in LOW_BOXES:
        if in_rect(x, y, r):
            return (CELL_SPACE, BOX_H, SLOT_BOX, SLOT_BOX, SLOT_CEIL)
    return (CELL_SPACE, 0, SLOT_WALL, SLOT_FLOOR, SLOT_CEIL)


def cell_record(c):
    kind, fl, wt, ft, ct = c
    if kind == CELL_SOLID:
        # AC solid cube: type 0, wall texture, vdelta 0 (3 bytes).
        return bytes([0, wt, 0])
    # AC full cube: type, floor, ceil, wtex, ftex, ctex, vdelta, utex, tags (9 bytes).
    return bytes([CELL_SPACE, fl & 0xFF, CEIL & 0xFF, wt, ft, ct, 0, wt, 0])


def putuint(x):
    """AC worldio.cpp putuint (matched to ACMap._read_uint)."""
    if x < 0x80:
        return bytes([x])
    if x <= 0x4000 - 1:
        return bytes([(x & 0x7F) | 0x80, (x >> 7) + 1])
    raise ValueError("value too large for 2-byte AC uint")


def pack_entity(x, y, z, attr1, etype, attr2=0, attr3=0, attr4=0, attr5=0, attr6=0, attr7=0):
    a1 = attr1 & 0xFFFF
    return struct.pack("<hhhhBBBBhBB", x, y, z & 0xFFFF if z >= 0 else z, a1, etype, attr2, attr3, attr4, attr5, attr6 & 0xFF, attr7)


def build_config():
    lines = ["texturereset"]
    for t in TEXTURES:
        lines.append('texture 0 "%s"' % t)
    lines.append("fogcolour 0x606060")
    return "\n".join(lines) + "\n"


def build_map():
    entities = []
    for (x, y, yaw, team) in SPAWNS:
        entities.append(pack_entity(x, y, 0, int(round(yaw * 10.0)), ENT_PLAYERSTART, attr2=team))
    for (etype, x, y) in ITEMS:
        entities.append(pack_entity(x, y, 0, 0, etype))
    ents_blob = b"".join(entities)

    config = build_config().encode("utf-8")
    extra = putuint(len(config)) + putuint(5) + config  # flags type 5 = HX_CONFIG
    header_size = 980 + len(extra)

    hdr = bytearray(980)
    hdr[0:4] = b"ACMP"
    struct.pack_into("<iiii", hdr, 4, 10, header_size, SFACTOR, len(entities))
    title = b"Development Test Map"
    hdr[20:20 + len(title)] = title
    struct.pack_into("<i", hdr, 916, -100000)  # waterlevel: no water
    hdr[920:923] = bytes([0x14, 0x19, 0x14])
    struct.pack_into("<i", hdr, 928, 0x808080)  # ambient gray (used only without .light)
    struct.pack_into("<i", hdr, 932, 0)

    # RLE cube columns: index = y * SSIZE + x, same order as worldio.cpp rlencodecubes.
    records = []
    for y in range(SSIZE):
        for x in range(SSIZE):
            records.append(cell_record(cell_at(x, y)))
    cubes = bytearray()
    i = 0
    total = len(records)
    while i < total:
        rec = records[i]
        cubes += rec
        i += 1
        run = 0
        while i < total and run < 255 * 1000 and records[i] == rec:
            run += 1
            i += 1
        left = run
        while left > 0:
            c = min(255, left)
            cubes += bytes([255, c])
            left -= c

    with open(MAP_PATH, "wb") as f:
        f.write(bytes(hdr) + extra + ents_blob + bytes(cubes))
    with open(LIGHT_PATH, "wb") as f:
        n = SSIZE * SSIZE
        f.write(b"ACL1" + struct.pack("<i", SSIZE) + bytes([LIGHT_LEVEL]) * (n * 3))
    return len(entities), header_size, len(cubes)


def make_texture(name, base, line):
    size = 64
    cell = size // 2  # 32 px = 1 AC cell (TEX_SCALE = 32)
    im = Image.new("RGB", (size, size), base)
    px = im.load()
    for y in range(size):
        for x in range(size):
            if x % cell == 0 or y % cell == 0:
                px[x, y] = line
            elif (x // cell + y // cell) % 2 == 1:
                px[x, y] = tuple(max(0, min(255, v - 4)) for v in base)
    im.save(TEX_DIR / name)


def main():
    TEX_DIR.mkdir(parents=True, exist_ok=True)
    MAP_PATH.parent.mkdir(parents=True, exist_ok=True)
    make_texture("floor.png", (150, 150, 150), (118, 118, 118))
    make_texture("wall.png", (186, 186, 186), (148, 148, 148))
    make_texture("ceiling.png", (104, 104, 104), (84, 84, 84))
    make_texture("box.png", (188, 140, 78), (140, 100, 52))
    ne, hs, nc = build_map()
    print("dev_test_map: ssize=%d numents=%d header=%d cubes=%d bytes" % (SSIZE, ne, hs, nc))
    print("  map:", MAP_PATH)
    print("  light:", LIGHT_PATH)


if __name__ == "__main__":
    main()
