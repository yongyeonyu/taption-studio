import Foundation

struct VideoFrameJumpDraftState: Equatable {
    /// Identity of one 프레임 이동 popup presentation. Constant for the life of a
    /// draft (every edit below is a mutation of the same presentation) and
    /// different for every new one, so a deferred action can name the exact
    /// presentation it belongs to. Frame values cannot: reopening the popup on
    /// the same frame is a different presentation with the same numbers.
    let presentationToken: UUID
    let originalFrame: Int
    private(set) var frameText: String
    let totalFrames: Int
    let fps: Double
    private(set) var replacesOnNextDigit: Bool

    init(currentFrame: Int, totalFrames: Int, fps: Double) {
        self.presentationToken = UUID()
        self.totalFrames = max(0, totalFrames)
        self.fps = FrameClockSync.normalizeFPS(fps)
        let clampedFrame = FrameClockSync.clampedFrame(currentFrame, totalFrames: self.totalFrames)
        self.originalFrame = clampedFrame
        self.frameText = String(clampedFrame)
        self.replacesOnNextDigit = true
    }

    var committedFrame: Int? {
        guard let rawFrame = Int(frameText) else {
            return nil
        }
        return FrameClockSync.clampedFrame(rawFrame, totalFrames: totalFrames)
    }

    var displayFrame: Int {
        committedFrame ?? originalFrame
    }

    var timeText: String {
        FrameClockSync.clockText(frame: displayFrame, fps: fps)
    }

    var frameRangeText: String {
        "0-\(totalFrames)"
    }

    var canCommit: Bool {
        committedFrame != nil
    }

    var isPrimedForReplacement: Bool {
        replacesOnNextDigit
    }

    private static let maxFrameTextDigits = 15

    mutating func updateFrameText(_ text: String) {
        frameText = String(text.filter { $0.isNumber }.prefix(Self.maxFrameTextDigits))
        replacesOnNextDigit = false
    }

    mutating func enterDigit(_ digit: Int) {
        guard (0...9).contains(digit) else { return }
        if replacesOnNextDigit || frameText.isEmpty {
            frameText = String(digit)
        } else if frameText.count < Self.maxFrameTextDigits {
            frameText.append(String(digit))
        }
        replacesOnNextDigit = false
    }

    mutating func clear() {
        frameText = ""
        replacesOnNextDigit = false
    }

    mutating func backspace() {
        if replacesOnNextDigit {
            frameText = ""
            replacesOnNextDigit = false
            return
        }
        guard !frameText.isEmpty else { return }
        frameText.removeLast()
    }

    mutating func step(_ delta: Int) {
        let baseFrame = committedFrame ?? originalFrame
        frameText = String(FrameClockSync.clampedFrame(baseFrame + delta, totalFrames: totalFrames))
        replacesOnNextDigit = false
    }
}
