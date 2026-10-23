"""Key generated idle portraits onto 512 canvases and write fighter JSON for the 13 pack-less roster slots."""
import json, os, shutil
import numpy as np
from PIL import Image

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
ASSETS = os.path.join(r"C:\Users\jcruz\.cursor\projects\g-Reverse-Engine-Anything-Syndicate-Fighting-Game", "assets")
GAME = os.path.join(ROOT, "game")
OX, OY, CANVAS = 256, 430, 512

NEW = [
    dict(id="mudjaw", name="Mudjaw", STR=4, SPD=3, DEF=2, TECH=3, h=328, arch="Dirty Fighting / Bruiser",
         style=("Swamp Frenzy", ["gator_crawl", "mud_slap", "rising_sickle"]),
         moves=[
            ("Mud Slap", "mud_slap", "236L", "strike"), ("Gator Crawl", "gator_crawl", "66M", "dash"),
            ("Heavy Boot", "heavy_boot", "236H", "strike"), ("Rising Sickle", "rising_sickle", "623H", "rising"),
            ("Swamp Warp", "swamp_warp", "22M", "teleport"), ("Voodoo Counter", "voodoo_counter", "214M", "parry"),
            ("The Tunnel Vision", "the_tunnel_vision", "236236L", "dash", "super"),
            ("Bompano Blast", "bompano_blast", "214214L", "projectile", "super"),
            ("The Everglades", "the_everglades", "236236H", "strike", "finisher")]),
    dict(id="chrome_fang", name="Chrome Fang", STR=4, SPD=3, DEF=3, TECH=3, h=330, arch="Mid-Range Sentinel",
         style=("Cold Edge", ["blade_slice", "cyber_drift", "sky_slice"]),
         moves=[
            ("Blade Slice", "blade_slice", "236L", "strike"), ("Low Caliber", "low_caliber", "214K", "strike"),
            ("Chrome Hook", "chrome_hook", "236H", "grab"), ("Sky Slice", "sky_slice", "623H", "rising"),
            ("Cyber Drift", "cyber_drift", "22M", "teleport"), ("Shield Module", "shield_module", "214M", "parry"),
            ("No Heart", "no_heart", "236236L", "buff", "super"),
            ("The Slaughter", "the_slaughter", "214214L", "projectile", "super"),
            ("The Core Dump", "the_core_dump", "236236H", "strike", "finisher")]),
    dict(id="ampstorm", name="Ampstorm", STR=3, SPD=3, DEF=2, TECH=5, h=322, arch="Freestyle Combo / Stance",
         style=("Amp Stack", ["cord_whip", "stage_dive", "amplifier_rise"]),
         moves=[
            ("Cord Whip", "cord_whip", "236L", "strike"), ("Stage Dive", "stage_dive", "236K", "divekick"),
            ("Guitar Sweep", "guitar_sweep", "214K", "strike"), ("Amplifier Rise", "amplifier_rise", "623H", "rising"),
            ("Mixtape Teleport", "mixtape_teleport", "22M", "teleport"), ("Feedback Loop", "feedback_loop", "214M", "parry"),
            ("The Carter", "the_carter", "236236L", "strike", "super"),
            ("Fireman", "fireman", "214214L", "projectile", "super"),
            ("Meteor Encore", "meteor_encore", "236236H", "strike", "finisher")]),
    dict(id="gold_jackal", name="Gold Jackal", STR=5, SPD=1, DEF=4, TECH=4, h=348, arch="Luxury Juggernaut",
         style=("Gold Rush", ["the_executive", "cane_sweep", "maybach_rise"]),
         moves=[
            ("Cigar Flick", "cigar_flick", "236L", "projectile"), ("The Executive", "the_executive", "66M", "dash"),
            ("Cane Sweep", "cane_sweep", "214K", "strike"), ("Maybach Rise", "maybach_rise", "623H", "rising"),
            ("Smoke Illusion", "smoke_illusion", "22M", "teleport"), ("Rich Guard", "rich_guard", "214M", "parry"),
            ("The Port of Miami", "the_port_of_miami", "236236L", "projectile", "super"),
            ("Rich Forever", "rich_forever", "214214L", "projectile", "super"),
            ("The Mastermind", "the_mastermind", "236236H", "strike", "finisher")]),
    dict(id="redline", name="Redline", STR=3, SPD=5, DEF=2, TECH=4, h=318, arch="High-Speed Rekka",
         style=("Nitro Chain", ["racer_jab", "nitro_dash", "exhaust_rise"]),
         moves=[
            ("Racer Jab", "racer_jab", "236L", "strike"), ("Low Engine", "low_engine", "214K", "dash"),
            ("Bike Hop", "bike_hop", "236K", "divekick"), ("Exhaust Rise", "exhaust_rise", "623H", "rising"),
            ("Nitro Dash", "nitro_dash", "22M", "teleport"), ("Clutch Counter", "clutch_counter", "214M", "parry"),
            ("The Top", "the_top", "236236L", "dash", "super"),
            ("Unstoppable Run", "unstoppable_run", "214214L", "buff", "super"),
            ("The Arena Tour", "the_arena_tour", "236236H", "strike", "finisher")]),
    dict(id="pink_noir", name="Pink Noir", STR=2, SPD=5, DEF=2, TECH=4, h=320, arch="Agility / Feint Master",
         style=("Showstopper", ["cane_spin", "slide_step", "broadway_rise"]),
         moves=[
            ("Cane Spin", "cane_spin", "236L", "strike"), ("Slide Step", "slide_step", "66M", "dash"),
            ("Hat Throw", "hat_throw", "236H", "projectile"), ("Broadway Rise", "broadway_rise", "623H", "rising"),
            ("Spotlight Warp", "spotlight_warp", "22M", "teleport"), ("Tip Tap", "tip_tap", "214K", "strike"),
            ("The Big Stage", "the_big_stage", "236236L", "projectile", "super"),
            ("Curtain Call", "curtain_call", "214214L", "dash", "super"),
            ("The Final Act", "the_final_act", "236236H", "strike", "finisher")]),
    dict(id="candy_crash", name="Candy Crash", STR=2, SPD=5, DEF=2, TECH=4, h=314, arch="Hyper-Aggressive Speedster",
         style=("Hype Cycle", ["skate_slap", "grind_slide", "neon_rise"]),
         moves=[
            ("Skate Slap", "skate_slap", "236L", "strike"), ("Grind Slide", "grind_slide", "66M", "dash"),
            ("Flip Trick", "flip_trick", "236K", "divekick"), ("Neon Rise", "neon_rise", "623H", "rising"),
            ("Glitch Warp", "glitch_warp", "22M", "teleport"), ("Spray Blind", "spray_blind", "214L", "projectile"),
            ("Gucci Gang", "gucci_gang", "236236L", "projectile", "super"),
            ("The Hype Train", "the_hype_train", "214214L", "dash", "super"),
            ("The Viral Drop", "the_viral_drop", "236236H", "strike", "finisher")]),
    dict(id="bass_knuckle", name="Bass Knuckle", STR=3, SPD=4, DEF=3, TECH=3, h=324, arch="Mid-Range Space Controller",
         style=("EQ Drop", ["cord_lash", "bass_sweep", "drill_rise"]),
         moves=[
            ("Cord Lash", "cord_lash", "236L", "strike"), ("Bass Sweep", "bass_sweep", "214K", "strike"),
            ("Platform Stomp", "platform_stomp", "236H", "strike"), ("Drill Rise", "drill_rise", "623H", "rising"),
            ("Sonic Warp", "sonic_warp", "22M", "teleport"), ("Vocal Shield", "vocal_shield", "214M", "parry"),
            ("The Bronx Bounce", "the_bronx_bounce", "236236L", "strike", "super"),
            ("Munch", "munch", "214214L", "grab", "super"),
            ("The Sound Clash", "the_sound_clash", "236236H", "strike", "finisher")]),
    dict(id="iron_empress", name="Iron Empress", STR=5, SPD=2, DEF=4, TECH=2, h=352, arch="Heavy Impact Juggernaut",
         style=("Throne Break", ["primal_fist", "earth_crack", "alpha_rise"]),
         moves=[
            ("Primal Fist", "primal_fist", "236H", "strike"), ("Earth Crack", "earth_crack", "236L", "strike"),
            ("Ankle Cracker", "ankle_cracker", "214K", "strike"), ("Alpha Rise", "alpha_rise", "623H", "rising"),
            ("Clay Shroud", "clay_shroud", "22M", "teleport"), ("Iron Roar", "iron_roar", "214L", "strike"),
            ("The Crunk Energy", "the_crunk_energy", "236236L", "buff", "super"),
            ("FGD", "fgd", "214214L", "dash", "super"),
            ("The Tribal Kingdom", "the_tribal_kingdom", "236236H", "strike", "finisher")]),
    dict(id="razor_veil", name="Razor Veil", STR=4, SPD=4, DEF=2, TECH=3, h=326, arch="Aggressive Pressure / Slasher",
         style=("Red Carpet", ["diamond_slash", "glitz_dash", "vogue_rise"]),
         moves=[
            ("Diamond Slash", "diamond_slash", "236L", "strike"), ("Heel Sweep", "heel_sweep", "214K", "strike"),
            ("Glitz Dash", "glitz_dash", "66M", "dash"), ("Vogue Rise", "vogue_rise", "623H", "rising"),
            ("Flash Warp", "flash_warp", "22M", "teleport"), ("Bling Block", "bling_block", "214M", "parry"),
            ("Bodak Fury", "bodak_fury", "236236L", "strike", "super"),
            ("Invasion of Privacy", "invasion_of_privacy", "214214L", "projectile", "super"),
            ("The Platinum Record", "the_platinum_record", "236236H", "strike", "finisher")]),
    dict(id="bass_riot", name="Bass Riot", STR=3, SPD=4, DEF=2, TECH=4, h=322, arch="Sonic Disrupter / Pressure",
         style=("Club Stack", ["boombox_bash", "bass_slide", "volume_rise"]),
         moves=[
            ("Boombox Bash", "boombox_bash", "236H", "strike"), ("Bass Slide", "bass_slide", "66M", "dash"),
            ("Party Hop", "party_hop", "236K", "divekick"), ("Volume Rise", "volume_rise", "623H", "rising"),
            ("Red Shift", "red_shift", "22M", "teleport"), ("Audio Counter", "audio_counter", "214M", "parry"),
            ("The SkeeYee", "the_skeeyee", "236236L", "projectile", "super"),
            ("Pound Town", "pound_town", "214214L", "grab", "super"),
            ("The Ultimate Afterparty", "the_ultimate_afterparty", "236236H", "strike", "finisher")]),
    dict(id="algorithm", name="Algorithm", STR=3, SPD=4, DEF=4, TECH=5, h=332, arch="Predictive Machine",
         style=("Compile", ["binary_jab", "predictive_lunge", "stack_overflow"]),
         moves=[
            ("Binary Jab", "binary_jab", "236L", "strike"), ("Sort Sweep", "sort_sweep", "214K", "strike"),
            ("Predictive Lunge", "predictive_lunge", "66M", "dash"), ("Stack Overflow", "stack_overflow", "623H", "rising"),
            ("Packet Shift", "packet_shift", "22M", "teleport"), ("If-Then Counter", "if_then_counter", "214M", "parry"),
            ("Recursive Assault", "recursive_assault", "236236L", "strike", "super"),
            ("Zero-Day Forecast", "zero_day_forecast", "214214L", "buff", "super"),
            ("Final Calculation", "final_calculation", "236236H", "strike", "finisher")]),
    dict(id="inkwraith", name="Inkwraith", STR=2, SPD=4, DEF=3, TECH=5, h=324, arch="Living-Mural Trapper",
         style=("Wildstyle", ["tag_slash", "wallfade", "wildstyle_rise"]),
         moves=[
            ("Tag Slash", "tag_slash", "236L", "strike"), ("Drip Trip", "drip_trip", "214K", "strike"),
            ("Paste-Up Pounce", "paste_up_pounce", "236K", "divekick"), ("Wildstyle Rise", "wildstyle_rise", "623H", "rising"),
            ("Wallfade", "wallfade", "22M", "teleport"), ("Fresh-Coat Counter", "fresh_coat_counter", "214M", "parry"),
            ("Whole Car", "whole_car", "236236L", "projectile", "super"),
            ("Blackbook Riot", "blackbook_riot", "214214L", "projectile", "super"),
            ("Last Piece", "last_piece", "236236H", "strike", "finisher")]),
]

