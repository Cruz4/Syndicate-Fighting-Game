# Studio World — integration & game blueprint

**Agent status: playable MVP is done.** You only run it on a PC → read **[START-HERE.md](./START-HERE.md)** (then double-click **[PLAY.bat](./PLAY.bat)**, press **F5** in Godot).

Planning package for an **isometric social studio MMO** (Coke Music / Habbo-style interaction patterns only—no Coca-Cola IP) that connects:

- **[Studio 4000](https://github.com/Cruz4/Studio-4000)** — native Windows DAW (record, mix, export, live collab)
- **[AKAsheet](https://github.com/Cruz4/BAR-4-BAR-CURSOR-5-29-2026)** — Next.js social workstation ([akasheet.com](https://akasheet.com))

This folder lives in **Syndicate-Fighting-Game** for now. **Split** into **`Cruz4/Studio-World`** without touching Studio-4000 or AKAsheet: [docs/SPLIT-REPO.md](./docs/SPLIT-REPO.md). Upstream product repos stay unchanged.

## Docs

| File | Purpose |
|------|---------|
| [docs/GAME-INTEGRATION.md](./docs/GAME-INTEGRATION.md) | End-to-end integration spec (embed, auth, AV, uploads) |
| [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md) | Services, data model, diagrams |
| [docs/GDD.md](./docs/GDD.md) | Game design: world, economy, sessions |
| [docs/PHASES.md](./docs/PHASES.md) | Build phases & acceptance tests |
| [docs/MASTER-PROMPT.md](./docs/MASTER-PROMPT.md) | Copy-paste agent prompt with exact repo URLs |
| [docs/ASSETS.md](./docs/ASSETS.md) | What art exists (placeholders) vs what you need to create |
| [docs/REPO-STRATEGY.md](./docs/REPO-STRATEGY.md) | Studio World vs Syndicate fighter vs Studio 4000 / AKAsheet |
| [docs/GODOT-AGENT-SKILLS.md](./docs/GODOT-AGENT-SKILLS.md) | [gamedev-skills Godot 4.7 agent skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/godot) — install + map to this project |
| [docs/MVP-COMPLETE.md](./docs/MVP-COMPLETE.md) | What this branch ships vs production backlog |
| [docs/UPSTREAM-PATCHES.md](./docs/UPSTREAM-PATCHES.md) | Suggested PRs for Studio-4000 and AKAsheet (not applied here) |
| [contracts/](./contracts/) | Protocols for Bridge, door states, postMessage |

## Local upstream clones (optional)

```bash
chmod +x scripts/clone-vendor.sh
./scripts/clone-vendor.sh
```

Clones land in `vendor/` (gitignored).

## Run Phase 1 (your Windows PC)

1. **Bridge** (launch Studio 4000 from the game):

   ```bash
   cd studio-world/bridge && npm install && npm start
   ```

2. **Godot client** — open `studio-world/client/` in Godot 4.7 and press F5.

   - Click tiles to walk; click the **PC** to focus Studio 4000 (via Bridge).
   - **P** — phone; **L** — door; **S** — shop; **B** — host simulates studio playback (Phase 3 bleed test).
   - Lobby → **Explore studio building** for multi-unit hallway (server required).

   Optional: `STUDIOWORLD_SIM_AUDIO=1 npm start` in `bridge/` keeps meter running without clicking PC.

3. **Game server** (Phase 2 — required for multiplayer):

   ```bash
   cd studio-world/server && npm install && npm start
   ```

   Run **two** Godot instances (or two PCs): one **Host studio**, one **Visit studio**.  
   Set door to **Recording** (L) on host, guest presses **K** to knock, host **Let in**.

Upstream **Studio-4000** and **BAR-4-BAR-CURSOR-5-29-2026** repos are unchanged; clone locally with `./scripts/clone-vendor.sh` if needed.

## Layout

```
studio-world/client/     Godot 4.7 isometric apartment (Phase 1)
studio-world/bridge/     localhost WebSocket → Studio 4000.exe
studio-world/server/     HTTP + WebSocket (MP, building, shop, labels)
studio-world/docs/       Blueprint + master prompt
```
