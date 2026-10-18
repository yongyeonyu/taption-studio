import Foundation
import Testing
@testable import Taption

@MainActor
struct HelpGuideManifestTests {

    // MARK: Fixtures

    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // Help
        .deletingLastPathComponent() // Core
        .deletingLastPathComponent() // TaptionTests
        .deletingLastPathComponent() // ios

    private static var sourceManifestURL: URL {
        repositoryRoot.appendingPathComponent("Taption/Resources/HelpGuide/help_guide_manifest.json")
    }

    private func bundledManifest() throws -> HelpGuideManifest {
        try #require(HelpGuideManifestLoader.bundled)
    }

    private func sourceManifest() throws -> HelpGuideManifest {
        try HelpGuideManifestLoader.decode(Data(contentsOf: Self.sourceManifestURL))
    }

    private func makeManifest(
        chapters: [String] = ["a", "b", "c"],
        steps: [HelpGuideStep]
    ) -> HelpGuideManifest {
        HelpGuideManifest(
            schemaVersion: HelpGuideManifest.supportedSchemaVersion,
            chapters: chapters.map { HelpGuideChapter(id: $0, titleKey: "help.guidebook.chapter.\($0).title") },
            steps: steps
        )
    }

    private func step(
        _ id: String,
        _ chapter: String,
        availability: HelpGuideAvailability = .public
    ) -> HelpGuideStep {
        HelpGuideStep(id: id, chapterID: chapter, availability: availability)
    }

    // MARK: Decode

    @Test func bundledManifestDecodesAndMatchesTheSourceFile() throws {
        let bundled = try bundledManifest()
        let source = try sourceManifest()
        #expect(bundled == source)
        #expect(bundled.schemaVersion == HelpGuideManifest.supportedSchemaVersion)
        #expect(bundled.chapters.count == 12)
        #expect(bundled.steps.count == 90)
        #expect(bundled.validationIssues().isEmpty)
    }

    @Test func missingBundleResourceFailsInsteadOfCrashing() {
        let empty = Bundle(for: HelpGuideManifestTestsAnchor.self)
        // The test bundle does not carry the guide resource folder.
        if HelpGuideManifestLoader.resourceURL(in: empty) == nil {
            #expect(HelpGuideManifestLoader.load(bundle: empty) == .failure(.resourceMissing))
        }
    }

