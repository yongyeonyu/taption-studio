import Foundation

/// Presentation selection is transient. A selected group owns its selected
/// children, so the deletion bridge invokes each filesystem owner only once.
nonisolated enum ProjectBrowserSelectionPolicy {
    static func deletionEntries(_ entries: [RecentProjectEntry]) -> [RecentProjectEntry] {
        let groups = Set(entries.filter(\.isGroupProject).compactMap(\.collectionIdentity))
        var seen = Set<String>()
        return entries.filter { entry in
            if !entry.isGroupProject, let identity = entry.collectionIdentity,
               groups.contains(identity) { return false }
            let identity: String
            if let group = entry.collectionIdentity {
                identity = entry.isGroupProject ? group : group + ":child:" + (entry.collectionChildID?.uuidString ?? entry.id)
            } else {
                identity = URL(fileURLWithPath: entry.path).resolvingSymlinksInPath().standardizedFileURL.path
            }
            return seen.insert(identity).inserted
        }
    }
}
