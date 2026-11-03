"""Smart default anchors for move FX overlays (<clip>_sig / <clip>_plate).

ORIGIN CONVENTION (game == Studio, keep these in sync)
------------------------------------------------------
fighter_view.gd draws the body cel with ``spr.offset = -(256, 430)`` and the
overlay with ``plate.offset = -origin`` on the SAME node, same scale and same
horizontal flip. So:

  * FX canvas pixel ``origin`` sits exactly on the fighter's feet, i.e. on body
    canvas pixel BODY_ORIGIN = fighter ``origin`` (default (256, 430)).
  * Any FX pixel (px, py) lands on body canvas pixel
        (px - origin.x + BODY_OX,  py - origin.y + BODY_OY)
    so to draw an FX cel over a body cel in Studio, translate it by
    (BODY_OX - origin.x, BODY_OY - origin.y).
  * Moving the FX visually by (+dx, +dy) on screen == origin -= (dx, dy).
    (Bigger origin.y => FX drawn HIGHER; bigger origin.x => FX drawn further BACK.)

Studio used to open an ``*_sig`` / ``*_plate`` clip on the plain fighter
canvas (ground line at y=430) without that translation, so an FX with origin
(16, 532) looked ~102 px LOWER and 240 px further back than the game draws it.
That is why a mouth height mark sat above the YAP cone in Studio while the
same cone rendered above the mouth in game. The Studio "FX on body" view
(web/app.js fxPin*) now applies the translation above.

Old pushes always wrote a fixed origin (25% / 83% of the FX canvas). FX art is
rarely drawn with its ground line at 83% of the canvas, so a cough puff drawn
low in its canvas landed at the knees and a sweep arc sank below the floor.

Smart anchors: the origin is solved so a chosen point of the FX art lands on a chosen
point of the body cel it plays over:

  mouth   breath / voice moves (cough, burp, yap, fire breath ...): first FX
          frame's back edge -> front of the face, ~1/6 down from the head.
  feet    sweeps / slides / low moves: FX bottom -> floor, near the lead foot.
  rise    uppercuts / pillars / eruptions and supers (plates): FX bottom -> floor.
  body    auras, guards, parries, warps: FX centre -> torso centre.
  strike  everything else: first FX frame -> the body's leading limb on the
          most extended cel (fist for punches, foot for kicks).

Per-fighter tuning: ``"fx_anchor": {"mouth": 0.45}`` in the fighter JSON sets
the mouth height as a fraction of the body's height from the top of the cel
(default 0.19 suits a normal head; ill Mask's mouth sits mid-mask, ~0.45).

Nothing overrides an origin someone set by hand: a row is only (re)solved when
it has no origin, the old fixed default, or ``origin_auto: true``. Set
``origin_locked: true`` on an fx row to freeze it.

CLI:  python fx_anchor.py [fighter_id ...] [--all] [--force] [--dry-run]
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
GAME = HERE.parent.parent / "game"
FIGHTERS = GAME / "data" / "fighters"
BODY_OX, BODY_OY = 256.0, 430.0  # fighter_view.gd spr.offset
ALPHA_T = 25

# Keep in sync with FighterDef.LOW_MOVES (game/scripts/sim/fighter_def.gd).
LOW_MOVES = {"web_dash", "platter_slide", "slide_deck", "low_stance", "club_sweep", "grid_sweep",
             "cleaver_sweep", "low_spikes", "gold_pins", "anchor_kick", "shadow_step", "cache_dash", "gator_crawl",
             "low_caliber", "guitar_sweep", "cane_sweep", "low_engine", "tip_tap", "grind_slide", "bass_sweep",
             "ankle_cracker", "heel_sweep", "bass_slide", "sort_sweep", "drip_trip", "sole_check", "wick_whip",
             "ream_sweep"}

# Keep in sync with FighterDef.AIR_ALWAYS: airborne moves never anchor to the floor.
AIR_ALWAYS = {"vamp_kick", "pin_dive", "mist_displace", "page_fault", "stage_dive", "bike_hop", "flip_trick",
              "party_hop", "paste_up_pounce"}

_MOUTH = ("cough", "burp", "belch", "breath", "breathe", "exhale", "yap", "yell", "shout", "scream", "roar",
          "howl", "holler", "bark", "spit", "vomit", "puke", "sneeze", "sing", "song", "chant", "choir", "voice",
          "mouth", "whistle", "kiss", "hiss", "gargle", "loogie", "yawn", "laugh", "cry", "sigh")
_FEET = ("sweep", "slide", "trip", "sole", "heel", "ankle", "stomp", "crawl", "low", "floor",
         "ground", "shin", "toe", "leg",
         # Ground travel: dust / scorch trails ride the floor under the feet.
         "step", "dash", "slip", "skid", "run", "rush")
_RISE = ("uppercut", "upper", "rise", "rising", "launch", "geyser", "pillar", "column", "erupt", "chimney",
         "fountain", "spire", "eruption")
_BODY = ("aura", "stance", "guard", "block", "parry", "counter", "buff", "warp", "teleport", "slip", "vanish",
         "shield", "focus", "install", "transform", "powerup", "charge", "fade",
         "phase", "blink", "mist", "cloak")


def _tokens(s: str) -> list[str]:
    return [t for t in re.split(r"[^a-z0-9]+", str(s or "").lower()) if t]


_SUFFIX = ("", "s", "es", "ed", "ing", "er", "ers", "y")


def _has(tokens: list[str], keys) -> bool:
    for t in tokens:
        for k in keys:
            if any(t == k + suf for suf in _SUFFIX):
                return True
            # Compounds such as "firebreath" / "warcry": only for longer keys.
            if len(k) >= 5 and t.endswith(k):
                return True
    return False


def classify(raw: dict, clip: str, plate: bool) -> str:
    """Pick the body part this move's FX comes from."""
    kind = _classify(raw, clip, plate)
    if clip in AIR_ALWAYS and kind in ("feet", "rise"):
        return "strike"
    return kind


