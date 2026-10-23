"""Stop every image gen. Safe when the forge server is down.

Marks in-progress jobs cancelled, writes STOP_GENS, pauses config.local.json,
and kills leftover redraw.py / _wait_sd.py processes so they cannot keep billing.
Leaves the forge API and Sprite Studio running.
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import policy  # noqa: E402

_DRAW_MARKERS = ("redraw.py", "_wait_sd.py")
_KEEP_MARKERS = ("sprite_studio", "forge\\server.py", "forge/server.py")
_SKIP_STATES = frozenset({"cancelled", "failed", "ready", "deleted"})


def _python_processes() -> list[tuple[int, str]]:
    rows: list[tuple[int, str]] = []
    if sys.platform == "win32":
        ps = (
            "Get-CimInstance Win32_Process | "
            "Where-Object { $_.Name -match '^(python|pythonw)\\.exe$' } | "
            "ForEach-Object { '{0}`t{1}' -f $_.ProcessId, ($_.CommandLine) }"
        )
        try:
            proc = subprocess.run(
                ["powershell", "-NoProfile", "-Command", ps],
                capture_output=True,
                text=True,
                timeout=20,
            )
        except (OSError, subprocess.TimeoutExpired):
            return rows
        for line in (proc.stdout or "").splitlines():
            if "\t" not in line:
                continue
            pid_s, cmd = line.split("\t", 1)
            try:
                rows.append((int(pid_s.strip()), cmd or ""))
            except ValueError:
                continue
        return rows
    try:
        proc = subprocess.run(["ps", "-ax", "-o", "pid=,command="], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return rows
    for line in (proc.stdout or "").splitlines():
        raw = line.strip()
        if not raw:
            continue
        parts = raw.split(None, 1)
        if len(parts) < 2:
            continue
        try:
            rows.append((int(parts[0]), parts[1]))
        except ValueError:
            continue
    return rows


def _kill_pid(pid: int) -> None:
    if sys.platform == "win32":
        subprocess.run(["taskkill", "/PID", str(pid), "/F"], capture_output=True, timeout=10)
        return
    try:
        os.kill(pid, 15)
    except OSError:
        pass


def kill_draw_processes(keep_pids: set[int] | None = None) -> list[dict]:
    keep = set(keep_pids or ())
    keep.add(os.getpid())
    try:
        keep.add(os.getppid())
    except OSError:
        pass
    killed: list[dict] = []
    for pid, cmdline in _python_processes():
        if pid in keep:
            continue
        low = (cmdline or "").lower().replace("/", "\\")
        if any(marker in low for marker in _KEEP_MARKERS):
            continue
        if not any(marker in low for marker in _DRAW_MARKERS):
            continue
        try:
            _kill_pid(pid)
        except Exception:
            continue
        killed.append({"pid": pid, "cmd": (cmdline or "")[:160]})
    return killed


def cancel_jobs_on_disk(storage: Path) -> list[str]:
    jobs = Path(storage) / "forge" / "jobs"
    if not jobs.is_dir():
        return []
    ids: list[str] = []
    for folder in jobs.iterdir():
        path = folder / "job.json"
        if not path.is_file():
            continue
        try:
            job = json.loads(path.read_text(encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            continue
        if not isinstance(job, dict):
            continue
        st = str(job.get("state") or "")
        if st in _SKIP_STATES and not job.get("running"):
            continue
        job["state"] = "cancelled"
        job["running"] = False
        job["draw_started"] = 0
        job["message"] = "Cancelled. No more pictures will be drawn."
        jid = str(job.get("id") or folder.name)
        job["id"] = jid
        try:
            path.write_text(json.dumps(job), encoding="utf-8")
        except OSError:
            continue
        ids.append(jid)
    return ids


def stop_all(storage: Path | None = None) -> dict:
    policy.pause_drawing()
    killed = kill_draw_processes()
    cancelled = cancel_jobs_on_disk(storage) if storage else []
    return {"ok": True, "paused": True, "killed": killed, "cancelled": cancelled}


def main() -> None:
    parser = argparse.ArgumentParser(description="Cancel every forge / redraw gen.")
    parser.add_argument("--storage", default="", help="Godot user data dir that holds forge/jobs")
    args = parser.parse_args()
    storage = Path(args.storage) if args.storage else None
    print(json.dumps(stop_all(storage)))


if __name__ == "__main__":
    main()
