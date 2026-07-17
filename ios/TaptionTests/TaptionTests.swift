//
//  TaptionTests.swift
//  TaptionTests
//
//  Created by 소설가유모씨 on 5/17/26.
//

import Testing
@testable import Taption

struct TaptionTests {

    @MainActor
    @Test func versionMatchesCurrentReleaseCheckpoint() async throws {
        #expect(AppVersion.current == "01.03.06")
        #expect(AppVersion.releaseTag == "v01.03.06")
        #expect(AppVersion.documentVersion == "01.03.06-ios")
        #expect(AppVersion.initialBuildNumber == "338")
    }

}
