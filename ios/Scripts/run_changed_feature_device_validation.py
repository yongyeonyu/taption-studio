#!/usr/bin/env python3
"""Route changed files to the smallest relevant Taption real-device checks."""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from datetime import UTC, datetime
import fnmatch
import json
from pathlib import Path
import re
import subprocess
import sys
from typing import Any


BETA_PLAN_ORDER = [
    "basic_features",
    "editor_workflow",
    "speech_recognition",
    "stt_menu_actions",
    "nle_playback",
    "device_regression",
    "av1_route",
    "av1_cancel_cleanup",
]
DENSE_SUBTITLE_COUNT = "48"
DENSE_SUBTITLE_MIN_COUNT = "36"
MIN_NLE_BOUNDARY_CROSSINGS = "6"
MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT = "100"
DENSE_PLAYBACK_ACTIVE_SUBTITLE_SYNCS_PER_BOUNDARY_MAX = "2.0"
MIN_C127_ACTIVE_SUBTITLE_SYNC_DIAGNOSTIC_COMPACT_PAYLOAD_COUNT = "1"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_COUNT = "1"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_RATIO = "0.95"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_STEADY_REUSE_COUNT = "100"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_FAST_PATH_RATIO = "0.90"
MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_MISS_COUNT = "5"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_BOUNDARY_COUNT = MIN_NLE_BOUNDARY_CROSSINGS
MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_LOOKUP_MS = "8"
BOUNDARY_STRESS_TICK_SKIP_BURST_MAX = "70"
BOUNDARY_STRESS_PLAYBACK_POSITION_PUBLISH_MAX = "24"
BOUNDARY_STRESS_CPU_P95_MAX = "65"
C103_ANALYZER_REQUIREMENT = "--require-c103-visible-range-filtering-evidence"
C104_ANALYZER_REQUIREMENT = "--require-c104-retained-render-packet-evidence"
C105_ANALYZER_REQUIREMENT = "--require-c105-text-layout-measurement-evidence"
C106_ANALYZER_REQUIREMENT = "--require-c106-overlay-ownership-evidence"
C107_ANALYZER_REQUIREMENT = "--require-c107-diagnostics-io-budget-evidence"
C107B_ANALYZER_REQUIREMENT = (
    "--require-c107b-publish-coalescing-evidence "
    "--max-c107-records-per-second 15 "
    "--max-c107-hot-event-rate 15 "
    "--max-c107b-playhead-widget-rate 15 "
    "--max-c107b-active-subtitle-sync-rate 6"
)
C108_ANALYZER_REQUIREMENT = (
    "--require-c108-boundary-transaction-evidence "
    "--c108-boundary-window-ms 1000 "
    "--min-c108-boundary-correlation-ratio 0.6 "
    "--max-c108-boundary-swiftui-publish-events 0"
)
C109_ANALYZER_REQUIREMENT = (
    "--require-c109-boundary-reducer-evidence "
    "--max-c109-boundary-playback-position-publish-count 32 "
    "--max-c109-boundary-tick-skip-burst 40"
)
C110_ANALYZER_REQUIREMENT = (
    "--require-c110-localized-boundary-visual-transaction-evidence "
    "--min-c110-boundary-localized-transaction-ratio 0.6 "
    "--max-c110-boundary-whole-surface-invalidation-count 0 "
    "--max-c110-boundary-localized-cell-update-count 2"
)
C111_ANALYZER_REQUIREMENT = (
    "--require-c111-root-active-subtitle-suppression-evidence "
    "--min-c111-boundary-near-visual-transaction-ratio 0.6 "
    "--max-c111-boundary-root-active-subtitle-publish-count 0 "
    "--max-c111-localized-playback-bus-event-count 1 "
    "--max-c111-snap-tick-budget-ms 8"
)
C112_ANALYZER_REQUIREMENT = (
    "--require-c112-boundary-cpu-owner-selection-evidence "
    "--min-c112-boundary-owner-selection-ratio 0.6 "
    "--max-c112-boundary-tick-skip-burst 40 "
    "--max-c112-boundary-overlay-fanout-count 2"
)
C113_ANALYZER_REQUIREMENT = (
    "--require-c113-visible-density-primitive-pressure-evidence "
    "--min-c113-boundary-primitive-pressure-ratio 0.6 "
    "--max-c113-boundary-primitive-pressure-violation-count 0"
)
C114_ANALYZER_REQUIREMENT = (
    "--require-c114-dense-subtitle-track-primitive-reducer-evidence "
    "--min-c114-boundary-primitive-reducer-ratio 0.6 "
    "--max-c114-boundary-primitive-reducer-violation-count 0"
)
C117_ANALYZER_REQUIREMENT = (
    "--require-c117-boundary-position-publish-reducer-evidence "
    "--min-c117-boundary-position-publish-suppressed-count 1 "
    "--max-c117-boundary-position-publish-sent-count 0 "
    "--require-c117-render-clock-surface-evidence "
    "--require-c117-compositor-attribution-evidence"
)
C120_ANALYZER_REQUIREMENT = "--require-c120-viewport-overdraw-evidence"
C121_ANALYZER_REQUIREMENT = "--require-c121-viewport-layer-clipping-evidence"
C122_ANALYZER_REQUIREMENT = "--require-c122-static-canvas-paint-cache-attribution-evidence"
C123_ANALYZER_REQUIREMENT = "--require-c123-viewport-static-canvas-surface-pruning-evidence"
C124_ANALYZER_REQUIREMENT = "--require-c124-viewport-static-text-surface-pruning-evidence"
C125_ANALYZER_REQUIREMENT = "--require-c125-viewport-static-text-source-pruning-evidence"
C128_ANALYZER_REQUIREMENT = (
    "--require-c128-playback-boundary-snapshot-evidence "
    "--min-c128-playback-boundary-snapshot-hit-count "
    f"{MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_COUNT} "
    "--min-c128-playback-boundary-snapshot-hit-ratio "
    f"{MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_RATIO} "
    "--min-c128-playback-boundary-snapshot-steady-reuse-count "
    f"{MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_STEADY_REUSE_COUNT} "
    "--min-c128-playback-boundary-snapshot-fast-path-ratio "
    f"{MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_FAST_PATH_RATIO} "
    "--max-c128-playback-boundary-snapshot-miss-count "
    f"{MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_MISS_COUNT} "
    "--min-c128-playback-boundary-snapshot-boundary-count "
    f"{MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_BOUNDARY_COUNT} "
    "--max-c128-playback-boundary-snapshot-lookup-ms "
    f"{MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_LOOKUP_MS}"
)
C129_ANALYZER_REQUIREMENT = "--require-c129-playback-deferral-evidence"
BOUNDARY_STRESS_ANALYZER_REQUIREMENT = (
    "--require-boundary-stress-gate "
    f"--max-boundary-stress-tick-skip-burst {BOUNDARY_STRESS_TICK_SKIP_BURST_MAX} "
    "--max-boundary-stress-playback-position-publish-count "
    f"{BOUNDARY_STRESS_PLAYBACK_POSITION_PUBLISH_MAX} "
    f"--max-boundary-stress-cpu-p95 {BOUNDARY_STRESS_CPU_P95_MAX}"
)


