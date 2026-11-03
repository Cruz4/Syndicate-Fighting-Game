"""FX pin: where a move's ``<clip>_sig`` / ``<clip>_plate`` overlay sits on the body.

Convention (identical to the game, see fx_anchor.py docstring and
game/scripts/view/fighter_view.gd ``_sync_plate``):

    The FX canvas pixel ``origin`` is drawn on the fighter's feet, which is body
    canvas pixel ``body_origin`` (fighter JSON ``origin``, default (256, 430)).
    FX pixel (px, py)  ->  body pixel (px - origin.x + body_origin.x,
                                       py - origin.y + body_origin.y)

So Studio draws an FX cel over a body cel translated by ``body_origin - origin``
and dragging the FX on screen by (dx, dy) stores ``origin - (dx, dy)``.

Saving a pin writes the origin straight into the game fighter JSON (when the
FX row has been pushed) and into the Studio draft manifest (so the next Push
of the FX keeps it). Saved pins are ``origin_locked`` so smart anchors and
pushes never overwrite them. ``reset`` drops the lock and re-solves the smart
anchor.
"""
from __future__ import annotations

import math
import time

from catalog import (
    fighter_io,
    fighter_save_path,
    load_fighter_raw,
    load_manifest,
    save_json,
    save_manifest,
    touch_live,
)

SIG_TIERS = ("regular", "style")
PLATE_TIERS = ("super", "finisher", "screen")

# ---- FX scale + per-frame move (fx_scale_move_20261031) ---------------------------
# On top of the clip pin ``origin`` each FX can be scaled for the whole clip (S) and
# every FX frame can get its own move + scale [dx, dy, s]. FX frame f is drawn with
#     o_f = origin + (dx, dy)            (FX px, same sign as origin)
#     FX pixel p -> body pixel body_origin + (p - o_f) * S * s
# i.e. it scales around its own pin, so the spot it comes out of stays put.
# Studio truth: workspace/<fid>/.fx_xf.json (dotfile => never in Undo snapshots, like
# .fx_pins.json), keyed by FX clip and Studio FX frame id:
#     {"<fx_clip>": {"scale": S, "frames": {"<frame id>": [dx, dy, s]}, "at": t}}
# Game mirror (fx row, read by game/scripts/view/fighter_view.gd place_fx_overlay):
#     "fx_scale": S, "frame_xf": [[dx, dy, s], ...] one per pushed FX frame.
# Written live on save (when the FX is pushed) and again by every Push of the FX.
FX_XF_NAME = ".fx_xf.json"
XF_MIN, XF_MAX = 0.1, 8.0
_XF_ID = [0, 0, 1.0]


def _xf_path(fid: str):
    from catalog import WORK
    return WORK / fid / FX_XF_NAME


def load_fx_xf(fid: str) -> dict:
    from catalog import load_json
    try:
        got = load_json(_xf_path(fid), {}) or {}
    except Exception:
        got = {}
    return got if isinstance(got, dict) else {}


def _num(v, d: float) -> float:
    try:
        f = float(v)
    except (TypeError, ValueError):
        return d
    return f if math.isfinite(f) else d


def clean_xf_scale(v) -> float:
    return round(max(XF_MIN, min(XF_MAX, _num(v, 1.0))), 4)


def clean_xf_frames(frames) -> dict:
    out = {}
    if not isinstance(frames, dict):
        return out
    for k, v in frames.items():
        if not isinstance(v, (list, tuple)) or len(v) < 3:
            continue
        dx = max(-4000, min(4000, int(round(_num(v[0], 0.0)))))
        dy = max(-4000, min(4000, int(round(_num(v[1], 0.0)))))
        s = clean_xf_scale(v[2])
        if dx == 0 and dy == 0 and abs(s - 1.0) < 1e-4:
            continue
        out[str(k)] = [dx, dy, s]
    return out


def fx_xf_record(fid: str, fx_clip: str) -> dict:
    rec = load_fx_xf(fid).get(str(fx_clip))
    if not isinstance(rec, dict):
        return {"scale": 1.0, "frames": {}}
    return {"scale": clean_xf_scale(rec.get("scale", 1.0)), "frames": clean_xf_frames(rec.get("frames"))}


