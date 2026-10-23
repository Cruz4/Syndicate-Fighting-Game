"""Build jump_forward / jump_backward cels for every roster fighter from their own art.

14 cels each. The engine plays cels 0-10 across the real jump arc (takeoff, rise, apex flip,
descent) and cels 11-13 as the landing. Layout is the same for every fighter:

  forward   0 takeoff spring            body forward, legs trail behind
            1-2 rise                    torso leaning forward, legs behind
            3 tuck                      knees pull in at the top
            4-7 FRONT FLIP              full forward rotation through the apex
            8 open out                  tuck releases, feet reach down
            9-10 descend                legs reach forward, body leans back a touch
            11 land contact             legs extended forward, body back
            12 land compress            crouch absorb
            13 land recover             rising back toward idle

  backward  same slots, mirrored: body back + legs forward on the rise, BACKFLIP at the top,
            braking landing with the weight settling over the feet, always facing the opponent.

Cels are the fighter's own idle / crouch drawings rotated about the body centre. The game never
rotates sprites at runtime, so the flip is baked into these PNGs.
"""
from __future__ import annotations

import json
import os
import shutil
import sys

import numpy as np
from PIL import Image

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
sys.path.insert(0, os.path.join(ROOT, "tools"))
from generate_move_cels import (  # noqa: E402
    CANVAS, DATA, GAME, LOCKED_HEIGHT, MIN_ROW_PX, OX, OY,
    affine, alpha_of, harden, load_clip_imgs, measure, top_row, write_clip,
)

N = 14
BACKUP = os.path.join(ROOT, "tools", "_backup_jump_arcs_8cel")

# (source, rotation cw degrees, sx, sy, dx, lift)
# source: i = idle guard, c = crouch (tucked). Rotation is clockwise for a right-facing fighter,
# so + = head forward / legs trail, - = head back / legs forward.
FORWARD = [
    ("i", 6, 1.00, 0.97, 4, 26),
    ("i", 15, 1.03, 0.95, 8, 52),
    ("i", 24, 1.05, 0.93, 12, 74),
    ("c", 44, 1.04, 0.96, 14, 92),
    ("c", 105, 1.02, 0.98, 12, 104),
    ("c", 185, 1.02, 0.98, 10, 108),
    ("c", 265, 1.02, 0.98, 10, 104),
    ("c", 335, 1.02, 0.98, 12, 96),
    ("i", 12, 1.02, 0.95, 10, 82),
    ("i", -8, 1.00, 0.98, 6, 62),
    ("i", -12, 1.00, 0.98, 2, 38),
    ("i", -14, 1.02, 0.96, -4, 8),
    ("c", -6, 1.04, 0.95, -2, 0),
    ("i", -2, 1.00, 0.99, 0, 0),
]

BACKWARD = [
    ("i", -8, 1.00, 0.97, -4, 26),
    ("i", -17, 1.03, 0.95, -8, 52),
    ("i", -26, 1.05, 0.93, -12, 74),
    ("c", -46, 1.04, 0.96, -14, 92),
    ("c", -105, 1.02, 0.98, -12, 104),
    ("c", -185, 1.02, 0.98, -10, 108),
    ("c", -265, 1.02, 0.98, -10, 104),
    ("c", -335, 1.02, 0.98, -12, 96),
    ("i", -12, 1.02, 0.95, -10, 82),
    ("i", 2, 1.00, 0.98, -4, 62),
    ("i", 6, 1.00, 0.98, 0, 38),
    ("i", 8, 1.02, 0.96, 4, 8),
    ("c", 4, 1.04, 0.95, 2, 0),
    ("i", 1, 1.00, 0.99, 0, 0),
]


def bbox(im):
    a = alpha_of(im)
    if not a.any():
        return None
    ys, xs = np.nonzero(a)
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def translate(im, dx, dy):
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.paste(im, (int(round(dx)), int(round(dy))), im)
    return out


def centroid(im):
    a = alpha_of(im)
    ys, xs = np.nonzero(a)
    return float(xs.mean()), float(ys.mean())


def feet_row(im):
    a = alpha_of(im)
    r = np.nonzero(a.sum(axis=1) >= MIN_ROW_PX)[0]
    if len(r) == 0:
        r = np.nonzero(a.any(axis=1))[0]
    return int(r.max())


def fit_canvas(im, pad=6):
    b = bbox(im)
    if not b:
        return im
    dx = 0
    dy = 0
    if b[0] < pad:
        dx = pad - b[0]
    elif b[2] > CANVAS - pad:
        dx = (CANVAS - pad) - b[2]
    if b[1] < pad:
        dy = pad - b[1]
    elif b[3] > CANVAS - pad:
        dy = (CANVAS - pad) - b[3]
    if dx or dy:
        return translate(im, dx, dy)
    return im


