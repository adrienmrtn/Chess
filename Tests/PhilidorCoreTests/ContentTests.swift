import XCTest
@testable import PhilidorCore

final class ContentTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    private static let content = try! Curriculum(data: Data(contentsOf: root.appendingPathComponent("../../Philidor/Resources/content.json")))
    /// Number of legal moves in every position of the content, as counted by the chess.js library when the data was exported.
    private static let counts = try! JSONDecoder().decode([String: Int].self, from: Data(contentsOf: root.appendingPathComponent("legal-move-counts.json")))
    private var content: Curriculum { Self.content }

    func testShape() {
        XCTAssertEqual(content.worlds.map(\.name), ["Learn how to play", "Checkmates", "Tactics", "Openings", "Endgames", "Legendary games", "Master class"])
        XCTAssertEqual(content.puzzles.count, 510)
        XCTAssertEqual(Set(content.puzzles.map(\.id)).count, 510)
        let stops = content.worlds.flatMap(\.stops)
        XCTAssertEqual(stops.count, 51 + 102, "51 lessons and 102 blocks of five puzzles")
        XCTAssertEqual(Set(stops.map(\.id)).count, stops.count, "stop ids must be unique")
        let sets = content.puzzleUnits.flatMap(\.sets)
        XCTAssertTrue(sets.allSatisfy { $0.puzzles.count == PuzzleSet.size })
        XCTAssertEqual(Set(sets.flatMap(\.puzzles).map(\.id)).count, 510, "every puzzle is in exactly one block")
    }

    func testDifficultyRises() {
        // Inside a unit, each block is at least as hard as the one before.
        for unit in content.puzzleUnits {
            let ratings = unit.sets.flatMap(\.puzzles).map(\.rating)
            XCTAssertEqual(ratings, ratings.sorted(), unit.title)
        }
        // From world to world, the average puzzle gets harder.
        let averages = content.worlds.compactMap { world -> Double? in
            let ratings = world.units.flatMap(\.sets).flatMap(\.puzzles).map(\.rating)
            return ratings.isEmpty ? nil : Double(ratings.reduce(0, +)) / Double(ratings.count)
        }
        XCTAssertEqual(averages.count, 6)
        XCTAssertEqual(averages, averages.sorted())
        XCTAssertGreaterThan(averages.last!, averages.first! + 500)
    }

    func testMoveGeneratorAgreesWithReference() {
        XCTAssertGreaterThan(Self.counts.count, 300)
        for (fen, count) in Self.counts {
            guard let p = Position(fen: fen) else { XCTFail("unreadable: \(fen)"); continue }
            XCTAssertEqual(p.legalMoves().count, count, fen)
        }
    }

    func testEveryPuzzleIsSolvable() {
        for puzzle in content.puzzles {
            guard var session = PuzzleSession(puzzle) else { XCTFail("unreadable puzzle \(puzzle.id)"); continue }
            XCTAssertEqual(session.lastMove.count, 2, puzzle.id)
            var outcome = PuzzleSession.Outcome.correct
            while outcome == .correct {
                guard let move = session.position.move(uci: puzzle.solution[session.step]) else { XCTFail("illegal move in \(puzzle.id)"); break }
                outcome = session.play(move)
                if outcome == .correct { XCTAssertNotNil(session.playReply(), puzzle.id) }
            }
            XCTAssertEqual(outcome, .solved, puzzle.id)
            XCTAssertTrue(session.isClean)
            XCTAssertEqual(puzzle.solution.count % 2, 1, "the player makes the last move: \(puzzle.id)")
            if let n = puzzle.mateIn {
                XCTAssertTrue(session.position.isCheckmate, puzzle.id)
                XCTAssertEqual(puzzle.solution.count, 2 * n - 1, puzzle.id)
            }
            XCTAssertNotNil(content.unit(of: puzzle), puzzle.id)
        }
    }

    func testAWrongMoveLeavesThePuzzleUntouched() {
        let puzzle = content.puzzles.first { $0.mateIn == 2 }!
        var session = PuzzleSession(puzzle)!
        let good = session.position.move(uci: puzzle.solution[0])!
        let bad = session.position.legalMoves().first { $0.squares != good.squares && !session.position.applying($0).isCheckmate }!
        let before = session.position.fen
        XCTAssertEqual(session.play(bad), .wrong)
        XCTAssertEqual(session.position.fen, before)
        XCTAssertFalse(session.isClean)
        XCTAssertEqual(session.hint(), good.from)
    }

    func testEveryLessonStepCanBeCompleted() {
        let lessons = content.worlds.flatMap(\.units).flatMap(\.lessons)
        XCTAssertEqual(lessons.count, 51)
        for lesson in lessons {
            XCTAssertFalse(lesson.steps.isEmpty, lesson.id)
            for (i, step) in lesson.steps.enumerated() {
                let at = "\(lesson.id) step \(i + 1)"
                XCTAssertTrue(step.fen != nil || step.img != nil, at)
                let position = step.fen.flatMap(Position.init(fen:))
                if step.fen != nil { XCTAssertNotNil(position, at) }
                if let accept = step.accept {
                    XCTAssertFalse(accept.isEmpty, at)
                    for uci in accept { XCTAssertNotNil(position?.move(uci: uci), "\(at): \(uci)") }
                    if let hint = step.hint { XCTAssertTrue(accept.contains { $0.hasPrefix(hint.name) }, at) }
                }
                if let show = step.show { XCTAssertFalse(position?.legalMoves(from: show).isEmpty ?? true, at) }
                if let options = step.options {
                    XCTAssertTrue(options.indices.contains(step.answer ?? -1), at)
                    XCTAssertNotNil(step.why, at)
                }
                XCTAssertFalse(step.isMoveTask && step.isQuestion, at)
            }
        }
    }
}

