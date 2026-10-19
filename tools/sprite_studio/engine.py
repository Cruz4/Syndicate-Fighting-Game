"""Shared sprite-studio engine: ticks, boxes, hue, smart drop routing."""
from __future__ import annotations

import hashlib
import io
import json
import math
import os
import re
import uuid
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image

from audio import clip_sound_info, push_sound
from catalog import (
    ASSETS,
    CUSTOM,
    FIGHTERS,
    ROSTER_PATH,
    WORK,
    draft_clip_dir,
    fighter_json_path,
    game_clip_dir,
    load_fighter_raw,
    load_json,
    load_manifest,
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


def load_png(path: Path) -> Image.Image:
    with Image.open(path) as im:
        return ensure_rgba(im.copy())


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
    "2h": "crouch_heavy", "jl": "air_l", "jm": "air_m", "jh": "air_h", "jk": "air_k",
    "j.l": "air_l", "j.m": "air_m", "j.h": "air_h", "j.k": "air_k",
}


def route_filename(name: str, clip_ids: list[str], current: str) -> str:
    stem = os.path.splitext(os.path.basename(name))[0].lower()
    compact = stem.replace(" ", "_")
    for cid in sorted(clip_ids, key=len, reverse=True):
        if cid and cid.lower() in compact:
            return cid
    token = re.sub(r"[_\-\s]*\d+$", "", compact)
    if token in INPUT_ALIASES:
        return INPUT_ALIASES[token]
    parts = re.split(r"[_\-\s]+", compact)
    for part in parts:
        if part in INPUT_ALIASES:
            return INPUT_ALIASES[part]
    return current


def new_frame_id() -> str:
    return uuid.uuid4().hex[:12]


def _bucket(kind: str) -> str:
    return "fx" if kind == "fx" else "clips"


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
    for i, name in enumerate(names):
        src = src_dir / name
        if not src.is_file():
            continue
        fid_ = new_frame_id()
        dest_name = f"{fid_}.png"
        load_png(src).save(dest / dest_name)
        frames.append({
            "id": fid_,
            "file": dest_name,
            "ticks": int(ticks[i]) if i < len(ticks) else 3,
            "name": name,
        })
    studio = (raw_clip.get("studio") or {}) if raw_clip else {}
    manifest.setdefault(bucket, {})[clip] = {
        "kind": kind,
        "frames": frames,
        "loop": bool(raw_clip.get("loop", False)),
        "desc": raw_clip.get("desc", ""),
        "params": studio.get("params") or {},
        "speed": float(studio.get("speed", 1.0)),
        "dirty": False,
    }
    save_manifest(fid, manifest)
    return manifest


def _sync_game(fid: str, clip: str, kind: str, commit: bool) -> None:
    if commit:
        push_clip(fid, clip, kind, live=True)


def add_frames(fid: str, clip: str, images: list[tuple[str, bytes]], kind="clip",
               mode="append", index=None, commit=True) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    bucket = _bucket(kind)
    entry = manifest[bucket][clip]
    dest = draft_clip_dir(fid, clip, kind)
    dest.mkdir(parents=True, exist_ok=True)
    new_frames = []
    for name, data in images:
        im = ensure_rgba(Image.open(io.BytesIO(data)))
        fid_ = new_frame_id()
        dest_name = f"{fid_}.png"
        im.save(dest / dest_name)
        new_frames.append({"id": fid_, "file": dest_name, "ticks": 3, "name": os.path.basename(name)})
    frames = list(entry.get("frames") or [])
    if mode == "replace":
        for old in frames:
            p = dest / old["file"]
            if p.is_file():
                p.unlink()
        frames = new_frames
    elif mode == "insert" and index is not None:
        i = max(0, min(int(index), len(frames)))
        frames = frames[:i] + new_frames + frames[i:]
    else:
        frames.extend(new_frames)
    entry["frames"] = frames
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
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


