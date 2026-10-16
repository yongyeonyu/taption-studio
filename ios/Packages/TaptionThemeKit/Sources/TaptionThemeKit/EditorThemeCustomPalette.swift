import Foundation

/// The persisted payload for the one user-editable editor palette.
///
/// A custom palette deliberately stores the complete stable leaf table instead
/// of a sparse diff. That makes an Apply operation self-contained, keeps old
/// colors attached to their stable IDs, and lets a newer catalog add leaves by
/// taking those new leaves from the saved base theme during resolution.
public struct EditorThemeCustomPalette: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    /// Fallback base theme used when a catalog does not provide a custom
    /// default payload.
    public static let factorySeedThemeID = "blue"
    public static let defaultResolvedThemeID = "custom"

    public let schemaVersion: Int
    public let baseThemeID: String
    public let appearanceFamily: String
    public let splitArrangement: String?
    public let colors: [String: String]

    /// Compatibility spelling for callers that describe the table as
    /// overrides. The payload remains a complete table, not a sparse diff.
    public var overrides: [String: String] { colors }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case baseThemeID
        case appearanceFamily
        case splitArrangement
        case colors
        case overrides
    }

    /// Creates a validated color table; older saved palettes may omit only
    /// newly introduced color leaves until they are opened for editing.
    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        baseThemeID: String,
        appearanceFamily: String,
        splitArrangement: String? = nil,
        colors: [String: String]
    ) throws {
        self.schemaVersion = schemaVersion
        self.baseThemeID = baseThemeID
        self.appearanceFamily = appearanceFamily
        self.splitArrangement = splitArrangement
        self.colors = try Self.canonicalColors(colors)
        try validateShape()
    }

    /// Alias initializer for callers that use the persisted table's
    /// override terminology.
    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        baseThemeID: String,
        appearanceFamily: String,
        splitArrangement: String? = nil,
        overrides: [String: String]
    ) throws {
        try self.init(
            schemaVersion: schemaVersion,
            baseThemeID: baseThemeID,
            appearanceFamily: appearanceFamily,
            splitArrangement: splitArrangement,
            colors: overrides
        )
    }

    /// Seeds a complete draft from a bundled or injected catalog theme.
    public init(
        baseThemeID: String,
        in catalog: EditorThemePaletteCatalog = .bundled
    ) throws {
        guard let baseTheme = catalog.themes.first(where: { $0.id == baseThemeID }) else {
            throw EditorThemeCustomPaletteError.baseThemeNotFound(baseThemeID)
        }
        try self.init(
            baseThemeID: baseTheme.id,
            appearanceFamily: baseTheme.appearanceFamily,
            splitArrangement: baseTheme.splitArrangement,
            colors: baseTheme.colors
        )
        try validate(in: catalog)
    }

    /// Seeds the custom draft from the catalog's custom default payload.
    public static func factorySeed(
        in catalog: EditorThemePaletteCatalog = .bundled
    ) throws -> Self {
        if let customThemeDefault = catalog.customThemeDefault {
            try customThemeDefault.validate(in: catalog)
            return customThemeDefault
        }
        return try Self(baseThemeID: factorySeedThemeID, in: catalog)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let schemaVersion = try container.decodeIfPresent(
            Int.self,
            forKey: .schemaVersion
        ) ?? 0
        let baseThemeID = try container.decodeIfPresent(
            String.self,
            forKey: .baseThemeID
        ) ?? ""
        let appearanceFamily = try container.decodeIfPresent(
            String.self,
            forKey: .appearanceFamily
        ) ?? ""
        let splitArrangement = try container.decodeIfPresent(
            String.self,
            forKey: .splitArrangement
        )
        let colors = try container.decodeIfPresent(
            [String: String].self,
            forKey: .colors
        )
        let overrides = try container.decodeIfPresent(
            [String: String].self,
            forKey: .overrides
        )

        guard let colorTable = colors ?? overrides else {
            throw EditorThemeCustomPaletteError.missingColorPayload
        }
        if let colors, let overrides, colors != overrides {
            throw EditorThemeCustomPaletteError.conflictingColorPayloads
        }

        self.schemaVersion = schemaVersion
        self.baseThemeID = baseThemeID
        self.appearanceFamily = appearanceFamily
        self.splitArrangement = splitArrangement
        self.colors = try Self.canonicalColors(colorTable)
        try validateShape()
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(baseThemeID, forKey: .baseThemeID)
        try container.encode(appearanceFamily, forKey: .appearanceFamily)
        try container.encodeIfPresent(splitArrangement, forKey: .splitArrangement)
        try container.encode(colors, forKey: .colors)
    }

    /// Validates the payload's schema, identity fields and stable color table
    /// without requiring a catalog lookup. Older saved tables may omit only
    /// the color leaves added after their original schema.
    public func validate() throws {
        try validateShape()
    }

    /// Validates the payload against the catalog that will supply its base
    /// metadata and any future leaves absent from this schema version.
    public func validate(in catalog: EditorThemePaletteCatalog) throws {
        try validateShape()
        guard let baseTheme = catalog.themes.first(where: { $0.id == baseThemeID }) else {
            throw EditorThemeCustomPaletteError.baseThemeNotFound(baseThemeID)
        }
        let missingBaseLeaves = EditorThemeColorID.requiredThemeIDs
            .subtracting(baseTheme.colors.keys)
        guard missingBaseLeaves.isEmpty else {
            throw EditorThemeCustomPaletteError.baseThemeMissingLeafIDs(
                theme: baseThemeID,
                missing: missingBaseLeaves.sorted()
            )
        }
    }

    /// A deterministic identity for render caches and SwiftUI equality. It is
    /// intentionally based on every persisted field and sorted leaf ID, not
    /// on dictionary iteration order or a process-local hash.
    public var signature: String {
        var components = [
            "schema=\(schemaVersion)",
            "base=\(baseThemeID)",
            "appearance=\(appearanceFamily)",
            "split=\(splitArrangement ?? "<nil>")"
        ]
        components.append(contentsOf: colors.keys.sorted().map { id in
            "\(id)=\(colors[id] ?? "")"
        })
        return components.joined(separator: "|")
    }

    /// Resolves this payload into a regular package palette definition. The
    /// base definition remains authoritative for catalog leaves introduced by
    /// a later catalog version; persisted stable leaves are never remapped.
    public func resolvedDefinition(
        in catalog: EditorThemePaletteCatalog = .bundled,
        id: String = Self.defaultResolvedThemeID
    ) throws -> EditorThemePaletteDefinition {
        try validate(in: catalog)
        guard !id.isEmpty else {
            throw EditorThemeCustomPaletteError.invalidResolvedThemeID(id)
        }
        guard let baseTheme = catalog.themes.first(where: { $0.id == baseThemeID }) else {
            throw EditorThemeCustomPaletteError.baseThemeNotFound(baseThemeID)
        }

        var resolvedColors = baseTheme.colors
        for (colorID, hex) in colors {
            resolvedColors[colorID] = hex
        }
        return try EditorThemePaletteDefinition(
            id: id,
            appearanceFamily: appearanceFamily,
            splitArrangement: splitArrangement,
            colors: resolvedColors
        )
    }

    /// Expands an older saved palette for the editable color table while
    /// retaining every authored color and filling only new leaves from its base.
    public func completingMissingColors(
        in catalog: EditorThemePaletteCatalog = .bundled
    ) throws -> Self {
        try validate(in: catalog)
        let missing = EditorThemeColorID.requiredThemeIDs.subtracting(colors.keys)
        guard !missing.isEmpty else { return self }
        guard let base = catalog.themes.first(where: { $0.id == baseThemeID }) else {
            throw EditorThemeCustomPaletteError.baseThemeNotFound(baseThemeID)
        }
        var completed = colors
        for colorID in missing {
            completed[colorID] = base.colors[colorID]
        }
        return try Self(
            schemaVersion: schemaVersion,
            baseThemeID: baseThemeID,
            appearanceFamily: appearanceFamily,
            splitArrangement: splitArrangement,
            colors: completed
        )
    }

    private func validateShape() throws {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw EditorThemeCustomPaletteError.unsupportedSchema(schemaVersion)
        }
        guard !baseThemeID.isEmpty else {
            throw EditorThemeCustomPaletteError.emptyBaseThemeID
        }
        guard ["dark", "light", "split"].contains(appearanceFamily) else {
            throw EditorThemeCustomPaletteError.invalidAppearanceFamily(appearanceFamily)
        }
        if appearanceFamily == "split" {
            guard ["lightUpperDarkLower", "darkUpperLightLower"].contains(splitArrangement) else {
                throw EditorThemeCustomPaletteError.invalidSplitArrangement(splitArrangement)
            }
        } else if splitArrangement != nil {
            throw EditorThemeCustomPaletteError.invalidSplitArrangement(splitArrangement)
        }

        let expected = EditorThemeColorID.requiredThemeIDs
        let actual = Set(colors.keys)
        let missing = expected.subtracting(actual).sorted()
        let extra = actual.subtracting(expected).sorted()
        guard Set(missing).isSubset(of: EditorThemeColorID.backwardCompatibleAddedIDs),
              extra.isEmpty else {
            throw EditorThemeCustomPaletteError.invalidLeafIDs(
                missing: missing,
                extra: extra
            )
        }
    }

    fileprivate static func canonicalColors(
        _ colors: [String: String]
    ) throws -> [String: String] {
        try colors.reduce(into: [:]) { result, entry in
            let (id, hex) = entry
            guard let rgb = try? EditorThemeRGB(hex: hex) else {
                throw EditorThemeCustomPaletteError.invalidHex(hex)
            }
            result[id] = EditorThemeColorMath.QuantizedColor(
                red: Int(rgb.red),
                green: Int(rgb.green),
                blue: Int(rgb.blue),
                alpha: 1_000
            ).hexString
        }
    }
}

