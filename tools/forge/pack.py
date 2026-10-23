"""Seal a roster kit into a forge fighter file. Numbers stay. Frames are new."""
from __future__ import annotations

import json
from pathlib import Path

import classify
from catalog import DROP_KINDS
from paths import replace_file


def _fit(seq: list, n: int, fill):
    seq = list(seq or [])
    if n <= 0:
        return []
    if not seq:
        return [fill for _ in range(n)]
    if len(seq) == n:
        return seq
    if len(seq) > n:
        return seq[:n]
    return seq + [seq[-1] for _ in range(n - len(seq))]


def color_pngs(folder: Path) -> list[Path]:
    """Color cels only. `_n.png` relief maps sit beside them."""
    return [p for p in sorted(Path(folder).glob("*.png")) if not p.stem.endswith("_n")]


def bake_normal(path: Path) -> None:
    """Sprite Fusion relief map next to a color cel. Failures are non-fatal."""
    try:
        from bridges.sprite_normals import sibling_normal_path, write_normal

        src = Path(path)
        write_normal(src, sibling_normal_path(src))
    except Exception:
        pass


def to_user(storage: Path, path: Path) -> str:
    rel = Path(path).resolve().relative_to(Path(storage).resolve())
    return "user://" + rel.as_posix()


def blank_from(template: dict, fid: str, display: str, concept: str, play_class: str, template_id: str,
               stats: dict | None = None) -> dict:
    data = json.loads(json.dumps(template))
    if stats:
        data["stats"] = {k: int(stats[k]) for k in ("STR", "SPD", "DEF", "TECH") if k in stats}
    data["id"] = fid
    data["name"] = display
    data["identity"] = concept[:400]
    data["appearance"] = concept[:800]
    data["archetype"] = "%s · %s" % (play_class, template.get("name") or template_id)
    data["play_class"] = play_class
    data["template_id"] = template_id
    data["forge"] = True
    data["generated"] = True
    data["size_locked"] = True
    data["idle_top"] = 320
    data["scale"] = 1.0
    data["origin"] = [256, 430]
    data["canvas"] = [512, 512]
    data["complete"] = False
    data["playable"] = False
    data["fx"] = {}
    data.pop("voice", None)
    data.pop("portrait", None)
    for clip in (data.get("clips") or {}).values():
        if isinstance(clip, dict):
            clip["frames"] = []
            clip["boxes"] = []
    kept = []
    for s in data.get("specials", []):
        if str(s.get("kind", "")) in DROP_KINDS:
            continue
        kept.append(s)
    data["specials"] = kept
    classify.jitter_specials(data, fid)
    return data


def apply_names(data: dict, names: dict) -> None:
    for s in data.get("specials", []):
        clip = str(s.get("clip", ""))
        if clip in names and str(names[clip]).strip():
            s["name"] = str(names[clip]).strip()[:48]


def set_clip_frames(data: dict, key: str, user_paths: list[str], measured: list | None = None) -> None:
    clips = data.setdefault("clips", {})
    prev = clips.get(key) or {}
    n = len(user_paths)
    ticks = _fit(prev.get("ticks") or [], n, 4)
    if measured is not None and len(measured) == n:
        boxes = list(measured)
    else:
        boxes = _fit(prev.get("boxes") or [], n, None)
    total = 0
    for t in ticks:
        total += int(t)
    clips[key] = {
        "frames": user_paths,
        "ticks": ticks,
        "boxes": boxes,
        "loop": bool(prev.get("loop", False)),
        "reverse": False,
        "total": total or n * 4,
    }


def from_user(storage: Path, user_path: str) -> Path:
    return Path(storage) / str(user_path).replace("user://", "", 1)


def refit_boxes(storage: Path, data: dict, force: bool = True) -> int:
    """Measure hurt/hit boxes from the drawn frames for any cel that has none.
    Returns how many clips changed."""
    from PIL import Image

    import register

    changed = 0
    for clip in (data.get("clips") or {}).values():
        if not isinstance(clip, dict):
            continue
        frames = clip.get("frames") or []
        if not frames:
            continue
        boxes = list(clip.get("boxes") or [])
        while len(boxes) < len(frames):
            boxes.append(None)
        dirty = False
        for i, fr in enumerate(frames):
            if boxes[i] and not force and boxes[i].get("measured"):
                continue
            path = from_user(storage, str(fr))
            if not path.is_file():
                continue
            try:
                with Image.open(path) as im:
                    boxes[i] = register.measure_boxes(im.convert("RGBA"))
                    if boxes[i]:
                        boxes[i]["measured"] = True
            except OSError:
                continue
            dirty = True
        if dirty:
            clip["boxes"] = boxes[: len(frames)]
            changed += 1
    return changed


def touch_portrait(data: dict, user_path: str) -> None:
    data["portrait"] = {"file": user_path}


def is_stand_in(clip) -> bool:
    return isinstance(clip, dict) and bool(clip.get("stand_in"))


