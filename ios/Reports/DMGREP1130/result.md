# DMGREP1130 — 자막 손상 감지 popup: 복구 does nothing, popup will not close

Owner report 2026-11-30 (iPad, 00.03.75 (381)).

## Cause (device log `latest.jsonl`, session D68F5F81)
- 22:30:38.618Z `subtitle_damage_scan` damage_found (1 excessive overlap, repairable 1): popup shown.
- Next 18 s: four taps, each `video_stage_drag_claimed` → `video_surface_playback_tapped` →
  `video_playback_toggled`. No `subtitle_damage_repair_applied` / `_declined` row,
  so neither button handler ran.
- The video stage's tap/pan recognizers are installed on the window
  (`VideoPlayerPanelView.swift` install), so they take any touch in the stage
  rect, including one on a popup above it, and cancel it. Only Help, the SRT
  preview and the queue menus switch them off (`isAppModalInputBlocked`); the
  damage popup was not in that list.

## Fix
- `Taption/UX/Release/EditorModalInputBlockPolicy.swift` (new): the block list,
  plus the damage popup. `ContentView.swift` passes it as `isAppModalInputBlocked`.

## Evidence
- Simulator `fix1`: 39 tests in 3 suites passed (`EditorModalInputBlockPolicyTests`,
  `SubtitleDamageScanPolicyTests`, `TrackpadSpecialTouchAreaViewTests`).
- Negative `neg1` (switch off): `subtitleDamageRepairPromptBlocksEditorInput()` fails; restored.
- iPad: backup `/Volumes/QUEHDR1125/backup/DMGREP1130-finalier-20261129T224441Z`
  (4,211 files, sha256), Debug build succeeded, installed over, readback
  `FINALiER com.taption.studio 00.03.75 381`, launched (`after-launch.png`).

## Remaining gates
- Owner hand check: closed 2026-11-30, owner reported "복구 된다" on the iPad.
- Other root overlays (export, media manager, review package, cleanup, avatar
  manager) may have the same pass-through where they cover the video; not checked.
- Commit on request.
