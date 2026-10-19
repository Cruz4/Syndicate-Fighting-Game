"""
Unique move cels + locked fighter size.

  python generate_move_cels.py [--only byte_brawler,nocturne]

Reads each fighter JSON + that fighter's own PNGs, writes unique clips per
button family, expands specials/system moves to bible budgets, and locks
idle_top to LOCKED_HEIGHT (320) with remasured boxes.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os

import numpy as np
from PIL import Image

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
GAME = os.path.join(ROOT, "game")
DATA = os.path.join(GAME, "data", "fighters")
CANVAS = 512
OX, OY = 256, 430
LOCKED_HEIGHT = 320.0
ALPHA_T = 40
MIN_ROW_PX = 6
CORE_HALF = 60
FRONT_DX = 72

QUICK = 8
MEDIUM = 14
LONG = 20
SUPER_N = 24
BLOCK_N = 8
SYSTEM_N = 16

# clip -> (budget, recipe, source preference)
SPECS = {
    "light_quick": (QUICK, "jab", ["light_quick", "idle"]),
    "light_b": (QUICK, "cross", ["light_b", "light_quick", "idle"]),
    "light_c": (QUICK, "hook", ["light_c", "light_quick", "idle"]),
    "elbow": (MEDIUM, "upper", ["elbow", "light_quick", "idle"]),
    "heavy_b": (MEDIUM, "kick", ["heavy_b", "low_sweep", "heavy_normal", "idle"]),
    "heavy_normal": (LONG, "heavy", ["heavy_normal", "idle"]),
    "crouch_light": (QUICK, "crouch_jab", ["crouch_light", "crouch", "idle"]),
    "low_sweep": (MEDIUM, "sweep", ["low_sweep", "crouch", "idle"]),
    "crouch_heavy": (LONG, "crouch_heavy", ["crouch_heavy", "heavy_normal", "crouch", "idle"]),
    "air_l": (QUICK, "air_jab", ["air_l", "aerial_attack", "jump", "idle"]),
    "air_m": (MEDIUM, "air_cross", ["air_m", "aerial_attack", "jump", "idle"]),
    "air_h": (LONG, "air_heavy", ["air_h", "aerial_attack", "heavy_normal", "jump", "idle"]),
    "air_k": (MEDIUM, "air_kick", ["air_k", "aerial_attack", "jump", "idle"]),
    "stand_block": (BLOCK_N, "stand_guard", ["stand_block", "counter_parry", "idle"]),
    "crouch_block": (BLOCK_N, "crouch_guard", ["crouch_block", "crouch", "idle"]),
    "chase": (SYSTEM_N, "chase", ["chase", "dash", "walk_forward", "idle"]),
    "crash": (SYSTEM_N, "crash", ["crash", "heavy_normal", "idle"]),
    "exchange": (SYSTEM_N, "exchange", ["exchange", "teleport", "dash", "idle"]),
    "reflect": (SYSTEM_N, "reflect", ["reflect", "counter_parry", "idle"]),
    "surge": (SYSTEM_N, "surge", ["surge", "charge", "idle"]),
}

SLOT_CLIP = {
    "5L": "light_quick", "5L2": "light_b", "5L3": "light_c",
    "5K": "heavy_b", "5H": "heavy_normal",
    "2L": "crouch_light", "2K": "low_sweep", "2H": "crouch_heavy",
    "jL": "air_l", "jM": "air_m", "jH": "air_h", "jK": "air_k",
    "5M": "elbow",
}

PACK_KEEP = {
    "idle", "walk_forward", "walk_backward", "crouch", "jump", "dash", "run",
    "charge", "teleport", "counter_parry", "light_hit_reaction",
    "heavy_hit_reaction", "knockout", "aerial_attack",
}

# Peak pose per recipe: (rot, sx, sy, tx, ty) at strike. Wind-up is the inverse * 0.55.
RECIPES = {
    "jab":          (8.0, 1.05, 0.97, 26.0, -3.0),
    "cross":        (-12.0, 1.08, 0.95, 38.0, -2.0),
    "hook":         (16.0, 1.03, 0.94, 22.0, -10.0),
    "upper":        (-15.0, 0.97, 1.08, 10.0, -26.0),
    "kick":         (18.0, 1.10, 0.92, 34.0, -8.0),
    "heavy":        (-9.0, 1.12, 0.93, 46.0, -4.0),
    "crouch_jab":   (6.0, 1.07, 0.84, 20.0, 6.0),
    "sweep":        (4.0, 1.20, 0.78, 28.0, 10.0),
    "crouch_heavy": (-11.0, 1.10, 0.82, 32.0, 4.0),
    "air_jab":      (11.0, 1.04, 0.96, 16.0, -8.0),
    "air_cross":    (-8.0, 1.06, 0.95, 24.0, -6.0),
    "air_heavy":    (17.0, 1.10, 0.90, 30.0, -12.0),
    "air_kick":     (-22.0, 1.08, 0.88, 20.0, 14.0),
    "stand_guard":  (-7.0, 0.96, 0.94, -12.0, -4.0),
    "crouch_guard": (-5.0, 1.02, 0.76, -10.0, 8.0),
    "chase":        (10.0, 1.14, 0.90, 42.0, -6.0),
    "crash":        (-8.0, 1.08, 0.96, 30.0, -10.0),
    "exchange":     (22.0, 0.88, 1.06, 8.0, -14.0),
    "reflect":      (-14.0, 0.94, 1.02, -16.0, -6.0),
    "surge":        (0.0, 1.10, 1.08, 0.0, -12.0),
    "special":      (9.0, 1.08, 0.94, 28.0, -8.0),
    "super":        (-12.0, 1.14, 0.90, 36.0, -14.0),
}


def res_to_path(rel: str) -> str:
    return os.path.join(GAME, rel.replace("res://", "").replace("/", os.sep))


def load_im(rel: str):
    p = res_to_path(rel)
    if not os.path.isfile(p):
        return None
    return Image.open(p).convert("RGBA")


def alpha_of(im):
    return np.asarray(im)[:, :, 3] > ALPHA_T


def top_row(a):
    rows = np.nonzero(a.sum(axis=1) >= MIN_ROW_PX)[0]
    if len(rows) == 0:
        rows = np.nonzero(a.any(axis=1))[0]
    return int(rows.min()) if len(rows) else OY


def box_of(dx, up, mask):
    if not mask.any():
        return None
    return [int(dx[mask].min()), int(up[mask].min()), int(dx[mask].max()), int(up[mask].max())]


def measure(im, scale, idle_top_w):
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


def translate(im, dx, dy):
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.paste(im, (int(round(dx)), int(round(dy))))
    return out


def harden(im: Image.Image) -> Image.Image:
    """Binary alpha — no fringe, no double-exposed silhouette."""
    arr = np.array(im, dtype=np.uint8, copy=True)
    if arr.ndim == 3 and arr.shape[2] == 4:
        a = arr[:, :, 3]
        solid = a >= 128
        arr[:, :, 3] = np.where(solid, 255, 0)
        arr[:, :, :3] = np.where(solid[:, :, None], arr[:, :, :3], 0)
    return Image.fromarray(arr, "RGBA")


def affine(im, rot_cw=0.0, sx=1.0, sy=1.0, tx=0.0, ty=0.0, pivot=(OX, OY)):
    p = im.convert("RGBA")
    if abs(sx - 1.0) > 1e-4 or abs(sy - 1.0) > 1e-4:
        px, py = pivot
        p = p.transform(
            p.size, Image.AFFINE,
            (1.0 / sx, 0, px - px / sx, 0, 1.0 / sy, py - py / sy),
            resample=Image.NEAREST,
        )
    if abs(rot_cw) > 1e-3:
        p = p.rotate(-rot_cw, resample=Image.NEAREST, center=pivot)
    if tx or ty:
        p = translate(p, tx, ty)
    return harden(p)


def pick_keys(imgs: list, want: int) -> list:
    """Hold / pick original drawings. Never crossfade two cels."""
    if not imgs:
        return imgs
    if len(imgs) == want:
        return imgs
    out = []
    n = len(imgs)
    for i in range(want):
        out.append(imgs[int(round(i * (n - 1) / max(want - 1, 1)))].copy())
    return out


def envelope(t: float) -> float:
    """0 = rest, 1 = strike. Wind-up negative via caller."""
    if t < 0.28:
        return -0.55 * (t / 0.28)
    if t < 0.48:
        return -0.55 + 1.55 * ((t - 0.28) / 0.20)
    return max(0.0, 1.0 - (t - 0.48) / 0.52)


def guard_envelope(t: float) -> float:
    # settle into guard and hold
    if t < 0.35:
        return t / 0.35
    return 1.0 - 0.12 * math.sin((t - 0.35) * math.pi * 2.0)


def pose_at(recipe: str, t: float, extra: float = 0.0) -> tuple:
    rot, sx, sy, tx, ty = RECIPES.get(recipe, RECIPES["special"])
    env = guard_envelope(t) if recipe.endswith("guard") else envelope(t)
    if recipe == "surge":
        env = 0.55 + 0.45 * math.sin(t * math.pi)
    k = env + extra
    return (
        rot * k,
        1.0 + (sx - 1.0) * k,
        1.0 + (sy - 1.0) * k,
        tx * k,
        ty * k,
    )


def cel_hash(im: Image.Image) -> str:
    s = im.resize((24, 24), Image.BILINEAR)
    return hashlib.md5(np.asarray(s).tobytes()).hexdigest()[:12]


def clip_sig(frames: list) -> str:
    take = frames[:3]
    return ":".join(cel_hash(im) for im in take) + ":%d" % len(frames)


def hip_pivot(idle_top_tex: float) -> tuple:
    return (OX, int(OY - 0.45 * idle_top_tex))


def load_clip_imgs(clips: dict, name: str) -> list:
    if name not in clips:
        return []
    out = []
    seen = set()
    for rel in clips[name].get("frames", []):
        # skip optical-flow leftovers when a key cel exists
        base = os.path.basename(str(rel))
        if "_ib" in base:
            continue
        im = load_im(str(rel))
        if im is None:
            continue
        key = str(rel)
        if key in seen:
            continue
        seen.add(key)
        out.append(im)
    return out


def first_existing(clips: dict, names: list) -> list:
    for n in names:
        imgs = load_clip_imgs(clips, n)
        if imgs:
            return imgs
    return []


def ticks_for(name: str, n: int) -> list:
    if name in ("stand_block", "crouch_block"):
        return [4] * n
    if name in ("idle",):
        return [8] * n
    if n <= QUICK:
        return [3] * (n - 1) + [5]
    if n <= MEDIUM:
        return [3] * n
    return [2] * (n - 1) + [4]


def write_clip(fid: str, name: str, imgs: list, loop: bool) -> dict:
    frames = []
    dest_dir = os.path.join(GAME, "assets", "fighters", fid, name)
    if os.path.isdir(dest_dir):
        for fn in os.listdir(dest_dir):
            if fn.endswith(".png"):
                try:
                    os.remove(os.path.join(dest_dir, fn))
                except OSError:
                    pass
    os.makedirs(dest_dir, exist_ok=True)
    for i, im in enumerate(imgs):
        rel = f"assets/fighters/{fid}/{name}/{i:02d}.png"
        harden(im).save(os.path.join(GAME, rel.replace("/", os.sep)))
        frames.append(f"res://{rel}")
    tk = ticks_for(name, len(imgs))
    return {
        "frames": frames,
        "ticks": tk,
        "loop": loop,
        "total": int(sum(tk)),
        "desc": name,
    }


def synthesize(src: list, recipe: str, want: int, idle_top_tex: float, extra: float = 0.0) -> list:
    keys = pick_keys(src, max(1, min(len(src), 6))) if src else src
    base = pick_keys(keys, want)
    piv = hip_pivot(idle_top_tex)
    out = []
    for i, im in enumerate(base):
        t = i / max(want - 1, 1)
        rot, sx, sy, tx, ty = pose_at(recipe, t, extra)
        out.append(affine(im, rot, sx, sy, tx, ty, piv))
    return out


def special_budget(tier: str) -> int:
    if tier in ("super", "finisher"):
        return SUPER_N
    return LONG


def process_fighter(fid: str) -> dict:
    jp = os.path.join(DATA, fid + ".json")
    with open(jp, "r", encoding="utf-8") as f:
        data = json.load(f)
    clips = data.get("clips", {})
    idle_imgs = load_clip_imgs(clips, "idle")
    if not idle_imgs:
        print("  skip (no idle)", fid)
        return data
    idle0 = idle_imgs[0]
    tex_top = float(OY - top_row(alpha_of(idle0)))
    if tex_top < 8:
        tex_top = 280.0
    scale = max(0.55, min(2.15, LOCKED_HEIGHT / tex_top))
    idle_top_w = LOCKED_HEIGHT
    used_sigs = {}

    def register(name: str, imgs: list, loop: bool, force: bool = False):
        nonlocal clips
        sig = clip_sig(imgs)
        tries = 0
        extra = 0.0
        posed = imgs
        while sig in used_sigs and used_sigs[sig] != name and tries < 6:
            extra += 0.12
            recipe = SPECS.get(name, (LONG, "special", ["idle"]))[1]
            src = first_existing(clips, SPECS[name][2]) if name in SPECS else idle_imgs
            if not src:
                src = idle_imgs
            posed = synthesize(src, recipe, len(imgs), tex_top, extra)
            sig = clip_sig(posed)
            tries += 1
        used_sigs[sig] = name
        rec = write_clip(fid, name, posed, loop)
        rec["boxes"] = [measure(im, scale, idle_top_w) for im in posed]
        clips[name] = rec
        return posed

    # Identity loops stay; only remasure later.
    for name, (want, recipe, srcs) in SPECS.items():
        src = first_existing(clips, srcs) or idle_imgs
        existing = load_clip_imgs(clips, name)
        pack_unique = False
        if existing:
            other_first = set()
            for on, oc in clips.items():
                if on == name:
                    continue
                fr = oc.get("frames") or []
                if fr:
                    other_first.add(str(fr[0]))
            my_first = str((clips[name].get("frames") or [""])[0])
            pack_unique = my_first not in other_first and name in (
                "light_quick", "heavy_normal", "low_sweep", "aerial_attack",
            )
        loop = name in ("stand_block", "crouch_block", "surge")
        if pack_unique and existing and len(existing) >= want:
            imgs = [harden(im) for im in pick_keys(existing, want)]
        else:
            imgs = synthesize(src, recipe, want, tex_top)
        register(name, imgs, loop)

    # Expand specials / Y steps / leftover attack clips.
    keep_expand = set()
    for s in data.get("specials", []):
        keep_expand.add(str(s.get("clip", "")))
    style = data.get("style") or {}
    for step in style.get("steps", []):
        keep_expand.add(str(step))
    for name in list(clips.keys()):
        if name in SPECS or name in PACK_KEEP:
            continue
        if name.startswith("fx"):
            continue
        want = LONG
        for s in data.get("specials", []):
            if str(s.get("clip")) == name:
                want = special_budget(str(s.get("tier", "regular")))
                break
        src = load_clip_imgs(clips, name) or idle_imgs
        recipe = "super" if want >= SUPER_N else "special"
        imgs = synthesize(src, recipe, want, tex_top)
        register(name, imgs, False)

    # Remasure kept locomotion clips at the locked scale. Drop fade (_ib) cels.
    for name in PACK_KEEP:
        if name not in clips:
            continue
        keep_rel, keep_tk, keep_bx, keep_im = [], [], [], []
        src_fr = clips[name].get("frames") or []
        src_tk = clips[name].get("ticks") or []
        src_bx = clips[name].get("boxes") or []
        for i, rel in enumerate(src_fr):
            if "_ib" in os.path.basename(str(rel)):
                continue
            im = load_im(str(rel))
            if im is None:
                continue
            keep_rel.append(str(rel))
            keep_im.append(im)
            keep_tk.append(int(src_tk[i]) if i < len(src_tk) else 4)
            keep_bx.append(src_bx[i] if i < len(src_bx) else None)
        if not keep_im:
            continue
        clips[name]["frames"] = keep_rel
        clips[name]["ticks"] = keep_tk
        clips[name]["boxes"] = [measure(im, scale, idle_top_w) for im in keep_im]
        clips[name]["total"] = int(sum(keep_tk))

    data["clips"] = clips
    data["scale"] = round(scale, 4)
    data["idle_top"] = int(LOCKED_HEIGHT)
    data["canvas"] = [CANVAS, CANVAS]
    data["origin"] = [OX, OY]
    data["size_locked"] = True
    data["generated_cels"] = True

    normals = data.get("normals") or {}
    for slot, clip in SLOT_CLIP.items():
        if clip not in clips:
            continue
        ncel = len(clips[clip]["frames"])
        lo = max(1, ncel // 3)
        hi = min(ncel - 1, max(lo, ncel // 2))
        if slot not in normals:
            tier = "L"
            if "K" in slot:
                tier = "K"
            elif "H" in slot:
                tier = "H"
            elif "M" in slot:
                tier = "M"
            normals[slot] = {
                "clip": clip, "startup": 5, "active": 4, "recovery": 10,
                "level": "low" if slot.startswith("2") else ("high" if slot.startswith("j") else "mid"),
                "air": slot.startswith("j"), "cels": [lo, hi], "tier": tier,
            }
        else:
            normals[slot]["clip"] = clip
            normals[slot]["cels"] = [lo, hi]
    data["normals"] = normals

    with open(jp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1)
    return data


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    only = {x for x in args.only.split(",") if x}
    roster_p = os.path.join(GAME, "data", "roster.json")
    with open(roster_p, "r", encoding="utf-8") as f:
        roster = json.load(f)
    ids = [r["id"] for r in roster]
    if only:
        ids = [i for i in ids if i in only]
    for fid in ids:
        print("cels", fid, flush=True)
        process_fighter(fid)
    print("locked height", int(LOCKED_HEIGHT), "fighters", len(ids))


if __name__ == "__main__":
    main()
