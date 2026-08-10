#!/usr/bin/env bash
set -euo pipefail

# Builds the v1.1 cut-analysis binary without altering the immutable v1.0
# runtime package. The source tag freezes library code; this distribution
# records and verifies the builder, manifest, contract and consumer separately.

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPOSITORY_ROOT="$(cd "$IOS_ROOT/.." && pwd)"
PACKAGE_ROOT="$IOS_ROOT/Packages/TaptionCutAnalysisKit"
LIBRARY_SOURCE_ROOT="$PACKAGE_ROOT/Sources/TaptionCutAnalysisKit"
LIBRARY_SOURCE_RELATIVE="ios/Packages/TaptionCutAnalysisKit/Sources/TaptionCutAnalysisKit"
PROFILE_RELATIVE="$LIBRARY_SOURCE_RELATIVE/Resources/default-cut-analysis-profile-v1.json"
PACKAGE_MANIFEST_RELATIVE="ios/Packages/TaptionCutAnalysisKit/Package.swift"
RUNTIME_MANIFEST_RELATIVE="ios/Packages/TaptionCutAnalysisRuntimeV1_1/Package.swift"
API_CONTRACT_RELATIVE="ios/Packages/TaptionCutAnalysisKit/API_CONTRACT.md"
BUILD_SCRIPT_RELATIVE="ios/Scripts/build_taption_cut_analysis_runtime_v1_1_xcframework.sh"
BINARY_CONSUMER_RELATIVE="ios/Packages/TaptionCutAnalysisKit/Tests/TaptionCutAnalysisKitBinaryConsumer/TaptionCutAnalysisKitBinaryConsumer.swift"
BASELINE_ARTIFACT="$IOS_ROOT/Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.xcframework"

MODULE_NAME="TaptionCutAnalysisKit"
CONTRACT_VERSION="1.1.0"
COMPATIBILITY_VERSION="1.0.0"
CONTRACT_TAG="cut-analysis-v$CONTRACT_VERSION"
OUTPUT_DIRECTORY="$IOS_ROOT/Packages/TaptionCutAnalysisRuntimeV1_1"
VERIFY_EXISTING=0
ACCURACY_EVIDENCE=""
TIMING_EVIDENCE=""

SOURCE_PATHS=()
SOURCE_FILES=()
SOURCE_REVISION=""
SOURCE_SET_SHA256=""
PROFILE_SHA256=""
POLICY_SHA256=""
PACKAGE_PROVENANCE_SHA256=""
ACCURACY_EVIDENCE_SHA256=""
TIMING_EVIDENCE_SHA256=""
PUBLISH_STARTED=0
PUBLISH_SUCCEEDED=0

usage() {
  cat <<'USAGE'
Usage: build_taption_cut_analysis_runtime_v1_1_xcframework.sh --accuracy-evidence JSON --timing-evidence JSON [--output DIRECTORY]
       build_taption_cut_analysis_runtime_v1_1_xcframework.sh [--output DIRECTORY] --verify-existing

Builds the annotated cut-analysis-v1.1.0 source as an arm64 iOS device,
arm64 iOS simulator and arm64 macOS XCFramework. It verifies the v1.0 public
interface, typechecks a public consumer against every slice and runs a macOS
v1.0-linked client with the replacement v1.1 binary.
USAGE
}

while (( $# > 0 )); do
  case "$1" in
    --output)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      OUTPUT_DIRECTORY="$2"
      shift 2
      ;;
    --verify-existing)
      VERIFY_EXISTING=1
      shift
      ;;
    --accuracy-evidence)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      ACCURACY_EVIDENCE="$2"
      shift 2
      ;;
    --timing-evidence)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      TIMING_EVIDENCE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
done

ARTIFACT_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.xcframework"
SOURCE_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.sources.sha256"
PROFILE_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.profile.sha256"
POLICY_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.distribution.sha256"
BINARY_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.binary.sha256"
METADATA_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.lock.plist"

POLICY_PATHS=(
  "$RUNTIME_MANIFEST_RELATIVE"
  "$API_CONTRACT_RELATIVE"
  "$BUILD_SCRIPT_RELATIVE"
  "$BINARY_CONSUMER_RELATIVE"
)

