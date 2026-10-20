import SwiftUI

/// LumaFusion-style launch splash (owner, 2026-07-16, rev.2): the icon's
/// three capsule bars DROP from above into the centered stack in
/// blue → green → orange order (building the logo bottom-up), the assembled
/// logo slides left, and only then "Taption Studio" fades in beside it.
/// The whole splash then fades out and hands control back via `onFinished`.
///
/// The icon exists only as raster PNGs, so the geometry is recreated here:
/// three horizontally-staggered capsules (top bar furthest right, bottom bar
/// furthest left) with the icon's left→right gradients and darker outline
/// strokes. Background is the phase6 default color book's warm graphite base
/// ("Claude tone", owner-confirmed C1 Base A: #1B1A18).
struct TaptionLaunchSplashView: View {
    let onFinished: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @State private var settledBarIDs: Set<Int> = []
    @State private var showsWordmarkSpace = false
    @State private var showsWordmarkText = false
    @State private var isFadingOut = false

    /// Warm graphite base from the phase6 default palette (#1B1A18).
    private static let warmGraphiteBackground = Color(
        red: 27.0 / 255.0, green: 26.0 / 255.0, blue: 24.0 / 255.0
    )
    private static let warmPrimaryText = Color(
        red: 236.0 / 255.0, green: 234.0 / 255.0, blue: 227.0 / 255.0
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

    /// Reference geometry of the original large logo; the shown logo is this
    /// scaled so its block height equals the wordmark's cap height
    /// (owner 2026-10-20: "logo smaller, matched to the text height").
    private let referenceBarSize = CGSize(width: 150, height: 38)
    private let referenceBarSpacing: CGFloat = 14
    private let wordmarkFontSize: CGFloat = 40
    /// Cap height of AvenirNext-DemiBold as a fraction of its point size.
    private let wordmarkCapHeightRatio: CGFloat = 0.708
    private var referenceLogoBlockHeight: CGFloat {
        referenceBarSize.height * CGFloat(Self.bars.count)
            + referenceBarSpacing * CGFloat(Self.bars.count - 1)
    }
    private var logoScale: CGFloat {
        wordmarkFontSize * wordmarkCapHeightRatio / referenceLogoBlockHeight
    }
    private var barSize: CGSize {
        CGSize(width: referenceBarSize.width * logoScale, height: referenceBarSize.height * logoScale)
    }
    private var barSpacing: CGFloat { referenceBarSpacing * logoScale }
    private let barEntryStagger: TimeInterval = 0.22
    private let wordmarkDelay: TimeInterval = 0.35
    private let holdBeforeFadeOut: TimeInterval = 0.8
    private let fadeOutDuration: TimeInterval = 0.4

    var body: some View {
        GeometryReader { proxy in
        ZStack {
            Self.warmGraphiteBackground

            // Final lockup (owner spec): pills assemble, then the logo slides
            // left as "Taption Studio" — sized to match the logo block — joins
            // it; the combined lockup stays centered. Inserting the wordmark
            // into the centered HStack produces the leftward slide by layout.
            // Owner: wider breathing room between the logo and the wordmark.
            HStack(spacing: 16) {
                VStack(spacing: barSpacing) {
                    ForEach(Self.bars) { bar in
                        logoBarView(bar)
                    }
                }

                if showsWordmarkSpace {
                    // Inserting the (initially invisible) wordmark slides the
                    // logo left first (owner step 2); the text itself fades in
                    // afterwards (step 3) at 0.8 × 0.8 of the logo height.
                    // Weight/design chosen to sit beside the capsule logo
                    // without the toy-like feel of the rounded design.
                    Text(appUILocalization.text("FINALiER"))
                        // Avenir Next: iOS-bundled (no licensing/bundling needed),
                        // geometric humanist sans that sits well beside the
                        // capsule logo. Falls back to SF if ever unavailable.
                        .font(.custom("AvenirNext-DemiBold", size: wordmarkFontSize, relativeTo: .largeTitle))
                        .foregroundStyle(Self.warmPrimaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .opacity(showsWordmarkText ? 1 : 0)
                        .transition(.move(edge: .trailing))
                }
            }
            // Owner: the whole lockup sits 10% of the screen height above center.
            .offset(y: -proxy.size.height * 0.10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        }
        .opacity(isFadingOut ? 0 : 1)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(appUILocalization.text("FINALiER"))
        .accessibilityIdentifier("overlay.launch_splash")
        .onAppear(perform: runSequence)
    }

    private func logoBarView(_ bar: LogoBar) -> some View {
        let isSettled = settledBarIDs.contains(bar.id)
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
                    .stroke(bar.strokeColor, lineWidth: max(1, 2.5 * logoScale))
            )
            .frame(width: barSize.width, height: barSize.height)
            // Entry (owner rev.2): each bar FALLS straight down from above the
            // center into its slot — no horizontal travel during the drop.
            .offset(
                x: bar.slotOffsetX * logoScale,
                y: isSettled ? 0 : -320
            )
            .opacity(isSettled ? 1 : 0)
    }

    private func runSequence() {
        // Owner rev.2 drop order: blue (bottom bar) -> green -> orange, so the
        // logo assembles bottom-up.
        let dropOrder = Self.bars.sorted { $0.id > $1.id }
        for (position, bar) in dropOrder.enumerated() {
            DispatchQueue.main.asyncAfter(
                deadline: .now() + barEntryStagger * Double(position)
            ) {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                    _ = settledBarIDs.insert(bar.id)
                }
            }
        }
        let barsDone = barEntryStagger * Double(Self.bars.count - 1) + 0.55
        // Step 2: the assembled logo slides left (invisible wordmark reserves
        // the space).
        DispatchQueue.main.asyncAfter(deadline: .now() + barsDone + wordmarkDelay) {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) {
                showsWordmarkSpace = true
            }
        }
        // Step 3: only after the slide settles, the wordmark fades in.
        let slideDone = barsDone + wordmarkDelay + 0.6
        DispatchQueue.main.asyncAfter(deadline: .now() + slideDone) {
            withAnimation(.easeOut(duration: 0.4)) {
                showsWordmarkText = true
            }
        }
        let total = slideDone + 0.4 + holdBeforeFadeOut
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
