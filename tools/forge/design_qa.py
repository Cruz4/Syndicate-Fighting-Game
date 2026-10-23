"""Reject identity previews that look like pose sheets, crowds, or sloppy cutouts."""
from __future__ import annotations

from collections import deque

from PIL import Image

import register

_MIN_BLOB_FRAC = 0.018
_MAX_BLOBS = 1
_MAX_WIDTH_FRAC = 0.88
_MIN_WIDTH_FRAC = 0.08


def _blobs(im: Image.Image) -> list[int]:
    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    seen = bytearray(w * h)
    sizes: list[int] = []
    for y0 in range(h):
        for x0 in range(w):
            i0 = y0 * w + x0
            if seen[i0] or px[x0, y0][3] < register.THRESH:
                continue
            q = deque([(x0, y0)])
            seen[i0] = 1
            n = 0
            while q:
                x, y = q.popleft()
                n += 1
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if nx < 0 or ny < 0 or nx >= w or ny >= h:
                        continue
                    j = ny * w + nx
                    if seen[j] or px[nx, ny][3] < register.THRESH:
                        continue
                    seen[j] = 1
                    q.append((nx, ny))
            sizes.append(n)
    return sizes


def _twin_peaks(im: Image.Image) -> bool:
    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    cols = []
    for x in range(w):
        n = 0
        for y in range(h):
            if px[x, y][3] >= register.THRESH:
                n += 1
        cols.append(n)
    if not cols:
        return False
    peak = max(cols)
    if peak < h * 0.08:
        return False
    thresh = peak * 0.35
    runs = []
    in_run = False
    start = 0
    for x, v in enumerate(cols):
        if v >= thresh and not in_run:
            in_run = True
            start = x
        elif v < thresh and in_run:
            in_run = False
            runs.append((start, x))
    if in_run:
        runs.append((start, w))
    if len(runs) < 2:
        return False
    runs.sort(key=lambda r: r[1] - r[0], reverse=True)
    a0, a1 = runs[0]
    b0, b1 = runs[1]
    gap = max(0, min(a1, b1) - max(a0, b0))
    if gap > w * 0.04:
        return True
    between = max(a0, b0)
    end = min(a1, b1)
    if end <= between:
        return True
    valley = min(cols[between:end]) if end > between else peak
    return valley < peak * 0.2 and (a1 - a0) > w * 0.18 and (b1 - b0) > w * 0.18


def check_identity(im: Image.Image) -> str:
    """Return an error string, or '' if acceptable."""
    im = im.convert("RGBA")
    w, h = im.size
    area = float(w * h)
    box = register.opaque_bbox(im)
    if not box:
        return "no figure detected"
    bw = box[2] - box[0]
    bh = box[3] - box[1]
    if bw < w * _MIN_WIDTH_FRAC:
        return "figure is too small in the frame"
    if bw > w * _MAX_WIDTH_FRAC and _twin_peaks(im):
        return "layout looks like multiple poses side by side"
    if bh < h * 0.22:
        return "figure is too short — likely a broken or cropped sheet"
    if register.thin_stick(im):
        return "the drawing collapsed to a stick figure"
    sizes = sorted(_blobs(im), reverse=True)
    big = [s for s in sizes if s >= area * _MIN_BLOB_FRAC]
    if len(big) > 3:
        return "more than one separate body or floating pose debris"
    if len(big) == 1 and len([s for s in sizes if s >= area * 0.006]) >= 4:
        return "floating fragments between limbs — need a clean single silhouette"
    if _twin_peaks(im) and bw > w * 0.62:
        return "two poses detected in one image"
    leak = _corner_leak(im)
    if leak:
        return leak
    return ""


def _corner_leak(im: Image.Image) -> str:
    """Opaque corners after knock = studio paper / chroma still in the file."""
    im = im.convert("RGBA")
    w, h = im.size
    if w < 32 or h < 32:
        return ""
    px = im.load()
    hits = 0
    for x, y in ((3, 3), (w - 4, 3), (3, h - 4), (w - 4, h - 4)):
        if px[x, y][3] >= register.THRESH:
            hits += 1
    if hits >= 2:
        return "corners are not transparent — background leak"
    patch = 10
    spots = ((0, 0), (w - patch, 0), (0, h - patch), (w - patch, h - patch))
    dirty = 0
    for x0, y0 in spots:
        n = 0
        for y in range(y0, min(h, y0 + patch)):
            for x in range(x0, min(w, x0 + patch)):
                if px[x, y][3] >= register.THRESH:
                    n += 1
        if n > patch * patch * 0.35:
            dirty += 1
    if dirty >= 2:
        return "corner patches still hold studio fill"
    return ""


def keep_largest(im: Image.Image) -> Image.Image:
    """Keep the biggest opaque blob so a sheet still yields one identity pose."""
    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    seen = bytearray(w * h)
    blobs: list[tuple[int, list[tuple[int, int]]]] = []
    for y0 in range(h):
        for x0 in range(w):
            i0 = y0 * w + x0
            if seen[i0] or px[x0, y0][3] < register.THRESH:
                continue
            q = deque([(x0, y0)])
            seen[i0] = 1
            cells: list[tuple[int, int]] = []
            while q:
                x, y = q.popleft()
                cells.append((x, y))
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if nx < 0 or ny < 0 or nx >= w or ny >= h:
                        continue
                    j = ny * w + nx
                    if seen[j] or px[nx, ny][3] < register.THRESH:
                        continue
                    seen[j] = 1
                    q.append((nx, ny))
            blobs.append((len(cells), cells))
    if not blobs:
        return im
    blobs.sort(key=lambda b: b[0], reverse=True)
    keep = set(blobs[0][1])
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()
    for x, y in keep:
        opx[x, y] = px[x, y]
    box = register.opaque_bbox(out)
    if not box:
        return im
    pad = 8
    crop = (
        max(0, box[0] - pad),
        max(0, box[1] - pad),
        min(w, box[2] + pad),
        min(h, box[3] + pad),
    )
    return out.crop(crop)
