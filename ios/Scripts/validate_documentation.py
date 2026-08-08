#!/usr/bin/env python3
"""Validate Taption documentation layout, skills and local links."""

from __future__ import annotations

import argparse
from pathlib import Path
import re
import subprocess
import sys
from urllib.parse import unquote


REQUIRED_DOCUMENTS = (
    Path("AGENTS.md"),
    Path("KPD_OWNER_DIRECTIVES.md"),
    Path("docs/README.md"),
    Path("docs/planning_queue/ACTION_ITEMS.md"),
    Path("docs/project_reference/CODEMAP.md"),
    Path("docs/project_reference/COMPATIBLE_DEVICES.md"),
    Path("docs/project_reference/FEATURE_BOUNDARIES.md"),
    Path("docs/project_reference/VERSIONING.md"),
    Path("docs/product_behavior/PRODUCT_DEFINITION.md"),
    Path("docs/quality_validation/VALIDATION.md"),
)

REQUIRED_SKILLS = (
    "taption-resume-work",
    "taption-edit-timeline",
    "taption-speech-ai",
    "taption-validate-change",
    "taption-release-version",
    "taption-device-handoff",
    "taption-maintain-docs",
    "taption-localize-ui",
)

REQUIRED_SKILL_REFERENCES = (
    Path(".agents/skills/taption-edit-timeline/references/benchmarking.md"),
    Path(".agents/skills/taption-speech-ai/references/audio-third-party-licenses.md"),
    Path(".agents/skills/taption-speech-ai/references/rnnoise-review.md"),
    Path(".agents/skills/taption-speech-ai/references/stt2-regional-model-catalog.json"),
    Path(".agents/skills/taption-speech-ai/references/recognition-backend-alternatives.json"),
    Path(".agents/skills/taption-speech-ai/references/model-lifecycle-acceptance.json"),
    Path(".agents/skills/taption-speech-ai/references/whisper-vad-benchmark-gate.json"),
    Path(".agents/skills/taption-speech-ai/references/chatterbox.md"),
)

DISALLOWED_DOC_DIRECTORIES = (
    Path("docs/design"),
    Path("docs/speech_stt"),
    Path("docs/validation_evidence"),
)

REQUIRED_AGENT_SKILLS = {
    Path(".claude/agents/taption-nle-engine.md"): "taption-edit-timeline",
    Path(".claude/agents/taption-speech-ai.md"): "taption-speech-ai",
    Path(".claude/agents/taption-verify.md"): "taption-validate-change",
}

MARKDOWN_LINK = re.compile(r"!?\[[^\]]*\]\(([^)]+)\)")
EXTERNAL_SCHEMES = ("http:", "https:", "mailto:", "app:")
SKILL_FRONTMATTER = re.compile(
    r"\A---\n"
    r"name: ([a-z0-9-]+)\n"
    r"description: ([^\n]+)\n"
    r"---\n"
)
APP_VERSION_LITERAL = re.compile(r"\b\d{2}\.\d{2}\.\d{2}\b")
ACTION_ITEM_HEADINGS = (
    "## Release blocker",
    "## Physical verification",
    "## Bug",
    "## Performance",
    "## Feature",
    "## Experiment",
    "## Documentation drift",
)
KPD_HEADINGS = (
    "## Current objective",
    "## Active handoff",
    "## Physical gates",
    "## Label risks",
    "## Closure",
)


def repository_markdown(repo_root: Path) -> list[Path]:
    result = subprocess.run(
        [
            "git",
            "ls-files",
            "-z",
            "--cached",
            "--others",
            "--exclude-standard",
            "--",
            "*.md",
        ],
        cwd=repo_root,
        check=True,
        capture_output=True,
    )
    candidates = [
        Path(raw.decode("utf-8"))
        for raw in result.stdout.split(b"\0")
        if raw
    ]
    return [
        relative_path
        for relative_path in candidates
        if (repo_root / relative_path).is_file()
    ]


