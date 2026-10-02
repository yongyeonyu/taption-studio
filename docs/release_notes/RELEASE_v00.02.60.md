# Taption 00.02.60 (264)

- Release app version: `00.02.60`
- Document version: `00.02.60-ios`
- App build number: `264`
- Delivery request: `ALL002E290` / `QUE003C292`; local main commit and iPad development install. Help, iPhone, push and TestFlight are deferred.
- Source: frozen candidate SHA recorded before device build in `ios/Reports/QUE003C292/candidate-source.json`.

## Changes

- Start/resume require an eligible unfinished queue item. Failed-only retry remains independent. An ineligible start exits before settings or checkpoint metadata can change.
- Removing the last pending card disables start/resume while retaining completed records and output reservations. Adding an eligible item restores the action.
- Includes prior current-main settings freeze, revision-safe output delivery, shared file-menu style and explicit cold-restoration Resume changes.
- No original media, public API, native-project format or speech/render engine change.

## Evidence status

- QUE003C292 source regression: terminal-only paused/stopped cases fail on prior code; Coordinator suite29 exact selectors passed,0 failed/skipped after the fix, including both new regressions and failed-only retry/settings-generation preservation cases. Evidence:terminal-action-red/green.xcresult and terminal-action-selector-readback.json.
- Current264 versionMatchesCurrentReleaseCheckpoint() exact1/1 passed,0 failed/skipped; static version/document checks and zero-execution gate passed. Build/signature/install/full installed SHA and terminal-button readback remain separate delivery gates.
- Prior263 cold restore: actual UI waits paused until explicit Resume, then active Pause/analyzing; Stop cleanup persists stopped. Original20 records remain identical. Recovery-test card moved/restored/removed without deleting media or completed outputs. Actual installed full SHA1da99c0501816697403efd6a8e5c121ff42dfc23 matched263. Its physical command runner exact1/1 passed and lock released.
- Prior263 actual0085 keyboard:10 scrubs retained keyboard498pt/editing1;10 open/close cycles had expected end states. One warning repeated5 times at a stable vertical viewport position; playback moved to a non-warning row. Rotation screenshots are observations, not a full layout/theme matrix. Human feel, marked range/caret and per-frame timing remain OPEN.
- Reuse prior26265 focused simulator and26357 Store/Coordinator selector passes where owners are unchanged. Current queue UI eligibility is covered by the new regression and separate264 physical readback.
- Actual262 LRF20 and failed-only retry finished17 captioned/3 app-reported no-speech/0 failed, with multiple settings generations. Successful18 records were unchanged by retry. Earlier cut-ON generic STT failures remain unexplained by a cut-OFF retry.
- Internal SRT20/MOV17 SHA/size, duration/source-timebase/frame presence and sampled Apple decoded alpha PASS. Strict cue boundaries14/17 PASS;7 missing samples across3 movies are identical adjacent text. Visible-change boundaries17/17 PASS under sparse VFR rendering. Raw evidence is retained; external destination/original bytes and listening remain OPEN.
- Actual Files duplicate cancel/exclude preserve20 records; include adds an independent item. Prior258 successful15 records matched the old evidence, but missing failed5 records' removal timing/owner remains unproved. The fresh20 run is a separate job.
- OPEN: actual paused/true cold recovery and same-process system expiration;20min Photos;0085 source listening;AUDI_A6/B-frame smart cut;Files/Photos destination bytes;independent originals;complete theme/font/layout/editing/caret;Debug/Release240Hz input and120Hz visible timing;whole-process peak memory/thermal;human quality/touch decisions.
- App Store state:264 not uploaded; no push or TestFlight delivery in this cycle.
