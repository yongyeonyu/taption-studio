/// Public contract version for the UI-free `TaptionCoreEngine` package.
///
/// This is intentionally independent from the shipped app version. App release
/// numbers describe an installable product; this value describes the source and
/// binary contract that package clients compile against. Git tags use the
/// `engine-v<version>` form documented in `API_CONTRACT.md`.
public enum TaptionCoreEngineVersion {
    /// The current package API contract version.
    public static let current = "01.06.00"

    /// The canonical Git tag for this package contract.
    public static let contractTag = "engine-v\(current)"
}
