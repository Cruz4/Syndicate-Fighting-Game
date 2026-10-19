"""Recut generated fighters off the hot-pink JPEG background with a flood matte + despill."""
from __future__ import annotations

import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
ASSETS = os.path.join(
    r"C:\Users\jcruz\.cursor\projects\g-Reverse-Engine-Anything-Syndicate-Fighting-Game",
    "assets",
)
GAME = os.path.join(ROOT, "game")
OX, OY, CANVAS = 256, 430, 512
sys.path.insert(0, os.path.join(ROOT, "tools"))
from expand_generated_anims import GEN, expand_one  # noqa: E402

HEIGHTS = {
    "mudjaw": 328, "chrome_fang": 330, "ampstorm": 322, "gold_jackal": 348,
    "redline": 318, "pink_noir": 320, "candy_crash": 314, "bass_knuckle": 324,
    "iron_empress": 352, "razor_veil": 326, "bass_riot": 322, "algorithm": 332,
    "inkwraith": 324,
}


def find_src(fid: str) -> str | None:
    for ext in (".jpg", ".png", ".jpeg", ".webp"):
        p = os.path.join(ASSETS, fid + "_idle" + ext)
        if os.path.isfile(p):
            return p
    return None


def key_rgba(path: str) -> Image.Image:
    rgb = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
    h, w, _ = rgb.shape
    border = np.concatenate(
        [
            rgb[:10].reshape(-1, 3),
            rgb[-10:].reshape(-1, 3),
            rgb[:, :10].reshape(-1, 3),
            rgb[:, -10:].reshape(-1, 3),
        ]
    )
    bg = np.median(border, axis=0)
    dist = np.sqrt(((rgb - bg) ** 2).sum(axis=2))
    # hot-pink / magenta chroma (R and B both far above G)
    mag = np.minimum(rgb[:, :, 0], rgb[:, :, 2]) - rgb[:, :, 1]
    allowed = (dist < 78.0) | ((mag > 70.0) & (dist < 110.0) & (rgb[:, :, 1] < 90.0))
    seed = np.zeros((h, w), dtype=bool)
    seed[:4] = True
    seed[-4:] = True
    seed[:, :4] = True
    seed[:, -4:] = True
    seed &= allowed
    bgm = ndimage.binary_propagation(seed, mask=allowed)
    # 1px of JPEG fringe still hugging the silhouette
    bgm = ndimage.binary_dilation(bgm, iterations=1)
    # enclosed backdrop pockets (armpit, cane, between legs) were never
    # reachable from the border; punch them if they still ARE the backdrop
    pockets = (dist < 62.0) & ~bgm
    fg = ~(bgm | pockets)
    lab, n = ndimage.label(fg)
    if n:
        sizes = ndimage.sum(fg, lab, range(1, n + 1))
        mx = float(np.max(sizes))
        keep = np.zeros(n + 1, dtype=bool)
        keep[0] = False
        for i, s in enumerate(sizes, start=1):
            keep[i] = s >= mx * 0.018
        fg = keep[lab]
    # do NOT fill holes — armpits / cane gaps would keep the pink backdrop
    # drop the anti-aliased magenta ring; keep a crisp silhouette
    core = ndimage.binary_erosion(fg, iterations=1)
    ring = fg & ~core
    rgb_out = rgb.copy()
    # despill ONLY the ring so pink clothes / purple shoes stay
    spill = np.clip(mag, 0.0, None)
    ring_m = ring
    for c in (0, 2):
        rgb_out[:, :, c] = np.where(
            ring_m, np.clip(rgb_out[:, :, c] - spill * 0.95, 0.0, 255.0), rgb_out[:, :, c]
        )
    # ring pixels that are still mostly the backdrop become transparent
    still_bg = ring & ((dist < 95.0) | (mag > 38.0) & (rgb[:, :, 1] < 110.0))
    alpha = np.zeros((h, w), dtype=np.uint8)
    alpha[core] = 255
    keep_ring = ring & ~still_bg
    alpha[keep_ring] = 255
    # darken remaining outline slightly toward interior so leftover pink dies
    if keep_ring.any():
        for c in range(3):
            ch = rgb_out[:, :, c]
            rgb_out[:, :, c] = np.where(keep_ring, np.minimum(ch, ch * 0.55 + 8.0), ch)
    rgb_out[alpha == 0] = 0
    out = np.dstack([rgb_out, alpha]).clip(0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def place(im: Image.Image, target_h: int) -> Image.Image:
    arr = np.asarray(im)
    ys, xs = np.nonzero(arr[:, :, 3] > 0)
    if ys.size == 0:
        raise RuntimeError("empty matte")
    crop = arr[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    ch, cw = crop.shape[:2]
    sc = target_h / float(ch)
    nw, nh = max(8, int(round(cw * sc))), max(8, int(round(ch * sc)))
    posed = Image.fromarray(crop, "RGBA").resize((nw, nh), Image.Resampling.NEAREST)
    pa = np.array(posed)
    pa[:, :, 3] = np.where(pa[:, :, 3] >= 128, 255, 0)
    pa[:, :, :3] = np.where(pa[:, :, 3:4] == 0, 0, pa[:, :, :3])
    posed = Image.fromarray(pa, "RGBA")
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.paste(posed, (OX - nw // 2, OY - nh), posed)
    return canvas


def preview(im: Image.Image, path: str) -> None:
    bg = Image.new("RGBA", (512, 512), (12, 18, 42, 255))
    bg.alpha_composite(im)
    bg.convert("RGB").save(path)


def main() -> None:
    prev = os.path.join(ROOT, "tools", "_matte_preview")
    os.makedirs(prev, exist_ok=True)
    for fid in GEN:
        src = find_src(fid)
        if not src:
            print("MISSING", fid)
            continue
        keyed = key_rgba(src)
        canvas = place(keyed, HEIGHTS[fid])
        idle = os.path.join(GAME, "assets", "fighters", fid, "idle")
        os.makedirs(idle, exist_ok=True)
        canvas.save(os.path.join(idle, "00.png"))
        preview(canvas, os.path.join(prev, fid + ".png"))
        print("recut", fid)
    for fid in GEN:
        port = expand_one(fid)
        print("expanded", fid, port)


if __name__ == "__main__":
    main()
