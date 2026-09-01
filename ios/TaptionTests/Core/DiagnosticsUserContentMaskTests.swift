import Foundation
import Testing
@testable import Taption

/// A shared bug report leaves the device, so nothing user-authored may survive
/// inside it. These pin the masks themselves and the field-key policy applied to
/// every record before it reaches disk.
struct DiagnosticsUserContentMaskTests {
    @Test func textMaskKeepsLengthAndIdentityButNotContent() {
        let subtitle = "대표님 안녕하세요 rachel@example.com"
        let masked = DiagnosticsUserContentMask.text(subtitle)

        #expect(!masked.contains("대표님"))
        #expect(!masked.contains("example.com"))
        #expect(masked.hasPrefix("len=\(subtitle.count) h="))
        // Stable: the same text always yields the same token, so "did the text
        // change between these two events" stays answerable.
        #expect(masked == DiagnosticsUserContentMask.text(subtitle))
        #expect(masked != DiagnosticsUserContentMask.text(subtitle + "!"))
        #expect(DiagnosticsUserContentMask.text("") == "len=0")
    }

    @Test func filenameMaskKeepsOnlyTheExtension() {
        let masked = DiagnosticsUserContentMask.filename("김대표_인터뷰_최종.MOV")
        #expect(!masked.contains("김대표"))
        #expect(!masked.contains("인터뷰"))
        #expect(masked.hasSuffix(".mov"))
        #expect(masked.count == 12) // 8 hex + "." + "mov"
        #expect(DiagnosticsUserContentMask.filename("Untitled").count == 8)
        #expect(DiagnosticsUserContentMask.filename("") == "")
        // A full path is reduced to its (masked) last component.
        #expect(
            DiagnosticsUserContentMask.filename("/private/var/media/clip.mp4")
                == DiagnosticsUserContentMask.filename("clip.mp4")
        )
    }

    @Test func displayNameMaskKeepsTokenAndLength() {
        let masked = DiagnosticsUserContentMask.displayName("2026 신제품 발표 프로젝트")
        #expect(!masked.contains("신제품"))
        #expect(masked.hasSuffix("#\("2026 신제품 발표 프로젝트".count)"))
        #expect(DiagnosticsUserContentMask.displayName("") == "")
    }

    @Test func pathMaskKeepsDepthAndExtensionOnly() {
        let masked = DiagnosticsUserContentMask.path("/var/mobile/Containers/Data/Documents/여름휴가.mp4")
        #expect(!masked.contains("여름휴가"))
        #expect(!masked.contains("Containers"))
        #expect(masked.hasPrefix("depth=6 leaf="))
        #expect(masked.hasSuffix(".mp4"))
        #expect(DiagnosticsUserContentMask.path("") == "")
    }

    // MARK: - Field policy

    @Test func policyMasksFilenameDisplayNameTextAndPathKeys() {
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "filename", value: "a.mp4") == .filename)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "media_filename", value: "a.mp4") == .filename)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "project_filename", value: "a.aiss") == .filename)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "source_name", value: "clip") == .displayName)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "source_names", value: "a,b") == .displayName)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "display_name", value: "x") == .displayName)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "project", value: "x") == .displayName)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "project_title", value: "x") == .displayName)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "title", value: "x") == .displayName)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "chapter_title", value: "x") == .text)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "merged_text", value: "x") == .text)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "displayed_rows", value: "[]") == .text)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "location", value: "37.3, -122.0") == .text)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "source_key", value: "file:///private/clip.mov") == .text)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "reason", value: "private/clip.mov failed") == .text)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "terminal_reason", value: "clip.mov") == .text)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "video_path", value: "/a/b.mp4") == .path)
    }

    @Test func policyLeavesNonUserContentAlone() {
        // Counts, frames, UUIDs, geometry and status vocabulary are diagnostics,
        // not user content.
        for key in [
            "status", "segment_count", "frame", "surface_id",
            "segment_id", "duration_frames", "content_offset_x", "path_extension",
            "model_base_path", "model_install_local_path", "path_tail"
        ] {
            #expect(
                DiagnosticsUserContentMaskPolicy.rule(forKey: key, value: "/Library/Whisper/x") == nil,
                "\(key) must not be masked"
            )
        }
        // Route descriptors share the `_path` suffix but are not filesystem paths.
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "fast_path", value: "direct") == nil)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "input_path", value: "synchronized") == nil)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "reason", value: "cache_miss") == .text)
        #expect(DiagnosticsUserContentMaskPolicy.rule(forKey: "terminal_reason", value: "stale-generation") == .text)
    }

    @Test func maskedFieldsRewritesOnlyStringUserContent() {
        let fields: [String: AutomationLogValue] = [
            "filename": .string("여행영상.mp4"),
            "source_name": .string("여행 프로젝트"),
            "chapter_title": .string("오프닝"),
            "displayed_rows": .string("[{\"rowID\":\"file\",\"value\":\"가족여행.mp4\"}]"),
            "location": .string("37.33490, -122.00902 | 12.5m"),
            "video_path": .string("/var/mobile/여행영상.mp4"),
            "source_key": .string("file:///var/mobile/여행영상.mp4"),
            "reason": .string("여행영상.mp4 could not be opened"),
            "segment_count": .int(12),
            "status": .string("ok"),
            "merges_identical_adjacent_text": .bool(true)
        ]
        let masked = DiagnosticsUserContentMaskPolicy.maskedFields(fields)

        #expect(masked["segment_count"] == .int(12))
        #expect(masked["status"] == .string("ok"))
        #expect(masked["merges_identical_adjacent_text"] == .bool(true))
        for key in [
            "filename", "source_name", "chapter_title", "displayed_rows",
            "location", "video_path", "source_key", "reason"
        ] {
            guard case let .string(value) = masked[key] else {
                Issue.record("\(key) missing")
                continue
            }
            #expect(!value.contains("여행"))
            #expect(!value.contains("오프닝"))
            #expect(!value.contains("가족"))
            #expect(!value.contains("37.33490"))
        }
        #expect(masked["filename"] == .string(DiagnosticsUserContentMask.filename("여행영상.mp4")))
    }

    @Test func maskingIsOnForAppStoreBuildsAndOffForInternalOnes() {
        // Internal and TestFlight builds keep exact values: the owner's
        // device-test analyzers match media names against ground-truth fixtures.
        #expect(
            !DiagnosticsUserContentMaskPolicy.resolveIsEnabled(channel: .internalBuild, environment: [:])
        )
        #expect(
            DiagnosticsUserContentMaskPolicy.resolveIsEnabled(channel: .release, environment: [:])
        )
        // Explicit override wins in both directions so the behavior is provable.
        #expect(
            DiagnosticsUserContentMaskPolicy.resolveIsEnabled(
                channel: .internalBuild,
                environment: ["AISS_DIAGNOSTICS_USER_CONTENT_MASK": "1"]
            )
        )
        #expect(
            !DiagnosticsUserContentMaskPolicy.resolveIsEnabled(
                channel: .release,
                environment: ["AISS_DIAGNOSTICS_USER_CONTENT_MASK": "0"]
            )
        )
    }

    @Test func appliedFollowsTheResolvedPolicySwitch() {
        let fields: [String: AutomationLogValue] = ["filename": .string("clip.mp4")]
        #expect(
            DiagnosticsUserContentMaskPolicy.isEnabled
                == DiagnosticsUserContentMaskPolicy.resolveIsEnabled()
        )
        if DiagnosticsUserContentMaskPolicy.isEnabled {
            #expect(
                DiagnosticsUserContentMaskPolicy.applied(to: fields)
                    == DiagnosticsUserContentMaskPolicy.maskedFields(fields)
            )
        } else {
            #expect(DiagnosticsUserContentMaskPolicy.applied(to: fields) == fields)
        }
    }
}
