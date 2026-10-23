# itch.io isometric tag + Epic Isometric — do they help?

Short answer: **yes for look, but only if you pick the right type and license.** Neither link is a single “drop in and Habbo” pack for this Godot client.

Your links resolve roughly to:

- [itch.io — free assets tagged Isometric](https://itch.io/game-assets/free/tag-isometric) (831+ results; mixed quality and format)
- [Epic Isometric on Patreon](https://www.patreon.com/cw/epicisometric) (+ [free sample pack post](https://www.patreon.com/posts/48023715))

---

## What Studio World actually needs

| Need | Format |
|------|--------|
| Walkable floor/walls | Isometric **tile PNGs** on **64×32** diamond grid (or scalable with one consistent angle) |
| Avatars | **Walk + idle** (sprite sheet or GLB), iso or 3/4 view — not static tokens only |
| Furni | Iso PNGs, ideally **NE/NW/SE/SW** or one angle + code rotation |
| License | **Commercial OK** for a published game (read each pack’s license) |

Kenney is wired today via `furni_iso/` + `character-male-a.glb`.

---

## Epic Isometric (Patreon) — helps **mood**, awkward for **engine**

**Good for:**

- High-quality **hand-drawn iso look** (Diablo / BG vibe), way above Kenney blocks
- **Free sample pack**: 1 map JPG + hero/monster **token PNGs** — great to see if you like the style
- Paid tiers: **modular map pieces** (floors, walls, props) to compose rooms in Krita/GIMP

**Hard parts for Studio World:**

- Built for **Roll20 / Foundry** (drag PNG/JPG), not Godot sprite sheets
- Avatars are **static tokens**, not 8-dir walk cycles
- Maps are often **full JPG scenes**, not a reusable tile grid
- **License**: Patreon terms are usually **TTRPG / personal** — confirm **commercial video game** use before shipping (email creator or read latest tier FAQ)

**Verdict:** Download the **free sample** on your phone/PC and look at it. If you love the style, we can **cut props from modular pieces** into `incoming/furni/` and use tokens as **NPC portraits / UI**, not as walkable avatars without new animation art.

---

## itch.io “Isometric” tag — **some packs help, most don’t**

The tag is a junk drawer. Useful **categories**:

| Type on itch | Helps? | Why |
|--------------|--------|-----|
| **Isometric tile packs** (e.g. Screaming Brain floor/town, 32×32 iso tiles) | **Partial** | Floors/walls yes; may need scale + catalog wiring; check tile size vs 64×32 |
| **“90s iso” / RPG sprite packs** (e.g. Lords of Pain style) | **Maybe** | Closer vibe; still need walk cycles + license check |
| **Cozy / town iso** (e.g. Simple Cozy Farm 32×32) | **Maybe** | Sweeter look than Kenney; often farm-themed, not studio |
| **monogon voxel** (thousands of iso renders) | **Heavy** | Pretty in marketing shots; integration = pick iso renders, not raw .vox, then catalog |
| **Top-down / HD 8-dir** (not tagged iso only) | **No** | Wrong camera for this project |
| **8×8 TRPG packs** | **No** | Too small, wrong scale |
| **Kenney Isometric Prototypes** | **Marginal** | Same family as what you already have |

**Verdict:** itch is worth it if you **pick 1–2 named packs** (floor + characters), not the whole tag page.

---

## Practical path (minimal PC time)

1. **Epic Isometric:** grab [free sample ZIP](https://www.patreon.com/posts/48023715) — no paywall for sample.
2. **itch:** filter **free + isometric**, open 2–3 packs with **PNG tiles + license = commercial OK**.
3. Put ZIPs or extracted folders in **`client/assets/incoming/`** (or Drive link in Cursor).
4. Tell us which pack is for **floor / walls / avatar / furni** — we wire `furni_catalog.json` + scenes on branch.

---

## What will **not** fix visuals by itself

- Subscribing to Patreon without exporting **game-sized** pieces
- Downloading voxel OBJ without **isometric sprite renders**
- Any pack with **no commercial license** for your MMO

See also [ART-QUALITY.md](./ART-QUALITY.md).
