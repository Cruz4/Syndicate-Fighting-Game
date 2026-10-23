"""Fast pixel checks for local SD clips — no API credits. Catches obvious slop before accept."""
from __future__ import annotations

from pathlib import Path

from PIL import Image

import doctor
import register

_ATTACK = {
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


def _attack_reach(frames: list[Image.Image]) -> str | None:
    if len(frames) < 4:
        return None
    fronts: list[float] = []
    for frame in frames:
        boxes = register.measure_boxes(frame)
        if not boxes or not boxes.get("front"):
            fronts.append(0.0)
            continue
        fr = boxes["front"]
        fronts.append(float(fr[2]))
    if not any(fronts):
        return None
    peak = max(fronts[len(frames) // 4 : (3 * len(frames)) // 4] or fronts)
    base = fronts[0]
    if peak < base + 18 and peak < max(fronts) * 0.92:
        return "attack never extends forward on any cel"
    if peak < base + 10:
        return "contact phase does not reach farther than the wind-up"
    return None


def review_clip(
    identity_path: Path,
    frames: list[Image.Image],
    clip_key: str,
    doc: dict | None = None,
    idle_boxes: dict | None = None,
    used_sigs: dict[str, str] | None = None,
) -> tuple[str, str]:
    """Return (pass|repair, detail)."""
    if not frames:
        return "repair", "no frames"
    if not identity_path.is_file():
        return "pass", "no identity to compare"
    ident = Image.open(identity_path).convert("RGBA")
    issues: list[str] = []
    stand_in = ""
    if doc:
        stand_in = str(((doc.get("clips") or {}).get(clip_key) or {}).get("stand_in") or "")
    report = doctor.inspect(frames, ident, clip_key, stand_in)
    review_clip.last_report = report
    issues.extend(report.get("fails") or [])

    if clip_key in _ATTACK:
        reach = _attack_reach(frames)
        if reach:
            issues.append(reach)

    try:
        import combat_qa

        cdec, cdetail = combat_qa.review_combat(doc, clip_key, frames, idle_boxes, used_sigs)
        if cdec == "repair":
            issues.append(cdetail)
    except Exception as exc:
        issues.append("combat check error: %s" % exc)

    try:
        import motion_qa

        mdec, mdetail = motion_qa.review_motion(clip_key, frames, doc)
        if mdec == "repair":
            issues.append(mdetail)
    except Exception as exc:
        issues.append("motion check error: %s" % exc)

    if issues:
        return "repair", "; ".join(issues[:8])
    return "pass", "local consistency checks passed"
