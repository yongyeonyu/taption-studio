import Foundation
import TaptionFileSupportKit

nonisolated enum SubtitleStylePresetStoreError: Error, Equatable {
    /// The file on disk was written by a newer FINALiER; it is left untouched.
    case newerLibraryOnDisk(schemaVersion: Int)
}

/// Persists the user's named subtitle-style presets as one versioned kit
/// document (`style_presets.json`) in app storage, alongside the single
/// `user_style.json` written by `SubtitleStyleUserSettingsStore`. Project
/// packages never carry it. Value-typed and synchronous like the other style
/// stores. A file this build cannot read is never overwritten: a newer schema
/// blocks saving, and an unreadable file is kept as a sidecar before the first
/// write replaces it.
struct SubtitleStylePresetStore: Sendable {
    nonisolated enum LoadState: Equatable, Sendable {
        case missing
        case readable(SubtitleStylePresetKit)
        case newerSchemaVersion(Int)
        case unreadable
    }

    let baseDirectoryURL: URL
    let presetsURL: URL

    init(baseDirectoryURL: URL? = nil) {
        let resolvedBaseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        self.baseDirectoryURL = resolvedBaseDirectoryURL
        self.presetsURL = resolvedBaseDirectoryURL.appendingPathComponent("style_presets.json")
    }

    /// Shared instance used by the style panel, mirroring
    /// `SpeakerAvatarCatalog.sharedStore` for avatars and custom fonts.
    static let shared = SubtitleStylePresetStore()

    var hasSavedPresets: Bool {
        FileManager.default.fileExists(atPath: Self.resolvedURL(presetsURL).path)
    }

    func loadState() -> LoadState {
        guard hasSavedPresets else { return .missing }
        do {
            let data = try TaptionBoundedFileReader.read(
                at: Self.resolvedURL(presetsURL),
                maximumBytes: SubtitleStylePresetKit.maximumBytes
            )
            return .readable(try SubtitleStylePresetKitCodec.decode(data))
        } catch SubtitleStylePresetKitDecodeError.newerSchemaVersion(let version) {
            return .newerSchemaVersion(version)
        } catch {
            return .unreadable
        }
    }

    /// The presets to show. Anything this build cannot read presents as empty
    /// while `loadState()` names the reason and `save` protects the file.
    func load() -> SubtitleStylePresetLibrary {
        loadKit()?.library ?? .empty
    }

    func loadKit() -> SubtitleStylePresetKit? {
        if case .readable(let kit) = loadState() { return kit }
        return nil
    }

    /// Writes the next generation of the library atomically. Keeps the kit
    /// name already on disk unless a new one is given.
    @discardableResult
    func save(
        _ library: SubtitleStylePresetLibrary,
        name: String? = nil
    ) throws -> SubtitleStylePresetKit {
        let state = loadState()
        var previousGeneration = 0
        var previousName = SubtitleStylePresetKit.defaultName
        switch state {
        case .missing:
            break
        case .readable(let kit):
            previousGeneration = kit.generation
            previousName = kit.name
        case .newerSchemaVersion(let version):
            throw SubtitleStylePresetStoreError.newerLibraryOnDisk(schemaVersion: version)
        case .unreadable:
            try preserveUnreadableFile()
        }
        let kit = SubtitleStylePresetKit(
            generation: previousGeneration + 1,
            name: name ?? previousName,
            presets: library.presets
        )
        let directoryURL = try Self.ensureDirectory(at: baseDirectoryURL)
        let data = try SubtitleStylePresetKitCodec.encode(kit)
        try data.write(
            to: directoryURL.appendingPathComponent(presetsURL.lastPathComponent),
            options: .atomic
        )
        return kit
    }

    /// Moves a file this build cannot parse aside instead of overwriting it.
    private func preserveUnreadableFile() throws {
        let stamp = Int(Date().timeIntervalSince1970)
        let existingURL = Self.resolvedURL(presetsURL)
        let baseDirectoryURL = existingURL.deletingLastPathComponent()
        var sidecar = baseDirectoryURL.appendingPathComponent(
            "style_presets.unreadable-\(stamp).json"
        )
        var attempt = 1
        while FileManager.default.fileExists(atPath: sidecar.path) {
            sidecar = baseDirectoryURL.appendingPathComponent(
                "style_presets.unreadable-\(stamp)-\(attempt).json"
            )
            attempt += 1
        }
        try FileManager.default.moveItem(at: existingURL, to: sidecar)
    }

    /// The on-disk location, with every existing path component matched by
    /// name regardless of letter case. `FinalierProjectPaths` creates
    /// `Application Support/Finalier` while the style stores name `FINALiER`;
    /// on the simulator (case-insensitive host volume behind a case-sensitive
    /// sandbox lookup) a second spelling cannot be created (EEXIST) and is not
    /// found (ENOENT), so the first spelling present is reused. On a
    /// case-sensitive device both spellings are distinct directories and this
    /// resolves to the exact name.
    static func resolvedURL(_ url: URL) -> URL {
        let fileManager = FileManager.default
        var resolved = URL(fileURLWithPath: "/")
        for component in url.pathComponents.dropFirst() {
            let exact = resolved.appendingPathComponent(component)
            if fileManager.fileExists(atPath: exact.path) {
                resolved = exact
                continue
            }
            let siblings = (try? fileManager.contentsOfDirectory(atPath: resolved.path)) ?? []
            if let match = siblings.first(where: { $0.caseInsensitiveCompare(component) == .orderedSame }) {
                resolved = resolved.appendingPathComponent(match)
            } else {
                resolved = exact
            }
        }
        return resolved
    }

    /// Creates missing path components one at a time against the resolved
    /// spelling, so an existing parent is reused instead of recreated.
    private static func ensureDirectory(at url: URL) throws -> URL {
        let fileManager = FileManager.default
        let resolved = resolvedURL(url)
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: resolved.path, isDirectory: &isDirectory), isDirectory.boolValue {
            return resolved
        }
        try fileManager.createDirectory(at: resolved, withIntermediateDirectories: true)
        return resolved
    }

    private static func defaultBaseDirectoryURL() -> URL {
        let applicationSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory
        return applicationSupport
            .appendingPathComponent("FINALiER", isDirectory: true)
            .appendingPathComponent("SubtitleStyle", isDirectory: true)
    }
}
