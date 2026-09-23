#!/usr/bin/env python3
"""Score Taption audio-enhancement ALAC outputs against waveform fixtures."""

from __future__ import annotations

import argparse
import csv
import json
import math
import re
import subprocess
import sys
import wave
from pathlib import Path
from typing import Any


REQUEST_ID = "NSF922V001"
SAMPLE_RATE = 48_000
MAX_ALIGNMENT_MS = 100
GATED_LEVEL = 5
MIN_NOISE_REDUCTION_DB = 3.0
MIN_SI_SDR_DELTA_DB = -1.0
LISTENING_HEADROOM = 0.92
LISTENING_SPEECH_RMS = 0.25

_np: Any = None
_correlate: Any = None
_correlation_lags: Any = None


class EvaluationError(ValueError):
    """A malformed fixture or result prevents a trustworthy score."""


def load_numeric() -> tuple[Any, Any, Any]:
    """Load the only non-stdlib dependencies lazily so --help still works."""

    global _np, _correlate, _correlation_lags
    if _np is not None:
        return _np, _correlate, _correlation_lags
    try:
        import numpy as np
        from scipy.signal import correlate, correlation_lags
    except ImportError as error:
        raise EvaluationError(
            "NumPy and SciPy are required; run with an interpreter that provides "
            "both, for example: uv run --no-project --with numpy --with scipy"
        ) from error
    _np = np
    _correlate = correlate
    _correlation_lags = correlation_lags
    return _np, _correlate, _correlation_lags


def load_json(path: Path) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise EvaluationError(f"cannot read JSON {path}: {error}") from error


def require_number(value: Any, field: str, *, positive: bool = False) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise EvaluationError(f"{field} must be numeric")
    number = float(value)
    if not math.isfinite(number) or (positive and number <= 0):
        raise EvaluationError(f"{field} must be finite and {'positive' if positive else 'valid'}")
    return number


def fixture_manifest(fixtures_root: Path) -> dict[str, Any]:
    preferred = ("manifest.json", "fixture-manifest.json", "fixtures.json")
    manifest_path = next((fixtures_root / name for name in preferred if (fixtures_root / name).is_file()), None)
    if manifest_path is None:
        candidates = sorted(fixtures_root.glob("*.json"))
        if len(candidates) != 1:
            raise EvaluationError(f"expected one fixture manifest in {fixtures_root}")
        manifest_path = candidates[0]
    payload = load_json(manifest_path)
    if not isinstance(payload, dict):
        raise EvaluationError("fixture manifest root must be an object")
    sample_rate = require_number(payload.get("sample_rate"), "manifest.sample_rate", positive=True)
    if int(sample_rate) != SAMPLE_RATE:
        raise EvaluationError(f"manifest.sample_rate must be {SAMPLE_RATE}")
    require_number(payload.get("duration"), "manifest.duration", positive=True)
    fixtures = payload.get("fixtures")
    if not isinstance(fixtures, list) or not fixtures:
        raise EvaluationError("manifest.fixtures must be a non-empty list")
    for index, fixture in enumerate(fixtures):
        if not isinstance(fixture, dict):
            raise EvaluationError(f"manifest.fixtures[{index}] must be an object")
        for field in ("id", "language", "video", "clean_wav", "mixed_wav"):
            if not isinstance(fixture.get(field), str) or not fixture[field]:
                raise EvaluationError(f"manifest.fixtures[{index}].{field} is required")
        if "noise_wav" not in fixture:
            raise EvaluationError(f"manifest.fixtures[{index}].noise_wav is required")
        parse_ranges(fixture.get("speech_ranges"), f"fixtures[{index}].speech_ranges", required=True)
        parse_ranges(fixture.get("noise_ranges"), f"fixtures[{index}].noise_ranges", required=False)
    payload["_path"] = str(manifest_path)
    return payload


