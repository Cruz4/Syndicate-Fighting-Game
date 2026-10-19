# SYNDICATE sprite briefs

Twenty production briefs for generating **512×512** camera-facing fighter cels. Shared fighting-system rules, canvas lock, and cel budgets are in every file. Character identity, live frame data, specials, master prompt, ACTION lines, and combo routes are unique.

Use **one clip per generation**. Cel budgets are the engine bible (`8 / 14 / 20 / 24 / 16`), not the old short pack counts. Frame numbers (`startup / active / recovery`) come from the live fighter JSON.

**Cels are drawings. Ticks are gameplay. Do not mix them.**

- Copy the `startup / active / recovery` numbers printed in each brief. They are live fighter JSON. Do not invent new timings, speed a move up, or add recovery to make it more punishable.
- Cel count is how many PNGs to draw. The engine maps those cels onto the existing tick counts. More drawings does not make a move slower. Fewer drawings does not make it safer, faster, or a better counter.
- Landing and counter-hit are engine rules, not art jobs. A jump clip may show landing compression. A parry clip may show a brace. Do not encode land-lag, plus-frames, counter windows, or parry length into the cel count.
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

Ground refs (when they exist) live under `tools/ai_ground/`. If a ref is attached, that face and costume win.
