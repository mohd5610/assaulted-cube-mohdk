#!/usr/bin/env python3
"""Bake AssaultCube cube lighting for every .acmap, ported from worldlight.cpp.

Output: assets/maps/<name>.light  = b"ACL1" + u32 ssize + r bytes + g bytes + b bytes
"""
import glob
import os
import random
import struct
import sys

PRECBITS = 12
PRECF = 4096.0
LIGHTSCALE = 4
GRAVITY = 20


def load_map(path):
    d = open(path, "rb").read()
    version = struct.unpack_from("<i", d, 4)[0]
    header_size, sfactor, numents = struct.unpack_from("<iii", d, 8)
    ambient = struct.unpack_from("<i", d, 928)[0] if len(d) >= 932 else 0
    ssize = 1 << sfactor
    n = ssize * ssize
    # solid grid: file type 0 and 253 are SOLID
    solid = bytearray(n)
    idx = 0
    p = header_size + numents * 16
    while idx < n and p < len(d):
        typ = d[p]
        p += 1
        if typ == 255:
            if p >= len(d):
                break
            cnt = d[p]
            p += 1
            if idx == 0:
                break
            fill = solid[idx - 1]
            for k in range(cnt):
                if idx >= n:
                    break
                solid[idx] = fill
                idx += 1
            continue
        if typ == 0:
            p += 2
            solid[idx] = 1
            idx += 1
            continue
        if typ == 254:
            # deprecated same-as-previous + light
            p += 2 if version > 2 else 0
            solid[idx] = solid[idx - 1] if idx else 1
            idx += 1
            continue
        # full sqr record: floor, ceil, wtex, ftex, ctex, vdelta, utex, tag
        if p + 8 > len(d):
            break
        p += 8
        solid[idx] = 1 if typ == 253 else 0
        idx += 1
    # entities: lights
    lights = []
    for i in range(numents):
        o = header_size + i * 16
        if o + 16 > len(d):
            break
        ex, ey, ez, a1 = struct.unpack_from("<hhhh", d, o)
        et = d[o + 8]
        a2, a3, a4 = d[o + 9], d[o + 10], d[o + 11]
        if et == 1:
            lights.append((ex, ey, max(0, a1 & 0xFFFF) if a1 < 0 else a1, a2, a3, a4))
    return ssize, solid, ambient, lights, numents, version


