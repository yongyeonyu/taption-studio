package com.soseolgayumossi.taption.export

import com.soseolgayumossi.taption.subtitle.SubtitleSegment
import java.io.File
import kotlin.math.max
import kotlin.math.roundToLong

internal data class BurnedSubtitleCue(
    val startTimeUs: Long,
    val endTimeUs: Long,
    val text: String,
)

internal object BurnedSubtitleVideoExportContract {
    fun buildCues(subtitles: List<SubtitleSegment>): List<BurnedSubtitleCue> {
        return subtitles
            .filter { !it.isGap && !it.isBlankSubtitle }
            .map { segment ->
                val startUs = (max(segment.start, 0.0) * 1_000_000L).roundToLong()
                val endSeconds = max(segment.end, segment.start + 0.01)
                val endUs = max(startUs + 1L, (endSeconds * 1_000_000L).roundToLong())
                BurnedSubtitleCue(
                    startTimeUs = startUs,
                    endTimeUs = endUs,
                    text = segment.text.trim(),
                )
            }
            .sortedWith(compareBy<BurnedSubtitleCue> { it.startTimeUs }.thenBy { it.endTimeUs })
    }

    fun activeTextAt(cues: List<BurnedSubtitleCue>, presentationTimeUs: Long): String? {
        if (cues.isEmpty()) return null

        var low = 0
        var high = cues.lastIndex
        var candidateIndex = -1
        while (low <= high) {
            val mid = (low + high) ushr 1
            val cue = cues[mid]
            if (cue.startTimeUs <= presentationTimeUs) {
                candidateIndex = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        if (candidateIndex < 0) return null
        val cue = cues[candidateIndex]
        return if (presentationTimeUs < cue.endTimeUs) cue.text else null
    }

    fun uniqueOutputFile(baseDirectory: File, sourceDisplayName: String, extension: String = "mp4"): File {
        val sanitizedBase = sanitizeStem(File(sourceDisplayName).nameWithoutExtension.ifBlank { sourceDisplayName })
        var candidate = File(baseDirectory, "${sanitizedBase}_자막입힘.$extension")
        var counter = 2
        while (candidate.exists()) {
            candidate = File(baseDirectory, "${sanitizedBase}_자막입힘_$counter.$extension")
            counter += 1
        }
        return candidate
    }

    fun sanitizeStem(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) {
            return "subtitle_video"
        }
        val invalidCharacters = Regex("""[\\/:*?"<>|]+""")
        val collapsedWhitespace = trimmed.replace(Regex("""\s+"""), " ")
        val sanitized = collapsedWhitespace.replace(invalidCharacters, "_").trim(' ', '_')
        return if (sanitized.isEmpty()) "subtitle_video" else sanitized
    }
}
