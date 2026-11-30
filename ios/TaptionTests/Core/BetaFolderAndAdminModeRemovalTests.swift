import Foundation
import Testing
@testable import Taption

/// Owner (2026-07-29), two directives pinned here so neither can silently come
/// back:
///
///  1. "나는 베타 폴더 지우고 싶음" / "폴더만 없애고 기능은 유지" — every
///     `Beta/` source directory is gone, but the code that lived in it (FCPXML,
///     burned subtitle video, LumaFusion, the Final Cut bundle) still ships and
///     is still reachable from the release UI.
///  2. Admin mode — the in-memory `adminModeOverride` flipped by a hidden
///     quadrant-tap gesture — was removed wholesale. The only thing that can
///     open an internal/dev surface is the compile-time build channel, which
///     is exactly the HARD RELEASE CONTRACT the override used to be a hole in.
struct BetaFolderAndAdminModeRemovalTests {

    // MARK: - 1. No Beta directories

    /// If anyone re-creates `Core/Beta`, `UI/Beta` or `UX/Beta`, this fails.
    @Test func appSourceTreeContainsNoBetaDirectory() throws {
        let appRoot = repositoryIOSRoot().appendingPathComponent("Taption", isDirectory: true)
        let enumerator = try #require(
            FileManager.default.enumerator(
                at: appRoot,
                includingPropertiesForKeys: [.isDirectoryKey]
            )
        )

        var offenders: [String] = []
        for case let url as URL in enumerator {
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            guard isDirectory, url.lastPathComponent == "Beta" else { continue }
            offenders.append(url.path)
        }

