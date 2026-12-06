import AppKit

// Rich text is stored as meaning (bold, heading, link…), not as concrete fonts. The note's font
// and size are applied when drawing, so changing the note font or zooming never loses formatting.
extension NSAttributedString.Key {
    static let bltBold = NSAttributedString.Key("blt.bold")
    static let bltItalic = NSAttributedString.Key("blt.italic")
    static let bltUnderline = NSAttributedString.Key("blt.underline")
    static let bltStrike = NSAttributedString.Key("blt.strike")
    static let bltCode = NSAttributedString.Key("blt.code")
    static let bltHighlight = NSAttributedString.Key("blt.highlight")
    static let bltHeading = NSAttributedString.Key("blt.heading") // Int 1–3
    static let bltAutoLink = NSAttributedString.Key("blt.autolink") // link found in the text, not added by hand
}

struct TextRun: Codable, Equatable {
    var t: String
    var b: Bool?
    var i: Bool?
    var u: Bool?
    var s: Bool?
    var c: Bool?
    var h: Bool?
    var hd: Int?
    var l: String?

    func sameStyle(as o: TextRun) -> Bool {
        var a = self, b = o
        a.t = ""
        b.t = ""
        return a == b
    }
}

let inkColor = NSColor(white: 0, alpha: 0.82)

struct RenderStyle: Equatable {
    var font: FontOption
    var size: CGFloat
    var paper: MemoColor
}

enum RichText {
    static let flags: [(NSAttributedString.Key, WritableKeyPath<TextRun, Bool?>)] = [
        (.bltBold, \.b), (.bltItalic, \.i), (.bltUnderline, \.u), (.bltStrike, \.s), (.bltCode, \.c), (.bltHighlight, \.h),
    ]

    static func runs(from s: NSAttributedString) -> [TextRun] {
        var out: [TextRun] = []
        let ns = s.string as NSString
        s.enumerateAttributes(in: NSRange(location: 0, length: s.length)) { a, r, _ in
            var run = TextRun(t: ns.substring(with: r))
            for (key, kp) in flags where a[key] != nil { run[keyPath: kp] = true }
            if let hd = a[.bltHeading] as? Int, hd > 0 { run.hd = hd }
            if a[.bltAutoLink] == nil, let l = a[.link] {
                run.l = (l as? URL)?.absoluteString ?? (l as? String)
            }
            if let last = out.last, last.sameStyle(as: run) {
                out[out.count - 1].t += run.t
            } else {
                out.append(run)
            }
        }
        return out
    }

    static func attributed(from runs: [TextRun]) -> NSMutableAttributedString {
        let m = NSMutableAttributedString()
        for r in runs {
            var a: [NSAttributedString.Key: Any] = [:]
            for (key, kp) in flags where r[keyPath: kp] == true { a[key] = true }
            if let hd = r.hd { a[.bltHeading] = hd }
            if let l = r.l, let u = URL(string: l) { a[.link] = u }
            m.append(NSAttributedString(string: r.t, attributes: a))
        }
        return m
    }

    static func headingFactor(_ hd: Int) -> CGFloat { [1, 1.6, 1.3, 1.12][max(0, min(hd, 3))] }

    static func highlight(for paper: MemoColor) -> NSColor {
        [.yellow, .orange, .lime, .sand].contains(paper)
            ? NSColor(srgbRed: 1, green: 0.55, blue: 0.68, alpha: 0.45)
            : NSColor(srgbRed: 1, green: 0.88, blue: 0.2, alpha: 0.6)
    }