collect_source_paths() {
  local source_file relative_path tracked_paths current_paths
  SOURCE_PATHS=()
  SOURCE_FILES=()

  while IFS= read -r source_file; do
    relative_path="${source_file#"$REPOSITORY_ROOT/"}"
    SOURCE_PATHS+=("$relative_path")
    SOURCE_FILES+=("$source_file")
  done < <(find "$LIBRARY_SOURCE_ROOT" -type f -name '*.swift' -print | LC_ALL=C sort)

  (( ${#SOURCE_PATHS[@]} > 0 )) || {
    echo "TaptionCutAnalysisKit has no Swift library sources." >&2
    exit 1
  }
  tracked_paths="$(git -C "$REPOSITORY_ROOT" ls-files "$LIBRARY_SOURCE_RELATIVE" | awk '/\.swift$/' | LC_ALL=C sort)"
  current_paths="$(printf '%s\n' "${SOURCE_PATHS[@]}" | LC_ALL=C sort)"
  [[ "$tracked_paths" == "$current_paths" ]] || {
    echo "TaptionCutAnalysisKit source set differs from the tracked source set." >&2
    exit 1
  }
}

require_source_tag() {
  local tag_type
  tag_type="$(git -C "$REPOSITORY_ROOT" cat-file -t "refs/tags/$CONTRACT_TAG" 2>/dev/null || true)"
  [[ "$tag_type" == "tag" ]] || {
    echo "Missing annotated source tag: $CONTRACT_TAG" >&2
    exit 1
  }
  SOURCE_REVISION="$(git -C "$REPOSITORY_ROOT" rev-parse "refs/tags/$CONTRACT_TAG^{commit}")"
}

verify_source_file_at_tag() {
  local relative_path="$1"
  local tag_blob current_blob
  git -C "$REPOSITORY_ROOT" ls-files --error-unmatch "$relative_path" >/dev/null
  tag_blob="$(git -C "$REPOSITORY_ROOT" rev-parse "$SOURCE_REVISION:$relative_path" 2>/dev/null || true)"
  [[ -n "$tag_blob" ]] || {
    echo "Tagged source is missing: $relative_path" >&2
    exit 1
  }
  current_blob="$(git -C "$REPOSITORY_ROOT" hash-object "$REPOSITORY_ROOT/$relative_path")"
  [[ "$tag_blob" == "$current_blob" ]] || {
    echo "Current source differs from $CONTRACT_TAG: $relative_path" >&2
    exit 1
  }
}

verify_frozen_source() {
  local expected_paths tagged_paths relative_path
  expected_paths="$(printf '%s\n' "${SOURCE_PATHS[@]}" | LC_ALL=C sort)"
  tagged_paths="$(git -C "$REPOSITORY_ROOT" ls-tree -r --name-only "$SOURCE_REVISION" -- "$LIBRARY_SOURCE_RELATIVE" | awk '/\.swift$/' | LC_ALL=C sort)"
  [[ "$expected_paths" == "$tagged_paths" ]] || {
    echo "Tagged library source set differs from the current source set." >&2
    exit 1
  }
  for relative_path in "${SOURCE_PATHS[@]}" "$PACKAGE_MANIFEST_RELATIVE" "$PROFILE_RELATIVE"; do
    verify_source_file_at_tag "$relative_path"
  done
}

compute_hashes() {
  local source_lines policy_lines
  source_lines="$(cd "$REPOSITORY_ROOT" && shasum -a 256 "${SOURCE_PATHS[@]}")"
  SOURCE_SET_SHA256="$(printf '%s\n' "$source_lines" | shasum -a 256 | awk '{print $1}')"
  PROFILE_SHA256="$(shasum -a 256 "$REPOSITORY_ROOT/$PROFILE_RELATIVE" | awk '{print $1}')"
  policy_lines="$(cd "$REPOSITORY_ROOT" && shasum -a 256 "${POLICY_PATHS[@]}")"
  POLICY_SHA256="$(printf '%s\n' "$policy_lines" | shasum -a 256 | awk '{print $1}')"
  PACKAGE_PROVENANCE_SHA256="$(python3 - "$PACKAGE_ROOT" <<'PY'
import hashlib
import pathlib
import sys

root = pathlib.Path(sys.argv[1]).resolve()
files = [root / "Package.swift"]
files.extend(
    path for path in (root / "Sources").rglob("*")
    if path.is_file() and not path.is_symlink() and path.suffix.lower() in {".swift", ".json"}
)
digest = hashlib.sha256()
for path in sorted(files, key=lambda item: item.relative_to(root).as_posix()):
    digest.update(path.relative_to(root).as_posix().encode())
    digest.update(b"\0")
    with path.open("rb") as handle:
        while chunk := handle.read(1_048_576):
            digest.update(chunk)
    digest.update(b"\0")
print(digest.hexdigest())
PY
)"
}

validate_evidence() {
  [[ -f "$ACCURACY_EVIDENCE" ]] || { echo "Missing canonical accuracy evidence." >&2; exit 1; }
  [[ -f "$TIMING_EVIDENCE" ]] || { echo "Missing canonical timing evidence." >&2; exit 1; }
  python3 - "$ACCURACY_EVIDENCE" "$TIMING_EVIDENCE" "$PACKAGE_PROVENANCE_SHA256" <<'PY'
import json
import pathlib
import sys

accuracy_path, timing_path, expected_source = sys.argv[1:]
accuracy = json.loads(pathlib.Path(accuracy_path).read_text(encoding="utf-8"))
timing = json.loads(pathlib.Path(timing_path).read_text(encoding="utf-8"))

accuracy_summary = accuracy.get("summary", {})
for key in ("accuracy_pass", "detection_monotonic_pass", "plus_ten_63_of_63_extra_zero_pass"):
    if accuracy_summary.get(key) is not True:
        raise SystemExit(f"Canonical accuracy evidence failed: {key}")

timing_summary = timing.get("summary", {})
for key in (
    "timing_pass",
    "minus_ten_fastest_with_tolerance",
    "plus_ten_slowest_with_tolerance",
    "timing_minimum_repetitions_pass",
    "cold_timing_evidence_pass",
    "timing_linearity_pass",
    "endpoint_runtime_ratio_pass",
):
    if timing_summary.get(key) is not True:
        raise SystemExit(f"Canonical timing evidence failed: {key}")

for label, report in (("accuracy", accuracy), ("timing", timing)):
    observed = report.get("inputs", {}).get("provenance", {}).get("package_source_sha256")
    if observed != expected_source:
        raise SystemExit(f"{label} evidence source hash mismatch: {observed}")
PY
  ACCURACY_EVIDENCE_SHA256="$(shasum -a 256 "$ACCURACY_EVIDENCE" | awk '{print $1}')"
  TIMING_EVIDENCE_SHA256="$(shasum -a 256 "$TIMING_EVIDENCE" | awk '{print $1}')"
}

verify_slice() {
  local artifact_root="$1" slice_name="$2" module_triple="$3"
  local framework="$artifact_root/$slice_name/$MODULE_NAME.framework"
  local module_directory="$framework/Modules/$MODULE_NAME.swiftmodule"
  [[ -f "$framework/$MODULE_NAME" ]] || { echo "Missing binary slice: $slice_name" >&2; exit 1; }
  [[ -f "$module_directory/$module_triple.swiftinterface" ]] || { echo "Missing public interface: $slice_name" >&2; exit 1; }
  [[ -f "$module_directory/$module_triple.api.json" ]] || { echo "Missing API descriptor: $slice_name" >&2; exit 1; }
  plutil -lint "$framework/Info.plist" >/dev/null
  otool -L "$framework/$MODULE_NAME" | grep -F "compatibility version $COMPATIBILITY_VERSION" >/dev/null
  otool -L "$framework/$MODULE_NAME" | grep -F "current version $CONTRACT_VERSION" >/dev/null
}

verify_binary_consumer() {
  local sdk_name="$1" target="$2" framework_parent="$3" sdk_path
  sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"
  xcrun --sdk "$sdk_name" swiftc -typecheck -target "$target" -sdk "$sdk_path" \
    -F "$framework_parent" "$REPOSITORY_ROOT/$BINARY_CONSUMER_RELATIVE"
}

verify_public_interface_compatibility() {
  local temporary_directory sdk_path
  temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/TaptionCutAnalysisAPI.XXXXXX")"
  sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
  xcrun swift-api-digester \
    -dump-sdk -swift-only -avoid-location -avoid-tool-args \
    -module "$MODULE_NAME" -target arm64-apple-macos15.0 -sdk "$sdk_path" \
    -F "$BASELINE_ARTIFACT/macos-arm64" \
    -o "$temporary_directory/v1.0.json"
  xcrun swift-api-digester \
    -dump-sdk -swift-only -avoid-location -avoid-tool-args \
    -module "$MODULE_NAME" -target arm64-apple-macos15.0 -sdk "$sdk_path" \
    -F "$ARTIFACT_PATH/macos-arm64" \
    -o "$temporary_directory/v1.1.json"
  python3 - "$temporary_directory/v1.0.json" "$temporary_directory/v1.1.json" <<'PY'
import json
import pathlib
import sys

def public_signatures(path: str) -> set[tuple[object, ...]]:
    payload = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    signatures: set[tuple[object, ...]] = set()

    def visit(value: object, inherited_spi: bool = False) -> None:
        if isinstance(value, dict):
            is_spi = inherited_spi or bool(value.get("spi_group_names"))
            if (
                not is_spi
                and value.get("moduleName") == "TaptionCutAnalysisKit"
                and value.get("usr")
            ):
                signatures.add(
                    (
                        value.get("kind"),
                        value.get("declKind"),
                        value.get("usr"),
                        value.get("printedName"),
                        tuple(value.get("declAttributes", [])),
                    )
                )
            if not is_spi:
                for child in value.values():
                    visit(child, is_spi)
        elif isinstance(value, list):
            for child in value:
                visit(child, inherited_spi)

    visit(payload)
    return signatures

baseline = public_signatures(sys.argv[1])
candidate = public_signatures(sys.argv[2])
if baseline != candidate:
    removed = sorted(baseline - candidate)
    added = sorted(candidate - baseline)
    raise SystemExit(f"Public API mismatch; removed={removed[:5]} added={added[:5]}")
PY
  rm -rf "$temporary_directory"
}

verify_macos_abi_substitution() {
  local sdk_path temporary_directory
  sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
  temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/TaptionCutAnalysisABI.XXXXXX")"
  trap 'rm -rf "$temporary_directory"' RETURN
  cat > "$temporary_directory/main.swift" <<'SWIFT'
import TaptionCutAnalysisKit

let level = try CutAnalysisLevel(validating: 0)
precondition(level.rawValue == 0)
precondition(CutAnalysisLevel.allowedRange == -10...10)
print("TAPTION_CUT_ANALYSIS_ABI_OK")
SWIFT
  xcrun --sdk macosx swiftc \
    -target arm64-apple-macos15.0 \
    -sdk "$sdk_path" \
    -F "$BASELINE_ARTIFACT/macos-arm64" \
    -framework "$MODULE_NAME" \
    "$temporary_directory/main.swift" \
    -o "$temporary_directory/consumer"
  DYLD_FRAMEWORK_PATH="$ARTIFACT_PATH/macos-arm64" "$temporary_directory/consumer" \
    | grep -Fx TAPTION_CUT_ANALYSIS_ABI_OK >/dev/null
  rm -rf "$temporary_directory"
  trap - RETURN
}

read_metadata() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$METADATA_PATH"
}

