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
        #expect(AppVersion.current == "01.01.09")
        #expect(AppVersion.releaseTag == "v01.01.09")
        #expect(AppVersion.documentVersion == "01.01.09-ios")
        #expect(AppVersion.initialBuildNumber == "141")
    }

}
