"""Regen marks: whole moves flagged for regeneration, across every fighter.

Stored in workspace/regen_marks.json so marks survive fighter switches,
clip rewrites, pushes, and studio restarts.
"""
from __future__ import annotations

import json
import os
import threading
from datetime import datetime, timezone

from catalog import WORK, build_fighter

MARKS_PATH = WORK / "regen_marks.json"
EXPORT_PATH = WORK / "regen_export.md"
_LOCK = threading.Lock()


def _now() -> str:
    return datetime.now(timezone.utc).astimezone().isoformat(timespec="seconds")


def _blank() -> dict:
    return {"version": 1, "fighters": {}}


def _read() -> dict:
    try:
        data = json.loads(MARKS_PATH.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return _blank()
    if not isinstance(data, dict) or not isinstance(data.get("fighters"), dict):
        return _blank()
    return data


def _write(data: dict) -> None:
    MARKS_PATH.parent.mkdir(parents=True, exist_ok=True)
    tmp = MARKS_PATH.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp, MARKS_PATH)


def _count(data: dict) -> int:
    return sum(len((f or {}).get("clips") or {}) for f in data["fighters"].values())


def _out(data: dict, **extra) -> dict:
    out = {"ok": True, "marks": data, "count": _count(data)}
    out.update(extra)
    return out


def load_marks() -> dict:
    with _LOCK:
        return _out(_read())


def toggle_mark(fighter: str, clip: str, kind: str = "clip", label: str = "", note: str = "", on=None) -> dict:
    fighter = str(fighter or "").strip()
    clip = str(clip or "").strip()
    if not fighter or not clip:
        raise ValueError("Pick a fighter and a move first.")
    with _LOCK:
        data = _read()
        row = data["fighters"].setdefault(fighter, {"clips": {}})
        clips = row.setdefault("clips", {})
        want = (clip not in clips) if on is None else bool(on)
        if want:
            prev = clips.get(clip) or {}
            clips[clip] = {
                "kind": str(kind or prev.get("kind") or "clip"),
                "label": str(label or prev.get("label") or clip),
                "marked_at": prev.get("marked_at") or _now(),
                "note": str(note if note else prev.get("note") or ""),
            }
        else:
            clips.pop(clip, None)
        if not clips:
            data["fighters"].pop(fighter, None)
        _write(data)
        return _out(data, fighter=fighter, clip=clip, marked=want)


def clear_marks(fighter: str = "") -> dict:
    with _LOCK:
        data = _read()
        if fighter:
            data["fighters"].pop(str(fighter), None)
        else:
            data["fighters"] = {}
        _write(data)
        return _out(data)


def _slot_index(fid: str) -> tuple[str, dict, dict]:
    try:
        info = build_fighter(fid)
    except Exception:  # noqa: BLE001 - export must still work for odd fighters
        return fid.replace("_", " ").title(), {}, {}
    idx = {}
    for g in info.get("groups") or []:
        for s in g.get("slots") or []:
            idx[str(s.get("id"))] = dict(s, group=g.get("label") or g.get("id") or "")
    return str(info.get("name") or fid), idx, info


def export_brief() -> tuple[str, int]:
    with _LOCK:
        data = _read()
    total = _count(data)
    lines = [
        "# Sprite regen request — Syndicate Fighting Game",
        f"Generated: {_now()}",
        f"Moves to redo: {total} across {len(data['fighters'])} fighter(s)",
        "",
        "## Instructions for the regenerating assistant",
        "",
        "Every move listed below was checked in Sprite Studio and marked for regen. "
        "Redo each listed move as a complete animation, all in one pass.",
        "",
        "- Regenerate the FULL move (every cel) for each listed clip, not just one frame.",
        "- Nothing cut off: keep the whole fighter on-canvas in every cel. No clipped heads, hands, feet, limbs, weapons, hair, or effects at the frame edge.",
        "- No repeated cels: each frame must be its own distinct pose. Do not copy, ghost, or smear the previous or next frame into a cel, and do not repeat a pose that belongs to a different cel.",
        "- Read clearly as the named move: startup → active (the hit) → recovery, in order.",
        "- Match that fighter's existing art style, proportions, outfit, palette, and line weight, with the same scale as their other moves.",
        "- Same canvas and grounding as the project: one transparent PNG per cel at the canvas size listed for that fighter, feet on that fighter's ground origin unless the move is airborne.",
        "- Aim for the listed cel count (the 'plan' number) unless the move clearly needs more or fewer.",
        "- Name files <clip_id>_00.png, <clip_id>_01.png, … in play order, one folder (or zip) per fighter, so they drop straight back into Sprite Studio.",
        "- Walk / run legs (walk_forward, walk_backward, run): real alternating gait — contact, compression, passing, push-off on EACH leg. Never freeze one leg forward for the whole clip. Back walk keeps facing the opponent while the legs still cycle. Studio playback for these three is 0.25x after import.",
        "- FX clips (_sig / _plate / projectiles) must be illustrated effect sprites with texture, depth, materials and light (bar: ill Mask Fire plates, Tidal Captain lava-lamp finisher). Never a pile of flat colored shapes or geometry blobs.",
        "- Body vs FX: body cels show only the pose, hands and held props. Energy, beams, projectiles, auras, blasts and summoned creatures go ONLY on the FX clip. Never draw the same effect on both.",
        "- FX placement: draw each effect born at its socket (hand / mouth / floor arc for sweeps / floor / around the body for self-buffs) and keep the whole effect inside its canvas in every frame (no cutoff). Moves tagged (Self buff) get an aura that wraps the fighter.",
        "",
    ]
    for fid in sorted(data["fighters"], key=str.lower):
        clips = (data["fighters"][fid] or {}).get("clips") or {}
        if not clips:
            continue
        name, idx, info = _slot_index(fid)
        lines.append(f"## {name} (`{fid}`) — {len(clips)} move(s)")
        cw, ch = (info.get("canvas") or [512, 512])[:2]
        ox, oy = (info.get("origin") or [256, 430])[:2]
        lines.append(f"Canvas {cw}×{ch}, ground origin ({ox}, {oy}).")
        lines.append("")
        for cid in sorted(clips, key=lambda c: clips[c].get("marked_at") or ""):
            mark = clips[cid]
            slot = idx.get(cid) or {}
            label = slot.get("label") or mark.get("label") or cid
            bits = [f"kind: {slot.get('kind') or mark.get('kind') or 'clip'}"]
            if slot.get("group"):
                bits.append(f"group: {slot['group']}")
            cmd = slot.get("command") or slot.get("input")
            if cmd:
                bits.append(f"input: {cmd}")
            if slot:
                cels = int(slot.get("cels") or 0)
                plan = int(slot.get("budget") or 0)
                bits.append(f"now {cels} cel(s)" + (f", plan {plan}" if plan else ""))
            if slot.get("loop"):
                bits.append("loops")
            lines.append(f"- **{label}** — clip `{cid}` ({'; '.join(bits)})")
            if slot.get("desc"):
                lines.append(f"  - Move: {slot['desc']}")
            if mark.get("note"):
                lines.append(f"  - Note: {mark['note']}")
            lines.append(f"  - Marked: {mark.get('marked_at') or '—'}")
        lines.append("")
    if not total:
        lines.append("_No moves are marked for regen yet._")
        lines.append("")
    text = "\n".join(lines)
    try:
        EXPORT_PATH.write_text(text, encoding="utf-8")
    except OSError:
        pass
    return text, total
