import json
import os
import re
import struct
import subprocess
import wave
from concurrent.futures import ThreadPoolExecutor, as_completed

ROM_PATH = r"E:\Dream\Lost\.tmp_audio_rip\fe8.gba"
MIDI_DIR = r"E:\Dream\Lost\.tmp_audio_rip\fe8_out"
SF2_PATH = r"E:\Dream\Lost\.tmp_audio_rip\fe8_out\fe8.sf2"
WAV_TMP = r"E:\Dream\Lost\.tmp_audio_rip\wav_tmp"
SOUND_TXT = r"E:\FFB\config\data\sound_FE8.zh.txt"
FLUIDSYNTH = r"E:\msys64\mingw64\bin\fluidsynth.exe"
OUT_ROOT = r"E:\Dream\Lost\assets\audio"

SOUNDROOM_NAMES = {
    1: "The_Beginning", 2: "Treasured_Memories", 3: "Grim_Journey", 4: "Ties_of_Friendship",
    5: "Ray_of_Hope", 6: "Distant_Roads", 7: "Rise_Above", 8: "Follow_Me",
    9: "Determination", 10: "Truth_Despair_and_Hope", 11: "Land_of_Promise",
    12: "Binding_Vow", 13: "Grasp_at_Victory", 14: "Confront_the_Past",
    15: "Shadows_Approach", 16: "Shadow_of_the_Enemy", 17: "Assault",
    18: "From_the_Darkness", 19: "twisted_shadows_a", 20: "twisted_shadows_b",
    21: "Envoy_from_the_Dark", 22: "Attack", 23: "Defense", 24: "The_Battle_Must_Be_Won",
    25: "Powerful_Foe", 26: "The_Princes_Despair", 27: "Return_of_the_Demon_King",
    28: "Sacred_Strength", 29: "Tethys", 30: "Healing", 31: "Curing",
    32: "To_a_Higher_Place", 33: "Advance", 34: "Tension", 35: "Raid",
    36: "Reunion", 37: "Indignation", 38: "Sorrow", 39: "Laughter",
    40: "Legacy", 41: "Lyon", 42: "Lost_Heart", 43: "Solve_the_Riddle",
    44: "Lights_in_the_Dark", 45: "Comrades", 46: "Victory", 47: "Into_the_Shadow_of_Victory",
    48: "Main_Theme_Reprise", 49: "Combat_Preparation", 50: "Shops", 51: "Armories",
    52: "Bonds", 53: "Colosseum_Entrance", 54: "In_the_Colosseum", 55: "Colosseum_Victory",
    56: "Colosseum_Defeat", 57: "Victory_Song_A", 58: "Victory_Song_B",
    59: "Game_Over", 60: "In_Sorrows_Shroud", 61: "Records", 62: "Victory_and_the_Future",
    63: "Fly_with_the_Breeze", 64: "Fire_Emblem_Main_Theme", 65: "Lyon_Organ",
    66: "The_Final_Battle", 67: "Title_Theme", 68: "Epilogue", 69: "Prologue_Intro",
    70: "World_Map",
}


def load_sound_names():
    names = {}
    with open(SOUND_TXT, encoding="utf-8") as f:
        for line in f:
            if "=" in line:
                k, v = line.strip().split("=", 1)
                try:
                    names[int(k, 16)] = v
                except ValueError:
                    pass
    return names


def read_song_groups():
    groups = {}
    with open(ROM_PATH, "rb") as f:
        for i in range(1000):
            f.seek(0x1000000 + i * 8 + 4)
            groups[i] = int.from_bytes(f.read(2), "little")
    return groups


def slugify(text: str, fallback: str) -> str:
    text = re.sub(r"^(SE|EnvSound|BGM)\s*[:：]\s*", "", text)
    text = re.sub(r"@C85_[0-9A-Fa-f_]+", "", text)
    text = re.sub(r"\[\[.*?\]\]", "", text)
    text = re.sub(r"[^A-Za-z0-9]+", "_", text).strip("_").lower()
    return text[:48] if text else fallback


