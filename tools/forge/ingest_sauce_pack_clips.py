"""Copy selected clips from SauceBoss_Complete_22_Action_SpritePack into game assets."""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import register  # noqa: E402
from paths import ROOT  # noqa: E402

PACK = ROOT / "Characters" / "Extracted" / "SauceBoss_Complete_22_Action_SpritePack"
ASSETS = ROOT / "game" / "assets" / "fighters" / "sauce_boss"
DOC = ROOT / "game" / "data" / "fighters" / "sauce_boss.json"

PACK_TO_CLIP = {
    "09-teleport": "teleport",
    "10-counter-parry": "counter_parry",
    "13-knockout": "knockout",
    "18-smoke-screen": "smoke_screen",
    "19-order-up": "order_up",
    "20-the-feast": "the_feast",
    "21-heavy-market": "heavy_market",
    "22-the-masterpiece": "the_masterpiece",
}


def main() -> None:
    if not PACK.is_dir():
        raise SystemExit("Pack not found: %s" % PACK)
    doc = json.loads(DOC.read_text(encoding="utf-8"))
    backup = ROOT / "tools" / "_backup_sauce_pack_ingest"
    if not backup.is_dir():
        backup.mkdir(parents=True)
        shutil.copytree(ASSETS, backup / "assets", dirs_exist_ok=True)
        shutil.copy(DOC, backup / "sauce_boss.json")
        print("backup ->", backup)
    for folder, key in PACK_TO_CLIP.items():
        srcs = sorted((PACK / folder / "frames").glob("*.png"))
        if not srcs:
            raise SystemExit("no frames in %s" % folder)
        dest = ASSETS / key
        dest.mkdir(parents=True, exist_ok=True)
        clip = (doc.get("clips") or {}).get(key) or {}
        need = len(clip.get("frames") or [])
        if need and len(srcs) != need:
            raise SystemExit("%s: pack has %d frames, game expects %d" % (key, len(srcs), need))
        boxes = []
        for i, src in enumerate(srcs):
            out = dest / ("%02d.png" % i)
            shutil.copy2(src, out)
            boxes.append(register.measure_boxes(Image.open(out).convert("RGBA")))
        clip["boxes"] = boxes
        doc["clips"][key] = clip
        print("ingested", key, len(srcs), "frames")
    DOC.write_text(json.dumps(doc, indent=1), encoding="utf-8")
    print("updated", DOC)


if __name__ == "__main__":
    main()
