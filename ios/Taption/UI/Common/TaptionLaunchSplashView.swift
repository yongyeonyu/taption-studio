import SwiftUI

/// LumaFusion-style launch splash (owner, 2026-07-16): the app icon's three
/// capsule bars fly in from the top-left one after another, travelling
/// left→right into their staircase slots, then "Taption Studio" fades in.
/// The whole splash then fades out and hands control back via `onFinished`.
///
/// The icon exists only as raster PNGs, so the geometry is recreated here:
/// three horizontally-staggered capsules (top bar furthest right, bottom bar
/// furthest left) with the icon's left→right gradients and darker outline
/// strokes. Background is the phase6 default color book's warm graphite base
/// ("Claude tone", owner-confirmed C1 Base A: #1B1A18).
struct TaptionLaunchSplashView: View {
    let onFinished: () -> Void

    @State private var settledBarCount = 0
    @State private var showsWordmark = false
    @State private var isFadingOut = false

    /// Warm graphite base from the phase6 default palette (#1B1A18).
    private static let warmGraphiteBackground = Color(
        red: 27.0 / 255.0, green: 26.0 / 255.0, blue: 24.0 / 255.0
    )
    private static let warmPrimaryText = Color(
        red: 236.0 / 255.0, green: 234.0 / 255.0, blue: 227.0 / 255.0
    )
    private static let warmSecondaryText = Color(
        red: 184.0 / 255.0, green: 180.0 / 255.0, blue: 172.0 / 255.0
    )

    private struct LogoBar: Identifiable {
        let id: Int
        let gradientColors: [Color]
        let strokeColor: Color
        /// Horizontal staircase offset of the settled slot (icon layout:
        /// top bar furthest right, bottom furthest left).
        let slotOffsetX: CGFloat
    }

    private static let bars: [LogoBar] = [
        LogoBar(
            id: 0,
            gradientColors: [
                Color(red: 0.92, green: 0.22, blue: 0.16),
                Color(red: 0.98, green: 0.55, blue: 0.12),
                Color(red: 0.99, green: 0.83, blue: 0.18)
            ],
            strokeColor: Color(red: 0.48, green: 0.10, blue: 0.07),
            slotOffsetX: 18
        ),
        LogoBar(
            id: 1,
            gradientColors: [
                Color(red: 0.16, green: 0.72, blue: 0.32),
                Color(red: 0.12, green: 0.72, blue: 0.62),
                Color(red: 0.20, green: 0.78, blue: 0.90)
            ],
            strokeColor: Color(red: 0.05, green: 0.34, blue: 0.16),
            slotOffsetX: 0
        ),
        LogoBar(
            id: 2,
            gradientColors: [
                Color(red: 0.22, green: 0.38, blue: 0.95),
                Color(red: 0.55, green: 0.30, blue: 0.92)
            ],
            strokeColor: Color(red: 0.10, green: 0.14, blue: 0.46),
            slotOffsetX: -18
        )
    ]

    private let barSize = CGSize(width: 150, height: 38)
    private let barSpacing: CGFloat = 14
    private let barEntryStagger: TimeInterval = 0.22
    private let wordmarkDelay: TimeInterval = 0.35
    private let holdBeforeFadeOut: TimeInterval = 0.8
    private let fadeOutDuration: TimeInterval = 0.4

    /// Height of the assembled logo block (3 capsule bars + 2 gaps); the
    /// wordmark's font size is 80% of it (owner: logo-height, then -20%).
    private var logoBlockHeight: CGFloat {
        barSize.height * CGFloat(Self.bars.count)
            + barSpacing * CGFloat(Self.bars.count - 1)
    }

    var body: some View {
        ZStack {
            Self.warmGraphiteBackground

            // Final lockup (owner spec): pills assemble, then the logo slides
            // left as "Taption Studio" — sized to match the logo block — joins
            // it; the combined lockup stays centered. Inserting the wordmark
            // into the centered HStack produces the leftward slide by layout.
            // Owner: wider breathing room between the logo and the wordmark.
            HStack(spacing: 44) {
                VStack(spacing: barSpacing) {
                    ForEach(Self.bars) { bar in
                        logoBarView(bar)
                    }
                }

                if showsWordmark {
                    // Owner: the wordmark is as tall as the logo block itself
                    // (3 bars + 2 gaps). minimumScaleFactor keeps narrow
                    // (portrait) widths from clipping the line.
                    Text("Taption Studio")
                        .font(.system(size: logoBlockHeight * 0.8, weight: .bold, design: .rounded))
                        .foregroundStyle(Self.warmPrimaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
        }
        .opacity(isFadingOut ? 0 : 1)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Taption Studio")
        .accessibilityIdentifier("overlay.launch_splash")
        .onAppear(perform: runSequence)
    }

    private func logoBarView(_ bar: LogoBar) -> some View {
        let isSettled = settledBarCount > bar.id
        return Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: bar.gradientColors,
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(bar.strokeColor, lineWidth: 2.5)
            )
            .frame(width: barSize.width, height: barSize.height)
            // Entry ride: from above the layout and left of the slot, so each
            // bar visibly travels top→down while moving left→right (owner spec).
            .offset(
                x: isSettled ? bar.slotOffsetX : bar.slotOffsetX - 220,
                y: isSettled ? 0 : -320
            )
            .opacity(isSettled ? 1 : 0)
    }

    private func runSequence() {
        for bar in Self.bars {
            DispatchQueue.main.asyncAfter(
                deadline: .now() + barEntryStagger * Double(bar.id)
            ) {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                    settledBarCount = bar.id + 1
                }
            }
        }
        let barsDone = barEntryStagger * Double(Self.bars.count - 1) + 0.55
        DispatchQueue.main.asyncAfter(deadline: .now() + barsDone + wordmarkDelay) {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) {
                showsWordmark = true
            }
        }
        let total = barsDone + wordmarkDelay + 0.6 + holdBeforeFadeOut
        DispatchQueue.main.asyncAfter(deadline: .now() + total) {
            withAnimation(.easeIn(duration: fadeOutDuration)) {
                isFadingOut = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + fadeOutDuration) {
                onFinished()
            }
        }
    }
}
