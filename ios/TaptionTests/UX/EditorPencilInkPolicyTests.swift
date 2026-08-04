import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// Owner (2026-08-04): "연필 아이콘은 화이트, 다크, 반반 테마에서 각각의 테마에서
/// 사용 빈도가 가장 낮은 두가지 색으로 적용. 일반, 편집 모드를 두가지 색으로 구분."
///
/// `EditorPencilInkPolicy` is the whole rule; these tests are what stop it from
/// decaying into a hand-picked color table. They pin the FREQUENCY measurement,
/// the SELECTION walk, the full fifteen-theme result (hex + usage count +
/// contrast), the fallback branch, and that the transport pencil actually reads
/// the two tokens instead of a literal.
@MainActor
struct EditorPencilInkPolicyTests {
    private static func palette(_ theme: EditorAccentTheme) -> EditorChromePalette {
        EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
    }

    // MARK: - Frequency is a measurement, not an opinion

    @Test func usageFrequencyCountsEveryRoleThatLandsOnTheSameQuantizedColor() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let roles = EditorPencilInkPolicy.roleColors(of: palette)
            let ranked = EditorPencilInkPolicy.rankedCandidates(of: palette)

            // A candidate's count is exactly how many roles resolve to it, and
            // it reports the FIRST role that did.
            for candidate in ranked {
                let matching = roles.filter {
                    EditorPencilInkPolicy.components($0.color) == candidate.components
                }
                #expect(
                    matching.count == candidate.usageCount,
                    "\(theme.rawValue) \(candidate.role): counted \(candidate.usageCount), roles \(matching.count)"
                )
                #expect(matching.first?.role == candidate.role)
                #expect(roles[candidate.declarationIndex].role == candidate.role)
            }

            // Opaque roles are fully represented; washes stay in the frequency
            // table but are never candidates.
            let opaqueRoleCount = roles.filter {
                EditorPencilInkPolicy.components($0.color).isOpaque
            }.count
            var countedRoles = 0
            var everyCandidateIsOpaque = true
            for candidate in ranked {
                countedRoles += candidate.usageCount
                everyCandidateIsOpaque = everyCandidateIsOpaque && candidate.components.isOpaque
            }
            #expect(countedRoles == opaqueRoleCount)
            #expect(everyCandidateIsOpaque)
            #expect(opaqueRoleCount < roles.count, "\(theme.rawValue) has no washed roles at all")

            // Ranking is ascending usage, ties on declaration index.
            for (lhs, rhs) in zip(ranked, ranked.dropFirst()) {
                #expect(
                    lhs.usageCount < rhs.usageCount
                        || (lhs.usageCount == rhs.usageCount
                            && lhs.declarationIndex < rhs.declarationIndex),
                    "\(theme.rawValue) ranking is not stable at \(lhs.role) -> \(rhs.role)"
                )
            }
        }
    }

    /// The role table is the denominator of the whole policy. If a palette role
    /// is added and not listed, frequency is measured against an incomplete
    /// palette — so the list is re-derived from the source file rather than
    /// trusted.
    @Test func roleTableCoversEveryZeroArgumentPaletteColorExceptTheTwoItProduces() throws {
        let source = try Self.sourceFile("Taption/UX/Common/EditorChromePalette.swift")
        let structBody = try Self.sourceSlice(
            source,
            from: "struct EditorChromePalette {",
            to: "// MARK: - Pencil ink policy"
        )

        var declaredRoles: [String] = []
        for line in structBody.components(separatedBy: "\n") {
            guard line.hasPrefix("    var ") else { continue }
            let afterVar = line.dropFirst("    var ".count)
            guard let colon = afterVar.firstIndex(of: ":"),
                  afterVar[colon...].hasPrefix(": Color") else { continue }
            declaredRoles.append(String(afterVar[afterVar.startIndex..<colon]))
        }

        let produced = ["pencilNormalInk", "pencilEditInk"]
        let expectedRoles = declaredRoles.filter { !produced.contains($0) }
        let listedRoles = EditorPencilInkPolicy
            .roleColors(of: Self.palette(.blue))
            .map(\.role)

        #expect(listedRoles == expectedRoles)
        #expect(listedRoles.count == 86)
        #expect(Set(listedRoles).count == listedRoles.count)
        // The derived tokens must never feed their own frequency count.
        #expect(declaredRoles.contains("pencilNormalInk"))
        #expect(declaredRoles.contains("pencilEditInk"))
        #expect(!listedRoles.contains("pencilNormalInk"))
        #expect(!listedRoles.contains("pencilEditInk"))
    }

    // MARK: - The pinned fifteen-theme table

    private struct PinnedPair {
        let normalRole: String
        let normalHex: String
        let normalUsage: Int
        let normalContrast: Double
        let editRole: String
        let editHex: String
        let editUsage: Int
        let editContrast: Double
        let distance: Int
    }

    /// Every theme, its own pair, measured against its own transport pill
    /// (`controlIslandBackground`). Contrast is WCAG 2.1 rounded to two
    /// decimals; `distance` is the 8-bit max-channel gap between the two inks.
    /// A palette retune is allowed to move these numbers — it is not allowed to
    /// move them silently.
    private static let pinnedTable: [EditorAccentTheme: PinnedPair] = [
        .blue: PinnedPair(
            normalRole: "secondaryText", normalHex: "#D8D4C9", normalUsage: 1, normalContrast: 11.87,
            editRole: "accentWarning", editHex: "#FFE347", editUsage: 1, editContrast: 13.67,
            distance: 130
        ),
        .orange: PinnedPair(
            normalRole: "secondaryText", normalHex: "#DCD2C6", normalUsage: 1, normalContrast: 12.79,
            editRole: "accentWarning", editHex: "#F1D27C", editUsage: 1, editContrast: 12.94,
            distance: 74
        ),
        .green: PinnedPair(
            normalRole: "secondaryText", normalHex: "#C9DED0", normalUsage: 1, normalContrast: 12.44,
            editRole: "clipEmphasisAccent", editHex: "#C7F36B", editUsage: 1, editContrast: 13.79,
            distance: 101
        ),
        .yellow: PinnedPair(
            normalRole: "secondaryText", normalHex: "#CCDAE4", normalUsage: 1, normalContrast: 12.69,
            editRole: "accentWarning", editHex: "#FFD58A", editUsage: 1, editContrast: 13.05,
            distance: 90
        ),
        .violetNoir: PinnedPair(
            normalRole: "secondaryText", normalHex: "#D4D9DF", normalUsage: 1, normalContrast: 13.12,
            editRole: "accentWarning", editHex: "#FFD28C", editUsage: 1, editContrast: 13.17,
            distance: 83
        ),
        .arcticBlue: PinnedPair(
            normalRole: "secondaryText", normalHex: "#453F35", normalUsage: 1, normalContrast: 8.95,
            editRole: "menuSelectionAccent", editHex: "#8C3B1D", editUsage: 1, editContrast: 6.54,
            distance: 71
        ),
        .rosePaper: PinnedPair(
            normalRole: "secondaryText", normalHex: "#4A3D42", normalUsage: 1, normalContrast: 8.85,
            editRole: "menuSelectionAccent", editHex: "#C62878", editUsage: 1, editContrast: 4.54,
            distance: 124
        ),
        .sageStudio: PinnedPair(
            normalRole: "secondaryText", normalHex: "#3E4A41", normalUsage: 1, normalContrast: 7.99,
            editRole: "menuSelectionAccent", editHex: "#B4236A", editUsage: 1, editContrast: 5.33,
            distance: 118
        ),
        .warmSand: PinnedPair(
            normalRole: "secondaryText", normalHex: "#464B51", normalUsage: 1, normalContrast: 7.56,
            editRole: "menuSelectionAccent", editHex: "#B0212F", editUsage: 1, editContrast: 5.81,
            distance: 106
        ),
        .lavenderFog: PinnedPair(
            normalRole: "secondaryText", normalHex: "#464B50", normalUsage: 1, normalContrast: 7.57,
            editRole: "menuSelectionAccent", editHex: "#006BA6", editUsage: 1, editContrast: 4.94,
            distance: 86
        ),
        // The three split palettes put the transport pill on the TOUCH island,
        // which is the opposite polarity from their editor — so their pencil
        // pair is drawn from the surfaces that contrast with that island.
        .auroraContrast: PinnedPair(
            normalRole: "topMenuBarBackground", normalHex: "#E8EBE2", normalUsage: 1, normalContrast: 13.43,
            editRole: "divider", editHex: "#9EA7B8", editUsage: 1, editContrast: 6.69,
            distance: 74
        ),
        .monoContrast: PinnedPair(
            normalRole: "appBackground", normalHex: "#181A1F", normalUsage: 1, normalContrast: 15.83,
            editRole: "accentWarning", editHex: "#92400E", editUsage: 1, editContrast: 6.45,
            distance: 122
        ),
        .cobaltSplit: PinnedPair(
            normalRole: "appBackground", normalHex: "#1D2130", normalUsage: 1, normalContrast: 13.93,
            editRole: "accentWarning", editHex: "#A16207", editUsage: 1, editContrast: 4.29,
            distance: 132
        ),
        .amberShieldLight: PinnedPair(
            normalRole: "secondaryText", normalHex: "#4E3B2C", normalUsage: 1, normalContrast: 8.12,
            editRole: "menuSelectionAccent", editHex: "#9B4D1E", editUsage: 1, editContrast: 4.64,
            distance: 77
        ),
        .amberShieldDark: PinnedPair(
            normalRole: "secondaryText", normalHex: "#DEC6A8", normalUsage: 1, normalContrast: 10.03,
            editRole: "clipEmphasisAccent", editHex: "#F1B84B", editUsage: 1, editContrast: 9.2,
            distance: 93
        )
    ]

    @Test func everyThemeResolvesItsOwnPinnedPair() throws {
        #expect(Self.pinnedTable.count == EditorAccentTheme.allCases.count)

        for theme in EditorAccentTheme.allCases {
            let pinned = try #require(Self.pinnedTable[theme], "\(theme.rawValue) is unpinned")
            let selection = EditorPencilInkPolicy.selection(for: theme)

            #expect(selection.normalRole == pinned.normalRole, "\(theme.rawValue) normal role")
            #expect(selection.normalHex == pinned.normalHex, "\(theme.rawValue) normal hex")
            #expect(selection.normalUsageCount == pinned.normalUsage, "\(theme.rawValue) normal usage")
            #expect(selection.normalContrast == pinned.normalContrast, "\(theme.rawValue) normal contrast")

            #expect(selection.editRole == pinned.editRole, "\(theme.rawValue) edit role")
            #expect(selection.editHex == pinned.editHex, "\(theme.rawValue) edit hex")
            #expect(selection.editUsageCount == pinned.editUsage, "\(theme.rawValue) edit usage")
            #expect(selection.editContrast == pinned.editContrast, "\(theme.rawValue) edit contrast")

            #expect(selection.inkChannelDistance == pinned.distance, "\(theme.rawValue) ink distance")
            #expect(!selection.usedFallback, "\(theme.rawValue) fell back to its accent pair")
        }
    }

    /// Fifteen own pairs, not three group pairs: the owner asked for one pair
    /// per theme, so no two themes may share both inks.
    @Test func allFifteenThemesGetTheirOwnPairAcrossLightDarkAndSplitGroups() {
        var seen: Set<String> = []
        for theme in EditorAccentTheme.allCases {
            let selection = EditorPencilInkPolicy.selection(for: theme)
            let key = selection.normalHex + selection.editHex
            #expect(seen.insert(key).inserted, "\(theme.rawValue) reuses another theme's pair")
        }
        #expect(EditorAccentTheme.lightThemes.count == 6)
        #expect(EditorAccentTheme.darkThemes.count == 6)
        #expect(EditorAccentTheme.splitThemes.count == 3)
    }

    /// The two gates, re-measured independently of the policy's own bookkeeping.
    @Test func bothInksClearTheGraphicBarAndTheDistinctnessFloorOnEveryTheme() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let surface = palette.controlIslandBackground
            let normalRatio = ContrastMath.ratio(of: palette.pencilNormalInk, on: surface)
            let editRatio = ContrastMath.ratio(of: palette.pencilEditInk, on: surface)

            #expect(
                normalRatio >= EditorPencilInkPolicy.graphicContrastMinimum,
                "\(theme.rawValue) normal pencil ink is \(normalRatio):1 on the transport pill"
            )
            #expect(
                editRatio >= EditorPencilInkPolicy.graphicContrastMinimum,
                "\(theme.rawValue) edit pencil ink is \(editRatio):1 on the transport pill"
            )

            let distance = EditorPencilInkPolicy.channelDistance(
                EditorPencilInkPolicy.components(palette.pencilNormalInk),
                EditorPencilInkPolicy.components(palette.pencilEditInk)
            )
            #expect(
                distance >= EditorPencilInkPolicy.minimumInkChannelDistance,
                "\(theme.rawValue) modes are only \(distance)/255 apart"
            )
            #expect(palette.pencilNormalInk != palette.pencilEditInk)
        }
        #expect(EditorPencilInkPolicy.graphicContrastMinimum == 3.0)
        #expect(EditorPencilInkPolicy.minimumInkChannelDistance == 64)
    }

    /// The distinctness floor has to be load-bearing, not decorative: on these
    /// themes the next-ranked color clears 3:1 and is still rejected for being
    /// too close to the normal ink.
    @Test func distinctnessFloorRejectsACloserHigherRankedCandidate() {
        for theme in [EditorAccentTheme.green, .amberShieldDark, .amberShieldLight] {
            let palette = Self.palette(theme)
            let ranked = EditorPencilInkPolicy.rankedCandidates(of: palette)
            let surface = EditorPencilInkPolicy.components(palette.controlIslandBackground)
            let selection = EditorPencilInkPolicy.selection(for: theme)

            guard
                let normal = ranked.firstIndex(where: {
                    $0.components.hexString == selection.normalHex
                }),
                let edit = ranked.firstIndex(where: {
                    $0.components.hexString == selection.editHex
                })
            else {
                Issue.record("\(theme.rawValue) inks are not in its own ranking")
                continue
            }
            #expect(edit > normal + 1, "\(theme.rawValue) skipped nothing between the two inks")

            for skipped in ranked[(normal + 1)..<edit] {
                let contrast = EditorPencilInkPolicy.contrastRatio(
                    of: skipped.components,
                    on: surface
                )
                let distance = EditorPencilInkPolicy.channelDistance(
                    EditorPencilInkPolicy.components(palette.pencilNormalInk),
                    skipped.components
                )
                #expect(
                    contrast < EditorPencilInkPolicy.graphicContrastMinimum
                        || distance < EditorPencilInkPolicy.minimumInkChannelDistance,
                    "\(theme.rawValue) skipped \(skipped.role) for no measured reason"
                )
            }
        }
    }

    // MARK: - Fallback

    /// No shipped theme needs it, so the branch is exercised through the pure
    /// selector instead of by breaking a real palette.
    @Test func selectionFallsBackToTheAccentPairWhenNoTwoColorsQualify() {
        let surface = Color(red: 0.10, green: 0.10, blue: 0.12)
        let accentPrimary = Color(red: 0.79, green: 0.64, blue: 0.15)
        let accentSecondary = Color(red: 0.80, green: 0.48, blue: 0.23)

        func candidate(_ role: String, _ color: Color, usage: Int, index: Int) -> EditorPencilInkPolicy.Candidate {
            EditorPencilInkPolicy.Candidate(
                role: role,
                color: color,
                components: EditorPencilInkPolicy.components(color),
                usageCount: usage,
                declarationIndex: index
            )
        }

        // (a) nothing clears the 3:1 graphic bar against the surface.
        let allTooDim = [
            candidate("a", Color(red: 0.12, green: 0.12, blue: 0.14), usage: 1, index: 0),
            candidate("b", Color(red: 0.16, green: 0.16, blue: 0.18), usage: 1, index: 1)
        ]
        let noneQualify = EditorPencilInkPolicy.select(
            from: allTooDim,
            on: surface,
            fallback: (accentPrimary, accentSecondary)
        )
        #expect(noneQualify.usedFallback)
        #expect(noneQualify.normalInk == accentPrimary)
        #expect(noneQualify.editInk == accentSecondary)
        #expect(noneQualify.normalRole == "accentPrimary")
        #expect(noneQualify.editRole == "accentSecondary")

        // (b) exactly one clears it; every later color is inside the
        // distinctness floor of the first.
        let onlyOneDistinct = [
            candidate("bright", Color(red: 0.92, green: 0.92, blue: 0.92), usage: 1, index: 0),
            candidate("almostTheSame", Color(red: 0.90, green: 0.90, blue: 0.90), usage: 1, index: 1),
            candidate("stillTheSame", Color(red: 0.88, green: 0.88, blue: 0.88), usage: 1, index: 2)
        ]
        let singleQualifier = EditorPencilInkPolicy.select(
            from: onlyOneDistinct,
            on: surface,
            fallback: (accentPrimary, accentSecondary)
        )
        #expect(singleQualifier.usedFallback)
        #expect(singleQualifier.normalInk == accentPrimary)
        #expect(singleQualifier.editInk == accentSecondary)

        // (c) a qualifying pair is taken in rank order and never reports a
        // fallback.
        let qualifying = [
            candidate("first", Color(red: 0.92, green: 0.92, blue: 0.92), usage: 1, index: 0),
            candidate("tooClose", Color(red: 0.90, green: 0.90, blue: 0.90), usage: 1, index: 1),
            candidate("second", Color(red: 0.95, green: 0.83, blue: 0.28), usage: 2, index: 2)
        ]
        let selected = EditorPencilInkPolicy.select(
            from: qualifying,
            on: surface,
            fallback: (accentPrimary, accentSecondary)
        )
        #expect(!selected.usedFallback)
        #expect(selected.normalRole == "first")
        #expect(selected.editRole == "second")
        #expect(selected.normalUsageCount == 1)
        #expect(selected.editUsageCount == 2)
    }

    // MARK: - Derivation, not per-frame work

    @Test func paletteTokensReadTheSameCachedSelectionEveryTime() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let selection = EditorPencilInkPolicy.selection(for: theme)
            #expect(palette.pencilNormalInk == selection.normalInk)
            #expect(palette.pencilEditInk == selection.editInk)
            // Repeated reads are the cached value, not a re-derivation that
            // could drift.
            #expect(palette.pencilNormalInk == palette.pencilNormalInk)
            #expect(palette.pencilEditInk == palette.pencilEditInk)
            #expect(
                EditorPencilInkPolicy.selectionByTheme[theme]?.normalHex == selection.normalHex
            )
        }
        #expect(EditorPencilInkPolicy.selectionByTheme.count == 15)
    }

    /// The two low-blue themes carry a numeric eye-strain contract; a derived
    /// token is still a token.
    @Test func lowBluePencilInkKeepsTheEyeStrainContract() {
        for theme in LowBlueChromeContract.themes {
            let palette = Self.palette(theme)
            for (role, color) in [
                ("pencilNormalInk", palette.pencilNormalInk),
                ("pencilEditInk", palette.pencilEditInk)
            ] {
                let c = ContrastMath.components(color)
                #expect(
                    LowBlueChromeContract.satisfies(red: c.red, green: c.green, blue: c.blue),
                    "\(theme.rawValue).\(role) = \(ContrastMath.hexString(color)) breaks the low-blue contract"
                )
            }
        }
    }

    // MARK: - Source pin

    @Test func transportPencilReadsTheTwoTokensAndNoLiteral() throws {
        let source = try Self.sourceFile("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let rowBody = try Self.sourceSlice(
            source,
            from: "struct FooterVideoTransportControlsView",
            to: "struct VideoTransportButton"
        )
        let pencilBlock = try Self.sourceSlice(
            rowBody,
            from: #"accessibilityID: "button.video.editSubtitle""#,
            to: #"accessibilityID: "button.video.tabTiming""#
        )

        #expect(pencilBlock.contains("accentColor: editorInterfaceSettings.palette.pencilEditInk"))
        #expect(pencilBlock.contains(
            "inactiveIconColor: editorInterfaceSettings.palette.pencilNormalInk"
        ))
        #expect(!pencilBlock.contains("inactiveIconColor: .white"))
        #expect(!pencilBlock.contains("Color("))
        #expect(!pencilBlock.contains(".accentPrimary"))

        // Only the pencil moved: no other transport button reads either token.
        let withoutPencil = rowBody.replacingOccurrences(of: pencilBlock, with: "")
        #expect(!withoutPencil.contains("pencilEditInk"))
        #expect(!withoutPencil.contains("pencilNormalInk"))

        // Mode toggle, size, hit area and enablement are untouched.
        #expect(pencilBlock.contains("isEnabled: isEditActionEnabled"))
        #expect(pencilBlock.contains("size: resolvedButtonSize"))
        #expect(pencilBlock.contains("iconScale: 0.66"))
        #expect(pencilBlock.contains("showsAccent: isEditModeActive"))
        #expect(pencilBlock.contains("onToggleEditMode?()"))
    }

    /// The 3:1 bar is measured against the surface the pencil actually sits on,
    /// so the token the policy scores against and the token the pill fills with
    /// have to be the same one.
    @Test func policyContrastSurfaceIsTheTransportPillFill() throws {
        let source = try Self.sourceFile("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let rowBody = try Self.sourceSlice(
            source,
            from: "struct FooterVideoTransportControlsView",
            to: "struct VideoTransportButton"
        )
        #expect(rowBody.contains(".fill(editorInterfaceSettings.palette.controlIslandBackground)"))

        let policy = try Self.sourceFile("Taption/UX/Common/EditorChromePalette.swift")
        let compute = try Self.sourceSlice(
            policy,
            from: "static func computeSelection(for theme: EditorAccentTheme) -> Selection {",
            to: "static let selectionByTheme"
        )
        #expect(compute.contains("on: palette.controlIslandBackground"))
    }

    // MARK: - Helpers

    private static func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static func sourceSlice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }
}
