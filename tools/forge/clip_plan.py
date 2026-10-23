"""Per-cel clip plans in the director schema.

The Sprite Generation Guide already names the move (lock, rules, queue, action).
This module turns that action into one `visual_beat` / limb row per cel so fal
draws the sequence the guide asked for — not “startup 9 of 20”.
"""
from __future__ import annotations

import json
import re
from pathlib import Path

import catalog
import fight_kit
import gen_guide
import redraw_specs

FIELDS = (
    "visual_beat",
    "torso_and_head",
    "near_arm",
    "far_arm",
    "near_leg",
    "far_leg",
    "material_follow_through",
)

_CEL = re.compile(
    r"Cel(?:s)?\s+(\d+)(?:\s*[-–to]+\s*(\d+))?:\s*(.+?)(?=(?:Cel(?:s)?\s+\d+)|$)",
    re.I | re.S,
)


def _row(beat, torso, near_arm, far_arm, near_leg, far_leg, material=""):
    return {
        "visual_beat": beat,
        "torso_and_head": torso,
        "near_arm": near_arm,
        "far_arm": far_arm,
        "near_leg": near_leg,
        "far_leg": far_leg,
        "material_follow_through": material
        or "This fighter's costume, hair, tail, and named props follow the motion. No new body parts.",
    }


def _index(frames: list[dict], key: str, count: int) -> dict:
    out = []
    for i, fr in enumerate(frames[:count]):
        row = {name: str(fr.get(name) or "").strip() for name in FIELDS}
        row["index"] = i + 1
        if not row["visual_beat"]:
            row["visual_beat"] = "Pose %d of %d for %s" % (i + 1, count, key.replace("_", " "))
        out.append(row)
    return _stamp_progress({"clip_key": key, "cel_count": count, "frames": out})


def finalize(frames: list[dict], key: str, count: int) -> dict:
    return _index(frames, key, count)


def _pose_key(row: dict) -> str:
    return "|".join(str(row.get(name) or "") for name in FIELDS if name != "visual_beat")


def _stamp_progress(plan: dict) -> dict:
    """Every cel is sprite N of M of this clip, progressing from the last pose."""
    frames = list(plan.get("frames") or [])
    count = len(frames)
    label = str(plan.get("clip_key") or "clip").replace("_", " ")
    prev = None
    out = []
    for i, fr in enumerate(frames):
        row = dict(fr)
        n = i + 1
        beat = str(row.get("visual_beat") or "").strip()
        beat = re.sub(r"^Cel\s+\d+\s+of\s+\d+\s+of this\s+[^.]*\.\s*", "", beat, flags=re.I).strip()
        row["visual_beat"] = "Cel %d of %d of this %s. %s" % (n, count, label, beat)
        if prev is None:
            row["from_last"] = (
                "No previous cel. This is the opening pose of this clip. "
                "Start from the identity lock and change ONLY the pose."
            )
            row["must_change"] = "First drawing of this action. Establish the opening silhouette."
            row["progress"] = "Opening pose."
        else:
            row["from_last"] = (
                "Previous cel (%d of %d) was: %s | torso: %s | near arm: %s | far arm: %s | near leg: %s | far leg: %s"
                % (
                    i,
                    count,
                    prev.get("visual_beat"),
                    prev.get("torso_and_head"),
                    prev.get("near_arm"),
                    prev.get("far_arm"),
                    prev.get("near_leg"),
                    prev.get("far_leg"),
                )
            )
            row["must_change"] = (
                "This is a NEW drawing of the SAME clip. Progress the body from the previous cel. "
                "Do not redraw that picture. Do not start a different move. "
                "Limbs, torso tilt, and weight must visibly change."
            )
            row["progress"] = "Advance the action from cel %d to cel %d of %d." % (i, n, count)
            if _pose_key(prev) == _pose_key(row):
                row["visual_beat"] += (
                    " Change the drawing: this cel is further through the same phase — "
                    "a different silhouette than cel %d." % i
                )
        row["index"] = n
        out.append(row)
        prev = row
    plan = dict(plan)
    plan["frames"] = out
    plan["cel_count"] = count
    return plan


def _phase_push(text: str, i: int, n: int) -> str:
    """Same phase still needs a different limb sentence, or the model redraws the last cel."""
    base = str(text or "").strip().rstrip(".")
    if n <= 1:
        return base
    slot = i / max(1, n - 1)
    if slot < 0.34:
        extra = "Early in this phase: this limb has only just left the previous pose."
    elif slot < 0.67:
        extra = "Middle of this phase: move this limb a full extra hand-width past the previous cel."
    else:
        extra = "End of this phase: this limb is at its furthest point, clearly past the previous cel."
    return "%s. %s" % (base, extra)


def _blend_row(a: dict, b: dict, t: float, i: int, n: int, same_key: bool) -> dict:
    pct = int(round(100 * i / max(1, n - 1)))
    if same_key:
        src = dict(a)
        src["visual_beat"] = (
            "%s — step %d of %d through this phase (%d%%). "
            "A new silhouette. Do not copy the last cel."
            % (str(a.get("visual_beat") or "").rstrip("."), i + 1, n, pct)
        )
        for field in ("torso_and_head", "near_arm", "far_arm", "near_leg", "far_leg"):
            src[field] = _phase_push(a.get(field), i, n)
        return src
    if t <= 0.08:
        return dict(a)
    if t >= 0.92:
        return dict(b)
    src = dict(b if t >= 0.5 else a)
    src["visual_beat"] = (
        "In-between pose (%d%% from previous unique beat toward next). "
        "From (%s) toward (%s). Draw the body BETWEEN these poses, not a copy of either."
        % (
            int(round(t * 100)),
            str(a.get("visual_beat") or "").rstrip("."),
            str(b.get("visual_beat") or "").rstrip("."),
        )
    )
    for field in ("torso_and_head", "near_arm", "far_arm", "near_leg", "far_leg"):
        av = str(a.get(field) or "").strip()
        bv = str(b.get(field) or "").strip()
        if av and bv and av != bv:
            if t < 0.35:
                src[field] = "Leaving (%s), starting toward (%s)." % (av, bv)
            elif t > 0.65:
                src[field] = "Mostly (%s), still leaving (%s)." % (bv, av)
            else:
                src[field] = "Halfway: was (%s), becoming (%s)." % (av, bv)
    return src


