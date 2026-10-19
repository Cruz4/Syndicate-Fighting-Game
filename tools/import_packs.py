"""
Normalize the extracted sprite packs into the Godot project  (importer v2).

  python import_packs.py [--only byte_brawler,nocturne] [--no-copy]

What it does per fighter
  1. Ground plane: every cel is shifted so its lowest solid row sits on y = 0 (origin 256,430).
  2. Anchor: every cel is centred on a shared body anchor, so clips do not slide when they swap.
     Loops use a constant offset; one-shots are pinned to the idle anchor at first/last cel.
  3. Scale: each fighter gets a `scale` so standing heights match the design table (HEIGHTS).
     Boxes in the JSON are already in world pixels (scaled); the view draws the texture at `scale`.
  4. Filler clips derived from the pack art (rotate / squash / retime): air_l/m/h/k, light_b/c,
     heavy_b, crouch_light, crouch_heavy, run, charge.
  5. Hit / hurt boxes are measured from the alpha channel of the final cels.

Output (inside game/):
  assets/fighters/<id>/<clip>/<NN>.png      512x512 RGBA cels, origin (256,430) = feet centre
  assets/fighters/<id>/fx/<name>/<NN>.png   effect cels
  data/fighters/<id>.json                   clips, ticks, boxes, normals, specials, style move
  data/roster.json
"""
import argparse, glob, json, os, re, shutil
import numpy as np
from PIL import Image

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
SRC = os.path.join(ROOT, "Characters", "Extracted")
GAME = os.path.join(ROOT, "game")
TWEEN = False     # optical-flow in-betweens fringe and double-expose; pack cels only
CANVAS = 512
OX, OY = 256, 430
ORIGIN = (OX, OY)
CORE_HALF = 60
FRONT_DX = 72
ALPHA_T = 40
MIN_ROW_PX = 6

PACKS = {
    "ByteBrawler_Complete_22_Action_SpritePack_v2": ("byte_brawler", "Byte Brawler"),
    "IronBastion_162_Separate_PNG_Frames_ONLY": ("iron_bastion", "Iron Bastion"),
    "SauceBoss_Complete_22_Action_SpritePack": ("sauce_boss", "Sauce Boss"),
    "Nocturne_Complete_22_Action_SpritePack": ("nocturne", "Nocturne"),
    "SilentVerse_22_Action_SpritePack": ("silent_verse", "Silent Verse"),
    "TidalCaptain_Complete_22_Action_SpritePack": ("tidal_captain", "Tidal Captain"),
    "CommodiousSpells_Complete_22_Action_SpritePack": ("commodious_spells", "Commodious Spells"),
}

# Every fighter locks to the same standing height (bible LOCKED_HEIGHT).
LOCKED_HEIGHT = 320
HEIGHTS = {
    "byte_brawler": LOCKED_HEIGHT, "iron_bastion": LOCKED_HEIGHT, "sauce_boss": LOCKED_HEIGHT,
    "nocturne": LOCKED_HEIGHT, "silent_verse": LOCKED_HEIGHT, "tidal_captain": LOCKED_HEIGHT,
    "commodious_spells": LOCKED_HEIGHT,
}

BASE_CLIPS = ["idle", "walk_forward", "walk_backward", "crouch", "jump", "dash", "light_quick",
              "heavy_normal", "low_sweep", "aerial_attack", "teleport", "counter_parry",
              "light_hit_reaction", "heavy_hit_reaction", "knockout"]