def parse_ranges(value: Any, field: str, *, required: bool) -> list[tuple[float, float]]:
    if value is None:
        if required:
            raise EvaluationError(f"{field} is required")
        return []
    if not isinstance(value, list):
        raise EvaluationError(f"{field} must be a list")
    ranges: list[tuple[float, float]] = []
    for index, item in enumerate(value):
        if not isinstance(item, list) or len(item) != 2:
            raise EvaluationError(f"{field}[{index}] must be [start, end]")
        start = require_number(item[0], f"{field}[{index}][0]")
        end = require_number(item[1], f"{field}[{index}][1]")
        if start < 0 or end <= start:
            raise EvaluationError(f"{field}[{index}] must have 0 <= start < end")
        ranges.append((start, end))
    if required and not ranges:
        raise EvaluationError(f"{field} must not be empty")
    return ranges


def fixture_path(fixtures_root: Path, fixture: dict[str, Any], field: str) -> Path | None:
    value = fixture.get(field)
    if value is None and field == "noise_wav":
        return None
    if not isinstance(value, str) or not value:
        raise EvaluationError(f"fixture {fixture.get('id')} missing {field}")
    path = Path(value)
    return path if path.is_absolute() else fixtures_root / path


def find_fixture(manifest: dict[str, Any], video: str) -> dict[str, Any]:
    requested = Path(video).as_posix()
    matches = [fixture for fixture in manifest["fixtures"] if Path(fixture["video"]).as_posix() == requested]
    if not matches:
        requested_name = Path(requested).name
        matches = [fixture for fixture in manifest["fixtures"] if Path(fixture["video"]).name == requested_name]
    if len(matches) != 1:
        raise EvaluationError(f"input video does not identify one fixture: {video}")
    return matches[0]


def decode_audio(path: Path, sample_rate: int = SAMPLE_RATE) -> Any:
    np, _, _ = load_numeric()
    if not path.is_file():
        raise EvaluationError(f"audio file not found: {path}")
    command = [
        "ffmpeg",
        "-hide_banner",
        "-v",
        "error",
        "-nostdin",
        "-i",
        str(path),
        "-map",
        "0:a:0",
        "-vn",
        "-ac",
        "1",
        "-ar",
        str(sample_rate),
        "-f",
        "f32le",
        "pipe:1",
    ]
    completed = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if completed.returncode != 0:
        detail = completed.stderr.decode("utf-8", errors="replace").strip()
        raise EvaluationError(f"ffmpeg failed for {path}: {detail or completed.returncode}")
    samples = np.frombuffer(completed.stdout, dtype="<f4").astype(np.float64)
    if samples.size == 0:
        raise EvaluationError(f"ffmpeg produced no mono audio for {path}")
    if not np.all(np.isfinite(samples)):
        raise EvaluationError(f"decoded audio contains non-finite samples: {path}")
    return samples


def mask_for_ranges(length: int, ranges: list[tuple[float, float]], sample_rate: int) -> Any:
    np, _, _ = load_numeric()
    mask = np.zeros(length, dtype=bool)
    for start, end in ranges:
        first = max(0, min(length, int(math.floor(start * sample_rate))))
        last = max(first, min(length, int(math.ceil(end * sample_rate))))
        mask[first:last] = True
    return mask


def overlap(reference: Any, output: Any, delay_samples: int) -> tuple[Any, Any, int]:
    if delay_samples >= 0:
        reference_start = 0
        output_start = delay_samples
    else:
        reference_start = -delay_samples
        output_start = 0
    length = min(reference.size - reference_start, output.size - output_start)
    if length <= 0:
        raise EvaluationError("aligned audio has no overlapping samples")
    return (
        reference[reference_start : reference_start + length],
        output[output_start : output_start + length],
        reference_start,
    )


