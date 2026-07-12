import SnapshotTesting
import SwiftUI
import Testing
import UIKit
@testable import Taption

@MainActor
@Suite(.serialized)
struct BottomMenuSnapshotTests {
    @Test func autoCaptionProgressAndPremiumBadgeStayVisuallyStable() {
        let view = HStack(spacing: 24) {
            BottomMenuTextLabel(
                title: "Auto Caption",
                fontSize: 16,
                minWidth: 120,
                minHeight: 40,
                showsPremiumBadge: false,
                progressFraction: 0.5,
                progressAccessibilityID: "progress.snapshot.auto_caption",
                progressTint: .cyan
            )
            PremiumCrownBadgeView()
        }
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(width: 240, height: 80)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .environment(\.colorScheme, .dark)

        let controller = UIHostingController(rootView: view)
        assertSnapshot(
            of: controller,
            as: .image(size: CGSize(width: 240, height: 80))
        )
    }
}
