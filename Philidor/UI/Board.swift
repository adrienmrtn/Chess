import SwiftUI
import Observation

/// A piece on the board with an identity that survives its moves, so SwiftUI can slide it from square to square.
struct PlacedPiece: Identifiable, Equatable {
    let id: Int
    var piece: Piece
    var square: Square
}

/// What a board shows and how it reacts to taps. Each screen owns one and decides what a move means.
@MainActor
@Observable
final class BoardModel {
    private(set) var position: Position
    private(set) var pieces: [PlacedPiece] = []
    var flipped: Bool
    /// The two squares of the last move, tinted yellow.
    var lastMove: [Square] = []
    /// A square that pulses green: a hint, or a square a lesson points at.
    var glow: Square?
    private(set) var selected: Square?
    /// When false, taps are ignored (the opponent is thinking, the puzzle is over…).
    var isInteractive = true
    /// Counts the wrong moves, to shake the board.
    private(set) var shakes = 0
    /// Called with a legal move the player just chose. The screen then calls `show` with the new position, or `reject`.
    var onMove: (Move) -> Void = { _ in }
    /// Called instead of `onMove` when a pawn reaches the last rank and the screen wants to ask which piece: the moves to choose from.
    var onPromotion: (([Move]) -> Void)?

    private var nextID = 0

    init(position: Position, flipped: Bool = false) {
        self.position = position
        self.flipped = flipped
        rebuild()
    }

    /// The squares the selected piece can go to.
    var targets: [Square] { selected.map { position.legalMoves(from: $0).map(\.to) } ?? [] }

    var checkedKing: Square? { position.isCheck ? position.kingSquare(position.turn) : nil }

    private func rebuild() {
        pieces = position.board.enumerated().compactMap { i, piece in
            guard let piece else { return nil }
            nextID += 1
            return PlacedPiece(id: nextID, piece: piece, square: Square(index: i))
        }
    }

    /// Shows a new position. With `move`, the pieces involved slide to their new squares.
    func show(_ new: Position, after move: Move? = nil) {
        selected = nil
        glow = nil
        guard let move, let i = pieces.firstIndex(where: { $0.square == move.from }) else {
            position = new
            rebuild()
            return
        }
        let capturedOn = move.isEnPassant ? Square(file: move.to.file, rank: move.from.rank) : move.to
        var moved = pieces[i]
        moved.square = move.to
        if let piece = new[move.to] { moved.piece = piece } // a promoted pawn changes kind
        var next = pieces.filter { $0.id != moved.id && $0.square != capturedOn }
        next.append(moved)
        if move.isCastle {
            let rank = move.from.rank
            let rookFrom = Square(file: move.to.file == 6 ? 7 : 0, rank: rank), rookTo = Square(file: move.to.file == 6 ? 5 : 3, rank: rank)
            if let r = next.firstIndex(where: { $0.square == rookFrom }) { next[r].square = rookTo }
        }
        position = new
        lastMove = [move.from, move.to]
        withAnimation(.slide) { pieces = next }
        // Safety net: if the pieces drawn ever disagree with the position, redraw from scratch.
        let drawn = Dictionary(next.map { ($0.square, $0.piece) }, uniquingKeysWith: { a, _ in a })
        if drawn.count != new.board.compactMap({ $0 }).count || drawn.contains(where: { new[$0.key] != $0.value }) { rebuild() }
    }

    /// Selects a square from outside (lessons that show how a piece moves).
    func select(_ square: Square?) { selected = square }

    /// The move the player chose is refused: the board shakes and nothing changes.
    func reject() {
        selected = nil
        shakes += 1
        Haptics.error()
    }

    func tap(_ square: Square) {
        guard isInteractive else { return }
        if let from = selected, from != square {
            let moves = position.legalMoves(from: from).filter { $0.to == square }
            if !moves.isEmpty {
                selected = nil
                if moves.count > 1, let onPromotion { onPromotion(moves) }
                else { onMove(moves.first { $0.promotion == .queen } ?? moves[0]) }
                return
            }
        }
        if let piece = position[square], piece.color == position.turn, selected != square {
            selected = square
            glow = nil
            Haptics.tap()
        } else {
            selected = nil
        }
    }
}

