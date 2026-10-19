const $ = (id) => document.getElementById(id);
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
  playing: true,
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
  selected: new Set(),
  selectAnchor: 0,
  paintSelect: false,
  replace: false,
  palettes: null,
  protectSkin: true,
  celScale: 1,
  celRotate: 0,
  celMove: { x: 0, y: 0 },
  xform: { on: false, drag: null },
  cache: new Map(),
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
  },
  filter: "",
  cam: { on: false, x: 171, y: 90, s: 170, drag: null, url: "" },
  session: { name: "Studio session", canvas: 512, fighter: "", clip: "", kind: "clip", loop: true, speed: 1, alt: 0 },
  views: {},
  savedPalettes: null,
  history: { past: [], future: [], locked: false },
};

function updateHistoryButtons() {
  if ($("btn-undo")) $("btn-undo").disabled = !state.history.past.length;
  if ($("btn-redo")) $("btn-redo").disabled = !state.history.future.length;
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

function snapshotXform() {
  return {
    scale: Number(state.celScale || 1),
    rotate: Number(state.celRotate || 0),
    move: { x: Number(state.celMove?.x || 0), y: Number(state.celMove?.y || 0) },
  };
}

function applyXformSnap(s) {
  state.celScale = Number(s.scale || 1);
  state.celRotate = Number(s.rotate || 0);
  state.celMove = { x: Number(s.move?.x || 0), y: Number(s.move?.y || 0) };
  syncXformSliders();
  draw();
}

function sameXform(a, b) {
  return Math.abs(a.scale - b.scale) < 0.001 && Math.abs(a.rotate - b.rotate) < 0.05
    && Math.abs(a.move.x - b.move.x) < 0.5 && Math.abs(a.move.y - b.move.y) < 0.5;
}

function workCanvas() {
  return 512;
}

function viewCanvas() {
  return 512;
}

function applyCanvasFrame() {
  const canvas = $("view");
  const stage = $("stage");
  if (canvas.width !== 512 || canvas.height !== 512) {
    canvas.width = 512;
    canvas.height = 512;
  }
  const pad = 8;
  const floor = isPhone() ? 120 : 180;
  const side = Math.max(floor, Math.floor(Math.min(stage.clientWidth, stage.clientHeight) - pad));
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
    speed: Number(state.speed || 1),
    alt: Number(state.alt || 0),
    views: state.views || {},
  };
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
  const next = Object.assign({}, opts || {});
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
  return res.json();
}

function isPhone() {
  return window.matchMedia("(max-width: 900px)").matches;
}

