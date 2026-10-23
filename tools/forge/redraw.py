"""Redraw an existing roster fighter's clips with the image API, from its own brief.

    python redraw.py gen      FIGHTER [--only a,b] [--workers 4] [--redo a,b]
    python redraw.py boards   FIGHTER [--only a,b]
    python redraw.py publish  FIGHTER [--only a,b]
    python redraw.py status   FIGHTER

gen      draws sheets (at most 8 cels per picture, with the previous picture as a continuity
         reference), cuts and registers them onto the 512 canvas, runs the file checks and a
         vision review, and keeps candidates under tools/forge/redraw/<fighter>/out/<clip>/.
boards   contact boards for looking at a clip.
publish  copies accepted candidates into the game, refits ticks / boxes, backs up first.

Combat numbers are never touched. Only pictures, per-clip tick spread and measured boxes change.
"""
from __future__ import annotations

import argparse
import base64
import concurrent.futures as cf
import hashlib
import io
import json
import shutil
import sys
import threading
import time
import traceback
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import catalog  # noqa: E402
import director  # noqa: E402
import image_client  # noqa: E402
import policy  # noqa: E402
import redraw_refs  # noqa: E402
import redraw_specs as specs  # noqa: E402
import register  # noqa: E402
from paths import ROOT, replace_file  # noqa: E402

WORK = ROOT / "tools" / "forge" / "redraw"
GAME_ASSETS = ROOT / "game" / "assets" / "fighters"
CANVAS = 512
ORIGIN = (256, 430)
STANDING = 320.0
CELL_H = 512
AIR_CENTER_Y = 265
LOCK = threading.Lock()


# --------------------------------------------------------------------------- state

def wdir(fid: str) -> Path:
    d = WORK / fid
    d.mkdir(parents=True, exist_ok=True)
    return d


def state_path(fid: str) -> Path:
    return wdir(fid) / "state.json"


