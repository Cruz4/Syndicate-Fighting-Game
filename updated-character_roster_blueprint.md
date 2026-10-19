# 20-CHARACTER HIP-HOP FIGHTING GAME MASTER PRODUCTION BLUEPRINT

This master document serves as the absolute structural and legal source of truth for your 2D/2.5D fighting game. All real-world names and trademarks have been aggressively expunged and replaced with entirely fictionalized archetypes, title-based aliases, and unique visual motifs. 

---

## GLOBAL CHARACTER REPRESENTATION RULE

**Human and human-presenting roster characters are Black by default, with the explicit character exceptions and specifications below.** When skin, hair, or facial features are visible, show deliberate variety across the African diaspora so the roster never looks duplicated.

- Byte Brawler is a light-skinned Black man with light-brown skin.
- Sauce Boss is a white man of Italian-American background.
- Candy Crash is a white man.
- Nocturne is explicitly a man and must never be generated as a woman. He remains a Black male vampire.
- Gold Jackal has a large, deliberate natural afro.
- Razor Veil has long, clearly visible braids.
- Commodious Spells is a Black male fighter based on Jordie Cruz's approved likeness reference and has long, active locs that visibly move throughout his animations.
- Algorithm is a fully nonhuman robot. Inkwraith is a nonhuman living graffiti entity; human ethnicity rules do not apply to those two characters.
- For all other human or human-presenting fighters, use a broad range of Black skin tones, undertones, facial features, hair textures, hairstyles, ages, builds, and presentation.
- Characters whose skin or hair is fully hidden by armor, helmets, masks, costumes, supernatural effects, or cybernetics remain Black in character identity; do not expose skin or hair solely to prove it visually.
- Preserve each character's costume, silhouette, personality, fighting style, equipment, and color palette while applying these representation rules.
- Add the character's specific skin tone, visible facial features, gender presentation, and hairstyle to `[CHARACTER DESIGN DESCRIPTIONS]` in every generation prompt where those traits can be seen.
- These global specifications control any conflicting appearance wording in an individual roster entry.

---

## GLOBAL AI IMAGE GENERATION PROMPT TEMPLATE

To ensure perfect visual consistency, matching perspective, art style, and clean assets that your AI programming agent can splice flawlessly, use this exact prompt template structure. Fill in the bracketed variables `[...]` for each character using the specifications provided in the roster below.

### The Master Prompt Template:
> **`Full 2D fighting game animation clip for [CHARACTER NAME], one action: [ACTION]. Each cel uses the exact same fixed canvas dimensions, transparent background, and clean alpha channel as every other frame for this character. Use a variable number of distinct drawings appropriate to the action; do not pad to match another action or character. Keep the character at the same scale, camera framing, root/pivot coordinate, and ground baseline in every cel. Do not trim or recenter frames individually. [CHARACTER DESIGN DESCRIPTIONS]. Highly stylized cel-shaded anime video game aesthetic, crisp line art, uniform cinematic flat colors, sharp lighting, consistent side-view fighting-game camera angle, centered character, consistent scale, no background elements, no text, no watermarks.`**

---

## ATTRIBUTE & FRAME MATRIX SPECS

### The 4-Stat Attributes System
*   **STR (Strength):** Damage output per individual hit [1 to 5].
*   **SPD (Speed):** Movement velocity and attack frame data speed [1 to 5].
*   **DEF (Defense):** Health pool size, guard durability, and hyper-armor [1 to 5].
*   **TECH (Technique):** Combo complexity, special meter utility, and zoning [1 to 5].

### Variable Action-Clip Animation Specs

**Do not build every character as one fixed 69-frame strip.** Make a separate animation clip for each action. Each clip may have a different number of unique drawings, and every character may have a different total number of drawings. Do not duplicate or pad drawings just to make sheets the same length.

The ranges below are starting targets for **unique drawn poses (cels)**, not mandatory counts. Choose the exact count for each clip based on the fighter's motion, weight, speed, and visual readability:

- Idle loop: 6–10 cels
- Forward/backward walk loop: 6–10 cels
- Crouch transition and crouch loop: 3–6 cels
- Jump takeoff, arc, and landing: 5–9 cels
- Dash: 4–8 cels
- Light/quick normal: 4–6 cels
- Heavy normal: 6–10 cels
- Low sweep or aerial strike: 5–9 cels
- Teleport: 5–9 cels
- Counter/parry: 5–8 cels
- Light-hit reaction: 3–5 cels
- Heavy-hit stagger/crumple: 5–9 cels
- Knockout: 6–10 cels
- Super move: 10–18 cels
- Finisher: 14–24 cels, or more when the action needs it

These are independent clips, not consecutive frame ranges in a shared master strip. For the sprite sheet, arrange each clip in its own labeled row or file; rows can have different lengths. Use the same fixed cel dimensions within each character as defined in the fixed-canvas rule below; default to 128x128 when the full moveset fits. Use transparent space consistently so the character does not jump around between poses.

### Fixed Canvas, Scale, and Anchor Rule

**Every frame for one character must use one identical canvas size and one consistent anchor.** The default target is 128x128 pixels per frame. Before drawing or rendering the full moveset, choose the character's canvas size and keep it unchanged across idle, movement, attacks, hit reactions, knockouts, supers, and finishers. If the character or a required pose cannot fit at 128x128 without cropping, choose a larger canvas once for that character and use that exact size for every one of their frames.

- Keep the camera angle, zoom, character scale, and horizontal facing consistent across all frames.
- Keep the character's root/pivot at the same canvas coordinate and the standing foot baseline aligned. Airborne poses may lift the feet naturally, but must retain the same root/pivot and canvas.
- Do not trim transparent margins, auto-fit, resize, or recenter each frame independently. Those steps move the pivot and make the character jitter in-game.
- Leave enough transparent padding for the widest and tallest pose in the moveset. Let the pose extend within the fixed canvas; do not move the whole canvas to accommodate an attack.
- Keep hit effects, projectiles, and large finisher props on separate transparent effect layers/files when they would change the character frame bounds or canvas size.
- Export one transparent PNG per cel using zero-padded ordered names, for example `ByteBrawler_Idle_001.png`, `ByteBrawler_Idle_002.png`, and `ByteBrawler_GlobalSync_001.png`.

**Alignment check before import:** overlay or play every clip at its intended size. Reject and correct any frame where the character's scale, root/pivot, standing foot baseline, or camera framing shifts unintentionally. Movement inside the pose is expected; movement of the entire character caused by inconsistent framing is not.


### Animation Drawings vs. Gameplay Frame Data

The game simulation should run at 60 updates per second. **Gameplay frames** describe startup, active hitbox time, recovery, hit-stun, and cancel windows. **Animation cels** are the distinct drawings used to show those events. They are separate values: a cel can display for multiple gameplay frames, and a fast attack can use only a few drawings across a longer gameplay move. Do not assume one drawing equals one gameplay frame.

For each move, record its startup / active / recovery timing separately from its cel count. Place the hitbox on the pose(s) that visibly connect. Use slower holds for anticipation and impact, then quicker transitions for fast movement where appropriate. Vary pose spacing, timing, and follow-through; changing the cel count alone does not guarantee fluid animation.

## THE 20-CHARACTER COMPLETE ROSTER BLUEPRINTS

### CHARACTER #1
*   **Fictional Identity Name:** BYTE BRAWLER
*   **Aesthetics:** A light-skinned Black male retro-futuristic arcade hacker with light-brown skin and short black curls tipped in electric cyan, wearing a giant yellow plastic visor, a high-collared neon windbreaker, and custom high-tops with pixelated neon screens on the sides.
*   **Stats:** STR: 2 | SPD: 4 | DEF: 2 | TECH: 5
*   **Fighting Style:** Digital Trickster / Gadget Zoner. Uses goofy internet memes and low-fi electronic gadgets to control the screen.
*   **Regular Moves (6):** 
    1. *Byte Kick* – A quick hop kick that leaves a trailing trail of 8-bit pixels.
    2. *Web Dash* – A forward slide that avoids high projectiles.
    3. *Console Parry* – A defensive stance that mirrors light projectile damage.
    4. *Retro Uppercut* – A rising fist stylized like an arcade game animation.
    5. *Data Stream* – A short forward teleport leaving a glitch effect.
    6. *Grid Sweep* – A low crouch sweep that temporarily slows opponent walking speed.
*   **Super Moves (2):**
    *   *Viral Upload*: Throws an exploding retro handheld console across the stage.
    *   *The Trendsetter*: Summons a flying pixelated drone that drops flashbang items.
*   **Finisher Move (1):** 
    *   *Global Sync*: Traps the opponent inside a massive, collapsing 1990s desktop monitor screen that violently detonates.
*   **Specific AI Prompt Segment:** `A light-skinned Black male retro-futuristic arcade hacker, slender build, light-brown skin visible on the lower face and hands, short tightly curled black hair with electric-cyan tips, wearing an oversized bright neon-yellow plastic visor covering the upper face, a high-collared 90s neon-blue windbreaker jacket, and bulky custom high-top sneakers displaying glowing pixelated neon grid screens on the side profile.`

### CHARACTER #2
*   **Fictional Identity Name:** IRON BASTION
*   **Aesthetics:** A rugged, heavy-duty post-apocalyptic survivalist covered in military-grade ballistic vests, tactical knee pads, and heavy chrome arm guards. His face is completely hidden behind a heavily scratched riot helmet.
*   **Stats:** STR: 5 | SPD: 2 | DEF: 5 | TECH: 1
*   **Fighting Style:** Heavy Juggernaut / Brawler. Relies on unstoppable hyper-armor attacks and punishing physical blows.
*   **Regular Moves (6):**
    1. *Shield Charge* – A forward bull-rush that absorbs one incoming hit.
    2. *Basement Slam* – A heavy overhead double-axe handle punch.
    3. *Club Sweep* – A slow, heavy low kick that causes a hard knockdown.
    4. *Riot Uppercut* – A crushing vertical forearm strike.
    5. *Iron Stand* – A short-range command teleport where he sinks into a steel bunker door.
    6. *Tactical Stomp* – Creates a short-range shockwave along the ground.
