import Foundation
import TaptionSubtitlePolicy

public enum ServerSubtitleOutputKind: String, Codable, Sendable {
    case transparentMOV = "transparent_mov"
    case burnedVideo = "burned_video"
}

/// Codable request shared by the web server and a host renderer. The package
/// provides a concrete CoreText transparent-MOV host; burned output still
/// supplies its source-reader/compositor implementation through this seam.
public struct ServerSubtitleOutputRequest: Codable, Equatable, Sendable {
    public let kind: ServerSubtitleOutputKind
    public let sourceURL: URL?
    public let outputURL: URL?
    public let cues: [ServerSubtitleCueDTO]
    public let style: ServerSubtitleStyleDTO
    public let width: Int
    public let height: Int
    public let fps: Double

    public init(
        kind: ServerSubtitleOutputKind,
        sourceURL: URL? = nil,
        outputURL: URL? = nil,
        cues: [ServerSubtitleCueDTO],
        style: ServerSubtitleStyleDTO,
        width: Int,
        height: Int,
        fps: Double
    ) throws {
        if kind == .burnedVideo && sourceURL == nil {
            throw ServerSubtitleOutputValidationError.missingSource
        }
        if kind == .transparentMOV && sourceURL == nil && cues.isEmpty {
            throw ServerSubtitleOutputValidationError.emptyCues
        }
        guard width >= 2, height >= 2 else {
            throw ServerSubtitleOutputValidationError.invalidCanvas
        }
        guard fps.isFinite, fps > 0 else {
            throw ServerSubtitleOutputValidationError.invalidFPS
        }
        self.kind = kind
        self.sourceURL = sourceURL
        self.outputURL = outputURL
        self.cues = cues
        self.style = style.normalized
        self.width = SubtitlePresentationGeometry.safeEvenDimension(width)
        self.height = SubtitlePresentationGeometry.safeEvenDimension(height)
        self.fps = min(fps, 240)
    }
}

public enum ServerSubtitleOutputValidationError: Error, Equatable, Sendable {
    case missingSource
    case emptyCues
    case invalidCanvas
    case invalidFPS
}

/// Minimal injection seam for the macOS server.  Taption Studio's existing
/// hardware renderers can be connected without importing Studio UI or project
/// state into `TaptionVideoOutputKit`.
public struct ServerSubtitleVideoOutputAdapter: Sendable {
    public typealias Renderer = @Sendable (
        ServerSubtitleOutputRequest,
        @escaping @Sendable (Double) async -> Void
    ) async throws -> URL

    private let renderer: Renderer

    public init(renderer: @escaping Renderer) {
        self.renderer = renderer
    }

    public func render(
        request: ServerSubtitleOutputRequest,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> URL {
        try await renderer(request, reportProgress)
    }
}
