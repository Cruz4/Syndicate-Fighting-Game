"""Stick-figure pose sheets from director clip plans — guides img2img (FighterZ-style spacing).

The model sees the pose overlay composited on the identity reference so limbs land
where the plan says, not where SDXL guesses.
"""
from __future__ import annotations

import re
from typing import Any

from PIL import Image, ImageDraw

# Cyan guide lines on transparent; composited onto reference in local_sd_server.
_POSE_RGBA = (0, 255, 220, 220)
_JOINT_RGBA = (255, 255, 255, 200)


def _phase(i: int, n: int, row: dict) -> str:
    beat = str(row.get("visual_beat") or "").lower()
    for word in ("startup", "wind", "anticip"):
        if word in beat:
            return "startup"
    for word in ("active", "contact", "hit", "extend", "impact"):
        if word in beat:
            return "active"
    for word in ("recover", "retract", "return"):
        if word in beat:
            return "recovery"
    if n <= 1:
        return "active"
    t = i / max(1, n - 1)
    if t < 0.34:
        return "startup"
    if t < 0.66:
        return "active"
    return "recovery"


def _extend_arm(row: dict, which: str) -> float:
    text = str(row.get(which) or "").lower()
    if any(w in text for w in ("extend", "punch", "kick", "reach", "strike", "snap", "lash")):
        return 1.0
    if any(w in text for w in ("retract", "chamber", "guard", "tuck")):
        return 0.2
    return 0.55


def _skeleton(i: int, n: int, row: dict, air: bool) -> dict[str, tuple[float, float]]:
    """Normalized coords in cell space (0..1), facing +X."""
    ph = _phase(i, n, row)
    reach = 0.35 + 0.42 * _extend_arm(row, "near_arm")
    if ph == "startup":
        reach *= 0.55
    elif ph == "active":
        reach = min(0.92, reach + 0.15)
    else:
        reach *= 0.45
    foot_y = 0.88 if not air else 0.62
    hip = (0.42, foot_y - 0.38)
    shoulder = (hip[0] + 0.02, hip[1] - 0.22)
    head = (shoulder[0] + 0.04, shoulder[1] - 0.14)
    knee_b = (hip[0] - 0.06, foot_y - 0.18)
    foot_b = (hip[0] - 0.08, foot_y)
    knee_f = (hip[0] + 0.10, foot_y - 0.16)
    foot_f = (hip[0] + 0.14, foot_y)
    hand = (shoulder[0] + reach, shoulder[1] - 0.04 + (0.06 if ph == "active" else 0))
    elbow = (shoulder[0] + reach * 0.55, shoulder[1] + 0.02)
    far_hand = (shoulder[0] + 0.12, shoulder[1] + 0.08)
    return {
        "head": head,
        "shoulder": shoulder,
        "hip": hip,
        "hand": hand,
        "elbow": elbow,
        "far_hand": far_hand,
        "knee_f": knee_f,
        "foot_f": foot_f,
        "knee_b": knee_b,
        "foot_b": foot_b,
    }


def _draw_stick(draw: ImageDraw.ImageDraw, sk: dict[str, tuple[float, float]], w: int, h: int) -> None:
    def pt(k: str) -> tuple[int, int]:
        x, y = sk[k]
        return (int(x * w), int(y * h))

    lines = [
        ("head", "shoulder"),
        ("shoulder", "hip"),
        ("shoulder", "elbow"),
        ("elbow", "hand"),
        ("shoulder", "far_hand"),
        ("hip", "knee_f"),
        ("knee_f", "foot_f"),
        ("hip", "knee_b"),
        ("knee_b", "foot_b"),
    ]
    for a, b in lines:
        draw.line([pt(a), pt(b)], fill=_POSE_RGBA, width=max(3, w // 64))
    for k in sk:
        x, y = pt(k)
        r = max(3, w // 80)
        draw.ellipse([x - r, y - r, x + r, y + r], fill=_JOINT_RGBA)


def render_cel_pose(i: int, n: int, row: dict, size: tuple[int, int], air: bool = False) -> Image.Image:
    w, h = size
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    _draw_stick(d, _skeleton(i, n, row or {}, air), w, h)
    return im


def sheet_from_plan(
    plan: dict,
    count: int,
    cols: int,
    rows: int,
    width: int,
    height: int,
    air: bool = False,
) -> Image.Image:
    frames = list(plan.get("frames") or [])
    while len(frames) < count:
        frames.append(frames[-1] if frames else {})
    cw, ch = width // cols, height // rows
    sheet = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    for i in range(count):
        col, row_i = i % cols, i // cols
        cel = render_cel_pose(i, count, frames[i] if i < len(frames) else {}, (cw, ch), air=air)
        sheet.alpha_composite(cel, (col * cw, row_i * ch))
    return sheet


def plan_pose_hint(plan: dict, count: int) -> str:
    """Short prompt suffix summarizing the arc."""
    frames = plan.get("frames") or []
    bits = []
    for i in range(min(count, len(frames))):
        row = frames[i]
        beat = re.sub(r"\s+", " ", str(row.get("visual_beat") or _phase(i, count, row)))[:40]
        bits.append("cel%d:%s" % (i + 1, beat))
    return "Follow the cyan stick pose guide exactly. " + "; ".join(bits[:8])