def set_ticks(fid: str, clip: str, ticks: list[int], kind="clip", commit=True) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    frames = entry.get("frames") or []
    for i, fr in enumerate(frames):
        if i < len(ticks):
            fr["ticks"] = max(1, int(ticks[i]))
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
            continue
        keep.append(fr)
    entry["frames"] = keep
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def update_clip_meta(fid: str, clip: str, patch: dict, kind="clip", commit=True) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    for key in ("loop", "desc", "params", "speed", "command", "label", "startup",
                "active", "recovery", "tier", "move_kind", "level", "budget", "group", "class"):
        if key in patch:
            entry[key] = patch[key]
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def apply_hue(fid: str, clip: str, frame_ids: list[str] | None, settings: dict, kind="clip", commit=True) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    want = set(frame_ids) if frame_ids else {f["id"] for f in entry.get("frames") or []}
    for fr in entry.get("frames") or []:
        if fr["id"] not in want:
            continue
        path = dest / fr["file"]
        if not path.is_file():
            continue
        im = apply_palette(
            load_png(path),
            hue_shift=float(settings.get("hue_shift", 0)),
            sat_mul=float(settings.get("sat_mul", 1)),
            val_mul=float(settings.get("val_mul", 1)),
            neutral_hue=float(settings.get("neutral_hue", 0)),
            neutral_amt=float(settings.get("neutral_amt", 0)),
            protect_skin=bool(settings.get("protect_skin", True)),
        )
        im.save(path)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def scale_around_origin(im: Image.Image, factor: float, origin=None) -> Image.Image:
    ox, oy = origin or (OX, OY)
    factor = max(0.25, min(3.0, float(factor)))
    src = ensure_rgba(im)
    if abs(factor - 1.0) < 0.001:
        return src
    bbox = src.getbbox()
    if not bbox:
        return src
    crop = src.crop(bbox)
    nw = max(1, int(round(crop.size[0] * factor)))
    nh = max(1, int(round(crop.size[1] * factor)))
    resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)
    px = int(round(ox + (bbox[0] - ox) * factor))
    py = int(round(oy + (bbox[1] - oy) * factor))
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
    ox, oy = origin or (OX, OY)
    src = ensure_rgba(im)
    deg = float(degrees)
    if abs(deg) < 0.05:
        return src
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    # Clockwise in y-down canvas space; inverse maps dest -> src.
    data = (
        c, s, ox - c * ox - s * oy,
        -s, c, oy + s * ox - c * oy,
    )
    return src.transform((CANVAS, CANVAS), Image.Transform.AFFINE, data, resample=Image.Resampling.BICUBIC)


def _frame_targets(fid: str, clip: str, kind: str, frame_ids: list[str] | None) -> tuple[set[int], set[str]]:
    before = clip_payload(fid, clip, kind).get("frames") or []
    if not frame_ids:
        return set(range(len(before))), set()
    want = {str(x) for x in frame_ids}
    return {i for i, fr in enumerate(before) if str(fr.get("id")) in want}, want


def apply_scale(fid: str, clip: str, frame_ids: list[str] | None, factor: float, kind="clip", commit=True) -> dict:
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
        scale_around_origin(load_png(path), factor, origin).save(path)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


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


