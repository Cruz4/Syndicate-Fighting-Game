# Sprite brief contract (every custom fighter)

You are generating **production 2D fighting-game animation cels**, not concept art.
Do **one clip per generation**. One body per cel. Face RIGHT.

## Cels are drawings. Ticks are gameplay. Do not mix them.

A move has three visible phases the cels must show, in order:

1. **Startup** — wind-up / gather. No contact yet.
2. **Active** — the hit pose. The attacking limb is fully extended.
3. **Recovery** — retract and return to a guarded stance.

Cel budgets (8 / 14 / 20 / 24 / 16) are how many **PNGs** to draw. The engine maps those cels onto the existing tick counts. More drawings do not make the move slower.

## Hard production rules

- Canvas: **512×512 PNG**, real transparent alpha (background pixels alpha 0)
- Feet origin: **x = 256, y = 430**. Do not recenter per pose
- Standing height: crown near **idle_top 320**
- Facing: always RIGHT
- No opponent, floor, HUD, text, watermark, checkerboard, studio oval, or drop shadow
- Every extra frame is a **new solid pose**. No morph, no ghost double, no smear as a substitute

## Sequential logic (this is why copies happen)

You are drawing **sprite N of M of THIS clip**.

- Cel 1 starts from the identity lock and takes the opening pose of this action.
- Cel 2 must progress from cel 1. Cel 3 from cel 2. And so on until M.
- If a previous cel image is attached, **edit that drawing** into the next pose. Do not start over from idle.
- Name what changed: which limb moved, how far, torso tilt, weight, feet.
- Never write the same visual_beat twice. Never redraw the last picture. Never start a different move.

Example — a 14-cel standing kick (do this quality for whatever body this fighter has):

1. Weight onto the plant. Kicking heel lifts. Not a punch.
2. Knee chambers. Hips coil away. Torso counters.
3. Chamber peaks. Shin still back. Hips start to unwind.
4. Hip snaps. Shin comes through. Almost extended.
5. Full extension. The LEG is the hit.
6. Over-extend a hair. Hip still open.
7. Kicking leg starts to drop.
8–13. Fold the knee back, unwind the torso, foot finds the floor, compress, rise.
14. Guard. Last pose of this kick, not a copy of idle.

Each of those is a different silhouette. Do the same for jabs, crosses, jumps, hits: **progress**, do not duplicate.
