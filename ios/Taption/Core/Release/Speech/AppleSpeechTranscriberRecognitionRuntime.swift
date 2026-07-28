@preconcurrency import AVFoundation
import CoreMedia
import Foundation
#if canImport(Speech)
import Speech
#endif

nonisolated struct AppleSpeechTranscriberRecognitionOutput: Equatable, Sendable {
    let chunks: [AppleSpeechTranscriptionChunk]
    let resolvedLocaleIdentifier: String
    let assetStatusBeforeRecognition: String
    let installedAssetsDuringRecognition: Bool
    let elapsed: TimeInterval
}

nonisolated enum AppleSpeechTranscriberRecognitionError: Error, Equatable, Sendable {
    case requiresIOS26
    case frameworkUnavailable
    case permissionDenied
    case unsupportedLocale(String)
    case unsupportedAssets
    case assetInstallationUnavailable
    case assetInstallationIncomplete(String)
}

extension AppleSpeechTranscriberRecognitionError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .requiresIOS26:
            return "Apple SpeechTranscriber requires iOS 26 or later."
        case .frameworkUnavailable:
            return "Apple SpeechTranscriber is unavailable on this device."
        case .permissionDenied:
            return "Speech Recognition permission is required for Apple SpeechTranscriber."
        case .unsupportedLocale(let identifier):
            return "Apple SpeechTranscriber does not support \(identifier)."
        case .unsupportedAssets:
            return "Apple Speech assets are unavailable for the selected language."
        case .assetInstallationUnavailable:
            return "Apple Speech assets could not be prepared."
        case .assetInstallationIncomplete(let status):
            return "Apple Speech asset installation did not complete (\(status))."
        }
    }
}

