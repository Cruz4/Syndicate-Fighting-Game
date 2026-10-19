"""
Unique per-fighter voice bank. Each roster member has their own tract, pitch,
grit, spoken lines, and SAPI prosody — nothing is a pitch-shift of another.

  python generate_voices.py [--only byte_brawler]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import tempfile
import wave

import numpy as np

ROOT = r"G:\Reverse Engine Anything\Syndicate Fighting Game"
GAME = os.path.join(ROOT, "game")
OUT = os.path.join(GAME, "assets", "voice")
RATE = 22050

# Character-matched voice: tract + speech. Lines are theirs alone — no shared "take this".
# f0, grit, breath, vibrato_hz, buzz (0 sine .. 1 saw), gender,
# sapi_rate (-10..10), sapi_pitch_pct, voice_pref (name fragment or ""),
# formants [(hz, gain), ...],
# lines: hit0, hit1, heavy, effort, call0, call1, taunt, ko
CAST = {
    "byte_brawler": {
        "f0": 214, "grit": 0.12, "breath": 0.08, "vib": 7.5, "buzz": 0.25,
        "gender": "male", "rate": 4, "pitch": 18, "pref": "david",
        "formants": [(720, 0.55), (1450, 0.28), (2650, 0.16)],
        "hit0": "hn", "hit1": "tsk", "heavy": "ack", "effort": "ha",
        "call0": "Pixel Storm", "call1": "buffer overflow",
        "taunt": "glitch out", "ko": "reboot me",
    },
    "iron_bastion": {
        "f0": 92, "grit": 0.62, "breath": 0.04, "vib": 3.2, "buzz": 0.70,
        "gender": "male", "rate": -3, "pitch": -16, "pref": "david",
        "formants": [(420, 0.70), (980, 0.22), (1800, 0.08)],
        "hit0": "hnh", "hit1": "mm", "heavy": "ghh", "effort": "hrah",
        "call0": "Wrecking Rush", "call1": "iron wall",
        "taunt": "hold the line", "ko": "not yet",
    },
    "sauce_boss": {
        "f0": 128, "grit": 0.38, "breath": 0.10, "vib": 4.0, "buzz": 0.45,
        "gender": "male", "rate": 1, "pitch": -4, "pref": "david",
        "formants": [(540, 0.60), (1180, 0.26), (2200, 0.12)],
        "hit0": "oof", "hit1": "hey", "heavy": "gah", "effort": "hup",
        "call0": "Chef's Special", "call1": "extra sauce",
        "taunt": "order up", "ko": "kitchen's closed",
    },
    "nocturne": {
        "f0": 168, "grit": 0.18, "breath": 0.28, "vib": 5.4, "buzz": 0.20,
        "gender": "male", "rate": 0, "pitch": 6, "pref": "david",
        "formants": [(610, 0.42), (1380, 0.32), (2480, 0.18)],
        "hit0": "kh", "hit1": "ss", "heavy": "nnh", "effort": "hah",
        "call0": "Crimson Waltz", "call1": "night falls",
        "taunt": "fade with me", "ko": "sunrise",
    },
    "silent_verse": {
        "f0": 150, "grit": 0.06, "breath": 0.36, "vib": 2.1, "buzz": 0.08,
        "gender": "male", "rate": -2, "pitch": -2, "pref": "david",
        "formants": [(500, 0.35), (1600, 0.22), (2700, 0.10)],
        "hit0": "n", "hit1": "m", "heavy": "ah", "effort": "hm",
        "call0": "Verse Barrage", "call1": "breathe",
        "taunt": "listen", "ko": "silence",
    },
    "tidal_captain": {
        "f0": 138, "grit": 0.22, "breath": 0.16, "vib": 6.0, "buzz": 0.30,
        "gender": "male", "rate": 2, "pitch": 8, "pref": "david",
        "formants": [(580, 0.50), (1240, 0.28), (2360, 0.14)],
        "hit0": "oy", "hit1": "ha", "heavy": "whoa", "effort": "yah",
        "call0": "Anchors Aweigh", "call1": "full tide",
        "taunt": "all aboard", "ko": "man overboard",
    },
    "commodious_spells": {
        "f0": 146, "grit": 0.14, "breath": 0.12, "vib": 3.6, "buzz": 0.18,
        "gender": "male", "rate": 0, "pitch": 2, "pref": "david",
        "formants": [(560, 0.40), (1520, 0.30), (2600, 0.16)],
        "hit0": "tsh", "hit1": "oh", "heavy": "ngh", "effort": "so",
        "call0": "Many Faces", "call1": "mirror step",
        "taunt": "I already know you", "ko": "mask off",
    },
    "mudjaw": {
        "f0": 108, "grit": 0.72, "breath": 0.20, "vib": 2.8, "buzz": 0.80,
        "gender": "male", "rate": -2, "pitch": -12, "pref": "david",
        "formants": [(390, 0.75), (860, 0.20), (1640, 0.08)],
        "hit0": "grk", "hit1": "ph", "heavy": "rahh", "effort": "huh",
        "call0": "Mud Slide", "call1": "eat dirt",
        "taunt": "get filthy", "ko": "buried",
    },
    "chrome_fang": {
        "f0": 142, "grit": 0.34, "breath": 0.06, "vib": 8.0, "buzz": 0.55,
        "gender": "male", "rate": 1, "pitch": 0, "pref": "david",
        "formants": [(640, 0.48), (1720, 0.34), (3100, 0.20)],
        "hit0": "kss", "hit1": "tch", "heavy": "clang", "effort": "hyah",
        "call0": "Chrome Bite", "call1": "steel teeth",
        "taunt": "shine on", "ko": "rusted",
    },
    "ampstorm": {
        "f0": 178, "grit": 0.26, "breath": 0.14, "vib": 9.2, "buzz": 0.40,
        "gender": "male", "rate": 3, "pitch": 12, "pref": "david",
        "formants": [(680, 0.46), (1480, 0.30), (2800, 0.18)],
        "hit0": "yeah", "hit1": "uh", "heavy": "woah", "effort": "drop",
        "call0": "Amp Drop", "call1": "one two",
        "taunt": "turn it up", "ko": "static",
    },
    "gold_jackal": {
        "f0": 100, "grit": 0.28, "breath": 0.08, "vib": 3.0, "buzz": 0.35,
        "gender": "male", "rate": -1, "pitch": -10, "pref": "david",
        "formants": [(460, 0.58), (1100, 0.24), (2000, 0.10)],
        "hit0": "hm", "hit1": "tsk", "heavy": "hah", "effort": "mine",
        "call0": "Gold Rush", "call1": "paid in full",
        "taunt": "you can't afford this", "ko": "bankrupt",
    },
    "redline": {
        "f0": 196, "grit": 0.16, "breath": 0.10, "vib": 8.8, "buzz": 0.22,
        "gender": "female", "rate": 5, "pitch": 16, "pref": "zira",
        "formants": [(780, 0.50), (1680, 0.28), (2920, 0.16)],
        "hit0": "ih", "hit1": "tch", "heavy": "ah!", "effort": "go",
        "call0": "Redline", "call1": "no brakes",
        "taunt": "keep up", "ko": "stalled",
    },
    "pink_noir": {
        "f0": 204, "grit": 0.08, "breath": 0.22, "vib": 6.4, "buzz": 0.12,
        "gender": "female", "rate": 2, "pitch": 20, "pref": "zira",
        "formants": [(820, 0.42), (1860, 0.30), (3040, 0.18)],
        "hit0": "mm", "hit1": "oh", "heavy": "aah", "effort": "shh",
        "call0": "Pink Cut", "call1": "too slow",
        "taunt": "cute try", "ko": "lights out",
    },
    "candy_crash": {
        "f0": 232, "grit": 0.10, "breath": 0.18, "vib": 10.5, "buzz": 0.15,
        "gender": "female", "rate": 5, "pitch": 26, "pref": "zira",
        "formants": [(900, 0.48), (1980, 0.26), (3200, 0.16)],
        "hit0": "eep", "hit1": "ow", "heavy": "wah", "effort": "ya",
        "call0": "Sugar Rush", "call1": "sweet hit",
        "taunt": "sugar crash", "ko": "melted",
    },
    "bass_knuckle": {
        "f0": 118, "grit": 0.44, "breath": 0.08, "vib": 4.4, "buzz": 0.60,
        "gender": "male", "rate": 0, "pitch": -6, "pref": "david",
        "formants": [(480, 0.66), (1020, 0.22), (1900, 0.10)],
        "hit0": "unh", "hit1": "yeah", "heavy": "boom", "effort": "knuck",
        "call0": "Bass Drop", "call1": "low end",
        "taunt": "feel that", "ko": "muted",
    },
    "iron_empress": {
        "f0": 132, "grit": 0.30, "breath": 0.10, "vib": 3.4, "buzz": 0.38,
        "gender": "female", "rate": -1, "pitch": -8, "pref": "zira",
        "formants": [(520, 0.55), (1320, 0.26), (2400, 0.14)],
        "hit0": "hmph", "hit1": "tch", "heavy": "hah", "effort": "kneel",
        "call0": "Iron Crown", "call1": "bow",
        "taunt": "you may rise", "ko": "dethroned",
    },
    "razor_veil": {
        "f0": 172, "grit": 0.24, "breath": 0.14, "vib": 7.0, "buzz": 0.32,
        "gender": "female", "rate": 3, "pitch": 10, "pref": "zira",
        "formants": [(700, 0.44), (1760, 0.34), (3000, 0.20)],
        "hit0": "ss", "hit1": "kh", "heavy": "shhkt", "effort": "cut",
        "call0": "Razor Veil", "call1": "slice",
        "taunt": "you're open", "ko": "torn",
    },
    "bass_riot": {
        "f0": 122, "grit": 0.58, "breath": 0.16, "vib": 5.8, "buzz": 0.68,
        "gender": "male", "rate": 2, "pitch": 4, "pref": "david",
        "formants": [(500, 0.62), (1140, 0.24), (2100, 0.14)],
        "hit0": "yah", "hit1": "ugh", "heavy": "raah", "effort": "loud",
        "call0": "Riot Pulse", "call1": "break the mix",
        "taunt": "make some noise", "ko": "silence that",
    },
    "algorithm": {
        "f0": 156, "grit": 0.02, "breath": 0.00, "vib": 0.0, "buzz": 0.90,
        "gender": "male", "rate": -1, "pitch": 4, "pref": "david",
        "formants": [(600, 0.30), (1800, 0.30), (3600, 0.28)],
        "hit0": "tik", "hit1": "err", "heavy": "fault", "effort": "run",
        "call0": "Solve", "call1": "branch taken",
        "taunt": "already calculated", "ko": "null",
    },
    "inkwraith": {
        "f0": 154, "grit": 0.10, "breath": 0.42, "vib": 4.8, "buzz": 0.10,
        "gender": "male", "rate": -2, "pitch": -4, "pref": "david",
        "formants": [(480, 0.28), (1400, 0.20), (2550, 0.22)],
        "hit0": "hh", "hit1": "ff", "heavy": "aaah", "effort": "drip",
        "call0": "Ink Flood", "call1": "wet the wall",
        "taunt": "stay in the mural", "ko": "washed out",
    },
}


def write_wav(path: str, samples: np.ndarray) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pcm = np.clip(samples, -1.0, 1.0)
    data = (pcm * 30000.0).astype(np.int16)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())


def voice_color(c: dict, dur: float, kind: str, seed: int) -> np.ndarray:
    n = max(16, int(dur * RATE))
    t = np.arange(n, dtype=np.float32) / RATE
    rng = np.random.RandomState(seed)
    f0 = float(c["f0"])
    if kind == "hit":
        f0 *= 1.12
        dur_env = 2.6 + c["grit"]
    elif kind == "heavy":
        f0 *= 0.78
        dur_env = 1.7 + c["grit"] * 0.6
    elif kind == "ko":
        f0 *= 0.68
        dur_env = 1.2
    else:
        dur_env = 2.2
    env = np.sin(np.pi * np.clip(t / max(dur, 1e-3), 0, 1)) ** (1.05 + c["breath"] * 0.4)
    env *= np.exp(-t * dur_env)
    vib = 1.0 + float(c["vib"]) * 0.012 * np.sin(2.0 * np.pi * float(c["vib"]) * t)
    ph = 2.0 * np.pi * f0 * np.cumsum(vib) / RATE
    sine = np.sin(ph)
    saw = 2.0 * (ph / (2.0 * np.pi) - np.floor(0.5 + ph / (2.0 * np.pi)))
    buzz = (1.0 - c["buzz"]) * sine + c["buzz"] * saw
    sig = np.zeros(n, dtype=np.float32)
    for i, (ff, gain) in enumerate(c["formants"]):
        sig += float(gain) * np.sin(2.0 * np.pi * float(ff) * t + i * 0.37) * buzz
    # breath / grit noise shaped by this fighter's seed
    noise = rng.randn(n).astype(np.float32)
    y = 0.0
    k = 0.05 + c["grit"] * 0.16
    lp = np.empty(n, dtype=np.float32)
    for i in range(n):
        y += (noise[i] - y) * k
        lp[i] = y
    hp = noise - lp
    sig = sig * (1.0 - 0.28 * c["grit"] - 0.20 * c["breath"])
    sig += lp * (0.18 + 0.50 * c["grit"])
    sig += hp * (0.08 + 0.55 * c["breath"])
    # algorithm: extra metallic partials
    if c.get("buzz", 0) > 0.85:
        sig += 0.18 * np.sign(sine) * env
    out = sig * env
    peak = float(np.max(np.abs(out))) or 1.0
    return (out / peak) * 0.70


def grunt(c: dict, kind: str, seed: int) -> np.ndarray:
    durs = {"hit": 0.10, "heavy": 0.17, "effort": 0.13, "ko": 0.30}
    return voice_color(c, durs.get(kind, 0.12), kind, seed)


def list_sapi_voices() -> list:
    ps = r"""
