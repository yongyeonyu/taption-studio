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
        #expect(AppVersion.current == "01.05.06")
        #expect(AppVersion.releaseTag == "v01.05.06")
        #expect(AppVersion.documentVersion == "01.05.06-ios")
        #expect(AppVersion.initialBuildNumber == "538")
    }

}
