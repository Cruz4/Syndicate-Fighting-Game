"""Block until the local SD server is ready (and, with --idle, not busy with another job).

    python _wait_sd.py            # ready
    python _wait_sd.py --idle     # ready and idle for 3 consecutive checks (another forge job finished)
"""
import json
import sys
import time
import urllib.request

url = "http://127.0.0.1:8767/health"
want_idle = "--idle" in sys.argv
limit = 180 if not want_idle else 10800  # --idle may wait hours for a live forge job
calm = 0
for i in range(limit):
    try:
        with urllib.request.urlopen(url, timeout=8) as r:
            d = json.loads(r.read().decode())
        if i % 15 == 0 or not want_idle:
            print("health", i, d, flush=True)
        if d.get("ready"):
            if not want_idle:
                raise SystemExit(0)
            calm = calm + 1 if not d.get("busy") else 0
            if calm >= 3:
                print("SD idle", flush=True)
                raise SystemExit(0)
    except SystemExit:
        raise
    except Exception as exc:
        print("wait", i, type(exc).__name__, str(exc)[:80], flush=True)
    time.sleep(4)
print("SD never became ready", file=sys.stderr)
raise SystemExit(1)
