/* Sprite Studio Apply To.
 *
 * Three separate previews. A drag belongs to whichever button is lit when you drag.
 * Clicking another button, another cel, or another move does not copy that drag across.
 *
 *   This cel   — only the picture you are on. The next picture keeps its own edit.
 *   This move  — one shared edit for the open timeline. Other moves stay put.
 *   All moves  — one shared edit for every move. Only if that button was lit before the drag.
 *
 * The picture on screen stays put when you only change the button.
 * It changes when you land on a different picture or a different move, and then
 * you see THAT target's own preview.
 */
(function (root) {
  function norm(scope) {
    return scope === "cel" || scope === "character" ? scope : "move";
  }

  function clipMode(scope) {
    return norm(scope) === "cel";
  }

  function bakeApi(scope, selectedCount) {
    const s = norm(scope);
    if (s === "character") return "fighter";
    if (s === "move") return "clip";
    // This cel: playhead picture, or every timeline cel you multi-selected.
    return Number(selectedCount || 0) > 1 ? "selected" : "one";
  }

  // A picture that was edited on its own always shows that edit, even after
  // CLIP mode is turned off. Shared This-move / All-moves looks only fill
  // pictures that were never edited on their own.
  function previewForCel(scope, celPreview, sharedPreview, ident) {
    if (celPreview) return celPreview;
    if (norm(scope) === "cel") return ident;
    return sharedPreview || ident;
  }

  // This cel: the next picture starts from its own edit, never the one you just left.
  function liveAfterCelSwitch(scope, parkedCel, sharedPreview, ident) {
    return previewForCel(scope, parkedCel, norm(scope) === "cel" ? null : sharedPreview, ident);
  }

  // Leaving a move stores this-move's shared look only when that button owns the drag.
  // Cel edits stay in `cels` and must not become the move's shared look.
  function parkClipRecord(prev, scope, live, cels, ident) {
    return {
      live: norm(scope) === "move" ? live : (prev && prev.live) || ident,
      cels: cels || {},
    };
  }

  // Opening a move. Never copy the move you just left.
  function liveAfterClipSwitch(scope, parked, fighterLive, parkedCel, _currentLive, ident) {
    const s = norm(scope);
    if (s === "character") return fighterLive || ident;
    if (s === "move") return (parked && parked.live) || parkedCel || ident;
    return parkedCel || ident;
  }

  // The Apply To button only changes where the NEXT drag writes.
  function liveAfterScopeSwitch(_nextScope, _parkedCel, _clipLive, _fighterLive, ident, currentLive) {
    return currentLive || ident;
  }

  const api = {
    norm,
    clipMode,
    bakeApi,
    previewForCel,
    liveAfterCelSwitch,
    parkClipRecord,
    liveAfterClipSwitch,
    liveAfterScopeSwitch,
  };
  root.StudioApply = api;
  if (typeof module !== "undefined" && module.exports) module.exports = api;
})(typeof globalThis !== "undefined" ? globalThis : this);
