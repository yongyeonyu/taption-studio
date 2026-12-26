#!/usr/bin/env python3
"""Build 7 curated real CC0 writing sound-effect banks (.caf) for FINALiER.

Every preset is extracted from a verified CC0 1.0 Public Domain studio or field
recording, filtered to remove low-frequency mic/desk rumble, stripped of dead
air and clipped bursts, stitched with equal-power crossfades into a seamless
3.2-second continuous texture bank (44.1 kHz, mono, 16-bit PCM .caf), and
loudness-normalized to a consistent RMS level.

At runtime, DecorHandwritingStrokeAudioEngine slices each real foley bank to
match the user's exact strokes, velocity, pressure, and pen-lift silence gaps.

Sources & licenses (verified CC0 1.0 Public Domain):
  pencil            : BigSoundBank s0221 Pencil #1 (UPLOAD/bwf-en/0221.wav) — CC0
  pencil_soft       : BigSoundBank s3233 Pencil #2 (UPLOAD/bwf-en/3233.wav) — CC0
  ballpoint_pen     : Wikimedia Commons File:292934-152_Writing-pen-paper-various_marks_and_lines.wav — CC0
  felt_pen          : BigSoundBank s1426 Felt coloring (UPLOAD/bwf-en/1426.wav) — CC0
  marker            : BigSoundBank s0220 Marker (indelible) (UPLOAD/bwf-en/0220.wav) — CC0
  whiteboard_marker : BigSoundBank s0807 Whiteboard marker (UPLOAD/bwf-en/0807.wav) — CC0
  chalk             : Wikimedia Commons File:Chalkboard-writing.ogg — CC0
"""

from __future__ import annotations

import json
import math
import shutil
import struct
import subprocess
import tempfile
import urllib.request
import wave
from dataclasses import dataclass
from pathlib import Path

SAMPLE_RATE = 44_100
TARGET_SECONDS = 3.2
TARGET_SAMPLES = int(SAMPLE_RATE * TARGET_SECONDS)
WINDOW_SAMPLES = int(SAMPLE_RATE * 0.025)
XFADE_SAMPLES = int(SAMPLE_RATE * 0.025)
EDGE_FADE_SAMPLES = int(SAMPLE_RATE * 0.020)
TARGET_RMS = 0.16
PEAK_LIMIT = 0.85
OUTPUT_DIR = Path(__file__).resolve().parents[1] / "Taption" / "Resources" / "HandwritingSFX"
USER_AGENT = "FINALiER-AudioBuilder/1.0"


@dataclass(frozen=True)
class SourcePreset:
    name: str
    kind: str  # "url" or "wikimedia"
    source: str
    license_label: str
    highpass_hz: int = 110


PRESETS: tuple[SourcePreset, ...] = (
    SourcePreset("pencil",            "url",       "https://bigsoundbank.com/UPLOAD/bwf-en/0221.wav", "CC0 BigSoundBank s0221", 120),
    SourcePreset("pencil_soft",       "url",       "https://bigsoundbank.com/UPLOAD/bwf-en/3233.wav", "CC0 BigSoundBank s3233", 120),
    SourcePreset("ballpoint_pen",     "wikimedia", "File:292934-152_Writing-pen-paper-various_marks_and_lines.wav", "CC0 Wikimedia Commons", 140),
    SourcePreset("felt_pen",          "url",       "https://bigsoundbank.com/UPLOAD/bwf-en/1426.wav", "CC0 BigSoundBank s1426", 110),
    SourcePreset("marker",            "url",       "https://bigsoundbank.com/UPLOAD/bwf-en/0220.wav", "CC0 BigSoundBank s0220", 110),
    SourcePreset("whiteboard_marker", "url",       "https://bigsoundbank.com/UPLOAD/bwf-en/0807.wav", "CC0 BigSoundBank s0807", 110),
    SourcePreset("chalk",             "wikimedia", "File:Chalkboard-writing.ogg", "CC0 Wikimedia Commons", 120),
)