*   **Super Moves (2):**
    *   *Bulletproof*: Grants temporary complete damage resistance against projectiles for 5 seconds.
    *   *Vanguard Strike*: A devastating running clothesline that crashes through blocks.
*   **Finisher Move (1):**
    *   *The Gold Mine*: Slams the ground, trapping the opponent in a collapsing vault of heavy bullion bars before dealing a final explosive shield bash.
*   **Specific AI Prompt Segment:** `A rugged post-apocalyptic survivalist brawler, heavily built muscular build, wearing layers of thick military-grade tactical ballistic vests, heavy solid-chrome arm guards, and a dark scratched tactical riot helmet with a blacked-out visor completely obscuring the face.`

### CHARACTER #3
*   **Fictional Identity Name:** SAUCE BOSS
*   **Aesthetics:** A towering, mountainous white Italian-American male street chef with fair ruddy skin, dark wavy hair, and a heavy beard, wearing a heavily stained white culinary apron, heavy work boots, and a massive red chef's hat.
*   **Stats:** STR: 4 | SPD: 2 | DEF: 4 | TECH: 3
*   **Fighting Style:** Heavy Grappler. Uses massive physical presence, command grabs, and kitchen tools to dominate up close.
*   **Regular Moves (6):**
    1. *Tenderizer* – A rapid series of open-palm slaps to the chest.
    2. *Platter Slide* – A low-profile charge utilizing a giant silver serving tray.
    3. *Cleaver Sweep* – A heavy low kick that targets the shins.
    4. *Kitchen Rise* – A heavy lifting choke-slam.
    5. *Smoke Screen* – A short teleport disguised as a massive puff of cooking steam.
    6. *Order Up* – A short-range counter that catches mid-level physical attacks.
*   **Super Moves (2):**
    *   *The Feast*: A devastating command grab that slams the opponent directly through a massive dining table.
    *   *Heavy Market*: Rolls an enormous, heavy wheel of cheese across the ground as a slow-moving, high-damage projectile.
*   **Finisher Move (1):**
    *   *The Masterpiece*: Traps the opponent inside a giant, roaring brick pizza oven that explodes outward in a wave of molten lava and ash.
*   **Specific AI Prompt Segment:** `A towering mountainous white Italian-American male chef, extremely large heavy build, fair ruddy skin, dark wavy hair, thick dark beard, wearing a red-sauce-stained white cotton culinary apron, large dark leather industrial work boots, and a tall dramatic crimson-red chef hat.`

### CHARACTER #4
*   **Fictional Identity Name:** NOCTURNE
*   **Aesthetics:** A slender Black male vampire lord with deep-brown skin, sharp masculine features, long black locs, glowing red eyes, a tattered crimson velvet cape, and high-fashion spiked goth leather boots.
*   **Stats:** STR: 3 | SPD: 5 | DEF: 2 | TECH: 3
*   **Fighting Style:** High-Mobility Rushdown. Blends lightning-fast aerial movements with aggressive, chaotic cross-ups.
*   **Regular Moves (6):**
    1. *Fang Slash* – A quick forward claw swipe that leaves red trail marks.
    2. *Shadow Step* – A fast forward dash that passes completely through the opponent.
    3. *Vamp Kick* – A diving downward kick from mid-air.
    4. *Goth Uppercut* – An upward leap enveloped in dark energy.
    5. *Mist Displace* – A high-speed aerial teleport turning into a cloud of bats.
    6. *Low Spikes* – Summons a short row of dark crystals along the ground.
*   **Super Moves (2):**
    *   *Rage Subgenre*: Automatically boosts his attack speed and grants a health-leech effect for 6 seconds.
    *   *Crimson Stage*: Fires a highly compressed wave of dark energy horizontally across the screen.
*   **Finisher Move (1):**
    *   *The Narcissist*: Drags the opponent into a dark gothic cathedral where they are shredded by a massive storm of sharp, flying vinyl record discs.
*   **Specific AI Prompt Segment:** `A slender Black male gothic vampire warrior, long elegant masculine frame, deep-brown skin with a cool supernatural undertone, sharp masculine facial features, long black locs, glowing crimson-red eyes, wearing a tattered dark-red velvet cape, spiked black leather alternative goth high boots, and shredded black denim; unmistakably male.`

### CHARACTER #5
*   **Fictional Identity Name:** SILENT VERSE
*   **Aesthetics:** A stoic, silent martial arts monk dressed in traditional simple white cotton gi pants, a clean minimalist grey hoodie, and hands tightly wrapped in heavy boxing tape.
*   **Stats:** STR: 3 | SPD: 4 | DEF: 3 | TECH: 4
*   **Fighting Style:** Footsies / Counter-Striker. Focuses on spatial control, flawless frame data, and devastating punishes.
*   **Regular Moves (6):**
    1. *Poetic Jab* – A lightning-fast, high-priority straight punch.
    2. *Low Stance* – A low crouch that evades high attacks and allows an instant sweep.
    3. *Acrobatic Flip* – A backwards evasion leap that can transition into a divekick.
    4. *Zen Palm* – A short-range energy blast emitted directly from the hand.
    5. *Verse Shift* – A teleport leaving a mirage of floating, golden dictionary letters behind.
    6. *Focus Guard* – A unique parry that builds massive special meter when timed perfectly.
*   **Super Moves (2):**
    *   *The Pulitzer*: Launches a fast, unblockable combo of precise strikes that locks the opponent in place.
    *   *Control the Narrative*: Creates an aura that completely slows down the opponent's movement speed for 4 seconds.
*   **Finisher Move (1):**
    *   *The Masterpiece*: The fighter unleashes a singular, devastating punch that causes giant, stylized comic-book text words to violently explode outward from the opponent's body.
*   **Specific AI Prompt Segment:** `A stoic focused young martial arts monk, athletic built, wearing loose traditional white cotton gi pants paired with a clean minimalist heather-grey streetwear pullover hoodie, hands and wrists heavily wrapped in white athletic training tape.`

### CHARACTER #6
*   **Fictional Identity Name:** TIDAL CAPTAIN
*   **Aesthetics:** A colorful, eccentric sea captain wearing a bright red rubber raincoat, unmatched neon-orange rain boots, and carrying a glowing toy steering wheel.
*   **Stats:** STR: 2 | SPD: 4 | DEF: 2 | TECH: 5
*   **Fighting Style:** Playful Zoner / Trapper. Uses aquatic-themed toys, bouncy items, and psychedelic colors to create obstacles.
*   **Regular Moves (6):**
    1. *Anchor Kick* – A heavy spinning kick with a high knockback radius.
    2. *Slide Deck* – A slippery low slide that moves across half the screen.
    3. *Toy Toss* – Throws a bouncy rubber boat that travels in erratic arcs.
    4. *Rising Wave* – A simple anti-air vertical jump kick.
    5. *Bubble Warp* – A teleport where he pops out of a giant soap bubble.
    6. *Harpoon Hook* – A mid-range command grab that pulls the opponent closer.
*   **Super Moves (2):**
    *   *The Yacht Party*: Summons a massive, slow-moving pink toy submarine that crushes everything in its path.
    *   *Neon Aquarium*: Spills a neon-colored oil slick on the floor that causes the opponent to constantly trip and slip.
*   **Finisher Move (1):**
    *   *Deep Dive*: Traps the opponent inside a giant, pressurized neon-pink lava lamp that violently shatters under extreme sonic bass.
*   **Specific AI Prompt Segment:** `An eccentric playful sea captain character, medium build, wearing a highly vibrant shiny bright-red rubberized raincoat, mismatched neon-orange rain boots, holding a glowing translucent plastic toy ship steering wheel.`

### CHARACTER #7
*   **Fictional Identity Name:** MUDJAW
*   **Aesthetics:** A gritty, chaotic swamp bandit wearing heavy camouflage overalls, a battered straw hat, and glowing neon-green swamp mud dripping from his boots.
*   **Stats:** STR: 4 | SPD: 3 | DEF: 2 | TECH: 3
*   **Fighting Style:** Dirty Fighting / Bruiser. Uses unpredictable movements, low attacks, and sudden bursts of high damage.
*   **Regular Moves (6):**
    1. *Mud Slap* – A blinding pocket-sand style attack that lowers opponent accuracy.
    2. *Gator Crawl* – A low-profile dash that slides directly under high projectiles.
    3. *Heavy Boot* – A high-damage front kick that breaks guards.
    4. *Rising Sickle* – An upward slashing tool attack.
    5. *Swamp Warp* – Sinks directly into a puddle of black mud and emerges behind the opponent.
    6. *Voodoo Counter* – A defensive stance that inflicts minor recoil damage if hit.
*   **Super Moves (2):**
    *   *The Tunnel Vision*: Charges forward with an erratic, unstoppable multi-hit slashing frenzy.
    *   *Bompano Blast*: Fires a massive, continuous beam of neon green swamp-energy horizontally.
*   **Finisher Move (1):**
    *   *The Everglades*: Summons a massive, prehistoric mechanical alligator from beneath the stage to drag the opponent into the dark waters.
*   **Specific AI Prompt Segment:** `A gritty chaotic southern swamp bandit fighter, lean weathered build, wearing dark camouflage heavy canvas overalls over a bare chest, a tattered frayed straw sun hat, with thick glowing neon-green mud dripping off heavy work boots.`

