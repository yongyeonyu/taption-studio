import FinalierProjectFormatKit

typealias TaptionEditEnvironment = TaptionProjectEditEnvironment

extension TaptionProjectEditEnvironment.MediaIdentity {
    var securityScopedBookmarkBase64: String? {
        get { accessBookmarkBase64 }
        set { accessBookmarkBase64 = newValue }
    }

    init(
        mediaSource: String? = nil,
        photoLibraryIdentifier: String? = nil,
        securityScopedBookmarkBase64: String?
    ) {
        self.init(
            mediaSource: mediaSource,
            photoLibraryIdentifier: photoLibraryIdentifier,
            accessBookmarkBase64: securityScopedBookmarkBase64
        )
    }
}
