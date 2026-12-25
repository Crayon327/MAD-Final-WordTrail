import Foundation
import XCTest
@testable import WordTrail

private func lexicon() throws -> Lexicon {
    let path = Bundle.main.url(forResource: "Words", withExtension: "json")
        ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("WordTrail/Words.json")
    return try Lexicon(data: Data(contentsOf: path))
}
private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let minute: Double = 60
private let day: Double = 86400

final class LexiconTests: XCTestCase {
    func testCuratedCollection() throws {
        let lex = try lexicon()
        XCTAssertEqual(lex.words.count, 120)
        XCTAssertEqual(lex.topics.count, 8)
        for topic in lex.topics { XCTAssertEqual(lex.words.filter { $0.topic == topic }.count, 15) }
        XCTAssertEqual(lex.words.flatMap { [$0.term] + $0.forms }.count, 262)
    }

    func testAllPromptsHideExactlyOneWord() throws {
        for w in try lexicon().words {
            XCTAssertFalse(w.cloze.lowercased().contains(w.term), w.term)
            XCTAssertEqual(w.cloze.components(separatedBy: "________").count, 2)
            XCTAssertTrue(w.accepts("  " + w.term.uppercased() + "\n"))
            XCTAssertFalse(w.accepts(w.term + "x"))
            XCTAssertFalse(w.ipa.isEmpty)
        }
    }

    func testAllFormsRoundTrip() throws {
        let lex = try lexicon()
        for word in lex.words {
            let sentence = ([word.term] + word.forms).joined(separator: ", ")
            XCTAssertEqual(lex.matches(in: sentence), [word])
            for form in word.forms { XCTAssertEqual(lex[form], word) }
        }
    }

    func testOrderBoundariesAndDeduplication() throws {
        let hits = try lexicon().matches(in: "PREURBAN 4urban Urban, urban. Habitats; restored! curricula labour labor.")
        XCTAssertEqual(hits.map(\.term), ["urban", "habitat", "restore", "curriculum", "labour"])
    }

    func testInjectedLemmaOnlyFillsGaps() throws {
        let result = try lexicon().matches(in: "parks greener emissions") { $0 == "greener" ? "renewable" : "none" }
        XCTAssertEqual(result.map(\.term), ["renewable", "emission"])
    }

    func testBuiltInReading() throws {
        XCTAssertEqual(try lexicon().matches(in: Passage.sample.text).map(\.term),
                       ["urban", "biodiversity", "habitat", "ecosystem", "resilient", "mitigate", "encourage"])
    }

    func testRejectAmbiguousIndex() throws {
        let item = try XCTUnwrap(lexicon().words.first)
        XCTAssertThrowsError(try Lexicon(data: JSONEncoder().encode([item,item])))
        XCTAssertThrowsError(try Lexicon(data: Data("[]".utf8)))
    }

    func testSearchByChineseEnglishTopicAndForm() throws {
        let lex = try lexicon()
        XCTAssertEqual(lex.search("栖息地", among: lex.words).first?.term, "habitat")
        XCTAssertEqual(lex.search("HABITATS", among: lex.words).first?.term, "habitat")
        XCTAssertEqual(lex.search("图表写作", among: lex.words).count, 15)
        XCTAssertEqual(lex.search("   ", among: lex.words).count, 120)
    }

    func testBoundsAndUnknownWords() throws {
        let lex = try lexicon()
        XCTAssertTrue(lex.matches(in: String(repeating: " ", count: Passage.maxCharacters) + "urban").isEmpty)
        XCTAssertTrue(lex.matches(in: "123 没有词").isEmpty)
    }
}