KIND = {
    "data_stream": "teleport", "mirror_step": "teleport", "shadow_step": "teleport",
    "mist_displace": "teleport", "smoke_screen": "teleport", "verse_shift": "teleport",
    "bubble_warp": "teleport", "iron_stand": "teleport", "double_take": "teleport",
    "web_dash": "dash", "platter_slide": "dash", "slide_deck": "dash", "shield_charge": "dash",
    "vanguard_strike": "dash", "low_stance": "dash",
    "console_parry": "parry", "identity_guard": "parry", "focus_guard": "parry", "order_up": "parry",
    "retro_uppercut": "rising", "crossfade_lift": "rising", "goth_uppercut": "rising",
    "rising_wave": "rising", "riot_uppercut": "rising", "acrobatic_flip": "rising",
    "vamp_kick": "divekick",
    "toy_toss": "projectile", "viral_upload": "projectile", "zen_palm": "projectile",
    "rune_palm": "projectile", "low_spikes": "projectile", "crimson_stage": "projectile",
    "heavy_market": "projectile", "tactical_stomp": "projectile", "the_yacht_party": "projectile",
    "neon_aquarium": "projectile", "the_trendsetter": "projectile",
    "kitchen_rise": "grab", "harpoon_hook": "grab", "the_feast": "grab",
    "rage_subgenre": "buff", "control_the_narrative": "buff", "bulletproof": "buff",
    "borrowed_face_activation": "buff", "borrowed_face_reversion": "none",
}

# Regular special command slots (used when the pack's own command is missing / too awkward).
CMD_POOL = ["236L", "236H", "214K", "214L", "236K", "214H"]
SUPER_CMDS = ["236236L", "214214L"]
FINISHER_CMD = "236236H"

# Y-button style move: ordered special clips chained together (each step needs the last to hit).
STYLE = {
    "byte_brawler": ("Pixel Storm", ["data_stream", "byte_kick", "retro_uppercut"]),
    "iron_bastion": ("Wrecking Rush", ["shield_charge", "basement_slam", "riot_uppercut"]),
    "sauce_boss": ("Chef's Special", ["platter_slide", "tenderizer", "cleaver_sweep"]),
    "nocturne": ("Crimson Waltz", ["shadow_step", "fang_slash", "goth_uppercut"]),
    "silent_verse": ("Verse Barrage", ["poetic_jab", "verse_shift", "acrobatic_flip"]),
    "tidal_captain": ("Anchors Aweigh", ["slide_deck", "anchor_kick", "rising_wave"]),
    "commodious_spells": ("Many Faces", ["mirror_step", "dread_lash", "crossfade_lift"]),
}

CHARGE_SRC = ["rage_subgenre", "bulletproof", "control_the_narrative", "borrowed_face_activation"]

LOOPS = {"idle", "walk_forward", "walk_backward", "run", "charge"}
FIRST_ONLY = {"dash", "teleport", "knockout", "air_l", "air_m", "air_h", "air_k"}


def snake(name):
    s = re.sub(r"(?<=[a-z0-9])(?=[A-Z])", "_", name)
    s = re.sub(r"(?<=[A-Z])(?=[A-Z][a-z])", "_", s)
    return s.lower().replace("__", "_")


def load_json(p):
    with open(p, "r", encoding="utf-8") as f:
        return json.load(f)


def natural_key(p):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", p)]


# ------------------------------------------------------------------------------------------
# image helpers
# ------------------------------------------------------------------------------------------
def alpha_of(im):
    return np.asarray(im)[:, :, 3] > ALPHA_T


def bottom_row(a):
    rows = np.nonzero(a.sum(axis=1) >= MIN_ROW_PX)[0]
    if len(rows) == 0:
        rows = np.nonzero(a.any(axis=1))[0]
    return int(rows.max()) if len(rows) else None


def top_row(a):
    rows = np.nonzero(a.sum(axis=1) >= MIN_ROW_PX)[0]
    if len(rows) == 0:
        rows = np.nonzero(a.any(axis=1))[0]
    return int(rows.min()) if len(rows) else None


def anchor_x(a):
    """Blend of feet centroid and body mass centroid (px, absolute)."""
    ys, xs = np.nonzero(a)
    if len(ys) == 0:
        return float(OX)
    bot = ys.max()
    m = ys > bot - 40
    feet = xs[m].mean() if m.any() else xs.mean()
    return 0.5 * feet + 0.5 * xs.mean()


def translate(im, dx, dy):
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.paste(im, (int(dx), int(dy)))
    return out


def affine(im, rot_cw=0.0, sx=1.0, sy=1.0, tx=0.0, ty=0.0, pivot=(OX, OY)):
    """Rotate (clockwise degrees, y-down image), scale about the pivot, then translate."""
    p = im.convert("RGBa")
    if sx != 1.0 or sy != 1.0:
        px, py = pivot
        p = p.transform(p.size, Image.AFFINE, (1.0 / sx, 0, px - px / sx, 0, 1.0 / sy, py - py / sy),
                        resample=Image.BICUBIC)
    if rot_cw:
        p = p.rotate(-rot_cw, resample=Image.BICUBIC, center=pivot)
    out = p.convert("RGBA")
    if tx or ty:
        out = translate(out, tx, ty)
    return out