    @Test func malformedAndInvalidManifestsAreRejected() {
        #expect(throws: HelpGuideManifestError.self) {
            _ = try HelpGuideManifestLoader.decode(Data("{".utf8))
        }
        let duplicate = makeManifest(steps: [step("x", "a"), step("x", "a")])
        let data = try? JSONEncoder().encode(duplicate)
        #expect(data != nil)
        #expect(throws: HelpGuideManifestError.self) {
            _ = try HelpGuideManifestLoader.decode(data ?? Data())
        }
    }

    @Test func validationFlagsUnknownChapterAndBadCallouts() {
        let badCallouts = HelpGuideStep(
            id: "s",
            chapterID: "nope",
            callouts: [
                HelpGuideCallout(number: 2, x: 0.5, y: 0.5, labelKey: "k"),
                HelpGuideCallout(number: 1, x: 1.4, y: 0.5, labelKey: "k")
            ]
        )
        let issues = makeManifest(steps: [badCallouts]).validationIssues()
        #expect(issues.contains { $0.contains("unknown chapter") })
        #expect(issues.contains { $0.contains("1...n") })
        #expect(issues.contains { $0.contains("outside 0...1") })
    }

    @Test func metricValuesDecodeIntegersAndStringsOnly() throws {
        let json = #"{"a":150,"b":"text"}"#
        let decoded = try JSONDecoder().decode([String: HelpGuideMetricValue].self, from: Data(json.utf8))
        #expect(decoded["a"] == .int(150))
        #expect(decoded["b"] == .string("text"))
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode([String: HelpGuideMetricValue].self, from: Data(#"{"a":true}"#.utf8))
        }
    }

    // MARK: Skeleton and pilot content

    @Test func skeletonCoversEveryH0StepAndChapterInOrder() throws {
        let manifest = try bundledManifest()
        let ids = manifest.steps.map(\.id)
        #expect(Set(ids).count == 90)
        let order = Dictionary(uniqueKeysWithValues: manifest.chapters.enumerated().map { ($1.id, $0) })
        let chapterIndexes = manifest.steps.compactMap { order[$0.chapterID] }
        #expect(chapterIndexes.count == 90)
        #expect(chapterIndexes == chapterIndexes.sorted())
        // Every chapter has at least one step.
        #expect(Set(manifest.steps.map(\.chapterID)) == Set(manifest.chapters.map(\.id)))
        #expect(manifest.steps.filter { $0.availability == .beta }.map(\.id) == ["guide-11-09-voice-script-nav"])
    }

    @Test func chapterSixPilotIsFullyAuthored() throws {
        let manifest = try bundledManifest()
        let pilot = manifest.steps.filter { $0.chapterID == "ch06-keyboard" }
        #expect(pilot.count == 14)
        for step in pilot {
            #expect(!step.callouts.isEmpty, "\(step.id) has callouts")
            #expect(!step.changeChipSpecs.isEmpty, "\(step.id) has chip specs")
            // Captured steps carry both pictures; the rest still carry none.
            let hasImages = step.beforeImage != nil && step.afterImage != nil
            #expect(hasImages == (step.captureStatus == .captured), "\(step.id) images follow its status")
            #expect(!HelpGuideChangeChipBuilder.chips(for: step).isEmpty, "\(step.id) yields chips")
        }
    }

    // MARK: Navigation

    @Test func navigationHasOneLinearOrderWithPreviousAndNext() throws {
        let manifest = try bundledManifest()
        let navigation = HelpGuideNavigation(manifest: manifest)
        let ids = navigation.steps.map(\.id)
        #expect(ids == manifest.steps.map(\.id))
        #expect(navigation.previousStepID(of: ids[0]) == nil)
        #expect(navigation.nextStepID(of: ids[ids.count - 1]) == nil)

        var walked: [String] = [ids[0]]
        while let next = navigation.nextStepID(of: walked[walked.count - 1]) { walked.append(next) }
        #expect(walked == ids)
        for id in ids.dropFirst() {
            let previous = try #require(navigation.previousStepID(of: id))
            #expect(navigation.nextStepID(of: previous) == id)
        }
        #expect(navigation.nextStepID(of: "missing") == nil)
        #expect(navigation.resolvedStepID("missing") == ids[0])
    }

    @Test func nextCrossesChapterBoundariesAndProgressCountsTheWholeBook() throws {
        let navigation = HelpGuideNavigation(manifest: try bundledManifest())
        #expect(navigation.nextStepID(of: "guide-01-05-preview-size-info") == "guide-02-01-zoom-buttons")
        let progress = try #require(navigation.progress(of: "guide-02-01-zoom-buttons"))
        #expect(progress == HelpGuideProgress(position: 6, total: 90))
        #expect(abs(progress.fraction - 6.0 / 90.0) < 1e-9)
        let chapter = try #require(navigation.chapterProgress(of: "guide-06-03-step-frame"))
        #expect(chapter == HelpGuideProgress(position: 3, total: 14))
        #expect(navigation.sections.count == 12)
    }

    @Test func publicOnlyFilterDropsBetaStepsAndEmptyChapters() throws {
        let manifest = try bundledManifest()
        let all = HelpGuideNavigation(manifest: manifest, filter: .all)
        let publicOnly = HelpGuideNavigation(manifest: manifest, filter: .publicOnly)
        #expect(all.steps.count == 90)
        #expect(publicOnly.steps.count == 89)
        #expect(publicOnly.step(id: "guide-11-09-voice-script-nav") == nil)
        #expect(publicOnly.progress(of: "guide-12-01-settings")?.total == 89)
        // The neighbours of the hidden step become adjacent.
        #expect(publicOnly.nextStepID(of: "guide-11-08-script-record") == "guide-11-10-noise-filter")

        let synthetic = makeManifest(steps: [
            step("a1", "a"), step("b1", "b", availability: .beta), step("c1", "c")
        ])
        let filtered = HelpGuideNavigation(manifest: synthetic, filter: .publicOnly)
        #expect(filtered.sections.map(\.id) == ["a", "c"])
        #expect(filtered.steps.map(\.id) == ["a1", "c1"])
        #expect(HelpGuideNavigation(manifest: synthetic, filter: .all).steps.map(\.id) == ["a1", "b1", "c1"])
    }

    // MARK: Change chips

    private func chipStep(
        before: [String: HelpGuideMetricValue],
        after: [String: HelpGuideMetricValue],
        specs: [HelpGuideChangeChipSpec]
    ) -> HelpGuideStep {
        HelpGuideStep(
            id: "chip",
            chapterID: "a",
            metrics: HelpGuideStepMetrics(before: before, after: after),
            changeChipSpecs: specs
        )
    }

    @Test func chipBuilderDerivesDirectionAndSkipsUnchangedOrUncaptured() {
        let step = chipStep(
            before: ["playheadFrame": .int(150), "subtitleCount": .int(4), "undoDepth": .int(2), "same": .int(1)],
            after: ["playheadFrame": .int(151), "subtitleCount": .int(3), "undoDepth": .int(2), "same": .int(1)],
            specs: [
                .init(metric: "playheadFrame"),
                .init(metric: "subtitleCount"),
                .init(metric: "undoDepth"),
                .init(metric: "same", showsWhenUnchanged: true),
                .init(metric: "notCaptured")
            ]
        )
        let chips = HelpGuideChangeChipBuilder.chips(for: step)
        #expect(chips.map(\.metric) == ["playheadFrame", "subtitleCount", "same"])
        #expect(chips[0].direction == .increased)
        #expect(chips[1].direction == .decreased)
        #expect(chips[2].direction == .unchanged)
        #expect(chips[0].before == .int(150) && chips[0].after == .int(151))
        #expect(chips[0].labelKey == "help.guidebook.metric.playheadFrame")
    }

    @Test func chipWithoutBeforeValueIsASetChip() {
        let step = chipStep(before: [:], after: ["editMode": .string("text")], specs: [.init(metric: "editMode")])
        let chip = HelpGuideChangeChipBuilder.chips(for: step).first
        #expect(chip?.before == nil)
        #expect(chip?.direction == .changed)
        #expect(chip?.format == .text)
    }

    @Test func chipTextUsesLocalizedTemplatesLabelsAndValues() throws {
        let english = HelpGuideCopy(localization: .english)
        let korean = HelpGuideCopy(localization: AppUILocalization(language: .korean))
        let step = chipStep(
            before: ["playheadFrame": .int(150), "popupOpen": .int(0), "subtitleText": .string("a b")],
            after: ["playheadFrame": .int(151), "popupOpen": .int(1), "subtitleText": .string("a\nb")],
            specs: [.init(metric: "playheadFrame"), .init(metric: "popupOpen", format: .flag), .init(metric: "subtitleText")]
        )
        let chips = HelpGuideChangeChipBuilder.chips(for: step)
        #expect(chips[0].text(localize: english.localize) == "Playhead frame 150 → 151")
        #expect(chips[0].accessibilityText(localize: english.localize) == "Playhead frame: before 150, after 151")
        #expect(chips[1].text(localize: english.localize) == "Popup Off → On")
        #expect(chips[2].text(localize: english.localize) == "Subtitle text a b → a\u{21B5}b")
        #expect(chips[0].text(localize: korean.localize) == "플레이헤드 프레임 150 → 151")
        #expect(chips[1].text(localize: korean.localize) == "팝업 꺼짐 → 켜짐")
    }

    @Test func chipTextDegradesToBareValuesWhenCopyIsMissing() {
        let chip = HelpGuideChangeChip(
            metric: "x", labelKey: "missing.label",
            before: .int(1), after: .int(2), format: .number, direction: .increased
        )
        #expect(chip.text(localize: { _ in nil }) == "x 1 2")
    }

    // MARK: Tokens

    @Test func tokenResolverReplacesAppNameAndSupportEmailAtDisplayTime() {
        let text = "Open {appName}. Write to {supportEmail}. {appName} again."
        #expect(
            HelpGuideTokenResolver.resolve(text)
                == "Open FINALiER. Write to builday365@gmail.com. FINALiER again."
        )
        #expect(HelpGuideTokens.appName == "FINALiER")
        #expect(HelpGuideTokenResolver.resolve("no tokens") == "no tokens")
        #expect(HelpGuideTokenResolver.resolve("{appName}", tokens: ["{appName}": "Test"]) == "Test")
    }

    @Test func tokenResolverLeavesUnknownTokensVisibleAndReportsThem() {
        #expect(HelpGuideTokenResolver.resolve("{unknown} {appName}") == "{unknown} FINALiER")
        #expect(HelpGuideTokenResolver.unresolvedTokens(in: "{unknown} {appName} {other}") == ["{unknown}", "{other}"])
        #expect(HelpGuideTokenResolver.unresolvedTokens(in: "{appName}").isEmpty)
    }

    @Test func supportEmailMatchesThePrivacyPolicyCopy() throws {
        let policy = HelpContent.topics
            .first { $0.id == "help-privacy-policy" }
            .map { $0.slides.map(\.description).joined(separator: " ") } ?? ""
        #expect(policy.contains(HelpGuideTokens.supportEmail))
    }

    // MARK: Key caps

    @Test func keyCapParserSplitsCatalogDisplayStrings() {
        #expect(HelpGuideKeyCapParser.alternatives(from: "Space") == [["Space"]])
        #expect(HelpGuideKeyCapParser.alternatives(from: "⌃+← / ⌘+←") == [["⌃", "←"], ["⌘", "←"]])
        #expect(HelpGuideKeyCapParser.alternatives(from: "Esc+← / Esc+→") == [["Esc", "←"], ["Esc", "→"]])
        #expect(HelpGuideKeyCapParser.alternatives(from: "⇧+⌘+Z / ⌘+Y") == [["⇧", "⌘", "Z"], ["⌘", "Y"]])
        #expect(HelpGuideKeyCapParser.alternatives(from: "←") == [["←"]])
    }

    // MARK: Catalog cross-references

    @Test func everyShortcutIDInTheManifestExistsInTheKeyboardCatalog() throws {
        let manifest = try bundledManifest()
        let catalogIDs = Set(KeyboardShortcutCatalog.shortcuts.map(\.id))
        let helpIDs = Set(KeyboardShortcutCatalog.helpSections().flatMap(\.entries).map(\.id))
        for step in manifest.steps {
            for id in step.shortcutIDs {
                #expect(catalogIDs.contains(id), "\(step.id): unknown shortcut \(id)")
                #expect(helpIDs.contains(id), "\(step.id): \(id) missing from help sections")
            }
        }
        // Shortcut steps must say which shortcuts they teach.
        for step in manifest.steps where step.actionKind == .shortcut {
            #expect(!step.shortcutIDs.isEmpty, "\(step.id) is a shortcut step without shortcutIDs")
        }
    }

    @Test func everyLocalizationKeyTheChapterSixPilotReferencesIsAuthoredInEnglishAndKorean() throws {
        let manifest = try bundledManifest()
        var keys: Set<String> = []
        for chapter in manifest.chapters { keys.insert(chapter.titleKey) }
        for step in manifest.steps { keys.insert(step.titleKey) }
        for step in manifest.steps where step.chapterID == "ch06-keyboard" {
            keys.formUnion([step.goalKey, step.bodyKey])
            keys.formUnion(step.callouts.map(\.labelKey))
            keys.formUnion(step.changeChipSpecs.map(\.resolvedLabelKey))
            for spec in step.changeChipSpecs where spec.format == .flag {
                keys.formUnion([HelpGuideChangeChip.flagOnKey, HelpGuideChangeChip.flagOffKey])
            }
            for spec in step.changeChipSpecs {
                if case .string(let value)? = step.metrics.after[spec.metric] {
                    // Enumerated values may carry copy; free text does not.
                    let key = HelpGuideChangeChip.valueKey(metric: spec.metric, value: value)
                    if AppLanguageCatalog.entry(key: key, source: "") != nil { keys.insert(key) }
                }
            }
        }
        keys.formUnion([
            HelpGuideChangeChip.changeTemplateKey, HelpGuideChangeChip.setTemplateKey,
            HelpGuideChangeChip.unchangedTemplateKey, HelpGuideChangeChip.changeAccessibilityTemplateKey,
            HelpGuideChangeChip.setAccessibilityTemplateKey, HelpGuideChangeChip.unchangedAccessibilityTemplateKey
        ])
        keys.insert("help.guidebook.header.subtitle")
        keys.formUnion(HelpGuideActionKind.allKindsWithLabels.map { "help.guidebook.action.\($0.rawValue)" })

        for key in keys.sorted() {
            let entry = AppLanguageCatalog.entry(key: key, source: "")
            #expect(entry != nil, "missing catalog entry \(key)")
            #expect(entry?.authoredText(for: .english) != nil, "missing English for \(key)")
            #expect(entry?.authoredText(for: .korean) != nil, "missing Korean for \(key)")
        }
    }

    @Test func everyGuidebookKeyLiteralInTheViewerSourcesIsInTheCatalog() throws {
        let directories = [
            Self.repositoryRoot.appendingPathComponent("Taption/Core/Common/Help"),
            Self.repositoryRoot.appendingPathComponent("Taption/UI/Release/Components/Help")
        ]
        let pattern = try NSRegularExpression(pattern: #""(help\.guidebook\.[A-Za-z0-9_.-]+)""#)
        var found: Set<String> = []
        for directory in directories {
            let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
                .filter { $0.hasPrefix("HelpGuide") && $0.hasSuffix(".swift") }
            for file in files {
                let text = try String(contentsOf: directory.appendingPathComponent(file), encoding: .utf8)
                let range = NSRange(text.startIndex..., in: text)
                for match in pattern.matches(in: text, range: range) {
                    if let keyRange = Range(match.range(at: 1), in: text) {
                        found.insert(String(text[keyRange]))
                    }
                }
            }
        }
        #expect(found.count >= 15, "the scan must find the viewer's chrome keys")
        for key in found.sorted() {
            // Keys ending in "." are prefixes completed by interpolation.
            guard !key.hasSuffix(".") else { continue }
            #expect(AppLanguageCatalog.entry(key: key, source: "") != nil, "viewer key not in catalog: \(key)")
        }
    }

    @Test func guideCopyUsesApprovedPlayheadTermAndKnownTokensOnly() throws {
        let allowedTokens: Set<String> = [
            "{appName}", "{supportEmail}", "{label}", "{before}", "{after}",
            "{position}", "{total}", "{title}", "{number}"
        ]
        let path = Self.repositoryRoot
            .deletingLastPathComponent()
            .appendingPathComponent("Language/screens/help_guide.json")
        let data = try Data(contentsOf: path)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try #require(object["entries"] as? [[String: Any]])
        #expect(entries.count > 100)
        for entry in entries {
            let variable = entry["variable"] as? String ?? "?"
            for field in ["eng", "kor"] {
                let value = entry[field] as? String ?? ""
                #expect(!value.isEmpty, "\(variable).\(field) empty")
                for token in HelpGuideTokenResolver.unresolvedTokens(in: value, tokens: [:]) {
                    #expect(allowedTokens.contains(token), "\(variable).\(field) has unknown token \(token)")
                }
            }
            let kor = entry["kor"] as? String ?? ""
            #expect(!kor.contains("핸들"), "\(variable) uses 핸들")
            #expect(!kor.contains("콩"), "\(variable) uses 콩")
            #expect(entry["source"] as? String != nil)
        }
    }

    @Test func helpScreenFallsBackToLegacyLayoutWhenTheGuideManifestIsMissing() {
        // The view must construct without a manifest (legacy tutorial fallback)
        // and with the bundled one.
        _ = HelpScreenView(guideManifest: nil, onClose: {})
        _ = HelpScreenView(onClose: {})
    }
}

private final class HelpGuideManifestTestsAnchor {}

extension HelpGuideActionKind {
    /// Action kinds that show a label in the action row (`.none` shows none).
    static var allKindsWithLabels: [HelpGuideActionKind] { [.tap, .menu, .gesture, .shortcut] }
}