verify_embedded_metadata() {
  local framework_info key expected observed
  for framework_info in \
    "$ARTIFACT_PATH/ios-arm64/$MODULE_NAME.framework/Info.plist" \
    "$ARTIFACT_PATH/ios-arm64-simulator/$MODULE_NAME.framework/Info.plist" \
    "$ARTIFACT_PATH/macos-arm64/$MODULE_NAME.framework/Info.plist"
  do
    while IFS=$'\t' read -r key expected; do
      observed="$(/usr/libexec/PlistBuddy -c "Print :$key" "$framework_info")"
      [[ "$observed" == "$expected" ]] || { echo "Embedded metadata mismatch: $key" >&2; exit 1; }
    done <<VALUES
TaptionCutAnalysisKitContractVersion	$CONTRACT_VERSION
TaptionCutAnalysisKitContractTag	$CONTRACT_TAG
TaptionCutAnalysisKitSourceRevision	$SOURCE_REVISION
TaptionCutAnalysisKitSourceSetSHA256	$SOURCE_SET_SHA256
TaptionCutAnalysisKitProfileSHA256	$PROFILE_SHA256
TaptionCutAnalysisKitDistributionPolicySHA256	$POLICY_SHA256
TaptionCutAnalysisKitPackageProvenanceSHA256	$(read_metadata PackageProvenanceSHA256)
TaptionCutAnalysisKitAccuracyEvidenceSHA256	$(read_metadata AccuracyEvidenceSHA256)
TaptionCutAnalysisKitTimingEvidenceSHA256	$(read_metadata TimingEvidenceSHA256)
VALUES
  done
}

