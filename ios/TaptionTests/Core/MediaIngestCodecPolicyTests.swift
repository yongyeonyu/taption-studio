import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import Testing
@testable import Taption

/// KPD (owner, build 37, iPhone): "그냥 편집할 때는 변환 없이 안되냐?"
///
/// The ingest gate used to raise the H.265 conversion prompt from a static
/// codec allowlist, so every AV1 source converted even on hardware that decodes
/// `av01` natively. These pin the capability-first replacement.
struct MediaIngestCodecPolicyTests {
    private func probe(
        container: String,
        codec: MediaCodecVideoCodec,
        fourCC: String = "",
        isPlayable: Bool = true,
        hasVideoTrack: Bool = true,
        hardwareDecodeSupported: Bool
    ) -> MediaIngestCodecProbe {
        MediaIngestCodecProbe(
            container: container,
            videoCodec: codec,
            codecFourCC: fourCC,
            isPlayable: isPlayable,
            hasVideoTrack: hasVideoTrack,
            hardwareDecodeSupported: hardwareDecodeSupported
        )
    }

    // MARK: - Gate table

    @Test func av1InMP4EditsDirectlyOnHardwareThatDecodesIt() {
        let path = MediaIngestCodecPolicy.path(
            for: probe(
                container: "mp4",
                codec: .av1,
                fourCC: "av01",
                hardwareDecodeSupported: true
            )
        )

        #expect(path == .directEdit)
    }

