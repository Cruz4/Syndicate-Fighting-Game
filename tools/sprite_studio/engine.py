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
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageFile, ImageFilter

ImageFile.LOAD_TRUNCATED_IMAGES = True

from audio import clip_sound_info, push_sound
from catalog import (
    load_push_exclude,  # PUSH-EXCLUDE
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
# Commodious Spells' standing height is the roster average. Imports stay full
# size on disk; placement scales them onto the canvas from this height.
PLACE_AVERAGE = 230.0
PLACE_RATIO = {
    "commodious_spells": 1.00,
    "agent_404": 1.00,
    "byte_brawler": 1.00,
    "silent_verse": 1.00,
    "tidal_captain": 1.00,
    "ampstorm": 1.00,
    "chrome_fang": 1.00,
    "pink_noir": 1.00,
    "mudjaw": 0.98,
    "redline": 0.96,
    "candy_crash": 0.95,
    "homie_6b04f8": 1.00,
    "pencil_man_2f7791": 1.00,
    "wally_e1bc94": 1.00,
    "poo_dbf662": 1.00,
    "bass_riot": 0.93,
    "razor_veil": 0.93,
    "bass_knuckle": 0.90,
    "sauce_boss": 1.15,
    "gold_jackal": 1.16,
    "iron_bastion": 1.12,
    "iron_empress": 1.15,
    "algorithm": 1.12,
    "inkwraith": 1.12,
    "nocturne": 1.06,
    "ill_mask": 0.78,
    "ill_mask_fire": 0.90,
    "slipnote": 0.80,
    "memo_the_stick": 0.58,
}
CORE_HALF = 60
FRONT_DX = 72
ALPHA_T = 40
MIN_ROW_PX = 6


def ensure_rgba(im: Image.Image) -> Image.Image:
    if im.mode != "RGBA":
        im = im.convert("RGBA")
    # Screen plates stay wide. Fitting them into 512 is what made supers
    # look like a glow stuck to the body.
    if im.size[0] >= 900 and im.size[1] >= 640 and im.size[0] > im.size[1]:
        return im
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


# ---- FX canvas guard (inkwraith_plate_fix_20261029) --------------------------
# Super / finisher plates are 2400x1080 and move signatures 960x720
# (docs/FLASHIER_MOVES.md). ensure_rgba() fits anything that is not already wide
# into the 512 body canvas, which is how a big plate ended up squashed into a
# little square with hard straight cut lines. Every FX import / push path goes
# through fit_fx_canvas() instead: it pads (never crops) smaller art onto the FX
# canvas and only ever scales DOWN to fit, so not a fingernail is cut off.
FX_PLATE_CANVAS = (2400, 1080)
FX_SIG_CANVAS = (960, 720)


def fx_canvas_for(clip) -> tuple[int, int] | None:
    c = str(clip or "")
    if c.endswith("_plate"):
        return FX_PLATE_CANVAS
    if c.endswith("_sig"):
        return FX_SIG_CANVAS
    return None


def fx_fit_transform(size, clip) -> tuple[float, int, int, tuple[int, int]] | None:
    """(scale, dx, dy, canvas) that fit_fx_canvas applies to art of ``size``."""
    tgt = fx_canvas_for(clip)
    if tgt is None:
        return None
    w, h = int(size[0]), int(size[1])
    tw, th = tgt
    # Already at least as big as the FX canvas and landscape: keep as-is.
    if w >= tw and h >= th:
        return 1.0, 0, 0, (w, h)
    s = min(1.0, tw / max(1, w), th / max(1, h))
    nw, nh = max(1, int(round(w * s))), max(1, int(round(h * s)))
    return s, (tw - nw) // 2, (th - nh) // 2, (tw, th)


def fit_fx_canvas(im: Image.Image, clip) -> Image.Image:
    if im.mode != "RGBA":
        im = im.convert("RGBA")
    tf = fx_fit_transform(im.size, clip)
    if tf is None:
        return ensure_rgba(im)
    s, dx, dy, (tw, th) = tf
    if im.size == (tw, th):
        return im
    src = im
    if abs(s - 1.0) > 1e-6:
        src = im.resize((max(1, int(round(im.size[0] * s))), max(1, int(round(im.size[1] * s)))),
                        Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    canvas.alpha_composite(src, (dx, dy))
    return canvas


# ---- 512-crop FX drafts (fx_pin_push_20261029) -------------------------------
# The old 512 render bug left many <clip>_sig / _plate DRAFTS as a centred 512x512
# crop of the real 960x720 / 2400x1080 game art. Push (correctly) refuses those, so
# nothing about that FX reached the game - including the FX pin set on it, whose
# numbers are in 512-crop pixels. When every live draft cel is a lossless crop of
# the pushed game cel, restore the full game art into the draft (draft, _source,
# _orig) and carry the locked pin through the same offset. Anything else is left
# alone and push still refuses it.
def _fx_match_shift(D: Image.Image, G: Image.Image):
    """If FX-canvas image D is game cel G moved by an integer (dx, dy) (and cut at
    the 512 crop), return (G shifted onto the full canvas, (dx, dy)); else None."""
    if D.size != G.size:
        return None
    da = np.asarray(D).astype(np.int16)
    ga = np.asarray(G).astype(np.int16)
    am, bm = da[..., 3] > 8, ga[..., 3] > 8
    if am.sum() < 20 or bm.sum() < 20:
        return None
    F = np.fft.rfft2(am.astype(np.float32))
    H = np.fft.rfft2(bm.astype(np.float32))
    c = np.fft.irfft2(F * np.conj(H), s=am.shape)
    iy, ix = np.unravel_index(int(np.argmax(c)), c.shape)
    h, w = am.shape
    dy = iy - h if iy > h // 2 else iy
    dx = ix - w if ix > w // 2 else ix
    sh = np.zeros_like(ga)
    ys0, ys1 = max(0, -dy), min(h, h - dy)
    xs0, xs1 = max(0, -dx), min(w, w - dx)
    sh[ys0 + dy:ys1 + dy, xs0 + dx:xs1 + dx] = ga[ys0:ys1, xs0:xs1]
    vis = am
    ok = (np.abs(sh - da).max(axis=-1) <= 3) & vis
    if ok.sum() < 0.995 * vis.sum():
        return None
    # the draft must not hold opaque pixels the shifted game cel lacks
    if ((da[..., 3] > 8) & (sh[..., 3] <= 8)).sum() > 0.005 * vis.sum():
        return None
    return Image.fromarray(sh.astype(np.uint8), "RGBA"), (int(dx), int(dy))


def fx_crop_offset(fid: str, clip: str, manifest: dict | None = None) -> tuple[int, int] | None:
    tgt = fx_canvas_for(clip)
    if not tgt:
        return None
    m = manifest if manifest is not None else load_manifest(fid)
    ent = (m.get("fx") or {}).get(clip)
    if not isinstance(ent, dict):
        return None
    d = draft_clip_dir(fid, clip, "fx")
    for fr in ent.get("frames") or []:
        if not isinstance(fr, dict):
            continue
        p = d / str(fr.get("file") or "")
        try:
            with Image.open(p) as im:
                size = im.size
        except OSError:
            continue
        if size[0] >= tgt[0] and size[1] >= tgt[1]:
            return None
        tf = fx_fit_transform(size, clip)
        if tf is None or abs(tf[0] - 1.0) > 1e-6:
            return None
        return int(tf[1]), int(tf[2])
    return None


# ---- Draft <-> game FX geometry (fx_pin_fix_20261030) ---------------------------
# Studio's FX-on-body view draws the DRAFT cels; the game draws the PUSHED cels. When
# those are not the same picture geometry (512 drafts vs tight 439x243 game crops,
# centred 512 crops of 960x720 art, slightly rescaled imports...) one origin number
# lands on two different spots. The old fx_crop_offset assumed the game cel is always
# the full FX canvas with the draft centred in it, which is wrong for e.g. razor_veil
# (game 439x243): Heel Sweep showed under her in Studio and far above her head in game.
# Measure the real map  draft_px = s * game_px + t  from the art itself, and convert
# pins through it both ways.
_FX_MAP_CACHE: dict = {}


def _mask_bbox(path):
    with Image.open(path) as im:
        im = im.convert("RGBA")
        a = np.asarray(im)[..., 3] > 8
        size = im.size
    ys, xs = np.nonzero(a)
    if len(xs) < 20:
        return None, size, a
    return (int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())), size, a


def fx_draft_game_map(fid: str, clip: str, manifest: dict | None = None):
    """(s, tx, ty) with draft_px = s * game_px + t, or None when there is no draft,
    no pushed game row, or the two pictures cannot be lined up."""
    m = manifest if manifest is not None else load_manifest(fid)
    ent = (m.get("fx") or {}).get(clip)
    if not isinstance(ent, dict) or not ent.get("frames"):
        return None
    raw = load_fighter_raw(fid) or {}
    row = (raw.get("fx") or {}).get(clip) or {}
    gframes = row.get("frames") or []
    if not gframes:
        return None
    skip = {str(x) for x in ent.get("skip") or []}
    live = [fr for fr in ent["frames"] if isinstance(fr, dict) and not (fr.get("off") or str(fr.get("id")) in skip)]
    if not live:
        return None
    d = draft_clip_dir(fid, clip, "fx")
    gdir = game_clip_dir(fid, clip, "fx")
    pairs = []
    for i, fr in enumerate(live):
        gi = i if len(live) == len(gframes) else min(len(gframes) - 1, int(i * len(gframes) / len(live)))
        pairs.append((d / str(fr.get("file") or ""), gdir / os.path.basename(str(gframes[gi]))))
    key = (fid, clip)
    stamp = tuple(tuple(_file_stamp(p)) for pr in pairs for p in pr)
    hit = _FX_MAP_CACHE.get(key)
    if hit and hit[0] == stamp:
        return hit[1]
    sx, sy, xs_, ys_, same = [], [], [], [], 0
    for dp, gp in pairs:
        if not (dp.is_file() and gp.is_file()):
            continue
        try:  # fast path: pushed cel is byte-identical to the draft
            if dp.stat().st_size == gp.stat().st_size and dp.read_bytes() == gp.read_bytes():
                same += 1
                continue
        except OSError:
            pass
        db, dsz, da = _mask_bbox(dp)
        gb, gsz, ga = _mask_bbox(gp)
        if db is None or gb is None:
            continue
        if dsz == gsz and da.shape == ga.shape and (da != ga).sum() <= 0.002 * max(1, da.sum()):
            same += 1
            continue
        dw, dh = dsz
        gw, gh = gsz
        # an edge is only trusted when neither picture is cut there
        L = db[0] > 0 and gb[0] > 0
        R = db[2] < dw - 1 and gb[2] < gw - 1
        T = db[1] > 0 and gb[1] > 0
        B = db[3] < dh - 1 and gb[3] < gh - 1
        if L and R and gb[2] - gb[0] >= 16:
            sx.append((db[2] - db[0]) / float(gb[2] - gb[0]))
        if T and B and gb[3] - gb[1] >= 16:
            sy.append((db[3] - db[1]) / float(gb[3] - gb[1]))
        xs_.append((db, gb, L, R, T, B))
    if not xs_:
        res = (1.0, 0.0, 0.0) if same else None
        _FX_MAP_CACHE[key] = (stamp, res)
        return res
    allr = sx + sy
    s = float(np.median(allr)) if allr else 1.0
    if abs(s - 1.0) < 0.012:
        s = 1.0
    tx, ty = [], []
    for db, gb, L, R, T, B in xs_:
        if L:
            tx.append(db[0] - s * gb[0])
        if R:
            tx.append(db[2] - s * gb[2])
        if T:
            ty.append(db[1] - s * gb[1])
        if B:
            ty.append(db[3] - s * gb[3])
    if not tx or not ty or (np.std(tx) > 6 or np.std(ty) > 6):
        res = None
    else:
        res = (s, float(np.median(tx)), float(np.median(ty)))
    _FX_MAP_CACHE[key] = (stamp, res)
    return res


def fx_pin_to_game(fid: str, clip: str, pin, manifest: dict | None = None):
    """Studio pin (draft px) -> game origin (pushed-cel px)."""
    if not (isinstance(pin, (list, tuple)) and len(pin) >= 2):
        return pin
    mp = fx_draft_game_map(fid, clip, manifest)
    if mp is None:
        off = fx_crop_offset(fid, clip, manifest)
        if off:
            return [int(pin[0]) + off[0], int(pin[1]) + off[1]]
        return [int(round(float(pin[0]))), int(round(float(pin[1])))]
    s, tx, ty = mp
    return [int(round((float(pin[0]) - tx) / s)), int(round((float(pin[1]) - ty) / s))]


def fx_game_to_pin(fid: str, clip: str, org, manifest: dict | None = None):
    """Game origin -> where that same spot is on the Studio draft."""
    if not (isinstance(org, (list, tuple)) and len(org) >= 2):
        return org
    mp = fx_draft_game_map(fid, clip, manifest)
    if mp is None:
        off = fx_crop_offset(fid, clip, manifest)
        if off:
            return [int(org[0]) - off[0], int(org[1]) - off[1]]
        return [int(round(float(org[0]))), int(round(float(org[1])))]
    s, tx, ty = mp
    return [int(round(s * float(org[0]) + tx)), int(round(s * float(org[1]) + ty))]


def heal_cropped_fx_draft(fid: str, clip: str, dry_run: bool = False) -> dict | None:
    tgt = fx_canvas_for(clip)
    if not tgt:
        return None
    with fighter_io(fid):
        manifest = load_manifest(fid)
        ent = (manifest.get("fx") or {}).get(clip)
        if not isinstance(ent, dict) or not ent.get("frames"):
            return None
        off = fx_crop_offset(fid, clip, manifest)
        if off is None:
            return None
        raw = load_fighter_raw(fid) or {}
        row = (raw.get("fx") or {}).get(clip) or {}
        gframes = row.get("frames") or []
        skip = {str(x) for x in ent.get("skip") or []}
        live = [fr for fr in ent["frames"] if isinstance(fr, dict) and not (fr.get("off") or str(fr.get("id")) in skip)]
        if not live or len(live) != len(gframes):
            return None
        d = draft_clip_dir(fid, clip, "fx")
        gdir = game_clip_dir(fid, clip, "fx")
        pairs = []
        modes = []
        for i, fr in enumerate(live):
            dp = d / str(fr.get("file") or "")
            gp = gdir / os.path.basename(str(gframes[i]))
            if not dp.is_file():
                return None
            with Image.open(dp) as _im:
                if _im.size[0] >= tgt[0] and _im.size[1] >= tgt[1]:
                    return None
            dim = load_png(dp)
            D = fit_fx_canvas(dim, clip)
            got = None
            if gp.is_file():
                got = _fx_match_shift(D, fit_fx_canvas(load_png(gp), clip))
            if got is not None:
                # Same art as the game cel, maybe moved: rebuild it on the full
                # canvas from the uncut game pixels (nothing lost at the 512 edge).
                pairs.append((fr, dp, got[0]))
                modes.append("game" if got[1] == (0, 0) else f"game+shift{got[1]}")
                continue
            a = np.asarray(dim)[..., 3] > 8
            if a[0].any() or a[-1].any() or a[:, 0].any() or a[:, -1].any():
                return None  # new art that is cut at the 512 edge: cannot be healed
            pairs.append((fr, dp, D))  # new art fully inside 512: padding is lossless
            modes.append("pad")
        pin = ent.get("fx_origin") if ent.get("fx_origin_locked") else None
        new_pin = [int(pin[0]) + off[0], int(pin[1]) + off[1]] if isinstance(pin, list) and len(pin) >= 2 else None
        out = {"fighter": fid, "clip": clip, "cels": len(pairs), "offset": list(off),
               "pin_from": pin, "pin_to": new_pin, "dry_run": dry_run,
               "modes": sorted(set(modes))}
        if dry_run:
            return out
        keep = WORK / fid / "_healed_512" / "fx" / clip
        keep.mkdir(parents=True, exist_ok=True)
        orig_root = WORK / fid / "_orig" / "fx" / clip
        for fr, dp, full in pairs:
            shutil.copy2(dp, keep / dp.name)
            save_png(full, dp)
            sp = _cel_source_path(fid, clip, "fx", dp.name)
            if sp.is_file():
                shutil.copy2(dp, sp)
            for op in (orig_root / f"{fr.get('id')}.png", orig_root / dp.name):
                if op.is_file():
                    shutil.copy2(dp, op)
            fr.pop("acc", None)
        if new_pin is not None:
            ent["fx_origin"] = new_pin
            from catalog import set_fx_pin_record  # fx_pin_fix_20261030: keep sidecar in step
            set_fx_pin_record(fid, clip, new_pin)
        ent["canvas"] = [int(tgt[0]), int(tgt[1])]
        save_manifest(fid, manifest)
        print(f"healed 512-crop FX draft {fid}/{clip}: {len(pairs)} cels, pin {pin} -> {new_pin}")
        return out


# ---- Wide-canvas guard #2 (inkwraith_fx_cutoff_blank_20261029) --------------
# scale / rotate / flatten / size-lock used to render every cel onto a fixed
# 512x512 canvas. Run on an FX plate (2400x1080) or sig (960x720) that kept only
# the top-left 512 square: plates went blank, sigs got hard cut lines. Every
# render path now keeps the source canvas when it is bigger than 512.
def out_canvas_for(im: Image.Image) -> tuple[int, int]:
    w, h = im.size
    if w > CANVAS or h > CANVAS:
        return int(w), int(h)
    return CANVAS, CANVAS


FX_BLANK_PX = 40  # a cel with fewer opaque pixels than this counts as blank


def fx_opaque_px(im: Image.Image) -> int:
    a = np.asarray(im if im.mode == "RGBA" else im.convert("RGBA"))[:, :, 3]
    return int((a > 8).sum())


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
    # compress_level=1 is still lossless RGBA; drafts bake much faster than default 6.
    im.save(tmp, compress_level=1)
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


def load_png(path: Path, clip=None) -> Image.Image:
    last = None
    for attempt in range(8):
        try:
            with Image.open(path) as im:
                im.load()
                if clip is not None and fx_canvas_for(clip):
                    return fit_fx_canvas(im.copy(), clip)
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


def _world_box(x0: int, y_top: int, x1: int, y_bot: int, scale: float) -> list[int]:
    # Canvas y grows downward. Game boxes are y-up from the foot origin, already
    # multiplied by the same scale the fight uses to draw the sprite.
    return [
        int(round((x0 - OX) * scale)),
        int(round((OY - y_bot) * scale)),
        int(round((x1 - OX) * scale)),
        int(round((OY - y_top) * scale)),
    ]


def measure(im: Image.Image, scale: float = 1.0, idle_top_w: float = 320.0, pad: float = 0.0,
            fx: dict | None = None) -> dict | None:
    """Body box and hit area for the picture as it is now.

    core is the torso (what can be hit). front is the opaque pixels in front of
    that torso (where this picture hits). Nothing here moves or rescales the art.
    idle_top_w is unused; height comes from the pixels, not the old 320 lock.
    pad is the Studio "Extend" slider: percent of the drawing's own width/height
    added around both boxes so they are not flush to the pixels. 0 = tight.
    YOU grows pad% of width per side and pad/2% of height per side.
    HITS HERE grows pad% of width forward, pad/2% back, pad/2% of height up/down.
    fx: the move's FX overlay frame that plays with this cel (see move_fx_reach /
    _fx_for_cel). Its opaque pixels, placed in body space by the FX origin, are
    unioned into HITS HERE before reach / Extend, so a yap cone, breath, sweep arc
    or projectile flash that reaches past the body art is inside the red box.
    Strike / mouth / feet / rise FX only count from the lead line forward; a
    body-centred aura ("body" anchor) counts whole. YOU (core) stays the body.
    """
    del idle_top_w
    a = alpha_of(im)
    if not a.any():
        return None
    sc = float(scale) if scale else 1.0
    ys, xs = np.nonzero(a)
    x0, x1 = int(xs.min()), int(xs.max())
    y0, y1 = int(ys.min()), int(ys.max())
    bw = max(1, x1 - x0)
    bh = max(1, y1 - y0)
    # YOU wraps this drawing: head, feet, and whatever limb is out.
    # A small inset keeps one stray pixel from becoming the whole body.
    inset_x = max(1, int(bw * 0.04))
    inset_y = max(1, int(bh * 0.02))
    cx0, cx1 = x0 + inset_x, x1 - inset_x
    cy0, cy1 = y0 + inset_y, y1 - inset_y
    if cx1 - cx0 < 8:
        cx0, cx1 = x0, x1
    if cy1 - cy0 < 8:
        cy0, cy1 = y0, y1
    # HITS HERE runs from the chest through the leading fist or foot.
    lead = x0 + int(bw * 0.36)
    front_mask = a.copy()
    front_mask[:, : max(0, lead)] = False
    if front_mask.any():
        fys, fxs = np.nonzero(front_mask)
        fx0, fx1 = int(fxs.min()), int(fxs.max())
        fy0, fy1 = int(fys.min()), int(fys.max())
    else:
        fx0 = cx0 + max(0, (cx1 - cx0) // 3)
        fx1 = x1
        fy0 = cy0
        fy1 = cy1
    # A little reach past the tip — not a long poke, just less stingy.
    fxb = _fx_union_box(fx, lead) if fx else None
    if fxb is not None:
        fx0 = min(fx0, fxb[0])
        fy0 = min(fy0, fxb[1])
        fx1 = max(fx1, fxb[2])
        fy1 = max(fy1, fxb[3])
    # Occupied bounds (sprite front + FX pixels) before any padding; the FX pad
    # below is measured from these (kumba_fx_hit_sync_20261029).
    occ = (fx0, fy0, fx1, fy1)
    reach = max(6, int(bw * 0.09))
    x_lim = a.shape[1] - 1 if fxb is None else max(a.shape[1] - 1, fxb[2] + reach)
    fx1 = min(x_lim, fx1 + reach)
    vpad = max(2, int(bh * 0.04))
    y_lo = 0 if fxb is None else min(0, fxb[1] - vpad)
    y_hi = a.shape[0] - 1 if fxb is None else max(a.shape[0] - 1, fxb[3] + vpad)
    fy0 = max(y_lo, fy0 - vpad)
    fy1 = min(y_hi, fy1 + vpad)
    if fx1 <= fx0:
        fx1 = fx0 + 1
    if fy1 <= fy0:
        fy1 = fy0 + 1
    try:
        ext = max(0.0, min(100.0, float(pad or 0.0))) / 100.0
    except (TypeError, ValueError):
        ext = 0.0
    if ext > 0:
        ex = int(round(bw * ext))
        ey = int(round(bh * ext * 0.5))
        cx0, cx1 = cx0 - ex, cx1 + ex
        cy0, cy1 = cy0 - ey, cy1 + ey
        fx0 = fx0 - int(round(bw * ext * 0.5))
        fx1 = fx1 + ex
        fy0, fy1 = fy0 - ey, fy1 + ey
    if fxb is not None:
        # FX moves: red HIT sits ~10% outside the occupied sprite + FX bounds
        # (forward by fext of the reach width, fext/2 of its height up and down;
        # back too when the FX itself reaches behind the lead line, e.g. auras).
        # Never below FX_HIT_PAD_MIN, whatever the Extend slider says.
        fext = max(ext, FX_HIT_PAD_MIN / 100.0)
        uw = max(1, occ[2] - occ[0])
        uh = max(1, occ[3] - occ[1])
        fx1 = max(fx1, occ[2] + int(round(uw * fext)))
        fy0 = min(fy0, occ[1] - int(round(uh * fext * 0.5)))
        fy1 = max(fy1, occ[3] + int(round(uh * fext * 0.5)))
        if fxb[0] <= occ[0]:
            fx0 = min(fx0, occ[0] - int(round(uw * fext * 0.5)))
    top_cut = y0 + int(bh * 0.42)
    top_mask = a.copy()
    top_mask[top_cut:, :] = False
    top = None
    if top_mask.any():
        tys, txs = np.nonzero(top_mask)
        top = _world_box(int(txs.min()), int(tys.min()), int(txs.max()), int(tys.max()), sc)
    out = {
        "bbox": _world_box(x0, y0, x1, y1, sc),
        "core": _world_box(cx0, cy0, cx1, cy1, sc),
        "front": _world_box(fx0, fy0, fx1, fy1, sc),
        "top": top,
        "authored": True,
        "extend": round(ext * 100.0, 1),
    }
    if fxb is not None:
        out["fx_reach"] = _fx_keys(fx)
    return out


# ---- FX reach: move overlays (<clip>_sig / <clip>_plate) --------------------
# Same placement as the game (fighter_view.gd _sync_plate) and Studio's FX pin
# view (fx_pin.py / fx_pin.js): FX pixel (px, py) lands on body pixel
# (px - origin.x + body_origin.x, py - origin.y + body_origin.y), and body cel
# b of nb live cels shows FX frame floor(b * nf / nb).
_FX_MASK_CACHE: dict = {}


def _fx_mask_cols(path: Path) -> dict | None:
    try:
        st = Path(path).stat()
    except OSError:
        return None
    key = (str(path), st.st_mtime_ns, st.st_size)
    if key in _FX_MASK_CACHE:
        return _FX_MASK_CACHE[key]
    try:
        a = alpha_of(load_png(Path(path)))
    except Exception:
        return None
    cols = a.any(axis=0)
    if not cols.any():
        got = None
    else:
        xs = np.nonzero(cols)[0]
        sub = a[:, xs]
        ymin = sub.argmax(axis=0)
        ymax = a.shape[0] - 1 - sub[::-1].argmax(axis=0)
        got = {"xs": xs, "ymin": ymin, "ymax": ymax, "w": int(a.shape[1]), "h": int(a.shape[0])}
    if len(_FX_MASK_CACHE) > 512:
        _FX_MASK_CACHE.clear()
    _FX_MASK_CACHE[key] = got
    return got


def _fx_reach_box(fx: dict | None, lead: int) -> list[int] | None:
    """FX opaque bounds in body canvas pixels [x0, y0, x1, y1] (y down)."""
    if not fx:
        return None
    m = fx.get("mask")
    if not m:
        return None
    # k: FX texture px -> body px (1 for overlays; projectile sprite scale / fighter scale).
    k = float(fx.get("k", 1.0) or 1.0)
    dx, dy = float(fx.get("dx", 0)), float(fx.get("dy", 0))
    xs = m["xs"] * k + dx
    sel = np.ones(xs.shape, dtype=bool) if fx.get("aura") else (xs >= int(lead))
    if not sel.any():
        return None
    tail = max(0.0, k - 1.0)  # a scaled-up pixel covers k body px
    return [int(math.floor(xs[sel].min())), int(math.floor(m["ymin"][sel].min() * k + dy)),
            int(math.ceil(xs[sel].max() + tail)), int(math.ceil(m["ymax"][sel].max() * k + dy + tail))]


def _fx_parts(fx) -> list:
    if not fx:
        return []
    return [p for p in (fx if isinstance(fx, (list, tuple)) else [fx]) if p]


def _fx_union_box(fx, lead: int) -> list[int] | None:
    box = None
    for part in _fx_parts(fx):
        b = _fx_reach_box(part, lead)
        if b is None:
            continue
        box = b if box is None else [min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3])]
    return box


