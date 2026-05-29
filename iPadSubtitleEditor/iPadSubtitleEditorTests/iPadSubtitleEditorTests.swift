//
//  iPadSubtitleEditorTests.swift
//  iPadSubtitleEditorTests
//
//  Created by 소설가유모씨 on 5/17/26.
//

import Testing
@testable import iPadSubtitleEditor

struct iPadSubtitleEditorTests {

    @Test func versionMatchesCurrentReleaseCheckpoint() async throws {
        #expect(AppVersion.current == "00.00.01")
        #expect(AppVersion.releaseTag == "v00.00.01")
        #expect(AppVersion.documentVersion == "00.00.01-ios")
        #expect(AppVersion.initialBuildNumber == "1")
    }

}
