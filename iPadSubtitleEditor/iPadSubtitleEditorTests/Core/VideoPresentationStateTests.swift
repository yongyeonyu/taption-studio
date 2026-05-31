import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct VideoPresentationStateTests {
    @Test func formatsPlayerLabelsLikeDesktopBar() {
        let state = VideoPresentationState(
            currentTime: 666,
            duration: 1450,
            currentFrame: 39953,
            totalFrames: 86929,
            fps: 59.94,
            resolution: CGSize(width: 3840, height: 2160),
            sourceName: "TINIPING.mov",
            details: VideoFileExtendedMetadata(
                fileSizeBytes: 734_003_200,
                container: "MOV",
                codec: "HEVC / H.265",
                bitrate: 24_500_000,
                audioSummary: "1 track | AAC | 2 ch | 48.0 kHz",
                audioFormat: "AAC",
                audioSampleRate: 48_000,
                audioBitDepth: 24,
                audioChannels: 2,
                audioBitrate: 192_000,
                recordedDate: "2026-05-29 00:14:22 +0900",
                modifiedDate: "2026-05-29 00:24:22 +0900",
                createdDate: "2026-05-29 00:10:11 +0900",
                importedDate: "2026-05-29 00:12:30 +0900",
                cameraSummary: "Apple | iPhone 17 Pro",
                locationSummary: "37.33490, -122.00902 | 12.5m",
                colorPrimaries: "BT.2020",
                transferFunction: "PQ (ST 2084)",
                yCbCrMatrix: "BT.2020 | Video range",
                chromaSubsampling: "4:2:0",
                pixelFormat: "420V",
                hdrSummary: "HDR10 / PQ"
            )
        )

        #expect(state.timeText == "11:06 / 24:10")
        #expect(state.frameText == "F 39953 / 86929")
        #expect(state.sourceInfoText == "3840x2160 | 59.94fps")
    }

    @Test func videoInfoRowsExposeDesktopLikeMetadata() {
        let state = VideoPresentationState(
            currentTime: 666,
            duration: 1450,
            currentFrame: 39953,
            totalFrames: 86929,
            fps: 59.94,
            resolution: CGSize(width: 3840, height: 2160),
            sourceName: "TINIPING.mov",
            details: VideoFileExtendedMetadata(
                fileSizeBytes: 734_003_200,
                container: "MOV",
                codec: "HEVC / H.265",
                bitrate: 24_500_000,
                audioSummary: "1 track | AAC | 2 ch | 48.0 kHz",
                audioFormat: "AAC",
                audioSampleRate: 48_000,
                audioBitDepth: 24,
                audioChannels: 2,
                audioBitrate: 192_000,
                recordedDate: "2026-05-29 00:14:22 +0900",
                modifiedDate: "2026-05-29 00:24:22 +0900",
                createdDate: "2026-05-29 00:10:11 +0900",
                importedDate: "2026-05-29 00:12:30 +0900",
                cameraSummary: "Apple | iPhone 17 Pro",
                locationSummary: "37.33490, -122.00902 | 12.5m",
                colorPrimaries: "BT.2020",
                transferFunction: "PQ (ST 2084)",
                yCbCrMatrix: "BT.2020 | Video range",
                chromaSubsampling: "4:2:0",
                pixelFormat: "420V",
                hdrSummary: "HDR10 / PQ"
            )
        )

        let sections = state.videoInfoDetailSections
        let rows = state.videoInfoDetailRows

        #expect(sections.map(\.title) == [
            AppUIStrings.videoInfoFileSectionTitle,
            AppUIStrings.videoInfoTimeSectionTitle,
            AppUIStrings.videoInfoVideoSectionTitle,
            AppUIStrings.videoInfoAudioSectionTitle
        ])
        #expect(rows.map(\.title) == [
            AppUIStrings.videoInfoFileTitle,
            AppUIStrings.videoInfoFileSizeTitle,
            AppUIStrings.videoInfoContainerTitle,
            AppUIStrings.videoInfoCreatedTitle,
            AppUIStrings.videoInfoImportedTitle,
            AppUIStrings.videoInfoModifiedTitle,
            AppUIStrings.videoInfoRecordedTitle,
            AppUIStrings.videoInfoDurationTitle,
            AppUIStrings.videoInfoFramesTitle,
            AppUIStrings.videoInfoCurrentTitle,
            AppUIStrings.videoInfoResolutionTitle,
            AppUIStrings.videoInfoFPSTitle,
            AppUIStrings.videoInfoCameraTitle,
            AppUIStrings.videoInfoLocationTitle,
            AppUIStrings.videoInfoCodecTitle,
            AppUIStrings.videoInfoVideoBitrateTitle,
            AppUIStrings.videoInfoPixelFormatTitle,
            AppUIStrings.videoInfoChromaTitle,
            AppUIStrings.videoInfoColorPrimariesTitle,
            AppUIStrings.videoInfoTransferTitle,
            AppUIStrings.videoInfoYCbCrMatrixTitle,
            AppUIStrings.videoInfoHDRTitle,
            AppUIStrings.videoInfoAudioTitle,
            AppUIStrings.videoInfoAudioFormatTitle,
            AppUIStrings.videoInfoAudioSampleRateTitle,
            AppUIStrings.videoInfoAudioBitDepthTitle,
            AppUIStrings.videoInfoAudioChannelsTitle,
            AppUIStrings.videoInfoAudioBitrateTitle
        ])
        #expect(rows.first(where: { $0.id == "file" })?.value == "TINIPING.mov")
        #expect(rows.first(where: { $0.id == "file_size" })?.value == "734.00 MB")
        #expect(rows.first(where: { $0.id == "container" })?.value == "MOV")
        #expect(rows.first(where: { $0.id == "created" })?.value == "2026-05-29 00:10:11 +0900")
        #expect(rows.first(where: { $0.id == "imported" })?.value == "2026-05-29 00:12:30 +0900")
        #expect(rows.first(where: { $0.id == "modified" })?.value == "2026-05-29 00:24:22 +0900")
        #expect(rows.first(where: { $0.id == "recorded" })?.value == "2026-05-29 00:14:22 +0900")
        #expect(rows.first(where: { $0.id == "camera" })?.value == "Apple | iPhone 17 Pro")
        #expect(rows.first(where: { $0.id == "location" })?.value == "37.33490, -122.00902 | 12.5m")
        #expect(rows.first(where: { $0.id == "resolution" })?.value == "3840x2160")
        #expect(rows.first(where: { $0.id == "fps" })?.value == "59.94 fps")
        #expect(rows.first(where: { $0.id == "duration" })?.value == "24:10 (1450.0s)")
        #expect(rows.first(where: { $0.id == "frames" })?.value == "86929")
        #expect(rows.first(where: { $0.id == "current" })?.value == "11:06 / 24:10 | F 39953 / 86929")
        #expect(rows.first(where: { $0.id == "codec" })?.value == "HEVC / H.265")
        #expect(rows.first(where: { $0.id == "bitrate" })?.value == "24.50 Mbps")
        #expect(rows.first(where: { $0.id == "audio" })?.value == "1 track | AAC | 2 ch | 48.0 kHz")
        #expect(rows.first(where: { $0.id == "audio_format" })?.value == "AAC")
        #expect(rows.first(where: { $0.id == "audio_sample_rate" })?.value == "48.0 kHz")
        #expect(rows.first(where: { $0.id == "audio_bit_depth" })?.value == "24-bit")
        #expect(rows.first(where: { $0.id == "audio_channels" })?.value == "2 ch")
        #expect(rows.first(where: { $0.id == "audio_bitrate" })?.value == "192 kbps")
        #expect(rows.first(where: { $0.id == "pixel_format" })?.value == "420V")
        #expect(rows.first(where: { $0.id == "chroma" })?.value == "4:2:0")
        #expect(rows.first(where: { $0.id == "color_primaries" })?.value == "BT.2020")
        #expect(rows.first(where: { $0.id == "transfer" })?.value == "PQ (ST 2084)")
        #expect(rows.first(where: { $0.id == "ycbcr" })?.value == "BT.2020 | Video range")
        #expect(rows.first(where: { $0.id == "hdr" })?.value == "HDR10 / PQ")
    }

    @Test func sourceInfoShowsLoadingUntilMetadataArrives() {
        let state = VideoPresentationState(
            currentTime: 0,
            duration: 0,
            currentFrame: 0,
            totalFrames: 0,
            fps: 30,
            resolution: .zero,
            sourceName: "loading.mov"
        )

        #expect(state.sourceInfoText == AppUIStrings.loadingVideoInfoMessage)
        #expect(state.videoInfoDetailRows.allSatisfy { row in
            row.id == "fps" ? row.value == "30 fps" : !row.value.isEmpty
        })
        #expect(state.videoInfoDetailRows.first(where: { $0.id == "recorded" })?.value == AppUIStrings.videoInfoUnavailableValue)
        #expect(state.videoInfoDetailRows.first(where: { $0.id == "camera" })?.value == AppUIStrings.videoInfoUnavailableValue)
        #expect(state.videoInfoDetailRows.first(where: { $0.id == "location" })?.value == AppUIStrings.videoInfoUnavailableValue)
        #expect(state.videoInfoDetailRows.first(where: { $0.id == "file_size" })?.value == AppUIStrings.videoInfoUnavailableValue)
        #expect(state.videoInfoDetailRows.first(where: { $0.id == "container" })?.value == AppUIStrings.videoInfoUnavailableValue)
        #expect(state.videoInfoDetailRows.first(where: { $0.id == "codec" })?.value == AppUIStrings.videoInfoUnknownValue)
    }
}
