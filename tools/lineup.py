"""Visual QA sheets for imported fighters.

  python tools/lineup.py idle  out.png                     all fighters, idle cel 0, shared ground line
  python tools/lineup.py clips out.png <fighter> c1,c2,..  one row per clip (cels laid out left to right)
"""
import json, os, sys
from PIL import Image, ImageDraw

GAME = r"G:\Reverse Engine Anything\Syndicate Fighting Game\game"
IDS = ["byte_brawler", "iron_bastion", "sauce_boss", "nocturne", "silent_verse", "tidal_captain",
       "commodious_spells"]


def load(fid):
    return json.load(open(os.path.join(GAME, "data", "fighters", fid + ".json"), encoding="utf-8"))


def cel(d, clip, i, crop):
    p = os.path.join(GAME, d["clips"][clip]["frames"][i].replace("res://", "").replace("/", os.sep))
    im = Image.open(p).convert("RGBA")
    s = d.get("scale", 1.0)
    im = im.resize((int(im.width * s), int(im.height * s)), Image.LANCZOS)
    # origin (256,430) scales to (256*s, 430*s)
    ox, oy = int(256 * s), int(430 * s)
    return im, ox, oy


def idle(out):
    cw, h = 330, 560
    sheet = Image.new("RGB", (cw * len(IDS), h), (36, 38, 48))
    dr = ImageDraw.Draw(sheet)
    gy = 470
    for k, fid in enumerate(IDS):
        d = load(fid)
        im, ox, oy = cel(d, "idle", 0, None)
        x = k * cw + cw // 2 - ox
        y = gy - oy
        sheet.paste(im, (x, y), im)
        dr.text((k * cw + 8, 8), "%s  scale %.2f" % (fid, d.get("scale", 1)), fill=(255, 255, 255))
    dr.line([(0, gy), (cw * len(IDS), gy)], fill=(255, 40, 40), width=1)
    for hh, col in ((312, (60, 200, 60)),):
        dr.line([(0, gy - hh), (cw * len(IDS), gy - hh)], fill=col, width=1)
    sheet.save(out)


def clips(out, fid, names):
    d = load(fid)
    names = [n for n in names if n in d["clips"]]
    cw, rh = 150, 250
    maxn = max(len(d["clips"][n]["frames"]) for n in names)
    sheet = Image.new("RGB", (cw * maxn + 110, rh * len(names)), (36, 38, 48))
    dr = ImageDraw.Draw(sheet)
    for r, n in enumerate(names):
        gy = r * rh + 215
        dr.line([(110, gy), (sheet.width, gy)], fill=(255, 40, 40), width=1)
        dr.text((4, r * rh + 4), n, fill=(255, 255, 255))
        for i in range(len(d["clips"][n]["frames"])):
            im, ox, oy = cel(d, n, i, None)
            im = im.resize((int(im.width * 0.42), int(im.height * 0.42)), Image.LANCZOS)
            ox, oy = int(ox * 0.42), int(oy * 0.42)
            x = 110 + i * cw + cw // 2 - ox
            y = gy - oy
            sheet.paste(im, (x, y), im)
            dr.line([(110 + i * cw + cw // 2, gy - 6), (110 + i * cw + cw // 2, gy + 6)], fill=(80, 160, 255))
    sheet.save(out)


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "idle":
        idle(sys.argv[2])
    else:
        clips(sys.argv[2], sys.argv[3], sys.argv[4].split(","))
