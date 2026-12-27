import Foundation

// MARK: - Solving a puzzle

/// The state of one attempt at a puzzle. The screen feeds it the player's moves and draws what it reports.
public struct PuzzleSession: Sendable {
    public enum Outcome: Equatable, Sendable {
        /// Not the solution: the position is unchanged.
        case wrong
        /// Right move, and the opponent has a reply to play with `playReply()`.
        case correct
        case solved
    }

    public let puzzle: Puzzle
    public private(set) var position: Position
    /// The two squares of the last move played, for the board highlight.
    public private(set) var lastMove: [Square]
    public private(set) var step = 0
    public private(set) var mistakes = 0
    public private(set) var usedHelp = false
    public private(set) var isOver = false

    public init?(_ puzzle: Puzzle) {
        guard let position = Position(fen: puzzle.fen) else { return nil }
        self.puzzle = puzzle
        self.position = position
        lastMove = [Square(String(puzzle.last.prefix(2))), Square(String(puzzle.last.dropFirst(2).prefix(2)))].compactMap { $0 }
    }

    /// True when the puzzle was solved with no wrong move, no hint and no solution shown.
    public var isClean: Bool { mistakes == 0 && !usedHelp }

    private var expected: Move? { step < puzzle.solution.count ? position.move(uci: puzzle.solution[step]) : nil }

    /// The player's move. Any move that gives checkmate is accepted, as in the Lichess puzzles this data comes from.
    public mutating func play(_ move: Move) -> Outcome {
        guard !isOver, let expected else { return .wrong }
        let after = position.applying(move)
        guard move.squares == expected.squares || after.isCheckmate else {
            mistakes += 1
            return .wrong
        }
        // Keep the promotion piece of the solution when the player's move matches it.
        let played = move.squares == expected.squares ? expected : move
        position.apply(played)
        lastMove = [played.from, played.to]
        step += 1
        if position.isCheckmate || step >= puzzle.solution.count { isOver = true; return .solved }
        return .correct
    }

    /// Plays the opponent's answer after a correct move. Returns it, for the animation.
    @discardableResult
    public mutating func playReply() -> Move? {
        guard !isOver, let reply = expected else { return nil }
        position.apply(reply)
        lastMove = [reply.from, reply.to]
        step += 1
        return reply
    }

    /// The piece to move next. Asking for it means the puzzle no longer counts as solved cleanly.
    public mutating func hint() -> Square? {
        guard !isOver, let expected else { return nil }
        usedHelp = true
        return expected.from
    }

    /// Plays the next move of the solution, whoever's turn it is. Returns nil once the solution is finished.
    public mutating func showNextSolutionMove() -> Move? {
        guard !isOver, let next = expected else { return nil }
        usedHelp = true
        position.apply(next)
        lastMove = [next.from, next.to]
        step += 1
        if step >= puzzle.solution.count { isOver = true }
        return next
    }
}

// MARK: - A full game

/// A game between two sides, with the rules that end it.
public struct Game: Sendable {
    public enum Result: Equatable, Sendable {
        case checkmate(winner: PieceColor)
        case stalemate
        case insufficientMaterial
        case repetition
        case fiftyMoves
        case resignation(winner: PieceColor)

        public var winner: PieceColor? {
            switch self {
            case .checkmate(let w), .resignation(let w): return w
            default: return nil
            }
        }
    }

    public private(set) var position: Position
    private var history: [Position] = []
    public private(set) var moves: [Move] = []
    public private(set) var resigned: PieceColor?

    public init(position: Position = .start) { self.position = position }

    public var lastMove: Move? { moves.last }

    public var result: Result? {
        if let resigned { return .resignation(winner: resigned.opposite) }
        if position.isCheckmate { return .checkmate(winner: position.turn.opposite) }
        if position.isStalemate { return .stalemate }
        if position.isInsufficientMaterial { return .insufficientMaterial }
        if position.halfmoveClock >= 100 { return .fiftyMoves }
        let key = position.repetitionKey
        if history.filter({ $0.repetitionKey == key }).count >= 2 { return .repetition }
        return nil
    }

    public mutating func play(_ move: Move) {
        history.append(position)
        moves.append(move)
        position.apply(move)
    }

    /// Takes back the last `count` moves, as far as possible.
    public mutating func undo(_ count: Int = 1) {
        for _ in 0..<count {
            guard let previous = history.popLast() else { return }
            position = previous
            moves.removeLast()
        }
    }

    public mutating func resign(_ color: PieceColor) { resigned = color }
}
