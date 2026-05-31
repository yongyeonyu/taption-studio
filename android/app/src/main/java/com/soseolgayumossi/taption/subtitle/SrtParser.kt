package com.soseolgayumossi.taption.subtitle

import kotlin.math.max

object SrtParser {
    private val timePattern = Regex("""(\d{2}):(\d{2}):(\d{2})[,.](\d{1,3})""")

    fun parse(rawText: String): List<SubtitleSegment> {
        val normalized = rawText
            .replace("\r\n", "\n")
            .replace('\r', '\n')
        val blocks = normalized
            .split(Regex("""\n\s*\n"""))
            .map { it.trim() }
            .filter { it.isNotEmpty() }

        val parsed = mutableListOf<SubtitleSegment>()

        for (block in blocks) {
            val lines = block
                .lines()
                .map { it.trimEnd() }
                .filter { it.isNotBlank() }
            if (lines.isEmpty()) continue

            val timeLineIndex = lines.indexOfFirst { it.contains("-->") }
            if (timeLineIndex == -1) continue

            val range = parseTimeRange(lines[timeLineIndex]) ?: continue
            val textLines = lines.drop(timeLineIndex + 1)
            val text = SubtitleTextPolicy.normalizeImportedText(textLines.joinToString("\n"))
            if (text.isBlank()) continue

            val numericIndex = lines.firstOrNull()?.toIntOrNull()
            parsed += SubtitleSegment(
                index = numericIndex ?: parsed.size + 1,
                start = range.first,
                end = max(range.second, range.first + 0.001),
                text = text,
            )
        }

        return parsed
            .sortedWith(compareBy<SubtitleSegment> { it.start }.thenBy { it.end }.thenBy { it.index })
            .mapIndexed { index, segment -> segment.copy(index = index + 1) }
    }

    private fun parseTimeRange(line: String): Pair<Double, Double>? {
        val parts = line.split("-->")
        if (parts.size < 2) return null

        val start = parseTimestamp(parts[0].trim()) ?: return null
        val end = parseTimestamp(parts[1].trim()) ?: return null
        return start to end
    }

    private fun parseTimestamp(value: String): Double? {
        val match = timePattern.find(value) ?: return null
        val hours = match.groupValues[1].toInt()
        val minutes = match.groupValues[2].toInt()
        val seconds = match.groupValues[3].toInt()
        val millis = match.groupValues[4].padEnd(3, '0').take(3).toInt()
        return hours * 3600 + minutes * 60 + seconds + millis / 1000.0
    }
}

