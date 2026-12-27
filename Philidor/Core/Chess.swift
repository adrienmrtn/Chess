import Foundation

// MARK: - Pieces and squares

public enum PieceColor: Int, Codable, Sendable {
    case white, black
    public var opposite: PieceColor { self == .white ? .black : .white }
    public var name: String { self == .white ? "White" : "Black" }
}

public enum PieceKind: Int, Codable, Sendable, CaseIterable {
    case pawn, knight, bishop, rook, queen, king

    /// Lowercase letter used in FEN and in move strings ("q" for a queen).
    public var letter: Character { Array("pnbrqk")[rawValue] }
    public init?(letter: Character) {
        guard let i = Array("pnbrqk").firstIndex(of: Character(letter.lowercased())) else { return nil }
        self.init(rawValue: i)
    }
}

public struct Piece: Hashable, Sendable {
    public let color: PieceColor
    public let kind: PieceKind
    public init(_ color: PieceColor, _ kind: PieceKind) { self.color = color; self.kind = kind }
}

/// A square of the board. `index` runs from 0 (a1) to 63 (h8), rank by rank.
public struct Square: Hashable, Sendable, Codable, CustomStringConvertible {
    public let index: Int
    public init(index: Int) { self.index = index }
    public init(file: Int, rank: Int) { index = rank * 8 + file }
    /// "e4" → the square. Nil when the text is not a square name.
    public init?(_ name: String) {
        let c = Array(name.utf8)
        guard c.count == 2, (97...104).contains(c[0]), (49...56).contains(c[1]) else { return nil }
        index = Int(c[1] - 49) * 8 + Int(c[0] - 97)
    }
    public var file: Int { index % 8 }
    public var rank: Int { index / 8 }
    public var name: String { String(UnicodeScalar(UInt8(97 + file))) + String(rank + 1) }
    public var description: String { name }
    /// True for the dark squares (a1 is dark).
    public var isDark: Bool { (file + rank) % 2 == 0 }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let s = Square(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a square: \(text)"))
        }
        self = s
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(name)
    }
}

// MARK: - Moves

public struct Move: Hashable, Sendable {
    public let from: Square
    public let to: Square
    public let piece: PieceKind
    public let captured: PieceKind?
    public let promotion: PieceKind?
    public let isEnPassant: Bool
    public let isCastle: Bool

    /// "e2e4", or "e7e8q" for a promotion.
    public var uci: String { from.name + to.name + (promotion.map { String($0.letter) } ?? "") }
    /// "e2e4": the two squares only, whatever the promotion piece.
    public var squares: String { from.name + to.name }
}

// MARK: - Position

/// A full chess position: the board, whose turn it is, and the rights that depend on the game's history.
public struct Position: Sendable {
    public private(set) var board: [Piece?]
    public private(set) var turn: PieceColor
    /// Castling rights, in the order white kingside, white queenside, black kingside, black queenside.
    public private(set) var castling: [Bool]
    public private(set) var enPassant: Square?
    public private(set) var halfmoveClock: Int
    public private(set) var fullmove: Int

    public static let startFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    public static let start = Position(fen: startFEN)!

    public init?(fen: String) {
        let parts = fen.split(separator: " ").map(String.init)
        guard parts.count >= 2 else { return nil }
        var board = [Piece?](repeating: nil, count: 64)
        let rows = parts[0].split(separator: "/")
        guard rows.count == 8 else { return nil }
        for (r, row) in rows.enumerated() {
            var file = 0
            for ch in row {
                if let n = ch.wholeNumberValue { file += n; continue }
                guard let kind = PieceKind(letter: ch), file < 8 else { return nil }
                board[(7 - r) * 8 + file] = Piece(ch.isUppercase ? .white : .black, kind)
                file += 1
            }
            guard file == 8 else { return nil }
        }
        guard parts[1] == "w" || parts[1] == "b" else { return nil }
        self.board = board
        turn = parts[1] == "w" ? .white : .black
        let rights = parts.count > 2 ? parts[2] : "-"
        castling = ["K", "Q", "k", "q"].map { rights.contains($0) }
        enPassant = parts.count > 3 ? Square(parts[3]) : nil
        halfmoveClock = parts.count > 4 ? Int(parts[4]) ?? 0 : 0
        fullmove = parts.count > 5 ? Int(parts[5]) ?? 1 : 1
    }

    public var fen: String {
        var rows: [String] = []
        for rank in stride(from: 7, through: 0, by: -1) {
            var row = "", empty = 0
            for file in 0..<8 {
                guard let p = board[rank * 8 + file] else { empty += 1; continue }
                if empty > 0 { row += String(empty); empty = 0 }
                let l = String(p.kind.letter)
                row += p.color == .white ? l.uppercased() : l
            }
            if empty > 0 { row += String(empty) }
            rows.append(row)
        }
        let rights = zip(["K", "Q", "k", "q"], castling).filter { $0.1 }.map { $0.0 }.joined()
        return "\(rows.joined(separator: "/")) \(turn == .white ? "w" : "b") \(rights.isEmpty ? "-" : rights) \(enPassant?.name ?? "-") \(halfmoveClock) \(fullmove)"
    }

