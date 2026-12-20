#!/usr/bin/env python3
"""Audit that the reviewed NLE timeline visual cache/signature lane stays frozen."""

from __future__ import annotations

import argparse
from collections import Counter
from dataclasses import dataclass
import json
from pathlib import Path
import re
import sys
from typing import Any


SCHEMA = "taption.nle_cache_lane_freeze.v1"
DEFAULT_EVIDENCE_PATH = Path("ios/Reports/ValidationEvidence/nle_cache_lane_freeze_20260706.json")

TARGET_SOURCE_KEYWORDS = (
    "Timeline",
    "Waveform",
    "SubtitleFrameTrack",
    "SubtitleGlobalCanvas",
    "SegmentTimeline",
    "DetailedWaveform",
    "TimelineViewport",
    "TimelineRuler",
    "TimelineTrackpad",
    "PlaybackTimeline",
)
EXPLICIT_SOURCE_FILES = {
    "ios/Taption/UI/Release/ContentViewModel.swift",
    "ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift",
}
PRODUCT_SOURCE_CACHE_PREFIXES = (
    "ios/Taption/Core/Release/Media/",
    "ios/Taption/Core/Release/Speech/",
    "ios/Taption/Core/Common/Help/",
)
# The C-1 engine split moved the frozen timeline/waveform presentation lane out
# of `UX/Release` into `Core/Engine`. Keep the freeze scanning the same owners at
# their new paths instead of letting coverage silently shrink to zero.
TIMELINE_VISUAL_SOURCE_PREFIXES = (
    "ios/Taption/UI/Release/",
    "ios/Taption/UX/Release/",
    "ios/Taption/Core/Engine/",
)
CACHE_TOKENS = ("cache", "memoizer", "signature")

TYPE_DECLARATION_RE = re.compile(
    r"\b(?:(?:private|fileprivate|public|internal|nonisolated|final)\s+)*"
    r"(?P<kind>actor|class|struct|enum)\s+(?P<name>[A-Za-z_]\w*)\b"
)
STATE_OBJECT_RE = re.compile(
    r"@StateObject\s+(?:private\s+)?var\s+(?P<var>[A-Za-z_]\w*)"
    r"\s*(?::\s*(?P<declared>[A-Za-z_]\w*))?"
    r"\s*(?:=\s*(?P<initializer>[A-Za-z_]\w*)\s*\()?",
    re.MULTILINE,
)

