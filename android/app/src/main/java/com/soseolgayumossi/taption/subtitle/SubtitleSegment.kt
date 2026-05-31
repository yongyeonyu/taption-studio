package com.soseolgayumossi.taption.subtitle

import java.util.UUID

data class SubtitleSegment(
    val id: UUID = UUID.randomUUID(),
    val index: Int,
    val start: Double,
    val end: Double,
    val text: String,
    val speaker: String? = null,
    val speakerLineAssignments: List<String?>? = null,
    val isGap: Boolean = false,
    val source: String? = null,
) {
    val isBlankSubtitle: Boolean
        get() = !isGap && text.isBlank()
}

