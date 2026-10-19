#!/usr/bin/env python3
"""Solidify, height-lock, in-between, and build stand/crouch block clips from existing cels."""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(r"G:\Reverse Engine Anything\Syndicate Fighting Game")
DATA = ROOT / "game" / "data" / "fighters"
ASSETS = ROOT / "game" / "assets" / "fighters"
CANVAS = 512
ORIGIN = (256, 430)
SKIP_CLIPS = {"fx"}


def load_rgba(path: Path) -> np.ndarray:
    try:
        return np.array(Image.open(path).convert("RGBA"), dtype=np.uint8)
    except Exception:
        return None


def save_rgba(arr: np.ndarray, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr, "RGBA").save(path, optimize=True)


def wipe_floor(arr: np.ndarray) -> np.ndarray:
    out = arr.copy()
    out[ORIGIN[1] + 8 :, :, :] = 0
    return out


def solidify(arr: np.ndarray) -> np.ndarray:
    out = wipe_floor(arr)
    a = out[:, :, 3]
    keep = a > 16
    out[:, :, 3] = np.where(keep, 255, 0)
    out[~keep] = 0
    return out


def bbox(arr: np.ndarray):
    ys, xs = np.where(arr[:, :, 3] > 16)
    if xs.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def height_lock(arr: np.ndarray, target_h: float) -> np.ndarray:
    b = bbox(arr)
    if b is None or target_h < 40:
        return arr
    h = max(b[3] - b[1], 1)
    sc = float(target_h) / float(h)
    if abs(sc - 1.0) < 0.04:
        return arr
    sc = float(np.clip(sc, 0.72, 1.35))
    im = Image.fromarray(arr, "RGBA")
    nw = max(1, int(round(CANVAS * sc)))
    nh = max(1, int(round(CANVAS * sc)))
    scaled = im.resize((nw, nh), Image.Resampling.LANCZOS)
    ox = int(round(ORIGIN[0] * sc - ORIGIN[0]))
    oy = int(round(ORIGIN[1] * sc - ORIGIN[1]))
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.paste(scaled, (-ox, -oy), scaled)
    return solidify(np.array(canvas, dtype=np.uint8))


def band_morph(a: np.ndarray, b: np.ndarray, t: float) -> np.ndarray:
    """Warp three vertical bands of A toward B and stamp, hard alpha (no ghost fade)."""
    out = np.zeros_like(a)
    ba, bb = bbox(a), bbox(b)
    if ba is None:
        return solidify(b)
    if bb is None:
        return solidify(a)
    y0 = min(ba[1], bb[1])
    y1 = max(ba[3], bb[3])
    span = max(y1 - y0, 1)
    cuts = [y0, y0 + span * 0.38, y0 + span * 0.68, y1]
    for i in range(3):
        lo, hi = int(cuts[i]), int(cuts[i + 1])
        if hi <= lo:
            continue
        sl = slice(lo, hi)
        ca = _centroid(a[sl])
        cb = _centroid(b[sl])
        dx = int(round((cb[0] - ca[0]) * t))
        dy = int(round((cb[1] - ca[1]) * t))
        _stamp(out, a[sl], lo, dx, dy)
        _stamp(out, b[sl], lo, int(round(-(cb[0] - ca[0]) * (1.0 - t))), int(round(-(cb[1] - ca[1]) * (1.0 - t))))
    return solidify(out)


def _centroid(band: np.ndarray) -> tuple[float, float]:
    ys, xs = np.where(band[:, :, 3] > 16)
    if xs.size == 0:
        return 0.0, 0.0
    return float(xs.mean()), float(ys.mean())


def _stamp(dst: np.ndarray, src: np.ndarray, y0: int, dx: int, dy: int) -> None:
    h, w = src.shape[:2]
    x1 = max(0, dx)
    y1 = max(0, y0 + dy)
    x2 = min(CANVAS, dx + w)
    y2 = min(CANVAS, y0 + dy + h)
    sx1 = x1 - dx
    sy1 = y1 - (y0 + dy)
    if x2 <= x1 or y2 <= y1:
        return
    chunk = src[sy1 : sy1 + (y2 - y1), sx1 : sx1 + (x2 - x1)]
    mask = chunk[:, :, 3] > 16
    if not mask.any():
        return
    dst[y1:y2, x1:x2][mask] = chunk[mask]


