import Foundation

nonisolated enum SpeakerAvatarEditScope: String, CaseIterable, Sendable {
    case cue
    case speaker
}

nonisolated enum SpeakerAvatarEditChoice: Equatable, Sendable {
    case representative
    case automatic
    case manual(SpeakerAvatarTileSelection)
}

extension ContentViewModel {
    @discardableResult
    func applySpeakerAvatarEdit(
        segmentID: UUID,
        lineIndex: Int,
        choice: SpeakerAvatarEditChoice,
        scope: SpeakerAvatarEditScope
    ) -> Bool {
        guard let segmentIndex = subtitleIndex(for: segmentID),
              subtitles.indices.contains(segmentIndex) else { return false }
        let segment = subtitles[segmentIndex]
        let lineCount = max(
            1,
            SubtitleLineDisplayPolicy.displayLines(for: segment.text).count
        )
        let assignments = segment.resolvedSpeakerLineAssignments(lineCount: lineCount)
        guard assignments.indices.contains(lineIndex),
              let speakerID = SpeakerPresentation.normalizedID(assignments[lineIndex]),
              let speakerSlotIndex = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID)
        else { return false }

        let beforeSubtitles = subtitles
        let beforeStyle = subtitleStyleSettings
        switch scope {
        case .cue:
            var updated = segment
            for cueLineIndex in 0..<lineCount {
                updated = applyingSpeakerAvatarChoice(
                    choice,
                    to: updated,
                    lineIndex: cueLineIndex,
                    lineCount: lineCount
                )
            }
            var updatedSubtitles = subtitles
            updatedSubtitles[segmentIndex] = choice.isAutomatic
                ? preanalyzingSpeakerAvatarPerformance(in: updated)
                : updated
            subtitles = updatedSubtitles
        case .speaker:
            var style = subtitleStyleSettings.normalized
            switch choice {
            case .representative:
                style.setSpeakerAvatarPlaybackMode(.representative, for: speakerSlotIndex)
            case .automatic:
                style.setSpeakerAvatarPlaybackMode(.automatic, for: speakerSlotIndex)
            case .manual(let selection):
                style.setSpeakerAvatarDefaultSelection(selection, for: speakerSlotIndex)
            }
            subtitleStyleSettings = style.normalized
            subtitles = subtitles.map { candidate in
                let candidateLineCount = max(
                    1,
                    SubtitleLineDisplayPolicy.displayLines(for: candidate.text).count
                )
                let candidateAssignments = candidate.resolvedSpeakerLineAssignments(
                    lineCount: candidateLineCount
                )
                var updated = candidate
                for candidateLineIndex in candidateAssignments.indices
                    where SpeakerPresentation.normalizedID(candidateAssignments[candidateLineIndex]) == speakerID {
                    updated = applyingSpeakerAvatarChoice(
                        choice,
                        to: updated,
                        lineIndex: candidateLineIndex,
                        lineCount: candidateLineCount,
                        clearsCueOverrideForSpeakerDefault: true
                    )
                }
                return choice.isAutomatic
                    && candidateAssignments.contains(where: {
                        SpeakerPresentation.normalizedID($0) == speakerID
                    })
                    ? preanalyzingSpeakerAvatarPerformance(in: updated)
                    : updated
            }
        }

