import Testing
@testable import Taption

@Suite struct ProjectBrowserAutomationFixtureTests {
    @Test func denseFixtureCoversTheMediaWithoutOverlapOrOverflow() {
        let duration = 180.01
        let subtitles = ProjectBrowserAutomationFixture.makeDenseSubtitles(duration: duration)

        #expect(subtitles.count == ProjectBrowserAutomationFixture.subtitleCount)
        #expect(subtitles.first?.index == 1)
        #expect(subtitles.last?.index == ProjectBrowserAutomationFixture.subtitleCount)
        #expect(subtitles.first?.start == 0)
        #expect((subtitles.last?.end ?? 0) <= duration)
        #expect(subtitles.allSatisfy { !$0.isGap && $0.end > $0.start })
        for pair in zip(subtitles, subtitles.dropFirst()) {
            #expect(pair.0.end <= pair.1.start)
        }
    }

    @Test func denseFixtureUsesStableProjectOpenProvenance() {
        let subtitles = ProjectBrowserAutomationFixture.makeDenseSubtitles(duration: 10)
        #expect(ProjectBrowserAutomationFixture.projectName == "Taption Project Browser Timing Fixture")
        #expect(subtitles.allSatisfy { $0.source == "Project Browser Automation Fixture" })
        #expect(subtitles.first?.text == "Project browser timing subtitle 1")
        #expect(subtitles.last?.text == "Project browser timing subtitle 320")
        #expect((subtitles.last?.end ?? 0) > 10)
    }
}
