import Foundation
import FinalierProjectFormatKit
import Testing
@testable import Taption

struct TaptionEditEnvironmentTests {
    private func fullEnvironment() -> TaptionEditEnvironment {
        TaptionEditEnvironment(
            schemaVersion: TaptionEditEnvironment.currentSchemaVersion,
            editor: .init(
                lastPlayheadFrame: 2700,
                selectedNLEClipID: "clip_7",
                subtitleStorage: "external_srt",
                subtitleSRTPath: "captions.srt",
                subtitleSegmentCount: 48,
                canvasDisplay: .init(
                    resolutionPreset: "hd1080",
                    aspectRatioPreset: "r16x9",
                    fitMethod: "fit",
                    customWidth: 1920,
                    customHeight: 1080,
                    customAspectWidth: 16,
                    customAspectHeight: 9
                )
            ),
            media: .init(
                mediaSource: "photos_direct",
                photoLibraryIdentifier: "ph://ABC123",
                securityScopedBookmarkBase64: "Zm9vYmFy"
            ),
            sttTracks: [.init(id: "t1", provider: "apple", signature: "sig1")],
            vad: .init(enabled: true, threshold: 0.6, minSilenceSeconds: 0.3, waveformDownsample: 4)
        )
    }

    @Test func roundTripPreservesAllFieldsIncludingAcronyms() throws {
        let env = fullEnvironment()
        let decoded = try TaptionEditEnvironment.decode(from: env.encoded())
        #expect(decoded == env)
        // The acronym fields are exactly the ones a snake_case key strategy would
        // corrupt on round-trip, so assert them explicitly.
        #expect(decoded.editor?.selectedNLEClipID == "clip_7")
        #expect(decoded.editor?.subtitleSRTPath == "captions.srt")
        #expect(decoded.resolvedSTTTracks.map(\.id) == ["t1"])
    }

    @Test func onDiskKeysAreExplicitSnakeCase() throws {
        let json = String(data: try fullEnvironment().encoded(), encoding: .utf8) ?? ""
        for key in [
            "schema_version",
            "last_playhead_frame",
            "selected_nle_clip_id",
            "subtitle_srt_path",
            "photo_library_identifier",
            "stt_tracks",
            "min_silence_seconds",
            "custom_aspect_width"
        ] {
            #expect(json.contains(key))
        }
    }

    @Test func partialFileDecodesGracefully() throws {
        let data = Data(#"{"schema_version":"TaptionEditEnvironment.v1"}"#.utf8)
        let env = try TaptionEditEnvironment.decode(from: data)
        #expect(env.schemaVersion == "TaptionEditEnvironment.v1")
        #expect(env.editor == nil)
        #expect(env.media == nil)
        #expect(env.vad == nil)
        #expect(env.resolvedSTTTracks.isEmpty) // missing stt_tracks -> []
    }

    @Test func missingOptionalKeysAreNil() throws {
        let data = Data(#"{"schema_version":"v","editor":{"selected_nle_clip_id":"c1"}}"#.utf8)
        let env = try TaptionEditEnvironment.decode(from: data)
        #expect(env.editor?.selectedNLEClipID == "c1")
        #expect(env.editor?.lastPlayheadFrame == nil)
        #expect(env.editor?.canvasDisplay == nil)
    }

    @Test func emptyHasCurrentVersionAndNoTracks() {
        let env = TaptionEditEnvironment.empty
        #expect(env.schemaVersion == TaptionEditEnvironment.currentSchemaVersion)
        #expect(env.resolvedSTTTracks.isEmpty)
        #expect(env.editor == nil)
    }
}
