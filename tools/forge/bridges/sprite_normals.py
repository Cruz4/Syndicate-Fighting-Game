"""Sprite Fusion normal maps (Hugo-Dz/spritefusion-sprite-normals).

Uses the official CLI when `spritefusion-sprite-normals` is on PATH.
Otherwise runs a Python port of their relief generator: silhouette EDT +
Oklab shading, same default strengths, OpenGL encoding.
"""
from __future__ import annotations

import argparse
import math
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
VENDOR = HERE.parents[1] / "vendor" / "spritefusion-sprite-normals"

ALPHA_THRESHOLD = 0.03
SHAPE_RADIUS = 4.0
SHAPE_STRENGTH = 1.15
SHAPE_SOFTNESS = 1.15
DETAIL_STRENGTH = 6.0
DETAIL_SCALE = 0.6
NORMAL_STRENGTH = 1.5

_LINEAR = np.array(
    [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in (i / 255.0 for i in range(256))],
    dtype=np.float32,
)


def official_bin() -> str | None:
    found = shutil.which("spritefusion-sprite-normals")
    if found:
        return found
    for name in ("spritefusion-sprite-normals.exe", "spritefusion-sprite-normals"):
        cand = VENDOR / "target" / "release" / name
        if cand.is_file():
            return str(cand)
    return None


def _oklab_light(rgb: np.ndarray) -> np.ndarray:
    lin = _LINEAR[rgb]
    r, g, b = lin[..., 0], lin[..., 1], lin[..., 2]
    l = (0.41222146 * r + 0.53633255 * g + 0.051445995 * b) ** (1.0 / 3.0)
    m = (0.2119035 * r + 0.6806995 * g + 0.10739696 * b) ** (1.0 / 3.0)
    s = (0.08830246 * r + 0.28171885 * g + 0.6299787 * b) ** (1.0 / 3.0)
    return 0.21045426 * l + 0.7936178 * m - 0.004072047 * s


def _kernel(sigma: float) -> np.ndarray:
    if sigma < 0.05:
        return np.array([1.0], dtype=np.float32)
    radius = int(math.ceil(sigma * 3.0))
    xs = np.arange(-radius, radius + 1, dtype=np.float32)
    kern = np.exp(-0.5 * (xs / sigma) ** 2)
    return kern / kern.sum()


def _convolve_sep(arr: np.ndarray, sigma: float) -> np.ndarray:
    kern = _kernel(sigma)
    if kern.size == 1:
        return arr.copy()
    horiz = np.apply_along_axis(lambda r: np.convolve(r, kern, mode="same"), 1, arr)
    return np.apply_along_axis(lambda c: np.convolve(c, kern, mode="same"), 0, horiz)


def _masked_gaussian(values: np.ndarray, alpha: np.ndarray, sigma: float) -> np.ndarray:
    num = _convolve_sep(values * alpha, sigma)
    den = _convolve_sep(alpha, sigma)
    return num / np.maximum(den, 1e-8)


def _squared_line(source: np.ndarray, dest: np.ndarray) -> None:
    n = source.size
    sites: list[int] = []
    starts: list[float] = []
    for q in range(n):
        height = float(source[q])
        if not math.isfinite(height):
            continue
        intersection = float("-inf")
        while sites:
            p = sites[-1]
            intersection = (height + q * q - float(source[p]) - p * p) / (2.0 * (q - p))
            if intersection > starts[-1]:
                break
            sites.pop()
            starts.pop()
        if not sites:
            intersection = float("-inf")
        sites.append(q)
        starts.append(intersection)
    if not sites:
        dest[:] = np.inf
        return
    active = 0
    for q in range(n):
        while active + 1 < len(starts) and starts[active + 1] < q:
            active += 1
        delta = q - sites[active]
        dest[q] = delta * delta + float(source[sites[active]])


def _edt(mask: np.ndarray) -> np.ndarray:
    h, w = mask.shape
    result = np.zeros((h, w), dtype=np.float32)
    src = np.zeros(max(w, h), dtype=np.float32)
    dest = np.zeros(max(w, h), dtype=np.float32)
    for y in range(h):
        src[:w] = np.where(mask[y], np.inf, 0.0)
        _squared_line(src[:w], dest[:w])
        result[y] = dest[:w]
    for x in range(w):
        src[:h] = result[:, x]
        _squared_line(src[:h], dest[:h])
        result[:, x] = np.sqrt(dest[:h])
    return result