    /// What identifies a position for the threefold-repetition rule: everything but the move counters.
    public var repetitionKey: String { fen.split(separator: " ").prefix(4).joined(separator: " ") }

    public subscript(_ square: Square) -> Piece? { board[square.index] }

    public func kingSquare(_ color: PieceColor) -> Square? {
        board.firstIndex(of: Piece(color, .king)).map(Square.init(index:))
    }

    // MARK: Attacks

    private static let knightSteps = [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]
    private static let kingSteps = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
    private static let rookLines = [(1, 0), (-1, 0), (0, 1), (0, -1)]
    private static let bishopLines = [(1, 1), (1, -1), (-1, 1), (-1, -1)]

    private func piece(_ file: Int, _ rank: Int) -> Piece? {
        (0..<8).contains(file) && (0..<8).contains(rank) ? board[rank * 8 + file] : nil
    }

    /// True when a piece of `color` attacks `square`.
    public func isAttacked(_ square: Square, by color: PieceColor) -> Bool {
        let f = square.file, r = square.rank
        // A pawn of `color` attacks from one rank behind (seen from its own side).
        let pawnRank = color == .white ? r - 1 : r + 1
        if piece(f - 1, pawnRank) == Piece(color, .pawn) || piece(f + 1, pawnRank) == Piece(color, .pawn) { return true }
        for (df, dr) in Self.knightSteps where piece(f + df, r + dr) == Piece(color, .knight) { return true }
        for (df, dr) in Self.kingSteps where piece(f + df, r + dr) == Piece(color, .king) { return true }
        for (lines, slider) in [(Self.rookLines, PieceKind.rook), (Self.bishopLines, PieceKind.bishop)] {
            for (df, dr) in lines {
                var x = f + df, y = r + dr
                while (0..<8).contains(x), (0..<8).contains(y) {
                    if let p = board[y * 8 + x] {
                        if p.color == color && (p.kind == slider || p.kind == .queen) { return true }
                        break
                    }
                    x += df; y += dr
                }
            }
        }
        return false
    }

    public var isCheck: Bool {
        guard let k = kingSquare(turn) else { return false }
        return isAttacked(k, by: turn.opposite)
    }

    // MARK: Move generation

    /// Every move that follows the piece rules, including those that would leave the mover's king in check.
    private func pseudoLegalMoves() -> [Move] {
        var moves: [Move] = []
        moves.reserveCapacity(48)
        let me = turn
        func add(_ from: Int, _ tf: Int, _ tr: Int, _ kind: PieceKind) {
            let to = tr * 8 + tf
            moves.append(Move(from: Square(index: from), to: Square(index: to), piece: kind, captured: board[to]?.kind, promotion: nil, isEnPassant: false, isCastle: false))
        }
        for from in 0..<64 {
            guard let p = board[from], p.color == me else { continue }
            let f = from % 8, r = from / 8
            switch p.kind {
            case .pawn:
                let dir = me == .white ? 1 : -1, home = me == .white ? 1 : 6, last = me == .white ? 7 : 0
                func addPawn(_ tf: Int, _ tr: Int, captured: PieceKind?, enPassant: Bool = false) {
                    let promos: [PieceKind?] = tr == last ? [.queen, .rook, .bishop, .knight] : [nil]
                    for promo in promos {
                        moves.append(Move(from: Square(index: from), to: Square(file: tf, rank: tr), piece: .pawn, captured: captured, promotion: promo, isEnPassant: enPassant, isCastle: false))
                    }
                }
                if (0..<8).contains(r + dir), board[(r + dir) * 8 + f] == nil {
                    addPawn(f, r + dir, captured: nil)
                    if r == home, board[(r + 2 * dir) * 8 + f] == nil { addPawn(f, r + 2 * dir, captured: nil) }
                }
                for df in [-1, 1] where (0..<8).contains(f + df) && (0..<8).contains(r + dir) {
                    let to = (r + dir) * 8 + f + df
                    if let target = board[to], target.color != me { addPawn(f + df, r + dir, captured: target.kind) }
                    else if enPassant?.index == to { addPawn(f + df, r + dir, captured: .pawn, enPassant: true) }
                }
            case .knight, .king:
                for (df, dr) in p.kind == .knight ? Self.knightSteps : Self.kingSteps {
                    let x = f + df, y = r + dr
                    guard (0..<8).contains(x), (0..<8).contains(y), board[y * 8 + x]?.color != me else { continue }
                    add(from, x, y, p.kind)
                }
            case .bishop, .rook, .queen:
                let lines = p.kind == .bishop ? Self.bishopLines : p.kind == .rook ? Self.rookLines : Self.rookLines + Self.bishopLines
                for (df, dr) in lines {
                    var x = f + df, y = r + dr
                    while (0..<8).contains(x), (0..<8).contains(y) {
                        if let target = board[y * 8 + x] {
                            if target.color != me { add(from, x, y, p.kind) }
                            break
                        }
                        add(from, x, y, p.kind)
                        x += df; y += dr
                    }
                }
            }
        }
        // Castling: king and rook at home, empty squares between them, and the king neither in check nor crossing an attacked square.
        let rank = me == .white ? 0 : 7, king = rank * 8 + 4, them = me.opposite
        if board[king] == Piece(me, .king), !isAttacked(Square(index: king), by: them) {
            let kingside = castling[me == .white ? 0 : 2], queenside = castling[me == .white ? 1 : 3]
            if kingside, board[king + 3] == Piece(me, .rook), board[king + 1] == nil, board[king + 2] == nil,
               !isAttacked(Square(index: king + 1), by: them), !isAttacked(Square(index: king + 2), by: them) {
                moves.append(Move(from: Square(index: king), to: Square(index: king + 2), piece: .king, captured: nil, promotion: nil, isEnPassant: false, isCastle: true))
            }
            if queenside, board[king - 4] == Piece(me, .rook), board[king - 1] == nil, board[king - 2] == nil, board[king - 3] == nil,
               !isAttacked(Square(index: king - 1), by: them), !isAttacked(Square(index: king - 2), by: them) {
                moves.append(Move(from: Square(index: king), to: Square(index: king - 2), piece: .king, captured: nil, promotion: nil, isEnPassant: false, isCastle: true))
            }
        }
        return moves
    }

