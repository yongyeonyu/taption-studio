#!/usr/bin/env python3
"""Build the Help dependency-version resource from repository-owned pins."""

from __future__ import annotations

import argparse
import json
import plistlib
import re
import sys
from dataclasses import dataclass
from pathlib import Path


SCHEMA_VERSION = 3
SHIPPING_SCOPE = "shipping"
BUILD_TEST_SCOPE = "build_test"

# This source package is the clean-room detector/evaluation implementation.
# The app links the separately sealed TaptionCutAnalysisRuntime wrapper, so the
# source package must never appear as a customer-runtime package row.
NONSHIPPING_SOURCE_PACKAGES = {"TaptionCutAnalysisKit"}


@dataclass(frozen=True)
class PackageManifest:
    name: str
    relative_path: str
    binary_targets: tuple[tuple[str, str], ...]
    products: frozenset[str]


@dataclass(frozen=True)
class XcodePackageGraph:
    local_references: dict[str, str]
    remote_references: dict[str, str]
    product_dependencies: dict[str, tuple[str, str]]
    linked_dependency_ids: tuple[str, ...]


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
    info_paths = sorted(
        {
            *framework_root.glob("*/**/Info.plist"),
            framework_root / "Info.plist",
        }
    )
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


def package_manifests(root: Path) -> dict[str, PackageManifest]:
    manifests: dict[str, PackageManifest] = {}
    for manifest in sorted((root / "ios/Packages").glob("*/Package.swift")):
        relative = str(manifest.relative_to(root))
        text = manifest.read_text(encoding="utf-8")
        name = require_match(
            text,
            r'let\s+package\s*=\s*Package\(\s*name:\s*"([^"]+)"',
            relative,
        )
        if name in manifests:
            raise ValueError(f"duplicate local package name: {name}")

        binary_targets: list[tuple[str, str]] = []
        for match in re.finditer(
            r"\.binaryTarget\(\s*name:\s*\"([^\"]+)\"\s*,\s*path:\s*\"([^\"]+)\"",
            text,
            re.DOTALL,
        ):
            binary_targets.append((match.group(1), match.group(2)))
        products = frozenset(
            match.group(1)
            for match in re.finditer(
                r"\.(?:library|executable)\(\s*name:\s*\"([^\"]+)\"",
                text,
            )
        )
        manifests[name] = PackageManifest(
            name=name,
            relative_path=relative,
            binary_targets=tuple(binary_targets),
            products=products,
        )
    return manifests


def package_manifest_names(root: Path) -> set[str]:
    """Return every local manifest name (kept as a small test seam)."""
    return set(package_manifests(root))


