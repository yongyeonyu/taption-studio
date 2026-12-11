"""Hard exclusions for edit pairs (PERS1201A01 section 4.3).

A pair that fails one of these rules never reaches a training split. The rules
are deterministic and use only the pair's own text and edit metadata, so the
app package (`SubtitleLearningNoiseFilter`) and this module give the same
verdict for the same row. Keep the two in step: the order of the checks, the
thresholds and the reason strings are part of the contract.

Two rules of 4.3 are not decided here:
- "proper noun only" needs a tagger. The app decides it when it writes the
  pair and records `rejectReason`; a row that arrives with a reason is
  excluded as it is.
- repeated-edit promotion (4.4) belongs to the app's correction accumulator.
"""

from __future__ import annotations

from collections import Counter
from typing import Any, Iterable
import unicodedata

FILTER_SCHEMA = "taption.subtitle_learning_noise_filter.v1"
DATASET_SCHEMA_V2 = "taption.subtitle_learning_dataset.v2"

MAX_EDIT_RATIO = 0.6
MAX_EDIT_COUNT = 20
MAX_SESSION_SECONDS = 30 * 60
MIN_AVERAGE_LOG_PROBABILITY = -1.0
MAX_METRIC_SCALARS = 2_000
MIN_FOREIGN_LETTERS = 4

REASON_REVIEW_REJECTED = "review_rejected"
REASON_WEAK = "weak_ground_truth"
REASON_INVALID = "invalid_edit_metadata"
REASON_DUPLICATE = "duplicate_pair"
REASON_TOO_LONG = "pair_too_long"
REASON_REVERTED = "reverted"
REASON_NO_EDIT = "no_edit"
REASON_REWRITE = "rewrite"
REASON_MIXED_SESSION = "mixed_session"
REASON_LOW_CONFIDENCE = "low_confidence"
REASON_LANGUAGE = "language_mismatch"
REASON_NUMERIC_ONE_OFF = "numeric_symbol_one_off"

# Excluded from adapter training but kept as personal-dictionary candidates.
DICTIONARY_CANDIDATE_REASONS = frozenset({REASON_NUMERIC_ONE_OFF})

_V2_KEYS = frozenset({"pairID", "editCount", "undoCount", "reverted", "reviewState"})
_SCRIPTS = {
    "ko": "hangul", "kor": "hangul",
    "en": "latin", "eng": "latin",
    "ja": "japanese", "jpn": "japanese",
}


def is_v2_row(row: dict[str, Any]) -> bool:
    return row.get("schema") == DATASET_SCHEMA_V2 or any(key in row for key in _V2_KEYS)


def normalized_text(text: str) -> str:
    """NFC, whitespace runs collapsed to one space, ends trimmed."""
    return " ".join(unicodedata.normalize("NFC", text).split())


def edit_distance(left: str, right: str) -> int:
    """Levenshtein distance over Unicode scalars."""
    if left == right:
        return 0
    if len(left) < len(right):
        left, right = right, left
    previous = list(range(len(right) + 1))
    for row_index, left_scalar in enumerate(left, 1):
        current = [row_index]
        for column_index, right_scalar in enumerate(right, 1):
            current.append(
                min(
                    previous[column_index] + 1,
                    current[column_index - 1] + 1,
                    previous[column_index - 1] + (left_scalar != right_scalar),
                )
            )
        previous = current
    return previous[-1]


def edit_metrics(raw_text: str, target_text: str) -> tuple[int, float]:
    """(distance, distance / longer length) over the normalized texts."""
    raw = normalized_text(raw_text)
    target = normalized_text(target_text)
    longest = max(len(raw), len(target))
    if longest == 0:
        return 0, 0.0
    distance = edit_distance(raw, target)
    return distance, distance / longest


def _is_letter(scalar: str) -> bool:
    return unicodedata.category(scalar).startswith("L")


def _script(scalar: str) -> str:
    code = ord(scalar)
    if 0xAC00 <= code <= 0xD7A3 or 0x1100 <= code <= 0x11FF or 0x3130 <= code <= 0x318F:
        return "hangul"
    if 0x3040 <= code <= 0x30FF or 0x3400 <= code <= 0x4DBF or 0x4E00 <= code <= 0x9FFF:
        return "japanese"
    if 0x41 <= code <= 0x5A or 0x61 <= code <= 0x7A or 0xC0 <= code <= 0x24F:
        return "latin"
    return "other"


