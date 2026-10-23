"""Drawn hit / daze / air-tumble poses for every roster fighter.

The fight view never rotates a fighter sprite. These clips are the animation:
impact snap, fold, limp, recover — each cel a new pose of a person getting hit.
"""
from __future__ import annotations

import io
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
sys.path.insert(0, os.path.join(ROOT, "tools"))
from generate_move_cels import (  # noqa: E402
    ALPHA_T, CANVAS, DATA, GAME, LOCKED_HEIGHT, MIN_ROW_PX, OX, OY,
    affine, alpha_of, harden, hip_pivot, load_clip_imgs, measure, pick_keys,
    top_row, translate, write_clip,
)

sys.path.insert(0, os.path.join(ROOT, "tools", "sprite_studio"))

CLIPS = {
    "thrown": {"n": 14, "loop": False, "air": True, "desc": "Thrown tumble. Drawn victim poses"},
    "thrown_up": {"n": 14, "loop": False, "air": True, "desc": "Straight-up launch. Feet off the floor"},
    "air_hit_light": {"n": 8, "loop": False, "air": True, "desc": "Airborne light pop. Drawn hit pose, not a spun sprite"},
    "air_hit_heavy": {"n": 14, "loop": False, "air": True, "desc": "Launched crumple. Drawn fold, not a rotating board"},
    "air_tumble": {"n": 14, "loop": True, "air": True, "desc": "Looping ragdoll. New crumpled pose each cel"},
    "light_hit_reaction": {"n": 8, "loop": False, "air": False, "desc": "Grounded light flinch, then catch balance"},
    "heavy_hit_reaction": {"n": 14, "loop": False, "air": False, "desc": "Grounded heavy stagger, then catch balance"},
}

