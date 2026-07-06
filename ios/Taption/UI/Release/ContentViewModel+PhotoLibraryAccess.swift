import Photos
import PhotosUI
import SwiftUI
import UIKit

/// Owner-requested photo-library access algorithm (`2026-07-06`): projects
/// backed by album (Photos) videos silently failed to reopen. The pipeline
/// only prompted lazily inside asset loads and swallowed the failure kind,
/// so a denied/limited library looked like a broken project. This extension
/// (1) checks access at app launch whenever any recent project references
/// the photo library and requests it while undetermined, (2) re-checks right
/// before a photo-library project opens, (3) routes denied/restricted into a
/// user-visible Settings prompt, and (4) routes limited-library misses into
/// the limited-library picker so the user can add the project's videos.
enum PhotoLibraryAccessOutcome: String, Equatable, Sendable {
    case granted
    case limited
    case denied
    case restricted
    case notDetermined
}

extension ContentViewModel {
    static func currentPhotoLibraryAccessOutcome() -> PhotoLibraryAccessOutcome {
        photoLibraryAccessOutcome(for: PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    @discardableResult
    func ensurePhotoLibraryReadAccess(context: String) async -> PhotoLibraryAccessOutcome {
        let before = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        var resolved = before
        if before == .notDetermined {
            resolved = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
        let outcome = Self.photoLibraryAccessOutcome(for: resolved)
        logAutomation(
            "photo_library_access_checked",
            fields: [
                "context": .string(context),
                "status_before": .string(Self.photoLibraryAccessOutcome(for: before).rawValue),
                "status_resolved": .string(outcome.rawValue),
                "prompted": .bool(before == .notDetermined)
            ]
        )
        switch outcome {
        case .denied, .restricted:
            presentPhotoLibraryAccessDeniedPrompt(context: context)
        case .granted, .limited, .notDetermined:
            break
        }
        return outcome
    }

    /// Launch-time check: only runs when a recent project actually references
    /// an album video, so users who never touch the photo library are never
    /// prompted at launch.
    func checkPhotoLibraryAccessAtLaunchIfNeeded() {
        let referencesPhotoLibrary = recentProjects.contains {
            $0.photoLibraryVideoIdentifier?.isEmpty == false
        }
        guard referencesPhotoLibrary else { return }
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        switch status {
        case .notDetermined:
            Task { @MainActor [weak self] in
                await self?.ensurePhotoLibraryReadAccess(context: "app_launch")
            }
        case .denied, .restricted:
            // Do not modally interrupt launch; surface the standing problem
            // in the status line and log it. The blocking prompt appears when
            // the user actually opens a photo-library project.
            statusMessage = AppUIStrings.photoLibraryAccessDeniedStatusMessage
            logAutomation(
                "photo_library_access_checked",
                fields: [
                    "context": .string("app_launch"),
                    "status_before": .string(Self.photoLibraryAccessOutcome(for: status).rawValue),
                    "status_resolved": .string(Self.photoLibraryAccessOutcome(for: status).rawValue),
                    "prompted": .bool(false)
                ]
            )
        case .authorized, .limited:
            break
        @unknown default:
            break
        }
    }

    /// Called when photo-library asset loads fail while access is `.limited`:
    /// the project's videos are likely outside the user's limited selection,
    /// so present the system limited-library picker to let them add the
    /// missing videos without leaving the app.
    func presentPhotoLimitedLibraryPickerForMissingAssets(context: String) {
        guard photoLibraryAccessOutcomeProvider() == .limited else { return }
        statusMessage = AppUIStrings.photoLibraryLimitedSelectionMessage
        logAutomation(
            "photo_library_limited_picker_presented",
            fields: ["context": .string(context)]
        )
        guard let presenter = Self.topViewControllerForSystemPresentation() else { return }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: presenter)
    }

    func presentPhotoLibraryAccessDeniedPrompt(context: String) {
        statusMessage = AppUIStrings.photoLibraryAccessDeniedStatusMessage
        photoLibraryAccessDeniedPromptContext = context
    }

    func openPhotoLibraryAccessSettings() {
        photoLibraryAccessDeniedPromptContext = nil
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    static func photoLibraryAccessOutcome(for status: PHAuthorizationStatus) -> PhotoLibraryAccessOutcome {
        switch status {
        case .authorized: return .granted
        case .limited: return .limited
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }

    private static func topViewControllerForSystemPresentation() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}
