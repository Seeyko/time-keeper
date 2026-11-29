import SwiftUI
import UIKit

enum Theme {
    static let lumeHex: UInt32 = 0xA6F2C8

    static var accent: Color { dynamic(light: 0x1F3A8A, dark: lumeHex) }
    static var onAccent: Color { dynamic(light: 0xFFFFFF, dark: 0x04140C) }
    static var blocked: Color { dynamic(light: 0xB3261E, dark: 0xFF7B70, high: (0x8C1A14, 0xFF9A91)) }
    static var pending: Color { dynamic(light: 0x8A5300, dark: 0xF5B451, high: (0x6A3F00, 0xFFC873)) }
    static var pendingGround: Color { dynamic(light: 0xFFF4DE, dark: 0x221808) }
    static var field: Color { dynamic(light: 0xF0F1F4, dark: 0x141A2A) }
    static var accentGround: Color { dynamic(light: 0xEEF2FC, dark: 0x0C2119) }
    static var track: Color { dynamic(light: 0xD6D9E0, dark: 0x4A5578) }
    static var hairline: Color { dynamic(light: 0xE4E6EB, dark: 0x1E2436, high: (0x8A8F99, 0x5A6380)) }
    static var ground: Color { dynamic(light: .systemGroupedBackground, dark: 0x05070D) }
    static var backdrop: Color { dynamic(light: .systemBackground, dark: 0x05070D) }
    static var surface: Color { dynamic(light: .secondarySystemGroupedBackground, dark: 0x0D1120) }
    static var raised: Color { dynamic(light: .tertiarySystemFill, dark: 0x161C2E) }
    static var ink: Color { dynamic(light: .label, dark: 0xECE5D4) }
    static var link: Color { dynamic(light: .systemBlue, dark: lumeHex) }
    static var on: Color { dynamic(light: .systemGreen, dark: lumeHex) }
    static var paper: Color { dynamic(light: 0xF7EBDB, dark: 0x161C2E) }
    static var night: Color { dynamic(light: 0x05070D, dark: 0x05070D) }
    static var nightSecondary: Color { dynamic(light: 0xC4CBDA, dark: 0xC4CBDA) }

    static var title: Font { .system(.largeTitle, design: .serif, weight: .semibold) }
    static var heading: Font { .system(.title, design: .serif, weight: .semibold) }
    static var value: Font { .system(.title2, design: .serif).monospacedDigit() }

    private static func dynamic(light: UInt32, dark: UInt32, high: (light: UInt32, dark: UInt32)? = nil) -> Color {
        Color(uiColor: UIColor { traits in
            let night = traits.userInterfaceStyle == .dark
            if let high, traits.accessibilityContrast == .high { return uiColor(night ? high.dark : high.light) }
            return uiColor(night ? dark : light)
        })
    }

    private static func dynamic(light: UIColor, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? uiColor(dark) : light.resolvedColor(with: traits)
        })
    }

    static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension View {
    func nightList() -> some View {
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.ground)
    }

    func lumeGlow(_ radius: CGFloat = 10) -> some View {
        modifier(LumeGlow(radius: radius))
    }

    @ViewBuilder
    func primaryButton() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glassProminent)
                .controlSize(.large)
                .tint(Theme.accent)
                .foregroundStyle(Theme.onAccent)
                .font(.headline)
        } else {
            buttonStyle(PrimaryButtonStyle())
        }
    }
}

private struct LumeGlow: ViewModifier {
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.shadow(color: scheme == .dark ? Theme.accent.opacity(0.55) : .clear, radius: radius)
    }
}

struct NightSky: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Theme.backdrop
            if scheme == .dark {
                LinearGradient(colors: [Color(uiColor: Theme.uiColor(0x0B1224)), .clear], startPoint: .top, endPoint: .center)
                Canvas { context, size in
                    var seed: UInt64 = 0x5EED
                    func next() -> Double {
                        seed = seed &* 6364136223846793005 &+ 1442695040888963407
                        return Double(seed >> 33) / Double(1 << 31)
                    }
                    for _ in 0..<70 {
                        let x = next() * size.width
                        let y = next() * size.height * 0.6
                        let r = 0.5 + next() * 1.1
                        let alpha = 0.12 + next() * 0.4 * (1 - y / size.height)
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(Color(uiColor: Theme.uiColor(0xECE5D4)).opacity(alpha)))
                    }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct Dial: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let inner = radius * 0.86
        var path = Path()
        path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        path.addEllipse(in: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2))
        path.move(to: center)
        path.addArc(center: center, radius: radius * 0.7, startAngle: .degrees(-90), endAngle: .degrees(30), clockwise: false)
        path.closeSubpath()
        return path
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .padding(.horizontal, 18)
            .frame(minHeight: 50)
            .foregroundStyle(Theme.onAccent)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

enum Glyph {
    case clock, clockAlert, lock, plus, globe, gear, reset, bell, chart, email, parenthesis, replay, export, importing, invite

    var central: String? {
        switch self {
        case .clock: "central-clock-outlined"
        case .clockAlert: "central-clock-alert-filled"
        case .lock: "central-lock-filled"
        case .plus: "central-plus-large-filled"
        case .globe: "central-globe-filled"
        case .gear: "central-settings-gear-2-filled"
        case .reset: "central-arrow-rotate-counter-clockwise-filled"
        case .bell: "central-bell-filled"
        case .chart: "central-chart-1-filled"
        case .email: "central-email-1-filled"
        case .parenthesis, .replay, .export, .importing, .invite: nil
        }
    }

    var symbol: String {
        switch self {
        case .clock: "clock.fill"
        case .clockAlert: "timer"
        case .lock: "lock.fill"
        case .plus: "plus"
        case .globe: "globe"
        case .gear: "gearshape.fill"
        case .reset: "arrow.counterclockwise"
        case .bell: "bell.fill"
        case .chart: "chart.bar.fill"
        case .email: "envelope.fill"
        case .parenthesis: "parentheses"
        case .replay: "play.fill"
        case .export: "square.and.arrow.up"
        case .importing: "square.and.arrow.down"
        case .invite: "person.2.fill"
        }
    }
}

struct Tile: View {
    let glyph: Glyph
    let tint: Color
    var points: CGFloat = 30
    @ScaledMetric(relativeTo: .body) private var scale = 1
    @Environment(\.colorScheme) private var scheme

    private var size: CGFloat { points * scale }

    var body: some View {
        Group {
            if let central = glyph.central, UIImage(named: central) != nil {
                Image(central)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.62, height: size * 0.62)
            } else {
                Image(systemName: glyph.symbol)
                    .font(.system(size: size * 0.55, weight: .semibold))
            }
        }
        .foregroundStyle(scheme == .dark ? tint : .white)
        .frame(width: size, height: size)
        .background {
            let shape = RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
            if scheme == .dark {
                shape.fill(Theme.raised).overlay(shape.strokeBorder(tint.opacity(0.35), lineWidth: 1))
            } else {
                shape.fill(tint.gradient)
            }
        }
        .accessibilityHidden(true)
    }
}

struct TileLabel: View {
    let title: String
    let glyph: Glyph
    let tint: Color

    init(_ title: String, glyph: Glyph, tint: Color) {
        self.title = title
        self.glyph = glyph
        self.tint = tint
    }

    var body: some View {
        Label {
            Text(title).foregroundStyle(Theme.ink)
        } icon: {
            Tile(glyph: glyph, tint: tint)
        }
    }
}

struct HeaderCard<Icon: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let icon: Icon

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            icon
            Text(title)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Theme.ink)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}