def align_to_reference(reference: Any, output: Any, sample_rate: int = SAMPLE_RATE) -> tuple[Any, Any, int, int]:
    """Find output-start delay relative to reference within the bounded window."""

    np, correlate, correlation_lags = load_numeric()
    max_delay = int(round(MAX_ALIGNMENT_MS * sample_rate / 1000))
    reference_centered = reference - np.mean(reference)
    output_centered = output - np.mean(output)
    correlation = correlate(output_centered, reference_centered, mode="full", method="fft")
    lags = correlation_lags(output.size, reference.size, mode="full")
    allowed = np.abs(lags) <= max_delay
    if not np.any(allowed):
        raise EvaluationError("alignment window contains no candidates")
    candidate_indexes = np.flatnonzero(allowed)
    best_index = candidate_indexes[int(np.argmax(correlation[allowed]))]
    delay_samples = int(lags[best_index])
    aligned_reference, aligned_output, reference_start = overlap(reference, output, delay_samples)
    return aligned_reference, aligned_output, delay_samples, reference_start


def rms(samples: Any) -> float:
    np, _, _ = load_numeric()
    if samples.size == 0:
        return 0.0
    return float(np.sqrt(np.mean(np.square(samples))))


def projection_gain(signal: Any, target: Any) -> float | None:
    denominator = float(target @ target)
    if denominator <= 1e-18:
        return None
    return float((signal @ target) / denominator)


def si_sdr(estimate: Any, target: Any) -> float:
    denominator = float(target @ target)
    if denominator <= 1e-18:
        return math.nan
    scale = float((estimate @ target) / denominator)
    target_component = scale * target
    residual = estimate - target_component
    residual_energy = float(residual @ residual)
    target_energy = float(target_component @ target_component)
    if residual_energy <= 1e-24:
        return math.inf
    if target_energy <= 1e-24:
        return -math.inf
    return 10.0 * math.log10(target_energy / residual_energy)


def clipping(signal: Any) -> tuple[int, float]:
    count = int((abs(signal) >= 0.999).sum())
    return count, float(count / signal.size) if signal.size else 0.0


def normalized_noise_reduction(
    input_noise: Any,
    output_noise: Any,
    input_speech: Any,
    output_speech: Any,
    clean_speech: Any,
) -> tuple[float | None, float | None, float | None]:
    """Compare noise RMS after each signal is divided by its speech projection gain."""

    input_gain = projection_gain(input_speech, clean_speech)
    output_gain = projection_gain(output_speech, clean_speech)
    if input_gain is None or output_gain is None or abs(input_gain) <= 1e-12 or abs(output_gain) <= 1e-12:
        return None, input_gain, output_gain
    input_normalized_rms = rms(input_noise) / abs(input_gain)
    output_normalized_rms = rms(output_noise) / abs(output_gain)
    if output_normalized_rms <= 1e-18:
        return math.inf, input_gain, output_gain
    if input_normalized_rms <= 1e-18:
        return 0.0, input_gain, output_gain
    return 20.0 * math.log10(input_normalized_rms / output_normalized_rms), input_gain, output_gain


def criterion_status(
    noise_label: str,
    level: int | None,
    noise_reduction_db: float | None,
    si_sdr_delta_db: float,
    has_noise: bool,
) -> tuple[str, str]:
    label = noise_label.lower()
    if not has_noise:
        return "REPORT_ONLY", "clean control: noise reduction is undefined"
    if "keyboard" in label:
        return "REPORT_ONLY", "keyboard fixture is report-only"
    if level != GATED_LEVEL:
        return "REPORT_ONLY", f"default gate applies only to level {GATED_LEVEL}"
    if not ("fan" in label or "hum" in label):
        return "REPORT_ONLY", "fixture noise is outside the default fan/hum gate"
    if noise_reduction_db is None or math.isnan(si_sdr_delta_db):
        return "INCONCLUSIVE", "required waveform metric is unavailable"
    if noise_reduction_db >= MIN_NOISE_REDUCTION_DB and si_sdr_delta_db >= MIN_SI_SDR_DELTA_DB:
        return "PASS", "default level-5 fan/hum criteria met"
    return "FAIL", "default level-5 fan/hum criteria not met"


