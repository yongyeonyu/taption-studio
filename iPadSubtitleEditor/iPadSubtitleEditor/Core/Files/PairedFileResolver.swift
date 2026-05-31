import Foundation
import UniformTypeIdentifiers

enum PairedFileResolver {
    nonisolated private static let desktopMediaExtensionPriority = [
        "mp4", "mov", "m4v", "avi", "mkv"
    ]
    nonisolated private static let subtitleExtensionPriority = ["srt"]
    nonisolated private static let supportedVideoExtensions = Set(desktopMediaExtensionPriority)
    nonisolated private static let companionSuffixPriority = [
        "caption",
        "captions",
        "subtitle",
        "subtitles",
        "english",
        "speaker",
        "final",
        "merged",
        "burned",
        "script",
        "dialogue",
        "dialog",
        "scripted",
        "자막",
        "자막소스",
        "자막입힘",
        "영어",
        "영문",
        "화자",
        "완성",
        "통합"
    ]
    nonisolated private static let companionSuffixTokens = Set(companionSuffixPriority)
    nonisolated private static let embeddedExtensionTokens = Set(
        desktopMediaExtensionPriority + subtitleExtensionPriority + ["txt", "text"]
    )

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
        if pathExtension == "srt", let canonicalMedia = firstExistingCanonicalSibling(
            for: url,
            extensions: desktopMediaExtensionPriority,
            fileManager: fileManager,
            isSupported: isVideoFile
        ) {
            return canonicalMedia
        }

        if isTextFile, let directMedia = firstExistingDirectSibling(
            for: url,
            extensions: desktopMediaExtensionPriority,
            fileManager: fileManager,
            isSupported: isVideoFile
        ) {
            return directMedia
        }
        if isTextFile, let canonicalMedia = firstExistingCanonicalSibling(
            for: url,
            extensions: desktopMediaExtensionPriority,
            fileManager: fileManager,
            isSupported: isVideoFile
        ) {
            return canonicalMedia
        }

        if isVideoFile(url), let directSubtitle = firstExistingDirectSibling(
            for: url,
            extensions: subtitleExtensionPriority,
            fileManager: fileManager,
            isSupported: isSRTFile
        ) {
            return directSubtitle
        }
        if isVideoFile(url), let decoratedSubtitle = firstExistingDecoratedSibling(
            for: url,
            extensions: subtitleExtensionPriority,
            fileManager: fileManager,
            isSupported: isSRTFile
        ) {
            return decoratedSubtitle
        }

        let parent = url.deletingLastPathComponent()
        let candidates = directoryContents(
            at: parent,
            fileManager: fileManager
        )

