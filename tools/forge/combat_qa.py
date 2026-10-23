"""Gameplay-shaped checks on generated clips before accept.

Uses the same box layout as Sprite Studio / fighter_def (local space from foot origin).
Simulates a standing opponent at normal footsies range and asks whether the move would
connect on any active cel. Also enforces per-fighter clip uniqueness (first-three-cel sig).
"""
from __future__ import annotations

import hashlib
from typing import Any

from PIL import Image

import register
import redraw_specs as specs

# Footsies: attacker at origin, opponent centered at push_half(att) + push_half(opp).
ATTACKER_PX = 0.0
PY = 0.0
SCALE = 1.0
STRIKE_X2_FLOOR = 208.0  # fighter.gd rect_for() for strike-like kinds
ROSTER_BODY_REACH = 180.0
FORGE_BODY_REACH_CAP = 200.0

_STRIKE = {
    "light_quick",
    "light_b",
    "light_c",
    "elbow",
    "heavy_b",
    "heavy_normal",
    "crouch_light",
    "low_sweep",
    "crouch_heavy",
    "uppercut",
    "air_l",
    "air_m",
    "air_h",
    "air_k",
}

_LOW = {"low_sweep", "crouch_light"}

_PROJECTILE_KIND = {"projectile", "buff", "teleport", "parry"}


def cel_hash(im: Image.Image) -> str:
    s = im.resize((24, 24), Image.Resampling.BILINEAR)
    import numpy as np

    return hashlib.md5(np.asarray(s).tobytes()).hexdigest()[:12]


def clip_sig(frames: list[Image.Image]) -> str:
    take = frames[:3]
    return ":".join(cel_hash(im) for im in take) + ":%d" % len(frames)


def _rect_from_local(box: list[float], px: float, facing: int) -> tuple[float, float, float, float]:
    x1, y1, x2, y2 = float(box[0]), float(box[1]), float(box[2]), float(box[3])
    sc = max(SCALE, 0.85)
    x1, y1, x2, y2 = x1 * sc, y1 * sc, x2 * sc, y2 * sc
    if facing > 0:
        rx1, rx2 = px + x1, px + x2
    else:
        rx1, rx2 = px - x2, px - x1
    return rx1, PY + y1, rx2, PY + y2


def _intersects(a: tuple[float, float, float, float], b: tuple[float, float, float, float], shrink: float = 4.0) -> bool:
    ax1, ay1, ax2, ay2 = a
    bx1, by1, bx2, by2 = b
    ax1 += shrink
    ay1 += shrink
    ax2 -= shrink
    ay2 -= shrink
    return ax1 < bx2 and ax2 > bx1 and ay1 < by2 and ay2 > by1


def _push_half(idle_boxes: dict | None) -> float:
    half = 90.0 * SCALE
    row = idle_boxes or {}
    core = row.get("core")
    if core and len(core) >= 4:
        body = max(abs(float(core[0])), abs(float(core[2])))
        half = max(half, body * 1.5 * SCALE)
    bbox = row.get("bbox")
    if bbox and len(bbox) >= 4:
        stance = max(abs(float(bbox[0])), abs(float(bbox[2])))
        half = max(half, min(stance, 132.0) * 0.80 * SCALE)
    return half


def _opponent_px(idle_boxes: dict | None) -> float:
    return _push_half(idle_boxes) + _push_half(idle_boxes)


def _body_reach_floor(doc: dict | None, idle_boxes: dict | None, roster_floor: float) -> float:
    if doc and doc.get("forge"):
        half = 70.0
        body = (idle_boxes or {}).get("bbox")
        if body and len(body) >= 4:
            half = max(float(body[2]), 40.0)
        return min(roster_floor, half + (40.0 if roster_floor < 190.0 else 70.0))
    return roster_floor


def _dummy_hurt(idle_boxes: dict | None) -> tuple[float, float, float, float]:
    core = (idle_boxes or {}).get("core") or (idle_boxes or {}).get("bbox")
    if core and len(core) >= 4:
        x1, y1, x2, y2 = [float(v) for v in core[:4]]
        half = max(abs(x1), abs(x2), 50.0)
        top = max(y2 - 12.0, 70.0)
        bottom = max(y1, 0.0)
        local = [-half, bottom, half, top]
    else:
        local = [-58.0, 0.0, 58.0, 300.0]
    return _rect_from_local(local, _opponent_px(idle_boxes), -1)


def _hitbox_for_frames(
    boxes: list[dict | None],
    lo: int,
    hi: int,
    idle_boxes: dict | None,
    kind: str = "strike",
    doc: dict | None = None,
) -> tuple[float, float, float, float]:
    ax1, ay1, ax2, ay2 = 9999.0, 9999.0, -9999.0, -9999.0
    authored = False
    for c in range(lo, min(hi + 1, len(boxes))):
        row = boxes[c] or {}
        front = row.get("front")
        if not front or len(front) < 4:
            continue
        authored = True
        ax1 = min(ax1, float(front[0]))
        ay1 = min(ay1, float(front[1]))
        ax2 = max(ax2, float(front[2]))
        ay2 = max(ay2, float(front[3]))
    if authored and ax2 > ax1:
        if kind in ("strike", "rising", "grab", "dash", "divekick", ""):
            ax2 = max(ax2, STRIKE_X2_FLOOR)
        return _rect_from_local([ax1, ay1, ax2, ay2], ATTACKER_PX, 1)
    body = (idle_boxes or {}).get("bbox") or (idle_boxes or {}).get("core")
    reach = _body_reach_floor(doc, idle_boxes, ROSTER_BODY_REACH)
    if body and len(body) >= 4:
        reach = max(reach, max(float(body[2]), 40.0))
    y1, y2 = 16.0, 210.0
    for c in range(lo, min(hi + 1, len(boxes))):
        row = boxes[c] or {}
        for key in ("front", "bbox", "top"):
            b = row.get(key)
            if not b or len(b) < 4:
                continue
            reach = max(reach, float(b[2]))
            y1 = min(y1, max(float(b[1]), 0.0))
            y2 = max(y2, float(b[3]))
    x1 = 6.0 * SCALE
    if kind in ("divekick", "dash"):
        x1 = -24.0 * SCALE
    floor = _body_reach_floor(doc, idle_boxes, FORGE_BODY_REACH_CAP)
    x2 = max(reach + 18.0, floor) * SCALE
    if kind in ("strike", "rising", "grab", "dash", "divekick", ""):
        x2 = max(x2, STRIKE_X2_FLOOR)
    y2 = max(y2, 170.0)
    return _rect_from_local([x1, y1, x2, y2], ATTACKER_PX, 1)


