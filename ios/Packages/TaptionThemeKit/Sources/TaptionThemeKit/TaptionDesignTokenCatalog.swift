import Foundation

/// Canonical font weights used by Taption's typed design-token bridge.
///
/// Platform adapters map these values to `SwiftUI.Font.Weight` or the matching
/// UIKit/AppKit weight. The UI-free package never imports an Apple UI framework.
public enum TaptionDesignFontWeight: String, Sendable {
    case regular
    case medium
    case semibold
    case bold
}

public enum TaptionButtonComponentRole: String, CaseIterable, Hashable, Sendable {
    case popupPrimary = "popup-primary"
    case popupSecondary = "popup-secondary"
    case touchWidgetAction = "touch-widget-action"
    case listRowAction = "list-row-action"
    case menuBarItem = "menu-bar-item"
    case compactStep = "compact-step"
}

public struct TaptionTypographyDesignTokens: Equatable, Sendable {
    public let screenTitleFontSize: Double
    public let panelTitleFontSize: Double
    public let bodyFontSize: Double
    public let bodyLineSpacing: Double
    public let sectionTitleFontSize: Double
    public let buttonFontSize: Double
    public let metadataFontSize: Double
    public let timecodeFontSize: Double
    public let compactPreviewFontSize: Double
    public let menuBarFontSize: Double
    public let regularWeight: TaptionDesignFontWeight
    public let emphasisWeight: TaptionDesignFontWeight
}

public struct TaptionSpacingDesignTokens: Equatable, Sendable {
    /// Sub-micro optical nudge. Below `micro`; for borders and 1 px-adjacent
    /// alignment, never for laying out content.
    public let hairline: Double
    public let micro: Double
    /// The 2 pt ramp continues: tight(6) → compact(8) → snug(10) →
    /// standard(12) → relaxed(14) → contentPadding(16) → roomy(18).
    public let tight: Double
    public let compact: Double
    public let snug: Double
    public let standard: Double
    public let relaxed: Double
    public let contentPadding: Double
    public let roomy: Double
    /// Section-level separation, the largest step in the ramp.
    public let large: Double
    public let actionSecondaryHorizontal: Double
    public let actionPrimaryHorizontal: Double
}

public struct TaptionRadiusDesignTokens: Equatable, Sendable {
    public let micro: Double
    public let control: Double
    public let card: Double
    public let sheet: Double
}

public struct TaptionElevationDesignTokens: Equatable, Sendable {
    public let cardShadowRadius: Double
    public let cardShadowOffsetY: Double
}

public struct TaptionOpacityDesignTokens: Equatable, Sendable {
    public let modalScrim: Double
    public let markerPopupScrim: Double
    public let disabled: Double
    public let emphasizedContent: Double
}

public struct TaptionSizeDesignTokens: Equatable, Sendable {
    public let minimumTouchTarget: Double
    public let textButtonVisibleHeight: Double
    public let standardIcon: Double
    public let menuBarVisibleHeight: Double
    public let toggleTrackHeight: Double
    public let toggleThumbDiameter: Double
    public let toggleThumbTravel: Double
}

public struct TaptionMotionDesignTokens: Equatable, Sendable {
    public let toggleDuration: Double
}

public struct TaptionBorderDesignTokens: Equatable, Sendable {
    public let standardWidth: Double
}

public struct TaptionResponsiveModeDesignTokens: Equatable, Sendable {
    public let layoutGap: Double
    public let cardPadding: Double
}

public struct TaptionResponsiveDesignTokens: Equatable, Sendable {
    public let compact: TaptionResponsiveModeDesignTokens
    public let regular: TaptionResponsiveModeDesignTokens
}

public struct TaptionSemanticDesignTokens: Equatable, Sendable {
    public let typography: TaptionTypographyDesignTokens
    public let spacing: TaptionSpacingDesignTokens
    public let radius: TaptionRadiusDesignTokens
    public let elevation: TaptionElevationDesignTokens
    public let opacity: TaptionOpacityDesignTokens
    public let size: TaptionSizeDesignTokens
    public let motion: TaptionMotionDesignTokens
    public let border: TaptionBorderDesignTokens
    public let responsive: TaptionResponsiveDesignTokens
}

public struct TaptionButtonComponentTokens: Equatable, Sendable {
    public let visibleHeight: Double
    public let fontSize: Double
    public let fontWeight: TaptionDesignFontWeight
    public let horizontalPadding: Double
    public let cornerRadius: Double
    public let minimumHitHeight: Double
}

