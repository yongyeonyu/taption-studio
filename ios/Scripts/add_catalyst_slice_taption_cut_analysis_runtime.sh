#!/usr/bin/env bash
set -euo pipefail

# Adds an arm64 Mac Catalyst slice to the sealed TaptionCutAnalysisKit.xcframework.
#
# The slice is compiled from the locked sources with the flags of the sealed
# build and carries the embedded metadata of the sealed iOS slice. The three
# existing slices are copied, not rebuilt, and compared file by file before the
# artifact is replaced; only the XCFramework Info.plist and the new slice enter
# the binary lock as changes. The sealed build script is not modified because
# its hash is part of the distribution policy embedded in every slice.
#
# A Catalyst app embeds and signs the framework as a macOS bundle, so this slice
# uses the versioned (Versions/A) layout.

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPOSITORY_ROOT="$(cd "$IOS_ROOT/.." && pwd)"
MODULE_NAME="TaptionCutAnalysisKit"
OUTPUT_DIRECTORY="$IOS_ROOT/Packages/TaptionCutAnalysisRuntime"
ARTIFACT_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.xcframework"
SOURCE_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.sources.sha256"
BINARY_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.binary.sha256"
METADATA_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.lock.plist"
SLICE="ios-arm64-maccatalyst"
TARGET_TRIPLE="arm64-apple-ios18.0-macabi"
MODULE_TRIPLE="arm64-apple-ios-macabi"
EXISTING_SLICES=(ios-arm64 ios-arm64-simulator macos-arm64)

[[ -d "$ARTIFACT_PATH" && -f "$SOURCE_LOCK" && -f "$BINARY_LOCK" && -f "$METADATA_PATH" ]] || {
  echo "Missing sealed cut-analysis runtime or its locks." >&2
  exit 1
}
[[ ! -e "$ARTIFACT_PATH/$SLICE" ]] || {
  echo "The sealed cut-analysis runtime already has a Catalyst slice." >&2
  exit 1
}

# The sealed state must be intact before anything is added to it.
( cd "$REPOSITORY_ROOT" && shasum -a 256 -c "$SOURCE_LOCK" >/dev/null )
( cd "$OUTPUT_DIRECTORY" && shasum -a 256 -c "$(basename "$BINARY_LOCK")" >/dev/null )

CONTRACT_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :ContractVersion' "$METADATA_PATH")"
COMPATIBILITY_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CompatibilityVersion' "$METADATA_PATH")"
SOURCE_FILES=()
while IFS= read -r relative_path; do
  SOURCE_FILES+=("$REPOSITORY_ROOT/$relative_path")
done < <(awk '{ print $2 }' "$SOURCE_LOCK")

SCRATCH_DIRECTORY="$(mktemp -d "${TMPDIR:-/tmp}/${MODULE_NAME}.catalyst.XXXXXX")"
source "$IOS_ROOT/Scripts/build_lock.sh"
cleanup() {
  local exit_code=$?
  rm -rf "$SCRATCH_DIRECTORY" || true
  taption_build_lock_release || true
  return "$exit_code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

framework_path="$SCRATCH_DIRECTORY/catalyst/$MODULE_NAME.framework"
version_root="$framework_path/Versions/A"
module_dir="$version_root/Modules/$MODULE_NAME.swiftmodule"
info_plist="$version_root/Resources/Info.plist"
mkdir -p "$module_dir" "$version_root/Resources"

# Same embedded metadata as the sealed iOS slice; only the platform differs.
cp "$ARTIFACT_PATH/ios-arm64/$MODULE_NAME.framework/Info.plist" "$info_plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleSupportedPlatforms:0 MacOSX" "$info_plist"

sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
xcrun --sdk macosx swiftc \
  -parse-as-library -target "$TARGET_TRIPLE" -sdk "$sdk_path" -language-mode 6 -O \
  -debug-prefix-map "$REPOSITORY_ROOT=." -file-prefix-map "$REPOSITORY_ROOT=." \
  -enable-library-evolution -emit-library -emit-module -module-name "$MODULE_NAME" \
  -emit-module-path "$module_dir/$MODULE_TRIPLE.swiftmodule" \
  -emit-module-interface-path "$module_dir/$MODULE_TRIPLE.swiftinterface" \
  -emit-api-descriptor-path "$module_dir/$MODULE_TRIPLE.api.json" \
  -o "$version_root/$MODULE_NAME" \
  -Xlinker -install_name -Xlinker "@rpath/$MODULE_NAME.framework/Versions/A/$MODULE_NAME" \
  -Xlinker -current_version -Xlinker "$CONTRACT_VERSION" \
  -Xlinker -compatibility_version -Xlinker "$COMPATIBILITY_VERSION" \
  "${SOURCE_FILES[@]}"
python3 - "$module_dir/$MODULE_TRIPLE.api.json" "$REPOSITORY_ROOT/" <<'PY'
import pathlib
import sys

descriptor = pathlib.Path(sys.argv[1])
payload = descriptor.read_text(encoding="utf-8")
descriptor.write_text(payload.replace(sys.argv[2], "taption-source-root/"), encoding="utf-8")
PY

ln -s A "$framework_path/Versions/Current"
ln -s "Versions/Current/$MODULE_NAME" "$framework_path/$MODULE_NAME"
ln -s Versions/Current/Modules "$framework_path/Modules"
ln -s Versions/Current/Resources "$framework_path/Resources"

framework_arguments=()
for slice in "${EXISTING_SLICES[@]}"; do
  mkdir -p "$SCRATCH_DIRECTORY/$slice"
  cp -R "$ARTIFACT_PATH/$slice/$MODULE_NAME.framework" "$SCRATCH_DIRECTORY/$slice/"
  framework_arguments+=(-framework "$SCRATCH_DIRECTORY/$slice/$MODULE_NAME.framework")
done

taption_build_lock_acquire
xcodebuild -create-xcframework \
  "${framework_arguments[@]}" \
  -framework "$framework_path" \
  -output "$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework"

for slice in "${EXISTING_SLICES[@]}"; do
  diff -r "$ARTIFACT_PATH/$slice" "$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework/$slice"
done
[[ -d "$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework/$SLICE/$MODULE_NAME.framework" ]] || {
  echo "Missing Catalyst framework slice." >&2
  exit 1
}

rm -rf "$ARTIFACT_PATH"
cp -R "$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework" "$ARTIFACT_PATH"
(
  cd "$OUTPUT_DIRECTORY"
  find "$MODULE_NAME.xcframework" -type f -print \
    | LC_ALL=C sort \
    | while IFS= read -r artifact_file; do
        shasum -a 256 "$artifact_file"
      done
) > "$BINARY_LOCK"

printf 'XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
printf 'ADDED_SLICE=%s\n' "$SLICE"
printf 'CONTRACT_VERSION=%s\n' "$CONTRACT_VERSION"