    // Concrete attributes (font, colours, lines) for a set of meaning attributes.
    static func visual(for a: [NSAttributedString.Key: Any], style: RenderStyle) -> [NSAttributedString.Key: Any] {
        let hd = a[.bltHeading] as? Int ?? 0
        let code = a[.bltCode] != nil
        let size = style.size * headingFactor(hd) * (code ? 0.92 : 1)
        let made = FontKit.make(code ? FontCatalog.mono : style.font, size: size,
                                bold: a[.bltBold] != nil || hd > 0, italic: a[.bltItalic] != nil)
        var v: [NSAttributedString.Key: Any] = [.font: made.font, .foregroundColor: inkColor]
        if made.fakeItalic { v[.obliqueness] = 0.18 }
        if made.fakeBold { v[.strokeWidth] = -3.0 }
        if a[.bltUnderline] != nil { v[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if a[.bltStrike] != nil { v[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if a[.bltHighlight] != nil {
            v[.backgroundColor] = highlight(for: style.paper)
        } else if code {
            v[.backgroundColor] = NSColor(white: 1, alpha: 0.5)
        }
        return v
    }

    private static let visualKeys: [NSAttributedString.Key] = [
        .font, .foregroundColor, .obliqueness, .strokeWidth, .underlineStyle, .strikethroughStyle,
        .strikethroughColor, .backgroundColor, .baselineOffset, .paragraphStyle,
    ]
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    // Redraw everything from the meaning attributes. Cheap enough to run after every edit of a note.
    static func render(_ storage: NSTextStorage, style: RenderStyle) {
        let full = NSRange(location: 0, length: storage.length)
        let ns = storage.string as NSString
        storage.beginEditing()
        for k in visualKeys { storage.removeAttribute(k, range: full) }

        // Links typed as plain text become clickable; hand-made links are left alone.
        storage.enumerateAttribute(.bltAutoLink, in: full) { v, r, _ in
            if v != nil {
                storage.removeAttribute(.link, range: r)
                storage.removeAttribute(.bltAutoLink, range: r)
            }
        }
        detector?.enumerateMatches(in: storage.string, range: full) { res, _, _ in
            guard let res, let url = res.url else { return }
            var manual = false
            storage.enumerateAttribute(.link, in: res.range) { v, _, stop in
                if v != nil { manual = true; stop.pointee = true }
            }
            if !manual { storage.addAttributes([.link: url, .bltAutoLink: true], range: res.range) }
        }

        storage.enumerateAttributes(in: full) { a, r, _ in
            let v = visual(for: a, style: style)
            storage.addAttributes(v, range: r)
            // Chinese characters borrow upright glyphs even from italic fonts: slant them too.
            if a[.bltItalic] != nil && v[.obliqueness] == nil {
                let sub = ns.substring(with: r) as NSString
                for i in 0 ..< sub.length {
                    let u = sub.character(at: i)
                    if (0x2E80 ... 0x9FFF).contains(u) || (0xF900 ... 0xFAFF).contains(u) || (0xFF00 ... 0xFFEF).contains(u) {
                        storage.addAttribute(.obliqueness, value: 0.18, range: NSRange(location: r.location + i, length: 1))
                    }
                }
            }
        }

        // Paragraph spacing, and checklist lines: one font for ☐ / ☑, ticked items greyed and struck.
        let body = NSMutableParagraphStyle()
        body.lineSpacing = 2
        var loc = 0
        while loc < ns.length {
            let line = ns.lineRange(for: NSRange(location: loc, length: 0))
            let hd = storage.attribute(.bltHeading, at: line.location, effectiveRange: nil) as? Int ?? 0
            if hd > 0 {
                let p = NSMutableParagraphStyle()
                p.lineSpacing = 2
                p.paragraphSpacingBefore = 4
                p.paragraphSpacing = 2
                storage.addAttribute(.paragraphStyle, value: p, range: line)
            } else {
                storage.addAttribute(.paragraphStyle, value: body, range: line)
            }
            var i = line.location
            while i < NSMaxRange(line), [" ", "\t"].contains(ns.substring(with: NSRange(location: i, length: 1))) { i += 1 }
            if i < NSMaxRange(line) {
                let c = ns.substring(with: NSRange(location: i, length: 1))
                if c == "☐" || c == "☑" {
                    let size = (storage.attribute(.font, at: i, effectiveRange: nil) as? NSFont)?.pointSize ?? style.size
                    let box = NSFont(name: "Apple Symbols", size: size * 1.25) ?? .systemFont(ofSize: size)
                    storage.addAttributes([.font: box, .baselineOffset: -1], range: NSRange(location: i, length: 1))
                }
                if c == "☑" {
                    var end = NSMaxRange(line)
                    if end > i, ns.substring(with: NSRange(location: end - 1, length: 1)) == "\n" { end -= 1 }
                    if end > i + 1 {
                        storage.addAttributes([.foregroundColor: NSColor(white: 0, alpha: 0.4),
                                               .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                                               .strikethroughColor: NSColor(white: 0, alpha: 0.35)],
                                              range: NSRange(location: i + 1, length: end - i - 1))
                    }
                }
            }
            loc = NSMaxRange(line)
        }
        storage.endEditing()
    }

    // A finished attributed string for a note (exports, previews).
    static func rendered(_ m: Memo, size: CGFloat? = nil) -> NSAttributedString {
        let storage = NSTextStorage(attributedString: attributed(from: m.contentRuns))
        render(storage, style: RenderStyle(font: FontCatalog.option(m.font), size: size ?? m.fontSize, paper: m.color))
        return storage
    }
}
