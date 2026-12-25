import SwiftUI

struct LearnView: View {
    let store: StudyStore
    let now: Date
    @Binding var screen: Screen
    @State private var reachedGoal = false
    @State private var lastFeedback = ""

    var body: some View {
        let book = store.book
        let count = book.today(now)
        let words = book.fresh(lex: store.lex)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    HStack {
                        Label("词径", systemImage: "book.fill").font(.title2.bold()).foregroundStyle(Ink.accent)
                        Text("WordTrail").font(.system(.title3, design: .serif))
                        Spacer()
                        Text("雅思词卡").font(.caption.bold()).foregroundStyle(.secondary)
                    }.id("top")
                    VStack(spacing: 11) {
                        HStack {
                            Menu {
                                ForEach(StudyBook.goals, id: \.self) { goal in
                                    Button("每天 \(goal) 个") {
                                        store.update { $0.goal = goal }
                                    }
                                }
                            } label: {
                                Label("今日新词  \(count) / \(book.goal)", systemImage: "slider.horizontal.3")
                                    .font(.subheadline.bold()).frame(minHeight: 36)
                            }.accessibilityIdentifier("dailyGoal")
                            Spacer()
                            Button("已复习 \(book.reviewsByDay[StudyBook.day(now)] ?? 0) 次") { screen = .review }
                                .font(.subheadline)
                        }
                        ProgressView(value: Double(min(count, book.goal)), total: Double(book.goal)).tint(Ink.accent)
                    }.panel()
                    HStack {
                        Menu {
                            Button("全部主题") { store.update { $0.topic = "" } }
                            ForEach(store.lex.topics, id: \.self) { name in
                                Button(name) { store.update { $0.topic = name } }
                            }
                        } label: {
                            HStack {
                                Text(book.topic.isEmpty ? "全部主题" : book.topic).font(.headline)
                                Image(systemName: "chevron.down").font(.caption)
                            }.frame(minHeight: 36)
                        }.accessibilityIdentifier("topic")
                        Spacer()
                        Text("剩余 \(words.count) 词").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let next = words.first {
                        StudyCard(store: store, word: next, isCloze: false) { score in
                            lastFeedback = "\(next.term)  ·  \(score.label)  ·  已安排复习"
                            reachedGoal = store.book.today(Date()) == store.book.goal
                            proxy.scrollTo("top", anchor: .top)
                        }.id(next.term)
                    } else {
                        ContentUnavailableView("本组已学完", systemImage: "checkmark.seal",
                                               description: Text("可以切换主题，或练习已经学过的单词。"))
                        if !book.topic.isEmpty {
                            Button("切换到全部主题") { store.update { $0.topic = "" } }.buttonStyle(WideButton())
                        }
                        Button("前往复习") { screen = .review }.buttonStyle(WideButton(primary: false))
                        Notice(store: store)
                    }
                    if !lastFeedback.isEmpty {
                        Label(lastFeedback, systemImage: "checkmark.circle")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }.onPaper()
            }
            .background(Ink.canvas.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)
        }
        .alert("今日目标已达成", isPresented: $reachedGoal) {
            Button("复习已学词") { screen = .review }
            Button("继续学新词", role: .cancel) {}
        } message: { Text("新词都已加入复习计划。现在可以用例句检验记忆。") }
    }
}

