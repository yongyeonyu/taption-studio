import AVFoundation
import AVKit
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension ContentViewModel {
    func createTemporaryVoiceInputSegment(startFrame: Int, endFrame: Int) -> Bool {
        let fps = canvasVideoState.normalizedFPS
        let totalFrames = max(
            videoState.totalFrames,
            maxEndFrame(for: displayedSubtitles, fps: fps)
        )
        let lowerBound = FrameClockSync.clampedFrame(min(startFrame, endFrame), totalFrames: totalFrames)
        let upperBound = FrameClockSync.clampedFrame(max(startFrame, endFrame), totalFrames: totalFrames)
        let minimumFrameSpan = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))

        guard upperBound - lowerBound >= minimumFrameSpan else {
            statusMessage = AppUIStrings.voiceSegmentUnavailableMessage
            logAutomation(
                "voice_input_segment_creation_failed",
                fields: [
                    "start_frame": .int(lowerBound),
                    "end_frame": .int(upperBound),
                    "reason": .string("minimum_span"),
                    "status": .string("invalid_range")
                ]
            )
            return false
        }

        let proposedStart = FrameClockSync.time(for: lowerBound, fps: fps)
        let proposedEnd = FrameClockSync.time(for: upperBound, fps: fps)
        let overlapsExistingSubtitle = subtitles.contains { segment in
            !segment.isGap && proposedStart < segment.end && proposedEnd > segment.start
        }
        guard !overlapsExistingSubtitle else {
            statusMessage = AppUIStrings.voiceSegmentUnavailableMessage
            logAutomation(
                "voice_input_segment_creation_failed",
                fields: [
                    "start_frame": .int(lowerBound),
                    "end_frame": .int(upperBound),
                    "reason": .string("overlap"),
                    "status": .string("rejected")
                ]
            )
            return false
        }

        let before = subtitles
        let newSegment = SubtitleSegment(
            index: subtitles.count + 1,
            start: proposedStart,
            end: proposedEnd,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        subtitles.append(newSegment)
        subtitles = SubtitleTimelineRows.renumber(subtitles)
        selectedSubtitleID = newSegment.id
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.voiceSegmentCreatedMessage
        logAutomation(
            "voice_input_segment_created",
            fields: [
                "segment_id": .string(newSegment.id.uuidString),
                "start_frame": .int(lowerBound),
                "end_frame": .int(upperBound),
                "text_length": .int(newSegment.text.count),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func maxEndFrame(for subtitles: [SubtitleSegment], fps: Double) -> Int {
        var maxEnd = 0
        for subtitle in subtitles {
            let endFrame = FrameClockSync.frame(for: subtitle.end, fps: fps, mode: .nearest)
            if endFrame > maxEnd {
                maxEnd = endFrame
            }
        }
        return maxEnd
    }

    @discardableResult
    func applyVoiceInputVADTranscriptions(
        _ transcriptions: [VoiceInputVADTranscription],
        fallbackSourceLabel: String? = nil
    ) -> Int {
        let mappedSegments = VoiceInputVADSegmentMapper.subtitleSegments(
            from: transcriptions,
            fallbackSourceLabel: fallbackSourceLabel
        )
        let requestedCount = transcriptions.count
        let mappedCount = mappedSegments.count

        guard !mappedSegments.isEmpty else {
            statusMessage = AppUIStrings.voiceInputVADSegmentsUnavailableMessage
            logAutomation(
                "voice_input_vad_segments_failed",
                fields: [
                    "requested_segment_count": .int(requestedCount),
                    "mapped_segment_count": .int(mappedCount),
                    "rejected_overlap_count": .int(0),
                    "reason": .string("no_final_transcripts"),
                    "status": .string("empty")
                ]
            )
            return 0
        }

        let existingSegments = subtitles.filter { !$0.isGap }
        var acceptedSegments: [SubtitleSegment] = []
        acceptedSegments.reserveCapacity(mappedSegments.count)
        var rejectedOverlapCount = 0

        for candidate in mappedSegments {
            let overlapsExisting = existingSegments.contains { existing in
                candidate.start < existing.end && candidate.end > existing.start
            }
            let overlapsAccepted = acceptedSegments.contains { accepted in
                candidate.start < accepted.end && candidate.end > accepted.start
            }
            if overlapsExisting || overlapsAccepted {
                rejectedOverlapCount += 1
                continue
            }
            acceptedSegments.append(candidate)
        }

        guard !acceptedSegments.isEmpty else {
            statusMessage = AppUIStrings.voiceInputVADSegmentsUnavailableMessage
            logAutomation(
                "voice_input_vad_segments_failed",
                fields: [
                    "requested_segment_count": .int(requestedCount),
                    "mapped_segment_count": .int(mappedCount),
                    "rejected_overlap_count": .int(rejectedOverlapCount),
                    "reason": .string("overlap"),
                    "status": .string("rejected")
                ]
            )
            return 0
        }

        let analyzedSegments = preanalyzingSpeakerAvatarPerformances(
            in: acceptedSegments
        )
        let before = subtitles
        subtitles = SubtitleTimelineRows.renumber(subtitles + analyzedSegments)
        selectedSubtitleID = analyzedSegments.last?.id
        voiceInputSpeechSessionState = nil
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.voiceInputVADSegmentsAppliedMessage(acceptedSegments.count)

        var fields: [String: AutomationLogValue] = [
            "requested_segment_count": .int(requestedCount),
            "mapped_segment_count": .int(mappedCount),
            "inserted_segment_count": .int(acceptedSegments.count),
            "rejected_overlap_count": .int(rejectedOverlapCount),
            "first_start": .double(acceptedSegments.first?.start ?? 0),
            "last_end": .double(acceptedSegments.last?.end ?? 0),
            "status": .string(rejectedOverlapCount > 0 ? "partial" : "ok")
        ]
        if let source = acceptedSegments.compactMap(\.source).first {
            fields["source"] = .string(source)
        }
        logAutomation("voice_input_vad_segments_applied", fields: fields)
        return acceptedSegments.count
    }

    func startVoiceScriptAuthoring(preferredSegmentID: UUID? = nil) {
        if voiceInputLiveVADSessionState != nil {
            cancelVoiceInputLiveVADSession()
        }
        let candidates = scriptEditableSegments
        guard !candidates.isEmpty else {
            statusMessage = AppUIStrings.voiceScriptAuthoringUnavailableMessage
            return
        }
        let preferred = preferredSegmentID ?? selectedSubtitleID ?? voiceScriptState.selectedSegmentID
        let selectedID = preferred.flatMap { preferredID in
            scriptEditableSegmentIndex(for: preferredID).map { candidates[$0].id }
        } ?? candidates[0].id
        selectedSubtitleID = selectedID
        voiceScriptState.isActive = true
        voiceScriptState.selectedSegmentID = selectedID
        voiceScriptState.endRecording()
        statusMessage = AppUIStrings.voiceScriptAuthoringReadyMessage
        logAutomation(
            "voice_script_authoring_started",
            fields: [
                "selected_segment_id": .string(selectedID.uuidString),
                "segment_count": .int(candidates.count),
                "status": .string("ok")
            ]
        )
    }

    func stopVoiceScriptAuthoring() {
        guard voiceScriptState.isActive
                || voiceInputSpeechSessionState != nil
                || voiceInputLiveVADSessionState != nil
                || voiceScriptState.recordingSegmentID != nil else {
            return
        }
        if voiceInputSpeechSessionState != nil {
            cancelVoiceInputSpeechSession()
        }
        if voiceInputLiveVADSessionState != nil {
            cancelVoiceInputLiveVADSession()
        }
        voiceScriptState.isActive = false
        voiceScriptState.selectedSegmentID = nil
        voiceScriptState.endRecording()
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        statusMessage = AppUIStrings.voiceScriptAuthoringStoppedMessage
        logAutomation("voice_script_authoring_stopped", fields: ["status": .string("ok")])
    }

    func selectAdjacentVoiceScriptSegment(direction: Int) {
        let candidates = scriptEditableSegments
        guard !candidates.isEmpty else { return }
        let activeSpeechSession = voiceInputSpeechSessionState
        let anchorID = activeSpeechSession?.segmentID ?? voiceScriptState.selectedSegmentID ?? selectedSubtitleID
        let anchorIndex = anchorID.flatMap { id in
            scriptEditableSegmentIndex(for: id)
        } ?? 0
        let targetIndex = max(0, min(candidates.count - 1, anchorIndex + (direction >= 0 ? 1 : -1)))
        let targetID = candidates[targetIndex].id
        commitActiveVoiceInputSpeechSessionForSegmentNavigation()
        selectSubtitleAndSyncPlayback(targetID)
        voiceScriptState.selectedSegmentID = targetID
        HelpPracticeSignalLedger.shared.recordSubtitleStep()

        presentVoiceInputSpeechSession(for: targetID)
        if voiceSegmentSpeechTranscriber is LiveVoiceSegmentSpeechTranscriber {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 150_000_000) // 150ms
                guard self.voiceScriptState.isActive, self.voiceScriptState.selectedSegmentID == targetID else { return }
                self.startVoiceInputSpeechSession()
            }
        } else {
            startVoiceInputSpeechSession()
        }

        logAutomation(
            "voice_script_authoring_selection_changed",
            fields: [
                "direction": .int(direction >= 0 ? 1 : -1),
                "selected_segment_id": .string(targetID.uuidString),
                "selected_index": .int(candidates[targetIndex].index),
                "status": .string("ok")
            ]
        )
    }

    func selectAdjacentSubtitleSegment(direction: Int) {
        if surfaceMode == .beta,
           voiceScriptState.isActive {
            selectAdjacentVoiceScriptSegment(direction: direction)
            return
        }
        let candidates = nleTimelineDisplay.isCompressed
            ? timelineSubtitlesOnDrawnTimeline
            : editorSubtitles
        guard !candidates.isEmpty else { return }
        let activeID = selectedSubtitleID
        let activeIndex = activeID.flatMap { id in
            candidates.firstIndex(where: { $0.id == id })
        }
        let targetIndex: Int
        if let activeIndex {
            targetIndex = max(0, min(candidates.count - 1, activeIndex + (direction >= 0 ? 1 : -1)))
        } else {
            targetIndex = direction >= 0 ? 0 : candidates.count - 1
        }
        let targetSegment = candidates[targetIndex]
        let fps = videoState.normalizedFPS
        let targetRange = FrameClockSync.segmentFrameRange(for: targetSegment, fps: fps)
        let upperPlayableFrame = max(targetRange.lowerBound, targetRange.upperBound - 1)
        let centeredFrame = min(
            upperPlayableFrame,
            targetRange.lowerBound + max(0, (upperPlayableFrame - targetRange.lowerBound) / 2)
        )
        selectSubtitleAndSyncPlayback(targetSegment.id, preferredFrame: centeredFrame)
        HelpPracticeSignalLedger.shared.recordSubtitleStep()
    }

    private func commitActiveVoiceInputSpeechSessionForSegmentNavigation() {
        guard let session = voiceInputSpeechSessionState else { return }

        let transcript = session.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let startedUptime = voiceInputSpeechSessionStartUptime
        let sourceLabel = session.sourceLabel ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: effectiveVoiceInputLocaleIdentifier
        )

        voiceInputSpeechRequestID = nil
        voiceInputSpeechInactivityTask?.cancel()
        voiceInputSpeechInactivityTask = nil
        voiceInputSpeechInactivityDeadline = nil
        voiceSegmentSpeechTranscriber.stop()

        guard !transcript.isEmpty else {
            clearVoiceInputSpeechTransientState()
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            return
        }

        voiceInputSpeechSessionStartUptime = startedUptime
        applyVoiceInputTranscript(
            transcript,
            to: session.segmentID,
            sourceLabel: sourceLabel,
            segmentIndex: session.segmentIndex
        )
    }

    func toggleVoiceScriptRecording() {
        guard voiceScriptState.isActive else { return }
        guard let segmentID = voiceScriptState.selectedSegmentID ?? selectedSubtitleID else { return }
        if let session = voiceInputSpeechSessionState,
           session.segmentID == segmentID,
           session.phase != .ready,
           session.phase != .failed {
            cancelVoiceInputSpeechSession()
            return
        }
        presentVoiceInputSpeechSession(for: segmentID)
        startVoiceInputSpeechSession()
    }

    func toggleVoiceScriptRecordingFromSpecialArea() {
        if !voiceScriptState.isActive {
            startVoiceScriptAuthoring()
        }
        toggleVoiceScriptRecording()
    }

    func restartVoiceScriptRecording() {
        guard voiceScriptState.isActive else { return }
        guard let segmentID = voiceScriptState.selectedSegmentID ?? selectedSubtitleID else { return }
        voiceScriptState.archiveAndClearCurrentRecording(for: segmentID)
        if let session = voiceInputSpeechSessionState,
           session.segmentID == segmentID {
            cancelVoiceInputSpeechSession()
        }
        presentVoiceInputSpeechSession(for: segmentID)
        startVoiceInputSpeechSession()
        logAutomation(
            "voice_script_authoring_recording_restarted",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "status": .string("ok")
            ]
        )
    }

    func restartVoiceScriptRecordingFromSpecialArea() {
        if !voiceScriptState.isActive {
            startVoiceScriptAuthoring()
        }
        restartVoiceScriptRecording()
    }

    func presentVoiceInputLiveVADSession() {
        guard isVideoLoaded, videoState.totalFrames > 0 else {
            voiceInputLiveVADSessionState = nil
            statusMessage = AppUIStrings.voiceInputLiveVADUnavailableMessage
            return
        }

        if voiceInputSpeechSessionState != nil {
            let statusBeforeCancellation = statusMessage
            cancelVoiceInputSpeechSession()
            statusMessage = statusBeforeCancellation
        }
        voiceInputLiveVADSessionState = VoiceInputLiveVADSessionState(
            detectorLabel: AppUIStrings.voiceInputLiveVADDetectorDefaultLabel,
            detectedSegmentCount: 0,
            phase: .ready,
            failure: nil
        )
    }

    func startVoiceInputLiveVADSession() {
        guard var session = voiceInputLiveVADSessionState else { return }
        guard session.phase == .ready || session.phase == .failed else { return }

        session.phase = .requestingPermissions
        session.failure = nil
        session.detectedSegmentCount = 0
        voiceInputLiveVADSessionState = session
        logAutomation(
            "voice_input_live_vad_started",
            fields: [
                "detector": .string(session.detectorLabel),
                "status": .string("started")
            ]
        )

        voiceInputLiveVADCapturer.start(
            localeIdentifier: effectiveVoiceInputLocaleIdentifier,
            microphoneGainDecibels: editorInterfaceSettings.voiceInputMicrophoneGainDecibels
        ) { [weak self] event in
            self?.handleVoiceInputLiveVADEvent(event)
        }
    }

    func stopVoiceInputLiveVADSession() {
        guard var session = voiceInputLiveVADSessionState else { return }
        guard session.phase == .listening else { return }

        session.phase = .transcribing
        voiceInputLiveVADSessionState = session
        voiceInputLiveVADCapturer.stop()
        logAutomation(
            "voice_input_live_vad_stopped",
            fields: [
                "detector": .string(session.detectorLabel),
                "detected_segment_count": .int(session.detectedSegmentCount),
                "status": .string("stopping")
            ]
        )
    }

    func cancelVoiceInputLiveVADSession() {
        guard let session = voiceInputLiveVADSessionState else { return }
        let shouldNotifyCancellation = session.phase != .ready && session.phase != .failed
        voiceInputLiveVADCapturer.cancel()
        voiceInputLiveVADSessionState = nil
        if shouldNotifyCancellation {
            statusMessage = AppUIStrings.voiceInputLiveVADCancelledMessage
        }
    }

    func presentVoiceInputSpeechSession(for segmentID: UUID) {
        if voiceInputSpeechSessionState != nil {
            cancelVoiceInputSpeechSession()
        }
        guard let segment = editableSubtitle(for: segmentID) else {
            voiceInputSpeechSessionState = nil
            statusMessage = AppUIStrings.voiceInputSpeechUnavailableMessage
            logAutomation(
                "voice_input_transcription_failed",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "reason": .string("placeholder_missing"),
                    "status": .string("rejected")
                ]
            )
            return
        }

        selectedSubtitleID = segment.id
        // 삭제 금지: speech input belongs to voice-script authoring mode.
        // Any path that presents a speech session should keep script mode active.
        voiceScriptState.isActive = true
        voiceScriptState.selectedSegmentID = segment.id
        voiceScriptState.endRecording()
        voiceInputSpeechOriginalSegmentID = segment.id
        voiceInputSpeechOriginalText = segment.text
        voiceInputSpeechSessionState = makeVoiceInputSpeechSessionState(for: segment)
    }

    func startVoiceInputSpeechSession() {
        guard var session = voiceInputSpeechSessionState else { return }
        guard session.phase == .ready || session.phase == .failed || session.phase == .review else { return }

        session.phase = .requestingPermissions
        session.failure = nil
        session.transcript = ""
        session.transcriptPresentationRevision &+= 1
        let startedUptime = ProcessInfo.processInfo.systemUptime
        session.recordingStartedUptime = startedUptime
        session.microphoneWaveformLevels = []
        voiceInputSpeechSessionState = session
        voiceInputSpeechSessionStartUptime = startedUptime
        voiceInputSpeechLastMeterUpdateUptime = nil
        voiceInputSpeechInactivityTask?.cancel()
        voiceInputSpeechInactivityTask = nil
        voiceInputSpeechInactivityDeadline = nil
        let requestID = UUID()
        voiceInputSpeechRequestID = requestID
        if voiceScriptState.isActive {
            voiceScriptState.beginRecording(segmentID: session.segmentID)
        }
        logAutomation(
            "voice_input_transcription_started",
            fields: [
                "segment_id": .string(session.segmentID.uuidString),
                "index": .int(session.segmentIndex),
                "status": .string("started")
            ]
        )

        voiceSegmentSpeechTranscriber.start(
            localeIdentifier: effectiveVoiceInputLocaleIdentifier,
            recordingFormat: voiceScriptRecordingFormat,
            recordingQuality: voiceScriptRecordingQuality,
            microphoneGainDecibels: editorInterfaceSettings.voiceInputMicrophoneGainDecibels
        ) { [weak self] event in
            guard let self, self.voiceInputSpeechRequestID == requestID else { return }
            self.handleVoiceInputSpeechEvent(event)
        }
    }

    func stopVoiceInputSpeechSession() {
        guard var session = voiceInputSpeechSessionState else { return }
        guard session.phase == .listening else { return }

        session.phase = .finalizing
        voiceInputSpeechSessionState = session
        voiceInputSpeechInactivityTask?.cancel()
        voiceInputSpeechInactivityTask = nil
        voiceInputSpeechInactivityDeadline = nil
        voiceSegmentSpeechTranscriber.stop()
        logAutomation(
            "voice_input_transcription_stopped",
            fields: [
                "segment_id": .string(session.segmentID.uuidString),
                "index": .int(session.segmentIndex),
                "status": .string("stopping")
            ]
        )
    }

    func cancelVoiceInputSpeechSession() {
        guard let session = voiceInputSpeechSessionState else { return }
        let shouldReportCancellation = session.phase != .ready
        voiceInputSpeechRequestID = nil
        voiceInputSpeechInactivityTask?.cancel()
        voiceInputSpeechInactivityTask = nil
        voiceInputSpeechInactivityDeadline = nil
        clearVoiceInputSpeechTransientState()
        voiceSegmentSpeechTranscriber.cancel()
        voiceInputSpeechSessionState = nil
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        voiceScriptState.endRecording()
        voiceScriptState.isActive = false
        voiceScriptState.selectedSegmentID = nil
        if shouldReportCancellation {
            statusMessage = AppUIStrings.voiceInputSpeechCancelledMessage
        }
    }

    func confirmVoiceInputSpeechSession() {
        guard let session = voiceInputSpeechSessionState else { return }
        guard session.phase == .review else { return }
        let sourceLabel = session.sourceLabel ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: effectiveVoiceInputLocaleIdentifier
        )
        applyVoiceInputTranscript(
            session.transcript,
            to: session.segmentID,
            sourceLabel: sourceLabel,
            segmentIndex: session.segmentIndex
        )
    }

    func handleVoiceInputLiveVADEvent(_ event: VoiceInputLiveVADEvent) {
        guard var session = voiceInputLiveVADSessionState else { return }

        switch event {
        case let .listening(detectorLabel, _):
            session.phase = .listening
            session.detectorLabel = detectorLabel
            voiceInputLiveVADSessionState = session
        case let .progress(detectedSegmentCount, _):
            session.detectedSegmentCount = detectedSegmentCount
            voiceInputLiveVADSessionState = session
        case let .completed(transcriptions, detectorLabel, sourceLabel):
            let insertedCount = applyVoiceInputVADTranscriptions(
                transcriptions,
                fallbackSourceLabel: sourceLabel
            )
            voiceInputLiveVADSessionState = nil
            logAutomation(
                "voice_input_live_vad_applied",
                fields: [
                    "detector": .string(detectorLabel),
                    "source": .string(sourceLabel),
                    "detected_segment_count": .int(transcriptions.count),
                    "inserted_segment_count": .int(insertedCount),
                    "status": .string(insertedCount > 0 ? "ok" : "empty")
                ]
            )
        case let .failed(failure):
            session.phase = .failed
            session.failure = failure
            voiceInputLiveVADSessionState = session
            statusMessage = AppUIStrings.voiceInputLiveVADFailureMessage(failure)
            logAutomation(
                "voice_input_live_vad_failed",
                fields: [
                    "detector": .string(session.detectorLabel),
                    "detected_segment_count": .int(session.detectedSegmentCount),
                    "reason": .string(failure.automationReason),
                    "status": .string("error")
                ]
            )
        case .cancelled:
            voiceInputLiveVADSessionState = nil
            statusMessage = AppUIStrings.voiceInputLiveVADCancelledMessage
            logAutomation(
                "voice_input_live_vad_cancelled",
                fields: [
                    "detector": .string(session.detectorLabel),
                    "detected_segment_count": .int(session.detectedSegmentCount),
                    "status": .string("cancelled")
                ]
            )
        }
    }

    func handleVoiceInputSpeechEvent(_ event: VoiceSegmentSpeechInputEvent) {
        guard var session = voiceInputSpeechSessionState else { return }

        switch event {
        case let .listening(sourceLabel):
            session.phase = .listening
            session.sourceLabel = sourceLabel
            session.failure = nil
            voiceInputSpeechSessionState = session
            resetVoiceInputSpeechInactivityDeadline(for: session.segmentID)
        case let .transcript(transcript):
            if session.transcript != transcript {
                session.transcriptPresentationRevision &+= 1
            }
            session.transcript = transcript
            session.sourceLabel = session.sourceLabel ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
                for: .sfSpeechRecognizerOnDevice,
                localeIdentifier: effectiveVoiceInputLocaleIdentifier
            )
            voiceInputSpeechSessionState = session
        case let .microphoneLevel(level, isSpeechActive):
            let now = ProcessInfo.processInfo.systemUptime
            if isSpeechActive, session.phase == .listening {
                resetVoiceInputSpeechInactivityDeadline(for: session.segmentID)
            }
            if let lastUpdate = voiceInputSpeechLastMeterUpdateUptime,
               now - lastUpdate < VoiceInputMicrophoneWaveformPolicy.minimumUIUpdateInterval {
                return
            }
            voiceInputSpeechLastMeterUpdateUptime = now
            session.microphoneWaveformLevels = VoiceInputMicrophoneWaveformPolicy.appending(
                level: level,
                to: session.microphoneWaveformLevels
            )
            if session.recordingStartedUptime == nil {
                session.recordingStartedUptime = voiceInputSpeechSessionStartUptime ?? now
            }
            voiceInputSpeechSessionState = session
        case let .microphoneQuality(quality):
            guard session.recordingQuality != quality else { return }
            session.recordingQuality = quality
            voiceInputSpeechSessionState = session
        case let .finalTranscript(transcript, sourceLabel):
            if session.transcript != transcript {
                session.transcriptPresentationRevision &+= 1
            }
            session.transcript = transcript
            session.sourceLabel = sourceLabel
            session.failure = nil
            session.recordingStartedUptime = nil
            voiceInputSpeechSessionState = session
            finishVoiceInputSpeechSession(
                transcript: transcript,
                sourceLabel: sourceLabel,
                session: session,
                reason: "recognizer_final"
            )
        case let .failed(failure):
            voiceInputSpeechRequestID = nil
            voiceInputSpeechInactivityTask?.cancel()
            voiceInputSpeechInactivityTask = nil
            voiceInputSpeechInactivityDeadline = nil
            clearVoiceInputSpeechTransientState()
            voiceInputSpeechSessionState = nil
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            voiceScriptState.isActive = false
            voiceScriptState.selectedSegmentID = nil
            statusMessage = AppUIStrings.voiceInputSpeechFailureMessage(failure)
            logAutomation(
                "voice_input_transcription_failed",
                fields: [
                    "segment_id": .string(session.segmentID.uuidString),
                    "index": .int(session.segmentIndex),
                    "reason": .string(failure.automationReason),
                    "status": .string("error")
                ]
            )
        case .cancelled:
            voiceInputSpeechRequestID = nil
            voiceInputSpeechInactivityTask?.cancel()
            voiceInputSpeechInactivityTask = nil
            voiceInputSpeechInactivityDeadline = nil
            clearVoiceInputSpeechTransientState()
            voiceInputSpeechSessionState = nil
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            voiceScriptState.isActive = false
            voiceScriptState.selectedSegmentID = nil
            statusMessage = AppUIStrings.voiceInputSpeechCancelledMessage
            logAutomation(
                "voice_input_transcription_cancelled",
                fields: [
                    "segment_id": .string(session.segmentID.uuidString),
                    "index": .int(session.segmentIndex),
                    "status": .string("cancelled")
                ]
            )
        }
    }

    func applyVoiceInputTranscript(
        _ transcript: String,
        to segmentID: UUID,
        sourceLabel: String,
        segmentIndex: Int
    ) {
        voiceInputSpeechRequestID = nil
        voiceInputSpeechInactivityTask?.cancel()
        voiceInputSpeechInactivityTask = nil
        voiceInputSpeechInactivityDeadline = nil
        let normalizedTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedTranscript.isEmpty else {
            handleVoiceInputSpeechEvent(.failed(.noSpeechDetected))
            return
        }
        guard let index = subtitles.firstIndex(where: { $0.id == segmentID }) else {
            clearVoiceInputSpeechTransientState()
            voiceInputSpeechSessionState = nil
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            voiceScriptState.isActive = false
            voiceScriptState.selectedSegmentID = nil
            statusMessage = AppUIStrings.voiceInputSpeechUnavailableMessage
            logAutomation(
                "voice_input_transcription_failed",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "index": .int(segmentIndex),
                    "reason": .string("segment_missing"),
                    "status": .string("missing")
                ]
            )
            return
        }

        let startedUptime = voiceInputSpeechSessionStartUptime
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        let minimumDuration = max(0.1, 1.0 / max(canvasVideoState.normalizedFPS, 1))
        let measuredDuration: TimeInterval? = startedUptime.map { start in
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            guard elapsed.isFinite else { return minimumDuration }
            return max(minimumDuration, elapsed)
        }

        let current = subtitles[index]
        let currentDuration = max(minimumDuration, current.end - current.start)

        let before = subtitles
        subtitles[index] = preanalyzingSpeakerAvatarPerformance(
            in: SubtitleSegment(
                id: current.id,
                index: current.index,
                start: current.start,
                end: current.end,
                text: normalizedTranscript,
                speaker: current.speaker,
                speakerLineAssignments: current.speakerLineAssignments,
                speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
                isGap: current.isGap,
                source: VoiceInputPlaceholderPolicy.recognizedTranscriptSource
            )
        )
        let recordedDuration = measuredDuration ?? currentDuration
        let temporaryRecordingFileURL = voiceSegmentSpeechTranscriber.consumeLatestRecordingFileURL()
        let recordingArtifact = VoiceScriptRecordingArtifact(
            temporaryFileURL: temporaryRecordingFileURL,
            transcript: normalizedTranscript,
            recordedDuration: recordedDuration,
            formatRawValue: editorInterfaceSettings.recordingFormat.rawValue,
            recordedAt: Date()
        )

        selectedSubtitleID = segmentID
        voiceScriptState.markRecordingCompleted(
            segmentID: segmentID,
            artifact: recordingArtifact
        )
        voiceScriptState.isActive = false
        voiceScriptState.selectedSegmentID = nil
        registerSubtitleEdit(before: before)
        clearVoiceInputSpeechTransientState()
        voiceInputSpeechSessionState = nil
        statusMessage = AppUIStrings.voiceInputSpeechAppliedMessage
        logAutomation(
            "voice_input_transcription_applied",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(segmentIndex),
                "text_length": .int(normalizedTranscript.count),
                "source": .string(sourceLabel),
                "recorded_duration_sec": .double(recordedDuration),
                "recording_format": .string(editorInterfaceSettings.recordingFormat.rawValue),
                "has_temp_recording_file": .bool(temporaryRecordingFileURL != nil),
                "ripple_shift_applied": .bool(false),
                "status": .string("ok")
            ]
        )
    }

    private func clearVoiceInputSpeechTransientState() {
        voiceInputSpeechOriginalSegmentID = nil
        voiceInputSpeechOriginalText = nil
    }

    private func resetVoiceInputSpeechInactivityDeadline(for segmentID: UUID) {
        guard let requestID = voiceInputSpeechRequestID else { return }
        voiceInputSpeechInactivityTask?.cancel()
        let interval = Self.voiceInputSpeechInactivityInterval
        voiceInputSpeechInactivityDeadline = ProcessInfo.processInfo.systemUptime + interval
        voiceInputSpeechInactivityTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            guard !Task.isCancelled,
                  let self,
                  self.voiceInputSpeechRequestID == requestID,
                  self.voiceInputSpeechSessionState?.segmentID == segmentID,
                  self.voiceInputSpeechSessionState?.phase == .listening else {
                return
            }
            self.finishVoiceInputSpeechSessionAfterInactivity()
        }
    }

    private func finishVoiceInputSpeechSessionAfterInactivity() {
        guard var session = voiceInputSpeechSessionState else { return }
        let transcript = session.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceLabel = session.sourceLabel ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: effectiveVoiceInputLocaleIdentifier
        )
        session.phase = .finalizing
        voiceInputSpeechSessionState = session
        voiceInputSpeechInactivityTask = nil
        voiceInputSpeechInactivityDeadline = nil
        voiceSegmentSpeechTranscriber.stop()
        if voiceInputSpeechRequestID != nil,
           voiceInputSpeechSessionState?.segmentID == session.segmentID,
           transcript.isEmpty {
            voiceInputSpeechRequestID = nil
            clearVoiceInputSpeechTransientState()
            voiceInputSpeechSessionState = nil
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            voiceScriptState.isActive = false
            voiceScriptState.selectedSegmentID = nil
            statusMessage = AppUIStrings.voiceInputSpeechFailureMessage(.noSpeechDetected)
        } else if voiceInputSpeechRequestID != nil,
                  voiceInputSpeechSessionState?.segmentID == session.segmentID {
            applyVoiceInputTranscript(
                transcript,
                to: session.segmentID,
                sourceLabel: sourceLabel,
                segmentIndex: session.segmentIndex
            )
        }
        logAutomation(
            "voice_script_recording_auto_stopped",
            fields: [
                "segment_id": .string(session.segmentID.uuidString),
                "transcript_length": .int(transcript.count),
                "reason": .string("one_second_inactivity"),
                "status": .string(transcript.isEmpty ? "empty" : "ok")
            ]
        )
    }

    private func finishVoiceInputSpeechSession(
        transcript: String,
        sourceLabel: String,
        session: VoiceSegmentSpeechInputSessionState,
        reason: String
    ) {
        let normalizedTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        voiceInputSpeechRequestID = nil
        voiceInputSpeechInactivityTask?.cancel()
        voiceInputSpeechInactivityTask = nil
        voiceInputSpeechInactivityDeadline = nil
        guard !normalizedTranscript.isEmpty else {
            clearVoiceInputSpeechTransientState()
            voiceInputSpeechSessionState = nil
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            voiceScriptState.isActive = false
            voiceScriptState.selectedSegmentID = nil
            statusMessage = AppUIStrings.voiceInputSpeechFailureMessage(.noSpeechDetected)
            return
        }
        applyVoiceInputTranscript(
            normalizedTranscript,
            to: session.segmentID,
            sourceLabel: sourceLabel,
            segmentIndex: session.segmentIndex
        )
        logAutomation(
            "voice_input_transcription_finalized",
            fields: [
                "segment_id": .string(session.segmentID.uuidString),
                "reason": .string(reason),
                "status": .string("ok")
            ]
        )
    }

    func applyRippleShift(
        toFollowingSegments segments: inout [SubtitleSegment],
        startingAfterIndex anchorIndex: Int,
        delta: TimeInterval
    ) {
        guard abs(delta) > 0.0001 else { return }
        guard anchorIndex >= 0, anchorIndex < segments.count else { return }
        guard anchorIndex + 1 < segments.count else { return }

        for offset in (anchorIndex + 1)..<segments.count {
            let candidate = segments[offset]
            // PROPTS1130: a shift keeps a row's length. The seconds seam
            // below pads a row shorter than 0.1 s back to 0.1 s, over the row
            // after it, so a short row moves on the frame grid instead.
            if candidate.end - candidate.start < 0.1 - 0.000_001 {
                let fps = canvasVideoState.normalizedFPS
                let range = FrameClockSync.segmentFrameRange(for: candidate, fps: fps)
                let startFrame = max(0, FrameClockSync.frame(for: candidate.start + delta, fps: fps, mode: .nearest))
                segments[offset] = candidate.updatingTiming(
                    startFrame: startFrame,
                    endFrame: startFrame + max(1, range.upperBound - range.lowerBound),
                    fps: fps
                )
                continue
            }
            segments[offset] = candidate.updatingTiming(
                start: candidate.start + delta,
                end: candidate.end + delta
            )
        }
    }

    func makeVoiceInputSpeechSessionState(for segment: SubtitleSegment) -> VoiceSegmentSpeechInputSessionState {
        let fps = canvasVideoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: segment.end, fps: fps, mode: .ceil)
        let startText = VoiceInputBoundaryDraftState.positionText(
            frame: startFrame,
            totalFrames: editableTimelineTotalFrames,
            fps: fps
        )
        let endText = VoiceInputBoundaryDraftState.positionText(
            frame: endFrame,
            totalFrames: editableTimelineTotalFrames,
            fps: fps
        )
        let durationDraft = VoiceInputBoundaryDraftState(
            currentFrame: endFrame,
            totalFrames: editableTimelineTotalFrames,
            fps: fps,
            startFrame: startFrame
        )

        return VoiceSegmentSpeechInputSessionState(
            segmentID: segment.id,
            segmentIndex: segment.index,
            segmentRangeText: "\(startText) -> \(endText)",
            durationText: durationDraft.durationText,
            placeholderText: segment.text,
            currentSubtitleText: segment.text,
            transcript: "",
            phase: .ready,
            sourceLabel: nil,
            failure: nil,
            recordingStartedUptime: nil,
            microphoneWaveformLevels: []
        )
    }

    var scriptEditableSegments: [SubtitleSegment] {
        let signature = subtitleSourceRevision
        if let cache = scriptEditableSegmentsCache,
           cache.signature == signature {
            return cache.segments
        }

        let segments = subtitles
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.index < rhs.index
            }

        var indexByID: [UUID: Int] = [:]
        indexByID.reserveCapacity(segments.count)
        for (index, segment) in segments.enumerated() {
            indexByID[segment.id] = index
        }
        scriptEditableSegmentsCache = ScriptEditableSegmentsCache(
            signature: signature,
            segments: segments,
            indexByID: indexByID
        )
        return segments
    }

    func createPreloadedVoiceInputPlaceholderIfNeeded() {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_PRELOAD_VOICE_INPUT_PLACEHOLDER"] == "1",
              !subtitles.contains(where: { VoiceInputPlaceholderPolicy.isPendingPlaceholder($0) }),
              isVideoLoaded else {
            return
        }
        let fps = canvasVideoState.normalizedFPS
        if let gap = editorSubtitles.first(where: { $0.isGap && ($0.end - $0.start) >= 0.1 }) {
            let startFrame = FrameClockSync.frame(for: gap.start, fps: fps, mode: .nearest)
            let endFrame = FrameClockSync.frame(for: gap.end, fps: fps, mode: .nearest)
            _ = createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
            return
        }

        guard let lastSubtitle = subtitles.last(where: { !$0.isGap }),
              videoState.totalFrames > 0 else {
            return
        }
        let minimumFrameSpan = max(1, FrameClockSync.frame(for: 0.6, fps: fps, mode: .nearest))
        let startFrame = min(
            videoState.totalFrames,
            FrameClockSync.frame(for: lastSubtitle.end, fps: fps, mode: .nearest) + 1
        )
        let endFrame = min(videoState.totalFrames, startFrame + minimumFrameSpan)
        guard endFrame - startFrame >= max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .nearest)) else {
            return
        }
        _ = createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
    }
}