def seed_idle_from_identity(storage: Path, fid: str, identity: Path, data: dict, force: bool = False) -> bool:
    """Put a living idle on Versus immediately. Missing moves keep this loop.

    The 8 cels are a breathe stand-in, not a drawn idle. Worker still queues
    a real idle. Do not run breathe on attacks.
    """
    if not Path(identity).is_file():
        return False
    idle = (data.get("clips") or {}).get("idle") or {}
    frames = idle.get("frames") or []
    own = "forge/fighters/%s/v1/idle/" % fid
    already = frames and all(own in str(f) for f in frames)
    if already and not force and not is_stand_in(idle):
        return False
    if already and is_stand_in(idle) and not force:
        return False
    dest_dir = Path(storage) / "forge" / "fighters" / fid / "v1" / "idle"
    dest_dir.mkdir(parents=True, exist_ok=True)
    if force:
        for old in dest_dir.glob("*.png"):
            try:
                old.unlink()
            except OSError:
                pass
    from PIL import Image

    import breathe
    import register

    im = Image.open(identity).convert("RGBA")
    try:
        im = register.knock_background(im, paper_white=False)
    except Exception:
        pass
    fig_h = register.standing_height(im)
    scale = (320.0 / fig_h) if fig_h else 1.0
    try:
        im = register.place_clean(im, scale, "stand")
    except Exception:
        im = register.fit_pose(im, scale, "stand", paper_white=False)
    try:
        loop = breathe.breathe_loop(im, breathe.COUNT)
    except Exception:
        loop = [im]
    paths = []
    measured = []
    for i, frame in enumerate(loop):
        dest = dest_dir / ("%02d.png" % i)
        frame.save(dest, format="PNG")
        bake_normal(dest)
        paths.append(to_user(storage, dest))
        measured.append(register.measure_boxes(frame))
    # The picture is already on the 512 canvas. The game scale stays 1 so every
    # fighter stands the same height. `scale` here was only how the raw shot was fit.
    data["scale"] = 1.0
    data["size_locked"] = True
    data["idle_top"] = 320
    set_clip_frames(data, "idle", paths, measured)
    clips = data.setdefault("clips", {})
    rec = clips.get("idle")
    if isinstance(rec, dict):
        rec["loop"] = True
        rec["stand_in"] = "breathe"
        rec["ticks"] = list(breathe.TICKS[: len(paths)])
        rec["total"] = int(sum(rec["ticks"]))
    touch_portrait(data, paths[0])
    data["playable"] = True
    return True


def reset_to_identity(storage: Path, fid: str, identity: Path, data: dict) -> None:
    """Throw out failed clip art. Versus shows the approved identity until real moves pass."""
    root = Path(storage) / "forge" / "fighters" / fid / "v1"
    if root.is_dir():
        for child in root.iterdir():
            if child.is_dir() and child.name != "idle":
                for png in child.glob("*.png"):
                    try:
                        png.unlink()
                    except OSError:
                        pass
    for key, clip in (data.get("clips") or {}).items():
        if key == "idle" or not isinstance(clip, dict):
            continue
        clip["frames"] = []
        clip["boxes"] = []
    seed_idle_from_identity(storage, fid, identity, data, force=True)


def scrub_foreign(data: dict, fid: str) -> int:
    """A forged fighter may only show art saved for that fighter, and each move only its own
    drawings (a move pointing at another move's folder is a stand-in, not art)."""
    cleared = 0
    for key, clip in (data.get("clips") or {}).items():
        if not isinstance(clip, dict):
            continue
        own = "forge/fighters/%s/v1/%s/" % (fid, key)
        frames = clip.get("frames") or []
        if frames and any(own not in str(fr) for fr in frames):
            clip["frames"] = []
            clip["boxes"] = []
            cleared += 1
    mine = "forge/fighters/%s/" % fid
    portrait = data.get("portrait")
    if isinstance(portrait, dict) and mine not in str(portrait.get("file", "")):
        data.pop("portrait", None)
    return cleared


def write_public(storage: Path, fid: str, data: dict) -> None:
    scrub_foreign(data, fid)
    dest = Path(storage) / "forge" / "fighters" / fid
    dest.mkdir(parents=True, exist_ok=True)
    tmp = dest / "fighter.json.tmp"
    tmp.write_text(json.dumps(data), encoding="utf-8")
    replace_file(tmp, dest / "fighter.json")
    if data.get("playable"):
        index_path = dest.parent / "index.json"
        ids: list[str] = []
        if index_path.is_file():
            try:
                ids = list(json.loads(index_path.read_text(encoding="utf-8")).get("ids", []))
            except json.JSONDecodeError:
                ids = []
        if fid not in ids:
            ids.append(fid)
        tmp_i = index_path.with_suffix(".tmp")
        tmp_i.write_text(json.dumps({"ids": ids}), encoding="utf-8")
        replace_file(tmp_i, index_path)
