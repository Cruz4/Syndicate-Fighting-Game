# Commodious Spells — Complete 22-Action Sprite Pack

184 character cels plus 6 separate Rune Palm effect cels, all transparent 512 × 512 PNGs in 22 action groups / 24 clips. Forward/backward walking and Borrowed Face activation/reversion each have separate clip folders. All cels have the same canvas size.

Each action contains a `frames` folder with zero-padded numbered individual PNGs and `animation.json` with playback order and suggested speed. Import PNGs in filename order. Suggested speeds are preview starting points.

Six moves: Dread Lash, Mirror Step, Rune Palm, Crossfade Lift, Double Take and Identity Guard. Supers: Borrowed Face and Dread Constellation. Finisher: House of Many Faces. Ten named combo routes are included.

Borrowed Face provides activation and reversion artwork. Its 15-second playable copied form uses the current opponent's existing sprites and moves. See the supplied gameplay contract and implementation notes for the state swap, timer and reversion events. The ZIP contains assets and specifications, not a completed game-engine implementation.

Rune Palm has a separate six-cel delayed-sigil effect in `effects/RunePalmSigil`, with an 18-tick delay specification. Other props and spell effects in character clips are baked into those PNGs. Opponent sprites and victim animations are controlled separately by the game. `previews` contains contact sheets and animated GIFs for review.