CLIPS = ["idle", "walk_forward", "walk_backward", "crouch", "jump", "dash", "light_quick", "heavy_normal",
         "low_sweep", "aerial_attack", "teleport", "counter_parry", "light_hit_reaction", "heavy_hit_reaction",
         "knockout", "light_b", "light_c", "heavy_b", "crouch_light", "crouch_heavy", "air_l", "air_m",
         "air_h", "air_k", "run", "charge"]


def find_src(fid):
    for ext in (".jpg", ".png", ".jpeg", ".webp"):
        p = os.path.join(ASSETS, fid + "_idle" + ext)
        if os.path.isfile(p):
            return p
    return None


def key_place(path, target_h):
    import clean_generated_mattes as cm
    canvas = cm.place(cm.key_rgba(path), int(target_h))
    return canvas, 1.0


def box_of(im, scale, idle_top_w):
    a = np.asarray(im)[:, :, 3] > 40
    if not a.any():
        return None
    ys, xs = np.nonzero(a)
    dx = (xs - OX) * scale
    up = (OY - ys) * scale
    def b(mask):
        if not mask.any():
            return None
        return [int(dx[mask].min()), int(up[mask].min()), int(dx[mask].max()), int(up[mask].max())]
    return {"bbox": b(np.ones_like(dx, bool)), "core": b(np.abs(dx) <= 60), "front": b(dx >= 72),
            "top": b(up > idle_top_w + 4)}