def documentation_layout_failures(repo_root: Path) -> list[str]:
    failures: list[str] = []
    docs_root = repo_root / "docs"
    metadata_files = sorted(
        path.relative_to(repo_root)
        for path in docs_root.rglob("*")
        if path.is_file() and path.name == ".DS_Store"
    )
    for path in metadata_files:
        failures.append(f"{path}: filesystem metadata does not belong under docs")

    for relative_directory in DISALLOWED_DOC_DIRECTORIES:
        directory = repo_root / relative_directory
        paths = sorted(directory.rglob("*")) if directory.exists() else []
        for path in paths:
            if path.is_file():
                failures.append(
                    f"{path.relative_to(repo_root)}: generated or skill-owned "
                    f"artifact does not belong under {relative_directory}"
                )

    app_version_path = repo_root / "ios/Taption/Core/Common/AppVersion.swift"
    version_match = re.search(
        r'static let current\s*=\s*"([^"]+)"',
        app_version_path.read_text(encoding="utf-8"),
    )
    if version_match is None:
        failures.append(f"unable to read AppVersion.current from {app_version_path}")
        return failures

    app_version = version_match.group(1)
    expected_release = Path(f"docs/release_notes/RELEASE_v{app_version}.md")
    release_notes = sorted(
        path.relative_to(repo_root)
        for path in (docs_root / "release_notes").glob("RELEASE_v*.md")
        if path.is_file()
    )
    if release_notes != [expected_release]:
        failures.append(
            "docs/release_notes must contain only "
            f"{expected_release}; found {', '.join(map(str, release_notes)) or 'none'}"
        )

    return failures


def current_document_failures(repo_root: Path) -> list[str]:
    failures: list[str] = []
    agents_path = repo_root / "AGENTS.md"
    kpd_path = repo_root / "KPD_OWNER_DIRECTIVES.md"
    action_items_path = repo_root / "docs/planning_queue/ACTION_ITEMS.md"

    agents = agents_path.read_text(encoding="utf-8")
    kpd = kpd_path.read_text(encoding="utf-8")
    action_items = action_items_path.read_text(encoding="utf-8")

    if "## Next work" in agents:
        failures.append("AGENTS.md: dated next-work handoff belongs in KPD directives")
    if APP_VERSION_LITERAL.search(agents):
        failures.append("AGENTS.md: live app version snapshots are forbidden")

    for heading in KPD_HEADINGS:
        if heading not in kpd:
            failures.append(f"KPD_OWNER_DIRECTIVES.md: missing current-shift heading {heading}")
    if APP_VERSION_LITERAL.search(kpd):
        failures.append("KPD_OWNER_DIRECTIVES.md: copy live labels from source, not prose")
    for marker in ("후보 이력", "오너 10단계 지시"):
        if marker in kpd:
            failures.append(
                f"KPD_OWNER_DIRECTIVES.md: completed historical marker is forbidden: {marker}"
            )

    for heading in ACTION_ITEM_HEADINGS:
        if heading not in action_items:
            failures.append(f"ACTION_ITEMS.md: missing backlog category {heading}")
    for marker in ("SOURCE COMPLETE", "## Owner batch", "— EXECUTING"):
        if marker in action_items:
            failures.append(
                f"ACTION_ITEMS.md: completed or shift-state marker is forbidden: {marker}"
            )

    return failures


def link_target(raw: str) -> str:
    target = raw.strip()
    if target.startswith("<") and ">" in target:
        return target[1 : target.index(">")]
    return target.split(maxsplit=1)[0]


def local_link_failures(repo_root: Path, markdown_files: list[Path]) -> tuple[list[str], int]:
    failures: list[str] = []
    checked_links = 0

    for relative_file in markdown_files:
        path = repo_root / relative_file
        in_fence = False
        for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
            if line.lstrip().startswith("```"):
                in_fence = not in_fence
                continue
            if in_fence:
                continue

            for match in MARKDOWN_LINK.finditer(line):
                target = link_target(match.group(1))
                if not target or target.startswith("#") or target.lower().startswith(EXTERNAL_SCHEMES):
                    continue

                path_part = unquote(target.split("#", maxsplit=1)[0])
                resolved = (path.parent / path_part).resolve()
                checked_links += 1
                if not resolved.exists():
                    failures.append(
                        f"{relative_file}:{line_number}: missing local link target {target}"
                    )

    return failures, checked_links


