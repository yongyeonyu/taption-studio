# Taption 00.02.82 (286)

- Release app version: `00.02.82`
- Document version: `00.02.82-ios`
- App build number: `286`
- Requests: `QUE005F331`, `QUE005V329`, `QUE005F330`.
- Intended delivery: local iPad development validation. New TestFlight delivery is outside this cycle.

## Changes

- Configure queue picker starting directory, selection mode and accessibility identity once at creation. SwiftUI updates retain native browsing and selection, refreshing only delegate callbacks.
- Refresh pick/cancel handlers without replaying initialization. Add focused checks for navigation preservation, current callbacks and file/folder initial configurations.
- Original media, retained queue results and native project formats are preserved.

## Evidence status

- Pre-cut generic iOS app/test compilation passed with Xcode27 Swift5/Lifetimes/sandbox/regex/index compatibility flags; executed tests0. Scope/source hashes and log: `ios/Reports/QUE005F331/`.
- Prior285 physical-r4 exact RemoteControl selector executed1/passed1/failed0/skipped0. Actual stopped-queue Cancel/cold restore and menu-unlock observations are recorded separately in test.md. The two selected SD LRF files were cleared before native Open, so real two-input admission was not completed. Files/app directory-content discrepancies remain a physical gate.
- Prior SD `.dat` ready reference with zero metadata remains a separate investigation; this lifecycle patch does not establish its cause or a media-content filtering repair.
- This new286 source has not yet executed focused physical tests or installed/read back as a normal development candidate. These gates remain OPEN until their exact artifacts are checked.
- Required focused selectors: BatchCaptionQueuePickerViewTests/updatesPreserveBrowsedDirectoryAndSelectionMode(), updatesUseLatestPickAndCancelCallbacks(), fileAndFolderPickersHaveSeparateInitialConfiguration(), and TaptionTests/versionMatchesCurrentReleaseCheckpoint().
- Required physical observation: native Files/Studio same-directory comparison, search/view/rotation stability, two real SD inputs and any extension/duplicate choice, actual valid media identity, no automatic processing, repeated Cancel and cold restore. Preserve original78 records/completed results. Do not start the entire queue.
- Existing real recognition/export, remaining menu interiors, original/output byte hashes, owner touch/listening, long Photos and resource/frame-budget gates remain OPEN. iPhone11 stays deferred.
