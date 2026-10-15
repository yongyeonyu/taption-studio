# Imported AISS project backup and recovery contract

This policy applies only to imported desktop `.aissproj` sessions.
`AISSProjectFinalTrackSaver.swift` is the implementation owner.

FINALiER-native projects use `.fcpxml` plus the sibling `.assets/` tree and are
outside this document. There is no native `.taptionproj` package contract.

Project sharing currently uses one compressed `.taptionarchive` transport file.
It contains the original `.fcpxml` bytes and generated sibling assets, but it is
not a canonical native-project package and does not reserve the future
`.taptionproj` format. Import validates the archive before copying a new managed
project.

## Write boundary

For an imported `.aissproj` session:

- `final.srt` is editable;
- `stt1.srt`, `stt2.srt` and other STT references are read-only;
- `.aissproj` project JSON is read-only;
- source media is read-only unless the user explicitly exports new media.

Save writes only the edited `final.srt`. It never rewrites project JSON,
reference subtitles or source media.

## Backup

Before overwriting a writable `final.srt`, create:

```text
<project folder>/자막백업/final_YYYYMMDD_HHMMSS.srt
```

The actual stem and extension follow the edited track filename. A collision
adds `_001`, `_002` and so on without overwriting an existing backup.

The project folder comes from the `.aissproj` URL or the recognized
`.assets/subtitles/` layout.

- Copy the current on-disk track before writing edited content.
- If security-scoped access or backup creation fails, cancel direct project save
  and route to normal SRT export.
- Never create STT-reference or `.aissproj` JSON backups from mobile.
- Log short filenames only, never full private paths.

## Recovery

1. If the new track write fails after backup, restore the backup when possible.
2. If restoration fails, retain the backup and direct the user to export a new
   SRT.
3. If imported project references are missing, keep parsed in-memory subtitles
   editable and route Save to SRT export.
4. Never rebuild an empty `final.srt` automatically from STT reference tracks.
5. If there is no edited subtitle content, block direct save with the standard
   empty-subtitle status.

## Compatibility

After mobile save:

- desktop eager reopen loads the updated `final.srt`;
- STT reference hashes remain unchanged;
- project JSON remains byte-for-byte unchanged;
- any lazy/hot-open cache warning is classified separately from save
  correctness.

## User-facing copy

Shipping status text remains English and is owned by the matching localization
resource:

- `Project save failed. Export the current subtitles as a new SRT.`
- `Project backup failed. Export the current subtitles as a new SRT.`
- `Project subtitle backup restored.`

## Required proof

Focused tests must cover:

- backup path and collision numbering;
- backup-before-overwrite ordering;
- failed-write restoration;
- backup-failure SRT fallback;
- filename-only logging;
- no writes to STT reference tracks or project JSON.

Desktop compatibility requires a representative imported project and exact
before/after hashes.

## Out of scope

- full `.aissproj` JSON rewriting;
- mobile project-JSON backups;
- reconstruction of `final.srt` from STT references;
- automatic iCloud conflict resolution;
- source-video backup.
