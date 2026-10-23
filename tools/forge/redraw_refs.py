"""Build clean identity / crouch / air reference images for an existing roster fighter.

The roster refs in tools/ai_ground, ai_crouch and ai_air are magenta-keyed strips of several
poses. The redraw pass needs ONE clean transparent figure per reference, so the first figure of
each strip is cut out and keyed here.
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image

from paths import ROOT

REF_DIRS = {"identity": "ai_ground", "crouch": "ai_crouch", "air": "ai_air"}
WORK = ROOT / "tools" / "forge" / "redraw"


def _key_magenta(im: Image.Image) -> Image.Image:
    rgb = np.asarray(im.convert("RGB")).astype(np.int32)
    h, w, _ = rgb.shape
    corners = np.array([rgb[2, 2], rgb[2, w - 3], rgb[h - 3, 2], rgb[h - 3, w - 3]])
    bg = np.median(corners, axis=0)
    dist = np.sqrt(((rgb - bg) ** 2).sum(axis=2))
    alpha = np.clip((dist - 70.0) / 60.0, 0.0, 1.0)
    out = np.dstack([rgb.astype(np.uint8), (alpha * 255).astype(np.uint8)])
    return Image.fromarray(out, "RGBA")


def _first_figure(im: Image.Image) -> Image.Image:
    a = np.asarray(im)[:, :, 3] > 40
    cols = a.any(axis=0)
    xs = np.nonzero(cols)[0]
    if not len(xs):
        raise ValueError("no figure in reference")
    start = int(xs[0])
    end = start
    gap = 0
    for x in range(start, len(cols)):
        if cols[x]:
            end = x
            gap = 0
        else:
            gap += 1
            if gap > 18:
                break
    strip = im.crop((max(0, start - 4), 0, min(im.size[0], end + 5), im.size[1]))
    box = strip.getbbox()
    return strip.crop(box) if box else strip


def _from_game_clip(fid: str, clip: str, index: int = 0) -> Image.Image | None:
    path = ROOT / "game" / "assets" / "fighters" / fid / clip / ("%02d.png" % index)
    if not path.is_file():
        return None
    return Image.open(path).convert("RGBA")


def _save_ref(dest: Path, fig: Image.Image) -> None:
    side = int(max(fig.size[1] / 0.60, fig.size[0] / 0.9))
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.alpha_composite(fig, ((side - fig.size[0]) // 2, (side - fig.size[1]) // 2))
    canvas = canvas.resize((1024, 1024), Image.Resampling.LANCZOS)
    canvas.save(dest, format="PNG")


def build(fid: str, force: bool = False) -> dict[str, Path]:
    out_dir = WORK / fid / "refs"
    out_dir.mkdir(parents=True, exist_ok=True)
    made: dict[str, Path] = {}
    game_idle = _from_game_clip(fid, "idle", 0)
    game_crouch = _from_game_clip(fid, "crouch", 0)
    game_air = _from_game_clip(fid, "jump", 2)
    for name, folder in REF_DIRS.items():
        dest = out_dir / ("%s.png" % name)
        game_src = {"identity": game_idle, "crouch": game_crouch, "air": game_air}.get(name)
        if game_src is not None:
            if dest.is_file() and not force:
                made[name] = dest
                continue
            _save_ref(dest, game_src)
            made[name] = dest
            continue
        src = None
        for ext in (".jpg", ".png"):
            cand = ROOT / "tools" / folder / ("%s%s" % (fid, ext))
            if cand.is_file():
                src = cand
                break
        if src is None:
            continue
        if dest.is_file() and not force:
            made[name] = dest
            continue
        fig = _first_figure(_key_magenta(Image.open(src)))
        _save_ref(dest, fig)
        made[name] = dest
    return made


if __name__ == "__main__":
    import sys

    for fid in sys.argv[1:]:
        print(fid, {k: str(v) for k, v in build(fid, True).items()})
