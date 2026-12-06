import AppKit
import SwiftUI

enum MemoColor: String, Codable, CaseIterable, Identifiable {
    // Ordered by hue; ⌘1–⌘9 pick the first nine.
    case yellow, orange, coral, pink, lilac, purple, blue, aqua, mint, green, lime, sand, gray, white
    var id: String { rawValue }

    var name: String {
        switch self {
        case .yellow: T("黄色", "Yellow")
        case .orange: T("橙色", "Orange")
        case .coral: T("珊瑚", "Coral")
        case .pink: T("粉色", "Pink")
        case .lilac: T("淡紫", "Lilac")
        case .purple: T("紫色", "Purple")
        case .blue: T("蓝色", "Blue")
        case .aqua: T("湖蓝", "Aqua")
        case .mint: T("薄荷", "Mint")
        case .green: T("绿色", "Green")
        case .lime: T("青柠", "Lime")
        case .sand: T("米色", "Sand")
        case .gray: T("灰色", "Gray")
        case .white: T("白色", "White")
        }
    }

    var rgb: (r: Double, g: Double, b: Double) {
        switch self {
        case .yellow: (0.98, 0.86, 0.47)
        case .orange: (1.00, 0.76, 0.52)
        case .coral: (1.00, 0.68, 0.62)
        case .pink: (1.00, 0.75, 0.81)
        case .lilac: (0.94, 0.80, 0.98)
        case .purple: (0.84, 0.78, 1.00)
        case .blue: (0.71, 0.85, 1.00)
        case .aqua: (0.66, 0.90, 0.94)
        case .mint: (0.72, 0.95, 0.86)
        case .green: (0.75, 0.92, 0.71)
        case .lime: (0.87, 0.95, 0.60)
        case .sand: (0.94, 0.88, 0.76)
        case .gray: (0.86, 0.86, 0.87)
        case .white: (0.99, 0.99, 0.97)
        }
    }

    var color: Color { Color(red: rgb.r, green: rgb.g, blue: rgb.b) }
    var nsColor: NSColor { NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1) }

    // Lighter at the top, like the paper in a real sticky note.
    var paper: LinearGradient {
        func lift(_ x: Double) -> Double { x + (1 - x) * 0.4 }
        let top = Color(red: lift(rgb.r), green: lift(rgb.g), blue: lift(rgb.b))
        return LinearGradient(colors: [top, color], startPoint: .top, endPoint: .bottom)
    }

    // A coloured dot for menus (menu images are otherwise drawn as monochrome templates).
    var swatch: NSImage {
        let c = nsColor
        let img = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { r in
            let p = NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1))
            c.setFill()
            p.fill()
            NSColor.black.withAlphaComponent(0.25).setStroke()
            p.lineWidth = 1
            p.stroke()
            return true
        }
        img.isTemplate = false
        return img
    }
}

enum MemoSize: String, CaseIterable, Identifiable {
    case tiny, small, medium, large, huge, wide, tall
    var id: String { rawValue }
    var name: String {
        switch self {
        case .tiny: T("迷你", "Mini")
        case .small: T("小", "Small")
        case .medium: T("中", "Medium")
        case .large: T("大", "Large")
        case .huge: T("特大", "Extra Large")
        case .wide: T("横条", "Wide")
        case .tall: T("竖条", "Tall")
        }
    }
    var size: NSSize {
        switch self {
        case .tiny: NSSize(width: 170, height: 150)
        case .small: NSSize(width: 220, height: 200)
        case .medium: NSSize(width: 300, height: 300)
        case .large: NSSize(width: 400, height: 440)
        case .huge: NSSize(width: 520, height: 600)
        case .wide: NSSize(width: 460, height: 160)
        case .tall: NSSize(width: 220, height: 480)
        }
    }
}

struct FrameBox: Codable, Equatable {
    var x, y, w, h: Double
    init(_ r: NSRect) { x = r.origin.x; y = r.origin.y; w = r.size.width; h = r.size.height }
    var rect: NSRect { NSRect(x: x, y: y, width: w, height: h) }
}

struct Attachment: Codable, Identifiable, Equatable {
    var id = UUID()
    var storedName: String
    var originalName: String
}