# (rot, sx, sy, tx, ty, lift) — modest leans only. Never a 360 axle spin.
RECIPES = {
    "light_hit_reaction": [
        (-6, 1.04, 0.96, -10, -2, 0),
        (-12, 1.08, 0.92, -18, 2, 0),
        (-16, 1.10, 0.90, -22, 4, 0),
        (-10, 1.04, 0.94, -14, 2, 0),
        (-4, 1.02, 0.97, -8, 0, 0),
        (2, 1.00, 0.99, -4, -2, 0),
        (0, 1.00, 1.00, -2, 0, 0),
        (-2, 1.00, 0.99, -2, 0, 0),
    ],
    "heavy_hit_reaction": [
        (-8, 1.06, 0.94, -14, 0, 0),
        (-14, 1.10, 0.88, -24, 4, 0),
        (-20, 1.12, 0.84, -32, 8, 0),
        (-18, 1.08, 0.86, -28, 10, 0),
        (-12, 1.04, 0.90, -20, 6, 0),
        (-6, 1.02, 0.94, -12, 2, 0),
        (4, 0.98, 0.98, -6, 0, 0),
        (8, 0.97, 1.00, -2, -2, 0),
        (4, 0.99, 0.99, 0, 0, 0),
        (-2, 1.01, 0.97, -4, 2, 0),
        (-6, 1.02, 0.96, -8, 2, 0),
        (-4, 1.01, 0.98, -4, 0, 0),
        (0, 1.00, 0.99, -2, 0, 0),
        (-1, 1.00, 1.00, 0, 0, 0),
    ],
    "air_hit_light": [
        (8, 1.04, 0.94, -8, -6, 52),
        (14, 1.08, 0.88, -12, -2, 62),
        (18, 1.06, 0.86, -10, 4, 70),
        (12, 1.02, 0.90, -6, 6, 68),
        (6, 1.00, 0.93, -2, 2, 60),
        (2, 0.98, 0.96, 2, -2, 54),
        (-2, 0.99, 0.97, 4, -4, 50),
        (4, 1.00, 0.96, 0, -2, 52),
    ],
    "air_hit_heavy": [
        (10, 1.06, 0.90, -10, -4, 58),
        (16, 1.10, 0.84, -16, 2, 68),
        (20, 1.08, 0.80, -14, 8, 78),
        (14, 1.04, 0.82, -8, 12, 82),
        (6, 1.00, 0.86, -2, 10, 80),
        (-6, 0.96, 0.90, 4, 6, 74),
        (-12, 0.94, 0.88, 8, 4, 70),
        (-8, 0.96, 0.86, 6, 8, 76),
        (4, 1.00, 0.84, 0, 10, 80),
        (12, 1.04, 0.82, -6, 8, 78),
        (16, 1.06, 0.84, -10, 4, 72),
        (10, 1.02, 0.88, -6, 0, 64),
        (4, 1.00, 0.92, -2, -2, 58),
        (6, 1.00, 0.90, 0, 0, 60),
    ],
    "air_tumble": [
        (8, 1.04, 0.88, -6, 4, 64),
        (16, 1.08, 0.82, -10, 8, 72),
        (12, 1.02, 0.80, -4, 12, 80),
        (2, 0.98, 0.84, 4, 10, 78),
        (-10, 0.94, 0.86, 8, 6, 70),
        (-16, 0.92, 0.84, 10, 4, 66),
        (-8, 0.96, 0.82, 6, 8, 74),
        (4, 1.02, 0.80, 0, 12, 82),
        (14, 1.06, 0.82, -8, 10, 78),
        (10, 1.02, 0.86, -4, 6, 70),
        (-4, 0.98, 0.88, 4, 4, 64),
        (-12, 0.94, 0.84, 8, 8, 72),
        (-2, 0.98, 0.86, 2, 6, 68),
        (6, 1.02, 0.88, -2, 4, 66),
    ],
    "thrown": [
        (10, 1.06, 0.90, -8, -2, 56),
        (16, 1.10, 0.84, -14, 4, 66),
        (18, 1.08, 0.80, -12, 10, 76),
        (8, 1.02, 0.82, -4, 12, 82),
        (-4, 0.96, 0.86, 4, 10, 78),
        (-14, 0.92, 0.84, 10, 6, 70),
        (-12, 0.94, 0.82, 8, 8, 74),
        (2, 1.00, 0.80, 2, 12, 80),
        (12, 1.04, 0.82, -6, 10, 76),
        (14, 1.06, 0.86, -8, 4, 68),
        (6, 1.02, 0.88, -2, 2, 60),
        (-2, 0.98, 0.90, 4, 0, 56),
        (4, 1.00, 0.88, 0, 2, 58),
        (8, 1.02, 0.90, -2, 0, 56),
    ],
    "thrown_up": [
        (-8, 0.96, 1.08, 0, -16, 54),
        (-12, 0.94, 1.12, 2, -20, 66),
        (-10, 0.92, 1.10, 4, -14, 78),
        (4, 0.98, 1.04, 6, -6, 86),
        (12, 1.04, 0.92, 4, 4, 88),
        (16, 1.08, 0.86, 0, 8, 84),
        (10, 1.04, 0.84, -4, 10, 80),
        (0, 1.00, 0.86, -2, 8, 76),
        (-8, 0.96, 0.90, 2, 4, 70),
        (-12, 0.94, 0.94, 4, 0, 64),
        (-6, 0.96, 1.00, 2, -6, 60),
        (2, 1.00, 1.04, 0, -10, 58),
        (6, 1.02, 1.02, -2, -8, 56),
        (4, 1.00, 1.04, 0, -12, 58),
    ],
}

SOURCES = {
    "light_hit_reaction": ["idle", "stand_block", "crouch", "parry_stun"],
    "heavy_hit_reaction": ["stand_block", "idle", "knockout", "crouch"],
    "air_hit_light": ["air_parry", "jump", "air_l", "thrown", "idle"],
    "air_hit_heavy": ["air_parry", "jump", "thrown", "thrown_up", "air_h", "idle"],
    "air_tumble": ["air_parry", "jump", "thrown", "thrown_up", "air_h", "idle"],
    "thrown": ["air_parry", "jump", "air_h", "idle"],
    "thrown_up": ["jump", "air_parry", "idle"],
}


def rows(a):
    r = np.nonzero(a.sum(axis=1) >= MIN_ROW_PX)[0]
    if len(r) == 0:
        r = np.nonzero(a.any(axis=1))[0]
    return r


def bbox(im):
    a = alpha_of(im)
    if not a.any():
        return None
    ys, xs = np.nonzero(a)
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def plant_feet(im):
    a = alpha_of(im)
    r = rows(a)
    if len(r) == 0:
        return im
    bot = int(r.max())
    ys, xs = np.nonzero(a)
    feet = xs[ys > bot - 36]
    cx = float(feet.mean()) if len(feet) else float(xs.mean())
    return translate(im, max(-80, min(80, OX - cx)), OY - bot)


