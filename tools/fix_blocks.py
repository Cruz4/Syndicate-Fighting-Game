#!/usr/bin/env python3
"""Replace frankenstein block clips with real parry/crouch art. Finish unpolished fighters."""
from __future__ import annotations

import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

# reuse helpers
import polish_sprites as ps

DATA = ps.DATA
ASSETS = ps.ASSETS


def copy_clip_frames(src_frames: list, dest_dir: Path) -> list[str]:
    dest_dir.mkdir(parents=True, exist_ok=True)
    out = []
    for i, fr in enumerate(src_frames[:8]):
        src = ps.res_to_path(str(fr))
        if not src.exists():
            continue
        arr = ps.load_rgba(src)
        if arr is None:
            continue
        arr = ps.solidify(arr)
        dest = dest_dir / f"{len(out):02d}.png"
        ps.save_rgba(arr, dest)
        out.append(ps.path_to_res(dest))
    return out


def pick_frames(clips: dict, names: list[str], skip_idle: bool = False) -> list:
    for n in names:
        fr = [str(x) for x in clips.get(n, {}).get("frames", [])]
        if skip_idle:
            uniq = [f for f in fr if "/idle/" not in f.replace("\\", "/")]
            if uniq:
                return uniq
        if fr:
            return fr
    return []


def fix_fighter(fid: str) -> None:
    jp = DATA / f"{fid}.json"
    raw = json.loads(jp.read_text(encoding="utf-8"))
    clips = raw.get("clips", {})
    stand_src = pick_frames(clips, ["counter_parry", "light_quick", "punch", "idle"], skip_idle=True)
    crouch_src = pick_frames(clips, ["crouch", "idle"], skip_idle=True)
    if stand_src:
        frames = copy_clip_frames(stand_src, ASSETS / fid / "stand_block")
        if frames:
            ticks = [4] * len(frames)
            ticks[-1] = 12
            clips["stand_block"] = {
                "frames": frames,
                "ticks": ticks,
                "loop": True,
                "total": int(sum(ticks)),
                "boxes": [None] * len(frames),
            }
    if crouch_src:
        frames = copy_clip_frames(crouch_src, ASSETS / fid / "crouch_block")
        if frames:
            ticks = [4] * len(frames)
            ticks[-1] = 12
            clips["crouch_block"] = {
                "frames": frames,
                "ticks": ticks,
                "loop": True,
                "total": int(sum(ticks)),
                "boxes": [None] * len(frames),
            }
    raw["clips"] = clips
    jp.write_text(json.dumps(raw, indent=1), encoding="utf-8")
    print("blocks", fid)


def remaining_polish(fid: str) -> None:
    """Solidify + height-lock + inbetweens if this fighter has no ib frames yet."""
    jp = DATA / f"{fid}.json"
    raw = json.loads(jp.read_text(encoding="utf-8"))
    clips = raw.get("clips", {})
    already = any("_ib" in str(fr) for c in clips.values() for fr in c.get("frames", []))
    if already:
        return
    print("polish leftover", fid)
    try:
        ps.polish_fighter(fid)
    except Exception as e:
        print("skip polish", fid, e)


def wipe_ghost_floor() -> None:
    n = 0
    for p in ASSETS.rglob("*.png"):
        arr = ps.load_rgba(p)
        if arr is None:
            continue
        out = ps.solidify(arr)
        if out.shape != arr.shape or not (out == arr).all():
            ps.save_rgba(out, p)
            n += 1
    print("wiped", n, "pngs")


def main() -> None:
    ids = sorted(p.stem for p in DATA.glob("*.json"))
    for fid in ids:
        remaining_polish(fid)
        fix_fighter(fid)
    wipe_ghost_floor()


if __name__ == "__main__":
    main()