def _fx_keys(fx) -> str:
    seen = []
    for part in _fx_parts(fx):
        k = str(part.get("key") or "")
        if k and k not in seen:
            seen.append(k)
    return ",".join(seen)


def move_fx_reach(fid: str, clip: str, kind: str = "clip", raw: dict | None = None,
                  manifest: dict | None = None) -> dict | None:
    """The FX overlay the game draws over this body move, or None.

    Picks <clip>_plate for super / finisher / screen tiers and <clip>_sig for
    regular / style (the game shows nothing for other tiers). Frames come from
    the Studio draft when there is one, else the pushed game row. Origin: a
    Studio-locked draft pin, else the game row origin, else the draft origin,
    else the legacy default (exactly what fx_pin_info / the game use).
    """
    if kind != "clip" or str(clip).endswith(("_sig", "_plate")):
        return None
    try:
        from fx_pin import fx_pin_info
        info = fx_pin_info(fid, clip)
    except Exception:
        return None
    if not info.get("has_fx") or info.get("shows_in_game") is not True:
        return None
    key = str(info.get("fx_clip") or "")
    if not key:
        return None
    raw = raw if raw is not None else (load_fighter_raw(fid) or {})
    manifest = manifest if manifest is not None else load_manifest(fid)
    ent = (manifest.get("fx") or {}).get(key)
    ent = ent if isinstance(ent, dict) else {}
    row = (raw.get("fx") or {}).get(key)
    row = row if isinstance(row, dict) else {}
    paths: list[Path] = []
    ids: list[str] = []  # fx_scale_move_20261031: Studio FX frame id of each path
    from_game = False
    if ent.get("frames"):
        d = draft_clip_dir(fid, key, "fx")
        skip = {str(x) for x in (ent.get("skip") or [])}
        for fr in ent.get("frames") or []:
            if not isinstance(fr, dict) or fr.get("off") or str(fr.get("id")) in skip:
                continue
            fp = d / str(fr.get("file") or "")
            if fp.is_file():
                paths.append(fp)
                ids.append(str(fr.get("id")))
    if not paths:
        from_game = True
        try:
            from fx_anchor import resolve_path
        except Exception:
            resolve_path = None
        for gi, s in enumerate(row.get("frames") or []):
            fp = resolve_path(s) if resolve_path else None
            if fp is not None and Path(fp).is_file():
                paths.append(Path(fp))
                ids.append(f"game-{gi}")
    if not paths:
        return None
    xf_list, xf_scale = _fx_xf_plan(fid, key, row, ids, from_game)
    org = info.get("origin") or [0, 0]
    if ent.get("fx_origin_locked") and isinstance(ent.get("fx_origin"), list) and len(ent["fx_origin"]) >= 2:
        org = ent["fx_origin"]
    bo = info.get("body_origin") or [OX, OY]
    anchor = str(row.get("anchor") or info.get("anchor") or "")
    return {
        "key": key,
        "paths": paths,
        "dx": int(round(float(bo[0]) - float(org[0]))),
        "dy": int(round(float(bo[1]) - float(org[1]))),
        "aura": anchor == "body",
        "anchor": anchor,
        "origin": [int(round(float(org[0]))), int(round(float(org[1])))],
        "bo": [float(bo[0]), float(bo[1])],
        "xf": xf_list,
        "scale": xf_scale,
    }


