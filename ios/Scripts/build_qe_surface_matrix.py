#!/usr/bin/env python3
"""Build Taption's source-backed full-surface QE inventory.

The inventory is intentionally a source/evidence index, not a test runner. It
joins the shipping bottom-menu and special-button catalogs to the app's
accessibility identifiers, records known conditional routes, and reconciles
identifiers to existing XCUITest source. A missing rendered hierarchy or
physical run remains explicitly unverified in the emitted report.
"""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass, field
import hashlib
import json
from pathlib import Path
import re
from typing import Any, Iterable


REQUEST_ID = "QE8A4M2Q7V"
SCHEMA = "taption.qe_surface_matrix.v1"
RUN_MANIFEST_SCHEMA = "taption.qe_surface_matrix.run_manifest.v1"
SPECIAL_CATALOG_PATH = Path("ios/Taption/UX/Common/SpecialButtonCatalog.swift")
BOTTOM_MENU_CATALOG_PATH = Path(
    "ios/Packages/TaptionBottomMenuKit/Sources/TaptionBottomMenuKit/BottomMenuCatalog.swift"
)
AI_SETTINGS_CATALOG_PATH = Path(
    "ios/Taption/UI/Release/Features/AISettings/AISettingsState.swift"
)
APP_SOURCE_ROOT = Path("ios/Taption")
UI_TEST_ROOT = Path("ios/TaptionUITests")

GROUPS = (
    "app_shell_home_project_lifecycle",
    "media_subtitle_import_recovery",
    "player_canvas_timeline_editing",
    "auto_caption_vad_cut_analysis_speech",
    "style_font_avatar_translation_proofreading",
    "settings_theme_cache_help_accessibility",
    "save_reopen_undo_redo_persistence",
    "exports_files_photos_share_mail",
    "compact_iphone_cancellation_interruption_recovery",
)

ACTION_PREFIXES = {
    "button",
    "toggle",
    "menu",
    "picker",
    "slider",
    "field",
    "handle",
    "tab",
    "row",
    "tile",
    "control",
    "trackpad",
    "gesture",
}

EXPLICIT_EXECUTION_CLASSIFICATIONS = frozenset(
    {"manual", "device", "external", "blocked"}
)
EXECUTION_CLASSIFICATIONS = EXPLICIT_EXECUTION_CLASSIFICATIONS | {
    "named_xcuitest"
}
KNOWN_DEVICE_SCOPES = frozenset({"iPad", "iPhone"})
VALID_EXECUTION_STATUSES = frozenset(
    {"not_run", "running", "passed", "failed", "blocked", "skipped"}
)


@dataclass(frozen=True)
class SourceRef:
    path: str
    line: int
    expression: str | None = None


@dataclass
class InventoryRow:
    identifier: str
    source_refs: list[SourceRef] = field(default_factory=list)
    surfaces: set[str] = field(default_factory=set)
    actions: list[str] = field(default_factory=list)
    device_scopes: set[str] = field(default_factory=set)
    conditions: list[str] = field(default_factory=list)


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except (FileNotFoundError, OSError):
        return ""


def _enum_body(text: str, enum_name: str) -> tuple[str, int]:
    match = re.search(rf"\benum\s+{re.escape(enum_name)}\b[^{{]*{{", text)
    if match is None:
        raise ValueError(f"missing enum {enum_name}")
    start = match.end()
    depth = 1
    index = start
    while index < len(text) and depth:
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
        index += 1
    if depth:
        raise ValueError(f"unterminated enum {enum_name}")
    return text[start : index - 1], start


def enum_cases(text: str, enum_name: str) -> list[str]:
    body, _ = _enum_body(text, enum_name)
    # Catalog enums have one case per line. Associated-value cases are not
    # admitted by the shipping action catalogs, so a trailing assignment is
    # harmless while comments and nested policy enums stay out of the body.
    return re.findall(r"^\s{4}case\s+([A-Za-z][A-Za-z0-9_]*)\b", body, re.MULTILINE)


def array_cases(text: str, property_name: str) -> list[str]:
    match = re.search(
        rf"static\s+let\s+{re.escape(property_name)}\b[^=]*=\s*\[(.*?)\n\s*\]",
        text,
        re.DOTALL,
    )
    if match is None:
        raise ValueError(f"missing catalog array {property_name}")
    return re.findall(r"\.([A-Za-z][A-Za-z0-9_]*)", match.group(1))


def line_number(text: str, offset: int) -> int:
    return text.count("\n", 0, offset) + 1


def swift_catalogs(repo_root: Path) -> dict[str, Any]:
    special_path = repo_root / SPECIAL_CATALOG_PATH
    bottom_path = repo_root / BOTTOM_MENU_CATALOG_PATH
    special_text = read_text(special_path)
    bottom_text = read_text(bottom_path)
    ai_settings_text = read_text(repo_root / AI_SETTINGS_CATALOG_PATH)
    special_cases = enum_cases(special_text, "SpecialButtonCatalog")
    bottom_cases = enum_cases(bottom_text, "BottomMenuItemID")
    phone_cases = enum_cases(bottom_text, "PhoneTabBarActionID")
    return {
        "special_button_cases": special_cases,
        "bottom_menu_item_cases": bottom_cases,
        "phone_tab_bar_action_cases": phone_cases,
        "pad_left_item_cases": array_cases(bottom_text, "leftItemIDs"),
        "pad_right_item_cases": array_cases(bottom_text, "rightItemIDs"),
        "phone_tab_item_cases": array_cases(bottom_text, "tabActionIDs"),
        "phone_more_item_cases": array_cases(bottom_text, "moreMenuActionIDs"),
        "ai_settings_tab_cases": enum_cases(ai_settings_text, "AISettingsTab"),
        "sources": {
            "special_button_catalog": str(SPECIAL_CATALOG_PATH),
            "bottom_menu_catalog": str(BOTTOM_MENU_CATALOG_PATH),
            "ai_settings_catalog": str(AI_SETTINGS_CATALOG_PATH),
        },
    }


def lower_camel_to_snake(value: str) -> str:
    return re.sub(r"(?<!^)([A-Z])", r"_\1", value).lower()


