import Foundation
import TaptionThemeKit

struct EditorInterfaceUserTheme: Codable, Equatable, Identifiable, Sendable {
    static let maximumNameLength = 64

    let id: UUID
    var name: String
    let palette: EditorThemeCustomPalette
    let createdAt: Date
    var modifiedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        palette: EditorThemeCustomPalette,
        createdAt: Date = Date(),
        modifiedAt: Date? = nil
    ) throws {
        let normalizedName = try Self.validatedName(name)
        try palette.validate(in: .bundled)
        self.id = id
        self.name = normalizedName
        self.palette = palette
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt ?? createdAt
    }

    func renamed(_ name: String, modifiedAt: Date = Date()) throws -> Self {
        try Self(
            id: id,
            name: name,
            palette: palette,
            createdAt: createdAt,
            modifiedAt: modifiedAt
        )
    }

    func updatingPalette(
        _ palette: EditorThemeCustomPalette,
        modifiedAt: Date = Date()
    ) throws -> Self {
        try Self(
            id: id,
            name: name,
            palette: palette,
            createdAt: createdAt,
            modifiedAt: modifiedAt
        )
    }

    static func normalizedName(_ name: String) -> String {
        name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    static func nameKey(_ name: String) -> String {
        normalizedName(name).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    private static func validatedName(_ name: String) throws -> String {
        let normalized = normalizedName(name)
        guard !normalized.isEmpty else {
            throw EditorInterfaceUserThemeCatalogError.blankName
        }
        guard normalized.count <= maximumNameLength else {
            throw EditorInterfaceUserThemeCatalogError.nameTooLong(maximumNameLength)
        }
        guard !normalized.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw EditorInterfaceUserThemeCatalogError.nameContainsControlCharacter
        }
        return normalized
    }
}