BASELINE_SOURCE_OWNER_COUNTS = {
    "ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift|type|struct|PlayheadSnapCandidateCache": 1,
    "ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift|type|struct|Signature": 1,
    # FEAT-027 caches keyed by clips revision, frame rates and subtitle state.
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|NLETimelineWorkingSetCache": 1,
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|DrawnSubtitleExtentCache": 1,
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|DrawnTimelineRowsCache": 1,
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|ScriptEditableSegmentsCache": 1,
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|SubtitleIndexByIDCache": 1,
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|TimelineCache": 1,
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|TimelineCacheBuildProfile": 1,
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|TimelineCacheBuildProfiler": 1,
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|TimelineCacheSignature": 1,
    "ios/Taption/UI/Release/DetailedWaveformView.swift|state_object|StateObject|columnRenderCache:WaveformColumnRenderCache": 1,
    "ios/Taption/UI/Release/DetailedWaveformView.swift|state_object|StateObject|speechOverlayMergeCache:WaveformSpeechOverlayMergeCache": 1,
    "ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift|type|enum|SegmentTimelineStaticRenderCachePolicy": 1,
    "ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift|type|enum|SegmentTimelineStaticRenderCacheRebuildReason": 1,
    "ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift|type|struct|SegmentTimelineStaticRenderSignature": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackCacheGeneration.swift|type|enum|SubtitleFrameTrackCacheGeneration": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackPreparationCache.swift|type|class|SubtitleFrameTrackStaticRenderPreparationCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackPreparationCache.swift|type|class|SubtitleFrameTrackTextLayoutPreparationCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackTextLayoutPassCache.swift|type|class|SubtitleFrameTrackTextLayoutPassCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackTextLayoutPassCache.swift|type|struct|SubtitleFrameTrackTextLayoutPassBlockSignature": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackTextLayoutPassCache.swift|type|struct|SubtitleFrameTrackTextLayoutPassCachePayload": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackTextLayoutPassCache.swift|type|struct|SubtitleFrameTrackTextLayoutPassCacheResolution": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackTextLayoutPassCache.swift|type|struct|SubtitleFrameTrackTextLayoutPassSignature": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|blockCollectionCache:SubtitleFrameTrackBlockCollectionCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|displayLineCache:SubtitleTimelineDisplayLineCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|displayRowsCache:SubtitleTimelineDisplayRowsCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|materializationWindowCache:SubtitleSegmentMaterializationWindowCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|retainedRenderWindowCache:SubtitleSegmentRetainedRenderWindowCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|staticFillSurfaceCache:SubtitleTimelineStaticFillSurfaceCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|staticRenderPreparationCache:SubtitleFrameTrackStaticRenderPreparationCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|staticTextRasterCache:SubtitleTimelineStaticTextRasterCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|staticTextSourceWindowCache:SubtitleTimelineStaticTextSourceWindowCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|staticTextSurfaceCache:SubtitleTimelineStaticTextSurfaceCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|textLayoutPassCache:SubtitleFrameTrackTextLayoutPassCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|textLayoutPreparationCache:SubtitleFrameTrackTextLayoutPreparationCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|visibleLayoutCache:SubtitleFrameTrackVisibleLayoutCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|class|SubtitleFrameTrackBlockCollectionCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|class|SubtitleFrameTrackVisibleLayoutCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|class|SubtitleSegmentRetainedRenderWindowCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|class|SubtitleTimelineDisplayLineCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|class|SubtitleTimelineDisplayRowsCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|class|SubtitleTimelineStaticTextSourceWindowCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|struct|SubtitleFrameTrackBlockCollectionCachePayload": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|struct|SubtitleFrameTrackBlockCollectionSignature": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|struct|SubtitleFrameTrackVisibleLayoutBlockSignature": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|struct|SubtitleFrameTrackVisibleLayoutCacheKey": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|struct|SubtitleTimelineDisplayLineCacheKey": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|type|struct|SubtitleTimelineDisplayLineCacheResult": 1,
    "ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift|state_object|StateObject|snapshotGeometryCache:SubtitleGlobalCanvasSnapshotGeometryCacheOwner": 1,
    "ios/Taption/UI/Release/SubtitleTimelineStaticSurfaceCache.swift|type|class|SubtitleTimelineStaticFillSurfaceCache": 1,
    "ios/Taption/UI/Release/SubtitleTimelineStaticSurfaceCache.swift|type|class|SubtitleTimelineStaticTextRasterCache": 1,
    "ios/Taption/UI/Release/SubtitleTimelineStaticSurfaceCache.swift|type|class|SubtitleTimelineStaticTextSurfaceCache": 1,
    "ios/Taption/UI/Release/SubtitleTimelineStaticSurfaceCache.swift|type|struct|CacheKey": 3,
    "ios/Taption/UI/Release/SubtitleTimelineStaticSurfaceCache.swift|type|struct|CachedSurface": 2,
    "ios/Taption/UI/Release/SubtitleTimelineStaticSurfaceCache.swift|type|struct|CachedTile": 1,
    "ios/Taption/UI/Release/SubtitleTimelineStaticSurfaceCache.swift|type|struct|ResolutionSignature": 1,
    "ios/Taption/UI/Release/TimelineRulerView.swift|state_object|StateObject|renderCache:TimelineRulerRenderDataCache": 1,
    "ios/Taption/UI/Release/TimelineSegmentMaterializationWindowCache.swift|type|class|SubtitleSegmentMaterializationWindowCache": 1,
    "ios/Taption/UI/Release/TimelineTrackpadView.swift|state_object|StateObject|frameXCacheOwner:TimelineFrameXCoordinateCacheOwner": 1,
    "ios/Taption/UI/Release/TimelineViewportCanvas.swift|state_object|StateObject|frameXCacheOwner:TimelineFrameXCoordinateCacheOwner": 1,
    "ios/Taption/UI/Release/TimelineViewportCanvas.swift|type|class|TimelineFrameXCoordinateCacheOwner": 1,
    "ios/Taption/UI/Release/TimelineViewportCanvas.swift|type|enum|TimelineFrameXCoordinateCachePolicy": 1,
    "ios/Taption/UI/Release/TimelineViewportCanvas.swift|type|struct|Signature": 1,
    "ios/Taption/UI/Release/TimelineViewportCanvas.swift|type|struct|SyncSignature": 1,
    "ios/Taption/UI/Release/TimelineViewportCanvas.swift|type|struct|TimelineFrameXCoordinateCache": 1,
    "ios/Taption/UI/Release/TimelineViewportCanvas.swift|type|struct|TimelineFrameXCoordinateCacheStore": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|state_object|StateObject|nleClipAvailabilityCache:NLEClipAvailabilityCacheOwner": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|state_object|StateObject|nleClipStripBlockCache:NLEClipStripBlockCacheOwner": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|type|class|NLEClipAvailabilityCacheOwner": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|type|class|NLEClipStripBlockCacheOwner": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|type|struct|ClipSignature": 2,
    "ios/Taption/UI/Release/WaveformPanelView.swift|type|struct|NLEClipAvailabilityCacheResult": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|type|struct|NLEClipAvailabilityCacheSignature": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|type|struct|NLEClipStripBlockCacheSignature": 1,
    "ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift|type|class|SubtitleGlobalCanvasSnapshotGeometryCacheOwner": 1,
    "ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift|type|struct|ClipSignature": 1,
    "ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift|type|struct|SubtitleGlobalCanvasGeometrySignature": 1,
    "ios/Taption/Core/Engine/Presentation/TimelineRulerRenderDataCache.swift|type|class|TimelineRulerRenderDataCache": 1,
    "ios/Taption/Core/Engine/Presentation/TimelineRulerRenderDataCache.swift|type|struct|TimelineRulerRenderSignature": 1,
    "ios/Taption/Core/Engine/Presentation/TimelineRulerRenderDataCache.swift|type|struct|TimelineRulerRetainedRenderSignature": 1,
    "ios/Taption/Core/Engine/Presentation/TimelineRulerTickPolicy.swift|type|class|TimelineRulerFrameTickCache": 1,
    "ios/Taption/Core/Engine/Presentation/TimelineRulerTickPolicy.swift|type|class|TimelineRulerSecondMarkCache": 1,
    "ios/Taption/Core/Engine/Presentation/TimelineRulerTickPolicy.swift|type|struct|FrameTickCacheKey": 1,
    "ios/Taption/Core/Engine/Presentation/TimelineRulerTickPolicy.swift|type|struct|SecondMarkCacheKey": 1,
    "ios/Taption/Core/Engine/Presentation/TimelineRulerTickPolicy.swift|type|struct|TimelineRulerTickCacheEntry": 1,
    "ios/Taption/Core/Engine/Policy/TimelineSubtitleSegmentTouchSelectionPolicy.swift|type|struct|ResolutionInvalidationSignature": 1,
    "ios/Taption/UX/Release/TimelineTrackpadDotPattern.swift|type|class|DotPatternCache": 1,
    "ios/Taption/UX/Release/TimelineTrackpadDotPattern.swift|type|struct|DotPatternCacheEntry": 1,
    "ios/Taption/UX/Release/TimelineTrackpadDotPattern.swift|type|struct|DotPatternCacheKey": 1,
    "ios/Taption/Core/Engine/Waveform/WaveformColumnRenderCache.swift|type|class|WaveformColumnRenderCache": 1,
    "ios/Taption/Core/Engine/Waveform/WaveformColumnRenderCache.swift|type|struct|LevelSignature": 1,
    "ios/Taption/Core/Engine/Waveform/WaveformColumnRenderCache.swift|type|struct|WaveformColumnRenderSignature": 1,
    "ios/Taption/Core/Engine/Waveform/WaveformSpeechOverlayMergeCache.swift|type|class|WaveformSpeechOverlayMergeCache": 1,
    "ios/Taption/Core/Engine/Waveform/WaveformSpeechOverlayMergeCache.swift|type|struct|RangeSignature": 1,
    "ios/Taption/Core/Engine/Waveform/WaveformSpeechOverlayMergeCache.swift|type|struct|WaveformSpeechOverlayMergeSignature": 1,
    "ios/Taption/Core/Engine/Waveform/WaveformRetainedRenderWindowPolicy.swift|type|class|WaveformRetainedRenderWindowCache": 1,
    "ios/Taption/UI/Release/ContentViewModel.swift|type|struct|SubtitleBoundaryLookupContextCache": 1,
    "ios/Taption/UI/Release/ContentViewModelTimelineCacheSplice.swift|type|struct|TimelineCacheSpliceInstallResult": 1,
    "ios/Taption/UI/Release/DetailedWaveformView.swift|state_object|StateObject|columnPathCache:WaveformColumnPathCache": 1,
    "ios/Taption/UI/Release/DetailedWaveformView.swift|type|class|WaveformColumnPathCache": 1,
    "ios/Taption/UI/Release/DetailedWaveformView.swift|type|struct|Signature": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|class|SubtitleFrameTrackBlockCollectionCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|class|SubtitleFrameTrackVisibleLayoutCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|class|SubtitleSegmentRetainedRenderWindowCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|class|SubtitleTimelineDisplayLineCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|class|SubtitleTimelineDisplayRowsCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|class|SubtitleTimelineGPUResidentPageCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|class|SubtitleTimelineStaticTextSourceWindowCache": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|struct|SubtitleFrameTrackBlockCollectionCachePayload": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|struct|SubtitleFrameTrackBlockCollectionSignature": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|struct|SubtitleFrameTrackVisibleLayoutBlockSignature": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|struct|SubtitleFrameTrackVisibleLayoutCacheKey": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|struct|SubtitleModeTransitionPresentationOwnershipSignature": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|struct|SubtitleTimelineDisplayLineCacheKey": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackSupport.swift|type|struct|SubtitleTimelineDisplayLineCacheResult": 1,
    "ios/Taption/UI/Release/SubtitleFrameTrackView.swift|state_object|StateObject|gpuResidentPageCache:SubtitleTimelineGPUResidentPageCache": 1,
    "ios/Taption/UI/Release/TimelineViewportCanvas.swift|type|enum|TimelineFrameXCacheDiagnosticPolicy": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|state_object|StateObject|nleClipStripPresentationCache:NLEClipStripPresentationCacheOwner": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|type|class|NLEClipStripPresentationCacheOwner": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|type|struct|NLEClipAvailabilityCacheRevisionKey": 1,
    "ios/Taption/UI/Release/WaveformPanelView.swift|type|struct|NLEClipStripBlockCacheRevisionKey": 1,
    "ios/Taption/UX/Release/SubtitleFrameTrackGestureManager+Move.swift|type|struct|SubtitleSegmentMoveResolutionCache": 1,
    "ios/Taption/UX/Release/TimelineInteractionState.swift|type|struct|LandscapeEditingFrameLayoutCacheKey": 1,
    "ios/Taption/UX/Release/TimelineInteractionState.swift|type|struct|NormalFrameLayoutCacheKey": 1,
}

