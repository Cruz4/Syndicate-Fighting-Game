"""Commission mold.

The factory mold draws pictures itself. This mold does not. It turns a
character request into an order another image model can follow, then takes
the zip (or loose PNGs) back, keeps every move in a staging bay, and only
writes the game files after each move has been looked at.
"""
from __future__ import annotations

import json
import re
import shutil
import threading
import zipfile
from pathlib import Path

import catalog
import classify
import pack
import policy
import register

_LOCK = threading.Lock()
_MAX_FILES = 4000
_MAX_UNCOMPRESSED = 2_000_000_000
_MAX_PNG = 40_000_000

_LOCOMOTION = {
    "idle", "select", "walk_forward", "walk_backward", "run", "crouch",
    "jump", "jump_forward", "jump_backward", "dash", "charge", "teleport",
}
_STRIKES = {
    "light_quick", "light_b", "light_c", "elbow", "heavy_b", "heavy_normal",
    "crouch_light", "low_sweep", "crouch_heavy", "uppercut", "throw",
}
_AIR = {
    "air_l", "air_m", "air_h", "air_k", "air_hit_light", "air_hit_heavy",
    "air_tumble", "air_parry", "thrown_up",
}
_DEFENSE = {
    "stand_block", "crouch_block", "counter_parry", "parry_stun",
    "light_hit_reaction", "heavy_hit_reaction", "knockout", "grabbed", "thrown",
}
_SYSTEM = {"chase", "crash", "exchange", "reflect", "surge"}

_GROUP_TITLE = {
    "locomotion": "Stance and movement",
    "strikes": "Standing and crouching strikes",
    "air": "Air moves and air reactions",
    "defense": "Guard, hit reactions, knockout",
    "system": "System moves",
    "specials": "Specials, supers, and the finisher",
}

_LABELS = {
    "idle": "Idle", "select": "Select pose", "walk_forward": "Walk forward",
    "walk_backward": "Walk back", "run": "Run", "crouch": "Crouch",
    "jump": "Neutral jump", "jump_forward": "Jump forward", "jump_backward": "Jump back",
    "dash": "Dash", "charge": "Charge", "teleport": "Teleport",
    "counter_parry": "Parry", "light_quick": "Jab", "light_b": "Cross",
    "light_c": "Hook", "elbow": "Elbow", "heavy_b": "Kick", "heavy_normal": "Heavy",
    "crouch_light": "Crouch jab", "low_sweep": "Sweep", "crouch_heavy": "Crouch heavy",
    "uppercut": "Uppercut", "air_l": "Air jab", "air_m": "Air medium",
    "air_h": "Air heavy", "air_k": "Air kick", "stand_block": "Stand block",
    "crouch_block": "Crouch block", "light_hit_reaction": "Light hit",
    "heavy_hit_reaction": "Heavy hit", "knockout": "Knockout",
    "air_hit_light": "Air hit", "air_hit_heavy": "Air launch", "air_tumble": "Air tumble",
    "throw": "Throw", "grabbed": "Grabbed", "thrown": "Thrown", "thrown_up": "Thrown up",
    "air_parry": "Air parry", "parry_stun": "Parry stun", "chase": "Chase",
    "crash": "Crash grab", "exchange": "Exchange", "reflect": "Reflect", "surge": "Surge",
}


def create(storage: Path, body: dict) -> dict:
    name = str(body.get("display_name") or "").strip()
    concept = str(body.get("concept") or "").strip()
    fight = str(body.get("fight") or "").strip()
    template_id = str(body.get("template_id") or "").strip()
    if not (1 <= len(name) <= 48):
        raise ValueError("Name must be 1 to 48 characters.")
    if not (10 <= len(concept) <= 1000):
        raise ValueError("Describe the fighter in 10 to 1000 characters.")
    if len(fight) > 600:
        raise ValueError("Keep the fighting notes to 600 characters.")
    allowed = catalog.allowlist()
    if template_id not in allowed:
        raise ValueError("Pick a fighting style.")
    palette = _palette(body.get("palette"))
    blocked = policy.local_block("%s\n%s\n%s" % (name, concept, fight))
    if blocked:
        raise ValueError("That description is not allowed (%s)." % blocked)
    template = catalog.load_fighter(template_id)
    row = _style_row(template_id)
    with _LOCK:
        fid = _fresh_id(storage, name)
        seeded = pack.blank_from(template, fid, name, concept, allowed[template_id], template_id, None)
        stats = classify.roll_stats(row, fid) if row else seeded.get("stats") or {}
        kit = _kit(name, concept, fight, template)
        moves = _moves(template, kit)
        job = {
            "id": fid,
            "mold": "commission",
            "display_name": name,
            "concept": concept,
            "fight": fight,
            "palette": palette,
            "template_id": template_id,
            "play_class": allowed[template_id],
            "class_blurb": str((row or {}).get("blurb") or ""),
            "stats": stats,
            "specials": seeded.get("specials") or [],
            "moves": moves,
            "kit_summary": _kit_summary(kit),
            "zip_name": "%s_sprites.zip" % fid,
            "staged": {},
            "seen": [],
            "kept": {},
            "in_game": [],
            "warnings": [],
            "unmatched": [],
            "scale": None,
            "state": "brief",
            "message": "The order is ready. Copy it to the other model, then bring the zip back.",
        }
        job["prompt"] = build_prompt(job)
        _save(storage, job)
        return public(job)