function setPhoneTab(tab) {
  const id = tab || "stage";
  document.body.dataset.tab = id;
  document.querySelectorAll("#phone-tabs [data-tab]").forEach((btn) => {
    btn.classList.toggle("on", btn.dataset.tab === id);
  });
  closeMore();
  requestAnimationFrame(() => {
    applyCanvasFrame();
    const frames = document.querySelector(".frames");
    if (id === "timeline" && frames) frames.scrollLeft = 0;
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

function toast(msg, ok) {
  const el = $("warn");
  el.textContent = msg || "";
  el.style.color = ok ? "var(--ok)" : "var(--warn)";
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

function processImage(img) {
  const C = workCanvas();
  const c = document.createElement("canvas");
  c.width = C;
  c.height = C;
  const ctx = c.getContext("2d", { willReadFrequently: true });
  fitIntoCanvas(ctx, img, C);
  return c;
}

function cacheKey(url) {
  return String(url || "");
}

function bumpAssetRev() {
  state.assetRev = Date.now();
  state.cache.clear();
}

function frameSrc(fr, rev = state.assetRev) {
  const url = String(fr?.url || "");
  if (!url) return "";
  return withToken(`${url}${url.includes("?") ? "&" : "?"}r=${rev}`);
}

function loadIntoCache(cache, fr, rev, onReady) {
  const url = frameSrc(fr, rev);
  const key = cacheKey(url);
  if (cache.has(key)) return Promise.resolve(cache.get(key));
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => {
      if (rev !== state.assetRev && cache === state.cache) {
        resolve(null);
        return;
      }
      const processed = processImage(img);
      cache.set(key, processed);
      if (onReady) onReady();
      resolve(processed);
    };
    img.onerror = reject;
    img.src = url;
  });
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
    placeXformHud();
    return;
  }
  const fr = frames[Math.min(state.cel, frames.length - 1)];
  const img = cachedFrame(state.cache, fr);
  if (!img) {
    loadFrame(fr);
    return;
  }
  if (state.onion && frames.length > 1) {
    const prev = frames[(state.cel - 1 + frames.length) % frames.length];
    const pimg = cachedFrame(state.cache, prev);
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
  if (!state.cam.on) drawCenterMark(ctx);
  if (state.cam.on) drawViewfinder(ctx);
  else if (state.xform.on) drawXform(ctx, img);
  drawTilePreview();
  placeXformHud();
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

function paintGhost(ctx) {
  const g = state.ghost;
  if (!g.fid || state.cam.on) return;
  const frames = g.clip?.frames || [];
  if (!frames.length) return;
  const fr = frames[Math.min(state.cel, frames.length - 1)];
  const img = cachedFrame(g.cache, fr);
  if (!img) {
    loadGhostFrame(fr);
    return;
  }
  ctx.save();
  ctx.globalAlpha = Number(g.opacity || 0.42);
  if (state.flip) {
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
  ctx.fillText(`Ghost · ${name} · ${clip}`, 10, workCanvas() - 12);
  ctx.restore();
}

function paintCel(ctx, img, flip) {
  const origin = state.clip?.origin || [256, 430];
  const s = Number(state.celScale || 1);
  const rot = Number(state.celRotate || 0) * Math.PI / 180;
  const mx = Number(state.celMove?.x || 0);
  const my = Number(state.celMove?.y || 0);
  ctx.save();
  if (flip) { ctx.translate(workCanvas(), 0); ctx.scale(-1, 1); }
  ctx.translate(origin[0] + mx, origin[1] + my);
  if (Math.abs(rot) > 0.0001) ctx.rotate(rot);
  if (Math.abs(s - 1) > 0.001) ctx.scale(s, s);
  ctx.translate(-origin[0], -origin[1]);
  ctx.drawImage(gradeFrame(img), 0, 0);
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

function xformPoint(x, y) {
  const origin = state.clip?.origin || [256, 430];
  const s = Number(state.celScale || 1);
  const a = Number(state.celRotate || 0) * Math.PI / 180;
  const mx = Number(state.celMove?.x || 0);
  const my = Number(state.celMove?.y || 0);
  let px = (x - origin[0]) * s;
  let py = (y - origin[1]) * s;
  const c = Math.cos(a), sn = Math.sin(a);
  const rx = px * c - py * sn;
  const ry = px * sn + py * c;
  let ox = rx + origin[0] + mx;
  let oy = ry + origin[1] + my;
  if (state.flip) ox = workCanvas() - ox;
  return { x: ox, y: oy };
}

function xformBox(img) {
  const b = alphaBBox(img);
  const pts = [
    xformPoint(b.x, b.y),
    xformPoint(b.x + b.w, b.y),
    xformPoint(b.x + b.w, b.y + b.h),
    xformPoint(b.x, b.y + b.h),
  ];
  const midTop = xformPoint(b.x + b.w / 2, b.y);
  const midBot = xformPoint(b.x + b.w / 2, b.y + b.h);
  const vx = midTop.x - midBot.x, vy = midTop.y - midBot.y;
  const len = Math.hypot(vx, vy) || 1;
  const rot = { x: midTop.x + (vx / len) * 28, y: midTop.y + (vy / len) * 28 };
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
  ctx.save();
  ctx.strokeStyle = "#4ec4ff";
  ctx.lineWidth = 1.5;
  ctx.beginPath();
  ctx.moveTo(box.pts[0].x, box.pts[0].y);
  box.pts.forEach((p, i) => { if (i) ctx.lineTo(p.x, p.y); });
  ctx.closePath();
  ctx.stroke();
  ctx.beginPath();
  ctx.moveTo(box.midTop.x, box.midTop.y);
  ctx.lineTo(box.rot.x, box.rot.y);
  ctx.stroke();
  ctx.fillStyle = "#fff0b8";
  box.pts.forEach((p) => ctx.fillRect(p.x - 5, p.y - 5, 10, 10));
  ctx.beginPath();
  ctx.arc(box.rot.x, box.rot.y, 7, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = "#edc261";
  ctx.stroke();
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
  const sx = r.left - stage.left + (Math.min(...xs) / C) * r.width;
  const sy = r.top - stage.top + (Math.min(...ys) / C) * r.height;
  hud.style.left = `${Math.max(8, sx)}px`;
  hud.style.top = `${Math.max(8, sy - 34)}px`;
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
  const near = (a, rad) => Math.hypot(pt.x - a.x, pt.y - a.y) <= rad;
  if (near(box.rot, 12)) return "rotate";
  if (box.pts.some((p) => near(p, 12))) return "scale";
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

function resetXformPreview() {
  const before = snapshotXform();
  const after = { scale: 1, rotate: 0, move: { x: 0, y: 0 } };
  if (sameXform(before, after)) return;
  applyXformSnap(after);
  pushHistory("Reset transform", () => applyXformSnap(before), () => applyXformSnap(after));
}

function syncXformSliders() {
  if ($("cel-scale")) $("cel-scale").value = String(Math.round((state.celScale || 1) * 100));
  if ($("cel-scale-v")) $("cel-scale-v").textContent = `${Number(state.celScale || 1).toFixed(2)}×`;
  if ($("cel-rotate")) $("cel-rotate").value = String(Math.round(state.celRotate || 0));
  if ($("cel-rotate-v")) $("cel-rotate-v").textContent = `${Math.round(state.celRotate || 0)}°`;
  if ($("cel-move-x")) $("cel-move-x").value = String(Math.round(state.celMove?.x || 0));
  if ($("cel-move-y")) $("cel-move-y").value = String(Math.round(state.celMove?.y || 0));
  if ($("cel-move-v")) $("cel-move-v").textContent = `${Math.round(state.celMove?.x || 0)}, ${Math.round(state.celMove?.y || 0)}`;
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

function drawTilePreview() {
  const tile = $("tile-preview");
  if (!tile || $("cam-hud").hidden) return;
  const tctx = tile.getContext("2d");
  tctx.clearRect(0, 0, 118, 118);
  tctx.fillStyle = "#0b0f16";
  tctx.fillRect(0, 0, 118, 118);
  const frames = state.clip?.frames || [];
  if (!frames.length) return;
  const fr = frames[Math.min(state.cel, frames.length - 1)];
  const img = cachedFrame(state.cache, fr);
  if (!img) return;
  tctx.drawImage(img, state.cam.x, state.cam.y, state.cam.s, state.cam.s, 0, 0, 118, 118);
}

function tick(ts) {
  if (!state.last) state.last = ts;
  const dt = (ts - state.last) / 1000;
  state.last = ts;
  const frames = state.clip?.frames || [];
  const prev = state.cel;
  if (state.playing && frames.length) {
    const clipSpeed = Number(state.clip.speed || 1);
    state.acc += dt * 60 * state.speed * clipSpeed;
    let guard = 0;
    while (guard++ < 12) {
      const need = Math.max(1, frames[state.cel]?.ticks || 3);
      if (state.acc < need) break;
      state.acc -= need;
      if (state.cel >= frames.length - 1) {
        if (state.loop) {
          state.cel = 0;
        } else {
          state.acc = 0;
          state.playing = false;
          updatePlayBtn();
          break;
        }
      } else {
        state.cel += 1;
      }
    }
    $("scrub").value = String(state.cel);
    updateReadout();
    if (state.cel !== prev) syncPlayhead();
  }
  draw();
  requestAnimationFrame(tick);
}

function updatePlayBtn() {
  $("btn-play").textContent = state.playing ? "❚❚" : "▶";
}

function holdSec(ticks) {
  return (Math.max(1, Number(ticks) || 1) / 60).toFixed(2);
}

function updateReadout() {
  const frames = state.clip?.frames || [];
  const fr = frames[state.cel];
  const t = frames.slice(0, state.cel).reduce((a, f) => a + f.ticks, 0);
  const total = frames.reduce((a, f) => a + (f.ticks || 0), 0);
  if (state.clip) state.clip.total = total;
  $("readout").textContent = frames.length
    ? `cel ${state.cel + 1}/${frames.length}  hold ${holdSec(fr?.ticks)}s  t ${t}/${total}`
    : "0 / 0";
}

function renderRoster() {
  const q = state.filter.toLowerCase();
  const rows = (state.catalog?.fighters || []).filter((f) =>
    !q || f.name.toLowerCase().includes(q) || f.id.includes(q)
  );
  renderGhostPickers();
  $("roster").innerHTML = `<div class="section-h"><span>Roster</span><span>${rows.length}</span></div>` + rows.map((f) => {
    const pct = f.progress?.pct || 0;
    const img = f.portrait ? `<img src="${esc(withToken(f.portrait))}" alt="">` : `<div class="ph">?</div>`;
    return `<div class="card ${f.id === state.fid ? "on" : ""}" data-fid="${esc(f.id)}">
      ${img}
      <div><b>${esc(f.name)}</b><small>${esc(f.archetype || "")}</small></div>
      <div class="ring" style="--p:${pct}"><span>${pct}</span></div>
    </div>`;
  }).join("");
}

function renderMoves() {
  if (!state.fighter) { $("moves").innerHTML = ""; return; }
  const q = state.filter.toLowerCase();
  let html = `<div class="section-h"><span>${esc(state.fighter.name)}</span><span>${state.fighter.progress.filled}/${state.fighter.progress.total}</span></div>`;
  for (const g of state.fighter.groups) {
    if (!g.slots.length) continue;
    const slots = g.slots.filter((s) => !q || s.id.includes(q) || s.label.toLowerCase().includes(q) || (s.input || "").toLowerCase().includes(q));
    if (!slots.length && q) continue;
    html += `<div class="ghead">${esc(g.label)}</div>`;
    for (const s of slots) {
      const pct = s.budget ? Math.min(100, Math.round(100 * s.cels / s.budget)) : (s.filled ? 100 : 0);
      const short = s.budget && s.cels > 0 && Math.abs(s.cels - s.budget) > 1;
      html += `<div class="slot ${s.id === state.clipId ? "on" : ""}" data-clip="${esc(s.id)}" data-kind="${esc(s.kind || "clip")}">
        <div>
          <div class="nm">${esc(s.label)}${s.input ? `<em>${esc(s.input)}</em>` : ""}${s.command ? `<em>${esc(s.command)}</em>` : ""}</div>
          <div class="meta">${s.cels}/${s.budget} cels${s.draft ? " · draft" : ""}</div>
        </div>
        <div style="display:flex;gap:8px;align-items:center">
          <div class="bar ${short ? "short" : ""}"><i style="width:${pct}%"></i></div>
          <div class="dot ${s.draft ? "draft" : (s.filled ? "ok" : "")}"></div>
        </div>
      </div>`;
    }
  }
  $("moves").innerHTML = html;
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
    `<i class="${esc(f.phase || "recovery")}" style="width:${(100 * f.ticks / total).toFixed(2)}%"></i>`
  ).join("");
}

function renderTimeline() {
  const frames = state.clip?.frames || [];
  const nsel = state.selected.size;
  $("timeline").innerHTML = `
    <div class="tl-head">
      <span>Timeline · tap a cel · drag to reorder</span>
      <span>
        <label class="chk"><input type="checkbox" id="replace-mode" ${state.replace ? "checked" : ""}/> Replace clip</label>
        <button class="ghost" id="btn-pick" style="margin-left:8px">Add files</button>
        <button class="ghost danger" id="btn-del-sel">${nsel ? `Delete selected (${nsel})` : "Delete selected"}</button>
      </span>
    </div>
    <div class="frames" id="frames">
      ${frames.map((f, i) => `
        <div class="cel ${i === state.cel ? "on" : ""} ${state.selected.has(f.id) ? "sel" : ""}" data-id="${esc(f.id)}" data-i="${i}">
          <img src="${esc(frameSrc(f))}" alt="" draggable="false">
          <div class="idx">${String(i).padStart(2, "0")}</div>
          ${f.phase ? `<div class="phs ${esc(f.phase)}">${esc(f.phase)}</div>` : ""}
          <div class="hold">
            <span>Hold</span>
            <button type="button" class="hold-btn" data-hold-d="-1" data-hold-id="${esc(f.id)}">−</button>
            <input type="number" min="1" max="600" value="${f.ticks}" data-tick="${esc(f.id)}" title="How long this cel stays on, in 60 Hz ticks"/>
            <button type="button" class="hold-btn" data-hold-d="1" data-hold-id="${esc(f.id)}">+</button>
            <b class="hold-sec" data-hold-sec="${esc(f.id)}">${holdSec(f.ticks)}s</b>
          </div>
        </div>`).join("")}
      <div class="add-cel" id="add-cel">Tap to<br>add cels</div>
    </div>`;
  $("replace-mode").onchange = (e) => { state.replace = e.target.checked; };
  $("btn-pick").onclick = () => $("file-pick").click();
  $("btn-del-sel").onclick = deleteSelected;
  $("add-cel").onclick = () => $("file-pick").click();
  bindTimelineDrag();
}

function syncCelChrome() {
  document.querySelectorAll("#frames .cel").forEach((el) => {
    const i = Number(el.dataset.i);
    el.classList.toggle("on", i === state.cel);
    el.classList.toggle("sel", state.selected.has(el.dataset.id));
  });
  const n = state.selected.size;
  const btn = $("btn-del-sel");
  if (btn) btn.textContent = n ? `Delete selected (${n})` : "Delete selected";
}

function syncPlayhead() {
  syncCelChrome();
  const on = document.querySelector("#frames .cel.on");
  if (on && typeof on.scrollIntoView === "function") {
    on.scrollIntoView({ behavior: "smooth", block: "nearest", inline: "nearest" });
  }
  const holdFr = (state.clip?.frames || [])[state.cel];
  if (holdFr && $("hold-range") && document.activeElement !== $("hold-range")) {
    $("hold-range").value = String(holdFr.ticks);
    if ($("hold-range-v")) $("hold-range-v").textContent = `${holdFr.ticks} ticks · ${holdSec(holdFr.ticks)}s`;
  }
}

function selectCel(index, opts = {}) {
  const frames = state.clip?.frames || [];
  const i = Math.max(0, Math.min(frames.length - 1, Number(index)));
  const fr = frames[i];
  if (!fr) return;
  state.cel = i;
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
  const holdFr = frames[state.cel];
  if (holdFr && $("hold-range")) {
    $("hold-range").value = String(holdFr.ticks);
    if ($("hold-range-v")) $("hold-range-v").textContent = `${holdFr.ticks} ticks · ${holdSec(holdFr.ticks)}s`;
  }
  draw();
}

async function applyOrder(order, keepId) {
  const keep = keepId || state.clip?.frames?.[state.cel]?.id;
  state.clip = await api("/api/reorder", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, order }),
  });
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
    el.addEventListener("pointerdown", (e) => {
      if (e.target.closest("input, button, .hold")) {
        el.draggable = false;
        return;
      }
      el.draggable = true;
    });
    el.addEventListener("click", (e) => {
      if (e.target.closest("input, button, .hold")) return;
      selectCel(Number(el.dataset.i), {
        toggle: e.ctrlKey || e.metaKey,
        range: e.shiftKey,
      });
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
  };
}

function soundPanelHtml(sound) {
  const s = sound || {};
  const fx = soundFxFrom(s);
  const fxRow = (id, label, min, max, val, unit) =>
    `<label>${esc(label)} <input id="${id}" type="range" min="${min}" max="${max}" step="0.5" value="${val}"><span id="${id}-v">${val}${unit}</span></label>`;
  const voices = (s.voice || []).map((v) =>
    `<option value="${esc(v.key)}" ${s.hint?.key === v.key ? "selected" : ""}>${esc(v.key)}</option>`
  ).join("");
  const now = s.has
    ? (s.name || "Custom clip sound")
    : (s.hint ? `Kit voice · ${s.hint.key}` : "No clip sound yet");
  return `
    <div class="sound-box">
      <h4>Clip sound</h4>
      <p class="sound-now">${esc(now)}</p>
      <p class="help">Hear the kit voice already on this fighter, drop in your own file, then mix it. Saving writes the mix into the game for this animation.</p>
      <div class="chips">
        <button class="gold" id="snd-hear" type="button">Hear mix</button>
        <button class="ghost" id="snd-orig" type="button" ${s.source_url ? "" : "disabled"}>Hear original</button>
        <button class="ghost" id="snd-hint" type="button" ${s.hint?.url || voices ? "" : "disabled"}>Hear kit voice</button>
        <button class="ghost" id="snd-upload" type="button">Upload / replace</button>
        <button class="ghost danger" id="snd-clear" type="button" ${s.has ? "" : "disabled"}>Remove</button>
      </div>
      <div class="field" style="margin-top:8px"><label>Use a fighter voice</label>
        <div class="kv">
          <select id="snd-voice">${voices || "<option value=\"\">No voices on disk</option>"}</select>
          <button class="ghost" id="snd-use-voice" type="button" ${voices ? "" : "disabled"}>Use</button>
        </div>
      </div>
      <div class="sliders">
        ${fxRow("snd-vol", "Volume", -24, 12, fx.volume, " dB")}
        ${fxRow("snd-low", "EQ low", -12, 12, fx.eq_low, " dB")}
        ${fxRow("snd-mid", "EQ mid", -12, 12, fx.eq_mid, " dB")}
        ${fxRow("snd-high", "EQ high", -12, 12, fx.eq_high, " dB")}
        ${fxRow("snd-rev", "Reverb", 0, 100, fx.reverb, "")}
        ${fxRow("snd-echo", "Echo", 0, 100, fx.echo, "")}
        ${fxRow("snd-chor", "Chorus", 0, 100, fx.chorus, "")}
        ${fxRow("snd-lim", "Hard limiter", 0, 100, fx.limiter, "")}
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
    eq_low: num("snd-low", 0),
    eq_mid: num("snd-mid", 0),
    eq_high: num("snd-high", 0),
    reverb: num("snd-rev", 0),
    echo: num("snd-echo", 0),
    chorus: num("snd-chor", 0),
    limiter: num("snd-lim", 0),
  };
}

function bindSoundFxLabels() {
  const map = [
    ["snd-vol", " dB"], ["snd-low", " dB"], ["snd-mid", " dB"], ["snd-high", " dB"],
    ["snd-rev", ""], ["snd-echo", ""], ["snd-chor", ""], ["snd-lim", ""],
  ];
  for (const [id, unit] of map) {
    const el = $(id);
    if (!el) continue;
    const lab = $(`${id}-v`);
    el.oninput = () => { if (lab) lab.textContent = `${el.value}${unit}`; };
  }
}

let clipAudio = null;
function stopClipSound() {
  if (clipAudio) {
    try { clipAudio.pause(); } catch (_) {}
    clipAudio = null;
  }
}

async function playUrl(url) {
  stopClipSound();
  if (!url) return;
  clipAudio = new Audio(withToken(url));
  clipAudio.currentTime = 0;
  try { await clipAudio.play(); } catch (err) { toast(err.message || "Could not play."); }
}

async function playMixPreview(opts) {
  if (!state.fid || !state.clipId) return;
  const s = state.clip?.sound;
  const key = selectedVoiceKey();
  if (!(s?.source_url || s?.has || s?.hint?.url || key)) {
    toast("No sound on this clip yet.");
    return;
  }
  if (!(opts && opts.quiet)) toast("Mixing…");
  const res = await fetch(withToken("/api/sound/preview"), {
    method: "POST",
    headers: tokenHeaders({ "Content-Type": "application/json" }),
    body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, fx: readSoundFx(), key }),
  });
  if (!res.ok) {
    const body = await res.json().catch(() => ({}));
    throw new Error(body.error || "Preview failed.");
  }
  const blob = await res.blob();
  stopClipSound();
  clipAudio = new Audio(URL.createObjectURL(blob));
  await clipAudio.play();
}

async function cueClipSound() {
  const s = state.clip?.sound;
  if (!s) return;
  if (s.mix_url || s.source_url || s.has || s.hint?.url) {
    try { await playMixPreview({ quiet: true }); } catch (err) { toast(err.message || String(err)); }
  }
}

async function uploadClipSound(file) {
  if (!file || !state.fid || !state.clipId) return;
  toast("Loading audio…");
  const wav = await fileToWav(file);
  const fd = new FormData();
  fd.append("fighter", state.fid);
  fd.append("clip", state.clipId);
  fd.append("kind", state.kind || "clip");
  fd.append("file", wav, (file.name.replace(/\.[^.]+$/, "") || "clip") + ".wav");
  const res = await fetch(withToken("/api/sound/upload"), { method: "POST", headers: tokenHeaders(), body: fd }).then((r) => r.json());
  if (res.error) throw new Error(res.error);
  state.clip = res;
  afterClip(false);
  toast("Sound attached to this clip.", true);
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
  bindSoundFxLabels();
  if ($("snd-hear")) $("snd-hear").onclick = () => playMixPreview().catch((err) => toast(err.message || String(err)));
  if ($("snd-orig")) $("snd-orig").onclick = () => playUrl(state.clip?.sound?.source_url);
  if ($("snd-hint")) $("snd-hint").onclick = () => playUrl(state.clip?.sound?.hint?.url || selectedVoiceUrl());
  if ($("snd-upload")) $("snd-upload").onclick = () => $("sound-pick")?.click();
  if ($("snd-clear")) $("snd-clear").onclick = async () => {
    if (!state.fid || !state.clipId) return;
    state.clip = await api("/api/sound/clear", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind }),
    });
    stopClipSound();
    afterClip(false);
    toast("Clip sound removed.", true);
  };
  if ($("snd-use-voice")) $("snd-use-voice").onclick = async () => {
    const key = $("snd-voice")?.value;
    if (!key) return;
    state.clip = await api("/api/sound/assign", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, key }),
    });
    afterClip(false);
    toast(`Using ${key} on this clip.`, true);
  };
  if ($("snd-save")) $("snd-save").onclick = async () => {
    if (!state.fid || !state.clipId) return;
    toast("Saving mix…");
    state.clip = await api("/api/sound/fx", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, fx: readSoundFx(), key: selectedVoiceKey() }),
    });
    afterClip(false);
    toast("Mix saved into the game for this animation.", true);
  };
}

function renderInspect() {
  const box = $("inspect");
  if (!state.fighter) { box.innerHTML = `<p class="help">Pick a fighter. Every roster member already has the shared skeleton plus their live specials, supers, and FX.</p>`; return; }
  const f = state.fighter;
  const s = state.clip?.slot;
  const stats = f.stats || {};
  let html = `
    <h3>${esc(f.name)}</h3>
    <p class="help">${esc(f.identity || f.archetype || "")}</p>
    <div class="help">STR ${stats.STR ?? "—"} · SPD ${stats.SPD ?? "—"} · DEF ${stats.DEF ?? "—"} · TECH ${stats.TECH ?? "—"}</div>
  `;
  if (f.style?.name) {
    html += `<p class="help" style="margin-top:8px">Y · ${esc(f.style.name)} · ${(f.style.steps || []).join(" → ")}</p>`;
  }
  if (s) {
    html += `
      <div class="field" style="margin-top:14px"><label>Clip</label>
        <div>${esc(s.label)} <span class="help">${esc(s.id)}</span></div>
      </div>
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
      <div class="field"><label>Clip speed</label>
        <input id="f-speed" type="range" min="10" max="400" value="${Math.round((state.clip.speed || 1) * 100)}">
        <b id="f-speed-val">${Number(state.clip.speed || 1).toFixed(2)}×</b>
      </div>
      ${soundPanelHtml(state.clip.sound)}
      <div class="field"><label>Hold this cel</label>
        <p class="help">How long this picture stays up before the next one. 60 ticks = 1 second. Other cels keep their own holds.</p>
        <input id="hold-range" type="range" min="1" max="180" value="${Math.max(1, Number((state.clip.frames || [])[state.cel]?.ticks || 8))}">
        <b id="hold-range-v">${Math.max(1, Number((state.clip.frames || [])[state.cel]?.ticks || 8))} ticks · ${holdSec((state.clip.frames || [])[state.cel]?.ticks || 8)}s</b>
        <div class="chips">
          <button class="ghost" id="hold-sel">Apply hold to selected</button>
        </div>
      </div>
      <div class="chips">
        <button class="ghost" id="btn-smart">Smart ticks from frame data</button>
        <button class="ghost" id="btn-save-meta">Save clip settings</button>
      </div>
    `;
  }
  const pals = ensurePalettes();
  const slot = currentSlot();
  html += `
    <div class="hue-box">
      <h4>This clip</h4>
      <p class="help">These buttons write into the open move only. Other clips and fighters stay put. Sliders are a live preview; each apply button bakes just that one change.</p>
      <div class="clip-op">
        <b>Scale</b>
        <div class="sliders">
          <label>Size <input id="cel-scale" type="range" min="25" max="250" value="${Math.round((state.celScale || 1) * 100)}"><span id="cel-scale-v">${Number(state.celScale || 1).toFixed(2)}×</span></label>
        </div>
        <div class="chips">
          <button class="gold" id="clip-scale">Scale clip</button>
          <button class="ghost" data-clip-scale="0.8">80%</button>
          <button class="ghost" data-clip-scale="1.2">120%</button>
        </div>
      </div>
      <div class="clip-op">
        <b>Rotate</b>
        <div class="sliders">
          <label>Turn <input id="cel-rotate" type="range" min="-180" max="180" value="${Math.round(state.celRotate || 0)}"><span id="cel-rotate-v">${Math.round(state.celRotate || 0)}°</span></label>
        </div>
        <div class="chips">
          <button class="gold" id="clip-rotate">Rotate clip</button>
          <button class="ghost" data-clip-rotate="-90">−90°</button>
          <button class="ghost" data-clip-rotate="90">+90°</button>
          <button class="ghost" data-clip-rotate="180">180°</button>
        </div>
      </div>
      <div class="clip-op">
        <b>Move</b>
        <div class="sliders">
          <label>Move X <input id="cel-move-x" type="range" min="-160" max="160" value="${Math.round(state.celMove?.x || 0)}"><span id="cel-move-v">${Math.round(state.celMove?.x || 0)}, ${Math.round(state.celMove?.y || 0)}</span></label>
          <label>Move Y <input id="cel-move-y" type="range" min="-160" max="160" value="${Math.round(state.celMove?.y || 0)}"></label>
        </div>
        <div class="chips">
          <button class="gold" id="clip-move">Move clip</button>
          <button class="ghost" data-clip-nudge="l">←</button>
          <button class="ghost" data-clip-nudge="r">→</button>
          <button class="ghost" data-clip-nudge="u">↑</button>
          <button class="ghost" data-clip-nudge="d">↓</button>
        </div>
      </div>
      <p class="help">Need only some cels? Preview first, then bake those.</p>
      <div class="chips">
        <button class="ghost" id="scale-one">This cel</button>
        <button class="ghost" id="scale-sel">Selected</button>
        <button class="ghost" id="scale-reset">Reset preview</button>
      </div>
    </div>
    <div class="hue-box">
      <h4>Alt colors</h4>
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
      <div class="sliders hue-sliders">
        <label class="hue-bar">Hue <input id="h-hue" type="range" min="-50" max="50" value="${Math.round(slot[1] * 100)}"><span id="h-hue-v">${Number(slot[1]).toFixed(2)}</span></label>
        <label>Sat <input id="h-sat" type="range" min="20" max="180" value="${Math.round(slot[2] * 100)}"><span id="h-sat-v">${Number(slot[2]).toFixed(2)}</span></label>
        <label>Value <input id="h-val" type="range" min="40" max="160" value="${Math.round(slot[3] * 100)}"><span id="h-val-v">${Number(slot[3]).toFixed(2)}</span></label>
        <label class="hue-bar">Cloth <input id="h-nh" type="range" min="0" max="100" value="${Math.round(slot[4] * 100)}"><span id="h-nh-v">${Number(slot[4]).toFixed(2)}</span></label>
        <label>Cloth amt <input id="h-na" type="range" min="0" max="80" value="${Math.round(slot[5] * 100)}"><span id="h-na-v">${Number(slot[5]).toFixed(2)}</span></label>
      </div>
      <label class="chk"><input id="h-skin" type="checkbox" ${state.protectSkin ? "checked" : ""}/> Protect skin</label>
      <div class="chips">
        <button class="gold solid" id="alt-save">Save this slot</button>
        <button class="ghost" id="alt-classic">Reset slot</button>
      </div>
      <p class="help" style="margin-top:10px">Optional: bake the current look into draft pixels.</p>
      <div class="chips">
        <button class="ghost" id="hue-sel">Bake selected</button>
        <button class="ghost" id="hue-clip">Bake action</button>
        <button class="ghost" id="hue-all">Bake all clips</button>
      </div>
    </div>
    <div class="field" style="margin-top:12px">
      <label>Extra parameters</label>
      <p class="help">Open fields for unknown move data. The game ignores keys it does not know.</p>
      <div id="kv"></div>
      <div class="kv">
        <input id="kv-k" placeholder="key">
        <input id="kv-v" placeholder="value">
        <button id="kv-add">Add</button>
      </div>
    </div>
  `;
  if (f.combos?.length) {
    html += `<div class="field" style="margin-top:12px"><label>Combo routes</label>${
      f.combos.map((c) => `<div class="help"><b>${esc(c.name)}</b> · ${esc(c.route)}</div>`).join("")
    }</div>`;
  }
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
    inp.onchange = () => { state.clip.params[inp.dataset.pk] = inp.value; };
  });
  root.querySelectorAll("button[data-rm]").forEach((btn) => {
    btn.onclick = () => { delete state.clip.params[btn.dataset.rm]; renderKV(); };
  });
}

function bindInspect() {
  bindSoundPanel();
  const bindSlotRange = (id, key, div, label) => {
    const el = $(id);
    if (!el) return;
    el.oninput = () => {
      const v = Number(el.value) / div;
      setSlotValue(state.alt, key, v);
      if (label) $(label).textContent = v.toFixed(2);
      renderAlts();
      const chip = document.querySelector(`#alt-slots [data-pick-alt="${state.alt}"] i`);
      if (chip) chip.style.background = slotSwatch(currentSlot());
      draw();
    };
  };
  bindSlotRange("h-hue", "hue_shift", 100, "h-hue-v");
  bindSlotRange("h-sat", "sat_mul", 100, "h-sat-v");
  bindSlotRange("h-val", "val_mul", 100, "h-val-v");
  bindSlotRange("h-nh", "neutral_hue", 100, "h-nh-v");
  bindSlotRange("h-na", "neutral_amt", 100, "h-na-v");
  if ($("alt-name")) $("alt-name").oninput = (e) => {
    setSlotValue(state.alt, "name", e.target.value);
    const lab = document.querySelector(`#alt-slots [data-pick-alt="${state.alt}"] span`);
    if (lab) lab.textContent = e.target.value || `ALT ${state.alt + 1}`;
    renderAlts();
  };
  if ($("h-skin")) $("h-skin").onchange = (e) => { state.protectSkin = e.target.checked; draw(); };
  if ($("cel-scale")) $("cel-scale").oninput = (e) => {
    state.celScale = Number(e.target.value) / 100;
    if ($("cel-scale-v")) $("cel-scale-v").textContent = `${state.celScale.toFixed(2)}×`;
    draw();
  };
  if ($("cel-rotate")) $("cel-rotate").oninput = (e) => {
    state.celRotate = Number(e.target.value);
    if ($("cel-rotate-v")) $("cel-rotate-v").textContent = `${Math.round(state.celRotate)}°`;
    draw();
  };
  const bindMove = (id, axis) => {
    if (!$(id)) return;
    $(id).oninput = (e) => {
      state.celMove = { x: Number(state.celMove?.x || 0), y: Number(state.celMove?.y || 0) };
      state.celMove[axis] = Number(e.target.value);
      syncXformSliders();
      draw();
    };
  };
  bindMove("cel-move-x", "x");
  bindMove("cel-move-y", "y");
  if ($("clip-scale")) $("clip-scale").onclick = () => applyClipOp("scale");
  if ($("clip-rotate")) $("clip-rotate").onclick = () => applyClipOp("rotate");
  if ($("clip-move")) $("clip-move").onclick = () => applyClipOp("move");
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
  if ($("scale-one")) $("scale-one").onclick = () => applyXform("one");
  if ($("scale-sel")) $("scale-sel").onclick = () => applyXform("selected");
  if ($("scale-reset")) $("scale-reset").onclick = resetXformPreview;
  document.querySelectorAll("[data-pick-alt]").forEach((btn) => {
    btn.onclick = () => pickAlt(Number(btn.dataset.pickAlt));
  });
  if ($("alt-save")) $("alt-save").onclick = saveAltSlot;
  if ($("alt-classic")) $("alt-classic").onclick = () => {
    ensurePalettes()[state.alt] = defaultPalettes()[state.alt].slice();
    if (state.alt === 0) ensurePalettes()[0] = ["CLASSIC", 0, 1, 1, 0, 0];
    renderAlts();
    renderInspect();
    draw();
  };
  if ($("f-loop")) $("f-loop").onchange = (e) => {
    if (!state.clip) return;
    state.clip.loop = e.target.checked;
    renderPhaseBar();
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
  if ($("hold-sel")) $("hold-sel").onclick = () => {
    const fr = (state.clip?.frames || [])[state.cel];
    const ticks = fr?.ticks || Number($("hold-range")?.value || 8);
    const ids = state.selected.size ? [...state.selected] : (fr ? [fr.id] : []);
    ids.forEach((id) => setFrameHold(id, ticks, false));
    commitTicks();
  };
  if ($("f-speed")) $("f-speed").oninput = (e) => {
    const v = Number(e.target.value) / 100;
    $("f-speed-val").textContent = `${v.toFixed(2)}×`;
    if (state.clip) state.clip.speed = v;
  };
  if ($("btn-save-meta")) $("btn-save-meta").onclick = saveMeta;
  if ($("btn-smart")) $("btn-smart").onclick = async () => {
    await saveMeta();
    state.clip = await api("/api/smart-ticks", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind }),
    });
    afterClip();
    toast("Ticks mapped onto startup / active / recovery.", true);
  };
  if ($("hue-sel")) $("hue-sel").onclick = () => applyHue("selected");
  if ($("hue-clip")) $("hue-clip").onclick = () => applyHue("clip");
  if ($("hue-all")) $("hue-all").onclick = () => applyHue("fighter");
  if ($("kv-add")) $("kv-add").onclick = () => {
    const k = $("kv-k").value.trim();
    if (!k) return;
    state.clip.params = state.clip.params || {};
    state.clip.params[k] = $("kv-v").value;
    $("kv-k").value = ""; $("kv-v").value = "";
    renderKV();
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
    speed: Number(state.clip.speed || 1),
    startup: $("f-su")?.value === "" ? null : Number($("f-su").value),
    active: $("f-ac")?.value === "" ? null : Number($("f-ac").value),
    recovery: $("f-rc")?.value === "" ? null : Number($("f-rc").value),
    command: $("f-cmd")?.value || "",
    move_kind: $("f-kind")?.value || "",
    budget: $("f-budget") ? Number($("f-budget").value) : undefined,
    params: state.clip.params || {},
  };
  state.clip = await api("/api/clip-meta", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  afterClip(false);
  toast("Clip settings saved to draft.", true);
}

function pickAlt(i) {
  state.alt = Math.max(0, Math.min(3, Number(i) || 0));
  renderAlts();
  renderInspect();
  draw();
}

async function saveAltSlot() {
  if (!state.fid) return;
  if ($("alt-name")) setSlotValue(state.alt, "name", $("alt-name").value.trim() || `ALT ${state.alt + 1}`);
  const pals = copyPalettes(ensurePalettes());
  toast("Saving color slot…");
  const res = await api("/api/palettes", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: state.fid, palettes: pals, push: true }),
  });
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
  if (save) {
    commitTicks();
    if (fr && prev !== n) {
      pushHistory("Hold", async () => { setFrameHold(id, prev, true); }, async () => { setFrameHold(id, n, true); });
    }
  }
}

