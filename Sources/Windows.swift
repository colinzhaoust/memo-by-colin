import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

// A window that handles the usual editing shortcuts itself, since this app has no visible menu bar.
class EditingWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: e) { return true }
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard mods.contains(.command), let ch = e.charactersIgnoringModifiers?.lowercased() else { return false }
        let shift = mods.contains(.shift)
        var sel: Selector?
        switch ch {
        case "x": sel = #selector(NSText.cut(_:))
        case "c": sel = #selector(NSText.copy(_:))
        case "v": sel = #selector(NSText.paste(_:))
        case "a": sel = #selector(NSText.selectAll(_:))
        case "z": sel = shift ? Selector(("redo:")) : Selector(("undo:"))
        default: break
        }
        if let sel { return NSApp.sendAction(sel, to: nil, from: self) }
        return extraShortcut(ch, mods: mods)
    }

    func extraShortcut(_ ch: String, mods: NSEvent.ModifierFlags) -> Bool {
        guard mods == [.command] else { return false }
        if ch == "w" { performClose(nil); return true }
        if ch == "n" { WindowManager.shared.newMemo(); return true }
        return false
    }
}

final class MemoWindow: EditingWindow {
    var memoID = UUID()

    override func extraShortcut(_ ch: String, mods: NSEvent.ModifierFlags) -> Bool {
        if mods == [.command] {
            switch ch {
            case "=", "+":
                MemoStore.shared.update(memoID) { $0.fontSize = min($0.fontSize + 1, 48) }
                return true
            case "-":
                MemoStore.shared.update(memoID) { $0.fontSize = max($0.fontSize - 1, 10) }
                return true
            case "m":
                WindowManager.shared.toggleCollapse(memoID)
                return true
            case "1", "2", "3", "4", "5", "6", "7", "8", "9":
                // ⌘1–⌘9 pick a colour, in menu order.
                let colors = MemoColor.allCases
                if let n = Int(ch), n <= colors.count {
                    MemoStore.shared.update(memoID, touch: false) { $0.color = colors[n - 1] }
                }
                return true
            default:
                break
            }
        }
        return super.extraShortcut(ch, mods: mods)
    }

    // A double-click on the title bar would zoom or minimise; on a note it collapses instead.
    override func zoom(_ sender: Any?) { WindowManager.shared.toggleCollapse(memoID) }
    override func performZoom(_ sender: Any?) { WindowManager.shared.toggleCollapse(memoID) }
    override func miniaturize(_ sender: Any?) { WindowManager.shared.toggleCollapse(memoID) }
    override func performMiniaturize(_ sender: Any?) { WindowManager.shared.toggleCollapse(memoID) }
}

@MainActor
final class MemoWindowController: NSObject, NSWindowDelegate {
    let id: UUID
    let window: MemoWindow
    private var silent = false
    private var isCollapsed = false
    private var expandedHeight: CGFloat = MemoSize.medium.size.height
    var hovered = false { didSet { updateAlpha() } }
    let ui = NoteUIState()
    weak var textView: NoteNSTextView?