def open_drop(storage: Path, body: dict | None = None) -> dict:
    """A fighter slot with no interview. Pictures come first. The name can wait."""
    body = body or {}
    name = str(body.get("display_name") or "").strip()
    if name and not (1 <= len(name) <= 48):
        raise ValueError("Name must be 1 to 48 characters.")
    if name:
        blocked = policy.local_block(name)
        if blocked:
            raise ValueError("That name is not allowed (%s)." % blocked)
    allowed = catalog.allowlist()
    template_id = str(body.get("template_id") or "").strip()
    if template_id not in allowed:
        template_id = next(iter(allowed))
    template = catalog.load_fighter(template_id)
    row = _style_row(template_id)
    with _LOCK:
        fid = _fresh_id(storage, name or "upload")
        job = {
            "id": fid,
            "mold": "drop",
            "display_name": name,
            "concept": "Uploaded sprite pack.",
            "fight": "",
            "palette": [],
            "template_id": template_id,
            "play_class": allowed[template_id],
            "class_blurb": str((row or {}).get("blurb") or ""),
            "stats": classify.roll_stats(row, fid) if row else {},
            "specials": [],
            "moves": _moves(template, {}),
            "kit_summary": "",
            "zip_name": "%s_sprites.zip" % fid,
            "staged": {},
            "seen": [],
            "kept": {},
            "in_game": [],
            "warnings": [],
            "unmatched": [],
            "scale": None,
            "state": "intake",
            "message": "Upload a zip, a folder, or the PNGs. Name the fighter whenever you want.",
            "prompt": "",
        }
        _save(storage, job)
        return public(job)


def rename(storage: Path, job_id: str, name: str) -> dict:
    name = str(name or "").strip()
    if not (1 <= len(name) <= 48):
        raise ValueError("Name must be 1 to 48 characters.")
    blocked = policy.local_block(name)
    if blocked:
        raise ValueError("That name is not allowed (%s)." % blocked)
    with _LOCK:
        job = _load(storage, job_id)
        job["display_name"] = name
        path = storage / "forge" / "fighters" / job["id"] / "fighter.json"
        if path.is_file():
            doc = json.loads(path.read_text(encoding="utf-8"))
            doc["name"] = name
            pack.write_public(storage, job["id"], doc)
        job["message"] = "Name is %s." % name
        _save(storage, job)
        return public(job)


def update_brief(storage: Path, job_id: str, body: dict) -> dict:
    with _LOCK:
        job = _load(storage, job_id)
        name = str(body.get("display_name") or job["display_name"]).strip()
        concept = str(body.get("concept") or job["concept"]).strip()
        fight = str(body.get("fight") if "fight" in body else job.get("fight") or "").strip()
        template_id = str(body.get("template_id") or job["template_id"]).strip()
        if not (1 <= len(name) <= 48):
            raise ValueError("Name must be 1 to 48 characters.")
        if not (10 <= len(concept) <= 1000):
            raise ValueError("Describe the fighter in 10 to 1000 characters.")
        if len(fight) > 600:
            raise ValueError("Keep the fighting notes to 600 characters.")
        allowed = catalog.allowlist()
        if template_id not in allowed:
            raise ValueError("Pick a fighting style.")
        blocked = policy.local_block("%s\n%s\n%s" % (name, concept, fight))
        if blocked:
            raise ValueError("That description is not allowed (%s)." % blocked)
        palette = _palette(body.get("palette") or job.get("palette"))
        template = catalog.load_fighter(template_id)
        row = _style_row(template_id)
        kit = _kit(name, concept, fight, template)
        if template_id != job.get("template_id"):
            seeded = pack.blank_from(template, job["id"], name, concept, allowed[template_id], template_id, None)
            job["specials"] = seeded.get("specials") or []
            job["stats"] = classify.roll_stats(row, job["id"]) if row else job.get("stats") or {}
            job["staged"] = {}
            job["seen"] = []
            job["kept"] = {}
            job["in_game"] = []
            job["warnings"] = []
            job["unmatched"] = []
            _wipe_stage(storage, job["id"])
        job["moves"] = _moves(template, kit)
        job["display_name"] = name
        job["concept"] = concept
        job["fight"] = fight
        job["palette"] = palette
        job["template_id"] = template_id
        job["play_class"] = allowed[template_id]
        job["class_blurb"] = str((row or {}).get("blurb") or "")
        job["kit_summary"] = _kit_summary(kit)
        job["prompt"] = build_prompt(job)
        job["state"] = "brief" if not _staged_keys(job) else "review"
        job["message"] = "The order matches this write-up. Pictures already staged are still here."
        _save(storage, job)
        return public(job)


