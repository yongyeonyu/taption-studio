import Foundation

enum AppVersion {
    static let current = "01.01.06"
    static let releaseTag = "v\(current)"
    static let documentVersion = "\(current)-ios"
    static let initialBuildNumber = "138"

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
