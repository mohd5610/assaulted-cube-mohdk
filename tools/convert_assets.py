#!/usr/bin/env python3
"""Convert AssaultCube packages into Godot assets for the project.

- Decompresses official .cgz maps to raw .acmap files (gzip removed).
- Copies textures, audio, weapon/pickup/player models and UI images.
- Builds equirectangular sky panoramas from the six-face cubemaps.

Usage: python3 tools/convert_assets.py [--packages PATH]
"""
import argparse
import gzip
import re
import shutil
from pathlib import Path

from PIL import Image
import numpy as np

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent
DEFAULT_PACKAGES = HERE.parents[2] / "game" / "packages"

AUDIO_DIRS = ["weapon", "player", "misc", "ctf"]
MISC_FILES = ["scope.png", "startscreen.png", "menu.jpg", "items.png"]
PICKUP_DIRS = ["health", "helmet", "kevlar", "pistolclips", "ammobox", "nade", "akimbo", "nades"]


def copy_tree_filtered(src: Path, dst: Path, exts):
    if not src.is_dir():
        print("skip missing", src)
        return
    n = 0
    for p in src.rglob("*"):
        if p.is_file() and p.suffix.lower() in exts:
            rel = p.relative_to(src)
            out = dst / rel
            out.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(p, out)
            n += 1
    print(f"copied {n} files: {src.name} -> {dst.name}")


def convert_maps(packages: Path, assets: Path):
    src = packages / "maps" / "official"
    dst = assets / "maps"
    dst.mkdir(parents=True, exist_ok=True)
    count = 0
    skies = set()
    for p in sorted(src.glob("*.cgz")):
        raw = gzip.decompress(p.read_bytes())
        if raw[:4] not in (b"ACMP", b"CUBE"):
            print("skip unknown map", p.name)
            continue
        (dst / (p.stem + ".acmap")).write_bytes(raw)
        count += 1
        m = re.search(rb'loadsky "([^"]+)"', raw[:8192])
        if m:
            skies.add(m.group(1).decode("latin1"))
    print(f"converted {count} maps -> {dst}")
    return sorted(skies)


def make_skies(packages: Path, assets: Path, skies):
    root = packages / "textures" / "skymaps"
    outdir = assets / "skies"
    outdir.mkdir(parents=True, exist_ok=True)
    W, H = 1024, 512
    # Equirectangular rays (Y up).
    u = (np.arange(W, dtype=np.float32) + 0.5) / W
    v = (np.arange(H, dtype=np.float32) + 0.5) / H
    lon = (u - 0.5) * 2.0 * np.pi
    lat = (0.5 - v) * np.pi
    coslat = np.cos(lat)[:, None]
    dx = np.sin(lon)[None, :] * coslat
    dy = np.broadcast_to(np.sin(lat)[:, None], (H, W))
    dz = np.cos(lon)[None, :] * coslat
    ax, ay, az = np.abs(dx), np.abs(dy), np.abs(dz)

    def load(name, face):
        p = root / f"{name}_{face}.jpg"
        if not p.exists():
            return None
        im = Image.open(p).convert("RGB")
        return np.asarray(im, dtype=np.float32)

    for sky in skies:
        faces = {f: load(sky, f) for f in ("up", "dn", "ft", "bk", "lf", "rt")}
        if any(x is None for x in faces.values()):
            print("missing sky faces", sky)
            continue
        out = np.zeros((H, W, 3), dtype=np.float32)
        # Choose dominant axis per pixel and compute face UVs in [-1, 1].
        for face, mask, uu, vv in [
            ("rt", (dx > 0) & (ax >= ay) & (ax >= az), dz / np.where(ax == 0, 1, ax), -dy / np.where(ax == 0, 1, ax)),
            ("lf", (dx < 0) & (ax >= ay) & (ax >= az), -dz / np.where(ax == 0, 1, ax), -dy / np.where(ax == 0, 1, ax)),
            ("up", (dy > 0) & (ay >= ax) & (ay >= az), dx / np.where(ay == 0, 1, ay), dz / np.where(ay == 0, 1, ay)),
            ("dn", (dy < 0) & (ay >= ax) & (ay >= az), dx / np.where(ay == 0, 1, ay), -dz / np.where(ay == 0, 1, ay)),
            ("ft", (dz > 0) & (az >= ax) & (az >= ay), -dx / np.where(az == 0, 1, az), -dy / np.where(az == 0, 1, az)),
            ("bk", (dz < 0) & (az >= ax) & (az >= ay), dx / np.where(az == 0, 1, az), -dy / np.where(az == 0, 1, az)),
        ]:
            if not mask.any():
                continue
            img = faces[face]
            fh, fw = img.shape[:2]
            px = np.clip((uu[mask] * 0.5 + 0.5) * fw, 0, fw - 1).astype(np.int32)
            py = np.clip((vv[mask] * 0.5 + 0.5) * fh, 0, fh - 1).astype(np.int32)
            out[mask] = img[py, px]
        outname = sky.replace("/", "_") + ".jpg"
        Image.fromarray(out.clip(0, 255).astype(np.uint8)).save(outdir / outname, quality=88)
    print(f"built {len(list(outdir.glob('*.jpg')))} sky panoramas -> {outdir}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--packages", type=Path, default=DEFAULT_PACKAGES)
    args = ap.parse_args()
    packages = args.packages.resolve()
    assets = PROJECT / "assets"
    assets.mkdir(exist_ok=True)
    print("packages:", packages)
    print("assets:  ", assets)
    if not packages.is_dir():
        raise SystemExit("packages dir not found: " + str(packages))

    skies = convert_maps(packages, assets)
    make_skies(packages, assets, skies)

    # Textures (excluding cubemap faces; those are turned into panoramas).
    copy_tree_filtered(packages / "textures", assets / "textures", {".jpg", ".png", ".jpeg", ".tga"})
    # Audio.
    for d in AUDIO_DIRS:
        copy_tree_filtered(packages / "audio" / d, assets / "audio" / d, {".ogg"})
    # Models.
    copy_tree_filtered(packages / "models" / "weapons", assets / "models" / "weapons", {".md3", ".jpg", ".png"})
    for d in PICKUP_DIRS:
        copy_tree_filtered(packages / "models" / "pickups" / d, assets / "models" / "pickups" / d, {".md3", ".jpg", ".png"})
    pm = packages / "models" / "playermodels"
    for rel in ["tris.md2"]:
        dst = assets / "models" / "playermodels" / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(pm / rel, dst)
    for rel in ["CLA/01_redvest.jpg", "RVSF/01_bluevest.jpg", "CLA/red.jpg", "RVSF/blue.jpg"]:
        dst = assets / "models" / "playermodels" / rel
        if (pm / rel).exists():
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(pm / rel, dst)
    # Misc UI images.
    misc_dst = assets / "misc"
    misc_dst.mkdir(exist_ok=True)
    for name in MISC_FILES:
        src = packages / "misc" / name
        if src.exists():
            shutil.copy2(src, misc_dst / name)
    # Crop the AssaultCube logo from startscreen.png (drop the LOADING... line).
    ss = packages / "misc" / "startscreen.png"
    if ss.exists():
        Image.open(ss).convert("RGB").crop((0, 92, 1024, 536)).save(misc_dst / "menu_logo.png")
    # Remove cubemap faces from textures to keep import light.
    sky_dir = assets / "textures" / "skymaps"
    if sky_dir.exists():
        shutil.rmtree(sky_dir)
    print("done")


if __name__ == "__main__":
    main()
