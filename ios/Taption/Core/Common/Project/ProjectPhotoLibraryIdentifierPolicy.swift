import Foundation

/// Pure normalization and identity rules shared by project import and runtime
/// media restoration. Keeping these rules outside `ContentViewModel` prevents
/// project parsing from depending on UI state.
nonisolated enum ProjectPhotoLibraryIdentifierPolicy {
    static func normalizedIdentifier(_ identifier: String?) -> String? {
        guard let candidate = PhotoLibraryVideoPlaybackPipeline
            .candidateLocalIdentifiers(from: identifier)
            .reversed()
            .first(where: { !$0.lowercased().hasPrefix("ph://") }) else {
            return nil
        }
        return (candidate.removingPercentEncoding ?? candidate)
            .precomposedStringWithCanonicalMapping
    }

    static func normalizedIdentifierCandidates(from identifier: String?) -> Set<String> {
        Set(
            PhotoLibraryVideoPlaybackPipeline
                .candidateLocalIdentifiers(from: identifier)
                .compactMap { candidate -> String? in
                    guard !candidate.lowercased().hasPrefix("ph://") else { return nil }
                    let normalized = (candidate.removingPercentEncoding ?? candidate)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .precomposedStringWithCanonicalMapping
                    return normalized.isEmpty ? nil : normalized
                }
        )
    }

    static func identifiersMatch(_ lhs: String?, _ rhs: String?) -> Bool {
        let left = normalizedIdentifierCandidates(from: lhs)
        let right = normalizedIdentifierCandidates(from: rhs)
        return !left.isEmpty && !right.isEmpty && !left.isDisjoint(with: right)
    }

    static func runtimeSourceIdentity(for url: URL) -> String {
        let value = url.isFileURL ? url.standardizedFileURL.path : url.absoluteString
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
    }

    static func runtimeSplitRootIdentity(for identity: String) -> String? {
        let trimmed = identity.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard !trimmed.isEmpty else { return nil }

        let nsValue = trimmed as NSString
        let pathExtension = nsValue.pathExtension
        var root = pathExtension.isEmpty ? trimmed : nsValue.deletingPathExtension
        while let cutRange = root.range(of: #"_cut_[0-9]+$"#, options: .regularExpression) {
            root.removeSubrange(cutRange)
        }
        guard !root.isEmpty else { return nil }
        return pathExtension.isEmpty ? root : "\(root).\(pathExtension)"
    }

    static func projectLocalIdentifierRoot(for identifier: String) -> String? {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard trimmed.hasPrefix("clip_") || trimmed.contains("_cut_") else { return nil }
        return runtimeSplitRootIdentity(for: trimmed)
    }

    static func identifier(from url: URL) -> String? {
        guard url.scheme?.lowercased() == "ph" else { return nil }
        let prefix = "ph://"
        var raw = url.absoluteString.hasPrefix(prefix)
            ? String(url.absoluteString.dropFirst(prefix.count))
            : "\(url.host ?? "")\(url.path)"
        if raw.hasPrefix("/") { raw.removeFirst() }
        let decoded = raw.removingPercentEncoding ?? raw
        let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
