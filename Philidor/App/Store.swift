import SwiftUI
import Observation

/// A full-screen activity opened on top of the tabs.
enum Activity: Identifiable {
    /// `practice` replays a solved puzzle to earn a heart back: it costs no heart and no rating.
    case puzzle(Puzzle, practice: Bool)
    case lesson(Lesson)
    case game(GameSetup)
    case rush

    var id: String {
        switch self {
        case .puzzle(let p, let practice): return "puzzle-\(p.id)-\(practice)"
        case .lesson(let l): return "lesson-\(l.id)"
        case .game(let s): return "game-\(s.id)"
        case .rush: return "rush"
        }
    }
}

struct GameSetup: Identifiable {
    enum Mode: Equatable { case computer(level: Int, playerColor: PieceColor), twoPlayers }
    let id = UUID()
    let mode: Mode
}

/// A bottom sheet shown over the tabs.
enum Notice: Identifiable {
    case hearts
    case skipWorld1
    case unitComplete(PathUnit)
    case worldComplete(World)
    case computerSetup

    var id: String {
        switch self {
        case .hearts: return "hearts"
        case .skipWorld1: return "skip"
        case .unitComplete(let u): return "unit-\(u.id)"
        case .worldComplete(let w): return "world-\(w.id)"
        case .computerSetup: return "computer"
        }
    }
}

/// The app's state: the content, the player's progress (saved on every change), and what is on screen.
@MainActor
@Observable
final class Store {
    let content: Curriculum
    var progress: Progress { didSet { save() } }
    var activity: Activity?
    var notice: Notice?
    /// The stop the path should scroll to and pop, after it was just finished.
    var justFinished: String?

    private static let key = "philidor.progress.v1"

    init() {
        guard let url = Bundle.main.url(forResource: "content", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let content = try? Curriculum(data: data) else {
            fatalError("content.json is missing from the app bundle or cannot be read")
        }
        self.content = content
        var saved = UserDefaults.standard.data(forKey: Store.key).flatMap { try? JSONDecoder().decode(Progress.self, from: $0) } ?? Progress()
        saved.refreshHearts()
        progress = saved
    }

    private func save() {
        if let data = try? JSONEncoder().encode(progress) { UserDefaults.standard.set(data, forKey: Store.key) }
    }

    var status: PathStatus { content.status(for: progress) }
    var streak: Int { progress.streak() }

    /// The puzzle of the day: the same for everyone on a given date.
    var dailyPuzzle: Puzzle {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        return content.puzzles[day % content.puzzles.count]
    }

    // MARK: Opening stops

    func open(_ stop: Stop) {
        switch stop {
        case .lesson(let lesson): activity = .lesson(lesson)
        case .puzzle(let puzzle): open(puzzle)
        }
    }

    /// A puzzle never solved needs at least one heart.
    func open(_ puzzle: Puzzle) {
        progress.refreshHearts()
        if !progress.solved.contains(puzzle.id) && progress.hearts == 0 { notice = .hearts }
        else { activity = .puzzle(puzzle, practice: false) }
    }

    /// Replays a solved puzzle (or the easiest one, if none is solved yet) to earn a heart.
    func practice() {
        let solved = content.puzzles.filter { progress.solved.contains($0.id) }
        guard let puzzle = solved.randomElement() ?? content.puzzles.min(by: { $0.rating < $1.rating }) else { return }
        activity = .puzzle(puzzle, practice: true)
    }

    // MARK: Finishing stops

    /// Closes the current activity, then shows `notice` once the screen has gone.
    func close(then notice: Notice? = nil) {
        activity = nil
        guard let notice else { return }
        after(0.45) { self.notice = notice }
    }

    func finish(_ lesson: Lesson) {
        let fresh = !progress.lessons.contains(lesson.id)
        progress.lessons.insert(lesson.id)
        progress.markDay()
        if fresh { justFinished = lesson.id }
        let world = content.world(of: .lesson(lesson))
        close(then: fresh ? world.flatMap { $0.stops.allSatisfy(progress.isDone) ? .worldComplete($0) : nil } : nil)
    }

    /// Called when the player leaves a puzzle. `wasSolved` is its state when it was opened.
    func leave(_ puzzle: Puzzle, wasSolved: Bool) {
        let fresh = !wasSolved && progress.solved.contains(puzzle.id)
        if fresh { justFinished = puzzle.id }
        var notice: Notice?
        if fresh, let world = content.world(of: .puzzle(puzzle)), world.stops.allSatisfy(progress.isDone) { notice = .worldComplete(world) }
        else if fresh, let unit = content.unit(of: puzzle), unit.stops.allSatisfy(progress.isDone) { notice = .unitComplete(unit) }
        close(then: notice)
    }
}