    init(memo: Memo) {
        id = memo.id
        let rect = memo.frame?.rect ?? NSRect(origin: .zero, size: MemoSize.medium.size)
        window = MemoWindow(contentRect: rect,
                            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                            backing: .buffered, defer: false)
        super.init()
        window.memoID = memo.id
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(b)?.isHidden = true
        }
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 160, height: 120)
        window.delegate = self
        let host = NSHostingView(rootView: MemoView(id: memo.id, ui: ui).environmentObject(MemoStore.shared))
        host.sizingOptions = []
        window.contentView = host
        window.minSize = NSSize(width: 160, height: 120) // after the content view, which may reset it
        window.setFrame(rect, display: false)
        if memo.frame == nil {
            window.center()
            WindowManager.shared.cascade(window)
        }
        expandedHeight = window.frame.height
        if memo.collapsed { setCollapsed(true, animate: false) }
        apply(memo)
    }

    func apply(_ m: Memo) {
        window.backgroundColor = m.color.nsColor
        window.level = m.pinned ? .floating : .normal
        window.collectionBehavior = m.allSpaces ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.fullScreenAuxiliary]
        window.sharingType = m.hideInShare ? .none : .readOnly
        window.title = m.title
        if m.collapsed != isCollapsed { setCollapsed(m.collapsed, animate: true) }
    }

    // Notes not in use fade a little; hover or focus brings them back.
    func updateAlpha() {
        let target: CGFloat = (!Prefs.dimInactive || window.isKeyWindow || hovered) ? 1 : 0.72
        guard abs(window.alphaValue - target) > 0.01 else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            window.animator().alphaValue = target
        }
    }

    // Collapse to just the header strip, keeping the top edge where it is.
    private func setCollapsed(_ c: Bool, animate: Bool) {
        var f = window.frame
        let top = f.maxY
        if c {
            expandedHeight = max(f.height, 120)
            // macOS keeps resizable windows taller than one line; a collapsed note is not resizable.
            window.styleMask.remove(.resizable)
            window.minSize = NSSize(width: 160, height: headerHeight)
            window.maxSize = NSSize(width: 10_000, height: headerHeight)
            f.size.height = headerHeight
        } else {
            window.styleMask.insert(.resizable)
            window.minSize = NSSize(width: 160, height: 120)
            window.maxSize = NSSize(width: 10_000, height: 10_000)
            f.size.height = expandedHeight
        }
        f.origin.y = top - f.size.height
        isCollapsed = c
        window.setFrame(f, display: true, animate: animate)
    }

    func closeSilently() {
        silent = true
        window.close()
    }

    func setSize(_ s: MemoSize) {
        if isCollapsed { MemoStore.shared.update(id, touch: false) { $0.collapsed = false } }
        expandedHeight = s.size.height
        var f = window.frame
        let top = f.maxY
        f.size = s.size
        f.origin.y = top - s.size.height
        window.setFrame(f, display: true, animate: true)
    }

    func move(topLeft: NSPoint) {
        window.setFrameTopLeftPoint(topLeft)
    }

    private func saveFrame() {
        var r = window.frame
        if isCollapsed {
            // Store the expanded frame so the note reopens at full size.
            r.origin.y = r.maxY - expandedHeight
            r.size.height = expandedHeight
        }
        let f = FrameBox(r)
        MemoStore.shared.update(id, touch: false) { $0.frame = f }
    }

    // The hosting view rewrites minSize from its content, so enforce the note's own minimum here.
    func windowWillResize(_ sender: NSWindow, to size: NSSize) -> NSSize {
        NSSize(width: max(size.width, 160), height: isCollapsed ? headerHeight : max(size.height, 120))
    }

    func windowDidMove(_ n: Notification) { saveFrame() }
    func windowDidEndLiveResize(_ n: Notification) { saveFrame() }
    func windowDidResize(_ n: Notification) { if !window.inLiveResize { saveFrame() } }
    func windowDidBecomeKey(_ n: Notification) { updateAlpha() }
    func windowDidResignKey(_ n: Notification) { updateAlpha() }
    func windowWillClose(_ n: Notification) { WindowManager.shared.windowClosed(id, byUser: !silent) }
}

@MainActor
final class WindowManager: NSObject {
    static let shared = WindowManager()
    private var controllers: [UUID: MemoWindowController] = [:]
    private var listWindow: EditingWindow?
    private var cancellable: AnyCancellable?
    private var cascadePoint = NSPoint.zero
    private var lastToggle: [UUID: Date] = [:]
    private var store: MemoStore { MemoStore.shared }

    override init() {
        super.init()
        cancellable = MemoStore.shared.$memos
            .receive(on: DispatchQueue.main)
            .sink { [weak self] memos in
                MainActor.assumeIsolated { self?.sync(memos) }
            }
    }

    private func sync(_ memos: [Memo]) {
        for (id, c) in controllers {
            if let m = memos.first(where: { $0.id == id }) {
                c.apply(m)
                // Font, size, colour and lock reach the editor directly; SwiftUI does not re-run it for them.
                if let tv = c.textView {
                    tv.isEditable = !m.locked
                    if !tv.hasMarkedText() { tv.updateStyle(from: m) }
                }
            }
        }
    }

    func cascade(_ w: NSWindow) {
        cascadePoint = w.cascadeTopLeft(from: cascadePoint)
    }

    func restore() {
        store.purgeOldDeleted()
        if store.isFirstRun && store.memos.isEmpty {
            newMemo()
            return
        }
        let toOpen = store.memos.filter { $0.isOpen && !$0.archived && !$0.isDeleted }
        for m in toOpen { open(m.id, focus: false) }
        if toOpen.isEmpty { showList() }
    }