def noise_metric_available(noise_label: str, noise_ranges: list[tuple[float, float]]) -> bool:
    clean_labels = {"", "none", "clean", "control", "silent", "silence", "no_noise"}
    return bool(noise_ranges) and noise_label.strip().lower() not in clean_labels


def public_metric(value: float | None) -> tuple[float | None, bool, str | None]:
    if value is None or not math.isfinite(value):
        unbounded = bool(value is not None and math.isinf(value))
        sign = "positive" if value is not None and value > 0 else "negative" if unbounded else None
        return None, unbounded, sign
    return float(value), False, None


def score_arrays(
    mixed: Any,
    clean: Any,
    output: Any,
    speech_ranges: list[tuple[float, float]],
    noise_ranges: list[tuple[float, float]],
    noise_label: str,
    level: int | None,
    sample_rate: int = SAMPLE_RATE,
    noise_reference: Any | None = None,
) -> tuple[dict[str, Any], Any, Any, Any]:
    np, _, _ = load_numeric()
    aligned_mixed, aligned_output, delay_samples, reference_start = align_to_reference(mixed, output, sample_rate)
    aligned_clean = clean[reference_start : reference_start + aligned_mixed.size]
    if noise_reference is not None:
        if noise_reference.size < reference_start + aligned_mixed.size:
            raise EvaluationError("noise_wav is shorter than the aligned fixture interval")
        aligned_noise = noise_reference[reference_start : reference_start + aligned_mixed.size]
    else:
        aligned_noise = aligned_mixed
    speech_mask = mask_for_ranges(mixed.size, speech_ranges, sample_rate)[
        reference_start : reference_start + aligned_mixed.size
    ]
    noise_mask = mask_for_ranges(mixed.size, noise_ranges, sample_rate)[
        reference_start : reference_start + aligned_mixed.size
    ]
    if not speech_mask.any():
        raise EvaluationError("speech mask has no samples after alignment")
    input_speech = aligned_mixed[speech_mask]
    output_speech = aligned_output[speech_mask]
    clean_speech = aligned_clean[speech_mask]
    input_si_sdr = si_sdr(input_speech, clean_speech)
    output_si_sdr = si_sdr(output_speech, clean_speech)
    si_sdr_delta = output_si_sdr - input_si_sdr
    has_noise = noise_metric_available(noise_label, noise_ranges)
    if has_noise and noise_mask.any():
        noise_reduction, input_gain, output_gain = normalized_noise_reduction(
            aligned_noise[noise_mask], aligned_output[noise_mask], input_speech, output_speech, clean_speech
        )
    else:
        noise_reduction, input_gain, output_gain = None, projection_gain(input_speech, clean_speech), projection_gain(
            output_speech, clean_speech
        )
    status, reason = criterion_status(noise_label, level, noise_reduction, si_sdr_delta, has_noise and bool(noise_mask.any()))
    input_clip_count, input_clip_fraction = clipping(mixed)
    output_clip_count, output_clip_fraction = clipping(output)
    row: dict[str, Any] = {
        "delay_samples": delay_samples,
        "delay_ms": delay_samples * 1000.0 / sample_rate,
        "input_length_samples": int(mixed.size),
        "output_length_samples": int(output.size),
        "length_delta_samples": int(output.size - mixed.size),
        "length_delta_ms": (output.size - mixed.size) * 1000.0 / sample_rate,
        "input_clipped_samples": input_clip_count,
        "input_clipping_fraction": input_clip_fraction,
        "output_clipped_samples": output_clip_count,
        "output_clipping_fraction": output_clip_fraction,
        "input_speech_projection_gain": input_gain,
        "output_speech_projection_gain": output_gain,
        "noise_reduction_db": noise_reduction,
        "si_sdr_delta_db": si_sdr_delta,
        "input_si_sdr_db": input_si_sdr,
        "output_si_sdr_db": output_si_sdr,
        "criterion_status": status,
        "criterion_reason": reason,
        "noise_metric_defined": has_noise and bool(noise_mask.any()),
        "speech_samples_scored": int(np.count_nonzero(speech_mask)),
        "noise_samples_scored": int(np.count_nonzero(noise_mask)) if has_noise else 0,
        "noise_samples_in_mask": int(np.count_nonzero(noise_mask)),
    }
    for key in (
        "input_speech_projection_gain",
        "output_speech_projection_gain",
        "noise_reduction_db",
        "si_sdr_delta_db",
        "input_si_sdr_db",
        "output_si_sdr_db",
    ):
        row[key], row[f"{key}_unbounded"], row[f"{key}_unbounded_sign"] = public_metric(row[key])
    return row, aligned_mixed, aligned_output, speech_mask


