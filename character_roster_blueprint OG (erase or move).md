# 17-CHARACTER HIP-HOP FIGHTING GAME MASTER PRODUCTION BLUEPRINT

This master document serves as the absolute structural and legal source of truth for your 2D/2.5D fighting game. All real-world names and trademarks have been aggressively expunged and replaced with entirely fictionalized archetypes, title-based aliases, and unique visual motifs. 

---

## GLOBAL AI IMAGE GENERATION PROMPT TEMPLATE

To ensure perfect visual consistency, matching perspective, art style, and clean assets that your AI programming agent can splice flawlessly, use this exact prompt template structure. Fill in the bracketed variables `[...]` for each character using the specifications provided in the roster below.

### The Master Prompt Template:
> **`Full 2D fighting game sprite sheet grid, 128x128 pixel resolution per frame, transparent background, clean alpha channel. [CHARACTER DESIGN DESCRIPTIONS]. Highly stylized cel-shaded anime video game aesthetic, crisp line art, uniform cinematic flat colors, sharp lighting, side-view fighting game camera angle perspective. Arranged in a continuous horizontal sequence from left to right. No background elements, no text, no watermarks, perfectly centered frames, consistent scale.`**

---

## ATTRIBUTE & FRAME MATRIX SPECS

### The 4-Stat Attributes System
*   **STR (Strength):** Damage output per individual hit [1 to 5].
*   **SPD (Speed):** Movement velocity and attack frame data speed [1 to 5].
*   **DEF (Defense):** Health pool size, guard durability, and hyper-armor [1 to 5].
*   **TECH (Technique):** Combo complexity, special meter utility, and zoning [1 to 5].

### Global Frame Index Layout
All characters utilize a mathematically aligned 69-frame sequence. Ensure your AI programming agent reads these exact indices for mapping animations to game inputs:
1.  **Idle Stance Loop:** Frames 01–06 (6 Frames)
2.  **Forward/Backward Walk Loop:** Frames 07–12 (6 Frames)
3.  **Crouching Down Stance:** Frames 13–15 (3 Frames)
4.  **Jumping Up/Vertical Arc:** Frames 16–19 (4 Frames)
5.  **Dashing Forward/Back Blur:** Frames 20–22 (3 Frames)
6.  **Regular Move 1 (Light Jab/Punch):** Frames 23–25 (3 Frames) [Active frame: 24]
7.  **Regular Move 2 (Heavy Attack/Kick):** Frames 26–30 (5 Frames) [Active frame: 28]
8.  **Regular Move 3 (Crouching Low Sweep):** Frames 31–33 (3 Frames) [Active frame: 32]
9.  **Regular Move 4 (Aerial/Jump Strike):** Frames 34–36 (3 Frames) [Active frame: 35]
10. **Regular Move 5 (Special Teleport State):** Frames 37–39 (3 Frames)
11. **Regular Move 6 (Defensive Counter/Parry Pose):** Frames 40–42 (3 Frames)
12. **Light Hit Flinch (High):** Frames 43–45 (3 Frames)
13. **Heavy Hit Flinch (Stagger/Crumple):** Frames 46–50 (5 Frames)
14. **Defeat / Knockout (K.O. Flat on Floor):** Frames 51–53 (3 Frames)
15. **Super Move 1 (Projectile Launch):** Frames 54–59 (6 Frames) [Projectile spawns on frame 57]
16. **Super Move 2 (Command Grab Lunge):** Frames 60–65 (6 Frames) [Grab check active frames 62-63]
17. **Finisher Move (Cinematic Trigger Pose):** Frames 66–69 (4 Frames) [Triggers full-screen background layer overlay]

---

## THE 17-CHARACTER COMPLETE ROSTER BLUEPRINTS

### CHARACTER #1
*   **Fictional Identity Name:** GLITCH-STREAM
*   **Aesthetics:** A quirky, retro-futuristic arcade hacker wearing a giant yellow plastic visor, a high-collared neon windbreaker, and custom high-tops with pixelated neon screens on the sides.
*   **Stats:** STR: 2 | SPD: 4 | DEF: 2 | TECH: 5
*   **Fighting Style:** Digital Trickster / Gadget Zoner. Uses goofy internet memes and low-fi electronic gadgets to control the screen.
*   **Regular Moves (6):** 
    1. *Byte Kick* (Frms 23-25) – A quick hop kick that leaves a trailing trail of 8-bit pixels.
    2. *Web Dash* (Frms 26-30) – A forward slide that avoids high projectiles.
    3. *Console Parry* (Frms 31-33) – A defensive stance that mirrors light projectile damage.
    4. *Retro Uppercut* (Frms 34-36) – A rising fist stylized like an arcade game animation.
    5. *Data Stream* (Frms 37-39) – A short forward teleport leaving a glitch effect.
    6. *Grid Sweep* (Frms 40-42) – A low crouch sweep that temporarily slows opponent walking speed.
