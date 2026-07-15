import Foundation

nonisolated struct SubtitleSegment: Identifiable, Equatable, Codable, Sendable {
    static let manualAddRowSource = "manual_add_row"

    let id: UUID
    let index: Int
    let start: TimeInterval
    let end: TimeInterval
    let text: String
    let speaker: String?
    let speakerLineAssignments: [String?]?
    let isGap: Bool
    let source: String?

    var detail: String? {
        source
    }

    var isBlankSubtitle: Bool {
        !isGap && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isBlankManualAddRow: Bool {
        source == Self.manualAddRowSource && isBlankSubtitle
    }

    nonisolated init(
        id: UUID = UUID(),
        index: Int,
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        speaker: String? = nil,
        speakerLineAssignments: [String?]? = nil,
        isGap: Bool = false,
        source: String? = nil
    ) {
        let normalizedSpeaker = SpeakerPresentation.normalizedStoredSpeaker(speaker)
        let normalizedLineAssignments = SpeakerPresentation.normalizedLineAssignments(
            speakerLineAssignments ?? []
        )
        let resolvedSpeaker = normalizedLineAssignments.first(where: { $0 != nil }) ?? normalizedSpeaker
        self.id = id
        self.index = index
        self.start = start
        self.end = end
        self.text = text
        self.speaker = resolvedSpeaker
        self.speakerLineAssignments = normalizedLineAssignments.isEmpty ? nil : normalizedLineAssignments
        self.isGap = isGap
        self.source = source
    }

    nonisolated init(
        id: UUID = UUID(),
        index: Int,
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        detail: String?,
        speaker: String? = nil,
        speakerLineAssignments: [String?]? = nil,
        isGap: Bool = false
    ) {
        self.init(
            id: id,
            index: index,
            start: start,
            end: end,
            text: text,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            isGap: isGap,
            source: detail
        )
    }

    func updatingText(_ newText: String, source newSource: String? = nil) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: start,
            end: end,
            text: newText,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            isGap: isGap,
            source: newSource ?? source
        )
    }

    func updatingSpeaker(_ newSpeaker: String?) -> SubtitleSegment {
        let normalizedSpeaker = SpeakerPresentation.normalizedStoredSpeaker(newSpeaker)
        let resolvedAssignments: [String?]?
        if let speakerLineAssignments, !speakerLineAssignments.isEmpty {
            resolvedAssignments = speakerLineAssignments.map { _ in normalizedSpeaker }
        } else {
            resolvedAssignments = nil
        }
        return SubtitleSegment(
            id: id,
            index: index,
            start: start,
            end: end,
            text: text,
            speaker: normalizedSpeaker,
            speakerLineAssignments: resolvedAssignments,
            isGap: isGap,
            source: source
        )
    }

    func resolvedSpeakerLineAssignments(lineCount: Int) -> [String?] {
        SpeakerPresentation.lineAssignments(
            storedAssignments: speakerLineAssignments,
            fallbackSpeaker: speaker,
            lineCount: lineCount
        )
    }

    func updatingSpeakerLineAssignments(_ assignments: [String?]) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: start,
            end: end,
            text: text,
            speaker: assignments.first(where: { SpeakerPresentation.normalizedStoredSpeaker($0) != nil }) ?? nil,
            speakerLineAssignments: assignments,
            isGap: isGap,
            source: source
        )
    }

    func updatingSpeakerLineAssignment(_ newSpeaker: String?, at lineIndex: Int, visibleLineCount: Int) -> SubtitleSegment {
        guard lineIndex >= 0 else { return self }
        var assignments = resolvedSpeakerLineAssignments(lineCount: max(lineIndex + 1, visibleLineCount))
        if lineIndex >= assignments.count {
            assignments.append(contentsOf: repeatElement(nil, count: lineIndex - assignments.count + 1))
        }
        assignments[lineIndex] = SpeakerPresentation.normalizedStoredSpeaker(newSpeaker)
        return updatingSpeakerLineAssignments(assignments)
    }

    func updatingIndex(_ newIndex: Int) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: newIndex,
            start: start,
            end: end,
            text: text,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            isGap: isGap,
            source: source
        )
    }

    /// Returns a copy carrying a brand-new identity. Used when a single caption
    /// is split into two independent rows across a removed clip boundary so the
    /// original row's id/undo lineage stays with the near half (Phase 5 I3).
    func withNewIdentity() -> SubtitleSegment {
        SubtitleSegment(
            id: UUID(),
            index: index,
            start: start,
            end: end,
            text: text,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            isGap: isGap,
            source: source
        )
    }

    func updatingTiming(start newStart: TimeInterval, end newEnd: TimeInterval) -> SubtitleSegment {
        let normalizedStart = max(0, newStart.isFinite ? newStart : 0)
        let normalizedEnd = max(normalizedStart + 0.1, newEnd.isFinite ? newEnd : 0)
        return SubtitleSegment(
            id: id,
            index: index,
            start: normalizedStart,
            end: normalizedEnd,
            text: text,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            isGap: isGap,
            source: source
        )
    }

    /// Frame-native retiming: snaps both edges onto the clip frame grid and
    /// guarantees a `>= 1 frame` duration, so stored seconds always satisfy
    /// `start/end == Double(frame) / fps`. Interactive gen/edit paths should
    /// prefer this over the seconds `updatingTiming(start:end:)` seam, whose
    /// `+0.1 s` minimum is fps-dependent and un-aligns short edits. Uses pure
    /// arithmetic mirroring `FrameClockSync.time(for:fps:)` to avoid pulling a
    /// UX-layer dependency into the model.
    func updatingTiming(startFrame: Int, endFrame: Int, fps: Double) -> SubtitleSegment {
        let safeFPS: Double = (fps.isFinite && fps > 0) ? min(max(fps, 1), 240) : 30
        let clampedStartFrame = max(0, startFrame)
        let clampedEndFrame = max(clampedStartFrame + 1, endFrame)
        return SubtitleSegment(
            id: id,
            index: index,
            start: Double(clampedStartFrame) / safeFPS,
            end: Double(clampedEndFrame) / safeFPS,
            text: text,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            isGap: isGap,
            source: source
        )
    }

    static let examples: [SubtitleSegment] = [
        SubtitleSegment(index: 1, start: 587.54, end: 588.99, text: "그래서 3층 가서", detail: nil, speaker: "00"),
        SubtitleSegment(index: 2, start: 591.34, end: 596.13, text: "스핀오프 영상 일단 보고", detail: "그리고 이제 2층 한번 구경해 보도록 하겠습니다", speaker: "01"),
        SubtitleSegment(index: 3, start: 602.80, end: 606.76, text: "시네마 이거 보러 왔습니다", detail: "이거 보러 왔고", speaker: "00"),
        SubtitleSegment(index: 4, start: 609.46, end: 610.86, text: "QR 코드", detail: "아슬아슬 수노자동차 구축작전이네", speaker: "02"),
        SubtitleSegment(index: 5, start: 615.67, end: 619.42, text: "그래서 오기 30분 간격으로 해서", detail: "9시 반부터 7시까지 있네", speaker: "01"),
        SubtitleSegment(index: 6, start: 629.76, end: 633.38, text: "이거 예약해야 돼요?", detail: "네", speaker: "00"),
        SubtitleSegment(index: 7, start: 637.09, end: 650.80, text: "이렇게 그냥 강당 안에서 상영을 해주네요", detail: "(작년이 좀 더 좋긴 하다 뭔가 강당은 느낌이 안난다)", speaker: "02")
    ]
}
