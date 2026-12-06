import AppKit
import Carbon.HIToolbox
import SwiftUI

// The note's editor, bridged into SwiftUI. Content is read from and written to MemoStore.
struct NoteTextView: NSViewRepresentable {
    let memoID: UUID
    var focusOnAppear: Bool
    var styleKey: String = "" // changes whenever font, size, colour or lock change, so SwiftUI calls updateNSView

    func makeCoordinator() -> Coordinator { Coordinator(memoID) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.verticalScroller = ThinScroller()
        scroll.scrollerStyle = .overlay
        if ProcessInfo.processInfo.environment["BLT_SNAPSHOT_SCROLLBAR"] != nil {
            scroll.scrollerStyle = .legacy // test aid: keep the bar visible for screenshots
            scroll.autohidesScrollers = false
        }
        scroll.borderType = .noBorder

        let tv = NoteNSTextView(usingTextLayoutManager: false)
        tv.memoID = memoID
        tv.minSize = .zero
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.lineFragmentPadding = 5
        tv.textContainerInset = NSSize(width: 0, height: 2)
        tv.delegate = context.coordinator
        tv.drawsBackground = false
        tv.isRichText = true
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.usesFontPanel = false
        tv.isContinuousSpellCheckingEnabled = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = true
        tv.insertionPointColor = .black
        tv.linkTextAttributes = [
            .foregroundColor: NSColor(srgbRed: 0.10, green: 0.30, blue: 0.75, alpha: 1),
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand,
        ]
        scroll.documentView = tv
        if let m = MemoStore.shared.memo(memoID) {
            tv.load(m)
            context.coordinator.lastText = tv.string
        }
        WindowManager.shared.register(tv, for: memoID)
        if focusOnAppear {
            DispatchQueue.main.async {
                tv.window?.makeFirstResponder(tv)
                tv.setSelectedRange(NSRange(location: (tv.string as NSString).length, length: 0))
            }
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let tv = scroll.documentView as? NoteNSTextView, let m = MemoStore.shared.memo(memoID) else { return }
        tv.isEditable = !m.locked
        if tv.hasMarkedText() { return } // mid-composition (pinyin etc.): leave everything alone
        if m.text != tv.string && m.text != context.coordinator.lastText {
            tv.load(m) // changed outside this editor
            context.coordinator.lastText = tv.string
        } else {
            tv.updateStyle(from: m)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let id: UUID
        var lastText = ""
        init(_ id: UUID) { self.id = id }

        func textDidChange(_ n: Notification) {
            guard let tv = n.object as? NoteNSTextView else { return }
            if !tv.hasMarkedText() { tv.renderAll() }
            lastText = tv.string
            tv.save()
        }

        func textView(_ tv: NSTextView, doCommandBy sel: Selector) -> Bool {
            (tv as? NoteNSTextView)?.handleCommand(sel) ?? false
        }

        func textViewDidChangeSelection(_ n: Notification) {
            (n.object as? NoteNSTextView)?.refreshTypingFont()
        }
    }
}

// A slim, soft scroll bar whose thickness follows the note's size (3–6 pt), shown only while scrolling.
final class ThinScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }

    override class func scrollerWidth(for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style) -> CGFloat { 10 }

    private var thickness: CGFloat {
        let w = superview?.bounds.width ?? 300
        return min(6, max(3, w / 80))
    }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

    override func drawKnob() {
        let k = rect(for: .knob)
        guard k.height > 0 else { return }
        let t = thickness
        let r = NSRect(x: bounds.maxX - t - 2, y: k.minY + 2, width: t, height: max(t * 2, k.height - 4))
        NSColor(white: 0, alpha: 0.28).setFill()
        NSBezierPath(roundedRect: r, xRadius: t / 2, yRadius: t / 2).fill()
    }
}

enum ListKind { case bullet, numbered, check }

