"""Offline checks for registration, the clip queue, and a sealed kit."""
from __future__ import annotations

import json
import os
import sys
import tempfile
from pathlib import Path

os.environ["FORGE_PLAN_WITH_AI"] = "0"

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from PIL import Image, ImageDraw

import catalog
import pack
import policy
import register


def _figure(w, h, top, bottom, color=(200, 40, 40, 255)) -> Image.Image:
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)
    draw.rectangle((w // 2 - 30, top, w // 2 + 30, bottom), fill=color)
    return im


def check_register() -> None:
    src = _figure(800, 800, 200, 500)
    scale = register.measure_scale(src)
    placed = register.register_figure(src, scale, "identity")
    err = register.check_placed(placed, "identity")
    assert err == "", err
    assert register.standing_height(placed) == 320 or abs(register.standing_height(placed) - 320) <= 2
    assert abs(register.foot_y(placed) - 430) <= 2
    crouch_src = _figure(800, 800, 300, 500)
    crouch = register.register_figure(crouch_src, scale, "ground")
    assert register.standing_height(crouch) < 320
    assert register.check_placed(crouch, "crouch") == ""
    # Quills / tails can keep the bbox as tall as standing. That is not a fail.
    quill = register.register_figure(src, scale, "ground")
    assert register.check_placed(quill, "crouch") == ""
    # Gray oval behind the body must knock out so QA does not discard paid cels.
    studio = Image.new("RGBA", (512, 512), (0, 0, 0, 255))
    g = ImageDraw.Draw(studio)
    g.ellipse((70, 70, 440, 440), fill=(88, 94, 102, 255))
    g.rectangle((230, 150, 280, 410), fill=(200, 40, 40, 255))
    punched = register.knock_background(studio, paper_white=False)
    box = register.opaque_bbox(punched)
    assert box, "figure vanished with the oval"
    assert (box[2] - box[0]) < 140, "gray oval was counted as the body"
    tiny = _figure(800, 800, 100, 180)
    fitted = register.fit_cel(tiny, "ground", paper_white=False)
    assert register.standing_height(fitted) >= 300, register.standing_height(fitted)
    # Fal schnell: navy leather mascot on white paper. Studio punch must not
    # eat the body and leave white limb-fill as a blob.
    wallet = Image.new("RGBA", (512, 512), (250, 250, 252, 255))
    d = ImageDraw.Draw(wallet)
    d.rectangle((170, 110, 340, 360), fill=(74, 67, 81, 255))
    d.rectangle((198, 70, 292, 150), outline=(18, 16, 20, 255), width=4)
    d.rectangle((204, 76, 286, 144), fill=(245, 240, 235, 255))
    d.rectangle((148, 200, 188, 290), outline=(18, 16, 20, 255), width=4)
    d.rectangle((154, 206, 182, 284), fill=(245, 240, 235, 255))
    d.rectangle((175, 360, 230, 455), outline=(18, 16, 20, 255), width=4)
    d.rectangle((181, 366, 224, 449), fill=(245, 240, 235, 255))
    d.rectangle((255, 360, 318, 455), outline=(18, 16, 20, 255), width=4)
    d.rectangle((261, 366, 312, 449), fill=(245, 240, 235, 255))
    d.ellipse((160, 430, 340, 490), fill=(192, 193, 194, 255))
    kept = register.knock_background(wallet, paper_white=False)
    body = kept.getpixel((250, 240))
    paper = kept.getpixel((8, 8))
    head = kept.getpixel((240, 110))
    floor = kept.getpixel((250, 460))
    assert paper[3] < 16, "white paper should knock"
    assert body[3] >= 16 and body[0] < 110, "navy wallet body was punched into a blob"
    assert head[3] >= 16, "outlined white head should survive"
    assert floor[3] < 16, "light-gray floor oval should knock"
    # Chroma fringe: mixed green on the silhouette must unmix, body stays red.
    chroma = Image.new("RGBA", (512, 512), (0, 220, 48, 255))
    cd = ImageDraw.Draw(chroma)
    cd.rectangle((210, 120, 300, 410), fill=(200, 40, 40, 255))
    # Just outside flood slop, still chroma-tinted — unmix must take this fringe.
    for y in range(120, 410):
        chroma.putpixel((210, y), (36, 204, 56, 255))
    clean = register.knock_background(chroma, paper_white=False)
    assert clean.getpixel((8, 8))[3] < 16, "green screen should knock"
    body = clean.getpixel((250, 240))
    assert body[3] >= 16 and body[0] > 140, "red body vanished in chroma unmix"
    edge = clean.getpixel((210, 240))
    assert edge[3] < 16 or edge[1] < 90, "green fringe should unmix off the silhouette"
    # Magenta studio (what we now ask FLUX for) must cut clean.
    mag = Image.new("RGBA", (512, 512), (255, 0, 255, 255))
    md = ImageDraw.Draw(mag)
    md.ellipse((180, 120, 340, 420), fill=(160, 90, 50, 255))
    cut = register.knock_background(mag, paper_white=False)
    assert cut.getpixel((8, 8))[3] < 16, "magenta studio should knock"
    assert cut.getpixel((250, 240))[3] >= 16, "brown body vanished with magenta key"
    # FLUX schnell paints hot pink, not #FF00FF. Full-bleed and the leftover
    # inset square after register must both cut.
    hot = Image.new("RGBA", (512, 512), (250, 10, 134, 255))
    hd = ImageDraw.Draw(hot)
    hd.ellipse((180, 120, 340, 420), fill=(160, 90, 50, 255))
    cut_hot = register.knock_background(hot, paper_white=False)
    assert cut_hot.getpixel((8, 8))[3] < 16, "FLUX hot-pink studio should knock"
    assert cut_hot.getpixel((250, 240))[3] >= 16, "brown body vanished with hot-pink key"
    inset = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    idr = ImageDraw.Draw(inset)
    idr.rectangle((96, 96, 415, 415), fill=(250, 10, 134, 255))
    idr.ellipse((180, 140, 340, 400), fill=(160, 90, 50, 255))
    cut_inset = register.knock_background(inset, paper_white=False)
    assert cut_inset.getpixel((110, 200))[3] < 16, "inset FLUX pink square should knock"
    assert cut_inset.getpixel((250, 240))[3] >= 16, "brown body vanished with inset pink"
    # White paper + mixed halo on the silhouette — destain, do not leave studio glued on.
    halo = Image.new("RGBA", (512, 512), (250, 250, 252, 255))
    hd = ImageDraw.Draw(halo)
    hd.rectangle((210, 120, 300, 410), fill=(180, 100, 60, 255))
    for y in range(120, 410):
        halo.putpixel((209, y), (220, 190, 170, 255))
    gone = register.knock_background(halo, paper_white=False)
    assert gone.getpixel((8, 8))[3] < 16, "white paper should knock"
    assert gone.getpixel((250, 240))[3] >= 16, "body vanished with the halo"
    mix = gone.getpixel((209, 240))
    assert mix[3] < 16, "white-mixed fringe should destain, not stay glued"
    # FLUX leftover: gray outline+paper halo, plus white paper trapped between legs.
    trap = Image.new("RGBA", (512, 512), (250, 250, 252, 255))
    td = ImageDraw.Draw(trap)
    td.rectangle((200, 120, 320, 300), fill=(180, 100, 60, 255))
    td.rectangle((210, 300, 245, 430), fill=(180, 100, 60, 255))
    td.rectangle((275, 300, 310, 430), fill=(180, 100, 60, 255))
    for y in range(120, 300):
        trap.putpixel((199, y), (140, 140, 140, 255))
    cut_trap = register.knock_background(trap, paper_white=False)
    assert cut_trap.getpixel((8, 8))[3] < 16, "outer paper should knock"
    assert cut_trap.getpixel((250, 200))[3] >= 16, "body vanished with trapped paper"
    assert cut_trap.getpixel((255, 360))[3] < 16, "paper between the legs should knock"
    assert cut_trap.getpixel((199, 200))[3] < 16, "gray outline+paper halo should destain"
    # Same gap, but a black ink outline around each leg — still paper, not an eye.
    ring = Image.new("RGBA", (512, 512), (250, 250, 252, 255))
    rd = ImageDraw.Draw(ring)
    rd.rectangle((200, 120, 320, 300), fill=(180, 100, 60, 255))
    rd.rectangle((208, 300, 247, 430), outline=(12, 10, 8, 255), width=3)
    rd.rectangle((273, 300, 312, 430), outline=(12, 10, 8, 255), width=3)
    rd.rectangle((211, 303, 244, 427), fill=(180, 100, 60, 255))
    rd.rectangle((276, 303, 309, 427), fill=(180, 100, 60, 255))
    cut_ring = register.knock_background(ring, paper_white=False)
    assert cut_ring.getpixel((255, 360))[3] < 16, "outlined-leg paper gap should knock"
    assert cut_ring.getpixel((230, 360))[3] >= 16, "outlined leg vanished"
    # Dark drop-shadow oval under the feet — FLUX paints this on gray paper.
    shade = Image.new("RGBA", (512, 512), (236, 236, 238, 255))
    sd = ImageDraw.Draw(shade)
    sd.ellipse((200, 140, 320, 380), fill=(180, 100, 60, 255))
    sd.ellipse((190, 400, 340, 455), fill=(36, 36, 38, 255))
    cut_shade = register.knock_background(shade, paper_white=False)
    assert cut_shade.getpixel((8, 8))[3] < 16, "gray studio should knock"
    assert cut_shade.getpixel((260, 240))[3] >= 16, "body vanished with the shadow"
    assert cut_shade.getpixel((255, 430))[3] < 16, "drop shadow under the feet should knock"
    # Mixed pink rim on the ink line, the leftover FLUX leaves after the flat key is gone.
    rim = Image.new("RGBA", (512, 512), (250, 10, 134, 255))
    rd = ImageDraw.Draw(rim)
    rd.rectangle((200, 110, 300, 420), fill=(150, 85, 45, 255))
    for y in range(110, 420):
        rim.putpixel((199, y), (190, 40, 140, 255))
        rim.putpixel((301, y), (190, 40, 140, 255))
    cut_rim = register.knock_background(rim, paper_white=False)
    assert cut_rim.getpixel((8, 8))[3] < 16, "pink studio should knock"
    assert cut_rim.getpixel((250, 240))[3] >= 16 and cut_rim.getpixel((250, 240))[0] > 100, "brown body vanished with the pink rim"
    assert cut_rim.getpixel((199, 240))[3] < 16, "pink rim on the outline should go"
    # Same torso, one cel with a splat above the head. Both land at one core height.
    plain = Image.new("RGBA", (400, 400), (0, 0, 0, 0))
    pd = ImageDraw.Draw(plain)
    pd.rectangle((170, 80, 230, 320), fill=(150, 85, 45, 255))
    flecked = plain.copy()
    ImageDraw.Draw(flecked).rectangle((190, 20, 200, 40), fill=(150, 85, 45, 255))
    target = 260.0
    a = register.place_to_core(plain, target, "ground")
    b = register.place_to_core(flecked, target, "ground")
    ha, hb = register.core_height(a), register.core_height(b)
    assert abs(ha - hb) <= 11, (ha, hb)
    assert abs(ha - target) <= 11, (ha, target)


def check_doctor_and_breathe() -> None:
    import breathe
    import doctor
    import pack

    ident = _figure(512, 512, 110, 430)
    loop = breathe.breathe_loop(ident, 8)
    assert len(loop) == 8
    hashes = [register.png_hash(f) for f in loop]
    assert len(set(hashes)) >= 4, "breathe produced a still loop"
    for frame in loop:
        assert abs(register.foot_y(frame) - 430) <= 2, register.foot_y(frame)
        assert abs(register.standing_height(frame) - 320) <= 16
    report = doctor.inspect(loop, ident, "idle", stand_in="breathe")
    assert report["frames"] == 8
    assert report["metrics"]["foot_y_range"] <= 6
    assert report["metrics"]["corner_leak_frac"] == 0.0
    # Dirty corners must produce a number, not just a boolean.
    dirty = ident.copy()
    d = ImageDraw.Draw(dirty)
    d.rectangle((0, 0, 16, 16), fill=(90, 90, 90, 255))
    d.rectangle((496, 0, 511, 16), fill=(90, 90, 90, 255))
    leak = doctor.inspect([dirty], ident, "light_quick")
    assert leak["metrics"]["dirty_corners_max"] >= 2
    assert leak["pass"] is False
    with tempfile.TemporaryDirectory() as tmp:
        storage = Path(tmp)
        ident_path = storage / "identity.png"
        ident.save(ident_path, format="PNG")
        doc = {"clips": {"idle": {}}, "id": "breathe_test"}
        assert pack.seed_idle_from_identity(storage, "breathe_test", ident_path, doc)
        idle = doc["clips"]["idle"]
        assert idle.get("stand_in") == "breathe"
        assert len(idle.get("frames") or []) == 8
        assert pack.is_stand_in(idle)
        pngs = pack.color_pngs(storage / "forge" / "fighters" / "breathe_test" / "v1" / "idle")
        assert len(pngs) == 8


def check_queue() -> None:
    data = catalog.load_fighter("byte_brawler")
    play, full = catalog.build_queue(data)
    assert play[0] == "idle"
    assert "light_quick" in play
    assert "tag_slash" not in full
    assert "byte_kick" in play or "byte_kick" in full
    assert len(full) >= len(play)
    assert catalog.cel_count(data, "idle") >= 4


def check_pack() -> None:
    data = catalog.load_fighter("sauce_boss")
    doc = pack.blank_from(data, "sauce_test", "Sauce Test", "A heavy cook with a steel ladle and a red apron.", "Grappler", "sauce_boss")
    assert doc["scale"] == 1.0
    assert doc["idle_top"] == 320
    assert doc["generated"] is True
    for s in doc["specials"]:
        assert s["kind"] not in catalog.DROP_KINDS
        assert "startup" in s and "command" in s
    pack.set_clip_frames(doc, "idle", ["user://forge/fighters/sauce_test/v1/idle/00.png"] * 4)
    assert len(doc["clips"]["idle"]["frames"]) == 4
    assert doc["clips"]["idle"]["total"] > 0
    with tempfile.TemporaryDirectory() as tmp:
        storage = Path(tmp)
        doc["playable"] = True
        pack.write_public(storage, "sauce_test", doc)
        written = json.loads((storage / "forge" / "fighters" / "sauce_test" / "fighter.json").read_text(encoding="utf-8"))
        assert written["id"] == "sauce_test"
        index = json.loads((storage / "forge" / "fighters" / "index.json").read_text(encoding="utf-8"))
        assert index["ids"] == ["sauce_test"]


def check_policy() -> None:
    assert policy.local_block("a teenage street fighter") == ""
    assert policy.local_block("goku in a gi") == "goku"
    assert policy.local_block("8 years old boxer") != ""
    # Shipped defaults only — config.local.json is the user's live overlay (fal / http).
    shipped = json.loads((HERE / "config.json").read_text(encoding="utf-8"))
    assert shipped["preset"] == "openai"
    assert shipped["image_model"] == "gpt-image-2.5-sunburst"


def check_concept_expand() -> None:
    import concept_expand

    idea = "A toaster who has electrical problem. Eletricity"
    spoken = concept_expand.expand("S$", idea, {"director_offline": True})
    low = spoken.lower()
    assert "toaster" in low, spoken
    assert "spark" in low or "electric" in low, spoken
    assert "whiskey" not in low, spoken
    assert "drunk" not in low, spoken
    assert "not a phoenix" in low, spoken
    prompt = concept_expand.draw_prompt("S$", idea, spoken, cfg={"preset": "openai"})
    plow = prompt.lower()
    assert plow.startswith("must draw")
    assert "toaster" in plow
    assert "transparent" in plow
    assert "#ff00ff" not in plow
    fal_p = concept_expand.draw_prompt("S$", idea, spoken, cfg={"preset": "fal"}).lower()
    assert "#ff00ff" in fal_p
    assert "not a bird" in plow or "do not draw a bird" in plow
    assert "not a phoenix" in plow
    assert "whiskey" not in plow
    short = concept_expand.local_short(idea)
    assert "toaster" in short.lower()
    aqua = "Aquaman-like guy who punches water. Giant cup of coffee."
    spoken_a = concept_expand.expand("Tide", aqua, {"director_offline": True})
    assert "toaster" not in spoken_a.lower()
    assert "mug standing" not in spoken_a.lower()


def check_fight_kit() -> None:
    import fight_kit
    import gen_guide

    idea = "Aquaman-like guy who punches water. Giant cup of coffee."
    kit = fight_kit.bind_specials(
        fight_kit.infer(idea, "Tide"),
        catalog.kept_specials(catalog.load_fighter("nocturne")),
    )
    assert kit["element"] == "water", kit
    assert any("coffee" in p for p in kit["props"]), kit["props"]
    jab = fight_kit.story(kit, "light_quick").lower()
    assert "splash" in jab or "water" in jab
    assert "chamber" in jab or "cheek" in jab
    names = " ".join(s.get("name") or "" for s in (kit.get("specials") or {}).values()).lower()
    hows = " ".join(s.get("how") or "" for s in (kit.get("specials") or {}).values()).lower()
    assert "tidal" in names or "tidal" in hows
    assert "coffee" in hows or "mug" in names or "cup" in hows
    guide = gen_guide.build(
        {"display_name": "Tide", "concept": idea, "play_class": "Rushdown", "stats": {}},
        catalog.load_fighter("nocturne"),
    )
    assert "splash" in (guide["clips"]["light_quick"]["action"] or "").lower()
    import clip_plan

    plan = clip_plan.build("light_quick", 8, guide["clips"]["light_quick"]["action"], force=True)
    beats = " ".join(str(fr["visual_beat"]) for fr in plan["frames"]).lower()
    assert "splash" in beats or "water" in beats
    assert any("splash" in str(fr.get("near_arm") or "").lower() or "water" in str(fr.get("material_follow_through") or "").lower() for fr in plan["frames"])
    local = fight_kit.analyze("Tide", idea, "", catalog.kept_specials(catalog.load_fighter("nocturne")), {"plan_with_ai": False})
    assert local.get("source") == "local"
    assert "splash" in fight_kit.story(local, "light_quick").lower() or "water" in fight_kit.story(local, "light_quick").lower()
    poo = fight_kit.bind_specials(
        fight_kit.infer("a GIANT PILE OF ANGRY POO", "pOO"),
        catalog.kept_specials(catalog.load_fighter("iron_bastion")),
    )
    assert "poo" in fight_kit.story(poo, "light_quick").lower()
    assert "poo" in fight_kit.story(poo, "uppercut").lower()
    ult = " ".join(str(s.get("how") or "") for s in (poo.get("specials") or {}).values()).lower()
    assert "poo" in ult and ("wave" in ult or "crash" in ult or "ultimate" in ult or "last" in ult)
    cross = fight_kit.story(poo, "light_b").lower()
    assert "poo" in cross and "fist" in cross and "crucifix" in cross
    import gen_guide
    idle_why = gen_guide.why_redraw("idle", "")
    assert "changed size" in idle_why and "pink" in idle_why
    punch_why = gen_guide.why_redraw("light_b", "")
    assert "crucifix" in punch_why and "fist" in punch_why
    coffee = fight_kit.bind_specials(
        fight_kit.infer("angry coffee that shoots hot coffee at people", "Mug"),
        catalog.kept_specials(catalog.load_fighter("iron_bastion")),
    )
    jab_c = fight_kit.story(coffee, "light_quick").lower()
    assert "coffee" in jab_c
    assert "mug" in jab_c or "cup" in jab_c or "slam" in jab_c
    hows_c = " ".join(str(s.get("how") or "") for s in (coffee.get("specials") or {}).values()).lower()
    assert "coffee" in hows_c


def check_clip_plan() -> None:
    import clip_plan
    import director
    import gen_guide

    action = gen_guide.FAMILIES["uppercut"]
    plan = director.fallback_plan("uppercut", 20, action, force=True)
    assert len(plan["frames"]) == 20, len(plan["frames"])
    beats = " ".join(str(fr["visual_beat"]) for fr in plan["frames"]).lower()
    assert "startup 9 of 20" not in beats
    assert "uppercut" in beats or "fist" in beats
    assert "dip" in beats or "coil" in beats or "load" in beats
    mid = plan["frames"][9]["visual_beat"].lower()
    assert any(w in mid for w in ("rise", "extend", "fist", "contact", "peak", "hang", "uppercut"))
    jump = director.fallback_plan("jump", 6, gen_guide.FAMILIES["jump"], force=True)
    assert "load" in jump["frames"][0]["visual_beat"].lower()
    assert "apex" in jump["frames"][2]["visual_beat"].lower()
    guide = {
        "lock": ["Identity: Test — a blue hedgehog with a tail"],
        "rules": list(gen_guide.RULES),
        "order": ["uppercut"],
        "clips": {
            "uppercut": {
                "input": "2M / Down+Y",
                "cels": 20,
                "timing": "7 / 4 / 18",
                "action": action,
                "name": "uppercut",
            }
        },
    }
    req = gen_guide.cel_request(guide, "uppercut", plan["frames"][8], 8, 20)
    assert "Character and size lock" in req
    assert "Rules applied to every clip" in req
    assert "visual_beat:" in req
    assert plan["frames"][8]["visual_beat"] in req
    assert "cel 9 of 20" in req.lower()
    spoken = gen_guide.spoken_plan(guide, "uppercut", plan)
    assert "Plan (one new pose per cel)" in spoken
    assert gen_guide.silhouette(guide, "uppercut").startswith("Unique rising uppercut")
    kick = director.fallback_plan("heavy_b", 14, gen_guide.FAMILIES["heavy_b"], force=True)
    assert len(kick["frames"]) == 14, len(kick["frames"])
    kick_beats = [fr["visual_beat"] for fr in kick["frames"]]
    assert len(set(kick_beats)) == 14, kick_beats
    assert kick["frames"][0]["from_last"]
    assert "new drawing" in kick["frames"][3]["must_change"].lower()
    kick_req = gen_guide.cel_request(
        {
            "lock": guide["lock"],
            "rules": guide["rules"],
            "order": ["heavy_b"],
            "clips": {"heavy_b": {"input": "5K", "cels": 14, "timing": "9 / 5 / 14", "action": gen_guide.FAMILIES["heavy_b"], "name": "kick"}},
        },
        "heavy_b",
        kick["frames"][3],
        3,
        14,
        prev_frame=kick["frames"][2],
        has_prev_image=True,
    )
    assert "cel 4 of 14" in kick_req.lower()
    assert "previous cel" in kick_req.lower() or "previous pose" in kick_req.lower()
    assert "do not repeat" in kick_req.lower()
    assert "alpha" in kick_req.lower()
    assert "pose order" in kick_req.lower()
    assert "do not spit cash" in kick_req.lower()
    jab = director.fallback_plan("light_quick", 8, gen_guide.FAMILIES["light_quick"], force=True)
    jab_arms = [fr["near_arm"] for fr in jab["frames"]]
    assert all(jab_arms[i] != jab_arms[i + 1] for i in range(len(jab_arms) - 1)), jab_arms
    assert gen_guide.hooks_from("A regal imposing man with an intricate beard")["species"] != "cat"
    assert "bow" not in gen_guide.hooks_from("close rising elbow")["props"]
    assert catalog.cel_count(catalog.load_fighter("byte_brawler"), "heavy_b") == 14
    clip_plan.drop_cached(None, "uppercut")
    clip_plan.drop_cached(None, "heavy_b")
    import flux_client
    import motion_qa

    assert flux_client.CLIP_GUIDANCE <= 4.0
    assert flux_client.clip_refs(["identity.png", "prev.png"], "clip") == ["identity.png"]
    assert flux_client.clip_refs(["identity.png", "prev.png"], "design") == ["identity.png", "prev.png"]
    fal_guide = {
        "lock": ["Identity: Test — " + ("a very long concept. " * 40)],
        "rules": list(gen_guide.RULES),
        "order": ["heavy_b"],
        "clips": {
            "heavy_b": {
                "input": "5K", "cels": 14, "timing": "9 / 5 / 14",
                "action": gen_guide.FAMILIES["heavy_b"] + " This fighter is Test — " + ("armor. " * 30),
                "name": "kick",
            }
        },
    }
    posed = gen_guide.fal_cel_prompt(fal_guide, "heavy_b", kick["frames"][3], 3, 14)
    assert "Change only the pose" in posed
    assert "Character and size lock" not in posed
    assert "Image 2" not in posed
    assert "in-between" not in posed.lower()
    assert "%" not in posed
    assert "Far leg:" in posed or "Near leg:" in posed
    assert len(posed) < 1200, len(posed)
    same = _figure(512, 512, 80, 420)
    assert motion_qa.pose_delta(same, same) == 0
    nudge = same.copy()
    ImageDraw.Draw(nudge).rectangle((250, 70, 270, 90), fill=(200, 40, 40, 255))
    assert motion_qa.pose_delta(same, nudge) < motion_qa.COPY_DELTA
    kicked = _figure(512, 512, 80, 420)
    ImageDraw.Draw(kicked).rectangle((300, 160, 490, 280), fill=(200, 40, 40, 255))
    assert motion_qa.pose_delta(same, kicked) > motion_qa.COPY_DELTA


def check_allow() -> None:
    allowed = catalog.allowlist()
    assert "commodious_spells" not in allowed
    assert "ill_mask" not in allowed
    assert allowed["nocturne"] == "Rushdown"
    assert allowed["iron_bastion"] == "Juggernaut"
    for fid in allowed:
        path = catalog.FIGHTERS / f"{fid}.json"
        assert path.is_file(), fid


def check_commission() -> None:
    import io
    import zipfile

    import commission

    palette = ["#1B2430", "#E6B35A", "#F2EFE9", "#7A2E2E", "#3D6B8C"]
    body = {
        "display_name": "Paper Fox",
        "concept": "A tall paper-cut fox duelist in a red coat with a folding fan.",
        "fight": "The fan snaps open on heavies. Light steps, then a long lunge.",
        "template_id": "nocturne",
        "palette": palette,
    }
    with tempfile.TemporaryDirectory() as tmp:
        storage = Path(tmp)
        job = commission.create(storage, body)
        assert job["id"] == "paper_fox"
        prompt = job["prompt"]
        assert "Paper Fox" in prompt
        assert "paper_fox_sprites.zip" in prompt
        assert "idle/00.png" in prompt
        assert "one pose" in prompt.lower()
        assert "alpha 0" in prompt.lower()
        keys = [m["key"] for m in job["moves"]]
        assert keys[0] == "idle"
        assert "light_quick" in keys
        assert any(m.get("command") for m in job["moves"])
        jab = next(m for m in job["moves"] if m["key"] == "light_quick")
        assert jab.get("plan"), "commission order must list per-cel poses"
        assert "fan" in (job.get("prompt") or "").lower() or "fan" in (jab.get("action") or "").lower()
        aqua = commission.create(storage, {
            "display_name": "Tide",
            "concept": "Aquaman-like guy who punches water. Giant cup of coffee.",
            "fight": "",
            "template_id": "nocturne",
            "palette": palette,
        })
        ap = aqua["prompt"].lower()
        assert "tidal" in ap
        assert "coffee" in ap or "mug" in ap
        assert "splash" in ap
        assert "cel-by-cel" in ap
        blocked = commission.create(storage, dict(body, display_name="Byte Brawler"))
        assert blocked["id"] != "byte_brawler"

        im = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
        draw = ImageDraw.Draw(im)
        draw.rectangle((226, 110, 286, 430), fill=(180, 30, 30, 255))
        raw = io.BytesIO()
        im.save(raw, format="PNG")
        png = raw.getvalue()
        stray = Image.new("RGBA", (64, 64), (0, 0, 0, 255))
        stray_raw = io.BytesIO()
        stray.save(stray_raw, format="PNG")
        zpath = Path(tmp) / "pack.zip"
        with zipfile.ZipFile(zpath, "w") as zf:
            zf.writestr("paper_fox/idle/00.png", png)
            zf.writestr("paper_fox/idle/01.png", png)
            zf.writestr("paper_fox/light_quick/00.png", png)
            zf.writestr("../evil.png", png)
            zf.writestr("paper_fox/not_a_move/00.png", stray_raw.getvalue())
        got = commission.ingest(storage, job["id"], [str(zpath)], "zip")
        staged = {m["key"]: m["staged"] for m in got["moves"]}
        assert staged["idle"] == 2
        assert staged["light_quick"] == 1
        assert not (storage / "evil.png").exists()
        assert any("not_a_move" in name for name in got["unmatched"])
        try:
            commission.commit_kept(storage, job["id"])
            raise AssertionError("commit ran before every move was previewed")
        except ValueError as exc:
            assert "Preview" in str(exc)
        commission.mark_seen(storage, job["id"], "idle")
        try:
            commission.commit_clips(storage, job["id"], ["light_quick"])
            raise AssertionError("unseen move was added")
        except ValueError as exc:
            assert "Look at" in str(exc)
        one = commission.commit_clips(storage, job["id"], ["idle"])
        assert "idle" in one["in_game"]
        doc = json.loads((storage / "forge" / "fighters" / "paper_fox" / "fighter.json").read_text(encoding="utf-8"))
        frames = doc["clips"]["idle"]["frames"]
        assert len(frames) == 2
        assert all("forge/fighters/paper_fox/v1/idle/" in fr for fr in frames)
        assert doc["playable"] is True
        assert "paper_fox" in json.loads((storage / "forge" / "fighters" / "index.json").read_text(encoding="utf-8"))["ids"]
        loose = Path(tmp) / "walk_forward_00.png"
        loose.write_bytes(png)
        merged = commission.ingest(storage, job["id"], [str(loose)], "images")
        staged = {m["key"]: m["staged"] for m in merged["moves"]}
        assert staged["idle"] == 2
        assert staged["walk_forward"] == 1
        assert merged["moves"][keys.index("walk_forward")]["seen"] is False


def check_drop() -> None:
    import commission

    with tempfile.TemporaryDirectory() as tmp:
        storage = Path(tmp)
        job = commission.open_drop(storage, {"template_id": "nocturne"})
        assert job["mold"] == "drop"
        assert job["display_name"] == ""
        assert job["prompt"] == ""
        assert job["state"] == "intake"
        assert any(m["key"] == "idle" for m in job["moves"])
        named = commission.rename(storage, job["id"], "Late Fox")
        assert named["display_name"] == "Late Fox"
        try:
            commission.rename(storage, job["id"], "")
            raise AssertionError("empty name was accepted")
        except ValueError as exc:
            assert "1 to 48" in str(exc)
        doc = commission._fighter_doc(storage, commission._load(storage, job["id"]))
        assert doc["name"] == "Late Fox"
        pack.write_public(storage, job["id"], doc)
        commission.rename(storage, job["id"], "Later Fox")
        saved = json.loads((storage / "forge" / "fighters" / job["id"] / "fighter.json").read_text(encoding="utf-8"))
        assert saved["name"] == "Later Fox"


if __name__ == "__main__":
    check_register()
    check_doctor_and_breathe()
    check_queue()
    check_pack()
    check_policy()
    check_allow()
    check_concept_expand()
    check_fight_kit()
    check_clip_plan()
    check_commission()
    check_drop()
    print("forge self_check ok")