verify_existing() {
  local locked_revision
  collect_source_paths
  require_source_tag
  verify_frozen_source
  compute_hashes
  [[ -d "$ARTIFACT_PATH" ]] || { echo "Missing v1.1 XCFramework." >&2; exit 1; }
  for lock in "$SOURCE_LOCK" "$PROFILE_LOCK" "$POLICY_LOCK" "$BINARY_LOCK" "$METADATA_PATH"; do
    [[ -f "$lock" ]] || { echo "Missing v1.1 lock: $lock" >&2; exit 1; }
  done
  locked_revision="$(read_metadata SourceRevision)"
  [[ "$locked_revision" == "$SOURCE_REVISION" ]] || { echo "Source revision metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata ContractVersion)" == "$CONTRACT_VERSION" ]] || { echo "Version metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata ContractTag)" == "$CONTRACT_TAG" ]] || { echo "Tag metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata SourceSetSHA256)" == "$SOURCE_SET_SHA256" ]] || { echo "Source hash metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata ProfileSHA256)" == "$PROFILE_SHA256" ]] || { echo "Profile hash metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata DistributionPolicySHA256)" == "$POLICY_SHA256" ]] || { echo "Distribution policy hash metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata PackageProvenanceSHA256)" == "$PACKAGE_PROVENANCE_SHA256" ]] || { echo "Package provenance hash metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata AccuracyEvidenceSHA256)" =~ ^[0-9a-f]{64}$ ]] || { echo "Accuracy evidence hash metadata is invalid." >&2; exit 1; }
  [[ "$(read_metadata TimingEvidenceSHA256)" =~ ^[0-9a-f]{64}$ ]] || { echo "Timing evidence hash metadata is invalid." >&2; exit 1; }
  (cd "$REPOSITORY_ROOT" && shasum -a 256 -c "$SOURCE_LOCK" && shasum -a 256 -c "$PROFILE_LOCK" && shasum -a 256 -c "$POLICY_LOCK")
  (cd "$OUTPUT_DIRECTORY" && shasum -a 256 -c "$(basename "$BINARY_LOCK")")
  verify_slice "$ARTIFACT_PATH" ios-arm64 arm64-apple-ios
  verify_slice "$ARTIFACT_PATH" ios-arm64-simulator arm64-apple-ios-simulator
  verify_slice "$ARTIFACT_PATH" macos-arm64 arm64-apple-macos
  verify_embedded_metadata
  verify_binary_consumer iphoneos arm64-apple-ios18.0 "$ARTIFACT_PATH/ios-arm64"
  verify_binary_consumer iphonesimulator arm64-apple-ios18.0-simulator "$ARTIFACT_PATH/ios-arm64-simulator"
  verify_binary_consumer macosx arm64-apple-macos15.0 "$ARTIFACT_PATH/macos-arm64"
  verify_public_interface_compatibility
  verify_macos_abi_substitution
  printf 'VERIFIED_XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
  printf 'CONTRACT_TAG=%s\n' "$CONTRACT_TAG"
  printf 'SOURCE_REVISION=%s\n' "$SOURCE_REVISION"
}

