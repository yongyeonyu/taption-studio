package com.soseolgayumossi.taption.export

import com.soseolgayumossi.taption.subtitle.SubtitleSegment
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.io.path.createTempDirectory

class BurnedSubtitleVideoExportContractTest {
    @Test
    fun cueLookupUsesInclusiveStartExclusiveEnd() {
        val cues = BurnedSubtitleVideoExportContract.buildCues(
            listOf(
                SubtitleSegment(index = 1, start = 0.0, end = 1.0, text = "First"),
                SubtitleSegment(index = 2, start = 1.0, end = 2.0, text = "Second"),
            )
        )

        assertEquals("First", BurnedSubtitleVideoExportContract.activeTextAt(cues, 0L))
        assertEquals("First", BurnedSubtitleVideoExportContract.activeTextAt(cues, 999_999L))
        assertEquals("Second", BurnedSubtitleVideoExportContract.activeTextAt(cues, 1_000_000L))
        assertNull(BurnedSubtitleVideoExportContract.activeTextAt(cues, 2_000_000L))
    }

    @Test
    fun outputFileNameIsSanitizedAndDeduplicated() {
        val baseDir = createTempDirectory(prefix = "taption-export-contract").toFile()
        try {
            File(baseDir, "DJI_001_자막입힘.mp4").writeText("existing")

            val output = BurnedSubtitleVideoExportContract.uniqueOutputFile(
                baseDirectory = baseDir,
                sourceDisplayName = "DJI:001.mp4",
            )

            assertEquals("DJI_001_자막입힘_2.mp4", output.name)
            assertTrue(output.parentFile == baseDir)
        } finally {
            baseDir.deleteRecursively()
        }
    }
}
