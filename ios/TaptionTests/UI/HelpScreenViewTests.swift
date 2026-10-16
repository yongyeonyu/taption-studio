import Foundation
import Testing
@testable import Taption

@MainActor
struct HelpScreenViewTests {
    @Test func mainHelpDefaultsToReferenceListAndTouchGuideOptsIntoTabs() {
        #expect(!HelpScreenView(onClose: {}).showsGuideTabs)
        #expect(HelpScreenView(showsGuideTabs: true, onClose: {}).showsGuideTabs)
    }
    @Test func recordedEditorPlaybackUsesTwelveFPSAndReversesAtBothEnds() {
        // Task 3 (2026-09-17): `frame(at:)` / `clampedFrame(_:)` are now
        // frame-count-parameterized. This test still pins the legacy 120-frame
        // recording semantics, so it passes `frameCount: 120`.
        #expect(HelpRecordedEditorPlaybackPolicy.frame(at: -.infinity, frameCount: 120) == 0)
        #expect(HelpRecordedEditorPlaybackPolicy.frame(at: .nan, frameCount: 120) == 0)
        #expect(HelpRecordedEditorPlaybackPolicy.frame(at: -1, frameCount: 120) == 0)
        let frames = (0..<240).map {
            HelpRecordedEditorPlaybackPolicy.frame(at: Double($0) / 12 + 0.000001, frameCount: 120)
        }
        #expect(Array(frames.prefix(120)) == Array(0..<120))
        #expect(frames[120] == 118)
        #expect(frames[238] == 0)
        #expect(frames[239] == 1)
        #expect(zip(frames, frames.dropFirst()).allSatisfy { abs($0 - $1) == 1 })
        #expect(HelpRecordedEditorPlaybackPolicy.clampedFrame(-1, frameCount: 120) == 0)
        #expect(HelpRecordedEditorPlaybackPolicy.clampedFrame(120, frameCount: 120) == 119)
    }

    @Test func twelveFrameCaptureStaysInBoundsAndReversesSymmetrically() {
        // Task 3 (2026-09-17): a 12-frame per-slide capture must never seek
        // outside 0...11, and its ping-pong symmetry must match the 12-frame
        // count (not the legacy 120-frame constant).
        #expect(HelpRecordedEditorPlaybackPolicy.clampedFrame(-1, frameCount: 12) == 0)
        #expect(HelpRecordedEditorPlaybackPolicy.clampedFrame(11, frameCount: 12) == 11)
        #expect(HelpRecordedEditorPlaybackPolicy.clampedFrame(12, frameCount: 12) == 11)
        #expect(HelpRecordedEditorPlaybackPolicy.frame(at: 0, frameCount: 12) == 0)
        // One second in, a 12 fps / 12-frame ping-pong has run 12 ticks of its
        // 22-tick round trip, so it reflects to frame 10 — not 0. The sample
        // sweep below asserts the same arithmetic (the first 12 samples ascend
        // 0...11 and every adjacent pair differs by exactly 1).
        #expect(HelpRecordedEditorPlaybackPolicy.frame(at: 1, frameCount: 12) == 10)
        let frames = (0..<24).map {
            HelpRecordedEditorPlaybackPolicy.frame(at: Double($0) / 12 + 0.000001, frameCount: 12)
        }
        #expect(frames.allSatisfy { (0..<12).contains($0) })
        #expect(Array(frames.prefix(12)) == Array(0..<12))
        #expect(zip(frames, frames.dropFirst()).allSatisfy { abs($0 - $1) == 1 })
    }