BASELINE_CACHE_TEST_FILES = {
    "ios/TaptionTests/Core/WaveformLowResolutionCacheTests.swift",
    "ios/TaptionTests/Core/WaveformSpeechRegionCombinedDiskCacheTests.swift",
    "ios/TaptionTests/UI/SubtitleIndexCacheRevisionTests.swift",
    "ios/TaptionTests/UI/TimelineCacheTimingSpliceTests.swift",
    "ios/TaptionTests/UI/TimelineSegmentMaterializationWindowCacheTests.swift",
    "ios/TaptionTests/UX/NLEClipAvailabilityCacheTests.swift",
    "ios/TaptionTests/UX/SubtitleFrameTrackBlockCollectionCacheTests.swift",
    "ios/TaptionTests/UX/SubtitleFrameTrackCacheGenerationTests.swift",
    "ios/TaptionTests/UX/SubtitleFrameTrackPreparationCacheTests.swift",
    "ios/TaptionTests/UX/SubtitleFrameTrackTextLayoutPassCacheTests.swift",
    "ios/TaptionTests/UX/TimelineRenderSurfaceStaticCacheTests.swift",
    "ios/TaptionTests/UX/TimelineRulerRenderDataCacheTests.swift",
    "ios/TaptionTests/UX/WaveformColumnRenderCacheTests.swift",
    "ios/TaptionTests/UX/WaveformSpeechOverlayMergeCacheTests.swift",
    "ios/TaptionTests/Core/WaveformCacheSchemaInvalidationTests.swift",
    "ios/TaptionTests/UI/ProjectOpenWaveformCachedPreviewTests.swift",
    "ios/TaptionTests/UI/TimelineCacheIncrementalRebuildTests.swift",
    "ios/TaptionTests/UI/TimelineCacheTimingEditRebuildPinTests.swift",
}