        let siblings = candidates
            .filter { normalizedKey(for: $0) != normalizedKey(for: url) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
        let exactBaseSiblings = siblings.filter {
            normalizedBaseName(for: $0) == baseName
        }

        if pathExtension == "srt" {
            if let exactVideo = preferredSupportedSibling(
                in: exactBaseSiblings,
                extensions: desktopMediaExtensionPriority,
                isSupported: isVideoFile
            ) {
                return exactVideo
            }
            return preferredCanonicalSibling(
                for: url,
                in: siblings,
                extensions: desktopMediaExtensionPriority,
                isSupported: isVideoFile
            )
        }

        if isVideoFile(url) {
            if let exactSubtitle = preferredSupportedSibling(
                in: exactBaseSiblings,
                extensions: subtitleExtensionPriority,
                isSupported: isSRTFile
            ) {
                return exactSubtitle
            }
            return preferredCanonicalSibling(
                for: url,
                in: siblings,
                extensions: subtitleExtensionPriority,
                isSupported: isSRTFile
            )
        }

        if isTextFile {
            if let exactVideo = preferredSupportedSibling(
                in: exactBaseSiblings,
                extensions: desktopMediaExtensionPriority,
                isSupported: isVideoFile
            ) {
                return exactVideo
            }
            return preferredCanonicalSibling(
                for: url,
                in: siblings,
                extensions: desktopMediaExtensionPriority,
                isSupported: isVideoFile
            )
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
                if let existingCandidate = existingResolvedURL(at: candidate, fileManager: fileManager),
                   isSupported(existingCandidate) {
                    return existingCandidate
                }
            }
        }
        return nil
    }

    nonisolated private static func firstExistingCanonicalSibling(
        for url: URL,
        extensions: [String],
        fileManager: FileManager,
        isSupported: (URL) -> Bool
    ) -> URL? {
        let canonicalStem = normalizedCompanionStem(for: url)
        let baseName = normalizedBaseName(for: url)
        guard !canonicalStem.isEmpty, canonicalStem != baseName else { return nil }
        return firstExistingSibling(
            in: url.deletingLastPathComponent(),
            stems: [canonicalStem],
            extensions: extensions,
            fileManager: fileManager,
            isSupported: isSupported,
            excluding: url
        )
    }

    nonisolated private static func firstExistingDecoratedSibling(
        for url: URL,
        extensions: [String],
        fileManager: FileManager,
        isSupported: (URL) -> Bool
    ) -> URL? {
        let baseName = normalizedBaseName(for: url)
        guard !baseName.isEmpty else { return nil }
        return firstExistingSibling(
            in: url.deletingLastPathComponent(),
            stems: decoratedCompanionStemCandidates(for: baseName),
            extensions: extensions,
            fileManager: fileManager,
            isSupported: isSupported,
            excluding: url
        )
    }

    nonisolated private static func firstExistingSibling(
        in parent: URL,
        stems: [String],
        extensions: [String],
        fileManager: FileManager,
        isSupported: (URL) -> Bool,
        excluding excludedURL: URL
    ) -> URL? {
        for stem in stems {
            for pathExtension in extensions {
                for candidateExtension in extensionCandidates(for: pathExtension) {
                    let candidate = parent
                        .appendingPathComponent(stem, isDirectory: false)
                        .appendingPathExtension(candidateExtension)
                    guard normalizedKey(for: candidate) != normalizedKey(for: excludedURL) else { continue }
                    if let existingCandidate = existingResolvedURL(at: candidate, fileManager: fileManager),
                       isSupported(existingCandidate) {
                        return existingCandidate
                    }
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

    nonisolated private static func decoratedCompanionStemCandidates(for baseName: String) -> [String] {
        var candidates: [String] = []
        var seen: Set<String> = []

        func append(_ candidate: String) {
            guard !candidate.isEmpty else { return }
            guard seen.insert(candidate).inserted else { return }
            candidates.append(candidate)
        }

        for suffix in companionSuffixPriority {
            append("\(baseName)_\(suffix)")
        }

        for firstSuffix in companionSuffixPriority {
            for secondSuffix in companionSuffixPriority where secondSuffix != firstSuffix {
                append("\(baseName)_\(firstSuffix)_\(secondSuffix)")
            }
        }

        for number in 2...4 {
            for suffix in companionSuffixPriority {
                append("\(baseName)_\(number)_\(suffix)")
            }
        }

        return candidates
    }

    nonisolated private static func preferredCanonicalSibling(
        for url: URL,
        in siblings: [URL],
        extensions: [String],
        isSupported: (URL) -> Bool
    ) -> URL? {
        let canonicalStem = normalizedCompanionStem(for: url)
        guard !canonicalStem.isEmpty else { return nil }
        let canonicalMatches = siblings.filter {
            normalizedCompanionStem(for: $0) == canonicalStem
        }
        return preferredSupportedSibling(
            in: canonicalMatches,
            extensions: extensions,
            isSupported: isSupported
        )
    }

    nonisolated private static func preferredSupportedSibling(
        in urls: [URL],
        extensions: [String],
        isSupported: (URL) -> Bool
    ) -> URL? {
        urls
            .filter(isSupported)
            .sorted { lhs, rhs in
                let lhsDecorationPenalty = companionDecorationPenalty(for: lhs)
                let rhsDecorationPenalty = companionDecorationPenalty(for: rhs)
                if lhsDecorationPenalty != rhsDecorationPenalty {
                    return lhsDecorationPenalty < rhsDecorationPenalty
                }
                let lhsRank = extensionPriorityRank(for: lhs, extensions: extensions)
                let rhsRank = extensionPriorityRank(for: rhs, extensions: extensions)
                if lhsRank != rhsRank {
                    return lhsRank < rhsRank
                }
                return lhs.lastPathComponent.localizedCaseInsensitiveCompare(rhs.lastPathComponent) == .orderedAscending
            }
            .first
    }

    nonisolated private static func companionDecorationPenalty(for url: URL) -> Int {
        normalizedBaseName(for: url) == normalizedCompanionStem(for: url) ? 0 : 1
    }

    nonisolated private static func extensionPriorityRank(
        for url: URL,
        extensions: [String]
    ) -> Int {
        let pathExtension = normalizedExtension(for: url)
        return extensions.firstIndex(of: pathExtension) ?? Int.max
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

    nonisolated static func companionGroupKey(for url: URL) -> String {
        normalizedCompanionStem(for: url)
    }

    nonisolated private static func normalizedExtension(for url: URL) -> String {
        url.pathExtension.precomposedStringWithCanonicalMapping.lowercased()
    }

    nonisolated private static func normalizedBaseName(for url: URL) -> String {
        decodedPathComponent(url.deletingPathExtension().lastPathComponent)
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    nonisolated private static func normalizedCompanionStem(for url: URL) -> String {
        var stem = normalizedBaseName(for: url)
        var removedDecoratedSuffix = false

        while let separatorIndex = stem.lastIndex(of: "_") {
            let suffix = String(stem[stem.index(after: separatorIndex)...])
            if companionSuffixTokens.contains(suffix) || (removedDecoratedSuffix && suffix.allSatisfy(\.isNumber)) {
                stem = String(stem[..<separatorIndex])
                removedDecoratedSuffix = true
                continue
            }
            break
        }

        for pathExtension in embeddedExtensionTokens {
            let suffix = ".\(pathExtension)"
            if stem.hasSuffix(suffix) {
                stem.removeLast(suffix.count)
                break
            }
        }

        return stem
    }

    nonisolated private static func normalizedKey(for url: URL) -> String {
        canonicalPathString(for: url)
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    nonisolated private static func decodedPathComponent(_ value: String) -> String {
        value.removingPercentEncoding ?? value
    }

    nonisolated private static func canonicalPathString(for url: URL) -> String {
        var path = decodedPathComponent(url.standardizedFileURL.path)
        if path.hasPrefix("/private/var/") {
            path.removeFirst("/private".count)
        }
        return path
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

    nonisolated private static func existingResolvedURL(at url: URL, fileManager: FileManager) -> URL? {
        if fileManager.fileExists(atPath: url.path) {
            return url
        }

        var resolvedURL: URL?
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url,
            options: [],
            error: &coordinationError
        ) { coordinatedURL in
            if fileManager.fileExists(atPath: coordinatedURL.path) {
                resolvedURL = coordinatedURL
            }
        }
        return resolvedURL
    }
}