def fx_live_ids(raw: dict, manifest: dict, fx_clip: str) -> list:
    """Studio FX frame ids in game order (live draft cels, else the pushed game cels)."""
    ent = (manifest.get("fx") or {}).get(fx_clip)
    if isinstance(ent, dict) and ent.get("frames"):
        skip = {str(x) for x in ent.get("skip") or []}
        return [str(fr.get("id")) for fr in ent["frames"]
                if isinstance(fr, dict) and not (fr.get("off") or str(fr.get("id")) in skip)]
    row = (raw.get("fx") or {}).get(fx_clip)
    n = len(row.get("frames") or []) if isinstance(row, dict) else 0
    return [f"game-{i}" for i in range(n)]


def apply_xf_to_row(row: dict, rec: dict, ids, map_s: float = 1.0, frames_ok: bool = True) -> None:
    """Mirror a Studio xf record into a game fx row (ids = Studio ids of the row's frames)."""
    s = clean_xf_scale((rec or {}).get("scale", 1.0))
    if abs(s - 1.0) < 1e-4:
        row.pop("fx_scale", None)
    else:
        row["fx_scale"] = s
    if not frames_ok:
        return
    frames = (rec or {}).get("frames") or {}
    ms = map_s if map_s and map_s > 0 else 1.0
    lst = []
    for i in ids or []:
        v = frames.get(str(i))
        if v and not str(i).startswith("game-"):
            lst.append([int(round(v[0] / ms)), int(round(v[1] / ms)), float(v[2])])
        elif v:
            lst.append([int(v[0]), int(v[1]), float(v[2])])
        else:
            lst.append(list(_XF_ID))
    if any(v != _XF_ID for v in lst):
        row["frame_xf"] = lst
    else:
        row.pop("frame_xf", None)


def _write_xf_locked(fid: str, fx_clip: str, xf) -> dict:
    src = xf if isinstance(xf, dict) else {}
    rec = {"scale": clean_xf_scale(src.get("scale", 1.0)), "frames": clean_xf_frames(src.get("frames"))}
    allx = load_fx_xf(fid)
    if rec["frames"] or abs(rec["scale"] - 1.0) > 1e-4:
        allx[str(fx_clip)] = dict(rec, at=time.time())
    else:
        allx.pop(str(fx_clip), None)
    p = _xf_path(fid)
    p.parent.mkdir(parents=True, exist_ok=True)
    save_json(p, allx)
    raw = load_fighter_raw(fid) or {}
    row = (raw.get("fx") or {}).get(fx_clip)
    out = {"pushed": False, "frames_live": False}
    if isinstance(row, dict) and row.get("frames"):
        out["pushed"] = True
        manifest = load_manifest(fid)
        ids = fx_live_ids(raw, manifest, fx_clip)
        frames_ok = len(ids) == len(row.get("frames") or [])
        map_s = 1.0
        if frames_ok and ids and not str(ids[0]).startswith("game-"):
            try:
                from engine import fx_draft_game_map
                mp = fx_draft_game_map(fid, fx_clip, manifest)
                if mp:
                    map_s = float(mp[0]) or 1.0
            except Exception:
                map_s = 1.0
        before = (row.get("fx_scale"), row.get("frame_xf"))
        apply_xf_to_row(row, rec, ids, map_s, frames_ok)
        out["frames_live"] = frames_ok
        if (row.get("fx_scale"), row.get("frame_xf")) != before:
            save_json(fighter_save_path(fid), raw)
            touch_live([fid])
    return out


def _split(clip: str) -> tuple[str, str]:
    clip = str(clip or "")
    for suf in ("_sig", "_plate"):
        if clip.endswith(suf):
            return clip[: -len(suf)], suf
    return clip, ""


def _tier(raw: dict, body: str) -> str:
    for s in raw.get("specials") or []:
        if isinstance(s, dict) and (s.get("clip") == body or s.get("id") == body):
            return str(s.get("tier") or "")
    return ""


def _has_fx(raw: dict, manifest: dict, key: str) -> bool:
    row = (raw.get("fx") or {}).get(key)
    if isinstance(row, dict) and row.get("frames"):
        return True
    ent = (manifest.get("fx") or {}).get(key)
    return isinstance(ent, dict) and bool(ent.get("frames"))


def _legacy(w: int, h: int, plate: bool) -> list[int]:
    from fx_anchor import legacy_origin
    return legacy_origin(w, h, plate)