@dataclass(frozen=True)
class OwnerRecord:
    path: str
    role: str
    kind: str
    name: str
    line: int

    @property
    def key(self) -> str:
        return "|".join([self.path, self.role, self.kind, self.name])

    def to_json(self) -> dict[str, Any]:
        return {
            "path": self.path,
            "line": self.line,
            "role": self.role,
            "kind": self.kind,
            "name": self.name,
            "key": self.key,
        }


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def relative_path(repo_root: Path, path: Path) -> str:
    return path.relative_to(repo_root).as_posix()


def contains_cache_token(value: str) -> bool:
    lower = value.lower()
    return any(token in lower for token in CACHE_TOKENS)


def is_timeline_visual_source_path(path: str) -> bool:
    if path in EXPLICIT_SOURCE_FILES:
        return True
    if not any(path.startswith(prefix) for prefix in TIMELINE_VISUAL_SOURCE_PREFIXES):
        return False
    return any(keyword in path for keyword in TARGET_SOURCE_KEYWORDS)


def is_product_source_cache_path(path: str) -> bool:
    return any(path.startswith(prefix) for prefix in PRODUCT_SOURCE_CACHE_PREFIXES)


def is_cache_test_file(path: str) -> bool:
    return path.endswith("Tests.swift") and contains_cache_token(Path(path).name)


