"""ssc-style doctor: measure clip defects as numbers, then fail on thresholds.

`inspect()` is the source of truth for matte / size / static. clip_qa formats
the fails; combat and motion QA stay separate.
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image

import register

_GROUND = {
    "idle",
    "walk_forward",
    "walk_backward",
    "stand_block",
    "crouch",
    "stand_hit_light",
    "stand_hit_heavy",
    "knockdown",
}

# Living stand-in — do not treat breathe as a drawn idle.
STILL_OK = {"idle", "stand_block", "crouch_block"}


def _mean_rgb(im: Image.Image) -> tuple[float, float, float]:
    px = im.convert("RGBA").load()
    w, h = im.size
    rs = gs = bs = n = 0
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < register.THRESH:
                continue
            rs += r
            gs += g
            bs += b
            n += 1
    if not n:
        return (0.0, 0.0, 0.0)
    return (rs / n, gs / n, bs / n)


def _color_dist(a, b) -> float:
    return abs(a[0] - b[0]) + abs(a[1] - b[1]) + abs(a[2] - b[2])


def _laplacian_var(im: Image.Image) -> float:
    try:
        import numpy as np
    except ImportError:
        return 999.0
    a = np.asarray(im.convert("RGBA"))
    mask = a[:, :, 3] > register.THRESH
    if not mask.any():
        return 0.0
    gray = (0.299 * a[:, :, 0] + 0.587 * a[:, :, 1] + 0.114 * a[:, :, 2])[mask]
    if gray.size < 64:
        return 0.0
    step = max(1, gray.size // 2000)
    s = gray[::step]
    if s.size < 3:
        return 0.0
    lap = s[2:] - 2 * s[1:-1] + s[:-2]
    return float(lap.var())


def _label_components(mask):
    import numpy as np

    h, w = mask.shape
    lab = np.zeros((h, w), dtype=np.int32)
    count = 0
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or lab[y, x]:
                continue
            count += 1
            stack = [(y, x)]
            lab[y, x] = count
            while stack:
                cy, cx = stack.pop()
                for ny in (cy - 1, cy, cy + 1):
                    if ny < 0 or ny >= h:
                        continue
                    for nx in (cx - 1, cx, cx + 1):
                        if nx < 0 or nx >= w or lab[ny, nx] or not mask[ny, nx]:
                            continue
                        lab[ny, nx] = count
                        stack.append((ny, nx))
    return lab, count


def neighbor_bleed(im: Image.Image) -> bool:
    try:
        import numpy as np
    except ImportError:
        return False
    a = np.asarray(im.convert("RGBA"))[:, :, 3] > register.THRESH
    if not a.any():
        return False
    s = 4
    hh, ww = (a.shape[0] // s) * s, (a.shape[1] // s) * s
    if hh < 8 or ww < 8:
        return False
    small = a[:hh, :ww].reshape(hh // s, s, ww // s, s).any(axis=(1, 3))
    lab, count = _label_components(small)
    if count < 2:
        return False
    areas = np.bincount(lab.ravel(), minlength=count + 1)
    areas[0] = 0
    main = int(areas.argmax())
    if areas[main] < 40:
        return False
    h, w = small.shape
    margin = 2
    for k in range(1, count + 1):
        if k == main or areas[k] < max(12, 0.03 * areas[main]):
            continue
        ys, xs = np.nonzero(lab == k)
        on_edge = (
            xs.min() <= margin
            or xs.max() >= w - 1 - margin
            or ys.min() <= margin
            or ys.max() >= h - 1 - margin
        )
        if on_edge:
            return True
    return False


def frame_similarity(a: Image.Image, b: Image.Image) -> float:
    try:
        import numpy as np
    except ImportError:
        return 0.0 if register.png_hash(a) != register.png_hash(b) else 1.0
    aa = np.asarray(a.convert("RGBA").resize((64, 64), Image.Resampling.BILINEAR))[:, :, :3]
    bb = np.asarray(b.convert("RGBA").resize((64, 64), Image.Resampling.BILINEAR))[:, :, :3]
    ma = aa.max(axis=2) > 20
    if not ma.any():
        return 0.0
    diff = np.abs(aa.astype(np.int16) - bb.astype(np.int16))
    return float(1.0 - diff[ma].mean() / 255.0)


def corner_leak_frac(im: Image.Image, patch: int = 10) -> tuple[float, int]:
    """Return (opaque fraction of four corner patches, dirty-corner count)."""
    im = im.convert("RGBA")
    w, h = im.size
    if w < 32 or h < 32:
        return 0.0, 0
    px = im.load()
    spots = ((0, 0), (w - patch, 0), (0, h - patch), (w - patch, h - patch))
    opaque = 0
    dirty = 0
    area = patch * patch * 4
    for x0, y0 in spots:
        n = 0
        for y in range(y0, min(h, y0 + patch)):
            for x in range(x0, min(w, x0 + patch)):
                if px[x, y][3] >= register.THRESH:
                    n += 1
                    opaque += 1
        if n > patch * patch * 0.35:
            dirty += 1
    return opaque / float(area), dirty


def interior_holes(im: Image.Image) -> tuple[int, float]:
    """Transparent components that do not touch the canvas edge.

    Between-the-legs gaps are 1–2 holes. A leftover paper island inside the
    body is a big extra hole.
    """
    try:
        import numpy as np
    except ImportError:
        return 0, 0.0
    a = np.asarray(im.convert("RGBA"))[:, :, 3] < register.THRESH
    if not a.any() or not (~a).any():
        return 0, 0.0
    lab, count = _label_components(a)
    if count < 1:
        return 0, 0.0
    h, w = a.shape
    edge = set()
    edge.update(lab[0, :].tolist())
    edge.update(lab[-1, :].tolist())
    edge.update(lab[:, 0].tolist())
    edge.update(lab[:, -1].tolist())
    edge.discard(0)
    areas = np.bincount(lab.ravel(), minlength=count + 1)
    holes = 0
    hole_px = 0
    bbox = register.opaque_bbox(im)
    body = float((bbox[2] - bbox[0]) * (bbox[3] - bbox[1])) if bbox else float(w * h)
    for k in range(1, count + 1):
        if k in edge:
            continue
        if areas[k] < 8:
            continue
        holes += 1
        hole_px += int(areas[k])
    return holes, hole_px / max(body, 1.0)


def _std(vals: list[float]) -> float:
    if len(vals) < 2:
        return 0.0
    mean = sum(vals) / len(vals)
    return (sum((v - mean) ** 2 for v in vals) / len(vals)) ** 0.5


def inspect(
    frames: list[Image.Image],
    identity: Image.Image | None = None,
    clip_key: str = "",
    stand_in: str = "",
) -> dict:
    """Measure one clip. `fails` is empty when the numbers are in range."""
    frames = [f.convert("RGBA") for f in frames if f is not None]
    report = {
        "clip": clip_key,
        "frames": len(frames),
        "stand_in": stand_in or "",
        "pass": False,
        "metrics": {},
        "fails": [],
        "cel_fails": [],
    }
    if not frames:
        report["fails"] = ["no frames"]
        return report

    ident = identity.convert("RGBA") if identity is not None else frames[0]
    ident_h = register.standing_height(ident) or 320
    ident_box = register.opaque_bbox(ident)
    ident_foot = register.foot_y(ident)
    ident_w = (ident_box[2] - ident_box[0]) if ident_box else 0
    ident_rgb = _mean_rgb(ident)

    heights: list[float] = []
    widths: list[float] = []
    feet: list[float] = []
    fills: list[float] = []
    softs: list[float] = []
    leaks: list[float] = []
    holes_n: list[int] = []
    hole_fracs: list[float] = []
    palettes: list[float] = []
    bleed = 0
    dirty_max = 0
    cel_fails: list[str] = []

    for i, frame in enumerate(frames):
        label = "cel %d" % (i + 1)
        if neighbor_bleed(frame):
            bleed += 1
            cel_fails.append("%s: extra body fragment on the border (bad sheet cut / neighbour bleed)" % label)
        frac, dirty = corner_leak_frac(frame)
        leaks.append(frac)
        dirty_max = max(dirty_max, dirty)
        if dirty >= 2 or frac > 0.08:
            cel_fails.append("%s: grey haze or background not knocked out" % label)
        var = _laplacian_var(frame)
        softs.append(var)
        if var < 18.0:
            cel_fails.append("%s: image is too soft or mushy (AI smear)" % label)
        box = register.opaque_bbox(frame)
        if box:
            cov = (box[2] - box[0]) * (box[3] - box[1]) / float(register.CANVAS * register.CANVAS)
            fills.append(cov)
            if cov > 0.78:
                cel_fails.append("%s: figure fills too much of the frame" % label)
            widths.append(float(box[2] - box[0]))
        h = float(register.standing_height(frame) or 0)
        heights.append(h)
        fy = float(register.foot_y(frame))
        if fy >= 0:
            feet.append(fy)
        hn, hf = interior_holes(frame)
        holes_n.append(hn)
        hole_fracs.append(hf)
        palettes.append(_color_dist(_mean_rgb(frame), ident_rgb))
        if clip_key in _GROUND and clip_key not in ("crouch", "crouch_block") and h > 0:
            ratio = h / float(ident_h)
            if ratio < 0.78 or ratio > 1.15:
                cel_fails.append("%s: height drift vs identity (%.0f%%)" % (label, ratio * 100))
            if ident_foot >= 0 and fy >= 0 and abs(fy - ident_foot) > 24:
                cel_fails.append("%s: feet drifted off the identity floor line" % label)
            if ident_w > 8 and box:
                fw = box[2] - box[0]
                if fw < ident_w * 0.62 or fw > ident_w * 1.45:
                    cel_fails.append("%s: silhouette width drifted vs identity" % label)
        if palettes[-1] > 95.0:
            cel_fails.append("%s: palette drift vs identity" % label)

    hashes = [register.png_hash(f) for f in frames]
    duplicate_pairs = 0
    static_pairs = 0
    sims: list[float] = []
    for i in range(1, len(frames)):
        sim = frame_similarity(frames[i - 1], frames[i])
        sims.append(sim)
        if hashes[i] == hashes[i - 1]:
            duplicate_pairs += 1
            cel_fails.append("cel %d: exact copy of the previous cel" % (i + 1))
        elif sim > 0.985 and stand_in != "breathe":
            static_pairs += 1
            if clip_key not in STILL_OK:
                cel_fails.append("cel %d: almost identical to the previous cel (static / not animating)" % (i + 1))

    opening_unique = len(set(hashes[:3]))
    if len(frames) >= 3 and opening_unique < min(3, len(frames[:3])) and stand_in != "breathe":
        cel_fails.append("opening cels repeat the same pose")
    if clip_key == "idle" and stand_in != "breathe" and sims and min(sims) > 0.985:
        cel_fails.append("idle is frozen — need a living loop, not one pose")

    height_mean = sum(heights) / len(heights) if heights else 0.0
    width_mean = sum(widths) / len(widths) if widths else 0.0
    foot_range = (max(feet) - min(feet)) if len(feet) >= 2 else 0.0
    metrics = {
        "height_mean": round(height_mean, 2),
        "height_std": round(_std(heights), 2),
        "height_vs_identity": round(height_mean / float(ident_h), 3) if ident_h else 0.0,
        "width_mean": round(width_mean, 2),
        "width_std": round(_std(widths), 2),
        "foot_y_range": round(foot_range, 2),
        "corner_leak_frac": round(max(leaks) if leaks else 0.0, 4),
        "dirty_corners_max": dirty_max,
        "interior_holes_max": max(holes_n) if holes_n else 0,
        "hole_frac_max": round(max(hole_fracs) if hole_fracs else 0.0, 4),
        "duplicate_pairs": duplicate_pairs,
        "static_pairs": static_pairs,
        "similarity_min": round(min(sims), 4) if sims else 1.0,
        "soft_min": round(min(softs), 2) if softs else 0.0,
        "fill_max": round(max(fills), 4) if fills else 0.0,
        "neighbor_bleed": bleed,
        "palette_drift_max": round(max(palettes), 2) if palettes else 0.0,
    }
    fails = list(cel_fails)
    if clip_key in _GROUND and clip_key not in ("crouch", "crouch_block"):
        if metrics["height_std"] > 28.0:
            fails.append("bbox height variance %.1fpx (identity lock)" % metrics["height_std"])
        if foot_range > 24.0:
            fails.append("foot line range %.0fpx" % foot_range)
    if metrics["hole_frac_max"] > 0.12 and metrics["interior_holes_max"] > 4:
        fails.append("interior holes look like leftover paper (%.0f%% of bbox)" % (metrics["hole_frac_max"] * 100))

    report["metrics"] = metrics
    report["fails"] = fails
    report["cel_fails"] = cel_fails
    report["pass"] = not fails
    return report


def write_report(path: Path, report: dict) -> None:
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(report, indent=2), encoding="utf-8")


def merge_job(job_dir: Path, clip_key: str, report: dict) -> Path:
    """Write per-clip + combined doctor.json under a forge job folder."""
    job_dir = Path(job_dir)
    clip_path = job_dir / "doctor" / ("%s.json" % clip_key)
    write_report(clip_path, report)
    combined = job_dir / "doctor.json"
    data = {"clips": {}}
    if combined.is_file():
        try:
            data = json.loads(combined.read_text(encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            data = {"clips": {}}
    clips = data.setdefault("clips", {})
    clips[clip_key] = report
    failed = [k for k, v in clips.items() if isinstance(v, dict) and not v.get("pass")]
    data["failed"] = failed
    data["pass"] = not failed
    write_report(combined, data)
    return combined
