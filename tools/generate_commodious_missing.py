"""Build Commodious missing clips from his ChatGPT pack art (same man, unique poses)."""
from __future__ import annotations

import io
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
FID = "commodious_spells"
ASSETS = ROOT / "game" / "assets" / "fighters" / FID
CANVAS = 512
OX, OY = 256, 430
LOCKED_H = 320.0
ALPHA_T = 40
MIN_ROW = 6

sys.path.insert(0, str(ROOT / "tools" / "sprite_studio"))
from catalog import load_manifest, save_manifest  # noqa: E402
from engine import add_frames, push_clip, set_ticks  # noqa: E402

VIOLET = (132, 72, 214, 230)
VIOLET_SOFT = (160, 110, 230, 140)
GOLD = (230, 196, 78, 220)
SILVER = (210, 220, 235, 170)
LOC = (42, 28, 22, 235)
WHITE = (248, 246, 255, 210)

LOOP = {
    "idle", "select", "walk_forward", "walk_backward", "run", "charge", "air_tumble",
    "stand_block", "crouch_block",
}

# clip -> (cels, loop, ticks-each, desc)
SPECS = {
    "idle": (8, True, 4, "Arcane guard loop"),
    "select": (8, True, 4, "Character-select showcase"),
    "walk_forward": (8, True, 5, "Controlled walk right"),
    "walk_backward": (8, True, 5, "Retreat left, facing right"),
    "run": (8, True, 3, "Faster forward run"),
    "crouch": (4, False, 6, "Compact guarded crouch"),
    "jump": (8, False, 4, "Crouch, rise, apex, land"),
    "dash": (6, False, 3, "Low explosive dash"),
    "charge": (5, True, 4, "Forward pressure step"),
    "teleport": (8, False, 3, "Short violet vanish"),
    "counter_parry": (6, False, 3, "Open-palm system parry"),
    "air_hit_light": (8, False, 3, "Airborne light pop"),
    "air_hit_heavy": (14, False, 3, "Launched crumple"),
    "air_tumble": (14, True, 3, "Falling ragdoll loop"),
    "surge": (16, False, 2, "Comeback flash, power-up"),
    "dread_lash": (20, False, 2, "Mid-range loc whip"),
    "mirror_step": (20, False, 2, "Reflective side-switch slide"),
    "rune_palm": (20, False, 2, "Delayed sigil palm"),
    "crossfade_lift": (20, False, 2, "Rising anti-air launcher"),
    "double_take": (20, False, 2, "Mirrored silhouette reform"),
    "identity_guard": (20, False, 2, "Timed identity-read parry"),
    "borrowed_face_activation": (24, False, 2, "Copy-super startup"),
    "borrowed_face_reversion": (20, False, 2, "Copy-super end"),
    "dread_constellation": (24, False, 2, "Loc-spell barrage super"),
    "house_of_many_faces": (24, False, 2, "Finisher mirrored doorway"),
    "aerial_attack": (8, False, 3, "Legacy diagonal heel strike"),
}


def clip_pngs(name: str) -> list[Image.Image]:
    d = ASSETS / name
    if not d.is_dir():
        return []
    out = []
    for p in sorted(d.glob("*.png")):
        if p.stat().st_size < 20000:
            continue
        im = Image.open(p).convert("RGBA")
        if np.asarray(im)[:, :, 3].sum() < 8000:
            continue
        out.append(im)
    return out


def alpha(im):
    return np.asarray(im)[:, :, 3] > ALPHA_T


def rows(a):
    r = np.nonzero(a.sum(axis=1) >= MIN_ROW)[0]
    if len(r) == 0:
        r = np.nonzero(a.any(axis=1))[0]
    return r


def bbox(im):
    a = alpha(im)
    if not a.any():
        return None
    ys, xs = np.nonzero(a)
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def harden(im: Image.Image) -> Image.Image:
    arr = np.array(im, dtype=np.uint8, copy=True)
    if arr.ndim == 3 and arr.shape[2] == 4:
        solid = arr[:, :, 3] >= 96
        arr[:, :, 3] = np.where(solid, 255, 0)
        arr[:, :, :3] = np.where(solid[:, :, None], arr[:, :, :3], 0)
    return Image.fromarray(arr, "RGBA")


def translate(im, dx, dy):
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.paste(im, (int(round(dx)), int(round(dy))), im)
    return out


