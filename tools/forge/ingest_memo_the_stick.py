"""Install Memo The Stick from the RAM skeleton pack.

Folder names copy Nocturne's unique clips. Art lands on Memo's own
specials so Studio and the other pass do not see Fang Slash / Vamp Kick.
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
    / "RamtheMemory_Chatgpt"
)
FID = "memo_the_stick"
LOOPS = {
    "idle",
    "select",
    "walk_forward",
    "walk_backward",
    "run",
    "crouch",
    "stand_block",
    "crouch_block",
    "charge",
    "air_tumble",
}

# skeleton folder -> Memo clip, display name, command, tier, kind, air_only
SPECIAL_MAP = {
    "fang_slash": ("dimm_slash", "DIMM Slash", "236L", "regular", "strike", False),
    "shadow_step": ("cache_dash", "Cache Dash", "236M", "regular", "dash", False),
    "vamp_kick": ("pin_dive", "Pin Dive", "214K", "regular", "divekick", True),
    "goth_uppercut": ("stack_rise", "Stack Rise", "623H", "regular", "rising", False),
    "mist_displace": ("page_fault", "Page Fault", "22M", "regular", "teleport", True),
    "low_spikes": ("gold_pins", "Gold Pins", "214L", "regular", "projectile", False),
    "rage_subgenre": ("overclock", "Overclock", "236236L", "super", "buff", False),
    "crimson_stage": ("bus_storm", "Bus Storm", "214214L", "super", "projectile", False),
    "the_narcissist": ("total_recall", "TOTAL RECALL", "236236H", "finisher", "strike", False),
}

sys.path.insert(0, str(HERE))
sys.path.insert(0, str(STUDIO))

from engine import (  # noqa: E402
    _touch_roster,
    add_frames,
    create_character,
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
    invalidate_unique_clip_owners,
)


def _natural(p: Path) -> list:
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", p.name)]


def pngs_for(folder: Path) -> list[Path]:
    found = [
        p
        for p in folder.glob("*.png")
        if p.is_file() and not p.name.startswith(".") and not p.stem.lower().endswith("_n")
    ]
    return sorted(found, key=_natural)


def dest_for(folder_name: str) -> tuple[str, str]:
    if folder_name in SPECIAL_MAP:
        clip, name = SPECIAL_MAP[folder_name][:2]
        return clip, name
    return folder_name, folder_name.replace("_", " ").title()


def ensure_fighter() -> dict:
    raw = load_fighter_raw(FID) or {}
    if raw.get("id") == FID and raw.get("clips") is not None:
        return raw
    return create_character(
        {
            "id": FID,
            "name": "Memo The Stick",
            "identity": "Living RAM-stick robot",
            "archetype": "Memory rushdown",
            "appearance": (
                "Black rectangular RAM-module torso with gold edge contacts, "
                "gold-trimmed box head, one slit eye, cyan-steel arms and pointed silver feet."
            ),
            "stats": {"STR": 2, "SPD": 5, "DEF": 2, "TECH": 5},
        }
    )


def drop_alias(clip: str) -> None:
    raw = load_fighter_raw(FID) or {}
    bag = raw.get("clips") or {}
    if clip in bag:
        bag.pop(clip, None)
        raw["clips"] = bag
        path = fighter_json_path(FID)
        if path:
            save_json(path, raw)
    try:
        revert_clip(FID, clip, "clip")
    except Exception:
        manifest = load_manifest(FID)
        if clip in (manifest.get("clips") or {}):
            del manifest["clips"][clip]
            manifest["_drop_clips"] = [clip]
            save_manifest(FID, manifest)
    for folder in (game_clip_dir(FID, clip, "clip"), draft_clip_dir(FID, clip, "clip")):
        if folder.is_dir():
            shutil.rmtree(folder, ignore_errors=True)


def write_kit() -> None:
    raw = load_fighter_raw(FID) or {}
    raw["id"] = FID
    raw["name"] = "Memo The Stick"
    raw["identity"] = "Living RAM-stick robot"
    raw["archetype"] = "Memory rushdown"
    raw["play_class"] = "Rushdown"
    raw["appearance"] = (
        "Black rectangular RAM-module torso with gold edge contacts, "
        "gold-trimmed box head, one slit eye, cyan-steel arms and pointed silver feet."
    )
    raw["stats"] = {"STR": 2, "SPD": 5, "DEF": 2, "TECH": 5}
    raw["specials"] = [
        {
            "clip": dest,
            "name": name,
            "command": command,
            "tier": tier,
            "kind": kind,
            "air_only": air,
        }
        for dest, name, command, tier, kind, air in SPECIAL_MAP.values()
    ]
    nocturne = load_fighter_raw("nocturne") or {}
    if nocturne.get("normals"):
        raw["normals"] = json.loads(json.dumps(nocturne["normals"]))
    path = fighter_json_path(FID)
    if path:
        save_json(path, raw)
    _touch_roster(raw)


def main() -> int:
    if not PACK.is_dir():
        raise SystemExit("Pack not found: %s" % PACK)
    ensure_fighter()
    raw = load_fighter_raw(FID) or {}
    done = 0
    for folder in sorted([p for p in PACK.iterdir() if p.is_dir()], key=lambda p: p.name):
        lookup = folder.name.strip()
        dest, name = dest_for(lookup)
        pngs = pngs_for(folder)
        if not pngs:
            print("skip (no pngs)", lookup)
            continue
        if ensure_named_clip(FID, dest, "clip", lookup in LOOPS, name) is None:
            print("skip (blocked)", lookup, "->", dest)
            continue
        images = [(p.name, p.read_bytes()) for p in pngs]
        entry = add_frames(FID, dest, images, kind="clip", mode="replace", commit=False)
        n = int(entry.get("_added") or len(pngs))
        loop = lookup in LOOPS
        ticks = smart_ticks(n, loop=loop, cls="loco_idle" if loop else "quick")
        set_ticks(FID, dest, ticks, kind="clip", commit=False)
        update_clip_meta(
            FID,
            dest,
            {"loop": loop, "label": name, "desc": "%s (from skeleton slot %s)" % (name, lookup)},
            kind="clip",
            commit=False,
        )
        pushed = push_clip(FID, dest, kind="clip", live=False)
        print("equipped", lookup, "->", dest, "(", name, ")", pushed.get("frames"), "cels")
        done += 1
    write_kit()
    for alias in SPECIAL_MAP:
        drop_alias(alias)
        print("removed nocturne alias", alias)
    invalidate_unique_clip_owners()
    touch_live([FID])
    print("installed", done, "Memo The Stick actions")
    return 0 if done else 2


if __name__ == "__main__":
    raise SystemExit(main())
