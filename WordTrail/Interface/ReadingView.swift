import SwiftUI
import PhotosUI
import AVFoundation

struct ReadingView: View {
    let store: StudyStore
    @State private var passage = ""
    @State private var hits = [Word]()
    @State private var selected = Set<String>()
    @State private var message = ""
    @State private var picture: PhotosPickerItem?
    @State private var camera = false
    @State private var busy = false
    @State private var round: Round?
    @State private var address = PassageClient.demo
    @State private var needsSettings = false
    @FocusState private var typing: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("从文章里找新词").font(.title2.bold())
                Text("拍下一段英文，或粘贴阅读材料。核对文字后，只把想学的词加入词库。")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack {
                    Button { requestCamera() } label: { Label("拍照", systemImage: "camera") }
                        .buttonStyle(WideButton()).accessibilityIdentifier("scan")
                    PhotosPicker(selection: $picture, matching: .images) {
                        Label("选照片", systemImage: "photo")
                    }.buttonStyle(WideButton(primary: false))
                }
                HStack {
                    Button("试读示例图片") {
                        guard let file = Bundle.main.url(forResource: "Passage", withExtension: "png"),
                              let image = try? Data(contentsOf: file) else {
                            message = "未找到示例图，可以改用示例原文。"
                            return
                        }
                        scan(image)
                    }.accessibilityIdentifier("scanExample")
                    Spacer()
                    Button("使用示例原文") {
                        replace(Passage.sample.text)
                        analyse()
                    }.accessibilityIdentifier("readExample")
                }.font(.subheadline.bold()).frame(minHeight: 36)
                VStack(alignment: .leading, spacing: 8) {
                    TextField("在这里粘贴英文或校正识别结果", text: Binding(
                        get: { passage }, set: { replace(String($0.prefix(Passage.maxCharacters))) }
                    ), axis: .vertical)
                    .lineLimit(4...9).keyboardType(.default).autocorrectionDisabled().focused($typing)
                    .accessibilityIdentifier("readingText")
                    HStack {
                        Text("\(passage.count) / \(Passage.maxCharacters)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("清空") { replace("") }.font(.footnote.bold())
                    }
                }.panel()
                Button {
                    analyse()
                } label: {
                    Label("提取词卡", systemImage: "text.magnifyingglass")
                }.buttonStyle(WideButton()).disabled(passage.isEmpty)
                    .opacity(passage.isEmpty ? 0.55 : 1).accessibilityIdentifier("extract")
                if busy {
                    ProgressView("正在处理…")
                } else if !message.isEmpty {
                    Text(message).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("readingResult")
                }
                if needsSettings {
                    Button("打开系统设置") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
                if !hits.isEmpty { matches }
                network
                Notice(store: store)
                Text("图片和粘贴原文仅在本次页面中处理。摘词只保存词条，网络材料另有本地缓存。")
                    .font(.footnote).foregroundStyle(.secondary)
            }.onPaper().disabled(busy)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("阅读摘词").navigationBarTitleDisplayMode(.inline)
        .background(Ink.canvas.ignoresSafeArea())
        .sheet(item: $round) { item in RoundView(store: store, round: item) }
        .fullScreenCover(isPresented: $camera) {
            CameraCapture { data in
                camera = false
                if let data { scan(data) }
            }.ignoresSafeArea()
        }
        .onChange(of: picture) { _, item in
            guard let item else { return }
            busy = true
            Task {
                defer { picture = nil }
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    message = "照片读取失败，请换一张图片或粘贴文字。"
                    busy = false
                    return
                }
                scan(data)
            }
        }
    }

    private var matches: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("已选 \(selected.count) / \(hits.count)").font(.headline)
                Spacer()
                Button(selected.count == hits.count ? "全不选" : "全选") {
                    selected = selected.count == hits.count ? [] : Set(hits.map(\.term))
                }
            }
            ForEach(hits) { word in
                Button {
                    if !selected.insert(word.term).inserted { selected.remove(word.term) }
                } label: {
                    HStack(spacing: 13) {
                        Image(systemName: selected.contains(word.term) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(Ink.accent).font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(word.term).font(.system(.headline, design: .serif))
                            Text(word.meaning).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(store.book.records[word.term] != nil ? "已学" :
                                (store.book.clips.contains(word.term) ? "已摘" : "新词"))
                            .font(.caption).foregroundStyle(.secondary)
                    }.frame(minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("match-" + word.term)
            }
            Button("加入摘词并学习") {
                let list = hits.filter { selected.contains($0.term) }
                var added = 0
                if store.update({ added = $0.collect(list.map(\.term)) }) {
                    message = "本次新增 \(added) 词。可在「词库」的「摘词」中再次练习。"
                    round = Round(title: "阅读摘词", words: list)
                }
            }.buttonStyle(WideButton()).disabled(selected.isEmpty).opacity(selected.isEmpty ? 0.5 : 1)
                .accessibilityIdentifier("collect")
        }.panel()
    }

    private var network: some View {
        DisclosureGroup("课堂阅读材料") {
            VStack(alignment: .leading, spacing: 10) {
                Text("模拟器可连接随包提供的本机阅读服务。真机请填写可访问的 HTTPS 地址。").font(.footnote)
                TextField("材料地址", text: $address).textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                Button("获取阅读材料") { download() }.buttonStyle(WideButton(primary: false))
                if let packet = store.book.cachedPassage {
                    Button("读取缓存 · " + packet.title) {
                        replace(packet.text)
                        analyse()
                    }
                }
            }.padding(.top, 10)
        }.panel()
    }

    private func replace(_ text: String) {
        passage = text
        hits = []
        selected = []
        message = ""
        needsSettings = false
    }

    private func requestCamera() {
        typing = false
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            message = "此设备没有可用相机。可以选照片或试读示例图片。"
            return
        }
        busy = true
        Task {
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            busy = false
            needsSettings = !allowed
            if allowed {
                camera = true
            } else {
                message = "尚未获准使用相机，可在设置中授权，也可选照片。"
            }
        }
    }

    private func scan(_ data: Data) {
        typing = false
        busy = true
        Task {
            do {
                let text = try await Task.detached(priority: .userInitiated) {
                    try TextCapture.recognize(data)
                }.value
                guard !text.isEmpty else { throw WordTrailError.invalidPassage }
                replace(text)
                analyse()
            } catch {
                message = "没有读到清晰的英文。请选用 18 MB 以内的清晰图片或粘贴原文。"
                busy = false
            }
        }
    }

    private func analyse() {
        typing = false
        busy = true
        let text = passage
        let lex = store.lex
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                TextCapture.extract(text, using: lex)
            }.value
            hits = result
            selected = Set(result.map(\.term))
            message = result.isEmpty ? "没有命中本地词库，可手动校正识别结果或更换段落。"
                : "匹配到 \(result.count) 个词条。请对照原文确认，常见词形已归并。"
            busy = false
        }
    }

    private func download() {
        typing = false
        busy = true
        Task {
            do {
                let packet = try await PassageClient().download(from: address)
                guard store.savePassage(packet) else { busy = false; return }
                replace(packet.text)
                analyse()
            } catch {
                message = "下载未完成。请检查服务与材料格式，原有缓存仍可使用。"
                busy = false
            }
        }
    }
}
