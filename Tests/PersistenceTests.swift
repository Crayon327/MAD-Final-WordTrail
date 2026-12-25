import Foundation
import XCTest
@testable import WordTrail

final class PersistenceTests: XCTestCase, @unchecked Sendable {
    private static func catalog() throws -> Lexicon {
        let url = Bundle.main.url(forResource: "Words", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("WordTrail/Words.json")
        return try Lexicon(data: Data(contentsOf: url))
    }
    @MainActor private static func withStore(_ check: @MainActor (StudyStore, URL) throws -> Void) throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        let file = temp.appendingPathComponent("Progress.json")
        try check(StudyStore(lex: catalog(), file: file), file)
    }
    func testSaveAndReopen() async throws {
        try await Self.withStore { store, file in
            XCTAssertTrue(store.update { $0.grade("urban", .good, at: Date()) })
            XCTAssertTrue(store.update { $0.toggleStar("urban") })
            let reopened = StudyStore(lex: store.lex, file: file)
            XCTAssertEqual(reopened.book, store.book)
            XCTAssertFalse(reopened.readOnly)
        }
    }
    func testCorruptFileCannotBeOverwritten() async throws {
        try await Self.withStore { store, file in
            XCTAssertTrue(store.update { $0.goal = 12 })
            let data = Data("broken".utf8)
            try data.write(to: file)
            let reopened = StudyStore(lex: store.lex, file: file)
            XCTAssertTrue(reopened.readOnly)
            XCTAssertFalse(reopened.update { $0.goal = 20 })
            XCTAssertEqual(try Data(contentsOf: file), data)
        }
    }
    func testRejectInvalidMutation() async throws {
        try await Self.withStore { store, file in
            XCTAssertFalse(store.update { $0.goal = 1200 })
            XCTAssertEqual(store.book.goal, 8)
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }
    func testWriteFailureKeepsLastBook() async throws {
        try await Self.withStore { store, file in
            try Data("conflicting file".utf8).write(to: file.deletingLastPathComponent())
            XCTAssertFalse(store.update { $0.toggleStar("urban") })
            XCTAssertTrue(store.book.stars.isEmpty)
            XCTAssertNotNil(store.failure)
        }
    }
    func testBadReadingDoesNotReplaceCache() async throws {
        try await Self.withStore { store, file in
            XCTAssertTrue(store.savePassage(.sample))
            XCTAssertFalse(store.savePassage(Passage(title: "Invalid", text: "This text has no words in the collection.")))
            XCTAssertEqual(StudyStore(lex: store.lex, file: file).book.cachedPassage, .sample)
        }
    }
}

final class PassageTests: XCTestCase, @unchecked Sendable {
    func testAddressPolicy() {
        XCTAssertNotNil(PassageClient.endpoint(PassageClient.demo))
        XCTAssertNotNil(PassageClient.endpoint("https://example.org/reading.json"))
        for input in ["http://example.org", "file:///reading.json", "https://user@school.invalid",
                      "http://127.0.0.1.somewhere.invalid", "https://example.org/?q=abc", "data:text/plain,test"] {
            XCTAssertNil(PassageClient.endpoint(input))
        }
    }
    func testSmallValidPayload() throws {
        XCTAssertEqual(try Passage.decode(JSONEncoder().encode(Passage.sample)), .sample)
    }
    func testRejectBadPayload() throws {
        XCTAssertThrowsError(try Passage.decode(Data("{}".utf8)))
        XCTAssertThrowsError(try Passage.decode(Data(repeating: 65, count: 32_769)))
        for packet in [Passage(title: "  ", text: Passage.sample.text), Passage(title: "a\nb", text: Passage.sample.text),
                       Passage(title: "A", text: String(repeating: "a", count: 6001)), Passage(title: "A", text: "short")] {
            XCTAssertThrowsError(try Passage.decode(JSONEncoder().encode(packet)))
        }
    }
    func testLiveReadingService() async throws {
        guard let endpoint = ProcessInfo.processInfo.environment["WORDTRAIL_TEST_SERVER"] else {
            throw XCTSkip("Run python3 Checks/verify.py for the isolated loopback service test.")
        }
        let client = PassageClient()
        let packet = try await client.download(from: endpoint)
        XCTAssertEqual(packet.title, "The morning journey")
        XCTAssertTrue(packet.text.contains("commute"))
        do {
            _ = try await client.download(from: endpoint + ".unknown")
            XCTFail("404 should be rejected")
        } catch { XCTAssertEqual(error as? WordTrailError, .unavailable) }
    }
}