### CHARACTER #8
*   **Fictional Identity Name:** CHROME FANG
*   **Aesthetics:** A cold, stoic cybernetic assassin wrapped in a dark slate-grey tactical trench coat. His arms are entirely mechanical chrome, and he wears a glossy black visor across his eyes.
*   **Stats:** STR: 4 | SPD: 3 | DEF: 3 | TECH: 3
*   **Fighting Style:** Mid-Range Sentinel. Uses extending mechanical limbs and cold, methodical strikes to slice up space.
*   **Regular Moves (6):**
    1. *Blade Slice* – A horizontal slash using an energy blade built into his forearm.
    2. *Low Caliber* – A sweeping low slide kick.
    3. *Chrome Hook* – Extends his mechanical arm to grab the opponent from afar.
    4. *Sky Slice* – A vertical anti-air blade slash.
    5. *Cyber Drift* – A digital teleport leaving a trail of green binary code behind.
    6. *Shield Module* – Deploys a small stationary shield that blocks one projectile.
*   **Super Moves (2):**
    *   *No Heart*: Instantly unlocks maximum damage output for his mechanical strikes for 5 seconds.
    *   *The Slaughter*: Fires a hyper-fast barrage of energy blades straight forward across the screen.
*   **Finisher Move (1):**
    *   *The Core Dump*: Hooks the opponent up to a massive server tower that overloads their system with a catastrophic blast of electricity.
*   **Specific AI Prompt Segment:** `A cold robotic cybernetic sci-fi assassin character, wearing a long buttoned dark slate-grey tactical canvas trench coat, featuring fully mechanical reflective chrome bionic arms and a seamless glossy black digital visor wrapping around the eyes.`

### CHARACTER #9
*   **Fictional Identity Name:** AMPSTORM
*   **Aesthetics:** A wild, chaotic rockstar magician wearing a heavily patched denim jacket, a massive crown made of twisted guitar strings, and carrying a weaponized microphone stand.
*   **Stats:** STR: 3 | SPD: 3 | DEF: 2 | TECH: 5
*   **Fighting Style:** Freestyle Combo / Stance Fighter. Can switch between an aggressive melee stance and a chaotic magical stance.
*   **Regular Moves (6):**
    1. *Cord Whip* – Whips the microphone cord like a mid-range laser string.
    2. *Stage Dive* – A flying aerial body slam with high frame-advantage.
    3. *Guitar Sweep* – Slashes a broken guitar neck along the floor.
    4. *Amplifier Rise* – An upward explosion of sound waves that acts as an anti-air.
    5. *Mixtape Teleport* – Disappears in a sudden flash of spinning cassette tapes.
    6. *Feedback Loop* – A defensive barrier that reflects physical hits.
*   **Super Moves (2):**
    *   *The Carter*: Launches a relentless, multi-hit string of acrobatic attacks that cannot be interrupted.
    *   *Fireman*: Summons a continuous wall of intense, burning green fire across the stage floor.
*   **Finisher Move (1):**
    *   *Meteor Encore*: Teleports the opponent onto a massive, crumbling rock stadium stage that is struck by a catastrophic cosmic meteor shower.
*   **Specific AI Prompt Segment:** `A wild chaotic rockstar magician wizard, wearing a heavily patched and shredded blue denim jacket over a graphic tee, sporting an abstract large crown constructed from coiled silver guitar strings, holding a vintage metal microphone stand as a magic staff.`

### CHARACTER #10
*   **Fictional Identity Name:** GOLD JACKAL
*   **Aesthetics:** A booming, wealthy Black mafia kingpin with a large rounded natural afro, dressed in an oversized white silk tailored suit, wearing ten heavy gold rings, and carrying a massive cigar that plumes dark smoke.
*   **Stats:** STR: 5 | SPD: 1 | DEF: 4 | TECH: 4
*   **Fighting Style:** Luxury Juggernaut / Command Zoner. Moves very slowly but deals catastrophic damage and commands area control using wealth assets.
*   **Regular Moves (6):**
    1. *Cigar Flick* – Throws a burning ember that deals minor passive burning damage.
    2. *The Executive* – A powerful forward shoulder tackle that causes wall-bounces.
    3. *Cane Sweep* – Sweeps a solid gold walking cane across the opponent's ankles.
    4. *Maybach Rise* – A booming upward headbutt with massive hyper-armor.
    5. *Smoke Illusion* – Melts into a thick cloud of expensive cigar smoke and reappears.
    6. *Rich Guard* – Absorbs a hit and converts the damage directly into special meter.
*   **Super Moves (2):**
    *   *The Port of Miami*: Summons a luxury sports car to speed across the stage, running over the opponent.
    *   *Rich Forever*: Rains down a massive, crushing storm of heavy gold coins across the entire screen.
*   **Finisher Move (1):**
    *   *The Mastermind*: Traps the opponent inside a massive, private bank vault that is buried under millions of dollars of crushing gold bullion.
*   **Specific AI Prompt Segment:** `An enormous heavy-set Black male mafia kingpin godfather boss with deep-brown skin and a large rounded natural black afro, dressed in a luxury oversized white silk double-breasted tailored suit jacket, wearing thick gold rings on all ten fingers, holding a large smoldering luxury cigar emitting a stream of dark thick smoke.`

### CHARACTER #11
*   **Fictional Identity Name:** REDLINE
*   **Aesthetics:** A hyper-energetic, youthful rebel fighter wearing a bright blue neon motocross racing jumpsuit, a matching helmet with a dark tinted visor, and a heavy tactical backpack.
*   **Stats:** STR: 3 | SPD: 5 | DEF: 2 | TECH: 4
*   **Fighting Style:** High-Speed Aggressor / Rekka Fighter. Focuses on relentless, unending close-range pressure and mix-ups.
*   **Regular Moves (6):**
    1. *Racer Jab* – A lightning-fast multi-hit punching sequence.
    2. *Low Engine* – A fast, sliding kick that goes beneath low defenses.
    3. *Bike Hop* – A leaping overhead kick that breaks standing blocks.
    4. *Exhaust Rise* – A vertical flip kick that shoots smoke downward.
    5. *Nitro Dash* – A hyper-fast teleport that leaves a burning tire track behind.
    6. *Clutch Counter* – A brief parry stance that leads directly into a grab.
*   **Super Moves (2):**
    *   *The Top*: Summons a speeding dirtbike to execute a violent, multi-hit spin attack across the screen.
    *   *Unstoppable Run*: Temporarily removes all cooldowns on his regular special moves for 5 seconds.
*   **Finisher Move (1):**
    *   *The Arena Tour*: Traps the opponent in the center of a massive, roaring dirt track stadium while a dozen stunt bikes execute high-speed, explosive tricks directly over them.
*   **Specific AI Prompt Segment:** `A hyper-energetic teenage racing rebel character, slim athletic build, wearing a bright neon-blue and black leather motocross racing jumpsuit, a full-face matching racing helmet with a dark reflective black tinted visor hiding the head completely.`

### CHARACTER #12
*   **Fictional Identity Name:** PINK NOIR
*   **Aesthetics:** A classic 1920s jazz-age showman wearing a bright pink pinstripe tuxedo, a matching bowler hat, and carrying a shiny silver cane.
*   **Stats:** STR: 2 | SPD: 5 | DEF: 2 | TECH: 4
*   **Fighting Style:** Agility / Feint Master. Uses dizzying dance steps, cane strikes, and misdirection to frustrate opponents.
*   **Regular Moves (6):**
    1. *Cane Spin* – Spins his cane rapidly in front of him to block light incoming projectiles.
    2. *Slide Step* – A classic theatrical stage slide across the floor.
    3. *Hat Throw* – Throws his razor-rimmed bowler hat like a boomerang.
    4. *Broadway Rise* – A spinning upward leap with his cane extended.
    5. *Spotlight Warp* – Teleports to wherever a literal theatre spotlight shines on the stage.
    6. *Tip Tap* – A fast series of low-hitting tap-dance kicks.
*   **Super Moves (2):**
    *   *The Big Stage*: Summons a wall of brass instruments to blow a massive, screen-wide sonic shockwave.
    *   *Curtain Call*: A high-speed, invisible dash that strikes the opponent multiple times if it connects.
*   **Finisher Move (1):**
    *   *The Final Act*: Traps the opponent under a massive, heavy iron theater curtain that collapses violently from the ceiling.
*   **Specific AI Prompt Segment:** `A retro 1920s theatrical jazz showman entertainer, dapper build, wearing a sharp tailored bright pink pinstripe formal tuxedo jacket, a matching pink vintage bowler hat, holding a polished shiny silver metal show cane.`

### CHARACTER #13
*   **Fictional Identity Name:** CANDY CRASH
*   **Aesthetics:** A chaotic white male cyber-punk skater with fair skin and bleached spiked hair, wearing an absurdly oversized neon-pink puffer vest and a heavy chain made of giant plastic candy pieces.
*   **Stats:** STR: 2 | SPD: 5 | DEF: 2 | TECH: 4
*   **Fighting Style:** Hyper-Aggressive Speedster. Relies on frantic, chaotic button inputs to overwhelm opponents with sheer speed.
*   **Regular Moves (6):**
    1. *Skate Slap* – Whacks the opponent across the face with a colorful skateboard.
    2. *Grind Slide* – Grinds across the floor on his sneakers, hitting low.
    3. *Flip Trick* – An aerial spinning kick that evades ground attacks.
    4. *Neon Rise* – A vertical rocket-jump propelled by neon spray paint.
    5. *Glitch Warp* – Teleports a short distance away leaving a pixelated explosion.
    6. *Spray Blind* – Blasts neon paint forward to briefly disorient the opponent.
*   **Super Moves (2):**
    *   *Gucci Gang*: Summons a chaotic stampede of neon-colored robotic tigers across the floor.
    *   *The Hype Train*: Rockets forward horizontally wrapped in a massive, spinning tornado of internet emojis.
*   **Finisher Move (1):**
    *   *The Viral Drop*: Traps the opponent inside a massive, exploding internet server rack that detonates in a wave of neon pink fire.
*   **Specific AI Prompt Segment:** `A chaotic white male alternative cyber-punk skater, short wiry build, fair skin, sharp youthful male features, spiked messy bleached-blond hair with neon highlights, wearing an absurdly oversized neon-pink puffy winter down vest, loose shorts, carrying a neon graffiti skateboard.`

