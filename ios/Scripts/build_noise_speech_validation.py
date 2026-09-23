#!/usr/bin/env python3
"""Build deterministic speech/noise media for NSF922V001.

The script intentionally keeps all generated output below
ios/Reports/NSF922V001/fixtures.  It uses the system `say` voices for the
speech source, numpy/scipy for deterministic signal construction, and ffmpeg
for audio conversion, video assembly, and ALAC round-trip verification.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
import shutil
import subprocess
import sys
import tempfile
import wave
from pathlib import Path
from typing import Any


try:
    import numpy as np
    import scipy
    from scipy import signal
except ImportError as exc:  # pragma: no cover - preflight error path
    raise SystemExit(
        "numpy and scipy are required; use an interpreter that imports both "
        "(the validated macOS interpreter is /usr/bin/python3)"
    ) from exc


REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUTPUT = REPO_ROOT / "ios" / "Reports" / "NSF922V001" / "fixtures"
SAMPLE_RATE = 48_000
DURATION_SECONDS = 20.0
FRAME_RATE = 30
VIDEO_WIDTH = 960
VIDEO_HEIGHT = 540
SEED = 922001
SAY_RATE_WPM = 220
TARGET_PEAK = 0.92
SPEECH_STARTS = (2.0, 8.0, 14.0)
SNR_LEVELS = (10, 0)
NOISE_TYPES = ("fan", "hum", "keyboard")

SPEECH_SCRIPTS = {
    "en": {
        "voice_preference": "Samantha",
        "locale": "en_US",
        "phrases": (
            "The first phrase begins now.",
            "The second phrase is clear.",
            "The third phrase ends here.",
        ),
    },
    "ko": {
        "voice_preference": "Yuna",
        "locale": "ko_KR",
        "phrases": (
            "첫 번째 문장입니다.",
            "두 번째 문장입니다.",
            "세 번째 문장입니다.",
        ),
    },
}


def run_command(args: list[str], *, capture: bool = False) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        args,
        check=True,
        text=True,
        capture_output=capture,
    )


def command_line(args: list[str]) -> str:
    return " ".join(subprocess.list2cmdline([arg]) for arg in args)


def tool_version(tool: str) -> str:
    result = run_command([tool, "-version"], capture=True)
    return (result.stdout or result.stderr).splitlines()[0]


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def parse_voice_inventory() -> list[dict[str, str]]:
    result = run_command(["say", "-v", "?"], capture=True)
    entries: list[dict[str, str]] = []
    pattern = re.compile(r"^(.*?)\s{2,}([a-z]{2}_[A-Z]{2})\s+#\s*(.*)$")
    for line in result.stdout.splitlines():
        match = pattern.match(line.strip())
        if match:
            entries.append(
                {
                    "name": match.group(1).strip(),
                    "locale": match.group(2),
                    "sample": match.group(3).strip(),
                }
            )
    if not entries:
        raise RuntimeError("say -v '?' returned no parseable voices")
    return entries


def select_voice(inventory: list[dict[str, str]], language: str) -> str:
    spec = SPEECH_SCRIPTS[language]
    preferred = spec["voice_preference"]
    locale = spec["locale"]
    for entry in inventory:
        if entry["name"] == preferred and entry["locale"] == locale:
            return entry["name"]
    for entry in inventory:
        if entry["locale"] == locale:
            return entry["name"]
    raise RuntimeError(f"no installed say voice for {language} ({locale})")


def read_pcm_wav(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as handle:
        channels = handle.getnchannels()
        sample_width = handle.getsampwidth()
        sample_rate = handle.getframerate()
        frames = handle.readframes(handle.getnframes())
    if channels != 1 or sample_width != 2 or sample_rate != SAMPLE_RATE:
        raise RuntimeError(
            f"expected mono 16-bit {SAMPLE_RATE}Hz WAV, got "
            f"channels={channels}, width={sample_width}, rate={sample_rate}: {path}"
        )
    return np.frombuffer(frames, dtype="<i2").astype(np.float64) / 32768.0


def write_pcm_wav(path: Path, samples: np.ndarray) -> tuple[str, float]:
    path.parent.mkdir(parents=True, exist_ok=True)
    clipped = np.clip(samples, -1.0, 1.0)
    pcm = np.rint(clipped * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        handle.writeframes(pcm.tobytes())
    return sha256_bytes(pcm.tobytes()), float(np.max(np.abs(pcm)) / 32767.0)


def trim_speech(samples: np.ndarray) -> np.ndarray:
    peak = float(np.max(np.abs(samples)))
    if peak <= 0.0:
        raise RuntimeError("say produced silence")
    threshold = max(0.0015, peak * 0.01)
    active = np.flatnonzero(np.abs(samples) >= threshold)
    if active.size == 0:
        raise RuntimeError("could not locate speech in say output")
    pad = int(round(0.025 * SAMPLE_RATE))
    start = max(0, int(active[0]) - pad)
    end = min(len(samples), int(active[-1]) + pad + 1)
    trimmed = samples[start:end].copy()
    fade = min(int(round(0.008 * SAMPLE_RATE)), len(trimmed) // 8)
    if fade:
        trimmed[:fade] *= np.linspace(0.0, 1.0, fade, endpoint=False)
        trimmed[-fade:] *= np.linspace(1.0, 0.0, fade, endpoint=False)
    return trimmed


def render_say_phrase(
    voice: str,
    phrase: str,
    work_dir: Path,
    index: int,
) -> tuple[np.ndarray, list[str]]:
    aiff_path = work_dir / f"say-{index}.aiff"
    wav_path = work_dir / f"say-{index}.wav"
    say_args = ["say", "-v", voice, "-r", str(SAY_RATE_WPM), "-o", str(aiff_path), phrase]
    run_command(say_args)
    ffmpeg_args = [
        "ffmpeg",
        "-y",
        "-hide_banner",
        "-loglevel",
        "error",
        "-i",
        str(aiff_path),
        "-ar",
        str(SAMPLE_RATE),
        "-ac",
        "1",
        "-c:a",
        "pcm_s16le",
        str(wav_path),
    ]
    run_command(ffmpeg_args)
    return trim_speech(read_pcm_wav(wav_path)), [command_line(say_args), command_line(ffmpeg_args)]


def build_clean_speech(
    language: str,
    voice: str,
    work_dir: Path,
) -> tuple[np.ndarray, list[list[float]], list[dict[str, Any]], list[str]]:
    work_dir.mkdir(parents=True, exist_ok=True)
    total_samples = int(round(DURATION_SECONDS * SAMPLE_RATE))
    clean = np.zeros(total_samples, dtype=np.float64)
    ranges: list[list[float]] = []
    rendered: list[dict[str, Any]] = []
    commands: list[str] = []
    for index, (start_seconds, phrase) in enumerate(zip(SPEECH_STARTS, SPEECH_SCRIPTS[language]["phrases"])):
        phrase_samples, phrase_commands = render_say_phrase(voice, phrase, work_dir, index)
        start = int(round(start_seconds * SAMPLE_RATE))
        end = start + len(phrase_samples)
        if end >= total_samples:
            raise RuntimeError(f"speech phrase exceeds fixture duration: {language} {index}")
        if index + 1 < len(SPEECH_STARTS):
            next_start = int(round(SPEECH_STARTS[index + 1] * SAMPLE_RATE))
            if end >= next_start:
                raise RuntimeError(
                    f"speech phrase {index + 1} overlaps the next phrase for {language}: "
                    f"{end / SAMPLE_RATE:.6f}s >= {SPEECH_STARTS[index + 1]:.6f}s"
                )
        clean[start:end] += phrase_samples
        end_seconds = end / SAMPLE_RATE
        ranges.append([round(start_seconds, 6), round(end_seconds, 6)])
        rendered.append(
            {
                "index": index + 1,
                "start_sec": start_seconds,
                "end_sec": round(end_seconds, 6),
                "duration_sec": round(len(phrase_samples) / SAMPLE_RATE, 6),
                "text": phrase,
            }
        )
        commands.extend(phrase_commands)
    return clean, ranges, rendered, commands


def normalize(signal_data: np.ndarray) -> np.ndarray:
    rms = float(np.sqrt(np.mean(np.square(signal_data))))
    if rms <= 1e-12:
        raise RuntimeError("cannot normalize a silent signal")
    return signal_data / rms


def fan_noise(rng: np.random.Generator, count: int) -> np.ndarray:
    white = rng.standard_normal(count)
    low = signal.lfilter([0.012], [1.0, -0.988], white)
    low = normalize(low)
    broadband = normalize(white)
    t = np.arange(count, dtype=np.float64) / SAMPLE_RATE
    modulation = 0.78 + 0.22 * (0.5 + 0.5 * np.sin(2.0 * math.pi * 4.4 * t + 0.37))
    return normalize((0.62 * broadband + 0.38 * low) * modulation)


def hum_noise(rng: np.random.Generator, count: int) -> np.ndarray:
    t = np.arange(count, dtype=np.float64) / SAMPLE_RATE
    phase = rng.uniform(0.0, 2.0 * math.pi)
    hum = (
        0.70 * np.sin(2.0 * math.pi * 60.0 * t + phase)
        + 0.24 * np.sin(2.0 * math.pi * 120.0 * t + phase * 0.5)
        + 0.12 * np.sin(2.0 * math.pi * 180.0 * t + 0.17)
        + 0.08 * rng.standard_normal(count)
    )
    return normalize(hum)


def keyboard_noise(rng: np.random.Generator, count: int) -> np.ndarray:
    noise = np.zeros(count, dtype=np.float64)
    event_times = (
        0.55,
        1.30,
        2.28,
        2.82,
        3.36,
        4.20,
        5.15,
        6.12,
        7.40,
        8.24,
        8.82,
        9.28,
        10.45,
        11.30,
        12.52,
        13.45,
        14.24,
        14.78,
        15.30,
        16.46,
        17.38,
        18.32,
        19.20,
    )
    for event_index, event_seconds in enumerate(event_times):
        center = int(round(event_seconds * SAMPLE_RATE))
        length = int(round((0.045 + 0.008 * (event_index % 3)) * SAMPLE_RATE))
        start = max(0, center - length // 8)
        end = min(count, start + length)
        local_t = np.arange(end - start, dtype=np.float64) / SAMPLE_RATE
        frequency = 1450.0 + 220.0 * (event_index % 5)
        envelope = np.exp(-local_t * (75.0 + 8.0 * (event_index % 4)))
        click = (
            0.72 * np.sin(2.0 * math.pi * frequency * local_t)
            + 0.28 * rng.standard_normal(end - start)
        ) * envelope
        noise[start:end] += click
    return normalize(noise)


def make_noise(noise_type: str, seed: int, count: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    if noise_type == "fan":
        return fan_noise(rng, count)
    if noise_type == "hum":
        return hum_noise(rng, count)
    if noise_type == "keyboard":
        return keyboard_noise(rng, count)
    if noise_type == "none":
        return np.zeros(count, dtype=np.float64)
    raise ValueError(f"unknown noise type: {noise_type}")


def active_mask(ranges: list[list[float]], count: int) -> np.ndarray:
    mask = np.zeros(count, dtype=bool)
    for start, end in ranges:
        mask[int(round(start * SAMPLE_RATE)) : int(round(end * SAMPLE_RATE))] = True
    return mask


def rms(samples: np.ndarray) -> float:
    return float(np.sqrt(np.mean(np.square(samples))))


def complement_ranges(ranges: list[list[float]]) -> list[list[float]]:
    result: list[list[float]] = []
    cursor = 0.0
    for start, end in ranges:
        if start > cursor:
            result.append([round(cursor, 6), round(start, 6)])
        cursor = end
    if cursor < DURATION_SECONDS:
        result.append([round(cursor, 6), DURATION_SECONDS])
    return result


def load_font(size: int):
    try:
        from PIL import ImageFont

        candidates = (
            "/System/Library/Fonts/Supplemental/Arial.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        )
        for candidate in candidates:
            if Path(candidate).exists():
                return ImageFont.truetype(candidate, size=size)
        return ImageFont.load_default()
    except ImportError as exc:  # pragma: no cover - only used without Pillow
        raise RuntimeError("Pillow is required when ffmpeg drawtext is unavailable") from exc


def format_ranges(ranges: list[list[float]]) -> str:
    return " | ".join(f"{start:05.2f}-{end:05.2f}" for start, end in ranges)


def make_label_png(
    path: Path,
    fixture_id: str,
    language: str,
    noise_type: str,
    snr_db: int | None,
    speech_ranges: list[list[float]],
    noise_ranges: list[list[float]],
) -> None:
    from PIL import Image, ImageDraw

    image = Image.new("RGB", (VIDEO_WIDTH, VIDEO_HEIGHT), (16, 25, 36))
    draw = ImageDraw.Draw(image)
    title_font = load_font(30)
    body_font = load_font(22)
    small_font = load_font(18)
    draw.rectangle((24, 24, VIDEO_WIDTH - 24, VIDEO_HEIGHT - 24), outline=(91, 191, 214), width=3)
    draw.text((44, 42), fixture_id, fill=(235, 249, 255), font=title_font)
    snr_text = "clean control" if snr_db is None else f"active speech SNR {snr_db} dB"
    draw.text((44, 92), f"language={language}   noise={noise_type}   {snr_text}", fill=(188, 225, 236), font=body_font)
    draw.text((44, 145), "TIME 00:00.000 -> 00:20.000", fill=(255, 255, 255), font=body_font)
    draw.text((44, 205), f"SPEECH  {format_ranges(speech_ranges)}", fill=(126, 240, 165), font=body_font)
    draw.text((44, 255), f"NOISE ONLY  {format_ranges(noise_ranges)}", fill=(255, 207, 112), font=small_font)

    bar_left, bar_right = 50, VIDEO_WIDTH - 50
    bar_top, bar_bottom = 338, 390
    draw.rectangle((bar_left, bar_top, bar_right, bar_bottom), fill=(47, 67, 82), outline=(181, 204, 214), width=2)
    for start, end in speech_ranges:
        x1 = bar_left + int((bar_right - bar_left) * start / DURATION_SECONDS)
        x2 = bar_left + int((bar_right - bar_left) * end / DURATION_SECONDS)
        draw.rectangle((x1, bar_top + 4, x2, bar_bottom - 4), fill=(61, 205, 120))
    for second in range(0, 21, 2):
        x = bar_left + int((bar_right - bar_left) * second / DURATION_SECONDS)
        draw.line((x, bar_bottom + 4, x, bar_bottom + 14), fill=(181, 204, 214), width=1)
        draw.text((x - 10, bar_bottom + 19), str(second), fill=(181, 204, 214), font=small_font)
    draw.text((44, 445), "green=speech   gray=noise or silence   reference audio is ALAC", fill=(188, 225, 236), font=small_font)
    image.save(path, format="PNG", optimize=False)


def has_drawtext() -> bool:
    result = run_command(["ffmpeg", "-hide_banner", "-filters"], capture=True)
    return bool(re.search(r"(?m)^\s*[A-Z.]+\s+drawtext\s+", result.stdout + result.stderr))


def create_video(
    video_path: Path,
    mixed_wav: Path,
    fixture_id: str,
    language: str,
    noise_type: str,
    snr_db: int | None,
    speech_ranges: list[list[float]],
    noise_ranges: list[list[float]],
    drawtext_available: bool,
    work_dir: Path,
) -> str:
    video_path.parent.mkdir(parents=True, exist_ok=True)
    if drawtext_available:
        label = f"{fixture_id} | {language} | {noise_type} | " + ("clean" if snr_db is None else f"SNR {snr_db} dB")
        speech = "speech " + format_ranges(speech_ranges)
        filter_graph = (
            f"color=c=0x101924:s={VIDEO_WIDTH}x{VIDEO_HEIGHT}:r={FRAME_RATE}:d={DURATION_SECONDS},"
            f"drawtext=fontcolor=white:fontsize=30:x=44:y=42:text='{label}',"
            "drawtext=fontcolor=white:fontsize=26:x=44:y=100:text='time %{pts\\:hms}',"
            f"drawtext=fontcolor=0x7ef0a5:fontsize=22:x=44:y=155:text='{speech}'"
        )
        args = [
            "ffmpeg",
            "-y",
            "-hide_banner",
            "-loglevel",
            "error",
            "-f",
            "lavfi",
            "-i",
            filter_graph,
            "-i",
            str(mixed_wav),
            "-map",
            "0:v:0",
            "-map",
            "1:a:0",
            "-t",
            str(DURATION_SECONDS),
            "-c:v",
            "libx264",
            "-preset",
            "veryfast",
            "-crf",
            "30",
            "-pix_fmt",
            "yuv420p",
            "-c:a",
            "alac",
            "-ar",
            str(SAMPLE_RATE),
            "-ac",
            "1",
            "-movflags",
            "+faststart",
            str(video_path),
        ]
        run_command(args)
        return "ffmpeg-drawtext"

    label_png = work_dir / f"{fixture_id}.png"
    make_label_png(label_png, fixture_id, language, noise_type, snr_db, speech_ranges, noise_ranges)
    args = [
        "ffmpeg",
        "-y",
        "-hide_banner",
        "-loglevel",
        "error",
        "-loop",
        "1",
        "-framerate",
        str(FRAME_RATE),
        "-i",
        str(label_png),
        "-i",
        str(mixed_wav),
        "-map",
        "0:v:0",
        "-map",
        "1:a:0",
        "-t",
        str(DURATION_SECONDS),
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-crf",
        "30",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "alac",
        "-ar",
        str(SAMPLE_RATE),
        "-ac",
        "1",
        "-movflags",
        "+faststart",
        str(video_path),
    ]
    run_command(args)
    return "pillow-raster-fallback"


def ffprobe_json(path: Path) -> dict[str, Any]:
    result = run_command(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration:stream=index,codec_type,codec_name,sample_rate,channels,duration",
            "-of",
            "json",
            str(path),
        ],
        capture=True,
    )
    return json.loads(result.stdout)


def verify_video_audio(video_path: Path, mixed_wav: Path, work_dir: Path) -> dict[str, Any]:
    probe = ffprobe_json(video_path)
    format_duration = float(probe["format"]["duration"])
    streams = probe.get("streams", [])
    audio_stream = next((stream for stream in streams if stream.get("codec_type") == "audio"), None)
    if audio_stream is None:
        raise RuntimeError(f"video has no audio stream: {video_path}")
    if audio_stream.get("codec_name") != "alac":
        raise RuntimeError(f"video audio is not ALAC: {video_path}")
    if int(audio_stream.get("sample_rate", 0)) != SAMPLE_RATE or int(audio_stream.get("channels", 0)) != 1:
        raise RuntimeError(f"video audio format mismatch: {video_path}")
    extracted = work_dir / f"{video_path.stem}-extracted.wav"
    run_command(
        [
            "ffmpeg",
            "-y",
            "-hide_banner",
            "-loglevel",
            "error",
            "-i",
            str(video_path),
            "-map",
            "0:a:0",
            "-c:a",
            "pcm_s16le",
            "-ar",
            str(SAMPLE_RATE),
            "-ac",
            "1",
            "-f",
            "wav",
            str(extracted),
        ]
    )
    source = read_pcm_wav(mixed_wav)
    round_trip = read_pcm_wav(extracted)
    if source.shape != round_trip.shape or not np.array_equal(source, round_trip):
        raise RuntimeError(f"ALAC round-trip PCM mismatch: {video_path}")
    with wave.open(str(extracted), "rb") as handle:
        pcm_bytes = handle.readframes(handle.getnframes())
    return {
        "duration_sec": round(format_duration, 6),
        "audio_codec": audio_stream["codec_name"],
        "audio_sample_rate": int(audio_stream["sample_rate"]),
        "audio_channels": int(audio_stream["channels"]),
        "audio_pcm_sha256": sha256_bytes(pcm_bytes),
        "audio_pcm_exact_match": True,
    }


def remove_previous_outputs(output_dir: Path) -> None:
    manifest_path = output_dir / "manifest.json"
    if not manifest_path.exists():
        return
    try:
        previous = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        previous = {}
    paths: set[str] = set()
    for fixture in previous.get("fixtures", []):
        for key in ("video", "clean_wav", "mixed_wav", "noise_wav"):
            if isinstance(fixture.get(key), str):
                paths.add(fixture[key])
    for relative in paths | {"manifest.json"}:
        candidate = (output_dir / relative).resolve()
        if candidate != output_dir.resolve() and output_dir.resolve() in candidate.parents and candidate.exists():
            if candidate.is_file() or candidate.is_symlink():
                candidate.unlink()
    for child in (output_dir / "audio", output_dir / "video"):
        if child.exists() and not any(child.iterdir()):
            child.rmdir()


def fixture_id(language: str, noise_type: str, snr_db: int | None) -> str:
    if snr_db is None:
        return f"NSF922V001_{language.upper()}_CLEAN_CONTROL"
    return f"NSF922V001_{language.upper()}_{noise_type.upper()}_SNR{snr_db}"


def build_fixture(
    output_dir: Path,
    language: str,
    clean: np.ndarray,
    speech_ranges: list[list[float]],
    noise_type: str,
    snr_db: int | None,
    seed: int,
    drawtext_available: bool,
    work_dir: Path,
) -> dict[str, Any]:
    identifier = fixture_id(language, noise_type, snr_db)
    count = len(clean)
    speech = active_mask(speech_ranges, count)
    noise_base = make_noise(noise_type, seed, count)
    speech_rms = rms(clean[speech])
    noise_base_rms = rms(noise_base[speech]) if noise_type != "none" else 0.0
    if snr_db is None:
        noise = np.zeros_like(clean)
    else:
        if noise_base_rms <= 1e-12:
            raise RuntimeError(f"noise has no active-speech energy: {identifier}")
        desired_noise_rms = speech_rms / (10.0 ** (snr_db / 20.0))
        noise = noise_base * (desired_noise_rms / noise_base_rms)
    mixed = clean + noise
    raw_peak = float(max(np.max(np.abs(clean)), np.max(np.abs(noise)), np.max(np.abs(mixed))))
    common_gain = min(1.0, TARGET_PEAK / raw_peak) if raw_peak > 0.0 else 1.0
    clean_scaled = clean * common_gain
    noise_scaled = noise * common_gain
    mixed_scaled = mixed * common_gain
    after_peak = float(np.max(np.abs(mixed_scaled)))
    measured_snr = None
    if snr_db is not None:
        measured_snr = 20.0 * math.log10(rms(clean_scaled[speech]) / rms(noise_scaled[speech]))

    audio_dir = output_dir / "audio"
    video_dir = output_dir / "video"
    clean_path = audio_dir / f"{identifier}_clean.wav"
    noise_path = audio_dir / f"{identifier}_noise.wav"
    mixed_path = audio_dir / f"{identifier}_mixed.wav"
    video_path = video_dir / f"{identifier}.mov"
    clean_hash, clean_peak = write_pcm_wav(clean_path, clean_scaled)
    noise_hash, noise_peak = write_pcm_wav(noise_path, noise_scaled)
    mixed_hash, mixed_peak = write_pcm_wav(mixed_path, mixed_scaled)
    renderer = create_video(
        video_path,
        mixed_path,
        identifier,
        language,
        noise_type,
        snr_db,
        speech_ranges,
        complement_ranges(speech_ranges),
        drawtext_available,
        work_dir,
    )
    video_verification = verify_video_audio(video_path, mixed_path, work_dir)
    if abs(video_verification["duration_sec"] - DURATION_SECONDS) > 0.01:
        raise RuntimeError(f"video duration mismatch: {video_path}")
    if after_peak > TARGET_PEAK + 0.0001 or mixed_peak > TARGET_PEAK + 0.0001:
        raise RuntimeError(f"clipping headroom failure: {identifier}")
    if snr_db is not None and abs(measured_snr - snr_db) > 0.02:
        raise RuntimeError(f"active speech SNR mismatch for {identifier}: {measured_snr:.6f} dB")
    return {
        "id": identifier,
        "language": language,
        "noise": noise_type,
        "snr_db": snr_db,
        "video": video_path.relative_to(output_dir).as_posix(),
        "clean_wav": clean_path.relative_to(output_dir).as_posix(),
        "mixed_wav": mixed_path.relative_to(output_dir).as_posix(),
        "noise_wav": noise_path.relative_to(output_dir).as_posix(),
        "speech_ranges": speech_ranges,
        "noise_ranges": complement_ranges(speech_ranges),
        "common_gain_db": round(20.0 * math.log10(common_gain), 9),
        "common_gain_linear": round(common_gain, 12),
        "raw_peak_before_gain": round(raw_peak, 9),
        "peak_after_gain": round(after_peak, 9),
        "measured_active_speech_snr_db": None if measured_snr is None else round(measured_snr, 9),
        "audio_pcm_sha256": mixed_hash,
        "clean_wav_sha256": clean_hash,
        "noise_wav_sha256": noise_hash,
        "clean_peak": round(clean_peak, 9),
        "noise_peak": round(noise_peak, 9),
        "mixed_peak": round(mixed_peak, 9),
        "video_label_renderer": renderer,
        "video_verification": video_verification,
    }


def build_manifest(output_dir: Path, inventory: list[dict[str, str]], voices: dict[str, str], drawtext_available: bool) -> dict[str, Any]:
    work_dir = Path(tempfile.mkdtemp(prefix="nsf922v001-"))
    try:
        total_samples = int(round(DURATION_SECONDS * SAMPLE_RATE))
        clean_by_language: dict[str, tuple[np.ndarray, list[list[float]], list[dict[str, Any]], list[str]]] = {}
        for language in ("en", "ko"):
            clean_by_language[language] = build_clean_speech(language, voices[language], work_dir / language)

        fixtures: list[dict[str, Any]] = []
        all_say_commands: dict[str, list[str]] = {}
        speech_metadata: dict[str, list[dict[str, Any]]] = {}
        for language in ("en", "ko"):
            clean, ranges, rendered, commands = clean_by_language[language]
            if len(clean) != total_samples:
                raise RuntimeError(f"unexpected clean sample count for {language}")
            all_say_commands[language] = commands
            speech_metadata[language] = rendered
            fixtures.append(
                build_fixture(
                    output_dir,
                    language,
                    clean,
                    ranges,
                    "none",
                    None,
                    SEED + (0 if language == "en" else 1000),
                    drawtext_available,
                    work_dir,
                )
            )
            for noise_index, noise_type in enumerate(NOISE_TYPES):
                for snr_index, snr_db in enumerate(SNR_LEVELS):
                    fixtures.append(
                        build_fixture(
                            output_dir,
                            language,
                            clean,
                            ranges,
                            noise_type,
                            snr_db,
                            SEED + (0 if language == "en" else 1000) + noise_index * 100 + snr_index * 10,
                            drawtext_available,
                            work_dir,
                        )
                    )
        return {
            "fixtures": fixtures,
            "sample_rate": SAMPLE_RATE,
            "duration": DURATION_SECONDS,
            "generation": {
                "fixture_id": "NSF922V001",
                "seed": SEED,
                "python": {
                    "executable": sys.executable,
                    "version": sys.version.split()[0],
                    "numpy": np.__version__,
                    "scipy": scipy.__version__,
                },
                "say": {
                    "voices": voices,
                    "rate_wpm": SAY_RATE_WPM,
                    "starts_sec": list(SPEECH_STARTS),
                    "scripts": SPEECH_SCRIPTS,
                    "rendered_phrases": speech_metadata,
                    "commands": all_say_commands,
                    "installed_voice_inventory": inventory,
                },
                "noise": {
                    "types": list(NOISE_TYPES),
                    "snr_levels_db": list(SNR_LEVELS),
                    "algorithm": "numpy.default_rng plus scipy.signal.lfilter",
                    "seed_derivation": "SEED + language_offset + noise_index * 100 + snr_index * 10",
                },
                "audio": {
                    "channels": 1,
                    "sample_format": "signed 16-bit PCM WAV before ALAC mux",
                    "target_peak": TARGET_PEAK,
                    "gain_policy": "one common non-amplifying gain per fixture applied to clean, noise, and mixed PCM",
                },
                "video": {
                    "container": "MOV",
                    "video_codec": "libx264",
                    "audio_codec": "ALAC",
                    "width": VIDEO_WIDTH,
                    "height": VIDEO_HEIGHT,
                    "frame_rate": FRAME_RATE,
                    "drawtext_available": drawtext_available,
                    "label_renderer": "ffmpeg-drawtext" if drawtext_available else "pillow-raster-fallback",
                    "fallback_reason": None if drawtext_available else "installed ffmpeg has no drawtext filter",
                },
                "tools": {
                    "ffmpeg": tool_version("ffmpeg"),
                    "ffprobe": tool_version("ffprobe"),
                    "say": "/usr/bin/say",
                },
            },
        }
    finally:
        shutil.rmtree(work_dir, ignore_errors=True)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="replace the completed manifest and its generated paths",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    output_dir = args.output_dir.resolve()
    if output_dir != DEFAULT_OUTPUT.resolve() and DEFAULT_OUTPUT.resolve() not in output_dir.parents:
        raise SystemExit(f"output must stay below {DEFAULT_OUTPUT}")
    output_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = output_dir / "manifest.json"
    if manifest_path.exists() and not args.overwrite:
        raise SystemExit(
            f"completed fixture manifest already exists: {manifest_path}; "
            "pass --overwrite to regenerate it"
        )
    if args.overwrite:
        remove_previous_outputs(output_dir)
    inventory = parse_voice_inventory()
    voices = {language: select_voice(inventory, language) for language in SPEECH_SCRIPTS}
    drawtext_available = has_drawtext()
    manifest = build_manifest(output_dir, inventory, voices, drawtext_available)
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    mixed_count = sum(1 for fixture in manifest["fixtures"] if fixture["snr_db"] is not None)
    clean_count = len(manifest["fixtures"]) - mixed_count
    print(json.dumps({
        "manifest": str(manifest_path),
        "fixture_count": len(manifest["fixtures"]),
        "mixed_video_count": mixed_count,
        "clean_control_count": clean_count,
        "drawtext_available": drawtext_available,
        "label_renderer": manifest["generation"]["video"]["label_renderer"],
        "status": "PASS",
    }, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
