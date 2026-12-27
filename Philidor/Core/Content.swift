import Foundation

// MARK: - Puzzles

/// A position to solve. `solution` alternates the player's moves and the opponent's replies, starting with the player.
public struct Puzzle: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let fen: String
    /// The opponent's move that led to the position ("e7e5"), highlighted on the board.
    public let last: String
    public let solution: [String]
    public let rating: Int
    /// Which unit of the path the puzzle belongs to: "m1", "fork", "end", "exam"…
    public let kind: String
    public let theme: String

    enum CodingKeys: String, CodingKey { case id, fen, last, solution = "sol", rating, kind, theme }

    public var turn: PieceColor { fen.split(separator: " ").dropFirst().first == "b" ? .black : .white }
    /// The N of a "mate in N" puzzle, nil for the others.
    public var mateIn: Int? { kind.hasPrefix("m") ? Int(kind.dropFirst()) : nil }
    public var title: String {
        mateIn.map { "\(turn.name) to play and mate in \($0)" } ?? "\(turn.name) to play and win"
    }
}

// MARK: - Lessons

/// One screen of a lesson: an explanation, a move to find (`accept`) or a question (`options`).
public struct LessonStep: Codable, Hashable, Sendable {
    public let title: String
    public let text: String
    /// Position shown on the board. Without one, the step shows the illustration `img`.
    public let fen: String?
    public let img: String?
    /// A square whose legal moves are drawn (explanations).
    public let show: Square?
    /// A square that glows.
    public let mark: Square?
    /// The move just played, highlighted: two squares.
    public let last: [Square]?
    /// True when the board is seen from Black's side.
    public let flip: Bool?
    public let options: [String]?
    public let answer: Int?
    public let why: String?
    /// The moves that complete the step, as "e2e4".
    public let accept: [String]?
    /// The piece to light up after two wrong tries.
    public let hint: Square?
    public let wrong: String?
    public let right: String?

    public var isMoveTask: Bool { accept != nil }
    public var isQuestion: Bool { options != nil }
}

public struct Lesson: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let steps: [LessonStep]
}

// MARK: - The path

/// A block of puzzles solved in one go: one stop of the path.
public struct PuzzleSet: Identifiable, Hashable, Sendable {
    public static let size = 5

    /// "m1-3": the unit's kind and the block's number.
    public let id: String
    /// The unit's title, for example "Mate in 1".
    public let title: String
    /// Position of the block in its unit, from 1.
    public let number: Int
    /// How many blocks the unit has.
    public let count: Int
    public let puzzles: [Puzzle]
}

/// One stop of the path.
public enum Stop: Identifiable, Hashable, Sendable {
    case lesson(Lesson)
    case practice(PuzzleSet)

    public var id: String {
        switch self {
        case .lesson(let l): return l.id
        case .practice(let s): return s.id
        }
    }
    public var isLesson: Bool { if case .lesson = self { return true } else { return false } }
    public var label: String {
        switch self {
        case .lesson(let l): return "Lesson: \(l.title)"
        case .practice(let s): return "\(s.title), puzzles \(s.number) of \(s.count)"
        }
    }
}

public struct PathUnit: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let text: String
    /// Illustration shown when the unit is finished.
    public let img: String?
    public let puzzleKind: String?
    public let lessons: [Lesson]
    /// The unit's puzzles from easiest to hardest, in blocks of five.
    public let sets: [PuzzleSet]
    /// Lessons first, then the blocks of puzzles.
    public var stops: [Stop] { lessons.map(Stop.lesson) + sets.map(Stop.practice) }
}

public struct World: Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let img: String
    public let text: String
    public let units: [PathUnit]
    public var stops: [Stop] { units.flatMap(\.stops) }
}

/// Everything the app teaches, read once from content.json.
public struct Curriculum: Sendable {
    public let worlds: [World]
    public let puzzles: [Puzzle]

    private struct RawUnit: Codable { let title: String; let text: String; let img: String?; let puzzleKind: String?; let lessons: [Lesson] }
    private struct RawWorld: Codable { let name: String; let img: String; let text: String; let units: [RawUnit] }
    private struct Raw: Codable { let worlds: [RawWorld]; let puzzles: [Puzzle] }

    public init(data: Data) throws {
        let raw = try JSONDecoder().decode(Raw.self, from: data)
        puzzles = raw.puzzles
        let byKind = Dictionary(grouping: raw.puzzles, by: \.kind)
        worlds = raw.worlds.enumerated().map { wi, w in
            World(id: wi, name: w.name, img: w.img, text: w.text, units: w.units.enumerated().map { ui, u in
                let sorted = (u.puzzleKind.flatMap { byKind[$0] } ?? []).sorted { $0.rating < $1.rating }
                let starts = Array(stride(from: 0, to: sorted.count, by: PuzzleSet.size))
                let sets = starts.enumerated().map { n, start in
                    PuzzleSet(id: "\(u.puzzleKind ?? "")-\(n + 1)", title: u.title, number: n + 1, count: starts.count,
                              puzzles: Array(sorted[start..<min(start + PuzzleSet.size, sorted.count)]))
                }
                return PathUnit(id: "\(wi)-\(ui)", title: u.title, text: u.text, img: u.img, puzzleKind: u.puzzleKind, lessons: u.lessons, sets: sets)
            })
        }
    }

    public var puzzleUnits: [PathUnit] { worlds.flatMap(\.units).filter { $0.puzzleKind != nil } }
    public func unit(of puzzle: Puzzle) -> PathUnit? { puzzleUnits.first { $0.puzzleKind == puzzle.kind } }
    public func unit(of set: PuzzleSet) -> PathUnit? { puzzleUnits.first { $0.sets.contains { $0.id == set.id } } }
    public func world(of stop: Stop) -> World? { worlds.first { $0.stops.contains { $0.id == stop.id } } }
    public func puzzle(id: String) -> Puzzle? { puzzles.first { $0.id == id } }
}