### CHARACTER #14
*   **Fictional Identity Name:** BASS KNUCKLE
*   **Aesthetics:** A stylized, retro-drill brawler dressed in a bright neon-green jumpsuit, wearing giant platform sneakers, and massive cyber-punk space buns hair.
*   **Stats:** STR: 3 | SPD: 4 | DEF: 3 | TECH: 3
*   **Fighting Style:** Mid-Range Space Controller. Uses an oversized, weaponized chrome microphone cord like a whip to dictate spacing.
*   **Regular Moves (6):**
    1. *Cord Lash* – Whips the chrome microphone cord horizontally across the screen.
    2. *Bass Sweep* – Slashes the cord along the ground to trip up running opponents.
    3. *Platform Stomp* – A heavy overhead stomp that breaks low guards.
    4. *Drill Rise* – An upward spinning leap wrapped in musical equalizer bars.
    5. *Sonic Warp* – Teleports by turning into a literal soundwave that travels along the ground.
    6. *Vocal Shield* – Spins the microphone rapidly to deflect oncoming physical attacks.
*   **Super Moves (2):**
    *   *The Bronx Bounce*: Creates a massive, screen-wide ground tremor that forces knockdowns on un-jumped targets.
    *   *Munch*: A high-damage command grab where she traps the opponent in a giant, crushing neon jaw projection.
*   **Finisher Move (1):**
    *   *The Sound Clash*: Traps the opponent in front of a monolithic wall of towering concert speakers that blast a catastrophic, destructive wall of pure bass.
*   **Specific AI Prompt Segment:** `A young female street fighter character, confident expression, wearing a tight bright neon-green athletic jumpsuit, massive oversized urban platform sneakers, hair styled into two large round cyber-punk space-buns on the side of her head.`

### CHARACTER #15
*   **Fictional Identity Name:** IRON EMPRESS
*   **Aesthetics:** A massive, towering armored warrior queen clad in heavy, ancient clay-colored plate mail armor, wearing a helmet shaped like a roaring gorilla skull.
*   **Stats:** STR: 5 | SPD: 2 | DEF: 4 | TECH: 2
*   **Fighting Style:** Heavy Impact Juggernaut. Relies on raw physical power, high stagger frames, and heavy earth-shaking strikes.
*   **Regular Moves (6):**
    1. *Primal Fist* – A devastating, high-impact straight right hand punch.
    2. *Earth Crack* – Slams her armored fists down to break standing blocks.
    3. *Ankle Cracker* – A heavy low-sweeping kick with massive knockback.
    4. *Alpha Rise* – A booming, leaping vertical headbutt with active hyper-armor.
    5. *Clay Shroud* – Sinks into the dirt and explodes back out directly underneath the enemy.
    6. *Iron Roar* – A short-range sonic shout that staggers close-range targets.
*   **Super Moves (2):**
    *   *The Crunk Energy*: Instantly grants maximum hyper-armor to all her regular moves for 6 seconds.
    *   *FGD*: A running, unblockable tackle that carries the opponent completely across the stage and smashes them into the wall.
*   **Finisher Move (1):**
    *   *The Tribal Kingdom*: Banishes the opponent into a deep, subterranean cavern where they are crushed under a massive, collapsing landslide of solid gold statues.
*   **Specific AI Prompt Segment:** `A massive powerful armored female warrior queen, heavy-set physical stature, clad in full-body ancient clay-colored rough plate mail armor, wearing an intimidating heavy knight helmet sculpted in the shape of a roaring gorilla skull.`

### CHARACTER #16
*   **Fictional Identity Name:** RAZOR VEIL
*   **Aesthetics:** A glamorous Black female corporate assassin with long intricate braids, wearing a sleek tailored dark maroon business suit, diamond-flecked sunglasses, and weaponized razor-sharp metallic fingernails.
*   **Stats:** STR: 4 | SPD: 4 | DEF: 2 | TECH: 3
*   **Fighting Style:** Aggressive Pressure / Slasher. Uses rapid claw strikes, high-fashion accessories, and fast mix-ups to shred guards.
*   **Regular Moves (6):**
    1. *Diamond Slash* – A quick X-shaped swipe with her metallic claws.
    2. *Heel Sweep* – A low-profile kick utilizing her razor-sharp high heels.
    3. *Glitz Dash* – A forward slide that avoids mid-level projectiles.
    4. *Vogue Rise* – A beautiful, spinning upward vertical claw strike.
    5. *Flash Warp* – Disappears in a blinding explosion of paparazzi camera flashes and emerges behind.
    6. *Bling Block* – A parry stance that leaves the opponent temporarily blinded if they strike it.
*   **Super Moves (2):**
    *   *Bodak Fury*: Launches a fast, theatrical, multi-hit execution string across the screen.
    *   *Invasion of Privacy*: Fires a massive, horizontal laser beam of diamond dust directly from her sunglasses.
*   **Finisher Move (1):**
    *   *The Platinum Record*: Traps the opponent inside a massive, spinning industrial vinyl press that crushes them into a flat, solid platinum disc.
*   **Specific AI Prompt Segment:** `A glamorous Black female corporate boss assassin with medium-deep brown skin and long intricate black braids that remain clearly visible in every pose, wearing a perfectly fitted sharp dark-maroon tailored pantsuit, diamond-flecked designer sunglasses, and long weaponized silver metallic fingernail talons.`

### CHARACTER #17
*   **Fictional Identity Name:** BASS RIOT
*   **Aesthetics:** A wild, high-energy party rockstar wearing a neon-red denim vest covered in glowing spikes, carrying a massive weaponized boombox on her shoulder.
*   **Stats:** STR: 3 | SPD: 4 | DEF: 2 | TECH: 4
*   **Fighting Style:** Sonic Disrupter / Pressure. Uses loud audio blasts, erratic movements, and high-energy club props to dominate space.
*   **Regular Moves (6):**
    1. *Boombox Bash* – Swings her heavy metallic boombox forward like a club.
    2. *Bass Slide* – Slides low along the floor while blasting a low soundwave.
    3. *Party Hop* – A quick leaping overhead kick that avoids low sweeps.
    4. *Volume Rise* – An upward explosion of red neon sound waves.
    5. *Red Shift* – Teleports away leaving a cloud of glittering red confetti.
    6. *Audio Counter* – A brief defensive stance that blasts close targets away with sonic feedback if hit.
*   **Super Moves (2):**
    *   *The SkeeYee*: Fires a massive, continuous horizontal soundwave blast from her boombox across the screen.
    *   *Pound Town*: Launches an aggressive running command grab that slams the opponent repeatedly into the stage floor.
*   **Finisher Move (1):**
    *   *The Ultimate Afterparty*: Traps the opponent in the center of a massive, collapsing wall of neon speakers that detonate under an extreme, catastrophic wave of sonic audio overload.
*   **Specific AI Prompt Segment:** `A wild high-energy female party rockstar character, wearing a vibrant neon-red denim vest covered in spikes, carrying an enormous retro metal ghetto-blaster boombox stereo on her right shoulder profile.`

### CHARACTER #18
*   **Development Identity:** Jordie Cruz player-avatar character.
*   **Fictional Identity Name:** COMMODIOUS SPELLS
*   **Aesthetics:** A stylish Black male arcane mimic based on Jordie Cruz's approved likeness reference, with long active locs that whip, trail, coil, and react throughout movement and attacks. He wears a layered black-and-violet street-mage coat, fitted combat pants, rune-lined sneakers, and mirrored jewelry that changes symbols when copying an opponent.
*   **Stats:** STR: 3 | SPD: 4 | DEF: 3 | TECH: 5
*   **Fighting Style:** Identity Mage / Adaptive Copy Fighter. Uses mobile loc-assisted strikes, spatial magic, and temporary opponent transformation.
*   **Regular Moves (6):**
    1. *Dread Lash* – Snaps his animated locs forward as a fast mid-range whip.
    2. *Mirror Step* – Slides through a reflective afterimage and changes sides.
    3. *Rune Palm* – Plants a delayed violet sigil with a short palm strike.
    4. *Crossfade Lift* – Spirals upward as his locs form a rising helix anti-air.
    5. *Double Take* – Teleports to a mirrored silhouette placed a short distance away.
    6. *Identity Guard* – A timed parry that briefly reveals the opponent's next attack startup.
*   **Super Moves (2):**
    *   *Borrowed Face*: Fully transforms Commodious Spells into the current opponent as a playable copy for exactly **15 seconds**. During the transformation he uses that opponent's appearance, movement, normals, regular moves, and supers while retaining Commodious Spells' current health and meter values. A visible 15-second countdown runs on the HUD; at zero he automatically transforms back into Commodious Spells. The copied finisher and permanent character-state changes are locked.
    *   *Dread Constellation*: His active locs expand into a rotating rune constellation that catches the opponent and chains a timed multi-angle spell barrage.
*   **Finisher Move (1):**
    *   *House of Many Faces*: Pulls the opponent through a corridor of living mirrors where multiple Commodious variants attack in sequence before the real fighter shatters the final reflection.
*   **Specific AI Prompt Segment:** `A stylish Black male arcane mimic whose face, complexion, build, and distinguishing features match the approved Jordie Cruz likeness reference; long active black locs visibly whip and react in every pose; layered black-and-violet street-mage coat, fitted combat pants, rune-lined high-top sneakers, mirrored jewelry, violet reflective magic; preserve exact likeness and hair silhouette across every cel.`