def affine(im, rot=0.0, sx=1.0, sy=1.0, tx=0.0, ty=0.0, pivot=None):
    p = im.convert("RGBA")
    px, py = pivot or (OX, int(OY - 140))
    if abs(sx - 1.0) > 1e-4 or abs(sy - 1.0) > 1e-4:
        p = p.transform(
            p.size, Image.AFFINE,
            (1.0 / sx, 0, px - px / sx, 0, 1.0 / sy, py - py / sy),
            resample=Image.NEAREST,
        )
    if abs(rot) > 1e-3:
        p = p.rotate(-rot, resample=Image.NEAREST, center=(px, py))
    if tx or ty:
        p = translate(p, tx, ty)
    return p


def ground(im, air=False, lift=0):
    a = alpha(im)
    r = rows(a)
    if len(r) == 0:
        return im
    bot, top = int(r.max()), int(r.min())
    ys, xs = np.nonzero(a)
    feet = xs[ys > bot - 36]
    cx = float(feet.mean()) if len(feet) else float(xs.mean())
    dx = OX - cx
    dy = (OY - lift) - bot if not air else (OY - 70 - lift) - bot
    if abs(dx) > 140:
        dx = max(-140, min(140, dx))
    return translate(im, dx, dy)


def lock_stand(im, target=LOCKED_H):
    b = bbox(im)
    if not b:
        return im
    h = max(1, b[3] - b[1])
    sc = target / float(h)
    if abs(sc - 1.0) < 0.03:
        return im
    sc = float(np.clip(sc, 0.78, 1.28))
    nw = max(1, int(round(CANVAS * sc)))
    nh = max(1, int(round(CANVAS * sc)))
    scaled = im.resize((nw, nh), Image.Resampling.LANCZOS)
    ox = int(round(OX * sc - OX))
    oy = int(round(OY * sc - OY))
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.paste(scaled, (-ox, -oy), scaled)
    return ground(canvas)


def pick(src: list[Image.Image], idxs: list[int]) -> list[Image.Image]:
    if not src:
        return []
    return [src[i % len(src)].copy() for i in idxs]


def stretch(src: list[Image.Image], n: int) -> list[Image.Image]:
    if not src:
        return []
    if len(src) == n:
        return [im.copy() for im in src]
    out = []
    for i in range(n):
        out.append(src[int(round(i * (len(src) - 1) / max(n - 1, 1)))].copy())
    return out


def overlay(base: Image.Image, extra: Image.Image) -> Image.Image:
    out = base.copy()
    out.alpha_composite(extra)
    return out


def layer() -> Image.Image:
    return Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))


def scalp(im):
    a = alpha(im)
    if not a.any():
        return OX, 170
    ys, xs = np.nonzero(a)
    top, bot = int(ys.min()), int(ys.max())
    cx = float(xs.mean())
    cut = top + 0.18 * max(1, bot - top)
    band = xs[(ys <= cut) & (np.abs(xs - cx) < 36)]
    if len(band) == 0:
        band = xs[ys <= cut]
    return int(np.median(band)) if len(band) else int(cx), top + 8


def hand_front(im):
    a = alpha(im)
    if not a.any():
        return 340, 260
    ys, xs = np.nonzero(a)
    right = int(xs.max())
    band_y = ys[xs >= right - 18]
    return right - 4, int(np.median(band_y)) if len(band_y) else 260


def draw_lines(draw, pts, color, width):
    if len(pts) < 2:
        return
    draw.line(pts, fill=color, width=width, joint="curve")


def bezier(p0, p1, p2, steps=18):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        x = u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0]
        y = u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1]
        pts.append((x, y))
    return pts


def fx_glow(im, amount=0.35, color=VIOLET_SOFT):
    a = np.asarray(im)[:, :, 3]
    if not a.any():
        return im
    mask = Image.fromarray(a, "L").filter(ImageFilter.GaussianBlur(8))
    glow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    tint = Image.new("RGBA", im.size, color)
    glow.paste(tint, (0, 0), mask.point(lambda v: int(v * amount)))
    return overlay(glow, im)


