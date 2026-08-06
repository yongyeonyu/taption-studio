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
                    if showsBorder {
                        Circle().stroke(accentColor.opacity(0.82), lineWidth: 1)
                    }
                }
        case .original:
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(backgroundColor ?? .clear)
                imageView
                    .scaledToFit()
                    .frame(height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
                .frame(height: size)
                .overlay {
                    if showsBorder {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(accentColor.opacity(0.58), lineWidth: 1)
                    }
                }
        }
    }

    private var legacyBuiltInAvatarView: some View {
        ZStack {
            Circle()
                .fill(accentColor.opacity(0.18))
                .frame(width: size, height: size)
                .overlay {
                    if showsBorder {
                        Circle().stroke(accentColor.opacity(0.82), lineWidth: 1)
                    }
                }

            if isEmoji(token) {
                Text(token)
                    .font(.system(size: max(9, size * 0.56)))
            } else {
                Image(systemName: token)
                    .font(.system(size: max(8, size * 0.40), weight: .bold))
                    .foregroundStyle(accentColor)
            }
        }
    }

    private func isEmoji(_ string: String) -> Bool {
        guard let firstScalar = string.unicodeScalars.first else { return false }
        return firstScalar.properties.isEmoji && (firstScalar.value > 0x238C || string.count > 1)
    }
}