public enum EditorThemeCustomPaletteError: Error, Equatable, Sendable {
    case unsupportedSchema(Int)
    case emptyBaseThemeID
    case invalidAppearanceFamily(String)
    case invalidSplitArrangement(String?)
    case invalidLeafIDs(missing: [String], extra: [String])
    case invalidHex(String)
    case missingColorPayload
    case conflictingColorPayloads
    case baseThemeNotFound(String)
    case baseThemeMissingLeafIDs(theme: String, missing: [String])
    case invalidResolvedThemeID(String)
    /// UXD015H-A: a user-chosen leaf renders below its WCAG bar. Raised only by
    /// `validateContrast(in:)`; decoding and `validate(in:)` never reject a
    /// saved palette for contrast, and rendering clamps a copy instead.
    case contrastBelowMinimum(requirement: String, colorID: String, ratio: Double, minimum: Double)
}

private enum EditorThemePaletteDefinitionBuilder {
    static func colorGroups(
        from colors: [String: String]
    ) -> [String: EditorThemeColorNode] {
        Dictionary(uniqueKeysWithValues: EditorThemeColorGroupID.ordered.map { groupID in
            (
                groupID,
                node(prefix: groupID, colors: colors)
            )
        })
    }

    private static func node(
        prefix: String,
        colors: [String: String]
    ) -> EditorThemeColorNode {
        if let value = colors[prefix] {
            return .hex(value)
        }

        let childKeys = Set(colors.keys.compactMap { key -> String? in
            guard key.hasPrefix(prefix + ".") else { return nil }
            let remainder = key.dropFirst(prefix.count + 1)
            return remainder.split(separator: ".", maxSplits: 1).first.map(String.init)
        })
        let children = Dictionary(uniqueKeysWithValues: childKeys.map { childKey in
            let childPrefix = "\(prefix).\(childKey)"
            return (
                childKey,
                node(prefix: childPrefix, colors: colors)
            )
        })
        return .group(children)
    }
}

