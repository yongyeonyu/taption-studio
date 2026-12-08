import Foundation

struct HelpNoticeSection: Identifiable, Equatable, Sendable {
    let id: String
    let fileName: String
    let text: String
}

struct HelpNoticeComponent: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let sections: [HelpNoticeSection]
}

struct HelpNoticeCatalogResult: Equatable, Sendable {
    let components: [HelpNoticeComponent]
    let missingFiles: [String]

    var isComplete: Bool {
        missingFiles.isEmpty && !components.isEmpty
    }
}

enum HelpNoticeCatalog {
    struct Definition: Equatable, Sendable {
        let id: String
        let displayName: String
        let fileNames: [String]
    }

    // This allowlist is limited to notice files for bundled components that
    // the current Studio dependency audit classifies as commercially
    // compatible. Apple frameworks, Taption code, test-only packages, and the
    // separate external encoder are intentionally not presented as third-party
    // notices. Final legal approval remains an external release gate.
    static let definitions: [Definition] = [
        Definition(
            id: "argmax-oss",
            displayName: "Argmax OSS / WhisperKit",
            fileNames: ["Argmax-OSS-MIT.txt", "Argmax-OSS-NOTICES.txt"]
        ),
        Definition(
            id: "openai-whisper",
            displayName: "OpenAI Whisper",
            fileNames: ["OpenAI-Whisper-MIT.txt"]
        ),
        Definition(
            id: "libfvad",
            displayName: "libfvad",
            fileNames: ["libfvad-BSD-3-Clause.txt", "libfvad-PATENTS.txt"]
        ),
        Definition(
            id: "webrtc-apm",
            displayName: "WebRTC Audio Processing",
            fileNames: [
                "WebRTCAPM-LICENSE.txt",
                "WebRTCAPM-PATENTS.txt",
                "WebRTCAPM-Abseil-LICENSE.txt",
                "WebRTCAPM-RNNoise-LICENSE.txt"
            ]
        ),
        Definition(
            id: "dav1d",
            displayName: "dav1d",
            fileNames: ["dav1d-BSD-2-Clause.txt", "AOM-Patent-License-1.0.txt"]
        ),
        Definition(
            id: "libwebm",
            displayName: "libwebm",
            fileNames: ["libwebm-BSD-3-Clause.txt", "libwebm-WebM-Patent-Grant.txt"]
        ),
        Definition(
            id: "libvpx",
            displayName: "libvpx",
            fileNames: ["libvpx-BSD-3-Clause.txt", "libvpx-WebM-Patent-Grant.txt"]
        ),
        Definition(
            id: "opus",
            displayName: "Opus",
            fileNames: ["opus-BSD-3-Clause.txt"]
        ),
        Definition(
            id: "fluid-audio",
            displayName: "FluidAudio",
            fileNames: [
                "FluidAudio-Apache-2.0.txt",
                "FluidAudio-fastcluster-BSD-2-Clause.txt",
                "FluidAudio-VBx-Apache-2.0.txt"
            ]
        ),
        Definition(
            id: "fluid-inference",
            displayName: "FluidInference speaker-diarization model",
            fileNames: ["FluidInference-Speaker-Diarization-CC-BY-4.0.txt"]
        ),
        Definition(
            id: "cohere-transcribe",
            displayName: "Cohere Transcribe 2.0 models",
            fileNames: ["Cohere-Transcribe-Apache-2.0.txt"]
        ),
        Definition(
            id: "fontvibe-kaomoji",
            displayName: "fontvibe-kaomoji",
            fileNames: ["fontvibe-kaomoji-CC-BY-4.0.txt"]
        ),
        Definition(
            id: "fluent-emoji",
            displayName: "Fluent Emoji",
            fileNames: ["FluentEmoji-MIT.txt"]
        ),
        Definition(
            id: "d2coding",
            displayName: "D2Coding",
            fileNames: ["D2Coding-OFL-1.1.txt"]
        ),
        Definition(
            id: "posthog-ios",
            displayName: "PostHog iOS SDK",
            fileNames: ["PostHog-iOS-MIT.txt"]
        )
    ]

    static var requiredFileNames: [String] {
        var seen = Set<String>()
        return definitions
            .flatMap(\.fileNames)
            .filter { seen.insert($0).inserted }
    }

    static func load(bundle: Bundle = .main) -> HelpNoticeCatalogResult {
        var components: [HelpNoticeComponent] = []
        var missingFiles: [String] = []

        for definition in definitions {
            var sections: [HelpNoticeSection] = []
            for fileName in definition.fileNames {
                guard let url = noticeURL(for: fileName, bundle: bundle),
                      let text = try? String(contentsOf: url, encoding: .utf8),
                      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    missingFiles.append(fileName)
                    continue
                }
                sections.append(
                    HelpNoticeSection(
                        id: "\(definition.id).\(fileName)",
                        fileName: fileName,
                        text: text
                    )
                )
            }

            guard sections.count == definition.fileNames.count else { continue }
            components.append(
                HelpNoticeComponent(
                    id: definition.id,
                    displayName: definition.displayName,
                    sections: sections
                )
            )
        }

        let uniqueMissingFiles = missingFiles.reduce(into: [String]()) { result, fileName in
            if !result.contains(fileName) {
                result.append(fileName)
            }
        }
        guard uniqueMissingFiles.isEmpty else {
            return HelpNoticeCatalogResult(components: [], missingFiles: uniqueMissingFiles)
        }
        return HelpNoticeCatalogResult(components: components, missingFiles: uniqueMissingFiles)
    }

    private static func noticeURL(for fileName: String, bundle: Bundle) -> URL? {
        bundle.url(
            forResource: fileName,
            withExtension: nil,
            subdirectory: "ThirdPartyNotices"
        ) ?? bundle.url(
            forResource: "ThirdPartyNotices/\(fileName)",
            withExtension: nil
        ) ?? bundle.url(
            forResource: fileName,
            withExtension: nil
        )
    }
}
