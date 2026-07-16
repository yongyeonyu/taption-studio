# RELEASE v01.02.92

Release app version: `01.02.92`
Document version: `01.02.92-ios`
App build number: `324`

Status: `SETTINGS_DISPLAY_CRASH_HOTFIX` / `NOT_UPLOADED`

## Changes

- Fixes the physical-iPad crash when opening Settings and selecting Display.
- Removes the duplicated waveform slider result-builder tree identified by the
  latest `EXC_BAD_ACCESS (SIGSEGV)` stack and reuses the already stable shared
  settings slider row.
- Keeps the waveform floor and height values, ranges, steps, labels,
  accessibility identifiers, and update behavior unchanged.
- Retains the smaller Display sections and type-erased Accent Theme picker from
  the diagnostic `01.02.91 (323)` candidate.
- Retains the environment-gated forced settings category used for direct
  connected-device runtime proof.
- Carries 01.02.90 phase6 owner-batch changes.

## Validation

- `git diff --check`: PASS
- `Scripts/validate_version.sh`: PASS (`01.02.92`)
- Generic iOS build: PASS
- Connected iPad install/readback: PASS (`01.02.92 (324)`)
- Forced physical-iPad Display presentation: `2/2 PASS`
- Taption process remained alive after both presentations.
- System crash-log inventory remained unchanged after both presentations; the
  newest Taption crash remains the pre-fix `03:18:41` report from build `323`.
