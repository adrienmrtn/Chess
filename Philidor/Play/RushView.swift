import SwiftUI
import Combine

/// Puzzle rush: as many puzzles as possible in three minutes, with three lives. Costs no hearts and no rating.
struct RushView: View {
    @Environment(Store.self) private var store

    private static let duration: TimeInterval = 180

    @State private var queue: [Puzzle] = []
    @State private var session: PuzzleSession?
    @State private var board = BoardModel(position: .start)
    @State private var title = ""
    @State private var message = ""
    @State private var tone = StatusBar.Tone.neutral
    @State private var score = 0
    @State private var lives = 3
    @State private var deadline = Date()
    @State private var now = Date()
    @State private var over = false
    @State private var newBest = false
    /// Bumped at every puzzle change, so the delayed steps of the previous puzzle do nothing.
    @State private var turn = 0

    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var remaining: TimeInterval { max(0, deadline.timeIntervalSince(now)) }

    var body: some View {
        VStack(spacing: 0) {
            ActivityBar(progress: over ? 0 : remaining / RushView.duration, onBack: { turn += 1; store.close() }) {
                Text(clock).font(.figtree(16, .semibold)).monospacedDigit().foregroundStyle(remaining < 20 ? Palette.red : Palette.ink)
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "heart.fill").font(.system(size: 15)).foregroundStyle(i < lives ? Palette.red : Palette.lip)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(lives) of 3 lives")
            }
            Spacer(minLength: 8)
            if over {
                SheetCard(image: "trophy", title: lives == 0 ? "Out of lives" : "Time's up",
                          text: "\(score == 1 ? "1 puzzle" : "\(score) puzzles") solved. " + (newBest ? "That's your new best." : "Your best is \(store.progress.rushBest).")) {
                    Button("Play again", action: start).buttonStyle(.primary)
                    Button("Done") { store.close() }.buttonStyle(.secondary)
                }
            } else {
                VStack(spacing: 12) {
                    HStack {
                        TagPill(text: "Puzzle rush")
                        Spacer()
                        Text("Solved: \(score)").font(.figtree(14, .semibold)).monospacedDigit().foregroundStyle(Palette.ink)
                    }
                    Text(title).font(.aHeading).foregroundStyle(Palette.ink).frame(maxWidth: .infinity, alignment: .leading)
                    BoardView(model: board).frame(maxWidth: 480)
                    StatusBar(text: message, tone: tone)
                }
                .padding(.horizontal, 16)
            }
            Spacer(minLength: 16)
        }
        .background(Palette.bg)
        .onAppear {
            board.onMove = play
            start()
        }
        .onReceive(ticker) { date in
            now = date
            if !over && date >= deadline { end() }
        }
    }

    private var clock: String {
        let s = Int(remaining.rounded(.up))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    private func start() {
        // Easiest first, with some variety: sorted by rating, then shuffled inside groups of ten.
        let sorted = store.content.puzzles.sorted { $0.rating < $1.rating }
        queue = stride(from: 0, to: sorted.count, by: 10).flatMap { sorted[$0..<min($0 + 10, sorted.count)].shuffled() }
        score = 0
        lives = 3
        over = false
        newBest = false
        now = Date()
        deadline = now.addingTimeInterval(RushView.duration)
        nextPuzzle()
    }

    private func nextPuzzle() {
        turn += 1
        while !queue.isEmpty {
            let puzzle = queue.removeFirst()
            guard let fresh = PuzzleSession(puzzle) else { continue }
            session = fresh
            board.flipped = puzzle.turn == .black
            board.show(fresh.position)
            board.lastMove = fresh.lastMove
            board.isInteractive = true
            title = puzzle.title
            message = "\(puzzle.turn.name) to move"
            tone = .neutral
            return
        }
        end()
    }

    private func later(_ seconds: Double, _ work: @escaping () -> Void) {
        let current = turn
        after(seconds) { if current == turn && !over { work() } }
    }

    private func play(_ move: Move) {
        guard var s = session, !over else { return }
        let outcome = s.play(move)
        session = s
        switch outcome {
        case .wrong:
            board.reject()
            board.isInteractive = false
            lives -= 1
            message = lives == 0 ? "Wrong move." : "Wrong move. Next puzzle."
            tone = .bad
            if lives == 0 { later(0.7, end) } else { later(0.7, nextPuzzle) }
        case .correct:
            board.show(s.position, after: move)
            board.isInteractive = false
            later(0.45) {
                guard var s = session, let reply = s.playReply() else { return }
                session = s
                board.show(s.position, after: reply)
                board.isInteractive = true
            }
        case .solved:
            board.show(s.position, after: move)
            board.isInteractive = false
            score += 1
            message = "Solved!"
            tone = .good
            Haptics.success()
            later(0.5, nextPuzzle)
        }
    }

    private func end() {
        guard !over else { return }
        turn += 1
        over = true
        board.isInteractive = false
        if score > store.progress.rushBest {
            newBest = true
            store.progress.rushBest = score
        }
        if score > 0 { store.progress.markDay() }
    }
}