def fx_pin_info(fid: str, clip: str) -> dict:
    raw = load_fighter_raw(fid) or {}
    manifest = load_manifest(fid)
    body, suf = _split(clip)
    tier = _tier(raw, body)
    if suf:
        fx_clip = clip
    else:
        order = ["_plate", "_sig"] if tier in PLATE_TIERS else ["_sig", "_plate"]
        fx_clip = next((body + s for s in order if _has_fx(raw, manifest, body + s)), "")
        if not fx_clip:
            return {"ok": True, "fighter": fid, "body_clip": body, "fx_clip": "", "has_fx": False}
        suf = fx_clip[len(body):]
    plate = suf == "_plate"
    row = (raw.get("fx") or {}).get(fx_clip)
    row = row if isinstance(row, dict) else {}
    ent = (manifest.get("fx") or {}).get(fx_clip)
    ent = ent if isinstance(ent, dict) else {}
    cv = row.get("canvas") or ent.get("canvas") or raw.get("canvas") or [512, 512]
    w, h = int(cv[0]), int(cv[1])
    default = _legacy(w, h, plate)
    game_org = row.get("origin")
    # fx_pin_push_20261029: a pin locked in Studio wins (push writes it to the game).
    org = ent.get("fx_origin") if ent.get("fx_origin_locked") else None
    source = "studio"
    if not (isinstance(org, list) and len(org) >= 2) and isinstance(game_org, list) and len(game_org) >= 2:
        # fx_pin_fix_20261030: Studio draws the DRAFT cels, so show the game origin
        # converted onto the draft picture (it used to reuse the raw number on a
        # differently framed draft, so Studio and game showed different spots).
        try:
            from engine import fx_game_to_pin
            org = fx_game_to_pin(fid, fx_clip, game_org, manifest)
        except Exception:
            org = game_org
        source = "game"
    if not (isinstance(org, list) and len(org) >= 2):
        org = ent.get("fx_origin")
        source = "draft"
    if not (isinstance(org, list) and len(org) >= 2):
        org, source = default, "default"
    game_tiers = PLATE_TIERS if plate else SIG_TIERS
    xf_rec = fx_xf_record(fid, fx_clip)
    return {
        "ok": True,
        "fighter": fid,
        "body_clip": body,
        "fx_clip": fx_clip,
        "has_fx": True,
        "plate": plate,
        "origin": [int(round(float(org[0]))), int(round(float(org[1])))],
        "default_origin": default,
        "game_origin": list(game_org[:2]) if isinstance(game_org, list) and len(game_org) >= 2 else None,
        "source": source,
        "pushed": bool(row.get("frames")),
        "locked": bool(row.get("origin_locked") or ent.get("fx_origin_locked")),
        "auto": bool(row.get("origin_auto")),
        "anchor": row.get("anchor") or "",
        "anchor_cel": row.get("anchor_cel"),
        "canvas": [w, h],
        "body_origin": list(raw.get("origin") or [256, 430])[:2],
        "scale": float(raw.get("scale", 1.0) or 1.0),
        "tier": tier,
        "shows_in_game": (tier in game_tiers) if tier else None,
        # fx_scale_move_20261031: whole-clip scale + per-frame [dx, dy, s] (Studio FX frame ids).
        "fx_scale": xf_rec["scale"],
        "frame_xf": xf_rec["frames"],
        "fx_frame_ids": fx_live_ids(raw, manifest, fx_clip),
    }


def save_fx_pin(fid: str, clip: str, origin=None, reset: bool = False, pad=None, xf=None) -> dict:
    # fx_pin_push_20261029: same per-fighter lock as push_clip so a Push running at
    # the same time cannot overwrite this pin with the JSON it read earlier.
    with fighter_io(fid):
        return _save_fx_pin_locked(fid, clip, origin, reset, pad, xf)