*   **Super Moves (2):**
    *   *Viral Upload* (Frms 54-59): Throws an exploding retro handheld console across the stage.
    *   *The Trendsetter* (Frms 60-65): Summons a flying pixelated drone that drops flashbang items.
*   **Finisher Move (1):** 
    *   *Global Sync* (Frms 66-69): Traps the opponent inside a massive, collapsing 1990s desktop monitor screen that violently detonates.
*   **Specific AI Prompt Segment:** `A quirky retro-futuristic arcade hacker character, slender build, wearing an oversized bright neon-yellow plastic visor covering the upper face, a high-collared 90s neon-blue windbreaker jacket, and bulky custom high-top sneakers displaying glowing pixelated neon grid screens on the side profile.`

### CHARACTER #2
*   **Fictional Identity Name:** VANGUARD
*   **Aesthetics:** A rugged, heavy-duty post-apocalyptic survivalist covered in military-grade ballistic vests, tactical knee pads, and heavy chrome arm guards. His face is completely hidden behind a heavily scratched riot helmet.
*   **Stats:** STR: 5 | SPD: 2 | DEF: 5 | TECH: 1
*   **Fighting Style:** Heavy Juggernaut / Brawler. Relies on unstoppable hyper-armor attacks and punishing physical blows.
*   **Regular Moves (6):**
    1. *Shield Charge* (Frms 23-25) – A forward bull-rush that absorbs one incoming hit.
    2. *Basement Slam* (Frms 26-30) – A heavy overhead double-axe handle punch.
    3. *Club Sweep* (Frms 31-33) – A slow, heavy low kick that causes a hard knockdown.
    4. *Riot Uppercut* (Frms 34-36) – A crushing vertical forearm strike.
    5. *Iron Stand* (Frms 37-39) – A short-range command teleport where he sinks into a steel bunker door.
    6. *Tactical Stomp* (Frms 40-42) – Creates a short-range shockwave along the ground.
*   **Super Moves (2):**
    *   *Bulletproof* (Frms 54-59): Grants temporary complete damage resistance against projectiles for 5 seconds.
    *   *Vanguard Strike* (Frms 60-65): A devastating running clothesline that crashes through blocks.
*   **Finisher Move (1):**
    *   *The Gold Mine* (Frms 66-69): Slams the ground, trapping the opponent in a collapsing vault of heavy bullion bars before dealing a final explosive shield bash.
*   **Specific AI Prompt Segment:** `A rugged post-apocalyptic survivalist brawler, heavily built muscular build, wearing layers of thick military-grade tactical ballistic vests, heavy solid-chrome arm guards, and a dark scratched tactical riot helmet with a blacked-out visor completely obscuring the face.`

### CHARACTER #3
*   **Fictional Identity Name:** DON CULINARY
*   **Aesthetics:** A towering, mountainous Italian-American street chef wearing an immaculate, heavily stained white culinary apron, heavy work boots, and a massive red chef's hat.
*   **Stats:** STR: 4 | SPD: 2 | DEF: 4 | TECH: 3
*   **Fighting Style:** Heavy Grappler. Uses massive physical presence, command grabs, and kitchen tools to dominate up close.
*   **Regular Moves (6):**
    1. *Tenderizer* (Frms 23-25) – A rapid series of open-palm slaps to the chest.
    2. *Platter Slide* (Frms 26-30) – A low-profile charge utilizing a giant silver serving tray.
    3. *Cleaver Sweep* (Frms 31-33) – A heavy low kick that targets the shins.
    4. *Kitchen Rise* (Frms 34-36) – A heavy lifting choke-slam.
    5. *Smoke Screen* (Frms 37-39) – A short teleport disguised as a massive puff of cooking steam.
    6. *Order Up* (Frms 40-42) – A short-range counter that catches mid-level physical attacks.
*   **Super Moves (2):**
    *   *The Feast* (Frms 54-59): A devastating command grab that slams the opponent directly through a massive dining table.
    *   *Heavy Market* (Frms 60-65): Rolls an enormous, heavy wheel of cheese across the ground as a slow-moving, high-damage projectile.
*   **Finisher Move (1):**
    *   *The Masterpiece* (Frms 66-69): Traps the opponent inside a giant, roaring brick pizza oven that explodes outward in a wave of molten lava and ash.