def _fx_xf_plan(fid: str, key: str, row: dict, ids: list, from_game: bool):
    """fx_scale_move_20261031: per FX path [dx, dy, s] + whole-clip scale S.
    Draft FX: the Studio record (.fx_xf.json). Game FX: the pushed row's
    fx_scale / frame_xf (exactly what fighter_view.gd draws)."""
    out = []
    if from_game:
        S = _xf_num(row.get("fx_scale", 1.0), 1.0)
        gl = row.get("frame_xf") if isinstance(row.get("frame_xf"), list) else []
        for i in ids:
            try:
                n = int(str(i).split("-", 1)[1])
            except (IndexError, ValueError):
                n = -1
            out.append(_xf3(gl[n] if 0 <= n < len(gl) else None))
        return out, S
    try:
        from fx_pin import fx_xf_record
        rec = fx_xf_record(fid, key)
    except Exception:
        rec = {"scale": 1.0, "frames": {}}
    frames = rec.get("frames") or {}
    return [_xf3(frames.get(str(i))) for i in ids], _xf_num(rec.get("scale", 1.0), 1.0)


def _xf_num(v, d: float) -> float:
    try:
        f = float(v)
    except (TypeError, ValueError):
        return d
    if not math.isfinite(f) or f <= 0:
        return d
    return max(0.1, min(8.0, f))


def _xf3(v) -> tuple:
    if not isinstance(v, (list, tuple)) or len(v) < 3:
        return (0.0, 0.0, 1.0)
    try:
        dx, dy = float(v[0]), float(v[1])
    except (TypeError, ValueError):
        dx, dy = 0.0, 0.0
    if not (math.isfinite(dx) and math.isfinite(dy)):
        dx, dy = 0.0, 0.0
    return (dx, dy, _xf_num(v[2], 1.0))


# ---- Projectile FX rows (yap_wave, firebreath_cone, sick_cough_puff ...) -------
# The game links a separate FX row to a move only as its projectile sprite:
#   FighterDef._pick_fx(clip, kind): first fx key (not _sig/_plate) where the key
#     contains the clip name or the clip contains the key; else, for projectile
#     moves, any key containing "projectile"; else "" (an orb, no art).
#   Fighter: at move_tick == startup of a kind == "projectile" special,
#     MatchSim.spawn_projectile puts the shot centre 90 px ahead, 150 px up,
#     moving 10 px/tick (8.5 when tier != regular) x class proj_speed, alive
#     max(20, 160 x proj_life) ticks.
#   fight_scene: Sprite2D centred on the shot, scale 0.75 (x1.3 off-regular),
#     frame (age / 3) % n, flipped with the facing.
# Other kinds (strike / transform / cashout ...) get m["fx"] but nothing draws it.
_PROJ_KIT = {"Zoner": (1.32, 1.28), "Trapper": (0.68, 2.05)}  # class_kit.gd proj_speed, proj_life
_CLASS_MAP: dict | None = None


def _play_class(fid: str, raw: dict) -> str:
    named = str((raw or {}).get("play_class") or "").strip()
    if named:
        return named
    global _CLASS_MAP
    if _CLASS_MAP is None:
        try:
            _CLASS_MAP = load_json(FIGHTERS.parent / "play_class_map.json", {}) or {}
        except Exception:
            _CLASS_MAP = {}
    return str(_CLASS_MAP.get(fid, ""))


def _special_row(raw: dict, clip: str) -> dict | None:
    for s in (raw or {}).get("specials") or []:
        if isinstance(s, dict) and (s.get("clip") == clip or s.get("id") == clip):
            return s
    return None


def _pick_proj_fx(keys, clip: str) -> str:
    """Mirror of FighterDef._pick_fx."""
    rows = [str(k) for k in keys if k and not (str(k).endswith("_plate") or str(k).endswith("_sig"))]
    for k in rows:
        if k in clip or clip in k:
            return k
    for k in rows:
        if "projectile" in k:
            return k
    return ""


def _fx_row_paths(fid: str, key: str, raw: dict, manifest: dict) -> list[Path]:
    ent = (manifest.get("fx") or {}).get(key)
    ent = ent if isinstance(ent, dict) else {}
    row = (raw.get("fx") or {}).get(key)
    row = row if isinstance(row, dict) else {}
    paths: list[Path] = []
    if ent.get("frames"):
        d = draft_clip_dir(fid, key, "fx")
        skip = {str(x) for x in (ent.get("skip") or [])}
        for fr in ent.get("frames") or []:
            if not isinstance(fr, dict) or fr.get("off") or str(fr.get("id")) in skip:
                continue
            fp = d / str(fr.get("file") or "")
            if fp.is_file():
                paths.append(fp)
    if not paths:
        try:
            from fx_anchor import resolve_path
        except Exception:
            resolve_path = None
        for s in row.get("frames") or []:
            fp = resolve_path(s) if resolve_path else None
            if fp is not None and Path(fp).is_file():
                paths.append(Path(fp))
    return paths


def move_proj_reach(fid: str, clip: str, kind: str = "clip", raw: dict | None = None,
                    manifest: dict | None = None) -> dict | None:
    """The projectile FX row the game fires from this body move, or None."""
    if kind != "clip" or str(clip).endswith(("_sig", "_plate")):
        return None
    raw = raw if raw is not None else (load_fighter_raw(fid) or {})
    s = _special_row(raw, clip)
    if not s or str(s.get("kind") or "") != "projectile":
        return None
    manifest = manifest if manifest is not None else load_manifest(fid)
    game_fx = raw.get("fx") or {}
    keys = list(game_fx.keys()) + [k for k in (manifest.get("fx") or {}).keys() if k not in game_fx]
    key = _pick_proj_fx(keys, str(clip))
    if not key:
        return None
    paths = _fx_row_paths(fid, key, raw, manifest)
    if not paths:
        return None
    big = str(s.get("tier") or "") != "regular"
    spd, life = _PROJ_KIT.get(_play_class(fid, raw), (1.0, 1.0))
    try:
        su, ac, rc = int(s.get("startup") or 0), int(s.get("active") or 0), int(s.get("recovery") or 0)
    except (TypeError, ValueError):
        su, ac, rc = 0, 0, 0
    return {
        "key": key,
        "paths": paths,
        "spawn": su,
        "move_len": max(1, su + ac + rc),
        "speed": (8.5 if big else 10.0) * spd,
        "life": max(20, int(round(160.0 * life))),
        "ss": 0.75 * (1.3 if big else 1.0),
        "scale": float(raw.get("scale", 1.0) or 1.0),
        "spawn_x": 90.0,
        "y": 150.0,
    }


def _cel_move_ticks(frames: list, skip_ids, move_len: int) -> list:
    """Move tick at the middle of each cel (clip stretched over the move, as _phase_map)."""
    skip = {str(x) for x in (skip_ids or [])}
    live = []
    for i, fr in enumerate(frames):
        off = isinstance(fr, dict) and (fr.get("off") or str(fr.get("id")) in skip)
        if off:
            continue
        try:
            tk = max(1, int((fr or {}).get("ticks", 3)))
        except (TypeError, ValueError):
            tk = 3
        live.append((i, tk))
    total = sum(tk for _i, tk in live) or 1
    pos, t = {}, 0
    for i, tk in live:
        pos[i] = (t + tk * 0.5) * move_len / total
        t += tk
    out, last = [], None
    for i in range(len(frames)):
        if i in pos:
            last = pos[i]
        out.append(pos.get(i, last))
    return out


