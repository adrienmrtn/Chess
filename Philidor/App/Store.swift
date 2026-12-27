import SwiftUI
import Observation

/// A full-screen activity opened on top of the tabs.
enum Activity: Identifiable {
    /// A block of puzzles from the path.
    case practice(PuzzleSet)
    /// One puzzle on its own: the puzzle of the day, or a saved one.
    case puzzle(Puzzle)
    case lesson(Lesson)
    case game(GameSetup)
    case rush

    var id: String {
        switch self {
        case .practice(let s): return "set-\(s.id)"
        case .puzzle(let p): return "puzzle-\(p.id)"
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
    /// The stop that was just finished: the path still draws it unfinished, then plays its animation and clears this.
    var justFinished: String?
    /// A sheet to show once the path has played that animation.
    var noticeAfterReveal: Notice?
    /// Counts the hearts lost, so the screens can play the animation.
    private(set) var heartLosses = 0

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

    // MARK: Hearts

    /// Every stop of the path and every single puzzle needs at least one heart. Without one, the paywall opens instead.
    private func hasHeart() -> Bool {
        progress.refreshHearts()
        if progress.hearts == 0 { notice = .hearts }
        return progress.hearts > 0
    }

    /// A mistake: one heart less. Returns how many are left.
    @discardableResult
    func loseHeart() -> Int {
        progress.loseHeart()
        heartLosses += 1
        Haptics.error()
        return progress.hearts
    }

    /// The last heart is gone: leave the activity and show the paywall.
    func outOfHearts() {
        activity = nil
        after(0.45) { self.notice = .hearts }
    }

    // MARK: Opening stops

    func open(_ stop: Stop) {
        guard hasHeart() else { return }
        switch stop {
        case .lesson(let lesson): activity = .lesson(lesson)
        case .practice(let set): activity = .practice(set)
        }
    }

    func open(_ puzzle: Puzzle) {
        guard hasHeart() else { return }
        activity = .puzzle(puzzle)
    }

    // MARK: Finishing stops

    func close() { activity = nil }

    func finish(_ lesson: Lesson) {
        let fresh = !progress.lessons.contains(lesson.id)
        progress.lessons.insert(lesson.id)
        progress.markDay()
        if fresh { finished(.lesson(lesson), unit: nil) }
        close()
    }

    func finish(_ set: PuzzleSet) {
        let fresh = !progress.sets.contains(set.id)
        progress.sets.insert(set.id)
        progress.markDay()
        if fresh { finished(.practice(set), unit: content.unit(of: set)) }
        close()
    }

    /// A stop done for the first time: the path will celebrate it, then say so if a unit or a world is complete.
    private func finished(_ stop: Stop, unit: PathUnit?) {
        justFinished = stop.id
        if let world = content.world(of: stop), world.stops.allSatisfy(progress.isDone) { noticeAfterReveal = .worldComplete(world) }
        else if let unit, unit.stops.allSatisfy(progress.isDone) { noticeAfterReveal = .unitComplete(unit) }
    }
}
