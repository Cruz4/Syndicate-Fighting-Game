"""Shared sprite-studio engine: ticks, boxes, hue, smart drop routing."""
from __future__ import annotations

import base64
import hashlib
import io
import json
import math
import os
import re
import shutil
import struct
import time
import uuid
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageFile

ImageFile.LOAD_TRUNCATED_IMAGES = True

from audio import clip_sound_info, push_sound
from catalog import (
    ASSETS,
    assets_root,
    fighter_save_path,
    godot_asset_path,
    CUSTOM,
    FIGHTERS,
    ROSTER_PATH,
    WORK,
    draft_clip_dir,
    fighter_io,
    fighter_json_path,
    game_clip_dir,
    load_fighter_raw,
    load_json,
    load_manifest,
    load_roster,
    natural_key,
    normalize_palettes,
    resolve_palettes,
    save_json,
    save_manifest,
    snake,
    templates,
    touch_live,
)

CANVAS = 512
OX, OY = 256, 430
CORE_HALF = 60
FRONT_DX = 72
ALPHA_T = 40
MIN_ROW_PX = 6


def ensure_rgba(im: Image.Image) -> Image.Image:
    if im.mode != "RGBA":
        im = im.convert("RGBA")
    if im.size != (CANVAS, CANVAS):
        canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
        src = im
        # Fit inside 512 without stretching; pin feet toward origin if taller.
        src.thumbnail((CANVAS, CANVAS), Image.Resampling.LANCZOS)
        x = (CANVAS - src.size[0]) // 2
        y = CANVAS - src.size[1]
        canvas.alpha_composite(src, (x, y))
        im = canvas
    return im


def safe_unlink(path: Path) -> None:
    last = None
    for attempt in range(12):
        try:
            if path.is_file():
                path.unlink()
            return
        except PermissionError as err:
            last = err
            time.sleep(0.05 * (attempt + 1))
    if last:
        raise last


def save_png(im: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.stem}.{uuid.uuid4().hex[:8]}.png")
    im.save(tmp)
    last = None
    for attempt in range(16):
        try:
            os.replace(tmp, path)
            return
        except PermissionError as err:
            last = err
            time.sleep(0.05 * (attempt + 1))
        except FileNotFoundError:
            path.parent.mkdir(parents=True, exist_ok=True)
            time.sleep(0.04 * (attempt + 1))
    try:
        tmp.unlink(missing_ok=True)
    except OSError:
        pass
    if last:
        raise last


def load_png(path: Path) -> Image.Image:
    last = None
    for attempt in range(8):
        try:
            with Image.open(path) as im:
                im.load()
                return ensure_rgba(im.copy())
        except (OSError, ValueError, struct.error) as err:
            last = err
            time.sleep(0.04 * (attempt + 1))
    raise last


def alpha_of(im: Image.Image) -> np.ndarray:
    return np.asarray(im)[:, :, 3] > ALPHA_T


def box_of(dx, up, mask):
    if mask is None or not mask.any():
        return None
    return [int(dx[mask].min()), int(up[mask].min()), int(dx[mask].max()), int(up[mask].max())]


def measure(im: Image.Image, scale: float = 1.0, idle_top_w: float = 320.0) -> dict | None:
    a = alpha_of(im)
    if not a.any():
        return None
    ys, xs = np.nonzero(a)
    dx = (xs - OX) * scale
    up = (OY - ys) * scale
    allm = np.ones_like(dx, dtype=bool)
    return {
        "bbox": box_of(dx, up, allm),
        "core": box_of(dx, up, np.abs(dx) <= CORE_HALF),
        "front": box_of(dx, up, dx >= FRONT_DX),
        "top": box_of(dx, up, up > idle_top_w + 4),
    }


def _as_box(v) -> list[int] | None:
    if not isinstance(v, (list, tuple)) or len(v) != 4:
        return None
    try:
        x1, y1, x2, y2 = [float(n) for n in v]
    except (TypeError, ValueError):
        return None
    if x2 < x1:
        x1, x2 = x2, x1
    if y2 < y1:
        y1, y2 = y2, y1
    return [int(round(x1)), int(round(y1)), int(round(x2)), int(round(y2))]


def _norm_frame_box(data, authored: bool | None = None) -> dict | None:
    if not isinstance(data, dict):
        return None
    out = {}
    for k in ("bbox", "core", "front", "top"):
        b = _as_box(data.get(k))
        if b:
            out[k] = b
    flag = data.get("authored") if authored is None else authored
    if flag:
        out["authored"] = True
    return out or None


def _merge_push_box(measured, authored) -> dict | None:
    base = dict(measured or {})
    src = _norm_frame_box(authored, None)
    if not src:
        return base or None
    if src.get("authored"):
        for k in ("core", "front"):
            if k in src:
                base[k] = src[k]
        base["authored"] = True
        if "bbox" in src:
            base["bbox"] = src["bbox"]
    return base or None


def _game_clip_boxes(fid: str, clip: str, kind: str) -> list:
    raw = load_fighter_raw(fid) or {}
    raw_clip = ((raw.get("fx" if kind == "fx" else "clips") or {}).get(clip) or {})
    boxes = raw_clip.get("boxes") or []
    return boxes if isinstance(boxes, list) else []


def set_clip_boxes(fid: str, clip: str, boxes, kind="clip") -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    frames = entry.get("frames") or []
    rows = boxes if isinstance(boxes, list) else []
    for i, fr in enumerate(frames):
        if i >= len(rows) or not rows[i]:
            continue
        fr["box"] = _norm_frame_box(rows[i], True)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    return clip_payload(fid, clip, kind)


def reset_clip_boxes(fid: str, clip: str, indexes=None, kind="clip") -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    frames = entry.get("frames") or []
    raw = load_fighter_raw(fid) or {}
    scale = float(raw.get("scale", 1.0))
    idle_top = float(raw.get("idle_top", 320))
    dest = draft_clip_dir(fid, clip, kind)
    want = None
    if indexes is not None:
        want = {int(i) for i in indexes}
    for i, fr in enumerate(frames):
        if want is not None and i not in want:
            continue
        path = dest / fr.get("file", "")
        measured = measure(load_png(path), scale, idle_top) if path.is_file() else None
        if measured:
            fr["box"] = measured
        else:
            fr.pop("box", None)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    return clip_payload(fid, clip, kind)


def _smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / max(edge1 - edge0, 1e-8), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def rgb_to_hsv(rgb: np.ndarray) -> np.ndarray:
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = rgb.max(axis=-1)
    mn = rgb.min(axis=-1)
    d = mx - mn
    h = np.zeros_like(mx)
    mask = d > 1e-8
    rc = np.zeros_like(mx)
    gc = np.zeros_like(mx)
    bc = np.zeros_like(mx)
    rc[mask] = (mx - r)[mask] / d[mask]
    gc[mask] = (mx - g)[mask] / d[mask]
    bc[mask] = (mx - b)[mask] / d[mask]
    h = np.where((mx == r) & mask, (bc - gc), h)
    h = np.where((mx == g) & mask, 2.0 + rc - bc, h)
    h = np.where((mx == b) & mask, 4.0 + gc - rc, h)
    h = (h / 6.0) % 1.0
    s = np.where(mx > 1e-8, d / np.maximum(mx, 1e-8), 0.0)
    return np.stack([h, s, mx], axis=-1)


def hsv_to_rgb(hsv: np.ndarray) -> np.ndarray:
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    i = np.floor(h * 6.0).astype(np.int32)
    f = h * 6.0 - i
    p = v * (1.0 - s)
    q = v * (1.0 - f * s)
    t = v * (1.0 - (1.0 - f) * s)
    i = i % 6
    out = np.zeros_like(hsv)
    c0 = np.stack([v, t, p], axis=-1)
    c1 = np.stack([q, v, p], axis=-1)
    c2 = np.stack([p, v, t], axis=-1)
    c3 = np.stack([p, q, v], axis=-1)
    c4 = np.stack([t, p, v], axis=-1)
    c5 = np.stack([v, p, q], axis=-1)
    for idx, cand in enumerate((c0, c1, c2, c3, c4, c5)):
        out = np.where((i == idx)[..., None], cand, out)
    return out


def apply_palette(im: Image.Image, hue_shift=0.0, sat_mul=1.0, val_mul=1.0,
                  neutral_hue=0.0, neutral_amt=0.0, protect_skin=True) -> Image.Image:
    """Bake the game alt-colour shader (skin-protected hue + neutral colorize)."""
    arr = np.asarray(im).astype(np.float32) / 255.0
    rgb = np.power(np.clip(arr[..., :3], 0.0, 1.0), 1.0 / 2.2)
    a = arr[..., 3]
    hsv = rgb_to_hsv(rgb)
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    shifted = hsv_to_rgb(np.stack([(h + hue_shift) % 1.0, np.clip(s * sat_mul, 0, 1), np.clip(v * val_mul, 0, 1)], axis=-1))
    if protect_skin and abs(hue_shift) > 0.001:
        hue_warm = _smoothstep(0.012, 0.04, h) * (1.0 - _smoothstep(0.11, 0.16, h))
        sat_mid = 1.0 - _smoothstep(0.80, 0.93, s)
        keep = (hue_warm * sat_mid)[..., None]
        base = shifted * (1.0 - keep) + rgb * keep
    else:
        base = shifted
    if abs(neutral_amt) > 0.001:
        nm = ((1.0 - _smoothstep(0.10, 0.32, s)) * _smoothstep(0.04, 0.20, v))
        nm = nm * (1.0 if abs(neutral_amt) > 0.001 else 0.0)
        ns = neutral_amt * (0.55 + 0.45 * (1.0 - v))
        neut = hsv_to_rgb(np.stack([np.full_like(h, neutral_hue % 1.0), ns, np.clip(v * val_mul, 0, 1)], axis=-1))
        nm3 = nm[..., None]
        base = base * (1.0 - nm3) + neut * nm3
    out = np.power(np.clip(base, 0.0, 1.0), 2.2)
    rgba = np.dstack([out, a])
    rgba[a < 0.08] = 0
    return Image.fromarray(np.clip(rgba * 255.0, 0, 255).astype(np.uint8), "RGBA")


def smart_ticks(n: int, startup=None, active=None, recovery=None, loop=False, cls="quick") -> list[int]:
    if n <= 0:
        return []
    if loop:
        idle = 8 if cls in ("loco_idle", "quick") else 5
        return [idle] * n
    su = int(startup or 0)
    ac = int(active or 0)
    rc = int(recovery or 0)
    total = su + ac + rc
    if total <= 0 or n == 1:
        return [3] * (n - 1) + [8]
    # Split cels across the three phases, then give each cel that phase's share of ticks.
    weights = [max(su, 1), max(ac, 1), max(rc, 1)]
    counts = [0, 0, 0]
    for i in range(n):
        counts[int(i * 3 / n)] += 1
    # Guarantee each non-zero phase gets a cel when possible.
    for i, w in enumerate(weights):
        if w > 0 and counts[i] == 0 and n >= 3:
            donor = max(range(3), key=lambda k: counts[k])
            if counts[donor] > 1:
                counts[donor] -= 1
                counts[i] += 1
    ticks = []
    phases = [su, ac, rc]
    for i, count in enumerate(counts):
        if count <= 0:
            continue
        share = max(phases[i], 1)
        base, rem = divmod(share, count)
        part = [max(1, base + (1 if k < rem else 0)) for k in range(count)]
        ticks.extend(part)
    if len(ticks) < n:
        ticks.extend([ticks[-1] if ticks else 3] * (n - len(ticks)))
    return ticks[:n]


def clip_sig(paths: list[Path]) -> str:
    h = hashlib.sha1()
    for p in paths[:3]:
        if p.is_file():
            h.update(p.name.encode())
            h.update(str(p.stat().st_size).encode())
            try:
                im = load_png(p).resize((16, 16), Image.Resampling.BILINEAR)
                h.update(np.asarray(im).tobytes())
            except Exception:
                pass
    h.update(str(len(paths)).encode())
    return h.hexdigest()[:16]