def _sobel(field: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    up = np.roll(field, 1, axis=0)
    down = np.roll(field, -1, axis=0)
    left = np.roll(field, 1, axis=1)
    right = np.roll(field, -1, axis=1)
    up_l = np.roll(up, 1, axis=1)
    up_r = np.roll(up, -1, axis=1)
    down_l = np.roll(down, 1, axis=1)
    down_r = np.roll(down, -1, axis=1)
    dx = (up_r + 2.0 * right + down_r - up_l - 2.0 * left - down_l) * 0.125
    dy = (down_l + 2.0 * down + down_r - up_l - 2.0 * up - up_r) * 0.125
    return dx, dy


def generate_normal(im: Image.Image, *, strength: float = NORMAL_STRENGTH,
                    detail: float = DETAIL_STRENGTH, detail_scale: float = DETAIL_SCALE,
                    shape: float = SHAPE_STRENGTH, directx: bool = False) -> Image.Image:
    src = np.asarray(im.convert("RGBA"), dtype=np.uint8)
    h, w = src.shape[:2]
    alpha = src[..., 3].astype(np.float32) / 255.0
    opaque = alpha > ALPHA_THRESHOLD
    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[..., 0] = 128
    out[..., 1] = 128
    out[..., 2] = 255
    out[..., 3] = src[..., 3]
    if not opaque.any():
        return Image.fromarray(out, "RGBA")
    ys, xs = np.where(opaque)
    pad = int(math.ceil(3.0 * max(SHAPE_SOFTNESS, detail_scale * 2.0))) + 3
    y0, y1 = max(0, int(ys.min()) - 1), min(h, int(ys.max()) + 2)
    x0, x1 = max(0, int(xs.min()) - 1), min(w, int(xs.max()) + 2)
    crop_rgb = src[y0:y1, x0:x1, :3]
    crop_a = alpha[y0:y1, x0:x1]
    ch, cw = crop_a.shape
    tw, th = cw + 2 * pad, ch + 2 * pad
    opacity = np.zeros((th, tw), dtype=np.float32)
    light = np.zeros((th, tw), dtype=np.float32)
    mask = np.zeros((th, tw), dtype=bool)
    opacity[pad:pad + ch, pad:pad + cw] = crop_a
    mask[pad:pad + ch, pad:pad + cw] = crop_a > ALPHA_THRESHOLD
    light_crop = _oklab_light(crop_rgb)
    light[pad:pad + ch, pad:pad + cw] = light_crop
    vals = light[mask]
    mid = 0.5 * (float(vals.min()) + float(vals.max()))
    light[mask] -= mid
    shape_f = _edt(mask)
    inset = np.maximum(shape_f - 0.5, 0.0)
    shape_f = shape * SHAPE_RADIUS * np.log1p(inset / SHAPE_RADIUS)
    combined = _convolve_sep(shape_f, SHAPE_SOFTNESS)
    fine = _masked_gaussian(light, opacity, detail_scale)
    broad = _masked_gaussian(light, opacity, detail_scale * 2.0)
    combined = combined + detail * (0.7 * fine + 0.3 * broad)
    dx, dy = _sobel(combined)
    nx = -dx * strength
    ny = -dy * strength if directx else dy * strength
    length = np.sqrt(nx * nx + ny * ny + 1.0)
    enc = np.stack((nx / length, ny / length, 1.0 / length), axis=-1)
    rgb = np.clip(np.rint((enc * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
    core = rgb[pad:pad + ch, pad:pad + cw]
    region = out[y0:y1, x0:x1]
    on = crop_a > ALPHA_THRESHOLD
    region[on, :3] = core[on]
    return Image.fromarray(out, "RGBA")


def write_normal(src: Path, dest: Path, **kwargs) -> Path:
    dest.parent.mkdir(parents=True, exist_ok=True)
    exe = official_bin()
    if exe:
        cmd = [exe, str(src), "-o", str(dest),
               "--normal-strength", str(kwargs.get("strength", NORMAL_STRENGTH)),
               "--detail-strength", str(kwargs.get("detail", DETAIL_STRENGTH)),
               "--detail-scale", str(kwargs.get("detail_scale", DETAIL_SCALE)),
               "--shape-strength", str(kwargs.get("shape", SHAPE_STRENGTH)),
               "--force"]
        if kwargs.get("directx"):
            cmd.extend(["--normal-format", "directx"])
        subprocess.check_call(cmd)
        return dest
    im = Image.open(src)
    generate_normal(im, **kwargs).save(dest)
    return dest


def sibling_normal_path(color: Path) -> Path:
    return color.with_name(color.stem + "_n" + color.suffix)


def main() -> int:
    p = argparse.ArgumentParser(description="Generate a Sprite Fusion-style normal map.")
    p.add_argument("input", type=Path)
    p.add_argument("-o", "--output", type=Path)
    p.add_argument("--normal-strength", type=float, default=NORMAL_STRENGTH)
    p.add_argument("--detail-strength", type=float, default=DETAIL_STRENGTH)
    p.add_argument("--detail-scale", type=float, default=DETAIL_SCALE)
    p.add_argument("--shape-strength", type=float, default=SHAPE_STRENGTH)
    p.add_argument("--directx", action="store_true")
    args = p.parse_args()
    dest = args.output or sibling_normal_path(args.input)
    write_normal(args.input, dest, strength=args.normal_strength, detail=args.detail_strength,
                 detail_scale=args.detail_scale, shape=args.shape_strength, directx=args.directx)
    print(dest)
    return 0


if __name__ == "__main__":
    sys.exit(main())