def make_cel(src, rot, sx, sy, dx, lift, upright):
    """Rotate about the body centre, then place it.

    Upright-ish poses (landing, rise) keep the feet at OY - lift. Flip poses keep the body centre
    fixed so the figure spins in place at the top of the jump instead of sliding about.
    """
    cx, cy = centroid(src)
    h_src = feet_row(src) - top_row(alpha_of(src))
    out = affine(src, rot, sx, sy, 0, 0, (cx, cy))
    if upright:
        ty = (OY - lift) - feet_row(out)
        out = translate(out, (OX - cx) + dx, ty)
        # anchor feet column near OX rather than the shifted centroid
    else:
        target_cy = OY - lift - 0.50 * h_src
        out = translate(out, (OX - cx) + dx, target_cy - cy)
    return fit_canvas(harden(out))


def height(im):
    b = bbox(im)
    return 0 if not b else b[3] - b[1]


def pick_upright(clips):
    """Full-height standing pose. Some fighters have an undersized idle, so compare candidates."""
    cands = []
    for name in ("idle", "stand_block", "walk_forward"):
        imgs = load_clip_imgs(clips, name)
        if imgs:
            cands.append(imgs[0])
    if not cands:
        return None
    tallest = max(height(c) for c in cands)
    for c in cands:
        if height(c) >= 0.92 * tallest:
            return c
    return cands[0]


def pick_crouch(clips, upright):
    imgs = load_clip_imgs(clips, "crouch")
    best = None
    for im in imgs:
        h = height(im)
        if h and (best is None or h < best[0]):
            best = (h, im)
    if best is not None and best[0] <= 0.82 * height(upright):
        return best[1]
    # no usable crouch art: squash the standing pose into a tuck
    cx, cy = centroid(upright)
    return affine(upright, 0, 1.12, 0.62, 0, 0, (cx, feet_row(upright)))


def build(kind: str, clips: dict):
    idle0 = pick_upright(clips)
    if idle0 is None:
        return []
    tuck = pick_crouch(clips, idle0)
    recipe = FORWARD if kind == "forward" else BACKWARD
    out = []
    for i, (srck, rot, sx, sy, dx, lift) in enumerate(recipe):
        src = idle0 if srck == "i" else tuck
        flip_cel = 4 <= i <= 7
        upright = not flip_cel
        out.append(make_cel(src, rot, sx, sy, dx, lift, upright))
    return out


def backup(fid: str):
    for name in ("jump_forward", "jump_backward"):
        src = os.path.join(GAME, "assets", "fighters", fid, name)
        if not os.path.isdir(src):
            continue
        dst = os.path.join(BACKUP, fid, name)
        if os.path.isdir(dst):
            continue
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copytree(src, dst)


def process(fid: str) -> list[str]:
    jp = os.path.join(DATA, fid + ".json")
    with open(jp, "r", encoding="utf-8") as f:
        data = json.load(f)
    clips = data.get("clips", {})
    up = pick_upright(clips)
    if up is None:
        print("  skip (no art)", fid)
        return []
    tex_top = float(OY - top_row(alpha_of(up)))
    if tex_top < 8:
        tex_top = 280.0
    scale = float(data.get("scale") or max(0.55, min(2.15, LOCKED_HEIGHT / tex_top)))
    backup(fid)
    done = []
    for name, kind in (("jump_forward", "forward"), ("jump_backward", "backward")):
        imgs = build(kind, clips)
        if not imgs or not any(alpha_of(im).any() for im in imgs):
            print(f"  FAIL {fid} {name}")
            continue
        rec = write_clip(fid, name, imgs, False)
        rec["boxes"] = [measure(im, scale, LOCKED_HEIGHT) for im in imgs]
        rec["desc"] = (
            "Forward jump: lean, front flip at the apex, braking landing"
            if kind == "forward"
            else "Back jump: legs forward, backflip at the apex, settling landing"
        )
        rec["loop"] = False
        clips[name] = rec
        done.append(name)
    data["clips"] = clips
    with open(jp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1)
    return done


def main():
    only = [a for a in sys.argv[1:] if not a.startswith("-")]
    roster = json.loads(open(os.path.join(GAME, "data", "roster.json"), encoding="utf-8").read())
    ids = [r["id"] for r in roster]
    for extra in ("ill_mask_fire",):
        if extra not in ids and os.path.isfile(os.path.join(DATA, extra + ".json")):
            ids.append(extra)
    if only:
        ids = [i for i in ids if i in only]
    print("jump arcs", len(ids))
    for fid in ids:
        got = process(fid)
        print(f"  {fid:22} {', '.join(got) if got else 'none'}")
    print("done")


if __name__ == "__main__":
    main()
