import Foundation
import Testing
@testable import Taption

/// The ship gate refuses an unfinished guide in the public channel. Every rule
/// has a negative control: the same step with exactly one thing broken must
/// produce exactly that violation.
struct HelpGuideShipGateTests {
    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // Help
        .deletingLastPathComponent() // Core
        .deletingLastPathComponent() // TaptionTests
        .deletingLastPathComponent() // ios

    private static func context(
        images: Set<String> = ["b", "a"],
        languages: [HelpLanguage: Set<String>]? = nil,
        shortcuts: Set<String> = ["play_pause"],
        gestures: Set<String> = ["g1"]
    ) -> HelpGuideShipGateContext {
        let authored = languages ?? [.korean: ["label.1", "chip.label"], .english: ["label.1", "chip.label"]]
        return HelpGuideShipGateContext(
            imageExists: { images.contains($0) },
            knownShortcutIDs: shortcuts,
            gestureSpecExists: { gestures.contains($0) },
            copy: { language, key in authored[language]?.contains(key) == true ? "text" : nil }
        )
    }

    private static func goodStep(
        status: HelpGuideCaptureStatus = .captured,
        before: String? = "b",
        after: String? = "a",
        callouts: [HelpGuideCallout]? = nil,
        metrics: HelpGuideStepMetrics? = nil,
        shortcuts: [String] = ["play_pause"],
        gesture: String? = "g1",
        startState: String? = "start-ch6"
    ) -> HelpGuideStep {
        HelpGuideStep(
            id: "step",
            chapterID: "c",
            actionKind: .shortcut,
            shortcutIDs: shortcuts,
            gestureSpecID: gesture,
            startStateID: startState,
            beforeImage: before,
            afterImage: after,
            callouts: callouts ?? [HelpGuideCallout(number: 1, x: 0.5, y: 0.5, labelKey: "label.1")],
            metrics: metrics ?? HelpGuideStepMetrics(
                before: ["playheadFrame": .int(1)],
                after: ["playheadFrame": .int(2)]
            ),
            metricsToCapture: ["playheadFrame"],
            changeChipSpecs: [HelpGuideChangeChipSpec(metric: "playheadFrame", labelKey: "chip.label")],
            captureStatus: status
        )
    }

    private static func rules(_ step: HelpGuideStep, _ context: HelpGuideShipGateContext = context())
        -> [HelpGuideShipViolation.Rule] {
        HelpGuideShipGate.violations(in: step, context: context).map(\.rule)
    }

    // MARK: Rules

    @Test func aFullyCapturedStepHasNoViolations() {
        #expect(Self.rules(Self.goodStep()).isEmpty)
    }

    @Test func eachMissingPartProducesItsOwnViolation() {
        #expect(Self.rules(Self.goodStep(status: .placeholder)) == [.placeholderStatus])
        #expect(Self.rules(Self.goodStep(before: nil)) == [.missingBeforeImage])
        #expect(Self.rules(Self.goodStep(after: nil)) == [.missingAfterImage])
        #expect(Self.rules(Self.goodStep(after: "")) == [.missingAfterImage])
        #expect(Self.rules(Self.goodStep(before: "ghost")) == [.missingImageAsset])
        #expect(Self.rules(Self.goodStep(callouts: [])) == [.missingCallouts])
        #expect(Self.rules(Self.goodStep(shortcuts: ["play_pause", "nope"])) == [.unresolvedShortcut])
        #expect(Self.rules(Self.goodStep(gesture: "g9")) == [.unresolvedGesture])
        #expect(Self.rules(Self.goodStep(startState: nil)) == [.missingStartState])
        #expect(Self.rules(Self.goodStep(startState: "")) == [.missingStartState])
    }

    @Test func calloutLabelsMustExistInKoreanAndEnglish() {
        let koreanMissing = Self.context(languages: [.korean: ["chip.label"], .english: ["label.1", "chip.label"]])
        let englishMissing = Self.context(languages: [.korean: ["label.1", "chip.label"], .english: ["chip.label"]])
        let koreanViolations = HelpGuideShipGate.violations(in: Self.goodStep(), context: koreanMissing)
        let englishViolations = HelpGuideShipGate.violations(in: Self.goodStep(), context: englishMissing)
        #expect(koreanViolations.map(\.rule) == [.missingCalloutLabel])
        #expect(koreanViolations.first?.detail.contains(HelpLanguage.korean.rawValue) == true)
        #expect(englishViolations.map(\.rule) == [.missingCalloutLabel])
        #expect(englishViolations.first?.detail.contains(HelpLanguage.english.rawValue) == true)
    }

    @Test func aChipLabelWithoutCopyIsAViolation() {
        let noChip = Self.context(languages: [.korean: ["label.1"], .english: ["label.1"]])
        #expect(Self.rules(Self.goodStep(), noChip) == [.missingChipLabel, .missingChipLabel])
    }

