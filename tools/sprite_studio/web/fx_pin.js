/* FX on body: see the move and its *_sig / *_plate effect together, exactly as the game draws them.
 *
 * ORIGIN CONVENTION (same as game/scripts/view/fighter_view.gd _sync_plate, tools/sprite_studio/fx_pin.py):
 *   The FX canvas pixel `origin` is drawn on the fighter's feet = body canvas pixel `body_origin`
 *   (fighter JSON "origin", default [256, 430]). Same scale and flip as the body.
 *     FX pixel (px, py) -> body pixel (px - origin.x + body_origin.x, py - origin.y + body_origin.y)
 *   So we draw the FX cel translated by (body_origin - origin), and dragging the FX on screen by
 *   (dx, dy) stores origin - (dx, dy).  (Bigger origin.y = FX higher; bigger origin.x = FX further back.)
 *   Studio's plain FX view draws FX cels un-shifted on the body canvas, which is why a mouth mark
 *   made on the move looked ABOVE the YAP cone while the game drew the cone above the mouth.
 *
 * Game cel sync: FX frame = floor(body_cel * fx_frames / body_frames) (FighterDef.fx_overlay_texture),
 * counted over enabled cels only (Push drops OFF cels).
 *
 * mudjaw_fx_view_20261030: FX cels are drawn at their TRUE size (960 x 720 sig, 2400 x 1080
 * plate) - not the 512-fitted copy app.js keeps for editing - and the move view zooms out
 * while Place FX is on, so Studio == fight for the same origin.
 *
 * Kept in its own file so app.js (scale / apply-to work) is untouched: it wraps the global draw().
 */
