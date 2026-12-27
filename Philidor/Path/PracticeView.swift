import SwiftUI

/// Puzzles solved one after the other, full screen: a block of five from the path, or a single puzzle.
/// Every wrong move costs a heart.
struct PracticeView: View {
    /// The block being played; nil for a single puzzle.
    let block: PuzzleSet?
    let puzzles: [Puzzle]
    @Environment(Store.self) private var store

    @State private var index = 0
    @State private var session: PuzzleSession?
    @State private var board: BoardModel
    @State private var message = ""
    @State private var tone = StatusBar.Tone.neutral
    @State private var reward: String?
    /// How the current puzzle ended: solved by the player, or shown by the app.
    @State private var ending: Ending?
    /// Puzzles of the block solved with no wrong move and no help.
    @State private var firstTry = 0
    @State private var points = 0
    @State private var solvedCount = 0
    @State private var complete = false
    @State private var confirmQuit = false
    /// Bumped whenever the puzzle restarts or changes, so delayed steps of an old attempt do nothing.
    @State private var attempt = 0

    private enum Ending { case solved, shown }

    init(block: PuzzleSet) {
        self.block = block
        puzzles = block.puzzles
        _board = State(initialValue: BoardModel(position: .start))
    }

    init(puzzle: Puzzle) {
        block = nil
        puzzles = [puzzle]
        _board = State(initialValue: BoardModel(position: .start))
    }

    private var puzzle: Puzzle { puzzles[index] }

    var body: some View {
        ZStack {
            if complete, let block {
                CompletionView(image: "trophy", title: "Block complete!", text: "\(block.title) · \(block.number) of \(block.count)", stats: [
                    .init(label: "Accuracy", value: "\(firstTry * 100 / max(1, puzzles.count))%", color: Palette.green),
                    .init(label: "Points", value: "+\(points)", color: Palette.yellowDark),
                    .init(label: "Hearts", value: "\(store.progress.hearts)", color: Palette.red),
                ]) { store.finish(block) }
            } else {
                exercise
            }
            HeartBreak(losses: store.heartLosses)
        }
        .background(Palette.bg)
        .onAppear {
            board.onMove = play
            start()
        }
        .confirmationDialog("Quit this block? Its puzzles will have to be solved again.", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit", role: .destructive, action: quit)
            Button("Keep going", role: .cancel) {}
        }
    }

    private var exercise: some View {
        VStack(spacing: 0) {
            ActivityBar(progress: block == nil ? nil : Double(solvedCount) / Double(puzzles.count), onBack: {
                if block != nil && solvedCount > 0 { confirmQuit = true } else { quit() }
            }) {
                HeartsChip(hearts: store.progress.hearts)
                if block == nil {
                    IconButton(systemName: store.progress.saved.contains(puzzle.id) ? "bookmark.fill" : "bookmark", label: "Save",
                               active: store.progress.saved.contains(puzzle.id)) {
                        if store.progress.saved.contains(puzzle.id) { store.progress.saved.remove(puzzle.id) } else { store.progress.saved.insert(puzzle.id) }
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TagPill(text: block.map { "\($0.title) · \(index + 1) of \(puzzles.count)" } ?? puzzle.theme)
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
                        Button("Continue", action: next).buttonStyle(.correct)
                    case .shown:
                        Button("Try it myself", action: start).buttonStyle(.primary)
                    }
                }
            }
            .padding(.horizontal, 16)
            Spacer(minLength: 16)
        }
    }

    // MARK: Flow

    private func start() {
        attempt += 1
        session = PuzzleSession(puzzle)
        ending = nil
        reward = nil
        board.flipped = puzzle.turn == .black
        if let session {
            board.show(session.position)
            board.lastMove = session.lastMove
        }
        board.isInteractive = true
        say("\(puzzle.turn.name) to move")
    }

    private func say(_ text: String, _ tone: StatusBar.Tone = .neutral) {
        message = text
        self.tone = tone
    }

    /// Runs `work` after a pause, unless the puzzle was restarted or the screen closed meanwhile.
    private func later(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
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
            store.progress.recordWrongMove(on: puzzle)
            if store.loseHeart() == 0 {
                board.isInteractive = false
                say("Wrong move. That was your last heart.", .bad)
                later(1.6) { attempt += 1; store.outOfHearts() }
            } else {
                say("Wrong move. You lost a heart.", .bad)
            }
        case .correct:
            board.show(s.position, after: move)
            board.isInteractive = false
            say("Good move. Keep going.", .good)
            later(0.55) {
                guard var s = session, let reply = s.playReply() else { return }
                session = s
                board.show(s.position, after: reply)
                board.isInteractive = true
            }
        case .solved:
            board.show(s.position, after: move)
            board.isInteractive = false
            ending = .solved
            Haptics.success()
            let gain = store.progress.recordSolved(puzzle, clean: s.isClean)
            points += gain
            if s.isClean { firstTry += 1 }
            reward = gain > 0 ? "+\(gain) points" : nil
            say("Solved!", .good)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.75)) { solvedCount += 1 }
        }
    }

    /// After a solved puzzle: the next one, or the end of the block.
    private func next() {
        if index + 1 < puzzles.count {
            index += 1
            start()
        } else if block != nil {
            attempt += 1
            withAnimation(.gentle) { complete = true }
        } else {
            quit()
        }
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
            say("Here is the solution. Now play it yourself.")
        } else {
            later(0.85, showNextSolutionMove)
        }
    }

    private func quit() {
        attempt += 1
        store.close()
    }
}
