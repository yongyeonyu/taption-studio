import CoreGraphics
import Foundation

struct VideoInfoDetailRow: Equatable, Identifiable {
    let id: String
    let title: String
    let value: String
}

struct VideoInfoDetailSection: Equatable, Identifiable {
    let id: String
    let title: String
    let rows: [VideoInfoDetailRow]
}

struct VideoPresentationState: Equatable {
    var currentTime: TimeInterval
    var duration: TimeInterval
    var currentFrame: Int
    var totalFrames: Int
    var fps: Double
    var resolution: CGSize
    var sourceName: String
    var details: VideoFileExtendedMetadata = .empty
    var sourceTimecode: VideoSourceTimecode? = nil

    var normalizedFPS: Double {
        FrameClockSync.normalizeFPS(fps)
    }

    var currentFrameTime: TimeInterval {
        timelinePosition.currentTime
    }

    var durationFrameTime: TimeInterval {
        timelinePosition.duration
    }

    static let empty = VideoPresentationState(
        currentTime: 0,
        duration: 0,
        currentFrame: 0,
        totalFrames: 0,
        fps: 30,
        resolution: .zero,
        sourceName: ""
    )

    static let preview = VideoPresentationState(
        currentTime: 666,
        duration: 1450,
        currentFrame: 39953,
        totalFrames: 86929,
        fps: 59.94,
        resolution: CGSize(width: 3840, height: 2160),
        sourceName: "TINIPING.mov"
    )

    var timeText: String {
        timelinePosition.timeText
    }

    var frameText: String {
        timelinePosition.frameText
    }

    var sourceInfoText: String {
        if duration == 0 && resolution == .zero {
            return AppUIStrings.loadingVideoInfoMessage
        }
        let width = max(Int(resolution.width.rounded()), 0)
        let height = max(Int(resolution.height.rounded()), 0)
        let fpsText = fps.cleanFPS
        guard width > 0, height > 0 else {
            return fpsText.isEmpty ? AppUIStrings.loadingVideoInfoMessage : "\(fpsText)fps"
        }
        return "\(width)x\(height) | \(fpsText)fps"
    }

    var videoInfoDetailSections: [VideoInfoDetailSection] {
        let fileRows: [VideoInfoDetailRow] = [
            VideoInfoDetailRow(
                id: "file",
                title: AppUIStrings.videoInfoFileTitle,
                value: sourceName.isEmpty ? AppUIStrings.videoInfoUnknownValue : sourceName
            ),
            VideoInfoDetailRow(
                id: "file_size",
                title: AppUIStrings.videoInfoFileSizeTitle,
                value: fileSizeDetailText
            ),
            VideoInfoDetailRow(
                id: "container",
                title: AppUIStrings.videoInfoContainerTitle,
                value: details.container ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "created",
                title: AppUIStrings.videoInfoCreatedTitle,
                value: details.createdDate ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "imported",
                title: AppUIStrings.videoInfoImportedTitle,
                value: details.importedDate ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "modified",
                title: AppUIStrings.videoInfoModifiedTitle,
                value: details.modifiedDate ?? AppUIStrings.videoInfoUnavailableValue
            )
        ]

        let timeRows: [VideoInfoDetailRow] = [
            VideoInfoDetailRow(
                id: "recorded",
                title: AppUIStrings.videoInfoRecordedTitle,
                value: details.recordedDate ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "duration",
                title: AppUIStrings.videoInfoDurationTitle,
                value: durationDetailText
            ),
            VideoInfoDetailRow(
                id: "frames",
                title: AppUIStrings.videoInfoFramesTitle,
                value: timelinePosition.totalFrames > 0 ? "\(timelinePosition.totalFrames)" : AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "current",
                title: AppUIStrings.videoInfoCurrentTitle,
                value: timelinePosition.totalFrames > 0 ? "\(timeText) | \(frameText)" : AppUIStrings.videoInfoUnavailableValue
            )
        ]

        let videoRows: [VideoInfoDetailRow] = [
            VideoInfoDetailRow(
                id: "resolution",
                title: AppUIStrings.videoInfoResolutionTitle,
                value: resolutionDetailText
            ),
            VideoInfoDetailRow(
                id: "fps",
                title: AppUIStrings.videoInfoFPSTitle,
                value: fpsDetailText
            ),
            VideoInfoDetailRow(
                id: "camera",
                title: AppUIStrings.videoInfoCameraTitle,
                value: details.cameraSummary ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "location",
                title: AppUIStrings.videoInfoLocationTitle,
                value: details.locationSummary ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "codec",
                title: AppUIStrings.videoInfoCodecTitle,
                value: details.codec ?? AppUIStrings.videoInfoUnknownValue
            ),
            VideoInfoDetailRow(
                id: "bitrate",
                title: AppUIStrings.videoInfoVideoBitrateTitle,
                value: bitrateDetailText
            ),
            VideoInfoDetailRow(
                id: "pixel_format",
                title: AppUIStrings.videoInfoPixelFormatTitle,
                value: details.pixelFormat ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "chroma",
                title: AppUIStrings.videoInfoChromaTitle,
                value: details.chromaSubsampling ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "color_primaries",
                title: AppUIStrings.videoInfoColorPrimariesTitle,
                value: details.colorPrimaries ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "transfer",
                title: AppUIStrings.videoInfoTransferTitle,
                value: details.transferFunction ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "ycbcr",
                title: AppUIStrings.videoInfoYCbCrMatrixTitle,
                value: details.yCbCrMatrix ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "hdr",
                title: AppUIStrings.videoInfoHDRTitle,
                value: details.hdrSummary ?? AppUIStrings.videoInfoUnavailableValue
            )
        ]

        let audioRows: [VideoInfoDetailRow] = [
            VideoInfoDetailRow(
                id: "audio",
                title: AppUIStrings.videoInfoAudioTitle,
                value: details.audioSummary ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "audio_format",
                title: AppUIStrings.videoInfoAudioFormatTitle,
                value: details.audioFormat ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "audio_sample_rate",
                title: AppUIStrings.videoInfoAudioSampleRateTitle,
                value: audioSampleRateDetailText
            ),
            VideoInfoDetailRow(
                id: "audio_bit_depth",
                title: AppUIStrings.videoInfoAudioBitDepthTitle,
                value: audioBitDepthDetailText
            ),
            VideoInfoDetailRow(
                id: "audio_channels",
                title: AppUIStrings.videoInfoAudioChannelsTitle,
                value: audioChannelsDetailText
            ),
            VideoInfoDetailRow(
                id: "audio_bitrate",
                title: AppUIStrings.videoInfoAudioBitrateTitle,
                value: audioBitrateDetailText
            )
        ]

        return [
            VideoInfoDetailSection(id: "file", title: AppUIStrings.videoInfoFileSectionTitle, rows: fileRows),
            VideoInfoDetailSection(id: "time", title: AppUIStrings.videoInfoTimeSectionTitle, rows: timeRows),
            VideoInfoDetailSection(id: "video", title: AppUIStrings.videoInfoVideoSectionTitle, rows: videoRows),
            VideoInfoDetailSection(id: "audio", title: AppUIStrings.videoInfoAudioSectionTitle, rows: audioRows)
        ]
    }

