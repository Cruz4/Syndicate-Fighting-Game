"""Experiment: draw one clip cel-by-cel on the local SDXL-turbo server. Output goes to redraw/_local_test/ only."""
import base64
import io
import json
import sys
import time
import urllib.request
from pathlib import Path

from PIL import Image, ImageDraw

fid, clip = sys.argv[1], sys.argv[2]
cels = int(sys.argv[3]) if len(sys.argv) > 3 else 8
base = Path("redraw") / fid
out = Path("redraw/_local_test") / fid / clip
out.mkdir(parents=True, exist_ok=True)
plan = json.loads((base / "plans" / (clip + ".json")).read_text(encoding="utf-8"))
ident = Image.open(base / "refs" / "identity.png").convert("RGBA")
MAG = (255, 0, 255)
bg = Image.new("RGBA", ident.size, MAG + (255,))
bg.alpha_composite(ident)
buf = io.BytesIO()
bg.convert("RGB").save(buf, "PNG")
ref_b64 = base64.b64encode(buf.getvalue()).decode()

done = []
for i, fr in enumerate(plan["frames"][:cels]):
    prompt = (
        "pixel art fighting game sprite of the same character as the reference, same face, same locs, same costume, "
        "facing right, full body, solid flat magenta background. Pose: %s %s Near arm: %s Far arm: %s Legs: %s" % (
            fr.get("visual_beat", ""), fr.get("torso_and_head", ""), fr.get("near_arm", ""),
            fr.get("far_arm", ""), fr.get("near_leg", "")))
    body = json.dumps({"prompt": prompt[:600], "reference_b64": ref_b64, "model": "sdxl-turbo-local"}).encode()
    t = time.time()
    req = urllib.request.Request("http://127.0.0.1:8767/generate", body, {"Content-Type": "application/json"})
    raw = urllib.request.urlopen(req, timeout=900).read()
    im = Image.open(io.BytesIO(raw)).convert("RGB")
    im.save(out / ("raw_%02d.png" % i))
    # key the magenta backdrop from the corners
    work = im.copy()
    for pt in ((0, 0), (im.width - 1, 0), (0, im.height - 1), (im.width - 1, im.height - 1)):
        ImageDraw.floodfill(work, pt, (0, 255, 0), thresh=90)
    rgba = Image.new("RGBA", im.size)
    px = work.load()
    src = im.load()
    dst = rgba.load()
    for y in range(im.height):
        for x in range(im.width):
            dst[x, y] = (0, 0, 0, 0) if px[x, y] == (0, 255, 0) else src[x, y] + (255,)
    rgba.save(out / ("cel_%02d.png" % i))
    done.append(rgba)
    print("cel", i + 1, "%.1fs" % (time.time() - t), flush=True)

w = 256
board = Image.new("RGB", (w * 4, w * ((len(done) + 3) // 4)), (40, 42, 56))
for i, c in enumerate(done):
    s = c.resize((w, w), Image.Resampling.LANCZOS)
    board.paste(s, ((i % 4) * w, (i // 4) * w), s)
board.save(out / "board.png")
print("board", out / "board.png")
