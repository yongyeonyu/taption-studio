package com.soseolgayumossi.taption.subtitle

import kotlin.math.max

object SubtitleImportNormalizer {
    fun normalizeImportedSubtitles(
        importedSegments: List<SubtitleSegment>,
        fps: Double,
        hasVideoTiming: Boolean,
    ): List<SubtitleSegment> {
        val prepared = importedSegments.filter { !it.isGap }
        if (prepared.isEmpty()) return emptyList()

        val correctedRaw = if (hasVideoTiming) {
            SubtitleTimelineRows.correctingQuantizationOverlaps(prepared, fps)
        } else {
            prepared
        }

        return if (hasVideoTiming) {
            val quantized = quantizeSubtitleSegments(
                absorbShortImportedSilenceGaps(correctedRaw, fps, hasVideoTiming = true),
                fps,
            )
            SubtitleTimelineRows.renumber(quantized)
        } else {
            SubtitleTimelineRows.renumber(
                absorbShortImportedSilenceGaps(correctedRaw, fps, hasVideoTiming = false)
            )
        }
    }

    private fun quantizeSubtitleSegments(segments: List<SubtitleSegment>, fps: Double): List<SubtitleSegment> {
        return subtitleSegments(importedSubtitleFrameSegments(segments, fps), fps)
    }

    private fun absorbShortImportedSilenceGaps(
        segments: List<SubtitleSegment>,
        fps: Double,
        hasVideoTiming: Boolean,
    ): List<SubtitleSegment> {
        if (segments.isEmpty()) return segments

        val normalizedFps = FrameClockSync.normalizeFps(fps)

        return if (!hasVideoTiming) {
            val sorted = segments
                .filter { !it.isGap }
                .sortedWith(compareBy<SubtitleSegment> { it.start }.thenBy { it.end }.thenBy { it.index })
                .toMutableList()
            if (sorted.size <= 1) return sorted

            for (index in 0 until sorted.lastIndex) {
                val current = sorted[index]
                val next = sorted[index + 1]
                val currentEndFrame = FrameClockSync.frameFor(current.end, normalizedFps, FrameRoundingMode.CEIL)
                val nextStartFrame = FrameClockSync.frameFor(next.start, normalizedFps, FrameRoundingMode.FLOOR)
                val gapFrames = nextStartFrame - currentEndFrame
                if (gapFrames in 1..3) {
                    sorted[index] = current.copy(end = next.start)
                }
            }
            sorted
        } else {
            val normalized = importedSubtitleFrameSegments(segments, normalizedFps).toMutableList()
            if (normalized.size <= 1) {
                return subtitleSegments(normalized, normalizedFps)
            }
            for (index in 0 until normalized.lastIndex) {
                val nextStartFrame = normalized[index + 1].startFrame
                val gapFrames = nextStartFrame - normalized[index].endFrame
                if (gapFrames in 1..3) {
                    normalized[index] = normalized[index].copy(endFrame = nextStartFrame)
                }
            }
            subtitleSegments(normalized, normalizedFps)
        }
    }

    private fun importedSubtitleFrameSegments(
        segments: List<SubtitleSegment>,
        fps: Double,
    ): List<ImportedSubtitleFrameSegment> {
        val normalizedFps = FrameClockSync.normalizeFps(fps)
        return segments
            .filter { !it.isGap }
            .sortedWith(compareBy<SubtitleSegment> { it.start }.thenBy { it.end }.thenBy { it.index })
            .map { segment ->
                val startFrame = FrameClockSync.frameFor(segment.start, normalizedFps, FrameRoundingMode.NEAREST)
                val endFrame = max(
                    startFrame + 1,
                    FrameClockSync.frameFor(segment.end, normalizedFps, FrameRoundingMode.NEAREST)
                )
                ImportedSubtitleFrameSegment(
                    segment = segment,
                    startFrame = startFrame,
                    endFrame = endFrame,
                )
            }
    }

    private fun subtitleSegments(frameSegments: List<ImportedSubtitleFrameSegment>, fps: Double): List<SubtitleSegment> {
        val normalizedFps = FrameClockSync.normalizeFps(fps)
        return frameSegments.map { item ->
            item.segment.copy(
                start = FrameClockSync.timeFor(item.startFrame, normalizedFps),
                end = FrameClockSync.timeFor(item.endFrame, normalizedFps),
            )
        }
    }

    private data class ImportedSubtitleFrameSegment(
        val segment: SubtitleSegment,
        val startFrame: Int,
        val endFrame: Int,
    )
}

