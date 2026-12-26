#!/usr/bin/env python3
"""Rebuild FINALiER's seven mono 44.1 kHz PCM banks with ffmpeg and afconvert.

Each bank contains six 80 ms tip contacts, then two seamless two-second
friction loops (light / firm). Offsets are shared with the Swift audio engine.
All recordings below are CC0 1.0. Use only these exact files. Re-audition and
recheck the original license if a provider replaces a file. Times in ms refer
to the decoded audio, not to an arbitrary version of the original recording.
"""

from __future__ import annotations

import argparse
import hashlib
import math
import struct
import subprocess
import tempfile
import urllib.request
import wave
from pathlib import Path

SAMPLE_RATE = 44_100
OUTPUT_DIR = Path(__file__).resolve().parents[1] / "Taption" / "Resources" / "HandwritingSFX"

# Recording ID: (CC0 license page and author, audio, SHA-256)
SOURCES = {
    264944: (
        "https://freesound.org/people/fattirewhitey/sounds/264944/",
        "https://cdn.freesound.org/previews/264/264944_4838185-hq.mp3",
        "40c599b956f5dd41a7708116252850de55f4aaf01cbbe16c65fabc465025ffb4",
    ),
    178433: (
        "https://freesound.org/people/digitale.de/sounds/178433/",
        "https://cdn.freesound.org/previews/178/178433_3075141-hq.mp3",
        "763f56c010e233f083cd7311e3d6cbf63d22615d9d7dccc8605bcde83bb326a1",
    ),
    465256: (
        "https://freesound.org/people/P_Chester/sounds/465256/",
        "https://cdn.freesound.org/previews/465/465256_1829455-hq.mp3",
        "e0b3da93757299c81e35a39ba3097a440b67b635d6dab277b8b4a8f8270376de",
    ),
    266841: (
        "https://freesound.org/people/DeanHopkins/sounds/266841/",
        "https://cdn.freesound.org/previews/266/266841_2031130-hq.mp3",
        "7dd640dbff30546fe693cb80836072f57c112fd694fbb7334b9ec15bc1ecde99",
    ),
    483299: (
        "https://freesound.org/people/stephanyoliveira/sounds/483299/",
        "https://cdn.freesound.org/previews/483/483299_10352950-hq.mp3",
        "ad89f5a1a29162a2faf4abda4190962426d586a4d28fdc66421012ea2e16e50d",
    ),
    387926: (
        "https://freesound.org/people/rylandbrooks/sounds/387926/",
        "https://cdn.freesound.org/previews/387/387926_1939831-hq.mp3",
        "9202e101e8f619e36e51524dc34eddf5824abb46442f417921e70ac3e328a66c",
    ),
    395611: (
        "https://freesound.org/people/BeeProductive/sounds/395611/",
        "https://cdn.freesound.org/previews/395/395611_4298084-hq.mp3",
        "02a7808e0a4fe195c5338bd655366f60ea359ca911d8a00c4ce84c3dbe873478",
    ),
    499189: (
        "https://freesound.org/people/16F_Panska_TisonD/sounds/499189/",
        "https://cdn.freesound.org/previews/499/499189_10822186-hq.mp3",
        "220c0c3d99e92f48ddc1a5c2bca773494e41402c35a18b961e2b57e169c42780",
    ),
    565206: (
        "https://freesound.org/people/khenshom/sounds/565206/",
        "https://cdn.freesound.org/previews/565/565206_6652872-hq.mp3",
        "f28f16e168a4ee14e769e79c571b60376f333dd1674725227482a966ac9f7cda",
    ),
    321136: (
        "https://freesound.org/people/elliott.klein/sounds/321136/",
        "https://cdn.freesound.org/previews/321/321136_2816253-hq.mp3",
        "7131a62167e1e691702331fc6c695db5e0872248aa9184bd523dde46d1b96e65",
    ),
    351145: (
        "https://freesound.org/people/MBPiM/sounds/351145/",
        "https://cdn.freesound.org/previews/351/351145_3778224-hq.mp3",
        "4962faea0e64254da643b0ba6f6889e5ccb9ba15ab868e4becc315a2a8f079ed",
    ),
    832494: (
        "https://freesound.org/people/Mania_/sounds/832494/",
        "https://cdn.freesound.org/previews/832/832494_18099166-hq.mp3",
        "0cb8a1ef36190fcd6176ffa245c725859daf5bc7f9506ccea442dfda195b24f0",
    ),
    # Joseph SARDIN
    807: (
        "https://bigsoundbank.com/whiteboard-marker-s0807.html",
        "https://bigsoundbank.com/UPLOAD/bwf-en/0807.wav",
        "efb158108cc04873f4794053997e83a2f59e17644a13794bb352dab8612e6151",
    ),
}

