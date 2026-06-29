import Foundation

enum AppVersion {
    static let current = "01.00.27"
    static let releaseTag = "v\(current)"
    static let documentVersion = "\(current)-ios"
    static let initialBuildNumber = "83"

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
