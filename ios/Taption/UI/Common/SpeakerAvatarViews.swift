import SwiftUI
import UIKit

struct SpeakerAvatarBadgeView: View {
    let token: String
    let accentColor: Color
    let size: CGFloat
    let cropMode: SpeakerAvatarCropMode
    var showsBorder: Bool = true
    /// Fill behind transparent avatar artwork. `nil` is intentionally
    /// transparent so built-in avatars do not acquire an implicit tile color.
    var backgroundColor: Color? = nil
    var borderColor: Color? = nil
    var borderStyle: SpeakerAvatarBorderStyle = .default
    var squareCornerRadius: CGFloat = 0

    var body: some View {
        if let resolvedImage = (
            cropMode == .circle
                ? SpeakerAvatarCatalog.resolvedCircleImage(for: token)
                : SpeakerAvatarCatalog.resolvedImage(for: token)
        ) {
            imageAvatarView(resolvedImage)
        } else {
            legacyBuiltInAvatarView
        }
    }

    @ViewBuilder
    private func imageAvatarView(_ image: UIImage) -> some View {
        let interpolation: Image.Interpolation = SpeakerAvatarCatalog.renderStyle(for: token) == .pixel ? .none : .high
        let imageView = Image(uiImage: image)
            .resizable()
            .interpolation(interpolation)
            .antialiased(interpolation != .none)

        switch cropMode {
        case .none:
            imageView
                .scaledToFit()
                .frame(width: size, height: size)
        case .circle:
            ZStack {
                Circle().fill(backgroundColor ?? .clear)
                imageView
                    .scaledToFill()
                    .frame(width: size, height: size, alignment: .center)
                    .contentShape(Circle())
                    .clipShape(Circle())
            }
                .frame(width: size, height: size)
                .overlay {
                    if resolvedBorderIsVisible {
                        Circle().strokeBorder(
                            resolvedBorderColor,
                            style: resolvedStrokeStyle
                        )
                    }
                }
        case .original:
            let cornerRadius = backgroundColor == nil
                ? 0
                : min(size / 2, max(0, squareCornerRadius))
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(backgroundColor ?? .clear)
                imageView
                    .scaledToFit()
                    .frame(width: size, height: size)
            }
                .frame(width: size, height: size)
                .clipShape(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
                .overlay {
                    if resolvedBorderIsVisible {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                resolvedBorderColor,
                                style: resolvedStrokeStyle
                            )
                    }
                }
        }
    }

    @ViewBuilder
    private var legacyBuiltInAvatarView: some View {
        let content = Group {
            if isEmoji(token) {
                Text(token)
                    .font(.system(size: max(9, size * 0.56)))
            } else {
                Image(systemName: token)
                    .font(.system(size: max(8, size * 0.40), weight: .bold))
                    .foregroundStyle(accentColor)
            }
        }
        if cropMode == .none {
            content
                .frame(width: size, height: size)
        } else {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.18))
                    .frame(width: size, height: size)
                    .overlay {
                        if resolvedBorderIsVisible {
                            Circle().strokeBorder(
                                resolvedBorderColor,
                                style: resolvedStrokeStyle
                            )
                        }
                    }
                content
            }
        }
    }

    private var resolvedBorderIsVisible: Bool {
        cropMode != .none && showsBorder && borderStyle.normalized.isVisible
    }

    private var resolvedBorderColor: Color {
        borderColor ?? accentColor
    }

    private var resolvedStrokeStyle: StrokeStyle {
        let scaledWidth = max(
            1,
            size * CGFloat(borderStyle.normalized.width) / 44.0
        )
        switch borderStyle.normalized.lineStyle {
        case .none, .solid:
            return StrokeStyle(lineWidth: scaledWidth)
        case .dashed:
            return StrokeStyle(
                lineWidth: scaledWidth,
                lineCap: .round,
                dash: [scaledWidth * 3, scaledWidth * 2]
            )
        case .dotted:
            return StrokeStyle(
                lineWidth: scaledWidth,
                lineCap: .round,
                dash: [0, scaledWidth * 2.2]
            )
        }
    }

    private func isEmoji(_ string: String) -> Bool {
        guard let firstScalar = string.unicodeScalars.first else { return false }
        return firstScalar.properties.isEmoji && (firstScalar.value > 0x238C || string.count > 1)
    }
}
