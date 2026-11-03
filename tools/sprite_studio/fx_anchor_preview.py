"""Contact sheet: each FX overlay at its old fixed origin (left) vs smart origin (right)."""
import json, sys
from pathlib import Path
from PIL import Image, ImageDraw
sys.path.insert(0, str(Path(__file__).resolve().parent))
import fx_anchor as fa

def comp(body, fxim, origin, W=760, H=600, FX=380, FY=470):
    can = Image.new("RGBA", (W, H), (40, 40, 48, 255))
    d = ImageDraw.Draw(can)
    d.line([(0, FY), (W, FY)], fill=(90, 220, 90, 255), width=2)
    can.alpha_composite(body, (int(FX - 256), int(FY - 430)))
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    lay.paste(fxim, (int(FX - origin[0]), int(FY - origin[1])), fxim)
    can.alpha_composite(lay)
    d.ellipse([FX - 3, FY - 3, FX + 3, FY + 3], fill=(255, 0, 0, 255))
    return can

def main(argv):
    out = Path(argv[0]); ids = argv[1:]
    tiles = []
    for fid in ids:
        p = fa.FIGHTERS / f"{fid}.json"
        raw = json.loads(p.read_text(encoding="utf-8"))
        for key, row in (raw.get("fx") or {}).items():
            if not (key.endswith("_sig") or key.endswith("_plate")) or not row.get("origin_auto"):
                continue
            plate = key.endswith("_plate"); clip = key[:-6] if plate else key[:-4]
            bf = (raw["clips"].get(clip) or {}).get("frames") or []
            ff = row.get("frames") or []
            if not bf or not ff:
                continue
            cel = int(row.get("anchor_cel", 0)); cel = max(0, min(cel, len(bf) - 1))
            fi = min(len(ff) - 1, int(cel * len(ff) / len(bf)) + len(ff) // 4)
            body = Image.open(fa.resolve_path(bf[cel])).convert("RGBA")
            fxim = Image.open(fa.resolve_path(ff[fi])).convert("RGBA")
            cv = row.get("canvas") or list(fxim.size)
            old = fa.legacy_origin(int(cv[0]), int(cv[1]), plate)
            a = comp(body, fxim, old); b = comp(body, fxim, row["origin"])
            t = Image.new("RGBA", (a.width * 2 + 10, a.height + 24), (0, 0, 0, 255))
            t.paste(a, (0, 24)); t.paste(b, (a.width + 10, 24))
            ImageDraw.Draw(t).text((6, 5), f"{fid}/{key}  [{row.get('anchor')}]  old {old}  ->  new {row['origin']}", fill=(255, 255, 255, 255))
            tiles.append(t)
    if not tiles:
        print("nothing"); return
    cols = 2; tw, th = tiles[0].size
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new("RGBA", (tw * cols, th * rows), (0, 0, 0, 255))
    for i, t in enumerate(tiles):
        sheet.paste(t, ((i % cols) * tw, (i // cols) * th))
    sheet = sheet.resize((sheet.width // 2, sheet.height // 2))
    sheet.convert("RGB").save(out, quality=85)
    print("wrote", out, len(tiles))

if __name__ == "__main__":
    main(sys.argv[1:])