def _proj_for_cel(ctx: dict | None, move_tick) -> dict | None:
    if not ctx or move_tick is None:
        return None
    age = float(move_tick) - float(ctx["spawn"])
    if age < 0 or age > ctx["life"]:
        return None
    a = int(age)
    paths = ctx["paths"]
    m = _fx_mask_cols(paths[(a // 3) % len(paths)])
    if not m:
        return None
    ss, sc = float(ctx["ss"]), float(ctx["scale"]) or 1.0
    cx = ctx["spawn_x"] + a * ctx["speed"]
    return {
        "mask": m,
        "k": ss / sc,
        "dx": OX + (cx - m["w"] * 0.5 * ss) / sc,
        "dy": OY + (-ctx["y"] - m["h"] * 0.5 * ss) / sc,
        "aura": False,
        "key": ctx["key"],
        "proj_age": a,
    }


def _fx_parts_for_frames(fid: str, clip: str, kind: str, raw: dict, manifest: dict, frames: list,
                         skip_ids=None) -> list:
    """Per cel: the FX pieces on screen with it (overlay frame + projectile sprite)."""
    n = len(frames or [])
    out = [[] for _ in range(n)]
    if kind != "clip" or not n:
        return out
    octx = move_fx_reach(fid, clip, kind, raw, manifest)
    pctx = move_proj_reach(fid, clip, kind, raw, manifest)
    if not octx and not pctx:
        return out
    slots, live_n = _live_slots(frames, skip_ids)
    mticks = _cel_move_ticks(frames, skip_ids, pctx["move_len"]) if pctx else None
    for i in range(n):
        o = _fx_for_cel(octx, slots[i], live_n)
        if o:
            out[i].append(o)
        if pctx:
            pr = _proj_for_cel(pctx, mticks[i])
            if pr:
                out[i].append(pr)
    return out


HIT_EXTEND_DEFAULT = 10.0  # Studio Extend slider default (web/app.js HIT_EXTEND_DEFAULT)


def _refit_after_bake(fid: str, clip: str, kind: str, manifest: dict, entry: dict, targets, pad=None) -> int:
    """Pixels on these cels just changed: re-measure blue YOU + red HIT (+ FX reach)
    right here so boxes always travel with the art, whatever the browser does next.
    Extend: the cel's own last auto-fit Extend, else the Studio default."""
    if kind != "clip" or not targets:
        return 0
    try:
        raw = load_fighter_raw(fid) or {}
        scale = float(raw.get("scale", 1.0) or 1.0)
        idle_top = float(raw.get("idle_top", 320) or 320)
        frames = entry.get("frames") or []
        want = {id(fr) for fr in targets}
        plan = _fx_parts_for_frames(fid, clip, kind, raw, manifest, frames, entry.get("skip"))
        dest = draft_clip_dir(fid, clip, kind)
        jobs = []
        for i, fr in enumerate(frames):
            if id(fr) not in want:
                continue
            path = dest / str(fr.get("file") or "")
            if path.is_file():
                old = fr.get("box") if isinstance(fr.get("box"), dict) else {}
                ext = pad if pad is not None else old.get("extend", HIT_EXTEND_DEFAULT)
                jobs.append((fr, path, ext, plan[i] if i < len(plan) else None))

        def _m(job):
            fr, path, ext, fxc = job
            return fr, measure(load_png(path), scale, idle_top, ext, fxc)

        if len(jobs) > 1:
            with ThreadPoolExecutor(max_workers=min(8, len(jobs))) as pool:
                done = list(pool.map(_m, jobs))
        else:
            done = [_m(j) for j in jobs]
        n = 0
        for fr, m in done:
            if m:
                fr["box"] = m
                n += 1
        return n
    except Exception as err:  # never fail a bake on the box refit
        print(f"box refit after bake skipped for {fid}/{clip}: {err}")
        return 0


def _live_slots(frames: list, skip_ids=None) -> tuple[list[int], int]:
    """Per frame: its live (game) cel index; plus the live cel count."""
    skip = {str(x) for x in (skip_ids or [])}
    out, n = [], 0
    for fr in frames:
        off = isinstance(fr, dict) and (fr.get("off") or str(fr.get("id")) in skip)
        out.append(max(0, n - 1) if off else n)
        if not off:
            n += 1
    return out, max(1, n)


def _fx_for_cel(ctx: dict | None, live_i: int, live_n: int) -> dict | None:
    if not ctx:
        return None
    nf = len(ctx["paths"])
    idx = min(nf - 1, max(0, int(int(live_i) * nf / max(1, int(live_n)))))
    m = _fx_mask_cols(ctx["paths"][idx])
    if not m:
        return None
    out = {"mask": m, "dx": ctx["dx"], "dy": ctx["dy"], "aura": ctx["aura"],
           "key": ctx["key"], "fx_index": idx}
    # fx_scale_move_20261031: FX px p -> body px bo + (p - o_f) * k,
    # o_f = origin + (dx_f, dy_f), k = S * s_f (same as fighter_view.gd place_fx_overlay).
    xf = ctx.get("xf") or []
    v = xf[idx] if idx < len(xf) else (0.0, 0.0, 1.0)
    k = float(ctx.get("scale", 1.0) or 1.0) * float(v[2])
    if abs(k - 1.0) > 1e-6 or v[0] or v[1]:
        o = ctx.get("origin") or [0, 0]
        bo = ctx.get("bo") or [float(OX), float(OY)]
        ox, oy = float(o[0]) + float(v[0]), float(o[1]) + float(v[1])
        out["k"] = k
        out["dx"] = bo[0] - ox * k
        out["dy"] = bo[1] - oy * k
    return out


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


def _box_sig(b):
    if not isinstance(b, dict):
        return None
    return tuple(tuple(b.get(k) or ()) for k in ("bbox", "core", "front", "top"))


def reset_clip_boxes(fid: str, clip: str, indexes=None, kind="clip", pad: float = 0.0,
                     soft: bool = False, dry: bool = False) -> dict:
    """Re-measure blue YOU + red HIT from the current draft pixels (+ the move's FX reach).

    soft: only write (and mark the move dirty) when a box actually changes, and
    never create a draft for a move that only lives in the game (open-a-move fit).
    dry: measure and report how many cels would change; write nothing.
    """
    if soft or dry:
        manifest = load_manifest(fid)
        entry = (manifest.get(_bucket(kind)) or {}).get(clip)
        if entry is None or "frames" not in entry:
            if dry:
                return {"fit_changed": 0, "fit_skipped": "live"}
            data = clip_payload(fid, clip, kind)
            data["fit_changed"] = 0
            data["fit_skipped"] = "live"
            return data
    else:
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
    changed = 0
    fx_plan = _fx_parts_for_frames(fid, clip, kind, raw, manifest, frames, entry.get("skip"))
    for i, fr in enumerate(frames):
        if want is not None and i not in want:
            continue
        path = dest / fr.get("file", "")
        fxc = fx_plan[i]
        measured = measure(load_png(path), scale, idle_top, pad, fxc) if path.is_file() else None
        same = (_box_sig(measured) == _box_sig(fr.get("box"))) if measured else ("box" not in fr)
        if same and (soft or dry):
            continue
        if not same:
            changed += 1
        if dry:
            continue
        if measured:
            fr["box"] = measured
        else:
            fr.pop("box", None)
    if dry:
        return {"fit_changed": changed}
    if not soft or changed:
        entry["dirty"] = True
        save_manifest(fid, manifest)
    data = clip_payload(fid, clip, kind)
    data["fit_changed"] = changed
    return data


def reset_fighter_boxes(fid: str, pad: float = 0.0, soft: bool = False, skip=None) -> dict:
    """Refresh hit areas on every move of this fighter from the current draft art.

    soft: only touch moves whose boxes actually change (and only existing drafts).
    skip: ["kind/clip", ...] moves to leave alone (boxes dragged by hand).
    """
    skip_set = {str(x) for x in (skip or [])}
    done = []
    for clip, kind in iter_size_lock_targets(fid):
        if f"{kind}/{clip}" in skip_set:
            done.append({"id": clip, "kind": kind, "skipped": "hand"})
            continue
        try:
            data = reset_clip_boxes(fid, clip, None, kind, pad, soft=soft)
            row = {"id": clip, "kind": kind, "frames": len(data.get("frames") or []),
                   "changed": int(data.get("fit_changed") or 0)}
            if data.get("fit_skipped"):
                row["skipped"] = data["fit_skipped"]
            done.append(row)
        except Exception as e:  # one bad move must not stop the rest
            done.append({"id": clip, "kind": kind, "error": str(e)})
    # FX moves: the pushed game hit area follows the pushed FX too.
    try:
        fx_sync = sync_fx_hit_all(fid, pad if pad else None, draft=False, game=True, skip=skip_set)
    except Exception as e:
        fx_sync = [{"error": str(e)}]
    return {"ok": True, "clips": done, "fx_sync": fx_sync}


# ---- FX -> hit-area live sync (kumba_fx_hit_sync_20261029) -----------------
# Whenever a move's <clip>_sig / <clip>_plate FX changes size, position, origin
# (FX pin), frames (regen / import / revert) or is pushed, the body move's red
# HIT is re-measured from the CURRENT FX bounds (+ ~10%, see measure()):
#   * Studio draft boxes (manifest) use the draft FX + draft/locked pin.
#   * Game boxes (fighter JSON clips[<move>].boxes) use the pushed FX + game pin,
#     so the game's hit area always matches what the game draws.
# Hooks: _sync_game (every FX draft edit), revert_clip, push_clip (FX push),
# fx_pin.save_fx_pin, reset_fighter_boxes, /api/fx-hit-sync (Studio open-move).
FX_HIT_PAD_MIN = 10.0


def _fx_body_clip(clip: str) -> str:
    c = str(clip or "")
    for suf in ("_plate", "_sig"):
        if c.endswith(suf):
            return c[: -len(suf)]
    return c


def _file_stamp(p) -> list:
    try:
        st = Path(p).stat()
        return [Path(p).name, st.st_size, st.st_mtime_ns]
    except OSError:
        return [str(p), 0, 0]


def fx_hit_sig(fid: str, clip: str) -> str:
    """Fingerprint of everything that decides where a move's FX sits (draft + game).
    Studio re-syncs the move's hit area on open whenever this changes."""
    body = _fx_body_clip(clip)
    try:
        from fx_pin import fx_pin_info
        info = fx_pin_info(fid, body)
    except Exception:
        return ""
    if not info.get("has_fx"):
        return ""
    key = str(info.get("fx_clip") or "")
    raw = load_fighter_raw(fid) or {}
    manifest = load_manifest(fid)
    ent = (manifest.get("fx") or {}).get(key) or {}
    row = (raw.get("fx") or {}).get(key) or {}
    parts = [FX_HIT_PAD_MIN, key, info.get("origin"), info.get("shows_in_game"), raw.get("origin"),
             ent.get("fx_origin") if ent.get("fx_origin_locked") else None, row.get("anchor")]
    # fx_scale_move_20261031
    parts.append([info.get("fx_scale"), info.get("frame_xf"), row.get("fx_scale"), row.get("frame_xf")])
    d = draft_clip_dir(fid, key, "fx")
    parts.append([_file_stamp(d / str(fr.get("file") or "")) for fr in (ent.get("frames") or [])
                  if isinstance(fr, dict) and not fr.get("off")])
    g = game_clip_dir(fid, key, "fx")
    parts.append([_file_stamp(g / os.path.basename(str(f))) for f in (row.get("frames") or [])])
    return hashlib.sha1(json.dumps(parts, default=str).encode("utf-8")).hexdigest()[:16]


def _ext_of(old, pad) -> float:
    if pad is not None:
        try:
            return float(pad)
        except (TypeError, ValueError):
            pass
    try:
        v = float((old or {}).get("extend"))
        if v > 0:
            return v
    except (TypeError, ValueError):
        pass
    return HIT_EXTEND_DEFAULT


def sync_fx_hit(fid: str, clip: str, pad=None, draft: bool = True, game: bool = True,
                manifest: dict | None = None, save: bool = True) -> dict:
    """Re-fit the body move's red HIT from its FX's current size / placement.

    clip may be the body move or its _sig / _plate. draft: refit the Studio
    draft boxes (if the move has a draft). game: refit the pushed game boxes'
    front (+ fx_reach) from the pushed FX + game pin. Only writes on change.
    """
    body = _fx_body_clip(clip)
    out = {"body_clip": body, "draft_changed": 0, "game_changed": 0}
    try:
        from fx_pin import fx_pin_info
        info = fx_pin_info(fid, body)
    except Exception as err:
        out["skipped"] = f"fx info: {err}"
        return out
    if not info.get("has_fx"):
        out["skipped"] = "no_fx"
        return out
    out["fx_clip"] = info.get("fx_clip")
    raw = load_fighter_raw(fid) or {}
    scale = float(raw.get("scale", 1.0) or 1.0)
    idle_top = float(raw.get("idle_top", 320) or 320)
    man = manifest if manifest is not None else load_manifest(fid)
    if draft:
        entry = (man.get("clips") or {}).get(body)
        if isinstance(entry, dict) and entry.get("frames"):
            frames = entry["frames"]
            plan = _fx_parts_for_frames(fid, body, "clip", raw, man, frames, entry.get("skip"))
            dest = draft_clip_dir(fid, body, "clip")
            n = 0
            for i, fr in enumerate(frames):
                if not isinstance(fr, dict):
                    continue
                path = dest / str(fr.get("file") or "")
                if not path.is_file():
                    continue
                old = fr.get("box") if isinstance(fr.get("box"), dict) else {}
                m = measure(load_png(path), scale, idle_top, _ext_of(old, pad),
                            plan[i] if i < len(plan) else None)
                if not m:
                    continue
                if _box_sig(m) != _box_sig(old) or m.get("fx_reach") != old.get("fx_reach"):
                    fr["box"] = m
                    n += 1
            out["draft_changed"] = n
            if n and save and manifest is None:
                save_manifest(fid, man)
    if game:
        row = (raw.get("clips") or {}).get(body)
        boxes = row.get("boxes") if isinstance(row, dict) else None
        if isinstance(row, dict) and row.get("frames") and isinstance(boxes, list):
            # Game FX only: drop draft FX rows so the reach comes from the pushed
            # FX frames and the game pin (what the fight actually draws).
            gman = dict(man)
            gman["fx"] = {}
            names = [os.path.basename(str(f)) for f in row.get("frames") or []]
            folder = game_clip_dir(fid, body, "clip")
            plan = _fx_parts_for_frames(fid, body, "clip", raw, gman,
                                        [{"id": str(i)} for i in range(len(names))], None)
            # fx_pin_push_20261029: game cel i == i-th live Studio cel; use its Extend
            # so the game's red HIT is the same size Studio shows (was always default).
            dent = (man.get("clips") or {}).get(body)
            dlive = []
            if isinstance(dent, dict):
                dskip = {str(x) for x in dent.get("skip") or []}
                dlive = [f for f in dent.get("frames") or []
                         if isinstance(f, dict) and not (f.get("off") or str(f.get("id")) in dskip)]
            n = 0
            for i, name in enumerate(names):
                if i >= len(boxes) or not isinstance(boxes[i], dict):
                    continue
                path = folder / name
                if not path.is_file():
                    continue
                old = boxes[i]
                dbox = dlive[i].get("box") if i < len(dlive) and isinstance(dlive[i].get("box"), dict) else None
                m = measure(load_png(path), scale, idle_top, _ext_of(dbox or old, pad),
                            plan[i] if i < len(plan) else None)
                if not m:
                    continue
                if old.get("front") != m["front"] or old.get("fx_reach") != m.get("fx_reach"):
                    old["front"] = m["front"]
                    if m.get("fx_reach"):
                        old["fx_reach"] = m["fx_reach"]
                    else:
                        old.pop("fx_reach", None)
                    n += 1
            out["game_changed"] = n
            if n and save:
                save_json(fighter_save_path(fid), raw)
                touch_live([fid])
    return out


def sync_fx_hit_all(fid: str, pad=None, draft: bool = True, game: bool = True, skip=None) -> list:
    """sync_fx_hit for every move of this fighter that has a _sig / _plate FX."""
    raw = load_fighter_raw(fid) or {}
    skip_set = {str(x) for x in (skip or [])}
    bodies = []
    for key in (raw.get("fx") or {}):
        b = _fx_body_clip(key)
        if b != key and b not in bodies:
            bodies.append(b)
    for key in (load_manifest(fid).get("fx") or {}):
        b = _fx_body_clip(key)
        if b != key and b not in bodies:
            bodies.append(b)
    done = []
    for b in bodies:
        if f"clip/{b}" in skip_set:
            continue
        try:
            done.append(sync_fx_hit(fid, b, pad, draft=draft, game=game))
        except Exception as err:
            done.append({"body_clip": b, "error": str(err)})
    return done


def preview_cel_box(fid: str, clip: str, index: int, kind="clip", pad: float = 0.0) -> dict | None:
    """Measure one cel without saving (Extend slider ghost)."""
    manifest = load_manifest(fid)
    entry = (manifest.get(_bucket(kind)) or {}).get(clip) or {}
    frames = entry.get("frames") or []
    path = None
    if 0 <= int(index) < len(frames):
        path = draft_clip_dir(fid, clip, kind) / frames[int(index)].get("file", "")
    if path is None or not path.is_file():
        path = resolve_cel_path(fid, clip, int(index), kind)
    if not path or not Path(path).is_file():
        return None
    raw = load_fighter_raw(fid) or {}
    rows = frames
    if not rows:
        gc = (raw.get("clips") or {}).get(clip) or {}
        tk = gc.get("ticks")
        rows = [{"ticks": (tk[j] if isinstance(tk, list) and j < len(tk) else (tk if isinstance(tk, int) else 3))}
                for j in range(len(gc.get("frames") or []))]
    plan = _fx_parts_for_frames(fid, clip, kind, raw, manifest, rows, entry.get("skip"))
    fxc = plan[int(index)] if 0 <= int(index) < len(plan) else None
    return measure(load_png(Path(path)), float(raw.get("scale", 1.0)), float(raw.get("idle_top", 320)), pad, fxc)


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
    # FX draft edits (scale / move / rotate / warp / hue / frames): the body
    # move's draft hit area follows the FX right away (kumba_fx_hit_sync_20261029).
    if kind == "fx" and str(clip).endswith(("_sig", "_plate")):
        try:
            sync_fx_hit(fid, clip, draft=True, game=False)
        except Exception as err:  # never fail an edit on the hit refit
            print(f"fx hit sync skipped for {fid}/{clip}: {err}")
    return


def place_target(fid: str) -> float:
    return PLACE_AVERAGE * float(PLACE_RATIO.get(fid, 1.0))


def place_factor(fid: str) -> float:
    stored = (load_manifest(fid) or {}).get("place_factor")
    try:
        factor = float(stored)
    except (TypeError, ValueError):
        factor = 0.0
    if factor >= 0.15:
        return max(0.15, min(5.0, factor))
    return max(0.15, min(1.0, place_target(fid) / 320.0))


def place_new_import(fid: str, im: Image.Image) -> tuple[Image.Image, dict]:
    """Scale a full-size import onto the fighter's height and plant grounded feet.

    The returned transform is what composed the image. Callers keep the
    unscaled pixels as the source cel.
    """
    src = ensure_rgba(im)
    ident = {"sx": 1.0, "sy": 1.0, "rot": 0.0, "mx": 0.0, "my": 0.0}
    bbox = src.getbbox()
    if not bbox:
        return src, ident
    ch = bbox[3] - bbox[1]
    if ch < 40:
        return src, ident
    target = place_target(fid)
    grounded = bbox[3] >= OY - 28
    if grounded and ch > target * 1.08:
        factor = max(0.15, min(5.0, target / float(ch)))
    elif not grounded:
        factor = place_factor(fid)
        if abs(factor - 1.0) < 0.04:
            return src, ident
    else:
        return src, ident
    xf = {**ident, "sx": factor, "sy": factor}
    composed = scale_around_origin(src, sx=factor, sy=factor)
    if grounded:
        planted = composed.getbbox()
        if planted:
            dy = (OY - 1) - planted[3]
            if abs(dy) >= 1:
                xf["my"] = float(dy)
                composed = translate_image(composed, 0, dy)
    return composed, xf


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
            wide_fx = kind == "fx" and fx_canvas_for(clip) is not None
            im = fit_fx_canvas(opened, clip) if wide_fx else ensure_rgba(opened)
        except Exception:
            continue
        full = im
        xf = {"sx": 1.0, "sy": 1.0, "rot": 0.0, "mx": 0.0, "my": 0.0}
        if wide_fx:
            pass  # FX plates / signatures: never body-scale or shrink into 512.
        elif lock.get("on") and (lock.get("h") or lock.get("w")):
            im = scale_to_hw(im, int(lock.get("h") or 1), int(lock.get("w") or 1), origin)
            full = im
        else:
            im, xf = place_new_import(fid, full)
        fid_ = new_frame_id()
        dest_name = f"{fid_}.png"
        save_png(full, dest / dest_name)
        _copy_cel_source(fid, clip, kind, dest_name, dest / dest_name)
        if abs(float(xf.get("sx") or 1) - 1) > 0.001 or abs(float(xf.get("my") or 0)) >= 1:
            save_png(im, dest / dest_name)
        row = {"id": fid_, "file": dest_name, "ticks": 3, "name": os.path.basename(name)}
        if abs(float(xf.get("sx") or 1) - 1) > 0.001 or abs(float(xf.get("my") or 0)) >= 1:
            row["sx"] = xf["sx"]
            row["sy"] = xf["sy"]
            row["mx"] = xf["mx"]
            row["my"] = xf["my"]
        new_frames.append(row)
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


def _harden_alpha(im: Image.Image, solid: int = 48, dust: int = 12) -> Image.Image:
    """Keep HD colour, stop soft plates reading as glass - WITHOUT killing edge AA.

    Old version thresholded every pixel (>=48 -> 255, <12 -> 0). That turned the
    anti-aliased outline of every scaled cel into a hard stair-step, so outer
    edges (coats, hair, crystals) looked rough/spiky after any scale.

    Now only the *interior* is made solid: pixels >= solid whose whole 3x3
    neighbourhood is also >= solid, plus anything already near-opaque (>=240,
    e.g. AI art painted at alpha ~250). The 1-2px outline ramp is kept as-is.
    Faint dust is dropped only when it is not touching the body (resample halo).
    """
    src = im if im.mode == "RGBA" else im.convert("RGBA")
    arr = np.asarray(src, dtype=np.uint8).copy()
    a = arr[:, :, 3]
    solid_m = Image.fromarray(((a >= solid) * 255).astype(np.uint8), "L")
    interior = np.asarray(solid_m.filter(ImageFilter.MinFilter(3))) > 0
    near = np.asarray(solid_m.filter(ImageFilter.MaxFilter(3))) > 0
    out = a.copy()
    out[interior | (a >= 240)] = 255
    out[(a < dust) & ~near] = 0
    arr[:, :, 3] = out
    return Image.fromarray(arr, "RGBA")


def _resize_keep_solid(im: Image.Image, size: tuple[int, int], resample=None) -> Image.Image:
    """Resize with smooth LANCZOS in premultiplied alpha - keep the look and the AA edge.

    No UnsharpMask: that made upscales over-sharp and nudged brightness/colour.
    Resampling is done in premultiplied RGBa so transparent pixels' colour can't
    bleed dark/garbage fringes into the outline. Interior alpha is then hardened
    (edge-aware, see _harden_alpha) so coverage stays solid.

    Do not run ensure_rgba here. That pads a cropped body onto a 512 canvas, and
    scaling the padded square shrinks the fighter a second time.
    """
    src = im if im.mode == "RGBA" else im.convert("RGBA")
    nw, nh = max(1, int(size[0])), max(1, int(size[1]))
    if src.size == (nw, nh):
        return _harden_alpha(src)
    if resample is None:
        resample = Image.Resampling.LANCZOS
    if resample == Image.Resampling.NEAREST:
        out = src.resize((nw, nh), resample)
    else:
        out = src.convert("RGBa").resize((nw, nh), resample).convert("RGBA")
    return _harden_alpha(out)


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
    ow, oh = out_canvas_for(src)
    out = Image.new("RGBA", (ow, oh), (0, 0, 0, 0))
    src_x = 0 if px >= 0 else -px
    src_y = 0 if py >= 0 else -py
    dst_x = max(px, 0)
    dst_y = max(py, 0)
    cw = min(resized.size[0] - src_x, ow - dst_x)
    ch = min(resized.size[1] - src_y, oh - dst_y)
    if cw > 0 and ch > 0:
        part = resized.crop((src_x, src_y, src_x + cw, src_y + ch))
        _stamp(out, part, (dst_x, dst_y))
    return out


def _stamp(dest: Image.Image, src: Image.Image, xy: tuple[int, int]) -> None:
    """Alpha-composite src over dest at xy (xy may be negative).

    Was dest.paste(src, xy, src): with an RGBA mask PIL blends the alpha channel
    too, so edge alpha became a*a/255 and edge colour was darkened toward black -
    a thin, dark, crunchy fringe around every scaled/moved sprite.
    """
    x, y = int(xy[0]), int(xy[1])
    sx0, sy0 = max(0, -x), max(0, -y)
    dx0, dy0 = max(0, x), max(0, y)
    w = min(src.size[0] - sx0, dest.size[0] - dx0)
    h = min(src.size[1] - sy0, dest.size[1] - dy0)
    if w <= 0 or h <= 0:
        return
    part = src if src.mode == "RGBA" else src.convert("RGBA")
    if (sx0, sy0, w, h) != (0, 0, part.size[0], part.size[1]):
        part = part.crop((sx0, sy0, sx0 + w, sy0 + h))
    if dest.mode == "RGBA":
        dest.alpha_composite(part, dest=(dx0, dy0))
    else:
        dest.paste(part, (dx0, dy0), part)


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
        out = Image.new("RGBA", out_canvas_for(src), (0, 0, 0, 0))
        _stamp(out, turned, (px, py))
        return out
    # Rotate in premultiplied alpha with a smooth filter. The old path rotated
    # RGB over black (dark fringe) and alpha with NEAREST (jagged outline).
    out = src.convert("RGBa").rotate(
        -deg, resample=Image.Resampling.BICUBIC, expand=False, center=(cx, cy), fillcolor=(0, 0, 0, 0),
    ).convert("RGBA")
    return _harden_alpha(out)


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
    _refit_after_bake(fid, clip, kind, manifest, entry,
                      [fr for i, fr in enumerate(entry.get("frames") or [])
                       if not (frame_ids and i not in idxs and str(fr.get("id")) not in want)])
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
    cvw, cvh = out_canvas_for(src)
    th = max(1, min(cvh, int(th)))
    tw = max(1, min(cvw, int(tw)))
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
        inner = _resize_keep_solid(inner, (tw, th))
    resized = inner
    sx = tw / float(cw)
    sy = th / float(ch)
    px = int(round(ox + (bbox[0] - ox) * sx))
    py = int(round(oy + (bbox[1] - oy) * sy))
    px = max(0, min(cvw - tw, px))
    py = max(0, min(cvh - th, py))
    out = Image.new("RGBA", (cvw, cvh), (0, 0, 0, 0))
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
    ow, oh = (src.size if src.size[0] > CANVAS or src.size[1] > CANVAS else (CANVAS, CANVAS))
    out = Image.new("RGBA", (ow, oh), (0, 0, 0, 0))
    src_x = 0 if ox >= 0 else -ox
    src_y = 0 if oy >= 0 else -oy
    dst_x = max(ox, 0)
    dst_y = max(oy, 0)
    cw = min(src.size[0] - src_x, ow - dst_x)
    ch = min(src.size[1] - src_y, oh - dst_y)
    if cw > 0 and ch > 0:
        part = src.crop((src_x, src_y, src_x + cw, src_y + ch))
        _stamp(out, part, (dst_x, dst_y))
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
    _refit_after_bake(fid, clip, kind, manifest, entry,
                      [fr for i, fr in enumerate(entry.get("frames") or [])
                       if not (frame_ids and i not in idxs and str(fr.get("id")) not in want)])
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


# EDGE (studio_perf_20261028): every let-go used to resample the ALREADY
# resampled draft (0.76 -> 1.15 -> 1.2 ...), so big upscales were a blur of
# blurs with soft, ragged outlines. Each cel now keeps an immutable pristine
# copy (_orig/<clip>/<id>.png) plus the cumulative affine from that original,
# and every bake renders ONCE from the original. If the draft was changed by
# anything else (hue, size lock, undo, import...) its size/mtime no longer
# match fr["acc"]["sig"], so the current draft becomes the new original.
def _orig_dir(fid: str, clip: str, kind: str = "clip") -> Path:
    root = WORK / fid / "_orig"
    return root / "fx" / clip if kind == "fx" else root / clip


def _aff_mul(A, B):
    """A after B (x' = a x + b y + c, y' = d x + e y + f)."""
    a1, b1, c1, d1, e1, f1 = A
    a2, b2, c2, d2, e2, f2 = B
    return (a1 * a2 + b1 * d2, a1 * b2 + b1 * e2, a1 * c2 + b1 * f2 + c1,
            d1 * a2 + e1 * d2, d1 * b2 + e1 * e2, d1 * c2 + e1 * f2 + f1)


def _aff_inv(M):
    a, b, c, d, e, f = M
    det = a * e - b * d
    ia, ib, id_, ie = e / det, -b / det, -d / det, a / det
    return (ia, ib, -(ia * c + ib * f), id_, ie, -(id_ * c + ie * f))


def _live_affine(cur: Image.Image, origin, sx: float, sy: float, deg: float, dx: float, dy: float):
    """The exact geometry _compose_cel applies to `cur` (scale about origin,
    turn about the scaled content centre, then whole-pixel slide)."""
    ox, oy = float(origin[0]), float(origin[1])
    sx = max(0.15, min(5.0, float(sx)))
    sy = max(0.15, min(5.0, float(sy)))
    if abs(sx - 1.0) < 0.001 and abs(sy - 1.0) < 0.001:
        sx = sy = 1.0
    M = (sx, 0.0, ox - ox * sx, 0.0, sy, oy - oy * sy)
    if abs(float(deg)) >= 0.05:
        bb = cur.getbbox()
        if bb:
            cx0 = (bb[0] + bb[2] - 1) / 2.0
            cy0 = (bb[1] + bb[3] - 1) / 2.0
            cx = ox + (cx0 - ox) * sx
            cy = oy + (cy0 - oy) * sy
            th = math.radians(float(deg))
            co, si = math.cos(th), math.sin(th)
            R = (co, -si, cx - co * cx + si * cy, si, co, cy - si * cx - co * cy)
            M = _aff_mul(R, M)
    tx, ty = int(round(float(dx))), int(round(float(dy)))
    if tx or ty:
        M = (M[0], M[1], M[2] + tx, M[3], M[4], M[5] + ty)
    return M


def _render_affine(orig: Image.Image, M) -> Image.Image:
    """One high-quality resample of the pristine cel through M."""
    src = orig if orig.mode == "RGBA" else orig.convert("RGBA")
    out_wh = out_canvas_for(src)
    out = Image.new("RGBA", out_wh, (0, 0, 0, 0))
    bb = src.getbbox()
    if not bb:
        return out
    a, b, c, d, e, f = M
    if abs(b) < 1e-9 and abs(d) < 1e-9 and a > 0 and e > 0:
        crop = src.crop(bb)
        nw = max(1, int(round(crop.size[0] * a)))
        nh = max(1, int(round(crop.size[1] * e)))
        x0 = int(round(a * bb[0] + c))
        y0 = int(round(e * bb[1] + f))
        if (nw, nh) == crop.size:
            _stamp(out, crop, (x0, y0))
            return out
        _stamp(out, _resize_keep_solid(crop, (nw, nh)), (x0, y0))
        return out
    # Rotation / shear: shrink with LANCZOS first if the net scale is < 1
    # (affine sampling alone aliases on downscale), then one BICUBIC affine.
    det = abs(a * e - b * d)
    ps = math.sqrt(det) if det > 0 else 1.0
    work = src.convert("RGBa")
    if ps < 0.98:
        crop = work.crop(bb)
        nw = max(1, int(round(crop.size[0] * ps)))
        nh = max(1, int(round(crop.size[1] * ps)))
        small = crop.resize((nw, nh), Image.Resampling.LANCZOS)
        P = (nw / crop.size[0], 0.0, -bb[0] * nw / crop.size[0], 0.0, nh / crop.size[1], -bb[1] * nh / crop.size[1])
        work = small
        M = _aff_mul(M, _aff_inv(P))
    inv = _aff_inv(M)
    res = work.transform(out_wh, Image.Transform.AFFINE, inv,
                         resample=Image.Resampling.BICUBIC, fillcolor=(0, 0, 0, 0))
    return _harden_alpha(res.convert("RGBA"))


def _flatten_from_orig(fid, clip, kind, fr, path: Path, draft: Image.Image, origin,
                       sx, sy, degrees, dx, dy):
    """Return the new draft pixels rendered from the pristine original, or None."""
    try:
        acc = fr.get("acc") if isinstance(fr.get("acc"), dict) else None
        st = path.stat()
        od = _orig_dir(fid, clip, kind)
        orig = None
        if acc and list(acc.get("sig") or []) == [st.st_size, st.st_mtime_ns] and len(acc.get("m") or []) == 6:
            op = od / f"{acc.get('orig')}.png"
            if op.is_file():
                orig = load_png(op)
        if orig is None:
            oid = uuid.uuid4().hex[:12]
            od.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, od / f"{oid}.png")
            acc = {"orig": oid, "m": [1.0, 0.0, 0.0, 0.0, 1.0, 0.0]}
            orig = draft
        L = _live_affine(draft, origin, sx, sy, degrees, dx, dy)
        M = _aff_mul(L, tuple(float(v) for v in acc["m"]))
        det = M[0] * M[4] - M[1] * M[3]
        if not (0.0004 < abs(det) < 100.0):
            return None, None
        return _render_affine(orig, M), {"orig": acc["orig"], "m": [float(v) for v in M]}
    except Exception as err:  # never fail a bake on the quality path
        print(f"orig-flatten skipped for {fid}/{clip}: {err}")
        return None, None


def apply_xform(
    fid: str,
    clip: str,
    frame_ids: list[str] | None,
    kind: str = "clip",
    sx: float = 1.0,
    sy: float = 1.0,
    degrees: float = 0.0,
    dx: float = 0.0,
    dy: float = 0.0,
    warp: dict | None = None,
    commit: bool = True,
    _manifest: dict | None = None,
    _origin=None,
    _save_manifest: bool = True,
    flatten_live: bool = False,
    pad=None,
) -> dict:
    """Scale, turn, slide, and warp in one compose so a drag does not rewrite the cel four times.

    flatten_live=True burns the live preview onto the current draft pixels
    (what you see), resets stored geometry to identity, and refreshes source.
    That keeps let-go WYSIWYG even when draft and source+xf had drifted apart.
    """
    do_scale = abs(float(sx) - 1.0) >= 0.001 or abs(float(sy) - 1.0) >= 0.001
    do_rot = abs(float(degrees)) >= 0.05
    do_move = abs(float(dx)) >= 0.5 or abs(float(dy)) >= 0.5
    do_warp = _warp_is_active(warp)
    if _manifest is None:
        manifest = load_manifest(fid)
    else:
        manifest = _manifest
    entry = (manifest.get(_bucket(kind)) or {}).get(clip) or {}
    if not (do_scale or do_rot or do_move or do_warp):
        return entry
    if _origin is None:
        raw = load_fighter_raw(fid)
        origin = raw.get("origin") or [OX, OY]
    else:
        origin = _origin
    idxs, want = _frame_targets(fid, clip, kind, frame_ids)
    manifest = ensure_draft(fid, clip, kind)
    entry = manifest[_bucket(kind)][clip]
    dest = draft_clip_dir(fid, clip, kind)
    targets = []
    for i, fr in enumerate(entry.get("frames") or []):
        if frame_ids and i not in idxs and str(fr.get("id")) not in want:
            continue
        path = dest / fr["file"]
        if not path.is_file():
            continue
        if flatten_live:
            targets.append(fr)
            continue
        xf = _cel_xf(fr)
        if do_scale:
            xf["sx"] = max(0.15, min(5.0, xf["sx"] * float(sx)))
            xf["sy"] = max(0.15, min(5.0, xf["sy"] * float(sy)))
        if do_rot:
            xf["rot"] += float(degrees)
        if do_move:
            xf["mx"] += float(dx)
            xf["my"] += float(dy)
        if do_warp:
            xf["warp"] = warp
        _set_cel_xf(fr, xf)
        targets.append(fr)

    def _one(fr):
        if flatten_live:
            path = dest / fr["file"]
            draft = load_png(path)
            live_xf = {
                "sx": float(sx),
                "sy": float(sy),
                "rot": float(degrees),
                "mx": float(dx),
                "my": float(dy),
                "warp": warp,
            }
            out, acc = (None, None)
            if not _warp_is_active(warp):
                out, acc = _flatten_from_orig(fid, clip, kind, fr, path, draft, origin,
                                              sx, sy, degrees, dx, dy)
            if out is None:
                out = _compose_cel(draft, live_xf, origin)
            save_png(out, path)
            if acc is not None:
                try:
                    st = path.stat()
                    acc["sig"] = [st.st_size, st.st_mtime_ns]
                    fr["acc"] = acc
                except OSError:
                    fr.pop("acc", None)
            else:
                fr.pop("acc", None)
            # Geometry is now in the pixels. Keep hue metadata; clear geometry.
            hue = _cel_hue(fr)
            ident = {"sx": 1.0, "sy": 1.0, "rot": 0.0, "mx": 0.0, "my": 0.0, "warp": None}
            ident.update(hue)
            _set_cel_xf(fr, ident)
            _copy_cel_source(fid, clip, kind, fr.get("file") or "", path)
            return
        _save_composed_cel(fid, clip, kind, fr, dest, origin)

    if len(targets) <= 1:
        for fr in targets:
            _one(fr)
    else:
        workers = min(8, len(targets))
        with ThreadPoolExecutor(max_workers=workers) as pool:
            list(pool.map(_one, targets))
    _refit_after_bake(fid, clip, kind, manifest, entry, targets, pad=pad)
    entry["dirty"] = True
    if _save_manifest:
        save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


def apply_xform_many(
    fid: str,
    clips: list,
    sx: float = 1.0,
    sy: float = 1.0,
    degrees: float = 0.0,
    dx: float = 0.0,
    dy: float = 0.0,
    warp: dict | None = None,
    flatten_live: bool = False,
    pad=None,
) -> int:
    """Bake one transform onto many moves in one request (one compose pass each)."""
    rows = [row for row in (clips or []) if isinstance(row, dict) and row.get("id")]
    if not rows:
        return 0
    raw = load_fighter_raw(fid)
    origin = raw.get("origin") or [OX, OY]
    changed = 0
    for row in rows:
        clip = str(row["id"])
        kind = str(row.get("kind") or "clip")
        apply_xform(
            fid, clip, None, kind,
            sx=sx, sy=sy, degrees=degrees, dx=dx, dy=dy, warp=warp,
            commit=False, _origin=origin, _save_manifest=True,
            flatten_live=flatten_live, pad=pad,
        )
        changed += 1
    return changed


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
    _refit_after_bake(fid, clip, kind, manifest, entry,
                      [fr for i, fr in enumerate(entry.get("frames") or [])
                       if not (frame_ids and i not in idxs and str(fr.get("id")) not in want)])
    entry["dirty"] = True
    save_manifest(fid, manifest)
    _sync_game(fid, clip, kind, commit)
    return entry


HIST_ROOT = WORK / "_history"
HIST_KEEP = 48


def _hist_dir(fid: str, hid: str) -> Path:
    return HIST_ROOT / fid / hid


def _snapshot_file(src, dst):
    # Always real copies. Hardlinks share inodes, so a later in-place write
    # (or copy onto the live path) silently mutates the undo snapshot too.
    Path(dst).parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dst)


def prune_checkpoints(fid: str, keep: int = HIST_KEEP) -> None:
    root = HIST_ROOT / fid
    if not root.is_dir():
        return
    rows = [p for p in root.iterdir() if p.is_dir()]
    rows.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    # Drop at most two old trees per edit so one drag does not sit deleting dozens of copies.
    for old in rows[keep:keep + 2]:
        shutil.rmtree(old, ignore_errors=True)


def _safe_clip_id(clip: str) -> str:
    name = str(clip or "")
    if not re.fullmatch(r"[A-Za-z0-9_\-]+", name):
        raise ValueError("bad clip")
    return name


# PERF (studio_perf_20261028): undo snapshots used to be a FULL copy of the
# fighter workspace (200-600 MB, 20-60 s) while holding the fighter lock, which
# froze every GET/POST for that fighter (refresh, move switch, bakes). Now an
# unchanged file is hard-linked to the identical copy in a previous snapshot
# (history files are never written in place, so links are safe); only files
# whose size/mtime changed are really copied.
def _hist_prev_bases(fid: str, exclude: str, sub: str = "workspace", n: int = 4) -> list[Path]:
    root = HIST_ROOT / fid
    if not root.is_dir():
        return []
    rows = []
    for p in root.iterdir():
        if p.is_dir() and p.name != exclude:
            try:
                rows.append((p.stat().st_mtime, p))
            except OSError:
                continue
    rows.sort(key=lambda r: r[0], reverse=True)
    return [p / sub for _t, p in rows[:n]]


class _SnapDedup:
    def __init__(self, fid: str, hid: str, sub: str = "workspace"):
        self.prev = _hist_prev_bases(fid, hid, sub)
        self.linked = 0
        self.copied = 0

    def copy(self, src, dst, rel: str) -> None:
        st = os.stat(src)
        dst = Path(dst)
        dst.parent.mkdir(parents=True, exist_ok=True)
        for base in self.prev:
            cand = base / rel
            try:
                cs = os.stat(cand)
            except OSError:
                continue
            if cs.st_size == st.st_size and cs.st_mtime_ns == st.st_mtime_ns:
                try:
                    os.link(cand, dst)
                    self.linked += 1
                    return
                except OSError:
                    break
        shutil.copy2(src, dst)
        self.copied += 1


def _snap_skip(name: str) -> bool:
    return name.endswith(".tmp") or name.startswith(".")


def _snap_tree(src_root: Path, dst_root: Path, dd: "_SnapDedup", rel_prefix: str = "") -> None:
    src_root = Path(src_root)
    for dirpath, dirnames, filenames in os.walk(src_root):
        dirnames[:] = [d for d in dirnames if not _snap_skip(d)]
        relp = os.path.relpath(dirpath, src_root)
        relp = "" if relp == "." else relp.replace("\\", "/")
        if relp:
            (Path(dst_root) / relp).mkdir(parents=True, exist_ok=True)
        for fn in filenames:
            if _snap_skip(fn):
                continue
            r = f"{relp}/{fn}" if relp else fn
            full_rel = f"{rel_prefix}/{r}" if rel_prefix else r
            dd.copy(os.path.join(dirpath, fn), Path(dst_root) / r, full_rel)


def _sync_tree_from(saved_root: Path, live_root: Path) -> None:
    """Make live_root identical to saved_root, copying only files that differ."""
    saved_root = Path(saved_root)
    live_root = Path(live_root)
    live_root.mkdir(parents=True, exist_ok=True)
    keep_files = set()
    keep_dirs = {os.path.normcase(str(live_root))}
    for dirpath, _dirnames, filenames in os.walk(saved_root):
        relp = os.path.relpath(dirpath, saved_root)
        ldir = live_root if relp == "." else live_root / relp
        ldir.mkdir(parents=True, exist_ok=True)
        keep_dirs.add(os.path.normcase(str(ldir)))
        for fn in filenames:
            s_path = os.path.join(dirpath, fn)
            l_path = ldir / fn
            keep_files.add(os.path.normcase(str(l_path)))
            try:
                ss = os.stat(s_path)
                ls = os.stat(l_path)
                if ss.st_size == ls.st_size and ss.st_mtime_ns == ls.st_mtime_ns:
                    continue
            except OSError:
                pass
            tmp = l_path.with_name(f".{fn}.{uuid.uuid4().hex[:8]}.tmp")
            shutil.copy2(s_path, tmp)
            os.replace(tmp, l_path)
    for dirpath, _dirnames, filenames in os.walk(live_root, topdown=False):
        for fn in filenames:
            p = os.path.join(dirpath, fn)
            if os.path.normcase(p) not in keep_files:
                try:
                    os.unlink(p)
                except OSError:
                    pass
        if os.path.normcase(dirpath) not in keep_dirs:
            try:
                os.rmdir(dirpath)
            except OSError:
                pass


# ---- PERF (studio_perf_20261028): content-addressed undo store on the SSD ----
# G: is a spinning HDD. Every undo step used to write thousands of PNG copies
# (200-600 MB) into workspace/_history while HOLDING the fighter lock, so a
# single Import / Lock-transform / clip-settings edit froze refresh, move
# switching and bakes for 20-60 s. Now a checkpoint is one small JSON index
# (rel -> size, mtime, blob) on the NVMe drive, and only files whose size/mtime
# are new get copied once into a shared blob store. Undo copies back only the
# files that actually differ. Old workspace/_history steps still restore.
UNDO_ROOT = Path(os.environ.get("LOCALAPPDATA") or str(Path.home())) / "SyndicateSpriteStudio" / "undo"
UNDO_KEEP = 64
_UNDO_LOCKS: dict = {}
_UNDO_LOCKS_GUARD = __import__("threading").Lock()


def _undo_lock(fid: str):
    with _UNDO_LOCKS_GUARD:
        lk = _UNDO_LOCKS.get(fid)
        if lk is None:
            lk = __import__("threading").RLock()
            _UNDO_LOCKS[fid] = lk
        return lk


def _undo_dir(fid: str) -> Path:
    return UNDO_ROOT / fid


def _blob_name(rel: str, size: int, mtime_ns: int) -> str:
    h = hashlib.sha1(f"{rel}|{size}|{mtime_ns}".encode("utf-8")).hexdigest()[:24]
    ext = os.path.splitext(rel)[1].lower()[:8]
    return f"{h[:2]}/{h}{ext}"


def _cas_put(fid: str, src: Path, rel: str, st=None) -> list | None:
    """Make sure the blob for this exact file version exists. Returns [size, mtime_ns, blob]."""
    for _attempt in range(3):
        try:
            st = st or os.stat(src)
        except OSError:
            return None
        blob = _blob_name(rel, st.st_size, st.st_mtime_ns)
        bp = _undo_dir(fid) / "blobs" / blob
        if bp.is_file():
            return [st.st_size, st.st_mtime_ns, blob]
        bp.parent.mkdir(parents=True, exist_ok=True)
        tmp = bp.with_name(f".{bp.name}.{uuid.uuid4().hex[:6]}.tmp")
        try:
            shutil.copy2(src, tmp)
            st2 = os.stat(src)
            if st2.st_size != st.st_size or st2.st_mtime_ns != st.st_mtime_ns:
                tmp.unlink(missing_ok=True)
                st = None
                continue  # changed while copying: take the newer version
            os.replace(tmp, bp)
            return [st.st_size, st.st_mtime_ns, blob]
        except OSError:
            try:
                tmp.unlink(missing_ok=True)
            except OSError:
                pass
            return None
    return None


def _cas_walk(fid: str, root: Path, prefix: str = "") -> dict:
    files = {}
    root = Path(root)
    if root.is_file():
        got = _cas_put(fid, root, prefix or root.name)
        if got:
            files[prefix or root.name] = got
        return files
    if not root.is_dir():
        return files
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if not _snap_skip(d)]
        relp = os.path.relpath(dirpath, root)
        relp = "" if relp == "." else relp.replace("\\", "/")
        for fn in filenames:
            if _snap_skip(fn):
                continue
            r = f"{relp}/{fn}" if relp else fn
            full = f"{prefix}/{r}" if prefix else r
            got = _cas_put(fid, Path(dirpath) / fn, full)
            if got:
                files[full] = got
    return files


