package com.soseolgayumossi.taption.subtitle

object SubtitleTextPolicy {
    private val whisperControlRegex = Regex("""<\|[^|>\n\r]{1,80}\|>""")

    fun normalizeImportedText(value: String): String {
        val cleaned = stripWhisperControlTokens(
            value
                .replace("\r\n", "\n")
                .replace('\r', '\n')
                .replace('\u2028', '\n')
        )

        val lines = cleaned
            .split('\n')
            .map(::collapsedInlineWhitespace)
            .filter { it.isNotEmpty() }

        return lines
            .flatMap(::splitInlineSpeakerLines)
            .joinToString("\n")
    }

    private fun stripWhisperControlTokens(value: String): String {
        return whisperControlRegex.replace(value, " ")
    }

    private fun collapsedInlineWhitespace(value: String): String {
        return value
            .trim()
            .split(Regex("[ \\t]+"))
            .filter { it.isNotEmpty() }
            .joinToString(" ")
    }

    private fun splitInlineSpeakerLines(line: String): List<String> {
        val trimmed = line.trim()
        if (!trimmed.startsWith("- ")) {
            return listOf(trimmed)
        }

        val parts = trimmed
            .split(" - ")
            .map { it.trim() }
            .filter { it.isNotEmpty() }

        if (parts.size < 2) {
            return listOf(trimmed)
        }

        return parts.map { part ->
            if (part.startsWith("-")) part else "- $part"
        }
    }
}

