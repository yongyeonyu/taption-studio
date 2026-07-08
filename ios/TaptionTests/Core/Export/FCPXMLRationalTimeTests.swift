import Foundation
import Testing
@testable import Taption

struct FCPXMLRationalTimeTests {
    private typealias Time = FCPXMLRationalTime

    @Test func parsesRationalSecondsForm() {
        let parsed = Time.parseSeconds("1001/30000s")
        #expect(parsed?.numerator == 1001)
        #expect(parsed?.denominator == 30000)
    }

    @Test func parsesWholeSecondsForm() {
        #expect(Time.parseSeconds("5s")?.numerator == 5)
        #expect(Time.parseSeconds("5s")?.denominator == 1)
        #expect(Time.parseSeconds("0s")?.numerator == 0)
    }

    @Test func rejectsMalformedInput() {
        #expect(Time.parseSeconds("5") == nil)          // no trailing s
        #expect(Time.parseSeconds("") == nil)
        #expect(Time.parseSeconds("s") == nil)
        #expect(Time.parseSeconds("abc s") == nil)
        #expect(Time.parseSeconds("10/0s") == nil)      // zero denominator
        #expect(Time.parseSeconds("1/2/3s") == nil)     // too many parts
    }

    @Test func convertsToSeconds() {
        #expect(Time.seconds(fromRationalSeconds: "5s") == 5)
        #expect(Time.seconds(fromRationalSeconds: "300000/30000s") == 10)
        let ntsc = try! #require(Time.seconds(fromRationalSeconds: "1001/30000s"))
        #expect(abs(ntsc - (1001.0 / 30000.0)) < 1e-9)
    }

    @Test func convertsToFrameRoundTrippingTheFormatter() {
        // Inverse of FinalCutProjectTimebase.timeString(frame:) at 29.97/30 fps.
        #expect(Time.frame(fromRationalSeconds: "1001/30000s", fps: 29.97) == 1)
        #expect(Time.frame(fromRationalSeconds: "300000/30000s", fps: 30) == 300)
        #expect(Time.frame(fromRationalSeconds: "5s", fps: 30) == 150)
        #expect(Time.frame(fromRationalSeconds: "0s", fps: 30) == 0)
    }

    @Test func frameRejectsNonPositiveFPSAndBadInput() {
        #expect(Time.frame(fromRationalSeconds: "5s", fps: 0) == nil)
        #expect(Time.frame(fromRationalSeconds: "5s", fps: -30) == nil)
        #expect(Time.frame(fromRationalSeconds: "nope", fps: 30) == nil)
    }
}