async function commitTicks() {
  if (!state.fid || !state.clipId) return;
  const ticks = (state.clip.frames || []).map((f) => Math.max(1, Number(f.ticks) || 1));
  try {
    const res = await api("/api/ticks", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, ticks }),
    });
    if (res?.total != null) state.clip.total = res.total;
    if (res?.frames) {
      res.frames.forEach((f, i) => {
        if (state.clip.frames[i]) state.clip.frames[i].ticks = f.ticks;
      });
    }
    updateReadout();
  } catch (err) {
    toast(err.message || String(err));
  }
}

function scaleIds(scope) {
  const frames = state.clip?.frames || [];
  if (scope === "clip") return null;
  if (scope === "selected") {
    const ids = [...state.selected];
    if (ids.length) return ids;
  }
  const fr = frames[Math.min(state.cel, Math.max(0, frames.length - 1))];
  return fr ? [fr.id] : [];
}

async function bakePixels(scope, factor, degrees, mx, my) {
  const ids = scaleIds(scope);
  if (Array.isArray(ids) && !ids.length) throw new Error("No cels to transform.");
  const body = { fighter: state.fid, clip: state.clipId, kind: state.kind, scope, ids };
  if (Math.abs(factor - 1) >= 0.001) {
    state.clip = await api("/api/scale", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ ...body, factor }),
    });
  }
  if (Math.abs(degrees) >= 0.05) {
    state.clip = await api("/api/rotate", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ ...body, degrees }),
    });
  }
  if (Math.abs(mx) >= 0.5 || Math.abs(my) >= 0.5) {
    state.clip = await api("/api/move", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ ...body, x: mx, y: my }),
    });
  }
  state.celScale = 1;
  state.celRotate = 0;
  state.celMove = { x: 0, y: 0 };
  afterClip(false);
  return ids;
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
  const res = await api("/api/palettes", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ fighter: state.fid, palettes: pals, push: true }),
  });
  state.palettes = copyPalettes(res.palettes);
  state.savedPalettes = copyPalettes(res.palettes);
  if (state.fighter) state.fighter.palettes = state.palettes;
}

