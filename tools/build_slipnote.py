#!/usr/bin/env python3
"""Build Slipnote: a complete playable stick-figure fighter.

Stick man, red cowboy-wrap bandana (not a cowboy), paper-sheet kit.
Every bible clip is a unique pose sequence on a locked 512 canvas / (256,430) origin.
"""
from __future__ import annotations

import json
import math
import shutil
from copy import deepcopy
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
ASSETS = GAME / "assets" / "fighters" / "slipnote"
JSON_PATH = GAME / "data" / "fighters" / "slipnote.json"
ROSTER = GAME / "data" / "roster.json"
COMBOS = GAME / "data" / "combo_routes.json"
PACK = ROOT / "Characters" / "ChatGPT w Bible for characters and moveset" / "Slipnote_Pack"
BRIEF_A = ROOT / "Characters" / "ChatGPT w Bible for characters and moveset" / "sprite_briefs" / "22_slipnote.md"
BRIEF_B = ROOT / "docs" / "sprite_briefs" / "22_slipnote.md"
README_A = ROOT / "Characters" / "ChatGPT w Bible for characters and moveset" / "sprite_briefs" / "README_briefs.md"
README_B = ROOT / "docs" / "sprite_briefs" / "README.md"
GROUND = ROOT / "tools" / "ai_ground" / "slipnote.png"
WORK = ROOT / "tools" / "sprite_studio" / "workspace" / "slipnote"

OX, OY = 256, 430
CANVAS = 512
LOCKED = 320
SS = 2  # super-sample

INK = (22, 22, 26, 255)
INK_SOFT = (38, 38, 44, 255)
BAND = (196, 28, 48, 255)
BAND_DARK = (118, 14, 30, 255)
BAND_HI = (232, 72, 86, 255)
PAPER = (248, 245, 236, 255)
PAPER_EDGE = (168, 162, 148, 255)
PAPER_CREASE = (198, 192, 178, 255)
EYE = (252, 252, 252, 255)
PUPIL = (20, 20, 24, 255)

FID = "slipnote"
DISPLAY = "Slipnote"
ARCH = "Paper Trickster / Mixup Zoner"
STATS = {"STR": 2, "SPD": 5, "DEF": 2, "TECH": 5}