def calclight(ssize, solid, ambient, lights, numents):
    n = ssize * ssize
    r = bytearray(n)
    g = bytearray(n)
    b = bytearray(n)
    ar = (ambient >> 16) & 0xFF
    ag = (ambient >> 8) & 0xFF
    ab = ambient & 0xFF
    if not ar and not ag:
        if not ab:
            ab = 10
        ar = ag = ab
    r[:] = bytes([ar]) * n
    g[:] = bytes([ag]) * n
    b[:] = bytes([ab]) * n

    rng = random.Random((numents + 19) & 0xFFFFFFFF)

    def inb(x, y):
        return 0 <= x < ssize and 0 <= y < ssize

    def lightray(bx, by, lx0, ly0, reach, attr2, attr3, attr4, flicker):
        lx = lx0 + ((rng.randint(0, 20) - 10) * 0.1 if flicker else 0)
        ly = ly0 + ((rng.randint(0, 20) - 10) * 0.1 if flicker else 0)
        dx = bx - lx
        dy = by - ly
        dist = (dx * dx + dy * dy) ** 0.5
        if dist < 1.0:
            return
        steps = int(reach * reach * 1.6 / dist)
        if steps <= 0:
            return
        x = int(lx * PRECF)
        y = int(ly * PRECF)
        l = attr2 * 4096
        stepx = int(dx / steps * PRECF)
        stepy = int(dy / steps * PRECF)
        stepl = int(l / steps)
        colored = (attr3 or attr4) != 0
        if not colored:
            g3 = 0
            stepg = 0
            bb = 0
            stepb = 0
        else:
            g3 = attr3 * 4096
            stepg = int(g3 / steps)
            bb = attr4 * 4096
            stepb = int(bb / steps)
        l //= LIGHTSCALE
        stepl //= LIGHTSCALE
        g3 //= LIGHTSCALE
        stepg //= LIGHTSCALE
        bb //= LIGHTSCALE
        stepb //= LIGHTSCALE
        if flicker:
            if colored:
                lim = ((255 << PRECBITS) - (attr2 + attr3 + attr4) * 4096 // 3) >> (PRECBITS + 4)
            else:
                lim = ((255 << PRECBITS) - attr2 * 4096) >> (PRECBITS + 4)
            dimness = rng.randint(0, max(0, lim))
            x += stepx * dimness
            y += stepy * dimness
        cx = x >> PRECBITS
        cy = y >> PRECBITS
        if not inb(cx, cy):
            return
        if ambient > 0xFF or colored:
            for _ in range(steps):
                i = cy * ssize + cx
                lr = (l >> PRECBITS)
                if lr:
                    v = r[i] + lr
                    r[i] = 255 if v > 255 else v
                if colored:
                    lg = g3 >> PRECBITS
                    lb = bb >> PRECBITS
                    if lg:
                        v = g[i] + lg
                        g[i] = 255 if v > 255 else v
                    if lb:
                        v = b[i] + lb
                        b[i] = 255 if v > 255 else v
                else:
                    lg = l >> PRECBITS
                    if lg:
                        v = g[i] + lg
                        g[i] = 255 if v > 255 else v
                        v = b[i] + lg
                        b[i] = 255 if v > 255 else v
                if solid[i]:
                    return
                x += stepx
                y += stepy
                l -= stepl
                if colored:
                    g3 -= stepg
                    bb -= stepb
                    stepg -= 25
                    stepb -= 25
                stepl -= 25
                cx = x >> PRECBITS
                cy = y >> PRECBITS
                if not inb(cx, cy):
                    return
        else:
            for _ in range(steps):
                i = cy * ssize + cx
                v = (l >> PRECBITS) + r[i]
                v = 255 if v > 255 else v
                r[i] = g[i] = b[i] = v
                if solid[i]:
                    return
                x += stepx
                y += stepy
                l -= stepl
                stepl -= 25
                cx = x >> PRECBITS
                cy = y >> PRECBITS
                if not inb(cx, cy):
                    return

    for (ex, ey, reach, attr2, attr3, attr4) in lights:
        reach = max(1, min(reach, 32))
        lx = ex + 0.5
        ly = ey + 0.5
        sx = ex - reach
        tx = ex + reach
        sy = ey - reach
        ty = ey + reach
        step = 1.6
        v = float(sx)
        while v <= tx:
            lightray(v, float(sy), lx, ly, reach, attr2, attr3, attr4, True)
            lightray(v, float(ty), lx, ly, reach, attr2, attr3, attr4, True)
            v += step
        v = sy + 0.8
        while v <= ty - 0.8:
            lightray(float(sx), v, lx, ly, reach, attr2, attr3, attr4, True)
            lightray(float(tx), v, lx, ly, reach, attr2, attr3, attr4, True)
            v += step

    def median_at(arr, i):
        x = i % ssize
        y = i // ssize

        def gv(dx, dy):
            xx = x + dx
            yy = y + dy
            if xx < 0:
                xx = 0
            elif xx >= ssize:
                xx = ssize - 1
            if yy < 0:
                yy = 0
            elif yy >= ssize:
                yy = ssize - 1
            return arr[yy * ssize + xx]

        arr[i] = (arr[i] * 2 + gv(1, 0) * 2 + gv(0, 1) * 2 + gv(-1, 0) * 2 + gv(0, -1) * 2
                  + gv(1, 1) + gv(1, -1) + gv(-1, 1) + gv(-1, -1)) // 14

    # postlightarea: odd rows first, then even rows; each row even cols then odd cols
    for start in (ssize - 1, ssize - 2):
        y = start
        while y >= 0:
            base = y * ssize
            for x in range(0, ssize, 2):
                i = base + x
                median_at(r, i)
                median_at(g, i)
                median_at(b, i)
            for x in range(1, ssize, 2):
                i = base + x
                median_at(r, i)
                median_at(g, i)
                median_at(b, i)
            y -= 2
    return r, g, b


def main():
    maps_dir = sys.argv[1]
    for path in sorted(glob.glob(os.path.join(maps_dir, "*.acmap"))):
        ssize, solid, ambient, lights, numents, version = load_map(path)
        r, g, b = calclight(ssize, solid, ambient, lights, numents)
        out = path[:-6] + ".light"
        with open(out, "wb") as f:
            f.write(b"ACL1")
            f.write(struct.pack("<i", ssize))
            f.write(bytes(r))
            f.write(bytes(g))
            f.write(bytes(b))
        print(os.path.basename(path), "ssize", ssize, "ambient", hex(ambient), "lights", len(lights))


if __name__ == "__main__":
    main()