def xcode_package_graph(root: Path) -> XcodePackageGraph:
    """Read package references and products linked by the shipping app target."""
    project_relative = "ios/taption.xcodeproj/project.pbxproj"
    text = read_text(root, project_relative)
    local_references: dict[str, str] = {}
    for match in re.finditer(
        r"(?m)^\s*([A-Za-z0-9]+) /\* XCLocalSwiftPackageReference \"([^\"]+)\" \*/ = \{"
        r"(?P<body>.*?)^\s*\};",
        text,
        re.DOTALL,
    ):
        relative = require_match(
            match.group("body"),
            r"relativePath\s*=\s*([^;]+);",
            f"{project_relative}:local-package-reference",
        ).strip().strip('"')
        local_references[match.group(1)] = relative

    remote_references: dict[str, str] = {}
    for match in re.finditer(
        r"(?m)^\s*([A-Za-z0-9]+) /\* XCRemoteSwiftPackageReference \"([^\"]+)\" \*/ = \{"
        r"(?P<body>.*?)^\s*\};",
        text,
        re.DOTALL,
    ):
        location = require_match(
            match.group("body"),
            r"repositoryURL\s*=\s*\"([^\"]+)\";",
            f"{project_relative}:remote-package-reference",
        )
        remote_references[match.group(1)] = location

    product_dependencies: dict[str, tuple[str, str]] = {}
    for match in re.finditer(
        r"(?m)^\s*([A-Za-z0-9]+) /\* [^*]+ \*/ = \{\n"
        r"(?P<body>.*?)^\s*\};",
        text,
        re.DOTALL,
    ):
        body = match.group("body")
        if "isa = XCSwiftPackageProductDependency;" not in body:
            continue
        package = re.search(r"package\s*=\s*([A-Za-z0-9]+) /\*", body)
        product = re.search(r"productName\s*=\s*([^;]+);", body)
        if package is None or product is None:
            raise ValueError(f"{project_relative}: malformed package product dependency")
        product_dependencies[match.group(1)] = (
            package.group(1),
            product.group(1).strip().strip('"'),
        )

    native_targets = text.split("/* Begin PBXNativeTarget section */", 1)[-1]
    native_targets = native_targets.split("/* End PBXNativeTarget section */", 1)[0]
    target = re.search(
        r"(?m)^\s*[A-Za-z0-9]+ /\* Taption \*/ = \{\n(?P<body>.*?)(?=^\s*\};\n)",
        native_targets,
        re.DOTALL,
    )
    if target is None:
        raise ValueError(f"{project_relative}: Taption app target not found")
    linked_block = re.search(
        r"packageProductDependencies\s*=\s*\(\s*(?P<ids>.*?)\s*\);",
        target.group("body"),
        re.DOTALL,
    )
    if linked_block is None:
        raise ValueError(f"{project_relative}: Taption package products not found")
    linked_dependency_ids = tuple(
        dict.fromkeys(re.findall(r"([A-Za-z0-9]+)\s*/\*", linked_block.group("ids")))
    )
    for dependency_id in linked_dependency_ids:
        if dependency_id not in product_dependencies:
            raise ValueError(
                f"{project_relative}: linked product has no dependency record: "
                f"{dependency_id}"
            )
    return XcodePackageGraph(
        local_references=local_references,
        remote_references=remote_references,
        product_dependencies=product_dependencies,
        linked_dependency_ids=linked_dependency_ids,
    )


def slug(value: str) -> str:
    normalized = re.sub(r"[^a-z0-9]+", "-", value.lower()).strip("-")
    if not normalized:
        raise ValueError(f"cannot derive stable id from {value!r}")
    return normalized


def entry(
    identifier: str,
    name: str,
    version: str,
    kind: str,
    source_owner: str,
    scope: str = SHIPPING_SCOPE,
) -> dict[str, str]:
    if (
        not identifier
        or not name
        or not version
        or kind not in {"library", "package"}
        or not source_owner
        or scope not in {SHIPPING_SCOPE, BUILD_TEST_SCOPE}
    ):
        raise ValueError(
            "dependency entries require id, name, version, kind, source owner and scope"
        )
    return {
        "id": identifier,
        "name": name,
        "version": version,
        "kind": kind,
        "sourceOwner": source_owner,
        "scope": scope,
    }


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


def package_version_info(root: Path, manifest: PackageManifest) -> tuple[str, str]:
    package_root = root / Path(manifest.relative_path).parent
    candidates = sorted(
        package_root.glob(f"Sources/{manifest.name}/{manifest.name}Version.swift")
    )
    if len(candidates) == 1:
        relative = str(candidates[0].relative_to(root))
        return swift_current(root, relative), relative
    if len(candidates) > 1:
        raise ValueError(f"{manifest.relative_path}: duplicate package version owners")
    if len(manifest.binary_targets) == 1:
        return binary_target_version_info(root, manifest, *manifest.binary_targets[0])
    raise ValueError(f"{manifest.relative_path}: package has no version owner")


def package_version(root: Path, manifest: PackageManifest) -> str:
    return package_version_info(root, manifest)[0]


def binary_target_version_info(
    root: Path,
    manifest: PackageManifest,
    target_name: str,
    target_path: str,
) -> tuple[str, str]:
    package_root = root / Path(manifest.relative_path).parent
    artifact = package_root / target_path
    if artifact.suffix != ".xcframework":
        raise ValueError(
            f"{manifest.relative_path}: binary target {target_name} has no supported "
            "versioned artifact"
        )
    relative_artifact = str(artifact.relative_to(root))
    lock_path = artifact.with_name(f"{artifact.stem}.lock.plist")
    lock_relative = str(lock_path.relative_to(root)) if lock_path.exists() else None
    return framework_version(root, relative_artifact, lock_relative), relative_artifact


