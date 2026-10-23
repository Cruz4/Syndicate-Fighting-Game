#!/usr/bin/env python3
import json
import re
from pathlib import Path

ROOT = Path(r"G:\Reverse Engine Anything\Syndicate Fighting Game")
src = ROOT / "updated-character_roster_blueprint.md"
out = ROOT / "game" / "data" / "combo_routes.json"
text = src.read_text(encoding="utf-8")
rx_char = re.compile(r"^### Character #\d+ — (.+)$")
rx_route = re.compile(r"^(\d+)\. \*\*(.+?)\*\* — (.*)$")
book = {}
cur = None
for ln in text.splitlines():
    m = rx_char.match(ln.strip())
    if m:
        cur = m.group(1).strip().lower().replace(" ", "_")
        book[cur] = []
        continue
    if not cur:
        continue
    r = rx_route.match(ln.strip())
    if not r:
        continue
    rest = r.group(3)
    bt = rest.find("`")
    bt2 = rest.find("`", bt + 1) if bt >= 0 else -1
    route = rest[bt + 1 : bt2] if bt >= 0 and bt2 > bt else rest
    book[cur].append({"name": r.group(2).strip(), "route": route})
out.write_text(json.dumps(book, indent=1), encoding="utf-8")
print({k: len(v) for k, v in book.items()})
