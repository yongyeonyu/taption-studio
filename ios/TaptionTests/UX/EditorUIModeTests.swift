import Foundation
import Testing
@testable import Taption

struct EditorUIModeTests {
    @Test func resolvesLandscapeNormalAndEditingModes() {
        let segmentID = UUID()

        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .none,
                routesTextNavigation: false,
                isSoftwareKeyboardPresented: true
            ) == .landscapeNormal
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .editingTimeline(segmentID: segmentID),
                keyboardFocus: .none,
                routesTextNavigation: false,
                isSoftwareKeyboardPresented: true
            ) == .landscapeEditing
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .timeline,
                routesTextNavigation: false,
                isSoftwareKeyboardPresented: true
            ) == .landscapeEditing
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .none,
                routesTextNavigation: true,
                isSoftwareKeyboardPresented: true
            ) == .landscapeEditing
        )
    }

    @Test func resolvesPortraitNormalAndEditingModes() {
        let segmentID = UUID()

        #expect(
            EditorUIMode.resolve(
                baseMode: .padPortraitIntegrated,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .none,
                routesTextNavigation: false,
                isSoftwareKeyboardPresented: true
            ) == .portraitNormal
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padPortraitIntegrated,
                editorMode: .editingSubtitleEditor(segmentID: segmentID),
                keyboardFocus: .none,
                routesTextNavigation: false,
                isSoftwareKeyboardPresented: true
            ) == .portraitEditing
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padPortraitIntegrated,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .subtitleEditor,
                routesTextNavigation: false,
                isSoftwareKeyboardPresented: true
            ) == .portraitEditing
        )
    }

    @Test func leavesPhoneAndKeyboardFocusedFallbacksOnExistingLayoutPath() {
        #expect(
            EditorUIMode.resolve(
                baseMode: .phonePortrait,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .none,
                routesTextNavigation: false,
                isSoftwareKeyboardPresented: true
            ) == nil
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .keyboardFocused,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .timeline,
                routesTextNavigation: true,
                isSoftwareKeyboardPresented: true
            ) == nil
        )
    }

    @Test func hardwareKeyboardKeepsNormalLayoutWhileEditingRoutesStayActive() {
        let segmentID = UUID()

        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .editingTimeline(segmentID: segmentID),
                keyboardFocus: .timeline,
                routesTextNavigation: true,
                isSoftwareKeyboardPresented: true,
                isHardwareKeyboardActive: true
            ) == .landscapeNormal
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padPortraitIntegrated,
                editorMode: .editingSubtitleEditor(segmentID: segmentID),
                keyboardFocus: .subtitleEditor,
                routesTextNavigation: true,
                isSoftwareKeyboardPresented: true,
                isHardwareKeyboardActive: true
            ) == .portraitNormal
        )
        #expect(
            EditorKeyboardLayoutPolicy.effectiveSoftwareKeyboardHeight(
                measuredHeight: 420,
                isHardwareKeyboardActive: true
            ) == 0
        )
        #expect(
            EditorKeyboardLayoutPolicy.effectiveSoftwareKeyboardHeight(
                measuredHeight: 420,
                isHardwareKeyboardActive: false
            ) == 420
        )
    }

    @Test func exposesModeFlagsAndLogValues() {
        #expect(EditorUIMode.landscapeNormal.isLandscape)
        #expect(EditorUIMode.landscapeNormal.isNormal)
        #expect(!EditorUIMode.landscapeNormal.isEditing)
        #expect(EditorUIMode.landscapeEditing.isLandscape)
        #expect(EditorUIMode.landscapeEditing.isEditing)
        #expect(EditorUIMode.portraitNormal.isPortrait)
        #expect(EditorUIMode.portraitNormal.isNormal)
        #expect(EditorUIMode.portraitEditing.isPortrait)
        #expect(EditorUIMode.portraitEditing.isEditing)

        #expect(EditorUIMode.landscapeNormal.logValue == "landscape_normal")
        #expect(EditorUIMode.landscapeEditing.logValue == "landscape_editing")
        #expect(EditorUIMode.portraitNormal.logValue == "portrait_normal")
        #expect(EditorUIMode.portraitEditing.logValue == "portrait_editing")
    }

    // MARK: - Owner 667: keyboard hidden but the layout stayed compressed

    /// The defect state, verbatim from the device log:
    /// `layout_mode == landscape_keyboard_editing` with
    /// `is_keyboard_visible_during_editing == false`, an editing session alive
    /// and `routes_special_navigation_to_text_editing == true`.
    ///
    /// The old recovery was gated on exactly those editing flags, so it never
    /// ran. The mode must now fall back on the keyboard alone.
    @Test func hiddenKeyboardRestoresTheNormalLayoutEvenWithALiveEditingSession() {
        let segmentID = UUID()

        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .editingTimeline(segmentID: segmentID),
                keyboardFocus: .timeline,
                routesTextNavigation: true,
                isSoftwareKeyboardPresented: false
            ) == .landscapeNormal
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padPortraitIntegrated,
                editorMode: .editingSubtitleEditor(segmentID: segmentID),
                keyboardFocus: .subtitleEditor,
                routesTextNavigation: true,
                isSoftwareKeyboardPresented: false
            ) == .portraitNormal
        )
    }

    /// Contract 8 (one truth): `layout_mode` and
    /// `is_keyboard_visible_during_editing` are the same value, so the pair the
    /// owner hit is unrepresentable. Exhaustive over every input combination.
    @Test func layoutModeAndKeyboardVisibilityCanNeverDisagree() {
        let segmentID = UUID()
        let baseModes: [EditorWidgetLayoutMode] = [
            .padLandscape,
            .padPortraitIntegrated,
            .phonePortrait,
            .keyboardFocused
        ]
        let editorModes: [EditorMode] = [
            .normal(selectedID: nil),
            .editingTimeline(segmentID: segmentID),
            .editingSubtitleEditor(segmentID: segmentID)
        ]
        let focuses: [EditorKeyboardFocusContext] = [.none, .timeline, .subtitleEditor]

        for baseMode in baseModes {
            for editorMode in editorModes {
                for focus in focuses {
                    for routes in [false, true] {
                        for presented in [false, true] {
                            for navigationContext in [false, true] {
                                let mode = EditorUIMode.resolve(
                                    baseMode: baseMode,
                                    editorMode: editorMode,
                                    keyboardFocus: focus,
                                    routesTextNavigation: routes,
                                    isSoftwareKeyboardPresented: presented
                                )
                                let layoutMode = VideoTimelineModePresentationPolicy.layoutLogValue(
                                    editorUIMode: mode,
                                    fallback: "normal"
                                )
                                let keyboardVisible = EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                                    editorUIMode: mode,
                                    isSoftwareKeyboardPresented: presented,
                                    hasKeyboardNavigationContext: navigationContext
                                )

                                // The exact pair from the 667 device log.
                                #expect(
                                    !(layoutMode == "landscape_keyboard_editing" && !keyboardVisible)
                                )
                                // ...and its portrait twin.
                                #expect(
                                    !(layoutMode == "portrait_integrated" && !keyboardVisible)
                                )
                                // A hidden keyboard can never produce an editing layout.
                                if !presented {
                                    #expect(mode?.isEditing != true)
                                    #expect(layoutMode == "normal" || mode == nil)
                                }
                                // An editing layout always reports the keyboard.
                                if mode?.isEditing == true {
                                    #expect(keyboardVisible)
                                    #expect(presented)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// "명시적 숨김만": nothing in the layout wiring drops the keyboard. While the
    /// keyboard IS presented, every editing route keeps the editing layout —
    /// the mode never collapses on its own.
    @Test func presentedKeyboardKeepsTheEditingLayoutForEveryEditingRoute() {
        let segmentID = UUID()
        let editingInputs: [(EditorMode, EditorKeyboardFocusContext, Bool)] = [
            (.editingTimeline(segmentID: segmentID), .none, false),
            (.editingSubtitleEditor(segmentID: segmentID), .none, false),
            (.normal(selectedID: nil), .timeline, false),
            (.normal(selectedID: nil), .subtitleEditor, false),
            (.normal(selectedID: nil), .none, true),
            (.editingTimeline(segmentID: segmentID), .timeline, true)
        ]

        for (editorMode, focus, routes) in editingInputs {
            #expect(
                EditorUIMode.resolve(
                    baseMode: .padLandscape,
                    editorMode: editorMode,
                    keyboardFocus: focus,
                    routesTextNavigation: routes,
                    isSoftwareKeyboardPresented: true
                ) == .landscapeEditing
            )
        }
    }

    /// Owner P0-3 ("키보드 알림은 편집모드를 종료할 수 없다"): UIKit's
    /// responder-replacement churn posts a full hide cycle mid-session
    /// (device session 962536F5, 22:44:56.988). While the session is alive
    /// and no explicit hide is pending, the measured collapse is HELD; an
    /// explicit Hide and the hardware-keyboard route apply immediately, and
    /// owner 667's recovery still runs once the settle window expires.
    @Test func keyboardCollapseIsDeferredOnlyForALiveSessionWithoutExplicitHide() {
        #expect(
            EditorKeyboardLayoutPolicy.defersKeyboardCollapse(
                hasEditingSession: true,
                hasPendingExplicitKeyboardHide: false,
                isHardwareKeyboardActive: false
            )
        )
        // The responder's typed Hide is a terminal owner — never held.
        #expect(
            !EditorKeyboardLayoutPolicy.defersKeyboardCollapse(
                hasEditingSession: true,
                hasPendingExplicitKeyboardHide: true,
                isHardwareKeyboardActive: false
            )
        )
        // No session: nothing to protect, 667 recovery applies at once.
        #expect(
            !EditorKeyboardLayoutPolicy.defersKeyboardCollapse(
                hasEditingSession: false,
                hasPendingExplicitKeyboardHide: false,
                isHardwareKeyboardActive: false
            )
        )
        // Hardware keyboard: the software height is already forced to zero.
        #expect(
            !EditorKeyboardLayoutPolicy.defersKeyboardCollapse(
                hasEditingSession: true,
                hasPendingExplicitKeyboardHide: false,
                isHardwareKeyboardActive: true
            )
        )
        // The settle window must outlast the observed 715 ms churn gap.
        #expect(
            EditorKeyboardLayoutPolicy.keyboardCollapseSettleNanoseconds
                > 715_000_000
        )
    }

    /// One threshold, one comparison — the mode, the edit-mode frame layout and
    /// the presentation flag all sit on this boundary.
    @Test func presentedKeyboardUsesOneSharedHeightThreshold() {
        #expect(EditorKeyboardLayoutPolicy.presentedSoftwareKeyboardMinimumHeight == 80)
        #expect(
            !EditorKeyboardLayoutPolicy.isSoftwareKeyboardPresented(
                measuredHeight: 80,
                isHardwareKeyboardActive: false
            )
        )
        #expect(
            EditorKeyboardLayoutPolicy.isSoftwareKeyboardPresented(
                measuredHeight: 80.5,
                isHardwareKeyboardActive: false
            )
        )
        #expect(
            !EditorKeyboardLayoutPolicy.isSoftwareKeyboardPresented(
                measuredHeight: 0,
                isHardwareKeyboardActive: false
            )
        )
        // A hardware keyboard zeroes the software height, so it is never
        // "presented" no matter what the OS reported.
        #expect(
            !EditorKeyboardLayoutPolicy.isSoftwareKeyboardPresented(
                measuredHeight: 420,
                isHardwareKeyboardActive: true
            )
        )
    }

    /// Surfaces with no resolved `EditorUIMode` (phone / keyboard-focused) keep
    /// the measured fallback rather than silently reporting `false`.
    @Test func keyboardVisibilityFallsBackToMeasurementWithoutAResolvedMode() {
        #expect(
            EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: nil,
                isSoftwareKeyboardPresented: true,
                hasKeyboardNavigationContext: true
            )
        )
        #expect(
            !EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: nil,
                isSoftwareKeyboardPresented: true,
                hasKeyboardNavigationContext: false
            )
        )
        #expect(
            !EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: nil,
                isSoftwareKeyboardPresented: false,
                hasKeyboardNavigationContext: true
            )
        )
        // 667: the editing layout cannot be built below the presented-keyboard
        // threshold, so it proves a keyboard on its own and the measurement can
        // no longer contradict it. This is the pair that made 667 possible.
        #expect(
            EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: .landscapeEditing,
                isSoftwareKeyboardPresented: false,
                hasKeyboardNavigationContext: false
            )
        )
        // 668 (owner "편집이 안 됨"): the implication runs ONE way. A normal
        // layout does not prove the absence of a keyboard — the layout lags the
        // keyboard by a rise/fall animation and the editing session survives an
        // explicit hide, so denying a measured keyboard here made
        // `TimelineEditingAvailabilityPolicy` dismiss a live editor.
        #expect(
            EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: .landscapeNormal,
                isSoftwareKeyboardPresented: true,
                hasKeyboardNavigationContext: true
            )
        )
        #expect(
            !EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: .landscapeNormal,
                isSoftwareKeyboardPresented: false,
                hasKeyboardNavigationContext: true
            )
        )
    }

    @Test func textEntryModeSeparatesNormalSoftwareAndHardwareOwnership() {
        #expect(EditorTextEntryMode.resolve(
            isEditingOrRetaining: false,
            isHardwareKeyboardActive: false
        ) == .normal)
        #expect(EditorTextEntryMode.resolve(
            isEditingOrRetaining: true,
            isHardwareKeyboardActive: false
        ) == .softwareKeyboardEditing)
        #expect(EditorTextEntryMode.resolve(
            isEditingOrRetaining: true,
            isHardwareKeyboardActive: true
        ) == .hardwareKeyboardEditing)

        #expect(EditorTextEntryMode.softwareKeyboardEditing.usesSoftwareKeyboardLayout)
        #expect(!EditorTextEntryMode.hardwareKeyboardEditing.usesSoftwareKeyboardLayout)
    }
}
