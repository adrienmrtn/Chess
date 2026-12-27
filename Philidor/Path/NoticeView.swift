import SwiftUI

/// The bottom sheets of the app.
struct NoticeView: View {
    let notice: Notice
    @Environment(Store.self) private var store

    var body: some View {
        Group {
            switch notice {
            case .hearts: HeartsNotice()
            case .skipWorld1:
                SheetCard(image: "think", title: "Skip World 1?",
                          text: "If you already know how the pieces move, check, checkmate and castling, go straight to the puzzles. The lessons stay open, you can come back any time.") {
                    Button("Skip to World 2") { store.progress.skippedWorld1 = true; store.notice = nil }.buttonStyle(.primary)
                    Button("Stay here") { store.notice = nil }.buttonStyle(.secondary)
                }
            case .unitComplete(let unit):
                SheetCard(image: unit.img ?? "trophy", cutOut: unit.img == nil, title: "Unit complete",
                          text: "\(unit.title): all \(unit.sets.count * PuzzleSet.size) puzzles solved.") {
                    Button("Keep going") { store.notice = nil }.buttonStyle(.primary)
                }
            case .worldComplete(let world):
                SheetCard(image: "trophy", title: "World \(world.id + 1) complete",
                          text: world.id == 0 ? "You know the rules of chess. The other worlds are open: start with the checkmates of World 2." : "You finished \(world.name).") {
                    Button("Keep going") { store.notice = nil }.buttonStyle(.primary)
                }
            case .computerSetup: ComputerSetup()
            }
        }
        .fittedSheet()
    }
}

/// Shown when the hearts run out, or when the hearts chip is tapped: the wait for the next heart, and the offer to never wait.
private struct HeartsNotice: View {
    @Environment(Store.self) private var store
    @State private var offerTapped = false

    var body: some View {
        // Redrawn every second for the countdown; a heart that comes back is added on the way.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let hearts = store.progress.hearts, wait = store.progress.nextHeart(now: context.date)
            VStack(spacing: 14) {
                Image(hearts == 0 ? "sleep" : "wave").resizable().scaledToFit().frame(height: 110).accessibilityHidden(true)
                Text(hearts == 0 ? "You're out of hearts" : "\(hearts) of \(Progress.maxHearts) hearts").font(.aTitleSmall).foregroundStyle(Palette.ink)
                HStack(spacing: 8) {
                    ForEach(0..<Progress.maxHearts, id: \.self) { i in
                        Image(systemName: "heart.fill").font(.system(size: 26)).foregroundStyle(i < hearts ? Palette.red : Palette.lip)
                    }
                }
                .accessibilityHidden(true)
                if let wait {
                    VStack(spacing: 2) {
                        Text("NEXT HEART IN").font(.figtree(12, .bold)).kerning(1.5).foregroundStyle(Palette.muted)
                        Text(clock(wait)).font(.figtree(40, .bold)).monospacedDigit().foregroundStyle(Palette.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text(hearts == 0 ? "Every mistake costs a heart. Wait for the next one, or never wait again."
                                 : "Every mistake costs a heart. One comes back every 20 minutes.")
                    .font(.aBody).foregroundStyle(Palette.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "infinity").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.red)
                        Text("Philidor Plus").font(.aCardTitle).foregroundStyle(Palette.onYellow)
                    }
                    Text("Unlimited hearts. Make mistakes, keep playing.").font(.aSmall).foregroundStyle(Palette.onYellow)
                    Button("Get unlimited hearts") { offerTapped = true }.buttonStyle(.primary)
                    if offerTapped {
                        Text("Philidor Plus is not available yet.").font(.aCaption).foregroundStyle(Palette.onYellow)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 22).fill(Palette.yellow.opacity(0.28)))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Palette.yellow, lineWidth: 2))

                Button(hearts == 0 ? "Wait for the next heart" : "OK") { store.notice = nil }.buttonStyle(.secondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .background(Palette.bg)
            .onChange(of: context.date) { _, date in
                if let wait = store.progress.nextHeart(now: date), wait < 1 || wait > Progress.heartRefill - 1 { store.progress.refreshHearts(now: date) }
            }
        }
        .onAppear { store.progress.refreshHearts() }
    }

    private func clock(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}

/// Choosing the computer's level and the player's colour before a game.
private struct ComputerSetup: View {
    @Environment(Store.self) private var store
    @State private var level = 0
    @State private var color = PieceColor.white

    var body: some View {
        SheetCard(image: "bot", cutOut: false, title: "Against the computer", text: "Choose how strong it plays, and your side.") {
            Picker("Level", selection: $level) {
                ForEach(Bot.levels.indices, id: \.self) { Text(Bot.levels[$0]).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("Your side", selection: $color) {
                Text("White").tag(PieceColor.white)
                Text("Black").tag(PieceColor.black)
            }
            .pickerStyle(.segmented)
            Button("Start the game") {
                store.progress.botLevel = level
                store.notice = nil
                let setup = GameSetup(mode: .computer(level: level, playerColor: color))
                after(0.45) { store.activity = .game(setup) }
            }
            .buttonStyle(.primary)
        }
        .onAppear { level = store.progress.botLevel }
    }
}