/// The chessboard. It always fills a square: give it a width or a height.
struct BoardView: View {
    let model: BoardModel

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height), cell = side / 8
            ZStack(alignment: .topLeading) {
                squares(cell: cell)
                ForEach(model.pieces) { placed in
                    Image("piece_\(placed.piece.color == .white ? "w" : "b")\(placed.piece.kind.letter)")
                        .resizable()
                        .frame(width: cell, height: cell)
                        .offset(origin(of: placed.square, cell: cell))
                        .frame(width: side, height: side, alignment: .topLeading)
                        .zIndex(model.lastMove.contains(placed.square) ? 1 : 0)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { tap in
                let col = min(7, max(0, Int(tap.location.x / cell))), row = min(7, max(0, Int(tap.location.y / cell)))
                model.tap(model.flipped ? Square(file: 7 - col, rank: row) : Square(file: col, rank: 7 - row))
            })
            .modifier(Shake(count: CGFloat(model.shakes)))
            .animation(.linear(duration: 0.32), value: model.shakes)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(describe())
    }

    private func origin(of square: Square, cell: CGFloat) -> CGSize {
        let col = model.flipped ? 7 - square.file : square.file, row = model.flipped ? square.rank : 7 - square.rank
        return CGSize(width: CGFloat(col) * cell, height: CGFloat(row) * cell)
    }

    private func squares(cell: CGFloat) -> some View {
        let targets = Set(model.targets), last = Set(model.lastMove)
        return ForEach(0..<64, id: \.self) { i in
            let square = Square(index: i)
            ZStack {
                Rectangle().fill(square.isDark ? Palette.squareDark : Palette.squareLight)
                if last.contains(square) { Palette.yellow.opacity(0.55) }
                if model.selected == square { Palette.blue.opacity(0.45) }
                if model.glow == square { Pulse(color: Color(hex: 0x00804A)) }
                if model.checkedKing == square {
                    RadialGradient(colors: [Color(hex: 0xE6281E, opacity: 0.85), Color(hex: 0xE6281E, opacity: 0)], center: .center, startRadius: 0, endRadius: cell * 0.6)
                }
                if targets.contains(square) {
                    if model.position[square] == nil { Circle().fill(Color(hex: 0x141E3C, opacity: 0.28)).frame(width: cell * 0.3, height: cell * 0.3) }
                    else { Circle().strokeBorder(Color(hex: 0x141E3C, opacity: 0.28), lineWidth: 4).frame(width: cell * 0.86, height: cell * 0.86) }
                }
                coordinates(of: square, cell: cell)
            }
            .frame(width: cell, height: cell)
            .offset(origin(of: square, cell: cell))
            .frame(width: cell * 8, height: cell * 8, alignment: .topLeading)
        }
    }

    /// Rank numbers down the left edge and file letters along the bottom edge.
    @ViewBuilder
    private func coordinates(of square: Square, cell: CGFloat) -> some View {
        let leftFile = model.flipped ? 7 : 0, bottomRank = model.flipped ? 7 : 0
        let color = square.isDark ? Palette.squareLight : Palette.squareDark
        if square.file == leftFile {
            Text("\(square.rank + 1)").font(.system(size: 10, weight: .bold)).foregroundStyle(color)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(3)
        }
        if square.rank == bottomRank {
            Text(String(square.name.prefix(1))).font(.system(size: 10, weight: .bold)).foregroundStyle(color)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(3)
        }
    }

    private func describe() -> String {
        let names: [PieceKind: String] = [.pawn: "pawn", .knight: "knight", .bishop: "bishop", .rook: "rook", .queen: "queen", .king: "king"]
        let list = model.pieces.sorted { $0.square.index < $1.square.index }
            .map { "\($0.piece.color.name) \(names[$0.piece.kind] ?? "") on \($0.square.name)" }
        return "Chessboard. \(model.position.turn.name) to move. " + list.joined(separator: ", ")
    }
}

/// A square that fades in and out, to draw the eye.
private struct Pulse: View {
    let color: Color
    @State private var on = false
    var body: some View {
        color.opacity(on ? 0.65 : 0.3)
            .onAppear { withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { on = true } }
    }
}

/// Shakes a view sideways each time `count` goes up by one.
private struct Shake: GeometryEffect {
    var count: CGFloat
    var animatableData: CGFloat {
        get { count }
        set { count = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(count * .pi * 4), y: 0))
    }
}
