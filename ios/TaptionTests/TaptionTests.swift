//
//  TaptionTests.swift
//  TaptionTests
//
//  Created by 소설가유모씨 on 5/17/26.
//

import Testing
@testable import Taption

struct TaptionTests {

    @Test func versionMatchesCurrentReleaseCheckpoint() async throws {
        #expect(AppVersion.current == "00.00.04")
        #expect(AppVersion.releaseTag == "v00.00.04")
        #expect(AppVersion.documentVersion == "00.00.04-ios")
        #expect(AppVersion.initialBuildNumber == "1")
    }

}