def box_of(dx, up, mask):
    if not mask.any():
        return None
    return [int(dx[mask].min()), int(up[mask].min()), int(dx[mask].max()), int(up[mask].max())]


def measure(im, scale, idle_top_w):
    a = alpha_of(im)
    if not a.any():
        return None
    ys, xs = np.nonzero(a)
    dx = (xs - OX) * scale
    up = (OY - ys) * scale
    allm = np.ones_like(dx, dtype=bool)
    return {
        "bbox": box_of(dx, up, allm),
        "core": box_of(dx, up, np.abs(dx) <= CORE_HALF),
        "front": box_of(dx, up, dx >= FRONT_DX),
        "top": box_of(dx, up, up > idle_top_w + 4),
    }


# ------------------------------------------------------------------------------------------
# pack reading
# ------------------------------------------------------------------------------------------
def ticks_from_clip(c, n):
    if c.get("cel_duration_ticks"):
        return [int(t) for t in c["cel_duration_ticks"]]
    if c.get("frame_durations_ms"):
        return [max(1, round(ms * 60 / 1000)) for ms in c["frame_durations_ms"]]
    fps = c.get("suggested_fps") or 12
    t = max(1, round(60 / fps))
    return [t] * n


def default_ticks(name, n):
    if name == "idle":
        return [8] * n
    if name.startswith("walk"):
        return [5] * n
    return [3] * (n - 1) + [8]


def collect_clips(pack_dir):
    cj = None
    for p in glob.glob(os.path.join(pack_dir, "**", "character.json"), recursive=True):
        cj = p
        break
    clips = []
    meta = {}
    if cj:
        base = os.path.dirname(cj)
        j = load_json(cj)
        meta = {k: j.get(k) for k in ("name", "character", "identity", "appearance", "archetype", "stats")}
        for c in j["clips"]:
            frames = [os.path.join(base, f.replace("/", os.sep)) for f in c["frames"]]
            frames = [f for f in frames if os.path.exists(f)]
            if not frames:
                continue
            clips.append({
                "action": c["action"], "frames": frames, "ticks": ticks_from_clip(c, len(frames)),
                "loop": bool(c.get("loop")), "desc": c.get("description", ""),
                "cmd": c.get("command", ""), "timing": c.get("gameplay_timing_proposal"),
            })
        meta["_base"] = base
    else:
        base = os.path.join(pack_dir, os.path.basename(pack_dir))
        if not os.path.isdir(base):
            base = pack_dir
        groups, order = {}, []
        for folder in sorted(os.listdir(base)):
            fp = os.path.join(base, folder)
            if not os.path.isdir(fp):
                continue
            for f in sorted(glob.glob(os.path.join(fp, "**", "*.png"), recursive=True), key=natural_key):
                m = re.match(r".*?_([A-Za-z]+)_(\d+)\.png$", os.path.basename(f))
                if not m:
                    continue
                act = m.group(1)
                if act not in groups:
                    groups[act] = []
                    order.append(act)
                groups[act].append(f)
        for act in order:
            fr = groups[act]
            clips.append({"action": act, "frames": fr, "ticks": default_ticks(snake(act), len(fr)),
                          "loop": act in ("Idle", "WalkForward", "WalkBackward"), "desc": "", "cmd": "",
                          "timing": None})
        meta["_base"] = base
    return meta, clips


