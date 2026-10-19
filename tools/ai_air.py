"""
Cut the generated air-kick sheets (tools/ai_air/<fighter>.jpg) into cels.

Each sheet is one row of 5 poses on a flat magenta background:
    0 idle (scale reference)  1 knee strike  2 flying side kick  3 dive kick  4 hook kick
`load_poses(fid, idle_height_tex)` returns four RGBA images (poses 1-4), keyed, despilled, scaled so the
idle figure matches `idle_height_tex` (texture pixels at the pack's native scale), and placed on a
512x512 canvas with the torso on x=OX and the lowest solid row on y=OY.
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
CANVAS, OX, OY = 512, 256, 430
FUDGE = 1.14      # the generated "standing" pose is taller than the pack's crouched idle stance


def key_sheet(path):
    im = Image.open(path).convert("RGB")
    a = np.asarray(im).astype(np.float32)
    h, w, _ = a.shape
    border = np.concatenate([a[:6].reshape(-1, 3), a[-6:].reshape(-1, 3), a[:, :6].reshape(-1, 3),
                             a[:, -6:].reshape(-1, 3)])
    bg = np.median(border, axis=0)
    d = np.sqrt(((a - bg) ** 2).sum(axis=2))
    # soft matte
    alpha = np.clip((d - 55.0) / 55.0, 0.0, 1.0)
    # despill: pixels with partial coverage lose their magenta cast
    solid = ndimage.binary_erosion(alpha > 0.98, iterations=2)
    band = (alpha > 0.0) & ~solid                 # edge ring: contaminated by the magenta background
    rgb = a.copy()
    g = rgb[:, :, 1]
    for c in (0, 2):
        cap = g + 12.0
        rgb[:, :, c] = np.where(band & (rgb[:, :, c] > cap), cap, rgb[:, :, c])
    alpha = np.where(ndimage.binary_erosion(alpha > 0.5, iterations=1), alpha, alpha * 0.35)
    out = np.dstack([rgb, alpha * 255.0]).clip(0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def split_poses(sheet, n=5):
    a = np.asarray(sheet)[:, :, 3] > 40
    cols = a.sum(axis=0)
    on = cols > 0
    groups, start = [], None
    for x in range(len(on)):
        if on[x] and start is None:
            start = x
        if (not on[x]) and start is not None:
            groups.append([start, x - 1])
            start = None
    if start is not None:
        groups.append([start, len(on) - 1])
    merged = []
    for g in groups:
        if merged and g[0] - merged[-1][1] < 14:
            merged[-1][1] = g[1]
        else:
            merged.append(g)
    mass = [int(cols[g[0]:g[1] + 1].sum()) for g in merged]
    keep = [g for g, m in zip(merged, mass) if m > 0.12 * max(mass)]
    if len(keep) == n:
        return keep
    # touching figures: cut at the emptiest columns near the expected boundaries
    xs = np.nonzero(on)[0]
    lo, hi = int(xs.min()), int(xs.max())
    k = np.ones(9) / 9.0
    sm = np.convolve(cols.astype(np.float32), k, mode="same")
    cuts = []
    for i in range(1, n):
        c = lo + (hi - lo) * i / n
        a0, a1 = int(c - (hi - lo) * 0.09), int(c + (hi - lo) * 0.09)
        cuts.append(a0 + int(np.argmin(sm[a0:a1])))
    edges = [lo] + cuts + [hi]
    return [[edges[i] + (1 if i else 0), edges[i + 1]] for i in range(n)]


def crop_pose(sheet, x0, x1):
    arr = np.asarray(sheet).copy()
    sub = arr[:, max(0, x0 - 4):x1 + 5]
    sub = sub.copy()
    al = sub[:, :, 3] > 40
    lab, cnt = ndimage.label(al, structure=np.ones((3, 3)))
    if cnt > 1:
        sizes = ndimage.sum(al, lab, range(1, cnt + 1))
        big = np.argmax(sizes) + 1
        # keep the main body and anything big enough to be a limb / cape piece
        keepl = [i + 1 for i, s in enumerate(sizes) if i + 1 == big or s > 0.04 * sizes.max()]
        mask = np.isin(lab, keepl)
        mask = ndimage.binary_dilation(mask, iterations=3)
        sub[:, :, 3] = np.where(mask, sub[:, :, 3], 0)
        al = sub[:, :, 3] > 40
    rows = np.nonzero(al.any(axis=1))[0]
    cols = np.nonzero(al.any(axis=0))[0]
    return Image.fromarray(sub[rows.min():rows.max() + 1, cols.min():cols.max() + 1], "RGBA")


def component_poses(sheet, n=5):
    """Split by connected parts: the n biggest blobs are the figures, detached bits (a boot, a cape tip)
    join the nearest figure, specks are dropped.  Returns None when the figures touch."""
    arr = np.asarray(sheet)
    al = arr[:, :, 3] > 40
    lab, cnt = ndimage.label(ndimage.binary_dilation(al, iterations=6))
    lab = np.where(al, lab, 0)
    sizes = ndimage.sum(al, lab, range(1, cnt + 1))
    order = np.argsort(sizes)[::-1]
    if cnt < n or sizes[order[n - 1]] < 0.5 * sizes[order[0]] or (cnt > n and sizes[order[n]] > 0.12 * sizes[order[0]]):
        return None
    big = [int(i) + 1 for i in order[:n]]
    objs = ndimage.find_objects(lab)
    boxes = {i: objs[i - 1] for i in big}
    assign = {i: i for i in big}
    for i in range(1, cnt + 1):
        if i in assign or sizes[i - 1] < 120:
            continue
        sl = objs[i - 1]
        if sl is None:
            continue
        cx = (sl[1].start + sl[1].stop) / 2
        best = min(big, key=lambda b: abs(cx - (boxes[b][1].start + boxes[b][1].stop) / 2))
        assign[i] = best
    poses = []
    for b in sorted(big, key=lambda b: boxes[b][1].start):
        m = np.isin(lab, [k for k, v in assign.items() if v == b])
        m = ndimage.binary_dilation(m, iterations=3) & (arr[:, :, 3] > 0)
        sub = arr.copy()
        sub[:, :, 3] = np.where(m, sub[:, :, 3], 0)
        rows = np.nonzero(m.any(axis=1))[0]
        cols = np.nonzero(m.any(axis=0))[0]
        poses.append(Image.fromarray(sub[rows.min():rows.max() + 1, cols.min():cols.max() + 1], "RGBA"))
    return poses


def torso_x(img):
    a = np.asarray(img)[:, :, 3] > 40
    ys, xs = np.nonzero(a)
    top = ys.min()
    h = ys.max() - top
    m = ys < top + 0.55 * h
    return float(xs[m].mean())


def head_x(img):
    a = np.asarray(img)[:, :, 3] > 40
    ys, xs = np.nonzero(a)
    top = ys.min()
    h = ys.max() - top
    m = ys < top + 0.18 * h
    return float(xs[m].mean())


def place(img, anchor="torso"):
    """Paste on a 512 canvas: torso (or head) x -> OX, lowest solid row -> OY."""
    cv = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    tx = head_x(img) if anchor == "head" else torso_x(img)
    cv.paste(img, (int(round(OX - tx)), int(OY - img.height + 1)), img)
    return cv


def load_poses(fid, idle_height_tex, folder="ai_air", anchor="torso"):
    path = os.path.join(HERE, folder, fid + ".jpg")
    if not os.path.exists(path):
        return None
    sheet = key_sheet(path)
    crops = component_poses(sheet, 5)
    if crops is None:
        groups = split_poses(sheet, 5)
        crops = [crop_pose(sheet, g[0], g[1]) for g in groups]
        print(f"  [air] {fid}: figures touch, used column split")
    s = FUDGE * idle_height_tex / float(crops[0].height)
    out = []
    for c in crops[1:]:
        r = c.resize((max(1, round(c.width * s)), max(1, round(c.height * s))), Image.LANCZOS)
        out.append(place(r, anchor))
    return out


if __name__ == "__main__":
    import sys
    fid = sys.argv[1]
    outp = sys.argv[2]
    fol = sys.argv[3] if len(sys.argv) > 3 else "ai_air"
    ps = load_poses(fid, 300, fol, "torso" if fol == "ai_air" else "head")
    sheet = Image.new("RGBA", (CANVAS * len(ps) // 2, CANVAS // 2), (30, 34, 44, 255))
    for i, p in enumerate(ps):
        sheet.alpha_composite(p.resize((CANVAS // 2, CANVAS // 2)), (i * CANVAS // 2, 0))
    sheet.save(outp)