    func open(_ id: UUID, focus: Bool = true) {
        if let c = controllers[id] {
            c.window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        guard store.memo(id) != nil else { return }
        store.update(id, touch: false) {
            $0.archived = false
            $0.deletedAt = nil
            $0.isOpen = true
        }
        guard let m = store.memo(id) else { return }
        let c = MemoWindowController(memo: m)
        controllers[id] = c
        if focus {
            c.window.makeKeyAndOrderFront(nil)
            NSApp.activate()
        } else {
            c.window.orderFront(nil)
        }
        c.updateAlpha()
    }

    func newMemo() {
        let m = store.create()
        open(m.id)
    }

    func close(_ id: UUID) { controllers[id]?.window.performClose(nil) }

    func windowClosed(_ id: UUID, byUser: Bool) {
        controllers[id] = nil
        if byUser { store.update(id, touch: false) { $0.isOpen = false } }
    }

    func setHover(_ id: UUID, _ h: Bool) { controllers[id]?.hovered = h }

    func register(_ tv: NoteNSTextView, for id: UUID) { controllers[id]?.textView = tv }
    func textView(_ id: UUID) -> NoteNSTextView? { controllers[id]?.textView }

    // The editor of the note in front, for the 格式 menu.
    var keyTextView: NoteNSTextView? {
        guard let w = NSApp.keyWindow as? MemoWindow else { return nil }
        return controllers[w.memoID]?.textView
    }

    func showFormat(_ id: UUID) {
        guard let c = controllers[id] else { return }
        if store.memo(id)?.collapsed == true { toggleCollapse(id) }
        c.ui.formatOpen = true
    }

    func refreshAlpha() { controllers.values.forEach { $0.updateAlpha() } }

    func setSize(_ id: UUID, _ s: MemoSize) { controllers[id]?.setSize(s) }

    func size(of id: UUID) -> CGSize {
        controllers[id]?.window.frame.size ?? store.memo(id)?.frame?.rect.size ?? MemoSize.medium.size
    }

    // Two routes can report one double-click (the header and the title bar); count it once.
    func toggleCollapse(_ id: UUID) {
        let now = Date()
        if let t = lastToggle[id], now.timeIntervalSince(t) < 0.35 { return }
        lastToggle[id] = now
        store.update(id, touch: false) { $0.collapsed.toggle() }
    }

    func archive(_ id: UUID) {
        store.update(id) {
            $0.archived = true
            $0.isOpen = false
        }
        controllers[id]?.closeSilently()
    }

    func unarchive(_ id: UUID) { open(id) }

    // 删除 moves a note to 最近删除; it can be restored for 30 days.
    func moveToTrash(_ id: UUID) {
        store.update(id, touch: false) {
            $0.deletedAt = Date()
            $0.isOpen = false
        }
        controllers[id]?.closeSilently()
    }

    func restoreFromTrash(_ id: UUID) {
        store.update(id, touch: false) { $0.deletedAt = nil }
    }

    func confirmDeleteForever(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        NSApp.activate()
        let a = NSAlert()
        if ids.count == 1, let m = store.memo(ids[0]) {
            a.messageText = T("永久删除「\(m.title)」？", "Delete “\(m.title)” forever?")
        } else {
            a.messageText = T("永久删除这 \(ids.count) 条便利贴？", "Delete these \(ids.count) notes forever?")
        }
        a.informativeText = T("永久删除后无法恢复，附件会移到废纸篓。", "This can't be undone. Attachments go to the Trash.")
        a.alertStyle = .warning
        a.addButton(withTitle: T("永久删除", "Delete Forever")).hasDestructiveAction = true
        a.addButton(withTitle: T("取消", "Cancel"))
        guard a.runModal() == .alertFirstButtonReturn else { return }
        for id in ids {
            controllers[id]?.closeSilently()
            store.deleteForever(id)
        }
    }

    var hasOpenNotes: Bool { !controllers.isEmpty }

    var anyVisible: Bool { controllers.values.contains { $0.window.isVisible } }

    // ⌃⌥S: tuck every open note away, or bring them all back.
    func toggleHideAll() {
        if anyVisible {
            controllers.values.forEach { $0.window.orderOut(nil) }
        } else {
            bringAllToFront()
        }
    }

    func bringAllToFront() {
        for c in controllers.values { c.window.orderFront(nil) }
        NSApp.activate()
    }

    // Lay the open notes out in columns from the top-right corner of the screen.
    func arrange() {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        let gap: CGFloat = 14
        let sorted = controllers.values.sorted {
            (store.memo($0.id)?.created ?? .distantPast) < (store.memo($1.id)?.created ?? .distantPast)
        }
        var x = screen.maxX - gap
        var y = screen.maxY - gap
        var columnWidth: CGFloat = 0
        for c in sorted {
            let f = c.window.frame
            if y - f.height < screen.minY + gap && y < screen.maxY - gap {
                x -= columnWidth + gap
                y = screen.maxY - gap
                columnWidth = 0
            }
            c.move(topLeft: NSPoint(x: x - f.width, y: y))
            c.window.orderFront(nil)
            y -= f.height + gap
            columnWidth = max(columnWidth, f.width)
        }
        NSApp.activate()
    }

    func showList() {
        if listWindow == nil {
            let w = EditingWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 480),
                                  styleMask: [.titled, .closable, .resizable, .miniaturizable],
                                  backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.title = T("所有便利贴", "All Notes")
            w.minSize = NSSize(width: 460, height: 300)
            let host = NSHostingView(rootView: MemoListView().environmentObject(MemoStore.shared))
            host.sizingOptions = []
            w.contentView = host
            w.center()
            w.setFrameAutosaveName("BianlitieList")
            listWindow = w
        }
        listWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

// Save panels, open panels and exports.
@MainActor
enum Files {
    static func safeName(_ s: String) -> String {
        let cleaned = s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return String(cleaned.prefix(40))
    }

    static func pickAttachments(for id: UUID) {
        NSApp.activate()
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        p.canChooseDirectories = false
        p.prompt = T("添加", "Add")
        if p.runModal() == .OK { MemoStore.shared.attach(p.urls, to: id) }
    }

    static func exportText(_ m: Memo) {
        NSApp.activate()
        let p = NSSavePanel()
        p.allowedContentTypes = [.plainText]
        p.nameFieldStringValue = safeName(m.title) + ".txt"
        if p.runModal() == .OK, let u = p.url {
            try? m.text.write(to: u, atomically: true, encoding: .utf8)
        }
    }

    // The note as a picture: its paper and formatted text, without the controls.
    static func exportImage(_ m: Memo, size: CGSize) {
        let text: NSAttributedString = WindowManager.shared.textView(m.id)?.textStorage
            .map { NSAttributedString(attributedString: $0) } ?? RichText.rendered(m)
        guard let data = picture(m, text: text, size: size) else { return }
        NSApp.activate()
        let p = NSSavePanel()
        p.allowedContentTypes = [.png]
        p.nameFieldStringValue = safeName(m.title) + ".png"
        if p.runModal() == .OK, let u = p.url { try? data.write(to: u) }
    }

    static func picture(_ m: Memo, text: NSAttributedString, size: CGSize) -> Data? {
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current = ctx
        let rect = NSRect(origin: .zero, size: size)
        let path = NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16)
        func lift(_ x: Double) -> Double { x + (1 - x) * 0.4 }
        let c = m.color.rgb
        let top = NSColor(srgbRed: lift(c.r), green: lift(c.g), blue: lift(c.b), alpha: 1)
        NSGradient(starting: m.color.nsColor, ending: top)?.draw(in: path, angle: 90)
        let box = NSRect(x: 20, y: 16, width: size.width - 40, height: size.height - headerHeight - 16)
        text.draw(with: box, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    // Every note that is not deleted, as one text file.
    static func exportAll() {
        let memos = MemoStore.shared.memos.filter { !$0.isDeleted }.sorted { $0.created < $1.created }
        let body = memos.map { m in
            let tag = m.archived ? T("（已归档）", " (archived)") : ""
            return "\(m.title)\(tag)\n\(m.updated.formatted(date: .abbreviated, time: .shortened))\n\n\(m.text)"
        }.joined(separator: "\n\n——————————\n\n")
        NSApp.activate()
        let p = NSSavePanel()
        p.allowedContentTypes = [.plainText]
        p.nameFieldStringValue = T("便利贴.txt", "Notes.txt")
        if p.runModal() == .OK, let u = p.url { try? body.write(to: u, atomically: true, encoding: .utf8) }
    }
}
