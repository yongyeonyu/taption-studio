import CoreGraphics
import TaptionCoreEngine
import XCTest
@testable import Taption

final class NLEClipTransitionProjectionSnapshotTests: XCTestCase {
    func testSameRevisionAndInputsReuseOneProjectionIdentity() {
        let clips = [clip("a", order: 0, start: 0, end: 20),
                     clip("b", order: 1, start: 20, end: 40)]
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 5
        )
        let first = NLEClipTransitionProjectionSnapshotResolver.resolve(
            clips: clips,
            transitions: [transition],
            topologyRevision: 7,
            transitionRevision: 9
        )

        let second = NLEClipTransitionProjectionSnapshotResolver.resolve(
            clips: clips,
            transitions: [transition],
            topologyRevision: 7,
            transitionRevision: 9,
            cached: first
        )

        XCTAssertEqual(second, first)
        XCTAssertEqual(second.projection.totalFrames, 35)
    }

    func testFingerprintInvalidatesTransientDurationAndClipTopologyChanges() {
        let clips = [clip("a", order: 0, start: 0, end: 20),
                     clip("b", order: 1, start: 20, end: 40)]
        let firstTransition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 5
        )
        let first = NLEClipTransitionProjectionSnapshotResolver.resolve(
            clips: clips,
            transitions: [firstTransition],
            topologyRevision: 7,
            transitionRevision: 9
        )
        let resized = NLEClipTransitionProjectionSnapshotResolver.resolve(
            clips: clips,
            transitions: [firstTransition.replacing(durationFrames: 8)],
            topologyRevision: 7,
            transitionRevision: 9,
            cached: first
        )
        let audioClip = clip(
            "b",
            order: 1,
            start: 20,
            end: 40,
            kind: .audio,
            trackType: "audio"
        )
        let topologyChanged = NLEClipTransitionProjectionSnapshotResolver.resolve(
            clips: [clips[0], audioClip],
            transitions: [firstTransition],
            topologyRevision: 7,
            transitionRevision: 9,
            cached: resized
        )

        XCTAssertNotEqual(resized.key, first.key)
        XCTAssertEqual(resized.projection.totalFrames, 32)
        XCTAssertNotEqual(topologyChanged.key, resized.key)
        XCTAssertEqual(topologyChanged.projection.clips.map(\.clip.id), ["a"])
        XCTAssertEqual(topologyChanged.projection.totalFrames, 20)
    }

    private func clip(
        _ id: String,
        order: Int,
        start: Int,
        end: Int,
        kind: MediaAssetKind = .video,
        trackType: String = "video"
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            timelineTrackType: trackType,
            order: order,
            kind: kind,
            sourceURL: nil,
            displayName: id,
            timelineStartFrame: start,
            timelineEndFrame: end,
            timelineStart: Double(start) / 30,
            timelineEnd: Double(end) / 30,
            sourceFrameCount: end - start,
            sourceDuration: Double(end - start) / 30,
            fps: 30,
            sourceSize: CGSize(width: 160, height: 90)
        )
    }
}
