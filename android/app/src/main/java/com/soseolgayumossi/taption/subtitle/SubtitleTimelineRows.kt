package com.soseolgayumossi.taption.subtitle

import java.util.UUID
import kotlin.math.abs
import kotlin.math.max

object SubtitleTimelineRows {
    const val SILENCE_SOURCE = "silence"

    fun rows(
        segments: List<SubtitleSegment>,
        duration: Double,
        fps: Double,
        includeLeading: Boolean = true,
        includeTrailing: Boolean = false,
    ): List<SubtitleSegment> {
        val normalizedFps = FrameClockSync.normalizeFps(fps)
        val sortedSegments = sortedSubtitleSegments(segments)
        var maxSegmentEndFrame = 0
        for (segment in sortedSegments) {
            val endFrame = FrameClockSync.frameFor(segment.end, normalizedFps, FrameRoundingMode.CEIL)
            if (endFrame > maxSegmentEndFrame) {
                maxSegmentEndFrame = endFrame
            }
        }
        val totalFrames = max(
            FrameClockSync.frameCount(duration, normalizedFps),
            maxSegmentEndFrame,
        )

        val displayRows = mutableListOf<SubtitleSegment>()
        var cursorFrame = 0

        for (segment in sortedSegments) {
            val startFrame = FrameClockSync.frameFor(segment.start, normalizedFps, FrameRoundingMode.FLOOR)
            val endFrame = max(
                startFrame + 1,
                FrameClockSync.frameFor(segment.end, normalizedFps, FrameRoundingMode.CEIL)
            )
            if (startFrame > cursorFrame && (includeLeading || cursorFrame > 0)) {
                displayRows += silenceSegment(
                    startFrame = cursorFrame,
                    endFrame = startFrame,
                    fps = normalizedFps,
                    index = displayRows.size + 1,
                )
            }
            displayRows += segment
            cursorFrame = max(cursorFrame, endFrame)
        }

        if (includeTrailing && cursorFrame < totalFrames) {
            displayRows += silenceSegment(
                startFrame = cursorFrame,
                endFrame = totalFrames,
                fps = normalizedFps,
                index = displayRows.size + 1,
            )
        }

        return displayRows
    }

    fun silenceSegment(startFrame: Int, endFrame: Int, fps: Double, index: Int): SubtitleSegment {
        val normalizedStartFrame = max(0, startFrame)
        val normalizedEndFrame = max(normalizedStartFrame + 1, endFrame)
        return SubtitleSegment(
            id = stableSilenceId(normalizedStartFrame, normalizedEndFrame),
            index = index,
            start = FrameClockSync.timeFor(normalizedStartFrame, fps),
            end = FrameClockSync.timeFor(normalizedEndFrame, fps),
            text = "",
            isGap = true,
            source = SILENCE_SOURCE,
        )
    }

    fun renumber(segments: List<SubtitleSegment>): List<SubtitleSegment> {
        return sortedSubtitleSegments(segments).mapIndexed { index, segment ->
            segment.copy(index = index + 1)
        }
    }

    fun correctingQuantizationOverlaps(segments: List<SubtitleSegment>, fps: Double): List<SubtitleSegment> {
        if (segments.size <= 1) return segments

        val normalizedFps = FrameClockSync.normalizeFps(fps)
        val oneFrameDuration = 1.0 / normalizedFps
        val sortedOffsets = segments.withIndex().sortedWith(
            Comparator { lhs, rhs -> compareSegments(lhs.value, rhs.value) }
        )
        val corrected = segments.toMutableList()
        var previousOffset: Int? = null

        for (sortedOffset in sortedOffsets) {
            val currentOffset = sortedOffset.index
            val current = corrected[currentOffset]
            if (current.isGap || !current.start.isFinite() || !current.end.isFinite() || current.end <= current.start) {
                continue
            }

            if (previousOffset != null) {
                val previous = corrected[previousOffset]
                val overlapDuration = previous.end - current.start
                if (overlapDuration > 0 &&
                    overlapDuration <= oneFrameDuration + 0.000001 &&
                    shouldTrimQuantizationBoundaryOverlap(previous.end, current.start, normalizedFps) &&
                    current.start > previous.start
                ) {
                    corrected[previousOffset] = previous.copy(end = current.start)
                }
            }
            previousOffset = currentOffset
        }

        return corrected
    }

