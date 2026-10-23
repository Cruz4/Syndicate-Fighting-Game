import json
import shutil
from pathlib import Path

ws = Path(__file__).parent / "sprite_studio" / "workspace"
bk = Path(__file__).parent / "_backup_redraw" / "_studio_drafts"
for fid in ("commodious_spells", "byte_brawler"):
    out = json.load(open(Path(__file__).parent / "forge" / "redraw" / fid / "state.json", encoding="utf-8"))
    keys = list(out["clips"].keys())
    fdir = ws / fid
    dst = bk / fid
    dst.mkdir(parents=True, exist_ok=True)
    shutil.copy(fdir / "manifest.json", dst / "manifest.json")
    man = json.load(open(fdir / "manifest.json", encoding="utf-8"))
    n = 0
    for k in keys:
        d = fdir / k
        if d.is_dir():
            shutil.move(str(d), str(dst / k)) if not (dst / k).exists() else shutil.rmtree(d)
            n += 1
        if k in man.get("clips", {}):
            del man["clips"][k]
    json.dump(man, open(fdir / "manifest.json", "w", encoding="utf-8"), indent=1)
    print(fid, "dirs moved", n, "clips left in manifest", list(man["clips"].keys()))
