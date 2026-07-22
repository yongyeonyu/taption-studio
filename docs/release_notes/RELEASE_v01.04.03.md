# Taption 01.04.03 (435)

- Release app version: `01.04.03`
- Document version: `01.04.03-ios`
- App build number: `435`

## Integrated branches

- `feat/fcpxml-fcp-bundle-export`: MacBook-target Final Cut export now creates one
  transferable ZIP containing editable-caption FCPXML, SRT, and a `Media/` folder.
  Existing iPad and exclude-video export routes are unchanged.
- `feat/device-xcui-automation-mode`: retained the device-XCUI host automation
  runbook and explicit enablement helper without enabling automation by default.
- The already-integrated clip split, project-open, and global-canvas work was
  reconciled against current `main`; stale failed PR implementations were not
  reapplied over their newer replacements.

## Validation

- Final Cut bundle filesystem/planner focused tests: `6/6 PASS` on the connected
  USB iPad.
- Missing referenced media fails closed instead of producing a partial bundle.
- Build, install, launch, installed-version readback, and owner-visible Final Cut
  import remain separate gates.
