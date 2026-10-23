"""Idle-only living loop from one approved identity cel.

sprite-gen's Breathe: feet pinned, chest rises and falls. Never run this on
an attack — a breathe on 5H is a fake punch.
"""
from __future__ import annotations

import math

from PIL import Image

import register

COUNT = 8
# Inhale a hair slower than the drop so the loop does not read robotic.
TICKS = [5, 6, 7, 6, 5, 6, 7, 6]


def breathe_loop(im: Image.Image, count: int = COUNT) -> list[Image.Image]:
    """Return `count` 512 cels. Soles stay on the origin. Upper body bob only."""
    src = im.convert("RGBA")
    if src.size != (register.CANVAS, register.CANVAS):
        src = register.place_clean(src, 1.0, "ground")
    box = register.opaque_bbox(src)
    if not box:
        raise ValueError("no figure to breathe")
    frames = []
    for i in range(count):
        phase = (i / float(count)) * 2.0 * math.pi
        # ~2.2% height + 6px chest. Enough that Versus reads alive; small
        # enough that this is not a second walk cycle.
        stretch = 1.0 + 0.022 * math.sin(phase)
        lift = 6.0 * math.sin(phase)
        frames.append(_one(src, box, stretch, lift))
    return frames


def _one(src: Image.Image, box: tuple[int, int, int, int], stretch: float, lift: float) -> Image.Image:
    x0, y0, x1, y1 = box
    crop = src.crop((x0, y0, x1, y1))
    nw = crop.size[0]
    # Split: keep the bottom quarter (shins / soles) unstretched so the floor
    # line does not skate. Stretch the rest from the chest.
    split = max(8, int(round(crop.size[1] * 0.28)))
    legs = crop.crop((0, crop.size[1] - split, crop.size[0], crop.size[1]))
    torso = crop.crop((0, 0, crop.size[0], crop.size[1] - split))
    torso_h = max(1, int(round(torso.size[1] * stretch)))
    torso = torso.resize((nw, torso_h), Image.Resampling.BICUBIC)
    stacked = Image.new("RGBA", (nw, torso_h + split), (0, 0, 0, 0))
    stacked.alpha_composite(torso, (0, 0))
    stacked.alpha_composite(legs, (0, torso_h))
    dest = Image.new("RGBA", (register.CANVAS, register.CANVAS), (0, 0, 0, 0))
    ox = register.ORIGIN[0] - nw // 2
    oy = register.ORIGIN[1] - (stacked.size[1] - 1) - int(round(lift * 0.15))
    # Feet stay on the origin. The 0.15 lift is a tiny chest-only leftover
    # after the stretch already raised the crown.
    ox = max(register.MARGIN, min(ox, register.CANVAS - register.MARGIN - nw))
    oy = max(register.MARGIN, min(oy, register.CANVAS - register.MARGIN - stacked.size[1]))
    dest.alpha_composite(stacked, (ox, oy))
    # Re-pin soles if stretch pushed them.
    foot = register.foot_y(dest)
    if foot >= 0 and abs(foot - register.ORIGIN[1]) > 1:
        shift = register.ORIGIN[1] - foot
        pinned = Image.new("RGBA", dest.size, (0, 0, 0, 0))
        pinned.alpha_composite(dest, (0, int(shift)))
        dest = pinned
    return register._harden(dest)
