import Foundation
import Testing
@testable import Taption

#if DEBUG

/// DEX-178 fix #5: device-free contract test for the owner-free console media
/// fixture resolver.
///
/// The `TAPTION_TEST_CONSOLE_AUTORUN=all` sweep launches every catalog plan
/// owner-free. Any plan flagged `requiresStagedMedia` MUST end up with real media
/// on disk once it flows through `BetaDeviceTestMediaFixture.resolve`; a plan that
/// launches without a resolvable fixture is exactly the DEX-178 failure
/// (`media_file_exists=false` / `media_missing`). This test fails if any such
/// plan cannot resolve a fixture, so the regression cannot silently return.
///
/// Fully device-free and deterministic: the resolver writes a placeholder MP4 +
/// `.srt` under XCTest (mirroring `SubtitleVideoExportRenderer`'s test stub), so
/// no `AVAssetWriter` encode and no simulator media are required.
struct BetaDeviceTestMediaFixtureContractTests {

    private func makeConfiguration(
        for plan: BetaDeviceTestPlan,
        directory: URL
    ) -> BetaDeviceTestConfiguration {
        BetaDeviceTestConfiguration.make(
            environment: [
                "TAPTION_BETA_DEVICE_TEST_PLAN": plan.rawValue,
                "TAPTION_BETA_DEVICE_TEST_DIRECTORY": directory.path
            ]
        )
    }

    @Test func everyStagedMediaPlanResolvesAFixture() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("BetaDeviceTestMediaFixtureContract", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }

        let stagedMediaPlans = TestConsoleCatalog.allPlans.filter {
            TestConsoleCatalog.planItem(for: $0)?.requiresStagedMedia == true
        }
        // Guard against the catalog silently losing every media-requiring plan.
        #expect(!stagedMediaPlans.isEmpty)

        for plan in stagedMediaPlans {
            let directory = base.appendingPathComponent(plan.rawValue, isDirectory: true)
            let configuration = makeConfiguration(for: plan, directory: directory)

            // Precondition: owner-free, the media does NOT exist yet.
            #expect(!FileManager.default.fileExists(atPath: configuration.mediaURL.path))

            let resolved = await BetaDeviceTestMediaFixture.resolve(configuration: configuration)

            #expect(
                FileManager.default.fileExists(atPath: resolved.mediaURL.path),
                "plan \(plan.rawValue) requires staged media but no fixture was resolved"
            )
            if let subtitleURL = resolved.pairedSubtitleURL {
                #expect(
                    FileManager.default.fileExists(atPath: subtitleURL.path),
                    "plan \(plan.rawValue) paired subtitle fixture missing"
                )
            }
        }
    }

    /// Bundle-resource resolution hook: until Dex commits real samples into
    /// `Resources/`, no bundled asset resolves, so the resolver falls back to the
    /// synthetic fixture (or, under XCTest, the deterministic placeholder). This
    /// pins the current owner-free state and documents the hook Dex fills.
    @Test func noBundledSampleResolvesUntilAssetsAreCommitted() {
        // No real AV1 binary can be produced on-device / in-env, so it must be
        // bundled by Dex; absent that, the AV1 skip path is the honest outcome.
        #expect(!BetaDeviceTestMediaFixture.hasBundledAV1Sample())
        #expect(BetaDeviceTestMediaFixture.bundledSampleURL(for: .av1Route) == nil)
        #expect(BetaDeviceTestMediaFixture.bundledSampleURL(for: .av1CancelCleanup) == nil)
        #expect(BetaDeviceTestMediaFixture.bundledSampleURL(for: .videoAnalysis) == nil)
    }

    /// An intentional `skipped` terminal (AV1 needs_bundled_av1_asset) must be
    /// classified as non-failing by the run-store outcome, so the `=all`
    /// aggregate is not falsely red on an asset that cannot be produced
    /// on-device. Any OTHER non-"ok" completed status stays a failure.
    @Test func intentionalSkipTerminalIsNotAFailure() {
        let skipLine = """
        {"event":"beta_device_test_completed","workflow":"av1_route","status":"skipped","reason":"needs_bundled_av1_asset"}
        """
        let skipOutcome = BetaDeviceTestRunStore.outcome(fromProofLogData: Data(skipLine.utf8))
        #expect(skipOutcome.status == .completed)

        let failLine = """
        {"event":"beta_device_test_completed","workflow":"av1_route","status":"failed","reason":"source_not_av1"}
        """
        let failOutcome = BetaDeviceTestRunStore.outcome(fromProofLogData: Data(failLine.utf8))
        #expect(failOutcome.status == .failed)
    }

    @Test func nonStagedMediaPlanIsLeftUntouched() async throws {
        let plan = BetaDeviceTestPlan.modelStorageDeleteUnusedAssertions
        // Sanity: this plan is the catalog's non-staged plan.
        #expect(TestConsoleCatalog.planItem(for: plan)?.requiresStagedMedia == false)

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BetaDeviceTestMediaFixtureContract-nostage", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let configuration = makeConfiguration(for: plan, directory: directory)
        let resolved = await BetaDeviceTestMediaFixture.resolve(configuration: configuration)

        // The resolver must not fabricate media for a plan that doesn't need it.
        #expect(!FileManager.default.fileExists(atPath: resolved.mediaURL.path))
    }
}
#endif