public extension EditorThemePaletteDefinition {
    /// Builds the regular catalog definition shape from a validated flattened
    /// table. This keeps custom resolution on the same role/item/state APIs as
    /// bundled themes without introducing a UI-facing palette type.
    init(
        id: String,
        appearanceFamily: String,
        splitArrangement: String?,
        colors: [String: String]
    ) throws {
        let canonicalColors = try EditorThemeCustomPalette.canonicalColors(colors)
        self.init(
            id: id,
            appearanceFamily: appearanceFamily,
            splitArrangement: splitArrangement,
            colorGroups: EditorThemePaletteDefinitionBuilder.colorGroups(
                from: canonicalColors
            ),
            colors: canonicalColors
        )
    }
}

public extension EditorThemePaletteCatalog {
    /// Seeds a custom draft from an existing catalog theme. The factory
    /// default payload is exposed by EditorThemeCustomPalette.factorySeed().
    func seededCustomPalette(
        baseThemeID: String = EditorThemeCustomPalette.factorySeedThemeID
    ) throws -> EditorThemeCustomPalette {
        try EditorThemeCustomPalette(baseThemeID: baseThemeID, in: self)
    }

    /// Resolves a custom payload into the same definition type consumed by all
    /// existing catalog role/item/state helpers.
    func resolvedPaletteDefinition(
        for customPalette: EditorThemeCustomPalette,
        id: String = EditorThemeCustomPalette.defaultResolvedThemeID
    ) throws -> EditorThemePaletteDefinition {
        try customPalette.resolvedDefinition(in: self, id: id)
    }

    /// Returns an immutable catalog copy containing the resolved custom theme;
    /// the bundled catalog and its built-in definitions are never mutated.
    func addingCustomPalette(
        _ customPalette: EditorThemeCustomPalette,
        id: String = EditorThemeCustomPalette.defaultResolvedThemeID
    ) throws -> Self {
        guard !id.isEmpty else {
            throw EditorThemeCustomPaletteError.invalidResolvedThemeID(id)
        }
        guard !themes.contains(where: { $0.id == id }) else {
            throw EditorThemePaletteCatalogError.duplicateThemeID(id)
        }
        let definition = try resolvedPaletteDefinition(
            for: customPalette,
            id: id
        )
        let catalog = Self(
            schemaVersion: schemaVersion,
            colorGroupOrder: colorGroupOrder,
            roleBindings: roleBindings,
            stateRules: stateRules,
            themes: themes + [definition],
            customThemeDefault: customThemeDefault
        )
        try catalog.validate()
        return catalog
    }
}