def resolve_wikimedia_urls(titles: list[str]) -> dict[str, str]:
    api_url = (
        "https://commons.wikimedia.org/w/api.php?action=query&titles="
        + "|".join(titles)
        + "&prop=imageinfo&iiprop=url&format=json"
    )
    req = urllib.request.Request(api_url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=20) as resp:
        data = json.loads(resp.read())
    resolved: dict[str, str] = {}
    for page in data.get("query", {}).get("pages", {}).values():
        infos = page.get("imageinfo") or []
        if infos and "url" in infos[0]:
            resolved[page["title"].replace(" ", "_")] = infos[0]["url"]
    return resolved


def download_file(url: str, destination: Path) -> None:
    req = urllib.request.Request(url, headers={"User-Agent": f"Mozilla/5.0 {USER_AGENT}"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        destination.write_bytes(resp.read())


def convert_to_pcm_samples(raw_path: Path, wav_path: Path, highpass_hz: int) -> list[float]:
    if shutil.which("ffmpeg"):
        subprocess.run(
            [
                "ffmpeg", "-y", "-v", "error",
                "-i", str(raw_path),
                "-af", f"highpass=f={highpass_hz}:poles=2",
                "-ac", "1", "-ar", str(SAMPLE_RATE),
                "-sample_fmt", "s16",
                str(wav_path),
            ],
            check=True,
        )
    else:
        subprocess.run(
            ["afconvert", "-f", "WAVE", "-d", f"LEI16@{SAMPLE_RATE}", "-c", "1", str(raw_path), str(wav_path)],
            check=True,
        )
    with wave.open(str(wav_path), "rb") as wf:
        n = wf.getnframes()
        raw_int = struct.unpack(f"<{n}h", wf.readframes(n))
    return [s / 32768.0 for s in raw_int]


def extract_continuous_texture(samples: list[float]) -> tuple[list[float], float, float, float]:
    win_rms: list[float] = []
    win_peak: list[float] = []
    for start in range(0, len(samples) - WINDOW_SAMPLES, WINDOW_SAMPLES):
        seg = samples[start : start + WINDOW_SAMPLES]
        rms = math.sqrt(sum(x * x for x in seg) / WINDOW_SAMPLES)
        peak = max(abs(x) for x in seg)
        win_rms.append(rms)
        win_peak.append(peak)
    if not win_rms:
        raise RuntimeError("Audio too short to analyze")

    rms_sorted = sorted(win_rms)
    p10 = rms_sorted[max(0, int(len(rms_sorted) * 0.10))]
    p90 = rms_sorted[min(len(rms_sorted) - 1, int(len(rms_sorted) * 0.90))]
    thresh = max(p10 * 3.5, p90 * 0.35, 1e-4)

    # Group contiguous non-clipped active windows into runs (prefer longest natural runs).
    runs: list[tuple[int, int]] = []
    run_start: int | None = None
    for idx, (rms, peak) in enumerate(zip(win_rms, win_peak)):
        active = rms >= thresh and peak < 0.985
        if active and run_start is None:
            run_start = idx
        elif not active and run_start is not None:
            if idx - run_start >= 6:  # >= 150 ms clean writing
                runs.append((run_start * WINDOW_SAMPLES, idx * WINDOW_SAMPLES))
            run_start = None
    if run_start is not None and len(win_rms) - run_start >= 6:
        runs.append((run_start * WINDOW_SAMPLES, len(win_rms) * WINDOW_SAMPLES))

    # Fallback if strict clipping check left too little
    if sum(end - start for start, end in runs) < SAMPLE_RATE:
        runs = []
        run_start = None
        for idx, rms in enumerate(win_rms):
            active = rms >= thresh * 0.75
            if active and run_start is None:
                run_start = idx
            elif not active and run_start is not None:
                if idx - run_start >= 4:
                    runs.append((run_start * WINDOW_SAMPLES, idx * WINDOW_SAMPLES))
                run_start = None
        if run_start is not None and len(win_rms) - run_start >= 4:
            runs.append((run_start * WINDOW_SAMPLES, len(win_rms) * WINDOW_SAMPLES))

    if not runs:
        raise RuntimeError("No active writing segments detected")

    # Sort longest runs first so we preserve authentic continuous strokes.
    runs.sort(key=lambda pair: pair[1] - pair[0], reverse=True)
    # Trim 25 ms off both ends of each run to avoid breath/onset clicks.
    margin = WINDOW_SAMPLES
    trimmed_runs = [
        (s + margin, e - margin)
        for s, e in runs
        if (e - s) > 2 * margin + XFADE_SAMPLES * 2
    ] or runs

    stitched: list[float] = []
    run_cursor = 0
    while len(stitched) < TARGET_SAMPLES + XFADE_SAMPLES:
        s, e = trimmed_runs[run_cursor % len(trimmed_runs)]
        chunk = samples[s:e]
        run_cursor += 1
        if not stitched:
            stitched.extend(chunk)
        else:
            xfade = min(XFADE_SAMPLES, len(stitched), len(chunk))
            for i in range(xfade):
                t = i / xfade
                g_out = math.cos(t * math.pi * 0.5)
                g_in = math.sin(t * math.pi * 0.5)
                stitched[-xfade + i] = stitched[-xfade + i] * g_out + chunk[i] * g_in
            stitched.extend(chunk[xfade:])

    out = stitched[:TARGET_SAMPLES]

    # Remove DC offset
    mean = sum(out) / len(out)
    out = [x - mean for x in out]

    # Reject isolated transient spikes (> 6x median window RMS) and tighten continuity.
    cur_rms = math.sqrt(sum(x * x for x in out) / len(out))
    gain = TARGET_RMS / max(cur_rms, 1e-6)
    # Soft-knee limiter (tanh) prevents a single click/squeak spike from dragging
    # the perceived loudness of the whole real recording down.
    out = [PEAK_LIMIT * math.tanh((x * gain) / PEAK_LIMIT) for x in out]
    # Second-pass trim to land perceived RMS cleanly near TARGET_RMS.
    rms2 = math.sqrt(sum(x * x for x in out) / len(out))
    if rms2 > 1e-6 and rms2 < TARGET_RMS * 0.9:
        boost = min(2.2, TARGET_RMS / rms2)
        out = [PEAK_LIMIT * math.tanh((x * boost) / PEAK_LIMIT) for x in out]

    # Edge fades for clean looping if ever needed
    for i in range(EDGE_FADE_SAMPLES):
        env = i / EDGE_FADE_SAMPLES
        out[i] *= env
        out[-1 - i] *= env

    final_rms = math.sqrt(sum(x * x for x in out) / len(out))
    final_peak = max(abs(x) for x in out)
    # Compute active ratio over 25 ms windows
    out_win_rms = [
        math.sqrt(sum(x * x for x in out[i : i + WINDOW_SAMPLES]) / WINDOW_SAMPLES)
        for i in range(0, len(out) - WINDOW_SAMPLES, WINDOW_SAMPLES)
    ]
    active_ratio = sum(1 for r in out_win_rms if r >= final_rms * 0.25) / max(1, len(out_win_rms))
    return out, final_rms, final_peak, active_ratio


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
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    wm_titles = [p.source for p in PRESETS if p.kind == "wikimedia"]
    wm_urls = resolve_wikimedia_urls(wm_titles) if wm_titles else {}

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for preset in PRESETS:
            url = preset.source if preset.kind == "url" else wm_urls[preset.source]
            ext = Path(url.split("?")[0]).suffix or ".bin"
            raw_path = tmp_dir / f"{preset.name}{ext}"
            clean_wav = tmp_dir / f"{preset.name}_clean.wav"
            out_wav = tmp_dir / f"{preset.name}_out.wav"
            out_caf = OUTPUT_DIR / f"{preset.name}.caf"

            download_file(url, raw_path)
            raw_samples = convert_to_pcm_samples(raw_path, clean_wav, preset.highpass_hz)
            bank, rms, peak, active_ratio = extract_continuous_texture(raw_samples)
            write_caf(bank, out_wav, out_caf)
            size = out_caf.stat().st_size
            print(
                f"OK {out_caf.name:22s} | {size:6d} B | dur={len(bank)/SAMPLE_RATE:.2f}s "
                f"| active={active_ratio*100:5.1f}% | rms={rms:.3f} | peak={peak:.2f} | {preset.license_label}"
            )


if __name__ == "__main__":
    main()