def _save_fx_pin_locked(fid: str, clip: str, origin=None, reset: bool = False, pad=None, xf=None) -> dict:
    info = fx_pin_info(fid, clip)
    fx_clip = info.get("fx_clip")
    if not fx_clip:
        raise ValueError(f"{clip} has no _sig / _plate FX to pin.")
    if xf is not None and origin is None and not reset:
        # fx_scale_move_20261031: scale / per-frame move only - the clip pin is left
        # as it is (an auto anchor stays auto, nothing gets locked).
        xf_out = _write_xf_locked(fid, fx_clip, xf)
        return _finish_save(fid, fx_clip, pad, xf_out.get("pushed", False), xf_out)
    w, h = info["canvas"]
    raw = load_fighter_raw(fid) or {}
    row = (raw.get("fx") or {}).get(fx_clip)
    if reset:
        from fx_anchor import smart_row_origin
        if isinstance(row, dict):
            row.pop("origin_locked", None)
            got = smart_row_origin(raw, fx_clip, row, force=True)
            if got:
                row.update(got)
            else:
                row["origin"] = info["default_origin"]
                row.pop("origin_auto", None)
                row.pop("anchor", None)
        new = list(row.get("origin")) if isinstance(row, dict) else info["default_origin"]
        locked = False
    else:
        if not (isinstance(origin, (list, tuple)) and len(origin) >= 2):
            raise ValueError("origin [x, y] required")
        ox = max(-2 * w, min(3 * w, int(round(float(origin[0])))))
        oy = max(-2 * h, min(3 * h, int(round(float(origin[1])))))
        new = [ox, oy]
        locked = True
        game_new = list(new)
        try:
            # fx_pin_fix_20261030: convert through the measured draft->game map
            # (was a fixed "centred 512 in full canvas" offset - wrong for tight crops).
            from engine import fx_pin_to_game
            game_new = fx_pin_to_game(fid, fx_clip, new)
        except Exception:
            pass
        if isinstance(row, dict):
            row["origin"] = game_new
            row["origin_locked"] = True
            row["origin_auto"] = False
            row["anchor"] = "hand"
    if isinstance(row, dict):
        save_json(fighter_save_path(fid), raw)
        touch_live([fid])
    # fx_pin_fix_20261030: sidecar first - Undo / stale manifest writes can't revert it.
    from catalog import set_fx_pin_record
    set_fx_pin_record(fid, fx_clip, new if locked else None)
    manifest = load_manifest(fid)
    ent = (manifest.get("fx") or {}).get(fx_clip)
    if isinstance(ent, dict):
        if locked:
            ent["fx_origin"] = new
            ent["fx_origin_locked"] = True
        else:
            ent.pop("fx_origin", None)
            ent.pop("fx_origin_locked", None)
        save_manifest(fid, manifest)
    xf_out = _write_xf_locked(fid, fx_clip, xf) if xf is not None else None
    return _finish_save(fid, fx_clip, pad, isinstance(row, dict), xf_out)


def _finish_save(fid: str, fx_clip: str, pad, saved_to_game: bool, xf_out=None) -> dict:
    # Hit area follows the FX right away: the move's red HIT is re-measured from
    # the FX at its new pin, in the Studio draft and in the game JSON
    # (kumba_fx_hit_sync_20261029, engine.sync_fx_hit). Scale / per-frame move feed
    # the same refit (fx_scale_move_20261031).
    hit_sync = None
    try:
        from engine import sync_fx_hit
        hit_sync = sync_fx_hit(fid, fx_clip, pad)
    except Exception as err:  # never fail a pin save on the hit refit
        hit_sync = {"error": str(err)}
    out = fx_pin_info(fid, fx_clip)
    out["saved_to_game"] = bool(saved_to_game)
    out["hit_sync"] = hit_sync
    if xf_out is not None:
        out["xf_saved"] = xf_out
    return out


def reapply_fx_pins(fid: str) -> list:
    """fx_pin_fix_20261030: write every saved Studio pin back into the game fighter
    JSON (crop offset applied) if something (Undo with game files, old push) put an
    older origin there. Returns [(clip, old, new)] changed."""
    from catalog import load_fx_pins
    changed = []
    with fighter_io(fid):
        pins = load_fx_pins(fid)
        if not pins:
            return changed
        raw = load_fighter_raw(fid) or {}
        fx = raw.get("fx") or {}
        for clip, rec in pins.items():
            row = fx.get(clip)
            org = rec.get("origin") if isinstance(rec, dict) else None
            if not (isinstance(row, dict) and row.get("frames") and isinstance(org, list) and len(org) >= 2):
                continue
            want = [int(org[0]), int(org[1])]
            try:
                from engine import fx_pin_to_game
                want = fx_pin_to_game(fid, clip, want)
            except Exception:
                pass
            if list(row.get("origin") or [])[:2] != want or not row.get("origin_locked"):
                changed.append((clip, row.get("origin"), want))
                row["origin"] = want
                row["origin_locked"] = True
                row["origin_auto"] = False
                row["anchor"] = "hand"
        if changed:
            save_json(fighter_save_path(fid), raw)
    if changed:
        touch_live([fid])
        try:
            from engine import sync_fx_hit
            for clip, _o, _n in changed:
                sync_fx_hit(fid, clip, None)
        except Exception as err:
            print(f"reapply_fx_pins hit sync skipped for {fid}: {err}")
    return changed
