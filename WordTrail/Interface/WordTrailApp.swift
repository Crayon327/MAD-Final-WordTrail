import SwiftUI
import AVFoundation

@main
@MainActor
struct WordTrailApp: App {
    @State private var store: StudyStore?

    init() {
        let catalog = Bundle.main.url(forResource: "Words", withExtension: "json")
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        if let catalog, let support, let data = try? Data(contentsOf: catalog), let lex = try? Lexicon(data: data) {
            var name = "WordTrail"
            #if DEBUG
            // UI tests always use their own storage, including on a developer's device.
            if CommandLine.arguments.contains("-ui-test-mode") { name = "WordTrailUITest" }
            #endif
            let file = support.appendingPathComponent(name, isDirectory: true).appendingPathComponent("book.json")
            #if DEBUG
            if name == "WordTrailUITest" && CommandLine.arguments.contains("-reset-test-book") {
                try? FileManager.default.removeItem(at: file)
            }
            #endif
            _store = State(initialValue: StudyStore(lex: lex, file: file))
        }
    }

    var body: some Scene {
        WindowGroup {
            if let store {
                MainView(store: store)
            } else {
                ContentUnavailableView("无法读取词库", systemImage: "book.closed",
                                       description: Text("请重新安装包含 Words.json 的完整应用。原有学习记录不会改写。"))
            }
        }
    }
}

enum Screen: Hashable { case learn, review, read, shelf }

struct MainView: View {
    let store: StudyStore
    @State private var screen = Screen.learn
    @State private var now = Date()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        TabView(selection: $screen) {
            NavigationStack {
                LearnView(store: store, now: now, screen: $screen)
            }.tabItem { Label("学新词", systemImage: "rectangle.stack") }.tag(Screen.learn)
            NavigationStack {
                ReviewView(store: store, now: now, screen: $screen)
            }.tabItem { Label("复习", systemImage: "clock.arrow.circlepath") }.tag(Screen.review)
                .badge(store.book.orderedReview(lex: store.lex, dueBy: now).count)
            NavigationStack {
                ReadingView(store: store)
            }.tabItem { Label("阅读摘词", systemImage: "text.viewfinder") }.tag(Screen.read)
            NavigationStack {
                ShelfView(store: store)
            }.tabItem { Label("词库", systemImage: "books.vertical") }.tag(Screen.shelf)
        }
        .tint(Ink.accent)
        .onChange(of: phase) { _, value in
            now = Date()
            if value != .active { Pronunciation.shared.stop() }
        }
        .onChange(of: screen) { _, _ in
            now = Date()
            Pronunciation.shared.stop()
        }
        .onChange(of: store.book) { _, _ in now = Date() }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(12)) } catch { return }
                now = Date()
            }
        }
    }
}

enum Ink {
    static let forest = Color(red: 0.06, green: 0.25, blue: 0.21)
    static let paper = Color(red: 1, green: 253/255, blue: 247/255)
    static let gold = Color(red: 0.95, green: 0.7, blue: 0.36)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.55, green: 0.85, blue: 0.71, alpha: 1)
            : UIColor(red: 0.07, green: 0.34, blue: 0.27, alpha: 1)
    })
    static let canvas = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.06, green: 0.10, blue: 0.09, alpha: 1)
            : UIColor(red: 0.95, green: 0.96, blue: 0.93, alpha: 1)
    })
}

struct WideButton: ButtonStyle {
    var primary = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(primary ? Color.white : Ink.accent)
            .padding(.horizontal, 12).padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(primary ? Ink.forest : Ink.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 15))
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

extension View {
    func panel(_ fill: Color = Color(uiColor: .secondarySystemGroupedBackground)) -> some View {
        padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    func onPaper() -> some View {
        frame(maxWidth: 650).padding(.horizontal, 18).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
    }
}

struct Notice: View {
    let store: StudyStore
    var body: some View {
        if let failure = store.failure {
            Label(failure, systemImage: "exclamationmark.triangle")
                .font(.subheadline).foregroundStyle(.red).accessibilityIdentifier("saveError")
        }
    }
}

@MainActor final class Pronunciation {
    static let shared = Pronunciation()
    private let engine = AVSpeechSynthesizer()
    func stop() { engine.stopSpeaking(at: .immediate) }
    func speak(_ value: String) -> Bool {
        guard let voice = AVSpeechSynthesisVoice(language: "en-GB")
                ?? AVSpeechSynthesisVoice(language: "en-US") else { return false }
        stop()
        let speech = AVSpeechUtterance(string: value)
        speech.voice = voice
        speech.rate = value.contains(" ") ? 0.46 : 0.39
        engine.speak(speech)
        return true
    }
}

struct SpeakButton: View {
    let value: String
    let title: String
    @State private var unavailable = false
    var body: some View {
        Button {
            unavailable = !Pronunciation.shared.speak(value)
        } label: {
            Image(systemName: "speaker.wave.2.fill").font(.headline)
                .frame(width: 44, height: 44).background(Ink.forest.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(title)
        .alert("未找到英语语音", isPresented: $unavailable) {
            Button("知道了", role: .cancel) {}
        } message: { Text("可以在系统辅助功能的朗读设置中下载英语语音。") }
    }
}
