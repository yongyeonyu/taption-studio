import Foundation
import Testing
@testable import Taption

/// Mechanical ownership checks for the compiled waveform geometry boundary.
/// This suite is separate so it can stay green even while unrelated, broader
/// architecture migrations remain unfinished elsewhere in the app.
struct TaptionWaveformRuntimeBoundaryTests {
    @Test("waveform geometry ships only from the sealed runtime binary")
    func waveformGeometryUsesTheLockedBinaryImplementation() throws {
        let packageRoot = Self.iosRootURL
            .appendingPathComponent("Packages/TaptionCoreEngine")
        let manifest = try String(
            contentsOf: packageRoot.appendingPathComponent("Package.swift"),
            encoding: .utf8
        )
        let compatibility = try String(
            contentsOf: packageRoot.appendingPathComponent(
                "Sources/TaptionCoreEngine/Waveform/TaptionWaveformRuntimeCompatibility.swift"
            ),
            encoding: .utf8
        )
        let buildScript = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "Scripts/build_taption_waveform_runtime_xcframework.sh"
            ),
            encoding: .utf8
        )
        let binaries = packageRoot.appendingPathComponent("Binaries")

        #expect(manifest.contains("dependencies: [\"TaptionWaveformRuntime\"]"))
        #expect(manifest.contains(".binaryTarget("))
        #expect(manifest.contains("name: \"TaptionWaveformRuntime\""))
        #expect(
            manifest.contains(
                "path: \"Binaries/TaptionWaveformRuntime.xcframework\""
            )
        )
        for excludedSource in [
            "Waveform/WaveformRasterSafeWindowPolicy.swift",
            "Waveform/WaveformRetainedPagePlan.swift"
        ] {
            #expect(
                manifest.contains("\"\(excludedSource)\""),
                "the reviewable source must be excluded from package compilation"
            )
        }
        for alias in [
            "WaveformRasterSafeWindowPolicy",
            "WaveformRetainedPagePlan"
        ] {
            #expect(compatibility.contains("public typealias \(alias) ="))
            #expect(compatibility.contains("TaptionWaveformRuntime.\(alias)"))
        }
        #expect(compatibility.contains("@_exported import TaptionWaveformRuntime"))
        #expect(buildScript.contains("Refusing to freeze an uncommitted waveform source"))
        #expect(buildScript.contains("Refusing to overwrite an existing sealed waveform runtime"))
        #expect(buildScript.contains("--verify-existing"))
        #expect(buildScript.contains("shasum -a 256 -c"))
        #expect(buildScript.contains("hash-object"))
        #expect(buildScript.contains("PolicySourceRevision"))
        #expect(buildScript.contains("artifact file set does not match binary lock"))
        #expect(buildScript.contains("TaptionWaveformRuntimePolicySourceRevision"))

        for requiredArtifact in [
            "TaptionWaveformRuntime.xcframework/Info.plist",
            "TaptionWaveformRuntime.sources.sha256",
            "TaptionWaveformRuntime.binary.sha256",
            "TaptionWaveformRuntime.lock.plist"
        ] {
            #expect(
                FileManager.default.fileExists(
                    atPath: binaries.appendingPathComponent(requiredArtifact).path
                ),
                "missing sealed waveform artifact: \(requiredArtifact)"
            )
        }
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
