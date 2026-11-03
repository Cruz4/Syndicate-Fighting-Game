// STUDIO-EXPORT (studio_export_buttons_20261101): "Update exe / apk" button.
// Optional Push all first (the real Push all button: saves open edits, honours
// the Push all list), then the backend runs the headless Godot export of the
// live game/ folder and promotes build/syndicate_new.* -> build/syndicate.*.
// Self-contained: own button, own dialog, own progress box (no shared ids).
(function () {
  "use strict";
  const g = (id) => document.getElementById(id);
  const call = (path, opts) => (typeof api === "function" ? api(path, opts) : fetch(path, Object.assign({ cache: "no-store" }, opts || {})).then(async (r) => {
    const j = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(j.error || r.statusText);
    return j;
  }));
  const secs = (s) => (typeof fmtSecs === "function" ? fmtSecs(s) : `${Math.round(s || 0)}s`);
  const gb = (n) => (n ? (n / 2 ** 30).toFixed(2) + " GB" : "-");
  const say = (msg, ok) => { try { if (typeof toast === "function") toast(msg, ok); } catch {} };
  const st = { timer: null, sawRunning: false, busyPush: false };

  function addButton() {
    if (g("btn-build-update")) return;
    const after = g("btn-push-all");
    if (!after || !after.parentNode) return;
    const b = document.createElement("button");
    b.id = "btn-build-update";
    b.className = "gold solid";
    b.type = "button";
    b.title = "Push to game, then rebuild build/syndicate.exe and/or syndicate.apk from the live game folder";
    b.textContent = "Update exe / apk";
    b.onclick = openDialog;
    after.parentNode.insertBefore(b, after.nextSibling);
  }

  function dialog() {
    let d = g("build-dialog");
    if (d) return d;
    d = document.createElement("dialog");
    d.id = "build-dialog";
    d.style.cssText = "background:#15151c;color:#eee;border:1px solid #c9a227;border-radius:10px;padding:16px 18px;max-width:520px;font:14px/1.45 system-ui,sans-serif";
    d.innerHTML = `
      <h3 style="margin:0 0 8px;color:#f3d48a">Update the game builds</h3>
      <div style="font-size:12px;opacity:.8;margin-bottom:10px">Builds from the live <b>game\\</b> folder (every script, stage and data change), with Godot headless,
        into <b>build\\syndicate_new.*</b>, then replaces <b>build\\syndicate.*</b> (the old one is kept as <b>.bak_&lt;date&gt;</b>).</div>
      <div style="display:flex;gap:6px;margin-bottom:10px">
        <button type="button" class="gold solid" data-t="exe">Update exe</button>
        <button type="button" class="gold solid" data-t="apk">Update apk</button>
        <button type="button" class="gold solid" data-t="both">Update both</button>
      </div>
      <label style="display:block;margin:4px 0"><input type="checkbox" id="build-push" checked> Push all first (sprites/FX into the game; skips fighters on the Push all list)</label>
      <div id="build-current" style="font-size:12px;opacity:.85;margin:10px 0 4px"></div>
      <div id="build-msg" style="font-size:12px;color:#f3d48a;min-height:16px"></div>
      <div style="display:flex;gap:6px;justify-content:flex-end;margin-top:10px">
        <button type="button" class="ghost danger" id="build-cancel" hidden>Cancel export</button>
        <button type="button" class="ghost" id="build-close">Close</button>
      </div>`;
    document.body.appendChild(d);
    d.querySelectorAll("[data-t]").forEach((b) => { b.onclick = () => start(b.dataset.t); });
    g("build-close").onclick = () => d.close();
    g("build-cancel").onclick = async () => {
      if (!confirm("Stop the export? The current syndicate.exe / .apk stay as they are.")) return;
      try { await call("/api/build/cancel", { method: "POST", headers: { "Content-Type": "application/json" }, body: "{}" }); say("Cancelling export…"); } catch (e) { say(e.message); }
    };
    return d;
  }

  function renderCurrent(p) {
    const box = g("build-current");
    if (!box) return;
    const b = (p && p.builds) || {};
    const line = (k) => (b[k] ? `syndicate.${k}: ${b[k].when} · ${gb(b[k].size)}` : `syndicate.${k}: none yet`);
    let last = "";
    if (p && !p.running && p.started) last = `<br>Last update: ${p.ok ? "finished" : "stopped – " + (p.error || "")}`;
    box.innerHTML = `${line("exe")}<br>${line("apk")}${last}`;
    const running = !!(p && p.running) || st.busyPush;
    document.querySelectorAll("#build-dialog [data-t]").forEach((x) => { x.disabled = running; });
    if (g("build-cancel")) g("build-cancel").hidden = !(p && p.running);
    if (g("btn-build-update")) g("btn-build-update").textContent = running ? "Updating exe / apk…" : "Update exe / apk";
  }

  async function openDialog() {
    const d = dialog();
    g("build-msg").textContent = "";
    try { renderCurrent(await call("/api/build-progress")); } catch (e) { g("build-msg").textContent = e.message; }
    if (!d.open) d.showModal();
  }

  function showBox(p, text, ok) {
    let box = g("build-progress");
    if (!box) {
      box = document.createElement("div");
      box.id = "build-progress";
      box.style.cssText = "position:fixed;left:50%;bottom:78px;transform:translateX(-50%);z-index:9998;min-width:380px;max-width:92vw;padding:10px 14px;border-radius:8px;background:rgba(15,15,20,.95);border:1px solid #5dade2;color:#eee;font:13px/1.35 system-ui,sans-serif;box-shadow:0 6px 24px rgba(0,0,0,.5)";
      box.innerHTML = '<div id="build-progress-text"></div><div id="build-progress-sub" style="font-size:11px;opacity:.7;margin-top:2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis"></div><div style="margin-top:6px;height:8px;background:#333;border-radius:4px;overflow:hidden"><div id="build-progress-bar" style="height:100%;width:0;background:#5dade2;transition:width .6s"></div></div>';
      document.body.appendChild(box);
    }
    const pct = Math.max(0, Math.min(100, Number(p.percent) || 0));
    let line = text, sub = "";
    if (!line) {
      const stg = (p.stages || []).find((s) => s.key === p.current) || {};
      const idx = (p.stages || []).indexOf(stg) + 1;
      const eta = p.eta != null ? ` · ~${secs(p.eta)} left` : " · estimating…";
      line = `Updating ${(p.targets || []).map((t) => "syndicate." + t).join(" + ")}: ${pct.toFixed(0)}% · step ${idx}/${(p.stages || []).length} ${stg.label || ""} – ${stg.phase || "starting"}${eta} · ${secs(p.elapsed)} elapsed`;
      sub = stg.detail || "";
    }
    g("build-progress-text").textContent = line;
    g("build-progress-sub").textContent = sub;
    const bar = g("build-progress-bar");
    bar.style.width = `${p.running ? pct : (ok === false ? pct : 100)}%`;
    bar.style.background = ok === false ? "#c0392b" : (p.running ? "#5dade2" : "#2ecc71");
    box.style.display = "block";
    clearTimeout(box._hide);
    if (!p.running && ok !== undefined) box._hide = setTimeout(() => { box.style.display = "none"; }, ok === false ? 60000 : 30000);
  }

  function finishedText(p) {
    if (!p.ok) return `Exe/apk update stopped: ${p.error || "unknown error"} (old builds kept)`;
    const r = (p.result && p.result.targets) || {};
    const keys = Object.keys(r);
    if (!keys.length) return "Export reported success but no build\\syndicate.exe / .apk was promoted — check build\\export_*_studio.log.";
    const bad = keys.filter((t) => !(r[t].promoted && r[t].promoted.length) && !r[t].artifact);
    if (bad.length) return `Export did not replace build\\syndicate.${bad.join(" / syndicate.")} — see build\\ logs. Old builds kept.`;
    const parts = keys.map((t) => {
      const art = r[t].artifact;
      const when = art && art.when ? ` · ${art.when}` : "";
      return `syndicate.${t} ✓ (${secs(r[t].secs)}${when})`;
    });
    return `Done: ${parts.join(", ")} in build\\ – old copies kept as .bak_${p.stamp}. Total ${secs(p.elapsed)}.`;
  }

  function poll() {
    if (st.timer) return;
    const tick = async () => {
      try {
        const p = await call("/api/build-progress");
        renderCurrent(p);
        if (p.running) { st.sawRunning = true; showBox(p); return; }
        if (st.sawRunning && p.started) {
          clearInterval(st.timer); st.timer = null; st.sawRunning = false;
          const msg = finishedText(p);
          const ok = !!p.ok && !/did not replace|no build\\\\syndicate/.test(msg);
          showBox(Object.assign({}, p, { ok }), msg, ok);
          say(msg, ok);
          if (g("build-msg")) g("build-msg").textContent = msg;
        }
      } catch {}
    };
    st.sawRunning = false;
    st.timer = setInterval(tick, 2000);
    tick();
  }

  async function start(which) {
    const targets = which === "both" ? ["exe", "apk"] : [which];
    const pushFirst = !!(g("build-push") && g("build-push").checked);
    const msg = g("build-msg");
    try {
      const cur = await call("/api/build-progress");
      if (cur.running) { msg.textContent = "An update is already running – see the blue progress bar."; poll(); return; }
    } catch {}
    if (!confirm(`Rebuild ${targets.map((t) => "syndicate." + t).join(" + ")} from the live game folder${pushFirst ? " (Push all first)" : ""}?\nThis can take a long time (exe up to ~1 hour if lots of art changed). Studio stays usable.`)) return;
    st.busyPush = pushFirst;
    renderCurrent({});
    try {
      if (pushFirst) {
        const pushBtn = g("btn-push-all");
        if (!pushBtn || typeof pushBtn.onclick !== "function") throw new Error("Push all button not found.");
        if (pushBtn.disabled) throw new Error("Push all is already running – wait for it, then press Update again.");
        let before = null;
        try { before = (await call("/api/push-progress")).started || null; } catch {}
        msg.textContent = "Step 1: Push all (gold bar)…";
        await pushBtn.onclick();
        const pp = await call("/api/push-progress");
        if (!pp.started || pp.started === before || pp.running) throw new Error("Push all did not run (see the message bar). Export not started.");
      }
      msg.textContent = "Starting Godot export…";
      const res = await call("/api/build", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ targets, push: false }) });
      msg.textContent = "Export running – progress bar at the bottom. You can close this window.";
      if (res.progress) showBox(res.progress);
      poll();
    } catch (e) {
      msg.textContent = e.message || String(e);
      say(e.message || String(e));
    } finally {
      st.busyPush = false;
    }
  }

  async function resume() {
    try { const p = await call("/api/build-progress"); if (p.running) poll(); } catch {}
  }

  function boot() { addButton(); resume(); }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", boot); else boot();
  setTimeout(addButton, 1500);
})();
