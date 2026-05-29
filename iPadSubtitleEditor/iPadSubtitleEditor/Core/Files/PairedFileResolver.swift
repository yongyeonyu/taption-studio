import Foundation
import UniformTypeIdentifiers

enum PairedFileResolver {
    nonisolated private static let desktopMediaExtensionPriority = [
        "mp4", "mov", "m4v", "avi", "mkv"
    ]
    nonisolated private static let subtitleExtensionPriority = ["srt"]
    nonisolated private static let supportedVideoExtensions = Set(desktopMediaExtensionPriority)

    nonisolated static func expandedImportURLs(
        for urls: [URL],
        fileManager: FileManager = .default,
        startsSecurityScopedAccess: Bool = true
    ) -> [URL] {
        var resolved: [URL] = []
        var seen: Set<String> = []

        for url in urls {
            let accessedURLs = startsSecurityScopedAccess
                ? startSecurityScopedAccess(for: securityScopeCandidates(for: [url]))
                : []
            append(url, to: &resolved, seen: &seen)
            if let companion = companionURL(for: url, fileManager: fileManager) {
                append(companion, to: &resolved, seen: &seen)
            }
            stopSecurityScopedAccess(for: accessedURLs)
        }

        return resolved
    }

    nonisolated static func securityScopeCandidates(for urls: [URL]) -> [URL] {
        var candidates: [URL] = []
        var seen: Set<String> = []

        for url in urls {
            append(url, to: &candidates, seen: &seen)
            append(url.deletingLastPathComponent(), to: &candidates, seen: &seen)
        }

        return candidates
    }

    nonisolated private static func append(_ url: URL, to resolved: inout [URL], seen: inout Set<String>) {
        let key = normalizedKey(for: url)
        guard seen.insert(key).inserted else { return }
        resolved.append(url)
    }

    nonisolated private static func startSecurityScopedAccess(for urls: [URL]) -> [URL] {
        urls.filter { $0.startAccessingSecurityScopedResource() }
    }

    nonisolated private static func stopSecurityScopedAccess(for urls: [URL]) {
        urls.forEach { $0.stopAccessingSecurityScopedResource() }
    }

    nonisolated private static func companionURL(
        for url: URL,
        fileManager: FileManager
    ) -> URL? {
        let pathExtension = normalizedExtension(for: url)
        let baseName = normalizedBaseName(for: url)
        guard !baseName.isEmpty else { return nil }
        let isTextFile = isPlainTextFile(url)

        if pathExtension == "srt", let directMedia = firstExistingDirectSibling(
            for: url,
            extensions: desktopMediaExtensionPriority,
            fileManager: fileManager,
            isSupported: isVideoFile
        ) {
            return directMedia
        }

        if isTextFile, let directMedia = firstExistingDirectSibling(
            for: url,
            extensions: desktopMediaExtensionPriority,
            fileManager: fileManager,
            isSupported: isVideoFile
        ) {
            return directMedia
        }

        if isVideoFile(url), let directSubtitle = firstExistingDirectSibling(
            for: url,
            extensions: subtitleExtensionPriority,
            fileManager: fileManager,
            isSupported: isSRTFile
        ) {
            return directSubtitle
        }

        let parent = url.deletingLastPathComponent()
        let candidates = directoryContents(
            at: parent,
            fileManager: fileManager
        )

        let siblings = candidates
            .filter {
                normalizedBaseName(for: $0) == baseName &&
                normalizedKey(for: $0) != normalizedKey(for: url)
            }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }

        if pathExtension == "srt" {
            return siblings.first(where: isVideoFile)
        }

        if isVideoFile(url) {
            return siblings.first(where: isSRTFile)
        }

        if isTextFile {
            return siblings.first(where: isVideoFile)
        }

        return nil
    }

    nonisolated private static func firstExistingDirectSibling(
        for url: URL,
        extensions: [String],
        fileManager: FileManager,
        isSupported: (URL) -> Bool
    ) -> URL? {
        let stem = url.deletingPathExtension()
        for pathExtension in extensions {
            for candidateExtension in extensionCandidates(for: pathExtension) {
                let candidate = stem.appendingPathExtension(candidateExtension)
                guard normalizedKey(for: candidate) != normalizedKey(for: url) else { continue }
                if fileExists(at: candidate, fileManager: fileManager), isSupported(candidate) {
                    return candidate
                }
            }
        }
        return nil
    }

    nonisolated private static func extensionCandidates(for pathExtension: String) -> [String] {
        let lowercased = pathExtension.lowercased()
        let candidates = [
            pathExtension,
            lowercased,
            lowercased.uppercased(),
            lowercased.capitalized
        ]
        return candidates.reduce(into: []) { result, candidate in
            guard !result.contains(candidate) else { return }
            result.append(candidate)
        }
    }

    nonisolated static func isSRTFile(_ url: URL) -> Bool {
        normalizedExtension(for: url) == "srt"
    }

    nonisolated static func isAISSProjectFile(_ url: URL) -> Bool {
        normalizedExtension(for: url) == "aissproj"
    }

    nonisolated static func isVideoFile(_ url: URL) -> Bool {
        guard !isSRTFile(url), !isAISSProjectFile(url) else { return false }
        let pathExtension = normalizedExtension(for: url)
        if supportedVideoExtensions.contains(pathExtension) {
            return true
        }
        if let type = UTType(filenameExtension: pathExtension) {
            return type.conforms(to: .movie) || type.conforms(to: .video)
        }
        return false
    }

    nonisolated static func isPlainTextFile(_ url: URL) -> Bool {
        guard !isSRTFile(url), !isAISSProjectFile(url), !isVideoFile(url) else {
            return false
        }
        let pathExtension = normalizedExtension(for: url)
        guard !pathExtension.isEmpty,
              let type = UTType(filenameExtension: pathExtension) else {
            return false
        }
        return type.conforms(to: .plainText)
    }

    nonisolated private static func normalizedExtension(for url: URL) -> String {
        url.pathExtension.precomposedStringWithCanonicalMapping.lowercased()
    }

    nonisolated private static func normalizedBaseName(for url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    nonisolated private static func normalizedKey(for url: URL) -> String {
        url.standardizedFileURL.path
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    nonisolated private static func directoryContents(
        at url: URL,
        fileManager: FileManager
    ) -> [URL] {
        if let contents = try? fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            return contents
        }

        var coordinatedContents: [URL] = []
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url,
            options: [],
            error: &coordinationError
        ) { coordinatedURL in
            coordinatedContents = (try? fileManager.contentsOfDirectory(
                at: coordinatedURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
        }
        return coordinatedContents
    }

    nonisolated private static func fileExists(at url: URL, fileManager: FileManager) -> Bool {
        if fileManager.fileExists(atPath: url.path) {
            return true
        }

        var coordinatedExists = false
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url,
            options: [],
            error: &coordinationError
        ) { coordinatedURL in
            coordinatedExists = fileManager.fileExists(atPath: coordinatedURL.path)
        }
        return coordinatedExists
    }
}