public struct TaptionToggleComponentTokens: Equatable, Sendable {
    public let trackWidth: Double
    public let trackHeight: Double
    public let thumbDiameter: Double
    public let thumbTravel: Double
    public let disabledOpacity: Double
    public let animationDuration: Double
    public let selectedThumbOpacity: Double
}

public struct TaptionPopupComponentTokens: Equatable, Sendable {
    public let cardCornerRadius: Double
    public let sectionCornerRadius: Double
    public let borderWidth: Double
    public let shadowRadius: Double
    public let shadowOffsetY: Double
}

public struct TaptionComponentDesignTokens: Equatable, Sendable {
    public let buttons: [TaptionButtonComponentRole: TaptionButtonComponentTokens]
    public let toggle: TaptionToggleComponentTokens
    public let popup: TaptionPopupComponentTokens

    public func button(_ role: TaptionButtonComponentRole) -> TaptionButtonComponentTokens {
        guard let tokens = buttons[role] else {
            preconditionFailure("Missing validated button tokens for \(role.rawValue)")
        }
        return tokens
    }
}

public enum TaptionDesignTokenCatalogError: Error, Equatable {
    case resourceMissing
    case unsupportedSchema(Int)
    case invalidTokenName(String)
    case missingSemanticToken(String)
    case missingComponentToken(String)
    case missingReference(token: String, reference: String)
    case invalidScalarType(token: String, expected: String)
    case unsupportedFontWeight(String)
}

