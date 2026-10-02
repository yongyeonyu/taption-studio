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

- QUE003C293 prior264 physical negative control: terminal queue Start disabled while Main All Start enabled; captured without pressing Start. Its command host exact1/1 passed,0 failed/skipped; this is not a product pass.
- Prior code fails duplicateConfirmationDisablesResumeWithoutChangingQueue() exact1/1. New source passes Coordinator30 and AutoCaptionCombinedQueuePipeline4 exact selectors,34 executed/passed,0 failed/skipped,missing0; min34 gate passed. Reports/QUE003C293/main-start-selector-readback.json.
- Current265 versionMatchesCurrentReleaseCheckpoint() exact1/1 passed,0 failed/skipped; min1/static version/document checks passed. Signed build, installed version/full SHA, both terminal actions and preservation readback remain separate delivery gates.
- Prior264 actual full SHA511ee324dcb3d8a27f3b18d8cd58bbc04511f55e/install and terminal Start disabled passed; queue JSON unchanged. Landscape/portrait collapsed queue chrome54pt matches transport chrome54pt (AX includes5pt outer padding per side). App font+5/rose-paper and blue four captures show44pt aligned actions/nonoverlap. OS Dynamic Type/all themes/scales remain OPEN.
- Prior264 Special left/right and transport top/bottom six captures do not overlap the queue. Fit zoom disables deletion; immediate8s restore enables editing. Later settings/rotation ended at Fit0%/read-only; zoom transition cause remains OPEN. Original theme/font/control placement and whole queue JSON preserved. Reports/QUE003C292/physical-264-move-zoom-verdict.json.

- QUE003C292 source regression: terminal-only paused/stopped cases fail on prior code; Coordinator suite29 exact selectors passed,0 failed/skipped after the fix, including both new regressions and failed-only retry/settings-generation preservation cases. Evidence:terminal-action-red/green.xcresult and terminal-action-selector-readback.json.
- Prior264 versionMatchesCurrentReleaseCheckpoint() exact1/1 passed,0 failed/skipped; static version/document checks and zero-execution gate passed. Build/signature/install/full installed SHA and terminal-button readback passed for264; they do not establish265 delivery.
- Prior263 cold restore: actual UI waits paused until explicit Resume, then active Pause/analyzing; Stop cleanup persists stopped. Original20 records remain identical. Recovery-test card moved/restored/removed without deleting media or completed outputs. Actual installed full SHA1da99c0501816697403efd6a8e5c121ff42dfc23 matched263. Its physical command runner exact1/1 passed and lock released.
- Prior263 actual0085 keyboard:10 scrubs retained keyboard498pt/editing1;10 open/close cycles had expected end states. One warning repeated5 times at a stable vertical viewport position; playback moved to a non-warning row. Rotation screenshots are observations, not a full layout/theme matrix. Human feel, marked range/caret and per-frame timing remain OPEN.
- Reuse prior26265 focused simulator and26357 Store/Coordinator selector passes where owners are unchanged. Current queue UI eligibility is covered by the new regression and separate264 physical readback.
- Actual262 LRF20 and failed-only retry finished17 captioned/3 app-reported no-speech/0 failed, with multiple settings generations. Successful18 records were unchanged by retry. Earlier cut-ON generic STT failures remain unexplained by a cut-OFF retry.
- Internal SRT20/MOV17 SHA/size, duration/source-timebase/frame presence and sampled Apple decoded alpha PASS. Strict cue boundaries14/17 PASS;7 missing samples across3 movies are identical adjacent text. Visible-change boundaries17/17 PASS under sparse VFR rendering. Raw evidence is retained; external destination/original bytes and listening remain OPEN.
- Actual Files duplicate cancel/exclude preserve20 records; include adds an independent item. Prior258 successful15 records matched the old evidence, but missing failed5 records' removal timing/owner remains unproved. The fresh20 run is a separate job.
- OPEN: actual paused/true cold recovery and same-process system expiration;20min Photos;0085 source listening;AUDI_A6/B-frame smart cut;Files/Photos destination bytes;independent originals;complete theme/font/layout/editing/caret;Debug/Release240Hz input and120Hz visible timing;whole-process peak memory/thermal;human quality/touch decisions.
- App Store state:265 not uploaded; no push or TestFlight delivery in this cycle.
