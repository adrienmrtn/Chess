import SwiftUI

/// One puzzle, full screen. Solving it for the first time opens the next stop of the path.
struct PuzzleView: View {
    let puzzle: Puzzle
    let practice: Bool
    @Environment(Store.self) private var store

    @State private var session: PuzzleSession?
    @State private var board: BoardModel
    @State private var wasSolved = false
    @State private var message = ""
    @State private var tone = StatusBar.Tone.neutral
    @State private var reward: String?
    /// How the attempt ended: solved by the player, or shown by the app.
    @State private var ending: Ending?
    /// Bumped whenever the attempt restarts or the screen closes, so delayed steps of an old attempt do nothing.
    @State private var attempt = 0

    private enum Ending { case solved, shown }

    init(puzzle: Puzzle, practice: Bool) {
        self.puzzle = puzzle
        self.practice = practice
        _board = State(initialValue: BoardModel(position: Position(fen: puzzle.fen) ?? .start, flipped: puzzle.turn == .black))
    }

    private var unit: PathUnit? { store.content.unit(of: puzzle) }
    /// Whether mistakes cost hearts and rating here: only on a puzzle the player has never solved, outside practice.
    private var counts: Bool { !practice && !wasSolved }

    var body: some View {
        VStack(spacing: 0) {
            ActivityBar(progress: progress, onBack: leave) {
                HeartsChip(hearts: store.progress.hearts)
                IconButton(systemName: store.progress.saved.contains(puzzle.id) ? "bookmark.fill" : "bookmark", label: "Save",
                           active: store.progress.saved.contains(puzzle.id)) {
                    if store.progress.saved.contains(puzzle.id) { store.progress.saved.remove(puzzle.id) } else { store.progress.saved.insert(puzzle.id) }
                }
            }
            Spacer(minLength: 8)
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TagPill(text: practice ? "Practice" : unit?.title ?? puzzle.theme)
                        Spacer()
                        Text("Rated \(puzzle.rating)").font(.aCaption).monospacedDigit().foregroundStyle(Palette.muted)
                    }
                    Text(puzzle.title).font(.aHeading).foregroundStyle(Palette.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                BoardView(model: board).frame(maxWidth: 480)
                StatusBar(text: message, tone: tone, trailing: reward)
                HStack(spacing: 12) {
                    switch ending {
                    case nil:
                        Button("Hint", action: hint).buttonStyle(.secondary)
                        Button("Solution", action: showSolution).buttonStyle(.secondary)
                    case .solved:
                        Button("Continue", action: leave).buttonStyle(.primary)
                    case .shown:
                        Button("Try it myself", action: start).buttonStyle(.primary)
                    }
                }
            }
            .padding(.horizontal, 16)
            Spacer(minLength: 16)
        }
        .background(Palette.bg)
        .onAppear {
            wasSolved = store.progress.solved.contains(puzzle.id)
            board.onMove = play
            start()
        }
    }

    /// Position of the puzzle in its unit, as the bar at the top.
    private var progress: Double {
        guard let unit, let i = unit.puzzles.firstIndex(of: puzzle) else { return 0 }
        let done = wasSolved || ending == .solved
        return Double(i + (done ? 1 : 0)) / Double(unit.puzzles.count)
    }

    private func start() {
        attempt += 1
        session = PuzzleSession(puzzle)
        ending = nil
        reward = nil
        if let session {
            board.show(session.position)
            board.lastMove = session.lastMove
        }
        board.isInteractive = true
        say("\(puzzle.turn.name) to move" + (wasSolved ? " · already solved" : ""))
    }

    private func say(_ text: String, _ tone: StatusBar.Tone = .neutral) {
        message = text
        self.tone = tone
    }

    /// Runs `work` after a pause, unless the attempt was restarted or the screen closed meanwhile.
    private func later(_ seconds: Double, _ work: @escaping () -> Void) {
        let current = attempt
        after(seconds) { if current == attempt { work() } }
    }

    private func play(_ move: Move) {
        guard var s = session else { return }
        let outcome = s.play(move)
        session = s
        switch outcome {
        case .wrong:
            board.reject()
            say("Not the right move. Try again.", .bad)
            guard counts, !store.progress.solved.contains(puzzle.id) else { return }
            store.progress.recordWrongMove(on: puzzle)
            store.progress.loseHeart()
            if store.progress.hearts == 0 {
                board.isInteractive = false
                say("Out of hearts.", .bad)
                later(0.9) { attempt += 1; store.leave(puzzle, wasSolved: wasSolved); showHeartsAfterClosing() }
            }
        case .correct:
            board.show(s.position, after: move)
            board.isInteractive = false
            say("Nice. Keep going.", .good)
            later(0.52) {
                guard var s = session, let reply = s.playReply() else { return }
                session = s
                board.show(s.position, after: reply)
                board.isInteractive = true
            }
        case .solved:
            board.show(s.position, after: move)
            board.isInteractive = false
            finish(clean: s.isClean)
        }
    }

    private func showHeartsAfterClosing() {
        after(0.45) { store.notice = .hearts }
    }

    private func finish(clean: Bool) {
        ending = .solved
        Haptics.success()
        if practice {
            store.progress.gainHeart()
            reward = "+1 heart"
        } else {
            let gain = store.progress.recordSolved(puzzle, clean: clean)
            reward = gain > 0 ? "+\(gain) points" : nil
        }
        say("Solved!", .good)
    }

    private func hint() {
        guard var s = session, board.isInteractive, let square = s.hint() else { return }
        session = s
        board.select(nil)
        board.glow = square
        say("The piece to move is in green.")
    }

    /// Plays the whole solution, one move at a time. The puzzle then has to be solved again to count.
    private func showSolution() {
        guard board.isInteractive else { return }
        board.isInteractive = false
        showNextSolutionMove()
    }

    private func showNextSolutionMove() {
        guard var s = session, let move = s.showNextSolutionMove() else { return }
        session = s
        board.show(s.position, after: move)
        if s.isOver {
            ending = .shown
            say("Here is the solution. Play it again to open the next stop.")
        } else {
            later(0.85, showNextSolutionMove)
        }
    }

    private func leave() {
        attempt += 1
        store.leave(puzzle, wasSolved: wasSolved)
    }
}
