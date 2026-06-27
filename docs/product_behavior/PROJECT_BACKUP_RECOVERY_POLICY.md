# Project Backup And Recovery Policy

## Purpose

This document fixes the minimum backup and recovery policy for mobile
`.aissproj` editing. The goal is to protect the user's edited `final.srt`
without pretending the iPad/iPhone app can safely rewrite the whole desktop
project package in v1.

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
- Desktop lazy/hot-open may warn if cached subtitle rows are stale, as documented
  in `docs/quality_validation/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md`.
- STT reference track hashes must stay unchanged.
- Project JSON must remain byte-for-byte unchanged in mobile v1 unless a later
  action item explicitly implements full project JSON save.

## Automation Requirements

Before implementing the write-side backup code, add tests for:

- backup path generation under `자막백업/`
- backup creation before overwrite
- failed write restoring the backup
- backup failure falling back to SRT export
- STT reference files untouched after mobile save
- automation log fields using filenames only

## User-Facing Copy

Any user-visible strings for this policy must stay English. Recommended copy:

- `Project save failed. Export the current subtitles as a new SRT.`
- `Project backup failed. Export the current subtitles as a new SRT.`
- `Project subtitle backup restored.`

## Out Of Scope For V1

- Full `.aissproj` JSON rewriting
- Mobile-side numbered project JSON backups
- Mobile reconstruction of `final.srt` from STT1/STT2
- Automatic iCloud conflict resolution
- Video backup before future MOV export