INPUT_ALIASES = {
    "5l": "light_quick", "5l2": "light_b", "5l3": "light_c", "5m": "elbow",
    "5k": "heavy_b", "5h": "heavy_normal", "2l": "crouch_light", "2k": "low_sweep",
    "2h": "crouch_heavy", "2m": "uppercut", "2y": "uppercut",
    "jl": "air_l", "jm": "air_m", "jh": "air_h", "jk": "air_k",
    "throw": "throw", "grab": "throw", "grabbed": "grabbed", "thrown": "thrown",
    "j.l": "air_l", "j.m": "air_m", "j.h": "air_h", "j.k": "air_k",
}


def route_filename(name: str, clip_ids: list[str], current: str) -> str:
    stem = os.path.splitext(os.path.basename(name))[0].lower()
    compact = re.sub(r"\s+", "_", stem)
    tokens = [p for p in re.split(r"[_\-\s]+", compact) if p]
    ids = {cid.lower(): cid for cid in clip_ids if cid}
    for cid in sorted(ids, key=len, reverse=True):
        if cid in tokens or compact == cid or compact.startswith(cid + "_"):
            return ids[cid]
    token = re.sub(r"[_\-\s]*\d+$", "", compact)
    if token in INPUT_ALIASES:
        return INPUT_ALIASES[token]
    for part in tokens:
        if part in INPUT_ALIASES:
            return INPUT_ALIASES[part]
    return current


def new_frame_id() -> str:
    return uuid.uuid4().hex[:12]


def _bucket(kind: str) -> str:
    return "fx" if kind == "fx" else "clips"


def _source_clip_dir(fid: str, clip: str, kind="clip") -> Path:
    root = WORK / fid / "_source"
    if kind == "fx":
        return root / "fx" / clip
    return root / clip


def _cel_source_path(fid: str, clip: str, kind: str, filename: str) -> Path:
    return _source_clip_dir(fid, clip, kind) / filename


def _copy_cel_source(fid: str, clip: str, kind: str, filename: str, draft_path: Path) -> None:
    if not filename or not draft_path.is_file():
        return
    src = _cel_source_path(fid, clip, kind, filename)
    src.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(draft_path, src)


def _ensure_cel_source(fid: str, clip: str, kind: str, fr: dict, dest: Path) -> Path:
    src = _cel_source_path(fid, clip, kind, fr.get("file") or "")
    draft = dest / (fr.get("file") or "")
    if not src.is_file() and draft.is_file():
        _copy_cel_source(fid, clip, kind, fr.get("file") or "", draft)
    return src


def _cel_hue(fr: dict) -> dict:
    return {
        "hue_shift": float(fr.get("hue_shift") or 0),
        "sat_mul": float(fr.get("sat_mul") if fr.get("sat_mul") not in (None, "") else 1),
        "val_mul": float(fr.get("val_mul") if fr.get("val_mul") not in (None, "") else 1),
        "neutral_hue": float(fr.get("neutral_hue") or 0),
        "neutral_amt": float(fr.get("neutral_amt") or 0),
        "protect_skin": bool(fr.get("protect_skin", True)),
    }


def _hue_is_active(h: dict) -> bool:
    return (
        abs(float(h.get("hue_shift") or 0)) > 0.0005
        or abs(float(h.get("sat_mul") if h.get("sat_mul") not in (None, "") else 1) - 1) > 0.001
        or abs(float(h.get("val_mul") if h.get("val_mul") not in (None, "") else 1) - 1) > 0.001
        or abs(float(h.get("neutral_amt") or 0)) > 0.001
    )


def _cel_xf(fr: dict) -> dict:
    warp = fr.get("warp") if isinstance(fr.get("warp"), dict) else None
    xf = {
        "sx": float(fr.get("sx") if fr.get("sx") not in (None, "") else 1),
        "sy": float(fr.get("sy") if fr.get("sy") not in (None, "") else 1),
        "rot": float(fr.get("rot") or 0),
        "mx": float(fr.get("mx") or 0),
        "my": float(fr.get("my") or 0),
        "warp": warp,
    }
    xf.update(_cel_hue(fr))
    return xf


def _set_cel_xf(fr: dict, xf: dict) -> None:
    fr["sx"] = float(xf.get("sx") or 1)
    fr["sy"] = float(xf.get("sy") or 1)
    fr["rot"] = float(xf.get("rot") or 0)
    fr["mx"] = float(xf.get("mx") or 0)
    fr["my"] = float(xf.get("my") or 0)
    if xf.get("warp"):
        fr["warp"] = xf["warp"]
    else:
        fr.pop("warp", None)
    hue = _cel_hue(xf if ("hue_shift" in xf or "sat_mul" in xf) else fr)
    if _hue_is_active(hue):
        fr["hue_shift"] = hue["hue_shift"]
        fr["sat_mul"] = hue["sat_mul"]
        fr["val_mul"] = hue["val_mul"]
        fr["neutral_hue"] = hue["neutral_hue"]
        fr["neutral_amt"] = hue["neutral_amt"]
        fr["protect_skin"] = hue["protect_skin"]
    else:
        for k in ("hue_shift", "sat_mul", "val_mul", "neutral_hue", "neutral_amt", "protect_skin"):
            fr.pop(k, None)


def _warp_is_active(warp) -> bool:
    if not isinstance(warp, dict):
        return False
    for key in ("nw", "ne", "se", "sw"):
        p = warp.get(key) or {}
        if isinstance(p, dict) and (abs(float(p.get("x") or 0)) >= 0.4 or abs(float(p.get("y") or 0)) >= 0.4):
            return True
        if isinstance(p, (list, tuple)) and len(p) >= 2 and (abs(float(p[0] or 0)) >= 0.4 or abs(float(p[1] or 0)) >= 0.4):
            return True
    return False


def _compose_cel(source: Image.Image, xf: dict, origin=None) -> Image.Image:
    im = ensure_rgba(source)
    hue = _cel_hue(xf)
    if _hue_is_active(hue):
        im = apply_palette(
            im,
            hue_shift=hue["hue_shift"],
            sat_mul=hue["sat_mul"],
            val_mul=hue["val_mul"],
            neutral_hue=hue["neutral_hue"],
            neutral_amt=hue["neutral_amt"],
            protect_skin=hue["protect_skin"],
        )
    if _warp_is_active(xf.get("warp")):
        im = warp_quad(im, xf["warp"])
    sx = max(0.15, min(5.0, float(xf.get("sx") or 1)))
    sy = max(0.15, min(5.0, float(xf.get("sy") or 1)))
    if abs(sx - 1.0) >= 0.001 or abs(sy - 1.0) >= 0.001:
        im = scale_around_origin(im, sx=sx, sy=sy, origin=origin)
    rot = float(xf.get("rot") or 0)
    if abs(rot) >= 0.05:
        im = rotate_around_origin(im, rot, origin)
    mx = float(xf.get("mx") or 0)
    my = float(xf.get("my") or 0)
    if abs(mx) >= 0.5 or abs(my) >= 0.5:
        im = translate_image(im, mx, my)
    return im


def _save_composed_cel(fid: str, clip: str, kind: str, fr: dict, dest: Path, origin=None) -> None:
    src_path = _ensure_cel_source(fid, clip, kind, fr, dest)
    draft = dest / fr["file"]
    source = load_png(src_path) if src_path.is_file() else load_png(draft)
    save_png(_compose_cel(source, _cel_xf(fr), origin), draft)


def ensure_draft(fid: str, clip: str, kind: str = "clip") -> dict:
    """Copy game frames into the workspace the first time a clip is edited."""
    manifest = load_manifest(fid)
    bucket = _bucket(kind)
    existing = (manifest.get(bucket) or {}).get(clip)
    if existing is not None and "frames" in existing:
        return manifest
    raw = load_fighter_raw(fid)
    raw_clip = (raw.get("fx" if kind == "fx" else "clips") or {}).get(clip) or {}
    src_dir = game_clip_dir(fid, clip, kind)
    dest = draft_clip_dir(fid, clip, kind)
    dest.mkdir(parents=True, exist_ok=True)
    names = []
    if raw_clip.get("frames"):
        names = [os.path.basename(str(p)) for p in raw_clip["frames"]]
    if not names and src_dir.is_dir():
        names = [p.name for p in sorted(src_dir.glob("*.png"), key=lambda x: natural_key(x.name))]
    ticks = raw_clip.get("ticks", [])
    if isinstance(ticks, (int, float)):
        ticks = [int(ticks)] * len(names)
    frames = []
    game_boxes = raw_clip.get("boxes") or []
    for i, name in enumerate(names):
        src = src_dir / name
        if not src.is_file():
            continue
        fid_ = new_frame_id()
        dest_name = f"{fid_}.png"
        load_png(src).save(dest / dest_name)
        _copy_cel_source(fid, clip, kind, dest_name, dest / dest_name)
        row = {
            "id": fid_,
            "file": dest_name,
            "ticks": int(ticks[i]) if i < len(ticks) else 3,
            "name": name,
        }
        if i < len(game_boxes) and game_boxes[i]:
            row["box"] = _norm_frame_box(game_boxes[i], None)
        frames.append(row)
    studio = (raw_clip.get("studio") or {}) if raw_clip else {}
    manifest.setdefault(bucket, {})[clip] = {
        "kind": kind,
        "frames": frames,
        "loop": bool(raw_clip.get("loop", False)),
        "reverse": bool(raw_clip.get("reverse", False)),
        "desc": raw_clip.get("desc", ""),
        "params": studio.get("params") or {},
        "speed": float(studio.get("speed", 1.0)),
        "dirty": False,
    }
    save_manifest(fid, manifest)
    return manifest


def _sync_game(fid: str, clip: str, kind: str, commit: bool) -> None:
    # Draft edits stay in the workspace. Only /api/push writes the game.
    return


def add_frames(fid: str, clip: str, images: list[tuple[str, bytes]], kind="clip",
               mode="append", index=None, commit=True) -> dict:
    with fighter_io(fid):
        return _add_frames(fid, clip, images, kind, mode, index, commit)


