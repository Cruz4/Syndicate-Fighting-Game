"""Place generated walk/punch/kick poses onto 512 canvases and wire fighter clips.

Idles are recut HD (LANCZOS, soft alpha). Walk/attack use unique drawings when
present in tools/_poses/<id>_{walk,punch,kick}.png; otherwise the idle is kept
rather than a fake whole-body slide.
"""
from __future__ import annotations

import json
import os
import shutil

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
ASSETS = os.path.join(
    r"C:\Users\jcruz\.cursor\projects\g-Reverse-Engine-Anything-Syndicate-Fighting-Game",
    "assets",
)
GAME = os.path.join(ROOT, "game")
POSES = os.path.join(ROOT, "tools", "_poses")
OX, OY, CANVAS = 256, 430, 512
GEN = [
    "mudjaw", "chrome_fang", "ampstorm", "gold_jackal", "redline", "pink_noir",
    "candy_crash", "bass_knuckle", "iron_empress", "razor_veil", "bass_riot",
    "algorithm", "inkwraith",
]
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
    idle = os.path.join(GAME, "assets", "fighters", fid, "idle", "00.png")
    if os.path.isfile(idle):
        return idle
    return None


def _sat(rgb: np.ndarray) -> np.ndarray:
    mx = rgb.max(axis=-1)
    mn = rgb.min(axis=-1)
    return mx - mn


def _checker_mask(rgb: np.ndarray) -> np.ndarray | None:
    h, w, _ = rgb.shape
    corners = np.stack(
        [rgb[2, 2], rgb[2, w - 3], rgb[h - 3, 2], rgb[h - 3, w - 3], rgb[8, 8], rgb[8, w - 9]]
    )
    if float(_sat(corners).mean()) > 28.0:
        return None
    c0 = corners[0]
    c1 = corners[1] if np.linalg.norm(corners[1] - c0) > 12 else corners[2]
    if np.linalg.norm(c1 - c0) < 10:
        bg = np.median(corners, axis=0)
        dist = np.sqrt(((rgb - bg) ** 2).sum(axis=2))
        return dist < 42.0
    d0 = np.sqrt(((rgb - c0) ** 2).sum(axis=2))
    d1 = np.sqrt(((rgb - c1) ** 2).sum(axis=2))
    near0 = d0 < 20.0
    near1 = d1 < 20.0
    mask = np.zeros((h, w), dtype=bool)
    for cell in (8, 16):
        n0x = np.zeros_like(near0)
        n1x = np.zeros_like(near1)
        n0y = np.zeros_like(near0)
        n1y = np.zeros_like(near1)
        n0x[:, cell:] = near0[:, :-cell]
        n1x[:, cell:] = near1[:, :-cell]
        n0y[cell:, :] = near0[:-cell, :]
        n1y[cell:, :] = near1[:-cell, :]
        mask |= (near0 | near1) & (
            (near0 & n1x) | (near1 & n0x) | (near0 & n1y) | (near1 & n0y)
        )
    if mask.mean() < 0.08:
        return None
    return ndimage.binary_dilation(mask, iterations=1)


