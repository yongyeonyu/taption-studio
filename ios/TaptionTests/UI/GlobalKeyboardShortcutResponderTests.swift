import Testing
import UIKit
@testable import Taption

@MainActor
struct GlobalKeyboardShortcutResponderTests {
    @Test func remappedChordUsesCatalogSelectorAndDispatchesTheStableActionID() throws {
        let responder = GlobalKeyboardShortcutResponder()
        defer { responder.tearDownForDismantle() }
        let override = KeyboardShortcutCatalog.Override(
            actionID: "play_pause",
            chord: SpecialButtonKeyChord(keyInput: "q", modifiers: [.command])
        )
        var routed: [String] = []
        responder.keyboardShortcutOverrides = [override]
        responder.onRemappableShortcut = { routed.append($0) }

        let command = try #require(responder.keyCommands?.first {
            $0.input == "q" && $0.modifierFlags == [.command]
        })
        #expect(command.discoverabilityTitle == "Play / Pause")
        #expect(command.allowsAutomaticLocalization == false)
        _ = responder.perform(command.action, with: command)
        #expect(routed == ["play_pause"])
        responder.isEditingText = true
        #expect(responder.keyCommands?.contains(where: {
            $0.input == "q" && $0.modifierFlags == [.command]
        }) == false)
        _ = responder.perform(command.action, with: command)
        #expect(routed == ["play_pause"])
    }

    /// Owner 2026-11-07: ⌥[ / ⌥] trim the clip and ⌘⌥← / ⌘⌥→ move it; they used to
    /// reach the marker jump and the subtitle-start nudge.
    @Test func clipTrimAndMoveKeysRouteToTheClipNotMarkersOrBoundaries() {
        #expect(classify(.keyboardOpenBracket, [.alternate]) == .handled("trim_clip_leading"))
        #expect(classify(.keyboardCloseBracket, [.alternate]) == .handled("trim_clip_trailing"))
        #expect(classify(.keyboardLeftArrow, [.command, .alternate]) == .handled("move_clip_previous"))
        #expect(classify(.keyboardRightArrow, [.command, .alternate]) == .handled("move_clip_next"))
        #expect(classify(.keyboardOpenBracket) == .handled("jump_previous_marker"))
        #expect(classify(.keyboardCloseBracket) == .handled("jump_next_marker"))
        #expect(classify(.keyboardM) == .handled("toggle_marker"))
        #expect(classify(.keyboardM, [.command]) != .handled("toggle_marker"))
        #expect(classify(.keyboardRightArrow, [.command]) == .handled("adjust_start_push"))
    }

    @Test func overriddenBuiltInArrowNoLongerUsesItsPreviousRawPressRoute() {
        let input = GlobalKeyboardShortcutRouteInput(
            keyName: "left",
            keyCode: .keyboardLeftArrow,
            modifiers: [.control]
        )
        let defaultRoute = GlobalKeyboardShortcutRouteClassifier.route(input: input, isEditing: false)
        let mappedRoute = GlobalKeyboardShortcutRouteClassifier.route(
            input: input,
            isEditing: false,
            overrides: [
                .init(
                    actionID: "adjust_start_pull",
                    chord: SpecialButtonKeyChord(keyInput: "u", modifiers: [.command])
                )
            ]
        )
        #expect(defaultRoute == .handled("adjust_start_pull"))
        #expect(mappedRoute == .ignored)
    }

    @Test func shiftHorizontalMergeCommandsRespectPopupAndEditingOwnership() throws {
        let responder = GlobalKeyboardShortcutResponder()
        var targets: [Bool] = []
        responder.onRequestSubtitleOverwrite = { targets.append($0) }
        defer { responder.tearDownForDismantle() }
        for (input, previous) in [(UIKeyCommand.inputLeftArrow, true), (UIKeyCommand.inputRightArrow, false)] {
            let command = try #require(responder.keyCommands?.first {
                $0.input == input && $0.modifierFlags == [.shift]
            })
            #expect(command.wantsPriorityOverSystemBehavior)
            _ = responder.perform(command.action, with: command)
            #expect(targets.last == previous)
            responder.isSubtitleMergePopupPresented = true
            _ = responder.perform(command.action, with: command)
            responder.isSubtitleMergePopupPresented = false
        }
        #expect(targets == [true, false])
        let up = try #require(responder.keyCommands?.first {
            $0.input == UIKeyCommand.inputLeftArrow && $0.modifierFlags == [.shift]
        })
        responder.isEditingText = true
        _ = responder.perform(up.action, with: up)
        responder.isEditingText = false
        responder.isSubtitleSplitPopupPresented = true
        _ = responder.perform(up.action, with: up)
        #expect(targets == [true, false])
    }

    @Test func mergePopupCanAcquireShortcutFocusFromItsOutgoingTextInput() throws {
        #expect(!GlobalKeyboardShortcutResponder.hasBlockingForeignTextInputFirstResponder(
            hasForeignTextInputFirstResponder: true,
            isSubtitleSplitPopupPresented: false,
            isSubtitleMergePopupPresented: true
        ))
        #expect(GlobalKeyboardShortcutResponder.hasBlockingForeignTextInputFirstResponder(
            hasForeignTextInputFirstResponder: true,
            isSubtitleSplitPopupPresented: false,
            isSubtitleMergePopupPresented: false
        ))

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let controller = UIViewController()
        window.rootViewController = controller
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
        let responder = GlobalKeyboardShortcutResponder()
        controller.view.addSubview(textView)
        controller.view.addSubview(responder)
        let navigation = EditorTextInputNavigationController()
        let segmentID = UUID()
        var userHideRequests = 0
        textView.shouldBlockResignFirstResponder = {
            navigation.shouldBlockKeyboardResignDuringNavigation(
                for: segmentID, keepsPersistentSoftwareKeyboardSession: true
            )
        }
        textView.shouldTreatBlockedResignAsUserKeyboardDismiss = {
            navigation.shouldClassifyBlockedResignAsUserKeyboardDismiss
        }
        textView.onUserRequestedKeyboardDismiss = {
            userHideRequests += 1
            return false
        }
        responder.performMergePopupFocusHandoff = { claimFocus in
            navigation.performTextViewFocusHandoff(to: segmentID, claimFocus)
        }
        window.makeKeyAndVisible()
        defer {
            responder.tearDownForDismantle()
            window.isHidden = true
        }
        #expect(textView.becomeFirstResponder())
        responder.applyRepresentableFocusPolicy()
        #expect(textView.isFirstResponder)
        #expect(!responder.isFirstResponder)
        responder.isSubtitleMergePopupPresented = true
        responder.applyRepresentableFocusPolicy()
        #expect(responder.isFirstResponder)
        #expect(!textView.isFirstResponder)
        #expect(userHideRequests == 0)
        var confirmations = 0
        var cancellations = 0
        responder.onConfirmSubtitleMergePopup = { confirmations += 1 }
        responder.onEscapePressed = { cancellations += 1 }
        for input in ["\r", UIKeyCommand.inputEscape] {
            let command = try #require(responder.keyCommands?.first {
                $0.input == input && $0.modifierFlags.isEmpty
            })
            _ = responder.perform(command.action, with: command)
        }
        #expect(confirmations == 1)
        #expect(cancellations == 1)
        #expect(navigation.shouldBlockKeyboardResignDuringNavigation(
            for: segmentID, keepsPersistentSoftwareKeyboardSession: true
        ))
    }

    @Test func modeToggleRejectsExpiredOrAmbiguousContact() {
        for active in [false, true] {
            for token in [false, true] {
                for singleTouch in [false, true] {
                    #expect(VideoTransportHoldLifecyclePolicy.canStartModeToggle(
                        isPressActive: active,
                        hasActivePressToken: token,
                        hasSingleNativeTouch: singleTouch
                    ) == (active && token && singleTouch))
                }
            }
        }
    }

    @Test func modeAndSessionChangesAndEmptyCancellationStopRepeat() {
        let responder = GlobalKeyboardShortcutResponder()
        func startRepeat() {
            _ = responder.handleShortcutKeyBegan(
                keyName: "right", keyCode: .keyboardRightArrow, modifiers: []
            )
            #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardRightArrow)
        }
        startRepeat()
        responder.editorModeDescription = "clip-edit"
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)
        startRepeat()
        responder.keyboardLifecycleID = UUID()
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)
        startRepeat()
        responder.pressesCancelled([], with: nil)
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)
        responder.tearDownForDismantle()
    }

    @Test func heldHorizontalArrowsAccelerateWithoutChangingSingleTapPrecision() {
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.horizontalFrameStride(
                repeatTick: 0
            ) == 2
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.horizontalFrameStride(
                repeatTick: 11
            ) == 2
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.horizontalFrameStride(
                repeatTick: 12
            ) == 5
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.horizontalFrameStride(
                repeatTick: 31
            ) == 5
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.horizontalFrameStride(
                repeatTick: 32
            ) == 10
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.boundaryFrameStride(
                repeatTick: 0
            ) == 2
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.boundaryFrameStride(
                repeatTick: 12
            ) == 5
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.boundaryFrameStride(
                repeatTick: 32
            ) == 10
        )
    }

    @Test func heldVerticalAndSplitArrowsAccelerateInBoundedSteps() {
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.verticalSelectionStride(
                repeatTick: 0
            ) == 1
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.verticalSelectionStride(
                repeatTick: 12
            ) == 2
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.verticalSelectionStride(
                repeatTick: 32
            ) == 3
        )
        #expect(
            GlobalKeyboardArrowHoldAccelerationPolicy.splitCharacterStride(
                repeatTick: 32
            ) == 3
        )
    }

    @Test func teardownClearsShortcutCallbacks() {
        let responder = GlobalKeyboardShortcutResponder()

        responder.onPlayPause = {}
        responder.onDeleteSelected = {}
        responder.onEditSelected = {}
        responder.onAdjustStart = { _, _ in }
        responder.onAdjustEnd = { _, _ in }
        responder.onStepFrame = { _ in }
        responder.onMoveUp = {}
        responder.onMoveDown = {}
        responder.onTabPressed = {}

        responder.tearDownForDismantle()

        #expect(responder.onPlayPause == nil)
        #expect(responder.onDeleteSelected == nil)
        #expect(responder.onEditSelected == nil)
        #expect(responder.onAdjustStart == nil)
        #expect(responder.onAdjustEnd == nil)
        #expect(responder.onStepFrame == nil)
        #expect(responder.onMoveUp == nil)
        #expect(responder.onMoveDown == nil)
        #expect(responder.onTabPressed == nil)
    }

    @Test func focusDecisionSeparatesWindowEditingAndResponderState() {
        #expect(
            GlobalKeyboardShortcutResponder.focusDecision(
                isEditing: false,
                hasWindow: true,
                isFirstResponder: false
            ) == .become
        )
        #expect(
            GlobalKeyboardShortcutResponder.focusDecision(
                isEditing: false,
                hasWindow: false,
                isFirstResponder: false
            ) == .skip(reason: "no_window")
        )
        #expect(
            GlobalKeyboardShortcutResponder.focusDecision(
                isEditing: false,
                hasWindow: true,
                isFirstResponder: true
            ) == .skip(reason: "already_first_responder")
        )
        #expect(
            GlobalKeyboardShortcutResponder.focusDecision(
                isEditing: true,
                hasWindow: true,
                isFirstResponder: true
            ) == .resign
        )
        #expect(
            GlobalKeyboardShortcutResponder.focusDecision(
                isEditing: true,
                hasWindow: true,
                isFirstResponder: false
            ) == .skip(reason: "is_editing")
        )
        #expect(
            GlobalKeyboardShortcutResponder.focusDecision(
                isEditing: false,
                hasWindow: true,
                isFirstResponder: false,
                suppressesFocusAcquisitionForKeyboardDismissal: true
            ) == .skip(reason: "terminal_keyboard_dismissal_in_flight")
        )
        #expect(
            GlobalKeyboardShortcutResponder.focusDecision(
                isEditing: false,
                hasWindow: true,
                isFirstResponder: true,
                suppressesFocusAcquisitionForKeyboardDismissal: true
            ) == .resign
        )
    }

    @Test func firstResponderProbeResolvesDominantOwner() {
        #expect(
            GlobalKeyboardFirstResponderProbe(
                shortcutResponderIsFirstResponder: true,
                retentionFieldIsFirstResponder: true,
                activeTextViewIsFirstResponder: true,
                isKeyboardRetentionActive: true
            ).resolvedOwner == "shortcut"
        )
        #expect(
            GlobalKeyboardFirstResponderProbe(
                shortcutResponderIsFirstResponder: false,
                retentionFieldIsFirstResponder: true,
                activeTextViewIsFirstResponder: true,
                isKeyboardRetentionActive: true
            ).resolvedOwner == "retention_field"
        )
        #expect(
            GlobalKeyboardFirstResponderProbe(
                shortcutResponderIsFirstResponder: false,
                retentionFieldIsFirstResponder: false,
                activeTextViewIsFirstResponder: true,
                isKeyboardRetentionActive: false
            ).resolvedOwner == "text_view"
        )
        #expect(GlobalKeyboardFirstResponderProbe.unavailable.resolvedOwner == "none_or_system")
    }

    @Test func keyCommandSpaceStillRoutesPlayback() {
        let responder = GlobalKeyboardShortcutResponder()
        var playPauseCount = 0
        responder.onPlayPause = { playPauseCount += 1 }

        #expect(
            responder.keyCommands?.contains { command in
                command.input == " " && command.modifierFlags.isEmpty
            } == true
        )
        responder.triggerSpacebarShortcutForTesting()

        #expect(playPauseCount == 1)
    }

    @Test func modifiedClipCommandsRouteFromGlobalKeyboardResponder() {
        let responder = GlobalKeyboardShortcutResponder()
        var commands: [NLEClipKeyboardCommand] = []
        responder.onNLEClipCommand = { commands.append($0) }

        let expectedCommands: [(String, UIKeyModifierFlags)] = [
            ("b", [.command]),
            ("[", [.alternate]),
            ("]", [.alternate]),
            (UIKeyCommand.inputLeftArrow, [.command, .alternate]),
            (UIKeyCommand.inputRightArrow, [.command, .alternate])
        ]
        for (input, modifiers) in expectedCommands {
            #expect(
                responder.keyCommands?.contains {
                    $0.input == input
                        && $0.modifierFlags == modifiers
                        && $0.wantsPriorityOverSystemBehavior
                } == true
            )
        }

        responder.triggerNLEClipCommandForTesting(.splitAtPlayhead)
        responder.triggerNLEClipCommandForTesting(.trimLeadingToPlayhead)
        responder.triggerNLEClipCommandForTesting(.trimTrailingToPlayhead)
        responder.triggerNLEClipCommandForTesting(.movePrevious)
        responder.triggerNLEClipCommandForTesting(.moveNext)

        #expect(commands.map(\.rawValue) == NLEClipKeyboardCommand.allTestRawValues)
    }

    @Test func subtitleSplitPopupClaimsPriorityArrowAndEnterRoutes() {
        let responder = GlobalKeyboardShortcutResponder()
        var playheadAdjustments: [Int] = []
        var confirmationCount = 0
        responder.isEditingText = true
        responder.isSubtitleSplitPopupPresented = true
        responder.onAdjustSubtitleSplitPlayhead = {
            playheadAdjustments.append($0)
        }
        responder.onConfirmSubtitleSplit = {
            confirmationCount += 1
        }

        let commands = responder.keyCommands ?? []
        for input in [
            UIKeyCommand.inputLeftArrow,
            UIKeyCommand.inputRightArrow,
            "\r"
        ] {
            #expect(
                commands.contains { command in
                    command.input == input
                        && command.modifierFlags.isEmpty
                        && command.wantsPriorityOverSystemBehavior
                }
            )
        }
        #expect(!commands.contains { $0.input == " " })

        responder.triggerSubtitleSplitPlayheadAdjustmentForTesting(-1)
        responder.triggerSubtitleSplitPlayheadAdjustmentForTesting(1)
        responder.triggerSubtitleSplitConfirmationForTesting()

        #expect(playheadAdjustments == [-1, 1])
        #expect(confirmationCount == 1)
    }

    @Test func subtitleSplitPopupOverridesOnlyItsOutgoingTextResponder() {
        #expect(
            GlobalKeyboardShortcutResponder
                .hasBlockingForeignTextInputFirstResponder(
                    hasForeignTextInputFirstResponder: true,
                    isSubtitleSplitPopupPresented: false
                )
        )
        #expect(
            !GlobalKeyboardShortcutResponder
                .hasBlockingForeignTextInputFirstResponder(
                    hasForeignTextInputFirstResponder: true,
                    isSubtitleSplitPopupPresented: true
                )
        )
    }

    @Test func physicalShortcutPressPublishesHardwareKeyboardActivity() {
        let responder = GlobalKeyboardShortcutResponder()
        var activitySources: [String] = []
        let observer = NotificationCenter.default.addObserver(
            forName: .taptionHardwareKeyboardActivity,
            object: nil,
            queue: nil
        ) { notification in
            activitySources.append(notification.userInfo?["source"] as? String ?? "")
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        _ = responder.handleShortcutKeyBegan(
            keyName: "left",
            keyCode: .keyboardLeftArrow,
            modifiers: []
        )

        #expect(activitySources == ["shortcut_press"])
    }

    @Test func syntheticPressRouteSeamCoversKeyboardDispatchTable() {
        let responder = GlobalKeyboardShortcutResponder()
        var playPauseCount = 0
        var deleteCount = 0
        var editCount = 0
        var tabCount = 0
        var frameSteps: [Int] = []
        var verticalMoves: [String] = []
        var startAdjustments: [String] = []
        var endAdjustments: [String] = []
        var jumpDirections: [String] = []
        responder.onPlayPause = { playPauseCount += 1 }
        responder.onDeleteSelected = { deleteCount += 1 }
        responder.onEditSelected = { editCount += 1 }
        responder.onTabPressed = { tabCount += 1 }
        responder.onStepFrame = { frameSteps.append($0) }
        responder.onMoveUp = { verticalMoves.append("up") }
        responder.onMoveDown = { verticalMoves.append("down") }
        responder.onAdjustStart = { push, frameCount in
            startAdjustments.append("\(push ? "push" : "pull"):\(frameCount)")
        }
        responder.onAdjustEnd = { push, frameCount in
            endAdjustments.append("\(push ? "push" : "pull"):\(frameCount)")
        }
        responder.onJumpBackward = { jumpDirections.append("backward") }
        responder.onJumpForward = { jumpDirections.append("forward") }

        #expect(
            responder.keyCommands?.contains { command in
                command.input == " " && command.modifierFlags.isEmpty
            } == true
        )
        responder.triggerSpacebarShortcutForTesting()
        #expect(playPauseCount == 1)

        #expect(begin(responder, "f2", .keyboardF2) == .handled("edit_selected"))
        #expect(begin(responder, "delete", .keyboardDeleteOrBackspace) == .handled("delete_selected"))
        #expect(begin(responder, "forward_delete", .keyboardDeleteForward) == .handled("delete_selected"))
        #expect(begin(responder, "tab", .keyboardTab) == .handled("tab"))
        #expect(editCount == 1)
        #expect(deleteCount == 2)
        #expect(tabCount == 1)

        #expect(begin(responder, "left", .keyboardLeftArrow) == .handled("step_frame_left"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardLeftArrow)
        #expect(begin(responder, "left", .keyboardLeftArrow) == .handled("step_frame_left"))
        #expect(frameSteps == [-1])
        #expect(end(responder, "left", .keyboardLeftArrow) == .ignored)
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)

        #expect(begin(responder, "right", .keyboardRightArrow) == .handled("step_frame_right"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardRightArrow)
        #expect(begin(responder, "right", .keyboardRightArrow) == .handled("step_frame_right"))
        #expect(frameSteps == [-1, 1])
        #expect(cancel(responder, "right", .keyboardRightArrow) == .ignored)
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)

        #expect(begin(responder, "up", .keyboardUpArrow) == .handled("move_up"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardUpArrow)
        #expect(begin(responder, "up", .keyboardUpArrow) == .handled("move_up"))
        #expect(verticalMoves == ["up"])
        #expect(end(responder, "up", .keyboardUpArrow) == .ignored)
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)

        #expect(begin(responder, "down", .keyboardDownArrow) == .handled("move_down"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardDownArrow)
        #expect(begin(responder, "down", .keyboardDownArrow) == .handled("move_down"))
        #expect(verticalMoves == ["up", "down"])
        #expect(cancel(responder, "down", .keyboardDownArrow) == .ignored)
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)

        #expect(begin(responder, "left", .keyboardLeftArrow, [.control]) == .handled("adjust_start_pull"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardLeftArrow)
        #expect(end(responder, "left", .keyboardLeftArrow, [.control]) == .ignored)
        #expect(begin(responder, "right", .keyboardRightArrow, [.control]) == .handled("adjust_start_push"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardRightArrow)
        #expect(end(responder, "right", .keyboardRightArrow, [.control]) == .ignored)
        #expect(begin(responder, "left", .keyboardLeftArrow, [.command]) == .handled("adjust_start_pull"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardLeftArrow)
        #expect(end(responder, "left", .keyboardLeftArrow, [.command]) == .ignored)
        #expect(begin(responder, "right", .keyboardRightArrow, [.command]) == .handled("adjust_start_push"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardRightArrow)
        #expect(end(responder, "right", .keyboardRightArrow, [.command]) == .ignored)
        #expect(begin(responder, "left", .keyboardLeftArrow, [.shift]) == .ignored)
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)
        #expect(begin(responder, "right", .keyboardRightArrow, [.shift]) == .ignored)
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)
        #expect(begin(responder, "left", .keyboardLeftArrow, [.alternate]) == .handled("adjust_end_pull"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardLeftArrow)
        #expect(end(responder, "left", .keyboardLeftArrow, [.alternate]) == .ignored)
        #expect(begin(responder, "right", .keyboardRightArrow, [.alternate]) == .handled("adjust_end_push"))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardRightArrow)
        #expect(end(responder, "right", .keyboardRightArrow, [.alternate]) == .ignored)
        #expect(startAdjustments == ["pull:1", "push:1", "pull:1", "push:1"])
        #expect(endAdjustments == ["pull:1", "push:1"])
        #expect(jumpDirections.isEmpty)
        #expect(frameSteps == [-1, 1])
        #expect(verticalMoves == ["up", "down"])

        responder.isEditingText = true
        #expect(
            responder.keyCommands?.contains { $0.input == UIKeyCommand.inputEscape } == true
        )
        #expect(
            responder.keyCommands?.contains { $0.input == " " } != true
        )
        responder.triggerSpacebarShortcutForTesting()
        #expect(begin(responder, "f2", .keyboardF2) == .ignored)
        #expect(begin(responder, "delete", .keyboardDeleteOrBackspace, [.control]) == .ignored)
        #expect(begin(responder, "tab", .keyboardTab) == .ignored)
        #expect(begin(responder, "left", .keyboardLeftArrow) == .ignored)
        #expect(begin(responder, "right", .keyboardRightArrow, [.control]) == .ignored)
        #expect(begin(responder, "up", .keyboardUpArrow) == .ignored)
        #expect(begin(responder, "down", .keyboardDownArrow) == .ignored)
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)
        #expect(playPauseCount == 1)
        #expect(editCount == 1)
        #expect(deleteCount == 2)
        #expect(tabCount == 1)
        #expect(frameSteps == [-1, 1])
        #expect(verticalMoves == ["up", "down"])
        #expect(startAdjustments == ["pull:1", "push:1", "pull:1", "push:1"])
        #expect(endAdjustments == ["pull:1", "push:1"])
        #expect(jumpDirections.isEmpty)

        responder.tearDownForDismantle()
    }

    @Test func editingModeDisablesGlobalShortcutDispatchAndResetsRepeat() {
        let responder = GlobalKeyboardShortcutResponder()
        var playPauseCount = 0
        var deleteCount = 0
        var editCount = 0
        var tabCount = 0
        var frameSteps: [Int] = []
        var verticalMoves: [String] = []
        var startAdjustments: [Bool] = []
        var endAdjustments: [Bool] = []
        responder.onPlayPause = { playPauseCount += 1 }
        responder.onDeleteSelected = { deleteCount += 1 }
        responder.onEditSelected = { editCount += 1 }
        responder.onTabPressed = { tabCount += 1 }
        responder.onStepFrame = { frameSteps.append($0) }
        responder.onMoveUp = { verticalMoves.append("up") }
        responder.onMoveDown = { verticalMoves.append("down") }
        responder.onAdjustStart = { push, _ in startAdjustments.append(push) }
        responder.onAdjustEnd = { push, _ in endAdjustments.append(push) }

        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: []
            ) == .handled("step_frame_left")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: []
            ) == .handled("step_frame_left")
        )
        #expect(frameSteps == [-1])

        responder.isEditingText = true
        #expect(
            responder.keyCommands?.contains { command in
                command.input == " " && command.modifierFlags.isEmpty
            } != true
        )
        responder.triggerSpacebarShortcutForTesting()
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "delete",
                keyCode: .keyboardDeleteOrBackspace,
                modifiers: [.control]
            ) == .ignored
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "f2",
                keyCode: .keyboardF2,
                modifiers: []
            ) == .ignored
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "tab",
                keyCode: .keyboardTab,
                modifiers: []
            ) == .ignored
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: []
            ) == .ignored
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "up",
                keyCode: .keyboardUpArrow,
                modifiers: []
            ) == .ignored
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "down",
                keyCode: .keyboardDownArrow,
                modifiers: []
            ) == .ignored
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: [.shift]
            ) == .ignored
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: [.alternate]
            ) == .ignored
        )

        #expect(playPauseCount == 0)
        #expect(deleteCount == 0)
        #expect(editCount == 0)
        #expect(tabCount == 0)
        #expect(frameSteps == [-1])
        #expect(verticalMoves.isEmpty)
        #expect(startAdjustments.isEmpty)
        #expect(endAdjustments.isEmpty)

        responder.isEditingText = false
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: []
            ) == .handled("step_frame_left")
        )
        #expect(frameSteps == [-1, -1])
        responder.tearDownForDismantle()
    }

    @Test func dispatchesDiscreteShortcutRoutes() {
        let responder = GlobalKeyboardShortcutResponder()
        var deleteCount = 0
        var editCount = 0
        var tabCount = 0
        responder.onDeleteSelected = { deleteCount += 1 }
        responder.onEditSelected = { editCount += 1 }
        responder.onTabPressed = { tabCount += 1 }

        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "delete",
                keyCode: .keyboardDeleteOrBackspace,
                modifiers: [.control]
            ) == .handled("delete_selected")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "f2",
                keyCode: .keyboardF2,
                modifiers: []
            ) == .handled("edit_selected")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "tab",
                keyCode: .keyboardTab,
                modifiers: []
            ) == .handled("tab")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "forward_delete",
                keyCode: .keyboardDeleteForward,
                modifiers: [.control]
            ) == .handled("delete_selected")
        )

        #expect(deleteCount == 2)
        #expect(editCount == 1)
        #expect(tabCount == 1)
    }

    @Test func dispatchesBoundaryModifierArrows() {
        let responder = GlobalKeyboardShortcutResponder()
        var startAdjustments: [Bool] = []
        var endAdjustments: [Bool] = []
        var jumpDirections: [String] = []
        responder.onAdjustStart = { push, _ in startAdjustments.append(push) }
        responder.onAdjustEnd = { push, _ in endAdjustments.append(push) }
        responder.onJumpBackward = { jumpDirections.append("backward") }
        responder.onJumpForward = { jumpDirections.append("forward") }

        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: [.shift]
            ) == .ignored
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: [.shift]
            ) == .ignored
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: [.control]
            ) == .handled("adjust_start_push")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: [.alternate]
            ) == .handled("adjust_end_pull")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: [.alternate]
            ) == .handled("adjust_end_push")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: [.command]
            ) == .handled("adjust_start_pull")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: [.command]
            ) == .handled("adjust_start_push")
        )

        #expect(startAdjustments == [true, false, true])
        #expect(endAdjustments == [false, true])
        #expect(jumpDirections.isEmpty)
    }

    @Test func plainArrowsDispatchOnceUntilEndedOrCancelled() {
        let responder = GlobalKeyboardShortcutResponder()
        var frameSteps: [Int] = []
        var verticalMoves: [String] = []
        responder.onStepFrame = { frameSteps.append($0) }
        responder.onMoveUp = { verticalMoves.append("up") }
        responder.onMoveDown = { verticalMoves.append("down") }

        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: []
            ) == .handled("step_frame_left")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: []
            ) == .handled("step_frame_left")
        )
        #expect(frameSteps == [-1])

        responder.handleShortcutKeyEnded(
            keyName: "left",
            keyCode: .keyboardLeftArrow,
            modifiers: [],
            phase: "ended"
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: []
            ) == .handled("step_frame_left")
        )
        #expect(frameSteps == [-1, -1])
        responder.handleShortcutKeyEnded(
            keyName: "left",
            keyCode: .keyboardLeftArrow,
            modifiers: [],
            phase: "cancelled"
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "left",
                keyCode: .keyboardLeftArrow,
                modifiers: []
            ) == .handled("step_frame_left")
        )
        #expect(frameSteps == [-1, -1, -1])
        responder.handleShortcutKeyEnded(
            keyName: "left",
            keyCode: .keyboardLeftArrow,
            modifiers: [],
            phase: "ended"
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: []
            ) == .handled("step_frame_right")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: []
            ) == .handled("step_frame_right")
        )
        #expect(frameSteps == [-1, -1, -1, 1])
        responder.handleShortcutKeyEnded(
            keyName: "right",
            keyCode: .keyboardRightArrow,
            modifiers: [],
            phase: "cancelled"
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: []
            ) == .handled("step_frame_right")
        )
        #expect(frameSteps == [-1, -1, -1, 1, 1])
        responder.handleShortcutKeyEnded(
            keyName: "right",
            keyCode: .keyboardRightArrow,
            modifiers: [],
            phase: "ended"
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "up",
                keyCode: .keyboardUpArrow,
                modifiers: []
            ) == .handled("move_up")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "up",
                keyCode: .keyboardUpArrow,
                modifiers: []
            ) == .handled("move_up")
        )
        #expect(verticalMoves == ["up"])
        responder.handleShortcutKeyEnded(
            keyName: "up",
            keyCode: .keyboardUpArrow,
            modifiers: [],
            phase: "ended"
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "up",
                keyCode: .keyboardUpArrow,
                modifiers: []
            ) == .handled("move_up")
        )
        #expect(verticalMoves == ["up", "up"])
        responder.handleShortcutKeyEnded(
            keyName: "up",
            keyCode: .keyboardUpArrow,
            modifiers: [],
            phase: "cancelled"
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "up",
                keyCode: .keyboardUpArrow,
                modifiers: []
            ) == .handled("move_up")
        )
        #expect(verticalMoves == ["up", "up", "up"])
        responder.handleShortcutKeyEnded(
            keyName: "up",
            keyCode: .keyboardUpArrow,
            modifiers: [],
            phase: "ended"
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "down",
                keyCode: .keyboardDownArrow,
                modifiers: []
            ) == .handled("move_down")
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "down",
                keyCode: .keyboardDownArrow,
                modifiers: []
            ) == .handled("move_down")
        )
        #expect(verticalMoves == ["up", "up", "up", "down"])
        responder.handleShortcutKeyEnded(
            keyName: "down",
            keyCode: .keyboardDownArrow,
            modifiers: [],
            phase: "cancelled"
        )
        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "down",
                keyCode: .keyboardDownArrow,
                modifiers: []
            ) == .handled("move_down")
        )

        #expect(frameSteps == [-1, -1, -1, 1, 1])
        #expect(verticalMoves == ["up", "up", "up", "down", "down"])
        responder.tearDownForDismantle()
    }

    @Test func routeClassifierCoversFullDispatchMatrixWithoutUIView() {
        // Discrete routes.
        #expect(classify(.keyboardDeleteOrBackspace, [.control]) == .handled("delete_selected"))
        #expect(classify(.keyboardDeleteForward, [.control]) == .handled("delete_selected"))
        #expect(classify(.keyboardDeleteOrBackspace) == .handled("delete_selected"))
        #expect(classify(.keyboardDeleteForward) == .handled("delete_selected"))
        #expect(classify(.keyboardF2) == .handled("edit_selected"))
        #expect(classify(.keyboardF2, [.shift]) == .handled("edit_selected"))
        #expect(classify(.keyboardTab) == .handled("tab"))
        #expect(classify(.keyboardM) == .handled("toggle_marker"))
        #expect(classify(.keyboardOpenBracket) == .handled("jump_previous_marker"))
        #expect(classify(.keyboardCloseBracket) == .handled("jump_next_marker"))
        #expect(classify(.keyboardZ, [.command]) == .handled("undo_subtitle_edit"))
        #expect(classify(.keyboardZ, [.command, .shift]) == .handled("redo_subtitle_edit"))
        #expect(classify(.keyboardY, [.command]) == .handled("redo_subtitle_edit"))

        // Left-arrow modifier matrix.
        #expect(classify(.keyboardLeftArrow, [.control]) == .handled("adjust_start_pull"))
        #expect(classify(.keyboardLeftArrow, [.command]) == .handled("adjust_start_pull"))
        #expect(classify(.keyboardLeftArrow, [.shift]) == .ignored)
        #expect(classify(.keyboardLeftArrow, [.alternate]) == .handled("adjust_end_pull"))
        #expect(classify(.keyboardLeftArrow) == .handled("step_frame_left"))
        #expect(classify(.keyboardLeftArrow, [.control, .shift]) == .handled("adjust_start_pull"))
        #expect(classify(.keyboardLeftArrow, [.alternate, .shift]) == .handled("adjust_end_pull"))

        // Right-arrow modifier matrix.
        #expect(classify(.keyboardRightArrow, [.control]) == .handled("adjust_start_push"))
        #expect(classify(.keyboardRightArrow, [.command]) == .handled("adjust_start_push"))
        #expect(classify(.keyboardRightArrow, [.shift]) == .ignored)
        #expect(classify(.keyboardRightArrow, [.alternate]) == .handled("adjust_end_push"))
        #expect(classify(.keyboardRightArrow) == .handled("step_frame_right"))
        #expect(classify(.keyboardRightArrow, [.control, .command]) == .handled("adjust_start_push"))

        // Up/Down only respond to unmodified presses; any relevant modifier is ignored.
        #expect(classify(.keyboardUpArrow) == .handled("move_up"))
        #expect(classify(.keyboardDownArrow) == .handled("move_down"))
        #expect(classify(.keyboardUpArrow, [.shift]) == .ignored)
        #expect(classify(.keyboardUpArrow, [.control]) == .ignored)
        #expect(classify(.keyboardUpArrow, [.command]) == .ignored)
        #expect(classify(.keyboardUpArrow, [.alternate]) == .ignored)
        #expect(classify(.keyboardDownArrow, [.shift]) == .ignored)
        #expect(classify(.keyboardDownArrow, [.control]) == .ignored)

        // Unmapped keys fall through to ignored.
        #expect(classify(.keyboardA) == .ignored)
        #expect(classify(.keyboardReturnOrEnter) == .ignored)

        // Editing mode keeps document history shortcuts but suppresses global
        // transport/edit routes.
        #expect(classify(.keyboardZ, [.command], isEditing: true) == .handled("undo_subtitle_edit"))
        #expect(classify(.keyboardY, [.command], isEditing: true) == .handled("redo_subtitle_edit"))
        #expect(classify(.keyboardDeleteOrBackspace, [.control], isEditing: true) == .ignored)
        #expect(classify(.keyboardF2, isEditing: true) == .ignored)
        #expect(classify(.keyboardTab, isEditing: true) == .ignored)
        #expect(classify(.keyboardM, isEditing: true) == .ignored)
        #expect(classify(.keyboardOpenBracket, isEditing: true) == .ignored)
        #expect(classify(.keyboardCloseBracket, isEditing: true) == .ignored)
        #expect(classify(.keyboardLeftArrow, isEditing: true) == .ignored)
        #expect(classify(.keyboardRightArrow, [.control], isEditing: true) == .ignored)
        #expect(classify(.keyboardUpArrow, isEditing: true) == .ignored)
        #expect(classify(.keyboardDownArrow, isEditing: true) == .ignored)
    }

    @Test func touchFrameStepHoldAcceleratesMonotonicallyAndResetsPerPress() {
        let initial = VideoTransportHoldAccelerationPolicy.repeatIntervalNanoseconds(repeatTick: 0)
        let medium = VideoTransportHoldAccelerationPolicy.repeatIntervalNanoseconds(repeatTick: 12)
        let fast = VideoTransportHoldAccelerationPolicy.repeatIntervalNanoseconds(repeatTick: 32)
        let fastest = VideoTransportHoldAccelerationPolicy.repeatIntervalNanoseconds(repeatTick: 64)

        #expect(initial > medium)
        #expect(medium > fast)
        #expect(fast > fastest)
        #expect(
            VideoTransportHoldAccelerationPolicy.repeatIntervalNanoseconds(repeatTick: 0)
                == initial
        )
    }

    @Test func touchFrameStepHoldRequiresTheCurrentSinglePress() {
        #expect(VideoTransportHoldLifecyclePolicy.acceptsContact(isPressActive: false))
        #expect(!VideoTransportHoldLifecyclePolicy.acceptsContact(isPressActive: true))

        let admitted = VideoTransportHoldLifecyclePolicy.canStartFastScan(
            isEnabled: true,
            hasLongPressAction: true,
            isPressActive: true,
            hasActivePressToken: true,
            hasRepeatTask: false
        )
        #expect(admitted)
        #expect(
            !VideoTransportHoldLifecyclePolicy.canStartFastScan(
                isEnabled: true,
                hasLongPressAction: true,
                isPressActive: true,
                hasActivePressToken: true,
                hasRepeatTask: false,
                hasSingleNativeTouch: false
            )
        )

        // A release/cancel or a late recognizer callback has no active press.
        #expect(
            !VideoTransportHoldLifecyclePolicy.canStartFastScan(
                isEnabled: true,
                hasLongPressAction: true,
                isPressActive: false,
                hasActivePressToken: false,
                hasRepeatTask: false
            )
        )
        // A competing touch cannot replace the already admitted press.
        #expect(
            !VideoTransportHoldLifecyclePolicy.canStartFastScan(
                isEnabled: true,
                hasLongPressAction: true,
                isPressActive: true,
                hasActivePressToken: false,
                hasRepeatTask: false
            )
        )
        #expect(
            !VideoTransportHoldLifecyclePolicy.canStartFastScan(
                isEnabled: true,
                hasLongPressAction: true,
                isPressActive: true,
                hasActivePressToken: true,
                hasRepeatTask: true
            )
        )
    }

    @Test func touchFrameStepHoldStopsWhenReleaseCancelsOrReplacesItsPress() {
        let firstPress = "first"
        let secondPress = "second"
        var dispatchedSteps = 0

        func dispatchStep(
            activePressToken: String?,
            candidatePressToken: String?,
            isPressActive: Bool
        ) {
            guard VideoTransportHoldLifecyclePolicy.ownsPress(
                activePressToken: activePressToken,
                candidatePressToken: candidatePressToken,
                isPressActive: isPressActive
            ) else { return }
            dispatchedSteps += 1
        }

        dispatchStep(
            activePressToken: firstPress,
            candidatePressToken: firstPress,
            isPressActive: true
        )
        // A cancelled/released gesture cannot run another repeat tick.
        dispatchStep(
            activePressToken: firstPress,
            candidatePressToken: firstPress,
            isPressActive: false
        )
        // A new contact cannot revive the old task's captured token.
        dispatchStep(
            activePressToken: secondPress,
            candidatePressToken: firstPress,
            isPressActive: true
        )
        dispatchStep(
            activePressToken: secondPress,
            candidatePressToken: secondPress,
            isPressActive: true
        )
        #expect(dispatchedSteps == 2)
    }

    @Test func nativeTouchLifecycleRejectsASecondIdentityAndCancelsRepeat() {
        final class TouchProbe {}
        let firstProbe = TouchProbe()
        let secondProbe = TouchProbe()
        let firstTouchID = ObjectIdentifier(firstProbe)
        let secondTouchID = ObjectIdentifier(secondProbe)

        var activeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
            phase: .began,
            currentTouchIDs: [],
            eventTouchIDs: [firstTouchID]
        )
        #expect(activeTouchIDs == [firstTouchID])
        #expect(
            !VideoTransportNativeTouchLifecyclePolicy.cancelsRepeat(
                phase: .began,
                currentTouchIDs: [],
                eventTouchIDs: [firstTouchID],
                activeTouchCount: 1
            )
        )

        let secondTouchEvent: Set<ObjectIdentifier> = [firstTouchID, secondTouchID]
        #expect(
            VideoTransportNativeTouchLifecyclePolicy.cancelsRepeat(
                phase: .multitouch,
                currentTouchIDs: activeTouchIDs,
                eventTouchIDs: secondTouchEvent,
                activeTouchCount: 2
            )
        )
        activeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
            phase: .multitouch,
            currentTouchIDs: activeTouchIDs,
            eventTouchIDs: secondTouchEvent
        )
        #expect(activeTouchIDs.isEmpty)
    }

    @Test func nativeTouchLifecycleStopsOnLiftAndSystemCancellation() {
        final class TouchProbe {}
        let firstProbe = TouchProbe()
        let firstTouchID = ObjectIdentifier(firstProbe)
        let firstTouch: Set<ObjectIdentifier> = [firstTouchID]

        var activeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
            phase: .began,
            currentTouchIDs: [],
            eventTouchIDs: firstTouch
        )
        #expect(
            VideoTransportNativeTouchLifecyclePolicy.cancelsRepeat(
                phase: .ended,
                currentTouchIDs: activeTouchIDs,
                eventTouchIDs: firstTouch,
                activeTouchCount: 0
            )
        )
        activeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
            phase: .ended,
            currentTouchIDs: activeTouchIDs,
            eventTouchIDs: firstTouch
        )
        #expect(activeTouchIDs.isEmpty)

        activeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
            phase: .began,
            currentTouchIDs: [],
            eventTouchIDs: firstTouch
        )
        #expect(
            VideoTransportNativeTouchLifecyclePolicy.cancelsRepeat(
                phase: .cancelled,
                currentTouchIDs: activeTouchIDs,
                eventTouchIDs: firstTouch,
                activeTouchCount: 0
            )
        )
        #expect(
            VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
                phase: .cancelled,
                currentTouchIDs: activeTouchIDs,
                eventTouchIDs: firstTouch
            ).isEmpty
        )
    }

    @Test func keyboardPlaybackToggleStopsHeldArrowRepeatBeforeCallback() {
        let responder = GlobalKeyboardShortcutResponder()
        var repeatKeySeenByPlaybackToggle: UIKeyboardHIDUsage?
        responder.onPlayPause = {
            repeatKeySeenByPlaybackToggle = responder.activeShortcutRepeatKeyForTesting
        }

        #expect(
            responder.handleShortcutKeyBegan(
                keyName: "right",
                keyCode: .keyboardRightArrow,
                modifiers: []
            ) == .handled("step_frame_right")
        )
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardRightArrow)

        // The playback state may already be true when another play request
        // arrives; the callback must still see the repeat stopped.
        responder.isPlaying = true
        responder.triggerSpacebarShortcutForTesting()

        #expect(repeatKeySeenByPlaybackToggle == nil)
        #expect(responder.activeShortcutRepeatKeyForTesting == nil)
        responder.tearDownForDismantle()
    }

    @Test func escapeArrowChordRoutesPlaybackJumpsWhileSoloEscapeStillCancels() {
        let responder = GlobalKeyboardShortcutResponder()
        var escapeCount = 0
        var jumpDirections: [String] = []
        responder.onEscapePressed = { escapeCount += 1 }
        responder.onJumpBackward = { jumpDirections.append("backward") }
        responder.onJumpForward = { jumpDirections.append("forward") }

        responder.beginEscapeChordCandidateForTesting()
        #expect(responder.isEscapeChordCandidateActiveForTesting)
        #expect(responder.consumeEscapeArrowChordForTesting(forward: false))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardLeftArrow)
        responder.handleShortcutKeyEnded(
            keyName: "left",
            keyCode: .keyboardLeftArrow,
            modifiers: [],
            phase: "ended"
        )
        #expect(responder.consumeEscapeArrowChordForTesting(forward: false))
        #expect(jumpDirections == ["backward", "backward"])
        responder.finishEscapeChordCandidateForTesting()
        #expect(escapeCount == 0)
        #expect(jumpDirections == ["backward", "backward"])
        responder.handleShortcutKeyEnded(
            keyName: "left",
            keyCode: .keyboardLeftArrow,
            modifiers: [],
            phase: "ended"
        )

        responder.beginEscapeChordCandidateForTesting()
        #expect(responder.consumeEscapeArrowChordForTesting(forward: true))
        #expect(responder.activeShortcutRepeatKeyForTesting == .keyboardRightArrow)
        responder.finishEscapeChordCandidateForTesting()
        #expect(escapeCount == 0)
        #expect(jumpDirections == ["backward", "backward", "forward"])
        responder.handleShortcutKeyEnded(
            keyName: "right",
            keyCode: .keyboardRightArrow,
            modifiers: [],
            phase: "ended"
        )

        responder.beginEscapeChordCandidateForTesting()
        responder.finishEscapeChordCandidateForTesting()
        #expect(escapeCount == 1)
        #expect(!responder.isEscapeChordCandidateActiveForTesting)
    }

    @Test func mergePopupRawEscapeAndKeyCommandCancelExactlyOnce() throws {
        let responder = GlobalKeyboardShortcutResponder()
        responder.isSubtitleMergePopupPresented = true
        var cancellations = 0
        var jumps = 0
        responder.onEscapePressed = {
            cancellations += 1
            responder.isSubtitleMergePopupPresented = false
        }
        responder.onJumpBackward = { jumps += 1 }
        responder.onJumpForward = { jumps += 1 }
        defer { responder.tearDownForDismantle() }
        let command = try #require(responder.keyCommands?.first {
            $0.input == UIKeyCommand.inputEscape && $0.modifierFlags.isEmpty
        })
        let press = EscapePress()
        responder.pressesBegan([press], with: nil)
        _ = responder.perform(command.action, with: command)
        #expect(cancellations == 0)
        #expect(!responder.consumeEscapeArrowChordForTesting(forward: false))
        #expect(!responder.consumeEscapeArrowChordForTesting(forward: true))
        #expect(jumps == 0)
        responder.pressesEnded([press], with: nil)
        #expect(cancellations == 1)
        #expect(!responder.isSubtitleMergePopupPresented)
        #expect(!responder.isEscapeChordCandidateActiveForTesting)
        responder.pressesEnded([press], with: nil)
        #expect(cancellations == 1)
    }

    @Test func cancelledEscapeDoesNotBlockTheNextPopupCancellation() throws {
        let responder = GlobalKeyboardShortcutResponder()
        responder.isSubtitleMergePopupPresented = true
        var cancellations = 0
        responder.onEscapePressed = { cancellations += 1 }
        defer { responder.tearDownForDismantle() }
        let press = EscapePress()
        responder.pressesBegan([press], with: nil)
        responder.pressesCancelled([press], with: nil)
        #expect(cancellations == 0)
        #expect(!responder.isEscapeChordCandidateActiveForTesting)
        responder.pressesBegan([press], with: nil)
        responder.pressesEnded([press], with: nil)
        #expect(cancellations == 1)
        let command = try #require(responder.keyCommands?.first {
            $0.input == UIKeyCommand.inputEscape && $0.modifierFlags.isEmpty
        })
        _ = responder.perform(command.action, with: command)
        #expect(cancellations == 2)
    }

    private final class EscapeKey: UIKey {
        override var keyCode: UIKeyboardHIDUsage { .keyboardEscape }
        override var modifierFlags: UIKeyModifierFlags { [] }
        override var characters: String { "\u{1b}" }
        override var charactersIgnoringModifiers: String { "\u{1b}" }
    }

    private final class EscapePress: UIPress {
        override var key: UIKey? { EscapeKey() }
    }

    private func classify(
        _ keyCode: UIKeyboardHIDUsage,
        _ modifiers: UIKeyModifierFlags = [],
        isEditing: Bool = false,
        keyName: String = "key"
    ) -> GlobalKeyboardShortcutDispatchResult {
        GlobalKeyboardShortcutRouteClassifier.route(
            input: GlobalKeyboardShortcutRouteInput(
                keyName: keyName,
                keyCode: keyCode,
                modifiers: modifiers
            ),
            isEditing: isEditing
        )
    }

    private func begin(
        _ responder: GlobalKeyboardShortcutResponder,
        _ keyName: String,
        _ keyCode: UIKeyboardHIDUsage,
        _ modifiers: UIKeyModifierFlags = []
    ) -> GlobalKeyboardShortcutDispatchResult {
        responder.dispatchShortcutRouteForTesting(
            GlobalKeyboardShortcutRouteInput(
                keyName: keyName,
                keyCode: keyCode,
                modifiers: modifiers
            ),
            phase: .began
        )
    }

    private func end(
        _ responder: GlobalKeyboardShortcutResponder,
        _ keyName: String,
        _ keyCode: UIKeyboardHIDUsage,
        _ modifiers: UIKeyModifierFlags = []
    ) -> GlobalKeyboardShortcutDispatchResult {
        responder.dispatchShortcutRouteForTesting(
            GlobalKeyboardShortcutRouteInput(
                keyName: keyName,
                keyCode: keyCode,
                modifiers: modifiers
            ),
            phase: .ended
        )
    }

    private func cancel(
        _ responder: GlobalKeyboardShortcutResponder,
        _ keyName: String,
        _ keyCode: UIKeyboardHIDUsage,
        _ modifiers: UIKeyModifierFlags = []
    ) -> GlobalKeyboardShortcutDispatchResult {
        responder.dispatchShortcutRouteForTesting(
            GlobalKeyboardShortcutRouteInput(
                keyName: keyName,
                keyCode: keyCode,
                modifiers: modifiers
            ),
            phase: .cancelled
        )
    }
    @Test func foreignTextInputVetoesReacquisition() {
        // Owner bug: the project-card Rename alert's system TextField lost its
        // keyboard the instant it appeared because the shortcut responder
        // reacquired first responder (editor reports isEditing=false there).
        let decision = GlobalKeyboardShortcutResponder.focusDecision(
            isEditing: false,
            hasWindow: true,
            isFirstResponder: false,
            hasForeignTextInputFirstResponder: true
        )
        #expect(decision == .skip(reason: "foreign_text_input_first_responder"))

        // Without a foreign input the reacquisition proceeds as before.
        let normal = GlobalKeyboardShortcutResponder.focusDecision(
            isEditing: false,
            hasWindow: true,
            isFirstResponder: false,
            hasForeignTextInputFirstResponder: false
        )
        #expect(normal == .become)
    }

}