def get(storage: Path, job_id: str) -> dict:
    with _LOCK:
        return public(_load(storage, job_id))


def ingest(storage: Path, job_id: str, paths: list[str], kind: str) -> dict:
    kind = kind if kind in ("zip", "images", "folder") else ""
    if not kind:
        raise ValueError("Upload a zip, a folder, or PNG files.")
    if not paths:
        raise ValueError("Choose a file first.")
    sources = [_checked_path(p, kind) for p in paths]
    with _LOCK:
        job = _load(storage, job_id)
        known = {m["key"] for m in job.get("moves") or []}
        work = _dir(storage, job_id) / "_incoming"
        if work.exists():
            shutil.rmtree(work, ignore_errors=True)
        work.mkdir(parents=True, exist_ok=True)
        try:
            if kind == "zip":
                _extract_zip(sources[0], work)
                grouped, unmatched = _scan_tree(work, known)
                _wipe_stage(storage, job_id)
                job["staged"] = {}
                job["seen"] = []
                job["kept"] = {}
                job["in_game"] = []
            elif kind == "folder":
                grouped, unmatched = _scan_tree(sources[0], known)
                _wipe_stage(storage, job_id)
                job["staged"] = {}
                job["seen"] = []
                job["kept"] = {}
                job["in_game"] = []
            else:
                grouped, unmatched = _scan_loose(sources, known)
                job["seen"] = [key for key in (job.get("seen") or []) if key not in grouped]
                job["in_game"] = [key for key in (job.get("in_game") or []) if key not in grouped]
                kept = dict(job.get("kept") or {})
                for key in grouped:
                    kept.pop(key, None)
                job["kept"] = kept
            warnings: list[str] = []
            staged = dict(job.get("staged") or {})
            expected = {m["key"]: int(m["cels"]) for m in job.get("moves") or []}
            stage_root = _dir(storage, job_id) / "staged"
            for key, items in grouped.items():
                items.sort(key=lambda row: (row[0], row[1].name.lower()))
                indexes = [i for i, _ in items]
                if len(indexes) != len(set(indexes)):
                    warnings.append("%s: two files share a number. Both are kept, in name order." % key)
                if indexes and indexes != list(range(min(indexes), max(indexes) + 1)):
                    warnings.append("%s: the numbers skip. They will play in numeric order." % key)
                want = expected.get(key, 0)
                if want and len(items) != want:
                    warnings.append("%s: got %d drawings, the order asked for %d." % (key, len(items), want))
                dest = stage_root / key
                if dest.exists():
                    shutil.rmtree(dest, ignore_errors=True)
                dest.mkdir(parents=True, exist_ok=True)
                frames = []
                for n, (_idx, src) in enumerate(items):
                    out = dest / ("%02d.png" % n)
                    shutil.copyfile(src, out)
                    frames.append(_user(storage, out))
                staged[key] = frames
            job["staged"] = staged
            job["unmatched"] = unmatched[:40]
            job["warnings"] = warnings[:40]
            if unmatched:
                warnings_note = " %d file(s) did not match a move." % len(unmatched)
            else:
                warnings_note = ""
            got = len(grouped)
            job["state"] = "review" if _staged_keys(job) else job.get("state") or "brief"
            job["message"] = "Staged %d move(s).%s Preview each one before it joins the game." % (got, warnings_note)
            if got == 0:
                job["message"] = "Nothing in that upload matched a move folder or a clip_00.png name."
            _save(storage, job)
            return public(job)
        finally:
            shutil.rmtree(work, ignore_errors=True)