def is_timeline_visual_test_path(path: str) -> bool:
    if path in BASELINE_CACHE_TEST_FILES:
        return True
    if path.startswith("ios/TaptionTests/UX/") or path.startswith("ios/TaptionTests/UI/"):
        return True
    return any(keyword.lower() in path.lower() for keyword in TARGET_SOURCE_KEYWORDS)


def iter_swift_files(repo_root: Path, subpath: str) -> list[Path]:
    root = repo_root / subpath
    if not root.exists():
        return []
    return sorted(path for path in root.rglob("*.swift") if path.is_file())


def source_owner_records(repo_root: Path) -> list[OwnerRecord]:
    records: list[OwnerRecord] = []
    for path in iter_swift_files(repo_root, "ios/Taption"):
        relative = relative_path(repo_root, path)
        text = read_text(path)
        for match in TYPE_DECLARATION_RE.finditer(text):
            name = match.group("name")
            if not contains_cache_token(name):
                continue
            records.append(
                OwnerRecord(
                    path=relative,
                    role="type",
                    kind=match.group("kind"),
                    name=name,
                    line=text[: match.start()].count("\n") + 1,
                )
            )
        for match in STATE_OBJECT_RE.finditer(text):
            var_name = match.group("var")
            owner_type = match.group("declared") or match.group("initializer") or ""
            combined = f"{var_name}:{owner_type}" if owner_type else var_name
            if not contains_cache_token(combined):
                continue
            records.append(
                OwnerRecord(
                    path=relative,
                    role="state_object",
                    kind="StateObject",
                    name=combined,
                    line=text[: match.start()].count("\n") + 1,
                )
            )
    return records


