import Foundation
import TaptionCoreEngine

/// Phase 2 FCPXML *import* (open path) — the inverse of
/// `FinalCutProjectExport.makeXML`. Reconstructs the clip spine, subtitle
/// titles, cut points, and frame timebase from a Taption-authored FCPXML so a
/// project can round-trip Taption → FCPXML → Taption.
///
/// The element tokenizer is formatting-independent: adjacent tags on one line,
/// tags split across lines and reordered attributes all produce the same token
/// stream. This keeps the frame reconstruction pure and device-free while still
/// accepting standard FCPXML rather than only Taption's pretty-printed output.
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
        /// REVFIX1128 #9: timeline start of the containing `<gap>` (its
        /// `offset` minus its `start`), nil when the caption is in a clip.
        var gapTimelineStartFrame: Int? = nil
    }

    nonisolated struct ParsedTransition: Equatable, Sendable {
        let leftClipIndex: Int
        let rightClipIndex: Int
        let durationFrame: Int
        let videoEffectName: String?
        let audioEffectName: String?

        var supportedVideoKind: NLEClipTransition.Kind? {
            NLEClipTransitionFCPXMLCodec.kind(
                matchingVideoEffectName: videoEffectName
            )
        }

        var isSupportedDissolve: Bool {
            supportedVideoKind == .dissolve
        }

        var hasSupportedAudioCrossfade: Bool {
            NLEClipTransitionFCPXMLCodec.hasSupportedAudioCrossfade(
                named: audioEffectName
            )
        }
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
        let transitions: [ParsedTransition]
        /// Asset `id` → media reference (the `<asset uid>` / `<media-rep src>`),
        /// so a clip's `assetRef` resolves to its source URL.
        let assetSources: [String: String]

        /// Frames-per-second implied by the format frame duration.
        var fps: Double { frameDurationSeconds > 0 ? 1.0 / frameDurationSeconds : 30 }
    }

    private struct PendingParsedTransition {
        let leftClipIndex: Int
        let durationFrame: Int
        let transitionName: String
        var videoEffectName: String?
        var audioEffectName: String?

        func resolved(rightClipIndex: Int) -> ParsedTransition {
            ParsedTransition(
                leftClipIndex: leftClipIndex,
                rightClipIndex: rightClipIndex,
                durationFrame: durationFrame,
                videoEffectName: videoEffectName ?? transitionName,
                audioEffectName: audioEffectName
            )
        }
    }

    nonisolated static func parse(_ xml: String) -> ParsedProject {
        var frameDurationSeconds = 1.0 / 30.0
        var clips: [ParsedClip] = []
        var captions: [ParsedCaption] = []
        var transitions: [ParsedTransition] = []
        var assetSources: [String: String] = [:]
        var effectNameByID: [String: String] = [:]
        var currentClipRef: String?
        var currentClipIndex: Int?
        var currentGapTimelineStartFrame: Int?
        var clipHasExplicitOffset: [Bool] = []
        var pendingTransition: PendingParsedTransition?
        // Tokenize once and reuse for both passes. Element boundaries, not line
        // breaks, are the XML contract: Final Cut may place several elements on
        // one line or split one element's attributes across multiple lines.
        let elements = elementTokens(in: xml)
        // First pass just for the format frame duration so clip frames convert
        // correctly even though <format> always precedes <spine> in our output.
        for element in elements {
            guard let tag = elementTag(in: element), !tag.isClosing else { continue }
            if tag.name == "format" {
                if let raw = attribute("frameDuration", in: element),
                   let seconds = FCPXMLRationalTime.seconds(fromRationalSeconds: raw),
                   seconds > 0 {
                    frameDurationSeconds = seconds
                }
            } else if tag.name == "effect",
                      let id = attribute("id", in: element) {
                let name = unescape(attribute("name", in: element) ?? "")
                let uid = unescape(attribute("uid", in: element) ?? "")
                effectNameByID[id] = name.isEmpty ? uid : name
            }
        }

        func frames(_ raw: String?) -> Int {
            guard let raw,
                  let seconds = FCPXMLRationalTime.seconds(fromRationalSeconds: raw) else {
                return 0
            }
            return Int((seconds / frameDurationSeconds).rounded())
        }

        for element in elements {
            guard let tag = elementTag(in: element) else { continue }
            if tag.isClosing {
                if tag.name == "asset-clip" || tag.name == "gap" {
                    currentClipRef = nil
                    currentClipIndex = nil
                    currentGapTimelineStartFrame = nil
                }
                continue
            }
            if tag.name == "asset" {
                if let id = attribute("id", in: element) {
                    assetSources[id] = unescape(attribute("uid", in: element) ?? "")
                }
            } else if tag.name == "asset-clip" {
                let ref = attribute("ref", in: element) ?? ""
                let hasExplicitOffset = attribute("offset", in: element) != nil
                clips.append(ParsedClip(
                    assetRef: ref,
                    name: unescape(attribute("name", in: element) ?? ""),
                    timelineStartFrame: frames(attribute("offset", in: element)),
                    sourceStartFrame: frames(attribute("start", in: element)),
                    durationFrame: frames(attribute("duration", in: element))
                ))
                clipHasExplicitOffset.append(hasExplicitOffset)
                currentClipRef = ref
                currentClipIndex = clips.count - 1
                if let completedTransition = pendingTransition,
                   completedTransition.leftClipIndex == clips.count - 2 {
                    transitions.append(completedTransition.resolved(
                        rightClipIndex: clips.count - 1
                    ))
                    pendingTransition = nil
                }
            } else if tag.name == "transition" {
                pendingTransition = PendingParsedTransition(
                    leftClipIndex: clips.count - 1,
                    durationFrame: max(0, frames(attribute("duration", in: element))),
                    transitionName: unescape(attribute("name", in: element) ?? ""),
                    videoEffectName: nil,
                    audioEffectName: nil
                )
                currentClipRef = nil
                currentClipIndex = nil
            } else if tag.name == "filter-video", var updated = pendingTransition {
                let ref = attribute("ref", in: element) ?? ""
                let explicitName = unescape(attribute("name", in: element) ?? "")
                updated.videoEffectName = explicitName.isEmpty
                    ? effectNameByID[ref]
                    : explicitName
                pendingTransition = updated
            } else if tag.name == "filter-audio", var updated = pendingTransition {
                let ref = attribute("ref", in: element) ?? ""
                let explicitName = unescape(attribute("name", in: element) ?? "")
                updated.audioEffectName = explicitName.isEmpty
                    ? effectNameByID[ref]
                    : explicitName
                pendingTransition = updated
            } else if tag.name == "gap" {
                currentClipRef = nil
                currentClipIndex = nil
                // A nested caption's offset is gap-local; keep where the gap
                // sits so it does not land at the sequence start on reopen.
                currentGapTimelineStartFrame = frames(attribute("offset", in: element))
                    - frames(attribute("start", in: element))
            } else if tag.name == "title" || tag.name == "caption" {
                // `<caption>` is what the editable-caption export writes.
                captions.append(ParsedCaption(
                    text: unescape(attribute("name", in: element) ?? ""),
                    lane: Int(attribute("lane", in: element) ?? "") ?? 0,
                    clipLocalOffsetFrame: frames(attribute("offset", in: element)),
                    durationFrame: frames(attribute("duration", in: element)),
                    ownerAssetRef: currentClipRef,
                    ownerClipIndex: currentClipIndex,
                    gapTimelineStartFrame: currentClipIndex == nil ? currentGapTimelineStartFrame : nil
                ))
            }
        }

        // Standard FCPXML permits implicit spine placement. A transition between
        // adjacent clips overlaps the previous tail and next head by its exact
        // duration; explicit offsets remain authoritative.
        for index in clips.indices where index > 0 && !clipHasExplicitOffset[index] {
            let previous = clips[index - 1]
            let overlap = transitions.first {
                $0.leftClipIndex == index - 1 && $0.rightClipIndex == index
            }?.durationFrame ?? 0
            clips[index] = ParsedClip(
                assetRef: clips[index].assetRef,
                name: clips[index].name,
                timelineStartFrame: max(
                    0,
                    previous.timelineStartFrame + previous.durationFrame - overlap
                ),
                sourceStartFrame: clips[index].sourceStartFrame,
                durationFrame: clips[index].durationFrame
            )
        }

        return ParsedProject(
            frameDurationSeconds: frameDurationSeconds,
            clips: clips,
            captions: captions,
            cuts: cuts(from: clips, transitions: transitions),
            transitions: transitions,
            assetSources: assetSources
        )
    }

    /// Cut points = boundaries between adjacent spine clips. A same-asset
    /// boundary is a cut inside one source (split); a different-asset boundary is
    /// a change between sources.
    nonisolated static func cuts(
        from clips: [ParsedClip],
        transitions: [ParsedTransition] = []
    ) -> [ParsedCut] {
        guard clips.count > 1 else { return [] }
        var result: [ParsedCut] = []
        for index in 1..<clips.count {
            let before = clips[index - 1]
            let after = clips[index]
            let transition = transitions.first {
                $0.leftClipIndex == index - 1 && $0.rightClipIndex == index
            }
            result.append(ParsedCut(
                timelineFrame: transition.map {
                    after.timelineStartFrame + ($0.durationFrame / 2)
                } ?? after.timelineStartFrame,
                beforeAssetRef: before.assetRef,
                afterAssetRef: after.assetRef,
                sameSource: before.assetRef == after.assetRef
            ))
        }
        return result
    }

    // MARK: - Attribute reading

    private struct ElementTag {
        let name: String
        let isClosing: Bool
    }

    /// Returns every markup token in document order without assigning meaning
    /// to line breaks. Literal `>` characters are invalid inside a quoted XML
    /// attribute and must be escaped, so the first closing bracket is a complete
    /// element boundary for valid FCPXML.
    private nonisolated static func elementTokens(in xml: String) -> [String] {
        var result: [String] = []
        var cursor = xml.startIndex
        while let start = xml[cursor...].firstIndex(of: "<"),
              let end = xml[start...].firstIndex(of: ">") {
            result.append(String(xml[start...end]))
            cursor = xml.index(after: end)
        }
        return result
    }

    private nonisolated static func elementTag(in element: String) -> ElementTag? {
        guard let opening = element.firstIndex(of: "<") else { return nil }
        var cursor = element.index(after: opening)
        while cursor < element.endIndex, element[cursor].isWhitespace {
            cursor = element.index(after: cursor)
        }
        let isClosing = cursor < element.endIndex && element[cursor] == "/"
        if isClosing {
            cursor = element.index(after: cursor)
            while cursor < element.endIndex, element[cursor].isWhitespace {
                cursor = element.index(after: cursor)
            }
        }
        let start = cursor
        while cursor < element.endIndex {
            let character = element[cursor]
            guard character.isLetter || character.isNumber
                    || character == "-" || character == "_" || character == ":" else {
                break
            }
            cursor = element.index(after: cursor)
        }
        guard start < cursor else { return nil }
        return ElementTag(name: String(element[start..<cursor]), isClosing: isClosing)
    }

    /// Attribute-reader regexes are keyed only by attribute name, so the same
    /// handful of patterns (`name`, `offset`, `duration`, …) were being
    /// recompiled on every attribute read — thousands of `NSRegularExpression`
    /// compilations for a large project (41 clips × several attrs + 1925 titles
    /// × 4 attrs). Compile each pattern once, up front, and reuse it. The
    /// pattern string is byte-for-byte identical to the original, so parsing
    /// results are unchanged. `NSRegularExpression` is immutable and
    /// thread-safe once constructed. Any name outside this set (there are none
    /// today) falls through to a one-off compile, preserving old behavior.
    private static let attributeRegexCache: [String: NSRegularExpression] = {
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