# ------------------------------------------------------------------------------------------
# normalisation
# ------------------------------------------------------------------------------------------
def align_clip(name, imgs, base_bottom, target_anchor=OX, first_only=False, loop=False):
    """Snap feet to ground and pin the horizontal anchor.  Returns new images."""
    arrs = [alpha_of(im) for im in imgs]
    bots = [bottom_row(a) for a in arrs]
    ancs = [anchor_x(a) for a in arrs]
    n = len(imgs)
    dxs = [0.0] * n
    if loop:
        off = target_anchor - float(np.median(ancs))
        dxs = [off] * n
    elif first_only or n == 1:
        off = target_anchor - ancs[0]
        dxs = [off] * n
    else:
        o0 = target_anchor - ancs[0]
        o1 = target_anchor - ancs[-1]
        dxs = [o0 + (o1 - o0) * i / (n - 1) for i in range(n)]
    out = []
    for i, im in enumerate(imgs):
        b = bots[i]
        if b is None:
            out.append(im)
            continue
        dy = OY - b
        if abs(dy) > 160:                       # stray pixels - fall back to the idle baseline
            dy = OY - base_bottom
        dx = max(-110.0, min(110.0, dxs[i]))
        out.append(translate(im, round(dx), dy))
    return out


def pick(clips, *names):
    for n in names:
        if n in clips:
            return n
    return None


def derive(proc, ticks, base_top_tex, fid=None):
    """Return {name: (imgs, ticks, loop)} of filler clips generated from the processed base clips."""
    out = {}
    hip = (OX, int(OY - 0.45 * base_top_tex))
    feet = (OX, OY)

    def smear_cels(res):
        """Blend a faded copy of the previous cel behind each cel (motion smear)."""
        out_l = [res[0]]
        for i in range(1, len(res)):
            g = res[i - 1].copy()
            a = np.asarray(g).copy()
            a[:, :, 3] = (a[:, :, 3] * 0.38).astype(np.uint8)
            ghost = Image.fromarray(a, "RGBA")
            out_l.append(Image.alpha_composite(ghost, res[i]))
        return out_l

    def mk(name, src, cels, rot=0.0, sx=1.0, sy=1.0, tx=0.0, ty=0.0, tmul=1.0, pivot=None, loop=False,
           tmin=1, smear=False):
        if src is None or src not in proc:
            return
        imgs = proc[src]
        tk = list(ticks[src])
        idx = cels if cels is not None else list(range(len(imgs)))
        sel = [imgs[i] for i in idx if i < len(imgs)]
        stk = [max(tmin, int(round(tk[i] * tmul))) for i in idx if i < len(imgs)]
        if not sel:
            return
        piv = pivot or (feet if (sy != 1.0 and rot == 0.0) else hip)
        res = [affine(im, rot, sx, sy, tx, ty, piv) for im in sel]
        out[name] = (res, stk, loop)

    lq = pick(proc, "light_quick")
    hv = pick(proc, "heavy_normal")
    sw = pick(proc, "low_sweep")
    aa = pick(proc, "aerial_attack")
    wf = pick(proc, "walk_forward", "idle")

    # Unique family poses — never copy another button's punch (that caused the same-jab bug).
    if lq:
        mk("light_b", lq, None, rot=-11, sx=1.04, sy=0.97, tx=18, ty=-2)
        mk("light_c", lq, None, rot=14, sx=1.02, sy=0.95, tx=10, ty=-8)
        mk("elbow", lq, None, rot=-16, sx=0.98, sy=1.06, tx=8, ty=-18)
        mk("crouch_light", lq, None, rot=6, sx=1.06, sy=0.86, tx=14, ty=4)
        mk("air_l", lq, None, rot=10, sx=1.03, sy=0.98, tx=12, ty=-6)
    if hv:
        mk("heavy_b", hv, None, rot=16, sx=1.08, sy=0.92, tx=28, ty=-8)
        mk("crouch_heavy", hv, None, rot=-10, sx=1.08, sy=0.84, tx=24, ty=4)
        mk("air_m", hv, None, rot=-8, sx=1.05, sy=0.96, tx=18, ty=-4)
    src_air = aa or lq
    if src_air:
        mk("air_h", src_air, None, rot=17, sx=1.08, sy=0.90, tx=26, ty=-10)
        mk("air_k", src_air, None, rot=-20, sx=1.06, sy=0.88, tx=16, ty=12)
    if "low_sweep" not in proc and "low_sweep" not in out and (sw or hv):
        mk("low_sweep", sw or hv, None, rot=4, sx=1.16, sy=0.80, tx=22, ty=8)
    # run is the walk cycle played faster in-game — do not tilt the whole body (looks frozen / off-balance)
    if wf:
        out["run"] = (list(proc[wf]), [max(2, int(round(t * 0.7))) for t in ticks[wf]], True)

    # charge / power-up loop
    cs = pick(proc, *CHARGE_SRC)
    if cs and len(proc[cs]) >= 4:
        imgs = proc[cs]
        sel = imgs[1:min(len(imgs), 7)]
        out["charge"] = (list(sel), [4] * len(sel), True)
    elif "crouch" in proc:
        last = proc["crouch"][-1]
        frames, tk = [], []
        for i, (sy, jx) in enumerate([(1.0, 0), (0.97, -2), (0.94, 2), (0.97, -2), (1.0, 2), (0.97, 0)]):
            frames.append(affine(last, 0.0, 1.0, sy, jx, 0, feet))
            tk.append(3)
        out["charge"] = (frames, tk, True)
    return out


