//
//  iPadSubtitleEditorApp.swift
//  iPadSubtitleEditor
//
//  Created by 소설가유모씨 on 5/17/26.
//

import SwiftUI

@main
struct iPadSubtitleEditorApp: App {
    init() {
        AutomationLogger.shared.log(
            "app_launched",
            fields: [
                "version": .string(AppVersion.current),
                "build": .string(AppVersion.bundleBuildNumber)
            ]
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
