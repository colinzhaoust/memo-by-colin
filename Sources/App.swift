import AppKit
import ServiceManagement
import SwiftUI

@main
struct BianlitieApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra(T("便利贴", "Memo by Colin"), systemImage: "note.text") {
            Button(T("新便利贴", "New Note") + "　\(HotKeys.newNoteLabel)") { WindowManager.shared.newMemo() }
            Button(T("显示所有便利贴", "All Notes")) { WindowManager.shared.showList() }
            Button(T("隐藏 / 显示便利贴", "Hide / Show Notes") + "　\(HotKeys.hideAllLabel)") { WindowManager.shared.toggleHideAll() }
            Button(T("整理便利贴", "Arrange Notes")) { WindowManager.shared.arrange() }
            Divider()
            Button(T("退出 Memo by Colin", "Quit Memo by Colin")) { NSApp.terminate(nil) }
        }

        Settings {
            SettingsView()
        }
        .commands { AppCommands() }
    }
}

// The menu bar at the top of the screen while 便利贴 is in front.
struct AppCommands: Commands {
    private func fmt(_ k: String) { WindowManager.shared.keyTextView?.runShortcut(k) }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(T("新便利贴", "New Note")) { WindowManager.shared.newMemo() }.keyboardShortcut("n")
            Button(T("显示所有便利贴", "All Notes")) { WindowManager.shared.showList() }.keyboardShortcut("l", modifiers: [.command, .shift])
            Divider()
            Button(T("导出全部便利贴…", "Export All Notes…")) { Files.exportAll() }
        }
        CommandMenu(T("格式", "Format")) {
            Button(T("字体、字号与颜色…", "Font, Size & Color…")) { fmt("⌘T") }.keyboardShortcut("t")
            Divider()
            Button(T("粗体", "Bold")) { fmt("⌘B") }.keyboardShortcut("b")
            Button(T("斜体", "Italic")) { fmt("⌘I") }.keyboardShortcut("i")
            Button(T("下划线", "Underline")) { fmt("⌘U") }.keyboardShortcut("u")
            Button(T("删除线", "Strikethrough")) { fmt("⇧⌘X") }.keyboardShortcut("x", modifiers: [.command, .shift])
            Button(T("高亮", "Highlight")) { fmt("⇧⌘H") }.keyboardShortcut("h", modifiers: [.command, .shift])
            Button(T("代码", "Code")) { fmt("⌘E") }.keyboardShortcut("e")
            Button(T("添加链接…", "Add Link…")) { fmt("⌘K") }.keyboardShortcut("k")
            Divider()
            Button(T("正文", "Body")) { fmt("⌥⌘0") }.keyboardShortcut("0", modifiers: [.command, .option])
            Button(T("大标题", "Heading 1")) { fmt("⌥⌘1") }.keyboardShortcut("1", modifiers: [.command, .option])
            Button(T("中标题", "Heading 2")) { fmt("⌥⌘2") }.keyboardShortcut("2", modifiers: [.command, .option])
            Button(T("小标题", "Heading 3")) { fmt("⌥⌘3") }.keyboardShortcut("3", modifiers: [.command, .option])
            Divider()
            Button(T("编号列表", "Numbered List")) { fmt("⇧⌘7") }.keyboardShortcut("7", modifiers: [.command, .shift])
            Button(T("圆点列表", "Bulleted List")) { fmt("⇧⌘8") }.keyboardShortcut("8", modifiers: [.command, .shift])
            Button(T("勾选清单", "Checklist")) { fmt("⇧⌘9") }.keyboardShortcut("9", modifiers: [.command, .shift])
            Button(T("打勾 / 取消打勾", "Check / Uncheck")) { fmt("⌘↩") }.keyboardShortcut(.return)
            Divider()
            Button(T("放大字号", "Bigger")) { fmt("⌘=") }.keyboardShortcut("=")
            Button(T("缩小字号", "Smaller")) { fmt("⌘-") }.keyboardShortcut("-")
            Button(T("清除格式", "Clear Formatting")) { fmt("⌘\\") }.keyboardShortcut("\\")
        }
        CommandMenu(T("便利贴", "Note")) {
            Button(T("收起 / 展开", "Collapse / Expand")) { if let id = keyMemo { WindowManager.shared.toggleCollapse(id) } }.keyboardShortcut("m")
            Button(T("置顶", "Keep on Top")) { toggle(\.pinned) }.keyboardShortcut("p", modifiers: [.command, .option])
            Button(T("锁定", "Lock")) { toggle(\.locked) }
            Divider()
            Button(T("隐藏 / 显示所有便利贴", "Hide / Show All Notes")) { WindowManager.shared.toggleHideAll() }
            Button(T("整理便利贴", "Arrange Notes")) { WindowManager.shared.arrange() }
            Button(T("把便利贴都放到最前面", "Bring All to Front")) { WindowManager.shared.bringAllToFront() }
        }
    }

    private var keyMemo: UUID? { (NSApp.keyWindow as? MemoWindow)?.memoID }

    private func toggle(_ kp: WritableKeyPath<Memo, Bool>) {
        guard let id = keyMemo else { return }
        MemoStore.shared.update(id, touch: false) { $0[keyPath: kp].toggle() }
    }
}

