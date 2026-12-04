import SwiftUI

struct VoiceOrb: View {
    enum Activity { case resting, listening, thinking }

    var balance: Double
    var energy: Double = 0
    var activity: Activity = .resting
    var halo = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    private static let epoch = Date.now

    static let glowReach: CGFloat = 0.78

    static let basePink = Color(hex: 0xFF8FB3)
    static let baseDeepPink = Color(hex: 0xE75480)
    static let baseBlue = Color(hex: 0x6F9BFF)
    static let baseDeepBlue = Color(hex: 0x3C5FD8)

    var body: some View {
        let still = reduceMotion
        TimelineView(.animation(minimumInterval: activity == .resting ? 1.0 / 30 : nil, paused: still || !visible)) { context in
            let time = still ? 0 : context.date.timeIntervalSince(Self.epoch)
            OrbSurface(balance: balance, energy: energy, time: time * speed)
        }
        .background { if halo { OrbGlow(balance: balance) } }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .scaleEffect(1 + min(max(energy, 0), 1) * 0.07)
        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: energy)
        .accessibilityHidden(true)
    }

    private var speed: Double {
        switch activity {
        case .resting, .listening: 0.8
        case .thinking: 1.6
        }
    }
}

extension View {
    func glassBubble(diameter: CGFloat, balance: Double) -> some View {
        padding(diameter * 0.04)
            .glassEffect(.clear.interactive(), in: .circle)
            .background { OrbGlow(balance: balance).frame(width: diameter, height: diameter) }
    }
}

enum OrbScale {
    static let phone = CGSize(width: 402, height: 874)
    static let range: ClosedRange<CGFloat> = 1...1.5

    static func forWindow(_ size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 1 }
        return min(max(min(size.width / phone.width, size.height / phone.height), range.lowerBound), range.upperBound)
    }
}

extension EnvironmentValues {
    @Entry var orbScale: CGFloat = 1
}

struct OrbGlow: View, Animatable {
    var balance: Double
    @Environment(\.theme) private var theme

    var animatableData: Double {
        get { balance }
        set { balance = newValue }
    }

    var body: some View {
        let color = theme.balance(balance)
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height)
            let reach = diameter * VoiceOrb.glowReach
            RadialGradient(stops: [
                .init(color: color.opacity(0.5), location: 0.5 / VoiceOrb.glowReach),
                .init(color: color.opacity(0.2), location: 0.72),
                .init(color: color.opacity(0), location: 1),
            ], center: .center, startRadius: 0, endRadius: reach)
            .frame(width: reach * 2, height: reach * 2)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .allowsHitTesting(false)
    }
}

private struct OrbSurface: View, Animatable {
    var balance: Double
    var energy: Double
    var time: Double
    @Environment(\.theme) private var theme

    var animatableData: Double {
        get { balance }
        set { balance = newValue }
    }

    var body: some View {
        Rectangle()
            .visualEffect { [tint = theme.tint] content, proxy in
                content.colorEffect(ShaderLibrary.liquidOrb(
                    .float2(proxy.size), .float(time), .float(balance), .float(min(max(energy, 0), 1)),
                    .color(tint), .float(ThemeColors.harmony)))
            }
            .aspectRatio(1, contentMode: .fit)
    }
}

#Preview {
    VStack(spacing: 40) {
        VoiceOrb(balance: 0.75).frame(width: 220, height: 220)
        VoiceOrb(balance: 0.25, activity: .thinking).frame(width: 140, height: 140)
    }
    .padding()
}