def catalog_case_ref(repo_root: Path, path: Path, case: str) -> SourceRef:
    text = read_text(repo_root / path)
    match = re.search(
        rf"^\s{{4}}case\s+{re.escape(case)}\b",
        text,
        re.MULTILINE,
    )
    return SourceRef(str(path), line_number(text, match.start()) if match else 1)


def special_button_identifier(case: str) -> str:
    return f"button.special.{lower_camel_to_snake(case)}"


def ipad_menu_identifier(case: str) -> str:
    return {
        "openProject": "button.project_menu",
        "stt": "button.stt_recognition",
        "youTubeChapters": "button.youtube_chapters",
    }.get(case, f"button.{case}")


def phone_action_identifier(case: str) -> str:
    raw = {
        "openFiles": "open_files",
        "openVideo": "open_video",
        "projectExport": "project_export",
        "projectImport": "project_import",
        "projectOpen": "project_open",
        "subtitleExport": "subtitle_export",
        "fcpxmlIPad": "fcpxml_ipad",
        "fcpxmlMacBook": "fcpxml_macbook",
        "fcpxmlExcludeVideo": "fcpxml_exclude_video",
        "youTubeChapters": "youtube_chapters",
    }.get(case, case)
    if case == "openFiles":
        return "File"
    if case == "youTubeChapters":
        return "button.youtube_chapters"
    if case == "exit":
        return "button.exit"
    tab_cases = {"openFiles", "voice", "youTubeChapters", "style", "stt"}
    prefix = "button.phone.tab." if case in tab_cases else "button.phone_more_menu."
    return f"{prefix}{raw}"


def ai_settings_tab_identifier(case: str) -> str:
    raw = {"apiKeys": "api_keys", "agentConnection": "providers", "apiConnection": "api_connection"}
    return f"button.settings.ai.tab.{raw.get(case, case)}"


def parse_accessibility_identifiers(repo_root: Path) -> tuple[dict[str, list[SourceRef]], list[SourceRef]]:
    identifiers: dict[str, list[SourceRef]] = defaultdict(list)
    dynamic: list[SourceRef] = []
    for path in sorted((repo_root / APP_SOURCE_ROOT).rglob("*.swift")):
        if "/test/" in str(path):
            continue
        text = read_text(path)
        relative = path.relative_to(repo_root).as_posix()
        for match in re.finditer(
            r"\.accessibilityIdentifier(?:\(|[ \t]*=)\s*\"((?:\\.|[^\"\\])*)\"",
            text,
        ):
            identifiers[match.group(1)].append(
                SourceRef(relative, line_number(text, match.start()))
            )
        for match in re.finditer(r"\.accessibilityIdentifier\(([^\n]*)", text):
            expression = match.group(1).strip()
            if not expression.startswith("\""):
                dynamic.append(
                    SourceRef(
                        relative,
                        line_number(text, match.start()),
                        expression=expression.rstrip(")").strip(),
                    )
                )
    return dict(identifiers), dynamic


def strip_swift_comments(text: str) -> str:
    """Remove comments before counting test references, retaining literals."""
    def blank(match: re.Match[str]) -> str:
        return "".join("\n" if char == "\n" else " " for char in match.group(0))

    text = re.sub(r"/\*.*?\*/", blank, text, flags=re.DOTALL)
    return re.sub(r"//[^\n]*", blank, text)


def test_references(repo_root: Path, known_identifiers: Iterable[str]) -> dict[str, list[dict[str, str]]]:
    references: dict[str, list[dict[str, str]]] = defaultdict(list)
    known = tuple(sorted(set(known_identifiers), key=len, reverse=True))
    for path in sorted((repo_root / UI_TEST_ROOT).rglob("*.swift")):
        text = read_text(path)
        executable_text = strip_swift_comments(text)
        relative = path.relative_to(repo_root).as_posix()
        methods = list(re.finditer(r"\bfunc\s+(test[A-Za-z0-9_]*)\s*\(", text))
        for index, method in enumerate(methods):
            end = methods[index + 1].start() if index + 1 < len(methods) else len(text)
            body = executable_text[method.start() : end]
            for identifier in known:
                # A source accessibility identifier may contain a runtime
                # value (for example `button.nle_clip.\(block.id)`).  UI
                # tests correctly query the stable prefix and then select a
                # concrete element from the returned collection.  Treat that
                # prefix as a named mapping only for templated identifiers;
                # broad prefix matching on literal IDs would overstate QE
                # coverage for tests that merely open a parent surface.
                match_value = identifier
                if "\\(" in identifier:
                    match_value = identifier.split("\\(", 1)[0]
                if not match_value or match_value not in body:
                    continue
                references[identifier].append(
                    {"file": relative, "test": method.group(1)}
                )
        # Identifiers used by shared helper methods are still useful evidence,
        # but are kept separate from named test-case references.
        for identifier in known:
            if identifier in executable_text and not any(
                item["file"] == relative for item in references.get(identifier, [])
            ):
                references[identifier].append({"file": relative, "test": "<helper/source>"})
    return dict(references)


def selector_key(selector: dict[str, str]) -> tuple[str, str]:
    return (selector.get("file", ""), selector.get("test", ""))


def selector_catalog(references: dict[str, list[dict[str, str]]]) -> list[dict[str, str]]:
    selectors = {
        selector_key(selector)
        for rows in references.values()
        for selector in rows
        if selector.get("test") != "<helper/source>"
    }
    return [
        {"file": path, "test": test}
        for path, test in sorted(selectors)
    ]


def resolved_device_scope(scopes: Iterable[str]) -> list[str]:
    resolved: set[str] = set()
    for scope in scopes:
        if scope == "iPad+iPhone":
            resolved.update(KNOWN_DEVICE_SCOPES)
        elif scope in KNOWN_DEVICE_SCOPES:
            resolved.add(scope)
    return sorted(resolved)