### CHARACTER #19
*   **Fictional Identity Name:** ALGORITHM
*   **Aesthetics:** A fully nonhuman combat robot built from floating black-chrome plates around a luminous cyan core, with a faceless LED waveform display and limbs that reconfigure into geometric weapons.
*   **Stats:** STR: 3 | SPD: 4 | DEF: 4 | TECH: 5
*   **Fighting Style:** Predictive Machine / Adaptive Stance Controller. Records patterns, manipulates spacing, and reconfigures its body around opponent habits.
*   **Regular Moves (6):**
    1. *Binary Jab* – A piston-fast segmented arm strike with two programmable follow-ups.
    2. *Sort Sweep* – Reorders its leg plates into a low rotating blade.
    3. *Predictive Lunge* – Advances toward the opponent's projected recovery position.
    4. *Stack Overflow* – Builds its torso upward into a vertical launcher.
    5. *Packet Shift* – Disassembles into data cubes and reappears at a selected node.
    6. *If-Then Counter* – Stores one incoming move category and automatically counters the next matching category.
*   **Super Moves (2):**
    *   *Recursive Assault*: Repeats the last successful regular move three times with altered timing and angle.
    *   *Zero-Day Forecast*: Displays the opponent's next three committed inputs and grants Algorithm faster response windows for 8 seconds.
*   **Finisher Move (1):**
    *   *Final Calculation*: Traps the opponent inside a colossal holographic equation, collapses every possible escape route, and resolves the grid in a white-hot geometric implosion.
*   **Specific AI Prompt Segment:** `A fully nonhuman futuristic combat robot made from floating black-chrome armor plates orbiting a luminous cyan core, faceless head with a thin animated cyan LED waveform, reconfigurable geometric limbs, precise angular silhouette, no skin, no hair, no human face, premium cel-shaded fighting-game design.`

### CHARACTER #20
*   **Fictional Identity Name:** INKWRAITH
*   **Aesthetics:** A nonhuman living graffiti entity peeled from a subway mural, formed from layered black ink, ultraviolet spray paint, torn poster textures, dripping calligraphy, and a constantly redrawn mask-like face.
*   **Stats:** STR: 2 | SPD: 4 | DEF: 3 | TECH: 5
*   **Fighting Style:** Living-Mural Trapper / Shape-Shifter. Flattens into surfaces, redraws limbs, and leaves temporary painted hazards.
*   **Regular Moves (6):**
    1. *Tag Slash* – Redraws one arm into a long wet-paint blade.
    2. *Drip Trip* – Sends a crawling ink puddle along the floor for a low knockdown.
    3. *Paste-Up Pounce* – Folds into a paper poster, glides forward, and unfolds into an overhead strike.
    4. *Wildstyle Rise* – Erupts upward as interlocking graffiti letters.
    5. *Wallfade* – Flattens into a nearby surface and emerges from another painted mark.
    6. *Fresh-Coat Counter* – Absorbs a strike into wet paint and redraws the impact back at the attacker.
*   **Super Moves (2):**
    *   *Whole Car*: A spectral graffiti-covered subway car tears across the arena and carries the opponent through multiple hits.
    *   *Blackbook Riot*: Covers the floor and walls with animated sketches that attack in alternating timed patterns for 8 seconds.
*   **Finisher Move (1):**
    *   *Last Piece*: Turns the entire arena into an enormous living mural, paints the opponent into it, then rips the finished wall open in a violent burst of color and paper.
*   **Specific AI Prompt Segment:** `A nonhuman living graffiti spirit peeled from a subway mural, body made of black liquid ink, ultraviolet spray paint, torn poster layers, dripping calligraphy, and animated wildstyle lettering; constantly redrawn mask-like face; flexible painted silhouette; no machinery, no robot parts, no ordinary human skin.`

---

## CHARACTER COMBO ROUTE SHEETS

Create **10 named combo routes for each character** (200 total). Each fighter's routes below are character-specific and deliberately vary their starter, spacing, movement, jump timing, special move, and resource ender. These are gameplay routes, not one long animation strip: play the listed action clips in order, with each move using its own animation clip and cels. Do not reuse one fighter's timing or route template as another fighter's combo sheet.

### Combo notation and timing rules

- Simulation runs at **60 gameplay frames per second**. `5` = neutral, `2` = down, `4` = back, `6` = forward; directions are relative to the fighter's facing. `66` = forward dash, `44` = backdash, `j.` = jump, and `j.L` / `j.H` = light / heavy air normal. `L` / `H` = light / heavy normal; add a direction for directional normals (`2L`, `6H`).
- `[Move Name]` means use that character's named regular move. `SP-[Name]` means spend the required super meter on that super. `ULT-[Name]` means use the character's finisher when its meter and game-state requirements are met. `>` is a timed link; `xx` is a cancel from a confirmed hit; `~Nf` is a deliberate delay of N gameplay frames.
- Timing notes are **initial frame-data targets**, measured after the prior hit's hitstop ends. `link 4–6f` means the next normal must connect in that window; `cancel ≤6f` means buffer the special during hit-confirm and start it within six frames. Adjust the target to actual startup, hitstun, pushback, and juggle decay during playtesting. A route is a combo only when the next hit lands before hitstun ends; otherwise treat it as a pressure/reset route and label it honestly in gameplay data.
- `SP` routes that grant a buff or setup instead of hitting are **hit-confirmed buff enders** and end the damage combo; don't label later hits as guaranteed unless a tested setup makes them true. `ULT` is a cinematic ender and normally ends the route. Counter/parry routes begin only after the counter actually catches an attack. Never force a combo to include every move; across a character's ten routes, use their normals, movement, jump, regular moves, supers, and ultimate in ways that fit the kit.
- For the animation sheet, record each route as an ordered clip/event list (normal, movement, jump, named move, super/ultimate) with gameplay-frame timestamps for startup, active, hitstop, hitstun, cancel/link, and recovery. Reuse the relevant standalone move clips; do not redraw duplicate cels just to make combo routes look different.

### Character #1 — BYTE BRAWLER
1. **Pixel Pop** — `2L > 5L > 5H xx [Byte Kick]`; link 4f; cancel ≤7f.
2. **Popup Skip** — `66 > 6L > 5H xx [Web Dash] > 2L xx [Grid Sweep]`; dash contact ≤9f; sweep cancel ≤6f.
3. **Mirror Buffer** — perfect `[Console Parry] > 66 > 5H xx [Retro Uppercut]`; parry window 2f; dash follow-up ≤5f.
4. **Arcade Launcher** — `2H xx [Retro Uppercut] > j.H > j.L`; jump-cancel ≤4f; air link 5f.
5. **Backdoor Cross** — `j.H > 5L > 6H xx [Data Stream] > 2L`; landing link 4f; teleport follow-up ≤3f.
6. **Glitch Sweep** — `44 > 2L > 5L xx [Grid Sweep] > 66 > 5H`; re-enter after sweep at 6f; dash link ≤5f.
7. **Lag Spike** — `[Web Dash] > 5L > 5H xx [Byte Kick]`; dash hit-confirm ≤6f; kick cancel ≤7f.
8. **Viral Payload** — `2L > 5H xx SP-[Viral Upload]`; cancel during hit-confirm ≤5f; spend 1 super bar.
9. **Drone Screen** — `j.L > 5L > 5H xx SP-[The Trendsetter]`; air-to-ground link 5f; confirm super ≤6f; drone becomes a setup, not a guaranteed extra hit.
10. **Global Sync Lock** — `2L > 5L > 5H xx ULT-[Global Sync]`; confirm ≤5f; finisher meter and cinematic lock required.

### Character #2 — IRON BASTION
1. **Bunker Breaker** — `2L > 5H xx [Club Sweep]`; link 6f; heavy cancel ≤8f.
2. **Shieldwall Drive** — `66 > [Shield Charge] > 5H xx [Basement Slam]`; charge must hit; slam cancel ≤7f.
3. **Concrete Lift** — `j.H > 5L > 5H xx [Riot Uppercut]`; landing link 6f; uppercut cancel ≤8f.
4. **Stomp Quake** — `2L > 2H xx [Tactical Stomp] > 5H`; stomp pop-up link 7f.
5. **Bunker Ambush** — `[Iron Stand] > 6L > 5H xx [Riot Uppercut]`; teleport exit must cross into range; link ≤5f.
6. **Armor Ram** — `[Shield Charge] (absorb hit) > 6H > [Basement Slam]`; armor hit must be absorbed; slam cancel ≤8f.
7. **Iron Ceiling** — `j.H > 2L > 5H xx [Club Sweep]`; jump link 6f; sweep cancel ≤8f.
8. **Vanguard Wallbreak** — `5L > 5H xx SP-[Vanguard Strike]`; hit-confirm ≤7f; 1 super bar; wall-bounce is the route end.
9. **Bulletproof Advance** — `2L > 5H xx SP-[Bulletproof]`; cancel ≤7f; buff-end route, grants projectile protection but adds no hit.
10. **Gold Mine Finish** — `2L > 5H xx ULT-[The Gold Mine]`; confirm ≤7f; finisher meter and cinematic lock required.

### Character #3 — SAUCE BOSS
1. **Tenderizer Tasting** — `2L > 5L > 5H xx [Tenderizer]`; 4f link; cancel ≤6f.
2. **Silver Platter Slide** — `66 > [Platter Slide] > 5L > 5H xx [Cleaver Sweep]`; slide hit-confirm ≤6f; sweep cancel ≤8f.
3. **Kitchen Lift** — `j.H > 5L > 5H xx [Kitchen Rise]`; landing link 7f; grab must catch in hitstun.
4. **Steam-Cross Special** — `2L > 5H xx [Smoke Screen] > 6L > [Cleaver Sweep]`; teleport link ≤4f; sweep cancel ≤7f.
5. **Order Up Punish** — successful `[Order Up] > 6H > [Kitchen Rise]`; counter catch required; heavy link 5f; grab cancel ≤6f.
6. **Cleaver-to-Counter** — `2L > 2L xx [Cleaver Sweep] > 66 > 5H`; sweep knockdown pickup ≤8f; dash link ≤6f.
7. **Tray-to-Tenderizer** — `j.L > 5L xx [Platter Slide] > 5H xx [Tenderizer]`; air link 5f; slide cancel ≤6f.
8. **The Feast Course** — `5L > 5H xx SP-[The Feast]`; cancel ≤7f; 1 super bar; command grab must connect in hitstun.
9. **Heavy Market Serve** — `[Smoke Screen] > 5L > 5H xx SP-[Heavy Market]`; confirm ≤6f; super projectile is a setup and route ends unless a tested bounce links.
10. **Masterpiece Service** — `2L > 5H xx ULT-[The Masterpiece]`; confirm ≤7f; finisher meter and cinematic lock required.