struct EditorInterfaceUserThemeCatalogDocument: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1
    static let maximumThemeCount = 24
    static let empty = try! Self(themes: [])

    let schemaVersion: Int
    var themes: [EditorInterfaceUserTheme]

    init(themes: [EditorInterfaceUserTheme] = []) throws {
        self.schemaVersion = Self.currentSchemaVersion
        self.themes = try Self.validatedThemes(themes)
    }

    func validated() throws -> Self {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw EditorInterfaceUserThemeCatalogError.unsupportedSchema(schemaVersion)
        }
        _ = try Self.validatedThemes(themes)
        return self
    }

    func theme(id: UUID) -> EditorInterfaceUserTheme? {
        themes.first(where: { $0.id == id })
    }

    func inserting(
        name: String,
        palette: EditorThemeCustomPalette,
        id: UUID = UUID(),
        now: Date = Date(),
        duplicateNamePolicy: EditorInterfaceUserThemeDuplicateNamePolicy = .reject
    ) throws -> (catalog: Self, theme: EditorInterfaceUserTheme) {
        let normalizedName = EditorInterfaceUserTheme.normalizedName(name)
        let existing = themes.first(where: {
            EditorInterfaceUserTheme.nameKey($0.name) == EditorInterfaceUserTheme.nameKey(normalizedName)
        })
        if let existing {
            switch duplicateNamePolicy {
            case .reject:
                throw EditorInterfaceUserThemeCatalogError.duplicateName(normalizedName)
            case .replace:
                let replacement = try existing.updatingPalette(palette, modifiedAt: now).renamed(normalizedName, modifiedAt: now)
                var updated = themes
                if let index = updated.firstIndex(where: { $0.id == existing.id }) {
                    updated[index] = replacement
                }
                return (try Self(themes: updated), replacement)
            case .saveAsCopy:
                let copyName = Self.copyName(for: normalizedName, existingNames: themes.map(\.name))
                let copy = try EditorInterfaceUserTheme(id: id, name: copyName, palette: palette, createdAt: now)
                return try appending(copy)
            }
        }
        guard themes.count < Self.maximumThemeCount else {
            throw EditorInterfaceUserThemeCatalogError.maximumThemeCountReached(Self.maximumThemeCount)
        }
        let theme = try EditorInterfaceUserTheme(id: id, name: normalizedName, palette: palette, createdAt: now)
        return try appending(theme)
    }

    func updating(
        id: UUID,
        name: String? = nil,
        palette: EditorThemeCustomPalette? = nil,
        now: Date = Date()
    ) throws -> (catalog: Self, theme: EditorInterfaceUserTheme) {
        guard let existing = theme(id: id) else {
            throw EditorInterfaceUserThemeCatalogError.themeNotFound(id)
        }
        let resolvedName = name ?? existing.name
        let key = EditorInterfaceUserTheme.nameKey(resolvedName)
        if themes.contains(where: { $0.id != id && EditorInterfaceUserTheme.nameKey($0.name) == key }) {
            throw EditorInterfaceUserThemeCatalogError.duplicateName(resolvedName)
        }
        let updated = try EditorInterfaceUserTheme(
            id: id,
            name: resolvedName,
            palette: palette ?? existing.palette,
            createdAt: existing.createdAt,
            modifiedAt: now
        )
        var values = themes
        values[values.firstIndex(where: { $0.id == id })!] = updated
        return (try Self(themes: values), updated)
    }

    func deleting(id: UUID) throws -> Self {
        guard theme(id: id) != nil else {
            throw EditorInterfaceUserThemeCatalogError.themeNotFound(id)
        }
        return try Self(themes: themes.filter { $0.id != id })
    }

    private func appending(
        _ theme: EditorInterfaceUserTheme
    ) throws -> (catalog: Self, theme: EditorInterfaceUserTheme) {
        (try Self(themes: themes + [theme]), theme)
    }

    private static func validatedThemes(
        _ themes: [EditorInterfaceUserTheme]
    ) throws -> [EditorInterfaceUserTheme] {
        guard themes.count <= maximumThemeCount else {
            throw EditorInterfaceUserThemeCatalogError.maximumThemeCountReached(maximumThemeCount)
        }
        var seenIDs = Set<UUID>()
        var seenNames = Set<String>()
        for theme in themes {
            guard seenIDs.insert(theme.id).inserted else {
                throw EditorInterfaceUserThemeCatalogError.duplicateID(theme.id)
            }
            guard seenNames.insert(EditorInterfaceUserTheme.nameKey(theme.name)).inserted else {
                throw EditorInterfaceUserThemeCatalogError.duplicateName(theme.name)
            }
            guard (try? EditorInterfaceUserTheme(
                id: theme.id,
                name: theme.name,
                palette: theme.palette,
                createdAt: theme.createdAt,
                modifiedAt: theme.modifiedAt
            )) != nil else {
                throw EditorInterfaceUserThemeCatalogError.invalidEntry(theme.id)
            }
        }
        return themes
    }

    private static func copyName(for name: String, existingNames: [String]) -> String {
        let existingKeys = Set(existingNames.map(EditorInterfaceUserTheme.nameKey))
        var suffix = 2
        func makeCandidate(for suffix: String) -> String {
            let maximumBaseLength = max(1, EditorInterfaceUserTheme.maximumNameLength - suffix.count)
            return String(name.prefix(maximumBaseLength)) + suffix
        }
        var candidate = makeCandidate(for: " (Copy)")
        while existingKeys.contains(EditorInterfaceUserTheme.nameKey(candidate)) {
            suffix += 1
            candidate = makeCandidate(for: " (Copy \(suffix))")
        }
        return candidate
    }
}

enum EditorInterfaceUserThemeDuplicateNamePolicy: Sendable {
    case reject
    case replace
    case saveAsCopy
}

enum EditorInterfaceUserThemeCatalogError: Error, Equatable, Sendable {
    case unsupportedSchema(Int)
    case corruptPersistedCatalog
    case blankName
    case nameTooLong(Int)
    case nameContainsControlCharacter
    case duplicateName(String)
    case duplicateID(UUID)
    case themeNotFound(UUID)
    case invalidEntry(UUID)
    case maximumThemeCountReached(Int)
}
