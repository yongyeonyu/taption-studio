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
            self?.relocatedStaleApplicationContainerDocumentsURL(for: sourceURL)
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
