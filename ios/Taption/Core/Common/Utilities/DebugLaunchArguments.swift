import Foundation

enum ProductSurfaceMode: String, CaseIterable, Codable, Sendable {
    case release
    case beta
}

enum InternalAccessMode: String, CaseIterable, Codable, Sendable {
    case free
    case paid
}

struct InternalBuildConfiguration: Equatable, Sendable {
    var productSurfaceMode: ProductSurfaceMode
    var accessMode: InternalAccessMode
}

struct DebugLaunchArguments: Equatable, Sendable {
    let forcedAppChannel: AppChannel?
    let forcedProductSurfaceMode: ProductSurfaceMode?
    let forcedAccessMode: InternalAccessMode?

    nonisolated init(environment: [String: String]) {
#if DEBUG
        forcedAppChannel = Self.readValue(
            environment: environment,
            key: "AISS_APP_CHANNEL",
            transform: { AppChannel(rawValue: $0) }
        )
        forcedProductSurfaceMode = Self.readValue(
            environment: environment,
            key: "AISS_PRODUCT_SURFACE",
            transform: { ProductSurfaceMode(rawValue: $0) }
        )
        forcedAccessMode = Self.readValue(
            environment: environment,
            key: "AISS_ACCESS_MODE",
            transform: { InternalAccessMode(rawValue: $0) }
        )
#else
        forcedAppChannel = nil
        forcedProductSurfaceMode = nil
        forcedAccessMode = nil
#endif
    }

    private nonisolated static func readValue<T>(
        environment: [String: String],
        key: String,
        transform: (String) -> T?
    ) -> T? {
        guard let rawValue = environment[key]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              !rawValue.isEmpty else {
            return nil
        }
        return transform(rawValue)
    }
}
