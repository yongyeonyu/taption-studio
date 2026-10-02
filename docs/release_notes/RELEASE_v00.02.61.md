# Taption 00.02.61 (265)

- Release app version: `00.02.61`
- Document version: `00.02.61-ios`
- App build number: `265`
- Delivery request: `ALL002E290` / `QUE003C293`; local main commit and iPad development install. Help, iPhone, push and TestFlight are deferred.
- Source: frozen candidate SHA recorded before device build in `ios/Reports/QUE003C293/candidate-source.json`.

## Changes

- Main Auto Caption All Start uses the queue Start/Resume predicate. Pending duplicate confirmation, import, stop cleanup or foreground-open transition blocks resume. Ineligible execution returns before keyboard/clip/settings changes.

- Start/resume require an eligible unfinished queue item. Failed-only retry remains independent. An ineligible start exits before settings or checkpoint metadata can change.
- Removing the last pending card disables start/resume while retaining completed records and output reservations. Adding an eligible item restores the action.
- Includes prior current-main settings freeze, revision-safe output delivery, shared file-menu style and explicit cold-restoration Resume changes.
- No original media, public API, native-project format or speech/render engine change.

## Evidence status

- Source regressions: Coordinator30/AutoCaptionCombinedQueuePipeline4 exact selectors34 executed/passed,0 failed/skipped/missing; prior-code duplicate-resume regression exact1 fails. Checkpoint versionMatchesCurrentReleaseCheckpoint() exact1/1 passed; min34/min1/static version/document checks passed.
- Candidate273276da7d3101a136da1d3e405f5a573bbd5dda built from clean main by canonical Xcode27 wrapper, signed and installed as00.02.61(265). Expanded Swift5/Lifetimes/sandbox bypass/regex flags verified. Actual UI full SHA matched at r2 start and end; final apps.bundleVersion265/builtByDeveloper and launch readback passed. Reports/QUE003C293/delivery-verdict.json.
- Reused runner r1 wrongly reinstalled260 from DependentProductPaths. Its host exact1/1 PASS is candidate admission FAIL and excluded from product evidence. Corrected r2 uses canonical265 in both app paths, unchanged260 command host, exact RemoteControlUITests/testRemoteControlSession() executed1/passed1/failed0/skipped0; quit/lock release confirmed.
- Prior layout-only/main-start-before runs originally labelled264 lack same-run actual SHA admission. Their observations and failed zoom-restoration assertion remain archived; install alone does not attribute them to264. Actual prior264 installed/source-identity evidence remains separate. Current judgments use actual265 r2.
- Actual265 terminal queue Start disabled/Resume absent and Main All Start disabled. Original20 full records unchanged across install/UI:17 completed/3 app-reported noSpeech/0 failed,6 visible/14 archived. Engines completed on262; this is265 preservation, not a fresh20 engine run.
- Completed0085 reopened with actual video1280x720/29.97fps/9:20 and waveform53769peaks/8levels. Actual265 Korean/app font+5 with rose-paper/blue in four orientation/theme combinations has44pt aligned actions/nonoverlap. Large-font collapsed chrome54pt matches transport54pt; AX64 includes5pt outer padding per side. Narrow action row horizontally scrolls. OS Dynamic Type/all themes/scales/reading quality remain OPEN.
- Actual265 settings open/dismiss/save, rotations, font/theme changes and transport top/bottom/Special left/right all preserve50% editable zoom and queue/control nonoverlap. Original blue/font−2/top/right restored. Earlier unversioned0% cause remains unproved. Native Files/folder/Photos opened/cancelled without selection; screenshot coordinates do not prove complete native AX/VoiceOver.
- Prior263 cold launch stayed paused until explicit Resume, then active Pause/analyzing; Stop retained original records. Actual paused/true cold record and same-process expiration remain OPEN. Keyboard10 scrubs/open-close cycles and one warning5 stable repeats passed; marked range/merge/caret/human feel/long-warning matrix remain OPEN.
- Reuse valid unchanged processing-owner evidence: actual262 LRF20/multiple settings generations finished17/3/0 after failed-only retry. Cut-ON generic STT failures are not resolved by a cut-OFF retry. Internal SRT20/MOV17 hash/size/duration/source timebase/frame presence and sampled decoded alpha passed. Sparse VFR visible-change boundaries17/17 pass; strict boundaries14/17 pass,7 intermediate boundaries hold identical adjacent text. Current265 did not recopy all retained output bytes.
- OPEN: selected20min Photos and source0085/noSpeech listening;AUDI_A6/reference SRT/B-frame smart cut;external Files/Photos bytes/independent originals;single-versus-queue;actual expiry/background export recovery;remaining UI/editing combinations;Debug/Release240Hz input and120Hz display;peak memory/thermal;human quality/touch decisions. See temp.md/test.md.
- App Store state:265 not uploaded. Help,iPhone,push and TestFlight are deferred in this cycle.