def safe_name(value: str) -> str:
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", value).strip("._") or "audio"


def write_wav(path: Path, samples: Any, sample_rate: int = SAMPLE_RATE) -> None:
    np, _, _ = load_numeric()
    pcm = np.clip(np.rint(samples * 32767.0), -32768, 32767).astype("<i2")
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(sample_rate)
        handle.writeframes(pcm.tobytes())


def listening_version(samples: Any, speech_mask: Any) -> Any:
    np, _, _ = load_numeric()
    speech_rms = rms(samples[speech_mask])
    if speech_rms <= 1e-12:
        raise EvaluationError("cannot create listening comparison with silent speech")
    scaled = samples * (LISTENING_SPEECH_RMS / speech_rms)
    peak = float(np.max(np.abs(scaled))) if scaled.size else 0.0
    if peak > LISTENING_HEADROOM:
        scaled = scaled * (LISTENING_HEADROOM / peak)
    return np.clip(scaled, -1.0, 1.0)


def discover_outputs(run_dir: Path) -> list[tuple[str, str, Path]]:
    outputs: list[tuple[str, str, Path]] = []
    pattern = re.compile(r"^(files|photos)-(.+)\.(m4a|wav|caf|aiff?)$", re.IGNORECASE)
    for path in sorted(run_dir.iterdir()):
        if not path.is_file():
            continue
        match = pattern.match(path.name)
        if match:
            outputs.append((match.group(1).lower(), match.group(2), path))
    if not outputs:
        raise EvaluationError(f"no files-* or photos-* audio outputs in {run_dir}")
    return outputs


def route_level(route: str) -> int | None:
    combination = re.fullmatch(r"combined-w(\d+)-c(\d+)", route)
    if combination:
        return 5 if combination.groups() == ("5", "5") else None
    match = re.search(r"(?:^|[-_])(\d+)$", route)
    return int(match.group(1)) if match else None


def json_artifacts(run_dir: Path) -> dict[str, list[dict[str, Any]]]:
    artifacts: dict[str, list[dict[str, Any]]] = {"metadata": [], "memory": [], "other": []}
    for path in sorted(run_dir.rglob("*.json")):
        if path.name == "input.json":
            continue
        payload = load_json(path)
        lower = path.name.lower()
        category = "metadata" if "metadata" in lower else "memory" if "memory" in lower else "other"
        artifacts[category].append({"path": path.relative_to(run_dir).as_posix(), "payload": payload})
    return artifacts


def normalize_routes(value: Any) -> list[str]:
    if value is None:
        return []
    if not isinstance(value, list):
        raise EvaluationError("input.routes must be a list")
    routes: list[str] = []
    for index, item in enumerate(value):
        if isinstance(item, str):
            routes.append(item)
        elif isinstance(item, dict):
            route = item.get("route", item.get("id", item.get("name")))
            if not isinstance(route, str) or not route:
                raise EvaluationError(f"input.routes[{index}] needs route/id/name")
            routes.append(route)
        else:
            raise EvaluationError(f"input.routes[{index}] must be a string or object")
    return routes


