import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Taption

/// Owner (build 38): "버튼 부분 확인해서 유아이가 이상한건 수정하고 높이랑
/// 글자크기 같은거 비슷한 것 끼리는 스타일 통일."
///
/// These pins are the reason the unification cannot rot: the table itself, the
/// 44pt floor every family clears, the fact that the table is expressed in the
/// existing Studio Soft tokens rather than a parallel set of numbers, and the
/// per-view routing that puts each audited control in its family.
struct TaptionButtonFamilyMetricsTests {
    // MARK: - The table

    @Test func everyFamilyDeclaresTheApprovedBoxAndType() {
        let popupPrimary = TaptionButtonFamily.popupPrimary.metrics
        #expect(popupPrimary.visibleHeight == 44)
        #expect(popupPrimary.fontSize == 14)
        #expect(popupPrimary.fontWeight == .semibold)
        #expect(popupPrimary.horizontalPadding == 24)
        #expect(popupPrimary.cornerRadius == 10)

        let popupSecondary = TaptionButtonFamily.popupSecondary.metrics
        #expect(popupSecondary.visibleHeight == 44)
        #expect(popupSecondary.fontSize == 14)
        #expect(popupSecondary.horizontalPadding == 20)
        #expect(popupSecondary.cornerRadius == 10)

        let touchWidget = TaptionButtonFamily.touchWidgetAction.metrics
        #expect(touchWidget.visibleHeight == 36)
        #expect(touchWidget.fontSize == 14)
        #expect(touchWidget.horizontalPadding == 16)
        #expect(touchWidget.cornerRadius == 10)

        let listRow = TaptionButtonFamily.listRowAction.metrics
        #expect(listRow.visibleHeight == 44)
        #expect(listRow.fontSize == 14)
        #expect(listRow.horizontalPadding == 12)
        #expect(listRow.cornerRadius == 10)

        let menuBar = TaptionButtonFamily.menuBarItem.metrics
        #expect(menuBar.visibleHeight == 34)
        #expect(menuBar.fontSize == 16)
        #expect(menuBar.cornerRadius == 10)

        let compactStep = TaptionButtonFamily.compactStep.metrics
        #expect(compactStep.visibleHeight == 36)
        #expect(compactStep.fontSize == 14)
    }