*   **Specific AI Prompt Segment:** `A towering mountainous chef character, extremely large heavy build, wearing a clean but red-sauce stained white cotton culinary apron, large dark leather industrial work boots, and a tall dramatic crimson-red chef hat.`

### CHARACTER #4
*   **Fictional Identity Name:** COUNT RED
*   **Aesthetics:** A slender, pale male vampire lord wearing a tattered crimson velvet cape, high-fashion spiked goth leather boots, and glowing red eyes.
*   **Stats:** STR: 3 | SPD: 5 | DEF: 2 | TECH: 3
*   **Fighting Style:** High-Mobility Rushdown. Blends lightning-fast aerial movements with aggressive, chaotic cross-ups.
*   **Regular Moves (6):**
    1. *Fang Slash* (Frms 23-25) – A quick forward claw swipe that leaves red trail marks.
    2. *Shadow Step* (Frms 26-30) – A fast forward dash that passes completely through the opponent.
    3. *Vamp Kick* (Frms 31-33) – A diving downward kick from mid-air.
    4. *Goth Uppercut* (Frms 34-36) – An upward leap enveloped in dark energy.
    5. *Mist Displace* (Frms 37-39) – A high-speed aerial teleport turning into a cloud of bats.
    6. *Low Spikes* (Frms 40-42) – Summons a short row of dark crystals along the ground.
*   **Super Moves (2):**
    *   *Rage Subgenre* (Frms 54-59): Automatically boosts his attack speed and grants a health-leech effect for 6 seconds.
    *   *Crimson Stage* (Frms 60-65): Fires a highly compressed wave of dark energy horizontally across the screen.
*   **Finisher Move (1):**
    *   *The Narcissist* (Frms 66-69): Drags the opponent into a dark gothic cathedral where they are shredded by a massive storm of sharp, flying vinyl record discs.
*   **Specific AI Prompt Segment:** `A slender pale gothic vampire warrior, long elegant frame, sharp features, glowing crimson red eyes, wearing a tattered dark-red velvet cape, spiked black leather alternative goth high boots, and shredded black denim.`

### CHARACTER #5
*   **Fictional Identity Name:** POET LAUREATE
*   **Aesthetics:** A stoic, silent martial arts monk dressed in traditional simple white cotton gi pants, a clean minimalist grey hoodie, and hands tightly wrapped in heavy boxing tape.
*   **Stats:** STR: 3 | SPD: 4 | DEF: 3 | TECH: 4
*   **Fighting Style:** Footsies / Counter-Striker. Focuses on spatial control, flawless frame data, and devastating punishes.
*   **Regular Moves (6):**
    1. *Poetic Jab* (Frms 23-25) – A lightning-fast, high-priority straight punch.
    2. *Low Stance* (Frms 26-30) – A low crouch that evades high attacks and allows an instant sweep.
    3. *Acrobatic Flip* (Frms 31-33) – A backwards evasion leap that can transition into a divekick.
    4. *Zen Palm* (Frms 34-36) – A short-range energy blast emitted directly from the hand.
    5. *Verse Shift* (Frms 37-39) – A teleport leaving a mirage of floating, golden dictionary letters behind.
    6. *Focus Guard* (Frms 40-42) – A unique parry that builds massive special meter when timed perfectly.
*   **Super Moves (2):**
    *   *The Pulitzer* (Frms 54-59): Launches a fast, unblockable combo of precise strikes that locks the opponent in place.
    *   *Control the Narrative* (Frms 60-65): Creates an aura that completely slows down the opponent's movement speed for 4 seconds.
*   **Finisher Move (1):**
    *   *The Masterpiece* (Frms 66-69): The fighter unleashes a singular, devastating punch that causes giant, stylized comic-book text words to violently explode outward from the opponent's body.
*   **Specific AI Prompt Segment:** `A stoic focused young martial arts monk, athletic built, wearing loose traditional white cotton gi pants paired with a clean minimalist heather-grey streetwear pullover hoodie, hands and wrists heavily wrapped in white athletic training tape.`

