# Repository strategy

## Three products — keep them separate

| Repo | Product | Use |
|------|---------|-----|
| [Cruz4/Studio-4000](https://github.com/Cruz4/Studio-4000) | DAW | Windows app; Bridge launches it |
| [Cruz4/BAR-4-BAR-CURSOR-5-29-2026](https://github.com/Cruz4/BAR-4-BAR-CURSOR-5-29-2026) | AKAsheet | Web social; phone WebView |
| [Cruz4/Syndicate-Fighting-Game](https://github.com/Cruz4/Syndicate-Fighting-Game) | 2D fighter | **Not** the Studio World game |

## Why `studio-world/` lives inside Syndicate-Fighting-Game today

Convenience for this cloud agent (one checkout). **Canonical home (after split):**

1. **`Cruz4/Studio-World`** — create with [SPLIT-REPO.md](./SPLIT-REPO.md) (does not overwrite other repos).
2. Promote `studio-world/` contents to that repo **root**.
3. Keep **Syndicate-Fighting-Game** for the fighter; delete `studio-world/` there only when you want a lean checkout.

That way you open the **fighter repo** in Cursor for combat work, and **Studio-World** for the MMO — no cross-noise in PRs or Godot projects (`game/` vs `studio-world/client/`).

## Is Syndicate-Fighting-Game useful for Studio World?

| Useful | Not useful |
|--------|------------|
| Godot 4.7 experience on your machine | Fighter sprites as isometric avatars |
| Optional music/voice files | Combat sim, fighter JSON, hitboxes |
| Proof you ship in Godot | `game/scenes/main.tscn` fighting loop |

## Is Syndicate useful **for the fighting game**?

**Yes — that is its job.** Load **Syndicate-Fighting-Game** (alone) when working on:

- Roster, moves, `game/data/fighters/`
- Sprite pipeline `tools/import_packs.py`
- Netplay, arcade, tests under `game/tests/`

The **`studio-world/`** folder does not help the fighter; ignore it or split it into another repo so the fighter checkout stays lean.

## Sign-out / accounts

- **Studio World (Phase 2):** no account system — display name only on join. Firebase + AKAsheet sign-in comes in Phase 4 (phone embed).
- **Fighting game:** character select / local play; no shared sign-out with Studio World unless you build a unified auth product later.

If you meant **“Syndicate”** (not sign-out): use **Syndicate-Fighting-Game** only for the fight game; spin out **Studio-World** for the social studio MMO.
