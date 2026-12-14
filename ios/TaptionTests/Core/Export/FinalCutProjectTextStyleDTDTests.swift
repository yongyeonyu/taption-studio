import Foundation
import Testing
@testable import Taption

/// FCPSTY1214: FCPXML 1.10 allows `text-style-def` only inside `title` or
/// `caption`, after their `text` (`<!ELEMENT resources (asset | effect | format
/// | media | locator)*>`). Final Cut rejects a whole document that breaks the
/// DTD, so the shared subtitle style must not sit in `resources`.
struct FinalCutProjectTextStyleDTDTests {
    /// Where each `text-style-def` sits, and every `text-style` reference.
    private final class Structure: NSObject, XMLParserDelegate {
        var stack: [String] = []
        /// Parent element and the earlier children of that parent, per definition.
        var definitions: [(id: String, parent: String, earlierSiblings: [String])] = []
        var references: [String] = []
        var childrenStack: [[String]] = []

        func parser(
            _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
            qualifiedName: String?, attributes: [String: String] = [:]
        ) {
            if name == "text-style-def" {
                definitions.append((attributes["id"] ?? "", stack.last ?? "", childrenStack.last ?? []))
            }
            if name == "text-style", let ref = attributes["ref"] { references.append(ref) }
            if !childrenStack.isEmpty { childrenStack[childrenStack.count - 1].append(name) }
            stack.append(name)
            childrenStack.append([])
        }

        func parser(
            _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
        ) {
            stack.removeLast()
            childrenStack.removeLast()
        }
    }

    private func structure(of xml: String) throws -> Structure {
        let parser = XMLParser(data: Data(xml.utf8))
        let structure = Structure()
        parser.delegate = structure
        #expect(parser.parse(), "FCPXML must be well-formed")
        return structure
    }

    private let video = FinalCutProjectExportVideo(
        fileURL: URL(fileURLWithPath: "/Media/clip.mov"), duration: 10, fps: 30, width: 1920, height: 1080)
    private let subtitles = [
        SubtitleSegment(index: 1, start: 0, end: 2, text: "one"),
        SubtitleSegment(index: 2, start: 1, end: 3, text: "two"),
        SubtitleSegment(index: 3, start: 5, end: 6, text: "three")
    ]

    private func expectValidPlacement(_ xml: String, subtitleElement: String, referenceCount: Int) throws {
        let found = try structure(of: xml)
        // Defined once, never in resources, inside a subtitle element after its text.
        #expect(found.definitions.count == 1)
        let definition = try #require(found.definitions.first)
        #expect(definition.id == "ts1")
        #expect(definition.parent == subtitleElement)
        #expect(definition.earlierSiblings.contains("text"))
        #expect(!definition.earlierSiblings.contains("text-style-def"))
        // Every subtitle refers to the one definition.
        #expect(found.references.count == referenceCount)
        #expect(Set(found.references) == ["ts1"])
        let resources = try #require(xml.range(of: "<resources>")).upperBound
        let resourcesEnd = try #require(xml.range(of: "</resources>")).lowerBound
        #expect(!xml[resources..<resourcesEnd].contains("text-style"))
    }

    @Test func titleExportDefinesTheStyleInsideTheFirstTitle() throws {
        let xml = try FinalCutProjectExport.makeXML(
            video: video, subtitles: subtitles, srtSidecarURL: URL(fileURLWithPath: "/tmp/c.srt"))
        try expectValidPlacement(xml, subtitleElement: "title", referenceCount: 3)
    }

    @Test func captionExportDefinesTheStyleInsideTheFirstCaption() throws {
        let xml = try FinalCutProjectExport.makeXML(
            video: video, subtitles: subtitles, srtSidecarURL: URL(fileURLWithPath: "/tmp/c.srt"),
            mediaReferenceMode: .relativeToBundleMedia,
            subtitleRepresentation: .caption(format: .itt, languageCode: "ko"))
        try expectValidPlacement(xml, subtitleElement: "caption", referenceCount: 3)
    }

    @Test func multiclipExportWithASplitCaptionStillDefinesTheStyleOnce() throws {
        let clips = [
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/Media/a.mov"), displayName: "A",
                timelineStart: 0, sourceStart: 0, duration: 1.5),
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/Media/b.mov"), displayName: "B",
                timelineStart: 1.5, sourceStart: 0, duration: 6)
        ]
        let xml = try FinalCutProjectExport.makeXML(
            video: video, subtitles: subtitles, srtSidecarURL: URL(fileURLWithPath: "/tmp/c.srt"),
            clips: clips)
        // "one" and "two" cross the cut at 1.5 s: each is written twice.
        try expectValidPlacement(xml, subtitleElement: "title", referenceCount: 5)
    }

    @Test func exportWithoutSubtitlesHasNoDanglingStyle() throws {
        let xml = try FinalCutProjectExport.makeXML(
            video: video, subtitles: [], srtSidecarURL: URL(fileURLWithPath: "/tmp/c.srt"),
            allowsEmptySubtitles: true)
        let found = try structure(of: xml)
        #expect(found.definitions.isEmpty)
        #expect(found.references.isEmpty)
    }
}
