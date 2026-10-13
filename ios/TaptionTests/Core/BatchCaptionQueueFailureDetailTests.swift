import Foundation
import Testing
@testable import Taption

struct BatchCaptionQueueFailureDetailTests {
    @Test func nestedFileFailureRetainsPhaseCodePathAndUnderlyingCause() throws {
        let cause = NSError(domain: NSPOSIXErrorDomain, code: 28,
            userInfo: [NSLocalizedDescriptionKey: "No space"])
        let error = NSError(domain: NSCocoaErrorDomain, code: 640,
            userInfo: [NSLocalizedDescriptionKey: "Write failed", NSFilePathErrorKey: "/tmp/result.srt",
                       NSUnderlyingErrorKey: cause])
        let detail = BatchCaptionQueueFailureDetail(error: error, phase: .saving)
        #expect(detail.phase == .saving && detail.code == 640)
        #expect(detail.domain == NSCocoaErrorDomain && detail.path == "/tmp/result.srt")
        #expect(detail.underlying == ["NSPOSIXErrorDomain (28): No space"])
        #expect(try JSONDecoder().decode(BatchCaptionQueueFailureDetail.self,
            from: JSONEncoder().encode(detail)) == detail)
        let korean = detail.text(localization: .init(language: .korean))
        #expect(korean.contains("실패 단계:") && korean.contains("640") && korean.contains("No space"))
    }

    @Test func stageFailureAndLegacyQueueRecordsRemainReadable() throws {
        let detail = BatchCaptionQueueFailureDetail(error: BatchCaptionQueueStageFailure(
            stage: .cutAnalysis, reason: "failed", detail: "clip_analysis_failed"), phase: .analyzing)
        #expect(detail.stage == .cutAnalysis && detail.reason == "failed")
        var item = BatchCaptionQueueItem(source: .photos("reference"), displayName: "Source.mov")
        item.error = "Legacy failure"
        var record = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as? [String: Any])
        record.removeValue(forKey: "failureDetail")
        let restored = try JSONDecoder().decode(BatchCaptionQueueItem.self,
            from: JSONSerialization.data(withJSONObject: record))
        #expect(restored.error == "Legacy failure" && restored.failureDetail == nil)
    }
}
