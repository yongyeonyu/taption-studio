import CryptoKit
import Darwin
import Foundation
import TaptionCoreEngine
import TaptionVideoOutputKit

nonisolated struct BackgroundBurnedExportFrameRange: Codable, Equatable, Hashable, Sendable {
    let startFrame: Int
    let endFrame: Int

    var frameCount: Int { endFrame - startFrame }

    func isValid(totalFrameCount: Int) -> Bool {
        startFrame >= 0 && endFrame > startFrame && endFrame <= totalFrameCount
    }
}

nonisolated enum BackgroundBurnedExportChunkPlanner {
    static func ranges(
        totalFrameCount: Int,
        frameRateNumerator: Int64,
        frameRateDenominator: Int64,
        targetDurationSeconds: Double = 10
    ) -> [BackgroundBurnedExportFrameRange] {
        guard totalFrameCount > 0,
              frameRateNumerator > 0,
              frameRateDenominator > 0,
              targetDurationSeconds.isFinite,
              targetDurationSeconds > 0 else {
            return []
        }
        let targetFrames = Int(
            (Double(frameRateNumerator) * targetDurationSeconds
                / Double(frameRateDenominator)).rounded()
        )
        guard targetFrames > 0 else { return [] }

        var ranges: [BackgroundBurnedExportFrameRange] = []
        var startFrame = 0
        while startFrame < totalFrameCount {
            let endFrame = min(totalFrameCount, startFrame + targetFrames)
            ranges.append(.init(startFrame: startFrame, endFrame: endFrame))
            startFrame = endFrame
        }
        return ranges
    }
}

nonisolated enum BackgroundBurnedExportPhase: String, Codable, Sendable {
    case preparing
    case renderingVideo
    case processingAudio
    case assembling
    case delivering
    case paused
    case recoveryRequired
    case needsUserAction
    case failed
    case cancelled
    case completed

    var isTerminal: Bool {
        self == .cancelled || self == .completed
    }
}

nonisolated enum BackgroundBurnedExportStopReason: String, Codable, Sendable {
    case userPaused
    case systemExpiration
    case backgroundExecutionUnavailable
    case processInterrupted
}

nonisolated enum BackgroundBurnedExportRecoveryAction: Equatable, Sendable {
    case discard
    case keepPaused
    case requireResume
    case resumeAutomatically
    case resolveDelivery
}

nonisolated enum BackgroundBurnedExportRecoveryPolicy {
    static func action(
        phase: BackgroundBurnedExportPhase,
        stopReason: BackgroundBurnedExportStopReason?,
        deliveryNeedsUserConfirmation: Bool
    ) -> BackgroundBurnedExportRecoveryAction {
        if phase == .cancelled || phase == .completed {
            return .discard
        }
        if deliveryNeedsUserConfirmation {
            return .resolveDelivery
        }
        if stopReason == .userPaused {
            return .keepPaused
        }
        if phase == .failed || phase == .recoveryRequired || stopReason == .systemExpiration {
            return .requireResume
        }
        return .resumeAutomatically
    }
}

nonisolated struct BackgroundBurnedExportMediaAsset: Codable, Equatable, Sendable {
    let sourceIdentifier: String
    let clipIDs: [String]
    let relativePath: String
    let byteCount: Int64
    let sha256: String

    func fileURL(in jobDirectory: URL) -> URL {
        jobDirectory.appendingPathComponent(relativePath, isDirectory: false)
    }

    var hasSafeRelativePath: Bool {
        let components = relativePath.split(separator: "/")
        return !relativePath.hasPrefix("/")
            && components.count >= 2
            && components.allSatisfy { $0 != "." && $0 != ".." }
            && components.first == "inputs"
    }
}

nonisolated struct BackgroundBurnedExportFileAsset: Codable, Equatable, Sendable {
    let relativePath: String
    let byteCount: Int64
    let sha256: String

    func fileURL(in jobDirectory: URL) -> URL {
        jobDirectory.appendingPathComponent(relativePath, isDirectory: false)
    }

    var isValid: Bool {
        let components = relativePath.split(separator: "/")
        return !relativePath.hasPrefix("/")
            && components.count >= 2
            && components.allSatisfy { $0 != "." && $0 != ".." }
            && components.first == "render-resources"
            && byteCount > 0
            && sha256.count == 64
            && sha256.allSatisfy(\.isHexDigit)
    }
}

nonisolated struct BackgroundBurnedExportPinnedFont: Codable, Equatable, Sendable {
    let asset: CustomFontAsset
    let file: BackgroundBurnedExportFileAsset

    var isValid: Bool {
        let extensionValue = URL(fileURLWithPath: asset.filename).pathExtension.lowercased()
        return file.isValid
            && Self.isSafeComponent(asset.id)
            && Self.isSafeComponent(asset.filename)
            && ["otf", "ttf"].contains(extensionValue)
            && file.relativePath == "render-resources/fonts/\(asset.id).\(extensionValue)"
            && !asset.postScriptName.isEmpty
    }

    private static func isSafeComponent(_ value: String) -> Bool {
        !value.isEmpty
            && value != "."
            && value != ".."
            && !value.contains("/")
            && !value.contains("\\")
    }
}

nonisolated struct BackgroundBurnedExportPinnedLegacyAvatar: Codable, Equatable, Sendable {
    let assetID: String
    let file: BackgroundBurnedExportFileAsset

    var isValid: Bool {
        !assetID.isEmpty
            && !assetID.contains("/")
            && !assetID.contains("\\")
            && file.relativePath == "render-resources/avatars/avatar-\(assetID).png"
            && file.isValid
    }
}

nonisolated struct BackgroundBurnedExportPinnedAvatarPack: Codable, Equatable, Sendable {
    let character: SpeakerAvatarCharacterReference
    let manifest: SpeakerAvatarPackManifest
    let manifestFile: BackgroundBurnedExportFileAsset
    let talkingFile: BackgroundBurnedExportFileAsset
    let expressionFile: BackgroundBurnedExportFileAsset

    var isValid: Bool {
        let directory = "render-resources/avatar-packs/\(character.characterID)/\(character.versionID)"
        return character.isImported
            && manifest.character == character
            && Self.isSafePathComponent(character.characterID)
            && Self.isSafePathComponent(character.versionID)
            && Self.isSafePathComponent(manifest.talkingFilename)
            && Self.isSafePathComponent(manifest.expressionFilename)
            && manifestFile.relativePath == "\(directory)/manifest.json"
            && talkingFile.relativePath == "\(directory)/\(manifest.talkingFilename)"
            && expressionFile.relativePath == "\(directory)/\(manifest.expressionFilename)"
            && manifestFile.isValid
            && talkingFile.isValid
            && expressionFile.isValid
    }

    private static func isSafePathComponent(_ value: String) -> Bool {
        !value.isEmpty
            && value != "."
            && value != ".."
            && !value.contains("/")
            && !value.contains("\\")
    }
}

nonisolated struct BackgroundBurnedExportRenderResourcesSnapshot: Codable, Equatable, Sendable {
    let fonts: [BackgroundBurnedExportPinnedFont]
    let legacyAvatars: [BackgroundBurnedExportPinnedLegacyAvatar]
    let avatarPacks: [BackgroundBurnedExportPinnedAvatarPack]

    init(
        fonts: [BackgroundBurnedExportPinnedFont] = [],
        legacyAvatars: [BackgroundBurnedExportPinnedLegacyAvatar] = [],
        avatarPacks: [BackgroundBurnedExportPinnedAvatarPack] = []
    ) {
        self.fonts = fonts
        self.legacyAvatars = legacyAvatars
        self.avatarPacks = avatarPacks
    }

    var customFontSnapshot: CustomFontLibrarySnapshot {
        CustomFontLibrarySnapshot(importedFonts: fonts.map(\.asset)).normalized
    }

    var files: [BackgroundBurnedExportFileAsset] {
        fonts.map(\.file)
            + legacyAvatars.map(\.file)
            + avatarPacks.flatMap { [$0.manifestFile, $0.talkingFile, $0.expressionFile] }
    }

    var isValid: Bool {
        fonts.allSatisfy(\.isValid)
            && legacyAvatars.allSatisfy(\.isValid)
            && avatarPacks.allSatisfy(\.isValid)
            && Set(files.map(\.relativePath)).count == files.count
            && Set(fonts.map { $0.asset.postScriptName }).count == fonts.count
            && Set(legacyAvatars.map(\.assetID)).count == legacyAvatars.count
            && Set(avatarPacks.map(\.character)).count == avatarPacks.count
    }
}