def _premul(im):
    a = np.asarray(im).astype(np.float32)
    al = a[:, :, 3:4] / 255.0
    return np.concatenate([a[:, :, :3] * al, a[:, :, 3:4]], axis=2)


def _unpremul(p):
    al = np.clip(p[:, :, 3:4], 0, 255) / 255.0
    rgb = np.where(al > 1e-3, p[:, :, :3] / np.maximum(al, 1e-3), 0)
    return Image.fromarray(np.concatenate([np.clip(rgb, 0, 255), np.clip(p[:, :, 3:4], 0, 255)], axis=2).astype(np.uint8), "RGBA")


def tween(a_im, b_im):
    """Motion-compensated middle cel between two RGBA cels (Farneback flow both ways, warp, blend)."""
    import cv2
    pa, pb = _premul(a_im), _premul(b_im)

    def gray(p):
        al = p[:, :, 3] / 255.0
        g = (0.299 * p[:, :, 0] + 0.587 * p[:, :, 1] + 0.114 * p[:, :, 2]) + 96.0 * (1.0 - al)
        return np.clip(g, 0, 255).astype(np.uint8)

    ga, gb = gray(pa), gray(pb)
    fab = cv2.calcOpticalFlowFarneback(ga, gb, None, 0.5, 4, 25, 4, 7, 1.5, 0)
    fba = cv2.calcOpticalFlowFarneback(gb, ga, None, 0.5, 4, 25, 4, 7, 1.5, 0)
    h, w = ga.shape
    xs, ys = np.meshgrid(np.arange(w, dtype=np.float32), np.arange(h, dtype=np.float32))
    wa = cv2.remap(pa, xs - 0.5 * fab[:, :, 0], ys - 0.5 * fab[:, :, 1], cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
    wb = cv2.remap(pb, xs - 0.5 * fba[:, :, 0], ys - 0.5 * fba[:, :, 1], cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
    return _unpremul(0.5 * wa + 0.5 * wb)


def inbetween(imgs, tk, loop):
    """Insert a tweened cel after every cel that lasts >= 2 ticks (timing is unchanged)."""
    n = len(imgs)
    if n < 2:
        return imgs, tk
    out_i, out_t = [], []
    last = n if loop else n - 1
    for i in range(n):
        t = int(tk[i])
        if i < last and t >= 2:
            out_i.append(imgs[i])
            out_t.append((t + 1) // 2)
            out_i.append(tween(imgs[i], imgs[(i + 1) % n]))
            out_t.append(t // 2)
        else:
            out_i.append(imgs[i])
            out_t.append(t)
    return out_i, out_t


def peak_active(boxes, ref):
    reach = []
    for b in boxes:
        r = 0
        if b:
            if b["front"]:
                r = max(r, b["front"][2] - FRONT_DX)
            if b["top"]:
                r = max(r, (b["top"][3] - ref) + 40)
        reach.append(r)
    mx = max(reach) if reach else 0
    if mx <= 0:
        return None
    peak = reach.index(mx)
    lo = hi = peak
    while lo - 1 >= 0 and reach[lo - 1] >= 0.82 * mx and hi - lo < 2:
        lo -= 1
    while hi + 1 < len(reach) and reach[hi + 1] >= 0.82 * mx and hi - lo < 2:
        hi += 1
    return lo, hi


def clampi(v, lo, hi):
    return max(lo, min(hi, int(v)))


def build_fighter(pack_dir, fid, display, copy=True):
    meta, clips = collect_clips(pack_dir)
    named = [(snake(c["action"]), c) for c in clips]
    raw = {}
    ticks = {}
    loops = {}
    for name, c in named:
        raw[name] = [Image.open(f).convert("RGBA") for f in c["frames"]]
        ticks[name] = list(c["ticks"])
        loops[name] = bool(c["loop"])

    # ---- base measurements from idle ------------------------------------------------------
    idle = raw["idle"]
    base_bottom = int(np.median([bottom_row(alpha_of(im)) for im in idle]))
    proc = {}
    for name in raw:
        k = KIND.get(name)
        first_only = name in FIRST_ONLY or k in ("dash", "teleport")
        proc[name] = align_clip(name, raw[name], base_bottom, OX, first_only, name in LOOPS)
    idle_tops = [OY - top_row(alpha_of(im)) for im in proc["idle"]]
    top_tex = float(np.median(idle_tops))
    target = float(HEIGHTS.get(fid, LOCKED_HEIGHT))
    scale = max(0.55, min(2.15, target / max(top_tex, 8.0)))
    idle_top_w = float(LOCKED_HEIGHT)

    # ---- derived filler clips -------------------------------------------------------------
    derived = derive(proc, ticks, top_tex, fid)
    for name, (imgs, tk, loop) in derived.items():
        if name == "charge" and not any(n in proc for n in CHARGE_SRC):
            pass
        fo = name in FIRST_ONLY
        proc[name] = align_clip(name, imgs, base_bottom, OX, fo or name == "charge", loop)
        ticks[name] = tk
        loops[name] = loop

    # ---- in-between cels: double the drawings of every clip (timing unchanged) ----------------
    SKIP_TWEEN = {"idle", "walk_forward", "walk_backward", "run", "charge", "crouch", "knockout",
                  "dash", "jump", "light_hit_reaction", "heavy_hit_reaction", "counter_parry"}
    if TWEEN:
        for name in list(proc.keys()):
            if name in SKIP_TWEEN:
                continue
            proc[name], ticks[name] = inbetween(proc[name], ticks[name], bool(loops.get(name, False)))

    # ---- write cels, measure boxes ---------------------------------------------------------
    out_assets = os.path.join(GAME, "assets", "fighters", fid)
    if copy and os.path.isdir(out_assets):
        shutil.rmtree(out_assets)
    result = {"id": fid, "name": display, "identity": meta.get("identity"), "archetype": meta.get("archetype"),
              "appearance": meta.get("appearance"), "stats": meta.get("stats") or {},
              "canvas": [CANVAS, CANVAS], "origin": list(ORIGIN), "scale": round(scale, 4),
              "idle_top": int(round(idle_top_w)), "clips": {}, "specials": [], "normals": {}}
    descs = {n: c["desc"] for n, c in named}
    for name, imgs in proc.items():
        frames_rel, boxes = [], []
        for i, im in enumerate(imgs):
            rel = f"assets/fighters/{fid}/{name}/{i:02d}.png"
            if copy:
                dst = os.path.join(GAME, rel.replace("/", os.sep))
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                im.save(dst)
            frames_rel.append(f"res://{rel}")
            boxes.append(measure(im, scale, idle_top_w))
        tk = [int(t) for t in ticks[name]]
        result["clips"][name] = {"frames": frames_rel, "ticks": tk, "loop": bool(loops[name]),
                                 "total": int(sum(tk)), "boxes": boxes, "desc": descs.get(name, "")}
    cl = result["clips"]
    ref = idle_top_w

    # ---- normals ---------------------------------------------------------------------------
    # caps: (startup lo/hi, active lo/hi, recovery lo/hi)
    CAP = {
        "L": ((3, 6), (2, 4), (8, 12)), "K": ((6, 9), (3, 5), (11, 16)), "H": ((9, 13), (3, 6), (13, 19)),
        "M": ((6, 9), (4, 8), (12, 18)),
    }

    def normal(slot, clip, level, air, tier):
        if clip not in cl:
            return
        c = cl[clip]
        pk = peak_active(c["boxes"], ref)
        if pk is None:
            pk = (len(c["ticks"]) // 2, len(c["ticks"]) // 2)
        su = sum(c["ticks"][:pk[0]])
        ac = sum(c["ticks"][pk[0]:pk[1] + 1])
        rc = sum(c["ticks"][pk[1] + 1:])
        (s0, s1), (a0, a1), (r0, r1) = CAP[tier]
        su, ac, rc = clampi(su, s0, s1), clampi(ac, a0, a1), clampi(rc, r0, r1)
        if air:
            ac = max(ac, 9)
        result["normals"][slot] = {"clip": clip, "startup": su, "active": ac, "recovery": rc, "level": level,
                                   "air": air, "cels": [pk[0], pk[1]], "tier": tier}

    normal("5L", "light_quick", "mid", False, "L")
    normal("5L2", "light_b", "mid", False, "L")
    normal("5L3", "light_c", "mid", False, "K")
    normal("5K", "heavy_b", "mid", False, "K")
    normal("5H", "heavy_normal", "mid", False, "H")
    normal("2L", "crouch_light", "low", False, "L")
    normal("2K", "low_sweep", "low", False, "K")
    normal("2H", "crouch_heavy", "mid", False, "H")
    normal("jL", "air_l", "high", True, "L")
    normal("jM", "air_m", "high", True, "M")
    normal("jH", "air_h", "high", True, "H")
    normal("jK", "air_k", "high", True, "K")

    # ---- specials --------------------------------------------------------------------------
    extra = [(n, c) for n, c in named if n not in BASE_CLIPS]
    fin = extra[-1] if extra else None
    rest = extra[:-1]
    supers_c = [x for x in rest if not x[0].endswith("reversion")][-2:]
    super_names = {x[0] for x in supers_c}
    regular = [x for x in rest if x[0] not in super_names and not x[0].endswith("reversion")]
    used = set()
    rc_i = 0

    def good_cmd(cmd):
        digits = re.sub(r"[^0-9]", "", cmd)
        return 1 <= len(digits) <= 3 and cmd[-1:] in "LMHK"

    def add_special(n, c, tier, cmd):
        nonlocal rc_i
        clip = cl[n]
        kind = KIND.get(n, "strike")
        pack_cmd = (c.get("cmd") or "").strip()
        air_only = False
        if pack_cmd.lower().startswith("air"):
            air_only = True
            pack_cmd = pack_cmd[3:].strip()
        if tier == "regular":
            use = pack_cmd if (good_cmd(pack_cmd) and pack_cmd not in used) else ""
            if not use:
                while rc_i < len(CMD_POOL) and CMD_POOL[rc_i] in used:
                    rc_i += 1
                use = CMD_POOL[min(rc_i, len(CMD_POOL) - 1)]
            if kind == "rising" and "623H" not in used:
                use = "623H"
            used.add(use)
            cmd = use
        total = clip["total"]
        t = c.get("timing")
        if t:
            su, ac, rcv = int(t["startup"]), int(t["active"]), int(t["recovery"])
        else:
            su = max(4, int(total * (0.35 if tier == "regular" else 0.5)))
            ac = 0 if kind in ("teleport", "buff", "parry") else max(4, int(total * 0.18))
            rcv = max(8, total - su - ac)
        tele_at = su
        if kind == "teleport":
            tele_at = max(3, su)
            su = tele_at + 2
            ac = 7
            rcv = max(rcv, 12)
        elif kind == "dash" and ac <= 0:
            ac = 9
        elif kind not in ("buff", "parry", "none") and ac <= 0:
            ac = 6
        if kind == "parry" and ac <= 0:
            ac = 14
        if tier == "regular":
            su = min(su, 18)
        result["specials"].append({
            "clip": n, "name": re.sub(r"(?<!^)(?=[A-Z])", " ", c["action"]), "command": cmd, "tier": tier,
            "startup": su, "active": ac, "recovery": rcv, "kind": kind, "air_only": air_only,
            "tele_at": tele_at, "timing_from_pack": bool(t),
        })

    for n, c in regular:
        add_special(n, c, "regular", "236L")
    for i, (n, c) in enumerate(supers_c):
        add_special(n, c, "super", SUPER_CMDS[min(i, 1)])
    if fin:
        add_special(fin[0], fin[1], "finisher", FINISHER_CMD)

    # ---- Y style move ----------------------------------------------------------------------
    st = STYLE.get(fid)
    if st:
        steps = [s for s in st[1] if any(x["clip"] == s for x in result["specials"])]
        result["style"] = {"name": st[0], "steps": steps, "cost": 500}

    # ---- effects ---------------------------------------------------------------------------
    fx = {}
    efx = os.path.join(meta.get("_base", pack_dir), "effects")
    if os.path.isdir(efx):
        for ed in sorted(os.listdir(efx)):
            fdir = os.path.join(efx, ed, "frames")
            if not os.path.isdir(fdir):
                continue
            files = sorted(glob.glob(os.path.join(fdir, "*.png")), key=natural_key)
            rels = []
            for i, f in enumerate(files):
                rel = f"assets/fighters/{fid}/fx/{snake(ed)}/{i:02d}.png"
                dst = os.path.join(GAME, rel.replace("/", os.sep))
                if copy:
                    os.makedirs(os.path.dirname(dst), exist_ok=True)
                    shutil.copyfile(f, dst)
                rels.append(f"res://{rel}")
            fx[snake(ed)] = {"frames": rels, "ticks": 3}
    result["fx"] = fx
    return result


def blueprint_stats():
    p = os.path.join(ROOT, "updated-character_roster_blueprint.md")
    out = {}
    if not os.path.exists(p):
        return out
    txt = open(p, "r", encoding="utf-8", errors="replace").read()
    for m in re.finditer(r"Fictional Identity Name:\*\*\s*([^\n*]+).*?Stats:\*\*\s*STR:\s*(\d)\s*\|\s*SPD:\s*(\d)\s*\|\s*DEF:\s*(\d)\s*\|\s*TECH:\s*(\d)",
                         txt, re.S):
        out[m.group(1).strip().upper()] = {"STR": int(m.group(2)), "SPD": int(m.group(3)),
                                           "DEF": int(m.group(4)), "TECH": int(m.group(5))}
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--no-copy", action="store_true")
    ap.add_argument("--tween", action="store_true", help="optical-flow fades (off; they look hazy)")
    args = ap.parse_args()
    global TWEEN
    TWEEN = bool(args.tween)
    only = set(x for x in args.only.split(",") if x)
    os.makedirs(os.path.join(GAME, "data", "fighters"), exist_ok=True)
    roster = []
    bp = blueprint_stats()
    for pack, (fid, display) in PACKS.items():
        if only and fid not in only:
            continue
        pd = os.path.join(SRC, pack)
        if not os.path.isdir(pd):
            print("missing", pd)
            continue
        print("importing", fid, "...", flush=True)
        r = build_fighter(pd, fid, display, copy=not args.no_copy)
        if not r.get("stats"):
            r["stats"] = bp.get(display.upper(), {"STR": 3, "SPD": 3, "DEF": 3, "TECH": 3})
        with open(os.path.join(GAME, "data", "fighters", fid + ".json"), "w", encoding="utf-8") as f:
            json.dump(r, f, indent=1)
        roster.append({"id": fid, "name": display, "archetype": r.get("archetype"), "stats": r.get("stats"),
                       "clips": len(r["clips"]), "specials": len(r["specials"]), "fx": len(r["fx"])})
        print(f"   scale={r['scale']} top={r['idle_top']} clips={len(r['clips'])} "
              f"specials={[(s['clip'], s['command'], s['kind']) for s in r['specials']]}")
    roster_path = os.path.join(GAME, "data", "roster.json")
    if os.path.isfile(roster_path):
        old = load_json(roster_path)
        by_id = {r["id"]: r for r in old}
        for r in roster:
            by_id[r["id"]] = r
        merged = []
        seen = set()
        for r in old:
            merged.append(by_id[r["id"]])
            seen.add(r["id"])
        for r in roster:
            if r["id"] not in seen:
                merged.append(r)
        roster = merged
    with open(roster_path, "w", encoding="utf-8") as f:
        json.dump(roster, f, indent=1)


if __name__ == "__main__":
    main()
