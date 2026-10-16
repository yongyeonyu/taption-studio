import Foundation
import TaptionProjectFormatKit

/// Typed package-level failures. Raw file-system errors (including injected
/// ones) propagate unchanged so callers can classify EIO/ENOSPC themselves.
public enum FinalierPackageError: Error, Equatable, Sendable {
    case destinationExists(URL)
    /// `package.json` is absent.
    case notAPackage(URL)
    /// Written by a newer schema. Nothing was modified, moved or quarantined.
    case newerFormat(found: Int, supported: Int)
    /// Package-level `package.json` rejected for another format reason.
    case invalidManifest(TaptionFinalierFormatError)
    case insufficientStorage(requiredBytes: Int64, availableBytes: Int64)
    case cancelled
    /// Files that are not downloaded yet (iCloud). Retriable; nothing was moved.
    case unavailable([String])
    /// Zero valid generations. `quarantineURL` names where rejected ones went.
    case noValidGeneration(quarantineURL: URL?)
    /// Staged generation failed re-validation before commit; nothing published.
    case stagingValidationFailed(String)
    case conflictHeadNotFound(UUID)
    case derivedLocationInsidePackage
    case managedMediaDestinationExists(String)
    case managedMediaVerificationFailed
}