/// UI-free, JSON-backed design tokens inspired by the KRDS three-level model.
///
/// - Primitive tokens are raw values and are never exposed as UI-facing API.
/// - Semantic tokens give those values a stable product meaning.
/// - Component tokens reference semantic tokens for concrete shared controls.
///
/// Existing editor color primitives and semantic roles remain in
/// `editor-theme-palettes.json`; this catalog owns the non-color design system.
public struct TaptionDesignTokenCatalog: Sendable {
    private enum Scalar: Decodable, Equatable, Sendable {
        case number(Double)
        case text(String)

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let number = try? container.decode(Double.self) {
                self = .number(number)
            } else {
                self = .text(try container.decode(String.self))
            }
        }
    }

    private struct RawCatalog: Decodable {
        let schemaVersion: Int
        let primitive: [String: Scalar]
        let semantic: [String: String]
        let component: [String: String]
    }

    public let schemaVersion: Int
    private let primitiveTokens: [String: Scalar]
    private let semanticReferences: [String: String]
    private let componentReferences: [String: String]

    public var primitiveTokenIDs: Set<String> { Set(primitiveTokens.keys) }
    public var semanticTokenIDs: Set<String> { Set(semanticReferences.keys) }
    public var componentTokenIDs: Set<String> { Set(componentReferences.keys) }

    public static let bundled: Self = {
        do {
            guard let url = Bundle.module.url(
                forResource: "taption-design-tokens",
                withExtension: "json"
            ) else {
                throw TaptionDesignTokenCatalogError.resourceMissing
            }
            return try decode(Data(contentsOf: url))
        } catch {
            fatalError("Invalid bundled Taption design-token catalog: \(error)")
        }
    }()

    public static func decode(_ data: Data) throws -> Self {
        let raw = try JSONDecoder().decode(RawCatalog.self, from: data)
        let catalog = Self(
            schemaVersion: raw.schemaVersion,
            primitiveTokens: raw.primitive,
            semanticReferences: raw.semantic,
            componentReferences: raw.component
        )
        try catalog.validate()
        return catalog
    }

    public func primitiveReference(forSemanticTokenID id: String) -> String? {
        semanticReferences[id]
    }

    public func semanticReference(forComponentTokenID id: String) -> String? {
        componentReferences[id]
    }

    public var semantic: TaptionSemanticDesignTokens {
        TaptionSemanticDesignTokens(
            typography: .init(
                screenTitleFontSize: semanticNumber(Semantic.typographyScreenTitle),
                panelTitleFontSize: semanticNumber(Semantic.typographyPanelTitle),
                bodyFontSize: semanticNumber(Semantic.typographyBody),
                bodyLineSpacing: semanticNumber(Semantic.typographyBodyLineSpacing),
                sectionTitleFontSize: semanticNumber(Semantic.typographySectionTitle),
                buttonFontSize: semanticNumber(Semantic.typographyButton),
                metadataFontSize: semanticNumber(Semantic.typographyMetadata),
                timecodeFontSize: semanticNumber(Semantic.typographyTimecode),
                compactPreviewFontSize: semanticNumber(Semantic.typographyCompactPreview),
                menuBarFontSize: semanticNumber(Semantic.typographyMenuBar),
                regularWeight: semanticFontWeight(Semantic.typographyRegularWeight),
                emphasisWeight: semanticFontWeight(Semantic.typographyEmphasisWeight)
            ),
            spacing: .init(
                hairline: semanticNumber(Semantic.spacingHairline),
                micro: semanticNumber(Semantic.spacingMicro),
                tight: semanticNumber(Semantic.spacingTight),
                compact: semanticNumber(Semantic.spacingCompact),
                snug: semanticNumber(Semantic.spacingSnug),
                standard: semanticNumber(Semantic.spacingStandard),
                relaxed: semanticNumber(Semantic.spacingRelaxed),
                contentPadding: semanticNumber(Semantic.spacingContentPadding),
                roomy: semanticNumber(Semantic.spacingRoomy),
                large: semanticNumber(Semantic.spacingLarge),
                actionSecondaryHorizontal: semanticNumber(
                    Semantic.spacingActionSecondaryHorizontal
                ),
                actionPrimaryHorizontal: semanticNumber(
                    Semantic.spacingActionPrimaryHorizontal
                )
            ),
            radius: .init(
                micro: semanticNumber(Semantic.radiusMicro),
                control: semanticNumber(Semantic.radiusControl),
                card: semanticNumber(Semantic.radiusCard),
                sheet: semanticNumber(Semantic.radiusSheet)
            ),
            elevation: .init(
                cardShadowRadius: semanticNumber(Semantic.elevationCardShadowRadius),
                cardShadowOffsetY: semanticNumber(Semantic.elevationCardShadowOffsetY)
            ),
            opacity: .init(
                modalScrim: semanticNumber(Semantic.opacityModalScrim),
                markerPopupScrim: semanticNumber(Semantic.opacityMarkerPopupScrim),
                disabled: semanticNumber(Semantic.opacityDisabled),
                emphasizedContent: semanticNumber(Semantic.opacityEmphasizedContent)
            ),
            size: .init(
                minimumTouchTarget: semanticNumber(Semantic.sizeMinimumTouchTarget),
                textButtonVisibleHeight: semanticNumber(Semantic.sizeTextButtonVisibleHeight),
                standardIcon: semanticNumber(Semantic.sizeStandardIcon),
                menuBarVisibleHeight: semanticNumber(Semantic.sizeMenuBarVisibleHeight),
                toggleTrackHeight: semanticNumber(Semantic.sizeToggleTrackHeight),
                toggleThumbDiameter: semanticNumber(Semantic.sizeToggleThumbDiameter),
                toggleThumbTravel: semanticNumber(Semantic.sizeToggleThumbTravel)
            ),
            motion: .init(
                toggleDuration: semanticNumber(Semantic.motionToggleDuration)
            ),
            border: .init(
                standardWidth: semanticNumber(Semantic.borderStandardWidth)
            ),
            responsive: .init(
                compact: .init(
                    layoutGap: semanticNumber(Semantic.responsiveCompactLayoutGap),
                    cardPadding: semanticNumber(Semantic.responsiveCompactCardPadding)
                ),
                regular: .init(
                    layoutGap: semanticNumber(Semantic.responsiveRegularLayoutGap),
                    cardPadding: semanticNumber(Semantic.responsiveRegularCardPadding)
                )
            )
        )
    }

    public var components: TaptionComponentDesignTokens {
        let buttons = Dictionary(uniqueKeysWithValues: TaptionButtonComponentRole.allCases.map {
            role in
            let prefix = "taption-button--\(role.rawValue)"
            return (
                role,
                TaptionButtonComponentTokens(
                    visibleHeight: componentNumber("\(prefix)-visible-height"),
                    fontSize: componentNumber("\(prefix)-font-size"),
                    fontWeight: componentFontWeight("\(prefix)-font-weight"),
                    horizontalPadding: componentNumber("\(prefix)-padding-x"),
                    cornerRadius: componentNumber("\(prefix)-corner-radius"),
                    minimumHitHeight: componentNumber("\(prefix)-minimum-hit-height")
                )
            )
        })
        return TaptionComponentDesignTokens(
            buttons: buttons,
            toggle: .init(
                trackWidth: componentNumber(Component.toggleTrackWidth),
                trackHeight: componentNumber(Component.toggleTrackHeight),
                thumbDiameter: componentNumber(Component.toggleThumbDiameter),
                thumbTravel: componentNumber(Component.toggleThumbTravel),
                disabledOpacity: componentNumber(Component.toggleDisabledOpacity),
                animationDuration: componentNumber(Component.toggleAnimationDuration),
                selectedThumbOpacity: componentNumber(Component.toggleSelectedThumbOpacity)
            ),
            popup: .init(
                cardCornerRadius: componentNumber(Component.popupCardCornerRadius),
                sectionCornerRadius: componentNumber(Component.popupSectionCornerRadius),
                borderWidth: componentNumber(Component.popupBorderWidth),
                shadowRadius: componentNumber(Component.popupShadowRadius),
                shadowOffsetY: componentNumber(Component.popupShadowOffsetY)
            )
        )
    }

    private init(
        schemaVersion: Int,
        primitiveTokens: [String: Scalar],
        semanticReferences: [String: String],
        componentReferences: [String: String]
    ) {
        self.schemaVersion = schemaVersion
        self.primitiveTokens = primitiveTokens
        self.semanticReferences = semanticReferences
        self.componentReferences = componentReferences
    }

    private func validate() throws {
        guard schemaVersion == 1 else {
            throw TaptionDesignTokenCatalogError.unsupportedSchema(schemaVersion)
        }

        for id in primitiveTokens.keys {
            guard Self.isCanonicalTokenName(id), !id.contains("--") else {
                throw TaptionDesignTokenCatalogError.invalidTokenName(id)
            }
        }
        for (id, reference) in semanticReferences {
            guard Self.isCanonicalTokenName(id), !id.contains("--") else {
                throw TaptionDesignTokenCatalogError.invalidTokenName(id)
            }
            guard primitiveTokens[reference] != nil else {
                throw TaptionDesignTokenCatalogError.missingReference(
                    token: id,
                    reference: reference
                )
            }
        }
        for (id, reference) in componentReferences {
            guard Self.isCanonicalTokenName(id), id.contains("--") else {
                throw TaptionDesignTokenCatalogError.invalidTokenName(id)
            }
            guard semanticReferences[reference] != nil else {
                throw TaptionDesignTokenCatalogError.missingReference(
                    token: id,
                    reference: reference
                )
            }
        }

        for id in Semantic.required where semanticReferences[id] == nil {
            throw TaptionDesignTokenCatalogError.missingSemanticToken(id)
        }
        for id in Component.required where componentReferences[id] == nil {
            throw TaptionDesignTokenCatalogError.missingComponentToken(id)
        }

        for id in Semantic.numeric {
            _ = try resolvedSemanticNumber(id)
        }
        for id in Semantic.fontWeights {
            _ = try resolvedSemanticFontWeight(id)
        }
        for id in Component.numeric {
            _ = try resolvedComponentNumber(id)
        }
        for id in Component.fontWeights {
            _ = try resolvedComponentFontWeight(id)
        }
    }

    private static func isCanonicalTokenName(_ id: String) -> Bool {
        guard id.hasPrefix("taption-"), id == id.lowercased(),
              !id.contains("_"), !id.contains(".") else {
            return false
        }
        return id.unicodeScalars.allSatisfy { scalar in
            ("a"..."z").contains(Character(String(scalar)))
                || ("0"..."9").contains(Character(String(scalar)))
                || scalar == "-"
        }
    }

    private func semanticNumber(_ id: String) -> Double {
        do { return try resolvedSemanticNumber(id) }
        catch { preconditionFailure("Invalid validated semantic token \(id): \(error)") }
    }

    private func semanticFontWeight(_ id: String) -> TaptionDesignFontWeight {
        do { return try resolvedSemanticFontWeight(id) }
        catch { preconditionFailure("Invalid validated semantic token \(id): \(error)") }
    }

    private func componentNumber(_ id: String) -> Double {
        do { return try resolvedComponentNumber(id) }
        catch { preconditionFailure("Invalid validated component token \(id): \(error)") }
    }

    private func componentFontWeight(_ id: String) -> TaptionDesignFontWeight {
        do { return try resolvedComponentFontWeight(id) }
        catch { preconditionFailure("Invalid validated component token \(id): \(error)") }
    }

    private func resolvedSemanticNumber(_ id: String) throws -> Double {
        guard let reference = semanticReferences[id],
              let scalar = primitiveTokens[reference] else {
            throw TaptionDesignTokenCatalogError.missingSemanticToken(id)
        }
        guard case let .number(value) = scalar else {
            throw TaptionDesignTokenCatalogError.invalidScalarType(
                token: id,
                expected: "number"
            )
        }
        return value
    }

    private func resolvedSemanticFontWeight(_ id: String) throws -> TaptionDesignFontWeight {
        guard let reference = semanticReferences[id],
              let scalar = primitiveTokens[reference] else {
            throw TaptionDesignTokenCatalogError.missingSemanticToken(id)
        }
        guard case let .text(value) = scalar else {
            throw TaptionDesignTokenCatalogError.invalidScalarType(
                token: id,
                expected: "font-weight"
            )
        }
        guard let weight = TaptionDesignFontWeight(rawValue: value) else {
            throw TaptionDesignTokenCatalogError.unsupportedFontWeight(value)
        }
        return weight
    }

    private func resolvedComponentNumber(_ id: String) throws -> Double {
        guard let semanticID = componentReferences[id] else {
            throw TaptionDesignTokenCatalogError.missingComponentToken(id)
        }
        return try resolvedSemanticNumber(semanticID)
    }

    private func resolvedComponentFontWeight(_ id: String) throws -> TaptionDesignFontWeight {
        guard let semanticID = componentReferences[id] else {
            throw TaptionDesignTokenCatalogError.missingComponentToken(id)
        }
        return try resolvedSemanticFontWeight(semanticID)
    }
}

