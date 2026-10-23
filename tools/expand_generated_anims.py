"""Idle/walk/attack cels + portrait crops for generated fighters. Same pixels, feet-pivoted warp."""
from __future__ import annotations

import json
import math
import os

import numpy as np
from PIL import Image

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
GAME = os.path.join(ROOT, "game")
OX, OY = 256, 430
GEN = [
    "mudjaw", "chrome_fang", "ampstorm", "gold_jackal", "redline", "pink_noir",
    "candy_crash", "bass_knuckle", "iron_empress", "razor_veil", "bass_riot",
    "algorithm", "inkwraith",
]


def affine(im: Image.Image, sx: float = 1.0, sy: float = 1.0, dx: float = 0.0,
           dy: float = 0.0, rot: float = 0.0) -> Image.Image:
    w, h = im.size
    ang = math.radians(rot)
    ca, sa = math.cos(ang), math.sin(ang)
    a = ca / sx
    b = sa / sx
    c = OX - a * (OX + dx) - b * (OY + dy)
    d = -sa / sy
    e = ca / sy
    f = OY - d * (OX + dx) - e * (OY + dy)
    out = im.transform((w, h), Image.AFFINE, (a, b, c, d, e, f),
                       resample=Image.Resampling.NEAREST)
    arr = np.array(out)
    if arr.shape[2] == 4:
        a8 = arr[:, :, 3]
        arr[:, :, 3] = np.where(a8 >= 128, 255, 0)
        arr[:, :, :3] = np.where(arr[:, :, 3:4] == 0, 0, arr[:, :, :3])
        out = Image.fromarray(arr)
    return out


def save(im: Image.Image, path: str) -> str:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path)
    rel = path.replace("\\", "/").split("/game/")[-1]
    return "res://" + rel


def portrait_of(im: Image.Image) -> dict:
    a = np.array(im.split()[-1])
    ys, xs = np.where(a > 48)
    if xs.size == 0:
        return {"x": 170, "y": 80, "s": 170}
    y0, y1 = int(ys.min()), int(ys.max())
    h = max(y1 - y0 + 1, 8)
    band_h = max(8, int(h * 0.30))
    band = a[y0:y0 + band_h]
    col = band.max(axis=0)
    hx = np.where(col > 48)[0]
    if hx.size == 0:
        x0, x1 = int(xs.min()), int(xs.max())
    else:
        x0, x1 = int(hx.min()), int(hx.max())
    cx = (x0 + x1) // 2
    s = int(max(148, min(208, (x1 - x0) * 1.55, h * 0.58)))
    x = int(cx - s * 0.50)
    y = int(y0 - s * 0.10)
    x = max(0, min(512 - s, x))
    y = max(0, min(512 - s, y))
    return {"x": x, "y": y, "s": s}


def set_clip(clips: dict, name: str, frames: list[str], tick: int, loop: bool) -> None:
    if name not in clips:
        return
    c = clips[name]
    c["frames"] = frames
    c["ticks"] = [tick] * len(frames)
    c["total"] = tick * len(frames)
    c["loop"] = loop
    boxes = c.get("boxes") or []
    if boxes:
        c["boxes"] = [boxes[0]] * len(frames)


def expand_one(fid: str) -> dict:
    idle_path = os.path.join(GAME, "assets", "fighters", fid, "idle", "00.png")
    im = Image.open(idle_path).convert("RGBA")
    port = portrait_of(im)
    idle_frames = []
    breaths = [1.0, 1.01, 1.022, 1.016, 1.008, 1.0]
    for i, sy in enumerate(breaths):
        fr = affine(im, sx=2.0 - sy, sy=sy, dy=-(sy - 1.0) * 8.0)
        idle_frames.append(save(fr, os.path.join(GAME, "assets", "fighters", fid, "idle", f"{i:02d}.png")))
    walk_frames = []
    for i in range(6):
        ph = i / 6.0 * math.tau
        sy = 1.0 + 0.028 * abs(math.sin(ph))
        dx = 7.0 * math.sin(ph)
        dy = -5.0 * abs(math.sin(ph))
        fr = affine(im, sx=2.0 - sy, sy=sy, dx=dx, dy=dy)
        walk_frames.append(save(fr, os.path.join(GAME, "assets", "fighters", fid, "walk", f"{i:02d}.png")))
    punch = []
    for i, (dx, sy) in enumerate([(4, 1.0), (14, 1.02), (22, 0.98), (10, 1.0)]):
        punch.append(save(affine(im, sx=1.04, sy=sy, dx=dx),
                          os.path.join(GAME, "assets", "fighters", fid, "punch", f"{i:02d}.png")))
    kick = []
    for i, (dx, rot, sy) in enumerate([(6, 3, 1.0), (12, 6, 1.02), (18, 4, 0.98), (8, 1, 1.0)]):
        kick.append(save(affine(im, sx=1.02, sy=sy, dx=dx, rot=rot),
                         os.path.join(GAME, "assets", "fighters", fid, "kick", f"{i:02d}.png")))
    jp = os.path.join(GAME, "data", "fighters", f"{fid}.json")
    data = json.loads(open(jp, encoding="utf-8").read())
    data["portrait"] = port
    data["generated"] = True
    clips = data["clips"]
    set_clip(clips, "idle", idle_frames, 26, True)
    set_clip(clips, "walk_forward", walk_frames, 8, True)
    set_clip(clips, "walk_backward", walk_frames, 8, True)
    set_clip(clips, "run", walk_frames, 6, True)
    set_clip(clips, "light_quick", punch, 4, False)
    set_clip(clips, "light_b", punch, 4, False)
    set_clip(clips, "light_c", punch, 4, False)
    set_clip(clips, "heavy_normal", punch, 5, False)
    set_clip(clips, "heavy_b", punch, 5, False)
    set_clip(clips, "low_sweep", kick, 5, False)
    set_clip(clips, "aerial_attack", kick, 4, False)
    set_clip(clips, "air_l", kick, 4, False)
    set_clip(clips, "air_m", kick, 4, False)
    set_clip(clips, "air_h", kick, 4, False)
    set_clip(clips, "air_k", kick, 4, False)
    set_clip(clips, "crouch", [idle_frames[0]], 20, True)
    set_clip(clips, "crouch_light", kick, 4, False)
    set_clip(clips, "crouch_heavy", kick, 5, False)
    open(jp, "w", encoding="utf-8").write(json.dumps(data, indent=1))
    return port


def pack_portraits() -> None:
    skip = {"nocturne"}  # manual cape crop
    ids = GEN + ["byte_brawler", "iron_bastion", "sauce_boss", "silent_verse",
                 "tidal_captain", "commodious_spells"]
    for fid in ids:
        if fid in skip:
            continue
        p = os.path.join(GAME, "assets", "fighters", fid, "idle", "00.png")
        if not os.path.isfile(p):
            continue
        im = Image.open(p).convert("RGBA")
        jp = os.path.join(GAME, "data", "fighters", f"{fid}.json")
        data = json.loads(open(jp, encoding="utf-8").read())
        data["portrait"] = portrait_of(im)
        open(jp, "w", encoding="utf-8").write(json.dumps(data, indent=1))
        print("portrait", fid, data["portrait"])


def main() -> None:
    for fid in GEN:
        port = expand_one(fid)
        print("expanded", fid, port)
    pack_portraits()


if __name__ == "__main__":
    main()
