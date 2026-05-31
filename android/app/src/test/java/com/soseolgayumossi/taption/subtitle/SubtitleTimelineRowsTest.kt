package com.soseolgayumossi.taption.subtitle

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SubtitleTimelineRowsTest {
    @Test
    fun insertsFrameBasedSilenceRowsBetweenSubtitles() {
        val rows = SubtitleTimelineRows.rows(
            segments = listOf(
                SubtitleSegment(index = 1, start = 1.0, end = 2.0, text = "One"),
                SubtitleSegment(index = 2, start = 4.0, end = 5.0, text = "Two"),
            ),
            duration = 6.0,
            fps = 30.0,
            includeLeading = true,
            includeTrailing = false,
        )

        assertEquals(4, rows.size)
        assertTrue(rows[0].isGap)
        assertEquals(0.0, rows[0].start, 0.0001)
        assertEquals(1.0, rows[0].end, 0.0001)
        assertTrue(rows[2].isGap)
        assertEquals(2.0, rows[2].start, 0.0001)
        assertEquals(4.0, rows[2].end, 0.0001)
    }

    @Test
    fun quantizationCorrectionTrimsSubFrameBoundaryOverlap() {
        val first = SubtitleSegment(index = 1, start = 0.0, end = 1.02, text = "First")
        val second = SubtitleSegment(index = 2, start = 1.0, end = 2.0, text = "Second")

        val corrected = SubtitleTimelineRows.correctingQuantizationOverlaps(listOf(first, second), 30.0)
        val overlaps = SubtitleTimelineRows.overlappingSegmentIds(corrected, 30.0)

        assertEquals(1.0, corrected[0].end, 0.0001)
        assertTrue(overlaps.isEmpty())
    }

    @Test
    fun importNormalizerAbsorbsUpToThreeFrameGaps() {
        val first = SubtitleSegment(index = 1, start = 0.0, end = 1.0, text = "First")
        val second = SubtitleSegment(index = 2, start = 1.1, end = 2.0, text = "Second")

        val normalized = SubtitleImportNormalizer.normalizeImportedSubtitles(
            importedSegments = listOf(first, second),
            fps = 30.0,
            hasVideoTiming = true,
        )

        assertEquals(2, normalized.size)
        assertEquals(normalized[1].start, normalized[0].end, 0.0001)
    }
}