    fun overlappingSegmentIds(segments: List<SubtitleSegment>, fps: Double? = null): Set<UUID> {
        if (segments.size <= 1) return emptySet()

        val normalizedFps = fps?.let { FrameClockSync.normalizeFps(it) }
        val sourceSegments = normalizedFps?.let { correctingQuantizationOverlaps(segments, it) } ?: segments
        val realSegments = sourceSegments.filter {
            !it.isGap && it.start.isFinite() && it.end.isFinite() && it.end > it.start
        }
        if (realSegments.size <= 1) return emptySet()

        val sortedSegments = if (areSortedByStartTime(realSegments)) {
            realSegments
        } else {
            realSegments.sortedWith(Comparator { lhs, rhs -> compareSegments(lhs, rhs) })
        }

        val sameStartConflicts = sameStartConflicts(sortedSegments, normalizedFps)
        val overlappingIds = linkedSetOf<UUID>()
        val active = mutableListOf<ActiveOverlapSegment>()

        for (segment in sortedSegments) {
            val segmentStart = startKey(segment.start, normalizedFps)
            var activeWriteIndex = 0
            for (activeIndex in active.indices) {
                if (active[activeIndex].end > segment.start) {
                    active[activeWriteIndex] = active[activeIndex]
                    activeWriteIndex += 1
                }
            }
            while (active.size > activeWriteIndex) {
                active.removeAt(active.lastIndex)
            }

            if (activeWriteIndex > 0) {
                val segmentIsSameStartConflict = sameStartConflicts[segment.id] != null
                var hasConflict = false
                var hasActiveSameStartConflict = false

                for (index in 0 until activeWriteIndex) {
                    val activeSegment = active[index]
                    if (activeSegment.sameStartConflict) {
                        hasActiveSameStartConflict = true
                    }

                    val isConflict = segmentIsSameStartConflict ||
                        !activeSegment.sameStartConflict ||
                        segmentStart == activeSegment.startKey ||
                        (activeSegment.sameStartConflictClearsAt?.let { segment.start < it } == true)

                    if (!isConflict) continue

                    hasConflict = true
                    overlappingIds += segment.id
                    overlappingIds += activeSegment.id
                }

                if (!hasConflict && hasActiveSameStartConflict) {
                    for (index in 0 until activeWriteIndex) {
                        if (active[index].sameStartConflict) {
                            overlappingIds += active[index].id
                        }
                    }
                }
            }

            active += ActiveOverlapSegment(
                id = segment.id,
                end = segment.end,
                startKey = segmentStart,
                sameStartConflictClearsAt = sameStartConflicts[segment.id]?.clearsAt,
            )
        }

        return overlappingIds
    }

    private fun sortedSubtitleSegments(segments: List<SubtitleSegment>): List<SubtitleSegment> {
        return segments.sortedWith(Comparator { lhs, rhs -> compareSegments(lhs, rhs) })
    }

    private fun compareSegments(lhs: SubtitleSegment, rhs: SubtitleSegment): Int {
        return when {
            lhs.start != rhs.start -> lhs.start.compareTo(rhs.start)
            lhs.end != rhs.end -> lhs.end.compareTo(rhs.end)
            else -> lhs.index.compareTo(rhs.index)
        }
    }

    private fun sameStartConflicts(
        segments: List<SubtitleSegment>,
        fps: Double?,
    ): Map<UUID, SameStartConflict> {
        if (segments.size <= 1) return emptyMap()

        val conflicts = mutableMapOf<UUID, SameStartConflict>()
        var index = 0
        while (index < segments.size) {
            val start = startKey(segments[index].start, fps)
            var nextIndex = index + 1
            var clearAt = segments[index].end

            while (nextIndex < segments.size && startKey(segments[nextIndex].start, fps) == start) {
                if (segments[nextIndex].end < clearAt) {
                    clearAt = segments[nextIndex].end
                }
                nextIndex += 1
            }

            if (nextIndex - index > 1) {
                for (segmentIndex in index until nextIndex) {
                    conflicts[segments[segmentIndex].id] = SameStartConflict(clearAt)
                }
            }
            index = nextIndex
        }

        return conflicts
    }

    private fun areSortedByStartTime(segments: List<SubtitleSegment>): Boolean {
        if (segments.size <= 1) return true
        for (index in 1 until segments.size) {
            val previous = segments[index - 1]
            val current = segments[index]
            if (previous.start > current.start) return false
            if (previous.start == current.start) {
                if (previous.end > current.end) return false
                if (previous.end == current.end && previous.index > current.index) return false
            }
        }
        return true
    }

    private fun startKey(time: Double, fps: Double?): Long {
        return if (fps != null) {
            FrameClockSync.frameFor(time, fps, FrameRoundingMode.NEAREST).toLong()
        } else {
            (max(0.0, time) * 1_000_000.0).toLong()
        }
    }

    private fun shouldTrimQuantizationBoundaryOverlap(previousEnd: Double, currentStart: Double, fps: Double): Boolean {
        return !(isFrameAligned(previousEnd, fps) && isFrameAligned(currentStart, fps))
    }

    private fun isFrameAligned(time: Double, fps: Double): Boolean {
        val normalizedFps = FrameClockSync.normalizeFps(fps)
        val frameValue = max(0.0, time) * normalizedFps
        return abs(frameValue - frameValue.toLong().toDouble()) <= 0.0001 ||
            abs(frameValue - kotlin.math.round(frameValue)) <= 0.0001
    }

    private fun stableSilenceId(startFrame: Int, endFrame: Int): UUID {
        var hash = 0xcbf29ce484222325UL
        for (value in listOf(max(0, startFrame).toULong(), max(0, endFrame).toULong())) {
            var remaining = value
            repeat(8) {
                hash = hash xor (remaining and 0xffUL)
                hash *= 0x100000001b3UL
                remaining = remaining shr 8
            }
        }
        val suffix = (hash and 0x0000ffffffffffffUL).toString(16).uppercase().padStart(12, '0')
        return UUID.fromString("00000000-0000-4000-8000-$suffix")
    }

    private data class ActiveOverlapSegment(
        val id: UUID,
        val end: Double,
        val startKey: Long,
        val sameStartConflictClearsAt: Double?,
    ) {
        val sameStartConflict: Boolean
            get() = sameStartConflictClearsAt != null
    }

    private data class SameStartConflict(
        val clearsAt: Double,
    )
}