    @Test func everyMetricTheCaptureMustRecordIsRequiredBeforeAndAfter() {
        let afterOnly = HelpGuideStepMetrics(before: [:], after: ["playheadFrame": .int(2)])
        let beforeOnly = HelpGuideStepMetrics(before: ["playheadFrame": .int(1)], after: [:])
        let neither = HelpGuideStepMetrics.empty
        #expect(Self.rules(Self.goodStep(metrics: afterOnly)) == [.missingMetric])
        #expect(Self.rules(Self.goodStep(metrics: beforeOnly)) == [.missingMetric])
        #expect(Self.rules(Self.goodStep(metrics: neither)) == [.missingMetric, .missingMetric])
    }

    @Test func blankOrKeyEchoCopyCountsAsMissing() {
        let blank = HelpGuideShipGateContext(
            imageExists: { _ in true },
            knownShortcutIDs: ["play_pause"],
            gestureSpecExists: { _ in true },
            copy: { _, key in key == "label.1" ? "  " : key == "chip.label" ? "chip.label" : "ok" }
        )
        let rules = HelpGuideShipGate.violations(in: Self.goodStep(), context: blank).map(\.rule)
        #expect(rules.filter { $0 == .missingCalloutLabel }.count == 2)
        #expect(rules.filter { $0 == .missingChipLabel }.count == 2)
    }

    // MARK: Enforcement

    @Test func onlyThePublicChannelEnforcesTheGate() {
        #expect(HelpGuideShipGate.isEnforced(channel: .release))
        #expect(!HelpGuideShipGate.isEnforced(channel: .internalBuild))
    }

    @Test func publicChannelRefusesAnUnfinishedGuideAndInternalKeepsIt() {
        let unfinished = HelpGuideManifest(
            schemaVersion: HelpGuideManifest.supportedSchemaVersion,
            chapters: [HelpGuideChapter(id: "c", titleKey: "t")],
            steps: [Self.goodStep(), Self.goodStep(status: .placeholder).withID("other")]
        )
        let finished = HelpGuideManifest(
            schemaVersion: HelpGuideManifest.supportedSchemaVersion,
            chapters: [HelpGuideChapter(id: "c", titleKey: "t")],
            steps: [Self.goodStep()]
        )
        let ctx = Self.context()
        #expect(HelpGuideShipGate.presentableManifest(unfinished, channel: .release, context: ctx) == nil)
        #expect(HelpGuideShipGate.presentableManifest(unfinished, channel: .internalBuild, context: ctx) == unfinished)
        #expect(HelpGuideShipGate.presentableManifest(finished, channel: .release, context: ctx) == finished)
        #expect(HelpGuideShipGate.presentableManifest(nil, channel: .release, context: ctx) == nil)
    }

    @Test func betaStepsAreSkippedWhenTheGateRunsForThePublicFilter() {
        let beta = HelpGuideStep(id: "beta", chapterID: "c", availability: .beta)
        let manifest = HelpGuideManifest(
            schemaVersion: HelpGuideManifest.supportedSchemaVersion,
            chapters: [HelpGuideChapter(id: "c", titleKey: "t")],
            steps: [Self.goodStep(), beta]
        )
        let ctx = Self.context()
        #expect(!HelpGuideShipGate.violations(in: manifest, filter: .all, context: ctx).isEmpty)
        #expect(HelpGuideShipGate.violations(in: manifest, filter: .publicOnly, context: ctx).isEmpty)
    }

    // MARK: The bundled guide

    @Test func theBundledGuideIsRefusedInThePublicChannelUntilEveryStepIsCaptured() throws {
        let manifest = try #require(HelpGuideManifestLoader.bundled)
        let live = HelpGuideShipGateContext.live()
        let violations = HelpGuideShipGate.violations(in: manifest, context: live)
        let presentable = HelpGuideShipGate.presentableManifest(manifest, channel: .release, context: live)
        #expect((presentable == nil) == !violations.isEmpty)
        #expect(HelpGuideShipGate.presentableManifest(manifest, channel: .internalBuild, context: live) == manifest)
        // A step marked captured must already pass every rule: a half-done
        // capture can never be committed as "captured". Copy is read from the
        // Language sources (not the generated tables) so this holds before and
        // after `build_localization.py write`.
        let captured = Set(manifest.steps.filter { $0.captureStatus == .captured }.map(\.id))
        let sourceCopy = try Self.languageSourceCopy()
        let sourceContext = HelpGuideShipGateContext(
            imageExists: live.imageExists,
            knownShortcutIDs: live.knownShortcutIDs,
            gestureSpecExists: live.gestureSpecExists,
            copy: { language, key in
                sourceCopy[key].flatMap { language == .korean ? $0.korean : $0.english }
            }
        )
        let capturedViolations = HelpGuideShipGate.violations(in: manifest, context: sourceContext)
        for violation in capturedViolations where captured.contains(violation.stepID) {
            Issue.record("captured step \(violation.stepID) breaks \(violation.rule): \(violation.detail)")
        }
    }

    private struct SourceEntry { let english: String; let korean: String }

