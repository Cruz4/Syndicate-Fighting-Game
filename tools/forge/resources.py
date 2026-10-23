"""Lightweight host stats for the forge status panel."""
from __future__ import annotations

import os
import shutil
import subprocess
import sys


def _cpu_percent() -> float:
    try:
        import psutil  # type: ignore

        return float(psutil.cpu_percent(interval=0.0))
    except Exception:
        return 0.0


def _ram() -> dict:
    try:
        import psutil  # type: ignore

        v = psutil.virtual_memory()
        return {
            "used_mb": int(v.used / (1024 * 1024)),
            "total_mb": int(v.total / (1024 * 1024)),
            "percent": float(v.percent),
        }
    except Exception:
        total = 0
        try:
            total = int(shutil.disk_usage("/").total)  # noqa: S108
        except OSError:
            pass
        return {"used_mb": 0, "total_mb": 0, "percent": 0.0}


def _gpu() -> dict | None:
    if sys.platform == "win32":
        cmd = [
            "nvidia-smi",
            "--query-gpu=utilization.gpu,memory.used,memory.total,name",
            "--format=csv,noheader,nounits",
        ]
    else:
        cmd = [
            "nvidia-smi",
            "--query-gpu=utilization.gpu,memory.used,memory.total,name",
            "--format=csv,noheader,nounits",
        ]
    try:
        raw = subprocess.check_output(cmd, stderr=subprocess.DEVNULL, timeout=2.0, text=True)
    except (OSError, subprocess.SubprocessError):
        return None
    line = raw.strip().splitlines()[0] if raw.strip() else ""
    parts = [p.strip() for p in line.split(",")]
    if len(parts) < 4:
        return None
    return {
        "util_percent": float(parts[0]),
        "mem_used_mb": int(float(parts[1])),
        "mem_total_mb": int(float(parts[2])),
        "name": parts[3],
    }


def snapshot() -> dict:
    gpu = _gpu()
    return {
        "cpu_percent": _cpu_percent(),
        "ram": _ram(),
        "gpu": gpu,
        "python_mb": _process_ram_mb(),
    }


def _process_ram_mb() -> int:
    try:
        import psutil  # type: ignore

        return int(psutil.Process(os.getpid()).memory_info().rss / (1024 * 1024))
    except Exception:
        return 0
