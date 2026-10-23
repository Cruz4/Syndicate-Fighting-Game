"""Add Sauce Boss clips that Sprite Studio expects but were never authored.

Does not regenerate existing clips — only fills empty slots from the fighter's own art.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
GAME = ROOT / "game"
DATA = GAME / "data" / "fighters" / "sauce_boss.json"

sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(HERE.parent / "sprite_studio"))

from generate_move_cels import (  # noqa: E402
    BLOCK_N,
    LONG,
    SYSTEM_N,
    first_existing,
    load_clip_imgs,
    measure,
    pick_keys,
    synthesize,
    top_row,
    write_clip,
    alpha_of,
    OY,
)
from catalog import touch_live  # noqa: E402

FID = "sauce_boss"
STUDIO_MANIFEST = ROOT / "tools" / "sprite_studio" / "workspace" / FID / "manifest.json"

# name -> (budget, recipe or None for hold-pick only, source clips, loop)
GAPS = {
    "select": (8, None, ["idle"], True),
    "intro": (6, "special", ["tenderizer", "heavy_normal", "idle"], False),
    "air_parry": (6, "reflect", ["counter_parry", "jump", "idle"], False),
    "uppercut": (LONG, "upper", ["kitchen_rise", "crouch_heavy", "elbow", "idle"], False),
    "stand_block": (BLOCK_N, "stand_guard", ["counter_parry", "idle"], True),
    "crouch_block": (BLOCK_N, "crouch_guard", ["crouch", "idle"], True),
    "parry_stun": (8, "special", ["light_hit_reaction", "idle"], False),
    "chase": (SYSTEM_N, "chase", ["dash", "walk_forward", "idle"], False),
    "crash": (SYSTEM_N, "crash", ["heavy_normal", "dash", "idle"], False),
    "throw": (SYSTEM_N, "crash", ["grabbed", "tenderizer", "idle"], False),
    "exchange": (SYSTEM_N, "exchange", ["teleport", "dash", "idle"], False),
    "reflect": (SYSTEM_N, "reflect", ["counter_parry", "idle"], False),
    "surge": (SYSTEM_N, "surge", ["charge", "idle"], True),
}


def main() -> None:
    doc = json.loads(DATA.read_text(encoding="utf-8"))
    clips = doc.get("clips") or {}
    idle_imgs = load_clip_imgs(clips, "idle")
    if not idle_imgs:
        raise SystemExit("sauce_boss has no idle clip")
    tex_top = float(OY - top_row(alpha_of(idle_imgs[0])))
    if tex_top < 8:
        tex_top = 280.0
    scale = float(doc.get("scale") or 1.0)
    idle_top_w = float(doc.get("idle_top") or 320)

    added = []
    for name, (want, recipe, srcs, loop) in GAPS.items():
        if load_clip_imgs(clips, name):
            continue
        src = first_existing(clips, srcs) or idle_imgs
        if recipe is None:
            imgs = [im.copy() for im in pick_keys(src, want)]
        else:
            imgs = synthesize(src, recipe, want, tex_top)
        rec = write_clip(FID, name, imgs, loop)
        rec["boxes"] = [measure(im, scale, idle_top_w) for im in imgs]
        rec["desc"] = name
        clips[name] = rec
        added.append(name)
        print("filled", name, len(imgs), "cels", "loop" if loop else "oneshot")

    if not added:
        print("nothing to add")
        return

    doc["clips"] = clips
    DATA.write_text(json.dumps(doc, indent=1), encoding="utf-8")

    if STUDIO_MANIFEST.is_file():
        manifest = json.loads(STUDIO_MANIFEST.read_text(encoding="utf-8"))
        mclips = manifest.get("clips") or {}
        for name in added:
            draft = mclips.get(name)
            if draft is not None and not (draft.get("frames") or []):
                mclips.pop(name, None)
                print("cleared empty studio draft", name)
        manifest["clips"] = mclips
        STUDIO_MANIFEST.write_text(json.dumps(manifest, indent=1), encoding="utf-8")

    touch_live([FID])
    print("updated", DATA)
    print("added", ", ".join(added))


if __name__ == "__main__":
    main()
