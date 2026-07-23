#!/usr/bin/env python3
"""Create or extend the editable screen-by-screen Language catalog.

This migration helper discovers the current AppUIStrings literals, existing
Korean localization, direct SwiftUI string literals, and Help topics. Existing
catalog entries always win, so running it after adding a feature only appends
new variables and never overwrites an owner's translations.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from collections import defaultdict
from pathlib import Path

import build_localization as localization

STRING_BODY = r'(?:[^"\\]|\\.)*'
STATIC_LET = re.compile(
    rf'\bstatic\s+let\s+([A-Za-z][A-Za-z0-9_]*)'
    rf'(?:\s*:\s*[^=\n]+)?\s*=\s*"({STRING_BODY})"',
    re.MULTILINE,
)
VISIBLE_LITERAL = re.compile(
    rf'\b(?:Text|Button|Label|TextField|SecureField|Toggle|Section|Picker|'
    rf'navigationTitle|appUILocalization\.text|uiText)'
    rf'\(\s*"({STRING_BODY})"'
    rf'|\.accessibility(?:Label|Hint)\(\s*"({STRING_BODY})"',
    re.MULTILINE,
)
RETURN_LITERAL = re.compile(
    rf'\breturn\b[^\n"]*"({STRING_BODY})"',
    re.MULTILINE,
)
NAMED_COPY_LITERAL = re.compile(
    rf'\b(?:title|label|message|detail|placeholder|fallbackLabel)\s*:\s*'
    rf'"({STRING_BODY})"',
    re.MULTILINE,
)
TOPIC_BLOCK = re.compile(
    rf'topic\(\s*id:\s*"({STRING_BODY})"\s*,\s*'
    rf'title:\s*"({STRING_BODY})"\s*,\s*'
    rf'summary:\s*"({STRING_BODY})"\s*,\s*'
    rf'slides:\s*\[(.*?)\]\s*\)',
    re.DOTALL,
)
SLIDE = re.compile(
    rf'\(\s*imageName:\s*(?:"({STRING_BODY})"|nil)\s*,\s*'
    rf'description:\s*"({STRING_BODY})"\s*\)',
    re.DOTALL,
)
SWIFT_INTERPOLATION = re.compile(r"\\\(")

LANGUAGE_FIELDS = localization.LANGUAGE_FIELDS
NOT_AVAILABLE = localization.NOT_AVAILABLE


def swift_unescape(value: str) -> str:
    # JSON string decoding handles the escapes shared by Swift string literals.
    # Keep unknown Swift escapes literal instead of rejecting the catalog seed.
    try:
        return json.loads(f'"{value}"')
    except json.JSONDecodeError:
        return (
            value.replace(r"\"", '"')
            .replace(r"\n", "\n")
            .replace(r"\t", "\t")
            .replace(r"\\", "\\")
        )


def swift_string_literals(text: str) -> list[str]:
    """Return regular Swift string bodies, keeping interpolation expressions."""
    literals: list[str] = []
    index = 0
    while index < len(text):
        if text[index] != '"':
            index += 1
            continue
        index += 1
        body: list[str] = []
        while index < len(text):
            char = text[index]
            if char == '"':
                literals.append("".join(body))
                index += 1
                break
            if char == "\\" and index + 1 < len(text):
                if text[index + 1] == "(":
                    start = index
                    index += 2
                    depth = 1
                    in_nested_string = False
                    while index < len(text) and depth:
                        current = text[index]
                        if current == "\\" and index + 1 < len(text):
                            index += 2
                            continue
                        if current == '"':
                            in_nested_string = not in_nested_string
                        elif not in_nested_string:
                            if current == "(":
                                depth += 1
                            elif current == ")":
                                depth -= 1
                        index += 1
                    body.append(text[start:index])
                    continue
                body.append(text[index : index + 2])
                index += 2
                continue
            body.append(char)
            index += 1
    return literals


def interpolation_template(value: str) -> str:
    """Replace each Swift interpolation with an owner-editable placeholder."""
    output: list[str] = []
    index = 0
    placeholder_index = 1
    while index < len(value):
        if value.startswith(r"\(", index):
            index += 2
            depth = 1
            in_nested_string = False
            while index < len(value) and depth:
                current = value[index]
                if current == "\\" and index + 1 < len(value):
                    index += 2
                    continue
                if current == '"':
                    in_nested_string = not in_nested_string
                elif not in_nested_string:
                    if current == "(":
                        depth += 1
                    elif current == ")":
                        depth -= 1
                index += 1
            output.append(f"{{value{placeholder_index}}}")
            placeholder_index += 1
            continue
        output.append(value[index])
        index += 1
    return swift_unescape("".join(output))


def static_function_blocks(text: str) -> list[tuple[str, str]]:
    declarations = re.compile(
        r"\bstatic\s+func\s+([A-Za-z][A-Za-z0-9_]*)[^{]*\{"
    )
    blocks: list[tuple[str, str]] = []
    for match in declarations.finditer(text):
        index = match.end()
        depth = 1
        in_string = False
        while index < len(text) and depth:
            char = text[index]
            if char == "\\" and index + 1 < len(text):
                index += 2
                continue
            if char == '"':
                in_string = not in_string
            elif not in_string:
                if char == "{":
                    depth += 1
                elif char == "}":
                    depth -= 1
            index += 1
        blocks.append((match.group(1), text[match.end() : index - 1]))
    return blocks


def named_property_blocks(
    text: str,
    names: tuple[str, ...],
) -> list[tuple[int, str]]:
    declarations = re.compile(
        rf"\bvar\s+(?:{'|'.join(re.escape(name) for name in names)})"
        r"\s*:\s*String\??\s*\{"
    )
    blocks: list[tuple[int, str]] = []
    for match in declarations.finditer(text):
        index = match.end()
        depth = 1
        in_string = False
        while index < len(text) and depth:
            char = text[index]
            if char == "\\" and index + 1 < len(text):
                index += 2
                continue
            if char == '"':
                in_string = not in_string
            elif not in_string:
                if char == "{":
                    depth += 1
                elif char == "}":
                    depth -= 1
            index += 1
        blocks.append((match.end(), text[match.end() : index - 1]))
    return blocks


def empty_languages(english: str, korean: str | None = None) -> dict[str, str]:
    values = {field: NOT_AVAILABLE for field in LANGUAGE_FIELDS}
    values["eng"] = english
    values["kor"] = korean if korean else NOT_AVAILABLE
    return values


def screen_for(variable: str, source_file: str = "") -> str:
    lowered = variable.lower()
    lowered_path = source_file.lower()
    if "/test/" in lowered_path or "uitest" in lowered_path:
        return "internal"
    if "help" in lowered_path:
        return "help"
    if "settings" in lowered_path:
        return "settings"
    if "subtitlelearning" in lowered_path or "speakerassignment" in lowered_path:
        return "subtitles"
    if "subtitlestyle" in lowered_path:
        return "subtitle_style"
    if "voice" in lowered_path:
        return "voice"
    if "timeline" in lowered_path or "playhead" in lowered_path:
        return "timeline"
    if "home" in lowered_path or "projectbrowser" in lowered_path:
        return "home"
    if "video" in lowered_path or "media" in lowered_path:
        return "video"
    if "help" in lowered or "shortcut" in lowered or "marker" in lowered:
        return "help"
    if any(token in lowered for token in ("home", "recentproject")):
        return "home"
    if "project" in lowered or "luma" in lowered or "fcpxml" in lowered:
        return "projects"
    if any(
        token in lowered
        for token in ("setting", "temporary", "diagnostic", "personalization")
    ):
        return "settings"
    if "subtitlestyle" in lowered or "style" in lowered or "speakeravatar" in lowered:
        return "subtitle_style"
    if any(token in lowered for token in ("voice", "microphone", "recording")):
        return "voice"
    if any(
        token in lowered
        for token in (
            "autocaption",
            "whisper",
            "recognition",
            "vad",
            "cutanalysis",
            "speakerrecognition",
        )
    ):
        return "video_analysis"
    if any(
        token in lowered
        for token in (
            "timeline",
            "trackpad",
            "playhead",
            "waveform",
            "framejump",
            "segment",
            "clip",
            "silence",
            "globalcanvas",
        )
    ):
        return "timeline"
    if any(
        token in lowered
        for token in (
            "export",
            "save",
            "import",
            "loaded",
            "fileopen",
            "photo",
            "matching",
        )
    ):
        return "import_export"
    if "internal" in lowered or "admin" in lowered:
        return "internal"
    if "video" in lowered or "media" in lowered:
        return "video"
    if "subtitle" in lowered or "caption" in lowered:
        return "subtitles"
    return "common"


def load_existing_entries(root: Path) -> tuple[dict[str, dict], dict[str, str]]:
    by_variable: dict[str, dict] = {}
    screen_by_variable: dict[str, str] = {}
    catalog_dir = localization.language_dir(root)
    if not catalog_dir.exists():
        return by_variable, screen_by_variable
    for path in sorted(catalog_dir.glob("*.json")):
        payload = json.loads(path.read_text(encoding="utf-8"))
        screen = payload.get("screen", path.stem)
        for entry in payload.get("entries", []):
            variable = entry.get("variable")
            if variable:
                by_variable[variable] = entry
                screen_by_variable[variable] = screen
    # The legacy language-per-file format allowed one source such as "Save" to
    # appear in several controls. During the one-time merge, keep a stable key
    # only on the variable whose name best matches that key. Other controls
    # continue to localize by source, avoiding duplicate-key catalog failures.
    variables_by_key: dict[str, list[str]] = defaultdict(list)
    for variable, entry in by_variable.items():
        key = entry.get("key")
        if key:
            variables_by_key[key].append(variable)
    for key, variables in variables_by_key.items():
        if len(variables) < 2:
            continue
        key_tokens = [
            token
            for token in re.split(r"[^a-z0-9]+", key.lower())
            if token
        ]

        def score(variable: str) -> tuple[int, int]:
            lowered = variable.lower()
            return (
                sum(token in lowered for token in key_tokens),
                -len(variable),
            )

        owner = max(variables, key=score)
        for variable in variables:
            if variable != owner:
                by_variable[variable].pop("key", None)
    for variable in list(by_variable):
        entry = by_variable[variable]
        if entry.get("template") and re.fullmatch(
            r"\{(?:value\d+|[A-Za-z][A-Za-z0-9_]*)\}",
            entry.get("source", ""),
        ):
            by_variable.pop(variable)
            screen_by_variable.pop(variable, None)
    help_topic_order = {
        topic_id: index
        for index, topic_id in enumerate(
            (
                "help-getting-started",
                "help-timeline-navigation",
                "help-subtitle-editing",
                "help-clip-cut-editing",
                "help-speech-analysis",
                "help-style-export",
                "help-privacy-policy",
                "help-open-source-licenses",
            ),
            start=1,
        )
    }
    for entry in by_variable.values():
        topic_id = entry.get("topicID")
        if topic_id in help_topic_order:
            entry["topicOrder"] = help_topic_order[topic_id]
        slide_id = entry.get("slideID")
        if slide_id:
            slide_order_match = re.search(r"-slide-(\d+)$", slide_id)
            if slide_order_match:
                entry["slideOrder"] = int(slide_order_match.group(1))
        if entry.get("sourceFile") and entry.get("variable", "").startswith("literal_"):
            screen_by_variable[entry["variable"]] = screen_for(
                entry["variable"],
                entry["sourceFile"],
            )
    return by_variable, screen_by_variable


def legacy_key_map(root: Path) -> dict[str, list[dict]]:
    by_source: dict[str, list[dict]] = defaultdict(list)
    legacy_dir = root / "ios" / "Taption" / "language"
    for path in sorted(legacy_dir.glob("*/*.json")):
        payload = json.loads(path.read_text(encoding="utf-8"))
        for entry in payload.get("entries", []):
            source = entry.get("source")
            if source:
                by_source[source].append(entry)
    return by_source


def korean_strings(root: Path) -> dict[str, str]:
    path = (
        root
        / "ios"
        / "Taption"
        / "Resources"
        / "ko.lproj"
        / "Localizable.strings"
    )
    return dict(localization.parse_strings(path))


def add_entry(
    grouped: dict[str, list[dict]],
    seen: set[str],
    *,
    variable: str,
    source: str,
    screen: str,
    korean: str | None,
    key: str | None = None,
    metadata: dict | None = None,
) -> None:
    if variable in seen:
        return
    entry: dict = {
        "variable": variable,
        "source": source,
        **empty_languages(source, korean),
    }
    if key:
        entry["key"] = key
    if metadata:
        entry.update(metadata)
    grouped[screen].append(entry)
    seen.add(variable)


def seed_app_ui_strings(
    root: Path,
    grouped: dict[str, list[dict]],
    seen: set[str],
    ko: dict[str, str],
    legacy: dict[str, list[dict]],
) -> set[str]:
    discovered_sources: set[str] = set()
    utilities = root / "ios" / "Taption" / "Core" / "Common" / "Utilities"
    for path in sorted(utilities.glob("AppUIStrings*.swift")):
        text = path.read_text(encoding="utf-8")
        for match in STATIC_LET.finditer(text):
            variable = match.group(1)
            source = swift_unescape(match.group(2))
            if not source or SWIFT_INTERPOLATION.search(source):
                continue
            discovered_sources.add(source)
            legacy_entries = legacy.get(source, [])
            keyed = next((item for item in legacy_entries if item.get("key")), None)
            key = keyed.get("key") if keyed else None
            korean = None
            if key and key in ko:
                korean = ko[key]
            elif source in ko:
                korean = ko[source]
            add_entry(
                grouped,
                seen,
                variable=variable,
                source=source,
                screen=screen_for(variable, path.as_posix()),
                korean=korean,
                key=key,
                metadata={"emitSource": False}
                if keyed and keyed.get("emitSource") is False
                else None,
            )
    return discovered_sources


def seed_app_ui_function_strings(
    root: Path,
    grouped: dict[str, list[dict]],
    seen: set[str],
    known_sources: set[str],
    ko: dict[str, str],
) -> None:
    utilities = root / "ios" / "Taption" / "Core" / "Common" / "Utilities"
    ignored_functions = {
        "applyingReplacements",
        "placeholderVariants",
    }
    for path in sorted(utilities.glob("AppUIStrings*.swift")):
        text = path.read_text(encoding="utf-8")
        for function_name, block in static_function_blocks(text):
            if function_name in ignored_functions:
                continue
            templates: list[str] = []
            for literal in swift_string_literals(block):
                template = interpolation_template(literal)
                if (
                    not template.strip()
                    or template in known_sources
                    or template in templates
                    or template in {"s", "none"}
                    or re.fullmatch(
                        r"\{(?:value\d+|[A-Za-z][A-Za-z0-9_]*)\}",
                        template,
                    )
                ):
                    continue
                # Raw-value and technical-only branch tokens are not displayed
                # copy. Sentence fragments and labels remain in the catalog.
                if len(template) == 1 and template.isascii():
                    continue
                templates.append(template)
            for index, source in enumerate(templates, start=1):
                variable = (
                    function_name
                    if len(templates) == 1
                    else f"{function_name}Variant{index}"
                )
                add_entry(
                    grouped,
                    seen,
                    variable=variable,
                    source=source,
                    screen=screen_for(variable, path.as_posix()),
                    korean=ko.get(source),
                    metadata={"template": True},
                )
                known_sources.add(source)


def literal_variable(path: Path, line: int, source: str) -> str:
    stem = re.sub(r"[^a-z0-9]+", "_", path.stem.lower()).strip("_")
    digest = hashlib.sha1(source.encode("utf-8")).hexdigest()[:8]
    return f"literal_{stem}_{line}_{digest}"


def looks_like_user_copy(source: str) -> bool:
    stripped = source.strip()
    if (
        not stripped
        or re.fullmatch(
            r"\{(?:value\d+|[A-Za-z][A-Za-z0-9_]*)\}",
            stripped,
        )
        or (len(stripped) == 1 and stripped.isascii())
    ):
        return False
    if re.fullmatch(r"[a-z0-9_.:/-]+", stripped):
        return False
    if (
        stripped.startswith(("file://", "ph:", "clip-source:"))
        or stripped.endswith("/")
    ):
        return False
    return any(character.isalpha() for character in stripped)


def seed_presentation_copy(
    root: Path,
    grouped: dict[str, list[dict]],
    seen: set[str],
    known_sources: set[str],
    ko: dict[str, str],
) -> None:
    """Catalog dynamic labels/errors that reach Text through a String value.

    Direct SwiftUI literals are found separately. This pass covers presentation
    catalogs, display policies, named UI-copy initializer fields, and
    LocalizedError descriptions whose values are resolved before SwiftUI sees
    them.
    """
    presentation_tokens = (
        "catalog",
        "presentation",
        "display",
        "library",
    )
    app_root = root / "ios" / "Taption"
    for path in sorted(app_root.rglob("*.swift")):
        relative = path.relative_to(root).as_posix()
        if "/test/" in relative:
            continue
        text = path.read_text(encoding="utf-8")
        lowered_stem = path.stem.lower()
        is_presentation_owner = any(
            token in lowered_stem for token in presentation_tokens
        )
        named_blocks = named_property_blocks(
            text,
            (
                "displayName",
                "displayTitle",
                "fallbackLabel",
                "errorDescription",
                "failureReason",
                "recoverySuggestion",
            ),
        )
        if not is_presentation_owner and not named_blocks:
            continue

        search_blocks = (
            [(0, text)]
            if is_presentation_owner
            else named_blocks
        )
        matches: list[tuple[int, re.Match[str]]] = []
        for offset, block in search_blocks:
            matches += [
                (offset, match)
                for match in RETURN_LITERAL.finditer(block)
            ]
        if is_presentation_owner:
            matches += [
                (0, match)
                for match in NAMED_COPY_LITERAL.finditer(text)
            ]
        matches.sort(key=lambda item: item[0] + item[1].start())

        for offset, match in matches:
            encoded = match.group(1)
            is_template = SWIFT_INTERPOLATION.search(encoded) is not None
            source = (
                interpolation_template(encoded)
                if is_template
                else swift_unescape(encoded)
            )
            if (
                source in known_sources
                or not looks_like_user_copy(source)
            ):
                continue
            match_start = offset + match.start()
            line = text.count("\n", 0, match_start) + 1
            variable = literal_variable(path, line, source).replace(
                "literal_", "derived_", 1
            )
            add_entry(
                grouped,
                seen,
                variable=variable,
                source=source,
                screen=screen_for(variable, relative),
                korean=ko.get(source),
                metadata={
                    "sourceFile": relative,
                    "sourceLine": line,
                    **({"template": True} if is_template else {}),
                },
            )
            known_sources.add(source)


def seed_direct_literals(
    root: Path,
    grouped: dict[str, list[dict]],
    seen: set[str],
    known_sources: set[str],
    ko: dict[str, str],
) -> None:
    app_root = root / "ios" / "Taption"
    for path in sorted(app_root.rglob("*.swift")):
        text = path.read_text(encoding="utf-8")
        for match in VISIBLE_LITERAL.finditer(text):
            encoded = (
                match.group(1)
                if match.group(1) is not None
                else match.group(2)
            )
            if encoded is None:
                continue
            is_template = SWIFT_INTERPOLATION.search(encoded) is not None
            source = (
                interpolation_template(encoded)
                if is_template
                else swift_unescape(encoded)
            )
            if (
                not source
                or source in known_sources
                or source in {"+", "-", "<", ">", "<-", "->", "v"}
                or re.fullmatch(
                    r"\{(?:value\d+|[A-Za-z][A-Za-z0-9_]*)\}",
                    source,
                )
            ):
                continue
            line = text.count("\n", 0, match.start()) + 1
            variable = literal_variable(path, line, source)
            relative = path.relative_to(root).as_posix()
            screen = (
                "internal"
                if "/test/" in relative or "UITest" in relative or "debug" in source.lower()
                else screen_for(variable, relative)
            )
            add_entry(
                grouped,
                seen,
                variable=variable,
                source=source,
                screen=screen,
                korean=ko.get(source),
                metadata={
                    "sourceFile": relative,
                    "sourceLine": line,
                    **({"template": True} if is_template else {}),
                },
            )
            known_sources.add(source)


def extract_case_returns(text: str, start: str, end: str) -> dict[str, str]:
    start_index = text.find(start)
    if start_index < 0:
        return {}
    end_index = text.find(end, start_index + len(start))
    block = text[start_index : end_index if end_index >= 0 else len(text)]
    case_return = re.compile(
        rf'case\s+"({STRING_BODY})"\s*:\s*return\s+"({STRING_BODY})"'
    )
    return {
        swift_unescape(key): swift_unescape(value)
        for key, value in case_return.findall(block)
    }


def english_topic_titles(help_language_text: str) -> dict[str, str]:
    marker = ".english: ["
    start = help_language_text.find(marker)
    if start < 0:
        return {}
    end = help_language_text.find("],", start)
    block = help_language_text[start:end]
    return {
        swift_unescape(key): swift_unescape(value)
        for key, value in re.findall(
            rf'"({STRING_BODY})"\s*:\s*"({STRING_BODY})"', block
        )
    }


def seed_help_topics(
    root: Path,
    grouped: dict[str, list[dict]],
    seen: set[str],
) -> None:
    help_content_text = (
        root
        / "ios"
        / "Taption"
        / "Core"
        / "Common"
        / "Help"
        / "HelpContent.swift"
    ).read_text(encoding="utf-8")
    help_language_text = (
        root
        / "ios"
        / "Taption"
        / "Core"
        / "Common"
        / "Help"
        / "HelpLanguage.swift"
    ).read_text(encoding="utf-8")

    titles = english_topic_titles(help_language_text)
    summaries = extract_case_returns(
        help_language_text,
        "case .english:",
        "case .korean:",
    )
    slide_descriptions = extract_case_returns(
        help_language_text,
        "private func localizedSlideDescription",
        "enum HelpTranslationCache",
    )

    for topic_order, topic_match in enumerate(
        TOPIC_BLOCK.finditer(help_content_text), start=1
    ):
        topic_id = swift_unescape(topic_match.group(1))
        korean_title = swift_unescape(topic_match.group(2))
        korean_summary = swift_unescape(topic_match.group(3))
        english_title = titles.get(topic_id, korean_title)
        english_summary = summaries.get(topic_id, korean_summary)
        add_entry(
            grouped,
            seen,
            variable=f"{topic_id}.title",
            source=english_title,
            screen="help",
            korean=korean_title,
            metadata={
                "kind": "helpTopicTitle",
                "topicID": topic_id,
                "topicOrder": topic_order,
            },
        )
        add_entry(
            grouped,
            seen,
            variable=f"{topic_id}.summary",
            source=english_summary,
            screen="help",
            korean=korean_summary,
            metadata={
                "kind": "helpTopicSummary",
                "topicID": topic_id,
                "topicOrder": topic_order,
            },
        )
        for index, slide_match in enumerate(
            SLIDE.finditer(topic_match.group(4)), start=1
        ):
            image_name = (
                swift_unescape(slide_match.group(1))
                if slide_match.group(1) is not None
                else None
            )
            korean_description = swift_unescape(slide_match.group(2))
            slide_id = f"{topic_id}-slide-{index}"
            english_description = slide_descriptions.get(
                slide_id, korean_description
            )
            metadata = {
                "kind": "helpSlide",
                "topicID": topic_id,
                "topicOrder": topic_order,
                "slideID": slide_id,
                "slideOrder": index,
            }
            if image_name is not None:
                metadata["imageName"] = image_name
            add_entry(
                grouped,
                seen,
                variable=f"{slide_id}.description",
                source=english_description,
                screen="help",
                korean=korean_description,
                metadata=metadata,
            )


def write_catalog(
    root: Path,
    grouped: dict[str, list[dict]],
    existing: dict[str, dict],
    existing_screens: dict[str, str],
) -> None:
    catalog_dir = localization.language_dir(root)
    catalog_dir.mkdir(parents=True, exist_ok=True)

    # Existing entries retain every owner edit and their original screen.
    generated_by_variable = {
        entry["variable"]: entry
        for entries in grouped.values()
        for entry in entries
    }
    output: dict[str, list[dict]] = defaultdict(list)
    for variable, entry in existing.items():
        generated = generated_by_variable.get(variable)
        if generated:
            for key in (
                "kind",
                "topicID",
                "topicOrder",
                "slideID",
                "slideOrder",
                "imageName",
                "sourceFile",
                "sourceLine",
            ):
                if key in generated:
                    entry[key] = generated[key]
        output[existing_screens[variable]].append(entry)
    existing_variables = set(existing)
    for screen, entries in grouped.items():
        output[screen].extend(
            entry for entry in entries if entry["variable"] not in existing_variables
        )

    for path in catalog_dir.glob("*.json"):
        path.unlink()
    for screen in sorted(output):
        entries = sorted(output[screen], key=lambda item: item["variable"])
        payload = {
            "schemaVersion": localization.SCHEMA_VERSION,
            "screen": screen,
            "entries": entries,
        }
        path = catalog_dir / f"{screen}.json"
        path.write_text(
            json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"wrote {path.relative_to(root)} ({len(entries)} entries)")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Seed missing screen entries without overwriting translations"
    )
    parser.add_argument("--root", type=Path, default=None)
    parser.add_argument(
        "--check",
        action="store_true",
        help="fail when current Swift/help sources contain uncataloged variables",
    )
    args = parser.parse_args()
    root = args.root.resolve() if args.root else localization.repo_root()

    existing, existing_screens = load_existing_entries(root)
    grouped: dict[str, list[dict]] = defaultdict(list)
    seen = set(existing)
    ko = korean_strings(root)
    legacy = legacy_key_map(root)
    known_sources = seed_app_ui_strings(root, grouped, seen, ko, legacy)
    known_sources.update(
        entry.get("source", "")
        for entry in existing.values()
        if entry.get("source")
    )
    seed_app_ui_function_strings(
        root,
        grouped,
        seen,
        known_sources,
        ko,
    )
    seed_presentation_copy(root, grouped, seen, known_sources, ko)
    seed_direct_literals(root, grouped, seen, known_sources, ko)
    seed_help_topics(root, grouped, seen)
    discovered_variables = {
        entry["variable"]
        for entries in grouped.values()
        for entry in entries
    }
    missing_variables = sorted(discovered_variables - set(existing))
    if args.check:
        if missing_variables:
            print(
                f"{len(missing_variables)} user-visible variable(s) are missing "
                "from Language/screens:"
            )
            for variable in missing_variables[:80]:
                print(f"  - {variable}")
            if len(missing_variables) > 80:
                print(f"  ... +{len(missing_variables) - 80} more")
            return 1
        print("check: current AppUIStrings, SwiftUI literals, and Help are cataloged")
        return 0
    write_catalog(root, grouped, existing, existing_screens)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
