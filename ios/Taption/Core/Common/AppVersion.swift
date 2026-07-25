import Foundation

enum AppVersion {
    static let current = "01.05.15"
    static let releaseTag = "v\(current)"
    static let documentVersion = "\(current)-ios"
    static let initialBuildNumber = "547"

    static var bundleShortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? current
    }

    static var bundleReleaseTag: String {
        "v\(bundleShortVersion)"
    }

    static var bundleBuildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? initialBuildNumber
    }
}
