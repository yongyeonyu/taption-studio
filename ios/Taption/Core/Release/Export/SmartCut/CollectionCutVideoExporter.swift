import AVFoundation
import Foundation

/// Export boundary for already-resolved collection cuts. Queue/native-project
/// selection and security scopes remain owned by the caller for the full run.
nonisolated enum CollectionCutVideoExporter {
    enum Strategy: Sendable { case smartCut, reencode }

    struct Result: Sendable {
        let outputURL: URL
        let strategy: Strategy
        let smartCutDiagnostics: SmartCutVideoExportDiagnostics?
    }

    static func export(
        segments: [SmartCutVideoSegment],
        cues: [SmartCutSubtitleCue],
        strategy: Strategy,
        baseName: String,
        directory: URL,
        renderSize: CGSize,
        fps: Double,
        nameStore: SmartCutExportNameStore = .shared,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> Result {
        try Task.checkCancellation()
        guard !segments.isEmpty else { throw SmartCutVideoExportError.noSegments }
        var output = try await nameStore.reserveOutputURL(baseName: baseName, directory: directory)
        // The cut MOV and caption sidecar share the same ordinal. Preserve
        // foreign sidecars even when their matching MOV does not exist.
        while FileManager.default.fileExists(atPath: output.deletingPathExtension().appendingPathExtension("srt").path) {
            try Task.checkCancellation()
            output = try await nameStore.reserveOutputURL(baseName: baseName, directory: directory)
        }
        switch strategy {
        case .smartCut:
            let diagnostics = try await SmartCutVideoExporter.export(
                request: .init(segments: segments, cues: cues,
                    subtitleLanguageCode: "und", outputURL: output),
                reportProgress: reportProgress
            )
            return Result(outputURL: output, strategy: strategy, smartCutDiagnostics: diagnostics)
        case .reencode:
            // Flattened output does not carry a soft subtitle track. Do not
            // accept captions and silently discard them at this boundary.
            guard cues.isEmpty else {
                throw SmartCutVideoExportError.incompatibleSources("collection_reencode_soft_subtitles")
            }
            let runtime = try await CollectionCutCompositionBuilder.build(
                segments: segments, renderSize: renderSize, fps: fps, displayName: baseName
            )
            let (temporary, _) = try await BurnedSubtitleVideoExportRenderer.prepareAndRenderFlattenedVideo(
                source: .runtimeAsset(runtime), outputFormat: .mov,
                fallbackBaseName: baseName, fps: fps,
                canvasSettings: VideoCanvasDisplaySettings(
                    resolutionPreset: .custom, aspectRatioPreset: .custom,
                    customWidth: Int(renderSize.width), customHeight: Int(renderSize.height),
                    customAspectWidth: Int(renderSize.width), customAspectHeight: Int(renderSize.height)),
                reportProgress: reportProgress
            )
            try Task.checkCancellation()
            // Reserved ordinals are never reused, even on cancellation. Keep
            // the generated result if delivery fails; do not overwrite files.
            guard !FileManager.default.fileExists(atPath: output.path) else {
                throw SmartCutVideoExportError.writerFailed("collection_output_collision")
            }
            try FileManager.default.moveItem(at: temporary, to: output)
            return Result(outputURL: output, strategy: strategy, smartCutDiagnostics: nil)
        }
    }
}
