import Combine
import CoreGraphics
import Foundation
import TaptionEditorTestSupport
import UIKit

#if DEBUG
extension ContentViewModel {
    struct EditingLatencyMatrixResult {
        let caseCount: Int
        let openCaseCount: Int
        let highSignalCaseCount: Int
    }

    private struct EditingLatencyExecutedCase {
        let passed: Bool
        let highSignal: Bool
    }

    func performEditingLatencyRemainingCases(
        sourceRows: [SubtitleSegment],
        totalFrames: Int,
        triangleZoomScale: Double,
        coldTierASamplesMS: [Double],
        keyboardTierASamplesMS: [Double],
        projectLoadElapsedMS: Double,
        projectLoadTierB: EditingLatencyTierBResult,
        projectLoadTierC: EditingLatencyTierCSummary,
        waveformSettled: Bool,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> EditingLatencyMatrixResult {
        var outcomes: [EditingLatencyExecutedCase] = []
        outcomes.reserveCapacity(39)
        let fps = videoState.normalizedFPS
        let realRows = sourceRows.filter { !$0.isGap }
        let middleIndex = min(realRows.count - 1, realRows.count / 2)
        let middle = realRows[middleIndex]
        let middleRange = FrameClockSync.segmentFrameRange(for: middle, fps: fps)
        let frameBudgetMS = InteractionFrameBudgetPolicy.budgetMilliseconds()

        let projectLoadPassed = logEditingLatencyCase(
            caseID: "A1",
            name: "Project open to first interactive timeline",
            startState: "staged_project_open_request",
            tierASamplesMS: [projectLoadElapsedMS],
            tierB: projectLoadTierB,
            inputTickCount: 1,
            documentMutationCount: 0,
            tierC: projectLoadTierC,
            coverageMode: "project_prepare_to_waveform_settled",
            forcedOpenReason: "app_process_was_already_launched_before_project_open",
            additionalFields: [
                "project_load_elapsed_ms": .double(projectLoadElapsedMS),
                "waveform_settled": .bool(waveformSettled)
            ],
            configuration: configuration,
            proofLogger: proofLogger
        )
        outcomes.append(EditingLatencyExecutedCase(
            passed: projectLoadPassed,
            highSignal: projectLoadTierB.frameTiming.overBudgetCount > 0
        ))

        outcomes.append(await executeEditingLatencyCase(
            caseID: "A2",
            name: "First cold timelineDerivedState build",
            startState: "just_opened_forced_cold_cache",
            inputCount: 0,
            tierASamplesOverride: coldTierASamplesMS,
            coverageMode: "existing_tier_a_only",
            forcedOpenReason: "known_open_cold_p95_above_8_33ms",
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in })

        let editController = EditorTextInputNavigationController()
        outcomes.append(await executeEditingLatencyCase(
            caseID: "A3",
            name: "Enter edit mode on a row",
            startState: "viewing_playhead_middle_row",
            inputCount: 12,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            self.selectedSubtitleID = index.isMultiple(of: 2) ? nil : middle.id
            editController.prepareFastNavigationFocusAcquisition(to: middle.id)
            editController.synchronizeTextState(
                segmentID: middle.id,
                text: middle.text,
                selectedRange: NSRange(location: (middle.text as NSString).length, length: 0)
            )
        })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "A4",
            name: "Exit edit mode",
            startState: "timeline_text_editing",
            inputCount: 12,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            if index.isMultiple(of: 2) {
                editController.prepareFastNavigationFocusAcquisition(to: middle.id)
            } else {
                editController.clear()
            }
        })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "B1",
            name: "Timeline horizontal fling across 30 minutes",
            startState: "triangle_zoom_playhead_middle",
            inputCount: 48,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            self.timelineInteraction.viewportState = TimelineViewportState(
                contentOffsetX: CGFloat(index) * 320
            )
        })

        let editorIndex = SubtitleEditorViewportIndex(subtitles: sourceRows)
        var materializedRange = 0..<sourceRows.count
        outcomes.append(await executeEditingLatencyCase(
            caseID: "B2",
            name: "Subtitle list fast scroll over 1000 rows",
            startState: "subtitle_list_top",
            inputCount: 48,
            coverageMode: "viewport_policy_plus_selection_proxy",
            forcedOpenReason: "swiftui_scroll_offset_is_view_local_requires_xcui_followup",
            additionalFieldsProvider: {
                ["materialized_row_count": .int(materializedRange.count)]
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            let progress = CGFloat(index) / 47
            let offset = max(0, (editorIndex.contentHeight - 768) * progress)
            materializedRange = SubtitleEditorViewportWindowPolicy.resolve(
                index: editorIndex,
                contentOffsetY: offset,
                viewportHeight: 768,
                previousRange: materializedRange,
                isMovementSettled: false,
                lastMovementDirection: .towardLaterRows,
                isWindowingEnabled: EditorViewportWindowingFeature.isEnabled
            )
            if !materializedRange.isEmpty {
                self.selectedSubtitleID = sourceRows[materializedRange.lowerBound].isGap
                    ? nil
                    : sourceRows[materializedRange.lowerBound].id
            }
        })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "B3",
            name: "Seek playhead from 2:00 to 27:30",
            startState: "paused_at_2_minutes",
            inputCount: 8,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            let seconds = index.isMultiple(of: 2) ? 120.0 : 1_650.0
            self.previewTimelinePosition(
                toFrame: FrameClockSync.frame(for: seconds, fps: fps, mode: .nearest)
            )
        })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "B4",
            name: "Pinch zoom across triangle threshold",
            startState: "mid_zoom",
            inputCount: 36,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            let phase = Double(index % 12) / 11
            self.timelineInteraction.zoomToScale(
                triangleZoomScale * (0.85 + phase * 0.30),
                probeSource: "beta_device_test.b4"
            )
        })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "B5",
            name: "Triangle zoom idle steady state",
            startState: "triangle_zoom_idle",
            inputCount: 0,
            tierASamplesOverride: [0],
            idleDurationSeconds: 2,
            tierCRequested: true,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "C1",
            name: "Tap play to first motion",
            startState: "paused_mid_timeline",
            inputCount: 1,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            self.togglePlayback(preservingSelectionForEditing: true)
        })

        outcomes.append(await executeEditingLatencyPlaybackCase(
            caseID: "C2",
            name: "Sustained playback 60 seconds",
            startState: "playing_mid_timeline",
            durationSeconds: 60,
            configuration: configuration,
            proofLogger: proofLogger
        ))

        outcomes.append(await executeEditingLatencyPlaybackCase(
            caseID: "C3",
            name: "Active subtitle highlight over dense cues",
            startState: "playing_dense_cues",
            durationSeconds: 8,
            configuration: configuration,
            proofLogger: proofLogger
        ))

        outcomes.append(await executeEditingLatencyCase(
            caseID: "C4",
            name: "Rapid play pause play toggling",
            startState: "paused_mid_timeline",
            inputCount: 8,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            self.togglePlayback(preservingSelectionForEditing: true)
        })

        editingLatencyVideoStatePublishCount = 0
        editingLatencyMidScrubVideoStatePublishCount = 0
        outcomes.append(await executeEditingLatencyCase(
            caseID: "D1",
            name: "Portrait waveform shared playhead drag",
            startState: "paused_triangle_zoom",
            inputCount: 36,
            coverageMode: "internal_waveform_scrub_proxy_landscape_device_run",
            forcedOpenReason: "portrait_layout_and_real_touch_require_xcui_manual_lane",
            additionalFieldsProvider: {
                [
                    "mid_scrub_video_state_publish_count": .int(self.editingLatencyMidScrubVideoStatePublishCount),
                    "video_state_publish_count": .int(self.editingLatencyVideoStatePublishCount),
                    "step1_mid_scrub_publish_contract_passed": .bool(self.editingLatencyMidScrubVideoStatePublishCount == 0)
                ]
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            let target = FrameClockSync.clampedFrame(
                middleRange.lowerBound + index * 3,
                totalFrames: totalFrames
            )
            self.scrubTimelineNavigation(
                toFrame: target,
                finished: false,
                timelineIsExpanded: true,
                avoidEdgeSubtitleSelection: true,
                bypassesVADSnapping: true
            )
        })

        editingLatencyVideoStatePublishCount = 0
        editingLatencyMidScrubVideoStatePublishCount = 0
        editingLatencyScrubStageProbe.reset()
        // Mirror the shipped touch surface. Product drag input holds this
        // gate from touch-down through finger-up so background analysis and
        // bounded diagnostics do not compete with the input callback.
        PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
        outcomes.append(await executeEditingLatencyCase(
            caseID: "D2",
            name: "Timeline navigation scrub drag",
            startState: "paused_triangle_zoom",
            inputCount: 36,
            additionalFieldsProvider: {
                var fields = self.editingLatencyScrubStageFields()
                fields.merge([
                    "mid_scrub_video_state_publish_count": .int(self.editingLatencyMidScrubVideoStatePublishCount),
                    "step1_mid_scrub_publish_contract_passed": .bool(self.editingLatencyMidScrubVideoStatePublishCount == 0)
                ], uniquingKeysWith: { _, new in new })
                return fields
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            self.scrubTimelineNavigation(
                toFrame: FrameClockSync.clampedFrame(middleRange.lowerBound + index * 3, totalFrames: totalFrames),
                finished: false,
                timelineIsExpanded: true,
                avoidEdgeSubtitleSelection: true,
                bypassesVADSnapping: true
            )
        })
        PerformanceInteractionIntervalRecorder.shared.end(.scrub)

        editingLatencyVideoStatePublishCount = 0
        editingLatencyMidScrubVideoStatePublishCount = 0
        editingLatencyScrubStageProbe.reset()
        // This runner drives the view model directly. Mirror the shipped
        // timeline gesture's touch-down/release lifecycle so non-real-time
        // analysis yields during the measured D3 scrub.
        PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
        outcomes.append(await executeEditingLatencyCase(
            caseID: "D3",
            name: "Global canvas scrub",
            startState: "paused_global_canvas",
            inputCount: 36,
            additionalFieldsProvider: {
                var fields = self.editingLatencyScrubStageFields()
                fields.merge([
                    "mid_scrub_video_state_publish_count": .int(self.editingLatencyMidScrubVideoStatePublishCount),
                    "step1_mid_scrub_publish_contract_passed": .bool(self.editingLatencyMidScrubVideoStatePublishCount == 0)
                ], uniquingKeysWith: { _, new in new })
                return fields
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            self.scrubTimelineNavigation(
                toFrame: FrameClockSync.clampedFrame(middleRange.lowerBound + index * 5, totalFrames: totalFrames),
                finished: false,
                timelineIsExpanded: true,
                bypassesVADSnapping: true,
                usesGlobalCanvasOverviewSeekThrottle: true
            )
        })
        PerformanceInteractionIntervalRecorder.shared.end(.scrub)

        PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
        scrubTimelineNavigation(
            toFrame: middleRange.lowerBound,
            finished: false,
            timelineIsExpanded: true
        )
        editingLatencyScrubStageProbe.reset()
        let releasePublishStart = editingLatencyVideoStatePublishCount
        outcomes.append(await executeEditingLatencyCase(
            caseID: "D4",
            name: "Scrub release commit",
            startState: "active_mid_scrub",
            inputCount: 1,
            additionalFieldsProvider: {
                var fields = self.editingLatencyScrubStageFields()
                fields.merge([
                    "release_video_state_publish_count": .int(max(0, self.editingLatencyVideoStatePublishCount - releasePublishStart)),
                    "single_release_commit_contract_passed": .bool(max(0, self.editingLatencyVideoStatePublishCount - releasePublishStart) <= 1)
                ], uniquingKeysWith: { _, new in new })
                return fields
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            self.scrubTimelineNavigation(
                toFrame: middleRange.upperBound,
                finished: true,
                timelineIsExpanded: true
            )
        })
        PerformanceInteractionIntervalRecorder.shared.end(.scrub)

        let editMoveManager = SubtitleFrameTrackGestureManager()
        editMoveManager.beginSegmentMove(segmentID: middle.id, subtitles: sourceRows, videoState: videoState)
        outcomes.append(await executeEditingLatencyCase(
            caseID: "E3",
            name: "Edit mode subtitle move drag",
            startState: "editing_triangle_zoom",
            inputCount: 24,
            tierASamplesOverride: nil,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            _ = editMoveManager.updateSegmentMove(
                segmentID: middle.id,
                targetStartFrame: middleRange.lowerBound + index,
                subtitles: sourceRows,
                videoState: self.videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: self.editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: self.editorInterfaceSettings.magnetSnappingStrengthStep
            )
        })
        editMoveManager.cancelSegmentMove()

        let editBoundaryManager = SubtitleFrameTrackGestureManager()
        editBoundaryManager.beginBoundaryDrag(
            segmentID: middle.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: sourceRows,
            videoState: videoState
        )
        outcomes.append(await executeEditingLatencyCase(
            caseID: "E4",
            name: "Edit mode boundary length adjustment",
            startState: "editing_triangle_zoom",
            inputCount: 24,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            editBoundaryManager.updateBoundaryDrag(
                segmentID: middle.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: middleRange.upperBound + index,
                subtitles: sourceRows,
                videoState: self.videoState,
                totalFrames: totalFrames,
                speechRanges: self.waveformSpeechRanges,
                cutCandidates: self.timelineCutBoundaryCandidates,
                enableMagnetSnapping: self.editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: self.editorInterfaceSettings.magnetSnappingStrengthStep
            )
        })
        editBoundaryManager.cancelBoundaryDrag()

        outcomes.append(await executeEditingLatencyCase(
            caseID: "E5",
            name: "Split a subtitle cue",
            startState: "playhead_inside_selected_cue",
            inputCount: 1,
            checksD1: true,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            self.splitSubtitleSegment(
                segmentID: middle.id,
                splitFrame: (middleRange.lowerBound + middleRange.upperBound) / 2,
                leftText: middle.text,
                rightText: middle.text
            )
        })

        let mergeLeft = realRows[max(0, middleIndex - 1)]
        outcomes.append(await executeEditingLatencyCase(
            caseID: "E6",
            name: "Merge two adjacent cues",
            startState: "two_adjacent_rows_selected",
            inputCount: 1,
            checksD1: true,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            self.mergeSubtitleSegments(leftSegmentID: mergeLeft.id, rightSegmentID: middle.id)
        })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "E7",
            name: "Delete a cue",
            startState: "row_selected",
            inputCount: 1,
            checksD1: true,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            self.deleteSubtitleRow(for: middle.id)
        })

        let addGap = sourceRows.first { row in
            row.isGap && FrameClockSync.segmentFrameRange(for: row, fps: fps).count >= 2
        }
        outcomes.append(await executeEditingLatencyCase(
            caseID: "E8",
            name: "Add a cue",
            startState: "playhead_in_gap",
            inputCount: 1,
            checksD1: true,
            forcedOpenReason: addGap == nil ? "no_canonical_gap_row_available" : nil,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            if let addGap {
                self.addSubtitleFromSilenceSegment(addGap)
            }
        })

        let selectedForMove = Array(realRows[max(0, middleIndex - 1)...min(realRows.count - 1, middleIndex + 1)])
        let selectionStart = FrameClockSync.segmentFrameRange(for: selectedForMove.first!, fps: fps).lowerBound
        let selectionEnd = FrameClockSync.segmentFrameRange(for: selectedForMove.last!, fps: fps).upperBound
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: middle.id,
            selectedSegmentIDs: selectedForMove.map(\.id),
            targetSegmentID: nil,
            direction: nil,
            startFrame: selectionStart,
            endFrame: selectionEnd
        )
        let selectionManager = SubtitleFrameTrackGestureManager()
        selectionManager.beginSelectionMove(
            selection,
            subtitles: sourceRows,
            videoState: videoState,
            totalFrames: totalFrames
        )
        outcomes.append(await executeEditingLatencyCase(
            caseID: "E9",
            name: "Multi-select move",
            startState: "three_rows_selected",
            inputCount: 24,
            additionalFieldsProvider: {
                var fields: [String: AutomationLogValue] = [
                    "selection_move_selected_count": .int(
                        selection.selectedSegmentIDs.count
                    ),
                    "selection_move_preview_range_count": .int(
                        selectionManager.boundaryDragPreviewFrameRanges?.count ?? 0
                    )
                ]
                fields.merge(
                    self.editingLatencySelectionMoveStageFields(selectionManager)
                ) { _, new in new }
                return fields
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            _ = selectionManager.updateSelectionMove(
                selection,
                targetStartFrame: selectionStart + index,
                subtitles: sourceRows,
                videoState: self.videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: self.editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: self.editorInterfaceSettings.magnetSnappingStrengthStep
            )
        })
        selectionManager.cancelSelectionMove()

        let clipRows = nleTimelineClips
        let clipSubtitleRows = realRows
        let clipMiddle = clipRows[clipRows.count / 2]
        var clipEditResultCount = 0
        let clipEditCoverage = "planner_plus_source_anchored_subtitle_remap_300_clips_1000_subtitles"
        outcomes.append(await executeEditingLatencyCase(
            caseID: "I1",
            name: "Trim a clip and ripple subtitles",
            startState: "middle_clip_selected",
            inputCount: 1,
            coverageMode: clipEditCoverage,
            additionalFieldsProvider: {
                ["result_subtitle_count": .int(clipEditResultCount)]
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            guard let result = NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: clipMiddle.id,
                edge: .trailing,
                direction: .shorten,
                frameDelta: 1,
                in: clipRows,
                timelineFPS: fps,
                minimumFrameCount: 1
            ) else { return }
            clipEditResultCount = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: clipRows,
                updatedClips: result.clips,
                subtitles: clipSubtitleRows,
                fps: fps
            ).count
        })

        let clipCutFrame = clipMiddle.timelineStartFrame
            + max(1, (clipMiddle.timelineEndFrame - clipMiddle.timelineStartFrame) / 2)
        var cutResult: NLEMulticlipTimelinePlanner.ClipSplitResult?
        outcomes.append(await executeEditingLatencyCase(
            caseID: "I2",
            name: "Cut a clip and split crossing subtitles",
            startState: "playhead_inside_middle_clip",
            inputCount: 1,
            coverageMode: clipEditCoverage,
            additionalFieldsProvider: {
                [
                    "result_clip_count": .int(cutResult?.clips.count ?? 0),
                    "result_subtitle_count": .int(clipEditResultCount)
                ]
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            cutResult = NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: clipMiddle.id,
                at: clipCutFrame,
                in: clipRows,
                timelineFPS: fps,
                minimumSideFrames: 1
            )
            guard let cutResult else { return }
            clipEditResultCount = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: clipRows,
                updatedClips: cutResult.clips,
                subtitles: clipSubtitleRows,
                fps: fps
            ).count
        })

        var joinedClipCount = 0
        outcomes.append(await executeEditingLatencyCase(
            caseID: "I3",
            name: "Join adjacent split clips",
            startState: "adjacent_split_pieces",
            inputCount: 1,
            coverageMode: clipEditCoverage,
            additionalFieldsProvider: {
                [
                    "result_clip_count": .int(joinedClipCount),
                    "result_subtitle_count": .int(clipEditResultCount)
                ]
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            guard let split = NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: clipMiddle.id,
                at: clipCutFrame,
                in: clipRows,
                timelineFPS: fps,
                minimumSideFrames: 1
            ), let joined = NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                clipID: split.rightClipID,
                direction: .previous,
                in: split.clips,
                timelineFPS: fps
            ) else { return }
            joinedClipCount = joined.clips.count
            clipEditResultCount = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: split.clips,
                updatedClips: joined.clips,
                subtitles: clipSubtitleRows,
                fps: fps
            ).count
        })

        var movedClipCount = 0
        outcomes.append(await executeEditingLatencyCase(
            caseID: "I4",
            name: "Move a clip and carry subtitles",
            startState: "middle_clip_drag_release",
            inputCount: 1,
            coverageMode: clipEditCoverage,
            additionalFieldsProvider: {
                [
                    "result_clip_count": .int(movedClipCount),
                    "result_subtitle_count": .int(clipEditResultCount)
                ]
            },
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            guard let moved = NLEMulticlipTimelinePlanner.movingClip(
                clipID: clipMiddle.id,
                toSameTrackIndex: 0,
                in: clipRows,
                timelineFPS: fps
            ) else { return }
            movedClipCount = moved.clips.count
            clipEditResultCount = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: clipRows,
                updatedClips: moved.clips,
                subtitles: clipSubtitleRows,
                fps: fps
            ).count
        })

        let textController = EditorTextInputNavigationController()
        outcomes.append(await executeEditingLatencyCase(
            caseID: "F1",
            name: "Per-keystroke typing latency",
            startState: "editing_selected_row",
            inputCount: 48,
            tierASamplesOverride: keyboardTierASamplesMS,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            let text = "\(middle.text) \(index)"
            textController.synchronizeTextState(
                segmentID: middle.id,
                text: text,
                selectedRange: NSRange(location: (text as NSString).length, length: 0)
            )
        })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "F2",
            name: "Text commit to timeline reflection",
            startState: "typing_pause_after_edit",
            inputCount: 1,
            checksD1: true,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            self.updateSubtitleText(for: middle.id, to: middle.text + " latency")
        })

        updateSubtitleText(for: middle.id, to: middle.text + " undo")
        outcomes.append(await executeEditingLatencyCase(
            caseID: "F3",
            name: "Undo after edit",
            startState: "after_text_edit",
            inputCount: 1,
            checksD1: true,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            _ = self.undoSubtitleEdit()
        })

        updateSubtitleText(for: middle.id, to: middle.text + " redo")
        _ = undoSubtitleEdit()
        outcomes.append(await executeEditingLatencyCase(
            caseID: "F4",
            name: "Redo after undo",
            startState: "after_undo",
            inputCount: 1,
            checksD1: true,
            configuration: configuration,
            proofLogger: proofLogger
        ) { _ in
            _ = self.redoSubtitleEdit()
        })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "F5",
            name: "Rapid typing burst",
            startState: "editing_selected_row",
            inputCount: 120,
            tierCRequested: true,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            let text = "\(middle.text) burst \(index)"
            textController.synchronizeTextState(
                segmentID: middle.id,
                text: text,
                selectedRange: NSRange(location: (text as NSString).length, length: 0)
            )
        })

        outcomes.append(await executeEditingLatencyCase(
            caseID: "G1",
            name: "Tap a cue to select",
            startState: "viewing_no_selection",
            inputCount: 24,
            configuration: configuration,
            proofLogger: proofLogger
        ) { index in
            self.selectedSubtitleID = realRows[(middleIndex + index) % realRows.count].id
        })

        let waveformLoadPassed = logEditingLatencyCase(
            caseID: "G2",
            name: "Waveform load to first render",
            startState: "project_open_waveform_loading",
            tierASamplesMS: [projectLoadElapsedMS],
            tierB: projectLoadTierB,
            inputTickCount: 1,
            documentMutationCount: 0,
            tierC: projectLoadTierC,
            coverageMode: "project_prepare_to_waveform_settled",
            forcedOpenReason: waveformSettled ? nil : "waveform_did_not_settle",
            additionalFields: [
                "waveform_state": .string(self.waveformLoadState.accessibilityValue),
                "waveform_settled": .bool(waveformSettled),
                "waveform_load_elapsed_ms": .double(projectLoadElapsedMS)
            ],
            configuration: configuration,
            proofLogger: proofLogger
        )
        outcomes.append(EditingLatencyExecutedCase(
            passed: waveformLoadPassed,
            highSignal: projectLoadTierB.frameTiming.overBudgetCount > 0
        ))

        outcomes.append(await executeEditingLatencySustainedMacroCase(
            caseID: "H1",
            name: "Five-minute mixed editing macro",
            startState: "full_project_triangle_zoom",
            durationSeconds: 300,
            acceleratedIterationLimit: nil,
            segment: middle,
            realRows: realRows,
            totalFrames: totalFrames,
            triangleZoomScale: triangleZoomScale,
            configuration: configuration,
            proofLogger: proofLogger
        ))

        outcomes.append(await executeEditingLatencySustainedMacroCase(
            caseID: "H2",
            name: "Thirty-minute-equivalent accelerated edit stream",
            startState: "full_project_triangle_zoom",
            durationSeconds: nil,
            acceleratedIterationLimit: 1_800,
            segment: middle,
            realRows: realRows,
            totalFrames: totalFrames,
            triangleZoomScale: triangleZoomScale,
            configuration: configuration,
            proofLogger: proofLogger
        ))

        let openCaseCount = outcomes.filter { !$0.passed }.count
        let highSignalCaseCount = outcomes.filter(\.highSignal).count
        let fields: [String: AutomationLogValue] = [
            "case_count": .int(outcomes.count),
            "open_case_count": .int(openCaseCount),
            "high_signal_case_count": .int(highSignalCaseCount),
            "frame_budget_ms": .double(frameBudgetMS),
            "status": .string(openCaseCount == 0 ? "ok" : "open")
        ]
        logAutomation("editing_latency_matrix_remaining_completed", fields: fields)
        proofLogger.log("editing_latency_matrix_remaining_completed", fields: fields)
        return EditingLatencyMatrixResult(
            caseCount: outcomes.count,
            openCaseCount: openCaseCount,
            highSignalCaseCount: highSignalCaseCount
        )
    }

    func editingLatencyScrubStageFields(
        snapshot: EditingLatencyScrubStageSnapshot? = nil,
        prefix: String = "scrub_stage"
    ) -> [String: AutomationLogValue] {
        let snapshot = snapshot ?? editingLatencyScrubStageProbe.snapshot
        var fields: [String: AutomationLogValue] = [:]
        func append(_ name: String, samples: [Double]) {
            let summary = EditingLatencyDistributionSummary.make(samplesMS: samples)
            fields["\(prefix)_\(name)_p50_ms"] = .double(summary.p50Milliseconds)
            fields["\(prefix)_\(name)_p95_ms"] = .double(summary.p95Milliseconds)
            fields["\(prefix)_\(name)_max_ms"] = .double(summary.maximumMilliseconds)
        }
        append("preflight", samples: snapshot.preflightMilliseconds)
        append("live_surface", samples: snapshot.liveSurfaceMilliseconds)
        append("seek_decision", samples: snapshot.seekDecisionMilliseconds)
        append("seek_dispatch", samples: snapshot.seekDispatchMilliseconds)
        append("finalization", samples: snapshot.finalizationMilliseconds)
        append("total", samples: snapshot.totalMilliseconds)
        fields["\(prefix)_sample_count"] = .int(snapshot.totalMilliseconds.count)
        return fields
    }

    private func editingLatencySelectionMoveStageFields(
        _ manager: SubtitleFrameTrackGestureManager
    ) -> [String: AutomationLogValue] {
        let snapshot = manager.selectionMoveLatencyStageProbe.snapshot
        var fields: [String: AutomationLogValue] = [:]
        func append(_ name: String, samples: [Double]) {
            let summary = EditingLatencyDistributionSummary.make(samplesMS: samples)
            fields["selection_move_stage_\(name)_p50_ms"] = .double(
                summary.p50Milliseconds
            )
            fields["selection_move_stage_\(name)_p95_ms"] = .double(
                summary.p95Milliseconds
            )
            fields["selection_move_stage_\(name)_max_ms"] = .double(
                summary.maximumMilliseconds
            )
        }
        append("preflight", samples: snapshot.preflightMilliseconds)
        append("policy", samples: snapshot.policyMilliseconds)
        append("snap_pause", samples: snapshot.snapPauseMilliseconds)
        append("cursor", samples: snapshot.cursorMilliseconds)
        append("live_publish", samples: snapshot.livePublishMilliseconds)
        append(
            "presentation_state",
            samples: snapshot.presentationStateMilliseconds
        )
        append("diagnostics", samples: snapshot.diagnosticsMilliseconds)
        append("total", samples: snapshot.totalMilliseconds)
        fields["selection_move_stage_sample_count"] = .int(
            snapshot.totalMilliseconds.count
        )
        return fields
    }

    private func executeEditingLatencyCase(
        caseID: String,
        name: String,
        startState: String,
        inputCount: Int,
        tierASamplesOverride: [Double]? = nil,
        idleDurationSeconds: TimeInterval = 0,
        tierCRequested: Bool = false,
        checksD1: Bool = false,
        coverageMode: String = "automated_internal_input_proxy",
        forcedOpenReason: String? = nil,
        additionalFieldsProvider: @escaping @MainActor () -> [String: AutomationLogValue] = { [:] },
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        action: @escaping @MainActor (Int) -> Void
    ) async -> EditingLatencyExecutedCase {
        let originalSubtitles = subtitles
        let originalVideoState = videoState
        let originalSilentVideoState = silentVideoState
        let originalSelectedSubtitleID = selectedSubtitleID
        let originalZoomScale = timelineInteraction.zoomState.scale
        let originalViewportState = timelineInteraction.viewportState
        let originallyPlaying = isPlaying
        var tierCAccumulator = EditingLatencyTierCAccumulator()
        if tierCRequested { recordEditingLatencyTierC(&tierCAccumulator) }
        betaDeviceTimelineFullRebuildCount = 0
        let probe = makeEditingLatencyTierBProbe(caseID: caseID)
        await probe.start()
        var measuredTierA: [Double] = []
        measuredTierA.reserveCapacity(max(1, inputCount))
        if inputCount == 0 {
            try? await Task.sleep(nanoseconds: UInt64(max(0.25, idleDurationSeconds) * 1_000_000_000))
        } else {
            for index in 0..<inputCount {
                let expected = probe.recordInputEvent()
                let started = ProcessInfo.processInfo.systemUptime
                action(index)
                if checksD1 { _ = timelineDerivedState() }
                measuredTierA.append(max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000)
                probe.bindInputToPresentationGeneration(
                    inputGeneration: expected,
                    targetInputPublicationGeneration:
                        TimelineInputFramePresentationTransaction.shared
                            .generation
                )
                _ = await probe.waitForInputCommit(expectedSampleCount: expected)
            }
        }
        if tierCRequested { recordEditingLatencyTierC(&tierCAccumulator) }
        let tierB = probe.stop()
        let d1FullRebuildCount = checksD1 ? betaDeviceTimelineFullRebuildCount : 0
        let additionalFields = additionalFieldsProvider()
        if isPlaying != originallyPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        if subtitles != originalSubtitles {
            subtitles = originalSubtitles
            _ = timelineDerivedState()
        }
        selectedSubtitleID = originalSelectedSubtitleID
        timelineInteraction.zoomToScale(
            originalZoomScale,
            probeSource: "beta_device_test.case_restore"
        )
        timelineInteraction.viewportState = originalViewportState
        videoState = originalVideoState
        silentVideoState = originalSilentVideoState
        activeTimelineScrubPreviewFrame = nil
        let documentMutationCount = subtitles == originalSubtitles ? 0 : 1
        let tierA = tierASamplesOverride ?? measuredTierA
        let passed = logEditingLatencyCase(
            caseID: caseID,
            name: name,
            startState: startState,
            tierASamplesMS: tierA,
            tierB: tierB,
            inputTickCount: inputCount,
            documentMutationCount: documentMutationCount,
            d1FullRebuildCount: d1FullRebuildCount,
            tierC: tierCRequested ? tierCAccumulator.summary : nil,
            coverageMode: coverageMode,
            forcedOpenReason: forcedOpenReason,
            additionalFields: additionalFields,
            configuration: configuration,
            proofLogger: proofLogger
        )
        let tierAPassed = EditingLatencyDistributionSummary.make(
            samplesMS: tierA
        ).p95Milliseconds <= InteractionFrameBudgetPolicy.budgetMilliseconds()
        return EditingLatencyExecutedCase(
            passed: passed,
            highSignal: tierAPassed && tierB.frameTiming.overBudgetCount > 0
        )
    }

    private func executeEditingLatencyPlaybackCase(
        caseID: String,
        name: String,
        startState: String,
        durationSeconds: TimeInterval,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> EditingLatencyExecutedCase {
        let originalState = videoState
        let originallyPlaying = isPlaying
        var tierCAccumulator = EditingLatencyTierCAccumulator()
        recordEditingLatencyTierC(&tierCAccumulator)
        let probe = makeEditingLatencyTierBProbe(caseID: caseID)
        await probe.start()
        let expected = probe.recordInputEvent()
        let started = ProcessInfo.processInfo.systemUptime
        togglePlayback(preservingSelectionForEditing: true)
        let tierA = [max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000]
        probe.bindInputToPresentationGeneration(
            inputGeneration: expected,
            targetInputPublicationGeneration:
                TimelineInputFramePresentationTransaction.shared.generation
        )
        _ = await probe.waitForInputCommit(expectedSampleCount: expected)
        let deadline = ProcessInfo.processInfo.systemUptime + durationSeconds
        while ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            recordEditingLatencyTierC(&tierCAccumulator)
        }
        let tierB = probe.stop()
        if isPlaying != originallyPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        videoState = originalState
        silentVideoState = originalState
        let passed = logEditingLatencyCase(
            caseID: caseID,
            name: name,
            startState: startState,
            tierASamplesMS: tierA,
            tierB: tierB,
            inputTickCount: 1,
            documentMutationCount: 0,
            tierC: tierCAccumulator.summary,
            coverageMode: "actual_avplayer_plus_cadisplaylink",
            configuration: configuration,
            proofLogger: proofLogger
        )
        let tierAPassed = EditingLatencyDistributionSummary.make(
            samplesMS: tierA
        ).p95Milliseconds <= InteractionFrameBudgetPolicy.budgetMilliseconds()
        return EditingLatencyExecutedCase(
            passed: passed,
            highSignal: tierAPassed && tierB.frameTiming.overBudgetCount > 0
        )
    }

    private func executeEditingLatencySustainedMacroCase(
        caseID: String,
        name: String,
        startState: String,
        durationSeconds: TimeInterval?,
        acceleratedIterationLimit: Int?,
        segment: SubtitleSegment,
        realRows: [SubtitleSegment],
        totalFrames: Int,
        triangleZoomScale: Double,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> EditingLatencyExecutedCase {
        let originalSubtitles = subtitles
        let originalState = videoState
        let originalSelectedID = selectedSubtitleID
        let originalZoom = timelineInteraction.zoomState.scale
        let originalViewportState = timelineInteraction.viewportState
        let controller = EditorTextInputNavigationController()
        var tierCAccumulator = EditingLatencyTierCAccumulator()
        recordEditingLatencyTierC(&tierCAccumulator)
        let probe = makeEditingLatencyTierBProbe(caseID: caseID)
        await probe.start()
        let deadline = durationSeconds.map { ProcessInfo.processInfo.systemUptime + $0 }
        let iterationLimit = acceleratedIterationLimit ?? .max
        var iteration = 0
        var tierASamples: [Double] = []
        tierASamples.reserveCapacity(min(iterationLimit, 8_192))
        var nextResourceSample = ProcessInfo.processInfo.systemUptime
        while iteration < iterationLimit,
              deadline.map({ ProcessInfo.processInfo.systemUptime < $0 }) ?? true {
            let expected = probe.recordInputEvent()
            let started = ProcessInfo.processInfo.systemUptime
            switch iteration % 5 {
            case 0:
                timelineInteraction.viewportState = TimelineViewportState(
                    contentOffsetX: CGFloat((iteration * 97) % 40_000)
                )
            case 1:
                scrubTimelineNavigation(
                    toFrame: (iteration * 31) % max(1, totalFrames),
                    finished: false,
                    timelineIsExpanded: true,
                    bypassesVADSnapping: true
                )
            case 2:
                selectedSubtitleID = realRows[iteration % realRows.count].id
            case 3:
                let text = "\(segment.text) macro \(iteration)"
                controller.synchronizeTextState(
                    segmentID: segment.id,
                    text: text,
                    selectedRange: NSRange(location: (text as NSString).length, length: 0)
                )
            default:
                timelineInteraction.zoomToScale(
                    triangleZoomScale * (0.95 + Double(iteration % 10) * 0.01),
                    probeSource: "beta_device_test.sustained_macro"
                )
            }
            tierASamples.append(max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000)
            probe.bindInputToPresentationGeneration(
                inputGeneration: expected,
                targetInputPublicationGeneration:
                    TimelineInputFramePresentationTransaction.shared.generation
            )
            _ = await probe.waitForInputCommit(expectedSampleCount: expected)
            iteration += 1
            if ProcessInfo.processInfo.systemUptime >= nextResourceSample {
                recordEditingLatencyTierC(&tierCAccumulator)
                nextResourceSample = ProcessInfo.processInfo.systemUptime + 1
            }
            if durationSeconds != nil {
                try? await Task.sleep(nanoseconds: 30_000_000)
            }
        }
        recordEditingLatencyTierC(&tierCAccumulator)
        let tierB = probe.stop()
        if subtitles != originalSubtitles {
            subtitles = originalSubtitles
            _ = timelineDerivedState()
        }
        videoState = originalState
        silentVideoState = originalState
        selectedSubtitleID = originalSelectedID
        timelineInteraction.zoomToScale(
            originalZoom,
            probeSource: "beta_device_test.sustained_macro_restore"
        )
        timelineInteraction.viewportState = originalViewportState
        activeTimelineScrubPreviewFrame = nil
        let summary = tierCAccumulator.summary
        let thermalPassed = summary.thermalWorst != "serious" && summary.thermalWorst != "critical"
        let passed = logEditingLatencyCase(
            caseID: caseID,
            name: name,
            startState: startState,
            tierASamplesMS: tierASamples,
            tierB: tierB,
            inputTickCount: iteration,
            documentMutationCount: subtitles == originalSubtitles ? 0 : 1,
            tierC: summary,
            forcedOpenReason: thermalPassed ? nil : "thermal_serious_or_critical",
            additionalFields: [
                "macro_iteration_count": .int(iteration),
                "macro_requested_duration_sec": .double(durationSeconds ?? 0),
                "macro_actual_mode": .string(durationSeconds == nil ? "accelerated" : "wall_clock")
            ],
            configuration: configuration,
            proofLogger: proofLogger
        )
        let tierAPassed = EditingLatencyDistributionSummary.make(
            samplesMS: tierASamples
        ).p95Milliseconds <= InteractionFrameBudgetPolicy.budgetMilliseconds()
        return EditingLatencyExecutedCase(
            passed: passed,
            highSignal: tierAPassed && tierB.frameTiming.overBudgetCount > 0
        )
    }

    private func recordEditingLatencyTierC(_ accumulator: inout EditingLatencyTierCAccumulator) {
        accumulator.record(
            sample: PlaybackResourceSampler.sample(),
            thermalState: Self.editingLatencyThermalStateLabel(ProcessInfo.processInfo.thermalState)
        )
    }
}
#endif
