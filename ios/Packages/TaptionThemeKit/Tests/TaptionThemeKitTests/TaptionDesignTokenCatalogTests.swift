import Foundation
import Testing
@testable import TaptionThemeKit

@Suite("Taption KRDS-inspired design tokens")
struct TaptionDesignTokenCatalogTests {
    @Test func bundledCatalogUsesPrimitiveSemanticAndComponentReferences() throws {
        let catalog = TaptionDesignTokenCatalog.bundled
        #expect(catalog.schemaVersion == 1)
        #expect(!catalog.primitiveTokenIDs.isEmpty)
        #expect(!catalog.semanticTokenIDs.isEmpty)
        #expect(!catalog.componentTokenIDs.isEmpty)

        for id in catalog.primitiveTokenIDs {
            #expect(id.hasPrefix("taption-primitive-"))
            #expect(!id.contains("--"))
            #expect(id == id.lowercased())
            #expect(!id.contains("_"))
            #expect(!id.contains("."))
        }
        for id in catalog.semanticTokenIDs {
            let primitiveID = try #require(
                catalog.primitiveReference(forSemanticTokenID: id)
            )
            #expect(catalog.primitiveTokenIDs.contains(primitiveID))
            #expect(!id.contains("--"))
            #expect(id == id.lowercased())
        }
        for id in catalog.componentTokenIDs {
            let semanticID = try #require(
                catalog.semanticReference(forComponentTokenID: id)
            )
            #expect(catalog.semanticTokenIDs.contains(semanticID))
            #expect(id.contains("--"))
            #expect(id == id.lowercased())
        }
    }

    @Test func semanticTokensPreserveTheShippingStudioSoftScale() {
        let tokens = TaptionDesignTokenCatalog.bundled.semantic

        #expect(tokens.typography.screenTitleFontSize == 18)
        #expect(tokens.typography.panelTitleFontSize == 14)
        #expect(tokens.typography.bodyFontSize == 14)
        #expect(tokens.typography.bodyLineSpacing == 4)
        #expect(tokens.typography.sectionTitleFontSize == 16)
        #expect(tokens.typography.buttonFontSize == 14)
        #expect(tokens.typography.metadataFontSize == 11)
        #expect(tokens.typography.timecodeFontSize == 12)
        #expect(tokens.typography.regularWeight == .regular)
        #expect(tokens.typography.emphasisWeight == .semibold)

        #expect(tokens.spacing.micro == 4)
        #expect(tokens.spacing.compact == 8)
        #expect(tokens.spacing.standard == 12)
        #expect(tokens.spacing.contentPadding == 16)
        // Q13 = A: the 2 pt ramp is now complete end to end. If a step is
        // renumbered, padding written against it moves silently, so the whole
        // ramp is pinned rather than just the four original stops.
        #expect(tokens.spacing.hairline == 2)
        #expect(tokens.spacing.tight == 6)
        #expect(tokens.spacing.snug == 10)
        #expect(tokens.spacing.relaxed == 14)
        #expect(tokens.spacing.roomy == 18)
        #expect(tokens.spacing.large == 24)
        #expect(tokens.radius.micro == 6)
        #expect(tokens.radius.control == 10)
        #expect(tokens.radius.card == 14)
        #expect(tokens.radius.sheet == 22)
        #expect(tokens.elevation.cardShadowRadius == 4)
        #expect(tokens.elevation.cardShadowOffsetY == 1)
        #expect(tokens.size.minimumTouchTarget == 44)
        #expect(tokens.border.standardWidth == 1)
    }

    @Test func componentTokensResolveOnlyThroughSemanticRoles() {
        let components = TaptionDesignTokenCatalog.bundled.components

        for role in TaptionButtonComponentRole.allCases {
            let button = components.button(role)
            #expect(button.minimumHitHeight == 44)
            #expect(button.visibleHeight <= button.minimumHitHeight)
            #expect(button.fontWeight == .semibold)
            #expect(button.cornerRadius == 10)
        }

        #expect(components.button(.popupPrimary).horizontalPadding == 24)
        #expect(components.button(.popupSecondary).horizontalPadding == 20)
        #expect(components.button(.touchWidgetAction).visibleHeight == 36)
        #expect(components.button(.menuBarItem).visibleHeight == 34)
        #expect(components.button(.menuBarItem).fontSize == 16)

        #expect(components.toggle.trackWidth == 44)
        #expect(components.toggle.trackHeight == 24)
        #expect(components.toggle.thumbDiameter == 18)
        #expect(components.toggle.thumbTravel == 9)
        #expect(components.toggle.disabledOpacity == 0.40)
        #expect(components.toggle.animationDuration == 0.16)
        #expect(components.toggle.selectedThumbOpacity == 0.94)

        #expect(components.popup.cardCornerRadius == 14)
        #expect(components.popup.sectionCornerRadius == 10)
        #expect(components.popup.borderWidth == 1)
        #expect(components.popup.shadowRadius == 4)
        #expect(components.popup.shadowOffsetY == 1)
    }

    @Test func responsiveTokensKeepCompactAndRegularModesExplicit() {
        let responsive = TaptionDesignTokenCatalog.bundled.semantic.responsive
        #expect(responsive.compact.layoutGap == 8)
        #expect(responsive.compact.cardPadding == 12)
        #expect(responsive.regular.layoutGap == 12)
        #expect(responsive.regular.cardPadding == 16)
    }

    @Test func settingsContractPreservesShippingControlAndPopupGeometry() {
        let settings = TaptionDesignTokenCatalog.bundled.components.settings
        #expect(settings.slider.controlWidth == 140)
        #expect(settings.slider.valueBadgeWidth == 58)
        #expect(settings.slider.valueBadgeHeight == 24)
        #expect(settings.popup.regularWidth == 720)
        #expect(settings.popup.regularHeight == 640)
        #expect(settings.popup.compactWidth == 390)
        #expect(settings.popup.compactHeight == 638)
        #expect(settings.popup.panelInset == 14)
        #expect(settings.popup.constrainedPanelInset == 8)
        #expect(settings.dropdown.compactVisibleHeight == 24)
        #expect(settings.dropdown.standardVisibleHeight == 32)
        #expect(settings.dropdown.horizontalPadding == 10)
    }
}
