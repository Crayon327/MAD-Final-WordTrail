import Foundation

struct Word: Codable, Equatable, Sendable, Identifiable {
    let term: String
    let topic: String
    let pos: String
    let ipa: String
    let meaning: String
    let phrase: String
    let example: String
    let translation: String
    let forms: [String]
    var id: String { term }

    var cloze: String {
        example.replacingOccurrences(of: "\\b" + NSRegularExpression.escapedPattern(for: term) + "\\b",
                                     with: "________", options: [.caseInsensitive, .regularExpression])
    }

    func accepts(_ answer: String) -> Bool {
        answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == term
    }
}

enum WordTrailError: Error, Equatable, Sendable {
    case invalidCatalog, invalidArchive, invalidPassage, invalidAddress, unavailable, oversized
}

struct Lexicon: Sendable {
    let words: [Word]
    let topics: [String]
    private let bySpelling: [String: Word]
    private let terms: Set<String>

    init(data: Data) throws {
        let list = try JSONDecoder().decode([Word].self, from: data)
        guard !list.isEmpty else { throw WordTrailError.invalidCatalog }
        var index = [String: Word]()
        var order = [String]()
        for entry in list {
            guard ![entry.topic, entry.pos, entry.ipa, entry.meaning, entry.phrase, entry.translation]
                .contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
                  entry.example != entry.cloze else { throw WordTrailError.invalidCatalog }
            if !order.contains(entry.topic) { order.append(entry.topic) }
            for key in [entry.term] + entry.forms {
                guard !key.isEmpty, key.allSatisfy({ $0.isASCII && $0.isLowercase && $0.isLetter }),
                      index[key] == nil else { throw WordTrailError.invalidCatalog }
                index[key] = entry
            }
        }
        words = list
        bySpelling = index
        topics = order
        terms = Set(list.map(\.term))
    }

    func contains(_ id: String) -> Bool { terms.contains(id) }
    subscript(_ spelling: String) -> Word? { bySpelling[spelling.lowercased()] }

    /// Preserve passage order and original word boundaries. Never use substring matches.
    func matches(in text: String, lemma: ((String) -> String?)? = nil) -> [Word] {
        var seen = Set<String>()
        var result = [Word]()
        let passage = String(text.prefix(Passage.maxCharacters))
        for token in passage.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            let key = String(token)
            guard token.count >= 3, token.count <= 40, token.allSatisfy({ $0.isASCII && $0.isLetter }) else { continue }
            if let word = self[key] ?? lemma?(key).flatMap({ self[$0] }),
               seen.insert(word.term).inserted { result.append(word) }
        }
        return result
    }

    func search(_ query: String, among list: [Word]) -> [Word] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return list }
        return list.filter {
            $0.term.contains(q) || $0.meaning.contains(q) || $0.phrase.lowercased().contains(q)
                || $0.forms.contains(q) || $0.topic.contains(q)
        }
    }
}

struct Passage: Codable, Equatable, Sendable {
    static let maxCharacters = 6_000
    static let sample = Passage(
        title: "Green corridors",
        text: """
        Urban parks can protect biodiversity. A narrow path of trees can link habitats and make the ecosystem more resilient. Planners also use these corridors to mitigate summer heat and encourage residents to walk.
        """
    )
    let title: String
    let text: String
    var isValid: Bool {
        (1...72).contains(title.trimmingCharacters(in: .whitespacesAndNewlines).count)
            && title.count <= 72 && text.count <= Self.maxCharacters
            && text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 20
            && !title.contains(where: { $0.isNewline })
            && !text.contains("\u{0}") && !title.contains("\u{0}")
    }
    static func decode(_ data: Data) throws -> Passage {
        guard data.count <= 32_768 else { throw WordTrailError.oversized }
        guard let value = try? JSONDecoder().decode(Self.self, from: data), value.isValid
        else { throw WordTrailError.invalidPassage }
        return value
    }
}
