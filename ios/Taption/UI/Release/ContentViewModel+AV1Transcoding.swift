import AVFoundation
import CoreMedia
import Foundation

extension ContentViewModel {
    func detectAV1Codec(in asset: AVAsset) async -> Bool {
        guard let tracks = try? await asset.load(.tracks) else { return false }
        for track in tracks {
            guard track.mediaType == .video else { continue }
            guard let formatDescriptions = try? await track.load(.formatDescriptions) else { continue }
            for desc in formatDescriptions {
                let codecType = CMFormatDescriptionGetMediaSubType(desc)
                let codecString = fourCharacterCode(codecType)
                if codecString == "av01" || codecString == "av1" {
                    return true
                }
            }
        }
        return false
    }

    private func fourCharacterCode(_ code: FourCharCode) -> String {
        String(bytes: [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ], encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
            .lowercased() ?? ""
    }

    func confirmAV1Transcoding() {
        guard let prompt = av1TranscodingPrompt else { return }
        guard !isAV1TranscodingInProgress else { return }

        let asset: AVAsset
        if let url = prompt.sourceURL {
            asset = Self.previewAsset(for: url)
        } else if let photoAsset = prompt.photoAsset {
            asset = photoAsset.asset
        } else {
            return
        }

        isAV1TranscodingInProgress = true
        av1TranscodingProgress = 0.0
        av1TranscodingPrompt = nil
        logAutomation(
            "av1_transcode_started",
            fields: [
                "filename": .string(prompt.displayName)
            ]
        )

        Task {
            let localDirectory = TaptionTemporaryWorkspace.videoCompatibilityDirectory()
            do {
                try TaptionTemporaryWorkspace.ensureDirectory(localDirectory)
                let exportConfiguration = try await makeAV1HEVCExportSession(
                    for: asset,
                    outputDirectory: localDirectory
                )
                let exportSession = exportConfiguration.session
                let outputURL = exportConfiguration.outputURL

                self.activeAV1TranscodeSession = exportSession
                self.activeAV1TranscodeOutputURL = outputURL
                self.logAutomation(
                    "av1_transcode_session_prepared",
                    fields: [
                        "filename": .string(prompt.displayName),
                        "preset": .string(exportSession.presetName),
                        "output_type": .string(exportSession.outputFileType?.rawValue ?? "")
                    ]
                )

                let progressTask = Task { [weak self] in
                    while !Task.isCancelled {
                        let status = exportSession.status
                        if status == .exporting {
                            let progress = Double(exportSession.progress)
                            await MainActor.run {
                                self?.av1TranscodingProgress = progress
                            }
                        } else if status == .completed || status == .failed || status == .cancelled {
                            break
                        }
                        try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
                    }
                }

                await exportSession.export()
                progressTask.cancel()

                if exportSession.status == .cancelled {
                    return
                }

                guard exportSession.status == .completed else {
                    throw exportSession.error ?? NSError(domain: "AV1Transcoder", code: -2, userInfo: [NSLocalizedDescriptionKey: "Export not completed (Status: \(exportSession.status.rawValue))."])
                }

                self.isAV1TranscodingInProgress = false
                self.activeAV1TranscodeSession = nil
                self.activeAV1TranscodeOutputURL = nil
                self.av1TranscodingProgress = 1.0
                let copiedOutputURL = self.copyForcedAV1TranscodeOutputIfNeeded(sourceURL: outputURL)
                self.logAutomation(
                    "av1_transcode_completed",
                    fields: [
                        "status": .string("ok"),
                        "filename": .string(prompt.displayName),
                        "output_filename": .string(AutomationLogger.pathTail(outputURL)),
                        "copied_output_filename": .string(copiedOutputURL.map(AutomationLogger.pathTail) ?? "")
                    ]
                )

                self.loadVideoDirectlyIfAllowed(
                    from: outputURL,
                    displayName: prompt.displayName,
                    skipAV1Prompt: true
                )
            } catch {
                let exportError = self.activeAV1TranscodeSession?.error as NSError?
                let statusRaw = self.activeAV1TranscodeSession?.status.rawValue ?? -1
                self.isAV1TranscodingInProgress = false
                self.activeAV1TranscodeSession = nil
                if let outputURL = self.activeAV1TranscodeOutputURL {
                    try? FileManager.default.removeItem(at: outputURL)
                }
                self.activeAV1TranscodeOutputURL = nil
                self.statusMessage = "H.265 conversion failed: \(error.localizedDescription)"
                self.logAutomation(
                    "av1_transcode_completed",
                    fields: [
                        "status": .string("error"),
                        "filename": .string(prompt.displayName),
                        "reason": .string(exportError?.localizedDescription ?? error.localizedDescription),
                        "status_raw": .int(statusRaw),
                        "error_domain": .string(exportError?.domain ?? ""),
                        "error_code": .int(exportError?.code ?? 0)
                    ]
                )
            }
        }
    }

    func cancelAV1Transcoding() {
        if let prompt = av1TranscodingPrompt {
            logAutomation(
                "av1_transcode_prompt_dismissed",
                fields: [
                    "status": .string("cancelled"),
                    "filename": .string(prompt.displayName)
                ]
            )
        }
        av1TranscodingPrompt = nil
    }

    func cancelAV1TranscodingActive() {
        activeAV1TranscodeSession?.cancelExport()
        isAV1TranscodingInProgress = false
        activeAV1TranscodeSession = nil
        av1TranscodingProgress = 0.0
        if let outputURL = activeAV1TranscodeOutputURL {
            try? FileManager.default.removeItem(at: outputURL)
        }
        activeAV1TranscodeOutputURL = nil
        statusMessage = "H.265 conversion cancelled."
        logAutomation(
            "av1_transcode_completed",
            fields: [
                "status": .string("cancelled")
            ]
        )
    }

    private func makeAV1HEVCExportSession(
        for asset: AVAsset,
        outputDirectory: URL
    ) async throws -> AV1HEVCExportSessionConfiguration {
        let profile = try await av1TranscodeVideoProfile(for: asset)
        let presetCandidates = BurnedSubtitleVideoEncodingPolicy.hevcPresetCandidates(
            renderWidth: profile.renderWidth,
            renderHeight: profile.renderHeight
        )
        let compatiblePresets = AVAssetExportSession.exportPresets(compatibleWith: asset)
        guard let presetName = presetCandidates.first(where: { compatiblePresets.contains($0) }),
              let exportSession = AVAssetExportSession(asset: asset, presetName: presetName) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create a compatible HEVC export session."]
            )
        }

