package com.soseolgayumossi.taption.subtitle

import org.junit.Assert.assertEquals
import org.junit.Test

class SrtParserTest {
    @Test
    fun parserNormalizesTextAndReindexesRows() {
        val raw = """
            5
            00:00:01,000 --> 00:00:02,000
            Hello   world
            
            9
            00:00:02.000 --> 00:00:03.000
            - A - B
        """.trimIndent()

        val parsed = SrtParser.parse(raw)

        assertEquals(2, parsed.size)
        assertEquals(1, parsed[0].index)
        assertEquals("Hello world", parsed[0].text)
        assertEquals("- A\n- B", parsed[1].text)
    }
}