enum ListPrefix {
    // The marker at the start of the line and the marker the next line should get.
    static func parse(_ line: String) -> (String, String)? {
        let indent = String(line.prefix { $0 == " " || $0 == "\t" })
        let rest = line.dropFirst(indent.count)
        for (mark, next) in [("☐ ", "☐ "), ("☑ ", "☐ "), ("• ", "• "), ("- ", "- "), ("* ", "* ")] where rest.hasPrefix(mark) {
            return (indent + mark, indent + next)
        }
        let digits = rest.prefix { $0.isNumber }
        if !digits.isEmpty, let n = Int(digits), rest.dropFirst(digits.count).hasPrefix(". ") {
            return (indent + "\(n). ", indent + "\(n + 1). ")
        }
        return nil
    }
}

final class NoteNSTextView: NSTextView {
    var memoID = UUID()
    private var style = RenderStyle(font: FontCatalog.system, size: 17, paper: .yellow)
    private var baseSize: CGFloat = 17
    private var autoScale = false
    private var scaleRef: CGFloat?
    private var renderedWidth: CGFloat = 0

    // MARK: content

    func load(_ m: Memo) {
        applySettings(m)
        textStorage?.setAttributedString(RichText.attributed(from: m.contentRuns))
        renderAll()
    }

    func save() {
        guard let storage = textStorage else { return }
        let runs = RichText.runs(from: storage)
        let text = string
        MemoStore.shared.update(memoID) {
            $0.runs = runs
            $0.text = text
        }
    }

    private func applySettings(_ m: Memo) {
        baseSize = CGFloat(m.fontSize)
        autoScale = m.autoScale
        scaleRef = m.scaleRef.map { CGFloat($0) }
        style = RenderStyle(font: FontCatalog.option(m.font), size: effectiveSize, paper: m.color)
    }

    func updateStyle(from m: Memo) {
        let before = style
        applySettings(m)
        if style != before { renderAll() }
    }

    var textAreaWidth: CGFloat { bounds.width }
    var scale: CGFloat { baseSize > 0 ? style.size / baseSize : 1 }

    // With autoScale, the text size follows the width of the text area.
    private var effectiveSize: CGFloat {
        guard autoScale, let ref = scaleRef, ref > 10, bounds.width > 10 else { return baseSize }
        return max(6, baseSize * bounds.width / ref)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if autoScale && abs(newSize.width - renderedWidth) > 0.5 && textStorage != nil {
            let s = effectiveSize
            if abs(s - style.size) > 0.05 {
                style.size = s
                renderAll()
            }
        }
    }

    func renderAll() {
        guard let storage = textStorage else { return }
        renderedWidth = bounds.width
        RichText.render(storage, style: style)
        refreshTypingFont()
    }

    // Keep what the user toggled for the next characters, with the right concrete font.
    func refreshTypingFont() {
        var t = typingAttributes
        t.removeValue(forKey: .link)
        t.removeValue(forKey: .bltAutoLink)
        for k in [NSAttributedString.Key.obliqueness, .strokeWidth, .underlineStyle, .strikethroughStyle, .strikethroughColor, .backgroundColor, .baselineOffset] {
            t.removeValue(forKey: k)
        }
        for (k, v) in RichText.visual(for: t, style: style) { t[k] = v }
        typingAttributes = t
    }

    // MARK: shortcuts

    private func shortcutName(_ e: NSEvent) -> String {
        let m = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var s = ""
        if m.contains(.control) { s += "⌃" }
        if m.contains(.option) { s += "⌥" }
        if m.contains(.shift) { s += "⇧" }
        if m.contains(.command) { s += "⌘" }
        let keys: [Int: String] = [
            kVK_ANSI_B: "B", kVK_ANSI_I: "I", kVK_ANSI_U: "U", kVK_ANSI_X: "X", kVK_ANSI_E: "E", kVK_ANSI_H: "H",
            kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_T: "T", kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2",
            kVK_ANSI_3: "3", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9", kVK_Return: "↩", kVK_ANSI_KeypadEnter: "↩",
            kVK_ANSI_Backslash: "\\", kVK_ANSI_Period: ".", kVK_ANSI_Comma: ",", kVK_ANSI_Equal: "=", kVK_ANSI_Minus: "-",
        ]
        return s + (keys[Int(e.keyCode)] ?? "?")
    }

