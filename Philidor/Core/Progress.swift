import Foundation

/// Everything the app remembers about the player. Saved as JSON on the device.
public struct Progress: Codable, Equatable, Sendable {
    public static let maxHearts = 5
    /// One heart comes back every 20 minutes.
    public static let heartRefill: TimeInterval = 20 * 60

    /// Blocks of puzzles finished on the path.
    public var sets: Set<String> = []
    /// Every puzzle solved at least once.
    public var solved: Set<String> = []
    /// Puzzles on which the first try was wrong: they no longer earn rating points.
    public var failed: Set<String> = []
    public var lessons: Set<String> = []
    public var saved: Set<String> = []
    public var rating = 1000
    /// Days with at least one stop finished, as "2026-01-31".
    public var days: Set<String> = []
    public var wins = 0
    public var draws = 0
    public var losses = 0
    public var rushBest = 0
    public var hearts = Progress.maxHearts
    /// When the current 20-minute refill started. Only meaningful below the maximum.
    public var heartsSince = Date(timeIntervalSince1970: 0)
    public var skippedWorld1 = false
    public var botLevel = 0

    public init() {}

    // Fields added later get their default value when an older save is read.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sets = try c.decodeIfPresent(Set<String>.self, forKey: .sets) ?? []
        solved = try c.decodeIfPresent(Set<String>.self, forKey: .solved) ?? []
        failed = try c.decodeIfPresent(Set<String>.self, forKey: .failed) ?? []
        lessons = try c.decodeIfPresent(Set<String>.self, forKey: .lessons) ?? []
        saved = try c.decodeIfPresent(Set<String>.self, forKey: .saved) ?? []
        rating = try c.decodeIfPresent(Int.self, forKey: .rating) ?? 1000
        days = try c.decodeIfPresent(Set<String>.self, forKey: .days) ?? []
        wins = try c.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        draws = try c.decodeIfPresent(Int.self, forKey: .draws) ?? 0
        losses = try c.decodeIfPresent(Int.self, forKey: .losses) ?? 0
        rushBest = try c.decodeIfPresent(Int.self, forKey: .rushBest) ?? 0
        hearts = try c.decodeIfPresent(Int.self, forKey: .hearts) ?? Progress.maxHearts
        heartsSince = try c.decodeIfPresent(Date.self, forKey: .heartsSince) ?? Date(timeIntervalSince1970: 0)
        skippedWorld1 = try c.decodeIfPresent(Bool.self, forKey: .skippedWorld1) ?? false
        botLevel = try c.decodeIfPresent(Int.self, forKey: .botLevel) ?? 0
    }

    public func isDone(_ stop: Stop) -> Bool {
        switch stop {
        case .lesson(let l): return lessons.contains(l.id)
        case .practice(let s): return sets.contains(s.id)
        }
    }

    // MARK: Hearts

    /// Adds the hearts earned by waiting since the last refill.
    public mutating func refreshHearts(now: Date = Date()) {
        guard hearts < Progress.maxHearts else { return }
        let back = Int(now.timeIntervalSince(heartsSince) / Progress.heartRefill)
        guard back > 0 else { return }
        hearts = min(Progress.maxHearts, hearts + back)
        heartsSince = heartsSince.addingTimeInterval(Double(back) * Progress.heartRefill)
    }

    public mutating func loseHeart(now: Date = Date()) {
        refreshHearts(now: now)
        if hearts >= Progress.maxHearts { heartsSince = now }
        hearts = max(0, hearts - 1)
    }

    /// Seconds until the next heart, nil when the hearts are full.
    public func nextHeart(now: Date = Date()) -> TimeInterval? {
        guard hearts < Progress.maxHearts else { return nil }
        return max(0, Progress.heartRefill - now.timeIntervalSince(heartsSince).truncatingRemainder(dividingBy: Progress.heartRefill))
    }

    // MARK: Rating

    /// Chance of solving a puzzle of this rating, between 0 and 1 (Elo formula).
    private func expected(against puzzleRating: Int) -> Double {
        1 / (1 + pow(10, Double(puzzleRating - rating) / 400))
    }

    /// A wrong move on a puzzle. The first one on a puzzle never solved costs rating points; returns how many.
    @discardableResult
    public mutating func recordWrongMove(on puzzle: Puzzle) -> Int {
        guard !solved.contains(puzzle.id), !failed.contains(puzzle.id) else { return 0 }
        failed.insert(puzzle.id)
        let before = rating
        rating = max(400, rating - Int((24 * expected(against: puzzle.rating)).rounded()))
        return before - rating
    }

    /// A puzzle solved by the player. Points are earned only the first time, without any mistake or help. Returns the points earned.
    @discardableResult
    public mutating func recordSolved(_ puzzle: Puzzle, clean: Bool, on day: Date = Date(), calendar: Calendar = .current) -> Int {
        guard !solved.contains(puzzle.id) else { return 0 }
        var gain = 0
        if clean && !failed.contains(puzzle.id) {
            gain = max(1, Int((24 * (1 - expected(against: puzzle.rating))).rounded()))
            rating += gain
        }
        solved.insert(puzzle.id)
        markDay(day, calendar: calendar)
        return gain
    }

    // MARK: Streak

    public static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public mutating func markDay(_ date: Date = Date(), calendar: Calendar = .current) {
        days.insert(Progress.dayKey(date, calendar: calendar))
    }

    /// Consecutive active days ending today, or yesterday if nothing was done yet today.
    public func streak(today: Date = Date(), calendar: Calendar = .current) -> Int {
        var day = today
        if !days.contains(Progress.dayKey(day, calendar: calendar)) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        var count = 0
        while days.contains(Progress.dayKey(day, calendar: calendar)) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}

// MARK: - Where the player stands on the path

public enum StopState: Sendable { case done, now, open, locked }

public struct PathStatus: Sendable {
    public let states: [String: StopState]
    /// The stop that carries the START bubble: the first "now" stop from the top.
    public let start: String?
    /// False until World 1 is finished or skipped: the later worlds are closed.
    public let laterWorldsOpen: Bool

    public func state(of stop: Stop) -> StopState { states[stop.id] ?? .locked }
}

extension Curriculum {
    /// World 1 goes first and can be skipped. Once it is finished or skipped, each later world advances on its own.
    /// The lesson that opens a puzzle unit never holds back a player who has already finished a block of that unit.
    public func status(for progress: Progress) -> PathStatus {
        guard let first = worlds.first else { return PathStatus(states: [:], start: nil, laterWorldsOpen: false) }
        let open = progress.skippedWorld1 || first.stops.allSatisfy(progress.isDone)
        var states: [String: StopState] = [:]
        var start: String?
        for world in worlds {
            var optional: Set<String> = []
            for unit in world.units where unit.sets.contains(where: { progress.sets.contains($0.id) }) {
                optional.formUnion(unit.lessons.map(\.id))
            }
            let next: Stop?
            if world.id == 0 { next = open ? nil : world.stops.first { !progress.isDone($0) } }
            else { next = open ? world.stops.first { !progress.isDone($0) && !optional.contains($0.id) } : nil }
            for stop in world.stops {
                let state: StopState
                if progress.isDone(stop) { state = .done }
                else if stop.id == next?.id { state = .now }
                else if world.id == 0 ? progress.skippedWorld1 : open && optional.contains(stop.id) { state = .open }
                else { state = .locked }
                states[stop.id] = state
                if state == .now && start == nil { start = stop.id }
            }
        }
        return PathStatus(states: states, start: start, laterWorldsOpen: open)
    }
}
