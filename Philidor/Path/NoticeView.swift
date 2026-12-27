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
                          text: "\(unit.title): all \(unit.puzzles.count) puzzles solved.") {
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

private struct HeartsNotice: View {
    @Environment(Store.self) private var store

    var body: some View {
        // Redrawn every second for the countdown; a heart that comes back is added on the way.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let hearts = store.progress.hearts, wait = store.progress.nextHeart(now: context.date)
            SheetCard(image: hearts == 0 ? "sleep" : "wave",
                      title: hearts == 0 ? "Out of hearts" : "\(hearts) of \(Progress.maxHearts) hearts",
                      text: "A wrong move on a new puzzle costs one heart. One comes back every 20 minutes"
                        + (wait.map { ", the next in \(clock($0))" } ?? "") + ". Replaying a solved puzzle never costs any.") {
                if hearts < Progress.maxHearts {
                    Button("Practice to earn a heart") {
                        store.notice = nil
                        after(0.45) { store.practice() }
                    }
                    .buttonStyle(.primary)
                }
                Button(hearts == 0 ? "Wait" : "OK") { store.notice = nil }.buttonStyle(.secondary)
            }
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
