import AVFoundation
import CoreMedia
import Foundation
import Testing
@testable import Taption

/// Owner (build 38, 영상 정보): "정보없음이 너무 많이 뜨는데 정보확인해서 표시."
///
/// The table below is the contract for every row the popup can show:
///
/// | Row | Source | Rule |
/// |---|---|---|
/// | file, duration, frames, current, resolution, fps | stage-1 core load | always shown |
/// | container, codec, colour, chroma, pixel format, HDR | stage-1 format description | value, else `Checking…` while staged, else 정보없음 |
/// | file size, dates, bit rate, audio | stage-2 supplement | value, else `Checking…` while staged, else 정보없음 |
/// | recording date, camera, GPS | container provenance | shown only when the file carries it |
/// | audio per-field rows | audio track | dropped when the source has no audio track |
/// | audio bit depth | PCM only | dropped for compressed audio, which has no bit depth |
struct VideoInfoMetadataFieldResolutionTests {
    // MARK: Codec configuration records

    @Test func avcConfigurationRecordResolvesChromaAndBitDepthForTheHighProfileFamily() {
        // avcC: version, profile 100 (High), compat, level, lengthSize,
        // 1 SPS (2 bytes), 1 PPS (2 bytes), then chroma/bit-depth trailer.
        let record = Data([
            0x01, 100, 0x00, 0x28, 0xFF,
            0xE1, 0x00, 0x02, 0x67, 0x64,
            0x01, 0x00, 0x02, 0x68, 0xEE,
            0xFD, 0xF8, 0xF8, 0x00
        ])

        let parameters = VideoFileMetadata.videoCodingParameters(
            fromSampleDescriptionAtoms: ["avcC": record]
        )

        #expect(parameters.chromaSubsampling == "4:2:0")
        #expect(parameters.bitDepth == 8)
    }

    @Test func avcConfigurationRecordReadsTenBitFourTwoTwo() {
        let record = Data([
            0x01, 122, 0x00, 0x28, 0xFF,
            0xE1, 0x00, 0x02, 0x67, 0x7A,
            0x01, 0x00, 0x02, 0x68, 0xEE,
            0xFC | 0x02, 0xF8 | 0x02, 0xF8 | 0x02, 0x00
        ])

        let parameters = VideoFileMetadata.videoCodingParameters(
            fromSampleDescriptionAtoms: ["avcC": record]
        )

        #expect(parameters.chromaSubsampling == "4:2:2")
        #expect(parameters.bitDepth == 10)
    }

    /// VideoToolbox (every iPhone recording, and `AVAssetWriter` output) ends
    /// the record after the PPS array with no chroma/bit-depth trailer. High
    /// profile is 4:2:0 8-bit by definition, so the row still resolves.
    @Test func avcHighProfileWithoutTrailerFallsBackToTheProfileDefinition() {
        let record = Data([
            0x01, 100, 0x00, 0x0B, 0xFF,
            0xE1, 0x00, 0x02, 0x67, 0x64,
            0x01, 0x00, 0x02, 0x68, 0xEE
        ])

        let parameters = VideoFileMetadata.videoCodingParameters(
            fromSampleDescriptionAtoms: ["avcC": record]
        )

        #expect(parameters.chromaSubsampling == "4:2:0")
        #expect(parameters.bitDepth == 8)
    }

    @Test func avcBaselineAndMainProfilesAreFourTwoZeroEightBitBySpecification() {
        for profile in [66, 77, 88] {
            let record = Data([0x01, UInt8(profile), 0x00, 0x1F, 0xFF, 0xE0])

            let parameters = VideoFileMetadata.videoCodingParameters(
                fromSampleDescriptionAtoms: ["avcC": record]
            )

            #expect(parameters.chromaSubsampling == "4:2:0")
            #expect(parameters.bitDepth == 8)
        }
    }

