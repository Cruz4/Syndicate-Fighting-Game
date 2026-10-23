# Why it looks rough (and how to fix it for real)

You are right to call out the default look. **Kenney “Mini Characters” + Furniture Kit** are **programmer placeholders** (CC0 blocks). They are not Habbo / Coke Music quality and were never meant to ship as final art.

## What the agent can finish without you

- Gameplay, multiplayer, building, shop, bridge, one-click **PLAY.bat**
- Placeholder art **in repo** so the world is walkable today
- Lighting, backdrop, shadows, and GLB viewport polish (visual pass v2 in code)

## What actually fixes “looks like shit”

| Path | Result |
|------|--------|
| **Custom isometric art** (your artist or commission) | On-brand avatars + furni — drop in `client/assets/incoming/` |
| **Paid asset packs** (itch.io / Unity-style iso packs, license check) | Faster than commission, still needs catalog wiring |
| **AI-assisted sheets + human cleanup** | OK for prototypes; not automatic in this repo |

There is **no** free pack that magically equals 2000s Coke Music polish. That was bespoke 2D art at scale.

## Target spec (send to an artist)

- **Avatar:** isometric, ~48–64px foot on **64×32** diamond grid; idle + walk; optional paper-doll layers
- **Furni:** four rotations `*_NE.png` … `*_SW.png`, same light direction as floor tiles
- **Vibe:** neon studio / grunge apartment — **not** Coca-Cola IP

See [ASSETS-FROM-YOU.md](./ASSETS-FROM-YOU.md) when files exist. Until then, expect blocky Kenney.

## In-game vs marketing

The composite preview image was **layout demo** from raw PNGs. Godot pass v2 adds mood lighting and shadows; **replace art** to get a real jump in quality.
