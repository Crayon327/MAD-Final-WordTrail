import SwiftUI

/// The grade controls appear only after revealing the sense. Opening a card,
/// hearing a recording or bookmarking it never counts as learning it.
struct StudyCard: View {
    let store: StudyStore
    let word: Word
    let isCloze: Bool
    let graded: (Rating) -> Void
    @State private var answer = ""
    @State private var flipped = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 0) {
                HStack {
                    Text(word.topic).font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Ink.forest.opacity(0.07), in: Capsule())
                    Spacer()
                    let starred = store.book.stars.contains(word.term)
                    Button {
                        store.update { $0.toggleStar(word.term) }
                    } label: {
                        Image(systemName: starred ? "bookmark.fill" : "bookmark")
                            .font(.title3).foregroundStyle(starred ? Color(red: 0.69, green: 0.4, blue: 0.06) : Ink.forest)
                            .frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel(starred ? "取消收藏" : "收藏")
                        .accessibilityIdentifier("saveWord")
                }.padding(.horizontal, 18).padding(.top, 12)
                if isCloze && !flipped {
                    prompt
                } else {
                    heading.padding(.top, flipped ? 6 : 30).padding(.bottom, flipped ? 18 : 22)
                }
                if flipped {
                    explanation
                } else {
                    Image("Valley").resizable().scaledToFit().accessibilityHidden(true)
                }
            }
            .foregroundStyle(Ink.forest)
            .background(Ink.paper)
            .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
            .shadow(color: .black.opacity(0.055), radius: 9, y: 5)
            .environment(\.colorScheme, .light)
            if flipped {
                HStack(spacing: 9) {
                    ForEach(Rating.allCases) { rating in
                        scoreButton(rating)
                    }
                }
            } else {
                Button { reveal() } label: {
                    Label(isCloze ? (answer.isEmpty ? "查看答案" : "核对拼写") : "翻卡看释义",
                          systemImage: isCloze ? "checkmark.circle" : "rectangle.portrait.rotate")
                }.buttonStyle(WideButton()).accessibilityIdentifier("reveal")
            }
            Notice(store: store)
        }
        .onDisappear { Pronunciation.shared.stop() }
    }

    private var heading: some View {
        VStack(spacing: 8) {
            Text(word.term).font(.system(size: flipped ? 36 : 44, weight: .semibold, design: .serif))
                .lineLimit(1).minimumScaleFactor(0.48).accessibilityIdentifier("headword")
            HStack(spacing: 12) {
                Text("/\(word.ipa)/").font(.body).lineLimit(1).minimumScaleFactor(0.7)
                SpeakButton(value: word.term, title: "朗读单词")
            }
        }.padding(.horizontal, 18).frame(maxWidth: .infinity)
    }

    private var prompt: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("根据语境补全单词").font(.subheadline.weight(.medium))
            Text(word.cloze).font(.system(.title3, design: .serif)).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            TextField("输入英文单词", text: $answer)
                .textFieldStyle(.roundedBorder).autocorrectionDisabled()
                .textInputAutocapitalization(.never).keyboardType(.asciiCapable)
                .focused($focused).onSubmit { reveal() }
                .accessibilityIdentifier("spelling")
            Text("\(word.pos)  ·  \(word.term.count) 个字母").font(.caption)
        }.padding(20)
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 14) {
            if isCloze && !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let correct = word.accepts(answer)
                Label(correct ? "拼写正确" : "你的答案为 \(String(answer.prefix(32)))，请对照上方拼写",
                      systemImage: correct ? "checkmark.circle.fill" : "pencil")
                    .font(.subheadline.bold()).foregroundStyle(correct ? Ink.forest : Color.brown)
                    .accessibilityIdentifier("spellingResult")
            }
            Divider()
            Text(word.pos + "  " + word.meaning).font(.headline).accessibilityIdentifier("definition")
            Text(word.phrase).italic().font(.system(.body, design: .serif))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Ink.gold.opacity(0.20), in: RoundedRectangle(cornerRadius: 8))
            HStack(alignment: .top) {
                Text(word.example).font(.system(.body, design: .serif)).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                SpeakButton(value: word.example, title: "朗读例句")
            }
            Text(word.translation).font(.subheadline).foregroundStyle(Ink.forest.opacity(0.82))
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.bottom, 24)
    }

    private func reveal() {
        focused = false
        flipped = true
    }

    private func scoreButton(_ rating: Rating) -> some View {
        let now = Date()
        let old = store.book.records[word.term]
        let plan = Memory.schedule(previous: old, rating: rating, now: now)
        let wait = old?.due == plan.due ? "按原计划" : (plan.stage == 0 ? "10 分钟" : "\(Memory.days[plan.stage]) 天")
        let color: Color = switch rating {
        case .again: Color(red: 0.97, green: 0.88, blue: 0.84)
        case .hard: Color(red: 1, green: 0.93, blue: 0.76)
        case .good: Ink.forest
        }
        return Button {
            if store.update({ $0.grade(word.term, rating, at: Date()) }) {
                Pronunciation.shared.stop()
                graded(rating)
            }
        } label: {
            VStack(spacing: 5) {
                Text(rating.label).font(.headline)
                Text(wait).font(.caption)
            }
            .frame(maxWidth: .infinity, minHeight: 64).padding(.vertical, 3)
            .foregroundStyle(rating == .good ? Color.white : Ink.forest)
            .background(color, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain).accessibilityIdentifier("rate\(rating.rawValue)")
    }
}

struct Round: Identifiable {
    let id = UUID()
    let title: String
    let words: [Word]
    var cloze = false
}

struct RoundView: View {
    let store: StudyStore
    let round: Round
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var scores = [Rating]()

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 20) {
                        ProgressView(value: Double(index), total: Double(max(1, round.words.count)))
                            .id("start").tint(Ink.accent)
                        if index < round.words.count {
                            let word = round.words[index]
                            Text("第 \(index + 1) 张，共 \(round.words.count) 张").font(.subheadline).foregroundStyle(.secondary)
                            StudyCard(store: store, word: word, isCloze: round.cloze) { score in
                                scores.append(score)
                                index += 1
                                proxy.scrollTo("start", anchor: .top)
                            }.id(word.term)
                        } else {
                            Image(systemName: "checkmark.seal.fill").font(.system(size: 54)).foregroundStyle(Ink.accent)
                            Text("本轮完成").font(.title.bold()).accessibilityIdentifier("roundComplete")
                            HStack {
                                ForEach(Rating.allCases) { rating in
                                    VStack(spacing: 7) {
                                        Text(String(scores.filter { $0 == rating }.count)).font(.title2.bold())
                                        Text(rating.label).font(.subheadline)
                                    }.frame(maxWidth: .infinity)
                                }
                            }.panel()
                            Text("已保存每张卡的结果。下一次学习时间可在复习页查看。")
                                .foregroundStyle(.secondary)
                            Button("完成") { dismiss() }.buttonStyle(WideButton())
                        }
                    }.onPaper()
                }
                .scrollDismissesKeyboard(.interactively)
                .background(Ink.canvas.ignoresSafeArea())
                .navigationTitle(round.title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }.accessibilityIdentifier("closeRound")
                    }
                }
            }
        }
    }
}
