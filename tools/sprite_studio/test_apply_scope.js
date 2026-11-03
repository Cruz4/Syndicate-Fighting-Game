"use strict";

const apply = require("./web/apply_scope.js");
const ident = { id: "ident" };
const tCel = { id: "cel-A" };
const tMove = { id: "move-idle" };
const tAll = { id: "all-moves" };
const tOther = { id: "cel-B" };

let fails = 0;

function eq(name, got, want) {
  const a = JSON.stringify(got);
  const b = JSON.stringify(want);
  if (a !== b) {
    console.error(`FAIL ${name}\n  got  ${a}\n  want ${b}`);
    fails += 1;
  } else {
    console.log(`ok   ${name}`);
  }
}

eq("This cel bakes one picture", apply.bakeApi("cel", 1), "one");
eq("This cel with a multi-select bakes those pictures", apply.bakeApi("cel", 3), "selected");
eq("This move bakes the open timeline", apply.bakeApi("move", 9), "clip");
eq("All moves bakes every clip", apply.bakeApi("character", 1), "fighter");
eq("Clip mode is This cel", apply.clipMode("cel"), true);
eq("This move is not Clip mode", apply.clipMode("move"), false);
eq("All moves is not Clip mode", apply.clipMode("character"), false);

eq(
  "Clip on cel A then pick cel B starts from B, not A's look",
  apply.liveAfterCelSwitch("cel", tOther, tCel, ident),
  tOther,
);
eq(
  "Clip on cel A then pick an untouched cel starts from identity",
  apply.liveAfterCelSwitch("cel", null, tCel, ident),
  ident,
);
eq(
  "A cel's own edit stays when This move also has a shared look",
  apply.liveAfterCelSwitch("move", tOther, tMove, ident),
  tOther,
);
eq(
  "This move's shared look shows on a picture that was never edited alone",
  apply.liveAfterCelSwitch("move", null, tMove, ident),
  tMove,
);
eq(
  "This move with no shared edit keeps the picture's own edit",
  apply.liveAfterCelSwitch("move", tCel, null, ident),
  tCel,
);
eq(
  "This move with nothing stored is the plain picture",
  apply.liveAfterCelSwitch("move", null, null, ident),
  ident,
);
eq(
  "A cel edit stays visible after leaving clip mode, even under All moves",
  apply.liveAfterCelSwitch("character", tOther, tAll, ident),
  tOther,
);
eq(
  "All moves shared look shows on a picture with no own edit",
  apply.liveAfterCelSwitch("character", null, tAll, ident),
  tAll,
);

const parkedIdle = { live: tMove, cels: { a: tCel } };
eq(
  "Cel edit must not overwrite this-move live when leaving the clip",
  apply.parkClipRecord(parkedIdle, "cel", tCel, { a: tCel, b: tOther }, ident),
  { live: tMove, cels: { a: tCel, b: tOther } },
);
eq(
  "This move parks its live look on the open clip only",
  apply.parkClipRecord(parkedIdle, "move", { id: "move-new" }, { a: tCel }, ident),
  { live: { id: "move-new" }, cels: { a: tCel } },
);
eq(
  "All moves leaves per-clip live alone",
  apply.parkClipRecord(parkedIdle, "character", tAll, { a: tCel }, ident),
  { live: tMove, cels: { a: tCel } },
);

eq(
  "This move on a new clip uses that clip, not the one you left",
  apply.liveAfterClipSwitch("move", null, tAll, tCel, tMove, ident),
  tCel,
);
eq(
  "This move returning to a parked clip restores that clip",
  apply.liveAfterClipSwitch("move", parkedIdle, tAll, tCel, { id: "other-move" }, ident),
  tMove,
);
eq(
  "Clip mode on a new clip starts from that cel, not the previous cel",
  apply.liveAfterClipSwitch("cel", { live: tMove, cels: {} }, tAll, null, tCel, ident),
  ident,
);
eq(
  "Clip mode returning to a parked cel restores that cel",
  apply.liveAfterClipSwitch("cel", parkedIdle, tAll, tCel, tOther, ident),
  tCel,
);
eq(
  "All moves keeps the shared look after changing moves",
  apply.liveAfterClipSwitch("character", parkedIdle, tAll, tCel, tAll, ident),
  tAll,
);
eq(
  "All moves does not copy the move you left when you have not dragged",
  apply.liveAfterClipSwitch("character", parkedIdle, null, tCel, tMove, ident),
  ident,
);

eq(
  "This cel → This move keeps the cel where you put it",
  apply.liveAfterScopeSwitch("move", tCel, tMove, tAll, ident, tCel),
  tCel,
);
eq(
  "This move → This cel keeps the current look, does not restore a cel park",
  apply.liveAfterScopeSwitch("cel", tCel, tMove, tAll, ident, tMove),
  tMove,
);
eq(
  "This cel → All moves keeps the current look, does not restore fighter park",
  apply.liveAfterScopeSwitch("character", tCel, tMove, tAll, ident, tCel),
  tCel,
);
eq(
  "All moves → This move keeps the current look",
  apply.liveAfterScopeSwitch("move", tCel, tMove, tAll, ident, tAll),
  tAll,
);
eq(
  "Scope switch with no live falls back to identity",
  apply.liveAfterScopeSwitch("cel", tCel, tMove, tAll, ident, null),
  ident,
);

if (fails) {
  console.error(`\n${fails} apply-scope test(s) failed`);
  process.exit(1);
}
console.log("\napply-scope tests passed");