    public func legalMoves() -> [Move] {
        let me = turn
        return pseudoLegalMoves().filter { move in
            var next = self
            next.apply(move)
            guard let k = next.kingSquare(me) else { return true } // lesson diagrams may have no king
            return !next.isAttacked(k, by: me.opposite)
        }
    }

    public func legalMoves(from square: Square) -> [Move] { legalMoves().filter { $0.from == square } }

    /// The legal move between two squares, if there is one. A pawn reaching the last rank promotes to `promotion` (a queen by default).
    public func move(from: Square, to: Square, promotion: PieceKind? = nil) -> Move? {
        let candidates = legalMoves().filter { $0.from == from && $0.to == to }
        return candidates.first { $0.promotion == (promotion ?? .queen) } ?? candidates.first { $0.promotion == nil }
    }

    /// "e2e4" or "e7e8q" → the legal move, if there is one.
    public func move(uci: String) -> Move? {
        guard uci.count >= 4, let from = Square(String(uci.prefix(2))), let to = Square(String(uci.dropFirst(2).prefix(2))) else { return nil }
        let promo = uci.count > 4 ? PieceKind(letter: uci[uci.index(uci.startIndex, offsetBy: 4)]) : nil
        return move(from: from, to: to, promotion: promo)
    }

    // MARK: Playing a move

    /// Plays a move produced by this position's move generator.
    public mutating func apply(_ move: Move) {
        let me = turn, from = move.from.index, to = move.to.index
        board[to] = Piece(me, move.promotion ?? move.piece)
        board[from] = nil
        if move.isEnPassant { board[move.from.rank * 8 + move.to.file] = nil }
        if move.isCastle {
            let rank = move.from.rank * 8
            if move.to.file == 6 { board[rank + 5] = board[rank + 7]; board[rank + 7] = nil }
            else { board[rank + 3] = board[rank]; board[rank] = nil }
        }
        // A king or rook that moves, or a rook captured at home, ends the matching castling right.
        if move.piece == .king { castling[me == .white ? 0 : 2] = false; castling[me == .white ? 1 : 3] = false }
        for square in [from, to] {
            switch square {
            case 7: castling[0] = false
            case 0: castling[1] = false
            case 63: castling[2] = false
            case 56: castling[3] = false
            default: break
            }
        }
        enPassant = move.piece == .pawn && abs(move.to.rank - move.from.rank) == 2
            ? Square(file: move.from.file, rank: (move.from.rank + move.to.rank) / 2) : nil
        halfmoveClock = move.piece == .pawn || move.captured != nil ? 0 : halfmoveClock + 1
        if me == .black { fullmove += 1 }
        turn = me.opposite
    }

    public func applying(_ move: Move) -> Position {
        var next = self
        next.apply(move)
        return next
    }

    // MARK: End of game

    public var isCheckmate: Bool { isCheck && legalMoves().isEmpty }
    public var isStalemate: Bool { !isCheck && legalMoves().isEmpty }

    /// King against king, or king and a single knight or bishop against king: nobody can mate.
    public var isInsufficientMaterial: Bool {
        let others = board.compactMap { $0 }.filter { $0.kind != .king }
        if others.isEmpty { return true }
        return others.count == 1 && (others[0].kind == .knight || others[0].kind == .bishop)
    }
}