### CHARACTER #6
*   **Fictional Identity Name:** CAPTAIN BOAT
*   **Aesthetics:** A colorful, eccentric sea captain wearing a bright red rubber raincoat, unmatched neon-orange rain boots, and carrying a glowing toy steering wheel.
*   **Stats:** STR: 2 | SPD: 4 | DEF: 2 | TECH: 5
*   **Fighting Style:** Playful Zoner / Trapper. Uses aquatic-themed toys, bouncy items, and psychedelic colors to create obstacles.
*   **Regular Moves (6):**
    1. *Anchor Kick* (Frms 23-25) – A heavy spinning kick with a high knockback radius.
    2. *Slide Deck* (Frms 26-30) – A slippery low slide that moves across half the screen.
    3. *Toy Toss* (Frms 31-33) – Throws a bouncy rubber boat that travels in erratic arcs.
    4. *Rising Wave* (Frms 34-36) – A simple anti-air vertical jump kick.
    5. *Bubble Warp* (Frms 37-39) – A teleport where he pops out of a giant soap bubble.
    6. *Harpoon Hook* (Frms 40-42) – A mid-range command grab that pulls the opponent closer.
*   **Super Moves (2):**
    *   *The Yacht Party* (Frms 54-59): Summons a massive, slow-moving pink toy submarine that crushes everything in its path.
    *   *Neon Aquarium* (Frms 60-65): Spills a neon-colored oil slick on the floor that causes the opponent to constantly trip and slip.
*   **Finisher Move (1):**
    *   *Deep Dive* (Frms 66-69): Traps the opponent inside a giant, pressurized neon-pink lava lamp that violently shatters under extreme sonic bass.
*   **Specific AI Prompt Segment:** `An eccentric playful sea captain character, medium build, wearing a highly vibrant shiny bright-red rubberized raincoat, mismatched neon-orange rain boots, holding a glowing translucent plastic toy ship steering wheel.`

### CHARACTER #7
*   **Fictional Identity Name:** GATOR-BANE
*   **Aesthetics:** A gritty, chaotic swamp bandit wearing heavy camouflage overalls, a battered straw hat, and glowing neon-green swamp mud dripping from his boots.
*   **Stats:** STR: 4 | SPD: 3 | DEF: 2 | TECH: 3
*   **Fighting Style:** Dirty Fighting / Bruiser. Uses unpredictable movements, low attacks, and sudden bursts of high damage.
*   **Regular Moves (6):**
    1. *Mud Slap* (Frms 23-25) – A blinding pocket-sand style attack that lowers opponent accuracy.
    2. *Gator Crawl* (Frms 26-30) – A low-profile dash that slides directly under high projectiles.
    3. *Heavy Boot* (Frms 31-33) – A high-damage front kick that breaks guards.
    4. *Rising Sickle* (Frms 34-36) – An upward slashing tool attack.
    5. *Swamp Warp* (Frms 37-39) – Sinks directly into a puddle of black mud and emerges behind the opponent.
    6. *Voodoo Counter* (Frms 40-42) – A defensive stance that inflicts minor recoil damage if hit.
*   **Super Moves (2):**
    *   *The Tunnel Vision* (Frms 54-59): Charges forward with an erratic, unstoppable multi-hit slashing frenzy.
    *   *Bompano Blast* (Frms 60-65): Fires a massive, continuous beam of neon green swamp-energy horizontally.
*   **Finisher Move (1):**
    *   *The Everglades* (Frms 66-69): Summons a massive, prehistoric mechanical alligator from beneath the stage to drag the opponent into the dark waters.
*   **Specific AI Prompt Segment:** `A gritty chaotic southern swamp bandit fighter, lean weathered build, wearing dark camouflage heavy canvas overalls over a bare chest, a tattered frayed straw sun hat, with thick glowing neon-green mud dripping off heavy work boots.`

### CHARACTER #8
*   **Fictional Identity Name:** CHROME SENTINEL
*   **Aesthetics:** A cold, stoic cybernetic assassin wrapped in a dark slate-grey tactical trench coat. His arms are entirely mechanical chrome, and he wears a glossy black visor across his eyes.
*   **Stats:** STR: 4 | SPD: 3 | DEF: 3 | TECH: 3
*   **Fighting Style:** Mid-Range Sentinel. Uses extending mechanical limbs and cold, methodical strikes to slice up space.
*   **Regular Moves (6):**
    1. *Blade Slice* (Frms 23-25) – A horizontal slash using an energy blade built into his forearm.
    2. *Low Caliber* (Frms 26-30) – A sweeping low slide kick.
    3. *Chrome Hook* (Frms 31-33) – Extends his mechanical arm to grab the opponent from afar.
    4. *Sky Slice* (Frms 34-36) – A vertical anti-air blade slash.
    5. *Cyber Drift* (Frms 37-39) – A digital teleport leaving a trail of green binary code behind.
    6. *Shield Module* (Frms 40-42) – Deploys a small stationary shield that blocks one projectile.