# Each entry: six (recording, contact search start) pairs, and two lists of
# (recording, in, out) ranges. Keep other pen drops, breaths and room tone out
# of the sustained layers. No synthesized noise or unrelated impacts.
CUTS = {
    "chalk": (
        [(465256, 2050), (264944, 1910), (178433, 3170), (465256, 6250), (264944, 2995), (465256, 1210)],
        [(178433, 8160, 8580), (483299, 4850, 5550), (178433, 5570, 5950),
         (483299, 7070, 7680), (178433, 9400, 9750)],
        [(264944, 4520, 4930), (266841, 2570, 2870), (264944, 11370, 11640),
         (178433, 4390, 4620), (264944, 6920, 7230), (266841, 6650, 6970),
         (264944, 7950, 8330), (178433, 6910, 7200), (266841, 10150, 10520)],
    ),
    "pencil": (
        [(395611, 1300), (387926, 1930), (395611, 1970), (387926, 4420), (395611, 3470), (387926, 2510)],
        [(387926, 1970, 3050), (387926, 4100, 4830), (387926, 6080, 7100)],
        [(395611, 1350, 1830), (395611, 2010, 2340), (395611, 2480, 2750),
         (395611, 8770, 9540), (387926, 8980, 9950)],
    ),
    "pencil_soft": (
        [(387926, 2210), (387926, 4070), (395611, 2350), (387926, 6160), (387926, 6600), (395611, 5680)],
        [(387926, 6400, 7160), (387926, 7560, 8220), (387926, 9820, 11010)],
        [(387926, 2120, 2990), (395611, 9010, 9510), (387926, 3940, 4840), (387926, 11140, 11560)],
    ),
    "ballpoint_pen": (
        [(499189, 2190), (499189, 2680), (499189, 2930), (499189, 4110), (499189, 5180), (499189, 7280)],
        [(565206, 610, 1610), (499189, 2400, 2610), (565206, 3960, 4440), (565206, 4640, 5090)],
        [(499189, 3590, 3810), (565206, 1160, 2170), (499189, 7820, 7980),
         (565206, 4590, 4950), (499189, 6610, 6780)],
    ),
    "felt_pen": (
        [(321136, 40), (321136, 770), (321136, 990), (351145, 20), (351145, 1340), (351145, 1900)],
        [(321136, 85, 380), (351145, 510, 989), (321136, 1030, 1120), (321136, 145, 340)],
        [(351145, 70, 960), (351145, 1420, 1620), (351145, 1960, 2110), (321136, 110, 390)],
    ),
    "marker": (
        [(832494, 540), (832494, 912), (832494, 2130), (832494, 2560), (832494, 3010), (351145, 2430)],
        [(351145, 460, 940), (351145, 2460, 2670), (832494, 4320, 4460), (351145, 3580, 3760)],
        [(832494, 1190, 1520), (351145, 2980, 3170), (832494, 4380, 4960),
         (351145, 100, 440), (832494, 950, 1030)],
    ),
    "whiteboard_marker": (
        [(807, 41), (807, 185), (807, 1100), (807, 1730), (807, 2910), (807, 5060)],
        [(807, 2010, 2370), (807, 2460, 2700), (807, 6620, 7080), (807, 4940, 5250)],
        [(807, 380, 530), (807, 4090, 4260), (807, 5130, 5370), (807, 5520, 5750),
         (807, 640, 760), (807, 4900, 5050)],
    ),
}


def frames(ms: int) -> int:
    return round(ms * SAMPLE_RATE / 1000)