def mark_seen(storage: Path, job_id: str, clip: str) -> dict:
    clip = str(clip or "")
    with _LOCK:
        job = _load(storage, job_id)
        if clip not in {m["key"] for m in job.get("moves") or []}:
            raise ValueError("Unknown move.")
        seen = list(job.get("seen") or [])
        if clip not in seen:
            seen.append(clip)
        job["seen"] = seen
        _save(storage, job)
        return public(job)


def set_kept(storage: Path, job_id: str, clip: str, keep: bool) -> dict:
    clip = str(clip or "")
    with _LOCK:
        job = _load(storage, job_id)
        if clip not in {m["key"] for m in job.get("moves") or []}:
            raise ValueError("Unknown move.")
        kept = dict(job.get("kept") or {})
        kept[clip] = bool(keep)
        job["kept"] = kept
        _save(storage, job)
        return public(job)


def commit_clips(storage: Path, job_id: str, clips: list[str]) -> dict:
    wanted = [str(c) for c in clips if str(c)]
    if not wanted:
        raise ValueError("Pick a move to add.")
    with _LOCK:
        job = _load(storage, job_id)
        return public(_commit(storage, job, wanted, require_all_seen=False))


def commit_kept(storage: Path, job_id: str) -> dict:
    with _LOCK:
        job = _load(storage, job_id)
        staged = _staged_keys(job)
        if not staged:
            raise ValueError("Upload pictures before adding anyone to the game.")
        unseen = [key for key in staged if key not in set(job.get("seen") or [])]
        if unseen:
            names = ", ".join(unseen[:8])
            raise ValueError("Preview every uploaded move first. Still closed: %s." % names)
        wanted = [key for key in staged if _is_kept(job, key)]
        if not wanted:
            raise ValueError("Keep at least one move.")
        return public(_commit(storage, job, wanted, require_all_seen=True))


def build_prompt(job: dict) -> str:
    fid = job["id"]
    zip_name = job.get("zip_name") or ("%s_sprites.zip" % fid)
    moves = list(job.get("moves") or [])
    by_group: dict[str, list[dict]] = {}
    for move in moves:
        by_group.setdefault(str(move.get("group") or "strikes"), []).append(move)
    lines = [
        "# Syndicate sprite pack order",
        "",
        "You are drawing a complete 2D fighting-game sprite pack for the game Syndicate.",
        "The game will not read your chat. It only receives the files. If a folder name is wrong, that move never appears.",
        "Do the pack. Do not substitute concept art, a turnaround, a comic page, or a contact sheet.",
        "",
        "## What you send back",
        "",
        "Preferred: one zip file named `%s`." % zip_name,
        "",
        "Inside it, one folder per move. The folder name is the clip id in this order, exactly.",
        "Each folder contains only that move, one pose per PNG:",
        "",
        "```",
        "%s/" % fid,
        "  idle/00.png",
        "  idle/01.png",
        "  walk_forward/00.png",
        "  light_quick/00.png",
        "```",
        "",
        "The wrapper folder may be omitted. `idle/00.png` at the root of the zip is correct. A second pose inside `idle.png` is not.",
        "",
        "Every PNG:",
        "- 512×512, real PNG",
        "- Transparent background. Pixels outside the figure are alpha 0. No checkerboard, floor, shadow blob, frame, HUD, text, or watermark.",
        "- Exactly one figure, exactly one pose. Do not overlap a second copy, a ghost, a smear, or the next cel.",
        "- Face right. Side view. No opponent.",
        "- Shared ground line: the soles sit at x = 256, y = 430. Standing height is about 320 pixels, so the crown of the idle pose sits near y = 110.",
        "- Do not recenter and do not rescale between poses. A crouch is shorter. An airborne move's feet leave y = 430. The body does not grow.",
        "- Draw the cels in order. Startup (gather, no contact), then the hit pose, then recovery back to guard. The number of files is the number of drawings. It is not the move's length in the game.",
        "",
        "Number files `00.png`, `01.png`, `02.png`, with no gaps, starting at 00. Two digits.",
        "",
        "If you cannot attach a zip, send the PNGs one by one. Name each file `clipid_NN.png`, for example `idle_00.png`, `idle_01.png`, `light_quick_00.png`. Same counts. The zip is still what we want.",
        "",
        "Do not invent moves. Do not rename a clip. Do not merge two moves into one folder.",
        "",
        "## Who this is",
        "",
        "Name: %s" % job.get("display_name", ""),
        "Fighter id (use this if you wrap the zip): %s" % fid,
        "Style: %s. %s" % (job.get("play_class", ""), job.get("class_blurb", "")),
        "Stats (game numbers, not a drawing instruction): STR %s / SPD %s / DEF %s / TECH %s"
        % (
            (job.get("stats") or {}).get("STR", "-"),
            (job.get("stats") or {}).get("SPD", "-"),
            (job.get("stats") or {}).get("DEF", "-"),
            (job.get("stats") or {}).get("TECH", "-"),
        ),
        "",
        "Identity and costume, keep this the same in every cel:",
        job.get("concept", ""),
        "",
    ]
    fight = str(job.get("fight") or "").strip()
    if fight:
        lines += ["How they fight, show this in the poses:", fight, ""]
    kit_text = str(job.get("kit_summary") or "").strip()
    if kit_text:
        lines += [
            "## Fight language (blown up from the short write-up)",
            "",
            "The text box is a drop of water. Every folder below is a specific animation for THIS fighter.",
            "Fill every slot. If they mentioned a prop in passing (a cup of coffee), it still gets a special.",
            "X / light punch is THEIR light punch — chamber, extend, their material on the hit, face, recover.",
            "The finisher is a planned last move, not a bigger jab.",
            "",
            kit_text,
            "",
        ]
    colors = job.get("palette") or []
    if colors:
        lines += [
            "Color hints only: %s. The costume description wins if they disagree." % ", ".join(colors),
            "",
        ]
    lines += [
        "Same face, same costume, same weapon, every file. Premium cel-shaded game art. Not a photo, not 3D render plastic.",
        "",
        "## Moves",
        "",
        "There are %d moves. Each block is one folder." % len(moves),
        "",
    ]
    for group in ("locomotion", "strikes", "air", "defense", "system", "specials"):
        rows = by_group.get(group) or []
        if not rows:
            continue
        lines.append("### %s" % _GROUP_TITLE[group])
        lines.append("")
        for move in rows:
            lines.extend(_move_block(move))
        lines.append("")
    lines += [
        "## Before you send it",
        "",
        "Check every clip id in this order. Each one is a folder. Each folder has its own PNG count, named from `00.png`.",
        "No sheet, no overlapping poses, no opponent, no background.",
        "Put the folders in `%s` and send that zip." % zip_name,
        "",
    ]
    return "\n".join(lines).strip() + "\n"


