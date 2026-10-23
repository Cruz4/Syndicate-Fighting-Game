"""Ping the local SD HTTP server (tools/forge/local_sd_server.py)."""
from __future__ import annotations

import json
import urllib.error
import urllib.request
from urllib.parse import urlparse


def health_url(generate_url: str) -> str:
    gen = str(generate_url or "").strip()
    if not gen:
        return ""
    parsed = urlparse(gen)
    if not parsed.scheme or not parsed.netloc:
        return ""
    return "%s://%s/health" % (parsed.scheme, parsed.netloc)


def probe(generate_url: str, timeout: float = 2.0) -> dict:
    url = health_url(generate_url)
    if not url:
        return {"ok": False, "ready": False, "error": "no local image URL configured"}
    try:
        req = urllib.request.Request(url, method="GET")
        with urllib.request.urlopen(req, timeout=timeout) as res:
            raw = res.read().decode("utf-8")
        data = json.loads(raw) if raw else {}
        return {
            "ok": bool(data.get("ok")),
            "ready": bool(data.get("ready")),
            "device": str(data.get("device") or ""),
            "busy": bool(data.get("busy")),
            "error": "",
            "pct": float(data.get("pct") or 0),
            "step": int(data.get("step") or 0),
            "steps": int(data.get("steps") or 0),
            "eta_sec": float(data.get("eta_sec") or 0),
            "elapsed_sec": float(data.get("elapsed_sec") or 0),
            "last_sec": float(data.get("last_sec") or data.get("avg_sec") or 0),
        }
    except urllib.error.URLError as exc:
        return {
            "ok": False,
            "ready": False,
            "device": "",
            "error": "not running (%s). Run tools\\start_forge_local.bat" % exc.reason,
        }
    except Exception as exc:  # noqa: BLE001
        return {"ok": False, "ready": False, "device": "", "busy": False, "error": str(exc)[:200]}