def fx_lash(im, t, reach=210, spread=3):
    fx = layer()
    d = ImageDraw.Draw(fx)
    sx, sy = scalp(im)
    for i in range(spread):
        ang = -18 + i * 14 + 8 * math.sin(t * math.pi)
        r = reach * (0.55 + 0.45 * t)
        ex = sx + r * math.cos(math.radians(ang))
        ey = sy + 36 + r * 0.22 * math.sin(math.radians(ang + 20)) + i * 10
        mid = (sx + (ex - sx) * 0.45, sy - 28 - i * 6)
        pts = bezier((sx, sy + 8), mid, (ex, ey))
        draw_lines(d, pts, LOC, 5 - i)
        draw_lines(d, pts, VIOLET, 2)
        d.ellipse((ex - 5, ey - 5, ex + 5, ey + 5), fill=GOLD if t > 0.7 else VIOLET)
    return overlay(im, fx)


def fx_orbit(im, t, n=8):
    fx = layer()
    d = ImageDraw.Draw(fx)
    sx, sy = scalp(im)
    rad = 70 + 40 * t
    for i in range(n):
        a = t * math.tau + i * math.tau / n
        x = sx + rad * math.cos(a)
        y = sy + 40 + rad * 0.55 * math.sin(a)
        d.regular_polygon((x, y, 7), 4, fill=GOLD if i % 2 else VIOLET)
    return overlay(im, fx)


def fx_rune(im, t, ahead=70):
    fx = layer()
    d = ImageDraw.Draw(fx)
    hx, hy = hand_front(im)
    x, y = hx + ahead * t, hy - 8
    s = 10 + 16 * t
    d.regular_polygon((x, y, s), 6, outline=VIOLET, fill=VIOLET_SOFT)
    d.regular_polygon((x, y, s * 0.55), 4, outline=GOLD)
    if t > 0.75:
        d.ellipse((x - s * 1.4, y - s * 1.4, x + s * 1.4, y + s * 1.4), outline=WHITE, width=2)
    return overlay(im, fx)


def fx_mirror(im, t, xoff=40):
    fx = layer()
    d = ImageDraw.Draw(fx)
    b = bbox(im) or (200, 140, 320, 430)
    x1 = min(CANVAS - 36, b[2] + 10 + xoff)
    h = 200 * (0.45 + 0.55 * t)
    y1 = OY - h
    d.rounded_rectangle((x1, y1, x1 + 18, OY - 8), radius=7, fill=(210, 220, 240, 90), outline=VIOLET, width=2)
    ghost = translate(colorize(im, (170, 140, 230), 0.55), 28 + 12 * t, -2)
    arr = np.array(ghost)
    arr[:, :, 3] = (arr[:, :, 3] * (0.18 + 0.16 * t)).astype(np.uint8)
    ghost = Image.fromarray(arr, "RGBA")
    return overlay(overlay(im, ghost), fx)


def fx_shards(im, t, n=10):
    fx = layer()
    d = ImageDraw.Draw(fx)
    b = bbox(im) or (200, 140, 320, 430)
    cx = (b[0] + b[2]) / 2
    cy = (b[1] + b[3]) / 2
    for i in range(n):
        ang = i * math.tau / n + t * 1.4
        r = 30 + 90 * t
        x = cx + r * math.cos(ang)
        y = cy + r * 0.7 * math.sin(ang)
        s = 6 + 8 * t
        d.polygon([(x, y - s), (x + s, y), (x, y + s * 0.4)], fill=VIOLET if i % 2 else SILVER)
    return overlay(im, fx)