def cache_test_files(repo_root: Path) -> list[str]:
    return [
        relative_path(repo_root, path)
        for path in iter_swift_files(repo_root, "ios/TaptionTests")
        if is_cache_test_file(relative_path(repo_root, path))
    ]


def records_by_key(records: list[OwnerRecord]) -> dict[str, list[OwnerRecord]]:
    grouped: dict[str, list[OwnerRecord]] = {}
    for record in records:
        grouped.setdefault(record.key, []).append(record)
    return grouped


def source_owner_violations(records: list[OwnerRecord]) -> list[dict[str, Any]]:
    timeline_records = [record for record in records if is_timeline_visual_source_path(record.path)]
    grouped = records_by_key(timeline_records)
    violations: list[dict[str, Any]] = []
    for key, instances in sorted(grouped.items()):
        allowed_count = BASELINE_SOURCE_OWNER_COUNTS.get(key, 0)
        if len(instances) <= allowed_count:
            continue
        for record in instances[allowed_count:]:
            violations.append(
                {
                    "reason": "new_timeline_visual_cache_lane_owner",
                    "allowed_count": allowed_count,
                    "actual_count": len(instances),
                    "owner": record.to_json(),
                }
            )
    return violations


def cache_test_violations(paths: list[str]) -> list[dict[str, Any]]:
    violations: list[dict[str, Any]] = []
    for path in sorted(paths):
        if path in BASELINE_CACHE_TEST_FILES:
            continue
        if not is_timeline_visual_test_path(path):
            continue
        violations.append(
            {
                "reason": "new_timeline_visual_cache_lane_test",
                "path": path,
            }
        )
    return violations


def audit(repo_root: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    all_records = source_owner_records(repo_root)
    timeline_records = [record for record in all_records if is_timeline_visual_source_path(record.path)]
    product_source_records = [record for record in all_records if is_product_source_cache_path(record.path)]
    test_paths = cache_test_files(repo_root)
    source_violations = source_owner_violations(all_records)
    test_violations = cache_test_violations(test_paths)
    findings = source_violations + test_violations
    gates = {
        "timeline_visual_source_cache_lane_frozen": not source_violations,
        "timeline_visual_cache_tests_frozen": not test_violations,
        "product_source_caches_scanned_but_excluded_from_freeze": True,
        "deletion_only_changes_allowed": True,
    }
    return {
        "schema": SCHEMA,
        "status": "pass" if not findings else "fail",
        "gates": gates,
        "findings": findings,
        "facts": {
            "baseline_source_owner_key_count": len(BASELINE_SOURCE_OWNER_COUNTS),
            "baseline_source_owner_instance_count": sum(BASELINE_SOURCE_OWNER_COUNTS.values()),
            "current_timeline_visual_source_owner_key_count": len(Counter(record.key for record in timeline_records)),
            "current_timeline_visual_source_owner_instance_count": len(timeline_records),
            "baseline_cache_test_count": len(BASELINE_CACHE_TEST_FILES),
            "current_cache_test_count": len(test_paths),
            "product_source_cache_owner_count": len(product_source_records),
            "product_source_cache_owner_samples": [
                record.to_json() for record in product_source_records[:12]
            ],
            "scan_scope": {
                "source_roots": [prefix.rstrip("/") for prefix in TIMELINE_VISUAL_SOURCE_PREFIXES],
                "explicit_source_files": sorted(EXPLICIT_SOURCE_FILES),
                "product_source_cache_prefixes_excluded": list(PRODUCT_SOURCE_CACHE_PREFIXES),
                "test_root": "ios/TaptionTests",
            },
        },
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--output",
        type=Path,
        help=f"Optional evidence JSON path, default suggestion: {DEFAULT_EVIDENCE_PATH}",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root))
    text = json.dumps(result, indent=2, sort_keys=True)
    print(text)
    if args.output is not None:
        output_path = args.output
        if not output_path.is_absolute():
            output_path = Path(args.repo_root) / output_path
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(text + "\n", encoding="utf-8")
    return 0 if result["status"] == "pass" else 5


if __name__ == "__main__":
    sys.exit(main())
