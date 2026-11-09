import Testing
import TaptionBottomMenuKit

/// IPHNUX1107: the iPhone top bar and category dock keep every action the old
/// tab bar and More menu offered, each in exactly one place.
struct PhoneToolCatalogTests {
    @Test func everyToolBelongsToExactlyOneCategory() {
        let listed = PhoneToolCatalog.categories.flatMap(PhoneToolCatalog.tools(for:))
        #expect(listed.count == Set(listed).count)
        #expect(Set(listed) == Set(PhoneToolID.allCases))
        for tool in PhoneToolID.allCases {
            #expect(PhoneToolCatalog.tools(for: PhoneToolCatalog.category(of: tool)).contains(tool))
        }
    }

    @Test func everyLegacyActionStillHasAHome() {
        for legacy in PhoneTabBarActionID.allCases {
            switch PhoneToolCatalog.destination(for: legacy) {
            case .tool(let tool):
                #expect(PhoneToolID.allCases.contains(tool))
            case .topBar(let action):
                #expect(PhoneTopBarActionID.allCases.contains(action))
            case .notShipped:
                #expect(legacy == .projectImport, "\(legacy) lost its place")
            }
        }
    }

    @Test func automationIdentitiesAreUniqueAndStable() {
        let ids = PhoneToolCategory.allCases.map(PhoneToolCatalog.accessibilityID(for:))
            + PhoneToolID.allCases.map(PhoneToolCatalog.accessibilityID(for:))
            + PhoneTopBarActionID.allCases.map(PhoneToolCatalog.accessibilityID(for:))
        #expect(ids.count == Set(ids).count)
        #expect(PhoneToolCatalog.accessibilityID(for: .autoCaption) == "button.phone.tool.auto_caption")
        #expect(PhoneToolCatalog.accessibilityID(for: .export) == "button.phone.top.export")
        #expect(PhoneToolCatalog.accessibilityID(for: .project) == "button.phone.dock.project")
    }

    @Test func closeVideoLivesInTheProjectCategory() {
        #expect(PhoneToolCatalog.category(of: .closeVideo) == .project)
        #expect(PhoneToolCatalog.accessibilityID(for: .closeVideo) == "button.phone.tool.close_video")
    }

    @Test func onlyVoiceRunsDirectlyFromItsCategory() {
        #expect(PhoneToolCatalog.directTool(for: .voice) == .voiceInput)
        for category in PhoneToolCategory.allCases where category != .voice {
            #expect(PhoneToolCatalog.directTool(for: category) == nil)
        }
    }
}