def owner_scope_for(
    identifier: str,
    surfaces: set[str],
    source_refs: list[SourceRef],
) -> tuple[str, list[str]]:
    evidence = sorted({ref.path for ref in source_refs})
    if "special_button" in surfaces:
        return "catalog:special_button", evidence
    if surfaces & {"pad_bottom_menu", "phone_tab_bar", "phone_more_menu"}:
        return "catalog:bottom_menu", evidence
    if "ai_settings_tab" in surfaces:
        return "catalog:ai_settings", evidence
    if identifier.startswith("<dynamic"):
        return "dynamic_accessibility_route", evidence
    if len(evidence) == 1:
        return f"source:{evidence[0]}", evidence
    # Multiple call sites for one identifier are one logical source owner when
    # no catalog owner exists. Keep the call sites as evidence and make the
    # resolution deterministic instead of silently dropping one.
    family = identifier.split(".", 1)[0] or "unknown"
    return f"source-family:{family}", evidence


def execution_classification(
    identifier: str,
    actions: list[str],
    resolved_scope: list[str],
    named_selectors: list[dict[str, str]],
) -> str:
    if named_selectors:
        return "named_xcuitest"
    if identifier.startswith("<dynamic"):
        return "blocked"
    value = f"{identifier} {' '.join(actions)}".lower()
    if any(
        token in value
        for token in (
            "export",
            "share",
            "mail",
            "photo",
            "file",
            "icloud",
            "download",
            "upload",
        )
    ):
        return "external"
    if resolved_scope == ["iPhone"]:
        return "device"
    return "manual"


def first_unverified_gate(
    *,
    hierarchy_status: str,
    execution_status: str,
    classification: str,
) -> str:
    if hierarchy_status != "present":
        return "rendered_ipad_hierarchy"
    if execution_status in {"failed", "blocked"}:
        return "runtime_failure_triage"
    if execution_status != "passed":
        return {
            "named_xcuitest": "named_xcuitest_execution",
            "device": "physical_device_execution",
            "external": "external_effect_readback",
            "blocked": "blocked_precondition",
            "manual": "manual_owner_observation",
        }.get(classification, "execution_classification")
    return "none"


def _validation_error(
    code: str,
    *,
    case_id: str | None = None,
    field: str | None = None,
    detail: str | None = None,
) -> dict[str, str]:
    error = {"code": code}
    if case_id is not None:
        error["case_id"] = case_id
    if field is not None:
        error["field"] = field
    if detail is not None:
        error["detail"] = detail
    return error