def language_mismatch(language: str, text: str) -> bool:
    """True when the text has letters, none in the language's script.

    Mixed lines (a Korean sentence with an English brand name) pass. Languages
    without a known script are never judged.
    """
    expected = _SCRIPTS.get(language.strip().lower().split("-")[0])
    if expected is None:
        return False
    letters = [scalar for scalar in normalized_text(text) if _is_letter(scalar)]
    if any(_script(scalar) == expected for scalar in letters):
        return False
    return len(letters) >= MIN_FOREIGN_LETTERS


def numeric_symbol_key(language: str, raw_text: str, target_text: str) -> tuple[str, str, str] | None:
    """The substitution key when only digits or symbols changed, else None."""
    raw = normalized_text(raw_text)
    target = normalized_text(target_text)
    if raw == target:
        return None
    if [s for s in raw if _is_letter(s)] != [s for s in target if _is_letter(s)]:
        return None
    raw_marks = "".join(s for s in raw if not _is_letter(s) and not s.isspace())
    target_marks = "".join(s for s in target if not _is_letter(s) and not s.isspace())
    # Same letters and same marks: only spacing changed, an ordinary correction.
    if raw_marks == target_marks:
        return None
    return (language.strip().lower(), raw_marks, target_marks)


def _count(row: dict[str, Any], key: str) -> int:
    value = row.get(key, 0)
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise ValueError(key)
    return value


def numeric_symbol_key_counts(
    language: str, pairs: Iterable[tuple[str, str]]
) -> Counter[tuple[str, str, str]]:
    counts: Counter[tuple[str, str, str]] = Counter()
    for raw_text, target_text in pairs:
        key = numeric_symbol_key(language, raw_text, target_text)
        if key is not None:
            counts[key] += 1
    return counts


def hard_exclusion(
    row: dict[str, Any],
    *,
    language: str,
    raw_text: str,
    target_text: str,
    seen_pair_ids: set[str],
    numeric_key_counts: Counter[tuple[str, str, str]],
) -> str | None:
    """The reason this pair may not be trained on, or None.

    `seen_pair_ids` is updated with a pair that passes the duplicate check.
    """
    preset = row.get("rejectReason")
    if isinstance(preset, str) and preset.strip():
        return preset.strip()
    review_state = str(row.get("reviewState") or "reviewed").strip().lower()
    if review_state == "rejected":
        return REASON_REVIEW_REJECTED
    if review_state != "reviewed":
        return REASON_WEAK
    try:
        edit_count = _count(row, "editCount")
        undo_count = _count(row, "undoCount")
        session_seconds = row.get("editSessionSeconds")
        if session_seconds is not None and (
            isinstance(session_seconds, bool)
            or not isinstance(session_seconds, (int, float))
            or session_seconds != session_seconds
            or session_seconds < 0
        ):
            raise ValueError("editSessionSeconds")
        log_probability = row.get("avgLogprob")
        if log_probability is not None and (
            isinstance(log_probability, bool)
            or not isinstance(log_probability, (int, float))
            or log_probability != log_probability
        ):
            raise ValueError("avgLogprob")
        if not isinstance(row.get("reverted", False), bool):
            raise ValueError("reverted")
    except ValueError:
        return REASON_INVALID
    pair_id = str(row.get("pairID") or "").strip().lower()
    if pair_id:
        if pair_id in seen_pair_ids:
            return REASON_DUPLICATE
        seen_pair_ids.add(pair_id)
    if max(len(normalized_text(raw_text)), len(normalized_text(target_text))) > MAX_METRIC_SCALARS:
        return REASON_TOO_LONG
    if undo_count > 0 and row.get("reverted", False):
        return REASON_REVERTED
    distance, ratio = edit_metrics(raw_text, target_text)
    if distance == 0:
        return REASON_NO_EDIT
    if ratio > MAX_EDIT_RATIO:
        return REASON_REWRITE
    if edit_count > MAX_EDIT_COUNT or (
        session_seconds is not None and session_seconds > MAX_SESSION_SECONDS
    ):
        return REASON_MIXED_SESSION
    engine = str(row.get("sttEngine") or "").strip().lower()
    if (
        log_probability is not None
        and engine != "deepgram"
        and log_probability < MIN_AVERAGE_LOG_PROBABILITY
    ):
        return REASON_LOW_CONFIDENCE
    if language_mismatch(language, target_text):
        return REASON_LANGUAGE
    key = numeric_symbol_key(language, raw_text, target_text)
    if key is not None and numeric_key_counts.get(key, 0) <= 1:
        return REASON_NUMERIC_ONE_OFF
    return None
