#!/usr/bin/env python3
"""Build the Help dependency-version resource from repository-owned pins."""

from __future__ import annotations

import argparse
import json
import plistlib
import re
import sys
from pathlib import Path


SCHEMA_VERSION = 2
NONSHIPPING_BUILD_PACKAGES = {"TaptionCutAnalysisKit"}


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def read_text(root: Path, relative: str) -> str:
    return (root / relative).read_text(encoding="utf-8")


def require_match(text: str, pattern: str, source: str) -> str:
    match = re.search(pattern, text, re.MULTILINE)
    if match is None:
        raise ValueError(f"{source}: version pattern did not match")
    return match.group(1)


def swift_current(root: Path, relative: str) -> str:
    text = read_text(root, relative)
    return require_match(
        text,
        r'(?:public\s+)?static\s+let\s+current\s*=\s*"([^"]+)"',
        relative,
    )


def framework_version(
    root: Path,
    relative: str,
    lock_relative: str | None = None,
) -> str:
    framework_root = root / relative
    info_paths = sorted(framework_root.glob("*/**/Info.plist"))
    if not info_paths:
        raise ValueError(f"{relative}: no framework Info.plist found")
    info_plists = [plistlib.loads(path.read_bytes()) for path in info_paths]
    versions = {
        str(info.get("CFBundleShortVersionString", ""))
        for info in info_plists
    }
    versions.discard("")
    if len(versions) != 1:
        raise ValueError(f"{relative}: framework slices disagree: {sorted(versions)}")
    version = versions.pop()
    embedded_contract_versions = {
        str(value)
        for info in info_plists
        for key, value in info.items()
        if key.endswith("ContractVersion") and value
    }
    if embedded_contract_versions and embedded_contract_versions != {version}:
        raise ValueError(
            f"{relative}: bundle and embedded contract versions disagree: "
            f"bundle={version}, contracts={sorted(embedded_contract_versions)}"
        )
    if lock_relative is not None:
        lock = plistlib.loads((root / lock_relative).read_bytes())
        lock_version = str(lock.get("ContractVersion", ""))
        if lock_version != version:
            raise ValueError(
                f"{relative}: bundle and lock contract versions disagree: "
                f"bundle={version}, lock={lock_version or '<missing>'}"
            )
    return version


def package_manifest_names(root: Path) -> set[str]:
    names: set[str] = set()
    for manifest in sorted((root / "ios/Packages").glob("*/Package.swift")):
        relative = str(manifest.relative_to(root))
        names.add(
            require_match(
                manifest.read_text(encoding="utf-8"),
                r'let\s+package\s*=\s*Package\(\s*name:\s*"([^"]+)"',
                relative,
            )
        )
    return names


def entry(identifier: str, name: str, version: str, kind: str) -> dict[str, str]:
    if not identifier or not name or not version or kind not in {"library", "package"}:
        raise ValueError("dependency entries require id, name and version")
    return {"id": identifier, "name": name, "version": version, "kind": kind}


def validate_versioned_help_notices(
    root: Path,
    entries: list[dict[str, str]],
) -> None:
    """Keep version-bearing legal Help prose tied to the same source pins."""
    versions = {item["id"]: item["version"] for item in entries}
    help_sources = [
        "ios/Taption/Core/Common/Help/HelpContent.swift",
        "ios/Taption/Resources/LanguageCatalog.json",
        "ios/Taption/Resources/en.lproj/Localizable.strings",
        "ios/Taption/Resources/ko.lproj/Localizable.strings",
    ]
    markers = {
        "library-dav1d": f"dav1d {versions['library-dav1d']}",
        "library-libwebm": f"libwebm {versions['library-libwebm']}",
        "library-libvpx": f"libvpx {versions['library-libvpx']}",
        "library-opus": f"Opus {versions['library-opus']}",
        "swift-package-argmax-oss-swift": (
            f"Argmax OSS {versions['swift-package-argmax-oss-swift']}"
        ),
        "swift-package-fluidaudio": (
            f"FluidAudio {versions['swift-package-fluidaudio']}"
        ),
    }
    for help_source in help_sources:
        help_text = read_text(root, help_source)
        missing = [
            marker for marker in markers.values() if marker not in help_text
        ]
        if missing:
            raise ValueError(
                f"{help_source}: versioned legal notices disagree with "
                f"dependency pins: missing={missing}"
            )


