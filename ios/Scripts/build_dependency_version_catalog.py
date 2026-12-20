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
NONSHIPPING_SOURCE_PACKAGES = frozenset(
    {
        "TaptionCutAnalysisKit",
        "TaptionEditorTestSupport",
        "TaptionSpeechServerCore",
    }
)

@dataclass(frozen=True)
class PackageManifest:
    name: str
    relative_path: str
    binary_targets: tuple[tuple[str, str], ...]
    products: frozenset[str]
    remote_dependency_locations: tuple[str, ...]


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
    # The XCFramework container plist has no bundle version; each embedded
    # framework slice must carry the version that is checked below.
    info_paths = sorted(framework_root.glob("*/**/Info.plist"))
    if not info_paths:
        raise ValueError(f"{relative}: no framework Info.plist found")
    info_plists = [plistlib.loads(path.read_bytes()) for path in info_paths]
    versions: set[str] = set()
    for info in info_plists:
        raw_version = info.get("CFBundleShortVersionString")
        if not isinstance(raw_version, str) or not raw_version.strip():
            raise ValueError(f"{relative}: framework slice has no version")
        versions.add(raw_version.strip())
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
    # Match the dependency graph's package roots, not nested frozen candidates
    # or SwiftPM checkouts owned by those packages.
    for manifest in sorted((root / "ios/Packages").glob("*/Package.swift")) + list((root / "ios/../../BOKKI BYOA").glob("Package.swift")):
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
        if len({name for name, _ in binary_targets}) != len(binary_targets):
            raise ValueError(f"{relative}: duplicate binary target")
        product_names = [
            match.group(1)
            for match in re.finditer(
                r"\.(?:library|executable)\(\s*name:\s*\"([^\"]+)\"",
                text,
            )
        ]
        if len(set(product_names)) != len(product_names):
            raise ValueError(f"{relative}: duplicate package product")
        products = frozenset(product_names)
        remote_dependency_locations = tuple(
            match.group(1)
            for match in re.finditer(
                r'\.package\(\s*url:\s*"([^"]+)"',
                text,
                re.DOTALL,
            )
        )
        if len(set(remote_dependency_locations)) != len(remote_dependency_locations):
            raise ValueError(f"{relative}: duplicate remote package dependency")
        manifests[name] = PackageManifest(
            name=name,
            relative_path=relative,
            binary_targets=tuple(binary_targets),
            products=products,
            remote_dependency_locations=remote_dependency_locations,
        )
    return manifests


def local_manifest_relative_path(relative_reference: str) -> str:
    """Normalize an Xcode local-package path to its Package.swift path."""
    relative = Path(relative_reference)
    if relative.parts and relative.parts[0] == "ios":
        path = relative / "Package.swift"
    else:
        path = Path("ios") / relative / "Package.swift"
    return path.as_posix()


def package_manifest_names(root: Path) -> set[str]:
    """Return every local manifest name (kept as a small test seam)."""
    return set(package_manifests(root))


