import Foundation
import Testing
@testable import Taption

@MainActor
struct HelpFocusedCatalogTests {
    private let languages: [HelpLanguage] = [.english, .korean]

    private func authored(_ key: String, in language: HelpLanguage) -> Bool {
        let value = AppUILocalization(language: language).text(key: key, source: "")
        return !value.isEmpty && value != key
    }

    @Test func helpShowsOnlyTheTwoFocusedChapters() {
        #expect(HelpScreenView.showsFocusedHelp)
        #expect(HelpFocusedChapter.allCases == [.touchWidget, .segmentEditing])
        #expect(HelpFocusedChapter.touchWidget.sections == [.overview, .trackpad, .buttons, .mistakes])
        #expect(HelpFocusedChapter.segmentEditing.sections == [.subtitle, .clip])
    }

    @Test func touchWidgetChapterShowsEveryGestureSpecOnce() {
        let ids = HelpFocusedCatalog.pages(in: .touchWidget).compactMap { page -> String? in
            if case .gesture(let id) = page.content { return id }
            return nil
        }
        #expect(Set(ids).count == ids.count)
        #expect(Set(ids) == Set(HelpGestureSpecCatalog.all.map(\.id)))
        #expect(HelpFocusedCatalog.pages(in: .trackpad).allSatisfy { page in
            HelpGestureSpecCatalog.spec(for: page.id)?.category == .fingerGesture
        })
        #expect(HelpFocusedCatalog.pages(in: .buttons).allSatisfy { page in
            HelpGestureSpecCatalog.spec(for: page.id)?.category == .buttonAction
        })
    }

    @Test func segmentChapterPagesAreBundledGuideSteps() throws {
        let manifest = try #require(HelpGuideManifestLoader.bundled)
        let stepIDs = Set(manifest.steps.map(\.id))
        let pages = HelpFocusedCatalog.pages(in: .segmentEditing)
        #expect(pages.count == HelpFocusedCatalog.subtitleStepIDs.count + HelpFocusedCatalog.clipStepIDs.count)
        #expect(Set(pages.map(\.id)).count == pages.count)
        for page in pages {
            #expect(stepIDs.contains(page.id), "\(page.id) is not in the guide manifest")
        }
    }

    @Test func everyPageResolvesToItsOwnChapter() {
        for chapter in HelpFocusedChapter.allCases {
            for page in HelpFocusedCatalog.pages(in: chapter) {
                #expect(HelpFocusedCatalog.chapter(containing: page.id) == chapter, "\(page.id)")
            }
        }
        #expect(HelpFocusedCatalog.chapter(containing: "guide-01-01-sample") == nil)
    }

    @Test func everyFocusedKeyIsAuthoredInEnglishAndKorean() {
        var keys = ["help.focused.back"]
        keys += HelpFocusedChapter.allCases.flatMap { [$0.titleKey, $0.summaryKey] }
        keys += HelpFocusedSection.allCases.map(\.titleKey)
        keys += HelpFocusedChapter.allCases.flatMap { HelpFocusedCatalog.pages(in: $0).map(\.titleKey) }
        for language in languages {
            for key in keys {
                #expect(authored(key, in: language), "\(key) has no \(language) copy")
            }
        }
    }
}