nonisolated struct BackgroundBurnedExportOutputConfiguration: Codable, Equatable, Sendable {
    let outputFormat: EditorInterfaceSettings.VideoExportFormat
    let renderWidth: Int
    let renderHeight: Int
    let frameRateNumerator: Int64
    let frameRateDenominator: Int64
    let videoCodecIdentifier: String
    let profileIdentifier: String
    let bitDepth: Int
    let colorSpaceIdentifier: String
    let videoAverageBitRate: Int
    let performanceModeIdentifier: String
    let av1PresetIdentifier: String?
    let av1RateControlIdentifier: String?
    let av1ColorMetadata: [Int32]?
    let audioCodecIdentifier: String
    let audioSampleRate: Int
    let audioChannelCount: Int
    let audioBitRate: Int?

    var videoFormatSignature: String {
        [
            outputFormat.rawValue,
            videoCodecIdentifier,
            "size=\(renderWidth)x\(renderHeight)",
            "fps=\(frameRateNumerator)/\(frameRateDenominator)",
            "profile=\(profileIdentifier)",
            "depth=\(bitDepth)",
            "color=\(colorSpaceIdentifier)",
            "bitrate=\(videoAverageBitRate)",
            "performance=\(performanceModeIdentifier)"
        ].joined(separator: ";")
    }

    var audioFormatSignature: String {
        [
            "continuous-\(audioCodecIdentifier)-v1",
            "sample_rate=\(audioSampleRate)",
            "channels=\(audioChannelCount)",
            "bitrate=\(audioBitRate.map { String($0) } ?? "none")"
        ].joined(separator: ";")
    }

    func isValid(for snapshot: BackgroundBurnedExportSnapshot) -> Bool {
        guard outputFormat == snapshot.outputFormat,
              renderWidth > 0,
              renderHeight > 0,
              renderWidth.isMultiple(of: 2),
              renderHeight.isMultiple(of: 2),
              frameRateNumerator == snapshot.frameRateNumerator,
              frameRateDenominator == snapshot.frameRateDenominator,
              frameRateNumerator > 0,
              frameRateDenominator > 0,
              videoAverageBitRate > 0,
              audioSampleRate > 0,
              (1...2).contains(audioChannelCount) else {
            return false
        }
        switch outputFormat {
        case .webmAV1:
            guard let profile = MediaCodecAV1OutputProfile(rawValue: profileIdentifier) else {
                return false
            }
            let expectedColorMetadata = [
                profile.colorMetadata.primaries,
                profile.colorMetadata.transferCharacteristics,
                profile.colorMetadata.matrixCoefficients,
                profile.colorMetadata.colorRange
            ]
            return videoCodecIdentifier == "av1"
                && !profileIdentifier.isEmpty
                && (8...12).contains(bitDepth)
                && av1PresetIdentifier.map { ["fast", "balanced", "high_quality"].contains($0) } == true
                && av1RateControlIdentifier == "bitrate"
                && av1ColorMetadata == expectedColorMetadata
                && renderWidth <= Int(Int32.max)
                && renderHeight <= Int(Int32.max)
                && profileIdentifier == snapshot.outputProfileIdentifier
                && audioCodecIdentifier == "opus"
                && audioSampleRate == 48_000
                && audioBitRate == nil
        case .mp4, .mov:
            return ["h264", "hevc"].contains(videoCodecIdentifier)
                && !profileIdentifier.isEmpty
                && [8, 10].contains(bitDepth)
                && ["bt709", "bt2020PQ", "bt2020HLG"].contains(colorSpaceIdentifier)
                && HardwareVideoEncoderPerformanceMode(rawValue: performanceModeIdentifier) != nil
                && av1PresetIdentifier == nil
                && av1RateControlIdentifier == nil
                && av1ColorMetadata == nil
                && audioCodecIdentifier == "aac"
                && (audioBitRate ?? 0) > 0
        }
    }
}

nonisolated struct BackgroundBurnedExportSnapshot: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 3

    let schemaVersion: Int
    let jobID: UUID
    let projectIdentifier: String
    let projectGeneration: String
    let projectDisplayName: String
    let sourceDisplayName: String
    let standaloneMedia: BackgroundBurnedExportMediaAsset?
    let mediaAssets: [BackgroundBurnedExportMediaAsset]
    let clips: [AISSProjectMappedClip]
    let fillerClips: [TaptionTimelineFillerClip]
    let transitions: [NLEClipTransition]
    let transitionDetails: [NLEClipTransitionDetails]
    let minimumTimelineFrames: Int
    let frameRateNumerator: Int64
    let frameRateDenominator: Int64
    let totalFrameCount: Int
    let subtitles: [SubtitleSegment]
    let styleSettings: SubtitleStyleSettings
    let canvasSettings: VideoCanvasDisplaySettings
    let presentationReferenceWidth: Double
    let outputFormat: EditorInterfaceSettings.VideoExportFormat
    let outputProfileIdentifier: String
    let outputConfiguration: BackgroundBurnedExportOutputConfiguration?
    let renderResources: BackgroundBurnedExportRenderResourcesSnapshot?
    let loudnessNormalization: BackgroundBurnedExportLoudnessSettings?
    /// TXTDCR1205: the project's encoded decoration (`decor.json`), drawn under
    /// the subtitles. nil for a project without decoration and for older jobs.
    let decorData: Data?
    /// EMPHDS1213: the emphasis the job draws. nil for older jobs and for a
    /// project without emphasis.
    let subtitleEmphasis: SubtitleEmphasis?
    let createdAt: Date

    init(
        schemaVersion: Int = Self.currentSchemaVersion,
        jobID: UUID = UUID(),
        projectIdentifier: String,
        projectGeneration: String,
        projectDisplayName: String,
        sourceDisplayName: String,
        standaloneMedia: BackgroundBurnedExportMediaAsset? = nil,
        mediaAssets: [BackgroundBurnedExportMediaAsset] = [],
        clips: [AISSProjectMappedClip] = [],
        fillerClips: [TaptionTimelineFillerClip] = [],
        transitions: [NLEClipTransition] = [],
        transitionDetails: [NLEClipTransitionDetails] = [],
        minimumTimelineFrames: Int = 0,
        frameRateNumerator: Int64,
        frameRateDenominator: Int64,
        totalFrameCount: Int,
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings,
        canvasSettings: VideoCanvasDisplaySettings,
        presentationReferenceWidth: Double,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        outputProfileIdentifier: String = "",
        outputConfiguration: BackgroundBurnedExportOutputConfiguration? = nil,
        renderResources: BackgroundBurnedExportRenderResourcesSnapshot? = nil,
        loudnessNormalization: BackgroundBurnedExportLoudnessSettings? = nil,
        customFontSnapshot: CustomFontLibrarySnapshot? = nil,
        decorData: Data? = nil,
        subtitleEmphasis: SubtitleEmphasis? = nil,
        createdAt: Date = Date()
    ) {
        self.schemaVersion = schemaVersion
        self.jobID = jobID
        self.projectIdentifier = projectIdentifier
        self.projectGeneration = projectGeneration
        self.projectDisplayName = projectDisplayName
        self.sourceDisplayName = sourceDisplayName
        self.standaloneMedia = standaloneMedia
        self.mediaAssets = mediaAssets
        self.clips = clips
        self.fillerClips = fillerClips
        self.transitions = transitions
        self.transitionDetails = transitionDetails
        self.minimumTimelineFrames = max(0, minimumTimelineFrames)
        self.frameRateNumerator = frameRateNumerator
        self.frameRateDenominator = frameRateDenominator
        self.totalFrameCount = max(0, totalFrameCount)
        self.subtitles = subtitles
        self.styleSettings = styleSettings.normalized(
            customFontSnapshot: customFontSnapshot
                ?? renderResources?.customFontSnapshot
                ?? CustomFontLibraryCatalog.registeredSnapshot()
        )
        self.canvasSettings = canvasSettings
        self.presentationReferenceWidth = presentationReferenceWidth
        self.outputFormat = outputFormat
        self.outputProfileIdentifier = outputProfileIdentifier
        self.outputConfiguration = outputConfiguration
        self.renderResources = renderResources
        self.loudnessNormalization = loudnessNormalization
        self.decorData = decorData
        self.subtitleEmphasis = subtitleEmphasis?.isEmpty == false ? subtitleEmphasis : nil
        self.createdAt = createdAt
    }

    func replacingOutputConfiguration(
        _ outputConfiguration: BackgroundBurnedExportOutputConfiguration
    ) -> BackgroundBurnedExportSnapshot {
        BackgroundBurnedExportSnapshot(
            schemaVersion: schemaVersion,
            jobID: jobID,
            projectIdentifier: projectIdentifier,
            projectGeneration: projectGeneration,
            projectDisplayName: projectDisplayName,
            sourceDisplayName: sourceDisplayName,
            standaloneMedia: standaloneMedia,
            mediaAssets: mediaAssets,
            clips: clips,
            fillerClips: fillerClips,
            transitions: transitions,
            transitionDetails: transitionDetails,
            minimumTimelineFrames: minimumTimelineFrames,
            frameRateNumerator: frameRateNumerator,
            frameRateDenominator: frameRateDenominator,
            totalFrameCount: totalFrameCount,
            subtitles: subtitles,
            styleSettings: styleSettings,
            canvasSettings: canvasSettings,
            presentationReferenceWidth: presentationReferenceWidth,
            outputFormat: outputFormat,
            outputProfileIdentifier: outputProfileIdentifier,
            outputConfiguration: outputConfiguration,
            renderResources: renderResources,
            loudnessNormalization: loudnessNormalization,
            customFontSnapshot: renderResources?.customFontSnapshot,
            decorData: decorData,
            subtitleEmphasis: subtitleEmphasis,
            createdAt: createdAt
        )
    }

    var framesPerSecond: Double {
        guard frameRateDenominator > 0 else { return 0 }
        return Double(frameRateNumerator) / Double(frameRateDenominator)
    }

    func isValid() -> Bool {
        (schemaVersion == Self.currentSchemaVersion || schemaVersion == 2)
            && !projectIdentifier.isEmpty
            && frameRateNumerator > 0
            && frameRateDenominator > 0
            && totalFrameCount > 0
            && presentationReferenceWidth.isFinite
            && presentationReferenceWidth > 0
            && (clips.isEmpty ? standaloneMedia?.hasSafeRelativePath == true : true)
            && mediaAssets.allSatisfy {
                $0.hasSafeRelativePath
                    && $0.byteCount > 0
                    && $0.sha256.count == 64
                    && $0.sha256.allSatisfy(\.isHexDigit)
            }
            && (standaloneMedia.map {
                $0.byteCount > 0
                    && $0.sha256.count == 64
                    && $0.sha256.allSatisfy(\.isHexDigit)
            } ?? true)
            && outputConfiguration.map { $0.isValid(for: self) } == true
            && (loudnessNormalization?.isValid ?? true)
            && renderResources?.isValid == true
            && Set(mediaAssets.map(\.relativePath)).count == mediaAssets.count
            && clips.allSatisfy { clip in
                guard let sourceURL = clip.sourceURL else { return false }
                return sourceURL.isFileURL
            }
    }
}

