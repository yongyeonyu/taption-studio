import UniformTypeIdentifiers

/// The `.finalier` project package type. Declared once in `Info.plist`
/// (`UTExportedTypeDeclarations` + `CFBundleDocumentTypes`); pickers and
/// Open-In use this value. Identifier uniqueness and Files presentation are
/// physical-device gates.
nonisolated enum TaptionFinalierDocumentType {
    static let identifier = "com.taption.studio.finalier-project"
    static let filenameExtension = FinalierProjectPaths.packageExtension
    static let projectPackage = UTType(exportedAs: identifier, conformingTo: .package)

    static func isProjectPackage(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == filenameExtension
    }
}
