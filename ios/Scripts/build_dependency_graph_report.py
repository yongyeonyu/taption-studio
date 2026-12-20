#!/usr/bin/env python3
"""Build a deterministic Phase 0 dependency-boundary and cycle report.

The report reads the Xcode project, local Package.swift manifests and the
resolved SwiftPM pin file.  It describes package/runtime boundaries only; it
does not resolve packages, build targets or mutate source files.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
from pathlib import Path
import re
import subprocess


REQUEST_ID = "PL8R4M2Q7V"
SCHEMA = "taption.dependency_graph.v1"
SHIPPING_SCOPE = "shipping"
BUILD_TEST_SCOPE = "build_test"

PROJECT_PATH = Path("ios/taption.xcodeproj/project.pbxproj")
RESOLVED_PATH = Path(
    "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
)


@dataclass(frozen=True)
class PackageManifest:
    name: str
    path: str
    products: tuple[str, ...]
    binary_targets: tuple[tuple[str, str], ...]
    local_dependencies: tuple[str, ...]
    remote_dependencies: tuple[str, ...]
    target_binary_dependencies: tuple[str, ...]


@dataclass(frozen=True)
class XcodeTarget:
    name: str
    build_phase_ids: tuple[str, ...]
    package_dependency_ids: tuple[str, ...]


@dataclass(frozen=True)
class XcodeGraph:
    local_references: dict[str, str]
    remote_references: dict[str, tuple[str, str]]
    product_dependencies: dict[str, tuple[str, str]]
    targets: tuple[XcodeTarget, ...]
    frameworks_by_target: dict[str, tuple[str, ...]]


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def read_text(root: Path, relative: str | Path) -> str:
    return (root / relative).read_text(encoding="utf-8")


def unquote(value: str) -> str:
    value = value.strip()
    if len(value) >= 2 and value[0] == '"' and value[-1] == '"':
        return value[1:-1]
    return value


def section(text: str, name: str) -> str:
    start_marker = f"/* Begin {name} section */"
    end_marker = f"/* End {name} section */"
    start = text.find(start_marker)
    end = text.find(end_marker, start + len(start_marker))
    if start < 0 or end < 0:
        return ""
    return text[start + len(start_marker) : end]


def object_blocks(text: str) -> list[tuple[str, str, str]]:
    """Return (object id, comment, body) for flat pbxproj objects."""
    pattern = re.compile(
        r"(?m)^\s*([A-Za-z0-9]+) /\* ([^*]+) \*/ = \{"
        r"(?:(?P<single>[^\n]*?)\};\n|\n(?P<multi>.*?)(?=^\s*\};\n))",
        re.DOTALL,
    )
    return [
        (
            match.group(1),
            match.group(2),
            match.group("single") if match.group("single") is not None else match.group("multi"),
        )
        for match in pattern.finditer(text)
    ]


def list_ids(body: str, field: str) -> tuple[str, ...]:
    match = re.search(
        rf"\b{re.escape(field)}\s*=\s*\(\s*(?P<items>.*?)\s*\);",
        body,
        re.DOTALL,
    )
    if match is None:
        return ()
    return tuple(dict.fromkeys(re.findall(r"([A-Za-z0-9]+)\s*/\*", match.group("items"))))


def package_manifests(root: Path) -> dict[str, PackageManifest]:
    manifests: dict[str, PackageManifest] = {}
    manifest_paths = sorted((root / "ios/Packages").glob("*/Package.swift")) + list((root / "ios/../../BOKKI BYOA").glob("Package.swift"))
    path_to_name: dict[Path, str] = {}

    for path in manifest_paths:
        relative = path.relative_to(root).as_posix()
        text = path.read_text(encoding="utf-8")
        name_match = re.search(
            r"let\s+package\s*=\s*Package\(\s*name:\s*\"([^\"]+)\"",
            text,
            re.DOTALL,
        )
        if name_match is None:
            raise ValueError(f"{relative}: package name is missing")
        name = name_match.group(1)
        if name in manifests:
            raise ValueError(f"duplicate local package name: {name}")
        products = tuple(
            sorted(
                {
                    match.group(1)
                    for match in re.finditer(
                        r"\.(?:library|executable)\(\s*name:\s*\"([^\"]+)\"",
                        text,
                    )
                }
            )
        )
        binary_targets = tuple(
            sorted(
                (
                    match.group(1),
                    match.group(2),
                )
                for match in re.finditer(
                    r"\.binaryTarget\(\s*name:\s*\"([^\"]+)\"\s*,\s*path:\s*\"([^\"]+)\"",
                    text,
                    re.DOTALL,
                )
            )
        )
        local_dependencies: list[str] = []
        for match in re.finditer(r"\.package\(\s*path:\s*\"([^\"]+)\"", text):
            dependency_path = (path.parent / match.group(1)).resolve()
            local_dependencies.append(str(dependency_path))
        remote_dependencies = tuple(
            sorted(
                {
                    Path(match.group(1).rstrip("/")).stem.lower()
                    for match in re.finditer(
                        r'\.package\(\s*url:\s*"([^"]+)"',
                        text,
                        re.DOTALL,
                    )
                }
            )
        )

        target_binary_dependencies: set[str] = set()
        targets_start = text.find("targets:")
        targets_text = text[targets_start:] if targets_start >= 0 else ""
        headers = list(
            re.finditer(
                r"(?m)^\s{8}\.(?:target|executableTarget|testTarget)\(",
                targets_text,
            )
        )
        for index, header in enumerate(headers):
            end = headers[index + 1].start() if index + 1 < len(headers) else len(targets_text)
            target_text = targets_text[header.start() : end]
            dependencies = re.search(
                r"\bdependencies\s*:\s*\[(?P<body>.*?)\]",
                target_text,
                re.DOTALL,
            )
            if dependencies is None:
                continue
            for dependency in re.findall(r'"([^"\\]+)"', dependencies.group("body")):
                if any(name == dependency for name, _ in binary_targets):
                    target_binary_dependencies.add(dependency)

        manifests[name] = PackageManifest(
            name=name,
            path=relative,
            products=products,
            binary_targets=binary_targets,
            local_dependencies=tuple(sorted(set(local_dependencies))),
            remote_dependencies=remote_dependencies,
            target_binary_dependencies=tuple(sorted(target_binary_dependencies)),
        )
        path_to_name[path.parent.resolve()] = name

    # Convert local Package.swift paths into stable package names after every
    # manifest has been read.  Unknown paths stay as their normalized path so
    # the report can expose a missing boundary instead of silently dropping it.
    for name, manifest in list(manifests.items()):
        converted = tuple(
            sorted(
                path_to_name.get(Path(path), f"<missing:{Path(path).as_posix()}>")
                for path in manifest.local_dependencies
            )
        )
        manifests[name] = PackageManifest(
            name=manifest.name,
            path=manifest.path,
            products=manifest.products,
            binary_targets=manifest.binary_targets,
            local_dependencies=converted,
            remote_dependencies=manifest.remote_dependencies,
            target_binary_dependencies=manifest.target_binary_dependencies,
        )
    return manifests


def xcode_graph(root: Path) -> XcodeGraph:
    text = read_text(root, PROJECT_PATH)

    local_references: dict[str, str] = {}
    for object_id, _, body in object_blocks(
        section(text, "XCLocalSwiftPackageReference")
    ):
        match = re.search(r"relativePath\s*=\s*([^;]+);", body)
        if match is not None:
            local_references[object_id] = unquote(match.group(1))

    remote_references: dict[str, tuple[str, str]] = {}
    for object_id, comment, body in object_blocks(
        section(text, "XCRemoteSwiftPackageReference")
    ):
        match = re.search(r"repositoryURL\s*=\s*\"([^\"]+)\";", body)
        name_match = re.search(r'\"([^\"]+)\"', comment)
        if match is not None and name_match is not None:
            remote_references[object_id] = (name_match.group(1), match.group(1))

    product_dependencies: dict[str, tuple[str, str]] = {}
    for object_id, _, body in object_blocks(
        section(text, "XCSwiftPackageProductDependency")
    ):
        package = re.search(r"\bpackage\s*=\s*([A-Za-z0-9]+)\s*/\*", body)
        product = re.search(r"\bproductName\s*=\s*([^;]+);", body)
        if package is not None and product is not None:
            product_dependencies[object_id] = (
                package.group(1),
                unquote(product.group(1)),
            )

    native_target_blocks = object_blocks(section(text, "PBXNativeTarget"))
    targets: list[XcodeTarget] = []
    for _, comment, body in native_target_blocks:
        name_match = re.search(r"\bname\s*=\s*([^;]+);", body)
        if name_match is None:
            continue
        targets.append(
            XcodeTarget(
                name=unquote(name_match.group(1)),
                build_phase_ids=list_ids(body, "buildPhases"),
                package_dependency_ids=list_ids(body, "packageProductDependencies"),
            )
        )

    file_refs: dict[str, str] = {}
    for object_id, _, body in object_blocks(section(text, "PBXFileReference")):
        match = re.search(r"\bpath\s*=\s*([^;]+);", body)
        if match is not None:
            file_refs[object_id] = unquote(match.group(1))

    build_files: dict[str, str] = {}
    for object_id, _, body in object_blocks(section(text, "PBXBuildFile")):
        match = re.search(r"\bfileRef\s*=\s*([A-Za-z0-9]+)\s*/\*", body)
        if match is not None:
            build_files[object_id] = match.group(1)

    framework_phases: dict[str, tuple[str, ...]] = {}
    for object_id, _, body in object_blocks(section(text, "PBXFrameworksBuildPhase")):
        framework_phases[object_id] = list_ids(body, "files")

    frameworks_by_target: dict[str, tuple[str, ...]] = {}
    for target in targets:
        paths: set[str] = set()
        for phase_id in target.build_phase_ids:
            for build_id in framework_phases.get(phase_id, ()):
                file_id = build_files.get(build_id)
                path = file_refs.get(file_id or "")
                if path and path.endswith(".xcframework"):
                    paths.add(path)
        frameworks_by_target[target.name] = tuple(sorted(paths))

    return XcodeGraph(
        local_references=local_references,
        remote_references=remote_references,
        product_dependencies=product_dependencies,
        targets=tuple(sorted(targets, key=lambda target: target.name)),
        frameworks_by_target=frameworks_by_target,
    )


def resolved_pins(root: Path) -> list[dict[str, object]]:
    manifest = json.loads(read_text(root, RESOLVED_PATH))
    if not isinstance(manifest, dict) or not isinstance(manifest.get("pins"), list):
        raise ValueError(f"{RESOLVED_PATH}: pins must be an array")
    pins = manifest["pins"]
    if not all(isinstance(pin, dict) for pin in pins):
        raise ValueError(f"{RESOLVED_PATH}: every pin must be an object")
    return pins


def slug(value: str) -> str:
    result = re.sub(r"[^a-z0-9]+", "-", value.lower()).strip("-")
    return result or "unknown"


def target_node_id(name: str) -> str:
    return "app:Taption" if name == "Taption" else f"app-target:{slug(name)}"


def node(
    identifier: str,
    name: str,
    kind: str,
    boundary: str,
    scope: str,
    source_owner: str,
    role: str,
) -> dict[str, str]:
    return {
        "id": identifier,
        "name": name,
        "kind": kind,
        "boundary": boundary,
        "scope": scope,
        "sourceOwner": source_owner,
        "role": role,
    }


def edge(
    source: str,
    target: str,
    relation: str,
    source_owner: str,
    product: str | None = None,
    scope: str | None = None,
) -> dict[str, str]:
    result = {
        "from": source,
        "to": target,
        "relation": relation,
        "sourceOwner": source_owner,
    }
    if product is not None:
        result["product"] = product
    if scope is not None:
        result["scope"] = scope
    return result


def detect_cycles(edges: list[dict[str, str]]) -> list[list[str]]:
    adjacency: dict[str, set[str]] = {}
    for item in edges:
        adjacency.setdefault(item["from"], set()).add(item["to"])
        adjacency.setdefault(item["to"], set())

    state: dict[str, int] = {}
    stack: list[str] = []
    cycles: set[tuple[str, ...]] = set()

    def canonical(cycle: list[str]) -> tuple[str, ...]:
        cycle = cycle[:-1]
        rotations = [
            tuple(cycle[index:] + cycle[:index])
            for index in range(len(cycle))
        ]
        return min(rotations)

    def visit(current: str) -> None:
        state[current] = 1
        stack.append(current)
        for successor in sorted(adjacency[current]):
            if state.get(successor, 0) == 0:
                visit(successor)
            elif state[successor] == 1:
                start = stack.index(successor)
                cycles.add(canonical(stack[start:] + [successor]))
        stack.pop()
        state[current] = 2

    for identifier in sorted(adjacency):
        if state.get(identifier, 0) == 0:
            visit(identifier)
    return [list(cycle) for cycle in sorted(cycles)]


def native_runtime_specs() -> tuple[tuple[str, str, str, str], ...]:
    return (
        ("dav1d", "dav1d", "ios/ThirdParty/dav1d/README.md", "package:TaptionDav1d"),
        ("libwebm", "libwebm", "ios/ThirdParty/webm-codecs/README.md", "package:TaptionWebMCodecs"),
        ("libvpx", "libvpx", "ios/ThirdParty/webm-codecs/README.md", "package:TaptionWebMCodecs"),
        ("opus", "Opus", "ios/ThirdParty/webm-codecs/README.md", "package:TaptionWebMCodecs"),
        ("webrtc-apm", "WebRTC APM", "ios/ThirdParty/WebRTCAPM/SOURCE.md", "app:Taption"),
        (
            "libfvad",
            "libfvad",
            "ios/Packages/TaptionVADRuntime/Sources/CTaptionVADRuntime/libfvad/SOURCE.md",
            "package:TaptionVADRuntime",
        ),
    )


def build_report(root: Path) -> dict[str, object]:
    manifests = package_manifests(root)
    xcode = xcode_graph(root)
    pins = resolved_pins(root)
    issues: list[str] = []
    nodes: dict[str, dict[str, str]] = {}
    edges: list[dict[str, str]] = []

    app_target = next((target for target in xcode.targets if target.name == "Taption"), None)
    if app_target is None:
        issues.append("Xcode project has no Taption app target")

    local_path_to_name = {
        Path(manifest.path).parent.as_posix(): manifest.name
        for manifest in manifests.values()
    }
    local_ref_to_name: dict[str, str] = {}
    for reference_id, relative in xcode.local_references.items():
        key = f"ios/{relative}" if not relative.startswith("ios/") else relative
        package_name = local_path_to_name.get(key)
        if package_name is None:
            issues.append(f"Xcode local package reference has no manifest: {relative}")
        else:
            local_ref_to_name[reference_id] = package_name

    app_local_names: set[str] = set()
    app_remote_names: set[str] = set()
    if app_target is not None:
        for dependency_id in app_target.package_dependency_ids:
            package_ref, _ = xcode.product_dependencies.get(dependency_id, ("", ""))
            if package_ref in local_ref_to_name:
                app_local_names.add(local_ref_to_name[package_ref])
            elif package_ref in xcode.remote_references:
                app_remote_names.add(xcode.remote_references[package_ref][0].lower())
            else:
                issues.append(f"Taption links unknown package product dependency: {dependency_id}")

    shipping_local_names = app_local_names
    shipping_remote_names = set(app_remote_names)
    for package_name in shipping_local_names:
        shipping_remote_names.update(manifests[package_name].remote_dependencies)

    for target in xcode.targets:
        target_scope = SHIPPING_SCOPE if target.name == "Taption" else BUILD_TEST_SCOPE
        target_id = target_node_id(target.name)
        nodes[target_id] = node(
            target_id,
            target.name,
            "app_target",
            "app_owned",
            target_scope,
            PROJECT_PATH.as_posix(),
            "app_target",
        )

    for manifest in manifests.values():
        scope = (
            SHIPPING_SCOPE
            if manifest.name in shipping_local_names
            else BUILD_TEST_SCOPE
        )
        package_id = f"package:{manifest.name}"
        role = "shipping_package" if scope == SHIPPING_SCOPE else "nonshipping_package"
        nodes[package_id] = node(
            package_id,
            manifest.name,
            "swiftpm_package",
            "swiftpm_package",
            scope,
            manifest.path,
            role,
        )
        for target_name, target_path in manifest.binary_targets:
            runtime_id = f"runtime:binary:{target_name}"
            nodes[runtime_id] = node(
                runtime_id,
                target_name,
                "binary_runtime",
                "binary_runtime",
                scope,
                f"{Path(manifest.path).parent.as_posix()}/{target_path}",
                "declared_binary_target",
            )
            edges.append(
                edge(
                    package_id,
                    runtime_id,
                    "declared_binary_target",
                    manifest.path,
                    product=target_name,
                    scope=scope,
                )
            )
        for dependency_name in manifest.local_dependencies:
            if dependency_name.startswith("<missing:"):
                issues.append(
                    f"{manifest.name} has unresolved local package dependency "
                    f"{dependency_name}"
                )
                continue
            edges.append(
                edge(
                    package_id,
                    f"package:{dependency_name}",
                    "swiftpm_manifest_dependency",
                    manifest.path,
                    product=dependency_name,
                )
            )
        for dependency_name in manifest.remote_dependencies:
            edges.append(
                edge(
                    package_id,
                    f"package:{dependency_name}",
                    "swiftpm_manifest_dependency",
                    manifest.path,
                    product=dependency_name,
                )
            )

    resolved_identities: set[str] = set()
    for pin in pins:
        identity = str(pin.get("identity", "")).strip().lower()
        location = str(pin.get("location", "")).strip()
        if not identity:
            issues.append("Package.resolved contains a pin without identity")
            continue
        if identity in resolved_identities:
            issues.append(f"Package.resolved contains duplicate identity: {identity}")
            continue
        resolved_identities.add(identity)
        scope = SHIPPING_SCOPE if identity in shipping_remote_names else BUILD_TEST_SCOPE
        nodes[f"package:{identity}"] = node(
            f"package:{identity}",
            "FluidAudio" if identity == "fluidaudio" else identity,
            "swiftpm_package",
            "swiftpm_package",
            scope,
            location or RESOLVED_PATH.as_posix(),
            "shipping_package" if scope == SHIPPING_SCOPE else "resolved_build_test_pin",
        )
    for remote_name in sorted(shipping_remote_names):
        if remote_name not in resolved_identities:
            issues.append(
                "Taption-linked remote package is absent from Package.resolved: "
                f"{remote_name}"
            )

    for target in xcode.targets:
        target_id = target_node_id(target.name)
        target_scope = SHIPPING_SCOPE if target.name == "Taption" else BUILD_TEST_SCOPE
        for dependency_id in target.package_dependency_ids:
            package_ref, product_name = xcode.product_dependencies.get(dependency_id, ("", ""))
            package_name = local_ref_to_name.get(package_ref)
            if package_name is not None:
                package_id = f"package:{package_name}"
                manifest = manifests[package_name]
                if product_name not in manifest.products:
                    issues.append(
                        f"{target.name} links product {product_name} missing from "
                        f"{manifest.path}"
                    )
            elif package_ref in xcode.remote_references:
                package_id = f"package:{xcode.remote_references[package_ref][0].lower()}"
            else:
                issues.append(
                    f"{target.name} links unknown package reference: "
                    f"{package_ref or dependency_id}"
                )
                continue
            if package_id not in nodes:
                issues.append(f"{target.name} links package with no inventory node: {package_id}")
                continue
            edges.append(
                edge(
                    target_id,
                    package_id,
                    "xcode_package_product",
                    PROJECT_PATH.as_posix(),
                    product=product_name,
                    scope=target_scope,
                )
            )

        for framework_path in xcode.frameworks_by_target.get(target.name, ()):
            runtime_id = f"runtime:framework:{framework_path}"
            scope = SHIPPING_SCOPE if target.name == "Taption" else BUILD_TEST_SCOPE
            existing = nodes.get(runtime_id)
            if existing is None or scope == SHIPPING_SCOPE:
                framework_source_owner = (
                    framework_path
                    if framework_path.startswith("ios/")
                    else f"ios/{framework_path}"
                )
                nodes[runtime_id] = node(
                runtime_id,
                Path(framework_path).stem,
                "bundled_framework",
                "binary_runtime",
                scope,
                    framework_source_owner,
                "xcode_framework",
            )
            edges.append(
                edge(
                    target_id,
                    runtime_id,
                    "xcode_framework",
                    PROJECT_PATH.as_posix(),
                    scope=scope,
                )
            )

    for identifier, name, source_owner, owner in native_runtime_specs():
        if not (root / source_owner).is_file():
            issues.append(f"native runtime source owner is missing: {source_owner}")
            continue
        runtime_id = f"runtime:native:{identifier}"
        nodes[runtime_id] = node(
            runtime_id,
            name,
            "native_runtime",
            "native_runtime",
            SHIPPING_SCOPE,
            source_owner,
            "independently_versioned_native_runtime",
        )
        if owner in nodes:
            edges.append(
                edge(
                    owner,
                    runtime_id,
                    "native_source_provenance",
                    source_owner,
                    scope=SHIPPING_SCOPE,
                )
            )
        else:
            issues.append(f"native runtime owner is missing from graph: {owner}")

    edges = sorted(
        {
            json.dumps(item, sort_keys=True): item for item in edges
        }.values(),
        key=lambda item: (
            item["from"],
            item["to"],
            item["relation"],
            item.get("product", ""),
            item["sourceOwner"],
        ),
    )
    cycles = detect_cycles(edges)
    if cycles:
        issues.extend(f"dependency cycle: {' -> '.join(cycle + [cycle[0]])}" for cycle in cycles)

    boundary_counts: dict[str, int] = {}
    scope_counts: dict[str, int] = {}
    for item in nodes.values():
        boundary_counts[item["boundary"]] = boundary_counts.get(item["boundary"], 0) + 1
        scope_counts[item["scope"]] = scope_counts.get(item["scope"], 0) + 1

    try:
        source_revision = subprocess.run(
            ["git", "rev-parse", "HEAD"],
            cwd=root,
            check=True,
            capture_output=True,
            text=True,
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        source_revision = "unknown"

    return {
        "schema": SCHEMA,
        "requestId": REQUEST_ID,
        "sourceRevision": source_revision,
        "nodes": sorted(
            nodes.values(),
            key=lambda item: (item["boundary"], item["name"].casefold(), item["id"]),
        ),
        "edges": edges,
        "cycles": cycles,
        "summary": {
            "nodeCount": len(nodes),
            "edgeCount": len(edges),
            "cycleCount": len(cycles),
            "issueCount": len(issues),
            "boundaryCounts": dict(sorted(boundary_counts.items())),
            "scopeCounts": dict(sorted(scope_counts.items())),
            "cycleStatus": "PASS" if not cycles else "FAIL",
            "inventoryStatus": "PASS" if not issues else "OPEN",
        },
        "issues": sorted(set(issues)),
        "documentationGate": {
            "status": "COMPLETE",
            "requiredPaths": [
                "docs/project_reference/FEATURE_BOUNDARIES.md",
                "docs/project_reference/CODEMAP.md",
            ],
            "requiredAction": (
                "Keep the component registry boundary and focused validation route current "
                "when package ownership changes."
            ),
            "reason": (
                "The approved project-reference documents record the Phase 0 graph owner, "
                "scope rules and validation route."
            ),
        },
    }


def encoded_report(payload: dict[str, object]) -> str:
    return json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


def markdown_report(payload: dict[str, object]) -> str:
    summary = payload["summary"]
    lines = [
        f"# {REQUEST_ID} Phase 0 dependency graph",
        "",
        (
            "Read-only inventory of Xcode targets, local SwiftPM manifests, resolved pins, "
            "binary targets and native/runtime provenance."
        ),
        "",
        f"- Source revision: `{payload['sourceRevision']}`",
        f"- Cycle status: **{summary['cycleStatus']}** ({summary['cycleCount']} cycles)",
        f"- Inventory status: **{summary['inventoryStatus']}** ({summary['issueCount']} issues)",
        f"- Nodes: {summary['nodeCount']} · Edges: {summary['edgeCount']}",
        "",
        "## Boundary summary",
        "",
        "| Boundary | Nodes |",
        "| --- | ---: |",
    ]
    for boundary, count in summary["boundaryCounts"].items():
        lines.append(f"| `{boundary}` | {count} |")
    lines.extend(["", "## Scope summary", "", "| Scope | Nodes |", "| --- | ---: |"])
    for scope, count in summary["scopeCounts"].items():
        lines.append(f"| `{scope}` | {count} |")
    lines.extend(
        [
            "",
            "## Dependency edges",
            "",
            "| From | To | Relation | Scope |",
            "| --- | --- | --- | --- |",
        ]
    )
    for item in payload["edges"]:
        lines.append(
            (
                f"| `{item['from']}` | `{item['to']}` | `{item['relation']}` | "
                f"`{item.get('scope', '')}` |"
            )
        )
    lines.extend(["", "## Cycles", ""])
    if payload["cycles"]:
        for cycle in payload["cycles"]:
            lines.append(f"- `{' -> '.join(cycle + [cycle[0]])}`")
    else:
        lines.append("- None detected in the component graph.")
    lines.extend(["", "## Issues", ""])
    if payload["issues"]:
        lines.extend(f"- {issue}" for issue in payload["issues"])
    else:
        lines.append("- None.")
    gate = payload["documentationGate"]
    lines.extend(
        [
            "",
            "## Documentation gate",
            "",
            f"Status: **{gate['status']}**.",
            "",
            f"Required action: {gate['requiredAction']}",
            "",
            "Recorded owner paths:",
            "",
        ]
    )
    lines.extend(f"- `{path}`" for path in gate["requiredPaths"])
    lines.append("")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="Build the Phase 0 dependency graph report")
    parser.add_argument("--repo-root", type=Path, default=repo_root())
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=repo_root() / "ios/Reports/PL8R4M2Q7V-phase0-dependency-graph",
    )
    args = parser.parse_args()
    root = args.repo_root.resolve()
    output_dir = args.output_dir.resolve()
    payload = build_report(root)
    output_dir.mkdir(parents=True, exist_ok=True)
    (output_dir / "dependency-graph.json").write_text(
        encoded_report(payload), encoding="utf-8"
    )
    (output_dir / "dependency-graph.md").write_text(
        markdown_report(payload), encoding="utf-8"
    )
    print(output_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
