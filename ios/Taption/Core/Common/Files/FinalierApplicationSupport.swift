import Foundation

/// Older installations wrote editor settings under FINALiER and project working
/// sets under Finalier. A simulator sandbox can reject a different spelling even
/// when the host volume treats both names as one directory.
nonisolated struct FinalierApplicationSupport {
    let projectRoot: URL
    let userRoot: URL

    // Decide once, before either store creates its first child. Keep the original
    // fallback order for stores that also support the caches directory.
    private static let support = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask
    ).first
    static let shared = Self(in: support ?? FileManager.default.temporaryDirectory)
    static let libraryRoot: URL = {
        if support == nil, let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            return caches.appendingPathComponent("FINALiER", isDirectory: true)
        }
        return shared.userRoot
    }()

    init(in base: URL) {
        // Directory enumeration preserves spelling. fileExists can accept both
        // spellings for one entry. Never move or combine two distinct roots.
        self.init(in: base, names: (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? [])
    }

    init(in base: URL, names: [String]) {
        let hasProjectRoot = names.contains("Finalier")
        let hasUserRoot = names.contains("FINALiER")
        projectRoot = base.appendingPathComponent(
            hasUserRoot && !hasProjectRoot ? "FINALiER" : "Finalier", isDirectory: true
        )
        userRoot = hasUserRoot ? base.appendingPathComponent("FINALiER", isDirectory: true) : projectRoot
    }
}