private extension TaptionDesignTokenCatalog {
    enum Semantic {
        static let typographyScreenTitle = "taption-typography-screen-title-font-size"
        static let typographyPanelTitle = "taption-typography-panel-title-font-size"
        static let typographyBody = "taption-typography-body-font-size"
        static let typographyBodyLineSpacing = "taption-typography-body-line-spacing"
        static let typographySectionTitle = "taption-typography-section-title-font-size"
        static let typographyButton = "taption-typography-button-font-size"
        static let typographyMetadata = "taption-typography-metadata-font-size"
        static let typographyTimecode = "taption-typography-timecode-font-size"
        static let typographyCompactPreview = "taption-typography-compact-preview-font-size"
        static let typographyMenuBar = "taption-typography-menu-bar-font-size"
        static let typographyRegularWeight = "taption-typography-weight-regular"
        static let typographyEmphasisWeight = "taption-typography-weight-emphasis"
        static let spacingHairline = "taption-spacing-hairline"
        static let spacingMicro = "taption-spacing-micro"
        static let spacingTight = "taption-spacing-tight"
        static let spacingCompact = "taption-spacing-compact"
        static let spacingSnug = "taption-spacing-snug"
        static let spacingStandard = "taption-spacing-standard"
        static let spacingRelaxed = "taption-spacing-relaxed"
        static let spacingContentPadding = "taption-spacing-content-padding"
        static let spacingRoomy = "taption-spacing-roomy"
        static let spacingLarge = "taption-spacing-large"
        static let spacingActionSecondaryHorizontal = "taption-spacing-action-secondary-horizontal"
        static let spacingActionPrimaryHorizontal = "taption-spacing-action-primary-horizontal"
        static let radiusMicro = "taption-radius-micro"
        static let radiusControl = "taption-radius-control"
        static let radiusCard = "taption-radius-card"
        static let radiusSheet = "taption-radius-sheet"
        static let elevationCardShadowRadius = "taption-elevation-card-shadow-radius"
        static let elevationCardShadowOffsetY = "taption-elevation-card-shadow-offset-y"
        static let opacityModalScrim = "taption-opacity-modal-scrim"
        static let opacityMarkerPopupScrim = "taption-opacity-marker-popup-scrim"
        static let opacityDisabled = "taption-opacity-disabled"
        static let opacityEmphasizedContent = "taption-opacity-emphasized-content"
        static let sizeMinimumTouchTarget = "taption-size-minimum-touch-target"
        static let sizeTextButtonVisibleHeight = "taption-size-text-button-visible-height"
        static let sizeStandardIcon = "taption-size-standard-icon"
        static let sizeMenuBarVisibleHeight = "taption-size-menu-bar-visible-height"
        static let sizeToggleTrackHeight = "taption-size-toggle-track-height"
        static let sizeToggleThumbDiameter = "taption-size-toggle-thumb-diameter"
        static let sizeToggleThumbTravel = "taption-size-toggle-thumb-travel"
        static let motionToggleDuration = "taption-motion-toggle-duration"
        static let borderStandardWidth = "taption-border-standard-width"
        static let responsiveCompactLayoutGap = "taption-responsive-compact-layout-gap"
        static let responsiveCompactCardPadding = "taption-responsive-compact-card-padding"
        static let responsiveRegularLayoutGap = "taption-responsive-regular-layout-gap"
        static let responsiveRegularCardPadding = "taption-responsive-regular-card-padding"