def apply_move(fid: str, clip: str, frame_ids: list[str] | None, dx: float, dy: float, kind="clip", commit=True) -> dict:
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
        translate_image(load_png(path), dx, dy).save(path)
    entry["dirty"] = True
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
        rotate_around_origin(load_png(path), degrees, origin).save(path)
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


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
        del manifest[bucket][clip]
        save_manifest(fid, manifest)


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
        for i, fr in enumerate(draft["frames"]):
            path = dest / fr.get("file", "")
            stamp = int(path.stat().st_mtime_ns) if path.is_file() else i
            frames.append({
                "id": fr["id"],
                "index": i,
                "ticks": int(fr.get("ticks", 3)),
                "name": fr.get("name") or f"{i:02d}.png",
                "url": f"/cel/{fid}/{clip}/{i}?kind={kind}&src=draft&v={fr['id']}-{stamp}",
                "draft": True,
            })
        loop = bool(draft.get("loop", slot.get("loop")))
        desc = draft.get("desc") or slot.get("desc") or ""
        params = draft.get("params") or {}
        speed = float(draft.get("speed", slot.get("speed", 1)))
        dirty = bool(draft.get("dirty"))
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
        for i, name in enumerate(names):
            if not (folder / name).is_file():
                continue
            path = folder / name
            stamp = int(path.stat().st_mtime_ns) if path.is_file() else i
            frames.append({
                "id": f"game-{i}",
                "index": i,
                "ticks": int(ticks[i]) if i < len(ticks) else 3,
                "name": name,
                "url": f"/cel/{fid}/{clip}/{i}?kind={kind}&src=game&v={i}-{stamp}",
                "draft": False,
            })
        loop = bool(raw_clip.get("loop", slot.get("loop")))
        desc = raw_clip.get("desc") or slot.get("desc") or ""
        params = (raw_clip.get("studio") or {}).get("params") or {}
        speed = float((raw_clip.get("studio") or {}).get("speed", slot.get("speed", 1)))
        dirty = False

    su = slot.get("startup")
    ac = slot.get("active")
    rc = slot.get("recovery")
    phases = None
    if frames and su is not None and ac is not None and rc is not None:
        ticks = [f["ticks"] for f in frames]
        phases = _phase_map(ticks, int(su), int(ac), int(rc))
        for fr, ph in zip(frames, phases):
            fr["phase"] = ph

    warnings = []
    budget = int(slot.get("budget") or 0)
    if budget and frames and abs(len(frames) - budget) > 1:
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
        "desc": desc,
        "params": params,
        "speed": speed,
        "dirty": dirty,
        "draft": bool(draft),
        "total": int(sum(f["ticks"] for f in frames)),
        "warnings": warnings,
        "origin": fighter.get("origin") or [256, 430],
        "canvas": fighter.get("canvas") or [512, 512],
        "scale": fighter.get("scale", 1.0),
        "idle_top": fighter.get("idle_top", 320),
        "palettes": resolve_palettes(fid),
        "sound": clip_sound_info(fid, clip, slot),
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
    if kind == "fx":
        return f"res://assets/fighters/{fid}/fx/{clip}/{i:02d}.png"
    return f"res://assets/fighters/{fid}/{clip}/{i:02d}.png"


def push_clip(fid: str, clip: str, kind="clip", live=True) -> dict:
    manifest = ensure_draft(fid, clip, kind)
    entry = (manifest.get(_bucket(kind)) or {}).get(clip) or {}
    frames = entry.get("frames") or []
    dest = game_clip_dir(fid, clip, kind)
    dest.mkdir(parents=True, exist_ok=True)
    for old in dest.glob("*.png"):
        old.unlink()
    src_dir = draft_clip_dir(fid, clip, kind)
    raw = load_fighter_raw(fid)
    if not raw:
        raw = _blank_fighter(fid)
    scale = float(raw.get("scale", 1.0))
    idle_top = float(raw.get("idle_top", 320))
    paths = []
    ticks = []
    boxes = []
    for i, fr in enumerate(frames):
        im = load_png(src_dir / fr["file"])
        name = f"{i:02d}.png"
        im.save(dest / name)
        paths.append(_godot_path(fid, clip, i, kind))
        ticks.append(max(1, int(fr.get("ticks", 3))))
        boxes.append(measure(im, scale, idle_top))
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
            "total": int(sum(ticks)),
            "boxes": boxes,
            "desc": entry.get("desc", prev.get("desc", "")),
            "studio": studio,
        }
        _sync_move_data(raw, clip, entry)
        push_sound(fid, clip, raw)
    dest_json = FIGHTERS / f"{fid}.json"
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
    for kind, bucket in (("clip", "clips"), ("fx", "fx")):
        for clip, entry in list((manifest.get(bucket) or {}).items()):
            if entry is not None and "frames" in entry:
                push_clip(fid, clip, kind, live=False)
                pushed.append(clip)
    if manifest.get("palettes"):
        save_palettes(fid, manifest["palettes"], push=True, live=False)
    touch_live([fid])
    return {"ok": True, "clips": pushed}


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
    push_clip(fid, clip, kind, live=True)
    out = dict(manifest[bucket][clip])
    out["id"] = clip
    return out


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
    return ASSETS / fid / "portrait.png"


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
    path = portrait_file(fid)
    if path and path.is_file():
        im = load_png(path)
    else:
        info = get_portrait(fid)
        cel = resolve_cel_path(fid, str(info.get("clip") or "idle"), int(info.get("cel") or 0), "clip", "auto")
        if cel is None or not cel.is_file():
            return None
        sheet = load_png(cel)
        x, y, s = float(info["x"]), float(info["y"]), float(info["s"])
        im = sheet.crop((int(x), int(y), int(x + s), int(y + s)))
    buf = io.BytesIO()
    tight_square(im, 128).save(buf, format="PNG")
    return buf.getvalue()


