import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let ink = Color.black.opacity(0.82)
let headerHeight: CGFloat = 38

// One sticky note window's content.
struct MemoView: View {
    let id: UUID
    @ObservedObject var ui: NoteUIState
    @EnvironmentObject var store: MemoStore
    @StateObject private var hovering = Box(false)

    var body: some View {
        if let m = store.memo(id) {
            content(m)
        } else {
            Color.clear
        }
    }

    private func content(_ m: Memo) -> some View {
        VStack(spacing: 0) {
            MemoHeader(memo: m, ui: ui, showControls: hovering.value || m.text.isEmpty || m.collapsed || ui.formatOpen)
                .frame(maxHeight: m.collapsed ? .infinity : nil) // a collapsed note is all header, title centred
            if !m.collapsed {
                editor(m)
                if !m.attachments.isEmpty { AttachmentStrip(memo: m) }
            }
        }
        // minHeight 0: the content never forces the window taller (a collapsed note is one header tall).
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .background(m.color.paper)
        .ignoresSafeArea()
        .environment(\.colorScheme, .light)
        .onHover { h in
            hovering.value = h
            WindowManager.shared.setHover(id, h)
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard !m.locked else { return false }
            for p in providers {
                _ = p.loadObject(ofClass: NSURL.self) { obj, _ in
                    guard let u = obj as? URL else { return }
                    Task { @MainActor in MemoStore.shared.attach([u], to: id) }
                }
            }
            return true
        }
    }

    private func editor(_ m: Memo) -> some View {
        ZStack(alignment: .topLeading) {
            if m.text.isEmpty && !m.locked {
                Text(T("写点什么…", "Write something…"))
                    .font(Font(FontKit.make(FontCatalog.option(m.font), size: m.fontSize, bold: false, italic: false).font as CTFont))
                    .foregroundStyle(ink.opacity(0.35))
                    .padding(.leading, 5)
                    .padding(.top, 2)
                    .allowsHitTesting(false)
            }
            NoteTextView(memoID: id, focusOnAppear: m.text.isEmpty && !m.locked,
                         styleKey: "\(m.font)|\(m.fontSize)|\(m.autoScale)|\(m.scaleRef ?? 0)|\(m.color.rawValue)|\(m.locked)")
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 12)
    }
}

struct MemoHeader: View {
    let memo: Memo
    @ObservedObject var ui: NoteUIState
    let showControls: Bool

    private var dateHelp: String {
        let c = memo.created.formatted(date: .abbreviated, time: .shortened)
        let u = memo.updated.formatted(date: .abbreviated, time: .shortened)
        return T("创建于 \(c)\n修改于 \(u)\n双击收起或展开", "Created \(c)\nEdited \(u)\nDouble-click to collapse or expand")
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                WindowManager.shared.close(memo.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(T("关闭（可以在「所有便利贴」里重新打开）", "Close (reopen it from All Notes)"))
            .opacity(showControls ? 1 : 0)

            if memo.collapsed {
                Text(memo.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            } else {
                Spacer(minLength: 0)
            }

            HStack(spacing: 5) {
                if memo.locked { Image(systemName: "lock.fill") }
                if memo.pinned { Image(systemName: "pin.fill") }
            }
            .font(.system(size: 10))

            Button { ui.formatOpen.toggle() } label: {
                Image(systemName: "textformat")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 26, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(T("字体、字号、颜色和格式（⌘T）", "Font, size, color and formatting (⌘T)"))
            .opacity(showControls ? 1 : 0)
            .popover(isPresented: $ui.formatOpen, arrowEdge: .bottom) {
                FormatPanel(id: memo.id).environmentObject(MemoStore.shared)
            }

            MemoMenu(memo: memo, ui: ui)
                .opacity(showControls ? 1 : 0)
        }
        .foregroundStyle(Color.black.opacity(0.5))
        .padding(.horizontal, 12)
        .frame(height: headerHeight)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            WindowManager.shared.toggleCollapse(memo.id)
        })
        .allowsWindowActivationEvents(true)
        .help(dateHelp)
        .animation(.easeInOut(duration: 0.15), value: showControls)
    }
}

