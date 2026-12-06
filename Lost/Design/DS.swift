import SwiftUI
import UIKit

/// LOST? tokens. Spacing, radius and sheet rules follow CRED 3.0 composition
/// (24 margins, 40 between sections, 46 header, 56 CTA, floating sheets r40 40/20/24/20).
/// Type is our own: Departure Mono for the voice, Geist for reading.
enum DS {
    enum C {
        static let bg = Color.black
        static let card = Color(hex: 0x141414)
        static let card2 = Color(hex: 0x1E1E1E)
        static let cloud = Color(hex: 0x262626)
        static let ticketDark = Color(hex: 0x222222)
        static let t1 = Color.white
        static let t2 = Color(hex: 0x9A9A9A)
        static let t3 = Color(hex: 0x5C5C5C)
        static let pink = Color(hex: 0xF25BD8)
        static let pinkHot = Color(hex: 0xFF2FC0)
        static let pinkSoft = Color(hex: 0xFF79DD)
        static let lime = Color(hex: 0x8BFF3A)
        static let blue = Color(hex: 0x5B8CFF)
        static let warn = Color(hex: 0xFFB84D)
        static let err = Color(hex: 0xFF5A5A)
    }

    /// Member colours. Index 0–2 are for "you", the rest for friends.
    static let palette: [Color] = [
        Color(hex: 0x8BFF3A), Color(hex: 0x4FE3FF), .white,
        Color(hex: 0xFF5BD8), Color(hex: 0x5B8CFF), Color(hex: 0xFF6A1A),
        Color(hex: 0xA98BFF), Color(hex: 0xFFD12E),
    ]
    static let paletteNames = ["lime", "cyan", "white", "pink", "blue", "orange", "violet", "yellow"]

    enum S {
        static let s4: CGFloat = 4, s8: CGFloat = 8, s12: CGFloat = 12, s16: CGFloat = 16
        static let s20: CGFloat = 20, s24: CGFloat = 24, s32: CGFloat = 32, s40: CGFloat = 40, s60: CGFloat = 60
        static let margin: CGFloat = 24
        static let header: CGFloat = 46
        static let cta: CGFloat = 56
    }
    enum R {
        static let ticket: CGFloat = 8, sm: CGFloat = 12, md: CGFloat = 16, lg: CGFloat = 20, xxxl: CGFloat = 40
    }

    /// Departure Mono is drawn on an 11 pt grid — 11 / 16.5 / 22 / 33 / 44 / 66 stay crisp.
    static func px(_ size: CGFloat) -> Font { .custom("DepartureMono-Regular", fixedSize: size) }
    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .semibold, .bold, .heavy, .black: name = "Geist-SemiBold"
        case .medium: name = "Geist-Medium"
        default: name = "Geist-Regular"
        }
        return .custom(name, fixedSize: size)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }

    /// Same hue, darker and a little richer — for shading without going grey.
    func deep(_ k: CGFloat = 0.45) -> Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: h, saturation: min(1, s * 1.15), brightness: b * k)
    }
}

/// Pixel label: uppercase Departure Mono.
struct Px: View {
    let text: String
    var size: CGFloat = 16.5
    var color: Color = DS.C.t1
    init(_ text: String, _ size: CGFloat = 16.5, _ color: Color = DS.C.t1) { self.text = text; self.size = size; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(DS.px(size)).foregroundStyle(color)
    }
}

/// Small caps label in grey (eyebrows, section heads).
struct Eyebrow: View {
    let text: String
    var color: Color = DS.C.t2
    init(_ text: String, color: Color = DS.C.t2) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(DS.px(11)).tracking(0.5).foregroundStyle(color)
    }
}

enum Haptic {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func thud() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warn() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

/// A press that shrinks a little — every tappable shape uses it.
struct PressScale: ButtonStyle {
    var scale: CGFloat = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
