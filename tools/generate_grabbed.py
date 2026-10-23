"""Lifted 'held in a grab' poses for fighters that have no grabbed clip."""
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
    ALPHA_T, DATA, GAME, LOCKED_HEIGHT, MIN_ROW_PX, OX, OY,
    affine, alpha_of, harden, hip_pivot, load_clip_imgs, measure, pick_keys,
    top_row, write_clip,
)
from generate_hit_tumble import apply_studio, lift_air, plant_feet, pose  # noqa: E402

KEEP = {"commodious_spells", "slipnote", "ill_mask", "ill_mask_fire", "iron_bastion"}

RECIPE = [
    (4, 1.02, 0.96, -6, 0, 8),
    (8, 1.04, 0.92, -10, 2, 16),
    (10, 1.06, 0.88, -12, 4, 28),
    (6, 1.04, 0.86, -8, 6, 40),
    (2, 1.02, 0.84, -4, 8, 52),
    (-4, 0.98, 0.86, 2, 6, 58),
    (-8, 0.96, 0.84, 6, 4, 62),
    (-6, 0.97, 0.82, 4, 6, 64),
    (2, 1.00, 0.84, 0, 8, 60),
    (6, 1.02, 0.86, -4, 6, 56),
    (4, 1.00, 0.88, -2, 4, 52),
    (0, 0.99, 0.90, 2, 2, 48),
    (-2, 0.98, 0.88, 4, 4, 50),
    (2, 1.00, 0.90, 0, 2, 46),
]
SPEC = {"n": 14, "loop": True, "air": True, "desc": "Held in a grab. Lifted, struggling, feet off the floor"}
SOURCES = ["idle", "stand_block", "light_hit_reaction", "jump"]


def build(clips, tex_top):
    src = None
    for n in SOURCES:
        imgs = [im for im in load_clip_imgs(clips, n) if alpha_of(im).sum() > 8000]
        if imgs:
            src = imgs
            break
    if not src:
        return []
    piv = hip_pivot(tex_top)
    keys = pick_keys(src, SPEC["n"])
    out = []
    for i, im in enumerate(keys):
        rot, sx, sy, tx, ty, lift = RECIPE[i]
        out.append(pose(im, rot, sx, sy, tx, ty, lift, piv, True))
    return out


def process(fid: str) -> bool:
    jp = os.path.join(DATA, fid + ".json")
    with open(jp, "r", encoding="utf-8") as f:
        data = json.load(f)
    clips = data.get("clips", {})
    existing = clips.get("grabbed", {}).get("frames", [])
    if fid in KEEP and len(existing) >= 8:
        print(f"  keep {fid}")
        return False
    idle = load_clip_imgs(clips, "idle") or load_clip_imgs(clips, "jump")
    if not idle:
        print("  skip", fid)
        return False
    tex_top = float(OY - top_row(alpha_of(idle[0])))
    if tex_top < 8:
        tex_top = 280.0
    scale = max(0.55, min(2.15, LOCKED_HEIGHT / tex_top))
    imgs = build(clips, tex_top)
    if not imgs:
        print("  FAIL", fid)
        return False
    rec = write_clip(fid, "grabbed", imgs, True)
    rec["boxes"] = [measure(im, scale, LOCKED_HEIGHT) for im in imgs]
    rec["desc"] = SPEC["desc"]
    rec["loop"] = True
    clips["grabbed"] = rec
    data["clips"] = clips
    with open(jp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1)
    apply_studio(fid, "grabbed", imgs, SPEC)
    print(f"  wrote {fid}")
    return True


def main():
    roster = json.loads(open(os.path.join(GAME, "data", "roster.json"), encoding="utf-8").read())
    for r in roster:
        process(r["id"])


if __name__ == "__main__":
    main()
