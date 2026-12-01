#!/usr/bin/env python3
"""
Downloads MIT-licensed mechanical keyboard switch sound recordings from
kamillobinski/thock-soundpacks (sourced from tplai/kbsim and hainguyents13/mechvibes),
converts and resamples them to uniform 48 kHz 16-bit mono PCM WAV, trims leading
silence for sub-millisecond onset latency, normalizes peak amplitude, and writes
structured manifests into Sources/ClackBar/Resources/SoundPacks/.
"""

import array
import io
import json
import shutil
import tarfile
import urllib.request
import wave
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CACHE_DIR = ROOT / ".cache"
OUTPUT_ROOT = ROOT / "Sources" / "ClackBar" / "Resources" / "SoundPacks"
NOTICES_PATH = ROOT / "THIRD_PARTY_NOTICES.md"

THOCK_TAR_URL = "https://github.com/kamillobinski/thock-soundpacks/archive/refs/heads/main.tar.gz"
TARGET_SAMPLE_RATE = 48000


SWITCH_SPECS = [
    # Tactile Switches
    {
        "id": "holy-panda",
        "name": "Drop Holy Panda",
        "brand": "Drop",
        "category": "Tactile",
        "feelTags": ["Tactile", "Poppy", "Snappy"],
        "accentHex": "#F59E0B",
        "description": "Pronounced rounded tactile bump with a crisp, poppy Halo stem sound.",
        "mode": "tplai",
        "zip": "keyboard/drop/tplai/holy_panda/4da844a6-346e-4361-84fd-5bc142ff975e.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
    {
        "id": "cherry-mx-brown",
        "name": "Cherry MX Brown (PBT)",
        "brand": "Cherry",
        "category": "Tactile",
        "feelTags": ["Tactile", "Light", "PBT"],
        "accentHex": "#B45309",
        "description": "Classic light tactile bump recorded with textured PBT keycaps for balanced everyday typing.",
        "mode": "mechvibes",
        "zip": "keyboard/cherry_mx/mechvibes/brown_pbt/3aa3c556-ab47-4ab9-a791-498bf9910bf7.zip",
        "release_zip": "keyboard/drop/tplai/holy_panda/4da844a6-346e-4361-84fd-5bc142ff975e.zip",
        "author": "Hai Nguyen (Mechvibes) / Thomas Lai",
        "license": "MIT",
        "licenseUrl": "https://github.com/hainguyents13/mechvibes/blob/main/LICENSE",
    },
    {
        "id": "everglide-oreo",
        "name": "Everglide Oreo",
        "brand": "Everglide",
        "category": "Tactile",
        "feelTags": ["Tactile", "Clacky", "Crisp"],
        "accentHex": "#D4D4D8",
        "description": "Snappy tactile switch with clean mid-high polycarbonate resonance.",
        "mode": "mechvibes",
        "zip": "keyboard/everglide/mechvibes/oreo/c9f8ec9f-4fe0-414b-87ac-4d5b64be84e0.zip",
        "release_zip": "keyboard/drop/tplai/holy_panda/4da844a6-346e-4361-84fd-5bc142ff975e.zip",
        "author": "Hai Nguyen (Mechvibes) / Thomas Lai",
        "license": "MIT",
        "licenseUrl": "https://github.com/hainguyents13/mechvibes/blob/main/LICENSE",
    },
    # Linear Switches (Creamy & Thocky)
    {
        "id": "novelkeys-cream",
        "name": "NovelKeys Cream",
        "brand": "NovelKeys",
        "category": "Linear",
        "feelTags": ["Creamy", "Linear", "POM"],
        "accentHex": "#FDE047",
        "description": "Full self-lubricating POM housing and stem delivering the signature warm creamy clack.",
        "mode": "tplai",
        "zip": "keyboard/novelkeys/tplai/cream/f0cc3d8e-5b1e-4412-a3f0-8a4f70912d0e.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
    {
        "id": "gateron-ink-black",
        "name": "Gateron Ink Black",
        "brand": "Gateron",
        "category": "Linear",
        "feelTags": ["Thocky", "Deep", "Smooth"],
        "accentHex": "#6366F1",
        "description": "Smoky housing heavy linear prized for a deep, low-pitched thocky bottom-out.",
        "mode": "tplai",
        "zip": "keyboard/gateron/tplai/ink_black/b9bfb429-16c6-449f-aa85-5da083696f68.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
    {
        "id": "gateron-ink-red",
        "name": "Gateron Ink Red",
        "brand": "Gateron",
        "category": "Linear",
        "feelTags": ["Smooth", "Linear", "Clean"],
        "accentHex": "#EF4444",
        "description": "Lighter spring weight Ink housing linear with fast, clean acoustics.",
        "mode": "tplai",
        "zip": "keyboard/gateron/tplai/ink_red/631754b0-eafe-4b14-b86e-61842f1f195c.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
    {
        "id": "durock-alpaca",
        "name": "Durock Alpaca",
        "brand": "Durock",
        "category": "Linear",
        "feelTags": ["Poppy", "Crisp", "Linear"],
        "accentHex": "#EC4899",
        "description": "Ultra-smooth linear with a lively, marble-like pop on every keystroke.",
        "mode": "tplai",
        "zip": "keyboard/durock/tplai/alpaca/23d8cf7b-f99b-49fc-ae84-3f99dc728ad9.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
    {
        "id": "turquoise-tealios",
        "name": "Turquoise Tealios",
        "brand": "ZealPC / Gateron",
        "category": "Linear",
        "feelTags": ["Bright", "Glass-Smooth", "Clacky"],
        "accentHex": "#14B8A6",
        "description": "Bright, crisp housing resonance paired with an effortless linear travel.",
        "mode": "tplai",
        "zip": "keyboard/gateron/tplai/turquoise_tealios/c556e214-5d78-4fc1-a7fe-3eb3f53152ba.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
    {
        "id": "cherry-mx-red",
        "name": "Cherry MX Red (PBT)",
        "brand": "Cherry",
        "category": "Linear",
        "feelTags": ["Light", "Linear", "PBT"],
        "accentHex": "#F87171",
        "description": "Classic feather-light linear switch paired with thick PBT keycaps.",
        "mode": "mechvibes",
        "zip": "keyboard/cherry_mx/mechvibes/red_pbt/e05fa018-400e-4d9c-b357-d5467b07650c.zip",
        "release_zip": "keyboard/gateron/tplai/ink_red/631754b0-eafe-4b14-b86e-61842f1f195c.zip",
        "author": "Hai Nguyen (Mechvibes) / Thomas Lai",
        "license": "MIT",
        "licenseUrl": "https://github.com/hainguyents13/mechvibes/blob/main/LICENSE",
    },
    {
        "id": "cherry-mx-black",
        "name": "Cherry MX Black (PBT)",
        "brand": "Cherry",
        "category": "Linear",
        "feelTags": ["Heavy", "Controlled", "PBT"],
        "accentHex": "#94A3B8",
        "description": "Firm, deliberate classic linear switch with a solid, subdued bottom-out.",
        "mode": "mechvibes",
        "zip": "keyboard/cherry_mx/mechvibes/black_pbt/980c6cc1-7daf-4584-8b0e-643b3a811a6d.zip",
        "release_zip": "keyboard/gateron/tplai/ink_black/b9bfb429-16c6-449f-aa85-5da083696f68.zip",
        "author": "Hai Nguyen (Mechvibes) / Thomas Lai",
        "license": "MIT",
        "licenseUrl": "https://github.com/hainguyents13/mechvibes/blob/main/LICENSE",
    },
    # Clicky & Electro-Capacitive Switches
    {
        "id": "cherry-mx-blue",
        "name": "Cherry MX Blue (PBT)",
        "brand": "Cherry",
        "category": "Clicky",
        "feelTags": ["Clicky", "Crisp", "Iconic"],
        "accentHex": "#3B82F6",
        "description": "Unmistakable high-pitched click jacket snap on every single actuation.",
        "mode": "mechvibes",
        "zip": "keyboard/cherry_mx/mechvibes/blue_pbt/ca2d54d7-31d0-4177-b26a-43d99a3bcaaf.zip",
        "release_zip": "keyboard/kailh/tplai/box_navy/c573d01e-2d20-4844-9286-a9e628ef8f3b.zip",
        "author": "Hai Nguyen (Mechvibes) / Thomas Lai",
        "license": "MIT",
        "licenseUrl": "https://github.com/hainguyents13/mechvibes/blob/main/LICENSE",
    },
    {
        "id": "kailh-box-navy",
        "name": "Kailh Box Navy",
        "brand": "Kailh",
        "category": "Clicky",
        "feelTags": ["Thick Click", "Heavy", "Click Bar"],
        "accentHex": "#1D4ED8",
        "description": "Heavy thick click-bar switch producing a bold snap on both press and return.",
        "mode": "tplai",
        "zip": "keyboard/kailh/tplai/box_navy/c573d01e-2d20-4844-9286-a9e628ef8f3b.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
    {
        "id": "alps-skcm-blue",
        "name": "Alps SKCM Blue",
        "brand": "Alps Electric",
        "category": "Clicky",
        "feelTags": ["Vintage Clicky", "Deep Click", "Rare"],
        "accentHex": "#38BDF8",
        "description": "Sought-after vintage Alps complicated click-leaf switch with a resonant, full-bodied click.",
        "mode": "tplai",
        "zip": "keyboard/alps/tplai/skcm_blue/52722920-07ec-45b4-91cc-6f29cad794d2.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
    {
        "id": "ibm-buckling-spring",
        "name": "IBM Buckling Spring",
        "brand": "IBM Model M",
        "category": "Clicky",
        "feelTags": ["Vintage", "Pingy", "Model M"],
        "accentHex": "#D97706",
        "description": "Legendary 1980s IBM Model M buckling coil spring with metallic ring and clack.",
        "mode": "tplai",
        "zip": "keyboard/ibm/tplai/buckling_spring/61861d39-1242-41f5-8cf9-5823c472ce28.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
    {
        "id": "topre",
        "name": "Topre Capacitive",
        "brand": "Topre",
        "category": "Topre",
        "feelTags": ["Thock", "Electro-Capacitive", "Raindrop"],
        "accentHex": "#8B5CF6",
        "description": "Refined Japanese electro-capacitive dome-with-spring switch famous for warm raindrop thock.",
        "mode": "tplai",
        "zip": "keyboard/topre/tplai/unknown/ab2657fe-dc0a-4c75-ab74-81d8f56002b0.zip",
        "author": "Thomas Lai (tplai)",
        "license": "MIT",
        "licenseUrl": "https://github.com/tplai/kbsim/blob/master/LICENSE.md",
    },
]


def ensure_thock_repo() -> Path:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    thock_dir = CACHE_DIR / "thock-soundpacks-main"
    if not thock_dir.exists():
        tar_path = CACHE_DIR / "thock.tar.gz"
        print(f"Downloading {THOCK_TAR_URL}...")
        urllib.request.urlretrieve(THOCK_TAR_URL, tar_path)
        with tarfile.open(tar_path, "r:gz") as tf:
            tf.extractall(CACHE_DIR)
    return thock_dir


def resample_catmull_rom(mono: list[float], src_rate: int, dst_rate: int) -> list[float]:
    if src_rate == dst_rate or len(mono) < 4:
        return mono
    ratio = src_rate / float(dst_rate)
    out_len = max(1, int(round(len(mono) * dst_rate / float(src_rate))))
    n = len(mono)
    out = [0.0] * out_len
    for i in range(out_len):
        pos = i * ratio
        idx = int(pos)
        t = pos - idx
        p0 = mono[max(0, idx - 1)]
        p1 = mono[min(n - 1, idx)]
        p2 = mono[min(n - 1, idx + 1)]
        p3 = mono[min(n - 1, idx + 2)]
        # Catmull-Rom spline interpolation
        t2 = t * t
        t3 = t2 * t
        val = 0.5 * (
            (2.0 * p1)
            + (-p0 + p2) * t
            + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
            + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
        )
        out[i] = val
    return out


def process_wav_bytes(raw_wav_bytes: bytes, dst_path: Path, target_peak: float = 0.80) -> None:
    with wave.open(io.BytesIO(raw_wav_bytes), "rb") as wf:
        n_channels = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        src_rate = wf.getframerate()
        n_frames = wf.getnframes()
        pcm_bytes = wf.readframes(n_frames)

    if sampwidth != 2:
        raise ValueError(f"Expected 16-bit PCM WAV, got sampwidth={sampwidth}")

    interleaved = array.array("h")
    interleaved.frombytes(pcm_bytes)

    if n_channels == 1:
        mono = [s / 32768.0 for s in interleaved]
    else:
        mono = []
        for f in range(0, len(interleaved), n_channels):
            acc = 0.0
            for c in range(n_channels):
                acc += interleaved[f + c]
            mono.append((acc / n_channels) / 32768.0)

    resampled = resample_catmull_rom(mono, src_rate, TARGET_SAMPLE_RATE)
    if not resampled:
        raise RuntimeError("Empty resampled audio")

    peak = max(abs(x) for x in resampled)
    if peak < 1e-5:
        raise RuntimeError("Silent audio buffer")

    # Trim leading digital silence up to 2.5% of peak, preserving 16 samples (~0.33 ms) pre-onset
    onset_thresh = max(peak * 0.025, 0.003)
    start_idx = 0
    for i, x in enumerate(resampled):
        if abs(x) >= onset_thresh:
            start_idx = max(0, i - 16)
            break

    # Trim trailing dead air below 0.8% of peak, preserving 240 samples (~5 ms) natural decay
    tail_thresh = max(peak * 0.008, 0.0012)
    end_idx = len(resampled)
    for i in range(len(resampled) - 1, start_idx, -1):
        if abs(resampled[i]) >= tail_thresh:
            end_idx = min(len(resampled), i + 240)
            break

    max_len = int(TARGET_SAMPLE_RATE * 0.25)  # max 250 ms per transient
    trimmed = resampled[start_idx : min(end_idx, start_idx + max_len)]

    local_peak = max(abs(x) for x in trimmed) or 1.0
    gain = target_peak / local_peak

    fade_in = min(32, len(trimmed) // 4)    # ~0.66 ms anti-pop fade-in
    fade_out = min(192, len(trimmed) // 3)  # ~4.0 ms anti-click fade-out
    n = len(trimmed)

    out_pcm = array.array("h", [0] * n)
    for i, x in enumerate(trimmed):
        env = 1.0
        if fade_in > 0 and i < fade_in:
            env *= i / float(fade_in)
        if fade_out > 0 and i >= n - fade_out:
            env *= (n - 1 - i) / float(fade_out)
        val = int(round(x * gain * env * 32767.0))
        if val > 32767:
            val = 32767
        elif val < -32768:
            val = -32768
        out_pcm[i] = val

    dst_path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(dst_path), "wb") as out_wf:
        out_wf.setnchannels(1)
        out_wf.setsampwidth(2)
        out_wf.setframerate(TARGET_SAMPLE_RATE)
        out_wf.writeframes(out_pcm.tobytes())


def build_tplai_pack(spec: dict, thock_root: Path, pack_dir: Path) -> dict:
    with zipfile.ZipFile(thock_root / spec["zip"]) as zf:
        cfg = json.loads(zf.read("config.json"))
        sounds = cfg["sounds"]

        alpha_down = []
        for idx, wav_name in enumerate(sounds["default"]["down"][:5]):
            out_name = f"alpha_down_{idx}.wav"
            process_wav_bytes(zf.read(wav_name), pack_dir / out_name, target_peak=0.80)
            alpha_down.append(out_name)

        alpha_up = []
        for idx, wav_name in enumerate(sounds["default"]["up"][:2]):
            out_name = f"alpha_up_{idx}.wav"
            process_wav_bytes(zf.read(wav_name), pack_dir / out_name, target_peak=0.46)
            alpha_up.append(out_name)

        process_wav_bytes(zf.read(sounds["space"]["down"][0]), pack_dir / "space_down.wav", target_peak=0.86)
        process_wav_bytes(zf.read(sounds["space"]["up"][0]), pack_dir / "space_up.wav", target_peak=0.52)

        process_wav_bytes(zf.read(sounds["enter"]["down"][0]), pack_dir / "enter_down.wav", target_peak=0.84)
        process_wav_bytes(zf.read(sounds["enter"]["up"][0]), pack_dir / "enter_up.wav", target_peak=0.50)

        process_wav_bytes(zf.read(sounds["backspace"]["down"][0]), pack_dir / "backspace_down.wav", target_peak=0.83)
        process_wav_bytes(zf.read(sounds["backspace"]["up"][0]), pack_dir / "backspace_up.wav", target_peak=0.48)

        # Modifier uses deeper alpha take with slightly softer peak
        process_wav_bytes(zf.read(sounds["default"]["down"][0]), pack_dir / "modifier_down.wav", target_peak=0.74)
        shutil.copyfile(pack_dir / alpha_up[0], pack_dir / "modifier_up.wav")

    return {
        "alpha": {"down": alpha_down, "up": alpha_up},
        "space": {"down": ["space_down.wav"], "up": ["space_up.wav"]},
        "enter": {"down": ["enter_down.wav"], "up": ["enter_up.wav"]},
        "backspace": {"down": ["backspace_down.wav"], "up": ["backspace_up.wav"]},
        "modifier": {"down": ["modifier_down.wav"], "up": ["modifier_up.wav"]},
    }


def pick_mechvibes_wav(sounds: dict, namelist: set[str], candidates: list[str], fallback: str) -> str:
    for key in candidates:
        entry = sounds.get(key)
        if entry and entry.get("down"):
            w = entry["down"][0]
            if w in namelist:
                return w
    return fallback


def build_mechvibes_pack(spec: dict, thock_root: Path, pack_dir: Path) -> dict:
    with zipfile.ZipFile(thock_root / spec["zip"]) as zf:
        namelist = set(zf.namelist())
        cfg = json.loads(zf.read("config.json"))
        sounds = cfg["sounds"]

        # Pick 6 varied letter recordings ('a', 'e', 'i', 'o', 's', 't') or default downs
        letter_wavs = []
        for ch in ("a", "e", "i", "o", "s", "t"):
            if ch in sounds and sounds[ch].get("down"):
                w = sounds[ch]["down"][0]
                if w in namelist and w not in letter_wavs:
                    letter_wavs.append(w)
        if len(letter_wavs) < 5:
            for w in sounds.get("default", {}).get("down", []):
                if w in namelist and w not in letter_wavs:
                    letter_wavs.append(w)

        alpha_down = []
        for idx, wav_name in enumerate(letter_wavs[:6]):
            out_name = f"alpha_down_{idx}.wav"
            process_wav_bytes(zf.read(wav_name), pack_dir / out_name, target_peak=0.80)
            alpha_down.append(out_name)

        fallback_wav = letter_wavs[0]
        space_wav = pick_mechvibes_wav(sounds, namelist, ["space"], fallback_wav)
        enter_wav = pick_mechvibes_wav(sounds, namelist, ["enter"], fallback_wav)
        bs_wav = pick_mechvibes_wav(sounds, namelist, ["del", "backspace", "clear"], fallback_wav)
        mod_wav = pick_mechvibes_wav(sounds, namelist, ["shiftLeft", "tab", "command"], fallback_wav)

        process_wav_bytes(zf.read(space_wav), pack_dir / "space_down.wav", target_peak=0.86)
        process_wav_bytes(zf.read(enter_wav), pack_dir / "enter_down.wav", target_peak=0.84)
        process_wav_bytes(zf.read(bs_wav), pack_dir / "backspace_down.wav", target_peak=0.83)
        process_wav_bytes(zf.read(mod_wav), pack_dir / "modifier_down.wav", target_peak=0.74)

    # Pair authentic release upstroke recordings from matching switch family
    with zipfile.ZipFile(thock_root / spec["release_zip"]) as rzf:
        rcfg = json.loads(rzf.read("config.json"))
        rsounds = rcfg["sounds"]
        process_wav_bytes(rzf.read(rsounds["default"]["up"][0]), pack_dir / "alpha_up_0.wav", target_peak=0.42)
        process_wav_bytes(rzf.read(rsounds["space"]["up"][0]), pack_dir / "space_up.wav", target_peak=0.48)
        process_wav_bytes(rzf.read(rsounds["enter"]["up"][0]), pack_dir / "enter_up.wav", target_peak=0.46)
        process_wav_bytes(rzf.read(rsounds["backspace"]["up"][0]), pack_dir / "backspace_up.wav", target_peak=0.45)
        shutil.copyfile(pack_dir / "alpha_up_0.wav", pack_dir / "modifier_up.wav")

    return {
        "alpha": {"down": alpha_down, "up": ["alpha_up_0.wav"]},
        "space": {"down": ["space_down.wav"], "up": ["space_up.wav"]},
        "enter": {"down": ["enter_down.wav"], "up": ["enter_up.wav"]},
        "backspace": {"down": ["backspace_down.wav"], "up": ["backspace_up.wav"]},
        "modifier": {"down": ["modifier_down.wav"], "up": ["modifier_up.wav"]},
    }


def write_notices() -> None:
    lines = [
        "# Third-Party Audio Notices",
        "",
        "ClackBar bundles mechanical keyboard switch audio recordings released under the MIT License.",
        "",
        "## Bundled Switch Sound Packs",
        "",
    ]
    for spec in SWITCH_SPECS:
        lines.append(
            f"- **{spec['name']}** (`{spec['id']}`): {spec['author']} — {spec['license']} ({spec['licenseUrl']})"
        )

    lines.extend(
        [
            "",
            "## MIT License (Thomas Lai / kbsim & Hai Nguyen / Mechvibes)",
            "",
            "Copyright (c) Thomas Lai",
            "Copyright (c) Hai Nguyen",
            "",
            "Permission is hereby granted, free of charge, to any person obtaining a copy",
            "of this software and associated documentation files (the \"Software\"), to deal",
            "in the Software without restriction, including without limitation the rights",
            "to use, copy, modify, merge, publish, distribute, sublicense, and/or sell",
            "copies of the Software, and to permit persons to whom the Software is",
            "furnished to do so, subject to the following conditions:",
            "",
            "The above copyright notice and this permission notice shall be included in all",
            "copies or substantial portions of the Software.",
            "",
            "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR",
            "IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,",
            "FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE",
            "AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER",
            "LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,",
            "OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE",
            "SOFTWARE.",
            "",
        ]
    )
    NOTICES_PATH.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    thock_dir = ensure_thock_repo()

    if OUTPUT_ROOT.exists():
        shutil.rmtree(OUTPUT_ROOT)
    OUTPUT_ROOT.mkdir(parents=True, exist_ok=True)

    catalog = []
    for spec in SWITCH_SPECS:
        pack_id = spec["id"]
        pack_dir = OUTPUT_ROOT / pack_id
        pack_dir.mkdir(parents=True, exist_ok=True)
        print(f"Processing {spec['name']} ({pack_id})...")

        if spec["mode"] == "tplai":
            samples = build_tplai_pack(spec, thock_dir, pack_dir)
        elif spec["mode"] == "mechvibes":
            samples = build_mechvibes_pack(spec, thock_dir, pack_dir)
        else:
            raise ValueError(f"Unknown mode: {spec['mode']}")

        manifest = {
            "id": spec["id"],
            "name": spec["name"],
            "brand": spec["brand"],
            "category": spec["category"],
            "feelTags": spec["feelTags"],
            "accentHex": spec["accentHex"],
            "description": spec["description"],
            "author": spec["author"],
            "license": spec["license"],
            "samples": samples,
        }
        (pack_dir / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        catalog.append(manifest)

    (OUTPUT_ROOT / "catalog.json").write_text(json.dumps(catalog, indent=2) + "\n", encoding="utf-8")
    write_notices()
    print(f"Built {len(catalog)} switch packs successfully into {OUTPUT_ROOT}")


if __name__ == "__main__":
    main()
