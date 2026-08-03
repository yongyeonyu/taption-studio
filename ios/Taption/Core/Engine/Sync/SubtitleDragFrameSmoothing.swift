import TaptionCoreEngine

nonisolated struct SubtitleDragFrameSmoother: Equatable, Sendable {
    private var packageSmoother: TaptionCoreEngine.SubtitleDragFrameSmoother

    var acceptedFrame: Int? { packageSmoother.acceptedFrame }
    var jitterFrames: Int { packageSmoother.jitterFrames }
    var reverseConfirmations: Int { packageSmoother.reverseConfirmations }
    var minimumStepFrames: Int { packageSmoother.minimumStepFrames }

    init(jitterFrames: Int = 1, reverseConfirmations: Int = 2, minimumStepFrames: Int = 1) {
        packageSmoother = TaptionCoreEngine.SubtitleDragFrameSmoother(
            jitterFrames: jitterFrames,
            reverseConfirmations: reverseConfirmations,
            minimumStepFrames: minimumStepFrames
        )
    }

    static func immediateResponse() -> SubtitleDragFrameSmoother {
        SubtitleDragFrameSmoother(
            packageSmoother: .immediateResponse()
        )
    }

    static func wholeSegmentMove() -> SubtitleDragFrameSmoother {
        SubtitleDragFrameSmoother(
            packageSmoother: .wholeSegmentMove()
        )
    }

    mutating func reset(anchorFrame: Int? = nil) {
        packageSmoother.reset(anchorFrame: anchorFrame)
    }

    mutating func filteredFrame(_ requestedFrame: Int) -> Int {
        packageSmoother.filteredFrame(requestedFrame)
    }

    private init(packageSmoother: TaptionCoreEngine.SubtitleDragFrameSmoother) {
        self.packageSmoother = packageSmoother
    }
}