def load_state(fid: str) -> dict:
    p = state_path(fid)
    if p.is_file():
        try:
            return json.loads(p.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            pass
    return {"clips": {}}


def save_state(fid: str, st: dict) -> None:
    with LOCK:
        tmp = state_path(fid).with_suffix(".tmp")
        tmp.write_text(json.dumps(st, indent=1), encoding="utf-8")
        replace_file(tmp, state_path(fid))


def log(fid: str, msg: str) -> None:
    line = "%s %s\n" % (time.strftime("%H:%M:%S"), msg)
    with LOCK:
        with (wdir(fid) / "log.txt").open("a", encoding="utf-8") as f:
            f.write(line)
    print(line.rstrip(), flush=True)


# --------------------------------------------------------------------------- planning

def split_counts(n: int) -> list[int]:
    out: list[int] = []
    while n > 8:
        take = 8 if (n - 8 >= 6 or n - 8 == 0) else 6
        out.append(take)
        n -= take
    if n > 0:
        out.append(n)
    return out


def grid_for(n: int) -> tuple[int, int]:
    return {8: (4, 2), 7: (4, 2), 6: (3, 2), 5: (3, 2), 4: (2, 2), 3: (3, 1), 2: (2, 1), 1: (1, 1)}[n]


def sheet_size(cols: int, rows: int) -> tuple[int, int]:
    return (1536, 1024) if cols >= 3 else (1024, 1024)


def cel_modes(key: str, n: int, mode: str) -> str:
    if key in specs.JUMP_MODES and len(specs.JUMP_MODES[key]) == n:
        return specs.JUMP_MODES[key]
    return {"ground": "g", "prone": "p", "air": "c"}[mode] * n


def plan_for(fid: str, doc: dict, brief: dict, key: str, n: int, action: str, cfg: dict) -> dict:
    cache = wdir(fid) / "plans"
    cache.mkdir(exist_ok=True)
    path = cache / ("%s.json" % key)
    if path.is_file():
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            if len(data.get("frames") or []) == n:
                return data
        except json.JSONDecodeError:
            pass
    timing = specs.timing_for(doc, key)
    win = specs.windows(n, timing)
    extra = []
    if win:
        extra.append(
            "Cels 1-%d are startup (no contact). Cels %d-%d are the ACTIVE contact poses, attack fully "
            "extended. Cels %d-%d are recovery back to a guarded stance." % (win[0], win[0] + 1, win[1] + 1, win[1] + 2, n)
        )
    if key in specs.LOOPING:
        extra.append("This is a loop: the last cel must flow into the first without repeating it.")
    if key in ("light_hit_reaction", "heavy_hit_reaction"):
        extra.append("The victim is hit from the front (from the right). Body reacts, then recovers to guard.")
    user = (
        "Plan clip %s for %s, exactly %d cels, numbered 1..%d. Every cel is a NEW solid drawn pose. "
        "Facing RIGHT. Feet planted unless the action says otherwise. Action: %s\n%s\n"
        "Identity: %s\nWrite what the body does in each cel; near arm / far arm are the arms nearer / farther "
        "from the camera. Costume and hair follow the motion." % (
            key, doc.get("name", ""), n, n, action, " ".join(extra), brief.get("lock", "").replace("\n", " ")
        )
    )
    plan = None
    for attempt in range(3):
        try:
            plan = director.complete(cfg, director.director_text(), user, director.plan_schema(n), "clip_plan")
            if plan and len(plan.get("frames") or []) == n:
                break
            plan = None
        except Exception as exc:  # noqa: BLE001
            log(fid, "plan %s try %d: %s" % (key, attempt + 1, exc))
            time.sleep(2 + attempt * 3)
    if not plan:
        plan = director.fallback_plan(key, n, action)
    path.write_text(json.dumps(plan, indent=1), encoding="utf-8")
    return plan


# --------------------------------------------------------------------------- image call

def call_image(cfg: dict, prompt: str, refs: list[Path], size: tuple[int, int], fid: str, tag: str) -> bytes:
    """Draw a sheet or cel — uses config.local.json (http) or OpenAI cloud."""
    last: Exception | None = None
    local = str(cfg.get("preset") or "") == "http"
    for attempt in range(5):
        if policy.gens_stopped():
            raise RuntimeError("Image drawing was cancelled.")
        try:
            return image_client.draw(cfg, prompt, refs, size=size, purpose="clip")
        except Exception as exc:  # noqa: BLE001
            last = exc
            if local and attempt >= 4:
                raise
            wait = 8 * (attempt + 1)
            log(fid, "%s image retry %d in %ds: %s" % (tag, attempt + 1, wait, str(exc)[:120]))
            time.sleep(wait)
    raise RuntimeError("image call failed: %s" % last)


# --------------------------------------------------------------------------- prompts

def chunk_prompt(doc: dict, brief: dict, key: str, action: str, plan: dict, off: int, n: int, total: int,
                 cols: int, rows: int, mode: str, size: tuple[int, int], has_prev: bool, repair: str) -> str:
    cw, ch = size[0] // cols, size[1] // rows
    name = str(doc.get("name", "")).upper()
    lines = [
        "Production 2D fighting-game sprite cels for %s. Reference image 1 is the exact character: keep the same "
        "face, build, hair, costume, palette and art style (crisp cel-shaded game art with dark outlines)." % name,
        brief.get("lock", ""),
        "Draw exactly %d poses in a grid of %d columns by %d rows, %d x %d pixels per cell. Order: left to right, "
        "then the next row. ONE full-body pose per cell. No borders, no numbers, no labels, no text." % (n, cols, rows, cw, ch),
        "Every pose faces RIGHT. Same character, same body size in all cells: the neutral standing figure is "
        "about 62%% of the cell height (about %d px). No pose may touch or cross a cell edge; keep margins." % int(ch * 0.62),
        "Transparent background. No floor, shadow, scenery, HUD, opponent, extra people or ghost duplicates. "
        "Exactly two arms and two legs. Hair and costume stay attached. Every cel is a new solid drawn pose, never "
        "a blur, crossfade or copy.",
    ]
    if mode == "air":
        lines.append(
            "The character is AIRBORNE in every cell: body roughly centered in the cell, no ground line, feet never "
            "resting on a floor."
        )
    elif mode == "prone":
        lines.append("The character ends lying on the floor; the floor line is the lower part of the cell.")
    else:
        lines.append(
            "Grounded unless the beat says otherwise: the body column stays at the horizontal centre of its cell "
            "and the planted feet stand on a ground line at 86%% of the cell height. Arms, legs and effects reach "
            "out sideways from that fixed body position; do not slide the whole figure across the cell."
        )
    if key in ("crouch", "crouch_light", "crouch_heavy", "crouch_block"):
        lines.append(
            "CROUCH RULE: the character stays in a deep crouch in EVERY cell, like the crouch reference image: "
            "knees deeply bent, hips low, torso forward, the top of the head no higher than about 50%% of the "
            "cell height (about %d px) in every pose. The character never stands up straight. Only the arms "
            "strike and retract." % int(ch * 0.50)
        )
    if has_prev:
        lines.append(
            "The last reference image is the previous sheet of this same move. Continue the same motion and keep "
            "the same size, but draw NEW poses."
        )
    lines.append("MOVE: %s (%s)" % (key.replace("_", " "), "loop" if key in specs.LOOPING else "one shot"))
    lines.append("ACTION: %s" % action)
    lines.append("This sheet is cels %d to %d of %d in this move:" % (off + 1, off + n, total))
    for i in range(n):
        fr = plan["frames"][off + i]
        lines.append(
            "Cell %d = cel %d (%s): torso and head: %s; near arm: %s; far arm: %s; near leg: %s; far leg: %s; %s." % (
                i + 1, off + i + 1, fr.get("visual_beat", ""), fr.get("torso_and_head", ""), fr.get("near_arm", ""),
                fr.get("far_arm", ""), fr.get("near_leg", ""), fr.get("far_leg", ""),
                fr.get("material_follow_through", ""),
            )
        )
    if repair:
        lines.append("FIX THESE DEFECTS FROM THE LAST ATTEMPT, keep everything else: %s" % repair)
    return "\n".join(x for x in lines if x)


# --------------------------------------------------------------------------- cutting + registration

PAD = 160
RECUT = False


def _label(mask: np.ndarray) -> tuple[np.ndarray, int]:
    """8-connected labels of a small boolean mask (pure python flood fill, masks are ~100k px)."""
    h, w = mask.shape
    lab = np.zeros((h, w), dtype=np.int32)
    count = 0
    flat = mask
    for y in range(h):
        for x in range(w):
            if not flat[y, x] or lab[y, x]:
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
                        if nx < 0 or nx >= w or lab[ny, nx] or not flat[ny, nx]:
                            continue
                        lab[ny, nx] = count
                        stack.append((ny, nx))
    return lab, count


def cut_cells(sheet: Image.Image, n: int, cols: int, rows: int) -> list[Image.Image]:
    """Cut the poses out of a sheet. Figures are found as connected shapes and handed to the grid
    cell their middle is in, so a loc tip or a coat edge that crosses a cell line stays with its
    own pose. Every returned cel is (cell + 2*PAD) square-ish and transparent around the figure."""
    sheet = sheet.convert("RGBA")
    w, h = sheet.size
    cw, ch = w // cols, h // rows
    arr = np.asarray(sheet)
    a = arr[:, :, 3] > register.THRESH
    s = 4
    hh, ww = (h // s) * s, (w // s) * s
    small = a[:hh, :ww].reshape(hh // s, s, ww // s, s).any(axis=(1, 3))
    grown = small.copy()
    for _ in range(2):  # join hands, hair strands, floating FX to their owner
        p = np.pad(grown, 1)
        grown = (p[1:-1, 1:-1] | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
                 | p[:-2, :-2] | p[2:, 2:] | p[:-2, 2:] | p[2:, :-2])
    lab, count = _label(grown)
    full = np.repeat(np.repeat(lab, s, axis=0), s, axis=1)
    if full.shape != (h, w):
        pad = np.zeros((h, w), dtype=np.int32)
        pad[: full.shape[0], : full.shape[1]] = full
        full = pad
    yy, xx = np.mgrid[0:h, 0:w]
    grid_map = np.minimum(rows - 1, yy // ch) * cols + np.minimum(cols - 1, xx // cw)
    own_map = np.full((h, w), -1, dtype=np.int32)
    for k in range(1, count + 1):
        sel = full == k
        cells_hit = grid_map[sel & a]
        if cells_hit.size < 40:
            continue
        counts = np.bincount(cells_hit, minlength=rows * cols)
        top = int(counts.argmax())
        if counts[top] >= 0.8 * cells_hit.size:
            own_map[sel] = top  # one whole pose
        else:
            # two poses fused: split along the thinnest valley near each grid line, not the line itself
            own_map[sel] = _split_fused(sel & a, yy, xx, cw, ch, cols, rows, grid_map)[sel]
    cells = []
    for i in range(n):
        c, r = i % cols, i // cols
        x0, y0 = c * cw - PAD, r * ch - PAD
        out = np.zeros((ch + 2 * PAD, cw + 2 * PAD, 4), dtype=np.uint8)
        sx0, sy0 = max(0, x0), max(0, y0)
        sx1, sy1 = min(w, x0 + cw + 2 * PAD), min(h, y0 + ch + 2 * PAD)
        if sx1 > sx0 and sy1 > sy0:
            m = (own_map[sy0:sy1, sx0:sx1] == i) & a[sy0:sy1, sx0:sx1]
            piece = arr[sy0:sy1, sx0:sx1].copy()
            piece[~m] = 0
            out[sy0 - y0: sy1 - y0, sx0 - x0: sx1 - x0] = piece
        _drop_cut_fragments(out, cw, ch)
        cells.append(Image.fromarray(out, "RGBA"))
    return cells


def _best_cut(profile: np.ndarray, lo: int, hi: int, mid: int) -> int:
    """Index in [lo, hi) with the fewest opaque pixels, nudged toward the grid line at mid."""
    lo, hi = max(0, lo), min(len(profile), hi)
    if hi <= lo:
        return mid
    idx = np.arange(lo, hi)
    cost = profile[lo:hi].astype(float) + 0.15 * np.abs(idx - mid)
    return int(idx[int(cost.argmin())])


def _valley_split(mask: np.ndarray, yy: np.ndarray, xx: np.ndarray, cw: int, ch: int,
                  cols: int, rows: int) -> np.ndarray:
    h, w = mask.shape
    colprof = mask.sum(axis=0)
    rowprof = mask.sum(axis=1)
    xcuts = [_best_cut(colprof, c * cw - 56, c * cw + 56, c * cw) for c in range(1, cols)]
    ycuts = [_best_cut(rowprof, r * ch - 56, r * ch + 56, r * ch) for r in range(1, rows)]
    col = np.zeros((h, w), dtype=np.int32)
    for xc in xcuts:
        col += (xx >= xc).astype(np.int32)
    row = np.zeros((h, w), dtype=np.int32)
    for yc in ycuts:
        row += (yy >= yc).astype(np.int32)
    return row * cols + col


def _split_fused(mask: np.ndarray, yy: np.ndarray, xx: np.ndarray, cw: int, ch: int,
                 cols: int, rows: int, grid_map: np.ndarray) -> np.ndarray:
    """Poses that touch through hair or FX: separate them by their real gaps first (fine labelling), give each
    piece to the grid cell most of it is in, and only cut a piece along a valley when it truly spans two cells."""
    h, w = mask.shape
    valley = _valley_split(mask, yy, xx, cw, ch, cols, rows)
    s = 2
    hh, ww = (h // s) * s, (w // s) * s
    small = mask[:hh, :ww].reshape(hh // s, s, ww // s, s).any(axis=(1, 3))
    p = np.pad(small, 1)
    grown = (p[1:-1, 1:-1] | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
             | p[:-2, :-2] | p[2:, 2:] | p[:-2, 2:] | p[2:, :-2])
    lab, count = _label(grown)
    full = np.zeros((h, w), dtype=np.int32)
    rep = np.repeat(np.repeat(lab, s, axis=0), s, axis=1)
    full[: rep.shape[0], : rep.shape[1]] = rep
    result = valley.copy()
    big: list[tuple[float, float, np.ndarray, int | None]] = []
    tiny: list[tuple[np.ndarray, float, float]] = []
    for k in range(1, count + 1):
        sel = (full == k) & mask
        n = int(sel.sum())
        if n == 0:
            continue
        cy, cx = float(yy[sel].mean()), float(xx[sel].mean())
        if n < 600:
            tiny.append((sel, cy, cx))
            continue
        counts = np.bincount(grid_map[sel], minlength=rows * cols)
        top = int(counts.argmax())
        if counts[top] >= 0.8 * n:
            result[sel] = top
            big.append((cy, cx, sel, top))
        else:
            big.append((cy, cx, sel, None))  # spans two cells: keeps the valley cut
    for sel, cy, cx in tiny:
        if not big:
            continue
        near = min(big, key=lambda b: (b[0] - cy) ** 2 + (b[1] - cx) ** 2)
        if near[3] is not None:
            result[sel] = near[3]
    return result


def _drop_cut_fragments(out: np.ndarray, cw: int, ch: int) -> None:
    """A neighbouring pose that reaches over the grid line leaves a hard-edged sliver in this cel.
    Remove small separate pieces that sit on the cell border while a much bigger figure is present."""
    a = out[:, :, 3] > register.THRESH
    s = 2
    hh, ww = (a.shape[0] // s) * s, (a.shape[1] // s) * s
    small = a[:hh, :ww].reshape(hh // s, s, ww // s, s).any(axis=(1, 3))
    grown = small.copy()
    for _ in range(0):
        p = np.pad(grown, 1)
        grown = (p[1:-1, 1:-1] | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
                 | p[:-2, :-2] | p[2:, 2:] | p[:-2, 2:] | p[2:, :-2])
    lab, count = _label(grown)
    if count < 2:
        return
    areas = np.bincount(lab[small], minlength=count + 1)
    areas[0] = 0
    main = int(areas.argmax())
    bx0, bx1 = PAD // s - 1, (PAD + cw) // s + 1
    by0, by1 = PAD // s - 1, (PAD + ch) // s + 1
    for k in range(1, count + 1):
        if k == main or areas[k] == 0 or areas[k] > 0.25 * areas[main]:
            continue
        ys, xs = np.nonzero((lab == k) & small)
        speck = areas[k] < 0.004 * areas[main]
        on_border = speck or (xs.min() <= bx0 + 4 or xs.max() >= bx1 - 4 or ys.min() <= by0 + 4 or ys.max() >= by1 - 4)
        if on_border:
            mk = np.repeat(np.repeat(lab == k, s, axis=0), s, axis=1)
            full = np.zeros(a.shape, dtype=bool)
            full[: mk.shape[0], : mk.shape[1]] = mk
            out[full] = 0


def figure_stats(im: Image.Image) -> dict | None:
    a = np.asarray(im.convert("RGBA"))[:, :, 3] > register.THRESH
    if not a.any():
        return None
    ys, xs = np.nonzero(a)
    y0, y1, x0, x1 = int(ys.min()), int(ys.max()), int(xs.min()), int(xs.max())
    h = y1 - y0 + 1
    band = (ys >= y0 + 0.12 * h) & (ys <= y0 + 0.55 * h)
    tx = float(xs[band].mean()) if band.any() else float(xs.mean())
    return {
        "box": (x0, y0, x1 + 1, y1 + 1), "h": h, "w": x1 - x0 + 1,
        "cx": float(xs.mean()), "cy": float(ys.mean()), "tx": tx, "sole": y1,
    }


def hard_check(cells: list[Image.Image], cols: int) -> str:
    seen: set[str] = set()
    for i, c in enumerate(cells):
        st = figure_stats(c)
        if st is None:
            return "cell %d is empty" % (i + 1)
        x0, y0, x1, y1 = st["box"]
        w, h = c.size
        if x0 <= 1 or y0 <= 1 or x1 >= w - 1 or y1 >= h - 1:
            return "cell %d runs far outside its cell" % (i + 1)
        if max(st["h"], st["w"]) < 0.25 * (h - 2 * PAD):
            return "cell %d is too small to be a pose" % (i + 1)
        hs = hashlib.sha1(np.asarray(c.convert("RGBA").resize((48, 48))).tobytes()).hexdigest()
        if hs in seen:
            return "cell %d repeats an earlier cell" % (i + 1)
        seen.add(hs)
    return ""


def place(cell: Image.Image, scale: float, st: dict, mode_ch: str, ax: float, gy: float) -> Image.Image:
    """Put one cel on the 512 canvas. ax = source x that maps to origin x, gy = source ground y."""
    nw = max(1, int(round(cell.size[0] * scale)))
    nh = max(1, int(round(cell.size[1] * scale)))
    big = cell.resize((nw, nh), Image.Resampling.LANCZOS)
    dest = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    ox = ORIGIN[0] - ax * scale
    if mode_ch == "c":
        oy = AIR_CENTER_Y - st["cy"] * scale
    else:
        oy = ORIGIN[1] - (gy + 0.0) * scale
    px, py = int(round(ox)), int(round(oy))
    dest.alpha_composite(big, (px, py)) if (0 <= px and 0 <= py and px + nw <= CANVAS and py + nh <= CANVAS) else _paste_clipped(dest, big, px, py)
    return register._harden(dest)


def _paste_clipped(dest: Image.Image, src: Image.Image, px: int, py: int) -> None:
    sx0, sy0 = max(0, -px), max(0, -py)
    sx1 = min(src.size[0], CANVAS - px)
    sy1 = min(src.size[1], CANVAS - py)
    if sx1 <= sx0 or sy1 <= sy0:
        return
    dest.alpha_composite(src.crop((sx0, sy0, sx1, sy1)), (max(0, px), max(0, py)))


def register_clip(clean: list[Image.Image], key: str, modes: str, scale: float) -> tuple[list[Image.Image], str]:
    stats = [figure_stats(c) for c in clean]
    n = len(clean)
    tx = np.array([s["tx"] for s in stats])
    cxs = np.array([s["cx"] for s in stats])
    med_t = float(np.median(tx))
    med_c = float(np.median(cxs))
    cw = clean[0].size[0] - 2 * PAD
    soles = np.array([s["sole"] for s in stats], dtype=float)
    planted = [i for i in range(n) if modes[i] in "gp"]
    g = float(np.median(soles[planted])) if planted else float(np.median(soles))
    placed: list[Image.Image] = []
    for i, c in enumerate(clean):
        st = stats[i]
        m = modes[i]
        base = med_c if m in "cp" else med_t
        own = st["cx"] if m in "cp" else st["tx"]
        lim = 0.14 * cw
        ax = base + max(-lim, min(lim, own - base))
        if m in "gp":
            # a planted cel snaps its sole to the floor line; a cel that is really off the floor keeps
            # its drawn height above the clip's floor line
            near = abs(st["sole"] - g) <= 0.045 * (c.size[1] - 2 * PAD)
            gy = float(st["sole"]) if near else g
        else:
            gy = g
        try:
            placed.append(place(c, scale, st, m, ax, gy + 1.0))
        except Exception as exc:  # noqa: BLE001
            return [], "placement failed: %s" % exc
    for i, p in enumerate(placed):
        err = register.check_loose(p)
        if err:
            return [], "cel %d %s after placement" % (i + 1, err)
    return placed, ""


# --------------------------------------------------------------------------- review

def contact_sheet(frames: list[Image.Image], thumb: int = 200, per_row: int = 8, labels: bool = True) -> Image.Image:
    rows = (len(frames) + per_row - 1) // per_row
    sheet = Image.new("RGBA", (thumb * min(per_row, len(frames)), thumb * rows), (46, 48, 60, 255))
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(frames):
        box = (40, 40, 472, 472)
        t = f.crop(box).resize((thumb, thumb), Image.Resampling.LANCZOS)
        x, y = (i % per_row) * thumb, (i // per_row) * thumb
        sheet.alpha_composite(t, (x, y))
        if labels:
            d.text((x + 4, y + 2), str(i + 1), fill=(255, 235, 140, 255))
        d.line([(x, y + int(thumb * (ORIGIN[1] - 40) / 432)), (x + thumb, y + int(thumb * (ORIGIN[1] - 40) / 432))],
               fill=(80, 90, 110, 255))
    return sheet


def board(frames: list[Image.Image], per_row: int = 5, tw: int = 200) -> Image.Image:
    """Contact board cropped to the clip's own extent so details are readable. Gold number = cel,
    thin line = the 430 floor line."""
    ux0, uy0, ux1, uy1 = 512, 512, 0, 0
    for f in frames:
        b = f.getbbox()
        if b:
            ux0, uy0, ux1, uy1 = min(ux0, b[0]), min(uy0, b[1]), max(ux1, b[2]), max(uy1, b[3])
    pad = 12
    box = (max(0, ux0 - pad), max(0, uy0 - pad), min(512, ux1 + pad), min(512, max(uy1 + pad, ORIGIN[1] + 6)))
    bw, bh = box[2] - box[0], box[3] - box[1]
    th = max(120, min(int(tw * bh / bw), 340))
    rows = (len(frames) + per_row - 1) // per_row
    sheet = Image.new("RGBA", (tw * min(per_row, len(frames)), th * rows), (46, 48, 60, 255))
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(frames):
        t = f.crop(box).resize((tw, th), Image.Resampling.LANCZOS)
        x, y = (i % per_row) * tw, (i // per_row) * th
        sheet.alpha_composite(t, (x, y))
        d.text((x + 4, y + 2), str(i + 1), fill=(255, 235, 140, 255))
        fy = y + int(th * (ORIGIN[1] - box[1]) / bh)
        d.line([(x, fy), (x + tw, fy)], fill=(90, 100, 125, 255))
        d.rectangle([x, y, x + tw - 1, y + th - 1], outline=(30, 32, 40, 255))
    return sheet


def review(fid: str, doc: dict, key: str, action: str, frames: list[Image.Image], cfg: dict) -> tuple[str, list[dict], str]:
    sheet = contact_sheet(frames, thumb=180, per_row=8)
    path = wdir(fid) / "boards" / ("_review_%s.png" % key)
    path.parent.mkdir(exist_ok=True)
    sheet.convert("RGB").save(path)
    ident = wdir(fid) / "refs" / "identity.png"
    user = (
        "Clip %s for %s, %d cels numbered 1..%d, left to right then down. Intended action: %s\n"
        "Image 1 is the frozen identity. Image 2 is the contact sheet. The line near the bottom of each tile is the "
        "floor line. Judge identity, anatomy (two arms, two legs), the action actually reading as described, new pose "
        "per cel, facing right. Only report problems you can see." % (key, doc.get("name", ""), len(frames), len(frames), action)
    )
    try:
        data = director.complete(cfg, director.review_text(), user, director.review_schema(), "visual_review",
                                 [ident, path], review=True)
    except Exception as exc:  # noqa: BLE001
        return "uncertain", [], "reviewer failed: %s" % exc
    if not data:
        return "uncertain", [], "reviewer returned nothing"
    issues = [i for i in (data.get("issues") or []) if i.get("severity") == "material"]
    return str(data.get("decision") or "uncertain"), issues, str(data.get("temporal_review") or "")


# --------------------------------------------------------------------------- one clip

def known_height(st: dict) -> float:
    return float(st.get("known_h") or 0.0)


def draw_clip(fid: str, key: str, doc: dict, brief: dict, cfg: dict, st: dict, force: bool = False,
              repair_notes: dict | None = None) -> dict:
    n = specs.cel_count(doc, key)
    mode = specs.mode_for(key)
    action = specs.action_text(doc, brief, key)
    counts = split_counts(n)
    plan = plan_for(fid, doc, brief, key, n, action, cfg)
    refs_dir = wdir(fid) / "refs"
    ident = refs_dir / "identity.png"
    anchor = refs_dir / ("air.png" if mode == "air" else "crouch.png" if key in catalog.CROUCH_KEYS else "identity.png")
    sheets = wdir(fid) / "sheets"
    sheets.mkdir(exist_ok=True)
    cleans: list[Image.Image] = []
    off = 0
    prev: Path | None = None
    for ci, cnt in enumerate(counts):
        cols, rows = grid_for(cnt)
        size = sheet_size(cols, rows)
        spath = sheets / ("%s_%d.png" % (key, ci))
        fix = (repair_notes or {}).get(ci, "")
        good = None
        if not force and not fix:
            # reuse a picture that was already paid for: the accepted sheet, else the newest earlier try
            old = [spath] + sorted(sheets.glob("%s_%d_try*.png" % (key, ci)),
                                   key=lambda p: p.stat().st_mtime, reverse=True)
            for cand in old:
                if not cand.is_file():
                    continue
                try:
                    cells = cut_cells(register.knock_background(Image.open(cand).convert("RGBA")), cnt, cols, rows)
                    if not hard_check(cells, cols):
                        good = cells
                        if cand != spath:
                            shutil.copy(cand, spath)
                        break
                except Exception:  # noqa: BLE001
                    continue
        tries = 0
        why = fix
        while good is None and tries < 4:
            tries += 1
            prompt = chunk_prompt(doc, brief, key, action, plan, off, cnt, n, cols, rows, mode, size, prev is not None, why)
            refs = [ident]
            if anchor != ident:
                refs.append(anchor)
            if prev is not None:
                refs.append(prev)
            log(fid, "%s chunk %d/%d try %d (%d cels)" % (key, ci + 1, len(counts), tries, cnt))
            try:
                raw = call_image(cfg, prompt, refs, size, fid, "%s#%d" % (key, ci))
            except Exception as exc:  # noqa: BLE001
                why = "the last request failed: %s" % str(exc)[:120]
                continue
            sheet = Image.open(io.BytesIO(raw)).convert("RGBA")
            if sheet.size != size:
                sheet = sheet.resize(size, Image.Resampling.LANCZOS)
            (sheets / ("%s_%d_try%d.png" % (key, ci, tries))).write_bytes(raw)
            try:
                cells = cut_cells(register.knock_background(sheet), cnt, cols, rows)
            except ValueError as exc:
                why = "background problem: %s" % exc
                continue
            err = hard_check(cells, cols)
            if err:
                log(fid, "%s chunk %d rejected: %s" % (key, ci + 1, err))
                why = "the last picture was rejected because %s; keep every pose fully inside its own cell" % err
                continue
            sheet.save(spath, format="PNG")
            good = cells
        if good is None:
            return {"status": "fail", "note": "chunk %d never passed file checks (%s)" % (ci + 1, why)}
        cleans.extend(good)
        prev = spath
        off += cnt

    # one scale for the whole clip, from the tallest figure compared to the fighter's known standing height
    tall = max(figure_stats(c)["h"] for c in cleans)
    with LOCK:
        kh = known_height(st)
    if kh <= 0 and key == "idle":
        kh = float(tall)
        with LOCK:
            st["known_h"] = kh
    if kh <= 0:
        kh = float(tall)
    ratio = tall / kh
    use = float(tall) if 0.9 <= ratio <= 1.1 else kh
    scale = STANDING / use
    modes = cel_modes(key, n, mode)
    placed, err = register_clip(cleans, key, modes, scale)
    if err:
        return {"status": "fail", "note": err}
    out = wdir(fid) / "out" / key
    if out.is_dir():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    for i, f in enumerate(placed):
        f.save(out / ("%02d.png" % i), format="PNG")
    board(placed).convert("RGB").save(wdir(fid) / "boards" / ("%s.png" % key))
    import clip_qa
    import combat_qa

    ident_path = refs_dir / "identity.png"
    idle_boxes = combat_qa.idle_boxes_from_frames(placed) if key == "idle" else None
    if idle_boxes is None and ident_path.is_file():
        idle_boxes = register.measure_boxes(Image.open(ident_path).convert("RGBA"))
    used_sigs: dict[str, str] = {}
    with LOCK:
        for other_key, rec in (st.get("clips") or {}).items():
            if other_key == key or not isinstance(rec, dict):
                continue
            sig = rec.get("sig")
            if sig:
                used_sigs[str(sig)] = other_key
    pix, pmsg = clip_qa.review_clip(
        ident_path, placed, key, doc=doc, idle_boxes=idle_boxes, used_sigs=used_sigs,
    )
    if pix == "repair":
        return {
            "status": "review",
            "decision": "repair",
            "note": pmsg,
            "issues": [{"evidence": pmsg, "severity": "material"}],
            "temporal": "",
            "scale": round(scale, 4),
            "cels": n,
            "chunks": counts,
        }
    if cfg.get("director_offline"):
        # no vision reviewer in local mode: the pixel QA above is the gate
        decision, issues, temporal = "pass", [], "pixel QA only (director offline): %s" % (pmsg or "ok")
    else:
        decision, issues, temporal = review(fid, doc, key, action, placed, cfg)
    if decision not in ("pass", "repair"):
        decision = "repair"
        issues = issues or [{"evidence": temporal or "vision review uncertain", "severity": "material"}]
    elif decision != "pass":
        decision = "repair"
        if not issues:
            issues = [{"evidence": temporal or pmsg, "severity": "material"}]
    sig = combat_qa.clip_sig(placed)
    return {
        "status": "ok" if decision == "pass" else "review",
        "decision": decision,
        "issues": issues,
        "temporal": temporal[:400],
        "scale": round(scale, 4),
        "cels": n,
        "chunks": counts,
        "sig": sig,
    }


# --------------------------------------------------------------------------- commands

def order(doc: dict) -> list[str]:
    keys = specs.clip_list(doc)
    first = [k for k in ("idle",) if k in keys]
    return first + [k for k in keys if k not in first]


def cmd_gen(fid: str, only: list[str], redo: list[str], workers: int) -> None:
    doc = specs.load_fighter(fid)
    brief = specs.parse_brief(fid, doc)
    cfg = policy.load_config()
    redraw_refs.build(fid)
    (wdir(fid) / "boards").mkdir(exist_ok=True)
    st = load_state(fid)
    todo = only or order(doc)
    todo = [k for k in todo if k in specs.clip_list(doc)]

    def work(key: str) -> None:
        if policy.gens_stopped():
            raise RuntimeError("Image drawing was cancelled.")
        cur = st["clips"].get(key) or {}
        if cur.get("status") in ("ok", "accepted") and key not in redo:
            return
        try:
            res = draw_clip(fid, key, doc, brief, cfg, st, force=(key in redo) and not RECUT)
        except Exception as exc:  # noqa: BLE001
            res = {"status": "fail", "note": "%s\n%s" % (exc, traceback.format_exc()[-600:])}
        with LOCK:
            st["clips"][key] = res
        save_state(fid, st)
        log(fid, "DONE %s -> %s %s" % (key, res.get("status"), (res.get("note") or res.get("temporal") or "")[:100]))

    if "idle" in todo and not known_height(st):
        work("idle")
        todo = [k for k in todo if k != "idle"]
    with cf.ThreadPoolExecutor(max_workers=workers) as pool:
        list(pool.map(work, todo))
    save_state(fid, st)


def cmd_boards(fid: str, only: list[str]) -> None:
    out_root = wdir(fid) / "out"
    (wdir(fid) / "boards").mkdir(exist_ok=True)
    for d in sorted(out_root.iterdir()):
        if only and d.name not in only:
            continue
        frames = [Image.open(p).convert("RGBA") for p in sorted(d.glob("*.png"))]
        if frames:
            board(frames).convert("RGB").save(wdir(fid) / "boards" / ("%s.png" % d.name))
            print("board", d.name, len(frames))


def ticks_for(prev: dict, n: int) -> tuple[list[int], int]:
    total = max(int(prev.get("total") or 0), sum(int(t) for t in prev.get("ticks") or []), n)
    ticks = [total * (i + 1) // n - total * i // n for i in range(n)]
    ticks = [max(1, t) for t in ticks]
    return ticks, sum(ticks)


def cmd_publish(fid: str, only: list[str]) -> None:
    doc_path = ROOT / "game" / "data" / "fighters" / ("%s.json" % fid)
    doc = json.loads(doc_path.read_text(encoding="utf-8"))
    backup = ROOT / "tools" / "_backup_redraw" / fid
    if not backup.is_dir():
        backup.mkdir(parents=True)
        shutil.copytree(GAME_ASSETS / fid, backup / "assets")
        shutil.copy(doc_path, backup / "fighter.json")
        print("backup ->", backup)
    st = load_state(fid)
    out_root = wdir(fid) / "out"
    done = []
    for key, res in st["clips"].items():
        if only and key not in only:
            continue
        if res.get("status") not in ("ok", "accepted"):
            continue
        src = out_root / key
        files = sorted(src.glob("*.png"))
        if not files:
            continue
        dest = GAME_ASSETS / fid / key
        dest.mkdir(parents=True, exist_ok=True)
        for old in dest.glob("*.png"):
            old.unlink()
        for old in dest.glob("*.import"):
            old.unlink()
        paths, boxes = [], []
        for i, f in enumerate(files):
            shutil.copy(f, dest / ("%02d.png" % i))
            paths.append("res://assets/fighters/%s/%s/%02d.png" % (fid, key, i))
            b = register.measure_boxes(Image.open(f).convert("RGBA"), 320.0)
            boxes.append(b)
        prev = doc["clips"].get(key) or {}
        ticks, total = ticks_for(prev, len(files))
        clip = dict(prev)
        clip.update({"frames": paths, "ticks": ticks, "total": total, "boxes": boxes})
        if key in specs.LOOPING:
            clip["loop"] = True
        doc["clips"][key] = clip
        # keep the move -> cel mapping aligned with the new drawings (view only, timings untouched)
        win = specs.windows(len(files), specs.timing_for(doc, key))
        if win:
            for slot, nrm in (doc.get("normals") or {}).items():
                if nrm.get("clip") == key:
                    nrm["cels"] = [win[0], win[1]]
        done.append(key)
    doc["scale"] = 1.0
    doc["idle_top"] = 320
    doc_path.write_text(json.dumps(doc, indent=1), encoding="utf-8")
    print("published", len(done), "clips:", ", ".join(done))


def cmd_status(fid: str) -> None:
    st = load_state(fid)
    for k, v in st["clips"].items():
        print("%-26s %-7s %s" % (k, v.get("status"), (v.get("note") or "; ".join(
            "%s:%s" % (i.get("frames"), i.get("repair_instruction", "")[:60]) for i in (v.get("issues") or [])))[:160]))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["gen", "boards", "publish", "status"])
    ap.add_argument("fighter")
    ap.add_argument("--only", default="")
    ap.add_argument("--redo", default="")
    ap.add_argument("--workers", type=int, default=4)
    ap.add_argument("--recut", action="store_true", help="re-cut and re-place the saved sheets, no new pictures bought")
    a = ap.parse_args()
    only = [x for x in a.only.split(",") if x]
    redo = [x for x in a.redo.split(",") if x]
    if a.recut:
        global RECUT
        RECUT = True
        redo = redo or list(load_state(a.fighter)["clips"].keys())
    if a.cmd == "gen":
        cmd_gen(a.fighter, only, redo, a.workers)
    elif a.cmd == "boards":
        cmd_boards(a.fighter, only)
    elif a.cmd == "publish":
        cmd_publish(a.fighter, only)
    else:
        cmd_status(a.fighter)


if __name__ == "__main__":
    main()