def public(job: dict) -> dict:
    staged = job.get("staged") or {}
    seen = set(job.get("seen") or [])
    in_game = set(job.get("in_game") or [])
    moves = []
    for move in job.get("moves") or []:
        key = move["key"]
        frames = list(staged.get(key) or [])
        moves.append({
            "key": key,
            "label": move.get("label") or key,
            "group": move.get("group") or "",
            "cels": int(move.get("cels") or 0),
            "command": move.get("command") or "",
            "action": move.get("action") or "",
            "plan": list(move.get("plan") or []),
            "frames": frames,
            "staged": len(frames),
            "seen": key in seen,
            "kept": _is_kept(job, key),
            "in_game": key in in_game,
        })
    return {
        "id": job["id"],
        "mold": job.get("mold") or "commission",
        "display_name": job.get("display_name", ""),
        "concept": job.get("concept", ""),
        "fight": job.get("fight", ""),
        "palette": job.get("palette") or [],
        "template_id": job.get("template_id", ""),
        "play_class": job.get("play_class", ""),
        "class_blurb": job.get("class_blurb", ""),
        "stats": job.get("stats") or {},
        "zip_name": job.get("zip_name", ""),
        "prompt": job.get("prompt", ""),
        "kit_summary": job.get("kit_summary", ""),
        "state": job.get("state", "brief"),
        "message": job.get("message", ""),
        "warnings": list(job.get("warnings") or []),
        "unmatched": list(job.get("unmatched") or []),
        "moves": moves,
        "staged_moves": len(_staged_keys(job)),
        "seen_moves": len(seen),
        "in_game": sorted(in_game),
    }


