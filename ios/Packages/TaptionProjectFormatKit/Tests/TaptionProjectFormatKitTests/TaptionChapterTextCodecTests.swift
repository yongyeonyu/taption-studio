import Foundation
import Testing
import TaptionProjectFormatKit

struct TaptionChapterTextCodecTests {
    @Test func timestampBoundariesAndInvalidInputs() {
        for (seconds, expected) in [
            (0.0, "0:00"), (5, "0:05"), (59.999, "0:59"),
            (60, "1:00"), (3_599.999, "59:59"), (3_723, "1:02:03"),
            (-1, "0:00"), (-Double.greatestFiniteMagnitude, "0:00"),
            (Double.nan, "0:00"), (Double.infinity, "0:00")
        ] {
            #expect(TaptionChapterTextCodec.timestamp(forSeconds: seconds) == expected)
        }
    }

    @Test func largeFiniteTimestampDoesNotTrapOrTruncateHoursToInt32() {
        let hours = Int(Int32.max) + 1
        #expect(TaptionChapterTextCodec.timestamp(forSeconds: Double(hours) * 3_600)
                == "\(hours):00:00")
        let saturated = "\(Int.max / 3_600):\(String(format: "%02d", (Int.max % 3_600) / 60)):\(String(format: "%02d", Int.max % 60))"
        #expect(TaptionChapterTextCodec.timestamp(forSeconds: .greatestFiniteMagnitude)
                == saturated)
    }

    @Test func titleFlatteningFallbackAndUnicodeTruncation() {
        #expect(TaptionChapterTextCodec.singleLineText("  one\n \n two\r three  ")
                == "one two three")
        #expect(TaptionChapterTextCodec.chapterTitle(" \n ", index: 2, titlePrefix: " 챕터 ")
                == "챕터 3")
        #expect(TaptionChapterTextCodec.chapterTitle("", index: 0, titlePrefix: " \n ")
                == "Chapter 1")
        let title = String(repeating: "👩🏽‍💻", count: 101)
        #expect(TaptionChapterTextCodec.chapterTitle(title, index: 0)
                == String(repeating: "👩🏽‍💻", count: 100))
        #expect(TaptionChapterTextCodec.singleLineText(title) == title)
    }
}