    /// key -> English/Korean text over every `Language/screens/*.json`.
    private static func languageSourceCopy() throws -> [String: SourceEntry] {
        let directory = repositoryRoot.deletingLastPathComponent().appendingPathComponent("Language/screens")
        var copy: [String: SourceEntry] = [:]
        for file in try FileManager.default.contentsOfDirectory(atPath: directory.path)
        where file.hasSuffix(".json") {
            let data = try Data(contentsOf: directory.appendingPathComponent(file))
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let entries = object["entries"] as? [[String: Any]] else { continue }
            for entry in entries {
                guard let key = (entry["key"] ?? entry["variable"]) as? String else { continue }
                copy[key] = SourceEntry(
                    english: entry["eng"] as? String ?? "",
                    korean: entry["kor"] as? String ?? ""
                )
            }
        }
        return copy
    }

    @Test func everyStepNamesAStartStateThatExistsForItsChapter() throws {
        let manifest = try #require(HelpGuideManifestLoader.bundled)
        for step in manifest.steps {
            let id = try #require(step.startStateID, "\(step.id) has no start state")
            let recipe = try #require(HelpStartStateCatalog.recipe(id: id), "\(step.id): unknown \(id)")
            #expect(recipe.chapterID == step.chapterID, "\(step.id): \(id) belongs to \(recipe.chapterID)")
        }
    }

    @Test func capturedStepsKeepTheirImageAssetsAndCalloutsInTheSourceTree() throws {
        let manifest = try #require(HelpGuideManifestLoader.bundled)
        let catalog = Self.repositoryRoot.appendingPathComponent("Taption/Assets.xcassets")
        for step in manifest.steps where step.captureStatus == .captured {
            for name in [step.beforeImage, step.afterImage].compactMap({ $0 }) {
                let imageset = catalog.appendingPathComponent("HelpGuide/\(name).imageset")
                #expect(FileManager.default.fileExists(atPath: imageset.path), "\(step.id): \(name)")
            }
        }
    }

    @Test func helpHlpcCopyIsAuthoredInEnglishAndKoreanWithApprovedTerms() throws {
        let path = Self.repositoryRoot.deletingLastPathComponent()
            .appendingPathComponent("Language/screens/help_hlpc.json")
        let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: path)) as? [String: Any])
        let entries = try #require(object["entries"] as? [[String: Any]])
        #expect(!entries.isEmpty)
        for entry in entries {
            let key = entry["key"] as? String ?? "?"
            #expect(key.hasPrefix("help.hlpc."))
            let eng = entry["eng"] as? String ?? ""
            let kor = entry["kor"] as? String ?? ""
            #expect(!eng.isEmpty && !kor.isEmpty, "\(key)")
            #expect(!kor.contains("콩") && !kor.contains("핸들"), "\(key) uses a retired term")
            #expect(!eng.contains("Taption") && !kor.contains("Taption"), "\(key) names the codename")
        }
    }
}

private extension HelpGuideStep {
    func withID(_ id: String) -> HelpGuideStep {
        HelpGuideStep(
            id: id, chapterID: chapterID, availability: availability, actionKind: actionKind,
            shortcutIDs: shortcutIDs, gestureSpecID: gestureSpecID, startStateID: startStateID,
            beforeImage: beforeImage, afterImage: afterImage, callouts: callouts, metrics: metrics,
            metricsToCapture: metricsToCapture, changeChipSpecs: changeChipSpecs,
            captureStatus: captureStatus
        )
    }
}

struct HelpGuideDeviceOnlyGateTests {
    private func step(status: HelpGuideCaptureStatus, images: Bool) -> HelpGuideStep {
        HelpGuideStep(
            id: "guide-99-01-device", chapterID: "ch99", startStateID: "start-ch2",
            beforeImage: images ? "img-before" : nil, afterImage: images ? "img-after" : nil,
            callouts: [HelpGuideCallout(number: 1, x: 0.5, y: 0.5, labelKey: "k")],
            captureStatus: status
        )
    }

    private var context: HelpGuideShipGateContext {
        HelpGuideShipGateContext(
            imageExists: { _ in true }, knownShortcutIDs: [], gestureSpecExists: { _ in true },
            copy: { _, key in "text-\(key)" }
        )
    }

    @Test func deviceOnlyWithoutScreenshotsStillFails() {
        let rules = HelpGuideShipGate.violations(in: step(status: .deviceOnly, images: false), context: context).map(\.rule)
        #expect(rules.contains(.missingBeforeImage) && rules.contains(.missingAfterImage))
        #expect(!rules.contains(.placeholderStatus))
    }

    @Test func deviceOnlyWithScreenshotsPasses() {
        #expect(HelpGuideShipGate.violations(in: step(status: .deviceOnly, images: true), context: context).isEmpty)
    }

    @Test func placeholderStillFailsEvenWithImages() {
        let rules = HelpGuideShipGate.violations(in: step(status: .placeholder, images: true), context: context).map(\.rule)
        #expect(rules == [.placeholderStatus])
    }
}
