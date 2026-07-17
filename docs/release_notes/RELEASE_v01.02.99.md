# RELEASE v01.02.99

Release app version: `01.02.99`
Document version: `01.02.99-ios`
App build number: `331`

Status: `BASELINE_PUSH_CANDIDATE` / `NOT_UPLOADED`

## Source scope

- Canonical base: `main` at `f5dd0d50a`.
- Includes the current dirty global-canvas scrub cleanup that conditionally
  releases a committed `.globalCanvas` navigation focus.
- Includes documentation-only migration of KPD communication to explicit
  repository-script one-shot requests.
- Does not merge or promote the separate `kpd-small-first` branch.

## Validation

- `Scripts/validate_version.sh`: PASS.
- `git diff --check`: PASS.
- Generic iOS build: PASS (`ios/Reports/Logs/v331-baseline-generic-build.log`).
- Simulator `EditorCanvasPopupKeyboardCleanupSourceTests`: `15/15 PASS` by
  xcresult (`Test-Taption-2026.07.17_15-03-50-+0900.xcresult`).
- v331 source build/install was not repeated in this baseline closeout; the
  connected iPad still contains the superseded `01.03.00 (332)` candidate.
- Owner-visible global-canvas behavior confirmation remains separate.