async function flushLiveEdits() {
  const live = snapshotXform();
  const ident = { scale: 1, rotate: 0, move: { x: 0, y: 0 } };
  if (!state.fid || !state.clipId || sameXform(live, ident)) return;
  await bakePixels("clip", live.scale, live.rotate, live.move.x, live.move.y);
}

async function parkCurrentWork() {
  if (!state.fid) return;
  rememberFighterView();
  try { await flushLiveEdits(); } catch (err) { toast(err.message || String(err)); }
  try { await flushPalettesIfDirty(); } catch (err) { toast(err.message || String(err)); }
  try { if (state.clipId) await commitTicks(); } catch (err) { toast(err.message || String(err)); }
}

async function applyClipOp(kind, extra = {}) {
  if (!state.fid || !state.clipId) return;
  const factor = kind === "scale" ? Number(extra.scale ?? state.celScale ?? 1) : 1;
  const degrees = kind === "rotate" ? Number(extra.rotate ?? state.celRotate ?? 0) : 0;
  const mx = kind === "move" ? Number(extra.x ?? state.celMove?.x ?? 0) : 0;
  const my = kind === "move" ? Number(extra.y ?? state.celMove?.y ?? 0) : 0;
  if (kind === "scale" && Math.abs(factor - 1) < 0.001) {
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
  const label = kind === "scale" ? `Scale clip ${factor.toFixed(2)}×`
    : kind === "rotate" ? `Rotate clip ${Math.round(degrees)}°`
    : `Move clip ${Math.round(mx)}, ${Math.round(my)}`;
  toast(`${label}…`);
  await bakePixels("clip", factor, degrees, mx, my);
  pushHistory(label, async () => {
    await bakePixels("clip", Math.abs(factor) > 0.001 ? 1 / factor : 1, -degrees, -mx, -my);
  }, async () => {
    await bakePixels("clip", factor, degrees, mx, my);
  });
  toast(`${label}.`, true);
}

async function applyXform(scope) {
  if (!state.fid || !state.clipId) return;
  const factor = Number(state.celScale || 1);
  const degrees = Number(state.celRotate || 0);
  const mx = Number(state.celMove?.x || 0);
  const my = Number(state.celMove?.y || 0);
  if (Math.abs(factor - 1) < 0.001 && Math.abs(degrees) < 0.05 && Math.abs(mx) < 0.5 && Math.abs(my) < 0.5) {
    toast("Move, scale, or rotate the sprite first.");
    return;
  }
  toast("Applying transform…");
  const ids = await bakePixels(scope, factor, degrees, mx, my);
  pushHistory("Bake transform", async () => {
    await bakePixels(scope, Math.abs(factor) > 0.001 ? 1 / factor : 1, -degrees, -mx, -my);
  }, async () => {
    await bakePixels(scope, factor, degrees, mx, my);
  });
  toast(scope === "clip" ? "Transformed every cel in this action." : `Transformed ${Array.isArray(ids) ? ids.length : "the"} cel${ids && ids.length === 1 ? "" : "s"}.`, true);
}

async function applyHue(scope) {
  if (!state.fid) return;
  const ids = scope === "selected" ? [...state.selected] : null;
  if (scope === "selected" && (!ids || !ids.length)) {
    toast("Select one or more timeline cels first.");
    return;
  }
  toast("Baking hue…");
  const res = await api("/api/hue", {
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
  });
  state.cache.clear();
  if (scope === "fighter") {
    await selectFighter(state.fid, state.clipId);
  } else {
    state.clip = res;
    afterClip();
  }
  toast(scope === "fighter" ? "Hue baked into every draft clip." : "Hue baked into the draft.", true);
}

function afterClip(resetCel = true) {
  bumpAssetRev();
  const n = state.clip?.frames?.length || 0;
  if (resetCel) state.cel = 0;
  else state.cel = n ? Math.min(state.cel, n - 1) : 0;
  if (!n) state.playing = false;
  else if (state.playing) updatePlayBtn();
  state.acc = 0;
  $("scrub").max = String(Math.max(0, n - 1));
  $("scrub").value = String(state.cel);
  $("stage-kicker").textContent = [
    state.fighter?.name,
    state.clip?.slot?.input,
    state.clip?.slot?.command,
    state.clip?.draft ? "draft" : "game",
  ].filter(Boolean).join(" · ");
  $("stage-title").textContent = state.clip?.slot?.label || state.clipId || "No clip";
  $("warn").textContent = (state.clip?.warnings || []).join("  ");
  $("warn").style.color = "var(--warn)";
  updateReadout();
  renderPhaseBar();
  renderTimeline();
  renderInspect();
  renderAlts();
  applyCanvasFrame();
  (state.clip?.frames || []).forEach((f) => loadFrame(f));
}

function applyPortrait(p) {
  if (!p) return;
  state.cam.x = Number(p.x ?? state.cam.x);
  state.cam.y = Number(p.y ?? state.cam.y);
  state.cam.s = Number(p.s ?? state.cam.s);
  state.cam.url = p.url || "";
  clampCam();
  if ($("cam-zoom")) $("cam-zoom").value = String(Math.round(state.cam.s));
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
  const raw = await new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = reject;
    img.src = frameSrc(fr);
  });
  clampCam();
  const out = document.createElement("canvas");
  out.width = 256;
  out.height = 256;
  const octx = out.getContext("2d");
  octx.clearRect(0, 0, 256, 256);
  octx.drawImage(raw, state.cam.x, state.cam.y, state.cam.s, state.cam.s, 0, 0, 256, 256);
  toast("Snapping select portrait…");
  const shot = await api("/api/portrait", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      fighter: state.fid,
      x: state.cam.x,
      y: state.cam.y,
      s: state.cam.s,
      clip: state.clipId,
      cel: state.cel,
      png: out.toDataURL("image/png"),
      push: true,
    }),
  });
  applyPortrait(shot);
  state.catalog = await api("/api/catalog");
  renderRoster();
  toast("Select portrait saved. Character select and the HUD will use this shot.", true);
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
    state.ghost.clip = await api(`/api/clip/${fid}/${slot.id}?kind=${state.ghost.kind}`);
  } catch (err) {
    state.ghost.clip = null;
    toast(err.message || String(err));
    renderGhostPickers();
    draw();
    return;
  }
  state.ghost.cache = new Map();
  renderGhostPickers();
  (state.ghost.clip.frames || []).forEach((f) => loadGhostFrame(f));
  draw();
}