        static let fontWeights: Set<String> = [
            typographyRegularWeight, typographyEmphasisWeight
        ]

        static let numeric: Set<String> = [
            typographyScreenTitle, typographyPanelTitle, typographyBody,
            typographyButton, typographyMetadata, typographyTimecode,
            typographyCompactPreview, typographyMenuBar,
            typographyBodyLineSpacing, typographySectionTitle,
            spacingHairline, spacingMicro, spacingTight, spacingCompact, spacingSnug,
            spacingStandard, spacingRelaxed, spacingContentPadding, spacingRoomy,
            spacingLarge,
            spacingActionSecondaryHorizontal, spacingActionPrimaryHorizontal,
            radiusMicro, radiusControl, radiusCard, radiusSheet,
            elevationCardShadowRadius, elevationCardShadowOffsetY,
            opacityModalScrim, opacityMarkerPopupScrim, opacityDisabled,
            opacityEmphasizedContent, sizeMinimumTouchTarget,
            sizeTextButtonVisibleHeight, sizeStandardIcon, sizeMenuBarVisibleHeight,
            sizeToggleTrackHeight, sizeToggleThumbDiameter, sizeToggleThumbTravel,
            motionToggleDuration, borderStandardWidth,
            responsiveCompactLayoutGap, responsiveCompactCardPadding,
            responsiveRegularLayoutGap, responsiveRegularCardPadding
        ]

