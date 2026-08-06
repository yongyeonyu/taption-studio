#!/bin/sh
set -eu

repo_root="${SRCROOT}/.."
output_path="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/TaptionBuildProvenance.plist"

if ! commit_sha="$(git -C "${repo_root}" rev-parse HEAD)"; then
    echo "error: Taption build provenance requires a Git checkout" >&2
    exit 1
fi

short_sha="$(git -C "${repo_root}" rev-parse --short=12 HEAD)"
source_date="$(git -C "${repo_root}" show -s --format=%cs HEAD)"
branch_name="$(git -C "${repo_root}" symbolic-ref --quiet --short HEAD || true)"
if [ -z "${branch_name}" ]; then
    branch_name="detached"
fi
if [ -n "$(git -C "${repo_root}" status --porcelain --untracked-files=no)" ]; then
    commit_sha="${commit_sha}-dirty"
    short_sha="${short_sha}-dirty"
fi
build_tag="${branch_name}@${short_sha}"

mkdir -p "$(dirname "${output_path}")"
/usr/bin/plutil -create xml1 "${output_path}"
/usr/bin/plutil -insert commit_sha -string "${commit_sha}" "${output_path}"
/usr/bin/plutil -insert build_tag -string "${build_tag}" "${output_path}"
/usr/bin/plutil -insert source_date -string "${source_date}" "${output_path}"