nonisolated struct BackgroundBurnedExportLoudnessSettings: Codable, Equatable, Sendable {
    let enabled: Bool
    let targetLUFS: Double
    let maximumTruePeakDBTP: Double
    let inputIdentifier: String

    var isValid: Bool {
        targetLUFS.isFinite && (-24 ... -14).contains(targetLUFS)
            && maximumTruePeakDBTP == -1
            && inputIdentifier.count == 64
            && inputIdentifier.allSatisfy(\.isHexDigit)
    }
}

nonisolated struct BackgroundBurnedExportChunk: Codable, Equatable, Sendable {
    let range: BackgroundBurnedExportFrameRange
    let relativePath: String
    let frameCount: Int
    let formatSignature: String
    let byteCount: Int64
    let sha256: String
}

nonisolated struct BackgroundBurnedExportArtifact: Codable, Equatable, Sendable {
    let relativePath: String
    let formatSignature: String
    let byteCount: Int64
    let sha256: String
}

nonisolated enum BackgroundBurnedExportArtifactKind: Sendable {
    case audio
    case output

    var directoryName: String {
        switch self {
        case .audio: "audio"
        case .output: "output"
        }
    }

    var fileName: String {
        switch self {
        case .audio: "continuous-audio"
        case .output: "assembled-output"
        }
    }
}

nonisolated struct BackgroundBurnedExportJob: Codable, Equatable, Sendable {
    let snapshot: BackgroundBurnedExportSnapshot
    var phase: BackgroundBurnedExportPhase
    var stopReason: BackgroundBurnedExportStopReason?
    var completedChunks: [BackgroundBurnedExportChunk]
    var inFlightRange: BackgroundBurnedExportFrameRange?
    var phaseProgress: Double
    var executionGeneration: UUID
    var resumeCount: Int
    var lastError: String?
    var audioRelativePath: String?
    var outputRelativePath: String?
    var audioArtifact: BackgroundBurnedExportArtifact?
    var outputArtifact: BackgroundBurnedExportArtifact?
    var audioStageComplete: Bool
    var photosAssetIdentifier: String?
    var deliveryNeedsUserConfirmation: Bool
    var loudnessMeasurement: StreamingLoudnessMeasurement?
    var encodedLoudnessMeasurement: StreamingLoudnessMeasurement?
    var loudnessGainDB: Double?
    var correctiveGainDB: Double?
    var loudnessCorrectionCount: Int
    var loudnessAnalysisComplete: Bool

    private enum CodingKeys: String, CodingKey {
        case snapshot
        case phase
        case stopReason
        case completedChunks
        case inFlightRange
        case phaseProgress
        case executionGeneration
        case resumeCount
        case lastError
        case audioRelativePath
        case outputRelativePath
        case audioArtifact
        case outputArtifact
        case audioStageComplete
        case photosAssetIdentifier
        case deliveryNeedsUserConfirmation
        case loudnessMeasurement
        case encodedLoudnessMeasurement
        case loudnessGainDB
        case correctiveGainDB
        case loudnessCorrectionCount
        case loudnessAnalysisComplete
    }

    init(snapshot: BackgroundBurnedExportSnapshot) {
        self.snapshot = snapshot
        phase = .preparing
        stopReason = nil
        completedChunks = []
        inFlightRange = nil
        phaseProgress = 0
        executionGeneration = UUID()
        resumeCount = 0
        lastError = nil
        audioRelativePath = nil
        outputRelativePath = nil
        audioArtifact = nil
        outputArtifact = nil
        audioStageComplete = false
        photosAssetIdentifier = nil
        deliveryNeedsUserConfirmation = false
        loudnessMeasurement = nil
        encodedLoudnessMeasurement = nil
        loudnessGainDB = nil
        correctiveGainDB = nil
        loudnessCorrectionCount = 0
        loudnessAnalysisComplete = false
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        snapshot = try values.decode(BackgroundBurnedExportSnapshot.self, forKey: .snapshot)
        phase = try values.decode(BackgroundBurnedExportPhase.self, forKey: .phase)
        stopReason = try values.decodeIfPresent(BackgroundBurnedExportStopReason.self, forKey: .stopReason)
        completedChunks = try values.decodeIfPresent([BackgroundBurnedExportChunk].self, forKey: .completedChunks) ?? []
        inFlightRange = try values.decodeIfPresent(BackgroundBurnedExportFrameRange.self, forKey: .inFlightRange)
        phaseProgress = try values.decodeIfPresent(Double.self, forKey: .phaseProgress) ?? 0
        executionGeneration = try values.decodeIfPresent(UUID.self, forKey: .executionGeneration) ?? UUID()
        resumeCount = try values.decodeIfPresent(Int.self, forKey: .resumeCount) ?? 0
        lastError = try values.decodeIfPresent(String.self, forKey: .lastError)
        audioRelativePath = try values.decodeIfPresent(String.self, forKey: .audioRelativePath)
        outputRelativePath = try values.decodeIfPresent(String.self, forKey: .outputRelativePath)
        audioArtifact = try values.decodeIfPresent(BackgroundBurnedExportArtifact.self, forKey: .audioArtifact)
        outputArtifact = try values.decodeIfPresent(BackgroundBurnedExportArtifact.self, forKey: .outputArtifact)
        audioStageComplete = try values.decodeIfPresent(Bool.self, forKey: .audioStageComplete) ?? false
        photosAssetIdentifier = try values.decodeIfPresent(String.self, forKey: .photosAssetIdentifier)
        deliveryNeedsUserConfirmation = try values.decodeIfPresent(Bool.self, forKey: .deliveryNeedsUserConfirmation) ?? false
        loudnessMeasurement = try values.decodeIfPresent(StreamingLoudnessMeasurement.self, forKey: .loudnessMeasurement)
        encodedLoudnessMeasurement = try values.decodeIfPresent(StreamingLoudnessMeasurement.self, forKey: .encodedLoudnessMeasurement)
        loudnessGainDB = try values.decodeIfPresent(Double.self, forKey: .loudnessGainDB)
        correctiveGainDB = try values.decodeIfPresent(Double.self, forKey: .correctiveGainDB)
        loudnessCorrectionCount = try values.decodeIfPresent(Int.self, forKey: .loudnessCorrectionCount) ?? 0
        loudnessAnalysisComplete = try values.decodeIfPresent(Bool.self, forKey: .loudnessAnalysisComplete) ?? false
    }

    var completedFrameCount: Int {
        completedChunks.reduce(0) { $0 + $1.frameCount }
    }

    var loudnessStateIsValid: Bool {
        (0 ... 1).contains(loudnessCorrectionCount)
            && [loudnessGainDB, correctiveGainDB].compactMap { $0 }.allSatisfy {
                $0.isFinite && (-96 ... 96).contains($0)
            }
            && (loudnessMeasurement?.isValid ?? true)
            && (encodedLoudnessMeasurement?.isValid ?? true)
            && (loudnessCorrectionCount == 0
                ? correctiveGainDB == nil
                : correctiveGainDB != nil && snapshot.loudnessNormalization?.enabled == true)
    }

    var progress: Double {
        guard snapshot.totalFrameCount > 0 else { return 0 }
        let videoWeight = 0.8
        let videoProgress = min(1, Double(completedFrameCount) / Double(snapshot.totalFrameCount))
        let remainingWeight = 1 - videoWeight
        switch phase {
        case .preparing:
            return 0
        case .renderingVideo:
            let inFlightProgress = Double(inFlightRange?.frameCount ?? 0)
                * min(1, max(0, phaseProgress))
                / Double(snapshot.totalFrameCount)
            return videoWeight * min(1, videoProgress + inFlightProgress)
        case .processingAudio:
            return videoWeight + remainingWeight * 0.35 * min(1, max(0, phaseProgress))
        case .assembling:
            return videoWeight + remainingWeight * (0.35 + 0.45 * min(1, max(0, phaseProgress)))
        case .delivering:
            return 0.98 + 0.02 * min(1, max(0, phaseProgress))
        case .completed:
            return 1
        case .paused, .recoveryRequired, .needsUserAction, .failed, .cancelled:
            return videoWeight * videoProgress
        }
    }
}

nonisolated enum BackgroundBurnedExportJobStoreError: Error, Equatable {
    case unavailable
    case invalidSnapshot
    case invalidManifest
    case unsupportedSchema(Int)
    case activeJobAlreadyExists
    case missingJob
    case invalidChunk
    case fileOutsideJob
    case fileIntegrityFailure
}

/// A store failure can reach `lastError` through `localizedDescription`; it
/// carries catalog source copy so the detail sheet can localize it.
extension BackgroundBurnedExportJobStoreError: LocalizedError {
    nonisolated var errorDescription: String? {
        switch self {
        case .activeJobAlreadyExists:
            AppUIStrings.backgroundBurnedExportAlreadyRunningMessage
        case .invalidSnapshot:
            AppUIStrings.backgroundBurnedExportInvalidSnapshotMessage
        case .invalidManifest, .unsupportedSchema, .missingJob:
            AppUIStrings.backgroundBurnedExportCheckpointUnavailableMessage
        case .unavailable, .invalidChunk, .fileOutsideJob, .fileIntegrityFailure:
            AppUIStrings.backgroundBurnedExportStorageFailedMessage
        }
    }
}