async function refreshOpenClip(resetCel = false) {
  if (!state.fid || !state.clipId) return;
  state.fighter = await api(`/api/fighter/${state.fid}`);
  state.clip = await api(`/api/clip/${state.fid}/${state.clipId}?kind=${state.kind}`);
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
    await parkCurrentWork();
    if (token !== state.navToken) return;
    clearHistory();
  }
  state.fid = fid;
  if (switching) state.clipId = null;
  state.fighter = await api(`/api/fighter/${fid}`);
  state.palettes = copyPalettes(state.fighter.palettes);
  state.savedPalettes = copyPalettes(state.fighter.palettes);
  state.alt = Math.min(state.alt, 3);
  state.celScale = 1;
  state.celRotate = 0;
  state.celMove = { x: 0, y: 0 };
  state.xform.on = false;
  state.xform.drag = null;
  applyPortrait(state.fighter.portrait);
  persistSession();
  renderRoster();
  renderMoves();
  renderAlts();
  const slots = state.fighter.groups.flatMap((g) => g.slots);
  const remembered = state.views?.[fid] || {};
  const first = keepClip
    || (slots.find((s) => s.id === remembered.clipId)?.id)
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
  if (state.clipId && state.clipId !== clipId) {
    if (!opts.parked) await parkCurrentWork();
    clearHistory();
  }
  state.clipId = clipId;
  const slot = state.fighter.groups.flatMap((g) => g.slots).find((s) => s.id === clipId);
  state.kind = kind || slot?.kind || "clip";
  state.clip = await api(`/api/clip/${state.fid}/${clipId}?kind=${state.kind}`);
  state.selected.clear();
  state.celScale = 1;
  state.celRotate = 0;
  state.celMove = { x: 0, y: 0 };
  state.xform.on = false;
  state.xform.drag = null;
  state.playing = true;
  updatePlayBtn();
  rememberFighterView();
  persistSession();
  renderMoves();
  afterClip(!(opts.keepCel && opts.cel != null));
  if (opts.keepCel && opts.cel != null && state.clip?.frames?.length) {
    state.cel = Math.max(0, Math.min(opts.cel, state.clip.frames.length - 1));
    $("scrub").value = String(state.cel);
    updateReadout();
    syncCelChrome();
  }
  if (state.ghost.fid && state.ghost.follow) await loadGhostClip();
  try {
    const uniq = await api(`/api/unique/${state.fid}`);
    if (uniq.dups?.length) {
      toast(uniq.dups.map((d) => `${d.a} ≈ ${d.b}`).join(" · "));
    }
  } catch {}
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
  fd.append("smart", "1");
  files.forEach((f) => fd.append("files", f, f.name));
  toast(`Importing ${files.length} cel${files.length > 1 ? "s" : ""}…`);
  const res = await fetch(withToken("/api/upload"), { method: "POST", headers: tokenHeaders(), body: fd }).then((r) => r.json());
  if (res.error) { toast(res.error); return; }
  await selectFighter(state.fid, state.clipId);
  const routed = (res.targets || []).map((t) => `${t.clip} +${t.added}`).join(", ");
  toast(`Imported ${routed}. Preview here — push when it looks right.`, true);
}