### Character #4 — NOCTURNE
1. **Crimson Opening** — `j.H > 5L > 5H xx [Fang Slash]`; landing link 4f; slash cancel ≤6f.
2. **Bat-Through Crossup** — `66 > 6L xx [Shadow Step] > 5L > 5H`; pass-through side switch; exit link ≤4f.
3. **Gothic Launch** — `2H xx [Goth Uppercut] > j.H > [Vamp Kick]`; jump-cancel ≤3f; divekick follow-up ≤5f.
4. **Nightfall Trap** — `2L > 5H xx [Low Spikes] > 66 > 2L`; trap pop-up link 6f; dash follow-up before crystal recovery.
5. **Mist Reversal** — `[Mist Displace] > j.L > j.H > 5L`; teleport entry must hit; air link 4f; landing link 5f.
6. **Raven Rush** — `j.H > 2L > 5H xx [Shadow Step] > 6H`; cross-up exit link ≤4f; heavy confirm ≤5f.
7. **Fang-and-Flight** — `5L > 5L > 5H xx [Goth Uppercut] > j.H`; light links 3f; launch cancel ≤7f.
8. **Rage Crescendo** — `j.H > 5L > 5H xx SP-[Rage Subgenre]`; confirm ≤6f; buff-end route, leech/speed effect begins after the string.
9. **Crimson Stage Dive** — `[Goth Uppercut] > j.H > SP-[Crimson Stage]`; juggle link ≤4f; super cancel ≤5f; 1 bar.
10. **Narcissist's Finale** — `2L > 5H xx ULT-[The Narcissist]`; confirm ≤6f; finisher meter and cinematic lock required.

### Character #5 — SILENT VERSE
1. **Quiet Meter** — `2L > 5L > 5H xx [Poetic Jab]`; links 3f/4f; jab cancel ≤5f.
2. **Low Verse Sweep** — `[Low Stance] > 2L > 2H`; evade a high attack, then confirm sweep within 4f; this is a punish route.
3. **Flip-Phrase Dive** — `[Acrobatic Flip] > j.H > 5L > [Zen Palm]`; divekick follow-up 5f; landing link 4f; palm cancel ≤6f.
4. **Mirage Refrain** — `5L > 5H xx [Verse Shift] > 2L > 5H`; teleport exit link ≤4f; second heavy cancel ≤6f.
5. **Perfect Meter** — perfect `[Focus Guard] > 66 > 5H xx [Poetic Jab]`; parry window 2f; dash link 5f; jab cancel ≤5f.
6. **Palm-to-Page** — `j.L > 2L > 5H xx [Zen Palm]`; air link 4f; palm cancel ≤6f.
7. **Stillness Punish** — `[Low Stance] > 5L > 5H xx [Verse Shift] > 6L`; evade the overhead first; punish link 4f; teleport follow-up ≤5f.
8. **Pulitzer Line Edit** — `5L > 5H xx SP-[The Pulitzer]`; hit-confirm ≤5f; 1 super bar; super strike string is the ender.
9. **Narrative Control** — `2L > 5H xx SP-[Control the Narrative]`; cancel ≤6f; buff-end route; slow effect is not extra combo damage.
10. **Masterpiece in One** — `j.H > 5L > 5H xx ULT-[The Masterpiece]`; landing link 4f; confirm ≤6f; finisher meter required.

### Character #6 — TIDAL CAPTAIN
1. **Deckhand Low Tide** — `2L > 5L > 5H xx [Slide Deck]`; links 4f/5f; slide cancel ≤7f.
2. **Rubber Boat Bounce** — `[Toy Toss] > 66 > 5H > [Anchor Kick]`; boat bounce confirm ≤8f; dash link ≤6f; kick cancel ≤7f.
3. **Wavebreaker** — `j.H > 5L > 5H xx [Rising Wave]`; landing link 5f; anti-air follow-up ≤6f.
4. **Bubble Pop Cross** — `[Bubble Warp] > 6L > 5H xx [Anchor Kick]`; exit link 4f; kick cancel ≤7f.
5. **Harpoon Reel-In** — `[Harpoon Hook] > 5L > 5H xx [Slide Deck]`; pull-in must connect; link 5f; slide cancel ≤7f.
6. **Slippery Harbor** — `66 > 2L > 2H xx [Slide Deck] > 5L`; sweep confirm ≤5f; slide link ≤7f.
7. **Anchor from Above** — `j.L > j.H > 5L xx [Harpoon Hook]`; air link 4f; hook cancel ≤6f after landing.
8. **Yacht Party Wake** — `5L > 5H xx SP-[The Yacht Party]`; confirm ≤6f; 1 super bar; submarine becomes a screen-control setup.
9. **Neon Slick Spill** — `2L > 5H xx SP-[Neon Aquarium]`; cancel ≤6f; setup ender; follow-up requires a fresh slip/confirm, not assumed guaranteed.
10. **Deep Dive Descent** — `[Toy Toss] (bounce confirm) > 5H xx ULT-[Deep Dive]`; bounce link ≤7f; finisher meter and cinematic lock required.

### Character #7 — MUDJAW
1. **Bootleg Opener** — `2L > 5L > 5H xx [Heavy Boot]`; links 4f/5f; boot cancel ≤7f.
2. **Gator Undercut** — `[Gator Crawl] > 2L > 5H xx [Rising Sickle]`; crawl must pass under attack; exit link ≤4f; sickle cancel ≤6f.
3. **Dirty Lift** — `[Mud Slap] (hit confirm) > 6H > [Rising Sickle]`; blind hitstun confirm ≤8f; heavy link 5f.
4. **Swamp Switch** — `j.H > 5L xx [Swamp Warp] > 2L > [Heavy Boot]`; landing link 5f; warp exit ≤4f; boot confirm ≤6f.
5. **Voodoo Reversal** — successful `[Voodoo Counter] > 5H xx [Heavy Boot]`; counter catch required; heavy link ≤5f; boot cancel ≤7f.
6. **Sickle-and-Sink** — `2H xx [Rising Sickle] > j.H > [Swamp Warp] > 5L`; jump cancel ≤4f; teleport follow-up ≤4f.
7. **Mudslide Stomp** — `66 > 2L > 2H xx [Gator Crawl] > 5L xx [Mud Slap]`; crawl cancel ≤6f; slap confirm ≤7f.
8. **Tunnel Frenzy** — `5L > 5H xx SP-[The Tunnel Vision]`; confirm ≤6f; 1 super bar; multi-hit frenzy ends route.
9. **Bompano Beam Trap** — `[Mud Slap] (hit) > 5H xx SP-[Bompano Blast]`; confirm ≤7f; beam super ender; no assumed post-beam link.
10. **Everglades Dragdown** — `2L > 5H xx ULT-[The Everglades]`; confirm ≤6f; finisher meter and cinematic lock required.

### Character #8 — CHROME FANG
1. **Chrome Check** — `2L > 5L > 5H xx [Blade Slice]`; 4f links; slice cancel ≤6f.
2. **Caliber Sweep Route** — `66 > 2L > 2H xx [Low Caliber] > 5H`; low confirm ≤5f; slide pickup ≤7f.
3. **Long Arm Catch** — `[Chrome Hook] (hit) > 6H xx [Blade Slice]`; hook pull-in link ≤5f; slice cancel ≤6f.
4. **Skyline Launcher** — `j.H > 5L > 5H xx [Sky Slice]`; landing link 5f; anti-air cancel ≤6f.
5. **Binary Reposition** — `5L > 5H xx [Cyber Drift] > 2L > [Low Caliber]`; teleport exit link ≤4f; slide cancel ≤7f.
6. **Shield Punish Protocol** — `[Shield Module]` blocks projectile `> 66 > 5H xx [Chrome Hook]`; shield trigger confirmed; dash link ≤6f.
7. **Blade-to-Sky** — `2L > 5H xx [Blade Slice] > 66 > 5L xx [Sky Slice]`; slice recovery link ≤6f; anti-air cancel ≤6f.
8. **No Heart Sequence** — `5L > 5H xx SP-[No Heart]`; confirm ≤6f; 1 super bar; multi-hit super is the ender.
9. **Slaughter Circuit** — `[Chrome Hook] (hit) > 5H xx SP-[The Slaughter]`; pull-in link ≤5f; super cancel ≤6f.
10. **Core Dump Finish** — `2L > 5H xx ULT-[The Core Dump]`; confirm ≤6f; finisher meter and cinematic lock required.

### Character #9 — AMPSTORM
1. **Soundcheck Starter** — `2L > 5L > 5H xx [Cord Whip]`; links 3f/5f; whip cancel ≤6f.
2. **Stage-Dive Encore** — `j.H > 5L > [Stage Dive] > 5H`; landing link 4f; dive hit-confirm ≤5f.
3. **Feedback Reversal** — successful `[Feedback Loop] > 5H xx [Amplifier Rise]`; barrier catch required; rise cancel ≤6f.
4. **Guitar Floor Sweep** — `66 > 2L > 2H xx [Guitar Sweep] > 5L`; low link ≤5f; sweep pickup 6f.
5. **Tape-Deck Cross** — `5L > 5H xx [Mixtape Teleport] > 6L > [Cord Whip]`; teleport exit link ≤4f; whip cancel ≤6f.
6. **Amplified Airplay** — `2H xx [Amplifier Rise] > j.H > [Stage Dive]`; launch cancel ≤4f; dive link 5f.
7. **Whip-to-Guitar** — `[Cord Whip] (tip hit) > 66 > 2L xx [Guitar Sweep]`; dash link ≤6f; sweep cancel ≤7f.
8. **Carter's Headliner** — `5L > 5H xx SP-[The Carter]`; confirm ≤6f; 1 super bar; super string ends route.
9. **Fireman Feedback Drop** — `[Stage Dive] (hit) > 5H xx SP-[Fireman]`; dive link ≤5f; super cancel ≤6f.
10. **Meteor Encore Finale** — `j.H > 5L > 5H xx ULT-[Meteor Encore]`; landing link 4f; confirm ≤6f; finisher meter required.

