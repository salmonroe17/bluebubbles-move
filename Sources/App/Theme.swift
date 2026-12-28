import SwiftUI

/// The app is always dark, in the same colours as Clean Storage.
enum Theme {
    static let background = color(0x11181D)
    static let panel = color(0x1A242B)
    static let line = color(0x2D3A44)
    static let ink = color(0xE8EEF1)
    static let muted = color(0x9DAEB9)
    static let accent = color(0x5DB2F2)
    static let onAccent = color(0x05192A)
    /// Marks where to click in the drawings.
    static let pointer = color(0xFF8259)
    static let safe = color(0x73D2A6)
    static let alert = color(0xFF4D4F)
    static let caution = color(0xEFB756)

    private static func color(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

// Glyph codes from Phosphor Icons (MIT, see Resources/Phosphor-LICENSE.txt).
enum Icon: String {
    case desktop = "\u{e560}"
    case laptop = "\u{e586}"
    case tower = "\u{e562}"
    case right = "\u{e06c}"
    case left = "\u{e058}"
    case undo = "\u{e08a}"
    case tick = "\u{e182}"
    case good = "\u{e184}"
    case attention = "\u{e4e2}"
    case again = "\u{e094}"
    case chat = "\u{e16c}"
    case shield = "\u{e40c}"
    case radioOn = "\u{eb08}"
    case radioOff = "\u{e18a}"
    case boxOn = "\u{e186}"
    case boxOff = "\u{e45e}"
    case help = "\u{e3e8}"
    case out = "\u{e5de}"
    case key = "\u{e2d6}"
    case wrench = "\u{e5d4}"
    case download = "\u{e20c}"
    case shieldWarning = "\u{e412}"
    case qr = "\u{e3e6}"
    case eye = "\u{e220}"
    case lock = "\u{e308}"
    case bell = "\u{e0ce}"
    case apple = "\u{e516}"
    case switchOn = "\u{e676}"
    case switchOff = "\u{e674}"
    case folder = "\u{e24a}"
    case globe = "\u{e288}"
    case terminal = "\u{eae8}"
    case envelope = "\u{e214}"
    case power = "\u{e3da}"
    case wifiOff = "\u{e4f2}"
    case send = "\u{e398}"
    case trash = "\u{e4a6}"
    case copy = "\u{e1ca}"
    case phone = "\u{e1e0}"
}

struct IconView: View {
    let icon: Icon
    var size: CGFloat = 16
    var filled = false
    var body: some View {
        Text(icon.rawValue)
            .font(.custom(filled ? "Phosphor-Fill" : "Phosphor", fixedSize: size))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct ButtonLabel: View {
    let text: String, icon: Icon
    init(_ text: String, _ icon: Icon) { self.text = text; self.icon = icon }
    var body: some View { HStack(spacing: 7) { IconView(icon: icon); Text(text) } }
}

struct MainButton: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(prominent ? Theme.onAccent : Theme.ink)
            .padding(.horizontal, 16)
            .frame(height: 34)
            .background(prominent ? Theme.accent : Theme.panel, in: RoundedRectangle(cornerRadius: 8))
            .overlay { if !prominent { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line) } }
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}

/// A quiet text button that opens a guide.
struct HelpButton: View {
    let text: String, icon: Icon, action: () -> Void
    init(_ text: String, icon: Icon = .help, action: @escaping () -> Void) { self.text = text; self.icon = icon; self.action = action }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) { IconView(icon: icon, size: 15); Text(text).fontWeight(.medium) }
                .foregroundColor(Theme.accent).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

extension View {
    func panel() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
    }
    func entry() -> some View {
        textFieldStyle(.plain).padding(.horizontal, 12).frame(height: 36)
            .background(Theme.background, in: RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line) }
    }
}
