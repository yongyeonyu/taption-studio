# Taption 01.03.99 (431)

- Release app version: `01.03.99`
- Document version: `01.03.99-ios`
- App build number: `431`
- Bundle identifier: `com.taption.app`

## Scope

- rev431 atomic G — app-container Documents media relocation and playback
  recovery, landed on top of the `01.03.98 (430)` reopen integration. A single,
  bounded, fail-closed step: when a project reopens after an app reinstall (which
  mints a fresh iOS Data-container UUID), stale absolute
  `…/Containers/Data/Application/<OLD-UUID>/Documents/<relative>` media paths are
  relocated onto the current container's Documents file so the video plays again,
  while every non-relocatable source is left untouched.

## Changes

- **Shared, fail-closed relocator.** `ProjectBrowserVideoPathResolver`
  `relocatedApplicationContainerDocumentsPath(...)` maps a stale app-container
  `/Documents/` absolute path to the current container's Documents file by its
  Documents-relative tail, returning it only when that exact file exists now. It is
  the single resolver reused by BOTH the project-browser poster path (existing
  `accessibleVideoPath`) and the new project-open playback recovery. It fails
  closed (no relocation) for every other input: Library/Caches (no `/Documents/`
  under the container UUID), Photos (`ph://`, not a file path), external / iCloud /
  Files-provider paths (no `/Containers/Data/Application/` marker), ambiguous or
  nested container shapes, `../` escapes out of Documents, and absent targets.
- **Coherent primary + clip healing on project open.** `applyOpenedFCPXMLProject`
  now heals the whole clip array through
  `healingStaleApplicationContainerDocumentsClips` before deriving the primary
  media and building the player. Each unique source is resolved exactly once and
  EVERY clip sharing it — plus the primary media derived from `clips.first` — is
  rewritten to the SAME relocated URL, so a same-source split stays one coherent
  single-source identity for the direct-source playback route. The pure heal core
  is `nonisolated` and device-free testable.
- **No behavior change when nothing is stale.** A source that still resolves as
  stored, or that cannot be safely relocated, is left exactly as-is; healing only
  ever swaps an unreadable stale URL for an equivalent readable current one. No
  subtitle text/timing, frame sidecar, cut boundary, or lineage token is touched.

## Verification

- `Scripts/validate_version.sh`: PASS (`01.03.99`), with source/pbxproj/test
  checkpoint consistency verified statically (AppVersion, 8× MARKETING_VERSION, 8×
  CURRENT_PROJECT_VERSION, `versionMatchesCurrentReleaseCheckpoint` literals, and
  `git diff --check`).
- Focused `ProjectBrowserAutomationFixtureTests`: the existing browser/poster
  coverage plus three added rev431 tests — the positive relocation, the
  fail-closed matrix (Library/Caches/external/ambiguous/escape/absent), and a
  314-clip coherent heal proving resolve-once-per-unique-source and that all
  same-source clips (and the primary) heal to the same relocated URL with lineage
  preserved.
- Physical gates remain OPEN: no device install, TestFlight, or physical PASS
  claim in this build. Real-device reinstall-then-reopen playback-recovery proof
  stays owner/Dex-owned.
