"""Pick a play class from the player's words, then roll stats inside that class's range.

The player never chooses a class. The model only chooses which sealed class fits the
concept. Numbers are rolled here, in code, inside a range written in play_templates.json.
"""
from __future__ import annotations

import random
import re

import catalog
import director

STATS = ("STR", "SPD", "DEF", "TECH")
FALLBACK = "silent_verse"


def rows() -> list[dict]:
    return list(catalog.load_templates().get("templates", []))


def row_for(template_id: str) -> dict:
    for row in rows():
        if row["id"] == template_id:
            return row
    return {}


def _schema(ids: list[str]) -> dict:
    return {
        "type": "object",
        "additionalProperties": False,
        "required": ["class_id", "reason"],
        "properties": {
            "class_id": {"type": "string", "enum": ids},
            "reason": {"type": "string"},
        },
    }


def _by_words(name: str, concept: str) -> str:
    words = set(re.findall(r"[a-z][a-z\-]+", ("%s %s" % (name, concept)).lower()))
    best = ""
    best_score = 0
    for row in rows():
        score = 0
        for kw in str(row.get("keywords") or "").split():
            if kw in words:
                score += 2
            elif any(w.startswith(kw) or kw.startswith(w) for w in words if len(w) >= 4):
                score += 1
        if score > best_score:
            best_score = score
            best = row["id"]
    return best or FALLBACK


def pick(cfg: dict, name: str, concept: str, log=None) -> dict:
    """Return the template row that fits the concept."""
    table = rows()
    ids = [r["id"] for r in table]
    listing = "\n".join("%s: %s. %s" % (r["id"], r["class"], r["blurb"]) for r in table)
    instructions = (
        "You sort a new fighting-game character into exactly one play class. "
        "Judge how this character would fight from their body, weapons, powers and attitude. "
        "Pick the closest class. Do not invent classes."
    )
    user = "Character name: %s\nConcept: %s\n\nClasses:\n%s" % (name, concept, listing)
    chosen = ""
    try:
        data = director.complete(cfg, instructions, user, _schema(ids), "class_pick")
        if data and str(data.get("class_id")) in ids:
            chosen = str(data["class_id"])
            if log:
                log("class %s: %s" % (chosen, str(data.get("reason") or "")[:160]))
    except Exception as exc:  # noqa: BLE001
        if log:
            log("class by words (director said: %s)" % exc)
    if not chosen:
        chosen = _by_words(name, concept)
    return row_for(chosen) or row_for(FALLBACK)


def roll_stats(row: dict, seed: str) -> dict:
    """Random inside the class range, with a small cap on the total so nobody is strictly better."""
    rng = random.Random("syndicate-forge:" + str(seed))
    ranges = row.get("stat_range") or {}
    out: dict[str, int] = {}
    for key in STATS:
        lo, hi = (ranges.get(key) or [3, 3])
        out[key] = rng.randint(int(lo), int(hi))
    lo_t, hi_t = row.get("stat_budget") or [0, 99]
    for _ in range(24):
        total = sum(out.values())
        if total > hi_t:
            pool = [k for k in STATS if out[k] > int((ranges.get(k) or [1, 5])[0])]
            if not pool:
                break
            out[rng.choice(pool)] -= 1
        elif total < lo_t:
            pool = [k for k in STATS if out[k] < int((ranges.get(k) or [1, 5])[1])]
            if not pool:
                break
            out[rng.choice(pool)] += 1
        else:
            break
    return out


def jitter_specials(data: dict, seed: str) -> None:
    """A small seeded nudge to special timing so a custom fighter does not play like its kit twin."""
    rng = random.Random("syndicate-timing:" + str(seed))
    for s in data.get("specials", []):
        if str(s.get("tier", "")) not in ("regular", "super", "finisher"):
            continue
        if s.get("startup") is not None:
            old = int(s["startup"])
            s["startup"] = max(5, old + rng.choice((-1, 0, 0, 1)))
            if s.get("tele_at") is not None and int(s["tele_at"]) == old:
                s["tele_at"] = s["startup"]
        if s.get("recovery") is not None:
            s["recovery"] = max(8, int(s["recovery"]) + rng.choice((-2, -1, 0, 1, 2)))