def portrait_file(fid: str) -> Path | None:
    draft = portrait_draft_path(fid)
    if draft.is_file():
        return draft
    game = portrait_game_path(fid)
    if game.is_file():
        return game
    return None


def get_portrait(fid: str) -> dict:
    raw = load_fighter_raw(fid)
    manifest = load_manifest(fid)
    crop = dict(manifest.get("portrait") or raw.get("portrait") or default_portrait_crop(raw))
    path = portrait_file(fid)
    return {
        "x": float(crop.get("x", 171)),
        "y": float(crop.get("y", 90)),
        "s": float(crop.get("s", 170)),
        "clip": crop.get("clip") or "idle",
        "cel": int(crop.get("cel", 0)),
        "has_shot": path is not None,
        "url": f"/portrait/{fid}?v={int(path.stat().st_mtime) if path else 0}" if path else "",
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
        "file": f"res://assets/fighters/{fid}/portrait.png",
        "dirty": not push,
    }
    draft = portrait_draft_path(fid)
    draft.parent.mkdir(parents=True, exist_ok=True)
    im = ensure_rgba(Image.open(io.BytesIO(png)))
    if im.size != (256, 256):
        im = im.resize((256, 256), Image.Resampling.LANCZOS)
    im.save(draft)
    manifest = load_manifest(fid)
    manifest["portrait"] = framing
    save_manifest(fid, manifest)
    if push:
        dest = portrait_game_path(fid)
        dest.parent.mkdir(parents=True, exist_ok=True)
        im.save(dest)
        raw = load_fighter_raw(fid) or _blank_fighter(fid)
        raw["portrait"] = {
            "x": framing["x"],
            "y": framing["y"],
            "s": framing["s"],
            "file": framing["file"],
            "clip": framing["clip"],
            "cel": framing["cel"],
        }
        dest_json = FIGHTERS / f"{fid}.json"
        dest_json.parent.mkdir(parents=True, exist_ok=True)
        save_json(dest_json, raw)
        framing["dirty"] = False
        manifest["portrait"] = framing
        save_manifest(fid, manifest)
        _touch_roster(raw)
        touch_live([fid])
    return get_portrait(fid)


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
            zf.write(path, f"workspace/{rel}")
    return buf.getvalue()


def import_session_zip(data: bytes) -> dict:
    from catalog import SESSION_PATH, load_session, save_session

    with zipfile.ZipFile(io.BytesIO(data)) as zf:
        for info in zf.infolist():
            name = info.filename.replace("\\", "/").lstrip("/")
            if info.is_dir() or not name or ".." in name.split("/"):
                continue
            raw = zf.read(info)
            if name == "session.json" or name.endswith("/session.json"):
                try:
                    save_session(json.loads(raw.decode("utf-8")))
                except Exception:
                    pass
                continue
            rel = name[10:] if name.startswith("workspace/") else name
            dest = (WORK / rel).resolve()
            if WORK not in dest.parents and dest != WORK:
                continue
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(raw)
    if not SESSION_PATH.is_file():
        save_session({})
    for child in WORK.iterdir():
        if not child.is_dir() or child.name.startswith("_") or child.name.startswith("."):
            continue
        try:
            push_fighter(child.name)
        except Exception:
            continue
    return load_session()
