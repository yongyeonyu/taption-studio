import Foundation
import Testing
@testable import Taption

struct ProjectBrowserSelectionPolicyTests {
    private func entry(_ id: String, path: String = "/project/A/A.finalier",
                       kind: RecentProjectSourceKind = .finalierProject) -> RecentProjectEntry {
        RecentProjectEntry(id: id, displayName: id, path: path, bookmarkData: nil,
            lastOpenedAt: Date(), sourceKind: kind)
    }

    @Test func selectedGroupOwnsSelectedChildrenRegardlessOfOrder() {
        let groupID = "collection:\(UUID().uuidString)"
        let group = entry(groupID, kind: .collectionProject)
        let child = entry(groupID + ":child:\(UUID().uuidString)", kind: .collectionChildProject)
        let other = entry("other", path: "/project/B/B.finalier")
        #expect(ProjectBrowserSelectionPolicy.deletionEntries([child, other, group, child]).map(\.id) == ["other", groupID])
    }

    @Test func selectingOnlyChildrenDoesNotDeleteTheirGroupOrUnselectedSibling() {
        let groupID = "collection:\(UUID().uuidString)"
        let child = entry(groupID + ":child:\(UUID().uuidString)", kind: .collectionChildProject)
        #expect(ProjectBrowserSelectionPolicy.deletionEntries([child]) == [child])
        #expect(ProjectBrowserSelectionPolicy.deletionEntries([]).isEmpty)
    }

    @Test func nativePathAliasesAndCollectionOpenAliasesAreDeletedOnce() {
        let native = entry("native")
        let alias = entry("alias", path: "/project/A/../A/A.finalier", kind: .finalierProject)
        let groupID = "collection:\(UUID().uuidString)"
        let group = entry(groupID, kind: .collectionProject)
        let recentGroup = entry(groupID + "|opened:123", kind: .collectionProject)
        #expect(ProjectBrowserSelectionPolicy.deletionEntries([native, alias, group, recentGroup]).map(\.id) == ["native", groupID])
    }
}
