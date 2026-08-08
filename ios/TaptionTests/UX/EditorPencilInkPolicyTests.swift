import Foundation
import SwiftUI
import TaptionCoreEngine
import Testing
import UIKit
@testable import Taption

/// Owner (2026-08-04): "연필 아이콘은 화이트, 다크, 반반 테마에서 각각의 테마에서
/// 사용 빈도가 가장 낮은 두가지 색으로 적용. 일반, 편집 모드를 두가지 색으로 구분."
///
/// Owner (2026-08-05, build-36 device pass) — supersedes the color choice
/// above: "연필 아이콘 색 — 되는데 색상을 전체가 파랑 톤이면 파랑색 들어 갔는데
/// 보색으로 넣어."
///
/// `EditorPencilInkPolicy` is the whole rule; these tests are what stop it from
/// decaying into a hand-picked color table. They pin the FREQUENCY measurement
/// (still the ordering inside the complementary band, and still what the
/// fallback uses), the DOMINANT TONE of each theme and the complement derived
/// from it, the full fifteen-theme result, the warm-arc clamp, the fallback
/// branch, and that the transport pencil actually reads the two tokens instead
/// of a literal.
///
/// The 08-05 test that matters most is
/// `noThemeInksItsPencilInItsOwnToneFamily`: it is the owner's sentence turned
/// into a measurement, and it fails for exactly the reason the owner reported.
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
        /// Chroma-weighted hue of the theme's surface roles, and the target the
        /// policy derives from it. Pinned because these two numbers ARE the
        /// owner's instruction; the hexes below are only their consequence.
        let dominantHue: Double
        let targetHue: Double
        let normalHex: String
        let normalContrast: Double
        let editHex: String
        let editContrast: Double
        let distance: Int
    }

    /// Every theme, its own tone, its own complement, and the pair that came
    /// out — measured against its own transport pill (`controlIslandBackground`).
    /// Contrast is WCAG 2.1 rounded to two decimals; `distance` is the 8-bit
    /// max-channel gap between the two inks. A palette retune is allowed to
    /// move these numbers — it is not allowed to move them silently.
    ///
    /// Every shipped theme currently resolves through synthesis: after the
    /// reserved signal colors are removed, no palette carries a spare,
    /// unreserved color within 45 degrees of its own complement. That is a
    /// property of these eighteen palettes, not of the rule — the palette branch
    /// is exercised directly in `complementaryBandPrefersAPaletteColorWhenItHasOne`.
    private static let pinnedTable: [EditorAccentTheme: PinnedPair] = [
        .blue: PinnedPair(
            dominantHue: 223.4, targetHue: 43.4,
            normalHex: "#FFD156", normalContrast: 12.15,
            editHex: "#BF9C41", editContrast: 6.74, distance: 64
        ),
        .orange: PinnedPair(
            dominantHue: 31.2, targetHue: 211.2,
            normalHex: "#58A8FF", normalContrast: 7.68,
            editHex: "#427EBF", editContrast: 4.51, distance: 64
        ),
        .green: PinnedPair(
            dominantHue: 165.5, targetHue: 345.5,
            normalHex: "#FF94AE", normalContrast: 8.46,
            editHex: "#BF6F82", editContrast: 4.87, distance: 64
        ),
        .yellow: PinnedPair(
            dominantHue: 206.4, targetHue: 26.4,
            normalHex: "#FFB479", normalContrast: 10.39,
            editHex: "#BF875B", editContrast: 5.89, distance: 64
        ),
        .violetNoir: PinnedPair(
            dominantHue: 215.7, targetHue: 35.7,
            normalHex: "#FFBE60", normalContrast: 11.34,
            editHex: "#BF8F48", editContrast: 6.42, distance: 64
        ),
        .arcticBlue: PinnedPair(
            dominantHue: 32.9, targetHue: 212.9,
            normalHex: "#113D73", normalContrast: 9.3,
            editHex: "#1C66BF", editContrast: 4.87, distance: 76
        ),
        .rosePaper: PinnedPair(
            dominantHue: 28.0, targetHue: 208.0,
            normalHex: "#154066", normalContrast: 9.21,
            editHex: "#2268A6", editContrast: 5.01, distance: 64
        ),
        .sageStudio: PinnedPair(
            dominantHue: 71.1, targetHue: 251.1,
            normalHex: "#4529BF", normalContrast: 7.77,
            editHex: "#5C37FF", editContrast: 5.24, distance: 64
        ),
        .warmSand: PinnedPair(
            dominantHue: 49.9, targetHue: 229.9,
            normalHex: "#2E3A73", normalContrast: 9.16,
            editHex: "#4D60BF", editContrast: 4.82, distance: 76
        ),
        .lavenderFog: PinnedPair(
            dominantHue: 53.1, targetHue: 233.1,
            normalHex: "#353F8C", normalContrast: 8.05,
            editHex: "#4C5BCC", editContrast: 4.91, distance: 64
        ),
        // The six split palettes put the transport pill on the TOUCH island,
        // which is the opposite polarity from their editor — so their pair is
        // measured against that island, not against the editor they tint.
        .auroraContrast: PinnedPair(
            dominantHue: 52.5, targetHue: 232.5,
            normalHex: "#ACB7FF", normalContrast: 8.46,
            editHex: "#8189BF", editContrast: 4.83, distance: 64
        ),
        .fluorescentSplit: PinnedPair(
            dominantHue: 82.2, targetHue: 262.2,
            normalHex: "#C6A4FF", normalContrast: 8.36,
            editHex: "#947BBF", editContrast: 4.81, distance: 64
        ),
        .neonSplit: PinnedPair(
            dominantHue: 255.9, targetHue: 75.9,
            normalHex: "#CEFF47", normalContrast: 15.87,
            editHex: "#9BBF35", editContrast: 8.72, distance: 64
        ),
        .monoContrast: PinnedPair(
            dominantHue: 220.9, targetHue: 40.9,
            normalHex: "#4C3A13", normalContrast: 9.93,
            editHex: "#8C6B23", editContrast: 4.5, distance: 64
        ),
        .cobaltSplit: PinnedPair(
            dominantHue: 226.0, targetHue: 46.0,
            normalHex: "#332B12", normalContrast: 12.23,
            editHex: "#736129", editContrast: 5.27, distance: 64
        ),
        .watercolorSplit: PinnedPair(
            dominantHue: 209.4, targetHue: 29.4,
            normalHex: "#402F1E", normalContrast: 10.93,
            editHex: "#805D3D", editContrast: 5.06, distance: 64
        ),
        // Clamped: 37.7 + 180 = 217.7 is deep in the blue half, which this
        // theme's eye-strain contract forbids outright, so the target is pulled
        // back to the warm arc's far end.
        .amberShieldLight: PinnedPair(
            dominantHue: 37.7, targetHue: 90.0,
            normalHex: "#374C21", normalContrast: 7.27,
            editHex: "#658C3D", editContrast: 3.0, distance: 64
        ),
        .amberShieldDark: PinnedPair(
            dominantHue: 23.5, targetHue: 90.0,
            normalHex: "#B6FF6C", normalContrast: 13.77,
            editHex: "#88BF51", editContrast: 7.57, distance: 64
        )
    ]

    @Test func everyThemeResolvesItsOwnPinnedPair() throws {
        #expect(Self.pinnedTable.count == EditorAccentTheme.allCases.count)

        for theme in EditorAccentTheme.allCases {
            let pinned = try #require(Self.pinnedTable[theme], "\(theme.rawValue) is unpinned")
            let palette = Self.palette(theme)
            let selection = EditorPencilInkPolicy.selection(for: theme)

            let dominant = try #require(
                EditorPencilInkPolicy.dominantToneHue(of: palette),
                "\(theme.rawValue) reports no tone to complement"
            )
            #expect(
                abs(dominant - pinned.dominantHue) < 0.05,
                "\(theme.rawValue) dominant tone is \(dominant)deg"
            )
            let target = EditorPencilInkPolicy.complementTargetHue(
                forDominant: dominant,
                theme: theme
            )
            #expect(
                abs(target - pinned.targetHue) < 0.05,
                "\(theme.rawValue) complement target is \(target)deg"
            )

            #expect(selection.normalHex == pinned.normalHex, "\(theme.rawValue) normal hex")
            #expect(selection.normalContrast == pinned.normalContrast, "\(theme.rawValue) normal contrast")
            #expect(selection.editHex == pinned.editHex, "\(theme.rawValue) edit hex")
            #expect(selection.editContrast == pinned.editContrast, "\(theme.rawValue) edit contrast")
            #expect(selection.inkChannelDistance == pinned.distance, "\(theme.rawValue) ink distance")
            #expect(!selection.usedFallback, "\(theme.rawValue) fell back to its accent pair")

            // Every shipped theme answers the 08-05 rule; none has decayed back
            // to the superseded frequency ranking.
            #expect(
                selection.source == .complementarySynthetic,
                "\(theme.rawValue) resolved through \(selection.source.rawValue)"
            )
            #expect(selection.normalRole == "complementarySynthetic")
            #expect(selection.editRole == "complementarySynthetic")
            #expect(selection.normalUsageCount == 0)
            #expect(selection.editUsageCount == 0)
        }
    }

    // MARK: - The owner's sentence, as a measurement

    /// Owner (2026-08-05): "전체가 파랑 톤이면 파랑색 들어 갔는데 보색으로 넣어."
    ///
    /// This is the whole instruction: no theme may ink its pencil in its own
    /// tone family. It is deliberately expressed against the DOMINANT TONE
    /// rather than against the pinned hexes, so it keeps failing for the
    /// owner's reason even after a palette retune moves every hex above.
    ///
    /// The two `LowBlueChromeContract` themes are held to a different number,
    /// and the difference is the point rather than an exemption: their contract
    /// owns only 90 degrees of wheel, so an amber-toned palette CANNOT put an
    /// ink 90 degrees away without shipping the blue that contract exists to
    /// forbid. They are required instead to reach the far end of the arc — the
    /// most complementary hue that stays legal — which measures 52 and 67
    /// degrees off their tone. Still nowhere near their own family.
    @Test func noThemeInksItsPencilInItsOwnToneFamily() throws {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let dominant = try #require(EditorPencilInkPolicy.dominantToneHue(of: palette))
            let isClamped = LowBlueChromeContract.themes.contains(theme)
            // What the clamp leaves reachable, computed rather than assumed.
            let reachable = EditorPencilInkPolicy.hueDistanceDegrees(
                EditorPencilInkPolicy.complementTargetHue(forDominant: dominant, theme: theme),
                dominant
            )
            let required = isClamped ? reachable - 1 : 90

            if isClamped {
                #expect(reachable < 90, "\(theme.rawValue) did not actually need the clamp")
                #expect(reachable >= 45, "\(theme.rawValue) can only reach \(reachable)deg")
            } else {
                #expect(reachable >= 179, "\(theme.rawValue) target is not the true complement")
            }

            for (mode, ink) in [
                ("normal", palette.pencilNormalInk),
                ("edit", palette.pencilEditInk)
            ] {
                let components = EditorPencilInkPolicy.components(ink)
                let hue = try #require(
                    EditorPencilInkPolicy.hueDegrees(components),
                    "\(theme.rawValue) \(mode) ink is a grey and cannot be a complement"
                )
                let separation = EditorPencilInkPolicy.hueDistanceDegrees(hue, dominant)
                #expect(
                    separation >= required,
                    "\(theme.rawValue) \(mode) ink sits \(separation)deg from its own \(dominant)deg tone, needed \(required)deg"
                )
                #expect(
                    EditorPencilInkPolicy.chroma(components)
                        >= EditorPencilInkPolicy.minimumInkChroma,
                    "\(theme.rawValue) \(mode) ink has no hue to be complementary with"
                )
            }
        }
    }

    /// The reported regression, kept as its own named case: on the themes whose
    /// surfaces measure blue, the pencil must not be blue.
    @Test func blueTonedThemesDoNotGetABluePencil() throws {
        let blueToned = try EditorAccentTheme.allCases.filter { theme in
            guard let dominant = EditorPencilInkPolicy
                .dominantToneHue(of: Self.palette(theme)) else { return false }
            return dominant >= 180 && dominant <= 260
        }
        // blue, yellow (Sky Blue), violetNoir, neonSplit, monoContrast,
        // cobaltSplit, watercolorSplit.
        #expect(blueToned.count == 7, "blue-toned set moved: \(blueToned.map(\.rawValue))")

        for theme in blueToned {
            let palette = Self.palette(theme)
            for (mode, ink) in [
                ("normal", palette.pencilNormalInk),
                ("edit", palette.pencilEditInk)
            ] {
                let hue = try #require(
                    EditorPencilInkPolicy.hueDegrees(EditorPencilInkPolicy.components(ink))
                )
                #expect(
                    !(hue >= 180 && hue <= 260),
                    "\(theme.rawValue) \(mode) pencil is still blue at \(hue)deg"
                )
            }
        }
    }

    /// Rule 3's clamp. The complement of amber is blue, and blue is exactly
    /// what these two palettes exist to avoid, so the target stops at the arc.
    @Test func lowBlueThemesClampTheComplementIntoTheWarmArc() throws {
        for theme in LowBlueChromeContract.themes {
            let palette = Self.palette(theme)
            let dominant = try #require(EditorPencilInkPolicy.dominantToneHue(of: palette))
            let unclamped = (dominant + 180).truncatingRemainder(dividingBy: 360)
            #expect(unclamped > 90, "\(theme.rawValue) never needed the clamp")

            let target = EditorPencilInkPolicy.complementTargetHue(
                forDominant: dominant,
                theme: theme
            )
            #expect(target == 90, "\(theme.rawValue) clamped to \(target)deg")

            // And an unclamped theme is left alone.
            let free = EditorPencilInkPolicy.complementTargetHue(
                forDominant: dominant,
                theme: .blue
            )
            #expect(abs(free - unclamped) < 0.0001)
        }
    }

    /// The signal colors stay signals. Without this, three light themes
    /// resolved to the identical `#004ABD` + `#40699E` — one theme's chapter
    /// marker and waveform, issued as three themes' pencils.
    @Test func noPencilInkBorrowsAReservedSignalColor() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            var reserved: [String: String] = [:]
            for role in EditorPencilInkPolicy.roleColors(of: palette)
            where EditorPencilInkPolicy.reservedSignalRoleNames.contains(role.role) {
                reserved[EditorPencilInkPolicy.components(role.color).hexString] = role.role
            }
            #expect(!reserved.isEmpty, "\(theme.rawValue) resolved no reserved colors at all")

            let selection = EditorPencilInkPolicy.selection(for: theme)
            #expect(
                reserved[selection.normalHex] == nil,
                "\(theme.rawValue) normal ink IS \(reserved[selection.normalHex] ?? "")"
            )
            #expect(
                reserved[selection.editHex] == nil,
                "\(theme.rawValue) edit ink IS \(reserved[selection.editHex] ?? "")"
            )
        }
    }

    /// Eighteen own pairs, not three group pairs: the owner asked for one pair
    /// per theme, so no two themes may share both inks.
    @Test func allEighteenThemesGetTheirOwnPairAcrossLightDarkAndSplitGroups() {
        var seen: Set<String> = []
        for theme in EditorAccentTheme.allCases {
            let selection = EditorPencilInkPolicy.selection(for: theme)
            let key = selection.normalHex + selection.editHex
            #expect(seen.insert(key).inserted, "\(theme.rawValue) reuses another theme's pair")
        }
        #expect(EditorAccentTheme.lightThemes.count == 6)
        #expect(EditorAccentTheme.darkThemes.count == 6)
        #expect(EditorAccentTheme.splitThemes.count == 6)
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

    /// A synthesized pair is ONE hue at two brightnesses — the two modes read as
    /// the same color light and dark, not as two unrelated colors — and the
    /// distinctness floor is what forces them apart far enough to tell.
    @Test func bothInksSitOnTheComplementHueAtTwoBrightnesses() throws {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let pinned = try #require(Self.pinnedTable[theme])
            let normal = EditorPencilInkPolicy.components(palette.pencilNormalInk)
            let edit = EditorPencilInkPolicy.components(palette.pencilEditInk)

            let normalHue = try #require(EditorPencilInkPolicy.hueDegrees(normal))
            let editHue = try #require(EditorPencilInkPolicy.hueDegrees(edit))

            // Both land on the target the tone produced, within the rounding of
            // one 8-bit step.
            for (mode, hue) in [("normal", normalHue), ("edit", editHue)] {
                #expect(
                    EditorPencilInkPolicy.hueDistanceDegrees(hue, pinned.targetHue) < 2,
                    "\(theme.rawValue) \(mode) ink is \(hue)deg, target \(pinned.targetHue)deg"
                )
            }
            #expect(EditorPencilInkPolicy.hueDistanceDegrees(normalHue, editHue) < 2)

            // Same hue, different brightness, far enough apart to distinguish.
            #expect(
                EditorPencilInkPolicy.relativeLuminance(normal)
                    != EditorPencilInkPolicy.relativeLuminance(edit)
            )
            #expect(
                EditorPencilInkPolicy.channelDistance(normal, edit)
                    >= EditorPencilInkPolicy.minimumInkChannelDistance
            )
        }
    }

    /// The palette half of rule 4: when a theme DOES carry an unreserved color
    /// inside the complementary band, it is used instead of a synthesized one.
    /// No shipped palette does, so the branch is exercised through the pure
    /// selector rather than by inventing a sixteenth theme.
    @Test func complementaryBandPrefersAPaletteColorWhenItHasOne() {
        let surface = Color(red: 0.10, green: 0.10, blue: 0.12)

        func candidate(
            _ role: String,
            _ color: Color,
            usage: Int,
            index: Int
        ) -> EditorPencilInkPolicy.Candidate {
            EditorPencilInkPolicy.Candidate(
                role: role,
                color: color,
                components: EditorPencilInkPolicy.components(color),
                usageCount: usage,
                declarationIndex: index
            )
        }

        // Two amber-family colors, as a band filtered around ~40 degrees would
        // have produced them, ordered the way rule 4 orders: rarity first.
        let band = [
            candidate("rareAmber", Color(red: 1.0, green: 0.82, blue: 0.34), usage: 1, index: 7),
            candidate("commonAmber", Color(red: 0.60, green: 0.49, blue: 0.20), usage: 4, index: 2)
        ]
        let picked = EditorPencilInkPolicy.select(
            from: band,
            on: surface,
            fallback: (Color.red, Color.green),
            source: .complementaryPalette
        )

        #expect(!picked.usedFallback)
        #expect(picked.source == .complementaryPalette)
        #expect(picked.normalRole == "rareAmber")
        #expect(picked.editRole == "commonAmber")
        #expect(picked.normalUsageCount == 1)
        #expect(picked.editUsageCount == 4)
        #expect(
            picked.inkChannelDistance >= EditorPencilInkPolicy.minimumInkChannelDistance
        )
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
        #expect(EditorPencilInkPolicy.selectionByTheme.count == 18)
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
        // Every branch — palette pick, synthesis and the frequency fallback —
        // scores against the one surface resolved here.
        #expect(compute.contains("let surface = palette.controlIslandBackground"))
        #expect(!compute.contains("on: palette.panelBackground"))
        #expect(!compute.contains("on: palette.bottomMenuBackground"))
    }

    // MARK: - Owner 10-step items 7+8: `editor_theme_ink_resolved`

    /// The owner can see WHICH theme was applied in `editor_settings_updated`,
    /// but not what the pencil rules resolved for it. One row carries the whole
    /// resolution: dominant tone, which rule won, and both inks.
    @Test func themeInkRowCarriesTheWholeResolution() {
        #expect(EditorThemeInkDiagnostics.eventName == "editor_theme_ink_resolved")
        for theme in EditorAccentTheme.allCases {
            let fields = EditorThemeInkDiagnostics.fields(
                theme: theme,
                whiteModeEnabled: theme.prefersLightAppearance
            )
            let selection = EditorPencilInkPolicy.selection(for: theme)
            #expect(fields["accent_theme"] == .string(theme.rawValue))
            #expect(fields["normal_ink_hex"] == .string(selection.normalHex))
            #expect(fields["edit_ink_hex"] == .string(selection.editHex))
            #expect(fields["normal_ink_role"] == .string(selection.normalRole))
            #expect(fields["edit_ink_role"] == .string(selection.editRole))
            #expect(fields["ink_selection_source"] == .string(selection.source.rawValue))
            #expect(fields["ink_channel_distance"] == .int(selection.inkChannelDistance))
            #expect(fields["ink_used_fallback"] == .bool(selection.usedFallback))

            let dominant = EditorPencilInkPolicy.dominantToneHue(of: Self.palette(theme))
            #expect(fields["dominant_hue_present"] == .bool(dominant != nil))
            if let dominant {
                #expect(
                    fields["dominant_hue_degrees"]
                        == .double((dominant * 100).rounded() / 100)
                )
            } else {
                #expect(fields["dominant_hue_degrees"] == .double(-1))
            }
        }
    }

    /// `editorInterfaceSettings` publishes for every unrelated setting too, so
    /// the writer — not the call site — has to guarantee one row per real
    /// theme / white-mode change.
    @Test func themeInkRowIsEmittedOnlyWhenTheThemeActuallyChanges() {
        let diagnostics = EditorThemeInkDiagnostics()
        for _ in 0..<60 {
            diagnostics.recordThemeApplied(theme: .blue, whiteModeEnabled: false)
        }
        #expect(diagnostics.loggedRecordCount == 1)

        for theme in EditorAccentTheme.allCases where theme != .blue {
            diagnostics.recordThemeApplied(
                theme: theme,
                whiteModeEnabled: theme.prefersLightAppearance
            )
        }
        #expect(diagnostics.loggedRecordCount == EditorAccentTheme.allCases.count)
    }

    /// Both entry points report: the initializer's own assignment does not run
    /// `didSet`, so the launch theme would otherwise never appear in the log.
    @Test func bothThemeApplyPointsReportTheResolution() throws {
        let model = try Self.sourceFile("Taption/UI/Release/ContentViewModel.swift")

        #expect(
            model.components(
                separatedBy: "EditorThemeInkDiagnostics.shared.recordThemeApplied("
            ).count == 3,
            "the initializer and the didSet must both report"
        )
        #expect(
            model.contains("EditorAccentThemeRuntime.currentTheme = editorInterfaceSettings.accentTheme")
        )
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