def validate_qe_manifest(
    payload: dict[str, Any],
    available_selectors: Iterable[tuple[str, str]] | None = None,
) -> dict[str, Any]:
    """Validate structural QE coverage metadata without running the app.

    This validator deliberately does not turn a named source reference into a
    runtime PASS. It only verifies that every actionable row is either tied to
    a real named selector or explicitly classified for a manual/device/
    external/blocked gate, with an unambiguous owner and device scope.
    """
    errors: list[dict[str, str]] = []
    if payload.get("schema") != SCHEMA:
        errors.append(
            _validation_error(
                "unsupported_inventory_schema",
                detail=f"expected {SCHEMA}",
            )
        )
    rows = payload.get("inventory")
    if not isinstance(rows, list):
        errors.append(_validation_error("inventory_is_not_a_list", field="inventory"))
        rows = []

    case_ids = [
        row.get("case_id")
        for row in rows
        if isinstance(row, dict) and isinstance(row.get("case_id"), str)
    ]
    duplicate_case_ids = sorted(
        case_id
        for case_id, count in Counter(case_ids).items()
        if case_id and count > 1
    )
    for case_id in duplicate_case_ids:
        errors.append(
            _validation_error(
                "duplicate_case_id",
                case_id=str(case_id),
                field="case_id",
            )
        )

    catalog_value = payload.get("named_xcuitest_selector_catalog")
    catalog: set[tuple[str, str]] = set()
    if not isinstance(catalog_value, list):
        errors.append(
            _validation_error(
                "missing_selector_catalog",
                field="named_xcuitest_selector_catalog",
            )
        )
    else:
        for selector in catalog_value:
            if not isinstance(selector, dict):
                errors.append(
                    _validation_error(
                        "invalid_test_selector",
                        field="named_xcuitest_selector_catalog",
                    )
                )
                continue
            path, test = selector_key(selector)
            if (
                not isinstance(path, str)
                or not isinstance(test, str)
                or not path
                or not test
                or not test.startswith("test")
            ):
                errors.append(
                    _validation_error(
                        "invalid_test_selector",
                        field="named_xcuitest_selector_catalog",
                    )
                )
                continue
            key = (path, test)
            if key in catalog:
                errors.append(
                    _validation_error(
                        "duplicate_test_selector",
                        field="named_xcuitest_selector_catalog",
                        detail=f"{path}::{test}",
                    )
                )
            catalog.add(key)

    if available_selectors is not None:
        catalog = set(available_selectors)

    for row in rows:
        if not isinstance(row, dict):
            errors.append(_validation_error("inventory_row_is_not_an_object"))
            continue
        case_id = row.get("case_id")
        case_id_text = str(case_id) if case_id is not None else None
        if not isinstance(case_id, str) or not case_id.strip():
            errors.append(
                _validation_error("missing_case_id", case_id=case_id_text, field="case_id")
            )

        owner = row.get("owner_scope")
        owner_evidence = row.get("owner_scope_evidence")
        if (
            not isinstance(owner, str)
            or not owner.strip()
            or row.get("owner_scope_status") != "resolved"
            or row.get("owner_scope_ambiguous") is not False
            or isinstance(owner, (list, dict))
            or not isinstance(owner_evidence, list)
            or not owner_evidence
            or any(not isinstance(path, str) or not path.strip() for path in owner_evidence)
        ):
            errors.append(
                _validation_error(
                    "ambiguous_owner_scope",
                    case_id=case_id_text,
                    field="owner_scope",
                )
            )

        legacy_scope = row.get("device_scope")
        resolved_scope = row.get("resolved_device_scope")
        scope_values: list[str] = []
        if isinstance(legacy_scope, list):
            for value in legacy_scope:
                if isinstance(value, str) and value in KNOWN_DEVICE_SCOPES | {"iPad+iPhone"}:
                    scope_values.extend(
                        KNOWN_DEVICE_SCOPES if value == "iPad+iPhone" else {value}
                    )
                else:
                    errors.append(
                        _validation_error(
                            "ambiguous_device_scope",
                            case_id=case_id_text,
                            field="device_scope",
                        )
                    )
        else:
            errors.append(
                _validation_error(
                    "ambiguous_device_scope",
                    case_id=case_id_text,
                    field="device_scope",
                )
            )
        expected_scope = sorted(set(scope_values))
        resolved_scope_is_valid = (
            isinstance(resolved_scope, list)
            and all(isinstance(value, str) for value in resolved_scope)
        )
        if (
            row.get("device_scope_status") != "resolved"
            or row.get("device_scope_ambiguous") is not False
            or not resolved_scope_is_valid
            or sorted(resolved_scope) != expected_scope
            or not expected_scope
            or len(resolved_scope) != len(set(resolved_scope))
            or any(value not in KNOWN_DEVICE_SCOPES for value in resolved_scope)
        ):
            errors.append(
                _validation_error(
                    "ambiguous_device_scope",
                    case_id=case_id_text,
                    field="resolved_device_scope",
                )
            )

        classification = row.get("execution_classification")
        if classification not in EXECUTION_CLASSIFICATIONS:
            errors.append(
                _validation_error(
                    "missing_execution_classification",
                    case_id=case_id_text,
                    field="execution_classification",
                )
            )
        if not isinstance(row.get("first_unverified_gate"), str) or not row[
            "first_unverified_gate"
        ].strip():
            errors.append(
                _validation_error(
                    "missing_first_unverified_gate",
                    case_id=case_id_text,
                    field="first_unverified_gate",
                )
            )
        if row.get("execution_status") not in VALID_EXECUTION_STATUSES:
            errors.append(
                _validation_error(
                    "invalid_execution_status",
                    case_id=case_id_text,
                    field="execution_status",
                )
            )

        selectors_value = row.get("named_xcuitest_selectors")
        selectors = selectors_value if isinstance(selectors_value, list) else []
        valid_selectors: list[tuple[str, str]] = []
        for selector in selectors:
            if not isinstance(selector, dict):
                errors.append(
                    _validation_error(
                        "missing_test_selector",
                        case_id=case_id_text,
                        field="named_xcuitest_selectors",
                    )
                )
                continue
            path, test = selector_key(selector)
            key = (path, test)
            if (
                not isinstance(path, str)
                or not isinstance(test, str)
                or not path
                or not test
                or not test.startswith("test")
                or key not in catalog
            ):
                errors.append(
                    _validation_error(
                        "missing_test_selector",
                        case_id=case_id_text,
                        field="named_xcuitest_selectors",
                        detail=f"{path}::{test}",
                    )
                )
                continue
            valid_selectors.append(key)
        if len(valid_selectors) != len(set(valid_selectors)):
            errors.append(
                _validation_error(
                    "duplicate_test_selector",
                    case_id=case_id_text,
                    field="named_xcuitest_selectors",
                )
            )

        legacy_cases = row.get("named_xcuitest_cases")
        legacy_keys: set[tuple[str, str]] = set()
        if isinstance(legacy_cases, list):
            legacy_keys = {
                selector_key(selector)
                for selector in legacy_cases
                if isinstance(selector, dict)
                and selector.get("test") != "<helper/source>"
            }
        if legacy_keys != set(valid_selectors):
            errors.append(
                _validation_error(
                    "test_selector_reconciliation_mismatch",
                    case_id=case_id_text,
                    field="named_xcuitest_cases",
                )
            )
        if legacy_keys and not valid_selectors:
            errors.append(
                _validation_error(
                    "missing_test_selector",
                    case_id=case_id_text,
                    field="named_xcuitest_selectors",
                )
            )
        if row.get("source_test_status") == "covered_by_named_test" and not valid_selectors:
            errors.append(
                _validation_error(
                    "missing_test_selector",
                    case_id=case_id_text,
                    field="source_test_status",
                )
            )

        actionable = row.get("actionable") is True
        has_named_selector = bool(valid_selectors)
        has_explicit_classification = classification in EXPLICIT_EXECUTION_CLASSIFICATIONS
        if actionable and not (has_named_selector or has_explicit_classification):
            errors.append(
                _validation_error(
                    "actionable_row_without_execution_classification",
                    case_id=case_id_text,
                    field="execution_classification",
                )
            )

    errors.sort(
        key=lambda error: (
            error.get("case_id", ""),
            error.get("code", ""),
            error.get("field", ""),
            error.get("detail", ""),
        )
    )
    actionable_rows = [
        row for row in rows if isinstance(row, dict) and row.get("actionable") is True
    ]
    return {
        "schema": "taption.qe_surface_matrix.validation.v1",
        "status": "PASS" if not errors else "FAIL",
        "checked_rows": len(rows),
        "checked_actionable_rows": len(actionable_rows),
        "error_count": len(errors),
        "errors": errors,
    }


def known_condition(identifier: str, surface: str) -> list[str]:
    if identifier.startswith("<dynamic"):
        return ["dynamic identifier value must be resolved by its owning adapter before reachability can be assessed"]
    if identifier in {"button.voice", "button.phone.tab.voice"}:
        return ["voice route is shown only when showsVoiceMenu is true"]
    if identifier.startswith("button.phone_more_menu.fcpxml_"):
        return ["FCPXML routes are shown only when showsFCPXMLMenu is true"]
    if identifier == "button.phone_more_menu.luma":
        return ["Luma route is shown only when showsLumaMenu is true"]
    if identifier.startswith("toggle.stt_popup.") and identifier != "toggle.stt_popup.align_cuts_and_gaps":
        return ["STT2 candidate route is shown only when showsSTT2CandidateControls is true"]
    if identifier.startswith("button.special."):
        return ["special-button rail placement must contain this catalog case"]
    if surface == "phone_more_menu":
        return ["More menu must be opened before the row is reachable"]
    return []