actor BackgroundBurnedExportJobStore {
    static let shared = BackgroundBurnedExportJobStore()

    private let rootURL: URL?
    private let fileManager: FileManager

    init(rootURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let rootURL {
            self.rootURL = rootURL
        } else if let appSupportURL = try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) {
            self.rootURL = appSupportURL.appendingPathComponent(
                "BackgroundBurnedExports",
                isDirectory: true
            )
        } else {
            self.rootURL = nil
        }
    }

    private static let cancelledTombstoneFilename = ".cancelled"

    nonisolated func markJobCancelledImmediately(_ jobID: UUID) {
        guard let rootURL else { return }
        let directory = rootURL.appendingPathComponent(jobID.uuidString.lowercased(), isDirectory: true)
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        let markerURL = directory.appendingPathComponent(Self.cancelledTombstoneFilename)
        try? Data().write(to: markerURL, options: .atomic)
    }

    private func isCancelledTombstonePresent(in directory: URL) -> Bool {
        fileManager.fileExists(
            atPath: directory.appendingPathComponent(Self.cancelledTombstoneFilename).path
        )
    }

    func createJob(snapshot: BackgroundBurnedExportSnapshot) throws -> BackgroundBurnedExportJob {
        guard snapshot.isValid() else {
            throw BackgroundBurnedExportJobStoreError.invalidSnapshot
        }
        let root = try requireRootURL()
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        try applyProtection(to: root)
        let directory = jobDirectory(for: snapshot.jobID, root: root)
        let existingJobs = try activeJobDirectories(in: root).filter {
            $0.standardizedFileURL != directory.standardizedFileURL
        }
        guard existingJobs.isEmpty else {
            throw BackgroundBurnedExportJobStoreError.activeJobAlreadyExists
        }
        guard !fileManager.fileExists(atPath: directory.appendingPathComponent("job.json").path) else {
            throw BackgroundBurnedExportJobStoreError.activeJobAlreadyExists
        }
        guard snapshotReferencesStayInsideJob(snapshot, directory: directory) else {
            throw BackgroundBurnedExportJobStoreError.invalidManifest
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try applyProtection(to: directory)
        let job = BackgroundBurnedExportJob(snapshot: snapshot)
        try write(job, to: directory)
        try? fileManager.removeItem(at: directory.appendingPathComponent(".staging"))
        _ = try? removeDeliveredJobs(
            createdBefore: snapshot.createdAt,
            keeping: snapshot.jobID
        )
        return job
    }

    func createStagingDirectory(jobID: UUID) throws -> URL {
        let root = try requireRootURL()
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        try applyProtection(to: root)
        guard try activeJobDirectories(in: root).isEmpty else {
            throw BackgroundBurnedExportJobStoreError.activeJobAlreadyExists
        }
        let directory = jobDirectory(for: jobID, root: root)
        guard !fileManager.fileExists(atPath: directory.path) else {
            throw BackgroundBurnedExportJobStoreError.activeJobAlreadyExists
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try applyProtection(to: directory)
        try Data().write(to: directory.appendingPathComponent(".staging"), options: .atomic)
        return directory
    }

    func discardIncompleteStagingDirectories() throws {
        let root = try requireRootURL()
        guard fileManager.fileExists(atPath: root.path) else { return }
        for directory in try fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) where (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            let manifestURL = directory.appendingPathComponent("job.json")
            let stagingURL = directory.appendingPathComponent(".staging")
            if isCancelledTombstonePresent(in: directory)
                || (fileManager.fileExists(atPath: stagingURL.path)
                    && !fileManager.fileExists(atPath: manifestURL.path)) {
                try fileManager.removeItem(at: directory)
            }
        }
    }

    func loadJob(_ jobID: UUID) throws -> BackgroundBurnedExportJob {
        let directory = jobDirectory(for: jobID, root: try requireRootURL())
        if isCancelledTombstonePresent(in: directory) {
            try? fileManager.removeItem(at: directory)
            throw BackgroundBurnedExportJobStoreError.missingJob
        }
        let manifestURL = directory.appendingPathComponent("job.json")
        guard fileManager.fileExists(atPath: manifestURL.path) else {
            throw BackgroundBurnedExportJobStoreError.missingJob
        }
        // A manifest that cannot be READ (locked or unavailable storage) says
        // nothing about its content: it must stay on disk, so it is not
        // `invalidManifest`, which `loadActiveJob` treats as unusable.
        let data: Data
        do {
            data = try Data(contentsOf: manifestURL)
        } catch {
            throw BackgroundBurnedExportJobStoreError.unavailable
        }
        do {
            var job = try JSONDecoder().decode(BackgroundBurnedExportJob.self, from: data)
            // Clip source URLs were stored as absolute paths. An app update can
            // move the data container, leaving every stored path pointing into
            // the old container UUID; re-root them into this job's directory
            // before the containment check rejects the whole job.
            if !snapshotReferencesStayInsideJob(job.snapshot, directory: directory),
               let rebased = Self.manifestDataRebasingJobDirectory(data, jobID: jobID, directory: directory),
               let rebasedJob = try? JSONDecoder().decode(BackgroundBurnedExportJob.self, from: rebased) {
                job = rebasedJob
            }
            guard job.snapshot.jobID == jobID else {
                throw BackgroundBurnedExportJobStoreError.invalidManifest
            }
            guard [2, BackgroundBurnedExportSnapshot.currentSchemaVersion].contains(job.snapshot.schemaVersion) else {
                throw BackgroundBurnedExportJobStoreError.unsupportedSchema(job.snapshot.schemaVersion)
            }
            guard job.snapshot.isValid(),
                  job.loudnessStateIsValid,
                  snapshotReferencesStayInsideJob(job.snapshot, directory: directory) else {
                throw BackgroundBurnedExportJobStoreError.invalidManifest
            }
            return job
        } catch let error as BackgroundBurnedExportJobStoreError {
            throw error
        } catch {
            throw BackgroundBurnedExportJobStoreError.invalidManifest
        }
    }

    /// Rewrites every `file://…/<jobID>` prefix in the manifest text to this
    /// job's current directory. Handles both escaped (`\/`) and plain slashes.
    nonisolated static func manifestDataRebasingJobDirectory(
        _ data: Data,
        jobID: UUID,
        directory: URL
    ) -> Data? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        let id = NSRegularExpression.escapedPattern(for: jobID.uuidString.lowercased())
        guard let expression = try? NSRegularExpression(
            pattern: "file:(?:\\\\?/)+[^\"]*?" + id,
            options: [.caseInsensitive]
        ) else { return nil }
        var currentPrefix = directory.standardizedFileURL.absoluteString
        while currentPrefix.hasSuffix("/") { currentPrefix.removeLast() }
        let replacement = NSRegularExpression.escapedTemplate(for: currentPrefix)
        let range = NSRange(text.startIndex..., in: text)
        guard expression.firstMatch(in: text, range: range) != nil else { return nil }
        let rewritten = expression.stringByReplacingMatches(
            in: text, range: range, withTemplate: replacement
        )
        return Data(rewritten.utf8)
    }

    func loadActiveJob() throws -> BackgroundBurnedExportJob? {
        let root = try requireRootURL()
        guard fileManager.fileExists(atPath: root.path) else { return nil }
        for directory in try fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) where (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            && isCancelledTombstonePresent(in: directory) {
            try? fileManager.removeItem(at: directory)
        }
        let directories = try activeJobDirectories(in: root)
        guard directories.count <= 1 else {
            throw BackgroundBurnedExportJobStoreError.invalidManifest
        }
        guard let directory = directories.first else { return nil }
        guard let jobID = UUID(uuidString: directory.lastPathComponent) else {
            throw BackgroundBurnedExportJobStoreError.invalidManifest
        }
        do {
            return try loadJob(jobID)
        } catch BackgroundBurnedExportJobStoreError.invalidManifest {
            // A manifest that cannot be read or re-rooted can never resume, yet
            // `activeJobDirectories` keeps counting it, so every later export
            // would fail as "already running". Remove only that unusable job.
            try removeJob(jobID)
            return nil
        }
    }

    func loadMostRecentCompletedResult() throws -> BackgroundBurnedExportJob? {
        let root = try requireRootURL()
        guard fileManager.fileExists(atPath: root.path) else { return nil }
        let directories = try fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        var jobs: [BackgroundBurnedExportJob] = []
        for directory in directories {
            guard (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                  let jobID = UUID(uuidString: directory.lastPathComponent),
                  let job = try? loadJob(jobID),
                  job.phase == .completed,
                  let outputArtifact = job.outputArtifact,
                  job.outputRelativePath == outputArtifact.relativePath,
                  Self.isArtifactPath(outputArtifact.relativePath, directoryName: "output") else {
                continue
            }
            if isValid(outputArtifact, in: directory) {
                jobs.append(job)
            }
        }
        return jobs.max { $0.snapshot.createdAt < $1.snapshot.createdAt }
    }

    func save(_ job: BackgroundBurnedExportJob) throws {
        let directory = jobDirectory(for: job.snapshot.jobID, root: try requireRootURL())
        guard job.snapshot.isValid(),
              snapshotReferencesStayInsideJob(job.snapshot, directory: directory),
              Self.hasValidChunkOrder(job),
              Self.hasValidArtifactMetadata(job) else {
            throw BackgroundBurnedExportJobStoreError.invalidManifest
        }
        guard fileManager.fileExists(atPath: directory.path) else {
            throw BackgroundBurnedExportJobStoreError.missingJob
        }
        if isCancelledTombstonePresent(in: directory) {
            throw CancellationError()
        }
        let persisted = try loadJob(job.snapshot.jobID)
        if job.phase == .completed,
           job.photosAssetIdentifier != nil,
           persisted.phase != .cancelled {
            // The video is already in Photos. A stop that raced the save must
            // not fence this record out, or the resumed job saves it twice.
        } else if persisted.executionGeneration != job.executionGeneration {
            let rotatesStopFence = persisted.stopReason != nil
                && persisted.stopReason == job.stopReason
                && persisted.phase == job.phase
                && (job.phase == .paused || job.phase == .recoveryRequired)
            let beginsFirstRun = persisted.phase == .preparing
                && job.phase == .renderingVideo
                && persisted.resumeCount == job.resumeCount
            let startsResumedRun = job.resumeCount > persisted.resumeCount
                && persisted.phase != .cancelled
                && persisted.phase != .completed
            guard rotatesStopFence || beginsFirstRun || startsResumedRun else {
                throw CancellationError()
            }
        } else if persisted.stopReason != nil,
                  job.stopReason == nil,
                  job.phase != .cancelled {
            throw CancellationError()
        } else if persisted.stopReason != nil,
                  persisted.stopReason == job.stopReason,
                  persisted.phase != job.phase,
                  job.phase != .cancelled {
            throw CancellationError()
        }
        try write(job, to: directory)
    }

    /// Returns `job` carrying the checkpoints the manifest already records.
    /// The runtime commits a chunk or artifact here before its report reaches
    /// the coordinator, so the coordinator's copy can be one checkpoint behind.
    /// A stop or resume built from that copy must never drop committed output.
    func mergingCommittedProgress(
        into job: BackgroundBurnedExportJob
    ) throws -> BackgroundBurnedExportJob {
        let persisted = try loadJob(job.snapshot.jobID)
        var merged = job
        merged.completedChunks = persisted.completedChunks
        merged.audioRelativePath = persisted.audioRelativePath
        merged.outputRelativePath = persisted.outputRelativePath
        merged.audioArtifact = persisted.audioArtifact
        merged.outputArtifact = persisted.outputArtifact
        merged.audioStageComplete = persisted.audioStageComplete
        merged.loudnessMeasurement = persisted.loudnessMeasurement
        merged.encodedLoudnessMeasurement = persisted.encodedLoudnessMeasurement
        merged.loudnessGainDB = persisted.loudnessGainDB
        merged.correctiveGainDB = persisted.correctiveGainDB
        merged.loudnessCorrectionCount = persisted.loudnessCorrectionCount
        merged.loudnessAnalysisComplete = persisted.loudnessAnalysisComplete
        return merged
    }

    /// Saves a coordinator stop record without overwriting checkpoints that
    /// were committed after the coordinator's copy was taken. The merge and
    /// the write run in one actor turn, so no commit can land between them.
    @discardableResult
    func saveKeepingCommittedProgress(
        _ job: BackgroundBurnedExportJob
    ) throws -> BackgroundBurnedExportJob {
        let merged = try mergingCommittedProgress(into: job)
        try save(merged)
        return merged
    }

    @discardableResult
    func reclaimStagedInputs(for jobID: UUID) throws -> Int64 {
        let directory = jobDirectory(for: jobID, root: try requireRootURL())
        return removeDirectoryReclaimingBytes(directory.appendingPathComponent("inputs", isDirectory: true))
    }

    @discardableResult
    func reclaimIntermediateStorageAfterOutputCommit(for jobID: UUID) throws -> Int64 {
        let directory = jobDirectory(for: jobID, root: try requireRootURL())
        let job = try loadJob(jobID)
        guard let outputArtifact = job.outputArtifact,
              isValid(outputArtifact, in: directory) else {
            throw BackgroundBurnedExportJobStoreError.invalidManifest
        }
        var reclaimedBytes: Int64 = 0
        for name in ["inputs", "chunks", "audio"] {
            reclaimedBytes += removeDirectoryReclaimingBytes(
                directory.appendingPathComponent(name, isDirectory: true)
            )
        }
        return reclaimedBytes
    }

    private func removeDirectoryReclaimingBytes(_ targetDirectory: URL) -> Int64 {
        guard fileManager.fileExists(atPath: targetDirectory.path) else { return 0 }
        var totalBytes: Int64 = 0
        if let enumerator = fileManager.enumerator(
            at: targetDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: []
        ) {
            for case let fileURL as URL in enumerator {
                guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                      values.isRegularFile == true else { continue }
                totalBytes += Int64(values.fileSize ?? 0)
            }
        }
        try? fileManager.removeItem(at: targetDirectory)
        return totalBytes
    }

    func validateInputFiles(for snapshot: BackgroundBurnedExportSnapshot) throws {
        let directory = jobDirectory(for: snapshot.jobID, root: try requireRootURL())
        guard snapshot.isValid(),
              snapshotReferencesStayInsideJob(snapshot, directory: directory) else {
            throw BackgroundBurnedExportJobStoreError.invalidManifest
        }
        for media in snapshot.mediaAssets + (snapshot.standaloneMedia.map { [$0] } ?? []) {
            try Task.checkCancellation()
            let url = media.fileURL(in: directory)
            guard fileManager.fileExists(atPath: url.path),
                  let attributes = try? fileManager.attributesOfItem(atPath: url.path),
                  (attributes[.size] as? NSNumber)?.int64Value == media.byteCount,
                  try Self.sha256(of: url) == media.sha256 else {
                throw BackgroundBurnedExportJobStoreError.fileIntegrityFailure
            }
        }
        for resource in snapshot.renderResources?.files ?? [] {
            try Task.checkCancellation()
            let url = resource.fileURL(in: directory)
            guard resource.isValid,
                  isRegularFileWithoutSymlink(url, containedIn: directory),
                  let attributes = try? fileManager.attributesOfItem(atPath: url.path),
                  (attributes[.size] as? NSNumber)?.int64Value == resource.byteCount,
                  try Self.sha256(of: url) == resource.sha256 else {
                throw BackgroundBurnedExportJobStoreError.fileIntegrityFailure
            }
        }
    }

    func writeDiagnostics(_ data: Data, jobID: UUID, filename: String) throws -> URL {
        guard !filename.isEmpty,
              !filename.contains("/"),
              !filename.contains("\\") else {
            throw BackgroundBurnedExportJobStoreError.fileOutsideJob
        }
        let directory = jobDirectory(for: jobID, root: try requireRootURL())
        let diagnosticsDirectory = directory.appendingPathComponent(
            "diagnostics",
            isDirectory: true
        )
        try fileManager.createDirectory(
            at: diagnosticsDirectory,
            withIntermediateDirectories: true
        )
        let url = diagnosticsDirectory.appendingPathComponent(filename)
        try data.write(to: url, options: .atomic)
        try applyProtection(to: url)
        return url
    }

    func copyInput(
        from sourceURL: URL,
        jobID: UUID,
        sourceIdentifier: String,
        clipIDs: [String],
        moveSource: Bool = false
    ) throws -> BackgroundBurnedExportMediaAsset {
        guard sourceURL.isFileURL,
              fileManager.fileExists(atPath: sourceURL.path) else {
            throw BackgroundBurnedExportJobStoreError.fileIntegrityFailure
        }
        let directory = jobDirectory(for: jobID, root: try requireRootURL())
        let inputDirectory = directory.appendingPathComponent("inputs", isDirectory: true)
        try fileManager.createDirectory(at: inputDirectory, withIntermediateDirectories: true)
        let extensionValue = sourceURL.pathExtension
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let fileName = "media-\(UUID().uuidString.lowercased())"
            + (extensionValue.isEmpty ? "" : ".\(extensionValue)")
        let destinationURL = inputDirectory.appendingPathComponent(fileName)
        if moveSource {
            try fileManager.moveItem(at: sourceURL, to: destinationURL)
        } else {
            try fileManager.copyItem(at: sourceURL, to: destinationURL)
        }
        try applyProtection(to: destinationURL)
        let values = try destinationURL.resourceValues(forKeys: [.fileSizeKey])
        let byteCount = Int64(values.fileSize ?? 0)
        guard byteCount > 0 else {
            try? fileManager.removeItem(at: destinationURL)
            throw BackgroundBurnedExportJobStoreError.fileIntegrityFailure
        }
        return BackgroundBurnedExportMediaAsset(
            sourceIdentifier: sourceIdentifier,
            clipIDs: clipIDs.sorted(),
            relativePath: "inputs/\(fileName)",
            byteCount: byteCount,
            sha256: try Self.sha256(of: destinationURL)
        )
    }

    func copyRenderResource(
        from sourceURL: URL,
        jobID: UUID,
        relativePath: String
    ) throws -> BackgroundBurnedExportFileAsset {
        let file = BackgroundBurnedExportFileAsset(
            relativePath: relativePath,
            byteCount: 1,
            sha256: String(repeating: "0", count: 64)
        )
        let sourceExists = fileManager.fileExists(atPath: sourceURL.path)
        guard sourceURL.isFileURL, sourceExists, file.isValid else {
            AutomationLogger.shared.log("background_burned_render_resource_source_rejected", fields: [
                "relative_path": .string(relativePath),
                "source_is_file_url": .bool(sourceURL.isFileURL),
                "source_exists": .bool(sourceExists),
                "asset_is_valid": .bool(file.isValid)
            ])
            throw BackgroundBurnedExportJobStoreError.fileOutsideJob
        }
        let directory = jobDirectory(for: jobID, root: try requireRootURL())
        let destinationURL = file.fileURL(in: directory)
        let destinationIsContained = isContained(destinationURL, in: directory)
        let destinationExists = fileManager.fileExists(atPath: destinationURL.path)
        guard destinationIsContained, !destinationExists else {
            AutomationLogger.shared.log("background_burned_render_resource_destination_rejected", fields: [
                "relative_path": .string(relativePath),
                "destination_is_contained": .bool(destinationIsContained),
                "destination_exists": .bool(destinationExists),
                "destination_path_has_job_prefix": .bool(
                    isURLStrictlyBelow(destinationURL, rootURL: directory)
                )
            ])
            throw BackgroundBurnedExportJobStoreError.fileOutsideJob
        }
        var parentURL = directory
        for component in file.relativePath.split(separator: "/").dropLast() {
            parentURL.appendPathComponent(String(component), isDirectory: true)
            if fileManager.fileExists(atPath: parentURL.path) {
                let values = try parentURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values.isDirectory == true, values.isSymbolicLink != true else {
                    AutomationLogger.shared.log("background_burned_render_resource_parent_rejected", fields: [
                        "relative_path": .string(relativePath),
                        "parent_component": .string(String(component)),
                        "is_directory": .bool(values.isDirectory == true),
                        "is_symbolic_link": .bool(values.isSymbolicLink == true)
                    ])
                    throw BackgroundBurnedExportJobStoreError.fileOutsideJob
                }
            } else {
                try fileManager.createDirectory(at: parentURL, withIntermediateDirectories: false)
            }
        }
        try fileManager.copyItem(at: sourceURL, to: destinationURL)
        try applyProtection(to: destinationURL)
        let values = try destinationURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        let byteCount = Int64(values.fileSize ?? 0)
        guard values.isRegularFile == true, byteCount > 0 else {
            try? fileManager.removeItem(at: destinationURL)
            throw BackgroundBurnedExportJobStoreError.fileIntegrityFailure
        }
        return BackgroundBurnedExportFileAsset(
            relativePath: relativePath,
            byteCount: byteCount,
            sha256: try Self.sha256(of: destinationURL)
        )
    }

    func commitChunk(
        temporaryURL: URL,
        job: BackgroundBurnedExportJob,
        range: BackgroundBurnedExportFrameRange,
        frameCount: Int,
        formatSignature: String
    ) throws -> (BackgroundBurnedExportJob, BackgroundBurnedExportChunk) {
        let directory = jobDirectory(for: job.snapshot.jobID, root: try requireRootURL())
        if isCancelledTombstonePresent(in: directory) {
            throw CancellationError()
        }
        var current = try loadJob(job.snapshot.jobID)
        guard current.executionGeneration == job.executionGeneration,
              current.phase != .cancelled else {
            throw CancellationError()
        }
        let expectedRanges = Self.expectedChunkRanges(for: job.snapshot)
        guard range.isValid(totalFrameCount: job.snapshot.totalFrameCount),
              current.phase == .renderingVideo,
              current.inFlightRange == range,
              expectedRanges.indices.contains(current.completedChunks.count),
              expectedRanges[current.completedChunks.count] == range,
              frameCount == range.frameCount,
              !formatSignature.isEmpty,
              current.completedChunks.first.map({ $0.formatSignature == formatSignature }) ?? true else {
            throw BackgroundBurnedExportJobStoreError.invalidChunk
        }
        guard isContained(temporaryURL, in: directory),
              fileManager.fileExists(atPath: temporaryURL.path) else {
            throw BackgroundBurnedExportJobStoreError.fileOutsideJob
        }
        let size = try fileManager.attributesOfItem(atPath: temporaryURL.path)[.size] as? NSNumber
        let byteCount = size?.int64Value ?? 0
        guard byteCount > 0 else {
            throw BackgroundBurnedExportJobStoreError.fileIntegrityFailure
        }
        let chunksDirectory = directory.appendingPathComponent("chunks", isDirectory: true)
        try fileManager.createDirectory(at: chunksDirectory, withIntermediateDirectories: true)
        let fileName = "chunk-\(String(format: "%08d", range.startFrame))-\(UUID().uuidString.lowercased())"
            + ".\(temporaryURL.pathExtension)"
        let destinationURL = chunksDirectory.appendingPathComponent(fileName)
        try fileManager.moveItem(at: temporaryURL, to: destinationURL)
        try applyProtection(to: destinationURL)

        let chunk = BackgroundBurnedExportChunk(
            range: range,
            relativePath: "chunks/\(fileName)",
            frameCount: frameCount,
            formatSignature: formatSignature,
            byteCount: byteCount,
            sha256: try Self.sha256(of: destinationURL)
        )
        current.completedChunks.append(chunk)
        current.inFlightRange = nil
        if current.phase != .paused && current.phase != .recoveryRequired {
            current.phase = .renderingVideo
        }
        current.phaseProgress = 0
        try write(current, to: directory)
        return (current, chunk)
    }

    func validateCompletedChunks(
        _ job: BackgroundBurnedExportJob
    ) throws -> (BackgroundBurnedExportJob, Int) {
        var job = job
        let directory = jobDirectory(for: job.snapshot.jobID, root: try requireRootURL())
        if let outputArtifact = job.outputArtifact,
           job.completedFrameCount == job.snapshot.totalFrameCount,
           job.audioStageComplete,
           isValid(outputArtifact, in: directory) {
            return (job, job.completedFrameCount)
        }
        var validated: [BackgroundBurnedExportChunk] = []
        var nextFrame = 0
        let expectedRanges = Self.expectedChunkRanges(for: job.snapshot)
        var didChange = false
        for chunk in job.completedChunks {
            try Task.checkCancellation()
            guard expectedRanges.indices.contains(validated.count),
                  chunk.range == expectedRanges[validated.count],
                  chunk.range.startFrame == nextFrame,
                  chunk.range.isValid(totalFrameCount: job.snapshot.totalFrameCount),
                  chunk.frameCount == chunk.range.frameCount,
                  Self.isArtifactPath(chunk.relativePath, directoryName: "chunks"),
                  !chunk.formatSignature.isEmpty,
                  validated.first.map({ $0.formatSignature == chunk.formatSignature }) ?? true else {
                break
            }
            let fileURL = directory.appendingPathComponent(chunk.relativePath)
            guard isContained(fileURL, in: directory),
                  let attributes = try? fileManager.attributesOfItem(atPath: fileURL.path),
                  (attributes[.size] as? NSNumber)?.int64Value == chunk.byteCount,
                  (try? Self.sha256(of: fileURL)) == chunk.sha256 else {
                break
            }
            validated.append(chunk)
            nextFrame = chunk.range.endFrame
        }
        if let artifact = job.audioArtifact,
           !isValid(artifact, in: directory) {
            removeArtifactIfSafe(artifact, in: directory)
            job.audioArtifact = nil
            job.audioRelativePath = nil
            job.audioStageComplete = false
            job.phase = .processingAudio
            job.lastError = AppUIStrings.backgroundBurnedExportAudioIntegrityFailedMessage
            didChange = true
        }
        if let artifact = job.outputArtifact,
           !isValid(artifact, in: directory) {
            removeArtifactIfSafe(artifact, in: directory)
            job.outputArtifact = nil
            job.outputRelativePath = nil
            job.phase = job.audioStageComplete ? .assembling : .processingAudio
            job.lastError = AppUIStrings.backgroundBurnedExportOutputIntegrityFailedMessage
            didChange = true
        }
        if validated.count != job.completedChunks.count {
            let preserved = Set(validated.map(\.relativePath))
            for chunk in job.completedChunks where !preserved.contains(chunk.relativePath) {
                guard Self.isSafeRelativePath(chunk.relativePath) else { continue }
                let fileURL = directory.appendingPathComponent(chunk.relativePath)
                if isContained(fileURL, in: directory) {
                    try? fileManager.removeItem(at: fileURL)
                }
            }
            job.completedChunks = validated
            job.phase = .renderingVideo
            job.phaseProgress = 0
            job.lastError = AppUIStrings.backgroundBurnedExportChunkIntegrityFailedMessage
            didChange = true
        }
        if job.audioStageComplete, job.audioArtifact == nil, job.audioRelativePath != nil {
            job.audioRelativePath = nil
            job.audioStageComplete = false
            didChange = true
        }
        if didChange {
            try write(job, to: directory)
        }
        removeUnreferencedArtifacts(for: job, validChunks: validated, in: directory)
        return (job, nextFrame)
    }

    func commitArtifact(
        temporaryURL: URL,
        job: BackgroundBurnedExportJob,
        kind: BackgroundBurnedExportArtifactKind,
        formatSignature: String
    ) throws -> (BackgroundBurnedExportJob, BackgroundBurnedExportArtifact) {
        let directory = jobDirectory(for: job.snapshot.jobID, root: try requireRootURL())
        if isCancelledTombstonePresent(in: directory) {
            throw CancellationError()
        }
        var current = try loadJob(job.snapshot.jobID)
        guard current.executionGeneration == job.executionGeneration,
              current.phase != .cancelled,
              !formatSignature.isEmpty else {
            throw CancellationError()
        }
        switch kind {
        case .audio:
            guard current.phase == .processingAudio,
                  current.completedFrameCount == current.snapshot.totalFrameCount,
                  !current.audioStageComplete else {
                throw BackgroundBurnedExportJobStoreError.invalidManifest
            }
        case .output:
            guard current.phase == .assembling,
                  current.completedFrameCount == current.snapshot.totalFrameCount,
                  current.audioStageComplete else {
                throw BackgroundBurnedExportJobStoreError.invalidManifest
            }
        }
        guard isContained(temporaryURL, in: directory),
              fileManager.fileExists(atPath: temporaryURL.path) else {
            throw BackgroundBurnedExportJobStoreError.fileOutsideJob
        }
        let byteCount = (try fileManager.attributesOfItem(atPath: temporaryURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        guard byteCount > 0 else {
            throw BackgroundBurnedExportJobStoreError.fileIntegrityFailure
        }
        let artifactDirectory = directory.appendingPathComponent(kind.directoryName, isDirectory: true)
        try fileManager.createDirectory(at: artifactDirectory, withIntermediateDirectories: true)
        let ext = temporaryURL.pathExtension.isEmpty ? "bin" : temporaryURL.pathExtension
        let fileName = "\(kind.fileName)-\(UUID().uuidString.lowercased()).\(ext)"
        let destinationURL = artifactDirectory.appendingPathComponent(fileName)
        try fileManager.moveItem(at: temporaryURL, to: destinationURL)
        try applyProtection(to: destinationURL)
        let artifact = BackgroundBurnedExportArtifact(
            relativePath: "\(kind.directoryName)/\(fileName)",
            formatSignature: formatSignature,
            byteCount: byteCount,
            sha256: try Self.sha256(of: destinationURL)
        )
        switch kind {
        case .audio:
            if let old = current.audioArtifact {
                try? fileManager.removeItem(at: directory.appendingPathComponent(old.relativePath))
            }
            current.audioArtifact = artifact
            current.audioRelativePath = artifact.relativePath
            current.audioStageComplete = true
        case .output:
            if let old = current.outputArtifact {
                try? fileManager.removeItem(at: directory.appendingPathComponent(old.relativePath))
            }
            current.outputArtifact = artifact
            current.outputRelativePath = artifact.relativePath
        }
        try write(current, to: directory)
        return (current, artifact)
    }

    func markAudioStageComplete(_ job: BackgroundBurnedExportJob) throws -> BackgroundBurnedExportJob {
        let directory = jobDirectory(for: job.snapshot.jobID, root: try requireRootURL())
        if isCancelledTombstonePresent(in: directory) {
            throw CancellationError()
        }
        var current = try loadJob(job.snapshot.jobID)
        guard current.executionGeneration == job.executionGeneration,
              current.phase == .processingAudio,
              current.completedFrameCount == current.snapshot.totalFrameCount,
              !current.audioStageComplete,
              current.audioArtifact == nil else {
            throw CancellationError()
        }
        current.audioStageComplete = true
        current.audioRelativePath = current.audioArtifact?.relativePath
        try write(current, to: directory)
        return current
    }

    func beginLoudnessCorrection(
        _ job: BackgroundBurnedExportJob,
        correctionGainDB: Double
    ) throws -> BackgroundBurnedExportJob {
        var current = try loadJob(job.snapshot.jobID)
        guard current.executionGeneration == job.executionGeneration,
              current.snapshot.loudnessNormalization?.enabled == true,
              current.audioStageComplete,
              current.loudnessCorrectionCount == 0,
              correctionGainDB.isFinite,
              (-96 ... 96).contains(correctionGainDB),
              let audioArtifact = current.audioArtifact else {
            throw BackgroundBurnedExportJobStoreError.invalidManifest
        }
        let directory = jobDirectory(for: job.snapshot.jobID, root: try requireRootURL())
        let oldOutputArtifact = current.outputArtifact
        current.audioArtifact = nil
        current.audioRelativePath = nil
        current.audioStageComplete = false
        current.outputArtifact = nil
        current.outputRelativePath = nil
        current.correctiveGainDB = correctionGainDB
        current.loudnessCorrectionCount = 1
        current.phase = .processingAudio
        current.phaseProgress = 0
        current.lastError = nil
        try write(current, to: directory)
        // Persist the correction intent before invalidating old artifacts. A
        // crash between these steps can only leave ignored files to reclaim;
        // it cannot leave a manifest pointing at already removed audio.
        removeArtifactIfSafe(audioArtifact, in: directory)
        if let oldOutputArtifact {
            removeArtifactIfSafe(oldOutputArtifact, in: directory)
        }
        return current
    }

    func resolveArtifactURL(_ artifact: BackgroundBurnedExportArtifact, jobID: UUID) throws -> URL {
        let directory = jobDirectory(for: jobID, root: try requireRootURL())
        let url = directory.appendingPathComponent(artifact.relativePath)
        guard Self.isSafeRelativePath(artifact.relativePath),
              (artifact.relativePath.hasPrefix("audio/") || artifact.relativePath.hasPrefix("output/")),
              isContained(url, in: directory),
              isValid(artifact, in: directory) else {
            throw BackgroundBurnedExportJobStoreError.fileIntegrityFailure
        }
        return url
    }

    func jobDirectoryURL(for jobID: UUID) throws -> URL {
        jobDirectory(for: jobID, root: try requireRootURL())
    }

    func removeJob(_ jobID: UUID) throws {
        let directory = jobDirectory(for: jobID, root: try requireRootURL())
        guard fileManager.fileExists(atPath: directory.path) else { return }
        try fileManager.removeItem(at: directory)
    }

    /// Removes finished job directories that a newer job has superseded.
    /// Only a completed job whose video is confirmed in Photos qualifies. A
    /// result that was never saved to Photos (declined, or a format delivered
    /// from Files) may be the only copy, so its directory is left untouched.
    @discardableResult
    func removeDeliveredJobs(
        createdBefore referenceDate: Date,
        keeping keptJobID: UUID
    ) throws -> [UUID] {
        let root = try requireRootURL()
        guard fileManager.fileExists(atPath: root.path) else { return [] }
        var removed: [UUID] = []
        for directory in try fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            guard (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                  let jobID = UUID(uuidString: directory.lastPathComponent),
                  jobID != keptJobID,
                  let job = try? loadJob(jobID),
                  job.phase == .completed,
                  !job.deliveryNeedsUserConfirmation,
                  job.photosAssetIdentifier != nil,
                  job.snapshot.createdAt < referenceDate else {
                continue
            }
            try fileManager.removeItem(at: directory)
            removed.append(jobID)
        }
        return removed
    }

    func removeIntermediateArtifacts(for jobID: UUID) throws {
        let job = try loadJob(jobID)
        let directory = jobDirectory(for: jobID, root: try requireRootURL())
        guard job.phase == .completed,
              let artifact = job.outputArtifact,
              Self.isArtifactPath(artifact.relativePath, directoryName: "output"),
              isValid(artifact, in: directory) else {
            throw BackgroundBurnedExportJobStoreError.invalidManifest
        }
        for name in ["inputs", "chunks", "audio"] {
            let url = directory.appendingPathComponent(name, isDirectory: true)
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
        }
    }

    private func requireRootURL() throws -> URL {
        guard let rootURL else { throw BackgroundBurnedExportJobStoreError.unavailable }
        return rootURL
    }

    private func activeJobDirectories(in root: URL) throws -> [URL] {
        try fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ).filter { url in
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                return false
            }
            guard UUID(uuidString: url.lastPathComponent) != nil else { return false }
            if isCancelledTombstonePresent(in: url) { return false }
            let manifestURL = url.appendingPathComponent("job.json")
            guard let data = try? Data(contentsOf: manifestURL) else {
                return FileManager.default.fileExists(
                    atPath: url.appendingPathComponent(".staging").path
                )
            }
            guard let job = try? JSONDecoder().decode(BackgroundBurnedExportJob.self, from: data) else {
                return true
            }
            return !job.phase.isTerminal
        }
    }

    private func jobDirectory(for jobID: UUID, root: URL) -> URL {
        root.appendingPathComponent(jobID.uuidString.lowercased(), isDirectory: true)
    }

    private func write(_ job: BackgroundBurnedExportJob, to directory: URL) throws {
        let data = try JSONEncoder().encode(job)
        try data.write(to: directory.appendingPathComponent("job.json"), options: .atomic)
        try applyProtection(to: directory.appendingPathComponent("job.json"))
    }

    private func applyProtection(to url: URL) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableURL = url
        try mutableURL.setResourceValues(values)
        #if os(iOS)
        try fileManager.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: url.path
        )
        #endif
    }

    private func isContained(_ url: URL, in directory: URL) -> Bool {
        isURLStrictlyBelow(url, rootURL: directory)
    }

    private func snapshotReferencesStayInsideJob(
        _ snapshot: BackgroundBurnedExportSnapshot,
        directory: URL
    ) -> Bool {
        let allowedSourcePaths = Set(
            (snapshot.mediaAssets + (snapshot.standaloneMedia.map { [$0] } ?? []))
                .map { Self.canonicalFileSystemPath($0.fileURL(in: directory), fileManager: fileManager) }
        )
        let resourcesStayInside = (snapshot.renderResources?.files ?? []).allSatisfy { resource in
            guard resource.isValid else { return false }
            return Self.isSafeRelativePath(resource.relativePath)
                && isURLStrictlyBelow(resource.fileURL(in: directory), rootURL: directory)
        }
        return resourcesStayInside && snapshot.clips.allSatisfy { clip in
            guard let sourceURL = clip.sourceURL, sourceURL.isFileURL else { return false }
            return allowedSourcePaths.contains(Self.canonicalFileSystemPath(sourceURL, fileManager: fileManager))
        }
    }

    private func isRegularFileWithoutSymlink(
        _ url: URL,
        containedIn directory: URL
    ) -> Bool {
        let standardizedDirectory = directory.standardizedFileURL
        let standardizedFile = url.standardizedFileURL
        let resolvedDirectory = Self.canonicalFileSystemPath(standardizedDirectory, fileManager: fileManager)
        let resolvedFile = Self.canonicalFileSystemPath(standardizedFile, fileManager: fileManager)
        guard Self.isPathStrictlyBelow(resolvedFile, rootPath: resolvedDirectory) else {
            return false
        }
        let relativePrefix = resolvedDirectory.hasSuffix("/") ? resolvedDirectory : resolvedDirectory + "/"
        let relativePath = String(resolvedFile.dropFirst(relativePrefix.count))
        let components = relativePath.split(separator: "/")
        guard !components.isEmpty else { return false }
        var currentURL = standardizedDirectory
        for (index, component) in components.enumerated() {
            currentURL.appendPathComponent(String(component))
            guard let values = try? currentURL.resourceValues(
                forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
            ), values.isSymbolicLink != true else {
                return false
            }
            if index == components.count - 1 {
                guard values.isRegularFile == true else { return false }
            } else if values.isDirectory != true {
                return false
            }
        }
        return true
    }

    private static func isPathStrictlyBelow(_ path: String, rootPath: String) -> Bool {
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return path.hasPrefix(prefix)
    }

    private func isURLStrictlyBelow(_ url: URL, rootURL: URL) -> Bool {
        Self.isPathStrictlyBelow(
            Self.canonicalFileSystemPath(url, fileManager: fileManager),
            rootPath: Self.canonicalFileSystemPath(rootURL, fileManager: fileManager)
        )
    }

    private static func canonicalFileSystemPath(_ url: URL, fileManager: FileManager) -> String {
        var existingAncestor = url.standardizedFileURL
        var missingComponents: [String] = []
        while !fileManager.fileExists(atPath: existingAncestor.path) {
            let parent = existingAncestor.deletingLastPathComponent()
            guard parent.path != existingAncestor.path else { break }
            missingComponents.insert(existingAncestor.lastPathComponent, at: 0)
            existingAncestor = parent
        }

        var path = existingAncestor.resolvingSymlinksInPath().standardizedFileURL.path
        for component in missingComponents {
            path = path.hasSuffix("/") ? path + component : path + "/" + component
        }
        return path
    }

    private static func isSafeRelativePath(_ path: String) -> Bool {
        let components = path.split(separator: "/")
        return !path.hasPrefix("/")
            && !components.isEmpty
            && components.allSatisfy { $0 != "." && $0 != ".." }
    }

    private static func isArtifactPath(_ path: String, directoryName: String) -> Bool {
        isSafeRelativePath(path) && path.hasPrefix("\(directoryName)/")
    }

    static func sha256(of url: URL) throws -> String {
        try Task.checkCancellation()
        let fd: Int32 = try url.withUnsafeFileSystemRepresentation { path in
            guard let path else {
                throw BackgroundBurnedExportJobStoreError.fileIntegrityFailure
            }
            let opened = Darwin.open(path, O_RDONLY)
            guard opened >= 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .ENOENT)
            }
            return opened
        }
        defer { _ = Darwin.close(fd) }
        _ = Darwin.fcntl(fd, F_NOCACHE, 1)

        let bufferSize = 1_048_576
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        var hasher = SHA256()
        var chunkIndex = 0
        try buffer.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            while true {
                if chunkIndex & 15 == 0 {
                    try Task.checkCancellation()
                }
                let bytesRead = Darwin.read(fd, baseAddress, bufferSize)
                if bytesRead > 0 {
                    chunkIndex += 1
                    hasher.update(
                        bufferPointer: UnsafeRawBufferPointer(start: baseAddress, count: bytesRead)
                    )
                } else if bytesRead == 0 {
                    break
                } else if errno == EINTR {
                    continue
                } else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
            }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func hasValidChunkOrder(_ job: BackgroundBurnedExportJob) -> Bool {
        var nextFrame = 0
        let expectedRanges = expectedChunkRanges(for: job.snapshot)
        for (index, chunk) in job.completedChunks.enumerated() {
            guard expectedRanges.indices.contains(index),
                  chunk.range == expectedRanges[index],
                  chunk.range.startFrame == nextFrame,
                  chunk.range.isValid(totalFrameCount: job.snapshot.totalFrameCount),
                  chunk.frameCount == chunk.range.frameCount,
                  chunk.byteCount > 0,
                  chunk.sha256.count == 64,
                  chunk.sha256.allSatisfy(\.isHexDigit),
                  isArtifactPath(chunk.relativePath, directoryName: "chunks"),
                  !chunk.formatSignature.isEmpty else {
                return false
            }
            if let firstSignature = job.completedChunks.first?.formatSignature,
               chunk.formatSignature != firstSignature {
                return false
            }
            nextFrame = chunk.range.endFrame
        }
        return true
    }

    private static func hasValidArtifactMetadata(_ job: BackgroundBurnedExportJob) -> Bool {
        func isValid(_ artifact: BackgroundBurnedExportArtifact?) -> Bool {
            guard let artifact else { return true }
            let directoryName = artifact.relativePath.hasPrefix("audio/") ? "audio" : "output"
            return isArtifactPath(artifact.relativePath, directoryName: directoryName)
                && artifact.byteCount > 0
                && artifact.sha256.count == 64
                && artifact.sha256.allSatisfy(\.isHexDigit)
                && !artifact.formatSignature.isEmpty
        }
        return isValid(job.audioArtifact)
            && isValid(job.outputArtifact)
            && (job.audioArtifact == nil || job.audioRelativePath == job.audioArtifact?.relativePath)
            && (job.outputArtifact == nil || job.outputRelativePath == job.outputArtifact?.relativePath)
    }

    private func isValid(_ artifact: BackgroundBurnedExportArtifact, in directory: URL) -> Bool {
        guard Self.isSafeRelativePath(artifact.relativePath),
              artifact.relativePath.hasPrefix("audio/") || artifact.relativePath.hasPrefix("output/"),
              !artifact.formatSignature.isEmpty else {
            return false
        }
        let url = directory.appendingPathComponent(artifact.relativePath)
        guard isContained(url, in: directory),
              let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              (attributes[.size] as? NSNumber)?.int64Value == artifact.byteCount,
              (try? Self.sha256(of: url)) == artifact.sha256 else {
            return false
        }
        return true
    }

    private func removeArtifactIfSafe(
        _ artifact: BackgroundBurnedExportArtifact,
        in directory: URL
    ) {
        guard Self.isSafeRelativePath(artifact.relativePath) else { return }
        let fileURL = directory.appendingPathComponent(artifact.relativePath)
        guard isContained(fileURL, in: directory) else { return }
        try? fileManager.removeItem(at: fileURL)
    }

    private func removeUnreferencedArtifacts(
        for job: BackgroundBurnedExportJob,
        validChunks: [BackgroundBurnedExportChunk],
        in directory: URL
    ) {
        var referencedPaths = Set(validChunks.map(\.relativePath))
        if let artifact = job.audioArtifact { referencedPaths.insert(artifact.relativePath) }
        if let artifact = job.outputArtifact { referencedPaths.insert(artifact.relativePath) }

        for directoryName in ["chunks", "audio", "output"] {
            let artifactDirectory = directory.appendingPathComponent(directoryName, isDirectory: true)
            guard let files = try? fileManager.contentsOfDirectory(
                at: artifactDirectory,
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            for fileURL in files {
                let relativePath = "\(directoryName)/\(fileURL.lastPathComponent)"
                guard !referencedPaths.contains(relativePath),
                      let values = try? fileURL.resourceValues(
                        forKeys: [.isRegularFileKey, .isSymbolicLinkKey]
                      ),
                      values.isRegularFile == true,
                      values.isSymbolicLink != true else {
                    continue
                }
                try? fileManager.removeItem(at: fileURL)
            }
        }

        guard let rootFiles = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        for fileURL in rootFiles {
            let filename = fileURL.lastPathComponent
            guard filename.hasPrefix("render-pending-")
                    || filename.hasPrefix("audio-pending-")
                    || filename.hasPrefix("output-pending-") else {
                continue
            }
            guard let values = try? fileURL.resourceValues(
                forKeys: [.isRegularFileKey, .isSymbolicLinkKey]
            ), values.isRegularFile == true, values.isSymbolicLink != true else {
                continue
            }
            try? fileManager.removeItem(at: fileURL)
        }
    }

    private static func expectedChunkRanges(
        for snapshot: BackgroundBurnedExportSnapshot
    ) -> [BackgroundBurnedExportFrameRange] {
        BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )
    }
}

extension AISSProjectMappedClip {
    func replacingSourceURL(_ sourceURL: URL?) -> Self {
        Self(
            id: id,
            timelineTrackID: timelineTrackID,
            timelineTrackType: timelineTrackType,
            timelineTrackOrder: timelineTrackOrder,
            order: order,
            kind: kind,
            sourceURL: sourceURL,
            displayName: displayName,
            timelineStartFrame: timelineStartFrame,
            timelineEndFrame: timelineEndFrame,
            timelineStart: timelineStart,
            timelineEnd: timelineEnd,
            sourceFrameCount: sourceFrameCount,
            sourceDuration: sourceDuration,
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceEndFrame,
            sourceStart: sourceStart,
            sourceEnd: sourceEnd,
            sourceMediaFrameCount: sourceMediaFrameCount,
            sourceMediaDuration: sourceMediaDuration,
            fps: fps,
            sourceSize: sourceSize,
            sourceInstanceID: sourceInstanceID
        )
    }
}
