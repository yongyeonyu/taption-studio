import CoreGraphics
import Testing
@testable import Taption

struct LumaProjectExportLayoutTests {
    @Test func runtimeTitleSnapshotKeepsBackgroundPaddingInManualMode() async throws {
        let snapshot = LumaProjectExport.runtimeTitleLayoutSnapshot(
            text: "Taption",
            settings: SubtitleStyleSettings(),
            renderWidth: 720,
            renderHeight: 720
        )

        let leadingInset = snapshot.contentRect.minX - snapshot.backgroundRect.minX
        let trailingInset = snapshot.backgroundRect.maxX - snapshot.contentRect.maxX
        let topInset = snapshot.contentRect.minY - snapshot.backgroundRect.minY
        let bottomInset = snapshot.backgroundRect.maxY - snapshot.contentRect.maxY

        #expect(leadingInset >= 7)
        #expect(trailingInset >= 7)
        #expect(abs(leadingInset - trailingInset) <= 1)
        #expect(topInset >= 4)
        #expect(bottomInset >= 4)
    }

    @Test func runtimeTitleSnapshotDisablesTextAutoSizingAndKeepsVisibleRunBackgroundWhenEnabled() async throws {
        let settings = SubtitleStyleSettings(
            isBackgroundEnabled: true,
            backgroundColorHex: "#112233",
            backgroundOpacityPercent: 60
        )
        let snapshot = LumaProjectExport.runtimeTitleLayoutSnapshot(
            text: "Taption",
            settings: settings,
            renderWidth: 720,
            renderHeight: 720
        )

        #expect(snapshot.backgroundAutoSizeForText == false)
        #expect(snapshot.textRunBackgroundColor == "0.066667 0.133333 0.200000 0.600000")
    }

    @Test func runtimeTitleSnapshotUsesTransparentRunBackgroundWhenBackgroundDisabled() async throws {
        let snapshot = LumaProjectExport.runtimeTitleLayoutSnapshot(
            text: "Taption",
            settings: SubtitleStyleSettings(isBackgroundEnabled: false),
            renderWidth: 720,
            renderHeight: 720
        )

        #expect(snapshot.textRunBackgroundColor == "0.000000 0.000000 0.000000 0.000000")
    }
}
