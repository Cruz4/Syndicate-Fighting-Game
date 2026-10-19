# Borrowed Face — 15-Second Playable Copy

Use the activation clip to hide a swap to the current opponent's animation bank. Control remains with the Commodious Spells player. Copy the opponent's appearance, movement, normals, six regular moves, and two supers. Preserve the player's current health, meter, facing, position and controller.

Start a 900-tick countdown at the moment the copied form becomes controllable in the 60 Hz simulation. Display 15 seconds counting down on the HUD. Pause the countdown when the game is paused. At zero, restore the Commodious Spells gameplay kit and sprite bank immediately and play the reversion effect. Do not wait for another move to finish to restore the kit.

The opponent's existing sprites supply the playable copied form, so this pack does not embed a separate duplicate of every fighter. Lock copied finishers, permanent character changes, and recursive copy activation. Reuse after reverting follows the game's ordinary meter requirements; 15 seconds is the transformed duration.

The JSON contract describes the state changes to implement. This sprite ZIP does not itself install or verify gameplay logic in GDevelop or another engine.
