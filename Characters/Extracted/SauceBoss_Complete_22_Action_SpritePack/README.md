# Sauce Boss — Complete 22-Action Sprite Pack

175 separate transparent 512 × 512 PNG frames across 22 action groups (23 clips because forward and backward walk are separate).

Each action has a `frames` folder with numbered individual PNGs and an `animation.json` with playback order and suggested playback speed. All PNG canvases are the same size. Import each sequence in ascending filename order.

Six moves: Tenderizer, Platter Slide, Cleaver Sweep, Kitchen Rise, Smoke Screen, Order Up. Two supers: The Feast and Heavy Market. Finisher: The Masterpiece.

Quick actions use 4 cels; idle/dash/parry use 6; heavy actions use 8; supers use 11–12; finisher uses 18. Suggested speeds are starting values for engine preview.

The Heavy Market travelling cheese wheel is a separate transparent projectile in `effects/HeavyMarket`. Other props and effects are baked into their frames. Command-grab victims are not drawn into the chef sprites; attach and animate the opponent in engine. The ten named combo routes are supplied as gameplay design data. Collision boxes, hit events, opponent attachment points, and exact timing require engine implementation and playtesting.

`previews` contains contact sheets and animated GIFs only; import PNGs from action folders for game use.
