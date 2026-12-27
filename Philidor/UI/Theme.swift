import SwiftUI
import CoreText

// MARK: - Colors

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// A color with a light and a dark value, following the system appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

/// Colors of the app. Each one has a light and a dark value and follows the system appearance.
enum Palette {
    static let bg = Color(light: 0xFFFFFF, dark: 0x141312)
    static let ink = Color(light: 0x2D2C2B, dark: 0xF3EFEC)
    static let muted = Color(light: 0x5C5753, dark: 0xACA59F)
    /// Cards and rows laid on the background: very light warm greys.
    static let card = Color(light: 0xF9F4F2, dark: 0x201E1C)
    static let line = Color(light: 0xEFE8E3, dark: 0x2E2B29)
    static let lip = Color(light: 0xE4DAD4, dark: 0x3B3734)
    /// Bright blue: buttons, selection, links.
    static let blue = Color(light: 0x0061EF, dark: 0x2B78FF)
    static let blueDark = Color(light: 0x0045B5, dark: 0x1A52BE)
    static let blueText = Color(light: 0x0050C8, dark: 0x75AEFF)
    static let yellow = Color(hex: 0xFFB000)
    static let yellowDark = Color(hex: 0xC98A00)
    static let orange = Color(light: 0xFF6800, dark: 0xFF7A1F)
    static let green = Color(light: 0x00804A, dark: 0x3CC98A)
    static let greenSoft = Color(light: 0xE3F6EA, dark: 0x12301F)
    static let red = Color(light: 0xB3261E, dark: 0xFF6B61)
    static let redSoft = Color(light: 0xFCE8E6, dark: 0x3B1816)
    /// Dark ink in both appearances, for text on yellow.
    static let onYellow = Color(hex: 0x2D2C2B)

    static let squareLight = Color(light: 0xE9F0FB, dark: 0xB9CBEA)
    static let squareDark = Color(light: 0x7FA6E6, dark: 0x4A6FB5)
}

/// The colour of a unit on the path: its banner and its "next" stop.
struct UnitShade {
    let fill: Color
    let lip: Color

    private static let lessons = [UnitShade(fill: Color(hex: 0x0E7C86), lip: Color(hex: 0x095A61)), UnitShade(fill: Color(hex: 0x3D4DB7), lip: Color(hex: 0x2A3688))]
    private static let cycle = [
        UnitShade(fill: Palette.blue, lip: Palette.blueDark),
        UnitShade(fill: Color(hex: 0x00804A), lip: Color(hex: 0x005C35)),
        UnitShade(fill: Color(hex: 0xE05A00), lip: Color(hex: 0xA84300)),
        UnitShade(fill: Color(hex: 0x6B3FA0), lip: Color(hex: 0x4B2A75)),
        UnitShade(fill: Color(hex: 0xB3261E), lip: Color(hex: 0x7F1A14)),
    ] + lessons

    /// World 1 has its own two colours; the units of the later worlds take the cycle in order.
    static func of(world: Int, unit: Int, unitsBefore: Int) -> UnitShade {
        world == 0 ? lessons[unit % lessons.count] : cycle[unitsBefore % cycle.count]
    }
}

// MARK: - Typography (Figtree, embedded in the bundle)

enum FontRegistrar {
    static func registerAll() {
        for name in ["Figtree_400Regular", "Figtree_500Medium", "Figtree_600SemiBold", "Figtree_700Bold"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Font {
    static func figtree(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "Figtree-Bold"
        case .semibold: name = "Figtree-SemiBold"
        case .medium: name = "Figtree-Medium"
        default: name = "Figtree-Regular"
        }
        return .custom(name, size: size)
    }

    static let aTitle = Font.figtree(30, .semibold)
    static let aTitleSmall = Font.figtree(26, .semibold)
    static let aHeading = Font.figtree(22, .semibold)
    static let aCardTitle = Font.figtree(18, .semibold)
    static let aBody = Font.figtree(16)
    static let bodyStrong = Font.figtree(16, .semibold)
    static let aSmall = Font.figtree(14)
    static let aCaption = Font.figtree(13)
}

// MARK: - Animations

extension Animation {
    // Simple curves, no spring: no bounce.
    static let quick = Animation.easeOut(duration: 0.16)
    static let gentle = Animation.easeInOut(duration: 0.24)
    /// A piece sliding to its square.
    static let slide = Animation.easeOut(duration: 0.19)
}

// MARK: - Delays

/// Runs `work` on the main thread after a pause.
@MainActor
func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
    Task { @MainActor in
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        work()
    }
}

// MARK: - Haptics

@MainActor
enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func press() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}