struct SettingsView: View {
    var body: some View {
        TabView {
            Form {
                Section {
                    LanguagePicker()
                }
                Section {
                    DimToggle()
                    LoginToggle()
                }
                Section(T("在任何应用里", "Anywhere on your Mac")) {
                    LabeledContent(T("新便利贴", "New note"), value: HotKeys.newNoteLabel)
                    LabeledContent(T("隐藏 / 显示全部便利贴", "Hide / show all notes"), value: HotKeys.hideAllLabel)
                }
            }
            .formStyle(.grouped)
            .tabItem { Label(T("通用", "General"), systemImage: "gearshape") }

            ShortcutSheet()
                .tabItem { Label(T("快捷键", "Shortcuts"), systemImage: "keyboard") }
        }
        .frame(width: 480, height: 500)
    }
}

struct LanguagePicker: View {
    @StateObject private var lang = Box(L10n.stored)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker(T("语言", "Language"), selection: $lang.value) {
                Text(T("跟随系统", "Same as system")).tag(AppLanguage.system)
                Text("中文").tag(AppLanguage.zh)
                Text("English").tag(AppLanguage.en)
            }
            if lang.value != L10n.stored {
                HStack {
                    Text(T("重新打开后生效", "Takes effect after reopening")).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(T("现在重新打开", "Reopen Now")) {
                        L10n.stored = lang.value
                        Relaunch.now()
                    }
                }
            }
        }
    }
}

@MainActor
enum Relaunch {
    static func now() {
        MemoStore.shared.saveNow()
        let path = Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$0\"", path]
        try? p.run()
        NSApp.terminate(nil)
    }
}

struct ShortcutSheet: View {
    private var rows: [(String, String)] {
        [
            ("⌘B / ⌘I / ⌘U", T("粗体 / 斜体 / 下划线", "Bold / italic / underline")),
            ("⇧⌘X", T("删除线", "Strikethrough")),
            ("⇧⌘H", T("高亮", "Highlight")),
            ("⌘E", T("代码", "Code")),
            ("⌘K", T("添加或编辑链接（选中文字后粘贴网址也行）", "Add or edit a link (or paste a URL over selected text)")),
            ("⌥⌘1 / 2 / 3 / 0", T("大 / 中 / 小标题 / 正文", "Heading 1 / 2 / 3 / body")),
            ("⇧⌘7 / 8 / 9", T("编号 / 圆点 / 勾选列表", "Numbered / bulleted / check list")),
            ("⌘↩", T("打勾或取消", "Check or uncheck")),
            ("Tab / ⇧Tab", T("列表缩进 / 取消缩进", "Indent / outdent a list item")),
            ("⌘= / ⌘-", T("放大 / 缩小字号", "Bigger / smaller text")),
            ("⌘\\", T("清除格式", "Clear formatting")),
            ("⌘T", T("字体、字号与颜色", "Font, size and color")),
            ("⌘1 … ⌘9", T("换颜色", "Note color")),
            (T("⌘M 或双击顶部", "⌘M or double-click the top"), T("收起 / 展开", "Collapse / expand")),
            ("⌘N", T("新便利贴", "New note")),
            (T("- 空格 / [] 空格", "- space / [] space"), T("圆点 / 勾选框", "Bullet / checkbox")),
            (T("# 空格 / ## / ###", "# space / ## / ###"), T("标题", "Headings")),
            (T("**字** / *字* / `字` / ~~字~~", "**x** / *x* / `x` / ~~x~~"), T("粗体 / 斜体 / 代码 / 删除线", "Bold / italic / code / strikethrough")),
            ("-> <- => -- >= <= !=", "→ ← ⇒ — ≥ ≤ ≠"),
        ]
    }