struct MemoMenu: View {
    let memo: Memo
    @ObservedObject var ui: NoteUIState
    private var store: MemoStore { .shared }

    var body: some View {
        Menu {
            Button(T("新便利贴", "New Note")) { WindowManager.shared.newMemo() }
            Button(T("显示所有便利贴", "All Notes")) { WindowManager.shared.showList() }
            Divider()
            Button(memo.collapsed ? T("展开", "Expand") : T("收起", "Collapse")) { WindowManager.shared.toggleCollapse(memo.id) }
            Toggle(T("置顶", "Keep on Top"), isOn: bind(\.pinned))
            Toggle(T("在所有桌面显示", "Show on all desktops"), isOn: bind(\.allSpaces))
            Toggle(T("锁定", "Lock"), isOn: bind(\.locked))
            Toggle(T("共享屏幕时隐藏", "Hide when sharing screen"), isOn: bind(\.hideInShare))
            Picker(T("颜色", "Color"), selection: bind(\.color)) {
                ForEach(MemoColor.allCases) { c in
                    Label { Text(c.name) } icon: { Image(nsImage: c.swatch) }.tag(c)
                }
            }
            .pickerStyle(.menu)
            Menu(T("大小", "Size")) {
                ForEach(MemoSize.allCases) { s in
                    Button(s.name) { WindowManager.shared.setSize(memo.id, s) }
                }
            }
            Button(T("字体、字号与格式…", "Font, Size & Formatting…")) { ui.formatOpen = true }
            Button(T("设为新便利贴的默认样式", "Use as Default for New Notes")) { DefaultStyle.save(from: memo) }
            Divider()
            Button(T("添加附件…", "Add Attachment…")) { Files.pickAttachments(for: memo.id) }
                .disabled(memo.locked)
            ShareLink(T("分享…", "Share…"), item: memo.text)
            Menu(T("导出", "Export")) {
                Button(T("导出为文本…", "Export as Text…")) { Files.exportText(memo) }
                Button(T("导出为图片…", "Export as Image…")) { Files.exportImage(memo, size: WindowManager.shared.size(of: memo.id)) }
            }
            Divider()
            Button(T("归档", "Archive")) { WindowManager.shared.archive(memo.id) }
            Button(T("删除", "Delete"), role: .destructive) { WindowManager.shared.moveToTrash(memo.id) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 26, height: 22)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(T("更多", "More"))
    }

    private func bind<T: Equatable>(_ kp: WritableKeyPath<Memo, T>) -> Binding<T> {
        Binding(get: { store.memo(memo.id)?[keyPath: kp] ?? memo[keyPath: kp] },
                set: { v in store.update(memo.id, touch: false) { $0[keyPath: kp] = v } })
    }
}

struct AttachmentStrip: View {
    let memo: Memo

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(memo.attachments) { a in
                    let url = MemoStore.shared.url(for: a, of: memo.id)
                    AttachmentChip(url: url, name: a.originalName)
                        .onTapGesture { NSWorkspace.shared.open(url) }
                        .help(a.originalName)
                        .contextMenu {
                            Button(T("打开", "Open")) { NSWorkspace.shared.open(url) }
                            Button(T("在访达中显示", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                            Divider()
                            Button(T("移除附件", "Remove Attachment")) { MemoStore.shared.removeAttachment(a, from: memo.id) }
                                .disabled(memo.locked)
                        }
                }
            }
            .padding(.horizontal, 14)
        }
        .scrollIndicators(.never)
        .frame(height: 56)
        .padding(.bottom, 10)
    }
}

@MainActor
enum Thumbs {
    private static var cache: [String: NSImage] = [:]
    static func image(_ url: URL) -> NSImage? {
        if let i = cache[url.path] { return i }
        guard let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
              let img = NSImage(contentsOf: url) else { return nil }
        cache[url.path] = img
        return img
    }
}

struct AttachmentChip: View {
    let url: URL
    let name: String

    var body: some View {
        if let img = Thumbs.image(url) {
            Image(nsImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(.black.opacity(0.12)))
        } else {
            VStack(spacing: 2) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .frame(width: 28, height: 28)
                Text(name)
                    .font(.system(size: 9))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(width: 64, height: 52)
            .background(.white.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}
