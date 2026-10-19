# Nocturne — complete 22-action sprite pack

Individual transparent 512 × 512 RGBA PNGs, numbered in playback order. 22 action groups / 23 clips: walking forward and backward are separate sequences in group 02. Import the `frames` folders, not the previews. All character frames share origin (256,430); use the same GDevelop object origin for every animation, without trimming or recentering.

His low predatory idle, toe-first prowl, compact shadow dash, and aerial attacks are specific to his rushdown style. Cape and locs provide secondary motion. Playback holds and proposed move inputs are in animation.json. Gameplay runs at 60 Hz; unique drawings are not simulation ticks.

Six regular moves: Fang Slash, Shadow Step, Vamp Kick, Goth Uppercut, Mist Displace, Low Spikes. Supers: Rage Subgenre (6-second speed/lifesteal buff) and Crimson Stage. Finisher: The Narcissist. Ten named combo routes included.

Separate effects belong in `effects`: attach/spawn them in the engine. Finisher opponent and cathedral placement require engine choreography. No opponent is baked into character frames. Proposed speed multipliers, lifesteal amount, hitboxes, damage, cancel windows, and combo timing require engine implementation and playtesting. This archive contains artwork and design metadata, not a working game implementation.
