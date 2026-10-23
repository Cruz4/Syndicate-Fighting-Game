"""Director and reviewer. They plan and judge. They do not publish or change combat."""
from __future__ import annotations

import base64
import json
from pathlib import Path

from paths import HERE
from policy import load_key

PROMPTS = HERE / "prompts"
SCHEMAS = HERE / "contracts"


def _client(cfg: dict, review: bool = False):
    from openai import OpenAI

    key = load_key()
    if not key:
        raise RuntimeError("Set IMAGE_API_KEY in tools/forge/secrets.env")
    base = cfg.get("director_base_url") or cfg.get("base_url")
    return OpenAI(api_key=key, base_url=base or None, timeout=120.0)


def _text_of(resp) -> str:
    text = getattr(resp, "output_text", None)
    if text:
        return text
    chunks = []
    for item in getattr(resp, "output", []) or []:
        for part in getattr(item, "content", []) or []:
            if getattr(part, "text", None):
                chunks.append(part.text)
    return "\n".join(chunks)


def _quota_hit(exc: BaseException) -> bool:
    msg = str(exc).lower()
    return any(
        bit in msg
        for bit in (
            "credit_balance_exhausted",
            "insufficient_quota",
            "no credits remaining",
            "error code: 429",
            "rate limit",
        )
    )


def can_plan(cfg: dict | None = None) -> bool:
    """Text planning can run even when images are fal / local.

    director_offline only skips picture review. OpenAI or fal any-llm writes the
    character kit and per-cel sprite briefs from the player's concept.
    """
    import os

    import policy

    cfg = cfg or {}
    if str(os.environ.get("FORGE_PLAN_WITH_AI", "1")).strip().lower() in ("0", "false", "off"):
        return False
    if cfg.get("plan_with_ai", True) is False:
        return False
    if policy.key_set():
        return True
    import flux_client

    return bool(flux_client._named_key(cfg, "FAL_KEY", "FAL_API_KEY"))


def complete(cfg: dict, instructions: str, user: str, schema: dict, name: str, images: list[Path] | None = None, review: bool = False, planning: bool = False) -> dict | None:
    if planning:
        if not can_plan(cfg):
            return None
        # Images are already fal/horde — OpenAI planning is often out of credit (25s 429).
        # fal any-llm reads the text box and writes the kit.
        if str(cfg.get("preset") or "") in ("fal", "flux", "flux_free", "horde", "http"):
            fal = _fal_complete(cfg, instructions, user, schema)
            if fal is not None:
                return fal
    elif cfg.get("director_offline"):
        return None
    content = [{"type": "input_text", "text": user}]
    for path in images or []:
        if not Path(path).is_file():
            continue
        b64 = base64.b64encode(Path(path).read_bytes()).decode("ascii")
        content.append({
            "type": "input_image",
            "image_url": "data:image/png;base64,%s" % b64,
        })
    model = cfg.get("review_model") if review else cfg.get("director_model")
    try:
        resp = _client(cfg, review).responses.create(
            model=model or "gpt-4.1-mini",
            instructions=instructions,
            input=[{"role": "user", "content": content}],
            text={
                "format": {
                    "type": "json_schema",
                    "name": name,
                    "strict": True,
                    "schema": schema,
                }
            },
        )
    except Exception as exc:
        if planning and _quota_hit(exc):
            return _fal_complete(cfg, instructions, user, schema)
        if _quota_hit(exc):
            return None
        if planning:
            fal = _fal_complete(cfg, instructions, user, schema)
            if fal is not None:
                return fal
        raise
    raw = _text_of(resp).strip()
    if not raw:
        if planning:
            return _fal_complete(cfg, instructions, user, schema)
        return None
    return json.loads(raw)


def _fal_complete(cfg: dict, instructions: str, user: str, schema: dict) -> dict | None:
    """OpenAI planning is out of credit. fal any-llm still reads the text box."""
    import flux_client

    key = flux_client._named_key(cfg, "FAL_KEY", "FAL_API_KEY")
    if not key:
        return None
    prompt = (
        "%s\n\nReturn ONLY valid JSON for this schema. No markdown.\n%s"
        % (user, json.dumps(schema))
    )
    try:
        data = flux_client._http_json(
            "https://fal.run/fal-ai/any-llm",
            "POST",
            {
                "prompt": prompt,
                "system_prompt": (instructions or "")[:4000],
                "model": str(cfg.get("fal_plan_model") or "google/gemini-2.5-flash-lite"),
                "temperature": 0.35,
                "priority": "latency",
            },
            {"Authorization": "Key " + key},
            timeout=90.0,
        )
    except Exception:
        return None
    raw = str((data or {}).get("output") or "").strip()
    if not raw:
        return None
    if raw.startswith("```"):
        raw = raw.strip("`")
        raw = raw.split("\n", 1)[-1]
        if raw.endswith("```"):
            raw = raw[: raw.rfind("```")]
        raw = raw.strip()
    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError:
        start, end = raw.find("{"), raw.rfind("}")
        if start < 0 or end <= start:
            return None
        try:
            parsed = json.loads(raw[start : end + 1])
        except json.JSONDecodeError:
            return None
    return parsed if isinstance(parsed, dict) else None


def director_text() -> str:
    body = (PROMPTS / "director_system.md").read_text(encoding="utf-8")
    contract = PROMPTS / "sprite_brief_contract.md"
    if contract.is_file():
        body = body + "\n\n" + contract.read_text(encoding="utf-8")
    return body


def review_text() -> str:
    return (PROMPTS / "visual_review.md").read_text(encoding="utf-8")


def plan_schema(count: int) -> dict:
    frame = {
        "type": "object",
        "additionalProperties": False,
        "required": [
            "index", "visual_beat", "torso_and_head", "near_arm", "far_arm",
            "near_leg", "far_leg", "material_follow_through",
        ],
        "properties": {
            "index": {"type": "integer"},
            "visual_beat": {"type": "string"},
            "torso_and_head": {"type": "string"},
            "near_arm": {"type": "string"},
            "far_arm": {"type": "string"},
            "near_leg": {"type": "string"},
            "far_leg": {"type": "string"},
            "material_follow_through": {"type": "string"},
        },
    }
    return {
        "type": "object",
        "additionalProperties": False,
        "required": ["clip_key", "cel_count", "frames"],
        "properties": {
            "clip_key": {"type": "string"},
            "cel_count": {"type": "integer"},
            "frames": {"type": "array", "minItems": count, "maxItems": count, "items": frame},
        },
    }


def name_schema() -> dict:
    item = {
        "type": "object",
        "additionalProperties": False,
        "required": ["clip", "name"],
        "properties": {"clip": {"type": "string"}, "name": {"type": "string"}},
    }
    return {
        "type": "object",
        "additionalProperties": False,
        "required": ["names"],
        "properties": {"names": {"type": "array", "items": item}},
    }


def review_schema() -> dict:
    return json.loads((SCHEMAS / "visual_review.schema.json").read_text(encoding="utf-8"))


def fallback_plan(key: str, count: int, action: str, folder=None, timing=None, force: bool = False) -> dict:
    import clip_plan

    return clip_plan.build(key, count, action, folder=folder, timing=timing, force=force)
