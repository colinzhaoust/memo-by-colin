import AppKit
import CoreText

// One choosable note font. `id` is what notes store: a system design name or a font family name.
struct FontOption: Identifiable, Hashable {
    let id: String
    let name: String
    let family: String?
    let design: NSFontDescriptor.SystemDesign?
    let group: String

    var isInstalled: Bool {
        guard let f = family else { return true }
        return NSFontManager.shared.availableMembers(ofFontFamily: f) != nil
    }
}

enum FontCatalog {
    private static func sys(_ id: String, _ name: String, _ d: NSFontDescriptor.SystemDesign?) -> FontOption {
        FontOption(id: id, name: name, family: nil, design: d, group: "系统")
    }
    private static func fam(_ family: String, _ name: String, _ group: String) -> FontOption {
        FontOption(id: family, name: name, family: family, design: nil, group: group)
    }

    static let system = sys("system", T("系统默认", "System"), nil)
    static let mono = sys("mono", T("等宽", "Mono"), .monospaced)

    // Chinese fonts marked 下载 are Apple's own; macOS fetches them on first use.
    static let all: [FontOption] = [
        system,
        sys("rounded", T("圆角", "Rounded"), .rounded),
        sys("serif", T("衬线", "Serif"), .serif),
        mono,

        fam("PingFang SC", T("苹方", "PingFang"), "中文"),
        fam("Hiragino Sans GB", T("冬青黑体", "Hiragino Sans GB"), "中文"),
        fam("Songti SC", T("宋体", "Songti"), "中文"),
        fam("STFangsong", T("仿宋", "Fangsong"), "中文"),
        fam("Kaiti SC", T("楷体", "Kaiti"), "中文"),
        fam("Yuanti SC", T("圆体", "Yuanti"), "中文"),
        fam("Lantinghei SC", T("兰亭黑", "Lantinghei"), "中文"),
        fam("Libian SC", T("隶变", "Libian"), "中文"),
        fam("Weibei SC", T("魏碑", "Weibei"), "中文"),
        fam("Xingkai SC", T("行楷", "Xingkai"), "中文"),
        fam("Baoli SC", T("报隶", "Baoli"), "中文"),
        fam("Hannotate SC", T("手札体", "Hannotate"), "中文"),
        fam("HanziPen SC", T("翩翩体", "HanziPen"), "中文"),
        fam("Wawati SC", T("娃娃体", "Wawati"), "中文"),
        fam("Yuppy SC", T("雅痞", "Yuppy"), "中文"),

        fam("Avenir Next", "Avenir Next", "English"),
        fam("Helvetica Neue", "Helvetica Neue", "English"),
        fam("Futura", "Futura", "English"),
        fam("Gill Sans", "Gill Sans", "English"),
        fam("Optima", "Optima", "English"),
        fam("Georgia", "Georgia", "English"),
        fam("Baskerville", "Baskerville", "English"),
        fam("Palatino", "Palatino", "English"),
        fam("Hoefler Text", "Hoefler Text", "English"),
        fam("Didot", "Didot", "English"),
        fam("American Typewriter", "American Typewriter", "English"),
        fam("Courier New", "Courier New", "English"),
        fam("Menlo", "Menlo", "English"),

        fam("Marker Felt", "Marker Felt", "手写"),
        fam("Noteworthy", "Noteworthy", "手写"),
        fam("Chalkboard SE", "Chalkboard", "手写"),
        fam("Bradley Hand", "Bradley Hand", "手写"),
        fam("Snell Roundhand", "Snell Roundhand", "手写"),
        fam("Comic Sans MS", "Comic Sans", "手写"),
        fam("Savoye LET", "Savoye", "手写"),
    ]

    static let groups = ["系统", "中文", "English", "手写"]

    static func groupName(_ g: String) -> String {
        switch g {
        case "系统": return T("系统", "System")
        case "中文": return T("中文", "Chinese")
        case "手写": return T("手写", "Handwriting")
        default: return g
        }
    }

    // Font ids written by the first version of the app.
    static let legacy: [String: String] = [
        "pingfang": "PingFang SC", "kaiti": "Kaiti SC", "songti": "Songti SC",
        "markerFelt": "Marker Felt", "noteworthy": "Noteworthy", "chalkboard": "Chalkboard SE", "bradley": "Bradley Hand",
    ]

    static func option(_ id: String) -> FontOption {
        all.first { $0.id == id } ?? (id.isEmpty ? system : fam(id, id, "其他"))
    }

    // Ask macOS for one of its downloadable fonts (instant if it is already on disk).
    static func download(_ o: FontOption, done: @escaping @MainActor (Bool) -> Void) {
        guard let family = o.family else { Task { @MainActor in done(true) }; return }
        let desc = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
        CTFontDescriptorMatchFontDescriptorsWithProgressHandler([desc] as CFArray, nil) { state, _ in
            if state == .didFinish {
                Task { @MainActor in done(NSFontManager.shared.availableMembers(ofFontFamily: family) != nil) }
            }
            return true
        }
    }

    // At launch, activate downloaded fonts that notes use, waiting briefly so notes open in the right font.
    static func activateFonts(_ ids: Set<String>) {
        let missing = ids.map(option).filter { !$0.isInstalled }
        guard !missing.isEmpty else { return }
        let group = DispatchGroup()
        for o in missing {
            guard let family = o.family else { continue }
            group.enter()
            let desc = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
            var left = true
            CTFontDescriptorMatchFontDescriptorsWithProgressHandler([desc] as CFArray, nil) { state, _ in
                if state == .didFinish && left { left = false; group.leave() }
                return true
            }
        }
        _ = group.wait(timeout: .now() + 3)
    }
}

enum FontKit {
    // A font for the given option and style. fakeBold / fakeItalic say the font has no such face,
    // so the caller should draw it (stroke / slant).
    static func make(_ o: FontOption, size: CGFloat, bold: Bool, italic: Bool) -> (font: NSFont, fakeBold: Bool, fakeItalic: Bool) {
        let fm = NSFontManager.shared
        var font: NSFont
        if let fam = o.family {
            var traits: NSFontTraitMask = []
            if bold { traits.insert(.boldFontMask) }
            if italic { traits.insert(.italicFontMask) }
            let w = bold ? 9 : 5
            font = fm.font(withFamily: fam, traits: traits, weight: w, size: size)
                ?? fm.font(withFamily: fam, traits: bold ? .boldFontMask : [], weight: w, size: size)
                ?? fm.font(withFamily: fam, traits: [], weight: 5, size: size)
                ?? .systemFont(ofSize: size)
        } else {
            let weight: NSFont.Weight = bold ? .bold : .regular
            let base: NSFont = o.id == "mono" ? .monospacedSystemFont(ofSize: size, weight: weight) : .systemFont(ofSize: size, weight: weight)
            var d = base.fontDescriptor
            if let design = o.design, o.id != "mono", let dd = d.withDesign(design) { d = dd }
            if italic { d = d.withSymbolicTraits(d.symbolicTraits.union(.italic)) }
            font = NSFont(descriptor: d, size: size) ?? base
        }
        let isBold = fm.traits(of: font).contains(.boldFontMask) || fm.weight(of: font) >= 8
        let isItalic = fm.traits(of: font).contains(.italicFontMask)
        return (font, bold && !isBold, italic && !isItalic)
    }
}
