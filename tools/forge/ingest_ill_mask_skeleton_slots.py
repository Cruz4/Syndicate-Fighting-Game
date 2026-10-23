"""Equip IllMask_10_Skeleton_Move_Slots onto ill Mask's canonical clips.

Folder names are Inkwraith lookup aliases. aliases.json / MOVE_MAPPING.csv
map them onto Sick Cough, Sole Check, Overhead Mic, etc.
"""
from __future__ import annotations

import json
import re
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
STUDIO = ROOT / "tools" / "sprite_studio"
PACK = (
    ROOT
    / "Characters"
    / "ChatGPT w Bible for characters and moveset"
    / "illMask_Chatgpt"
    / "IllMask_10_Skeleton_Move_Slots"
)
FID = "ill_mask"
ALIAS_KEYS = (
    "tag_slash",
    "drip_trip",
    "paste_up_pounce",
    "wildstyle_rise",
    "wallfade",
    "fresh_coat_counter",
    "whole_car",
    "blackbook_riot",
    "last_piece",
    "aerial_attack",
)

sys.path.insert(0, str(HERE))
sys.path.insert(0, str(STUDIO))

from engine import (  # noqa: E402
    add_frames,
    ensure_named_clip,
    load_fighter_raw,
    push_clip,
    revert_clip,
    set_ticks,
    smart_ticks,
    update_clip_meta,
)
from catalog import (  # noqa: E402
    draft_clip_dir,
    fighter_json_path,
    game_clip_dir,
    load_manifest,
    save_json,
    save_manifest,
    touch_live,
)


def _natural(p: Path) -> list:
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", p.name)]


def pngs_for(folder: Path, names: list | None = None) -> list[Path]:
    ordered: list[Path] = []
    for name in names or []:
        p = folder / str(name)
        if p.is_file():
            ordered.append(p)
    if ordered:
        return ordered
    found = [
        p
        for p in folder.glob("*.png")
        if p.is_file() and not p.name.startswith(".") and not p.stem.lower().endswith("_n")
    ]
    return sorted(found, key=_natural)


def timing_for(raw: dict, clip: str) -> tuple[int | None, int | None, int | None]:
    for bag in (raw.get("specials") or [], (raw.get("normals") or {}).values()):
        rows = bag if isinstance(bag, list) else [bag]
        for row in rows:
            if not isinstance(row, dict):
                continue
            if str(row.get("clip") or "") != clip:
                continue
            su, ac, rc = row.get("startup"), row.get("active"), row.get("recovery")
            if su is not None or ac is not None or rc is not None:
                return (
                    int(su) if su is not None else None,
                    int(ac) if ac is not None else None,
                    int(rc) if rc is not None else None,
                )
    return None, None, None


def load_jobs() -> list[dict]:
    aliases = json.loads((PACK / "aliases.json").read_text(encoding="utf-8"))
    jobs = []
    seen = set()
    for key, row in aliases.items():
        if not isinstance(row, dict):
            continue
        lookup = str(row.get("path") or key).strip()
        if not lookup or lookup != lookup.lower() or lookup in seen:
            continue
        dest = str(row.get("source_clip") or "").strip()
        if not dest:
            continue
        seen.add(lookup)
        jobs.append(
            {
                "lookup": lookup,
                "dest": dest,
                "name": str(row.get("ill_mask_move") or dest),
                "folder": PACK / lookup,
                "kind": "clip",
                "frame_pattern": row.get("frame_pattern"),
            }
        )
    fx_root = PACK / "_effects"
    if fx_root.is_dir():
        for folder in sorted(fx_root.iterdir()):
            if not folder.is_dir():
                continue
            dest = folder.name
            meta = {}
            cj = folder / "clip.json"
            if cj.is_file():
                try:
                    meta = json.loads(cj.read_text(encoding="utf-8"))
                except json.JSONDecodeError:
                    meta = {}
            jobs.append(
                {
                    "lookup": dest,
                    "dest": str(meta.get("source_clip") or dest),
                    "name": str(meta.get("name") or dest.replace("_", " ").title()),
                    "folder": folder,
                    "kind": "fx",
                    "frames": meta.get("frames"),
                }
            )
    return jobs


def place(job: dict, raw: dict) -> int:
    folder: Path = job["folder"]
    dest = job["dest"]
    kind = job["kind"]
    pngs = pngs_for(folder, job.get("frames"))
    if not pngs:
        print("skip (no pngs)", job["lookup"], "->", dest)
        return 0
    if ensure_named_clip(FID, dest, kind, False, job["name"]) is None:
        print("skip (blocked)", job["lookup"], "->", dest)
        return 0
    images = [(p.name, p.read_bytes()) for p in pngs]
    entry = add_frames(FID, dest, images, kind=kind, mode="replace", commit=False)
    n = int(entry.get("_added") or len(pngs))
    su, ac, rc = timing_for(raw, dest)
    ticks = smart_ticks(n, startup=su, active=ac, recovery=rc, loop=False, cls="quick")
    set_ticks(FID, dest, ticks, kind=kind, commit=False)
    update_clip_meta(
        FID,
        dest,
        {
            "loop": False,
            "label": job["name"],
            "desc": "%s (equipped from skeleton slot %s)" % (job["name"], job["lookup"]),
            "group": "fx" if kind == "fx" else "",
        },
        kind=kind,
        commit=False,
    )
    pushed = push_clip(FID, dest, kind=kind, live=False)
    print("equipped", job["lookup"], "->", kind, dest, "(", job["name"], ")", pushed.get("frames"), "cels")
    return 1


def drop_alias(clip: str, kind: str = "clip") -> None:
    raw = load_fighter_raw(FID) or {}
    bag_key = "fx" if kind == "fx" else "clips"
    bag = raw.get(bag_key) or {}
    if clip in bag:
        bag.pop(clip, None)
        raw[bag_key] = bag
        path = fighter_json_path(FID)
        if path:
            save_json(path, raw)
    try:
        revert_clip(FID, clip, kind)
    except Exception:
        manifest = load_manifest(FID)
        bucket = "fx" if kind == "fx" else "clips"
        if clip in (manifest.get(bucket) or {}):
            del manifest[bucket][clip]
            manifest["_drop_clips"] = [clip]
            save_manifest(FID, manifest)
    for folder in (game_clip_dir(FID, clip, kind), draft_clip_dir(FID, clip, kind)):
        if folder.is_dir():
            shutil.rmtree(folder, ignore_errors=True)


def main() -> int:
    if not PACK.is_dir():
        raise SystemExit("Pack not found: %s" % PACK)
    raw = load_fighter_raw(FID) or {}
    done = 0
    for job in load_jobs():
        done += place(job, raw)
    for clip in ALIAS_KEYS:
        drop_alias(clip, "clip")
        print("removed alias slot", clip)
    touch_live([FID])
    print("equipped", done, "canonical ill Mask slots from skeleton pack")
    return 0 if done else 2


if __name__ == "__main__":
    raise SystemExit(main())
