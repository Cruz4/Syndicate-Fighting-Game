# Silent Verse — complete 22-action sprite pack

164 individual transparent 512 × 512 RGBA character PNGs, numbered in playback order. 22 action groups / 23 clips: forward and backward walking are separate clips within group 02. An additional 30 separate effect PNGs use the same canvas size. All character frames use origin (256,430). Import `frames` folders, not previews. Keep one origin and canvas for every animation; do not trim or recenter frames individually.

His rooted, slow-breathing idle, measured slide-step footwork, economical deflections, and precise straight strikes are specific to his footsies / counter-striker style. Frame holds vary by action; timings are supplied as 60 Hz simulation ticks in animation.json. Unique drawings are not gameplay ticks.

Six specials: Poetic Jab, Low Stance, Acrobatic Flip, Zen Palm, Verse Shift, Focus Guard. Supers: The Pulitzer and Control the Narrative. Finisher: The Masterpiece. Ten named combo routes are included. Control the Narrative's slowing field lasts exactly 4 seconds (240 simulation ticks); its speed multiplier is a playtest proposal. Focus Guard has a proposed 2-tick perfect-parry window.

`effects` contains ZenPalmBlast, VerseShiftLetters, NarrativeSlowAura, MasterpieceImpactWords, and FocusGuardFlash. Spawn/attach these as separate objects; the finisher's word impact belongs on the opponent, not on Silent Verse. No opponent is baked into the fighter sprites.

Artwork and design metadata are supplied; damage, hitboxes, meter gain, cancel windows, exact input handling, and combo connections require engine implementation and playtesting. The combo timings are design targets, not verified gameplay results. Original generation prompts are included.
