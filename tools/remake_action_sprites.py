"""Remake Commodious / Byte specials that do not match their ACTION text.

Uses each fighter's own authored poses. FX is drawn as hair, afterimages,
runes, consoles — not 1px sticks or empty glitch frames.
"""
from __future__ import annotations

import io
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.path.insert(0, os.path.join(ROOT, "tools", "sprite_studio"))

from generate_commodious_missing import (  # noqa: E402
    ALPHA_T, CANVAS, GOLD, LOC, OX, OY, SILVER, VIOLET, VIOLET_SOFT, WHITE,
    affine, alpha, bbox, bezier, colorize, draw_lines, faceless, ground,
    harden, layer, overlay, pose, rows, scalp, stretch, translate,
)
from generate_move_cels import DATA, GAME, LOCKED_HEIGHT, measure, write_clip  # noqa: E402

CYAN = (40, 210, 230, 220)
YELLOW = (240, 210, 60, 230)
NAVY = (20, 40, 80, 220)


def load_clip(fid, name):
    d = os.path.join(GAME, "assets", "fighters", fid, name)
    if not os.path.isdir(d):
        return []
    out = []
    for fn in sorted(os.listdir(d)):
        if not fn.endswith(".png"):
            continue
        p = os.path.join(d, fn)
        if os.path.getsize(p) < 800:
            continue
        im = Image.open(p).convert("RGBA")
        if np.asarray(im)[:, :, 3].sum() < 8000:
            continue
        out.append(im)
    return out


def first(*lists):
    for src in lists:
        if src:
            return src
    return []


def ghost(im, dx, dy=0, tint=(170, 140, 230), amt=0.4, fade=0.38):
    g = colorize(im, tint, amt)
    arr = np.array(g)
    arr[:, :, 3] = (arr[:, :, 3] * fade).astype(np.uint8)
    return translate(Image.fromarray(arr, "RGBA"), dx, dy)


