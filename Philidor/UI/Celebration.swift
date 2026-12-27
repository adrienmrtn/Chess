import SwiftUI

// MARK: - Losing a heart

/// Plays over a screen each time a heart is lost: the screen flashes red, a big heart pops up, breaks and falls.
struct HeartBreak: View {
    /// The store's count of hearts lost: the animation plays when it goes up.
    let losses: Int
    @State private var visible = false
    @State private var broken = false
    @State private var flash = false

    var body: some View {
        ZStack {
            Palette.red.opacity(flash ? 0.2 : 0).ignoresSafeArea()
            if visible {
                VStack(spacing: 6) {
                    Image(systemName: broken ? "heart.slash.fill" : "heart.fill")
                        .font(.system(size: 96))
                        .foregroundStyle(broken ? Palette.muted : Palette.red)
                    Text("-1").font(.figtree(30, .bold)).foregroundStyle(Palette.red)
                }
                .padding(28)
                .background(RoundedRectangle(cornerRadius: 32).fill(Palette.bg))
                .background(RoundedRectangle(cornerRadius: 32).fill(Palette.lip).offset(y: 4))
                .rotationEffect(.degrees(broken ? 10 : 0))
                .offset(y: broken ? 260 : 0)
                .opacity(broken ? 0 : 1)
                .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: losses) { _, _ in play() }
    }

    private func play() {
        broken = false
        flash = true
        withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) { visible = true }
        withAnimation(.easeOut(duration: 0.7)) { flash = false }
        let current = losses
        after(0.75) {
            guard current == losses else { return }
            withAnimation(.easeIn(duration: 0.55)) { broken = true }
        }
        after(1.35) {
            guard current == losses else { return }
            visible = false
            broken = false
        }
    }
}

// MARK: - Finishing a block or a lesson

/// The screen shown at the end of a block of puzzles or a lesson.
struct CompletionView: View {
    struct Stat: Identifiable {
        let label: String
        let value: String
        let color: Color
        var id: String { label }
    }

    let image: String
    let title: String
    let text: String
    let stats: [Stat]
    let onContinue: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            VStack(spacing: 20) {
                Spacer()
                Image(image).resizable().scaledToFit().frame(height: 190)
                    .scaleEffect(shown ? 1 : 0.2)
                    .rotationEffect(.degrees(shown ? 0 : -25))
                    .animation(.spring(response: 0.7, dampingFraction: 0.5), value: shown)
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text(title).font(.aTitle).foregroundStyle(Palette.ink)
                    Text(text).font(.aBody).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                }
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 20)
                .animation(.spring(response: 0.6, dampingFraction: 0.75).delay(0.35), value: shown)
                HStack(spacing: 12) {
                    ForEach(Array(stats.enumerated()), id: \.element.id) { i, stat in
                        VStack(spacing: 4) {
                            Text(stat.label.uppercased()).font(.figtree(12, .bold)).kerning(1).foregroundStyle(.white)
                                .frame(maxWidth: .infinity).padding(.vertical, 6)
                            Text(stat.value).font(.figtree(22, .bold)).monospacedDigit().foregroundStyle(stat.color)
                                .frame(maxWidth: .infinity).padding(.vertical, 14)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Palette.bg))
                                .padding([.horizontal, .bottom], 3)
                        }
                        .background(RoundedRectangle(cornerRadius: 17).fill(stat.color))
                        .scaleEffect(shown ? 1 : 0.5)
                        .opacity(shown ? 1 : 0)
                        .animation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.7 + 0.2 * Double(i)), value: shown)
                        .accessibilityElement(children: .combine)
                    }
                }
                Spacer()
                Button("Continue", action: onContinue)
                    .buttonStyle(.primary)
                    .opacity(shown ? 1 : 0)
                    .animation(.easeOut(duration: 0.3).delay(0.9 + 0.2 * Double(stats.count)), value: shown)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            Confetti().allowsHitTesting(false)
        }
        .onAppear {
            shown = true
            Haptics.success()
            after(0.75) { Haptics.press() }
        }
    }
}

/// Paper confetti falling once from the top of the screen.
struct Confetti: View {
    private struct Piece: Identifiable {
        let id: Int
        let x: CGFloat      // 0 to 1 across the screen
        let drift: CGFloat  // sideways move while falling, in points
        let size: CGFloat
        let color: Color
        let spin: Double
        let delay: Double
        let duration: Double
    }

    @State private var pieces: [Piece] = []
    @State private var falling = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ForEach(pieces) { piece in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(piece.color)
                        .frame(width: piece.size, height: piece.size * 0.55)
                        .rotationEffect(.degrees(falling ? piece.spin : 0))
                        .offset(x: piece.x * geo.size.width + (falling ? piece.drift : 0), y: falling ? geo.size.height + 60 : -60)
                        .animation(.easeIn(duration: piece.duration).delay(piece.delay), value: falling)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onAppear {
            let colors = [Palette.yellow, Palette.blue, Palette.orange, Palette.green, Color(hex: 0x6B3FA0)]
            pieces = (0..<70).map { i in
                Piece(id: i, x: .random(in: 0...1), drift: .random(in: -70...70), size: .random(in: 9...16), color: colors[i % colors.count],
                      spin: .random(in: 360...1080), delay: .random(in: 0...0.9), duration: .random(in: 1.6...2.8))
            }
            after(0.05) { falling = true }
        }
    }
}