    @Test func recordedEditorVariantNeverSubstitutesForOtherActionsOrThemes() {
        #expect(HelpRecordedEditorPlaybackPolicy.matches(slideID: "help-touch-widget-slide-1",
            language: .english, paletteIdentity: "blue", whiteModeEnabled: false))
        #expect(HelpRecordedEditorPlaybackPolicy.matches(slideID: "help-touch-widget-slide-1",
            language: .korean, paletteIdentity: "blue", whiteModeEnabled: false))
        for language in HelpLanguage.allCases where language != .english && language != .korean {
            #expect(!HelpRecordedEditorPlaybackPolicy.matches(slideID: "help-touch-widget-slide-1",
                language: language, paletteIdentity: "blue", whiteModeEnabled: false))
        }
        for slide in 2...34 {
            #expect(!HelpRecordedEditorPlaybackPolicy.matches(slideID: "help-touch-widget-slide-\(slide)",
                language: .english, paletteIdentity: "blue", whiteModeEnabled: false))
        }
        #expect(!HelpRecordedEditorPlaybackPolicy.matches(slideID: "help-touch-widget-slide-1",
            language: .english, paletteIdentity: "custom", whiteModeEnabled: false))
        #expect(!HelpRecordedEditorPlaybackPolicy.matches(slideID: "help-touch-widget-slide-1",
            language: .english, paletteIdentity: "blue", whiteModeEnabled: true))
        #expect(!HelpRecordedEditorPlaybackPolicy.matches(slideID: "help-touch-widget-slide-1",
            language: nil, paletteIdentity: "blue", whiteModeEnabled: false))
    }

    @Test func recordedEditorBundleContainsAll120LocalFrames() throws {
        for name in ["HelpNatureBlue", "HelpNatureBlueKO"] {
            let directory = try #require(Bundle.main.url(forResource: name, withExtension: "bundle"))
            for index in 0..<120 {
                let data = try Data(contentsOf: directory.appendingPathComponent(String(format: "frame-%03d.jpg", index)))
                #expect(data.starts(with: [0xff, 0xd8]))
            }
            #expect(try Data(contentsOf: directory.appendingPathComponent("frame-000.jpg"))
                != Data(contentsOf: directory.appendingPathComponent("frame-119.jpg")))
        }
    }

    @Test func reviewedTutorialSequencesContainTwelveMotionFrames() throws {
        let bundle = try #require(Bundle.main.url(
            forResource: "HelpNatureBlue",
            withExtension: "bundle"
        ))
        let stepIDs = [
            "help-tutorial-01-welcome",
            "help-tutorial-03-editor-tour",
            "help-tutorial-04-playback",
            "help-tutorial-05-timeline-overview",
            "help-tutorial-06-zoom",
            "help-tutorial-07-scrub",
            "help-tutorial-09-playback-nav",
            "help-tutorial-10-auto-caption",
            "help-tutorial-14-select-and-edit",
            "help-tutorial-16-split-and-merge",
            "help-tutorial-17-keyboard-shortcuts",
            "help-tutorial-19-trackpad-gestures",
            "help-tutorial-21-clips-and-cuts",
            "help-tutorial-23-subtitle-style",
            "help-tutorial-28-finish"
        ]

        for stepID in stepIDs {
            let directory = bundle
                .appendingPathComponent("Slides", isDirectory: true)
                .appendingPathComponent(stepID, isDirectory: true)
            let frames = try (0..<12).map { index in
                try Data(contentsOf: directory.appendingPathComponent(
                    String(format: "frame-%03d.jpg", index)
                ))
            }
            #expect(frames.allSatisfy { $0.starts(with: [0xff, 0xd8]) })
            #expect(Set(frames).count >= 2)
            #expect(HelpRecordedEditorPlaybackPolicy.availableFrameCount(
                in: directory
            ) == 12)
        }
    }

    @Test func fourGuideSectionsPreserveEveryTouchActionAndOriginalSlide() {
        let source = HelpContent.topics
        let touch = HelpGuideSection.touchWidget.topics(from: source, language: .english)
        let special = HelpGuideSection.specialButtons.topics(from: source, language: .english)
        let original = source.first { $0.id == "help-touch-widget" }!.slides
        let routed = (touch + special).flatMap(\.slides)
            .filter { $0.id.hasPrefix("help-touch-widget-slide-") }
        #expect(HelpGuideSection.allCases.count == 4)
        #expect(routed.count == original.count)
        #expect(Set(routed.map(\.id)) == Set(original.map(\.id)))
        #expect(routed.allSatisfy { original.contains($0) })
        #expect((touch + special).allSatisfy { $0.slides.count == 1 })
        #expect(special.contains { $0.id == "help-clip-cut-editing-slide-1" })
    }

    @Test func mainGuideHasHomeThroughHelpAndKeepsReferenceTopics() {
        let source = HelpContent.topics
        let main = HelpGuideSection.mainMenu.topics(from: source, language: .korean)
        #expect(Array(main.prefix(12).map(\.id)) == [
            "exit", "openFiles", "openVideo", "openProject", "save", "subtitleExport",
            "voice", "youTubeChapters", "style", "stt", "settings", "help"
        ].map { "help-main-menu-\($0)" })
        #expect(main.first?.title == "홈")
        for topic in source where !["help-main-menu", "help-touch-widget", "help-timeline-segments"].contains(topic.id) {
            #expect(main.contains(topic))
        }
        #expect(Set(main.map(\.id)).count == main.count)
    }

    @Test func guideRoutingDoesNotParseTranslatedDescriptions() {
        let slide = HelpSlide(id: "help-touch-widget-slide-6", imageName: "split", description: "임의 설명 — 구분 기호가 있어도 메뉴 이름은 변하지 않습니다.")
        let topic = HelpTopic(id: "help-touch-widget", title: "임의 제목", summary: "", slides: [slide])
        let result = HelpGuideSection.touchWidget.topics(from: [topic], language: .korean)
        #expect(result.first?.title == "문자 분할 위치 이동")
        #expect(result.first?.slides == [slide])
    }

    @Test func canvasGuideKeepsAllEightOriginalActions() {
        let source = HelpContent.topics
        let canvas = HelpGuideSection.canvasBars.topics(from: source, language: .english)
        #expect(canvas.count == 8)
        #expect(canvas.allSatisfy { $0.slides.count == 1 })
        #expect(canvas.flatMap(\.slides) == source.first { $0.id == "help-timeline-segments" }?.slides)
    }

    @Test func guideSectionTitlesExistInEverySupportedLanguage() {
        for language in HelpLanguage.allCases {
            for section in HelpGuideSection.allCases {
                let title = AppUILocalization(language: language).text(key: section.titleKey, source: "")
                #expect(!title.isEmpty && title != section.titleKey && title != "N/A")
            }
        }
    }

    @Test func missingHelpMetadataStillHasGuideItemsFromBundledStrings() {
        let expectedCounts = [12, 14, 20, 8]
        for (section, count) in zip(HelpGuideSection.allCases, expectedCounts) {
            let fallback = section.topics(from: [], language: .korean)
            #expect(fallback.count == count)
            #expect(fallback.allSatisfy { !$0.title.isEmpty && !$0.slides[0].description.isEmpty })
            #expect(fallback.allSatisfy { $0.slides[0].description != AppUIStrings.helpVersionUnavailableTitle })
        }
        #expect(HelpGuideSection.mainMenu.topics(from: [], language: .english, showsVoiceMenu: false)
            .allSatisfy { $0.id != "help-main-menu-voice" })
    }

    private let sampleTopics = [
        HelpTopic(
            id: "quick-start",
            title: "Quick Start",
            summary: "Source summary",
            slides: [
                HelpSlide(
                    id: "quick-start-slide-1",
                    imageName: "help_sample",
                    description: "Open a file."
                )
            ]
        )
    ]

    @Test func koreanHelpUsesAuthoredCatalogWithoutTranslationTask() {
        let plan = HelpScreenView.translationDisplayPlan(
            for: .korean,
            topics: sampleTopics,
            translatedTopicCache: [:]
        )

        #expect(plan.proofState == .immediateLocalizedPreview)
        #expect(plan.displayedTopics == sampleTopics)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
    }

    @Test func nonEnglishHelpPrefersInMemoryCacheBeforeAnyFallback() {
        let cachedTopics = [
            HelpTopic(
                id: "quick-start",
                title: "빠른 시작",
                summary: "메모리 캐시",
                slides: [
                    HelpSlide(
                        id: "quick-start-slide-1",
                        imageName: "help_sample",
                        description: "파일을 여세요."
                    )
                ]
            )
        ]

        let plan = HelpScreenView.translationDisplayPlan(
            for: .japanese,
            topics: sampleTopics,
            translatedTopicCache: [.japanese: cachedTopics]
        )

        #expect(plan.proofState == .inMemoryCache)
        #expect(plan.displayedTopics == cachedTopics)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
    }

    @Test func nonEnglishHelpFallsBackToPersistedCacheBeforeImmediatePreview() throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let persistedTopics = [
            HelpTopic(
                id: "quick-start",
                title: "Inicio rapido",
                summary: "Cache persistente",
                slides: [
                    HelpSlide(
                        id: "quick-start-slide-1",
                        imageName: "help_sample",
                        description: "Abre un archivo."
                    )
                ]
            )
        ]

        HelpTranslationCache.store(
            persistedTopics,
            for: .spanish,
            sourceTopics: sampleTopics,
            rootDirectory: rootDirectory
        )

        let plan = HelpScreenView.translationDisplayPlan(
            for: .spanish,
            topics: sampleTopics,
            translatedTopicCache: [:],
            cacheRootDirectory: rootDirectory
        )

        #expect(plan.proofState == .persistedCache)
        #expect(plan.displayedTopics == persistedTopics)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
    }

    @Test func nonEnglishHelpUsesImmediatePreviewWhenNoCacheExists() {
        let plan = HelpScreenView.translationDisplayPlan(
            for: .japanese,
            topics: sampleTopics,
            translatedTopicCache: [:]
        )

        #expect(plan.proofState == .immediateLocalizedPreview)
        #expect(plan.pendingTranslationLanguage == .japanese)
        #expect(plan.needsTranslationTask)
        #expect(plan.displayedTopics.map(\.id) == sampleTopics.map(\.id))
        #expect(plan.displayedTopics == sampleTopics)
    }

    @Test func translationTaskSuccessPromotesDisplayedTopicsToTranslatedResult() {
        let plan = HelpScreenView.translationTaskCompletionPlan(
            topics: sampleTopics,
            translatedValues: [
                "topic.quick-start.title": "빠른 시작",
                "topic.quick-start.summary": "번역된 요약",
                "slide.quick-start-slide-1.description": "파일을 여세요."
            ]
        )

        #expect(plan.proofState == .translatedTaskResult)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
        #expect(plan.displayedTopics.first?.title == "빠른 시작")
        #expect(plan.displayedTopics.first?.summary == "번역된 요약")
        #expect(plan.displayedTopics.first?.slides.first?.description == "파일을 여세요.")
    }

    @Test func translationTaskKeepsLegalTopicsInReviewedSourceLanguage() throws {
        let legalTopic = HelpTopic(
            id: "help-privacy-policy",
            title: "Privacy Policy",
            summary: "Reviewed summary",
            slides: [
                HelpSlide(
                    id: "help-privacy-policy-slide-1",
                    imageName: nil,
                    description: "Reviewed legal text"
                )
            ]
        )

        let plan = HelpScreenView.translationTaskCompletionPlan(
            topics: sampleTopics + [legalTopic],
            translatedValues: [
                "topic.quick-start.title": "クイックスタート",
                "topic.help-privacy-policy.title": "機械翻訳された規約",
                "topic.help-privacy-policy.summary": "機械翻訳された概要",
                "slide.help-privacy-policy-slide-1.description": "機械翻訳された本文"
            ]
        )
        let displayedLegalTopic = try #require(
            plan.displayedTopics.first(where: { $0.id == legalTopic.id })
        )

        #expect(plan.displayedTopics.first?.title == "クイックスタート")
        #expect(displayedLegalTopic == legalTopic)
    }

    @Test func translationFailureFallsBackToImmediatePreviewShell() {
        let plan = HelpScreenView.translationFailurePlan(
            for: .japanese,
            topics: sampleTopics
        )

        #expect(plan.proofState == .immediateLocalizedPreview)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
        #expect(plan.displayedTopics.map(\.id) == sampleTopics.map(\.id))
        #expect(plan.displayedTopics == sampleTopics)
    }

    // MARK: - Slide image render decision (missing-asset-safe fallback)

    // A slide whose asset is present renders its image.
    @Test func resolvedSlideImageNameReturnsNameWhenAssetExists() {
        let slide = HelpSlide(id: "s", imageName: "help_sample", description: "Open a file.")

        let resolved = HelpScreenView.resolvedSlideImageName(
            for: slide,
            assetExists: { $0 == "help_sample" }
        )

        #expect(resolved == "help_sample")
    }

    // A slide with no imageName renders no image, even if "everything exists".
    @Test func resolvedSlideImageNameIsNilWhenImageNameIsNil() {
        let slide = HelpSlide(id: "s", imageName: nil, description: "Legal text.")

        let resolved = HelpScreenView.resolvedSlideImageName(
            for: slide,
            assetExists: { _ in true }
        )

        #expect(resolved == nil)
    }

    // The core guarantee: a slide names an asset Dex has NOT captured yet, so the
    // asset is missing and the slide must fall back to text-only (return nil).
    @Test func resolvedSlideImageNameIsNilWhenAssetMissing() {
        let slide = HelpSlide(
            id: "s",
            imageName: "help_not_captured_yet",
            description: "Pinch to zoom."
        )

        let resolved = HelpScreenView.resolvedSlideImageName(
            for: slide,
            assetExists: { _ in false }
        )

        #expect(resolved == nil)
    }

    // Empty or whitespace-only names never resolve to an image.
    @Test func resolvedSlideImageNameIsNilForEmptyOrWhitespaceName() {
        for raw in ["", "   ", "\n\t"] {
            let slide = HelpSlide(id: "s", imageName: raw, description: "d")

            let resolved = HelpScreenView.resolvedSlideImageName(
                for: slide,
                assetExists: { _ in true }
            )

            #expect(resolved == nil)
        }
    }

    // The lookup is performed against the trimmed name.
    @Test func resolvedSlideImageNameTrimsWhitespaceBeforeLookup() {
        var lookedUp: [String] = []
        let slide = HelpSlide(id: "s", imageName: "  help_sample  ", description: "d")

        let resolved = HelpScreenView.resolvedSlideImageName(
            for: slide,
            assetExists: { name in
                lookedUp.append(name)
                return name == "help_sample"
            }
        )

        #expect(resolved == "help_sample")
        #expect(lookedUp == ["help_sample"])
    }

    @Test func detailedVersionGroupsExposeStableAccessibleHierarchyWithoutHeaderButton() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/UI/Release/Components/Help/HelpScreenView.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        #expect(source.contains(".accessibilityAddTraits(.isHeader)"))
        #expect(source.contains("ForEach(groups)"))
        #expect(source.contains("heading.help.version_details.\\(group.kind.rawValue)"))
        #expect(source.contains("group.help.version_details.\\(group.kind.rawValue)"))
        #expect(source.contains("row.help.version_details.\\(entry.id)"))
        #expect(source.contains(".accessibilityElement(children: .combine)"))
        #expect(source.contains(".accessibilityAction(.escape)"))
        #expect(source.contains(".onTapGesture(perform: onDismiss)"))
        #expect(source.contains(".accessibilityHidden(true)"))
        #expect(source.contains("ViewThatFits(in: .horizontal)"))
        #expect(source.contains("ScrollView"))
        #expect(source.contains("private var versionRowLeadingInset: CGFloat"))
        #expect(source.contains(".padding(.leading, versionRowLeadingInset)"))
        #expect(source.contains("horizontalSizeClass == .compact ? 340 : 520"))
        #expect(!source.contains("button.help.version_details.done"))
        #expect(!source.contains("HelpVersionDetailsView(entries:"))
    }

    @Test func openSourceTabsKeepIndependentDocumentScrollHostsMounted() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/UI/Release/Components/Help/HelpLegalDocumentViews.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        #expect(source.contains("ForEach(catalog.components)"))
        #expect(source.contains(".allowsHitTesting(isSelected)"))
        #expect(source.contains(".accessibilityHidden(!isSelected)"))
    }
}