actor AppleSpeechTranscriberRecognitionRuntime {
    func transcribe(
        audioURL: URL,
        requestedLocaleIdentifier: String
    ) async throws -> AppleSpeechTranscriberRecognitionOutput {
        guard AppleSpeechTranscriberModelAvailability.currentStatus != .requiresIOS26 else {
            throw AppleSpeechTranscriberRecognitionError.requiresIOS26
        }
        #if canImport(Speech)
        if #available(iOS 26.0, *) {
            return try await transcribeOnIOS26(
                audioURL: audioURL,
                requestedLocaleIdentifier: requestedLocaleIdentifier
            )
        }
        #endif
        throw AppleSpeechTranscriberRecognitionError.frameworkUnavailable
    }

    #if canImport(Speech)
    @available(iOS 26.0, *)
    private func transcribeOnIOS26(
        audioURL: URL,
        requestedLocaleIdentifier: String
    ) async throws -> AppleSpeechTranscriberRecognitionOutput {
        guard SpeechTranscriber.isAvailable else {
            throw AppleSpeechTranscriberRecognitionError.frameworkUnavailable
        }

        let requestedLocale = Locale(identifier: requestedLocaleIdentifier)
        guard let supportedLocale = await SpeechTranscriber.supportedLocale(
            equivalentTo: requestedLocale
        ) else {
            throw AppleSpeechTranscriberRecognitionError.unsupportedLocale(
                requestedLocaleIdentifier
            )
        }

        let started = ProcessInfo.processInfo.systemUptime
        let transcriber = SpeechTranscriber(
            locale: supportedLocale,
            preset: .timeIndexedTranscriptionWithAlternatives
        )
        let modules: [any SpeechModule] = [transcriber]
        let initialAssetStatus = await AssetInventory.status(forModules: modules)
        guard initialAssetStatus != .unsupported else {
            throw AppleSpeechTranscriberRecognitionError.unsupportedAssets
        }

        var installedAssetsDuringRecognition = false
        if initialAssetStatus != .installed {
            guard let installationRequest = try await AssetInventory.assetInstallationRequest(
                supporting: modules
            ) else {
                throw AppleSpeechTranscriberRecognitionError.assetInstallationUnavailable
            }
            try await installationRequest.downloadAndInstall()
            installedAssetsDuringRecognition = true
        }

        let installedAssetStatus = await AssetInventory.status(forModules: modules)
        guard installedAssetStatus == .installed else {
            throw AppleSpeechTranscriberRecognitionError.assetInstallationIncomplete(
                Self.assetStatusLabel(installedAssetStatus)
            )
        }

        let reservedLocale = try await AssetInventory.reserve(locale: supportedLocale)
        do {
            let output = try await analyze(
                audioURL: audioURL,
                transcriber: transcriber,
                modules: modules,
                resolvedLocaleIdentifier: supportedLocale.identifier,
                assetStatusBeforeRecognition: Self.assetStatusLabel(initialAssetStatus),
                installedAssetsDuringRecognition: installedAssetsDuringRecognition,
                started: started
            )
            if reservedLocale {
                _ = await AssetInventory.release(reservedLocale: supportedLocale)
            }
            return output
        } catch {
            if reservedLocale {
                _ = await AssetInventory.release(reservedLocale: supportedLocale)
            }
            throw error
        }
    }

    @available(iOS 26.0, *)
    private func analyze(
        audioURL: URL,
        transcriber: SpeechTranscriber,
        modules: [any SpeechModule],
        resolvedLocaleIdentifier: String,
        assetStatusBeforeRecognition: String,
        installedAssetsDuringRecognition: Bool,
        started: TimeInterval
    ) async throws -> AppleSpeechTranscriberRecognitionOutput {
        let analyzer = SpeechAnalyzer(
            modules: modules,
            options: SpeechAnalyzer.Options(
                priority: .userInitiated,
                modelRetention: .whileInUse
            )
        )
        let audioFile = try AVAudioFile(forReading: audioURL)
        let resultsTask = Task {
            var chunks: [AppleSpeechTranscriptionChunk] = []
            for try await result in transcriber.results {
                try Task.checkCancellation()
                guard result.isFinal else { continue }
                let start = CMTimeGetSeconds(result.range.start)
                let duration = CMTimeGetSeconds(result.range.duration)
                let text = String(result.text.characters)
                chunks.append(
                    AppleSpeechTranscriptionChunk(
                        startTime: start,
                        endTime: start + max(0, duration),
                        text: text,
                        isFinal: true,
                        backend: .speechTranscriber,
                        localeIdentifier: resolvedLocaleIdentifier
                    )
                )
            }
            return chunks
        }

        let chunks: [AppleSpeechTranscriptionChunk]
        do {
            chunks = try await withTaskCancellationHandler {
                try await analyzer.start(
                    inputAudioFile: audioFile,
                    finishAfterFile: true
                )
                let collected = try await resultsTask.value
                try Task.checkCancellation()
                return collected
            } onCancel: {
                resultsTask.cancel()
                Task {
                    await analyzer.cancelAndFinishNow()
                }
            }
        } catch {
            resultsTask.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }

        let finalizedChunks = Self.finalizedChunks(chunks)
        return AppleSpeechTranscriberRecognitionOutput(
            chunks: finalizedChunks,
            resolvedLocaleIdentifier: resolvedLocaleIdentifier,
            assetStatusBeforeRecognition: assetStatusBeforeRecognition,
            installedAssetsDuringRecognition: installedAssetsDuringRecognition,
            elapsed: max(0, ProcessInfo.processInfo.systemUptime - started)
        )
    }

    @available(iOS 26.0, *)
    private nonisolated static func assetStatusLabel(
        _ status: AssetInventory.Status
    ) -> String {
        switch status {
        case .unsupported:
            return "unsupported"
        case .supported:
            return "supported"
        case .downloading:
            return "downloading"
        case .installed:
            return "installed"
        @unknown default:
            return "unknown"
        }
    }
    #endif

    nonisolated static func finalizedChunks(
        _ chunks: [AppleSpeechTranscriptionChunk]
    ) -> [AppleSpeechTranscriptionChunk] {
        var seen = Set<String>()
        return chunks
            .filter { chunk in
                chunk.isFinal
                    && chunk.startTime.isFinite
                    && chunk.endTime.isFinite
                    && chunk.endTime >= chunk.startTime
                    && !chunk.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .sorted { lhs, rhs in
                if lhs.startTime != rhs.startTime {
                    return lhs.startTime < rhs.startTime
                }
                if lhs.endTime != rhs.endTime {
                    return lhs.endTime < rhs.endTime
                }
                return lhs.text < rhs.text
            }
            .filter { chunk in
                let key = [
                    String(format: "%.6f", chunk.startTime),
                    String(format: "%.6f", chunk.endTime),
                    chunk.text
                ].joined(separator: "|")
                return seen.insert(key).inserted
            }
    }
}
