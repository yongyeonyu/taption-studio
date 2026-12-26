import Foundation
import Testing
import TaptionSubtitlePolicy
@testable import TaptionVideoOutputKit

struct ServerSubtitleOutputTests {
    @Test func sequentialCueSelectionPreservesOverlapOrderAndDuplicateIDs() {
        func cue(_ id: String, _ text: String, _ start: Int, _ end: Int) -> ServerSubtitleCueDTO {
            ServerSubtitleCueDTO(id: id, startSeconds: 0, endSeconds: 1, text: text,
                                 startFrame: start, endFrameExclusive: end)
        }
        let cues = [
            cue("same", "first", 0, 8),
            cue("middle", "second", 2, 7),
            cue("third", "third", 3, 6),
            cue("blank", "  \n", 0, 12),
            cue("same", "different text", 10, 12)
        ]
        var schedule = ServerSubtitleCueSchedule(cues: cues, fps: 30)
        let expected: [Int?] = [0, 0, 1, 2, 2, 2, 1, 0, nil, nil, 4, 4, nil]
        for frame in expected.indices {
            let actual = schedule.cueIndex(at: frame)
            #expect(actual == expected[frame])
        }
        #expect(cues[0].id == cues[4].id)
        #expect(cues[0].text != cues[4].text)
    }

    @Test func validatesBurnedOutputSourceAndNormalizesRequest() throws {
        let request = try ServerSubtitleOutputRequest(
            kind: .burnedVideo,
            sourceURL: URL(fileURLWithPath: "/tmp/source.mp4"),
            cues: [ServerSubtitleCueDTO(id: "1", startSeconds: 0, endSeconds: 1, text: "Hello")],
            style: ServerSubtitleStyleDTO(fontSize: 999),
            width: 1920,
            height: 1080,
            fps: 30
        )

        #expect(request.style.fontSize == 100)
        #expect(request.width == 1920)
        #expect(request.fps == 30)

        let oddCanvas = try ServerSubtitleOutputRequest(
            kind: .burnedVideo,
            sourceURL: URL(fileURLWithPath: "/tmp/source.mp4"),
            cues: request.cues,
            style: request.style,
            width: 641,
            height: 359,
            fps: 30
        )
        #expect(oddCanvas.width == 642)
        #expect(oddCanvas.height == 360)
    }

    @Test func adapterPassesRequestAndProgressToHostRenderer() async throws {
        let request = try ServerSubtitleOutputRequest(
            kind: .transparentMOV,
            cues: [ServerSubtitleCueDTO(id: "1", startSeconds: 0, endSeconds: 1, text: "Hello")],
            style: ServerSubtitleStyleDTO(),
            width: 640,
            height: 360,
            fps: 30
        )
        let adapter = ServerSubtitleVideoOutputAdapter { request, reportProgress in
            #expect(request.kind == .transparentMOV)
            await reportProgress(1)
            return URL(fileURLWithPath: "/tmp/output.mov")
        }
        let output = try await adapter.render(request: request)
        #expect(output.pathExtension == "mov")
    }

    @Test func coreTextAdapterRejectsBurnedVideoUntilSourceHostIsAdded() async throws {
        let request = try ServerSubtitleOutputRequest(
            kind: .burnedVideo,
            sourceURL: URL(fileURLWithPath: "/tmp/source.mp4"),
            cues: [ServerSubtitleCueDTO(id: "1", startSeconds: 0, endSeconds: 1, text: "Hello")],
            style: ServerSubtitleStyleDTO(),
            width: 640,
            height: 360,
            fps: 30
        )
        do {
            _ = try await ServerSubtitleVideoOutputAdapter
                .coreTextTransparentMOV()
                .render(request: request)
            Issue.record("burned output unexpectedly reached transparent host")
        } catch let error as ServerSubtitleHostRenderError {
            #expect(error == .burnedVideoRequiresSourceHost)
        }
    }
}