Add-Type -AssemblyName System.Speech
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.GetInstalledVoices() | ForEach-Object { $_.VoiceInfo.Name }
$s.Dispose()
"""
    try:
        r = subprocess.run(
            ["powershell", "-NoProfile", "-Command", ps],
            capture_output=True, text=True, timeout=25,
        )
        if r.returncode != 0:
            return []
        return [ln.strip() for ln in (r.stdout or "").splitlines() if ln.strip()]
    except Exception:
        return []


def pick_voice(voices: list, gender: str, pref: str, idx: int) -> str:
    if not voices:
        return ""
    g = gender.lower()
    gendered = [v for v in voices if g in v.lower() or (g == "female" and "zira" in v.lower())
                or (g == "male" and "david" in v.lower())]
    pool = gendered or voices
    if pref:
        for v in pool:
            if pref.lower() in v.lower():
                # still unique: rotate if many share the same engine
                same = [x for x in pool if pref.lower() in x.lower()]
                return same[idx % len(same)]
    return pool[idx % len(pool)]


def sapi_speak(text: str, dest: str, voice_name: str, rate: int, pitch_pct: int) -> bool:
    pitch = ("%+d" % int(pitch_pct)) + "%"
    ssml = (
        "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'>"
        "<prosody rate='{rate:+d}%' pitch='{pitch}'>{text}</prosody></speak>"
    ).format(rate=rate * 8, pitch=pitch, text=text.replace("&", "and").replace("<", "").replace(">", ""))
    voice_line = ""
    if voice_name:
        voice_line = '$s.SelectVoice("{name}")'.format(name=voice_name.replace('"', "'"))
    ps = r"""