def xcode_package_graph(root: Path) -> XcodePackageGraph:
    """Read package references and products linked by the shipping app target."""
    project_relative = "ios/taption.xcodeproj/project.pbxproj"
    text = read_text(root, project_relative)
    local_references: dict[str, str] = {}
    local_reference_paths: set[str] = set()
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
        reference_id = match.group(1)
        normalized_relative = local_manifest_relative_path(relative)
        if (
            not relative
            or reference_id in local_references
            or normalized_relative in local_reference_paths
        ):
            raise ValueError(
                f"{project_relative}: duplicate or missing local package reference: "
                f"{relative!r}"
            )
        local_reference_paths.add(normalized_relative)
        local_references[reference_id] = relative

    remote_references: dict[str, str] = {}
    for match in re.finditer(
        r"(?m)^\s*([A-Za-z0-9]+) /\* XCRemoteSwiftPackageReference \"([^\"]+)\" \*/ = \{"
        r"(?P<body>.*?)^\s*\};",
        text,
        re.DOTALL,
    ):
        reference_id = match.group(1)
        location = require_match(
            match.group("body"),
            r"repositoryURL\s*=\s*\"([^\"]+)\";",
            f"{project_relative}:remote-package-reference",
        ).strip()
        if not location or reference_id in remote_references:
            raise ValueError(
                f"{project_relative}: duplicate or missing remote package reference: "
                f"{location!r}"
            )
        remote_references[reference_id] = location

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
        dependency_id = match.group(1)
        if dependency_id in product_dependencies:
            raise ValueError(
                f"{project_relative}: duplicate package product dependency: "
                f"{dependency_id}"
            )
        product_dependencies[dependency_id] = (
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
    linked_dependency_ids_raw = re.findall(
        r"([A-Za-z0-9]+)\s*/\*", linked_block.group("ids")
    )
    if len(linked_dependency_ids_raw) != len(set(linked_dependency_ids_raw)):
        raise ValueError(f"{project_relative}: duplicate linked package product")
    linked_dependency_ids = tuple(linked_dependency_ids_raw)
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
    if not all(
        isinstance(value, str) and value.strip()
        for value in (identifier, name, version, source_owner)
    ) or kind not in {"library", "package"} or scope not in {
        SHIPPING_SCOPE,
        BUILD_TEST_SCOPE,
    }:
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
    if manifest.name == "BOKKIBYOA" and manifest.relative_path == "ios/../../BOKKI BYOA/Package.swift":
        owner = str((package_root / "README.md").relative_to(root))
        text = (root / owner).read_text(encoding="utf-8")
        label = "로컬" if re.search(r"로컬\s+\d", text) else "운영"
        return require_match(text, label + r"\s+(\d+\.\d+\.\d+(?:-[a-z]+\.\d+)?)(?![\w.-])", owner), owner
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
    raw_identity = pin.get("identity")
    identity = raw_identity.strip().lower() if isinstance(raw_identity, str) else ""
    if not identity:
        raise ValueError("Package.resolved contains duplicate or missing identity: ''")
    state = pin.get("state")
    state = state if isinstance(state, dict) else {}
    raw_version = state.get("version")
    version = raw_version.strip() if isinstance(raw_version, str) else ""
    if not version:
        raise ValueError(
            f"Package.resolved pin {identity or '<missing>'} has no release version; "
            "revision-only pins are not valid catalog entries"
        )
    raw_location = pin.get("location")
    location = raw_location.strip() if isinstance(raw_location, str) else ""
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
    paths = re.findall(
        r"path\s*=\s*(ThirdParty/[^;\s]+\.xcframework);",
        text,
    )
    if len(set(paths)) != len(paths):
        raise ValueError("Xcode links duplicate third-party frameworks")
    return set(paths)


def native_provenance_paths(root: Path) -> tuple[Path, ...]:
    """Find repository-owned provenance documents for vendored runtimes."""
    candidates = {
        path
        for base in (root / "ios/ThirdParty", root / "ios/Taption", root / "ios/Packages")
        if base.exists()
        for path in base.rglob("*.md")
        if ("ThirdParty" in path.parts or "TaptionVADRuntime" in path.parts)
        and path.name in {"README.md", "SOURCE.md"}
    }
    return tuple(sorted(candidates))


def native_provenance_entries(root: Path, source: Path) -> list[dict[str, str]]:
    """Extract every pinned runtime from one standard provenance document."""
    relative = source.relative_to(root).as_posix()
    text = source.read_text(encoding="utf-8")
    pins: list[tuple[str, str]] = []

    # Multi-runtime provenance uses one bullet per component, for example
    # ``- libvpx `1.15.2` ``.  The name is deliberately constrained to the
    # portion before the version marker so unrelated URLs are not inventory.
    for match in re.finditer(r"(?m)^-\s+([^`:\n]+?)\s+`([^`]+)`", text):
        name = match.group(1).strip()
        version = match.group(2).strip()
        if (
            name
            and re.search(r"\d", version)
            and name.lower() not in {"upstream", "commit", "release archive"}
        ):
            pins.append((name, version))

    # Single-runtime README titles carry the component and version in the
    # heading, e.g. ``# dav1d 1.5.2 source ...``.
    heading = re.search(r"(?m)^#\s+(.+?)\s+([^\s]+)\s+source\b", text)
    if heading is not None and re.search(r"\d", heading.group(2)):
        pins.append((heading.group(1).strip(), heading.group(2).strip()))

    # The WebRTC provenance title is descriptive rather than a product name;
    # its repository-owned directory is the stable identity anchor.
    if not pins and re.search(r"(?m)^-\s+Pinned tag:\s+`([^`]+)`", text):
        pinned = require_match(text, r"^-\s+Pinned tag:\s+`([^`]+)`", relative)
        display_name = "WebRTC APM" if source.parent.name == "WebRTCAPM" else source.parent.name
        pins.append((display_name, pinned))

    # libfvad's describe string is its version owner and its directory is the
    # stable component name.
    if not pins and re.search(r"(?m)^-\s+Upstream describe:\s+`([^`]+)`", text):
        pins.append(
            (
                source.parent.name,
                require_match(text, r"^-\s+Upstream describe:\s+`([^`]+)`", relative),
            )
        )

    if not pins:
        raise ValueError(f"{relative}: native runtime has no version pin")

    return [
        entry(
            f"library-{slug(name)}",
            name,
            version,
            "library",
            relative,
        )
        for name, version in pins
    ]


def add_native_source_entries(root: Path) -> list[dict[str, str]]:
    """Read all independently pinned source/C runtimes shipped by the app."""
    entries: list[dict[str, str]] = []
    for source in native_provenance_paths(root):
        entries.extend(native_provenance_entries(root, source))
    return entries


def build_catalog(root: Path) -> dict[str, object]:
    manifests = package_manifests(root)
    graph = xcode_package_graph(root)
    manifests_by_path = {
        manifest.relative_path: manifest for manifest in manifests.values()
    }
    linked_local: dict[str, PackageManifest] = {}
    linked_remote: set[str] = set()
    linked_remote_locations: dict[str, str] = {}
    for dependency_id in graph.linked_dependency_ids:
        package_ref, product_name = graph.product_dependencies[dependency_id]
        if package_ref in graph.local_references:
            relative = graph.local_references[package_ref]
            manifest_path = local_manifest_relative_path(relative)
            manifest = manifests_by_path.get(manifest_path)
            if manifest is None:
                raise ValueError(f"{manifest_path}: local package manifest is not indexed")
            if manifest.name in NONSHIPPING_SOURCE_PACKAGES:
                raise ValueError(
                    f"{manifest.relative_path}: build/test-only package cannot be linked "
                    "by the shipping app"
                )
            if product_name not in manifest.products:
                raise ValueError(
                    f"{manifest.relative_path}: Xcode links missing product {product_name}"
                )
            linked_local[manifest.name] = manifest
        elif package_ref in graph.remote_references:
            location = graph.remote_references[package_ref]
            identity = Path(location.rstrip("/")).stem.lower()
            linked_remote.add(identity)
            previous = linked_remote_locations.get(identity)
            if previous is not None and previous != location:
                raise ValueError(
                    "Xcode links duplicate remote package identities with different "
                    f"locations: {identity}"
                )
            linked_remote_locations[identity] = location
        else:
            raise ValueError(f"Xcode product references unknown package {package_ref}")

    for manifest in linked_local.values():
        for location in manifest.remote_dependency_locations:
            identity = Path(location.rstrip("/")).stem.lower()
            linked_remote.add(identity)
            previous = linked_remote_locations.get(identity)
            if previous is not None and previous != location:
                raise ValueError(
                    "Shipping package graph contains duplicate remote package "
                    f"identities with different locations: {identity}"
                )
            linked_remote_locations[identity] = location

    referenced_local_paths = {
        local_manifest_relative_path(relative)
        for relative in graph.local_references.values()
    }
    missing_local_manifests = sorted(
        referenced_local_paths - set(manifests_by_path)
    )
    if missing_local_manifests:
        raise ValueError(
            "Xcode local package references are missing manifests: "
            f"{missing_local_manifests}"
        )
    unlinked_local = set(manifests) - set(linked_local)

    entries: list[dict[str, str]] = []
    for package_name, manifest in sorted(linked_local.items()):
        package_version_value, package_source_owner = package_version_info(root, manifest)
        entries.append(
            entry(
                package_name.lower(),
                package_name,
                package_version_value,
                "package",
                package_source_owner,
                SHIPPING_SCOPE,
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

    # Local manifests that are not linked by the app are tools/test fixtures,
    # not customer runtime dependencies.  They remain visible in the dedicated
    # nonshipping group so the inventory is complete.
    for package_name in sorted(unlinked_local):
        manifest = manifests[package_name]
        package_version_value, package_source_owner = package_version_info(root, manifest)
        entries.append(
            entry(
                package_name.lower(),
                package_name,
                package_version_value,
                "package",
                package_source_owner,
                BUILD_TEST_SCOPE,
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
                    BUILD_TEST_SCOPE,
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
    resolved_locations: dict[str, str] = {}
    for pin in sorted(
        pins,
        key=lambda item: (
            item.get("identity")
            if isinstance(item.get("identity"), str)
            else ""
        ),
    ):
        identity, dependency = resolved_package_entry(pin, linked_remote)
        if not identity or identity in resolved_identities:
            raise ValueError(
                "Package.resolved contains duplicate or missing identity: "
                f"{identity!r}"
            )
        resolved_identities.add(identity)
        resolved_locations[identity] = str(pin["location"]).strip()
        entries.append(dependency)

    # Reconcile every project remote reference. Transitive Package.resolved
    # pins remain build/test rows unless a shipping local package declares them.
    project_remote_identities: dict[str, str] = {}
    for location in graph.remote_references.values():
        identity = Path(location.rstrip("/")).stem.lower()
        previous = project_remote_identities.get(identity)
        if previous is not None and previous != location:
            raise ValueError(
                "Xcode remote package references contain duplicate identities: "
                f"{identity}"
            )
        project_remote_identities[identity] = location
    if len(project_remote_identities) != len(graph.remote_references):
        raise ValueError("Xcode remote package references contain duplicate identities")
    missing_project_pins = sorted(
        set(project_remote_identities) - resolved_identities
    )
    if missing_project_pins:
        raise ValueError(
            "Xcode remote package references are missing Package.resolved pins: "
            f"{missing_project_pins}"
        )
    stale_project_pins = sorted(
        identity
        for identity, location in project_remote_identities.items()
        if resolved_locations.get(identity) != location
    )
    if stale_project_pins:
        raise ValueError(
            "Xcode remote package locations disagree with Package.resolved: "
            f"{stale_project_pins}"
        )
    if not linked_remote.issubset(resolved_identities):
        missing = sorted(linked_remote - resolved_identities)
        raise ValueError(f"Xcode-linked remote packages are not pinned: {missing}")
    stale_shipping_pins = sorted(
        identity
        for identity, location in linked_remote_locations.items()
        if resolved_locations.get(identity) != location
    )
    if stale_shipping_pins:
        raise ValueError(
            "Shipping remote package locations disagree with Package.resolved: "
            f"{stale_shipping_pins}"
        )

    entries.extend(add_native_source_entries(root))
    linked_frameworks = linked_third_party_frameworks(root)
    known_frameworks = {
        "ThirdParty/WebRTCAPM/TaptionWebRTCAPM.xcframework": (
            "ios/ThirdParty/WebRTCAPM/SOURCE.md",
            r"^- Pinned tag: `([^`]+)`",
        )
    }
    for relative, (source, pattern) in known_frameworks.items():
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
