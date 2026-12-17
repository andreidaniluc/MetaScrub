import AppKit
import SwiftUI

/// Colors, surfaces and button styles for MetaScrub's purple look.
enum Theme {
    static let bgTop = Color(red: 0.44, green: 0.13, blue: 0.64)
    static let bgMid = Color(red: 0.29, green: 0.08, blue: 0.50)
    static let bgBottom = Color(red: 0.11, green: 0.04, blue: 0.25)

    static let pink = Color(red: 1.00, green: 0.27, blue: 0.68)
    static let magenta = Color(red: 0.76, green: 0.16, blue: 0.72)
    static let cyan = Color(red: 0.33, green: 0.88, blue: 1.00)
    static let blue = Color(red: 0.25, green: 0.50, blue: 1.00)
    static let green = Color(red: 0.24, green: 0.86, blue: 0.62)
    static let amber = Color(red: 1.00, green: 0.76, blue: 0.24)
    static let red = Color(red: 1.00, green: 0.45, blue: 0.47)
    static let violet = Color(red: 0.47, green: 0.40, blue: 1.00)

    static let card = Color.white.opacity(0.07)
    static let cardStroke = Color.white.opacity(0.12)
    static let text2 = Color.white.opacity(0.68)
    static let text3 = Color.white.opacity(0.45)

    static let accentGradient = LinearGradient(colors: [pink, magenta], startPoint: .leading, endPoint: .trailing)
    static let ringGradient = AngularGradient(colors: [cyan, blue, Color(red: 0.55, green: 0.45, blue: 1.0), cyan], center: .center)
    static let dropGradient = AngularGradient(colors: [pink, magenta, pink], center: .center)
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgMid, Theme.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Theme.pink.opacity(0.22), .clear], center: UnitPoint(x: 0.35, y: 0.35),
                           startRadius: 10, endRadius: 560)
            RadialGradient(colors: [Theme.cyan.opacity(0.10), .clear], center: UnitPoint(x: 0.85, y: 0.9),
                           startRadius: 10, endRadius: 480)
        }
        .ignoresSafeArea()
    }
}

struct GlassCard: ViewModifier {
    var radius: CGFloat = 24
    var fill: Color = Theme.card

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
    }
}

extension View {
    func glassCard(radius: CGFloat = 24, fill: Color = Theme.card) -> some View {
        modifier(GlassCard(radius: radius, fill: fill))
    }
}

/// Capsule buttons: pink gradient for the main action, frosted for the rest.
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    var kind: Kind = .primary
    var large = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: large ? 16 : 13, weight: .semibold))
            .foregroundColor(.white)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, large ? 30 : 18)
            .padding(.vertical, large ? 13 : 9)
            .background(
                Capsule().fill(kind == .primary ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.white.opacity(0.13)))
            )
            .overlay(Capsule().strokeBorder(Color.white.opacity(kind == .primary ? 0.0 : 0.22), lineWidth: 1))
            .shadow(color: kind == .primary ? Theme.pink.opacity(0.45) : .clear, radius: 14, x: 0, y: 5)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Round icon buttons for Pause, Resume and Stop.
struct RoundButtonStyle: ButtonStyle {
    var tint: Color = .white
    var size: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.36, weight: .bold))
            .foregroundColor(tint)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.white.opacity(0.13)))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The app's logo, read from the bundle. Falls back to "MS" if the image is missing.
struct AppLogo: View {
    var size: CGFloat = 42

    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "AppLogo", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                Text("MS")
                    .font(.system(size: size * 0.4, weight: .heavy))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.pink)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
    }
}

enum Format {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute] : [.minute, .second]
        formatter.unitsStyle = .abbreviated
        formatter.zeroFormattingBehavior = .dropLeading
        return formatter.string(from: max(1, seconds)) ?? "\(Int(seconds))s"
    }

    static func files(_ count: Int) -> String { count == 1 ? "1 file" : "\(count) files" }

    /// Shortens a name for a one-line button: "ASSETS Spring27 final" → "ASSETS Spring…".
    static func short(_ text: String, _ limit: Int) -> String {
        text.count <= limit ? text : String(text.prefix(limit - 1)) + "…"
    }
}