def _commit(storage: Path, job: dict, clips: list[str], require_all_seen: bool) -> dict:
    known = {m["key"]: m for m in job.get("moves") or []}
    staged = job.get("staged") or {}
    seen = set(job.get("seen") or [])
    if require_all_seen:
        unseen = [key for key in _staged_keys(job) if key not in seen]
        if unseen:
            raise ValueError("Preview every uploaded move first. Still closed: %s." % ", ".join(unseen[:8]))
    doc = _fighter_doc(storage, job)
    added = []
    notes = list(job.get("warnings") or [])
    scale = job.get("scale")
    for key in clips:
        if key not in known:
            raise ValueError("Unknown move.")
        frames = list(staged.get(key) or [])
        if not frames:
            raise ValueError("%s has no pictures." % key)
        if key not in seen:
            raise ValueError("Look at %s before adding it." % (known[key].get("label") or key))
        if not _is_kept(job, key):
            continue
        mode = "air" if catalog.mode_for(key) == "air" else "ground"
        placed_paths = []
        boxes = []
        dest_dir = storage / "forge" / "fighters" / job["id"] / "v1" / key
        if dest_dir.exists():
            for old in dest_dir.glob("*.png"):
                old.unlink()
        dest_dir.mkdir(parents=True, exist_ok=True)
        for n, user_path in enumerate(frames):
            src = _from_user(storage, user_path)
            if not src.is_file():
                raise ValueError("Missing staged picture for %s." % key)
            from PIL import Image

            im = Image.open(src).convert("RGBA")
            preplaced = _preplaced(im)
            if not preplaced:
                im = _knock(im)
                if scale is None and key == "idle":
                    scale = register.measure_scale(im)
                if scale is None:
                    im = register.fit_cel(im, mode, paper_white=False)
                    notes.append("%s cel %02d was fitted on its own. A 512 canvas with the feet on y = 430 keeps the set together." % (key, n))
                else:
                    im = register.place_clean(im, float(scale), mode)
            out = dest_dir / ("%02d.png" % n)
            im.save(out, format="PNG")
            placed_paths.append(pack.to_user(storage, out))
            boxes.append(register.measure_boxes(im))
        pack.set_clip_frames(doc, key, placed_paths, boxes)
        added.append(key)
    if scale is not None:
        job["scale"] = scale
    doc["scale"] = 1.0
    doc["size_locked"] = True
    doc["idle_top"] = 320
    if not added:
        raise ValueError("Keep at least one move.")
    in_game = list(job.get("in_game") or [])
    for key in added:
        if key not in in_game:
            in_game.append(key)
    job["in_game"] = in_game
    idle_frames = ((doc.get("clips") or {}).get("idle") or {}).get("frames") or []
    doc["playable"] = bool(idle_frames)
    doc["complete"] = False
    if idle_frames:
        pack.touch_portrait(doc, idle_frames[0])
    pack.write_public(storage, job["id"], doc)
    job["warnings"] = notes[:40]
    job["state"] = "in_game"
    if "idle" in added:
        job["message"] = "Added %d move(s). Idle is in, so this fighter can be picked." % len(added)
    else:
        job["message"] = "Added %d move(s). Idle is what puts them on the select screen." % len(added)
    _save(storage, job)
    return job


def _fighter_doc(storage: Path, job: dict) -> dict:
    path = storage / "forge" / "fighters" / job["id"] / "fighter.json"
    if path.is_file():
        return json.loads(path.read_text(encoding="utf-8"))
    template = catalog.load_fighter(job["template_id"])
    doc = pack.blank_from(
        template,
        job["id"],
        str(job.get("display_name") or "").strip() or "Untitled",
        job.get("concept") or "",
        job.get("play_class") or "",
        job["template_id"],
        job.get("stats"),
    )
    if job.get("specials"):
        doc["specials"] = job["specials"]
    if job.get("stats"):
        doc["stats"] = job["stats"]
    fight = str(job.get("fight") or "").strip()
    if fight:
        doc["appearance"] = ("%s %s" % (job.get("concept") or "", fight))[:800]
    return doc


def _kit(name: str, concept: str, fight: str, template: dict) -> dict:
    import fight_kit
    import policy

    return fight_kit.analyze(
        name, concept, fight, catalog.kept_specials(template), policy.load_config(),
    )


def _kit_summary(kit: dict) -> str:
    import fight_kit

    return fight_kit.summary(kit)


def _moves(template: dict, kit: dict | None = None) -> list[dict]:
    import clip_plan
    import fight_kit

    _play, full = catalog.build_queue(template)
    specials = {str(s.get("clip")): s for s in catalog.kept_specials(template)}
    kit = kit or {}
    out = []
    for key in full:
        spec = specials.get(key) or {}
        action = fight_kit.story(kit, key) if kit.get("clips") else catalog.action_for(template, key)
        if not action:
            action = catalog.action_for(template, key)
        count = int(catalog.cel_count(template, key))
        plan = []
        try:
            built = clip_plan.build(key, count, action)
            plan = [str(fr.get("visual_beat") or "") for fr in (built.get("frames") or [])]
        except Exception:
            plan = []
        out.append({
            "key": key,
            "label": str(
                fight_kit.label(kit, key) if spec
                else _LABELS.get(key)
                or key.replace("_", " ").title()
            ),
            "group": "specials" if spec else _group(key),
            "cels": count,
            "action": action,
            "plan": plan,
            "command": str(spec.get("command") or ""),
            "kind": str(spec.get("kind") or ""),
            "tier": str(spec.get("tier") or ""),
            "startup": spec.get("startup"),
            "active": spec.get("active"),
            "recovery": spec.get("recovery"),
        })
    return out


