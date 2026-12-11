//
//  TaptionTests.swift
//  TaptionTests
//
//  Created by 소설가유모씨 on 5/17/26.
//

import Testing
@testable import Taption

struct TaptionTests {

    // Deliberate release-version tripwire: bump these literals in lockstep with
    // AppVersion.swift + pbxproj on every version bump (validate_version.sh checks
    // the source/pbxproj consistency; this checkpoint forces the bump to be
    // acknowledged in the test suite too).
    @MainActor
    @Test func versionMatchesCurrentReleaseCheckpoint() async throws {
        #expect(AppVersion.current == "00.03.81")
        #expect(AppVersion.releaseTag == "v00.03.81")
        #expect(AppVersion.documentVersion == "00.03.81-ios")
        #expect(AppVersion.initialBuildNumber == "389")
    }

}
