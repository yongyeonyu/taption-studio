import Foundation

nonisolated enum BatchCaptionQueueSourceResolver {
    nonisolated static func videoURLs(
        in directoryURL: URL,
        fileManager: FileManager = .default
    ) throws -> [URL] {
        let rootURL = directoryURL.standardizedFileURL.resolvingSymlinksInPath().standardizedFileURL
        var candidates: [(url: URL, relativePath: String)] = []

        func enumerate(_ directory: URL) throws {
            let children = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey, .isHiddenKey],
                options: []
            )

            for child in children {
                guard !child.lastPathComponent.hasPrefix("."),
                      (try? child.resourceValues(forKeys: [.isHiddenKey]).isHidden) != true else {
                    continue
                }

                let isSymlink = isSymbolicLink(child, fileManager: fileManager)
                let resolvedURL = child.standardizedFileURL.resolvingSymlinksInPath().standardizedFileURL
                if isSymlink {
                    guard isDescendant(resolvedURL, of: rootURL),
                          fileManager.fileExists(atPath: resolvedURL.path),
                          (try? resolvedURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true else {
                        continue
                    }
                }

                let values = try child.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                if values.isDirectory == true {
                    guard !isSymlink, values.isPackage != true else { continue }
                    try enumerate(child)
                    continue
                }

                guard fileManager.fileExists(atPath: child.path),
                      PairedFileResolver.isVideoFile(child),
                      !isGeneratedSubtitleMovie(child) else {
                    continue
                }
                guard isDescendant(resolvedURL, of: rootURL) else { continue }
                let relativePath = String(child.path.dropFirst(rootURL.path.count + 1))
                candidates.append((resolvedURL, relativePath))
            }
        }

        try enumerate(rootURL)

        candidates.sort { lhs, rhs in
            let comparison = lhs.relativePath.localizedStandardCompare(rhs.relativePath)
            if comparison == .orderedSame {
                return lhs.relativePath < rhs.relativePath
            }
            return comparison == .orderedAscending
        }

        var seen: Set<String> = []
        return candidates.compactMap { candidate in
            let key = canonicalKey(for: candidate.url)
            guard seen.insert(key).inserted else { return nil }
            return candidate.url
        }
    }

    nonisolated static func uniqueVideoURLs(_ urls: [URL]) -> [URL] {
        var seen: Set<String> = []
        return urls.compactMap { url in
            guard !url.lastPathComponent.hasPrefix("."),
                  (try? url.resourceValues(forKeys: [.isHiddenKey]).isHidden) != true,
                  (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true,
                  PairedFileResolver.isVideoFile(url),
                  !isGeneratedSubtitleMovie(url) else {
                return nil
            }
            let resolvedURL = url.standardizedFileURL.resolvingSymlinksInPath().standardizedFileURL
            guard seen.insert(canonicalKey(for: resolvedURL)).inserted else { return nil }
            return url
        }
    }

    nonisolated static func folder(_ folder: URL, coversSource source: URL) -> Bool {
        let parent = source.standardizedFileURL.resolvingSymlinksInPath().deletingLastPathComponent()
        let root = canonicalKey(for: folder)
        let parentPath = canonicalKey(for: parent)
        return parentPath == root || parentPath.hasPrefix(root.hasSuffix("/") ? root : root + "/")
    }

    nonisolated static func sameFolder(_ lhs: URL, _ rhs: URL) -> Bool {
        canonicalKey(for: lhs) == canonicalKey(for: rhs)
    }

    nonisolated static func isGeneratedSubtitleMovie(_ url: URL) -> Bool {
        let filename = url.lastPathComponent.precomposedStringWithCanonicalMapping.lowercased()
        guard filename.hasSuffix(".mov") else { return false }
        let stem = String(filename.dropLast(4))
        if stem.hasSuffix("_자막") || stem.hasSuffix("_자막소스") {
            return true
        }
        guard let suffixRange = stem.range(of: #"_자막 \([0-9]+\)$"#, options: .regularExpression) else {
            return false
        }
        return suffixRange.upperBound == stem.endIndex
    }

    nonisolated private static func isSymbolicLink(_ url: URL, fileManager: FileManager) -> Bool {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path) else { return false }
        return (attributes[.type] as? FileAttributeType) == .typeSymbolicLink
    }

    nonisolated private static func isDescendant(_ url: URL, of rootURL: URL) -> Bool {
        let rootPath = rootURL.path.hasSuffix("/") ? rootURL.path : rootURL.path + "/"
        return url.path.hasPrefix(rootPath)
    }

    nonisolated private static func canonicalKey(for url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
            .precomposedStringWithCanonicalMapping
    }
}