def binary_target_version(
    root: Path,
    manifest: PackageManifest,
    target_name: str,
    target_path: str,
) -> str:
    return binary_target_version_info(root, manifest, target_name, target_path)[0]


def resolved_package_entry(
    pin: dict[str, object],
    linked_remote: set[str],
) -> tuple[str, dict[str, str]]:
    identity = str(pin.get("identity", "")).strip().lower()
    if not identity:
        raise ValueError("Package.resolved contains duplicate or missing identity: ''")
    state = pin.get("state")
    state = state if isinstance(state, dict) else {}
    version = str(state.get("version") or "").strip()
    if not version:
        raise ValueError(
            f"Package.resolved pin {identity or '<missing>'} has no release version; "
            "revision-only pins are not valid catalog entries"
        )
    location = str(pin.get("location") or "").strip()
    if not location:
        raise ValueError(
            f"Package.resolved pin {identity or '<missing>'} has no source owner"
        )
    display_name = "FluidAudio" if identity == "fluidaudio" else identity
    return identity, entry(
        f"swift-package-{identity}",
        display_name,
        version,
        "package",
        location,
        SHIPPING_SCOPE if identity in linked_remote else BUILD_TEST_SCOPE,
    )


def linked_third_party_frameworks(root: Path) -> set[str]:
    text = read_text(root, "ios/taption.xcodeproj/project.pbxproj")
    return set(
        re.findall(
            r"path\s*=\s*(ThirdParty/[^;\s]+\.xcframework);",
            text,
        )
    )


def add_native_source_entries(root: Path) -> list[dict[str, str]]:
    """Read the independently pinned source/C runtimes shipped by the app."""
    dav1d_source = "ios/ThirdParty/dav1d/README.md"
    webm_source = "ios/ThirdParty/webm-codecs/README.md"
    webrtc_source = "ios/ThirdParty/WebRTCAPM/SOURCE.md"
    libfvad_source = "ios/Taption/Core/Release/Speech/ThirdParty/libfvad/SOURCE.md"
    dav1d_text = read_text(root, dav1d_source)
    webm_text = read_text(root, webm_source)
    webrtc_text = read_text(root, webrtc_source)
    libfvad_text = read_text(root, libfvad_source)
    return [
        entry(
            "library-dav1d",
            "dav1d",
            require_match(dav1d_text, r"^# dav1d ([^ ]+) source", dav1d_source),
            "library",
            dav1d_source,
        ),
        entry(
            "library-libwebm",
            "libwebm",
            require_match(webm_text, r"^- libwebm `([^`]+)`", webm_source),
            "library",
            webm_source,
        ),
        entry(
            "library-libvpx",
            "libvpx",
            require_match(webm_text, r"^- libvpx `([^`]+)`", webm_source),
            "library",
            webm_source,
        ),
        entry(
            "library-opus",
            "Opus",
            require_match(webm_text, r"^- Opus `([^`]+)`", webm_source),
            "library",
            webm_source,
        ),
        entry(
            "library-webrtc-apm",
            "WebRTC APM",
            require_match(webrtc_text, r"^- Pinned tag: `([^`]+)`", webrtc_source),
            "library",
            webrtc_source,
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
            libfvad_source,
        ),
    ]