*   **Super Moves (2):**
    *   *No Heart* (Frms 54-59): Instantly unlocks maximum damage output for his mechanical strikes for 5 seconds.
    *   *The Slaughter* (Frms 60-65): Fires a hyper-fast barrage of energy blades straight forward across the screen.
*   **Finisher Move (1):**
    *   *The Core Dump* (Frms 66-69): Hooks the opponent up to a massive server tower that overloads their system with a catastrophic blast of electricity.
*   **Specific AI Prompt Segment:** `A cold robotic cybernetic sci-fi assassin character, wearing a long buttoned dark slate-grey tactical canvas trench coat, featuring fully mechanical reflective chrome bionic arms and a seamless glossy black digital visor wrapping around the eyes.`

### CHARACTER #9
*   **Fictional Identity Name:** THAUMATURGE
*   **Aesthetics:** A wild, chaotic rockstar magician wearing a heavily patched denim jacket, a massive crown made of twisted guitar strings, and carrying a weaponized microphone stand.
*   **Stats:** STR: 3 | SPD: 3 | DEF: 2 | TECH: 5
*   **Fighting Style:** Freestyle Combo / Stance Fighter. Can switch between an aggressive melee stance and a chaotic magical stance.
*   **Regular Moves (6):**
    1. *Cord Whip* (Frms 23-25) – Whips the microphone cord like a mid-range laser string.
    2. *Stage Dive* (Frms 26-30) – A flying aerial body slam with high frame-advantage.
    3. *Guitar Sweep* (Frms 31-33) – Slashes a broken guitar neck along the floor.
    4. *Amplifier Rise* (Frms 34-36) – An upward explosion of sound waves that acts as an anti-air.
    5. *Mixtape Teleport* (Frms 37-39) – Disappears in a sudden flash of spinning cassette tapes.
    6. *Feedback Loop* (Frms 40-42) – A defensive barrier that reflects physical hits.
*   **Super Moves (2):**
    *   *The Carter* (Frms 54-59): Launches a relentless, multi-hit string of acrobatic attacks that cannot be interrupted.
    *   *Fireman* (Frms 60-65): Summons a continuous wall of intense, burning green fire across the stage floor.
*   **Finisher Move (1):**
    *   *The Thaumaturgy* (Frms 66-69): Teleports the opponent onto a massive, crumbling rock stadium stage that is struck by a catastrophic cosmic meteor shower.
*   **Specific AI Prompt Segment:** `A wild chaotic rockstar magician wizard, wearing a heavily patched and shredded blue denim jacket over a graphic tee, sporting an abstract large crown constructed from coiled silver guitar strings, holding a vintage metal microphone stand as a magic staff.`

### CHARACTER #10
*   **Fictional Identity Name:** THE MASTERMIND
*   **Aesthetics:** A booming, wealthy mafia kingpin dressed in an oversized, white silk tailored suit, wearing ten heavy gold rings, and a massive cigar that plumes dark smoke.
*   **Stats:** STR: 5 | SPD: 1 | DEF: 4 | TECH: 4
*   **Fighting Style:** Luxury Juggernaut / Command Zoner. Moves very slowly but deals catastrophic damage and commands area control using wealth assets.
*   **Regular Moves (6):**
    1. *Cigar Flick* (Frms 23-25) – Throws a burning ember that deals minor passive burning damage.
    2. *The Executive* (Frms 26-30) – A powerful forward shoulder tackle that causes wall-bounces.
    3. *Cane Sweep* (Frms 31-33) – Sweeps a solid gold walking cane across the opponent's ankles.
    4. *Maybach Rise* (Frms 34-36) – A booming upward headbutt with massive hyper-armor.
    5. *Smoke Illusion* (Frms 37-39) – Melts into a thick cloud of expensive cigar smoke and reappears.
    6. *Rich Guard* (Frms 40-42) – Absorbs a hit and converts the damage directly into special meter.
*   **Super Moves (2):**
    *   *The Port of Miami* (Frms 54-59): Summons a luxury sports car to speed across the stage, running over the opponent.
    *   *Rich Forever* (Frms 60-65): Rains down a massive, crushing storm of heavy gold coins across the entire screen.
*   **Finisher Move (1):**
    *   *The Mastermind* (Frms 66-69): Traps the opponent inside a massive, private bank vault that is buried under millions of dollars of crushing gold bullion.
*   **Specific AI Prompt Segment:** `An enormous heavy-set mafia kingpin godfather boss, dressed in a luxury oversized white silk double-breasted tailored suit jacket, wearing thick gold rings on all ten fingers, holding a large smoldering luxury cigar emitting a stream of dark thick smoke.`