Add-Type -AssemblyName System.Speech
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.Rate = {rate}
$s.Volume = 74
try {{ {voice_line} }} catch {{}}
$s.SetOutputToWaveFile("{path}")
try {{
  $s.SpeakSsml(@'
{ssml}
'@)
}} catch {{
  $s.Speak("{plain}")
}}
$s.SetOutputToNull()
$s.Dispose()
""".format(
        rate=int(rate),
        voice_line=voice_line,
        path=dest.replace("\\", "\\\\"),
        ssml=ssml,
        plain=text.replace('"', "'"),
    )
    try:
        r = subprocess.run(
            ["powershell", "-NoProfile", "-Command", ps],
            capture_output=True, text=True, timeout=45,
        )
        return r.returncode == 0 and os.path.isfile(dest) and os.path.getsize(dest) > 44
    except Exception:
        return False


def colorize_wav(path: str, c: dict) -> None:
    """Stamp this fighter's tract on a spoken take so two people are never the same voice."""
    try:
        with wave.open(path, "r") as w:
            rate = w.getframerate()
            nch = w.getnchannels()
            sw = w.getsampwidth()
            raw = w.readframes(w.getnframes())
    except Exception:
        return
    if sw != 2 or not raw:
        return
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    if nch == 2:
        x = x.reshape(-1, 2).mean(axis=1)
    ratio = max(0.80, min(1.24, float(c["f0"]) / 150.0))
    new_n = max(16, int(len(x) / ratio))
    x = np.interp(np.linspace(0, len(x) - 1, new_n), np.arange(len(x)), x).astype(np.float32)
    t = np.arange(len(x), dtype=np.float32) / float(max(rate, 1))
    color = np.zeros_like(x)
    for i, (ff, gain) in enumerate(c["formants"]):
        color += float(gain) * 0.10 * np.sin(2.0 * np.pi * float(ff) * t + i)
    x = np.tanh(x * (1.05 + 0.20 * c["grit"]) + color * x)
    # keep original sample rate so SAPI timing stays natural
    pcm = np.clip(x, -1.0, 1.0)
    data = (pcm * 30000.0).astype(np.int16)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(data.tobytes())


def file_md5(path: str) -> str:
    h = hashlib.md5()
    with open(path, "rb") as f:
        h.update(f.read())
    return h.hexdigest()


def process(fid: str, idx: int, voices: list) -> dict:
    c = CAST[fid]
    d = os.path.join(OUT, fid)
    os.makedirs(d, exist_ok=True)
    seed0 = (hash(fid) ^ (idx * 7919)) & 0x7FFFFFFF
    mapping = {
        "hit0": ("hit", c["hit0"]),
        "hit1": ("hit", c["hit1"]),
        "heavy0": ("heavy", c["heavy"]),
        "effort0": ("effort", c["effort"]),
        "ko_grunt": ("ko", c["ko"]),
    }
    for name, (kind, _line) in mapping.items():
        write_wav(os.path.join(d, name + ".wav"), grunt(c, kind, seed0 + hash(name) % 997))

    spoken = {
        "call0": c["call0"],
        "call1": c["call1"],
        "taunt0": c["taunt"],
        "ko0": c["ko"],
    }
    voice_name = pick_voice(voices, c["gender"], c.get("pref", ""), idx)
    for name, line in spoken.items():
        dest = os.path.join(d, name + ".wav")
        ok = False
        if voices:
            tmp = os.path.join(tempfile.gettempdir(), f"syn_vo_{fid}_{name}.wav")
            ok = sapi_speak(line, tmp, voice_name, int(c["rate"]), int(c["pitch"]))
            if ok:
                with open(tmp, "rb") as src, open(dest, "wb") as dst:
                    dst.write(src.read())
                colorize_wav(dest, c)
        if not ok:
            write_wav(dest, grunt(c, "effort" if name != "ko0" else "ko", seed0 + hash(name) % 991))

    return {
        "id": fid,
        "f0": c["f0"],
        "grit": c["grit"],
        "gender": c["gender"],
        "sapi_voice": voice_name,
        "call": c["call0"],
        "taunt": c["taunt"],
        "lines": {k: f"res://assets/voice/{fid}/{k}.wav" for k in list(mapping) + list(spoken)},
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    only = {x for x in args.only.split(",") if x}
    roster_p = os.path.join(GAME, "data", "roster.json")
    with open(roster_p, "r", encoding="utf-8") as f:
        roster = json.load(f)
    ids = [r["id"] for r in roster]
    if only:
        ids = [i for i in ids if i in only]
    voices = list_sapi_voices()
    print("sapi voices", voices or ["(none — formant only)"], flush=True)
    bank = {"rate": RATE, "fighters": {}}
    hashes = {}
    for i, fid in enumerate(ids):
        if fid not in CAST:
            print("  missing CAST", fid)
            continue
        print("voice", fid, flush=True)
        bank["fighters"][fid] = process(fid, i, voices)
        h0 = file_md5(os.path.join(OUT, fid, "hit0.wav"))
        hashes[fid] = h0
    # uniqueness gate: no two fighters share the same hit grunt
    seen = {}
    for fid, h in hashes.items():
        if h in seen:
            raise SystemExit("voice collision %s vs %s" % (fid, seen[h]))
        seen[h] = fid
    with open(os.path.join(GAME, "data", "voice_bank.json"), "w", encoding="utf-8") as f:
        json.dump(bank, f, indent=1)
    print("wrote", len(bank["fighters"]), "unique voice banks")


if __name__ == "__main__":
    main()