def build_catalog(root: Path) -> dict[str, object]:
    manifests = package_manifests(root)
    graph = xcode_package_graph(root)
    linked_local: dict[str, tuple[PackageManifest, str]] = {}
    linked_remote: set[str] = set()
    for dependency_id in graph.linked_dependency_ids:
        package_ref, product_name = graph.product_dependencies[dependency_id]
        if package_ref in graph.local_references:
            relative = graph.local_references[package_ref]
            manifest_path = (
                f"{relative}/Package.swift"
                if relative.startswith("ios/")
                else f"ios/{relative}/Package.swift"
            )
            manifest = manifests.get(
                require_match(
                    read_text(root, manifest_path),
                    r'let\s+package\s*=\s*Package\(\s*name:\s*"([^"]+)"',
                    manifest_path,
                )
            )
            if manifest is None:
                raise ValueError(f"{manifest_path}: local package manifest is not indexed")
            if manifest.name in NONSHIPPING_SOURCE_PACKAGES:
                raise ValueError(
                    f"{manifest.relative_path}: source-only package cannot be linked "
                    "by the shipping app"
                )
            if product_name not in manifest.products:
                raise ValueError(
                    f"{manifest.relative_path}: Xcode links missing product {product_name}"
                )
            linked_local[manifest.name] = (manifest, product_name)
        elif package_ref in graph.remote_references:
            linked_remote.add(
                Path(graph.remote_references[package_ref].rstrip("/")).stem.lower()
            )
        else:
            raise ValueError(f"Xcode product references unknown package {package_ref}")

    entries: list[dict[str, str]] = []
    for package_name, (manifest, _) in sorted(linked_local.items()):
        package_version_value, package_source_owner = package_version_info(root, manifest)
        entries.append(
            entry(
                package_name.lower(),
                package_name,
                package_version_value,
                "package",
                package_source_owner,
            )
        )
        for target_name, target_path in manifest.binary_targets:
            target_version, target_source_owner = binary_target_version_info(
                root, manifest, target_name, target_path
            )
            target_id = (
                "taption-waveform-runtime"
                if target_name == "TaptionWaveformRuntime"
                else f"library-{slug(target_name)}"
            )
            entries.append(
                entry(
                    target_id,
                    target_name,
                    target_version,
                    "library",
                    target_source_owner,
                )
            )

    resolved_path = (
        root
        / "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/"
        "Package.resolved"
    )
    resolved = json.loads(resolved_path.read_text(encoding="utf-8"))
    if not isinstance(resolved, dict):
        raise ValueError(f"{resolved_path}: manifest must be an object")
    pins = resolved.get("pins")
    if not isinstance(pins, list) or not all(isinstance(pin, dict) for pin in pins):
        raise ValueError(f"{resolved_path}: pins must be an array of objects")
    resolved_identities: set[str] = set()
    for pin in sorted(pins, key=lambda item: item.get("identity", "")):
        identity, dependency = resolved_package_entry(pin, linked_remote)
        if not identity or identity in resolved_identities:
            raise ValueError(
                "Package.resolved contains duplicate or missing identity: "
                f"{identity!r}"
            )
        resolved_identities.add(identity)
        entries.append(dependency)

    # This check ensures every app-linked remote package has a resolved pin and
    # no remote package accidentally becomes a shipping row by display-name
    # coincidence.
    if not linked_remote.issubset(resolved_identities):
        missing = sorted(linked_remote - resolved_identities)
        raise ValueError(f"Xcode-linked remote packages are not pinned: {missing}")

    entries.extend(add_native_source_entries(root))
    linked_frameworks = linked_third_party_frameworks(root)
    known_frameworks = {
        "ThirdParty/WebRTCAPM/TaptionWebRTCAPM.xcframework": (
            "library-webrtc-apm",
            "WebRTC APM",
            "ios/ThirdParty/WebRTCAPM/SOURCE.md",
            r"^- Pinned tag: `([^`]+)`",
        )
    }
    for relative, (identifier, name, source, pattern) in known_frameworks.items():
        if relative not in linked_frameworks:
            raise ValueError(f"bundled native framework is not linked by Xcode: {relative}")
        # The source entry already represents this independently-versioned
        # native component; avoid a duplicate ID while still checking that the
        # linked XCFramework has a provenance owner.
        require_match(read_text(root, source), pattern, source)
    unknown_frameworks = sorted(linked_frameworks - set(known_frameworks))
    for relative in unknown_frameworks:
        version = framework_version(root, relative)
        name = Path(relative).stem
        entries.append(
            entry(
                f"library-{slug(name)}",
                name,
                version,
                "library",
                relative,
            )
        )

    entries.sort(
        key=lambda item: (
            0 if item["kind"] == "library" else 1,
            0 if item["scope"] == SHIPPING_SCOPE else 1,
            item["name"].casefold(),
        )
    )
    identifiers = [item["id"] for item in entries]
    if len(identifiers) != len(set(identifiers)):
        duplicates = sorted(
            {identifier for identifier in identifiers if identifiers.count(identifier) > 1}
        )
        raise ValueError(f"dependency catalog contains duplicate ids: {duplicates}")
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