    @Test func truncatedConfigurationRecordsStayUnknownInsteadOfGuessing() {
        #expect(
            VideoFileMetadata.videoCodingParameters(fromSampleDescriptionAtoms: ["avcC": Data([0x01, 100])])
                == VideoCodingParameters()
        )
        #expect(
            VideoFileMetadata.videoCodingParameters(fromSampleDescriptionAtoms: ["hvcC": Data([0x01, 0x01])])
                == VideoCodingParameters()
        )
        #expect(
            VideoFileMetadata.videoCodingParameters(fromSampleDescriptionAtoms: [:])
                == VideoCodingParameters()
        )
    }

    @Test func hevcConfigurationRecordResolvesChromaAndBitDepth() {
        var bytes = [UInt8](repeating: 0xFF, count: 23)
        bytes[0] = 0x01
        bytes[16] = 0xFC | 0x01
        bytes[17] = 0xF8 | 0x02
        bytes[18] = 0xF8 | 0x02

        let parameters = VideoFileMetadata.videoCodingParameters(
            fromSampleDescriptionAtoms: ["hvcC": Data(bytes)]
        )

        #expect(parameters.chromaSubsampling == "4:2:0")
        #expect(parameters.bitDepth == 10)
    }

    @Test func av1ConfigurationRecordResolvesChromaAndBitDepth() {
        // seq_profile 0, high_bitdepth 0, subsampling x/y set -> 4:2:0 8-bit.
        let eightBit = VideoFileMetadata.videoCodingParameters(
            fromSampleDescriptionAtoms: ["av1C": Data([0x81, 0x00, 0x0C])]
        )
        #expect(eightBit.chromaSubsampling == "4:2:0")
        #expect(eightBit.bitDepth == 8)

        // seq_profile 2 with high_bitdepth + twelve_bit, 4:4:4.
        let twelveBit = VideoFileMetadata.videoCodingParameters(
            fromSampleDescriptionAtoms: ["av1C": Data([0x81, 0x40, 0x60])]
        )
        #expect(twelveBit.chromaSubsampling == "4:4:4")
        #expect(twelveBit.bitDepth == 12)

        let monochrome = VideoFileMetadata.videoCodingParameters(
            fromSampleDescriptionAtoms: ["av1C": Data([0x81, 0x00, 0x1C])]
        )
        #expect(monochrome.chromaSubsampling == "4:0:0")
    }

    // MARK: Real asset

    @Test func h264FixtureFillsTheRowsThatUsedToReadInformationUnavailable() async throws {
        let url = try await Self.writeH264Fixture(name: "video_info_rows")
        defer { try? FileManager.default.removeItem(at: url) }

        let metadata = await VideoFileMetadata.load(from: AVURLAsset(url: url))
        let details = metadata.details

        #expect(details.isAwaitingSupplement == false)
        #expect(details.container == "MP4")
        #expect(details.codec?.contains("H.264") == true)
        #expect(details.chromaSubsampling == "4:2:0")
        #expect(details.videoBitDepth == 8)
        #expect(details.pixelFormat == "yuv420p")
        // Neither the encoder name nor a decoded-buffer guess.
        #expect(details.pixelFormat?.contains("H.264") == false)
        #expect(details.hdrSummary != nil)
        #expect((details.fileSizeBytes ?? 0) > 0)
        #expect(details.createdDate != nil)
        #expect(details.modifiedDate != nil)
        #expect(details.audioTrackCount == 0)
        #expect(details.audioSummary == AppUIStrings.videoInfoNoAudioTrackValue)

        let state = Self.state(details: details, sourceName: url.lastPathComponent)
        let rows = state.videoInfoDetailRows
        let unavailableRowIDs = rows
            .filter { $0.value == AppUIStrings.videoInfoUnavailableValue }
            .map(\.id)

        // A silent H.264 fixture declares no colour tags and no audio track;
        // everything else must resolve.
        #expect(Set(unavailableRowIDs).isSubset(of: ["color_primaries", "transfer", "ycbcr"]))
        #expect(rows.contains { $0.id == "chroma" && $0.value == "4:2:0" })
        #expect(rows.contains { $0.id == "pixel_format" && $0.value == "yuv420p" })
        #expect(rows.contains { $0.id == "hdr" && $0.value == "SDR" })
        #expect(rows.contains { $0.id == "audio" })
        #expect(!rows.contains { $0.id == "audio_format" })
        #expect(!rows.contains { $0.id == "audio_bit_depth" })
        #expect(!rows.contains { $0.id == "camera" })
        #expect(!rows.contains { $0.id == "location" })
        #expect(!rows.contains { $0.value == AppUIStrings.videoInfoCheckingValue })
    }

    @Test func stageOneCoreLoadAlreadyCarriesCodecContainerAndPixelDetails() async throws {
        let url = try await Self.writeH264Fixture(name: "video_info_core")
        defer { try? FileManager.default.removeItem(at: url) }

        let core = await VideoFileMetadata.loadCore(from: AVURLAsset(url: url))
        let details = core.metadata.details

        #expect(core.hasVideoTrack)
        #expect(details.isAwaitingSupplement)
        #expect(details.container == "MP4")
        #expect(details.codec?.contains("H.264") == true)
        #expect(details.chromaSubsampling == "4:2:0")
        #expect(details.pixelFormat == "yuv420p")
        #expect(details.hdrSummary == "SDR")

        // Supplement-owned rows say "Checking…" while that second load runs.
        let rows = Self.state(details: details, sourceName: url.lastPathComponent).videoInfoDetailRows
        #expect(rows.first { $0.id == "file_size" }?.value == AppUIStrings.videoInfoCheckingValue)
        #expect(rows.first { $0.id == "bitrate" }?.value == AppUIStrings.videoInfoCheckingValue)
        #expect(rows.first { $0.id == "audio" }?.value == AppUIStrings.videoInfoCheckingValue)
        #expect(!rows.contains { $0.value == AppUIStrings.videoInfoUnavailableValue })
    }

    // MARK: Row availability policy

    @Test func absentProvenanceRowsAreDroppedInsteadOfPrintingUnknown() {
        var details = VideoFileExtendedMetadata.empty
        details.container = "MOV"
        details.codec = "H.264 / AVC"
        details.audioTrackCount = 1
        details.audioSummary = "1 track | AAC | 2 ch | 48.0 kHz"

        let rows = Self.state(details: details, sourceName: "clip.mov").videoInfoDetailRows
        let rowIDs = rows.map(\.id)

        #expect(!rowIDs.contains("recorded"))
        #expect(!rowIDs.contains("camera"))
        #expect(!rowIDs.contains("location"))
        #expect(!rowIDs.contains("created"))
        #expect(!rowIDs.contains("imported"))
        #expect(!rowIDs.contains("modified"))
        #expect(rowIDs.contains("codec"))
        #expect(rowIDs.contains("container"))
    }

    @Test func provenanceRowsReturnAsSoonAsTheFileCarriesThem() {
        var details = VideoFileExtendedMetadata.empty
        details.recordedDate = "2026-05-29 00:14:22 +0900"
        details.cameraSummary = "Apple | iPhone 17 Pro"
        details.locationSummary = "37.33490, -122.00902"
        details.createdDate = "2026-05-29 00:10:11 +0900"

        let rows = Self.state(details: details, sourceName: "IMG_0001.MOV").videoInfoDetailRows

        #expect(rows.first { $0.id == "recorded" }?.value == "2026-05-29 00:14:22 +0900")
        #expect(rows.first { $0.id == "camera" }?.value == "Apple | iPhone 17 Pro")
        #expect(rows.first { $0.id == "location" }?.value == "37.33490, -122.00902")
        #expect(rows.first { $0.id == "created" }?.value == "2026-05-29 00:10:11 +0900")
    }

    @Test func silentSourceDropsPerFieldAudioRowsAndKeepsOneSummary() {
        var details = VideoFileExtendedMetadata.empty
        details.audioTrackCount = 0
        details.audioSummary = AppUIStrings.videoInfoNoAudioTrackValue

        let rows = Self.state(details: details, sourceName: "silent.mp4").videoInfoDetailRows
        let rowIDs = rows.map(\.id)

        #expect(rows.first { $0.id == "audio" }?.value == AppUIStrings.videoInfoNoAudioTrackValue)
        #expect(!rowIDs.contains("audio_format"))
        #expect(!rowIDs.contains("audio_sample_rate"))
        #expect(!rowIDs.contains("audio_channels"))
        #expect(!rowIDs.contains("audio_bitrate"))
        #expect(!rowIDs.contains("audio_bit_depth"))
    }

    @Test func compressedAudioDropsOnlyTheBitDepthRow() {
        var details = VideoFileExtendedMetadata.empty
        details.audioTrackCount = 1
        details.audioSummary = "1 track | AAC | 2 ch | 48.0 kHz"
        details.audioFormat = "AAC"
        details.audioSampleRate = 48_000
        details.audioChannels = 2
        details.audioBitrate = 192_000
        details.audioBitDepth = nil

        let rows = Self.state(details: details, sourceName: "aac.mp4").videoInfoDetailRows

        #expect(rows.first { $0.id == "audio_format" }?.value == "AAC")
        #expect(rows.first { $0.id == "audio_sample_rate" }?.value == "48.0 kHz")
        #expect(rows.first { $0.id == "audio_channels" }?.value == "2 ch")
        #expect(rows.first { $0.id == "audio_bitrate" }?.value == "192 kbps")
        #expect(!rows.contains { $0.id == "audio_bit_depth" })

        var pcm = details
        pcm.audioFormat = "Linear PCM"
        pcm.audioBitDepth = 24
        let pcmRows = Self.state(details: pcm, sourceName: "pcm.mov").videoInfoDetailRows
        #expect(pcmRows.first { $0.id == "audio_bit_depth" }?.value == "24-bit")
    }

    @Test func stagedLoadShowsCheckingAndNeverAccusesTheFileWhileItRuns() {
        var pending = VideoFileExtendedMetadata.empty
        pending.container = "MP4"
        pending.codec = "H.264 / AVC"
        pending.isAwaitingSupplement = true

        let pendingRows = Self.state(details: pending, sourceName: "pending.mp4").videoInfoDetailRows
        #expect(pendingRows.first { $0.id == "file_size" }?.value == AppUIStrings.videoInfoCheckingValue)
        #expect(pendingRows.first { $0.id == "audio_bitrate" }?.value == AppUIStrings.videoInfoCheckingValue)
        #expect(!pendingRows.contains { $0.value == AppUIStrings.videoInfoUnavailableValue })
        #expect(!pendingRows.contains { $0.value == AppUIStrings.videoInfoUnknownValue })

        var settled = pending
        settled.isAwaitingSupplement = false
        let settledRows = Self.state(details: settled, sourceName: "pending.mp4").videoInfoDetailRows
        #expect(!settledRows.contains { $0.value == AppUIStrings.videoInfoCheckingValue })
        #expect(settledRows.first { $0.id == "file_size" }?.value == AppUIStrings.videoInfoUnavailableValue)
    }

    @Test func emptyStateStillNamesTheCodecRowAsUnknown() {
        let rows = VideoPresentationState.empty.videoInfoDetailRows

        #expect(rows.first { $0.id == "codec" }?.value == AppUIStrings.videoInfoUnknownValue)
        #expect(rows.allSatisfy { !$0.value.isEmpty })
    }

    // MARK: Multi-source sections

    @Test func multiSourceSectionsCarryContainerCodecAndAudioPerUsedVideo() {
        let state = Self.state(details: .empty, sourceName: "2 clips")
        let clips = [
            Self.clip(id: "a", order: 0, displayName: "A.mov", start: 0, end: 90),
            Self.clip(id: "b", order: 1, displayName: "B.mp4", start: 90, end: 150)
        ]
        var loaded = VideoFileExtendedMetadata.empty
        loaded.container = "MOV"
        loaded.codec = "HEVC / H.265"
        loaded.bitrate = 24_500_000
        loaded.fileSizeBytes = 734_003_200
        loaded.audioSummary = "1 track | AAC | 2 ch | 48.0 kHz"

        let sections = state.multiclipVideoInfoDetailSections(
            for: clips,
            sourceMetadata: [
                VideoPresentationState.usedVideoSourceKey(for: clips[0]): .loaded(loaded),
                VideoPresentationState.usedVideoSourceKey(for: clips[1]): .loading
            ]
        )

        #expect(sections.map(\.title) == ["A.mov", "B.mp4"])
        #expect(sections[0].rows.first { $0.id == "used_video_a_codec" }?.value == "HEVC / H.265")
        #expect(sections[0].rows.first { $0.id == "used_video_a_container" }?.value == "MOV")
        #expect(sections[0].rows.first { $0.id == "used_video_a_bitrate" }?.value == "24.50 Mbps")
        #expect(sections[0].rows.first { $0.id == "used_video_a_file_size" }?.value == "734.00 MB")
        #expect(
            sections[0].rows.first { $0.id == "used_video_a_audio" }?.value
                == "1 track | AAC | 2 ch | 48.0 kHz"
        )
        // Still loading: the section says so instead of dropping the facts.
        #expect(sections[1].rows.first { $0.id == "used_video_b_codec" }?.value == AppUIStrings.videoInfoCheckingValue)
    }

    @Test func perSourceMetadataIsRequestedForEveryDistinctSourceThePopupStillNeeds() {
        let unread = Self.state(details: .empty, sourceName: "timeline")
        let single = [
            Self.clip(id: "a", order: 0, displayName: "A.mov", start: 0, end: 90),
            Self.clip(id: "a2", order: 1, displayName: "A.mov", start: 90, end: 150)
        ]
        let multi = [
            Self.clip(id: "a", order: 0, displayName: "A.mov", start: 0, end: 90),
            Self.clip(id: "b", order: 1, displayName: "B.mp4", start: 90, end: 150)
        ]

        // Owner (build 39): a reopened project reaches the popup with no
        // metadata, so its single source is requested too — that read is what
        // fills 비디오 코덱 and the technical rows.
        #expect(unread.usedVideoSourceReferences(for: single).map(\.key) == [
            VideoPresentationState.usedVideoSourceKey(for: single[0])
        ])
        #expect(unread.usedVideoSourceReferences(for: multi).map(\.key) == [
            VideoPresentationState.usedVideoSourceKey(for: multi[0]),
            VideoPresentationState.usedVideoSourceKey(for: multi[1])
        ])

        // A media open already ran the staged sweep; one source needs no second read.
        var loaded = VideoFileExtendedMetadata.empty
        loaded.container = "MOV"
        loaded.codec = "HEVC / H.265"
        let read = Self.state(details: loaded, sourceName: "A.mov")
        #expect(read.usedVideoSourceReferences(for: single).isEmpty)
        #expect(read.usedVideoSourceReferences(for: multi).count == 2)
    }

    // MARK: Fixtures

    private static func state(
        details: VideoFileExtendedMetadata,
        sourceName: String
    ) -> VideoPresentationState {
        VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: sourceName,
            details: details
        )
    }

    private static func clip(
        id: String,
        order: Int,
        displayName: String,
        start: Int,
        end: Int
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            order: order,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/\(displayName)"),
            displayName: displayName,
            timelineStartFrame: start,
            timelineEndFrame: end,
            timelineStart: FrameClockSync.time(for: start, fps: 30),
            timelineEnd: FrameClockSync.time(for: end, fps: 30),
            sourceFrameCount: end - start,
            sourceDuration: FrameClockSync.time(for: end - start, fps: 30),
            fps: 30,
            sourceSize: CGSize(width: 1920, height: 1080)
        )
    }

    /// Real High-profile H.264 in an MP4 container, so the resolution table is
    /// proved against an actual `avcC` rather than a hand-built byte array.
    /// Shared with `VideoInfoProjectReopenMetadataTests`, which drives the same
    /// file through the popup's own source load.
    static func writeH264Fixture(name: String) async throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name)_\(UUID().uuidString).mp4")
        let width = 160
        let height = 90
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
                ]
            ]
        )
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        for frame in 0..<6 {
            let pixelBuffer = try makePixelBuffer(width: width, height: height, frame: frame)
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 2_000_000)
            }
            adaptor.append(pixelBuffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return url
    }

    private static func makePixelBuffer(width: Int, height: Int, frame: Int) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            [kCVPixelBufferCGImageCompatibilityKey as String: true] as CFDictionary,
            &buffer
        )
        let pixelBuffer = try #require(status == kCVReturnSuccess ? buffer : nil)
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        let baseAddress = try #require(CVPixelBufferGetBaseAddress(pixelBuffer))
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let pixels = baseAddress.assumingMemoryBound(to: UInt8.self)
        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * 4
                pixels[offset] = UInt8((x + frame * 8) % 255)
                pixels[offset + 1] = UInt8((y * 2 + frame * 4) % 255)
                pixels[offset + 2] = UInt8((80 + frame * 12) % 255)
                pixels[offset + 3] = 255
            }
        }
        return pixelBuffer
    }
}
