# RELEASE v00.00.03

Release date: 2026-06-02
Phase: IOS_EDITOR_RELEASE_v00_00_03
Base branch: `pr-upstream-upgrade`
Immediately previous release: `v00.00.02`
Release app version: `00.00.03`
Document version: `00.00.03-ios`
TestFlight build number: `2`

## Summary

v00.00.03 is the current release checkpoint for the connected-device validated
Taption iPad editor worktree on `pr-upstream-upgrade`.

## Highlights

- Keeps the current Pad/Phone split UI, orientation policy, premium/ad flow,
  and export/render follow-up batch on the `00.00.03` release line.
- Aligns app-visible version surfaces with the Xcode bundle version so Help and
  launch logs no longer lag behind the shipping build metadata.
- Adds release validation that now fails if the matching release note file or
  its app/build version lines drift away from the project version settings.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build`
- `Scripts/install_connected_device.sh`

## Remaining Risk

- This checkpoint keeps the current live queue open; release metadata is now
  aligned, but queue items listed in `ACTION_ITEMS.md` still need their own
  owner-file fixes and focused proof before a broader release closure.
