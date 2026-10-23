"""Register one figure onto the 512 canvas at one shared scale.

Scale comes from the approved identity. Later cels are not refit to 320.
Grounded feet go to (256, 430). Airborne cels share the air anchor's top.
"""
from __future__ import annotations

import hashlib
from collections import deque

from PIL import Image

CANVAS = 512
ORIGIN = (256, 430)
STANDING = 320
THRESH = 16
MARGIN = 14
# FLUX / Turbo cannot emit real alpha. They paint paper. Ask for this key instead
# of "transparent" / white, then cut it. Magenta is not a costume color in the bible.
STUDIO_RGB = (255, 0, 255)
STUDIO_PROMPT = (
    "SOLID FLAT MAGENTA BACKGROUND #FF00FF, edge to edge, no gradient, no white paper, "
    "no gray oval, no black void, no floor, no drop shadow. Magenta is the cutout key — "
    "not costume, not lighting."
)


def _corners(im: Image.Image):
    w, h = im.size
    px = im.load()
    return [px[0, 0], px[w - 1, 0], px[0, h - 1], px[w - 1, h - 1]]


def _edge_samples(im: Image.Image):
    w, h = im.size
    px = im.load()
    out = []
    step = max(1, min(w, h) // 24)
    for x in range(0, w, step):
        out.append(px[x, 0])
        out.append(px[x, h - 1])
    for y in range(0, h, step):
        out.append(px[0, y])
        out.append(px[w - 1, y])
    return out


def checkerboard(im: Image.Image) -> bool:
    im = im.convert("RGBA")
    w, h = im.size
    if w < 16 or h < 16:
        return False
    px = im.load()
    a = px[0, 0]
    b = px[8, 0]
    c = px[0, 8]
    d = px[8, 8]

    def close(p, q):
        return abs(p[0] - q[0]) < 18 and abs(p[1] - q[1]) < 18 and abs(p[2] - q[2]) < 18

    def far(p, q):
        return abs(p[0] - q[0]) + abs(p[1] - q[1]) + abs(p[2] - q[2]) > 80

    return close(a, d) and close(b, c) and far(a, b)


def _chroma_rgb(r: int, g: int, b: int) -> bool:
    """Studio key only. Brown / navy / skin / red costume must stay False.

    FLUX schnell never emits #FF00FF. The real fill is hot pink around
    (250, 10, 134). A blue floor of 150 left that square glued on after
    register placed the uncut picture onto a transparent canvas.
    """
    if r >= 180 and g <= 90 and b >= 90 and (r + b) / 2 - g >= 70:
        return True
    if g >= 150 and g > r + 45 and g > b + 25:
        return True
    if g >= 150 and b >= 150 and r <= 80:
        return True
    return False


def _is_chroma(p) -> bool:
    """Magenta, FLUX hot-pink, or greenscreen leftover — never costume."""
    if p[3] < THRESH:
        return False
    return _chroma_rgb(p[0], p[1], p[2])


def _paper(p, bg, paper_white: bool, slop: int = 32) -> bool:
    """True for empty pixels, chroma key, and the sampled backdrop."""
    r, g, b, a = p[0], p[1], p[2], p[3]
    if a < THRESH:
        return True
    if _is_chroma(p):
        return True
    mx = max(r, g, b)
    mn = min(r, g, b)
    # White / light-gray fill Turbo leaves glued to the silhouette.
    # Fal still paints white when we asked for magenta — treat high-luma paper
    # on the EDGE flood only (paper_white). Interior white skin is not seeded.
    if paper_white and mx >= 210 and mn >= 185 and (mx - mn) <= 40:
        return True
    if bg is None:
        return False
    return abs(r - bg[0]) < slop and abs(g - bg[1]) < slop and abs(b - bg[2]) < slop


def knock_background(im: Image.Image, paper_white: bool = True) -> Image.Image:
    im = im.convert("RGBA")
    if checkerboard(im):
        raise ValueError("baked checkerboard background")
    w, h = im.size
    px = im.load()
    corners = _corners(im)
    opaque_corners = [c for c in corners if c[3] >= THRESH]
    bg = None
    if opaque_corners:
        bg = tuple(sum(c[i] for c in opaque_corners) // len(opaque_corners) for i in range(3))
        extra = [
            p for p in _edge_samples(im)
            if p[3] >= THRESH
            and abs(p[0] - bg[0]) < 40
            and abs(p[1] - bg[1]) < 40
            and abs(p[2] - bg[2]) < 40
        ]
        if extra:
            bg = tuple(sum(c[i] for c in extra) // len(extra) for i in range(3))

    seeds = [(x, 0) for x in range(w)] + [(x, h - 1) for x in range(w)]
    seeds += [(0, y) for y in range(h)] + [(w - 1, y) for y in range(h)]
    _flood_paper(im, bg, paper_white, seeds)
    if bg is not None and (bg[0] + bg[1] + bg[2]) / 3.0 >= 200:
        # FLUX ignored the magenta ask and painted white. Wider match on the
        # sampled paper only — not every white pixel (marble heads stay).
        _flood_paper(im, bg, False, seeds, slop=48)
    if paper_white:
        _punch_white_pockets(im)
    # fal product shots glue a gray oval behind the body. Edge flood never
    # reaches it, then QA thinks the hedgehog "fills too much of the frame"
    # and throws the paid cels away. Do not drop min_px to tiny values: that
    # plus a wide luma window ate navy costume (Op wallet) into a white blob.
    _punch_studio_pockets(im)
    # Oval punch opens holes. Paper trapped between the legs can now reach
    # transparent without eating outlined white skin.
    holes = [(x, y) for y in range(h) for x in range(w) if px[x, y][3] < THRESH]
    if holes:
        # Tight slop: island paper matches the corner sample. White skin is darker.
        _flood_paper(im, bg, paper_white, holes, slop=16)
    # Inset studio square after a failed first matte: corners are already
    # clear, so the edge flood never reaches the leftover pink.
    _punch_chroma_islands(im)
    # Residual studio chroma on the silhouette edge (sprite-gen / FrameRonin unmix).
    # Interior costume — navy leather, white skin — is left alone.
    _unmix_fringe(im, bg, paper_white)
    # Paper trapped between legs never touches the edge flood. Eyes/teeth stay:
    # cream/outlined whites that do not match the sampled paper key.
    _punch_trapped_paper(im, bg)
    # Destain after the island punch so the new cut has no gray halo.
    _destain_paper_fringe(im, bg)
    _punch_ground_shadow(im)
    _strip_corner_watermark(im)
    # Anti-aliased magenta leaves a pink rim on the ink and under the feet.
    # A few fringe passes peel that rim without eating brown / red costume.
    for _ in range(4):
        if not _strip_pink_line(im):
            break
    return _harden(im)


def _flood_paper(im: Image.Image, bg, paper_white: bool, seeds, slop: int = 32) -> None:
    w, h = im.size
    px = im.load()
    seen = bytearray(w * h)
    q = deque(seeds)
    while q:
        x, y = q.popleft()
        if x < 0 or y < 0 or x >= w or y >= h:
            continue
        i = y * w + x
        if seen[i]:
            continue
        seen[i] = 1
        p = px[x, y]
        if not _paper(p, bg, paper_white, slop):
            continue
        if p[3] >= THRESH:
            px[x, y] = (0, 0, 0, 0)
        q.append((x + 1, y))
        q.append((x - 1, y))
        q.append((x, y + 1))
        q.append((x, y - 1))


def _punch_white_pockets(im: Image.Image, min_px: int = 120) -> None:
    """SDXL often traps a white paper island inside the silhouette. Edge flood cannot reach it."""
    w, h = im.size
    px = im.load()
    seen = bytearray(w * h)

    def is_white(p) -> bool:
        r, g, b, a = p[0], p[1], p[2], p[3]
        if a < THRESH:
            return False
        return min(r, g, b) >= 220 and max(r, g, b) >= 230

    for y0 in range(h):
        for x0 in range(w):
            i0 = y0 * w + x0
            if seen[i0] or not is_white(px[x0, y0]):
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
                    if seen[j] or not is_white(px[nx, ny]):
                        continue
                    seen[j] = 1
                    q.append((nx, ny))
            if len(cells) < min_px:
                continue
            for x, y in cells:
                px[x, y] = (0, 0, 0, 0)


def _studio_gray(p) -> bool:
    """Mid/light gray cyclorama only. Navy leather (~luma 66) and white skin (~245) stay."""
    r, g, b, a = p[0], p[1], p[2], p[3]
    if a < THRESH:
        return False
    mx, mn = max(r, g, b), min(r, g, b)
    luma = (r + g + b) / 3.0
    return (mx - mn) <= 28 and 86.0 <= luma <= 215.0


def _punch_studio_pockets(im: Image.Image, min_px: int = 400) -> None:
    """Knock enclosed gray ovals that sit on transparent after the edge flood.

    Fal schnell paints navy leather / charcoal armor in the same low-chroma
    band as a cyclorama. Those masses sit next to knocked paper, so a luma-only
    flood deletes the body and leaves white limb-fill — the 'blob' on Approve.
    Only punch a pocket whose *mean* luma looks like mid-gray studio, not costume.
    """
    w, h = im.size
    px = im.load()
    seeds = []
    for y in range(h):
        for x in range(w):
            if not _studio_gray(px[x, y]):
                continue
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if nx < 0 or ny < 0 or nx >= w or ny >= h:
                    continue
                if px[nx, ny][3] < THRESH:
                    seeds.append((x, y))
                    break
    if not seeds:
        return
    seen = bytearray(w * h)
    for sx, sy in seeds:
        i0 = sy * w + sx
        if seen[i0]:
            continue
        q = deque([(sx, sy)])
        seen[i0] = 1
        cells: list[tuple[int, int]] = []
        luma_acc = 0.0
        while q:
            x, y = q.popleft()
            cells.append((x, y))
            p = px[x, y]
            luma_acc += (p[0] + p[1] + p[2]) / 3.0
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if nx < 0 or ny < 0 or nx >= w or ny >= h:
                    continue
                j = ny * w + nx
                if seen[j] or not _studio_gray(px[nx, ny]):
                    continue
                seen[j] = 1
                q.append((nx, ny))
        if len(cells) < min_px:
            continue
        # Cyclorama test oval is ~95. Navy wallet leather averaged ~66.
        if luma_acc / len(cells) < 84.0:
            continue
        for x, y in cells:
            px[x, y] = (0, 0, 0, 0)


def _punch_chroma_islands(im: Image.Image, min_px: int = 12) -> None:
    """Knock leftover magenta / FLUX hot-pink / greenscreen anywhere.

    After a failed first matte the figure is already sitting on a transparent
    canvas with a pink studio square in the middle. Edge flood never reaches
    that island. Chroma is never costume in this pipeline.
    """
    w, h = im.size
    px = im.load()
    seen = bytearray(w * h)
    for y0 in range(h):
        for x0 in range(w):
            i0 = y0 * w + x0
            if seen[i0] or not _is_chroma(px[x0, y0]):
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
                    if seen[j] or not _is_chroma(px[nx, ny]):
                        continue
                    seen[j] = 1
                    q.append((nx, ny))
            if len(cells) < min_px:
                continue
            for x, y in cells:
                px[x, y] = (0, 0, 0, 0)


def _studio_keys(bg):
    """Known leftover keys: sampled paper, white, chroma green/cyan/magenta/hot-pink."""
    keys = [
        (255, 255, 255),
        (0, 220, 48),
        (0, 255, 0),
        (0, 210, 210),
        (230, 0, 230),
        (255, 0, 255),
        (250, 10, 134),
    ]
    if bg is not None:
        keys.insert(0, (int(bg[0]), int(bg[1]), int(bg[2])))
    return keys


def _nearest_key(p, keys):
    best = None
    best_d = 10**9
    for k in keys:
        d = abs(p[0] - k[0]) + abs(p[1] - k[1]) + abs(p[2] - k[2])
        if d < best_d:
            best_d = d
            best = k
    return best, best_d


def _is_fringe(px, w, h, x, y) -> bool:
    if px[x, y][3] < THRESH:
        return False
    for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
        if nx < 0 or ny < 0 or nx >= w or ny >= h:
            return True
        if px[nx, ny][3] < THRESH:
            return True
    return False


def _chroma_key_pixel(p) -> bool:
    """True for leftover green / cyan / magenta / FLUX hot-pink on a fringe pixel."""
    return _chroma_rgb(p[0], p[1], p[2])


def _pink_stain(r: int, g: int, b: int) -> bool:
    """Hot-pink or magenta mixed into an edge. Red cloth and brown poo stay false.

    A religious-cross mistake is a prompt bug. This is only the matte color
    that FLUX blends into the ink line: red and blue both high, green left behind.
    """
    if r < 90 or b < 55:
        return False
    if g >= r - 12:
        return False
    return b > g + 12 and r > g + 18 and (r + b) > (g * 2 + 40)


def _strip_pink_line(im: Image.Image) -> int:
    """Punch pink that touches transparency. Interior costume is not fringe."""
    w, h = im.size
    px = im.load()
    kill = []
    for y in range(h):
        for x in range(w):
            p = px[x, y]
            if p[3] < THRESH or not _pink_stain(p[0], p[1], p[2]):
                continue
            if _is_fringe(px, w, h, x, y):
                kill.append((x, y))
    for x, y in kill:
        px[x, y] = (0, 0, 0, 0)
    return len(kill)


def _unmix_fringe(im: Image.Image, bg, paper_white: bool = False, band: int = 2) -> None:
    """Reverse-blend leftover paper / chroma off the matte edge only.

    Green/cyan/magenta fringe is punched (never costume in this bible).
    Sampled paper / white destains with a tight window so marble ears and
    navy leather stay. Interior pixels are not touched.
    """
    w, h = im.size
    px = im.load()
    keys = _studio_keys(bg)
    white = (255, 255, 255)
    fringe = []
    for y in range(h):
        for x in range(w):
            if _is_fringe(px, w, h, x, y):
                fringe.append((x, y))
    if not fringe:
        return
    band_set = set(fringe)
    if band > 1:
        extra = []
        for x, y in fringe:
            for dx in range(-band, band + 1):
                for dy in range(-band, band + 1):
                    nx, ny = x + dx, y + dy
                    if nx < 0 or ny < 0 or nx >= w or ny >= h:
                        continue
                    if (nx, ny) in band_set:
                        continue
                    if px[nx, ny][3] < THRESH:
                        continue
                    extra.append((nx, ny))
                    band_set.add((nx, ny))
        fringe.extend(extra)
    for x, y in fringe:
        r, g, b, a = px[x, y]
        if a < THRESH:
            continue
        if _chroma_key_pixel((r, g, b)):
            px[x, y] = (0, 0, 0, 0)
            continue
        key, dist = _nearest_key((r, g, b), keys)
        paper = (bg is not None and key == (int(bg[0]), int(bg[1]), int(bg[2]))) or (
            paper_white and key == white
        )
        if not paper or dist >= 70:
            continue
        if dist < 18:
            px[x, y] = (0, 0, 0, 0)
            continue
        blend = max(0.22, min(1.0, dist / 70.0))
        inv = 1.0 - blend
        fr = int(max(0, min(255, (r - key[0] * inv) / blend)))
        fg = int(max(0, min(255, (g - key[1] * inv) / blend)))
        fb = int(max(0, min(255, (b - key[2] * inv) / blend)))
        px[x, y] = (fr, fg, fb, 255)


def _strip_corner_watermark(im: Image.Image, patch: int = 48) -> None:
    """Gemini / DALL-E leftover: faint high-luma mark in a corner, not the body."""
    box = opaque_bbox(im)
    if not box:
        return
    w, h = im.size
    px = im.load()
    spots = ((0, 0), (w - patch, 0), (0, h - patch), (w - patch, h - patch))
    body = (box[0], box[1], box[2], box[3])
    for x0, y0 in spots:
        x1, y1 = min(w, x0 + patch), min(h, y0 + patch)
        # Skip if this corner is the fighter (a wide stance can reach a corner).
        overlap_x = min(body[2], x1) - max(body[0], x0)
        overlap_y = min(body[3], y1) - max(body[1], y0)
        if overlap_x > patch * 0.55 and overlap_y > patch * 0.55:
            continue
        n = acc = chroma = 0
        cells = []
        for y in range(y0, y1):
            for x in range(x0, x1):
                r, g, b, a = px[x, y]
                if a < THRESH:
                    continue
                n += 1
                acc += (r + g + b) / 3.0
                chroma += max(r, g, b) - min(r, g, b)
                cells.append((x, y))
        if n < 12:
            continue
        if acc / n < 168 or chroma / n > 36:
            continue
        if n > patch * patch * 0.55:
            continue
        for x, y in cells:
            px[x, y] = (0, 0, 0, 0)


def _guess_paper(im: Image.Image, bg):
    """Corner sample, or leftover near-white fringe if the file was already matted."""
    if bg is not None:
        return (int(bg[0]), int(bg[1]), int(bg[2]))
    w, h = im.size
    px = im.load()
    acc = [0, 0, 0]
    n = 0
    for y in range(h):
        for x in range(w):
            if not _is_fringe(px, w, h, x, y):
                continue
            p = px[x, y]
            mx, mn = max(p[0], p[1], p[2]), min(p[0], p[1], p[2])
            luma = (p[0] + p[1] + p[2]) / 3.0
            if (mx - mn) <= 40 and luma >= 160:
                acc[0] += p[0]
                acc[1] += p[1]
                acc[2] += p[2]
                n += 1
    if n >= 8:
        return (acc[0] // n, acc[1] // n, acc[2] // n)
    return (250, 250, 252)


def _fg_fraction(p, fg, bg) -> float:
    """How much of p is the inward body vs the paper key. 1 = all body."""
    num = den = 0.0
    for i in range(3):
        d = fg[i] - bg[i]
        num += (p[i] - bg[i]) * d
        den += d * d
    if den < 8:
        d = abs(p[0] - bg[0]) + abs(p[1] - bg[1]) + abs(p[2] - bg[2])
        return 0.0 if d < 80 else 1.0
    return max(0.0, min(1.0, num / den))


def _low_chroma_halo(p) -> bool:
    """Black-outline mixed with white paper — the leftover FLUX halo."""
    r, g, b = p[0], p[1], p[2]
    mx, mn = max(r, g, b), min(r, g, b)
    luma = (r + g + b) / 3.0
    return (mx - mn) <= 40 and 70.0 <= luma <= 242.0


def _destain_paper_fringe(im: Image.Image, bg, reach: int = 4, band: int = 2) -> None:
    """Kill the white/gray halo FLUX leaves where the body meets paper.

    Mixed fringe is a blend of the inward body and the sampled paper. Punch
    when the paper fraction is high, or when the pixel is low-chroma gray
    (outline + paper). Interior costume is not fringe.
    """
    bg = _guess_paper(im, bg)
    w, h = im.size
    px = im.load()
    cx, cy = w // 2, h // 2
    fringe = []
    for y in range(h):
        for x in range(w):
            if _is_fringe(px, w, h, x, y):
                fringe.append((x, y))
    if not fringe:
        return
    band_set = set(fringe)
    if band > 1:
        extra = []
        for x, y in fringe:
            for dx in range(-band, band + 1):
                for dy in range(-band, band + 1):
                    nx, ny = x + dx, y + dy
                    if nx < 0 or ny < 0 or nx >= w or ny >= h:
                        continue
                    if (nx, ny) in band_set:
                        continue
                    if px[nx, ny][3] < THRESH:
                        continue
                    extra.append((nx, ny))
                    band_set.add((nx, ny))
        fringe.extend(extra)

    def dist(p):
        return abs(p[0] - bg[0]) + abs(p[1] - bg[1]) + abs(p[2] - bg[2])

    for x, y in fringe:
        p = px[x, y]
        if p[3] < THRESH:
            continue
        if _is_chroma(p):
            px[x, y] = (0, 0, 0, 0)
            continue
        dx = 1 if x < cx else -1
        dy = 1 if y < cy else -1
        inward = None
        for step in range(1, reach + 1):
            nx, ny = x + dx * step, y + dy * step
            if nx < 0 or ny < 0 or nx >= w or ny >= h:
                break
            q = px[nx, ny]
            if q[3] >= THRESH and (nx, ny) not in band_set:
                inward = q
                break
        if inward is None:
            if dist(p) < 90 or _low_chroma_halo(p):
                px[x, y] = (0, 0, 0, 0)
            continue
        paper = 1.0 - _fg_fraction(p, inward, bg)
        if paper >= 0.38:
            px[x, y] = (0, 0, 0, 0)
            continue
        if _low_chroma_halo(p) and paper >= 0.18:
            px[x, y] = (0, 0, 0, 0)
            continue
        dp, di = dist(p), dist(inward)
        if di <= 8:
            continue
        if dp < di * 0.70:
            px[x, y] = (0, 0, 0, 0)


def _punch_trapped_paper(im: Image.Image, bg, min_px: int = 8) -> None:
    """Knock paper islands trapped between legs. Keep outlined whites (eyes, teeth, heads)."""
    bg = _guess_paper(im, bg)
    w, h = im.size
    px = im.load()
    seen = bytearray(w * h)

    def is_paper_fill(p) -> bool:
        if p[3] < THRESH:
            return False
        if _is_chroma(p):
            return True
        r, g, b = p[0], p[1], p[2]
        mx, mn = max(r, g, b), min(r, g, b)
        luma = (r + g + b) / 3.0
        if mx >= 200 and mn >= 175 and (mx - mn) <= 45:
            return True
        if (mx - mn) <= 28 and luma >= 200:
            return True
        d = abs(r - bg[0]) + abs(g - bg[1]) + abs(b - bg[2])
        return d < 36 and luma >= 180

    def outlined(cells) -> bool:
        dark = body = 0
        cellset = set(cells)
        for x, y in cells:
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if nx < 0 or ny < 0 or nx >= w or ny >= h:
                    continue
                if (nx, ny) in cellset:
                    continue
                q = px[nx, ny]
                if q[3] < THRESH:
                    continue
                luma = (q[0] + q[1] + q[2]) / 3.0
                if luma < 58:
                    dark += 1
                else:
                    body += 1
        if dark + body < 4:
            return False
        return dark >= body * 0.55

    for y0 in range(h):
        for x0 in range(w):
            i0 = y0 * w + x0
            if seen[i0] or not is_paper_fill(px[x0, y0]):
                continue
            q = deque([(x0, y0)])
            seen[i0] = 1
            cells: list[tuple[int, int]] = []
            edge = False
            while q:
                x, y = q.popleft()
                cells.append((x, y))
                if x == 0 or y == 0 or x == w - 1 or y == h - 1:
                    edge = True
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if nx < 0 or ny < 0 or nx >= w or ny >= h:
                        continue
                    j = ny * w + nx
                    if seen[j] or not is_paper_fill(px[nx, ny]):
                        continue
                    seen[j] = 1
                    q.append((nx, ny))
            if edge or len(cells) < min_px:
                continue
            acc = [0, 0, 0]
            for x, y in cells:
                p = px[x, y]
                acc[0] += p[0]
                acc[1] += p[1]
                acc[2] += p[2]
            n = len(cells)
            mean = (acc[0] // n, acc[1] // n, acc[2] // n)
            if _chroma_rgb(*mean):
                for x, y in cells:
                    px[x, y] = (0, 0, 0, 0)
                continue
            d = abs(mean[0] - bg[0]) + abs(mean[1] - bg[1]) + abs(mean[2] - bg[2])
            chroma = max(mean) - min(mean)
            # Pure sampled paper, even when a black outline wraps it (feet / crotch).
            if d < 14 and chroma <= 20:
                pass
            elif outlined(cells):
                continue
            elif d >= 40 or chroma > 36:
                continue
            for x, y in cells:
                px[x, y] = (0, 0, 0, 0)


def _is_shadow_blob(p) -> bool:
    """Soft drop-shadow fill. Not brown costume, not a 1px ink outline."""
    r, g, b, a = p[0], p[1], p[2], p[3]
    if a < THRESH:
        return False
    mx, mn = max(r, g, b), min(r, g, b)
    luma = (r + g + b) / 3.0
    return (mx - mn) <= 28 and luma <= 78.0


def _fat_shadow(px, w, h, x, y) -> bool:
    """True for a thick shadow blob. A 1px ink outline has too few dark neighbors."""
    if not _is_shadow_blob(px[x, y]):
        return False
    dark = 0
    for dy in range(-1, 2):
        for dx in range(-1, 2):
            nx, ny = x + dx, y + dy
            if nx < 0 or ny < 0 or nx >= w or ny >= h:
                continue
            if _is_shadow_blob(px[nx, ny]):
                dark += 1
    return dark >= 6


def _punch_ground_shadow(im: Image.Image, min_px: int = 40) -> None:
    """Knock the dark oval FLUX paints under the feet. Do not walk the ink outline."""
    box = opaque_bbox(im)
    if not box:
        return
    w, h = im.size
    px = im.load()
    y_cut = box[1] + int((box[3] - box[1]) * 0.80)
    seeds = []
    for y in range(max(0, y_cut), h):
        for x in range(w):
            if not _fat_shadow(px, w, h, x, y):
                continue
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if nx < 0 or ny < 0 or nx >= w or ny >= h or px[nx, ny][3] < THRESH:
                    seeds.append((x, y))
                    break
    if not seeds:
        return
    seen = bytearray(w * h)
    for sx, sy in seeds:
        i0 = sy * w + sx
        if seen[i0]:
            continue
        q = deque([(sx, sy)])
        seen[i0] = 1
        cells: list[tuple[int, int]] = []
        while q:
            x, y = q.popleft()
            cells.append((x, y))
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if nx < 0 or ny < 0 or nx >= w or ny >= h or ny < y_cut:
                    continue
                j = ny * w + nx
                if seen[j] or not _fat_shadow(px, w, h, nx, ny):
                    continue
                seen[j] = 1
                q.append((nx, ny))
        if len(cells) < min_px:
            continue
        for x, y in cells:
            px[x, y] = (0, 0, 0, 0)


def _harden(im: Image.Image) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            p = px[x, y]
            if p[3] < 26:
                px[x, y] = (0, 0, 0, 0)
            else:
                px[x, y] = (p[0], p[1], p[2], 255)
    return im


def opaque_bbox(im: Image.Image):
    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    minx, miny, maxx, maxy = w, h, -1, -1
    for y in range(h):
        for x in range(w):
            if px[x, y][3] >= THRESH:
                if x < minx:
                    minx = x
                if y < miny:
                    miny = y
                if x > maxx:
                    maxx = x
                if y > maxy:
                    maxy = y
    if maxx < 0:
        return None
    return (minx, miny, maxx + 1, maxy + 1)


def cyan_sticks(im: Image.Image) -> bool:
    """The pose overlay leaked into finished cels as bright cyan lines."""
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    hits = 0
    sample = 0
    step = 2
    for y in range(0, h, step):
        for x in range(0, w, step):
            r, g, b, a = px[x, y]
            if a < THRESH:
                continue
            sample += 1
            # Neon pose overlay, not cobalt fur / blue energy.
            if b >= 210 and g >= 200 and r <= 60 and (b - r) >= 160:
                hits += 1
    return sample > 40 and hits / float(sample) >= 0.012


def figure_too_small(im: Image.Image, min_h: int = 140) -> bool:
    box = opaque_bbox(im)
    if not box:
        return True
    return (box[3] - box[1]) < min_h


def thin_stick(im: Image.Image) -> bool:
    """True when the 'figure' is a wire / pose stick, not a filled body."""
    box = opaque_bbox(im)
    if not box:
        return True
    bw = max(1, box[2] - box[0])
    bh = max(1, box[3] - box[1])
    px = im.convert("RGBA").load()
    opaque = 0
    for y in range(box[1], box[3]):
        for x in range(box[0], box[2]):
            if px[x, y][3] >= THRESH:
                opaque += 1
    if opaque < 2500:
        return True
    return opaque / float(bw * bh) < 0.10


def reject_cel(im: Image.Image, pose_overlay: bool = True) -> str:
    if pose_overlay and cyan_sticks(im):
        return "cyan stick-figure overlay leaked into the drawing"
    if thin_stick(im):
        return "the drawing collapsed to a stick figure"
    if figure_too_small(im):
        return "the figure is too small on the canvas"
    return ""


def measure_scale(im: Image.Image) -> float:
    box = opaque_bbox(im)
    if not box:
        raise ValueError("identity image has no figure")
    height = max(1, box[3] - box[1])
    return STANDING / float(height)


def core_box(im: Image.Image):
    """Torso box. Thin flecks, raised fingers, and a splat above the head do not count.

    Full-bbox height makes an idle breathe by zooming: the frame with more junk
    on top is scaled down and the body shrinks inside the same move.
    """
    import numpy as np

    a = np.asarray(im.convert("RGBA"))[:, :, 3] > THRESH
    if not a.any():
        return None
    row_counts = a.sum(axis=1)
    col_counts = a.sum(axis=0)
    rh = int(row_counts.max())
    cw = int(col_counts.max())
    rows = np.flatnonzero(row_counts >= max(8, int(rh * 0.34)))
    cols = np.flatnonzero(col_counts >= max(8, int(cw * 0.22)))
    if rows.size < 8 or cols.size < 4:
        return opaque_bbox(im)
    return (int(cols[0]), int(rows[0]), int(cols[-1]) + 1, int(rows[-1]) + 1)


def core_height(im: Image.Image) -> int:
    box = core_box(im)
    if not box:
        return 0
    return max(0, box[3] - box[1])


def core_target(identity: Image.Image | None, crouch: bool = False) -> float:
    """On-canvas torso height every cel of a standing move must hit.

    `identity` is the already placed 512 picture, so its core is the lock.
    """
    target = STANDING * 0.84
    if identity is not None:
        h = core_height(identity)
        if h >= 40:
            target = float(h)
    if crouch:
        target *= 0.72
    return target


def place_to_core(im: Image.Image, target_core: float, mode: str, air_top: int = 70) -> Image.Image:
    """One torso height for the whole move. The picture must already be knocked out."""
    im = im.convert("RGBA")
    h = core_height(im)
    if h < 8:
        raise ValueError("empty cel")
    scale = float(target_core) / float(h)
    scale = max(0.2, min(scale, 3.5))
    pose = "air" if mode == "air" else "ground"
    return place_clean(im, scale, pose, air_top)


def split_grid(im: Image.Image, count: int, cols: int, rows: int) -> list[Image.Image]:
    im = im.convert("RGBA")
    w, h = im.size
    cw = w // cols
    ch = h // rows
    cells = []
    for i in range(count):
        c = i % cols
        r = i // cols
        cells.append(im.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)))
    return cells


def split_sheet(im: Image.Image, count: int, cols: int, rows: int) -> list[Image.Image]:
    """Split a multi-pose sheet into per-cel images.

    Prefer connected-component cutting (redraw.cut_cells) so limbs from a neighbour cell
    are not left as hard-edged slivers. Fall back to naive crops if numpy/redraw is unavailable.
    """
    if count <= 1:
        return [im.convert("RGBA")]
    try:
        import redraw

        return redraw.cut_cells(im.convert("RGBA"), count, cols, rows)
    except Exception:
        return split_grid(im, count, cols, rows)


def grid_shape(count: int) -> tuple[int, int]:
    # Tall thin strips squeeze the figure to the cell width, so 4 and 6 use two rows.
    if count == 4:
        return 2, 2
    if count == 6:
        return 3, 2
    for cols in range(min(7, count), 0, -1):
        if count % cols == 0:
            rows = count // cols
            if rows <= 7:
                return cols, rows
    return count, 1


def boundary_overlap(cells: list[Image.Image], cols: int, rows: int = 1) -> bool:
    """True when opaque pixels straddle a grid edge (figure was chopped mid-pose)."""
    if len(cells) <= 1:
        return False
    rows = max(1, rows)

    def edge_touch(a: Image.Image, ax: int, ay: int, b: Image.Image, bx: int, by: int) -> bool:
        pa, pb = a.load(), b.load()
        h = min(a.size[1], b.size[1])
        hits = 0
        for y in range(0, h, 2):
            if pa[ax, y][3] >= THRESH and pb[bx, y][3] >= THRESH:
                hits += 1
        return hits > h * 0.08

    for i, cell in enumerate(cells):
        c = i % cols
        r = i // cols
        if c + 1 < cols and i + 1 < len(cells):
            nxt = cells[i + 1]
            a = cell.convert("RGBA")
            b = nxt.convert("RGBA")
            if edge_touch(a, a.size[0] - 1, 0, b, 0, 0):
                return True
        if r + 1 < rows and i + cols < len(cells):
            below = cells[i + cols]
            a = cell.convert("RGBA")
            b = below.convert("RGBA")
            pa, pb = a.load(), b.load()
            w = min(a.size[0], b.size[0])
            hits = 0
            for x in range(0, w, 2):
                if pa[x, a.size[1] - 1][3] >= THRESH and pb[x, 0][3] >= THRESH:
                    hits += 1
            if hits > w * 0.08:
                return True
    return False


def _place(figure: Image.Image, scale: float, mode: str, air_top: int) -> Image.Image:
    """Put the whole figure on the 512 canvas. Tails, cables, and clubs never get cropped."""
    box = opaque_bbox(figure)
    if not box:
        raise ValueError("empty cel")
    crop = figure.crop(box)
    nw = max(1, int(round(crop.size[0] * scale)))
    nh = max(1, int(round(crop.size[1] * scale)))
    max_w = CANVAS - 2 * MARGIN
    max_h = CANVAS - 2 * MARGIN
    if nw > max_w or nh > max_h:
        s = min(max_w / float(nw), max_h / float(nh))
        nw = max(1, int(round(nw * s)))
        nh = max(1, int(round(nh * s)))
    resized = crop.resize((nw, nh), Image.Resampling.NEAREST)
    dest = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    if mode == "air":
        ox = ORIGIN[0] - nw // 2
        oy = int(air_top)
    else:
        ox = ORIGIN[0] - nw // 2
        oy = ORIGIN[1] - (nh - 1)
    ox = max(MARGIN, min(ox, CANVAS - MARGIN - nw))
    oy = max(MARGIN, min(oy, CANVAS - MARGIN - nh))
    dest.alpha_composite(resized, (ox, oy))
    return _harden(dest)


def register_figure(im: Image.Image, scale: float, mode: str, air_top: int = 70, paper_white: bool = True) -> Image.Image:
    im = knock_background(im, paper_white=paper_white)
    return _place(im, scale, mode, air_top)


def fit_pose(im: Image.Image, scale: float, mode: str, air_top: int = 70, paper_white: bool = True) -> Image.Image:
    """Fit the whole figure, including tails and cables. Never crop."""
    im = knock_background(im, paper_white=paper_white)
    return _place(im, scale, mode, air_top)


def fit_cel(im: Image.Image, mode: str, air_top: int = 70, paper_white: bool = False) -> Image.Image:
    """Each fal picture is its own framing. Size this cel to standing height. Never crop."""
    im = knock_background(im, paper_white=paper_white)
    box = opaque_bbox(im)
    if not box:
        raise ValueError("empty cel")
    height = max(1, box[3] - box[1])
    width = max(1, box[2] - box[0])
    scale = min(STANDING / float(height), (CANVAS - 2 * MARGIN) / float(width))
    return _place(im, scale, mode, air_top)


def fit_identity(im: Image.Image, paper_white: bool = True) -> tuple[Image.Image, float]:
    """Place a standing figure on the 512 canvas. Whole body stays inside, including tails."""
    im = knock_background(im, paper_white=paper_white)
    box = opaque_bbox(im)
    if not box:
        raise ValueError("identity image has no figure")
    height = max(1, box[3] - box[1])
    width = max(1, box[2] - box[0])
    scale = min(STANDING / float(height), (CANVAS - 2 * MARGIN) / float(width))
    placed = _place(im, scale, "identity", 70)
    return placed, scale


def _place_allow_clip(figure: Image.Image, scale: float) -> Image.Image:
    box = opaque_bbox(figure)
    if not box:
        raise ValueError("empty cel")
    crop = figure.crop(box)
    nw = max(1, int(round(crop.size[0] * scale)))
    nh = max(1, int(round(crop.size[1] * scale)))
    resized = crop.resize((nw, nh), Image.Resampling.NEAREST)
    dest = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    ox = ORIGIN[0] - nw // 2
    oy = ORIGIN[1] - (nh - 1)
    dest.alpha_composite(resized, (max(0, ox), max(0, oy)))
    return _harden(dest)


def place_clean(im: Image.Image, scale: float, mode: str, air_top: int = 70) -> Image.Image:
    """Place a cel whose background is already knocked out."""
    return _place(im, scale, mode, air_top)


def sheet_height(clean_cells: list[Image.Image]) -> int:
    """Tallest figure in a sheet, in source pixels. A fighter's neutral height lives in there:
    the single approved identity picture is framed differently from a grid cell, so its scale
    cannot be reused for a sheet."""
    best = 0
    for cell in clean_cells:
        h = standing_height(cell)
        if h > best:
            best = h
    return best


def standing_height(im: Image.Image) -> int:
    box = opaque_bbox(im)
    if not box:
        return 0
    return box[3] - box[1]


def foot_y(im: Image.Image) -> int:
    box = opaque_bbox(im)
    if not box:
        return -1
    return box[3] - 1


def top_y(im: Image.Image) -> int:
    box = opaque_bbox(im)
    if not box:
        return -1
    return box[1]


def check_loose(im: Image.Image) -> str:
    if im.size != (CANVAS, CANVAS):
        return "canvas is not 512"
    box = opaque_bbox(im)
    if not box:
        return "no figure"
    if box[0] <= 0 or box[2] >= CANVAS or box[1] <= 0 or box[3] >= CANVAS:
        return "clipped"
    return ""


def check_placed(im: Image.Image, mode: str) -> str:
    if im.size != (CANVAS, CANVAS):
        return "canvas is not 512"
    if im.mode != "RGBA":
        return "not RGBA"
    box = opaque_bbox(im)
    if not box:
        return "no figure"
    height = box[3] - box[1]
    sole = box[3] - 1
    if box[0] <= 0 or box[2] >= CANVAS or box[1] <= 0 or box[3] >= CANVAS:
        return "clipped"
    if mode in ("ground", "identity"):
        if abs(sole - ORIGIN[1]) > 6:
            return "feet are off the origin"
    if mode == "identity":
        if not (300 <= height <= 340):
            return "standing height is %d, want 320" % height
    if mode == "crouch":
        # Quills, tails, hair, and cables sit in the silhouette. A real crouch
        # can still reach standing height. Never reject on bbox height.
        return ""
    if mode == "air":
        if sole >= ORIGIN[1] - 8:
            return "air pose is standing on the floor"
    return ""


CORE_HALF = 60
FRONT_DX = 72
ALPHA_T = 40


def measure_boxes(im: Image.Image, idle_top: float = 320.0):
    """bbox / core / front / top from the real silhouette, in the game's units
    (x from the foot origin, y up from the floor). Same measure Sprite Studio pushes."""
    import numpy as np

    a = np.asarray(im.convert("RGBA"))[:, :, 3] > ALPHA_T
    if not a.any():
        return None
    ys, xs = np.nonzero(a)
    dx = xs - ORIGIN[0]
    up = ORIGIN[1] - ys

    def box(mask):
        if mask is None or not mask.any():
            return None
        return [int(dx[mask].min()), int(up[mask].min()), int(dx[mask].max()), int(up[mask].max())]

    return {
        "bbox": box(np.ones_like(dx, dtype=bool)),
        "core": box(np.abs(dx) <= CORE_HALF),
        "front": box(dx >= FRONT_DX),
        "top": box(up > idle_top + 4),
    }


def png_hash(im: Image.Image) -> str:
    import io
    buf = io.BytesIO()
    im.save(buf, format="PNG")
    return hashlib.sha256(buf.getvalue()).hexdigest()