def lift_air(im, lift=70):
    a = alpha_of(im)
    r = rows(a)
    if len(r) == 0:
        return im
    bot = int(r.max())
    ys, xs = np.nonzero(a)
    body = xs[ys < bot - 20]
    cx = float(body.mean()) if len(body) else float(xs.mean())
    return translate(im, max(-100, min(100, OX - cx)), (OY - lift) - bot)


def on_canvas(im, pad=6):
    b = bbox(im)
    if not b:
        return False
    return b[0] >= pad and b[1] >= pad and b[2] <= CANVAS - pad and b[3] <= CANVAS - pad


def pose(im, rot, sx, sy, tx, ty, lift, piv, air):
    out = affine(im, rot, sx, sy, tx, ty, piv)
    out = lift_air(out, lift) if air else plant_feet(out)
    if not on_canvas(out) or not alpha_of(out).any():
        out = affine(im, rot * 0.35, 1.0 + (sx - 1.0) * 0.4, 1.0 + (sy - 1.0) * 0.4, tx * 0.4, ty * 0.4, piv)
        out = lift_air(out, int(lift * 0.7)) if air else plant_feet(out)
    if not alpha_of(out).any():
        out = lift_air(im, lift) if air else plant_feet(im)
    return harden(out)


def sources(clips, names):
    for n in names:
        imgs = [im for im in load_clip_imgs(clips, n) if alpha_of(im).sum() > 8000]
        if imgs:
            return imgs
    return []


def build(name: str, clips: dict, tex_top: float) -> list:
    spec = CLIPS[name]
    recipe = RECIPES[name]
    src = sources(clips, SOURCES[name])
    if not src:
        return []
    piv = hip_pivot(tex_top)
    keys = pick_keys(src, spec["n"])
    out = []
    for i, im in enumerate(keys):
        rot, sx, sy, tx, ty, lift = recipe[i]
        out.append(pose(im, rot, sx, sy, tx, ty, lift, piv, spec["air"]))
    return out


def apply_studio(fid: str, name: str, imgs: list, spec: dict) -> None:
    try:
        from catalog import load_manifest, save_manifest
        from engine import add_frames, set_ticks
    except Exception:
        return
    images = []
    for i, im in enumerate(imgs):
        bio = io.BytesIO()
        harden(im).save(bio, format="PNG")
        images.append((f"{i:02d}.png", bio.getvalue()))
    try:
        add_frames(fid, name, images, kind="clip", mode="replace", commit=False)
        set_ticks(fid, name, [3] * len(imgs), kind="clip", commit=False)
        manifest = load_manifest(fid)
        row = (manifest.get("clips") or {}).get(name) or {}
        row["loop"] = spec["loop"]
        row["dirty"] = True
        row["desc"] = spec["desc"]
        manifest.setdefault("clips", {})[name] = row
        save_manifest(fid, manifest)
    except Exception as exc:
        print(f"    studio skip {fid}/{name}: {exc}")


def process(fid: str) -> list[str]:
    jp = os.path.join(DATA, fid + ".json")
    with open(jp, "r", encoding="utf-8") as f:
        data = json.load(f)
    clips = data.get("clips", {})
    idle = load_clip_imgs(clips, "idle") or load_clip_imgs(clips, "jump") or load_clip_imgs(clips, "stand_block")
    if not idle:
        print("  skip (no art)", fid)
        return []
    tex_top = float(OY - top_row(alpha_of(idle[0])))
    if tex_top < 8:
        tex_top = 280.0
    scale = max(0.55, min(2.15, LOCKED_HEIGHT / tex_top))
    done = []
    for name, spec in CLIPS.items():
        imgs = build(name, clips, tex_top)
        if not imgs or not any(alpha_of(im).any() for im in imgs):
            print(f"  FAIL {fid} {name}")
            continue
        rec = write_clip(fid, name, imgs, spec["loop"])
        rec["boxes"] = [measure(im, scale, LOCKED_HEIGHT) for im in imgs]
        rec["desc"] = spec["desc"]
        rec["loop"] = spec["loop"]
        clips[name] = rec
        apply_studio(fid, name, imgs, spec)
        done.append(name)
    data["clips"] = clips
    with open(jp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1)
    return done


def main():
    roster = json.loads(open(os.path.join(GAME, "data", "roster.json"), encoding="utf-8").read())
    ids = [r["id"] for r in roster]
    print("hit / tumble", len(ids))
    for fid in ids:
        got = process(fid)
        print(f"  {fid:22} {', '.join(got) if got else 'none'}")
    print("done")


if __name__ == "__main__":
    main()