def evaluate(fixtures_dir: Path, results_dir: Path, output_dir: Path) -> dict[str, Any]:
    manifest = fixture_manifest(fixtures_dir)
    fixture_cache: dict[str, tuple[Any, Any, Any | None]] = {}
    run_records: list[dict[str, Any]] = []
    rows: list[dict[str, Any]] = []
    run_dirs = sorted(path for path in results_dir.iterdir() if path.is_dir() and path.name.startswith("results-"))
    if not run_dirs:
        raise EvaluationError(f"no results-* directories in {results_dir}")
    for run_dir in run_dirs:
        input_path = run_dir / "input.json"
        input_payload = load_json(input_path)
        if not isinstance(input_payload, dict) or not isinstance(input_payload.get("video"), str):
            raise EvaluationError(f"{input_path} must contain a relative video")
        fixture = find_fixture(manifest, input_payload["video"])
        fixture_id = fixture["id"]
        if fixture_id not in fixture_cache:
            clean_path = fixture_path(fixtures_dir, fixture, "clean_wav")
            mixed_path = fixture_path(fixtures_dir, fixture, "mixed_wav")
            noise_path = fixture_path(fixtures_dir, fixture, "noise_wav")
            assert clean_path is not None and mixed_path is not None
            fixture_cache[fixture_id] = (
                decode_audio(mixed_path),
                decode_audio(clean_path),
                decode_audio(noise_path) if noise_path is not None else None,
            )
        mixed, clean, noise_reference = fixture_cache[fixture_id]
        speech_ranges = parse_ranges(fixture.get("speech_ranges"), f"fixture {fixture_id}.speech_ranges", required=True)
        noise_ranges = parse_ranges(fixture.get("noise_ranges"), f"fixture {fixture_id}.noise_ranges", required=False)
        noise_label = str(fixture.get("noise", fixture.get("noise_type", "")))
        requested_routes = normalize_routes(input_payload.get("routes"))
        run_rows: list[dict[str, Any]] = []
        for output_kind, route, audio_path in discover_outputs(run_dir):
            level = route_level(route)
            output_audio = decode_audio(audio_path)
            row, aligned_mixed, aligned_output, speech_mask = score_arrays(
                mixed,
                clean,
                output_audio,
                speech_ranges,
                noise_ranges,
                noise_label,
                level,
                noise_reference=noise_reference,
            )
            row.update(
                {
                    "fixture_id": fixture_id,
                    "language": fixture["language"],
                    "noise": noise_label,
                    "snr_db": fixture.get("snr_db"),
                    "video": fixture["video"],
                    "output_kind": output_kind,
                    "route": route,
                    "output_file": audio_path.name,
                }
            )
            if level == GATED_LEVEL:
                stem = f"{safe_name(fixture_id)}__{safe_name(output_kind + '-' + route)}"
                original_path = output_dir / "level5-listening" / f"{stem}__original.wav"
                filtered_path = output_dir / "level5-listening" / f"{stem}__filtered.wav"
                write_wav(original_path, listening_version(aligned_mixed, speech_mask))
                write_wav(filtered_path, listening_version(aligned_output, speech_mask))
                row["listening_original_wav"] = str(original_path.relative_to(output_dir).as_posix())
                row["listening_filtered_wav"] = str(filtered_path.relative_to(output_dir).as_posix())
                row["listening_status"] = "generated_not_listened"
            else:
                row["listening_original_wav"] = None
                row["listening_filtered_wav"] = None
                row["listening_status"] = "not_level_5"
            rows.append(row)
            run_rows.append(row)
        artifacts = json_artifacts(run_dir)
        run_records.append(
            {
                "results_dir": run_dir.name,
                "input_json": input_payload,
                "requested_routes": requested_routes,
                "fixture_id": fixture_id,
                "metadata_json": artifacts["metadata"],
                "memory_json": artifacts["memory"],
                "other_json": artifacts["other"],
                "output_count": len(run_rows),
            }
        )
    status_counts = {status: sum(1 for row in rows if row["criterion_status"] == status) for status in ("PASS", "FAIL", "REPORT_ONLY", "INCONCLUSIVE")}
    report = {
        "schema": "taption_noise_speech_validation_v1",
        "request_id": REQUEST_ID,
        "sample_rate": SAMPLE_RATE,
        "alignment_window_ms": MAX_ALIGNMENT_MS,
        "criteria": {
            "gated_level": GATED_LEVEL,
            "noise_types": ["fan", "hum"],
            "min_noise_reduction_db": MIN_NOISE_REDUCTION_DB,
            "min_si_sdr_delta_db": MIN_SI_SDR_DELTA_DB,
            "keyboard": "report_only",
            "clean_control_noise": "undefined",
        },
        "manifest": {key: value for key, value in manifest.items() if key != "_path"},
        "manifest_path": manifest["_path"],
        "summary": {"output_count": len(rows), "criterion_status_counts": status_counts},
        "runs": run_records,
        "results": rows,
    }
    output_dir.mkdir(parents=True, exist_ok=True)
    (output_dir / "noise-speech-validation.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False) + "\n", encoding="utf-8"
    )
    write_csv(output_dir / "noise-speech-validation.csv", rows)
    write_markdown(output_dir / "noise-speech-validation.md", report)
    return report