def specials(moves):
    out = []
    for m in moves:
        name, clip, cmd, kind = m[0], m[1], m[2], m[3]
        tier = m[4] if len(m) > 4 else "regular"
        st, ac, rec = (6, 5, 16) if tier == "regular" else ((12, 8, 22) if tier == "super" else (32, 12, 10))
        if kind == "teleport":
            st, ac, rec = 8, 0, 16
        if kind == "parry":
            st, ac, rec = 1, 12, 18
        if kind == "rising":
            st, ac, rec = 7, 8, 20
        if kind == "dash":
            st, ac, rec = 5, 10, 14
        out.append({"clip": clip, "name": name, "command": cmd, "tier": tier, "startup": st, "active": ac,
                    "recovery": rec, "kind": kind, "air_only": kind == "divekick", "tele_at": st})
    return out


def normals():
    def n(clip, su, ac, rec, level, air, cels, tier):
        return {"clip": clip, "startup": su, "active": ac, "recovery": rec, "level": level, "air": air,
                "cels": cels, "tier": tier}
    return {
        "5L": n("light_quick", 4, 3, 10, "mid", False, [1, 2], "L"),
        "5L2": n("light_b", 4, 3, 10, "mid", False, [1, 2], "L"),
        "5L3": n("light_c", 5, 4, 12, "mid", False, [1, 2], "L"),
        "5K": n("heavy_b", 7, 4, 14, "mid", False, [1, 2], "K"),
        "5H": n("heavy_normal", 10, 5, 16, "mid", False, [1, 3], "H"),
        "2L": n("crouch_light", 4, 3, 10, "low", False, [1, 2], "L"),
        "2K": n("low_sweep", 8, 4, 16, "low", False, [1, 2], "K"),
        "2H": n("crouch_heavy", 10, 4, 18, "mid", False, [1, 2], "H"),
        "jL": n("air_l", 4, 6, 8, "high", True, [0, 2], "L"),
        "jM": n("air_m", 6, 6, 10, "high", True, [0, 2], "M"),
        "jH": n("air_h", 8, 8, 10, "high", True, [0, 2], "H"),
        "jK": n("air_k", 6, 6, 10, "high", True, [0, 2], "K"),
    }