### CHARACTER #11
*   **Fictional Identity Name:** NITRO-REBEL
*   **Aesthetics:** A hyper-energetic, youthful rebel fighter wearing a bright blue neon motocross racing jumpsuit, a matching helmet with a dark tinted visor, and a heavy tactical backpack.
*   **Stats:** STR: 3 | SPD: 5 | DEF: 2 | TECH: 4
*   **Fighting Style:** High-Speed Aggressor / Rekka Fighter. Focuses on relentless, unending close-range pressure and mix-ups.
*   **Regular Moves (6):**
    1. *Racer Jab* (Frms 23-25) – A lightning-fast multi-hit punching sequence.
    2. *Low Engine* (Frms 26-30) – A fast, sliding kick that goes beneath low defenses.
    3. *Bike Hop* (Frms 31-33) – A leaping overhead kick that breaks standing blocks.
    4. *Exhaust Rise* (Frms 34-36) – A vertical flip kick that shoots smoke downward.
    5. *Nitro Dash* (Frms 37-39) – A hyper-fast teleport that leaves a burning tire track behind.
    6. *Clutch Counter* (Frms 40-42) – A brief parry stance that leads directly into a grab.
*   **Super Moves (2):**
    *   *The Top* (Frms 54-59): Summons a speeding dirtbike to execute a violent, multi-hit spin attack across the screen.
    *   *Unstoppable Run* (Frms 60-65): Temporarily removes all cooldowns on his regular special moves for 5 seconds.
*   **Finisher Move (1):**
    *   *The Arena Tour* (Frms 66-69): Traps the opponent in the center of a massive, roaring dirt track stadium while a dozen stunt bikes execute high-speed, explosive tricks directly over them.
*   **Specific AI Prompt Segment:** `A hyper-energetic teenage racing rebel character, slim athletic build, wearing a bright neon-blue and black leather motocross racing jumpsuit, a full-face matching racing helmet with a dark reflective black tinted visor hiding the head completely.`

### CHARACTER #12
*   **Fictional Identity Name:** BROADWAY PINK
*   **Aesthetics:** A classic 1920s jazz-age showman wearing a bright pink pinstripe tuxedo, a matching bowler hat, and carrying a shiny silver cane.
*   **Stats:** STR: 2 | SPD: 5 | DEF: 2 | TECH: 4
*   **Fighting Style:** Agility / Feint Master. Uses dizzying dance steps, cane strikes, and misdirection to frustrate opponents.
*   **Regular Moves (6):**
    1. *Cane Spin* (Frms 23-25) – Spins his cane rapidly in front of him to block light incoming projectiles.
    2. *Slide Step* (Frms 26-30) – A classic theatrical stage slide across the floor.
    3. *Hat Throw* (Frms 31-33) – Throws his razor-rimmed bowler hat like a boomerang.
    4. *Broadway Rise* (Frms 34-36) – A spinning upward leap with his cane extended.
    5. *Spotlight Warp* (Frms 37-39) – Teleports to wherever a literal theatre spotlight shines on the stage.
    6. *Tip Tap* (Frms 40-42) – A fast series of low-hitting tap-dance kicks.
*   **Super Moves (2):**
    *   *The Big Stage* (Frms 54-59): Summons a wall of brass instruments to blow a massive, screen-wide sonic shockwave.
    *   *Curtain Call* (Frms 60-65): A high-speed, invisible dash that strikes the opponent multiple times if it connects.
*   **Finisher Move (1):**
    *   *The Final Act* (Frms 66-69): Traps the opponent under a massive, heavy iron theater curtain that collapses violently from the ceiling.
*   **Specific AI Prompt Segment:** `A retro 1920s theatrical jazz showman entertainer, dapper build, wearing a sharp tailored bright pink pinstripe formal tuxedo jacket, a matching pink vintage bowler hat, holding a polished shiny silver metal show cane.`

### CHARACTER #13
*   **Fictional Identity Name:** NEON-PUMP
*   **Aesthetics:** A chaotic, neon-haired cyber-punk skater wearing an absurdly oversized neon-pink puffer vest, bleached spiked hair, and a heavy chain made of giant plastic candy pieces.
*   **Stats:** STR: 2 | SPD: 5 | DEF: 2 | TECH: 4
*   **Fighting Style:** Hyper-Aggressive Speedster. Relies on frantic, chaotic button inputs to overwhelm opponents with sheer speed.
*   **Regular Moves (6):**
    1. *Skate Slap* (Frms 23-25) – Whacks the opponent across the face with a colorful skateboard.
    2. *Grind Slide* (Frms 26-30) – Grinds across the floor on his sneakers, hitting low.
    3. *Flip Trick* (Frms 31-33) – An aerial spinning kick that evades ground attacks.
    4. *Neon Rise* (Frms 34-36) – A vertical rocket-jump propelled by neon spray paint.
    5. *Glitch Warp* (Frms 37-39) – Teleports a short distance away leaving a pixelated explosion.
    6. *Spray Blind* (Frms 40-42) – Blasts neon paint forward to briefly disorient the opponent.
