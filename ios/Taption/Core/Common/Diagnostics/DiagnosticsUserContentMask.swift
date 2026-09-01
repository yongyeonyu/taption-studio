import CryptoKit
import Foundation

/// Masks user content that would otherwise be written verbatim into a shared
/// diagnostics log package.
///
/// A public bug report leaves the device (share sheet or iCloud), so subtitle
/// text, media filenames and project names must not be readable inside it.
/// Every mask is a *stable* function of its input: the same file keeps the same
/// token across events and across a whole session, so correlation — the reason
/// those fields exist — survives while the content does not. Counts, frame
/// numbers, UUIDs and geometry are not user content and are never masked.
enum DiagnosticsUserContentMask {
    /// Short, stable, non-reversible token for one piece of user content.
    static func token(_ value: String) -> String {
        guard !value.isEmpty else { return "" }
        let digest = SHA256.hash(data: Data(value.utf8))
        return digest.compactMap { String(format: "%02x", $0) }.joined().prefix(8).description
    }

    /// Free text (subtitle body, chapter title, memo): keeps length and identity
    /// so "did the text change / how long was it" stays answerable.
    static func text(_ value: String) -> String {
        guard !value.isEmpty else { return "len=0" }
        return "len=\(value.count) h=\(token(value))"
    }

    /// Filename: keeps the extension (the diagnostic part — container/codec
    /// routing, subtitle vs project) and masks the user-chosen stem.
    static func filename(_ value: String) -> String {
        guard !value.isEmpty else { return "" }
        let name = (value as NSString).lastPathComponent
        // `.txt.gz` style double extensions keep only the final component; that
        // is enough to identify the artifact kind.
        let extensionPart = (name as NSString).pathExtension
        let stem = (name as NSString).deletingPathExtension
        let maskedStem = stem.isEmpty ? token(name) : token(stem)
        return extensionPart.isEmpty ? maskedStem : "\(maskedStem).\(extensionPart.lowercased())"
    }

    /// Display name (project or media title, usually without an extension):
    /// keeps length plus a stable token.
    static func displayName(_ value: String) -> String {
        guard !value.isEmpty else { return "" }
        return "\(token(value))#\(value.count)"
    }

    /// Filesystem path: keeps the component depth (tells apart a container file
    /// from a deep iCloud/Photos path) and masks the leaf.
    static func path(_ value: String) -> String {
        guard !value.isEmpty else { return "" }
        let components = (value as NSString).pathComponents.filter { $0 != "/" }
        let leaf = components.last ?? ""
        return "depth=\(components.count) leaf=\(filename(leaf))"
    }

    static func path(_ url: URL) -> String {
        path(url.path)
    }

    /// Joined list of paths (fixture/recovery diagnostics).
    static func paths(_ values: [String]) -> String {
        values.map(path).joined(separator: ";")
    }
}

/// Field-key policy applied to every diagnostic record before it is written to
/// disk, so the log files a shared package embeds cannot contain media/project
/// names even for emission sites this change did not touch individually.
///
/// It is deliberately a *deny list over field keys*: an allow list would strip
/// the status/mode vocabulary the logs are made of. Reasons are opaque in a
/// public report because system and media errors may embed user paths or names.
/// New user-content keys are caught by
/// `DiagnosticsUserContentMaskingSourceTests`, which fails closed when a
/// release emission introduces an unmasked one.
enum DiagnosticsUserContentMaskPolicy {
    enum Rule: String, Equatable, Sendable {
        case filename
        case displayName = "display_name"
        case path
        case text
    }

    /// App-owned paths with no user content. `WhisperModels/...` is the model
    /// cache the owner debugs storage growth with; masking it would remove a
    /// diagnostic without protecting anything.
    static let retainedPathKeys: Set<String> = [
        "model_base_path",
        "model_install_local_path"
    ]

    static let displayNameKeys: Set<String> = [
        "display_name",
        "display_title",
        "project",
        "project_name",
        "project_title",
        "source_name",
        "source_names",
        "title"
    ]

    static func rule(forKey key: String, value: String) -> Rule? {
        // `displayed_rows` is a JSON projection of a popup and can embed the
        // source filename and location inside its value. `location` carries the
        // media's exact coordinates. Keep both exact for internal device proof,
        // but treat them as opaque user content in public diagnostics.
        if key == "displayed_rows" || key == "location" {
            return .text
        }
        if key == "source_key" {
            return .text
        }
        if key == "reason" || key.hasSuffix("_reason") {
            return .text
        }
        if key == "filename" || key.hasSuffix("_filename")
            || key == "filenames" || key.hasSuffix("_filenames") {
            return .filename
        }
        if displayNameKeys.contains(key)
            || key.hasSuffix("_display_name")
            || key.hasSuffix("_source_name") {
            return .displayName
        }
        if key == "text" || key.hasSuffix("_text")
            || key == "memo" || key.hasSuffix("_memo")
            || key == "chapter_title" || key.hasSuffix("_chapter_title") {
            return .text
        }
        if key == "path" || key.hasSuffix("_path") || key.hasSuffix("_paths") {
            // Route descriptors such as `fast_path=direct` share the suffix but
            // are not filesystem paths; only mask a value that actually is one.
            guard !retainedPathKeys.contains(key), value.contains("/") else { return nil }
            return .path
        }
        return nil
    }

    /// Masked replacement, or nil when the field is already safe.
    static func maskedValue(forKey key: String, value: String) -> String? {
        guard let rule = rule(forKey: key, value: value) else { return nil }
        switch rule {
        case .filename:
            return DiagnosticsUserContentMask.filename(value)
        case .displayName:
            return DiagnosticsUserContentMask.displayName(value)
        case .path:
            return DiagnosticsUserContentMask.path(value)
        case .text:
            return DiagnosticsUserContentMask.text(value)
        }
    }

    static func maskedFields(
        _ fields: [String: AutomationLogValue]
    ) -> [String: AutomationLogValue] {
        var masked = fields
        for (key, value) in fields {
            guard case let .string(text) = value, !text.isEmpty,
                  let replacement = maskedValue(forKey: key, value: text) else {
                continue
            }
            masked[key] = .string(replacement)
        }
        return masked
    }

    /// Applied in App Store builds only. Internal and TestFlight builds keep the
    /// exact values because the owner's device-test analyzers match media and
    /// project names against ground-truth fixtures; masking there would break
    /// `analyze_beta_device_test.py` / `analyze_video_analysis_device_test.py`
    /// without protecting any public user.
    nonisolated(unsafe) static let isEnabled: Bool = resolveIsEnabled()

    static func resolveIsEnabled(
        channel: AppChannel = AppEnvironment.current.channel,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        if let override = environment["AISS_DIAGNOSTICS_USER_CONTENT_MASK"]?
            .trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            return override != "0"
        }
        return channel == .release
    }

    static func applied(
        to fields: [String: AutomationLogValue]
    ) -> [String: AutomationLogValue] {
        guard isEnabled else { return fields }
        return maskedFields(fields)
    }
}
