import Foundation

extension ContentViewModel {
    /// rev431 atomic G — relocates ONE stale app-container `/Documents/` clip
    /// source URL onto the current container's Documents file, reusing the shared
    /// project-browser resolver. Returns the healed URL only when the source is a
    /// file URL that is absent as-stored but whose exact Documents-relative file
    /// exists now; returns `nil` (no heal) for a still-valid source, or a
    /// Photos/external/Library/Caches/ambiguous/absent source (fail closed).
    func relocatedStaleApplicationContainerDocumentsURL(for sourceURL: URL) -> URL? {
        guard sourceURL.isFileURL else { return nil }
        let standardized = sourceURL.standardizedFileURL
        // A source that still resolves as stored needs no relocation.
        if FileManager.default.fileExists(atPath: standardized.path) { return nil }
        guard let relocatedPath = ProjectBrowserVideoPathResolver
            .relocatedApplicationContainerDocumentsPath(
                forStaleAbsolutePath: standardized.path
            ) else {
            return nil
        }
        return URL(fileURLWithPath: relocatedPath)
    }

    /// Recovers a missing project source from access the user already granted.
    /// The app-Documents relocation remains the first choice. Files-provider
    /// sources then get one fail-closed fallback: an exact normalized filename
    /// match in the currently held companion folders. Zero or multiple matches
    /// stay unresolved so project open never guesses which media owns the clip.
    func recoveredMissingNLEProjectSourceURL(for sourceURL: URL) -> URL? {
        if let relocated = relocatedStaleApplicationContainerDocumentsURL(for: sourceURL) {
            return relocated
        }
        let folderURLs = activeCompanionFolderAccesses.map(\.url)
            + activeImportSecurityScopedURLs.compactMap(Self.directoryURL(from:))
        guard let recovered = Self.uniqueAuthorizedProjectMediaURL(
            for: sourceURL,
            folderURLs: folderURLs
        ) else {
            return nil
        }
        logAutomation(
            "nle_project_open_media_folder_relinked",
            fields: fieldsWithProjectOpenTrace([
                "source_filename": .string(AutomationLogger.pathTail(sourceURL)),
                "resolved_filename": .string(AutomationLogger.pathTail(recovered)),
                "status": .string("ok")
            ], context: currentProjectOpenTraceContext())
        )
        return recovered
    }

    nonisolated static func uniqueAuthorizedProjectMediaURL(
        for sourceURL: URL,
        folderURLs: [URL],
        fileManager: FileManager = .default
    ) -> URL? {
        guard sourceURL.isFileURL else { return nil }
        guard !fileManager.fileExists(atPath: sourceURL.standardizedFileURL.path) else { return nil }
        let filenameKey = sourceURL.lastPathComponent
            .precomposedStringWithCanonicalMapping
            .lowercased()
        guard !filenameKey.isEmpty else { return nil }

        var visitedFolders = Set<String>()
        var matchesByPath: [String: URL] = [:]
        for folderURL in folderURLs {
            let folder = folderURL.standardizedFileURL
            let folderKey = NLESourceAccessStore.sourceKey(for: folder)
            guard visitedFolders.insert(folderKey).inserted else { continue }

            let directCandidate = folder.appendingPathComponent(
                sourceURL.lastPathComponent,
                isDirectory: false
            )
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: directCandidate.path, isDirectory: &isDirectory),
               !isDirectory.boolValue,
               fileManager.isReadableFile(atPath: directCandidate.path) {
                let candidate = directCandidate.standardizedFileURL
                matchesByPath[NLESourceAccessStore.sourceKey(for: candidate)] = candidate
            }

            let candidates = (try? fileManager.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )) ?? []
            for candidate in candidates where candidate.lastPathComponent
                .precomposedStringWithCanonicalMapping
                .lowercased() == filenameKey {
                let values = try? candidate.resourceValues(forKeys: [.isRegularFileKey])
                guard values?.isRegularFile == true,
                      fileManager.isReadableFile(atPath: candidate.path) else { continue }
                let standardized = candidate.standardizedFileURL
                matchesByPath[NLESourceAccessStore.sourceKey(for: standardized)] = standardized
            }
        }
        guard matchesByPath.count == 1 else { return nil }
        return matchesByPath.values.first
    }

    /// rev431 atomic G — coherently heals every timeline clip whose stored source
    /// is a stale app-container `/Documents/` absolute path onto the current
    /// container's Documents file. Each unique source is resolved exactly once and
    /// EVERY clip sharing it (plus the primary media the caller derives from
    /// `clips.first`) is rewritten to the SAME relocated URL, so a same-source
    /// split stays one coherent single-source identity for the direct-source
    /// playback route. Non-relocatable sources are left untouched (fail closed).
    func healingStaleApplicationContainerDocumentsClips(
        _ clips: [AISSProjectMappedClip]
    ) -> [AISSProjectMappedClip] {
        let result = Self.healingStaleApplicationContainerDocumentsClips(clips) { [weak self] sourceURL in
            self?.recoveredMissingNLEProjectSourceURL(for: sourceURL)
        }
        guard result.healedClipCount > 0 else { return clips }
        logAutomation(
            "nle_project_open_media_relocated",
            fields: fieldsWithProjectOpenTrace([
                "clip_count": .int(clips.count),
                "healed_clip_count": .int(result.healedClipCount),
                "resolved_unique_source_count": .int(result.resolvedSourceCount),
                "relocated_unique_source_count": .int(result.relocatedSourceCount),
                "status": .string("ok")
            ], context: currentProjectOpenTraceContext())
        )
        return result.clips
    }

    /// Pure, `nonisolated` heal core (device-free testable). Dedups by runtime
    /// source key so `relocate` runs EXACTLY once per unique source, memoizing both
    /// hits and misses, then rewrites every clip sharing a relocated source via the
    /// shared `replacingClipSourceURL`. Returns the healed clips plus the
    /// unique-source resolution/relocation counts.
    nonisolated static func healingStaleApplicationContainerDocumentsClips(
        _ clips: [AISSProjectMappedClip],
        relocate: (URL) -> URL?
    ) -> (
        clips: [AISSProjectMappedClip],
        healedClipCount: Int,
        resolvedSourceCount: Int,
        relocatedSourceCount: Int
    ) {
        var relocatedByKey: [String: URL] = [:]
        var resolvedKeys: Set<String> = []
        func relocation(for sourceURL: URL) -> URL? {
            let key = nleRuntimeSourceKey(for: sourceURL)
            if resolvedKeys.contains(key) { return relocatedByKey[key] }
            resolvedKeys.insert(key)
            if let relocated = relocate(sourceURL) {
                relocatedByKey[key] = relocated
                return relocated
            }
            return nil
        }
        var healedClipCount = 0
        let healed = clips.map { clip -> AISSProjectMappedClip in
            guard let sourceURL = clip.sourceURL,
                  sourceURL.isFileURL,
                  let relocated = relocation(for: sourceURL),
                  nleRuntimeSourceKey(for: relocated) != nleRuntimeSourceKey(for: sourceURL) else {
                return clip
            }
            healedClipCount += 1
            return replacingClipSourceURL(clip, with: relocated)
        }
        return (healed, healedClipCount, resolvedKeys.count, relocatedByKey.count)
    }
}