def _active_cel_range(doc: dict, clip_key: str, n: int, su: int, ac: int, total: int) -> tuple[int, int]:
    for nrm in (doc.get("normals") or {}).values():
        if nrm.get("clip") == clip_key and nrm.get("cels"):
            c = nrm["cels"]
            if isinstance(c, (list, tuple)) and len(c) >= 2:
                return int(c[0]), int(c[1])
    for spec in doc.get("specials") or []:
        if spec.get("clip") == clip_key and spec.get("cels"):
            c = spec["cels"]
            if isinstance(c, (list, tuple)) and len(c) >= 2:
                return int(c[0]), int(c[1])
    win = specs.windows(n, (su, ac, total))
    if win:
        return win[0], win[1]
    return su, min(n - 1, su + max(ac - 1, 0))


def _move_timing(doc: dict, clip_key: str) -> tuple[int, int, int, str] | None:
    timing = specs.timing_for(doc, clip_key)
    if not timing:
        return None
    su, ac, total = timing
    for s in doc.get("specials") or []:
        if s.get("clip") == clip_key:
            kind = str(s.get("kind") or "strike")
            return su, ac, total, kind
    return su, ac, total, "strike"


def _motion_energy(frames: list[Image.Image]) -> float:
    if len(frames) < 2:
        return 0.0
    peaks: list[float] = []
    for im in frames:
        m = register.measure_boxes(im)
        if m and m.get("front"):
            peaks.append(float(m["front"][2]))
        elif m and m.get("bbox"):
            peaks.append(float(m["bbox"][2]))
        else:
            peaks.append(0.0)
    return max(peaks) - min(peaks) if peaks else 0.0


def review_combat(
    doc: dict | None,
    clip_key: str,
    frames: list[Image.Image],
    idle_boxes: dict | None = None,
    used_sigs: dict[str, str] | None = None,
) -> tuple[str, str]:
    """Return (pass|repair, detail)."""
    if not frames:
        return "repair", "no frames"
    issues: list[str] = []

    sig = clip_sig(frames)
    if used_sigs:
        other = used_sigs.get(sig)
        if other and other != clip_key:
            issues.append("clip duplicates the opening poses of %s (not a unique move)" % other)

    energy = _motion_energy(frames)
    if clip_key in _STRIKE and energy < 12.0:
        issues.append("move barely moves (static poses / no readable action arc)")

    if len(frames) >= 4:
        mids = [cel_hash(frames[i]) for i in range(1, len(frames) - 1)]
        if len(set(mids)) < max(2, len(mids) // 2):
            issues.append("middle cels repeat the same pose (not a real animation)")

    if not doc or clip_key not in _STRIKE:
        if issues:
            return "repair", "; ".join(issues[:4])
        return "pass", "combat checks n/a for this clip"

    timing = _move_timing(doc, clip_key)
    if not timing:
        if issues:
            return "repair", "; ".join(issues[:4])
        return "pass", "no move timing on doc"
    su, ac, total, kind = timing
    if kind in _PROJECTILE_KIND or ac <= 0:
        if issues:
            return "repair", "; ".join(issues[:4])
        return "pass", "non-contact move"

    clip_meta = (doc.get("clips") or {}).get(clip_key) or {}
    authored = clip_meta.get("boxes") or []
    if isinstance(authored, list) and len(authored) == len(frames):
        boxes = [b if isinstance(b, dict) else None for b in authored]
    else:
        boxes = [register.measure_boxes(im) for im in frames]
    lo, hi = _active_cel_range(doc, clip_key, len(frames), su, ac, total)
    hurt = _dummy_hurt(idle_boxes)
    attack = _hitbox_for_frames(boxes, lo, hi, idle_boxes, kind, doc=doc)
    opp_x = _opponent_px(idle_boxes)
    if not _intersects(attack, hurt):
        issues.append(
            "active frames do not reach a standing opponent at normal range (no connect / whiff)"
        )
    elif doc and doc.get("forge"):
        ax2 = attack[2]
        need = opp_x - 70.0
        if ax2 < need and clip_key not in _LOW:
            issues.append("hitbox is too short for a strike at footsies range")

    if clip_key in _LOW:
        if attack[1] > hurt[1] + 120.0:
            issues.append("low attack active box reads too high (not a leg-level hit)")

    if issues:
        return "repair", "; ".join(issues[:5])
    return "pass", "connects at active frames; motion reads unique"


def idle_boxes_from_frames(frames: list[Image.Image]) -> dict | None:
    if not frames:
        return None
    return register.measure_boxes(frames[0])
