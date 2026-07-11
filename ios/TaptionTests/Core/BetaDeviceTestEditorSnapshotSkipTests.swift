import Foundation
import Testing
@testable import Taption

#if DEBUG
/// DEX-177 regression coverage. Pins the narrow semantic exemption that lets an
/// editor-state visual snapshot record an honest skip when the editor is not the
/// front surface (the Test Console sheet covers it during a console autorun),
/// instead of writing duplicate/meaningless PNG bytes that trip the analyzer's
/// duplicate-content gate. The exemption must stay narrow: only opt-in snapshots,
/// and only when the editor is genuinely covered.
struct BetaDeviceTestEditorSnapshotSkipTests {
    @Test func editorFrontSurfaceNeverSkipsEvenWhenOptedIn() {
        // Mac-lane / editor-front path: nothing presented over the editor, so
        // the snapshot is captured and stays fully fail-closed.
        #expect(
            ContentViewModel.betaDeviceTestEditorSnapshotSkipStatus(
                editorIsFrontSurface: true,
                skipsWhenEditorNotFrontSurface: true
            ) == nil
        )
    }

    @Test func coveredEditorSkipsOnlyWhenOptedIn() {
        // Console autorun: the editor is covered. Opt-in editor-state snapshots
        // record the honest skip token...
        #expect(
            ContentViewModel.betaDeviceTestEditorSnapshotSkipStatus(
                editorIsFrontSurface: false,
                skipsWhenEditorNotFrontSurface: true
            ) == "skipped_console_surface"
        )
        // ...while ordinary snapshots (no opt-in) are NEVER exempted, so the
        // duplicate-content gate remains fail-closed for them.
        #expect(
            ContentViewModel.betaDeviceTestEditorSnapshotSkipStatus(
                editorIsFrontSurface: false,
                skipsWhenEditorNotFrontSurface: false
            ) == nil
        )
    }

    @Test func skipStatusTokenMatchesAnalyzerExemption() {
        // Guards the token string the Swift capture emits against the analyzer's
        // `analyze_beta_device_test.py` exemption list.
        #expect(
            ContentViewModel.betaDeviceTestEditorSnapshotConsoleSurfaceSkipStatus
                == "skipped_console_surface"
        )
    }
}
#endif