def _move_block(move: dict) -> list[str]:
    key = move["key"]
    count = int(move["cels"])
    last = "%02d.png" % max(0, count - 1)
    block = [
        "#### %s — `%s/`" % (move.get("label") or key, key),
        "Files: `%s/00.png` through `%s/%s` (%d PNGs)." % (key, key, last, count),
        "Loose-file names if you cannot zip: `%s_00.png` through `%s_%s`." % (key, key, last.replace(".png", "")),
        "Draw: %s" % move.get("action", ""),
    ]
    plan = list(move.get("plan") or [])
    if plan:
        block.append("Cel-by-cel (one new pose per file, in this order):")
        for i, beat in enumerate(plan):
            block.append("- `%02d.png`: %s" % (i, beat))
    if move.get("command"):
        ticks = "%s / %s / %s" % (move.get("startup", "—"), move.get("active", "—"), move.get("recovery", "—"))
        block.append(
            "Game input %s. Gameplay ticks startup / active / recovery = %s. Those ticks are not extra drawings and not a reason to change the PNG count."
            % (move["command"], ticks)
        )
    block.append("")
    return block


def _group(key: str) -> str:
    if key in _LOCOMOTION:
        return "locomotion"
    if key in _AIR:
        return "air"
    if key in _DEFENSE:
        return "defense"
    if key in _SYSTEM:
        return "system"
    if key in _STRIKES:
        return "strikes"
    return "strikes"


def _style_row(template_id: str) -> dict | None:
    for row in catalog.load_templates().get("templates", []):
        if row.get("id") == template_id:
            return row
    return None


def _palette(raw) -> list[str]:
    if not isinstance(raw, list) or not raw:
        return ["#1B2430", "#E6B35A", "#F2EFE9", "#7A2E2E", "#3D6B8C"]
    if not (1 <= len(raw) <= 5):
        raise ValueError("Add one to five hex colors.")
    out = []
    for color in raw:
        if not isinstance(color, str) or len(color) != 7 or not color.startswith("#"):
            raise ValueError("Colors look like #112233.")
        out.append(color.upper())
    return out


def _slug(text: str) -> str:
    out = []
    for ch in text.lower():
        if ch.isalnum():
            out.append(ch)
        elif out and out[-1] != "_":
            out.append("_")
    return "".join(out).strip("_")[:24]


def _fresh_id(storage: Path, name: str) -> str:
    base = _slug(name) or "fighter"
    taken = {p.stem for p in catalog.FIGHTERS.glob("*.json")}
    for folder in (storage / "forge" / "fighters", storage / "forge" / "commission", storage / "forge" / "jobs"):
        if folder.is_dir():
            taken.update(p.name for p in folder.iterdir() if p.is_dir())
    if base not in taken:
        return base
    n = 2
    while "%s_%d" % (base, n) in taken:
        n += 1
    return "%s_%d" % (base, n)


def _dir(storage: Path, job_id: str) -> Path:
    path = storage / "forge" / "commission" / job_id
    path.mkdir(parents=True, exist_ok=True)
    return path


def _save(storage: Path, job: dict) -> None:
    dest = _dir(storage, job["id"]) / "job.json"
    tmp = dest.with_suffix(".tmp")
    tmp.write_text(json.dumps(job), encoding="utf-8")
    tmp.replace(dest)


def _load(storage: Path, job_id: str) -> dict:
    path = storage / "forge" / "commission" / job_id / "job.json"
    if not path.is_file():
        raise ValueError("No such commission.")
    return json.loads(path.read_text(encoding="utf-8"))


def _wipe_stage(storage: Path, job_id: str) -> None:
    stage = storage / "forge" / "commission" / job_id / "staged"
    if stage.exists():
        shutil.rmtree(stage, ignore_errors=True)


def _staged_keys(job: dict) -> list[str]:
    order = [m["key"] for m in job.get("moves") or []]
    staged = job.get("staged") or {}
    return [key for key in order if staged.get(key)]


def _is_kept(job: dict, clip: str) -> bool:
    return (job.get("kept") or {}).get(clip, True) is not False


def _user(storage: Path, path: Path) -> str:
    rel = path.resolve().relative_to(Path(storage).resolve())
    return "user://" + rel.as_posix()