    @Test func av1InMOVAndM4VAlsoEditDirectlyOnCapableHardware() {
        for container in ["mov", "M4V", "  mp4  "] {
            #expect(
                MediaIngestCodecPolicy.path(
                    for: probe(
                        container: container,
                        codec: .av1,
                        fourCC: "av01",
                        hardwareDecodeSupported: true
                    )
                ) == .directEdit
            )
        }
    }

    @Test func av1KeepsTheConversionPromptWithoutHardwareDecode() {
        let path = MediaIngestCodecPolicy.path(
            for: probe(
                container: "mp4",
                codec: .av1,
                fourCC: "av01",
                hardwareDecodeSupported: false
            )
        )

        #expect(path == .conversionPrompt)
    }

    @Test func av1InWebMAndMKVUsesTheExplicitDav1dCompatibilityRoute() {
        #expect(
            MediaIngestCodecPolicy.path(
                for: probe(
                    container: "webm",
                    codec: .av1,
                    fourCC: "av01",
                    isPlayable: false,
                    hasVideoTrack: false,
                    hardwareDecodeSupported: true
                )
            ) == .conversionPrompt
        )
        #expect(
            MediaIngestCodecPolicy.path(
                for: probe(
                    container: "mkv",
                    codec: .av1,
                    fourCC: "av01",
                    isPlayable: false,
                    hasVideoTrack: false,
                    hardwareDecodeSupported: false
                )
            ) == .conversionPrompt
        )
    }

    @Test func webMVP8AndVP9KeepTheirLibvpxConversionRoute() {
        for codec in [MediaCodecVideoCodec.vp8, .vp9] {
            #expect(
                MediaIngestCodecPolicy.path(
                    for: probe(
                        container: "webm",
                        codec: codec,
                        isPlayable: false,
                        hasVideoTrack: false,
                        hardwareDecodeSupported: false
                    )
                ) == .conversionPrompt
            )
        }
    }

    @Test func vp8AndVP9NativeContainersUseOnlyMeasuredNativePlayability() {
        for codec in [MediaCodecVideoCodec.vp8, .vp9] {
            #expect(
                MediaIngestCodecPolicy.path(
                    for: probe(
                        container: "mp4",
                        codec: codec,
                        isPlayable: true,
                        hardwareDecodeSupported: false
                    )
                ) == .directEdit
            )
            #expect(
                MediaIngestCodecPolicy.path(
                    for: probe(
                        container: "mp4",
                        codec: codec,
                        isPlayable: false,
                        hasVideoTrack: false,
                        hardwareDecodeSupported: false
                    )
                ) == .rejected
            )
        }
    }

    @Test func h264AndHEVCAlwaysEditDirectly() {
        #expect(
            MediaIngestCodecPolicy.path(
                for: probe(
                    container: "mp4",
                    codec: .h264,
                    fourCC: "avc1",
                    hardwareDecodeSupported: true
                )
            ) == .directEdit
        )
        #expect(
            MediaIngestCodecPolicy.path(
                for: probe(
                    container: "mov",
                    codec: .hevc,
                    fourCC: "hvc1",
                    hardwareDecodeSupported: true
                )
            ) == .directEdit
        )
    }

    /// ProRes and anything else the app has no opinion about: if AVFoundation
    /// says it is playable it opens, exactly as before this gate existed.
    @Test func unrecognizedButPlayableCodecStillEditsDirectly() {
        #expect(
            MediaIngestCodecPolicy.path(
                for: probe(
                    container: "mov",
                    codec: .unknown,
                    fourCC: "apcn",
                    hardwareDecodeSupported: false
                )
            ) == .directEdit
        )
    }

    @Test func unplayableNativeContainerConvertsOnlyWhenASoftwareRouteExists() {
        #expect(
            MediaIngestCodecPolicy.path(
                for: probe(
                    container: "mp4",
                    codec: .av1,
                    fourCC: "av01",
                    isPlayable: false,
                    hasVideoTrack: false,
                    hardwareDecodeSupported: true
                )
            ) == .conversionPrompt
        )
        #expect(
            MediaIngestCodecPolicy.path(
                for: probe(
                    container: "mp4",
                    codec: .unknown,
                    isPlayable: false,
                    hasVideoTrack: false,
                    hardwareDecodeSupported: false
                )
            ) == .rejected
        )
    }

    // MARK: - Probe row

    @Test func probeRowNamesContainerCodecCapabilityAndChosenPath() {
        let subject = probe(
            container: "MP4",
            codec: .av1,
            fourCC: "av01",
            hardwareDecodeSupported: true
        )
        let fields = MediaIngestCodecPolicy.automationFields(
            for: subject,
            path: MediaIngestCodecPolicy.path(for: subject),
            source: "file_direct",
            filename: "owner.mp4"
        )

        #expect(fields["container"] == .string("mp4"))
        #expect(fields["video_codec"] == .string("av1"))
        #expect(fields["codec_fourcc"] == .string("av01"))
        #expect(fields["codec_name"] == .string("AV1"))
        #expect(fields["is_playable"] == .bool(true))
        #expect(fields["has_video_track"] == .bool(true))
        #expect(fields["hw_decode_supported"] == .bool(true))
        #expect(fields["chosen_path"] == .string("direct_edit"))
        #expect(fields["source"] == .string("file_direct"))
        #expect(fields["filename"] == .string("owner.mp4"))
    }

    @Test func convertingWebMProbeRowStillNamesEveryField() {
        let subject = probe(
            container: "webm",
            codec: .av1,
            fourCC: "av01",
            isPlayable: false,
            hasVideoTrack: false,
            hardwareDecodeSupported: true
        )
        let fields = MediaIngestCodecPolicy.automationFields(
            for: subject,
            path: MediaIngestCodecPolicy.path(for: subject),
            source: "file_direct",
            filename: "owner.webm"
        )

        #expect(fields["chosen_path"] == .string("conversion_prompt"))
        #expect(fields["is_playable"] == .bool(false))
        #expect(fields["has_video_track"] == .bool(false))
        #expect(fields["container"] == .string("webm"))
    }

    // MARK: - Shared codec naming

    @Test func codecNamingResolvesTheCommonFourCharacterCodes() {
        #expect(MediaVideoCodecNaming.canonicalName(fourCC: "avc1") == "H.264 / AVC")
        #expect(MediaVideoCodecNaming.canonicalName(fourCC: "hvc1") == "HEVC / H.265")
        #expect(MediaVideoCodecNaming.canonicalName(fourCC: "av01") == "AV1")
        #expect(MediaVideoCodecNaming.canonicalName(fourCC: "vp09") == "VP9")
        #expect(MediaVideoCodecNaming.canonicalName(fourCC: "apcn") == "Apple ProRes")
        #expect(MediaVideoCodecNaming.canonicalName(fourCC: "AV01") == "AV1")
    }

    /// The 영상 정보 codec row must never be blank: an unmapped code falls back to
    /// the format-description name, then to the raw code, then to the shared
    /// "unknown" copy.
    @Test func unmappedCodecStillProducesAVisibleName() {
        #expect(MediaVideoCodecNaming.displayName(fourCC: "zzzz") == "ZZZZ")
        #expect(
            MediaVideoCodecNaming.displayName(fourCC: "zzzz", formatName: "Weird Codec")
                == "Weird Codec"
        )
        #expect(MediaVideoCodecNaming.canonicalName(fourCC: "") == AppUIStrings.videoInfoUnknownValue)
        #expect(MediaVideoCodecNaming.displayName(fourCC: "") == AppUIStrings.videoInfoUnknownValue)
    }

    @Test func knownCodecAppendsADistinctFormatDescriptionName() {
        #expect(
            MediaVideoCodecNaming.displayName(fourCC: "av01", formatName: "AV1 Main")
                == "AV1 | AV1 Main"
        )
        #expect(MediaVideoCodecNaming.displayName(fourCC: "av01", formatName: "AV1") == "AV1")
    }

    // MARK: - Capability probe

    @Test func hardwareDecodeProbeAsksVideoToolboxPerCodec() {
        var requested: [CMVideoCodecType] = []
        let alwaysSupported: @Sendable (CMVideoCodecType) -> Bool = { _ in true }

        #expect(
            MediaCodecCapabilityProbe.supportsHardwareDecode(for: .av1) { codecType in
                requested.append(codecType)
                return true
            }
        )
        #expect(requested == [kCMVideoCodecType_AV1])
        #expect(MediaCodecCapabilityProbe.supportsHardwareDecode(for: .hevc, probe: alwaysSupported))
        #expect(MediaCodecCapabilityProbe.supportsHardwareDecode(for: .h264, probe: alwaysSupported))
        // VP8/VP9 have no AVFoundation decode path at all, whatever VideoToolbox
        // would answer for the raw codec type.
        #expect(!MediaCodecCapabilityProbe.supportsHardwareDecode(for: .vp8, probe: alwaysSupported))
        #expect(!MediaCodecCapabilityProbe.supportsHardwareDecode(for: .vp9, probe: alwaysSupported))
        #expect(!MediaCodecCapabilityProbe.supportsHardwareDecode(for: .unknown, probe: alwaysSupported))
    }

    // MARK: - Ingest source pins

    @Test func fileAndPhotoIngestBothRouteThroughTheCapabilityGate() throws {
        let source = try sourceText("Taption/UI/Release/ContentViewModel+MediaCompatibilityOpen.swift")

        #expect(source.contains("MediaIngestAssetProbe.loadWithAV1(from: sourceAsset)"))
        #expect(source.contains("MediaIngestAssetProbe.loadWithAV1(from: video.asset)"))
        #expect(source.contains("MediaCodecCapabilityProbe.supportsHardwareDecode("))
        #expect(source.contains("let ingestPath = MediaIngestCodecPolicy.path(for: probe)"))
        #expect(source.contains("\"media_ingest_codec_probe\""))
        #expect(source.contains("self.presentUnsupportedMediaFormat("))
        // The blanket "AV1 always converts" gate is gone.
        #expect(!source.contains("let requiresCompatibilityTranscode = isAV1"))
    }

    /// The 영상 정보 Video Codec row must not depend on the deferred supplement
    /// landing first — that is why the phone could open the popup and read
    /// "Information unknown" while the pad, opened later, read the codec.
    @Test func coreMetadataStagePublishesContainerAndCodec() throws {
        let source = try sourceText("Taption/Core/Release/Media/VideoFileMetadata.swift")
        let coreStage = try sourceSlice(
            in: source,
            from: "static func loadCore(from asset: AVAsset)",
            to: "/// Stage 2 —"
        )

        #expect(coreStage.contains(".formatDescriptions"))
        // Stage 1 now applies every format-description-derived field (codec,
        // colour, chroma, pixel format, HDR) through the shared helper.
        #expect(coreStage.contains("applyVideoFormatDetails(from: formatDescription, into: &coreDetails)"))
        #expect(source.contains("details.codec = codecLabel("))
        #expect(coreStage.contains("coreDetails.container = containerLabel("))
        #expect(coreStage.contains("details: coreDetails"))
        // One shared naming table for the popup and the ingest probe.
        #expect(source.contains("MediaVideoCodecNaming.displayName("))
    }

    // MARK: - Matroska CodecID sniffer

    /// The prefix sniffer remains a fail-closed fallback when the bundled
    /// libwebm bridge cannot open or fully inspect a Matroska source.
    @Test func matroskaSnifferNamesTheCodecIDInAPrefix() throws {
        let prefix = Data("\u{1F}\u{43}\u{B6}\u{75}...V_AV1...trailing".utf8)
        let sniffed = try #require(MatroskaCodecIDSniffer.codec(inPrefix: prefix))

        #expect(sniffed.codec == .av1)
        #expect(sniffed.fourCC == "av01")
        #expect(MediaVideoCodecNaming.canonicalName(fourCC: sniffed.fourCC) == "AV1")
    }

    @Test func matroskaSnifferCoversTheOtherCommonCodecIDs() throws {
        let expected: [(String, MediaCodecVideoCodec)] = [
            ("V_VP9", .vp9),
            ("V_VP8", .vp8),
            ("V_MPEGH/ISO/HEVC", .hevc),
            ("V_MPEG4/ISO/AVC", .h264)
        ]
        for (marker, codec) in expected {
            let sniffed = try #require(
                MatroskaCodecIDSniffer.codec(inPrefix: Data("head\(marker)tail".utf8))
            )
            #expect(sniffed.codec == codec)
        }
        #expect(MatroskaCodecIDSniffer.codec(inPrefix: Data("no codec id here".utf8)) == nil)
        #expect(MatroskaCodecIDSniffer.codec(inPrefix: Data()) == nil)
    }

    /// A real AV1 WebM the sniffer must name. Written to a temporary file so the
    /// file-handle path is exercised, not just the in-memory prefix.
    @Test func matroskaSnifferNamesAV1InAWrittenWebMHeader() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("taption-sniffer-\(UUID().uuidString).webm")
        var header = Data([0x1A, 0x45, 0xDF, 0xA3])
        header.append(Data(repeating: 0x00, count: 512))
        header.append(Data("V_AV1".utf8))
        header.append(Data(repeating: 0x00, count: 512))
        try header.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let sniffed = try #require(MatroskaCodecIDSniffer.codec(at: url))
        #expect(sniffed.codec == .av1)
    }

    // MARK: - Refusal message

    @Test func refusalPromptKeepsTheCatalogTemplateAndItsReplacements() {
        let prompt = UnsupportedMediaFormatPrompt(codec: "AV1", container: "WEBM")

        #expect(prompt.template == AppUIStrings.unsupportedMediaFormatTemplate)
        #expect(prompt.template.contains("{codec}"))
        #expect(prompt.template.contains("{container}"))
        #expect(prompt.replacements == ["codec": "AV1", "container": "WEBM"])
        #expect(prompt.resolvedSourceText.contains("AV1"))
        #expect(prompt.resolvedSourceText.contains("WEBM"))
        #expect(!prompt.resolvedSourceText.contains("{"))
    }

    @Test func refusalIsPublishedToBothTheStatusLogAndAModalAlert() throws {
        let openSource = try sourceText("Taption/UI/Release/ContentViewModel+MediaCompatibilityOpen.swift")
        let rootSource = try sourceText("Taption/ContentView.swift")

        #expect(openSource.contains("statusMessage = prompt.resolvedSourceText"))
        #expect(openSource.contains("unsupportedMediaFormatPrompt = prompt"))
        #expect(rootSource.contains("AppUIStrings.unsupportedMediaFormatTitle"))
        #expect(rootSource.contains("unsupportedMediaFormatPresentedBinding"))
        #expect(rootSource.contains("appUILocalization.text(prompt.template, replacements: prompt.replacements)"))
    }

    // MARK: - 영상 정보 codec row reachability

    /// The Video Codec row is the third section of the card's scrolling list.
    /// On a compact phone column every value wraps to two lines, so a fixed
    /// 280pt viewport ended before that section — the owner's "iPhone does not
    /// show the codec". The pad budget must not move.
    @Test func videoInfoDetailScrollGrowsOnlyOnCompactWidth() {
        #expect(
            VideoInfoDetailPopupLayoutPolicy.scrollMaximumHeight(
                availableHeight: 1_366,
                isCompactWidth: false
            ) == VideoInfoDetailPopupLayoutPolicy.regularMaximumScrollHeight
        )

        let phone = VideoInfoDetailPopupLayoutPolicy.scrollMaximumHeight(
            availableHeight: 874,
            isCompactWidth: true
        )
        #expect(phone > VideoInfoDetailPopupLayoutPolicy.regularMaximumScrollHeight)
        #expect(phone <= VideoInfoDetailPopupLayoutPolicy.compactMaximumScrollHeight)
    }

    /// UXD015H T14: this used to pin "two points below the shared tokens"
    /// (9 pt labels). The card now sits on the 10 pt floor and the 11 pt
    /// caption step; nothing in it may be smaller than the floor.
    @Test func videoInfoDetailContentKeepsTheTenPointFloor() {
        #expect(
            VideoInfoDetailPopupLayoutPolicy.innerMetadataFontSize
                == TaptionTypographyMetrics.compactPreviewFontSize
        )
        #expect(
            VideoInfoDetailPopupLayoutPolicy.innerValueFontSize
                == TaptionTypographyMetrics.metadataFontSize
        )
        #expect(
            VideoInfoDetailPopupLayoutPolicy.innerMetadataFontSize >= 10
        )
    }

    @Test func videoInfoDetailScrollStaysBoundedAndNeverShrinksBelowThePadBudget() {
        // A very tall compact window is still capped.
        #expect(
            VideoInfoDetailPopupLayoutPolicy.scrollMaximumHeight(
                availableHeight: 4_000,
                isCompactWidth: true
            ) == VideoInfoDetailPopupLayoutPolicy.compactMaximumScrollHeight
        )
        // A tiny / not-yet-measured window falls back instead of collapsing.
        for availableHeight in [CGFloat(0), -10, 120, .nan] {
            #expect(
                VideoInfoDetailPopupLayoutPolicy.scrollMaximumHeight(
                    availableHeight: availableHeight,
                    isCompactWidth: true
                ) >= VideoInfoDetailPopupLayoutPolicy.regularMaximumScrollHeight
            )
        }
    }

    @Test func videoInfoPopupAppliesTheMeasuredScrollBudget() throws {
        let source = try sourceText("Taption/UI/Release/VideoTimelinePopupViews.swift")

        #expect(source.contains("VideoInfoDetailPopupLayoutPolicy.scrollMaximumHeight("))
        #expect(source.contains(".frame(maxHeight: detailScrollMaximumHeight)"))
        #expect(!source.contains(".frame(maxHeight: 280)"))
        // One shared card on both idioms — the phone must not fork the surface.
        #expect(source.contains("videoState.multiclipVideoInfoDetailSections("))
        #expect(source.contains("for: nleTimelineClips,"))
        // Owner (build 38): the 비디오 코덱 row is text only — no leading glyph.
        #expect(!source.contains("video.fill"))
        #expect(!source.contains("leadingIconName"))
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(source.range(of: endNeedle, range: start.upperBound..<source.endIndex))
        return source[start.lowerBound..<end.lowerBound]
    }
}