struct Memo: Codable, Identifiable, Equatable {
    var id = UUID()
    var text = "" // plain copy of the content, for titles, search and export
    var runs: [TextRun]? // the formatted content; nil for notes from the first version
    var color: MemoColor = .yellow
    var font: String = "system" // a FontCatalog id
    var fontSize: Double = 17
    var autoScale = false // text grows and shrinks with the note
    var scaleRef: Double? // text-area width at which autoScale draws fontSize as is
    var pinned = false
    var locked = false
    var archived = false
    var isOpen = true
    var collapsed = false
    var allSpaces = false
    var hideInShare = false
    var deletedAt: Date?
    var frame: FrameBox?
    var attachments: [Attachment] = []
    var created = Date()
    var updated = Date()

    init() {}

    enum CodingKeys: String, CodingKey {
        case id, text, runs, color, font, fontSize, autoScale, scaleRef, pinned, locked, archived, isOpen, collapsed, allSpaces, hideInShare, deletedAt, frame, attachments, created, updated
    }

    // Tolerant: missing or unknown fields fall back to defaults.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        color = (try? c.decodeIfPresent(MemoColor.self, forKey: .color)) ?? .yellow
        runs = try? c.decodeIfPresent([TextRun].self, forKey: .runs)
        let f = (try? c.decodeIfPresent(String.self, forKey: .font)) ?? "system"
        font = FontCatalog.legacy[f] ?? f
        autoScale = (try? c.decodeIfPresent(Bool.self, forKey: .autoScale)) ?? false
        scaleRef = try? c.decodeIfPresent(Double.self, forKey: .scaleRef)
        fontSize = (try? c.decodeIfPresent(Double.self, forKey: .fontSize)) ?? 17
        pinned = (try? c.decodeIfPresent(Bool.self, forKey: .pinned)) ?? false
        locked = (try? c.decodeIfPresent(Bool.self, forKey: .locked)) ?? false
        archived = (try? c.decodeIfPresent(Bool.self, forKey: .archived)) ?? false
        isOpen = (try? c.decodeIfPresent(Bool.self, forKey: .isOpen)) ?? true
        collapsed = (try? c.decodeIfPresent(Bool.self, forKey: .collapsed)) ?? false
        allSpaces = (try? c.decodeIfPresent(Bool.self, forKey: .allSpaces)) ?? false
        hideInShare = (try? c.decodeIfPresent(Bool.self, forKey: .hideInShare)) ?? false
        deletedAt = try? c.decodeIfPresent(Date.self, forKey: .deletedAt)
        frame = try? c.decodeIfPresent(FrameBox.self, forKey: .frame)
        attachments = (try? c.decodeIfPresent([Attachment].self, forKey: .attachments)) ?? []
        created = (try? c.decodeIfPresent(Date.self, forKey: .created)) ?? Date()
        updated = (try? c.decodeIfPresent(Date.self, forKey: .updated)) ?? Date()
    }

    var isDeleted: Bool { deletedAt != nil }

    var contentRuns: [TextRun] { runs ?? [TextRun(t: text)] }

    var title: String {
        let line = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        return line ?? T("空白便利贴", "Empty note")
    }

    var snippet: String {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .map { l in ["• ", "- ", "* "].contains(where: { l.hasPrefix($0) }) ? String(l.dropFirst(2)) : l }
            .filter { !$0.isEmpty }
        return lines.dropFirst().joined(separator: " · ")
    }
}

// Stand-in for @State, which needs a compiler plugin that the Command Line Tools lack.
final class Box<T>: ObservableObject {
    @Published var value: T
    init(_ v: T) { value = v }
}

// The look new notes start with ("设为默认样式").
enum DefaultStyle {
    static func apply(to m: inout Memo) {
        let d = UserDefaults.standard
        if let c = d.string(forKey: "defaultColor").flatMap(MemoColor.init(rawValue:)) { m.color = c }
        if let f = d.string(forKey: "defaultFont") { m.font = FontCatalog.legacy[f] ?? f }
        let size = d.double(forKey: "defaultFontSize")
        if size > 0 { m.fontSize = size }
    }

    static func save(from m: Memo) {
        let d = UserDefaults.standard
        d.set(m.color.rawValue, forKey: "defaultColor")
        d.set(m.font, forKey: "defaultFont")
        d.set(m.fontSize, forKey: "defaultFontSize")
    }
}

enum Prefs {
    static var loginWanted: Bool {
        get { UserDefaults.standard.bool(forKey: "loginWanted") }
        set { UserDefaults.standard.set(newValue, forKey: "loginWanted") }
    }

    static var dimInactive: Bool {
        get { UserDefaults.standard.object(forKey: "dimInactive") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "dimInactive") }
    }
}
