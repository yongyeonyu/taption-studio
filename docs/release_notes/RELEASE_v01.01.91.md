# RELEASE v01.01.91

Release app version: `01.01.91`
Document version: `01.01.91-ios`
App build number: `223`

## Scope

- When a loaded video has no subtitle rows, Save creates one blank subtitle spanning `0` to the full video duration and persists it in the Taption FCPXML project.
- Keeps the public standalone Final Cut export contract unchanged: that export still rejects an empty caption set.
- The project writes the media clip spine, the full-duration blank title, an empty `.srt`, and a `.taption.json` sidecar with subtitle count `1`, so reopening restores one editable blank caption across the full video.
- Carries the `01.01.90 (222)` background component title presentation (`VAD`, `Clip Analysis`, `Auto Caption`, joined with ` + `).

## Validation

- Video-only project writer round trip and unchanged public empty-caption rejection: pending focused connected-iPad test.
- Generic builds, installed metadata, and launch: pending.