    var videoInfoDetailRows: [VideoInfoDetailRow] {
        videoInfoDetailSections.flatMap(\.rows)
    }

    private var timelinePosition: TimelinePlayerPosition {
        TimelinePlayerSync.position(
            currentFrame: currentFrame,
            duration: duration,
            totalFrames: totalFrames,
            fps: fps
        )
    }

    private var resolutionDetailText: String {
        let width = max(Int(resolution.width.rounded()), 0)
        let height = max(Int(resolution.height.rounded()), 0)
        guard width > 0, height > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        return "\(width)x\(height)"
    }

    private var fpsDetailText: String {
        let fpsText = fps.cleanFPS
        return fpsText.isEmpty ? AppUIStrings.videoInfoUnavailableValue : "\(fpsText) fps"
    }

    private var durationDetailText: String {
        let resolvedTotalFrames = timelinePosition.totalFrames
        guard resolvedTotalFrames > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        let seconds = duration.isFinite && duration > 0
            ? duration
            : FrameClockSync.time(for: resolvedTotalFrames, fps: normalizedFPS)
        let clock = FrameClockSync.clockText(
            frame: FrameClockSync.frame(for: seconds, fps: normalizedFPS, mode: .nearest),
            fps: normalizedFPS
        )
        return String(format: "%@ (%.1fs)", clock, seconds)
    }

    private var bitrateDetailText: String {
        guard let bitrate = details.bitrate, bitrate > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        if bitrate >= 1_000_000 {
            return String(format: "%.2f Mbps", Double(bitrate) / 1_000_000)
        }
        if bitrate >= 1_000 {
            return String(format: "%.0f kbps", Double(bitrate) / 1_000)
        }
        return "\(bitrate) bps"
    }

    private var fileSizeDetailText: String {
        guard let fileSizeBytes = details.fileSizeBytes, fileSizeBytes > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        if fileSizeBytes >= 1_000_000_000 {
            return String(format: "%.2f GB", Double(fileSizeBytes) / 1_000_000_000)
        }
        if fileSizeBytes >= 1_000_000 {
            return String(format: "%.2f MB", Double(fileSizeBytes) / 1_000_000)
        }
        if fileSizeBytes >= 1_000 {
            return String(format: "%.0f KB", Double(fileSizeBytes) / 1_000)
        }
        return "\(fileSizeBytes) bytes"
    }

    private var audioSampleRateDetailText: String {
        guard let sampleRate = details.audioSampleRate, sampleRate > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        return String(format: "%.1f kHz", sampleRate / 1000)
    }

    private var audioBitDepthDetailText: String {
        guard let bitDepth = details.audioBitDepth, bitDepth > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        return "\(bitDepth)-bit"
    }

    private var audioChannelsDetailText: String {
        guard let channels = details.audioChannels, channels > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        return "\(channels) ch"
    }

    private var audioBitrateDetailText: String {
        guard let bitrate = details.audioBitrate, bitrate > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        if bitrate >= 1_000_000 {
            return String(format: "%.2f Mbps", Double(bitrate) / 1_000_000)
        }
        if bitrate >= 1_000 {
            return String(format: "%.0f kbps", Double(bitrate) / 1_000)
        }
        return "\(bitrate) bps"
    }
}

private extension Double {
    var cleanFPS: String {
        if self == 0 {
            return ""
        }
        if abs(self.rounded() - self) < 0.001 {
            return String(format: "%.0f", self)
        }
        return String(format: "%.2f", self)
    }
}
