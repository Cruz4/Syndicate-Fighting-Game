"""Smoothness / spacing checks — FighterZ feel is timing + stable feet, not mushy holds."""
from __future__ import annotations

import register

# Living loops are allowed to move a little. Attacks are not.
STILL_OK = {"idle", "stand_block", "crouch_block"}
# Mean alpha change on a 64px thumbnail. A copied cel sits under this.
COPY_DELTA = 0.04


def pose_delta(a, b) -> float:
    """How much the silhouette changed. 0 is the same drawing."""
    from PIL import Image, ImageChops, ImageStat

    aa = a.convert("RGBA").resize((64, 64), Image.Resampling.BOX).getchannel("A")
    bb = b.convert("RGBA").resize((64, 64), Image.Resampling.BOX).getchannel("A")
    stat = ImageStat.Stat(ImageChops.difference(aa, bb))
    return float(stat.mean[0]) / 255.0


_GROUND = {
    "idle",
    "walk_forward",
    "walk_backward",
    "stand_block",
    "crouch",
    "crouch_block",
    "stand_hit_light",
    "stand_hit_heavy",
    "knockdown",
    "run",
    "charge",
}


def _foot_y(im) -> float | None:
    box = register.opaque_bbox(im)
    if not box:
        return None
    return float(box[3])


def _centroid_shift(a, b) -> float:
    ba, bb = register.opaque_bbox(a), register.opaque_bbox(b)
    if not ba or not bb:
        return 0.0
    ax = (ba[0] + ba[2]) / 2.0
    bx = (bb[0] + bb[2]) / 2.0
    ay = (ba[1] + ba[3]) / 2.0
    by = (bb[1] + bb[3]) / 2.0
    return ((bx - ax) ** 2 + (by - ay) ** 2) ** 0.5


def review_motion(clip_key: str, frames: list, doc: dict | None = None) -> tuple[str, str]:
    if not frames or len(frames) < 2:
        return "pass", "motion n/a"
    issues: list[str] = []

    shifts = [_centroid_shift(frames[i - 1], frames[i]) for i in range(1, len(frames))]
    if shifts:
        avg = sum(shifts) / len(shifts)
        mx = max(shifts)
        if mx > 55.0 and avg < 8.0:
            issues.append("motion stutters (one big pose jump then almost-static cels)")
        if avg < 2.5 and len(frames) >= 6 and clip_key not in ("idle", "stand_block", "crouch_block"):
            issues.append("motion is too static (cels barely move — not smooth animation)")

    if clip_key in _GROUND:
        feet = [_foot_y(im) for im in frames]
        feet = [f for f in feet if f is not None]
        if len(feet) >= 3:
            drift = max(feet) - min(feet)
            if drift > 22.0 and clip_key not in ("jump", "jump_forward", "jump_backward"):
                issues.append("feet drift on the floor line (%.0fpx) — fix spacing or warp" % drift)

    clip = (doc or {}).get("clips", {}).get(clip_key) or {}
    ticks = clip.get("ticks") or []
    if isinstance(ticks, list) and len(ticks) == len(frames):
        uniq = len(set(int(t) for t in ticks))
        if len(frames) >= 6 and uniq <= 2:
            issues.append("hold times are almost all the same — motion will read robotic")

    if issues:
        return "repair", "; ".join(issues[:4])
    return "pass", "motion spacing ok"
