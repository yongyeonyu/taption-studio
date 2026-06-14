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

        Task {
            let localDirectory = TaptionTemporaryWorkspace.videoCompatibilityDirectory()
            do {
                try TaptionTemporaryWorkspace.ensureDirectory(localDirectory)
                let outputURL = localDirectory.appendingPathComponent("transcoded_\(UUID().uuidString).mp4")

                guard let exportSession = AVAssetExportSession(
                    asset: asset,
                    presetName: AVAssetExportPresetHEVCHighestQuality
                ) else {
                    throw NSError(domain: "AV1Transcoder", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to create HEVC export session."])
                }

                exportSession.outputURL = outputURL
                exportSession.outputFileType = .mp4
                exportSession.shouldOptimizeForNetworkUse = true

                self.activeAV1TranscodeSession = exportSession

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

                guard exportSession.status == .completed else {
                    throw exportSession.error ?? NSError(domain: "AV1Transcoder", code: -2, userInfo: [NSLocalizedDescriptionKey: "Export not completed (Status: \(exportSession.status.rawValue))."])
                }

                self.isAV1TranscodingInProgress = false
                self.activeAV1TranscodeSession = nil
                self.av1TranscodingProgress = 1.0

                // Load the newly transcoded local file
                self.loadVideo(from: outputURL)
            } catch {
                self.isAV1TranscodingInProgress = false
                self.activeAV1TranscodeSession = nil
                self.statusMessage = "Conversion failed: \(error.localizedDescription)"
                self.selectedVideoURL = nil
                self.selectedPhotoLibraryVideoIdentifier = nil
            }
        }
    }

    func cancelAV1Transcoding() {
        av1TranscodingPrompt = nil
        selectedVideoURL = nil
        selectedPhotoLibraryVideoIdentifier = nil
    }

    func cancelAV1TranscodingActive() {
        activeAV1TranscodeSession?.cancelExport()
        isAV1TranscodingInProgress = false
        activeAV1TranscodeSession = nil
        av1TranscodingProgress = 0.0
        selectedVideoURL = nil
        selectedPhotoLibraryVideoIdentifier = nil
    }
}