def loc_whip(im, t):
    """Hair whip from the scalp. Wind-up back, then fully extended right."""
    fx = layer()
    d = ImageDraw.Draw(fx)
    sx, sy = scalp(im)
    sy = sy + 10
    if t < 0.25:
        side = -1
        reach = 70 + 50 * (t / 0.25)
        base_ang = 200
    else:
        side = 1
        u = min(1.0, (t - 0.25) / 0.55)
        reach = 90 + 170 * u
        base_ang = -8
    n = 7
    for i in range(n):
        spread = (i - 3) * 9
        ang = math.radians(base_ang + spread)
        ex = sx + reach * math.cos(ang)
        ey = sy + 28 + reach * 0.18 * math.sin(ang) + i * 7
        mid = (sx + (ex - sx) * 0.4, sy - 36 - i * 4)
        pts = bezier((sx, sy), mid, (ex, ey), 22)
        w = 15 - i
        draw_lines(d, pts, LOC, w)
        draw_lines(d, [(x, y - 2) for x, y in pts], (90, 55, 160, 180), max(2, w // 3))
        if side > 0 and t > 0.55:
            d.ellipse((ex - 6, ey - 6, ex + 6, ey + 6), fill=GOLD)
            d.ellipse((ex - 3, ey - 3, ex + 3, ey + 3), fill=VIOLET)
    return overlay(im, fx)


def rune_at(im, t, x=None, y=None, scale=1.0):
    fx = layer()
    d = ImageDraw.Draw(fx)
    b = bbox(im) or (200, 140, 340, 430)
    if x is None:
        x = b[2] + 18 + 36 * t
    if y is None:
        y = b[1] + 0.38 * (b[3] - b[1])
    s = (18 + 22 * t) * scale
    d.regular_polygon((x, y, s), 6, fill=VIOLET_SOFT, outline=VIOLET)
    d.regular_polygon((x, y, s * 0.55), 4, outline=GOLD)
    if t > 0.7:
        d.ellipse((x - s * 1.5, y - s * 1.5, x + s * 1.5, y + s * 1.5), outline=WHITE, width=2)
    return overlay(im, fx)


def disc_face(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    x, y = OX + 8, 198
    r = 22 + 20 * t
    d.ellipse((x - r, y - r, x + r, y + r), outline=SILVER, width=4)
    d.ellipse((x - r * 0.6, y - r * 0.6, x + r * 0.6, y + r * 0.6), outline=VIOLET, width=3)
    return overlay(im, fx)


def doorway(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    w = 74
    h = 240 * (0.45 + 0.55 * t)
    x = 348
    y = OY - h
    d.rounded_rectangle((x, y, x + w, OY - 4), radius=12, fill=(190, 200, 230, 70), outline=VIOLET, width=4)
    d.rounded_rectangle((x + 10, y + 16, x + w - 10, OY - 18), radius=8, outline=SILVER, width=2)
    sil = colorize(im, (90, 50, 160), 0.85)
    sw, sh = 36, max(40, int(h * 0.62))
    sil = sil.resize((sw, sh), Image.NEAREST)
    arr = np.array(sil)
    arr[:, :, 3] = (arr[:, :, 3] * 0.35).astype(np.uint8)
    sil = Image.fromarray(arr, "RGBA")
    fx.alpha_composite(sil, (x + (w - sw) // 2, int(y + 28)))
    if t > 0.72:
        for i in range(8):
            ang = i * math.tau / 8
            rx = x + w / 2 + 50 * math.cos(ang)
            ry = y + h * 0.4 + 40 * math.sin(ang)
            d.polygon([(rx, ry - 8), (rx + 7, ry), (rx, ry + 4)], fill=VIOLET if i % 2 else SILVER)
    return overlay(im, fx)


def helix_locs(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    sx, sy = scalp(im)
    for i in range(8):
        a = t * math.tau * 1.4 + i * 0.8
        x = sx + 22 * math.cos(a)
        y = sy + 8 + i * 18
        d.ellipse((x - 5, y - 5, x + 5, y + 5), fill=LOC)
        d.ellipse((x - 2, y - 2, x + 2, y + 2), fill=VIOLET)
    return overlay(im, fx)


def constellation(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    sx, sy = scalp(im)
    rad = 70 + 90 * t
    n = 8
    for i in range(n):
        a = t * 0.8 + i * math.tau / n
        ex = sx + rad * math.cos(a)
        ey = sy + 20 + rad * 0.62 * math.sin(a)
        pts = bezier((sx, sy + 8), (sx + (ex - sx) * 0.5, sy - 20), (ex, ey), 16)
        draw_lines(d, pts, LOC, 10)
        draw_lines(d, pts, VIOLET, 3)
        d.regular_polygon((ex, ey, 8), 4, fill=GOLD if i % 2 else VIOLET)
    return overlay(im, fx)


def glow(im, amount=0.45):
    a = np.asarray(im)[:, :, 3]
    if not a.any():
        return im
    mask = Image.fromarray(a, "L").filter(ImageFilter.GaussianBlur(10))
    g = Image.new("RGBA", im.size, (0, 0, 0, 0))
    tint = Image.new("RGBA", im.size, VIOLET_SOFT)
    g.paste(tint, (0, 0), mask.point(lambda v: int(v * amount)))
    return overlay(g, im)


def pixel_trail(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    b = bbox(im) or (200, 140, 340, 430)
    x0, y0 = b[0] - 10, (b[1] + b[3]) / 2
    for i in range(10):
        u = i / 9
        x = x0 - 18 - u * 90 * t
        y = y0 + math.sin(u * 4 + t * 3) * 16
        s = 5 + int(4 * (1 - u))
        col = CYAN if i % 2 == 0 else YELLOW
        d.rectangle((x, y, x + s * 2, y + s), fill=col)
    return overlay(im, fx)


def handheld(im, t, throw=False):
    fx = layer()
    d = ImageDraw.Draw(fx)
    b = bbox(im) or (200, 140, 340, 430)
    x = b[2] - 8 + (90 * t if throw else 0)
    y = b[1] + 0.32 * (b[3] - b[1]) - (30 * t if throw else 0)
    d.rounded_rectangle((x, y, x + 34, y + 22), radius=4, fill=(30, 36, 48, 240), outline=YELLOW, width=2)
    d.rectangle((x + 6, y + 5, x + 28, y + 14), fill=(80, 200, 210, 220))
    return overlay(im, fx)


def drone(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    x, y = 360 + 20 * math.sin(t * 6), 150 + 10 * math.cos(t * 5)
    d.ellipse((x - 16, y - 10, x + 16, y + 10), fill=NAVY, outline=CYAN, width=2)
    d.rectangle((x - 22, y - 3, x - 16, y + 3), fill=YELLOW)
    d.rectangle((x + 16, y - 3, x + 22, y + 3), fill=YELLOW)
    if t > 0.55:
        d.ellipse((x - 28, y + 16, x + 28, y + 40), outline=YELLOW, width=2)
    return overlay(im, fx)


def monitor(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    w = 70 + 20 * t
    h = 56 + 16 * t
    x, y = 340, 210 - 20 * t
    d.rounded_rectangle((x, y, x + w, y + h), radius=4, fill=(24, 28, 36, 235), outline=CYAN, width=3)
    d.rectangle((x + 8, y + 8, x + w - 8, y + h - 16), fill=(40, 90, 110, 200))
    d.rectangle((x + w / 2 - 6, y + h, x + w / 2 + 6, y + h + 18), fill=(40, 40, 50, 230))
    d.ellipse((x + 10, y + h + 16, x + w - 10, y + h + 26), fill=NAVY)
    if t > 0.65:
        for i in range(7):
            ang = i * math.tau / 7
            rx = x + w / 2 + 40 * math.cos(ang)
            ry = y + h / 2 + 28 * math.sin(ang)
            d.rectangle((rx, ry, rx + 8, ry + 8), fill=CYAN if i % 2 else YELLOW)
    return overlay(im, fx)


def grid_marks(im, t):
    fx = layer()
    d = ImageDraw.Draw(fx)
    for i in range(6):
        x = 220 + i * 22
        d.line((x, OY - 4, x + 10, OY - 4), fill=CYAN, width=2)
        d.line((x, OY - 4, x, OY - 14 * t), fill=(40, 210, 230, 120), width=1)
    return overlay(im, fx)


def apply(fid, name, imgs, loop, desc):
    from catalog import load_manifest, save_manifest
    from engine import add_frames, set_ticks

    rec = write_clip(fid, name, imgs, loop)
    idle = load_clip(fid, "idle") or imgs
    a = np.asarray(idle[0])[:, :, 3] > ALPHA_T
    ys = np.nonzero(a.any(axis=1))[0]
    tex_top = float(OY - int(ys.min())) if len(ys) else 280.0
    scale = max(0.55, min(2.15, LOCKED_HEIGHT / max(tex_top, 8)))
    rec["boxes"] = [measure(im, scale, LOCKED_HEIGHT) for im in imgs]
    rec["desc"] = desc
    rec["loop"] = loop
    jp = os.path.join(DATA, fid + ".json")
    with open(jp, "r", encoding="utf-8") as f:
        data = json.load(f)
    data.setdefault("clips", {})[name] = rec
    with open(jp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1)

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
        row["loop"] = loop
        row["dirty"] = True
        row["desc"] = desc
        manifest.setdefault("clips", {})[name] = row
        save_manifest(fid, manifest)
    except Exception as exc:
        print(f"    studio skip {fid}/{name}: {exc}")
    return len(imgs)


def remake_commodious():
    fid = "commodious_spells"
    idle = first(load_clip(fid, "idle"), load_clip(fid, "intro"))
    guard = first(load_clip(fid, "stand_block"), idle)
    chase = first(load_clip(fid, "chase"), idle)
    palm = first(load_clip(fid, "heavy_normal"), idle)
    jab = first(load_clip(fid, "light_quick"), idle)
    upper = first(load_clip(fid, "uppercut"), load_clip(fid, "jump"))
    dash = first(load_clip(fid, "dash"), chase)
    throw = first(load_clip(fid, "throw"), palm)
    air = first(load_clip(fid, "air_h"), load_clip(fid, "jump"))
    jobs = []

    # Dread Lash — loc whip, hair stays on the scalp
    n = 20
    src = stretch(first(palm, jab, chase, idle), n)
    out = []
    for i, im in enumerate(src):
        t = i / (n - 1)
        body = pose(im, rot=-8 if t < 0.3 else 10, tx=8 if t > 0.3 else -6)
        out.append(loc_whip(body, t))
    jobs.append(("dread_lash", out, False, "Mid-range loc whip. Hair stays on the scalp."))

    # Mirror Step — reflective slide, afterimage body, no stick
    src = stretch(first(dash, chase, idle), n)
    out = []
    for i, im in enumerate(src):
        t = i / (n - 1)
        body = pose(im, tx=18 * t, rot=6)
        g = ghost(body, -36 - 20 * t, tint=(180, 170, 230), fade=0.42)
        out.append(overlay(g, body) if 0.15 < t < 0.8 else body)
    jobs.append(("mirror_step", out, False, "Side-switch reflective slide. Afterimage of the body."))

    # Rune Palm — palm strike + floating rune
    src = stretch(first(palm, jab, idle), n)
    out = []
    for i, im in enumerate(src):
        t = i / (n - 1)
        body = pose(im, rot=-4, tx=10 * t)
        if t > 0.25:
            body = rune_at(body, min(1.0, (t - 0.25) / 0.6))
        out.append(body)
    jobs.append(("rune_palm", out, False, "Delayed sigil palm. Rune prints ahead of the hand."))

    # Crossfade Lift — rising palm, loc helix
    src = stretch(first(upper, air, idle), n)
    out = []
    for i, im in enumerate(src):
        t = i / (n - 1)
        air_on = t > 0.2
        body = pose(im, rot=-8, ty=-8, air=air_on, lift=20 + 50 * t if air_on else 0, stand=not air_on)
        body = helix_locs(body, t)
        out.append(body)
    jobs.append(("crossfade_lift", out, False, "Rising anti-air. Locs spiral, palm lifts."))

    # Double Take — one body + faded double, then shards, reform
    src = stretch(first(idle, guard, dash), n)
    out = []
    for i, im in enumerate(src):
        t = i / (n - 1)
        body = pose(im, tx=8)
        if t < 0.35:
            g = ghost(body, 48, tint=(150, 120, 220), fade=0.5)
            body = overlay(body, g)
        elif t < 0.62:
            body = colorize(body, (110, 70, 180), 0.55)
            shards = layer()
            d = ImageDraw.Draw(shards)
            b = bbox(body) or (200, 140, 340, 430)
            cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
            for k in range(12):
                ang = k * math.tau / 12 + t * 3
                r = 40 + 70 * ((t - 0.35) / 0.27)
                x = cx + r * math.cos(ang)
                y = cy + r * 0.7 * math.sin(ang)
                d.polygon([(x, y - 7), (x + 6, y), (x, y + 3)], fill=VIOLET if k % 2 else SILVER)
            body = overlay(body, shards)
        else:
            body = pose(im, tx=16)
        out.append(body)
    jobs.append(("double_take", out, False, "Mirrored silhouette, shards, one real body reforms."))

    # Identity Guard — hands frame face, rune disc
    src = stretch(first(guard, idle), n)
    out = []
    for i, im in enumerate(src):
        t = i / (n - 1)
        body = pose(im, rot=-3)
        if 0.15 < t < 0.85:
            body = disc_face(body, min(1.0, (t - 0.15) / 0.4))
        out.append(body)
    jobs.append(("identity_guard", out, False, "Identity-read parry. Disc at the face, no opponent."))

    # Borrowed Face activation / reversion
    src = stretch(first(idle, throw, guard), 24)
    out = []
    for i, im in enumerate(src):
        t = i / 23
        body = pose(im)
        if t < 0.35:
            body = glow(body, 0.25 + 0.4 * t)
        else:
            body = faceless(body, min(1.0, (t - 0.2) / 0.7))
        out.append(body)
    jobs.append(("borrowed_face_activation", out, False, "Pendant, violet aura, blank faceless silhouette."))

    src = stretch(first(idle, guard), 20)
    out = []
    for i, im in enumerate(src):
        t = i / 19
        body = faceless(pose(im), 1.0 - t)
        if t > 0.55:
            body = pose(im)
        out.append(body)
    jobs.append(("borrowed_face_reversion", out, False, "Silhouette peels, Commodious returns, guard."))

    # Dread Constellation
    src = stretch(first(air, palm, idle), 24)
    out = []
    for i, im in enumerate(src):
        t = i / 23
        body = pose(im, air=t > 0.2, lift=18 + 20 * t if t > 0.2 else 0, stand=t < 0.2)
        body = constellation(body, t)
        out.append(body)
    jobs.append(("dread_constellation", out, False, "Loc constellation. Hair attached. One body."))

    # House of Many Faces
    src = stretch(first(palm, throw, idle), 24)
    out = []
    for i, im in enumerate(src):
        t = i / 23
        body = pose(im, tx=6)
        body = doorway(body, t)
        if t > 0.8:
            body = glow(body, 0.35)
        out.append(body)
    jobs.append(("house_of_many_faces", out, False, "Mirrored doorway, faint silhouettes, final palm."))

    # Surge — glow, not confetti
    src = stretch(first(idle, guard), 16)
    out = [glow(pose(im, sy=1.0 + 0.04 * math.sin(i / 15 * math.pi)), 0.25 + 0.35 * (i / 15)) for i, im in enumerate(src)]
    jobs.append(("surge", out, False, "Comeback flash. Glow and power-up, no confetti."))

    for name, imgs, loop, desc in jobs:
        added = apply(fid, name, imgs, loop, desc)
        print(f"  {fid:22} {name:28} {added}")


def remake_byte():
    fid = "byte_brawler"
    idle = first(load_clip(fid, "idle"))
    kick = first(load_clip(fid, "heavy_b"), idle)
    jump = first(load_clip(fid, "jump"), idle)
    dash = first(load_clip(fid, "dash"), load_clip(fid, "web_dash"), idle)
    sweep = first(load_clip(fid, "low_sweep"), idle)
    upper = first(load_clip(fid, "retro_uppercut"), load_clip(fid, "uppercut"), idle)
    point = first(load_clip(fid, "the_trendsetter"), load_clip(fid, "viral_upload"), idle)
    jobs = []

    n = 20
    src = stretch(first(kick, jump, idle), n)
    out = []
    for i, im in enumerate(src):
        t = i / (n - 1)
        body = pose(im, rot=8, air=0.2 < t < 0.75, lift=24 + 20 * t if 0.2 < t < 0.75 else 0, stand=t < 0.2)
        if 0.25 < t < 0.8:
            body = pixel_trail(body, t)
        out.append(body)
    jobs.append(("byte_kick", out, False, "Hop kick with an 8-bit pixel ribbon."))

    src = stretch(first(dash, idle), n)
    out = []
    for i, im in enumerate(src):
        t = i / (n - 1)
        body = pose(im, tx=22 * t)
        if 0.2 < t < 0.75:
            g = ghost(body, -40, tint=(40, 210, 230), amt=0.35, fade=0.45)
            body = overlay(g, body)
        out.append(body)
    jobs.append(("data_stream", out, False, "Cyan glitch step. Body stays in every cel."))

    src = stretch(first(point, idle), 24)
    out = []
    for i, im in enumerate(src):
        t = i / 23
        body = pose(im, tx=6)
        body = handheld(body, min(1.0, max(0, t - 0.2) / 0.7), throw=t > 0.35)
        out.append(body)
    jobs.append(("viral_upload", out, False, "Throws a retro handheld. No victim."))

    src = stretch(first(point, idle), 24)
    out = []
    for i, im in enumerate(src):
        t = i / 23
        body = pose(im)
        body = drone(body, t)
        out.append(body)
    jobs.append(("the_trendsetter", out, False, "Pixel drone and flash. No victim."))

    src = stretch(first(idle, point), 24)
    out = []
    for i, im in enumerate(src):
        t = i / 23
        body = pose(im)
        body = monitor(body, t)
        out.append(body)
    jobs.append(("global_sync", out, False, "Collapsing 90s monitor. No opponent in the art."))

    src = stretch(first(sweep, idle), n)
    out = []
    for i, im in enumerate(src):
        t = i / (n - 1)
        body = pose(im, rot=4, sy=0.92)
        if t > 0.3:
            body = grid_marks(body, t)
        out.append(body)
    jobs.append(("grid_sweep", out, False, "Low crouch sweep with grid marks. No text."))

    for name, imgs, loop, desc in jobs:
        added = apply(fid, name, imgs, loop, desc)
        print(f"  {fid:22} {name:28} {added}")


def main():
    print("remake Commodious specials")
    remake_commodious()
    print("remake Byte Brawler specials")
    remake_byte()
    print("done")


if __name__ == "__main__":
    main()
