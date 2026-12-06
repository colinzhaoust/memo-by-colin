# Memo by Colin

A small, native desktop sticky-note app for macOS. Each note is its own rounded window that floats on your desktop. Notes support light rich text, checklists and Notion-style typing shortcuts. The app has no subscription and makes no network calls; your notes stay on your Mac.

The app installs as **Memo Premium**.

<p>
  <img src="docs/screenshots/note.png" width="300" alt="A note with a heading, a checklist, a highlight and a link">
  <img src="docs/screenshots/style-panel.png" width="250" alt="The style panel: text styles, size presets and colours">
  <img src="docs/screenshots/font-panel.png" width="250" alt="The font panel, each font shown in itself">
</p>

## What it does

- **Notes on the desktop.** Hover a note to show ✕ (close; it stays in the list), **Aa** (styles, size, colour, font) and **⋯** (everything else). Double-click the top of a note, or press ⌘M, to collapse it to one line.
- **Rich text with familiar shortcuts.** These follow Google Docs and Notion:
  - ⌘B, ⌘I, ⌘U for bold, italic and underline; ⇧⌘X strikethrough; ⇧⌘H highlight; ⌘E code; ⌘\ clears formatting.
  - ⌘K adds a link. Pasting a URL over selected text also links it.
  - ⌥⌘1, 2 and 3 make headings; ⌥⌘0 returns to body text.
  - ⇧⌘7, 8 and 9 make numbered, bulleted and check lists.
- **Formatting as you type.** `->` becomes →, and `--` becomes —. At the start of a line, `- ` makes a bullet, `[] ` a checkbox and `# ` a heading. `**bold**`, `*italic*`, `` `code` `` and `~~strike~~` format when you type the closing mark.
- **Checklists.** Click a ☐ to tick it, or press ⌘↩. Return continues a list, and Return on an empty item ends it. Tab and ⇧Tab indent.
- **Fonts and sizes.** About 40 fonts, shown in themselves: system, Chinese, English and handwriting. Apple's downloadable Chinese fonts (Yuanti, Xingkai, Hannotate and others) download on first use. Pick a size from presets (12–48), or turn on *Scale text with the note* so text grows and shrinks as you resize the note.
- **14 paper colours** (⌘1–⌘9 for the first nine), seven size presets, keep-on-top, show on all desktops, lock, hide while screen sharing.
- **Attachments, share and export.** Drop in files or images, share text, and export a note as text or as a picture.
- **All notes in one place.** Search, archive, and *Recently Deleted*, where deleted notes stay for 30 days.
- **Shortcuts anywhere on your Mac.** ⌃⌥N makes a new note; ⌃⌥S hides or shows all notes.
- **Chinese or English interface.** Choose in Settings (⌘,); by default it follows the system.

<img src="docs/screenshots/all-notes.png" width="520" alt="The All Notes window">

## Install

Requirements: macOS 15 or later, and Apple's Command Line Tools (`xcode-select --install`). Xcode itself is not needed.

```bash
git clone https://github.com/colinzhaoust/memo-by-colin.git
cd memo-by-colin
./build.sh
```

`build.sh` compiles a universal app for Apple silicon and Intel, signs it for your own Mac, and installs it to `/Applications/Memo Premium.app`.

### Sharing a build

```bash
./package.sh
```

This writes `~/Desktop/Memo-Premium.zip`: the app plus a short note, in Chinese and English, on how to open it. Your notes are not inside the app, so nothing personal is shared.

The app is not notarized by Apple, so the first launch on another Mac is blocked once. To allow it, open System Settings → Privacy & Security and click **Open Anyway**. Or run this once in Terminal:

```bash
xattr -dr com.apple.quarantine "/Applications/Memo Premium.app"
```

## Where notes live

`~/Library/Application Support/Bianlitie/memos.json` holds every note; `attachments/<note id>/` holds copies of attached files. Formatting is stored as meaning (bold, heading, link) rather than as fonts, so changing a note's font or size never loses formatting.

## Working on the code

Plain Swift, SwiftUI and AppKit, in `Sources/`:

| File | What it holds |
|---|---|
| `App.swift` | App entry, menus, Settings, the shortcut list |
| `Windows.swift` | Note windows, collapse, arrange, hide all, trash, export |
| `MemoView.swift` | A note's content: header, menu, attachments |
| `NoteTextView.swift` | The editor: shortcuts, typing rules, lists, links, the thin scroll bar |
| `RichText.swift` | Stored runs ↔ attributed text, and drawing |
| `FormatPanel.swift` | The Aa panel |
| `Fonts.swift` | The font list, downloads, bold and italic fallbacks |
| `ListView.swift` | The All Notes window |
| `Model.swift`, `Store.swift` | Notes, colours, sizes, saving |
| `L10n.swift`, `HotKeys.swift` | Interface language, global shortcuts |

Notes for changing the code:

- **No `@State`.** The Command Line Tools ship without SwiftUI's macro plugin, so `@State` will not compile. Use `@StateObject` with `Box` (in `Model.swift`).
- **Interface text comes in pairs:** `T("中文", "English")`.
- **Testing without your real notes.** Set `BLT_DATA_DIR=<folder>` and `BLT_SNAPSHOT_DIR=<folder>`, then run the binary inside the app. It draws every window to a PNG and quits. `BLT_SNAPSHOT_SETFONT=<font id>` changes the first note's font the way the panel does. `BLT_SNAPSHOT_PAGE=1` opens the panel's Font page.

---

## 中文简介

一个 macOS 原生的桌面便利贴应用：每张便利贴都是一个圆角小窗口，浮在桌面上。没有订阅，不联网，数据只存在你自己的 Mac 上。

主要功能：

- **格式和快捷键**：常用快捷键和 Google Docs、Notion 一样，边打字边自动转换格式。
- **清单**：点 ☐ 打勾，回车自动续上列表。
- **字体和字号**：约 40 种字体，在选择列表里用各自的字体显示；字号可以设成跟随便利贴大小缩放。
- **外观和窗口**：14 种颜色；双击便利贴顶部收起；置顶；在所有桌面显示；锁定。
- **附件和导出**：可以添加附件，分享，导出成文本或图片。
- **管理**：所有便利贴集中在一个列表里，可以归档；删除的便利贴在「最近删除」里保留 30 天。
- **全局快捷键**：在任何应用里按 ⌃⌥N 新建便利贴，⌃⌥S 隐藏或显示全部。
- **界面语言**：中文和英文可以在设置里切换。

**安装**：先装好命令行工具（`xcode-select --install`），然后在项目文件夹里运行 `./build.sh`。

**分享给朋友**：运行 `./package.sh`，会在桌面生成一个压缩包。朋友第一次打开时，需要在「系统设置 → 隐私与安全性」里点「仍要打开」。
