import Foundation

/// The computer opponent: a short alpha-beta search on material and piece placement.
/// Deliberately simple. It plays legal, sensible chess at three strengths, not strong chess.
public enum Bot {
    public static let levels = ["Beginner", "Intermediate", "Advanced"]

    private static let value: [Int] = [100, 320, 330, 500, 900, 0] // indexed by PieceKind
    private static let mate = 100_000

    /// Bonus for standing near the centre, in hundredths of a pawn. Indexed by distance to the centre (0 to 3).
    private static let centre = [24, 14, 4, -8]

    private static func placement(_ kind: PieceKind, _ color: PieceColor, _ square: Int, endgame: Bool) -> Int {
        let file = square % 8, rank = square / 8
        let ring = max(abs(2 * file - 7), abs(2 * rank - 7)) / 2 // 0 in the centre, 3 on the edge
        switch kind {
        case .pawn:
            let advance = color == .white ? rank - 1 : 6 - rank
            return advance * 6 + ((file == 3 || file == 4) ? advance * 4 : 0)
        case .knight, .bishop: return centre[ring]
        case .queen: return centre[ring] / 3
        case .rook: return 0
        case .king: return endgame ? centre[ring] : -centre[ring] // hide in the middlegame, come out in the endgame
        }
    }

    /// The position's worth for the side to move.
    static func evaluate(_ p: Position) -> Int {
        var score = 0, heavy = 0
        for piece in p.board { if let piece, piece.kind != .pawn, piece.kind != .king { heavy += value[piece.kind.rawValue] } }
        let endgame = heavy <= 2600
        for (i, piece) in p.board.enumerated() {
            guard let piece else { continue }
            let v = value[piece.kind.rawValue] + placement(piece.kind, piece.color, i, endgame: endgame)
            score += piece.color == p.turn ? v : -v
        }
        return score
    }

    private static func ordered(_ moves: [Move]) -> [Move] {
        moves.sorted { a, b in
            let x = (a.captured.map { value[$0.rawValue] * 10 - value[a.piece.rawValue] } ?? -1) + (a.promotion != nil ? 9000 : 0)
            let y = (b.captured.map { value[$0.rawValue] * 10 - value[b.piece.rawValue] } ?? -1) + (b.promotion != nil ? 9000 : 0)
            return x > y
        }
    }

    private static func search(_ p: Position, depth: Int, alpha: Int, beta: Int, ply: Int) -> Int {
        let moves = p.legalMoves()
        if moves.isEmpty { return p.isCheck ? -mate + ply : 0 }
        if p.isInsufficientMaterial || p.halfmoveClock >= 100 { return 0 }
        if depth == 0 { return evaluate(p) }
        var alpha = alpha
        for move in ordered(moves) {
            let score = -search(p.applying(move), depth: depth - 1, alpha: -beta, beta: -alpha, ply: ply + 1)
            if score >= beta { return beta }
            if score > alpha { alpha = score }
        }
        return alpha
    }

    /// The move the computer plays. `level` is an index into `levels`. Returns nil when the game is over.
    public static func bestMove(in position: Position, level: Int) -> Move? {
        var generator = SystemRandomNumberGenerator()
        return bestMove(in: position, level: level, using: &generator)
    }

    public static func bestMove<R: RandomNumberGenerator>(in position: Position, level: Int, using generator: inout R) -> Move? {
        let moves = position.legalMoves()
        guard !moves.isEmpty else { return nil }
        // The beginner plays a random move one time in three.
        if level <= 0, Int.random(in: 0..<3, using: &generator) == 0 { return moves.randomElement(using: &generator) }
        let depth = max(1, min(3, level + 1))
        var best: [Move] = [], bestScore = Int.min
        for move in ordered(moves) {
            // A full window on every root move, so equal moves can be told apart and one picked at random.
            let score = -search(position.applying(move), depth: depth - 1, alpha: -mate, beta: mate, ply: 1)
            if score > bestScore { bestScore = score; best = [move] }
            else if score == bestScore { best.append(move) }
        }
        return best.randomElement(using: &generator)
    }
}
