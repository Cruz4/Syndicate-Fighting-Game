# SYNDICATE sprite briefs

**This is the current pack.** Give the parent folder `Characters/ChatGPT w Bible for characters and moveset/` to another AI (`ANIMATION_BIBLE.md` + these briefs). `docs/sprite_briefs` and `docs/ANIMATION_BIBLE.md` are a mirror. If the two disagree, this folder wins.

Twenty-two selectable fighters, **23 production briefs** (ill Mask has a separate Fire-form brief) for generating **512×512** camera-facing fighter cels. Shared fighting-system rules, canvas lock, and cel budgets are in every file. Character identity, live frame data, specials, master prompt, ACTION lines, and combo routes are unique.

Use **one clip per generation**. Cel budgets are the engine bible (`8 / 14 / 20 / 24 / 16`), not the old short pack counts. Frame numbers (`startup / active / recovery`) come from the live fighter JSON.

**Shared system standby (every fighter, unique art):**

| Input | Clip | What to draw |
| --- | --- | --- |
| **2M / Down+Y** (top face button, Xbox Y / PS Triangle) | `uppercut` | Unique rising uppercut. 7/4/18 · **20 cels**. User can jump-cancel into air attacks. |
| **L+K / X+A** | `throw` | Unique close grab. Stick aims the toss **left, right, or up**. **16 cels**. No opponent body. Ground and air use this clip. |
| (victim) | `grabbed` | Getting grabbed / held. **14 cels**. |
| (victim) | `thrown` | Thrown tumble. **14 cels**. |
| (victim) | `thrown_up` | Optional straight-up launch. **14 cels**. |
| (victim, in air) | `air_hit_light` | Airborne light pop. Limbs loose, not a stand-flinch, not knockout. **8 cels**. |
| (victim, launched) | `air_hit_heavy` | Launched crumple. Body folds; never a stiff horizontal board. **14 cels**. |
| (victim, falling) | `air_tumble` | Looping ragdoll fall. Limbs flop out of phase. Not `knockout`. **14 cels**, loop. |
| **Parry in air** | `air_parry` | Airborne brace. **8 cels**. |
| (on a parried attacker) | `parry_stun` | Hands-open surprise, not dizzy. **8 cels**. |
| (character select) | `select` | Showcase loop for the big select-screen figures. Idle if empty. Roster tiles stay still. **8 cels**. |
| **8 / 9 / 7** (up / up-forward / up-back) | `jump` / `jump_forward` / `jump_backward` | Neutral jump stays the takeoff-land clip. Forward jump: body forward, legs trail, full front flip at the apex, braking landing (legs forward, body back). Back jump: body back, legs forward, still facing the opponent, full backflip at the apex, settling landing. **14 cels** each directional clip. Full phase table in ANIMATION_BIBLE.md, section Jump arcs. |

Those clips are empty slots in Sprite Studio until you drop art. Do not skip them when briefing an AI.

**Cels are drawings. Ticks are gameplay. Do not mix them.**

- Copy the `startup / active / recovery` numbers printed in each brief. They are live fighter JSON. Do not invent new timings, speed a move up, or add recovery to make it more punishable.
- Cel count is how many PNGs to draw. The engine maps those cels onto the existing tick counts. More drawings does not make a move slower. Fewer drawings does not make it safer, faster, or a better counter.
- Landing and counter-hit are engine rules, not art jobs. A jump clip may show landing compression. A parry clip may show a brace. Do not encode land-lag, plus-frames, counter windows, or parry length into the cel count.
- Throws are **X+A** (Light+Kick). Run-in, 5-frame startup, throw break, air-throw landing lag, and command-grab properties are engine rules. Draw the `throw` clip. Do not add a break pose or change cel count to encode those timings.
- `knockout` is the **grounded** settle. Airborne getting-hit must be `air_hit_light` / `air_hit_heavy` / `air_tumble`. A stiff horizontal knockout cel floating in the air is wrong. More drawings do not change hitstun.
- The game **does not spin** the PNG. Hit, daze, launch, and tumble must be drawn as new poses of the person looking hit. A standing or jump cel that the engine rotates around the chest is wrong.
- Do not change fighter JSON, sim speed, or combat logic to "match" a drawing. Art follows the live kit.

| # | File | Fighter |
| --- | --- | --- |
| 01 | [01_byte_brawler.md](01_byte_brawler.md) | Byte Brawler |
| 02 | [02_iron_bastion.md](02_iron_bastion.md) | Iron Bastion |
| 03 | [03_sauce_boss.md](03_sauce_boss.md) | Sauce Boss |
| 04 | [04_nocturne.md](04_nocturne.md) | Nocturne |
| 05 | [05_silent_verse.md](05_silent_verse.md) | Silent Verse |
| 06 | [06_tidal_captain.md](06_tidal_captain.md) | Tidal Captain |
| 07 | [07_commodious_spells.md](07_commodious_spells.md) | Commodious Spells |
| 08 | [08_mudjaw.md](08_mudjaw.md) | Mudjaw |
| 09 | [09_chrome_fang.md](09_chrome_fang.md) | Chrome Fang |
| 10 | [10_ampstorm.md](10_ampstorm.md) | Ampstorm |
| 11 | [11_gold_jackal.md](11_gold_jackal.md) | Gold Jackal |
| 12 | [12_redline.md](12_redline.md) | Redline |
| 13 | [13_pink_noir.md](13_pink_noir.md) | Pink Noir |
| 14 | [14_candy_crash.md](14_candy_crash.md) | Candy Crash |
| 15 | [15_bass_knuckle.md](15_bass_knuckle.md) | Bass Knuckle |
| 16 | [16_iron_empress.md](16_iron_empress.md) | Iron Empress |
| 17 | [17_razor_veil.md](17_razor_veil.md) | Razor Veil |
| 18 | [18_bass_riot.md](18_bass_riot.md) | Bass Riot |
| 19 | [19_algorithm.md](19_algorithm.md) | Algorithm |
| 20 | [20_inkwraith.md](20_inkwraith.md) | Inkwraith |
| 21 | [21_ill_mask.md](21_ill_mask.md) | ill Mask (selectable) |
| 21 | [21_ill_mask_fire.md](21_ill_mask_fire.md) | ill Mask (Fire) — same slot, Sprite Studio / transform only |
| 22 | [22_slipnote.md](22_slipnote.md) | Slipnote |

ill Mask occupies **one** select slot. FEVER BREAK (`236236H`) switches to the Fire kit; LAST EMBER / timeout returns to base. Form rules: [ILL_MASK_TRANSFORMATION.md](../ILL_MASK_TRANSFORMATION.md).

Ground refs (when they exist) live under `tools/ai_ground/`. If a ref is attached, that face and costume win.
