"""Fill clip slots the game expects but a fighter never had authored.

Only empty slots are touched; existing clips are never regenerated. Cels come from the
fighter's own art (hold-picks or the affine recipes in generate_move_cels), so the
fighter is playable immediately. Run redraw.py afterwards for hand-drawn replacements.

    python fill_fighter_gaps.py nocturne
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
GAME = ROOT / "game"

sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(HERE.parent / "sprite_studio"))

from generate_move_cels import (  # noqa: E402
    BLOCK_N,
    LONG,
    SYSTEM_N,
    OY,
    alpha_of,
    first_existing,
    load_clip_imgs,
    measure,
    pick_keys,
    synthesize,
    top_row,
    write_clip,
)
from catalog import touch_live  # noqa: E402

# name -> (budget, recipe or None for hold-pick only, source clips in preference order, loop)
GENERIC = {
    "select": (8, None, ["idle"], True),
    "intro": (6, "special", ["heavy_normal", "idle"], False),
    "air_parry": (6, "reflect", ["counter_parry", "jump", "idle"], False),
    "uppercut": (LONG, "upper", ["crouch_heavy", "elbow", "idle"], False),
    "stand_block": (BLOCK_N, "stand_guard", ["counter_parry", "idle"], True),
    "crouch_block": (BLOCK_N, "crouch_guard", ["crouch", "idle"], True),
    "parry_stun": (8, "special", ["light_hit_reaction", "light_hit", "idle"], False),
    "chase": (SYSTEM_N, "chase", ["dash", "run", "walk_forward", "idle"], False),
    "crash": (SYSTEM_N, "crash", ["heavy_normal", "dash", "idle"], False),
    "throw": (SYSTEM_N, "crash", ["grabbed", "heavy_normal", "idle"], False),
    "exchange": (SYSTEM_N, "exchange", ["teleport", "dash", "idle"], False),
    "reflect": (SYSTEM_N, "reflect", ["counter_parry", "idle"], False),
    "surge": (SYSTEM_N, "surge", ["charge", "idle"], True),
}

# per-fighter source overrides so the filler poses read like that fighter's own moves
PER_FIGHTER = {
    "nocturne": {
        "intro": (6, "special", ["rage_subgenre", "idle"], False),
        "uppercut": (LONG, "upper", ["goth_uppercut", "crouch_heavy", "idle"], False),
        "air_parry": (6, "reflect", ["counter_parry", "jump", "idle"], False),
        "chase": (SYSTEM_N, "chase", ["dash", "run", "walk_forward", "idle"], False),
        "exchange": (SYSTEM_N, "exchange", ["shadow_step", "teleport", "dash", "idle"], False),
        "throw": (SYSTEM_N, "crash", ["grabbed", "fang_slash", "heavy_normal", "idle"], False),
        "surge": (SYSTEM_N, "surge", ["charge", "rage_subgenre", "idle"], True),
    },
}


LOOP_PATTERNS = {
    "select": [7, 5, 9, 6],
    "surge": [4, 3, 5, 3],
    "stand_block": [5, 3, 6, 4],
    "crouch_block": [5, 3, 6, 4],
}

# existing clips whose only QA failure is a flat tick list: reshape, keep the total
RETIME = ("run", "charge", "jump_forward", "jump_backward", "air_hit_light", "air_hit_heavy",
          "air_tumble", "thrown", "thrown_up", "grabbed", "mist_displace")


def shape_ticks(name: str, n: int, loop: bool, total: int | None = None) -> list[int]:
    """Anticipation hold -> fast contact -> settle. Never a flat list for n >= 6."""
    if loop:
        pat = LOOP_PATTERNS.get(name, [4, 3, 5, 3])
        out = [pat[i % len(pat)] for i in range(n)]
    else:
        out = []
        for i in range(n):
            t = i / max(n - 1, 1)
            if t < 0.3:
                out.append(4)
            elif t < 0.55:
                out.append(2)
            elif i == n - 1:
                out.append(6)
            else:
                out.append(3)
    if total and total > 0 and sum(out) != total:
        # rescale toward the original total without flattening the shape
        k = total / float(sum(out))
        out = [max(1, int(round(t * k))) for t in out]
        diff = total - sum(out)
        i = len(out) - 1
        while diff != 0 and out:
            step = 1 if diff > 0 else -1
            if out[i] + step >= 1:
                out[i] += step
                diff -= step
            i = (i - 1) % len(out)
    if n >= 6 and len(set(out)) <= 2:
        out[0] += 1
        out[-1] += 2
    return out


def fill(fid: str) -> list[str]:
    data = GAME / "data" / "fighters" / ("%s.json" % fid)
    doc = json.loads(data.read_text(encoding="utf-8"))
    clips = doc.get("clips") or {}
    idle_imgs = load_clip_imgs(clips, "idle")
    if not idle_imgs:
        raise SystemExit("%s has no idle clip" % fid)
    tex_top = float(OY - top_row(alpha_of(idle_imgs[0])))
    if tex_top < 8:
        tex_top = 280.0
    scale = float(doc.get("scale") or 1.0)
    idle_top_w = float(doc.get("idle_top") or 320)

    gaps = dict(GENERIC)
    gaps.update(PER_FIGHTER.get(fid, {}))

    added = []
    for name, (want, recipe, srcs, loop) in gaps.items():
        if load_clip_imgs(clips, name):
            continue
        src = first_existing(clips, srcs) or idle_imgs
        if recipe is None:
            imgs = [im.copy() for im in pick_keys(src, want)]
        else:
            imgs = synthesize(src, recipe, want, tex_top)
        rec = write_clip(fid, name, imgs, loop)
        rec["ticks"] = shape_ticks(name, len(imgs), loop)
        rec["total"] = int(sum(rec["ticks"]))
        rec["boxes"] = [measure(im, scale, idle_top_w) for im in imgs]
        rec["desc"] = name
        clips[name] = rec
        added.append(name)
        print("filled", name, len(imgs), "cels", "loop" if loop else "oneshot")

    retimed = []
    for name in list(gaps) + list(RETIME):
        rec = clips.get(name)
        if not isinstance(rec, dict):
            continue
        ticks = rec.get("ticks") or []
        n = len(rec.get("frames") or [])
        if n >= 6 and len(ticks) == n and len(set(int(t) for t in ticks)) <= 2:
            rec["ticks"] = shape_ticks(name, n, bool(rec.get("loop")), int(rec.get("total") or sum(ticks)))
            rec["total"] = int(sum(rec["ticks"]))
            retimed.append(name)
    if retimed:
        print("retimed", ", ".join(retimed))

    if not added and not retimed:
        print("nothing to add for", fid)
        return []

    doc["clips"] = clips
    data.write_text(json.dumps(doc, indent=1), encoding="utf-8")

    manifest = ROOT / "tools" / "sprite_studio" / "workspace" / fid / "manifest.json"
    if manifest.is_file():
        man = json.loads(manifest.read_text(encoding="utf-8"))
        mclips = man.get("clips") or {}
        for name in added:
            draft = mclips.get(name)
            if draft is not None and not (draft.get("frames") or []):
                mclips.pop(name, None)
                print("cleared empty studio draft", name)
        man["clips"] = mclips
        manifest.write_text(json.dumps(man, indent=1), encoding="utf-8")

    touch_live([fid])
    print("updated", data)
    print("added", ", ".join(added))
    return added


def main() -> None:
    fids = sys.argv[1:] or ["nocturne"]
    for fid in fids:
        fill(fid)


if __name__ == "__main__":
    main()