### Character #10 — GOLD JACKAL
1. **Cane-Ember Tax** — `[Cigar Flick] (hit) > 66 > 5H xx [Cane Sweep]`; ember hitstun confirm; dash link ≤7f; sweep cancel ≤8f.
2. **Executive Order** — `6H xx [The Executive] > wall bounce > 5H`; tackle must wall-bounce; follow-up ≤8f.
3. **Maybach Lift** — `j.H > 5L > 5H xx [Maybach Rise]`; landing link 6f; headbutt cancel ≤8f.
4. **Smoke-Filled Ambush** — `2L > 5H xx [Smoke Illusion] > 6L > [Cane Sweep]`; teleport link ≤5f; sweep cancel ≤8f.
5. **Rich Guard Rebate** — successful `[Rich Guard] > 6H xx [The Executive]`; hit absorb required; heavy link ≤6f; tackle cancel ≤8f.
6. **Slow-Burn Sweep** — `[Cigar Flick] > 2L > 5H xx [Cane Sweep]`; ember confirms at range; heavy link 7f; sweep cancel ≤8f.
7. **Golden Wall Return** — `j.H > 5H xx [The Executive] > wall bounce > 5L > [Maybach Rise]`; bounce link ≤8f; headbutt cancel ≤8f.
8. **Port of Miami Closeout** — `5L > 5H xx SP-[The Port of Miami]`; confirm ≤7f; 1 super bar; super sequence ends route.
9. **Rich Forever Ledger** — `2L > 5H xx SP-[Rich Forever]`; confirm ≤7f; buff-end route; no extra hit credited to the temporary effect.
10. **Mastermind's Vault** — `[The Executive] (wall bounce) > 5H xx ULT-[The Mastermind]`; bounce link ≤7f; finisher meter and cinematic lock required.

### Character #11 — REDLINE
1. **Racer Rekka** — `2L > 5L > 5H xx [Racer Jab]`; 3f links; jab cancel ≤5f.
2. **Low Engine Pass** — `66 > [Low Engine] > 5L > 5H`; slide hit-confirm ≤6f; landing link 4f.
3. **Bike Hop Breaker** — `2L > 5H xx [Bike Hop] > j.H`; overhead cancel ≤6f; air follow-up 4f.
4. **Exhaust Launch** — `5H xx [Exhaust Rise] > j.H > [Low Engine]`; rise cancel ≤4f; dive link 5f.
5. **Nitro Side-Swap** — `5L > 5H xx [Nitro Dash] > 6L > [Racer Jab]`; dash exit link ≤3f; rekka cancel ≤5f.
6. **Clutch Grab Confirm** — successful `[Clutch Counter] > 6H > grab follow-up`; counter catch required; heavy link 4f; grab cancel ≤5f.
7. **Tire-Track Loop** — `[Low Engine] > 66 > 2L > 5H xx [Exhaust Rise]`; slide pickup ≤5f; rise cancel ≤6f.
8. **The Top Spinout** — `j.H > 5L > 5H xx SP-[The Top]`; landing link 4f; super cancel ≤5f; 1 bar.
9. **Unstoppable Rekka Window** — `5L > 5H xx SP-[Unstoppable Run]`; confirm ≤5f; buff-end route; cooldown effect begins after hit string.
10. **Arena Tour Lap** — `2L > 5H xx ULT-[The Arena Tour]`; confirm ≤6f; finisher meter and cinematic lock required.

### Character #12 — PINK NOIR
1. **Tip-Tap Overture** — `2L > 2L > 5H xx [Tip Tap]`; links 3f/4f; kick string cancel ≤6f.
2. **Slide into Spotlight** — `66 > [Slide Step] > 5L > 5H xx [Spotlight Warp] > 6L`; slide link ≤5f; warp exit ≤4f.
3. **Hat Trick Return** — `[Hat Throw] (boomerang hit) > 66 > 5H xx [Cane Spin]`; return-hit confirm; dash link ≤7f; spin cancel ≤7f.
4. **Broadway High Note** — `2H xx [Broadway Rise] > j.H > 5L`; jump cancel ≤4f; landing link 5f.
5. **Cane-Step Waltz** — `[Cane Spin] (projectile block) > 66 > 2L xx [Tip Tap]`; block confirm; dash link ≤6f; tap cancel ≤6f.
6. **Spotlight Cross-Cut** — `j.H > 5L > 5H xx [Spotlight Warp] > 2L > [Slide Step]`; landing link 4f; warp follow-up ≤4f.
7. **Hat-and-Cane Encore** — `5L > 5H xx [Hat Throw] > 66 > 6H xx [Broadway Rise]`; hat hit confirms; dash link ≤7f; rise cancel ≤6f.
8. **Big Stage Finale** — `5L > 5H xx SP-[The Big Stage]`; confirm ≤6f; 1 super bar; shockwave ends route.
9. **Curtain Call Rush** — `[Slide Step] > 5H xx SP-[Curtain Call]`; slide hit-confirm ≤5f; super cancel ≤6f.
10. **Final Act Drop** — `j.H > 5L > 5H xx ULT-[The Final Act]`; landing link 4f; finisher meter required.

### Character #13 — CANDY CRASH
1. **Skatepark Opener** — `2L > 5L > 5H xx [Skate Slap]`; links 3f/4f; board cancel ≤6f.
2. **Grindline Dash** — `66 > [Grind Slide] > 2L > 5H`; slide confirm ≤5f; pickup link 4f.
3. **Neon Flip Launch** — `[Neon Rise] > j.H > [Flip Trick] > 5L`; jump cancel ≤3f; air follow-up ≤4f; landing link 4f.
4. **Glitchboard Crossup** — `j.H > 5L xx [Glitch Warp] > 6L > [Skate Slap]`; landing link 4f; warp exit ≤3f.
5. **Paint-Tagged Combo** — `[Spray Blind] (hit) > 66 > 5H xx [Grind Slide]`; spray hit confirm; dash link ≤5f; slide cancel ≤6f.
6. **Flip-Grind Rebound** — `2H xx [Flip Trick] > j.H > 2L xx [Grind Slide]`; launch cancel ≤4f; air link 4f; slide cancel ≤6f.
7. **Candy Chain** — `[Skate Slap] > 5L > 5H xx [Neon Rise] > j.H`; slap confirm ≤5f; rise cancel ≤4f; air link 4f.
8. **Gucci Gang Stampede** — `5L > 5H xx SP-[Gucci Gang]`; confirm ≤5f; 1 super bar; stampede ends route.
9. **Hype Train Express** — `[Grind Slide] (hit) > 5H xx SP-[The Hype Train]`; slide link ≤5f; super cancel ≤6f.
10. **Viral Drop Upload** — `j.H > 5L > 5H xx ULT-[The Viral Drop]`; landing link 4f; finisher meter and cinematic lock required.

### Character #14 — BASS KNUCKLE
1. **Cord-Check Starter** — `2L > 5L > 5H xx [Cord Lash]`; links 4f/5f; lash cancel ≤7f.
2. **Low-Frequency Trip** — `[Bass Sweep] (run punish) > 5L > 5H xx [Platform Stomp]`; sweep hit confirm; link ≤6f; stomp cancel ≤8f.
3. **Equalizer Launch** — `2H xx [Drill Rise] > j.H > 5L`; jump cancel ≤4f; landing link 5f.
4. **Sonic Wave Cross** — `66 > [Sonic Warp] > 2L > 5H xx [Cord Lash]`; exit link ≤4f; lash cancel ≤7f.
5. **Vocal Guard Punish** — successful `[Vocal Shield] > 6H > [Bass Sweep]`; reflect/parry catch required; heavy link 5f; sweep cancel ≤7f.
6. **Platform-to-Drill** — `j.H > 5L > 5H xx [Platform Stomp] > 2L xx [Bass Sweep]`; landing link 5f; stomp confirm ≤6f; sweep cancel ≤7f.
7. **Cord Snare Reel** — `[Cord Lash] (tip hit) > 66 > 5H xx [Sonic Warp] > 2L`; dash link ≤6f; warp exit ≤4f.
8. **Bronx Bounce Drop** — `2L > 5H xx SP-[The Bronx Bounce]`; confirm ≤6f; 1 bar; ground tremor ends route and punishes grounded recovery.
9. **Munch-Time Clamp** — `5L > 5H xx SP-[Munch]`; confirm ≤6f; command grab must catch during hitstun.
10. **Sound Clash Finale** — `2L > 5H xx ULT-[The Sound Clash]`; confirm ≤6f; finisher meter and cinematic lock required.