def build_one(f):
    src = find_src(f["id"])
    if not src:
        print("MISSING", f["id"])
        return None
    im, scale = key_place(src, f["h"])
    idle_top = int(round(f["h"] * scale if scale < 2 else f["h"]))
    # scale from key_place is image-to-canvas; idle_top in world px is canvas height * fighter scale.
    # We bake the character at native 512 with feet on origin, so fighter scale = 1 and idle_top = placed height.
    arr = np.asarray(im)
    ys = np.nonzero(arr[:, :, 3] > 40)[0]
    idle_top = int(OY - int(ys.min()))
    scale = 1.0
    out_dir = os.path.join(GAME, "assets", "fighters", f["id"])
    idle_dir = os.path.join(out_dir, "idle")
    os.makedirs(idle_dir, exist_ok=True)
    path = os.path.join(idle_dir, "00.png")
    im.save(path)
    rel = f"res://assets/fighters/{f['id']}/idle/00.png"
    bx = box_of(im, scale, idle_top)
    frames = [rel]
    ticks = [20]
    clip = {"frames": frames, "ticks": ticks, "loop": True, "total": 20, "boxes": [bx], "desc": ""}
    clips = {}
    for name in CLIPS:
        c = dict(clip)
        c["loop"] = name in ("idle", "walk_forward", "walk_backward", "run", "charge")
        clips[name] = c
    for m in f["moves"]:
        clips[m[1]] = dict(clip)
        clips[m[1]]["loop"] = False
    result = {
        "id": f["id"], "name": f["name"], "archetype": f["arch"], "stats": {k: f[k] for k in ("STR", "SPD", "DEF", "TECH")},
        "canvas": [512, 512], "origin": [256, 430], "scale": 1.0, "idle_top": idle_top, "clips": clips,
        "specials": specials(f["moves"]), "normals": normals(), "fx": {},
        "style": {"name": f["style"][0], "cost": 500, "steps": f["style"][1]},
    }
    jdir = os.path.join(GAME, "data", "fighters")
    os.makedirs(jdir, exist_ok=True)
    with open(os.path.join(jdir, f["id"] + ".json"), "w", encoding="utf-8") as fp:
        json.dump(result, fp, indent=1)
    print("wrote", f["id"], "top", idle_top, "from", os.path.basename(src))
    return {"id": f["id"], "name": f["name"], "archetype": f["arch"],
            "stats": result["stats"], "clips": len(clips), "specials": len(result["specials"]), "fx": 0}


def main():
    roster_path = os.path.join(GAME, "data", "roster.json")
    with open(roster_path, "r", encoding="utf-8") as fp:
        roster = json.load(fp)
    have = {r["id"] for r in roster}
    for f in NEW:
        row = build_one(f)
        if row and row["id"] not in have:
            roster.append(row)
        elif row:
            for i, r in enumerate(roster):
                if r["id"] == row["id"]:
                    roster[i] = row
    with open(roster_path, "w", encoding="utf-8") as fp:
        json.dump(roster, fp, indent=1)
    print("roster", len(roster))


if __name__ == "__main__":
    main()
