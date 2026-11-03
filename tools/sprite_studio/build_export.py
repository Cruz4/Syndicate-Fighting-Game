"""STUDIO-EXPORT (studio_export_buttons_20261101): Update syndicate.exe / .apk from Studio.

Same steps we have been running by hand:
  1. (optional) Push all  -> engine.push_all() (same lock, same exclude list)
  2. Godot from tools/godot_path.txt:
       --headless --path game --export-release "Windows Desktop" build/syndicate_new.exe
       --headless --path game --export-release "Android"         build/syndicate_new.apk
     (the live game/ folder, so every script / stage / data change goes in too)
  3. APK: Godot signs it (export preset), then apksigner verify (Godot's JDK + SDK).
  4. Promote: build/syndicate.X -> syndicate.X.bak_YYYYMMDD_HHMM, copy syndicate_new.X -> syndicate.X
     (.apk.idsig follows the apk).
One export at a time; progress / ETA polled via GET /api/build-progress.
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import threading
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
GAME = ROOT / "game"
BUILD = ROOT / "build"
HISTORY = BUILD / "studio_export_history.json"

TARGETS = {
    "exe": {"preset": "Windows Desktop", "new": "syndicate_new.exe", "final": "syndicate.exe", "log": "win"},
    "apk": {"preset": "Android", "new": "syndicate_new.apk", "final": "syndicate.apk", "log": "apk"},
}
# rough share of total time (from the 2026-10-30/31 logs: exe ~25-70 min incl. reimport, apk ~4 min after)
DEFAULT_SECS = {"push": 120.0, "exe": 1800.0, "apk": 600.0}

LOCK = threading.Lock()
STATE: dict = {"running": False}
_PROC: dict = {"p": None, "cancel": False}
_ANSI = re.compile(r"\x1b\[[0-9;]*m|\[[0-9;]*m")
_STEP = re.compile(r"^\[\s*(\d+)% \]\s*(\S+)\s*\|\s*(.*)$")
_STARTED = re.compile(r"Started .*\((\d+) steps\)")
_DONE = re.compile(r"^\[ DONE \]\s*(\S+)")


# ---------------------------------------------------------------- helpers
def godot_path() -> Path:
    p = Path((ROOT / "tools" / "godot_path.txt").read_text(encoding="utf-8").strip().strip('"'))
    if not p.is_file():
        raise RuntimeError(f"Godot not found at {p} (tools/godot_path.txt)")
    return p


def _editor_settings() -> dict:
    out = {}
    base = Path(os.environ.get("APPDATA", "")) / "Godot"
    for f in sorted(base.glob("editor_settings-4*.tres"), reverse=True):
        try:
            for line in f.read_text(encoding="utf-8", errors="ignore").splitlines():
                m = re.match(r'export/android/(java_sdk_path|android_sdk_path)\s*=\s*"(.*)"', line)
                if m:
                    out.setdefault(m.group(1), m.group(2))
        except OSError:
            pass
    return out


def _apksigner() -> tuple[Path | None, str | None]:
    es = _editor_settings()
    sdk = Path(es.get("android_sdk_path") or (Path(os.environ.get("LOCALAPPDATA", "")) / "Android" / "Sdk"))
    java = es.get("java_sdk_path") or os.environ.get("JAVA_HOME") or str(ROOT / "tools" / "jdk17")
    tools = sorted((sdk / "build-tools").glob("*/apksigner.bat"), key=lambda p: [int(x) if x.isdigit() else 0 for x in p.parent.name.split(".")])
    return (tools[-1] if tools else None), java


def _commands(targets: list[str]) -> list[list[str]]:
    g = str(godot_path())
    return [[g, "--headless", "--path", str(GAME), "--export-release", TARGETS[t]["preset"], str(BUILD / TARGETS[t]["new"])] for t in targets]


def _file_info(p: Path) -> dict | None:
    try:
        st = p.stat()
    except OSError:
        return None
    return {"name": p.name, "size": st.st_size, "mtime": st.st_mtime,
            "when": time.strftime("%Y-%m-%d %H:%M", time.localtime(st.st_mtime))}


def builds_info() -> dict:
    return {t: _file_info(BUILD / v["final"]) for t, v in TARGETS.items()}


def _history() -> dict:
    try:
        return json.loads(HISTORY.read_text(encoding="utf-8"))
    except Exception:
        return {}


def _save_history(key: str, secs: float) -> None:
    h = _history()
    runs = (h.get(key) or [])[-4:] + [round(secs, 1)]
    h[key] = runs
    try:
        HISTORY.write_text(json.dumps(h, indent=1), encoding="utf-8")
    except OSError:
        pass


def _expected(key: str) -> float:
    runs = _history().get(key) or []
    return sum(runs) / len(runs) if runs else DEFAULT_SECS[key]


# ---------------------------------------------------------------- progress
def export_progress() -> dict:
    p = json.loads(json.dumps(STATE, default=str))
    if p.get("started"):
        now = time.time() if p.get("running") else p.get("finished", time.time())
        p["elapsed"] = round(now - p["started"], 1)
        stages = p.get("stages") or []
        total_w = sum(s["weight"] for s in stages) or 1.0
        done_w = sum(s["weight"] * min(1.0, max(0.0, s.get("frac", 0.0))) for s in stages)
        pct = 100.0 * done_w / total_w
        if not p.get("running") and p.get("ok"):
            pct = 100.0
        p["percent"] = round(pct, 1)
        eta = None
        if p.get("running"):
            # remaining = unfinished stage expected time, corrected by the live rate once we have one
            rem_expected = sum(s["weight"] * (1.0 - min(1.0, s.get("frac", 0.0))) for s in stages)
            if pct >= 3 and p["elapsed"] > 20:
                live = p["elapsed"] / (pct / 100.0) - p["elapsed"]
                eta = 0.5 * live + 0.5 * rem_expected
            else:
                eta = rem_expected
        p["eta"] = round(eta, 1) if eta is not None else None
    p["builds"] = builds_info()
    return p


def _stage(key: str) -> dict:
    for s in STATE.get("stages") or []:
        if s["key"] == key:
            return s
    raise KeyError(key)


def _godot_frac(phase: str, pct: float) -> float:
    # scan 0-.12, reimport .12-.55, pack/export .55-.97, verify+promote .97-1
    bands = {"scan": (0.0, 0.12), "reimport": (0.12, 0.55), "pack": (0.55, 0.97)}
    lo, hi = bands.get(phase, (0.0, 0.12))
    return lo + (hi - lo) * max(0.0, min(1.0, pct / 100.0))


def _phase_of(step: str) -> str:
    if step == "reimport":
        return "reimport"
    if step in ("savepack", "export") or step.startswith("export"):
        return "pack"
    return "scan"


# ---------------------------------------------------------------- runner
def _run_godot(target: str, stamp: str) -> dict:
    t = TARGETS[target]
    st = _stage(target)
    out = BUILD / t["new"]
    log = BUILD / f"export_{t['log']}_{stamp}_studio.log"
    cmd = _commands([target])[0]
    st.update({"log": log.name, "phase": "starting Godot", "frac": 0.0, "cmd": cmd})
    t0 = time.time()
    env = dict(os.environ)
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    step_n: dict = {}
    step_seen: dict = {}
    best = 0.0
    with log.open("w", encoding="utf-8", errors="replace") as fh:
        fh.write("Studio export: " + subprocess.list2cmdline(cmd) + "\n")
        p = subprocess.Popen(cmd, cwd=str(ROOT), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             env=env, creationflags=flags, bufsize=1, text=True, encoding="utf-8", errors="replace")
        _PROC["p"] = p
        for raw in p.stdout:
            fh.write(raw)
            line = _ANSI.sub("", raw).strip()
            m = _STEP.match(line)
            if m:
                pct, step, msg = float(m.group(1)), m.group(2), m.group(3)
                sm = _STARTED.search(msg)
                if sm:
                    step_n[step] = int(sm.group(1))
                    step_seen[step] = 0
                else:
                    step_seen[step] = step_seen.get(step, 0) + 1
                if step_n.get(step):
                    pct = max(pct, min(99.0, 100.0 * step_seen.get(step, 0) / step_n[step]))
                phase = _phase_of(step)
                frac = _godot_frac(phase, pct)
                best = max(best, frac)
                st["frac"] = best
                st["phase"] = {"scan": "scanning project", "reimport": "re-importing changed art", "pack": "packing game files"}[phase]
                st["detail"] = f"{step} {int(pct)}%" + (f" · {msg[-80:]}" if msg else "")
            elif line.startswith("ERROR"):
                st["errors"] = int(st.get("errors") or 0) + 1
                st["last_error"] = line[:300]
        rc = p.wait()
    _PROC["p"] = None
    if _PROC["cancel"]:
        raise RuntimeError("Export cancelled.")
    fresh = out.is_file() and out.stat().st_mtime >= t0 - 1 and out.stat().st_size > 1_000_000
    if rc != 0 or not fresh:
        raise RuntimeError(f"Godot {t['preset']} export failed (exit {rc}{'' if fresh else ', no new ' + out.name}). See build/{log.name}")
    st["frac"] = 0.97
    return {"log": log.name, "secs": time.time() - t0}


def _verify_apk(st: dict) -> str:
    signer, java = _apksigner()
    if not signer:
        return "apksigner not found - Godot's own sign + verify step was used"
    st["phase"] = "verifying APK signature"
    env = dict(os.environ)
    if java:
        env["JAVA_HOME"] = java
    r = subprocess.run([str(signer), "verify", str(BUILD / TARGETS["apk"]["new"])], capture_output=True, text=True,
                       env=env, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0), timeout=900)
    txt = (r.stdout + r.stderr).strip()
    if r.returncode != 0:
        if "DOES NOT VERIFY" in txt or "ERROR:" in txt and "JAVA_HOME" not in txt:
            raise RuntimeError("APK signature did not verify: " + txt[-300:])
        return "apksigner could not run (" + txt[-120:] + ") - Godot's own verify passed"
    return "apksigner verify OK"


def _promote(target: str, stamp: str) -> dict:
    t = TARGETS[target]
    st = _stage(target)
    st["phase"] = "replacing " + t["final"]
    pairs = [(t["new"], t["final"])]
    if target == "apk":
        pairs.append((t["new"] + ".idsig", t["final"] + ".idsig"))
    moved = []
    for new, final in pairs:
        src, dst = BUILD / new, BUILD / final
        if not src.is_file():
            raise RuntimeError(f"Godot export did not write build/{new} — build\\{final} was not replaced.")
        src_stat = src.stat()
        if src_stat.st_size < 1_000_000:
            raise RuntimeError(f"build/{new} looks too small ({src_stat.st_size} bytes) — export may have failed.")
        bak = None
        if dst.exists():
            bak = BUILD / f"{final}.bak_{stamp}"
            dst.rename(bak)
        try:
            shutil.copy2(src, dst)
        except Exception:
            if bak and not dst.exists():
                bak.rename(dst)
            raise
        if not dst.is_file():
            raise RuntimeError(f"Failed to promote build/{new} -> build/{final}.")
        dst_stat = dst.stat()
        if dst_stat.st_size != src_stat.st_size:
            raise RuntimeError(f"Promoted build/{final} size mismatch (copy incomplete).")
        moved.append({
            "file": final,
            "backup": bak.name if bak else None,
            "size": dst_stat.st_size,
            "mtime": dst_stat.st_mtime,
        })
    if not moved:
        raise RuntimeError("Nothing was promoted into build\\ — syndicate.exe / .apk unchanged.")
    st["frac"] = 1.0
    return {"promoted": moved}


def _job(targets: list[str], push: bool, include_excluded: bool, stamp: str) -> None:
    result = {"targets": {}}
    try:
        if push:
            from engine import push_all, push_progress  # same Push all as the button
            st = _stage("push")
            st["phase"] = "Push all (sprites -> game)"
            stop = threading.Event()

            def watch():
                while not stop.wait(1.0):
                    pp = push_progress()
                    st["frac"] = min(0.99, float(pp.get("percent") or 0) / 100.0)
                    st["detail"] = f"{pp.get('fighter') or ''} {pp.get('done_clips') or 0}/{pp.get('total_clips') or 0} clips"
            w = threading.Thread(target=watch, daemon=True)
            w.start()
            t0 = time.time()
            try:
                res = push_all(include_excluded=include_excluded)
            finally:
                stop.set()
            _save_history("push", time.time() - t0)
            st["frac"] = 1.0
            result["push"] = {"fighters": len(res.get("fighters") or []), "clips": res.get("clips"),
                              "errors": len(res.get("errors") or []), "excluded": len(res.get("excluded") or [])}
        for target in targets:
            if _PROC["cancel"]:
                raise RuntimeError("Export cancelled.")
            STATE["current"] = target
            r = _run_godot(target, stamp)
            if target == "apk":
                r["verify"] = _verify_apk(_stage("apk"))
            r.update(_promote(target, stamp))
            fin = BUILD / TARGETS[target]["final"]
            if not fin.is_file():
                raise RuntimeError(f"build/{TARGETS[target]['final']} missing after promote.")
            r["artifact"] = _file_info(fin)
            _save_history(target, r["secs"])
            r["secs"] = round(r["secs"], 1)
            result["targets"][target] = r
        if not result.get("targets"):
            raise RuntimeError("Export finished but no build artifacts were updated.")
        STATE["ok"] = True
    except Exception as err:  # noqa: BLE001
        STATE["ok"] = False
        STATE["error"] = str(err)
    finally:
        STATE["result"] = result
        STATE["running"] = False
        STATE["current"] = None
        STATE["finished"] = time.time()
        _PROC["p"] = None
        try:
            (BUILD / "studio_export_last.json").write_text(json.dumps(export_progress(), indent=1, default=str), encoding="utf-8")
        except Exception:
            pass
        LOCK.release()


def start_export(targets, push: bool = False, include_excluded: bool = False, dry_run: bool = False) -> dict:
    targets = [t for t in ("exe", "apk") if t in set(targets or [])]
    if not targets:
        raise ValueError("Pick exe, apk, or both.")
    cmds = _commands(targets)
    if dry_run:
        signer, java = _apksigner()
        return {"ok": True, "dry_run": True, "targets": targets, "push": push, "cwd": str(ROOT),
                "commands": [subprocess.list2cmdline(c) for c in cmds],
                "promote": [f"build/{TARGETS[t]['new']} -> build/{TARGETS[t]['final']} (old -> .bak_<stamp>)" for t in targets],
                "apk_verify": (f"{signer} verify (JAVA_HOME={java})" if signer and "apk" in targets else None),
                "busy": LOCK.locked(), "builds": builds_info()}
    need = sum(((BUILD / TARGETS[t]["final"]).stat().st_size if (BUILD / TARGETS[t]["final"]).exists() else 2_000_000_000) * 2 for t in targets)
    free = shutil.disk_usage(str(BUILD)).free
    if free < need + 1_000_000_000:
        raise ValueError(f"Not enough disk space on the build drive ({free // 2**30} GB free, need ~{(need // 2**30) + 1} GB). Clear old build/*.bak_* files.")
    if not LOCK.acquire(blocking=False):
        raise RuntimeError("An exe/apk update is already running. Watch the progress bar.")
    try:
        from engine import PUSH_ALL_LOCK
        if push and PUSH_ALL_LOCK.locked():
            raise RuntimeError("Push all is running right now. Let it finish, then press Update again.")
        stamp = time.strftime("%Y%m%d_%H%M")
        stages = []
        if push:
            stages.append({"key": "push", "label": "Push all", "weight": _expected("push"), "frac": 0.0})
        for t in targets:
            stages.append({"key": t, "label": "syndicate." + t, "weight": _expected(t), "frac": 0.0})
        STATE.clear()
        STATE.update({"running": True, "started": time.time(), "targets": targets, "push": push,
                      "stamp": stamp, "stages": stages, "current": "push" if push else targets[0],
                      "ok": None, "error": None})
        _PROC["cancel"] = False
        threading.Thread(target=_job, args=(targets, push, include_excluded, stamp), daemon=True).start()
    except Exception:
        LOCK.release()
        raise
    return {"ok": True, "started": True, "progress": export_progress()}


def cancel_export() -> dict:
    if not STATE.get("running"):
        return {"ok": True, "running": False}
    _PROC["cancel"] = True
    p = _PROC.get("p")
    if p and p.poll() is None:
        try:
            subprocess.run(["taskkill", "/PID", str(p.pid), "/T", "/F"], capture_output=True, timeout=30)
        except Exception:
            p.kill()
    return {"ok": True, "cancelling": True, "note": "Old syndicate.exe / .apk are kept; a cancelled build is never promoted."}
