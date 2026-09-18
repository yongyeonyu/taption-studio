import Foundation

/// Creates directories, reporting failure instead of trapping.
///
/// Several call sites used `try? fileManager.createDirectory(...)`, which makes
/// a failed creation indistinguishable from a successful one. Returning a Bool
/// keeps that non-throwing shape while letting the caller observe the outcome.
public enum TaptionDirectoryMaterializer: Sendable {
    @discardableResult
    public static func createDirectoryIfNeeded(
        at url: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) {
            return isDirectory.boolValue
        }
        do {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
            return true
        } catch {
            return false
        }
    }
}