async function deleteSelected() {
  const frames = state.clip?.frames || [];
  let ids = [...state.selected];
  if (!ids.length && frames[state.cel]) ids = [frames[state.cel].id];
  if (!ids.length) { toast("Select cels on the timeline first."); return; }
  const stash = [];
  for (const id of ids) {
    const i = frames.findIndex((f) => f.id === id);
    const fr = frames[i];
    if (!fr) continue;
    try {
      const blob = await fetch(frameSrc(fr)).then((r) => r.blob());
      stash.push({ index: i, ticks: fr.ticks, blob, name: `${id}.png` });
    } catch {}
  }
  stash.sort((a, b) => a.index - b.index);
  try {
    state.clip = await api("/api/delete-frames", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, ids }),
    });
    state.selected.clear();
    const n = state.clip?.frames?.length || 0;
    state.cel = Math.min(state.cel, Math.max(0, n - 1));
    afterClip(false);
    pushHistory("Delete cels", async () => {
      for (const item of stash) {
        const fd = new FormData();
        fd.append("fighter", state.fid);
        fd.append("clip", state.clipId);
        fd.append("kind", state.kind);
        fd.append("mode", "insert");
        fd.append("index", String(item.index));
        fd.append("smart", "0");
        fd.append("files", item.blob, item.name);
        await fetch(withToken("/api/upload"), { method: "POST", headers: tokenHeaders(), body: fd });
      }
      await selectFighter(state.fid, state.clipId);
      stash.forEach((item) => {
        const fr = (state.clip?.frames || [])[item.index];
        if (fr) fr.ticks = item.ticks;
      });
      if (stash.length) await commitTicks();
    }, async () => {
      state.clip = await api("/api/delete-frames", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind, ids }),
      });
      afterClip(false);
    });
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
  if (window.ResizeObserver) new ResizeObserver(() => applyCanvasFrame()).observe($("stage"));
  else window.addEventListener("resize", applyCanvasFrame);
  $("roster").addEventListener("click", (e) => {
    const card = e.target.closest("[data-fid]");
    if (!card) return;
    selectFighter(card.dataset.fid);
    if (isPhone()) setPhoneTab("moves");
  });
  $("moves").addEventListener("click", (e) => {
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
  $("show-ground").onchange = (e) => { state.ground = e.target.checked; };
  $("show-origin").onchange = (e) => { state.origin = e.target.checked; };
  $("show-onion").onchange = (e) => { state.onion = e.target.checked; };
  $("flip").onchange = (e) => { state.flip = e.target.checked; };
  $("alts").addEventListener("click", (e) => {
    const b = e.target.closest("[data-alt]");
    if (!b) return;
    pickAlt(Number(b.dataset.alt));
  });
  $("play-loop").onchange = (e) => { state.loop = e.target.checked; persistSession(); };
  $("btn-session-save").onclick = async () => {
    const name = window.prompt("Session name", state.session?.name || "Studio session");
    if (name == null) return;
    await persistSession({ name: name.trim() || "Studio session" });
    toast(`Session saved${state.session.name ? ` as ${state.session.name}` : ""}.`, true);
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
  $("session-pick").onchange = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    const fd = new FormData();
    fd.append("file", file, file.name);
    toast("Importing session…");
    const res = await fetch(withToken("/api/session/import"), { method: "POST", headers: tokenHeaders(), body: fd }).then((r) => r.json());
    if (res.error) { toast(res.error); return; }
    state.catalog = res.catalog || await api("/api/catalog");
  state.session = res.session || state.catalog.session;
  state.views = state.session.views || state.views || {};
  applyCanvasFrame();
    if ($("play-loop")) $("play-loop").checked = !!state.session.loop;
    state.loop = !!state.session.loop;
    renderRoster();
    const fid = state.session.fighter || state.catalog.fighters[0]?.id;
    if (fid) await selectFighter(fid, state.session.clip || undefined);
    toast("Session imported.", true);
  };
  $("btn-play").onclick = () => {
    const frames = state.clip?.frames || [];
    if (!state.playing && state.loop && state.cel >= frames.length - 1 && frames.length) state.cel = 0;
    state.playing = !state.playing;
    updatePlayBtn();
    if (state.playing) cueClipSound();
    else stopClipSound();
  };
  $("btn-prev").onclick = () => {
    const n = state.clip?.frames?.length || 0;
    if (!n) return;
    state.cel = (state.cel - 1 + n) % n;
    $("scrub").value = String(state.cel);
    updateReadout();
  };
  $("btn-next").onclick = () => {
    const n = state.clip?.frames?.length || 0;
    if (!n) return;
    state.cel = (state.cel + 1) % n;
    $("scrub").value = String(state.cel);
    updateReadout();
  };
  $("scrub").oninput = (e) => { state.cel = Number(e.target.value); state.playing = false; updatePlayBtn(); updateReadout(); };
  $("speed").oninput = (e) => {
    state.speed = Number(e.target.value) / 100;
    $("speed-val").textContent = `${state.speed.toFixed(2)}×`;
  };
  $("speed").onchange = () => persistSession();
  $("btn-undo").onclick = () => runHistory("undo");
  $("btn-redo").onclick = () => runHistory("redo");
  $("file-pick").onchange = (e) => uploadFiles(e.target.files);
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
  view.addEventListener("pointerdown", (e) => {
    if (e.button !== 0 && e.pointerType === "mouse") return;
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
      if (state.xform.on) {
        state.xform.on = false;
        draw();
      }
      return;
    }
    e.preventDefault();
    e.stopPropagation();
    const origin = state.clip?.origin || [256, 430];
    const mx = Number(state.celMove?.x || 0);
    const my = Number(state.celMove?.y || 0);
    const vx = state.flip ? workCanvas() - (origin[0] + mx) : origin[0] + mx;
    const vy = origin[1] + my;
    state.xform.on = true;
    state.xform.drag = {
      hit: handle,
      x: pt.x,
      y: pt.y,
      ox: mx,
      oy: my,
      os: Number(state.celScale || 1),
      or: Number(state.celRotate || 0),
      oa: Math.atan2(pt.y - vy, pt.x - vx),
      od: Math.hypot(pt.x - vx, pt.y - vy),
      moved: false,
      before: snapshotXform(),
      last: { x: mx, y: my },
    };
    $("stage").classList.add("dragging");
    try { view.setPointerCapture(e.pointerId); } catch {}
    draw();
  });
  window.addEventListener("pointermove", (e) => {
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
      const origin = state.clip?.origin || [256, 430];
      const vx = state.flip ? workCanvas() - (origin[0] + d.ox) : origin[0] + d.ox;
      const vy = origin[1] + d.oy;
      if (d.hit === "move") {
        const raw = { x: d.ox + (state.flip ? -dx : dx), y: d.oy + dy };
        const img = currentCelImage();
        const snapped = snapCelMove(raw.x, raw.y, img, e.ctrlKey || e.metaKey);
        state.celMove = { x: snapped.x, y: snapped.y };
        d.last = raw;
      } else if (d.hit === "scale") {
        const dist = Math.hypot(pt.x - vx, pt.y - vy);
        const ratio = d.od > 4 ? dist / d.od : 1;
        state.celScale = Math.max(0.25, Math.min(2.5, d.os * ratio));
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
      const img = currentCelImage();
      if (img) state.xform.box = xformBox(img);
      const hit = state.xform.on ? xformHit(pt) : (state.xform.box && pointInPoly(pt, state.xform.box.pts) ? "move" : null);
      view.style.cursor = xformCursor(hit);
    }
  });
  const endPointer = () => {
    const drag = state.xform.drag;
    if (drag?.moved && drag.before) {
      const after = snapshotXform();
      if (!sameXform(drag.before, after)) {
        const before = drag.before;
        pushHistory("Transform", () => applyXformSnap(before), () => applyXformSnap(after));
      }
    }
    state.xform.guides = [];
    state.cam.drag = null;
    state.xform.drag = null;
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
    const next = Number(state.celScale || 1) * (e.deltaY < 0 ? 1.06 : 0.94);
    state.celScale = Math.max(0.25, Math.min(2.5, next));
    syncXformSliders();
    draw();
  }, { passive: false });
  $("btn-revert").onclick = async () => {
    if (!state.clipId) return;
    if (!confirm("Discard the draft and go back to the last pushed game clip?")) return;
    state.clip = await api("/api/revert", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind }),
    });
    await refreshOpenClip(false);
    toast("Draft discarded.", true);
  };
  $("btn-push-clip").onclick = async () => {
    if (!state.clipId) return;
    toast("Writing into game/assets and fighter JSON…");
    await flushLiveEdits();
    await api("/api/push", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, clip: state.clipId, kind: state.kind }),
    });
    await refreshOpenClip(false);
    toast("Clip pushed into Syndicate. A running fight reloads it.", true);
  };
  $("btn-push-fighter").onclick = async () => {
    if (!state.fid) return;
    toast("Pushing every dirty draft for this fighter…");
    await flushLiveEdits();
    const res = await api("/api/push", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fighter: state.fid, all: true }),
    });
    await refreshOpenClip(false);
    toast(`Pushed ${(res.clips || []).length} clip(s) into Syndicate.`, true);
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
      const res = await api("/api/create-clip", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(p),
      });
      state.fighter = res.fighter;
      renderMoves();
      if (res.clip) await selectClip(res.clip);
    });
  };

  const stage = $("stage");
  const veil = $("drop-veil");
  const onDrag = (e) => { e.preventDefault(); veil.classList.add("show"); };
  const onLeave = () => veil.classList.remove("show");
  ["dragenter", "dragover"].forEach((ev) => {
    document.addEventListener(ev, onDrag);
  });
  document.addEventListener("dragleave", (e) => {
    if (e.clientX <= 0 || e.clientY <= 0 || e.clientX >= window.innerWidth || e.clientY >= window.innerHeight) onLeave();
  });
  document.addEventListener("drop", async (e) => {
    e.preventDefault();
    onLeave();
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
    if (e.target.matches("input, textarea, select")) return;
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z") {
      e.preventDefault();
      runHistory(e.shiftKey ? "redo" : "undo");
      return;
    }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "y") {
      e.preventDefault();
      runHistory("redo");
      return;
    }
    if (e.key === "Control" || e.key === "Meta") reapplyMoveSnap(true);
    if (e.key === "Escape" && state.xform.on) { e.preventDefault(); state.xform.on = false; draw(); return; }
    if (e.key === "c" && !e.ctrlKey && !e.metaKey) { e.preventDefault(); $("btn-cam").click(); }
    if (e.key === "Enter" && state.cam.on) { e.preventDefault(); snapPortrait(); }
    if (e.code === "Space") { e.preventDefault(); $("btn-play").click(); }
    if (e.key === "ArrowLeft") $("btn-prev").click();
    if (e.key === "ArrowRight") $("btn-next").click();
    if (e.key === "Delete" || e.key === "Backspace") { e.preventDefault(); deleteSelected(); }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "a") {
      e.preventDefault();
      state.selected = new Set((state.clip?.frames || []).map((f) => f.id));
      syncCelChrome();
    }
    if (e.key === "o") $("show-onion").click();
    if (e.key === "g") $("show-ground").click();
    if (["1", "2", "3", "4"].includes(e.key)) {
      pickAlt(Number(e.key) - 1);
    }
  });
  window.addEventListener("keyup", (e) => {
    if (e.key === "Control" || e.key === "Meta") reapplyMoveSnap(false);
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
  state.catalog = await api("/api/catalog");
  state.session = state.catalog.session || state.session;
  state.views = state.session.views || {};
  state.loop = state.session.loop !== false;
  state.speed = Number(state.session.speed || 1);
  state.alt = Number(state.session.alt || 0);
  if ($("play-loop")) $("play-loop").checked = state.loop;
  if ($("speed")) {
    $("speed").value = String(Math.round(state.speed * 100));
    $("speed-val").textContent = `${state.speed.toFixed(2)}×`;
  }
  applyCanvasFrame();
  renderRoster();
  renderInspect();
  const first = state.session.fighter || state.catalog.fighters[0]?.id;
  if (first) await selectFighter(first, state.session.clip || undefined);
  requestAnimationFrame(tick);
}

boot().catch((err) => toast(err.message || String(err)));
