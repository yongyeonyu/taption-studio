import Foundation

extension ContentViewModel {
    /// Records every mutation of the `subtitles` array from NLE timeline edits so a
    /// captured log pins exactly which path emptied the track (owner C1-1: clip
    /// split/delete "전체 자막이 날라가는" data loss). `real_count` excludes silence
    /// placeholders so a drop to zero real subtitles is unmistakable.
    func logNLESubtitleMutation(reason: String, before: Int) {
        let after = subtitles.count
        let realAfter = subtitles.filter { !$0.isGap }.count
        logAutomation(
            "nle_subtitle_mutation",
            fields: [
                "reason": .string(reason),
                "subtitle_count_before": .int(before),
                "subtitle_count_after": .int(after),
                "real_subtitle_count_after": .int(realAfter),
                "wiped_all": .bool(before > 0 && realAfter == 0),
                "status": .string(before > 0 && realAfter == 0 ? "all_subtitles_cleared" : "ok")
            ]
        )
    }
}
