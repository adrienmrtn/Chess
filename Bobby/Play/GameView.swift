import SwiftUI

/// A full game: against the computer, or two players on the same phone.
struct GameView: View {
    let setup: GameSetup
    @Environment(Store.self) private var store

    @State private var game = Game()
    @State private var board: BoardModel
    @State private var thinking = false
    @State private var promotions: [Move] = []
    @State private var askPromotion = false
    @State private var confirmResign = false
    @State private var recorded = false
    /// Bumped on every new game, so a computer move still being computed for the old one is dropped.
    @State private var round = 0

    init(setup: GameSetup) {
        self.setup = setup
        var flipped = false
        if case .computer(_, let color) = setup.mode { flipped = color == .black }
        _board = State(initialValue: BoardModel(position: .start, flipped: flipped))
    }

    /// The player's colour against the computer; nil when two people play.
    private var human: PieceColor? {
        if case .computer(_, let color) = setup.mode { return color }
        return nil
    }
    private var level: Int {
        if case .computer(let level, _) = setup.mode { return level }
        return 0
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                IconButton(systemName: "chevron.left", label: "Back") { round += 1; store.close() }
                Text(human == nil ? "Two players" : "Computer · \(Bot.levels[level])").font(.aCardTitle).foregroundStyle(Palette.ink)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Spacer(minLength: 8)
            VStack(spacing: 12) {
                side(board.flipped ? .white : .black)
                BoardView(model: board).frame(maxWidth: 480)
                side(board.flipped ? .black : .white)
                StatusBar(text: status, tone: game.result == nil ? .neutral : .good)
                HStack(spacing: 12) {
                    if game.result == nil {
                        Button("Undo", action: undo).buttonStyle(.secondary).disabled(!canUndo)
                        Button("Resign") { confirmResign = true }.buttonStyle(.secondary).disabled(thinking || game.moves.isEmpty)
                    } else {
                        Button("New game", action: newGame).buttonStyle(.primary)
                    }
                }
            }
            .padding(.horizontal, 16)
            Spacer(minLength: 16)
        }
        .background(Palette.bg)
        .onAppear {
            board.onMove = play
            board.onPromotion = { moves in
                promotions = moves
                askPromotion = true
            }
            next()
        }
        .confirmationDialog("Promote the pawn to", isPresented: $askPromotion, titleVisibility: .visible) {
            ForEach(promotions, id: \.uci) { move in
                Button(pieceName(move.promotion)) { play(move) }
            }
        }
        .confirmationDialog("Resign this game?", isPresented: $confirmResign, titleVisibility: .visible) {
            Button("Resign", role: .destructive) {
                game.resign(human ?? game.position.turn)
                next()
            }
        }
    }

    private func side(_ color: PieceColor) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color == .white ? Color.white : Color(hex: 0x2D2C2B))
                .overlay(Circle().strokeBorder(Palette.lip, lineWidth: 1))
                .frame(width: 14, height: 14)
            Text(human == nil ? color.name : color == human ? "You" : "Computer").font(.figtree(14, .semibold)).foregroundStyle(Palette.ink)
            Spacer()
            if game.result == nil && game.position.turn == color {
                Text(thinking ? "thinking…" : "to move").font(.aCaption).foregroundStyle(Palette.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var status: String {
        guard let result = game.result else {
            return "\(game.position.turn.name) to move" + (game.position.isCheck ? " · check" : "")
        }
        switch result {
        case .checkmate(let winner): return "Checkmate. \(winner.name) wins."
        case .stalemate: return "Stalemate: the game is a draw."
        case .insufficientMaterial: return "Draw: not enough pieces left to mate."
        case .repetition: return "Draw: the same position came up three times."
        case .fiftyMoves: return "Draw by the fifty-move rule."
        case .resignation(let winner): return "\(winner.name) wins by resignation."
        }
    }

    private func pieceName(_ kind: PieceKind?) -> String {
        switch kind {
        case .knight: return "Knight"
        case .bishop: return "Bishop"
        case .rook: return "Rook"
        default: return "Queen"
        }
    }

    private func play(_ move: Move) {
        game.play(move)
        board.show(game.position, after: move)
        next()
    }

    /// Decides what happens after a move: the game ends, the computer answers, or the player moves.
    private func next() {
        if let result = game.result {
            board.isInteractive = false
            thinking = false
            record(result)
        } else if let human, game.position.turn != human {
            think()
        } else {
            board.isInteractive = true
        }
    }

    private func think() {
        thinking = true
        board.isInteractive = false
        let position = game.position, level = level, current = round
        Task { @MainActor in
            let started = Date()
            let move = await Task.detached(priority: .userInitiated) { Bot.bestMove(in: position, level: level) }.value
            // Never answer instantly: a short pause reads better.
            let wait = max(0, 0.5 - Date().timeIntervalSince(started))
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard current == round, game.result == nil, let move else { return }
            thinking = false
            play(move)
        }
    }

    /// Against the computer, undo takes back its answer and the player's move.
    private var canUndo: Bool { !thinking && game.moves.count >= (human == nil ? 1 : 2) }

    private func undo() {
        guard canUndo else { return }
        game.undo(human == nil ? 1 : 2)
        board.show(game.position)
        board.lastMove = game.lastMove.map { [$0.from, $0.to] } ?? []
        board.isInteractive = true
    }

    private func newGame() {
        round += 1
        game = Game()
        recorded = false
        thinking = false
        board.show(game.position)
        board.lastMove = []
        next()
    }

    /// Games against the computer count in the profile.
    private func record(_ result: Game.Result) {
        guard let human, !recorded else { return }
        recorded = true
        if result.winner == human { store.progress.wins += 1; Haptics.success() }
        else if result.winner == nil { store.progress.draws += 1 }
        else { store.progress.losses += 1 }
        store.progress.markDay()
    }
}