    // Returns true when the shortcut was one of ours. Also used by the 格式 menu and the format panel.
    @discardableResult
    func runShortcut(_ k: String) -> Bool {
        if !isEditable && k != "⌘T" { return false }
        switch k {
        case "⌘B": toggle(.bltBold)
        case "⌘I": toggle(.bltItalic)
        case "⌘U": toggle(.bltUnderline)
        case "⇧⌘X": toggle(.bltStrike)
        case "⌘E": toggle(.bltCode)
        case "⇧⌘H": toggle(.bltHighlight)
        case "⌘K": editLink()
        case "⌥⌘1": setHeading(1)
        case "⌥⌘2": setHeading(2)
        case "⌥⌘3": setHeading(3)
        case "⌥⌘0": setHeading(0)
        case "⇧⌘7": toggleList(.numbered)
        case "⇧⌘8": toggleList(.bullet)
        case "⇧⌘9", "⇧⌘L": toggleList(.check)
        case "⌘↩": toggleChecked()
        case "⌘\\": clearFormatting()
        case "⇧⌘.", "⌘=": bumpSize(+1)
        case "⇧⌘,", "⌘-": bumpSize(-1)
        case "⌘T": WindowManager.shared.showFormat(memoID)
        default: return false
        }
        return true
    }

    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: e) }
        if runShortcut(shortcutName(e)) { return true }
        return super.performKeyEquivalent(with: e)
    }

    // MARK: inline styles

    func isOn(_ key: NSAttributedString.Key) -> Bool {
        let r = selectedRange()
        if r.length == 0 { return typingAttributes[key] != nil }
        var all = true
        textStorage?.enumerateAttribute(key, in: r) { v, _, stop in
            if v == nil { all = false; stop.pointee = true }
        }
        return all
    }

    func toggle(_ key: NSAttributedString.Key) {
        guard isEditable, let storage = textStorage else { return }
        let r = selectedRange()
        let on = isOn(key)
        if r.length == 0 {
            var t = typingAttributes
            t[key] = on ? nil : true
            typingAttributes = t
            refreshTypingFont()
            return
        }
        guard shouldChangeText(in: r, replacementString: nil) else { return }
        if on { storage.removeAttribute(key, range: r) } else { storage.addAttribute(key, value: true, range: r) }
        didChangeText()
    }

    func clearFormatting() {
        guard isEditable, let storage = textStorage else { return }
        let r = selectedRange()
        let keys: [NSAttributedString.Key] = [.bltBold, .bltItalic, .bltUnderline, .bltStrike, .bltCode, .bltHighlight, .bltHeading, .link]
        if r.length == 0 {
            var t = typingAttributes
            keys.forEach { t.removeValue(forKey: $0) }
            typingAttributes = t
            refreshTypingFont()
            return
        }
        guard shouldChangeText(in: r, replacementString: nil) else { return }
        keys.forEach { storage.removeAttribute($0, range: r) }
        didChangeText()
    }

    private func paragraphRange() -> NSRange {
        (string as NSString).paragraphRange(for: selectedRange())
    }

    func setHeading(_ level: Int) {
        guard isEditable, let storage = textStorage else { return }
        let r = paragraphRange()
        if r.length == 0 {
            var t = typingAttributes
            t[.bltHeading] = level > 0 ? level : nil
            typingAttributes = t
            refreshTypingFont()
            return
        }
        let current = storage.attribute(.bltHeading, at: r.location, effectiveRange: nil) as? Int ?? 0
        let target = current == level ? 0 : level // the same shortcut again turns it off
        guard shouldChangeText(in: r, replacementString: nil) else { return }
        if target > 0 { storage.addAttribute(.bltHeading, value: target, range: r) } else { storage.removeAttribute(.bltHeading, range: r) }
        didChangeText()
    }

    func headingLevel() -> Int {
        guard let storage = textStorage, storage.length > 0 else { return typingAttributes[.bltHeading] as? Int ?? 0 }
        let r = paragraphRange()
        if r.length == 0 { return typingAttributes[.bltHeading] as? Int ?? 0 }
        return storage.attribute(.bltHeading, at: min(r.location, storage.length - 1), effectiveRange: nil) as? Int ?? 0
    }

    func bumpSize(_ delta: Double) {
        MemoStore.shared.update(memoID, touch: false) { $0.fontSize = min(72, max(8, $0.fontSize + delta)) }
    }

    // MARK: links

    func editLink() {
        guard isEditable, let storage = textStorage else { return }
        var r = selectedRange()
        var current: URL?
        if storage.length > 0 {
            let probe = min(r.location, storage.length - 1)
            var eff = NSRange()
            if let v = storage.attribute(.link, at: probe, effectiveRange: &eff) {
                current = (v as? URL) ?? URL(string: v as? String ?? "")
                if r.length == 0 { r = eff }
            }
        }
        let a = NSAlert()
        a.messageText = current == nil ? T("添加链接", "Add Link") : T("编辑链接", "Edit Link")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.placeholderString = "https://"
        if let current {
            field.stringValue = current.absoluteString
        } else if let clip = NSPasteboard.general.string(forType: .string), clip.hasPrefix("http") {
            field.stringValue = clip
        }
        a.accessoryView = field
        a.addButton(withTitle: T("好", "OK"))
        a.addButton(withTitle: T("取消", "Cancel"))
        if current != nil { a.addButton(withTitle: T("移除链接", "Remove Link")) }
        a.window.initialFirstResponder = field
        let resp = a.runModal()
        window?.makeFirstResponder(self)
        if resp == .alertFirstButtonReturn {
            var s = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !s.isEmpty else { return }
            if !s.contains("://") && !s.hasPrefix("mailto:") { s = "https://" + s }
            guard let url = URL(string: s) else { NSSound.beep(); return }
            if r.length == 0 {
                var attrs = typingAttributes
                attrs[.link] = url
                let ins = NSAttributedString(string: s, attributes: attrs)
                if shouldChangeText(in: r, replacementString: s) {
                    storage.replaceCharacters(in: r, with: ins)
                    didChangeText()
                    setSelectedRange(NSRange(location: r.location + (s as NSString).length, length: 0))
                }
            } else if shouldChangeText(in: r, replacementString: nil) {
                storage.addAttribute(.link, value: url, range: r)
                storage.removeAttribute(.bltAutoLink, range: r)
                didChangeText()
            }
        } else if resp == .alertThirdButtonReturn, shouldChangeText(in: r, replacementString: nil) {
            storage.removeAttribute(.link, range: r)
            didChangeText()
        }
    }

    // Paste is plain text; pasting a link over selected text links it (as in Notion and Docs).
    override func paste(_ sender: Any?) {
        let r = selectedRange()
        if r.length > 0, let s = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !s.contains(" "), !s.contains("\n"), s.hasPrefix("http"), let url = URL(string: s), let storage = textStorage,
           shouldChangeText(in: r, replacementString: nil) {
            storage.addAttribute(.link, value: url, range: r)
            storage.removeAttribute(.bltAutoLink, range: r)
            didChangeText()
            return
        }
        pasteAsPlainText(sender)
    }

    // MARK: lists

    private func replace(_ r: NSRange, with s: String) {
        if shouldChangeText(in: r, replacementString: s) {
            replaceCharacters(in: r, with: s)
            didChangeText()
        }
    }

    private func selectedLineRanges() -> [NSRange] {
        let ns = string as NSString
        let whole = ns.lineRange(for: selectedRange())
        var out: [NSRange] = []
        var loc = whole.location
        while loc < NSMaxRange(whole) {
            let r = ns.lineRange(for: NSRange(location: loc, length: 0))
            out.append(r)
            loc = NSMaxRange(r)
        }
        if out.isEmpty { out = [NSRange(location: ns.length, length: 0)] }
        return out
    }

    private func marker(of line: Substring) -> (kind: ListKind, length: Int)? {
        if line.hasPrefix("☐ ") || line.hasPrefix("☑ ") { return (.check, 2) }
        if line.hasPrefix("• ") || line.hasPrefix("- ") || line.hasPrefix("* ") { return (.bullet, 2) }
        let digits = line.prefix { $0.isNumber }
        if !digits.isEmpty, line.dropFirst(digits.count).hasPrefix(". ") { return (.numbered, digits.count + 2) }
        return nil
    }

    // ⌘⇧7 / ⌘⇧8 / ⌘⇧9: make the selected lines a numbered, bulleted or check list, or plain again.
    func toggleList(_ kind: ListKind) {
        guard isEditable else { return }
        let ns = string as NSString
        let lines = selectedLineRanges()
        let all = lines.allSatisfy { r in
            let l = ns.substring(with: r)
            return marker(of: l.dropFirst(l.prefix { $0 == " " || $0 == "\t" }.count))?.kind == kind
        }
        undoManager?.beginUndoGrouping()
        var number = lines.count
        for r in lines.reversed() {
            let line = ns.substring(with: r)
            let indent = line.prefix { $0 == " " || $0 == "\t" }.count
            let rest = line.dropFirst(indent)
            let existing = marker(of: rest)?.length ?? 0
            let at = NSRange(location: r.location + indent, length: existing)
            if all {
                replace(at, with: "")
            } else {
                switch kind {
                case .bullet: replace(at, with: "• ")
                case .check: if !(rest.hasPrefix("☐ ") || rest.hasPrefix("☑ ")) { replace(at, with: "☐ ") }
                case .numbered: replace(at, with: "\(number). ")
                }
            }
            number -= 1
        }
        undoManager?.endUndoGrouping()
    }

    // ⌘↩: tick or untick the checklist items on the selected lines.
    func toggleChecked() {
        let ns = string as NSString
        for r in selectedLineRanges().reversed() {
            let line = ns.substring(with: r)
            let indent = line.prefix { $0 == " " || $0 == "\t" }.count
            let rest = line.dropFirst(indent)
            let at = NSRange(location: r.location + indent, length: 1)
            if rest.hasPrefix("☐") { replace(at, with: "☑") } else if rest.hasPrefix("☑") { replace(at, with: "☐") }
        }
    }

    // Clicking a ☐ or ☑ at the start of a line ticks it.
    override func mouseDown(with e: NSEvent) {
        if isEditable, let lm = layoutManager, let tc = textContainer {
            var p = convert(e.locationInWindow, from: nil)
            p.x -= textContainerOrigin.x
            p.y -= textContainerOrigin.y
            let glyph = lm.glyphIndex(for: p, in: tc)
            let rect = lm.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: tc)
            let idx = lm.characterIndexForGlyph(at: glyph)
            let ns = string as NSString
            if rect.insetBy(dx: -3, dy: -2).contains(p), idx < ns.length {
                let c = ns.substring(with: NSRange(location: idx, length: 1))
                let lineStart = ns.lineRange(for: NSRange(location: idx, length: 0)).location
                let before = ns.substring(with: NSRange(location: lineStart, length: idx - lineStart))
                if (c == "☐" || c == "☑") && before.allSatisfy({ $0 == " " || $0 == "\t" }) {
                    replace(NSRange(location: idx, length: 1), with: c == "☐" ? "☑" : "☐")
                    return
                }
            }
        }
        super.mouseDown(with: e)
    }

    // Return continues a list (an empty item ends it) and leaves a heading; Tab / ⇧Tab indent list items.
    func handleCommand(_ sel: Selector) -> Bool {
        let ns = string as NSString
        let caret = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: caret.location, length: 0))
        var line = ns.substring(with: lineRange)
        if line.hasSuffix("\n") { line.removeLast() }

        if sel == #selector(NSResponder.insertNewline(_:)) {
            guard caret.length == 0 else { return false }
            let wasHeading = headingLevel() > 0
            if let (prefix, next) = ListPrefix.parse(line) {
                if line.count == prefix.count {
                    replace(NSRange(location: lineRange.location, length: (prefix as NSString).length), with: "")
                } else {
                    insertText("\n" + next, replacementRange: caret)
                }
                return true
            }
            if wasHeading {
                insertText("\n", replacementRange: caret)
                var t = typingAttributes
                t.removeValue(forKey: .bltHeading)
                typingAttributes = t
                refreshTypingFont()
                return true
            }
            return false
        }
        if sel == #selector(NSResponder.insertTab(_:)), ListPrefix.parse(line) != nil {
            replace(NSRange(location: lineRange.location, length: 0), with: "\t")
            return true
        }
        if sel == #selector(NSResponder.insertBacktab(_:)) {
            if line.hasPrefix("\t") { replace(NSRange(location: lineRange.location, length: 1), with: "") }
            return true
        }
        return false
    }

    // MARK: typing shortcuts (Notion style)

    override func insertText(_ s: Any, replacementRange: NSRange) {
        super.insertText(s, replacementRange: replacementRange)
        guard isEditable, !hasMarkedText() else { return }
        let typed = (s as? String) ?? (s as? NSAttributedString)?.string ?? ""
        if typed.count == 1 { autoformat(typed) }
    }

    private func autoformat(_ typed: String) {
        let ns = string as NSString
        let caret = selectedRange().location
        guard caret > 0, caret <= ns.length else { return }
        let lineStart = ns.lineRange(for: NSRange(location: caret - 1, length: 0)).location
        let before = ns.substring(with: NSRange(location: lineStart, length: caret - lineStart))

        // Markers at the start of a line.
        if typed == " " {
            let indent = before.prefix { $0 == " " || $0 == "\t" }.count
            let body = String(before.dropFirst(indent))
            let at = NSRange(location: lineStart + indent, length: (body as NSString).length)
            let lists = ["- ": "• ", "* ": "• ", "[] ": "☐ ", "[ ] ": "☐ ", "[x] ": "☑ "]
            if let rep = lists[body] { replace(at, with: rep); return }
            let heads = ["# ": 1, "## ": 2, "### ": 3]
            if let level = heads[body], indent == 0 {
                replace(at, with: "")
                setHeading(level)
                return
            }
        }

        // Arrows and symbols.
        let pairs = [("->", "→"), ("<-", "←"), ("=>", "⇒"), ("<=", "≤"), (">=", "≥"), ("!=", "≠"), ("--", "—")]
        for (k, v) in pairs where before.hasSuffix(k) {
            replace(NSRange(location: caret - 2, length: 2), with: v)
            return
        }

        // **bold**, *italic*, `code`, ~~strike~~ when the closing mark is typed.
        let rules: [(String, NSAttributedString.Key)] = [
            (#"\*\*([^*\n]+)\*\*$"#, .bltBold),
            (#"(?<![*\w])\*([^*\n]+)\*$"#, .bltItalic),
            (#"`([^`\n]+)`$"#, .bltCode),
            (#"~~([^~\n]+)~~$"#, .bltStrike),
        ]
        guard "*`~".contains(typed), let storage = textStorage else { return }
        for (pattern, key) in rules {
            guard let re = try? NSRegularExpression(pattern: pattern),
                  let m = re.firstMatch(in: before, range: NSRange(location: 0, length: (before as NSString).length)) else { continue }
            let whole = NSRange(location: lineStart + m.range.location, length: m.range.length)
            let inner = NSRange(location: lineStart + m.range(at: 1).location, length: m.range(at: 1).length)
            let content = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: inner))
            content.addAttribute(key, value: true, range: NSRange(location: 0, length: content.length))
            guard shouldChangeText(in: whole, replacementString: content.string) else { return }
            storage.replaceCharacters(in: whole, with: content)
            didChangeText()
            setSelectedRange(NSRange(location: whole.location + content.length, length: 0))
            var t = typingAttributes
            t.removeValue(forKey: key)
            typingAttributes = t
            refreshTypingFont()
            return
        }
    }
}