*   **Super Moves (2):**
    *   *Gucci Gang* (Frms 54-59): Summons a chaotic stampede of neon-colored robotic tigers across the floor.
    *   *The Hype Train* (Frms 60-65): Rockets forward horizontally wrapped in a massive, spinning tornado of internet emojis.
*   **Finisher Move (1):**
    *   *The Viral Drop* (Frms 66-69): Traps the opponent inside a massive, exploding internet server rack that detonates in a wave of neon pink fire.
*   **Specific AI Prompt Segment:** `A chaotic alternative cyber-punk skater teenager, short build, spiked messy bleached blonde hair with neon highlights, wearing an absurdly oversized neon-pink puffy winter down vest, loose shorts, carrying a neon graffiti skateboard.`

### CHARACTER #14
*   **Fictional Identity Name:** SPICE-DRILL
*   **Aesthetics:** A stylized, retro-drill brawler dressed in a bright neon-green jumpsuit, wearing giant platform sneakers, and massive cyber-punk space buns hair.
*   **Stats:** STR: 3 | SPD: 4 | DEF: 3 | TECH: 3
*   **Fighting Style:** Mid-Range Space Controller. Uses an oversized, weaponized chrome microphone cord like a whip to dictate spacing.
*   **Regular Moves (6):**
    1. *Cord Lash* (Frms 23-25) – Whips the chrome microphone cord horizontally across the screen.
    2. *Bass Sweep* (Frms 26-30) – Slashes the cord along the ground to trip up running opponents.
    3. *Platform Stomp* (Frms 31-33) – A heavy overhead stomp that breaks low guards.
    4. *Drill Rise* (Frms 34-36) – An upward spinning leap wrapped in musical equalizer bars.
    5. *Sonic Warp* (Frms 37-39) – Teleports by turning into a literal soundwave that travels along the ground.
    6. *Vocal Shield* (Frms 40-42) – Spins the microphone rapidly to deflect oncoming physical attacks.
*   **Super Moves (2):**
    *   *The Bronx Bounce* (Frms 54-59): Creates a massive, screen-wide ground tremor that forces knockdowns on un-jumped targets.
    *   *Munch* (Frms 60-65): A high-damage command grab where she traps the opponent in a giant, crushing neon jaw projection.
*   **Finisher Move (1):**
    *   *The Sound Clash* (Frms 66-69): Traps the opponent in front of a monolithic wall of towering concert speakers that blast a catastrophic, destructive wall of pure bass.
*   **Specific AI Prompt Segment:** `A young female street fighter character, confident expression, wearing a tight bright neon-green athletic jumpsuit, massive oversized urban platform sneakers, hair styled into two large round cyber-punk space-buns on the side of her head.`

### CHARACTER #15
*   **Fictional Identity Name:** MATRIARCH GORILLA
*   **Aesthetics:** A massive, towering armored warrior queen clad in heavy, ancient clay-colored plate mail armor, wearing a helmet shaped like a roaring gorilla skull.
*   **Stats:** STR: 5 | SPD: 2 | DEF: 4 | TECH: 2
*   **Fighting Style:** Heavy Impact Juggernaut. Relies on raw physical power, high stagger frames, and heavy earth-shaking strikes.
*   **Regular Moves (6):**
    1. *Primal Fist* (Frms 23-25) – A devastating, high-impact straight right hand punch.
    2. *Earth Crack* (Frms 26-30) – Slams her armored fists down to break standing blocks.
    3. *Ankle Cracker* (Frms 31-33) – A heavy low-sweeping kick with massive knockback.
    4. *Alpha Rise* (Frms 34-36) – A booming, leaping vertical headbutt with active hyper-armor.
    5. *Clay Shroud* (Frms 37-39) – Sinks into the dirt and explodes back out directly underneath the enemy.
    6. *Iron Roar* (Frms 40-42) – A short-range sonic shout that staggers close-range targets.
*   **Super Moves (2):**
    *   *The Crunk Energy* (Frms 54-59): Instantly grants maximum hyper-armor to all her regular moves for 6 seconds.
    *   *FGD* (Frms 60-65): A running, unblockable tackle that carries the opponent completely across the stage and smashes them into the wall.