if (( VERIFY_EXISTING )); then
  verify_existing
  exit 0
fi

collect_source_paths
require_source_tag
verify_frozen_source
compute_hashes
validate_evidence
[[ -d "$BASELINE_ARTIFACT" ]] || { echo "Missing immutable v1.0 baseline XCFramework." >&2; exit 1; }

for output_path in "$ARTIFACT_PATH" "$SOURCE_LOCK" "$PROFILE_LOCK" "$POLICY_LOCK" "$BINARY_LOCK" "$METADATA_PATH"; do
  [[ ! -e "$output_path" ]] || { echo "Refusing to overwrite: $output_path" >&2; exit 1; }
done

mkdir -p "$OUTPUT_DIRECTORY"
source "$IOS_ROOT/Scripts/build_lock.sh"
taption_build_lock_acquire
SCRATCH_DIRECTORY="$(mktemp -d "$OUTPUT_DIRECTORY/.${MODULE_NAME}.v1_1.XXXXXX")"
SCRATCH_ARTIFACT="$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework"

cleanup() {
  local exit_code=$?
  if (( PUBLISH_STARTED && ! PUBLISH_SUCCEEDED )); then
    rm -rf "$ARTIFACT_PATH"
    rm -f "$SOURCE_LOCK" "$PROFILE_LOCK" "$POLICY_LOCK" "$BINARY_LOCK" "$METADATA_PATH"
  fi
  if [[ -n "${SCRATCH_DIRECTORY:-}" && -d "$SCRATCH_DIRECTORY" && "$SCRATCH_DIRECTORY" == "$OUTPUT_DIRECTORY/.${MODULE_NAME}.v1_1."* ]]; then
    rm -rf "$SCRATCH_DIRECTORY"
  fi
  taption_build_lock_release || true
  return "$exit_code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

create_info_plist() {
  local path="$1" platform="$2" minimum_os="$3"
  plutil -create xml1 "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string $MODULE_NAME" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.taption.cut-analysis-kit" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleName string $MODULE_NAME" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string FMWK" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $CONTRACT_VERSION" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string 1" "$path"
  /usr/libexec/PlistBuddy -c "Add :MinimumOSVersion string $minimum_os" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms array" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms:0 string $platform" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitContractVersion string $CONTRACT_VERSION" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitContractTag string $CONTRACT_TAG" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitSourceRevision string $SOURCE_REVISION" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitSourceSetSHA256 string $SOURCE_SET_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitProfileSHA256 string $PROFILE_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitDistributionPolicySHA256 string $POLICY_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitPackageProvenanceSHA256 string $PACKAGE_PROVENANCE_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitAccuracyEvidenceSHA256 string $ACCURACY_EVIDENCE_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitTimingEvidenceSHA256 string $TIMING_EVIDENCE_SHA256" "$path"
}

compile_slice() {
  local sdk_name="$1" target="$2" module_triple="$3" platform="$4" folder="$5" minimum_os="$6"
  local sdk_path slice_root framework module_directory
  sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"
  slice_root="$SCRATCH_DIRECTORY/$folder"
  framework="$slice_root/$MODULE_NAME.framework"
  module_directory="$framework/Modules/$MODULE_NAME.swiftmodule"
  mkdir -p "$module_directory"
  create_info_plist "$framework/Info.plist" "$platform" "$minimum_os"
  xcrun --sdk "$sdk_name" swiftc \
    -parse-as-library -target "$target" -sdk "$sdk_path" -language-mode 6 -O \
    -enable-library-evolution -emit-library -emit-module -module-name "$MODULE_NAME" \
    -emit-module-path "$module_directory/$module_triple.swiftmodule" \
    -emit-module-interface-path "$module_directory/$module_triple.swiftinterface" \
    -emit-api-descriptor-path "$module_directory/$module_triple.api.json" \
    -o "$framework/$MODULE_NAME" \
    -Xlinker -install_name -Xlinker "@rpath/$MODULE_NAME.framework/$MODULE_NAME" \
    -Xlinker -current_version -Xlinker "$CONTRACT_VERSION" \
    -Xlinker -compatibility_version -Xlinker "$COMPATIBILITY_VERSION" \
    "${SOURCE_FILES[@]}"
}

compile_slice iphoneos arm64-apple-ios18.0 arm64-apple-ios iPhoneOS ios-device 18.0
compile_slice iphonesimulator arm64-apple-ios18.0-simulator arm64-apple-ios-simulator iPhoneSimulator ios-simulator 18.0
compile_slice macosx arm64-apple-macos15.0 arm64-apple-macos MacOSX macos 15.0

xcodebuild -create-xcframework \
  -framework "$SCRATCH_DIRECTORY/ios-device/$MODULE_NAME.framework" \
  -framework "$SCRATCH_DIRECTORY/ios-simulator/$MODULE_NAME.framework" \
  -framework "$SCRATCH_DIRECTORY/macos/$MODULE_NAME.framework" \
  -output "$SCRATCH_ARTIFACT"

for output_path in "$ARTIFACT_PATH" "$SOURCE_LOCK" "$PROFILE_LOCK" "$POLICY_LOCK" "$BINARY_LOCK" "$METADATA_PATH"; do
  [[ ! -e "$output_path" ]] || { echo "Refusing to overwrite during publish: $output_path" >&2; exit 1; }
done

(cd "$REPOSITORY_ROOT" && shasum -a 256 "${SOURCE_PATHS[@]}") > "$SCRATCH_DIRECTORY/$(basename "$SOURCE_LOCK")"
(cd "$REPOSITORY_ROOT" && shasum -a 256 "$PROFILE_RELATIVE") > "$SCRATCH_DIRECTORY/$(basename "$PROFILE_LOCK")"
(cd "$REPOSITORY_ROOT" && shasum -a 256 "${POLICY_PATHS[@]}") > "$SCRATCH_DIRECTORY/$(basename "$POLICY_LOCK")"
(cd "$SCRATCH_DIRECTORY" && find "$MODULE_NAME.xcframework" -type f -print | LC_ALL=C sort | while IFS= read -r file; do shasum -a 256 "$file"; done) > "$SCRATCH_DIRECTORY/$(basename "$BINARY_LOCK")"

plutil -create xml1 "$SCRATCH_DIRECTORY/$(basename "$METADATA_PATH")"
metadata="$SCRATCH_DIRECTORY/$(basename "$METADATA_PATH")"
/usr/libexec/PlistBuddy -c "Add :ModuleName string $MODULE_NAME" "$metadata"
/usr/libexec/PlistBuddy -c "Add :ContractVersion string $CONTRACT_VERSION" "$metadata"
/usr/libexec/PlistBuddy -c "Add :CompatibilityVersion string $COMPATIBILITY_VERSION" "$metadata"
/usr/libexec/PlistBuddy -c "Add :ContractTag string $CONTRACT_TAG" "$metadata"
/usr/libexec/PlistBuddy -c "Add :SourceRevision string $SOURCE_REVISION" "$metadata"
/usr/libexec/PlistBuddy -c "Add :SourceSetSHA256 string $SOURCE_SET_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :ProfileSHA256 string $PROFILE_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :DistributionPolicySHA256 string $POLICY_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :PackageProvenanceSHA256 string $PACKAGE_PROVENANCE_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :AccuracyEvidenceSHA256 string $ACCURACY_EVIDENCE_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :TimingEvidenceSHA256 string $TIMING_EVIDENCE_SHA256" "$metadata"

PUBLISH_STARTED=1
mv "$SCRATCH_ARTIFACT" "$ARTIFACT_PATH"
mv "$SCRATCH_DIRECTORY/$(basename "$SOURCE_LOCK")" "$SOURCE_LOCK"
mv "$SCRATCH_DIRECTORY/$(basename "$PROFILE_LOCK")" "$PROFILE_LOCK"
mv "$SCRATCH_DIRECTORY/$(basename "$POLICY_LOCK")" "$POLICY_LOCK"
mv "$SCRATCH_DIRECTORY/$(basename "$BINARY_LOCK")" "$BINARY_LOCK"
mv "$metadata" "$METADATA_PATH"

verify_existing
PUBLISH_SUCCEEDED=1
printf 'XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
printf 'CONTRACT_TAG=%s\n' "$CONTRACT_TAG"
printf 'SOURCE_REVISION=%s\n' "$SOURCE_REVISION"