def _stretch(beats: list[dict], n: int) -> list[dict]:
    if n <= 0:
        return []
    if not beats:
        return [_row("hold", "same torso", "same near arm", "same far arm", "same near leg", "same far leg")] * n
    keys = [dict(b) for b in beats]
    if len(keys) == n:
        return keys
    if n == 1:
        return [dict(keys[len(keys) // 2])]
    last = len(keys) - 1
    out = []
    for i in range(n):
        pos = i * last / max(1, n - 1)
        lo = int(pos)
        hi = min(lo + 1, last)
        t = pos - lo
        out.append(_blend_row(keys[lo], keys[hi], t, i, n, same_key=(lo == hi)))
    return out


def _phased(count: int, startup: list, contact: list, recover: list, timing=None, looping: bool = False) -> list[dict]:
    win = redraw_specs.windows(count, timing)
    if win:
        lo, hi = win
        n_s = max(1, lo)
        n_c = max(1, hi - lo + 1)
        n_r = max(1, count - hi - 1)
        extra = count - (n_s + n_c + n_r)
        n_r += extra
    else:
        n_s = max(1, count // 3)
        n_c = max(1, count // 3)
        n_r = max(1, count - n_s - n_c)
        while n_s + n_c + n_r > count and n_r > 1:
            n_r -= 1
        while n_s + n_c + n_r > count and n_c > 1:
            n_c -= 1
        while n_s + n_c + n_r < count:
            n_c += 1
    frames = _stretch(startup, n_s) + _stretch(contact, n_c) + _stretch(recover, n_r)
    if looping and frames:
        last = dict(frames[-1])
        first_beat = str(frames[0].get("visual_beat") or "")
        last["visual_beat"] = "Loop-out toward the first pose (%s), without duplicating it." % first_beat.rstrip(".")
        frames[-1] = last
    return frames[:count]


def _from_cel_numbers(action: str, count: int) -> list[str] | None:
    hits = list(_CEL.finditer(action or ""))
    if len(hits) < 2:
        return None
    nums = []
    for m in hits:
        nums.append(int(m.group(1)))
        if m.group(2):
            nums.append(int(m.group(2)))
    zero_based = min(nums) == 0 and max(nums) <= count - 1
    slots = [""] * count
    for m in hits:
        a = int(m.group(1))
        b = int(m.group(2) or m.group(1))
        if not zero_based:
            a -= 1
            b -= 1
        text = " ".join(m.group(3).split())
        text = re.split(r"\s+This fighter is\s+", text, 1)[0].strip(" .")
        for i in range(max(0, a), min(count, b + 1)):
            if count > 1 and b > a:
                step = i - a + 1
                span = b - a + 1
                slots[i] = "%s (%d/%d of this phase)." % (text, step, span)
            else:
                slots[i] = text
    if sum(1 for s in slots if s) < max(2, count // 3):
        return None
    prev = slots[0] or "Continue the written action."
    for i, s in enumerate(slots):
        if s:
            prev = s
        else:
            slots[i] = "Continue: %s" % prev
    return slots


def _limbs_for(key: str, beat: str, i: int, count: int) -> dict:
    low = ("%s %s" % (key, beat)).lower()
    air = key in catalog.AIR_KEYS or any(
        w in low for w in ("apex", "airborne", "off the floor", "flip", "tuck", "somersault", "tumble")
    )
    crouch = key in catalog.CROUCH_KEYS or any(w in low for w in ("crouch", "dip", "coil", "compress", "load"))
    kick = any(w in low for w in ("kick", "sweep", "leg strikes", "shin", "trip"))
    punch = any(w in low for w in ("jab", "cross", "hook", "punch", "uppercut", "fist", "blow"))
    block = "block" in key or "guard" in low and "parry" not in key
    hit = "hit" in key or "knockout" in key or "thrown" in key or "tumble" in key
    t = i / max(1, count - 1)

    torso = "Torso upright, slight forward fighting lean. Head level, facing RIGHT."
    near_arm = "Near arm bent in a compact guard, fist by the cheek."
    far_arm = "Far arm guards the ribs, elbow in."
    near_leg = "Near leg planted, knee soft."
    far_leg = "Far leg planted, matching stance."
    if crouch:
        torso = "Hips dropped, torso compact, head lower than standing. Facing RIGHT."
        near_leg = "Near knee deeply bent, foot flat on the ground."
        far_leg = "Far knee deeply bent, foot flat. Stays crouched."
    if air:
        torso = "Airborne. Body off the floor, facing RIGHT."
        near_leg = "Near foot off the floor."
        far_leg = "Far foot off the floor."
    if "load" in low or "dip" in low or "coil" in low or "wind" in low or t < 0.28:
        torso = "Torso coils. Weight drops back and down, chin tucks, facing RIGHT."
        near_arm = "Near arm chambers. Fist low by the hip, elbow back."
        far_arm = "Far arm counters back for balance."
        near_leg = "Near knee bends, loading the spring, foot planted." if not air else "Near leg coils under the body, foot off the floor."
        far_leg = "Far leg plants as the base." if not air else "Far leg tucks, foot off the floor."
    if kick:
        if t < 0.35:
            near_arm = "Near arm counters back as the hips wind up."
            far_arm = "Far arm opens for balance."
            far_leg = "Far kicking leg chambers, knee high, heel tucked."
            near_leg = "Near plant leg takes the weight, foot flat."
        elif t < 0.7:
            torso = "Hips rotate into the kick. Torso tilts away, facing RIGHT."
            far_leg = "Far kicking leg extends. The LEG is the strike — not a punch."
            near_leg = "Near plant leg locked, supporting."
            near_arm = "Near arm thrown back for counterweight."
            far_arm = "Far arm guards."
        else:
            far_leg = "Kicking leg retracts toward guard."
            near_leg = "Plant leg recovers stance."
    elif punch:
        if "uppercut" in low or "rise" in low or "rising" in low:
            if t < 0.3:
                near_arm = "Punching near fist chambers low behind the hip, elbow bent."
                far_arm = "Far arm guards the head."
                torso = "Deep dip. Knees bent, hips low, shoulders drop. Facing RIGHT."
            elif t < 0.75:
                torso = "Body rises on the uppercut line. Chest opens, head tilts back slightly, facing RIGHT."
                near_arm = "Near arm drives a rising uppercut. Fist climbs past the chin toward the sky."
                far_arm = "Far arm pulls down and back for torque."
                near_leg = "Near leg uncoils and may leave the floor at the top."
                far_leg = "Far leg pushes, then trails as the body hangs."
            else:
                torso = "Hang then drop. Torso comes down toward guard, facing RIGHT."
                near_arm = "Uppercut fist falls back to a high guard."
                far_arm = "Far arm returns to ribs."
                near_leg = "Near foot finds the ground."
                far_leg = "Far foot plants into stance."
        elif t < 0.35:
            near_arm = "Near fist chambers at the hip or cheek, ready to fire."
            far_arm = "Far arm stays in guard."
        elif t < 0.7:
            torso = "Torso rotates into the hit. Weight shifts forward, facing RIGHT."
            near_arm = "Near arm extends into readable contact. Fist is the strike."
            far_arm = "Far arm retracts for counter-rotation."
            near_leg = "Near foot drives off the ground."
            far_leg = "Far leg braces."
        else:
            near_arm = "Punching arm retracts to guard."
            far_arm = "Far arm fills the guard."
            torso = "Torso unwinds toward the standing guard, facing RIGHT."
    if block:
        near_arm = "Near forearm high, covering the head."
        far_arm = "Far forearm covers the body."
        torso = "Torso leans slightly back behind the guard, facing RIGHT."
        if crouch:
            torso = "Low compact guard. Head behind the arms, hips down, facing RIGHT."
    if hit:
        torso = "Involuntary hit. Body reacts; this is not a chosen attack. Facing RIGHT."
        near_arm = "Near arm flies loose, not attacking."
        far_arm = "Far arm limp or covering."
        if "knockout" in key:
            torso = "Grounded settle. Head toward the floor. Stays down."
            near_leg = "Legs crumpled on the floor."
            far_leg = "Legs stay down. No getup."
    if "flip" in low or "somersault" in low:
        torso = "Drawn flip pose — the game will not rotate this sprite. Face the RIGHT side of the canvas."
        near_arm = "Near arm tucked or trailing the rotation."
        far_arm = "Far arm tucked or trailing."
        near_leg = "Near leg tucked with the flip. Foot off the floor."
        far_leg = "Far leg tucked with the flip. Foot off the floor."
    return _row(beat, torso, near_arm, far_arm, near_leg, far_leg)


def _idle(count: int) -> list[dict]:
    return _stretch(
        [
            _row(
                "Guarded standing loop. Weight even, feet planted, facing RIGHT.",
                "Torso upright with a slight fighting lean. Head level.",
                "Near arm in a compact guard, fist by the cheek, small living twitch.",
                "Far arm guards the ribs.",
                "Near foot planted, knee soft.",
                "Far foot planted, sharing the weight.",
            ),
            _row(
                "Breath and weight shift a little toward the near foot.",
                "Chest rises a hair. Chin level, facing RIGHT.",
                "Near guard fist eases forward a few pixels.",
                "Far elbow settles in.",
                "Near knee bends a little more.",
                "Far leg straightens as it takes less weight.",
            ),
            _row(
                "Settle back through center. Same person, same stance.",
                "Torso returns to the first guard. Head still facing RIGHT.",
                "Near arm returns toward the cheek guard.",
                "Far arm matches.",
                "Near foot flat.",
                "Far foot flat.",
            ),
            _row(
                "Opposite weight shift, still a loop, never a new costume.",
                "Slight lean the other way. Head facing RIGHT.",
                "Near hand twitches in idle language that belongs to this body.",
                "Far hand stays on the body guard.",
                "Near leg straightens.",
                "Far knee softens.",
            ),
        ],
        count,
    )


def _walk(count: int, back: bool = False) -> list[dict]:
    way = "backward, still facing RIGHT" if back else "forward, facing RIGHT"
    plant = "Retreating plant. Heel then toe, guarded." if back else "Forward plant. Heel then toe."
    return _stretch(
        [
            _row("In-place %s. Contact: one foot down." % way, "Torso stacked over the plant, facing RIGHT.", "Near arm opposite the stepping leg.", "Far arm swings the other way.", "Near foot contacts the ground.", "Far foot still passing."),
            _row("Compression on the plant foot.", "Hips drop a little over the plant.", "Arms at mid-swing.", "Opposite arm counters.", "Plant knee bends.", "Passing knee lifts."),
            _row("Passing position. Both knees bent, in place.", "Torso faces RIGHT, no slide.", "Arms reverse.", "Opposite arm reverse.", "Passing thigh comes through.", "Plant starts to push."),
            _row("Lift into the next step.", "Torso rises a hair.", "Arms complete the swing.", "Opposite arm completes.", "Lifted foot leaves.", "New plant prepares."),
            _row(plant, "Torso over the new plant.", "Arms opposite again.", "Counter swing.", "New contact.", "Old plant peels off."),
            _row("Return toward the first step without duplicating it.", "Torso recenters, facing RIGHT.", "Arms ease toward the opening swing.", "Counter eases.", "Feet trade.", "Stance still the walk."),
        ],
        count,
    )


def _jump6() -> list[dict]:
    return [
        _row("Cel 1: crouch load, feet planted.", "Torso folds, hips down, head tucks, facing RIGHT.", "Near arm swings back to load.", "Far arm swings back.", "Near knee deeply bent, foot planted.", "Far knee deeply bent, foot planted."),
        _row("Cel 2: takeoff, feet leaving the floor.", "Body stretches up, facing RIGHT.", "Near arm throws up.", "Far arm throws up.", "Near foot just leaving.", "Far foot just leaving."),
        _row("Cel 3: apex, knees tucked, feet off the floor.", "Airborne tuck. Chin down, facing RIGHT.", "Near arm hugs in.", "Far arm hugs in.", "Near knee to chest, foot off the floor.", "Far knee to chest, foot off the floor."),
        _row("Cel 4: descending, legs reaching down.", "Torso opens, looking down-right.", "Near arm out for balance.", "Far arm out for balance.", "Near leg reaches for the floor, still airborne.", "Far leg reaches for the floor, still airborne."),
        _row("Cel 5: landing compression, feet planted.", "Hips drop, torso compact, facing RIGHT.", "Near arm checks the landing.", "Far arm checks the landing.", "Near knee deeply bent, foot planted.", "Far knee deeply bent, foot planted."),
        _row("Cel 6: recover to standing guard, feet planted.", "Torso rises to the idle lean, facing RIGHT.", "Near arm back to cheek guard.", "Far arm back to rib guard.", "Near foot planted.", "Far foot planted."),
    ]


def _flip_forward() -> list[dict]:
    return [
        _row("Cels 1: takeoff. Torso leans FORWARD, legs trailing behind.", "Torso and head lean forward over the front foot, facing RIGHT.", "Arms reach forward.", "Far arm reaches forward.", "Near leg still planted, starting to push.", "Far trailing leg already lifting behind."),
        _row("Rise. More lean forward, both legs trailing, higher.", "Chest over the knees, facing RIGHT.", "Arms forward.", "Far arm forward.", "Near foot leaving, trailing.", "Far foot kicked up behind, off the floor."),
        _row("Highest rise before the tuck. Body forward, legs behind.", "Torso more horizontal, facing RIGHT.", "Arms still forward.", "Far arm still forward.", "Both legs trail behind, knees bent, feet off the floor.", "Trailing feet high behind the hips."),
        _row("Cel 4: tuck. Knees to chest, chin down. Apex starts.", "Compact ball, facing RIGHT.", "Arms hug the shins.", "Far arm hugs in.", "Near knee tucked, foot off the floor.", "Far knee tucked, foot off the floor."),
        _row("Front flip 1/4: head dives forward and down. Drawn pose, not a rotated sticker.", "Head down, back starting to show, facing the RIGHT side of the canvas.", "Near arm tucked.", "Far arm tucked.", "Legs tucked, off the floor.", "Legs tucked, off the floor."),
        _row("Front flip 2/4: upside-down tuck.", "Upside-down. Spine curves. Drawn limbs, not a spun idle.", "Arms stay tucked.", "Arms stay tucked.", "Knees to chest, off the floor.", "Knees to chest, off the floor."),
        _row("Front flip 3/4: coming back up the far side.", "Head coming up, still a drawn rotation.", "Arms begin to open.", "Far arm begins to open.", "Legs still tucked, off the floor.", "Legs still tucked, off the floor."),
        _row("Front flip 4/4: nearly upright, flip finishing.", "Almost upright, facing RIGHT.", "Arms opening.", "Far arm opening.", "Legs starting to drop, still off the floor.", "Legs starting to drop, still off the floor."),
        _row("Cel 9: open out. Legs swing down, ready to land.", "Body unfolds, facing RIGHT.", "Arms out.", "Far arm out.", "Legs swing down, off the floor.", "Legs swing down, off the floor."),
        _row("Descent. Legs reaching for the floor.", "Still leaning a little forward, facing RIGHT.", "Arms out for balance.", "Far arm out.", "Legs reaching down, off the floor.", "Legs reaching down, off the floor."),
        _row("Fall continues. Feet hunting the ground.", "Torso preparing to brake, facing RIGHT.", "Arms back a little.", "Far arm back.", "Legs almost long, still off the floor.", "Legs almost long, still off the floor."),
        _row("Land contact. Legs slightly FORWARD, torso slightly BACK to brake. Feet planted.", "Torso leans back to kill momentum, facing RIGHT.", "Arms check forward.", "Far arm checks.", "Near foot plants, leg forward of the hips.", "Far foot plants, leg forward of the hips."),
        _row("Land compress. Knees bent deep, torso still back. Feet planted.", "Hips drop, facing RIGHT.", "Arms close to the body.", "Far arm close.", "Deep bend, foot planted.", "Deep bend, foot planted."),
        _row("Recover to standing guard. Feet planted.", "Rise to idle lean, facing RIGHT.", "Near guard.", "Far guard.", "Near foot planted.", "Far foot planted."),
    ]


def _flip_back() -> list[dict]:
    return [
        _row("Takeoff. Torso leans BACK, legs thrown FORWARD, still facing RIGHT.", "Hips push back, chin toward the opponent on the right.", "Arms throw back.", "Far arm throws back.", "Near leg starts forward, foot leaving.", "Far leg thrown forward in front of the body."),
        _row("Rise. More lean back, both legs forward, still facing the opponent.", "Chest open to the right, hips back.", "Arms back.", "Far arm back.", "Near foot off the floor, in front.", "Far foot off the floor, in front."),
        _row("Highest rise before tuck. Body back, legs forward.", "Torso leans farther back, facing RIGHT.", "Arms back.", "Far arm back.", "Legs forward, off the floor.", "Legs forward, off the floor."),
        _row("Tuck. Knees to chest. Apex starts. Still facing RIGHT.", "Compact, chin toward opponent.", "Arms hug in.", "Far arm hugs in.", "Knees tucked, off the floor.", "Knees tucked, off the floor."),
        _row("Backflip 1/4: head goes back and down. Drawn pose, never a rotated sticker.", "Head back, still the RIGHT-facing character.", "Arms tucked.", "Arms tucked.", "Legs tucked, off the floor.", "Legs tucked, off the floor."),
        _row("Backflip 2/4: upside-down tuck.", "Upside-down. Drawn limbs.", "Arms tucked.", "Arms tucked.", "Knees to chest, off the floor.", "Knees to chest, off the floor."),
        _row("Backflip 3/4: coming back up the far side.", "Head coming up, facing toward the opponent again.", "Arms begin to open.", "Far arm begins to open.", "Legs tucked, off the floor.", "Legs tucked, off the floor."),
        _row("Backflip 4/4: nearly upright.", "Almost upright, facing RIGHT.", "Arms opening.", "Far arm opening.", "Legs dropping, off the floor.", "Legs dropping, off the floor."),
        _row("Open out facing the opponent. Legs reach down.", "Facing RIGHT again.", "Arms out.", "Far arm out.", "Legs down, off the floor.", "Legs down, off the floor."),
        _row("Descent. Torso still back, legs forward, reaching down.", "Torso back, facing RIGHT.", "Arms out.", "Far arm out.", "Legs forward and down, off the floor.", "Legs forward and down, off the floor."),
        _row("Fall continues toward the landing.", "Still back-leaning, facing RIGHT.", "Arms brace.", "Far arm braces.", "Legs long, off the floor.", "Legs long, off the floor."),
        _row("Land contact. Legs forward, torso back, braced skid. Feet planted.", "Torso back to brake, facing RIGHT.", "Arms check.", "Far arm checks.", "Near foot plants forward.", "Far foot plants forward."),
        _row("Land compress. Knees deep. Feet planted.", "Hips drop, facing RIGHT.", "Arms in.", "Far arm in.", "Deep bend, planted.", "Deep bend, planted."),
        _row("Recover to standing guard. Feet planted.", "Idle lean, facing RIGHT.", "Near guard.", "Far guard.", "Planted.", "Planted."),
    ]


def _uppercut(count: int, timing=None) -> list[dict]:
    startup = [
        _row("Dip / load. Unique rising-uppercut start — not a jab, not crouch heavy.", "Deep dip. Knees bent, hips low, shoulders drop, facing RIGHT.", "Near punching fist chambers low behind the hip.", "Far arm covers the head.", "Near knee bent, foot planted.", "Far knee bent, planted as the base."),
        _row("Coil. Hips still down, punching shoulder loaded.", "Torso wound, chin tucked, facing RIGHT.", "Near fist tighter to the hip, elbow back.", "Far elbow in.", "Weight sits on the balls of the feet.", "Far plant holds."),
        _row("Hips start to drive. Fist still below the navel.", "Chest still low, facing RIGHT.", "Near fist begins a short upward travel.", "Far arm still covering.", "Near knee starts to straighten.", "Far plant pushes."),
        _row("Start the rise. Hips drive up; fist still below the chest.", "Chest starts to lift, facing RIGHT.", "Near fist travels up the body line.", "Far arm starts to pull down.", "Near leg uncoiling, foot still down.", "Far leg pushing."),
    ]
    contact = [
        _row("Fist passes the belt. This is the uppercut, not a standing punch.", "Body on the uppercut line, facing RIGHT.", "Near fist at solar plexus height, rising.", "Far arm yanking down.", "Near heel light.", "Far leg driving."),
        _row("Readable contact. Rising uppercut — fist climbing past the chin.", "Chest open, head tilting back, facing RIGHT.", "Near arm drives up. Fist is the strike, below full lock.", "Far arm yanks down and back for torque.", "Near foot may start to leave.", "Far leg still driving."),
        _row("Shoulder and fist rise together. Opponent's chin line.", "Torso stretching up, facing RIGHT.", "Near fist at head height, still rising.", "Far arm fully back.", "Near foot leaving.", "Far foot on the toes."),
        _row("Full extension. Fist at the top of the arc.", "Torso stretched up and slightly back, facing RIGHT.", "Near arm almost straight up in the uppercut.", "Far arm fully back.", "Near foot off or barely skimming.", "Far foot pushing off."),
        _row("Hang at the top so a jump-cancel reads. Still this uppercut, not a jump idle.", "Highest stretch, airborne or nearly, facing RIGHT.", "Near fist hangs at the peak.", "Far arm still back.", "Legs trail long, off or light on the floor.", "Legs trail."),
    ]
    recover = [
        _row("Start down from the hang. Fist still high.", "Torso begins to drop, facing RIGHT.", "Near fist starts to fall toward a high guard.", "Far arm comes in.", "Legs reach for the ground.", "Legs reach."),
        _row("Coming down. Uppercut over, body dropping.", "Hips lowering, facing RIGHT.", "Near arm falling to a high guard.", "Far arm finding the ribs.", "Feet hunting the floor.", "Feet hunting the floor."),
        _row("Landing from the uppercut. Feet find the floor.", "Hips drop, facing RIGHT.", "Near arm to high guard.", "Far arm to ribs.", "Near foot plants.", "Far foot plants."),
        _row("Compress after the land, then rise.", "Short crouch from the land, facing RIGHT.", "Guard held.", "Guard held.", "Knees bent, planted.", "Knees bent, planted."),
        _row("Recover to guard. End of the uppercut, not a new move.", "Standing fighting lean, facing RIGHT.", "Near cheek guard.", "Far rib guard.", "Planted.", "Planted."),
    ]
    return _phased(count, startup, contact, recover, timing=timing)


def _jab(count: int, timing=None) -> list[dict]:
    return _phased(
        count,
        [
            _row("Startup. Short straight jab. Compact near-side chamber — not a hook, not a kick.", "Slight lean, facing RIGHT.", "Near fist at the cheek, about to fire a short straight.", "Far arm stays in guard.", "Feet planted, near foot ready to inch.", "Far foot planted."),
            _row("Hand leaves the guard on a straight line.", "Torso begins a small rotation, facing RIGHT.", "Near fist travels forward, elbow still bent.", "Far elbow in.", "Near foot presses.", "Far foot braces."),
        ],
        [
            _row("Readable contact. Short straight, arm not quite locked.", "Weight forward a little, facing RIGHT.", "Near arm extended in a jab. Fist is the hit.", "Far arm still guarding.", "Near foot planted.", "Far foot planted."),
        ],
        [
            _row("Retract the jab.", "Torso unwinds, facing RIGHT.", "Near fist snaps back toward the cheek.", "Far arm holds.", "Feet recover.", "Feet recover."),
            _row("Back to guard. First three cels of this clip stay unique vs the cross and hook.", "Idle lean, facing RIGHT.", "Near cheek guard.", "Far rib guard.", "Planted.", "Planted."),
        ],
        timing=timing,
    )


def _cross(count: int, timing=None) -> list[dict]:
    return _phased(
        count,
        [
            _row("Startup. Rear-hand straight punch, a boxing cross. Other fist, other hip. No crucifix, no plus sign, nothing pulled out. Opening must not match the jab.", "Torso winds the far shoulder back, facing RIGHT.", "Near arm stays as the guard.", "Far fist chambers at the far cheek, empty hand.", "Weight loads the far foot.", "Far foot plants."),
        ],
        [
            _row("Contact. The rear fist shoots straight. That punch is the hit. Not an object.", "Torso rotates hard, facing RIGHT.", "Near arm pulls back as counter.", "Far arm extends, fist is the hit. Empty hand, no cross symbol.", "Near foot pivots.", "Far foot drives."),
        ],
        [
            _row("Recover. Cross comes home. Not a jab.", "Torso unwinds, facing RIGHT.", "Near guard returns.", "Far fist returns.", "Feet even up.", "Feet even up."),
        ],
        timing=timing,
    )


def _hook(count: int, timing=None) -> list[dict]:
    return _phased(
        count,
        [
            _row("Startup. Wide hook ender. Curved swing bigger than the jab or cross.", "Torso coils, rear shoulder loads, facing RIGHT.", "Near fist drops and loops out to the side.", "Far arm guards.", "Feet plant for a wide arc.", "Feet plant."),
        ],
        [
            _row("Contact. Hook at the side of the head line, wide arc.", "Torso rotates through, facing RIGHT.", "Near arm bent, fist whipping the hook.", "Far arm back.", "Pivot on the balls of the feet.", "Pivot."),
        ],
        [
            _row("Recover from the hook. Not another jab.", "Torso comes back, facing RIGHT.", "Near arm returns from the wide path.", "Far guard.", "Feet recover.", "Feet recover."),
        ],
        timing=timing,
    )


def _elbow(count: int, timing=None) -> list[dict]:
    return _phased(
        count,
        [
            _row("Startup. Close rising elbow. Bent-arm in-fighting — not a punch-chain copy.", "Torso closes distance, facing RIGHT.", "Near elbow chambers beside the ribs, fist by the ear.", "Far arm covers.", "Feet step in, still planted.", "Feet planted."),
        ],
        [
            _row("Contact. Rising elbow is the strike. Forearm up, fist not the hit.", "Torso lifts into the elbow, facing RIGHT.", "Near elbow drives up and forward.", "Far arm pulls down.", "Knees drive.", "Knees drive."),
        ],
        [
            _row("Recover the elbow to guard.", "Torso settles, facing RIGHT.", "Near elbow drops back to guard.", "Far guard.", "Feet recover.", "Feet recover."),
        ],
        timing=timing,
    )


def _kick(count: int, timing=None, sweep: bool = False, air: bool = False) -> list[dict]:
    if sweep:
        startup = [
            _row("Sweep startup 1. Hips drop. Sweeping heel slides out. Not a punch.", "Hips drop, torso compact, facing RIGHT.", "Arms start out for balance.", "Far arm starts out.", "Near plant sits low.", "Far sweeping heel leaves, still close."),
            _row("Sweep startup 2. Chamber low. Sweeping leg coils along the floor line.", "Torso compact, facing RIGHT.", "Arms out for balance.", "Far arm out.", "Near plant low.", "Far sweeping leg chambers low."),
        ]
        contact = [
            _row("Sweep contact 1. Sweeping leg travels along the floor. Reach growing.", "Torso counter-leans, facing RIGHT.", "Arms counter high.", "Far arm counter high.", "Plant bent, foot flat.", "Sweeping leg stretching along the floor."),
            _row("Sweep contact 2. Clear trip reach. Leg is the hit, along the floor.", "Torso fully countered, facing RIGHT.", "Arms high.", "Far arm high.", "Plant locked low.", "Sweeping leg fully extended along the floor."),
        ]
        recover = [
            _row("Sweep recover 1. Sweeping leg starts to fold back. Still low.", "Torso still low, facing RIGHT.", "Arms coming in.", "Far arm coming in.", "Plant still low.", "Sweeping leg folding."),
            _row("Sweep recover 2. Sit or stand back into stance, not a punch.", "Torso comes up, facing RIGHT.", "Arms back to guard.", "Far guard.", "Plant recovers.", "Sweeping leg returns."),
        ]
    elif air:
        startup = [
            _row("Air kick startup 1. Hip winds. Kicking knee tucks. Feet off the floor. Never a punch.", "Airborne, hips starting to wind, facing RIGHT.", "Arms start to counter.", "Far arm starts to counter.", "Near knee tucks, foot off the floor.", "Far kicking knee chambers, foot off the floor."),
            _row("Air kick startup 2. Chamber. Hip and leg. Still airborne.", "Airborne, hips wound, facing RIGHT.", "Arms counter.", "Far arm counters.", "Near knee tucked, off the floor.", "Far kicking leg chambered, off the floor."),
        ]
        contact = [
            _row("Air kick contact 1. Leg snapping out. Feet off the floor.", "Hips squaring into the kick, facing RIGHT.", "Arms back for balance.", "Far arm back.", "Plant-side leg tucks, off the floor.", "Kicking shin traveling, off the floor."),
            _row("Air kick contact 2. Readable full leg extension. The LEG is the hit. Feet off the floor.", "Hips square, facing RIGHT.", "Arms fully back.", "Far arm fully back.", "Plant-side tucked, off the floor.", "Kicking leg fully extended, off the floor."),
        ]
        recover = [
            _row("Air kick recover 1. Leg starts back. Still airborne.", "Torso recentering, facing RIGHT.", "Arms coming in.", "Far arm coming in.", "Both feet off the floor.", "Kicking leg retracting, off the floor."),
            _row("Air kick recover 2. Chamber closes. Still airborne, not a land.", "Torso recents, facing RIGHT.", "Arms in.", "Far arm in.", "Both feet off the floor.", "Kicking leg back, off the floor."),
        ]
    else:
        startup = [
            _row("Kick startup 1. Weight onto the plant. Kicking heel lifts. The LEG will strike — never a punch.", "Torso starts to wind away, facing RIGHT.", "Near arm begins to counter back.", "Far arm opens a little for balance.", "Near plant takes the weight, foot flat.", "Far kicking heel peels off the floor."),
            _row("Kick startup 2. Chamber. Knee high, hips coil away, torso counters.", "Torso winds farther, facing RIGHT.", "Near arm counters back.", "Far arm opens for balance.", "Near plant loaded.", "Far kicking leg chambers, knee high, heel tucked."),
            _row("Kick startup 3. Chamber peaks. Shin still back. Hips start to unwind.", "Hips coiled, facing RIGHT.", "Near arm fully back.", "Far arm wide for balance.", "Plant locked.", "Far shin still chambered, about to snap."),
        ]
        contact = [
            _row("Kick contact 1. Hip snaps. Shin comes through. Almost extended.", "Hips start to rotate into the kick, facing RIGHT.", "Near arm thrown back.", "Far arm guards.", "Plant driving.", "Kicking shin traveling toward full reach."),
            _row("Kick contact 2. Full extension. The LEG is the hit. Foot or shin at max reach.", "Hips rotated, torso counters, facing RIGHT.", "Near arm fully back for counterweight.", "Far arm guards.", "Plant leg locked.", "Kicking leg fully extended — this is the strike."),
            _row("Kick contact 3. Over-extend a hair. Hip still open. Not recovery yet.", "Torso still countered, facing RIGHT.", "Near arm still back.", "Far arm still out.", "Plant still locked.", "Kicking leg past the peak, still the hit pose."),
        ]
        recover = [
            _row("Kick recover 1. Kicking leg starts to drop. Hip still open.", "Torso begins to unwind, facing RIGHT.", "Near arm starts in.", "Far arm starts in.", "Plant still loaded.", "Kicking leg dropping from extension."),
            _row("Kick recover 2. Knee folding back. Torso unwinding toward guard.", "Torso unwinds, facing RIGHT.", "Near arm toward cheek guard.", "Far arm toward ribs.", "Plant recovering.", "Kicking knee folding, foot coming down."),
            _row("Kick recover 3. Almost stance. Kicking foot finding the floor.", "Toward idle lean, facing RIGHT.", "Near guard arriving.", "Far guard arriving.", "Plant even.", "Kicking foot hunting the ground."),
            _row("Kick recover 4. Guard. Last pose of this kick — not a copy of idle.", "Fighting lean, facing RIGHT.", "Near cheek guard.", "Far rib guard.", "Both feet planted.", "Both feet planted."),
        ]
    return _phased(count, startup, contact, recover, timing=timing)


def _heavy(count: int, timing=None) -> list[dict]:
    return _phased(
        count,
        [
            _row("Startup. Committed heavy blow with a large wind-up. Not a bigger jab.", "Torso loads far back, facing RIGHT.", "Near fist drops low and back.", "Far arm loads.", "Weight sits on the rear foot.", "Rear foot planted."),
            _row("Still winding. Shoulders turn, hips lag, then catch up.", "Bigger coil, facing RIGHT.", "Punching arm farther back.", "Far arm farther back.", "Knees bent.", "Knees bent."),
        ],
        [
            _row("Contact. Full heavy extension. Whole body in the blow.", "Torso rotates through, facing RIGHT.", "Near (or far) striking arm at full committed reach.", "Opposite arm back.", "Drive leg extended.", "Brace leg."),
        ],
        [
            _row("Follow-through then recover. Heavy does not freeze at contact.", "Torso over-rotates then catches, facing RIGHT.", "Striking arm comes home slowly.", "Opposite fills guard.", "Feet restep.", "Feet restep."),
            _row("Guard. End of the heavy.", "Idle lean, facing RIGHT.", "Near guard.", "Far guard.", "Planted.", "Planted."),
        ],
        timing=timing,
    )


def _block(count: int, crouch: bool = False) -> list[dict]:
    if crouch:
        beats = [
            _row("Compact low guard from crouch. Own drawings — not stand-block frames.", "Hips down, head behind the arms, facing RIGHT.", "Near forearm covers the head from a crouch.", "Far forearm covers the body.", "Knees bent, feet planted.", "Knees bent, feet planted."),
            _row("Low guard living loop. Tiny settle, still crouched.", "Stays crouched, facing RIGHT.", "Near guard eases.", "Far guard eases.", "Feet planted.", "Feet planted."),
            _row("Low guard pulse the other way. Loop, never a freeze.", "Stays crouched, facing RIGHT.", "Near guard firms.", "Far guard firms.", "Feet planted.", "Feet planted."),
        ]
    else:
        beats = [
            _row("High guard loop, slight lean back. Living loop, not a freeze of idle.", "Torso behind the arms, facing RIGHT.", "Near forearm high.", "Far forearm covers the body.", "Feet planted.", "Feet planted."),
            _row("Guard settles a little. Still standing block.", "Slight lean back, facing RIGHT.", "Near guard eases.", "Far guard eases.", "Planted.", "Planted."),
            _row("Guard firms again. Loop without duplicating the first cel.", "Lean back, facing RIGHT.", "Near guard firms.", "Far guard firms.", "Planted.", "Planted."),
        ]
    return _stretch(beats, count)


def _hit(count: int, heavy: bool = False, ko: bool = False, air: bool = False, tumble: bool = False) -> list[dict]:
    if ko:
        return _stretch(
            [
                _row("Knockout start. Grounded. Hit takes the legs.", "Torso folds, facing RIGHT.", "Arms lose the guard.", "Far arm limp.", "Knees buckle, still on the floor line.", "Knees buckle."),
                _row("Going down. Not an air pose.", "Torso closer to the floor.", "Arms dangling.", "Far arm dangling.", "Hips drop.", "Legs collapsing."),
                _row("Floor settle. Stays down. No getup.", "Head toward the floor.", "Arms on the floor.", "Far arm on the floor.", "Legs crumpled.", "Legs crumpled."),
                _row("Stays down. Last knockout poses do not stand up.", "Still on the floor.", "Still down.", "Still down.", "Still down.", "Still down."),
            ],
            count,
        )
    if tumble:
        return _stretch(
            [
                _row("Air tumble. New crumpled pose. Limbs out of phase. Feet off the floor. Not knockout.", "Ragdoll fold, facing the RIGHT side of the canvas. Drawn, not spun.", "Near arm flops out of phase.", "Far arm flops a different way.", "Near leg folds, off the floor.", "Far leg folds differently, off the floor."),
                _row("Tumble continues. Different crumple. Still airborne.", "Different fold.", "Different arm.", "Different arm.", "Different leg, off the floor.", "Different leg, off the floor."),
                _row("Tumble loop-out toward the first crumple, without copying it.", "Another new fold.", "Another arm.", "Another arm.", "Off the floor.", "Off the floor."),
            ],
            count,
        )
    if air:
        start = "Launched crumple. Body folds through the hips." if heavy else "Small involuntary airborne pop. Loose arms, folding legs."
        return _stretch(
            [
                _row(start + " Feet off the floor. Drawn hit, not a spun idle.", "Involuntary. Facing RIGHT side of canvas.", "Near arm flies loose.", "Far arm loose.", "Legs folding, off the floor.", "Legs folding, off the floor."),
                _row("Air hit continues. New drawing. Still off the floor.", "Fold changes.", "Arms change.", "Arms change.", "Off the floor.", "Off the floor."),
                _row("Air hit eases. Still airborne, still not knockout.", "Body less folded.", "Arms less wild.", "Arms less wild.", "Off the floor.", "Off the floor."),
            ],
            count,
        )
    start = "Grounded strong stagger. Body folds, weight back." if heavy else "Grounded small flinch. Head snaps, shoulders fold."
    return _phased(
        count,
        [_row(start + " Drawn hit, not a spun idle.", "Involuntary, facing RIGHT.", "Near arm loses the pose.", "Far arm loses the pose.", "Weight rocks back, feet still down.", "Feet still down.")],
        [_row("Hit peak. Catch has not started yet.", "Folded, facing RIGHT.", "Arms wide or covering.", "Arms wide or covering.", "Stagger stance.", "Stagger stance.")],
        [_row("Catch balance, guarded recovery. Not knockout.", "Torso finds the guard, facing RIGHT.", "Near guard returns.", "Far guard returns.", "Feet under the body.", "Feet under the body.")],
    )


def _crouch_loop(count: int) -> list[dict]:
    return _stretch(
        [
            _row("Compact crouch. Feet on the ground. Body shorter than standing.", "Hips down, torso compact, head readable, facing RIGHT.", "Near arm in a low guard.", "Far arm in a low guard.", "Near knee deeply bent, foot planted.", "Far knee deeply bent, foot planted."),
            _row("Crouch living motion. Stays crouched.", "Still low, facing RIGHT.", "Near hand twitches in this body's crouch language.", "Far hand stays.", "Feet planted.", "Feet planted."),
            _row("Crouch loop-out toward the first crouch, without standing up.", "Still crouched, facing RIGHT.", "Guard eases.", "Guard eases.", "Planted.", "Planted."),
        ],
        count,
    )


def _air_punch(count: int, size: str = "light") -> list[dict]:
    if size == "heavy":
        beat = "Biggest airborne heavy swing with committed follow-through. Distinct from j.M. Feet off the floor."
        contact = "Air heavy contact. Wide committed swing. Feet off the floor."
    elif size == "medium":
        beat = "Air medium / cross. Stronger torso rotation. Distinct from j.L and j.H. Feet off the floor."
        contact = "Air medium contact. Rotating cross. Feet off the floor."
    else:
        beat = "Compact airborne jab. Distinct from the other three air attacks. Feet off the floor."
        contact = "Air jab contact. Short straight. Feet off the floor."
    return _phased(
        count,
        [_row("Air startup. " + beat, "Airborne, facing RIGHT.", "Near arm chambers.", "Far arm guards.", "Feet off the floor.", "Feet off the floor.")],
        [_row(contact, "Airborne rotation, facing RIGHT.", "Striking arm extends.", "Opposite arm counters.", "Feet off the floor.", "Feet off the floor.")],
        [_row("Air recover. Still off the floor.", "Airborne, facing RIGHT.", "Arm returns.", "Arm returns.", "Feet off the floor.", "Feet off the floor.")],
    )


def _crouch_strike(count: int, kind: str, timing=None) -> list[dict]:
    if kind == "light":
        return _phased(
            count,
            [_row("Low straight from crouch toward the opponent's legs. Fighter stays crouched.", "Hips down, facing RIGHT.", "Near fist chambers low.", "Far guard low.", "Knees bent, planted.", "Knees bent, planted.")],
            [_row("Crouch jab contact. Stays crouched.", "Still low, facing RIGHT.", "Near arm extends low.", "Far guard.", "Knees bent.", "Knees bent.")],
            [_row("Retract. Still crouched. Never stands up.", "Still low, facing RIGHT.", "Near arm back.", "Far guard.", "Knees bent.", "Knees bent.")],
            timing=timing,
        )
    return _phased(
        count,
        [_row("Low rising heavy from crouch. Launcher silhouette. Stays crouched. Not a sweep.", "Hips down, coil, facing RIGHT.", "Near fist loads low.", "Far guard.", "Knees bent, planted.", "Knees bent, planted.")],
        [_row("Crouch-heavy contact. Strike rises diagonally up and forward from a low guard. Head never reaches standing height.", "Still crouched, facing RIGHT.", "Near arm rising from the crouch.", "Far arm counters.", "Knees stay bent.", "Knees stay bent.")],
        [_row("Back to the same low crouch guard. Not a standing move.", "Crouched guard, facing RIGHT.", "Near low guard.", "Far low guard.", "Knees bent.", "Knees bent.")],
        timing=timing,
    )


def _special_kind(action: str, key: str) -> str:
    low = ("%s %s" % (key, action)).lower()
    for kind in ("projectile", "teleport", "parry", "grab", "divekick", "rising", "dash", "strike"):
        if kind in low:
            return kind
    if "vanish" in low:
        return "teleport"
    if "kick" in low or "sweep" in low:
        return "kick"
    if "uppercut" in low or "rising" in low:
        return "rising"
    return "strike"


def _kind_frames(kind: str, count: int, action: str, timing=None) -> list[dict]:
    beat = " ".join(str(action or "").split())[:240]
    if kind == "kick":
        return _kick(count, timing=timing)
    if kind in ("rising",) or "uppercut" in beat.lower():
        return _uppercut(count, timing=timing)
    if kind == "dash":
        return _phased(
            count,
            [_row("Named traveling dash. Low unique travel. Not run.", "Torso leans into the dash, facing RIGHT.", "Arms pump.", "Arms pump.", "Near foot pushing.", "Far foot passing.")],
            [_row("Dash travel pose. Distinct silhouette.", "Low lean, facing RIGHT.", "Arms back.", "Arms back.", "Stride.", "Stride.")],
            [_row("Brake and recover. Not a run loop.", "Torso comes up, facing RIGHT.", "Guard returns.", "Guard returns.", "Plant.", "Plant.")],
            timing=timing,
        )
    if kind == "divekick":
        return _phased(
            count,
            [_row("Named leaping overhead. Rise first.", "Going up, facing RIGHT.", "Arms up.", "Arms up.", "Legs gather, off the floor.", "Legs gather, off the floor.")],
            [_row("Descending strike. Distinct from j.K.", "Body diving, facing RIGHT.", "Arms back.", "Arms back.", "Striking leg long, off the floor.", "Other leg tucked, off the floor.")],
            [_row("Recover the dive.", "Opening out, facing RIGHT.", "Arms in.", "Arms in.", "Legs toward the floor.", "Legs toward the floor.")],
            timing=timing,
        )
    if kind == "teleport":
        return _phased(
            count,
            [_row("Named vanish. Flatten or dissolve. One body per cel.", "Facing RIGHT. One body.", "Limbs starting to flatten.", "Limbs starting to flatten.", "Feet at the same root.", "Feet at the same root.")],
            [_row("Most vanished. Still one figure, same root. No second body.", "Silhouette thins, facing RIGHT.", "Arms thinning.", "Arms thinning.", "Same root.", "Same root.")],
            [_row("Re-form at the same root.", "Solid again, facing RIGHT.", "Guard returns.", "Guard returns.", "Planted.", "Planted.")],
            timing=timing,
        )
    if kind == "parry":
        return _phased(
            count,
            [_row("Named counter. Brief defensive stance. No opponent.", "Brace, facing RIGHT.", "Near arm in the unique parry shape.", "Far arm braces.", "Feet planted.", "Feet planted.")],
            [_row("Unique blast-away from the parry. No opponent body.", "Release, facing RIGHT.", "Near arm fires the counter.", "Far arm counters.", "Feet planted.", "Feet planted.")],
            [_row("Recover the parry.", "Guard, facing RIGHT.", "Near guard.", "Far guard.", "Planted.", "Planted.")],
            timing=timing,
        )
    if kind == "projectile":
        return _phased(
            count,
            [_row("Named projectile. Fighter stays planted. Contained effect leaves the body. No opponent, no scenery.", "Planted, facing RIGHT.", "Near arm prepares the throw or shot.", "Far arm supports.", "Feet planted.", "Feet planted.")],
            [_row("Release. Effect leaves. Body stays.", "Planted, facing RIGHT.", "Near arm at release.", "Far arm at release.", "Planted.", "Planted.")],
            [_row("Recover. Still planted.", "Planted, facing RIGHT.", "Arm comes down.", "Arm comes down.", "Planted.", "Planted.")],
            timing=timing,
        )
    if kind == "grab":
        return _phased(
            count,
            [_row("Named command grab. Committed reaching slam pose. No opponent body.", "Torso lunges, facing RIGHT.", "Near arm reaches.", "Far arm reaches or loads.", "Lead foot plants.", "Rear foot pushes.")],
            [_row("Grab contact pose. Empty hands — no second person.", "Committed, facing RIGHT.", "Arms at the catch.", "Arms at the catch.", "Feet planted.", "Feet planted.")],
            [_row("Toss follow-through. Still no opponent in the art.", "Rotate through, facing RIGHT.", "Arms complete the throw path.", "Arms complete.", "Feet recover.", "Feet recover.")],
            timing=timing,
        )
    return _phased(
        count,
        [_row("Startup. %s" % beat, "Coiling, facing RIGHT.", "Near arm loads.", "Far arm loads.", "Feet plant.", "Feet plant.")],
        [_row("Readable contact. %s" % beat, "Extended, facing RIGHT.", "Striking side at contact.", "Opposite side counters.", "Drive leg.", "Brace leg.")],
        [_row("Recovery. %s" % beat, "Returning to guard, facing RIGHT.", "Near guard.", "Far guard.", "Planted.", "Planted.")],
        timing=timing,
    )


def _recipe(key: str, count: int, action: str, timing=None) -> list[dict]:
    numbered = _from_cel_numbers(action, count)
    if numbered:
        return [_limbs_for(key, beat, i, count) for i, beat in enumerate(numbered)]
    if key == "idle" or key == "select":
        frames = _idle(count)
        if key == "select":
            frames[0]["visual_beat"] = "Character-select showcase. Same fighter, slightly more posed than idle. " + frames[0]["visual_beat"]
        return frames
    if key == "walk_forward":
        return _walk(count, back=False)
    if key == "walk_backward":
        return _walk(count, back=True)
    if key == "run":
        frames = _walk(count, back=False)
        for fr in frames:
            fr["visual_beat"] = "Faster in-place run. " + fr["visual_beat"]
        return frames
    if key == "crouch":
        return _crouch_loop(count)
    if key == "jump":
        return _stretch(_jump6(), count)
    if key == "jump_forward":
        return _stretch(_flip_forward(), count)
    if key == "jump_backward":
        return _stretch(_flip_back(), count)
    if key == "uppercut":
        return _uppercut(count, timing=timing)
    if key == "light_quick":
        return _jab(count, timing=timing)
    if key == "light_b":
        return _cross(count, timing=timing)
    if key == "light_c":
        return _hook(count, timing=timing)
    if key == "elbow":
        return _elbow(count, timing=timing)
    if key == "heavy_b":
        return _kick(count, timing=timing)
    if key == "heavy_normal":
        return _heavy(count, timing=timing)
    if key == "low_sweep":
        return _kick(count, timing=timing, sweep=True)
    if key == "crouch_light":
        return _crouch_strike(count, "light", timing=timing)
    if key == "crouch_heavy":
        return _crouch_strike(count, "heavy", timing=timing)
    if key == "air_l":
        return _air_punch(count, "light")
    if key == "air_m":
        return _air_punch(count, "medium")
    if key == "air_h":
        return _air_punch(count, "heavy")
    if key == "air_k":
        return _kick(count, timing=timing, air=True)
    if key == "stand_block":
        return _block(count, crouch=False)
    if key == "crouch_block":
        return _block(count, crouch=True)
    if key == "light_hit_reaction":
        return _hit(count, heavy=False)
    if key == "heavy_hit_reaction":
        return _hit(count, heavy=True)
    if key == "knockout":
        return _hit(count, ko=True)
    if key == "air_hit_light":
        return _hit(count, air=True)
    if key == "air_hit_heavy":
        return _hit(count, heavy=True, air=True)
    if key == "air_tumble":
        return _hit(count, tumble=True)
    if key in ("dash", "chase"):
        return _kind_frames("dash", count, action, timing=timing)
    if key in ("teleport", "exchange"):
        return _kind_frames("teleport", count, action, timing=timing)
    if key in ("counter_parry", "air_parry"):
        return _kind_frames("parry", count, action, timing=timing)
    if key in ("throw", "crash"):
        return _kind_frames("grab", count, action, timing=timing)
    if key in ("grabbed", "thrown", "thrown_up"):
        return _hit(count, air=key != "grabbed", tumble=key == "thrown")
    if key == "charge":
        return _stretch(
            [
                _row("Forward pressure lean. Build and hold tension. Not a dash.", "Torso leans in, facing RIGHT.", "Near arm ready.", "Far arm ready.", "Near foot forward, planted.", "Far foot pushing, planted."),
                _row("Charge hold. Living tension.", "Still leaning, facing RIGHT.", "Arms taut.", "Arms taut.", "Planted.", "Planted."),
                _row("Charge loop-out, still a lean, not a dash.", "Lean eases a hair, facing RIGHT.", "Arms ease.", "Arms ease.", "Planted.", "Planted."),
            ],
            count,
        )
    if key == "intro":
        return _stretch(
            [
                _row("Round-start pose. Signature gesture.", "Showboat, facing RIGHT.", "Signature near arm.", "Signature far arm.", "Feet planted.", "Feet planted."),
                _row("Settle toward guard.", "Toward idle, facing RIGHT.", "Near guard arriving.", "Far guard arriving.", "Planted.", "Planted."),
            ],
            count,
        )
    if key in ("reflect", "surge", "parry_stun"):
        return _kind_frames("strike", count, action or catalog.ACTIONS.get(key, key), timing=timing)
    return _kind_frames(_special_kind(action, key), count, action or catalog.ACTIONS.get(key, key), timing=timing)


def _cache_path(folder: Path | None, key: str) -> Path | None:
    if folder is None:
        return None
    return Path(folder) / "plans" / ("%s.json" % key)


def load_cached(folder: Path | None, key: str, count: int) -> dict | None:
    path = _cache_path(folder, key)
    if path is None or not path.is_file():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None
    frames = list(data.get("frames") or [])
    if len(frames) != count:
        return None
    unique = {str(fr.get("visual_beat") or "") for fr in frames}
    if len(unique) < max(2, (count + 1) // 2):
        return None
    if any(not str(fr.get("from_last") or "") for fr in frames):
        return None
    for a, b in zip(frames, frames[1:]):
        if str(a.get("near_arm") or "") == str(b.get("near_arm") or "") and str(a.get("torso_and_head") or "") == str(b.get("torso_and_head") or ""):
            return None
    return _index(frames, key, count)


def save_cached(folder: Path | None, plan: dict) -> None:
    path = _cache_path(folder, str(plan.get("clip_key") or ""))
    if path is None:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(plan, indent=1), encoding="utf-8")


def drop_cached(folder: Path | None, key: str) -> None:
    path = _cache_path(folder, key)
    if path is not None:
        path.unlink(missing_ok=True)


def drop_all(folder: Path | None) -> None:
    if folder is None:
        return
    root = Path(folder) / "plans"
    if not root.is_dir():
        return
    for path in root.glob("*.json"):
        path.unlink(missing_ok=True)


def _kit_for(folder: Path | None, action: str) -> dict:
    if folder is not None:
        guide = gen_guide.load(folder)
        kit = guide.get("kit")
        if isinstance(kit, dict) and kit.get("clips"):
            return kit
    return fight_kit.infer(action)


def build(
    key: str,
    count: int,
    action: str,
    *,
    folder: Path | None = None,
    timing=None,
    force: bool = False,
) -> dict:
    count = max(1, int(count))
    if not force:
        cached = load_cached(folder, key, count)
        if cached:
            return cached
    family = gen_guide.FAMILIES.get(key) or catalog.ACTIONS.get(key) or key.replace("_", " ")
    text = " ".join(str(action or family).split())
    frames = _recipe(key, count, text, timing=timing)
    frames = fight_kit.stamp(frames, key, _kit_for(folder, text))
    while len(frames) < count:
        frames.append(dict(frames[-1] if frames else _limbs_for(key, family, len(frames), count)))
    plan = _index(frames, key, count)
    save_cached(folder, plan)
    return plan