def current_project_version(repo_root: Path) -> tuple[str, str]:
    project_path = repo_root / "ios/taption.xcodeproj/project.pbxproj"
    text = project_path.read_text(encoding="utf-8")
    version_match = re.search(r"\bMARKETING_VERSION = ([^;]+);", text)
    build_match = re.search(r"\bCURRENT_PROJECT_VERSION = ([^;]+);", text)
    if not version_match or not build_match:
        raise RuntimeError(f"unable to read app version from {project_path}")
    return version_match.group(1).strip(), build_match.group(1).strip()


@dataclass(frozen=True)
class OwnerRule:
    group: str
    patterns: tuple[str, ...]
    plans: tuple[str, ...]
    notes: tuple[str, ...] = ()


OWNER_RULES = [
    OwnerRule(
        group="recognition_stt",
        patterns=(
            "ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift",
            "ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift",
            "ios/Taption/UI/Release/ContentViewModel+WhisperDeviceProof.swift",
            "ios/Taption/UI/Release/ContentViewModel+ImportCorrection.swift",
            "ios/Scripts/run_whisper_progressive_device_proof.sh",
            "ios/Taption/Core/Speech/*",
            "ios/Taption/Core/Release/Speech/*",
            "ios/Taption/Core/Release/Speech/**",
            "ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift",
            "ios/Taption/UI/Common/SharedEditorBottomMenuSTTViews.swift",
            "ios/Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift",
            "ios/TaptionTests/Core/Speech/WhisperRecognitionSkeletonTests.swift",
            ".agents/skills/taption-speech-ai/SKILL.md",
        ),
        plans=("speech_recognition", "stt_menu_actions"),
        notes=("Recognition changes require STT runtime/menu proof, not just build/install.",),
    ),
    OwnerRule(
        group="playback_nle",
        patterns=(
            "ios/Taption/UI/Release/VideoPlayerPanelView.swift",
            "ios/Taption/Core/Engine/Frame/PlaybackRefreshClock.swift",
            "ios/Taption/UX/Release/PlaybackRefreshClock+PlatformDisplay.swift",
            "ios/Taption/UX/Release/TimelinePlaybackRenderClockPublishPolicy.swift",
            "ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift",
            "ios/Taption/UI/Release/TimelinePlayheadView.swift",
            "ios/Taption/UI/Release/VideoTimelinePanels.swift",
            "ios/Taption/UI/Release/SubtitleFrameTrackView.swift",
            "ios/Taption/UI/Release/StyledSubtitleTextView.swift",
            "ios/Taption/UI/Release/SegmentTimelineBlock.swift",
            "ios/Taption/UI/Release/SegmentTimelineBlockView.swift",
            "ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift",
            "ios/Taption/UI/Release/SubtitleSegmentRenderWindow.swift",
            "ios/Taption/UI/Release/TimelineSubtitleSegmentVisuals.swift",
            "ios/Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift",
            "ios/Taption/UI/Release/ContentViewModel.swift",
            "ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift",
            "ios/Taption/UI/Release/ContentViewModel+Playback.swift",
            "ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift",
            "ios/Taption/UX/Release/ContentViewModel+SubtitleDrag.swift",
            "ios/Taption/Core/Engine/Sync/PlaybackSubtitleSync.swift",
            "ios/Taption/Core/Engine/Frame/FrameClockSync.swift",
            "ios/Taption/Core/Engine/Policy/SubtitleBoundary*.swift",
            "ios/Taption/UX/Common/PlayheadVisualState.swift",
            "ios/TaptionTests/UX/TimelineRenderSurfaceStaticCacheTests.swift",
            "ios/TaptionTests/UX/PlayheadVisualStateTests.swift",
        ),
        plans=("nle_playback", "basic_features"),
        notes=("Playback-visible changes require frame/time/playhead proof.",),
    ),
    OwnerRule(
        group="app_runtime_config",
        patterns=(
            "ios/Taption/Info.plist",
            "ios/Taption/Core/Common/AppVersion.swift",
            "ios/Taption/Core/Common/Utilities/AppEnvironment.swift",
            "ios/TaptionTests/Core/FeatureAccessResolverTests.swift",
        ),
        plans=("basic_features",),
        notes=("Bundle/runtime configuration changes need install/launch and basic surface proof.",),
    ),
    OwnerRule(
        group="project_dependency_config",
        patterns=(
            "ios/taption.xcodeproj/project.pbxproj",
            "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
        ),
        plans=("basic_features", "device_regression"),
        notes=("Project/dependency changes need a fresh install/launch surface proof.",),
    ),
    OwnerRule(
        group="touch_input",
        patterns=(
            "ios/Taption/UI/Release/TimelineTrackpadView.swift",
            "ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift",
            "ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift",
            "ios/Taption/Core/Engine/Presentation/TimelineViewportState.swift",
            "ios/Taption/Core/Engine/Policy/NLEDragSkimmingPolicy.swift",
            "ios/Taption/UX/Release/SubtitleFrameTrackGestureManager*.swift",
            "ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift",
            "ios/Taption/UI/Release/TimelineViewportCanvas.swift",
            "ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift",
            "ios/Taption/UX/Common/EditorWidgetLayout.swift",
            "ios/Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift",
            "ios/Taption/UI/Release/EditorCanvasView.swift",
            "ios/Taption/UI/Release/EditorCanvasView+Widgets.swift",
            "ios/Taption/UX/Release/EditorWidgetLayout.swift",
            "ios/TaptionTests/UX/EditorWidgetLayoutTests.swift",
            "ios/TaptionTests/UX/EditorFrameLayoutTests.swift",
            "ios/TaptionTests/UX/TimelineTrackpadGesturePolicyTests.swift",
            "ios/TaptionTests/UX/SubtitleFrameTrackGestureManagerTests.swift",
        ),
        plans=("basic_features", "editor_workflow"),
        notes=("Touch changes need drag/hit-test proof on the connected iPad.",),
    ),
    OwnerRule(
        group="editor_workflow",
        patterns=(
            "ios/Taption/UI/Release/SubtitleEditor*.swift",
            "ios/Taption/UI/Release/TouchWidgetPopupViews.swift",
            "ios/Taption/UI/Release/ContentViewModel+Edit*.swift",
            "ios/Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift",
            "ios/Taption/UI/Release/ContentViewModel+Import.swift",
            "ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift",
            "ios/Taption/UI/Release/ContentViewModel+Keyboard*.swift",
            "ios/Taption/UI/Release/EditorCanvasView+InteractionDiagnostics.swift",
            "ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift",
            "ios/Taption/UI/Release/EditorCanvasView+Popups.swift",
            "ios/Taption/Core/Engine/Policy/SubtitleBoundary*.swift",
            "ios/Taption/UX/Release/EditorTextInputNavigationController.swift",
            "ios/Taption/UX/Release/VideoInfoPopupFocusPolicy.swift",
            "ios/Taption/ContentView.swift",
            "ios/TaptionTests/UI/ContentViewModelTests.swift",
            "ios/TaptionTests/UI/ContentViewModelTests+Edit.swift",
            "ios/TaptionTests/UI/ContentViewModelTests+Import.swift",
            "ios/TaptionTests/UX/EditorCanvasPopupKeyboardCleanupSourceTests.swift",
            "ios/TaptionTests/UX/EditorTextInputNavigationControllerTests.swift",
            "ios/TaptionTests/UX/VideoInfoPopupFocusPolicyTests.swift",
        ),
        plans=("editor_workflow", "device_regression"),
        notes=("Editor workflow changes need edit-operation proof.",),
    ),
    OwnerRule(
        group="import_codec_av1",
        patterns=(
            "ios/Taption/Core/Codecs/*",
            "ios/Taption/Core/Codecs/**",
            "ios/Taption/Core/Files/PairedFileResolver.swift",
            "ios/Taption/UI/Release/ContentViewModel+Import.swift",
            "ios/Reports/ValidationEvidence/software_codec_av1_*.json",
        ),
        plans=("basic_features", "av1_route", "av1_cancel_cleanup"),
        notes=("Codec/import changes need media route proof.",),
    ),
    OwnerRule(
        group="subtitle_video_export",
        patterns=(
            "ios/Taption/Core/Release/Export/AVAssetExportSessionFeasibility.swift",
            "ios/Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift",
            "ios/Taption/Core/Release/Export/SubtitleVideoExportRenderer.swift",
            "ios/Taption/Core/Release/Export/SubtitleVideoExportRenderBuffers.swift",
            "ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift",
            "ios/Taption/UI/Release/ContentViewModel+ForcedExports.swift",
        ),
        plans=("basic_features", "device_regression"),
        notes=("Subtitle-video export changes need export-path proof plus a basic open-surface check.",),
    ),
    OwnerRule(
        group="media_waveform_vad",
        patterns=(
            "ios/Taption/Core/Release/Media/AudioWaveformExtractor.swift",
            "ios/Taption/Core/Release/Media/WaveformAsyncLoader.swift",
            "ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift",
            "ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift",
            "ios/Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift",
            "ios/Taption/UI/Release/ContentViewModel+NLEWaveform.swift",
            "ios/Taption/UI/Release/ContentViewModel+Waveform.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformCachedPreviewPresentation.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformIncrementalPresentation.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformLoadScheduling.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformLoadSession.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectOpenScheduling.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectIdentity.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectPersistence.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectPersistenceScheduling.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectFileRestore.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestore.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestoreResultApplication.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestorePreparation.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestorePreparationWork.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectSavePreparation.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformResultApplication.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionCombinedLoad.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionNormalization.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionProgress.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionResultApplication.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionScheduling.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegions.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformVADProjectPersistence.swift",
            "ios/TaptionTests/UI/ContentViewModelTests+VoiceInput.swift",
        ),
        plans=("basic_features", "speech_recognition"),
        notes=("Waveform/VAD media changes need media-open and recognition-adjacent proof.",),
    ),
    OwnerRule(
        group="monetization_release_surface",
        patterns=(
            "ios/Taption/Core/Common/Monetization/*",
        ),
        plans=("basic_features", "device_regression"),
        notes=("Monetization/release-surface changes need paid-public surface proof.",),
    ),
    OwnerRule(
        group="localization_help_copy",
        patterns=(
            "ios/Taption/Core/Common/Utilities/AppUILocalization.swift",
            "ios/Taption/Core/Common/Utilities/AppUIStrings.swift",
            "ios/Taption/Core/Common/Help/HelpContent.swift",
            "ios/Taption/Core/Common/Help/HelpLanguage.swift",
            "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift",
            "ios/Taption/Resources/*/Localizable.strings",
            "ios/TaptionTests/Core/AppUIStringsTests.swift",
            "ios/TaptionTests/Core/AppStore/AppStoreProductPageCopyTests.swift",
            "ios/TaptionTests/Core/Help/HelpContentTests.swift",
            "ios/TaptionUITests/TaptionUITests.swift",
            "docs/project_reference/COMPATIBLE_DEVICES.md",
            "docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md",
            "docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md",
            "docs/product_behavior/SUBTITLE_VIDEO_EXPORT_CONTRACT.md",
        ),
        plans=("device_regression",),
        notes=("User-facing copy changes need a visual/open-surface proof.",),
    ),
    OwnerRule(
        group="visible_chrome",
        patterns=(
            "ios/Taption/UX/Release/BottomMenuPresentation.swift",
            "ios/Taption/UI/Common/SharedEditorHomeViews.swift",
            "ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift",
            "ios/Taption/UI/Common/SharedEditorBottomMenuSTTViews.swift",
            "ios/Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift",
            "ios/Taption/UI/Release/Pad/PadBottomMenuBarView.swift",
            "ios/Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift",
            "ios/Taption/UX/Release/VideoSourceStatusDisplayPolicy.swift",
            "ios/TaptionTests/UX/BottomMenuPresentationTests.swift",
        ),
        plans=("basic_features", "device_regression"),
        notes=("Visible chrome/style changes need visual proof plus a basic open-surface check.",),
    ),
    OwnerRule(
        group="validation_infra",
        patterns=(
            "ios/Scripts/run_changed_feature_device_validation.py",
            "ios/Scripts/run_changed_feature_device_validation.sh",
            "ios/Scripts/test_run_changed_feature_device_validation.py",
            "ios/Scripts/run_beta_device_test.sh",
            "ios/Scripts/run_stt_model_lifecycle_relaunch_beta_plan.sh",
            "ios/Scripts/run_stt_large_document_picker_repro_beta_plan.sh",
            "ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh",
            "ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh",
            "ios/Scripts/run_touch_keyboard_xcui_device_test.sh",
            "ios/Scripts/run_multitouch_xcui_device_test.sh",
            "ios/Scripts/run_two_finger_slice_xcui_device_test.sh",
            "ios/Scripts/analyze_beta_device_test.py",
            "ios/Scripts/analyze_recognition_backend_alternatives.py",
            "ios/Scripts/analyze_stt_release_quality_matrix.py",
            "ios/Scripts/analyze_whisper_progressive_proof.py",
            "ios/Scripts/audit_*.py",
            "ios/Scripts/test_analyze_beta_device_test.py",
            "ios/Scripts/test_analyze_recognition_backend_alternatives.py",
            "ios/Scripts/test_analyze_stt_release_quality_matrix.py",
            "ios/Scripts/test_analyze_whisper_progressive_proof.py",
            "ios/Scripts/test_audit_*.py",
            "ios/Scripts/run_nle_timeline_playback_rehearsal.sh",
            "ios/Scripts/run_nle_text_visible_playback_probe.sh",
            "ios/Scripts/run_nle_validation_matrix.sh",
            "ios/Scripts/test_run_nle_validation_matrix.py",
            "ios/Scripts/analyze_device_timeline_log.py",
            "ios/Scripts/test_analyze_device_timeline_log.py",
            "ios/Scripts/validate_documentation.py",
            "ios/Scripts/test_validate_documentation.py",
            "ios/Taption/test/BetaDeviceTestRunner.swift",
            "ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift",
            "ios/TaptionTests/Core/AutomationLoggerTests.swift",
            "ios/TaptionTests/Core/DeviceResourceManagerTests.swift",
            "ios/TaptionTests/Core/Export/*",
            "ios/TaptionTests/Core/OfflineNoiseReductionPrototypeBridge*",
            "ios/TaptionTests/UX/VideoSourceStatusDisplayPolicyTests.swift",
            ".agents/skills/taption-speech-ai/references/rnnoise-review.md",
            ".agents/skills/taption-speech-ai/references/model-lifecycle-acceptance.json",
            ".agents/skills/taption-speech-ai/references/recognition-backend-alternatives.json",
            ".agents/skills/taption-speech-ai/references/stt2-regional-model-catalog.json",
            ".agents/skills/taption-speech-ai/references/whisper-vad-benchmark-gate.json",
            "ios/Reports/ValidationEvidence/*",
        ),
        plans=(),
        notes=("Validation infrastructure changes are proved by unit/dry-run checks first.",),
    ),
    OwnerRule(
        group="planning_docs",
        patterns=(
            "AGENTS.md",
            ".agents/skills/*",
            ".claude/agents/*",
            "docs/README.md",
            "docs/planning_queue/ACTION_ITEMS.md",
            "docs/project_reference/CODEMAP.md",
            "docs/project_reference/COMPATIBLE_DEVICES.md",
            "docs/project_reference/VERSIONING.md",
            "docs/quality_validation/VALIDATION.md",
            "docs/release_notes/*",
        ),
        plans=(),
        notes=("Planning-only changes do not imply behavior proof by themselves.",),
    ),
]


