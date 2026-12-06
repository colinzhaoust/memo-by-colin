import AppKit
import SwiftUI

final class NoteUIState: ObservableObject {
    @Published var formatOpen = false
}

// A compact toolbar button: an SF Symbol or short text, with a soft hover highlight.
struct ToolButton: View {
    var symbol: String?
    var text: String?
    var textFont: Font = .system(size: 13, weight: .medium)
    var width: CGFloat = 34
    let help: String
    let action: () -> Void
    @StateObject private var hover = Box(false)

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                } else {
                    Text(text ?? "").font(textFont)
                }
            }
            .frame(width: width, height: 28)
            .contentShape(Rectangle())
            .background(hover.value ? Color.primary.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hover.value = $0 }
        .help(help)
    }
}

private struct ToolGroup<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing: 0) { content }
            .padding(2)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private func sectionTitle(_ s: String) -> some View {
    Text(s).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
}

// The "Aa" popover. Two pages: Style (text styles, size, colour) and Font.
struct FormatPanel: View {
    let id: UUID
    @EnvironmentObject var store: MemoStore
    @StateObject private var page = Box(ProcessInfo.processInfo.environment["BLT_SNAPSHOT_PAGE"] == "1" ? 1 : 0) // test aid
    @StateObject private var query = Box("")
    @StateObject private var downloading = Box(Set<String>())
    @StateObject private var failed = Box(Set<String>())

    static let sizes: [Double] = [12, 14, 16, 18, 20, 24, 28, 36, 48]

    private var tv: NoteNSTextView? { WindowManager.shared.textView(id) }

    var body: some View {
        if let m = store.memo(id) {
            VStack(spacing: 0) {
                Picker("", selection: $page.value) {
                    Text(T("样式", "Style")).tag(0)
                    Text(T("字体", "Font")).tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 12)

                if page.value == 0 {
                    stylePage(m)
                } else {
                    fontPage(m)
                }
            }
            .frame(width: 304)
        }
    }

    private func run(_ k: String) {
        guard let tv else { return }
        tv.runShortcut(k)
        tv.window?.makeFirstResponder(tv)
    }

    // MARK: Style page

