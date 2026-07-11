import Foundation

/// Phase 2 FCPXML *import* (open path) — the inverse of
/// `FinalCutProjectExport.makeXML`. Reconstructs the clip spine, subtitle
/// titles, cut points, and frame timebase from a Taption-authored FCPXML so a
/// project can round-trip Taption → FCPXML → Taption.
///
/// Scope (owner decision 2026-07-09): **Taption-authored round-trip first.**
/// `makeXML` emits one element per line with quoted attributes, so a line-based
/// attribute reader is sufficient and far less error-prone than a stateful SAX
/// parser. Opening arbitrary Final Cut Pro / LumaFusion FCPXML (reordered
/// attributes, multi-line elements, nested storylines) is a later slice.
///
/// Pure string + arithmetic (reuses `FCPXMLRationalTime`) so it is fully
/// unit-testable without an XML parser or a device.
nonisolated enum FinalCutProjectImport {
    nonisolated struct ParsedClip: Equatable, Sendable {
        let assetRef: String
        let name: String
        /// Sequence position (FCPXML `offset`) in frames.
        let timelineStartFrame: Int
        /// Source in-point (FCPXML `start`) in frames.
        let sourceStartFrame: Int
        let durationFrame: Int
    }

    nonisolated struct ParsedCaption: Equatable, Sendable {
        let text: String
        let lane: Int
        /// FCPXML `<title>` parent-local `offset` in frames.
        let clipLocalOffsetFrame: Int
        let durationFrame: Int
        /// `ref` of the `<asset-clip>` this title is nested in (nil if in a gap).
        let ownerAssetRef: String?
        /// Index into `clips` of the containing spine clip (nil if in a gap).
        /// Distinguishes two same-source clips that share `ownerAssetRef`.
        let ownerClipIndex: Int?
    }

    /// A confirmed cut = the boundary between two adjacent spine clips of the
    /// same source (contiguous or with a source skip). Provisional/detector cuts
    /// are re-derived on open, not carried here.
    nonisolated struct ParsedCut: Equatable, Sendable {
        let timelineFrame: Int
        let beforeAssetRef: String
        let afterAssetRef: String
        /// True when the two clips are the same source (a same-asset cut) rather
        /// than a change between different assets.
        let sameSource: Bool
    }

    nonisolated struct ParsedProject: Equatable, Sendable {
        let frameDurationSeconds: Double
        let clips: [ParsedClip]
        let captions: [ParsedCaption]
        let cuts: [ParsedCut]
        /// Asset `id` → media reference (the `<asset uid>` / `<media-rep src>`),
        /// so a clip's `assetRef` resolves to its source URL.
        let assetSources: [String: String]

        /// Frames-per-second implied by the format frame duration.
        var fps: Double { frameDurationSeconds > 0 ? 1.0 / frameDurationSeconds : 30 }
    }

    nonisolated static func parse(_ xml: String) -> ParsedProject {
        var frameDurationSeconds = 1.0 / 30.0
        var clips: [ParsedClip] = []
        var captions: [ParsedCaption] = []
        var assetSources: [String: String] = [:]
        var currentClipRef: String?
        var currentClipIndex: Int?
        // Split + trim once and reuse for both passes: over a large project
        // (thousands of caption lines) re-splitting and re-trimming the whole
        // document twice is pure duplicated work. Same lines, same order.
        let lines = xml
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        // First pass just for the format frame duration so clip frames convert
        // correctly even though <format> always precedes <spine> in our output.
        for line in lines {
            guard line.hasPrefix("<format ") else { continue }
            if let raw = attribute("frameDuration", in: line),
               let seconds = FCPXMLRationalTime.seconds(fromRationalSeconds: raw),
               seconds > 0 {
                frameDurationSeconds = seconds
            }
            break
        }

        func frames(_ raw: String?) -> Int {
            guard let raw,
                  let seconds = FCPXMLRationalTime.seconds(fromRationalSeconds: raw) else {
                return 0
            }
            return Int((seconds / frameDurationSeconds).rounded())
        }

        for line in lines {
            if line.hasPrefix("<asset ") {
                if let id = attribute("id", in: line) {
                    assetSources[id] = unescape(attribute("uid", in: line) ?? "")
                }
            } else if line.hasPrefix("<asset-clip ") {
                let ref = attribute("ref", in: line) ?? ""
                clips.append(ParsedClip(
                    assetRef: ref,
                    name: unescape(attribute("name", in: line) ?? ""),
                    timelineStartFrame: frames(attribute("offset", in: line)),
                    sourceStartFrame: frames(attribute("start", in: line)),
                    durationFrame: frames(attribute("duration", in: line))
                ))
                currentClipRef = ref
                currentClipIndex = clips.count - 1
            } else if line.hasPrefix("<gap ") {
                currentClipRef = nil
                currentClipIndex = nil
            } else if line.hasPrefix("</asset-clip>") || line.hasPrefix("</gap>") {
                currentClipRef = nil
                currentClipIndex = nil
            } else if line.hasPrefix("<title ") {
                captions.append(ParsedCaption(
                    text: unescape(attribute("name", in: line) ?? ""),
                    lane: Int(attribute("lane", in: line) ?? "") ?? 0,
                    clipLocalOffsetFrame: frames(attribute("offset", in: line)),
                    durationFrame: frames(attribute("duration", in: line)),
                    ownerAssetRef: currentClipRef,
                    ownerClipIndex: currentClipIndex
                ))
            }
        }

        return ParsedProject(
            frameDurationSeconds: frameDurationSeconds,
            clips: clips,
            captions: captions,
            cuts: cuts(from: clips),
            assetSources: assetSources
        )
    }

    /// Cut points = boundaries between adjacent spine clips. A same-asset
    /// boundary is a cut inside one source (split); a different-asset boundary is
    /// a change between sources.
    nonisolated static func cuts(from clips: [ParsedClip]) -> [ParsedCut] {
        guard clips.count > 1 else { return [] }
        var result: [ParsedCut] = []
        for index in 1..<clips.count {
            let before = clips[index - 1]
            let after = clips[index]
            result.append(ParsedCut(
                timelineFrame: after.timelineStartFrame,
                beforeAssetRef: before.assetRef,
                afterAssetRef: after.assetRef,
                sameSource: before.assetRef == after.assetRef
            ))
        }
        return result
    }

    // MARK: - Attribute reading

    /// Attribute-reader regexes are keyed only by attribute name, so the same
    /// handful of patterns (`name`, `offset`, `duration`, …) were being
    /// recompiled on every attribute read — thousands of `NSRegularExpression`
    /// compilations for a large project (41 clips × several attrs + 1925 titles
    /// × 4 attrs). Compile each pattern once, up front, and reuse it. The
    /// pattern string is byte-for-byte identical to the original, so parsing
    /// results are unchanged. `NSRegularExpression` is immutable and
    /// thread-safe once constructed. Any name outside this set (there are none
    /// today) falls through to a one-off compile, preserving old behavior.
    nonisolated(unsafe) private static let attributeRegexCache: [String: NSRegularExpression] = {
        let names = [
            "frameDuration", "id", "uid", "ref",
            "name", "offset", "start", "duration", "lane"
        ]
        var cache: [String: NSRegularExpression] = [:]
        for name in names {
            if let regex = try? NSRegularExpression(pattern: "\\b\(name)=\"([^\"]*)\"") {
                cache[name] = regex
            }
        }
        return cache
    }()

    private nonisolated static func attribute(_ name: String, in line: String) -> String? {
        guard let regex = attributeRegexCache[name]
            ?? (try? NSRegularExpression(pattern: "\\b\(name)=\"([^\"]*)\"")) else {
            return nil
        }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        guard let match = regex.firstMatch(in: line, options: [], range: range),
              match.numberOfRanges >= 2,
              let captured = Range(match.range(at: 1), in: line) else {
            return nil
        }
        return String(line[captured])
    }

    /// Reverse of the exporter's attribute escaping. `&amp;` must be replaced
    /// last so it does not re-trigger on the others' output.
    private nonisolated static func unescape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }
}