def repo_relative(path: str) -> str:
    return path.strip().replace("\\", "/").removeprefix("./")


def match_rule(path: str, rule: OwnerRule) -> bool:
    normalized = repo_relative(path)
    return any(fnmatch.fnmatch(normalized, pattern) for pattern in rule.patterns)


def route_changed_files(changed_files: list[str]) -> dict[str, Any]:
    normalized_files = sorted({repo_relative(path) for path in changed_files if path.strip()})
    matched_groups: list[dict[str, Any]] = []
    selected: list[str] = []
    mapped_files: set[str] = set()

    for rule in OWNER_RULES:
        files = [path for path in normalized_files if match_rule(path, rule)]
        if not files:
            continue
        mapped_files.update(files)
        for plan in rule.plans:
            if plan not in selected:
                selected.append(plan)
        matched_groups.append(
            {
                "group": rule.group,
                "files": files,
                "plans": list(rule.plans),
                "notes": list(rule.notes),
            }
        )

    ordered_selected = [plan for plan in BETA_PLAN_ORDER if plan in selected]
    return {
        "changed_files": normalized_files,
        "matched_groups": matched_groups,
        "selected_plans": ordered_selected,
        "unmapped_files": [path for path in normalized_files if path not in mapped_files],
    }


def run_capture(command: list[str], cwd: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(command, cwd=cwd, check=False, text=True, capture_output=True)


def git_changed_files(repo_root: Path, base: str | None, head: str | None) -> list[str]:
    commands: list[list[str]]
    if base and head:
        commands = [["git", "diff", "--name-only", f"{base}..{head}"]]
    elif base:
        commands = [["git", "diff", "--name-only", base]]
    else:
        commands = [
            ["git", "diff", "--name-only"],
            ["git", "diff", "--name-only", "--cached"],
            ["git", "ls-files", "--others", "--exclude-standard"],
        ]
    files: list[str] = []
    for command in commands:
        result = run_capture(command, repo_root)
        if result.returncode != 0:
            raise RuntimeError(result.stderr.strip() or f"failed: {' '.join(command)}")
        files.extend(line.strip() for line in result.stdout.splitlines() if line.strip())
    return sorted(set(files))


def current_git_sha(repo_root: Path) -> str:
    result = run_capture(["git", "rev-parse", "HEAD"], repo_root)
    return result.stdout.strip() if result.returncode == 0 else ""


def parse_available_devices(text: str) -> list[dict[str, str]]:
    devices: list[dict[str, str]] = []
    for line in text.splitlines():
        if "available (paired)" not in line:
            continue
        match = re.search(r"([0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12})", line)
        if not match:
            continue
        devices.append(
            {
                "id": match.group(1),
                "line": line.strip(),
                "is_ipad": "iPad" in line,
            }
        )
    return devices


def resolve_device_id(repo_root: Path, requested: str | None) -> tuple[str | None, dict[str, Any]]:
    if requested:
        return requested, {"status": "provided", "device_id": requested}
    result = run_capture(["xcrun", "devicectl", "list", "devices"], repo_root)
    devices = parse_available_devices(result.stdout)
    selected = next((device for device in devices if device["is_ipad"]), devices[0] if devices else None)
    return (
        selected["id"] if selected else None,
        {
            "status": "available" if selected else "device_unavailable",
            "exit_code": result.returncode,
            "selected_device": selected,
            "available_device_count": len(devices),
        },
    )


def write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def check_lock_state(repo_root: Path, report_root: Path, device_id: str) -> dict[str, Any]:
    log_path = report_root / "device-lock-state.log"
    result = subprocess.run(
        ["xcrun", "devicectl", "device", "info", "lockState", "--device", device_id],
        cwd=repo_root,
        check=False,
        text=True,
        capture_output=True,
    )
    write_text(log_path, result.stdout + result.stderr)
    text = (result.stdout + result.stderr).lower()
    locked = "passcoderequired: true" in text or "locked: true" in text
    return {
        "status": "device_locked" if locked else "available",
        "exit_code": result.returncode,
        "log_path": str(log_path),
        "locked": locked,
    }


def command_for_plan(
    repo_root: Path,
    report_root: Path,
    run_id: str,
    plan: str,
    device_id: str,
    media_path: str,
    skip_build: bool,
    expected_app_version: str,
    expected_app_build: str,
) -> tuple[list[str], dict[str, str], Path]:
    ios_root = repo_root / "ios"
    plan_run_id = f"{run_id}-{plan}"
    proof_log = f"beta-device-test-{plan}.jsonl"
    env = {
        "DEVICE_ID": device_id,
        "RUN_ID": plan_run_id,
        "TEST_PLAN": plan,
        "MEDIA_PATH": media_path,
        "PROOF_LOG_FILENAME": proof_log,
        "REPORT_DIR": str(ios_root / "Reports/BetaDeviceTest" / plan_run_id),
        "SKIP_BUILD": "1" if skip_build else "0",
    }
    if plan in {"speech_recognition", "stt_menu_actions"}:
        env["STAGE_PAIRED_SUBTITLE"] = "1"
    if plan == "nle_playback":
        env["ANALYZE_NLE_TIMELINE_LOG"] = "1"
        env["STAGE_DENSE_SUBTITLE"] = "1"
        env["DENSE_SUBTITLE_COUNT"] = DENSE_SUBTITLE_COUNT
        env["FORCE_MAGNET_SNAPPING"] = "1"
        env["BETA_ANALYZER_ARGS"] = f"--min-subtitle-count {DENSE_SUBTITLE_MIN_COUNT}"
        env["NLE_ANALYZER_ARGS"] = (
            "--require-fresh "
            f"--expected-version {expected_app_version} "
            f"--expected-build {expected_app_build} "
            "--require-dense-paired-subtitles "
            f"--min-subtitle-count {DENSE_SUBTITLE_MIN_COUNT} "
            "--expected-magnetic-snapping 1 "
            f"--min-boundary-crossings {MIN_NLE_BOUNDARY_CROSSINGS} "
            "--min-playback-samples 1 "
            "--min-render-packet-samples 1 "
            f"--min-active-subtitle-projection-reuse-count {MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT} "
            "--max-dense-playback-active-subtitle-syncs-per-boundary "
            f"{DENSE_PLAYBACK_ACTIVE_SUBTITLE_SYNCS_PER_BOUNDARY_MAX} "
            "--require-c127-active-subtitle-sync-diagnostic-coalescing-evidence "
            "--min-c127-active-subtitle-sync-diagnostic-compact-payload-count "
            f"{MIN_C127_ACTIVE_SUBTITLE_SYNC_DIAGNOSTIC_COMPACT_PAYLOAD_COUNT} "
            f"{C128_ANALYZER_REQUIREMENT} "
            f"{C129_ANALYZER_REQUIREMENT} "
            "--min-display-fps 119 "
            "--require-observer-source-bound "
            "--require-display-observer-decoupled "
            "--require-codec-route "
            "--require-frame-drop-evidence "
            "--max-frame-drop-count 0 "
            "--require-cache-rebuild-counter-evidence "
            "--max-cache-rebuild-events 1 "
            "--max-playback-cache-rebuild-events 0 "
            "--require-swiftui-publish-counter-evidence "
            "--max-swiftui-publish-events 0 "
            f"{C103_ANALYZER_REQUIREMENT} "
            f"{C104_ANALYZER_REQUIREMENT} "
            f"{C105_ANALYZER_REQUIREMENT} "
            f"{C106_ANALYZER_REQUIREMENT} "
            f"{C107_ANALYZER_REQUIREMENT} "
            f"{C107B_ANALYZER_REQUIREMENT} "
            f"{C108_ANALYZER_REQUIREMENT} "
            f"{C109_ANALYZER_REQUIREMENT} "
            f"{C110_ANALYZER_REQUIREMENT} "
            f"{C111_ANALYZER_REQUIREMENT} "
            f"{C112_ANALYZER_REQUIREMENT} "
            f"{C113_ANALYZER_REQUIREMENT} "
            f"{C114_ANALYZER_REQUIREMENT} "
            f"{C117_ANALYZER_REQUIREMENT} "
            f"{C120_ANALYZER_REQUIREMENT} "
            f"{C121_ANALYZER_REQUIREMENT} "
            f"{C122_ANALYZER_REQUIREMENT} "
            f"{C123_ANALYZER_REQUIREMENT} "
            f"{C124_ANALYZER_REQUIREMENT} "
            f"{C125_ANALYZER_REQUIREMENT} "
            f"{BOUNDARY_STRESS_ANALYZER_REQUIREMENT}"
        )
    log_path = report_root / f"{plan}.log"
    return [str(ios_root / "Scripts/run_beta_device_test.sh")], env, log_path


def run_plan(
    repo_root: Path,
    command: list[str],
    env_values: dict[str, str],
    log_path: Path,
    dry_run: bool,
) -> dict[str, Any]:
    command_text = " ".join([f"{key}={value}" for key, value in env_values.items()] + command)
    record = {
        "name": f"device:{env_values['TEST_PLAN']}",
        "command": command_text,
        "required": True,
        "status": "dry_run" if dry_run else "pending",
        "exit_code": None,
        "log_path": str(log_path),
        "artifact_report_dir": env_values["REPORT_DIR"],
    }
    if dry_run:
        return record
    log_path.parent.mkdir(parents=True, exist_ok=True)
    env = {**dict(**__import__("os").environ), **env_values}
    with log_path.open("w", encoding="utf-8") as handle:
        result = subprocess.run(command, cwd=repo_root / "ios", env=env, stdout=handle, stderr=subprocess.STDOUT)
    record["exit_code"] = result.returncode
    record["status"] = "passed" if result.returncode == 0 else "failed"
    return record


def write_manifest(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--base")
    parser.add_argument("--head")
    parser.add_argument("--changed-file", action="append", default=[])
    parser.add_argument("--run-id")
    parser.add_argument("--report-root", type=Path)
    parser.add_argument("--manifest-path", type=Path)
    parser.add_argument("--device-id")
    parser.add_argument("--media-path", default="/tmp/taption-heydealer-first180s.mp4")
    parser.add_argument("--dry-run", action="store_true")
    return parser


def main() -> int:
    args = build_parser().parse_args()
    repo_root = args.repo_root.resolve()
    run_id = args.run_id or f"changed-feature-device-validation-{datetime.now(UTC).strftime('%Y%m%dT%H%M%SZ')}"
    report_root = args.report_root or repo_root / "ios/Reports/BetaDeviceTest" / run_id
    manifest_path = args.manifest_path or report_root / "changed-feature-device-validation-manifest.json"

    try:
        changed_files = args.changed_file or git_changed_files(repo_root, args.base, args.head)
    except RuntimeError as error:
        payload = {
            "schema_version": 1,
            "run_id": run_id,
            "status": "failed",
            "error": str(error),
        }
        write_manifest(manifest_path, payload)
        print(json.dumps(payload, indent=2, sort_keys=True))
        return 2

    route = route_changed_files(changed_files)
    expected_app_version = ""
    expected_app_build = ""
    if "nle_playback" in route["selected_plans"]:
        expected_app_version, expected_app_build = current_project_version(repo_root)
    commands: list[dict[str, Any]] = []
    device_id: str | None = None
    device_check: dict[str, Any] = {"status": "not_required"}
    lock_state: dict[str, Any] = {"status": "not_checked"}
    status = "no_changes" if not route["changed_files"] else "planned" if args.dry_run else "passed"

    if route["unmapped_files"]:
        status = "unmapped_files"
    elif route["selected_plans"]:
        if args.dry_run:
            device_id = args.device_id
            device_check = {"status": "skipped_dry_run", "device_id": device_id}
            for plan in route["selected_plans"]:
                command, env, log_path = command_for_plan(
                    repo_root,
                    report_root,
                    run_id,
                    plan,
                    device_id or "<device-id>",
                    args.media_path,
                    skip_build=True,
                    expected_app_version=expected_app_version,
                    expected_app_build=expected_app_build,
                )
                commands.append(run_plan(repo_root, command, env, log_path, dry_run=True))
        else:
            device_id, device_check = resolve_device_id(repo_root, args.device_id)
            if not device_id:
                status = "device_unavailable"
            else:
                lock_state = check_lock_state(repo_root, report_root, device_id)
                if lock_state["locked"]:
                    status = "device_locked"
                else:
                    skip_build = False
                    for plan in route["selected_plans"]:
                        command, env, log_path = command_for_plan(
                            repo_root,
                            report_root,
                            run_id,
                            plan,
                            device_id,
                            args.media_path,
                            skip_build=skip_build,
                            expected_app_version=expected_app_version,
                            expected_app_build=expected_app_build,
                        )
                        record = run_plan(repo_root, command, env, log_path, dry_run=False)
                        commands.append(record)
                        if record["status"] == "passed":
                            skip_build = True
                        else:
                            status = "failed"
                            break

    payload = {
        "schema_version": 1,
        "run_id": run_id,
        "git_sha": current_git_sha(repo_root),
        "dry_run": args.dry_run,
        "base": args.base,
        "head": args.head,
        "status": status,
        "expected_app_version": expected_app_version,
        "expected_app_build": expected_app_build,
        "changed_files": route["changed_files"],
        "matched_groups": route["matched_groups"],
        "selected_plans": route["selected_plans"],
        "skipped_plans": [plan for plan in BETA_PLAN_ORDER if plan not in route["selected_plans"]],
        "unmapped_files": route["unmapped_files"],
        "device_id": device_id,
        "device_check": device_check,
        "lock_state": lock_state,
        "commands": commands,
        "proof_boundary": [
            "This runner selects changed-feature device checks only.",
            "Build/install/launch is not behavior proof unless the selected plan completes.",
            "App Store release, account, payment, and legal approval remain outside this runner.",
        ],
    }
    write_manifest(manifest_path, payload)
    print(json.dumps(payload, indent=2, sort_keys=True))
    if status in {"unmapped_files", "device_unavailable", "device_locked", "failed"}:
        return 5
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
