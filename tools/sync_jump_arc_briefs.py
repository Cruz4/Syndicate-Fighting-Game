"""Add jump_forward / jump_backward rows and ACTION lines to every sprite brief."""

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

BRIEF_DIRS = [
    ROOT / "docs" / "sprite_briefs",
    ROOT / "Characters" / "ChatGPT w Bible for characters and moveset" / "sprite_briefs",
    ROOT
    / "Characters"
    / "ChatGPT w Bible for characters and moveset"
    / "SYNDICATE_Current_Briefs_2026-10-20"
    / "sprite_briefs",
]

JUMP_ROW_RE = re.compile(
    r"^\| `jump` \| \d+ \| .+\|?\s*$",
    re.MULTILINE,
)

LOCO_JUMP_FORWARD = (
    "| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs "
    "trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never "
    "rotate the PNG), open out, braking landing (legs forward, torso back), recover. "
    "**14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |"
)
LOCO_JUMP_BACKWARD = (
    "| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward "
    "while still facing the opponent, tuck, **drawn** full backflip at the apex (four "
    "~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every "
    "cel. See ANIMATION_BIBLE § Jump arcs. |"
)

ILL_MASK_FORWARD = (
    "| `jump_forward` | 14 | Diagonal forward jump: compress mask and spring; torso and "
    "microphone lean forward, chain and cable trail behind; tuck; draw a full front flip "
    "at the apex with the mask as head (four distinct angles, no PNG rotation); open out; "
    "braking landing with boots forward and mask leaning back; recover mic guard. Face "
    "RIGHT every cel. ANIMATION_BIBLE § Jump arcs. |"
)
ILL_MASK_BACKWARD = (
    "| `jump_backward` | 14 | Diagonal back jump: spring back while mask and eyes stay "
    "aimed right at the opponent; legs throw forward; tuck; draw a full backflip at the "
    "apex; open out; skid-brace landing; recover guard. Never face left. ANIMATION_BIBLE "
    "§ Jump arcs. |"
)

ILL_MASK_FIRE_FORWARD = (
    "| `jump_forward` | 14 | Diagonal forward jump: squash connected flame torso and "
    "launch forward; crown and flame ribbons stream behind solid boots; tuck; draw a full "
    "front flip at the apex (four cel poses, flame reforms each angle); open out; braking "
    "landing; recover bent-knee guard. Face RIGHT. ANIMATION_BIBLE § Jump arcs. |"
)
ILL_MASK_FIRE_BACKWARD = (
    "| `jump_backward` | 14 | Diagonal back jump: rise body-back with legs forward while "
    "flame face stays aimed right; tuck; draw full backflip at the apex; flame trails the "
    "rotation; open out; settle on both boots; recover. Never face left. ANIMATION_BIBLE § "
    "Jump arcs. |"
)

ACTION_FORWARD = (
    "- **jump_forward (14):** `{hint}Diagonal forward jump per ANIMATION_BIBLE Jump arcs: "
    "crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front "
    "somersault at the apex in four distinct poses (the game never rotates the PNG), open "
    "out, fall, land with legs forward and torso leaning back, compress, recover to guard. "
    "Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`"
)
ACTION_BACKWARD = (
    "- **jump_backward (14):** `{hint}Diagonal back jump per ANIMATION_BIBLE Jump arcs: "
    "takeoff leaning back with legs thrown forward while still facing right at the opponent, "
    "tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, "
    "skid-brace landing, recover. Never turn to face left.`"
)


def jump_flavor_hint(jump_line: str) -> str:
    m = re.search(r"\| `jump` \| \d+ \| (.+?) \|", jump_line)
    if not m:
        return ""
    body = m.group(1)
    body = re.sub(r"\*\*Exactly 6 cels:\*\*.*", "", body).strip()
    body = body.rstrip(".")
    if not body or body.lower().startswith("neutral jump"):
        return ""
    # First clause only — keeps ACTION lines short.
    clause = body.split(".")[0].strip()
    if not clause:
        return ""
    return clause[0].upper() + clause[1:] + ". "


def ill_mask_rows(stem: str) -> tuple[str, str]:
    if stem == "21_ill_mask_fire":
        return ILL_MASK_FIRE_FORWARD, ILL_MASK_FIRE_BACKWARD
    if stem == "21_ill_mask":
        return ILL_MASK_FORWARD, ILL_MASK_BACKWARD
    return LOCO_JUMP_FORWARD, LOCO_JUMP_BACKWARD


def insert_locomotion_rows(text: str, path: Path) -> tuple[str, bool]:
    if "jump_forward" in text:
        return text, False
    m = JUMP_ROW_RE.search(text)
    if not m:
        return text, False
    jump_line = m.group(0)
    fwd, back = ill_mask_rows(path.stem)
    if path.stem not in ("21_ill_mask", "21_ill_mask_fire"):
        fwd, back = LOCO_JUMP_FORWARD, LOCO_JUMP_BACKWARD
    insert = f"{jump_line}\n{fwd}\n{back}"
    return text[: m.start()] + insert + text[m.end() :], True


def insert_action_lines(text: str, jump_line: str) -> tuple[str, bool]:
    if "**jump_forward (14):**" in text:
        return text, False
    if "## Master generation prompt" in text and "| Clip | Cels | ACTION |" in text:
        # ill Mask forms: locomotion table ACTION column is enough.
        return text, False
    hint = jump_flavor_hint(jump_line)
    block = ACTION_FORWARD.format(hint=hint) + "\n" + ACTION_BACKWARD.format(hint=hint) + "\n"
    marker = "**parry_stun"
    idx = text.find(marker)
    if idx == -1:
        return text, False
    line_end = text.find("\n", idx)
    if line_end == -1:
        return text, False
    return text[: line_end + 1] + block + text[line_end + 1 :], True


def process_file(path: Path) -> str:
    text = path.read_text(encoding="utf-8")
    m = JUMP_ROW_RE.search(text)
    if not m:
        return "skip (no jump row)"
    jump_line = m.group(0)
    text, loco = insert_locomotion_rows(text, path)
    text, act = insert_action_lines(text, jump_line)
    if loco or act:
        path.write_text(text, encoding="utf-8")
        parts = []
        if loco:
            parts.append("locomotion")
        if act:
            parts.append("ACTION")
        return "updated " + "+".join(parts)
    return "ok"


def main() -> None:
    for d in BRIEF_DIRS:
        if not d.is_dir():
            print(f"missing {d}")
            continue
        for path in sorted(d.glob("*.md")):
            if path.name == "README.md":
                continue
            print(f"{path.relative_to(ROOT)}: {process_file(path)}")


if __name__ == "__main__":
    main()
