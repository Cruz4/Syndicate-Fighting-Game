if (typeof StudioApply === "undefined") {
  (function (root) {
    function norm(scope) {
      return scope === "cel" || scope === "character" ? scope : "move";
    }
    function clipMode(scope) { return norm(scope) === "cel"; }
    function bakeApi(scope, selectedCount) {
      const s = norm(scope);
      if (s === "character") return "fighter";
      if (s === "move") return "clip";
      return Number(selectedCount || 0) > 1 ? "selected" : "one";
    }
    function previewForCel(scope, celPreview, sharedPreview, ident) {
      if (celPreview) return celPreview;
      if (norm(scope) === "cel") return ident;
      return sharedPreview || ident;
    }
    function liveAfterCelSwitch(scope, parkedCel, sharedPreview, ident) {
      return previewForCel(scope, parkedCel, norm(scope) === "cel" ? null : sharedPreview, ident);
    }
    function parkClipRecord(prev, scope, live, cels, ident) {
      return {
        live: norm(scope) === "move" ? live : (prev && prev.live) || ident,
        cels: cels || {},
      };
    }
    function liveAfterClipSwitch(scope, parked, fighterLive, parkedCel, _currentLive, ident) {
      const s = norm(scope);
      if (s === "character") return fighterLive || ident;
      if (s === "move") return (parked && parked.live) || parkedCel || ident;
      return parkedCel || ident;
    }
    function liveAfterScopeSwitch(_nextScope, _parkedCel, _clipLive, _fighterLive, ident, currentLive) {
      return currentLive || ident;
    }
    root.StudioApply = { norm, clipMode, bakeApi, previewForCel, liveAfterCelSwitch, parkClipRecord, liveAfterClipSwitch, liveAfterScopeSwitch };
  })(typeof globalThis !== "undefined" ? globalThis : this);
}

const $ = (id) => document.getElementById(id);
const SPEED_MIN = 0.25;
const SPEED_MAX = 4;

function clampSpeed(v) {
  const n = Number(v);
  if (!Number.isFinite(n) || n <= 0) return 1;
  return Math.min(SPEED_MAX, Math.max(SPEED_MIN, n));
}

function speedToSlider(speed) {
  const s = clampSpeed(speed);
  return String(Math.round(100 * Math.log(s / SPEED_MIN) / Math.log(SPEED_MAX / SPEED_MIN)));
}

function sliderToSpeed(raw) {
  const t = Math.min(100, Math.max(0, Number(raw) || 0)) / 100;
  return SPEED_MIN * Math.pow(SPEED_MAX / SPEED_MIN, t);
}

function paintSpeed(rangeId, labelId, speed) {
  const v = clampSpeed(speed);
  if ($(rangeId)) $(rangeId).value = speedToSlider(v);
  if ($(labelId)) $(labelId).textContent = `${v.toFixed(2)}×`;
  return v;
}

let clipSpeedTimer = 0;
let clipSpeedSave = null;
let sessionSpeedTimer = 0;

function clipPlaySpeed() {
  if (state.clip && state.clip.speed != null) return clampSpeed(state.clip.speed);
  return clampSpeed(state.speed ?? 1);
}

function watchMultiplier() {
  return clipPlaySpeed();
}

function paintWatch(speed) {
  const v = clampSpeed(speed);
  state.speed = paintSpeed("speed", "speed-val", v);
  paintSpeed("f-speed", "f-speed-val", v);
  return v;
}

function showClipWatch() {
  const speed = clipPlaySpeed();
  if (state.clip) state.clip.speed = speed;
  return paintWatch(speed);
}

function setClipSpeed(v, opts = {}) {
  const speed = clampSpeed(v);
  state.speed = speed;
  if (state.clip) state.clip.speed = speed;
  paintWatch(speed);
  if (opts.save) {
    scheduleClipSpeedSave();
    scheduleSessionSpeed();
  }
  return speed;
}

function scheduleClipSpeedSave() {
  clearTimeout(clipSpeedTimer);
  clipSpeedTimer = setTimeout(() => { flushClipSpeed(); }, 200);
}

function scheduleSessionSpeed() {
  clearTimeout(sessionSpeedTimer);
  sessionSpeedTimer = setTimeout(() => { persistSession().catch(() => {}); }, 250);
}

async function flushClipSpeed() {
  clearTimeout(clipSpeedTimer);
  clipSpeedTimer = 0;
  if (!state.fid || !state.clipId || !state.clip) return;
  const speed = clampSpeed(state.clip.speed || 1);
  const loaded = clampSpeed(state.clipSpeedLoaded ?? speed);
  if (Math.abs(speed - loaded) < 0.004) return;
  const fid = state.fid;
  const clip = state.clipId;
  const kind = state.kind || "clip";
  if (clipSpeedSave) await clipSpeedSave;
  clipSpeedSave = api("/api/clip-meta", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: fid, clip, kind, speed }),
  }).then(() => {
    if (state.fid === fid && state.clipId === clip) state.clipSpeedLoaded = speed;
  }).catch((err) => {
    toast(err.message || String(err));
  }).finally(() => {
    clipSpeedSave = null;
  });
  await clipSpeedSave;
}

function bindClipSpeedSlider(rangeId) {
  const el = $(rangeId);
  if (!el || el.dataset.speedBound) return;
  el.dataset.speedBound = "1";
  el.onpointerdown = () => {
    if (state.speedBefore == null) state.speedBefore = watchMultiplier();
  };
  el.onfocus = () => {
    if (state.speedBefore == null) state.speedBefore = watchMultiplier();
  };
  el.oninput = (e) => setClipSpeed(sliderToSpeed(e.target.value), { save: true });
  const commit = () => {
    const before = state.speedBefore;
    const after = watchMultiplier();
    state.speedBefore = null;
    flushClipSpeed();
    if (before == null || Math.abs(before - after) < 0.004) return;
    const apply = (v) => {
      setClipSpeed(v, { save: true });
      flushClipSpeed();
    };
    pushHistory("Clip speed", () => apply(before), () => apply(after));
  };
  el.onchange = commit;
  el.onblur = commit;
}
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
}[c]));

const state = {
  catalog: null,
  fighter: null,
  clip: null,
  fid: null,
  clipId: null,
  kind: "clip",
  playing: false,
  loop: true,
  cel: 0,
  acc: 0,
  last: 0,
  speed: 1,
  alt: 0,
  flip: false,
  ground: true,
  origin: true,
  onion: false,
  ruler: true,
  heightMark: { list: [], active: 0, drag: null },
  heightMarks: {},
  selected: new Set(),
  skip: {},
  selectAnchor: 0,
  paintSelect: false,
  replace: false,
  rev: 0,
  palettes: null,
  protectSkin: true,
  celScale: 1,
  celScaleX: 1,
  celScaleY: 1,
  celRotate: 0,
  celMove: { x: 0, y: 0 },
  celWarp: { nw: { x: 0, y: 0 }, ne: { x: 0, y: 0 }, se: { x: 0, y: 0 }, sw: { x: 0, y: 0 } },
  xform: { on: false, drag: null, canvas: false, clipOp: null, clipOnly: false, lastApplied: null, wheelBefore: null, deferredLandings: [] },
  liveOwner: null,
  clipXforms: {},
  celXforms: {},
  fighterXform: null,
  cache: new Map(),
  lastById: new Map(),
  assetRev: Date.now(),
  ghost: {
    fid: "",
    clipId: "",
    follow: true,
    fighter: null,
    clip: null,
    kind: "clip",
    cache: new Map(),
    silhouette: true,
    opacity: 0.42,
    cel: 0,
    acc: 0,
  },
  boxes: { on: true, dummy: true, drag: null, dummyDrag: null, gap: 220, hudMin: loadRangeHudMin() },
  filter: "",
  rosterSort: loadRosterSort(),
  touched: loadTouched(),
  cam: { on: false, x: 171, y: 90, s: 170, drag: null, url: "" },
  followPlayhead: true,
  autoplay: false,
  layout: { moves: 260, inspect: 340, roster: 72, timeline: 200 },
  session: { name: "Studio session", canvas: 512, fighter: "", clip: "", kind: "clip", loop: true, speed: 1, alt: 0 },
  applyScope: "move",
  views: {},
  savedPalettes: null,
  history: { past: [], future: [], locked: false },
  histories: {},
};

function updateHistoryButtons() {
  const last = state.history.past[state.history.past.length - 1];
  const next = state.history.future[state.history.future.length - 1];
  if ($("btn-undo")) {
    $("btn-undo").disabled = !state.history.past.length;
    $("btn-undo").title = last ? `Undo ${last.label}` : "Undo";
  }
  if ($("btn-redo")) {
    $("btn-redo").disabled = !state.history.future.length;
    $("btn-redo").title = next ? `Redo ${next.label}` : "Redo";
  }
}

function stashHistory(fid) {
  if (!fid) return;
  state.histories[fid] = { past: state.history.past, future: state.history.future };
}

function loadHistory(fid) {
  const next = state.histories[fid] || { past: [], future: [] };
  state.history.past = next.past;
  state.history.future = next.future;
  updateHistoryButtons();
}

function pushHistory(label, undo, redo) {
  if (state.history.locked) return;
  state.history.past.push({ label, undo, redo });
  if (state.history.past.length > 80) state.history.past.shift();
  state.history.future = [];
  updateHistoryButtons();
}

function clearHistory() {
  state.history.past = [];
  state.history.future = [];
  updateHistoryButtons();
}

async function captureCheckpoint(includeGame = false, clips = null) {
  if (!state.fid) return null;
  const body = { fighter: state.fid, game: !!includeGame };
  if (Array.isArray(clips) && clips.length) body.clips = clips;
  const res = await api("/api/checkpoint", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  return {
    id: res.id,
    fighter: state.fid,
    clipId: state.clipId,
    kind: state.kind,
    cel: state.cel,
    selected: [...state.selected],
    alt: state.alt,
    xform: snapshotXform(),
    lastApplied: state.xform.lastApplied ? {
      clipId: state.xform.lastApplied.clipId,
      xf: cloneXform(state.xform.lastApplied.xf),
      allMoves: !!state.xform.lastApplied.allMoves,
    } : null,
    palettes: copyPalettes(state.palettes),
    game: !!includeGame,
    gap: dummyGap(),
    dummy: !!state.boxes?.dummy,
    boxesOn: !!state.boxes?.on,
    flip: !!state.flip,
    skip: JSON.parse(JSON.stringify(state.skip || {})),
  };
}

async function applyCheckpoint(cp) {
  if (!cp?.id || !cp.fighter) return;
  const prev = state.history.locked;
  state.history.locked = true;
  try {
    const res = await api("/api/checkpoint/restore", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        fighter: cp.fighter,
        id: cp.id,
        clip: cp.clipId,
        kind: cp.kind || "clip",
        expect_rev: Number(state.rev || 0),
      }),
    });
    state.fid = cp.fighter;
    state.fighter = res.fighter || await api(`/api/fighter/${cp.fighter}`);
    state.palettes = cp.palettes ? copyPalettes(cp.palettes) : copyPalettes(state.fighter.palettes);
    state.savedPalettes = copyPalettes(state.palettes);
    state.alt = cp.alt ?? state.alt;
    if (state.fighter) state.fighter.palettes = state.palettes;
    // Drop cached PNGs so undo/redo always shows the restored files.
    state.cache = new Map();
    state.clipCache = {};
    clipGenEpoch += 1;
    state.xform.deferredLandings = [];
    clearCelXforms();
    state.clipXforms = {};
    state.fighterXform = null;
    state.liveOwner = null;
    if (cp.clipId) {
      state.clipId = cp.clipId;
      state.kind = cp.kind || "clip";
      state.clip = res.clip || await api(`/api/clip/${cp.fighter}/${cp.clipId}?kind=${state.kind}`);
    }
    applyXformSnap(cp.xform || { scale: 1, rotate: 0, move: { x: 0, y: 0 } });
    state.xform.lastApplied = cp.lastApplied ? {
      clipId: cp.lastApplied.clipId,
      xf: cloneXform(cp.lastApplied.xf),
      allMoves: !!cp.lastApplied.allMoves,
    } : null;
    if (cp.gap != null) setDummyGap(cp.gap);
    if (cp.dummy != null) state.boxes.dummy = !!cp.dummy;
    if (cp.boxesOn != null) state.boxes.on = !!cp.boxesOn;
    if (cp.flip != null) state.flip = !!cp.flip;
    if (cp.skip) state.skip = JSON.parse(JSON.stringify(cp.skip));
    if ($("show-dummy")) $("show-dummy").checked = !!state.boxes.dummy;
    if ($("show-boxes")) $("show-boxes").checked = !!state.boxes.on;
    if ($("flip")) $("flip").checked = !!state.flip;
    state.selected = new Set(cp.selected || []);
    if (cp.cel != null && state.clip?.frames?.length) {
      state.cel = Math.max(0, Math.min(cp.cel, state.clip.frames.length - 1));
    }
    renderRoster();
    renderMoves();
    afterClip(false, { keepRev: false });
    const cur = (state.clip?.frames || [])[state.cel];
    if (cur) {
      try { await loadFrame(cur); } catch (_) {}
    }
    draw();
  } finally {
    state.history.locked = prev;
  }
}

let historyChain = Promise.resolve();
let navChain = Promise.resolve();
let clipWorkChain = Promise.resolve();

function enqueueNav(task) {
  const next = navChain.then(task, task);
  navChain = next.catch(() => {});
  return next;
}

function enqueueClipWork(task) {
  const next = clipWorkChain.then(task, task);
  clipWorkChain = next.catch(() => {});
  return next;
}

function waitClipWorkIdle() {
  return clipWorkChain;
}

let ticksDirty = false;
let ticksSaveQueued = false;

async function drainTickSaves() {
  while (ticksDirty) {
    ticksDirty = false;
    await commitTicksNow();
  }
}

function scheduleCommitTicks() {
  ticksDirty = true;
  if (ticksSaveQueued) return;
  ticksSaveQueued = true;
  enqueueClipWork(async () => {
    try {
      await drainTickSaves();
    } finally {
      ticksSaveQueued = false;
      if (ticksDirty) scheduleCommitTicks();
    }
  });
}

function flushCommitTicks() {
  ticksDirty = true;
  return enqueueClipWork(() => drainTickSaves());
}

function clipTargetMatches(fid, clipId, kind) {
  return state.fid === fid && state.clipId === clipId && state.kind === (kind || state.kind);
}

function adoptClipResponse(res, fid, clipId, kind) {
  if (!res || !clipTargetMatches(fid, clipId, kind)) return false;
  // /api/xform returns the clip payload flat; some routes nest it under .clip.
  const clip = (res.frames ? res : (res.clip && res.clip.frames ? res.clip : null));
  if (!clip) return false;
  state.clip = clip;
  rememberClipCache(fid, clipId, kind, clip);
  return true;
}

function clipCacheKey(fid, clipId, kind) {
  return `${fid}::${clipId}::${kind || "clip"}`;
}

function rememberClipCache(fid, clipId, kind, clip) {
  if (!fid || !clipId || !clip) return;
  state.clipCache = state.clipCache || {};
  state.clipCache[clipCacheKey(fid, clipId, kind)] = clip;
}

// Bumped whenever a bake lands on a clip. A clip JSON fetched across a bake is
// stale (old PNG urls) and must never be cached or shown over the new pixels.
const clipGens = {};
let clipGenEpoch = 0;

function clipGen(key) {
  return `${clipGenEpoch}:${clipGens[key] || 0}`;
}

function bumpClipGen(key) {
  clipGens[key] = (clipGens[key] || 0) + 1;
}

async function fetchClip(fid, clipId, kind, opts = {}) {
  const key = clipCacheKey(fid, clipId, kind);
  if (!opts.force && state.clipCache?.[key]) return state.clipCache[key];
  for (let tries = 0; ; tries += 1) {
    const gen = clipGen(key);
    const clip = await api(`/api/clip/${fid}/${clipId}?kind=${kind || "clip"}`);
    if (gen === clipGen(key)) {
      rememberClipCache(fid, clipId, kind, clip);
      return clip;
    }
    if (state.clipCache?.[key]) return state.clipCache[key];
    if (tries >= 2) return clip;
  }
}

function markMoveSlot(clipId) {
  const moves = $("moves");
  if (!moves || !clipId) return;
  moves.querySelectorAll(".slot.on").forEach((el) => el.classList.remove("on"));
  const tip = moves.querySelector(`.slot[data-clip="${CSS.escape(String(clipId))}"]`);
  if (tip) tip.classList.add("on");
}

function identWarp() {
  return { nw: { x: 0, y: 0 }, ne: { x: 0, y: 0 }, se: { x: 0, y: 0 }, sw: { x: 0, y: 0 } };
}

function cloneWarp(w) {
  const s = w || identWarp();
  return {
    nw: { x: Number(s.nw?.x || 0), y: Number(s.nw?.y || 0) },
    ne: { x: Number(s.ne?.x || 0), y: Number(s.ne?.y || 0) },
    se: { x: Number(s.se?.x || 0), y: Number(s.se?.y || 0) },
    sw: { x: Number(s.sw?.x || 0), y: Number(s.sw?.y || 0) },
  };
}

function clampWarp(w) {
  const lim = 180;
  const next = cloneWarp(w);
  ["nw", "ne", "se", "sw"].forEach((k) => {
    next[k].x = Math.max(-lim, Math.min(lim, next[k].x));
    next[k].y = Math.max(-lim, Math.min(lim, next[k].y));
  });
  return next;
}

function liveWarp() {
  return clampWarp(state.celWarp || identWarp());
}

function warpActive(w) {
  const src = w || liveWarp();
  return ["nw", "ne", "se", "sw"].some((k) => Math.abs(src[k].x) >= 0.4 || Math.abs(src[k].y) >= 0.4);
}

function warpMetrics(w) {
  const src = w || liveWarp();
  return {
    skewX: ((src.nw.x + src.ne.x) - (src.sw.x + src.se.x)) / 2,
    skewY: ((src.nw.y + src.sw.y) - (src.ne.y + src.se.y)) / 2,
    grow: ((-src.nw.x - src.nw.y) + (src.ne.x - src.ne.y) + (src.se.x + src.se.y) + (-src.sw.x + src.sw.y)) / 8,
  };
}

function identXform() {
  return { scale: 1, scaleX: 1, scaleY: 1, rotate: 0, move: { x: 0, y: 0 }, warp: identWarp() };
}

function cloneXform(xf) {
  const s = xf || identXform();
  const sx = Number(s.scaleX ?? s.scale ?? 1);
  const sy = Number(s.scaleY ?? s.scale ?? 1);
  return {
    scale: Number(s.scale ?? ((sx + sy) / 2)),
    scaleX: sx,
    scaleY: sy,
    rotate: Number(s.rotate || 0),
    move: { x: Number(s.move?.x || 0), y: Number(s.move?.y || 0) },
    warp: cloneWarp(s.warp),
  };
}

function xformHas(xf, kind) {
  if (!xf) return false;
  if (kind === "scale") {
    return Math.abs(Number(xf.scaleX ?? xf.scale ?? 1) - 1) >= 0.001
      || Math.abs(Number(xf.scaleY ?? xf.scale ?? 1) - 1) >= 0.001;
  }
  if (kind === "rotate") return Math.abs(Number(xf.rotate || 0)) >= 0.05;
  if (kind === "move") return Math.abs(Number(xf.move?.x || 0)) >= 0.5 || Math.abs(Number(xf.move?.y || 0)) >= 0.5;
  if (kind === "warp") return warpActive(xf.warp);
  return !sameXform(xf, identXform());
}

function maskXform(xf, only) {
  const src = cloneXform(xf);
  if (!only) return src;
  const out = identXform();
  if (only === "scale") {
    out.scale = src.scale;
    out.scaleX = src.scaleX;
    out.scaleY = src.scaleY;
  } else if (only === "rotate") {
    out.rotate = src.rotate;
  } else if (only === "move") {
    out.move = { x: src.move.x, y: src.move.y };
  } else if (only === "warp") {
    out.warp = cloneWarp(src.warp);
  }
  return out;
}

function rememberAppliedXform(xf, opts = {}) {
  if (!xf || sameXform(xf, identXform())) return;
  state.xform.lastApplied = {
    clipId: opts.clipId || state.clipId,
    xf: cloneXform(xf),
    allMoves: !!opts.allMoves,
  };
}

function parkFighterLive() {
  const live = snapshotXform();
  state.fighterXform = sameXform(live, identXform()) ? null : cloneXform(live);
}

function parkLiveForCurrentScope() {
  // The lit button owns this drag. Do not pour it into the other two buckets.
  state.liveOwner = applyScope();
  if (state.liveOwner === "cel") parkCelXform();
  else if (state.liveOwner === "character") parkFighterLive();
  saveOpenClipRecord();
}

function saveOpenClipRecord() {
  if (!state.clipId) return;
  state.clipXforms = state.clipXforms || {};
  const prev = state.clipXforms[state.clipId];
  const cels = { ...(state.celXforms || {}) };
  if (state.liveOwner === "cel") {
    const id = currentCelId();
    if (id) {
      const snap = cloneXform(snapshotXform());
      if (sameXform(snap, identXform())) delete cels[id];
      else cels[id] = snap;
    }
  }
  const live = state.liveOwner === "move"
    ? cloneXform(snapshotXform())
    : cloneXform((prev && prev.live) || identXform());
  if (sameXform(live, identXform()) && !Object.keys(cels).length) {
    delete state.clipXforms[state.clipId];
    return;
  }
  state.clipXforms[state.clipId] = { live, cels };
}

function parkClipXform() {
  saveOpenClipRecord();
}

function adoptClipXforms(clipId) {
  const parked = (state.clipXforms || {})[clipId];
  state.celXforms = parked?.cels ? { ...parked.cels } : {};
  return parked || null;
}

function loadLiveForOpenView() {
  // Restore this move/cel's parked live preview. Baking waits for Apply.
  const parked = (state.clipXforms || {})[state.clipId];
  const parkedCel = state.celXforms?.[currentCelId()];
  const ident = identXform();
  const next = StudioApply.liveAfterClipSwitch(
    applyScope(),
    parked,
    state.fighterXform,
    parkedCel,
    null,
    ident,
  );
  if (applyScope() === "cel") state.liveOwner = parkedCel ? "cel" : null;
  else if (applyScope() === "character") state.liveOwner = state.fighterXform ? "character" : null;
  else state.liveOwner = (parked?.live && !sameXform(parked.live, ident)) ? "move" : null;
  applyXformSnap(cloneXform(next));
  if (applyScope() === "cel") armClipChrome(false);
  syncClipOpChrome();
}

function loadClipXform(clipId) {
  adoptClipXforms(clipId);
  loadLiveForOpenView();
}

// ---- Apply To: every let-go writes to the target it was made on ----------
// A let-go captures fighter / move / cel / ids / Apply To button right away.
// The write that follows reads THAT target's own pending look (never whatever
// is on screen later), so clicking on to another cel or move can never pour
// one picture's edit onto another, and landing a write never wipes the other
// pictures' pending edits.

function xformMidEdit() {
  return !!(state.xform.sliderBefore || state.xform.drag || state.xform.nudgeBefore || state.xform.wheelBefore);
}

// What is left of `cur` once `baked` is already in the pixels.
function xformRemainder(cur, baked) {
  const ident = identXform();
  if (!cur) return ident;
  if (!baked) return cloneXform(cur);
  const a = cloneXform(cur);
  const b = cloneXform(baked);
  if (sameXform(a, b)) return ident;
  const sx = a.scaleX / (b.scaleX || 1);
  const sy = a.scaleY / (b.scaleY || 1);
  const warp = identWarp();
  ["nw", "ne", "se", "sw"].forEach((k) => {
    warp[k] = { x: a.warp[k].x - b.warp[k].x, y: a.warp[k].y - b.warp[k].y };
  });
  const out = {
    scale: Math.abs(sx - sy) < 0.001 ? sx : (sx + sy) / 2,
    scaleX: sx,
    scaleY: sy,
    rotate: a.rotate - b.rotate,
    move: { x: a.move.x - b.move.x, y: a.move.y - b.move.y },
    warp,
  };
  return sameXform(out, ident) ? ident : out;
}

function captureXformTarget() {
  const scope = applyScope();
  const bake = scopeApi();
  const t = {
    fid: state.fid,
    clipId: state.clipId,
    kind: state.kind || "clip",
    scope,
    bake,
    celId: currentCelId(),
    ids: null,
    clips: null,
  };
  if (scope === "cel") t.ids = (scaleIds(bake) || []).slice();
  t.clips = scope === "character"
    ? fighterClipSlots()
    : (state.clipId ? [{ id: state.clipId, kind: state.kind || "clip" }] : []);
  return t;
}

function xformTargetOpen(t) {
  if (!t || state.fid !== t.fid) return false;
  if (t.scope === "character") return true;
  return state.clipId === t.clipId && (state.kind || "clip") === t.kind;
}

function xformTargetOnScreen(t) {
  if (!xformTargetOpen(t) || applyScope() !== t.scope) return false;
  if (t.scope === "cel") return !!t.celId && currentCelId() === t.celId;
  if (t.scope === "move") return state.liveOwner !== "cel";
  return true;
}

function readXformTargetStore(t) {
  if (!t || state.fid !== t.fid) return null;
  if (t.scope === "character") return state.fighterXform || null;
  if (t.scope === "move") return state.clipXforms?.[t.clipId]?.live || null;
  if (!t.celId) return null;
  if (xformTargetOpen(t)) return state.celXforms?.[t.celId] || null;
  return state.clipXforms?.[t.clipId]?.cels?.[t.celId] || null;
}

function writeXformTargetStore(t, xf) {
  if (!t || state.fid !== t.fid) return;
  const ident = identXform();
  const keep = xf && !sameXform(xf, ident) ? cloneXform(xf) : null;
  if (t.scope === "character") {
    state.fighterXform = keep;
    return;
  }
  state.clipXforms = state.clipXforms || {};
  const rec = state.clipXforms[t.clipId];
  if (t.scope === "move") {
    if (rec) rec.live = keep || identXform();
    else if (keep) state.clipXforms[t.clipId] = { live: keep, cels: {} };
  } else {
    const open = xformTargetOpen(t);
    const anchor = String(t.celId || "");
    const ids = [...new Set([anchor, ...(t.ids || []).map(String)].filter(Boolean))];
    ids.forEach((id) => {
      const v = id === anchor ? keep : null;
      if (open) {
        state.celXforms = state.celXforms || {};
        if (v) state.celXforms[id] = cloneXform(v);
        else delete state.celXforms[id];
      }
      if (rec) {
        rec.cels = rec.cels || {};
        if (v) rec.cels[id] = cloneXform(v);
        else delete rec.cels[id];
      }
    });
  }
  const now = state.clipXforms[t.clipId];
  if (now && sameXform(now.live || ident, ident) && !Object.keys(now.cels || {}).length) {
    delete state.clipXforms[t.clipId];
  }
}

// The look this target still needs written. Read when the write runs, so two
// quick let-gos on the same picture collapse into one write instead of doubling.
function readXformTargetLive(t, fallback) {
  if (xformTargetOnScreen(t) && !xformMidEdit()) return snapshotXform();
  const stored = readXformTargetStore(t);
  if (stored) return cloneXform(stored);
  return state.fid === t.fid ? identXform() : cloneXform(fallback || identXform());
}

function rebaseXformTargetAfterBake(t, baked) {
  const stored = readXformTargetStore(t);
  const restingHere = xformTargetOpen(t) && !state.liveOwner && stored
    && sameXform(snapshotXform(), stored)
    && (t.scope !== "cel" || currentCelId() === t.celId);
  const onScreen = xformTargetOnScreen(t) || restingHere;
  writeXformTargetStore(t, stored ? xformRemainder(stored, baked) : null);
  if (!onScreen) return;
  ["sliderBefore", "nudgeBefore", "wheelBefore"].forEach((k) => {
    if (state.xform[k]) state.xform[k] = xformRemainder(state.xform[k], baked);
  });
  applyXformSnap(xformRemainder(snapshotXform(), baked), { skipChrome: true });
}

function clipFromResponse(res) {
  if (!res) return null;
  return res.frames ? res : (res.clip && res.clip.frames ? res.clip : null);
}

function preloadClipFrames(clip, ids) {
  const frames = clip?.frames || [];
  const want = ids && ids.length ? new Set(ids.map(String)) : null;
  const pick = want
    ? frames.filter((f) => want.has(String(f.id)))
    : (frames[Math.min(state.cel, Math.max(0, frames.length - 1))] ? [frames[Math.min(state.cel, frames.length - 1)]] : []);
  if (!pick.length) return Promise.resolve();
  const jobs = pick.map((f) => loadFrame(f).catch(() => null));
  return Promise.race([Promise.all(jobs), new Promise((r) => setTimeout(r, 2000))]);
}

// Bake already on disk: refresh caches and warm the new PNGs before swapping.
async function prepareXformLanding(L) {
  const { t } = L;
  if (t.scope === "character") {
    clipGenEpoch += 1;
    state.clipCache = {};
  } else {
    const key = clipCacheKey(t.fid, t.clipId, t.kind);
    bumpClipGen(key);
    if (state.clipCache) delete state.clipCache[key];
  }
  L.clip = clipFromResponse(L.res);
  if (L.clip && t.clipId) rememberClipCache(t.fid, t.clipId, t.kind, L.clip);
  if (t.scope === "character" && state.fid === t.fid && state.clipId && state.clipId !== t.clipId) {
    const openId = state.clipId;
    const openKind = state.kind || "clip";
    try {
      const clip = await fetchClip(t.fid, openId, openKind, { force: true });
      L.openClip = { clipId: openId, kind: openKind, clip };
    } catch (err) {
      console.warn("all-moves refresh failed", err);
    }
  }
  const open = state.fid === t.fid && (
    (L.clip && state.clipId === t.clipId) || (L.openClip && state.clipId === L.openClip.clipId)
  );
  if (open) {
    const clip = state.clipId === t.clipId ? L.clip : L.openClip.clip;
    await preloadClipFrames(clip, t.scope === "cel" ? t.ids : null);
  }
}

function mergeLocalFrameMeta(next, prev) {
  if (!next?.frames || !prev?.frames) return next;
  const byId = new Map(prev.frames.map((f) => [String(f.id), f]));
  next.frames.forEach((f) => {
    const old = byId.get(String(f.id));
    if (!old) return;
    if (old.ticks != null) f.ticks = old.ticks;
    if (old.phase !== undefined) f.phase = old.phase;
    if (old.phase_lock !== undefined) f.phase_lock = old.phase_lock;
    if (old.off !== undefined) f.off = old.off;
  });
  return next;
}

function landXformBake(L) {
  const { t } = L;
  let adopt = null;
  if (state.fid === t.fid) {
    if (L.clip && state.clipId === t.clipId && (state.kind || "clip") === (t.kind || "clip")) adopt = L.clip;
    else if (L.openClip && state.clipId === L.openClip.clipId && (state.kind || "clip") === L.openClip.kind) adopt = L.openClip.clip;
  }
  if (adopt) {
    state.clip = mergeLocalFrameMeta(adopt, state.clip);
    rememberClipCache(state.fid, state.clipId, state.kind, state.clip);
    afterClip(false, { keepRev: true });
  }
  rebaseXformTargetAfterBake(t, L.baked);
  state.xform.lastApplied = null;
  syncXformSliders();
  draw();
}

function applyDeferredXformLandings() {
  const list = state.xform.deferredLandings || [];
  if (!list.length) return;
  state.xform.deferredLandings = [];
  list.forEach((L) => {
    try { landXformBake(L); } catch (err) { console.warn("deferred landing failed", err); }
  });
}

let wheelCommitTimer = 0;

function finishWheel() {
  if (wheelCommitTimer) {
    clearTimeout(wheelCommitTimer);
    wheelCommitTimer = 0;
  }
  const before = state.xform.wheelBefore;
  if (!before) return;
  state.xform.wheelBefore = null;
  if (!sameXform(before, snapshotXform())) commitLiveEdit();
}

// Write any edit still open on the picture you are leaving BEFORE the next
// picture / move / Apply To button loads.
function settleXformEdits() {
  endXformEdit();
  finishNudge();
  finishWheel();
  applyDeferredXformLandings();
}

function waitXformCommits() {
  return commitChain;
}

async function withHistory(label, fn, opts = {}) {
  if (!state.fid) return fn();
  if (state.history.locked) return fn();
  const run = async () => {
    if (state.history.locked) return fn();
    const before = await captureCheckpoint(!!opts.game, opts.clips);
    if (opts.clearXform && before) before.xform = identXform();
    state.history.locked = true;
    let landed = false;
    try {
      const out = await fn();
      landed = true;
      if (opts.lazyAfter !== false && before) {
        // Undo always runs newest-first, so the files at undo time ARE the
        // after-state of this edit. Snapshot them then instead of making every
        // let-go wait for a second full copy of the move.
        let lazyAfter = null;
        // pushHistory ignores calls while locked; this entry must land.
        state.history.locked = false;
        pushHistory(label, async () => {
          try { lazyAfter = await captureCheckpoint(!!opts.game, opts.clips); } catch (err) { lazyAfter = null; console.warn("history after-checkpoint failed", err); }
          await applyCheckpoint(before);
        }, async () => {
          if (!lazyAfter) { toast("Redo snapshot missing"); return; }
          await applyCheckpoint(lazyAfter);
        });
        state.history.locked = true;
        return out;
      }
      // After the edit is on disk, never roll it back just because the undo
      // snapshot failed — that was wiping the drag the moment you let go.
      let after = null;
      try {
        after = await captureCheckpoint(!!opts.game, opts.clips);
      } catch (err) {
        console.warn("history after-checkpoint failed", err);
      }
      // Prefer a full before/after pair. If after failed, still keep before so Undo works.
      if (before && after) {
        pushHistory(label, async () => { await applyCheckpoint(before); }, async () => { await applyCheckpoint(after); });
      } else if (before) {
        pushHistory(label, async () => { await applyCheckpoint(before); }, async () => { toast("Redo snapshot missing"); });
      }
      return out;
    } catch (err) {
      if (!landed && opts.rollback !== false && before) {
        try { await applyCheckpoint(before); } catch {}
      }
      throw err;
    } finally {
      state.history.locked = false;
      updateHistoryButtons();
    }
  };
  const next = historyChain.then(run, run);
  historyChain = next.then(() => {}, () => {});
  return next;
}

async function runHistory(which) {
  const stack = which === "undo" ? state.history.past : state.history.future;
  const other = which === "undo" ? state.history.future : state.history.past;
  const cmd = stack.pop();
  if (!cmd) return;
  state.history.locked = true;
  try {
    await (which === "undo" ? cmd.undo() : cmd.redo());
    other.push(cmd);
    toast(which === "undo" ? `Undo ${cmd.label}` : `Redo ${cmd.label}`, true);
  } catch (err) {
    toast(err.message || String(err));
    stack.push(cmd);
  } finally {
    state.history.locked = false;
    updateHistoryButtons();
  }
}

function revertUncommittedXform() {
  const drag = state.xform.drag;
  const before = state.xform.sliderBefore || (drag && drag.before) || state.xform.nudgeBefore || state.xform.wheelBefore;
  if (!before) return false;
  state.xform.sliderBefore = null;
  state.xform.nudgeBefore = null;
  state.xform.wheelBefore = null;
  if (typeof wheelCommitTimer !== "undefined" && wheelCommitTimer) { clearTimeout(wheelCommitTimer); wheelCommitTimer = 0; }
  if (drag) {
    state.xform.drag = null;
    state.xform.guides = [];
    $("stage")?.classList.remove("dragging");
  }
  applyXformSnap(before, { park: true });
  return true;
}

function requestHistory(which) {
  if (which === "undo" && revertUncommittedXform()) {
    toast("Undo transform", true);
    return Promise.resolve();
  }
  settleXformEdits();
  return commitChain.then(() => runHistory(which));
}

function liveScale() {
  return {
    x: Number(state.celScaleX ?? state.celScale ?? 1),
    y: Number(state.celScaleY ?? state.celScale ?? 1),
  };
}

function setLiveScale(x, y) {
  const sx = Math.max(0.15, Math.min(5, Number(x) || 1));
  const sy = Math.max(0.15, Math.min(5, Number(y) || 1));
  state.celScaleX = sx;
  state.celScaleY = sy;
  state.celScale = Math.abs(sx - sy) < 0.001 ? sx : (sx + sy) / 2;
}

function snapshotXform() {
  const s = liveScale();
  return {
    scale: Number(state.celScale || 1),
    scaleX: s.x,
    scaleY: s.y,
    rotate: Number(state.celRotate || 0),
    move: { x: Number(state.celMove?.x || 0), y: Number(state.celMove?.y || 0) },
    warp: cloneWarp(state.celWarp),
  };
}

function applyXformSnap(s, opts = {}) {
  const sx = Number(s.scaleX ?? s.scale ?? 1);
  const sy = Number(s.scaleY ?? s.scale ?? 1);
  setLiveScale(sx, sy);
  state.celRotate = Number(s.rotate || 0);
  state.celMove = { x: Number(s.move?.x || 0), y: Number(s.move?.y || 0) };
  state.celWarp = cloneWarp(s.warp || identWarp());
  if (opts.park) parkLiveForCurrentScope();
  if (!opts.skipChrome) {
    syncXformSliders();
    draw();
  }
}

function currentCelId() {
  return state.clip?.frames?.[state.cel]?.id || null;
}

function parkCelXform(id) {
  const key = id || currentCelId();
  if (!key) return;
  state.celXforms = state.celXforms || {};
  const snap = snapshotXform();
  if (sameXform(snap, identXform())) delete state.celXforms[key];
  else state.celXforms[key] = snap;
}

function sharedPreviewForScope() {
  const ident = identXform();
  if (applyScope() === "character") {
    return state.fighterXform && !sameXform(state.fighterXform, ident) ? state.fighterXform : null;
  }
  if (applyScope() === "move") {
    const live = state.clipXforms?.[state.clipId]?.live;
    return live && !sameXform(live, ident) ? live : null;
  }
  return null;
}

function loadCelXform(id) {
  const key = id || currentCelId();
  const celPreview = key && state.celXforms?.[key];
  const shared = sharedPreviewForScope();
  const next = StudioApply.previewForCel(applyScope(), celPreview, shared, identXform());
  if (applyScope() === "cel") state.liveOwner = celPreview ? "cel" : null;
  else if (shared && applyScope() === "character") state.liveOwner = "character";
  else if (shared && applyScope() === "move") state.liveOwner = "move";
  else state.liveOwner = celPreview ? "cel" : null;
  applyXformSnap(cloneXform(next));
}

function clearCelXforms() {
  state.celXforms = {};
}

function applyCelXform(id, snap) {
  state.celXforms = state.celXforms || {};
  const next = snap || identXform();
  if (sameXform(next, identXform())) delete state.celXforms[id];
  else state.celXforms[id] = next;
  if (currentCelId() === id) applyXformSnap(next);
  else {
    syncCelChrome();
    draw();
  }
}

function pushLiveXformHistory(label, before, after) {
  if (applyScope() === "cel") {
    const id = currentCelId();
    if (!id) return;
    pushHistory(label, () => applyCelXform(id, before), () => applyCelXform(id, after));
    return;
  }
  pushHistory(label, () => applyXformSnap(before), () => applyXformSnap(after));
}

function sameXform(a, b) {
  const aw = a?.warp || identWarp();
  const bw = b?.warp || identWarp();
  return Math.abs((a.scaleX ?? a.scale) - (b.scaleX ?? b.scale)) < 0.001
    && Math.abs((a.scaleY ?? a.scale) - (b.scaleY ?? b.scale)) < 0.001
    && Math.abs(a.rotate - b.rotate) < 0.05
    && Math.abs(a.move.x - b.move.x) < 0.5 && Math.abs(a.move.y - b.move.y) < 0.5
    && ["nw", "ne", "se", "sw"].every((k) => Math.abs(aw[k].x - bw[k].x) < 0.4 && Math.abs(aw[k].y - bw[k].y) < 0.4);
}

function warpModeOn() {
  return state.xform.clipOp === "warp";
}

function isScaleHit(hit) {
  if (warpModeOn()) return false;
  return hit === "scale" || hit === "nw" || hit === "ne" || hit === "se" || hit === "sw";
}

function isWarpHit(hit) {
  return !!hit && (hit === "nw" || hit === "ne" || hit === "se" || hit === "sw" || hit === "n" || hit === "s" || hit === "e" || hit === "w");
}

function workCanvas() {
  return 512;
}

function viewCanvas() {
  return 512;
}

const LAYOUT_DEFAULTS = { moves: 260, inspect: 340, roster: 72, timeline: 200 };
const LAYOUT_MIN = { moves: 176, inspect: 240, roster: 56, timeline: 160 };

function loadFollow() {
  try {
    const raw = localStorage.getItem("syndicate_studio_follow");
    if (raw == null) return true;
    return raw !== "0";
  } catch {
    return true;
  }
}

function saveFollow(on) {
  state.followPlayhead = !!on;
  try { localStorage.setItem("syndicate_studio_follow", on ? "1" : "0"); } catch {}
}

function loadAutoplay() {
  try {
    const raw = localStorage.getItem("syndicate_studio_autoplay");
    if (raw == null) return false;
    return raw !== "0";
  } catch {
    return false;
  }
}

function saveAutoplay(on) {
  state.autoplay = !!on;
  try { localStorage.setItem("syndicate_studio_autoplay", on ? "1" : "0"); } catch {}
}

function loadLayout() {
  try {
    const raw = JSON.parse(localStorage.getItem("syndicate_studio_layout") || "{}");
    const roster = Number(raw.roster);
    const timeline = Number(raw.timeline);
    return {
      moves: Number(raw.moves) || LAYOUT_DEFAULTS.moves,
      inspect: Number(raw.inspect) || LAYOUT_DEFAULTS.inspect,
      roster: !roster || roster === 118 ? LAYOUT_DEFAULTS.roster : roster,
      timeline: !timeline || timeline === 248 ? LAYOUT_DEFAULTS.timeline : timeline,
    };
  } catch {
    return { ...LAYOUT_DEFAULTS };
  }
}

function saveLayout(layout) {
  state.layout = { ...layout };
  try { localStorage.setItem("syndicate_studio_layout", JSON.stringify(state.layout)); } catch {}
}

function applyLayout(layout) {
  state.layout = { ...LAYOUT_DEFAULTS, ...(layout || state.layout || loadLayout()) };
  const app = $("app");
  if (!app || isPhone()) {
    applyCanvasFrame();
    return;
  }
  app.style.setProperty("--col-moves", `${state.layout.moves}px`);
  app.style.setProperty("--col-inspect", `${state.layout.inspect}px`);
  app.style.setProperty("--row-roster", `${state.layout.roster}px`);
  app.style.setProperty("--row-timeline", `${state.layout.timeline}px`);
  const roster = $("roster");
  if (roster) {
    const h = roster.clientHeight;
    const density = h < 72 ? "mini" : h < 96 ? "compact" : h < 132 ? "normal" : "roomy";
    roster.dataset.rs = density;
    app.dataset.rs = density;
    const chrome = density === "mini" ? 14 : density === "compact" ? 18 : 22;
    const maxFace = density === "mini" ? 48 : density === "compact" ? 56 : density === "roomy" ? 104 : 72;
    const face = Math.max(40, Math.min(maxFace, h - chrome));
    app.style.setProperty("--card-face", `${face}px`);
  }
  const tl = $("timeline");
  if (tl) {
    const h = tl.clientHeight;
    const density = h < 168 ? "mini" : h < 214 ? "compact" : h < 276 ? "normal" : "roomy";
    tl.dataset.tl = density;
    app.dataset.tl = density;
    const head = tl.querySelector(".tl-head")?.offsetHeight || 34;
    const frames = tl.querySelector(".frames");
    let framesPad = 18;
    if (frames) {
      const fs = getComputedStyle(frames);
      framesPad = (parseFloat(fs.paddingTop) || 0) + (parseFloat(fs.paddingBottom) || 0);
    }
    const cel = tl.querySelector(".cel");
    let celPad = density === "mini" ? 12 : 16;
    let topBlock = 26;
    let holdBlock = 34;
    if (cel) {
      const cs = getComputedStyle(cel);
      celPad = (parseFloat(cs.paddingTop) || 0) + (parseFloat(cs.paddingBottom) || 0)
        + (parseFloat(cs.borderTopWidth) || 0) + (parseFloat(cs.borderBottomWidth) || 0);
      const top = cel.querySelector(".cel-top");
      if (top) {
        const ts = getComputedStyle(top);
        topBlock = top.offsetHeight + (parseFloat(ts.marginTop) || 0) + (parseFloat(ts.marginBottom) || 0);
      }
      const hold = cel.querySelector(".hold");
      if (hold) {
        const hs = getComputedStyle(hold);
        holdBlock = Math.max(hold.offsetHeight, hold.scrollHeight) + (parseFloat(hs.marginTop) || 0) + (parseFloat(hs.marginBottom) || 0);
      }
    }
    const face = Math.max(36, Math.min(200, h - head - framesPad - celPad - topBlock - holdBlock - 4));
    const facePx = Math.floor(face);
    const minW = density === "mini" ? 152 : 168;
    app.style.setProperty("--cel-face", `${facePx}px`);
    app.style.setProperty("--cel-w", `${Math.max(minW, facePx + 48)}px`);
  }
  applyCanvasFrame();
  placeSplits();
}

function placeSplits() {
  const app = $("app");
  if (!app || isPhone()) return;
  const ar = app.getBoundingClientRect();
  const pin = (id, el, kind) => {
    const split = $(id);
    if (!split || !el) return;
    const r = el.getBoundingClientRect();
    if (kind === "moves") {
      split.style.left = `${r.right - ar.left - 5}px`;
      split.style.top = `${r.top - ar.top}px`;
      split.style.height = `${r.height}px`;
      split.style.width = "10px";
    } else if (kind === "inspect") {
      split.style.left = `${r.left - ar.left - 5}px`;
      split.style.top = `${r.top - ar.top}px`;
      split.style.height = `${r.height}px`;
      split.style.width = "10px";
    } else if (kind === "roster") {
      split.style.left = `${r.left - ar.left}px`;
      split.style.top = `${r.bottom - ar.top - 5}px`;
      split.style.width = `${r.width}px`;
      split.style.height = "10px";
    } else if (kind === "timeline") {
      split.style.left = `${r.left - ar.left}px`;
      split.style.top = `${r.top - ar.top - 5}px`;
      split.style.width = `${r.width}px`;
      split.style.height = "10px";
    }
  };
  pin("split-moves", $("moves"), "moves");
  pin("split-inspect", $("inspect"), "inspect");
  pin("split-roster", $("roster"), "roster");
  pin("split-timeline", $("timeline"), "timeline");
}

function bindSplits() {
  const app = $("app");
  if (!app) return;
  const startDrag = (e, kind) => {
    if (isPhone() || e.button !== 0) return;
    e.preventDefault();
    const before = { ...state.layout };
    const startX = e.clientX;
    const startY = e.clientY;
    const split = e.currentTarget;
    split.classList.add("dragging");
    const move = (ev) => {
      const dx = ev.clientX - startX;
      const dy = ev.clientY - startY;
      const next = { ...before };
      const room = app.clientWidth - 20;
      const tall = app.clientHeight - 20;
      if (kind === "moves") {
        next.moves = Math.max(LAYOUT_MIN.moves, Math.min(next.moves + dx, room - next.inspect - 280));
      } else if (kind === "inspect") {
        next.inspect = Math.max(LAYOUT_MIN.inspect, Math.min(next.inspect - dx, room - next.moves - 280));
      } else if (kind === "roster") {
        next.roster = Math.max(LAYOUT_MIN.roster, Math.min(next.roster + dy, tall - next.timeline - 280));
      } else if (kind === "timeline") {
        next.timeline = Math.max(LAYOUT_MIN.timeline, Math.min(next.timeline - dy, tall - next.roster - 280));
      }
      applyLayout(next);
    };
    const end = () => {
      split.classList.remove("dragging");
      window.removeEventListener("pointermove", move);
      window.removeEventListener("pointerup", end);
      saveLayout(state.layout);
    };
    window.addEventListener("pointermove", move);
    window.addEventListener("pointerup", end);
  };
  ["split-moves", "split-inspect", "split-roster", "split-timeline"].forEach((id) => {
    const el = $(id);
    if (!el) return;
    el.addEventListener("pointerdown", (e) => startDrag(e, el.dataset.split));
    el.addEventListener("dblclick", () => {
      const key = el.dataset.split;
      saveLayout({ ...state.layout, [key]: LAYOUT_DEFAULTS[key] });
      applyLayout(state.layout);
    });
  });
}

function applyCanvasFrame() {
  const canvas = $("view");
  const stage = $("stage");
  if (!canvas || !stage) return;
  if (canvas.width !== 512 || canvas.height !== 512) {
    canvas.width = 512;
    canvas.height = 512;
  }
  const pad = 4;
  const floor = isPhone() ? 120 : 200;
  const w = Math.max(0, stage.clientWidth - pad * 2);
  const h = Math.max(0, stage.clientHeight - pad * 2);
  const side = Math.max(floor, Math.floor(Math.min(w, h)));
  canvas.style.width = `${side}px`;
  canvas.style.height = `${side}px`;
}

function fitIntoCanvas(ctx, img, C = 512) {
  const w = img.naturalWidth || img.width;
  const h = img.naturalHeight || img.height;
  if (w === C && h === C) {
    ctx.drawImage(img, 0, 0);
    return;
  }
  const scale = Math.min(C / w, C / h);
  const dw = w * scale;
  const dh = h * scale;
  ctx.drawImage(img, (C - dw) / 2, C - dh, dw, dh);
}

function sessionPayload() {
  return {
    name: state.session?.name || "Studio session",
    canvas: 512,
    fighter: state.fid || "",
    clip: state.clipId || "",
    kind: state.kind || "clip",
    loop: !!state.loop,
    autoplay: !!state.autoplay,
    speed: watchMultiplier(),
    alt: Number(state.alt || 0),
    views: state.views || {},
    skip: state.skip || {},
    gap: dummyGap(),
    apply_scope: applyScope(),
    ruler: !!state.ruler,
    height_marks: state.heightMarks || {},
  };
}

function applyScope() {
  return StudioApply.norm(state.applyScope);
}

function scopeApi() {
  return StudioApply.bakeApi(applyScope(), selectedCelIds().length);
}

function scopeHelp() {
  const s = applyScope();
  if (s === "cel") return "This cel — only the picture you are on. Let go to write it. Other cels and moves stay put.";
  if (s === "character") return "All moves — every picture on every move of this fighter. Let go to write them all.";
  return "This move — every picture in the open timeline. Let go to write the whole move.";
}

function armClipChrome(drawNow = true) {
  state.xform.clipOnly = true;
  state.xform.on = true;
  state.xform.canvas = true;
  if (!state.xform.clipOp) state.xform.clipOp = "all";
  const id = currentCelId();
  if (id) state.selected = new Set([id]);
  syncClipOpChrome();
  syncApplyScopeChrome();
  if (drawNow) draw();
}

function applyScopeHtml() {
  const s = applyScope();
  return `
    <div class="apply-scope" id="apply-scope">
      <span>Apply to</span>
      <button type="button" data-apply-scope="cel" class="${s === "cel" ? "on" : ""}">This cel</button>
      <button type="button" data-apply-scope="move" class="${s === "move" ? "on" : ""}">This move</button>
      <button type="button" data-apply-scope="character" class="${s === "character" ? "on" : ""}">All moves</button>
    </div>
    <p class="help apply-scope-help">${scopeHelp()}</p>`;
}

async function setApplyScope(next, opts = {}) {
  const s = StudioApply.norm(next);
  const prev = applyScope();
  if (prev === s && !opts.force) {
    if (s === "cel") armClipChrome();
    return;
  }
  // An edit still open belongs to the button that was lit while you made it.
  settleXformEdits();
  // Switching Apply To must NOT bake. Park where the last drag belonged, keep the
  // on-screen look, and only change where the NEXT drag writes.
  parkLiveForCurrentScope();
  const ident = identXform();
  const parkedCel = state.celXforms?.[currentCelId()];
  const clipLive = state.clipXforms?.[state.clipId]?.live;
  const keep = StudioApply.liveAfterScopeSwitch(
    s, parkedCel, clipLive, state.fighterXform, ident, snapshotXform(),
  );
  state.applyScope = s;
  state.xform.clipOnly = s === "cel";
  state.liveOwner = null; // next drag claims the new button
  applyXformSnap(cloneXform(keep), { skipChrome: true });
  if (s === "cel") armClipChrome(false);
  try { localStorage.setItem("studio_apply_scope", s); } catch {}
  persistSession({ apply_scope: s }).catch(() => {});
  syncApplyScopeChrome();
  syncClipOpChrome();
  syncXformSliders();
  renderTimeline();
  draw();
}

function syncApplyScopeChrome() {
  const s = applyScope();
  document.querySelectorAll("[data-apply-scope]").forEach((btn) => {
    btn.classList.toggle("on", btn.dataset.applyScope === s);
  });
  document.querySelectorAll(".apply-scope-help").forEach((el) => { el.textContent = scopeHelp(); });
}

function loadApplyScope(raw) {
  const fromSession = String(raw || "");
  let stored = "";
  try { stored = localStorage.getItem("studio_apply_scope") || ""; } catch {}
  const s = StudioApply.norm(fromSession || stored || state.applyScope || "move");
  state.applyScope = s;
  state.xform.clipOnly = s === "cel";
}

async function persistSession(extra) {
  state.session = await api("/api/session", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ ...sessionPayload(), ...(extra || {}) }),
  });
  applyCanvasFrame();
  return state.session;
}

const TOKEN_KEY = "syndicate_studio_token";

function studioToken() {
  return localStorage.getItem(TOKEN_KEY) || "";
}

function setStudioToken(token) {
  const value = String(token || "").trim();
  if (!value) return;
  localStorage.setItem(TOKEN_KEY, value);
  document.cookie = `${TOKEN_KEY.replace("syndicate_", "")}=${value}; Path=/; SameSite=Lax`;
  document.cookie = `studio_token=${value}; Path=/; SameSite=Lax`;
}

function captureTokenFromUrl() {
  const token = new URLSearchParams(location.search).get("token");
  if (token) setStudioToken(token);
}

function withToken(url) {
  const path = String(url || "");
  const token = studioToken();
  if (!path || !token || /(?:\?|&)token=/.test(path)) return path;
  return `${path}${path.includes("?") ? "&" : "?"}token=${encodeURIComponent(token)}`;
}

function tokenHeaders(extra) {
  const headers = Object.assign({}, extra || {});
  const token = studioToken();
  if (token) {
    headers.Authorization = `Bearer ${token}`;
    headers["X-Studio-Token"] = token;
  }
  return headers;
}

async function api(path, opts) {
  const next = Object.assign({ cache: "no-store" }, opts || {});
  next.headers = tokenHeaders(next.headers);
  const res = await fetch(withToken(path), next);
  if (!res.ok) {
    let msg = res.statusText;
    let need = false;
    try {
      const body = await res.json();
      msg = body.error || msg;
      need = !!body.need_token;
    } catch {}
    const err = new Error(msg);
    err.needToken = need || res.status === 401;
    throw err;
  }
  const data = await res.json();
  if (data && typeof data.rev === "number") state.rev = data.rev;
  if (data && data.fighter && typeof data.fighter.rev === "number") state.rev = data.fighter.rev;
  return data;
}

function isPhone() {
  return window.matchMedia("(max-width: 900px)").matches;
}

function setPhoneTab(tab) {
  const id = tab || "stage";
  const prevTab = document.body.dataset.tab;
  document.body.dataset.tab = id;
  document.querySelectorAll("#phone-tabs [data-tab]").forEach((btn) => {
    btn.classList.toggle("on", btn.dataset.tab === id);
  });
  closeMore();
  requestAnimationFrame(() => {
    applyCanvasFrame();
    const frames = document.querySelector(".frames");
    // Resize (e.g. phone keyboard) re-calls this with the same tab; don't reset the strip then.
    if (id === "timeline" && frames && prevTab !== "timeline") revealPlayhead(true);
  });
}

function closeMore() {
  $("more-sheet")?.classList.remove("open");
  const back = $("more-backdrop");
  if (back) {
    back.hidden = true;
    back.classList.remove("show");
  }
  if ($("btn-more")) $("btn-more").setAttribute("aria-expanded", "false");
  closeViewPanel();
}

function closeViewPanel() {
  $("view-panel")?.classList.remove("open");
  if ($("btn-view")) $("btn-view").setAttribute("aria-expanded", "false");
}

function toggleViewPanel() {
  const panel = $("view-panel");
  if (!panel) return;
  const open = !panel.classList.contains("open");
  panel.classList.toggle("open", open);
  if ($("btn-view")) $("btn-view").setAttribute("aria-expanded", open ? "true" : "false");
  if (open) closeMore();
}

function toggleMore() {
  const sheet = $("more-sheet");
  if (!sheet) return;
  const open = !sheet.classList.contains("open");
  sheet.classList.toggle("open", open);
  const back = $("more-backdrop");
  if (back) {
    back.hidden = !open;
    back.classList.toggle("show", open);
  }
  if ($("btn-more")) $("btn-more").setAttribute("aria-expanded", open ? "true" : "false");
}


// PUSH-PROGRESS (push_progress_20261029): visible status / % / ETA while Push all runs.
const pushProgress = { timer: null };
function fmtSecs(s) {
  s = Math.max(0, Math.round(Number(s) || 0));
  const m = Math.floor(s / 60), r = s % 60;
  return m ? `${m}m ${String(r).padStart(2, "0")}s` : `${r}s`;
}
function showPushProgress(p, text, ok) {
  let box = document.getElementById("push-progress");
  if (!box) {
    box = document.createElement("div");
    box.id = "push-progress";
    box.style.cssText = "position:fixed;left:50%;bottom:18px;transform:translateX(-50%);z-index:9999;min-width:360px;max-width:90vw;padding:10px 14px;border-radius:8px;background:rgba(15,15,20,.94);border:1px solid #c9a227;color:#eee;font:13px/1.35 system-ui,sans-serif;box-shadow:0 6px 24px rgba(0,0,0,.5)";
    box.innerHTML = '<div id="push-progress-text"></div><div style="margin-top:6px;height:8px;background:#333;border-radius:4px;overflow:hidden"><div id="push-progress-bar" style="height:100%;width:0;background:#c9a227;transition:width .4s"></div></div>';
    document.body.appendChild(box);
  }
  const pct = Math.max(0, Math.min(100, Number(p.percent) || 0));
  let line = text;
  if (!line) {
    const who = p.fighter ? ` \u00b7 ${p.fighter}${p.clip ? " / " + p.clip : ""}` : "";
    const fi = p.total_fighters ? ` \u00b7 fighter ${Math.min((p.fighter_index || p.done_fighters || 0), p.total_fighters)}/${p.total_fighters}` : "";
    const ci = p.total_clips ? ` \u00b7 clip ${p.done_clips || 0}/${p.total_clips}` : "";
    const eta = p.eta != null ? ` \u00b7 ~${fmtSecs(p.eta)} left` : (p.running ? " \u00b7 estimating time\u2026" : "");
    const err = p.errors ? ` \u00b7 ${p.errors} skipped` : "";
    line = `Pushing to game: ${pct.toFixed(0)}%${fi}${ci}${who}${eta}${err} \u00b7 ${fmtSecs(p.elapsed)} elapsed`;
  }
  document.getElementById("push-progress-text").textContent = line;
  const bar = document.getElementById("push-progress-bar");
  bar.style.width = `${p.running ? pct : (ok === false ? pct : 100)}%`;
  bar.style.background = ok === false ? "#c0392b" : (p.running ? "#c9a227" : "#2ecc71");
  box.style.display = "block";
  clearTimeout(box._hide);
  if (!p.running) box._hide = setTimeout(() => { box.style.display = "none"; }, ok === false ? 20000 : 8000);
}
function startPushProgressPoll() {
  if (pushProgress.timer) return;
  const btn = $("btn-push-all");
  const poll = async () => {
    try {
      const p = await api("/api/push-progress");
      if (p && p.running) {
        if (btn) btn.disabled = true;
        showPushProgress(p);
      } else if (p && p.started && pushProgress.sawRunning && !pushProgress.ownRequest) {
        stopPushProgressPoll();
        if (btn) btn.disabled = false;
        showPushProgress(p, `Push all finished (${p.done_fighters || 0}/${p.total_fighters || 0} fighters, ${p.done_clips || 0} clips).`, !p.errors);
        return;
      }
      if (p && p.running) pushProgress.sawRunning = true;
    } catch {}
  };
  pushProgress.sawRunning = false;
  pushProgress.timer = setInterval(poll, 1000);
  poll();
}
function stopPushProgressPoll() {
  if (pushProgress.timer) clearInterval(pushProgress.timer);
  pushProgress.timer = null;
  pushProgress.sawRunning = false;
}
async function resumePushProgressIfRunning() {
  try {
    const p = await api("/api/push-progress");
    if (p && p.running) { pushProgress.ownRequest = false; startPushProgressPoll(); }
  } catch {}
}

function toast(msg, ok) {
  const el = $("warn");
  el.textContent = msg || "";
  el.style.color = ok ? "var(--ok)" : "var(--warn)";
}

function clipNeedsPush() {
  return !!(state.clip && (state.clip.dirty || state.clip.draft || ticksDirty));
}

function fighterNeedsPush() {
  if (clipNeedsPush() || palettesDirty()) return true;
  if (Number(state.fighter?.progress?.dirty || 0) > 0) return true;
  return (state.fighter?.groups || []).some((g) => (g.slots || []).some((s) => s.draft && s.dirty !== false));
}

// PUSH-EXCLUDE (push_exclude_20261029): fighters skipped by bulk Push all only.
// Stored server-side in tools/sprite_studio/workspace/push_exclude.json.
function pushExcludedList() {
  if (Array.isArray(state.catalog?.push_excluded)) state.pushExcluded = state.catalog.push_excluded.slice();
  return state.pushExcluded || [];
}

function pushExcluded(fid) {
  return pushExcludedList().includes(fid);
}

function pushAllCounts() {
  const all = (state.catalog?.fighters || []).map((f) => f.id);
  const skip = all.filter((id) => pushExcluded(id)).length;
  return { total: all.length, skip, push: all.length - skip };
}

async function savePushExclude(body) {
  const res = await api("/api/push-exclude", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  state.pushExcluded = (res.excluded || []).slice();
  if (state.catalog) state.catalog.push_excluded = state.pushExcluded.slice();
  renderRoster();
  return state.pushExcluded;
}

async function togglePushExclude(fid) {
  const row = (state.catalog?.fighters || []).find((f) => f.id === fid);
  const name = row?.name || fid;
  const off = !pushExcluded(fid);
  try {
    await savePushExclude({ fighter: fid, on: off });
    toast(off
      ? `${name} is skipped by Push all. Push to game still works when it is open.`
      : `${name} is back in Push all.`, true);
  } catch (err) {
    toast(err.message || String(err));
  }
}

function openPushList() {
  const d = $("modal");
  if (!d) return;
  const rows = (state.catalog?.fighters || []).slice()
    .sort((a, b) => String(a.name || a.id).localeCompare(String(b.name || b.id)));
  const shown = new Set(rows.map((f) => f.id));
  const hiddenOff = pushExcludedList().filter((id) => !shown.has(id));
  d.innerHTML = `<h3>Push all list</h3>
    <p class="push-list-note">Unchecked fighters are <b>skipped by Push all</b>. Opening one and using Push to game or Push clip still works.</p>
    <div class="push-list-tools"><button type="button" class="ghost" data-pl="all">Include all</button><button type="button" class="ghost" data-pl="none">Skip all</button></div>
    <div class="push-list">` + rows.map((f) => {
      const off = pushExcluded(f.id);
      return `<label class="push-list-row ${off ? "off" : ""}"><input type="checkbox" data-plid="${esc(f.id)}" ${off ? "" : "checked"}><span>${esc(f.name || f.id)}</span><small>${esc(f.id)}</small></label>`;
    }).join("") + `</div>
    <menu><button class="ghost" value="cancel">Cancel</button><button class="gold solid" value="ok">Save</button></menu>`;
  d.showModal();
  d.onclose = () => {};
  d.querySelectorAll("[data-plid]").forEach((c) => {
    c.onchange = () => c.closest("label").classList.toggle("off", !c.checked);
  });
  d.querySelectorAll("[data-pl]").forEach((b) => {
    b.onclick = (e) => {
      e.preventDefault();
      const on = b.dataset.pl === "all";
      d.querySelectorAll("[data-plid]").forEach((c) => {
        c.checked = on;
        c.closest("label").classList.toggle("off", !on);
      });
    };
  });
  d.querySelector("[value=cancel]").onclick = (e) => { e.preventDefault(); d.close(); };
  d.querySelector("[value=ok]").onclick = async (e) => {
    e.preventDefault();
    const off = [...d.querySelectorAll("[data-plid]")].filter((c) => !c.checked).map((c) => c.dataset.plid);
    try {
      await savePushExclude({ excluded: [...hiddenOff, ...off] });
      const c = pushAllCounts();
      toast(`Push all will push ${c.push} of ${c.total} fighters (${c.skip} excluded).`, true);
      d.close();
    } catch (err) {
      toast(err.message || String(err));
    }
  };
}

function rosterNeedsPush() {
  if (fighterNeedsPush()) return true;
  return (state.catalog?.fighters || []).some((f) => !pushExcluded(f.id) && Number(f.progress?.dirty || 0) > 0);
}

function paintPushButtons() {
  const clipOn = clipNeedsPush();
  const fighterOn = fighterNeedsPush();
  const rosterOn = rosterNeedsPush();
  const mark = (id, on, titleOn, titleOff) => {
    const el = $(id);
    if (!el) return;
    el.classList.toggle("need-push", !!on);
    el.setAttribute("title", on ? titleOn : titleOff);
  };
  mark(
    "btn-push-clip",
    clipOn,
    "This clip is not what Versus is playing. Push clip writes it into the game.",
    "Write this clip into the game",
  );
  mark(
    "btn-push-fighter",
    fighterOn,
    "This fighter has changes Versus is not using. Push to game syncs them.",
    "Write this fighter into the game",
  );
  // PUSH-EXCLUDE: show how many fighters Push all will skip.
  const pc = pushAllCounts();
  const skipNote = pc.skip ? ` Skips ${pc.skip} excluded fighter(s) — see Push all list.` : "";
  mark(
    "btn-push-all",
    rosterOn,
    "Drafts on the roster are not in Versus. Push all syncs them." + skipNote,
    "Write every fighter draft into the game" + skipNote,
  );
  if ($("btn-push-all")) $("btn-push-all").textContent = pc.skip ? `Push all ${pc.push}/${pc.total}` : "Push all";
  if ($("btn-more")) $("btn-more").classList.toggle("need-push", clipOn || fighterOn || rosterOn);
}

function defaultPalettes() {
  return [
    ["CLASSIC", 0, 1, 1, 0, 0],
    ["VERDANT", 0.3, 1, 1, 0.3, 0.25],
    ["EMBER", -0.22, 1.1, 1, 0, 0.3],
    ["ARCTIC", 0.55, 1, 1, 0.58, 0.3],
  ];
}

function copyPalettes(src) {
  const base = defaultPalettes();
  return base.map((row, i) => {
    const p = (src && src[i]) || row;
    return [String(p[0] || row[0]), Number(p[1] || 0), Number(p[2] ?? 1), Number(p[3] ?? 1), Number(p[4] || 0), Number(p[5] || 0)];
  });
}

function ensurePalettes() {
  if (!state.palettes || state.palettes.length < 4) {
    state.palettes = copyPalettes(state.fighter?.palettes);
  }
  return state.palettes;
}

function currentSlot() {
  const pals = ensurePalettes();
  return pals[Math.max(0, Math.min(3, state.alt))] || pals[0];
}

function paletteCombos() {
  return Array.isArray(state.fighter?.palette_combos) ? state.fighter.palette_combos : [];
}

function comboToSlot(c, name) {
  return [
    String(name || c.name || "Look"),
    Number(c.hue_shift || 0),
    Number(c.sat_mul ?? 1),
    Number(c.val_mul ?? 1),
    Number(c.neutral_hue || 0),
    Number(c.neutral_amt || 0),
  ];
}

function currentComboPayload(name) {
  const p = currentSlot();
  return {
    name: String(name || p[0] || "Look").slice(0, 24),
    hue_shift: Number(p[1] || 0),
    sat_mul: Number(p[2] ?? 1),
    val_mul: Number(p[3] ?? 1),
    neutral_hue: Number(p[4] || 0),
    neutral_amt: Number(p[5] || 0),
    protect_skin: state.protectSkin !== false,
  };
}

function paletteCombosHtml() {
  const rows = paletteCombos();
  if (!rows.length) return `<p class="help">No saved looks yet.</p>`;
  return rows.map((c) => `<div class="pal-combo" data-combo="${esc(c.id)}">
    <i style="background:${slotSwatch(comboToSlot(c))}"></i>
    <b>${esc(c.name)}</b>
    <button type="button" class="ghost" data-combo-apply="${esc(c.id)}">Apply</button>
    <button type="button" class="ghost danger" data-combo-del="${esc(c.id)}">×</button>
  </div>`).join("");
}

function slotSwatch(p) {
  const useNeutral = Number(p[5] || 0) > 0.08;
  const h = ((useNeutral ? Number(p[4]) : Number(p[1]) + 0.12) % 1 + 1) % 1;
  const sat = Math.min(90, 38 + Number(p[2] || 1) * 32);
  const lite = Math.min(62, 32 + Number(p[3] || 1) * 22);
  return `hsl(${Math.round(h * 360)} ${sat}% ${lite}%)`;
}

function hueSettings() {
  const p = currentSlot();
  return {
    hue_shift: Number(p[1] || 0),
    sat_mul: Number(p[2] || 1),
    val_mul: Number(p[3] || 1),
    neutral_hue: Number(p[4] || 0),
    neutral_amt: Number(p[5] || 0),
    protect_skin: state.protectSkin !== false,
  };
}

function setSlotValue(index, key, value) {
  const keys = ["name", "hue_shift", "sat_mul", "val_mul", "neutral_hue", "neutral_amt"];
  const i = keys.indexOf(key);
  if (i < 0) return;
  ensurePalettes()[index][i] = i === 0 ? value : Number(value);
}

function rgb2hsv(r, g, b) {
  const mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn;
  let h = 0;
  if (d > 1e-8) {
    if (mx === r) h = ((g - b) / d) % 6;
    else if (mx === g) h = (b - r) / d + 2;
    else h = (r - g) / d + 4;
    h /= 6;
    if (h < 0) h += 1;
  }
  return [h, mx > 1e-8 ? d / mx : 0, mx];
}
function hsv2rgb(h, s, v) {
  const i = Math.floor(h * 6);
  const f = h * 6 - i;
  const p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s);
  const a = [[v, t, p], [q, v, p], [p, v, t], [p, q, v], [t, p, v], [v, p, q]][i % 6];
  return a;
}
function smooth(e0, e1, x) {
  const t = Math.min(1, Math.max(0, (x - e0) / (e1 - e0)));
  return t * t * (3 - 2 * t);
}

function hueIsIdentity(s) {
  return Math.abs(s.hue_shift) < 0.0001 && Math.abs(s.sat_mul - 1) < 0.001 && Math.abs(s.val_mul - 1) < 0.001 && Math.abs(s.neutral_amt) < 0.001;
}

const hueGL = { ready: false, failed: false, canvas: null, gl: null, prog: null, tex: null, src: null, loc: {} };

function compileHueGL() {
  if (hueGL.ready || hueGL.failed) return hueGL.ready;
  const canvas = document.createElement("canvas");
  canvas.width = 512;
  canvas.height = 512;
  const gl = canvas.getContext("webgl", { premultipliedAlpha: false, alpha: true, preserveDrawingBuffer: true });
  if (!gl) { hueGL.failed = true; return false; }
  const vs = gl.createShader(gl.VERTEX_SHADER);
  gl.shaderSource(vs, "attribute vec2 a; varying vec2 v; void main(){ v=a*0.5+0.5; gl_Position=vec4(a,0.0,1.0); }");
  gl.compileShader(vs);
  if (!gl.getShaderParameter(vs, gl.COMPILE_STATUS)) { hueGL.failed = true; return false; }
  const fs = gl.createShader(gl.FRAGMENT_SHADER);
  gl.shaderSource(fs, `
    precision mediump float;
    varying vec2 v;
    uniform sampler2D u_tex;
    uniform float u_hue, u_sat, u_val, u_nh, u_na, u_skin;
    vec3 rgb2hsv(vec3 c){
      float mx=max(c.r,max(c.g,c.b)), mn=min(c.r,min(c.g,c.b)), d=mx-mn;
      float h=0.0;
      if(d>1e-8){
        if(mx==c.r) h=mod((c.g-c.b)/d,6.0);
        else if(mx==c.g) h=(c.b-c.r)/d+2.0;
        else h=(c.r-c.g)/d+4.0;
        h=h/6.0; if(h<0.0) h+=1.0;
      }
      return vec3(h, mx>1e-8 ? d/mx : 0.0, mx);
    }
    vec3 hsv2rgb(vec3 c){
      float i=floor(c.x*6.0), f=c.x*6.0-i;
      float p=c.z*(1.0-c.y), q=c.z*(1.0-f*c.y), t=c.z*(1.0-(1.0-f)*c.y);
      float n=mod(i,6.0);
      if(n<0.5) return vec3(c.z,t,p);
      if(n<1.5) return vec3(q,c.z,p);
      if(n<2.5) return vec3(p,c.z,t);
      if(n<3.5) return vec3(p,q,c.z);
      if(n<4.5) return vec3(t,p,c.z);
      return vec3(c.z,p,q);
    }
    float sm(float e0, float e1, float x){
      float t=clamp((x-e0)/max(e1-e0,1e-8),0.0,1.0);
      return t*t*(3.0-2.0*t);
    }
    void main(){
      vec4 tex=texture2D(u_tex,v);
      if(tex.a<0.08){ gl_FragColor=vec4(0.0); return; }
      vec3 lin=pow(tex.rgb, vec3(1.0/2.2));
      vec3 hsv=rgb2hsv(lin);
      vec3 shifted=hsv2rgb(vec3(mod(hsv.x+u_hue+1.0,1.0), min(1.0,hsv.y*u_sat), min(1.0,hsv.z*u_val)));
      float keep=0.0;
      if(u_skin>0.5 && abs(u_hue)>0.001){
        keep=sm(0.012,0.04,hsv.x)*(1.0-sm(0.11,0.16,hsv.x))*(1.0-sm(0.80,0.93,hsv.y));
      }
      vec3 outc=mix(shifted, lin, keep);
      if(abs(u_na)>0.001){
        float nm=(1.0-sm(0.10,0.32,hsv.y))*sm(0.04,0.20,hsv.z);
        float ns=u_na*(0.55+0.45*(1.0-hsv.z));
        vec3 neu=hsv2rgb(vec3(mod(u_nh+1.0,1.0), ns, min(1.0,hsv.z*u_val)));
        outc=mix(outc, neu, nm);
      }
      gl_FragColor=vec4(pow(clamp(outc,0.0,1.0), vec3(2.2)), tex.a);
    }
  `);
  gl.compileShader(fs);
  if (!gl.getShaderParameter(fs, gl.COMPILE_STATUS)) { hueGL.failed = true; return false; }
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) { hueGL.failed = true; return false; }
  const buf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, buf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  const locA = gl.getAttribLocation(prog, "a");
  gl.enableVertexAttribArray(locA);
  gl.vertexAttribPointer(locA, 2, gl.FLOAT, false, 0, 0);
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  hueGL.canvas = canvas;
  hueGL.gl = gl;
  hueGL.prog = prog;
  hueGL.tex = tex;
  hueGL.loc = {
    hue: gl.getUniformLocation(prog, "u_hue"),
    sat: gl.getUniformLocation(prog, "u_sat"),
    val: gl.getUniformLocation(prog, "u_val"),
    nh: gl.getUniformLocation(prog, "u_nh"),
    na: gl.getUniformLocation(prog, "u_na"),
    skin: gl.getUniformLocation(prog, "u_skin"),
  };
  hueGL.ready = true;
  return true;
}

function applyHueGL(src, s) {
  if (!compileHueGL()) return null;
  const gl = hueGL.gl;
  gl.viewport(0, 0, 512, 512);
  gl.useProgram(hueGL.prog);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 1);
  gl.bindTexture(gl.TEXTURE_2D, hueGL.tex);
  if (hueGL.src !== src) {
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, src);
    hueGL.src = src;
  }
  gl.uniform1f(hueGL.loc.hue, s.hue_shift);
  gl.uniform1f(hueGL.loc.sat, s.sat_mul);
  gl.uniform1f(hueGL.loc.val, s.val_mul);
  gl.uniform1f(hueGL.loc.nh, s.neutral_hue);
  gl.uniform1f(hueGL.loc.na, s.neutral_amt);
  gl.uniform1f(hueGL.loc.skin, s.protect_skin ? 1 : 0);
  gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
  return hueGL.canvas;
}

function gradeFrame(src) {
  if (!src) return src;
  const s = hueSettings();
  if (hueIsIdentity(s)) return src;
  return applyHueGL(src, s) || src;
}

function contentBoxOf(ctx, C) {
  const data = ctx.getImageData(0, 0, C, C).data;
  let x0 = C, y0 = C, x1 = -1, y1 = -1;
  for (let i = 3, x = 0, y = 0; i < data.length; i += 4) {
    if (data[i] > 8) {
      if (x < x0) x0 = x;
      if (y < y0) y0 = y;
      if (x > x1) x1 = x;
      if (y > y1) y1 = y;
    }
    x += 1;
    if (x === C) { x = 0; y += 1; }
  }
  if (x1 < 0) return { x: 0, y: 0, w: 0, h: 0 };
  return { x: x0, y: y0, w: x1 - x0 + 1, h: y1 - y0 + 1 };
}

function processImage(img) {
  const C = workCanvas();
  const c = document.createElement("canvas");
  c.width = C;
  c.height = C;
  const ctx = c.getContext("2d", { willReadFrequently: true });
  fitIntoCanvas(ctx, img, C);
  c._srcW = img.naturalWidth || img.width || C;
  c._srcH = img.naturalHeight || img.height || C;
  c._box = contentBoxOf(ctx, C);
  return c;
}

function selectedFrames() {
  const frames = state.clip?.frames || [];
  const picked = state.selected.size
    ? frames.filter((f) => state.selected.has(f.id))
    : [];
  if (picked.length) return picked;
  const cur = frames[state.cel];
  return cur ? [cur] : [];
}

function framePixelSize(fr) {
  const img = cachedFrame(state.cache, fr);
  if (!img) return null;
  const box = img._box || { w: img.width || 0, h: img.height || 0 };
  const s = liveScale();
  return {
    h: Math.round((box.h || 0) * s.y),
    w: Math.round((box.w || 0) * s.x),
    fileH: img._srcH || img.height || 0,
    fileW: img._srcW || img.width || 0,
  };
}

function celSizeInner() {
  const frames = selectedFrames();
  if (!frames.length) {
    return `<div class="cel-size-row"><span>Selected</span><b>— × —</b></div>`;
  }
  const rows = frames.map((fr) => {
    const sz = framePixelSize(fr);
    const n = (fr.index ?? 0) + 1;
    const label = frames.length > 1 ? `Cel ${n}` : "Selected";
    if (!sz) {
      loadFrame(fr);
      return `<div class="cel-size-row"><span>${esc(label)}</span><b>…</b></div>`;
    }
    return `<div class="cel-size-row"><span>${esc(label)}</span><b>${sz.h} × ${sz.w}</b></div>`;
  });
  if (frames.length > 6) {
    const ready = frames.map(framePixelSize).filter(Boolean);
    const uniq = [...new Set(ready.map((s) => `${s.h} × ${s.w}`))];
    return `<div class="cel-size-row"><span>${frames.length} selected</span><b>${esc(uniq.join(" · ") || "…")}</b></div>`;
  }
  return rows.join("");
}

function refreshCelSize() {
  const el = $("cel-size");
  if (el) el.innerHTML = celSizeInner();
  const read = $("height-readout");
  if (read) read.textContent = heightReadout();
}

function sizeLockOf() {
  return state.fighter?.size_lock || { on: false, h: 0, w: 0 };
}

function sourceCel() {
  const frames = state.clip?.frames || [];
  return selectedFrames()[0] || frames[state.cel] || null;
}

function currentTargetSize() {
  const fr = sourceCel();
  const sz = framePixelSize(fr);
  const typedH = Number($("lock-h")?.value || 0);
  const typedW = Number($("lock-w")?.value || 0);
  return {
    id: fr?.id || "",
    index: fr?.index ?? state.cel,
    h: Math.round(sz?.h || typedH || sizeLockOf().h || 0),
    w: Math.round(sz?.w || typedW || sizeLockOf().w || 0),
  };
}

function originXY() {
  return state.clip?.origin || [256, 430];
}

function rulerOn() {
  return !!state.ruler && !state.cam.on;
}

function liveHeadAbove(fr = null) {
  const frames = state.clip?.frames || [];
  const frame = fr || frames[state.cel];
  const img = frame ? cachedFrame(state.cache, frame) : null;
  if (!img) return null;
  const box = img._box || alphaBBox(img);
  if (!box || !box.h) return null;
  const origin = originXY();
  const live = !fr || frame === frames[state.cel];
  const sy = live ? liveScale().y : 1;
  const my = live ? Number(state.celMove?.y || 0) : 0;
  const top = origin[1] + (Number(box.y) - origin[1]) * sy + my;
  return origin[1] - top;
}

function clipHeadAboveAvg() {
  const vals = (state.clip?.frames || []).map((fr) => liveHeadAbove(fr)).filter((n) => Number.isFinite(n) && n > 8);
  if (vals.length) return vals.reduce((a, b) => a + b, 0) / vals.length;
  return liveHeadAbove();
}

function normalizeMarkList(val) {
  const raw = Array.isArray(val) ? val : (val == null || val === "" ? [] : [val]);
  const out = [];
  for (const item of raw) {
    const n = Math.round(Number(item));
    if (!Number.isFinite(n) || n < 8 || n > 500) continue;
    if (!out.some((v) => Math.abs(v - n) <= 1)) out.push(n);
  }
  return out.sort((a, b) => b - a);
}

function markList() {
  return Array.isArray(state.heightMark?.list) ? state.heightMark.list : [];
}

function heightMarkAbove() {
  const list = markList();
  const i = Math.max(0, Number(state.heightMark?.active) || 0);
  const n = list[i] ?? list[0];
  return Number.isFinite(n) && n > 4 ? n : null;
}

function heightMarkY() {
  const above = heightMarkAbove();
  return above == null ? null : originXY()[1] - above;
}

function targetHeadAbove() {
  return heightMarkAbove() ?? clipHeadAboveAvg();
}

function heightReadout() {
  const head = liveHeadAbove();
  const list = markList();
  const avg = clipHeadAboveAvg();
  const bits = [];
  if (Number.isFinite(head)) bits.push(`This head ${Math.round(head)}px`);
  if (Number.isFinite(avg) && Math.abs((avg || 0) - (head || 0)) > 2) bits.push(`move avg ${Math.round(avg)}px`);
  bits.push(list.length ? `${list.length} mark${list.length === 1 ? "" : "s"}` : "no marks");
  return bits.join(" · ");
}

function storeHeightMarks(persist = true, refreshUi = true) {
  const list = markList();
  if (state.fid) {
    state.heightMarks = state.heightMarks || {};
    state.heightMarks[state.fid] = list;
    try { localStorage.setItem(`studio_height_mark_${state.fid}`, JSON.stringify(list)); } catch {}
  }
  const el = $("height-readout");
  if (el) el.textContent = heightReadout();
  if (refreshUi) refreshHeightMarkUi();
  if (persist) persistSession({ height_marks: state.heightMarks, ruler: !!state.ruler }).catch(() => {});
  draw();
}

function setHeightMark(above, persist = true) {
  addHeightMark(above, persist);
}

function addHeightMark(above, persist = true) {
  const n = Math.round(Number(above));
  if (!Number.isFinite(n) || n < 8 || n > 500) return -1;
  state.heightMark = state.heightMark || { list: [], active: 0, drag: null };
  const list = markList().slice();
  const near = list.findIndex((v) => Math.abs(v - n) <= 3);
  if (near >= 0) {
    state.heightMark.active = near;
    storeHeightMarks(persist);
    return near;
  }
  list.push(n);
  state.heightMark.list = list;
  state.heightMark.active = list.length - 1;
  storeHeightMarks(persist);
  return state.heightMark.active;
}

function moveHeightMark(index, above, persist = false) {
  const n = Math.round(Number(above));
  if (!Number.isFinite(n) || n < 8 || n > 500) return;
  const list = markList().slice();
  if (index < 0 || index >= list.length) {
    addHeightMark(n, persist);
    return;
  }
  list[index] = n;
  state.heightMark.list = list;
  state.heightMark.active = index;
  storeHeightMarks(persist, persist);
}

function removeHeightMark(index, persist = true) {
  const list = markList().slice();
  if (index < 0 || index >= list.length) return;
  const gone = list.splice(index, 1)[0];
  state.heightMark.list = list;
  state.heightMark.active = Math.min(Number(state.heightMark.active) || 0, Math.max(0, list.length - 1));
  storeHeightMarks(persist);
  toast(list.length ? `Removed the ${Math.round(gone)}px mark.` : "Marks cleared.", true);
}

function clearHeightMarks(persist = true) {
  if (!markList().length) return;
  state.heightMark.list = [];
  state.heightMark.active = 0;
  storeHeightMarks(persist);
  toast("Marks cleared.", true);
}

function persistHeightMarkAfterDrag(beforeList) {
  state.heightMark.list = normalizeMarkList(markList());
  const i = markList().indexOf(Number(state.heightMark?.activeValue));
  if (i >= 0) state.heightMark.active = i;
  storeHeightMarks(true);
  const after = heightMarkAbove();
  const changed = JSON.stringify(normalizeMarkList(beforeList)) !== JSON.stringify(markList());
  if (changed && Number.isFinite(after)) {
    toast(`Mark ${Math.round(after)}px above the ground. Right-click a mark to delete it.`, true);
  }
}

function loadHeightMark(fid) {
  let stored = null;
  try { stored = JSON.parse(localStorage.getItem(`studio_height_mark_${fid}`) || "null"); } catch {
    try { stored = Number(localStorage.getItem(`studio_height_mark_${fid}`) || ""); } catch { stored = null; }
  }
  const list = normalizeMarkList(state.heightMarks?.[fid]).length
    ? normalizeMarkList(state.heightMarks[fid])
    : normalizeMarkList(stored);
  state.heightMark = { list, active: 0, drag: null };
}

function hitHeightMark(pt, slop = 10) {
  if (!rulerOn()) return -1;
  const oy = originXY()[1];
  let best = -1;
  let bestD = slop + 1;
  markList().forEach((above, i) => {
    const d = Math.abs(pt.y - (oy - above));
    if (d < bestD) {
      bestD = d;
      best = i;
    }
  });
  return best;
}

function markListHtml() {
  const list = markList();
  if (!list.length) {
    return `<p class="help">No gold marks yet. Click the left ruler ticks to add one, or Set mark to this head.</p>`;
  }
  const active = Math.max(0, Number(state.heightMark?.active) || 0);
  return `
    <div class="mark-rows">
      ${list.map((n, i) => `
        <button type="button" class="mark-row${i === active ? " on" : ""}" data-mark-i="${i}">
          <span>MARK ${n}px</span>
          <span class="mark-del" data-mark-del="${i}" title="Delete this mark">×</span>
        </button>`).join("")}
    </div>
    <div class="chips"><button class="ghost" id="height-mark-clear" type="button">Clear marks</button></div>`;
}

function refreshHeightMarkUi() {
  const box = $("height-mark-list");
  if (box) box.innerHTML = markListHtml();
  bindHeightMarkUi();
}

function bindHeightMarkUi() {
  document.querySelectorAll("[data-mark-i]").forEach((btn) => {
    btn.onclick = (e) => {
      if (e.target.closest("[data-mark-del]")) return;
      state.heightMark.active = Number(btn.dataset.markI);
      storeHeightMarks(false);
    };
  });
  document.querySelectorAll("[data-mark-del]").forEach((btn) => {
    btn.onclick = (e) => {
      e.preventDefault();
      e.stopPropagation();
      removeHeightMark(Number(btn.dataset.markDel));
    };
  });
  if ($("height-mark-clear")) $("height-mark-clear").onclick = () => clearHeightMarks();
}

function drawHeightGuide(ctx) {
  if (!rulerOn()) return;
  const C = workCanvas();
  const origin = originXY();
  const oy = origin[1];
  ctx.save();
  ctx.lineWidth = 1;
  for (let above = 16; above <= oy - 8; above += 16) {
    const y = oy - above;
    const major = above % 64 === 0;
    ctx.strokeStyle = major ? "rgba(78,196,255,0.28)" : "rgba(78,196,255,0.10)";
    ctx.beginPath();
    ctx.moveTo(0, y);
    ctx.lineTo(C, y);
    ctx.stroke();
    if (major) {
      ctx.fillStyle = "rgba(158, 210, 240, 0.85)";
      ctx.font = "10px Segoe UI, system-ui, sans-serif";
      ctx.fillText(String(above), 6, y - 3);
    }
  }
  const head = liveHeadAbove();
  if (Number.isFinite(head)) {
    const hy = oy - head;
    ctx.strokeStyle = "rgba(78,196,255,0.85)";
    ctx.setLineDash([5, 4]);
    ctx.beginPath();
    ctx.moveTo(0, hy);
    ctx.lineTo(C, hy);
    ctx.stroke();
    ctx.setLineDash([]);
    ctx.fillStyle = "rgba(78,196,255,0.95)";
    ctx.font = "11px Segoe UI, system-ui, sans-serif";
    ctx.fillText(`HEAD ${Math.round(head)}`, C - 86, hy - 4);
  }
  const list = markList();
  const active = Math.max(0, Number(state.heightMark?.active) || 0);
  list.forEach((mark, i) => {
    const my = oy - mark;
    const on = i === active;
    ctx.strokeStyle = on ? "rgba(237,194,97,0.95)" : "rgba(237,194,97,0.55)";
    ctx.lineWidth = on ? 2 : 1;
    ctx.beginPath();
    ctx.moveTo(0, my);
    ctx.lineTo(C, my);
    ctx.stroke();
    ctx.fillStyle = on ? "#edc261" : "rgba(237,194,97,0.7)";
    ctx.beginPath();
    ctx.moveTo(0, my - 6);
    ctx.lineTo(10, my);
    ctx.lineTo(0, my + 6);
    ctx.closePath();
    ctx.fill();
    ctx.beginPath();
    ctx.moveTo(C, my - 6);
    ctx.lineTo(C - 10, my);
    ctx.lineTo(C, my + 6);
    ctx.closePath();
    ctx.fill();
    ctx.font = "11px Segoe UI, system-ui, sans-serif";
    ctx.fillText(`MARK ${Math.round(mark)}`, 16, my - 5);
  });
  ctx.restore();
}

// AUTO fit after Match head height / Size lock (they rescale pixels too). Uses
// the reply's "changed" list so untouched moves keep their boxes.
async function autoFitAfterRescale(r, scope, ids) {
  if (!r || !state.fid || !state.clipId) return;
  const changed = Array.isArray(r.changed) ? r.changed.map((c) => String(c && typeof c === "object" ? c.id : c)) : null;
  if (changed && !changed.length) return;
  const fid = state.fid;
  const clip = state.clipId;
  const kind = state.kind || "clip";
  let fitted = null;
  if (scope === "fighter") {
    if (changed) {
      const slots = fighterClipSlots().filter((s) => changed.includes(String(s.id)));
      fitted = await autoFitBoxesFromArt({ fid, clip, kind, clips: slots });
    } else {
      fitted = await autoFitBoxesFromArt({ fid, clip, kind, fighterWide: true });
    }
  } else {
    const frames = (r.clip && r.clip.frames) || state.clip?.frames || [];
    fitted = await autoFitBoxesFromArt({ fid, clip, kind, ids: scope === "clip" ? null : ids, frames });
  }
  if (fitted) r.clip = fitted.frames ? fitted : fitted.clip;
}

async function postMatchHeight() {
  if (!state.fid || !state.clipId) return;
  const target = targetHeadAbove();
  if (!Number.isFinite(target) || target < 8) {
    toast("Open a filled cel first, or drag the gold mark.");
    return;
  }
  if (heightMarkAbove() == null) setHeightMark(target, true);
  const scope = scopeApi();
  toast(scope === "fighter" ? "Matching other moves to this head height…" : scope === "clip" ? "Matching this move to the mark…" : "Matching this cel to the mark…");
  try {
    const res = await withHistory(scope === "fighter" ? "Match head height" : "Match head height here", async () => {
      const sentIds = scope === "selected" || scope === "one" ? scaleIds(scope === "one" ? "one" : "selected") : null;
      const r = await api("/api/match-height", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        fighter: state.fid,
        clip: state.clipId,
        kind: state.kind,
        scope,
        ids: sentIds,
        target,
        skip_clip: scope === "fighter" ? state.clipId : "",
      }),
    });
      await autoFitAfterRescale(r, scope, sentIds);
      return r;
    });
    if (res.fighter) {
      state.fighter = res.fighter;
      renderRoster();
      renderMoves();
    }
    if (res.clip) {
      state.clip = res.clip;
      afterClip(false);
    } else {
      await refreshOpenClip(false);
    }
    const n = (res.changed || []).length;
    const skipped = (res.skipped || []).filter((id) => id && id !== state.clipId);
    const skipNote = skipped.length ? ` Skipped ${skipped.slice(0, 6).join(", ")}${skipped.length > 6 ? "…" : ""} — use the mark for those.` : "";
    if (scope === "fighter") {
      toast(n ? `${n} other move${n === 1 ? "" : "s"} now share the ${Math.round(res.target || target)}px head line.${skipNote}` : `Nothing else needed a scale.${skipNote}`, true);
    } else {
      toast(`Head height is ${Math.round(res.target || target)}px on ${scope === "clip" ? "this move" : "this cel"}.`, true);
    }
  } catch (err) {
    toast(err.message || String(err));
  }
}

function sizeLockControlsHtml() {
  const lock = sizeLockOf();
  const sz = framePixelSize(sourceCel());
  const h = sz?.h || lock.h || "";
  const w = sz?.w || lock.w || "";
  return `
    <div class="size-lock-row">
      <label>H <input id="lock-h" type="number" min="8" max="512" value="${esc(h)}"></label>
      <label>W <input id="lock-w" type="number" min="8" max="512" value="${esc(w)}"></label>
      <label class="chk"><input id="lock-size" type="checkbox" ${lock.on ? "checked" : ""}/> Lock (L)</label>
    </div>
    <div class="chips">
      <button class="gold" id="lock-apply" type="button">Apply size</button>
    </div>
    <p class="help">Lock remembers this H × W for new drops. Apply size uses the Apply to switch: this cel, this move, or every move.</p>
    <div class="chips">
      <button class="gold" id="height-match" type="button">Match head height</button>
      <button class="ghost" id="height-mark-set" type="button">Set mark to this head</button>
    </div>
    <p class="help" id="height-readout">${heightReadout()}</p>
    <div id="height-mark-list">${markListHtml()}</div>
    <p class="help">Turn on <b>Ruler</b>. Click the left ticks to add a gold mark. Drag a mark to move it. Right-click a mark — or the × in the list — to delete it. Match head height uses the selected mark.</p>
  `;
}

async function postSizeLock(scope) {
  if (!state.fid) return;
  const src = currentTargetSize();
  const on = scope === "none" ? false : true;
  if ($("lock-size") && scope !== "none") $("lock-size").checked = true;
  if ($("lock-size") && scope === "none") $("lock-size").checked = false;
  if (scope !== "none" && !src.id && src.h <= 0 && src.w <= 0) {
    toast("Select a cel first. Lock copies that cel’s H × W onto the other clips.");
    return;
  }
  const apiScope = scope === "one" || scope === "selected" ? "selected" : scope;
  toast(scope === "fighter" ? `Sizing the other moves to ${src.h} × ${src.w}…` : scope === "clip" ? "Sizing this move…" : scope === "selected" || scope === "one" ? "Sizing this cel…" : scope === "arm" ? "Remembering this size for new drops…" : "Unlocking size…");
  try {
    const res = await withHistory(scope === "none" ? "Unlock size" : scope === "fighter" ? "Size all moves" : scope === "clip" ? "Size this move" : "Size this cel", async () => {
      const sentIds = apiScope === "selected" ? scaleIds("selected") : null;
      const r = await api("/api/size-lock", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        fighter: state.fid,
        clip: state.clipId,
        kind: state.kind,
        on,
        h: src.h,
        w: src.w,
        source_id: src.id,
        source_index: src.index,
        scope: apiScope,
        ids: sentIds,
        skip_clip: scope === "fighter" ? state.clipId : "",
      }),
    });
      if (scope !== "arm" && scope !== "none") await autoFitAfterRescale(r, apiScope, sentIds);
      return r;
    });
    if (res.fighter) {
      state.fighter = res.fighter;
      renderRoster();
      renderMoves();
    } else if (state.fighter && res.size_lock) {
      state.fighter.size_lock = res.size_lock;
    }
    if (res.clip) {
      state.clip = res.clip;
      afterClip(false);
    } else {
      renderInspect();
    }
    const got = res.size_lock || src;
    const n = (res.changed || []).length;
    const frames = Number(res.frames || 0);
    if (scope === "fighter") {
      toast(n ? `${n} other move${n === 1 ? "" : "s"} (${frames} cels) are now ${got.h} × ${got.w}.` : `Every other filled move is already ${got.h} × ${got.w}.`, true);
    } else if (scope === "clip") {
      toast(`This move is ${got.h} × ${got.w}.`, true);
    } else if (scope === "selected" || scope === "one") {
      toast(`This cel is ${got.h} × ${got.w}.`, true);
    } else if (scope === "arm") {
      toast(`Lock on · new drops will be ${got.h} × ${got.w}.`, true);
    } else {
      toast("Size unlocked.", true);
    }
    if ((res.errors || []).length) toast(res.errors.slice(0, 3).join(" · "));
  } catch (err) {
    toast(err.message || String(err));
  }
}

function cacheKey(url) {
  return String(url || "");
}

// PERF (studio_perf_20261028): cel URLs carry ?v=<frame id>-<file mtime>, so a
// URL IS its pixels. We no longer wipe the decoded-image cache or append a fresh
// ?r=<now> on every bake / move switch / refresh (that re-downloaded and
// re-decoded every PNG and blanked the stage = the "refreshing flash").
const FRAME_CACHE_MAX = 260;
const framePending = new Map();

function trimFrameCache(cache, max = FRAME_CACHE_MAX) {
  while (cache.size > max) {
    const k = cache.keys().next().value;
    cache.delete(k);
  }
}

function bumpAssetRev() {
  state.hitPreview = null;
  state.assetRev = Date.now();
  trimFrameCache(state.cache);
}

function frameSrc(fr, rev = state.assetRev) {
  const url = String(fr?.url || "");
  if (!url) return "";
  return withToken(url);
}

function frameIdentity(fr) {
  return `${String(fr?.url || "").split("?")[0]}#${fr?.id ?? ""}`;
}

// Last decoded picture for this cel slot - drawn while a newer version loads.
function drawableFrame(fr) {
  if (!fr) return null;
  return cachedFrame(state.cache, fr) || state.lastById.get(frameIdentity(fr)) || null;
}

function loadIntoCache(cache, fr, rev, onReady, opts = {}) {
  const url = frameSrc(fr, rev);
  const key = cacheKey(url);
  if (cache.has(key)) {
    const hit = cache.get(key);
    // LRU touch
    cache.delete(key);
    cache.set(key, hit);
    return Promise.resolve(hit);
  }
  const pendKey = `${cache === state.cache ? "m" : "g"}|${key}`;
  if (framePending.has(pendKey)) return framePending.get(pendKey).then((v) => { if (onReady) onReady(); return v; });
  const p = new Promise((resolve, reject) => {
    const img = new Image();
    img.decoding = "async";
    img.onload = () => {
      framePending.delete(pendKey);
      const processed = processImage(img);
      cache.set(key, processed);
      trimFrameCache(cache);
      if (cache === state.cache) {
        state.lastById.set(frameIdentity(fr), processed);
        trimFrameCache(state.lastById, 400);
      }
      if (onReady) onReady();
      resolve(processed);
    };
    img.onerror = (err) => { framePending.delete(pendKey); reject(err); };
    img.src = url;
  });
  framePending.set(pendKey, p);
  return p;
}

function loadFrame(fr) {
  return loadIntoCache(state.cache, fr, state.assetRev, () => draw());
}

function loadGhostFrame(fr) {
  return loadIntoCache(state.ghost.cache, fr, state.assetRev, () => draw());
}

function cachedFrame(cache, fr) {
  return cache.get(cacheKey(frameSrc(fr))) || null;
}

function draw() {
  const canvas = $("view");
  const ctx = canvas.getContext("2d");
  const C = workCanvas();
  ctx.clearRect(0, 0, C, C);
  ctx.fillStyle = "#0b0e14";
  ctx.fillRect(0, 0, C, C);
  const frames = state.clip?.frames || [];
  const empty = $("empty-stage");
  empty.classList.toggle("show", frames.length === 0);
  if (!frames.length) {
    state.xform.on = false;
    paintGhost(ctx);
    drawHeightGuide(ctx);
    placeXformHud();
    syncRangeHud();
    return;
  }
  const fr = frames[Math.min(state.cel, frames.length - 1)];
  const img = drawableFrame(fr);
  if (!cachedFrame(state.cache, fr)) loadFrame(fr);
  if (!img) return;
  if (state.onion && frames.length > 1) {
    const prevI = nextEnabled(state.cel, -1, true);
    const prev = prevI >= 0 && prevI !== state.cel ? frames[prevI] : frames[(state.cel - 1 + frames.length) % frames.length];
    const pimg = drawableFrame(prev);
    if (pimg) {
      ctx.save();
      ctx.globalAlpha = 0.28;
      paintCel(ctx, pimg, state.flip && !state.cam.on);
      ctx.restore();
    } else loadFrame(prev);
  }
  paintGhost(ctx);
  paintCel(ctx, img, state.flip && !state.cam.on);
  const origin = state.clip?.origin || [256, 430];
  if (state.ground && !state.cam.on) {
    ctx.strokeStyle = "rgba(237,194,97,0.55)";
    ctx.setLineDash([6, 6]);
    ctx.beginPath();
    ctx.moveTo(0, origin[1]);
    ctx.lineTo(workCanvas(), origin[1]);
    ctx.stroke();
    ctx.setLineDash([]);
  }
  if (state.origin && !state.cam.on) {
    ctx.strokeStyle = "rgba(78,196,255,0.7)";
    ctx.beginPath();
    ctx.moveTo(origin[0] - 10, origin[1]);
    ctx.lineTo(origin[0] + 10, origin[1]);
    ctx.moveTo(origin[0], origin[1] - 10);
    ctx.lineTo(origin[0], origin[1] + 10);
    ctx.stroke();
  }
  drawHeightGuide(ctx);
  if (!state.cam.on) drawCenterMark(ctx);
  paintHitBoxes(ctx);
  if (state.cam.on) drawViewfinder(ctx);
  else if (state.xform.on) drawXform(ctx, img);
  drawTilePreview();
  placeXformHud();
  refreshCelSize();
}

function ghostTint(src) {
  if (!src) return src;
  if (src._ghostTint) return src._ghostTint;
  const c = document.createElement("canvas");
  c.width = src.width;
  c.height = src.height;
  const g = c.getContext("2d");
  g.drawImage(src, 0, 0);
  g.globalCompositeOperation = "source-atop";
  g.fillStyle = "#4ec4ff";
  g.fillRect(0, 0, c.width, c.height);
  src._ghostTint = c;
  return c;
}

function defaultHitBox() {
  return { core: [-56, 8, 56, 300], front: [24, 40, 150, 200] };
}

function boxFromImage(img) {
  const b = img ? (img._box || alphaBBox(img)) : null;
  if (!b || !b.w || !b.h) return defaultHitBox();
  const core = rectToGameBox({
    x: b.x + b.w * 0.18,
    y: b.y + b.h * 0.04,
    w: Math.max(28, b.w * 0.64),
    h: Math.max(40, b.h * 0.92),
  });
  const front = rectToGameBox({
    x: b.x + b.w * 0.81,
    y: b.y + b.h * 0.08,
    w: Math.max(16, b.w * 0.19),
    h: Math.max(24, b.h * 0.72),
  });
  return { core, front, authored: false };
}

function frameHitBox(fr) {
  const img = fr ? cachedFrame(state.cache, fr) : null;
  const fallback = boxFromImage(img);
  const src = fr?.box || fallback;
  return {
    core: Array.isArray(src.core) ? src.core.slice() : fallback.core,
    front: Array.isArray(src.front) ? src.front.slice() : fallback.front,
    authored: !!src.authored,
  };
}

function currentHitBox() {
  return frameHitBox((state.clip?.frames || [])[state.cel]);
}

function liveBoxOffset(i = state.cel) {
  if (i !== state.cel) return { x: 0, y: 0 };
  return { x: Number(state.celMove?.x || 0), y: Number(state.celMove?.y || 0) };
}

function offsetRect(r, o) {
  if (!r) return r;
  return { x: r.x + (o?.x || 0), y: r.y + (o?.y || 0), w: r.w, h: r.h };
}

// fxrange3: while a sprite is being moved / scaled / rotated / warped live (before
// the bake lands), blue YOU and red HIT are drawn through the SAME transform the
// art preview uses (paintCel / xformPoint), so they visibly travel with it. When
// the bake lands, the server re-measures them from the new pixels (+ FX reach).
function liveArtXformActive(i = state.cel) {
  if (i !== state.cel) return false;
  const s = liveScale();
  const rot = Number(state.celRotate || 0);
  return Math.abs(s.x - 1) > 0.001 || Math.abs(s.y - 1) > 0.001 || Math.abs(rot) > 0.01
    || (typeof warpActive === "function" && warpActive(typeof liveWarp === "function" ? liveWarp() : state.celWarp));
}

function liveArtPoint(x, y, img) {
  const origin = state.clip?.origin || [256, 430];
  const s = liveScale();
  const a = Number(state.celRotate || 0) * Math.PI / 180;
  const mx = Number(state.celMove?.x || 0);
  const my = Number(state.celMove?.y || 0);
  const piv = contentCenter(img);
  const local = warpLocalPoint(x, y, img);
  const c = Math.cos(a), sn = Math.sin(a);
  let px = piv.x + (local.x - piv.x) * c - (local.y - piv.y) * sn;
  let py = piv.y + (local.x - piv.x) * sn + (local.y - piv.y) * c;
  px = origin[0] + (px - origin[0]) * s.x + mx;
  py = origin[1] + (py - origin[1]) * s.y + my;
  return { x: px, y: py };
}

function liveGameBoxToRect(b, i = state.cel) {
  const r = gameBoxToRect(b);
  if (!liveArtXformActive(i)) return offsetRect(r, liveBoxOffset(i));
  const fr = (state.clip?.frames || [])[state.cel];
  const img = fr ? cachedFrame(state.cache, fr) : null;
  if (!img) return offsetRect(r, liveBoxOffset(i));
  try {
    const pts = [[r.x, r.y], [r.x + r.w, r.y], [r.x, r.y + r.h], [r.x + r.w, r.y + r.h]]
      .map(([x, y]) => liveArtPoint(x, y, img));
    const xs = pts.map((p) => p.x), ys = pts.map((p) => p.y);
    const x0 = Math.min(...xs), y0 = Math.min(...ys);
    return { x: x0, y: y0, w: Math.max(...xs) - x0, h: Math.max(...ys) - y0 };
  } catch {
    return offsetRect(r, liveBoxOffset(i));
  }
}

function ensureCelBox() {
  const fr = (state.clip?.frames || [])[state.cel];
  if (!fr) return currentHitBox();
  if (!fr.box) fr.box = { ...defaultHitBox() };
  if (!Array.isArray(fr.box.core)) fr.box.core = defaultHitBox().core;
  if (!Array.isArray(fr.box.front)) fr.box.front = defaultHitBox().front;
  return fr.box;
}

function gameBoxToRect(b) {
  const origin = state.clip?.origin || [256, 430];
  const sc = Number(state.clip?.scale || 1) || 1;
  const x1 = origin[0] + b[0] / sc;
  const x2 = origin[0] + b[2] / sc;
  const yTop = origin[1] - b[3] / sc;
  const yBot = origin[1] - b[1] / sc;
  return { x: x1, y: yTop, w: x2 - x1, h: yBot - yTop };
}

function rectToGameBox(r) {
  const origin = state.clip?.origin || [256, 430];
  const sc = Number(state.clip?.scale || 1) || 1;
  return [
    (r.x - origin[0]) * sc,
    (origin[1] - (r.y + r.h)) * sc,
    (r.x + r.w - origin[0]) * sc,
    (origin[1] - r.y) * sc,
  ].map((n) => Math.round(n));
}

function flipRect(r) {
  if (!state.flip) return r;
  const C = workCanvas();
  return { x: C - (r.x + r.w), y: r.y, w: r.w, h: r.h };
}

function unflipPoint(pt) {
  if (!state.flip) return pt;
  return { x: workCanvas() - pt.x, y: pt.y };
}

function boxHandleHits(r, pt) {
  const hs = 8;
  const corners = [
    ["nw", r.x, r.y], ["ne", r.x + r.w, r.y],
    ["sw", r.x, r.y + r.h], ["se", r.x + r.w, r.y + r.h],
    ["n", r.x + r.w / 2, r.y], ["s", r.x + r.w / 2, r.y + r.h],
    ["w", r.x, r.y + r.h / 2], ["e", r.x + r.w, r.y + r.h / 2],
  ];
  for (const [name, hx, hy] of corners) {
    if (Math.abs(pt.x - hx) <= hs && Math.abs(pt.y - hy) <= hs) return name;
  }
  if (pt.x >= r.x && pt.x <= r.x + r.w && pt.y >= r.y && pt.y <= r.y + r.h) return "move";
  return null;
}

function hitBoxAt(pt) {
  if (!state.boxes?.on || state.cam.on) return null;
  if (liveArtXformActive()) return null;
  const raw = unflipPoint(pt);
  const box = currentHitBox();
  const off = liveBoxOffset();
  const front = offsetRect(gameBoxToRect(box.front), off);
  const core = offsetRect(gameBoxToRect(box.core), off);
  const fh = boxHandleHits(front, raw);
  if (fh) return { key: "front", handle: fh };
  const ch = boxHandleHits(core, raw);
  if (ch) return { key: "core", handle: ch };
  return null;
}

function dummyHitAt(pt) {
  if (!state.boxes?.on || !state.boxes.dummy || state.cam.on) return null;
  const r = dummyBodyRect();
  if (!r) return null;
  const pad = 12;
  if (pt.x >= r.x - pad && pt.x <= r.x + r.w + pad && pt.y >= r.y - pad && pt.y <= r.y + r.h + pad) return "dummy";
  return null;
}

function applyBoxDrag(pt) {
  const d = state.boxes.drag;
  if (!d) return;
  const cur = unflipPoint(pt);
  const dx = cur.x - d.x;
  const dy = cur.y - d.y;
  let { x, y, w, h } = d.rect;
  if (d.handle === "move") {
    x += dx;
    y += dy;
  } else {
    if (d.handle.includes("w")) { x += dx; w -= dx; }
    if (d.handle.includes("e")) w += dx;
    if (d.handle.includes("n")) { y += dy; h -= dy; }
    if (d.handle.includes("s")) h += dy;
  }
  if (w < 12) { if (d.handle.includes("w")) x = x + w - 12; w = 12; }
  if (h < 12) { if (d.handle.includes("n")) y = y + h - 12; h = 12; }
  const fr = ensureCelBox();
  const off = liveBoxOffset();
  fr[d.key] = rectToGameBox({ x: x - off.x, y: y - off.y, w, h });
  fr.authored = true;
}

async function saveHitBoxes() {
  if (!state.fid || !state.clipId) return;
  const boxes = (state.clip?.frames || []).map((fr) => fr.box || null);
  if (!boxes.some(Boolean)) return;
  liveAreasHold = Date.now() + 2000;
  const res = await api("/api/boxes", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, boxes }),
  });
  liveAreasHold = Date.now() + 800;
  if (res?.frames && state.clip?.frames) {
    state.clip.frames.forEach((fr, i) => {
      if (res.frames[i]) fr.box = res.frames[i].box;
    });
    state.clip.dirty = true;
    markAutofitSeen(state.fid, state.clipId, state.kind, res.frames, true);
  }
  draw();
}

function rectsOverlap(a, b) {
  return a && b && a.w > 0 && b.w > 0
    && a.x < b.x + b.w && a.x + a.w > b.x
    && a.y < b.y + b.h && a.y + a.h > b.y;
}

const GAME_RANGE = {
  grab: 240,
  projSpawn: 90,
  projY: 150,
  projLife: 160,
};

function dummyGap() {
  const n = Number(state.boxes?.gap);
  return Number.isFinite(n) ? Math.max(80, Math.min(480, n)) : 220;
}

function setDummyGap(n) {
  state.boxes.gap = Math.max(80, Math.min(480, Math.round(Number(n) || 160)));
  const sl = $("dummy-gap");
  const lab = $("dummy-gap-v");
  const num = $("dummy-gap-n");
  if (sl) sl.value = String(state.boxes.gap);
  if (lab) lab.textContent = String(state.boxes.gap);
  if (num && document.activeElement !== num) num.value = String(state.boxes.gap);
}

function cloneBox(b) {
  if (!b) return null;
  return {
    core: Array.isArray(b.core) ? b.core.slice() : null,
    front: Array.isArray(b.front) ? b.front.slice() : null,
    authored: !!b.authored,
  };
}

function snapshotBoxes() {
  return (state.clip?.frames || []).map((fr) => ({ id: fr.id, box: cloneBox(fr.box) }));
}

function applyBoxesSnap(rows) {
  const map = new Map((rows || []).map((r) => [r.id, r.box]));
  (state.clip?.frames || []).forEach((fr) => {
    if (map.has(fr.id)) fr.box = cloneBox(map.get(fr.id));
  });
}

function snapshotStudio() {
  return {
    gap: dummyGap(),
    dummy: !!state.boxes?.dummy,
    boxesOn: !!state.boxes?.on,
    flip: !!state.flip,
    skip: [...(state.skip?.[skipKey()] || [])],
    boxes: snapshotBoxes(),
    xform: snapshotXform(),
    cel: Number(state.cel || 0),
  };
}

function applyStudioSnap(s, saveBoxes = false) {
  if (!s) return;
  if (s.cel != null && state.clip?.frames?.length) {
    state.cel = Math.max(0, Math.min(s.cel, state.clip.frames.length - 1));
  }
  setDummyGap(s.gap);
  state.boxes.dummy = s.dummy !== false;
  state.boxes.on = s.boxesOn === true;
  state.flip = !!s.flip;
  if (Array.isArray(s.skip)) {
    state.skip = { ...(state.skip || {}), [skipKey()]: [...s.skip] };
    applySkipToFrames();
  }
  if (s.boxes) applyBoxesSnap(s.boxes);
  if (s.xform) applyXformSnap(s.xform);
  if ($("show-dummy")) $("show-dummy").checked = !!state.boxes.dummy;
  if ($("show-boxes")) $("show-boxes").checked = !!state.boxes.on;
  if ($("flip")) $("flip").checked = !!state.flip;
  if (state.boxes.dummy && !state.ghost.fid && state.fid) {
    setGhostFighter(state.fid).then(() => {
      if (state.ghost.clipId !== "idle") return setGhostClip("idle");
    }).catch(() => {});
  }
  syncRangeHud();
  syncRangeChips();
  renderTimeline();
  renderPhaseBar();
  updateReadout();
  draw();
  persistSession().catch(() => {});
  if (saveBoxes) saveHitBoxes().catch((err) => toast(err.message || String(err)));
}

function sameStudio(a, b) {
  return !!a && !!b
    && a.gap === b.gap
    && a.dummy === b.dummy
    && a.boxesOn === b.boxesOn
    && a.flip === b.flip
    && JSON.stringify(a.skip || []) === JSON.stringify(b.skip || [])
    && JSON.stringify(a.boxes || []) === JSON.stringify(b.boxes || [])
    && sameXform(a.xform || identXform(), b.xform || identXform());
}

function pushStudioHistory(label, before, after, saveBoxes = false) {
  if (sameStudio(before, after)) return;
  pushHistory(label, () => applyStudioSnap(before, saveBoxes), () => applyStudioSnap(after, saveBoxes));
}

function snapshotPalettes() {
  return copyPalettes(state.palettes);
}

function applyPalettesSnap(p) {
  state.palettes = copyPalettes(p);
  if (state.fighter) state.fighter.palettes = state.palettes;
  renderInspect();
  renderAlts();
  paintPushButtons();
  draw();
}

function pushPaletteHistory(label, before, after) {
  if (!before || JSON.stringify(before) === JSON.stringify(after)) return;
  pushHistory(label, () => applyPalettesSnap(before), () => applyPalettesSnap(after));
}

function dummyShift() {
  return state.flip ? -dummyGap() : dummyGap();
}

function clipMoveKind() {
  const slot = state.clip?.slot || {};
  const k = String(state.clip?.move_kind || slot.move_kind || slot.kind || "").toLowerCase().trim();
  const known = ["strike", "dash", "rising", "teleport", "parry", "projectile", "grab", "buff", "divekick", "none", "copy", "chase", "transform"];
  if (known.includes(k)) return k;
  const blob = `${state.clipId || ""} ${slot.id || ""} ${slot.label || ""}`.toLowerCase();
  if (/\b(throw|grab)\b/.test(blob)) return "grab";
  if (/\b(proj|fireball|hadou|shot|kunai|orb|bolt|missile|projectile)\b/.test(blob)) return "projectile";
  return k || "strike";
}

function clipTier() {
  const slot = state.clip?.slot || {};
  return String(state.clip?.tier || slot.tier || "normal").toLowerCase();
}

function isThrownMove() {
  return clipMoveKind() === "projectile";
}

function isGrabMove() {
  return clipMoveKind() === "grab";
}

function isSpecialTier() {
  const t = clipTier();
  return t === "regular" || t === "style" || t === "super" || t === "finisher";
}

function dummyBodyRect() {
  if (!state.boxes?.on || !state.boxes.dummy) return null;
  const gfr = (state.ghost.clip?.frames || [])[Math.min(Number(state.ghost.cel || 0), Math.max(0, (state.ghost.clip?.frames || []).length - 1))];
  const core = gfr?.box?.core || defaultHitBox().core;
  const r = gameBoxToRect(core);
  const shift = dummyShift();
  return { x: r.x + shift, y: r.y, w: r.w, h: r.h };
}

function projLaneRect() {
  const origin = state.clip?.origin || [256, 430];
  const big = isSpecialTier();
  const w = big ? 120 : 80;
  const h = big ? 120 : 80;
  const travel = (big ? 8.5 : 10) * GAME_RANGE.projLife;
  const spawn = GAME_RANGE.projSpawn;
  const y = origin[1] - GAME_RANGE.projY - h / 2;
  const raw = { x: origin[0] + spawn - w / 2, y, w: travel + w, h };
  return flipRect(raw);
}

function grabReachLineX() {
  const origin = state.clip?.origin || [256, 430];
  const x = origin[0] + (state.flip ? -GAME_RANGE.grab : GAME_RANGE.grab);
  return x;
}

// The red box is the hit. Each picture's front box is fitted to that drawing,
// and the fight uses that same box (limb_hits). Do not stretch it out to the
// old full-size 208 reach or a short character hits from across the screen.
function effectiveFront(front) {
  return front;
}

function strikeOnThem(fr, i) {
  const dummy = dummyBodyRect();
  if (!dummy) return false;
  const box = frameHitBox(fr);
  const attack = flipRect(liveGameBoxToRect(effectiveFront(box.front), i));
  return rectsOverlap(attack, dummy);
}

function evalCelRange(i) {
  const frames = state.clip?.frames || [];
  const fr = frames[i];
  if (!fr) return { kind: "wait", text: "No picture.", hit: false };
  const phase = fr.phase || "";
  const kind = clipMoveKind();
  const gap = dummyGap();
  const dummy = dummyBodyRect();

  if (kind === "buff" || kind === "parry" || kind === "none" || kind === "teleport" || kind === "copy" || kind === "transform") {
    return { kind: "wait", hit: false, text: "This clip is not an attack. Kind is " + (kind || "empty") + "." };
  }

  if (kind === "projectile") {
    const inLane = dummy && rectsOverlap(projLaneRect(), dummy);
    if (phase === "startup") {
      return { kind: inLane ? "soon" : "wait", hit: false, text: inLane
        ? "Not thrown yet. They are in the lane — it will hit if they stay."
        : "Not thrown yet. They are off the fireball lane." };
    }
    if (phase === "active" || phase === "recovery") {
      if (inLane) return { kind: "hit", hit: true, text: `HIT — thrown thing flies this lane. They are ${gap} away. After Push it still reaches.` };
      return { kind: "whiff", hit: false, text: "MISS — they are off the fireball lane. Drag them into the orange path." };
    }
    return { kind: "wait", hit: false, text: "Tag Active on the picture where it leaves the hand." };
  }

  if (kind === "grab") {
    const inRange = gap <= GAME_RANGE.grab;
    if (phase === "startup") {
      return { kind: inRange ? "soon" : "wait", hit: false, text: inRange
        ? `Startup — throw range is ${GAME_RANGE.grab}. They are ${gap} away. Close enough once it grabs.`
        : `Startup — throw needs them within ${GAME_RANGE.grab}. They are ${gap} away. Too far.` };
    }
    if (phase === "active") {
      if (inRange) return { kind: "hit", hit: true, text: `HIT — throw. They are ${gap} away (limit ${GAME_RANGE.grab}). After Push this grab connects.` };
      return { kind: "whiff", hit: false, text: `MISS — throw. They are ${gap} away. Need ${GAME_RANGE.grab} or closer.` };
    }
    if (phase === "recovery") {
      return { kind: "late", hit: false, text: inRange
        ? "Recovery — grab window already passed."
        : `Recovery — they were also too far (${gap} / ${GAME_RANGE.grab}).` };
    }
    return { kind: "wait", hit: false, text: `Throw: they must be within ${GAME_RANGE.grab}. Now ${gap}.` };
  }

  const onThem = strikeOnThem(fr, i);
  if (phase === "active" && onThem) {
    return { kind: "hit", hit: true, text: `HIT — this picture covers them at ${gap}. After Push this swing connects.` };
  }
  if (phase === "active") {
    return { kind: "whiff", hit: false, text: `MISS — this picture is Active, but the hit area does not reach them (${gap}). Drag them closer or pull the red box out.` };
  }
  if (onThem && phase === "startup") {
    return { kind: "soon", hit: false, text: "On them, but this is startup — not a hit yet. Active is when it counts." };
  }
  if (onThem && phase === "recovery") {
    return { kind: "late", hit: false, text: "On them, but this is recovery — too late. The swing already ended." };
  }
  if (onThem) {
    return { kind: "on", hit: false, text: "The hit area is on them. Tag this picture Active if it should hit." };
  }
  if (phase === "startup") {
    return { kind: "wait", hit: false, text: `Startup — not a hit yet. They are ${gap} away.` };
  }
  if (phase === "recovery") {
    return { kind: "late", hit: false, text: "Recovery — the swing already ended." };
  }
  return { kind: "wait", hit: false, text: "Play the clip. Active pictures must cover them to hit after Push." };
}

function clipRangeSummary() {
  const frames = state.clip?.frames || [];
  const hits = [];
  const misses = [];
  frames.forEach((fr, i) => {
    const v = evalCelRange(i);
    if (v.kind === "hit") hits.push(String(i).padStart(2, "0"));
    else if (v.kind === "whiff") misses.push(String(i).padStart(2, "0"));
  });
  const kind = clipMoveKind();
  if (kind === "projectile") {
    return hits.length
      ? `Fireball / thrown: reaches from here. Pictures ${hits.join(", ")} connect.`
      : "Fireball / thrown: they are off the lane from this distance.";
  }
  if (kind === "grab") {
    return hits.length
      ? `Throw: close enough. Pictures ${hits.join(", ")} grab.`
      : `Throw: too far (${dummyGap()} / ${GAME_RANGE.grab}).`;
  }
  if (hits.length && !misses.length) return `All Active pictures hit from here: ${hits.join(", ")}.`;
  if (hits.length) return `Hits on ${hits.join(", ")}. Misses on ${misses.join(", ")}.`;
  if (misses.length) return `No Active picture reaches them. Miss: ${misses.join(", ")}.`;
  return "No Active pictures yet. Timing badges (SU / AC / RC) set when it can hit.";
}

function loadRangeHudMin() {
  try { return localStorage.getItem("studio_range_min") !== "0"; } catch { return true; }
}

function rangePillLetter(v) {
  if (!v) return "R";
  if (v.kind === "hit") return "H";
  if (v.kind === "whiff") return "M";
  if (v.kind === "soon") return "W";
  if (v.kind === "late") return "L";
  return "R";
}

function setRangeHudMin(on) {
  state.boxes.hudMin = !!on;
  try { localStorage.setItem("studio_range_min", state.boxes.hudMin ? "1" : "0"); } catch {}
  syncRangeHud();
}

function pinCelPhase(phase) {
  const fr = (state.clip?.frames || [])[state.cel];
  if (!fr || !["startup", "active", "recovery"].includes(phase)) return;
  const before = { id: fr.id, phase: fr.phase, lock: !!fr.phase_lock };
  if (before.phase === phase && before.lock) return;
  fr.phase = phase;
  fr.phase_lock = true;
  const after = { id: fr.id, phase, lock: true };
  const apply = (row) => {
    const cur = (state.clip?.frames || []).find((f) => f.id === row.id);
    if (!cur) return;
    cur.phase = row.phase;
    cur.phase_lock = !!row.lock;
    syncPhaseButtons();
    renderPhaseBar();
    scheduleCommitTicks();
    syncRangeHud();
    draw();
  };
  syncPhaseButtons();
  renderPhaseBar();
  scheduleCommitTicks();
  syncRangeHud();
  draw();
  pushHistory("Phase badge", () => apply(before), () => apply(after));
}

// ---- Refresh hit area (stage HIT/LATE box) ---------------------------------
// Extend = percent of the drawing's own width/height added around blue + red so
// the boxes are not flush to the pixels. Scope: This cel / This move / All moves.
const HIT_EXTEND_KEY = "studio.hitExtend";
const HIT_SCOPE_KEY = "studio.hitRefreshScope";
const HIT_EXTEND_DEFAULT = 10;
let hitPreviewTimer = 0;
let hitPreviewSeq = 0;
let hitRefreshBusy = false;

function hitExtend() {
  try {
    const raw = localStorage.getItem(HIT_EXTEND_KEY);
    const n = Number(raw);
    if (raw !== null && raw !== "" && Number.isFinite(n)) return Math.max(0, Math.min(40, Math.round(n)));
  } catch {}
  return HIT_EXTEND_DEFAULT;
}

function setHitExtend(n) {
  const v = Math.max(0, Math.min(40, Math.round(Number(n) || 0)));
  try { localStorage.setItem(HIT_EXTEND_KEY, String(v)); } catch {}
  syncHitRefreshChrome();
  return v;
}

function hitRefreshScope() {
  try {
    const s = localStorage.getItem(HIT_SCOPE_KEY);
    if (s === "cel" || s === "move" || s === "character") return s;
  } catch {}
  return "move";
}

function setHitRefreshScope(s) {
  const v = s === "cel" || s === "character" ? s : "move";
  try { localStorage.setItem(HIT_SCOPE_KEY, v); } catch {}
  syncHitRefreshChrome();
}

function syncHitRefreshChrome() {
  const v = hitExtend();
  const sl = $("hit-extend");
  if (sl && document.activeElement !== sl) sl.value = String(v);
  if ($("hit-extend-v")) $("hit-extend-v").textContent = `${v}%`;
  const scope = hitRefreshScope();
  document.querySelectorAll("[data-hit-scope]").forEach((btn) => {
    btn.classList.toggle("on", btn.dataset.hitScope === scope);
  });
  const btn = $("hit-refresh");
  if (btn) {
    btn.disabled = hitRefreshBusy;
    const where = scope === "cel" ? "this cel" : scope === "character" ? "all moves" : "this move";
    btn.textContent = hitRefreshBusy ? "Fitting..." : `Auto-fit You + hit - ${where}`;
  }
  if ($("box-extend-note")) $("box-extend-note").textContent = `${v}%`;
}

function queueHitPreview() {
  clearTimeout(hitPreviewTimer);
  hitPreviewTimer = setTimeout(() => { fetchHitPreview().catch(() => {}); }, 120);
}

async function fetchHitPreview() {
  if (!state.fid || !state.clipId) return;
  const fr = (state.clip?.frames || [])[state.cel];
  if (!fr) return;
  const seq = ++hitPreviewSeq;
  const pad = hitExtend();
  const fid = state.fid;
  const clipId = state.clipId;
  const kind = state.kind;
  const res = await api("/api/boxes/preview", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: fid, clip: clipId, kind, index: state.cel, pad }),
  });
  if (seq !== hitPreviewSeq) return;
  state.hitPreview = res && res.box ? { fid, clipId, kind, id: fr.id, pad, box: res.box } : null;
  syncRangeHud();
  draw();
}

function paintHitPreview(ctx) {
  const hp = state.hitPreview;
  const fr = (state.clip?.frames || [])[state.cel];
  if (!hp || !hp.box || !fr) return;
  if (hp.fid !== state.fid || hp.clipId !== state.clipId || hp.kind !== state.kind || hp.id !== fr.id) return;
  ctx.save();
  ctx.setLineDash([4, 3]);
  ctx.lineWidth = 1.5;
  ctx.font = "700 10px Segoe UI, sans-serif";
  [["core", "#d8f3ff", "NEW YOU"], ["front", "#ffd6dc", `NEW HIT +${hp.pad}%`]].forEach(([k, col, lab]) => {
    if (!Array.isArray(hp.box[k])) return;
    const r = liveGameBoxToRect(hp.box[k]);
    if (!r) return;
    ctx.strokeStyle = col;
    ctx.strokeRect(r.x, r.y, r.w, r.h);
    ctx.fillStyle = col;
    ctx.fillText(lab, r.x + 4, r.y + r.h - 5);
  });
  ctx.setLineDash([]);
  ctx.restore();
}

// Remeasure blue + red from the art as it is on disk now (after Scale / Move
// bakes land), with the Extend slider as looseness. scope: cel | move | character.
async function refreshHitAreasScoped(scope, opts = {}) {
  if (!state.fid || !state.clipId) { toast("Open a move first."); return; }
  if (hitRefreshBusy) return;
  const s = scope === "cel" || scope === "character" ? scope : "move";
  const pad = Number.isFinite(Number(opts.pad)) ? Number(opts.pad) : hitExtend();
  if (s === "character" && !opts.noConfirm) {
    const ok = window.confirm(`Refresh hit areas on EVERY move of this fighter at +${pad}% extend?\nBoxes you dragged by hand on other moves will be remeasured too. Ctrl+Z undoes it.`);
    if (!ok) return;
  }
  hitRefreshBusy = true;
  syncHitRefreshChrome();
  try {
    // Let any Scale / Move / Rotate edit finish writing pixels first.
    try { await waitXformCommits(); } catch (err) { console.warn(err); }
    try { applyDeferredXformLandings(); } catch (err) { console.warn(err); }
    if (typeof flushPendingCelXforms === "function") {
      try { await flushPendingCelXforms(); } catch (err) { console.warn(err); }
    }
    const fid = state.fid;
    const clipId = state.clipId;
    const kind = state.kind;
    const frames = state.clip?.frames || [];
    const body = { fighter: fid, clip: clipId, kind, pad };
    let n = frames.length;
    let histClips = historyClipsFor("move");
    if (s === "cel") {
      let indexes = Array.isArray(opts.indexes) && opts.indexes.length ? opts.indexes : null;
      if (!indexes) {
        const sel = selectedCelIds();
        indexes = sel.length > 1
          ? frames.map((f, i) => (sel.includes(f.id) ? i : -1)).filter((i) => i >= 0)
          : [state.cel];
      }
      body.indexes = indexes;
      n = indexes.length;
    } else if (s === "character") {
      body.scope = "fighter";
      histClips = fighterClipSlots();
    }
    if (!opts.quiet) toast(s === "character" ? `Measuring hit areas on every move (+${pad}%)...` : `Measuring hit areas from the art (+${pad}%)...`);
    const label = s === "character" ? "Refresh hit areas (all moves)" : s === "cel" ? "Refresh hit area (cel)" : "Refresh hit areas (move)";
    const res = await withHistory(label, () => api("/api/boxes/reset", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    }), { clips: histClips });
    // Cached clip JSON still has the old boxes.
    if (s === "character") state.clipCache = {};
    else if (state.clipCache) delete state.clipCache[clipCacheKey(fid, clipId, kind)];
    adoptClipResponse(res, fid, clipId, kind);
    patchOpenClipBoxes(fid, clipId, kind, res);
    if (s !== "cel" && res && (res.frames || (res.clip && res.clip.frames))) {
      markAutofitSeen(fid, clipId, kind, res.frames || res.clip.frames);
    }
    state.hitPreview = null;
    state.boxes.on = true;
    if ($("show-boxes")) $("show-boxes").checked = true;
    syncRangeHud();
    draw();
    if (typeof afterClip === "function") afterClip(false, { keepRev: true });
    if (opts.quiet) {
      // Quiet auto fit (Extend let-go): no toast.
    } else if (s === "character") {
      const rows = Array.isArray(res?.refreshed) ? res.refreshed : [];
      const bad = rows.filter((r) => r.error).length;
      toast(`Hit areas refreshed on ${rows.length - bad} move${rows.length - bad === 1 ? "" : "s"} at +${pad}%${bad ? ` (${bad} skipped)` : ""}. Push to send them to Versus.`, true);
    } else {
      toast(`Hit areas refreshed on ${n} cel${n === 1 ? "" : "s"} at +${pad}%. Push to send them to Versus.`, true);
    }
  } catch (err) {
    toast(err.message || String(err));
  } finally {
    hitRefreshBusy = false;
    syncHitRefreshChrome();
  }
}

// ---- AUTO fit You + hit from the art ---------------------------------------
// Any edit that rewrites cel pixels (Scale / Move / Rotate / Warp bakes through
// postXformBake, Match head height, Size lock) re-measures blue YOU (core) and
// red HIT (front) from the new pixels at the current Extend %, quietly. Runs
// inside the same history step as the art edit, so one Ctrl+Z undoes both.
// Hand-dragged (authored) boxes on those cels are re-fit too - the art moved.
async function autoFitBoxesFromArt(o = {}) {
  const fid = o.fid || state.fid;
  if (!fid) return null;
  const pad = hitExtend();
  const post = (body) => api("/api/boxes/reset", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const openKind = o.kind || "clip";
  let out = null;
  try {
    if (o.fighterWide) {
      const body = { fighter: fid, kind: openKind, pad, scope: "fighter" };
      if (o.clip) body.clip = o.clip;
      out = await post(body);
      state.clipCache = {};
    } else if (Array.isArray(o.clips) && o.clips.length) {
      for (const row of o.clips) {
        if (!row || !row.id) continue;
        const k = row.kind || "clip";
        const r = await post({ fighter: fid, clip: row.id, kind: k, pad });
        if (state.clipCache) delete state.clipCache[clipCacheKey(fid, row.id, k)];
        if (String(row.id) === String(o.clip) && k === openKind) out = r;
      }
    } else if (o.clip) {
      const body = { fighter: fid, clip: o.clip, kind: openKind, pad };
      if (Array.isArray(o.ids) && o.ids.length) {
        const frames = Array.isArray(o.frames) ? o.frames : [];
        const want = new Set(o.ids.map(String));
        const idx = frames.map((f, i) => (want.has(String(f.id)) ? i : -1)).filter((i) => i >= 0);
        if (!idx.length) return null;
        body.indexes = idx;
      }
      out = await post(body);
      if (state.clipCache) delete state.clipCache[clipCacheKey(fid, o.clip, openKind)];
    }
  } catch (err) {
    console.warn("auto hit-box fit failed", err);
    try { toast(`You + hit did not re-fit to the new art: ${err.message || err}. Use Refresh hit areas.`); } catch {}
    return null;
  }
  if (out && state.fid === fid && String(state.clipId) === String(o.clip)) state.hitPreview = null;
  const outFrames = out && (out.frames || (out.clip && out.clip.frames));
  if (Array.isArray(outFrames) && o.clip) markAutofitSeen(fid, o.clip, openKind, outFrames);
  return out && (out.frames || (out.clip && out.clip.frames)) ? out : null;
}

// ---- AUTO fit on OPEN (current art, no fake edit needed) -------------------
// Opening / switching to a move quietly re-measures blue YOU + red HIT from the
// draft pixels as they are NOW at the current Extend %. Each move remembers the
// art + Extend it was last fitted at (this browser), so re-opening a move or
// clicking cels never re-fits; it only fits again when the art or Extend changed.
// Boxes you dragged by hand stay put until the art itself changes. The server's
// "soft" mode only writes when a box really moves, so moves that already fit are
// not marked changed. One Ctrl+Z undoes an open-fit that did change boxes.
const AUTOFIT_SEEN_KEY = "studio.autofitSeen.v1";
// Bump when the server-side You + hit measure changes (fxrange1: HIT now
// includes where the move's _sig / _plate FX sits and how far it reaches), so
// moves fitted by the old measure re-fit once on open. Hand-dragged moves stay.
// fxrange4 (kumba_fx_hit_sync_20261029): FX moves pad red HIT ~10% outside the
// sprite + FX bounds and re-sync whenever the FX size / placement changes.
// fxrange5 (studio_live_areas_20261029): areas refresh live, no Range toggle.
const AUTOFIT_MEASURE_VER = "fxrange5";
let autofitSeenCache = null;
const autofitFighterSwept = new Set();

function autofitSeenAll() {
  if (autofitSeenCache) return autofitSeenCache;
  try { autofitSeenCache = JSON.parse(localStorage.getItem(AUTOFIT_SEEN_KEY) || "{}") || {}; } catch { autofitSeenCache = {}; }
  return autofitSeenCache;
}

function autofitKey(fid, clip, kind) {
  return `${fid}/${kind || "clip"}/${clip}`;
}

function autofitArtSig(frames) {
  const rows = Array.isArray(frames) ? frames : [];
  const str = rows.map((f) => String((f && (f.url || f.id)) || "")).join("|");
  let h = 0x811c9dc5;
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return `${rows.length}:${h.toString(36)}`;
}

// Fingerprint of the move's _sig / _plate FX (size, pin, frames) from the server
// (clip payload fx_sig). When it changes, the move's hit area re-syncs on open.
function autofitFxSig(fid, clip, kind) {
  if ((kind || "clip") !== "clip" || !state.clip) return "";
  if (state.fid !== fid || String(state.clipId) !== String(clip)) return null;
  return String(state.clip.fx_sig || "");
}

function markAutofitSeen(fid, clip, kind, frames, hand = false) {
  if (!fid || !clip || !Array.isArray(frames)) return;
  const all = autofitSeenAll();
  const prev = all[autofitKey(fid, clip, kind)];
  const fxs = autofitFxSig(fid, clip, kind);
  all[autofitKey(fid, clip, kind)] = { art: autofitArtSig(frames), pad: hitExtend(), hand: !!hand, mv: AUTOFIT_MEASURE_VER,
    fx: fxs === null ? (prev && prev.fx) || "" : fxs };
  try { localStorage.setItem(AUTOFIT_SEEN_KEY, JSON.stringify(all)); } catch {}
}

function autofitNeeded(fid, clip, kind, frames) {
  const e = autofitSeenAll()[autofitKey(fid, clip, kind)];
  if (!e) return true;
  if (e.art !== autofitArtSig(frames)) return true;
  // The move's FX moved / resized / was re-pushed: its hit area follows (even
  // when the boxes were dragged by hand - the reach itself changed).
  const fxs = autofitFxSig(fid, clip, kind);
  if (fxs !== null && fxs !== String(e.fx || "")) return true;
  if (e.hand) return false;
  return Number(e.pad) !== hitExtend() || e.mv !== AUTOFIT_MEASURE_VER;
}

function handLockedMoves(fid) {
  const all = autofitSeenAll();
  const pre = `${fid}/`;
  return Object.keys(all).filter((k) => k.startsWith(pre) && all[k] && all[k].hand).map((k) => k.slice(pre.length));
}

// Swap new boxes into the open move without rebuilding the timeline (keeps the
// timeline scroll, the cel you are on, and any live preview exactly as they are).
function patchOpenClipBoxes(fid, clip, kind, res) {
  const rows = res && (res.frames || (res.clip && res.clip.frames));
  if (!Array.isArray(rows) || !clipTargetMatches(fid, clip, kind) || !state.clip) return false;
  const byId = new Map(rows.map((r) => [String(r.id), r]));
  (state.clip.frames || []).forEach((fr) => {
    const r = byId.get(String(fr.id));
    if (r) fr.box = r.box;
  });
  if (res.fit_changed) state.clip.dirty = true;
  try { rememberClipCache(fid, clip, kind, state.clip); } catch {}
  state.hitPreview = null;
  try { paintPushButtons(); } catch {}
  syncRangeHud();
  draw();
  return true;
}

function autoFitOnOpen(fid, clip, kind) {
  if (!fid || !clip || !state.clip) return;
  // studio_live_areas_20261029: every fighter's moves are re-fit from their
  // CURRENT art + FX the first time one of its moves opens (was: only when the
  // Range checkbox was ticked on).
  autoFitFighterOnce(fid);
  const k = kind || "clip";
  const frames0 = state.clip.frames || [];
  if (!frames0.length) return;
  // Moves that only live in the game have no draft pixels to measure - unless
  // the move has FX: then the game hit area still follows the FX (fx-hit-sync).
  const hasFx = k === "clip" && !!state.clip.fx_sig;
  if (!hasFx && !state.clip.draft && !frames0.some((f) => f && f.draft)) return;
  if (!autofitNeeded(fid, clip, k, frames0)) return;
  enqueueClipWork(async () => {
    // Moved on / busy: it fits next time that move is opened.
    if (!clipTargetMatches(fid, clip, k) || hitRefreshBusy || clipBakeBusy) return;
    const frames = state.clip?.frames || [];
    if (!frames.length || !autofitNeeded(fid, clip, k, frames)) return;
    const body = { fighter: fid, clip, kind: k, pad: hitExtend(), soft: true };
    const post = (b) => api("/api/boxes/reset", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(b),
    });
    let res = null;
    if (hasFx) {
      // FX move: re-fit red HIT from the FX's current size / pin (draft + game).
      try {
        res = await withHistory("Sync hit area to FX (opened move)", () => api("/api/fx-hit-sync", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ fighter: fid, clip, pad: hitExtend() }),
        }), { clips: [{ id: clip, kind: k }] });
      } catch (err) {
        console.warn("open fx hit sync failed", err);
        return;
      }
      if (state.clipCache) delete state.clipCache[clipCacheKey(fid, clip, k)];
      const rowsFx = res && res.frames;
      if (!Array.isArray(rowsFx)) return;
      if (clipTargetMatches(fid, clip, k) && state.clip && res.fx_sig != null) state.clip.fx_sig = res.fx_sig;
      markAutofitSeen(fid, clip, k, rowsFx);
      patchOpenClipBoxes(fid, clip, k, res);
      return;
    }
    try {
      const probe = await post({ ...body, dry: true });
      if (probe && probe.fit_changed === 0) {
        markAutofitSeen(fid, clip, k, frames);
        return;
      }
      if (!clipTargetMatches(fid, clip, k)) return;
      res = await withHistory("Auto-fit You + hit (opened move)", () => post(body), { clips: [{ id: clip, kind: k }] });
    } catch (err) {
      console.warn("open auto-fit failed", err);
      return;
    }
    if (state.clipCache) delete state.clipCache[clipCacheKey(fid, clip, k)];
    const rows = res && (res.frames || (res.clip && res.clip.frames));
    if (!Array.isArray(rows)) return;
    markAutofitSeen(fid, clip, k, rows);
    patchOpenClipBoxes(fid, clip, k, res);
  }).catch(() => {});
}

// First time Range / boxes goes ON for a fighter this session: quietly fit
// every move of that fighter from its current art (soft: only moves whose boxes
// actually change are touched; hand-dragged moves are skipped).
function autoFitFighterOnce(fid) {
  if (!fid || autofitFighterSwept.has(fid)) return;
  autofitFighterSwept.add(fid);
  enqueueClipWork(async () => {
    if (state.fid !== fid || hitRefreshBusy) { autofitFighterSwept.delete(fid); return; }
    const clip = state.clipId;
    const kind = state.kind || "clip";
    const body = { fighter: fid, kind, pad: hitExtend(), scope: "fighter", soft: true, skip: handLockedMoves(fid) };
    if (clip) body.clip = clip;
    try {
      const res = await api("/api/boxes/reset", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      state.clipCache = {};
      const rows = res && res.frames;
      if (clip && Array.isArray(rows)) {
        const cur = (res.refreshed || []).find((r) => String(r.id) === String(clip) && (r.kind || "clip") === kind);
        if (cur && !cur.skipped) markAutofitSeen(fid, clip, kind, rows);
        patchOpenClipBoxes(fid, clip, kind, { ...res, fit_changed: cur ? cur.changed : 0 });
      }
    } catch (err) {
      console.warn("fighter auto-fit failed", err);
      autofitFighterSwept.delete(fid);
    }
  }).catch(() => {});
}

// ---- LIVE areas (studio_live_areas_20261029) -------------------------------
// Blue YOU + red HIT (+ the move's FX reach) stay current by themselves - no
// Range checkbox needed. The open move is re-checked against the server every
// few seconds and whenever the tab / window comes back, so FX size / pin / pose
// changes made anywhere (FX view, another tab, a regen / import, a push) show up
// and re-fit on their own. Only boxes are swapped; art reloads stay with the
// art paths. Never runs mid-drag / mid-bake, and never over an unsaved box drag.
const LIVE_AREAS_MS = 2500;
let liveAreasBusy = false;
let liveAreasLast = 0;
let liveAreasHold = 0;
let liveAreasHiddenAt = 0;

function liveBoxesSig(frames) {
  return JSON.stringify((frames || []).map((f) => (f && f.box) || null));
}

function liveAreasIdle() {
  if (!state.fid || !state.clipId || !state.clip || state.cam?.on) return false;
  if (hitRefreshBusy || clipBakeBusy || state.boxes?.drag || state.boxes?.dummyDrag || state.xform?.drag) return false;
  if (window.fxPin && (window.fxPin.drag || window.fxPin.dirty)) return false;
  if (Date.now() < liveAreasHold) return false;
  try { if (liveArtXformActive()) return false; } catch {}
  return true;
}

async function liveAreasCheck(force = false) {
  if (liveAreasBusy || document.visibilityState === "hidden") return;
  const now = Date.now();
  if (!force && now - liveAreasLast < LIVE_AREAS_MS - 250) return;
  if (!liveAreasIdle()) return;
  liveAreasLast = now;
  liveAreasBusy = true;
  const fid = state.fid, clip = state.clipId, kind = state.kind || "clip";
  const localBefore = liveBoxesSig(state.clip.frames);
  try {
    const live = await api(`/api/areas/${fid}/${clip}?kind=${kind}`);
    if (!live || !clipTargetMatches(fid, clip, kind) || !state.clip || !liveAreasIdle()) return;
    const cur = state.clip.frames || [];
    if (liveBoxesSig(cur) !== localBefore) return; // edited while we asked
    const rows = Array.isArray(live.frames) ? live.frames : [];
    // New pixels on disk: the art paths reload those; just re-fit on open later.
    if (autofitArtSig(rows) !== autofitArtSig(cur)) return;
    let fxMoved = false;
    if (kind === "clip" && live.fx_sig != null && String(live.fx_sig) !== String(state.clip.fx_sig || "")) {
      state.clip.fx_sig = live.fx_sig;
      fxMoved = true;
    }
    if (liveBoxesSig(rows) !== liveBoxesSig(cur)) {
      patchOpenClipBoxes(fid, clip, kind, { frames: rows });
    } else if (fxMoved) {
      try { rememberClipCache(fid, clip, kind, state.clip); } catch {}
    }
    // FX moved / resized / art changed since the last fit: re-fit now (soft).
    autoFitOnOpen(fid, clip, kind);
  } catch {
    /* server busy / restarting: next tick tries again */
  } finally {
    liveAreasBusy = false;
  }
}

function bindLiveAreas() {
  setInterval(() => { liveAreasCheck(false).catch(() => {}); }, LIVE_AREAS_MS);
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "hidden") { liveAreasHiddenAt = Date.now(); return; }
    // Back after a while: other moves may have changed too - sweep the fighter.
    if (liveAreasHiddenAt && Date.now() - liveAreasHiddenAt > 15000 && state.fid) {
      autofitFighterSwept.delete(state.fid);
      autoFitFighterOnce(state.fid);
    }
    liveAreasCheck(true).catch(() => {});
  });
  window.addEventListener("focus", () => { liveAreasCheck(true).catch(() => {}); });
}

function syncRangeHud() {
  const el = $("range-hud");
  const pill = $("range-pill");
  if (!el) return;
  const frames = state.clip?.frames || [];
  const show = !!(state.boxes?.on && !state.cam.on && frames.length);
  const min = !!state.boxes.hudMin;
  if (pill) pill.hidden = !show || !min;
  el.hidden = !show || min;
  if (!show) return;
  const v = evalCelRange(state.cel);
  el.classList.toggle("connect", v.kind === "hit");
  el.classList.toggle("whiff", v.kind === "whiff");
  if (pill) {
    pill.textContent = rangePillLetter(v);
    pill.classList.toggle("connect", v.kind === "hit");
    pill.classList.toggle("whiff", v.kind === "whiff");
    pill.title = `${v.text} · ${dummyGap()}px — open range tools`;
  }
  const short = v.kind === "hit" ? "HIT" : v.kind === "whiff" ? "MISS" : v.kind === "soon" ? "WAIT" : v.kind === "late" ? "LATE" : "Range";
  if ($("range-status")) $("range-status").textContent = short;
  const coach = $("range-coach");
  const strip = $("range-frames");
  if (coach) coach.textContent = v.text;
  if (strip) strip.textContent = clipRangeSummary();
  const sl = $("dummy-gap");
  const lab = $("dummy-gap-v");
  if (sl && document.activeElement !== sl) sl.value = String(dummyGap());
  if (lab) lab.textContent = String(dummyGap());
  const phase = frames[state.cel]?.phase || "";
  document.querySelectorAll("[data-range-phase]").forEach((btn) => {
    btn.classList.toggle("on", btn.dataset.rangePhase === phase);
  });
}

function syncRangeChips() {
  document.querySelectorAll("#frames .cel-range").forEach((el) => {
    const i = Number(el.dataset.range);
    const v = evalCelRange(i);
    const cls = v.kind === "hit" ? "hit" : v.kind === "whiff" ? "miss" : v.kind === "soon" ? "soon" : v.kind === "late" ? "late" : "idle";
    const text = v.kind === "hit" ? "HIT" : v.kind === "whiff" ? "MISS" : v.kind === "soon" ? "WAIT" : v.kind === "late" ? "LATE" : "—";
    el.className = `cel-range ${cls}`;
    el.textContent = text;
  });
}

function paintDummyBody(ctx, verdict) {
  const r = dummyBodyRect();
  if (!r || !state.boxes?.on || state.cam.on) return;
  const hit = verdict?.kind === "hit";
  const miss = verdict?.kind === "whiff";
  ctx.save();
  ctx.fillStyle = hit ? "rgba(125,255,154,0.12)" : miss ? "rgba(255,138,160,0.10)" : "rgba(255, 196, 90, 0.10)";
  ctx.strokeStyle = hit ? "#7dff9a" : miss ? "#ff8aa0" : "rgba(255, 196, 90, 0.95)";
  ctx.setLineDash([5, 4]);
  ctx.lineWidth = 2;
  ctx.fillRect(r.x, r.y, r.w, r.h);
  ctx.strokeRect(r.x, r.y, r.w, r.h);
  ctx.setLineDash([]);
  ctx.font = "700 11px Segoe UI, sans-serif";
  ctx.fillStyle = hit ? "#7dff9a" : miss ? "#ff8aa0" : "rgba(255, 220, 140, 0.95)";
  ctx.fillText(hit ? "OPPONENT · HIT" : miss ? "OPPONENT · MISS" : "OPPONENT · drag", r.x + 4, Math.max(14, r.y + 14));
  ctx.restore();
}

function paintGrabReach(ctx) {
  if (!isGrabMove() || !state.boxes?.on) return;
  const x = grabReachLineX();
  const origin = state.clip?.origin || [256, 430];
  ctx.save();
  ctx.strokeStyle = dummyGap() <= GAME_RANGE.grab ? "rgba(125,255,154,0.7)" : "rgba(255,138,160,0.7)";
  ctx.setLineDash([3, 5]);
  ctx.beginPath();
  ctx.moveTo(x, 24);
  ctx.lineTo(x, origin[1]);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.font = "700 10px Segoe UI, sans-serif";
  ctx.fillStyle = dummyGap() <= GAME_RANGE.grab ? "#7dff9a" : "#ff8aa0";
  ctx.fillText(`throw max ${GAME_RANGE.grab}`, x + 4, 36);
  ctx.restore();
}

function paintProjLane(ctx) {
  if (!isThrownMove() || !state.boxes?.on) return;
  const r = projLaneRect();
  ctx.save();
  ctx.fillStyle = "rgba(255, 164, 72, 0.10)";
  ctx.strokeStyle = "rgba(255, 164, 72, 0.85)";
  ctx.setLineDash([6, 4]);
  ctx.lineWidth = 2;
  ctx.fillRect(r.x, r.y, r.w, r.h);
  ctx.strokeRect(r.x, r.y, r.w, r.h);
  ctx.setLineDash([]);
  ctx.font = "700 11px Segoe UI, sans-serif";
  ctx.fillStyle = "rgba(255, 196, 120, 0.95)";
  ctx.fillText("THROWN · flies this lane", r.x + 6, Math.max(16, r.y + 14));
  ctx.restore();
}

function paintHitStamp(ctx, rect, verdict) {
  if (!rect || !verdict || verdict.kind === "wait") return;
  const label = verdict.kind === "hit" ? "HIT" : verdict.kind === "whiff" ? "MISS" : verdict.kind === "soon" ? "WAIT" : verdict.kind === "late" ? "LATE" : "";
  if (!label) return;
  const col = verdict.kind === "hit" ? "#7dff9a" : verdict.kind === "whiff" ? "#ff8aa0" : "#ffe08a";
  ctx.save();
  ctx.font = "800 22px Segoe UI, sans-serif";
  ctx.fillStyle = col;
  ctx.strokeStyle = "rgba(0,0,0,0.65)";
  ctx.lineWidth = 4;
  const x = rect.x + 8;
  const y = Math.max(28, rect.y - 8);
  ctx.strokeText(label, x, y);
  ctx.fillText(label, x, y);
  ctx.restore();
}

function paintHitBoxes(ctx) {
  if (!state.boxes?.on || state.cam.on) return;
  const frames = state.clip?.frames || [];
  if (!frames.length) {
    syncRangeHud();
    return;
  }
  const box = currentHitBox();
  const phase = frames[state.cel]?.phase || "";
  const hitting = phase === "active" && !isThrownMove() && !isGrabMove();
  const body = liveGameBoxToRect(box.core);
  const attack = liveGameBoxToRect(box.front);
  const verdict = evalCelRange(state.cel);
  const attackLabel = isThrownMove()
    ? (hitting || phase === "active" ? "LEAVES HAND" : "NOT THROWN YET")
    : isGrabMove()
      ? (phase === "active" ? "GRAB NOW" : "GRAB · wait")
      : (phase === "active" ? "HITS HERE" : phase === "startup" ? "NOT YET" : phase === "recovery" ? "ENDED" : "HITS HERE");
  const layers = [
    { key: "core", rect: body, fill: "rgba(78,196,255,0.16)", stroke: "#4ec4ff", label: "YOU", live: true },
    { key: "front", rect: attack, fill: hitting ? "rgba(232,74,95,0.22)" : "rgba(232,74,95,0.07)", stroke: hitting ? "#e84a5f" : "rgba(232,74,95,0.45)", label: attackLabel, live: hitting },
  ];
  ctx.save();
  if (state.flip) {
    ctx.translate(workCanvas(), 0);
    ctx.scale(-1, 1);
  }
  for (const layer of layers) {
    const r = layer.rect;
    ctx.fillStyle = layer.fill;
    ctx.strokeStyle = layer.stroke;
    ctx.lineWidth = layer.live ? 2.5 : 1.5;
    if (!layer.live) ctx.setLineDash([6, 4]);
    ctx.fillRect(r.x, r.y, r.w, r.h);
    ctx.strokeRect(r.x, r.y, r.w, r.h);
    ctx.setLineDash([]);
    const hs = 7;
    const pts = [
      [r.x, r.y], [r.x + r.w, r.y], [r.x, r.y + r.h], [r.x + r.w, r.y + r.h],
      [r.x + r.w / 2, r.y], [r.x + r.w / 2, r.y + r.h], [r.x, r.y + r.h / 2], [r.x + r.w, r.y + r.h / 2],
    ];
    ctx.fillStyle = layer.stroke;
    pts.forEach(([hx, hy]) => ctx.fillRect(hx - hs / 2, hy - hs / 2, hs, hs));
    ctx.font = "700 11px Segoe UI, sans-serif";
    ctx.fillText(layer.label, r.x + 4, r.y + 14);
  }
  paintHitPreview(ctx);
  ctx.restore();
  paintProjLane(ctx);
  paintGrabReach(ctx);
  paintDummyBody(ctx, verdict);
  paintHitStamp(ctx, dummyBodyRect() || flipRect(attack), verdict);
  syncRangeHud();
  syncRangeChips();
}

function paintGhost(ctx) {
  const g = state.ghost;
  if (!g.fid || state.cam.on) return;
  const frames = g.clip?.frames || [];
  if (!frames.length) return;
  const fr = frames[Math.min(Number(g.cel || 0), frames.length - 1)];
  const img = cachedFrame(g.cache, fr);
  if (!img) {
    loadGhostFrame(fr);
    return;
  }
  const dummy = !!(state.boxes && state.boxes.dummy);
  const gap = dummy ? dummyGap() : 0;
  ctx.save();
  ctx.globalAlpha = Number(g.opacity || 0.42);
  if (dummy) {
    const origin = state.clip?.origin || [256, 430];
    const shift = state.flip ? -gap : gap;
    ctx.translate(shift, 0);
    if (!state.flip) {
      ctx.translate(origin[0], 0);
      ctx.scale(-1, 1);
      ctx.translate(-origin[0], 0);
    }
  } else if (state.flip) {
    ctx.translate(workCanvas(), 0);
    ctx.scale(-1, 1);
  }
  ctx.drawImage(g.silhouette !== false ? ghostTint(img) : img, 0, 0);
  ctx.restore();
  const name = g.fighter?.name || g.fid;
  const clip = g.clip?.slot?.label || g.clipId;
  ctx.save();
  ctx.font = "600 11px Segoe UI, sans-serif";
  ctx.fillStyle = "rgba(78,196,255,0.85)";
  const spd = Number(g.clip?.speed || 1);
  ctx.fillText(`Ghost · ${name} · ${clip} · ${g.cel + 1}/${frames.length} · ${spd.toFixed(2)}×`, 10, workCanvas() - 12);
  ctx.restore();
}

function contentCenter(img) {
  const b = img ? (img._box || alphaBBox(img)) : { x: 256, y: 256, w: 0, h: 0 };
  return { x: b.x + (b.w || 0) / 2, y: b.y + (b.h || 0) / 2 };
}

function warpCorners(b, w) {
  const warp = w || liveWarp();
  return {
    nw: { x: b.x + warp.nw.x, y: b.y + warp.nw.y },
    ne: { x: b.x + b.w + warp.ne.x, y: b.y + warp.ne.y },
    se: { x: b.x + b.w + warp.se.x, y: b.y + b.h + warp.se.y },
    sw: { x: b.x + warp.sw.x, y: b.y + b.h + warp.sw.y },
  };
}

function bilinearPoint(nw, ne, se, sw, u, v) {
  const topx = nw.x + (ne.x - nw.x) * u;
  const topy = nw.y + (ne.y - nw.y) * u;
  const botx = sw.x + (se.x - sw.x) * u;
  const boty = sw.y + (se.y - sw.y) * u;
  return { x: topx + (botx - topx) * v, y: topy + (boty - topy) * v };
}

function warpLocalPoint(x, y, img) {
  const w = liveWarp();
  if (!warpActive(w)) return { x, y };
  const b = alphaBBox(img);
  const u = b.w ? (x - b.x) / b.w : 0;
  const v = b.h ? (y - b.y) / b.h : 0;
  const q = warpCorners(b, w);
  return bilinearPoint(q.nw, q.ne, q.se, q.sw, u, v);
}

function sampleNearest(data, w, h, x, y) {
  const ix = Math.round(x);
  const iy = Math.round(y);
  if (ix < 0 || iy < 0 || ix >= w || iy >= h) return [0, 0, 0, 0];
  const i = (iy * w + ix) * 4;
  return [data[i], data[i + 1], data[i + 2], data[i + 3]];
}

function renderWarp(src, w, box) {
  const C = workCanvas();
  const c = document.createElement("canvas");
  c.width = C;
  c.height = C;
  const ctx = c.getContext("2d", { willReadFrequently: true });
  if (!src || !box?.w || !box?.h || !warpActive(w)) {
    if (src) ctx.drawImage(src, 0, 0);
    return c;
  }
  const sctx = src.getContext ? src.getContext("2d", { willReadFrequently: true }) : null;
  if (!sctx) {
    ctx.drawImage(src, 0, 0);
    return c;
  }
  const srcData = sctx.getImageData(0, 0, C, C).data;
  const dest = ctx.createImageData(C, C);
  const out = dest.data;
  const q = warpCorners(box, w);
  const xs = [q.nw.x, q.ne.x, q.se.x, q.sw.x];
  const ys = [q.nw.y, q.ne.y, q.se.y, q.sw.y];
  const minX = Math.max(0, Math.floor(Math.min(...xs) - 1));
  const maxX = Math.min(C - 1, Math.ceil(Math.max(...xs) + 1));
  const minY = Math.max(0, Math.floor(Math.min(...ys) - 1));
  const maxY = Math.min(C - 1, Math.ceil(Math.max(...ys) + 1));
  const ax = q.nw.x, ay = q.nw.y;
  const bx = q.ne.x - q.nw.x, by = q.ne.y - q.nw.y;
  const cx = q.sw.x - q.nw.x, cy = q.sw.y - q.nw.y;
  const dx = q.nw.x - q.ne.x - q.sw.x + q.se.x;
  const dy = q.nw.y - q.ne.y - q.sw.y + q.se.y;
  for (let y = minY; y <= maxY; y++) {
    for (let x = minX; x <= maxX; x++) {
      const hx = x + 0.5 - ax;
      const hy = y + 0.5 - ay;
      let u = 0;
      let v = 0;
      const k2 = dx * cy - dy * cx;
      const k1 = bx * cy - by * cx + hx * dy - hy * dx;
      const k0 = hx * by - hy * bx;
      if (Math.abs(k2) < 1e-6) {
        v = Math.abs(k1) < 1e-6 ? 0 : -k0 / k1;
        const den = bx + dx * v;
        u = Math.abs(den) < 1e-6 ? 0 : (hx - cx * v) / den;
      } else {
        const disc = k1 * k1 - 4 * k2 * k0;
        if (disc < 0) continue;
        const root = Math.sqrt(disc);
        const v1 = (-k1 + root) / (2 * k2);
        const v2 = (-k1 - root) / (2 * k2);
        v = (v1 >= -0.02 && v1 <= 1.02) ? v1 : v2;
        const den = bx + dx * v;
        u = Math.abs(den) < 1e-6 ? 0 : (hx - cx * v) / den;
      }
      if (u < -0.01 || v < -0.01 || u > 1.01 || v > 1.01) continue;
      u = Math.max(0, Math.min(1, u));
      v = Math.max(0, Math.min(1, v));
      const sx = box.x + u * box.w;
      const sy = box.y + v * box.h;
      const pix = sampleNearest(srcData, C, C, sx, sy);
      const i = (y * C + x) * 4;
      out[i] = pix[0];
      out[i + 1] = pix[1];
      out[i + 2] = pix[2];
      out[i + 3] = pix[3];
    }
  }
  ctx.putImageData(dest, 0, 0);
  return c;
}

function warpedFrame(img) {
  const graded = gradeFrame(img);
  const w = liveWarp();
  if (!warpActive(w)) return graded;
  const key = JSON.stringify([w, hueSettings()]);
  if (img._warpKey === key && img._warpCanvas) return img._warpCanvas;
  img._warpCanvas = renderWarp(graded, w, alphaBBox(img));
  img._warpKey = key;
  return img._warpCanvas;
}

function paintCel(ctx, img, flip) {
  const origin = state.clip?.origin || [256, 430];
  const s = liveScale();
  const rot = Number(state.celRotate || 0) * Math.PI / 180;
  const mx = Number(state.celMove?.x || 0);
  const my = Number(state.celMove?.y || 0);
  const piv = contentCenter(img);
  ctx.save();
  // Smooth scale preview so lines stay clean (matches LANCZOS bake).
  ctx.imageSmoothingEnabled = true;
  if ("imageSmoothingQuality" in ctx) ctx.imageSmoothingQuality = "high";
  if (flip) { ctx.translate(workCanvas(), 0); ctx.scale(-1, 1); }
  ctx.translate(mx, my);
  ctx.translate(origin[0], origin[1]);
  if (Math.abs(s.x - 1) > 0.001 || Math.abs(s.y - 1) > 0.001) ctx.scale(s.x, s.y);
  ctx.translate(-origin[0], -origin[1]);
  ctx.translate(piv.x, piv.y);
  if (Math.abs(rot) > 0.0001) ctx.rotate(rot);
  ctx.translate(-piv.x, -piv.y);
  ctx.drawImage(warpedFrame(img), 0, 0);
  ctx.restore();
}

function alphaBBox(c) {
  if (c._bbox) return c._bbox;
  const ctx = c.getContext("2d", { willReadFrequently: true });
  const w = c.width, h = c.height;
  const data = ctx.getImageData(0, 0, w, h).data;
  let minx = w, miny = h, maxx = 0, maxy = 0, hit = false;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      if (data[(y * w + x) * 4 + 3] > 20) {
        hit = true;
        if (x < minx) minx = x;
        if (y < miny) miny = y;
        if (x > maxx) maxx = x;
        if (y > maxy) maxy = y;
      }
    }
  }
  c._bbox = hit ? { x: minx, y: miny, w: maxx - minx + 1, h: maxy - miny + 1 } : { x: 196, y: 196, w: 120, h: 120 };
  return c._bbox;
}

function xformPoint(x, y, img) {
  const origin = state.clip?.origin || [256, 430];
  const s = liveScale();
  const a = Number(state.celRotate || 0) * Math.PI / 180;
  const mx = Number(state.celMove?.x || 0);
  const my = Number(state.celMove?.y || 0);
  const piv = contentCenter(img);
  const local = warpLocalPoint(x, y, img);
  const c = Math.cos(a), sn = Math.sin(a);
  let px = piv.x + (local.x - piv.x) * c - (local.y - piv.y) * sn;
  let py = piv.y + (local.x - piv.x) * sn + (local.y - piv.y) * c;
  px = origin[0] + (px - origin[0]) * s.x + mx;
  py = origin[1] + (py - origin[1]) * s.y + my;
  if (state.flip) px = workCanvas() - px;
  return { x: px, y: py };
}

function unxformPoint(pt, img, xf) {
  const origin = state.clip?.origin || [256, 430];
  const sx = Number(xf.scaleX ?? xf.scale ?? 1) || 1;
  const sy = Number(xf.scaleY ?? xf.scale ?? 1) || 1;
  const a = Number(xf.rotate || 0) * Math.PI / 180;
  const mx = Number(xf.move?.x || 0);
  const my = Number(xf.move?.y || 0);
  const piv = contentCenter(img);
  let px = pt.x, py = pt.y;
  if (state.flip) px = workCanvas() - px;
  px = origin[0] + (px - mx - origin[0]) / sx;
  py = origin[1] + (py - my - origin[1]) / sy;
  const c = Math.cos(-a), sn = Math.sin(-a);
  return {
    x: piv.x + (px - piv.x) * c - (py - piv.y) * sn,
    y: piv.y + (px - piv.x) * sn + (py - piv.y) * c,
  };
}

function boxCorners(img) {
  const b = alphaBBox(img);
  return {
    nw: { x: b.x, y: b.y },
    ne: { x: b.x + b.w, y: b.y },
    se: { x: b.x + b.w, y: b.y + b.h },
    sw: { x: b.x, y: b.y + b.h },
  };
}

function scaledPivot(img) {
  const origin = state.clip?.origin || [256, 430];
  const s = liveScale();
  const mx = Number(state.celMove?.x || 0);
  const my = Number(state.celMove?.y || 0);
  const p = contentCenter(img);
  let x = origin[0] + (p.x - origin[0]) * s.x + mx;
  let y = origin[1] + (p.y - origin[1]) * s.y + my;
  if (state.flip) x = workCanvas() - x;
  return { x, y };
}

function xformBox(img) {
  const b = alphaBBox(img);
  const pts = [
    xformPoint(b.x, b.y, img),
    xformPoint(b.x + b.w, b.y, img),
    xformPoint(b.x + b.w, b.y + b.h, img),
    xformPoint(b.x, b.y + b.h, img),
  ];
  const midTop = xformPoint(b.x + b.w / 2, b.y, img);
  const midBot = xformPoint(b.x + b.w / 2, b.y + b.h, img);
  const vx = midTop.x - midBot.x, vy = midTop.y - midBot.y;
  const len = Math.hypot(vx, vy) || 1;
  const rot = { x: midTop.x + (vx / len) * 46, y: midTop.y + (vy / len) * 46 };
  return { pts, midTop, rot };
}

function pointInPoly(pt, pts) {
  let inside = false;
  for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) {
    const xi = pts[i].x, yi = pts[i].y, xj = pts[j].x, yj = pts[j].y;
    if (((yi > pt.y) !== (yj > pt.y)) && (pt.x < (xj - xi) * (pt.y - yi) / ((yj - yi) || 1e-6) + xi)) inside = !inside;
  }
  return inside;
}

function drawXform(ctx, img) {
  const box = xformBox(img);
  const clipOnly = clipModeOn();
  const warpOn = warpModeOn();
  ctx.save();
  ctx.strokeStyle = warpOn ? "#ff9a4a" : clipOnly ? "#edc261" : "#4ec4ff";
  ctx.lineWidth = clipOnly || warpOn ? 2.6 : 1.5;
  ctx.beginPath();
  ctx.moveTo(box.pts[0].x, box.pts[0].y);
  box.pts.forEach((p, i) => { if (i) ctx.lineTo(p.x, p.y); });
  ctx.closePath();
  ctx.stroke();
  if (!warpOn) {
    ctx.beginPath();
    ctx.moveTo(box.midTop.x, box.midTop.y);
    ctx.lineTo(box.rot.x, box.rot.y);
    ctx.stroke();
  }
  ctx.fillStyle = warpOn ? "#ff9a4a" : clipOnly ? "#edc261" : "#fff0b8";
  box.pts.forEach((p) => {
    if (warpOn) {
      ctx.beginPath();
      ctx.moveTo(p.x, p.y - 7);
      ctx.lineTo(p.x + 7, p.y);
      ctx.lineTo(p.x, p.y + 7);
      ctx.lineTo(p.x - 7, p.y);
      ctx.closePath();
      ctx.fill();
    } else {
      ctx.fillRect(p.x - 5, p.y - 5, 10, 10);
    }
  });
  if (warpOn) {
    const mids = [
      { x: (box.pts[0].x + box.pts[1].x) / 2, y: (box.pts[0].y + box.pts[1].y) / 2 },
      { x: (box.pts[1].x + box.pts[2].x) / 2, y: (box.pts[1].y + box.pts[2].y) / 2 },
      { x: (box.pts[2].x + box.pts[3].x) / 2, y: (box.pts[2].y + box.pts[3].y) / 2 },
      { x: (box.pts[3].x + box.pts[0].x) / 2, y: (box.pts[3].y + box.pts[0].y) / 2 },
    ];
    box.mids = mids;
    ctx.fillStyle = "#ffe08a";
    mids.forEach((p) => ctx.fillRect(p.x - 4, p.y - 4, 8, 8));
  } else {
    ctx.beginPath();
    ctx.arc(box.rot.x, box.rot.y, 10, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = clipOnly ? "#fff0b8" : "#edc261";
    ctx.lineWidth = 2;
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(box.rot.x, box.rot.y, 5, -0.8, 2.6);
    ctx.stroke();
  }
  ctx.restore();
  state.xform.box = box;
}

function placeXformHud() {
  const hud = $("xform-hud");
  if (!hud) return;
  const show = state.xform.on && !state.cam.on && state.xform.box;
  hud.hidden = !show;
  if (!show) return;
  const canvas = $("view");
  const r = canvas.getBoundingClientRect();
  const stage = $("stage").getBoundingClientRect();
  const box = state.xform.box;
  const xs = box.pts.map((p) => p.x);
  const ys = box.pts.map((p) => p.y);
  const C = workCanvas();
  const maxX = Math.max(...xs);
  const minY = Math.min(...ys);
  const left = r.left - stage.left + (maxX / C) * r.width + 12;
  const top = r.top - stage.top + (minY / C) * r.height;
  const w = hud.offsetWidth || 168;
  const h = hud.offsetHeight || 30;
  hud.style.left = `${Math.max(8, Math.min(left, stage.width - w - 8))}px`;
  hud.style.top = `${Math.max(8, Math.min(top, stage.height - h - 8))}px`;
  const tag = $("xform-clip-label");
  const clipOn = clipModeOn();
  if (tag) tag.hidden = !clipOn;
  const clipBtn = $("btn-xform-clip");
  if (clipBtn) clipBtn.classList.toggle("on", clipOn);
}

function currentCelImage() {
  const frames = state.clip?.frames || [];
  if (!frames.length) return null;
  const fr = frames[Math.min(state.cel, frames.length - 1)];
  return cachedFrame(state.cache, fr);
}

function xformHit(pt) {
  const box = state.xform.box;
  if (!box) return null;
  const near = (a, rad) => a && Math.hypot(pt.x - a.x, pt.y - a.y) <= rad;
  const names = ["nw", "ne", "se", "sw"];
  for (let i = 0; i < 4; i++) {
    if (near(box.pts[i], 13)) return names[i];
  }
  if (warpModeOn()) {
    const edges = ["n", "e", "s", "w"];
    const mids = box.mids || [
      { x: (box.pts[0].x + box.pts[1].x) / 2, y: (box.pts[0].y + box.pts[1].y) / 2 },
      { x: (box.pts[1].x + box.pts[2].x) / 2, y: (box.pts[1].y + box.pts[2].y) / 2 },
      { x: (box.pts[2].x + box.pts[3].x) / 2, y: (box.pts[2].y + box.pts[3].y) / 2 },
      { x: (box.pts[3].x + box.pts[0].x) / 2, y: (box.pts[3].y + box.pts[0].y) / 2 },
    ];
    for (let i = 0; i < 4; i++) {
      if (near(mids[i], 12)) return edges[i];
    }
  } else if (near(box.rot, 18)) {
    return "rotate";
  }
  if (pointInPoly(pt, box.pts)) return "move";
  return null;
}

function wrapDeg(deg) {
  let d = deg;
  while (d > 180) d -= 360;
  while (d < -180) d += 360;
  return d;
}

function xformCursor(hit) {
  if (hit === "rotate") return "grab";
  if (hit === "n" || hit === "s") return "ns-resize";
  if (hit === "e" || hit === "w") return "ew-resize";
  if (hit === "nw" || hit === "se") return "nwse-resize";
  if (hit === "ne" || hit === "sw") return "nesw-resize";
  if (hit === "scale") return "nwse-resize";
  if (hit === "move") return "move";
  return "default";
}

function drawCenterMark(ctx) {
  const C = workCanvas();
  const cx = C / 2;
  const cy = C / 2;
  ctx.save();
  const guides = state.xform.guides || [];
  if (guides.length) {
    ctx.strokeStyle = "rgba(237,194,97,0.4)";
    ctx.setLineDash([5, 4]);
    ctx.lineWidth = 1;
    guides.forEach((g) => {
      ctx.beginPath();
      if (g.x != null) { ctx.moveTo(g.x, 0); ctx.lineTo(g.x, C); }
      if (g.y != null) { ctx.moveTo(0, g.y); ctx.lineTo(C, g.y); }
      ctx.stroke();
    });
    ctx.setLineDash([]);
  }
  ctx.strokeStyle = "#fff0b8";
  ctx.lineWidth = 1.6;
  ctx.beginPath();
  ctx.moveTo(cx - 9, cy);
  ctx.lineTo(cx + 9, cy);
  ctx.moveTo(cx, cy - 9);
  ctx.lineTo(cx, cy + 9);
  ctx.stroke();
  ctx.beginPath();
  ctx.arc(cx, cy, 2.2, 0, Math.PI * 2);
  ctx.fillStyle = "#fff0b8";
  ctx.fill();
  ctx.restore();
}

function snapCelMove(mx, my, img, ctrl) {
  if (!ctrl) {
    state.xform.guides = [];
    return { x: mx, y: my };
  }
  const origin = state.clip?.origin || [256, 430];
  const C = workCanvas();
  const cx = C / 2;
  const cy = C / 2;
  const TH = 12;
  state.celMove = { x: mx, y: my };
  const box = img ? xformBox(img) : null;
  const guides = [];
  const pull = (value, targets) => {
    let best = null;
    targets.forEach((t) => {
      const d = Math.abs(value - t);
      if (d <= TH && (best == null || d < best.d)) best = { t, d };
    });
    return best ? best.t : null;
  };
  if (box) {
    const bx = box.pts.reduce((a, p) => a + p.x, 0) / 4;
    const by = box.pts.reduce((a, p) => a + p.y, 0) / 4;
    const sx = pull(bx, [cx, origin[0]]);
    const sy = pull(by, [cy, origin[1]]);
    if (sx != null) {
      mx += state.flip ? -(sx - bx) : (sx - bx);
      guides.push({ x: sx });
    }
    if (sy != null) {
      my += sy - by;
      guides.push({ y: sy });
    }
  }
  const fx = state.flip ? C - (origin[0] + mx) : origin[0] + mx;
  const fy = origin[1] + my;
  const sfx = pull(fx, [cx, origin[0]]);
  const sfy = pull(fy, [cy, origin[1]]);
  if (sfx != null) {
    mx = state.flip ? (C - sfx) - origin[0] : sfx - origin[0];
    guides.push({ x: sfx });
  }
  if (sfy != null) {
    my = sfy - origin[1];
    guides.push({ y: sfy });
  }
  state.xform.guides = guides;
  return { x: mx, y: my };
}

function nudgeSelected(dx, dy) {
  if (!(state.clip?.frames || []).length || state.cam.on || !state.xform.canvas) return false;
  if (!state.xform.on) state.xform.on = true;
  if (!state.xform.nudgeBefore) state.xform.nudgeBefore = snapshotXform();
  if (state.flip) dx = -dx;
  state.celMove = {
    x: Number(state.celMove?.x || 0) + dx,
    y: Number(state.celMove?.y || 0) + dy,
  };
  syncXformSliders();
  draw();
  return true;
}

function finishNudge() {
  const before = state.xform.nudgeBefore;
  if (!before) return;
  const after = snapshotXform();
  state.xform.nudgeBefore = null;
  if (!sameXform(before, after)) commitLiveEdit();
  else applyDeferredXformLandings();
}

function resetXformPreview() {
  const before = snapshotXform();
  const after = identXform();
  if (sameXform(before, after)) return;
  applyXformSnap(after, { park: true });
  pushLiveXformHistory("Reset transform", before, after);
}

function xformEditLabel(before, after) {
  const scale = Math.abs((before.scaleX ?? before.scale) - (after.scaleX ?? after.scale)) >= 0.001
    || Math.abs((before.scaleY ?? before.scale) - (after.scaleY ?? after.scale)) >= 0.001;
  const rot = Math.abs(Number(before.rotate || 0) - Number(after.rotate || 0)) >= 0.05;
  const move = Math.abs(Number(before.move?.x || 0) - Number(after.move?.x || 0)) >= 0.5
    || Math.abs(Number(before.move?.y || 0) - Number(after.move?.y || 0)) >= 0.5;
  const warp = !sameXform({ ...identXform(), warp: before.warp || identWarp() }, { ...identXform(), warp: after.warp || identWarp() })
    && !scale && !rot && !move;
  if (scale && !rot && !move && !warpActive(after.warp) && !warpActive(before.warp)) return "Scale";
  if (rot && !scale && !move) return "Rotate";
  if (move && !scale && !rot) return "Move";
  if (warp || warpActive(after.warp) || warpActive(before.warp)) {
    if (!scale && !rot && !move) return "Warp";
  }
  return "Transform";
}

function beginXformEdit() {
  if (!state.xform.sliderBefore) state.xform.sliderBefore = snapshotXform();
}

function endXformEdit() {
  const before = state.xform.sliderBefore;
  if (!before) return;
  const after = snapshotXform();
  state.xform.sliderBefore = null;
  if (!sameXform(before, after)) commitLiveEdit();
  else applyDeferredXformLandings();
}

function isXformField(el) {
  return !!el?.closest?.("#cel-scale, #cel-rotate, #cel-rotate-n, #cel-move-x, #cel-move-y, #cel-skew-x, #cel-skew-y, #cel-grow");
}

function syncXformSliders() {
  const s = liveScale();
  if ($("cel-scale")) $("cel-scale").value = String(Math.round(((s.x + s.y) / 2) * 100));
  if ($("cel-scale-v")) {
    $("cel-scale-v").textContent = Math.abs(s.x - s.y) < 0.01
      ? `${s.x.toFixed(2)}×`
      : `${s.x.toFixed(2)}× ${s.y.toFixed(2)}`;
  }
  if ($("cel-rotate")) $("cel-rotate").value = String(Math.round(state.celRotate || 0));
  if ($("cel-rotate-n") && document.activeElement !== $("cel-rotate-n")) $("cel-rotate-n").value = String(Math.round(state.celRotate || 0));
  if ($("cel-rotate-v")) $("cel-rotate-v").textContent = "°";
  if ($("cel-move-x")) $("cel-move-x").value = String(Math.round(state.celMove?.x || 0));
  if ($("cel-move-y")) $("cel-move-y").value = String(Math.round(state.celMove?.y || 0));
  if ($("cel-move-v")) $("cel-move-v").textContent = `${Math.round(state.celMove?.x || 0)}, ${Math.round(state.celMove?.y || 0)}`;
  const wm = warpMetrics();
  if ($("cel-skew-x") && document.activeElement !== $("cel-skew-x")) $("cel-skew-x").value = String(Math.round(wm.skewX));
  if ($("cel-skew-y") && document.activeElement !== $("cel-skew-y")) $("cel-skew-y").value = String(Math.round(wm.skewY));
  if ($("cel-grow") && document.activeElement !== $("cel-grow")) $("cel-grow").value = String(Math.round(wm.grow));
  if ($("cel-skew-x-v")) $("cel-skew-x-v").textContent = String(Math.round(wm.skewX));
  if ($("cel-skew-y-v")) $("cel-skew-y-v").textContent = String(Math.round(wm.skewY));
  if ($("cel-grow-v")) $("cel-grow-v").textContent = String(Math.round(wm.grow));
  refreshCelSize();
}

function clampCam() {
  state.cam.s = Math.max(48, Math.min(400, state.cam.s));
  const C = workCanvas();
  state.cam.x = Math.max(0, Math.min(C - state.cam.s, state.cam.x));
  state.cam.y = Math.max(0, Math.min(C - state.cam.s, state.cam.y));
}

function drawViewfinder(ctx) {
  const { x, y, s } = state.cam;
  ctx.save();
  ctx.fillStyle = "rgba(4, 6, 10, 0.58)";
  ctx.beginPath();
  ctx.rect(0, 0, workCanvas(), workCanvas());
  ctx.rect(x, y, s, s);
  ctx.fill("evenodd");
  ctx.strokeStyle = "#edc261";
  ctx.lineWidth = 2;
  ctx.strokeRect(x + 1, y + 1, s - 2, s - 2);
  ctx.setLineDash([5, 5]);
  ctx.strokeStyle = "rgba(255,240,184,0.45)";
  ctx.strokeRect(x + s * 0.15, y + s * 0.15, s * 0.7, s * 0.7);
  ctx.setLineDash([]);
  const hs = 8;
  const spots = [
    [x, y], [x + s, y], [x, y + s], [x + s, y + s],
    [x + s / 2, y], [x + s / 2, y + s], [x, y + s / 2], [x + s, y + s / 2],
  ];
  ctx.fillStyle = "#fff0b8";
  spots.forEach(([hx, hy]) => ctx.fillRect(hx - hs / 2, hy - hs / 2, hs, hs));
  const label = "SELECT  " + Math.round(s) + "px";
  ctx.font = "600 11px Segoe UI, system-ui, sans-serif";
  const lw = Math.ceil(ctx.measureText(label).width) + 12;
  const inside = y < 24;
  const lx = Math.max(0, Math.min(workCanvas() - lw, x));
  const ly = inside ? y + 6 : y - 22;
  ctx.fillStyle = "rgba(7,8,12,0.78)";
  ctx.fillRect(lx, ly, lw, 18);
  ctx.fillStyle = "#edc261";
  ctx.fillText(label, lx + 6, ly + 13);
  ctx.restore();
}

function stageCelCanvas() {
  const C = workCanvas();
  const c = document.createElement("canvas");
  c.width = C;
  c.height = C;
  const ctx = c.getContext("2d");
  const frames = state.clip?.frames || [];
  if (!frames.length) return c;
  const fr = frames[Math.min(state.cel, frames.length - 1)];
  const img = cachedFrame(state.cache, fr);
  if (!img) return c;
  // Same size and position as the stage, so the viewfinder crop matches the picture.
  paintCel(ctx, img, state.flip && !state.cam.on);
  return c;
}

function drawTilePreview() {
  const tile = $("tile-preview");
  if (!tile || $("cam-hud").hidden) return;
  const tctx = tile.getContext("2d");
  tctx.clearRect(0, 0, 118, 118);
  tctx.fillStyle = "#0b0f16";
  tctx.fillRect(0, 0, 118, 118);
  const frames = state.clip?.frames || [];
  if (!frames.length) return;
  const stage = stageCelCanvas();
  const x = Math.round(state.cam.x);
  const y = Math.round(state.cam.y);
  const s = Math.round(state.cam.s);
  tctx.drawImage(stage, x, y, s, s, 0, 0, 118, 118);
}

function sumTicks(ticks) {
  return (ticks || []).reduce((a, n) => a + Math.max(0, Number(n) || 0), 0);
}

function revCel(i, n, reverse) {
  if (n <= 0) return 0;
  const idx = Math.max(0, Math.min(n - 1, i));
  return reverse ? n - 1 - idx : idx;
}

function tickListForPlay(frames, clipId) {
  // OFF / disabled cels get 0 ticks so Play and Loop never land on them.
  // Push still drops them from Versus. Scrub/select can still open them to edit.
  let ticks = (frames || []).map((f) => (isCelOff(f) ? 0 : Math.max(1, Number(f.ticks) || 1)));
  if (clipId === "idle") {
    const tot = sumTicks(ticks);
    if (tot > 0 && tot < 160) {
      const mul = Math.ceil(160 / tot);
      ticks = ticks.map((n) => (n > 0 ? n * mul : 0));
    }
  }
  return ticks;
}

function activeCelWindow(frames) {
  let lo = -1;
  let hi = -1;
  (frames || []).forEach((f, i) => {
    if (f?.phase === "active") {
      if (lo < 0) lo = i;
      hi = i;
    }
  });
  return lo >= 0 ? [lo, hi] : null;
}

function snapLiveCel(ticks, i, reverse) {
  const n = ticks.length;
  if (!n) return 0;
  const idx = revCel(i, n, reverse);
  if ((Number(ticks[idx]) || 0) > 0) return idx;
  for (let step = 1; step < n; step++) {
    const a = (idx + step) % n;
    if ((Number(ticks[a]) || 0) > 0) return a;
    const b = (idx - step + n) % n;
    if ((Number(ticks[b]) || 0) > 0) return b;
  }
  return idx;
}

function celAtHold(ticks, t, loop, reverse) {
  const n = ticks.length;
  if (!n) return 0;
  const total = sumTicks(ticks);
  if (total <= 0) return snapLiveCel(ticks, 0, reverse);
  let tt = Number(t) || 0;
  if (loop) tt = ((Math.floor(tt) % total) + total) % total;
  else if (tt >= total) return snapLiveCel(ticks, n - 1, reverse);
  if (tt < 0) tt = 0;
  let acc = 0;
  for (let i = 0; i < n; i++) {
    const hold = Number(ticks[i]) || 0;
    if (hold <= 0) continue;
    acc += hold;
    if (tt < acc) return revCel(i, n, reverse);
  }
  return snapLiveCel(ticks, n - 1, reverse);
}

function celAtScaled(ticks, t, span, reverse) {
  const n = ticks.length;
  if (!n) return 0;
  const total = sumTicks(ticks);
  if (total <= 0) return snapLiveCel(ticks, 0, reverse);
  if (span <= 0) return snapLiveCel(ticks, n - 1, reverse);
  const tt = (Number(t) || 0) * total / span;
  let acc = 0;
  for (let i = 0; i < n; i++) {
    const hold = Number(ticks[i]) || 0;
    if (hold <= 0) continue;
    acc += hold;
    if (tt < acc) return revCel(i, n, reverse);
  }
  return snapLiveCel(ticks, n - 1, reverse);
}

function moveCelAt(ticks, t, su, ac, rc, reverse, window) {
  const n = ticks.length;
  const total = Math.max(1, su + ac + rc);
  if (!window || n < 3) return celAtScaled(ticks, t, total, reverse);
  const lo = window[0];
  const hi = window[1];
  const tt = Number(t) || 0;
  let idx = 0;
  if (tt < su) {
    idx = lo > 0 ? Math.min(Math.max(0, Math.floor(tt * lo / Math.max(su, 1))), lo - 1) : 0;
  } else if (tt < su + Math.max(ac, 1)) {
    const frac = (tt - su) / Math.max(ac, 1);
    idx = Math.min(hi, Math.max(lo, lo + Math.floor(frac * (hi - lo + 1))));
  } else {
    const rest = n - 1 - hi;
    if (rest <= 0) idx = n - 1;
    else idx = Math.min(n - 1, Math.max(hi + 1, hi + 1 + Math.floor((tt - su - ac) * rest / Math.max(total - su - ac, 1))));
  }
  return revCel(idx, n, reverse);
}

function playSpec(clip, clipId, loopFlag) {
  const frames = clip?.frames || [];
  const ticks = tickListForPlay(frames, clipId);
  const reverse = !!(clip?.reverse);
  const loop = !!loopFlag;
  const slot = clip?.slot || {};
  const su = Number(slot.startup);
  const ac = Number(slot.active);
  const rc = Number(slot.recovery);
  const hasMove = Number.isFinite(su) && Number.isFinite(ac) && Number.isFinite(rc) && (su + ac + rc) > 0;
  if (clipId === "dash") {
    return {
      mode: "scale",
      span: 10,
      ticks,
      reverse,
      loop,
      label: "dash 10 ticks",
      celAt: (t) => celAtScaled(ticks, t, 10, reverse),
    };
  }
  if (hasMove && !clip?.loop) {
    const total = su + ac + rc;
    const window = activeCelWindow(frames);
    return {
      mode: "move",
      span: total,
      ticks,
      reverse,
      loop,
      su,
      ac,
      rc,
      label: `${su}/${ac}/${rc}`,
      celAt: (t) => moveCelAt(ticks, t, su, ac, rc, reverse, window),
    };
  }
  let rate = 1;
  if (clipId === "walk_forward" || clipId === "walk_backward") rate = 2;
  else if (clipId === "run") rate = 3;
  const total = Math.max(1, sumTicks(ticks));
  const span = Math.max(1, Math.ceil(total / rate));
  return {
    mode: "hold",
    span,
    ticks,
    reverse,
    loop,
    rate,
    label: rate > 1 ? `${rate}× walk clock` : "clip ticks",
    celAt: (t) => celAtHold(ticks, t * rate, loop, reverse),
  };
}

function versusHoldTicks(cel, spec) {
  const span = Math.max(1, Number(spec?.span) || 1);
  let n = 0;
  const cap = Math.min(span, 400);
  for (let t = 0; t < cap; t++) {
    if (spec.celAt(t) === cel) n += 1;
  }
  return Math.max(1, n);
}

function tickAtCel(cel, spec) {
  const span = Math.max(1, Number(spec?.span) || 1);
  const cap = Math.min(span, 400);
  for (let t = 0; t < cap; t++) {
    if (spec.celAt(t) === cel) return t;
  }
  return 0;
}

function currentPlaySpec() {
  return playSpec(state.clip, state.clipId, state.loop);
}

function resetGhostClock() {
  state.ghost.cel = 0;
  state.ghost.acc = 0;
}

function advanceGhost(dt) {
  const frames = state.ghost.clip?.frames || [];
  if (!state.ghost.fid || !frames.length) return;
  if (!state.playing) return;
  // Ghost plays on that move's own saved speed, not the clip open in the editor.
  const spec = playSpec(state.ghost.clip, state.ghost.clipId, !!state.ghost.clip?.loop);
  const ghostSpeed = clampSpeed(state.ghost.clip?.speed || 1);
  state.ghost.acc = Number(state.ghost.acc || 0) + dt * 60 * ghostSpeed;
  if (spec.loop) {
    if (spec.span > 0) state.ghost.acc = ((state.ghost.acc % spec.span) + spec.span) % spec.span;
  } else if (state.ghost.acc >= spec.span) {
    state.ghost.acc = spec.span;
  }
  state.ghost.cel = spec.celAt(state.ghost.acc);
}

function tick(ts) {
  if (!state.last) state.last = ts;
  const dt = (ts - state.last) / 1000;
  state.last = ts;
  const frames = state.clip?.frames || [];
  const prev = state.cel;
  if (state.playing && frames.length) {
    const spec = currentPlaySpec();
    state.acc += dt * 60 * clipPlaySpeed();
    if (spec.loop) {
      if (spec.span > 0) state.acc = ((state.acc % spec.span) + spec.span) % spec.span;
    } else if (state.acc >= spec.span) {
      state.acc = spec.span;
      state.playing = false;
      updatePlayBtn();
      stopClipSound();
    }
    state.cel = spec.celAt(state.acc);
    if (isCelOff(frames[state.cel])) {
      const n = nextEnabled(state.cel, playDir(), true);
      if (n >= 0) state.cel = n;
    }
    $("scrub").value = String(state.cel);
    updateReadout();
    if (state.cel !== prev) syncPlayhead();
  }
  advanceGhost(dt);
  draw();
  if (clipAudio && !clipAudio.paused) {
    drawEqGraph();
    drawLimMeters();
  }
  requestAnimationFrame(tick);
}

function updatePlayBtn() {
  $("btn-play").textContent = state.playing ? "❚❚" : "▶";
}

function primePlayheadForPlayback() {
  const frames = state.clip?.frames || [];
  const live = enabledIndexes();
  if (!live.length) return false;
  const dir = playDir();
  const atEnd = dir > 0 ? state.cel >= live[live.length - 1] : state.cel <= live[0];
  if (dir < 0 && state.cel <= live[0] && !isCelOff(frames[state.cel])) {
    state.cel = live[live.length - 1];
  } else if (isCelOff(frames[state.cel]) || (state.loop && atEnd)) {
    if (isCelOff(frames[state.cel])) {
      const n = nextEnabled(state.cel, dir, true);
      state.cel = n >= 0 ? n : (dir < 0 ? live[live.length - 1] : live[0]);
    } else {
      state.cel = dir < 0 ? live[live.length - 1] : live[0];
    }
  }
  if ($("scrub")) $("scrub").value = String(state.cel);
  syncPlayhead();
  return true;
}

function startClipPlayback(opts = {}) {
  const frames = state.clip?.frames || [];
  if (!frames.length || !enabledIndexes().length) {
    state.playing = false;
    updatePlayBtn();
    stopClipSound();
    if (frames.length && opts.toast) toast("Every cel is OFF — turn one ON to play.");
    return false;
  }
  if (!primePlayheadForPlayback()) {
    state.playing = false;
    updatePlayBtn();
    stopClipSound();
    return false;
  }
  const spec = currentPlaySpec();
  const lastCel = spec.celAt(Math.max(0, spec.span - 1e-6));
  const atEnd = !spec.loop && (state.acc >= spec.span - 0.05 || state.cel === lastCel);
  if (opts.fromStart || atEnd) {
    state.acc = 0;
  } else {
    state.acc = tickAtCel(state.cel, spec);
  }
  state.cel = spec.celAt(state.acc);
  if (isCelOff(frames[state.cel])) {
    const n = nextEnabled(state.cel, playDir(), true);
    if (n >= 0) state.cel = n;
  }
  if ($("scrub")) $("scrub").value = String(state.cel);
  syncPlayhead();
  state.playing = true;
  resetGhostClock();
  updatePlayBtn();
  cueClipSound();
  return true;
}

function stopClipPlayback() {
  state.playing = false;
  updatePlayBtn();
  stopClipSound();
}

function skipKey(fid = state.fid, clipId = state.clipId, kind = state.kind) {
  return `${fid || ""}/${kind || "clip"}/${clipId || ""}`;
}

function isCelOff(fr) {
  if (!fr) return false;
  const ids = state.skip?.[skipKey()] || [];
  return ids.includes(fr.id);
}

function applySkipToFrames() {
  const ids = new Set(state.skip?.[skipKey()] || []);
  (state.clip?.frames || []).forEach((fr) => { fr.off = ids.has(fr.id); });
}

function enabledIndexes() {
  return (state.clip?.frames || []).map((fr, i) => (isCelOff(fr) ? -1 : i)).filter((i) => i >= 0);
}

function clipReverse() {
  return !!(state.clip && state.clip.reverse);
}

function playDir() {
  return clipReverse() ? -1 : 1;
}

function syncReverseUi() {
  const on = clipReverse();
  if ($("play-reverse")) $("play-reverse").checked = on;
  if ($("f-reverse")) $("f-reverse").checked = on;
}

async function persistClipReverse(on) {
  if (!state.clip || !state.fid || !state.clipId) return;
  state.clip.reverse = !!on;
  syncReverseUi();
  try {
    const next = await withHistory("Reverse clip", () => api("/api/clip-meta", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, reverse: !!on }),
    }), { clips: historyClipsFor("move") });
    if (next && next.frames) state.clip = next;
    toast(on ? "Sequence reversed. Push to play it this way in game." : "Sequence plays forward.", true);
  } catch (err) {
    toast("Could not save reverse.", false);
  }
}

function nextEnabled(from, dir = 1, wrap = state.loop) {
  const live = enabledIndexes();
  if (!live.length) return -1;
  if (dir > 0) {
    const n = live.find((i) => i > from);
    if (n != null) return n;
    return wrap ? live[0] : -1;
  }
  const prev = [...live].reverse().find((i) => i < from);
  if (prev != null) return prev;
  return wrap ? live[live.length - 1] : -1;
}

function setCelsOff(ids, off) {
  const list = (ids || []).filter(Boolean);
  if (!list.length) {
    toast("Select a cel first.");
    return;
  }
  const key = skipKey();
  const before = [...(state.skip[key] || [])];
  const next = new Set(before);
  list.forEach((id) => { if (off) next.add(id); else next.delete(id); });
  const after = [...next];
  const apply = (rows) => {
    state.skip = { ...(state.skip || {}), [key]: rows };
    applySkipToFrames();
    persistSession();
    renderPhaseBar();
    syncCelChrome();
    syncPhaseButtons();
    updateReadout();
    syncPlayhead();
    syncInspectTimingPanel();
  };
  apply(after);
  pushHistory(off ? "Disable cels" : "Enable cels", () => apply(before), () => apply(after));
  if (state.fid && state.clipId) {
    api("/api/clip-meta", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, skip: after }),
    }).then((next) => {
      if (next?.frames) state.clip = { ...state.clip, ...next };
    }).catch(() => {});
  }
}

function toggleSelectedSkip() {
  const ids = selectedCelIds();
  if (!ids.length) { toast("Select a cel first."); return; }
  const allOff = ids.every((id) => isCelOff((state.clip?.frames || []).find((f) => f.id === id)));
  setCelsOff(ids, !allOff);
}

function holdSec(ticks) {
  return (Math.max(1, Number(ticks) || 1) / 60).toFixed(2);
}

function phaseMark(ph) {
  const full = ph || "phase";
  const short = { startup: "SU", active: "AC", recovery: "RC" }[full] || "—";
  return `<span class="phs-full">${esc(full)}</span><span class="phs-short">${esc(short)}</span>`;
}

function updateReadout() {
  const frames = state.clip?.frames || [];
  const fr = frames[state.cel];
  const live = frames.filter((f) => !isCelOff(f));
  const skipped = frames.length - live.length;
  if (state.clip) state.clip.total = frames.reduce((a, f) => a + (f.ticks || 0), 0);
  if (!frames.length) {
    $("readout").textContent = "0 / 0";
    return;
  }
  const spec = currentPlaySpec();
  const clock = Math.min(Math.max(0, Math.floor(state.acc || 0)), Math.max(0, spec.span - 1));
  const hold = versusHoldTicks(state.cel, spec);
  const watch = watchMultiplier();
  const bits = [
    `cel ${state.cel + 1}/${frames.length}`,
    skipped ? `${skipped} off` : "",
    isCelOff(fr) ? "skipped" : "",
    `Versus ${clock}/${spec.span} · ${spec.label}`,
    `this cel ${holdSec(hold)}s`,
    `speed ${watch.toFixed(2)}×`,
  ].filter(Boolean);
  $("readout").textContent = bits.join("  ");
}

function loadRosterSort() {
  try {
    const mode = localStorage.getItem("studio_roster_sort") || "recent";
    return mode === "done" ? "done" : "recent";
  } catch {
    return "recent";
  }
}

function loadTouched() {
  try {
    const raw = JSON.parse(localStorage.getItem("studio_roster_touched") || "{}");
    return raw && typeof raw === "object" ? raw : {};
  } catch {
    return {};
  }
}

function saveTouched() {
  try { localStorage.setItem("studio_roster_touched", JSON.stringify(state.touched || {})); } catch {}
}

function noteTouched(fid) {
  if (!fid) return;
  state.touched = { ...(state.touched || {}), [fid]: Date.now() / 1000 };
  saveTouched();
}

function fighterTouched(f) {
  return Math.max(Number(f?.touched) || 0, Number(state.touched?.[f?.id]) || 0);
}

function sortRoster(rows) {
  const list = rows.slice();
  if (state.rosterSort === "done") {
    list.sort((a, b) =>
      (b.progress?.pct || 0) - (a.progress?.pct || 0)
      || (b.progress?.filled || 0) - (a.progress?.filled || 0)
      || String(a.name || "").localeCompare(String(b.name || ""))
    );
  } else {
    list.sort((a, b) =>
      fighterTouched(b) - fighterTouched(a)
      || String(a.name || "").localeCompare(String(b.name || ""))
    );
  }
  return list;
}

function renderRoster() {
  const q = state.filter.toLowerCase();
  const rows = sortRoster((state.catalog?.fighters || []).filter((f) =>
    !q || f.name.toLowerCase().includes(q) || f.id.includes(q)
  ));
  renderGhostPickers();
  const host = $("roster-row") || $("roster");
  const skipN = pushAllCounts().skip;  // PUSH-EXCLUDE
  host.innerHTML = `<div class="section-h"><span>Roster</span><span title="${skipN} fighter(s) skipped by Push all">${rows.length}${skipN ? ` · ${skipN} skip push` : ""}</span></div>` + rows.map((f) => {
    const pct = f.progress?.pct || 0;
    const img = f.portrait ? `<img src="${esc(withToken(f.portrait))}" alt="" decoding="async">` : `<div class="ph">?</div>`;
    const acts = `${f.progress?.filled || 0}/${f.progress?.total || 0}`;
    const need = Number(f.progress?.dirty || 0) > 0;
    const off = pushExcluded(f.id);
    return `<div class="card ${f.id === state.fid ? "on" : ""} ${need ? "need-push" : ""} ${off ? "push-off" : ""}" data-fid="${esc(f.id)}" ${need ? 'title="Has drafts Versus is not using — Push to game"' : ""}>
      ${img}
      <div class="card-copy">
        <b title="${esc(f.name)}">${esc(f.name)}</b>
        <span class="acts">${acts}<span class="acts-word"> actions</span></span>
        <small title="${esc(f.archetype || "")}">${esc(f.archetype || "")}</small>
        <button type="button" class="card-stock" data-stock="${esc(f.id)}" title="Restart to stock. Discard Studio edits and show the pictures in the game.">Stock</button><button type="button" class="card-pushx ${off ? "off" : ""}" data-pushx="${esc(f.id)}" title="${off ? "Excluded from Push all. Click to include. Push to game still works when this fighter is open." : "Included in Push all. Click to exclude this fighter from Push all."}">${off ? "No push all" : "Push all ✓"}</button>
      </div>
      <div class="ring" style="--p:${pct}"><span>${pct}</span></div>
    </div>`;
  }).join("");
  paintPushButtons();
}

function currentActionNames() {
  if (!state.fighter) return [];
  const names = [];
  const seen = new Set();
  for (const g of state.fighter.groups || []) {
    for (const s of g.slots || []) {
      const name = String(s.label || s.id || "").trim();
      if (!name || seen.has(name)) continue;
      seen.add(name);
      names.push(name);
    }
  }
  return names;
}

async function restartFighterStock(fid) {
  const row = (state.catalog?.fighters || []).find((f) => f.id === fid);
  const name = row?.name || fid;
  if (!confirm(`Restart ${name} to stock?\n\nStudio edits on this character are discarded. The pictures in the game stay.`)) return;
  toast(`Restoring ${name}…`);
  try {
    await api("/api/revert", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: fid, stock: true }),
    });
    if (state.fid === fid) {
      state.clipXforms = {};
      clearCelXforms();
      state.fighterXform = null;
      state.liveOwner = null;
      applyXformSnap(identXform(), { skipChrome: true });
      const skip = { ...(state.skip || {}) };
      Object.keys(skip).forEach((k) => { if (k.startsWith(`${fid}/`)) delete skip[k]; });
      state.skip = skip;
    }
    state.catalog = await api("/api/catalog");
    renderRoster();
    if (state.fid === fid) {
      state.fighter = await api(`/api/fighter/${fid}`);
      if (state.clipId) {
        state.clip = await api(`/api/clip/${fid}/${state.clipId}?kind=${state.kind}`);
      }
      renderMoves();
      afterClip(false);
      syncXformSliders();
      draw();
    }
    toast(`${name} is back to the game pictures.`, true);
  } catch (err) {
    toast(err.message || String(err));
  }
}

async function copyActionList() {
  const names = currentActionNames();
  if (!names.length) {
    toast("No actions on this fighter.", false);
    return;
  }
  const text = names.join("\n");
  try {
    if (navigator.clipboard?.writeText) {
      await navigator.clipboard.writeText(text);
    } else {
      const ta = document.createElement("textarea");
      ta.value = text;
      ta.setAttribute("readonly", "");
      ta.style.position = "fixed";
      ta.style.left = "-9999px";
      document.body.appendChild(ta);
      ta.select();
      document.execCommand("copy");
      ta.remove();
    }
    toast(`Copied ${names.length} actions.`, true);
  } catch (err) {
    toast("Could not copy the list.", false);
  }
}

const PAD_FACE = { L: "X", M: "Y", H: "B", K: "A", Y: "RT" };
const PAD_DIR = { 1: "↙", 2: "↓", 3: "↘", 4: "←", 5: "", 6: "→", 7: "↖", 8: "↑", 9: "↗" };
const PAD_SLOT = {
  idle: "", select: "", intro: "",
  walk_forward: "Hold →", walk_backward: "Hold ←", run: "Hold RB",
  crouch: "Hold ↓", jump: "↑", jump_forward: "↗", jump_backward: "↖",
  dash: "RB", charge: "Hold LT", teleport: "←+Y",
  counter_parry: "R3", air_parry: "j.R3",
  stand_block: "←", crouch_block: "↙",
  light_quick: "X", light_b: "X", light_c: "X",
  elbow: "Y", heavy_b: "A", heavy_normal: "B",
  crouch_light: "↓+X", low_sweep: "↓+A", crouch_heavy: "↓+B", uppercut: "↓+Y",
  air_l: "j.X", air_m: "j.Y", air_h: "j.B", air_k: "j.A",
  chase: "RB", crash: "X+A", throw: "X+B", exchange: "X+Y",
  reflect: "←+A", surge: "R3",
};

function slotRawCommand(s) {
  return String(s?.command || s?.input || "").trim();
}

function padFace(ch) {
  return PAD_FACE[String(ch || "").toUpperCase()] || String(ch || "").toUpperCase();
}

function padDir(d) {
  return PAD_DIR[String(d)] ?? "";
}

function formatPadToken(raw) {
  let t = String(raw || "").trim();
  if (!t) return "";
  const low = t.toLowerCase();
  const phrases = {
    neutral: "",
    menu: "",
    auto: "",
    "hold 6": "Hold →",
    "hold 4": "Hold ←",
    "hold 2": "Hold ↓",
    "hold 8": "Hold ↑",
    "66 hold": "Hold RB",
    "hold charge": "Hold LT",
    parry: "R3",
    "parry in air": "j.R3",
    "parry in hitstun": "R3",
    "down+y": "↓+Y",
    "2m": "↓+Y",
    "2y": "↓+Y",
  };
  if (Object.prototype.hasOwnProperty.call(phrases, low)) return phrases[low];
  if (low.startsWith("dash")) return "RB";
  let hold = false;
  let air = false;
  if (/^hold\s+/i.test(t)) {
    hold = true;
    t = t.replace(/^hold\s+/i, "").trim();
  }
  if (/^j[.]/i.test(t)) {
    air = true;
    t = t.slice(2);
  } else if (/^j(?=[LMHKY])/i.test(t)) {
    air = true;
    t = t.slice(1);
  }
  const wrap = (s) => {
    if (!s) return "";
    if (air && !/^j\./i.test(s)) s = "j." + s;
    if (hold && !/^hold /i.test(s)) s = "Hold " + s;
    return s;
  };
  const pair = t.match(/^([LMHKY])\+([LMHKY])$/i);
  if (pair) return wrap(`${padFace(pair[1])}+${padFace(pair[2])}`);
  const dirBtn = t.match(/^([1-9])\+([LMHKY])$/i);
  if (dirBtn) return wrap(`${padDir(dirBtn[1])}+${padFace(dirBtn[2])}`);
  if (t === "66") return wrap("RB");
  if (t === "44") return wrap("LB");
  if (/^5L\d*$/i.test(t)) return wrap(padFace("L"));
  if (t === "2Mf") return wrap("↓+←+Y");
  if (/^[1-9][LMHKY]$/i.test(t)) {
    const d = t[0];
    const b = padFace(t[1]);
    return wrap(d === "5" ? b : `${padDir(d)}+${b}`);
  }
  if (/^[1-9]+[LMHKY]$/i.test(t)) {
    const motion = t.slice(0, -1).split("").map(padDir).filter(Boolean).join(" ");
    return wrap(`${motion}+${padFace(t.slice(-1))}`);
  }
  if (/^[1-9]$/.test(t)) return wrap(padDir(t));
  if (/^[LMHKY]$/i.test(t)) return wrap(padFace(t));
  return t;
}

function formatPadPrompt(raw, slotId) {
  const text = String(raw || "").trim();
  if (!text) return PAD_SLOT[slotId] || "";
  const alts = text.split(/\s*\/\s*/).map((x) => formatPadToken(x)).filter(Boolean);
  const uniq = [...new Set(alts)];
  if (uniq.length) return uniq.join("  or  ");
  return PAD_SLOT[slotId] || "";
}

function slotCommand(s) {
  return formatPadPrompt(slotRawCommand(s), s?.id);
}

function slotCommandTitle(s) {
  const shown = slotCommand(s);
  const raw = slotRawCommand(s);
  if (!shown) return "No pad input — this clip plays on its own.";
  return raw && raw !== shown ? `Press ${shown}  ·  ${raw}` : `Press ${shown}`;
}

// REGEN-PATCH: whole moves marked for regeneration, saved in workspace/regen_marks.json.
function regenClips(fid) {
  return state.regen?.fighters?.[fid]?.clips || {};
}

function regenOn(fid, clipId) {
  return !!(fid && clipId && regenClips(fid)[clipId]);
}

function regenTotal() {
  return Object.values(state.regen?.fighters || {}).reduce((n, f) => n + Object.keys(f?.clips || {}).length, 0);
}

function paintRegenStage() {
  const btn = $("btn-regen");
  if (btn) {
    const on = regenOn(state.fid, state.clipId);
    btn.disabled = !state.clipId;
    btn.classList.toggle("regen-on", on);
    btn.textContent = on ? "Regen ✓" : "Mark regen";
    btn.title = on ? "Marked for regen. Tap to unmark (M)." : "Mark this whole move for regen (M)";
  }
  const total = regenTotal();
  const badge = $("regen-count");
  if (badge) { badge.textContent = String(total); badge.classList.toggle("has", total > 0); }
}

async function loadRegen() {
  try {
    const res = await api("/api/regen");
    state.regen = res.marks || { fighters: {} };
  } catch {
    state.regen = state.regen || { fighters: {} };
  }
  paintRegenStage();
}

async function toggleRegen(fid, clipId, kind, label) {
  if (!fid || !clipId) { toast("Open a move first."); return; }
  try {
    const res = await api("/api/regen/toggle", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: fid, clip: clipId, kind: kind || "clip", label: label || clipId }),
    });
    state.regen = res.marks || { fighters: {} };
    renderMoves();
    toast(res.marked ? `${label || clipId} marked for regen · ${res.count} total` : `${label || clipId} unmarked · ${res.count} left`, true);
  } catch (err) {
    toast(err.message || "Could not save the regen mark.");
  }
}

function toggleRegenCurrent() {
  if (!state.fid || !state.clipId) { toast("Open a move first."); return; }
  const slot = (state.fighter?.groups || []).flatMap((g) => g.slots || []).find((s) => s.id === state.clipId);
  toggleRegen(state.fid, state.clipId, state.kind || slot?.kind || "clip", slot?.label || state.clip?.slot?.label || state.clipId);
}

async function exportRegen() {
  const total = regenTotal();
  if (!total) { toast("Nothing marked for regen yet."); return; }
  const res = await fetch(withToken("/api/regen/export"), { headers: tokenHeaders() });
  if (!res.ok) { toast("Could not export the regen list."); return; }
  const blob = await res.blob();
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = `syndicate-regen-request-${new Date().toISOString().slice(0, 10)}.md`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  toast(`Regen brief saved · ${total} move${total === 1 ? "" : "s"}. Hand it to ChatGPT.`, true);
}

async function clearRegen() {
  const total = regenTotal();
  if (!total) { toast("No regen marks to clear."); return; }
  if (!confirm(`Clear all ${total} regen mark${total === 1 ? "" : "s"} on every fighter?`)) return;
  const res = await api("/api/regen/clear", { method: "POST", headers: { "Content-Type": "application/json" }, body: "{}" });
  state.regen = res.marks || { fighters: {} };
  renderMoves();
  toast("Regen marks cleared.", true);
}

// MOVE ROLES (moves UI 2026-10-29): same PARRY / BUFF / TELEPORT / MOVE / FORM / CANCEL badges as the
// in-game move list. Server sends s.roles + s.role_desc (catalog._attach_move_roles from
// game/data/move_notes.json); this fallback keeps badges working on an older server process.
const ROLE_LABEL = { parry: "PARRY", buff: "BUFF", teleport: "TELEPORT", movement: "MOVE", form: "FORM", cancel: "CANCEL" };
function slotRoles(s) {
  if (Array.isArray(s?.roles)) return s.roles.filter((r) => ROLE_LABEL[r]);
  if ((s?.kind || "clip") !== "clip") return [];
  const mk = String(s.move_kind || "").toLowerCase();
  const map = { parry: "parry", buff: "buff", teleport: "teleport", movement: "movement", transform: "form", copy: "form", cashout: "form" };
  if (map[mk]) return [map[mk]];
  if (mk === "dash" && String(s.tier || "regular") === "regular") return ["movement"];
  if (/self buff/i.test(s.label || "")) return ["buff"];
  const id = String(s.id || "");
  if (/ripple/i.test(id) || /ripple/i.test(s.label || "")) return ["cancel"];
  const sys = { counter_parry: "parry", air_parry: "parry", teleport: "teleport", dash: "movement", backdash: "movement", run: "movement", chase: "movement", surge: "buff" };
  return sys[id] ? [sys[id]] : [];
}
function roleBadges(s) {
  return slotRoles(s).map((r) => `<span class="role-badge role-${r}" title="${esc(s.role_desc || ROLE_LABEL[r])}">${ROLE_LABEL[r]}</span>`).join("");
}

function renderMoves() {
  if (!state.fighter) { $("moves").innerHTML = ""; return; }
  const q = state.filter.toLowerCase();
  const acts = `${state.fighter.progress.filled}/${state.fighter.progress.total}`;
  let html = `<div class="section-h">
    <span class="moves-name" title="${esc(state.fighter.name)}">${esc(state.fighter.name)}</span>
    <span class="moves-tools">
      <span class="moves-count">${acts}<span class="acts-word"> actions</span></span>
      ${Object.keys(regenClips(state.fid)).length ? `<span class="regen-chip" title="Moves on this fighter marked for regen">${Object.keys(regenClips(state.fid)).length} regen</span>` : ""}
      <button type="button" class="ghost moves-copy" id="btn-copy-actions" title="Copy a clean list of this fighter's action names">Copy</button>
      <button type="button" class="ghost danger moves-copy" id="btn-clear-moves-list" title="Remove every picture on this fighter. Action names stay.">Clear</button>
    </span>
  </div>`;
  for (const g of state.fighter.groups) {
    if (!g.slots.length) continue;
    const slots = g.slots.filter((s) => !q || s.id.includes(q) || s.label.toLowerCase().includes(q) || slotCommand(s).toLowerCase().includes(q) || slotRawCommand(s).toLowerCase().includes(q));
    if (!slots.length && q) continue;
    html += `<div class="ghead">${esc(g.label)}</div>`;
    for (const s of slots) {
      const soundOnly = !!s.sound_only;
      const pct = soundOnly ? 100 : (s.budget ? Math.min(100, Math.round(100 * s.cels / Math.max(1, s.budget))) : (s.filled ? 100 : 0));
      const over = !soundOnly && s.budget && s.cels > s.budget;
      const under = !soundOnly && s.budget && s.cels > 0 && s.cels < s.budget - 1;
      const short = over || under;
      const meta = soundOnly
        ? `sound only${s.cels ? ` · ${s.cels} optional` : ""}${s.draft ? " · draft" : ""}`
        : `${s.cels}/${s.budget} pics${s.draft ? (s.dirty !== false ? " · not in game" : " · draft") : ""}`;
      const barTip = soundOnly
        ? "Sound clip. Pictures are optional."
        : over
          ? `${s.cels} pictures on a plan of ${s.budget}. Extra is fine — the bar is only a guide.`
          : under
            ? `${s.cels} of ${s.budget} planned pictures. Add more if this action should be longer.`
            : s.budget
              ? `${s.cels} of ${s.budget} planned pictures.`
              : (s.filled ? "Has pictures." : "Empty.");
      const rg = regenOn(state.fid, s.id);
      const roles = slotRoles(s);
      const roleTip = s.role_desc ? `${s.role_desc}\n` : "";
      html += `<div class="slot ${s.id === state.clipId ? "on" : ""} ${s.draft ? "need-push" : ""} ${rg ? "regen-on" : ""} ${roles.length ? `has-role role-row-${roles[0]}` : ""}" data-clip="${esc(s.id)}" data-kind="${esc(s.kind || "clip")}" title="${esc(roleTip + (s.draft ? "Draft — Versus still has the last push. Push to game to sync." : barTip))}">
        <div class="slot-main">
          <div class="slot-copy">
            <div class="nm"><span class="slot-name">${esc(s.label)}</span>${roleBadges(s)}${slotCommand(s) ? `<span class="slot-cmd" title="${esc(slotCommandTitle(s))}">${esc(slotCommand(s))}</span>` : ""}</div>
            <div class="meta">${meta}</div>${s.role_desc && roles.length ? `<div class="meta role-desc">${esc(s.role_desc)}</div>` : ""}
          </div>
          <button type="button" class="slot-regen ${rg ? "regen-on" : ""}" data-regen="${esc(s.id)}" data-regen-kind="${esc(s.kind || "clip")}" data-regen-label="${esc(s.label)}" title="${rg ? "Marked for regen. Tap to unmark." : "Mark this whole move for regen"}">${rg ? "REGEN ✓" : "REGEN"}</button>
          <div class="dot ${s.draft ? "draft" : (s.filled ? "ok" : "")}" title="${s.draft ? "Draft — push when it looks right" : (s.filled ? "Pushed / filled" : "Empty")}"></div>
        </div>
        <div class="bar ${short ? "short" : ""}" aria-hidden="true"><i style="width:${pct}%"></i></div>
      </div>`;
    }
  }
  $("moves").innerHTML = html;
  paintPushButtons();
  paintRegenStage();
}

function renderAlts() {
  const pals = ensurePalettes();
  $("alts").innerHTML = pals.map((p, i) =>
    `<button data-alt="${i}" class="${i === state.alt ? "on" : ""}" title="${esc(p[0])}" style="background:${slotSwatch(p)}"></button>`
  ).join("");
}

function renderPhaseBar() {
  const frames = state.clip?.frames || [];
  const bar = $("phase-bar");
  if (!frames.length) { bar.innerHTML = ""; return; }
  if (state.clip.loop) {
    bar.innerHTML = `<i class="loop" style="width:100%"></i>`;
    return;
  }
  const total = Math.max(1, frames.reduce((a, f) => a + f.ticks, 0));
  bar.innerHTML = frames.map((f) =>
    `<i class="${esc(f.phase || "recovery")}${isCelOff(f) ? " skipped" : ""}" style="width:${(100 * f.ticks / total).toFixed(2)}%"></i>`
  ).join("");
}

function renderTimeline() {
  // Keep the strip where the user scrolled it: innerHTML below rebuilds #frames
  // and a fresh element starts at scrollLeft 0. Only reveal the active cel when
  // the clip or selected cel actually changed (never slam to the start).
  const tlOldRail = $("frames");
  const tlPrevScroll = tlOldRail ? tlOldRail.scrollLeft : 0;
  const tlKey = [state.fid, state.kind, state.clipId].join("|");
  const tlSameClip = !!tlOldRail && state._tlScrollKey === tlKey;
  const tlCelChanged = state._tlScrollCel !== state.cel;
  const frames = state.clip?.frames || [];
  const nsel = state.selected.size;
  $("timeline").innerHTML = `
    <div class="tl-head">
      <span>Timeline · tap a cel · drag to reorder · right-click to copy</span>
      <span>
        <label class="chk" title="Replace the whole clip when adding files"><input type="checkbox" id="replace-mode" ${state.replace ? "checked" : ""}/> <span class="repl-full">Replace clip</span><span class="repl-short">Replace</span></label>
        <button class="ghost" id="btn-pick" style="margin-left:8px">Add files</button>
        <button class="ghost" id="btn-dup-sel">${nsel ? `Duplicate (${nsel})` : "Duplicate"}</button>
        <div class="tl-dd" id="tl-dd">
          <button class="ghost" id="btn-cel-more" type="button">Cels ▾</button>
          <div class="tl-dd-list" id="tl-dd-list" hidden>
            <button type="button" data-act="dup">Duplicate selected</button>
            <button type="button" data-act="skip">Disable selected (Play + game)</button>
            <button type="button" data-act="del" class="danger">Delete selected</button>
            <button type="button" data-act="clear" class="danger">Clear / delete all</button>
          </div>
        </div>
        <button class="ghost" id="btn-skip-sel">${nsel ? `Skip selected (${nsel})` : "Skip in loop"}</button>
        <button class="ghost danger" id="btn-del-sel">${nsel ? `Delete selected (${nsel})` : "Delete selected"}</button>
        <button class="ghost danger" id="btn-clear-all">Clear all</button>
      </span>
    </div>
    <div class="frames" id="frames">
      ${frames.map((f, i) => `
        <div class="cel ${i === state.cel ? "on" : ""} ${state.selected.has(f.id) ? "sel" : ""} ${isCelOff(f) ? "off" : ""} ${state.celXforms?.[f.id] ? "clip-pending" : ""}" data-id="${esc(f.id)}" data-i="${i}">
          <div class="cel-top">
            <span class="idx">${String(i).padStart(2, "0")}</span>
            <button type="button" class="cel-skip ${isCelOff(f) ? "on" : ""}" data-skip="${esc(f.id)}" title="${isCelOff(f) ? "Include in Play and Push" : "Disable for Play and Push"}">${isCelOff(f) ? "OFF" : "ON"}</button>
            <button type="button" class="phs ${esc(f.phase || "none")}${f.phase_lock ? " locked" : ""}" data-phase="${esc(f.id)}" title="${f.phase_lock ? "Pinned. Tap to cycle startup / active / recovery." : "Tap to pin startup / active / recovery."}">${phaseMark(f.phase)}</button>
          </div>
          <div class="cel-shot">
            <img src="${esc(frameSrc(f))}" alt="" draggable="false">
            ${(clipModeOn() || i === state.cel || state.selected.has(f.id)) ? `<button type="button" class="cel-clip ${clipModeOn() && i === state.cel ? "on" : ""}" data-clip-mode data-clip-id="${esc(f.id)}" title="This cel only. CLIP stays on; pick another cel to edit that one from its own place.">CLIP</button>` : ""}
            <span class="cel-range idle" data-range="${i}" title="Does this picture hit the opponent at the current distance?">—</span>
          </div>
          <div class="hold" title="Hold in 60 Hz ticks">
            <span class="hold-lab">Hold</span>
            <button type="button" class="hold-btn" data-hold-d="-1" data-hold-id="${esc(f.id)}">−</button>
            <input type="number" min="1" max="600" value="${f.ticks}" data-tick="${esc(f.id)}" title="How long this cel stays on, in 60 Hz ticks"/>
            <button type="button" class="hold-btn" data-hold-d="1" data-hold-id="${esc(f.id)}">+</button>
            <b class="hold-sec" data-hold-sec="${esc(f.id)}">${holdSec(f.ticks)}s</b>
          </div>
        </div>`).join("")}
      <div class="add-cel" id="add-cel"><span class="add-full">Tap to<br>add cels</span><span class="add-short">Add</span></div>
    </div>`;
  $("replace-mode").onchange = (e) => { state.replace = e.target.checked; };
  $("btn-pick").onclick = () => $("file-pick").click();
  if ($("btn-dup-sel")) $("btn-dup-sel").onclick = () => duplicateSelected();
  $("btn-del-sel").onclick = deleteSelected;
  if ($("btn-clear-all")) $("btn-clear-all").onclick = clearTimeline;
  if ($("btn-skip-sel")) $("btn-skip-sel").onclick = toggleSelectedSkip;
  if ($("btn-cel-more")) $("btn-cel-more").onclick = (e) => {
    e.stopPropagation();
    const list = $("tl-dd-list");
    if (list) list.hidden = !list.hidden;
  };
  if ($("tl-dd-list")) $("tl-dd-list").onclick = (e) => {
    const act = e.target.closest("button")?.dataset.act;
    hideCelMenus();
    if (act === "dup") duplicateSelected();
    if (act === "skip") toggleSelectedSkip();
    if (act === "del") deleteSelected();
    if (act === "clear") clearTimeline();
  };
  $("add-cel").onclick = () => $("file-pick").click();
  bindTimelineDrag();
  applyLayout(state.layout);
  restoreTimelineScroll(tlSameClip ? tlPrevScroll : 0, !tlSameClip || tlCelChanged);
  state._tlScrollKey = tlKey;
  state._tlScrollCel = state.cel;
}

function restoreTimelineScroll(left, reveal) {
  const rail = $("frames");
  if (!rail) return;
  const apply = () => {
    if ($("frames") !== rail) return;
    rail.scrollLeft = left;
    if (reveal) revealPlayhead(true);
  };
  apply();
  // Cel widths can settle a frame later (refreshCelSize / layout); re-apply once
  // unless the user already scrolled the new strip themselves.
  const want = rail.scrollLeft;
  requestAnimationFrame(() => { if (rail.scrollLeft === want || rail.scrollLeft === 0) apply(); });
}

function syncCelChrome() {
  document.querySelectorAll("#frames .cel").forEach((el) => {
    const i = Number(el.dataset.i);
    el.classList.toggle("on", i === state.cel);
    el.classList.toggle("sel", [...state.selected].map(String).includes(String(el.dataset.id)));
    const fr = (state.clip?.frames || [])[i];
    el.classList.toggle("off", isCelOff(fr));
    el.classList.toggle("clip-pending", !!(fr && state.celXforms?.[fr.id]));
    const clipBtn = el.querySelector("[data-clip-mode]");
    if (clipBtn) clipBtn.classList.toggle("on", clipModeOn() && i === state.cel);
    const skipBtn = el.querySelector(".cel-skip");
    if (skipBtn) {
      const off = isCelOff(fr);
      skipBtn.classList.toggle("on", off);
      skipBtn.textContent = off ? "OFF" : "ON";
      skipBtn.title = off ? "Include in Play and Push" : "Disable for Play and Push";
    }
  });
  if (typeof syncRangeChips === "function") syncRangeChips();
  const n = state.selected.size;
  const btn = $("btn-del-sel");
  if (btn) btn.textContent = n ? `Delete selected (${n})` : "Delete selected";
  const dup = $("btn-dup-sel");
  if (dup) dup.textContent = n ? `Duplicate (${n})` : "Duplicate";
  refreshCelSize();
}

function revealPlayhead(force = false) {
  if (!force && !state.followPlayhead) return;
  const rail = $("frames");
  const on = rail?.querySelector(".cel.on");
  if (!rail || !on) return;
  const pad = 16;
  const left = on.offsetLeft - pad;
  const right = on.offsetLeft + on.offsetWidth + pad;
  if (left < rail.scrollLeft) rail.scrollLeft = left;
  else if (right > rail.scrollLeft + rail.clientWidth) rail.scrollLeft = right - rail.clientWidth;
}

function syncPlayhead() {
  syncCelChrome();
  revealPlayhead(false);
  syncInspectTimingPanel();
  refreshCelSize();
}

function syncInspectTimingPanel() {
  const fr = (state.clip?.frames || [])[state.cel];
  const celOff = $("cel-off");
  if (celOff && document.activeElement !== celOff) {
    celOff.checked = isCelOff(fr);
  }
  if (fr && $("hold-range") && document.activeElement !== $("hold-range")) {
    $("hold-range").value = String(fr.ticks);
    if ($("hold-range-v")) $("hold-range-v").textContent = `${fr.ticks} ticks · ${holdSec(fr.ticks)}s`;
  }
}

function syncPhaseButtons() {
  document.querySelectorAll("#frames .cel").forEach((el) => {
    const i = Number(el.dataset.i);
    const fr = (state.clip?.frames || [])[i];
    if (!fr) return;
    const btn = el.querySelector("button[data-phase]");
    if (!btn) return;
    const ph = fr.phase || "none";
    btn.className = `phs ${ph}${fr.phase_lock ? " locked" : ""}`;
    btn.innerHTML = phaseMark(ph);
    btn.title = fr.phase_lock
      ? "Pinned. Tap to cycle startup / active / recovery."
      : "Tap to pin startup / active / recovery.";
  });
  syncRangeChips();
}

function selectCel(index, opts = {}) {
  const frames = state.clip?.frames || [];
  const i = Math.max(0, Math.min(frames.length - 1, Number(index)));
  const fr = frames[i];
  if (!fr) return;
  const prevId = frames[state.cel]?.id;
  const celScope = applyScope() === "cel";
  // Write the edit made on the picture you are leaving (captured for THAT
  // picture), then park its look. The next picture never inherits it.
  if (prevId && prevId !== fr.id) {
    settleXformEdits();
    parkLiveForCurrentScope();
  }
  state.cel = i;
  if (!state.playing) {
    try { state.acc = tickAtCel(i, currentPlaySpec()); } catch { state.acc = 0; }
  }
  if (celScope) {
    state.xform.on = true;
    state.xform.canvas = true;
    if (!state.xform.clipOp) state.xform.clipOp = "all";
  }
  if ($("scrub")) $("scrub").value = String(i);
  if (opts.range) {
    const a = Number(state.selectAnchor ?? i);
    const lo = Math.min(a, i);
    const hi = Math.max(a, i);
    state.selected = new Set(frames.slice(lo, hi + 1).map((f) => f.id));
  } else if (opts.toggle) {
    if (state.selected.has(fr.id)) state.selected.delete(fr.id);
    else state.selected.add(fr.id);
    state.selectAnchor = i;
  } else if (opts.add) {
    state.selected.add(fr.id);
  } else {
    state.selected = new Set([fr.id]);
    state.selectAnchor = i;
  }
  updateReadout();
  syncCelChrome();
  revealPlayhead(true);
  const holdFr = frames[state.cel];
  if (holdFr && $("hold-range")) {
    $("hold-range").value = String(holdFr.ticks);
    if ($("hold-range-v")) $("hold-range-v").textContent = `${holdFr.ticks} ticks · ${holdSec(holdFr.ticks)}s`;
  }
  if (celScope) syncClipOpChrome();
  if (prevId !== fr.id) loadCelXform(fr.id);
  else draw();
}

async function applyOrder(order, keepId) {
  const keep = keepId || state.clip?.frames?.[state.cel]?.id;
  const res = await api("/api/reorder", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, order }),
  });
  if (!adoptClipResponse(res, state.fid, state.clipId, state.kind)) {
    state.clip = res;
    rememberClipCache(state.fid, state.clipId, state.kind, res);
  }
  const next = (state.clip.frames || []).findIndex((f) => f.id === keep);
  if (next >= 0) state.cel = next;
  afterClip(false);
}

async function commitReorder(id, to, after) {
  const prev = (state.clip?.frames || []).map((f) => f.id);
  const ids = prev.slice();
  const from = ids.indexOf(id);
  if (from < 0 || to < 0) return;
  let dest = after ? to + 1 : to;
  if (from === dest || from + 1 === dest) return;
  ids.splice(from, 1);
  if (dest > from) dest -= 1;
  ids.splice(dest, 0, id);
  const keep = state.clip.frames[state.cel]?.id || id;
  await applyOrder(ids, keep);
  pushHistory("Reorder", () => applyOrder(prev, keep), () => applyOrder(ids, keep));
}

function bindTimelineDrag() {
  const root = $("frames");
  let dragId = null;
  const clearOver = () => root.querySelectorAll(".drag-over, .drag-over-after").forEach((n) => {
    n.classList.remove("drag-over", "drag-over-after");
  });
  root.querySelectorAll(".cel").forEach((el) => {
    el.draggable = true;
    const resetDrag = () => { el.draggable = true; };
    el.addEventListener("pointerdown", (e) => {
      if (e.button === 2 || e.target.closest("input, button, .hold")) {
        el.draggable = false;
        return;
      }
      el.draggable = true;
    });
    el.addEventListener("pointerup", resetDrag);
    el.addEventListener("pointercancel", resetDrag);
    el.addEventListener("click", (e) => {
      if (e.target.closest("input, button, .hold")) return;
      selectCel(Number(el.dataset.i), {
        toggle: e.ctrlKey || e.metaKey,
        range: e.shiftKey,
      });
    });
    el.addEventListener("contextmenu", (e) => {
      e.preventDefault();
      e.stopPropagation();
      openCelMenu(e.clientX, e.clientY, Number(el.dataset.i), el.dataset.id);
    });
    el.addEventListener("dragstart", (e) => {
      if (e.target.closest("input, button, .hold")) { e.preventDefault(); return; }
      dragId = el.dataset.id;
      el.classList.add("dragging");
      e.dataTransfer.effectAllowed = "move";
      e.dataTransfer.setData("text/plain", dragId);
      if (!e.shiftKey && !e.ctrlKey && !e.metaKey) selectCel(Number(el.dataset.i), {});
    });
    el.addEventListener("dragend", () => {
      el.classList.remove("dragging");
      clearOver();
      dragId = null;
    });
    el.addEventListener("dragover", (e) => {
      e.preventDefault();
      if (!dragId || dragId === el.dataset.id) return;
      e.dataTransfer.dropEffect = "move";
      clearOver();
      const mid = el.getBoundingClientRect().left + el.offsetWidth / 2;
      el.classList.add(e.clientX > mid ? "drag-over-after" : "drag-over");
    });
    el.addEventListener("drop", async (e) => {
      e.preventDefault();
      e.stopPropagation();
      clearOver();
      if (e.dataTransfer?.files?.length) {
        await ingestDroppedFiles(e.dataTransfer.files, "insert", Number(el.dataset.i));
        return;
      }
      const id = dragId || e.dataTransfer.getData("text/plain");
      if (!id) return;
      const mid = el.getBoundingClientRect().left + el.offsetWidth / 2;
      await commitReorder(id, Number(el.dataset.i), e.clientX > mid);
    });
  });
  const add = $("add-cel");
  if (add) {
    add.addEventListener("dragover", (e) => {
      if (!dragId) return;
      e.preventDefault();
      add.classList.add("drag-over");
    });
    add.addEventListener("dragleave", () => add.classList.remove("drag-over"));
    add.addEventListener("drop", async (e) => {
      e.preventDefault();
      add.classList.remove("drag-over");
      if (e.dataTransfer?.files?.length) {
        await ingestDroppedFiles(e.dataTransfer.files);
        return;
      }
      const id = dragId || e.dataTransfer.getData("text/plain");
      const n = state.clip?.frames?.length || 0;
      if (id && n) await commitReorder(id, n - 1, true);
    });
  }
  root.querySelectorAll("input[data-tick]").forEach((inp) => {
    inp.addEventListener("pointerdown", (e) => e.stopPropagation());
    inp.addEventListener("input", () => setFrameHold(inp.dataset.tick, inp.value, false));
    inp.addEventListener("change", () => setFrameHold(inp.dataset.tick, inp.value, true));
  });
  root.querySelectorAll(".cel-skip").forEach((btn) => {
    btn.addEventListener("pointerdown", (e) => e.stopPropagation());
    btn.addEventListener("click", (e) => {
      e.preventDefault();
      e.stopPropagation();
      const fr = (state.clip?.frames || []).find((f) => f.id === btn.dataset.skip);
      if (!fr) return;
      setCelsOff([fr.id], !isCelOff(fr));
    });
  });
  root.querySelectorAll("[data-clip-mode]").forEach((btn) => {
    btn.addEventListener("pointerdown", (e) => e.stopPropagation());
    btn.addEventListener("click", (e) => {
      e.preventDefault();
      e.stopPropagation();
      toggleClipOnly(undefined, btn.dataset.clipId);
    });
  });
  root.querySelectorAll("button[data-phase]").forEach((btn) => {
    btn.addEventListener("pointerdown", (e) => e.stopPropagation());
    btn.addEventListener("click", (e) => {
      e.preventDefault();
      e.stopPropagation();
      cycleCelPhase(btn.dataset.phase);
    });
  });
  root.querySelectorAll(".hold-btn").forEach((btn) => {
    btn.addEventListener("pointerdown", (e) => e.stopPropagation());
    btn.addEventListener("click", (e) => {
      e.preventDefault();
      const fr = (state.clip?.frames || []).find((f) => f.id === btn.dataset.holdId);
      if (!fr) return;
      setFrameHold(fr.id, fr.ticks + Number(btn.dataset.holdD), true);
    });
  });
}

function soundFxFrom(sound) {
  const fx = sound?.fx || {};
  return {
    volume: Number(fx.volume ?? 0),
    eq_low: Number(fx.eq_low ?? 0),
    eq_mid: Number(fx.eq_mid ?? 0),
    eq_high: Number(fx.eq_high ?? 0),
    reverb: Number(fx.reverb ?? 0),
    echo: Number(fx.echo ?? 0),
    chorus: Number(fx.chorus ?? 0),
    limiter: Number(fx.limiter ?? 0),
    lim_on: Number(fx.lim_on ?? 0),
    lim_thresh: Number(fx.lim_thresh ?? 0),
    lim_ceil: Number(fx.lim_ceil ?? -0.3),
    lim_rel: Number(fx.lim_rel ?? 80),
    lim_gain: Number(fx.lim_gain ?? 0),
    pitch: Number(fx.pitch ?? 0),
    speed: Number(fx.speed ?? 1),
  };
}

function soundLayer(sound, kind) {
  return (sound?.layers || []).find((row) => row.id === kind) || { id: kind, has: false, name: "", gain: 0, mute: 0, library_id: "", url: "" };
}

function libraryGroups(sound) {
  const groups = {};
  for (const row of sound?.library || []) {
    (groups[row.group] ||= []).push(row);
  }
  return groups;
}

function soundPanelHtml(sound) {
  const s = sound || {};
  const fx = soundFxFrom(s);
  const fxRow = (id, label, min, max, val, unit, step = 0.5) =>
    `<label>${esc(label)} <input id="${id}" type="range" min="${min}" max="${max}" step="${step}" value="${val}"><span id="${id}-v">${val}${unit}</span></label>`;
  const voices = (s.voice || []).map((v) =>
    `<option value="${esc(v.key)}" ${s.hint?.key === v.key ? "selected" : ""}>${esc(v.key)}</option>`
  ).join("");
  const rec = soundLayer(s, "record");
  const imp = soundLayer(s, "import");
  const lib = soundLayer(s, "library");
  const groups = libraryGroups(s);
  const libOpts = Object.entries(groups).map(([group, rows]) =>
    `<optgroup label="${esc(group)}">${rows.map((row) =>
      `<option value="${esc(row.id)}" ${lib.library_id === row.id ? "selected" : ""}>${esc(row.name)} — ${esc(row.use)}</option>`
    ).join("")}</optgroup>`
  ).join("");
  const presets = (s.presets || []).map((p) =>
    `<button class="ghost snd-preset ${s.preset === p.id ? "on" : ""}" type="button" data-preset="${esc(p.id)}" title="${esc(p.hint || "")}">${esc(p.name)}</button>`
  ).join("");
  const now = s.has
    ? (s.name || "Layered clip sound")
    : (s.hint ? `Kit voice · ${s.hint.key}` : "No clip sound yet");
  return `
    <div class="sound-box">
      <h4>Clip sound</h4>
      <p class="sound-now">${esc(now)}</p>
      <p class="help">Three layers make one clip sound: a mic take, an imported file, and a stock hit from the studio library. Mute or gain each layer. Voice presets color the mix. Save writes the baked WAV into the game.</p>
      <div class="field"><label>Microphone</label>
        <div class="kv mic-row">
          <select id="snd-mic"><option value="">Detecting input…</option></select>
          <button class="gold" id="snd-rec" type="button">Record</button>
        </div>
        <div class="mic-meter"><i id="snd-meter"></i></div>
        <p class="help" id="snd-mic-name">Current input shows here once the browser lists devices.</p>
      </div>
      <div class="snd-layers">
        <div class="snd-layer">
          <b>1 · Recorded</b>
          <span>${esc(rec.has ? (rec.name || "Mic take") : "Empty")}</span>
          <div class="chips">
            <button class="ghost" id="snd-hear-rec" type="button" ${rec.url ? "" : "disabled"}>Hear</button>
            <button class="ghost danger" data-clear-layer="record" type="button" ${rec.has ? "" : "disabled"}>Clear</button>
          </div>
          <label>Gain <input id="snd-gain-record" type="range" min="-18" max="12" step="0.5" value="${rec.gain ?? 0}"><span>${Number(rec.gain || 0).toFixed(1)} dB</span></label>
          <label class="chk"><input id="snd-mute-record" type="checkbox" ${rec.mute ? "checked" : ""}/> Mute</label>
        </div>
        <div class="snd-layer">
          <b>2 · Imported</b>
          <span>${esc(imp.has ? (imp.name || "Imported") : "Empty")}</span>
          <div class="chips">
            <button class="ghost" id="snd-upload" type="button">Import file</button>
            <button class="ghost" id="snd-hear-imp" type="button" ${imp.url || s.source_url ? "" : "disabled"}>Hear</button>
            <button class="ghost danger" data-clear-layer="import" type="button" ${imp.has ? "" : "disabled"}>Clear</button>
          </div>
          <label>Gain <input id="snd-gain-import" type="range" min="-18" max="12" step="0.5" value="${imp.gain ?? 0}"><span>${Number(imp.gain || 0).toFixed(1)} dB</span></label>
          <label class="chk"><input id="snd-mute-import" type="checkbox" ${imp.mute ? "checked" : ""}/> Mute</label>
        </div>
        <div class="snd-layer">
          <b>3 · Library</b>
          <span>${esc(lib.has ? (lib.name || lib.library_id) : "Empty")}</span>
          <select id="snd-lib"><option value="">None</option>${libOpts}</select>
          <div class="chips">
            <button class="ghost" id="snd-hear-lib" type="button" ${lib.url ? "" : "disabled"}>Hear</button>
            <button class="ghost danger" data-clear-layer="library" type="button" ${lib.has ? "" : "disabled"}>Clear</button>
          </div>
          <label>Gain <input id="snd-gain-library" type="range" min="-18" max="12" step="0.5" value="${lib.gain ?? -2}"><span>${Number(lib.gain ?? -2).toFixed(1)} dB</span></label>
          <label class="chk"><input id="snd-mute-library" type="checkbox" ${lib.mute ? "checked" : ""}/> Mute</label>
        </div>
      </div>
      <div class="chips">
        <button class="gold" id="snd-hear" type="button">Hear mix</button>
        <button class="ghost" id="snd-hint" type="button" ${s.hint?.url || voices ? "" : "disabled"}>Hear kit voice</button>
        <button class="ghost danger" id="snd-clear" type="button" ${s.has ? "" : "disabled"}>Remove all</button>
      </div>
      <div class="field" style="margin-top:8px"><label>Voice effect</label>
        <div class="chips snd-presets">${presets}</div>
      </div>
      <div class="field" style="margin-top:8px"><label>Use a fighter voice as import</label>
        <div class="kv">
          <select id="snd-voice">${voices || "<option value=\"\">No voices on disk</option>"}</select>
          <button class="ghost" id="snd-use-voice" type="button" ${voices ? "" : "disabled"}>Use</button>
        </div>
      </div>
      <div class="eq-graph" title="Drag the Low / Mid / High dots to boost or cut">
        <canvas id="snd-eq" width="280" height="120"></canvas>
        <div class="eq-labs">
          <span>Low <b id="eq-lab-low">0.0</b></span>
          <span>Mid <b id="eq-lab-mid">0.0</b></span>
          <span>High <b id="eq-lab-high">0.0</b></span>
        </div>
        <p class="help">Drag the dots on the graph to set low, mid, and high.</p>
      </div>
      <div class="sliders">
        ${fxRow("snd-vol", "Volume", -24, 12, fx.volume, " dB")}
        ${fxRow("snd-rev", "Reverb", 0, 100, fx.reverb, "")}
        ${fxRow("snd-echo", "Echo", 0, 100, fx.echo, "")}
        ${fxRow("snd-chor", "Chorus", 0, 100, fx.chorus, "")}
        ${fxRow("snd-pit", "Pitch", -12, 12, fx.pitch, " st")}
        ${fxRow("snd-spd", "Speed", 50, 200, Math.round(fx.speed * 100), "", 1)}
      </div>
      <div class="lim-box">
        <div class="lim-head">
          <label class="chk"><input id="snd-lim-on" type="checkbox" ${fx.lim_on ? "checked" : ""}/> Limiter</label>
          <span class="lim-gr-lab">GR <b id="snd-lim-gr">0.0</b> dB</span>
        </div>
        <p class="help">Brickwall limiter. Threshold is where it grabs, ceiling is the max peak, release is how fast it lets go, makeup adds level after.</p>
        <div class="lim-row">
          <canvas id="snd-lim" width="56" height="92"></canvas>
          <div class="lim-knobs sliders">
            ${fxRow("snd-lim-th", "Thresh", -24, 0, fx.lim_thresh, " dB", 0.1)}
            ${fxRow("snd-lim-ce", "Ceiling", -3, 0, fx.lim_ceil, " dB", 0.1)}
            ${fxRow("snd-lim-rl", "Release", 10, 400, fx.lim_rel, " ms", 1)}
            ${fxRow("snd-lim-mk", "Makeup", 0, 12, fx.lim_gain, " dB", 0.1)}
          </div>
        </div>
      </div>
      <div class="chips">
        <button class="gold solid" id="snd-save" type="button" ${s.has || s.source_url || s.hint || voices ? "" : "disabled"}>Save mix</button>
      </div>
    </div>
  `;
}

function selectedVoiceKey() {
  return $("snd-voice")?.value || "";
}

function selectedVoiceUrl() {
  const key = selectedVoiceKey();
  const hit = (state.clip?.sound?.voice || []).find((v) => v.key === key);
  return hit?.url || "";
}

function readSoundFx() {
  const num = (id, fallback) => $(id) ? Number($(id).value) : fallback;
  return {
    volume: num("snd-vol", 0),
    eq_low: Number(sndEq.low || 0),
    eq_mid: Number(sndEq.mid || 0),
    eq_high: Number(sndEq.high || 0),
    reverb: num("snd-rev", 0),
    echo: num("snd-echo", 0),
    chorus: num("snd-chor", 0),
    limiter: $("snd-lim-on")?.checked ? 100 : 0,
    lim_on: $("snd-lim-on")?.checked ? 1 : 0,
    lim_thresh: num("snd-lim-th", 0),
    lim_ceil: num("snd-lim-ce", -0.3),
    lim_rel: num("snd-lim-rl", 80),
    lim_gain: num("snd-lim-mk", 0),
    pitch: num("snd-pit", 0),
    speed: num("snd-spd", 100) / 100,
  };
}

function bindSoundFxLabels() {
  const map = [
    ["snd-vol", " dB"],
    ["snd-rev", ""], ["snd-echo", ""], ["snd-chor", ""],
    ["snd-lim-th", " dB"], ["snd-lim-ce", " dB"], ["snd-lim-rl", " ms"], ["snd-lim-mk", " dB"],
    ["snd-pit", " st"],
  ];
  for (const [id, unit] of map) {
    const el = $(id);
    if (!el) continue;
    const lab = $(`${id}-v`);
    el.oninput = () => {
      if (lab) lab.textContent = `${Number(el.value).toFixed(id === "snd-lim-rl" ? 0 : 1)}${unit}`;
      drawEqGraph();
      drawLimMeters();
    };
    if (lab && (id.startsWith("snd-lim-") || id === "snd-vol")) {
      lab.textContent = `${Number(el.value).toFixed(id === "snd-lim-rl" ? 0 : 1)}${unit}`;
    }
  }
  if ($("snd-lim-on")) $("snd-lim-on").onchange = () => drawLimMeters();
  const spd = $("snd-spd");
  const spdLab = $("snd-spd-v");
  if (spd && spdLab) {
    const show = () => { spdLab.textContent = `${(Number(spd.value) / 100).toFixed(2)}×`; };
    spd.oninput = show;
    show();
  }
}

let clipAudio = null;
const sndEq = { low: 0, mid: 0, high: 0 };
const EQ_BANDS = [
  { key: "low", t: 0.12, color: "#4ec4ff" },
  { key: "mid", t: 0.5, color: "#edc261" },
  { key: "high", t: 0.88, color: "#ff8a6b" },
];
const sndVis = {
  ctx: null,
  analyser: null,
  src: null,
  freq: null,
  wave: null,
  peaks: null,
  blobUrl: null,
  gr: 0,
  out: 0,
  eqDrag: null,
};

function syncSndEqFromClip() {
  const fx = soundFxFrom(state.clip?.sound);
  sndEq.low = Number(fx.eq_low || 0);
  sndEq.mid = Number(fx.eq_mid || 0);
  sndEq.high = Number(fx.eq_high || 0);
  syncEqLabs();
}

function syncEqLabs() {
  for (const band of EQ_BANDS) {
    const el = $(`eq-lab-${band.key}`);
    if (el) el.textContent = `${Number(sndEq[band.key] || 0).toFixed(1)}`;
  }
}

function eqLayout(canvas) {
  const cssW = Math.max(160, canvas.clientWidth || 280);
  const cssH = canvas.clientHeight || 120;
  const dpr = Math.min(2, window.devicePixelRatio || 1);
  const padX = 16;
  const padTop = 12;
  const padBot = 14;
  return {
    cssW,
    cssH,
    dpr,
    css: { x: padX, y: padTop, w: cssW - padX * 2, h: cssH - padTop - padBot },
    px: { x: padX * dpr, y: padTop * dpr, w: (cssW - padX * 2) * dpr, h: (cssH - padTop - padBot) * dpr },
  };
}

function eqYFromGain(gain, box) {
  return box.y + ((12 - Number(gain || 0)) / 24) * box.h;
}

function eqGainFromY(y, box) {
  return Math.max(-12, Math.min(12, 12 - ((y - box.y) / Math.max(1, box.h)) * 24));
}

function soundAudioCtx() {
  if (!sndVis.ctx) sndVis.ctx = new (window.AudioContext || window.webkitAudioContext)();
  return sndVis.ctx;
}

function attachSoundAnalyser(el) {
  const ctx = soundAudioCtx();
  if (ctx.state === "suspended") ctx.resume();
  try { sndVis.src?.disconnect(); } catch (_) {}
  sndVis.src = ctx.createMediaElementSource(el);
  if (!sndVis.analyser) {
    sndVis.analyser = ctx.createAnalyser();
    sndVis.analyser.fftSize = 256;
    sndVis.analyser.smoothingTimeConstant = 0.7;
    sndVis.freq = new Uint8Array(sndVis.analyser.frequencyBinCount);
    sndVis.wave = new Uint8Array(sndVis.analyser.fftSize);
    sndVis.peaks = new Float32Array(24);
  }
  sndVis.src.connect(sndVis.analyser);
  sndVis.analyser.connect(ctx.destination);
}

function stopClipSound() {
  if (clipAudio) {
    try { clipAudio.pause(); } catch (_) {}
    try { clipAudio.src = ""; } catch (_) {}
    clipAudio = null;
  }
  try { sndVis.src?.disconnect(); } catch (_) {}
  sndVis.src = null;
  if (sndVis.blobUrl) {
    URL.revokeObjectURL(sndVis.blobUrl);
    sndVis.blobUrl = null;
  }
  sndVis.gr = 0;
  sndVis.out = 0;
  drawEqGraph();
  drawLimMeters();
}

async function playSoundElement(el) {
  // Browser autoplay policy: never start audio before the first user gesture (page-load autoplay of a clip).
  if (navigator.userActivation && !navigator.userActivation.hasBeenActive) return;
  clipAudio = el;
  clipAudio.crossOrigin = "anonymous";
  attachSoundAnalyser(clipAudio);
  clipAudio.onended = () => {
    clipAudio = null;
    sndVis.gr *= 0.2;
    drawEqGraph();
    drawLimMeters();
  };
  try { await clipAudio.play(); } catch (e) { if (e && e.name === "NotAllowedError") { clipAudio = null; return; } throw e; }
}

function eqGainAt(t) {
  const low = Number(sndEq.low || 0);
  const mid = Number(sndEq.mid || 0);
  const high = Number(sndEq.high || 0);
  const l = Math.exp(-((t - 0.12) ** 2) / 0.045);
  const m = Math.exp(-((t - 0.5) ** 2) / 0.03);
  const h = Math.exp(-((t - 0.88) ** 2) / 0.04);
  return (low * l + mid * m + high * h) / 12;
}

function eqBandHits(canvas) {
  const lay = eqLayout(canvas);
  return EQ_BANDS.map((band) => {
    const gain = Number(sndEq[band.key] || 0);
    return {
      key: band.key,
      color: band.color,
      cssX: lay.css.x + band.t * lay.css.w,
      cssY: eqYFromGain(gain, lay.css),
      pxX: lay.px.x + band.t * lay.px.w,
      pxY: eqYFromGain(gain, lay.px),
      gain,
    };
  });
}

function hitEqBand(canvas, e) {
  const r = canvas.getBoundingClientRect();
  const x = e.clientX - r.left;
  const y = e.clientY - r.top;
  let best = null;
  let bestD = 22;
  for (const band of eqBandHits(canvas)) {
    const d = Math.hypot(x - band.cssX, y - band.cssY);
    if (d < bestD) {
      bestD = d;
      best = band.key;
    }
  }
  return best;
}

function applyEqPointer(canvas, e) {
  const key = sndVis.eqDrag;
  if (!key) return;
  const lay = eqLayout(canvas);
  const r = canvas.getBoundingClientRect();
  sndEq[key] = Math.round(eqGainFromY(e.clientY - r.top, lay.css) * 10) / 10;
  syncEqLabs();
  drawEqGraph();
}

function bindEqGraph() {
  const canvas = $("snd-eq");
  if (!canvas) return;
  canvas.onpointerdown = (e) => {
    const key = hitEqBand(canvas, e);
    if (!key) return;
    e.preventDefault();
    sndVis.eqDrag = key;
    canvas.style.cursor = "grabbing";
    try { canvas.setPointerCapture(e.pointerId); } catch (_) {}
    applyEqPointer(canvas, e);
  };
  canvas.onpointermove = (e) => {
    if (sndVis.eqDrag) {
      canvas.style.cursor = "grabbing";
      applyEqPointer(canvas, e);
      return;
    }
    canvas.style.cursor = hitEqBand(canvas, e) ? "grab" : "default";
  };
  const end = () => {
    sndVis.eqDrag = null;
    canvas.style.cursor = "default";
  };
  canvas.onpointerup = end;
  canvas.onpointercancel = end;
}

function drawEqGraph() {
  const canvas = $("snd-eq");
  if (!canvas) return;
  const lay = eqLayout(canvas);
  const dpr = lay.dpr;
  if (canvas.width !== Math.round(lay.cssW * dpr) || canvas.height !== Math.round(lay.cssH * dpr)) {
    canvas.width = Math.round(lay.cssW * dpr);
    canvas.height = Math.round(lay.cssH * dpr);
  }
  const w = canvas.width;
  const h = canvas.height;
  const box = lay.px;
  const g = canvas.getContext("2d");
  g.clearRect(0, 0, w, h);
  g.fillStyle = "#0b0f16";
  g.fillRect(0, 0, w, h);
  g.strokeStyle = "rgba(237,194,97,0.12)";
  g.lineWidth = 1;
  for (let i = 0; i <= 4; i++) {
    const y = box.y + box.h * (i / 4);
    g.beginPath();
    g.moveTo(box.x, y);
    g.lineTo(box.x + box.w, y);
    g.stroke();
  }
  const zeroY = eqYFromGain(0, box);
  g.strokeStyle = "rgba(237,194,97,0.28)";
  g.beginPath();
  g.moveTo(box.x, zeroY);
  g.lineTo(box.x + box.w, zeroY);
  g.stroke();
  const bars = 24;
  const gap = 2 * dpr;
  const bw = (box.w - gap * (bars - 1)) / bars;
  const live = !!(sndVis.analyser && clipAudio && !clipAudio.paused);
  if (live) sndVis.analyser.getByteFrequencyData(sndVis.freq);
  if (!sndVis.peaks || sndVis.peaks.length !== bars) sndVis.peaks = new Float32Array(bars);
  const bins = sndVis.freq;
  for (let i = 0; i < bars; i++) {
    let level = 0;
    if (live && bins) {
      const lo = Math.floor(((i / bars) ** 1.55) * bins.length * 0.72);
      const hi = Math.max(lo + 1, Math.floor((((i + 1) / bars) ** 1.55) * bins.length * 0.72));
      let sum = 0;
      for (let k = lo; k < hi && k < bins.length; k++) sum += bins[k];
      level = (sum / (hi - lo)) / 255;
    }
    sndVis.peaks[i] = Math.max(level, (sndVis.peaks[i] || 0) * 0.8);
    const t = i / (bars - 1);
    const boost = 0.12 + Math.max(0, eqGainAt(t)) * 0.22;
    const height = Math.max(2 * dpr, (sndVis.peaks[i] * 0.88 + boost * 0.12) * box.h);
    const x = box.x + i * (bw + gap);
    const y = box.y + box.h - height;
    const grad = g.createLinearGradient(0, y, 0, box.y + box.h);
    grad.addColorStop(0, "#fff0b8");
    grad.addColorStop(0.5, "#edc261");
    grad.addColorStop(1, "#4ec4ff");
    g.fillStyle = grad;
    g.fillRect(x, y, Math.max(1, bw), height);
  }
  g.beginPath();
  g.strokeStyle = "rgba(78,196,255,0.95)";
  g.lineWidth = 1.6 * dpr;
  const steps = 48;
  for (let i = 0; i <= steps; i++) {
    const t = i / steps;
    const x = box.x + t * box.w;
    const y = eqYFromGain(eqGainAt(t) * 12, box);
    if (i === 0) g.moveTo(x, y);
    else g.lineTo(x, y);
  }
  g.stroke();
  for (const band of eqBandHits(canvas)) {
    const active = sndVis.eqDrag === band.key;
    g.beginPath();
    g.strokeStyle = `${band.color}66`;
    g.lineWidth = dpr;
    g.moveTo(band.pxX, box.y);
    g.lineTo(band.pxX, box.y + box.h);
    g.stroke();
    g.beginPath();
    g.fillStyle = band.color;
    g.strokeStyle = "#fff8e8";
    g.lineWidth = 1.5 * dpr;
    g.arc(band.pxX, band.pxY, (active ? 7 : 5.5) * dpr, 0, Math.PI * 2);
    g.fill();
    g.stroke();
  }
}

function updateLimMetersFromAudio() {
  const live = !!(sndVis.analyser && clipAudio && !clipAudio.paused);
  let peak = 0;
  if (live) {
    sndVis.analyser.getByteTimeDomainData(sndVis.wave);
    for (let i = 0; i < sndVis.wave.length; i++) {
      peak = Math.max(peak, Math.abs(sndVis.wave[i] / 128 - 1));
    }
  }
  sndVis.out = live ? Math.max(peak, sndVis.out * 0.86) : sndVis.out * 0.82;
  const on = $("snd-lim-on")?.checked;
  const thresh = 10 ** (Number($("snd-lim-th")?.value || 0) / 20);
  let gr = 0;
  if (on && peak > thresh && peak > 1e-5) gr = 20 * Math.log10(peak / thresh);
  sndVis.gr = live ? Math.max(gr, sndVis.gr * 0.78) : sndVis.gr * 0.8;
}

function drawLimMeters() {
  const canvas = $("snd-lim");
  if (!canvas) return;
  updateLimMetersFromAudio();
  const g = canvas.getContext("2d");
  const w = canvas.width;
  const h = canvas.height;
  g.clearRect(0, 0, w, h);
  g.fillStyle = "#0b0f16";
  g.fillRect(0, 0, w, h);
  const outH = Math.max(1, sndVis.out * (h - 16));
  const grH = Math.max(1, Math.min(1, sndVis.gr / 12) * (h - 16));
  g.fillStyle = sndVis.out > 0.95 ? "#ff5d6c" : sndVis.out > 0.8 ? "#edc261" : "#5ee0a0";
  g.fillRect(8, h - 12 - outH, 14, outH);
  g.fillStyle = "#edc261";
  g.fillRect(32, 8, 14, grH);
  g.strokeStyle = "rgba(237,194,97,0.28)";
  g.strokeRect(8, 8, 14, h - 16);
  g.strokeRect(32, 8, 14, h - 16);
  g.fillStyle = "#8b95a8";
  g.font = "8px Segoe UI, sans-serif";
  g.fillText("OUT", 6, h - 2);
  g.fillText("GR", 32, h - 2);
  const lab = $("snd-lim-gr");
  if (lab) lab.textContent = sndVis.gr.toFixed(1);
}

async function playUrl(url) {
  stopClipSound();
  if (!url) return;
  const el = new Audio(withToken(url));
  el.currentTime = 0;
  try { await playSoundElement(el); } catch (err) { toast(err.message || "Could not play."); }
}

async function playMixPreview(opts) {
  if (!state.fid || !state.clipId) return;
  const s = state.clip?.sound;
  const key = selectedVoiceKey();
  if (!(s?.source_url || s?.has || s?.hint?.url || key || (s?.layers || []).some((row) => row.has && !row.mute))) {
    toast("No sound on this clip yet.");
    return;
  }
  if (!(opts && opts.quiet)) toast("Mixing…");
  const res = await fetch(withToken("/api/sound/preview"), {
    method: "POST",
    headers: tokenHeaders({ "Content-Type": "application/json" }),
    body: JSON.stringify({
      fighter: state.fid,
      clip: state.clipId,
      kind: state.kind,
      fx: readSoundFx(),
      key,
      preset: s?.preset || "clean",
    }),
  });
  if (!res.ok) {
    const body = await res.json().catch(() => ({}));
    throw new Error(body.error || "Preview failed.");
  }
  const blob = await res.blob();
  stopClipSound();
  sndVis.blobUrl = URL.createObjectURL(blob);
  const el = new Audio(sndVis.blobUrl);
  await playSoundElement(el);
}

async function cueClipSound() {
  const s = state.clip?.sound;
  if (!s) return;
  if (s.mix_url || s.source_url || s.has || s.hint?.url) {
    try { await playMixPreview({ quiet: true }); } catch (err) { toast(err.message || String(err)); }
  }
}

async function uploadClipSound(file, layer = "import") {
  if (!file || !state.fid || !state.clipId) return;
  toast(layer === "record" ? "Saving take…" : "Loading audio…");
  const wav = await fileToWav(file);
  const fd = new FormData();
  fd.append("fighter", state.fid);
  fd.append("clip", state.clipId);
  fd.append("kind", state.kind || "clip");
  fd.append("layer", layer);
  fd.append("file", wav, (file.name.replace(/\.[^.]+$/, "") || layer) + ".wav");
  const res = await withHistory(layer === "record" ? "Record clip sound" : "Import clip sound", () => fetch(withToken("/api/sound/upload"), { method: "POST", headers: tokenHeaders(), body: fd }).then((r) => r.json()));
  if (res.error) throw new Error(res.error);
  state.clip = res;
  afterClip(false);
  toast(layer === "record" ? "Mic take layered on this clip." : "Imported file layered on this clip.", true);
}

async function postSoundLayer(payload) {
  state.clip = await withHistory("Clip sound layer", () => api("/api/sound/layer", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, ...payload }),
  }));
  afterClip(false);
}

const micState = {
  devices: [],
  deviceId: localStorage.getItem("studio-mic") || "",
  rec: null,
  stream: null,
  chunks: [],
  meter: null,
  raf: 0,
};

async function refreshMics(force) {
  if (!navigator.mediaDevices?.enumerateDevices) {
    if ($("snd-mic")) $("snd-mic").innerHTML = `<option value="">No mic API</option>`;
    return;
  }
  if (force) {
    try {
      const tmp = await navigator.mediaDevices.getUserMedia({
        audio: micState.deviceId ? { deviceId: { exact: micState.deviceId } } : true,
      });
      tmp.getTracks().forEach((t) => t.stop());
    } catch (err) {
      if ($("snd-mic-name")) $("snd-mic-name").textContent = err.message || "Mic permission denied.";
    }
  }
  const all = await navigator.mediaDevices.enumerateDevices();
  micState.devices = all.filter((d) => d.kind === "audioinput");
  const sel = $("snd-mic");
  if (!sel) return;
  if (!micState.devices.length) {
    sel.innerHTML = `<option value="">No input device found</option>`;
    return;
  }
  if (!micState.deviceId || !micState.devices.some((d) => d.deviceId === micState.deviceId)) {
    micState.deviceId = micState.devices[0].deviceId;
  }
  sel.innerHTML = micState.devices.map((d) =>
    `<option value="${esc(d.deviceId)}" ${d.deviceId === micState.deviceId ? "selected" : ""}>${esc(d.label || "Microphone")}</option>`
  ).join("");
  const cur = micState.devices.find((d) => d.deviceId === micState.deviceId);
  if ($("snd-mic-name")) $("snd-mic-name").textContent = `Current input · ${cur?.label || "Microphone"}`;
}

function stopMicMeter() {
  if (micState.raf) cancelAnimationFrame(micState.raf);
  micState.raf = 0;
  if (micState.meter) {
    try { micState.meter.ctx.close(); } catch {}
  }
  micState.meter = null;
  const bar = $("snd-meter");
  if (bar) bar.style.width = "0%";
}

function watchMicLevel(stream) {
  const ctx = new (window.AudioContext || window.webkitAudioContext)();
  const src = ctx.createMediaStreamSource(stream);
  const anal = ctx.createAnalyser();
  anal.fftSize = 256;
  src.connect(anal);
  const buf = new Uint8Array(anal.frequencyBinCount);
  micState.meter = { ctx, anal };
  const tick = () => {
    anal.getByteTimeDomainData(buf);
    let peak = 0;
    for (let i = 0; i < buf.length; i++) peak = Math.max(peak, Math.abs(buf[i] - 128));
    const bar = $("snd-meter");
    if (bar) bar.style.width = `${Math.min(100, (peak / 128) * 140)}%`;
    micState.raf = requestAnimationFrame(tick);
  };
  tick();
}

async function toggleMicRecord() {
  if (micState.rec) {
    micState.rec.stop();
    return;
  }
  await refreshMics(true);
  const stream = await navigator.mediaDevices.getUserMedia({
    audio: {
      deviceId: micState.deviceId ? { exact: micState.deviceId } : undefined,
      echoCancellation: false,
      noiseSuppression: false,
      autoGainControl: false,
    },
  });
  micState.stream = stream;
  micState.chunks = [];
  const rec = new MediaRecorder(stream);
  micState.rec = rec;
  rec.ondataavailable = (e) => { if (e.data && e.data.size) micState.chunks.push(e.data); };
  rec.onstop = async () => {
    stopMicMeter();
    stream.getTracks().forEach((t) => t.stop());
    micState.rec = null;
    micState.stream = null;
    const btn = $("snd-rec");
    if (btn) btn.textContent = "Record";
    const blob = new Blob(micState.chunks, { type: rec.mimeType || "audio/webm" });
    if (!blob.size) {
      toast("Nothing was recorded.");
      return;
    }
    try {
      await uploadClipSound(new File([blob], "mic-take.webm"), "record");
    } catch (err) {
      toast(err.message || String(err));
    }
  };
  rec.start();
  watchMicLevel(stream);
  const btn = $("snd-rec");
  if (btn) btn.textContent = "Stop";
  toast("Recording… press Stop when the take is done.");
}

async function fileToWav(file) {
  const ctx = new (window.AudioContext || window.webkitAudioContext)();
  const decoded = await ctx.decodeAudioData(await file.arrayBuffer());
  const sr = 22050;
  const length = Math.max(1, Math.floor(decoded.duration * sr));
  const offline = new OfflineAudioContext(1, length, sr);
  const src = offline.createBufferSource();
  src.buffer = decoded;
  src.connect(offline.destination);
  src.start(0);
  const rendered = await offline.startRendering();
  const pcm = rendered.getChannelData(0);
  const buf = new ArrayBuffer(44 + pcm.length * 2);
  const view = new DataView(buf);
  const wstr = (o, s) => { for (let i = 0; i < s.length; i++) view.setUint8(o + i, s.charCodeAt(i)); };
  wstr(0, "RIFF");
  view.setUint32(4, 36 + pcm.length * 2, true);
  wstr(8, "WAVE");
  wstr(12, "fmt ");
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, 1, true);
  view.setUint32(24, sr, true);
  view.setUint32(28, sr * 2, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  wstr(36, "data");
  view.setUint32(40, pcm.length * 2, true);
  let o = 44;
  for (let i = 0; i < pcm.length; i++, o += 2) {
    const s = Math.max(-1, Math.min(1, pcm[i]));
    view.setInt16(o, s < 0 ? s * 32768 : s * 32767, true);
  }
  return new Blob([buf], { type: "audio/wav" });
}

function bindSoundPanel() {
  syncSndEqFromClip();
  bindSoundFxLabels();
  bindEqGraph();
  drawEqGraph();
  drawLimMeters();
  refreshMics(false);
  if ($("snd-mic")) {
    $("snd-mic").onchange = () => {
      micState.deviceId = $("snd-mic").value;
      localStorage.setItem("studio-mic", micState.deviceId);
      const cur = micState.devices.find((d) => d.deviceId === micState.deviceId);
      if ($("snd-mic-name")) $("snd-mic-name").textContent = `Current input · ${cur?.label || "Microphone"}`;
    };
    $("snd-mic").onfocus = () => refreshMics(true);
  }
  if ($("snd-rec")) $("snd-rec").onclick = () => toggleMicRecord().catch((err) => toast(err.message || String(err)));
  if ($("snd-hear")) $("snd-hear").onclick = () => playMixPreview().catch((err) => toast(err.message || String(err)));
  if ($("snd-hear-rec")) $("snd-hear-rec").onclick = () => playUrl(soundLayer(state.clip?.sound, "record").url);
  if ($("snd-hear-imp")) $("snd-hear-imp").onclick = () => playUrl(soundLayer(state.clip?.sound, "import").url || state.clip?.sound?.source_url);
  if ($("snd-hear-lib")) $("snd-hear-lib").onclick = () => playUrl(soundLayer(state.clip?.sound, "library").url);
  if ($("snd-hint")) $("snd-hint").onclick = () => playUrl(state.clip?.sound?.hint?.url || selectedVoiceUrl());
  if ($("snd-upload")) $("snd-upload").onclick = () => $("sound-pick")?.click();
  if ($("snd-lib")) $("snd-lib").onchange = async () => {
    const id = $("snd-lib").value;
    await postSoundLayer({ layer: "library", library_id: id });
    toast(id ? "Library layer set." : "Library layer cleared.", true);
  };
  for (const kind of ["record", "import", "library"]) {
    const gain = $(`snd-gain-${kind}`);
    if (gain) {
      const lab = gain.parentElement?.querySelector("span");
      gain.oninput = () => { if (lab) lab.textContent = `${Number(gain.value).toFixed(1)} dB`; };
      gain.onchange = () => postSoundLayer({ layer: kind, gain: Number(gain.value) });
    }
    const mute = $(`snd-mute-${kind}`);
    if (mute) mute.onchange = () => postSoundLayer({ layer: kind, mute: mute.checked });
  }
  document.querySelectorAll("[data-clear-layer]").forEach((btn) => {
    btn.onclick = async () => {
      await postSoundLayer({ layer: btn.dataset.clearLayer, clear: true });
      toast("Layer cleared.", true);
    };
  });
  document.querySelectorAll(".snd-preset").forEach((btn) => {
    btn.onclick = async () => {
      await postSoundLayer({ preset: btn.dataset.preset, apply_preset: true });
      toast(`${btn.textContent} voice on this mix.`, true);
    };
  });
  if ($("snd-clear")) $("snd-clear").onclick = async () => {
    if (!state.fid || !state.clipId) return;
    state.clip = await withHistory("Clear clip sound", () => api("/api/sound/clear", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind }),
    }));
    stopClipSound();
    afterClip(false);
    toast("Clip sound removed.", true);
  };
  if ($("snd-use-voice")) $("snd-use-voice").onclick = async () => {
    const key = $("snd-voice")?.value;
    if (!key) return;
    state.clip = await withHistory("Assign clip sound", () => api("/api/sound/assign", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, key }),
    }));
    afterClip(false);
    toast(`Using ${key} as the import layer.`, true);
  };
  if ($("snd-save")) $("snd-save").onclick = async () => {
    if (!state.fid || !state.clipId) return;
    toast("Saving mix…");
    state.clip = await withHistory("Save clip mix", () => api("/api/sound/fx", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        fighter: state.fid,
        clip: state.clipId,
        kind: state.kind,
        fx: readSoundFx(),
        key: selectedVoiceKey(),
        preset: state.clip?.sound?.preset || "clean",
      }),
    }));
    afterClip(false);
    toast("Mix saved into the game for this animation.", true);
  };
}

function inspectOpenSet() {
  if (state.inspectOpen instanceof Set) return state.inspectOpen;
  try {
    const rows = JSON.parse(localStorage.getItem("studio_inspect_open") || "[]");
    state.inspectOpen = new Set(Array.isArray(rows) ? rows : []);
  } catch {
    state.inspectOpen = new Set();
  }
  if (!localStorage.getItem("studio_box_help")) {
    state.inspectOpen.add("boxes");
    try {
      localStorage.setItem("studio_box_help", "1");
      localStorage.setItem("studio_inspect_open", JSON.stringify([...state.inspectOpen]));
    } catch {}
  }
  return state.inspectOpen;
}

function isInspectOpen(id) {
  return inspectOpenSet().has(id);
}

function toggleInspectOpen(id) {
  const set = inspectOpenSet();
  if (set.has(id)) set.delete(id);
  else set.add(id);
  try { localStorage.setItem("studio_inspect_open", JSON.stringify([...set])); } catch {}
}

function bubble(id, title, body) {
  const on = isInspectOpen(id);
  return `<section class="bubble ${on ? "open" : ""}" data-bubble="${esc(id)}">
    <button type="button" class="bubble-h" aria-expanded="${on ? "true" : "false"}">
      <span>${esc(title)}</span>
      <i></i>
    </button>
    <div class="bubble-b">${body}</div>
  </section>`;
}

function bindBubbles() {
  document.querySelectorAll("#inspect [data-bubble] .bubble-h").forEach((btn) => {
    btn.onclick = (e) => {
      e.preventDefault();
      const sec = btn.closest("[data-bubble]");
      if (!sec) return;
      toggleInspectOpen(sec.dataset.bubble);
      const on = isInspectOpen(sec.dataset.bubble);
      sec.classList.toggle("open", on);
      btn.setAttribute("aria-expanded", on ? "true" : "false");
    };
  });
}

function renderInspect() {
  const box = $("inspect");
  if (!state.fighter) { box.innerHTML = `<p class="help">Pick a fighter. Every roster member already has the shared skeleton plus their live specials, supers, and FX.</p>`; return; }
  const f = state.fighter;
  const s = state.clip?.slot;
  const stats = f.stats || {};
  if (state.xform.clipOp) inspectOpenSet().add(state.xform.clipOp);
  const meta = [
    f.identity || f.archetype || "",
    `STR ${stats.STR ?? "—"} · SPD ${stats.SPD ?? "—"} · DEF ${stats.DEF ?? "—"} · TECH ${stats.TECH ?? "—"}`,
    f.style?.name ? `Y · ${f.style.name} · ${(f.style.steps || []).join(" → ")}` : "",
  ].filter(Boolean).join(" · ");
  let html = `
    ${applyScopeHtml()}
    <div class="inspect-head">
      <h3>${esc(f.name)}</h3>
      <div class="inspect-meta">${esc(meta)}</div>
    </div>
    <div class="inspect-tools">
  `;
  if (s) {
    html += `
      <div class="inspect-clip"><b>${esc(s.label)}</b> <span>${esc(s.id)}</span>
        ${s.sound_only ? `<div class="help">Sound only. Frames are optional — the game holds idle if this clip is empty.</div>` : ""}
      </div>
      ${bubble("size", "Size", `
        <div class="field cel-size-box"><label>Selected H × W</label>
          <div id="cel-size">${celSizeInner()}</div>
          ${sizeLockControlsHtml()}
        </div>
      `)}
      ${bubble("timing", "Timing", `
        <p class="help">Startup / Active / Recovery are Versus’s clock (60 ticks = 1s). Play uses that same clock: the pictures stretch across those numbers, just like a fight. Holds still decide which picture sits on which part of the move. Smart ticks writes holds so they add up to those numbers.</p>
        <div class="field"><label>Notes</label>
          <textarea id="f-desc">${esc(state.clip.desc || s.desc || "")}</textarea>
        </div>
        <div class="row">
          <div class="field"><label>Startup</label><input id="f-su" type="number" value="${s.startup ?? ""}"></div>
          <div class="field"><label>Active</label><input id="f-ac" type="number" value="${s.active ?? ""}"></div>
          <div class="field"><label>Recovery</label><input id="f-rc" type="number" value="${s.recovery ?? ""}"></div>
        </div>
        <div class="row">
          <div class="field"><label>Command</label><input id="f-cmd" value="${esc(s.command || "")}" placeholder="236K"></div>
          <div class="field"><label>Kind</label>
            <select id="f-kind">${["", "strike", "dash", "rising", "teleport", "parry", "projectile", "grab", "buff", "divekick", "none"].map((k) =>
              `<option ${k === (s.move_kind || "") ? "selected" : ""}>${esc(k)}</option>`).join("")}</select>
          </div>
          <div class="field"><label>Budget</label><input id="f-budget" type="number" value="${s.budget ?? 8}"></div>
        </div>
        <div class="field"><label class="chk"><input id="f-loop" type="checkbox" ${state.clip.loop ? "checked" : ""}/> Loop in game</label>
          <p class="help">Saved on the clip for the game. Studio play uses the Loop box next to Play.</p>
        </div>
        <div class="field"><label class="chk"><input id="f-reverse" type="checkbox" ${state.clip.reverse ? "checked" : ""}/> Reverse sequence</label>
          <p class="help">Last cel plays first. Same Reverse box next to Play. Push writes it into the game.</p>
        </div>
        <div class="field"><label>Clip speed</label>
          <input id="f-speed" type="range" min="0" max="100" value="${speedToSlider(watchMultiplier())}">
          <b id="f-speed-val">${watchMultiplier().toFixed(2)}×</b>
          <p class="help">Same number as Watch. The last pace you set is kept when you log back in. Clips still at 1× pick up that pace (and Versus gets it on Push).</p>
        </div>
        <div class="field"><label class="chk"><input id="cel-off" type="checkbox" ${isCelOff((state.clip.frames || [])[state.cel]) ? "checked" : ""}/> Disable this cel (Play + game)</label>
          <p class="help">OFF stays on the timeline to edit, but Play/Loop skip it and Push leaves it out of Versus.</p>
        </div>
        <div class="field"><label>Hold this cel</label>
          <p class="help">How much of the clip this picture owns. Versus still plays the whole move in startup+active+recovery ticks — extra hold here does not make the attack slower in a fight. Apply hold uses the Apply to switch at the top.</p>
          <input id="hold-range" type="range" min="1" max="180" value="${Math.max(1, Number((state.clip.frames || [])[state.cel]?.ticks || 8))}">
          <b id="hold-range-v">${Math.max(1, Number((state.clip.frames || [])[state.cel]?.ticks || 8))} ticks · ${holdSec((state.clip.frames || [])[state.cel]?.ticks || 8)}s</b>
          <div class="chips">
            <button class="ghost" id="hold-sel">Apply hold</button>
          </div>
        </div>
        <div class="chips">
          <button class="ghost" id="btn-smart">Smart ticks from frame data</button>
          <button class="ghost" id="btn-save-meta">Save clip settings</button>
        </div>
      `)}
      ${bubble("boxes", "Range", `
        <p class="help">Turn on <b>Range</b> and <b>Opponent</b>. Drag the opponent closer or farther, or use the Distance slider (opponent spacing for the HIT / MISS test only - it is not your range). Each timeline picture shows HIT or MISS at that spacing — same rules the fight uses after Push.</p>
        <p class="help">SU / AC / RC badges are the clock: startup winds up, Active is when it can hit, recovery is too late. Kind matters: a throw only reaches 240, a fireball / thrown thing flies a lane, a punch needs the red box on them.</p>
        <p class="help">${(state.clip.frames || [])[state.cel]?.box?.authored ? "This picture uses the boxes you dragged (the next Scale / Move / Rotate re-fits them from the art)." : "This picture still uses an automatic guess from the drawing."}</p>
        <div class="chips">
          <button class="gold" id="box-refresh-all" type="button" title="Same as the gold Auto-fit button in the HIT / LATE box on the stage. Uses its Extend % and This cel / This move / All moves pick.">Auto-fit You + hit</button>
          <button class="ghost" id="box-copy-active" type="button">Copy onto active pictures</button>
          <button class="ghost" id="box-reset" type="button">Remeasure this cel</button>
        </div>
        <p class="help"><b>Extend</b> (now <b id="box-extend-note">${hitExtend()}%</b>, in the HIT / LATE box on the stage) is your reach padding: how far blue You + red hit grow past the pixels. Higher = reach a little further, 0 = tight. Both boxes re-fit from the current art automatically when you open a move, after every Scale / Move / Rotate, and when you let go of Extend - no need to open this panel or nudge the art.</p>
      `)}
      ${bubble("sound", "Sound", soundPanelHtml(state.clip.sound))}
      ${bubble("scale", "Scale", `
          <p class="help">Drag or use the slider. Apply to at the top is the target — This cel, this move, or every move. You do not pick a second target. Apply writes it into the pictures.</p>
        <div class="sliders">
          <label>Size <input id="cel-scale" type="range" min="25" max="250" value="${Math.round(((liveScale().x + liveScale().y) / 2) * 100)}"><span id="cel-scale-v">${Math.abs(liveScale().x - liveScale().y) < 0.01 ? `${liveScale().x.toFixed(2)}×` : `${liveScale().x.toFixed(2)}× ${liveScale().y.toFixed(2)}`}</span></label>
        </div>
        <div class="chips">
          <button class="gold" id="scale-apply">Apply</button>
          <button class="ghost" data-clip-scale="0.8">80%</button>
          <button class="ghost" data-clip-scale="1.2">120%</button>
        </div>
      `)}
      ${bubble("rotate", "Rotate", `
          <p class="help">Spins around the sprite’s own center. The Apply to switch at the top is the target.</p>
        <div class="sliders">
          <label>Turn <input id="cel-rotate" type="range" min="-180" max="180" step="1" value="${Math.round(state.celRotate || 0)}"><input id="cel-rotate-n" type="number" min="-180" max="180" step="1" value="${Math.round(state.celRotate || 0)}"><span id="cel-rotate-v">°</span></label>
        </div>
        <div class="chips">
          <button class="gold" id="rotate-apply">Apply</button>
          <button class="ghost" data-clip-rotate="-90">−90°</button>
          <button class="ghost" data-clip-rotate="90">+90°</button>
          <button class="ghost" data-clip-rotate="180">180°</button>
        </div>
      `)}
      ${bubble("move", "Move", `
        <div class="sliders">
          <label>Move X <input id="cel-move-x" type="range" min="-160" max="160" value="${Math.round(state.celMove?.x || 0)}"><span id="cel-move-v">${Math.round(state.celMove?.x || 0)}, ${Math.round(state.celMove?.y || 0)}</span></label>
          <label>Move Y <input id="cel-move-y" type="range" min="-160" max="160" value="${Math.round(state.celMove?.y || 0)}"></label>
        </div>
        <div class="chips">
          <button class="gold" id="move-apply">Apply</button>
          <button class="ghost" data-clip-nudge="l">←</button>
          <button class="ghost" data-clip-nudge="r">→</button>
          <button class="ghost" data-clip-nudge="u">↑</button>
          <button class="ghost" data-clip-nudge="d">↓</button>
        </div>
      `)}
      ${bubble("warp", "Warp", `
        <p class="help">Drag a diamond corner to pin that spot. Drag an edge to skew. Grow puffs the shape from the middle. Apply to at the top is the target.</p>
        <div class="sliders">
          <label>Skew X <input id="cel-skew-x" type="range" min="-80" max="80" value="${Math.round(warpMetrics().skewX)}"><span id="cel-skew-x-v">${Math.round(warpMetrics().skewX)}</span></label>
          <label>Skew Y <input id="cel-skew-y" type="range" min="-80" max="80" value="${Math.round(warpMetrics().skewY)}"><span id="cel-skew-y-v">${Math.round(warpMetrics().skewY)}</span></label>
          <label>Grow <input id="cel-grow" type="range" min="-60" max="60" value="${Math.round(warpMetrics().grow)}"><span id="cel-grow-v">${Math.round(warpMetrics().grow)}</span></label>
        </div>
        <div class="chips">
          <button class="gold" id="warp-apply">Apply</button>
          <button class="ghost" data-clip-grow="8">Grow</button>
          <button class="ghost" data-clip-grow="-8">Shrink</button>
          <button class="ghost" id="warp-reset">Reset warp</button>
        </div>
      `)}
      ${bubble("bake", "Bake", `
        <p class="help">The Apply to switch is the target. This cel, this move, or all moves. Switching it does not redo the last edit. Reset clears the current preview only. Apply writes the current look into that target.</p>
        <div class="chips">
          <button class="gold" id="xform-apply">Apply</button>
          <button class="ghost" id="scale-reset">Reset preview</button>
        </div>
      `)}
    `;
  }
  const pals = ensurePalettes();
  const slot = currentSlot();
  html += `
    ${bubble("alts", "Colors", `
      <p class="help">Four saved looks for this fighter. Click a slot, tune the hue bar, then save it. Character select switches these in the game.</p>
      <div class="alt-slots" id="alt-slots">
        ${pals.map((p, i) => `<button type="button" class="alt-slot ${i === state.alt ? "on" : ""}" data-pick-alt="${i}">
          <i style="background:${slotSwatch(p)}"></i>
          <b>${i + 1}</b>
          <span>${esc(p[0])}</span>
        </button>`).join("")}
      </div>
      <div class="field" style="margin-top:10px"><label>Slot name</label>
        <input id="alt-name" value="${esc(slot[0])}" maxlength="18">
      </div>
      <p class="help">Drag a slider or type the number. Hue and Cloth also take degrees.</p>
      <div class="sliders hue-sliders">
        <label class="hue-bar">Hue <input id="h-hue" type="range" min="-100" max="100" value="${Math.round(slot[1] * 100)}"><input id="h-hue-n" class="hue-num" type="number" min="-1" max="1" step="0.01" inputmode="decimal" value="${Number(slot[1]).toFixed(2)}" title="Hue shift −1.00 to 1.00"><input id="h-hue-d" class="hue-deg" type="number" min="-360" max="360" step="1" inputmode="numeric" value="${Math.round(Number(slot[1]) * 360)}" title="Degrees">°</label>
        <label>Sat <input id="h-sat" type="range" min="20" max="180" value="${Math.round(slot[2] * 100)}"><input id="h-sat-n" class="hue-num" type="number" min="0.2" max="1.8" step="0.01" inputmode="decimal" value="${Number(slot[2]).toFixed(2)}"></label>
        <label>Value <input id="h-val" type="range" min="40" max="160" value="${Math.round(slot[3] * 100)}"><input id="h-val-n" class="hue-num" type="number" min="0.4" max="1.6" step="0.01" inputmode="decimal" value="${Number(slot[3]).toFixed(2)}"></label>
        <label class="hue-bar">Cloth <input id="h-nh" type="range" min="0" max="100" value="${Math.round(slot[4] * 100)}"><input id="h-nh-n" class="hue-num" type="number" min="0" max="1" step="0.01" inputmode="decimal" value="${Number(slot[4]).toFixed(2)}" title="Cloth hue 0.00 to 1.00"><input id="h-nh-d" class="hue-deg" type="number" min="0" max="360" step="1" inputmode="numeric" value="${Math.round(Number(slot[4]) * 360)}" title="Degrees">°</label>
        <label>Cloth amt <input id="h-na" type="range" min="0" max="80" value="${Math.round(slot[5] * 100)}"><input id="h-na-n" class="hue-num" type="number" min="0" max="0.8" step="0.01" inputmode="decimal" value="${Number(slot[5]).toFixed(2)}"></label>
      </div>
      <label class="chk"><input id="h-skin" type="checkbox" ${state.protectSkin ? "checked" : ""}/> Protect skin</label>
      <div class="chips">
        <button class="gold solid" id="alt-save">Save this slot</button>
        <button class="ghost" id="alt-classic">Reset slot</button>
        <button class="ghost" id="skin-apply">Apply colors</button>
      </div>
      <div class="combo-box">
        <label>Saved looks</label>
        <p class="help">Store this hue mix, then Apply uses the switch at the top.</p>
        <div id="pal-combos">${paletteCombosHtml()}</div>
        <div class="chips">
          <button class="gold" id="combo-save" type="button">Save current look</button>
        </div>
      </div>
      <p class="help" style="margin-top:10px">Optional: bake the current look into draft pixels. Apply uses the switch at the top.</p>
      <div class="chips">
        <button class="ghost" id="hue-apply">Bake colors</button>
      </div>
    `)}
    ${bubble("extras", "Extras", `
      <p class="help">Open fields for unknown move data. The game ignores keys it does not know.</p>
      <div id="kv"></div>
      <div class="kv">
        <input id="kv-k" placeholder="key">
        <input id="kv-v" placeholder="value">
        <button id="kv-add">Add</button>
      </div>
    `)}
  `;
  if (f.combos?.length) {
    html += bubble("combos", "Combos", f.combos.map((c) => `<div class="help"><b>${esc(c.name)}</b> · ${esc(c.route)}</div>`).join(""));
  }
  html += `</div>`;
  box.innerHTML = html;
  bindInspect();
  renderKV();
}

function renderKV() {
  const params = state.clip?.params || {};
  const root = $("kv");
  if (!root) return;
  root.innerHTML = Object.entries(params).map(([k, v]) =>
    `<div class="kv"><input value="${esc(k)}" disabled><input data-pk="${esc(k)}" value="${esc(v)}"><button data-rm="${esc(k)}">×</button></div>`
  ).join("");
  root.querySelectorAll("input[data-pk]").forEach((inp) => {
    inp.onchange = () => {
      if (!state.clip) return;
      const key = inp.dataset.pk;
      const before = state.clip.params[key];
      const after = inp.value;
      state.clip.params[key] = after;
      if (before === after) return;
      pushHistory("Clip param", () => {
        if (!state.clip) return;
        state.clip.params[key] = before;
        renderInspect();
      }, () => {
        if (!state.clip) return;
        state.clip.params[key] = after;
        renderInspect();
      });
    };
  });
  root.querySelectorAll("button[data-rm]").forEach((btn) => {
    btn.onclick = () => {
      if (!state.clip) return;
      const key = btn.dataset.rm;
      const before = { ...state.clip.params };
      delete state.clip.params[key];
      const after = { ...state.clip.params };
      renderKV();
      pushHistory("Clip param", () => { if (state.clip) state.clip.params = { ...before }; renderInspect(); }, () => { if (state.clip) state.clip.params = { ...after }; renderInspect(); });
    };
  });
}

function bindInspect() {
  bindBubbles();
  bindSoundPanel();
  if ($("box-copy-active")) $("box-copy-active").onclick = async () => {
    const src = ensureCelBox();
    const frames = state.clip?.frames || [];
    const before = snapshotStudio();
    let n = 0;
    frames.forEach((fr) => {
      if (fr.phase !== "active") return;
      fr.box = { core: (src.core || []).slice(), front: (src.front || []).slice(), authored: true };
      n += 1;
    });
    if (!n) {
      toast("No active pictures on this clip yet. Save clip settings so the bar under Play can paint them.");
      return;
    }
    toast("Copying onto active pictures…");
    await saveHitBoxes();
    pushStudioHistory("Copy boxes", before, snapshotStudio(), true);
    toast(`Copied onto ${n} active picture${n === 1 ? "" : "s"}. Push clip when it looks right.`, true);
  };
  if ($("box-refresh-all")) $("box-refresh-all").onclick = async () => {
    await refreshHitAreasScoped(hitRefreshScope());
  };
  if ($("box-reset")) $("box-reset").onclick = async () => {
    await refreshHitAreasScoped("cel", { indexes: [state.cel] });
  };
  const hueRows = [
    { id: "h-hue", key: "hue_shift", min: -1, max: 1, deg: true, degMin: -360, degMax: 360 },
    { id: "h-sat", key: "sat_mul", min: 0.2, max: 1.8 },
    { id: "h-val", key: "val_mul", min: 0.4, max: 1.6 },
    { id: "h-nh", key: "neutral_hue", min: 0, max: 1, deg: true, degMin: 0, degMax: 360 },
    { id: "h-na", key: "neutral_amt", min: 0, max: 0.8 },
  ];
  const paintHueChrome = (skip) => {
    const p = currentSlot();
    const vals = { hue_shift: p[1], sat_mul: p[2], val_mul: p[3], neutral_hue: p[4], neutral_amt: p[5] };
    hueRows.forEach((row) => {
      const v = Number(vals[row.key] || 0);
      const range = $(row.id);
      const num = $(`${row.id}-n`);
      const deg = $(`${row.id}-d`);
      if (range && document.activeElement !== range && skip !== range) range.value = String(Math.round(v * 100));
      if (num && document.activeElement !== num && skip !== num) num.value = v.toFixed(2);
      if (deg && document.activeElement !== deg && skip !== deg) deg.value = String(Math.round(v * 360));
    });
    renderAlts();
    const chip = document.querySelector(`#alt-slots [data-pick-alt="${state.alt}"] i`);
    if (chip) chip.style.background = slotSwatch(p);
  };
  const applyHueKey = (key, raw, lo, hi, skip) => {
    if (!Number.isFinite(raw)) return;
    setSlotValue(state.alt, key, Math.max(lo, Math.min(hi, raw)));
    paintHueChrome(skip);
    draw();
  };
  const beginHueEdit = () => {
    if (!state.hueBefore) state.hueBefore = snapshotPalettes();
  };
  const endHueEdit = () => {
    const before = state.hueBefore;
    if (!before) return;
    const after = snapshotPalettes();
    state.hueBefore = null;
    pushPaletteHistory("Color look", before, after);
  };
  const bindHueEl = (el, onInput) => {
    if (!el) return;
    el.onpointerdown = beginHueEdit;
    el.onfocus = beginHueEdit;
    el.onpointerup = endHueEdit;
    el.onchange = endHueEdit;
    el.onblur = endHueEdit;
    el.oninput = onInput;
  };
  hueRows.forEach((row) => {
    const range = $(row.id);
    const num = $(`${row.id}-n`);
    const deg = $(`${row.id}-d`);
    bindHueEl(range, () => applyHueKey(row.key, Number(range.value) / 100, row.min, row.max, range));
    bindHueEl(num, () => applyHueKey(row.key, Number(num.value), row.min, row.max, num));
    bindHueEl(deg, () => applyHueKey(row.key, Number(deg.value) / 360, row.min, row.max, deg));
  });
  if ($("alt-name")) {
    $("alt-name").onfocus = () => {
      if (state.altNameBefore == null) state.altNameBefore = String(currentSlot()[0] || "");
    };
    $("alt-name").oninput = (e) => {
      setSlotValue(state.alt, "name", e.target.value);
      const lab = document.querySelector(`#alt-slots [data-pick-alt="${state.alt}"] span`);
      if (lab) lab.textContent = e.target.value || `ALT ${state.alt + 1}`;
      renderAlts();
    };
    const commitAltName = () => {
      const before = state.altNameBefore;
      if (before == null) return;
      const after = String(currentSlot()[0] || "");
      state.altNameBefore = null;
      if (before === after) return;
      pushHistory("Alt name", () => {
        setSlotValue(state.alt, "name", before);
        renderInspect();
        renderAlts();
      }, () => {
        setSlotValue(state.alt, "name", after);
        renderInspect();
        renderAlts();
      });
    };
    $("alt-name").onchange = commitAltName;
    $("alt-name").onblur = commitAltName;
  }
  document.querySelectorAll("[data-apply-scope]").forEach((btn) => {
    btn.onclick = () => setApplyScope(btn.dataset.applyScope);
  });
  if ($("lock-size")) $("lock-size").onchange = () => {
    const on = $("lock-size").checked;
    postSizeLock(on ? "arm" : "none");
  };
  if ($("lock-apply")) $("lock-apply").onclick = () => {
    if ($("lock-size")) $("lock-size").checked = true;
    postSizeLock(scopeApi());
  };
  if ($("height-match")) $("height-match").onclick = () => postMatchHeight();
  if ($("height-mark-set")) $("height-mark-set").onclick = () => {
    const head = liveHeadAbove() ?? clipHeadAboveAvg();
    if (!Number.isFinite(head)) {
      toast("Open a filled cel first.");
      return;
    }
    state.ruler = true;
    if ($("show-ruler")) $("show-ruler").checked = true;
    addHeightMark(head);
    toast(`Mark added at this head (${Math.round(head)}px). Right-click a mark to delete it.`, true);
  };
  bindHeightMarkUi();
  if ($("h-skin")) $("h-skin").onchange = (e) => { state.protectSkin = e.target.checked; draw(); };
  const bindXformField = (el, apply) => {
    if (!el) return;
    el.onpointerdown = beginXformEdit;
    el.onfocus = beginXformEdit;
    el.onchange = endXformEdit;
    el.onblur = endXformEdit;
    el.oninput = (e) => {
      beginXformEdit();
      apply(e);
      syncXformSliders();
      draw();
    };
  };
  bindXformField($("cel-scale"), (e) => {
    const v = Number(e.target.value) / 100;
    setLiveScale(v, v);
  });
  const setRotatePreview = (deg) => {
    state.celRotate = wrapDeg(Number(deg) || 0);
    if ($("cel-rotate")) $("cel-rotate").value = String(Math.round(state.celRotate));
    if ($("cel-rotate-n") && document.activeElement !== $("cel-rotate-n")) $("cel-rotate-n").value = String(Math.round(state.celRotate));
  };
  bindXformField($("cel-rotate"), (e) => setRotatePreview(e.target.value));
  bindXformField($("cel-rotate-n"), (e) => setRotatePreview(e.target.value));
  const bindMove = (id, axis) => {
    bindXformField($(id), (e) => {
      state.celMove = { x: Number(state.celMove?.x || 0), y: Number(state.celMove?.y || 0) };
      state.celMove[axis] = Number(e.target.value);
    });
  };
  bindMove("cel-move-x", "x");
  bindMove("cel-move-y", "y");
  const applyWarpSliders = () => {
    const base = state.xform.sliderBefore?.warp || identWarp();
    const start = warpMetrics(base);
    const dsx = Number($("cel-skew-x")?.value || 0) - start.skewX;
    const dsy = Number($("cel-skew-y")?.value || 0) - start.skewY;
    const dg = Number($("cel-grow")?.value || 0) - start.grow;
    const next = cloneWarp(base);
    next.nw.x += dsx - dg;
    next.ne.x += dsx + dg;
    next.se.x += -dsx + dg;
    next.sw.x += -dsx - dg;
    next.nw.y += dsy - dg;
    next.sw.y += dsy + dg;
    next.ne.y += -dsy - dg;
    next.se.y += -dsy + dg;
    state.celWarp = clampWarp(next);
  };
  bindXformField($("cel-skew-x"), applyWarpSliders);
  bindXformField($("cel-skew-y"), applyWarpSliders);
  bindXformField($("cel-grow"), applyWarpSliders);
  if ($("scale-apply")) $("scale-apply").onclick = () => applyXform(scopeApi(), "scale");
  if ($("rotate-apply")) $("rotate-apply").onclick = () => applyXform(scopeApi(), "rotate");
  if ($("move-apply")) $("move-apply").onclick = () => applyXform(scopeApi(), "move");
  if ($("warp-apply")) $("warp-apply").onclick = () => applyXform(scopeApi(), "warp");
  if ($("xform-apply")) $("xform-apply").onclick = () => applyXform(scopeApi());
  if ($("warp-reset")) $("warp-reset").onclick = () => {
    state.celWarp = identWarp();
    syncXformSliders();
    draw();
    commitLiveEdit();
  };
  document.querySelectorAll("[data-clip-grow]").forEach((btn) => {
    btn.onclick = () => {
      const n = Number(btn.dataset.clipGrow || 0);
      const next = cloneWarp(liveWarp());
      next.nw.x -= n; next.nw.y -= n;
      next.ne.x += n; next.ne.y -= n;
      next.se.x += n; next.se.y += n;
      next.sw.x -= n; next.sw.y += n;
      state.celWarp = clampWarp(next);
      if (!warpModeOn()) setClipOp("warp");
      syncXformSliders();
      draw();
      commitLiveEdit();
    };
  });
  document.querySelectorAll("[data-clip-scale]").forEach((btn) => {
    btn.onclick = () => applyClipOp("scale", { scale: Number(btn.dataset.clipScale) });
  });
  document.querySelectorAll("[data-clip-rotate]").forEach((btn) => {
    btn.onclick = () => applyClipOp("rotate", { rotate: Number(btn.dataset.clipRotate) });
  });
  document.querySelectorAll("[data-clip-nudge]").forEach((btn) => {
    btn.onclick = () => {
      const step = 12;
      const dir = btn.dataset.clipNudge;
      const x = dir === "l" ? -step : dir === "r" ? step : 0;
      const y = dir === "u" ? -step : dir === "d" ? step : 0;
      applyClipOp("move", { x, y });
    };
  });
  if ($("scale-reset")) $("scale-reset").onclick = resetXformPreview;
  document.querySelectorAll("[data-pick-alt]").forEach((btn) => {
    btn.onclick = () => pickAlt(Number(btn.dataset.pickAlt));
  });
  if ($("alt-save")) $("alt-save").onclick = saveAltSlot;
  if ($("skin-apply")) $("skin-apply").onclick = () => applySkinToAllMoves();
  if ($("combo-save")) $("combo-save").onclick = () => savePaletteCombo();
  document.querySelectorAll("[data-combo-apply]").forEach((btn) => {
    btn.onclick = () => applyPaletteCombo(btn.dataset.comboApply, applyScope() === "character");
  });
  document.querySelectorAll("[data-combo-del]").forEach((btn) => {
    btn.onclick = () => deletePaletteCombo(btn.dataset.comboDel);
  });
  if ($("alt-classic")) $("alt-classic").onclick = () => {
    const before = snapshotPalettes();
    ensurePalettes()[state.alt] = defaultPalettes()[state.alt].slice();
    if (state.alt === 0) ensurePalettes()[0] = ["CLASSIC", 0, 1, 1, 0, 0];
    renderAlts();
    renderInspect();
    draw();
    pushPaletteHistory("Classic colors", before, snapshotPalettes());
  };
  if ($("f-loop")) $("f-loop").onchange = (e) => {
    if (!state.clip) return;
    const before = !!state.clip.loop;
    const after = e.target.checked;
    state.clip.loop = after;
    renderPhaseBar();
    if (before === after) return;
    pushHistory("Loop", () => {
      if (state.clip) state.clip.loop = before;
      if ($("f-loop")) $("f-loop").checked = before;
      if ($("play-loop")) $("play-loop").checked = before;
      renderPhaseBar();
    }, () => {
      if (state.clip) state.clip.loop = after;
      if ($("f-loop")) $("f-loop").checked = after;
      if ($("play-loop")) $("play-loop").checked = after;
      renderPhaseBar();
    });
  };
  if ($("f-reverse")) $("f-reverse").onchange = (e) => persistClipReverse(e.target.checked);
  if ($("cel-off")) $("cel-off").onchange = (e) => {
    const fr = (state.clip?.frames || [])[state.cel];
    if (fr) setCelsOff([fr.id], e.target.checked);
  };
  if ($("hold-range")) {
    $("hold-range").oninput = (e) => {
      const fr = (state.clip?.frames || [])[state.cel];
      if (fr) setFrameHold(fr.id, e.target.value, false);
    };
    $("hold-range").onchange = (e) => {
      const fr = (state.clip?.frames || [])[state.cel];
      if (fr) setFrameHold(fr.id, e.target.value, true);
    };
  }
  if ($("hold-sel")) $("hold-sel").onclick = () => applyHold();
  bindClipSpeedSlider("f-speed");
  if ($("btn-save-meta")) $("btn-save-meta").onclick = saveMeta;
  if ($("f-kind")) $("f-kind").onchange = () => {
    if (!state.clip) return;
    const before = String(state.clip.move_kind || "");
    const after = $("f-kind").value || "";
    state.clip.move_kind = after;
    if (state.clip.slot) state.clip.slot.move_kind = after;
    draw();
    if (before === after) return;
    pushHistory("Move kind", () => {
      if (!state.clip) return;
      state.clip.move_kind = before;
      if (state.clip.slot) state.clip.slot.move_kind = before;
      if ($("f-kind")) $("f-kind").value = before;
      draw();
    }, () => {
      if (!state.clip) return;
      state.clip.move_kind = after;
      if (state.clip.slot) state.clip.slot.move_kind = after;
      if ($("f-kind")) $("f-kind").value = after;
      draw();
    });
  };
  if ($("btn-smart")) $("btn-smart").onclick = async () => {
    await saveMeta();
    state.clip = await withHistory("Smart ticks", () => api("/api/smart-ticks", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind }),
    }), { clips: historyClipsFor("move") });
    afterClip();
    toast("Ticks mapped onto startup / active / recovery.", true);
  };
  if ($("hue-apply")) $("hue-apply").onclick = () => applyHue(scopeApi() === "one" ? "selected" : scopeApi());
  if ($("kv-add")) $("kv-add").onclick = () => {
    const k = $("kv-k").value.trim();
    if (!k) return;
    state.clip.params = state.clip.params || {};
    const before = { ...state.clip.params };
    state.clip.params[k] = $("kv-v").value;
    const after = { ...state.clip.params };
    $("kv-k").value = ""; $("kv-v").value = "";
    renderKV();
    pushHistory("Clip param", () => { if (state.clip) state.clip.params = { ...before }; renderInspect(); }, () => { if (state.clip) state.clip.params = { ...after }; renderInspect(); });
  };
}

async function saveMeta() {
  if (!state.clip) return;
  const payload = {
    fighter: state.fid,
    clip: state.clipId,
    kind: state.kind,
    desc: $("f-desc")?.value || "",
    loop: !!$("f-loop")?.checked,
    reverse: !!($("f-reverse")?.checked ?? state.clip.reverse),
    speed: Number(state.clip.speed || 1),
    startup: $("f-su")?.value === "" ? null : Number($("f-su").value),
    active: $("f-ac")?.value === "" ? null : Number($("f-ac").value),
    recovery: $("f-rc")?.value === "" ? null : Number($("f-rc").value),
    command: $("f-cmd")?.value || "",
    move_kind: $("f-kind")?.value || "",
    budget: $("f-budget") ? Number($("f-budget").value) : undefined,
    params: state.clip.params || {},
  };
  state.clip = await withHistory("Clip settings", () => api("/api/clip-meta", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  }), { clips: historyClipsFor("move") });
  state.clipSpeedLoaded = clampSpeed(state.clip?.speed || 1);
  afterClip(false);
  toast("Clip settings saved to draft.", true);
}

function pickAlt(i) {
  state.alt = Math.max(0, Math.min(3, Number(i) || 0));
  renderAlts();
  renderInspect();
  draw();
}

async function savePaletteCombo() {
  if (!state.fid) return;
  if ($("alt-name")) setSlotValue(state.alt, "name", $("alt-name").value.trim() || `ALT ${state.alt + 1}`);
  const combo = currentComboPayload($("alt-name")?.value.trim());
  toast("Saving look…");
  try {
    const res = await withHistory("Save color look", () => api("/api/palette-combos", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, action: "save", combo }),
    }));
    if (state.fighter) state.fighter.palette_combos = res.palette_combos || [];
    renderInspect();
    toast(`Saved look “${combo.name}”.`, true);
  } catch (err) {
    toast(err.message || String(err));
  }
}

async function deletePaletteCombo(id) {
  if (!state.fid || !id) return;
  try {
    const res = await withHistory("Delete color look", () => api("/api/palette-combos", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, action: "delete", id }),
    }));
    if (state.fighter) state.fighter.palette_combos = res.palette_combos || [];
    renderInspect();
    toast("Look removed.", true);
  } catch (err) {
    toast(err.message || String(err));
  }
}

async function applyPaletteCombo(id, allMoves) {
  if (!state.fid || !id) return;
  toast(allMoves ? "Applying look to all moves…" : "Applying look to this skin…");
  try {
    const res = await withHistory(allMoves ? "Apply look to all moves" : "Apply color look", () => api("/api/palette-combos", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        fighter: state.fid,
        action: "apply",
        id,
        slot: state.alt,
        push: !!allMoves,
      }),
    }));
    if (res.palettes) {
      state.palettes = copyPalettes(res.palettes);
      state.savedPalettes = copyPalettes(res.palettes);
    }
    if (res.fighter) state.fighter = res.fighter;
    if (res.combo) state.protectSkin = res.combo.protect_skin !== false;
    if (state.fighter) {
      state.fighter.palettes = state.palettes;
      state.fighter.palette_combos = res.palette_combos || state.fighter.palette_combos;
    }
    renderAlts();
    renderInspect();
    draw();
    toast(
      allMoves
        ? `Saved look “${res.combo?.name || "look"}” to skin ${state.alt + 1} and game palettes. Use Apply colors to bake pixels.`
        : `Loaded ${res.combo?.name || "look"} onto skin ${state.alt + 1}. Use Apply colors to bake pixels.`,
      true,
    );
  } catch (err) {
    toast(err.message || String(err));
  }
}

async function applySkinToAllMoves() {
  if (!state.fid) return;
  await saveAltSlot();
  if (applyScope() === "character") {
    await applyHue("fighter");
    toast(`Skin ${state.alt + 1} is baked onto every move.`, true);
    return;
  }
  if (applyScope() === "move") {
    await applyHue("clip");
    toast(`Skin ${state.alt + 1} is baked onto this move.`, true);
    return;
  }
  await applyHue("one");
  toast(`Skin ${state.alt + 1} is baked onto this cel.`, true);
}

async function saveAltSlot() {
  if (!state.fid) return;
  if ($("alt-name")) setSlotValue(state.alt, "name", $("alt-name").value.trim() || `ALT ${state.alt + 1}`);
  const pals = copyPalettes(ensurePalettes());
  toast("Saving color slot…");
  const res = await withHistory("Save color slot", () => api("/api/palettes", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: state.fid, palettes: pals, push: true }),
  }));
  state.palettes = copyPalettes(res.palettes);
  if (res.fighter) state.fighter = res.fighter;
  state.fighter.palettes = state.palettes;
  renderAlts();
  renderInspect();
  toast(`Saved ${currentSlot()[0]} to slot ${state.alt + 1}. Character select will use it after you reload the game.`, true);
}

function setFrameHold(id, ticks, save) {
  const n = Math.max(1, Math.min(600, Math.round(Number(ticks) || 1)));
  const fr = (state.clip?.frames || []).find((f) => f.id === id);
  const prev = fr ? fr.ticks : n;
  if (fr) fr.ticks = n;
  const inp = document.querySelector(`input[data-tick="${CSS.escape(id)}"]`);
  if (inp && document.activeElement !== inp) inp.value = String(n);
  const sec = document.querySelector(`[data-hold-sec="${CSS.escape(id)}"]`);
  if (sec) sec.textContent = `${holdSec(n)}s`;
  const cur = (state.clip?.frames || [])[state.cel];
  if (cur && cur.id === id) {
    if ($("hold-range") && document.activeElement !== $("hold-range")) $("hold-range").value = String(n);
    if ($("hold-range-v")) $("hold-range-v").textContent = `${n} ticks · ${holdSec(n)}s`;
  }
  updateReadout();
  if (state.clip) state.clip.dirty = true;
  paintPushButtons();
  if (save) {
    scheduleCommitTicks();
    if (fr && prev !== n) {
      pushHistory("Hold", async () => { setFrameHold(id, prev, true); }, async () => { setFrameHold(id, n, true); });
    }
  }
}

async function applyHold() {
  const fr = (state.clip?.frames || [])[state.cel];
  const ticks = Math.max(1, Number(fr?.ticks || $("hold-range")?.value || 8));
  const scope = applyScope();
  if (scope === "character") {
    await applyHoldAllMoves(ticks);
    return;
  }
  const ids = scope === "move"
    ? (state.clip?.frames || []).map((row) => row.id)
    : (state.selected.size ? [...state.selected] : (fr ? [fr.id] : []));
  if (!ids.length) {
    toast("Select a cel first.");
    return;
  }
  const before = ids.map((id) => {
    const cur = (state.clip?.frames || []).find((row) => row.id === id);
    return { id, ticks: cur?.ticks || ticks };
  });
  ids.forEach((id) => setFrameHold(id, ticks, false));
  scheduleCommitTicks();
  if (!before.some((row) => row.ticks !== ticks)) return;
  pushHistory(scope === "move" ? "Hold this move" : "Hold this cel", () => {
    before.forEach((row) => setFrameHold(row.id, row.ticks, false));
    scheduleCommitTicks();
  }, () => {
    ids.forEach((id) => setFrameHold(id, ticks, false));
    scheduleCommitTicks();
  });
}

async function applyHoldAllMoves(ticks) {
  const n = Math.max(1, Math.min(600, Math.round(Number(ticks) || 1)));
  const slots = fighterClipSlots();
  if (!slots.length) return;
  toast("Setting hold on every move…");
  await withHistory("Hold all moves", async () => {
    for (const slot of slots) {
      const clip = slot.id === state.clipId
        ? state.clip
        : await api(`/api/clip/${encodeURIComponent(state.fid)}/${encodeURIComponent(slot.id)}?kind=${encodeURIComponent(slot.kind || "clip")}`);
      const list = (clip?.frames || []).map(() => n);
      if (!list.length) continue;
      await api("/api/ticks", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ fighter: state.fid, clip: slot.id, kind: slot.kind || "clip", ticks: list }),
      });
    }
  });
  if (state.clip?.frames) {
    state.clip.frames.forEach((row) => { row.ticks = n; });
    renderTimeline();
    renderPhaseBar();
    updateReadout();
    if ($("hold-range")) $("hold-range").value = String(n);
    if ($("hold-range-v")) $("hold-range-v").textContent = `${n} ticks · ${holdSec(n)}s`;
  }
  toast("Hold set on every move.", true);
}

async function commitTicksNow() {
  if (!state.fid || !state.clipId || !state.clip?.frames) return;
  const ticks = (state.clip.frames || []).map((f) => Math.max(1, Number(f.ticks) || 1));
  const phases = (state.clip.frames || []).map((f) => ({
    id: f.id,
    phase: f.phase_lock ? f.phase : "auto",
  }));
  try {
    const res = await api("/api/ticks", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, ticks, phases }),
    });
    if (res?.total != null) state.clip.total = res.total;
    if (res?.frames) {
      res.frames.forEach((f, i) => {
        const cur = state.clip.frames[i];
        if (!cur) return;
        cur.ticks = f.ticks;
        cur.phase = f.phase;
        cur.phase_lock = !!f.phase_lock;
      });
      syncPhaseButtons();
    }
    updateReadout();
    renderPhaseBar();
    syncInspectTimingPanel();
  } catch (err) {
    toast(err.message || String(err));
  }
}

/** @deprecated use scheduleCommitTicks or flushCommitTicks */
async function commitTicks() {
  return flushCommitTicks();
}

function cycleCelPhase(id) {
  const fr = (state.clip?.frames || []).find((f) => f.id === id);
  if (!fr) return;
  const before = { id: fr.id, phase: fr.phase, lock: !!fr.phase_lock };
  const order = ["startup", "active", "recovery"];
  const i = order.indexOf(fr.phase);
  fr.phase = order[(i + 1) % order.length];
  fr.phase_lock = true;
  const after = { id: fr.id, phase: fr.phase, lock: true };
  const apply = (row) => {
    const cur = (state.clip?.frames || []).find((f) => f.id === row.id);
    if (!cur) return;
    cur.phase = row.phase;
    cur.phase_lock = !!row.lock;
    syncPhaseButtons();
    renderPhaseBar();
    scheduleCommitTicks();
    syncRangeHud();
    draw();
  };
  syncPhaseButtons();
  renderPhaseBar();
  scheduleCommitTicks();
  syncRangeHud();
  draw();
  pushHistory("Phase badge", () => apply(before), () => apply(after));
}

function clipTargetIds() {
  if (clipModeOn()) {
    const id = currentCelId();
    return id ? [id] : [];
  }
  return selectedCelIds();
}

function clipTargetScope() {
  return clipTargetIds().length > 1 ? "selected" : "one";
}

function scaleIds(scope) {
  const frames = state.clip?.frames || [];
  if (scope === "clip") return null;
  if (scope === "selected" || scope === "one") {
    const ids = scope === "one" && state.selected.size <= 1
      ? (frames[state.cel] ? [frames[state.cel].id] : [])
      : clipTargetIds();
    if (ids.length) return ids;
  }
  const fr = frames[Math.min(state.cel, Math.max(0, frames.length - 1))];
  return fr ? [fr.id] : [];
}

function blobToDataUrl(blob) {
  return new Promise((resolve, reject) => {
    const r = new FileReader();
    r.onload = () => resolve(String(r.result || ""));
    r.onerror = () => reject(r.error || new Error("Could not read cel."));
    r.readAsDataURL(blob);
  });
}

async function snapshotFrames(ids) {
  const frames = state.clip?.frames || [];
  const want = ids ? new Set(ids.map(String)) : null;
  const out = [];
  for (const fr of frames) {
    if (want && !want.has(String(fr.id))) continue;
    try {
      const blob = await fetch(frameSrc(fr)).then((r) => {
        if (!r.ok) throw new Error("missing");
        return r.blob();
      });
      out.push({ id: fr.id, png: await blobToDataUrl(blob) });
    } catch {}
  }
  return out;
}

async function restoreFrames(stash) {
  if (!state.fid || !state.clipId || !stash?.length) return;
  state.clip = await api("/api/restore-frames", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      fighter: state.fid,
      clip: state.clipId,
      kind: state.kind,
      frames: stash,
    }),
  });
  afterClip(false);
}

function clipModeOn() {
  return applyScope() === "cel";
}

function toggleClipOnly(on, celId) {
  if (celId) {
    const frames = state.clip?.frames || [];
    const i = frames.findIndex((f) => f.id === celId);
    if (i >= 0) {
      if (clipModeOn() && on == null && celId !== currentCelId()) {
        selectCel(i, {});
        return;
      }
      if (i !== state.cel) selectCel(i, {});
    }
  }
  const next = on == null ? !clipModeOn() : !!on;
  if (next) setApplyScope("cel");
  else setApplyScope("move");
}

function setClipOp(kind) {
  if (state.xform.clipOp === kind) {
    state.xform.clipOp = null;
    syncClipOpChrome();
    draw();
    return;
  }
  state.xform.clipOp = kind;
  state.xform.on = true;
  state.xform.canvas = true;
  syncClipOpChrome();
  draw();
}

function syncClipOpChrome() {
  const on = clipModeOn();
  ["scale", "rotate", "move", "warp"].forEach((k) => {
    const btn = $(`clip-${k}`);
    if (btn) btn.classList.toggle("on", on && (state.xform.clipOp === k || state.xform.clipOp === "all" || state.xform.clipOnly));
  });
  const tag = $("xform-clip-label");
  if (tag) tag.hidden = !on;
  const hud = $("btn-xform-clip");
  if (hud) hud.classList.toggle("on", on);
  const here = currentCelId();
  document.querySelectorAll("[data-clip-mode]").forEach((el) => {
    el.classList.toggle("on", on && el.dataset.clipId === here);
  });
}

function onClipOpButton(kind) {
  setClipOp(kind);
}


async function postXformBake(scope, live, extra = {}) {
  const targetFid = extra.fighter || state.fid;
  const targetClip = extra.clip || state.clipId;
  const targetKind = extra.kind || state.kind;
  const ids = extra.ids !== undefined ? extra.ids : scaleIds(scope);
  if (Array.isArray(ids) && !ids.length) throw new Error("No cels to transform.");
  const sx = Number(live.scaleX ?? live.scale ?? 1);
  const sy = Number(live.scaleY ?? live.scale ?? sx);
  const degrees = Number(live.rotate || 0);
  const mx = Number(live.move?.x || 0);
  const my = Number(live.move?.y || 0);
  const warp = live.warp;
  const noop = Math.abs(sx - 1) < 0.001 && Math.abs(sy - 1) < 0.001
    && Math.abs(degrees) < 0.05 && Math.abs(mx) < 0.5 && Math.abs(my) < 0.5
    && !warpActive(warp);
  if (noop && !extra.clips) return { ids, skipped: true };
  const body = {
    fighter: targetFid,
    clip: targetClip,
    kind: targetKind,
    scope,
    ids,
    sx, sy, factor: sx,
    degrees,
    x: mx, y: my,
    warp,
    // Burn the on-screen live preview into draft pixels (WYSIWYG). Recompose
    // from source was snapping edits back when draft and source had drifted.
    flatten: true,
    pad: hitExtend(),
  };
  if (Array.isArray(extra.clips) && extra.clips.length) body.clips = extra.clips;
  let res = await api("/api/xform", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  // AUTO: pixels just changed -> re-fit blue YOU + red HIT on exactly the baked
  // cels (or the whole move / listed moves) at the current Extend %. The reset
  // reply is the same clip payload, so every caller adopts the new boxes.
  // fxrange3: the server re-fits boxes inside the bake now (res.boxes_refit). A
  // fighter-wide bake no longer needs one reset per move from here; a single move
  // or cel still re-fits at this browser's Extend %.
  const serverFit = !!(res && res.boxes_refit);
  const serverPad = serverFit && res.boxes_pad != null && Number(res.boxes_pad) === Number(body.pad);
  if (serverPad) {
    const rows = res.frames || (res.clip && res.clip.frames);
    if (Array.isArray(rows) && targetClip) { try { markAutofitSeen(targetFid, targetClip, targetKind, rows); } catch {} }
    if (state.fid === targetFid && String(state.clipId) === String(targetClip)) state.hitPreview = null;
  }
  const fitted = (serverPad || (serverFit && Array.isArray(body.clips) && body.clips.length)) ? null : await autoFitBoxesFromArt({
    fid: targetFid,
    clip: targetClip,
    kind: targetKind,
    ids: scope === "clip" ? null : ids,
    clips: body.clips,
    frames: res && res.frames ? res.frames : (res && res.clip && res.clip.frames ? res.clip.frames : null),
  });
  if (fitted) res = fitted;
  // FX bake: the server already re-synced the body move's hit area to the new FX
  // size / position; drop that move's cached boxes so it shows them on open.
  if (targetKind === "fx" && state.clipCache) {
    const bodyClip = String(targetClip || "").replace(/_(sig|plate)$/, "");
    if (bodyClip) delete state.clipCache[clipCacheKey(targetFid, bodyClip, "clip")];
  }
  return { ids, res, targetFid, targetClip, targetKind };
}

async function bakePixels(scope, factor, degrees, mx, my, extra = {}) {
  return enqueueClipWork(() => bakePixelsCore(scope, factor, degrees, mx, my, extra));
}

async function bakePixelsCore(scope, factor, degrees, mx, my, extra = {}) {
  const sx = Number(extra.sx ?? factor);
  const sy = Number(extra.sy ?? extra.sx ?? factor);
  const live = {
    scaleX: sx,
    scaleY: sy,
    rotate: degrees,
    move: { x: mx, y: my },
    warp: extra.warp || liveWarp(),
  };
  const baked = await postXformBake(scope, live, extra);
  const ids = baked.ids;
  const targetFid = baked.targetFid || state.fid;
  const targetClip = baked.targetClip || state.clipId;
  const targetKind = baked.targetKind || state.kind;
  if (baked.skipped) return { ids, before: [], after: [], skipped: true };
  if (targetFid && targetClip) {
    const key = clipCacheKey(targetFid, targetClip, targetKind);
    bumpClipGen(key);
    if (state.clipCache) delete state.clipCache[key];
  }
  if (baked.res) adoptClipResponse(baked.res, targetFid, targetClip, targetKind);
  if (!clipTargetMatches(targetFid, targetClip, targetKind)) {
    return { ids, before: [], after: [], stale: true };
  }
  const curId = currentCelId();
  const bakedCurrent = !Array.isArray(ids) || !ids.length || ids.some((id) => String(id) === String(curId));
  state.xform.lastApplied = null;
  if (Array.isArray(ids)) {
    ids.forEach((id) => { if (state.celXforms) delete state.celXforms[id]; });
  }
  if (scope === "clip" && state.clipXforms && targetClip) {
    const rec = state.clipXforms[targetClip];
    if (rec) {
      rec.live = identXform();
      if (!Object.keys(rec.cels || {}).length) delete state.clipXforms[targetClip];
    }
  }
  if (state.fid && targetClip) {
    delete (state.clipCache || {})[clipCacheKey(state.fid, targetClip, targetKind)];
  }
  // Bump cache + start loads, but keep the live drag on screen until the new
  // PNG is actually in hand — snapping first looked like the edit undid itself.
  afterClip(false, { keepRev: false });
  const cur = (state.clip?.frames || [])[state.cel];
  if (cur) {
    try { await loadFrame(cur); } catch (err) { console.warn("bake reload failed", err); }
  }
  if (scope === "clip" || bakedCurrent) applyXformSnap(identXform());
  else draw();
  return { ids, before: [], after: [], skipped: false, stale: false };
}

function rememberFighterView() {
  if (!state.fid) return;
  state.views = state.views || {};
  state.views[state.fid] = {
    clipId: state.clipId || "",
    kind: state.kind || "clip",
    cel: Number(state.cel || 0),
  };
}

function palettesDirty() {
  if (!state.fid || !state.palettes) return false;
  return JSON.stringify(ensurePalettes()) !== JSON.stringify(copyPalettes(state.savedPalettes));
}

async function flushPalettesIfDirty() {
  if (!state.fid || !palettesDirty()) return;
  const pals = copyPalettes(ensurePalettes());
  const res = await withHistory("Save colors", () => api("/api/palettes", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: state.fid, palettes: pals, push: true }),
  }));
  state.palettes = copyPalettes(res.palettes);
  state.savedPalettes = copyPalettes(res.palettes);
  if (state.fighter) state.fighter.palettes = state.palettes;
}

function historyClipsFor(scope) {
  if (scope === "character") return fighterClipSlots();
  if (!state.clipId) return [];
  return [{ id: state.clipId, kind: state.kind || "clip" }];
}

function fighterClipSlots() {
  const rows = [];
  const seen = new Set();
  (state.fighter?.groups || []).forEach((g) => {
    (g.slots || []).forEach((s) => {
      const id = s?.id;
      if (!id || seen.has(id)) return;
      seen.add(id);
      rows.push({ id, kind: s.kind || "clip" });
    });
  });
  if (state.clipId && !seen.has(state.clipId)) rows.unshift({ id: state.clipId, kind: state.kind || "clip" });
  return rows;
}

async function bakeLiveOntoClip(clipId, kind, live) {
  if (!state.fid || !clipId || !live) return;
  await postXformBake("clip", live, { clip: clipId, kind: kind || "clip", ids: null });
}

async function flushPendingCelXforms() {
  await waitXformCommits();
  return enqueueClipWork(async () => {
  parkCelXform();
  const frames = state.clip?.frames || [];
  const jobs = Object.entries(state.celXforms || {})
    .filter(([id, xf]) => xf && frames.some((f) => f.id === id) && !sameXform(xf, identXform()))
    .map(([id, xf]) => ({ id, xf }));
  if (!jobs.length || !state.fid || !state.clipId) return;
  await withHistory(jobs.length > 1 ? `Lock ${jobs.length} clip transforms` : "Lock clip transform", async () => {
    for (const { id, xf } of jobs) {
      const sx = Number(xf.scaleX ?? xf.scale ?? 1);
      const sy = Number(xf.scaleY ?? xf.scale ?? 1);
      // Call core directly — bakePixels would re-enter clipWorkChain and deadlock.
      await bakePixelsCore("one", sx, Number(xf.rotate || 0), Number(xf.move?.x || 0), Number(xf.move?.y || 0), {
        sx, sy, ids: [id], warp: xf.warp,
      });
    }
    }, { clearXform: true, rollback: false, clips: historyClipsFor("move") });
  jobs.forEach(({ id }) => { if (state.celXforms) delete state.celXforms[id]; });
  if (applyScope() === "cel") loadCelXform(currentCelId());
  });
}

let commitChain = Promise.resolve();

function commitLiveEdit() {
  if (!state.fid || !state.clipId) return Promise.resolve();
  applyDeferredXformLandings();
  const live0 = snapshotXform();
  if (sameXform(live0, identXform())) return Promise.resolve();
  // Capture WHERE this edit goes right now: fighter, move, cel(s), Apply To.
  const target = captureXformTarget();
  if (target.scope === "cel" && !(target.ids || []).length) {
    toast("No cel to write.");
    return Promise.resolve();
  }
  // Park it under that target so it survives clicking away before the write lands.
  parkLiveForCurrentScope();
  const run = () => runXformCommit(target, live0);
  const next = commitChain.then(run, run);
  commitChain = next.then(() => {}, () => {});
  return next;
}

async function runXformCommit(t, live0) {
  const live = readXformTargetLive(t, live0);
  if (sameXform(live, identXform())) return; // an earlier let-go already wrote it
  const label = xformEditLabel(identXform(), live);
  try {
    let landing = null;
    await withHistory(label, async () => {
      if (t.scope === "character") {
        const res = await postXformBake("clip", live, {
          fighter: t.fid, clip: t.clipId, kind: t.kind, ids: null, clips: t.clips,
        });
        landing = { t, baked: live, res: res.res, skipped: !!res.skipped };
        return;
      }
      const bakeScope = t.scope === "move" ? "clip" : t.bake;
      const ids = t.scope === "move" ? null : t.ids;
      const res = await enqueueClipWork(() => postXformBake(bakeScope, live, {
        fighter: t.fid, clip: t.clipId, kind: t.kind, ids,
      }));
      landing = { t, baked: live, res: res.res, skipped: !!res.skipped };
    }, { clearXform: true, clips: t.clips, lazyAfter: true });
    if (!landing || landing.skipped) return;
    await prepareXformLanding(landing);
    if (xformTargetOnScreen(t) && xformMidEdit()) {
      // You are already dragging this picture again: swap pixels when you let go.
      state.xform.deferredLandings = state.xform.deferredLandings || [];
      state.xform.deferredLandings.push(landing);
    } else {
      landXformBake(landing);
    }
  } catch (err) {
    toast(err.message || String(err));
  }
}

async function flushLiveEdits(opts = {}) {
  if (!state.fid || !state.clipId) return;
  settleXformEdits();
  await waitXformCommits();
  applyDeferredXformLandings();
  if (!state.fid || !state.clipId) return;
  parkLiveForCurrentScope();
  const scope = opts.scope || applyScope();
  if (scope === "cel") {
    const pending = Object.values(state.celXforms || {}).some((xf) => xf && !sameXform(xf, identXform()));
    if (pending) await flushPendingCelXforms();
    return;
  }
  const live = snapshotXform();
  if (sameXform(live, identXform())) return;
  if (scope === "character") {
    await applyXformToAllMoves();
    return;
  }
  const label = xformEditLabel(identXform(), live);
  await withHistory(label, async () => {
    await bakePixels("clip", live.scaleX, live.rotate, live.move.x, live.move.y, { sx: live.scaleX, sy: live.scaleY, warp: live.warp });
    applyXformSnap(identXform());
    clearCelXforms();
    state.liveOwner = null;
    syncXformSliders();
    draw();
  }, { clearXform: true, clips: historyClipsFor("move") });
}

async function parkCurrentWork() {
  if (!state.fid) return;
  await waitClipWorkIdle();
  rememberFighterView();
  parkClipXform();
  const dirtyP = palettesDirty();
  try {
    if (dirtyP) await flushPalettesIfDirty();
  } catch (err) {
    toast(err.message || String(err));
  }
  try { if (state.clipId && (ticksDirty || ticksSaveQueued)) await flushCommitTicks(); } catch (err) { toast(err.message || String(err)); }
}

let clipBakeBusy = false;

async function applyClipOp(kind, extra = {}) {
  return enqueueClipWork(() => applyClipOpCore(kind, extra));
}

async function applyClipOpCore(kind, extra = {}) {
  if (!state.fid || !state.clipId || clipBakeBusy) return;
  const s = liveScale();
  const sx = kind === "scale" ? Number(extra.scaleX ?? extra.scale ?? s.x) : 1;
  const sy = kind === "scale" ? Number(extra.scaleY ?? extra.scale ?? s.y) : 1;
  const factor = sx;
  const degrees = kind === "rotate" ? Number(extra.rotate ?? state.celRotate ?? 0) : 0;
  const mx = kind === "move" ? Number(extra.x ?? state.celMove?.x ?? 0) : 0;
  const my = kind === "move" ? Number(extra.y ?? state.celMove?.y ?? 0) : 0;
  const warp = kind === "warp" ? cloneWarp(extra.warp || state.celWarp) : identWarp();
  if (kind === "scale" && Math.abs(sx - 1) < 0.001 && Math.abs(sy - 1) < 0.001) {
    toast("Set a scale other than 1.00× first, or use 80% / 120%.");
    return;
  }
  if (kind === "rotate" && Math.abs(degrees) < 0.05) {
    toast("Set a rotation first, or use −90° / +90° / 180°.");
    return;
  }
  if (kind === "move" && Math.abs(mx) < 0.5 && Math.abs(my) < 0.5) {
    toast("Set a move first, or use the arrow nudges.");
    return;
  }
  if (kind === "warp" && !warpActive(warp)) {
    toast("Drag a corner, skew, or grow first.");
    return;
  }
  if (kind === "scale") setLiveScale(sx, sy);
  if (kind === "rotate") state.celRotate = degrees;
  if (kind === "move") state.celMove = { x: mx, y: my };
  if (kind === "warp") state.celWarp = warp;
  clipBakeBusy = true;
  try {
    await applyXform(scopeApi(), kind);
  } finally {
    clipBakeBusy = false;
  }
}

async function applyXform(scope, only = null) {
  if (!state.fid || !state.clipId) return;
  if (scope === "fighter") {
    await applyXformToAllMoves(only);
    return;
  }
  const live = maskXform(snapshotXform(), only);
  const s = { x: Number(live.scaleX ?? live.scale ?? 1), y: Number(live.scaleY ?? live.scale ?? 1) };
  const degrees = Number(live.rotate || 0);
  const mx = Number(live.move?.x || 0);
  const my = Number(live.move?.y || 0);
  if (Math.abs(s.x - 1) < 0.001 && Math.abs(s.y - 1) < 0.001 && Math.abs(degrees) < 0.05 && Math.abs(mx) < 0.5 && Math.abs(my) < 0.5 && !warpActive(live.warp)) {
    toast("Move, scale, rotate, or warp the sprite first.");
    return;
  }
  toast(scope === "clip" ? "Applying to every picture on this move…" : "Applying to this cel…");
  const shot = await withHistory(scope === "clip" ? "Bake this move" : "Bake this cel", async () => bakePixels(scope, s.x, degrees, mx, my, { sx: s.x, sy: s.y, warp: live.warp }), { clearXform: true, clips: historyClipsFor(scope === "clip" ? "move" : "cel") });
  toast(scope === "clip" ? "Transformed every picture on this move." : `Transformed ${Array.isArray(shot.ids) ? shot.ids.length : "the"} cel${shot.ids && shot.ids.length === 1 ? "" : "s"}.`, true);
}

async function applyXformToAllMoves(only) {
  const xf = maskXform(snapshotXform(), only);
  if (sameXform(xf, identXform())) {
    toast(only ? `Set a ${only} first.` : "Move, scale, rotate, or warp the sprite first.");
    return;
  }
  const slots = fighterClipSlots();
  if (!slots.length) {
    toast("No moves on this fighter.");
    return;
  }
  toast(`Applying to ${slots.length} move${slots.length === 1 ? "" : "s"}…`);
  await withHistory("Transform all moves", async () => {
    await postXformBake("clip", xf, {
      clip: state.clipId,
      kind: state.kind,
      ids: null,
      clips: slots,
    });
  }, { clearXform: true, rollback: false, clips: slots });
  // Cached clip JSON is stale after a fighter-wide bake.
  state.clipCache = {};
  applyXformSnap(identXform(), { park: true });
  clearCelXforms();
  state.fighterXform = null;
  state.liveOwner = null;
  state.xform.lastApplied = null;
  await refreshOpenClip(false);
  toast(`Applied to every move (${slots.length} clips).`, true);
}

async function applyHue(scope) {
  if (!state.fid) return;
  let ids = null;
  if (scope === "selected" || scope === "one") {
    ids = scaleIds(scope === "one" ? "one" : "selected");
    if (!ids?.length) {
      toast("Select a cel first.");
      return;
    }
    scope = "selected";
  }
  toast("Baking hue…");
  const res = await withHistory(scope === "fighter" ? "Bake hue on all moves" : "Bake hue", () => api("/api/hue", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      fighter: state.fid,
      clip: state.clipId,
      kind: state.kind,
      scope,
      ids,
      settings: hueSettings(),
    }),
  }));
  state.cache.clear();
  if (scope === "fighter") {
    await selectFighter(state.fid, state.clipId);
  } else {
    state.clip = res;
    afterClip();
  }
  toast(scope === "fighter" ? "Hue baked into every draft clip." : "Hue baked into the draft.", true);
}

function afterClip(resetCel = true, opts = {}) {
  if (!opts.keepRev) bumpAssetRev();
  if (Array.isArray(state.clip?.skip)) {
    state.skip = { ...(state.skip || {}), [skipKey()]: state.clip.skip.map(String) };
  }
  applySkipToFrames();
  const n = state.clip?.frames?.length || 0;
  if (resetCel) {
    state.cel = 0;
    state.acc = 0;
  } else {
    state.cel = n ? Math.min(state.cel, n - 1) : 0;
    if (!state.playing) {
      try { state.acc = tickAtCel(state.cel, currentPlaySpec()); } catch { state.acc = 0; }
    }
  }
  if (!n) state.playing = false;
  else if (state.playing) updatePlayBtn();
  showClipWatch();
  $("scrub").max = String(Math.max(0, n - 1));
  $("scrub").value = String(state.cel);
  $("stage-kicker").textContent = [
    state.fighter?.name,
    state.clip?.slot?.input,
    state.clip?.slot?.command,
    state.clip?.draft ? "draft · not in Versus" : "live in Versus",
  ].filter(Boolean).join(" · ");
  $("stage-title").textContent = state.clip?.slot?.label || state.clipId || "No clip";
  paintRegenStage();
  $("warn").textContent = (state.clip?.warnings || []).join("  ");
  $("warn").style.color = "var(--warn)";
  updateReadout();
  renderPhaseBar();
  renderTimeline();
  renderInspect();
  renderAlts();
  applyLayout(state.layout);
  applyCanvasFrame();
  syncReverseUi();
  paintPushButtons();
  const frames = state.clip?.frames || [];
  const cur = frames[state.cel];
  if (cur) {
    loadFrame(cur);
    draw();
  }
  // Prefetch the rest without blocking the first paint.
  frames.forEach((f, i) => { if (i !== state.cel) loadFrame(f); });
}

function applyPortrait(p) {
  if (!p) return;
  state.cam.x = Number(p.x ?? state.cam.x);
  state.cam.y = Number(p.y ?? state.cam.y);
  state.cam.s = Number(p.s ?? state.cam.s);
  state.cam.url = p.url || "";
  if (state.fighter) {
    state.fighter.portrait = Object.assign({}, state.fighter.portrait || {}, p);
  }
  clampCam();
  if ($("cam-zoom")) $("cam-zoom").value = String(Math.round(state.cam.s));
  if (p.url) setRosterPortrait(state.fid, p.url);
}

function setRosterPortrait(fid, url) {
  if (!fid || !url) return;
  const rows = state.catalog?.fighters || [];
  const row = rows.find((f) => f.id === fid);
  if (row) row.portrait = url;
}

function paintSavedTile(src) {
  if (state.cam.on) {
    drawTilePreview();
    return;
  }
  const tile = $("tile-preview");
  if (!tile || !src) return;
  const img = new Image();
  img.onload = () => {
    if (state.cam.on) {
      drawTilePreview();
      return;
    }
    const tctx = tile.getContext("2d");
    tctx.clearRect(0, 0, 118, 118);
    tctx.fillStyle = "#0b0f16";
    tctx.fillRect(0, 0, 118, 118);
    tctx.drawImage(img, 0, 0, 118, 118);
  };
  img.src = src;
}

async function refreshPushedPortrait(shot) {
  const bust = shot?.url ? `${shot.url}${shot.url.includes("?") ? "&" : "?"}r=${Date.now()}` : "";
  if (shot) {
    shot.url = bust || shot.url;
    applyPortrait(shot);
  }
  try {
    state.catalog = await api("/api/catalog");
    if (bust) setRosterPortrait(state.fid, bust);
  } catch {}
  renderRoster();
  draw();
}

function setCamMode(on) {
  state.cam.on = on;
  $("cam-hud").hidden = !on;
  $("btn-cam").classList.toggle("on", on);
  $("stage").classList.toggle("cam-on", on);
  if (on) {
    state.playing = false;
    state.xform.drag = null;
    updatePlayBtn();
    if ($("cam-zoom")) $("cam-zoom").value = String(Math.round(state.cam.s));
  }
  draw();
}

function canvasPoint(e, canvas) {
  const r = canvas.getBoundingClientRect();
  return {
    x: (e.clientX - r.left) * (canvas.width / r.width),
    y: (e.clientY - r.top) * (canvas.height / r.height),
  };
}

function camHit(pt) {
  const { x, y, s } = state.cam;
  const hs = isPhone() ? 22 : 12;
  const corners = [
    ["nw", x, y], ["ne", x + s, y], ["sw", x, y + s], ["se", x + s, y + s],
    ["n", x + s / 2, y], ["s", x + s / 2, y + s], ["w", x, y + s / 2], ["e", x + s, y + s / 2],
  ];
  for (const [name, hx, hy] of corners) {
    if (Math.abs(pt.x - hx) <= hs && Math.abs(pt.y - hy) <= hs) return name;
  }
  if (pt.x >= x && pt.x <= x + s && pt.y >= y && pt.y <= y + s) return "move";
  return null;
}

async function snapPortrait() {
  const frames = state.clip?.frames || [];
  if (!state.fid || !frames.length) { toast("Open a clip with cels first."); return; }
  const fr = frames[Math.min(state.cel, frames.length - 1)];
  if (!cachedFrame(state.cache, fr)) {
    await loadFrame(fr);
  }
  clampCam();
  const x = Math.round(state.cam.x);
  const y = Math.round(state.cam.y);
  const s = Math.round(state.cam.s);
  const stage = stageCelCanvas();
  const out = document.createElement("canvas");
  out.width = 256;
  out.height = 256;
  const octx = out.getContext("2d");
  octx.clearRect(0, 0, 256, 256);
  octx.imageSmoothingEnabled = true;
  octx.imageSmoothingQuality = "high";
  octx.drawImage(stage, x, y, s, s, 0, 0, 256, 256);
  const png = out.toDataURL("image/png");
  paintSavedTile(png);
  setRosterPortrait(state.fid, png);
  renderRoster();
  toast("Snapping select portrait…");
  try {
    const shot = await withHistory("Snap portrait", () => api("/api/portrait", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        fighter: state.fid,
        x,
        y,
        s,
        clip: state.clipId,
        cel: state.cel,
        png,
        push: true,
      }),
    }), { rollback: false });
    const bust = shot?.url ? `${shot.url}${shot.url.includes("?") ? "&" : "?"}r=${Date.now()}` : png;
    if (shot) shot.url = bust;
    applyPortrait(shot);
    paintSavedTile(bust);
    try {
      state.catalog = await api("/api/catalog");
      setRosterPortrait(state.fid, bust);
    } catch {}
    renderRoster();
    draw();
    toast("Select portrait saved. Character select and the HUD will use this shot.", true);
  } catch (err) {
    toast(err.message || String(err));
  }
}

function ghostSlots() {
  return (state.ghost.fighter?.groups || []).flatMap((g) => g.slots);
}

function renderGhostPickers() {
  const gf = $("ghost-fighter");
  const gc = $("ghost-clip");
  if (!gf) return;
  const fighters = state.catalog?.fighters || [];
  gf.innerHTML = `<option value="">Off</option>` + fighters.map((f) =>
    `<option value="${esc(f.id)}" ${f.id === state.ghost.fid ? "selected" : ""}>${esc(f.name)}</option>`
  ).join("");
  if (!gc) return;
  const slots = ghostSlots();
  if (!state.ghost.fid || !slots.length) {
    gc.innerHTML = `<option value="">—</option>`;
    gc.disabled = true;
    return;
  }
  gc.disabled = false;
  gc.innerHTML = slots.map((s) =>
    `<option value="${esc(s.id)}" ${s.id === state.ghost.clipId ? "selected" : ""}>${esc(s.label)}${s.cels ? "" : " · empty"}</option>`
  ).join("");
}

async function setGhostFighter(fid) {
  state.ghost.fid = fid || "";
  state.ghost.follow = true;
  state.ghost.cache = new Map();
  if (!fid) {
    state.ghost.fighter = null;
    state.ghost.clip = null;
    state.ghost.clipId = "";
    renderGhostPickers();
    draw();
    return;
  }
  state.ghost.fighter = await api(`/api/fighter/${fid}`);
  await loadGhostClip();
}

async function setGhostClip(clipId) {
  state.ghost.follow = false;
  state.ghost.clipId = clipId || "";
  await loadGhostClip();
}

async function loadGhostClip() {
  const fid = state.ghost.fid;
  if (!fid || !state.ghost.fighter) {
    renderGhostPickers();
    draw();
    return;
  }
  const slots = ghostSlots();
  let slot = slots.find((s) => s.id === (state.ghost.follow ? state.clipId : state.ghost.clipId));
  if (!slot || !slot.cels) {
    slot = slots.find((s) => s.id === state.clipId && s.cels)
      || slots.find((s) => s.id === "idle" && s.cels)
      || slots.find((s) => s.cels)
      || slot;
  }
  if (!slot) {
    state.ghost.clip = null;
    state.ghost.clipId = "";
    renderGhostPickers();
    draw();
    return;
  }
  state.ghost.clipId = slot.id;
  state.ghost.kind = slot.kind || "clip";
  try {
    state.ghost.clip = await fetchClip(fid, slot.id, state.ghost.kind);
  } catch (err) {
    state.ghost.clip = null;
    toast(err.message || String(err));
    renderGhostPickers();
    draw();
    return;
  }
  trimFrameCache(state.ghost.cache);
  resetGhostClock();
  renderGhostPickers();
  (state.ghost.clip.frames || []).forEach((f) => loadGhostFrame(f));
  draw();
}

async function refreshOpenClip(resetCel = false) {
  if (!state.fid || !state.clipId) return;
  state.fighter = await api(`/api/fighter/${state.fid}`);
  state.clip = await fetchClip(state.fid, state.clipId, state.kind, { force: true });
  renderRoster();
  renderMoves();
  renderAlts();
  afterClip(resetCel);
}

async function selectFighter(fid, keepClip) {
  if (!fid) return;
  if (state.fid === fid && keepClip == null) return;
  const token = (state.navToken = (state.navToken || 0) + 1);
  const switching = !!(state.fid && state.fid !== fid);
  if (switching) {
    settleXformEdits();
    await waitXformCommits();
    await waitClipWorkIdle();
    await parkCurrentWork();
    if (token !== state.navToken) return;
    stashHistory(state.fid);
  }
  state.fid = fid;
  loadHeightMark(fid);
  if (switching) loadHistory(fid);
  if (switching) state.clipId = null;
  state.fighter = await api(`/api/fighter/${fid}`);
  state.palettes = copyPalettes(state.fighter.palettes);
  state.savedPalettes = copyPalettes(state.fighter.palettes);
  state.alt = Math.min(state.alt, 3);
  state.celScale = 1;
  state.celScaleX = 1;
  state.celScaleY = 1;
  state.celRotate = 0;
  state.celMove = { x: 0, y: 0 };
  state.celWarp = identWarp();
  state.xform.on = false;
  state.xform.drag = null;
  state.xform.clipOp = null;
  state.xform.clipOnly = applyScope() === "cel";
  state.clipXforms = {};
  state.fighterXform = null;
  clearCelXforms();
  applyPortrait(state.fighter.portrait);
  persistSession();
  renderRoster();
  renderMoves();
  renderAlts();
  const slots = state.fighter.groups.flatMap((g) => g.slots);
  const remembered = state.views?.[fid] || {};
  const rememberedSlot = slots.find((s) => s.id === remembered.clipId);
  const first = keepClip
    || (rememberedSlot && (rememberedSlot.cels || rememberedSlot.filled) ? rememberedSlot.id : null)
    || slots.find((s) => s.cels > 0)?.id
    || rememberedSlot?.id
    || slots[0]?.id;
  if (first) {
    await selectClip(first, remembered.kind, {
      keepCel: keepClip == null && remembered.clipId === first,
      cel: remembered.cel,
      parked: true,
    });
  }
}

async function selectClip(clipId, kind, opts = {}) {
  if (!state.fid || !clipId) return;
  if (state.clipId === clipId && (kind == null || kind === state.kind) && !opts.force) return;
  return enqueueNav(() => selectClipCore(clipId, kind, opts));
}

async function selectClipCore(clipId, kind, opts = {}) {
  if (!state.fid || !clipId) return;
  if (state.clipId === clipId && (kind == null || kind === state.kind) && !opts.force) return;
  markMoveSlot(clipId);
  if (state.clipId && state.clipId !== clipId) settleXformEdits();
  // Only block the list if pixels are mid-bake.
  if (clipBakeBusy) await waitClipWorkIdle();
  const token = (state.navToken = (state.navToken || 0) + 1);
  const prevId = state.clipId;
  if (prevId && prevId !== clipId) {
    parkLiveForCurrentScope();
    flushClipSpeed();
    if (!opts.parked) {
      rememberFighterView();
      parkClipXform();
      if (palettesDirty()) flushPalettesIfDirty().catch((err) => toast(err.message || String(err)));
      try { if (ticksDirty || ticksSaveQueued) flushCommitTicks(); } catch (err) { toast(err.message || String(err)); }
    }
    if (token !== state.navToken) return;
  }
  const slot = state.fighter.groups.flatMap((g) => g.slots).find((s) => s.id === clipId);
  const nextKind = kind || slot?.kind || "clip";
  // Prefer cached clip JSON so switching moves does not wait on the network.
  const clip = await fetchClip(state.fid, clipId, nextKind, { force: !!opts.force });
  if (token !== state.navToken) return;
  state.clipId = clipId;
  state.kind = nextKind;
  state.clip = clip;
  state.clipSpeedLoaded = clampSpeed(state.clip?.speed || 1);
  state.selected.clear();
  if (opts.resetXform) {
    state.celScale = 1;
    state.celScaleX = 1;
    state.celScaleY = 1;
    state.celRotate = 0;
    state.celMove = { x: 0, y: 0 };
    state.celWarp = identWarp();
    state.xform.on = false;
    state.xform.drag = null;
    state.xform.clipOp = null;
    state.xform.clipOnly = applyScope() === "cel";
    clearCelXforms();
    if (state.clipXforms) delete state.clipXforms[clipId];
  } else if (prevId !== clipId) {
    adoptClipXforms(clipId);
  }
  rememberFighterView();
  persistSession();
  markMoveSlot(clipId);
  // Keep image cache — wiping it is what made every switch blink blank.
  afterClip(!(opts.keepCel && opts.cel != null), { keepRev: true });
  if (opts.keepCel && opts.cel != null && state.clip?.frames?.length) {
    state.cel = Math.max(0, Math.min(opts.cel, state.clip.frames.length - 1));
    $("scrub").value = String(state.cel);
    updateReadout();
    syncCelChrome();
  }
  if (prevId !== clipId) {
    loadLiveForOpenView();
    syncXformSliders();
    draw();
  }
  // AUTO: fit blue YOU + red HIT to this move's CURRENT art (quiet, once per art).
  autoFitOnOpen(state.fid, clipId, nextKind);
  // LIVE: a cached move may be older than its FX / boxes on disk - check now.
  setTimeout(() => { liveAreasCheck(true).catch(() => {}); }, 60);
  // Refresh slot counts in the background; do not rebuild before first paint.
  Promise.resolve().then(() => { if (state.clipId === clipId) { renderMoves(); markMoveSlot(clipId); } });
  if (state.ghost.fid && state.ghost.follow) loadGhostClip().catch(() => {});
  if (state.uniqueFid !== state.fid) state.uniqueFid = state.fid, api(`/api/unique/${state.fid}`).then((uniq) => {
    if (uniq?.dups?.length) toast(uniq.dups.map((d) => `${d.a} ≈ ${d.b}`).join(" · "));
  }).catch(() => {});
  // Warm neighbors so the next click is cached.
  prefetchFighterClips(state.fid, clipId);
  if (state.autoplay) {
    startClipPlayback({ fromStart: !(opts.keepCel && opts.cel != null) });
  } else {
    stopClipPlayback();
  }
}

async function prefetchFighterClips(fid, preferId) {
  if (!fid || !state.fighter?.groups) return;
  const slots = state.fighter.groups.flatMap((g) => g.slots || []);
  const ordered = [
    ...slots.filter((s) => s.id === preferId),
    ...slots.filter((s) => s.id !== preferId && (s.cels || s.filled)),
  ].slice(0, 12);
  for (const s of ordered) {
    if (state.fid !== fid) return;
    try { await fetchClip(fid, s.id, s.kind || "clip"); } catch {}
  }
}

function isAudioFile(file) {
  return /^audio\//.test(file.type) || /\.(wav|mp3|ogg|oga|m4a|flac|aiff?)$/i.test(file.name);
}

async function ingestDroppedFiles(fileList, mode, index) {
  const files = [...(fileList || [])];
  if (!files.length) return;
  const audio = files.filter(isAudioFile);
  const images = files.filter((f) => /^image\//.test(f.type) || /\.(png|webp|jpe?g)$/i.test(f.name));
  if (audio.length) {
    try {
      await uploadClipSound(audio[0]);
      if (audio.length > 1) toast("Using the first audio file for this clip.");
    } catch (err) {
      toast(err.message || String(err));
    }
  }
  if (images.length) await uploadFiles(images, mode, index);
  else if (!audio.length) toast("Drop a picture or an audio file.");
}

async function uploadFiles(fileList, mode, index) {
  if (!state.fid || !state.clipId) { toast("Pick a fighter and clip first."); return; }
  const files = [...fileList].filter((f) => /^image\//.test(f.type) || /\.(png|webp|jpe?g)$/i.test(f.name));
  if (!files.length) return;
  files.sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }));
  const fd = new FormData();
  fd.append("fighter", state.fid);
  fd.append("clip", state.clipId);
  fd.append("kind", state.kind);
  fd.append("mode", state.replace ? "replace" : (mode || "append"));
  if (index != null) fd.append("index", String(index));
  fd.append("smart", "0");
  files.forEach((f) => fd.append("files", f, f.name));
  toast(`Importing ${files.length} cel${files.length > 1 ? "s" : ""}…`);
  try {
    const res = await withHistory("Import cels", async () => {
      const r = await fetch(withToken("/api/upload"), { method: "POST", headers: tokenHeaders(), body: fd });
      const data = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(data.error || `Upload failed (${r.status})`);
      return data;
    }, { rollback: false });
    if (res.error) { toast(res.error); return; }
    const hits = (res.targets || []).filter((t) => Number(t.added) > 0);
    const landed = hits.find((t) => t.clip === state.clipId) || hits[0];
    const n = hits.reduce((a, t) => a + Number(t.added || 0), 0);
    const dest = landed?.clip || state.clipId;
    const destKind = landed?.kind || state.kind;
    if (dest && (dest !== state.clipId || destKind !== state.kind)) {
      await selectClip(dest, destKind, { force: true });
    } else {
      await refreshOpenClip(false);
    }
    const frames = state.clip?.frames || [];
    if (n && frames.length) {
      state.cel = Math.max(0, frames.length - n);
      if ($("scrub")) {
        $("scrub").max = String(Math.max(0, frames.length - 1));
        $("scrub").value = String(state.cel);
      }
      updateReadout();
      syncCelChrome();
      revealPlayhead(true);
      draw();
    }
    if (!n) toast("Nothing landed on this clip. Drop the pictures again.");
    else toast(`Added ${n} cel${n === 1 ? "" : "s"} to ${dest}. Preview here — push when it looks right.`, true);
  } catch (err) {
    toast(err.message || String(err));
  }
}

function hideCelMenus() {
  const menu = $("cel-menu");
  if (menu) {
    menu.hidden = true;
    menu.innerHTML = "";
  }
  if ($("tl-dd-list")) $("tl-dd-list").hidden = true;
}

function openCelMenu(x, y, index, id) {
  const frames = state.clip?.frames || [];
  const fr = frames[index];
  if (!fr) return;
  if (![...state.selected].map(String).includes(String(fr.id))) selectCel(index, {});
  const menu = $("cel-menu");
  if (!menu) return;
  const n = state.selected.size;
  const idsOff = [...state.selected].every((id) => isCelOff(frames.find((f) => f.id === id)));
  menu.hidden = false;
  menu.innerHTML = `
    <button type="button" data-act="dup">Duplicate${n > 1 ? ` (${n})` : ""}</button>
    <button type="button" data-act="dup-after">Duplicate after this</button>
    <button type="button" data-act="skip">${idsOff ? "Include in loop" : "Skip in loop"}${n > 1 ? ` (${n})` : ""}</button>
    <button type="button" data-act="del" class="danger">Delete${n > 1 ? ` (${n})` : ""}</button>
  `;
  const pad = 8;
  const w = menu.offsetWidth || 188;
  const h = menu.offsetHeight || 120;
  menu.style.left = `${Math.max(pad, Math.min(x, window.innerWidth - w - pad))}px`;
  menu.style.top = `${Math.max(pad, Math.min(y, window.innerHeight - h - pad))}px`;
  menu.onclick = (ev) => {
    const act = ev.target.closest("button")?.dataset.act;
    hideCelMenus();
    if (act === "dup") duplicateSelected();
    if (act === "dup-after") duplicateSelected(id);
    if (act === "skip") toggleSelectedSkip();
    if (act === "del") deleteSelected();
  };
}

function selectedCelIds() {
  const frames = state.clip?.frames || [];
  let ids = [...state.selected].map(String);
  if (!ids.length && frames[state.cel]) ids = [String(frames[state.cel].id)];
  return frames.filter((f) => ids.includes(String(f.id))).map((f) => f.id);
}

async function duplicateSelected(afterId) {
  const ids = selectedCelIds();
  if (!ids.length) { toast("Select cels on the timeline first."); return; }
  const before = new Set((state.clip?.frames || []).map((f) => f.id));
  try {
    const res = await withHistory("Duplicate cels", () => api("/api/duplicate-frames", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        fighter: state.fid,
        clip: state.clipId,
        kind: state.kind,
        ids,
        after: afterId || "",
      }),
    }), { clips: historyClipsFor("move") });
    if (!adoptClipResponse(res, state.fid, state.clipId, state.kind)) {
      state.clip = res;
      rememberClipCache(state.fid, state.clipId, state.kind, res);
    }
    const newIds = (state.clip.frames || []).filter((f) => !before.has(f.id)).map((f) => f.id);
    state.selected = new Set(newIds);
    const first = (state.clip.frames || []).findIndex((f) => newIds.includes(f.id));
    if (first >= 0) {
      state.cel = first;
      if ($("scrub")) $("scrub").value = String(first);
    }
    afterClip(false);
    toast(`Duplicated ${newIds.length} cel${newIds.length === 1 ? "" : "s"}.`, true);
  } catch (err) {
    toast(err.message || String(err));
  }
}

async function clearTimeline() {
  const frames = state.clip?.frames || [];
  if (!frames.length) { toast("Timeline is already empty."); return; }
  if (!window.confirm(`Clear all ${frames.length} cel${frames.length === 1 ? "" : "s"} from this clip?`)) return;
  state.selected = new Set(frames.map((f) => f.id));
  await deleteSelected();
}

async function deleteSelected() {
  const ids = selectedCelIds();
  if (!ids.length) { toast("Select cels on the timeline first."); return; }
  try {
    const res = await withHistory("Delete cels", () => api("/api/delete-frames", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, ids }),
    }), { clips: historyClipsFor("move") });
    // Keep clipCache in sync — otherwise switching moves reloads the pre-delete frames.
    if (!adoptClipResponse(res, state.fid, state.clipId, state.kind)) {
      state.clip = res;
      rememberClipCache(state.fid, state.clipId, state.kind, res);
    }
    state.selected.clear();
    const n = state.clip?.frames?.length || 0;
    state.cel = Math.min(state.cel, Math.max(0, n - 1));
    afterClip(false);
    toast(`Deleted ${ids.length} cel${ids.length === 1 ? "" : "s"}.`, true);
  } catch (err) {
    toast(err.message || String(err));
  }
}

function modalForm(title, fields, onok) {
  const d = $("modal");
  d.innerHTML = `<h3>${esc(title)}</h3>` + fields.map((f) =>
    `<div class="field"><label>${esc(f.label)}</label><input id="m-${esc(f.key)}" value="${esc(f.value || "")}" placeholder="${esc(f.placeholder || "")}"></div>`
  ).join("") + `<menu><button class="ghost" value="cancel">Cancel</button><button class="gold solid" value="ok">Create</button></menu>`;
  d.showModal();
  d.onclose = () => {};
  d.querySelector("[value=cancel]").onclick = () => d.close();
  d.querySelector("[value=ok]").onclick = async (e) => {
    e.preventDefault();
    const payload = {};
    fields.forEach((f) => { payload[f.key] = d.querySelector(`#m-${f.key}`).value; });
    await onok(payload);
    d.close();
  };
}

function bindGlobal() {
  bindLiveAreas();
  const stashWatch = () => {
    flushClipSpeed();
    persistSession().catch(() => {});
  };
  window.addEventListener("pagehide", stashWatch);
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "hidden") stashWatch();
  });
  bindSplits();
  if (window.ResizeObserver) {
    new ResizeObserver(() => applyLayout(state.layout)).observe($("app"));
    new ResizeObserver(() => applyCanvasFrame()).observe($("stage"));
  } else {
    window.addEventListener("resize", () => applyLayout(state.layout));
  }
  document.addEventListener("pointerdown", (e) => {
    if (e.target.closest("#cel-menu, #tl-dd")) return;
    hideCelMenus();
  });
  document.addEventListener("scroll", hideCelMenus, true);
  const sortMode = $("roster-sort-mode");
  if (sortMode) {
    sortMode.value = state.rosterSort || "recent";
    sortMode.addEventListener("change", () => {
      state.rosterSort = sortMode.value === "done" ? "done" : "recent";
      try { localStorage.setItem("studio_roster_sort", state.rosterSort); } catch {}
      renderRoster();
    });
  }
  $("roster").addEventListener("click", (e) => {
    const pushx = e.target.closest("[data-pushx]");  // PUSH-EXCLUDE
    if (pushx) {
      e.preventDefault();
      e.stopPropagation();
      togglePushExclude(pushx.dataset.pushx);
      return;
    }
    const stock = e.target.closest("[data-stock]");
    if (stock) {
      e.preventDefault();
      e.stopPropagation();
      restartFighterStock(stock.dataset.stock);
      return;
    }
    const card = e.target.closest("[data-fid]");
    if (!card) return;
    noteTouched(card.dataset.fid);
    selectFighter(card.dataset.fid);
    if (isPhone()) setPhoneTab("moves");
  });
  $("moves").addEventListener("click", (e) => {
    if (e.target.closest("#btn-copy-actions")) {
      e.preventDefault();
      copyActionList();
      return;
    }
    if (e.target.closest("#btn-clear-moves-list")) {
      e.preventDefault();
      clearAllMoves();
      return;
    }
    const rgBtn = e.target.closest("[data-regen]");
    if (rgBtn) {
      e.preventDefault();
      e.stopPropagation();
      toggleRegen(state.fid, rgBtn.dataset.regen, rgBtn.dataset.regenKind, rgBtn.dataset.regenLabel);
      return;
    }
    const slot = e.target.closest("[data-clip]");
    if (!slot) return;
    selectClip(slot.dataset.clip, slot.dataset.kind);
    if (isPhone()) setPhoneTab("stage");
  });
  if ($("phone-tabs")) {
    $("phone-tabs").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-tab]");
      if (btn) setPhoneTab(btn.dataset.tab);
    });
  }
  if ($("btn-more")) $("btn-more").onclick = () => toggleMore();
  if ($("btn-view")) $("btn-view").onclick = () => toggleViewPanel();
  if ($("more-backdrop")) $("more-backdrop").onclick = () => closeMore();
  if ($("btn-add-sprites")) $("btn-add-sprites").onclick = () => $("file-pick").click();
  $("more-sheet")?.querySelectorAll("button").forEach((btn) => {
    if (btn.id === "btn-more") return;
    btn.addEventListener("click", () => { if (isPhone()) closeMore(); });
  });
  $("search").oninput = (e) => { state.filter = e.target.value; renderRoster(); renderMoves(); };
  const bindViewToggle = (id, key, label) => {
    if (!$(id)) return;
    $(id).onchange = (e) => {
      const before = !!state[key];
      const after = e.target.checked;
      state[key] = after;
      draw();
      if (before === after) return;
      pushHistory(label, () => { state[key] = before; if ($(id)) $(id).checked = before; draw(); }, () => { state[key] = after; if ($(id)) $(id).checked = after; draw(); });
    };
  };
  bindViewToggle("show-ground", "ground", "Ground overlay");
  bindViewToggle("show-origin", "origin", "Origin overlay");
  bindViewToggle("show-onion", "onion", "Onion skin");
  if ($("show-ruler")) {
    $("show-ruler").checked = !!state.ruler;
    $("show-ruler").onchange = (e) => {
      state.ruler = e.target.checked;
      if (state.ruler && !markList().length) {
        const head = liveHeadAbove() ?? clipHeadAboveAvg();
        if (Number.isFinite(head)) addHeightMark(head, false);
      }
      persistSession({ ruler: !!state.ruler, height_marks: state.heightMarks }).catch(() => {});
      draw();
    };
  }
  if ($("show-boxes")) $("show-boxes").onchange = (e) => {
    const before = snapshotStudio();
    // Range is only show / hide now: areas refit live either way.
    state.boxes.on = e.target.checked;
    if (state.boxes.on) liveAreasCheck(true).catch(() => {});
    syncRangeHud();
    draw();
    pushStudioHistory("Range overlay", before, snapshotStudio());
  };
  if ($("show-dummy")) $("show-dummy").onchange = async (e) => {
    const before = snapshotStudio();
    state.boxes.dummy = e.target.checked;
    if (state.boxes.dummy && !state.ghost.fid && state.fid) {
      await setGhostFighter(state.fid);
      if (state.ghost.clipId !== "idle") await setGhostClip("idle");
    }
    syncRangeHud();
    draw();
    pushStudioHistory("Opponent", before, snapshotStudio());
  };
  const bindGap = (id) => {
    const el = $(id);
    if (!el) return;
    const markGap = () => {
      if (state.boxes.gapBefore == null) state.boxes.gapBefore = dummyGap();
    };
    el.addEventListener("pointerdown", (e) => {
      e.stopPropagation();
      markGap();
    });
    el.addEventListener("focus", markGap);
    el.oninput = (e) => {
      markGap();
      setDummyGap(e.target.value);
      draw();
    };
    const commitGap = () => {
      if (state.boxes.gapBefore == null) return;
      const from = state.boxes.gapBefore;
      const to = dummyGap();
      state.boxes.gapBefore = null;
      if (from === to) return;
      pushHistory("Opponent distance", () => { setDummyGap(from); persistSession().catch(() => {}); draw(); }, () => { setDummyGap(to); persistSession().catch(() => {}); draw(); });
      persistSession().catch(() => {});
    };
    el.addEventListener("pointerup", commitGap);
    el.addEventListener("change", commitGap);
    el.addEventListener("blur", commitGap);
  };
  bindGap("dummy-gap");
  bindGap("dummy-gap-n");
  if ($("range-min")) $("range-min").onclick = (e) => { e.stopPropagation(); setRangeHudMin(true); };
  if ($("range-pill")) $("range-pill").onclick = (e) => { e.stopPropagation(); setRangeHudMin(false); };
  document.querySelectorAll("[data-range-phase]").forEach((btn) => {
    btn.onclick = (e) => {
      e.stopPropagation();
      pinCelPhase(btn.dataset.rangePhase);
    };
  });
  if ($("hit-extend")) {
    const ex = $("hit-extend");
    ex.addEventListener("input", () => {
      const v = Math.max(0, Math.min(40, Math.round(Number(ex.value) || 0)));
      if ($("hit-extend-v")) $("hit-extend-v").textContent = `${v}%`;
      if ($("box-extend-note")) $("box-extend-note").textContent = `${v}%`;
      setHitExtend(v);
      queueHitPreview();
      draw();
    });
    // AUTO: letting go of Extend re-fits You + hit right away (quiet). All moves
    // still needs the gold button (it asks first); here it does this move.
    ex.addEventListener("change", () => {
      setHitExtend(ex.value);
      const sc = hitRefreshScope();
      refreshHitAreasScoped(sc === "character" ? "move" : sc, { quiet: true }).catch(() => {});
    });
  }
  document.querySelectorAll("[data-hit-scope]").forEach((btn) => {
    btn.onclick = (e) => { e.stopPropagation(); setHitRefreshScope(btn.dataset.hitScope); };
  });
  if ($("hit-refresh")) $("hit-refresh").onclick = (e) => {
    e.stopPropagation();
    refreshHitAreasScoped(hitRefreshScope());
  };
  syncHitRefreshChrome();
  if ($("range-hud")) $("range-hud").addEventListener("pointerdown", (e) => e.stopPropagation());
  if ($("range-pill")) $("range-pill").addEventListener("pointerdown", (e) => e.stopPropagation());
  $("flip").onchange = (e) => {
    const before = snapshotStudio();
    state.flip = e.target.checked;
    draw();
    pushStudioHistory("Flip", before, snapshotStudio());
  };
  $("alts").addEventListener("click", (e) => {
    const b = e.target.closest("[data-alt]");
    if (!b) return;
    pickAlt(Number(b.dataset.alt));
  });
  $("play-loop").onchange = (e) => {
    const before = !!state.loop;
    const after = e.target.checked;
    state.loop = after;
    persistSession();
    if (before === after) return;
    pushHistory("Play loop", () => {
      state.loop = before;
      if ($("play-loop")) $("play-loop").checked = before;
      persistSession();
    }, () => {
      state.loop = after;
      if ($("play-loop")) $("play-loop").checked = after;
      persistSession();
    });
  };
  if ($("play-reverse")) {
    $("play-reverse").checked = clipReverse();
    $("play-reverse").onchange = (e) => persistClipReverse(e.target.checked);
  }
  if ($("play-follow")) {
    $("play-follow").checked = !!state.followPlayhead;
    $("play-follow").onchange = (e) => {
      saveFollow(e.target.checked);
      if (state.followPlayhead) revealPlayhead(true);
    };
  }
  if ($("play-autoplay")) {
    $("play-autoplay").checked = !!state.autoplay;
    $("play-autoplay").onchange = (e) => {
      const on = e.target.checked;
      saveAutoplay(on);
      persistSession();
      if (on && state.clip?.frames?.length) startClipPlayback({ fromStart: true });
    };
  }
  $("btn-session-save").onclick = async () => {
    const name = window.prompt("Session name", state.session?.name || "Studio session");
    if (name == null) return;
    const savedName = name.trim() || "Studio session";
    await persistSession({ name: savedName });
    toast("Saving every picture into Studio…");
    const snap = await api("/api/session/snapshot", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ name: savedName }),
    });
    toast(`Pictures saved${snap.name ? ` as ${snap.name}` : ""}. Closing Studio keeps them.`, true);
  };
  $("btn-session-export").onclick = async () => {
    await persistSession();
    const res = await fetch(withToken("/api/session/export"), { headers: tokenHeaders() });
    if (!res.ok) { toast("Could not export the session."); return; }
    const blob = await res.blob();
    const a = document.createElement("a");
    const slug = String(state.session?.name || "studio-session").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "studio-session";
    a.href = URL.createObjectURL(blob);
    a.download = `${slug}.zip`;
    a.click();
    URL.revokeObjectURL(a.href);
    toast("Session exported. Import this zip on the other machine.", true);
  };
  $("btn-session-import").onclick = () => $("session-pick").click();
  if ($("btn-regen")) $("btn-regen").onclick = () => toggleRegenCurrent();
  if ($("btn-regen-export")) $("btn-regen-export").onclick = () => exportRegen();
  if ($("btn-regen-clear")) $("btn-regen-clear").onclick = () => clearRegen();
  async function importSessionFile(file) {
    const fd = new FormData();
    fd.append("file", file, file.name);
    toast("Importing session…");
    const res = await fetch(withToken("/api/session/import"), { method: "POST", headers: tokenHeaders(), body: fd }).then((r) => r.json());
    if (res.error) { toast(res.error); return null; }
    return res;
  }
  $("session-pick").onchange = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    const res = await importSessionFile(file);
    if (!res || res.error) return;
    state.catalog = res.catalog || await api("/api/catalog");
  state.session = res.session || state.catalog.session;
  state.views = state.session.views || state.views || {};
  state.skip = state.session.skip || state.skip || {};
  loadApplyScope(state.session.apply_scope);
  state.heightMarks = state.session.height_marks || state.heightMarks || {};
  if (state.session.ruler != null) state.ruler = !!state.session.ruler;
  if ($("show-ruler")) $("show-ruler").checked = !!state.ruler;
  if (Number.isFinite(Number(state.session.gap))) setDummyGap(state.session.gap);
  paintWatch(state.session.speed ?? 1);
  applyCanvasFrame();
    if ($("play-loop")) $("play-loop").checked = !!state.session.loop;
    state.loop = !!state.session.loop;
    if (state.session.autoplay != null) {
      saveAutoplay(!!state.session.autoplay);
      if ($("play-autoplay")) $("play-autoplay").checked = !!state.autoplay;
    }
    renderRoster();
    const fid = state.session.fighter || state.catalog.fighters[0]?.id;
    if (fid) await selectFighter(fid, state.session.clip || undefined);
    const n = (res.replaced || []).length;
    toast(n ? `Session imported. ${n} fighter${n === 1 ? "" : "s"} loaded from that save.` : "Session imported.", true);
  };
  $("btn-play").onclick = () => {
    if (state.playing) stopClipPlayback();
    else startClipPlayback({ toast: true });
  };
  $("btn-prev").onclick = () => {
    const n = state.clip?.frames?.length || 0;
    if (!n) return;
    selectCel((state.cel - 1 + n) % n, {});
  };
  $("btn-next").onclick = () => {
    const n = state.clip?.frames?.length || 0;
    if (!n) return;
    selectCel((state.cel + 1) % n, {});
  };
  $("scrub").oninput = (e) => {
    selectCel(Number(e.target.value), {});
    state.playing = false;
    updatePlayBtn();
  };
  bindClipSpeedSlider("speed");
  $("btn-undo").onclick = () => requestHistory("undo");
  $("btn-redo").onclick = () => requestHistory("redo");
  $("file-pick").onchange = (e) => {
    const files = e.target.files;
    e.target.value = "";
    uploadFiles(files);
  };
  if ($("sound-pick")) $("sound-pick").onchange = (e) => {
    const file = e.target.files && e.target.files[0];
    e.target.value = "";
    if (file) uploadClipSound(file).catch((err) => toast(err.message || String(err)));
  };
  $("btn-cam").onclick = () => setCamMode(!state.cam.on);
  $("btn-snap").onclick = snapPortrait;
  $("cam-zoom").oninput = (e) => {
    const next = Number(e.target.value);
    const cx = state.cam.x + state.cam.s / 2;
    const cy = state.cam.y + state.cam.s / 2;
    state.cam.s = next;
    state.cam.x = cx - next / 2;
    state.cam.y = cy - next / 2;
    clampCam();
  };
  const view = $("view");
  if ($("btn-xform-reset")) {
    $("btn-xform-reset").onclick = (e) => {
      e.preventDefault();
      e.stopPropagation();
      resetXformPreview();
    };
    $("xform-hud").addEventListener("pointerdown", (e) => e.stopPropagation());
    $("xform-hud").addEventListener("click", (e) => e.stopPropagation());
  }
  if ($("btn-xform-clip")) {
    $("btn-xform-clip").onclick = (e) => {
      e.preventDefault();
      e.stopPropagation();
      toggleClipOnly();
    };
  }
  view.addEventListener("contextmenu", (e) => {
    if (state.cam.on || !rulerOn()) return;
    const pt = canvasPoint(e, view);
    const idx = hitHeightMark(pt, 14);
    if (idx < 0) return;
    e.preventDefault();
    e.stopPropagation();
    removeHeightMark(idx);
  });
  view.addEventListener("pointerdown", (e) => {
    if (e.button !== 0 && e.pointerType === "mouse") return;
    if (!state.cam.on && rulerOn()) {
      const pt = canvasPoint(e, view);
      let idx = hitHeightMark(pt);
      if (idx < 0 && pt.x <= 28) {
        idx = addHeightMark(originXY()[1] - pt.y, false);
      }
      if (idx >= 0) {
        e.preventDefault();
        e.stopPropagation();
        state.heightMark.active = idx;
        state.heightMark.drag = { index: idx, before: markList().slice(), activeValue: markList()[idx] };
        $("stage").classList.add("dragging");
        try { view.setPointerCapture(e.pointerId); } catch {}
        return;
      }
    }
    if (!state.cam.on && state.boxes?.on) {
      const pt = canvasPoint(e, view);
      const hit = hitBoxAt(pt);
      if (!hit && dummyHitAt(pt)) {
        e.preventDefault();
        e.stopPropagation();
        state.boxes.dummyDrag = { x: pt.x, gap: dummyGap(), before: snapshotStudio() };
        $("stage").classList.add("dragging");
        try { view.setPointerCapture(e.pointerId); } catch {}
        return;
      }
      if (hit) {
        e.preventDefault();
        e.stopPropagation();
        const box = ensureCelBox();
        const raw = unflipPoint(pt);
        state.boxes.drag = {
          key: hit.key,
          handle: hit.handle,
          x: raw.x,
          y: raw.y,
          rect: { ...offsetRect(gameBoxToRect(box[hit.key]), liveBoxOffset()) },
          before: snapshotStudio(),
        };
        $("stage").classList.add("dragging");
        try { view.setPointerCapture(e.pointerId); } catch {}
        return;
      }
    }
    if (state.cam.on) {
      e.preventDefault();
      const pt = canvasPoint(e, view);
      const hit = camHit(pt);
      if (!hit) return;
      state.cam.drag = { hit, x: pt.x, y: pt.y, ox: state.cam.x, oy: state.cam.y, os: state.cam.s };
      $("stage").classList.add("dragging");
      try { view.setPointerCapture(e.pointerId); } catch {}
      return;
    }
    const img = currentCelImage();
    if (!img) return;
    state.xform.box = xformBox(img);
    const pt = canvasPoint(e, view);
    const handle = state.xform.on ? xformHit(pt) : (pointInPoly(pt, state.xform.box.pts) ? "move" : null);
    if (!handle) {
      if (clipModeOn()) return;
      if (state.xform.on || state.xform.canvas) {
        state.xform.on = false;
        state.xform.canvas = false;
        draw();
      }
      return;
    }
    e.preventDefault();
    e.stopPropagation();
    const origin = state.clip?.origin || [256, 430];
    const mx = Number(state.celMove?.x || 0);
    const my = Number(state.celMove?.y || 0);
    const piv = scaledPivot(img);
    const vx = piv.x;
    const vy = piv.y;
    const s = liveScale();
    const corners = boxCorners(img);
    const oppName = { nw: "se", ne: "sw", se: "nw", sw: "ne" }[handle];
    const grabLocal = corners[handle] || null;
    const oppLocal = oppName ? corners[oppName] : null;
    const oppCanvas = oppLocal ? xformPoint(oppLocal.x, oppLocal.y, img) : null;
    state.xform.on = true;
    state.xform.canvas = true;
    state.xform.drag = {
      hit: handle,
      x: pt.x,
      y: pt.y,
      ox: mx,
      oy: my,
      os: (s.x + s.y) / 2,
      osx: s.x,
      osy: s.y,
      or: Number(state.celRotate || 0),
      oa: Math.atan2(pt.y - vy, pt.x - vx),
      od: Math.hypot(pt.x - vx, pt.y - vy),
      vx,
      vy,
      grabLocal,
      oppLocal,
      oppCanvas,
      warp: cloneWarp(liveWarp()),
      local0: unxformPoint(pt, img, snapshotXform()),
      moved: false,
      before: snapshotXform(),
      last: { x: mx, y: my },
    };
    $("stage").classList.add("dragging");
    try { view.setPointerCapture(e.pointerId); } catch {}
    draw();
  });
  window.addEventListener("pointermove", (e) => {
    if (state.heightMark?.drag) {
      const pt = canvasPoint(e, view);
      const idx = Number(state.heightMark.drag.index);
      moveHeightMark(idx, originXY()[1] - pt.y, false);
      state.heightMark.drag.activeValue = markList()[idx];
      view.style.cursor = "ns-resize";
      return;
    }
    if (state.boxes?.dummyDrag) {
      const pt = canvasPoint(e, view);
      const d = state.boxes.dummyDrag;
      setDummyGap(d.gap + (state.flip ? d.x - pt.x : pt.x - d.x));
      draw();
      return;
    }
    if (state.boxes?.drag) {
      applyBoxDrag(canvasPoint(e, view));
      draw();
      return;
    }
    if (state.cam.drag) {
      const pt = canvasPoint(e, view);
      const d = state.cam.drag;
      const dx = pt.x - d.x;
      const dy = pt.y - d.y;
      if (d.hit === "move") {
        state.cam.x = d.ox + dx;
        state.cam.y = d.oy + dy;
      } else {
        let x1 = d.ox, y1 = d.oy, x2 = d.ox + d.os, y2 = d.oy + d.os;
        if (d.hit.includes("w")) x1 = d.ox + dx;
        if (d.hit.includes("e")) x2 = d.ox + d.os + dx;
        if (d.hit.includes("n")) y1 = d.oy + dy;
        if (d.hit.includes("s")) y2 = d.oy + d.os + dy;
        const side = Math.max(48, Math.max(x2 - x1, y2 - y1));
        if (d.hit.includes("w")) x1 = x2 - side;
        else x2 = x1 + side;
        if (d.hit.includes("n")) y1 = y2 - side;
        else y2 = y1 + side;
        state.cam.x = x1;
        state.cam.y = y1;
        state.cam.s = side;
      }
      clampCam();
      $("cam-zoom").value = String(Math.round(state.cam.s));
      return;
    }
    const pt = canvasPoint(e, view);
    if (state.xform.drag) {
      const d = state.xform.drag;
      const dx = pt.x - d.x;
      const dy = pt.y - d.y;
      if (Math.hypot(dx, dy) > 1) d.moved = true;
      const vx = d.vx ?? (state.flip ? workCanvas() - ((state.clip?.origin || [256, 430])[0] + d.ox) : (state.clip?.origin || [256, 430])[0] + d.ox);
      const vy = d.vy ?? ((state.clip?.origin || [256, 430])[1] + d.oy);
      if (warpModeOn() && isWarpHit(d.hit)) {
        const img = currentCelImage();
        const local = img ? unxformPoint(pt, img, d.before) : { x: d.local0?.x || 0, y: d.local0?.y || 0 };
        let ax = local.x - (d.local0?.x || 0);
        let ay = local.y - (d.local0?.y || 0);
        if (e.shiftKey) {
          if (Math.abs(ax) >= Math.abs(ay)) ay = 0;
          else ax = 0;
        }
        if (e.altKey) {
          ax = Math.round(ax);
          ay = Math.round(ay);
        }
        const next = cloneWarp(d.warp || identWarp());
        const bump = (keys, x, y) => keys.forEach((k) => { next[k].x += x; next[k].y += y; });
        if (d.hit === "nw") bump(["nw"], ax, ay);
        else if (d.hit === "ne") bump(["ne"], ax, ay);
        else if (d.hit === "se") bump(["se"], ax, ay);
        else if (d.hit === "sw") bump(["sw"], ax, ay);
        else if (d.hit === "n") bump(["nw", "ne"], ax, ay);
        else if (d.hit === "s") bump(["sw", "se"], ax, ay);
        else if (d.hit === "e") bump(["ne", "se"], ax, ay);
        else if (d.hit === "w") bump(["nw", "sw"], ax, ay);
        state.celWarp = clampWarp(next);
      } else if (d.hit === "move") {
        const raw = { x: d.ox + (state.flip ? -dx : dx), y: d.oy + dy };
        const img = currentCelImage();
        const snapped = snapCelMove(raw.x, raw.y, img, e.ctrlKey || e.metaKey);
        state.celMove = { x: snapped.x, y: snapped.y };
        d.last = raw;
      } else if (isScaleHit(d.hit)) {
        const img = currentCelImage();
        const free = (e.ctrlKey || e.metaKey) && d.oppLocal && d.grabLocal && img;
        if (free) {
          const local = unxformPoint(pt, img, d.before);
          const bx = d.grabLocal.x - d.oppLocal.x;
          const by = d.grabLocal.y - d.oppLocal.y;
          let sx = d.osx;
          let sy = d.osy;
          if (Math.abs(bx) > 1) sx = d.osx * ((local.x - d.oppLocal.x) / bx);
          if (Math.abs(by) > 1) sy = d.osy * ((local.y - d.oppLocal.y) / by);
          setLiveScale(sx, sy);
          state.celMove = { x: d.ox, y: d.oy };
          const now = xformPoint(d.oppLocal.x, d.oppLocal.y, img);
          const dcx = d.oppCanvas.x - now.x;
          const dcy = d.oppCanvas.y - now.y;
          state.celMove = {
            x: d.ox + (state.flip ? -dcx : dcx),
            y: d.oy + dcy,
          };
        } else {
          const dist = Math.hypot(pt.x - vx, pt.y - vy);
          const ratio = d.od > 4 ? dist / d.od : 1;
          setLiveScale(d.osx * ratio, d.osy * ratio);
        }
      } else if (d.hit === "rotate") {
        const ang = Math.atan2(pt.y - vy, pt.x - vx);
        const delta = (ang - d.oa) * 180 / Math.PI;
        state.celRotate = wrapDeg(state.flip ? d.or - delta : d.or + delta);
      }
      syncXformSliders();
      draw();
      return;
    }
    if (!state.cam.on) {
      if (rulerOn() && (hitHeightMark(pt) >= 0 || pt.x <= 28)) {
        view.style.cursor = "ns-resize";
        return;
      }
      const boxHit = state.boxes?.on ? hitBoxAt(pt) : null;
      if (boxHit) {
        const cur = {
          move: "move", n: "ns-resize", s: "ns-resize", e: "ew-resize", w: "ew-resize",
          nw: "nwse-resize", se: "nwse-resize", ne: "nesw-resize", sw: "nesw-resize",
        };
        view.style.cursor = cur[boxHit.handle] || "move";
        return;
      }
      if (dummyHitAt(pt)) {
        view.style.cursor = "ew-resize";
        return;
      }
      const img = currentCelImage();
      if (img) state.xform.box = xformBox(img);
      const hit = state.xform.on ? xformHit(pt) : (state.xform.box && pointInPoly(pt, state.xform.box.pts) ? "move" : null);
      view.style.cursor = xformCursor(hit);
    }
  });
  const endPointer = () => {
    if (state.heightMark?.drag) {
      const before = state.heightMark.drag.before;
      state.heightMark.drag = null;
      $("stage").classList.remove("dragging");
      persistHeightMarkAfterDrag(before);
      draw();
      return;
    }
    const boxDrag = state.boxes?.drag;
    const dummyDrag = state.boxes?.dummyDrag;
    const drag = state.xform.drag;
    const camDrag = state.cam.drag;
    if (dummyDrag) {
      state.boxes.dummyDrag = null;
      $("stage").classList.remove("dragging");
      pushStudioHistory("Opponent distance", dummyDrag.before, snapshotStudio());
      persistSession().catch(() => {});
      draw();
      return;
    }
    if (boxDrag) {
      state.boxes.drag = null;
      $("stage").classList.remove("dragging");
      pushStudioHistory("Boxes", boxDrag.before, snapshotStudio(), true);
      saveHitBoxes().catch((err) => toast(err.message || String(err)));
      draw();
      return;
    }
    if (!drag && !camDrag) return;
    if (drag?.moved && drag.before && !sameXform(drag.before, snapshotXform())) {
      commitLiveEdit();
    }
    endXformEdit();
    state.xform.guides = [];
    state.cam.drag = null;
    state.xform.drag = null;
    applyDeferredXformLandings();
    $("stage").classList.remove("dragging");
    draw();
  };
  window.addEventListener("pointerup", endPointer);
  window.addEventListener("pointercancel", endPointer);
  $("stage").addEventListener("wheel", (e) => {
    if (state.cam.on) {
      e.preventDefault();
      const next = state.cam.s * (e.deltaY < 0 ? 0.92 : 1.08);
      const cx = state.cam.x + state.cam.s / 2;
      const cy = state.cam.y + state.cam.s / 2;
      state.cam.s = next;
      state.cam.x = cx - next / 2;
      state.cam.y = cy - next / 2;
      clampCam();
      $("cam-zoom").value = String(Math.round(state.cam.s));
      return;
    }
    if (!state.xform.on) return;
    e.preventDefault();
    if (!state.xform.wheelBefore) state.xform.wheelBefore = snapshotXform();
    const s = liveScale();
    const k = e.deltaY < 0 ? 1.06 : 0.94;
    setLiveScale(s.x * k, s.y * k);
    syncXformSliders();
    draw();
    if (wheelCommitTimer) clearTimeout(wheelCommitTimer);
    wheelCommitTimer = setTimeout(finishWheel, 150);
  }, { passive: false });
  async function clearAllMoves() {
    if (!state.fid) return;
    const name = state.fighter?.name || state.fid;
    if (!confirm(`Clear every picture on ${name}? Action names stay. Undo can bring them back.`)) return;
    toast("Clearing every action…");
    try {
      const res = await withHistory("Clear all moves", () => api("/api/clear-moves", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ fighter: state.fid }),
      }), { game: true });
      state.clipXforms = {};
      clearCelXforms();
      applyXformSnap(identXform());
      state.fighter = res.fighter || await api(`/api/fighter/${state.fid}`);
      if (state.clipId) {
        state.clip = await api(`/api/clip/${state.fid}/${state.clipId}?kind=${state.kind}`);
      }
      renderRoster();
      renderMoves();
      afterClip(true);
      toast(`Cleared ${res.cleared || "all"} actions.`, true);
    } catch (err) {
      toast(err.message || String(err));
    }
  }
  if ($("btn-clear-moves")) $("btn-clear-moves").onclick = () => clearAllMoves();
  $("btn-revert").onclick = async () => {
    if (!state.clipId) return;
    if (!confirm("Discard the draft and go back to the last pushed game clip?")) return;
    state.clip = await withHistory("Revert draft", () => api("/api/revert", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind }),
    }));
    await refreshOpenClip(false);
    toast("Draft discarded.", true);
  };
  function livePreviewPending() {
    if (!sameXform(snapshotXform(), identXform())) return true;
    return Object.values(state.celXforms || {}).some((xf) => xf && !sameXform(xf, identXform()));
  }

  async function flushPendingForPush() {
    // Write the edit that is on screen into the pictures first. Push then copies
    // those pictures. It must not zero the sliders and snap the canvas back.
    if (livePreviewPending()) {
      toast("Saving the on-screen edit into the pictures…");
      await flushLiveEdits();
    }
    await flushPalettesIfDirty();
    try { if (state.clipId && (ticksDirty || ticksSaveQueued)) await flushCommitTicks(); } catch (err) { toast(err.message || String(err)); }
  }
  $("btn-push-clip").onclick = async () => {
    if (!state.clipId) return;
    toast("Writing this action into the game…");
    try {
      await flushPendingForPush();
      await withHistory("Push clip", () => api("/api/push", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, skip: state.skip?.[skipKey()] || [] }),
      }), { game: true, rollback: false });
      await refreshOpenClip(false);
      toast("Clip copied into the game. The pictures stayed.", true);
    } catch (err) {
      toast(err.message || String(err));
      await refreshOpenClip(false);
    }
  };
  $("btn-push-fighter").onclick = async () => {
    if (!state.fid) return;
    toast("Pushing this fighter into the game…");
    try {
      await flushPendingForPush();
      const res = await withHistory("Push to game", () => api("/api/push", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ fighter: state.fid, all: true }),
      }), { game: true, rollback: false });
      await refreshOpenClip(false);
      await refreshPushedPortrait(res.portrait);
      const missed = (res.errors || []).length;
      toast(missed
        ? `Pushed ${(res.clips || []).length} clip(s). ${missed} skipped so existing game files stay.`
        : `Copied ${state.fighter?.name || state.fid} into Versus, including the select picture.`, true);
    } catch (err) {
      toast(err.message || String(err));
      await refreshOpenClip(false);
    }
  };
  if ($("btn-push-list")) $("btn-push-list").onclick = () => openPushList();  // PUSH-EXCLUDE
  if ($("btn-push-all")) $("btn-push-all").onclick = async () => {
    // PUSH-EXCLUDE: excluded fighters are skipped server-side; counts shown here.
    // PUSH-PROGRESS (push_progress_20261029): button locks, live bar + ETA, errors shown.
    const btn = $("btn-push-all");
    if (btn.disabled || pushProgress.timer) { toast("Push all is already running - see the progress bar."); return; }
    const pc = pushAllCounts();
    if (pc.total && !pc.push) {
      toast(`All ${pc.total} fighters are excluded from Push all. Open "Push all list" to include some.`);
      return;
    }
    btn.disabled = true;
    pushProgress.ownRequest = true;
    toast(`Pushing ${pc.push} of ${pc.total} fighters (${pc.skip} excluded)\u2026`);
    showPushProgress({ running: true, percent: 0, total_fighters: pc.push, done_fighters: 0 }, "Saving open edits\u2026");
    startPushProgressPoll();
    try {
      await flushPendingForPush();
      const res = await withHistory("Push all", () => api("/api/push", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ roster: true }),
      }), { game: true, rollback: false });
      stopPushProgressPoll();
      await refreshOpenClip(false);
      const mine = (res.fighters || []).find((f) => f.id === state.fid);
      if (mine) await refreshPushedPortrait(mine.portrait);
      const n = (res.fighters || []).length;
      const total = Number(res.total || n);
      const skipped = (res.excluded || []).length;
      const tail = skipped ? ` (${skipped} excluded)` : "";
      const missed = (res.errors || []).length;
      const clipMiss = (res.fighters || []).reduce((t, f) => t + ((f.errors || []).length), 0);
      const msg = missed || clipMiss
        ? `Pushed ${n} of ${total} fighter(s)${tail}, ${res.clips || 0} clip(s). ${missed + clipMiss} skipped so existing game files stay.`
        : `Pushed ${n} of ${total} fighter(s) into Versus${tail}, ${res.clips || 0} clip(s), including select pictures.`;
      showPushProgress({ running: false, percent: 100 }, msg, !(missed || clipMiss));
      toast(msg, !(missed || clipMiss));
    } catch (err) {
      stopPushProgressPoll();
      const msg = err.message || String(err);
      showPushProgress({ running: false, percent: 0 }, `Push all stopped: ${msg}`, false);
      toast(msg);
      if (/already running/i.test(msg)) startPushProgressPoll();
    } finally {
      pushProgress.ownRequest = false;
      if (!pushProgress.timer) btn.disabled = false;
    }
  };
  if ($("ghost-fighter")) {
    $("ghost-fighter").onchange = (e) => setGhostFighter(e.target.value);
    $("ghost-clip").onchange = (e) => setGhostClip(e.target.value);
    $("ghost-sil").onchange = (e) => {
      state.ghost.silhouette = e.target.checked;
      draw();
    };
  }
  $("btn-new-fighter").onclick = () => {
    modalForm("New fighter", [
      { key: "name", label: "Name", placeholder: "Night Courier" },
      { key: "id", label: "Id (optional)", placeholder: "night_courier" },
      { key: "archetype", label: "Archetype", placeholder: "Rushdown" },
      { key: "identity", label: "Identity" },
    ], async (p) => {
      const created = await api("/api/create-character", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(p),
      });
      state.catalog = await api("/api/catalog");
      await selectFighter(created.id);
    });
  };
  $("btn-new-clip").onclick = () => {
    if (!state.fid) { toast("Pick a fighter first."); return; }
    modalForm("New clip / unknown move", [
      { key: "label", label: "Label", placeholder: "Night Slash" },
      { key: "id", label: "Clip id (optional)", placeholder: "night_slash" },
      { key: "command", label: "Command", placeholder: "236H" },
      { key: "kind", label: "Kind", placeholder: "strike" },
      { key: "budget", label: "Cel budget", value: "16" },
    ], async (p) => {
      p.fighter = state.fid;
      p.move_kind = p.kind;
      p.kind = p.kind === "fx" ? "fx" : "clip";
      const res = await withHistory("Create clip", () => api("/api/create-clip", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(p),
      }));
      state.fighter = res.fighter;
      renderMoves();
      if (res.clip) await selectClip(res.clip);
    });
  };

  const stage = $("stage");
  const veil = $("drop-veil");
  const isFileDrag = (e) => {
    const types = e.dataTransfer?.types;
    if (!types) return false;
    return [...types].includes("Files");
  };
  const showVeil = (e) => {
    if (!isFileDrag(e)) return;
    e.preventDefault();
    veil.classList.add("show");
  };
  const hideVeil = () => veil.classList.remove("show");
  ["dragenter", "dragover"].forEach((ev) => {
    document.addEventListener(ev, showVeil);
  });
  document.addEventListener("dragleave", (e) => {
    if (e.relatedTarget && document.contains(e.relatedTarget)) return;
    hideVeil();
  });
  document.addEventListener("dragend", hideVeil);
  window.addEventListener("pointerup", hideVeil);
  document.addEventListener("drop", async (e) => {
    e.preventDefault();
    hideVeil();
    if (e.dataTransfer?.files?.length) await ingestDroppedFiles(e.dataTransfer.files);
  });
  stage.addEventListener("click", () => {
    if (state.cam.on) return;
    if (!(state.clip?.frames || []).length) $("file-pick").click();
  });

  window.addEventListener("pointerup", () => { state.paintSelect = false; });
  const reapplyMoveSnap = (ctrl) => {
    const d = state.xform.drag;
    if (!d || d.hit !== "move" || !d.last) return;
    const snapped = snapCelMove(d.last.x, d.last.y, currentCelImage(), ctrl);
    state.celMove = { x: snapped.x, y: snapped.y };
    syncXformSliders();
    draw();
  };
  window.addEventListener("keydown", (e) => {
    const field = e.target?.closest?.("input, textarea, select");
    if ((e.ctrlKey || e.metaKey) && (e.key.toLowerCase() === "z" || e.key.toLowerCase() === "y")) {
      if (!field || isXformField(e.target)) {
        e.preventDefault();
        requestHistory(e.key.toLowerCase() === "y" || e.shiftKey ? "redo" : "undo");
        return;
      }
    }
    if (field) return;
    if (e.key === "Control" || e.key === "Meta") reapplyMoveSnap(true);
    if (e.key === "Escape") {
      if (!$("cel-menu")?.hidden || !$("tl-dd-list")?.hidden) { e.preventDefault(); hideCelMenus(); return; }
      if (state.xform.on || state.xform.clipOp || state.xform.clipOnly) {
        e.preventDefault();
        if (clipModeOn()) {
          toggleClipOnly(false);
          return;
        }
        state.xform.on = false;
        state.xform.clipOp = null;
        state.xform.clipOnly = false;
        syncClipOpChrome();
        draw();
        return;
      }
    }
    if (e.key === "c" && !e.ctrlKey && !e.metaKey) { e.preventDefault(); $("btn-cam").click(); }
    if (e.key === "Enter" && state.cam.on) { e.preventDefault(); snapPortrait(); }
    if (e.code === "Space") { e.preventDefault(); $("btn-play").click(); }
    if (e.key.startsWith("Arrow") && state.xform.canvas) {
      const step = e.shiftKey ? 10 : 1;
      const dx = e.key === "ArrowLeft" ? -step : e.key === "ArrowRight" ? step : 0;
      const dy = e.key === "ArrowUp" ? -step : e.key === "ArrowDown" ? step : 0;
      if (dx || dy) {
        e.preventDefault();
        nudgeSelected(dx, dy);
        return;
      }
    }
    if (e.key === "ArrowLeft") $("btn-prev").click();
    if (e.key === "ArrowRight") $("btn-next").click();
    if (e.key === "Delete" || e.key === "Backspace") { e.preventDefault(); deleteSelected(); }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "d") {
      e.preventDefault();
      duplicateSelected();
      return;
    }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "a") {
      e.preventDefault();
      state.selected = new Set((state.clip?.frames || []).map((f) => f.id));
      syncCelChrome();
    }
    if (e.key === "l" || e.key === "L") {
      e.preventDefault();
      const on = !sizeLockOf().on;
      if ($("lock-size")) $("lock-size").checked = on;
      postSizeLock(on ? "arm" : "none");
      return;
    }
    if (e.key === "o") $("show-onion").click();
    if ((e.key === "m" || e.key === "M") && !e.ctrlKey && !e.metaKey && !e.altKey) { e.preventDefault(); toggleRegenCurrent(); }
    if (e.key === "g") $("show-ground").click();
    if (["1", "2", "3", "4"].includes(e.key)) {
      pickAlt(Number(e.key) - 1);
    }
  });
  window.addEventListener("keyup", (e) => {
    if (e.key === "Control" || e.key === "Meta") reapplyMoveSnap(false);
    if (e.key.startsWith("Arrow")) finishNudge();
  });
}

function paintBackend(status) {
  const chip = $("backend-chip");
  const sub = $("studio-sub");
  if (chip) {
    chip.classList.add("ok");
    chip.textContent = status.lan ? `Backend · ${status.lan}:${status.port}` : "Backend live";
    chip.title = status.phone_url || (status.urls || []).slice(-1)[0] || "";
  }
  if (sub) {
    sub.textContent = "Edits write into this Syndicate game";
    const brand = sub.closest(".brand");
    if (brand) brand.title = sub.textContent;
  }
}

function showGate(message) {
  const gate = $("gate");
  if (!gate) return;
  gate.hidden = false;
  if ($("gate-err")) $("gate-err").textContent = message || "";
  if ($("gate-token")) $("gate-token").focus();
}

async function unlockStudio() {
  const password = ($("gate-token")?.value || "").trim();
  if (!password) {
    showGate("Enter the studio password from the game.");
    return;
  }
  try {
    const res = await fetch("/api/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ password }),
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) {
      showGate(body.error || "Could not unlock.");
      return;
    }
    if (body.token) setStudioToken(body.token);
    hideGate();
    if (await tryStatus()) await bootStudio();
  } catch (err) {
    showGate(err.message || String(err));
  }
}

function hideGate() {
  if ($("gate")) $("gate").hidden = true;
}

async function tryStatus() {
  try {
    const status = await api("/api/status");
    if (status.token) setStudioToken(status.token);
    paintBackend(status);
    return true;
  } catch (err) {
    showGate(err.needToken ? "Enter the studio password from the game (Title → Sprite Studio)." : (err.message || String(err)));
    return false;
  }
}

async function boot() {
  captureTokenFromUrl();
  setPhoneTab(document.body.dataset.tab || "stage");
  window.addEventListener("resize", () => {
    if (!isPhone()) closeMore();
    setPhoneTab(document.body.dataset.tab || "stage");
  });
  bindGlobal();
  if ($("gate-go")) {
    $("gate-go").onclick = () => unlockStudio().catch((err) => showGate(err.message || String(err)));
  }
  if ($("gate-token")) {
    $("gate-token").addEventListener("keydown", (e) => {
      if (e.key === "Enter") $("gate-go").click();
    });
  }
  if (!(await tryStatus())) return;
  await bootStudio();
}

async function bootStudio() {
  hideGate();
  const regenP = loadRegen();
  state.catalog = await api("/api/catalog");
  await regenP;
  state.session = state.catalog.session || state.session;
  state.views = state.session.views || {};
  state.skip = state.session.skip || {};
  loadApplyScope(state.session.apply_scope);
  state.heightMarks = state.session.height_marks || {};
  if (state.session.ruler != null) state.ruler = !!state.session.ruler;
  if ($("show-ruler")) $("show-ruler").checked = !!state.ruler;
  if (Number.isFinite(Number(state.session.gap))) setDummyGap(state.session.gap);
  state.loop = state.session.loop !== false;
  state.alt = Number(state.session.alt || 0);
  if ($("play-loop")) $("play-loop").checked = state.loop;
  state.followPlayhead = loadFollow();
  if ($("play-follow")) $("play-follow").checked = !!state.followPlayhead;
  state.autoplay = loadAutoplay();
  if ($("play-autoplay")) $("play-autoplay").checked = !!state.autoplay;
  paintWatch(state.session.speed ?? 1);
  state.layout = loadLayout();
  applyLayout(state.layout);
  applyCanvasFrame();
  renderRoster();
  renderInspect();
  const first = state.session.fighter || state.catalog.fighters[0]?.id;
  if (first) await selectFighter(first, state.session.clip || undefined);
  if (state.boxes.dummy && !state.ghost.fid && state.fid) {
    await setGhostFighter(state.fid);
    if (state.ghost.clipId !== "idle") await setGhostClip("idle");
  }
  if ($("show-dummy")) $("show-dummy").checked = !!state.boxes.dummy;
  setDummyGap(state.boxes.gap || 160);
  requestAnimationFrame(tick);
  resumePushProgressIfRunning();  // PUSH-PROGRESS
}

boot().catch((err) => toast(err.message || String(err)));