        #expect(offenders.isEmpty, "Beta source directories must stay deleted: \(offenders)")
    }

    /// The moved code kept its home, not just its compilation. These are the
    /// files the owner explicitly said must keep working after the folder went
    /// away.
    @Test func movedExportSourcesLiveUnderRelease() throws {
        for relativePath in [
            "Taption/Core/Release/Export/FinalCutProjectExport.swift",
            "Taption/Core/Release/Export/FinalCutProjectBundleExport.swift",
            "Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift",
            "Taption/Core/Release/Export/SubtitleVideoExportRenderer.swift",
            "Taption/Core/Release/Export/LumaProjectExport.swift",
            "Taption/Core/Release/Export/LumaFusionProjectImport.swift",
            "Taption/UI/Release/ContentViewModel+ExportThirdParty.swift",
            "Taption/UI/Release/ContentViewModel+FinalCutBundleExport.swift",
            "Taption/UI/Release/SpeakerPalette.swift"
        ] {
            let url = repositoryIOSRoot().appendingPathComponent(relativePath)
            #expect(
                FileManager.default.fileExists(atPath: url.path),
                "moved out of Beta and must stay here: \(relativePath)"
            )
        }
    }

    /// Package extraction keeps the hard-won encoder findings explicit:
    /// audio drains concurrently with video, Simulator fails closed instead of
    /// falling back to software, and the hardware callback pipeline is bounded.
    @Test func burnedExportKeepsItsThreeDeviceFindings() throws {
        let renderer = try sourceFile(
            "Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift"
        )
        let encoder = try sourceFile(
            "Packages/TaptionVideoOutputKit/Sources/TaptionVideoOutputKit/HardwareVideoEncoder.swift"
        )
        #expect(renderer.contains("async let audioPump"))
        #expect(renderer.contains("HardwareVideoEncoder"))
        #expect(renderer.contains("HardwareVideoCompositor"))
        #expect(encoder.contains("VTCompressionSessionCreate"))
        // 33e84560c: the simulator guard is the shared encoder core's call.
        #expect(encoder.contains("EncoderPerformanceHints.canPrioritizeSpeed"))
        #expect(encoder.contains("required hardware encoder pipeline is full"))
        #expect(!renderer.contains("AVAssetExportSession"))
    }

    // MARK: - 2. Admin mode is gone

    /// No source file may reference the removed backdoor again. `AppEnvironment`
    /// is exempt only for the comment that records why it is gone.
    @Test func appSourcesReferenceNoAdminModeSymbol() throws {
        let appRoot = repositoryIOSRoot().appendingPathComponent("Taption", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: appRoot, includingPropertiesForKeys: nil))

        let bannedSymbols = [
            "adminModeOverride",
            "AdminGestureSequencePolicy",
            "AdminActivationGestureModifier",
            "adminActivationGesture",
            "toggleAdminMode",
            "AISS_TEST_FORCE_ADMIN_MODE"
        ]

        var offenders: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            guard let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                // Comments may name the removed symbols to explain the removal.
                guard !trimmed.hasPrefix("//") && !trimmed.hasPrefix("///") else { continue }
                for symbol in bannedSymbols where line.contains(symbol) {
                    offenders.append("\(url.lastPathComponent): \(symbol)")
                }
            }
        }

        #expect(offenders.isEmpty, "admin mode must stay removed: \(offenders)")
    }

    /// HARD RELEASE CONTRACT, now stronger than before: a release-channel build
    /// has no runtime path into an internal surface at all.
    @MainActor
    @Test func releaseChannelHasNoInternalSurface() {
        let release = AppEnvironment(environment: ["AISS_APP_CHANNEL": "release"])
        #expect(!release.supportsInternalBuildControls)

        let manager = ProductManager(appEnvironment: release)
        #expect(manager.surfaceMode == .release)
        #expect(manager.internalBuildConfiguration == nil)
        #expect(manager.featureAccessSnapshot.internalSettings == .hidden)
    }

    /// Even asking for the beta surface by launch argument cannot open it on a
    /// release channel — the forced value is only honoured for internal builds.
    @MainActor
    @Test func releaseChannelIgnoresForcedBetaSurface() {
        let manager = ProductManager(
            appEnvironment: AppEnvironment(
                environment: [
                    "AISS_APP_CHANNEL": "release",
                    "AISS_PRODUCT_SURFACE": "beta"
                ]
            )
        )
        #expect(manager.surfaceMode == .release)
        #expect(manager.internalBuildConfiguration == nil)
    }

    // MARK: - 3. UHD is not gated

    /// Paid app, no feature gating: the UHD subtitle-video export option is
    /// visible to every user, with no premium or internal-build predicate.
    @Test func uhdSubtitleVideoExportIsOpenToEveryUser() throws {
        let source = try sourceFile("Taption/UI/Release/SubtitleStylePanelView.swift")
        let assignment = try #require(
            source
                .split(separator: "\n")
                .first(where: { $0.contains("self.showsUHD =") })
        )
        #expect(assignment.contains("showsUHD ?? true"))
        #expect(!assignment.contains("isPremiumActive"))
    }

    /// Paid app, no feature gating: the second auto-caption model slot (STT2) is
    /// open on every channel, including the release channel a shipped App Store
    /// build runs on. It used to be internal-build-only, which silently hid the
    /// pooled auto-caption model list from real users.
    @MainActor
    @Test func stt2AutoCaptionSlotIsOpenOnEveryChannel() {
        for channel in ["release", "internal"] {
            let model = ContentViewModel(
                previewMode: false,
                appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": channel])
            )
            #expect(model.showsWhisperSTT2CandidateControls, "STT2 must stay open on \(channel)")
        }
    }

    /// The gate is a constant, not a resolved value — nothing may re-derive it
    /// from the build channel, a premium flag or a distribution probe.
    @Test func stt2GateIsAConstantNotAChannelLookup() throws {
        let source = try sourceFile("Taption/UI/Release/ContentViewModel.swift")
        let declaration = try #require(
            source
                .split(separator: "\n")
                .first(where: { $0.contains("var showsWhisperSTT2CandidateControls") })
        )
        #expect(declaration.contains("Bool { true }"))
        #expect(!source.contains("refreshWhisperSTT2DistributionAccess"))
    }

    // MARK: - Helpers

    private func repositoryIOSRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        try String(contentsOf: repositoryIOSRoot().appendingPathComponent(relativePath), encoding: .utf8)
    }
}