final class ProgressTests: XCTestCase {
    private let content = try! Curriculum(data: Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Philidor/Resources/content.json")))

    func testHeartsComeBackEveryTwentyMinutes() {
        var p = Progress()
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        p.loseHeart(now: t0); p.loseHeart(now: t0.addingTimeInterval(60))
        XCTAssertEqual(p.hearts, 3)
        XCTAssertEqual(p.nextHeart(now: t0.addingTimeInterval(60))!, 19 * 60, accuracy: 1)
        p.refreshHearts(now: t0.addingTimeInterval(21 * 60))
        XCTAssertEqual(p.hearts, 4)
        XCTAssertEqual(p.nextHeart(now: t0.addingTimeInterval(21 * 60))!, 19 * 60, accuracy: 1)
        p.refreshHearts(now: t0.addingTimeInterval(10 * 3600))
        XCTAssertEqual(p.hearts, 5)
        XCTAssertNil(p.nextHeart(now: t0.addingTimeInterval(10 * 3600)))
        let t1 = t0.addingTimeInterval(11 * 3600)
        for _ in 0..<9 { p.loseHeart(now: t1) }
        XCTAssertEqual(p.hearts, 0)
        p.refreshHearts(now: t1.addingTimeInterval(19 * 60))
        XCTAssertEqual(p.hearts, 0, "still waiting")
        p.refreshHearts(now: t1.addingTimeInterval(20 * 60))
        XCTAssertEqual(p.hearts, 1)
    }

    func testRating() {
        let puzzle = content.puzzles[0]
        var clean = Progress()
        XCTAssertGreaterThan(clean.recordSolved(puzzle, clean: true), 0)
        XCTAssertEqual(clean.recordSolved(puzzle, clean: true), 0, "points only once")
        var sloppy = Progress()
        XCTAssertGreaterThan(sloppy.recordWrongMove(on: puzzle), 0)
        XCTAssertEqual(sloppy.recordWrongMove(on: puzzle), 0, "only the first mistake costs points")
        XCTAssertEqual(sloppy.recordSolved(puzzle, clean: false), 0)
        XCTAssertTrue(sloppy.solved.contains(puzzle.id))
        XCTAssertLessThan(sloppy.rating, 1000)
    }

    func testStreak() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        func day(_ back: Int) -> Date { cal.date(byAdding: .day, value: -back, to: today)! }
        var p = Progress()
        XCTAssertEqual(p.streak(today: today, calendar: cal), 0)
        p.markDay(day(1), calendar: cal); p.markDay(day(2), calendar: cal); p.markDay(day(4), calendar: cal)
        XCTAssertEqual(p.streak(today: today, calendar: cal), 2, "yesterday still counts until today ends")
        p.markDay(today, calendar: cal)
        XCTAssertEqual(p.streak(today: today, calendar: cal), 3)
    }

