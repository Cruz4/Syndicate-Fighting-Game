/* Review tab. Reads the live game catalog. It does not push, save, or edit. */
(function () {
  const TOKEN_KEY = "syndicate_studio_token";
  const SIX = ["byte_brawler", "algorithm", "silent_verse", "commodious_spells", "ill_mask", "ill_mask_fire"];
  const pane = document.getElementById("review-pane");
  const openBtn = document.getElementById("btn-review");
  if (!pane || !openBtn) return;

  function token() {
    return localStorage.getItem(TOKEN_KEY) || "";
  }
  function withToken(url) {
    const t = token();
    if (!t) return url;
    return url + (url.includes("?") ? "&" : "?") + "token=" + encodeURIComponent(t);
  }
  async function api(path) {
    const res = await fetch(withToken(path), {
      headers: { Authorization: "Bearer " + token(), "X-Studio-Token": token() },
      cache: "no-store",
    });
    if (!res.ok) throw new Error(path);
    return res.json();
  }

  let timer = 0;
  let frames = [];

  function close() {
    pane.hidden = true;
    window.clearInterval(timer);
    frames = [];
  }

  async function clipFrames(fid, id, kind) {
    try {
      const data = await api(`/api/clip/${fid}/${id}?kind=${kind}`);
      return (data.frames || []).map((fr) => fr.url).filter(Boolean);
    } catch {
      return [];
    }
  }

  async function open() {
    pane.hidden = false;
    const host = document.getElementById("review-body");
    host.innerHTML = "<p class='review-note'>Loading the live game list…</p>";
    let catalog;
    try {
      catalog = await api("/api/catalog");
    } catch (err) {
      host.innerHTML = "<p class='review-note'>Studio has to be unlocked before Review can read the game.</p>";
      return;
    }
    const named = Object.fromEntries((catalog.fighters || []).map((f) => [f.id, f.name || f.id]));
    host.innerHTML = "";
    const note = document.createElement("p");
    note.className = "review-note";
    note.textContent = "Review only. Names and timings come from the game. Use Moves, Edit, and Cels to change a drawing, then Push. This tab does not write.";
    host.appendChild(note);
    for (const fid of SIX) {
      let full;
      try {
        full = await api(`/api/fighter/${fid}`);
      } catch {
        continue;
      }
      const slots = [];
      for (const g of full.groups || []) for (const s of g.slots || []) slots.push(s);
      const byId = Object.fromEntries(slots.map((s) => [s.id, s]));
      const bodies = slots.filter((s) => s.kind !== "fx" && ["regular", "super", "finisher", "screen"].includes(s.tier));
      const sec = document.createElement("section");
      sec.innerHTML = `<h2>${named[fid] || full.name || fid}</h2>`;
      for (const body of bodies) {
        const fxId = byId[body.id + "_plate"] ? body.id + "_plate" : (byId[body.id + "_sig"] ? body.id + "_sig" : "");
        const fxKind = fxId.endsWith("_plate") || fxId.endsWith("_sig") ? "fx" : "clip";
        const pair = document.createElement("article");
        pair.className = "review-pair";
        const tag = body.tier === "regular" ? "signature" : "plate";
        pair.innerHTML = `<header><strong>${body.label || body.id}</strong><span>${body.command || ""} · ${body.tier}</span></header><div class="review-cols"><figure><figcaption>Body · ${body.cels || 0}</figcaption><img alt=""></figure><figure><figcaption>${fxId ? tag : "no effect yet"}</figcaption><img alt=""></figure></div>`;
        sec.appendChild(pair);
        const imgs = pair.querySelectorAll("img");
        const bodyUrls = await clipFrames(fid, body.id, "clip");
        const fxUrls = fxId ? await clipFrames(fid, fxId, "fx") : [];
        frames.push({ img: imgs[0], urls: bodyUrls, i: 0 });
        frames.push({ img: imgs[1], urls: fxUrls, i: 0 });
      }
      host.appendChild(sec);
    }
    window.clearInterval(timer);
    timer = window.setInterval(() => {
      for (const fr of frames) {
        if (!fr.urls.length || !fr.img) continue;
        fr.i = (fr.i + 1) % fr.urls.length;
        fr.img.src = withToken(fr.urls[fr.i]);
      }
    }, 120);
    for (const fr of frames) {
      if (fr.urls.length) fr.img.src = withToken(fr.urls[0]);
    }
  }

  openBtn.addEventListener("click", () => {
    if (pane.hidden) open();
    else close();
  });
  document.getElementById("review-close")?.addEventListener("click", close);
})();