def _add_frames(fid: str, clip: str, images: list[tuple[str, bytes]], kind="clip",
                mode="append", index=None, commit=True) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    bucket = _bucket(kind)
    entry = manifest[bucket][clip]
    dest = draft_clip_dir(fid, clip, kind)
    dest.mkdir(parents=True, exist_ok=True)
    new_frames = []
    lock = size_lock_of(fid)
    raw = load_fighter_raw(fid)
    origin = raw.get("origin") or [OX, OY]
    for name, data in images:
        if not data:
            continue
        try:
            opened = Image.open(io.BytesIO(data))
            opened.load()
            im = ensure_rgba(opened)
        except Exception:
            continue
        if lock.get("on") and (lock.get("h") or lock.get("w")):
            im = scale_to_hw(im, int(lock.get("h") or 1), int(lock.get("w") or 1), origin)
        fid_ = new_frame_id()
        dest_name = f"{fid_}.png"
        save_png(im, dest / dest_name)
        _copy_cel_source(fid, clip, kind, dest_name, dest / dest_name)
        new_frames.append({"id": fid_, "file": dest_name, "ticks": 3, "name": os.path.basename(name)})
    frames = list(entry.get("frames") or [])
    if mode == "replace":
        for old in frames:
            p = dest / old["file"]
            if p.is_file():
                try:
                    safe_unlink(p)
                except PermissionError:
                    continue
            src = _cel_source_path(fid, clip, kind, old.get("file") or "")
            if src.is_file():
                try:
                    src.unlink()
                except PermissionError:
                    pass
        frames = new_frames
    elif mode == "insert" and index is not None:
        i = max(0, min(int(index), len(frames)))
        frames = frames[:i] + new_frames + frames[i:]
    else:
        frames.extend(new_frames)
    entry["frames"] = frames
    entry["dirty"] = True
    if mode == "replace":
        entry["_allow_empty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    entry["_added"] = len(new_frames)
    return entry


def reorder_frames(fid: str, clip: str, order: list[str], kind="clip", commit=True) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    by_id = {f["id"]: f for f in entry.get("frames") or []}
    frames = [by_id[i] for i in order if i in by_id]
    for f in entry.get("frames") or []:
        if f["id"] not in order:
            frames.append(f)
    entry["frames"] = frames
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def set_ticks(fid: str, clip: str, ticks: list[int], kind="clip", commit=True, phases=None) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    frames = entry.get("frames") or []
    for i, fr in enumerate(frames):
        if i < len(ticks):
            fr["ticks"] = max(1, int(ticks[i]))
    if phases is not None:
        want = {}
        if isinstance(phases, dict):
            want = {str(k): v for k, v in phases.items()}
        else:
            for row in phases or []:
                if isinstance(row, dict) and row.get("id"):
                    want[str(row["id"])] = row.get("phase")
        for fr in frames:
            ph = want.get(str(fr.get("id")))
            if ph in ("startup", "active", "recovery"):
                fr["phase"] = ph
                fr["phase_lock"] = True
            elif ph in ("auto", "clear", ""):
                fr.pop("phase_lock", None)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def duplicate_frames(fid: str, clip: str, ids: list[str], kind="clip", after=None, commit=True) -> dict:
    """Copy selected cels and insert them after the last pick (or after `after`)."""
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    dest.mkdir(parents=True, exist_ok=True)
    frames = list(entry.get("frames") or [])
    want = {str(x) for x in (ids or [])}
    picks = [(i, fr) for i, fr in enumerate(frames) if str(fr.get("id")) in want]
    if not picks:
        return entry
    insert_at = picks[-1][0] + 1
    if after:
        for i, fr in enumerate(frames):
            if str(fr.get("id")) == str(after):
                insert_at = i + 1
                break
    copies = []
    for _i, fr in picks:
        src = dest / fr.get("file", "")
        if not src.is_file():
            continue
        nid = new_frame_id()
        dest_name = f"{nid}.png"
        shutil.copy2(src, dest / dest_name)
        src_png = _cel_source_path(fid, clip, kind, fr.get("file") or "")
        if src_png.is_file():
            _copy_cel_source(fid, clip, kind, dest_name, src_png)
        else:
            _copy_cel_source(fid, clip, kind, dest_name, dest / dest_name)
        copies.append({
            "id": nid,
            "file": dest_name,
            "ticks": max(1, int(fr.get("ticks", 3))),
            "name": fr.get("name") or dest_name,
            "sx": fr.get("sx", 1),
            "sy": fr.get("sy", 1),
            "rot": fr.get("rot", 0),
            "mx": fr.get("mx", 0),
            "my": fr.get("my", 0),
            **({"warp": fr["warp"]} if isinstance(fr.get("warp"), dict) else {}),
        })
    if not copies:
        return entry
    entry["frames"] = frames[:insert_at] + copies + frames[insert_at:]
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def delete_frames(fid: str, clip: str, ids: list[str], kind="clip", commit=True) -> dict:
    before = clip_payload(fid, clip, kind).get("frames") or []
    drop_ids = {str(x) for x in (ids or [])}
    drop_idx = {i for i, fr in enumerate(before) if str(fr.get("id")) in drop_ids}
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    keep = []
    for i, fr in enumerate(entry.get("frames") or []):
        if i in drop_idx or str(fr.get("id")) in drop_ids:
            p = dest / fr.get("file", "")
            if p.is_file():
                p.unlink()
            src = _cel_source_path(fid, clip, kind, fr.get("file") or "")
            if src.is_file():
                src.unlink()
            continue
        keep.append(fr)
    entry["frames"] = keep
    entry["dirty"] = True
    if not keep:
        entry["_allow_empty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def update_clip_meta(fid: str, clip: str, patch: dict, kind="clip", commit=True) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    for key in ("loop", "reverse", "desc", "params", "speed", "command", "label", "startup",
                "active", "recovery", "tier", "move_kind", "level", "budget", "group", "class"):
        if key in patch:
            entry[key] = patch[key]
    if "skip" in patch:
        skip_ids = [str(x) for x in (patch.get("skip") or []) if str(x).strip()]
        entry["skip"] = skip_ids
        want = set(skip_ids)
        for fr in entry.get("frames") or []:
            fr["off"] = str(fr.get("id")) in want
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def apply_hue(fid: str, clip: str, frame_ids: list[str] | None, settings: dict, kind="clip", commit=True) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    origin = (load_fighter_raw(fid).get("origin") or [OX, OY])
    want = set(frame_ids) if frame_ids else {f["id"] for f in entry.get("frames") or []}
    for fr in entry.get("frames") or []:
        if fr["id"] not in want:
            continue
        path = dest / fr["file"]
        if not path.is_file():
            continue
        _ensure_cel_source(fid, clip, kind, fr, dest)
        # Hue is stored on the cel and composed from the untouched source. Writing
        # the tint back onto the source was stacking the same look on every Apply / Push.
        xf = _cel_xf(fr)
        xf["hue_shift"] = float(settings.get("hue_shift", 0))
        xf["sat_mul"] = float(settings.get("sat_mul", 1))
        xf["val_mul"] = float(settings.get("val_mul", 1))
        xf["neutral_hue"] = float(settings.get("neutral_hue", 0))
        xf["neutral_amt"] = float(settings.get("neutral_amt", 0))
        xf["protect_skin"] = bool(settings.get("protect_skin", True))
        _set_cel_xf(fr, xf)
        _save_composed_cel(fid, clip, kind, fr, dest, origin)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def _resize_keep_solid(im: Image.Image, size: tuple[int, int], resample=Image.Resampling.LANCZOS) -> Image.Image:
    """Resize colour smoothly but keep a hard alpha so sprites do not go see-through.

    Do not run ensure_rgba here. That pads a cropped body onto a 512 canvas, and
    scaling the padded square shrinks the fighter a second time.
    """
    src = im if im.mode == "RGBA" else im.convert("RGBA")
    nw, nh = max(1, int(size[0])), max(1, int(size[1]))
    if src.size == (nw, nh):
        return src
    rgb = src.convert("RGB").resize((nw, nh), resample)
    alpha = src.getchannel("A").resize((nw, nh), Image.Resampling.NEAREST)
    out = Image.new("RGBA", (nw, nh), (0, 0, 0, 0))
    out.paste(rgb, (0, 0))
    out.putalpha(alpha)
    return out


def scale_around_origin(im: Image.Image, factor: float = 1.0, origin=None, sx=None, sy=None) -> Image.Image:
    ox, oy = origin or (OX, OY)
    sx = max(0.15, min(5.0, float(sx if sx is not None else factor)))
    sy = max(0.15, min(5.0, float(sy if sy is not None else factor)))
    src = ensure_rgba(im)
    if abs(sx - 1.0) < 0.001 and abs(sy - 1.0) < 0.001:
        return src
    bbox = src.getbbox()
    if not bbox:
        return src
    crop = src.crop(bbox)
    nw = max(1, int(round(crop.size[0] * sx)))
    nh = max(1, int(round(crop.size[1] * sy)))
    resized = _resize_keep_solid(crop, (nw, nh))
    px = int(round(ox + (bbox[0] - ox) * sx))
    py = int(round(oy + (bbox[1] - oy) * sy))
    out = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    src_x = 0 if px >= 0 else -px
    src_y = 0 if py >= 0 else -py
    dst_x = max(px, 0)
    dst_y = max(py, 0)
    cw = min(resized.size[0] - src_x, CANVAS - dst_x)
    ch = min(resized.size[1] - src_y, CANVAS - dst_y)
    if cw > 0 and ch > 0:
        part = resized.crop((src_x, src_y, src_x + cw, src_y + ch))
        out.paste(part, (dst_x, dst_y), part)
    return out


def rotate_around_origin(im: Image.Image, degrees: float, origin=None) -> Image.Image:
    """Spin the painted sprite in place (content center). Positive degrees are clockwise."""
    src = ensure_rgba(im)
    deg = float(degrees)
    if abs(deg) < 0.05:
        return src
    bbox = src.getbbox()
    if not bbox:
        return src
    cx = (bbox[0] + bbox[2] - 1) / 2.0
    cy = (bbox[1] + bbox[3] - 1) / 2.0
    # Canvas clockwise = PIL counter-clockwise, so negate.
    snapped = abs(abs(deg) - 90) < 0.05 or abs(abs(deg) - 180) < 0.05 or abs(abs(deg) - 270) < 0.05
    if snapped:
        crop = src.crop(bbox)
        turned = crop.rotate(-deg, expand=True, resample=Image.Resampling.NEAREST)
        nw, nh = turned.size
        px = int(round(cx - (nw - 1) / 2.0))
        py = int(round(cy - (nh - 1) / 2.0))
        out = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
        out.paste(turned, (px, py), turned)
        return out
    rgb = src.convert("RGB").rotate(
        -deg, resample=Image.Resampling.BICUBIC, expand=False, center=(cx, cy), fillcolor=(0, 0, 0),
    )
    alpha = src.getchannel("A").rotate(
        -deg, resample=Image.Resampling.NEAREST, expand=False, center=(cx, cy), fillcolor=0,
    )
    out = Image.new("RGBA", src.size, (0, 0, 0, 0))
    out.paste(rgb, (0, 0))
    out.putalpha(alpha)
    return out


def _frame_targets(fid: str, clip: str, kind: str, frame_ids: list[str] | None) -> tuple[set[int], set[str]]:
    before = clip_payload(fid, clip, kind).get("frames") or []
    if not frame_ids:
        return set(range(len(before))), set()
    want = {str(x) for x in frame_ids}
    return {i for i, fr in enumerate(before) if str(fr.get("id")) in want}, want


def apply_scale(fid: str, clip: str, frame_ids: list[str] | None, factor: float, kind="clip", commit=True, sx=None, sy=None) -> dict:
    raw = load_fighter_raw(fid)
    origin = raw.get("origin") or [OX, OY]
    idxs, want = _frame_targets(fid, clip, kind, frame_ids)
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    for i, fr in enumerate(entry.get("frames") or []):
        if frame_ids and i not in idxs and str(fr.get("id")) not in want:
            continue
        path = dest / fr["file"]
        if not path.is_file():
            continue
        xf = _cel_xf(fr)
        xf["sx"] = max(0.15, min(5.0, xf["sx"] * float(sx if sx is not None else factor)))
        xf["sy"] = max(0.15, min(5.0, xf["sy"] * float(sy if sy is not None else factor)))
        _set_cel_xf(fr, xf)
        _save_composed_cel(fid, clip, kind, fr, dest, origin)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def content_hw(im: Image.Image) -> tuple[int, int]:
    bbox = ensure_rgba(im).getbbox()
    if not bbox:
        return 0, 0
    return bbox[3] - bbox[1], bbox[2] - bbox[0]


def scale_to_hw(im: Image.Image, th: int, tw: int, origin=None) -> Image.Image:
    """Resize painted pixels to an exact height × width. Keep the sprite on-canvas."""
    ox, oy = origin or (OX, OY)
    src = ensure_rgba(im)
    th = max(1, min(CANVAS, int(th)))
    tw = max(1, min(CANVAS, int(tw)))
    bbox = src.getbbox()
    if not bbox:
        return src
    crop = src.crop(bbox)
    ch = bbox[3] - bbox[1]
    cw = bbox[2] - bbox[0]
    if ch == th and cw == tw:
        return src
    resized = _resize_keep_solid(crop, (tw, th))
    rb = resized.getbbox() or (0, 0, tw, th)
    inner = resized.crop(rb)
    if inner.size != (tw, th):
        inner = inner.resize((tw, th), Image.Resampling.NEAREST)
    resized = inner
    sx = tw / float(cw)
    sy = th / float(ch)
    px = int(round(ox + (bbox[0] - ox) * sx))
    py = int(round(oy + (bbox[1] - oy) * sy))
    px = max(0, min(CANVAS - tw, px))
    py = max(0, min(CANVAS - th, py))
    out = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    out.paste(resized, (px, py))
    return out


def size_lock_of(fid: str) -> dict:
    lock = (load_manifest(fid) or {}).get("size_lock") or {}
    return {
        "on": bool(lock.get("on")),
        "h": max(0, int(lock.get("h") or 0)),
        "w": max(0, int(lock.get("w") or 0)),
    }


def save_size_lock(fid: str, lock: dict | None) -> dict:
    manifest = load_manifest(fid)
    out = {
        "on": bool((lock or {}).get("on")),
        "h": max(0, int((lock or {}).get("h") or 0)),
        "w": max(0, int((lock or {}).get("w") or 0)),
    }
    manifest["size_lock"] = out
    save_manifest(fid, manifest)
    return out


def measure_frame_hw(fid: str, clip: str, kind="clip", frame_id=None, index=None) -> tuple[int, int]:
    payload = clip_payload(fid, clip, kind)
    frames = payload.get("frames") or []
    fr = None
    if frame_id:
        fr = next((row for row in frames if str(row.get("id")) == str(frame_id)), None)
    if fr is None and index is not None:
        i = int(index)
        if 0 <= i < len(frames):
            fr = frames[i]
    if fr is None and frames:
        fr = frames[0]
    if not fr:
        return 0, 0
    path = resolve_cel_path(fid, clip, int(fr.get("index", 0)), kind, "auto")
    if path is None or not path.is_file():
        return 0, 0
    return content_hw(load_png(path))


def apply_size_lock(fid: str, clip: str, kind="clip", frame_ids=None, h=None, w=None, commit=True) -> dict:
    lock = size_lock_of(fid)
    th = int(h if h is not None else lock.get("h") or 0)
    tw = int(w if w is not None else lock.get("w") or 0)
    if th <= 0 and tw <= 0:
        return (load_manifest(fid).get(_bucket(kind)) or {}).get(clip) or {}
    raw = load_fighter_raw(fid)
    origin = raw.get("origin") or [OX, OY]
    idxs, want = _frame_targets(fid, clip, kind, frame_ids)
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    dest.mkdir(parents=True, exist_ok=True)
    changed = 0
    for i, fr in enumerate(entry.get("frames") or []):
        if frame_ids and i not in idxs and str(fr.get("id")) not in want:
            continue
        path = dest / fr["file"]
        try:
            if not path.is_file():
                src = resolve_cel_path(fid, clip, i, kind, "game")
                if src is None or not src.is_file():
                    continue
                load_png(src).save(path)
            src_path = _ensure_cel_source(fid, clip, kind, fr, dest)
            source = load_png(src_path) if src_path.is_file() else load_png(path)
            ch, cw = content_hw(source)
            use_h = th if th > 0 else ch
            use_w = tw if tw > 0 else cw
            if not ch or not cw:
                continue
            if path.is_file():
                oh, ow = content_hw(load_png(path))
                if oh and ow and abs(oh - use_h) <= 1 and abs(ow - use_w) <= 1:
                    continue
            xf = _cel_xf(fr)
            xf["sx"] = max(0.15, min(5.0, use_w / float(cw)))
            xf["sy"] = max(0.15, min(5.0, use_h / float(ch)))
            if abs(xf["sx"] - 1) < 0.001 and abs(xf["sy"] - 1) < 0.001 and abs(float(fr.get("sx") or 1) - 1) < 0.001 and abs(float(fr.get("sy") or 1) - 1) < 0.001:
                continue
            _set_cel_xf(fr, xf)
            _save_composed_cel(fid, clip, kind, fr, dest, origin)
            changed += 1
        except Exception:
            continue
    if changed:
        entry["dirty"] = True
        save_manifest(fid, manifest)
        _sync_game(fid, clip, kind, commit)
    entry["_resized"] = changed
    return entry


def iter_size_lock_targets(fid: str) -> list[tuple[str, str]]:
    from catalog import build_fighter

    seen: set[tuple[str, str]] = set()
    out: list[tuple[str, str]] = []
    fighter = build_fighter(fid)
    for g in fighter.get("groups") or []:
        for s in g.get("slots") or []:
            if not (s.get("cels") or s.get("filled") or s.get("draft")):
                continue
            key = (str(s.get("kind") or "clip"), str(s["id"]))
            if key in seen:
                continue
            seen.add(key)
            out.append((key[1], key[0]))
    return out


def apply_size_lock_fighter(fid: str, h=None, w=None, commit=False, skip_clip=None) -> dict:
    from catalog import build_fighter

    lock = size_lock_of(fid)
    th = int(h if h is not None else lock.get("h") or 0)
    tw = int(w if w is not None else lock.get("w") or 0)
    skip = str(skip_clip or "").strip()
    changed: list[str] = []
    errors: list[str] = []
    frames = 0
    for clip, kind in iter_size_lock_targets(fid):
        if skip and clip == skip:
            continue
        try:
            entry = apply_size_lock(fid, clip, kind, None, th, tw, commit=False)
            n = int((entry or {}).get("_resized") or 0)
            if n:
                changed.append(clip)
                frames += n
        except Exception as exc:
            errors.append(f"{clip}: {exc}")
    if commit:
        push_fighter(fid)
    return {
        "fighter": build_fighter(fid),
        "changed": changed,
        "frames": frames,
        "errors": errors,
        "h": th,
        "w": tw,
    }


_HEIGHT_SKIP = re.compile(
    r"(jump|air|fall|thrown|grabbed|tumble|hurt|hitstun|knock|ko\b|juggle|bounce|dive|crouch|sit|lie|getup|wakeup)",
    re.I,
)


def _origin_of(fid: str) -> tuple[int, int]:
    raw = load_fighter_raw(fid)
    o = raw.get("origin") or [OX, OY]
    return int(o[0]), int(o[1])


def measure_clip_heads(fid: str, clip: str, kind="clip", frame_ids=None) -> dict:
    _ox, oy = _origin_of(fid)
    idxs, want = _frame_targets(fid, clip, kind, frame_ids)
    frames = (clip_payload(fid, clip, kind).get("frames") or [])
    rows = []
    for i, fr in enumerate(frames):
        if frame_ids and i not in idxs and str(fr.get("id")) not in want:
            continue
        path = resolve_cel_path(fid, clip, i, kind, "auto")
        if path is None or not path.is_file():
            continue
        bbox = ensure_rgba(load_png(path)).getbbox()
        if not bbox:
            continue
        above = float(oy - bbox[1])
        if above <= 4:
            continue
        rows.append({"id": fr.get("id"), "index": i, "above": above})
    avg = sum(r["above"] for r in rows) / len(rows) if rows else 0.0
    return {"frames": rows, "avg": avg, "count": len(rows)}


def apply_match_height(
    fid: str,
    target_above: float,
    scope="fighter",
    clip=None,
    kind="clip",
    frame_ids=None,
    skip_clip=None,
    commit=False,
) -> dict:
    from catalog import build_fighter

    target = float(target_above or 0)
    changed: list[str] = []
    skipped: list[str] = []
    errors: list[str] = []
    frames = 0
    if target < 8:
        return {
            "fighter": build_fighter(fid),
            "changed": changed,
            "skipped": skipped,
            "errors": ["No head height to match."],
            "frames": 0,
            "target": target,
        }

    def _scale_clip(cid: str, ck: str, ids, factor: float, n: int) -> None:
        nonlocal frames
        apply_scale(fid, cid, ids, factor, ck, commit=False)
        changed.append(cid)
        frames += n

    if scope in ("selected", "one", "clip") and clip:
        meas = measure_clip_heads(fid, clip, kind, None if scope == "clip" else frame_ids)
        if scope == "clip":
            avg = float(meas.get("avg") or 0)
            if avg > 8:
                factor = max(0.15, min(5.0, target / avg))
                if abs(factor - 1) >= 0.01:
                    _scale_clip(clip, kind, None, factor, int(meas.get("count") or 0))
        else:
            for row in meas.get("frames") or []:
                above = float(row.get("above") or 0)
                if above <= 8:
                    continue
                factor = max(0.15, min(5.0, target / above))
                if abs(factor - 1) < 0.01:
                    continue
                apply_scale(fid, clip, [row.get("id")], factor, kind, commit=False)
                frames += 1
            if frames:
                changed.append(clip)
        if commit:
            push_fighter(fid)
        out = {
            "changed": changed,
            "skipped": skipped,
            "errors": errors,
            "frames": frames,
            "target": target,
        }
        if clip:
            out["clip"] = clip_payload(fid, clip, kind)
        return out

    skip = str(skip_clip or "").strip()
    for cid, ck in iter_size_lock_targets(fid):
        if skip and cid == skip:
            skipped.append(cid)
            continue
        try:
            meas = measure_clip_heads(fid, cid, ck)
            avg = float(meas.get("avg") or 0)
            if avg <= 8:
                skipped.append(cid)
                continue
            if _HEIGHT_SKIP.search(str(cid) or "") or abs(avg - target) > 80:
                skipped.append(cid)
                continue
            factor = max(0.15, min(5.0, target / avg))
            if abs(factor - 1) < 0.01:
                continue
            _scale_clip(cid, ck, None, factor, int(meas.get("count") or 0))
        except Exception as exc:
            errors.append(f"{cid}: {exc}")
    if commit:
        push_fighter(fid)
    return {
        "fighter": build_fighter(fid),
        "changed": changed,
        "skipped": skipped,
        "errors": errors,
        "frames": frames,
        "target": target,
    }


def translate_image(im: Image.Image, dx: float, dy: float) -> Image.Image:
    src = ensure_rgba(im)
    ox, oy = int(round(dx)), int(round(dy))
    if ox == 0 and oy == 0:
        return src
    out = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    src_x = 0 if ox >= 0 else -ox
    src_y = 0 if oy >= 0 else -oy
    dst_x = max(ox, 0)
    dst_y = max(oy, 0)
    cw = min(src.size[0] - src_x, CANVAS - dst_x)
    ch = min(src.size[1] - src_y, CANVAS - dst_y)
    if cw > 0 and ch > 0:
        part = src.crop((src_x, src_y, src_x + cw, src_y + ch))
        out.paste(part, (dst_x, dst_y), part)
    return out


def _warp_xy(payload, key: str) -> tuple[float, float]:
    p = (payload or {}).get(key) or {}
    if isinstance(p, dict):
        return float(p.get("x", 0) or 0), float(p.get("y", 0) or 0)
    if isinstance(p, (list, tuple)) and len(p) >= 2:
        return float(p[0] or 0), float(p[1] or 0)
    return 0.0, 0.0


def _barycentric(px, py, a, b, c):
    v0x, v0y = b[0] - a[0], b[1] - a[1]
    v1x, v1y = c[0] - a[0], c[1] - a[1]
    v2x, v2y = px - a[0], py - a[1]
    den = v0x * v1y - v1x * v0y
    with np.errstate(divide="ignore", invalid="ignore"):
        u = (v2x * v1y - v1x * v2y) / den
        v = (v0x * v2y - v2x * v0y) / den
    w = 1.0 - u - v
    inside = np.isfinite(den) & (np.abs(den) > 1e-8) & (w >= -1e-4) & (u >= -1e-4) & (v >= -1e-4)
    return inside, w, u, v


def warp_quad(im: Image.Image, warp: dict | None) -> Image.Image:
    """Corner-pin the painted sprite. Copies solid pixels; never blends them into glass."""
    src = ensure_rgba(im)
    if not warp:
        return src
    bbox = src.getbbox()
    if not bbox:
        return src
    nwx, nwy = _warp_xy(warp, "nw")
    nex, ney = _warp_xy(warp, "ne")
    sex, sey = _warp_xy(warp, "se")
    swx, swy = _warp_xy(warp, "sw")
    if max(abs(nwx), abs(nwy), abs(nex), abs(ney), abs(sex), abs(sey), abs(swx), abs(swy)) < 0.4:
        return src
    arr = np.asarray(src)
    h, w = arr.shape[:2]
    x0, y0, x1, y1 = bbox
    src_pts = np.array([[x0, y0], [x1, y0], [x1, y1], [x0, y1]], dtype=np.float64)
    dst_pts = np.array([
        [x0 + nwx, y0 + nwy],
        [x1 + nex, y0 + ney],
        [x1 + sex, y1 + sey],
        [x0 + swx, y1 + swy],
    ], dtype=np.float64)
    minx = max(0, int(np.floor(dst_pts[:, 0].min()) - 1))
    maxx = min(w - 1, int(np.ceil(dst_pts[:, 0].max()) + 1))
    miny = max(0, int(np.floor(dst_pts[:, 1].min()) - 1))
    maxy = min(h - 1, int(np.ceil(dst_pts[:, 1].max()) + 1))
    if maxx <= minx or maxy <= miny:
        return src
    ys, xs = np.mgrid[miny:maxy + 1, minx:maxx + 1]
    px = xs.astype(np.float64) + 0.5
    py = ys.astype(np.float64) + 0.5

    def map_tri(ia, ib, ic):
        inside, wa, wb, wc = _barycentric(px, py, dst_pts[ia], dst_pts[ib], dst_pts[ic])
        sx = src_pts[ia, 0] * wa + src_pts[ib, 0] * wb + src_pts[ic, 0] * wc
        sy = src_pts[ia, 1] * wa + src_pts[ib, 1] * wb + src_pts[ic, 1] * wc
        return inside, sx, sy

    in1, sx1, sy1 = map_tri(0, 1, 2)
    in2, sx2, sy2 = map_tri(0, 2, 3)
    inside = in1 | in2
    sx = np.where(in1, sx1, sx2)
    sy = np.where(in1, sy1, sy2)
    ix = np.clip(np.rint(sx).astype(np.int32), 0, w - 1)
    iy = np.clip(np.rint(sy).astype(np.int32), 0, h - 1)
    out = np.zeros_like(arr)
    patch = out[miny:maxy + 1, minx:maxx + 1]
    patch[inside] = arr[iy[inside], ix[inside]]
    src_solid = int((arr[:, :, 3] > 20).sum())
    out_solid = int((out[:, :, 3] > 20).sum())
    if src_solid and out_solid < src_solid * 0.55:
        return src
    return Image.fromarray(out, "RGBA")


def apply_warp(fid: str, clip: str, frame_ids: list[str] | None, warp: dict | None, kind="clip", commit=True) -> dict:
    idxs, want = _frame_targets(fid, clip, kind, frame_ids)
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    origin = (load_fighter_raw(fid).get("origin") or [OX, OY])
    for i, fr in enumerate(entry.get("frames") or []):
        if frame_ids and i not in idxs and str(fr.get("id")) not in want:
            continue
        path = dest / fr["file"]
        if not path.is_file():
            continue
        xf = _cel_xf(fr)
        xf["warp"] = warp
        _set_cel_xf(fr, xf)
        _save_composed_cel(fid, clip, kind, fr, dest, origin)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def apply_move(fid: str, clip: str, frame_ids: list[str] | None, dx: float, dy: float, kind="clip", commit=True) -> dict:
    idxs, want = _frame_targets(fid, clip, kind, frame_ids)
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    origin = (load_fighter_raw(fid).get("origin") or [OX, OY])
    for i, fr in enumerate(entry.get("frames") or []):
        if frame_ids and i not in idxs and str(fr.get("id")) not in want:
            continue
        path = dest / fr["file"]
        if not path.is_file():
            continue
        xf = _cel_xf(fr)
        xf["mx"] += float(dx)
        xf["my"] += float(dy)
        _set_cel_xf(fr, xf)
        _save_composed_cel(fid, clip, kind, fr, dest, origin)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


HIST_ROOT = WORK / "_history"
HIST_KEEP = 48


def _hist_dir(fid: str, hid: str) -> Path:
    return HIST_ROOT / fid / hid


def prune_checkpoints(fid: str, keep: int = HIST_KEEP) -> None:
    root = HIST_ROOT / fid
    if not root.is_dir():
        return
    rows = [p for p in root.iterdir() if p.is_dir()]
    rows.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    for old in rows[keep:]:
        shutil.rmtree(old, ignore_errors=True)


def checkpoint_fighter(fid: str, include_game: bool = False) -> dict:
    hid = uuid.uuid4().hex[:12]
    dest = _hist_dir(fid, hid)
    dest.mkdir(parents=True, exist_ok=True)
    src = WORK / fid

    def _ignore(_dir, names):
        return [n for n in names if n.endswith(".tmp") or n.startswith(".")]

    with fighter_io(fid):
        if src.is_dir():
            shutil.copytree(src, dest / "workspace", dirs_exist_ok=True, ignore=_ignore)
        if include_game:
            assets = assets_root(fid)
            if assets.is_dir():
                shutil.copytree(assets, dest / "game_assets", dirs_exist_ok=True, ignore=_ignore)
            jp = fighter_json_path(fid)
            if jp.is_file():
                shutil.copy2(jp, dest / "fighter.json")
    prune_checkpoints(fid)
    return {"id": hid, "fighter": fid, "game": include_game}


def recompose_restored(fid: str, items: list[dict]) -> None:
    """Redraw drafts whose move was put back after a save flattened them to the source."""
    if not items:
        return
    manifest = load_manifest(fid)
    origin = (load_fighter_raw(fid).get("origin") or [OX, OY])
    for item in items:
        kind = str(item.get("kind") or "clip")
        clip = str(item.get("clip") or "")
        want = str(item.get("id") or "")
        entry = (manifest.get(_bucket(kind)) or {}).get(clip) or {}
        dest = draft_clip_dir(fid, clip, kind)
        for fr in entry.get("frames") or []:
            if str(fr.get("id") or "") != want:
                continue
            _save_composed_cel(fid, clip, kind, fr, dest, origin)


def restore_checkpoint(fid: str, hid: str, expect_rev=None) -> dict:
    from catalog import build_fighter

    live_rev = int((load_manifest(fid).get("rev") or 0))
    try:
        got = int(expect_rev)
    except (TypeError, ValueError):
        got = None
    if got is None or got != live_rev:
        raise ValueError(
            "That undo is from an older Studio window. Reload this page. The newer pictures were left alone."
        )
    src = _hist_dir(fid, hid)
    if not src.is_dir():
        raise ValueError("That undo step is no longer available.")
    work = src / "workspace"
    dest = WORK / fid
    with fighter_io(fid):
        if dest.exists():
            shutil.rmtree(dest, ignore_errors=True)
        if work.is_dir():
            shutil.copytree(work, dest)
        else:
            dest.mkdir(parents=True, exist_ok=True)
    game_assets = src / "game_assets"
    if game_assets.is_dir():
        target = assets_root(fid)
        if target.exists():
            shutil.rmtree(target, ignore_errors=True)
        shutil.copytree(game_assets, target)
    saved = src / "fighter.json"
    if saved.is_file():
        shutil.copy2(saved, fighter_json_path(fid))
    manifest = load_manifest(fid)
    manifest["rev"] = live_rev
    save_manifest(fid, manifest)
    return build_fighter(fid)


def restore_frames(fid: str, clip: str, items: list, kind="clip", commit=True) -> dict:
    """Write original PNG bytes back onto existing cels. Used for lossless undo."""
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    by_id = {str(fr.get("id")): fr for fr in entry.get("frames") or []}
    for item in items or []:
        if not isinstance(item, dict):
            continue
        fr = by_id.get(str(item.get("id") or ""))
        data = item.get("png") or item.get("data") or b""
        if isinstance(data, str):
            raw = data.split(",", 1)[1] if "," in data else data
            try:
                data = base64.b64decode(raw)
            except Exception:
                continue
        if not fr or not data:
            continue
        path = dest / fr["file"]
        try:
            ensure_rgba(Image.open(io.BytesIO(data))).save(path)
        except Exception:
            path.write_bytes(data)
        _copy_cel_source(fid, clip, kind, fr["file"], path)
        fr.pop("sx", None)
        fr.pop("sy", None)
        fr.pop("rot", None)
        fr.pop("mx", None)
        fr.pop("my", None)
        fr.pop("warp", None)
    entry["dirty"] = True
    entry["_strip_xf"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def apply_rotate(fid: str, clip: str, frame_ids: list[str] | None, degrees: float, kind="clip", commit=True) -> dict:
    raw = load_fighter_raw(fid)
    origin = raw.get("origin") or [OX, OY]
    idxs, want = _frame_targets(fid, clip, kind, frame_ids)
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    for i, fr in enumerate(entry.get("frames") or []):
        if frame_ids and i not in idxs and str(fr.get("id")) not in want:
            continue
        path = dest / fr["file"]
        if not path.is_file():
            continue
        xf = _cel_xf(fr)
        xf["rot"] += float(degrees)
        _set_cel_xf(fr, xf)
        _save_composed_cel(fid, clip, kind, fr, dest, origin)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def _normalize_palette_combo(row, fallback="Look") -> dict | None:
    if not isinstance(row, dict):
        return None
    name = str(row.get("name") or fallback).strip() or fallback
    return {
        "id": str(row.get("id") or uuid.uuid4().hex[:10]),
        "name": name[:24],
        "hue_shift": float(row.get("hue_shift") or 0),
        "sat_mul": float(row.get("sat_mul") if row.get("sat_mul") not in (None, "") else 1),
        "val_mul": float(row.get("val_mul") if row.get("val_mul") not in (None, "") else 1),
        "neutral_hue": float(row.get("neutral_hue") or 0),
        "neutral_amt": float(row.get("neutral_amt") or 0),
        "protect_skin": bool(row.get("protect_skin", True)),
    }


def palette_combos_of(fid: str) -> list:
    rows = []
    for row in (load_manifest(fid) or {}).get("palette_combos") or []:
        combo = _normalize_palette_combo(row)
        if combo:
            rows.append(combo)
    return rows


def save_palette_combo(fid: str, combo: dict) -> list:
    manifest = load_manifest(fid)
    rows = palette_combos_of(fid)
    saved = _normalize_palette_combo(combo, (combo or {}).get("name") or "Look")
    if not saved:
        return rows
    for i, row in enumerate(rows):
        if row["id"] == saved["id"]:
            rows[i] = saved
            break
    else:
        rows.append(saved)
    manifest["palette_combos"] = rows
    save_manifest(fid, manifest)
    return rows


def delete_palette_combo(fid: str, combo_id: str) -> list:
    manifest = load_manifest(fid)
    rows = [row for row in palette_combos_of(fid) if row["id"] != str(combo_id)]
    manifest["palette_combos"] = rows
    save_manifest(fid, manifest)
    return rows


def apply_palette_combo(fid: str, combo_id: str, slot_index: int = 0, push: bool = True) -> dict:
    combo = next((row for row in palette_combos_of(fid) if row["id"] == str(combo_id)), None)
    if not combo:
        raise ValueError("Saved look not found.")
    pals = resolve_palettes(fid)
    i = max(0, min(3, int(slot_index)))
    pals[i] = [
        combo["name"] or pals[i][0],
        combo["hue_shift"],
        combo["sat_mul"],
        combo["val_mul"],
        combo["neutral_hue"],
        combo["neutral_amt"],
    ]
    save_palettes(fid, pals, push=push)
    return {"palettes": pals, "combo": combo, "slot": i, "palette_combos": palette_combos_of(fid)}


def save_palettes(fid: str, palettes, push: bool = True, live: bool = True) -> list:
    pals = normalize_palettes(palettes)
    manifest = load_manifest(fid)
    manifest["palettes"] = pals
    save_manifest(fid, manifest)
    if push:
        raw = load_fighter_raw(fid)
        if not raw:
            raw = _blank_fighter(fid)
        raw["palettes"] = pals
        save_json(fighter_json_path(fid), raw)
        if live:
            touch_live([fid])
    return pals


def revert_clip(fid: str, clip: str, kind="clip") -> None:
    manifest = load_manifest(fid)
    bucket = _bucket(kind)
    if clip in (manifest.get(bucket) or {}):
        dest = draft_clip_dir(fid, clip, kind)
        if dest.is_dir():
            for p in dest.glob("*.png"):
                p.unlink()
        src_dir = _source_clip_dir(fid, clip, kind)
        if src_dir.is_dir():
            shutil.rmtree(src_dir, ignore_errors=True)
        del manifest[bucket][clip]
        manifest["_drop_clips"] = [clip]
        save_manifest(fid, manifest)


def revert_fighter(fid: str) -> dict:
    """Drop every Studio draft so the character shows the pictures in the game."""
    from catalog import build_fighter

    manifest = load_manifest(fid)
    jobs = []
    for kind, bucket in (("clip", "clips"), ("fx", "fx")):
        for clip in list((manifest.get(bucket) or {})):
            jobs.append((kind, clip))
    for kind, clip in jobs:
        revert_clip(fid, clip, kind)
    manifest = load_manifest(fid)
    if "size_lock" in manifest:
        manifest.pop("size_lock", None)
        save_manifest(fid, manifest)
    return {"ok": True, "reverted": len(jobs), "fighter": build_fighter(fid)}


def _clear_clip_pictures(fid: str, clip: str, kind="clip") -> bool:
    dest = draft_clip_dir(fid, clip, kind)
    had = False
    if dest.is_dir():
        for p in dest.glob("*.png"):
            had = True
            try:
                p.unlink()
            except PermissionError:
                pass
    src_dir = _source_clip_dir(fid, clip, kind)
    if src_dir.is_dir():
        shutil.rmtree(src_dir, ignore_errors=True)
        had = True
    game = game_clip_dir(fid, clip, kind)
    if game.is_dir():
        for p in game.glob("*.png"):
            had = True
            try:
                p.unlink()
            except PermissionError:
                pass
    return had


def clear_fighter_moves(fid: str) -> dict:
    """Empty every action's pictures. Slots, names, colors, and sound stay."""
    from catalog import build_fighter

    fighter = build_fighter(fid)
    keys: list[tuple[str, str]] = []
    seen: set[tuple[str, str]] = set()

    def add(kind: str, clip: str) -> None:
        clip = str(clip or "").strip()
        if not clip:
            return
        key = (kind or "clip", clip)
        if key in seen:
            return
        seen.add(key)
        keys.append(key)

    for g in fighter.get("groups") or []:
        for s in g.get("slots") or []:
            add(s.get("kind") or "clip", s.get("id"))
    manifest = load_manifest(fid)
    for kind, bucket in (("clip", "clips"), ("fx", "fx")):
        for clip in (manifest.get(bucket) or {}):
            add(kind, clip)
    raw = load_fighter_raw(fid) or {}
    for kind, bag in (("clip", raw.get("clips") or {}), ("fx", raw.get("fx") or {})):
        for clip in bag:
            add(kind, clip)

    cleared = 0
    for kind, clip in keys:
        _clear_clip_pictures(fid, clip, kind)
        bucket = _bucket(kind)
        prev = (manifest.get(bucket) or {}).get(clip) or {}
        manifest.setdefault(bucket, {})[clip] = {
            "kind": kind,
            "frames": [],
            "loop": bool(prev.get("loop", False)),
            "reverse": bool(prev.get("reverse", False)),
            "desc": prev.get("desc") or "",
            "params": prev.get("params") or {},
            "speed": float(prev.get("speed", 1) or 1),
            "dirty": True,
        }
        bag = raw.setdefault("fx" if kind == "fx" else "clips", {})
        row = bag.get(clip)
        if isinstance(row, dict):
            row["frames"] = []
            row["ticks"] = []
            if "boxes" in row:
                row["boxes"] = []
        cleared += 1

    manifest["_allow_empty_all"] = True
    save_manifest(fid, manifest)
    if raw:
        save_json(fighter_json_path(fid), raw)
        touch_live([fid])
    return {"ok": True, "cleared": cleared, "fighter": build_fighter(fid)}


def clip_payload(fid: str, clip: str, kind="clip") -> dict:
    from catalog import build_fighter, find_slot

    fighter = build_fighter(fid)
    slot = find_slot(fighter, clip) or {"id": clip, "kind": kind, "loop": False, "budget": 8, "desc": ""}
    kind = slot.get("kind", kind)
    manifest = load_manifest(fid)
    draft = (manifest.get(_bucket(kind)) or {}).get(clip)
    frames = []
    if draft is not None and "frames" in draft:
        dest = draft_clip_dir(fid, clip, kind)
        game_boxes = _game_clip_boxes(fid, clip, kind)
        for i, fr in enumerate(draft["frames"]):
            path = dest / fr.get("file", "")
            stamp = int(path.stat().st_mtime_ns) if path.is_file() else i
            box = _norm_frame_box(fr.get("box"), None)
            if box is None and i < len(game_boxes):
                box = _norm_frame_box(game_boxes[i], None)
            frames.append({
                "id": fr["id"],
                "index": i,
                "ticks": int(fr.get("ticks", 3)),
                "name": fr.get("name") or f"{i:02d}.png",
                "url": f"/cel/{fid}/{clip}/{i}?kind={kind}&src=draft&v={fr['id']}-{stamp}",
                "draft": True,
                "phase": fr.get("phase"),
                "phase_lock": bool(fr.get("phase_lock")),
                "box": box,
                "off": bool(fr.get("off")),
            })
        loop = bool(draft.get("loop", slot.get("loop")))
        reverse = bool(draft.get("reverse", slot.get("reverse", False)))
        desc = draft.get("desc") or slot.get("desc") or ""
        params = draft.get("params") or {}
        speed = float(draft.get("speed", slot.get("speed", 1)))
        dirty = bool(draft.get("dirty"))
        skip_ids = [str(x) for x in (draft.get("skip") or []) if str(x).strip()]
        if skip_ids:
            want = set(skip_ids)
            for fr in frames:
                fr["off"] = fr.get("off") or fr["id"] in want
    else:
        raw = load_fighter_raw(fid)
        raw_clip = (raw.get("fx" if kind == "fx" else "clips") or {}).get(clip) or {}
        names = []
        if raw_clip.get("frames"):
            names = [os.path.basename(str(p)) for p in raw_clip["frames"]]
        folder = game_clip_dir(fid, clip, kind)
        if not names and folder.is_dir():
            names = [p.name for p in sorted(folder.glob("*.png"), key=lambda x: natural_key(x.name))]
        ticks = raw_clip.get("ticks", [])
        if isinstance(ticks, (int, float)):
            ticks = [int(ticks)] * len(names)
        game_boxes = raw_clip.get("boxes") or []
        for i, name in enumerate(names):
            if not (folder / name).is_file():
                continue
            path = folder / name
            stamp = int(path.stat().st_mtime_ns) if path.is_file() else i
            box = _norm_frame_box(game_boxes[i], None) if i < len(game_boxes) else None
            frames.append({
                "id": f"game-{i}",
                "index": i,
                "ticks": int(ticks[i]) if i < len(ticks) else 3,
                "name": name,
                "url": f"/cel/{fid}/{clip}/{i}?kind={kind}&src=game&v={i}-{stamp}",
                "draft": False,
                "box": box,
            })
        loop = bool(raw_clip.get("loop", slot.get("loop")))
        reverse = bool(raw_clip.get("reverse", slot.get("reverse", False)))
        desc = raw_clip.get("desc") or slot.get("desc") or ""
        params = (raw_clip.get("studio") or {}).get("params") or {}
        speed = float((raw_clip.get("studio") or {}).get("speed", slot.get("speed", 1)))
        dirty = False
        skip_ids = []

    su = slot.get("startup")
    ac = slot.get("active")
    rc = slot.get("recovery")
    auto = None
    if frames and su is not None and ac is not None and rc is not None:
        auto = _phase_map([f["ticks"] for f in frames], int(su), int(ac), int(rc))
    for i, fr in enumerate(frames):
        if fr.get("phase_lock") and fr.get("phase") in ("startup", "active", "recovery"):
            continue
        if auto and i < len(auto):
            fr["phase"] = auto[i]
        else:
            fr.pop("phase", None)

    warnings = []
    budget = int(slot.get("budget") or 0)
    if budget and frames and abs(len(frames) - budget) > 1 and not slot.get("sound_only"):
        warnings.append(f"Cel count {len(frames)} vs budget {budget}.")
    if slot.get("input") and frames and len(frames) < 3:
        warnings.append("Attack clips need a unique first-three-cel signature.")
    return {
        "fighter": fid,
        "clip": clip,
        "kind": kind,
        "slot": slot,
        "frames": frames,
        "loop": loop,
        "reverse": reverse,
        "desc": desc,
        "params": params,
        "speed": speed,
        "dirty": dirty,
        "draft": bool(draft),
        "skip": skip_ids,
        "total": int(sum(f["ticks"] for f in frames)),
        "warnings": warnings,
        "origin": fighter.get("origin") or [256, 430],
        "canvas": fighter.get("canvas") or [512, 512],
        "scale": fighter.get("scale", 1.0),
        "idle_top": fighter.get("idle_top", 320),
        "palettes": resolve_palettes(fid),
        "sound": clip_sound_info(fid, clip, slot),
        "rev": int(fighter.get("rev") or 0),
    }


def _phase_map(ticks: list[int], su: int, ac: int, rc: int) -> list[str]:
    total = max(sum(ticks), 1)
    out = []
    t = 0
    move = max(su + ac + rc, 1)
    for tk in ticks:
        mid = t + tk * 0.5
        # Stretch the move across the clip duration.
        pos = mid * move / total
        if pos < su:
            out.append("startup")
        elif pos < su + ac:
            out.append("active")
        else:
            out.append("recovery")
        t += tk
    return out


def resolve_cel_path(fid: str, clip: str, index: int, kind="clip", src="auto") -> Path | None:
    manifest = load_manifest(fid)
    draft = (manifest.get(_bucket(kind)) or {}).get(clip)
    if src in ("auto", "draft") and draft is not None and "frames" in draft:
        frames = draft["frames"] or []
        if 0 <= index < len(frames):
            p = draft_clip_dir(fid, clip, kind) / frames[index]["file"]
            if p.is_file():
                return p
        return None
    raw = load_fighter_raw(fid)
    raw_clip = (raw.get("fx" if kind == "fx" else "clips") or {}).get(clip) or {}
    folder = game_clip_dir(fid, clip, kind)
    names = [os.path.basename(str(p)) for p in raw_clip.get("frames") or []]
    if names and 0 <= index < len(names):
        p = folder / names[index]
        if p.is_file():
            return p
    if folder.is_dir():
        pngs = sorted(folder.glob("*.png"), key=lambda x: natural_key(x.name))
        if 0 <= index < len(pngs):
            return pngs[index]
    return None


def _godot_path(fid: str, clip: str, i: int, kind: str) -> str:
    return godot_asset_path(fid, clip, i, kind)


def push_clip(fid: str, clip: str, kind="clip", live=True, skip=None) -> dict:
    """Copy the current Studio draft into the game. Never re-apply scale / hue / warp."""
    manifest = ensure_draft(fid, clip, kind)
    entry = (manifest.get(_bucket(kind)) or {}).get(clip) or {}
    frames = entry.get("frames") or []
    skip_ids = {str(x) for x in (skip if skip is not None else entry.get("skip") or []) if str(x).strip()}
    live_frames = [fr for fr in frames if not (fr.get("off") or str(fr.get("id")) in skip_ids)]
    if not live_frames:
        live_frames = list(frames)
    dest = game_clip_dir(fid, clip, kind)
    src_dir = draft_clip_dir(fid, clip, kind)
    raw = load_fighter_raw(fid)
    if not raw:
        raw = _blank_fighter(fid)
    scale = float(raw.get("scale", 1.0))
    idle_top = float(raw.get("idle_top", 320))
    prepared = []
    for fr in live_frames:
        src = src_dir / str(fr.get("file") or "")
        if not src.is_file():
            continue
        prepared.append((load_png(src), fr))
    if live_frames and not prepared:
        raise ValueError(f"Push aborted for {clip}: draft pictures could not be read. Studio work was left as-is.")
    if not prepared:
        if dest.is_dir() and any(dest.glob("*.png")):
            raise ValueError(f"Push aborted for {clip}: no pictures to write. Existing game files were left as-is.")
        dest.mkdir(parents=True, exist_ok=True)
        paths, ticks, boxes = [], [], []
    else:
        dest.mkdir(parents=True, exist_ok=True)
        paths = []
        ticks = []
        boxes = []
        written = set()
        for i, (im, fr) in enumerate(prepared):
            name = f"{i:02d}.png"
            save_png(im, dest / name)
            written.add(name)
            paths.append(_godot_path(fid, clip, i, kind))
            ticks.append(max(1, int(fr.get("ticks", 3))))
            boxes.append(_merge_push_box(measure(im, scale, idle_top), fr.get("box")))
        for old in dest.glob("*.png"):
            if old.name in written or old.name.startswith("."):
                continue
            try:
                safe_unlink(old)
            except PermissionError:
                continue
    if kind == "fx":
        raw.setdefault("fx", {})[clip] = {
            "frames": paths,
            "ticks": ticks[0] if ticks and len(set(ticks)) == 1 else ticks,
        }
    else:
        prev = (raw.get("clips") or {}).get(clip) or {}
        studio = dict(prev.get("studio") or {})
        studio["params"] = entry.get("params") or {}
        studio["speed"] = float(entry.get("speed", 1.0))
        raw.setdefault("clips", {})[clip] = {
            "frames": paths,
            "ticks": ticks,
            "loop": bool(entry.get("loop", prev.get("loop", False))),
            "reverse": bool(entry.get("reverse", prev.get("reverse", False))),
            "total": int(sum(ticks)),
            "boxes": boxes,
            "desc": entry.get("desc", prev.get("desc", "")),
            "studio": studio,
        }
        _sync_move_data(raw, clip, entry)
        push_sound(fid, clip, raw)
    dest_json = fighter_save_path(fid)
    dest_json.parent.mkdir(parents=True, exist_ok=True)
    save_json(dest_json, raw)
    entry["dirty"] = False
    save_manifest(fid, manifest)
    _touch_roster(raw)
    if live:
        touch_live([fid])
    return {"ok": True, "frames": len(paths), "path": str(dest)}


def _sync_move_data(raw: dict, clip: str, entry: dict) -> None:
    tmpl = templates()
    slot_clip = tmpl.get("slot_clip") or {}
    for inp, want in slot_clip.items():
        if want != clip:
            continue
        n = raw.setdefault("normals", {}).setdefault(inp, {})
        n["clip"] = clip
        if entry.get("startup") is not None:
            n["startup"] = int(entry["startup"])
        if entry.get("active") is not None:
            n["active"] = int(entry["active"])
        if entry.get("recovery") is not None:
            n["recovery"] = int(entry["recovery"])
        if entry.get("level"):
            n["level"] = entry["level"]
        n.setdefault("air", inp.startswith("j"))
        n.setdefault("cels", [1, 1])
        n.setdefault("tier", "L")
    if entry.get("command") or entry.get("tier") in ("regular", "super", "finisher"):
        specials = raw.setdefault("specials", [])
        found = None
        for s in specials:
            if s.get("clip") == clip:
                found = s
                break
        if found is None:
            found = {"clip": clip}
            specials.append(found)
        found["clip"] = clip
        if entry.get("label"):
            found["name"] = entry["label"]
        if entry.get("command"):
            found["command"] = entry["command"]
        if entry.get("tier"):
            found["tier"] = entry["tier"]
        if entry.get("move_kind"):
            found["kind"] = entry["move_kind"]
        for k in ("startup", "active", "recovery"):
            if entry.get(k) is not None:
                found[k] = int(entry[k])
        found.setdefault("air_only", False)
        found.setdefault("timing_from_pack", True)


def _blank_fighter(fid: str) -> dict:
    custom = load_json(CUSTOM / fid / "character.json", {}) or {}
    return {
        "id": custom.get("id", fid),
        "name": custom.get("name", fid.replace("_", " ").title()),
        "identity": custom.get("identity", ""),
        "archetype": custom.get("archetype", ""),
        "appearance": custom.get("appearance", ""),
        "stats": custom.get("stats") or {"STR": 3, "SPD": 3, "DEF": 3, "TECH": 3},
        "canvas": [512, 512],
        "origin": [256, 430],
        "scale": 1.0,
        "idle_top": 320,
        "clips": {},
        "specials": [],
        "normals": {},
        "fx": {},
        "style": custom.get("style") or {},
        "custom": True,
        "palettes": resolve_palettes(fid),
    }


def _touch_roster(raw: dict) -> None:
    rows = load_json(ROSTER_PATH, []) or []
    fid = raw.get("id")
    if not fid:
        return
    for r in rows:
        if r.get("id") == fid:
            r["name"] = raw.get("name", r.get("name"))
            r["archetype"] = raw.get("archetype", r.get("archetype"))
            r["stats"] = raw.get("stats", r.get("stats"))
            r["clips"] = len(raw.get("clips") or {})
            r["specials"] = len([s for s in raw.get("specials") or [] if s.get("tier") in ("regular", "super", "finisher") or s.get("command")])
            r["fx"] = len(raw.get("fx") or {})
            save_json(ROSTER_PATH, rows)
            return
    rows.append({
        "id": fid,
        "name": raw.get("name", fid),
        "archetype": raw.get("archetype"),
        "stats": raw.get("stats") or {},
        "clips": len(raw.get("clips") or {}),
        "specials": len(raw.get("specials") or []),
        "fx": len(raw.get("fx") or {}),
    })
    save_json(ROSTER_PATH, rows)


def push_fighter(fid: str) -> dict:
    manifest = load_manifest(fid)
    pushed = []
    errors = []
    for kind, bucket in (("clip", "clips"), ("fx", "fx")):
        for clip, entry in list((manifest.get(bucket) or {}).items()):
            if entry is None or "frames" not in entry:
                continue
            try:
                push_clip(fid, clip, kind, live=False)
                pushed.append(clip)
            except ValueError as err:
                errors.append({"clip": clip, "error": str(err)})
    if manifest.get("palettes"):
        save_palettes(fid, manifest["palettes"], push=True, live=False)
    portrait = push_portrait(fid, live=False)
    touch_live([fid])
    return {"ok": True, "clips": pushed, "fighter": fid, "errors": errors, "portrait": portrait}


def list_pushable_ids() -> list[str]:
    ids = []
    seen = set()
    for row in load_roster():
        fid = str(row.get("id") or "")
        if fid and fid not in seen:
            seen.add(fid)
            ids.append(fid)
    if WORK.is_dir():
        for child in WORK.iterdir():
            if not child.is_dir() or child.name.startswith("_") or child.name.startswith("."):
                continue
            if child.name not in seen:
                seen.add(child.name)
                ids.append(child.name)
    if FIGHTERS.is_dir():
        for path in FIGHTERS.glob("*.json"):
            fid = path.stem
            if fid and fid not in seen:
                seen.add(fid)
                ids.append(fid)
    return ids


def push_all() -> dict:
    fighters = []
    errors = []
    clips = 0
    ids = list_pushable_ids()
    for fid in ids:
        try:
            res = push_fighter(fid)
            n = len(res.get("clips") or [])
            clips += n
            fighters.append({"id": fid, "clips": n, "portrait": res.get("portrait")})
        except Exception as err:
            errors.append({"id": fid, "error": str(err)})
    if ids:
        touch_live(ids)
    return {"ok": True, "fighters": fighters, "clips": clips, "errors": errors}


def create_character(payload: dict) -> dict:
    name = str(payload.get("name") or "").strip()
    if not name:
        raise ValueError("name is required")
    fid = snake(payload.get("id") or name)
    dest = CUSTOM / fid
    dest.mkdir(parents=True, exist_ok=True)
    data = {
        "id": fid,
        "name": name,
        "identity": payload.get("identity", ""),
        "archetype": payload.get("archetype", ""),
        "appearance": payload.get("appearance", ""),
        "stats": payload.get("stats") or {"STR": 3, "SPD": 3, "DEF": 3, "TECH": 3},
        "canvas": [512, 512],
        "origin": [256, 430],
        "scale": 1.0,
        "idle_top": 320,
        "clips": {},
        "specials": [],
        "normals": {},
        "fx": {},
        "style": {},
        "custom": True,
        "palettes": normalize_palettes(None),
    }
    save_json(dest / "character.json", data)
    save_json(FIGHTERS / f"{fid}.json", data)
    WORK.joinpath(fid).mkdir(parents=True, exist_ok=True)
    _touch_roster(data)
    touch_live([fid])
    return data


def create_clip(fid: str, payload: dict) -> dict:
    clip = snake(payload.get("id") or payload.get("label") or "")
    if not clip:
        raise ValueError("clip id is required")
    kind = "fx" if payload.get("kind") == "fx" else "clip"
    manifest = load_manifest(fid)
    bucket = _bucket(kind)
    manifest.setdefault(bucket, {})
    if clip in manifest[bucket]:
        return manifest[bucket][clip]
    manifest[bucket][clip] = {
        "kind": kind,
        "label": payload.get("label") or clip.replace("_", " ").title(),
        "frames": [],
        "loop": bool(payload.get("loop", False)),
        "reverse": bool(payload.get("reverse", False)),
        "desc": payload.get("desc", ""),
        "params": payload.get("params") or {},
        "speed": float(payload.get("speed", 1.0)),
        "command": payload.get("command", ""),
        "startup": payload.get("startup"),
        "active": payload.get("active"),
        "recovery": payload.get("recovery"),
        "tier": payload.get("tier", ""),
        "move_kind": payload.get("move_kind", payload.get("moveKind", "")),
        "level": payload.get("level", ""),
        "budget": payload.get("budget") or 16,
        "group": payload.get("group") or ("fx" if kind == "fx" else "extra"),
        "class": payload.get("class", "long"),
        "dirty": True,
    }
    save_manifest(fid, manifest)
    if manifest[bucket][clip].get("frames"):
        push_clip(fid, clip, kind, live=True)
    out = dict(manifest[bucket][clip])
    out["id"] = clip
    return out


def ensure_named_clip(fid: str, clip: str, kind: str, loop: bool, name: str) -> dict | None:
    """Create a Studio slot on this fighter only. Foreign unique names are skipped."""
    from catalog import leftover_placement

    raw = load_fighter_raw(fid) or {}
    clip = str(clip or "").strip()
    kind = "fx" if kind == "fx" else "clip"
    dest, label = leftover_placement(fid, clip, kind, raw, {"label": name, "group": "fx" if kind == "fx" else "extra"})
    if not dest:
        return None
    bag = raw.get("fx" if kind == "fx" else "clips") or {}
    if clip in bag:
        return bag[clip]
    return create_clip(
        fid,
        {
            "id": clip,
            "kind": kind,
            "label": name or label,
            "loop": loop,
            "group": dest,
        },
    )


def uniqueness_report(fid: str) -> list[dict]:
    from catalog import build_fighter
    fighter = build_fighter(fid)
    attack_ids = []
    for g in fighter["groups"]:
        if g["id"] in ("normals", "specials", "supers"):
            for s in g["slots"]:
                if s["filled"]:
                    attack_ids.append((s["id"], s.get("kind", "clip")))
    sigs = {}
    dups = []
    for clip, kind in attack_ids:
        manifest = load_manifest(fid)
        draft = (manifest.get(_bucket(kind)) or {}).get(clip)
        paths = []
        if draft and draft.get("frames"):
            folder = draft_clip_dir(fid, clip, kind)
            paths = [folder / fr["file"] for fr in draft["frames"][:3]]
        else:
            folder = game_clip_dir(fid, clip, kind)
            raw = load_fighter_raw(fid)
            raw_clip = (raw.get("clips") or {}).get(clip) or {}
            names = [os.path.basename(str(p)) for p in raw_clip.get("frames") or []]
            paths = [folder / n for n in names[:3]]
        sig = clip_sig(paths)
        if sig in sigs:
            dups.append({"a": sigs[sig], "b": clip, "warning": "First cels look copied. The game treats that as the same button."})
        else:
            sigs[sig] = clip
    return dups


def default_portrait_crop(raw: dict | None = None) -> dict:
    raw = raw or {}
    idle_top = float(raw.get("idle_top", 320))
    scale = max(float(raw.get("scale", 1.0)), 0.01)
    tex_h = idle_top / scale
    side = max(96.0, min(tex_h * 0.42, 400.0))
    cx = 256.0
    cy = 430.0 - tex_h + side * 0.42
    x = max(0.0, min(CANVAS - side, cx - side * 0.5))
    y = max(0.0, min(CANVAS - side, cy - side * 0.5))
    return {"x": round(x, 1), "y": round(y, 1), "s": round(side, 1)}


def portrait_draft_path(fid: str) -> Path:
    return WORK / fid / "portrait.png"


def portrait_game_path(fid: str) -> Path:
    return assets_root(fid) / "portrait.png"


def tight_square(im: Image.Image, size: int = 128, pad: float = 0.1) -> Image.Image:
    src = ensure_rgba(im)
    bbox = src.getbbox()
    if not bbox:
        return Image.new("RGBA", (size, size), (0, 0, 0, 0))
    l, t, r, b = bbox
    side = max(r - l, b - t)
    pad_px = max(2, int(side * pad))
    side += pad_px * 2
    cx = (l + r) * 0.5
    cy = (t + b) * 0.5
    x0 = int(round(cx - side * 0.5))
    y0 = int(round(cy - side * 0.5))
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(src, (-x0, -y0), src)
    return canvas.resize((size, size), Image.Resampling.LANCZOS)


def roster_thumb_bytes(fid: str) -> bytes | None:
    """The roster card is the snapped portrait, unchanged."""
    path = portrait_file(fid)
    if path is None or not path.is_file():
        return None
    return path.read_bytes()


def portrait_file(fid: str) -> Path | None:
    draft = portrait_draft_path(fid)
    if draft.is_file():
        return draft
    game = portrait_game_path(fid)
    if game.is_file():
        return game
    return None


def _write_png(path: Path, im: Image.Image) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    im.save(tmp, "PNG")
    try:
        tmp.replace(path)
    except OSError:
        shutil.copyfile(tmp, path)
        tmp.unlink(missing_ok=True)
    stamp = time.time()
    os.utime(path, (stamp, stamp))


def portrait_square(im: Image.Image) -> Image.Image:
    """Keep the snapped square. Do not fit it onto the 512 cel canvas.

    A 256 portrait used to go through ensure_rgba, which pastes anything that
    is not 512 onto the bottom of a 512 canvas. Shrinking that back to 256
    left the fighter in the lower half of the select tile.
    """
    src = im if im.mode == "RGBA" else im.convert("RGBA")
    if src.size == (256, 256):
        return src
    return src.resize((256, 256), Image.Resampling.LANCZOS)


def push_portrait(fid: str, live: bool = True) -> dict:
    """Copy the studio snap into Versus so select tiles and the HUD update."""
    draft = portrait_draft_path(fid)
    dest = portrait_game_path(fid)
    src = draft if draft.is_file() else (dest if dest.is_file() else None)
    if src is None:
        return get_portrait(fid)
    im = portrait_square(Image.open(src))
    _write_png(draft, im)
    _write_png(dest, im)
    raw = load_fighter_raw(fid) or _blank_fighter(fid)
    manifest = load_manifest(fid)
    crop = dict(manifest.get("portrait") or raw.get("portrait") or default_portrait_crop(raw))
    framing = {
        "x": round(float(crop.get("x", 171)), 1),
        "y": round(float(crop.get("y", 90)), 1),
        "s": round(float(crop.get("s", 170)), 1),
        "clip": crop.get("clip") or "idle",
        "cel": int(crop.get("cel", 0)),
        "file": (f"user://forge/fighters/{fid}/v1/portrait.png" if str(assets_root(fid)).replace("\\", "/").endswith("/v1") else f"res://assets/fighters/{fid}/portrait.png"),
        "dirty": False,
    }
    raw["portrait"] = {
        "x": framing["x"],
        "y": framing["y"],
        "s": framing["s"],
        "file": framing["file"],
        "clip": framing["clip"],
        "cel": framing["cel"],
    }
    dest_json = fighter_save_path(fid)
    dest_json.parent.mkdir(parents=True, exist_ok=True)
    save_json(dest_json, raw)
    manifest["portrait"] = framing
    save_manifest(fid, manifest)
    _touch_roster(raw)
    if live:
        touch_live([fid])
    return get_portrait(fid)


def get_portrait(fid: str) -> dict:
    raw = load_fighter_raw(fid)
    manifest = load_manifest(fid)
    crop = dict(manifest.get("portrait") or raw.get("portrait") or default_portrait_crop(raw))
    path = portrait_file(fid)
    stamp = int(path.stat().st_mtime_ns) if path else 0
    return {
        "x": float(crop.get("x", 171)),
        "y": float(crop.get("y", 90)),
        "s": float(crop.get("s", 170)),
        "clip": crop.get("clip") or "idle",
        "cel": int(crop.get("cel", 0)),
        "has_shot": path is not None,
        "url": f"/portrait/{fid}?v={stamp}" if path else "",
        "dirty": bool((manifest.get("portrait") or {}).get("dirty")),
    }


def save_portrait(fid: str, crop: dict, png: bytes, push: bool = True) -> dict:
    x = float(crop.get("x", 0))
    y = float(crop.get("y", 0))
    s = float(crop.get("s", 170))
    s = max(32.0, min(s, float(CANVAS)))
    x = max(0.0, min(x, CANVAS - s))
    y = max(0.0, min(y, CANVAS - s))
    framing = {
        "x": round(x, 1),
        "y": round(y, 1),
        "s": round(s, 1),
        "clip": crop.get("clip") or "idle",
        "cel": int(crop.get("cel", 0)),
        "file": (f"user://forge/fighters/{fid}/v1/portrait.png" if str(assets_root(fid)).replace("\\", "/").endswith("/v1") else f"res://assets/fighters/{fid}/portrait.png"),
        "dirty": not push,
    }
    im = portrait_square(Image.open(io.BytesIO(png)))
    _write_png(portrait_draft_path(fid), im)
    manifest = load_manifest(fid)
    manifest["portrait"] = framing
    save_manifest(fid, manifest)
    if push:
        dest = portrait_game_path(fid)
        _write_png(dest, im)
        raw = load_fighter_raw(fid) or _blank_fighter(fid)
        raw["portrait"] = {
            "x": framing["x"],
            "y": framing["y"],
            "s": framing["s"],
            "file": framing["file"],
            "clip": framing["clip"],
            "cel": framing["cel"],
        }
        dest_json = fighter_save_path(fid)
        dest_json.parent.mkdir(parents=True, exist_ok=True)
        save_json(dest_json, raw)
        framing["dirty"] = False
        manifest["portrait"] = framing
        save_manifest(fid, manifest)
        _touch_roster(raw)
        touch_live([fid])
    return get_portrait(fid)


def _manifest_frame_count(data: dict | None) -> int:
    total = 0
    for bucket in ("clips", "fx"):
        for entry in ((data or {}).get(bucket) or {}).values():
            if isinstance(entry, dict):
                total += len(entry.get("frames") or [])
    return total


def snapshot_session(name: str = "") -> dict:
    """Copy the live Studio pictures to disk. This is the Save button."""
    stamp = time.strftime("%Y%m%d-%H%M%S")
    slug = re.sub(r"[^a-z0-9]+", "-", (name or "studio").lower()).strip("-") or "studio"
    dest = WORK.parent / "saves" / f"{stamp}-{slug}"
    dest.mkdir(parents=True, exist_ok=True)
    fighters = 0
    for child in WORK.iterdir():
        if child.name.startswith("_") or child.name.startswith("."):
            continue
        target = dest / child.name
        if child.is_dir():
            shutil.copytree(child, target)
            fighters += 1
        elif child.is_file():
            shutil.copy2(child, target)
    return {"ok": True, "name": name or "Studio session", "path": str(dest), "fighters": fighters}


def export_session_zip() -> bytes:
    from catalog import SESSION_PATH, load_session, save_session

    save_session(load_session())
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as zf:
        if SESSION_PATH.is_file():
            zf.write(SESSION_PATH, "session.json")
        for path in WORK.rglob("*"):
            if not path.is_file() or path == SESSION_PATH:
                continue
            rel = path.relative_to(WORK).as_posix()
            if rel == "_history" or rel.startswith("_history/"):
                continue
            zf.write(path, f"workspace/{rel}")
    return buf.getvalue()


def import_session_file(path: Path, replace: bool = False) -> dict:
    """Load a session zip over Studio, then push those fighters into the game."""
    from catalog import SESSION_PATH, load_session, save_session

    stage_root = WORK.parent / "_import_stage"
    stage = stage_root / uuid.uuid4().hex
    stage.mkdir(parents=True, exist_ok=True)
    try:
        with zipfile.ZipFile(path) as zf:
            for info in zf.infolist():
                name = info.filename.replace("\\", "/").lstrip("/")
                if info.is_dir() or not name or ".." in name.split("/"):
                    continue
                rel = name[10:] if name.startswith("workspace/") else name
                if rel == "session.json" or rel.endswith("/session.json"):
                    rel = "session.json"
                dest = (stage / rel).resolve()
                if stage.resolve() not in dest.parents and dest != stage.resolve():
                    continue
                dest.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(info) as src, dest.open("wb") as out:
                    shutil.copyfileobj(src, out)
        sess_file = stage / "session.json"
        if sess_file.is_file():
            try:
                save_session(json.loads(sess_file.read_text(encoding="utf-8")))
            except Exception:
                pass
        elif not SESSION_PATH.is_file():
            save_session({})
        replaced = []
        for child in stage.iterdir():
            if not child.is_dir() or child.name.startswith("_") or child.name.startswith("."):
                continue
            shutil.copytree(child, WORK / child.name, dirs_exist_ok=True)
            replaced.append(child.name)
        for fid in replaced:
            try:
                push_fighter(fid)
            except Exception:
                continue
        return {"session": load_session(), "replaced": replaced, "older": []}
    finally:
        shutil.rmtree(stage, ignore_errors=True)


def import_session_zip(data: bytes, replace: bool = False) -> dict:
    tmp_root = WORK.parent / "_import_stage"
    tmp_root.mkdir(parents=True, exist_ok=True)
    tmp = tmp_root / f"{uuid.uuid4().hex}.zip"
    tmp.write_bytes(data)
    try:
        return import_session_file(tmp, replace=replace)
    finally:
        try:
            tmp.unlink(missing_ok=True)
        except OSError:
            pass