        let outputFileType = exportSession.supportedFileTypes.contains(.mp4)
            ? .mp4
            : (exportSession.supportedFileTypes.first ?? .mov)
        let outputURL = outputDirectory
            .appendingPathComponent("transcoded_\(UUID().uuidString)")
            .appendingPathExtension(preferredPathExtension(for: outputFileType))
        exportSession.outputURL = outputURL
        exportSession.outputFileType = outputFileType
        exportSession.shouldOptimizeForNetworkUse = true
        exportSession.videoComposition = profile.makeVideoComposition(for: asset)
        return AV1HEVCExportSessionConfiguration(
            session: exportSession,
            outputURL: outputURL
        )
    }

    private func preferredPathExtension(for fileType: AVFileType) -> String {
        switch fileType {
        case .mp4:
            return "mp4"
        case .m4v:
            return "m4v"
        case .mov:
            return "mov"
        default:
            return "mov"
        }
    }

    private func copyForcedAV1TranscodeOutputIfNeeded(sourceURL: URL) -> URL? {
        guard let rawPath = ProcessInfo.processInfo.environment["AISS_FORCE_AV1_TRANSCODE_OUTPUT_PATH"],
              !rawPath.isEmpty else {
            return nil
        }

        let destinationURL = URL(fileURLWithPath: rawPath)
        do {
            let parentURL = destinationURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parentURL, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            logAutomation(
                "av1_transcode_output_copied",
                fields: [
                    "status": .string("ok"),
                    "filename": .string(destinationURL.lastPathComponent)
                ]
            )
            return destinationURL
        } catch {
            logAutomation(
                "av1_transcode_output_copied",
                fields: [
                    "status": .string("error"),
                    "filename": .string(destinationURL.lastPathComponent),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return nil
        }
    }

    private func av1TranscodeVideoProfile(for asset: AVAsset) async throws -> AV1TranscodeVideoProfile {
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -3,
                userInfo: [NSLocalizedDescriptionKey: "The source video track is missing."]
            )
        }

        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        let nominalFrameRate = Double(try await videoTrack.load(.nominalFrameRate))
        let duration = try await asset.load(.duration)
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let renderSize = CGSize(
            width: abs(transformedRect.width),
            height: abs(transformedRect.height)
        )
        let fps = max(1, nominalFrameRate > 0 ? nominalFrameRate : 30)

        return AV1TranscodeVideoProfile(
            videoTrack: videoTrack,
            preferredTransform: preferredTransform,
            renderSize: renderSize,
            duration: duration,
            frameDuration: CMTime(
                seconds: 1.0 / fps,
                preferredTimescale: 600
            )
        )
    }
}

private struct AV1TranscodeVideoProfile {
    let videoTrack: AVAssetTrack
    let preferredTransform: CGAffineTransform
    let renderSize: CGSize
    let duration: CMTime
    let frameDuration: CMTime

    var renderWidth: Int {
        max(2, Int(renderSize.width.rounded()))
    }

    var renderHeight: Int {
        max(2, Int(renderSize.height.rounded()))
    }

    func makeVideoComposition(for asset: AVAsset) -> AVMutableVideoComposition {
        let composition = AVMutableVideoComposition()
        composition.renderSize = CGSize(
            width: CGFloat(renderWidth),
            height: CGFloat(renderHeight)
        )
        composition.frameDuration = frameDuration

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)

        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
        layerInstruction.setTransform(preferredTransform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        composition.instructions = [instruction]
        return composition
    }
}

private struct AV1HEVCExportSessionConfiguration {
    let session: AVAssetExportSession
    let outputURL: URL
}