    private func stylePage(_ m: Memo) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                sectionTitle(T("文字", "Text"))
                ToolGroup {
                    ToolButton(symbol: "bold", help: T("粗体 ⌘B", "Bold ⌘B")) { run("⌘B") }
                    ToolButton(symbol: "italic", help: T("斜体 ⌘I", "Italic ⌘I")) { run("⌘I") }
                    ToolButton(symbol: "underline", help: T("下划线 ⌘U", "Underline ⌘U")) { run("⌘U") }
                    ToolButton(symbol: "strikethrough", help: T("删除线 ⇧⌘X", "Strikethrough ⇧⌘X")) { run("⇧⌘X") }
                    ToolButton(symbol: "highlighter", help: T("高亮 ⇧⌘H", "Highlight ⇧⌘H")) { run("⇧⌘H") }
                    ToolButton(symbol: "chevron.left.forwardslash.chevron.right", help: T("代码 ⌘E", "Code ⌘E")) { run("⌘E") }
                    ToolButton(symbol: "link", help: T("链接 ⌘K", "Link ⌘K")) { run("⌘K") }
                    ToolButton(symbol: "eraser", width: 32, help: T("清除格式 ⌘\\", "Clear formatting ⌘\\")) { run("⌘\\") }
                }
                HStack(spacing: 8) {
                    ToolGroup {
                        ToolButton(text: T("正文", "Body"), textFont: .system(size: 12), width: 40, help: T("正文 ⌥⌘0", "Body ⌥⌘0")) { run("⌥⌘0") }
                        ToolButton(text: "H1", textFont: .system(size: 13, weight: .bold), help: T("大标题 ⌥⌘1", "Heading 1 ⌥⌘1")) { run("⌥⌘1") }
                        ToolButton(text: "H2", textFont: .system(size: 12, weight: .bold), help: T("中标题 ⌥⌘2", "Heading 2 ⌥⌘2")) { run("⌥⌘2") }
                        ToolButton(text: "H3", textFont: .system(size: 11, weight: .bold), help: T("小标题 ⌥⌘3", "Heading 3 ⌥⌘3")) { run("⌥⌘3") }
                    }
                    ToolGroup {
                        ToolButton(symbol: "list.bullet", help: T("圆点列表 ⇧⌘8", "Bulleted list ⇧⌘8")) { run("⇧⌘8") }
                        ToolButton(symbol: "list.number", help: T("编号列表 ⇧⌘7", "Numbered list ⇧⌘7")) { run("⇧⌘7") }
                        ToolButton(symbol: "checklist", help: T("勾选清单 ⇧⌘9", "Checklist ⇧⌘9")) { run("⇧⌘9") }
                    }
                }
            }
            .disabled(m.locked)
            .opacity(m.locked ? 0.4 : 1)

            sizeSection(m)
            colorSection(m)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
    }

    private func setSize(_ s: Double) {
        let width = tv.map { Double($0.textAreaWidth) }
        store.update(id, touch: false) {
            $0.fontSize = s
            if $0.autoScale, let width { $0.scaleRef = width } // the chosen size applies at the note's current size
        }
    }

    private func sizeSection(_ m: Memo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionTitle(T("字号", "Size"))
                Spacer()
                HStack(spacing: 0) {
                    ToolButton(symbol: "minus", width: 28, help: T("缩小 ⌘-", "Smaller ⌘-")) { setSize(max(8, m.fontSize - 1)) }
                    Text("\(Int(m.fontSize))")
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .frame(minWidth: 28)
                    ToolButton(symbol: "plus", width: 28, help: T("放大 ⌘=", "Bigger ⌘=")) { setSize(min(72, m.fontSize + 1)) }
                }
                .padding(2)
                .background(Color.primary.opacity(0.05), in: Capsule())
            }
            HStack(spacing: 4) {
                ForEach(Self.sizes, id: \.self) { s in
                    let on = Int(s) == Int(m.fontSize)
                    Button { setSize(s) } label: {
                        Text("\(Int(s))")
                            .font(.system(size: 11, weight: on ? .semibold : .regular).monospacedDigit())
                            .foregroundStyle(on ? Color.white : Color.primary)
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .background(on ? Color.accentColor : Color.primary.opacity(0.06), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Toggle(isOn: Binding(get: { m.autoScale }, set: { on in
                let width = tv.map { Double($0.textAreaWidth) }
                let scale = tv.map { Double($0.scale) } ?? 1
                store.update(id, touch: false) {
                    if on {
                        $0.autoScale = true
                        $0.scaleRef = width
                    } else {
                        $0.fontSize = ($0.fontSize * scale).rounded() // keep what is on screen
                        $0.autoScale = false
                    }
                }
            })) {
                Text(T("字号跟随便利贴缩放", "Scale text with the note")).font(.system(size: 12))
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .help(T("打开后，拖动便利贴边缘改变大小时，文字一起放大缩小", "When on, resizing the note resizes the text too"))
        }
    }

    private func colorSection(_ m: Memo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(T("颜色", "Color"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 8) {
                ForEach(Array(MemoColor.allCases.enumerated()), id: \.element) { i, c in
                    Button { store.update(id, touch: false) { $0.color = c } } label: {
                        ZStack {
                            Circle().fill(c.paper)
                            Circle().stroke(Color.black.opacity(0.15), lineWidth: 0.5)
                            if m.color == c {
                                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.black.opacity(0.6))
                            }
                        }
                        .frame(width: 26, height: 26)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(i < 9 ? "\(c.name) ⌘\(i + 1)" : c.name)
                }
            }
        }
    }

    // MARK: Font page

    private func choose(_ o: FontOption) {
        if o.isInstalled {
            store.update(id, touch: false) { $0.font = o.id }
            return
        }
        failed.value.remove(o.id)
        downloading.value.insert(o.id)
        FontCatalog.download(o) { ok in
            downloading.value.remove(o.id)
            if ok {
                store.update(id, touch: false) { $0.font = o.id }
            } else {
                failed.value.insert(o.id)
            }
        }
    }

    private func matches(_ o: FontOption) -> Bool {
        let q = query.value.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        return o.name.localizedCaseInsensitiveContains(q) || (o.family ?? "").localizedCaseInsensitiveContains(q)
    }

    private func fontPage(_ m: Memo) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.system(size: 12))
                TextField(T("搜索字体", "Search fonts"), text: $query.value)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .padding(.horizontal, 14)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(FontCatalog.groups, id: \.self) { g in
                        let items = FontCatalog.all.filter { $0.group == g && matches($0) }
                        if !items.isEmpty {
                            sectionTitle(FontCatalog.groupName(g))
                                .padding(.horizontal, 8)
                                .padding(.top, 10)
                                .padding(.bottom, 3)
                            ForEach(items) { o in
                                FontRow(option: o, current: m.font == o.id,
                                        downloading: downloading.value.contains(o.id),
                                        failed: failed.value.contains(o.id)) { choose(o) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 10)
            }
            .frame(height: 340)
        }
    }
}

struct FontRow: View {
    let option: FontOption
    let current: Bool
    let downloading: Bool
    let failed: Bool
    let action: () -> Void
    @StateObject private var hover = Box(false)

    var body: some View {
        let installed = option.isInstalled
        let font: Font = installed
            ? Font(FontKit.make(option, size: 16, bold: false, italic: false).font as CTFont)
            : .system(size: 15)
        Button(action: action) {
            HStack(spacing: 8) {
                Text(option.name)
                    .font(font)
                    .foregroundStyle(installed ? Color.primary : Color.secondary)
                    .lineLimit(1)
                if option.family == nil {
                    // System designs differ only in Latin letters, so show some.
                    Text("Aa").font(font).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if current {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.accentColor)
                } else if downloading {
                    ProgressView().controlSize(.small)
                } else if failed {
                    Text(T("下载失败", "Failed")).font(.system(size: 11)).foregroundStyle(.red)
                } else if !installed {
                    Image(systemName: "arrow.down.circle").font(.system(size: 13)).foregroundStyle(.secondary)
                        .help(T("点按下载这个字体", "Click to download this font"))
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
            .contentShape(Rectangle())
            .background(
                current ? Color.accentColor.opacity(0.12) : (hover.value ? Color.primary.opacity(0.06) : .clear),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hover.value = $0 }
    }
}
