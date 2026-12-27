import SwiftUI

// MARK: - Buttons

/// Pill button with a bottom lip: it presses down on touch, with haptic feedback.
struct PillButtonStyle: ButtonStyle {
    var fill: Color = Palette.blue
    var lip: Color = Palette.blueDark
    var foreground: Color = .white
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        Face(style: self, label: configuration.label, isPressed: configuration.isPressed)
    }

    /// A view of its own, so it can read whether the button is enabled.
    private struct Face: View {
        let style: PillButtonStyle
        let label: ButtonStyleConfiguration.Label
        let isPressed: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            label
                .font(.bodyStrong)
                .foregroundStyle(style.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .frame(height: style.height)
                .background(Capsule().fill(style.fill))
                .offset(y: isPressed ? 3 : 0)
                .background(Capsule().fill(style.lip).offset(y: 3))
                .opacity(isEnabled ? 1 : 0.4)
                .animation(.quick, value: isPressed)
                .onChange(of: isPressed) { _, pressed in
                    if pressed { Haptics.press() }
                }
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var primary: PillButtonStyle { PillButtonStyle() }
    static var secondary: PillButtonStyle { PillButtonStyle(fill: Palette.card, lip: Palette.lip, foreground: Palette.ink) }
    static var secondarySmall: PillButtonStyle { PillButtonStyle(fill: Palette.bg, lip: Palette.lip, foreground: Palette.ink, height: 44) }
    static var correct: PillButtonStyle { PillButtonStyle(fill: Color(hex: 0x00804A), lip: Color(hex: 0x005C35)) }
}

/// Generic style: slight shrink on touch + haptic.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.quick, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.tap() }
            }
    }
}

extension ButtonStyle where Self == PressableStyle {
    static var pressable: PressableStyle { PressableStyle() }
}

/// Round icon button used in the top bars.
struct IconButton: View {
    let systemName: String
    let label: String
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(active ? Palette.blue : Palette.ink)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Palette.card))
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(label)
    }
}

// MARK: - Small elements

struct TagPill: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.figtree(13, .semibold))
            .foregroundStyle(Palette.onYellow)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(Palette.yellow))
    }
}

struct ProgressTrack: View {
    let value: Double
    var tint: Color = Palette.blue
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.line)
                Capsule().fill(tint)
                    .frame(width: value <= 0 ? 0 : max(height, geo.size.width * min(1, value)))
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.6, dampingFraction: 0.75), value: value)
    }
}

struct StreakChip: View {
    let days: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "flame.fill").foregroundStyle(Palette.orange)
            Text(days == 1 ? "1 day" : "\(days) days")
                .font(.figtree(14, .semibold))
                .foregroundStyle(Palette.ink)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Capsule().fill(Palette.card))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Streak: \(days == 1 ? "1 day" : "\(days) days")")
    }
}

struct HeartsChip: View {
    let hearts: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "heart.fill").foregroundStyle(hearts == 0 ? Palette.lip : Palette.red)
            Text("\(hearts)")
                .font(.figtree(14, .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Capsule().fill(Palette.card))
        // The chip shakes each time the count changes.
        .modifier(Shake(count: CGFloat(hearts)))
        .animation(.linear(duration: 0.45), value: hearts)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(hearts) of \(Progress.maxHearts) hearts")
    }
}

/// Shakes a view sideways each time `count` changes by one.
struct Shake: GeometryEffect {
    var count: CGFloat
    var animatableData: CGFloat {
        get { count }
        set { count = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(count * .pi * 4), y: 0))
    }
}

/// The message under the board: neutral, right (green) or wrong (red).
struct StatusBar: View {
    enum Tone { case neutral, good, bad }
    let text: String
    var tone: Tone = .neutral
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(text).frame(maxWidth: .infinity, alignment: .leading)
            if let trailing { Text(trailing).monospacedDigit() }
        }
        .font(.figtree(15, .semibold))
        .foregroundStyle(tone == .good ? Palette.green : tone == .bad ? Palette.red : Palette.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 14).fill(tone == .good ? Palette.greenSoft : tone == .bad ? Palette.redSoft : Palette.card))
        .accessibilityElement(children: .combine)
    }
}

/// Top bar of a full-screen activity: back button, progress (when there is more than one step), then whatever the screen adds.
struct ActivityBar<Trailing: View>: View {
    /// nil hides the bar: a single exercise has no progress to show.
    let progress: Double?
    let onBack: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            IconButton(systemName: "xmark", label: "Close", action: onBack)
            if let progress { ProgressTrack(value: progress, tint: Palette.green, height: 14) } else { Spacer() }
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

/// Content of a bottom sheet: illustration, title, text, then buttons.
struct SheetCard<Buttons: View>: View {
    let image: String
    /// Cut-out illustrations are shown whole; the others are cropped to a rounded square.
    var cutOut = true
    let title: String
    let text: String
    @ViewBuilder var buttons: Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                if cutOut { Image(image).resizable().scaledToFit() }
                else { Image(image).resizable().scaledToFill().frame(width: 120, height: 120).clipShape(RoundedRectangle(cornerRadius: 28)) }
            }
            .frame(height: 120)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            Text(title).font(.aHeading).foregroundStyle(Palette.ink)
            Text(text).font(.aBody).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 12) { buttons }.padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.bg)
    }
}

extension View {
    /// A bottom sheet as tall as its content.
    func fittedSheet() -> some View { modifier(FittedSheet()) }
}

private struct FittedSheet: ViewModifier {
    @State private var height: CGFloat = 360
    func body(content: Content) -> some View {
        content
            .background(GeometryReader { geo in
                Color.clear.onAppear { height = geo.size.height }.onChange(of: geo.size.height) { _, h in height = h }
            })
            .presentationDetents([.height(height)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
    }
}
