import Foundation

/// Typed failures of the pure `.finalier` schema layer. Nothing here touches the
/// file system; the package I/O target maps its own failures separately.
public nonisolated enum TaptionFinalierFormatError: Error, Equatable, Sendable {
    /// Bytes are not decodable as the expected JSON document.
    case unreadable(String)
    /// The `format` discriminator is not the expected one.
    case unsupportedFormat(String)
    /// The document was written by a newer schema than this reader supports.
    /// Callers must neither modify nor quarantine anything in this case.
    case newerFormat(found: Int, supported: Int)
    /// Structural rule violation.
    case invalid(String)
    /// A size or SHA-256 does not match the recorded value.
    case hashMismatch(name: String)
    /// A relative path escapes or is not a canonical package-relative path.
    case unsafePath(String)
}