### Character #15 — IRON EMPRESS
1. **Primal Starter** — `2L > 5L > 5H xx [Primal Fist]`; links 5f/6f; fist cancel ≤8f.
2. **Earthquake Overhead** — `6H xx [Earth Crack] > 5L > 5H`; standing-block break confirm; follow-up link ≤7f.
3. **Ankle-to-Alpha** — `[Ankle Cracker] > 66 > 5H xx [Alpha Rise]`; knockdown pickup ≤8f; rise cancel ≤8f.
4. **Clay-Buried Cross** — `j.H > 5L xx [Clay Shroud] > 6H > [Primal Fist]`; landing link 6f; emergence link ≤5f.
5. **Roar Stagger Punish** — `[Iron Roar] (stagger) > 6H xx [Earth Crack]`; stagger confirm ≤8f; heavy cancel ≤8f.
6. **Armor-Queen Counter** — `[Alpha Rise] (armor absorbs hit) > j.H > 5H`; armor hit confirm; air link 5f; landing link 6f.
7. **Cracked-Anvil Route** — `2L > 5H xx [Earth Crack] > 66 > 2L xx [Ankle Cracker]`; break hit confirm; dash link ≤7f; low cancel ≤8f.
8. **Crunk Energy Rampage** — `5L > 5H xx SP-[The Crunk Energy]`; confirm ≤7f; 1 super bar; buff-end route, armor activates after the string.
9. **FGD Wall Carry** — `6H xx SP-[FGD] > wall impact`; confirm ≤7f; 1 bar; tackle carry/wall impact ends route.
10. **Tribal Kingdom Collapse** — `2L > 5H xx ULT-[The Tribal Kingdom]`; confirm ≤7f; finisher meter and cinematic lock required.

### Character #16 — RAZOR VEIL
1. **Diamond Entry** — `2L > 5L > 5H xx [Diamond Slash]`; links 3f/4f; slash cancel ≤6f.
2. **Heel-to-Glitz** — `[Heel Sweep] > 66 > 5L > 5H xx [Glitz Dash]`; sweep pickup ≤6f; dash cancel ≤5f.
3. **Vogue Launcher** — `2H xx [Vogue Rise] > j.H > [Diamond Slash]`; launch cancel ≤4f; air link 4f.
4. **Flash-Paparazzi Cross** — `5L > 5H xx [Flash Warp] > 6L > [Heel Sweep]`; teleport exit link ≤3f; low follow-up ≤6f.
5. **Bling-Parry Punish** — successful `[Bling Block] > 6H xx [Diamond Slash]`; parry window 2f; heavy link 4f; slash cancel ≤6f.
6. **Glitzline Pressure** — `66 > 6L > 5H xx [Glitz Dash] > 2L xx [Heel Sweep]`; dash confirms ≤5f; low link ≤4f; sweep cancel ≤6f.
7. **Claw-to-Vogue** — `j.H > 5L > 5H xx [Diamond Slash] > 2H xx [Vogue Rise]`; landing link 4f; slash cancel ≤6f; rise cancel ≤4f.
8. **Bodak Fury String** — `5L > 5H xx SP-[Bodak Fury]`; confirm ≤5f; 1 bar; multi-hit super is the ender.
9. **Privacy Beam Punish** — `[Bling Block] (successful parry) > 5H xx SP-[Invasion of Privacy]`; parry catch required; super cancel ≤5f.
10. **Platinum Record Finish** — `2L > 5H xx ULT-[The Platinum Record]`; confirm ≤6f; finisher meter required.

### Character #17 — BASS RIOT
1. **Boombox Beatdown** — `2L > 5L > 5H xx [Boombox Bash]`; links 4f/5f; bash cancel ≤7f.
2. **Bassline Slide-In** — `66 > [Bass Slide] > 2L > 5H`; slide confirm ≤5f; pickup link 4f.
3. **Party-Hop Overhead** — `2L > 5H xx [Party Hop] > j.H`; overhead cancel ≤5f; air link 4f.
4. **Volume Launcher** — `2H xx [Volume Rise] > j.H > [Bass Slide]`; jump cancel ≤4f; air link 4f; slide cancel ≤6f.
5. **Red-Confetti Crossup** — `j.H > 5L xx [Red Shift] > 6L > [Boombox Bash]`; landing link 4f; warp exit ≤3f; bash confirm ≤6f.
6. **Audio Counter Drop** — successful `[Audio Counter] > 5H xx [Volume Rise]`; counter catch required; heavy link 5f; rise cancel ≤6f.
7. **Subwoofer Sweep** — `[Bass Slide] > 2L > 2H xx [Boombox Bash]`; slide confirm ≤5f; low link ≤4f; bash cancel ≤7f.
8. **SkeeYee Soundwall** — `5L > 5H xx SP-[The SkeeYee]`; confirm ≤6f; 1 super bar; beam ends the route.
9. **Pound Town Carry** — `6H xx SP-[Pound Town]`; hit-confirm ≤7f; running command grab must catch during hitstun.
10. **Ultimate Afterparty** — `j.H > 5L > 5H xx ULT-[The Ultimate Afterparty]`; landing link 4f; confirm ≤6f; finisher meter and cinematic lock required.

### Character #18 — COMMODIOUS SPELLS
1. **Loc-Line Opening** — `2L > 5L > 5H xx [Dread Lash]`; links 4f/5f; lash cancel ≤6f.
2. **Mirror-Side Script** — `66 > 6L xx [Mirror Step] > 5L > 5H`; side-switch exit link ≤4f.
3. **Sigil Delay** — `[Rune Palm] > 44 > 5H > delayed rune hit > [Dread Lash]`; rune timing 18f; lash pickup ≤6f.
4. **Crossfade Crown** — `2H xx [Crossfade Lift] > j.H > j.L`; launch cancel ≤4f; air link 5f.
5. **Double-Take Ambush** — `j.H > 5L xx [Double Take] > 6H > [Rune Palm]`; landing link 4f; teleport follow-up ≤4f.
6. **Read-and-Return** — successful `[Identity Guard] > 66 > 5H xx [Dread Lash]`; parry window 2f; dash link ≤5f.
7. **Active-Loc Relay** — `[Dread Lash] (tip hit) > 66 > 2L > 5H xx [Crossfade Lift]`; dash pickup ≤6f; launcher cancel ≤5f.
8. **Borrowed Face Window** — `5L > 5H xx SP-[Borrowed Face]`; confirm ≤6f; transformation begins after hitstop and lasts exactly 15 seconds with visible countdown before automatic reversion.
9. **Dread Constellation Lock** — `[Rune Palm] (delayed hit) > 5H xx SP-[Dread Constellation]`; rune confirm ≤5f; super locks the target into the barrage.
10. **Many Faces Finale** — `j.H > 5L > 5H xx ULT-[House of Many Faces]`; landing link 4f; confirm ≤6f; finisher meter required.

### Character #19 — ALGORITHM
1. **Binary Branch** — `2L > 5L > 5H xx [Binary Jab]`; links 3f/4f; programmable follow-up ≤4f.
2. **Sorted Low Route** — `66 > 2L > 2H xx [Sort Sweep]`; dash contact ≤7f; sweep cancel ≤6f.
3. **Forecast Lunge** — `44 > [Predictive Lunge] > 5L > 5H`; recovery prediction must match; link ≤4f.
4. **Overflow Launch** — `2H xx [Stack Overflow] > j.H > j.L`; launcher cancel ≤4f; air link 5f.
5. **Packet-Side Rewrite** — `5L > 5H xx [Packet Shift] > 6L > [Binary Jab]`; node exit link ≤3f.
6. **Conditional Punish** — `[If-Then Counter]` records attack `> next match trigger > 5H xx [Predictive Lunge]`; stored category must match; follow-up ≤5f.
7. **Looped Sweep** — `[Sort Sweep] > 66 > 2L > 5H xx [Stack Overflow]`; pickup ≤6f; launcher cancel ≤5f.
8. **Recursive Assault Chain** — `5L > 5H xx SP-[Recursive Assault]`; confirm ≤5f; repeated regular move and altered timings end route.
9. **Zero-Day Download** — `2L > 5H xx SP-[Zero-Day Forecast]`; cancel ≤6f; predictive HUD buff begins after the confirmed string.
10. **Final Calculation** — `[Predictive Lunge] (counter-hit) > 5H xx ULT-[Final Calculation]`; counter-hit link ≤5f; finisher meter required.

### Character #20 — INKWRAITH
1. **Wet-Ink Starter** — `2L > 5L > 5H xx [Tag Slash]`; links 4f/5f; slash cancel ≤6f.
2. **Dripline Knockdown** — `[Drip Trip] > 66 > 2L > 5H`; puddle confirm; dash pickup ≤6f.
3. **Paste-Up Overhead** — `2L > 5H xx [Paste-Up Pounce] > j.H`; overhead cancel ≤5f; air follow-up 4f.
4. **Wildstyle Launcher** — `2H xx [Wildstyle Rise] > j.H > [Tag Slash]`; launch cancel ≤4f; air slash ≤5f.
5. **Wallfade Cross-Mural** — `j.H > 5L xx [Wallfade] > 6L > [Drip Trip]`; landing link 4f; emergence link ≤3f.
6. **Fresh-Coat Reversal** — successful `[Fresh-Coat Counter] > 5H xx [Tag Slash]`; absorption window 3f; heavy link ≤5f.
7. **Paper-and-Paint Relay** — `[Paste-Up Pounce] (hit) > 2L xx [Drip Trip] > 66 > 5H`; overhead link 5f; puddle pickup ≤7f.
8. **Whole-Car Collision** — `5L > 5H xx SP-[Whole Car]`; confirm ≤6f; subway sequence ends route.
9. **Blackbook Setup** — `2L > 5H xx SP-[Blackbook Riot]`; confirm ≤6f; hazard pattern begins after the damage string and later hits require fresh confirms.
10. **Last Piece Finale** — `[Wallfade] > 6L > 5H xx ULT-[Last Piece]`; emergence link ≤4f; finisher confirm ≤6f.

---

## Combo Sheet Implementation Checklist

For every character, store each of the ten routes in a combo-data sheet or structured file with: combo ID/name, ordered input sequence, required starting position/state, animation clip names, gameplay-frame timestamps, hitbox/hurtbox events, cancel/link windows, meter cost, damage scaling, juggle count, end state, and whether the route is guaranteed or a pressure/reset option. Test each route against standing, crouching, airborne, blocking, and recovering targets where applicable. Mark a route **verified** only after it connects at 60 Hz in the game build; the frame targets above are design starting points, not a claim that unseen gameplay data has already been tested.