final class ScheduleTests: XCTestCase {
    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    func testNewRatingsHaveDistinctDueDates() {
        for (rating, wait) in [(Rating.again, 10 * minute), (.hard, day), (.good, 3 * day)] {
            let m = Memory.schedule(previous: nil, rating: rating, now: t0, calendar: utc)
            XCTAssertEqual(m.due, t0 + wait)
            XCTAssertEqual(m.attempts, 1)
            XCTAssertTrue(m.isValid)
        }
    }
    func testForgottenItemReturnsExactlyWhenDue() throws {
        var book = StudyBook()
        let lex = try lexicon()
        book.grade("urban", .again, at: t0)
        XCTAssertTrue(book.orderedReview(lex: lex, dueBy: t0 + 599).isEmpty)
        XCTAssertEqual(book.orderedReview(lex: lex, dueBy: t0 + 600).first?.term, "urban")
    }
    func testProgressionAndCeiling() {
        var previous: Memory?
        for gap in [3,7,14,30,30] {
            let start = previous?.due ?? t0
            previous = Memory.schedule(previous: previous, rating: .good, now: start, calendar: utc)
            XCTAssertEqual(previous?.due, start + Double(gap) * day)
        }
        XCTAssertEqual(previous?.attempts, 5)
    }
    func testEarlyPracticeNeverPostpones() throws {
        var b = StudyBook()
        b.grade("urban", .good, at: t0)
        let old = try XCTUnwrap(b.records["urban"])
        b.grade("urban", .good, at: t0 + 123)
        XCTAssertEqual(old.due, b.records["urban"]?.due)
        XCTAssertEqual(old.stage, b.records["urban"]?.stage)
        b.grade("urban", .again, at: t0 + 240)
        XCTAssertEqual(b.records["urban"]?.due, t0 + 840)
        XCTAssertEqual(b.records["urban"]?.lapses, 1)
    }
    func testEarlyGoodAfterLapseKeepsReminder() {
        var b = StudyBook()
        b.grade("urban", .again, at: t0)
        b.grade("urban", .good, at: t0 + 10)
        XCTAssertEqual(b.records["urban"]?.due, t0 + 600)
        XCTAssertEqual(b.records["urban"]?.stage, 0)
    }
    func testCalendarBoundaryAndDailyCounters() {
        var b = StudyBook()
        let start = utc.startOfDay(for: t0) + day - 5
        b.grade("restore", .good, at: start, calendar: utc)
        b.grade("restore", .again, at: start + 10, calendar: utc)
        XCTAssertEqual(b.today(start, calendar: utc), 1)
        XCTAssertEqual(b.today(start + 10, calendar: utc), 0)
        XCTAssertEqual(b.reviewsByDay[StudyBook.day(start + 10, calendar: utc)], 1)
    }
    func testDaylightSavingPreservesHour() throws {
        var cal = utc
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let start = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12)))
        let m = Memory.schedule(previous: nil, rating: .hard, now: start, calendar: cal)
        XCTAssertEqual(cal.component(.hour, from: m.due), 12)
        XCTAssertEqual(m.due - 23 * 3600, start)
    }
    func testReviewSortedByDueThenByTerm() throws {
        var b = StudyBook()
        for word in ["emission","urban","access"] { b.grade(word, word == "urban" ? .again : .hard, at: t0) }
        XCTAssertEqual(b.orderedReview(lex: try lexicon()).map(\.term), ["urban","access","emission"])
    }
    func testFilteringAndLearnedExclusion() throws {
        let lex = try lexicon()
        var b = StudyBook()
        b.topic = "自然与环境"
        b.grade("sustainable", .hard, at: t0)
        XCTAssertEqual(b.fresh(lex: lex).count, 14)
        XCTAssertEqual(b.fresh(lex: lex).first?.term, "habitat")
        XCTAssertEqual(b.list(.weak, lex: lex).count, 1)
        b.grade("sustainable", .good, at: t0 + 2 * day)
        XCTAssertTrue(b.list(.weak, lex: lex).isEmpty)
        b.topic = ""
        XCTAssertEqual(b.fresh(lex: lex).count, 119)
    }
    func testLearnEveryCard() throws {
        let lex = try lexicon()
        var b = StudyBook()
        for w in lex.words { b.grade(w.term, .good, at: t0) }
        XCTAssertTrue(b.fresh(lex: lex).isEmpty)
        XCTAssertEqual(b.orderedReview(lex: lex, dueBy: t0 + 4 * day).count, 120)
        XCTAssertTrue(b.valid(for: lex))
    }
    func testStarsAndClipsAreIndependent() throws {
        let lex = try lexicon()
        var b = StudyBook()
        b.toggleStar("urban")
        XCTAssertEqual(b.collect(["urban","habitat","urban"]), 2)
        XCTAssertEqual(b.collect(["urban","access"]), 1)
        XCTAssertEqual(b.clips, ["access","urban","habitat"])
        b.unclip("urban")
        XCTAssertEqual(b.list(.saved, lex: lex).map(\.term), ["urban"])
        b.toggleStar("urban")
        XCTAssertTrue(b.stars.isEmpty)
        XCTAssertTrue(b.records.isEmpty)
    }
    func testInvalidBookIsRejected() throws {
        let lex = try lexicon()
        var b = StudyBook()
        b.goal = 0
        XCTAssertFalse(b.valid(for: lex))
        b.goal = 8
        b.grade("alien", .hard, at: t0)
        XCTAssertFalse(b.valid(for: lex))
    }
    func testArchiveRoundTrip() throws {
        var b = StudyBook()
        b.grade("emission", .good, at: t0)
        b.grade("habitat", .again, at: t0)
        b.toggleStar("urban")
        b.collect(["access"])
        b.cachedPassage = .sample
        XCTAssertEqual(try JSONDecoder().decode(StudyBook.self, from: JSONEncoder().encode(b)), b)
    }
}