        static let required = numeric.union(fontWeights)
    }

    enum Component {
        static let buttonProperties = [
            "visible-height", "font-size", "font-weight", "padding-x",
            "corner-radius", "minimum-hit-height"
        ]
        static let buttonIDs: Set<String> = Set(
            TaptionButtonComponentRole.allCases.flatMap { role in
                buttonProperties.map { "taption-button--\(role.rawValue)-\($0)" }
            }
        )

        static let toggleTrackWidth = "taption-toggle--track-width"
        static let toggleTrackHeight = "taption-toggle--track-height"
        static let toggleThumbDiameter = "taption-toggle--thumb-diameter"
        static let toggleThumbTravel = "taption-toggle--thumb-travel"
        static let toggleDisabledOpacity = "taption-toggle--disabled-opacity"
        static let toggleAnimationDuration = "taption-toggle--animation-duration"
        static let toggleSelectedThumbOpacity = "taption-toggle--selected-thumb-opacity"
        static let popupCardCornerRadius = "taption-popup--card-corner-radius"
        static let popupSectionCornerRadius = "taption-popup--section-corner-radius"
        static let popupBorderWidth = "taption-popup--border-width"
        static let popupShadowRadius = "taption-popup--shadow-radius"
        static let popupShadowOffsetY = "taption-popup--shadow-offset-y"

        static let fontWeights: Set<String> = Set(
            TaptionButtonComponentRole.allCases.map {
                "taption-button--\($0.rawValue)-font-weight"
            }
        )
        static let numeric: Set<String> = buttonIDs
            .subtracting(fontWeights)
            .union([
                toggleTrackWidth, toggleTrackHeight, toggleThumbDiameter,
                toggleThumbTravel, toggleDisabledOpacity, toggleAnimationDuration,
                toggleSelectedThumbOpacity, popupCardCornerRadius,
                popupSectionCornerRadius, popupBorderWidth, popupShadowRadius,
                popupShadowOffsetY
            ])
        static let required = numeric.union(fontWeights)
    }
}
