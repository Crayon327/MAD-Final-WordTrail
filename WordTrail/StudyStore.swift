import Foundation
import Observation

/// A single writer owns the small book. The visible version only advances after
/// the atomic write succeeds. Unknown or damaged files are never overwritten.
@MainActor @Observable final class StudyStore {
    let lex: Lexicon
    private(set) var book = StudyBook()
    private(set) var readOnly = false
    private let file: URL
    var failure: String?

    init(lex: Lexicon, file: URL) {
        self.lex = lex
        self.file = file
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            let data = try Data(contentsOf: file)
            let candidate = try JSONDecoder().decode(StudyBook.self, from: data)
            guard candidate.valid(for: lex) else { throw WordTrailError.invalidArchive }
            book = candidate
        } catch {
            readOnly = true
            failure = "原有记录暂时无法读取，已保留原文件。请检查文件和版本后重新打开。"
        }
    }

    @discardableResult
    func update(_ change: (inout StudyBook) -> Void) -> Bool {
        guard !readOnly else {
            failure = "记录处于只读状态，原文件已保留。"
            return false
        }
        var candidate = book
        change(&candidate)
        do {
            guard candidate.valid(for: lex) else { throw WordTrailError.invalidArchive }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(candidate).write(to: file, options: .atomic)
            book = candidate
            failure = nil
            return true
        } catch {
            failure = "未能保存本次操作，进度保持不变。请检查可用空间后重试。"
            return false
        }
    }

    func savePassage(_ passage: Passage) -> Bool {
        guard passage.isValid, !lex.matches(in: passage.text).isEmpty else {
            failure = "这份材料没有可学习的词，已保留上次的缓存。"
            return false
        }
        return update { $0.cachedPassage = passage }
    }
}