        guard beforeSubtitles != subtitles || beforeStyle != subtitleStyleSettings else {
            return false
        }
        let sourceWriteBack = applySourceSubtitleWriteBackIfNeeded(
            before: beforeSubtitles
        )
        subtitleEditHistory.registerChange(
            before: beforeSubtitles,
            after: subtitles,
            beforeSourceOverlays: sourceWriteBack?.overlayCommit?.beforeOverlays,
            afterSourceOverlays: sourceWriteBack?.overlayCommit?.afterOverlays,
            beforeSubtitleStyle: beforeStyle,
            afterSubtitleStyle: subtitleStyleSettings,
            navigationAnchor: SubtitleEditHistoryNavigationAnchor(
                frame: videoState.currentFrame, fps: videoState.normalizedFPS,
                selectedSubtitleID: segmentID
            )
        )
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = nil
        selectedSubtitleID = segmentID
        refreshSubtitleUnsavedChanges()
        logAutomation(
            "speaker_avatar_edit_applied",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "line_index": .int(lineIndex),
                "speaker": .string(speakerID),
                "scope": .string(scope.rawValue),
                "choice": .string(choice.logValue),
                "status": .string("ok")
            ]
        )
        return true
    }

    func preanalyzingSpeakerAvatarPerformance(
        in segment: SubtitleSegment
    ) -> SubtitleSegment {
        guard !segment.isGap,
              speakerAvatarAnalysisIsEnabled(for: segment) else { return segment }
        let lines = SubtitleLineDisplayPolicy.displayLines(for: segment.text)
        let resolvedLines = lines.isEmpty ? [segment.text] : lines
        let fps = canvasVideoState.normalizedFPS
        let frameRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        let envelope = speakerAvatarVoiceEnvelope(for: segment)
        var performances: [SpeakerAvatarCuePerformance?] = []
        performances.reserveCapacity(resolvedLines.count)

        for (lineIndex, line) in resolvedLines.enumerated() {
            let existing = segment.speakerAvatarPerformance(at: lineIndex)
            let seed = existing?.animationSeed
                ?? SpeakerAvatarStableHash.combine(
                    SpeakerAvatarStableHash.text(segment.id.uuidString),
                    UInt64(lineIndex + 1)
                )
            let expression = SpeakerAvatarExpressionAnalyzer.analyze(
                text: line,
                voiceEnvelope: envelope,
                segmentDurationFrames: max(1, frameRange.count),
                fps: fps
            )
            performances.append(
                SpeakerAvatarCuePerformance(
                    modeOverride: existing?.modeOverride,
                    manualSelection: existing?.manualSelection,
                    aiExpression: expression,
                    animationSeed: seed,
                    voiceEnvelope: envelope,
                    analyzedTextFingerprint: SpeakerAvatarStableHash.text(line)
                ).normalized
            )
        }
        return SubtitleSegment(
            id: segment.id,
            index: segment.index,
            start: segment.start,
            end: segment.end,
            text: segment.text,
            speaker: segment.speaker,
            speakerLineAssignments: segment.speakerLineAssignments,
            speakerAvatarLinePerformances: performances,
            isGap: segment.isGap,
            source: segment.source
        )
    }

    func preanalyzingSpeakerAvatarPerformances(
        in segments: [SubtitleSegment]
    ) -> [SubtitleSegment] {
        segments.map { preanalyzingSpeakerAvatarPerformance(in: $0) }
    }

    func preanalyzingSpeakerAvatarPerformancesIfNeeded(
        in segments: [SubtitleSegment],
        refreshesVoiceEnvelope: Bool = false
    ) -> [SubtitleSegment] {
        segments.map { segment in
            guard !segment.isGap else { return segment }
            let lines = SubtitleLineDisplayPolicy.displayLines(for: segment.text)
            let resolvedLines = lines.isEmpty ? [segment.text] : lines
            let isCurrent = resolvedLines.enumerated().allSatisfy { lineIndex, line in
                segment.speakerAvatarPerformance(at: lineIndex)?
                    .analyzedTextFingerprint == SpeakerAvatarStableHash.text(line)
            }
            return isCurrent && !refreshesVoiceEnvelope
                ? segment
                : preanalyzingSpeakerAvatarPerformance(in: segment)
        }
    }

    func analyzeCurrentSpeakerAvatarPerformancesIfNeeded(
        refreshesVoiceEnvelope: Bool = false
    ) {
        let before = subtitles
        let analyzed = preanalyzingSpeakerAvatarPerformancesIfNeeded(
            in: before,
            refreshesVoiceEnvelope: refreshesVoiceEnvelope
        )
        guard analyzed != before else { return }
        subtitles = analyzed
        _ = applySourceSubtitleWriteBackIfNeeded(before: before)
    }

    private func speakerAvatarVoiceEnvelope(
        for segment: SubtitleSegment
    ) -> SpeakerAvatarVoiceEnvelope? {
        let peaks = waveformPeaks
        let duration = canvasVideoState.duration
        let hasWaveform = !peaks.isEmpty && duration.isFinite && duration > 0
        let hasAuthoritativeVAD: Bool
        switch waveformSpeechRegionLoadState {
        case .loaded, .empty:
            hasAuthoritativeVAD = true
        case .idle, .loading, .cancelled:
            hasAuthoritativeVAD = false
        }
        guard hasWaveform || hasAuthoritativeVAD else { return nil }

        let start = hasWaveform
            ? min(duration, max(0, segment.start))
            : max(0, segment.start)
        let end = hasWaveform
            ? min(duration, max(start, segment.end))
            : max(start, segment.end)
        let samples: [UInt8]
        if hasWaveform {
            let sampleCount = max(
                1,
                Int(((end - start) * Double(SpeakerAvatarVoiceEnvelope.sampleRate)).rounded(.up))
            )
            samples = (0..<sampleCount).map { sampleIndex in
                let time = min(
                    end,
                    start + (Double(sampleIndex) / Double(SpeakerAvatarVoiceEnvelope.sampleRate))
                )
                let progress = min(1, max(0, time / duration))
                let peakIndex = min(
                    peaks.count - 1,
                    max(0, Int((progress * Double(peaks.count - 1)).rounded()))
                )
                let energy = min(1, max(0, Double(abs(peaks[peakIndex]))))
                return UInt8((energy * 255).rounded())
            }
        } else {
            samples = []
        }

        let voiceActivityFrames: [UInt8]?
        if hasAuthoritativeVAD {
            let fps = canvasVideoState.normalizedFPS
            let segmentFrames = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            // The waveform owner stores snapped/merged ranges in ascending
            // order, so per-segment envelope refresh stays linear.
            let ranges = waveformSpeechRanges
            var rangeIndex = firstSpeakerAvatarSpeechRangeIndex(
                endingAfter: FrameClockSync.time(for: segmentFrames.lowerBound, fps: fps),
                in: ranges
            )
            // `segmentFrameRange.upperBound` is Taption's half-open end
            // boundary even though the compatibility API returns a
            // ClosedRange. Store exactly one activity decision per rendered
            // source frame so the persisted VAD gate lines up 1:1 with the
            // avatar presentation interval.
            voiceActivityFrames = (segmentFrames.lowerBound..<segmentFrames.upperBound).map { frame in
                let frameStart = FrameClockSync.time(for: frame, fps: fps)
                let frameEnd = FrameClockSync.time(for: frame + 1, fps: fps)
                while rangeIndex < ranges.count, ranges[rangeIndex].end <= frameStart {
                    rangeIndex += 1
                }
                guard rangeIndex < ranges.count else { return 0 }
                let range = ranges[rangeIndex]
                return range.start < frameEnd && range.end > frameStart ? 255 : 0
            }
        } else {
            voiceActivityFrames = nil
        }
        return SpeakerAvatarVoiceEnvelope(
            samples: samples,
            voiceActivityFrames: voiceActivityFrames
        )
    }

    private func firstSpeakerAvatarSpeechRangeIndex(
        endingAfter time: TimeInterval,
        in ranges: [WaveformSpeechRange]
    ) -> Int {
        var low = 0
        var high = ranges.count
        while low < high {
            let middle = (low + high) / 2
            if ranges[middle].end <= time {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }

    private func speakerAvatarAnalysisIsEnabled(
        for segment: SubtitleSegment
    ) -> Bool {
        let lineCount = max(
            1,
            SubtitleLineDisplayPolicy.displayLines(for: segment.text).count
        )
        let assignments = segment.resolvedSpeakerLineAssignments(lineCount: lineCount)
        let configuration = subtitleStyleSettings
            .speakerAvatarProjectConfiguration
            .normalized
        return assignments.indices.contains { lineIndex in
            if segment.speakerAvatarPerformance(at: lineIndex)?.modeOverride == .automatic {
                return true
            }
            guard let slotIndex = SubtitleStyleSettings.slotIndex(
                forSpeakerID: assignments[lineIndex]
            ) else { return false }
            let behavior = configuration.behavior(for: slotIndex)
            return behavior.character != nil && behavior.mode == .automatic
        }
    }

    private func applyingSpeakerAvatarChoice(
        _ choice: SpeakerAvatarEditChoice,
        to segment: SubtitleSegment,
        lineIndex: Int,
        lineCount: Int,
        clearsCueOverrideForSpeakerDefault: Bool = false
    ) -> SubtitleSegment {
        let existing = segment.speakerAvatarPerformance(at: lineIndex)
        let seed = existing?.animationSeed
            ?? SpeakerAvatarStableHash.combine(
                SpeakerAvatarStableHash.text(segment.id.uuidString),
                UInt64(lineIndex + 1)
            )
        let modeOverride: SpeakerAvatarPlaybackMode?
        let manualSelection: SpeakerAvatarTileSelection?
        if clearsCueOverrideForSpeakerDefault {
            modeOverride = nil
            manualSelection = nil
        } else {
            switch choice {
            case .representative:
                modeOverride = .representative
                manualSelection = nil
            case .automatic:
                modeOverride = .automatic
                manualSelection = nil
            case .manual(let selection):
                modeOverride = .manual
                manualSelection = selection
            }
        }
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: modeOverride,
            manualSelection: manualSelection,
            aiExpression: existing?.aiExpression,
            animationSeed: seed,
            voiceEnvelope: existing?.voiceEnvelope,
            analyzedTextFingerprint: existing?.analyzedTextFingerprint
        )
        return segment.updatingSpeakerAvatarPerformance(
            performance,
            at: lineIndex,
            visibleLineCount: lineCount
        )
    }
}

private extension SpeakerAvatarEditChoice {
    var isAutomatic: Bool {
        if case .automatic = self { return true }
        return false
    }

    var logValue: String {
        switch self {
        case .representative:
            return SpeakerAvatarPlaybackMode.representative.rawValue
        case .automatic:
            return SpeakerAvatarPlaybackMode.automatic.rawValue
        case .manual(let selection):
            return "manual_\(selection.pack.rawValue)_\(selection.tile)"
        }
    }
}