def fx_door(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    b = bbox(im) or (200, 140, 320, 430)
    w = 16 + 8 * t
    h = 230 * (0.4 + 0.6 * t)
    x = min(CANVAS - 28, b[2] + 14)
    y = OY - h
    d.rounded_rectangle((x, y, x + w, OY - 6), radius=8, fill=(200, 210, 235, 80), outline=VIOLET, width=2)
    if t > 0.5:
        for i in range(3):
            yy = y + 36 + i * 48
            d.ellipse((x - 6, yy, x + w + 6, yy + 12), outline=VIOLET_SOFT)
    return overlay(im, fx)


def fx_disc(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    hx, hy = hand_front(im)
    r = 16 + 18 * t
    d.ellipse((hx - r, hy - r, hx + r, hy + r), outline=SILVER, width=3)
    d.ellipse((hx - r * 0.55, hy - r * 0.55, hx + r * 0.55, hy + r * 0.55), outline=VIOLET, width=2)
    return overlay(im, fx)


def fx_helix(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    sx, sy = scalp(im)
    for i in range(10):
        a = t * math.tau * 2 + i * 0.7
        x = sx + 26 * math.cos(a)
        y = sy + 10 + i * 16
        d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=VIOLET)
    return overlay(im, fx)


def colorize(im, rgb, amount):
    arr = np.array(im, dtype=np.float32)
    a = arr[:, :, 3] > 8
    for i in range(3):
        arr[:, :, i] = np.where(a, arr[:, :, i] * (1 - amount) + rgb[i] * amount, arr[:, :, i])
    arr[:, :, 3] = np.where(a, arr[:, :, 3], 0)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def faceless(im, amount):
    out = colorize(im, (90, 50, 160), amount)
    if amount < 0.55:
        return out
    arr = np.array(out)
    b = bbox(out)
    if not b:
        return out
    # flatten the head band into a blank oval
    x0, y0, x1, y1 = b
    head = arr[y0:y0 + max(20, int((y1 - y0) * 0.28)), x0:x1]
    mask = head[:, :, 3] > 8
    head[mask, 0] = 78
    head[mask, 1] = 42
    head[mask, 2] = 140
    arr[y0:y0 + head.shape[0], x0:x1] = head
    return Image.fromarray(arr, "RGBA")


def on_canvas(im, pad=6):
    b = bbox(im)
    if not b:
        return False
    return b[0] >= pad and b[1] >= pad and b[2] <= CANVAS - pad and b[3] <= CANVAS - pad


def pose(im, rot=0, sx=1, sy=1, tx=0, ty=0, air=False, lift=0, stand=True):
    out = affine(im, rot, sx, sy, tx, ty)
    out = ground(out, air=air, lift=lift)
    if not on_canvas(out):
        out = affine(im, rot * 0.35, 1.0 + (sx - 1.0) * 0.35, 1.0 + (sy - 1.0) * 0.35, tx * 0.4, ty * 0.4)
        out = ground(out, air=air, lift=lift)
    return harden(out)


class Bank:
    def __init__(self):
        self.cache = {}

    def __call__(self, name: str) -> list[Image.Image]:
        if name not in self.cache:
            self.cache[name] = clip_pngs(name)
        return self.cache[name]

    def one(self, name: str, i: int = 0) -> Image.Image:
        src = self(name)
        if not src:
            src = self("intro") or self("stand_block")
        return src[i % len(src)].copy()


def build(bank: Bank, clip: str, n: int) -> list[Image.Image]:
    intro = bank("intro")
    guard = bank("stand_block")
    chase = bank("chase")
    exch = bank("exchange")
    crouch_b = bank("crouch_block")
    upper = bank("uppercut")
    airk = bank("air_k")
    airp = bank("air_parry")
    airh = bank("air_h")
    airm = bank("air_m")
    airl = bank("air_l")
    thrown = bank("thrown")
    thrown_up = bank("thrown_up")
    grabbed = bank("grabbed")
    heavy = bank("heavy_normal")
    jab = bank("light_quick")
    reflect = bank("reflect")
    kick = bank("heavy_b") or bank("air_k")

    def g(*names):
        for name in names:
            src = bank(name)
            if src:
                return src
        return intro or guard

    if clip == "idle":
        srcs = pick(intro, [0, 5, 0, 5]) + pick(guard, [0, 2]) + pick(jab, [0]) + pick(intro, [0])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            out.append(pose(im, ty=-3 * math.sin(t * math.tau)))
        return out

    if clip == "select":
        srcs = pick(intro, [1, 3, 5, 3, 1, 0]) + pick(guard, [1]) + pick(intro, [5])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            out.append(pose(im, rot=-2 + 4 * math.sin(t * math.pi), tx=4 * math.sin(t * math.tau)))
        return out

    if clip == "walk_forward":
        srcs = pick(chase, [0, 2, 4, 6, 8, 10, 12, 14]) if chase else pick(intro, list(range(8)))
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            step = math.sin(i / n * math.tau)
            out.append(pose(im, tx=6 + 4 * step, ty=-4 * abs(step)))
        return out

    if clip == "walk_backward":
        srcs = pick(guard, [0, 2, 4, 6]) + pick(intro, [0, 5, 0, 5])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            step = math.sin(i / n * math.tau)
            out.append(pose(im, tx=-8 - 4 * step, ty=-3 * abs(step)))
        return out

    if clip == "run":
        srcs = pick(chase, [0, 3, 6, 9, 12, 15, 2, 8]) if chase else pick(intro, list(range(8)))
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            step = math.sin(i / n * math.tau)
            out.append(pose(im, rot=3, tx=10 + 6 * step, ty=-5 * abs(step)))
        return out

    if clip == "crouch":
        srcs = pick(crouch_b, [0, 2, 4, 6]) or pick(upper, [0, 1, 2, 3])
        return [pose(im, stand=False) for im in stretch(srcs, n)]

    if clip == "jump":
        seq = [
            pose(bank.one("crouch_block", 0), sy=0.9, ty=10, stand=False),
            pose(bank.one("uppercut", 0), sy=0.88, ty=6, stand=False),
            pose(bank.one("air_k", 0), air=True, lift=20, stand=False),
            pose(bank.one("air_parry", 2), air=True, lift=50, stand=False),
            pose(bank.one("air_h", 8 if airh else 0), air=True, lift=40, stand=False),
            pose(bank.one("air_k", 4), air=True, lift=16, stand=False),
            pose(bank.one("crouch_block", 1), sy=0.9, ty=8, stand=False),
            pose(bank.one("intro", 5)),
        ]
        return stretch(seq, n)

    if clip == "dash":
        srcs = pick(chase, [0, 3, 6, 9, 12, 15]) if chase else pick(intro, list(range(6)))
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            body = pose(im, rot=2, tx=14 * t, ty=-3)
            if 0.15 < t < 0.85:
                body = fx_glow(body, 0.22, VIOLET_SOFT)
            out.append(body)
        return out

    if clip == "charge":
        srcs = pick(chase, [1, 4, 8, 11, 14]) if chase else pick(guard, list(range(5)))
        return [pose(im, tx=10, ty=-3) for im in stretch(srcs, n)]

    if clip == "teleport":
        srcs = pick(exch, [0, 2, 5, 8, 10, 12, 14, 15]) if exch else pick(intro, list(range(8)))
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            vanish = 1.0 - abs(2 * t - 1.0)
            body = pose(im, rot=10 * vanish, sx=0.92 + 0.08 * (1 - vanish), ty=-8 * vanish)
            body = fx_shards(body, vanish)
            if vanish > 0.55:
                body = colorize(body, (140, 90, 220), 0.45 * vanish)
            out.append(body)
        return out

    if clip == "counter_parry":
        srcs = pick(reflect, [0, 2, 4, 6]) + pick(guard, [1, 3])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            body = pose(im, rot=-6, tx=-8, ty=-2)
            if t > 0.25:
                body = fx_disc(body, min(1.0, t * 1.2))
            out.append(body)
        return out

    if clip == "air_hit_light":
        srcs = pick(airp, [0, 2, 4]) + pick(thrown, [0, 3, 6]) + pick(airk, [2, 5])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            out.append(pose(im, rot=12 + 16 * t, sx=0.96, air=True, lift=20 + 10 * t, stand=False))
        return out

    if clip == "air_hit_heavy":
        srcs = pick(thrown, [0, 3, 6, 9, 12]) + pick(thrown_up, [0, 3, 6, 9]) + pick(grabbed, [2, 6, 10]) + pick(airh, [8, 10])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            out.append(pose(im, rot=18 + 28 * math.sin(t * math.pi), sy=0.88, air=True, lift=30 + 18 * t, stand=False))
        return out

    if clip == "air_tumble":
        srcs = pick(thrown, [1, 4, 7, 10, 13]) + pick(thrown_up, [2, 5, 8, 11]) + pick(airp, [1, 4, 6]) + pick(airh, [6, 10])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            out.append(pose(im, rot=20 * math.sin(t * math.tau), air=True, lift=24 + 8 * math.sin(i), stand=False))
        return out

    if clip == "surge":
        srcs = pick(intro, [0, 1, 3, 5]) + pick(guard, [0, 3, 6]) + pick(chase, [0, 4])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            pulse = 0.55 + 0.45 * math.sin(t * math.pi)
            body = pose(im, sy=1.0 + 0.06 * pulse, ty=-8 * pulse)
            body = fx_glow(body, 0.2 + 0.35 * pulse)
            if t > 0.3:
                body = fx_orbit(body, t, 6)
            out.append(body)
        return out

    if clip == "dread_lash":
        srcs = pick(intro, [0, 5]) + pick(heavy, [2, 6, 8, 12, 16]) + pick(guard, [0])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            env = 0.0
            if t < 0.25:
                env = -0.4 * (t / 0.25)
            elif t < 0.45:
                env = -0.4 + 1.4 * ((t - 0.25) / 0.20)
            else:
                env = max(0.0, 1.0 - (t - 0.45) / 0.55)
            body = pose(im, rot=-8 * env, tx=18 * max(0, env), ty=-4)
            reach = 80 + 160 * max(0, env)
            if t > 0.12:
                body = fx_lash(body, max(0, env), reach=reach, spread=4)
            out.append(body)
        return out

    if clip == "mirror_step":
        srcs = pick(exch, [0, 3, 6, 9, 12]) + pick(chase, [2, 8, 14]) + pick(guard, [0])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            slide = -20 + 50 * t if t < 0.6 else 30 - 10 * (t - 0.6)
            body = pose(im, rot=4, sx=1.04, tx=slide, ty=-2)
            if 0.15 < t < 0.75:
                body = fx_mirror(body, min(1.0, (t - 0.15) / 0.4), xoff=20)
            out.append(body)
        return out

    if clip == "rune_palm":
        srcs = pick(jab, [0, 2, 4]) + pick(heavy, [4, 8, 12]) + pick(intro, [3, 5])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            body = pose(im, rot=6 * t, tx=12 * t)
            if t > 0.2:
                body = fx_rune(body, min(1.0, (t - 0.2) / 0.6), ahead=80)
            out.append(body)
        return out

    if clip == "crossfade_lift":
        srcs = pick(upper, [0, 3, 6, 9, 12, 15, 18]) + pick(airh, [8]) + pick(guard, [0])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            air = 0.2 < t < 0.8
            lift = int(40 * math.sin(min(1, max(0, t - 0.15)) * math.pi))
            body = pose(im, rot=-10 * t, sy=1.04, air=air, lift=lift, stand=not air)
            if 0.2 < t < 0.75:
                body = fx_helix(body, t)
            out.append(body)
        return out

    if clip == "double_take":
        srcs = pick(exch, [0, 4, 8, 12]) + pick(intro, [0, 5]) + pick(guard, [2])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            mid = abs(t - 0.5) * 2
            body = pose(im, tx=18 if t > 0.45 else 0)
            if mid < 0.7:
                body = fx_shards(colorize(body, (150, 100, 220), 0.55 * (1 - mid)), 1 - mid)
            out.append(body)
        return out

    if clip == "identity_guard":
        srcs = pick(guard, [0, 2, 4, 6]) + pick(reflect, [1, 4, 7]) + pick(intro, [5])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            body = pose(im, rot=-5, tx=-6)
            if 0.15 < t < 0.8:
                body = fx_disc(body, min(1.0, (t - 0.15) / 0.4))
            if t > 0.55:
                body = fx_glow(body, 0.22)
            out.append(body)
        return out

    if clip == "borrowed_face_activation":
        srcs = pick(intro, [0, 1, 3, 5]) + pick(guard, [0, 4]) + pick(exch, [6, 10])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            body = pose(im, ty=-6 * t, sy=1.0 + 0.04 * t)
            body = fx_glow(faceless(body, min(1.0, t * 1.15)), 0.15 + 0.4 * t)
            if t > 0.35:
                body = fx_orbit(body, t, 7)
            out.append(body)
        return out

    if clip == "borrowed_face_reversion":
        srcs = pick(intro, [5, 3, 1, 0]) + pick(guard, [0]) + pick(exch, [12, 15])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            amt = max(0.0, 1.0 - t * 1.1)
            body = pose(im, ty=-4 * amt)
            body = fx_shards(faceless(body, amt), amt * 0.7)
            out.append(body)
        return out

    if clip == "dread_constellation":
        srcs = pick(heavy, [0, 4, 8, 12, 16]) + pick(intro, [3, 5]) + pick(guard, [0])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            body = pose(im, rot=-6 + 10 * math.sin(t * math.pi * 3), tx=8)
            if t > 0.12:
                body = fx_orbit(body, t, 8)
            if 0.35 < t < 0.85:
                body = fx_lash(body, 0.55 + 0.45 * math.sin(t * 8), reach=150, spread=5)
            out.append(body)
        return out

    if clip == "house_of_many_faces":
        srcs = pick(intro, [0, 1, 3, 5]) + pick(heavy, [8, 12]) + pick(guard, [0]) + pick(exch, [8])
        out = []
        for i, im in enumerate(stretch(srcs, n)):
            t = i / max(n - 1, 1)
            body = pose(im, tx=4)
            if t > 0.1:
                body = fx_door(body, min(1.0, t * 1.2))
            if 0.35 < t < 0.8:
                body = fx_shards(body, (t - 0.35) / 0.45)
            if t > 0.7:
                body = fx_glow(body, 0.3)
            out.append(body)
        return out

    if clip == "aerial_attack":
        srcs = pick(airk, [0, 3, 6, 9]) + pick(airh, [6, 8, 10]) + pick(kick, [4])
        return [pose(im, rot=-16, air=True, lift=28, stand=False) for im in stretch(srcs, n)]

    srcs = g("intro", "stand_block")
    return [pose(im) for im in stretch(srcs, n)]


def phases_for(n: int) -> list[str]:
    if n < 3:
        return ["startup"] * n
    a = max(1, round(n * 0.35))
    b = max(1, round(n * 0.25))
    c = n - a - b
    if c < 1:
        c = 1
        a = max(1, n - b - c)
    return ["startup"] * a + ["active"] * b + ["recovery"] * c


def apply_clip(clip: str, ims: list[Image.Image], ticks: list[int], loop: bool, desc: str, kind="clip") -> int:
    images = []
    for i, im in enumerate(ims):
        bio = io.BytesIO()
        harden(im).save(bio, format="PNG")
        images.append((f"{i:02d}.png", bio.getvalue()))
    entry = add_frames(FID, clip, images, kind=kind, mode="replace", commit=False)
    added = int(entry.get("_added") or 0)
    set_ticks(FID, clip, ticks[: len(ims)], kind=kind, commit=False)
    manifest = load_manifest(FID)
    bucket = "fx" if kind == "fx" else "clips"
    row = (manifest.get(bucket) or {}).get(clip) or {}
    row["loop"] = loop
    row["dirty"] = True
    row["desc"] = desc
    if kind == "clip" and clip not in LOOP and clip not in {"idle", "select", "walk_forward", "walk_backward", "run", "crouch", "jump", "dash", "charge"}:
        names = phases_for(len(ims))
        frames = row.get("frames") or []
        row["phases"] = [{"id": fr.get("id"), "phase": names[i]} for i, fr in enumerate(frames) if i < len(names)]
    manifest.setdefault(bucket, {})[clip] = row
    save_manifest(FID, manifest)
    push_clip(FID, clip, kind=kind, live=False)
    return added


def build_sigil(n=6) -> list[Image.Image]:
    out = []
    for i in range(n):
        t = i / max(n - 1, 1)
        im = layer()
        d = ImageDraw.Draw(im)
        x, y = OX + 70, 250
        s = 14 + 18 * t
        d.regular_polygon((x, y, s), 6, fill=VIOLET_SOFT, outline=VIOLET)
        d.regular_polygon((x, y, s * 0.5), 4, outline=GOLD)
        if i == n - 2:
            d.ellipse((x - s * 2, y - s * 2, x + s * 2, y + s * 2), outline=WHITE, width=3)
        out.append(harden(im))
    return out


def main():
    bank = Bank()
    if not bank("intro") and not bank("stand_block"):
        raise SystemExit("no ChatGPT source art on commodious_spells")
    print(f"sources  intro={len(bank('intro'))}  block={len(bank('stand_block'))}  chase={len(bank('chase'))}")
    for clip, (n, loop, tick, desc) in SPECS.items():
        ims = build(bank, clip, n)
        if not ims or not any(alpha(im).any() for im in ims):
            print(f"  FAIL  {clip}")
            continue
        added = apply_clip(clip, ims, [tick] * len(ims), loop, desc)
        print(f"  {clip:28} {added:3} cels")
    sig = build_sigil(6)
    added = apply_clip("rune_palm_sigil", sig, [3] * 6, False, "Floating violet rune burst", kind="fx")
    print(f"  {'rune_palm_sigil':28} {added:3} fx")
    print("done")


if __name__ == "__main__":
    main()