def group_for(identifier: str, surfaces: set[str]) -> str:
    if "dynamic_accessibility_route" in surfaces:
        return GROUPS[2]
    if "phone" in " ".join(surfaces) or identifier.startswith("button.phone"):
        return GROUPS[8]
    value = identifier.lower()
    if any(token in value for token in ("export", "fcpxml", "share", "mail", "photo", "luma", "chapter")):
        return GROUPS[7]
    if any(token in value for token in ("save", "undo", "redo", "reopen", "restore", "history", "autosave")):
        return GROUPS[6]
    if any(token in value for token in ("setting", "theme", "cache", "help", "privacy", "accessibility", "bug_report")):
        return GROUPS[5]
    if any(token in value for token in ("style", "font", "avatar", "translation", "translate", "proof", "learning")):
        return GROUPS[4]
    if any(token in value for token in ("stt", "voice", "vad", "whisper", "recogn", "speech", "caption", "waveform", "analysis", "speaker")):
        return GROUPS[3]
    if any(token in value for token in ("video", "player", "canvas", "timeline", "clip", "subtitle", "trackpad", "play", "seek", "zoom", "cut", "nle", "special")):
        return GROUPS[2]
    if any(token in value for token in ("import", "media", "relink", "file", "source")):
        return GROUPS[1]
    return GROUPS[0]


def entry_screen(identifier: str, surfaces: set[str]) -> str:
    if "special_button" in surfaces:
        return "editor.trackpad.special_buttons"
    if "phone_more_menu" in surfaces:
        return "editor.phone.more_menu"
    if "pad_bottom_menu" in surfaces or "phone_tab_bar" in surfaces:
        return "editor.bottom_menu"
    prefix = identifier.split(".", 1)[0]
    return {
        "screen": identifier,
        "popup": "editor.popup",
        "panel": "editor.panel",
        "overlay": "editor.overlay",
        "widget": "editor.widget",
        "button": "editor",
        "toggle": "editor.settings_or_popup",
        "field": "editor.form",
        "row": "editor.list",
        "tile": "editor.timeline",
        "slider": "editor.control",
    }.get(prefix, "editor")


def action_result(identifier: str, actions: list[str]) -> tuple[str, str, str]:
    value = identifier.lower()
    if any(token in value for token in ("close", "cancel", "dismiss")):
        return "owning popup/sheet closes", "no document mutation", "reopen only if the case requires it"
    if any(token in value for token in ("save", "export", "share", "mail", "fcpxml", "srt")):
        return "progress or destination UI appears", "named output/readback is created", "remove disposable output and restore fixture"
    if any(token in value for token in ("delete", "erase", "cut", "trim", "merge", "move", "split", "undo", "redo")):
        return "selection/preview and status update synchronously", "document and one undo/save transaction update when applicable", "cancel or restore disposable project"
    if any(token in value for token in ("toggle", "picker", "field", "slider", "theme", "style", "font")):
        return "control selection/value is visible", "settings or style snapshot updates when Apply/Save commits", "revert draft or discard disposable settings"
    if actions:
        return "the owning surface presents the action's state/result", "the action's documented project/output effect is observable", "return to the entry screen and restore fixture"
    return "control is mounted and reachable", "no durable effect is assumed until the action is executed", "leave source data unchanged"


