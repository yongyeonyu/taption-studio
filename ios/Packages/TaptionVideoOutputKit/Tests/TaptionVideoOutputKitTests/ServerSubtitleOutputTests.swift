import Foundation
import Testing
import TaptionSubtitlePolicy
@testable import TaptionVideoOutputKit

struct ServerSubtitleOutputTests {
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