def _cas_write_index(fid: str, hid: str, data: dict) -> None:
    d = _undo_dir(fid) / "idx"
    d.mkdir(parents=True, exist_ok=True)
    tmp = d / f".{hid}.tmp"
    tmp.write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
    os.replace(tmp, d / f"{hid}.json")


def _cas_index(fid: str, hid: str) -> dict | None:
    p = _undo_dir(fid) / "idx" / f"{hid}.json"
    if not p.is_file():
        return None
    return json.loads(p.read_text(encoding="utf-8"))


def _cas_prune(fid: str) -> None:
    d = _undo_dir(fid) / "idx"
    if not d.is_dir():
        return
    rows = sorted(d.glob("*.json"), key=lambda p: p.stat().st_mtime, reverse=True)
    if len(rows) <= UNDO_KEEP + 8:
        return
    for p in rows[UNDO_KEEP:]:
        try:
            p.unlink()
        except OSError:
            pass
    keep = set()
    for p in rows[:UNDO_KEEP]:
        try:
            data = json.loads(p.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for key in ("files", "game_files"):
            for row in (data.get(key) or {}).values():
                keep.add(row[2])
        if data.get("fighter_json"):
            keep.add(data["fighter_json"][2])
    # Keep blobs of the files as they are right now too, so the next
    # whole-fighter undo step never has to re-copy the fighter from the HDD.
    live_root = WORK / fid
    for dirpath, dirnames, filenames in os.walk(live_root):
        dirnames[:] = [d for d in dirnames if not _snap_skip(d)]
        relp = os.path.relpath(dirpath, live_root)
        relp = "" if relp == "." else relp.replace("\\", "/")
        for fn in filenames:
            if _snap_skip(fn):
                continue
            try:
                st = os.stat(os.path.join(dirpath, fn))
            except OSError:
                continue
            keep.add(_blob_name(f"{relp}/{fn}" if relp else fn, st.st_size, st.st_mtime_ns))
    broot = _undo_dir(fid) / "blobs"
    for dirpath, _dn, filenames in os.walk(broot):
        sub = os.path.relpath(dirpath, broot).replace("\\", "/")
        for fn in filenames:
            if f"{sub}/{fn}" not in keep:
                try:
                    os.unlink(os.path.join(dirpath, fn))
                except OSError:
                    pass


def _cas_prune_bg(fid: str) -> None:
    def run():
        with _undo_lock(fid):
            try:
                _cas_prune(fid)
            except Exception as err:
                print(f"undo prune skipped for {fid}: {err}")
    __import__("threading").Thread(target=run, daemon=True).start()


_WARMED: set = set()


def warm_undo_store(fid: str) -> None:
    """Background: copy this fighter's files into the blob store once, so the
    first whole-fighter undo step does not have to (HDD reads are slow)."""
    if not fid or fid in _WARMED:
        return
    _WARMED.add(fid)

    def run():
        try:
            root = WORK / fid
            if not root.is_dir():
                return
            for dirpath, dirnames, filenames in os.walk(root):
                dirnames[:] = [d for d in dirnames if not _snap_skip(d)]
                relp = os.path.relpath(dirpath, root)
                relp = "" if relp == "." else relp.replace("\\", "/")
                for fn in filenames:
                    if _snap_skip(fn):
                        continue
                    r = f"{relp}/{fn}" if relp else fn
                    _cas_put(fid, Path(dirpath) / fn, r)
                    time.sleep(0.001)
        except Exception as err:
            print(f"undo warm skipped for {fid}: {err}")
    __import__("threading").Thread(target=run, daemon=True).start()


def _slice_rels(fid: str, clips: list) -> list[str]:
    root = WORK / fid
    rels = []
    seen = set()

    def _add(rel: str) -> None:
        rel = rel.replace("\\", "/").strip("/")
        if not rel or rel in seen or ".." in rel.split("/"):
            return
        seen.add(rel)
        rels.append(rel)

    _add("manifest.json")
    for row in clips or []:
        if not isinstance(row, dict):
            continue
        clip = _safe_clip_id(str(row.get("id") or ""))
        kind = "fx" if str(row.get("kind") or "") == "fx" else "clip"
        _add(str(draft_clip_dir(fid, clip, kind).relative_to(root)).replace("\\", "/"))
        _add(str(_source_clip_dir(fid, clip, kind).relative_to(root)).replace("\\", "/"))
    return rels


def checkpoint_slice(fid: str, clips: list) -> dict:
    """Snapshot just the manifest and the moves this edit rewrites."""
    hid = uuid.uuid4().hex[:12]
    rels = _slice_rels(fid, clips)
    root = WORK / fid
    files = {}
    dirs = []
    with _undo_lock(fid), fighter_io(fid):
        for rel in rels:
            src = root / rel
            if src.is_dir():
                dirs.append(rel)
                files.update(_cas_walk(fid, src, rel))
            elif src.is_file():
                got = _cas_put(fid, src, rel)
                if got:
                    files[rel] = got
        _cas_write_index(fid, hid, {"v": 2, "slice": True, "rels": rels, "dirs": dirs,
                                    "files": files, "at": time.time()})
    _cas_prune_bg(fid)
    return {"id": hid, "fighter": fid, "game": False, "slice": True}


def checkpoint_fighter(fid: str, include_game: bool = False) -> dict:
    hid = uuid.uuid4().hex[:12]
    src = WORK / fid
    data = {"v": 2, "slice": False, "game": bool(include_game), "at": time.time()}
    with _undo_lock(fid), fighter_io(fid):
        data["files"] = _cas_walk(fid, src) if src.is_dir() else {}
        if include_game:
            assets = assets_root(fid)
            data["game_files"] = _cas_walk(fid, assets, "") if assets.is_dir() else {}
            jp = fighter_json_path(fid)
            if jp.is_file():
                data["fighter_json"] = _cas_put(fid, jp, "__fighter__.json")
        _cas_write_index(fid, hid, data)
    _cas_prune_bg(fid)
    return {"id": hid, "fighter": fid, "game": include_game}


def _cas_restore_file(fid: str, row: list, live: Path) -> None:
    size, mtime_ns, blob = int(row[0]), int(row[1]), str(row[2])
    try:
        ls = os.stat(live)
        if ls.st_size == size and ls.st_mtime_ns == mtime_ns:
            return
    except OSError:
        pass
    bp = _undo_dir(fid) / "blobs" / blob
    if not bp.is_file():
        raise ValueError("That undo step is missing saved pictures.")
    live.parent.mkdir(parents=True, exist_ok=True)
    tmp = live.with_name(f".{live.name}.{uuid.uuid4().hex[:8]}.tmp")
    shutil.copy2(bp, tmp)
    os.replace(tmp, live)


def _cas_sync_dir(fid: str, files: dict, live_root: Path, prefix: str = "") -> None:
    """Make live_root (index rels under prefix) match the snapshot exactly."""
    want = {}
    pre = f"{prefix}/" if prefix else ""
    for rel, row in files.items():
        if prefix and not (rel == prefix or rel.startswith(pre)):
            continue
        sub = rel[len(pre):] if prefix else rel
        want[os.path.normcase(str(live_root / sub))] = (live_root / sub, row)
    for _k, (live, row) in want.items():
        _cas_restore_file(fid, row, live)
    if live_root.is_dir():
        for dirpath, dirnames, filenames in os.walk(live_root, topdown=False):
            for fn in filenames:
                if fn.startswith("."):
                    continue
                p = os.path.join(dirpath, fn)
                if os.path.normcase(p) not in want:
                    try:
                        os.unlink(p)
                    except OSError:
                        pass
            try:
                if dirpath != str(live_root) and not os.listdir(dirpath):
                    os.rmdir(dirpath)
            except OSError:
                pass


def _cas_restore(fid: str, data: dict) -> None:
    root = WORK / fid
    root.mkdir(parents=True, exist_ok=True)
    files = data.get("files") or {}
    if data.get("slice"):
        dirs = set(data.get("dirs") or [])
        for rel in data.get("rels") or []:
            rel = str(rel or "").replace("\\", "/").strip("/")
            if not rel or ".." in rel.split("/"):
                continue
            live = root / rel
            if rel in dirs:
                _cas_sync_dir(fid, files, live, rel)
            elif rel in files:
                _cas_restore_file(fid, files[rel], live)
            elif live.is_dir():
                shutil.rmtree(live, ignore_errors=True)
            elif live.is_file():
                live.unlink(missing_ok=True)
        return
    _cas_sync_dir(fid, files, root, "")
    if "game_files" in data:
        _cas_sync_dir(fid, data.get("game_files") or {}, assets_root(fid), "")
    if data.get("fighter_json"):
        _cas_restore_file(fid, data["fighter_json"], fighter_json_path(fid))


def _restore_slice(fid: str, src: Path) -> None:
    """Legacy workspace/_history slice restore."""
    spec = json.loads((src / "slice.json").read_text(encoding="utf-8"))
    root = WORK / fid
    saved_root = src / "workspace"
    root.mkdir(parents=True, exist_ok=True)
    for rel in spec.get("rels") or []:
        rel = str(rel or "").replace("\\", "/").strip("/")
        if not rel or ".." in rel.split("/"):
            continue
        saved = saved_root / rel
        live = root / rel
        if saved.is_dir():
            _sync_tree_from(saved, live)
        elif saved.is_file():
            live.parent.mkdir(parents=True, exist_ok=True)
            tmp = live.with_name(f".{live.name}.{uuid.uuid4().hex[:8]}.tmp")
            shutil.copy2(saved, tmp)
            os.replace(tmp, live)
        elif live.is_dir():
            shutil.rmtree(live, ignore_errors=True)
        elif live.is_file():
            live.unlink(missing_ok=True)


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
    out = _restore_checkpoint_inner(fid, hid, expect_rev)
    # pushfix_20261030: an Undo/Redo that carried game files (Push clip / Push to game
    # history) rewrote game/data + game/assets without bumping studio_live.json, so a
    # running `godot --path game` kept drawing the pre-undo art/pins. Tell it to reload.
    try:
        data = _cas_index(fid, hid) if re.fullmatch(r"[0-9a-f]{6,32}", str(hid or "")) else None
        if data is None or data.get("game") or data.get("fighter_json") or "game_files" in data:
            touch_live([fid])
    except Exception as err:
        print(f"live stamp after undo skipped for {fid}: {err}")
    # fx_pin_fix_20261030: Undo must never roll a saved FX pin back (Studio or game).
    try:
        from fx_pin import reapply_fx_pins
        if reapply_fx_pins(fid):
            from catalog import build_fighter
            out = build_fighter(fid)
    except Exception as err:
        print(f"fx pin reapply after undo skipped for {fid}: {err}")
    return out


def _restore_checkpoint_inner(fid: str, hid: str, expect_rev=None) -> dict:
    from catalog import build_fighter

    live_rev = int((load_manifest(fid).get("rev") or 0))
    # expect_rev is advisory only. Blocking undo when the client rev drifted
    # made Undo look broken for normal single-window edits.
    data = _cas_index(fid, hid) if re.fullmatch(r"[0-9a-f]{6,32}", str(hid or "")) else None
    if data is not None:
        with _undo_lock(fid), fighter_io(fid):
            _cas_restore(fid, data)
        manifest = load_manifest(fid)
        manifest["rev"] = live_rev
        save_manifest(fid, manifest)
        return build_fighter(fid)
    src = _hist_dir(fid, hid)
    if not src.is_dir():
        raise ValueError("That undo step is no longer available.")
    if (src / "slice.json").is_file():
        with fighter_io(fid):
            _restore_slice(fid, src)
        manifest = load_manifest(fid)
        manifest["rev"] = live_rev
        save_manifest(fid, manifest)
        return build_fighter(fid)
    work = src / "workspace"
    dest = WORK / fid
    with fighter_io(fid):
        if work.is_dir():
            _sync_tree_from(work, dest)
        else:
            dest.mkdir(parents=True, exist_ok=True)
    game_assets = src / "game_assets"
    if game_assets.is_dir():
        _sync_tree_from(game_assets, assets_root(fid))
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
    _refit_after_bake(fid, clip, kind, manifest, entry,
                      [fr for i, fr in enumerate(entry.get("frames") or [])
                       if not (frame_ids and i not in idxs and str(fr.get("id")) not in want)])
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
        if kind == "fx":
            _sync_game(fid, clip, kind, True)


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
        "fx_sig": fx_hit_sig(fid, clip) if kind == "clip" else "",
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


def resolve_cel_by_id(fid: str, clip: str, frame_id: str, kind="clip") -> Path | None:
    """Draft cel by frame id (stable across reorders) - used for versioned /cel URLs."""
    from catalog import load_manifest_ro
    draft = (load_manifest_ro(fid).get(_bucket(kind)) or {}).get(clip)
    if not draft or "frames" not in draft:
        return None
    for fr in draft.get("frames") or []:
        if str(fr.get("id")) == str(frame_id):
            p = draft_clip_dir(fid, clip, kind) / str(fr.get("file") or "")
            return p if p.is_file() else None
    return None


def resolve_cel_path(fid: str, clip: str, index: int, kind="clip", src="auto") -> Path | None:
    from catalog import load_manifest_ro
    manifest = load_manifest_ro(fid)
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
    # fx_pin_push_20261029: one read-modify-write of the fighter JSON at a time per
    # fighter (pin saves / hit sync take the same re-entrant lock).
    with fighter_io(fid):
        return _push_clip_locked(fid, clip, kind, live, skip)


def push_clip_with_fx(fid: str, clip: str, kind="clip", skip=None) -> dict:
    """pushfix_20261030: Studio "Push clip" on a MOVE (e.g. gator_crawl) used to push
    only the body cels. Its <clip>_sig / <clip>_plate FX - the art shown on the move in
    Studio's FX-on-body view - stayed in the draft, so FX edits never reached the game
    unless the FX clip itself was opened and pushed. Push the move's FX with it.
    An FX that push refuses (512 / blank draft) never blocks the body push; its saved
    Studio pin is still written to the game (reapply_fx_pins)."""
    out = push_clip(fid, clip, kind, skip=skip)
    c = str(clip or "")
    if kind != "clip" or c.endswith(("_sig", "_plate")):
        return out
    manifest = load_manifest(fid)
    fx_bucket = manifest.get("fx") or {}
    done, errs = [], []
    for suf in ("_sig", "_plate"):
        key = c + suf
        ent = fx_bucket.get(key)
        if not (isinstance(ent, dict) and ent.get("frames")):
            continue
        try:
            push_clip(fid, key, "fx")
            done.append(key)
        except ValueError as err:
            errs.append({"clip": key, "error": str(err)})
    if done or errs:
        try:
            from fx_pin import reapply_fx_pins
            reapply_fx_pins(fid)
        except Exception as err:
            print(f"fx pin reapply after push skipped for {fid}: {err}")
        touch_live([fid])
        out["fx_pushed"] = done
        if errs:
            out["fx_errors"] = errs
    return out


def _push_clip_locked(fid: str, clip: str, kind="clip", live=True, skip=None) -> dict:
    healed = None
    if kind == "fx" and fx_canvas_for(clip):
        try:
            healed = heal_cropped_fx_draft(fid, clip)
        except Exception as err:  # never block a push on the heal attempt
            print(f"fx 512-crop heal skipped for {fid}/{clip}: {err}")
    manifest = ensure_draft(fid, clip, kind)
    entry = (manifest.get(_bucket(kind)) or {}).get(clip) or {}
    frames = entry.get("frames") or []
    skip_ids = {str(x) for x in (skip if skip is not None else entry.get("skip") or []) if str(x).strip()}
    # OFF / skip cels stay out of Versus. Never fall back to including them.
    live_frames = [fr for fr in frames if not (fr.get("off") or str(fr.get("id")) in skip_ids)]
    all_disabled = bool(frames) and not live_frames
    dest = game_clip_dir(fid, clip, kind)
    src_dir = draft_clip_dir(fid, clip, kind)
    raw = load_fighter_raw(fid)
    if not raw:
        raw = _blank_fighter(fid)
    scale = float(raw.get("scale", 1.0))
    idle_top = float(raw.get("idle_top", 320))
    prepared = []
    missing = []
    for fr in live_frames:
        src = src_dir / str(fr.get("file") or "")
        if not src.is_file():
            missing.append(str(fr.get("file") or fr.get("id") or "?"))
            print(f"push {fid}/{clip}: draft cel missing on disk, skipped: {src.name}")
            continue
        if kind == "fx" and fx_canvas_for(clip):
            prepared.append((load_png(src, clip=clip), fr))
        else:
            prepared.append((load_png(src), fr))
    if live_frames and not prepared:
        raise ValueError(f"Push aborted for {clip}: draft pictures could not be read. Studio work was left as-is.")
    if kind == "fx" and fx_canvas_for(clip) and prepared:
        # Guard (inkwraith_fx_cutoff_blank_20261029): never let a squashed 512
        # draft or an all-blank draft overwrite full-canvas FX in the game.
        tw_, th_ = fx_canvas_for(clip)
        small = []
        for fr in live_frames:
            p_ = src_dir / str(fr.get("file") or "")
            try:
                with Image.open(p_) as _im:
                    if _im.size[0] < tw_ or _im.size[1] < th_:
                        small.append(_im.size)
            except OSError:
                pass
        if small and not os.environ.get("STUDIO_ALLOW_SMALL_FX"):
            raise ValueError(
                f"Push aborted for {clip}: {len(small)} draft cel(s) are {small[0][0]}x{small[0][1]}, "
                f"smaller than the {tw_}x{th_} FX canvas (squashed/cropped draft). Revert this FX in Studio "
                f"or re-import full-size art. Game files were left as-is.")
        blanks = [i for i, (im_, _fr) in enumerate(prepared) if fx_opaque_px(im_) < FX_BLANK_PX]
        if len(blanks) == len(prepared) or len(blanks) * 2 > len(prepared):
            raise ValueError(
                f"Push aborted for {clip}: {len(blanks)}/{len(prepared)} FX cels are blank. "
                f"Game files were left as-is.")
    if not prepared:
        if all_disabled:
            # Every cel is disabled — clear Versus for this clip.
            dest.mkdir(parents=True, exist_ok=True)
            for old in dest.glob("*.png"):
                if old.name.startswith("."):
                    continue
                try:
                    safe_unlink(old)
                except PermissionError:
                    continue
            paths, ticks, boxes = [], [], []
        elif dest.is_dir() and any(dest.glob("*.png")):
            raise ValueError(f"Push aborted for {clip}: no pictures to write. Existing game files were left as-is.")
        else:
            dest.mkdir(parents=True, exist_ok=True)
            paths, ticks, boxes = [], [], []
    else:
        dest.mkdir(parents=True, exist_ok=True)
        paths = []
        ticks = []
        boxes = []
        written = set()
        fx_plan = _fx_parts_for_frames(fid, clip, kind, raw, manifest, [fr for _im, fr in prepared], None)
        for i, (im, fr) in enumerate(prepared):
            name = f"{i:02d}.png"
            save_png(im, dest / name)
            written.add(name)
            paths.append(_godot_path(fid, clip, i, kind))
            ticks.append(max(1, int(fr.get("ticks", 3))))
            fxc = fx_plan[i]
            boxes.append(_merge_push_box(measure(im, scale, idle_top, fx=fxc), fr.get("box")))
        for old in dest.glob("*.png"):
            if old.name in written or old.name.startswith("."):
                continue
            try:
                safe_unlink(old)
            except PermissionError:
                continue
    if kind == "fx":
        var_row = {
            "frames": paths,
            "ticks": ticks[0] if ticks and len(set(ticks)) == 1 else ticks,
        }
        wide = str(clip).endswith("_plate") or str(clip).endswith("_sig")
        if wide and prepared:
            sample = prepared[0][0]
            var_row["plate"] = str(clip).endswith("_plate")
            var_row["signature"] = str(clip).endswith("_sig")
            var_row["canvas"] = [int(sample.size[0]), int(sample.size[1])]
            if str(clip).endswith("_sig"):
                var_row["origin"] = [
                    int(round(sample.size[0] * 0.25)),
                    int(round(sample.size[1] * 600 / 720)),
                ]
            else:
                var_row["origin"] = [
                    int(sample.size[0] // 2),
                    int(round(sample.size[1] * 880 / 1080)),
                ]
            # Smart anchor: pin the FX to the body part the move comes from
            # (mouth / feet / lead limb / torso) measured on this fighter's cels.
            # A hand-set origin on the previous row is kept as-is.
            prev_row = (raw.get("fx") or {}).get(clip) or {}
            try:
                from fx_anchor import is_hand_tuned, smart_row_origin
                prev_cv = prev_row.get("canvas")
                studio_pin = entry.get("fx_origin") if entry.get("fx_origin_locked") else None
                if isinstance(studio_pin, list) and len(studio_pin) >= 2:
                    # fx_pin_push_20261029: the pin saved in Studio's FX-on-body view
                    # (manifest fx_origin, FX-canvas px of this draft) is the truth.
                    # It used to lose to any older hand-tuned game origin, so a Push
                    # re-wrote the stale spot and the FX stayed on the floor in-game.
                    var_row["origin"] = [int(round(float(v))) for v in studio_pin[:2]]
                    var_row["origin_locked"] = True
                    var_row["origin_auto"] = False
                    var_row["anchor"] = str(prev_row.get("anchor") or "hand")
                    if "anchor_cel" in prev_row:
                        var_row["anchor_cel"] = prev_row["anchor_cel"]
                elif (is_hand_tuned(prev_row) and isinstance(prev_cv, list) and len(prev_cv) >= 2
                        and [int(prev_cv[0]), int(prev_cv[1])] != var_row["canvas"]
                        and isinstance(prev_row.get("origin"), list)):
                    # Canvas grew (e.g. a 512 plate padded onto 2400x1080): carry the
                    # hand pin through the same pad/scale so the FX stays on the body.
                    tf = fx_fit_transform(prev_cv, clip)
                    if tf is not None and list(tf[3]) == var_row["canvas"]:
                        s_, dx_, dy_, _ = tf
                        o = prev_row["origin"]
                        var_row["origin"] = [int(round(o[0] * s_ + dx_)), int(round(o[1] * s_ + dy_))]
                        for key in ("origin_locked", "origin_auto", "anchor", "anchor_cel"):
                            if key in prev_row:
                                var_row[key] = prev_row[key]
                    else:
                        smart = smart_row_origin(raw, str(clip), var_row, fx_frames=[im for im, _fr in prepared], force=True)
                        if smart:
                            var_row.update(smart)
                elif is_hand_tuned(prev_row):
                    for key in ("origin", "origin_locked", "origin_auto", "anchor", "anchor_cel"):
                        if key in prev_row:
                            var_row[key] = prev_row[key]
                elif entry.get("fx_origin_locked") and isinstance(entry.get("fx_origin"), list):
                    # Pinned in Studio's "FX on body" view before this FX was ever pushed.
                    var_row["origin"] = [int(v) for v in entry["fx_origin"][:2]]
                    var_row["origin_locked"] = True
                    var_row["origin_auto"] = False
                    var_row["anchor"] = "hand"
                else:
                    smart = smart_row_origin(raw, str(clip), var_row, fx_frames=[im for im, _fr in prepared])
                    if smart:
                        var_row.update(smart)
            except Exception as err:  # never block a push on the anchor guess
                print(f"fx anchor skipped for {fid}/{clip}: {err}")
            # fx_scale_move_20261031: Studio FX scale + per-frame move -> game row
            # (draft px == pushed px here, same as the studio_pin above).
            try:
                from fx_pin import apply_xf_to_row, fx_xf_record
                apply_xf_to_row(var_row, fx_xf_record(fid, str(clip)),
                                [str(fr.get("id")) for _im, fr in prepared], 1.0, True)
            except Exception as err:  # never block a push on the FX scale
                print(f"fx scale skipped for {fid}/{clip}: {err}")
        raw.setdefault("fx", {})[clip] = var_row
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
    hit_sync = None
    if kind == "fx" and str(clip).endswith(("_sig", "_plate")):
        # Pushed FX changed what the game draws: game + draft hit areas follow.
        try:
            hit_sync = sync_fx_hit(fid, clip)
        except Exception as err:
            print(f"fx hit sync after push skipped for {fid}/{clip}: {err}")
    if live:
        touch_live([fid])
    out = {"ok": True, "frames": len(paths), "path": str(dest)}
    if missing:
        out["missing_draft_cels"] = missing
    if healed:
        out["healed_512_crop"] = healed
    if hit_sync:
        out["hit_sync"] = hit_sync
    return out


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


def push_fighter(fid: str, on_clip=None) -> dict:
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
            if on_clip:  # PUSH-PROGRESS: report each clip as it lands
                try:
                    on_clip(fid, clip)
                except Exception:
                    pass
    if manifest.get("palettes"):
        save_palettes(fid, manifest["palettes"], push=True, live=False)
    portrait = push_portrait(fid, live=False)
    # fx_pin_fix_20261030: FX whose push was refused (e.g. 512 drafts) still get their
    # Studio pin written to the game, converted onto the game cel's own framing.
    pins_fixed = []
    try:
        from fx_pin import reapply_fx_pins
        pins_fixed = reapply_fx_pins(fid)
    except Exception as err:
        print(f"fx pin reapply after push skipped for {fid}: {err}")
    touch_live([fid])
    return {"ok": True, "clips": pushed, "fighter": fid, "errors": errors, "portrait": portrait,
            "fx_pins_fixed": [c for c, _o, _n in pins_fixed]}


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


# PUSH-PROGRESS (push_progress_20261029): one Push all at a time, with live
# progress the Studio polls via GET /api/push-progress.
import threading as _push_threading
PUSH_ALL_LOCK = _push_threading.Lock()
PUSH_PROGRESS: dict = {"running": False}


def push_progress() -> dict:
    p = dict(PUSH_PROGRESS)
    if p.get("started"):
        now = time.time() if p.get("running") else p.get("finished", time.time())
        p["elapsed"] = round(now - p["started"], 1)
        done, total = int(p.get("done_clips") or 0), int(p.get("total_clips") or 0)
        p["percent"] = round(100.0 * done / total, 1) if total else (100.0 if not p.get("running") else 0.0)
        p["eta"] = round(p["elapsed"] / done * (total - done), 1) if p.get("running") and done else None
    return p


def _count_push_clips(fid: str) -> int:
    try:
        m = load_manifest(fid)
    except Exception:
        return 0
    n = 0
    for bucket in ("clips", "fx"):
        for entry in (m.get(bucket) or {}).values():
            if entry is not None and "frames" in entry:
                n += 1
    return n


def push_all(include_excluded: bool = False) -> dict:
    # PUSH-EXCLUDE (push_exclude_20261029): bulk Push all skips fighters on the
    # exclude list entirely. push_fighter / push_clip are unchanged.
    if not PUSH_ALL_LOCK.acquire(blocking=False):
        raise RuntimeError("Push all is already running. Watch the progress bar; it will finish on its own.")
    try:
        return _push_all_locked(include_excluded)
    finally:
        PUSH_PROGRESS["running"] = False
        PUSH_PROGRESS["finished"] = time.time()
        PUSH_ALL_LOCK.release()


def _push_all_locked(include_excluded: bool) -> dict:
    fighters = []
    errors = []
    clips = 0
    all_ids = list_pushable_ids()
    skip = set() if include_excluded else set(load_push_exclude())
    ids = [f for f in all_ids if f not in skip]
    excluded = [f for f in all_ids if f in skip]
    per = {fid: _count_push_clips(fid) for fid in ids}
    PUSH_PROGRESS.clear()
    PUSH_PROGRESS.update({
        "running": True, "started": time.time(), "total_fighters": len(ids),
        "done_fighters": 0, "total_clips": sum(per.values()), "done_clips": 0,
        "fighter": None, "clip": None, "errors": 0, "excluded": len(excluded),
    })

    def _tick(fid, clip):
        PUSH_PROGRESS["done_clips"] = int(PUSH_PROGRESS.get("done_clips") or 0) + 1
        PUSH_PROGRESS["clip"] = clip

    for i, fid in enumerate(ids):
        PUSH_PROGRESS["fighter"] = fid
        PUSH_PROGRESS["fighter_index"] = i + 1
        before = int(PUSH_PROGRESS.get("done_clips") or 0)
        try:
            res = push_fighter(fid, on_clip=_tick)
            n = len(res.get("clips") or [])
            clips += n
            fighters.append({"id": fid, "clips": n, "portrait": res.get("portrait"), "errors": res.get("errors") or []})
            PUSH_PROGRESS["errors"] = int(PUSH_PROGRESS.get("errors") or 0) + len(res.get("errors") or [])
        except Exception as err:
            errors.append({"id": fid, "error": str(err)})
            PUSH_PROGRESS["errors"] = int(PUSH_PROGRESS.get("errors") or 0) + 1
        # keep the bar honest even if a fighter's clip count changed mid-push
        PUSH_PROGRESS["done_clips"] = max(int(PUSH_PROGRESS.get("done_clips") or 0), before + per.get(fid, 0))
        PUSH_PROGRESS["done_fighters"] = i + 1
    if ids:
        touch_live(ids)
    return {
        "ok": True, "fighters": fighters, "clips": clips, "errors": errors,
        "total": len(all_ids), "excluded": excluded,
    }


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


_UNIQ_MEMO: dict = {}


def _uniq_sig(fid: str):
    out = []
    for p in (WORK / fid / "manifest.json", fighter_json_path(fid)):
        try:
            st = p.stat()
            out.append((st.st_size, st.st_mtime_ns))
        except OSError:
            out.append(None)
    return tuple(out)


def uniqueness_report(fid: str) -> list[dict]:
    sig = _uniq_sig(fid)
    hit = _UNIQ_MEMO.get(fid)
    if hit and hit[0] == sig:
        return hit[1]
    res = _uniqueness_report(fid)
    _UNIQ_MEMO[fid] = (sig, res)
    return res


def _uniqueness_report(fid: str) -> list[dict]:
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
    _stamp(canvas, src, (-x0, -y0))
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
