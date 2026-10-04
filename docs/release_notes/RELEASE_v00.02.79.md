# Taption 00.02.79 (283)

- Release app version: `00.02.79`
- Document version: `00.02.79-ios`
- App build number: `283`
- Request: `QUE005C324` / `QUE004C309` / `ALL005E320`.
- Candidate source: exact clean commit recorded before the canonical development build in `ios/Reports/QUE005C324/`.

## Changes

- Cancel dismisses the floating Batch Caption Queue panel in its input callback and revokes the active execution. Retain source references, projects, checkpoints and completed outputs.
- Keep panel visibility separate from retained queue data. A dismissed queue no longer routes main Auto Caption actions into the queue. Explicit import, group reopen or admitted execution displays the panel again; a late group-open completion cannot undo cancellation.
- Include the previously verified project-title and Correction Notes action fixes. Prior physical evidence remains attached to its recorded sources, not relabeled as this candidate.

## Evidence status

- Pre-cut Xcode27 device build-for-testing passed. Focused cancellation/recovery tests executed7/passed7/failed0/skipped0 with exact selectors and zero-execution gate in `ios/Reports/QUE005C324/r2/`. First attempt was5/6; group-reopen test incorrectly passed a folder instead of its collection.json manifest. Corrected that test precondition and retained its failed xcresult.
- NOT_RUN at cut: candidate canonical build/signing, install/launch, physical Help version/full-SHA readback and actual panel cancellation/reopen. Track each separately in `ios/Reports/QUE005C324/`.
- OPEN: parent queue/external storage/cold recovery gates, owner touch/listening, original21 camera MP4, AUDI_A6, long Photos and external-editor roundtrip materials. TestFlight remains held until required original-media and owner gates pass.
- iPhone11 is deferred by the owner. iPhone18 candidate282 home-menu/version proof is preserved separately; current changed panel behavior on iPhone18 is unproved.
- Help physical handshake passed1/1 in HLP005F323; actual retained capture orientation/action-only delivery remains OPEN.
- NOT_RUN: archive/export/upload/ASC/Internal/TestFlight283. No App Store submission.
