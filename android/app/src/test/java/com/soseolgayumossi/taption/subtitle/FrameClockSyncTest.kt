package com.soseolgayumossi.taption.subtitle

import org.junit.Assert.assertEquals
import org.junit.Test

class FrameClockSyncTest {
    @Test
    fun frameAdjacentRowsStayAdjacent() {
        val first = SubtitleSegment(index = 1, start = 0.0, end = 1.0, text = "First")
        val second = SubtitleSegment(index = 2, start = 1.0, end = 2.0, text = "Second")

        val overlaps = SubtitleTimelineRows.overlappingSegmentIds(listOf(first, second))

        assertEquals(emptySet<java.util.UUID>(), overlaps)
    }
}