    /// The whole point of the exercise: no family may present a finger target
    /// under 44pt, and a family with a compact BOX buys the difference outside
    /// its chrome instead of growing the drawn control.
    @Test func everyFamilyClearsTheFortyFourPointFingerTarget() {
        for family in TaptionButtonFamily.allCases {
            let metrics = family.metrics
            #expect(
                metrics.minimumHitHeight
                    == TaptionControlMetrics.minimumTouchTargetHeight,
                "\(family.rawValue) does not use the shared touch floor"
            )
            #expect(
                metrics.visibleHeight + metrics.outerVerticalPadding * 2
                    >= TaptionControlMetrics.minimumTouchTargetHeight,
                "\(family.rawValue) presents a target under 44pt"
            )
            #expect(metrics.outerVerticalPadding >= 0)
        }

        #expect(TaptionButtonFamily.popupPrimary.metrics.outerVerticalPadding == 0)
        #expect(TaptionButtonFamily.popupSecondary.metrics.outerVerticalPadding == 0)
        #expect(TaptionButtonFamily.listRowAction.metrics.outerVerticalPadding == 0)
        #expect(TaptionButtonFamily.touchWidgetAction.metrics.outerVerticalPadding == 4)
        #expect(TaptionButtonFamily.compactStep.metrics.outerVerticalPadding == 4)
        #expect(TaptionButtonFamily.menuBarItem.metrics.outerVerticalPadding == 5)
    }

    /// The table EXTENDS the Studio Soft system. If any of these drifted apart,
    /// the app would have two competing sources of truth for one number — which
    /// is the exact failure this batch was opened to remove.
    @Test func tableIsExpressedInTheStudioSoftTokens() {
        #expect(
            TaptionButtonFamily.popupPrimary.metrics.visibleHeight
                == TaptionControlMetrics.minimumTouchTargetHeight
        )
        #expect(
            TaptionButtonFamily.popupPrimary.metrics.fontSize
                == TaptionTypographyMetrics.buttonFontSize
        )
        #expect(
            TaptionButtonFamily.popupPrimary.metrics.cornerRadius
                == TaptionDesignMetrics.controlCornerRadius
        )
        #expect(
            TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight
                == TaptionControlMetrics.textButtonVisibleHeight
        )
        #expect(
            TaptionButtonFamily.touchWidgetAction.metrics.fontSize
                == TaptionControlMetrics.textButtonFontSize
        )
        #expect(
            TaptionButtonFamily.touchWidgetAction.metrics.horizontalPadding
                == TaptionControlMetrics.textButtonHorizontalPadding
        )
        #expect(
            TaptionButtonFamily.listRowAction.metrics.horizontalPadding
                == TaptionDesignMetrics.standardSpacing
        )
    }

    @Test func everyFamilyResolvesFromTheThemeKitComponentCatalog() throws {
        let source = try source("Taption/UI/Common/TaptionButtonFamilyMetrics.swift")
        #expect(source.contains("TaptionDesignTokens.components.button(packagedRole)"))
        #expect(source.contains("TaptionButtonComponentRole"))
        #expect(!source.contains("visibleHeight: 34"))
        #expect(!source.contains("horizontalPadding: 24"))
        #expect(!source.contains("horizontalPadding: 20"))
    }

    /// Deliberate emphasis is preserved: primary and secondary share one box and
    /// one type size and differ ONLY in horizontal padding, which is what makes
    /// the confirming action read as heavier without a second type scale.
    @Test func primaryAndSecondaryDifferOnlyInEmphasisPadding() {
        let primary = TaptionButtonFamily.popupPrimary.metrics
        let secondary = TaptionButtonFamily.popupSecondary.metrics
        #expect(primary.visibleHeight == secondary.visibleHeight)
        #expect(primary.fontSize == secondary.fontSize)
        #expect(primary.fontWeight == secondary.fontWeight)
        #expect(primary.cornerRadius == secondary.cornerRadius)
        #expect(primary.horizontalPadding > secondary.horizontalPadding)
    }

    // MARK: - Per-view routing (source pins)

    /// The audited outliers each name their family. A view that silently goes
    /// back to a literal height fails here, on the file it regressed in.
    @Test func auditedViewsRouteThroughTheirFamily() throws {
        let routes: [(path: String, needles: [String])] = [
            (
                "Taption/UI/Release/TouchWidgetPopupViews.swift",
                [
                    "TaptionButtonFamily.touchWidgetAction.metrics.font()",
                    "TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight",
                    ".taptionButtonFamilyHitTarget(.touchWidgetAction)"
                ]
            ),
            (
                "Taption/UI/Release/VideoTimelinePopupViews.swift",
                [
                    "TaptionButtonFamily.touchWidgetAction.metrics.font()",
                    "TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight",
                    ".taptionButtonFamilyHitTarget(.touchWidgetAction)"
                ]
            ),
            (
                "Taption/UI/Release/TimelineMarkerMemoPopupView.swift",
                [
                    "TaptionButtonFamily.touchWidgetAction.metrics.font()",
                    ".taptionButtonFamilyHitTarget(.touchWidgetAction)"
                ]
            ),
            (
                "Taption/UI/Release/WaveformVADRunPopupView.swift",
                [
                    "TaptionButtonFamily.compactStep.metrics.visibleHeight",
                    ".taptionButtonFamilyHitTarget(.compactStep)"
                ]
            ),
            (
                "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift",
                [
                    "TaptionButtonFamily.listRowAction.metrics.font()",
                    "TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight",
                    "TaptionButtonFamily.listRowAction.metrics.horizontalPadding",
                    ".taptionButtonFamilyHitTarget(.touchWidgetAction)"
                ]
            ),
            (
                "Taption/UI/Release/ChapterNavigationListPanelView.swift",
                [
                    "chapterFooterButton(",
                    "TaptionButtonFamily.listRowAction.metrics.font()",
                    "TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight",
                    "TaptionButtonFamily.listRowAction.metrics.horizontalPadding",
                    ".taptionButtonFamilyHitTarget(.touchWidgetAction)"
                ]
            ),
            (
                "Taption/UI/Release/PlayheadKnobActionPopupView.swift",
                ["TaptionButtonFamily.listRowAction.metrics"]
            ),
            (
                "Taption/UI/Common/SharedEditorBottomMenuSTTViews.swift",
                [
                    ".taptionButtonFamilyLayoutNeutralHitTarget(",
                    "TaptionButtonFamily.listRowAction.metrics"
                ]
            ),
            (
                "Taption/UI/Release/Pad/PadBottomMenuBarView.swift",
                ["TaptionButtonFamily.menuBarItem.metrics"]
            )
        ]

        for route in routes {
            let fileSource = try source(route.path)
            for needle in route.needles {
                #expect(
                    fileSource.contains(needle),
                    "\(route.path) no longer routes through \(needle)"
                )
            }
        }
    }

    /// The exact literals this batch removed must not come back.
    @Test func removedLiteralHeightsDoNotReturn() throws {
        let vad = try source("Taption/UI/Release/WaveformVADRunPopupView.swift")
        #expect(!vad.contains(".frame(height: 34)"))
        #expect(!vad.contains(".frame(width: 32, height: 30)"))

        let pad = try source("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")
        #expect(!pad.contains("minHeight: 34,"))
        #expect(!pad.contains("compactMenuFontSize: 16,"))
    }

    @Test func layoutNeutralHitTargetCanGrowHorizontallyWithoutChangingLayout() throws {
        let metrics = try source("Taption/UI/Common/TaptionButtonFamilyMetrics.swift")

        #expect(metrics.contains("horizontalInset: CGFloat = 0"))
        #expect(metrics.contains("padding(.horizontal, resolvedHorizontalInset)"))
        #expect(metrics.contains("padding(.horizontal, -resolvedHorizontalInset)"))
    }

    @Test func settingsFooterKeepsAutoCaptionSizeAndBottomInset() throws {
        let components = try source(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift"
        )
        let settings = try source(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
        )
        #expect(
            components.contains(
                "TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight"
            )
        )
        // The scroll body no longer carries a computed viewport height: the
        // bounded panel and the pinned footer own the height budget, so the body
        // takes the remaining space and the footer keeps its own inset.
        #expect(settings.contains(".frame(maxHeight: .infinity, alignment: .top)"))
        #expect(settings.contains("popupLayout.footerSupplementalInset"))
        #expect(settings.contains(".padding(.bottom, popupLayout.footerSupplementalInset)"))
        #expect(settings.contains(".layoutPriority(1)"))
        #expect(components.contains(".accessibilityValue(valueText)"))
    }

    /// The modal card popups were ALREADY the dominant metric, so they were not
    /// rewritten — they are pinned instead, and the family table is defined to
    /// equal what they already draw. This is what makes "unified" true rather
    /// than merely "routed".
    @Test func cardPopupsAlreadyMatchTheFamilyTheyBelongTo() throws {
        let popupSource = try source("Taption/UI/Common/SharedEditorPopupViews.swift")
        let primary = TaptionButtonFamily.popupPrimary.metrics
        let secondary = TaptionButtonFamily.popupSecondary.metrics

        #expect(primary.visibleHeight == TaptionControlMetrics.minimumTouchTargetHeight)
        #expect(secondary.visibleHeight == TaptionControlMetrics.minimumTouchTargetHeight)
        #expect(popupSource.contains(".taptionButtonFamilyBox(.popupPrimary)"))
        #expect(popupSource.contains(".taptionButtonFamilyBox(.popupSecondary)"))
        #expect(!popupSource.contains(".padding(.horizontal, 24)"))
        #expect(!popupSource.contains(".padding(.horizontal, 20)"))
    }

    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func source(_ path: String) throws -> String {
        try String(
            contentsOf: Self.iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