(function () {
  "use strict";
  if (typeof state === "undefined" || typeof draw !== "function") return;
  const SUF = /_(sig|plate)$/;
  const LS = "fxpin.v1";
  let saved = {};
  try { saved = JSON.parse(localStorage.getItem(LS) || "{}") || {}; } catch (_) { saved = {}; }
  const P = {
    key: "", loading: "", info: null, other: null, cache: new Map(), err: "",
    onBody: saved.onBody !== false,     // FX view: draw the move's body cel under the FX
    showFx: saved.showFx !== false,     // both views: FX visible
    showBody: saved.showBody !== false, // FX view: body visible
    placeBody: !!saved.placeBody,       // body view: drag moves the FX
    // fx_pin_fix_20261030: default "fit" = zoom out until the WHOLE FX canvas is on screen,
    // because the game draws all of it (the old fixed 512 view hid most big FX).
    zoom: saved.zoom2 === undefined ? "fit" : (saved.zoom2 === "fit" ? "fit" : (Number(saved.zoom2) || "fit")),
    view: { z: 1, cx: 256, cy: 256 },
    bodyLive: null, drag: null, saveT: 0, dirty: false,
    // fx_scale_move_20261031: "effect" = whole FX clip (all cels of this _sig/_plate),
    // "frame" = only the FX frame on screen. On the move view, Place FX follows Studio
    // Apply To (This cel / This move) instead of duplicating scope controls.
    scope: saved.scope === "frame" ? "frame" : "effect", odirty: false, xdirty: false, saveSeq: 0,
    fxBox: null, hitSyncT: 0,
  };
  window.fxPin = P;
  const persist = () => {
    try {
      localStorage.setItem(LS, JSON.stringify({ onBody: P.onBody, showFx: P.showFx, showBody: P.showBody, placeBody: P.placeBody, zoom2: P.zoom, scope: P.scope === "frame" ? "frame" : "effect" }));
    } catch (_) {}
  };

  /** Shared with move Apply To when Place FX is on the body move. */
  function fxScopeMode() {
    if (isBodyView() && P.placeBody && typeof applyScope === "function") {
      return applyScope() === "cel" ? "frame" : "effect";
    }
    return P.scope === "frame" ? "frame" : "effect";
  }
  P.fxScopeMode = fxScopeMode;

  const isFxView = () => state.kind === "fx" && SUF.test(String(state.clipId || ""));
  const isBodyView = () => state.kind !== "fx" && !!state.clipId;
  const viewKey = () => (state.fid && state.clipId ? `${state.fid}/${state.clipId}/${state.kind}` : "");
  const ready = () => !!(P.info && P.info.has_fx && P.key === viewKey());
  const ownRender = () => ready() && isFxView() && P.onBody && !state.cam?.on;
  const placing = () => ready() && !state.cam?.on && (ownRender() || (isBodyView() && P.placeBody && P.showFx));

  function liveList(frames, current) {
    const out = [];
    (frames || []).forEach((fr, i) => {
      const off = !!fr?.off || (current && typeof isCelOff === "function" && isCelOff(fr));
      if (!off) out.push(i);
    });
    return out;
  }
  function liveIndexOf(list, i) {
    let best = 0;
    for (let k = 0; k < list.length; k++) if (list[k] <= i) best = k;
    return best;
  }
  const bodyFrames = () => (isFxView() ? P.other?.frames : state.clip?.frames) || [];
  const fxFrames = () => (isFxView() ? state.clip?.frames : P.other?.frames) || [];

  function refresh() {
    const key = viewKey();
    if (key === P.key || key === P.loading) return;
    P.info = null; P.other = null; P.err = ""; P.bodyLive = null; P.drag = null; P.fxRef = null;
    P.key = ""; P.loading = key;
    if (!key) { P.loading = ""; syncHud(); return; }
    const fid = state.fid, clip = state.clipId, fxView = isFxView();
    api(`/api/fx-pin/${fid}/${clip}`).then(async (info) => {
      if (viewKey() !== key) return;
      let other = null;
      if (info && info.has_fx) {
        const oc = fxView ? info.body_clip : info.fx_clip;
        const ok = fxView ? "clip" : "fx";
        try { other = await api(`/api/clip/${fid}/${oc}?kind=${ok}`); } catch (e) { P.err = String(e.message || e); }
      }
      if (viewKey() !== key) return;
      P.info = info; P.other = other; P.cache = new Map(); P.key = key; P.loading = "";
      P.fxRef = fxView ? state.clip : null;
      draw();
    }).catch((e) => { if (P.loading === key) { P.loading = ""; P.key = key; P.err = String(e.message || e); syncHud(); } });
  }

  function img(fr, current) {
    if (!fr) return null;
    if (current) {
      const im = cachedFrame(state.cache, fr);
      if (!im) loadFrame(fr);
      return im;
    }
    const im = cachedFrame(P.cache, fr);
    if (!im) loadIntoCache(P.cache, fr, state.assetRev, () => draw(), { keep: true }).catch(() => {});
    return im;
  }

  // mudjaw_fx_view_20261030: app.js processImage() squashes EVERY cel into a 512 x 512
  // canvas (fitIntoCanvas: scale min(512/w,512/h), bottom-aligned). A 960 x 720 sig became
  // 512 x 384 drawn 128 px down, so Studio showed the FX at 0.53x size and in the wrong
  // spot while the game draws the real 960 x 720 picture at the pin. FX on body must use
  // the FX at its TRUE pixel size: load the original PNG; until it arrives, undo the fit.
  const fullFx = new Map();
  const unfitCache = new WeakMap();
  function unfit(proc) {
    if (!proc) return null;
    const w = proc._srcW, h = proc._srcH, C = proc.width || 512;
    if (!w || !h || (w === C && h === C)) return proc;
    let c = unfitCache.get(proc);
    if (c) return c;
    const s = Math.min(C / w, C / h), dw = w * s, dh = h * s;
    c = document.createElement("canvas");
    c.width = w; c.height = h;
    c.getContext("2d").drawImage(proc, (C - dw) / 2, C - dh, dw, dh, 0, 0, w, h);
    unfitCache.set(proc, c);
    return c;
  }
  function fxImg(fr, current) {
    if (!fr) return null;
    const proc = img(fr, current);
    const url = typeof frameSrc === "function" ? frameSrc(fr) : String(fr.url || "");
    if (!url) return unfit(proc);
    let rec = fullFx.get(url);
    if (!rec) {
      const im = new Image();
      rec = { im, ok: false };
      im.onload = () => { rec.ok = true; draw(); };
      im.onerror = () => { rec.err = true; };
      im.src = url;
      fullFx.set(url, rec);
      while (fullFx.size > 160) fullFx.delete(fullFx.keys().next().value);
    }
    return rec.ok ? rec.im : unfit(proc);
  }
  P.fxImg = fxImg; // test hook

  // Which body cel + FX frame are on screen together (game mapping).
  function pair() {
    const bf = bodyFrames(), ff = fxFrames();
    const bl = liveList(bf, !isFxView()), fl = liveList(ff, isFxView());
    const nb = Math.max(1, bl.length), nf = Math.max(1, fl.length);
    let bLive, fLive;
    if (isFxView()) {
      fLive = liveIndexOf(fl, state.cel);
      const maps = (b) => Math.min(nf - 1, Math.floor(b * nf / nb)) === fLive;
      if (P.bodyLive != null && P.bodyLive < nb && maps(P.bodyLive)) bLive = P.bodyLive;
      else {
        bLive = Math.min(nb - 1, Math.ceil(fLive * nb / nf));
        if (!maps(bLive)) bLive = Math.min(nb - 1, Math.floor(fLive * nb / nf));
      }
    } else {
      bLive = liveIndexOf(bl, state.cel);
      fLive = Math.min(nf - 1, Math.floor(bLive * nf / nb));
    }
    const shown = isFxView() ? Math.min(nf - 1, Math.floor(bLive * nf / nb)) === fLive : true;
    return { bf, ff, bl, fl, nb, nf, bLive, fLive, bi: bl[bLive], fi: fl[fLive], shown };
  }

  const org = () => P.info.origin;
  const bo = () => P.info.body_origin || [256, 430];
  const flipOn = () => !!state.flip && !state.cam?.on;

  // ---- FX scale + per-frame move (fx_scale_move_20261031) -----------------------------
  // Same math as the game (fighter_view.gd place_fx_overlay) and engine._fx_for_cel:
  //   frame pin o_f = origin + (dx, dy), scale k = move scale S x frame scale s,
  //   FX pixel p -> body pixel body_origin + (p - o_f) * k   (scales around its own pin).
  // k = 1 draws exactly as before: the FX at its TRUE pixel size (no Studio squash).
  const XF_MIN = 0.1, XF_MAX = 8;
  const clampS = (s) => Math.max(XF_MIN, Math.min(XF_MAX, Number(s) || 1));
  const r4 = (s) => Math.round(s * 10000) / 10000;
  const pct = (s) => `${Math.round(s * 100)}%`;
  const clipScale = () => clampS(P.info && P.info.fx_scale);
  function frameXf(fr) {
    const m = P.info && P.info.frame_xf;
    const v = fr && m ? m[String(fr.id)] : null;
    return Array.isArray(v) && v.length >= 3 ? [Number(v[0]) || 0, Number(v[1]) || 0, clampS(v[2])] : [0, 0, 1];
  }
  function setFrameXf(fr, v) {
    if (!fr || !P.info) return;
    const m = Object.assign({}, P.info.frame_xf || {});
    const dx = Math.round(Number(v[0]) || 0), dy = Math.round(Number(v[1]) || 0), s = r4(clampS(v[2]));
    if (!dx && !dy && Math.abs(s - 1) < 1e-4) delete m[String(fr.id)];
    else m[String(fr.id)] = [dx, dy, s];
    P.info.frame_xf = m;
  }
  function curFxFrame() {
    try { const p = pair(); return p.ff[p.fi] || null; } catch (_) { return null; }
  }
  function place(fr) {
    const o = org(), v = frameXf(fr);
    return { o: [o[0] + v[0], o[1] + v[1]], s: clipScale() * v[2], v };
  }
  P.place = place; // test hook

  function paintFx(ctx, fimg, C, fr) {
    const b = bo(), pl = place(fr);
    ctx.save();
    if (flipOn()) { ctx.translate(C, 0); ctx.scale(-1, 1); }
    if (Math.abs(pl.s - 1) < 1e-6) ctx.drawImage(fimg, b[0] - pl.o[0], b[1] - pl.o[1]);
    else {
      const w = fimg.naturalWidth || fimg.width || 0, h = fimg.naturalHeight || fimg.height || 0;
      ctx.drawImage(fimg, b[0] - pl.o[0] * pl.s, b[1] - pl.o[1] * pl.s, w * pl.s, h * pl.s);
    }
    ctx.restore();
  }

  function fxRect(fimg, C, fr) {
    if (!fimg) return null;
    const b = bo(), pl = place(fr);
    const w = (fimg.naturalWidth || fimg.width || 0) * pl.s, h = (fimg.naturalHeight || fimg.height || 0) * pl.s;
    let x0 = b[0] - pl.o[0] * pl.s;
    const y0 = b[1] - pl.o[1] * pl.s;
    if (flipOn()) x0 = C - (x0 + w);
    return { x0, y0, x1: x0 + w, y1: y0 + h };
  }

  function fxXformBox(fimg, C, fr) {
    const r = fxRect(fimg, C, fr);
    if (!r) return null;
    const pts = [
      { x: r.x0, y: r.y0 },
      { x: r.x1, y: r.y0 },
      { x: r.x1, y: r.y1 },
      { x: r.x0, y: r.y1 },
    ];
    return { pts, rect: r, pin: { x: bo()[0], y: bo()[1] } };
  }

  function fxXformHit(pt, box) {
    if (!box) return null;
    const near = (p, rad) => p && Math.hypot(pt.x - p.x, pt.y - p.y) <= rad;
    const names = ["nw", "ne", "se", "sw"];
    for (let i = 0; i < 4; i++) {
      if (near(box.pts[i], 13)) return names[i];
    }
    const r = box.rect;
    if (pt.x >= r.x0 && pt.x <= r.x1 && pt.y >= r.y0 && pt.y <= r.y1) return "move";
    return null;
  }

  function drawFxXform(ctx, box) {
    if (!box) return;
    ctx.save();
    ctx.strokeStyle = "#edc261";
    ctx.lineWidth = 2.4;
    ctx.beginPath();
    ctx.moveTo(box.pts[0].x, box.pts[0].y);
    box.pts.forEach((p, i) => { if (i) ctx.lineTo(p.x, p.y); });
    ctx.closePath();
    ctx.stroke();
    ctx.fillStyle = "#fff0b8";
    box.pts.forEach((p) => ctx.fillRect(p.x - 5, p.y - 5, 10, 10));
    ctx.restore();
    P.fxBox = box;
  }
  function computeView(C, fimg, fr) {
    if (P.zoom !== "fit") return { z: Number(P.zoom) || 1, cx: C / 2, cy: C / 2 };
    const r = fxRect(fimg, C, fr);
    if (!r) return { z: 1, cx: C / 2, cy: C / 2 };
    const x0 = Math.min(0, r.x0), y0 = Math.min(0, r.y0), x1 = Math.max(C, r.x1), y1 = Math.max(C, r.y1);
    const z = Math.min(1, (C - 12) / (x1 - x0), (C - 12) / (y1 - y0));
    if (z >= 0.999) return { z: 1, cx: C / 2, cy: C / 2 };
    return { z, cx: (x0 + x1) / 2, cy: (y0 + y1) / 2 };
  }
  function zoomXf(ctx, C) {
    const v = P.view || { z: 1, cx: C / 2, cy: C / 2 };
    if (v.z === 1 && v.cx === C / 2 && v.cy === C / 2) return;
    ctx.translate(C / 2, C / 2); ctx.scale(v.z, v.z); ctx.translate(-v.cx, -v.cy);
  }

  function renderFxView() {
    const canvas = $("view");
    const ctx = canvas.getContext("2d");
    const C = workCanvas();
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, C, C);
    ctx.fillStyle = "#0b0e14";
    ctx.fillRect(0, 0, C, C);
    const empty = $("empty-stage");
    if (empty) empty.classList.remove("show");
    const p = pair();
    const b = bo();
    P.view = computeView(C, P.showFx ? fxImg(p.ff[p.fi], true) : null, p.ff[p.fi]);
    ctx.save();
    zoomXf(ctx, C);
    if (P.view.z !== 1) { ctx.strokeStyle = "rgba(237,194,97,0.25)"; ctx.strokeRect(0, 0, C, C); }
    const bimg = P.showBody ? img(p.bf[p.bi], false) : null;
    if (bimg) {
      ctx.save();
      if (flipOn()) { ctx.translate(C, 0); ctx.scale(-1, 1); }
      ctx.drawImage(bimg, 0, 0);
      ctx.restore();
    }
    const fimg = P.showFx ? fxImg(p.ff[p.fi], true) : null;
    if (fimg) {
      ctx.save();
      if (!p.shown) ctx.globalAlpha = 0.35;
      paintFx(ctx, fimg, C, p.ff[p.fi]);
      if (placing()) drawFxXform(ctx, fxXformBox(fimg, C, p.ff[p.fi]));
      ctx.restore();
    }
    ctx.strokeStyle = "rgba(237,194,97,0.55)";
    ctx.setLineDash([6, 6]);
    ctx.beginPath(); ctx.moveTo(-6 * C, b[1]); ctx.lineTo(7 * C, b[1]); ctx.stroke();
    ctx.setLineDash([]);
    const fx = flipOn() ? C - b[0] : b[0];
    ctx.strokeStyle = "rgba(255,90,90,0.95)";
    ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(fx - 9, b[1]); ctx.lineTo(fx + 9, b[1]); ctx.moveTo(fx, b[1] - 9); ctx.lineTo(fx, b[1] + 9); ctx.stroke();
    ctx.lineWidth = 1;
    if (typeof drawHeightGuide === "function") drawHeightGuide(ctx);
    try { paintBodyAreas(ctx, p); } catch (e) { console.error("fx pin areas", e); }
    ctx.restore();
    // fx_pin_fix_20261030: the view only shows the C x C body square. FX art that runs
    // past it is still drawn IN GAME, so say so instead of silently hiding it.
    if (fimg) {
      const z = (P.view && P.view.z) || 1, half = C / (2 * z);
      const vcx = (P.view && P.view.cx) || C / 2, vcy = (P.view && P.view.cy) || C / 2;
      const rr = fxRect(fimg, C, p.ff[p.fi]);
      const over = Math.max(vcx - half - rr.x0, rr.x1 - (vcx + half), vcy - half - rr.y0, rr.y1 - (vcy + half));
      if (over > 8) {
        ctx.save();
        ctx.font = "700 12px Segoe UI, sans-serif";
        ctx.fillStyle = "rgba(255,90,90,0.97)";
        ctx.fillText(`FX runs ${Math.round(over)}px past this view - the game draws it all. Zoom out (HUD) to see it.`, 10, C - 12);
        ctx.restore();
      }
    }
    ctx.save();
    ctx.font = "600 11px Segoe UI, sans-serif";
    ctx.fillStyle = "rgba(237,194,97,0.95)";
    const o = org();
    const t1 = `FX ON BODY  body ${P.info.body_clip} cel ${p.bLive + 1}/${p.nb}  +  ${P.info.fx_clip} ${p.fLive + 1}/${p.nf}`;
    const pl0 = place(p.ff[p.fi]);
    const t2 = `origin [${o[0]}, ${o[1]}]${pl0.v[0] || pl0.v[1] ? ` frame +[${pl0.v[0]}, ${pl0.v[1]}]` : ""}  scale ${pct(pl0.s)}  drag / handles / wheel scale (${fxScopeMode() === "frame" ? "this frame" : "whole effect"})${p.shown ? "" : "  (this FX frame never shows in game at this body length)"}`;
    ctx.fillText(t1, 10, C - 26);
    ctx.fillText(t2, 10, C - 11);
    if (!bimg && P.showBody) { ctx.fillStyle = "rgba(255,140,120,0.9)"; ctx.fillText(P.other ? "Loading body cel..." : `No body cels for ${P.info.body_clip}`, 10, 18); }
    ctx.restore();
    if (state.xform) state.xform.on = false;
    if (typeof placeXformHud === "function") placeXformHud();
    syncHud(p);
  }

  // ---- live areas in FX view (studio_live_areas_20261029) ------------------------------------
  // Blue YOU + red HIT (incl. the FX reach) of the body cel under the FX, same math as app.js
  // gameBoxToRect. Shown whenever Range is on (default on); refreshed by itself after every FX
  // edit / pin save and polled every few seconds - no Range toggle needed to see the new area.
  function bodyBoxRect(b) {
    const o = (P.other && P.other.origin) || bo();
    const sc = Number(P.other && P.other.scale) || 1;
    const C = workCanvas();
    const x1 = o[0] + b[0] / sc, x2 = o[0] + b[2] / sc;
    const yTop = o[1] - b[3] / sc, yBot = o[1] - b[1] / sc;
    const r = { x: x1, y: yTop, w: x2 - x1, h: yBot - yTop };
    return flipOn() ? { x: C - (r.x + r.w), y: r.y, w: r.w, h: r.h } : r;
  }
  function paintBodyAreas(ctx, p) {
    if (!state.boxes || !state.boxes.on || !P.showBody) return;
    const fr = p.bf[p.bi];
    const box = fr && fr.box;
    if (!box) return;
    const act = (fr.phase || "") === "active";
    const rows = [
      [box.core, "rgba(78,196,255,0.14)", "#4ec4ff", "YOU"],
      [box.front, act ? "rgba(232,74,95,0.2)" : "rgba(232,74,95,0.07)", act ? "#e84a5f" : "rgba(232,74,95,0.6)", act ? "HITS HERE (+FX)" : "HIT AREA (+FX)"],
    ];
    ctx.save();
    ctx.font = "700 11px Segoe UI, sans-serif";
    for (const [b, fill, stroke, label] of rows) {
      if (!Array.isArray(b) || b.length < 4) continue;
      const r = bodyBoxRect(b);
      ctx.fillStyle = fill; ctx.strokeStyle = stroke; ctx.lineWidth = 2;
      if (!act && label !== "YOU") ctx.setLineDash([6, 4]);
      ctx.fillRect(r.x, r.y, r.w, r.h); ctx.strokeRect(r.x, r.y, r.w, r.h);
      ctx.setLineDash([]);
      ctx.fillStyle = stroke; ctx.fillText(label, r.x + 4, r.y + 14);
    }
    ctx.restore();
  }
  let otherT = 0;
  function reloadOtherSoon(ms = 250) { clearTimeout(otherT); otherT = setTimeout(reloadOther, ms); }
  async function reloadOther() {
    if (!ready()) return;
    const key = P.key, fid = state.fid, fxView = isFxView();
    const oc = fxView ? P.info.body_clip : P.info.fx_clip;
    try {
      const other = await api(`/api/clip/${fid}/${oc}?kind=${fxView ? "clip" : "fx"}`);
      if (P.key !== key || !other) return;
      P.other = other;
      draw();
    } catch (_) {}
  }
  async function pollBodyAreas() {
    if (document.visibilityState === "hidden" || P.drag || P.dirty || !ready() || !isFxView() || !P.other) return;
    const key = P.key, fid = state.fid, bc = P.info.body_clip;
    try {
      const live = await api(`/api/areas/${fid}/${bc}?kind=clip`);
      if (P.key !== key || !P.other || !live || !Array.isArray(live.frames)) return;
      const rows = P.other.frames || [];
      const byId = new Map(live.frames.map((r) => [String(r.id), r]));
      let art = live.frames.length !== rows.length, changed = false;
      rows.forEach((fr) => {
        const r = byId.get(String(fr.id));
        if (!r) { art = true; return; }
        if (r.url !== fr.url) art = true;
        if (JSON.stringify(r.box || null) !== JSON.stringify(fr.box || null)) { fr.box = r.box; changed = true; }
      });
      if (art) return reloadOther();
      if (changed) draw();
    } catch (_) {}
  }
  setInterval(() => { pollBodyAreas(); }, 2500);

  function paintBodyOverlay() {
    P.bview = null;
    if (!ready() || !isBodyView() || !P.showFx || state.cam?.on) return syncHud();
    const p = pair();
    const fimg = fxImg(p.ff[p.fi], false);
    if (fimg) {
      const canvas = $("view");
      const ctx = canvas.getContext("2d");
      const fr2 = p.ff[p.fi];
      const C2 = workCanvas(), r2 = fxRect(fimg, C2, fr2);
      const over2 = r2 ? Math.max(-r2.x0, r2.x1 - C2, -r2.y0, r2.y1 - C2) : 0;
      ctx.save();
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      // studio_fx_stable_view_20261103: draw FX at true game size on top of the move
      // view without shrinking the whole stage (WYSIWYG vs Godot; large plates may clip).
      paintFx(ctx, fimg, C2, fr2);
      if (placing()) drawFxXform(ctx, fxXformBox(fimg, C2, fr2));
      ctx.font = "600 11px Segoe UI, sans-serif";
      ctx.fillStyle = "rgba(237,194,97,0.9)";
      const scopeNote = fxScopeMode() === "frame" ? "this frame" : "whole effect";
      ctx.fillText(`+ ${P.info.fx_clip} ${p.fLive + 1}/${p.nf}  origin [${org()[0]}, ${org()[1]}]  scale ${pct(place(fr2).s)}  game size  (${scopeNote})${P.placeBody ? "  drag / handles move + scale FX" : ""}`, 10, 18);
      if (over2 > 8) {
        ctx.font = "700 12px Segoe UI, sans-serif";
        ctx.fillStyle = "rgba(255,90,90,0.97)";
        ctx.fillText(`FX extends ${Math.round(over2)}px past this view - still drawn in-game at full size.`, 10, C2 - 32);
      }
      ctx.restore();
    }
    syncHud(p);
  }

  // ---- wrap draw ---------------------------------------------------------------------------
  const baseDraw = window.draw;
  window.draw = function fxPinDraw() {
    try { refresh(); } catch (e) { console.error(e); }
    // FX clip changed (scale / move / rotate / warp / hue / frames): the server already
    // re-fit the body move's hit area - pull it so the FX view shows it right away.
    try {
      if (ready() && isFxView() && state.clip && P.fxRef !== state.clip) {
        const had = !!P.fxRef;
        P.fxRef = state.clip;
        if (had) reloadOtherSoon();
      }
    } catch (_) {}
    let own = false;
    try { own = ownRender(); } catch (_) { own = false; }
    if (own) {
      try { renderFxView(); return; } catch (e) { console.error("fx pin render", e); }
    }
    const r = baseDraw.apply(this, arguments);
    try { paintBodyOverlay(); } catch (e) { console.error("fx pin overlay", e); }
    return r;
  };

  // ---- origin edits ------------------------------------------------------------------------
  // base: the drag record (P.drag) so a drag is measured from where it started.
  // A scaled FX moves 1:1 with the mouse: screen px / k = FX px of pin.
  function moveBy(dxScreen, dyScreen, base) {
    const dx = flipOn() ? -dxScreen : dxScreen;
    const fr = base && base.fr !== undefined ? base.fr : curFxFrame();
    const k = (base && base.s) || place(fr).s || 1;
    if (fxScopeMode() === "frame" && fr) {
      const v0 = (base && base.v) || frameXf(fr);
      setFrameXf(fr, [v0[0] - dx / k, v0[1] - dyScreen / k, v0[2]]);
      P.xdirty = true; P.dirty = true;
      queueFxHitLive();
      return;
    }
    const o0 = (base && base.o) || org();
    P.info.origin = [Math.round(o0[0] - dx / k), Math.round(o0[1] - dyScreen / k)];
    P.odirty = true; P.dirty = true;
    queueFxHitLive();
  }
  // Scale the FX (whole effect, or just the FX frame on screen) by factor f, or to an
  // absolute value when abs is set. Scales around the pin, so the spot it comes from stays.
  function scaleFx(f, abs) {
    if (!P.info) return;
    if (fxScopeMode() === "frame") {
      const fr = curFxFrame();
      if (!fr) return;
      const v = frameXf(fr);
      setFrameXf(fr, [v[0], v[1], abs ? f : v[2] * f]);
    } else {
      P.info.fx_scale = r4(clampS(abs ? f : clipScale() * f));
    }
    P.xdirty = true; P.dirty = true;
    queueFxHitLive();
  }

  function scaleFxFromDrag(pt, d) {
    const fr = d.fr || curFxFrame();
    if (!fr) return;
    const pivot = d.pivot || d.oppCanvas;
    if (!pivot) return;
    const dist = Math.hypot(pt.x - pivot.x, pt.y - pivot.y);
    const ratio = d.od > 4 ? dist / d.od : 1;
    const next = clampS(d.os * ratio);
    if (fxScopeMode() === "frame") {
      const v = frameXf(fr);
      setFrameXf(fr, [v[0], v[1], next]);
    } else {
      P.info.fx_scale = r4(next);
    }
    P.xdirty = true; P.dirty = true;
    queueFxHitLive();
  }

  function queueFxHitLive() {
    if (!ready() || !isBodyView() || !P.info?.body_clip) return;
    clearTimeout(P.hitSyncT);
    P.hitSyncT = setTimeout(() => { syncFxHitLive().catch(() => {}); }, 220);
  }

  async function syncFxHitLive() {
    if (!ready() || !isBodyView() || !P.info?.body_clip) return;
    if (!P.dirty && !P.odirty && !P.xdirty) return;
    const fid = state.fid, key = P.key, bc = P.info.body_clip;
    await save(false, { liveHit: true, quiet: true });
    if (P.key !== key || (typeof clipTargetMatches === "function" && !clipTargetMatches(fid, bc, "clip"))) return;
    try {
      const res = await api("/api/fx-hit-sync", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ fighter: fid, clip: bc, pad: typeof hitExtend === "function" ? hitExtend() : undefined }),
      });
      if (typeof patchOpenClipBoxes === "function") patchOpenClipBoxes(fid, bc, "clip", res);
    } catch (_) {}
  }
  P.scaleFx = scaleFx; // test hook
  function scheduleSave(ms = 350) {
    clearTimeout(P.saveT);
    P.saveT = setTimeout(save, ms);
  }
  // While scaling continuously (wheel / slider) save at a steady beat so the red HIT
  // keeps re-fitting during the gesture instead of only after it ends.
  function scheduleSaveSoon(ms = 260) {
    if (P.saveT && P.saveSoon) return;
    P.saveSoon = true;
    clearTimeout(P.saveT);
    P.saveT = setTimeout(() => { P.saveSoon = false; P.saveT = 0; save(); }, ms);
  }
  async function save(reset = false, opts = {}) {
    if (!P.info?.fx_clip || (!P.dirty && !reset)) return;
    const fid = state.fid, key = P.key;
    const body = { fighter: fid, clip: P.info.fx_clip };
    // fx_scale_move_20261031: a pure scale / per-frame move save leaves the pin alone.
    // Old saves without odirty (nothing new) still send the origin like before.
    const sentO = reset ? false : (P.odirty || !P.xdirty), sentX = !!P.xdirty;
    if (reset) body.reset = true; else if (sentO) body.origin = P.info.origin;
    if (sentX) body.xf = { scale: clipScale(), frames: P.info.frame_xf || {} };
    if (typeof hitExtend === "function") body.pad = hitExtend();
    P.dirty = false; P.odirty = false; P.xdirty = false;
    const seq = ++P.saveSeq;
    try {
      const out = await api("/api/fx-pin", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
      if (P.key === key && out && out.fx_clip && seq === P.saveSeq) {
        const keepDrag = P.drag;
        const mine = { origin: P.info.origin, fx_scale: P.info.fx_scale, frame_xf: P.info.frame_xf };
        P.info = Object.assign({}, P.info, out);
        // Edits made while this save was on the wire win; they go out next.
        if (P.odirty || keepDrag) P.info.origin = mine.origin;
        if (P.xdirty || keepDrag) { P.info.fx_scale = mine.fx_scale; P.info.frame_xf = mine.frame_xf; }
        P.drag = keepDrag;
      }
      if (!opts.quiet) {
        if (sentO || reset) {
          toast(out?.saved_to_game
            ? `${reset ? "Auto anchor" : "FX pin"} ${out.origin[0]}, ${out.origin[1]} saved to game (live).`
            : `FX pin ${out.origin[0]}, ${out.origin[1]} saved. Push the FX to send it to the game.`);
        } else if (sentX && !P.dirty) {
          const xs = out?.xf_saved || {};
          toast(xs.pushed
            ? `FX scale ${pct(clampS(out.fx_scale))} saved to game (live)${xs.frames_live === false ? " - per-frame edits go live on the next Push (cel count changed)" : ""}.`
            : `FX scale ${pct(clampS(out.fx_scale))} saved. Push the FX to send it to the game.`);
        }
      }
      draw();
      // kumba_fx_hit_sync_20261029: the server re-synced the move's red HIT to the
      // FX at its new pin (draft + game, ~10% outside the FX). Pull the fresh boxes
      // into the open move so the hit area moves with the FX live.
      if (!opts.liveHit) {
        try {
          const bc = out?.body_clip || P.info?.body_clip;
          if (bc) {
            const res = await api("/api/fx-hit-sync", {
              method: "POST",
              headers: { "Content-Type": "application/json" },
              body: JSON.stringify({ fighter: fid, clip: bc, pad: typeof hitExtend === "function" ? hitExtend() : undefined }),
            });
            if (state.clipCache && typeof clipCacheKey === "function") delete state.clipCache[clipCacheKey(fid, bc, "clip")];
            if (typeof patchOpenClipBoxes === "function") patchOpenClipBoxes(fid, bc, "clip", res);
            if (P.key === key && isFxView()) reloadOther();
            if (res && res.fx_sig != null && state.clip && state.fid === fid && String(state.clipId) === String(bc)) {
              state.clip.fx_sig = res.fx_sig;
              if (typeof markAutofitSeen === "function") markAutofitSeen(fid, bc, "clip", state.clip.frames || []);
            }
          }
        } catch (e2) { console.warn("fx pin hit sync failed", e2); }
      }
    } catch (e) {
      toast(`FX pin not saved: ${e.message || e}`);
    }
  }

  function viewPoint(e) {
    const v = $("view");
    const pt = canvasPoint(e, v);
    return pt;
  }
  // mudjaw_fx_apply_20261030: on the MOVE view (e.g. gator_crawl) the FX is drawn on the body,
  // but a drag used to go to the body / hit-box tools unless "Place FX" was ticked, so moving
  // the FX next to the body changed nothing in the game. Now grabbing visible FX pixels (not a
  // hit-box handle, not the fighter's own pixels) moves the FX pin - same save as FX on body.
  const alphaCache = new WeakMap();
  function alphaAt(im, x, y) {
    if (!im) return 0;
    const w = im.naturalWidth || im.width || 0, h = im.naturalHeight || im.height || 0;
    x = Math.floor(x); y = Math.floor(y);
    if (x < 0 || y < 0 || x >= w || y >= h) return 0;
    let data = alphaCache.get(im);
    if (!data) {
      try {
        const c = document.createElement("canvas");
        c.width = w; c.height = h;
        const cx = c.getContext("2d", { willReadFrequently: true });
        cx.drawImage(im, 0, 0);
        data = cx.getImageData(0, 0, w, h).data;
        alphaCache.set(im, data);
      } catch (_) { return 0; }
    }
    return data[(y * w + x) * 4 + 3] || 0;
  }
  function grabsBodyFx(pt) {
    if (!ready() || !isBodyView() || P.placeBody || !P.showFx || state.cam?.on) return false;
    try { if (typeof hitBoxAt === "function" && hitBoxAt(pt)) return false; } catch (_) {}
    const p = pair();
    const fimg = fxImg(p.ff[p.fi], false);
    if (!fimg) return false;
    const C = workCanvas(), b = bo(), pl = place(p.ff[p.fi]);
    const x = flipOn() ? C - pt.x : pt.x;
    if (alphaAt(fimg, (x - (b[0] - pl.o[0] * pl.s)) / pl.s, (pt.y - (b[1] - pl.o[1] * pl.s)) / pl.s) <= 24) return false;
    const bimg = typeof currentCelImage === "function" ? currentCelImage() : null;
    if (bimg && alphaAt(bimg, x, pt.y) > 24) return false;
    return true;
  }
  P.grabsBodyFx = grabsBodyFx; // test hook
  window.addEventListener("pointerdown", (e) => {
    const v = $("view");
    if (!v || e.target !== v || e.button !== 0) return;
    const pt = viewPoint(e);
    if (!placing() && !grabsBodyFx(pt)) return;
    // Leave the ruler strip to the height-mark tools when nothing is zoomed.
    if (ownRender() && (P.view?.z || 1) === 1 && pt.x < 26) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    const fr0 = curFxFrame();
    let fimg0 = null;
    try {
      const p0 = pair();
      fimg0 = fxImg(p0.ff[p0.fi], isFxView());
    } catch (_) { fimg0 = null; }
    const xbox = placing() && fimg0 ? fxXformBox(fimg0, workCanvas(), fr0) : null;
    const xhit = fxXformHit(pt, xbox);
    const oppName = { nw: "se", ne: "sw", se: "nw", sw: "ne" };
    if (xhit && xhit !== "move" && xbox) {
      const opp = xbox.pts[["nw", "ne", "se", "sw"].indexOf(xhit)];
      const oppName2 = oppName[xhit];
      const oppIdx = ["nw", "ne", "se", "sw"].indexOf(oppName2);
      P.drag = {
        mode: "scale",
        hit: xhit,
        x: pt.x,
        y: pt.y,
        fr: fr0,
        os: place(fr0).s,
        od: Math.hypot(pt.x - opp.x, pt.y - opp.y),
        pivot: { x: opp.x, y: opp.y },
        oppCanvas: { x: opp.x, y: opp.y },
        id: e.pointerId,
      };
    } else {
      P.drag = { mode: "move", x: pt.x, y: pt.y, o: org().slice(), fr: fr0, v: frameXf(fr0), s: place(fr0).s, id: e.pointerId };
    }
    try { v.setPointerCapture(e.pointerId); } catch (_) {}
  }, true);
  window.addEventListener("pointermove", (e) => {
    if (!P.drag) return;
    e.stopImmediatePropagation();
    const pt = viewPoint(e);
    const z = ownRender() ? (P.view?.z || 1) : 1;
    if (P.drag.mode === "scale") {
      scaleFxFromDrag(pt, P.drag);
      scheduleSaveSoon(180);
    } else {
      moveBy((pt.x - P.drag.x) / z, (pt.y - P.drag.y) / z, P.drag);
      scheduleSaveSoon(220);
    }
    draw();
  }, true);
  const endDrag = (e) => {
    if (!P.drag) return;
    e.stopImmediatePropagation();
    P.drag = null;
    scheduleSave(120);
  };
  window.addEventListener("pointerup", endDrag, true);
  window.addEventListener("pointercancel", endDrag, true);
  window.addEventListener("keydown", (e) => {
    if (!placing() || e.ctrlKey || e.metaKey || e.altKey) return;
    const t = e.target;
    if (t && (t.tagName === "INPUT" || t.tagName === "TEXTAREA" || t.tagName === "SELECT" || t.isContentEditable)) return;
    if (e.key === "+" || e.key === "=" || e.key === "-" || e.key === "_") {
      e.preventDefault();
      e.stopImmediatePropagation();
      const up = e.key === "+" || e.key === "=";
      scaleFx(up ? 1.05 : 1 / 1.05);
      draw();
      scheduleSaveSoon();
      return;
    }
    const k = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
    if (!k) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    const n = e.shiftKey ? 10 : 1;
    moveBy(k[0] * n, k[1] * n);
    draw();
    scheduleSave();
  }, true);

  // fx_scale_move_20261031: mouse wheel over the stage scales the FX while placing it
  // (FX on body view, or the move view with Place FX ticked). Studio's own wheel tools
  // (camera, transform) keep the wheel when they are on.
  window.addEventListener("wheel", (e) => {
    const v = $("view");
    if (!v || e.target !== v || !placing() || state.xform?.on || state.cam?.on) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    scaleFx(e.deltaY < 0 ? 1.05 : 1 / 1.05);
    draw();
    scheduleSaveSoon();
  }, { capture: true, passive: false });

  // ---- HUD ---------------------------------------------------------------------------------
  const css = `
  .fxpin-hud{position:absolute;top:8px;right:8px;z-index:6;display:flex;flex-direction:column;gap:6px;
    max-width:250px;padding:8px 10px;border-radius:10px;background:rgba(12,16,24,.92);
    border:1px solid rgba(237,194,97,.35);color:#e9e2cf;font:12px "Segoe UI",system-ui,sans-serif}
  .fxpin-hud[hidden]{display:none}
  .fxpin-hud b{color:#edc261;font-size:12px}
  .fxpin-hud .row{display:flex;flex-wrap:wrap;gap:6px;align-items:center}
  .fxpin-hud label{display:flex;gap:4px;align-items:center;cursor:pointer}
  .fxpin-hud button{padding:2px 8px;border-radius:6px;border:1px solid rgba(237,194,97,.35);background:#161c28;color:#e9e2cf;cursor:pointer}
  .fxpin-hud button:hover{border-color:#edc261}
  .fxpin-hud .nudge button{width:26px;padding:2px 0}
  .fxpin-hud input[type=range]{width:120px}
  .fxpin-hud select{background:#161c28;color:#e9e2cf;border:1px solid rgba(237,194,97,.35);border-radius:6px}
  .fxpin-hud .note{color:#a9b3c4;font-size:11px;line-height:1.3}`;
  const st = document.createElement("style");
  st.textContent = css;
  document.head.appendChild(st);
  const hud = document.createElement("div");
  hud.className = "fxpin-hud";
  hud.id = "fxpin-hud";
  hud.hidden = true;
  hud.addEventListener("pointerdown", (e) => e.stopPropagation());
  (document.getElementById("stage") || document.body).appendChild(hud);
  let hudSig = "";

  function syncHud(p) {
    const on = ready() && !state.cam?.on && (isFxView() || isBodyView());
    if (!on) { hud.hidden = true; hudSig = ""; return; }
    hud.hidden = false;
    const fxv = isFxView();
    const sig = [P.key, fxv, P.onBody, P.showFx, P.showBody, P.placeBody, P.zoom, p ? p.nb : 0, P.scope].join("|");
    if (sig !== hudSig) {
      hudSig = sig;
      const info = P.info;
      const tierNote = info.shows_in_game === false ? `<div class="note">Note: ${info.body_clip} is tier "${info.tier}", the game only shows ${info.plate ? "_plate on supers" : "_sig on regular / style"} moves.</div>` : "";
      hud.innerHTML = fxv ? `
        <b>FX on body</b>
        <div class="row"><label><input type="checkbox" data-k="onBody" ${P.onBody ? "checked" : ""}/> On body</label>
          <label><input type="checkbox" data-k="showFx" ${P.showFx ? "checked" : ""}/> FX</label>
          <label><input type="checkbox" data-k="showBody" ${P.showBody ? "checked" : ""}/> Body</label></div>
        ${P.onBody ? `
        <div class="row">Body cel <input type="range" data-k="bodycel" min="0" max="${Math.max(0, (p?.nb || 1) - 1)}" step="1" value="${p?.bLive || 0}"/> <span data-v="bodycel"></span></div>
        <div class="row nudge"><button data-n="-1,0" title="Left (Shift = 10)">&#8592;</button><button data-n="0,-1" title="Up">&#8593;</button><button data-n="0,1" title="Down">&#8595;</button><button data-n="1,0" title="Right">&#8594;</button>
          <select data-k="zoom" title="Fit = whole FX as the game draws it"><option value="fit">Fit</option><option value="1">100%</option><option value="0.75">75%</option><option value="0.5">50%</option><option value="0.35">35%</option><option value="0.25">25%</option></select></div>
        <div class="row"><span data-v="origin"></span></div>
        <div class="row" title="Where drag / arrows / scale go"><span>Apply to</span>
          <label><input type="radio" name="fxpin-scope" data-k="scope" value="effect" ${P.scope !== "frame" ? "checked" : ""}/> Whole effect</label>
          <label><input type="radio" name="fxpin-scope" data-k="scope" value="frame" ${P.scope === "frame" ? "checked" : ""}/> This frame</label></div>
        <div class="row nudge"><button data-s="${1 / 1.1}" title="Smaller (Shift = fine)">&minus;</button>
          <input type="range" data-k="scale" min="10" max="400" step="1" value="100" title="FX scale %"/>
          <button data-s="1.1" title="Bigger (Shift = fine)">+</button></div>
        <div class="row"><span data-v="scale"></span></div>
        <div class="row"><button data-a="scale1" title="Back to 100% (whole move, or this frame's own scale)">100%</button>
          <button data-a="framereset" title="Drop this frame's own move + scale">Reset frame</button>
          <button data-a="clearframes" title="Drop every per-frame move + scale of this FX">Clear frames</button></div>
        <div class="row"><button data-a="auto" title="Drop the hand pin and re-solve the smart anchor">Auto</button><button data-a="move" title="Open the move itself with this FX on top">Open move</button></div>
        <div class="note">Drag the FX (or arrows) to where it comes out, e.g. the mouth. Wheel or + / - scales it. Saves to the game right away; Push keeps it.</div>` : `<div class="note">Off: plain FX editing (pictures only, not game position).</div>`}
        ${tierNote}` : `
        <b>Move FX: ${info.fx_clip}</b>
        <div class="row"><label><input type="checkbox" data-k="showFx" ${P.showFx ? "checked" : ""}/> Show FX</label>
          <label><input type="checkbox" data-k="placeBody" ${P.placeBody ? "checked" : ""}/> Place FX</label></div>
        ${P.placeBody && P.showFx ? `<div class="row nudge"><button data-n="-1,0">&#8592;</button><button data-n="0,-1">&#8593;</button><button data-n="0,1">&#8595;</button><button data-n="1,0">&#8594;</button></div>
        <div class="note">Uses <b>Apply to</b> on the move panel (This cel / This move). Corner handles scale like the move transform.</div>` : `<div class="note">Grab the FX itself to move it (saves to the game). Tick Place FX to drag it from anywhere.</div>`}
        <div class="row"><span data-v="origin"></span></div>
        ${P.showFx ? `
        ${!P.placeBody ? `<div class="row" title="Where drag / arrows / scale go"><span>Apply to</span>
          <label><input type="radio" name="fxpin-scope" data-k="scope" value="effect" ${P.scope !== "frame" ? "checked" : ""}/> Whole effect</label>
          <label><input type="radio" name="fxpin-scope" data-k="scope" value="frame" ${P.scope === "frame" ? "checked" : ""}/> This frame</label></div>` : ""}
        <div class="row nudge"><button data-s="${1 / 1.1}" title="Smaller (Shift = fine)">&minus;</button>
          <input type="range" data-k="scale" min="10" max="400" step="1" value="100" title="FX scale %"/>
          <button data-s="1.1" title="Bigger (Shift = fine)">+</button></div>
        <div class="row"><span data-v="scale"></span></div>
        <div class="row"><button data-a="scale1" title="Back to 100% (whole effect, or this frame's own scale)">100%</button>
          <button data-a="framereset" title="Drop this frame's own move + scale">Reset frame</button>
          <button data-a="clearframes" title="Drop every per-frame move + scale of this FX">Clear frames</button></div>` : ""}
        <div class="row"><button data-a="auto">Auto</button><button data-a="fx" title="Open the FX clip drawn on this move's body">Open FX on body</button></div>
        ${tierNote}`;
      const z = hud.querySelector('[data-k="zoom"]');
      if (z) z.value = String(P.zoom);
    }
    const ov = hud.querySelector('[data-v="origin"]');
    if (ov) ov.textContent = `origin [${P.info.origin[0]}, ${P.info.origin[1]}]${P.info.locked ? " · pinned" : P.info.auto ? ` · auto ${P.info.anchor || ""}` : ""}`;
    const sv = hud.querySelector('[data-v="scale"]');
    if (sv) {
      const fr = p ? p.ff[p.fi] : curFxFrame();
      const v = frameXf(fr), tot = clipScale() * v[2];
      const fi = p ? `${p.fLive + 1}/${p.nf}` : "";
      const mode = fxScopeMode();
      sv.textContent = mode === "frame"
        ? `FX frame ${fi}: ${pct(v[2])}${v[0] || v[1] ? ` +[${v[0]}, ${v[1]}]` : ""} (on screen ${pct(tot)})`
        : `Whole effect: ${pct(clipScale())}${Math.abs(tot - clipScale()) > 1e-4 || v[0] || v[1] ? ` (frame ${fi} on screen: ${pct(tot)})` : ""}`;
      const sr = hud.querySelector('[data-k="scale"]');
      if (sr && document.activeElement !== sr) sr.value = String(Math.round((mode === "frame" ? v[2] : clipScale()) * 100));
    }
    const bc = hud.querySelector('[data-k="bodycel"]');
    if (bc && p) {
      if (document.activeElement !== bc) bc.value = String(p.bLive);
      const bv = hud.querySelector('[data-v="bodycel"]');
      if (bv) bv.textContent = `${p.bLive + 1}/${p.nb}`;
    }
  }

  hud.addEventListener("change", (e) => {
    const k = e.target?.dataset?.k;
    if (!k) return;
    if (k === "scale") return; // handled live on input
    if (k === "scope") {
      P.scope = e.target.value === "frame" ? "frame" : "effect";
      persist();
      hudSig = "";
      draw();
      return;
    }
    if (k === "zoom") { P.zoom = e.target.value === "fit" ? "fit" : (Number(e.target.value) || 1); }
    else if (k !== "bodycel") P[k] = !!e.target.checked;
    persist();
    hudSig = "";
    draw();
  });
  hud.addEventListener("input", (e) => {
    if (e.target?.dataset?.k === "scale") {
      scaleFx(clampS((Number(e.target.value) || 100) / 100), true);
      draw();
      scheduleSaveSoon();
      return;
    }
    if (e.target?.dataset?.k !== "bodycel" || !isFxView()) return;
    const bLive = Number(e.target.value) || 0;
    P.bodyLive = bLive;
    const p = pair();
    const fLive = Math.min(p.nf - 1, Math.floor(bLive * p.nf / p.nb));
    const idx = p.fl[fLive];
    if (idx != null && idx !== state.cel) {
      state.cel = idx;
      const sc = $("scrub");
      if (sc) sc.value = String(idx);
      try { updateReadout(); syncCelChrome(); } catch (_) {}
    }
    P.bodyLive = bLive;
    draw();
  });
  hud.addEventListener("click", (e) => {
    const btn = e.target.closest("button");
    if (!btn || !P.info) return;
    if (btn.dataset.n) {
      const [dx, dy] = btn.dataset.n.split(",").map(Number);
      const n = e.shiftKey ? 10 : 1;
      moveBy(dx * n, dy * n);
      draw();
      scheduleSave();
    } else if (btn.dataset.s) {
      const f = Number(btn.dataset.s) || 1;
      scaleFx(e.shiftKey ? (f > 1 ? 1.02 : 1 / 1.02) : f);
      draw();
      scheduleSaveSoon();
    } else if (btn.dataset.a === "scale1") {
      scaleFx(1, true);
      draw();
      scheduleSave(120);
    } else if (btn.dataset.a === "framereset") {
      const fr = curFxFrame();
      if (fr) { setFrameXf(fr, [0, 0, 1]); P.xdirty = true; P.dirty = true; draw(); scheduleSave(120); }
    } else if (btn.dataset.a === "clearframes") {
      if (P.info.frame_xf && Object.keys(P.info.frame_xf).length) {
        P.info.frame_xf = {}; P.xdirty = true; P.dirty = true; draw(); scheduleSave(120);
      }
    } else if (btn.dataset.a === "auto") {
      save(true);
    } else if (btn.dataset.a === "move") {
      selectClip(P.info.body_clip, "clip");
    } else if (btn.dataset.a === "fx") {
      P.onBody = true; persist();
      selectClip(P.info.fx_clip, "fx");
    }
  });
})();
