import XCTest
@testable import PhilidorCore

final class ChessTests: XCTestCase {
    /// Counts the positions reachable in `depth` moves: the standard check of a move generator.
    private func perft(_ p: Position, _ depth: Int) -> Int {
        if depth == 0 { return 1 }
        let moves = p.legalMoves()
        if depth == 1 { return moves.count }
        return moves.reduce(0) { $0 + perft(p.applying($1), depth - 1) }
    }

    func testPerftStart() {
        XCTAssertEqual(perft(.start, 1), 20)
        XCTAssertEqual(perft(.start, 2), 400)
        XCTAssertEqual(perft(.start, 3), 8902)
        XCTAssertEqual(perft(.start, 4), 197281)
    }

    func testPerftCastlingPinsAndPromotions() {
        let kiwipete = Position(fen: "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1")!
        XCTAssertEqual(perft(kiwipete, 1), 48)
        XCTAssertEqual(perft(kiwipete, 2), 2039)
        XCTAssertEqual(perft(kiwipete, 3), 97862)
        let enPassant = Position(fen: "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1")!
        XCTAssertEqual(perft(enPassant, 1), 14)
        XCTAssertEqual(perft(enPassant, 2), 191)
        XCTAssertEqual(perft(enPassant, 3), 2812)
        XCTAssertEqual(perft(enPassant, 4), 43238)
        let promotions = Position(fen: "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8")!
        XCTAssertEqual(perft(promotions, 1), 44)
        XCTAssertEqual(perft(promotions, 2), 1486)
        XCTAssertEqual(perft(promotions, 3), 62379)
    }

    func testFENRoundTrip() {
        for fen in [Position.startFEN, "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 b - - 3 40"] {
            XCTAssertEqual(Position(fen: fen)?.fen, fen)
        }
        var p = Position.start
        p.apply(p.move(uci: "e2e4")!)
        XCTAssertEqual(p.fen, "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1")
    }

    func testEndings() {
        XCTAssertTrue(Position(fen: "4R1k1/5ppp/8/8/8/8/8/K7 b - - 0 1")!.isCheckmate)
        XCTAssertTrue(Position(fen: "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")!.isStalemate)
        XCTAssertFalse(Position(fen: "4R1k1/5pp1/7p/8/8/8/8/K7 b - - 0 1")!.isCheckmate)
        XCTAssertTrue(Position(fen: "8/8/4k3/8/8/2N5/8/K7 w - - 0 1")!.isInsufficientMaterial)
        XCTAssertFalse(Position(fen: "8/8/4k3/8/8/2R5/8/K7 w - - 0 1")!.isInsufficientMaterial)
    }
}