def build_catalog(root: Path) -> dict[str, object]:
    package_versions = {
        "TaptionAvatarPolicy": swift_current(
            root,
            "ios/Packages/TaptionAvatarPolicy/Sources/TaptionAvatarPolicy/"
            "TaptionAvatarPolicyVersion.swift",
        ),
        "TaptionBottomMenuKit": swift_current(
            root,
            "ios/Packages/TaptionBottomMenuKit/Sources/TaptionBottomMenuKit/"
            "TaptionBottomMenuKitVersion.swift",
        ),
        "TaptionCoreEngine": swift_current(
            root,
            "ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/"
            "TaptionCoreEngineVersion.swift",
        ),
        "TaptionCutAnalysisKit": swift_current(
            root,
            "ios/Packages/TaptionCutAnalysisKit/Sources/TaptionCutAnalysisKit/"
            "TaptionCutAnalysisKitVersion.swift",
        ),
        "TaptionCutAnalysisRuntime": framework_version(
            root,
            "ios/Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.xcframework",
            "ios/Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.lock.plist",
        ),
        "TaptionDav1d": framework_version(
            root,
            "ios/Packages/TaptionDav1d/TaptionDav1d.xcframework",
        ),
        "TaptionSpeechPolicy": swift_current(
            root,
            "ios/Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/"
            "TaptionSpeechPolicyVersion.swift",
        ),
        "TaptionSubtitlePolicy": swift_current(
            root,
            "ios/Packages/TaptionSubtitlePolicy/Sources/TaptionSubtitlePolicy/"
            "TaptionSubtitlePolicyVersion.swift",
        ),
        "TaptionThemeKit": swift_current(
            root,
            "ios/Packages/TaptionThemeKit/Sources/TaptionThemeKit/"
            "TaptionThemeKitVersion.swift",
        ),
        "TaptionVideoOutputKit": swift_current(
            root,
            "ios/Packages/TaptionVideoOutputKit/Sources/TaptionVideoOutputKit/"
            "TaptionVideoOutputKitVersion.swift",
        ),
        "TaptionWebMCodecs": framework_version(
            root,
            "ios/Packages/TaptionWebMCodecs/TaptionWebMCodecs.xcframework",
        ),
    }
    actual_packages = package_manifest_names(root)
    expected_packages = set(package_versions)
    if actual_packages != expected_packages:
        missing = sorted(actual_packages - expected_packages)
        stale = sorted(expected_packages - actual_packages)
        raise ValueError(
            f"package version ownership mismatch; missing={missing}, stale={stale}"
        )

    entries = [
        entry(
            name.lower(),
            name,
            package_versions[name],
            "package",
        )
        for name in sorted(package_versions)
        if name not in NONSHIPPING_BUILD_PACKAGES
    ]
    entries.append(
        entry(
            "taption-waveform-runtime",
            "TaptionWaveformRuntime",
            framework_version(
                root,
                "ios/Packages/TaptionCoreEngine/Binaries/"
                "TaptionWaveformRuntime.xcframework",
                "ios/Packages/TaptionCoreEngine/Binaries/"
                "TaptionWaveformRuntime.lock.plist",
            ),
            "library",
        )
    )

    resolved_path = (
        root
        / "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/"
        "Package.resolved"
    )
    resolved = json.loads(resolved_path.read_text(encoding="utf-8"))
    display_names = {"fluidaudio": "FluidAudio"}
    for pin in sorted(resolved.get("pins", []), key=lambda item: item["identity"]):
        state = pin.get("state", {})
        version = state.get("version") or state.get("revision") or state.get("branch")
        identity = pin["identity"]
        entries.append(
            entry(
                f"swift-package-{identity}",
                display_names.get(identity, identity),
                version,
                "package",
            )
        )

    dav1d_source = "ios/ThirdParty/dav1d/README.md"
    webm_source = "ios/ThirdParty/webm-codecs/README.md"
    webrtc_source = "ios/ThirdParty/WebRTCAPM/SOURCE.md"
    libfvad_source = "ios/Taption/Core/Release/Speech/ThirdParty/libfvad/SOURCE.md"
    dav1d_text = read_text(root, dav1d_source)
    webm_text = read_text(root, webm_source)
    webrtc_text = read_text(root, webrtc_source)
    libfvad_text = read_text(root, libfvad_source)
    entries.extend(
        [
            entry(
                "library-dav1d",
                "dav1d",
                require_match(dav1d_text, r"^# dav1d ([^ ]+) source", dav1d_source),
                "library",
            ),
            entry(
                "library-libwebm",
                "libwebm",
                require_match(webm_text, r"^- libwebm `([^`]+)`", webm_source),
                "library",
            ),
            entry(
                "library-libvpx",
                "libvpx",
                require_match(webm_text, r"^- libvpx `([^`]+)`", webm_source),
                "library",
            ),
            entry(
                "library-opus",
                "Opus",
                require_match(webm_text, r"^- Opus `([^`]+)`", webm_source),
                "library",
            ),
            entry(
                "library-webrtc-apm",
                "WebRTC APM",
                require_match(webrtc_text, r"^- Pinned tag: `([^`]+)`", webrtc_source),
                "library",
            ),
            entry(
                "library-libfvad",
                "libfvad",
                require_match(
                    libfvad_text,
                    r"^- Upstream describe: `([^`]+)`",
                    libfvad_source,
                ),
                "library",
            ),
        ]
    )

    entries.sort(key=lambda item: (0 if item["kind"] == "library" else 1, item["name"].lower()))
    identifiers = [item["id"] for item in entries]
    if len(identifiers) != len(set(identifiers)):
        raise ValueError("dependency catalog contains duplicate ids")
    validate_versioned_help_notices(root, entries)
    return {"schemaVersion": SCHEMA_VERSION, "entries": entries}


def encoded_catalog(root: Path) -> str:
    return json.dumps(build_catalog(root), ensure_ascii=False, indent=2) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Build the Help package and library version catalog"
    )
    parser.add_argument("command", choices=("write", "check"))
    parser.add_argument("--root", type=Path, default=repo_root())
    args = parser.parse_args()
    root = args.root.resolve()
    output = root / "ios/Taption/Resources/DependencyVersions.json"
    expected = encoded_catalog(root)
    if args.command == "write":
        output.write_text(expected, encoding="utf-8")
        print(output)
        return 0
    actual = output.read_text(encoding="utf-8") if output.exists() else ""
    if actual != expected:
        print(
            "DependencyVersions.json is stale; run "
            "python3 ios/Scripts/build_dependency_version_catalog.py write",
            file=sys.stderr,
        )
        return 1
    print(f"Dependency version catalog OK: {len(build_catalog(root)['entries'])} entries")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
