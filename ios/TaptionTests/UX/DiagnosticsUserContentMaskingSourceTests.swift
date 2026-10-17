import Foundation
import Testing
@testable import Taption

/// Fail-closed source sweep for the 2026-08-04 log privacy audit.
///
/// Every emission site fixed by that audit is pinned here by its exact masked
/// expression, so re-introducing the raw project name, chapter title, media
/// path or filename into those events fails the suite instead of silently
/// shipping user content inside a bug report.
struct DiagnosticsUserContentMaskingSourceTests {
    /// `file path -> exact masked expressions that must remain present`.
    private static let maskedEmissionSites: [String: [String]] = [
        "Taption/UI/Release/ContentViewModel+ChapterExport.swift": [
            "\"chapter_title\": .string(DiagnosticsUserContentMask.text(title))"
        ],
        "Taption/UI/Release/ContentViewModel+ProjectOpenTiming.swift": [
            "\"project_open_path\": .string(DiagnosticsUserContentMask.path(context.projectPath))",
            "\"project_open_display_name\": .string(",
            "DiagnosticsUserContentMask.displayName(context.displayName)"
        ],
        "Taption/UI/Release/ContentViewModel+RecentProjectOpen.swift": [
            "\"video_path\": .string(DiagnosticsUserContentMask.path(videoPath))"
        ],
        "Taption/UI/Release/ContentViewModel+WhisperDeviceProof.swift": [
            "\"media_path\": .string(DiagnosticsUserContentMask.path(mediaURL))"
        ],
        // `.finalier` open replaced the deleted legacy open owner. Its events carry
        // the project name only under policy-masked keys (`project`,
        // `display_name`; see policyCoversEveryKnownUserContentFieldKey) and
        // never a title field.
        "Taption/UI/Release/ContentViewModel+TimelineFrameSidecars.swift": [
            "\"project\": .string(url.lastPathComponent)"
        ],
        "Taption/UI/Release/ContentViewModel+FCPXMLProjectApply.swift": [
            "\"display_name\": .string(recentDisplayName)"
        ],
        "Taption/UI/Release/ContentViewModel+ExportThirdParty.swift": [
            "DiagnosticsUserContentMask.displayName(inspectedProject.summary.projectTitle)"
        ],
        "Taption/Core/Common/Utilities/ContinuedAnalysisTaskCoordinator.swift": [
            "\"display_title\": .string(DiagnosticsUserContentMask.displayName(activeDisplayTitle))"
        ],
        "Taption/Core/Common/Diagnostics/TaptionDiagnosticsLogPackage.swift": [
            "DiagnosticsUserContentMask.path(relative)"
        ]
    ]

    /// Raw user content these events must never carry again.
    private static let forbiddenRawExpressions: [String: [String]] = [
        "Taption/UI/Release/ContentViewModel+ChapterExport.swift": [
            "\"chapter_title\": .string(title)"
        ],
        "Taption/UI/Release/ContentViewModel+ProjectOpenTiming.swift": [
            "\"project_open_path\": .string(context.projectPath)",
            "\"project_open_display_name\": .string(context.displayName)"
        ],
        "Taption/UI/Release/ContentViewModel+RecentProjectOpen.swift": [
            "\"video_path\": .string(videoPath)"
        ],
        "Taption/UI/Release/ContentViewModel+WhisperDeviceProof.swift": [
            "\"media_path\": .string(mediaURL.path)"
        ],
        "Taption/UI/Release/ContentViewModel+TimelineFrameSidecars.swift": [
            "\"title\": .string("
        ],
        "Taption/UI/Release/ContentViewModel+FCPXMLProjectApply.swift": [
            "\"title\": .string("
        ],
        "Taption/UI/Release/ContentViewModel+FCPXMLProjectOpen.swift": [
            "\"title\": .string("
        ],
        "Taption/UI/Release/ContentViewModel+ExportThirdParty.swift": [
            "\"project_title\": .string(inspectedProject.summary.projectTitle)"
        ],
        "Taption/Core/Common/Utilities/ContinuedAnalysisTaskCoordinator.swift": [
            "\"display_title\": .string(activeDisplayTitle)"
        ]
    ]

    @Test func auditedEmissionSitesStayMasked() throws {
        var observed = 0
        for (path, expressions) in Self.maskedEmissionSites {
            let source = try sourceText(path)
            for expression in expressions {
                #expect(source.contains(expression), "\(path) lost the mask: \(expression)")
                observed += 1
            }
        }
        #expect(observed == 11)
    }

    @Test func auditedEmissionSitesNeverRegainRawUserContent() throws {
        for (path, expressions) in Self.forbiddenRawExpressions {
            let source = try sourceText(path)
            for expression in expressions {
                #expect(
                    !source.contains(expression),
                    "\(path) re-introduced raw user content: \(expression)"
                )
            }
        }
    }

    @Test func bothDiagnosticWritersRunTheUserContentMaskPolicy() throws {
        let automation = try sourceText("Taption/Core/Common/Diagnostics/AutomationLogger.swift")
        #expect(
            automation.contains(
                "DiagnosticsUserContentMaskPolicy.applied(to:)"
            )
        )

        let interaction = try sourceText(
            "Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift"
        )
        #expect(
            interaction.contains(
                "DiagnosticsUserContentMaskPolicy.applied(to:)"
            )
        )
    }

    /// The mask policy has to keep covering the user-content field keys release
    /// sources actually emit; a new family added without a rule fails here.
    @Test func policyCoversEveryKnownUserContentFieldKey() {
        let knownKeys = [
            "filename", "media_filename", "project_filename", "subtitle_filename",
            "bridge_filename", "cached_filename", "proxy_filename", "output_filename",
            "zip_filename", "source_name", "source_names", "display_name",
            "display_title", "project", "project_title", "title",
            "chapter_title", "merged_text", "first_subtitle_text",
            "displayed_rows", "location", "source_key", "reason",
            "terminal_reason"
        ]
        for key in knownKeys {
            #expect(
                DiagnosticsUserContentMaskPolicy.rule(forKey: key, value: "sample.mov") != nil,
                "\(key) has no masking rule"
            )
        }
        #expect(
            DiagnosticsUserContentMaskPolicy.rule(forKey: "video_path", value: "/a/b.mov") == .path
        )
    }

    /// Release code must never hand a raw subtitle body to a log field. The
    /// internal `Taption/test` device harness is excluded: it is `#if DEBUG` and
    /// gated on `channel == .internalBuild`, so it cannot run in a public build.
    @Test func noReleaseSourceEmitsRawSubtitleText() throws {
        let taptionRoot = iosRoot().appendingPathComponent("Taption")
        let enumerator = try #require(
            FileManager.default.enumerator(at: taptionRoot, includingPropertiesForKeys: nil)
        )
        var offenders: [String] = []
        for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
            let relative = fileURL.path.replacingOccurrences(
                of: iosRoot().path + "/",
                with: ""
            )
            guard !relative.hasPrefix("Taption/test/") else { continue }
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            for pattern in [".string(segment.text)", ".string(subtitle.text)", ".string(row.text)"]
            where source.contains(pattern) {
                offenders.append("\(relative): \(pattern)")
            }
        }
        #expect(offenders.isEmpty, "raw subtitle text reached a log field: \(offenders)")
    }

    private func iosRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func sourceText(_ path: String) throws -> String {
        try String(contentsOf: iosRoot().appendingPathComponent(path), encoding: .utf8)
    }
}