def group_reconciliation(inventory: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Summarize each category in stable order without promoting source facts.

    A category is release-ready only when every actionable row has a named
    XCUITest mapping *and* rendered hierarchy plus runtime execution gates are
    proven. The source matrix currently cannot prove the latter two gates, so
    this report intentionally stays OPEN even for a fully mapped category.
    """
    grouped: dict[str, list[dict[str, Any]]] = {group: [] for group in GROUPS}
    for row in inventory:
        grouped.setdefault(row["group"], []).append(row)

    reconciliation: list[dict[str, Any]] = []
    for group in sorted(grouped, key=lambda value: (GROUPS.index(value) if value in GROUPS else len(GROUPS), value)):
        rows = sorted(grouped[group], key=lambda row: row["case_id"])
        actionable = [row for row in rows if row["actionable"]]
        named_rows = [row for row in actionable if row["source_test_status"] == "covered_by_named_test"]
        named_cases = sorted(
            {
                (case["file"], case["test"])
                for row in named_rows
                for case in row["named_xcuitest_cases"]
                if case["test"] != "<helper/source>"
            }
        )
        hierarchy_statuses = {row["rendered_ipad_hierarchy_status"] for row in rows}
        if "missing" in hierarchy_statuses:
            hierarchy_status = "FAIL"
        elif "unverified" in hierarchy_statuses:
            hierarchy_status = "UNVERIFIED"
        else:
            hierarchy_status = "PASS"
        execution_statuses = {row["execution_status"] for row in rows}
        if "failed" in execution_statuses:
            execution_status = "FAIL"
        elif "not_run" in execution_statuses:
            execution_status = "NOT_RUN"
        else:
            execution_status = "PASS"
        blockers: list[str] = []
        if not rows:
            blockers.append("no inventory rows are registered")
        missing_named_count = len(actionable) - len(named_rows)
        if missing_named_count:
            blockers.append(f"{missing_named_count} actionable rows have no named XCUITest case")
        if hierarchy_status != "PASS":
            blockers.append(f"rendered iPad hierarchy is {hierarchy_status}")
        if execution_status != "PASS":
            blockers.append(f"runtime execution is {execution_status}")
        reconciliation.append(
            {
                "group": group,
                "inventory_rows": len(rows),
                "actionable_rows": len(actionable),
                "supporting_surface_rows": len(rows) - len(actionable),
                "named_xcuitest_row_count": len(named_rows),
                "named_xcuitest_case_count": len(named_cases),
                "named_xcuitest_cases": [
                    {"file": path, "test": test} for path, test in named_cases
                ],
                "actionable_without_named_test_case_count": missing_named_count,
                "conditional_route_row_count": sum(bool(row["conditional_route"]) for row in rows),
                "rendered_ipad_hierarchy_status": hierarchy_status,
                "execution_status": execution_status,
                "reconciliation_status": "PASS" if not blockers else "OPEN",
                "release_ready": not blockers,
                "blocking_reasons": blockers,
            }
        )
    return reconciliation


def add_row(rows: dict[str, InventoryRow], identifier: str, *, surface: str, action: str, device_scope: str, ref: SourceRef | None = None) -> None:
    row = rows.setdefault(identifier, InventoryRow(identifier=identifier))
    row.surfaces.add(surface)
    row.device_scopes.add(device_scope)
    if action and action not in row.actions:
        row.actions.append(action)
    if ref is not None and ref not in row.source_refs:
        row.source_refs.append(ref)


def build_inventory(repo_root: Path, rendered_hierarchy: Path | None = None) -> dict[str, Any]:
    catalogs = swift_catalogs(repo_root)
    literal_identifiers, dynamic_refs = parse_accessibility_identifiers(repo_root)
    rows: dict[str, InventoryRow] = {}
    for identifier, refs in literal_identifiers.items():
        for ref in refs:
            add_row(rows, identifier, surface="accessibility_identifier", action="", device_scope="iPad+iPhone", ref=ref)

    for case in catalogs["special_button_cases"]:
        add_row(rows, special_button_identifier(case), surface="special_button", action=f"special_button.{case}", device_scope="iPad+iPhone", ref=catalog_case_ref(repo_root, SPECIAL_CATALOG_PATH, case))
    for case in catalogs["pad_left_item_cases"] + catalogs["pad_right_item_cases"]:
        add_row(rows, ipad_menu_identifier(case), surface="pad_bottom_menu", action=f"pad_bottom_menu.{case}", device_scope="iPad", ref=catalog_case_ref(repo_root, BOTTOM_MENU_CATALOG_PATH, case))
    for case in catalogs["phone_tab_item_cases"]:
        add_row(rows, phone_action_identifier(case), surface="phone_tab_bar", action=f"phone_tab_bar.{case}", device_scope="iPhone", ref=catalog_case_ref(repo_root, BOTTOM_MENU_CATALOG_PATH, case))
    for case in catalogs["phone_more_item_cases"]:
        add_row(rows, phone_action_identifier(case), surface="phone_more_menu", action=f"phone_more_menu.{case}", device_scope="iPhone", ref=catalog_case_ref(repo_root, BOTTOM_MENU_CATALOG_PATH, case))
    for case in catalogs["ai_settings_tab_cases"]:
        add_row(
            rows,
            ai_settings_tab_identifier(case),
            surface="ai_settings_tab",
            action=f"ai_settings_tab.{case}",
            device_scope="iPad+iPhone",
            ref=catalog_case_ref(
                repo_root,
                AI_SETTINGS_CATALOG_PATH,
                case,
            ),
        )
    bottom_text = read_text(repo_root / BOTTOM_MENU_CATALOG_PATH)
    more_offset = bottom_text.find("moreButtonAccessibilityID")
    add_row(rows, "button.phone.tab.more", surface="phone_tab_bar", action="phone_tab_bar.more", device_scope="iPhone", ref=SourceRef(str(BOTTOM_MENU_CATALOG_PATH), line_number(bottom_text, more_offset) if more_offset >= 0 else 1))

    # Catalog-generated IDs have dynamic Swift call sites. Keep those call
    # sites as explicit provenance instead of pretending a literal exists.
    for dynamic_index, ref in enumerate(dynamic_refs, start=1):
        # Keep every call site as a row. Collapsing all dynamic values into one
        # placeholder would hide a missing or duplicated route in the
        # hierarchy reconciliation.
        ref_identifier = f"<dynamic accessibility identifier {dynamic_index:03d}>"
        add_row(rows, ref_identifier, surface="dynamic_accessibility_route", action="dynamic identifier route", device_scope="iPad+iPhone", ref=ref)

    known = [identifier for identifier in rows if not identifier.startswith("<dynamic")]
    references = test_references(repo_root, known)
    hierarchy_text = read_text(rendered_hierarchy) if rendered_hierarchy else ""
    inventory: list[dict[str, Any]] = []
    for index, identifier in enumerate(sorted(rows), start=1):
        row = rows[identifier]
        group = group_for(identifier, row.surfaces)
        conditions = known_condition(identifier, " ".join(row.surfaces))
        if conditions:
            row.conditions.extend(item for item in conditions if item not in row.conditions)
        source_refs = sorted({(ref.path, ref.line, ref.expression) for ref in row.source_refs})
        refs = [SourceRef(path, line, expression) for path, line, expression in source_refs]
        test_rows = references.get(identifier, [])
        immediate, durable, cleanup = action_result(identifier, row.actions)
        if identifier.startswith("<dynamic"):
            hierarchy_status = "unverified"
        elif hierarchy_text:
            hierarchy_status = "present" if identifier in hierarchy_text else "missing"
        else:
            hierarchy_status = "unverified"
        actionable = identifier.startswith("button.special.") or identifier.split(".", 1)[0] in ACTION_PREFIXES
        named_selectors = [
            selector
            for selector in test_rows
            if selector.get("test") != "<helper/source>"
        ]
        owner_scope, owner_evidence = owner_scope_for(
            identifier,
            row.surfaces,
            refs,
        )
        resolved_scope = resolved_device_scope(row.device_scopes)
        classification = execution_classification(
            identifier,
            row.actions,
            resolved_scope,
            named_selectors,
        )
        inventory.append(
            {
                "case_id": f"{REQUEST_ID}-{index:04d}",
                "group": group,
                "surface": sorted(row.surfaces),
                "entry_screen": entry_screen(identifier, row.surfaces),
                "control_identifier": identifier,
                "action": row.actions[0] if row.actions else f"accessibility.{identifier}",
                "prerequisites": ["app launch", "editor/project state required by entry screen"],
                "immediate_visible_result": immediate,
                "durable_or_output_result": durable,
                "cleanup": cleanup,
                "device_scope": sorted(row.device_scopes),
                "conditional_route": row.conditions,
                "expected_availability": "conditional" if row.conditions else "available when prerequisites are met",
                "expected_unavailable_reason": row.conditions or None,
                "source_refs": [
                    {key: value for key, value in {"path": ref.path, "line": ref.line, "expression": ref.expression}.items() if value is not None}
                    for ref in refs
                ],
                "named_xcuitest_cases": test_rows,
                "named_xcuitest_selectors": named_selectors,
                "named_xcuitest_selector": named_selectors[0] if len(named_selectors) == 1 else None,
                "source_test_status": "covered_by_named_test" if named_selectors else "no_named_test_case",
                "execution_status": "not_run",
                "rendered_ipad_hierarchy_status": hierarchy_status,
                "actionable": actionable,
                "template_identifier": "\\(" in identifier,
                "owner_scope": owner_scope,
                "owner_scope_status": "resolved",
                "owner_scope_ambiguous": False,
                "owner_scope_evidence": owner_evidence,
                "resolved_device_scope": resolved_scope,
                "device_scope_status": "resolved" if resolved_scope else "ambiguous",
                "device_scope_ambiguous": not bool(resolved_scope),
                "execution_classification": classification,
                "first_unverified_gate": first_unverified_gate(
                    hierarchy_status=hierarchy_status,
                    execution_status="not_run",
                    classification=classification,
                ),
            }
        )

    source_integrity = {
        "special_button_catalog_has_16_cases": len(catalogs["special_button_cases"]) == 16,
        "special_button_catalog_cases_unique": len(set(catalogs["special_button_cases"])) == len(catalogs["special_button_cases"]),
        "pad_menu_cases_unique": len(set(catalogs["bottom_menu_item_cases"])) == len(catalogs["bottom_menu_item_cases"]),
        "pad_visible_cases_are_catalog_cases": set(catalogs["pad_left_item_cases"] + catalogs["pad_right_item_cases"]).issubset(set(catalogs["bottom_menu_item_cases"])),
        "phone_visible_cases_are_catalog_cases": set(catalogs["phone_tab_item_cases"] + catalogs["phone_more_item_cases"]).issubset(set(catalogs["phone_tab_bar_action_cases"])),
        "ai_settings_tabs_are_stable": catalogs["ai_settings_tab_cases"] == ["apiKeys", "agentConnection", "apiConnection", "subtitleLearning", "correctionNotes"],
        "literal_accessibility_identifiers_unique_after_source_merge": len(rows) == len(set(rows)),
        "no_duplicate_case_ids": len(inventory) == len({row["case_id"] for row in inventory}),
    }
    actionable_rows = [row for row in inventory if row["actionable"]]
    named_cases = [row for row in actionable_rows if row["source_test_status"] == "covered_by_named_test"]
    group_rows = group_reconciliation(inventory)
    named_selector_catalog = selector_catalog(references)
    summary = {
        "total_inventory_rows": len(inventory),
        "actionable_rows": len(actionable_rows),
        "supporting_surface_rows": len(inventory) - len(actionable_rows),
        "source_literal_identifier_count": len(literal_identifiers),
        "source_literal_identifier_occurrence_count": sum(len(refs) for refs in literal_identifiers.values()),
        "dynamic_identifier_call_site_count": len(dynamic_refs),
        "catalog_action_counts": {
            "special_buttons": len(catalogs["special_button_cases"]),
            "ipad_bottom_menu_left": len(catalogs["pad_left_item_cases"]),
            "ipad_bottom_menu_right": len(catalogs["pad_right_item_cases"]),
            "iphone_tab_bar": len(catalogs["phone_tab_item_cases"]),
            "iphone_more_menu": len(catalogs["phone_more_item_cases"]),
            "ai_settings_tabs": len(catalogs["ai_settings_tab_cases"]),
        },
        "group_counts": dict(Counter(row["group"] for row in inventory)),
        "group_reconciliation_status": "PASS" if all(item["reconciliation_status"] == "PASS" for item in group_rows) else "OPEN",
        "group_reconciliation_blocked_group_count": sum(item["reconciliation_status"] != "PASS" for item in group_rows),
        "actionable_named_test_case_count": len(named_cases),
        "actionable_without_named_test_case_count": len(actionable_rows) - len(named_cases),
        "source_integrity": source_integrity,
        "source_integrity_status": "PASS" if all(source_integrity.values()) else "FAIL",
        "rendered_ipad_hierarchy_status": "PASS" if rendered_hierarchy and hierarchy_text else "UNVERIFIED",
        "physical_execution_status": "NOT_RUN",
        "overall_status": "OPEN",
    }
    payload = {
        "schema": SCHEMA,
        "request_id": REQUEST_ID,
        "generated_from": {
            "special_button_catalog": str(SPECIAL_CATALOG_PATH),
            "bottom_menu_catalog": str(BOTTOM_MENU_CATALOG_PATH),
            "ai_settings_catalog": str(AI_SETTINGS_CATALOG_PATH),
            "app_source_root": str(APP_SOURCE_ROOT),
            "ui_test_root": str(UI_TEST_ROOT),
            "rendered_ipad_hierarchy": str(rendered_hierarchy) if rendered_hierarchy else None,
        },
        "catalogs": catalogs,
        "named_xcuitest_selector_catalog": named_selector_catalog,
        "summary": summary,
        "group_reconciliation": group_rows,
        "inventory": inventory,
        "dynamic_accessibility_call_sites": [
            {key: value for key, value in {"path": ref.path, "line": ref.line, "expression": ref.expression}.items() if value is not None}
            for ref in dynamic_refs
        ],
        "gates": {
            "source_catalog_and_identifier_integrity": summary["source_integrity_status"],
            "named_xcuitest_reconciliation": "PARTIAL" if summary["actionable_without_named_test_case_count"] else "PASS",
            "rendered_ipad_hierarchy_reconciliation": summary["rendered_ipad_hierarchy_status"],
            "physical_iPad_execution": "NOT_RUN",
            "physical_iPhone_difference_execution": "NOT_RUN",
        },
        "notes": [
            "Source/test reconciliation is not runtime execution evidence.",
            "A missing rendered iPad hierarchy is UNVERIFIED, never PASS.",
            "Physical iPad is the primary execution surface; iPhone rows are compact/availability differences.",
        ],
    }
    validation = validate_qe_manifest(payload)
    classification_counts = Counter(
        row["execution_classification"] for row in inventory
    )
    first_gate_counts = Counter(row["first_unverified_gate"] for row in inventory)
    summary.update(
        {
            "qe_manifest_validation_status": validation["status"],
            "qe_manifest_validation_error_count": validation["error_count"],
            "execution_classification_counts": dict(sorted(classification_counts.items())),
            "first_unverified_gate_counts": dict(sorted(first_gate_counts.items())),
        }
    )
    payload["validation"] = validation
    payload["gates"]["qe_manifest_validation"] = validation["status"]
    return payload


def serialize_inventory(payload: dict[str, Any]) -> bytes:
    return (
        json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    ).encode("utf-8")


def build_run_manifest(
    payload: dict[str, Any],
    *,
    inventory_path: str = "inventory.json",
) -> dict[str, Any]:
    """Build a deterministic source-only run manifest for the QE artifact."""
    summary = payload["summary"]
    named_mapping_count = sum(
        len(row["named_xcuitest_selectors"])
        for row in payload["inventory"]
    )
    inventory_bytes = serialize_inventory(payload)
    return {
        "schema": RUN_MANIFEST_SCHEMA,
        "request_id": payload["request_id"],
        "status": "SOURCE_VALIDATED"
        if payload["validation"]["status"] == "PASS"
        else "SOURCE_VALIDATION_FAILED",
        "inventory_schema": payload["schema"],
        "inventory_artifact": {
            "path": inventory_path,
            "sha256": hashlib.sha256(inventory_bytes).hexdigest(),
        },
        "live_readback": {
            "readback_kind": "live_source_scan",
            "total_rows": summary["total_inventory_rows"],
            "actionable_rows": summary["actionable_rows"],
            "named_xcuitest_mapping_rows": summary["actionable_named_test_case_count"],
            "named_xcuitest_mapping_count": named_mapping_count,
            "source_integrity_status": summary["source_integrity_status"],
        },
        "validation": payload["validation"],
        "execution": {
            "status": summary["physical_execution_status"],
            "classification_counts": summary["execution_classification_counts"],
            "first_unverified_gate_counts": summary["first_unverified_gate_counts"],
        },
        "gates": payload["gates"],
    }


def markdown_report(payload: dict[str, Any]) -> str:
    summary = payload["summary"]
    lines = [
        f"# {payload['request_id']} full-surface QE inventory",
        "",
        "Source-backed matrix only; no physical or rendered-hierarchy evidence was supplied for this run.",
        "",
        f"- Source integrity: **{summary['source_integrity_status']}**",
        f"- Inventory: **{summary['total_inventory_rows']}** rows ({summary['actionable_rows']} actionable, {summary['supporting_surface_rows']} supporting)",
        f"- Catalog actions: {summary['catalog_action_counts']}",
        f"- Existing named XCUITest cases: {summary['actionable_named_test_case_count']} actionable rows; {summary['actionable_without_named_test_case_count']} remain without a named case",
        f"- QE run-manifest validation: **{summary['qe_manifest_validation_status']}** ({summary['qe_manifest_validation_error_count']} errors)",
        f"- Category reconciliation: **{summary['group_reconciliation_status']}** ({summary['group_reconciliation_blocked_group_count']} groups blocked; fail-closed)",
        "- Rendered iPad hierarchy: **UNVERIFIED**",
        "- Physical iPad/iPhone execution: **NOT_RUN**",
        "",
        "## Gate interpretation",
        "",
        "A source PASS does not promote hierarchy, device, touch, output, VoiceOver, console, or thermal gates.",
        "",
        "## Category reconciliation",
        "",
        "Named XCUITest mappings are source references only. A category remains OPEN until hierarchy and runtime gates are proven.",
        "",
        "| Group | Rows | Actionable | Named rows | Named cases | No named case | Conditional | Hierarchy | Execution | Reconciliation |",
        "|---|---:|---:|---:|---:|---:|---:|---|---|---|",
    ]
    for group in payload["group_reconciliation"]:
        lines.append(
            f"| {group['group']} | {group['inventory_rows']} | {group['actionable_rows']} | {group['named_xcuitest_row_count']} | {group['named_xcuitest_case_count']} | {group['actionable_without_named_test_case_count']} | {group['conditional_route_row_count']} | {group['rendered_ipad_hierarchy_status']} | {group['execution_status']} | {group['reconciliation_status']} |"
        )
    lines.extend(
        [
        "",
        "## Inventory rows",
        "",
        "| Case | Group | Surface | Identifier | Device | Test reconciliation | Hierarchy | Execution |",
        "|---|---|---|---|---|---|---|---|",
        ]
    )
    for row in payload["inventory"]:
        surface = ", ".join(row["surface"])
        device = ", ".join(row["device_scope"])
        lines.append(
            f"| {row['case_id']} | {row['group']} | {surface} | `{row['control_identifier']}` | {device} | {row['source_test_status']} | {row['rendered_ipad_hierarchy_status']} | {row['execution_status']} |"
        )
    return "\n".join(lines) + "\n"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", type=Path, default=Path("."))
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--rendered-ipad-hierarchy", type=Path)
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = args.repo_root.resolve()
    hierarchy = args.rendered_ipad_hierarchy
    if hierarchy is not None and not hierarchy.is_absolute():
        hierarchy = (repo_root / hierarchy).resolve()
    payload = build_inventory(repo_root, hierarchy)
    if args.output_dir:
        output_dir = args.output_dir if args.output_dir.is_absolute() else repo_root / args.output_dir
        output_dir.mkdir(parents=True, exist_ok=True)
        inventory_path = output_dir / "inventory.json"
        inventory_path.write_bytes(serialize_inventory(payload))
        (output_dir / "inventory.md").write_text(markdown_report(payload), encoding="utf-8")
        run_manifest = build_run_manifest(
            payload,
            inventory_path=inventory_path.name,
        )
        (output_dir / "run-manifest.json").write_text(
            json.dumps(run_manifest, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
            encoding="utf-8",
        )
    print(json.dumps(payload["summary"], ensure_ascii=False, sort_keys=True))
    return 0 if (
        payload["summary"]["source_integrity_status"] == "PASS"
        and payload["summary"]["qe_manifest_validation_status"] == "PASS"
    ) else 5


if __name__ == "__main__":
    raise SystemExit(main())