def key_rgba(im_or_path) -> Image.Image:
    if isinstance(im_or_path, Image.Image):
        src = im_or_path.convert("RGBA")
    else:
        src = Image.open(im_or_path).convert("RGBA")
    arr = np.asarray(src)
    rgb = arr[:, :, :3].astype(np.float32)
    if arr.shape[2] == 4:
        a0 = arr[:, :, 3]
        if (a0 < 16).mean() > 0.18 and (a0 > 200).mean() > 0.04:
            rgb = rgb.copy()
            rgb[a0 < 8] = 0
            out = np.dstack([rgb, a0]).astype(np.uint8)
            return Image.fromarray(out, "RGBA")
    h, w, _ = rgb.shape
    border = np.concatenate(
        [
            rgb[:8].reshape(-1, 3),
            rgb[-8:].reshape(-1, 3),
            rgb[:, :8].reshape(-1, 3),
            rgb[:, -8:].reshape(-1, 3),
        ]
    )
    bg = np.median(border, axis=0)
    dist = np.sqrt(((rgb - bg) ** 2).sum(axis=2))
    mag = np.minimum(rgb[:, :, 0], rgb[:, :, 2]) - rgb[:, :, 1]
    chk = _checker_mask(rgb)
    if chk is not None:
        allowed = chk | (dist < 26.0)
    else:
        allowed = (dist < 78.0) | ((mag > 70.0) & (dist < 110.0) & (rgb[:, :, 1] < 90.0))
    seed = np.zeros((h, w), dtype=bool)
    seed[:4] = True
    seed[-4:] = True
    seed[:, :4] = True
    seed[:, -4:] = True
    seed &= allowed
    bgm = ndimage.binary_propagation(seed, mask=allowed)
    bgm = ndimage.binary_dilation(bgm, iterations=1)
    if chk is not None:
        pockets = chk & ~bgm
    else:
        pockets = (dist < 62.0) & ~bgm
    fg = ~(bgm | pockets)
    if chk is not None:
        luma = rgb.mean(axis=2)
        bright = (luma > 188.0) & (_sat(rgb) < 52.0)
        near = ndimage.binary_dilation(fg, iterations=22)
        fg = fg | (bright & near & ~chk)
    lab, n = ndimage.label(fg)
    if n:
        sizes = ndimage.sum(fg, lab, range(1, n + 1))
        mx = float(np.max(sizes))
        keep = np.zeros(n + 1, dtype=bool)
        for i, s in enumerate(sizes, start=1):
            keep[i] = s >= mx * 0.018
        fg = keep[lab]
    core = ndimage.binary_erosion(fg, iterations=1)
    ring = fg & ~core
    rgb_out = rgb.copy()
    spill = np.clip(mag, 0.0, None)
    for c in (0, 2):
        rgb_out[:, :, c] = np.where(ring, np.clip(rgb_out[:, :, c] - spill * 0.85, 0.0, 255.0), rgb_out[:, :, c])
    if chk is not None:
        still_bg = ring & chk
    else:
        still_bg = ring & ((dist < 88.0) | ((mag > 42.0) & (rgb[:, :, 1] < 110.0)))
    alpha = np.zeros((h, w), dtype=np.float32)
    alpha[core] = 255.0
    keep_ring = ring & ~still_bg
    alpha[keep_ring] = np.clip(255.0 - dist[keep_ring] * 1.6, 90.0, 255.0)
    rgb_out[alpha < 8] = 0
    out = np.dstack([rgb_out, alpha]).clip(0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def place(im: Image.Image, target_h: int) -> Image.Image:
    arr = np.asarray(im)
    ys, xs = np.nonzero(arr[:, :, 3] > 12)
    if ys.size == 0:
        raise RuntimeError("empty matte")
    pad = 2
    y0, y1 = max(0, ys.min() - pad), min(arr.shape[0], ys.max() + 1 + pad)
    x0, x1 = max(0, xs.min() - pad), min(arr.shape[1], xs.max() + 1 + pad)
    crop = arr[y0:y1, x0:x1]
    ch, cw = crop.shape[:2]
    sc = target_h / float(ch)
    nw, nh = max(8, int(round(cw * sc))), max(8, int(round(ch * sc)))
    posed = Image.fromarray(crop, "RGBA").resize((nw, nh), Image.Resampling.LANCZOS)
    pa = np.array(posed).astype(np.float32)
    a = pa[:, :, 3:4]
    pa[:, :, :3] *= np.clip(a / 255.0, 0.0, 1.0)
    pa[:, :, :3] = np.where(a < 12.0, 0.0, pa[:, :, :3])
    pa[:, :, 3] = np.where(a[:, :, 0] < 12.0, 0.0, pa[:, :, 3])
    posed = Image.fromarray(pa.clip(0, 255).astype(np.uint8), "RGBA")
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.paste(posed, (OX - nw // 2, OY - nh), posed)
    return canvas


def squash(im: Image.Image, sy: float) -> Image.Image:
    arr = np.asarray(im)
    ys, xs = np.nonzero(arr[:, :, 3] > 12)
    if ys.size == 0:
        return im
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    crop = Image.fromarray(arr[y0:y1, x0:x1], "RGBA")
    nw, nh = crop.size
    nh2 = max(8, int(round(nh * sy)))
    posed = crop.resize((nw, nh2), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.paste(posed, (OX - nw // 2, OY - nh2), posed)
    return canvas


def breath(im: Image.Image, sy: float) -> Image.Image:
    arr = np.asarray(im)
    ys, xs = np.nonzero(arr[:, :, 3] > 12)
    if ys.size == 0:
        return im
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    crop = Image.fromarray(arr[y0:y1, x0:x1], "RGBA")
    nw, nh = crop.size
    nh2 = max(8, int(round(nh * sy)))
    nw2 = max(8, int(round(nw * (2.0 - sy))))
    posed = crop.resize((nw2, nh2), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.paste(posed, (OX - nw2 // 2, OY - nh2), posed)
    return canvas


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
    band = a[y0 : y0 + band_h]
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


def load_pose(fid: str, kind: str, target_h: int) -> Image.Image | None:
    for folder in (POSES, ASSETS, os.path.join(ASSETS, "poses")):
        for ext in (".png", ".jpg", ".jpeg", ".webp"):
            p = os.path.join(folder, f"{fid}_{kind}{ext}")
            if os.path.isfile(p):
                return place(key_rgba(p), target_h)
    return None


def expand_one(fid: str) -> dict:
    src = find_src(fid)
    if not src:
        raise FileNotFoundError(fid)
    idle0 = place(key_rgba(src), HEIGHTS[fid])
    base = os.path.join(GAME, "assets", "fighters", fid)
    idle_frames = []
    for i, sy in enumerate([1.0, 1.01, 1.018, 1.012, 1.006, 1.0]):
        idle_frames.append(save(breath(idle0, sy), os.path.join(base, "idle", f"{i:02d}.png")))
    walk_pose = load_pose(fid, "walk", HEIGHTS[fid])
    punch_pose = load_pose(fid, "punch", HEIGHTS[fid])
    kick_pose = load_pose(fid, "kick", HEIGHTS[fid])
    crouch_im = squash(idle0, 0.78)
    crouch_path = save(crouch_im, os.path.join(base, "crouch", "00.png"))
    if walk_pose is not None:
        w0 = save(walk_pose, os.path.join(base, "walk", "00.png"))
        w1 = save(breath(walk_pose, 1.012), os.path.join(base, "walk", "01.png"))
        walk_frames = [idle_frames[0], w0, w1, idle_frames[2], w0, idle_frames[0]]
    else:
        walk_frames = idle_frames
    if punch_pose is not None:
        p0 = save(punch_pose, os.path.join(base, "punch", "00.png"))
        p1 = save(breath(punch_pose, 1.02), os.path.join(base, "punch", "01.png"))
        punch = [idle_frames[0], p0, p1, p0]
    else:
        punch = [idle_frames[0]]
    if kick_pose is not None:
        k0 = save(kick_pose, os.path.join(base, "kick", "00.png"))
        k1 = save(breath(kick_pose, 1.02), os.path.join(base, "kick", "01.png"))
        kick = [idle_frames[0], k0, k1, k0]
    else:
        kick = [crouch_path, crouch_path]
    jump = [idle_frames[2], (kick[1] if len(kick) > 1 else idle_frames[2]), idle_frames[0]]
    jp = os.path.join(GAME, "data", "fighters", f"{fid}.json")
    data = json.loads(open(jp, encoding="utf-8").read())
    data["portrait"] = portrait_of(idle0)
    data["generated"] = True
    clips = data["clips"]
    set_clip(clips, "idle", idle_frames, 22, True)
    set_clip(clips, "walk_forward", walk_frames, 7, True)
    set_clip(clips, "walk_backward", list(reversed(walk_frames)), 7, True)
    set_clip(clips, "run", walk_frames, 5, True)
    set_clip(clips, "dash", walk_frames[:3] or idle_frames[:1], 4, False)
    set_clip(clips, "crouch", [crouch_path], 20, True)
    set_clip(clips, "jump", jump, 6, False)
    set_clip(clips, "light_quick", punch, 4, False)
    set_clip(clips, "light_b", punch[::-1] if len(punch) > 1 else punch, 4, False)
    set_clip(clips, "light_c", [punch[-1], punch[0]] if len(punch) > 1 else punch, 4, False)
    set_clip(clips, "heavy_normal", punch, 5, False)
    set_clip(clips, "heavy_b", kick, 5, False)
    set_clip(clips, "low_sweep", kick, 5, False)
    set_clip(clips, "aerial_attack", kick, 4, False)
    set_clip(clips, "air_l", kick, 4, False)
    set_clip(clips, "air_m", kick, 4, False)
    set_clip(clips, "air_h", kick, 4, False)
    set_clip(clips, "air_k", kick, 4, False)
    set_clip(clips, "crouch_light", kick, 4, False)
    set_clip(clips, "crouch_heavy", kick, 5, False)
    set_clip(clips, "charge", idle_frames, 10, True)
    hit = [idle_frames[0], crouch_path, idle_frames[0]]
    set_clip(clips, "light_hit_reaction", hit, 6, False)
    set_clip(clips, "heavy_hit_reaction", hit, 8, False)
    set_clip(clips, "knockout", [crouch_path], 20, False)
    set_clip(clips, "counter_parry", [idle_frames[0], punch[-1] if punch else idle_frames[0]], 8, False)
    set_clip(clips, "teleport", punch if len(punch) > 1 else idle_frames[:1], 5, False)
    strike = punch if len(punch) > 1 else kick
    low = kick if len(kick) > 1 else punch
    for name, clip in clips.items():
        fr = clip.get("frames") or []
        if not fr:
            continue
        only_idle = all("/idle/" in str(x) for x in fr)
        if not only_idle or name in ("idle", "charge"):
            continue
        n = name.lower()
        if any(k in n for k in ("sweep", "slide", "hop", "kick", "stomp", "low", "dive")):
            set_clip(clips, name, low, 5, False)
        elif any(k in n for k in ("warp", "tele", "shift", "dash", "run", "crawl")):
            set_clip(clips, name, walk_frames[:4], 4, False)
        else:
            set_clip(clips, name, strike, 5, False)
    open(jp, "w", encoding="utf-8").write(json.dumps(data, indent=1))
    print(
        "clips",
        fid,
        "walk" if walk_pose else "NO_WALK",
        "punch" if punch_pose else "NO_PUNCH",
        "kick" if kick_pose else "NO_KICK",
    )
    return data["portrait"]


def make_refs() -> None:
    os.makedirs(POSES, exist_ok=True)
    for fid in GEN:
        p = os.path.join(GAME, "assets", "fighters", fid, "idle", "00.png")
        if not os.path.isfile(p):
            continue
        im = Image.open(p).convert("RGBA")
        bg = Image.new("RGBA", im.size, (168, 170, 176, 255))
        bg.alpha_composite(im)
        bg.convert("RGB").save(os.path.join(POSES, f"{fid}_ref.jpg"), quality=95)
        print("ref", fid)


def main() -> None:
    os.makedirs(POSES, exist_ok=True)
    for fid in GEN:
        expand_one(fid)


if __name__ == "__main__":
    import sys
    if sys.argv[-1] == "refs":
        make_refs()
    else:
        main()