def lerp_box(a, b, t: float):
    if a is None:
        return b
    if b is None:
        return a
    if isinstance(a, list) and isinstance(b, list) and len(a) == 4 and len(b) == 4:
        return [round(a[i] + (b[i] - a[i]) * t, 1) for i in range(4)]
    return a


def lerp_boxes(ba, bb, t: float):
    if not isinstance(ba, dict):
        return bb
    if not isinstance(bb, dict):
        return ba
    out = {}
    for k in set(ba) | set(bb):
        out[k] = lerp_box(ba.get(k), bb.get(k), t)
    return out


def res_to_path(res: str) -> Path:
    return ROOT / "game" / res.replace("res://", "")


def path_to_res(path: Path) -> str:
    rel = path.relative_to(ROOT / "game").as_posix()
    return "res://" + rel


def make_guard(base: np.ndarray, cover: np.ndarray, crouch: bool) -> np.ndarray:
    out = base.copy()
    bb = bbox(cover)
    if bb is None:
        return solidify(out)
    x0 = max(bb[0], ORIGIN[0] - (10 if crouch else 4))
    y0 = bb[1] + (18 if crouch else 8)
    y1 = min(bb[3], ORIGIN[1] - (40 if crouch else 70))
    x1 = bb[2]
    if x1 <= x0 or y1 <= y0:
        return solidify(out)
    arm = cover[y0:y1, x0:x1]
    _stamp(out, arm, y0 - (8 if crouch else 0), -22 if not crouch else -12, 6 if crouch else 0)
    return solidify(out)


def polish_fighter(fid: str) -> None:
    print("polish", fid, flush=True)
    jp = DATA / f"{fid}.json"
    raw = json.loads(jp.read_text(encoding="utf-8"))
    clips = raw.get("clips", {})
    idle = clips.get("idle", {})
    idle_frames = idle.get("frames", [])
    idle0 = load_rgba(res_to_path(idle_frames[0])) if idle_frames else None
    target_h = 300.0
    if idle0 is not None:
        idle0 = solidify(idle0)
        ib = bbox(idle0)
        if ib:
            target_h = float(ib[3] - ib[1])
            raw["idle_top"] = int(target_h)
    changed = False
    for cname, clip in list(clips.items()):
        if cname in SKIP_CLIPS:
            continue
        frames = [str(x) for x in clip.get("frames", [])]
        if not frames:
            continue
        ticks = [int(t) for t in clip.get("ticks", [4] * len(frames))]
        boxes = list(clip.get("boxes", []))
        while len(ticks) < len(frames):
            ticks.append(4)
        while len(boxes) < len(frames):
            boxes.append(None)
        locked = []
        for fr in frames:
            p = res_to_path(fr)
            if not p.exists():
                locked.append(None)
                continue
            arr = load_rgba(p)
            if arr is None:
                locked.append(None)
                continue
            arr = height_lock(solidify(arr), target_h)
            save_rgba(arr, p)
            locked.append(arr)
        # in-betweens for short clips
        if 2 <= len(frames) <= 10:
            nfr, ntk, nbx = [], [], []
            for i, fr in enumerate(frames):
                nfr.append(fr)
                ntk.append(max(int(ticks[i]), 2))
                nbx.append(boxes[i] if i < len(boxes) else None)
                if i + 1 >= len(frames):
                    continue
                a, b = locked[i], locked[i + 1]
                if a is None or b is None:
                    continue
                if np.array_equal(a, b):
                    continue
                tw = band_morph(a, b, 0.5)
                dest = res_to_path(fr).with_name(res_to_path(fr).stem + f"_ib{i}.png")
                save_rgba(tw, dest)
                nfr.append(path_to_res(dest))
                ntk.append(2)
                nbx.append(lerp_boxes(boxes[i] if i < len(boxes) else None, boxes[i + 1] if i + 1 < len(boxes) else None, 0.5))
            clip["frames"] = nfr
            clip["ticks"] = ntk
            clip["boxes"] = nbx
            clip["total"] = int(sum(ntk))
            changed = True
        else:
            clip["ticks"] = ticks
            clip["boxes"] = boxes
            clip["total"] = int(sum(ticks))

    raw["clips"] = clips
    if changed:
        jp.write_text(json.dumps(raw, indent=1), encoding="utf-8")
        print("updated", fid)
    else:
        print("solidified only", fid)


def main() -> None:
    ids = sorted(p.stem for p in DATA.glob("*.json"))
    for fid in ids:
        polish_fighter(fid)


if __name__ == "__main__":
    main()