    func testOldSavesStillLoad() throws {
        let p = try JSONDecoder().decode(Progress.self, from: Data(#"{"rating":1234}"#.utf8))
        XCTAssertEqual(p.rating, 1234)
        XCTAssertEqual(p.hearts, 5)
        XCTAssertEqual(try JSONDecoder().decode(Progress.self, from: JSONEncoder().encode(p)), p)
    }

    func testPath() {
        var p = Progress()
        let w1 = content.worlds[0].stops, w2 = content.worlds[1].stops
        var s = content.status(for: p)
        XCTAssertEqual(s.start, w1[0].id)
        XCTAssertEqual(s.state(of: w1[1]), .locked)
        XCTAssertEqual(s.state(of: w2[0]), .locked)
        XCTAssertFalse(s.laterWorldsOpen)

        p.skippedWorld1 = true
        s = content.status(for: p)
        XCTAssertEqual(s.state(of: w1[0]), .open)
        XCTAssertEqual(s.start, w2[0].id, "the lesson that opens Mate in 1")
        XCTAssertEqual(s.state(of: w2[1]), .locked)

        XCTAssertEqual(s.states.values.filter { $0 == .now }.count, 6, "one next stop in each later world")

        // A player who already finished a block of a unit is not sent back to its opening lesson.
        guard case .practice(let first) = w2[1] else { return XCTFail("expected a block of puzzles after the lesson") }
        XCTAssertEqual(first.id, "m1-1")
        p.sets.insert(first.id)
        s = content.status(for: p)
        XCTAssertEqual(s.state(of: w2[0]), .open)
        XCTAssertEqual(s.state(of: w2[1]), .done)
        XCTAssertEqual(s.start, w2[2].id)

        var q = Progress()
        w1.forEach { q.lessons.insert($0.id) }
        XCTAssertTrue(content.status(for: q).laterWorldsOpen)
    }
}

final class GameTests: XCTestCase {
    func testBotPlaysLegalMovesAndFindsMate() {
        var rng = SystemRandomNumberGenerator()
        let mateInOne = Position(fen: "6k1/5ppp/8/8/8/8/8/K3R3 w - - 0 1")!
        for level in 1...2 {
            XCTAssertEqual(Bot.bestMove(in: mateInOne, level: level, using: &rng)?.uci, "e1e8")
        }
        let hanging = Position(fen: "4k3/8/8/3q4/8/8/8/3RK3 w - - 0 1")!
        XCTAssertEqual(Bot.bestMove(in: hanging, level: 2, using: &rng)?.uci, "d1d5")
        XCTAssertNil(Bot.bestMove(in: Position(fen: "4R1k1/5ppp/8/8/8/8/8/K7 b - - 0 1")!, level: 2, using: &rng))
    }

    func testAFullGameBetweenBotsEnds() {
        var game = Game(), rng = SystemRandomNumberGenerator()
        var plies = 0
        while game.result == nil, plies < 400 {
            guard let move = Bot.bestMove(in: game.position, level: plies % 2, using: &rng) else { break }
            XCTAssertTrue(game.position.legalMoves().contains(move))
            game.play(move); plies += 1
        }
        XCTAssertTrue(game.result != nil || plies == 400)
    }

    func testRepetitionUndoAndResignation() {
        var game = Game()
        for uci in ["g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1", "f6g8"] { game.play(game.position.move(uci: uci)!) }
        XCTAssertEqual(game.result, .repetition)
        game.undo(2)
        XCTAssertNil(game.result)
        XCTAssertEqual(game.moves.count, 6)
        game.resign(.white)
        XCTAssertEqual(game.result?.winner, .black)
        var mate = Game()
        for uci in ["f2f3", "e7e5", "g2g4", "d8h4"] { mate.play(mate.position.move(uci: uci)!) }
        XCTAssertEqual(mate.result, .checkmate(winner: .black))
    }
}
