import SwiftUI
import UIKit

struct SpeakerAvatarBadgeView: View {
    let token: String
    let accentColor: Color
    let size: CGFloat
    let cropMode: SpeakerAvatarCropMode

    var body: some View {
        if let importedImage = SpeakerAvatarCatalog.resolvedImportedImage(for: token) {
            importedAvatarView(importedImage)
        } else {
            builtInAvatarView
        }
    }

    @ViewBuilder
    private func importedAvatarView(_ image: UIImage) -> some View {
        let imageView = Image(uiImage: image)
            .resizable()
            .interpolation(.high)
            .antialiased(true)

        switch cropMode {
        case .circle:
            imageView
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(Circle().stroke(accentColor.opacity(0.82), lineWidth: 1))
                .background(
                    Circle()
                        .fill(accentColor.opacity(0.12))
                )
        case .original:
            imageView
                .scaledToFit()
                .frame(height: size)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(accentColor.opacity(0.58), lineWidth: 1)
                )
        }
    }

    private var builtInAvatarView: some View {
        ZStack {
            Circle()
                .fill(accentColor.opacity(0.18))
                .frame(width: size, height: size)
                .overlay(Circle().stroke(accentColor.opacity(0.82), lineWidth: 1))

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
