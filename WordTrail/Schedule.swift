import Foundation

enum Rating: Int, Codable, Sendable, CaseIterable, Identifiable {
    case again, hard, good
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .again: "忘了"
        case .hard: "模糊"
        case .good: "记住了"
        }
    }
}

struct Memory: Codable, Equatable, Sendable {
    // Stage 0 means a short relearning interval, stages 1…5 are calendar days.
    static let days = [0, 1, 3, 7, 14, 30]
    let first: Date
    let last: Date
    let due: Date
    let stage: Int
    let attempts: Int
    let lapses: Int
    let rating: Rating

    static func schedule(previous: Self?, rating: Rating, now: Date, calendar: Calendar = .current) -> Self {
        let oldStage = previous?.stage ?? 0
        let proposed: Int
        switch rating {
        case .again: proposed = 0
        case .hard: proposed = 1
        case .good: proposed = min(max(2, oldStage + 1), days.count - 1)
        }
        var stage = proposed
        var due = proposed == 0 ? now.addingTimeInterval(600)
            : calendar.date(byAdding: .day, value: days[proposed], to: now)
                ?? now.addingTimeInterval(Double(days[proposed]) * 86400)
        // Early practice may shorten an interval, but never pushes an existing review back.
        if let previous, previous.due > now, previous.due <= due {
            due = previous.due
            stage = min(proposed, previous.stage)
        }
        return Self(first: min(previous?.first ?? now, now), last: now, due: due, stage: stage,
                    attempts: (previous?.attempts ?? 0) + 1,
                    lapses: (previous?.lapses ?? 0) + (rating == .again ? 1 : 0), rating: rating)
    }

    var isValid: Bool {
        (1...10_000_000).contains(attempts) && (0...attempts).contains(lapses)
            && Self.days.indices.contains(stage) && first <= last && last < due
            && due.timeIntervalSince(last) <= 32 * 86400
    }
}

enum Shelf: String, CaseIterable, Identifiable, Sendable {
    case all = "全部", studied = "已学", saved = "收藏", clips = "摘词", weak = "需巩固"
    var id: String { rawValue }
}

struct StudyBook: Codable, Equatable, Sendable {
    static let goals = [5, 8, 12, 20]
    private(set) var schema = 1
    var goal = 8
    var topic = ""
    private(set) var records = [String: Memory]()
    private(set) var stars = Set<String>()
    private(set) var clips = [String]()
    private(set) var reviewsByDay = [String: Int]()
    var cachedPassage: Passage?

    func valid(for lex: Lexicon) -> Bool {
        schema == 1 && Self.goals.contains(goal) && (topic.isEmpty || lex.topics.contains(topic))
            && records.allSatisfy { lex.contains($0.key) && $0.value.isValid }
            && stars.allSatisfy(lex.contains) && clips.allSatisfy(lex.contains)
            && Set(clips).count == clips.count && (cachedPassage?.isValid ?? true)
            && reviewsByDay.values.allSatisfy { (0...10_000_000).contains($0) }
    }

    static func day(_ now: Date, calendar: Calendar = .current) -> String {
        let part = calendar.dateComponents([.year,.month,.day], from: now)
        return "\(part.year ?? 0)-\(part.month ?? 0)-\(part.day ?? 0)"
    }

    func today(_ date: Date, calendar: Calendar = .current) -> Int {
        records.values.filter { calendar.isDate($0.first, inSameDayAs: date) }.count
    }

    mutating func grade(_ term: String, _ rating: Rating, at now: Date, calendar: Calendar = .current) {
        let previous = records[term]
        if previous != nil { reviewsByDay[Self.day(now, calendar: calendar), default: 0] += 1 }
        records[term] = Memory.schedule(previous: previous, rating: rating, now: now, calendar: calendar)
    }

    mutating func toggleStar(_ term: String) {
        if !stars.insert(term).inserted { stars.remove(term) }
    }

    @discardableResult
    mutating func collect(_ terms: [String]) -> Int {
        var seen = Set(clips)
        let added = terms.filter { seen.insert($0).inserted }
        clips.insert(contentsOf: added, at: 0)
        return added.count
    }

    mutating func unclip(_ term: String) { clips.removeAll { $0 == term } }

    func list(_ shelf: Shelf, lex: Lexicon) -> [Word] {
        switch shelf {
        case .all: lex.words
        case .studied: lex.words.filter { records[$0.term] != nil }
        case .saved: lex.words.filter { stars.contains($0.term) }
        case .clips: clips.compactMap { lex[$0] }
        case .weak: lex.words.filter { word in
            guard let record = records[word.term] else { return false }
            return record.rating != .good || record.stage == 0
        }
        }
    }

    func fresh(lex: Lexicon) -> [Word] {
        lex.words.filter { (topic.isEmpty || $0.topic == topic) && records[$0.term] == nil }
    }

    func orderedReview(lex: Lexicon, dueBy cutoff: Date? = nil) -> [Word] {
        records.compactMap { key, value -> (Word, Date)? in
            guard let word = lex[key], cutoff.map({ value.due <= $0 }) ?? true else { return nil }
            return (word, value.due)
        }.sorted { a, b in a.1 == b.1 ? a.0.term < b.0.term : a.1 < b.1 }.map(\.0)
    }
}