def _from_user(storage: Path, user_path: str) -> Path:
    return Path(storage) / str(user_path).replace("user://", "", 1)


def _checked_path(raw: str, kind: str) -> Path:
    path = Path(str(raw or "")).expanduser()
    if not path.is_absolute():
        raise ValueError("Use a full path to the file.")
    if not path.exists():
        raise ValueError("That file is not there.")
    if kind == "zip":
        if not path.is_file() or path.suffix.lower() != ".zip":
            raise ValueError("Choose a .zip file.")
        return path
    if kind == "folder":
        if not path.is_dir():
            raise ValueError("Choose a folder.")
        return path
    if not path.is_file() or path.suffix.lower() != ".png":
        raise ValueError("Choose PNG files.")
    return path


def _extract_zip(zpath: Path, dest: Path) -> None:
    root = dest.resolve()
    with zipfile.ZipFile(zpath) as zf:
        infos = [info for info in zf.infolist() if not info.is_dir()]
        total = sum(int(info.file_size) for info in infos)
        if len(infos) > _MAX_FILES or total > _MAX_UNCOMPRESSED:
            raise ValueError("That zip is too large to take in.")
        for info in infos:
            parts = _zip_parts(info.filename)
            if not parts:
                continue
            if parts[0].startswith("__MACOSX") or parts[-1].startswith("."):
                continue
            suffix = Path(parts[-1]).suffix.lower()
            if suffix not in (".png", ".json"):
                continue
            target = root.joinpath(*parts)
            if root not in target.parents:
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with zf.open(info) as src:
                data = src.read(_MAX_PNG + 1)
            if len(data) > _MAX_PNG:
                continue
            target.write_bytes(data)


def _zip_parts(name: str) -> list[str]:
    parts = []
    for part in str(name).replace("\\", "/").split("/"):
        if part in ("", "."):
            continue
        if part == "..":
            return []
        parts.append(part)
    return parts


def _scan_tree(root: Path, known: set[str]) -> tuple[dict[str, list[tuple[int, Path]]], list[str]]:
    grouped: dict[str, list[tuple[int, Path]]] = {}
    unmatched: list[str] = []
    if not root.exists():
        return grouped, unmatched
    for path in root.rglob("*"):
        if not path.is_file() or path.suffix.lower() != ".png":
            continue
        try:
            rel = path.resolve().relative_to(root.resolve())
        except ValueError:
            continue
        hit = _identify(rel.parts, known)
        if hit is None:
            unmatched.append(rel.as_posix())
            continue
        key, index = hit
        grouped.setdefault(key, []).append((index, path))
    return grouped, unmatched


def _scan_loose(paths: list[Path], known: set[str]) -> tuple[dict[str, list[tuple[int, Path]]], list[str]]:
    grouped: dict[str, list[tuple[int, Path]]] = {}
    unmatched: list[str] = []
    for path in paths:
        hit = _identify((path.name,), known)
        if hit is None:
            unmatched.append(path.name)
            continue
        key, index = hit
        grouped.setdefault(key, []).append((index, path))
    return grouped, unmatched


def _identify(parts: tuple[str, ...] | list[str], known: set[str]) -> tuple[str, int] | None:
    if not parts:
        return None
    folders = [_norm(p) for p in parts[:-1]]
    stem = _norm(Path(parts[-1]).stem)
    for folder in reversed(folders):
        if folder in known:
            index = _trailing_number(stem)
            if index is None:
                return None
            return folder, index
    match = re.match(r"^([a-z0-9_]+?)_(\d+)$", stem)
    if match and match.group(1) in known:
        return match.group(1), int(match.group(2))
    return None


def _norm(text: str) -> str:
    text = text.lower().replace("-", "_").replace(" ", "_")
    return re.sub(r"[^a-z0-9_]", "", text)


def _trailing_number(stem: str) -> int | None:
    if re.fullmatch(r"\d+", stem):
        return int(stem)
    match = re.search(r"(\d+)$", stem)
    if match:
        return int(match.group(1))
    return None


def _preplaced(im) -> bool:
    if im.size != (512, 512):
        return False
    w, h = im.size
    for x, y in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        if im.getpixel((x, y))[3] > 16:
            return False
    return register.opaque_bbox(im) is not None


def _knock(im):
    im = im.convert("RGBA")
    white = True
    w, h = im.size
    for x, y in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        r, g, b, a = im.getpixel((x, y))
        if a < 16 or min(r, g, b) < 210:
            white = False
            break
    try:
        return register.knock_background(im, paper_white=white)
    except ValueError:
        return im
