# RELEASE v01.01.92

Release app version: `01.01.92`
Document version: `01.01.92-ios`
App build number: `224`

## Scope

- When a video-only project is saved, creates exactly one blank subtitle from video start to video end and selects it in the current editor after a successful save.
- Stores a fresh unedited single video through the equivalent single-asset FCPXML spine so the full-duration blank title reopens as one row instead of being split into duplicate pieces.
- Preserves explicit clip spines for trimmed and genuinely multiclip projects.
- Applies each resolved precision cut to the NLE timeline immediately, so completed clips appear while later cut windows are still being analyzed; final completion remains a duplicate-safe reconciliation pass.
- Carries the `VAD`, `Clip Analysis`, and `Auto Caption` ` + ` display-title combinations proven in `01.01.90 (222)`.

## Validation

- Connected-iPad focused product logic: `3/3 PASS` for one-row video-only project round trip, unchanged public empty-caption rejection, and one-boundary-at-a-time clip publication with duplicate-safe replay. One additional source-reading test was correctly excluded from product status because a physical iPad cannot read its Mac source path.
- Connected-iPad Video Analysis plan: `passed`, failures `0`; both `+10` runs emitted `11/11` `clip_analysis_boundary_applied_progressively` events before scan completion, every event had `split_applied=true`, and the displayed clip count advanced `2 → 12`.
- Continued-analysis display titles: inherited focused connected-iPad `2/2 PASS` from `01.01.90 (222)`.
- Debug generic iOS build: PASS (`ios/Reports/Logs/progressive-cut-debug-224.log`).
- Release generic iOS build: PASS (`ios/Reports/Logs/progressive-cut-release-224.log`).
- Installed metadata: `01.01.92 (224)` on connected iPad; final normal-app launch PASS (`ios/Reports/Logs/progressive-cut-final-launch-224.log`).
- Evidence: `docs/validation_evidence/progressive_cut_application_20260713.md`.