PALETTES = [
    ["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
    ["INK", 0.66, 0.35, 0.75, 0.62, 0.45],
    ["GOLD LEAF", 0.12, 1.05, 1.12, 0.12, 0.32],
    ["CYAN PAGE", 0.52, 1.1, 1.08, 0.52, 0.28],
]


def lerp(a, b, t):
    return a + (b - a) * t


def lerp2(a, b, t):
    return (lerp(a[0], b[0], t), lerp(a[1], b[1], t))


def clamp(v, lo, hi):
    return lo if v < lo else hi if v > hi else v


def rest():
    """Standing guard, facing right. Crown ~110 so idle height is 320."""
    return {
        "head": (256, 138),
        "neck": (256, 168),
        "chest": (256, 208),
        "hip": (256, 318),
        "sl": (236, 196),
        "sr": (278, 196),
        "el": (220, 248),
        "er": (298, 246),
        "hl": (208, 292),
        "hr": (318, 286),
        "kl": (244, 372),
        "kr": (270, 372),
        "fl": (236, 430),
        "fr": (276, 430),
        "hr_r": 28.0,
        "lean": 0.0,
        "crouch": 0.0,
        "air": 0.0,
    }


def apply(p, **kw):
    q = deepcopy(p)
    q.update(kw)
    return q


def lift(p, dy):
    q = deepcopy(p)
    for k, v in q.items():
        if isinstance(v, tuple) and len(v) == 2:
            q[k] = (v[0], v[1] + dy)
    return q


def shift(p, dx, dy=0):
    q = deepcopy(p)
    for k, v in q.items():
        if isinstance(v, tuple) and len(v) == 2:
            q[k] = (v[0] + dx, v[1] + dy)
    return q


def mix(a, b, t):
    q = deepcopy(a)
    for k in a:
        if isinstance(a[k], tuple) and isinstance(b.get(k), tuple):
            q[k] = lerp2(a[k], b[k], t)
        elif isinstance(a[k], (int, float)) and isinstance(b.get(k), (int, float)):
            q[k] = lerp(a[k], b[k], t)
    return q


def sequence(keys, n):
    if n <= 1:
        return [deepcopy(keys[0])]
    out = []
    segs = len(keys) - 1
    for i in range(n):
        t = i / (n - 1)
        f = t * segs
        j = min(int(f), segs - 1)
        local = f - j
        out.append(mix(keys[j], keys[j + 1], local))
    return out


# --------------------------------------------------------------------------------------
# Drawing
# --------------------------------------------------------------------------------------
def _line(d, a, b, col, w):
    d.line([a, b], fill=col, width=max(1, int(w)), joint="curve")
    r = max(1, int(w / 2))
    d.ellipse([a[0] - r, a[1] - r, a[0] + r, a[1] + r], fill=col)
    d.ellipse([b[0] - r, b[1] - r, b[0] + r, b[1] + r], fill=col)


def _poly(d, pts, fill, outline=None, width=2):
    ip = [(int(p[0]), int(p[1])) for p in pts]
    d.polygon(ip, fill=fill, outline=outline)
    if outline and width > 1:
        d.line(ip + [ip[0]], fill=outline, width=width)


def _rot(cx, cy, w, h, ang):
    rad = math.radians(ang)
    c, s = math.cos(rad), math.sin(rad)
    corners = [(-w, -h), (w, -h), (w, h), (-w, h)]
    return [(cx + x * c - y * s, cy + x * s + y * c) for x, y in corners]


def draw_paper(d, cx, cy, ang=0, w=22, h=30, scale=1.0, folded=False, airplane=False, fan=False):
    w, h = w * scale, h * scale
    if airplane:
        pts = _rot(cx, cy, w, h * 0.35, ang)
        nose = (cx + math.cos(math.radians(ang)) * w * 1.4, cy + math.sin(math.radians(ang)) * w * 1.4)
        wing = _rot(cx, cy, w * 0.2, h, ang)
        _poly(d, [pts[0], nose, pts[1]], PAPER, PAPER_EDGE, 2)
        _poly(d, wing, PAPER, PAPER_EDGE, 2)
        return
    if fan:
        for i in range(5):
            a = ang - 36 + i * 18
            _poly(d, _rot(cx, cy, w * 0.35, h, a), PAPER, PAPER_EDGE, 2)
        return
    pts = _rot(cx, cy, w, h, ang)
    _poly(d, pts, PAPER, PAPER_EDGE, 2)
    if folded:
        mid = ((pts[0][0] + pts[1][0]) / 2, (pts[0][1] + pts[1][1]) / 2)
        mid2 = ((pts[3][0] + pts[2][0]) / 2, (pts[3][1] + pts[2][1]) / 2)
        d.line([mid, mid2], fill=PAPER_CREASE, width=2)


def draw_bandana(d, head, r, tails, scale=1.0):
    hx, hy = head
    r = r * scale
    # wrap covering lower face
    wrap = [
        (hx - r * 0.98, hy - r * 0.08),
        (hx + r * 0.95, hy - r * 0.18),
        (hx + r * 1.05, hy + r * 0.55),
        (hx + r * 0.15, hy + r * 1.05),
        (hx - r * 0.85, hy + r * 0.72),
        (hx - r * 1.08, hy + r * 0.12),
    ]
    _poly(d, wrap, BAND, BAND_DARK, 2)
    # highlight fold
    d.line([(hx - r * 0.7, hy + r * 0.15), (hx + r * 0.7, hy + r * 0.02)], fill=BAND_HI, width=2)
    # knot + tails behind (left)
    knot = (hx - r * 0.95, hy + r * 0.18)
    kr = 5 * scale
    d.ellipse([knot[0] - kr, knot[1] - kr, knot[0] + kr, knot[1] + kr], fill=BAND_DARK)
    t0, t1 = tails
    _poly(d, [knot, (knot[0] + t0[0], knot[1] + t0[1]), (knot[0] + t0[0] - 6, knot[1] + t0[1] + 10)], BAND, BAND_DARK, 1)
    _poly(d, [knot, (knot[0] + t1[0], knot[1] + t1[1]), (knot[0] + t1[0] + 5, knot[1] + t1[1] + 12)], BAND_DARK, BAND, 1)


def draw_rig(p, extras=None, ss=SS):
    extras = extras or []
    W, H = CANVAS * ss, CANVAS * ss
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def S(pt):
        return (pt[0] * ss, pt[1] * ss)

    lw = 7.2 * ss
    # feet ovals first
    for ft in (p["fl"], p["fr"]):
        fx, fy = S(ft)
        d.ellipse([fx - 11 * ss, fy - 5 * ss, fx + 11 * ss, fy + 4 * ss], fill=INK)
    # legs
    _line(d, S(p["hip"]), S(p["kl"]), INK, lw)
    _line(d, S(p["kl"]), S(p["fl"]), INK, lw)
    _line(d, S(p["hip"]), S(p["kr"]), INK, lw)
    _line(d, S(p["kr"]), S(p["fr"]), INK, lw)
    # torso
    _line(d, S(p["hip"]), S(p["chest"]), INK, lw + 1)
    _line(d, S(p["chest"]), S(p["neck"]), INK, lw)
    # back arm then front arm
    _line(d, S(p["chest"]), S(p["sl"]), INK, lw)
    _line(d, S(p["sl"]), S(p["el"]), INK, lw)
    _line(d, S(p["el"]), S(p["hl"]), INK, lw)
    _line(d, S(p["chest"]), S(p["sr"]), INK, lw)
    _line(d, S(p["sr"]), S(p["er"]), INK, lw)
    _line(d, S(p["er"]), S(p["hr"]), INK, lw)
    # hands
    for h in (p["hl"], p["hr"]):
        hx, hy = S(h)
        d.ellipse([hx - 6 * ss, hy - 6 * ss, hx + 6 * ss, hy + 6 * ss], fill=INK_SOFT)
    # papers behind / in hands
    for e in extras:
        if e.get("behind"):
            draw_paper(d, e["x"] * ss, e["y"] * ss, e.get("ang", 0), e.get("w", 22), e.get("h", 30),
                       ss, e.get("folded", False), e.get("plane", False), e.get("fan", False))
    # head
    hx, hy = S(p["head"])
    r = p["hr_r"] * ss
    d.ellipse([hx - r, hy - r, hx + r, hy + r], fill=INK)
    # eyes above bandana
    d.ellipse([hx + 4 * ss, hy - 10 * ss, hx + 14 * ss, hy - 2 * ss], fill=EYE)
    d.ellipse([hx + 16 * ss, hy - 11 * ss, hx + 26 * ss, hy - 3 * ss], fill=EYE)
    d.ellipse([hx + 8 * ss, hy - 8 * ss, hx + 12 * ss, hy - 4 * ss], fill=PUPIL)
    d.ellipse([hx + 20 * ss, hy - 9 * ss, hx + 24 * ss, hy - 5 * ss], fill=PUPIL)
    sway = extras[0].get("tail", 0) if extras else 0
    tails = [(-18 - sway, 22 + sway * 0.4), (-8 - sway * 0.5, 32 + abs(sway) * 0.3)]
    draw_bandana(d, (hx, hy), r, tails, 1.0)
    for e in extras:
        if not e.get("behind"):
            draw_paper(d, e["x"] * ss, e["y"] * ss, e.get("ang", 0), e.get("w", 22), e.get("h", 30),
                       ss, e.get("folded", False), e.get("plane", False), e.get("fan", False))
    if ss != 1:
        im = im.resize((CANVAS, CANVAS), Image.Resampling.LANCZOS)
        arr = np.array(im)
        if arr.shape[2] == 4:
            solid = arr[:, :, 3] >= 96
            arr[:, :, 3] = np.where(solid, 255, 0)
            im = Image.fromarray(arr, "RGBA")
    return im


def measure(im, scale=1.0, idle_top_w=320.0):
    a = np.array(im.split()[-1])
    ys, xs = np.nonzero(a >= 128)
    if len(xs) == 0:
        return {"bbox": [-40, 0, 40, 200], "core": [-30, 0, 30, 200], "front": [20, 40, 40, 120], "top": [-8, 300, 8, 320]}
    dx = (xs - OX) * scale
    up = (OY - ys) * scale
    def box(mask):
        if not mask.any():
            return None
        return [int(dx[mask].min()), int(up[mask].min()), int(dx[mask].max()), int(up[mask].max())]
    return {
        "bbox": box(np.ones_like(dx, bool)),
        "core": box(np.abs(dx) <= 60),
        "front": box(dx >= 72),
        "top": box(up > idle_top_w + 4),
    }


def save_clip(name, frames, ticks, loop, dest):
    folder = dest / name
    folder.mkdir(parents=True, exist_ok=True)
    paths, boxes = [], []
    for i, im in enumerate(frames):
        path = folder / f"{i:02d}.png"
        im.save(path)
        paths.append(f"res://assets/fighters/slipnote/{name}/{i:02d}.png")
        boxes.append(measure(im))
    tot = int(sum(ticks))
    return {"frames": paths, "ticks": ticks, "loop": loop, "total": tot, "boxes": boxes}


# --------------------------------------------------------------------------------------
# Pose library — every family starts differently
# --------------------------------------------------------------------------------------
R = rest()


def crouch_p(amt=1.0):
    p = deepcopy(R)
    p["hip"] = (256, lerp(318, 368, amt))
    p["chest"] = (256, lerp(208, 268, amt))
    p["neck"] = (256, lerp(168, 228, amt))
    p["head"] = (256, lerp(138, 198, amt))
    p["sl"] = (234, lerp(196, 256, amt))
    p["sr"] = (278, lerp(196, 256, amt))
    p["el"] = (214, lerp(248, 300, amt))
    p["er"] = (300, lerp(246, 298, amt))
    p["hl"] = (200, lerp(292, 338, amt))
    p["hr"] = (316, lerp(286, 334, amt))
    p["kl"] = (230, lerp(372, 400, amt))
    p["kr"] = (282, lerp(372, 400, amt))
    p["crouch"] = amt
    return p


def jump_p(phase):
    # 0 crouch 1 spring 2 apex 3 fall 4 land 5 guard
    if phase < 0.18:
        return crouch_p(phase / 0.18 * 0.7)
    if phase < 0.32:
        t = (phase - 0.18) / 0.14
        return lift(mix(crouch_p(0.7), R, t), -lerp(0, 40, t))
    if phase < 0.55:
        t = (phase - 0.32) / 0.23
        p = lift(R, -lerp(40, 130, t))
        p["hl"] = (200, 250)
        p["hr"] = (312, 248)
        p["fl"] = (240, p["fl"][1])
        p["fr"] = (274, p["fr"][1])
        p["air"] = 1
        return p
    if phase < 0.78:
        t = (phase - 0.55) / 0.23
        p = lift(R, -lerp(130, 50, t))
        p["air"] = 1
        return p
    if phase < 0.9:
        return crouch_p(0.45)
    return deepcopy(R)


def jab(t):
    p = deepcopy(R)
    p["er"] = (lerp(298, 360, t), lerp(246, 210, t))
    p["hr"] = (lerp(318, 410, t), lerp(286, 200, t))
    p["sr"] = (lerp(278, 300, t), 190)
    p["chest"] = (lerp(256, 268, t), 208)
    return p


def cross(t):
    p = deepcopy(R)
    p["el"] = (lerp(220, 340, t), lerp(248, 206, t))
    p["hl"] = (lerp(208, 400, t), lerp(292, 198, t))
    p["hip"] = (lerp(256, 248, t), 318)
    p["chest"] = (lerp(256, 272, t), 206)
    return p


def hook(t):
    p = deepcopy(R)
    ang = lerp(-40, 110, t)
    rad = math.radians(ang)
    p["er"] = (300 + math.cos(rad) * 40, 210 + math.sin(rad) * 20)
    p["hr"] = (310 + math.cos(rad) * 90, 200 + math.sin(rad) * 55)
    p["chest"] = (260, 208)
    return p


def elbow_p(t):
    p = deepcopy(R)
    p["er"] = (lerp(298, 338, t), lerp(246, 188, t))
    p["hr"] = (lerp(318, 352, t), lerp(286, 168, t))
    p["sr"] = (286, 186)
    p["hip"] = (252, 318)
    return p


def kick_p(t):
    p = deepcopy(R)
    p["kr"] = (lerp(270, 330, t), lerp(372, 300, t))
    p["fr"] = (lerp(276, 420, t), lerp(430, 250, t))
    p["hip"] = (248, 318)
    p["hl"] = (196, 300)
    p["hr"] = (300, 260)
    return p


def heavy_p(t):
    p = deepcopy(R)
    if t < 0.4:
        u = t / 0.4
        p["hr"] = (lerp(318, 240, u), lerp(286, 150, u))
        p["er"] = (lerp(298, 250, u), lerp(246, 170, u))
        p["chest"] = (250, 212)
    else:
        u = (t - 0.4) / 0.6
        p["hr"] = (lerp(240, 430, u), lerp(150, 210, u))
        p["er"] = (lerp(250, 360, u), lerp(170, 200, u))
        p["chest"] = (lerp(250, 274, u), 208)
    return p


def sweep_p(t):
    p = crouch_p(0.85)
    p["kr"] = (lerp(282, 360, t), 400)
    p["fr"] = (lerp(276, 430, t), 430)
    p["hl"] = (190, 350)
    return p


def upper_p(t):
    p = mix(crouch_p(0.8), R, min(1, t * 1.2))
    p["er"] = (lerp(300, 310, t), lerp(298, 140, t))
    p["hr"] = (lerp(316, 330, t), lerp(334, 88, t))
    p["hip"] = (256, lerp(368, 300, t))
    if t > 0.45:
        p = lift(p, -int(80 * (t - 0.45)))
        p["air"] = 1
    return p


def air_jab(t):
    p = lift(R, -110)
    p["hr"] = (lerp(318, 400, t), lerp(176, 160, t))
    p["er"] = (lerp(298, 350, t), 170)
    p["fl"] = (240, p["hip"][1] + 90)
    p["fr"] = (274, p["hip"][1] + 88)
    p["air"] = 1
    return p


def air_med(t):
    p = lift(R, -110)
    p["hl"] = (lerp(208, 390, t), lerp(180, 155, t))
    p["el"] = (lerp(220, 340, t), 168)
    p["air"] = 1
    return p


def air_heavy(t):
    p = lift(R, -110)
    p["hr"] = (lerp(300, 420, t), lerp(140, 230, t))
    p["er"] = (lerp(290, 360, t), lerp(160, 210, t))
    p["air"] = 1
    return p


def air_kick(t):
    p = lift(R, -110)
    p["fr"] = (lerp(276, 400, t), lerp(p["hip"][1] + 90, p["hip"][1] + 20, t))
    p["kr"] = (lerp(270, 340, t), p["hip"][1] + 50)
    p["air"] = 1
    return p


def block_high(t):
    p = deepcopy(R)
    p["hl"] = (240, 170)
    p["hr"] = (268, 168)
    p["el"] = (230, 200)
    p["er"] = (278, 198)
    p["chest"] = (250, 210)
    return p


def block_low(t):
    p = crouch_p(0.9)
    p["hl"] = (230, 250)
    p["hr"] = (270, 248)
    return p


def hit_light(t):
    p = shift(R, -12 * t, 0)
    p["head"] = (256 - 10 * t, 138 + 4 * t)
    p["hl"] = (200, 300)
    p["hr"] = (300, 300)
    return p


def hit_heavy(t):
    p = shift(R, -28 * t, 0)
    p["head"] = (240, 150)
    p["chest"] = (236, 220)
    p["hl"] = (180, 260)
    p["hr"] = (250, 240)
    return p


def ko_p(t):
    p = mix(hit_heavy(1), crouch_p(1), min(1, t * 1.2))
    if t > 0.55:
        u = (t - 0.55) / 0.45
        p["head"] = (lerp(p["head"][0], 200, u), lerp(p["head"][1], 390, u))
        p["chest"] = (lerp(p["chest"][0], 220, u), lerp(p["chest"][1], 400, u))
        p["hip"] = (240, 410)
        p["fl"] = (200, 430)
        p["fr"] = (300, 430)
    return p


def grab_p(t):
    p = deepcopy(R)
    p["hr"] = (lerp(318, 390, t), lerp(286, 200, t))
    p["hl"] = (lerp(208, 370, t), lerp(292, 210, t))
    p["chest"] = (270, 208)
    return p


def dash_p(t):
    p = deepcopy(R)
    p["chest"] = (270, 214)
    p["hr"] = (340, 260)
    p["hl"] = (230, 280)
    p["fl"] = (250, 430)
    p["fr"] = (300, 430)
    return shift(p, 18 * math.sin(t * math.pi), 0)


# --------------------------------------------------------------------------------------
# Clip recipes: (n, loop, tick, builder)
# builder(i, n) -> (pose, extras)
# --------------------------------------------------------------------------------------
def paper_at(hand, ang=12, **kw):
    return {"x": hand[0], "y": hand[1], "ang": ang, **kw}


def env(i, n, wind=0.28, hit=0.48):
    t = i / max(n - 1, 1)
    if t < wind:
        return -0.5 * (t / wind), t
    if t < hit:
        return -0.5 + 1.5 * ((t - wind) / max(hit - wind, 0.01)), t
    return max(0.0, 1.0 - (t - hit) / max(1 - hit, 0.01)), t


def clip_idle(i, n):
    t = i / max(n - 1, 1)
    p = deepcopy(R)
    s = math.sin(t * math.tau)
    p["head"] = (256, 138 + s * 2)
    p["chest"] = (256, 208 + s * 2)
    p["hl"] = (208, 292 + s * 3)
    p["hr"] = (318, 286 - s * 3)
    extras = [paper_at(p["hl"], -18 + s * 6, behind=True), {"tail": s * 4, "x": 0, "y": 0, "behind": True, "w": 0, "h": 0}]
    extras = [paper_at(p["hl"], -18 + s * 6), {"x": p["hr"][0] - 8, "y": p["hr"][1] - 18, "ang": 8 + s * 10, "w": 16, "h": 22}]
    return p, extras


def clip_select(i, n):
    p, e = clip_idle(i, n)
    p["hr"] = (330, 240)
    e.append({"x": 348, "y": 200, "ang": -20 + i * 8, "w": 20, "h": 28, "plane": i % 2 == 0})
    return p, e


def walk_cycle(i, n, back=False, run=False):
    t = i / max(n, 1)
    swing = math.sin(t * math.tau)
    amp = 36 if run else 22
    p = deepcopy(R)
    dirn = -1 if back else 1
    p["fl"] = (236 + swing * amp * dirn * 0.15, 430)
    p["fr"] = (276 - swing * amp * dirn * 0.15, 430)
    p["kl"] = (244 + swing * 10, 372 - abs(swing) * 8)
    p["kr"] = (270 - swing * 10, 372 - abs(swing) * 8)
    p["hl"] = (208, 292 + swing * 16)
    p["hr"] = (318, 286 - swing * 16)
    p["chest"] = (256 + (4 if not back else -4), 208)
    paper = paper_at(p["hr"] if not back else p["hl"], 10 * swing)
    return p, [paper]


def clip_from_fn(fn, hold=None):
    def b(i, n):
        u, t = env(i, n) if hold is None else (hold, i / max(n - 1, 1))
        u = max(0.0, u)
        p = fn(u)
        return p, [paper_at(p["hr"], 8 + u * 20)]
    return b


def make_attack(pose_fn, paper_kind="slash"):
    def b(i, n):
        u, t = env(i, n)
        ext = max(0.0, u)
        p = pose_fn(ext)
        extras = []
        if paper_kind == "slash" and ext > 0.35:
            hx, hy = p["hr"]
            extras.append({"x": hx + 18, "y": hy - 8, "ang": -30 + ext * 50, "w": 10, "h": 36, "folded": True})
        elif paper_kind == "kick":
            extras.append({"x": p["fr"][0], "y": p["fr"][1] - 20, "ang": 70, "w": 14, "h": 24})
        elif paper_kind == "fan":
            extras.append({"x": p["hr"][0], "y": p["hr"][1], "ang": -20, "fan": True, "w": 18, "h": 26})
        elif paper_kind == "plane":
            extras.append({"x": p["hr"][0] + ext * 40, "y": p["hr"][1] - ext * 10, "ang": -10, "plane": True, "w": 26, "h": 10})
        elif paper_kind == "low":
            extras.append({"x": p["fr"][0] + 10, "y": 418, "ang": 8, "w": 28, "h": 10})
        elif paper_kind == "rise":
            extras.append({"x": p["hr"][0], "y": p["hr"][1] - 16, "ang": -80, "folded": True, "w": 12, "h": 34})
        else:
            extras.append(paper_at(p["hl"], -12))
        return p, extras
    return b


def loco_jump(i, n):
    t = i / max(n - 1, 1)
    return jump_p(t), [paper_at((300, 200 - int(80 * math.sin(t * math.pi))), 20, plane=t > 0.3)]


def loco_dash(i, n):
    t = i / max(n - 1, 1)
    p = dash_p(t)
    sheets = [{"x": 200 - i * 8, "y": 240 + (i % 3) * 12, "ang": 20, "behind": True, "w": 18, "h": 24} for _ in range(1)]
    sheets.append({"x": p["hr"][0] + 20, "y": p["hr"][1], "ang": -15, "w": 20, "h": 28})
    return p, sheets


def loco_charge(i, n):
    t = i / max(n - 1, 1)
    p = deepcopy(R)
    p["chest"] = (266, 210)
    p["hr"] = (300, 220)
    p["hl"] = (230, 230)
    extras = [{"x": 256 + math.cos(t * math.tau + k) * 40, "y": 200 + math.sin(t * math.tau + k) * 28,
               "ang": k * 30, "w": 14, "h": 20} for k in range(4)]
    return p, extras


def vanish(i, n):
    t = i / max(n - 1, 1)
    p = deepcopy(R)
    if 0.3 < t < 0.7:
        p = shift(p, 40)
        extras = [{"x": 256, "y": 220, "ang": t * 80, "w": 40, "h": 52, "folded": True}]
        return p, extras
    return p, [paper_at(p["hr"])]


def parry_p(i, n, air=False):
    p = lift(R, -90) if air else deepcopy(R)
    if air:
        p["air"] = 1
    p["hl"] = (240, 180 if not air else p["head"][1] + 40)
    p["hr"] = (280, 178 if not air else p["head"][1] + 38)
    extras = [{"x": 260, "y": p["hr"][1] - 10, "fan": True, "w": 22, "h": 30, "ang": -i * 6}]
    return p, extras


def intro_p(i, n):
    t = i / max(n - 1, 1)
    p = mix(crouch_p(0.4), R, t)
    extras = [{"x": 330, "y": 160 - t * 20, "ang": -t * 40, "plane": True, "w": 28, "h": 12}]
    extras.append(paper_at(p["hl"], -20))
    return p, extras


def thrown_p(i, n, up=False):
    t = i / max(n - 1, 1)
    p = lift(hit_heavy(1), -40 - (80 if up else 0) * t)
    p["hl"] = (180, p["chest"][1] + 20)
    p["hr"] = (300, p["chest"][1] - 10)
    if not up:
        p["head"] = (p["head"][0] + t * 20, p["head"][1] + t * 30)
    return p, [paper_at(p["hl"], 40 * t)]


def air_hit_p(i, n, heavy=False):
    t = i / max(n - 1, 1)
    lift_amt = -70 - (50 if heavy else 18) * t
    p = lift(hit_heavy(0.65 if heavy else 0.35), lift_amt)
    flop = math.sin(t * math.pi * (2.0 if heavy else 1.4))
    p["hl"] = (190 + flop * 24, p["chest"][1] + 10 + flop * 18)
    p["hr"] = (310 - flop * 20, p["chest"][1] - 8 - flop * 22)
    p["fl"] = (230 + flop * 16, 390 + flop * 8)
    p["fr"] = (290 - flop * 18, 388 - flop * 10)
    p["head"] = (p["head"][0] + flop * 12, p["head"][1] + abs(flop) * 10)
    return p, [paper_at(p["hl"], 30 * flop)]


def air_tumble_p(i, n):
    t = i / max(n, 1)
    spin = math.sin(t * math.tau)
    kick = math.cos(t * math.tau)
    p = lift(R, -90)
    p["head"] = (256 + spin * 18, 168 + kick * 10)
    p["chest"] = (256 + spin * 8, 230)
    p["hip"] = (256 - spin * 6, 300)
    p["hl"] = (200 + kick * 36, 250 + spin * 28)
    p["hr"] = (312 - kick * 32, 246 - spin * 26)
    p["fl"] = (228 + spin * 22, 390 + kick * 14)
    p["fr"] = (284 - spin * 24, 388 - kick * 16)
    return p, [paper_at(p["hr"], 50 * spin)]


def grabbed_p(i, n):
    t = i / max(n - 1, 1)
    p = lift(R, -20 - 30 * t)
    p["hl"] = (200, 220)
    p["hr"] = (300, 218)
    p["fl"] = (240, 400)
    p["fr"] = (280, 400)
    return p, []


def chase_p(i, n):
    t = i / max(n - 1, 1)
    p = dash_p(t)
    p = lift(p, -20 * math.sin(t * math.pi))
    return p, [{"x": p["hr"][0] + 30, "y": p["hr"][1], "plane": True, "ang": -8, "w": 30, "h": 12}]


def crash_p(i, n):
    u, _ = env(i, n, 0.35, 0.55)
    p = grab_p(max(0, u))
    return p, [{"x": p["hr"][0], "y": p["hr"][1], "w": 26, "h": 34, "folded": True, "ang": 10}]


def throw_p(i, n):
    u, t = env(i, n, 0.3, 0.5)
    p = grab_p(max(0, u))
    if t > 0.55:
        p["hr"] = (360, 160)
        p["hl"] = (300, 180)
    return p, [paper_at(p["hr"], 25)]


def exchange_p(i, n):
    t = i / max(n - 1, 1)
    p = shift(R, int(math.sin(t * math.pi) * 50))
    extras = [{"x": 256, "y": 200, "ang": t * 180, "w": 36, "h": 48, "folded": True}]
    return p, extras


def reflect_p(i, n):
    p = block_high(1)
    extras = [{"x": 300, "y": 180, "fan": True, "w": 24, "h": 32, "ang": i * 8}]
    return p, extras


def surge_p(i, n):
    t = i / max(n - 1, 1)
    p = lift(R, -10 * t)
    p["hl"] = (200, 180)
    p["hr"] = (312, 178)
    extras = [{"x": 256 + math.cos(k + t * 4) * 50, "y": 190 + math.sin(k + t * 4) * 36,
               "ang": k * 20, "w": 16, "h": 22} for k in range(6)]
    return p, extras


def special_cut(i, n):
    u, t = env(i, n, 0.3, 0.5)
    p = hook(max(0, u))
    extras = [{"x": p["hr"][0] + 24, "y": p["hr"][1], "ang": -40 + u * 80, "w": 8, "h": 48, "folded": True}]
    if t > 0.45:
        extras.append({"x": p["hr"][0] + 70, "y": p["hr"][1] + 10, "ang": 10, "w": 6, "h": 40, "folded": True})
    return p, extras


def special_dash(i, n):
    t = i / max(n - 1, 1)
    p = crouch_p(0.35)
    p = shift(p, int(30 * math.sin(t * math.pi)))
    extras = [{"x": 220 - k * 16, "y": 300, "ang": 12, "w": 20, "h": 28, "behind": True} for k in range(3)]
    extras.append({"x": p["chest"][0], "y": p["chest"][1], "w": 34, "h": 46, "folded": True, "ang": -8})
    return p, extras


def special_guard(i, n):
    return parry_p(i, n, False)


def special_rise(i, n):
    u, t = env(i, n, 0.25, 0.5)
    p = upper_p(max(0, u))
    extras = [{"x": p["hr"][0], "y": p["hr"][1] - 20, "ang": -70, "folded": True, "w": 14, "h": 36}]
    extras.append({"x": p["head"][0] + 40, "y": p["head"][1] - 30, "plane": True, "ang": -30, "w": 22, "h": 10})
    return p, extras


def special_skip(i, n):
    return vanish(i, n)


def special_sweep(i, n):
    u, t = env(i, n, 0.3, 0.52)
    p = sweep_p(max(0, u))
    extras = [{"x": 280 + k * 28, "y": 418, "ang": 6, "w": 22, "h": 9} for k in range(4)]
    return p, extras


def super_storm(i, n):
    t = i / max(n - 1, 1)
    p = deepcopy(R)
    p["hl"] = (200, 200)
    p["hr"] = (320, 196)
    extras = []
    for k in range(8):
        extras.append({
            "x": 256 + math.cos(t * 5 + k) * (40 + t * 80),
            "y": 180 + math.sin(t * 4 + k * 0.7) * (30 + t * 50),
            "ang": k * 25 + t * 40, "w": 14, "h": 20,
        })
    return p, extras


def super_bind(i, n):
    t = i / max(n - 1, 1)
    p = grab_p(min(1, t * 1.4))
    extras = [{"x": 360, "y": 210, "ang": 0, "w": 40 + t * 20, "h": 52, "folded": True}]
    extras.append({"x": 360, "y": 210, "ang": 90 * t, "w": 40, "h": 10})
    return p, extras


def super_folds(i, n):
    t = i / max(n - 1, 1)
    p = lift(R, -20 * t)
    p["hl"] = (190, 170)
    p["hr"] = (330, 168)
    extras = []
    for k in range(10):
        extras.append({
            "x": 256 + math.cos(k * 0.8 + t * 6) * (30 + t * 100),
            "y": 160 + math.sin(k * 1.1 + t * 5) * (20 + t * 90),
            "ang": k * 18, "w": 12 + (k % 3) * 4, "h": 18, "folded": k % 2 == 0, "plane": k % 3 == 0,
        })
    return p, extras


def stun_p(i, n):
    p = deepcopy(R)
    p["hl"] = (190, 250)
    p["hr"] = (330, 248)
    p["head"] = (256, 142)
    return p, [paper_at((256, 120), 20)]


CLIPS = {
    # locomotion
    "idle": (8, True, 12, clip_idle),
    "select": (8, True, 10, clip_select),
    "intro": (6, False, 8, intro_p),
    "walk_forward": (6, True, 6, lambda i, n: walk_cycle(i, n, False, False)),
    "walk_backward": (6, True, 6, lambda i, n: walk_cycle(i, n, True, False)),
    "run": (6, True, 5, lambda i, n: walk_cycle(i, n, False, True)),
    "crouch": (8, False, 6, lambda i, n: (crouch_p(min(1, i / max(n - 2, 1))), [paper_at((200, 340), -10)])),
    "jump": (6, False, 6, loco_jump),
    "dash": (6, False, 5, loco_dash),
    "charge": (6, True, 6, loco_charge),
    "teleport": (6, False, 5, vanish),
    "counter_parry": (6, False, 5, lambda i, n: parry_p(i, n, False)),
    "air_parry": (8, False, 4, lambda i, n: parry_p(i, n, True)),
    # normals — unique first poses
    "light_quick": (8, False, 4, make_attack(jab, "slash")),
    "light_b": (8, False, 4, make_attack(cross, "slash")),
    "light_c": (8, False, 4, make_attack(hook, "slash")),
    "elbow": (14, False, 4, make_attack(elbow_p, "fan")),
    "heavy_b": (14, False, 4, make_attack(kick_p, "kick")),
    "heavy_normal": (20, False, 4, make_attack(heavy_p, "slash")),
    "crouch_light": (8, False, 4, None),  # filled by _fix_crouch_light
    "low_sweep": (14, False, 4, make_attack(sweep_p, "low")),
    "crouch_heavy": (20, False, 4, lambda i, n: (
        mix(crouch_p(0.8), heavy_p(max(0, env(i, n)[0])), 0.55),
        [{"x": 340, "y": 300, "ang": -50, "w": 12, "h": 40, "folded": True}],
    )),
    "uppercut": (20, False, 4, make_attack(upper_p, "rise")),
    "air_l": (8, False, 4, make_attack(air_jab, "slash")),
    "air_m": (14, False, 4, make_attack(air_med, "slash")),
    "air_h": (20, False, 4, make_attack(air_heavy, "slash")),
    "air_k": (14, False, 4, make_attack(air_kick, "kick")),
    # guards
    "stand_block": (8, True, 8, lambda i, n: (block_high(1), [{"x": 274, "y": 168, "fan": True, "w": 20, "h": 28, "ang": -8 + i}])),
    "crouch_block": (8, True, 8, lambda i, n: (block_low(1), [{"x": 268, "y": 250, "fan": True, "w": 18, "h": 24, "ang": 6}])),
    "light_hit_reaction": (8, False, 4, lambda i, n: (hit_light(i / max(n - 1, 1)), [])),
    "heavy_hit_reaction": (14, False, 4, lambda i, n: (hit_heavy(i / max(n - 1, 1)), [])),
    "air_hit_light": (8, False, 4, lambda i, n: air_hit_p(i, n, False)),
    "air_hit_heavy": (14, False, 4, lambda i, n: air_hit_p(i, n, True)),
    "air_tumble": (14, True, 4, air_tumble_p),
    "knockout": (16, False, 5, lambda i, n: (ko_p(i / max(n - 1, 1)), [paper_at((220, 400), 70)])),
    "grabbed": (14, False, 4, grabbed_p),
    "thrown": (14, False, 4, lambda i, n: thrown_p(i, n, False)),
    "thrown_up": (14, False, 4, lambda i, n: thrown_p(i, n, True)),
    "parry_stun": (8, False, 4, stun_p),
    # system
    "chase": (16, False, 4, chase_p),
    "crash": (16, False, 4, crash_p),
    "throw": (16, False, 4, throw_p),
    "exchange": (16, False, 4, exchange_p),
    "reflect": (16, False, 4, reflect_p),
    "surge": (16, False, 4, surge_p),
    # specials
    "paper_cut": (20, False, 4, special_cut),
    "sheet_dash": (20, False, 4, special_dash),
    "fold_guard": (20, False, 4, special_guard),
    "origami_rise": (20, False, 4, special_rise),
    "page_skip": (20, False, 4, special_skip),
    "ream_sweep": (20, False, 4, special_sweep),
    # supers
    "paper_storm": (24, False, 4, super_storm),
    "manila_bind": (24, False, 4, super_bind),
    "thousand_folds": (24, False, 4, super_folds),
}


def _fix_crouch_light():
    def b(i, n):
        u, _ = env(i, n)
        p = crouch_p(0.85)
        ext = max(0.0, u)
        p["hr"] = (p["hr"][0] + 90 * ext, p["hr"][1] - 6)
        p["er"] = (p["er"][0] + 40 * ext, p["er"][1])
        return p, [{"x": p["hr"][0] + 16, "y": p["hr"][1], "ang": 4, "w": 8, "h": 26, "folded": True}]
    CLIPS["crouch_light"] = (8, False, 4, b)


_fix_crouch_light()


NORMALS = {
    "5L": {"clip": "light_quick", "startup": 3, "active": 2, "recovery": 9, "level": "mid", "air": False, "cels": [2, 4], "tier": "L"},
    "5L2": {"clip": "light_b", "startup": 5, "active": 4, "recovery": 8, "level": "mid", "air": False, "cels": [2, 4], "tier": "L"},
    "5L3": {"clip": "light_c", "startup": 6, "active": 3, "recovery": 11, "level": "mid", "air": False, "cels": [2, 5], "tier": "L"},
    "5M": {"clip": "elbow", "startup": 6, "active": 4, "recovery": 12, "level": "mid", "air": False, "cels": [4, 7], "tier": "M"},
    "5K": {"clip": "heavy_b", "startup": 9, "active": 5, "recovery": 14, "level": "mid", "air": False, "cels": [4, 8], "tier": "K"},
    "5H": {"clip": "heavy_normal", "startup": 9, "active": 6, "recovery": 14, "level": "mid", "air": False, "cels": [6, 11], "tier": "H"},
    "2L": {"clip": "crouch_light", "startup": 3, "active": 2, "recovery": 9, "level": "low", "air": False, "cels": [2, 4], "tier": "L"},
    "2K": {"clip": "low_sweep", "startup": 6, "active": 5, "recovery": 11, "level": "low", "air": False, "cels": [4, 8], "tier": "K"},
    "2H": {"clip": "crouch_heavy", "startup": 9, "active": 6, "recovery": 17, "level": "mid", "air": False, "cels": [6, 11], "tier": "H"},
    "2M": {"clip": "uppercut", "startup": 7, "active": 4, "recovery": 18, "level": "mid", "air": False, "cels": [6, 12], "tier": "M"},
    "jL": {"clip": "air_l", "startup": 3, "active": 9, "recovery": 9, "level": "high", "air": True, "cels": [2, 5], "tier": "L"},
    "jM": {"clip": "air_m", "startup": 6, "active": 9, "recovery": 17, "level": "high", "air": True, "cels": [4, 8], "tier": "M"},
    "jH": {"clip": "air_h", "startup": 9, "active": 9, "recovery": 13, "level": "high", "air": True, "cels": [6, 12], "tier": "H"},
    "jK": {"clip": "air_k", "startup": 6, "active": 9, "recovery": 11, "level": "high", "air": True, "cels": [4, 8], "tier": "K"},
}

SPECIALS = [
    {"clip": "paper_cut", "name": "Paper Cut", "command": "236L", "tier": "regular", "startup": 6, "active": 5, "recovery": 18, "kind": "strike", "air_only": False, "tele_at": 6, "dmg": 75},
    {"clip": "sheet_dash", "name": "Sheet Dash", "command": "66M", "tier": "regular", "startup": 5, "active": 8, "recovery": 15, "kind": "dash", "air_only": False, "tele_at": 5, "dmg": 61},
    {"clip": "fold_guard", "name": "Fold Guard", "command": "214M", "tier": "regular", "startup": 5, "active": 12, "recovery": 18, "kind": "parry", "air_only": False, "tele_at": 5},
    {"clip": "origami_rise", "name": "Origami Rise", "command": "623H", "tier": "regular", "startup": 7, "active": 7, "recovery": 22, "kind": "rising", "air_only": False, "tele_at": 7, "dmg": 84},
    {"clip": "page_skip", "name": "Page Skip", "command": "22M", "tier": "regular", "startup": 10, "active": 7, "recovery": 28, "kind": "teleport", "air_only": False, "tele_at": 10, "dmg": 54},
    {"clip": "ream_sweep", "name": "Ream Sweep", "command": "214K", "tier": "regular", "startup": 8, "active": 6, "recovery": 24, "kind": "strike", "air_only": False, "tele_at": 8, "level": "low", "dmg": 75},
    {"clip": "paper_storm", "name": "Paper Storm", "command": "236236L", "tier": "super", "startup": 12, "active": 6, "recovery": 23, "kind": "projectile", "air_only": False, "tele_at": 12},
    {"clip": "manila_bind", "name": "Manila Bind", "command": "214214L", "tier": "super", "startup": 20, "active": 6, "recovery": 21, "kind": "projectile", "air_only": False, "tele_at": 20},
    {"clip": "thousand_folds", "name": "Thousand Folds", "command": "236236H", "tier": "finisher", "startup": 38, "active": 12, "recovery": 9, "kind": "strike", "air_only": False, "tele_at": 38},
]

STYLE = {"name": "Page Storm", "cost": 500, "steps": ["page_skip", "paper_cut", "origami_rise"]}

ROUTES = [
    {"name": "Paper Pop", "route": "2L > 5L > 5H xx [Paper Cut]"},
    {"name": "Fold Skip", "route": "66 > 6L > 5H xx [Sheet Dash] > 2L xx [Ream Sweep]"},
    {"name": "Fan Buffer", "route": "[Fold Guard] > 66 > 5H xx [Origami Rise]"},
    {"name": "Crane Launcher", "route": "2H xx [Origami Rise] > j.H > j.L"},
    {"name": "Page Cross", "route": "j.H > 5L > 5H xx [Page Skip] > 2L"},
    {"name": "Floor Ream", "route": "44 > 2L > 5L xx [Ream Sweep] > 66 > 5H"},
    {"name": "Slide Cut", "route": "[Sheet Dash] > 5L > 5H xx [Paper Cut]"},
    {"name": "Storm Payload", "route": "2L > 5H xx SP-[Paper Storm]"},
    {"name": "Bind Screen", "route": "j.L > 5L > 5H xx SP-[Manila Bind]"},
    {"name": "Thousand Fold Lock", "route": "2L > 5L > 5H xx ULT-[Thousand Folds]"},
    {"name": "Uppercut Climb", "route": "2M (Down+Y) > jump-cancel > j.L > j.H"},
]


def build_fx(dest):
    fx = {}
    specs = {
        "paper_projectile": 8,
        "paper_cut_slash": 8,
        "origami_crane": 8,
        "folder_snap": 8,
        "paper_storm_burst": 8,
    }
    for name, n in specs.items():
        frames = []
        folder = dest / "fx" / name
        folder.mkdir(parents=True, exist_ok=True)
        paths = []
        for i in range(n):
            im = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
            d = ImageDraw.Draw(im)
            t = i / max(n - 1, 1)
            if name == "paper_projectile":
                draw_paper(d, 256 + t * 40, 256, -20 + t * 30, 28, 18, 1, False, True, False)
            elif name == "paper_cut_slash":
                draw_paper(d, 280, 220, -50 + t * 90, 8, 50, 1, True, False, False)
            elif name == "origami_crane":
                draw_paper(d, 256, 220 - t * 20, t * 20, 26, 16, 1, True, True, False)
            elif name == "folder_snap":
                draw_paper(d, 256, 230, 0, 40, 52, 1, True, False, False)
                draw_paper(d, 256, 230, 80 * t, 40, 12, 1, False, False, False)
            else:
                for k in range(6):
                    draw_paper(d, 256 + math.cos(k + t * 4) * 50 * t, 230 + math.sin(k + t * 3) * 40 * t,
                               k * 20, 14, 20, 1, k % 2 == 0, False, False)
            path = folder / f"{i:02d}.png"
            im.save(path)
            paths.append(f"res://assets/fighters/slipnote/fx/{name}/{i:02d}.png")
            frames.append(im)
        fx[name] = {"frames": paths, "ticks": 3}
    return fx


def pin_feet(im, airborne=False):
    if airborne:
        return im
    a = np.array(im.split()[-1])
    rows = np.nonzero(a.max(axis=1) >= 128)[0]
    if len(rows) == 0:
        return im
    bottom = int(rows.max())
    dy = OY - bottom
    if dy == 0:
        return im
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.paste(im, (0, dy))
    return out


def render_all(dest):
    dest.mkdir(parents=True, exist_ok=True)
    clips = {}
    for name, (n, loop, tick, builder) in CLIPS.items():
        frames = []
        for i in range(n):
            pose, extras = builder(i, n)
            extras = [e for e in extras if e.get("w", 1) or e.get("h", 1) or e.get("fan") or e.get("plane")]
            im = pin_feet(draw_rig(pose, extras), airborne=float(pose.get("air", 0) or 0) > 0)
            frames.append(im)
        ticks = [tick] * n
        clips[name] = save_clip(name, frames, ticks, loop, dest)
        print(f"  {name:20s} {n:2d} cels")
    return clips


def write_json(clips, fx):
    data = {
        "id": FID,
        "name": DISPLAY,
        "archetype": ARCH,
        "identity": "Stick-figure paper trickster. Red bandana wrap over the face. Not a cowboy.",
        "appearance": "Ink-black stick body, round head, red bandana covering nose and mouth with back knot and two tails. White slit eyes above the cloth. Off-white paper sheets as weapons. No hat, holster, star, or spurs.",
        "stats": STATS,
        "canvas": [CANVAS, CANVAS],
        "origin": [OX, OY],
        "scale": 1.0,
        "idle_top": LOCKED,
        "size_locked": True,
        "generated": True,
        "generated_cels": True,
        "custom": True,
        "palettes": PALETTES,
        "clips": clips,
        "fx": fx,
        "specials": SPECIALS,
        "normals": NORMALS,
        "style": STYLE,
    }
    JSON_PATH.parent.mkdir(parents=True, exist_ok=True)
    JSON_PATH.write_text(json.dumps(data, indent=1), encoding="utf-8")


def write_roster():
    rows = json.loads(ROSTER.read_text(encoding="utf-8"))
    rows = [r for r in rows if r.get("id") != FID]
    rows.append({
        "id": FID,
        "name": DISPLAY,
        "archetype": ARCH,
        "stats": STATS,
        "clips": len(CLIPS),
        "specials": 9,
        "fx": 5,
    })
    ROSTER.write_text(json.dumps(rows, indent=1) + "\n", encoding="utf-8")


def write_combos():
    data = json.loads(COMBOS.read_text(encoding="utf-8"))
    data[FID] = ROUTES
    COMBOS.write_text(json.dumps(data, indent=1) + "\n", encoding="utf-8")


def write_brief():
    src = BRIEF_A if BRIEF_A.is_file() else BRIEF_B
    if not src.is_file():
        raise SystemExit("Slipnote brief missing — write 22_slipnote.md first")
    text = src.read_text(encoding="utf-8")
    BRIEF_A.parent.mkdir(parents=True, exist_ok=True)
    BRIEF_B.parent.mkdir(parents=True, exist_ok=True)
    BRIEF_A.write_text(text, encoding="utf-8")
    BRIEF_B.write_text(text, encoding="utf-8")


def patch_readmes():
    line = "| 22 | [22_slipnote.md](22_slipnote.md) | Slipnote |\n"
    for path in (README_A, README_B):
        if not path.is_file():
            continue
        t = path.read_text(encoding="utf-8")
        if "22_slipnote" in t:
            continue
        if "| 21 |" in t:
            # append after last 21 row
            idx = t.rfind("| 21 |")
            end = t.find("\n", idx)
            t = t[: end + 1] + line + t[end + 1 :]
            # bump counts in the intro if present
            t = t.replace("Twenty-one selectable fighters", "Twenty-two selectable fighters")
            t = t.replace("**22 production briefs**", "**23 production briefs**")
            t = t.replace("21 production briefs", "23 production briefs")
        path.write_text(t, encoding="utf-8")


def patch_low_moves():
    path = GAME / "scripts" / "sim" / "fighter_def.gd"
    t = path.read_text(encoding="utf-8")
    if '"ream_sweep"' not in t:
        t = t.replace('"wick_whip"]', '"wick_whip", "ream_sweep"]')
        path.write_text(t, encoding="utf-8")


def patch_palettes_catalog():
    path = ROOT / "tools" / "sprite_studio" / "catalog.py"
    t = path.read_text(encoding="utf-8")
    needle = '    "ill_mask_fire":'
    row = '    "slipnote": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["INK", 0.66, 0.35, 0.75, 0.62, 0.45], ["GOLD LEAF", 0.12, 1.05, 1.12, 0.12, 0.32], ["CYAN PAGE", 0.52, 1.1, 1.08, 0.52, 0.28]],\n'
    if '"slipnote"' not in t:
        t = t.replace(needle, row + needle)
        path.write_text(t, encoding="utf-8")


def copy_pack(dest_assets):
    PACK.mkdir(parents=True, exist_ok=True)
    if PACK.exists():
        for child in PACK.iterdir():
            if child.is_dir():
                shutil.rmtree(child)
            else:
                child.unlink()
    shutil.copytree(dest_assets, PACK / "cels")
    shutil.copy2(JSON_PATH, PACK / "slipnote.json")
    (PACK / "README.md").write_text(
        "# Slipnote pack\n\nPlayable stick-figure fighter. Red bandana wrap, paper-sheet kit. "
        "Cels are 512×512, origin (256,430), idle height 320. Generated by `tools/build_slipnote.py`.\n",
        encoding="utf-8",
    )


def copy_workspace(dest_assets):
    if WORK.exists():
        shutil.rmtree(WORK)
    shutil.copytree(dest_assets, WORK)


def identity_shot(clips_dir):
    idle0 = clips_dir / "idle" / "00.png"
    if idle0.is_file():
        im = Image.open(idle0).convert("RGBA")
        GROUND.parent.mkdir(parents=True, exist_ok=True)
        im.save(GROUND)
        port = ASSETS / "portrait.png"
        crop = im.crop((140, 70, 400, 330)).resize((256, 256), Image.Resampling.LANCZOS)
        crop.save(port)
        (WORK).mkdir(parents=True, exist_ok=True)
        crop.save(WORK / "portrait.png")


def main():
    print("Building Slipnote...")
    if ASSETS.exists():
        shutil.rmtree(ASSETS)
    ASSETS.mkdir(parents=True)
    clips = render_all(ASSETS)
    fx = build_fx(ASSETS)
    write_json(clips, fx)
    write_roster()
    write_combos()
    write_brief()
    patch_readmes()
    patch_low_moves()
    patch_palettes_catalog()
    copy_pack(ASSETS)
    copy_workspace(ASSETS)
    identity_shot(ASSETS)
    print(f"done: {len(clips)} clips, {sum(len(c['frames']) for c in clips.values())} cels")
    print(f"json {JSON_PATH}")
    print(f"assets {ASSETS}")


if __name__ == "__main__":
    main()