def _classify(raw: dict, clip: str, plate: bool) -> str:
    c = (raw.get("clips") or {}).get(clip) or {}
    name_t = _tokens(clip)
    text = list(name_t) + _tokens(c.get("desc", ""))
    level = ""
    mkind = ""
    for s in raw.get("specials") or []:
        if isinstance(s, dict) and (s.get("clip") == clip or s.get("id") == clip):
            text += _tokens(s.get("name", "")) + _tokens(s.get("desc", ""))
            level = str(s.get("level", "") or "").lower()
            mkind = str(s.get("kind", "") or "").lower()
    # The clip name is the strongest signal, then the move's hit level, then the description.
    # Supers (plates) are usually floor-born columns even when named for a voice ("chimney choir").
    if plate and _has(name_t, _RISE):
        return "rise"
    if _has(name_t, _MOUTH):
        return "mouth"
    if clip in LOW_MOVES or _has(name_t, _FEET):
        return "feet"
    if _has(name_t, _RISE):
        return "rise"
    if _has(name_t, _BODY):
        return "body"
    if level == "low":
        return "feet"
    # Descriptions mention mouths a lot; only trust that for things that fly out.
    if mkind in ("", "projectile", "beam") and _has(text, _MOUTH):
        return "mouth"
    if _has(text, _FEET):
        return "feet"
    if _has(text, _RISE):
        return "rise"
    if plate:
        return "rise"
    return "strike"