    var body: some View {
        List(rows, id: \.0) { r in
            HStack(alignment: .firstTextBaseline) {
                Text(r.0).font(.system(.body, design: .monospaced)).frame(width: 210, alignment: .leading)
                Text(r.1).foregroundStyle(.secondary)
            }
        }
    }
}

struct DimToggle: View {
    @StateObject private var on = Box(Prefs.dimInactive)

    var body: some View {
        Toggle(T("不用时变淡", "Fade when not in use"), isOn: Binding(get: { on.value }, set: { v in
            Prefs.dimInactive = v
            on.value = v
            WindowManager.shared.refreshAlpha()
        }))
    }
}

struct LoginToggle: View {
    @StateObject private var on = Box(SMAppService.mainApp.status == .enabled)

    var body: some View {
        Toggle(T("登录时打开", "Open at login"), isOn: Binding(get: { on.value }, set: { v in
            do {
                if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                let a = NSAlert()
                a.messageText = T("没能更改登录项", "Couldn't change the login item")
                a.informativeText = error.localizedDescription
                a.runModal()
            }
            on.value = SMAppService.mainApp.status == .enabled
            Prefs.loginWanted = on.value
        }))
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        MainActor.assumeIsolated {
            // Keep "open at login" pointing at this copy of the app (it was renamed and moved once).
            if Prefs.loginWanted { try? SMAppService.mainApp.register() }
            FontCatalog.activateFonts(Set(MemoStore.shared.memos.map(\.font)))
            WindowManager.shared.restore()
            if let dir = ProcessInfo.processInfo.environment["BLT_SNAPSHOT_DIR"] {
                Snapshot.run(to: dir)
            } else {
                HotKeys.shared.register()
            }
        }
    }

    // Clicking the Dock icon (or opening the app again) brings the notes back, or shows the list if none are open.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated {
            if WindowManager.shared.hasOpenNotes { WindowManager.shared.bringAllToFront() } else { WindowManager.shared.showList() }
        }
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ n: Notification) {
        MainActor.assumeIsolated { MemoStore.shared.saveNow() }
    }
}

// Test aid: draw every window into PNGs, then quit. Used with BLT_DATA_DIR.
@MainActor
enum Snapshot {
    static func run(to dir: String) {
        WindowManager.shared.showList()
        let env = ProcessInfo.processInfo.environment
        if env["BLT_SNAPSHOT_NOPANEL"] == nil,
           let m = MemoStore.shared.memos.first(where: { $0.isOpen && !$0.collapsed && !$0.archived && !$0.isDeleted }) {
            if let f = env["BLT_SNAPSHOT_SETFONT"] {
                MemoStore.shared.update(m.id, touch: false) {
                    $0.font = f
                    $0.fontSize = 22
                }
            }
            WindowManager.shared.showFormat(m.id)
            let size = WindowManager.shared.size(of: m.id)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                MainActor.assumeIsolated {
                    if let data = Files.picture(m, text: RichText.rendered(m), size: size) {
                        try? data.write(to: URL(fileURLWithPath: "\(dir)/export.png"))
                    }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            MainActor.assumeIsolated {
                for (i, w) in NSApp.windows.enumerated() where w.isVisible {
                    // Always 2x, whatever the screen, so README images are sharp.
                    guard let v = w.contentView, v.bounds.width > 1,
                          let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * 2), pixelsHigh: Int(v.bounds.height * 2),
                                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                    rep.size = v.bounds.size
                    v.cacheDisplay(in: v.bounds, to: rep)
                    let isPanel = String(describing: type(of: w)).contains("Popover")
                    let name = (isPanel ? "panel" : (w.title.isEmpty ? "window" : w.title)).replacingOccurrences(of: "/", with: "-")
                    try? rep.representation(using: .png, properties: [:])?
                        .write(to: URL(fileURLWithPath: "\(dir)/\(i)-\(name).png"))
                }
                NSApp.terminate(nil)
            }
        }
    }
}