*   **Finisher Move (1):**
    *   *The Tribal Kingdom* (Frms 66-69): Banishes the opponent into a deep, subterranean cavern where they are crushed under a massive, collapsing landslide of solid gold statues.
*   **Specific AI Prompt Segment:** `A massive powerful armored female warrior queen, heavy-set physical stature, clad in full-body ancient clay-colored rough plate mail armor, wearing an intimidating heavy knight helmet sculpted in the shape of a roaring gorilla skull.`

### CHARACTER #16
*   **Fictional Identity Name:** CORPORATE MAROON
*   **Aesthetics:** A glamorous, high-fashion corporate assassin wearing a sleek, tailored dark maroon business suit, diamond-flecked sunglasses, and weaponized, razor-sharp metallic fingernails.
*   **Stats:** STR: 4 | SPD: 4 | DEF: 2 | TECH: 3
*   **Fighting Style:** Aggressive Pressure / Slasher. Uses rapid claw strikes, high-fashion accessories, and fast mix-ups to shred guards.
*   **Regular Moves (6):**
    1. *Diamond Slash* (Frms 23-25) – A quick X-shaped swipe with her metallic claws.
    2. *Heel Sweep* (Frms 26-30) – A low-profile kick utilizing her razor-sharp high heels.
    3. *Glitz Dash* (Frms 31-33) – A forward slide that avoids mid-level projectiles.
    4. *Vogue Rise* (Frms 34-36) – A beautiful, spinning upward vertical claw strike.
    5. *Flash Warp* (Frms 37-39) – Disappears in a blinding explosion of paparazzi camera flashes and emerges behind.
    6. *Bling Block* (Frms 40-42) – A parry stance that leaves the opponent temporarily blinded if they strike it.
*   **Super Moves (2):**
    *   *Bodak Fury* (Frms 54-59): Launches a fast, theatrical, multi-hit execution string across the screen.
    *   *Invasion of Privacy* (Frms 60-65): Fires a massive, horizontal laser beam of diamond dust directly from her sunglasses.
*   **Finisher Move (1):**
    *   *The Platinum Record* (Frms 66-69): Traps the opponent inside a massive, spinning industrial vinyl press that crushes them into a flat, solid platinum disc.
*   **Specific AI Prompt Segment:** `A glamorous high-fashion female corporate boss assassin character, wearing a perfectly fitted sharp dark maroon tailored business suit pantsuit, wearing diamond-flecked designer sunglasses, displaying long weaponized silver metallic fingernail talons.`

### CHARACTER #17
*   **Fictional Identity Name:** RED-BOOMBOX
*   **Aesthetics:** A wild, high-energy party rockstar wearing a neon-red denim vest covered in glowing spikes, carrying a massive weaponized boombox on her shoulder.
*   **Stats:** STR: 3 | SPD: 4 | DEF: 2 | TECH: 4
*   **Fighting Style:** Sonic Disrupter / Pressure. Uses loud audio blasts, erratic movements, and high-energy club props to dominate space.
*   **Regular Moves (6):**
    1. *Boombox Bash* (Frms 23-25) – Swings her heavy metallic boombox forward like a club.
    2. *Bass Slide* (Frms 26-30) – Slides low along the floor while blasting a low soundwave.
    3. *Party Hop* (Frms 31-33) – A quick leaping overhead kick that avoids low sweeps.
    4. *Volume Rise* (Frms 34-36) – An upward explosion of red neon sound waves.
    5. *Red Shift* (Frms 37-39) – Teleports away leaving a cloud of glittering red confetti.
    6. *Audio Counter* (Frms 40-42) – A brief defensive stance that blasts close targets away with sonic feedback if hit.
*   **Super Moves (2):**
    *   *The SkeeYee* (Frms 54-59): Fires a massive, continuous horizontal soundwave blast from her boombox across the screen.
    *   *Pound Town* (Frms 60-65): Launches an aggressive running command grab that slams the opponent repeatedly into the stage floor.
*   **Finisher Move (1):**
    *   *The Ultimate Afterparty* (Frms 66-69): Traps the opponent in the center of a massive, collapsing wall of neon speakers that detonate under an extreme, catastrophic wave of sonic audio overload.
*   **Specific AI Prompt Segment:** `A wild high-energy female party rockstar character, wearing a vibrant neon-red denim vest covered in spikes, carrying an enormous retro metal ghetto-blaster boombox stereo on her right shoulder profile.`