struct ReviewView: View {
    let store: StudyStore
    let now: Date
    @Binding var screen: Screen
    @State private var active: Round?
    @State private var cloze = true
    private var all: [Word] { store.book.orderedReview(lex: store.lex) }
    private var due: [Word] { store.book.orderedReview(lex: store.lex, dueBy: now) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("到期复习").font(.headline)
                    Text("\(due.count) 词").font(.largeTitle.bold()).accessibilityIdentifier("dueCount")
                    if let next = all.first, let date = store.book.records[next.term]?.due, due.isEmpty {
                        Text("下次复习  \(date.formatted(date: .abbreviated, time: .shortened))").font(.subheadline)
                    } else {
                        Text("已学 \(all.count) 词    ·    今天已复习 \(store.book.reviewsByDay[StudyBook.day(now)] ?? 0) 次")
                            .font(.subheadline)
                    }
                }.foregroundStyle(Color.white).panel(Ink.forest)
                if all.isEmpty {
                    Text("学完第一张词卡，就能在这里用例句回忆单词。").foregroundStyle(.secondary)
                    Button("去学新词") { screen = .learn }.buttonStyle(WideButton())
                } else {
                    Picker("练习方式", selection: $cloze) {
                        Text("语境填空").tag(true)
                        Text("看词回忆").tag(false)
                    }.pickerStyle(.segmented)
                    if !due.isEmpty {
                        Button("复习到期词  ·  \(due.count)") {
                            active = Round(title: "到期复习", words: due, cloze: cloze)
                        }.buttonStyle(WideButton()).accessibilityIdentifier("reviewDue")
                    }
                    Button("复习全部已学词  ·  \(all.count)") {
                        active = Round(title: "复习已学词", words: all, cloze: cloze)
                    }.buttonStyle(WideButton(primary: due.isEmpty)).accessibilityIdentifier("reviewAll")
                    let weak = store.book.list(.weak, lex: store.lex)
                    if !weak.isEmpty {
                        Button("巩固易忘词  ·  \(weak.count)") {
                            active = Round(title: "巩固易忘词", words: weak, cloze: cloze)
                        }.buttonStyle(WideButton(primary: false))
                    }
                    Text("提前练习不会推迟原定复习。拼写核对仅作提示，按自己的回忆情况评分。")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("复习日程").font(.title3.bold())
                    LazyVStack(spacing: 9) {
                        ForEach(all) { word in
                            if let record = store.book.records[word.term] {
                                Button {
                                    active = Round(title: "单词复习", words: [word], cloze: cloze)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(word.term).font(.system(.headline, design: .serif))
                                            Text("练习 \(record.attempts) 次 · 忘记 \(record.lapses) 次")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(record.due <= now ? "已到期" : record.due.formatted(date: .abbreviated, time: .shortened))
                                            .font(.footnote).foregroundStyle(Ink.accent)
                                    }.panel()
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                Notice(store: store)
            }.onPaper()
        }
        .background(Ink.canvas.ignoresSafeArea())
        .navigationTitle("复习").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $active) { round in RoundView(store: store, round: round) }
    }
}

struct ShelfView: View {
    let store: StudyStore
    @State private var shelf = Shelf.all
    @State private var query = ""
    @State private var active: Round?
    var body: some View {
        let words = store.lex.search(query, among: store.book.list(shelf, lex: store.lex))
        List {
            Picker("选择分组", selection: $shelf) {
                ForEach(Shelf.allCases) { filter in Text(filter.rawValue).tag(filter) }
            }.pickerStyle(.segmented).listRowInsets(EdgeInsets(top: 8, leading: 2, bottom: 8, trailing: 2))
            if words.isEmpty {
                ContentUnavailableView(query.isEmpty ? "这里还没有词" : "没有匹配词条",
                                       systemImage: "books.vertical", description: Text("试试其他分组，或从阅读材料中摘词。"))
            } else {
                Button("练习当前列表  ·  \(words.count) 词") {
                    active = Round(title: shelf.rawValue, words: words)
                }.accessibilityIdentifier("practiceShelf")
                ForEach(words) { word in
                    HStack(spacing: 12) {
                        Button {
                            active = Round(title: "单词练习", words: [word])
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(word.term).font(.system(.title3, design: .serif).weight(.semibold))
                                    if store.book.records[word.term] != nil {
                                        Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(Ink.accent)
                                    }
                                }
                                Text(word.pos + " " + word.meaning).font(.subheadline).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("word-" + word.term)
                        let starred = store.book.stars.contains(word.term)
                        Button {
                            store.update { $0.toggleStar(word.term) }
                        } label: {
                            Image(systemName: starred ? "bookmark.fill" : "bookmark").frame(width: 44, height: 44)
                        }.buttonStyle(.borderless).accessibilityLabel(starred ? "取消收藏" : "收藏")
                    }
                    .swipeActions {
                        if shelf == .clips {
                            Button("移出摘词", role: .destructive) { store.update { $0.unclip(word.term) } }
                        }
                    }
                }
            }
            Notice(store: store)
        }
        .navigationTitle("我的词库").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "单词、释义或主题")
        .sheet(item: $active) { round in RoundView(store: store, round: round) }
    }
}
