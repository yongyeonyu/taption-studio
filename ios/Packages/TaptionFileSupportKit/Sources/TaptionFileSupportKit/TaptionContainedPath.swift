import Foundation

public enum TaptionContainedPath {
    public enum Syntax: Sendable {
        /// Portable checkpoint names reject reserved URL/separator characters.
        case portable
        /// Existing asset names are literal filesystem names, never URL text.
        case fileSystem
    }

    /// Resolves each prefix: a nonexistent leaf must not hide an escaping
    /// existing symlink ancestor. Authorization and coordinated I/O stay outside.
    public static func resolve(_ relative: String, in directory: URL, syntax: Syntax = .portable) throws -> URL {
        let parts = relative.split(separator: "/", omittingEmptySubsequences: false)
        guard directory.isFileURL, !relative.isEmpty,
              !relative.utf8.contains(0),
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        if case .portable = syntax,
           relative.contains("\\") || relative.contains(":") || relative.contains("%") {
            throw CocoaError(.fileReadInvalidFileName)
        }
        let root = directory.resolvingSymlinksInPath().standardizedFileURL
        let prefix = root.path == "/" ? "/" : root.path + "/"
        var result = root
        for part in parts {
            result = result.appendingPathComponent(String(part)).resolvingSymlinksInPath().standardizedFileURL
            guard result.path.hasPrefix(prefix), result.path != root.path else {
                throw CocoaError(.fileReadInvalidFileName)
            }
        }
        return result
    }
}