def classify_song(song_id: int, raw_name: str, group: int):
    low = raw_name.lower()
    if raw_name.startswith("EnvSound:") or song_id in range(71, 79) or song_id in (81, 82, 83, 116, 143, 149):
        return "env", "ogg"
    if song_id <= 70 or song_id in (84, 85, 86) or raw_name == "BGM" or group in (0, 1):
        return "bgm", "ogg"

    # Sound effects -> ui / map / combat
    ui_kw = ("menu", "cursor", "dialog", "levelup", "save", "description", "mini map",
             "phase message", "stat increase", "gold", "error", "invalid", "arena",
             "cheering", "chapter opening", "hp replenishment")
    map_kw = ("footstep", "horse", "armour", "pegasus", "staff", "village", "wall/snag",
              "door", "torch", "warp", "pure water", "poison", "tile", "arrow trap",
              "captive", "map)", "earthquake", "blizzard", "wind gust", "recovery from")
    if any(k in low for k in ui_kw) or song_id in range(90, 130) or song_id in (184, 185):
        return os.path.join("se", "ui"), "wav"
    if any(k in low for k in map_kw) or song_id in range(130, 195) or song_id in (210, 211, 212, 213, 214):
        return os.path.join("se", "map"), "wav"
    return os.path.join("se", "combat"), "wav"


def fix_sf2_generator_order(sf2_path: str) -> tuple[int, int]:
    """Reorder SF2 pbag/ibag generators so KeyRange(43)/VelRange(44) precede ADSR and Instrument(41)/SampleID(53) sit last."""
    with open(sf2_path, "rb") as f:
        data = bytearray(f.read())

    def iter_chunks(buf: bytes, start: int, end: int):
        pos = start
        while pos + 8 <= end:
            cid = buf[pos:pos + 4]
            sz = struct.unpack_from("<I", buf, pos + 4)[0]
            yield cid, pos + 8, pos + 8 + sz
            pos += 8 + sz + (sz & 1)

    pdta = {}
    for cid, start, end in iter_chunks(data, 12, len(data)):
        if cid == b"LIST" and data[start:start + 4] == b"pdta":
            for scid, s_start, s_end in iter_chunks(data, start + 4, end):
                pdta[scid] = (s_start, s_end)

    def reorder_bags(bag_key: bytes, gen_key: bytes, terminal_op: int) -> int:
        b_start, b_end = pdta[bag_key]
        g_start, g_end = pdta[gen_key]
        bags = [struct.unpack_from("<HH", data, off) for off in range(b_start, b_end, 4)]
        gens = [struct.unpack_from("<HH", data, off) for off in range(g_start, g_end, 4)]
        changed = 0
        for i in range(len(bags) - 1):
            g0, g1 = bags[i][0], bags[i + 1][0]
            if g1 <= g0:
                continue
            chunk = gens[g0:g1]
            # Per SF2 2.01 spec: keyRange(43) first, velRange(44) second, instrument(41)/sampleID(53) last.
            head = [g for g in chunk if g[0] == 43] + [g for g in chunk if g[0] == 44]
            tail = [g for g in chunk if g[0] == terminal_op]
            mid = [g for g in chunk if g[0] not in (43, 44, terminal_op)]
            reordered = head + mid + tail
            if reordered != chunk:
                changed += 1
                gens[g0:g1] = reordered
        if changed:
            packed = b"".join(struct.pack("<HH", op, amt) for op, amt in gens)
            data[g_start:g_end] = packed
        return changed

    fixed_p = reorder_bags(b"pbag", b"pgen", 41)
    fixed_i = reorder_bags(b"ibag", b"igen", 53)
    if fixed_p or fixed_i:
        with open(sf2_path, "wb") as f:
            f.write(data)
    return fixed_p, fixed_i