def read_recording(key: int, folder: Path) -> list[float]:
    page, url, expected = SOURCES[key]
    path = folder / (f"{key:04d}" + Path(url).suffix)
    if not path.exists():
        req = urllib.request.Request(url, headers={"User-Agent": "FINALiER-AudioBuilder/2"})
        with urllib.request.urlopen(req, timeout=120) as response:
            data = response.read()
        if hashlib.sha256(data).hexdigest() != expected:
            raise ValueError(f"Recording changed: check {page}")
        path.write_bytes(data)
    if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
        raise ValueError(f"Wrong source file for {page}")
    # Decode only the section containing selected cuts.
    raw = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(path), "-t", "12", "-ac", "1", "-ar", str(SAMPLE_RATE),
        "-af", "highpass=f=155:poles=2,lowpass=f=14700:poles=2", "-f", "f32le", "-",
    ])
    return list(struct.unpack(f"<{len(raw)//4}f", raw))


def contact(samples: list[float], ms: int) -> list[float]:
    # Align the first appreciable transient, not the loudest later reflection.
    start = frames(ms)
    region = samples[start:start + frames(70)]
    threshold = max(map(abs, region)) * 0.29
    onset = next(i for i, v in enumerate(region) if abs(v) >= threshold)
    start += max(0, onset - frames(1))
    chunk = samples[start:start + frames(80)]
    scale = 0.82 / max(map(abs, chunk))
    return [v * scale * min(1, i / 18) * (1 - i / (len(chunk) - 1)) ** 1.6
            for i, v in enumerate(chunk)]


def friction(parts: list[list[float]], target: float) -> list[float]:
    fade = frames(18)
    length = SAMPLE_RATE * 2
    bed = []
    index = 0
    while len(bed) < length + fade:
        part = parts[index % len(parts)]
        index += 1
        if len(part) < fade * 2:
            raise ValueError("Missing or too short friction cut")
        # Smooth the recorded writer's rhythm so the user's motion controls it.
        energy = [0.0]
        for x in part:
            energy.append(energy[-1] + x * x)
        floor = 0.09 * energy[-1] / len(part)
        window = frames(12)
        scaled = []
        for i, x in enumerate(part):
            a, b = max(0, i - window), min(len(part), i + window)
            power = (energy[b] - energy[a]) / (b - a)
            scaled.append(x * target / math.sqrt(max(floor, power, 1e-10)))
        if not bed:
            bed.extend(scaled)
        else:
            crossfade(bed, len(bed) - fade, scaled, fade)
            bed.extend(scaled[fade:])
    # Blend the continuation past the loop end into its start, not into silence.
    crossfade(bed, 0, bed[:fade], fade, source=length)
    return [0.78 * math.tanh(x / 0.78) for x in bed[:length]]


def crossfade(bed, offset, incoming, count, source=None):
    start = offset if source is None else source
    for i in range(count):
        angle = math.pi * 0.5 * i / (count - 1)
        bed[offset+i] = bed[start+i] * math.cos(angle) + incoming[i] * math.sin(angle)


def write_caf(samples: list[float], tmp_wav: Path, out_caf: Path) -> None:
    pcm = [max(-32767, min(32767, int(round(x * 32767.0)))) for x in samples]
    with wave.open(str(tmp_wav), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(struct.pack(f"<{len(pcm)}h", *pcm))
    subprocess.run(
        ["afconvert", "-f", "caff", "-d", f"LEI16@{SAMPLE_RATE}", str(tmp_wav), str(out_caf)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-dir", type=Path, help="Optional cache of verified CC0 downloads")
    parser.add_argument("--output-dir", type=Path, default=OUTPUT_DIR)
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        tmp = Path(folder)
        cache = args.source_dir or tmp
        cache.mkdir(parents=True, exist_ok=True)
        for name, (hits, light, firm) in CUTS.items():
            keys = {cut[0] for cut in hits + light + firm}
            raw = {k: read_recording(k, cache) for k in keys}
            samples = []
            for key, ms in hits:
                samples.extend(contact(raw[key], ms))
            for ranges in [light, firm]:
                parts = [raw[key][frames(a):frames(b)] for key, a, b in ranges]
                if name == "pencil_soft":
                    for part in parts:
                        for i in range(1, len(part)):
                            part[i] = 0.52 * part[i] + 0.48 * part[i-1]
                samples.extend(friction(parts, 0.12 if name == "whiteboard_marker" else 0.16))
            if len(samples) != frames(4480):
                raise ValueError(f"Invalid bank layout: {name}")
            write_caf(samples, tmp / f"{name}.wav", args.output_dir / f"{name}.caf")
            print(f"{name}: {len(samples)} frames, CC0 {sorted(keys)}")


if __name__ == "__main__":
    main()
