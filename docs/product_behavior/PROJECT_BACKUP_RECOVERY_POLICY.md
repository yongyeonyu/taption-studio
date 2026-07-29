# Project Backup And Recovery Policy

> **Scope note (2026-07-30 audit).** This policy covers **imported desktop
> `.aissproj` sessions only**. It is not the policy for Taption's own projects:
> `LocalAISSProjectStore.managedProjectExtensions == ["fcpxml"]`
> (`ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift:112`), with the
> code comment "FCPXML is the sole managed project format. Legacy `.aissproj`
> files are intentionally neither listed nor opened." A native project is
> `<name>.fcpxml` plus a sibling `<name>.assets/` tree
> (`taption-project.json`, `manifest.json`, `project-settings.json`, waveform/VAD
> and frame sidecars) written by `TaptionFCPXMLProjectWriter.swift`; there is no
> `.taptionproj` package today, and the native backup story is **not** documented
> here.
>
> Implementation owner for everything below:
> `ios/Taption/Core/Common/Project/AISSProjectFinalTrackSaver.swift`.

## Purpose

This document fixes the minimum backup and recovery policy for mobile
`.aissproj` editing. The goal is to protect the user's edited `final.srt`
without pretending the iPad/iPhone app can safely rewrite the whole desktop
project package.

## Desktop Reference

Desktop AI Subtitle Studio already uses two separate backup ideas:

- Project JSON backups are moved under `projects/프로젝트백업/`, keeping the active
  project filename as the latest file.
- Subtitle backups are copied under `자막백업/` before risky save, export, restart,
  or regeneration flows.
- Desktop project saves can preserve STT reference tracks by saving with
  `rewrite_stt_reference_tracks=False`.
- Desktop empty-save recovery can restore external subtitle assets, but that
  behavior depends on desktop project ownership and local folder access.

Mobile keeps the same safety intent, but narrows the write surface for iOS.

## Mobile V1 Scope

Mobile v1 treats a desktop `.aissproj` session as:

- editable track: `final.srt`
- read-only reference tracks: `stt1.srt`, `stt2.srt`, and other STT references
- read-only project JSON: `.aissproj`
- read-only media files unless the user explicitly exports a new video later

When the user taps `Save` from an imported `.aissproj` session, mobile writes
only the editable `final.srt`. It must not rewrite the project JSON or STT
reference tracks in v1.

## Backup Rules

Before mobile overwrites `final.srt`, it must create a sibling backup when the
file is writable:

```text
<project folder>/자막백업/final_YYYYMMDD_HHMMSS.srt
```

Verified 2026-07-30 against `AISSProjectFinalTrackSaver`:

- `backupDirectoryName = "자막백업"` (`:37`).
- The stem is the track filename's stem, not the literal `final`, and the
  extension is inherited from the track (defaulting to `srt`) — for `final.srt`
  this yields the name above (`backupURL(...)`, `:70-108`).
- On a name collision the saver appends a zero-padded `_001`, `_002`… counter
  rather than overwriting. Pinned by
  `ios/TaptionTests/Core/AISSProjectReaderTests.swift:267-268`
  (`final_20260726_020304.srt` → `final_20260726_020304_001.srt`).
- The project folder is resolved from the `.aissproj` URL, or inferred from a
  `…​.assets/subtitles/` layout when no project URL is available
  (`projectFolderURL(...)`, `:50-67`).

Rules:

- Create the backup from the current on-disk `final.srt` before writing the new
  edited SRT.
- If the backup folder cannot be created because iOS security-scoped access is
  unavailable, cancel the direct project save and fall back to normal SRT export.
- Do not create backups for `stt1.srt` or `stt2.srt` because mobile must not
  write those files.
- Do not create numbered `.aissproj` JSON backups in mobile v1 because the app
  does not own the full desktop project JSON save path.
- Keep backup filenames timestamped and never overwrite an existing backup.
- Log backup creation with short filenames only, never full private paths.

## Recovery Rules

Recovery is intentionally conservative:

1. If `final.srt` write fails after the backup succeeds, restore the backup over
   `final.srt` when the file is still writable.
2. If restore also fails, keep the backup file and show an English status telling
   the user to export the current subtitles as a separate SRT.
3. If imported `.aissproj` references are missing, keep parsed in-memory subtitles
   editable and route `Save` to SRT export instead of project write.
4. If `final.srt` is empty but STT reference tracks exist, do not rebuild final
   from STT automatically in mobile v1. Ask the user to reopen the desktop
   project or import a valid SRT.
5. If `final.srt` is empty and no edited subtitles are loaded, block direct save
   and show the normal empty-subtitle status.

## Desktop Compatibility Gate

After a mobile project save:

- Desktop eager reopen must load the updated `final.srt`.
- Desktop lazy/hot-open may warn if cached subtitle rows are stale; validate
  that behavior using `docs/quality_validation/VALIDATION.md`.
- STT reference track hashes must stay unchanged.
- Project JSON must remain byte-for-byte unchanged in mobile v1 unless a later
  action item explicitly implements full project JSON save.

## Automation Coverage

The write-side backup code is implemented, and the following are covered by
tests (verified 2026-07-29):

- backup path generation under `자막백업/`, including the collision counter —
  `ios/TaptionTests/Core/AISSProjectReaderTests.swift:245-268`
- backup creation before overwrite — `AISSProjectReaderTests.swift:204-216`,
  `ios/TaptionTests/UI/ContentViewModelTests+SaveExport.swift:52-59`
- failed write restoring the backup, and the recovery-action mapping —
  `AISSProjectReaderTests.swift:283-334`
- backup failure falling back to SRT export — same block
  (`recoveryAction(for:) == .fallbackToSRTExport`)
- automation log fields using filenames only —
  `ContentViewModelTests+SaveExport.swift:64-69` asserts `backup_filename`
  contains no `/`
- ⚠️ 미확인: an explicit "STT reference files untouched after mobile save"
  assertion was not located. `saveFinalTrack(preserving:)` takes the reference
  tracks and only reports `referenceTrackCount`
  (`AISSProjectFinalTrackSaver.swift:142, 203`), so the no-write property is
  structural rather than test-pinned.

## User-Facing Copy

Any user-visible strings for this policy must stay English. Shipping copy,
verified 2026-07-30 in `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`:

- `Project save failed. Export the current subtitles as a new SRT.`
  (`projectSubtitleSaveFailedExportMessage`, `:973`)
- `Project backup failed. Export the current subtitles as a new SRT.`
  (`projectSubtitleBackupFailedMessage`, `:967`)
- `Project subtitle backup restored.`
  (`projectSubtitleBackupRestoredMessage`, `:970`)

All three are wired through `AISSProjectFinalTrackSaveError.errorDescription`
(`AISSProjectFinalTrackSaver.swift:9-20`).

## Out Of Scope For V1

- Full `.aissproj` JSON rewriting
- Mobile-side numbered project JSON backups
- Mobile reconstruction of `final.srt` from STT1/STT2
- Automatic iCloud conflict resolution
- Video backup before future MOV export
