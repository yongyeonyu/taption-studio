package com.soseolgayumossi.taption.subtitle

import java.util.UUID
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

enum class FrameRoundingMode {
    FLOOR,
    NEAREST,
    CEIL,
}

object FrameClockSync {
    const val DEFAULT_FPS = 30.0

    fun normalizeFps(value: Double): Double {
        if (!value.isFinite() || value <= 0) {
            return DEFAULT_FPS
        }
        return value.coerceIn(1.0, 240.0)
    }

    fun frameFor(time: Double, fps: Double, mode: FrameRoundingMode = FrameRoundingMode.NEAREST): Int {
        val safeTime = if (time.isFinite()) max(0.0, time) else 0.0
        val frameValue = safeTime * normalizeFps(fps)
        return max(
            0,
            when (mode) {
                FrameRoundingMode.FLOOR -> kotlin.math.floor(frameValue + 0.000001).toInt()
                FrameRoundingMode.NEAREST -> kotlin.math.floor(frameValue + 0.5).toInt()
                FrameRoundingMode.CEIL -> kotlin.math.ceil(frameValue - 0.000001).toInt()
            }
        )
    }

    fun timeFor(frame: Int, fps: Double): Double {
        return max(frame, 0) / normalizeFps(fps)
    }

    fun frameCount(duration: Double, fps: Double): Int {
        val safeDuration = if (duration.isFinite()) max(0.0, duration) else 0.0
        return max(0, (safeDuration * normalizeFps(fps)).roundToInt())
    }

    fun clampedFrame(frame: Int, totalFrames: Int): Int {
        return if (totalFrames > 0) {
            frame.coerceIn(0, totalFrames)
        } else {
            max(0, frame)
        }
    }

    fun snappedTime(time: Double, fps: Double): Double {
        return timeFor(frameFor(time, fps), fps)
    }

    fun segmentFrameRange(segment: SubtitleSegment, fps: Double): IntRange {
        val startFrame = frameFor(segment.start, fps, FrameRoundingMode.FLOOR)
        val endFrame = max(startFrame + 1, frameFor(segment.end, fps, FrameRoundingMode.CEIL))
        return startFrame..endFrame
    }

    fun maxUpperFrame(subtitles: List<SubtitleSegment>, fps: Double): Int {
        var maxUpperFrame = 0
        for (subtitle in subtitles) {
            val range = segmentFrameRange(subtitle, fps)
            if (range.last > maxUpperFrame) {
                maxUpperFrame = range.last
            }
        }
        return maxUpperFrame
    }

    fun activeSegmentId(subtitles: List<SubtitleSegment>, currentFrame: Int, fps: Double): UUID? {
        if (subtitles.isEmpty()) return null

        val normalizedFps = normalizeFps(fps)
        val normalizedCurrentFrame = max(0, currentFrame)
        val orderedFrameRanges = mutableListOf<FrameRangeSnapshot>()
        var isLikelySorted = true
        var previousStart = Double.NEGATIVE_INFINITY
        var previousIndex = Int.MIN_VALUE

        for (segment in subtitles) {
            if (segment.isGap) continue
            val range = segmentFrameRange(segment, normalizedFps)
            orderedFrameRanges += FrameRangeSnapshot(
                id = segment.id,
                index = segment.index,
                lower = range.first,
                upper = range.last,
            )

            if (normalizedCurrentFrame >= range.first && normalizedCurrentFrame < range.last) {
                return segment.id
            }

            if (isLikelySorted) {
                if (segment.start < previousStart || (segment.start == previousStart && segment.index < previousIndex)) {
                    isLikelySorted = false
                }
            }

            previousStart = segment.start
            previousIndex = segment.index
        }

        if (orderedFrameRanges.isEmpty() || isLikelySorted) {
            return null
        }

        val sortedRanges = orderedFrameRanges.sortedWith(compareBy<FrameRangeSnapshot> { it.lower }.thenBy { it.index })
        var low = 0
        var high = sortedRanges.lastIndex
        while (low <= high) {
            val mid = (low + high) / 2
            val range = sortedRanges[mid]
            when {
                normalizedCurrentFrame < range.lower -> high = mid - 1
                normalizedCurrentFrame >= range.upper -> low = mid + 1
                else -> return range.id
            }
        }
        return null
    }

    fun clockText(frame: Int, fps: Double): String {
        return clockTextSeconds(timeFor(frame, fps))
    }

    fun clockTextMillis(milliseconds: Long): String {
        val safe = if (milliseconds > 0) milliseconds else 0L
        return clockTextSeconds(safe / 1000.0)
    }

    private fun clockTextSeconds(value: Double): String {
        val totalSeconds = max(0.0, value).toInt()
        val hours = totalSeconds / 3600
        val minutes = (totalSeconds % 3600) / 60
        val seconds = totalSeconds % 60
        return if (hours > 0) {
            "%02d:%02d:%02d".format(hours, minutes, seconds)
        } else {
            "%02d:%02d".format(minutes, seconds)
        }
    }

    private data class FrameRangeSnapshot(
        val id: UUID,
        val index: Int,
        val lower: Int,
        val upper: Int,
    )
}

