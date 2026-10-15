import Foundation
import TaptionCoreEngine

nonisolated struct BatchCaptionQueueStageFailure: Error, LocalizedError {
    let stage: AutoCaptionMenuRunStage
    let reason: String
    let detail: String
    var errorDescription: String? { detail }
}

nonisolated struct BatchCaptionQueueFailureDetail: Codable, Equatable, Sendable {
    let phase: BatchCaptionQueueItemPhase
    let stage: AutoCaptionMenuRunStage?
    let reason: String?
    let message: String
    let domain: String
    let code: Int
    let path: String?
    let underlying: [String]

    init(error: Error, phase: BatchCaptionQueueItemPhase) {
        self.phase = phase
        let failure = error as? BatchCaptionQueueStageFailure
        stage = failure?.stage
        reason = failure?.reason
        message = error.localizedDescription
        let diagnostic = error as NSError
        domain = diagnostic.domain
        code = diagnostic.code
        var diagnosticPath = diagnostic.userInfo[NSFilePathErrorKey] as? String
            ?? (diagnostic.userInfo[NSURLErrorKey] as? URL)?.path
        var causes: [String] = []
        var cause = diagnostic.userInfo[NSUnderlyingErrorKey] as? NSError
        var seen: Set<ObjectIdentifier> = [ObjectIdentifier(diagnostic)]
        while let current = cause, causes.count < 8, seen.insert(ObjectIdentifier(current)).inserted {
            if diagnosticPath == nil {
                diagnosticPath = current.userInfo[NSFilePathErrorKey] as? String
                    ?? (current.userInfo[NSURLErrorKey] as? URL)?.path
            }
            causes.append("\(current.domain) (\(current.code)): \(current.localizedDescription)")
            cause = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        underlying = causes
        path = diagnosticPath
    }

    func text(localization: AppUILocalization) -> String {
        let stageTitle: String
        switch stage {
        case .vad: stageTitle = AppUIStrings.vadSectionTitle
        case .autoCaption: stageTitle = AppUIStrings.sttMenuTitle
        case .cutAnalysis: stageTitle = AppUIStrings.cutAnalysisSectionTitle
        case .speakerRecognition: stageTitle = AppUIStrings.speakerRecognitionSectionTitle
        case .translation: stageTitle = AppUIStrings.autoTranslationTitle
        case nil: stageTitle = phase.title
        }
        return localization.text(BatchCaptionQueueStrings.failureDetailTemplate, replacements: [
            "{stage}": localization.text(stageTitle), "{message}": localization.text(message),
            "{domain}": domain, "{code}": String(code),
            "{reason}": reason ?? phase.rawValue,
            "{path}": path ?? "—", "{underlying}": underlying.joined(separator: "\n")
        ])
    }
}