def skill_failures(repo_root: Path) -> list[str]:
    failures: list[str] = []

    for skill_name in REQUIRED_SKILLS:
        skill_dir = repo_root / ".agents" / "skills" / skill_name
        skill_path = skill_dir / "SKILL.md"
        metadata_path = skill_dir / "agents" / "openai.yaml"

        if not skill_path.is_file():
            failures.append(f"missing required skill: {skill_path.relative_to(repo_root)}")
            continue
        if not metadata_path.is_file():
            failures.append(
                f"missing skill UI metadata: {metadata_path.relative_to(repo_root)}"
            )
            continue

        skill_text = skill_path.read_text(encoding="utf-8")
        match = SKILL_FRONTMATTER.match(skill_text)
        if match is None:
            failures.append(
                f"{skill_path.relative_to(repo_root)}: invalid name/description frontmatter"
            )
        else:
            declared_name, description = match.groups()
            if declared_name != skill_name:
                failures.append(
                    f"{skill_path.relative_to(repo_root)}: name {declared_name} "
                    f"does not match folder {skill_name}"
                )
            if len(description.strip()) < 40:
                failures.append(
                    f"{skill_path.relative_to(repo_root)}: description is too vague"
                )

        if "TODO" in skill_text:
            failures.append(f"{skill_path.relative_to(repo_root)}: unresolved TODO")

        metadata_text = metadata_path.read_text(encoding="utf-8")
        if f"${skill_name}" not in metadata_text:
            failures.append(
                f"{metadata_path.relative_to(repo_root)}: default prompt must invoke "
                f"${skill_name}"
            )

    return failures


def agent_wrapper_failures(repo_root: Path) -> list[str]:
    failures: list[str] = []

    for relative_path, skill_name in REQUIRED_AGENT_SKILLS.items():
        path = repo_root / relative_path
        if not path.is_file():
            failures.append(f"missing agent wrapper: {relative_path}")
            continue

        text = path.read_text(encoding="utf-8")
        skill_path = f".agents/skills/{skill_name}/SKILL.md"
        if skill_path not in text:
            failures.append(f"{relative_path}: missing skill route {skill_path}")
        if "ios/Scripts/build_lock.sh" not in text:
            failures.append(f"{relative_path}: missing owner-aware build lock route")
        if "/tmp/.taption-build.lock" in text:
            failures.append(f"{relative_path}: contains obsolete bare build lock")

    return failures


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--repo-root",
        type=Path,
        default=Path(__file__).resolve().parents[2],
        help="Taption repository root",
    )
    return parser.parse_args()


def main() -> int:
    repo_root = parse_args().repo_root.resolve()
    failures = [
        f"missing required document: {relative_path}"
        for relative_path in REQUIRED_DOCUMENTS
        if not (repo_root / relative_path).is_file()
    ]
    failures.extend(
        f"missing required skill reference: {relative_path}"
        for relative_path in REQUIRED_SKILL_REFERENCES
        if not (repo_root / relative_path).is_file()
    )
    failures.extend(documentation_layout_failures(repo_root))
    failures.extend(current_document_failures(repo_root))

    markdown_files = repository_markdown(repo_root)
    link_failures, checked_links = local_link_failures(repo_root, markdown_files)
    failures.extend(link_failures)
    failures.extend(skill_failures(repo_root))
    failures.extend(agent_wrapper_failures(repo_root))

    if failures:
        for failure in failures:
            print(failure, file=sys.stderr)
        return 1

    print(
        f"Documentation OK: {len(markdown_files)} repository Markdown files, "
        f"{checked_links} local links, {len(REQUIRED_SKILLS)} repository skills, "
        f"{len(REQUIRED_AGENT_SKILLS)} agent wrappers"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
