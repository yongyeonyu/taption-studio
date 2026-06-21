# 2026-06-22 release 01.00.14 project-management closeout

## User request

- Review the current project-save/menu work with Jammini.
- Apply review fixes.
- Clean developer docs.
- Commit and push to GitHub `main`.
- Release `01.00.14` and upload build `49` to TestFlight.

## Scope

1. Keep the new `Project` menu entry for opening `.aissproj` files.
2. Save managed Taption project files under the app sandbox `Documents/project/`.
3. Merge files found in that project folder into Recent Projects on launch.
4. Preserve Photos-backed media references through `photo_library_identifier` and `ph://`.
5. Keep existing SRT `Save As` / export paths available while the normal Save action records the managed project snapshot.
6. Bump release version to `01.00.14` and TestFlight build number to `49`.

## Jammini review

- `review_project_save_load_release_01_00_14_20260622.md` was recovered.
- Accepted fix:
  - Harden `RecentProjectStore.mergeManagedProjects` against duplicate stored ids.
- Reviewed but not changed:
  - Save creating a managed local project is intentional for this request.
  - TestFlight `VALID` will be documented only as upload/package proof, not behavior proof.

## Validation gates

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- Focused simulator tests:
  - `TaptionTests/TaptionTests`
  - `TaptionTests/LocalAISSProjectStoreTests`
  - `TaptionTests/RecentProjectStoreTests`
  - focused project/import/save tests in `ContentViewModelTests`
  - `TaptionTests/AppUIStringsTests`
- Generic iOS build.
- TestFlight archive/export/upload for `01.00.14 (49)`.

## Main-branch note

`origin/main` is currently behind the active release branch and still points at
`01.00.12 (47)`. Pushing this release to `main` will bring forward the existing
`01.00.13` stabilization commits plus this `01.00.14` closeout.
