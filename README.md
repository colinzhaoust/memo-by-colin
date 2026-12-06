<div align="center">

<img src="docs/screenshots/icon.png" width="104" alt="Memo by Colin icon">

# Memo by Colin

**Sticky notes for your Mac desktop, with rich text, checklists and the shortcuts you already know.**

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white)
![No dependencies](https://img.shields.io/badge/dependencies-none-6c9)
![Offline](https://img.shields.io/badge/network-none-8a8)

English · [中文](#中文说明)

<img src="docs/screenshots/hero.png" width="860" alt="Five sticky notes on a desktop: a weekly plan, a grocery checklist, ideas in a serif font, a collapsed flight note and a reminder">

</div>

<br>

Each note is a small rounded window that floats on your desktop. You write in it the way you write in Notion or Google Docs, and it stays out of the way until you need it. There is no account and no subscription, and the app makes no network calls: your notes stay on your Mac.

## Highlights

<table>
<tr>
<td width="33%" valign="top">

**Write naturally**<br>
<sub>⌘B, ⌘I, ⌘K, headings and lists work as they do in Docs and Notion. Type `->`, `- ` or `**bold**` and the text formats itself.</sub>

</td>
<td width="33%" valign="top">

**Checklists that behave**<br>
<sub>Click a box to tick it. Return continues the list, and an empty item ends it. Ticked items fade and strike through.</sub>

</td>
<td width="33%" valign="top">

**Make it yours**<br>
<sub>14 paper colours and about 40 fonts, each shown in itself, including Chinese and handwriting faces. Text can scale with the note.</sub>

</td>
</tr>
<tr>
<td valign="top">

**Stays out of the way**<br>
<sub>Double-click the top of a note to fold it into one line. Notes not in use fade. ⌃⌥S hides every note at once.</sub>

</td>
<td valign="top">

**Keeps everything**<br>
<sub>All notes are in one searchable list, with an archive. Deleted notes wait 30 days in *Recently Deleted*.</sub>

</td>
<td valign="top">

**Small and native**<br>
<sub>Plain Swift with no dependencies, under 1 MB, Apple silicon and Intel. The interface is in English or Chinese.</sub>

</td>
</tr>
</table>

## A closer look

<div align="center">
<img src="docs/screenshots/panels.png" width="640" alt="The Aa panel: text styles, size presets, colours, and a font list where every font is shown in itself">
<br><sub>The <b>Aa</b> panel: styles, sizes and colours on one page, and fonts on the other.</sub>
<br><br>
<img src="docs/screenshots/list.png" width="640" alt="The All Notes window with search, archive and recently deleted">
<br><sub><b>All Notes</b>: every note in one place, with an archive and a 30-day trash.</sub>
</div>

## Shortcuts

<table>
<tr>
<td valign="top" width="50%">

**Notes**

| Keys | Action |
|---|---|
| <kbd>⌘</kbd><kbd>N</kbd> | New note |
| <kbd>⌘</kbd><kbd>M</kbd> or double-click the top | Collapse / expand |
| <kbd>⌘</kbd><kbd>T</kbd> | Font, size and colour |
| <kbd>⌘</kbd><kbd>1</kbd> … <kbd>⌘</kbd><kbd>9</kbd> | Paper colour |
| <kbd>⌘</kbd><kbd>=</kbd> <kbd>⌘</kbd><kbd>-</kbd> | Bigger / smaller text |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>N</kbd> | New note, from any app |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>S</kbd> | Hide / show all notes, from any app |

</td>
<td valign="top" width="50%">

**Formatting**

| Keys | Action |
|---|---|
| <kbd>⌘</kbd><kbd>B</kbd> <kbd>⌘</kbd><kbd>I</kbd> <kbd>⌘</kbd><kbd>U</kbd> | Bold, italic, underline |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>X</kbd> | Strikethrough |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>H</kbd> | Highlight |
| <kbd>⌘</kbd><kbd>E</kbd> | Code |
| <kbd>⌘</kbd><kbd>K</kbd> | Link |
| <kbd>⌥</kbd><kbd>⌘</kbd><kbd>1</kbd> – <kbd>3</kbd> | Headings (<kbd>0</kbd> for body) |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>7</kbd> <kbd>8</kbd> <kbd>9</kbd> | Numbered, bulleted, check list |
| <kbd>⌘</kbd><kbd>Return</kbd> | Tick / untick |
| <kbd>⌘</kbd><kbd>\</kbd> | Clear formatting |

</td>
</tr>
</table>

**As you type:**

| Type | Get | Type | Get |
|---|---|---|---|
| `- ` at line start | • bullet | `**word**` | **bold** |
| `[] ` at line start | ☐ checkbox | `*word*` | *italic* |
| `# `, `## `, `### ` | headings | `` `word` `` | `code` |
| `->` `<-` `=>` | → ← ⇒ | `~~word~~` | ~~strike~~ |
| `--` `>=` `<=` `!=` | — ≥ ≤ ≠ | | |

## Install

You need macOS 15 or later and Apple's Command Line Tools. Xcode itself is not needed.

```bash
xcode-select --install          # once, if you don't have the tools yet
git clone https://github.com/colinzhaoust/memo-by-colin.git
cd memo-by-colin
./build.sh
```

`build.sh` compiles one app for both Apple silicon and Intel, signs it for your Mac, and installs **Memo by Colin** to `/Applications`. To open it automatically, turn on *Open at login* in Settings (⌘,).

## Share it with a friend

```bash
./package.sh
```

This writes `~/Desktop/Memo-by-Colin.zip`, which holds the app and a short note on how to open it. Your notes are not inside the app, so nothing personal goes with it.

The app is not notarized by Apple, so macOS blocks the first launch on another Mac. Your friend opens **System Settings → Privacy & Security** and clicks **Open Anyway**. Or they run this once:

```bash
xattr -dr com.apple.quarantine "/Applications/Memo by Colin.app"
```

<details>
<summary><b>Working on the code</b></summary>
<br>

Plain Swift, SwiftUI and AppKit, built with `swiftc` and no project file.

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

- **Where notes live.** `~/Library/Application Support/Bianlitie/memos.json`, plus `attachments/<note id>/`. Formatting is stored as meaning (bold, heading, link) rather than as fonts, so changing a note's font never loses formatting.
- **No `@State`.** The Command Line Tools ship without SwiftUI's macro plugin, so use `@StateObject` with `Box` (in `Model.swift`) instead.
- **Interface text comes in pairs:** `T("中文", "English")`.
- **Screenshots.** `Tools/make_screenshots.sh` rebuilds every image in this README from `Tools/demo/memos.json`. It runs the app's snapshot mode (`BLT_DATA_DIR`, `BLT_SNAPSHOT_DIR`) on a throwaway copy, so your own notes are never touched.

</details>

<details id="中文说明">
<summary><b>中文说明</b></summary>
<br>

**Memo by Colin** 是一个 macOS 原生的桌面便利贴应用。每张便利贴都是一个圆角小窗口，浮在桌面上。不用注册，没有订阅，也不联网，数据只存在你自己的 Mac 上。

- **写起来顺手**：⌘B、⌘I、⌘K、标题、列表都和 Google Docs、Notion 一样。输入 `->`、`- `、`**粗体**` 会自动转换格式。
- **清单**：点 ☐ 打勾；回车续上列表，在空的一项上回车结束列表。
- **字体和颜色**：14 种纸色。约 40 种字体，在选择列表里用各自的字体显示，包括苹果自带的中文字体，第一次使用时自动下载。字号可以设成跟随便利贴大小缩放。
- **不打扰**：双击便利贴顶部，它会收起成一行。不用的便利贴会自动变淡；按 ⌃⌥S 一键隐藏全部。
- **不丢东西**：所有便利贴都在一个可以搜索的列表里，可以归档；删除的便利贴在「最近删除」里保留 30 天。
- **界面语言**：在设置（⌘,）里切换中文 / English。

**安装**：先装好命令行工具（`xcode-select --install`），然后在项目文件夹里运行 `./build.sh`。

**分享给朋友**：运行 `./package.sh`，桌面上会生成一个压缩包。朋友第一次打开时，在「系统设置 → 隐私与安全性」里点「仍要打开」就行。

</details>

<br>

<div align="center"><sub>Made by Colin.</sub></div>
