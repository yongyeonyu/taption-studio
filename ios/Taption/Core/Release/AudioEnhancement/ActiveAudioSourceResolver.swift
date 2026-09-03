import Foundation

/// Resolves the effective audio URL without replacing the project's canonical
/// source URL. Enhanced URLs are valid only for the duration of `consume`.
nonisolated struct ActiveAudioSourceResolver: Sendable {
    typealias SourceIdentity = AudioEnhancementAssetStore.SourceIdentity

    enum Resolution: Equatable, Sendable {
        case original
        case enhanced
        case unavailable(reason: String)
    }

    let projectURL: URL

    init(projectURL: URL) {
        self.projectURL = projectURL
    }

    @discardableResult
    func consumeResolvedURL<Result>(
        source: SourceIdentity,
        originalURL: URL,
        _ consume: (URL) throws -> Result
    ) rethrows -> (resolution: Resolution, result: Result?) {
        switch AudioEnhancementAssetStore.restore(
            projectURL: projectURL,
            expectedSource: source,
            sourceMediaURL: originalURL
        ) {
        case .miss(let reason):
            guard reason == "manifest_missing" else {
                return (.unavailable(reason: reason), nil)
            }
            return (.original, try consume(originalURL))
        case .restored(let asset):
            switch asset.manifest.selection {
            case .original:
                return (.original, try consume(originalURL))
            case .enhanced:
                var result: Result?
                let consumed = try asset.consumeSelectedEnhancedURL {
                    result = try consume($0)
                }
                guard consumed else {
                    return (.unavailable(reason: "enhanced_asset_changed"), nil)
                }
                return (.enhanced, result)
            }
        }
    }

    /// Resolves a project-owned derivative when the caller has the canonical
    /// media file but not the persisted audio-track identity. The manifest is
    /// matched by the live original SHA and then fully revalidated by the
    /// asset store before the selected URL is consumed.
    @discardableResult
    func consumeResolvedURL<Result>(
        originalURL: URL,
        _ consume: (URL) throws -> Result
    ) rethrows -> (resolution: Resolution, result: Result?) {
        switch AudioEnhancementAssetStore.restoreMatchingSource(
            projectURL: projectURL,
            sourceMediaURL: originalURL
        ) {
        case .miss(let reason):
            guard reason == "manifest_missing" else {
                return (.unavailable(reason: reason), nil)
            }
            return (.original, try consume(originalURL))
        case .restored(let asset):
            switch asset.manifest.selection {
            case .original:
                return (.original, try consume(originalURL))
            case .enhanced:
                var result: Result?
                let consumed = try asset.consumeSelectedEnhancedURL {
                    result = try consume($0)
                }
                guard consumed else {
                    return (.unavailable(reason: "enhanced_asset_changed"), nil)
                }
                return (.enhanced, result)
            }
        }
    }

    func bypass(source: SourceIdentity, originalURL: URL) -> Bool {
        setSelection(.original, source: source, originalURL: originalURL)
    }

    func reactivate(source: SourceIdentity, originalURL: URL) -> Bool {
        setSelection(.enhanced, source: source, originalURL: originalURL)
    }

    func remove(source: SourceIdentity) -> Bool {
        AudioEnhancementAssetStore.remove(projectURL: projectURL, source: source)
    }

    private func setSelection(
        _ selection: AudioEnhancementAssetStore.Selection,
        source: SourceIdentity,
        originalURL: URL
    ) -> Bool {
        AudioEnhancementAssetStore.setSelection(
            selection,
            projectURL: projectURL,
            expectedSource: source,
            sourceMediaURL: originalURL
        )
    }

}
