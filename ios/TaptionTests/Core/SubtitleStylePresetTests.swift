import Testing
@testable import Taption

struct SubtitleStylePresetTests {
    @Test func addingAppendsPresetWithNormalizedNameAndSettings() {
        let library = SubtitleStylePresetLibrary.empty
            .adding(id: "a", name: "  Bold Yellow  ", settings: SubtitleStyleSettings(textColorHex: "#FFCC00"))

        #expect(library.count == 1)
        #expect(library.preset(withID: "a")?.name == "Bold Yellow")
        #expect(library.preset(withID: "a")?.settings.textColorHex == "#FFCC00")
    }

    @Test func blankNameFallsBackToPresetLabel() {
        let library = SubtitleStylePresetLibrary.empty
            .adding(id: "a", name: "   ", settings: SubtitleStyleSettings())

        #expect(library.preset(withID: "a")?.name == SubtitleStylePreset.fallbackName)
    }

    @Test func longNameIsCappedToMaximumLength() {
        let longName = String(repeating: "x", count: 200)
        let library = SubtitleStylePresetLibrary.empty
            .adding(id: "a", name: longName, settings: SubtitleStyleSettings())

        #expect(library.preset(withID: "a")?.name.count == SubtitleStylePreset.maximumNameLength)
    }

    @Test func addingSameIDReplacesPreset() {
        let library = SubtitleStylePresetLibrary.empty
            .adding(id: "a", name: "First", settings: SubtitleStyleSettings(fontSize: 30))
            .adding(id: "a", name: "Second", settings: SubtitleStyleSettings(fontSize: 60))

        #expect(library.count == 1)
        #expect(library.preset(withID: "a")?.name == "Second")
        #expect(library.preset(withID: "a")?.settings.fontSize == 60)
    }

    @Test func removingDropsPreset() {
        let library = SubtitleStylePresetLibrary.empty
            .adding(id: "a", name: "A", settings: SubtitleStyleSettings())
            .adding(id: "b", name: "B", settings: SubtitleStyleSettings())
            .removing(id: "a")

        #expect(library.count == 1)
        #expect(library.preset(withID: "a") == nil)
        #expect(library.preset(withID: "b") != nil)
    }

    @Test func renamingUpdatesNameOnly() {
        let library = SubtitleStylePresetLibrary.empty
            .adding(id: "a", name: "Old", settings: SubtitleStyleSettings(fontSize: 44))
            .renaming(id: "a", to: "New")

        #expect(library.preset(withID: "a")?.name == "New")
        #expect(library.preset(withID: "a")?.settings.fontSize == 44)
    }

    @Test func updatingSettingsKeepsNameAndID() {
        let library = SubtitleStylePresetLibrary.empty
            .adding(id: "a", name: "Look", settings: SubtitleStyleSettings(fontSize: 20))
            .updatingSettings(id: "a", settings: SubtitleStyleSettings(fontSize: 72))

        #expect(library.preset(withID: "a")?.name == "Look")
        #expect(library.preset(withID: "a")?.settings.fontSize == 72)
    }

    @Test func insertionOrderIsPreserved() {
        let library = SubtitleStylePresetLibrary.empty
            .adding(id: "a", name: "A", settings: SubtitleStyleSettings())
            .adding(id: "b", name: "B", settings: SubtitleStyleSettings())
            .adding(id: "c", name: "C", settings: SubtitleStyleSettings())

        #expect(library.presets.map(\.id) == ["a", "b", "c"])
    }

    @Test func countIsCappedAtMaximum() {
        var presets: [SubtitleStylePreset] = []
        for index in 0..<(SubtitleStylePresetLibrary.maximumPresetCount + 10) {
            presets.append(SubtitleStylePreset(id: "id-\(index)", name: "P\(index)", settings: SubtitleStyleSettings()))
        }
        let library = SubtitleStylePresetLibrary(presets: presets)

        #expect(library.count == SubtitleStylePresetLibrary.maximumPresetCount)
    }

    @Test func blankIDsAreDropped() {
        let library = SubtitleStylePresetLibrary(presets: [
            SubtitleStylePreset(id: "", name: "Ghost", settings: SubtitleStyleSettings()),
            SubtitleStylePreset(id: "real", name: "Real", settings: SubtitleStyleSettings())
        ])

        #expect(library.count == 1)
        #expect(library.preset(withID: "real") != nil)
    }
}
