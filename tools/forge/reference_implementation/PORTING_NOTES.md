# Existing exporter: porting notes

`export_up_parry_pair.py` is the existing successful clip-specific airborne export script, retained unchanged for review. `up_parry_prompts.json` records its image prompts. This is a reference implementation, not a runnable turnkey character service; its generated source atlases and full historical workspace are not bundled.

Generalize the absolute workspace root, source filenames/grid sizes, connected-body count, calibration index, target pose height/center, clip metadata, prompts path, source briefs and export paths. Do not apply the 242px Inkwraith compact-air calibration to every custom fighter. Grounded clips need their own approved baseline registration.

Replace assertions that stop a local script with explicit worker error categories, bounded retries and durable checkpoints. The 10,000-pixel body threshold and largest-components assumption are source-specific and cannot safely identify arbitrary characters or large separate FX. Inspect/reject overlaps and ambiguous detached-part ownership. Keep the alpha-aware extraction, one-scale-per-source-group registration, transparent 512px canvases and separate PNG packaging.

The script's first-three-PNG signature is a file-level uniqueness gate; add pose-level and temporal review. Add the actual Sprite Studio adapter and protected combat-template checks separately. Preserve existing game behavior and never claim a generated archive has been imported until staging reports success.