def write_csv(path: Path, rows: list[dict[str, Any]]) -> None:
    keys = sorted({key for row in rows for key in row})
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=keys, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def display_metric(row: dict[str, Any], key: str) -> str:
    if row.get(key) is None:
        if row.get(f"{key}_unbounded"):
            return "-∞" if row.get(f"{key}_unbounded_sign") == "negative" else "∞"
        return "—"
    return f"{row[key]:.3f}" if isinstance(row[key], float) else str(row[key])


def write_markdown(path: Path, report: dict[str, Any]) -> None:
    rows = report["results"]
    lines = [
        f"# Noise and speech validation ({report['request_id']})",
        "",
        "Waveform score of decoded mono 48 kHz app outputs. Listening files are generated for level 5; they are not listening verdicts.",
        "",
        f"- Outputs: {report['summary']['output_count']}",
        f"- Criteria: level 5 fan/hum noise reduction >= {MIN_NOISE_REDUCTION_DB:.1f} dB and SI-SDR delta >= {MIN_SI_SDR_DELTA_DB:.1f} dB",
        "- Keyboard fixtures: report only",
        "- Clean controls: noise reduction undefined",
        "",
        "| Fixture | Output | Delay ms | Input SI-SDR | Output SI-SDR | Delta | Noise reduction | Clip fraction | Length delta ms | Status |",
        "|---|---|---:|---:|---:|---:|---:|---:|---:|---|",
    ]
    for row in rows:
        lines.append(
            "| {fixture_id} | {output_kind}-{route} | {delay} | {input_sisdr} | {output_sisdr} | {delta} | {noise} | {clip:.6f} | {length:.3f} | {status} |".format(
                fixture_id=row["fixture_id"],
                output_kind=row["output_kind"],
                route=row["route"],
                delay=display_metric(row, "delay_ms"),
                input_sisdr=display_metric(row, "input_si_sdr_db"),
                output_sisdr=display_metric(row, "output_si_sdr_db"),
                delta=display_metric(row, "si_sdr_delta_db"),
                noise=display_metric(row, "noise_reduction_db"),
                clip=row["output_clipping_fraction"],
                length=row["length_delta_ms"],
                status=row["criterion_status"],
            )
        )
    lines.extend(["", "## Level 5 listening files", ""])
    for row in rows:
        if row["listening_status"] == "generated_not_listened":
            lines.append(f"- `{row['fixture_id']} {row['output_kind']}-{row['route']}`: `{row['listening_original_wav']}` / `{row['listening_filtered_wav']}`")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def self_test() -> None:
    assert route_level("combined-w5-c5") == 5
    assert route_level("combined-w10-c5") is None
    assert route_level("combined-w5-c10") is None
    assert route_level("clearvoice-5") == 5
    """Exercise independent expected properties with synthetic clean/noise arrays."""

    np, _, _ = load_numeric()
    sample_rate = 1_000
    time = np.arange(4 * sample_rate, dtype=np.float64) / sample_rate
    speech_mask = np.zeros(time.size, dtype=bool)
    speech_mask[500:1500] = True
    speech_mask[2500:3500] = True
    noise_mask = ~speech_mask
    clean = np.zeros(time.size)
    clean[speech_mask] = np.sin(2 * np.pi * 7 * time[speech_mask]) + 0.3 * np.sin(2 * np.pi * 13 * time[speech_mask])
    noise = 0.08 * np.sin(2 * np.pi * 71 * time)
    noise[noise_mask] = 0.45 * np.sin(2 * np.pi * 71 * time[noise_mask])
    mixed = clean + noise
    ranges = [(0.5, 1.5), (2.5, 3.5)]
    noise_ranges = [(0.0, 0.5), (1.5, 2.5), (3.5, 4.0)]

    identity, _, _, _ = score_arrays(mixed, clean, mixed, ranges, noise_ranges, "fan", 5, sample_rate, noise)
    uniform_attenuation, _, _, _ = score_arrays(
        mixed, clean, mixed * 0.2, ranges, noise_ranges, "fan", 5, sample_rate, noise
    )
    residual = 0.001 * np.sin(2 * np.pi * 23 * time)
    noise_removed, _, _, _ = score_arrays(
        mixed, clean, clean + residual, ranges, noise_ranges, "fan", 5, sample_rate, noise
    )
    damaged_audio = clean + residual
    damaged_audio[1250:1500] *= 0.1
    speech_damage, _, _, _ = score_arrays(
        mixed, clean, damaged_audio, ranges, noise_ranges, "fan", 5, sample_rate, noise
    )
    early_output = np.concatenate((mixed[37:], np.zeros(37)))
    early_result, _, _, _ = score_arrays(
        mixed, clean, early_output, ranges, noise_ranges, "fan", 5, sample_rate, noise
    )
    clean_control, _, _, _ = score_arrays(
        clean, clean, clean + residual, ranges, noise_ranges, "none", 5, sample_rate, np.zeros_like(clean)
    )

    assert abs(identity["noise_reduction_db"]) < 1e-9
    assert abs(identity["si_sdr_delta_db"]) < 1e-9
    assert abs(uniform_attenuation["noise_reduction_db"]) < 1e-9
    assert abs(uniform_attenuation["si_sdr_delta_db"]) < 1e-9
    assert noise_removed["noise_reduction_db"] > MIN_NOISE_REDUCTION_DB
    assert noise_removed["criterion_status"] == "PASS"
    assert speech_damage["si_sdr_delta_db"] < MIN_SI_SDR_DELTA_DB
    assert speech_damage["criterion_status"] == "FAIL"
    assert early_result["delay_samples"] == -37
    assert abs(early_result["noise_reduction_db"]) < 1e-9
    assert clean_control["criterion_status"] == "REPORT_ONLY"
    assert clean_control["noise_metric_defined"] is False
    assert clean_control["output_si_sdr_db"] is not None
    print(f"self-test: PASS ({REQUEST_ID})")


def argument_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fixtures", type=Path, help="fixture directory containing the manifest")
    parser.add_argument("--results", type=Path, help="directory containing results-* subdirectories")
    parser.add_argument("--output", type=Path, help="directory for JSON, CSV, Markdown and listening WAVs")
    parser.add_argument("--self-test", action="store_true", help="run the synthetic scorer self-test")
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = argument_parser()
    args = parser.parse_args(argv)
    try:
        if args.self_test:
            self_test()
            return 0
        if args.fixtures is None or args.results is None or args.output is None:
            parser.error("--fixtures, --results and --output are required unless --self-test is used")
        report = evaluate(args.fixtures, args.results, args.output)
        print(
            f"wrote {report['summary']['output_count']} scores to "
            f"{args.output / 'noise-speech-validation.json'}"
        )
        return 0
    except (EvaluationError, AssertionError, OSError, subprocess.SubprocessError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
