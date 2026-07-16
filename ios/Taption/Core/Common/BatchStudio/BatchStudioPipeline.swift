import Foundation

/// Options captured once at the start of a run. The concrete STT model, VAD
/// sensitivity, recognition language, and subtitle style are inherited
/// implicitly from the editor's current menu settings by the pipeline
/// implementation that drives `ContentViewModel` — they are not re-encoded here.
struct BatchStudioProcessingOptions: Sendable, Equatable {
    /// Whether to also render a subtitle video for each item. Gated on the
    /// existing editor export setting ("기존 export 설정 on일 때만").
    var exportsSubtitleVideo: Bool

    init(exportsSubtitleVideo: Bool) {
        self.exportsSubtitleVideo = exportsSubtitleVideo
    }
}

/// What a single item produced. All fields optional so a partial pipeline
/// (e.g. export disabled) still reports what it wrote.
struct BatchStudioItemOutcome: Sendable, Equatable {
    var srtURL: URL?
    var subtitleVideoURL: URL?
    var projectURL: URL?

    init(srtURL: URL? = nil, subtitleVideoURL: URL? = nil, projectURL: URL? = nil) {
        self.srtURL = srtURL
        self.subtitleVideoURL = subtitleVideoURL
        self.projectURL = projectURL
    }
}

/// The per-item processing seam. `BatchStudioQueue` owns scan / state-machine /
/// policy and calls this to actually run one file through:
///
///   VAD → STT (inherited settings) → write SRT to the source folder →
///   (if `exportsSubtitleVideo`) subtitle video → save project (including the
///   VAD project asset, `AISSProjectVADAssetStore`) → show the item's thumbnail.
///
/// The production conformer is a `@MainActor` bridge over `ContentViewModel`
/// (device-verified). Tests use an in-memory fake. Keeping this a protocol keeps
/// the engine's logic fully unit-testable and the god-object coupling isolated
/// to one adapter.
protocol BatchStudioPipeline: Sendable {
    /// Processes one source file. Reports 0...1 progress. Throws to mark the
    /// item failed; the queue continues with the next item.
    func process(
        _ sourceURL: URL,
        options: BatchStudioProcessingOptions,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> BatchStudioItemOutcome
}