def legacy_origin(w: int, h: int, plate: bool) -> list[int]:
    """The fixed origin every push used to write (still the game's fallback)."""
    if plate:
        return [int(w // 2), int(round(h * 880 / 1080))]
    return [int(round(w * 0.25)), int(round(h * 600 / 720))]


def _mask(im: Image.Image) -> np.ndarray:
    return np.asarray(im.convert("RGBA"))[:, :, 3] > ALPHA_T


def _bbox(m: np.ndarray):
    if m is None or not m.any():
        return None
    ys, xs = np.nonzero(m)
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def resolve_path(p: str) -> Path | None:
    p = str(p or "")
    if p.startswith("res://"):
        return GAME / p[len("res://"):]
    if p.startswith("user://"):
        try:
            from catalog import forge_root  # Studio runtime only
            root = forge_root()
        except Exception:
            root = None
        rest = p[len("user://"):]
        if root is not None and rest.startswith("forge/"):
            return Path(root) / rest[len("forge/"):]
        return None
    return Path(p) if p else None


def _load_masks(paths) -> list[np.ndarray]:
    out = []
    for p in paths:
        fp = resolve_path(p) if isinstance(p, str) else None
        try:
            if isinstance(p, Image.Image):
                out.append(_mask(p))
            elif fp is not None and fp.is_file():
                with Image.open(fp) as im:
                    out.append(_mask(im))
            else:
                out.append(None)
        except OSError:
            out.append(None)
    return out


def _band_max_x(m: np.ndarray, y0: float, y1: float):
    a, b = max(0, int(y0)), min(m.shape[0], int(y1) + 1)
    if b <= a:
        return None
    cols = np.nonzero(m[a:b].any(axis=0))[0]
    return int(cols.max()) if cols.size else None


MOUTH_FRAC = 0.19  # mouth height below the top of the body, as a fraction of body height


def anchor_tuning(raw: dict | None) -> dict:
    t = (raw or {}).get("fx_anchor") if isinstance(raw, dict) else None
    return t if isinstance(t, dict) else {}


def body_points(m: np.ndarray, mouth_frac: float | None = None) -> dict | None:
    bb = _bbox(m)
    if bb is None:
        return None
    x0, y0, x1, y1 = bb
    h = max(1, y1 - y0)
    cx = (x0 + x1) * 0.5
    mf = MOUTH_FRAC if mouth_frac is None else max(0.05, min(0.9, float(mouth_frac)))
    face = _band_max_x(m, y0 + (mf - 0.09) * h, y0 + (mf + 0.05) * h)
    mouth_x = (face if face is not None else x1) - 0.03 * h
    feet = _band_max_x(m, y1 - 0.12 * h, y1)
    foot_x = feet if feet is not None else x1
    # Leading limb: the most forward column of the body (fist, foot, weapon tip).
    reach = _band_max_x(m, y0 + 0.06 * h, y1)
    lead_x = reach if reach is not None else x1
    lo = max(0, lead_x - max(4, int(0.04 * (x1 - x0))))
    ys = np.nonzero(m[:, lo:lead_x + 1].any(axis=1))[0]
    lead_y = float(np.median(ys)) if ys.size else y0 + 0.4 * h
    return {
        "bbox": bb, "h": h, "cx": cx,
        "mouth": (mouth_x, y0 + mf * h),
        "feet": (cx + 0.6 * (foot_x - cx), float(y1)),
        "rise": (cx + 0.5 * (x1 - cx), float(y1)),
        "body": (cx, y0 + 0.5 * h),
        "strike": (lead_x - 0.02 * h, lead_y),
        "reach": lead_x,
    }


def solve_origin(fx_masks: list, body_masks: list, kind: str, plate: bool, canvas,
                 mouth_frac: float | None = None) -> tuple[list[int], dict] | None:
    w, h = int(canvas[0]), int(canvas[1])
    boxes = [_bbox(m) if m is not None else None for m in fx_masks]
    live = [(i, b) for i, b in enumerate(boxes) if b is not None]
    if not live:
        return None
    ux0 = min(b[0] for _, b in live)
    uy0 = min(b[1] for _, b in live)
    ux1 = max(b[2] for _, b in live)
    uy1 = max(b[3] for _, b in live)
    uh = max(1, uy1 - uy0)
    i0, f = live[0]
    fw = max(1, f[2] - f[0])
    fcx, fcy = (f[0] + f[2]) * 0.5, (f[1] + f[3]) * 0.5

    bodies = [(j, body_points(m, mouth_frac)) for j, m in enumerate(body_masks) if m is not None]
    bodies = [(j, b) for j, b in bodies if b is not None]
    if not bodies:
        return None
    nb, nf = len(body_masks), max(1, len(fx_masks))
    # Body cel on screen when the FX first appears (game: idx = cel * nf / nb).
    start_cel = min(nb - 1, int(i0 * nb / nf))
    by_idx = dict(bodies)
    if kind == "strike":
        cel, bp = max(bodies, key=lambda jb: jb[1]["reach"])
    elif kind == "mouth":
        # Pin to the body cel on screen when the FX is at its biggest (the yell /
        # cough peak), not the wind-up cel where the head may be ducked down.
        areas = [(int(m.sum()) if m is not None else -1) for m in fx_masks]
        peak = max(range(len(areas)), key=lambda i: areas[i])
        want = min(nb - 1, int(np.ceil(peak * nb / nf)))
        cel = want if want in by_idx else min(by_idx, key=lambda j: abs(j - want))
        bp = by_idx[cel]
    else:
        cel = start_cel if start_cel in by_idx else bodies[0][0]
        bp = by_idx[cel]

    if kind == "mouth":
        ex, ey = f[0] + 0.2 * fw, fcy
    elif kind in ("feet", "rise"):
        ex = (ux0 + ux1) * 0.5 if plate else fcx
        ey = uy1 - 0.04 * uh
    elif kind == "body":
        ex, ey = (ux0 + ux1) * 0.5, (uy0 + uy1) * 0.5
    else:
        ex, ey = f[0] + 0.3 * fw, fcy
    tx, ty = bp[kind]
    if plate and kind in ("feet", "rise"):
        tx = bp["cx"]
    ox = ex - (tx - BODY_OX)
    oy = ey - (ty - BODY_OY)
    if kind == "strike":
        # Strike art varies a lot (tips, trails, sparks). Fix the height fully but
        # only move halfway forward/back from the old pin so it never detaches.
        ox = 0.5 * ox + 0.5 * legacy_origin(w, h, plate)[0]
    # Never let the effect sink more than a few px under the feet the body draws.
    feet_below = max(0.0, bp["bbox"][3] - BODY_OY)
    # Mouth cones are centred on the mouth; a tall cone may dip a little under
    # the floor, which beats lifting the whole blast up to the forehead.
    sink = 6.0 + (0.15 * uh if kind == "mouth" else 0.0)
    oy = max(oy, uy1 - feet_below - sink)
    # Keep the pin within a canvas of the art so a bad mask cannot fling it away.
    ox = min(max(ox, -w), 2 * w)
    oy = min(max(oy, -h), 2 * h)
    meta = {"anchor": kind, "anchor_cel": int(cel)}
    return [int(round(ox)), int(round(oy))], meta


def is_hand_tuned(row: dict) -> bool:
    if not isinstance(row, dict):
        return False
    if row.get("origin_locked"):
        return True
    org = row.get("origin")
    if not (isinstance(org, list) and len(org) >= 2):
        return False
    if row.get("origin_auto"):
        return False
    cv = row.get("canvas") or [512, 512]
    plate = bool(row.get("plate")) or False
    leg = legacy_origin(int(cv[0]), int(cv[1]), plate)
    leg_other = legacy_origin(int(cv[0]), int(cv[1]), not plate)
    return [int(org[0]), int(org[1])] not in (leg, leg_other)


def smart_row_origin(raw: dict, key: str, row: dict, fx_frames=None, force: bool = False) -> dict | None:
    """Return {"origin", "origin_auto", "anchor", ...} for an fx row, or None to leave it."""
    if not (key.endswith("_sig") or key.endswith("_plate")):
        return None
    if not force and is_hand_tuned(row):
        return None
    if row.get("origin_locked"):
        return None
    plate = key.endswith("_plate")
    clip = key[: -len("_plate")] if plate else key[: -len("_sig")]
    body = (raw.get("clips") or {}).get(clip) or {}
    body_frames = body.get("frames") or []
    if not body_frames:
        return None
    fx_masks = _load_masks(fx_frames if fx_frames is not None else (row.get("frames") or []))
    sample = next((m for m in fx_masks if m is not None), None)
    if sample is None:
        return None
    canvas = row.get("canvas") or [int(sample.shape[1]), int(sample.shape[0])]
    kind = classify(raw, clip, plate)
    got = solve_origin(fx_masks, _load_masks(body_frames), kind, plate, canvas,
                       mouth_frac=anchor_tuning(raw).get("mouth"))
    if got is None:
        return None
    origin, meta = got
    return {"origin": origin, "origin_auto": True, **meta}


def apply_to_raw(raw: dict, force: bool = False, only=None) -> list[tuple]:
    changed = []
    for key, row in (raw.get("fx") or {}).items():
        if not isinstance(row, dict) or (only and key not in only):
            continue
        res = smart_row_origin(raw, key, row, force=force)
        if res is None:
            continue
        before = row.get("origin")
        row.update(res)
        changed.append((key, before, res["origin"], res["anchor"]))
    return changed


def main(argv: list[str]) -> int:
    force = "--force" in argv
    dry = "--dry-run" in argv
    ids = [a for a in argv if not a.startswith("--")]
    paths = sorted(FIGHTERS.glob("*.json")) if ("--all" in argv or not ids) else [FIGHTERS / f"{i}.json" for i in ids]
    for p in paths:
        if not p.is_file():
            print("missing", p)
            continue
        raw = json.loads(p.read_text(encoding="utf-8"))
        changed = apply_to_raw(raw, force=force)
        for key, before, after, kind in changed:
            print(f"{p.stem:20s} {key:32s} {kind:6s} {before} -> {after}")
        if changed and not dry:
            text = json.dumps(raw, indent=1, ensure_ascii=False) + "\n"
            p.write_text(text, encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
