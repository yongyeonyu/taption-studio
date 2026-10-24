import Foundation
import FinalierProjectFormatKit

/// Parses FCPXML rational-second time strings (e.g. `"1001/30000s"`, `"5s"`,
/// `"0s"`) — the inverse of `FinalCutProjectTimebase.timeString(frame:)`.
///
/// This is a device-free building block for FCPXML *import* (Phase 2 round-trip:
/// opening a Final Cut Pro / LumaFusion FCPXML back into Taption), where clip and
/// title timing arrive as rational-second attributes and must be converted to
/// frames/seconds. Pure string + arithmetic so it is fully unit-testable without
/// an XML parser or a device.
nonisolated enum FCPXMLRationalTime {
    /// Parses a rational-second string into its reduced-or-raw numerator and
    /// denominator. Accepts `"<num>/<den>s"` and `"<num>s"` (denominator 1).
    /// Returns nil for malformed input or a zero denominator.
    nonisolated static func parseSeconds(_ raw: String) -> (numerator: Int, denominator: Int)? {
        TaptionFCPXMLRationalTimeCodec.parseSeconds(raw)
    }

    /// The value in seconds, or nil if the string is malformed.
    nonisolated static func seconds(fromRationalSeconds raw: String) -> Double? {
        TaptionFCPXMLRationalTimeCodec.seconds(fromRationalSeconds: raw)
    }

    /// The nearest frame index at `fps`, or nil if the string is malformed or
    /// `fps` is non-positive.
    nonisolated static func frame(fromRationalSeconds raw: String, fps: Double) -> Int? {
        guard fps > 0, let seconds = seconds(fromRationalSeconds: raw) else { return nil }
        return FrameTimeQuantizer.frame(for: seconds, fps: fps, mode: .nearest)
    }
}