def trim_wav_silence(wav_path: str, threshold: int = 24) -> bool:
    with wave.open(wav_path, "rb") as r:
        params = r.getparams()
        raw = r.readframes(r.getnframes())
    if not raw:
        return False
    samples = struct.unpack("<" + "h" * (len(raw) // 2), raw)
    peak = max(abs(s) for s in samples)
    if peak < threshold:
        return False
    # Find last non-silent sample (stereo pairs)
    last_idx = len(samples) - 1
    while last_idx > 0 and abs(samples[last_idx]) < threshold:
        last_idx -= 1
    pad = min(len(samples), last_idx + params.nchannels * 4410)  # +0.1s tail
    pad -= pad % params.nchannels
    trimmed = raw[:pad * 2]
    with wave.open(wav_path, "wb") as w:
        w.setparams(params)
        w.writeframes(trimmed)
    return True


def process_one(task):
    song_id, mid_path, subdir, ext, filename, raw_name = task
    out_dir = os.path.join(OUT_ROOT, subdir)
    os.makedirs(out_dir, exist_ok=True)
    tmp_wav = os.path.join(WAV_TMP, f"song_{song_id:03d}.wav")
    out_path = os.path.join(out_dir, f"{filename}.{ext}")

    if os.path.exists(out_path) and os.path.getsize(out_path) > 0:
        rel = os.path.relpath(out_path, OUT_ROOT).replace("\\", "/")
        return {
            "id": song_id,
            "hex": f"0x{song_id:04X}",
            "category": subdir.replace("\\", "/"),
            "name": raw_name,
            "path": f"res://assets/audio/{rel}",
        }

    # 1. FluidSynth render
    try:
        res = subprocess.run(
            [FLUIDSYNTH, "-ni", "-F", tmp_wav, "-r", "44100", SF2_PATH, mid_path],
            stdin=subprocess.DEVNULL, capture_output=True, timeout=180
        )
    except subprocess.TimeoutExpired:
        print(f"WARN: FluidSynth timeout for song {song_id:03d} ({filename})")
        return None
    if res.returncode != 0 or not os.path.exists(tmp_wav) or os.path.getsize(tmp_wav) < 100:
        return None

    # 2. Trim silence / convert
    if ext == "wav":
        has_sound = trim_wav_silence(tmp_wav)
        if not has_sound:
            os.remove(tmp_wav)
            return None
        os.replace(tmp_wav, out_path)
    else:
        has_sound = trim_wav_silence(tmp_wav, threshold=16)
        if not has_sound:
            os.remove(tmp_wav)
            return None
        try:
            conv = subprocess.run(
                ["ffmpeg", "-y", "-i", tmp_wav, "-c:a", "libvorbis", "-q:a", "6", out_path],
                capture_output=True, timeout=180
            )
        except subprocess.TimeoutExpired:
            print(f"WARN: ffmpeg timeout for song {song_id:03d} ({filename})")
            if os.path.exists(tmp_wav):
                os.remove(tmp_wav)
            return None
        os.remove(tmp_wav)
        if conv.returncode != 0:
            return None

    rel = os.path.relpath(out_path, OUT_ROOT).replace("\\", "/")
    return {
        "id": song_id,
        "hex": f"0x{song_id:04X}",
        "category": subdir.replace("\\", "/"),
        "name": raw_name,
        "path": f"res://assets/audio/{rel}",
    }


def main():
    os.makedirs(WAV_TMP, exist_ok=True)
    os.makedirs(OUT_ROOT, exist_ok=True)
    if os.path.exists(SF2_PATH):
        fixed_p, fixed_i = fix_sf2_generator_order(SF2_PATH)
        if fixed_p or fixed_i:
            print(f"Reordered SF2 generator bags: pbags={fixed_p}, ibags={fixed_i}")
    names = load_sound_names()
    groups = read_song_groups()

    tasks = []
    for fname in sorted(os.listdir(MIDI_DIR)):
        if not fname.endswith(".mid") or not fname.startswith("song"):
            continue
        song_id = int(fname[4:-4])
        mid_path = os.path.join(MIDI_DIR, fname)
        raw_name = names.get(song_id) or SOUNDROOM_NAMES.get(song_id, f"track_{song_id:03d}")
        if song_id in SOUNDROOM_NAMES and (raw_name == "BGM" or raw_name.startswith("track_")):
            raw_name = SOUNDROOM_NAMES[song_id]
        subdir, ext = classify_song(song_id, raw_name, groups.get(song_id, 99))
        slug = SOUNDROOM_NAMES[song_id].lower() if song_id in SOUNDROOM_NAMES and subdir == "bgm" else slugify(raw_name, f"sfx_{song_id:03d}")
        out_name = f"{song_id:03d}_{slug}"
        tasks.append((song_id, mid_path, subdir, ext, out_name, raw_name))

    print(f"Prepared {len(tasks)} MIDI tracks for rendering...")
    index = []
    skipped = 0
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = {pool.submit(process_one, t): t[0] for t in tasks}
        for i, fut in enumerate(as_completed(futures), 1):
            res = fut.result()
            if res:
                index.append(res)
            else:
                skipped += 1
            if i % 100 == 0 or i == len(tasks):
                print(f"Progress: {i}/{len(tasks)} (exported={len(index)}, silent/skipped={skipped})")

    index.sort(key=lambda x: x["id"])
    with open(os.path.join(OUT_ROOT, "audio_index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=2)
    print(f"Done! Exported {len(index)} audio files to {OUT_ROOT}")


if __name__ == "__main__":
    main()
